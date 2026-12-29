(* Implements: NET_LOOP

   A loop keeps, for each socket it waits on, the operations waiting to
   read and to write, in order; the socket is watched by the driver's
   poller for the directions that have one, and only while they have one,
   so that the poller is changed only when a queue empties or fills
   (docs/plans/lib/net.md, D5). An operation is tried when it is begun, if
   none is ahead of it, and again whenever its socket is ready; readiness
   is a hint, and an operation that would wait waits again. Timers are a
   binary heap on the driver's clock. *)
structure NetLoop :> NET_LOOP =
struct
  structure E = NetError

  datatype ticket = Ticket of unit -> unit

  (* an operation waiting on a socket: `try` attempts it and says whether
     it finished (having said so to its function); `fail` ends it with an
     error; a paused one wants no readiness *)
  type work = {alive : bool ref, paused : bool ref, eager : bool, try : unit -> bool, fail : E.error -> unit}

  type entry = {sock : int, token : int, owned : bool ref, readers : work Queue.t ref,
                writers : work Queue.t ref, interest : int ref}

  (* tables keyed by an int *)
  structure Table =
  struct
    type 'a t = {buckets : (int * 'a) list array ref, count : int ref}
    fun new () : 'a t = {buckets = ref (Array.array (64, [])), count = ref 0}
    fun slot (b, k) = (k mod Array.length b + Array.length b) mod Array.length b
    fun find ({buckets, ...} : 'a t, k) =
      Option.map #2 (List.find (fn (k', _) => k' = k) (Array.sub (!buckets, slot (!buckets, k))))
    fun remove ({buckets, count} : 'a t, k) =
      let val i = slot (!buckets, k)
          val l = Array.sub (!buckets, i)
          val l' = List.filter (fn (k', _) => k' <> k) l
      in if length l' < length l then (Array.update (!buckets, i, l'); count := !count - 1) else () end
    fun insert (t as {buckets, count} : 'a t, k, v) =
      let
        val () = remove (t, k)
        val () =
          if !count >= 2 * Array.length (!buckets) then
            let
              val old = !buckets
              val bigger = Array.array (2 * Array.length old, [])
            in
              Array.app (List.app (fn (k', v') => Array.update (bigger, slot (bigger, k'), (k', v') :: Array.sub (bigger, slot (bigger, k')))))
                        old;
              buckets := bigger
            end
          else ()
        val i = slot (!buckets, k)
      in Array.update (!buckets, i, (k, v) :: Array.sub (!buckets, i)); count := !count + 1 end
  end

  type timer = {at : Time.time, seq : int, alive : bool ref, fire : unit -> unit}

  datatype loop = Loop of {driver : NetDriver.t,
                           poller : NetDriver.poller option ref,
                           byHandle : entry Table.t,
                           byToken : entry Table.t,
                           nextToken : int ref,
                           heap : timer array ref,
                           heapSize : int ref,
                           seq : int ref,
                           liveTimers : int ref,
                           ops : int ref,
                           front : (unit -> unit) list ref,
                           back : (unit -> unit) list ref,
                           watched : int ref,
                           stopped : bool ref}

  val dummyTimer : timer = {at = Time.zeroTime, seq = 0, alive = ref false, fire = fn () => ()}
  val maxTime : Time.time = Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt))

  fun create () =
    Loop {driver = NetDriver.current (), poller = ref NONE, byHandle = Table.new (), byToken = Table.new (),
          nextToken = ref 0, heap = ref (Array.array (16, dummyTimer)), heapSize = ref 0, seq = ref 0,
          liveTimers = ref 0, ops = ref 0, front = ref [], back = ref [], watched = ref 0, stopped = ref false}

  fun stop (Loop {stopped, ...}) = stopped := true
  fun pending (Loop {liveTimers, ops, ...}) = !liveTimers + !ops

  fun defer (Loop {back, ...}, f) = back := f :: !back

  fun pollerOf (Loop {driver, poller, ...}) =
    case !poller of
      SOME p => p
    | NONE => let val p = #poller driver () in poller := SOME p; p end

  (* The loop's time is its driver's (R8), whichever driver is current when
     it is asked. *)
  fun clock (Loop {driver, ...}) = #now driver ()
  fun later (l, d) =
    let val d' = if Time.< (d, Time.zeroTime) then Time.zeroTime else d
    in Time.+ (clock l, d') handle Time.Time => maxTime end
  fun passed (l, deadline) =
    case NetDeadline.instant deadline of
      NONE => false
    | SOME i => not (Time.< (clock l, i))

  (* ---- timers *)
  fun before' (a : timer, b : timer) = Time.< (#at a, #at b) orelse (#at a = #at b andalso #seq a < #seq b)
  fun heapPush (Loop {heap, heapSize, ...}, t) =
    let
      val () = if !heapSize = Array.length (!heap) then
                 let val bigger = Array.array (2 * !heapSize, dummyTimer)
                 in Array.copy {src = !heap, dst = bigger, di = 0}; heap := bigger end
               else ()
      val h = !heap
      fun up i =
        if i = 0 then Array.update (h, 0, t)
        else
          let val parent = (i - 1) div 2
          in if before' (t, Array.sub (h, parent)) then (Array.update (h, i, Array.sub (h, parent)); up parent)
             else Array.update (h, i, t)
          end
    in up (!heapSize); heapSize := !heapSize + 1 end
  fun heapPop (Loop {heap, heapSize, ...}) =
    let
      val h = !heap
      val top = Array.sub (h, 0)
      val n = !heapSize - 1
      val last = Array.sub (h, n)
      fun down i =
        let
          val l = 2 * i + 1 and r = 2 * i + 2
          val smallest = if l < n andalso before' (Array.sub (h, l), last) then l else ~1
          val smallest = if r < n andalso before' (Array.sub (h, r), if smallest < 0 then last else Array.sub (h, smallest))
                         then r else smallest
        in
          if smallest < 0 then Array.update (h, i, last)
          else (Array.update (h, i, Array.sub (h, smallest)); down smallest)
        end
    in heapSize := n; Array.update (h, n, dummyTimer); if n > 0 then down 0 else (); top end
  fun heapTop (Loop {heap, heapSize, ...}) = if !heapSize = 0 then NONE else SOME (Array.sub (!heap, 0))

  fun addTimer (l as Loop {seq, liveTimers, ...}, at, fire) =
    let val alive = ref true
    in
      seq := !seq + 1;
      liveTimers := !liveTimers + 1;
      heapPush (l, {at = at, seq = !seq, alive = alive, fire = fire});
      alive
    end
  fun killTimer (Loop {liveTimers, ...}, alive) = if !alive then (alive := false; liveTimers := !liveTimers - 1) else ()

  fun after (l, d, f) =
    let
      val at = later (l, d)
      val a = addTimer (l, at, fn () => f ())
    in Ticket (fn () => killTimer (l, a)) end

  fun every (l, d, f) =
    let
      val cancelled = ref false
      val current = ref (ref false)
      fun arm () =
        if !cancelled then ()
        else
          let val at = later (l, d)
          in
            current := addTimer (l, at, fn () =>
              if !cancelled then ()
              else
                (f () handle e => (if not (!cancelled) then arm () else (); raise e);
                 if not (!cancelled) then arm () else ()))
          end
    in
      arm ();
      Ticket (fn () => (cancelled := true; killTimer (l, !current)))
    end

  (* the timers due at the start of this turn, fired in (at, seq) order *)
  fun fireTimers (l as Loop {liveTimers, seq, stopped, ...}) =
    let
      val now = clock l
      val cutoff = !seq
      fun go () =
        if !stopped then ()
        else
          case heapTop l of
            NONE => ()
          | SOME t =>
              if not (!(#alive t)) then (ignore (heapPop l); go ())
              else if Time.< (now, #at t) orelse #seq t > cutoff then ()
              else
                (ignore (heapPop l);
                 #alive t := false;
                 liveTimers := !liveTimers - 1;
                 #fire t ();
                 go ())
    in go () end

  fun nextTimer l =
    case heapTop l of
      NONE => NONE
    | SOME t => if !(#alive t) then SOME (#at t) else (ignore (heapPop l); nextTimer l)

  (* ---- entries *)
  fun alive (op' : work) = !(#alive op')

  fun pruneDead (queue : work Queue.t ref) =
    let
      fun go q =
        case Queue.dequeue q of
          NONE => queue := Queue.empty
        | SOME (w, rest) => if alive w then queue := q else go rest
    in go (!queue) end

  fun queueWants (queue : work Queue.t ref) =
    let
      val () = pruneDead queue
      fun scan q =
        case Queue.dequeue q of
          NONE => false
        | SOME (w, rest) => if alive w andalso not (!(#paused w)) then true else scan rest
    in scan (!queue) end

  fun queueHasAlive (queue : work Queue.t ref) =
    let
      val () = pruneDead queue
      fun scan q =
        case Queue.dequeue q of
          NONE => false
        | SOME (w, rest) => if alive w then true else scan rest
    in scan (!queue) end

  fun updateInterest (l as Loop {watched, ...}, e : entry) =
    let
      val want = (if queueWants (#readers e) then NetDriver.readable else 0)
                 + (if queueWants (#writers e) then NetDriver.writable else 0)
    in
      if want <> !(#interest e) then
        (if !(#interest e) = 0 then watched := !watched + 1 else ();
         if want = 0 then watched := !watched - 1 else ();
         #interest e := want;
         #update (pollerOf l) (#sock e, want, #token e))
      else ()
    end

  (* the queue's operations tried in order, until one would wait *)
  fun processQueue (queue : work Queue.t ref) =
    let
      fun go (q, pausedRev) =
        case Queue.dequeue q of
          NONE => queue := Queue.fromList (List.rev pausedRev)
        | SOME (w, rest) =>
            if not (alive w) then go (rest, pausedRev)
            else if !(#paused w) then go (rest, w :: pausedRev)
            else if #try w () then go (rest, pausedRev)
            else
              case pausedRev of
                [] => queue := q
              | _ => queue := Queue.fromList (List.revAppend (pausedRev, Queue.toList q))
    in go (!queue, []) end

  fun process (l, e : entry, readerSide) =
    (processQueue (if readerSide then #readers e else #writers e); updateInterest (l, e))

  fun removeEntry (l as Loop {byHandle, byToken, watched, ...}, e : entry) =
    (if !(#interest e) <> 0 then ((#update (pollerOf l) (#sock e, 0, #token e) handle E.Error _ => ());
                                  watched := !watched - 1; #interest e := 0)
     else ();
     Table.remove (byHandle, #sock e);
     Table.remove (byToken, #token e))

  fun closedError () = {kind = E.Closed, operation = "loop", address = NONE, transferred = 0}

  fun allocToken (byToken, nextToken) =
    let
      fun pick () =
        let
          val token = !nextToken
          val () = nextToken := (token + 1) mod 1073741824
        in
          case Table.find (byToken, token) of
            NONE => token
          | SOME _ => pick ()
        end
    in pick () end

  (* the entry of a handle; `hook` registers what closing the socket does *)
  fun entryOf (l as Loop {byHandle, byToken, nextToken, ...}, h, hook, owned) =
    let
      fun makeOnClose (e : entry) () =
        let val ops = Queue.toList (!(#readers e)) @ Queue.toList (!(#writers e))
        in removeEntry (l, e); List.app (fn w => if alive w then #fail w (closedError ()) else ()) ops end
    in
      case Table.find (byHandle, h) of
        SOME e =>
          (if owned andalso not (!(#owned e)) then
             (#owned e := true; hook (makeOnClose e))
           else ();
           e)
      | NONE =>
          let
            val token = allocToken (byToken, nextToken)
            val e = {sock = h, token = token, owned = ref owned,
                     readers = ref Queue.empty, writers = ref Queue.empty, interest = ref 0}
          in
            Table.insert (byHandle, h, e);
            Table.insert (byToken, token, e);
            if owned then hook (makeOnClose e) else ();
            e
          end
    end

  (* A request of the function k: it completes once (its function called
     in run); cleanup runs where it fails. Releases callback/cleanup refs
     as soon as it settles so buffers are not retained (R3). *)
  fun newRequest (l as Loop {ops, ...}, k : 'a E.outcome -> unit, cleanup : unit -> unit) =
    let
      val live = ref true
      val kRef = ref (SOME k)
      val cleanRef = ref (SOME cleanup)
      val () = ops := !ops + 1
      fun settle (runClean, outcome) =
        if !live then
          let
            val cb = !kRef
            val clean = !cleanRef
          in
            live := false;
            kRef := NONE;
            cleanRef := NONE;
            ops := !ops - 1;
            if runClean then (case clean of SOME f => (f () handle _ => ()) | NONE => ()) else ();
            defer (l, fn () => case cb of SOME f => f outcome | NONE => ())
          end
        else ()
      fun complete outcome = settle (false, outcome)
      fun fail e = settle (true, E.Failed e)
    in (live, complete, fail) end

  (* an operation of a request: attempt gives SOME result when done, NONE
     where it would wait *)
  fun opOf ((live, complete, fail), eager, attempt) : work =
    let
      val attemptRef = ref (SOME attempt)
      fun clear () = attemptRef := NONE
    in
      {alive = live, paused = ref false, eager = eager,
       try = fn () =>
         case !attemptRef of
           NONE => true
         | SOME f =>
             ((case f () of
                 SOME v => (clear (); complete (E.Done v); true)
               | NONE => false)
              handle E.Error e => (clear (); fail e; true)),
       fail = fn e => (clear (); fail e)}
    end

  fun newOp (l, eager, k, attempt, cleanup) =
    opOf (newRequest (l, k, cleanup), eager, attempt)

  (* begin op on the handle's queue, with a deadline *)
  fun enqueue (l, e : entry, readerSide, op' : work, deadline) =
    let
      val queue = if readerSide then #readers e else #writers e
    in
      (* a deadline that has passed ends the operation untried, as the
         driver's blocking calls do (R4) *)
      if passed (l, deadline) then
        (#fail op' {kind = E.TimedOut, operation = "loop", address = NONE, transferred = 0};
         updateInterest (l, e);
         Ticket (fn () => ()))
      else
        let
          val first = not (queueHasAlive queue)
          val timer =
            case NetDeadline.instant deadline of
              NONE => ref false
            | SOME at => addTimer (l, at, fn () =>
                (#fail op' {kind = E.TimedOut, operation = "loop", address = NONE, transferred = 0};
                 pruneDead queue;
                 updateInterest (l, e)))
          (* the deadline's timer ends with the operation, so that `run` does
             not wait for it *)
          val op'' = {alive = #alive op', paused = #paused op', eager = #eager op',
                      try = fn () => (#try op' () before (if alive op' then () else killTimer (l, timer))),
                      fail = fn err => (killTimer (l, timer); #fail op' err)}
          val () = queue := Queue.enqueue (!queue, op'')
          val () = if first andalso #eager op'' then process (l, e, readerSide) else updateInterest (l, e)
        in
          Ticket (fn () => (killTimer (l, timer);
                            #fail op'' {kind = E.Cancelled, operation = "loop", address = NONE, transferred = 0};
                            pruneDead queue;
                            updateInterest (l, e)))
        end
    end

  fun deferredOutcome (l as Loop {ops, ...}, outcome : 'a E.outcome, k : 'a E.outcome -> unit,
                       onCancel : unit -> unit, cancelErr : E.error) =
    let
      val live = ref true
      val kRef = ref (SOME k)
      val () = ops := !ops + 1
      val () =
        defer (l, fn () =>
          if !live then
            let val cb = !kRef
            in
              live := false;
              kRef := NONE;
              ops := !ops - 1;
              case cb of SOME f => f outcome | NONE => ()
            end
          else ())
    in
      Ticket (fn () =>
        if !live then
          let val cb = !kRef
          in
            live := false;
            kRef := NONE;
            (onCancel () handle _ => ());
            defer (l, fn () => (ops := !ops - 1; case cb of SOME f => f (E.Failed cancelErr) | NONE => ()))
          end
        else ())
    end

  fun ticket f =
    let val called = ref false
    in Ticket (fn () => if !called then () else (called := true; f ())) end

  fun cancel (Ticket f) = f ()

  (* ---- running *)
  fun runReady (Loop {front, back, stopped, ...}) =
    let
      fun go () =
        if !stopped then ()
        else
          case !front of
            f :: rest => (front := rest; f (); go ())
          | [] => (case !back of [] => () | b => (front := List.rev b; back := []; go ()))
    in go () end

  fun idle (Loop {front, back, ops, liveTimers, ...}) =
    null (!front) andalso null (!back) andalso !ops = 0 andalso !liveTimers = 0

  fun turn (l as Loop {driver, byToken, front, back, watched, ...}, cap) =
    let
      val deadline =
        NetDeadline.earlier
          (cap,
           if not (null (!front) andalso null (!back)) then NetDeadline.at (clock l)
           else case nextTimer l of SOME at => NetDeadline.at at | NONE => NetDeadline.never)
      val readMask = Word.fromInt (NetDriver.readable + NetDriver.hangup + NetDriver.failed)
      val writeMask = Word.fromInt (NetDriver.writable + NetDriver.hangup + NetDriver.failed)
      val () =
        if !watched = 0 then (if NetDeadline.instant deadline = NONE then () else #sleep driver deadline)
        else
          List.app (fn (token, ev) =>
                      let val evW = Word.fromInt ev
                      in
                        case Table.find (byToken, token) of
                          NONE => ()
                        | SOME e =>
                            (if Word.andb (evW, readMask) <> 0w0
                             then process (l, e, true) else ();
                             if Word.andb (evW, writeMask) <> 0w0
                             then (case Table.find (byToken, token) of
                                     SOME e' => process (l, e', false)
                                   | NONE => ())
                             else ())
                      end)
                   (#wait (pollerOf l) (deadline, 128))
    in fireTimers l end

  (* run until nothing is left, stop, or the deadline d: the deadline caps
     each wait and is no timer, which would keep the loop from being idle *)
  fun runWithin (l as Loop {stopped, ...}, d) =
    let
      fun go () =
        (runReady l;
         if !stopped orelse idle l orelse passed (l, d) then () else (turn (l, d); go ()))
    in stopped := false; go () end

  fun run l = runWithin (l, NetDeadline.never)
  fun runUntil (l, d) = runWithin (l, d)

  fun runOnce (l as Loop {stopped, ...}, d) =
    (stopped := false;
     runReady l;
     if !stopped orelse idle l then () else (turn (l, d); runReady l))

  (* ---- operations *)
  fun connHook c = fn f => NetConnImpl.whenClosed (c, f)
  fun udpHook s = fn f => UdpImpl.whenClosed (s, f)

  fun read (l, c, sl, k) =
    let
      val h = NetConnImpl.handleOf (c, "read")
      val d = NetConnImpl.driverOf c
      val e = entryOf (l, h, connHook c, true)
      val op' = newOp (l, true, k, fn () => if Word8ArraySlice.length sl = 0 then SOME 0 else #tryRecv d (h, sl),
                       fn () => ())
    in enqueue (l, e, true, op', NetConnImpl.readDeadlineOf c) end

  fun drop (slices, 0) = slices
    | drop ([], _) = []
    | drop (sl :: rest, n) =
        let val k = Word8VectorSlice.length sl
        in if n >= k then drop (rest, n - k) else Word8VectorSlice.subslice (sl, n, NONE) :: rest end
  fun firstPieces (slices, k) = if k = 0 then [] else case slices of [] => [] | s :: r => s :: firstPieces (r, k - 1)

  fun write (l, c, slices, k) =
    let
      val h = NetConnImpl.handleOf (c, "write")
      val d = NetConnImpl.driverOf c
      val e = entryOf (l, h, connHook c, true)
      val left = ref (List.filter (fn sl => Word8VectorSlice.length sl > 0) slices)
      val moved = ref 0
      fun attempt () =
        case !left of
          [] => SOME ()
        | pieces =>
            (case #trySend d (h, firstPieces (pieces, 1024)) of
               NONE => NONE
             | SOME n =>
                 if n <= 0 then NONE
                 else (left := drop (pieces, n); moved := !moved + n; attempt ()))
            handle E.Error {kind, operation, address, transferred} =>
              raise E.Error {kind = kind, operation = operation, address = address, transferred = !moved + transferred}
      val baseOp = newOp (l, true, k, attempt, fn () => ())
      val op' = {alive = #alive baseOp, paused = #paused baseOp, eager = #eager baseOp,
                 try = #try baseOp,
                 fail = fn {kind, operation, address, transferred} =>
                   #fail baseOp {kind = kind, operation = operation, address = address,
                                 transferred = !moved + transferred}}
    in enqueue (l, e, false, op', NetConnImpl.writeDeadlineOf c) end

  fun recvFrom (l, s, sl, k) =
    let
      val h = UdpImpl.handleOf (s, "receive")
      val d = UdpImpl.driverOf s
      val e = entryOf (l, h, udpHook s, true)
      val op' = newOp (l, true, k, fn () => #tryRecvFrom d (h, sl), fn () => ())
    in enqueue (l, e, true, op', UdpImpl.readDeadlineOf s) end

  fun sendTo (l, s, a, sl, k) =
    let
      val h = UdpImpl.handleOf (s, "send")
      val d = UdpImpl.driverOf s
      val e = entryOf (l, h, udpHook s, true)
      fun attempt () =
        case #trySendTo d (h, a, sl) of
          NONE => NONE
        | SOME n => if n < Word8VectorSlice.length sl
                    then raise E.Error {kind = E.MessageTooLong, operation = "send", address = SOME a, transferred = n}
                    else SOME ()
      val op' = newOp (l, true, k, attempt, fn () => ())
    in enqueue (l, e, false, op', UdpImpl.writeDeadlineOf s) end

  fun acceptOn (l, listener, k, each) =
    let
      val d = NetConnImpl.listenerDriver listener
      val handles = NetConnImpl.listenerHandles listener
      val () = if null handles then E.raiseKind (E.Closed, "accept", NONE) else ()
      fun hook f = NetConnImpl.whenListenerClosed (listener, f)
      val entries = List.map (fn h => entryOf (l, h, hook, true)) handles
      val pauseTimers = List.map (fn _ => ref (ref false)) handles
      fun updateAll () = List.app (fn e => updateInterest (l, e)) entries
      fun killPauses () = List.app (fn r => killTimer (l, !r)) pauseTimers
      (* one request for every socket of the listener: one accept *)
      val (live, complete, fail) = newRequest (l, k, fn () => (killPauses (); updateAll ()))
      val backoff = ref (Time.fromMilliseconds 1)
      fun one (h, e, myTimer) =
        let
          val paused = ref false
          fun pause () =
            if not (!live) then ()
            else
              (paused := true;
               updateInterest (l, e);
               killTimer (l, !myTimer);
               myTimer := addTimer (l, later (l, !backoff),
                                    fn () => if !live then (paused := false; process (l, e, true)) else ());
               backoff := (if Time.< (!backoff, Time.fromSeconds 1)
                           then Time.fromMilliseconds (2 * Time.toMilliseconds (!backoff)) else Time.fromSeconds 1))
          fun attempt () =
            if not each then Option.map (fn (c, peer) => NetConnImpl.make (d, c, SOME peer)) (#tryAccept d h)
            else
              let
                fun loop 0 = NONE
                  | loop left =
                      case #tryAccept d h of
                        SOME (c, peer) =>
                          let val conn = NetConnImpl.make (d, c, SOME peer)
                          in
                            backoff := Time.fromMilliseconds 1;
                            defer (l, fn () => if !live then k (E.Done conn) else NetConnImpl.close conn);
                            loop (left - 1)
                          end
                      | NONE => NONE
              in
                loop 64
                handle E.Error (err as {kind = E.TooManyOpen, ...}) =>
                  (defer (l, fn () => if !live then k (E.Failed err) else ()); pause (); NONE)
              end
          val completeAndClear = fn out => (complete out; updateAll ())
          val base = opOf ((live, completeAndClear, fail), true, attempt)
          val op' = {alive = #alive base, paused = paused, eager = true, try = #try base, fail = #fail base}
        in enqueue (l, e, true, op', NetDeadline.never) end
      fun zip3 ([], [], []) = []
        | zip3 (x :: xs, y :: ys, z :: zs) = (x, y, z) :: zip3 (xs, ys, zs)
        | zip3 _ = []
      val tickets = List.map one (zip3 (handles, entries, pauseTimers))
    in
      Ticket (fn () => (killPauses (); List.app cancel tickets; updateAll ()))
    end

  fun accept (l, listener, k) = acceptOn (l, listener, k, false)
  fun acceptEach (l, listener, k) = acceptOn (l, listener, k, true)

  fun domainOf (SockAddr.Ip {addr, ...}) = (case IpAddr.version addr of IpAddr.V4 => NetDriver.Inet | IpAddr.V6 => NetDriver.Inet6)
    | domainOf _ = NetDriver.Local

  (* a connection made by the driver d: the current one when the operation
     was begun *)
  fun connectBy (l, d : NetDriver.t, {remote, deadline, settings}, k) =
    let
      val cancelErr = {kind = E.Cancelled, operation = "connect", address = SOME remote, transferred = 0}
    in
      if passed (l, deadline) then
        deferredOutcome (l, E.Failed {kind = E.TimedOut, operation = "connect", address = SOME remote, transferred = 0},
                         k, fn () => (), cancelErr)
      else
        let
          val sockRes =
            (let
               val h = #socket d (domainOf remote, NetDriver.Stream, case remote of SockAddr.Ip _ => 6 | _ => 0)
               val () = (List.app (fn s => SockOpt.apply (s, d, h)) settings) handle ex => (#close d h handle _ => (); raise ex)
               val started = (#startConnect d (h, remote)) handle ex => (#close d h handle _ => (); raise ex)
             in E.Done (h, started) end)
            handle E.Error err => E.Failed err
        in
          case sockRes of
            E.Failed err => deferredOutcome (l, E.Failed err, k, fn () => (), cancelErr)
          | E.Done (h, true) =>
              let val c = NetConnImpl.make (d, h, SOME remote)
              in deferredOutcome (l, E.Done c, k, fn () => NetConnImpl.close c, cancelErr) end
          | E.Done (h, false) =>
              let
                val e = entryOf (l, h, fn _ => (), false)
                fun finish () = (removeEntry (l, e); NetConnImpl.make (d, h, SOME remote))
                fun attempt () = (#finishConnect d (h, remote); SOME (finish ()))
                val op' = newOp (l, false, k, attempt, fn () => (removeEntry (l, e); #close d h handle _ => ()))
              in enqueue (l, e, false, op', deadline) end
        end
    end

  fun connect (l, args, k) = connectBy (l, NetDriver.current (), args, k)

  fun connectHost (l as Loop {ops, ...}, {host, port, resolver, deadline}, k) =
    let
      val cancelErr = {kind = E.Cancelled, operation = "connect " ^ host, address = NONE, transferred = 0}
    in
      if passed (l, deadline) then
        deferredOutcome (l, E.Failed {kind = E.TimedOut, operation = "connect " ^ host, address = NONE, transferred = 0},
                         k, fn () => (), cancelErr)
      else
        let
          (* every attempt is the current driver's at the call, though the
             timer that begins it fires later, when another may be current *)
          val d = NetDriver.current ()
          val lookupRes =
            (case NetResolver.lookup (resolver, {host = host, family = NetResolver.AnyFamily, deadline = deadline}) of
               [] => E.Failed {kind = E.NameNotFound, operation = "connect " ^ host, address = NONE, transferred = 0}
             | found =>
                 let
                   val v = IpAddr.version (hd found)
                   val (same, other) = List.partition (fn a => IpAddr.version a = v) found
                   fun merge ([], ys) = ys
                     | merge (xs, []) = xs
                     | merge (x :: xs, y :: ys) = x :: y :: merge (xs, ys)
                 in E.Done (merge (same, other)) end)
            handle E.Error err => E.Failed err
        in
          case lookupRes of
            E.Failed err => deferredOutcome (l, E.Failed err, k, fn () => (), cancelErr)
          | E.Done addrs =>
              let
                val pendingAddrs = ref addrs
                val finished = ref false
                val flying = ref 0
                val lastError = ref NONE
                val tickets = ref []
                val timer = ref (ref false)
                fun stopAll () = (killTimer (l, !timer); List.app cancel (!tickets); tickets := [])
                fun conclude outcome = if !finished then () else (finished := true; stopAll (); k outcome)
                fun startNext () =
                  if !finished then ()
                  else if passed (l, deadline) then
                    (pendingAddrs := [];
                     killTimer (l, !timer);
                     if !flying = 0 then
                       conclude (E.Failed {kind = E.TimedOut, operation = "connect " ^ host, address = NONE, transferred = 0})
                     else ())
                  else
                    case !pendingAddrs of
                      [] => ()
                    | a :: rest =>
                        (pendingAddrs := rest;
                         flying := !flying + 1;
                         tickets := connectBy (l, d, {remote = SockAddr.ip (a, port), deadline = deadline, settings = []}, attempted) :: !tickets;
                         armTimer ())
                and attempted (E.Done c) = if !finished then NetConnImpl.close c else conclude (E.Done c)
                  | attempted (E.Failed err) =
                      (flying := !flying - 1;
                       if !finished then ()
                       else
                         (if #kind err <> E.Cancelled then lastError := SOME err else ();
                          afterFailure ()))
                and afterFailure () =
                  if !finished then ()
                  else if passed (l, deadline) then
                    (pendingAddrs := [];
                     killTimer (l, !timer);
                     if !flying = 0 then
                       conclude (E.Failed {kind = E.TimedOut, operation = "connect " ^ host, address = NONE, transferred = 0})
                     else ())
                  else if not (null (!pendingAddrs)) then startNext ()
                  else if !flying = 0 then
                    conclude (E.Failed (getOpt (!lastError, {kind = E.Refused, operation = "connect " ^ host, address = NONE, transferred = 0})))
                  else ()
                and armTimer () =
                  (killTimer (l, !timer);
                   if null (!pendingAddrs) orelse !finished then ()
                   else timer := addTimer (l, later (l, Tcp.defaultAttemptDelay),
                                           fn () => if !finished then () else startNext ()))
              in
                startNext ();
                Ticket (fn () =>
                  if !finished then ()
                  else (finished := true;
                        stopAll ();
                        ops := !ops + 1;
                        defer (l, fn () => (ops := !ops - 1; k (E.Failed cancelErr)))))
              end
        end
    end

  fun watch (l as Loop {ops, ...}, iod, {read = r, write = w}, f) =
    if not r andalso not w then Ticket (fn () => ())
    else
      let
        val fd = case Posix.FileSys.iodToFD iod of
                   SOME fd => SysWord.toInt (Posix.FileSys.fdToWord fd)
                 | NONE => E.raiseKind (E.Unsupported, "watch", NONE)
        val e = entryOf (l, fd, fn _ => (), false)
        fun add readerSide =
          let
            val live = ref true
            val () = ops := !ops + 1
            val op' = {alive = live, paused = ref false, eager = false,
                       try = fn () => (f (); false),
                       fail = fn _ => if !live then (live := false; ops := !ops - 1) else ()}
            val queue = if readerSide then #readers e else #writers e
          in queue := Queue.enqueue (!queue, op'); op' end
        val added = (if r then [add true] else []) @ (if w then [add false] else [])
        val () = updateInterest (l, e)
      in
        Ticket (fn () =>
          (List.app (fn w => #fail w (closedError ())) added;
           pruneDead (#readers e);
           pruneDead (#writers e);
           if not (!(#owned e)) andalso not (queueHasAlive (#readers e)) andalso not (queueHasAlive (#writers e))
           then removeEntry (l, e)
           else updateInterest (l, e)))
      end
end
