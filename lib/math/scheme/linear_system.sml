(* Linear systems of hypersurfaces on affine, projective, weighted projective,
   and product-projective ambient spaces: complete and partial systems, exact
   RREF subspace representation, base loci, subsystems through points with
   Hasse-derivative multiplicities (char 0 and char p), scheme containment,
   traces, fixed-component reduction, and induced rational maps.

   Implements: LINEAR_SYSTEM where type 'a ambient = 'a Scheme.ambient
   where type 'a scheme = 'a Scheme.scheme
   where type 'a scheme_map = 'a SchemeMap.scheme_map *)

structure LinearSystem :> LINEAR_SYSTEM
    where type 'a ambient = 'a Scheme.ambient
    where type 'a scheme = 'a Scheme.scheme
    where type 'a scheme_map = 'a SchemeMap.scheme_map =
struct
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type 'a ambient = 'a Scheme.ambient
  type 'a scheme = 'a Scheme.scheme
  type 'a scheme_map = 'a SchemeMap.scheme_map

  type 'a linear_system = {
    ambient : 'a ambient,
    totalDeg : int,
    multiDeg : int vector,
    monomials : MPoly.mono vector,
    basis : 'a MPoly.mpoly vector,
    coeffMat : 'a MatCtx.mat
  }

  val defaultBudget : budget = {
    math = MathBudget.default,
    maxAmbientDim = 16,
    maxDegree = 64,
    maxBasisSize = 256,
    maxBlowupSteps = 32,
    maxTwistRange = 64,
    maxPoints = 65536,
    maxPrecisionBits = 512,
    maxQuadratureNodes = 256,
    maxFanCones = 1024
  }

  (* ---- Local budget, ambient, and monomial helpers ---- *)

  fun validateBudget (bdg : budget, oper : string) : unit =
    if #maxAmbientDim bdg < 0 orelse #maxDegree bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxBlowupSteps bdg < 0 orelse #maxTwistRange bdg < 0 orelse #maxPoints bdg < 0
       orelse #maxPrecisionBits bdg < 0 orelse #maxQuadratureNodes bdg < 0
       orelse #maxFanCones bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "scheme budget limits must be non-negative")
    else ()

  fun toCommAlgBudget (bdg : budget) : PolyIdeal.budget =
    let val mb = #math bdg in
      {
        math = mb,
        maxSPolys = Int.max (64, Int.min (#maxIters mb, 5000)),
        maxMatrixRows = Int.max (64, Int.min (#maxMatrixDim mb * 4, 4096)),
        maxMatrixCols = Int.max (64, Int.min (#maxMatrixDim mb * 8, 8192)),
        maxNnz = Int.max (4096, Int.min (#maxIters mb * 2, 2000000)),
        maxBasisSize = Int.max (1, #maxBasisSize bdg),
        maxDegree = Int.max (1, #maxDegree bdg),
        maxTerms = Int.max (256, Int.min (#maxIters mb * 4, 20000))
      }
    end

  fun requireDecided (oper : string, dec : ('a, 'p) MathError.decision) : 'a =
    case dec of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, oper, reason)

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

  fun equalAmbientKind (Scheme.Affine a, Scheme.Affine b) = a = b
    | equalAmbientKind (Scheme.Projective a, Scheme.Projective b) = a = b
    | equalAmbientKind (Scheme.WeightedProjective a, Scheme.WeightedProjective b) = equalIntVec (a, b)
    | equalAmbientKind (Scheme.ProductProjective a, Scheme.ProductProjective b) = equalIntVec (a, b)
    | equalAmbientKind _ = false

  fun equalAmbient (a1 : 'a ambient, a2 : 'a ambient) : bool =
    let
      val r1 = #ring (Scheme.ambientField a1)
      val r2 = #ring (Scheme.ambientField a2)
    in
      equalAmbientKind (Scheme.ambientKind a1, Scheme.ambientKind a2)
      andalso equalSpec (Scheme.ambientRingSpec a1, Scheme.ambientRingSpec a2)
      andalso #characteristic r1 = #characteristic r2
      andalso #name r1 = #name r2
    end

  fun requireSameAmbient (oper : string, a1 : 'a ambient, a2 : 'a ambient) : unit =
    if equalAmbient (a1, a2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper,
           "linear systems or schemes belong to different ambient spaces")

  fun numVarsOf (amb : 'a ambient) : int =
    Vector.length (#vars (Scheme.ambientRingSpec amb))

  fun weightedDot (w : int vector, m : MPoly.mono) : int =
    let
      val n = Vector.length w
      fun go (i, acc) =
        if i >= n then acc else go (i + 1, acc + Vector.sub (w, i) * Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun monoCompareLex (a : MPoly.mono, b : MPoly.mono) : order =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | c => c
    in
      go 0
    end

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  (* Enumerate all monomials for `(amb, multiDeg)` with explicit count ceiling *)
  fun enumerateMonomials (bdg : budget, oper : string, amb : 'a ambient, mdeg : int vector)
        : MPoly.mono vector =
    let
      val maxCount = Int.max (64, Int.min (#maxMatrixDim (#math bdg) * 8, 8192))
      fun checkCount (c : int) : unit =
        if c > maxCount then
          MathError.raiseError (MathError.Budget, oper,
            "monomial basis size exceeds linear system budget")
        else ()
      fun enumExact (n : int, deg : int, acc : int list list, count : int) : int list list * int =
        if deg < 0 then (acc, count)
        else if n = 0 then
          if deg = 0 then (checkCount (count + 1); ([] :: acc, count + 1))
          else (acc, count)
        else if n = 1 then
          (checkCount (count + 1); ([deg] :: acc, count + 1))
        else
          let
            fun loop (e, curAcc, curCnt) =
              if e < 0 then (curAcc, curCnt)
              else
                let val (sub, cnt1) = enumExact (n - 1, deg - e, [], curCnt) in
                  loop (e - 1, List.foldl (fn (tail, a) => (e :: tail) :: a) curAcc sub, cnt1)
                end
          in
            loop (deg, acc, count)
          end
      fun enumLeq (n : int, maxD : int) : int list list =
        let
          fun loop (d, acc, cnt) =
            if d > maxD then acc
            else
              let val (ds, cnt') = enumExact (n, d, acc, cnt) in
                loop (d + 1, ds, cnt')
              end
        in
          loop (0, [], 0)
        end
      fun enumWeighted (ws : int vector, deg : int) : int list list =
        let
          val n = Vector.length ws
          fun go (idx, rem, cnt) : int list list * int =
            if rem < 0 then ([], cnt)
            else if idx >= n then
              if rem = 0 then (checkCount (cnt + 1); ([[]], cnt + 1))
              else ([], cnt)
            else
              let
                val wi = Vector.sub (ws, idx)
                val maxE = rem div wi
                fun loop (e, acc, c) =
                  if e < 0 then (acc, c)
                  else
                    let val (tails, c1) = go (idx + 1, rem - e * wi, c) in
                      loop (e - 1, List.foldl (fn (t, a) => (e :: t) :: a) acc tails, c1)
                    end
              in
                loop (maxE, [], cnt)
              end
        in
          #1 (go (0, deg, 0))
        end
      val rawList =
        case Scheme.ambientKind amb of
          Scheme.Affine n => enumLeq (n, Vector.sub (mdeg, 0))
        | Scheme.Projective n => #1 (enumExact (n + 1, Vector.sub (mdeg, 0), [], 0))
        | Scheme.WeightedProjective ws => enumWeighted (ws, Vector.sub (mdeg, 0))
        | Scheme.ProductProjective dims =>
            let
              val r = Vector.length dims
              fun prod (b, acc, cnt) =
                if b >= r then acc
                else
                  let
                    val sz = Vector.sub (dims, b) + 1
                    val db = Vector.sub (mdeg, b)
                    val (cur, _) = enumExact (sz, db, [], 0)
                    val newCnt = List.length acc * List.length cur
                    val () = checkCount newCnt
                    val next = List.concat (List.map (fn pref => List.map (fn c => pref @ c) cur) acc)
                  in
                    prod (b + 1, next, newCnt)
                  end
            in
              prod (0, [[]], 1)
            end
      val monoList = List.map Vector.fromList rawList
      (* Canonical descending lex order on monomials *)
      val sorted = mergeSortBy (fn (a, b) =>
        case monoCompareLex (a, b) of
          GREATER => LESS
        | LESS => GREATER
        | EQUAL => EQUAL) monoList
    in
      Vector.fromList sorted
    end

  fun findMonoIndex (monos : MPoly.mono vector, target : MPoly.mono) : int option =
    let
      val n = Vector.length monos
      (* monos are sorted descending by monoCompareLex *)
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val mv = Vector.sub (monos, mid)
          in
            case monoCompareLex (target, mv) of
              EQUAL => SOME mid
            | GREATER => bsearch (lo, mid - 1)
            | LESS => bsearch (mid + 1, hi)
          end
    in
      bsearch (0, n - 1)
    end

  fun polyToRowOpt (rCtx : 'a RingCtx.ring_ctx, monos : MPoly.mono vector, p : 'a MPoly.mpoly)
        : 'a vector option =
    let
      val k = Vector.length monos
      val arr = Array.array (k, #zero rCtx)
      fun fill [] = SOME (Array.vector arr)
        | fill ((c, m) :: rest) =
            case findMonoIndex (monos, m) of
              NONE => NONE
            | SOME idx =>
                (Array.update (arr, idx, #add rCtx (Array.sub (arr, idx), c));
                 fill rest)
    in
      fill (MPoly.toTerms p)
    end

  fun rowToPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                 monos : MPoly.mono vector, row : 'a vector) : 'a MPoly.mpoly =
    let
      val k = Vector.length monos
      fun collect (i, acc) =
        if i >= k then acc
        else
          let val c = Vector.sub (row, i) in
            if #isZero rCtx c then collect (i + 1, acc)
            else collect (i + 1, (c, Vector.sub (monos, i)) :: acc)
          end
    in
      MPoly.fromTerms rCtx (sp, collect (0, []))
    end

  (* Canonical RREF basis matrix (keeping only the `rank` nonzero rows) *)
  fun rrefNonzeroRows (fctx : 'a RingCtx.field_ctx, mat : 'a MatCtx.mat) : 'a MatCtx.mat =
    if Vector.length mat = 0 then Vector.fromList []
    else if Vector.length (Vector.sub (mat, 0)) = 0 then Vector.fromList []
    else
      let
        val {echelon, rank, ...} = MatCtx.echelonForm fctx mat
      in
        Vector.tabulate (rank, fn i => Vector.sub (echelon, i))
      end

  fun buildSystem (amb : 'a ambient, totalDeg : int, multiDeg : int vector,
                   monos : MPoly.mono vector, rawMat : 'a MatCtx.mat) : 'a linear_system =
    let
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val rref = rrefNonzeroRows (fctx, rawMat)
      val basis = Vector.map (fn row => rowToPoly (rCtx, sp, monos, row)) rref
    in
      {
        ambient = amb,
        totalDeg = totalDeg,
        multiDeg = multiDeg,
        monomials = monos,
        basis = basis,
        coeffMat = rref
      }
    end

  (* ---- Construction and inspection ---- *)

  fun completeWithBudget (bdg : budget) (amb : 'a ambient, deg : int) : 'a linear_system =
    let
      val () = validateBudget (bdg, "LinearSystem.completeWithBudget")
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "LinearSystem.completeWithBudget",
            "linear system degree must be non-negative")
        else if deg > #maxDegree bdg then
          MathError.raiseError (MathError.Budget, "LinearSystem.completeWithBudget",
            "linear system degree exceeds maxDegree budget")
        else ()
      val mdeg =
        case Scheme.ambientKind amb of
          Scheme.ProductProjective dims => Vector.tabulate (Vector.length dims, fn _ => deg)
        | _ => Vector.fromList [deg]
      val totalDeg = Vector.foldl (op +) 0 mdeg
      val monos = enumerateMonomials (bdg, "LinearSystem.completeWithBudget", amb, mdeg)
      val k = Vector.length monos
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val z = #zero rCtx
      val o1 = #one rCtx
      val idMat = Vector.tabulate (k, fn i => Vector.tabulate (k, fn j => if i = j then o1 else z))
      val basis = Vector.map (fn m => MPoly.fromTerms rCtx (sp, [(o1, m)])) monos
    in
      {
        ambient = amb,
        totalDeg = totalDeg,
        multiDeg = mdeg,
        monomials = monos,
        basis = basis,
        coeffMat = idMat
      }
    end

  fun complete (amb : 'a ambient, deg : int) : 'a linear_system =
    completeWithBudget defaultBudget (amb, deg)

  fun completeMultiDegree (amb : 'a ambient, mdeg : int vector) : 'a linear_system =
    let
      val expectedLen =
        case Scheme.ambientKind amb of
          Scheme.ProductProjective dims => Vector.length dims
        | _ => 1
      val () =
        if Vector.length mdeg <> expectedLen then
          MathError.raiseError (MathError.DimensionMismatch, "LinearSystem.completeMultiDegree",
            "multi-degree length does not match ambient grading rank")
        else if Vector.exists (fn d => d < 0) mdeg then
          MathError.raiseError (MathError.Domain, "LinearSystem.completeMultiDegree",
            "multi-degree entries must be non-negative")
        else ()
      val totalDeg = Vector.foldl (op +) 0 mdeg
      val () =
        if totalDeg > #maxDegree defaultBudget then
          MathError.raiseError (MathError.Budget, "LinearSystem.completeMultiDegree",
            "multi-degree total exceeds maxDegree budget")
        else ()
      val monos = enumerateMonomials (defaultBudget, "LinearSystem.completeMultiDegree", amb, mdeg)
      val k = Vector.length monos
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val z = #zero rCtx
      val o1 = #one rCtx
      val idMat = Vector.tabulate (k, fn i => Vector.tabulate (k, fn j => if i = j then o1 else z))
      val basis = Vector.map (fn m => MPoly.fromTerms rCtx (sp, [(o1, m)])) monos
    in
      {
        ambient = amb,
        totalDeg = totalDeg,
        multiDeg = mdeg,
        monomials = monos,
        basis = basis,
        coeffMat = idMat
      }
    end

  fun isHomogeneousForGradings (gradings : int vector list, p : 'a MPoly.mpoly) : bool =
    case (gradings, MPoly.toTerms p) of
      ([], _) => true
    | (_, []) => true
    | (gs, (_, m0) :: rest) =>
        List.all (fn w =>
          let val d0 = weightedDot (w, m0) in
            List.all (fn (_, m) => weightedDot (w, m) = d0) rest
          end) gs

  fun fromSections (amb : 'a ambient, forms : 'a MPoly.mpoly list) : 'a linear_system =
    let
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
      val gradings = Scheme.ambientGradings amb
      val () =
        List.app (fn f =>
          if equalSpec (MPoly.spec f, sp) then ()
          else MathError.raiseError (MathError.RingMismatch, "LinearSystem.fromSections",
                 "section polynomial does not belong to ambient coordinate ring")) forms
      val nz = List.filter (fn f => not (MPoly.isZero f)) forms
    in
      case nz of
        [] =>
          let
            val mdeg =
              case Scheme.ambientKind amb of
                Scheme.ProductProjective dims => Vector.tabulate (Vector.length dims, fn _ => 0)
              | _ => Vector.fromList [0]
            val monos = enumerateMonomials (defaultBudget, "LinearSystem.fromSections", amb, mdeg)
          in
            buildSystem (amb, 0, mdeg, monos, Vector.fromList [])
          end
      | f0 :: rest =>
          let
            val (totalDeg, mdeg) =
              if List.null gradings then
                let
                  val maxD = List.foldl (fn (f, mx) => Int.max (mx, MPoly.totalDegree f)) 0 nz
                in
                  (maxD, Vector.fromList [maxD])
                end
              else
                let
                  val () =
                    List.app (fn f =>
                      if isHomogeneousForGradings (gradings, f) then ()
                      else MathError.raiseError (MathError.Domain, "LinearSystem.fromSections",
                             "section form is not homogeneous with respect to ambient gradings")) nz
                  fun degVecOf f =
                    case MPoly.toTerms f of
                      [] => Vector.fromList (List.map (fn _ => 0) gradings)
                    | (_, m0) :: _ => Vector.fromList (List.map (fn w => weightedDot (w, m0)) gradings)
                  val d0 = degVecOf f0
                  val () =
                    List.app (fn f =>
                      if equalIntVec (degVecOf f, d0) then ()
                      else MathError.raiseError (MathError.Domain, "LinearSystem.fromSections",
                             "all section forms must share the same degree/multi-degree")) rest
                in
                  (Vector.foldl (op +) 0 d0, d0)
                end
            val monos = enumerateMonomials (defaultBudget, "LinearSystem.fromSections", amb, mdeg)
            val rows =
              Vector.fromList (List.map (fn f =>
                Option.valOf (polyToRowOpt (rCtx, monos, f))) nz)
          in
            buildSystem (amb, totalDeg, mdeg, monos, rows)
          end
    end

  fun ambientOf (ls : 'a linear_system) : 'a ambient = #ambient ls
  fun degree (ls : 'a linear_system) : int = #totalDeg ls
  fun multiDegree (ls : 'a linear_system) : int vector = #multiDeg ls
  fun sections (ls : 'a linear_system) : 'a MPoly.mpoly vector = #basis ls
  fun vectorSpaceDim (ls : 'a linear_system) : int = Vector.length (#basis ls)
  fun dimension (ls : 'a linear_system) : int = vectorSpaceDim ls - 1
  fun isEmpty (ls : 'a linear_system) : bool = vectorSpaceDim ls = 0

  fun rowInRrefSpan (fctx : 'a RingCtx.field_ctx, rref : 'a MatCtx.mat, row0 : 'a vector) : bool =
    let
      val rCtx = #ring fctx
      val nRows = Vector.length rref
      val nCols = Vector.length row0
      val work = Array.tabulate (nCols, fn j => Vector.sub (row0, j))
      fun reduceRow i =
        if i >= nRows then ()
        else
          let
            val rRow = Vector.sub (rref, i)
            fun findPiv j =
              if j >= nCols then ~1
              else if not (#isZero rCtx (Vector.sub (rRow, j))) then j
              else findPiv (j + 1)
            val piv = findPiv 0
          in
            if piv >= 0 then
              let val factor = Array.sub (work, piv) in
                if not (#isZero rCtx factor) then
                  let
                    fun subCols j =
                      if j >= nCols then ()
                      else
                        let
                          val cur = Array.sub (work, j)
                          val subV = #mul rCtx (factor, Vector.sub (rRow, j))
                        in
                          Array.update (work, j, #sub rCtx (cur, subV));
                          subCols (j + 1)
                        end
                  in
                    subCols piv
                  end
                else ();
                reduceRow (i + 1)
              end
            else reduceRow (i + 1)
          end
      val () = reduceRow 0
      fun allZero j =
        j >= nCols orelse (#isZero rCtx (Array.sub (work, j)) andalso allZero (j + 1))
    in
      allZero 0
    end

  fun containsSection (ls : 'a linear_system, f : 'a MPoly.mpoly) : bool =
    let
      val amb = #ambient ls
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val sp = Scheme.ambientRingSpec amb
    in
      if not (equalSpec (MPoly.spec f, sp)) then false
      else if MPoly.isZero f then true
      else
        case polyToRowOpt (rCtx, #monomials ls, f) of
          NONE => false
        | SOME row => rowInRrefSpan (fctx, #coeffMat ls, row)
    end

  fun equal (ls1 : 'a linear_system, ls2 : 'a linear_system) : bool =
    if not (equalAmbient (#ambient ls1, #ambient ls2))
       orelse not (equalIntVec (#multiDeg ls1, #multiDeg ls2))
    then false
    else
      let
        val m1 = #coeffMat ls1
        val m2 = #coeffMat ls2
        val rCtx = #ring (Scheme.ambientField (#ambient ls1))
        val nr = Vector.length m1
      in
        nr = Vector.length m2
        andalso
        let
          fun eqRows i =
            if i >= nr then true
            else
              let
                val a = Vector.sub (m1, i)
                val b = Vector.sub (m2, i)
                val nc = Vector.length a
                fun eqCols j =
                  j >= nc orelse (#equal rCtx (Vector.sub (a, j), Vector.sub (b, j)) andalso eqCols (j + 1))
              in
                nc = Vector.length b andalso eqCols 0 andalso eqRows (i + 1)
              end
        in
          eqRows 0
        end
      end

  (* ---- Base locus, subsystems, multiplicities, containment, traces, reduction, maps ---- *)

  fun baseScheme (ls : 'a linear_system) : 'a scheme =
    Scheme.fromPolys (#ambient ls, Vector.foldr (op ::) [] (#basis ls))

  fun baseLocus (bdg : budget) (ls : 'a linear_system)
        : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.baseLocus")
      val bs = baseScheme ls
    in
      case Scheme.saturatedIdeal bdg bs of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat => MathError.Decided (Scheme.fromIdeal (#ambient ls, sat))
    end

  fun isBasePointFree (bdg : budget) (ls : 'a linear_system) : bool =
    let
      val () = validateBudget (bdg, "LinearSystem.isBasePointFree")
      val bl = requireDecided ("LinearSystem.isBasePointFree", baseLocus bdg ls)
    in
      Scheme.isEmpty bdg bl
    end

  fun baseComponents (bdg : budget)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (ls : 'a linear_system) : ('a scheme list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.baseComponents")
    in
      case baseLocus bdg ls of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided bl => Scheme.irreducibleComponents bdg factorUni bl
    end

  (* Exact Hasse derivative D^{(alpha)} f evaluated at `pt` over ANY characteristic *)
  fun binomInf (n : int, k : int) : IntInf.int =
    if k < 0 orelse n < k then IntInf.fromInt 0
    else if k = 0 orelse k = n then IntInf.fromInt 1
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then acc
          else go (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        go (1, IntInf.fromInt 1)
      end

  fun evalHasseDerivAt (rCtx : 'a RingCtx.ring_ctx, p : 'a MPoly.mpoly,
                        alpha : int vector, pt : 'a vector) : 'a =
    let
      val nv = Vector.length alpha
      val oneInf = IntInf.fromInt 1
    in
      List.foldl (fn ((c, beta), acc) =>
        let
          fun termEval (i, bProd, pProd) =
            if i >= nv then
              let val coef = #mul rCtx (c, #fromInt rCtx bProd) in
                #add rCtx (acc, #mul rCtx (coef, pProd))
              end
            else
              let
                val ai = Vector.sub (alpha, i)
                val bi = Vector.sub (beta, i)
              in
                if bi < ai then acc
                else
                  let
                    val bNew = if ai = 0 then bProd else IntInf.* (bProd, binomInf (bi, ai))
                    val diff = bi - ai
                    val pNew =
                      if diff = 0 then pProd
                      else #mul rCtx (pProd, RingCtx.pow rCtx (Vector.sub (pt, i), IntInf.fromInt diff))
                  in
                    termEval (i + 1, bNew, pNew)
                  end
              end
        in
          termEval (0, oneInf, #one rCtx)
        end) (#zero rCtx) (MPoly.toTerms p)
    end

  fun enumMultiIndicesLeq (nv : int, maxOrder : int) : int vector list =
    let
      fun enumExact (k, deg) =
        if k = 0 then (if deg = 0 then [[]] else [])
        else if k = 1 then [[deg]]
        else
          let
            fun loop e =
              if e > deg then []
              else List.map (fn tail => e :: tail) (enumExact (k - 1, deg - e)) @ loop (e + 1)
          in
            loop 0
          end
      fun allUpTo (d, acc) =
        if d > maxOrder then acc
        else allUpTo (d + 1, acc @ enumExact (nv, d))
    in
      List.map Vector.fromList (allUpTo (0, []))
    end

  fun throughPointsWithMult (ls : 'a linear_system, ptMults : ('a vector * int) list) : 'a linear_system =
    let
      val amb = #ambient ls
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val nv = numVarsOf amb
      val () =
        List.app (fn (pt, m) =>
          if Vector.length pt <> nv then
            MathError.raiseError (MathError.DimensionMismatch, "LinearSystem.throughPointsWithMult",
              "point coordinate length does not match ambient space")
          else if m < 0 then
            MathError.raiseError (MathError.Domain, "LinearSystem.throughPointsWithMult",
              "point multiplicity must be non-negative")
          else ()) ptMults
      val k = vectorSpaceDim ls
    in
      if k = 0 orelse List.null ptMults then ls
      else
        let
          val basis = #basis ls
          (* Build condition columns: for each (pt, m) and each |alpha| <= m-1,
             column c has entries [D^{alpha} s_0(pt), ..., D^{alpha} s_{k-1}(pt)] *)
          val condCols =
            List.concat (List.map (fn (pt, m) =>
              if m = 0 then []
              else
                let val alphas = enumMultiIndicesLeq (nv, m - 1) in
                  List.map (fn alpha =>
                    Vector.tabulate (k, fn j => evalHasseDerivAt (rCtx, Vector.sub (basis, j), alpha, pt)))
                    alphas
                end) ptMults)
        in
          if List.null condCols then ls
          else
            let
              val nConds = List.length condCols
              val colVec = Vector.fromList condCols
              (* A is k x nConds; left kernel {v : v * A = 0} gives combinations vanishing on all conditions *)
              val matA =
                Vector.tabulate (k, fn j =>
                  Vector.tabulate (nConds, fn c => Vector.sub (Vector.sub (colVec, c), j)))
              val kerMat = MatCtx.ker fctx matA
            in
              if Vector.length kerMat = 0 then
                buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, Vector.fromList [])
              else
                let val newRaw = MatCtx.mul rCtx (kerMat, #coeffMat ls) in
                  buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, newRaw)
                end
            end
        end
    end

  fun throughPoints (ls : 'a linear_system, pts : 'a vector list) : 'a linear_system =
    throughPointsWithMult (ls, List.map (fn pt => (pt, 1)) pts)

  fun containingScheme (bdg : budget) (ls : 'a linear_system, x : 'a scheme)
        : ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.containingScheme")
      val amb = #ambient ls
      val () = requireSameAmbient ("LinearSystem.containingScheme", amb, Scheme.ambientOf x)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
      val k = vectorSpaceDim ls
    in
      if k = 0 then MathError.Decided ls
      else
        case Scheme.saturatedIdeal bdg x of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided sat =>
            (case PolyIdeal.groebnerBasis cBdg fctx sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided (_, gb) =>
                 let
                   val ring = PolyIdeal.ringOf sat
                   val nfs =
                     Vector.map (fn s =>
                       GroebnerCtx.toMPoly rCtx
                         (GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (ring, s), gb)))
                       (#basis ls)
                   (* Collect distinct monomials occurring in normal forms *)
                   val rawMonos =
                     Vector.foldl (fn (p, acc) =>
                       List.foldl (fn ((_, m), a2) => m :: a2) acc (MPoly.toTerms p)) [] nfs
                   val sortedRaw = mergeSortBy (fn (a, b) =>
                     case monoCompareLex (a, b) of
                       GREATER => LESS
                     | LESS => GREATER
                     | EQUAL => EQUAL) rawMonos
                   fun dedup ([], acc) = List.rev acc
                     | dedup (m :: ms, []) = dedup (ms, [m])
                     | dedup (m :: ms, prev :: rest) =
                         if monoCompareLex (m, prev) = EQUAL then dedup (ms, prev :: rest)
                         else dedup (ms, m :: prev :: rest)
                   val nfMonos = Vector.fromList (dedup (sortedRaw, []))
                   val nCols = Vector.length nfMonos
                 in
                   if nCols = 0 then MathError.Decided ls
                   else
                     let
                       val nfMat =
                         Vector.map (fn p => Option.valOf (polyToRowOpt (rCtx, nfMonos, p))) nfs
                       val kerMat = MatCtx.ker fctx nfMat
                     in
                       if Vector.length kerMat = 0 then
                         MathError.Decided (buildSystem (amb, #totalDeg ls, #multiDeg ls,
                                                         #monomials ls, Vector.fromList []))
                       else
                         let val newRaw = MatCtx.mul rCtx (kerMat, #coeffMat ls) in
                           MathError.Decided (buildSystem (amb, #totalDeg ls, #multiDeg ls,
                                                           #monomials ls, newRaw))
                         end
                     end
                 end)
    end

  fun fromScheme (bdg : budget) (amb : 'a ambient, deg : int, x : 'a scheme)
        : ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.fromScheme")
      val () = requireSameAmbient ("LinearSystem.fromScheme", amb, Scheme.ambientOf x)
      val full = completeWithBudget bdg (amb, deg)
    in
      containingScheme bdg (full, x)
    end

  fun requireCompatibleSystems (oper : string, ls1 : 'a linear_system, ls2 : 'a linear_system) : unit =
    let
      val () = requireSameAmbient (oper, #ambient ls1, #ambient ls2)
    in
      if equalIntVec (#multiDeg ls1, #multiDeg ls2) then ()
      else MathError.raiseError (MathError.Domain, oper,
             "linear systems must have the same degree/multi-degree")
    end

  fun intersection (ls1 : 'a linear_system, ls2 : 'a linear_system) : 'a linear_system =
    let
      val () = requireCompatibleSystems ("LinearSystem.intersection", ls1, ls2)
      val amb = #ambient ls1
      val fctx = Scheme.ambientField amb
    in
      if isEmpty ls1 orelse isEmpty ls2 then
        buildSystem (amb, #totalDeg ls1, #multiDeg ls1, #monomials ls1, Vector.fromList [])
      else
        let val interMat = MatCtx.intersect fctx (#coeffMat ls1, #coeffMat ls2) in
          buildSystem (amb, #totalDeg ls1, #multiDeg ls1, #monomials ls1, interMat)
        end
    end

  fun sum (ls1 : 'a linear_system, ls2 : 'a linear_system) : 'a linear_system =
    let
      val () = requireCompatibleSystems ("LinearSystem.sum", ls1, ls2)
      val amb = #ambient ls1
      val rows =
        Vector.fromList (Vector.foldr (op ::) (Vector.foldr (op ::) [] (#coeffMat ls2)) (#coeffMat ls1))
    in
      buildSystem (amb, #totalDeg ls1, #multiDeg ls1, #monomials ls1, rows)
    end

  fun subsystem (ls : 'a linear_system, forms : 'a MPoly.mpoly list) : 'a linear_system =
    let
      val amb = #ambient ls
      val nz = List.filter (fn f => not (MPoly.isZero f)) forms
    in
      if List.null nz then
        buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, Vector.fromList [])
      else
        let val ls2 = fromSections (amb, nz) in
          intersection (ls, ls2)
        end
    end

  fun complement (ls : 'a linear_system, sub : 'a linear_system) : 'a linear_system =
    let
      val () = requireCompatibleSystems ("LinearSystem.complement", ls, sub)
      val amb = #ambient ls
      val fctx = Scheme.ambientField amb
      val () =
        if Vector.all (fn row => rowInRrefSpan (fctx, #coeffMat ls, row)) (#coeffMat sub) then ()
        else MathError.raiseError (MathError.Domain, "LinearSystem.complement",
               "second argument is not a subsystem of the first")
    in
      if isEmpty sub then ls
      else if vectorSpaceDim sub = vectorSpaceDim ls then
        buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, Vector.fromList [])
      else
        (* Incrementally extend `sub` using rows of `ls` that are linearly independent of the current span *)
        let
          val subRows = Vector.foldr (op ::) [] (#coeffMat sub)
          val lsRows = Vector.foldr (op ::) [] (#coeffMat ls)
          fun pick ([], _, compAcc) = List.rev compAcc
            | pick (r :: rest, curRref, compAcc) =
                if rowInRrefSpan (fctx, curRref, r) then pick (rest, curRref, compAcc)
                else
                  let
                    val nextRref =
                      rrefNonzeroRows (fctx, Vector.fromList (r :: Vector.foldr (op ::) [] curRref))
                  in
                    pick (rest, nextRref, r :: compAcc)
                  end
          val compRows = pick (lsRows, #coeffMat sub, [])
        in
          buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, Vector.fromList compRows)
        end
    end

  fun reduction (bdg : budget) (ls : 'a linear_system, fixedHyp : 'a scheme)
        : ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.reduction")
      val amb = #ambient ls
      val () = requireSameAmbient ("LinearSystem.reduction", amb, Scheme.ambientOf fixedHyp)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
    in
      case Scheme.saturatedIdeal bdg fixedHyp of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided sat =>
          (case PolyIdeal.groebnerBasis cBdg fctx sat of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (_, gb) =>
               if List.length gb <> 1 then
                 MathError.raiseError (MathError.Domain, "LinearSystem.reduction",
                   "fixedHyp must be a hypersurface defined by a single polynomial")
               else
                 let
                   val h = GroebnerCtx.toMPoly rCtx (List.hd gb)
                 in
                   case containingScheme bdg (ls, fixedHyp) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided sub =>
                       let
                         val quots =
                           List.mapPartial (fn s => MPoly.exactDivField fctx (s, h))
                             (Vector.foldr (op ::) [] (#basis sub))
                       in
                         MathError.Decided (fromSections (amb, quots))
                       end
                 end)
    end

  fun traceOnScheme (bdg : budget) (ls : 'a linear_system, x : 'a scheme)
        : ('a linear_system, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.traceOnScheme")
      val amb = #ambient ls
      val () = requireSameAmbient ("LinearSystem.traceOnScheme", amb, Scheme.ambientOf x)
      val fctx = Scheme.ambientField amb
      val rCtx = #ring fctx
      val cBdg = toCommAlgBudget bdg
    in
      if isEmpty ls then MathError.Decided ls
      else
        case Scheme.saturatedIdeal bdg x of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided sat =>
            (case PolyIdeal.groebnerBasis cBdg fctx sat of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided (_, gb) =>
                 let
                   val ring = PolyIdeal.ringOf sat
                   val reducedForms =
                     List.filter (fn p => not (MPoly.isZero p))
                       (List.map (fn s =>
                         GroebnerCtx.toMPoly rCtx
                           (GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (ring, s), gb)))
                         (Vector.foldr (op ::) [] (#basis ls)))
                   val rows =
                     Vector.fromList (List.map (fn f =>
                       Option.valOf (polyToRowOpt (rCtx, #monomials ls, f))) reducedForms)
                 in
                   MathError.Decided (buildSystem (amb, #totalDeg ls, #multiDeg ls, #monomials ls, rows))
                 end)
    end

  fun freshTargetVars (srcVars : string vector, count : int) : string vector =
    let
      val nSrc = Vector.length srcVars
      fun inSrc name =
        let fun go i = i < nSrc andalso (Vector.sub (srcVars, i) = name orelse go (i + 1)) in
          go 0
        end
      fun gen (k, idx, acc) =
        if k <= 0 then Vector.fromList (List.rev acc)
        else
          let val cand = "y" ^ Int.toString idx in
            if inSrc cand then gen (k, idx + 1, acc)
            else gen (k - 1, idx + 1, cand :: acc)
          end
    in
      gen (count, 0, [])
    end

  fun definingMap (ls : 'a linear_system, x : 'a scheme) : 'a scheme_map =
    let
      val amb = #ambient ls
      val () = requireSameAmbient ("LinearSystem.definingMap", amb, Scheme.ambientOf x)
      val k = vectorSpaceDim ls
      val () =
        if k = 0 then
          MathError.raiseError (MathError.Domain, "LinearSystem.definingMap",
            "cannot construct defining map from an empty linear system")
        else ()
      val fctx = Scheme.ambientField amb
      val tgtVars = freshTargetVars (#vars (Scheme.ambientRingSpec amb), k)
      val tgtAmb = Scheme.projectiveSpace (fctx, tgtVars)
    in
      SchemeMap.create (x, Scheme.ambientAsScheme tgtAmb, #basis ls)
    end

  fun imageOfMap (bdg : budget) (ls : 'a linear_system, x : 'a scheme)
        : ('a scheme * 'a scheme_map, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget (bdg, "LinearSystem.imageOfMap")
      val phi = definingMap (ls, x)
    in
      case SchemeMap.image bdg phi of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided img =>
          MathError.Decided (img, SchemeMap.restriction (phi, x, img))
    end
end
