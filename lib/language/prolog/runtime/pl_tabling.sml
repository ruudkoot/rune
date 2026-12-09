(* SLG tabling runtime engine: variant tabling, answer subsumption, WFS,
   and incremental dependency graph maintenance (pl_tabling_sig.sml).

   Implements: PL_TABLING *)
structure PlTabling : PL_TABLING =
struct
  type entry_id = int

  datatype status = Fresh | Active | Complete | Invalid

  datatype subsumption =
      SubVariant
    | SubLattice of Wam.pi
    | SubMin
    | SubMax
    | SubSum
    | SubPo of Wam.pi
    | SubFirst
    | SubLast

  datatype delay_lit =
      PosDelay of entry_id * int
    | NegDelay of entry_id

  datatype truth_val = TruthTrue | TruthFalse | TruthUndefined

  type answer_rec = {
    idx : int,
    key : string,
    skel : PlTerm.term vector,
    delayLists : delay_lit list list ref
  }

  type consumer = {
    contBlob : PlTerm.term,
    targetVars : PlTerm.term vector,
    delayCtx : delay_lit list,
    nextAnsIdx : int ref,
    ownerMeta : PlTerm.term
  }

  type scc_meta = {
    dfn : int ref,
    lowlink : int ref,
    leader : int ref,
    inStack : bool ref
  }

  datatype add_answer_result =
      AnswerNew of int
    | AnswerDup of int
    | AnswerUpgraded of int
    | AnswerUpdated of int
    | AnswerFalsified
    | AnswerNeedsJoin of int * PlTerm.term * PlTerm.term * Wam.pi

  type residual_clause = {
    entryId : entry_id,
    pi : Wam.pi,
    callSkel : PlTerm.term vector,
    ansIdx : int,
    answerSkel : PlTerm.term vector,
    delayLists : delay_lit list list
  }

  type entry_rec = {
    id : entry_id,
    pi : Wam.pi,
    callKey : string,
    callSkel : PlTerm.term vector,
    subsumption : subsumption,
    incremental : bool,
    status : status ref,
    deleted : bool ref,
    answers : answer_rec list ref,
    nextAnsIdx : int ref,
    consumers : consumer list ref,
    scc : scc_meta,
    (* WFS reverse waiter indices *)
    posWaiters : (int * entry_id * int) list ref,
    negWaiters : (entry_id * int) list ref,
    notifiedTrue : bool ref,
    notifiedFailed : bool ref,
    (* IDG metadata *)
    depPis : Wam.pi list ref,
    depEntries : entry_id list ref,
    dependents : entry_id list ref,
    invalid : bool ref,
    directlyInvalid : bool ref,
    prevAnswerKeys : string list ref
  }

  type state = {
    entries : entry_rec option array ref,
    nextId : int ref,
    buckets : (string * entry_id) list array ref
  }

  val initBuckets = 127

  fun hashStr (s : string) : word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then h
        else
          let val c = Word.fromInt (Char.ord (String.sub (s, i))) in
            go (i + 1, Word.* (Word.xorb (h, c), 0w16777619))
          end
    in
      go (0, 0w2166136261)
    end

  fun bucketIdx (s : string, len : int) : int =
    Word.toInt (Word.mod (hashStr s, Word.fromInt len))

  fun create () : state =
    {entries = ref (Array.array (32, NONE)),
     nextId = ref 0,
     buckets = ref (Array.array (initBuckets, []))}

  (* ---- Cycle-safe variant canonicalization ---- *)

  fun derefLastVar (t : PlTerm.term) : PlTerm.term =
    case t of
      PlTerm.Var cell =>
        (case !cell of
           PlTerm.Bound (v as PlTerm.Var _) => derefLastVar v
         | _ => t)
    | _ => t

  fun canonicalize (plSt : PlTerm.state, args : PlTerm.term vector) : string * PlTerm.term vector =
    let
      val _ = plSt
      val saved : (PlTerm.binding ref * PlTerm.binding) list ref = ref []
      val varCells : (PlTerm.binding ref * int) list ref = ref []
      val varTerms : PlTerm.term list ref = ref []
      val nextVar = ref 0
      val chunks : string list ref = ref []

      fun emit s = chunks := s :: !chunks

      fun restoreAll [] = ()
        | restoreAll ((c, b) :: rest) = (c := b; restoreAll rest)

      fun lookupVar cell =
        let
          fun go [] = NONE
            | go ((c, idx) :: rest) = if c = cell then SOME idx else go rest
        in
          go (!varCells)
        end

      fun visit t =
        case derefLastVar t of
          v as PlTerm.Var cell =>
            (case !cell of
               PlTerm.Unbound (idx, ~1, _) =>
                 emit ("C" ^ Int.toString idx ^ ";")
             | PlTerm.Unbound _ =>
                 (case lookupVar cell of
                    SOME idx => emit ("V" ^ Int.toString idx ^ ";")
                  | NONE =>
                      let val idx = !nextVar in
                        nextVar := idx + 1;
                        varCells := (cell, idx) :: !varCells;
                        varTerms := v :: !varTerms;
                        emit ("V" ^ Int.toString idx ^ ";")
                      end)
             | old as PlTerm.Bound inner =>
                 let
                   val idx = List.length (!saved)
                   val () = saved := (cell, old) :: !saved
                   val () = cell := PlTerm.Unbound (idx, ~1, PlTerm.AttrNil)
                   val () = visit inner
                 in
                   cell := old
                 end)
        | PlTerm.Atom aid => emit ("A" ^ Int.toString aid ^ ";")
        | PlTerm.Int z => emit ("I" ^ IntInf.toString z ^ ";")
        | PlTerm.Float r =>
            let val signTag = if Real.signBit r then "-" else "+" in
              emit ("F" ^ signTag ^ Real.toString r ^ ";")
            end
        | PlTerm.Rat (p, q) => emit ("R" ^ IntInf.toString p ^ "/" ^ IntInf.toString q ^ ";")
        | PlTerm.String s => emit ("S" ^ Int.toString (String.size s) ^ ":" ^ s ^ ";")
        | PlTerm.Blob (k, h) => emit ("B" ^ Int.toString k ^ ":" ^ Int.toString h ^ ";")
        | PlTerm.List (h, tl) => (emit "L("; visit h; visit tl; emit ")")
        | PlTerm.Str1 (fid, a1) => (emit ("T" ^ Int.toString fid ^ "("); visit a1; emit ")")
        | PlTerm.Str2 (fid, a1, a2) => (emit ("T" ^ Int.toString fid ^ "("); visit a1; visit a2; emit ")")
        | PlTerm.Str3 (fid, a1, a2, a3) =>
            (emit ("T" ^ Int.toString fid ^ "("); visit a1; visit a2; visit a3; emit ")")
        | PlTerm.Str (fid, xs) =>
            let
              val n = Vector.length xs
              fun loop i = if i >= n then () else (visit (Vector.sub (xs, i)); loop (i + 1))
            in
              emit ("T" ^ Int.toString fid ^ "(");
              loop 0;
              emit ")"
            end
        | PlTerm.Dict (tag, kvsRef) =>
            let
              val kvs = !kvsRef
              val n = Vector.length kvs
              fun loop i =
                if i >= n then ()
                else
                  let val (k, v) = Vector.sub (kvs, i) in
                    emit (Int.toString k ^ ":");
                    visit v;
                    loop (i + 1)
                  end
            in
              emit "D(";
              visit tag;
              loop 0;
              emit ")"
            end

      val n = Vector.length args
      fun loop i = if i >= n then () else (visit (Vector.sub (args, i)); loop (i + 1))
      val () = (loop 0) handle ex => (restoreAll (!saved); raise ex)
      val () = restoreAll (!saved)
    in
      (String.concat (List.rev (!chunks)), Vector.fromList (List.rev (!varTerms)))
    end

  fun isVariant (plSt : PlTerm.state, t1 : PlTerm.term, t2 : PlTerm.term) : bool =
    let
      val (k1, _) = canonicalize (plSt, Vector.fromList [t1])
      val (k2, _) = canonicalize (plSt, Vector.fromList [t2])
    in
      k1 = k2
    end

  (* ---- Internal entry storage helpers ---- *)

  fun fullKey (pi : Wam.pi, argKey : string) : string =
    Wam.piToString pi ^ "|" ^ argKey

  fun getEntryOpt (tbl : state, id : entry_id) : entry_rec option =
    let val arr = !(#entries tbl) in
      if id < 0 orelse id >= Array.length arr then NONE
      else
        case Array.sub (arr, id) of
          SOME e => if !(#deleted e) then NONE else SOME e
        | NONE => NONE
    end

  fun getEntry (tbl : state, id : entry_id) : entry_rec =
    case getEntryOpt (tbl, id) of
      SOME e => e
    | NONE => raise Subscript

  fun growEntries (tbl : state, needed : int) : unit =
    let
      val old = !(#entries tbl)
      val n = Array.length old
    in
      if needed < n then ()
      else
        let
          fun nextCap c = if needed < c then c else nextCap (c * 2)
          val sz = nextCap (if n < 32 then 32 else n)
          val next = Array.array (sz, NONE)
          fun cp i =
            if i >= n then ()
            else (Array.update (next, i, Array.sub (old, i)); cp (i + 1))
        in
          cp 0;
          #entries tbl := next
        end
    end

  fun lookupByFullKey (tbl : state, fk : string) : entry_rec option =
    let
      val bs = !(#buckets tbl)
      val idx = bucketIdx (fk, Array.length bs)
      fun find [] = NONE
        | find ((k, id) :: rest) =
            if k = fk then
              (case getEntryOpt (tbl, id) of
                 SOME e => SOME e
               | NONE => find rest)
            else find rest
    in
      find (Array.sub (bs, idx))
    end

  fun lookup (tbl : state, plSt : PlTerm.state, pi : Wam.pi, args : PlTerm.term vector) : entry_id option =
    let
      val (ak, _) = canonicalize (plSt, args)
    in
      Option.map #id (lookupByFullKey (tbl, fullKey (pi, ak)))
    end

  fun copyVec (plSt : PlTerm.state, v : PlTerm.term vector) : PlTerm.term vector =
    let
      val ls = Vector.foldr op :: [] v
      val copied = PlTerm.copyTerms plSt ls
    in
      Vector.fromList copied
    end

  fun lookupOrCreate (tbl : state, plSt : PlTerm.state, pi : Wam.pi,
                      args : PlTerm.term vector, spec : subsumption, incremental : bool)
                     : entry_id * PlTerm.term vector * status =
    let
      val (ak, callVars) = canonicalize (plSt, args)
      val fk = fullKey (pi, ak)
    in
      case lookupByFullKey (tbl, fk) of
        SOME e => (#id e, callVars, !(#status e))
      | NONE =>
          let
            val id = !(#nextId tbl)
            val () = #nextId tbl := id + 1
            val () = growEntries (tbl, id)
            val entry : entry_rec = {
              id = id,
              pi = pi,
              callKey = fk,
              callSkel = copyVec (plSt, args),
              subsumption = spec,
              incremental = incremental,
              status = ref Fresh,
              deleted = ref false,
              answers = ref [],
              nextAnsIdx = ref 0,
              consumers = ref [],
              scc = {dfn = ref ~1, lowlink = ref ~1, leader = ref id, inStack = ref false},
              posWaiters = ref [],
              negWaiters = ref [],
              notifiedTrue = ref false,
              notifiedFailed = ref false,
              depPis = ref [],
              depEntries = ref [],
              dependents = ref [],
              invalid = ref false,
              directlyInvalid = ref false,
              prevAnswerKeys = ref []
            }
            val () = Array.update (!(#entries tbl), id, SOME entry)
            val bs = !(#buckets tbl)
            val bIdx = bucketIdx (fk, Array.length bs)
            val () = Array.update (bs, bIdx, (fk, id) :: Array.sub (bs, bIdx))
          in
            (id, callVars, Fresh)
          end
    end

  fun status (tbl, id) = !(#status (getEntry (tbl, id)))
  fun setStatus (tbl, id, st) = #status (getEntry (tbl, id)) := st
  fun entryPi (tbl, id) = #pi (getEntry (tbl, id))
  fun entryCallSkel (tbl, id) = #callSkel (getEntry (tbl, id))
  fun entryScc (tbl, id) = #scc (getEntry (tbl, id))

  fun allEntries (tbl : state) : entry_id list =
    let
      val arr = !(#entries tbl)
      val n = !(#nextId tbl)
      fun go (i, acc) =
        if i >= n then List.rev acc
        else
          case Array.sub (arr, i) of
            SOME e => if !(#deleted e) then go (i + 1, acc) else go (i + 1, #id e :: acc)
          | NONE => go (i + 1, acc)
    in
      go (0, [])
    end

  (* ---- Answer inspection and WFS helpers ---- *)

  fun answerTruth (a : answer_rec) : truth_val =
    case !(#delayLists a) of
      [] => TruthFalse
    | [[]] => TruthTrue
    | _ => TruthUndefined

  fun findAnswer (e : entry_rec, aIdx : int) : answer_rec option =
    List.find (fn a => #idx a = aIdx) (!(#answers e))

  fun answers (tbl : state, id : entry_id) : answer_rec list =
    let val e = getEntry (tbl, id) in
      List.filter (fn a => answerTruth a <> TruthFalse) (!(#answers e))
    end

  fun unconditionalAnswers (tbl : state, id : entry_id) : answer_rec list =
    let val e = getEntry (tbl, id) in
      List.filter (fn a => answerTruth a = TruthTrue) (!(#answers e))
    end

  fun hasUnconditionalAnswer (tbl : state, id : entry_id) : bool =
    case getEntryOpt (tbl, id) of
      NONE => false
    | SOME e => List.exists (fn a => answerTruth a = TruthTrue) (!(#answers e))

  fun hasAnyLiveAnswer (e : entry_rec) : bool =
    List.exists (fn a => answerTruth a <> TruthFalse) (!(#answers e))

  fun isCompletelyFailed (tbl : state, id : entry_id) : bool =
    case getEntryOpt (tbl, id) of
      NONE => true
    | SOME e => !(#status e) = Complete andalso not (hasAnyLiveAnswer e)

  (* ---- WFS simplification worklist ---- *)

  datatype simp_event =
      SimpAnsTrue of entry_id * int
    | SimpAnsFalse of entry_id * int
    | SimpSubgoalTrue of entry_id
    | SimpSubgoalFailed of entry_id

  fun delayLitEq (PosDelay (e1, a1), PosDelay (e2, a2)) = e1 = e2 andalso a1 = a2
    | delayLitEq (NegDelay e1, NegDelay e2) = e1 = e2
    | delayLitEq _ = false

  fun litInList (lit : delay_lit, lits : delay_lit list) : bool =
    List.exists (fn x => delayLitEq (x, lit)) lits

  fun dedupLits (lits : delay_lit list) : delay_lit list =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: xs, acc) =
            if litInList (x, acc) then go (xs, acc) else go (xs, x :: acc)
    in
      go (lits, [])
    end

  (* Returns true if dl1 is a subset of dl2 (so dl1 subsumes dl2). *)
  fun delaySubsumes (dl1 : delay_lit list, dl2 : delay_lit list) : bool =
    List.all (fn x => litInList (x, dl2)) dl1

  fun registerWaiters (tbl : state, wE : entry_id, wA : int, dl : delay_lit list) : unit =
    List.app (fn lit =>
      case lit of
        PosDelay (depE, depA) =>
          (case getEntryOpt (tbl, depE) of
             SOME de =>
               if not (List.exists (fn (a, we, wa) => a = depA andalso we = wE andalso wa = wA) (!(#posWaiters de))) then
                 #posWaiters de := (depA, wE, wA) :: !(#posWaiters de)
               else ()
           | NONE => ())
      | NegDelay depE =>
          (case getEntryOpt (tbl, depE) of
             SOME de =>
               if not (List.exists (fn (we, wa) => we = wE andalso wa = wA) (!(#negWaiters de))) then
                 #negWaiters de := (wE, wA) :: !(#negWaiters de)
               else ()
           | NONE => ())) dl

  fun runSimplification (tbl : state, initialEvents : simp_event list) : unit =
    let
      val queue : simp_event list ref = ref initialEvents
      fun enqueue ev = queue := ev :: !queue

      fun removeLitFromAnswer (wE : entry_id, wA : int, lit : delay_lit) : unit =
        case getEntryOpt (tbl, wE) of
          NONE => ()
        | SOME we =>
            (case findAnswer (we, wA) of
               NONE => ()
             | SOME wa =>
                 if answerTruth wa <> TruthUndefined then ()
                 else
                   let
                     val dls' = List.map (fn dl => List.filter (fn x => not (delayLitEq (x, lit))) dl) (!(#delayLists wa))
                   in
                     if List.exists List.null dls' then
                       (#delayLists wa := [[]];
                        enqueue (SimpAnsTrue (wE, wA));
                        if not (!(#notifiedTrue we)) then
                          (#notifiedTrue we := true; enqueue (SimpSubgoalTrue wE))
                        else ())
                     else
                       #delayLists wa := dls'
                   end)

      fun falsifyLitInAnswer (wE : entry_id, wA : int, lit : delay_lit) : unit =
        case getEntryOpt (tbl, wE) of
          NONE => ()
        | SOME we =>
            (case findAnswer (we, wA) of
               NONE => ()
             | SOME wa =>
                 if answerTruth wa <> TruthUndefined then ()
                 else
                   let
                     val dls' = List.filter (fn dl => not (litInList (lit, dl))) (!(#delayLists wa))
                   in
                     #delayLists wa := dls';
                     if List.null dls' then enqueue (SimpAnsFalse (wE, wA)) else ()
                   end)

      fun loop () =
        case !queue of
          [] => ()
        | ev :: rest =>
            (queue := rest;
             (case ev of
                SimpAnsTrue (eId, aIdx) =>
                  (case getEntryOpt (tbl, eId) of
                     NONE => ()
                   | SOME e =>
                       List.app (fn (dA, wE, wA) =>
                         if dA = aIdx then removeLitFromAnswer (wE, wA, PosDelay (eId, aIdx))
                         else ()) (!(#posWaiters e)))
              | SimpAnsFalse (eId, aIdx) =>
                  (case getEntryOpt (tbl, eId) of
                     NONE => ()
                   | SOME e =>
                       (List.app (fn (dA, wE, wA) =>
                          if dA = aIdx then falsifyLitInAnswer (wE, wA, PosDelay (eId, aIdx))
                          else ()) (!(#posWaiters e));
                        if !(#status e) = Complete andalso not (hasAnyLiveAnswer e)
                           andalso not (!(#notifiedFailed e)) then
                          (#notifiedFailed e := true;
                           enqueue (SimpSubgoalFailed eId))
                        else ()))
              | SimpSubgoalTrue eId =>
                  (case getEntryOpt (tbl, eId) of
                     NONE => ()
                   | SOME e =>
                       List.app (fn (wE, wA) =>
                         falsifyLitInAnswer (wE, wA, NegDelay eId)) (!(#negWaiters e)))
              | SimpSubgoalFailed eId =>
                  (case getEntryOpt (tbl, eId) of
                     NONE => ()
                   | SOME e =>
                       List.app (fn (wE, wA) =>
                         removeLitFromAnswer (wE, wA, NegDelay eId)) (!(#negWaiters e))));
             loop ())
    in
      loop ()
    end

  (* Pre-simplify a delay list against already-known true/failed subgoals.
     Returns NONE if falsified, SOME simplifiedLits otherwise. *)
  fun presimplifyDelayList (tbl : state, dl : delay_lit list) : delay_lit list option =
    let
      fun go ([], acc) = SOME (List.rev acc)
        | go (lit :: rest, acc) =
            case lit of
              PosDelay (depE, depA) =>
                (case getEntryOpt (tbl, depE) of
                   NONE => NONE
                 | SOME de =>
                     (case findAnswer (de, depA) of
                        NONE => if !(#status de) = Complete then NONE else go (rest, lit :: acc)
                      | SOME da =>
                          (case answerTruth da of
                             TruthTrue => go (rest, acc)
                           | TruthFalse => NONE
                           | TruthUndefined => go (rest, lit :: acc))))
            | NegDelay depE =>
                if hasUnconditionalAnswer (tbl, depE) then NONE
                else if isCompletelyFailed (tbl, depE) then go (rest, acc)
                else go (rest, lit :: acc)
    in
      go (dedupLits dl, [])
    end

  (* ---- Numeric/order helpers for answer subsumption ---- *)

  fun termToArithOpt (t : PlTerm.term) : PlArith.arith_val option =
    case PlTerm.deref t of
      PlTerm.Int z => SOME (PlArith.AInt z)
    | PlTerm.Float r => SOME (PlArith.AFloat r)
    | PlTerm.Rat (p, q) => SOME (PlArith.ARat (Rational.make (p, q)))
    | _ => NONE

  fun compareAgg (plSt : PlTerm.state, a : PlTerm.term, b : PlTerm.term) : order =
    case (termToArithOpt a, termToArithOpt b) of
      (SOME va, SOME vb) => PlArith.compareVals (va, vb)
    | _ => PlTerm.termCompare plSt (a, b)

  fun addAgg (a : PlTerm.term, b : PlTerm.term) : PlTerm.term option =
    case (termToArithOpt a, termToArithOpt b) of
      (SOME (PlArith.AInt x), SOME (PlArith.AInt y)) => SOME (PlTerm.Int (IntInf.+ (x, y)))
    | (SOME (PlArith.ARat x), SOME (PlArith.ARat y)) => SOME (PlArith.toTerm (PlArith.ARat (Rational.+ (x, y))))
    | (SOME (PlArith.AInt x), SOME (PlArith.ARat y)) =>
        SOME (PlArith.toTerm (PlArith.ARat (Rational.+ (Rational.fromIntInf x, y))))
    | (SOME (PlArith.ARat x), SOME (PlArith.AInt y)) =>
        SOME (PlArith.toTerm (PlArith.ARat (Rational.+ (x, Rational.fromIntInf y))))
    | (SOME va, SOME vb) =>
        let
          fun toR (PlArith.AFloat r) = r
            | toR (PlArith.AInt z) = Rational.toReal (Rational.fromIntInf z)
            | toR (PlArith.ARat q) = Rational.toReal q
        in
          SOME (PlTerm.Float (toR va + toR vb))
        end
    | _ => NONE

  fun prefixVector (v : PlTerm.term vector) : PlTerm.term vector =
    let val n = Vector.length v in
      if n <= 1 then Vector.fromList []
      else Vector.tabulate (n - 1, fn i => Vector.sub (v, i))
    end

  fun replaceLast (v : PlTerm.term vector, newLast : PlTerm.term) : PlTerm.term vector =
    let val n = Vector.length v in
      if n = 0 then Vector.fromList [newLast]
      else Vector.tabulate (n, fn i => if i = n - 1 then newLast else Vector.sub (v, i))
    end

  fun replaceAnswerRec (e : entry_rec, targetIdx : int, newRec : answer_rec) : unit =
    #answers e := List.map (fn a => if #idx a = targetIdx then newRec else a) (!(#answers e))

  fun addAnswerCore (tbl : state, plSt : PlTerm.state, id : entry_id,
                     ansSkel : PlTerm.term vector, delayList : delay_lit list,
                     joinFnOpt : (PlTerm.term * PlTerm.term -> PlTerm.term option) option)
                    : add_answer_result =
    let
      val e = getEntry (tbl, id)
    in
      case presimplifyDelayList (tbl, delayList) of
        NONE => AnswerFalsified
      | SOME simpDl =>
          let
            val copied = copyVec (plSt, ansSkel)
            val isUncond = List.null simpDl
            val initDls = if isUncond then [[]] else [simpDl]

            fun insertFresh key =
              let
                val aIdx = !(#nextAnsIdx e)
                val () = #nextAnsIdx e := aIdx + 1
                val rec' : answer_rec = {
                  idx = aIdx,
                  key = key,
                  skel = copied,
                  delayLists = ref initDls
                }
                val () = #answers e := !(#answers e) @ [rec']
              in
                if isUncond then
                  let
                    val evs =
                      if not (!(#notifiedTrue e)) then
                        (#notifiedTrue e := true; [SimpAnsTrue (id, aIdx), SimpSubgoalTrue id])
                      else [SimpAnsTrue (id, aIdx)]
                  in
                    runSimplification (tbl, evs)
                  end
                else
                  registerWaiters (tbl, id, aIdx, simpDl);
                AnswerNew aIdx
              end

            fun mergeVariant existing =
              case answerTruth existing of
                TruthTrue => AnswerDup (#idx existing)
              | TruthFalse =>
                  (* Re-activate with fresh delay list *)
                  (#delayLists existing := initDls;
                   if isUncond then
                     let
                       val evs =
                         if not (!(#notifiedTrue e)) then
                           (#notifiedTrue e := true; [SimpAnsTrue (id, #idx existing), SimpSubgoalTrue id])
                         else [SimpAnsTrue (id, #idx existing)]
                     in
                       runSimplification (tbl, evs);
                       AnswerUpgraded (#idx existing)
                     end
                   else
                     (registerWaiters (tbl, id, #idx existing, simpDl);
                      AnswerNew (#idx existing)))
              | TruthUndefined =>
                  if isUncond then
                    (#delayLists existing := [[]];
                     let
                       val evs =
                         if not (!(#notifiedTrue e)) then
                           (#notifiedTrue e := true; [SimpAnsTrue (id, #idx existing), SimpSubgoalTrue id])
                         else [SimpAnsTrue (id, #idx existing)]
                     in
                       runSimplification (tbl, evs);
                       AnswerUpgraded (#idx existing)
                     end)
                  else
                    let
                      val cur = !(#delayLists existing)
                    in
                      if List.exists (fn dl => delaySubsumes (dl, simpDl)) cur then
                        AnswerDup (#idx existing)
                      else
                        let
                          val pruned = List.filter (fn dl => not (delaySubsumes (simpDl, dl))) cur
                        in
                          #delayLists existing := pruned @ [simpDl];
                          registerWaiters (tbl, id, #idx existing, simpDl);
                          AnswerUpdated (#idx existing)
                        end
                    end
          in
            case #subsumption e of
              SubVariant =>
                let val (k, _) = canonicalize (plSt, copied) in
                  case List.find (fn a => #key a = k) (!(#answers e)) of
                    NONE => insertFresh k
                  | SOME existing => mergeVariant existing
                end
            | mode =>
                let
                  val n = Vector.length copied
                  val (gk, _) = canonicalize (plSt, prefixVector copied)
                in
                  if n = 0 then
                    case List.find (fn a => #key a = gk) (!(#answers e)) of
                      NONE => insertFresh gk
                    | SOME existing => mergeVariant existing
                  else
                    case List.find (fn a => #key a = gk andalso answerTruth a <> TruthFalse) (!(#answers e)) of
                      NONE => insertFresh gk
                    | SOME existing =>
                        let
                          val oldVal = Vector.sub (#skel existing, n - 1)
                          val newVal = Vector.sub (copied, n - 1)
                          fun updateWith v' =
                            let
                              val newRec : answer_rec = {
                                idx = #idx existing,
                                key = gk,
                                skel = replaceLast (copied, v'),
                                delayLists = ref initDls
                              }
                            in
                              replaceAnswerRec (e, #idx existing, newRec);
                              if not isUncond then registerWaiters (tbl, id, #idx existing, simpDl) else ();
                              AnswerUpdated (#idx existing)
                            end
                        in
                          case mode of
                            SubFirst => AnswerDup (#idx existing)
                          | SubLast => updateWith newVal
                          | SubMin =>
                              if compareAgg (plSt, newVal, oldVal) = LESS then updateWith newVal
                              else AnswerDup (#idx existing)
                          | SubMax =>
                              if compareAgg (plSt, newVal, oldVal) = GREATER then updateWith newVal
                              else AnswerDup (#idx existing)
                          | SubSum =>
                              (case addAgg (oldVal, newVal) of
                                 SOME sumVal => updateWith sumVal
                               | NONE => AnswerDup (#idx existing))
                          | SubLattice jpi =>
                              (case joinFnOpt of
                                 NONE => AnswerNeedsJoin (#idx existing, oldVal, newVal, jpi)
                               | SOME jf =>
                                   (case jf (oldVal, newVal) of
                                      SOME joined =>
                                        if PlTerm.termEq (joined, oldVal) then AnswerDup (#idx existing)
                                        else updateWith joined
                                    | NONE => AnswerDup (#idx existing)))
                          | SubPo ppi =>
                              (case joinFnOpt of
                                 NONE => AnswerNeedsJoin (#idx existing, oldVal, newVal, ppi)
                               | SOME jf =>
                                   (case jf (oldVal, newVal) of
                                      SOME winner =>
                                        if PlTerm.termEq (winner, oldVal) then AnswerDup (#idx existing)
                                        else updateWith winner
                                    | NONE => AnswerDup (#idx existing)))
                          | SubVariant => mergeVariant existing
                        end
                end
          end
    end

  fun addAnswer (tbl, plSt, id, ansSkel, delayList) =
    addAnswerCore (tbl, plSt, id, ansSkel, delayList, NONE)

  fun addAnswerWithJoin (tbl, plSt, id, ansSkel, delayList, joinFn) =
    addAnswerCore (tbl, plSt, id, ansSkel, delayList, SOME joinFn)

  fun updateAnswer (tbl : state, plSt : PlTerm.state, id : entry_id, ansIdx : int,
                    newSkel : PlTerm.term vector, delayList : delay_lit list)
                   : add_answer_result =
    let
      val e = getEntry (tbl, id)
    in
      case findAnswer (e, ansIdx) of
        NONE => AnswerFalsified
      | SOME existing =>
          (case presimplifyDelayList (tbl, delayList) of
             NONE => AnswerFalsified
           | SOME simpDl =>
               let
                 val copied = copyVec (plSt, newSkel)
                 val isUncond = List.null simpDl
                 val (kNew, _) = canonicalize (plSt, copied)
                 val (kOld, _) = canonicalize (plSt, #skel existing)
                 val sameSkel = kNew = kOld
                 val wasUncond = answerTruth existing = TruthTrue
               in
                 if sameSkel andalso (wasUncond orelse not isUncond) then
                   AnswerDup ansIdx
                 else
                   let
                     val newDls = if isUncond then [[]] else [simpDl]
                     val newRec : answer_rec = {
                       idx = ansIdx,
                       key = #key existing,
                       skel = copied,
                       delayLists = ref newDls
                     }
                   in
                     replaceAnswerRec (e, ansIdx, newRec);
                     if isUncond then
                       let
                         val evs =
                           if not (!(#notifiedTrue e)) then
                             (#notifiedTrue e := true; [SimpAnsTrue (id, ansIdx), SimpSubgoalTrue id])
                           else [SimpAnsTrue (id, ansIdx)]
                       in
                         runSimplification (tbl, evs)
                       end
                     else
                       registerWaiters (tbl, id, ansIdx, simpDl);
                     AnswerUpdated ansIdx
                   end
               end)
    end

  (* ---- Consumers ---- *)

  fun addConsumer (tbl : state, id : entry_id, c : consumer) : unit =
    let val e = getEntry (tbl, id) in
      #consumers e := !(#consumers e) @ [c]
    end

  fun consumers (tbl : state, id : entry_id) : consumer list =
    !(#consumers (getEntry (tbl, id)))

  fun clearConsumers (tbl : state, id : entry_id) : unit =
    #consumers (getEntry (tbl, id)) := []

  (* ---- SCC completion and WFS residual programs ---- *)

  fun completeScc (tbl : state, ids : entry_id list) : unit =
    let
      val evs : simp_event list ref = ref []
      val () =
        List.app (fn id =>
          case getEntryOpt (tbl, id) of
            NONE => ()
          | SOME e =>
              (#status e := Complete;
               #consumers e := [];
               #inStack (#scc e) := false;
               if hasUnconditionalAnswer (tbl, id) then
                 if not (!(#notifiedTrue e)) then
                   (#notifiedTrue e := true; evs := SimpSubgoalTrue id :: !evs)
                 else ()
               else if not (hasAnyLiveAnswer e) then
                 if not (!(#notifiedFailed e)) then
                   (#notifiedFailed e := true; evs := SimpSubgoalFailed id :: !evs)
                 else ()
               else ())) ids
    in
      runSimplification (tbl, List.rev (!evs))
    end

  fun getResidual (tbl : state, id : entry_id) : residual_clause list =
    case getEntryOpt (tbl, id) of
      NONE => []
    | SOME e =>
        List.mapPartial (fn a =>
          case answerTruth a of
            TruthUndefined =>
              SOME {
                entryId = id,
                pi = #pi e,
                callSkel = #callSkel e,
                ansIdx = #idx a,
                answerSkel = #skel a,
                delayLists = !(#delayLists a)
              }
          | _ => NONE) (!(#answers e))

  fun callResidualProgram (tbl : state, rootId : entry_id) : residual_clause list =
    let
      val visited : entry_id list ref = ref []
      val acc : residual_clause list ref = ref []
      fun seen id = List.exists (fn x => x = id) (!visited)
      fun dfs id =
        if seen id then ()
        else
          (visited := id :: !visited;
           let
             val rs = getResidual (tbl, id)
           in
             List.app (fn r =>
               (acc := r :: !acc;
                List.app (fn dl =>
                  List.app (fn lit =>
                    case lit of
                      PosDelay (depE, _) => dfs depE
                    | NegDelay depE => dfs depE) dl) (#delayLists r))) rs
           end)
    in
      dfs rootId;
      List.rev (!acc)
    end

  (* ---- Incremental Dependency Graph (IDG) ---- *)

  fun addUniqueInt (x : int, xs : int list) : int list =
    if List.exists (fn y => y = x) xs then xs else xs @ [x]

  fun addUniquePi (p : Wam.pi, ps : Wam.pi list) : Wam.pi list =
    if List.exists (fn q => Wam.piEq (p, q)) ps then ps else ps @ [p]

  fun sortInts (xs : int list) : int list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if x <= y then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: r, a, b) = split (r, b, x :: a)
              val (l, r) = split (ls, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun recordDepPi (tbl : state, entryId : entry_id, pi : Wam.pi) : unit =
    case getEntryOpt (tbl, entryId) of
      NONE => ()
    | SOME e => #depPis e := addUniquePi (pi, !(#depPis e))

  fun recordDepEntry (tbl : state, childId : entry_id, parentId : entry_id) : unit =
    case (getEntryOpt (tbl, childId), getEntryOpt (tbl, parentId)) of
      (SOME ce, SOME pe) =>
        (#depEntries ce := addUniqueInt (parentId, !(#depEntries ce));
         #dependents pe := addUniqueInt (childId, !(#dependents pe)))
    | _ => ()

  fun invalidateSeeds (tbl : state, seeds : entry_id list) : entry_id list =
    let
      val invalidated : entry_id list ref = ref []
      fun dfs (isDirect, id) =
        case getEntryOpt (tbl, id) of
          NONE => ()
        | SOME e =>
            if not (#incremental e) then ()
            else
              let
                val () = if isDirect then #directlyInvalid e := true else ()
              in
                if List.exists (fn x => x = id) (!invalidated) then ()
                else
                  (invalidated := id :: !invalidated;
                   #invalid e := true;
                   if !(#status e) = Complete then #status e := Invalid else ();
                   List.app (fn dep => dfs (false, dep)) (!(#dependents e)))
              end
    in
      List.app (fn s => dfs (true, s)) seeds;
      sortInts (!invalidated)
    end

  fun invalidatePi (tbl : state, pi : Wam.pi) : entry_id list =
    let
      val roots =
        List.filter (fn id =>
          case getEntryOpt (tbl, id) of
            SOME e => #incremental e andalso List.exists (fn p => Wam.piEq (p, pi)) (!(#depPis e))
          | NONE => false) (allEntries tbl)
    in
      invalidateSeeds (tbl, roots)
    end

  fun invalidateCall (tbl : state, id : entry_id) : entry_id list =
    invalidateSeeds (tbl, [id])

  fun isInvalid (tbl : state, id : entry_id) : bool =
    case getEntryOpt (tbl, id) of
      NONE => false
    | SOME e => !(#invalid e)

  fun invalidSubgoals (tbl : state) : entry_id list =
    List.filter (fn id => isInvalid (tbl, id)) (allEntries tbl)

  fun directlyDepends (tbl : state, id : entry_id) : {pis : Wam.pi list, entries : entry_id list} =
    case getEntryOpt (tbl, id) of
      NONE => {pis = [], entries = []}
    | SOME e => {pis = !(#depPis e), entries = sortInts (!(#depEntries e))}

  fun transDepends (tbl : state, id : entry_id) : {pis : Wam.pi list, entries : entry_id list} =
    let
      val seenEntries : entry_id list ref = ref []
      val allPis : Wam.pi list ref = ref []
      fun dfs cur =
        case getEntryOpt (tbl, cur) of
          NONE => ()
        | SOME e =>
            (List.app (fn p => allPis := addUniquePi (p, !allPis)) (!(#depPis e));
             List.app (fn parent =>
               if List.exists (fn x => x = parent) (!seenEntries) then ()
               else (seenEntries := parent :: !seenEntries; dfs parent)) (!(#depEntries e)))
    in
      dfs id;
      {pis = !allPis, entries = sortInts (!seenEntries)}
    end

  fun sortStrings (xs : string list) : string list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if String.compare (x, y) <> GREATER then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: r, a, b) = split (r, b, x :: a)
              val (l, r) = split (ls, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun snapshotLiveKeys (e : entry_rec) : string list =
    sortStrings (List.mapPartial (fn a =>
      case answerTruth a of
        TruthFalse => NONE
      | TruthTrue => SOME ("T:" ^ #key a)
      | TruthUndefined => SOME ("U:" ^ #key a)) (!(#answers e)))

  fun beginReeval (tbl : state, id : entry_id) : unit =
    let val e = getEntry (tbl, id) in
      #prevAnswerKeys e := snapshotLiveKeys e;
      List.app (fn parentId =>
        case getEntryOpt (tbl, parentId) of
          SOME pe => #dependents pe := List.filter (fn x => x <> id) (!(#dependents pe))
        | NONE => ()) (!(#depEntries e));
      #depPis e := [];
      #depEntries e := [];
      #answers e := [];
      #nextAnsIdx e := 0;
      #consumers e := [];
      #posWaiters e := [];
      #negWaiters e := [];
      #notifiedTrue e := false;
      #notifiedFailed e := false;
      #invalid e := false;
      #directlyInvalid e := false;
      #status e := Active
    end

  fun finishReeval (tbl : state, id : entry_id) : bool =
    let
      val e = getEntry (tbl, id)
      val () = completeScc (tbl, [id])
      val prev = !(#prevAnswerKeys e)
      val curr = snapshotLiveKeys e
      fun eqLists ([], []) = true
        | eqLists (x :: xs, y :: ys) = x = y andalso eqLists (xs, ys)
        | eqLists _ = false
      val changed = not (eqLists (prev, curr))
      fun propagateUnchanged curId =
        case getEntryOpt (tbl, curId) of
          NONE => ()
        | SOME ce =>
            List.app (fn depId =>
              case getEntryOpt (tbl, depId) of
                NONE => ()
              | SOME de =>
                  if !(#invalid de) andalso not (!(#directlyInvalid de))
                     andalso List.all (fn p => not (isInvalid (tbl, p))) (!(#depEntries de))
                  then
                    (#invalid de := false;
                     if !(#status de) = Invalid then #status de := Complete else ();
                     propagateUnchanged depId)
                  else ()) (!(#dependents ce))
    in
      if changed then
        List.app (fn depId =>
          case getEntryOpt (tbl, depId) of
            SOME de => #directlyInvalid de := true
          | NONE => ()) (!(#dependents e))
      else
        propagateUnchanged id;
      changed
    end

  (* ---- Abolishing ---- *)

  fun abolishAll (tbl : state) : unit =
    (#entries tbl := Array.array (32, NONE);
     #nextId tbl := 0;
     #buckets tbl := Array.array (initBuckets, []))

  fun abolishModule (tbl : state, modName : string) : unit =
    List.app (fn id =>
      case getEntryOpt (tbl, id) of
        SOME e => if #module (#pi e) = modName then #deleted e := true else ()
      | NONE => ()) (allEntries tbl)

  fun abolishSubgoals (tbl : state, plSt : PlTerm.state, pi : Wam.pi, patArgs : PlTerm.term vector) : int =
    let
      val cnt = ref 0
      val n = Vector.length patArgs
      fun matches (skel : PlTerm.term vector) : bool =
        if Vector.length skel <> n then false
        else
          let
            val copied = copyVec (plSt, skel)
            val mark = PlTerm.trailMark plSt
            val _ = PlTerm.bumpCpGen plSt
            fun loop i =
              if i >= n then true
              else
                case PlTerm.unify plSt (Vector.sub (patArgs, i), Vector.sub (copied, i)) of
                  PlTerm.UnifyOk => loop (i + 1)
                | _ => false
            val ok = loop 0
          in
            PlTerm.trailUndo plSt mark;
            PlTerm.clearWakeups plSt;
            ok
          end
    in
      List.app (fn id =>
        case getEntryOpt (tbl, id) of
          SOME e =>
            if Wam.piEq (#pi e, pi) andalso matches (#callSkel e) then
              (#deleted e := true; cnt := !cnt + 1)
            else ()
        | NONE => ()) (allEntries tbl);
      !cnt
    end
end
