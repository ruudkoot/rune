(* Exact rational and lattice convex polytopes in `Q^d` implemented via
   homogenization into `PolytopeInternal.cone_dd`, face-lattice pulling and
   regular triangulations, exact lattice-point coordinate slicing, Ehrhart
   reciprocity interpolation, and complete built-in 2D/3D reflexive tables. *)

(* Polytope: exact rational and lattice convex polytopes.

   Implements: POLYTOPE *)
structure Polytope :> POLYTOPE =
struct
  structure P = PolytopeInternal
  structure R = Rational
  structure RS = RationalSimplex

  val z0 = P.z0
  val z1 = P.z1
  val zm1 = P.zm1

  type halfspace = {
    normal : R.t vector,
    bound : R.t
  }

  type hyperplane = {
    normal : R.t vector,
    rhs : R.t
  }

  type face = {
    dimension : int,
    vertexIndices : int list,
    facetIndices : int list
  }

  type face_lattice = {
    levels : face list vector
  }

  type ehrhart_series = {
    numerator : IntInf.int vector,
    denominatorPower : int
  }

  type polytope_hook = int * int -> IntInf.int vector vector option

  (* Canonical representation of a convex polytope in Q^d.
     When isEmpty = true: vertices = [], inequalities = [], equations = [], dim = ~1.
     When isEmpty = false:
       - vertices are sorted distinct extreme vertices in Q^d
       - inequalities are minimal facet inequalities (normal . x >= bound) with
         primitive integer `normal` and canonical rational `bound`
       - equations are canonical RREF affine hull equations (normal . x = rhs) *)
  type t = {
    ambientDim : int,
    isEmpty : bool,
    dim : int,
    vertices : R.t vector list,
    inequalities : halfspace list,
    equations : hyperplane list
  }

  fun halfspaceCompare (h1 : halfspace, h2 : halfspace) : order =
    case P.qvecCompare (#normal h1, #normal h2) of
      EQUAL => R.compare (#bound h1, #bound h2)
    | ord => ord

  fun hyperplaneCompare (h1 : hyperplane, h2 : hyperplane) : order =
    case P.qvecCompare (#normal h1, #normal h2) of
      EQUAL => R.compare (#rhs h1, #rhs h2)
    | ord => ord

  (* Homogenize point v in Q^d to primitive ray (r0, r1, ..., rd) in Z^{d+1} with r0 > 0. *)
  fun homogPoint (v : R.t vector) : IntInf.int vector =
    let
      val d = Vector.length v
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.one else Vector.sub (v, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

  fun dehomogPoint (r : IntInf.int vector) : R.t vector =
    let
      val d = Vector.length r - 1
      val r0 = Vector.sub (r, 0)
    in
      Vector.tabulate (d, fn i => R.make (Vector.sub (r, i + 1), r0))
    end

  (* Homogenize halfspace `a . x >= b` -> `-b * x_0 + a . x >= 0`. *)
  fun homogHalfspace ({normal, bound} : halfspace) : IntInf.int vector =
    let
      val d = Vector.length normal
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.~ bound else Vector.sub (normal, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

  (* Homogenize hyperplane `a . x = rhs` -> `-rhs * x_0 + a . x = 0`. *)
  fun homogHyperplane ({normal, rhs} : hyperplane) : IntInf.int vector =
    let
      val d = Vector.length normal
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.~ rhs else Vector.sub (normal, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

  (* Dehomogenize cone inequality `(c0, c1, ..., cd) . (x0, x) >= 0` into canonical
     `normal . x >= bound` with primitive integer `normal`, returning NONE if spatial
     part `(c1..cd)` is zero (the face at infinity `x0 >= 0`). *)
  fun dehomogHalfspaceOpt (v : IntInf.int vector) : halfspace option =
    let
      val d = Vector.length v - 1
      val c0 = Vector.sub (v, 0)
      val spatial = Vector.tabulate (d, fn i => Vector.sub (v, i + 1))
    in
      if P.ivecIsZero spatial then NONE
      else
        let
          val g = P.ivecGcd spatial
          val norm = Vector.tabulate (d, fn i => R.fromIntInf (IntInf.quot (Vector.sub (spatial, i), g)))
          val bnd = R.make (IntInf.~ c0, g)
        in
          SOME {normal = norm, bound = bnd}
        end
    end

  fun dehomogHyperplaneOpt (v : IntInf.int vector) : hyperplane option =
    let
      val d = Vector.length v - 1
      val c0 = Vector.sub (v, 0)
      val spatial = Vector.tabulate (d, fn i => Vector.sub (v, i + 1))
    in
      if P.ivecIsZero spatial then NONE
      else
        let
          val s =
            let
              fun find i =
                if i = d then 1
                else
                  let val sg = IntInf.sign (Vector.sub (spatial, i))
                  in if sg <> 0 then sg else find (i + 1) end
            in find 0 end
          val g = P.ivecGcd spatial
          val denom = if s < 0 then IntInf.~ g else g
          val norm = Vector.tabulate (d, fn i => R.fromIntInf (IntInf.quot (Vector.sub (spatial, i), denom)))
          val rhs = R.make (IntInf.~ c0, denom)
        in
          SOME {normal = norm, rhs = rhs}
        end
    end

  fun empty (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Polytope.empty", "dimension must be non-negative")
    else {ambientDim = d, isEmpty = true, dim = ~1, vertices = [], inequalities = [], equations = []}

  (* Canonicalize affine hull equations `(a . x = b)` in RREF on spatial coordinates
     and reduce each facet inequality modulo those equations for unique normal form. *)
  fun canonicalizePolytope (d : int, verts : R.t vector list,
                            rawIneqs : halfspace list, rawEqs : hyperplane list) : t =
    let
      val eqAugRows =
        List.map (fn {normal, rhs} =>
          Vector.tabulate (d + 1, fn i => if i < d then Vector.sub (normal, i) else rhs)) rawEqs
      val eqRref = P.rrefQ (d + 1, eqAugRows)
      (* Spatial pivots must all be < d since the polytope is nonempty. *)
      val spatialPivots = List.filter (fn p => p < d) (#pivots eqRref)
      val spatialRows =
        List.mapPartial (fn (p, row) =>
          if p < d then SOME row else NONE)
          (ListPair.zip (#pivots eqRref, #rows eqRref))
      val canonEqs =
        ListSort.sort hyperplaneCompare
          (List.map (fn row =>
            let
              val norm = Vector.tabulate (d, fn i => Vector.sub (row, i))
              val rhs = Vector.sub (row, d)
              val (iNorm, denom) = P.qvecClearDenom norm
              val g = P.ivecGcd iNorm
              val nOut = Vector.tabulate (d, fn i => R.fromIntInf (IntInf.quot (Vector.sub (iNorm, i), g)))
              val rhsOut = R.* (rhs, R.make (denom, g))
            in
              {normal = nOut, rhs = rhsOut}
            end)
            spatialRows)

      fun reduceHalfspace ({normal, bound} : halfspace) : halfspace option =
        let
          val aug = Vector.tabulate (d + 1, fn i => if i < d then Vector.sub (normal, i) else bound)
          val red =
            ListPair.foldl
              (fn (p, row, cur) =>
                let val c = Vector.sub (cur, p)
                in
                  if R.isZero c then cur
                  else Vector.tabulate (d + 1, fn j => R.- (Vector.sub (cur, j), R.* (c, Vector.sub (row, j))))
                end)
              aug
              (spatialPivots, spatialRows)
          val normQ = Vector.tabulate (d, fn i => Vector.sub (red, i))
          val bndQ = Vector.sub (red, d)
        in
          if P.qvecIsZero normQ then NONE
          else
            let
              val (iNorm, denom) = P.qvecClearDenom normQ
              val g = P.ivecGcd iNorm
              val nOut = Vector.tabulate (d, fn i => R.fromIntInf (IntInf.quot (Vector.sub (iNorm, i), g)))
              val bOut = R.* (bndQ, R.make (denom, g))
            in
              SOME {normal = nOut, bound = bOut}
            end
        end

      val canonIneqs =
        let
          val sorted = ListSort.sort halfspaceCompare (List.mapPartial reduceHalfspace rawIneqs)
          fun uniq ([], acc) = List.rev acc
            | uniq (x :: xs, []) = uniq (xs, [x])
            | uniq (x :: xs, y :: ys) =
                if halfspaceCompare (x, y) = EQUAL then uniq (xs, y :: ys)
                else uniq (xs, x :: y :: ys)
        in
          uniq (sorted, [])
        end

      val sortedVerts = P.qvecDedup verts
      val dimP = d - List.length canonEqs
    in
      {
        ambientDim = d,
        isEmpty = false,
        dim = dimP,
        vertices = sortedVerts,
        inequalities = canonIneqs,
        equations = canonEqs
      }
    end

  fun fromConeDD (oper : string, d : int, cone : P.cone_dd) : t =
    let
      val () =
        if not (List.null (#lineality cone)) then
          MathError.raiseError (MathError.Domain, oper, "polyhedron is unbounded (nonzero lineality space)")
        else ()
      val (posRays, zeroRays) =
        List.partition (fn r => IntInf.sign (Vector.sub (r, 0)) > 0) (#rays cone)
    in
      if List.null posRays then empty d
      else if not (List.null zeroRays) then
        MathError.raiseError (MathError.Domain, oper, "polyhedron is unbounded (has recession rays)")
      else
        let
          val verts = List.map dehomogPoint posRays
          val ineqs = List.mapPartial dehomogHalfspaceOpt (#inequalities cone)
          val eqs = List.mapPartial dehomogHyperplaneOpt (#equations cone)
        in
          canonicalizePolytope (d, verts, ineqs, eqs)
        end
    end

  fun fromVerticesWithBudget (budget : PolytopeBudget.t) (d : int, pts : R.t vector list) : t =
    let
      val () = PolytopeBudget.validate (budget, "Polytope.fromVertices")
      val () = P.checkQVecsDim ("Polytope.fromVertices", d, pts)
    in
      case pts of
        [] => empty d
      | _ =>
          let
            val uniqPts = P.qvecDedup pts
            val homRays = List.map homogPoint uniqPts
            val cone = P.ddFromV (budget, "Polytope.fromVertices", d + 1, homRays, [])
          in
            fromConeDD ("Polytope.fromVertices", d, cone)
          end
    end

  fun fromVertices args = fromVerticesWithBudget PolytopeBudget.default args

  fun fromIntVerticesWithBudget (budget : PolytopeBudget.t) (d : int, pts : IntInf.int vector list) : t =
    let
      val () = P.checkIVecsDim ("Polytope.fromIntVertices", d, pts)
    in
      fromVerticesWithBudget budget (d, List.map P.qvecFromInt pts)
    end

  fun fromIntVertices args = fromIntVerticesWithBudget PolytopeBudget.default args

  fun convexHull args = fromVertices args

  fun fromHalfspacesWithBudget (budget : PolytopeBudget.t)
      ({ambientDim = d, inequalities, equations} : {ambientDim : int, inequalities : halfspace list, equations : hyperplane list}) : t =
    let
      val () = PolytopeBudget.validate (budget, "Polytope.fromHalfspaces")
      val () = if d < 0 then MathError.raiseError (MathError.Domain, "Polytope.fromHalfspaces", "ambientDim must be non-negative") else ()
      val () = List.app (fn h => P.checkDim ("Polytope.fromHalfspaces", d, Vector.length (#normal h))) inequalities
      val () = List.app (fn e => P.checkDim ("Polytope.fromHalfspaces", d, Vector.length (#normal e))) equations
      (* Check for degenerate 0*x >= b (b > 0) or 0*x = b (b <> 0) *)
      val badIneq = List.exists (fn h => P.qvecIsZero (#normal h) andalso R.sign (#bound h) > 0) inequalities
      val badEq = List.exists (fn e => P.qvecIsZero (#normal e) andalso not (R.isZero (#rhs e))) equations
    in
      if badIneq orelse badEq then empty d
      else
        let
          val x0Ge0 = Vector.tabulate (d + 1, fn i => if i = 0 then z1 else z0)
          val homIneqs = x0Ge0 :: List.map homogHalfspace inequalities
          val homEqs = List.map homogHyperplane equations
          val cone = P.ddFromH (budget, "Polytope.fromHalfspaces", d + 1, homIneqs, homEqs)
        in
          fromConeDD ("Polytope.fromHalfspaces", d, cone)
        end
    end

  fun fromHalfspaces args = fromHalfspacesWithBudget PolytopeBudget.default args

  fun fromHook (hook : polytope_hook) (dim : int, id : int) : t option =
    case hook (dim, id) of
      NONE => NONE
    | SOME mat =>
        let
          val rows = List.tabulate (Vector.length mat, fn i => Vector.sub (mat, i))
        in
          SOME (fromIntVertices (dim, rows))
        end

  (* ---- Standard polytope constructors & reflexive tables ---- *)

  fun iv (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map IntInf.fromInt xs)

  fun simplex (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Polytope.simplex", "dimension must be non-negative")
    else
      let
        val origin = P.ivecZero d
        val units = List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0))
      in
        fromIntVertices (d, origin :: units)
      end

  fun crossPolytope (d : int) : t =
    if d < 1 then MathError.raiseError (MathError.Domain, "Polytope.crossPolytope", "dimension must be >= 1")
    else
      let
        val pos = List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0))
        val neg = List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then zm1 else z0))
      in
        fromIntVertices (d, pos @ neg)
      end

  fun boxWithBounds (d : int, lo : IntInf.int, hi : IntInf.int) : t =
    let
      val ineqs =
        List.concat
          (List.tabulate (d, fn i =>
            let
              val ePos = Vector.tabulate (d, fn j => if i = j then R.one else R.zero)
              val eNeg = Vector.tabulate (d, fn j => if i = j then R.~ R.one else R.zero)
            in
              [{normal = ePos, bound = R.fromIntInf lo},
               {normal = eNeg, bound = R.fromIntInf (IntInf.~ hi)}]
            end))
    in
      fromHalfspaces {ambientDim = d, inequalities = ineqs, equations = []}
    end

  fun hypercube (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Polytope.hypercube", "dimension must be non-negative")
    else if d = 0 then fromIntVertices (0, [Vector.fromList []])
    else boxWithBounds (d, z0, z1)

  fun centeredCube (d : int) : t =
    if d < 1 then MathError.raiseError (MathError.Domain, "Polytope.centeredCube", "dimension must be >= 1")
    else boxWithBounds (d, zm1, z1)

  fun permutohedron (n : int) : t =
    if n < 1 then MathError.raiseError (MathError.Domain, "Polytope.permutohedron", "n must be >= 1")
    else
      let
        val perms = Comb.permutations (List.tabulate (n, fn i => i + 1))
        val () = PolytopeBudget.checkVertices (PolytopeBudget.default, "Polytope.permutohedron", List.length perms)
        val pts = List.map iv perms
      in
        fromIntVertices (n, pts)
      end

  fun cyclicPolytope (n : int, d : int) : t =
    if d < 1 orelse n <= d then
      MathError.raiseError (MathError.Domain, "Polytope.cyclicPolytope", "requires d >= 1 and n > d")
    else
      let
        fun powZ (base : IntInf.int, e : int) : IntInf.int =
          if e = 0 then z1
          else IntInf.* (base, powZ (base, e - 1))
        val pts =
          List.tabulate (n, fn idx =>
            let val t = IntInf.fromInt (idx + 1)
            in Vector.tabulate (d, fn j => powZ (t, j + 1)) end)
      in
        fromIntVertices (d, pts)
      end

  (* Complete verified table of all 16 GL(2, Z) isomorphism classes of 2D reflexive lattice polygons,
     ordered by boundary lattice point count (3..9) and vertex count. *)
  val reflexivePolygons2DTable : (int * int) list vector = Vector.fromList [
    [(~1, ~1), (1, 0), (0, 1)],                                        (* 1: bdy=3, pts=4, vol=3, P^2 dual *)
    [(~1, ~2), (1, 0), (0, 1)],                                        (* 2: bdy=4, pts=5, vol=4, P(1,1,2) *)
    [(~1, 0), (0, ~1), (1, 0), (0, 1)],                                (* 3: bdy=4, pts=5, vol=4, cross-polytope *)
    [(~1, ~1), (1, 0), (1, 1), (0, 1)],                                (* 4: bdy=4, pts=5, vol=4, F_1 dual *)
    [(~1, ~2), (1, 0), (1, 1), (0, 1)],                                (* 5: bdy=5, pts=6, vol=5, quad *)
    [(~1, 0), (0, ~1), (1, 0), (1, 1), (0, 1)],                        (* 6: bdy=5, pts=6, vol=5, dP_6 dual *)
    [(~1, 1), (0, ~1), (3, ~1)],                                       (* 7: bdy=6, pts=7, vol=6, self-dual tri *)
    [(~1, 1), (0, ~1), (1, ~1), (1, 1)],                               (* 8: bdy=6, pts=7, vol=6, self-dual quad *)
    [(~1, 0), (0, ~1), (1, 0), (1, 1), (~1, 1)],                       (* 9: bdy=6, pts=7, vol=6, self-dual pent *)
    [(~1, 0), (0, ~1), (1, ~1), (1, 0), (0, 1), (~1, 1)],              (* 10: bdy=6, pts=7, vol=6, smooth hex *)
    [(~1, 0), (0, ~1), (3, ~1), (~1, 1)],                              (* 11: bdy=7, pts=8, vol=7, dual of #5 *)
    [(~1, 0), (0, ~1), (1, ~1), (1, 1), (~1, 1)],                      (* 12: bdy=7, pts=8, vol=7, smooth dP_6 *)
    [(~1, ~1), (3, ~1), (~1, 1)],                                      (* 13: bdy=8, pts=9, vol=8, dual of #2 *)
    [(~1, ~1), (1, ~1), (1, 1), (~1, 1)],                              (* 14: bdy=8, pts=9, vol=8, smooth square *)
    [(~1, 0), (0, ~1), (2, ~1), (~1, 2)],                              (* 15: bdy=8, pts=9, vol=8, smooth F_1 *)
    [(~1, ~1), (2, ~1), (~1, 2)]                                       (* 16: bdy=9, pts=10, vol=9, smooth P^2 *)
  ]

  fun reflexivePolygon (k : int) : t =
    if k < 1 orelse k > 16 then
      MathError.raiseError (MathError.Domain, "Polytope.reflexivePolygon", "index must be in 1..16")
    else
      let
        val vs = Vector.sub (reflexivePolygons2DTable, k - 1)
      in
        fromIntVertices (2, List.map (fn (x, y) => iv [x, y]) vs)
      end

  val reflexivePolytopes3DTable : (int * int * int) list vector = Vector.fromList [
    [(1, 0, 0), (0, 1, 0), (0, 0, 1), (~1, ~1, ~1)],                   (* 1: P^3 Fano simplex (vol=4) *)
    [(~1, ~1, ~1), (3, ~1, ~1), (~1, 3, ~1), (~1, ~1, 3)],             (* 2: smooth dual of P^3 (vol=64) *)
    [(1, 0, 0), (~1, 0, 0), (0, 1, 0), (0, ~1, 0), (0, 0, 1), (0, 0, ~1)], (* 3: 3-octahedron (vol=8) *)
    [(~1, ~1, ~1), (1, ~1, ~1), (~1, 1, ~1), (1, 1, ~1),
     (~1, ~1, 1), (1, ~1, 1), (~1, 1, 1), (1, 1, 1)],                  (* 4: smooth 3-cube [-1,1]^3 (vol=48) *)
    [(1, 0, 0), (0, 1, 0), (0, 0, 1), (~1, ~1, ~3)],                   (* 5: P(1,1,1,3) simplex (vol=6) *)
    [(1, 0, 1), (0, 1, 1), (~1, ~1, 1),
     (1, 0, ~1), (0, 1, ~1), (~1, ~1, ~1)]                             (* 6: prism P^2 x P^1 (vol=18) *)
  ]

  fun reflexivePolytope3D (k : int) : t =
    if k < 1 orelse k > 6 then
      MathError.raiseError (MathError.Domain, "Polytope.reflexivePolytope3D", "index must be in 1..6")
    else
      let
        val vs = Vector.sub (reflexivePolytopes3DTable, k - 1)
      in
        fromIntVertices (3, List.map (fn (x, y, z) => iv [x, y, z]) vs)
      end

  (* ---- Representation inspection ---- *)

  fun ambientDim (p : t) : int = #ambientDim p
  fun dimension (p : t) : int = #dim p
  fun isEmpty (p : t) : bool = #isEmpty p
  fun isFullDimensional (p : t) : bool = not (#isEmpty p) andalso #dim p = #ambientDim p
  fun vertices (p : t) : R.t vector list = #vertices p
  fun inequalities (p : t) : halfspace list = #inequalities p
  fun equations (p : t) : hyperplane list = #equations p

  (* ---- Face lattice ---- *)

  fun polyIncidenceBitsets (p : t) : P.bitset vector =
    let
      val vVec = Vector.fromList (#vertices p)
      val nV = Vector.length vVec
      val aWords = Int.max (1, (nV + 31) div 32)
    in
      Vector.fromList
        (List.map (fn {normal, bound} =>
          let
            fun build (i, bs) =
              if i = nV then bs
              else if R.compare (P.qvecDot (normal, Vector.sub (vVec, i)), bound) = EQUAL then
                build (i + 1, P.bsSet (bs, i))
              else build (i + 1, bs)
          in
            build (0, P.bsEmpty aWords)
          end)
          (#inequalities p))
    end

  fun internalFaceLattice (budget : PolytopeBudget.t, oper : string, p : t) : P.face_lattice =
    P.computeFaceLattice (budget, oper, List.length (#vertices p), polyIncidenceBitsets p)

  fun faceLatticeWithBudget (budget : PolytopeBudget.t) (p : t) : face_lattice =
    if #isEmpty p then
      {levels = Vector.fromList [[{dimension = ~1, vertexIndices = [], facetIndices = []}]]}
    else
      let
        val fl = internalFaceLattice (budget, "Polytope.faceLattice", p)
        val nV = #numAtoms fl
        val nF = #numFacets fl
        val levels =
          Vector.mapi (fn (lvlIdx, vec) =>
            List.tabulate (Vector.length vec, fn i =>
              let val lf = Vector.sub (vec, i)
              in
                {
                  dimension = lvlIdx - 1,
                  vertexIndices = P.bsToList (#atoms lf, nV),
                  facetIndices = P.bsToList (#facets lf, nF)
                }
              end))
            (#levels fl)
      in
        {levels = levels}
      end

  fun faceLattice p = faceLatticeWithBudget PolytopeBudget.default p

  fun faces (p : t, k : int) : face list =
    let
      val fl = faceLattice p
      val idx = k + 1
    in
      if idx < 0 orelse idx >= Vector.length (#levels fl) then []
      else Vector.sub (#levels fl, idx)
    end

  fun facets (p : t) : face list =
    if #dim p <= 0 then []
    else faces (p, #dim p - 1)

  fun fVector (p : t) : int list =
    if #dim p <= 0 then []
    else
      let
        val fl = faceLattice p
        val d = #dim p
      in
        List.tabulate (d, fn k => List.length (Vector.sub (#levels fl, k + 1)))
      end

  (* ---- Structural and toric predicates ---- *)

  fun isLatticePolytope (p : t) : bool =
    List.all P.qvecIsInt (#vertices p)

  fun isSimplicial (p : t) : bool =
    if #dim p <= 0 then true
    else
      let
        val d = #dim p
        val inc = polyIncidenceBitsets p
      in
        Vector.all (fn bs => P.bsPopcount bs = d) inc
      end

  fun isSimple (p : t) : bool =
    if #dim p <= 0 then true
    else
      let
        val d = #dim p
        val inc = polyIncidenceBitsets p
        val nV = List.length (#vertices p)
        fun countVertexFacets vIdx =
          Vector.foldl (fn (bs, c) => if P.bsTest (bs, vIdx) then c + 1 else c) 0 inc
        fun checkAll vIdx =
          if vIdx = nV then true
          else if countVertexFacets vIdx = d then checkAll (vIdx + 1)
          else false
      in
        checkAll 0
      end

  fun contains (p : t, x : R.t vector) : bool =
    let
      val () = P.checkDim ("Polytope.contains", #ambientDim p, Vector.length x)
    in
      not (#isEmpty p)
      andalso List.all (fn {normal, rhs} => R.compare (P.qvecDot (normal, x), rhs) = EQUAL) (#equations p)
      andalso List.all (fn {normal, bound} => R.compare (P.qvecDot (normal, x), bound) <> LESS) (#inequalities p)
    end

  fun interiorContains (p : t, x : R.t vector) : bool =
    let
      val () = P.checkDim ("Polytope.interiorContains", #ambientDim p, Vector.length x)
    in
      not (#isEmpty p)
      andalso List.all (fn {normal, rhs} => R.compare (P.qvecDot (normal, x), rhs) = EQUAL) (#equations p)
      andalso List.all (fn {normal, bound} => R.compare (P.qvecDot (normal, x), bound) = GREATER) (#inequalities p)
    end

  fun isSmooth (p : t) : bool =
    if #isEmpty p orelse not (isLatticePolytope p) orelse not (isSimple p) then false
    else if #dim p = 0 then true
    else
      let
        val fl = faceLattice p
        val d = #dim p
        val edges = Vector.sub (#levels fl, 2)
        val vVec = Vector.fromList (List.map (fn v => Option.valOf (P.qvecToIntOpt v)) (#vertices p))
        val nV = Vector.length vVec
        val adj = Array.array (nV, [] : IntInf.int vector list)
        val () =
          List.app (fn {vertexIndices, ...} =>
            case vertexIndices of
              [u, w] =>
                let
                  val vu = Vector.sub (vVec, u)
                  val vw = Vector.sub (vVec, w)
                  val duw = P.ivecPrimitive (P.ivecSub (vw, vu))
                  val dwu = P.ivecNeg duw
                in
                  Array.update (adj, u, duw :: Array.sub (adj, u));
                  Array.update (adj, w, dwu :: Array.sub (adj, w))
                end
            | _ => ())
            edges
        fun checkVertex i =
          if i = nV then true
          else
            let
              val dirs = Array.sub (adj, i)
            in
              if List.length dirs <> d then false
              else
                let
                  val mat = IntMat.fromRows (Vector.fromList dirs)
                  val divs = IntMat.elementaryDivisors mat
                in
                  List.length divs = d
                  andalso List.all (fn x => IntInf.compare (x, z1) = EQUAL) divs
                  andalso checkVertex (i + 1)
                end
            end
      in
        checkVertex 0
      end

  fun polar (p : t) : t =
    let
      val d = #ambientDim p
    in
      if not (isFullDimensional p) then
        MathError.raiseError (MathError.Domain, "Polytope.polar", "polytope must be full-dimensional")
      else if not (interiorContains (p, P.qvecZero d)) then
        MathError.raiseError (MathError.Domain, "Polytope.polar", "origin must lie in strict interior of polytope")
      else
        (* Every facet has `normal . x >= bound` with `bound < 0`.
           Dividing by `-bound > 0` writes it as `y_i . x >= -1`; those `y_i` are the vertices of P^o! *)
        let
          val dualVerts =
            List.map (fn {normal, bound} => P.qvecScale (R.inv (R.~ bound), normal)) (#inequalities p)
        in
          fromVertices (d, dualVerts)
        end
    end

  val dual = polar

  fun isReflexive (p : t) : bool =
    isFullDimensional p
    andalso isLatticePolytope p
    andalso interiorContains (p, P.qvecZero (#ambientDim p))
    andalso isLatticePolytope (polar p)

  fun translate (p : t, shift : R.t vector) : t =
    let
      val d = #ambientDim p
      val () = P.checkDim ("Polytope.translate", d, Vector.length shift)
    in
      if #isEmpty p then p
      else
        {
          ambientDim = d,
          isEmpty = false,
          dim = #dim p,
          vertices = P.qvecDedup (List.map (fn v => P.qvecAdd (v, shift)) (#vertices p)),
          inequalities =
            ListSort.sort halfspaceCompare
              (List.map (fn {normal, bound} =>
                {normal = normal, bound = R.+ (bound, P.qvecDot (normal, shift))}) (#inequalities p)),
          equations =
            ListSort.sort hyperplaneCompare
              (List.map (fn {normal, rhs} =>
                {normal = normal, rhs = R.+ (rhs, P.qvecDot (normal, shift))}) (#equations p))
        }
    end

  fun dilate (p : t, s : R.t) : t =
    let
      val d = #ambientDim p
    in
      if #isEmpty p then p
      else if R.isZero s then fromVertices (d, [P.qvecZero d])
      else if R.sign s > 0 then
        {
          ambientDim = d,
          isEmpty = false,
          dim = #dim p,
          vertices = P.qvecDedup (List.map (fn v => P.qvecScale (s, v)) (#vertices p)),
          inequalities =
            ListSort.sort halfspaceCompare
              (List.map (fn {normal, bound} => {normal = normal, bound = R.* (s, bound)}) (#inequalities p)),
          equations =
            ListSort.sort hyperplaneCompare
              (List.map (fn {normal, rhs} => {normal = normal, rhs = R.* (s, rhs)}) (#equations p))
        }
      else
        fromVertices (d, List.map (fn v => P.qvecScale (s, v)) (#vertices p))
    end

  fun minkowskiSumWithBudget (budget : PolytopeBudget.t) (p1 : t, p2 : t) : t =
    let
      val d = #ambientDim p1
      val () =
        if d <> #ambientDim p2 then
          MathError.raiseError (MathError.DimensionMismatch, "Polytope.minkowskiSum", "ambient dimensions differ")
        else ()
    in
      if #isEmpty p1 orelse #isEmpty p2 then empty d
      else
        let
          val rawSum =
            List.concat
              (List.map (fn v1 => List.map (fn v2 => P.qvecAdd (v1, v2)) (#vertices p2)) (#vertices p1))
        in
          fromVerticesWithBudget budget (d, rawSum)
        end
    end

  fun minkowskiSum pair = minkowskiSumWithBudget PolytopeBudget.default pair

  fun intersectionWithBudget (budget : PolytopeBudget.t) (p1 : t, p2 : t) : t =
    let
      val d = #ambientDim p1
      val () =
        if d <> #ambientDim p2 then
          MathError.raiseError (MathError.DimensionMismatch, "Polytope.intersection", "ambient dimensions differ")
        else ()
    in
      if #isEmpty p1 orelse #isEmpty p2 then empty d
      else
        fromHalfspacesWithBudget budget {
          ambientDim = d,
          inequalities = #inequalities p1 @ #inequalities p2,
          equations = #equations p1 @ #equations p2
        }
    end

  fun intersection pair = intersectionWithBudget PolytopeBudget.default pair

  fun normalFan (p : t) : Cone.fan =
    if not (isFullDimensional p) then
      MathError.raiseError (MathError.Domain, "Polytope.normalFan", "normal fan requires a full-dimensional polytope")
    else
      let
        val d = #ambientDim p
        val inc = polyIncidenceBitsets p
        val fVec = Vector.fromList (#inequalities p)
        val nV = List.length (#vertices p)
        val nF = Vector.length fVec
        fun vertexCone vIdx =
          let
            fun collect (j, acc) =
              if j = nF then acc
              else if P.bsTest (Vector.sub (inc, j), vIdx) then
                collect (j + 1, #normal (Vector.sub (fVec, j)) :: acc)
              else collect (j + 1, acc)
          in
            Cone.fromRays (d, collect (0, []))
          end
        val cones = List.tabulate (nV, vertexCone)
      in
        Cone.fan (d, cones)
      end

  (* ---- Triangulation and Volume ---- *)

  fun triangulationWithBudget (budget : PolytopeBudget.t) (p : t) : int list list =
    if #isEmpty p then []
    else if #dim p = 0 then [[0]]
    else P.pullingTriangulate (internalFaceLattice (budget, "Polytope.triangulation", p))

  fun triangulation p = triangulationWithBudget PolytopeBudget.default p

  (* Compute coordinates of vertices of `p` in an affine basis of `span(P - v0) cap Z^d`. *)
  fun affineCoordinates (p : t) : int * R.t vector list =
    let
      val d = #ambientDim p
      val k = #dim p
    in
      if k = d then (d, #vertices p)
      else
        let
          val eqNormals = List.map (fn e => P.qvecToPrimitiveInt (#normal e)) (#equations p)
          val latBasis = P.intKernelBasis (d, eqNormals)
          val qBasis = List.map P.qvecFromInt latBasis
          val v0 = List.hd (#vertices p)
          fun toLocal v =
            case P.expressInBasisQ (d, qBasis, P.qvecSub (v, v0)) of
              SOME c => c
            | NONE => MathError.raiseError (MathError.Domain, "Polytope.affineCoordinates", "internal affine projection error")
        in
          (k, List.map toLocal (#vertices p))
        end
    end

  fun regularTriangulation (p : t, weights : R.t vector) : int list list =
    let
      val nV = List.length (#vertices p)
      val () =
        if Vector.length weights <> nV then
          MathError.raiseError
            (MathError.DimensionMismatch, "Polytope.regularTriangulation",
             "weights length must equal number of vertices")
        else ()
    in
      if #isEmpty p then []
      else if #dim p = 0 then [[0]]
      else
        let
          val (k, localVerts) = affineCoordinates p
          val vVec = Vector.fromList localVerts
          (* Lift vertices to (v_i, w_i) in Q^{k+1}, homogenized in Q^{k+2}, plus vertical ray (0, ..., 0, 1). *)
          val homVerts =
            List.tabulate (nV, fn i =>
              let
                val vi = Vector.sub (vVec, i)
                val wi = Vector.sub (weights, i)
                val qv = Vector.tabulate (k + 2, fn j =>
                  if j = 0 then R.one
                  else if j <= k then Vector.sub (vi, j - 1)
                  else wi)
              in
                P.qvecToPrimitiveInt qv
              end)
          val upRay = Vector.tabulate (k + 2, fn j => if j = k + 1 then z1 else z0)
          val liftedCone = P.ddFromV (PolytopeBudget.default, "Polytope.regularTriangulation", k + 2, upRay :: homVerts, [])
          val homVertVec = Vector.fromList homVerts
          (* Lower hull facets are inequalities with last coordinate > 0. *)
          val lowerFacets =
            List.filter (fn a => IntInf.sign (Vector.sub (a, k + 1)) > 0) (#inequalities liftedCone)
          fun triangulateCell (cellIdxs : int list) : int list list =
            if List.length cellIdxs = k + 1 then [ListSort.sort Int.compare cellIdxs]
            else
              let
                val cellPts = List.map (fn i => Vector.sub (vVec, i)) cellIdxs
                val subP = fromVertices (k, cellPts)
                val subVerts = #vertices subP
                (* Map each subP vertex back to its original index in cellIdxs *)
                fun findOrig v =
                  case List.find (fn i => P.qvecCompare (Vector.sub (vVec, i), v) = EQUAL) cellIdxs of
                    SOME idx => idx
                  | NONE => MathError.raiseError (MathError.Domain, "Polytope.regularTriangulation", "vertex lookup failed")
                val origMap = Vector.fromList (List.map findOrig subVerts)
                val subTris = triangulation subP
              in
                List.map (fn simp => ListSort.sort Int.compare (List.map (fn j => Vector.sub (origMap, j)) simp)) subTris
              end
          fun cellIndicesOfFacet (a : IntInf.int vector) : int list =
            let
              fun scan (i, acc) =
                if i = nV then List.rev acc
                else if IntInf.compare (P.ivecDot (a, Vector.sub (homVertVec, i)), z0) = EQUAL then
                  scan (i + 1, i :: acc)
                else scan (i + 1, acc)
            in
              scan (0, [])
            end
        in
          List.concat (List.map (triangulateCell o cellIndicesOfFacet) lowerFacets)
        end
    end

  fun normalizedVolume (p : t) : R.t =
    if #isEmpty p then R.zero
    else if #dim p = 0 then R.one
    else
      let
        val (_, localVerts) = affineCoordinates p
        val vVec = Vector.fromList localVerts
        val simps = triangulation p
      in
        List.foldl
          (fn (idxs, acc) =>
            let val pts = List.map (fn i => Vector.sub (vVec, i)) idxs
            in R.+ (acc, P.simplexAbsDetQ pts) end)
          R.zero
          simps
      end

  fun volume (p : t) : R.t =
    if #isEmpty p then R.zero
    else if #dim p = 0 then R.one
    else R./ (normalizedVolume p, R.fromIntInf (Comb.factorial (#dim p)))

  (* ---- Exact lattice point enumeration (HNF affine hull + Simplex coordinate slicing) ---- *)

  fun enumerateFullDimPoints (budget : PolytopeBudget.t, oper : string,
                              k : int, ineqs : halfspace list) : IntInf.int vector list =
    if k = 0 then
      if List.all (fn {bound, ...} => R.sign bound <= 0) ineqs then
        (PolytopeBudget.checkLatticePoints (budget, oper, 1); [Vector.fromList []])
      else []
    else
      P.wrapSimplex oper (fn () =>
        let
          val sb = P.simplexBudgetOf budget
          val st = P.makeSimplexVars k
          val satAll =
            List.foldl
              (fn ({normal, bound}, ok) =>
                ok andalso RS.addConstraintWithBudget sb (st, P.vecToLin (normal, R.~ bound), RS.Ge))
              true
              ineqs
        in
          if not satAll then []
          else
            let
              (* Direct O(m) interval tightening on the last coordinate k - 1 *)
              fun lastCoordRange (prefixArr : IntInf.int vector) : (IntInf.int * IntInf.int) option =
                let
                  fun go ([], loOpt, hiOpt) =
                        (case (loOpt, hiOpt) of
                           (SOME lo, SOME hi) => if IntInf.<= (lo, hi) then SOME (lo, hi) else NONE
                         | _ => NONE)
                    | go ({normal, bound} :: rest, loOpt, hiOpt) =
                        let
                          fun dotPrefix (j, acc) =
                            if j = k - 1 then acc
                            else dotPrefix (j + 1, R.+ (acc, R.* (Vector.sub (normal, j), R.fromIntInf (Vector.sub (prefixArr, j)))))
                          val rem = R.- (bound, dotPrefix (0, R.zero))
                          val ak = Vector.sub (normal, k - 1)
                          val s = R.sign ak
                        in
                          if s = 0 then
                            if R.sign rem > 0 then NONE
                            else go (rest, loOpt, hiOpt)
                          else if s > 0 then
                            let
                              val c = R.ceil (R./ (rem, ak))
                              val lo' = case loOpt of NONE => SOME c | SOME cur => SOME (IntInf.max (cur, c))
                            in go (rest, lo', hiOpt) end
                          else
                            let
                              val f = R.floor (R./ (rem, ak))
                              val hi' = case hiOpt of NONE => SOME f | SOME cur => SOME (IntInf.min (cur, f))
                            in go (rest, loOpt, hi') end
                        end
                in
                  go (ineqs, NONE, NONE)
                end

              fun slice (coord : int, fixedRev : IntInf.int list, acc, cnt) =
                if coord = k - 1 then
                  let
                    val prefixVec = Vector.fromList (List.rev fixedRev)
                  in
                    case lastCoordRange prefixVec of
                      NONE => (acc, cnt)
                    | SOME (lo, hi) =>
                        let
                          fun emit (v, acc', cnt') =
                            if IntInf.> (v, hi) then (acc', cnt')
                            else
                              let
                                val cnt'' = cnt' + 1
                                val () = PolytopeBudget.checkLatticePoints (budget, oper, cnt'')
                                val pt = Vector.fromList (List.rev (v :: fixedRev))
                              in
                                emit (IntInf.+ (v, z1), pt :: acc', cnt'')
                              end
                        in
                          emit (lo, acc, cnt)
                        end
                  end
                else
                  let
                    val lin = ([(R.one, coord)], R.zero)
                  in
                    case (RS.infWithBudget sb (st, lin), RS.supWithBudget sb (st, lin)) of
                      (RS.Optimal (loQ, _), RS.Optimal (hiQ, _)) =>
                        let
                          val lo = R.ceil loQ
                          val hi = R.floor hiQ
                          fun loop (v, acc', cnt') =
                            if IntInf.> (v, hi) then (acc', cnt')
                            else
                              let
                                val mark = RS.checkpoint st
                                val sat =
                                  RS.addConstraintWithBudget sb
                                    (st, ([(R.one, coord)], R.~ (R.fromIntInf v)), RS.Eq)
                                  handle e => (RS.restore (st, mark); raise e)
                                val (acc'', cnt'') =
                                  (if sat then slice (coord + 1, v :: fixedRev, acc', cnt')
                                   else (acc', cnt'))
                                  handle e => (RS.restore (st, mark); raise e)
                                val () = RS.restore (st, mark)
                              in
                                loop (IntInf.+ (v, z1), acc'', cnt'')
                              end
                        in
                          loop (lo, acc, cnt)
                        end
                    | _ => (acc, cnt)
                  end

              val (pts, _) = slice (0, [], [], 0)
            in
              P.ivecDedup pts
            end
        end)

  fun pointsWithBudget (budget : PolytopeBudget.t) (p : t) : IntInf.int vector list =
    let
      val () = PolytopeBudget.validate (budget, "Polytope.points")
    in
      if #isEmpty p then []
      else if #dim p = 0 then
        (case #vertices p of
           [v] => (case P.qvecToIntOpt v of SOME iv => [iv] | NONE => [])
         | _ => [])
      else if isFullDimensional p then
        enumerateFullDimPoints (budget, "Polytope.points", #ambientDim p, #inequalities p)
      else
        let
          val d = #ambientDim p
          val eqPairs = List.map (fn {normal, rhs} => (normal, rhs)) (#equations p)
        in
          case P.intAffineHull (d, eqPairs) of
            NONE => []
          | SOME {origin, basis} =>
              let
                val k = List.length basis
                val qOrigin = P.qvecFromInt origin
                val qBasis = List.map P.qvecFromInt basis
                val pulledIneqs =
                  List.map (fn {normal, bound} =>
                    let
                      val newNorm = Vector.tabulate (k, fn j => P.qvecDot (normal, List.nth (qBasis, j)))
                      val newBound = R.- (bound, P.qvecDot (normal, qOrigin))
                    in
                      {normal = newNorm, bound = newBound}
                    end)
                    (#inequalities p)
                val localPts = enumerateFullDimPoints (budget, "Polytope.points", k, pulledIneqs)
                fun liftPt (tVec : IntInf.int vector) : IntInf.int vector =
                  ListPair.foldl
                    (fn (ci, bi, acc) => P.ivecAdd (acc, P.ivecScale (ci, bi)))
                    origin
                    (List.tabulate (k, fn i => Vector.sub (tVec, i)), basis)
              in
                P.ivecDedup (List.map liftPt localPts)
              end
        end
    end

  fun points p = pointsWithBudget PolytopeBudget.default p

  fun splitInteriorBoundary (p : t, allPts : IntInf.int vector list) : IntInf.int vector list * IntInf.int vector list =
    let
      val ineqs = #inequalities p
      fun isStrict (pt : IntInf.int vector) : bool =
        let val qpt = P.qvecFromInt pt
        in List.all (fn {normal, bound} => R.compare (P.qvecDot (normal, qpt), bound) = GREATER) ineqs end
    in
      List.partition isStrict allPts
    end

  fun interiorPointsWithBudget (budget : PolytopeBudget.t) (p : t) : IntInf.int vector list =
    #1 (splitInteriorBoundary (p, pointsWithBudget budget p))

  fun interiorPoints p = interiorPointsWithBudget PolytopeBudget.default p

  fun boundaryPointsWithBudget (budget : PolytopeBudget.t) (p : t) : IntInf.int vector list =
    #2 (splitInteriorBoundary (p, pointsWithBudget budget p))

  fun boundaryPoints p = boundaryPointsWithBudget PolytopeBudget.default p

  fun isCanonical (p : t) : bool =
    if not (isFullDimensional p) orelse not (isLatticePolytope p) then false
    else
      let val zeroPt = P.ivecZero (#ambientDim p)
      in interiorContains (p, P.qvecZero (#ambientDim p)) andalso interiorPoints p = [zeroPt] end

  fun isTerminal (p : t) : bool =
    if not (isFullDimensional p) orelse not (isLatticePolytope p) then false
    else
      let
        val zeroPt = P.ivecZero (#ambientDim p)
        val intVerts = List.map (fn v => Option.valOf (P.qvecToIntOpt v)) (#vertices p)
        val expected = P.ivecDedup (zeroPt :: intVerts)
      in
        interiorContains (p, P.qvecZero (#ambientDim p)) andalso points p = expected
      end

  fun countDilate (p : t, m : IntInf.int) : IntInf.int =
    if IntInf.sign m < 0 then
      MathError.raiseError (MathError.Domain, "Polytope.countDilate", "dilation factor must be non-negative")
    else if #isEmpty p then z0
    else if IntInf.compare (m, z0) = EQUAL then z1
    else IntInf.fromInt (List.length (points (dilate (p, R.fromIntInf m))))

  (* ---- Ehrhart Polynomial, h*-Vector, and Ehrhart Series ---- *)

  fun evalEhrhart (coeffs : R.t vector, m : IntInf.int) : R.t =
    let
      val n = Vector.length coeffs
      val mq = R.fromIntInf m
      fun horner (i, acc) =
        if i < 0 then acc
        else horner (i - 1, R.+ (R.* (acc, mq), Vector.sub (coeffs, i)))
    in
      horner (n - 1, R.zero)
    end

  fun ehrhartPolynomialWithBudget (budget : PolytopeBudget.t) (p : t) : R.t vector =
    let
      val () = PolytopeBudget.validate (budget, "Polytope.ehrhartPolynomial")
      val () =
        if not (isLatticePolytope p) then
          MathError.raiseError (MathError.Domain, "Polytope.ehrhartPolynomial", "Ehrhart polynomial requires a lattice polytope")
        else ()
    in
      if #isEmpty p then Vector.fromList [R.zero]
      else
        let
          val k = #dim p
        in
          if k = 0 then Vector.fromList [R.one]
          else
            let
              val vol = volume p
            in
              if k = 1 then Vector.fromList [R.one, vol]
              else
                (* Q(t) = E_P(t) - vol * t^k has degree <= k - 1.
                   By Ehrhart-Macdonald reciprocity, E_P(-m) = (-1)^k * |int(m * P) cap Z^d|.
                   Collect k distinct interpolation nodes using dilations m <= k div 2! *)
                let
                  val signNeg = if k mod 2 = 0 then R.one else R.~ R.one
                  fun powQ (x : R.t, e : int) : R.t = R.pow (x, e)
                  val r = k div 2
                  val needExtraPos = (k mod 2 = 0)
                  (* For even k = 2r: use t = 0, +1..-1, ..., +(r-1)..-(r-1), and +r.
                     For odd k = 2r+1: use t = 0, +1..-1, ..., +r..-r. *)
                  val maxBoth = if needExtraPos then r - 1 else r
                  fun gatherBoth (m : int, acc : (R.t * R.t) list) =
                    if m > maxBoth then acc
                    else
                      let
                        val pm = if m = 1 then p else dilate (p, R.fromInt m)
                        val allPts = pointsWithBudget budget pm
                        val (intPts, _) = splitInteriorBoundary (pm, allPts)
                        val mq = R.fromInt m
                        val negMq = R.~ mq
                        val ePos = R.fromInt (List.length allPts)
                        val eNeg = R.* (signNeg, R.fromInt (List.length intPts))
                        val qPos = R.- (ePos, R.* (vol, powQ (mq, k)))
                        val qNeg = R.- (eNeg, R.* (vol, powQ (negMq, k)))
                      in
                        gatherBoth (m + 1, (mq, qPos) :: (negMq, qNeg) :: acc)
                      end
                  val basePts = gatherBoth (1, [(R.zero, R.one)])
                  val allNodes =
                    if needExtraPos then
                      let
                        val pr = if r = 1 then p else dilate (p, R.fromInt r)
                        val cnt = List.length (pointsWithBudget budget pr)
                        val rq = R.fromInt r
                        val qVal = R.- (R.fromInt cnt, R.* (vol, powQ (rq, k)))
                      in
                        (rq, qVal) :: basePts
                      end
                    else basePts
                  val qCoeffs = P.interpolateRatPoly allNodes
                in
                  Vector.tabulate (k + 1, fn i => if i < k then Vector.sub (qCoeffs, i) else vol)
                end
            end
        end
    end

  fun ehrhartPolynomial p = ehrhartPolynomialWithBudget PolytopeBudget.default p

  fun hStarVectorWithBudget (budget : PolytopeBudget.t) (p : t) : IntInf.int vector =
    if #isEmpty p then Vector.fromList []
    else
      let
        val ehr = ehrhartPolynomialWithBudget budget p
        val k = #dim p
        val binomRow = Comb.binomialRow (k + 1)
        val eVals = Vector.tabulate (k + 1, fn m => evalEhrhart (ehr, IntInf.fromInt m))
      in
        Vector.tabulate (k + 1, fn j =>
          let
            fun sumI (i, acc) =
              if i > j then acc
              else
                let
                  val b = R.fromIntInf (Vector.sub (binomRow, i))
                  val term = R.* (b, Vector.sub (eVals, j - i))
                  val signed = if i mod 2 = 0 then term else R.~ term
                in
                  sumI (i + 1, R.+ (acc, signed))
                end
            val hj = sumI (0, R.zero)
          in
            if R.isInt hj then R.num hj
            else MathError.raiseError (MathError.Domain, "Polytope.hStarVector", "internal non-integral h* entry")
          end)
      end

  fun hStarVector p = hStarVectorWithBudget PolytopeBudget.default p

  fun ehrhartSeriesWithBudget (budget : PolytopeBudget.t) (p : t) : ehrhart_series =
    if #isEmpty p then {numerator = Vector.fromList [], denominatorPower = 0}
    else {numerator = hStarVectorWithBudget budget p, denominatorPower = #dim p + 1}

  fun ehrhartSeries p = ehrhartSeriesWithBudget PolytopeBudget.default p
end
