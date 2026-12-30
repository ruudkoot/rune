(* Exact rational polyhedral cones and fans in `Q^d` backed by Fukuda-Prodon
   double description, `RationalSimplex` redundancy elimination, Smith Normal
   Form smoothness/Gorenstein checks, and Normaliz-style Hilbert bases. *)

(* Cone: rational polyhedral cones and fans.

   Implements: CONE *)
structure Cone :> CONE =
struct
  structure P = PolytopeInternal
  structure R = Rational

  type t = P.cone_dd

  type face = {
    dimension : int,
    rayIndices : int list,
    facetIndices : int list
  }

  type face_lattice = {
    linealityDim : int,
    levels : face list vector
  }

  type fan = {
    ambientDim : int,
    maximalCones : t list
  }

  val z0 = P.z0
  val z1 = P.z1

  fun checkSameDim (oper : string, c1 : t, c2 : t) : unit =
    if #ambientDim c1 <> #ambientDim c2 then
      MathError.raiseError
        (MathError.DimensionMismatch, oper,
         "cone ambient dimensions differ: " ^ Int.toString (#ambientDim c1)
         ^ " vs " ^ Int.toString (#ambientDim c2))
    else ()

  fun fromGeneratorsWithBudget (budget : PolytopeBudget.t)
      ({ambientDim, rays, lineality} : {ambientDim : int, rays : R.t vector list, lineality : R.t vector list}) : t =
    let
      val () = P.checkQVecsDim ("Cone.fromGenerators", ambientDim, rays)
      val () = P.checkQVecsDim ("Cone.fromGenerators", ambientDim, lineality)
      val intRays = List.map P.qvecToPrimitiveInt rays
      val intLin = List.map P.qvecToPrimitiveInt lineality
    in
      P.ddFromV (budget, "Cone.fromGenerators", ambientDim, intRays, intLin)
    end

  fun fromGenerators args = fromGeneratorsWithBudget PolytopeBudget.default args

  fun fromRaysWithBudget (budget : PolytopeBudget.t) (d : int, rays : R.t vector list) : t =
    fromGeneratorsWithBudget budget {ambientDim = d, rays = rays, lineality = []}

  fun fromRays args = fromRaysWithBudget PolytopeBudget.default args

  fun fromIntRays (d : int, rays : IntInf.int vector list) : t =
    let
      val () = P.checkIVecsDim ("Cone.fromIntRays", d, rays)
    in
      P.ddFromV (PolytopeBudget.default, "Cone.fromIntRays", d, List.map P.ivecPrimitive rays, [])
    end

  fun fromHalfspacesWithBudget (budget : PolytopeBudget.t)
      ({ambientDim, inequalities, equations} : {ambientDim : int, inequalities : R.t vector list, equations : R.t vector list}) : t =
    let
      val () = P.checkQVecsDim ("Cone.fromHalfspaces", ambientDim, inequalities)
      val () = P.checkQVecsDim ("Cone.fromHalfspaces", ambientDim, equations)
      val intIneqs = List.map P.qvecToPrimitiveInt inequalities
      val intEqs = List.map P.qvecToPrimitiveInt equations
    in
      P.ddFromH (budget, "Cone.fromHalfspaces", ambientDim, intIneqs, intEqs)
    end

  fun fromHalfspaces args = fromHalfspacesWithBudget PolytopeBudget.default args

  fun fromInequalitiesWithBudget (budget : PolytopeBudget.t) (d : int, normals : R.t vector list) : t =
    fromHalfspacesWithBudget budget {ambientDim = d, inequalities = normals, equations = []}

  fun fromInequalities args = fromInequalitiesWithBudget PolytopeBudget.default args

  fun zero (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Cone.zero", "dimension must be non-negative")
    else
      let
        val eqs =
          ListSort.sort P.ivecCompare
            (List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0)))
      in
        {ambientDim = d, rays = [], lineality = [], inequalities = [], equations = eqs}
      end

  fun positiveOrthant (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Cone.positiveOrthant", "dimension must be non-negative")
    else
      let
        val basis =
          ListSort.sort P.ivecCompare
            (List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0)))
      in
        {ambientDim = d, rays = basis, lineality = [], inequalities = basis, equations = []}
      end

  fun ambientDim (c : t) : int = #ambientDim c
  fun equations (c : t) : IntInf.int vector list = #equations c
  fun lineality (c : t) : IntInf.int vector list = #lineality c
  fun linealityDim (c : t) : int = List.length (#lineality c)
  fun dimension (c : t) : int = #ambientDim c - List.length (#equations c)
  fun isFullDimensional (c : t) : bool = List.null (#equations c)
  fun isPointed (c : t) : bool = List.null (#lineality c)
  fun minimalRays (c : t) : IntInf.int vector list = #rays c
  fun minimalInequalities (c : t) : IntInf.int vector list = #inequalities c

  fun dual (c : t) : t = {
    ambientDim = #ambientDim c,
    rays = #inequalities c,
    lineality = #equations c,
    inequalities = #rays c,
    equations = #lineality c
  }

  fun intersectionWithBudget (budget : PolytopeBudget.t) (c1 : t, c2 : t) : t =
    let
      val () = checkSameDim ("Cone.intersection", c1, c2)
    in
      P.ddFromH
        (budget, "Cone.intersection", #ambientDim c1,
         #inequalities c1 @ #inequalities c2,
         #equations c1 @ #equations c2)
    end

  fun intersection pair = intersectionWithBudget PolytopeBudget.default pair

  fun sumWithBudget (budget : PolytopeBudget.t) (c1 : t, c2 : t) : t =
    let
      val () = checkSameDim ("Cone.sum", c1, c2)
    in
      P.ddFromV
        (budget, "Cone.sum", #ambientDim c1,
         #rays c1 @ #rays c2,
         #lineality c1 @ #lineality c2)
    end

  fun sum pair = sumWithBudget PolytopeBudget.default pair

  fun contains (c : t, v : R.t vector) : bool =
    let
      val () = P.checkDim ("Cone.contains", #ambientDim c, Vector.length v)
      fun dotQ (iv : IntInf.int vector) : R.t = P.qvecDot (P.qvecFromInt iv, v)
    in
      List.all (fn e => R.isZero (dotQ e)) (#equations c)
      andalso List.all (fn a => R.sign (dotQ a) >= 0) (#inequalities c)
    end

  fun interiorContains (c : t, v : R.t vector) : bool =
    let
      val () = P.checkDim ("Cone.interiorContains", #ambientDim c, Vector.length v)
      fun dotQ (iv : IntInf.int vector) : R.t = P.qvecDot (P.qvecFromInt iv, v)
    in
      List.all (fn e => R.isZero (dotQ e)) (#equations c)
      andalso List.all (fn a => R.sign (dotQ a) > 0) (#inequalities c)
    end

  fun isSubcone (c1 : t, c2 : t) : bool =
    let
      val () = checkSameDim ("Cone.isSubcone", c1, c2)
    in
      List.all (fn r => contains (c2, P.qvecFromInt r)) (#rays c1)
      andalso List.all (fn l =>
        contains (c2, P.qvecFromInt l) andalso contains (c2, P.qvecFromInt (P.ivecNeg l)))
        (#lineality c1)
    end

  fun isFace (f : t, c : t) : bool =
    let
      val () = checkSameDim ("Cone.isFace", f, c)
    in
      if not (isSubcone (f, c)) then false
      else if f = c then true
      else
        (* f is a face of c iff f equals the intersection of all facets of c containing f.
           Equivalently, take u = sum of all minimalInequalities of c that vanish on f;
           then u in c^* and f is a face iff c cap {u . x = 0} = f! *)
        let
          fun vanishesOnF (a : IntInf.int vector) : bool =
            List.all (fn r => IntInf.compare (P.ivecDot (a, r), z0) = EQUAL) (#rays f)
            andalso List.all (fn l => IntInf.compare (P.ivecDot (a, l), z0) = EQUAL) (#lineality f)
          val activeIneqs = List.filter vanishesOnF (#inequalities c)
          val u = List.foldl P.ivecAdd (P.ivecZero (#ambientDim c)) activeIneqs
          val cut =
            P.ddFromH
              (PolytopeBudget.default, "Cone.isFace", #ambientDim c,
               #inequalities c, u :: #equations c)
        in
          cut = f
        end
    end

  (* ---- Face lattice ---- *)

  fun internalFaceLattice (budget : PolytopeBudget.t, oper : string, c : t) : P.face_lattice =
    let
      val inc = P.incidenceBitsets (#rays c, #inequalities c)
    in
      P.computeFaceLattice (budget, oper, List.length (#rays c), inc)
    end

  fun faceLatticeWithBudget (budget : PolytopeBudget.t) (c : t) : face_lattice =
    let
      val fl = internalFaceLattice (budget, "Cone.faceLattice", c)
      val lDim = linealityDim c
      val nRays = #numAtoms fl
      val nFacets = #numFacets fl
      val levels =
        Vector.mapi (fn (lvlIdx, vec) =>
          List.tabulate (Vector.length vec, fn i =>
            let val lf = Vector.sub (vec, i)
            in
              {
                dimension = lDim + lvlIdx,
                rayIndices = P.bsToList (#atoms lf, nRays),
                facetIndices = P.bsToList (#facets lf, nFacets)
              }
            end))
          (#levels fl)
    in
      {linealityDim = lDim, levels = levels}
    end

  fun faceLattice c = faceLatticeWithBudget PolytopeBudget.default c

  fun faces (c : t, k : int) : face list =
    let
      val fl = faceLattice c
      val idx = k - #linealityDim fl
    in
      if idx < 0 orelse idx >= Vector.length (#levels fl) then []
      else Vector.sub (#levels fl, idx)
    end

  fun fVector (c : t) : int list =
    let
      val fl = faceLattice c
      val nLvls = Vector.length (#levels fl)
    in
      if nLvls <= 2 then []
      else List.tabulate (nLvls - 2, fn i => List.length (Vector.sub (#levels fl, i + 1)))
    end

  (* ---- Simplicial, Smooth, Gorenstein, Index ---- *)

  fun isSimplicial (c : t) : bool =
    isPointed c andalso List.length (#rays c) = dimension c

  fun isSmooth (c : t) : bool =
    if not (isSimplicial c) then false
    else
      case #rays c of
        [] => true
      | rs =>
          let
            val mat = IntMat.fromRows (Vector.fromList rs)
            val divs = IntMat.elementaryDivisors mat
          in
            List.length divs = List.length rs
            andalso List.all (fn d => IntInf.compare (d, z1) = EQUAL) divs
          end

  fun index (c : t) : IntInf.int option =
    if not (isPointed c) then
      MathError.raiseError (MathError.Domain, "Cone.index", "cone must be pointed")
    else
      case #rays c of
        [] => SOME z1
      | rs =>
          let
            val n = List.length rs
            val mat = IntMat.fromRows (Vector.fromList rs)
            val {u = uMat, d = diag, ...} = IntMat.snfWithTransforms mat
            val rank = Vector.foldl (fn (x, acc) => if IntInf.compare (x, z0) = EQUAL then acc else acc + 1) 0 diag
            (* w = uMat * (1, 1, ..., 1)^T *)
            val wVec = Vector.tabulate (n, fn i =>
              let
                fun sumRow (j, acc) =
                  if j = n then acc
                  else sumRow (j + 1, IntInf.+ (acc, IntMat.sub (uMat, i, j)))
              in
                sumRow (0, z0)
              end)
            fun checkTail i =
              if i = n then true
              else if IntInf.compare (Vector.sub (wVec, i), z0) <> EQUAL then false
              else checkTail (i + 1)
          in
            if not (checkTail rank) then NONE
            else
              let
                fun calcLcm (i, cur) =
                  if i = rank then SOME cur
                  else
                    let
                      val di = Vector.sub (diag, i)
                      val wi = Vector.sub (wVec, i)
                      val g = R.gcd (di, wi)
                      val q = IntInf.quot (di, g)
                    in
                      calcLcm (i + 1, R.lcm (cur, q))
                    end
              in
                calcLcm (0, z1)
              end
          end

  fun isGorenstein (c : t) : bool =
    if not (isPointed c) then false
    else
      case index c of
        SOME r => IntInf.compare (r, z1) = EQUAL
      | NONE => false

  (* ---- Triangulation of pointed cones ---- *)

  fun triangulationWithBudget (budget : PolytopeBudget.t) (c : t) : t list =
    if not (isPointed c) then
      MathError.raiseError (MathError.Domain, "Cone.triangulation", "cone must be pointed")
    else if isSimplicial c then [c]
    else
      let
        val fl = internalFaceLattice (budget, "Cone.triangulation", c)
        val simps = P.pullingTriangulate fl
        val rVec = Vector.fromList (#rays c)
        val d = #ambientDim c
      in
        List.map (fn idxs =>
          P.ddFromV (budget, "Cone.triangulation", d, List.map (fn i => Vector.sub (rVec, i)) idxs, []))
          simps
      end

  fun triangulation c = triangulationWithBudget PolytopeBudget.default c

  (* ---- Normaliz-style Hilbert Basis (2D Hirzebruch-Jung + kD Triangulation/SNF/Autoreduction) ---- *)

  (* Extended Euclidean algorithm returning (g, x, y) with a*x + b*y = g >= 0. *)
  fun extGcd (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if IntInf.compare (r1, z0) = EQUAL then
          if IntInf.sign r0 < 0 then (IntInf.~ r0, IntInf.~ s0, IntInf.~ t0)
          else (r0, s0, t0)
        else
          let
            val (q, rem) = IntInf.quotRem (r0, r1)
          in
            go (r1, rem, s1, IntInf.- (s0, IntInf.* (q, s1)), t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
    in
      go (a, b, z1, z0, z0, z1)
    end

  fun ceilDivPos (a : IntInf.int, b : IntInf.int) : IntInf.int =
    IntInf.quot (IntInf.+ (a, IntInf.- (b, z1)), b)

  (* Exact 2D Hilbert basis via Hirzebruch-Jung negative continued fractions in O(|HB|). *)
  fun hilbertBasis2D (budget : PolytopeBudget.t, oper : string,
                      r1In : IntInf.int vector, r2In : IntInf.int vector) : IntInf.int vector list =
    let
      val x1 = Vector.sub (r1In, 0)
      val y1 = Vector.sub (r1In, 1)
      val x2 = Vector.sub (r2In, 0)
      val y2 = Vector.sub (r2In, 1)
      val det0 = IntInf.- (IntInf.* (x1, y2), IntInf.* (y1, x2))
      val (r1, r2, det) =
        if IntInf.sign det0 > 0 then (r1In, r2In, det0)
        else (r2In, r1In, IntInf.~ det0)
    in
      if IntInf.compare (det, z1) = EQUAL then
        P.ivecDedup [r1, r2]
      else
        let
          (* Find u with det(r1, u) = 1: r1_x * u_y - r1_y * u_x = 1 *)
          val a = Vector.sub (r1, 0)
          val b = Vector.sub (r1, 1)
          val (_, s, t) = extGcd (a, b)
          (* a*s + b*t = 1 => u = (-t, s) has a*s - b*(-t) = 1 *)
          val u0 = Vector.fromList [IntInf.~ t, s]
          (* Express r2 = p * r1 + q * u0: since det(r1, u0) = 1,
             q = det(r1, r2) = det > 0, and p = det(r2, u0) *)
          val q = det
          val p = IntInf.- (IntInf.* (Vector.sub (r2, 0), Vector.sub (u0, 1)),
                            IntInf.* (Vector.sub (r2, 1), Vector.sub (u0, 0)))
          (* Shift u = u0 + k * r1 where k = floor(p / q), so p' = p - k*q in (0, q) *)
          val k = IntInf.div (p, q)
          val p' = IntInf.- (p, IntInf.* (k, q))
          val u = P.ivecAdd (u0, P.ivecScale (k, r1))
          (* In unimodular basis (r1, u): r1 = (1, 0), r2 = (p', q) with 0 < p' < q.
             Start v0 = (1, 0), v1 = (1, 1), d0 = q, d1 = q - p'. *)
          fun mapBack (c1, c2) = P.ivecCombine (c1, r1, c2, u)
          fun step (vPrev as (px, py), vCur as (cx, cy), dPrev, dCur, cnt, acc) =
            let
              val () = PolytopeBudget.checkHilbertBasis (budget, oper, cnt)
            in
              if IntInf.compare (dCur, z0) = EQUAL then List.rev acc
              else
                let
                  val ak = ceilDivPos (dPrev, dCur)
                  val vNext = (IntInf.- (IntInf.* (ak, cx), px), IntInf.- (IntInf.* (ak, cy), py))
                  val dNext = IntInf.- (IntInf.* (ak, dCur), dPrev)
                in
                  step (vCur, vNext, dCur, dNext, cnt + 1, mapBack vNext :: acc)
                end
            end
          val v0 = (z1, z0)
          val v1 = (z1, z1)
          val res = step (v0, v1, q, IntInf.- (q, p'), 2, [mapBack v1, mapBack v0])
        in
          P.ivecDedup res
        end
    end

  (* Enumerate all nonzero points in the semi-open fundamental parallelepiped
     of a k-dimensional simplicial cone with primitive rays `rows` in Z^k
     via Smith Normal Form (exact, zero wasted grid points). *)
  fun parallelepipedPoints (budget : PolytopeBudget.t, oper : string,
                            rows : IntInf.int vector list,
                            runningCap : int, curCount : int) : IntInf.int vector list * int =
    let
      val k = List.length rows
      val vMat = IntMat.fromRows (Vector.fromList rows)
      val {u = uMat, d = diag, ...} = IntMat.snfWithTransforms vMat
      val det = Vector.foldl IntInf.* z1 diag
      val capZ = IntInf.fromInt runningCap
    in
      if IntInf.compare (det, z1) = EQUAL then ([], curCount)
      else if IntInf.> (IntInf.+ (IntInf.fromInt curCount, IntInf.- (det, z1)), capZ) then
        MathError.raiseError
          (MathError.Budget, oper,
           "simplicial parallelepiped size " ^ IntInf.toString det
           ^ " exceeds Hilbert-basis generator budget " ^ Int.toString runningCap)
      else
        let
          val expM = Vector.sub (diag, k - 1)
          val rVec = Vector.fromList rows
          (* gMat[j][i] = ((expM / d_j) * U_{j, i}) mod expM *)
          val gMat =
            Vector.tabulate (k, fn j =>
              let val qj = IntInf.quot (expM, Vector.sub (diag, j))
              in
                Vector.tabulate (k, fn i =>
                  IntInf.mod (IntInf.* (qj, IntMat.sub (uMat, j, i)), expM))
              end)
          fun buildPoint (y : IntInf.int list) : IntInf.int vector =
            let
              val yVec = Vector.fromList y
              val coeffs =
                Vector.tabulate (k, fn i =>
                  let
                    fun sumJ (j, acc) =
                      if j = k then IntInf.mod (acc, expM)
                      else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (yVec, j), Vector.sub (Vector.sub (gMat, j), i))))
                  in
                    sumJ (0, z0)
                  end)
            in
              Vector.tabulate (k, fn col =>
                let
                  fun sumI (i, acc) =
                    if i = k then IntInf.quot (acc, expM)
                    else sumI (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (coeffs, i), Vector.sub (Vector.sub (rVec, i), col))))
                in
                  sumI (0, z0)
                end)
            end

          fun enum (dimIdx : int, yRev : IntInf.int list, allZero : bool, acc, cnt) =
            if dimIdx = k then
              if allZero then (acc, cnt)
              else (buildPoint (List.rev yRev) :: acc, cnt + 1)
            else
              let
                val dj = Vector.sub (diag, dimIdx)
                fun loop (v, acc', cnt') =
                  if IntInf.compare (v, dj) = EQUAL then (acc', cnt')
                  else
                    let
                      val isZ = allZero andalso IntInf.compare (v, z0) = EQUAL
                      val (acc'', cnt'') = enum (dimIdx + 1, v :: yRev, isZ, acc', cnt')
                    in
                      loop (IntInf.+ (v, z1), acc'', cnt'')
                    end
              in
                loop (z0, acc, cnt)
              end
        in
          enum (0, [], true, [], curCount)
        end
    end

  fun hilbertBasisFullDim (budget : PolytopeBudget.t, oper : string, c : t) : IntInf.int vector list =
    let
      val k = #ambientDim c
    in
      if k = 0 then []
      else if k = 1 then #rays c
      else if k = 2 then
        case #rays c of
          [r1, r2] => hilbertBasis2D (budget, oper, r1, r2)
        | rs => rs
      else
        let
          val fl = internalFaceLattice (budget, oper, c)
          val simps = P.pullingTriangulate fl
          val rVec = Vector.fromList (#rays c)
          val genCap = Int.max (64, #maxHilbertBasis budget * 16)

          val (paraPts, _) =
            List.foldl
              (fn (idxs, (acc, cnt)) =>
                let
                  val sRays = List.map (fn i => Vector.sub (rVec, i)) idxs
                  val (pts, cnt') = parallelepipedPoints (budget, oper, sRays, genCap, cnt)
                in
                  (pts @ acc, cnt')
                end)
              ([], List.length (#rays c))
              simps

          val allCands = P.ivecDedup (#rays c @ paraPts)
          val ineqs = Vector.fromList (#inequalities c)
          val nIneqs = Vector.length ineqs
          (* Grading functional g = sum of minimal inward facet normals > 0 on C \ {0} *)
          val grading = List.foldl P.ivecAdd (P.ivecZero k) (#inequalities c)

          fun evalSupport (v : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (nIneqs, fn i => P.ivecDot (Vector.sub (ineqs, i), v))

          val annotated =
            ListSort.sort
              (fn ((d1, v1, _), (d2, v2, _)) =>
                case IntInf.compare (d1, d2) of
                  EQUAL => P.ivecCompare (v1, v2)
                | ord => ord)
              (List.map (fn v => (P.ivecDot (grading, v), v, evalSupport v)) allCands)

          fun dominates (sSmall : IntInf.int vector, sBig : IntInf.int vector) : bool =
            let
              fun go i =
                if i = nIneqs then true
                else if IntInf.<= (Vector.sub (sSmall, i), Vector.sub (sBig, i)) then go (i + 1)
                else false
            in
              go 0
            end

          (* Normaliz autoreduction: keep x iff no strictly lower-degree accepted h has x - h in C. *)
          fun reduce ([], accepted, _) = List.map #2 accepted
            | reduce ((degX, x, suppX) :: rest, accepted, accCnt) =
                let
                  val reducible =
                    List.exists (fn (degH, _, suppH) =>
                      IntInf.< (degH, degX) andalso dominates (suppH, suppX)) accepted
                in
                  if reducible then reduce (rest, accepted, accCnt)
                  else
                    let
                      val accCnt' = accCnt + 1
                      val () = PolytopeBudget.checkHilbertBasis (budget, oper, accCnt')
                    in
                      reduce (rest, (degX, x, suppX) :: accepted, accCnt')
                    end
                end
        in
          P.ivecDedup (reduce (annotated, [], 0))
        end
    end

  fun hilbertBasisWithBudget (budget : PolytopeBudget.t) (c : t) : IntInf.int vector list =
    let
      val () = PolytopeBudget.validate (budget, "Cone.hilbertBasis")
    in
      if not (isPointed c) then
        MathError.raiseError (MathError.Domain, "Cone.hilbertBasis", "Hilbert basis requires a pointed cone")
      else if dimension c = 0 then []
      else if dimension c = 1 then #rays c
      else if isFullDimensional c then
        hilbertBasisFullDim (budget, "Cone.hilbertBasis", c)
      else
        (* Project onto saturated sublattice Z-basis of span(c) cap Z^d via SNF *)
        let
          val d = #ambientDim c
          val basis = P.intKernelBasis (d, #equations c)
          val k = List.length basis
          val qBasis = List.map P.qvecFromInt basis
          fun toSubCoords (v : IntInf.int vector) : IntInf.int vector =
            case P.expressInBasisQ (d, qBasis, P.qvecFromInt v) of
              SOME qv =>
                (case P.qvecToIntOpt qv of
                   SOME iv => iv
                 | NONE => MathError.raiseError (MathError.Domain, "Cone.hilbertBasis", "internal saturation error"))
            | NONE => MathError.raiseError (MathError.Domain, "Cone.hilbertBasis", "internal sublattice projection error")
          fun fromSubCoords (tVec : IntInf.int vector) : IntInf.int vector =
            ListPair.foldl
              (fn (ci, bi, acc) => P.ivecAdd (acc, P.ivecScale (ci, bi)))
              (P.ivecZero d)
              (List.tabulate (k, fn i => Vector.sub (tVec, i)), basis)
          val subRays = List.map toSubCoords (#rays c)
          val subIneqs =
            List.map (fn a =>
              P.ivecPrimitive (Vector.tabulate (k, fn j => P.ivecDot (a, List.nth (basis, j)))))
              (#inequalities c)
          val subCone : t = {
            ambientDim = k,
            rays = P.ivecDedup subRays,
            lineality = [],
            inequalities = P.ivecDedup subIneqs,
            equations = []
          }
          val subHb = hilbertBasisFullDim (budget, "Cone.hilbertBasis", subCone)
        in
          P.ivecDedup (List.map fromSubCoords subHb)
        end
    end

  fun hilbertBasis c = hilbertBasisWithBudget PolytopeBudget.default c

  fun zGenerators (c : t) : IntInf.int vector list =
    if isPointed c then hilbertBasis c
    else
      (* Non-pointed cone C = C_pointed + L: Z-generators are lattice basis of L (both signs)
         together with Hilbert basis of the quotient cone lifted to Z^d. *)
      let
        val d = #ambientDim c
        val linEqs = P.nullspacePrimitive (d, #lineality c)
        val linBasis = P.intKernelBasis (d, linEqs)
        (* Quotient lattice Z^d / (L cap Z^d): use SNF of linBasis to obtain complement *)
        val lMat = IntMat.fromRows (Vector.fromList linBasis)
        val {v = vMat, d = diag, ...} = IntMat.snfWithTransforms lMat
        val lRank = Vector.foldl (fn (x, acc) => if IntInf.compare (x, z0) = EQUAL then acc else acc + 1) 0 diag
        val vCols = IntMat.toCols vMat
        val compCols = List.tabulate (d - lRank, fn i => Vector.sub (vCols, lRank + i))
        (* Project inequalities onto complement coordinates: a . (comp * t) >= 0 *)
        val k = List.length compCols
        fun projVec (a : IntInf.int vector) : IntInf.int vector =
          Vector.tabulate (k, fn j => P.ivecDot (a, List.nth (compCols, j)))
        val qIneqs = List.map projVec (#inequalities c)
        val qEqs = List.map projVec (#equations c)
        val qCone = P.ddFromH (PolytopeBudget.default, "Cone.zGenerators", k, qIneqs, qEqs)
        val qHb = hilbertBasis qCone
        fun liftBack (tVec : IntInf.int vector) : IntInf.int vector =
          ListPair.foldl
            (fn (ci, bi, acc) => P.ivecAdd (acc, P.ivecScale (ci, bi)))
            (P.ivecZero d)
            (List.tabulate (k, fn i => Vector.sub (tVec, i)), compCols)
        val lifted = List.map liftBack qHb
        val negLin = List.map P.ivecNeg linBasis
      in
        P.ivecDedup (lifted @ linBasis @ negLin)
      end

  (* ---- Polyhedral fans ---- *)

  fun coneCompare (c1 : t, c2 : t) : order =
    let
      fun listCmp ([], []) = EQUAL
        | listCmp ([], _ :: _) = LESS
        | listCmp (_ :: _, []) = GREATER
        | listCmp (x :: xs, y :: ys) =
            case P.ivecCompare (x, y) of
              EQUAL => listCmp (xs, ys)
            | ord => ord
    in
      case Int.compare (#ambientDim c1, #ambientDim c2) of
        EQUAL =>
          (case listCmp (#rays c1, #rays c2) of
             EQUAL => listCmp (#lineality c1, #lineality c2)
           | ord => ord)
      | ord => ord
    end

  fun dedupCones (cs : t list) : t list =
    let
      val sorted = ListSort.sort coneCompare cs
      fun go ([], acc) = List.rev acc
        | go (x :: xs, []) = go (xs, [x])
        | go (x :: xs, y :: ys) =
            if x = y then go (xs, y :: ys)
            else go (xs, x :: y :: ys)
    in
      go (sorted, [])
    end

  fun fanWithBudget (budget : PolytopeBudget.t) (d : int, cones : t list) : fan =
    let
      val () = PolytopeBudget.validate (budget, "Cone.fan")
      val () = if d < 0 then MathError.raiseError (MathError.Domain, "Cone.fan", "ambient dimension must be non-negative") else ()
      val () =
        List.app (fn c =>
          (if #ambientDim c <> d then
             MathError.raiseError (MathError.DimensionMismatch, "Cone.fan", "cone ambient dimension does not match fan")
           else ();
           if not (isPointed c) then
             MathError.raiseError (MathError.Domain, "Cone.fan", "every cone in a fan must be pointed")
           else ()))
          cones
      val uniq = dedupCones cones
      (* Keep only inclusion-maximal cones *)
      val maximal =
        List.filter (fn c =>
          not (List.exists (fn c2 => c <> c2 andalso isSubcone (c, c2)) uniq)) uniq
      val maxVec = Vector.fromList maximal
      val nM = Vector.length maxVec
      (* Validate pairwise face-intersection axiom *)
      fun checkPairs i =
        if i >= nM then ()
        else
          let
            val ci = Vector.sub (maxVec, i)
            fun inner j =
              if j >= nM then ()
              else
                let
                  val cj = Vector.sub (maxVec, j)
                  val inter = intersectionWithBudget budget (ci, cj)
                in
                  if isFace (inter, ci) andalso isFace (inter, cj) then inner (j + 1)
                  else MathError.raiseError
                    (MathError.Domain, "Cone.fan", "cones do not intersect along a common face")
                end
          in
            inner (i + 1);
            checkPairs (i + 1)
          end
      val () = checkPairs 0
    in
      {ambientDim = d, maximalCones = maximal}
    end

  fun fan args = fanWithBudget PolytopeBudget.default args

  fun fanAmbientDim (f : fan) : int = #ambientDim f
  fun fanMaximalCones (f : fan) : t list = #maximalCones f

  fun fanRays (f : fan) : IntInf.int vector list =
    P.ivecDedup (List.concat (List.map #rays (#maximalCones f)))

  fun fanConesOfDim (f : fan, k : int) : t list =
    if k < 0 orelse k > #ambientDim f then []
    else if k = 0 then
      if List.null (#maximalCones f) then [] else [zero (#ambientDim f)]
    else
      let
        val d = #ambientDim f
        fun coneFaces (c : t) : t list =
          let
            val fs = faces (c, k)
            val rVec = Vector.fromList (#rays c)
          in
            List.map (fn fc =>
              P.ddFromV (PolytopeBudget.default, "Cone.fanConesOfDim", d,
                List.map (fn i => Vector.sub (rVec, i)) (#rayIndices fc), []))
              fs
          end
      in
        dedupCones (List.concat (List.map coneFaces (#maximalCones f)))
      end

  fun isSimplicialFan (f : fan) : bool =
    List.all isSimplicial (#maximalCones f)

  fun isSmoothFan (f : fan) : bool =
    List.all isSmooth (#maximalCones f)

  fun isCompleteFan (f : fan) : bool =
    let
      val d = #ambientDim f
      val maxCones = #maximalCones f
    in
      if List.null maxCones then false
      else if d = 0 then true
      else if not (List.all (fn c => dimension c = d) maxCones) then false
      else
        (* A valid full-dim fan in Q^d is complete iff every (d-1)-facet occurs in exactly 2 maximal cones *)
        let
          fun wallsOf (c : t) : t list =
            let
              val fs = faces (c, d - 1)
              val rVec = Vector.fromList (#rays c)
            in
              List.map (fn fc =>
                P.ddFromV (PolytopeBudget.default, "Cone.isCompleteFan", d,
                  List.map (fn i => Vector.sub (rVec, i)) (#rayIndices fc), []))
                fs
            end
          val allWalls = ListSort.sort coneCompare (List.concat (List.map wallsOf maxCones))
          fun checkPairs [] = true
            | checkPairs [_] = false
            | checkPairs (w1 :: w2 :: rest) =
                if w1 = w2 then
                  (case rest of
                     w3 :: _ => if w2 = w3 then false else checkPairs rest
                   | [] => true)
                else false
        in
          checkPairs allWalls
        end
    end

  fun starSubdivisionWithBudget (budget : PolytopeBudget.t) (f : fan, rawRay : IntInf.int vector) : fan =
    let
      val d = #ambientDim f
      val () = P.checkDim ("Cone.starSubdivision", d, Vector.length rawRay)
      val ray = P.ivecPrimitive rawRay
      val () =
        if P.ivecIsZero ray then
          MathError.raiseError (MathError.Domain, "Cone.starSubdivision", "subdivision ray must be nonzero")
        else ()
      val qRay = P.qvecFromInt ray
      val inSupport = List.exists (fn c => contains (c, qRay)) (#maximalCones f)
      val () =
        if not inSupport then
          MathError.raiseError (MathError.Domain, "Cone.starSubdivision", "ray does not lie in support of fan")
        else ()
      fun subdivCone (c : t) : t list =
        if not (contains (c, qRay)) then [c]
        else
          let
            val k = dimension c
            val fs = faces (c, k - 1)
            val rVec = Vector.fromList (#rays c)
            fun facetCone fc =
              P.ddFromV (budget, "Cone.starSubdivision", d,
                List.map (fn i => Vector.sub (rVec, i)) (#rayIndices fc), [])
            val oppFacets =
              List.filter (fn fc => not (contains (facetCone fc, qRay))) fs
          in
            List.map (fn fc =>
              P.ddFromV (budget, "Cone.starSubdivision", d,
                ray :: List.map (fn i => Vector.sub (rVec, i)) (#rayIndices fc), []))
              oppFacets
          end
      val newCones = List.concat (List.map subdivCone (#maximalCones f))
    in
      fanWithBudget budget (d, newCones)
    end

  fun starSubdivision args = starSubdivisionWithBudget PolytopeBudget.default args
end
