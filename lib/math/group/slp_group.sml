(* Straight-line program (SLP) groups (`H85`) representing group elements as
   immutable DAGs of products, inverses, powers, conjugates, and commutators.

   Implements: SLP_GROUP *)
structure SlpGroup :> SLP_GROUP =
struct
  type group = int

  datatype step =
      Identity
    | Gen of int
    | Inv of int
    | Mul of int * int
    | Pow of int * IntInf.int
    | Conj of int * int
    | Comm of int * int

  type slp = {
    rank : int,
    steps : step vector,
    output : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val negOneI : IntInf.int = IntInf.fromInt ~1

  fun stepTag Identity = 0
    | stepTag (Gen _) = 1
    | stepTag (Inv _) = 2
    | stepTag (Mul _) = 3
    | stepTag (Pow _) = 4
    | stepTag (Conj _) = 5
    | stepTag (Comm _) = 6

  fun compareStep (s1 : step, s2 : step) : order =
    case Int.compare (stepTag s1, stepTag s2) of
      EQUAL =>
        (case (s1, s2) of
           (Identity, Identity) => EQUAL
         | (Gen a, Gen b) => Int.compare (a, b)
         | (Inv a, Inv b) => Int.compare (a, b)
         | (Mul (a1, b1), Mul (a2, b2)) =>
             (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | c => c)
         | (Pow (a1, k1), Pow (a2, k2)) =>
             (case Int.compare (a1, a2) of EQUAL => IntInf.compare (k1, k2) | c => c)
         | (Conj (a1, b1), Conj (a2, b2)) =>
             (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | c => c)
         | (Comm (a1, b1), Comm (a2, b2)) =>
             (case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | c => c)
         | _ => EQUAL)
    | c => c

  structure StepMap = OrdMapFn (struct type ord_key = step val compare = compareStep end)

  (* ---- Parent construction and inspection ---- *)

  fun makeGroup (n : int) : group =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "SlpGroup.makeGroup",
         "generator rank must be >= 0, got " ^ Int.toString n)
    else n

  fun rank (g : group) : int = g

  fun identity (g : group) : slp =
    {rank = g, steps = Vector.fromList [Identity], output = 0}

  fun generator (g : group, i : int) : slp =
    if i < 1 orelse i > g then
      MathError.raiseError
        (MathError.Domain, "SlpGroup.generator",
         "generator index " ^ Int.toString i ^ " out of range 1.." ^ Int.toString g)
    else
      {rank = g, steps = Vector.fromList [Gen (i - 1)], output = 0}

  fun generators (g : group) : slp list =
    List.tabulate (g, fn i => generator (g, i + 1))

  fun fromSteps (g : group, steps : step vector, outIdx : int) : slp =
    let
      val len = Vector.length steps
      val () =
        if len <= 0 orelse outIdx < 0 orelse outIdx >= len then
          MathError.raiseError
            (MathError.Domain, "SlpGroup.fromSteps",
             "invalid step vector length or output index")
        else ()
      fun checkRef (i, r) =
        if r < 0 orelse r >= i then
          MathError.raiseError
            (MathError.Domain, "SlpGroup.fromSteps",
             "step " ^ Int.toString i ^ " references invalid node " ^ Int.toString r)
        else ()
      fun check i =
        if i >= len then ()
        else
          (case Vector.sub (steps, i) of
             Identity => ()
           | Gen j =>
               if j < 0 orelse j >= g then
                 MathError.raiseError
                   (MathError.Domain, "SlpGroup.fromSteps",
                    "generator index " ^ Int.toString j ^ " out of range 0.." ^ Int.toString (g - 1))
               else ()
           | Inv a => checkRef (i, a)
           | Mul (a, b) => (checkRef (i, a); checkRef (i, b))
           | Pow (a, _) => checkRef (i, a)
           | Conj (a, b) => (checkRef (i, a); checkRef (i, b))
           | Comm (a, b) => (checkRef (i, a); checkRef (i, b));
           check (i + 1))
      val () = check 0
    in
      {rank = g, steps = steps, output = outIdx}
    end

  fun toSteps (p : slp) : {rank : int, steps : step vector, output : int} = p

  fun slpRank (p : slp) : int = #rank p

  fun length (p : slp) : int = Vector.length (#steps p)

  (* ---- DAG builder with CSE and algebraic simplification ---- *)

  (* Builder state: reversed step list, count, CSE map, step lookup list/array *)
  type builder = {
    stepsRev : step list,
    count : int,
    cse : int StepMap.map
  }

  val emptyBuilder : builder = {stepsRev = [], count = 0, cse = StepMap.empty}

  fun emitStep (b : builder, st : step) : int * builder =
    case StepMap.find (#cse b, st) of
      SOME idx => (idx, b)
    | NONE =>
        let val idx = #count b in
          (idx,
           {stepsRev = st :: #stepsRev b,
            count = idx + 1,
            cse = StepMap.insert (#cse b, st, idx)})
        end

  fun finishBuilder (r : int, b : builder, outIdx : int) : slp =
    {rank = r, steps = Vector.fromList (List.rev (#stepsRev b)), output = outIdx}

  (* Import all reachable nodes of `p` into builder `b`, with structural CSE. *)
  fun importReachable (b : builder, p : slp, genMapOpt : int vector option) : int * builder =
    let
      val steps = #steps p
      val len = Vector.length steps
      val reach = Array.array (len, false)
      fun mark idx =
        if Array.sub (reach, idx) then ()
        else
          (Array.update (reach, idx, true);
           case Vector.sub (steps, idx) of
             Identity => ()
           | Gen _ => ()
           | Inv a => mark a
           | Mul (a, c) => (mark a; mark c)
           | Pow (a, _) => mark a
           | Conj (a, c) => (mark a; mark c)
           | Comm (a, c) => (mark a; mark c))
      val () = mark (#output p)
      val remap = Array.array (len, ~1)
      fun go (i, curB) =
        if i >= len then curB
        else if not (Array.sub (reach, i)) then go (i + 1, curB)
        else
          let
            val (newIdx, curB') =
              case Vector.sub (steps, i) of
                Identity => emitStep (curB, Identity)
              | Gen j =>
                  (case genMapOpt of
                     NONE => emitStep (curB, Gen j)
                   | SOME gm => (Vector.sub (gm, j), curB))
              | Inv a => emitStep (curB, Inv (Array.sub (remap, a)))
              | Mul (a, c) => emitStep (curB, Mul (Array.sub (remap, a), Array.sub (remap, c)))
              | Pow (a, k) => emitStep (curB, Pow (Array.sub (remap, a), k))
              | Conj (a, c) => emitStep (curB, Conj (Array.sub (remap, a), Array.sub (remap, c)))
              | Comm (a, c) => emitStep (curB, Comm (Array.sub (remap, a), Array.sub (remap, c)))
          in
            Array.update (remap, i, newIdx);
            go (i + 1, curB')
          end
      val finalB = go (0, b)
    in
      (Array.sub (remap, #output p), finalB)
    end

  fun combineTwo (oper : string, a : slp, b : slp, mk : int * int -> step) : slp =
    if #rank a <> #rank b then
      MathError.raiseError
        (MathError.DimensionMismatch, oper,
         "SLP generator rank mismatch: " ^ Int.toString (#rank a)
         ^ " vs " ^ Int.toString (#rank b))
    else
      let
        val (ia, b1) = importReachable (emptyBuilder, a, NONE)
        val (ib, b2) = importReachable (b1, b, NONE)
        val (outIdx, b3) = emitStep (b2, mk (ia, ib))
      in
        finishBuilder (#rank a, b3, outIdx)
      end

  fun mul (a : slp, b : slp) : slp = combineTwo ("SlpGroup.mul", a, b, Mul)

  fun inv (a : slp) : slp =
    let
      val (ia, b1) = importReachable (emptyBuilder, a, NONE)
      val (outIdx, b2) = emitStep (b1, Inv ia)
    in
      finishBuilder (#rank a, b2, outIdx)
    end

  fun pow (a : slp, k : IntInf.int) : slp =
    let
      val (ia, b1) = importReachable (emptyBuilder, a, NONE)
      val (outIdx, b2) = emitStep (b1, Pow (ia, k))
    in
      finishBuilder (#rank a, b2, outIdx)
    end

  fun conjugate (a : slp, b : slp) : slp = combineTwo ("SlpGroup.conjugate", a, b, Conj)

  fun commutator (a : slp, b : slp) : slp = combineTwo ("SlpGroup.commutator", a, b, Comm)

  fun compose (p : slp, substs : slp vector) : slp =
    let
      val r = #rank p
      val ns = Vector.length substs
    in
      if ns <> r then
        MathError.raiseError
          (MathError.DimensionMismatch, "SlpGroup.compose",
           "expected " ^ Int.toString r ^ " substitution SLPs, got " ^ Int.toString ns)
      else if ns = 0 then
        let
          val (outIdx, b1) = importReachable (emptyBuilder, p, NONE)
        in
          finishBuilder (0, b1, outIdx)
        end
      else
        let
          val targetRank = #rank (Vector.sub (substs, 0))
          fun checkRanks i =
            if i >= ns then ()
            else if #rank (Vector.sub (substs, i)) <> targetRank then
              MathError.raiseError
                (MathError.DimensionMismatch, "SlpGroup.compose",
                 "substitution SLPs have inconsistent generator ranks")
            else checkRanks (i + 1)
          val () = checkRanks 1
          val genNodes = Array.array (ns, ~1)
          fun loadSubsts (i, curB) =
            if i >= ns then curB
            else
              let val (idx, curB') = importReachable (curB, Vector.sub (substs, i), NONE) in
                Array.update (genNodes, i, idx);
                loadSubsts (i + 1, curB')
              end
          val b1 = loadSubsts (0, emptyBuilder)
          val (outIdx, b2) = importReachable (b1, p, SOME (Array.vector genNodes))
        in
          finishBuilder (targetRank, b2, outIdx)
        end
    end

  fun compress (p : slp) : slp =
    let
      val steps = #steps p
      val len = Vector.length steps
      val reach = Array.array (len, false)
      fun mark idx =
        if Array.sub (reach, idx) then ()
        else
          (Array.update (reach, idx, true);
           case Vector.sub (steps, idx) of
             Identity => ()
           | Gen _ => ()
           | Inv a => mark a
           | Mul (a, c) => (mark a; mark c)
           | Pow (a, _) => mark a
           | Conj (a, c) => (mark a; mark c)
           | Comm (a, c) => (mark a; mark c))
      val () = mark (#output p)
      (* Algebraic simplification + CSE in forward order, then a final reachability pass *)
      val remap = Array.array (len, ~1)
      val outStepArr = Array.array (len + 1, Identity)
      fun emit (b : builder, st : step) : int * builder =
        let val (idx, b') = emitStep (b, st) in
          if idx < Array.length outStepArr then Array.update (outStepArr, idx, st) else ();
          (idx, b')
        end
      fun isIdIdx idx =
        idx >= 0 andalso idx < Array.length outStepArr andalso
        (case Array.sub (outStepArr, idx) of Identity => true | _ => false)
      fun stepAt idx = Array.sub (outStepArr, idx)
      fun go (i, curB) =
        if i >= len then curB
        else if not (Array.sub (reach, i)) then go (i + 1, curB)
        else
          let
            val (newIdx, curB') =
              case Vector.sub (steps, i) of
                Identity => emit (curB, Identity)
              | Gen j => emit (curB, Gen j)
              | Inv a =>
                  let val a' = Array.sub (remap, a) in
                    if isIdIdx a' then emit (curB, Identity)
                    else
                      case stepAt a' of
                        Inv inner => (inner, curB)
                      | _ => emit (curB, Inv a')
                  end
              | Mul (a, c) =>
                  let
                    val a' = Array.sub (remap, a)
                    val c' = Array.sub (remap, c)
                  in
                    if isIdIdx a' then (c', curB)
                    else if isIdIdx c' then (a', curB)
                    else
                      case (stepAt a', stepAt c') of
                        (Inv x, _) => if x = c' then emit (curB, Identity) else emit (curB, Mul (a', c'))
                      | (_, Inv y) => if y = a' then emit (curB, Identity) else emit (curB, Mul (a', c'))
                      | _ => emit (curB, Mul (a', c'))
                  end
              | Pow (a, k) =>
                  let val a' = Array.sub (remap, a) in
                    if k = zeroI orelse isIdIdx a' then emit (curB, Identity)
                    else if k = oneI then (a', curB)
                    else if k = negOneI then
                      (case stepAt a' of
                         Inv inner => (inner, curB)
                       | _ => emit (curB, Inv a'))
                    else emit (curB, Pow (a', k))
                  end
              | Conj (a, c) =>
                  let
                    val a' = Array.sub (remap, a)
                    val c' = Array.sub (remap, c)
                  in
                    if isIdIdx a' then emit (curB, Identity)
                    else if isIdIdx c' then (a', curB)
                    else if a' = c' then (a', curB)
                    else emit (curB, Conj (a', c'))
                  end
              | Comm (a, c) =>
                  let
                    val a' = Array.sub (remap, a)
                    val c' = Array.sub (remap, c)
                  in
                    if isIdIdx a' orelse isIdIdx c' orelse a' = c' then emit (curB, Identity)
                    else emit (curB, Comm (a', c'))
                  end
          in
            Array.update (remap, i, newIdx);
            go (i + 1, curB')
          end
      val b1 = go (0, emptyBuilder)
      val mid = finishBuilder (#rank p, b1, Array.sub (remap, #output p))
      (* Final reachability sweep in case algebraic simplifications orphaned earlier nodes *)
      val (outIdx, b2) = importReachable (emptyBuilder, mid, NONE)
    in
      finishBuilder (#rank p, b2, outIdx)
    end

  (* ---- Evaluation, word conversion, and homomorphisms ---- *)

  fun evaluate (ctx : 'g RingCtx.group_ctx) (p : slp, gens : 'g vector) : 'g =
    if Vector.length gens <> #rank p then
      MathError.raiseError
        (MathError.DimensionMismatch, "SlpGroup.evaluate",
         "expected " ^ Int.toString (#rank p) ^ " generators, got " ^ Int.toString (Vector.length gens))
    else
      let
        val steps = #steps p
        val len = Vector.length steps
        val vals = Array.array (len, #identity ctx)
        fun eval i =
          if i >= len then ()
          else
            let
              val v =
                case Vector.sub (steps, i) of
                  Identity => #identity ctx
                | Gen j => Vector.sub (gens, j)
                | Inv a => #inv ctx (Array.sub (vals, a))
                | Mul (a, b) => #mul ctx (Array.sub (vals, a), Array.sub (vals, b))
                | Pow (a, k) => #pow ctx (Array.sub (vals, a), k)
                | Conj (a, b) => GroupOps.conjugate ctx (Array.sub (vals, a), Array.sub (vals, b))
                | Comm (a, b) => GroupOps.commutator ctx (Array.sub (vals, a), Array.sub (vals, b))
            in
              Array.update (vals, i, v);
              eval (i + 1)
            end
        val () = eval 0
      in
        Array.sub (vals, #output p)
      end

  fun evaluateMany (ctx : 'g RingCtx.group_ctx) (ps : slp vector, gens : 'g vector) : 'g vector =
    Vector.map (fn p => evaluate ctx (p, gens)) ps

  fun fromWord (g : group, word : int vector) : slp =
    let
      val nw = Vector.length word
      fun validate i =
        if i >= nw then ()
        else
          let val w = Vector.sub (word, i) in
            if w = 0 orelse Int.abs w > g then
              MathError.raiseError
                (MathError.Domain, "SlpGroup.fromWord",
                 "word entry " ^ Int.toString w ^ " out of range +-1.." ^ Int.toString g)
            else validate (i + 1)
          end
      val () = validate 0
    in
      if nw = 0 then identity g
      else
        let
          fun emitLit (b, w) =
            if w > 0 then emitStep (b, Gen (w - 1))
            else
              let
                val (gi, b1) = emitStep (b, Gen (~w - 1))
              in
                emitStep (b1, Inv gi)
              end
          val (firstIdx, b0) = emitLit (emptyBuilder, Vector.sub (word, 0))
          fun loop (i, accIdx, curB) =
            if i >= nw then (accIdx, curB)
            else
              let
                val (li, b1) = emitLit (curB, Vector.sub (word, i))
                val (mi, b2) = emitStep (b1, Mul (accIdx, li))
              in
                loop (i + 1, mi, b2)
              end
          val (outIdx, bFinal) = loop (1, firstIdx, b0)
        in
          finishBuilder (g, bFinal, outIdx)
        end
    end

  fun reduceConcat (a : int list, b : int list) : int list =
    let
      fun push (x, []) = [x]
        | push (x, y :: ys) = if x = ~y then ys else x :: y :: ys
      val revA = List.rev a
      val mergedRev = List.foldl push revA b
    in
      List.rev mergedRev
    end

  fun invertWord (w : int list) : int list =
    List.rev (List.map (fn x => ~x) w)

  fun toWordOpt (maxLen : int) (p : slp) : int vector option =
    if maxLen < 0 then NONE
    else
      let
        val steps = #steps p
        val len = Vector.length steps
        val reach = Array.array (len, false)
        fun mark idx =
          if Array.sub (reach, idx) then ()
          else
            (Array.update (reach, idx, true);
             case Vector.sub (steps, idx) of
               Identity => ()
             | Gen _ => ()
             | Inv a => mark a
             | Mul (a, b) => (mark a; mark b)
             | Pow (a, _) => mark a
             | Conj (a, b) => (mark a; mark b)
             | Comm (a, b) => (mark a; mark b))
        val () = mark (#output p)
        val words : int list option array = Array.array (len, NONE)
        exception TooLong
        fun checkLen w =
          if List.length w > maxLen then raise TooLong else w
        fun repeatWord (w : int list, k : IntInf.int) : int list =
          if k = zeroI orelse List.null w then []
          else
            let
              val (base, exp) = if IntInf.< (k, zeroI) then (invertWord w, IntInf.~ k) else (w, k)
              (* Cyclically reduce base = c^-1 * core * c so we know exact length *)
              fun splitConj (xs : int list, revPrefix : int list) : int list * int list =
                case xs of
                  [] => ([], revPrefix)
                | [_] => (xs, revPrefix)
                | h :: t =>
                    let val revT = List.rev t in
                      case revT of
                        [] => (xs, revPrefix)
                      | l :: midRev =>
                          if h = ~l then splitConj (List.rev midRev, h :: revPrefix)
                          else (xs, revPrefix)
                    end
              val (core, revPref) = splitConj (base, [])
              val pref = List.rev revPref
              val coreLen = IntInf.fromInt (List.length core)
              val prefLen = IntInf.fromInt (List.length pref)
              val finalLen = IntInf.+ (IntInf.* (IntInf.fromInt 2, prefLen), IntInf.* (exp, coreLen))
            in
              if IntInf.> (finalLen, IntInf.fromInt maxLen) then raise TooLong
              else
                let
                  val eInt = IntInf.toInt exp
                  fun rep (0, acc) = acc
                    | rep (m, acc) = rep (m - 1, core @ acc)
                in
                  checkLen (reduceConcat (reduceConcat (pref, rep (eInt, [])), invertWord pref))
                end
            end
        fun get i =
          case Array.sub (words, i) of
            SOME w => w
          | NONE => raise TooLong
        fun run i =
          if i >= len then ()
          else if not (Array.sub (reach, i)) then run (i + 1)
          else
            let
              val w =
                case Vector.sub (steps, i) of
                  Identity => []
                | Gen j => checkLen [j + 1]
                | Inv a => checkLen (invertWord (get a))
                | Mul (a, b) => checkLen (reduceConcat (get a, get b))
                | Pow (a, k) => repeatWord (get a, k)
                | Conj (a, b) =>
                    let val wb = get b in
                      checkLen (reduceConcat (reduceConcat (invertWord wb, get a), wb))
                    end
                | Comm (a, b) =>
                    let val wa = get a val wb = get b in
                      checkLen (reduceConcat (reduceConcat (invertWord wa, invertWord wb), reduceConcat (wa, wb)))
                    end
            in
              Array.update (words, i, SOME w);
              run (i + 1)
            end
      in
        (run 0; SOME (Vector.fromList (get (#output p))))
        handle TooLong => NONE
      end

  fun homFromImages (g : group, dst : 'g RingCtx.group_ctx, gens : 'g vector)
      : (slp, 'g) MathMap.hom =
    if Vector.length gens <> g then
      MathError.raiseError
        (MathError.DimensionMismatch, "SlpGroup.homFromImages",
         "expected " ^ Int.toString g ^ " generator images, got " ^ Int.toString (Vector.length gens))
    else
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "SLPGroup(" ^ Int.toString g ^ ")",
          codomainName = #name dst,
          apply = fn p => evaluate dst (p, gens),
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME (Vector.foldr op:: [] gens)
      }
end
