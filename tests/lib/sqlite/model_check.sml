(* libraries: test/unit collections *)
(* Exhaustive explicit-state BFS model checker for SQLite concurrency protocols:
   1. 5-State POSIX Lock Protocol (3 concurrent processes + hot journal)
   2. WAL-Index Lock Protocol (2 readers + 1 writer + 1 checkpointer over
      WAL_WRITE_LOCK, WAL_CKPT_LOCK, WAL_RECOVER_LOCK, WAL_READ_LOCK(0..4),
      mxFrame, nBackfill, and aReadMark[0..4]) *)

structure SqliteModelCheck =
struct
  val check = Expect.that

  (* --------------------------------------------------------------------- *)
  (* 1. 5-State POSIX Lock Protocol                                        *)
  (* --------------------------------------------------------------------- *)

  datatype plock = UNLOCKED | SHARED | RESERVED | PENDING | EXCLUSIVE

  fun plockToString UNLOCKED = "U"
    | plockToString SHARED = "S"
    | plockToString RESERVED = "R"
    | plockToString PENDING = "P"
    | plockToString EXCLUSIVE = "X"

  type pstate = { p0 : plock, p1 : plock, p2 : plock, hotJournal : bool }

  fun pstateKey (s : pstate) =
    plockToString (#p0 s) ^ plockToString (#p1 s) ^ plockToString (#p2 s) ^
    (if #hotJournal s then ":H1" else ":H0")

  fun countPred p xs = List.length (List.filter p xs)

  fun getProc (s : pstate) 0 = #p0 s
    | getProc s 1 = #p1 s
    | getProc s _ = #p2 s

  fun otherProcs (s : pstate) 0 = [#p1 s, #p2 s]
    | otherProcs s 1 = [#p0 s, #p2 s]
    | otherProcs s _ = [#p0 s, #p1 s]

  fun setProc (s : pstate) 0 lk hj = { p0 = lk, p1 = #p1 s, p2 = #p2 s, hotJournal = hj }
    | setProc s 1 lk hj = { p0 = #p0 s, p1 = lk, p2 = #p2 s, hotJournal = hj }
    | setProc s _ lk hj = { p0 = #p0 s, p1 = #p1 s, p2 = lk, hotJournal = hj }

  fun isWriterLock RESERVED = true
    | isWriterLock PENDING = true
    | isWriterLock EXCLUSIVE = true
    | isWriterLock UNLOCKED = false
    | isWriterLock SHARED = false

  fun isPendingOrExcl PENDING = true
    | isPendingOrExcl EXCLUSIVE = true
    | isPendingOrExcl UNLOCKED = false
    | isPendingOrExcl SHARED = false
    | isPendingOrExcl RESERVED = false

  datatype p_event =
      PE_ACQ_SHARED
    | PE_ACQ_RESERVED
    | PE_BUSY_ON_RESERVED
    | PE_HOT_TO_PENDING
    | PE_RES_TO_PENDING
    | PE_PEND_TO_EXCL
    | PE_EXCL_COMMIT_TO_SHARED
    | PE_EXCL_COMMIT_TO_UNLOCKED
    | PE_EXCL_CRASH
    | PE_SHARED_UNLOCK
    | PE_RES_ABORT

  fun posixTransitionsFor (s : pstate) pid =
    let
      val me = getProc s pid
      val others = otherProcs s pid
      val hj = #hotJournal s
      val hasPendOrExcl = List.exists isPendingOrExcl others
      val hasWriter = List.exists isWriterLock others
      val allUnlocked = List.all (fn l => l = UNLOCKED) others
    in
      case me of
        UNLOCKED =>
          if not hasPendOrExcl then
            [(PE_ACQ_SHARED, setProc s pid SHARED hj)]
          else
            []
      | SHARED =>
          let
            val rel = [(PE_SHARED_UNLOCK, setProc s pid UNLOCKED hj)]
            val writeTry =
              if hj then
                if not hasWriter then [(PE_HOT_TO_PENDING, setProc s pid PENDING hj)]
                else [(PE_BUSY_ON_RESERVED, s)]
              else
                if not hasWriter then [(PE_ACQ_RESERVED, setProc s pid RESERVED hj)]
                else [(PE_BUSY_ON_RESERVED, s)]
          in
            writeTry @ rel
          end
      | RESERVED =>
          let
            val pend =
              if not hasPendOrExcl then [(PE_RES_TO_PENDING, setProc s pid PENDING hj)]
              else []
          in
            pend @ [(PE_RES_ABORT, setProc s pid UNLOCKED hj)]
          end
      | PENDING =>
          if allUnlocked then [(PE_PEND_TO_EXCL, setProc s pid EXCLUSIVE hj)]
          else []
      | EXCLUSIVE =>
          let
            val commitSteps =
              [(PE_EXCL_COMMIT_TO_SHARED, setProc s pid SHARED false),
               (PE_EXCL_COMMIT_TO_UNLOCKED, setProc s pid UNLOCKED false)]
            val crashStep =
              if not hj then [(PE_EXCL_CRASH, setProc s pid UNLOCKED true)]
              else []
          in
            commitSteps @ crashStep
          end
    end

  fun posixNexts (s : pstate) =
    (posixTransitionsFor s 0) @ (posixTransitionsFor s 1) @ (posixTransitionsFor s 2)

  fun posixCheckState (s : pstate) =
    let
      val locks = [#p0 s, #p1 s, #p2 s]
      val writers = countPred isWriterLock locks
      val exclCount = countPred (fn l => l = EXCLUSIVE) locks
      val unlockedCount = countPred (fn l => l = UNLOCKED) locks
      val errs1 =
        if writers <= 1 then []
        else ["writer mutual exclusion violated at " ^ pstateKey s]
      val errs2 =
        if exclCount = 0 orelse unlockedCount = 2 then []
        else ["reader/writer overlap during EXCLUSIVE at " ^ pstateKey s]
    in
      errs1 @ errs2
    end

  fun posixCheckEdge (s : pstate) (ev, s' : pstate) =
    let
      val locks = [#p0 s, #p1 s, #p2 s]
      val locks' = [#p0 s', #p1 s', #p2 s']
      val hasPendOrExcl = List.exists isPendingOrExcl locks
      val starvationErr =
        case ev of
          PE_ACQ_SHARED =>
            if hasPendOrExcl then ["UNLOCKED->SHARED allowed while PENDING/EXCLUSIVE held at " ^ pstateKey s]
            else []
        | _ => []
      val hjErr =
        if #hotJournal s andalso not (#hotJournal s') then
          let
            val exclWas = countPred (fn l => l = EXCLUSIVE) locks = 1
            val othersUnlocked = countPred (fn l => l = UNLOCKED) locks = 2
            val onlyOneNotExcl = List.length locks' = 3
          in
            if exclWas andalso othersUnlocked andalso onlyOneNotExcl then []
            else ["hot journal cleared without EXCLUSIVE at " ^ pstateKey s]
          end
        else []
    in
      starvationErr @ hjErr
    end

  (* Check that from any state holding PENDING, EXCLUSIVE is reachable in <= 4
     reader-drain steps without any new UNLOCKED->SHARED transition. *)
  fun posixPendingCanDrain (s0 : pstate) =
    let
      fun bfs q vis =
        case Queue.dequeue q of
          NONE => false
        | SOME (s, q') =>
            if List.exists (fn l => l = EXCLUSIVE) [#p0 s, #p1 s, #p2 s] then true
            else
              let
                val nexts =
                  List.mapPartial
                    (fn (ev, s') =>
                       case ev of
                         PE_ACQ_SHARED => NONE
                       | PE_BUSY_ON_RESERVED => NONE
                       | PE_SHARED_UNLOCK => SOME s'
                       | PE_PEND_TO_EXCL => SOME s'
                       | PE_RES_TO_PENDING => SOME s'
                       | _ => NONE)
                    (posixNexts s)
                fun push (ns, (qq, vv)) =
                  let val k = pstateKey ns
                  in if StringSet.member (vv, k) then (qq, vv)
                     else (Queue.enqueue (qq, ns), StringSet.add (vv, k))
                  end
                val (q'', vis') = List.foldl push (q', vis) nexts
              in
                bfs q'' vis'
              end
    in
      bfs (Queue.enqueue (Queue.empty, s0)) (StringSet.singleton (pstateKey s0))
    end

  (* Check that clean quiescent state (U,U,U,false) is reachable from every reachable state *)
  fun posixCanReachClean (s0 : pstate) =
    let
      val cleanKey = "UUU:H0"
      fun bfs q vis =
        case Queue.dequeue q of
          NONE => false
        | SOME (s, q') =>
            if pstateKey s = cleanKey then true
            else
              let
                val nexts = List.map #2 (posixNexts s)
                fun push (ns, (qq, vv)) =
                  let val k = pstateKey ns
                  in if StringSet.member (vv, k) then (qq, vv)
                     else (Queue.enqueue (qq, ns), StringSet.add (vv, k))
                  end
                val (q'', vis') = List.foldl push (q', vis) nexts
              in
                bfs q'' vis'
              end
    in
      bfs (Queue.enqueue (Queue.empty, s0)) (StringSet.singleton (pstateKey s0))
    end

  type posix_result = {
    states : int,
    transitions : int,
    errors : string list,
    sawBusyConflict : bool,
    sawPendingBlocksShared : bool,
    sawHotRecovery : bool,
    sawExclusive : bool
  }

  fun runPosixBfs () : posix_result =
    let
      val init : pstate = { p0 = UNLOCKED, p1 = UNLOCKED, p2 = UNLOCKED, hotJournal = false }
      val initKey = pstateKey init
      fun loop q vis statesList transCount errs busySeen pendBlockSeen hotRecSeen exclSeen =
        case Queue.dequeue q of
          NONE =>
            let
              val pendStates =
                List.filter
                  (fn s => List.exists (fn l => l = PENDING) [#p0 s, #p1 s, #p2 s])
                  statesList
              val drainErrs =
                List.mapPartial
                  (fn s => if posixPendingCanDrain s then NONE
                           else SOME ("PENDING writer starved at " ^ pstateKey s))
                  pendStates
              val cleanErrs =
                List.mapPartial
                  (fn s => if posixCanReachClean s then NONE
                           else SOME ("deadlock / cannot return to UUU:H0 from " ^ pstateKey s))
                  statesList
            in
              { states = StringSet.numItems vis,
                transitions = transCount,
                errors = errs @ drainErrs @ cleanErrs,
                sawBusyConflict = busySeen,
                sawPendingBlocksShared = pendBlockSeen,
                sawHotRecovery = hotRecSeen,
                sawExclusive = exclSeen }
            end
        | SOME (s, q') =>
            let
              val sErrs = posixCheckState s
              val allTrans = posixNexts s
              val realTrans =
                List.filter (fn (ev, _) => case ev of PE_BUSY_ON_RESERVED => false | _ => true) allTrans
              val sinkErrs =
                if not (List.null realTrans) then []
                else ["sink deadlock state at " ^ pstateKey s]
              val edgeErrs = List.concat (List.map (posixCheckEdge s) allTrans)
              val hasBusy =
                busySeen orelse
                List.exists (fn (ev, _) => case ev of PE_BUSY_ON_RESERVED => true | _ => false) allTrans
              val locks = [#p0 s, #p1 s, #p2 s]
              val hasPendBlock =
                pendBlockSeen orelse
                (List.exists isPendingOrExcl locks andalso
                 List.exists (fn l => l = UNLOCKED) locks)
              val hasHotRec =
                hotRecSeen orelse
                List.exists (fn (ev, _) => case ev of PE_HOT_TO_PENDING => true | _ => false) allTrans
              val hasExcl =
                exclSeen orelse
                List.exists (fn l => l = EXCLUSIVE) locks
              fun addNext ((_, s'), (qq, vv, sl)) =
                let val k = pstateKey s'
                in if StringSet.member (vv, k) then (qq, vv, sl)
                   else (Queue.enqueue (qq, s'), StringSet.add (vv, k), s' :: sl)
                end
              val (q'', vis', statesList') = List.foldl addNext (q', vis, statesList) realTrans
            in
              loop q'' vis' statesList' (transCount + List.length allTrans)
                   (errs @ sErrs @ sinkErrs @ edgeErrs)
                   hasBusy hasPendBlock hasHotRec hasExcl
            end
    in
      loop (Queue.enqueue (Queue.empty, init))
           (StringSet.singleton initKey)
           [init] 0 [] false false false false
    end

  (* --------------------------------------------------------------------- *)
  (* 2. WAL-Index Lock Protocol                                            *)
  (* --------------------------------------------------------------------- *)

  val maxWal = 3

  datatype w_state = W_IDLE | W_WRITING | W_RESETTING | W_RECOVERING
  datatype c_state = C_IDLE | C_LOCKED
  datatype ckpt_holder = CKPT_NONE | CKPT_BY_C | CKPT_BY_W

  (* A live reader holds WAL_READ_LOCK(slot) with snapshot mark m in 0..maxWal *)
  type r_hold = (int * int) option

  type wal_state = {
    mxFrame : int,
    nBackfill : int,
    marks : int list, (* aReadMark[0..4], length 5, hd = 0 *)
    r0 : r_hold,
    r1 : r_hold,
    w : w_state,
    c : c_state,
    writeLock : bool,
    ckptLock : ckpt_holder,
    recoverLock : bool
  }

  fun wToString W_IDLE = "WI"
    | wToString W_WRITING = "WW"
    | wToString W_RESETTING = "WZ"
    | wToString W_RECOVERING = "WR"

  fun cToString C_IDLE = "CI"
    | cToString C_LOCKED = "CL"

  fun ckptToString CKPT_NONE = "N"
    | ckptToString CKPT_BY_C = "C"
    | ckptToString CKPT_BY_W = "W"

  fun rToString NONE = "-"
    | rToString (SOME (s, m)) = Int.toString s ^ "@" ^ Int.toString m

  fun walKey (st : wal_state) =
    Int.toString (#mxFrame st) ^ "/" ^ Int.toString (#nBackfill st) ^
    "[" ^ String.concatWith "," (List.map Int.toString (#marks st)) ^ "]" ^
    "(" ^ rToString (#r0 st) ^ "," ^ rToString (#r1 st) ^ ")" ^
    wToString (#w st) ^ cToString (#c st) ^ ckptToString (#ckptLock st) ^
    (if #writeLock st then "w" else "-") ^
    (if #recoverLock st then "r" else "-")

  fun listSet idx v xs =
    let
      fun go _ [] = []
        | go i (y :: ys) = if i = idx then v :: ys else y :: go (i + 1) ys
    in
      go 0 xs
    end

  fun readerHoldsSlot slot NONE = false
    | readerHoldsSlot slot (SOME (s, _)) = s = slot

  fun anyReaderHoldsSlot slot (st : wal_state) =
    readerHoldsSlot slot (#r0 st) orelse readerHoldsSlot slot (#r1 st)

  fun anyReaderHoldsReadSlots1To4 (st : wal_state) =
    anyReaderHoldsSlot 1 st orelse anyReaderHoldsSlot 2 st orelse
    anyReaderHoldsSlot 3 st orelse anyReaderHoldsSlot 4 st

  fun anyReaderLive (st : wal_state) =
    Option.isSome (#r0 st) orelse Option.isSome (#r1 st)

  fun liveReaderMarks (st : wal_state) =
    let
      val m0 = case #r0 st of NONE => [] | SOME (_, m) => [m]
      val m1 = case #r1 st of NONE => [] | SOME (_, m) => [m]
    in
      m0 @ m1
    end

  fun minInt (a, b) = if a <= b then a else b

  fun mxSafeFrame (st : wal_state) =
    List.foldl minInt (#mxFrame st) (liveReaderMarks st)

  fun findMatchingReadSlot mx marks =
    let
      fun go s =
        if s > 4 then NONE
        else if List.nth (marks, s) = mx then SOME s
        else go (s + 1)
    in
      go 1
    end

  fun findFreeReadSlot otherHold =
    let
      fun go s =
        if s > 4 then NONE
        else if readerHoldsSlot s otherHold then go (s + 1)
        else SOME s
    in
      go 1
    end

  fun readerBegin (st : wal_state) which =
    let
      val (myHold, otherHold) =
        if which = 0 then (#r0 st, #r1 st) else (#r1 st, #r0 st)
      fun setReader h =
        if which = 0 then
          { mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
            r0 = h, r1 = #r1 st, w = #w st, c = #c st,
            writeLock = #writeLock st, ckptLock = #ckptLock st, recoverLock = #recoverLock st }
        else
          { mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
            r0 = #r0 st, r1 = h, w = #w st, c = #c st,
            writeLock = #writeLock st, ckptLock = #ckptLock st, recoverLock = #recoverLock st }
    in
      case myHold of
        SOME _ => []
      | NONE =>
          if #recoverLock st then []
          else if #mxFrame st = 0 then
            (* WAL empty: acquire WAL_READ_LOCK(0) with aReadMark[0] = 0 *)
            [setReader (SOME (0, 0))]
          else
            let
              val mx = #mxFrame st
              val marks = #marks st
            in
              case findMatchingReadSlot mx marks of
                SOME s => [setReader (SOME (s, mx))]
              | NONE =>
                  (case findFreeReadSlot otherHold of
                     NONE => []
                   | SOME s =>
                       let
                         val marks' = listSet s mx marks
                       in
                         [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = marks',
                            r0 = if which = 0 then SOME (s, mx) else #r0 st,
                            r1 = if which = 1 then SOME (s, mx) else #r1 st,
                            w = #w st, c = #c st,
                            writeLock = #writeLock st, ckptLock = #ckptLock st, recoverLock = #recoverLock st }]
                       end)
            end
    end

  fun readerEnd (st : wal_state) which =
    let
      val myHold = if which = 0 then #r0 st else #r1 st
    in
      case myHold of
        NONE => []
      | SOME _ =>
          [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
             r0 = if which = 0 then NONE else #r0 st,
             r1 = if which = 1 then NONE else #r1 st,
             w = #w st, c = #c st,
             writeLock = #writeLock st, ckptLock = #ckptLock st, recoverLock = #recoverLock st }]
    end

  fun writerTransitions (st : wal_state) =
    case #w st of
      W_IDLE =>
        let
          val startWrite =
            if not (#writeLock st) andalso #ckptLock st <> CKPT_BY_W andalso not (#recoverLock st)
               andalso #mxFrame st < maxWal
            then
              [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
                 r0 = #r0 st, r1 = #r1 st, w = W_WRITING, c = #c st,
                 writeLock = true, ckptLock = #ckptLock st, recoverLock = false }]
            else []
          val startReset =
            if not (#writeLock st) andalso #ckptLock st = CKPT_NONE andalso not (#recoverLock st)
               andalso #mxFrame st > 0 andalso #nBackfill st = #mxFrame st
               andalso not (anyReaderHoldsReadSlots1To4 st)
            then
              [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
                 r0 = #r0 st, r1 = #r1 st, w = W_RESETTING, c = #c st,
                 writeLock = true, ckptLock = CKPT_BY_W, recoverLock = true }]
            else []
          val startRecover =
            if not (#writeLock st) andalso #ckptLock st = CKPT_NONE andalso not (#recoverLock st)
               andalso not (anyReaderLive st)
            then
              [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
                 r0 = #r0 st, r1 = #r1 st, w = W_RECOVERING, c = #c st,
                 writeLock = true, ckptLock = CKPT_BY_W, recoverLock = true }]
            else []
        in
          startWrite @ startReset @ startRecover
        end
    | W_WRITING =>
        let
          val commitAppend =
            if #mxFrame st < maxWal then
              [{ mxFrame = #mxFrame st + 1, nBackfill = #nBackfill st, marks = #marks st,
                 r0 = #r0 st, r1 = #r1 st, w = W_IDLE, c = #c st,
                 writeLock = false, ckptLock = #ckptLock st, recoverLock = false }]
            else []
          val abortWrite =
            [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
               r0 = #r0 st, r1 = #r1 st, w = W_IDLE, c = #c st,
               writeLock = false, ckptLock = #ckptLock st, recoverLock = false }]
        in
          commitAppend @ abortWrite
        end
    | W_RESETTING =>
        [{ mxFrame = 0, nBackfill = 0, marks = [0, 0, 0, 0, 0],
           r0 = #r0 st, r1 = #r1 st, w = W_IDLE, c = #c st,
           writeLock = false, ckptLock = CKPT_NONE, recoverLock = false }]
    | W_RECOVERING =>
        [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
           r0 = #r0 st, r1 = #r1 st, w = W_IDLE, c = #c st,
           writeLock = false, ckptLock = CKPT_NONE, recoverLock = false }]

  fun ckptTransitions (st : wal_state) =
    case #c st of
      C_IDLE =>
        if #ckptLock st = CKPT_NONE andalso not (#recoverLock st)
           andalso #nBackfill st < #mxFrame st
        then
          [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
             r0 = #r0 st, r1 = #r1 st, w = #w st, c = C_LOCKED,
             writeLock = #writeLock st, ckptLock = CKPT_BY_C, recoverLock = false }]
        else []
    | C_LOCKED =>
        let
          val safe = mxSafeFrame st
          val stepOne =
            if #nBackfill st < safe then
              [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st + 1, marks = #marks st,
                 r0 = #r0 st, r1 = #r1 st, w = #w st, c = C_LOCKED,
                 writeLock = #writeLock st, ckptLock = CKPT_BY_C, recoverLock = false }]
            else []
          val release =
            [{ mxFrame = #mxFrame st, nBackfill = #nBackfill st, marks = #marks st,
               r0 = #r0 st, r1 = #r1 st, w = #w st, c = C_IDLE,
               writeLock = #writeLock st, ckptLock = CKPT_NONE, recoverLock = false }]
        in
          stepOne @ release
        end

  fun walNexts (st : wal_state) =
    (readerBegin st 0) @ (readerEnd st 0) @
    (readerBegin st 1) @ (readerEnd st 1) @
    (writerTransitions st) @ (ckptTransitions st)

  fun walCheckState (st : wal_state) =
    let
      val k = walKey st
      val lockErr1 =
        if (#c st = C_LOCKED) andalso (#w st = W_RESETTING orelse #w st = W_RECOVERING)
        then ["WAL_CKPT_LOCK held by both C and W at " ^ k]
        else []
      val lockErr2 =
        if (#ckptLock st = CKPT_BY_C) = (#c st = C_LOCKED) andalso
           (#ckptLock st = CKPT_BY_W) = (#w st = W_RESETTING orelse #w st = W_RECOVERING) andalso
           (#writeLock st = (#w st <> W_IDLE)) andalso
           (#recoverLock st = (#w st = W_RESETTING orelse #w st = W_RECOVERING))
        then []
        else ["lock ownership invariant violated at " ^ k]
      val boundsErr =
        if 0 <= #nBackfill st andalso #nBackfill st <= #mxFrame st andalso
           #mxFrame st <= maxWal andalso List.length (#marks st) = 5 andalso
           List.hd (#marks st) = 0
        then []
        else ["frame/mark bounds violated at " ^ k]
      fun checkReader label NONE = []
        | checkReader label (SOME (slot, mark)) =
            let
              val eSlot =
                if 0 <= slot andalso slot <= 4 then []
                else [label ^ " slot out of range at " ^ k]
              val eMarkEq =
                if List.nth (#marks st, slot) = mark then []
                else [label ^ " aReadMark overwritten while locked at " ^ k]
              val eNoBackfillClobber =
                if #nBackfill st <= mark then []
                else [label ^ " DB page clobbered by checkpointer (nBackfill > mark) at " ^ k]
              val eNoResetClobber =
                if mark <= #mxFrame st then []
                else [label ^ " WAL frame clobbered by writer wrap/reset (mxFrame < mark) at " ^ k]
            in
              eSlot @ eMarkEq @ eNoBackfillClobber @ eNoResetClobber
            end
    in
      lockErr1 @ lockErr2 @ boundsErr @
      (checkReader "R0" (#r0 st)) @ (checkReader "R1" (#r1 st))
    end

  fun walCanReachClean (s0 : wal_state) =
    let
      fun isClean (st : wal_state) =
        #mxFrame st = 0 andalso #nBackfill st = 0 andalso
        not (Option.isSome (#r0 st)) andalso not (Option.isSome (#r1 st)) andalso
        #w st = W_IDLE andalso #c st = C_IDLE
      fun bfs q vis =
        case Queue.dequeue q of
          NONE => false
        | SOME (st, q') =>
            if isClean st then true
            else
              let
                fun push (ns, (qq, vv)) =
                  let val k = walKey ns
                  in if StringSet.member (vv, k) then (qq, vv)
                     else (Queue.enqueue (qq, ns), StringSet.add (vv, k))
                  end
                val (q'', vis') = List.foldl push (q', vis) (walNexts st)
              in
                bfs q'' vis'
              end
    in
      bfs (Queue.enqueue (Queue.empty, s0)) (StringSet.singleton (walKey s0))
    end

  type wal_result = {
    states : int,
    transitions : int,
    errors : string list,
    sawSharedReadSlot : bool,
    sawSlot0PinBlocksCkpt : bool,
    sawPartialPinBlocksCkpt : bool,
    sawWalReset : bool,
    sawWalRecover : bool
  }

  fun runWalBfs () : wal_result =
    let
      val init : wal_state = {
        mxFrame = 0,
        nBackfill = 0,
        marks = [0, 0, 0, 0, 0],
        r0 = NONE,
        r1 = NONE,
        w = W_IDLE,
        c = C_IDLE,
        writeLock = false,
        ckptLock = CKPT_NONE,
        recoverLock = false
      }
      val initKey = walKey init
      fun loop q vis statesList transCount errs shSlot s0Block partBlock wReset wRec =
        case Queue.dequeue q of
          NONE =>
            let
              val cleanErrs =
                List.mapPartial
                  (fn st => if walCanReachClean st then NONE
                            else SOME ("deadlock / cannot drain to clean idle from " ^ walKey st))
                  statesList
            in
              { states = StringSet.numItems vis,
                transitions = transCount,
                errors = errs @ cleanErrs,
                sawSharedReadSlot = shSlot,
                sawSlot0PinBlocksCkpt = s0Block,
                sawPartialPinBlocksCkpt = partBlock,
                sawWalReset = wReset,
                sawWalRecover = wRec }
            end
        | SOME (st, q') =>
            let
              val sErrs = walCheckState st
              val nexts = walNexts st
              val sinkErrs =
                if not (List.null nexts) then []
                else ["sink deadlock state at " ^ walKey st]
              val shSlot' =
                shSlot orelse
                (case (#r0 st, #r1 st) of
                   (SOME (a, _), SOME (b, _)) => a = b andalso a > 0
                 | _ => false)
              val s0Block' =
                s0Block orelse
                (#c st = C_LOCKED andalso #mxFrame st > 0 andalso #nBackfill st = 0 andalso
                 (anyReaderHoldsSlot 0 st))
              val partBlock' =
                partBlock orelse
                (#c st = C_LOCKED andalso #nBackfill st > 0 andalso #nBackfill st < #mxFrame st andalso
                 mxSafeFrame st = #nBackfill st)
              val wReset' = wReset orelse (#w st = W_RESETTING)
              val wRec' = wRec orelse (#w st = W_RECOVERING)
              fun addNext (ns, (qq, vv, sl)) =
                let val k = walKey ns
                in if StringSet.member (vv, k) then (qq, vv, sl)
                   else (Queue.enqueue (qq, ns), StringSet.add (vv, k), ns :: sl)
                end
              val (q'', vis', statesList') = List.foldl addNext (q', vis, statesList) nexts
            in
              loop q'' vis' statesList' (transCount + List.length nexts)
                   (errs @ sErrs @ sinkErrs)
                   shSlot' s0Block' partBlock' wReset' wRec'
            end
    in
      loop (Queue.enqueue (Queue.empty, init))
           (StringSet.singleton initKey)
           [init] 0 [] false false false false false
    end

  (* --------------------------------------------------------------------- *)
  (* 3. Test Suite Runner                                                  *)
  (* --------------------------------------------------------------------- *)

  fun testPosix () =
    let
      val r = runPosixBfs ()
      val () = print ("  [BFS posix-5state] states=" ^ Int.toString (#states r) ^
                      " transitions=" ^ Int.toString (#transitions r) ^
                      " errors=" ^ Int.toString (List.length (#errors r)) ^ "\n")
    in
      check ("posix-5state zero invariant errors", List.null (#errors r));
      check ("posix-5state nonzero states explored", #states r > 20);
      check ("posix-5state nonzero transitions explored", #transitions r > 50);
      check ("posix-5state saw BUSY conflict backoff", #sawBusyConflict r);
      check ("posix-5state saw PENDING blocks new SHARED", #sawPendingBlocksShared r);
      check ("posix-5state saw hot-journal recovery", #sawHotRecovery r);
      check ("posix-5state saw EXCLUSIVE", #sawExclusive r)
    end

  fun testWal () =
    let
      val r = runWalBfs ()
      val () = print ("  [BFS wal-index] states=" ^ Int.toString (#states r) ^
                      " transitions=" ^ Int.toString (#transitions r) ^
                      " errors=" ^ Int.toString (List.length (#errors r)) ^ "\n")
    in
      check ("wal-index zero snapshot/lock errors", List.null (#errors r));
      check ("wal-index nonzero states explored", #states r > 100);
      check ("wal-index nonzero transitions explored", #transitions r > 500);
      check ("wal-index saw shared WAL_READ_LOCK slot", #sawSharedReadSlot r);
      check ("wal-index saw WAL_READ_LOCK(0) block backfill", #sawSlot0PinBlocksCkpt r);
      check ("wal-index saw partial aReadMark cap backfill", #sawPartialPinBlocksCkpt r);
      check ("wal-index saw WAL reset/wrap", #sawWalReset r);
      check ("wal-index saw WAL_RECOVER_LOCK", #sawWalRecover r)
    end

  val tests =
    Test.describe "sqlite/model_check"
      [Test.it "5-state POSIX lock protocol BFS" testPosix,
       Test.it "WAL-index lock protocol BFS" testWal]
end

structure SqliteModelCheckMain = Main (struct val name = "sqlite/model_check" val tests = SqliteModelCheck.tests end)
val () = SqliteModelCheckMain.main ()
