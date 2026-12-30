(* General rational convex polyhedra `P = conv(V) + cone(R) + span(L)`
   implemented via homogenization into `PolytopeInternal.cone_dd` and
   Fourier-Motzkin projection via `RationalSimplex.projectWithBudget`. *)

(* Polyhedron: general unbounded convex polyhedra in `Q^d`.

   Implements: POLYHEDRON *)
structure Polyhedron :> POLYHEDRON =
struct
  structure P = PolytopeInternal
  structure R = Rational
  structure RS = RationalSimplex

  val z0 = P.z0
  val z1 = P.z1

  type halfspace = Polytope.halfspace
  type hyperplane = Polytope.hyperplane

  type affine_hull = {
    point : R.t vector,
    basis : IntInf.int vector list,
    equations : hyperplane list
  }

  type t = {
    ambientDim : int,
    isEmpty : bool,
    dim : int,
    vertices : R.t vector list,
    rays : IntInf.int vector list,
    lineality : IntInf.int vector list,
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

  fun homogPoint (v : R.t vector) : IntInf.int vector =
    let
      val d = Vector.length v
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.one else Vector.sub (v, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

  fun homogDir (v : R.t vector) : IntInf.int vector =
    let
      val d = Vector.length v
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.zero else Vector.sub (v, i - 1))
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

  fun dehomogDir (r : IntInf.int vector) : IntInf.int vector =
    let
      val d = Vector.length r - 1
    in
      P.ivecPrimitive (Vector.tabulate (d, fn i => Vector.sub (r, i + 1)))
    end

  fun homogHalfspace ({normal, bound} : halfspace) : IntInf.int vector =
    let
      val d = Vector.length normal
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.~ bound else Vector.sub (normal, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

  fun homogHyperplane ({normal, rhs} : hyperplane) : IntInf.int vector =
    let
      val d = Vector.length normal
      val qv = Vector.tabulate (d + 1, fn i => if i = 0 then R.~ rhs else Vector.sub (normal, i - 1))
    in
      P.qvecToPrimitiveInt qv
    end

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
    if d < 0 then MathError.raiseError (MathError.Domain, "Polyhedron.empty", "dimension must be non-negative")
    else
      {ambientDim = d, isEmpty = true, dim = ~1, vertices = [], rays = [],
       lineality = [], inequalities = [], equations = []}

  fun universe (d : int) : t =
    if d < 0 then MathError.raiseError (MathError.Domain, "Polyhedron.universe", "dimension must be non-negative")
    else
      let
        val lin =
          ListSort.sort P.ivecCompare
            (List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0)))
      in
        {ambientDim = d, isEmpty = false, dim = d, vertices = [P.qvecZero d],
         rays = [], lineality = lin, inequalities = [], equations = []}
      end

  fun fromConeDD (d : int, cone : P.cone_dd) : t =
    let
      val (posRays, zeroRays) =
        List.partition (fn r => IntInf.sign (Vector.sub (r, 0)) > 0) (#rays cone)
    in
      if List.null posRays then empty d
      else
        let
          val rawLin = List.map dehomogDir (#lineality cone)
          val linRref = P.rrefInt (d, rawLin)
          val canonLin =
            ListSort.sort P.ivecCompare
              (List.map (fn r => P.ivecSignCanon (P.qvecToPrimitiveInt r)) (#rows linRref))

          val canonVerts =
            P.qvecDedup
              (List.map (fn r => P.reduceModRref (linRref, dehomogPoint r)) posRays)
          val canonRays =
            P.ivecDedup
              (List.filter (fn v => not (P.ivecIsZero v))
                (List.map (fn r => P.reduceIntModRref (linRref, dehomogDir r)) zeroRays))

          val rawIneqs = List.mapPartial dehomogHalfspaceOpt (#inequalities cone)
          val rawEqs = List.mapPartial dehomogHyperplaneOpt (#equations cone)

          val eqAugRows =
            List.map (fn {normal, rhs} =>
              Vector.tabulate (d + 1, fn i => if i < d then Vector.sub (normal, i) else rhs)) rawEqs
          val eqRref = P.rrefQ (d + 1, eqAugRows)
          val spatialPivots = List.filter (fn p => p < d) (#pivots eqRref)
          val spatialRows =
            List.mapPartial (fn (p, row) => if p < d then SOME row else NONE)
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
        in
          {
            ambientDim = d,
            isEmpty = false,
            dim = d - List.length canonEqs,
            vertices = canonVerts,
            rays = canonRays,
            lineality = canonLin,
            inequalities = canonIneqs,
            equations = canonEqs
          }
        end
    end

  fun fromVRepWithBudget (budget : PolytopeBudget.t)
      ({ambientDim = d, vertices, rays, lineality} :
       {ambientDim : int, vertices : R.t vector list, rays : R.t vector list, lineality : R.t vector list}) : t =
    let
      val () = PolytopeBudget.validate (budget, "Polyhedron.fromVRep")
      val () = P.checkQVecsDim ("Polyhedron.fromVRep", d, vertices)
      val () = P.checkQVecsDim ("Polyhedron.fromVRep", d, rays)
      val () = P.checkQVecsDim ("Polyhedron.fromVRep", d, lineality)
    in
      case vertices of
        [] => empty d
      | _ =>
          let
            val homVerts = List.map homogPoint (P.qvecDedup vertices)
            val homRays = List.map homogDir rays
            val homLin = List.map homogDir lineality
            val cone = P.ddFromV (budget, "Polyhedron.fromVRep", d + 1, homVerts @ homRays, homLin)
          in
            fromConeDD (d, cone)
          end
    end

  fun fromVRep args = fromVRepWithBudget PolytopeBudget.default args

  fun fromHRepWithBudget (budget : PolytopeBudget.t)
      ({ambientDim = d, inequalities, equations} :
       {ambientDim : int, inequalities : halfspace list, equations : hyperplane list}) : t =
    let
      val () = PolytopeBudget.validate (budget, "Polyhedron.fromHRep")
      val () = if d < 0 then MathError.raiseError (MathError.Domain, "Polyhedron.fromHRep", "ambientDim must be non-negative") else ()
      val () = List.app (fn h => P.checkDim ("Polyhedron.fromHRep", d, Vector.length (#normal h))) inequalities
      val () = List.app (fn e => P.checkDim ("Polyhedron.fromHRep", d, Vector.length (#normal e))) equations
      val badIneq = List.exists (fn h => P.qvecIsZero (#normal h) andalso R.sign (#bound h) > 0) inequalities
      val badEq = List.exists (fn e => P.qvecIsZero (#normal e) andalso not (R.isZero (#rhs e))) equations
    in
      if badIneq orelse badEq then empty d
      else
        let
          val x0Ge0 = Vector.tabulate (d + 1, fn i => if i = 0 then z1 else z0)
          val homIneqs = x0Ge0 :: List.map homogHalfspace inequalities
          val homEqs = List.map homogHyperplane equations
          val cone = P.ddFromH (budget, "Polyhedron.fromHRep", d + 1, homIneqs, homEqs)
        in
          fromConeDD (d, cone)
        end
    end

  fun fromHRep args = fromHRepWithBudget PolytopeBudget.default args

  fun halfspace (h : halfspace) : t =
    fromHRep {ambientDim = Vector.length (#normal h), inequalities = [h], equations = []}

  fun fromPolytope (p : Polytope.t) : t =
    if Polytope.isEmpty p then empty (Polytope.ambientDim p)
    else
      {
        ambientDim = Polytope.ambientDim p,
        isEmpty = false,
        dim = Polytope.dimension p,
        vertices = Polytope.vertices p,
        rays = [],
        lineality = [],
        inequalities = Polytope.inequalities p,
        equations = Polytope.equations p
      }

  fun fromCone (c : Cone.t) : t =
    let
      val d = Cone.ambientDim c
    in
      fromVRep {
        ambientDim = d,
        vertices = [P.qvecZero d],
        rays = List.map P.qvecFromInt (Cone.minimalRays c),
        lineality = List.map P.qvecFromInt (Cone.lineality c)
      }
    end

  fun ambientDim (p : t) : int = #ambientDim p
  fun dimension (p : t) : int = #dim p
  fun isEmpty (p : t) : bool = #isEmpty p
  fun isBounded (p : t) : bool = #isEmpty p orelse (List.null (#rays p) andalso List.null (#lineality p))
  fun isFullDimensional (p : t) : bool = not (#isEmpty p) andalso #dim p = #ambientDim p
  fun vertices (p : t) : R.t vector list = #vertices p
  fun rays (p : t) : IntInf.int vector list = #rays p
  fun lineality (p : t) : IntInf.int vector list = #lineality p
  fun inequalities (p : t) : halfspace list = #inequalities p
  fun equations (p : t) : hyperplane list = #equations p

  fun recessionCone (p : t) : Cone.t =
    if #isEmpty p then Cone.zero (#ambientDim p)
    else
      Cone.fromGenerators {
        ambientDim = #ambientDim p,
        rays = List.map P.qvecFromInt (#rays p),
        lineality = List.map P.qvecFromInt (#lineality p)
      }

  fun affineHull (p : t) : affine_hull option =
    if #isEmpty p then NONE
    else
      let
        val eqNormals = List.map (fn e => P.qvecToPrimitiveInt (#normal e)) (#equations p)
        val basis = P.nullspacePrimitive (#ambientDim p, eqNormals)
      in
        SOME {point = List.hd (#vertices p), basis = basis, equations = #equations p}
      end

  fun toPolytopeOpt (p : t) : Polytope.t option =
    if not (isBounded p) then NONE
    else if #isEmpty p then SOME (Polytope.empty (#ambientDim p))
    else SOME (Polytope.fromVertices (#ambientDim p, #vertices p))

  fun contains (p : t, x : R.t vector) : bool =
    let
      val () = P.checkDim ("Polyhedron.contains", #ambientDim p, Vector.length x)
    in
      not (#isEmpty p)
      andalso List.all (fn {normal, rhs} => R.compare (P.qvecDot (normal, x), rhs) = EQUAL) (#equations p)
      andalso List.all (fn {normal, bound} => R.compare (P.qvecDot (normal, x), bound) <> LESS) (#inequalities p)
    end

  fun intersectionWithBudget (budget : PolytopeBudget.t) (p1 : t, p2 : t) : t =
    let
      val d = #ambientDim p1
      val () =
        if d <> #ambientDim p2 then
          MathError.raiseError (MathError.DimensionMismatch, "Polyhedron.intersection", "ambient dimensions differ")
        else ()
    in
      if #isEmpty p1 orelse #isEmpty p2 then empty d
      else
        fromHRepWithBudget budget {
          ambientDim = d,
          inequalities = #inequalities p1 @ #inequalities p2,
          equations = #equations p1 @ #equations p2
        }
    end

  fun intersection pair = intersectionWithBudget PolytopeBudget.default pair

  fun minkowskiSumWithBudget (budget : PolytopeBudget.t) (p1 : t, p2 : t) : t =
    let
      val d = #ambientDim p1
      val () =
        if d <> #ambientDim p2 then
          MathError.raiseError (MathError.DimensionMismatch, "Polyhedron.minkowskiSum", "ambient dimensions differ")
        else ()
    in
      if #isEmpty p1 orelse #isEmpty p2 then empty d
      else
        let
          val verts =
            List.concat
              (List.map (fn v1 => List.map (fn v2 => P.qvecAdd (v1, v2)) (#vertices p2)) (#vertices p1))
          val rs = List.map P.qvecFromInt (#rays p1 @ #rays p2)
          val ls = List.map P.qvecFromInt (#lineality p1 @ #lineality p2)
        in
          fromVRepWithBudget budget {ambientDim = d, vertices = verts, rays = rs, lineality = ls}
        end
    end

  fun minkowskiSum pair = minkowskiSumWithBudget PolytopeBudget.default pair

  fun validateKeepCoords (oper : string, d : int, coords : int list) : unit =
    let
      val seen = Array.array (d, false)
    in
      List.app (fn c =>
        if c < 0 orelse c >= d then
          MathError.raiseError (MathError.Domain, oper, "projection coordinate out of range")
        else if Array.sub (seen, c) then
          MathError.raiseError (MathError.Domain, oper, "duplicate projection coordinate")
        else Array.update (seen, c, true)) coords
    end

  fun projection (p : t, keepCoords : int list) : t =
    let
      val d = #ambientDim p
      val () = validateKeepCoords ("Polyhedron.projection", d, keepCoords)
      val k = List.length keepCoords
      val cVec = Vector.fromList keepCoords
    in
      if #isEmpty p then empty k
      else
        let
          fun projQ v = Vector.tabulate (k, fn i => Vector.sub (v, Vector.sub (cVec, i)))
          fun projI v = Vector.tabulate (k, fn i => R.fromIntInf (Vector.sub (v, Vector.sub (cVec, i))))
        in
          fromVRep {
            ambientDim = k,
            vertices = List.map projQ (#vertices p),
            rays = List.map projI (#rays p),
            lineality = List.map projI (#lineality p)
          }
        end
    end

  fun projectFourierMotzkin (p : t, keepCoords : int list) : t =
    let
      val d = #ambientDim p
      val () = validateKeepCoords ("Polyhedron.projectFourierMotzkin", d, keepCoords)
      val k = List.length keepCoords
    in
      if #isEmpty p then empty k
      else
        P.wrapSimplex "Polyhedron.projectFourierMotzkin" (fn () =>
          let
            val sb = P.simplexBudgetOf PolytopeBudget.default
            val st = P.makeSimplexVars d
            val () =
              List.app (fn {normal, rhs} =>
                ignore (RS.addConstraintWithBudget sb (st, P.vecToLin (normal, R.~ rhs), RS.Eq)))
                (#equations p)
            val () =
              List.app (fn {normal, bound} =>
                ignore (RS.addConstraintWithBudget sb (st, P.vecToLin (normal, R.~ bound), RS.Ge)))
                (#inequalities p)
            val projected = RS.projectWithBudget sb (st, keepCoords)
            val idxOfVar = Array.array (d, ~1)
            val () =
              let
                fun fill ([], _) = ()
                  | fill (v :: vs, i) = (Array.update (idxOfVar, v, i); fill (vs, i + 1))
              in fill (keepCoords, 0) end
            fun linToNormal terms =
              let
                val arr = Array.array (k, R.zero)
                val () = List.app (fn (c, v) =>
                  let val idx = Array.sub (idxOfVar, v)
                  in if idx >= 0 then Array.update (arr, idx, R.+ (Array.sub (arr, idx), c)) else () end) terms
              in
                Vector.tabulate (k, fn i => Array.sub (arr, i))
              end
            fun convert ([], ineqAcc, eqAcc) = (List.rev ineqAcc, List.rev eqAcc)
              | convert (((terms, const), rel) :: rest, ineqAcc, eqAcc) =
                  let val norm = linToNormal terms
                  in
                    case rel of
                      RS.Eq => convert (rest, ineqAcc, {normal = norm, rhs = R.~ const} :: eqAcc)
                    | RS.Ge => convert (rest, {normal = norm, bound = R.~ const} :: ineqAcc, eqAcc)
                    | RS.Le => convert (rest, {normal = P.qvecNeg norm, bound = const} :: ineqAcc, eqAcc)
                    | RS.Gt => convert (rest, {normal = norm, bound = R.~ const} :: ineqAcc, eqAcc)
                    | RS.Lt => convert (rest, {normal = P.qvecNeg norm, bound = const} :: ineqAcc, eqAcc)
                  end
            val (ineqs, eqs) = convert (projected, [], [])
          in
            fromHRep {ambientDim = k, inequalities = ineqs, equations = eqs}
          end)
    end

  fun integerPointsBoundedWithBudget (budget : PolytopeBudget.t) (p : t) : IntInf.int vector list =
    case toPolytopeOpt p of
      NONE => MathError.raiseError (MathError.Domain, "Polyhedron.integerPointsBounded", "polyhedron must be bounded")
    | SOME poly => Polytope.pointsWithBudget budget poly

  fun integerPointsBounded p = integerPointsBoundedWithBudget PolytopeBudget.default p
end
