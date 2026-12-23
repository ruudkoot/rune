(* What Lower asks of the whole program before it makes any code
   (docs/ir.md, Low): how each variable is used, and which functions return
   in globals (results, an optional pass of its own name): an analysis of
   Mid, which changes nothing of it, and the facts that LowLint.results
   checks what Lower made of them against (Pipeline.lowered). *)
structure Results =
struct
  structure M = Mid
  structure L = Low

  fun bug msg = Error.bug ("Results: " ^ msg)

  val useCounts : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.useCounts", useCounts, StampTable.copy)

  (* How many uses of each variable take a field of it (Select) in the
     function it is bound in: where that is all its uses, the argument of a
     constructor made of its fields is never made whole (Rep, M11). *)
  val selectUses : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.selectUses", selectUses, StampTable.copy)
  val binderFn : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.binderFn", binderFn, StampTable.copy)
  val nextFn = ref 0
  val () = CompilerState.cellRoot ("Results.nextFn", nextFn)
  val () = Pass.counter nextFn
  (* and the fields each takes (results in globals, below) *)
  val selectFields : int list StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.selectFields", selectFields, StampTable.copy)
  (* and, of a variable bound to a call, the uses that only ask its
     constructor or take its argument: ConTag, Decon, ptr_eq with a nullary
     constructor (datatypes returned in globals, below) *)
  val sumUses : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.sumUses", sumUses, StampTable.copy)
  (* and how many of its globals the deconstructions of it read *)
  val sumRead : int StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.sumRead", sumRead, StampTable.copy)
  (* and the variables its constructor's argument is taken into (Decon),
     each with the constructor's tag, ~1 for an argument taken where it is
     returned: whether a call uses a tuple whole (sumNest, below) *)
  val deconOf : (int * int) list StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.deconOf", deconOf, StampTable.copy)
  fun countSelects (e : M.exp) : unit =
    let
      val f = !nextFn
      val () = nextFn := f + 1
      (* binderFn: the function's number, twice, and one more for a
         variable bound to a call, whose fields are kept too *)
      fun sel r =
        case r of
          M.Select (i, M.Var (y, _)) =>
            (case StampTable.find (!binderFn, y) of
               SOME k =>
                 if k div 2 <> f then ()
                 else
                   (StampTable.bump (!selectUses, y);
                    if k mod 2 = 0 then ()
                    else
                      case StampTable.find (!selectFields, y) of
                        SOME is => if List.exists (fn j => j = i) is then () else StampTable.insert (!selectFields, y, i :: is)
                      | NONE => StampTable.insert (!selectFields, y, [i]))
             | NONE => ())
        | M.ConTag (M.Var (y, _)) => sum y
        | M.Decon (tag, t, M.Var (y, _)) =>
            (sum y;
             let val n = case Rep.fields (t, tag) of SOME n => n | NONE => 1
             in case StampTable.find (!sumRead, y) of
                  SOME m => if m >= n then () else StampTable.insert (!sumRead, y, n)
                | NONE => StampTable.insert (!sumRead, y, n)
             end)
        | M.Prim ("ptr_eq", _, [M.Var (y, _), M.Con0 _]) => sum y
        | M.Prim ("ptr_eq", _, [M.Con0 _, M.Var (y, _)]) => sum y
        | _ => ()
      and sum y =
        case StampTable.find (!binderFn, y) of
          SOME k => if k = 2 * f + 1 then StampTable.bump (!sumUses, y) else ()
        | NONE => ()
      fun decon (x, r) =
        case r of
          M.Decon (tag, _, M.Var (y, _)) =>
            if StampTable.find (!binderFn, y) = SOME (2 * f + 1) then
              StampTable.insert (!deconOf, y, (x, tag) :: getOpt (StampTable.find (!deconOf, y), []))
            else ()
        | _ => ()
      fun go e =
        case e of
          M.Let (x, _, r, b) =>
            (sel r; decon (x, r); StampTable.insert (!binderFn, x, 2 * f + (case r of M.App _ => 1 | _ => 0)); go b)
        | M.Fun (fs, b) => (List.app (countSelects o #body) fs; go b)
        | M.Join (_, _, jb, sc) => (go jb; go sc)
        | M.JoinRec (_, _, jb, sc) => (go jb; go sc)
        | M.If (_, t, e) => (go t; go e)
        | M.Handle (a, _, h) => (go a; go h)
        | M.Return r => (sel r; decon (~1, r))
        | M.Mark (_, a) => go a
        (* a test of a tag, as its ConTag *)
        | M.Case (a, arms, d) => ((case a of M.Var (y, _) => sum y | _ => ()); List.app go (M.caseExps (arms, d)))
        | M.Jump _ => ()
        | M.Raise _ => ()
    in go e end
  fun selectsOf x = case StampTable.find (!selectUses, x) of SOME n => n | NONE => 0

  fun count x = StampTable.bump (!useCounts, x)
  fun usesOf x = case StampTable.find (!useCounts, x) of SOME n => n | NONE => 0

  fun countAtom a = case a of M.Var (x, _) => count x | _ => ()
  fun countRhs r = M.appAtomsOfRhs countAtom r

  fun countExp e =
    case e of
      M.Let (_, _, r, b) => (countRhs r; countExp b)
    | M.Fun (fs, b) => (List.app (countExp o #body) fs; countExp b)
    | M.Join (_, _, body, s) => (countExp body; countExp s)
    | M.JoinRec (_, _, body, s) => (countExp body; countExp s)
    | M.Jump (_, xs) => List.app countAtom xs
    | M.If (c, t, f) => (countAtom c; countExp t; countExp f)
    | M.Handle (a, _, h) => (countExp a; countExp h)
    | M.Raise a => countAtom a
    | M.Return r => countRhs r
    | M.Mark (_, a) => countExp a
    | M.Case (a, arms, d) => (countAtom a; List.app countExp (M.caseExps (arms, d)))

  (* ---- results in globals (performance M8, D8 A, step 2) ---- *)

  (* A function of the top level that returns a tuple of n fields, each of
     its returns one made there (Return (Tuple xs)) or a tail call of
     another such function of n, and that is only called -- never used as a
     value -- returns the first field and leaves the others in globals, the
     same n - 1 for every such function of n results, which a call reads at
     once: the tuple is not made, where the caller only takes its fields.
     An optional pass of its own name ("results", from -O1), for the whole
     program only (Pass.whole: a unit after this one would call it the
     usual way), and not where the debugger reads the program (-g), whose
     stops could come between a return and the reads. *)
  val resultsOn = ref false
  val () = CompilerState.cellRoot ("Results.resultsOn", resultsOn)
  (* On the register target the values go through the VM's return area
     instead of globals (mid-proposals M6, D6 E): a function returns them
     with its first (Low's ReturnN, the instruction RETN) and its call reads
     them at once (Extra, RESULTX), the area being one VM's, a worker's own
     where there are workers, where the globals were every function's of as
     many results. Of a tuple's fields the area holds those some call reads,
     each at its place among them (slotPlace), and of a datatype's
     constructor its first fields, as many as some call reads (sumPlaces):
     what results in globals sets, and no more. It holds 15 values, beside
     the first: a function of more fields, or of a datatype whose widest
     constructor has more, is not chosen, and returns its tuple. The stack
     target keeps its globals. *)
  val areaOn = ref false
  val () = CompilerState.cellRoot ("Results.areaOn", areaOn)
  val areaMax = 16
  (* The area's bound on what is chosen holds on every target, the
     stack's too, so that the two targets choose the same functions and a
     program allocates the same on both VMs (the oracle register of
     tests/runner/oracles.sml); only where the values go differs *)
  val slotFuns : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.slotFuns", slotFuns)
  val slotGlobals : int list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.slotGlobals", slotGlobals)
  (* the fields of n results some call reads: the others are not set *)
  val slotNeeded : int list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.slotNeeded", slotNeeded)
  fun needed (n : int, i : int) : bool =
    case IntMap.find (!slotNeeded, n) of SOME is => List.exists (fn j => j = i) is | NONE => false
  (* in the area, the place of field i of n, which some call reads: its
     rank among those of n from 1; and how many places a function of n
     fills *)
  fun slotPlace (n : int, i : int) : int =
    case IntMap.find (!slotNeeded, n) of
      SOME is => List.foldl (fn (j, k) => if j >= 1 andalso j <= i then k + 1 else k) 0 is
    | NONE => 0
  fun slotPlaces (n : int) : int =
    case IntMap.find (!slotNeeded, n) of
      SOME is => List.foldl (fn (j, k) => if j >= 1 then k + 1 else k) 0 is
    | NONE => 0
  (* the fields a call's result has taken, where it is only taken apart *)
  fun takenOnly (x : int) : int list option =
    if usesOf x = selectsOf x then SOME (case StampTable.find (!selectFields, x) of SOME is => is | NONE => []) else NONE
  (* the n of the function being made, where it returns so *)
  val currentSlots : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Results.currentSlots", currentSlots)

  (* The same for a datatype (performance M8): a function each of whose
     returns is a constructor made there, or a tail call of another such
     function of its datatype, every call of which only asks the
     constructor and takes its argument, returns the constructor's tag as a
     nullary constructor's, and the argument in globals -- the fields of a
     constructor made of its fields, each in one -- as many as the
     datatype's widest constructor has, the same for every function of the
     datatype. A call reads all of them at once, of any representation,
     since they may hold what an earlier return left; they are set to ()
     when the program starts, so that none is read unset.

     And a constructor that boxes its argument, where every return of it
     makes the argument there, a tuple of k fields (SOME (c, rest)), is
     returned as the tuple's fields after the tag, in k globals, the box
     and the tuple not made; a call that takes the argument apart reads
     them -- but not where more than a quarter of the calls that take it
     apart use the tuple whole, which they would make again (the guard).
     The functions that call each other in tail position return each
     constructor alike (ir-and-optimization M8, D16 B: NEST).

     A call that needs the value whole -- that does more with it than ask
     its constructor and take its argument -- makes it after the call, from
     the tag and the globals: a test of the tag, the constructor made in
     each arm, and a join (rebuildCalls; Lower.rebuildSum). A function that
     returns otherwise and calls one of these in tail position makes that
     tail call a call, the value made after it, which it returns; a
     definition of the top level, which no function returns from, keeps
     its callee from being chosen. A function more than a quarter of whose
     calls make the value so, those tail calls among them, is not chosen,
     as a tuple's eager calls are not (findSlotFuns), nor is one that calls
     it in tail position and would return as it does (ir-and-optimization
     M8, D16 B: UQ with REBUILD). *)
  val sumFuns : int IntMap.map ref = ref IntMap.empty            (* the function's global -> its datatype *)
  val () = CompilerState.cellRoot ("Results.sumFuns", sumFuns)
  val sumGlobals : int list IntMap.map ref = ref IntMap.empty    (* the datatype -> its globals *)
  val () = CompilerState.cellRoot ("Results.sumGlobals", sumGlobals)
  val currentSum : int option ref = ref NONE
  val () = CompilerState.cellRoot ("Results.currentSum", currentSum)
  (* the Mid type the function being made returns (ir-and-optimization D4
     A): the value a call in tail position of a function that returns in
     globals makes after the call, where this one does not *)
  val currentResult : Ty.ty ref = ref Ty.unit
  val () = CompilerState.cellRoot ("Results.currentResult", currentResult)
  (* in the area, of each datatype, how many of its first fields some call
     reads, which each return of a constructor fills *)
  val sumPlaces : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.sumPlaces", sumPlaces)
  fun sumPlacesOf (stamp : int) : int = case IntMap.find (!sumPlaces, stamp) of SOME k => k | NONE => 0
  (* of such a function, each constructor returned as its tuple's fields:
     its tag and the number of fields *)
  val sumNest : (int * int) list IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.sumNest", sumNest)
  fun nestOf (g : int) : (int * int) list = case IntMap.find (!sumNest, g) of SOME l => l | NONE => []
  fun nestTag (g : int, tag : int) : int option = Option.map #2 (List.find (fn (t, _) => t = tag) (nestOf g))
  (* and how many globals it fills at most, its tuples' fields among them *)
  val sumWidths : int IntMap.map ref = ref IntMap.empty
  val () = CompilerState.cellRoot ("Results.sumWidths", sumWidths)
  fun widthOf (g : int) : int = case IntMap.find (!sumWidths, g) of SOME w => w | NONE => 0
  (* the calls of such functions that need the value whole, by the
     variable bound to each: which make it after the call *)
  val rebuildCalls : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.rebuildCalls", rebuildCalls, StampTable.copy)

  fun sumWidth (t : Ty.ty) : int option =
    case Ty.view t of
      Ty.Con (stamp, _, _) =>
        (case Ty.datatypeOf stamp of
           SOME {cons, withArg, ...} =>
             if withArg then
               SOME (Vector.foldli (fn (tag, (_, SOME _), w) => Int.max (w, case Rep.fields (t, tag) of SOME n => n | NONE => 1)
                                     | (_, _, w) => w) 0 cons)
             else NONE
         | NONE => NONE)
    | _ => NONE

  fun sumsOf (stamp : int) : int list = case IntMap.find (!sumGlobals, stamp) of SOME gs => gs | NONE => []

  fun takenSum (x : int) : bool =
    usesOf x = (case StampTable.find (!sumUses, x) of SOME n => n | NONE => 0)

  fun slotsOf (n : int) : int list =
    case IntMap.find (!slotGlobals, n) of
      SOME gs => gs
    | NONE =>
        let val gs = List.tabulate (n - 1, fn _ => Stamp.fresh ())
        in slotGlobals := IntMap.insert (!slotGlobals, n, gs); gs end

  fun slotCall (r : M.rhs) : (int * int * M.atom list) option =
    case r of
      M.App (M.Global (g, _), xs) => Option.map (fn n => (g, n, xs)) (IntMap.find (!slotFuns, g))
    | _ => NONE

  (* The most uses of x on any way through e that need it whole, not a
     field of it: where that is one, a tuple returned in globals is made
     where it is needed, after the call, as rarely as it was before. *)
  fun wholeOnEachPath (x : int, e : M.exp) : int =
    let
      fun a (M.Var (y, _)) = if y = x then 1 else 0
        | a _ = 0
      fun atoms xs = List.foldl (fn (v, n) => n + a v) 0 xs
      fun rhs r =
        case r of
          M.Select (_, M.Var _) => 0
        | _ => M.foldAtomsOfRhs (fn (v, n) => n + a v) 0 r
      fun mentions e = go e > 0
      and go e =
        case e of
          M.Let (_, _, r, b) => rhs r + go b
        | M.Fun (fs, b) => List.foldl (fn (f, n) => n + (if mentions (#body f) then 1 else 0)) 0 fs + go b
        | M.Join (_, _, jb, sc) => go sc + go jb
        (* a loop's body runs again and again: a use there is never the one *)
        | M.JoinRec (_, _, jb, sc) => go sc + 2 * go jb
        | M.Jump (_, xs) => atoms xs
        | M.If (c, t, f) => a c + Int.max (go t, go f)
        | M.Handle (h, _, k) => go h + go k
        | M.Raise v => a v
        | M.Return r => rhs r
        | M.Mark (_, b) => go b
        | M.Case (v, arms, d) => a v + List.foldl (fn (e, m) => Int.max (go e, m)) 0 (M.caseExps (arms, d))
    in go e end

  (* the calls whose tuple is made where it is needed (above) *)
  val lazyCalls : unit StampTable.table ref = ref (StampTable.table 16)
  val () = CompilerState.refRoot ("Results.lazyCalls", lazyCalls, StampTable.copy)

  (* how many places of the area a function fills, by its global *)
  fun placesOf (g : int) : int =
    case IntMap.find (!slotFuns, g) of
      SOME n => slotPlaces n
    | NONE => (case IntMap.find (!sumFuns, g) of SOME stamp => sumPlacesOf stamp | NONE => 0)

  fun findSumFuns (p : M.program, asValue : unit StampTable.table) : unit =
    let
      (* the candidates: functions of a datatype with a constructor of an
         argument, never used as a value, nor returning a tuple in globals *)
      val cands : (int * int) StampTable.table = StampTable.table 256    (* the function -> its datatype, its width *)
      val () =
        List.app (fn M.Funs fs =>
                       List.app (fn f =>
                                   case (Ty.view (#result f), StampTable.find (asValue, #name f), IntMap.member (!slotFuns, #name f)) of
                                     (Ty.Con (stamp, _, _), NONE, false) =>
                                       (case sumWidth (#result f) of
                                          SOME w => if w + 1 > areaMax then ()
                                                    else StampTable.insert (cands, #name f, (stamp, w))
                                        | NONE => ())
                                   | _ => ()) fs
                   | _ => ()) p
      fun stampOf g = Option.map #1 (StampTable.find (cands, g))
      (* the candidates in the order of the program *)
      val candList =
        List.foldr (fn (M.Funs fs, acc) => List.foldr (fn (f, acc) => if isSome (stampOf (#name f)) then #name f :: acc else acc) acc fs
                     | (_, acc) => acc) [] p
      (* one walk of the program: the candidates that cannot be, which
         candidate's returns are another's tail calls (both ways), and of
         each candidate its calls and those that make the value after the
         call: a call that needs it whole, a tail call from a function that
         returns otherwise *)
      val bad : unit StampTable.table = StampTable.table 256
      val tails : int list StampTable.table = StampTable.table 256       (* g -> the candidates whose tail calls call it *)
      val tailsOf : int list StampTable.table = StampTable.table 256     (* f -> the candidates it tail calls *)
      fun push (t, k, v) = StampTable.insert (t, k, v :: (case StampTable.find (t, k) of SOME vs => vs | NONE => []))
      fun no g = StampTable.insert (bad, g, ())
      fun has (t, g) = isSome (StampTable.find (t, g))
      val calls : (int * int) StampTable.table = StampTable.table 256    (* g -> its calls, those that make the value *)
      fun called (g, whole) =
        let val (n, e) = getOpt (StampTable.find (calls, g), (0, 0))
        in StampTable.insert (calls, g, (n + 1, if whole then e + 1 else e)) end
      val callVars : int list StampTable.table = StampTable.table 256    (* g -> the variables of its calls *)
      val wholeVars : int list StampTable.table = StampTable.table 256   (* g -> those that need the value whole *)
      (* in a definition of the top level, outside its functions *)
      val inTop = ref false
      fun visit (own : int option) e =
        case e of
          M.Let (x, _, M.App (M.Global (g, _), _), b) =>
            ((if not (isSome (stampOf g)) then ()
              else
                (push (callVars, g, x);
                 if takenSum x then called (g, false) else (push (wholeVars, g, x); called (g, true))));
             visit own b)
        | M.Let (_, _, _, b) => visit own b
        | M.Fun (fs, b) =>
            let val outer = !inTop
            in inTop := false; List.app (fn f => visit NONE (#body f)) fs; inTop := outer; visit own b end
        | M.Join (_, _, jb, sc) => (visit own jb; visit own sc)
        | M.JoinRec (_, _, jb, sc) => (visit own jb; visit own sc)
        | M.If (_, a, c) => (visit own a; visit own c)
        | M.Handle (a, _, h) => (visit own a; visit own h)
        | M.Return r =>
            (case (own, r) of
               (SOME f, M.Con _) => ()
             | (SOME f, M.Atom (M.Con0 _)) => ()
             | (SOME f, M.App (M.Global (g, _), _)) =>
                 if isSome (stampOf g) andalso stampOf g = stampOf f then (push (tails, g, f); push (tailsOf, f, g))
                 else (no f; if isSome (stampOf g) then no g else ())
             | (SOME f, _) => no f
             | (NONE, M.App (M.Global (g, _), _)) =>
                 if not (isSome (stampOf g)) then ()
                 else if !inTop then no g
                 else called (g, true)
             | (NONE, _) => ())
        | M.Mark (_, a) => visit own a
        | M.Case (_, arms, d) => List.app (visit own) (M.caseExps (arms, d))
        | M.Jump _ => ()
        | M.Raise _ => ()
      val () =
        List.app (fn M.Val (_, _, e) => (inTop := true; visit NONE e)
                   | M.Funs fs => (inTop := false; List.app (fn f => visit (if isSome (stampOf (#name f)) then SOME (#name f) else NONE) (#body f)) fs)
                   | M.Do (_, e) => (inTop := true; visit NONE e)) p
      (* a candidate that cannot be makes none of those that tail call it
         and would return as it does: a tail call of it from one that
         returns otherwise is made a call *)
      fun spread [] = ()
        | spread (g :: rest) =
            let val fresh = List.filter (fn h => not (has (bad, h))) (getOpt (StampTable.find (tails, g), []))
            in List.app no fresh; spread (fresh @ rest) end
      val () = spread (List.filter (fn g => has (bad, g)) candList)
      (* nor one more than a quarter of whose calls make the value after
         the call, the tail calls of it from those that cannot be among
         them; which may make more such tail calls: until none is left *)
      fun over g =
        let
          val (n, e) = getOpt (StampTable.find (calls, g), (0, 0))
          val u = List.length (List.filter (fn f => has (bad, f)) (getOpt (StampTable.find (tails, g), [])))
        in 4 * (e + u) > n + u end
      fun settle () =
        case List.filter (fn g => not (has (bad, g)) andalso over g) candList of
          [] => ()
        | newly => (List.app no newly; spread newly; settle ())
      val () = settle ()
      (* the functions chosen, in the order of the program *)
      val found = List.mapPartial (fn g => if has (bad, g) then NONE
                                           else Option.map (fn (stamp, w) => (g, stamp, w)) (StampTable.find (cands, g))) candList
      val chosen : unit StampTable.table = StampTable.table 64
      val () = List.app (fn (g, _, _) => StampTable.insert (chosen, g, ())) found
      (* Of a function chosen, each constructor that boxes its argument,
         with the k fields of the tuple every return of it makes there:
         ~1 where a return of it gives another argument; k only where every
         function the tail calls join it to returns it so, as they pass
         each other's on, and where the fields fit the area beside the
         tag *)
      fun join (a, b) = if a = b then a else ~1
      fun note (acc, tag, k) =
        (tag, case List.find (fn (t, _) => t = tag) acc of SOME (_, k') => join (k, k') | NONE => k)
        :: List.filter (fn (t, _) => t <> tag) acc
      fun nestsOf (body : M.exp) : (int * int) list =
        let
          val tuples : int StampTable.table = StampTable.table 16
          fun go (e, acc) =
            case e of
              M.Let (y, _, M.Tuple xs, b) => (StampTable.insert (tuples, y, List.length xs); go (b, acc))
            | M.Let (_, _, _, b) => go (b, acc)
            | M.Fun (_, b) => go (b, acc)
            | M.Join (_, _, jb, sc) => go (sc, go (jb, acc))
            | M.JoinRec (_, _, jb, sc) => go (sc, go (jb, acc))
            | M.If (_, t, f) => go (f, go (t, acc))
            | M.Handle (a, _, h) => go (h, go (a, acc))
            | M.Return (M.Con (tag, t, a)) =>
                (case Rep.fields (t, tag) of
                   SOME _ => acc
                 | NONE =>
                     note (acc, tag, case a of
                                       M.Var (y, _) => (case StampTable.find (tuples, y) of SOME k => if k >= 2 then k else ~1 | NONE => ~1)
                                     | _ => ~1))
            | M.Return _ => acc
            | M.Mark (_, a) => go (a, acc)
            | M.Case (_, arms, d) => List.foldl go acc (M.caseExps (arms, d))
            | M.Jump _ => acc
            | M.Raise _ => acc
        in go (body, []) end
      val own : (int * int) list StampTable.table = StampTable.table 64
      val () = List.app (fn M.Funs fs => List.app (fn f => if has (chosen, #name f) then StampTable.insert (own, #name f, nestsOf (#body f)) else ()) fs
                          | _ => ()) p
      (* the functions chosen that tail calls join to g *)
      val seen : unit StampTable.table = StampTable.table 64
      fun comp (g, acc) =
        if has (seen, g) orelse not (has (chosen, g)) then acc
        else
          (StampTable.insert (seen, g, ());
           List.foldl comp (g :: acc) (getOpt (StampTable.find (tails, g), []) @ getOpt (StampTable.find (tailsOf, g), [])))
      (* the guard: of the calls of those functions that take a
         constructor's argument apart, how many use it whole *)
      fun wholeUses (members, tag) =
        List.foldl (fn (x, (n, w)) =>
                      case List.filter (fn (_, t) => t = tag) (getOpt (StampTable.find (!deconOf, x), [])) of
                        [] => (n, w)
                      | ds => (n + 1, if List.exists (fn (v, _) => v < 0 orelse usesOf v <> selectsOf v) ds then w + 1 else w))
                   (0, 0) (List.concat (List.map (fn h => getOpt (StampTable.find (callVars, h), [])) members))
      fun nests (g, m) =
        if has (seen, g) then m
        else
          let
            val members = comp (g, [])
            val merged = List.foldl (fn (h, acc) => List.foldl (fn ((t, k), acc) => note (acc, t, k)) acc (getOpt (StampTable.find (own, h), [])))
                                    [] members
            val ok = List.filter (fn (tag, k) => k >= 2 andalso k + 1 <= areaMax
                                                 andalso let val (n, w) = wholeUses (members, tag) in 4 * w <= n end) merged
          in
            if null ok then m else List.foldl (fn (h, m) => IntMap.insert (m, h, ok)) m members
          end
    in
      sumNest := List.foldl (fn ((g, _, _), m) => nests (g, m)) IntMap.empty found;
      sumWidths := List.foldl (fn ((g, _, w), m) => IntMap.insert (m, g, List.foldl (fn ((_, k), w) => Int.max (k, w)) w (nestOf g)))
                              IntMap.empty found;
      rebuildCalls := StampTable.table 64;
      List.app (fn (g, _, _) => List.app (fn x => StampTable.insert (!rebuildCalls, x, ())) (getOpt (StampTable.find (wholeVars, g), [])))
               found;
      sumFuns := List.foldl (fn ((g, stamp, _), m) => IntMap.insert (m, g, stamp)) IntMap.empty found;
      (* each datatype's globals, as many as the widest of its functions
         fills *)
      sumGlobals :=
        List.foldl (fn ((g, stamp, _), m) =>
                      let val w = widthOf g
                      in
                        case IntMap.find (m, stamp) of
                          SOME gs => if List.length gs >= w then m
                                     else IntMap.insert (m, stamp, gs @ List.tabulate (w - List.length gs, fn _ => Stamp.fresh ()))
                        | NONE => IntMap.insert (m, stamp, List.tabulate (w, fn _ => Stamp.fresh ()))
                      end) IntMap.empty found
    end

  fun findSlotFuns (p : M.program) : unit =
    let
      (* the candidates, each with its n *)
      val cands0 =
        List.foldl (fn (M.Funs fs, m) =>
                         List.foldl (fn (f, m) =>
                                       case Ty.view (#result f) of
                                         Ty.Tuple (ts as _ :: _ :: _) =>
                                           if List.length ts > areaMax then m
                                           else IntMap.insert (m, #name f, (List.length ts, #body f))
                                       | _ => m) m fs
                     | (_, m) => m) IntMap.empty p
      (* the globals used other than as the function a call calls *)
      val asValue : unit StampTable.table = StampTable.table 256
      fun atom a = case a of M.Global (g, _) => StampTable.insert (asValue, g, ()) | _ => ()
      fun rhs r =
        case r of
          M.App (M.Global _, xs) => List.app atom xs
        | _ => M.appAtomsOfRhs atom r
      fun exp e =
        case e of
          M.Let (_, _, r, b) => (rhs r; exp b)
        | M.Fun (fs, b) => (List.app (exp o #body) fs; exp b)
        | M.Join (_, _, jb, sc) => (exp jb; exp sc)
        | M.JoinRec (_, _, jb, sc) => (exp jb; exp sc)
        | M.Jump (_, xs) => List.app atom xs
        | M.If (a, t, f) => (atom a; exp t; exp f)
        | M.Handle (a, _, h) => (exp a; exp h)
        | M.Raise a => atom a
        | M.Return r => rhs r
        | M.Mark (_, a) => exp a
        | M.Case (a, arms, d) => (atom a; List.app exp (M.caseExps (arms, d)))
      val () = List.app (fn M.Val (_, _, e) => exp e | M.Funs fs => List.app (exp o #body) fs | M.Do (_, e) => exp e) p
      val cands1 = IntMap.filteri (fn (g, _) => not (isSome (StampTable.find (asValue, g)))) cands0
      (* whether every return of a function's own code is a tuple of n
         made there, or a tail call of a candidate of n *)
      fun returns (cands, n) e =
        case e of
          M.Let (_, _, _, b) => returns (cands, n) b
        | M.Fun (_, b) => returns (cands, n) b
        | M.Join (_, _, jb, sc) => returns (cands, n) jb andalso returns (cands, n) sc
        | M.JoinRec (_, _, jb, sc) => returns (cands, n) jb andalso returns (cands, n) sc
        | M.If (_, t, f) => returns (cands, n) t andalso returns (cands, n) f
        | M.Handle (a, _, h) => returns (cands, n) a andalso returns (cands, n) h
        | M.Return (M.Tuple xs) => List.length xs = n
        | M.Return (M.App (M.Global (g, _), _)) =>
            (case IntMap.find (cands, g) of SOME (m, _) => m = n | NONE => false)
        | M.Return _ => false
        | M.Mark (_, a) => returns (cands, n) a
        | M.Case (_, arms, d) => List.all (returns (cands, n)) (M.caseExps (arms, d))
        | M.Jump _ => true
        | M.Raise _ => true
      (* the candidates that cannot be: some call of them needs the tuple
         whole -- its value used other than by taking its fields, or
         returned by a function that does not return as it does -- where
         the tuple would be made after all, and the globals set and read for
         nothing; and, both ways, the candidates one of them tail calls or
         that tail call one of them, which then return otherwise *)
      fun found cands =
        let
          val bad : unit StampTable.table = StampTable.table 64
          fun no g = StampTable.insert (bad, g, ())
          (* of each candidate, the calls and those that need the tuple more
             than once on a way, where it is made at once: a tuple of four
             fields at most, made so by no more than a quarter of its calls,
             else the globals cost more than they save *)
          val calls : (int * int) IntMap.map ref = ref IntMap.empty
          fun count (g, eager) =
            let val (n, e) = case IntMap.find (!calls, g) of SOME c => c | NONE => (0, 0)
            in calls := IntMap.insert (!calls, g, (n + 1, if eager then e + 1 else e)) end
          fun small g = case IntMap.find (cands, g) of SOME (n, _) => n <= 4 | NONE => false
          (* a use of x that needs it whole on each way after it, at most *)
          fun lazy (x, b) = usesOf x - selectsOf x <= 1 orelse wholeOnEachPath (x, b) <= 1
          (* the tail calls between candidates, both ways *)
          val tails : int list StampTable.table = StampTable.table 64
          fun push (k, v) = StampTable.insert (tails, k, v :: (case StampTable.find (tails, k) of SOME vs => vs | NONE => []))
          fun ownOf f = Option.map (fn (n, _) => (f, n)) (IntMap.find (cands, f))
          fun visit (own : (int * int) option) e =
            case e of
              M.Let (x, _, M.App (M.Global (g, _), _), b) =>
                ((if IntMap.member (cands, g) then
                    if isSome (takenOnly x) then count (g, false)
                    else if small g andalso lazy (x, b) then (StampTable.insert (!lazyCalls, x, ()); count (g, false))
                    else if small g then count (g, true)
                    else no g
                  else ());
                 visit own b)
            | M.Let (_, _, _, b) => visit own b
            | M.Fun (fs, b) => (List.app (fn f => visit (ownOf (#name f)) (#body f)) fs; visit own b)
            | M.Join (_, _, jb, sc) => (visit own jb; visit own sc)
            | M.JoinRec (_, _, jb, sc) => (visit own jb; visit own sc)
            | M.If (_, t, f) => (visit own t; visit own f)
            | M.Handle (a, _, h) => (visit own a; visit own h)
            | M.Return (M.App (M.Global (g, _), _)) =>
                (case (IntMap.find (cands, g), own) of
                   (SOME (n, _), SOME (f, m)) => if m = n then (push (f, g); push (g, f)) else no g
                 | (SOME _, NONE) => no g
                 | (NONE, _) => ())
            | M.Mark (_, a) => visit own a
            | M.Case (_, arms, d) => List.app (visit own) (M.caseExps (arms, d))
            | M.Jump _ => ()
            | M.Raise _ => ()
            | M.Return _ => ()
          val () =
            List.app (fn M.Val (_, _, e) => visit NONE e
                       | M.Funs fs => List.app (fn f => visit (ownOf (#name f)) (#body f)) fs
                       | M.Do (_, e) => visit NONE e) p
          val () = IntMap.appi (fn (g, (n, e)) => if 4 * e > n then no g else ()) (!calls)
          val () = IntMap.appi (fn (g, (n, body)) => if returns (cands, n) body then () else no g) cands
          fun spread [] = ()
            | spread (g :: rest) =
                let val fresh = List.filter (fn h => not (isSome (StampTable.find (bad, h))))
                                            (case StampTable.find (tails, g) of SOME hs => hs | NONE => [])
                in List.app no fresh; spread (fresh @ rest) end
          val () = spread (IntMap.foldli (fn (g, _, acc) => if isSome (StampTable.find (bad, g)) then g :: acc else acc) [] cands)
        in
          IntMap.filteri (fn (g, _) => not (isSome (StampTable.find (bad, g)))) cands
        end
      val () = slotFuns := (if !resultsOn then IntMap.map #1 (found cands1) else IntMap.empty)
      (* what each call reads: the fields it takes, where it only takes
         them, all of them where it needs the tuple, none where it passes
         them on (a tail call of one of n from one of n) *)
      fun need (n, is) =
        let val old = case IntMap.find (!slotNeeded, n) of SOME js => js | NONE => []
        in slotNeeded := IntMap.insert (!slotNeeded, n, List.foldl (fn (i, acc) => if List.exists (fn j => j = i) acc then acc else i :: acc) old is) end
      fun all n = List.tabulate (n, fn i => i)
      (* and of a datatype's, how many of its first fields: those its
         deconstructions read, of the widest -- a nested tuple's fields
         where one takes it apart, every one the function fills where a
         call makes the value *)
      fun place (stamp, k) = if k > sumPlacesOf stamp then sumPlaces := IntMap.insert (!sumPlaces, stamp, k) else ()
      fun reads (x, g, stamp) =
        let
          val r0 = getOpt (StampTable.find (!sumRead, x), 0)
          val r =
            if isSome (StampTable.find (!rebuildCalls, x)) then widthOf g
            else List.foldl (fn ((_, tag), r) => case nestTag (g, tag) of SOME k => Int.max (k, r) | NONE => r)
                            r0 (getOpt (StampTable.find (!deconOf, x), []))
          val () = if r <> r0 then StampTable.insert (!sumRead, x, r) else ()
        in place (stamp, Int.min (r, List.length (sumsOf stamp))) end
      (* the datatype the function walked returns in globals, if it does *)
      val sumOwn : int option ref = ref NONE
      fun callIn (own : int option) e =
        case e of
          M.Let (x, _, M.App (M.Global (g, _), _), b) =>
            ((case IntMap.find (!slotFuns, g) of
                SOME n => need (n, case takenOnly x of SOME is => is | NONE => all n)
              | NONE => (case IntMap.find (!sumFuns, g) of SOME stamp => reads (x, g, stamp) | NONE => ()));
             callIn own b)
        | M.Let (_, _, _, b) => callIn own b
        | M.Fun (fs, b) =>
            let val outer = !sumOwn
            in
              sumOwn := NONE; List.app (fn f => callIn (IntMap.find (!slotFuns, #name f)) (#body f)) fs;
              sumOwn := outer; callIn own b
            end
        | M.Join (_, _, jb, sc) => (callIn own jb; callIn own sc)
        | M.JoinRec (_, _, jb, sc) => (callIn own jb; callIn own sc)
        | M.If (_, t, f) => (callIn own t; callIn own f)
        | M.Handle (a, _, h) => (callIn own a; callIn own h)
        | M.Return (M.App (M.Global (g, _), _)) =>
            (case IntMap.find (!slotFuns, g) of
               SOME n => if own = SOME n then () else need (n, all n)
             | NONE =>
                 (* from one that returns otherwise: a call, which makes the
                    value from every place the callee fills *)
                 case IntMap.find (!sumFuns, g) of
                   SOME stamp => if !sumOwn = SOME stamp then () else place (stamp, widthOf g)
                 | NONE => ())
        | M.Mark (_, a) => callIn own a
        | M.Case (_, arms, d) => List.app (callIn own) (M.caseExps (arms, d))
        | M.Jump _ => ()
        | M.Raise _ => ()
        | M.Return _ => ()
    in
      sumFuns := IntMap.empty; sumGlobals := IntMap.empty; sumPlaces := IntMap.empty;
      sumNest := IntMap.empty; sumWidths := IntMap.empty; rebuildCalls := StampTable.table 1;
      if !resultsOn then findSumFuns (p, asValue) else ();
      slotNeeded := IntMap.empty;
      List.app (fn M.Val (_, _, e) => (sumOwn := NONE; callIn NONE e)
                 | M.Funs fs => List.app (fn f => (sumOwn := IntMap.find (!sumFuns, #name f);
                                                   callIn (IntMap.find (!slotFuns, #name f)) (#body f))) fs
                 | M.Do (_, e) => (sumOwn := NONE; callIn NONE e)) p
    end

end
