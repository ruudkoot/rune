(* Exact arbitrary-precision (`IntInf.int`) Pseudo-Boolean (PB) constraints.

   Provides canonical PB normalization (negative-coefficient complementation,
   duplicate merging, GCD reduction, and saturation), cardinality constructors,
   CNF encodings (pairwise/commander AMO, sequential counters, Wallace-tree
   binary adders with exact comparators), exact PB decision/optimization over
   `SatCore`, model verification, and OPB codecs.

   Implements: SAT_PB *)
structure SatPb :> SAT_PB =
struct
  type lit = SatCore.lit

  datatype rel =
      Ge
    | Le
    | Eq

  type pb_constraint = {
    terms : (IntInf.int * lit) list,
    rel : rel,
    rhs : IntInf.int
  }

  type norm_pb = {
    terms : (IntInf.int * lit) vector,
    rhs : IntInf.int
  }

  type pb_problem = {
    numVars : int,
    objective : (IntInf.int * lit) list,
    constraints : pb_constraint list
  }

  datatype pb_result =
      PbOptimal of {model : SatCore.model, objVal : IntInf.int, conflicts : int}
    | PbFeasible of {model : SatCore.model, objVal : IntInf.int, bestBound : IntInf.int, conflicts : int}
    | PbUnsat of {conflicts : int}
    | PbUnknown of {reason : string, conflicts : int}

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  fun isValidLit (numVars : int, l : lit) : bool =
    l <> 0 andalso l >= ~numVars andalso l <= numVars

  fun safeLitVar (l : lit) : int =
    if l = 0 then
      SatError.fail (SatError.InvalidLiteral, "SatPb: literal 0 is invalid")
    else
      case Int.minInt of
        SOME m =>
          if l = m then
            SatError.fail (SatError.InvalidLiteral, "SatPb: literal out of range")
          else if l < 0 then ~l
          else l
      | NONE => if l < 0 then ~l else l

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) =
        if y = z0 then x
        else go (y, IntInf.mod (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun fmtIntInf (x : IntInf.int) : string =
    if IntInf.< (x, z0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun fmtSignedCoeff (c : IntInf.int) : string =
    if IntInf.< (c, z0) then "-" ^ IntInf.toString (IntInf.~ c)
    else "+" ^ IntInf.toString c

  (* ---- Canonical Normalization ---- *)

  fun normalizeGe (rawTerms : (IntInf.int * lit) list, rawRhs : IntInf.int) : norm_pb =
    let
      (* Fold terms into net[v] * x_v + constShift >= rawRhs. *)
      fun accum ([], net, constShift) = (net, constShift)
        | accum ((c, l) :: rest, net, constShift) =
            let
              val v = safeLitVar l
            in
              if c = z0 then
                accum (rest, net, constShift)
              else if l > 0 then
                accum (rest, IntMap.insertWith IntInf.+ (net, v, c), constShift)
              else
                (* c * (~x_v) = c * (1 - x_v) = c - c * x_v *)
                accum (rest, IntMap.insertWith IntInf.+ (net, v, IntInf.~ c), IntInf.+ (constShift, c))
            end

      val (netMap, constShift) = accum (rawTerms, (IntMap.empty : IntInf.int IntMap.map), z0)
      val rhs1Init = IntInf.- (rawRhs, constShift)

      (* Complement negative coefficients so all coefficients are strictly positive. *)
      val (posTermsRev, rhs1, maxSum) =
        IntMap.foldli
          (fn (v, c, (acc, r, s)) =>
             if c = z0 then (acc, r, s)
             else if IntInf.> (c, z0) then
               ((c, v) :: acc, r, IntInf.+ (s, c))
             else
               let
                 val ac = IntInf.~ c
               in
                 ((ac, ~v) :: acc, IntInf.+ (r, ac), IntInf.+ (s, ac))
               end)
          ([], rhs1Init, z0)
          netMap
    in
      if IntInf.<= (rhs1, z0) then
        (* Trivially satisfied: 0 >= 0. *)
        {terms = Vector.fromList [], rhs = z0}
      else if IntInf.< (maxSum, rhs1) then
        (* Trivially unsatisfiable: 0 >= 1. *)
        {terms = Vector.fromList [], rhs = z1}
      else
        let
          (* First saturation pass: cap every coefficient at rhs1. *)
          val sat1 =
            List.map (fn (c, l) => (if IntInf.> (c, rhs1) then rhs1 else c, l)) posTermsRev

          (* GCD division with ceiling on RHS. *)
          val g =
            List.foldl (fn ((c, _), acc) => if acc = z0 then c else gcdInf (acc, c)) z0 sat1
          val (afterGcd, rhs2) =
            if IntInf.> (g, z1) then
              let
                val r2 = IntInf.div (IntInf.+ (rhs1, IntInf.- (g, z1)), g)
                val ts2 = List.map (fn (c, l) => (IntInf.div (c, g), l)) sat1
              in
                (ts2, r2)
              end
            else
              (sat1, rhs1)

          (* Second saturation pass in case ceiling lowered rhs2 below a coefficient. *)
          val sat2 =
            List.map (fn (c, l) => (if IntInf.> (c, rhs2) then rhs2 else c, l)) afterGcd

          val sorted =
            ListSort.sort
              (fn ((c1, l1), (c2, l2)) =>
                 case IntInf.compare (c1, c2) of
                   EQUAL => Int.compare (l1, l2)
                 | ord => ord)
              sat2
        in
          {terms = Vector.fromList sorted, rhs = rhs2}
        end
    end

  fun normalize ({terms, rel, rhs} : pb_constraint) : norm_pb list =
    let
      (* Validate all literals up front even when coefficients are zero. *)
      val () = List.app (fn (_, l) => ignore (safeLitVar l)) terms
      fun negTerms () = List.map (fn (c, l) => (IntInf.~ c, l)) terms
    in
      case rel of
        Ge => [normalizeGe (terms, rhs)]
      | Le => [normalizeGe (negTerms (), IntInf.~ rhs)]
      | Eq => [normalizeGe (terms, rhs), normalizeGe (negTerms (), IntInf.~ rhs)]
    end

  (* ---- Cardinality Constructors ---- *)

  fun atMostOne (lits : lit list) : pb_constraint =
    {terms = List.map (fn l => (z1, l)) lits, rel = Le, rhs = z1}

  fun exactlyOne (lits : lit list) : pb_constraint =
    {terms = List.map (fn l => (z1, l)) lits, rel = Eq, rhs = z1}

  fun atLeastK (k : IntInf.int, lits : lit list) : pb_constraint =
    {terms = List.map (fn l => (z1, l)) lits, rel = Ge, rhs = k}

  fun atMostK (k : IntInf.int, lits : lit list) : pb_constraint =
    {terms = List.map (fn l => (z1, l)) lits, rel = Le, rhs = k}

  (* ---- Problem Validation ---- *)

  fun validateProblem (lim : SatCore.limits, {numVars, objective, constraints} : pb_problem) : unit =
    let
      val () = SatCore.validateLimits lim
      val () =
        if numVars < 0 then
          SatError.fail (SatError.InvalidFormula, "SatPb: numVars must be non-negative")
        else if numVars > #maxVars lim then
          SatError.fail (SatError.LimitExceeded, "SatPb: numVars exceeds maxVars")
        else if List.length constraints > #maxClauses lim then
          SatError.fail (SatError.LimitExceeded, "SatPb: constraint count exceeds maxClauses")
        else ()
      fun checkTerm (_, l) =
        if not (isValidLit (numVars, l)) then
          SatError.fail (SatError.InvalidLiteral, "SatPb: literal out of range")
        else ()
      val () = List.app checkTerm objective
      val () =
        List.app (fn {terms, ...} => List.app checkTerm terms) constraints
    in
      ()
    end

  (* ---- PB-to-CNF Encoding (Pairwise/Commander AMO, Sinz Sequential Counter, Binary Adder) ---- *)

  datatype bval = BTrue | BFalse | BLit of lit

  fun encodeToCnf (lim : SatCore.limits) (prob as {numVars, constraints, ...} : pb_problem) : SatCore.cnf =
    let
      val () = validateProblem (lim, prob)
      val maxVars = #maxVars lim
      val maxClauses = #maxClauses lim
      val maxTotalLits = #maxTotalLits lim

      val nextVar : int ref = ref (numVars + 1)
      val clausesRev : SatCore.clause list ref = ref ([] : SatCore.clause list)
      val clCount : int ref = ref 0
      val litCount : int ref = ref 0

      fun freshVar () : int =
        let
          val v = !nextVar
        in
          if v > maxVars then
            SatError.fail (SatError.LimitExceeded, "SatPb.encodeToCnf: auxiliary variables exceed maxVars")
          else
            (nextVar := v + 1; v)
        end

      fun emit (lits : lit list) : unit =
        let
          val m = List.length lits
          val nc = !clCount + 1
          val nl = !litCount + m
        in
          if nc > maxClauses then
            SatError.fail (SatError.LimitExceeded, "SatPb.encodeToCnf: encoded clauses exceed maxClauses")
          else if nl > maxTotalLits then
            SatError.fail (SatError.LimitExceeded, "SatPb.encodeToCnf: encoded literals exceed maxTotalLits")
          else
            (clCount := nc;
             litCount := nl;
             clausesRev := Vector.fromList lits :: !clausesRev)
        end

      fun emitPairwiseAmo ([] : lit list) : unit = ()
        | emitPairwiseAmo (x :: xs) =
            (List.app (fn y => emit [~x, ~y]) xs;
             emitPairwiseAmo xs)

      (* Commander encoding for At-Most-One (groups of 3): O(n) vars, O(n) clauses, arc-consistent. *)
      fun encodeAmo (xs : lit list) : unit =
        let
          val n = List.length xs
        in
          if n <= 1 then ()
          else if n <= 6 then emitPairwiseAmo xs
          else
            let
              fun group3 ([], cmdsRev) = List.rev cmdsRev
                | group3 ([a], cmdsRev) = List.rev (a :: cmdsRev)
                | group3 ([a, b], cmdsRev) =
                    let
                      val g = freshVar ()
                    in
                      emit [~a, ~b];
                      emit [~a, g];
                      emit [~b, g];
                      List.rev (g :: cmdsRev)
                    end
                | group3 (a :: b :: c :: rest, cmdsRev) =
                    let
                      val g = freshVar ()
                    in
                      emit [~a, ~b];
                      emit [~a, ~c];
                      emit [~b, ~c];
                      emit [~a, g];
                      emit [~b, g];
                      emit [~c, g];
                      group3 (rest, g :: cmdsRev)
                    end
              val cmds = group3 (xs, [])
            in
              encodeAmo cmds
            end
        end

      (* Sinz sequential counter for sum xs <= k (1 <= k < n). *)
      fun encodeSeqAtMost (k : int, xs : lit list) : unit =
        let
          val xVec = Vector.fromList xs
          val n = Vector.length xVec
          (* s(i, j) for 0 <= i < n - 1, 0 <= j < min(i + 1, k) representing sum_{0..i} x >= j + 1. *)
          val sTbl : int array vector =
            Vector.tabulate (n - 1, fn i =>
              Array.tabulate (Int.min (i + 1, k), fn _ => freshVar ()))
          fun sVar (i, j) = Array.sub (Vector.sub (sTbl, i), j)
          val () = emit [~(Vector.sub (xVec, 0)), sVar (0, 0)]
          fun loopI i =
            if i >= n - 1 then ()
            else
              let
                val xi = Vector.sub (xVec, i)
                val prevW = Int.min (i, k)
                val curW = Int.min (i + 1, k)
                val () = emit [~xi, sVar (i, 0)]
                fun loopPrev j =
                  if j >= prevW then ()
                  else
                    (emit [~(sVar (i - 1, j)), sVar (i, j)];
                     loopPrev (j + 1))
                val () = loopPrev 0
                fun loopDiag j =
                  if j >= curW then ()
                  else
                    (emit [~xi, ~(sVar (i - 1, j - 1)), sVar (i, j)];
                     loopDiag (j + 1))
                val () = loopDiag 1
                val () =
                  if i >= k then
                    emit [~xi, ~(sVar (i - 1, k - 1))]
                  else ()
              in
                loopI (i + 1)
              end
          val () = loopI 1
          val () = emit [~(Vector.sub (xVec, n - 1)), ~(sVar (n - 2, k - 1))]
        in
          ()
        end

      (* Dual Sinz sequential counter for sum xs >= k (1 <= k < n). *)
      fun encodeSeqAtLeast (k : int, xs : lit list) : unit =
        let
          val xVec = Vector.fromList xs
          val n = Vector.length xVec
          val sTbl : int array vector =
            Vector.tabulate (n, fn i =>
              Array.tabulate (Int.min (i + 1, k), fn _ => freshVar ()))
          fun sVar (i, j) = Array.sub (Vector.sub (sTbl, i), j)
          val () = emit [~(sVar (0, 0)), Vector.sub (xVec, 0)]
          fun loopI i =
            if i >= n then ()
            else
              let
                val xi = Vector.sub (xVec, i)
                val prevW = Int.min (i, k)
                val curW = Int.min (i + 1, k)
                val () = emit [~(sVar (i, 0)), sVar (i - 1, 0), xi]
                fun loopJ j =
                  if j >= prevW then ()
                  else
                    (emit [~(sVar (i, j)), sVar (i - 1, j), xi];
                     emit [~(sVar (i, j)), sVar (i - 1, j), sVar (i - 1, j - 1)];
                     loopJ (j + 1))
                val () = loopJ 1
                val () =
                  if curW > prevW then
                    (emit [~(sVar (i, curW - 1)), xi];
                     emit [~(sVar (i, curW - 1)), sVar (i - 1, curW - 2)])
                  else ()
              in
                loopI (i + 1)
              end
          val () = loopI 1
          val () = emit [sVar (n - 1, k - 1)]
        in
          ()
        end

      (* Full adder: s <-> x XOR y XOR z, c <-> majority(x, y, z). *)
      fun emitFullAdder (x : lit, y : lit, z : lit) : lit * lit =
        let
          val s = freshVar ()
          val c = freshVar ()
        in
          emit [~x, ~y, c];
          emit [~x, ~z, c];
          emit [~y, ~z, c];
          emit [x, y, ~c];
          emit [x, z, ~c];
          emit [y, z, ~c];
          emit [~x, ~y, ~z, s];
          emit [~x, y, z, s];
          emit [x, ~y, z, s];
          emit [x, y, ~z, s];
          emit [x, y, z, ~s];
          emit [x, ~y, ~z, ~s];
          emit [~x, y, ~z, ~s];
          emit [~x, ~y, z, ~s];
          (s, c)
        end

      (* Half adder: s <-> x XOR y, c <-> x /\ y. *)
      fun emitHalfAdder (x : lit, y : lit) : lit * lit =
        let
          val s = freshVar ()
          val c = freshVar ()
        in
          emit [~x, ~y, c];
          emit [x, ~c];
          emit [y, ~c];
          emit [~x, ~y, ~s];
          emit [x, y, ~s];
          emit [~x, y, s];
          emit [x, ~y, s];
          (s, c)
        end

      (* Wallace-tree binary adder network + exact LSB-to-MSB comparator for sum c_i * l_i >= rhs. *)
      fun encodeBinaryAdderGe (terms : (IntInf.int * lit) vector, rhs : IntInf.int) : unit =
        let
          val maxSum = Vector.foldl (fn ((c, _), acc) => IntInf.+ (acc, c)) z0 terms
          val numBits = IntInf.log2 maxSum + 1
          val () =
            if numBits > 4096 then
              SatError.fail (SatError.LimitExceeded, "SatPb.encodeToCnf: PB coefficient bit-width exceeds limit")
            else ()
          val buckets : lit list array = Array.array (numBits + 1, ([] : lit list))

          fun fillTerm (c : IntInf.int, l : lit) : unit =
            let
              fun bits (b : int, rem : IntInf.int) =
                if rem = z0 then ()
                else
                  let
                    val (q, r) = IntInf.divMod (rem, IntInf.fromInt 2)
                  in
                    if r <> z0 then
                      Array.update (buckets, b, l :: Array.sub (buckets, b))
                    else ();
                    bits (b + 1, q)
                  end
            in
              bits (0, c)
            end

          val () = Vector.app fillTerm terms

          val sumBits : bval array = Array.array (numBits + 1, BFalse)

          fun reduceBucket b =
            if b > numBits then ()
            else
              let
                fun step () =
                  case Array.sub (buckets, b) of
                    [] => Array.update (sumBits, b, BFalse)
                  | [x] => Array.update (sumBits, b, BLit x)
                  | [x, y] =>
                      let
                        val (s, c) = emitHalfAdder (x, y)
                      in
                        Array.update (buckets, b, [s]);
                        if b + 1 <= numBits then
                          Array.update (buckets, b + 1, c :: Array.sub (buckets, b + 1))
                        else ();
                        step ()
                      end
                  | x :: y :: z :: rest =>
                      let
                        val (s, c) = emitFullAdder (x, y, z)
                      in
                        Array.update (buckets, b, s :: rest);
                        if b + 1 <= numBits then
                          Array.update (buckets, b + 1, c :: Array.sub (buckets, b + 1))
                        else ();
                        step ()
                      end
              in
                step ();
                reduceBucket (b + 1)
              end

          val () = reduceBucket 0

          (* Exact comparator sumBits >= rhs from LSB (0) to MSB (numBits). *)
          fun bitOfRhs (b : int) : bool =
            IntInf.andb (IntInf.~>> (rhs, Word.fromInt b), z1) <> z0

          fun cmpLoop (b : int, gePrev : bval) : bval =
            if b > numBits then gePrev
            else
              let
                val sb = Array.sub (sumBits, b)
                val kb = bitOfRhs b
                val geNext =
                  if not kb then
                    (* k_b = 0: ge_b <-> (s_b \/ gePrev) *)
                    (case (sb, gePrev) of
                       (BTrue, _) => BTrue
                     | (_, BTrue) => BTrue
                     | (BFalse, g) => g
                     | (s, BFalse) => s
                     | (BLit x, BLit g) =>
                         let
                           val g' = freshVar ()
                         in
                           emit [~g', x, g];
                           BLit g'
                         end)
                  else
                    (* k_b = 1: ge_b <-> (s_b /\ gePrev) *)
                    (case (sb, gePrev) of
                       (BFalse, _) => BFalse
                     | (_, BFalse) => BFalse
                     | (BTrue, g) => g
                     | (s, BTrue) => s
                     | (BLit x, BLit g) =>
                         let
                           val g' = freshVar ()
                         in
                           emit [~g', x];
                           emit [~g', g];
                           BLit g'
                         end)
              in
                cmpLoop (b + 1, geNext)
              end

          val topGe = cmpLoop (0, BTrue)
        in
          case topGe of
            BTrue => ()
          | BFalse => emit []
          | BLit g => emit [g]
        end

      fun encodeNorm ({terms, rhs} : norm_pb) : unit =
        let
          val n = Vector.length terms
        in
          if IntInf.<= (rhs, z0) then
            ()
          else if n = 0 then
            emit []
          else
            let
              val maxSum = Vector.foldl (fn ((c, _), acc) => IntInf.+ (acc, c)) z0 terms
            in
              if IntInf.< (maxSum, rhs) then
                emit []
              else if maxSum = rhs then
                (* Every literal is forced true. *)
                Vector.app (fn (_, l) => emit [l]) terms
              else if rhs = z1 then
                (* All coefficients are >= 1 after saturation/GCD -> pure clause! *)
                emit (Vector.foldr (fn ((_, l), acc) => l :: acc) [] terms)
              else
                let
                  val allOnes = Vector.all (fn (c, _) => c = z1) terms
                in
                  if allOnes then
                    let
                      val k = IntInf.toInt rhs
                      val lits = Vector.foldr (fn ((_, l), acc) => l :: acc) [] terms
                      val compK = n - k
                    in
                      if compK = 1 then
                        encodeAmo (List.map ~ lits)
                      else if compK <= k andalso n * compK <= 4000 then
                        encodeSeqAtMost (compK, List.map ~ lits)
                      else if k < compK andalso n * k <= 4000 then
                        encodeSeqAtLeast (k, lits)
                      else
                        encodeBinaryAdderGe (terms, rhs)
                    end
                  else
                    encodeBinaryAdderGe (terms, rhs)
                end
            end
        end

      val () =
        List.app (fn pb => List.app encodeNorm (normalize pb)) constraints
    in
      {numVars = !nextVar - 1, clauses = Vector.fromList (List.rev (!clausesRev))}
    end

  (* ---- Model Projection & Verification ---- *)

  fun projectModel (numVars : int, m : SatCore.model) : SatCore.model =
    List.filter (fn (v, _) => v >= 1 andalso v <= numVars) m

  fun evalTermsWithAssign (assign : int array, terms : (IntInf.int * lit) list) : IntInf.int option =
    let
      fun go ([], acc) = SOME acc
        | go ((c, l) :: rest, acc) =
            let
              val v = if l > 0 then l - 1 else ~l - 1
              val a = Array.sub (assign, v)
            in
              if a = 0 then NONE
              else
                let
                  val isTrue = if l > 0 then a = 1 else a = ~1
                  val acc' = if isTrue then IntInf.+ (acc, c) else acc
                in
                  go (rest, acc')
                end
            end
    in
      go (terms, z0)
    end

  fun verifyPb ({numVars, objective, constraints} : pb_problem, m : SatCore.model) : bool =
    if numVars < 0 then
      false
    else
      let
        fun checkLits ts = List.all (fn (_, l) => isValidLit (numVars, l)) ts
        val validProb =
          checkLits objective andalso List.all (fn {terms, ...} => checkLits terms) constraints
      in
        if not validProb then false
        else
          let
            val assign = Array.array (numVars, 0)
            fun load [] = true
              | load ((v, b) :: rest) =
                  if v < 1 orelse v > numVars then false
                  else
                    let
                      val want = if b then 1 else ~1
                      val cur = Array.sub (assign, v - 1)
                    in
                      if cur <> 0 andalso cur <> want then false
                      else (Array.update (assign, v - 1, want); load rest)
                    end
            fun checkCon ({terms, rel, rhs} : pb_constraint) : bool =
              case evalTermsWithAssign (assign, terms) of
                NONE => false
              | SOME s =>
                  (case rel of
                     Ge => IntInf.>= (s, rhs)
                   | Le => IntInf.<= (s, rhs)
                   | Eq => s = rhs)
          in
            load m andalso List.all checkCon constraints
          end
      end

  (* ---- Exact PB Decision & Optimization Solver ---- *)

  fun solve (opts : SatCore.options) (prob as {numVars, objective, constraints} : pb_problem) : pb_result =
    let
      (* Validate opts (including restart config and limits) and problem. *)
      val _ = SatCore.fromCnf opts {numVars = 0, clauses = Vector.fromList []}
      val lim = #limits opts
      val () = validateProblem (lim, prob)
      val baseCnf = encodeToCnf lim prob

      fun mkSubOpts (remConflicts : int) : SatCore.options =
        {
          restarts = #restarts opts,
          inprocessing = #inprocessing opts,
          phaseSaving = #phaseSaving opts,
          proofMode = SatCore.LogNone,
          limits = {
            maxVars = #maxVars lim,
            maxClauses = #maxClauses lim,
            maxTotalLits = #maxTotalLits lim,
            maxConflicts = Int.max (1, remConflicts),
            maxDecisions = #maxDecisions lim,
            maxBytes = #maxBytes lim
          }
        }
    in
      case objective of
        [] =>
          (case SatCore.solve (mkSubOpts (#maxConflicts lim)) baseCnf of
             SatCore.Sat {model, conflicts, ...} =>
               PbOptimal {model = projectModel (numVars, model), objVal = z0, conflicts = conflicts}
           | SatCore.Unsat {conflicts, ...} =>
               PbUnsat {conflicts = conflicts}
           | SatCore.Unknown {reason, conflicts, ...} =>
               PbUnknown {reason = reason, conflicts = conflicts})
      | _ =>
          let
            (* Canonicalize objective: obj(x) = objOffset + objGcd * sum (w'_i * p_i), w'_i > 0. *)
            fun accumObj ([], net, shift) = (net, shift)
              | accumObj ((c, l) :: rest, net, shift) =
                  let
                    val v = safeLitVar l
                  in
                    if c = z0 then accumObj (rest, net, shift)
                    else if l > 0 then
                      accumObj (rest, IntMap.insertWith IntInf.+ (net, v, c), shift)
                    else
                      accumObj (rest, IntMap.insertWith IntInf.+ (net, v, IntInf.~ c), IntInf.+ (shift, c))
                  end
            val (netObj, shift0) = accumObj (objective, (IntMap.empty : IntInf.int IntMap.map), z0)
            val (posObjTerms, objOffset) =
              IntMap.foldli
                (fn (v, c, (acc, off)) =>
                   if c = z0 then (acc, off)
                   else if IntInf.> (c, z0) then ((c, v) :: acc, off)
                   else
                     let
                       val ac = IntInf.~ c
                     in
                       ((ac, ~v) :: acc, IntInf.- (off, ac))
                     end)
                ([], shift0)
                netObj
            val objGcd =
              List.foldl (fn ((c, _), g) => if g = z0 then c else gcdInf (g, c)) z0 posObjTerms
            val redObjTerms =
              if IntInf.> (objGcd, z1) then
                List.map (fn (c, l) => (IntInf.div (c, objGcd), l)) posObjTerms
              else
                posObjTerms
            val effGcd = if objGcd = z0 then z1 else objGcd

            fun evalRed (m : SatCore.model) : IntInf.int =
              let
                val assign = Array.array (numVars, false)
                val () = List.app (fn (v, b) => if v >= 1 andalso v <= numVars then Array.update (assign, v - 1, b) else ()) m
                fun litVal l = if l > 0 then Array.sub (assign, l - 1) else not (Array.sub (assign, ~l - 1))
              in
                List.foldl (fn ((w, l), acc) => if litVal l then IntInf.+ (acc, w) else acc) z0 redObjTerms
              end

            fun toActual (red : IntInf.int) : IntInf.int =
              IntInf.+ (objOffset, IntInf.* (effGcd, red))
          in
            case SatCore.solve (mkSubOpts (#maxConflicts lim)) baseCnf of
              SatCore.Unsat {conflicts, ...} => PbUnsat {conflicts = conflicts}
            | SatCore.Unknown {reason, conflicts, ...} => PbUnknown {reason = reason, conflicts = conflicts}
            | SatCore.Sat {model, conflicts, ...} =>
                let
                  val initProj = projectModel (numVars, model)
                  val initUpper = evalRed initProj

                  fun optimizeLoop (bestM : SatCore.model, loRed : IntInf.int, hiRed : IntInf.int, totConfl : int)
                      : pb_result =
                    if IntInf.>= (loRed, hiRed) then
                      PbOptimal {model = bestM, objVal = toActual hiRed, conflicts = totConfl}
                    else
                      let
                        val rem = #maxConflicts lim - totConfl
                      in
                        if rem <= 0 then
                          PbFeasible {
                            model = bestM,
                            objVal = toActual hiRed,
                            bestBound = toActual loRed,
                            conflicts = totConfl
                          }
                        else
                          let
                            val gap = IntInf.- (hiRed, loRed)
                            val midRed =
                              if IntInf.<= (gap, IntInf.fromInt 4) then
                                IntInf.- (hiRed, z1)
                              else
                                IntInf.+ (loRed, IntInf.div (gap, IntInf.fromInt 2))
                            val boundCon : pb_constraint = {
                              terms = redObjTerms,
                              rel = Le,
                              rhs = midRed
                            }
                            val stepProb : pb_problem = {
                              numVars = numVars,
                              objective = [],
                              constraints = boundCon :: constraints
                            }
                            val stepCnfOpt =
                              (SOME (encodeToCnf lim stepProb))
                              handle SatError.Error {code = SatError.LimitExceeded, ...} => NONE
                          in
                            case stepCnfOpt of
                              NONE =>
                                PbFeasible {
                                  model = bestM,
                                  objVal = toActual hiRed,
                                  bestBound = toActual loRed,
                                  conflicts = totConfl
                                }
                            | SOME stepCnf =>
                                (case SatCore.solve (mkSubOpts rem) stepCnf of
                                   SatCore.Sat {model = m2, conflicts = c2, ...} =>
                                     let
                                       val proj2 = projectModel (numVars, m2)
                                       val hi2 = evalRed proj2
                                     in
                                       optimizeLoop (proj2, loRed, hi2, totConfl + c2)
                                     end
                                 | SatCore.Unsat {conflicts = c2, ...} =>
                                     optimizeLoop (bestM, IntInf.+ (midRed, z1), hiRed, totConfl + c2)
                                 | SatCore.Unknown {conflicts = c2, ...} =>
                                     PbFeasible {
                                       model = bestM,
                                       objVal = toActual hiRed,
                                       bestBound = toActual loRed,
                                       conflicts = totConfl + c2
                                     })
                          end
                      end
                in
                  if List.null redObjTerms then
                    PbOptimal {model = initProj, objVal = objOffset, conflicts = conflicts}
                  else
                    optimizeLoop (initProj, z0, initUpper, conflicts)
                end
          end
    end

  (* ---- OPB Parser & Canonical Formatter ---- *)

  fun parseOpb (lim : SatCore.limits) (text : string) : pb_problem =
    let
      val () = SatCore.validateLimits lim
      val len = String.size text
      val () =
        if IntInf.> (IntInf.fromInt len, #maxBytes lim) then
          SatError.fail (SatError.LimitExceeded, "SatPb.parseOpb: input exceeds maxBytes")
        else ()

      val maxVars = #maxVars lim
      val maxClauses = #maxClauses lim
      val maxTotalLits = #maxTotalLits lim
      val maxCoeffDigits = 1000

      fun isWs c = (c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n")
      fun isDigit c = (c >= #"0" andalso c <= #"9")

      val declaredVars : int ref = ref 0
      val maxSeenVar : int ref = ref 0

      fun parseNatBounded (i : int, cap : int, label : string) : int * int =
        if i >= len orelse not (isDigit (String.sub (text, i))) then
          SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected integer for " ^ label)
        else
          let
            fun loop (k, acc) =
              if k < len andalso isDigit (String.sub (text, k)) then
                let
                  val d = Char.ord (String.sub (text, k)) - Char.ord #"0"
                in
                  if d > cap orelse acc > (cap - d) div 10 then
                    SatError.fail (SatError.LimitExceeded, "SatPb.parseOpb: " ^ label ^ " exceeds limit")
                  else
                    loop (k + 1, acc * 10 + d)
                end
              else
                (acc, k)
          in
            loop (i, 0)
          end

      fun scanCommentLine (startI : int) : int =
        let
          fun findEnd i =
            if i >= len then len
            else if String.sub (text, i) = #"\n" then i + 1
            else findEnd (i + 1)
          val lineEnd = findEnd startI
          val key = "#variable="
          val keyLen = String.size key
          fun searchVar i =
            if i + keyLen > lineEnd then ()
            else if String.substring (text, i, keyLen) = key then
              let
                fun skipSp j =
                  if j < lineEnd andalso (String.sub (text, j) = #" " orelse String.sub (text, j) = #"\t") then
                    skipSp (j + 1)
                  else j
                val j = skipSp (i + keyLen)
              in
                if j < lineEnd andalso isDigit (String.sub (text, j)) then
                  let
                    val (nv, _) = parseNatBounded (j, maxVars, "#variable")
                  in
                    if nv > !declaredVars then declaredVars := nv else ()
                  end
                else ()
              end
            else searchVar (i + 1)
          val () = searchVar startI
        in
          lineEnd
        end

      fun skipWsAndComments (i : int, atLineStart : bool) : int =
        if i >= len then len
        else
          let
            val c = String.sub (text, i)
          in
            if c = #"\n" then skipWsAndComments (i + 1, true)
            else if isWs c then skipWsAndComments (i + 1, atLineStart)
            else if atLineStart andalso c = #"*" then
              skipWsAndComments (scanCommentLine (i + 1), true)
            else i
          end

      fun skipWs i =
        if i < len andalso isWs (String.sub (text, i)) then skipWs (i + 1)
        else i

      fun parseSignedIntInf (i : int) : IntInf.int * int =
        let
          val j = skipWs i
          val () =
            if j >= len then
              SatError.fail (SatError.CodecError, "SatPb.parseOpb: unexpected EOF expecting integer")
            else ()
          val c0 = String.sub (text, j)
          val (neg, startD) =
            if c0 = #"+" then (false, skipWs (j + 1))
            else if c0 = #"-" then (true, skipWs (j + 1))
            else if isDigit c0 then (false, j)
            else SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected signed integer")
          val () =
            if startD >= len orelse not (isDigit (String.sub (text, startD))) then
              SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected digits in integer")
            else ()
          val ten = IntInf.fromInt 10
          fun digits (k, acc, dCnt) =
            if k < len andalso isDigit (String.sub (text, k)) then
              if dCnt >= maxCoeffDigits then
                SatError.fail (SatError.LimitExceeded, "SatPb.parseOpb: integer coefficient exceeds digit cap")
              else
                let
                  val d = IntInf.fromInt (Char.ord (String.sub (text, k)) - Char.ord #"0")
                in
                  digits (k + 1, IntInf.+ (IntInf.* (acc, ten), d), dCnt + 1)
                end
            else
              (acc, k)
          val (mag, afterIdx) = digits (startD, z0, 0)
        in
          (if neg then IntInf.~ mag else mag, afterIdx)
        end

      fun parseLit (i : int) : lit * int =
        let
          val j0 = skipWs i
          (* Allow optional '*' multiplier between coefficient and variable. *)
          val j =
            if j0 < len andalso String.sub (text, j0) = #"*" then skipWs (j0 + 1)
            else j0
          val () =
            if j >= len then
              SatError.fail (SatError.CodecError, "SatPb.parseOpb: unexpected EOF expecting variable")
            else ()
          val (neg, xPos) =
            if String.sub (text, j) = #"~" then (true, j + 1)
            else (false, j)
          val () =
            if xPos >= len orelse String.sub (text, xPos) <> #"x" then
              SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected variable 'x<k>'")
            else ()
          val (v, afterIdx) = parseNatBounded (xPos + 1, maxVars, "variable index")
          val () =
            if v <= 0 then
              SatError.fail (SatError.InvalidLiteral, "SatPb.parseOpb: variable index must be >= 1")
            else if v > !maxSeenVar then
              maxSeenVar := v
            else ()
        in
          (if neg then ~v else v, afterIdx)
        end

      val totalTerms : int ref = ref 0

      fun parseTermList (i : int, accRev : (IntInf.int * lit) list)
          : (IntInf.int * lit) list * int =
        let
          val j = skipWs i
        in
          if j >= len then
            SatError.fail (SatError.CodecError, "SatPb.parseOpb: unexpected EOF inside term list")
          else
            let
              val c = String.sub (text, j)
            in
              if c = #";" orelse c = #">" orelse c = #"<" orelse c = #"=" then
                (List.rev accRev, j)
              else
                let
                  val (coeff, i1) = parseSignedIntInf j
                  val (litVal, i2) = parseLit i1
                  val nt = !totalTerms + 1
                in
                  if nt > maxTotalLits then
                    SatError.fail (SatError.LimitExceeded, "SatPb.parseOpb: total terms exceed maxTotalLits")
                  else
                    (totalTerms := nt;
                     parseTermList (i2, (coeff, litVal) :: accRev))
                end
            end
        end

      (* Parse optional 'min: ... ;' objective. *)
      val i0 = skipWsAndComments (0, true)
      val (objective, iAfterObj) =
        if i0 + 4 <= len andalso String.substring (text, i0, 4) = "min:" then
          let
            val (terms, iEnd) = parseTermList (i0 + 4, [])
            val iSemi = skipWs iEnd
          in
            if iSemi >= len orelse String.sub (text, iSemi) <> #";" then
              SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected ';' after objective")
            else
              (terms, iSemi + 1)
          end
        else
          ([], i0)

      fun parseConstraints (i : int, atStart : bool, consRev : pb_constraint list, cCnt : int) : pb_constraint list =
        let
          val j = skipWsAndComments (i, atStart)
        in
          if j >= len then
            List.rev consRev
          else if cCnt >= maxClauses then
            SatError.fail (SatError.LimitExceeded, "SatPb.parseOpb: constraint count exceeds maxClauses")
          else
            let
              val (terms, iRel) = parseTermList (j, [])
              val k = skipWs iRel
              val (relOp, iRhs) =
                if k + 2 <= len andalso String.substring (text, k, 2) = ">=" then (Ge, k + 2)
                else if k + 2 <= len andalso String.substring (text, k, 2) = "<=" then (Le, k + 2)
                else if k < len andalso String.sub (text, k) = #"=" then (Eq, k + 1)
                else SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected relation '>=', '<=', or '='")
              val (rhsVal, iSemi0) = parseSignedIntInf iRhs
              val iSemi = skipWs iSemi0
              val () =
                if iSemi >= len orelse String.sub (text, iSemi) <> #";" then
                  SatError.fail (SatError.CodecError, "SatPb.parseOpb: expected ';' terminating constraint")
                else ()
              val con : pb_constraint = {terms = terms, rel = relOp, rhs = rhsVal}
            in
              parseConstraints (iSemi + 1, false, con :: consRev, cCnt + 1)
            end
        end

      val constraints = parseConstraints (iAfterObj, List.null objective, [], 0)
      val finalVars = Int.max (!declaredVars, !maxSeenVar)
    in
      {numVars = finalVars, objective = objective, constraints = constraints}
    end

  fun formatOpb ({numVars, objective, constraints} : pb_problem) : string =
    let
      val () =
        if numVars < 0 then
          SatError.fail (SatError.InvalidFormula, "SatPb.formatOpb: numVars must be non-negative")
        else ()
      val buf = CharBuf.new 128

      fun emitLit (l : lit) : unit =
        if not (isValidLit (numVars, l)) then
          SatError.fail (SatError.InvalidLiteral, "SatPb.formatOpb: literal out of range")
        else if l > 0 then
          (CharBuf.pushChar (buf, #"x");
           CharBuf.pushString (buf, Int.toString l))
        else
          (CharBuf.pushString (buf, "~x");
           CharBuf.pushString (buf, Int.toString (~l)))

      fun emitTerms [] = ()
        | emitTerms ((c, l) :: rest) =
            (CharBuf.pushString (buf, fmtSignedCoeff c);
             CharBuf.pushChar (buf, #" ");
             emitLit l;
             CharBuf.pushChar (buf, #" ");
             emitTerms rest)

      val () =
        (CharBuf.pushString (buf, "* #variable= ");
         CharBuf.pushString (buf, Int.toString numVars);
         CharBuf.pushString (buf, " #constraint= ");
         CharBuf.pushString (buf, Int.toString (List.length constraints));
         CharBuf.pushChar (buf, #"\n"))

      val () =
        if List.null objective then ()
        else
          (CharBuf.pushString (buf, "min: ");
           emitTerms objective;
           CharBuf.pushString (buf, ";\n"))

      fun emitCon ({terms, rel, rhs} : pb_constraint) : unit =
        let
          val relStr =
            case rel of
              Ge => ">= "
            | Le => "<= "
            | Eq => "= "
        in
          emitTerms terms;
          CharBuf.pushString (buf, relStr);
          CharBuf.pushString (buf, fmtIntInf rhs);
          CharBuf.pushString (buf, " ;\n")
        end

      val () = List.app emitCon constraints
    in
      CharBuf.toString buf
    end
end
