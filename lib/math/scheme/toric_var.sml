(* Brown-Kasprzyk toric varieties over `Cone` and `Polytope`: fans, dual
   lattices, Cox homogeneous coordinate rings, Weil and Cartier divisors,
   divisor class and Picard groups, section polytopes and Riemann-Roch bases,
   effective/Nef/Mori cones, smooth resolutions via star subdivisions, toric
   morphisms, and projective toric embeddings.

   Implements: TORIC_VAR where type 'a scheme = 'a Scheme.scheme *)

structure ToricVar :> TORIC_VAR where type 'a scheme = 'a Scheme.scheme =
struct
  structure R = Rational
  structure C = Cone
  structure P = Polytope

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

  type 'a scheme = 'a Scheme.scheme

  type toric_var = {
    fan : C.fan,
    rays : IntInf.int vector list,
    varNames : string vector
  }

  type toric_divisor = {
    variety : toric_var,
    coeffs : IntInf.int vector
  }

  type toric_map = {
    source : toric_var,
    target : toric_var,
    matrix : IntMat.t
  }

  type lattice_pair = {
    dim : int,
    nName : string,
    mName : string
  }

  type cox_ring_data = {
    ringSpec : MPoly.ring_spec,
    gradingMatrix : IntMat.t,
    irrelevantIdealGens : int list list,
    divisorClassGroup : AbelianGroup.t
  }

  type picard_info = {
    classGroup : AbelianGroup.t,
    picardGroup : AbelianGroup.t,
    picardRank : int,
    classRank : int
  }

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val zm1 = IntInf.fromInt ~1

  (* ---- Small vector and integer helpers ---- *)

  fun ivecZero (d : int) : IntInf.int vector = Vector.tabulate (d, fn _ => z0)
  fun qvecZero (d : int) : R.t vector = Vector.tabulate (d, fn _ => R.zero)

  fun qvecFromInt (v : IntInf.int vector) : R.t vector =
    Vector.map R.fromIntInf v

  fun ivecEqual (u : IntInf.int vector, v : IntInf.int vector) : bool =
    let
      val n = Vector.length u
      fun go i =
        if i >= n then true
        else if IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) = EQUAL then go (i + 1)
        else false
    in
      n = Vector.length v andalso go 0
    end

  fun ivecCompare (u : IntInf.int vector, v : IntInf.int vector) : order =
    let
      val n = Vector.length u
      val m = Vector.length v
      fun go i =
        if i >= n then EQUAL
        else
          case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (n, m) of
        EQUAL => go 0
      | ord => ord
    end

  fun ivecAdd (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun ivecDot (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, z0)
    end

  fun qvecDot (u : R.t vector, v : R.t vector) : R.t =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, R.+ (acc, R.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, R.zero)
    end

  fun qvecDotInt (q : R.t vector, v : IntInf.int vector) : R.t =
    let
      val n = Vector.length q
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, R.+ (acc, R.* (Vector.sub (q, i), R.fromIntInf (Vector.sub (v, i)))))
    in
      go (0, R.zero)
    end

  fun ivecGcd (v : IntInf.int vector) : IntInf.int =
    Vector.foldl (fn (x, g) => R.gcd (g, x)) z0 v

  fun ivecPrimitive (v : IntInf.int vector) : IntInf.int vector =
    let val g = ivecGcd v
    in
      if IntInf.compare (g, z0) = EQUAL orelse IntInf.compare (g, z1) = EQUAL then v
      else Vector.map (fn x => IntInf.quot (x, g)) v
    end

  fun ivecIsZero (v : IntInf.int vector) : bool =
    Vector.all (fn x => IntInf.compare (x, z0) = EQUAL) v

  (* Row-vector times integer matrix: v * M where length v = rows M. *)
  fun rowMulMat (v : IntInf.int vector, m : IntMat.t) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (c, fn j =>
        let
          fun go (i, acc) =
            if i >= r then acc
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), IntMat.sub (m, i, j))))
        in
          go (0, z0)
        end)
    end

  fun sameVariety (x1 : toric_var, x2 : toric_var) : bool =
    #fan x1 = #fan x2
    andalso Vector.length (#varNames x1) = Vector.length (#varNames x2)
    andalso
    let
      val n = Vector.length (#varNames x1)
      fun go i =
        if i >= n then true
        else if Vector.sub (#varNames x1, i) = Vector.sub (#varNames x2, i) then go (i + 1)
        else false
    in
      go 0
    end

  fun defaultVarNames (n : int) : string vector =
    Vector.tabulate (n, fn i => "x" ^ Int.toString i)

  fun validateVarNames (oper : string, nRays : int, varNames : string vector) : unit =
    let
      val nVars = Vector.length varNames
      val () =
        if nVars <> nRays then
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "expected " ^ Int.toString nRays ^ " Cox variable names, got " ^ Int.toString nVars)
        else ()
      val sorted = ListSort.sort String.compare (Vector.foldr op :: [] varNames)
      fun checkDups [] = ()
        | checkDups [s] =
            if String.size s = 0 then
              MathError.raiseError (MathError.Domain, oper, "Cox variable name must be non-empty")
            else ()
        | checkDups (s1 :: s2 :: rest) =
            if String.size s1 = 0 then
              MathError.raiseError (MathError.Domain, oper, "Cox variable name must be non-empty")
            else if s1 = s2 then
              MathError.raiseError (MathError.Domain, oper, "duplicate Cox variable name: " ^ s1)
            else checkDups (s2 :: rest)
    in
      checkDups sorted
    end

  (* Find 0-based index of primitive ray u in ordered ray list of toric variety x. *)
  fun rayIndexOpt (rays : IntInf.int vector list, u : IntInf.int vector) : int option =
    let
      fun go (_, []) = NONE
        | go (i, r :: rs) = if ivecEqual (r, u) then SOME i else go (i + 1, rs)
    in
      go (0, rays)
    end

  fun coneRayIndices (rays : IntInf.int vector list, c : C.t) : int list =
    ListSort.sort Int.compare
      (List.mapPartial (fn r => rayIndexOpt (rays, r)) (C.minimalRays c))

  (* ---- Construction and standard toric varieties ---- *)

  fun fromFan (f : C.fan, varNames : string vector) : toric_var =
    let
      val rs = C.fanRays f
      val () = validateVarNames ("ToricVar.fromFan", List.length rs, varNames)
    in
      {fan = f, rays = rs, varNames = varNames}
    end

  fun fromPolytope (p : P.t, varNames : string vector) : toric_var =
    if not (P.isFullDimensional p) then
      MathError.raiseError (MathError.Domain, "ToricVar.fromPolytope", "polytope must be full-dimensional")
    else
      let
        val f = P.normalFan p
        val rs = C.fanRays f
        val () = validateVarNames ("ToricVar.fromPolytope", List.length rs, varNames)
      in
        {fan = f, rays = rs, varNames = varNames}
      end

  fun fromFanoPolytope (p : P.t, varNames : string vector) : toric_var =
    let
      val oper = "ToricVar.fromFanoPolytope"
      val d = P.ambientDim p
      val () =
        if not (P.isFullDimensional p) then
          MathError.raiseError (MathError.Domain, oper, "Fano polytope must be full-dimensional")
        else if not (P.interiorContains (p, qvecZero d)) then
          MathError.raiseError (MathError.Domain, oper, "origin must lie in strict interior of Fano polytope")
        else ()
      val vVec = Vector.fromList (P.vertices p)
      val fcs = P.facets p
      val cones =
        List.map (fn fc =>
          C.fromRays (d, List.map (fn idx => Vector.sub (vVec, idx)) (#vertexIndices fc)))
          fcs
      val f = C.fan (d, cones)
      val rs = C.fanRays f
      val () = validateVarNames (oper, List.length rs, varNames)
    in
      {fan = f, rays = rs, varNames = varNames}
    end

  fun fromCone (c : C.t, varNames : string vector) : toric_var =
    if not (C.isPointed c) then
      MathError.raiseError (MathError.Domain, "ToricVar.fromCone", "affine toric cone must be pointed")
    else
      let
        val f = C.fan (C.ambientDim c, [c])
        val rs = C.fanRays f
        val () = validateVarNames ("ToricVar.fromCone", List.length rs, varNames)
      in
        {fan = f, rays = rs, varNames = varNames}
      end

  fun projectiveSpace (n : int) : toric_var =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "ToricVar.projectiveSpace", "dimension n must be >= 1")
    else
      let
        val e0 = Vector.tabulate (n, fn _ => zm1)
        val rayVec = Vector.tabulate (n + 1, fn i =>
          if i = 0 then e0
          else Vector.tabulate (n, fn j => if j = i - 1 then z1 else z0))
        val cones =
          List.tabulate (n + 1, fn omit =>
            let
              fun gather (i, acc) =
                if i > n then acc
                else if i = omit then gather (i + 1, acc)
                else gather (i + 1, Vector.sub (rayVec, i) :: acc)
            in
              C.fromIntRays (n, gather (0, []))
            end)
        val f = C.fan (n, cones)
        val rs = C.fanRays f
      in
        {fan = f, rays = rs, varNames = defaultVarNames (List.length rs)}
      end

  fun weightedProjectiveSpace (weights : int vector) : toric_var =
    let
      val oper = "ToricVar.weightedProjectiveSpace"
      val m = Vector.length weights
      val () =
        if m < 2 then
          MathError.raiseError (MathError.Domain, oper, "weighted projective space needs at least 2 weights")
        else if Vector.exists (fn w => w <= 0) weights then
          MathError.raiseError (MathError.Domain, oper, "all weights must be strictly positive")
        else ()
      val n = m - 1
      val wInf = Vector.map IntInf.fromInt weights
      val g = Vector.foldl (fn (x, acc) => R.gcd (acc, x)) z0 wInf
      val wRed = Vector.map (fn x => IntInf.quot (x, g)) wInf
      (* Exact sequence 0 -> Z --(wRed)--> Z^{n+1} --(P)--> N = Z^n -> 0.
         SNF of 1 x (n+1) matrix W gives W * V = [1, 0, ..., 0], so the last n columns of V
         form an (n+1) x n matrix P whose rows satisfy sum w_i v_i = 0 and span Z^n! *)
      val wMat = IntMat.fromRows (Vector.fromList [wRed])
      val {v = vMat, ...} = IntMat.snfWithTransforms wMat
      val rayVec =
        Vector.tabulate (m, fn i =>
          ivecPrimitive (Vector.tabulate (n, fn j => IntMat.sub (vMat, i, j + 1))))
      val cones =
        List.tabulate (m, fn omit =>
          let
            fun gather (i, acc) =
              if i >= m then acc
              else if i = omit then gather (i + 1, acc)
              else gather (i + 1, Vector.sub (rayVec, i) :: acc)
          in
            C.fromIntRays (n, gather (0, []))
          end)
      val f = C.fan (n, cones)
      val rs = C.fanRays f
    in
      {fan = f, rays = rs, varNames = defaultVarNames (List.length rs)}
    end

  fun hirzebruchSurface (r : int) : toric_var =
    if r < 0 then
      MathError.raiseError (MathError.Domain, "ToricVar.hirzebruchSurface", "Hirzebruch parameter r must be >= 0")
    else
      let
        val u0 = Vector.fromList [z1, z0]
        val u1 = Vector.fromList [z0, z1]
        val u2 = Vector.fromList [zm1, IntInf.fromInt r]
        val u3 = Vector.fromList [z0, zm1]
        val cones = [
          C.fromIntRays (2, [u0, u1]),
          C.fromIntRays (2, [u1, u2]),
          C.fromIntRays (2, [u2, u3]),
          C.fromIntRays (2, [u3, u0])
        ]
        val f = C.fan (2, cones)
        val rs = C.fanRays f
      in
        {fan = f, rays = rs, varNames = defaultVarNames (List.length rs)}
      end

  fun product (x1 : toric_var, x2 : toric_var) : toric_var =
    let
      val d1 = C.fanAmbientDim (#fan x1)
      val d2 = C.fanAmbientDim (#fan x2)
      val d = d1 + d2
      fun lift1 (u : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (d, fn i => if i < d1 then Vector.sub (u, i) else z0)
      fun lift2 (v : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (d, fn i => if i < d1 then z0 else Vector.sub (v, i - d1))
      val cs1 = C.fanMaximalCones (#fan x1)
      val cs2 = C.fanMaximalCones (#fan x2)
      val prodCones =
        List.concat
          (List.map (fn c1 =>
            let val r1 = List.map lift1 (C.minimalRays c1)
            in
              List.map (fn c2 =>
                let val r2 = List.map lift2 (C.minimalRays c2)
                in C.fromIntRays (d, r1 @ r2) end)
                cs2
            end)
            cs1)
      val f = C.fan (d, prodCones)
      val rs = C.fanRays f
      (* Assign collision-free Cox variable names preserving original names when disjoint. *)
      val names1 = Vector.foldr op :: [] (#varNames x1)
      val names2 = Vector.foldr op :: [] (#varNames x2)
      val hasCollision =
        List.exists (fn s1 => List.exists (fn s2 => s1 = s2) names2) names1
      fun nameForRay (r : IntInf.int vector) : string =
        let
          val firstPart = Vector.tabulate (d1, fn i => Vector.sub (r, i))
          val secondPart = Vector.tabulate (d2, fn i => Vector.sub (r, d1 + i))
        in
          if not (ivecIsZero firstPart) then
            (case rayIndexOpt (#rays x1, firstPart) of
               SOME idx =>
                 let val base = Vector.sub (#varNames x1, idx)
                 in if hasCollision then "x_" ^ base else base end
             | NONE => "x")
          else
            (case rayIndexOpt (#rays x2, secondPart) of
               SOME idx =>
                 let val base = Vector.sub (#varNames x2, idx)
                 in if hasCollision then "y_" ^ base else base end
             | NONE => "y")
        end
      val vNames = Vector.fromList (List.map nameForRay rs)
    in
      {fan = f, rays = rs, varNames = vNames}
    end

  fun fromPolytopeHook (hook : P.polytope_hook) (dim : int, id : int) : toric_var option =
    case P.fromHook hook (dim, id) of
      NONE => NONE
    | SOME p =>
        let
          val d = P.ambientDim p
          val () =
            if not (P.isFullDimensional p) orelse not (P.interiorContains (p, qvecZero d)) then
              MathError.raiseError
                (MathError.Domain, "ToricVar.fromPolytopeHook",
                 "polytope returned by hook is not a full-dimensional Fano polytope")
            else ()
          val vVec = Vector.fromList (P.vertices p)
          val cones =
            List.map (fn fc =>
              C.fromRays (d, List.map (fn idx => Vector.sub (vVec, idx)) (#vertexIndices fc)))
              (P.facets p)
          val f = C.fan (d, cones)
          val rs = C.fanRays f
        in
          SOME {fan = f, rays = rs, varNames = defaultVarNames (List.length rs)}
        end

  (* ---- Fan, Cox ring, and structural inspection ---- *)

  fun dimension (x : toric_var) : int = C.fanAmbientDim (#fan x)
  fun fan (x : toric_var) : C.fan = #fan x
  fun rays (x : toric_var) : IntInf.int vector list = #rays x
  fun maximalCones (x : toric_var) : C.t list = C.fanMaximalCones (#fan x)
  fun coxVarNames (x : toric_var) : string vector = #varNames x

  fun dualLattices (x : toric_var) : lattice_pair =
    let val d = dimension x
    in {dim = d, nName = "N = Z^" ^ Int.toString d, mName = "M = Z^" ^ Int.toString d} end

  fun isSmooth (x : toric_var) : bool = C.isSmoothFan (#fan x)
  fun isSimplicial (x : toric_var) : bool = C.isSimplicialFan (#fan x)
  fun isComplete (x : toric_var) : bool = C.isCompleteFan (#fan x)

  fun isAffine (x : toric_var) : bool =
    List.length (C.fanMaximalCones (#fan x)) = 1

  (* ---- Exact Linear Algebra for Cartier Data, Cl(X), and Pic(X) ---- *)

  (* Solve U_sigma * m = -a|_{sigma(1)} over Z or Q via SNF of U_sigma.
     Returns NONE if inconsistent over Q (not Q-Cartier),
     or SOME {index = min r >= 1 making r*m integral, mQ = one rational solution m_sigma in Q^d}. *)
  fun localCartierData (d : int, coneRays : IntInf.int vector list, negCoeffs : IntInf.int list)
      : {index : IntInf.int, mQ : R.t vector} option =
    let
      val k = List.length coneRays
    in
      if k = 0 then SOME {index = z1, mQ = qvecZero d}
      else if d = 0 then
        if List.all (fn c => IntInf.compare (c, z0) = EQUAL) negCoeffs then
          SOME {index = z1, mQ = qvecZero 0}
        else NONE
      else
        let
          val uMat = IntMat.fromRows (Vector.fromList coneRays)
          val {u = pMat, v = qMat, d = diag} = IntMat.snfWithTransforms uMat
          val bVec = Vector.fromList negCoeffs
          (* w = P * b *)
          val wVec = Vector.tabulate (k, fn i =>
            let
              fun sumRow (j, acc) =
                if j >= k then acc
                else sumRow (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (pMat, i, j), Vector.sub (bVec, j))))
            in
              sumRow (0, z0)
            end)
          val rank =
            Vector.foldl (fn (x, acc) => if IntInf.compare (x, z0) = EQUAL then acc else acc + 1) 0 diag
          fun checkZeroTail i =
            if i >= k then true
            else if IntInf.compare (Vector.sub (wVec, i), z0) <> EQUAL then false
            else checkZeroTail (i + 1)
        in
          if not (checkZeroTail rank) then NONE
          else
            let
              (* y_i = w_i / d_i for i < rank, 0 for i >= rank; m = Q * y. *)
              fun calcIndex (i, cur) =
                if i >= rank then cur
                else
                  let
                    val di = Vector.sub (diag, i)
                    val wi = Vector.sub (wVec, i)
                    val g = R.gcd (di, wi)
                    val q = IntInf.quot (di, g)
                  in
                    calcIndex (i + 1, R.lcm (cur, q))
                  end
              val locIdx = calcIndex (0, z1)
              val yVec = Vector.tabulate (d, fn i =>
                if i < rank then R.make (Vector.sub (wVec, i), Vector.sub (diag, i))
                else R.zero)
              val mQ = Vector.tabulate (d, fn i =>
                let
                  fun sumCol (j, acc) =
                    if j >= d then acc
                    else sumCol (j + 1, R.+ (acc, R.* (R.fromIntInf (IntMat.sub (qMat, i, j)), Vector.sub (yVec, j))))
                in
                  sumCol (0, R.zero)
                end)
            in
              SOME {index = locIdx, mQ = mQ}
            end
        end
    end

  (* Compute divisor class group Cl(X) = Z^r / im(M -> Z^r) along with canonical sign-normalized
     free grading rows and the exact projection/lift maps. *)
  type cl_decomp = {
    group : AbelianGroup.t,
    project : IntInf.int vector -> AbelianGroup.elt,
    lift : AbelianGroup.elt -> IntInf.int vector,
    freeSigns : IntInf.int vector,
    gradingMatrix : IntMat.t
  }

  fun computeClassDecomp (x : toric_var) : cl_decomp =
    let
      val rs = #rays x
      val r = List.length rs
      val d = dimension x
    in
      if r = 0 then
        let
          val g = AbelianGroup.freeAbelian 0
          val emptyElt = AbelianGroup.zero g
        in
          {
            group = g,
            project = fn _ => emptyElt,
            lift = fn _ => Vector.fromList [],
            freeSigns = Vector.fromList [],
            gradingMatrix = IntMat.zero (0, 0)
          }
        end
      else
        let
          val relRows =
            if d = 0 then Vector.fromList []
            else IntMat.toRows (IntMat.transpose (IntMat.fromRows (Vector.fromList rs)))
          val {group, project, lift} = AbelianGroup.fromRelations (r, relRows)
          val fRank = AbelianGroup.freeRank group
          val nInvs = List.length (AbelianGroup.invariants group)
          val totalGen = fRank + nInvs
          val colCoords =
            Vector.tabulate (r, fn j =>
              let
                val ej = Vector.tabulate (r, fn i => if i = j then z1 else z0)
              in
                AbelianGroup.toCoords (project ej)
              end)
          (* Choose +1/-1 sign for each free row so total sum (or first nonzero entry) is positive. *)
          val freeSigns =
            Vector.tabulate (fRank, fn row =>
              let
                val sumRow =
                  let
                    fun go (j, acc) =
                      if j >= r then acc
                      else go (j + 1, IntInf.+ (acc, Vector.sub (Vector.sub (colCoords, j), row)))
                  in go (0, z0) end
                fun firstNonZero j =
                  if j >= r then z1
                  else
                    let val v = Vector.sub (Vector.sub (colCoords, j), row)
                    in if IntInf.sign v <> 0 then (if IntInf.sign v < 0 then zm1 else z1) else firstNonZero (j + 1) end
              in
                if IntInf.sign sumRow > 0 then z1
                else if IntInf.sign sumRow < 0 then zm1
                else firstNonZero 0
              end)
          val gMat =
            if totalGen = 0 then IntMat.zero (0, r)
            else
              IntMat.tabulate (totalGen, r, fn (row, col) =>
                let val v = Vector.sub (Vector.sub (colCoords, col), row)
                in
                  if row < fRank then IntInf.* (Vector.sub (freeSigns, row), v)
                  else v
                end)
        in
          {
            group = group,
            project = project,
            lift = lift,
            freeSigns = freeSigns,
            gradingMatrix = gMat
          }
        end
    end

  (* Compute a Z-basis of torus-invariant Cartier divisors CDiv_T(X) <= Z^r by taking
     the integer kernel of {a_rho + <m_sigma, u_rho> = 0} and projecting onto the first r coords. *)
  fun cartierDivisorGenerators (x : toric_var) : IntInf.int vector list =
    let
      val rs = #rays x
      val r = List.length rs
      val d = dimension x
      val maxCones = maximalCones x
      val kCones = List.length maxCones
    in
      if r = 0 then []
      else if isSmooth x then
        List.tabulate (r, fn i => Vector.tabulate (r, fn j => if i = j then z1 else z0))
      else
        let
          val numVars = r + kCones * d
          val rayArr = Vector.fromList rs
          (* Build columns of A (each column is one equation a_rho + <m_sigma, u_rho> = 0). *)
          fun coneEqCols (cIdx : int, c : C.t) : IntInf.int vector list =
            let
              val rIdxs = coneRayIndices (rs, c)
              val offset = r + cIdx * d
            in
              List.map (fn rho =>
                let val u = Vector.sub (rayArr, rho)
                in
                  Vector.tabulate (numVars, fn v =>
                    if v = rho then z1
                    else if v >= offset andalso v < offset + d then Vector.sub (u, v - offset)
                    else z0)
                end)
                rIdxs
            end
          fun gatherCols (_, [], acc) = acc
            | gatherCols (cIdx, c :: cs, acc) = gatherCols (cIdx + 1, cs, coneEqCols (cIdx, c) @ acc)
          val eqCols = gatherCols (0, maxCones, [])
        in
          if List.null eqCols then
            List.tabulate (r, fn i => Vector.tabulate (r, fn j => if i = j then z1 else z0))
          else
            let
              val matA = IntMat.fromCols (Vector.fromList eqCols)
              val kerMat = IntMat.kerInt matA
              val nKer = IntMat.rows kerMat
            in
              List.tabulate (nKer, fn i =>
                Vector.tabulate (r, fn j => IntMat.sub (kerMat, i, j)))
            end
        end
    end

  fun picardInfo (x : toric_var) : picard_info =
    let
      val cl = computeClassDecomp x
      val clGrp = #group cl
      val clRank = AbelianGroup.freeRank clGrp
      val picGrp =
        if isSmooth x then clGrp
        else
          let
            val cartGens = cartierDivisorGenerators x
            val elts = List.map (#project cl) cartGens
            val {sub, ...} = AbelianGroup.subgroup (clGrp, elts)
          in
            sub
          end
      val picRank = AbelianGroup.freeRank picGrp
    in
      {
        classGroup = clGrp,
        picardGroup = picGrp,
        picardRank = picRank,
        classRank = clRank
      }
    end

  fun divisorClassGroup (x : toric_var) : AbelianGroup.t = #group (computeClassDecomp x)
  fun picardGroup (x : toric_var) : AbelianGroup.t = #picardGroup (picardInfo x)

  fun coxRing (x : toric_var) : cox_ring_data =
    let
      val cl = computeClassDecomp x
      val rs = #rays x
      val r = List.length rs
      val irrel =
        List.map (fn c =>
          let
            val inCone = coneRayIndices (rs, c)
            fun isIn i = List.exists (fn j => j = i) inCone
            fun collect (i, acc) =
              if i >= r then List.rev acc
              else if isIn i then collect (i + 1, acc)
              else collect (i + 1, i :: acc)
          in
            collect (0, [])
          end)
          (maximalCones x)
    in
      {
        ringSpec = {vars = #varNames x},
        gradingMatrix = #gradingMatrix cl,
        irrelevantIdealGens = irrel,
        divisorClassGroup = #group cl
      }
    end

  (* ---- Toric Weil and Cartier Divisors ---- *)

  fun zeroDivisor (x : toric_var) : toric_divisor =
    {variety = x, coeffs = ivecZero (List.length (#rays x))}

  fun rayDivisor (x : toric_var, idx : int) : toric_divisor =
    let
      val r = List.length (#rays x)
    in
      if idx < 0 orelse idx >= r then
        MathError.raiseError (MathError.Domain, "ToricVar.rayDivisor", "ray index out of range")
      else
        {variety = x, coeffs = Vector.tabulate (r, fn i => if i = idx then z1 else z0)}
    end

  fun divisorFromCoeffs (x : toric_var, cs : IntInf.int vector) : toric_divisor =
    let
      val r = List.length (#rays x)
    in
      if Vector.length cs <> r then
        MathError.raiseError
          (MathError.DimensionMismatch, "ToricVar.divisorFromCoeffs",
           "expected " ^ Int.toString r ^ " ray coefficients, got " ^ Int.toString (Vector.length cs))
      else
        {variety = x, coeffs = cs}
    end

  fun canonicalDivisor (x : toric_var) : toric_divisor =
    {variety = x, coeffs = Vector.tabulate (List.length (#rays x), fn _ => zm1)}

  fun anticanonicalDivisor (x : toric_var) : toric_divisor =
    {variety = x, coeffs = Vector.tabulate (List.length (#rays x), fn _ => z1)}

  fun divisorCoeffs (d : toric_divisor) : IntInf.int vector = #coeffs d
  fun varietyOfDivisor (d : toric_divisor) : toric_var = #variety d

  fun addDivisor (d1 : toric_divisor, d2 : toric_divisor) : toric_divisor =
    if not (sameVariety (#variety d1, #variety d2)) then
      MathError.raiseError (MathError.RingMismatch, "ToricVar.addDivisor", "divisors lie on different toric varieties")
    else
      {variety = #variety d1, coeffs = ivecAdd (#coeffs d1, #coeffs d2)}

  fun subDivisor (d1 : toric_divisor, d2 : toric_divisor) : toric_divisor =
    if not (sameVariety (#variety d1, #variety d2)) then
      MathError.raiseError (MathError.RingMismatch, "ToricVar.subDivisor", "divisors lie on different toric varieties")
    else
      {
        variety = #variety d1,
        coeffs = Vector.tabulate (Vector.length (#coeffs d1), fn i =>
          IntInf.- (Vector.sub (#coeffs d1, i), Vector.sub (#coeffs d2, i)))
      }

  fun scaleDivisor (k : IntInf.int, d : toric_divisor) : toric_divisor =
    {variety = #variety d, coeffs = Vector.map (fn c => IntInf.* (k, c)) (#coeffs d)}

  (* Compute global Cartier data across all maximal cones of varietyOfDivisor d. *)
  fun globalCartierData (d : toric_divisor) : {index : IntInf.int, coneData : (C.t * int list * R.t vector) list} option =
    let
      val x = #variety d
      val dimX = dimension x
      val rs = #rays x
      val rayVec = Vector.fromList rs
      val cs = #coeffs d
      fun go ([], curIdx, acc) = SOME {index = curIdx, coneData = List.rev acc}
        | go (c :: rest, curIdx, acc) =
            let
              val rIdxs = coneRayIndices (rs, c)
              val cRays = List.map (fn i => Vector.sub (rayVec, i)) rIdxs
              val negA = List.map (fn i => IntInf.~ (Vector.sub (cs, i))) rIdxs
            in
              case localCartierData (dimX, cRays, negA) of
                NONE => NONE
              | SOME {index = locIdx, mQ} =>
                  go (rest, R.lcm (curIdx, locIdx), (c, rIdxs, mQ) :: acc)
            end
    in
      go (maximalCones x, z1, [])
    end

  fun cartierIndex (d : toric_divisor) : IntInf.int option =
    Option.map #index (globalCartierData d)

  fun isQCartier (d : toric_divisor) : bool = Option.isSome (cartierIndex d)

  fun isCartier (d : toric_divisor) : bool =
    case cartierIndex d of
      SOME r => IntInf.compare (r, z1) = EQUAL
    | NONE => false

  fun isGorenstein (x : toric_var) : bool = isCartier (canonicalDivisor x)

  fun isEffective (d : toric_divisor) : bool =
    Vector.all (fn c => IntInf.sign c >= 0) (#coeffs d)

  fun isLinearlyEquivalent (d1 : toric_divisor, d2 : toric_divisor) : IntInf.int vector option =
    if not (sameVariety (#variety d1, #variety d2)) then
      MathError.raiseError
        (MathError.RingMismatch, "ToricVar.isLinearlyEquivalent",
         "divisors lie on different toric varieties")
    else
      let
        val x = #variety d1
        val dimX = dimension x
        val rs = #rays x
        val diff = Vector.tabulate (Vector.length (#coeffs d1), fn i =>
          IntInf.- (Vector.sub (#coeffs d1, i), Vector.sub (#coeffs d2, i)))
        (* Want m in Z^d with <m, u_i> = diff[i], i.e. localCartierData with rhs = diff. *)
        val negDiff = List.tabulate (Vector.length diff, fn i => Vector.sub (diff, i))
      in
        case localCartierData (dimX, rs, negDiff) of
          NONE => NONE
        | SOME {index, mQ} =>
            if IntInf.compare (index, z1) = EQUAL then
              SOME (Vector.map R.num mQ)
            else NONE
      end

  fun checkConvexity (strict : bool, bdg : budget, oper : string, d : toric_divisor) : bool =
    let
      val () = SchemeBudget.validate (bdg, oper)
      val x = #variety d
      val rs = #rays x
      val r = List.length rs
      val rayVec = Vector.fromList rs
      val cs = #coeffs d
    in
      case globalCartierData d of
        NONE => false
      | SOME {coneData, ...} =>
          List.all (fn (_, rIdxs, mQ) =>
            let
              fun inCone idx = List.exists (fn j => j = idx) rIdxs
              fun checkRay i =
                if i >= r then true
                else
                  let
                    val lhs = qvecDotInt (mQ, Vector.sub (rayVec, i))
                    val rhs = R.fromIntInf (IntInf.~ (Vector.sub (cs, i)))
                    val cmp = R.compare (lhs, rhs)
                    val ok =
                      if inCone i then cmp = EQUAL
                      else if strict then cmp = GREATER
                      else cmp <> LESS
                  in
                    ok andalso checkRay (i + 1)
                  end
            in
              checkRay 0
            end)
            coneData
    end

  fun isNef (bdg : budget) (d : toric_divisor) : bool =
    checkConvexity (false, bdg, "ToricVar.isNef", d)

  fun isAmple (bdg : budget) (d : toric_divisor) : bool =
    checkConvexity (true, bdg, "ToricVar.isAmple", d)

  (* ---- Section Polytope, Riemann-Roch Basis, Self-Intersection, Projective/Fano ---- *)

  fun sectionPolytope (bdg : budget) (d : toric_divisor) : P.t =
    let
      val oper = "ToricVar.sectionPolytope"
      val () = SchemeBudget.validate (bdg, oper)
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val x = #variety d
      val dimX = dimension x
      val rs = #rays x
      val cs = #coeffs d
      val ineqs =
        List.tabulate (List.length rs, fn i =>
          {normal = qvecFromInt (List.nth (rs, i)), bound = R.fromIntInf (IntInf.~ (Vector.sub (cs, i)))})
    in
      P.fromHalfspacesWithBudget pbdg {ambientDim = dimX, inequalities = ineqs, equations = []}
    end

  fun riemannRochBasis (bdg : budget) (d : toric_divisor) : IntInf.int vector list =
    let
      val oper = "ToricVar.riemannRochBasis"
      val () = SchemeBudget.validate (bdg, oper)
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val poly = sectionPolytope bdg d
      val pts = P.pointsWithBudget pbdg poly
      val () = SchemeBudget.checkPoints (bdg, oper, List.length pts)
    in
      pts
    end

  fun riemannRochDim (bdg : budget) (d : toric_divisor) : int =
    List.length (riemannRochBasis bdg d)

  fun selfIntersection (bdg : budget) (d : toric_divisor) : R.t =
    let
      val oper = "ToricVar.selfIntersection"
      val () = SchemeBudget.validate (bdg, oper)
      val x = #variety d
    in
      if not (isComplete x) then
        MathError.raiseError (MathError.Domain, oper, "selfIntersection requires a complete toric variety")
      else if not (isNef bdg d) then
        MathError.raiseError (MathError.Domain, oper, "selfIntersection requires a nef Q-Cartier divisor")
      else
        let
          val poly = sectionPolytope bdg d
        in
          if P.isEmpty poly orelse not (P.isFullDimensional poly) then R.zero
          else P.normalizedVolume poly
        end
    end

  fun isProjective (bdg : budget) (x : toric_var) : bool =
    let
      val oper = "ToricVar.isProjective"
      val () = SchemeBudget.validate (bdg, oper)
    in
      if not (isComplete x) then false
      else
        let
          val d = dimension x
          val rs = #rays x
          val r = List.length rs
          val maxCones = maximalCones x
          val k = List.length maxCones
        in
          if d = 0 then true
          else
            (* Variables: [eps, a_0..a_{r-1}, m_{0,0}..m_{k-1,d-1}]
               Maximize eps subject to:
                 0 <= eps <= 1
                 a_0 = 0 (normalize scale/shift)
                 <m_sigma, u_rho> + a_rho = 0  for rho in sigma(1)
                 <m_sigma, u_rho> + a_rho - eps >= 0  for rho not in sigma(1)
               Strictly convex support function exists iff optimal eps > 0. *)
            let
              val nVars = 1 + r + k * d
              val rayVec = Vector.fromList rs
              val lp0 = LpBridge.createUnbounded nVars
              val lp1 = LpBridge.setLowerBound (lp0, 0, SOME R.zero)
              val lp2 = LpBridge.setUpperBound (lp1, 0, SOME R.one)
              val obj = Vector.tabulate (nVars, fn i => if i = 0 then R.one else R.zero)
              val lp3 = LpBridge.setObjective (lp2, obj)
              fun addConeConstraints (cIdx, [], lpAcc) = lpAcc
                | addConeConstraints (cIdx, c :: cs, lpAcc) =
                    let
                      val rIdxs = coneRayIndices (rs, c)
                      fun inCone idx = List.exists (fn j => j = idx) rIdxs
                      val mOff = 1 + r + cIdx * d
                      fun loopRay (rho, lpCur) =
                        if rho >= r then lpCur
                        else
                          let
                            val u = Vector.sub (rayVec, rho)
                            val isIn = inCone rho
                            val row = Vector.tabulate (nVars, fn v =>
                              if v = 0 then (if isIn then R.zero else R.~ R.one)
                              else if v = 1 + rho then R.one
                              else if v >= mOff andalso v < mOff + d then R.fromIntInf (Vector.sub (u, v - mOff))
                              else R.zero)
                            val rel = if isIn then LpBridge.Eq else LpBridge.Ge
                          in
                            loopRay (rho + 1, LpBridge.addConstraint (lpCur, row, rel, R.zero))
                          end
                    in
                      addConeConstraints (cIdx + 1, cs, loopRay (0, lpAcc))
                    end
              val lpFull = addConeConstraints (0, maxCones, lp3)
              val pbdg = SchemeBudget.toPolytopeBudget bdg
              val sol = LpBridge.maximalSolutionWithBudget pbdg lpFull
            in
              case (#status sol, #objective sol) of
                (LpBridge.Optimal, SOME optVal) => R.sign optVal > 0
              | _ => false
            end
        end
    end

  fun isFano (bdg : budget) (x : toric_var) : bool =
    let
      val () = SchemeBudget.validate (bdg, "ToricVar.isFano")
    in
      isComplete x andalso isAmple bdg (anticanonicalDivisor x)
    end

  fun isWeakFano (bdg : budget) (x : toric_var) : bool =
    let
      val () = SchemeBudget.validate (bdg, "ToricVar.isWeakFano")
      val antiK = anticanonicalDivisor x
    in
      isComplete x
      andalso isNef bdg antiK
      andalso R.sign (selfIntersection bdg antiK) > 0
    end

  (* ---- Topology: Euler characteristic and Betti numbers ---- *)

  fun eulerCharacteristic (x : toric_var) : int =
    if not (isComplete x) then
      MathError.raiseError
        (MathError.Domain, "ToricVar.eulerCharacteristic",
         "Euler characteristic requires a complete toric variety")
    else
      List.length (maximalCones x)

  fun binomial (n : int, k : int) : int =
    if k < 0 orelse k > n then 0
    else if k = 0 orelse k = n then 1
    else
      let
        val kk = Int.min (k, n - k)
        fun go (i, acc) =
          if i > kk then acc
          else go (i + 1, (acc * (n - kk + i)) div i)
      in
        go (1, 1)
      end

  fun bettiNumbers (x : toric_var) : int list =
    let
      val oper = "ToricVar.bettiNumbers"
      val () =
        if not (isComplete x) orelse not (isSimplicial x) then
          MathError.raiseError
            (MathError.Domain, oper, "Betti numbers require a complete simplicial toric variety")
        else ()
      val d = dimension x
      val f = #fan x
      val fVec = Vector.tabulate (d + 1, fn j => List.length (C.fanConesOfDim (f, j)))
      fun betti2k (k : int) : int =
        let
          fun go (i, acc) =
            if i > d then acc
            else
              let
                val term = binomial (i, k) * Vector.sub (fVec, d - i)
                val signed = if (i - k) mod 2 = 0 then term else ~term
              in
                go (i + 1, acc + signed)
              end
        in
          go (k, 0)
        end
    in
      List.tabulate (d + 1, betti2k)
    end

  (* ---- Effective, Nef, and Mori Cones ---- *)

  fun effectiveCone (bdg : budget) (x : toric_var) : C.t =
    let
      val oper = "ToricVar.effectiveCone"
      val () = SchemeBudget.validate (bdg, oper)
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val cl = computeClassDecomp x
      val fRank = AbelianGroup.freeRank (#group cl)
      val r = List.length (#rays x)
    in
      if fRank = 0 orelse r = 0 then C.zero fRank
      else
        let
          val gMat = #gradingMatrix cl
          val cols =
            List.tabulate (r, fn col =>
              Vector.tabulate (fRank, fn row => R.fromIntInf (IntMat.sub (gMat, row, col))))
        in
          C.fromRaysWithBudget pbdg (fRank, cols)
        end
    end

  (* Construct a Q-basis b_0..b_{rho-1} in Q^r of Pic(X) (x) Q lifted into V_Cart <= Q^r.
     When simplicial, this uses the exact same canonical free coordinates as effectiveCone! *)
  fun picardLiftBasis (x : toric_var) : int * R.t vector list =
    let
      val cl = computeClassDecomp x
      val clGrp = #group cl
      val clRank = AbelianGroup.freeRank clGrp
      val nInvs = List.length (AbelianGroup.invariants clGrp)
      val r = List.length (#rays x)
    in
      if r = 0 orelse clRank = 0 then (0, [])
      else if isSimplicial x then
        (* Lift each sign-normalized free generator of Cl(X) directly to Z^r. *)
        let
          val freeSigns = #freeSigns cl
          val basis =
            List.tabulate (clRank, fn j =>
              let
                val s = Vector.sub (freeSigns, j)
                val coords = Vector.tabulate (clRank + nInvs, fn i => if i = j then s else z0)
                val elt = AbelianGroup.fromCoords (clGrp, coords)
                val lifted = (#lift cl) elt
              in
                qvecFromInt lifted
              end)
        in
          (clRank, basis)
        end
      else
        (* Non-simplicial: take Cartier divisor generators in Z^r, project their free classes
           into Cl(X) (x) Q, extract a maximal linearly independent subset via RatMat.echelonForm. *)
        let
          val cartGens = cartierDivisorGenerators x
          val gMat = #gradingMatrix cl
          val pairs =
            List.map (fn a =>
              let
                val cls = Vector.tabulate (clRank, fn row =>
                  let
                    fun sumCol (col, acc) =
                      if col >= r then acc
                      else sumCol (col + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (gMat, row, col), Vector.sub (a, col))))
                  in
                    R.fromIntInf (sumCol (0, z0))
                  end)
              in
                (cls, qvecFromInt a)
              end)
              cartGens
          (* Filter to linearly independent classes in Q^{clRank}. *)
          fun selectIndep ([], chosenCls, chosenLifts) = (List.length chosenLifts, List.rev chosenLifts)
            | selectIndep ((cls, liftA) :: rest, chosenCls, chosenLifts) =
                if Vector.all R.isZero cls then selectIndep (rest, chosenCls, chosenLifts)
                else
                  let
                    val curRank = List.length chosenCls
                    val testMat = RatMat.fromRows (Vector.fromList (cls :: chosenCls))
                  in
                    if RatMat.rank testMat > curRank then
                      selectIndep (rest, cls :: chosenCls, liftA :: chosenLifts)
                    else
                      selectIndep (rest, chosenCls, chosenLifts)
                  end
        in
          selectIndep (pairs, [], [])
        end
    end

  (* Solve U_sigma * m = -a_Q|_{sigma(1)} over Q for a rational Cartier divisor vector a_Q in Q^r. *)
  fun solveLocalCartierQ (d : int, coneRays : IntInf.int vector list, negCoeffsQ : R.t list) : R.t vector =
    let
      val k = List.length coneRays
    in
      if k = 0 orelse d = 0 then qvecZero d
      else
        let
          (* Clear denominators of negCoeffsQ and reuse localCartierData via exact scaling. *)
          val denom = List.foldl (fn (q, acc) => R.lcm (acc, R.den q)) z1 negCoeffsQ
          val scaledInt = List.map (fn q => IntInf.* (R.num q, IntInf.quot (denom, R.den q))) negCoeffsQ
        in
          case localCartierData (d, coneRays, scaledInt) of
            SOME {mQ, ...} =>
              let val invDen = R.make (z1, denom)
              in Vector.map (fn q => R.* (q, invDen)) mQ end
          | NONE =>
              MathError.raiseError
                (MathError.Domain, "ToricVar.nefCone", "internal error: Cartier basis failed local solve")
        end
    end

  fun nefCone (bdg : budget) (x : toric_var) : C.t =
    let
      val oper = "ToricVar.nefCone"
      val () = SchemeBudget.validate (bdg, oper)
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val (rho, basis) = picardLiftBasis x
    in
      if rho = 0 then C.zero 0
      else
        let
          val d = dimension x
          val rs = #rays x
          val r = List.length rs
          val rayVec = Vector.fromList rs
          val basisVec = Vector.fromList basis
          val maxCones = maximalCones x
          (* For each maximal cone sigma and each basis divisor b_j, compute m_sigma^{(j)}.
             Then each ray i not in sigma(1) gives inequality sum_j c_j (<m_sigma^{(j)}, u_i> + (b_j)_i) >= 0. *)
          fun coneInequalities (c : C.t) : R.t vector list =
            let
              val rIdxs = coneRayIndices (rs, c)
              val cRays = List.map (fn i => Vector.sub (rayVec, i)) rIdxs
              fun inCone idx = List.exists (fn j => j = idx) rIdxs
              val mBasis =
                Vector.tabulate (rho, fn j =>
                  let
                    val bj = Vector.sub (basisVec, j)
                    val negA = List.map (fn i => R.~ (Vector.sub (bj, i))) rIdxs
                  in
                    solveLocalCartierQ (d, cRays, negA)
                  end)
              fun gatherRays (i, acc) =
                if i >= r then acc
                else if inCone i then gatherRays (i + 1, acc)
                else
                  let
                    val ui = Vector.sub (rayVec, i)
                    val normal =
                      Vector.tabulate (rho, fn j =>
                        R.+ (qvecDotInt (Vector.sub (mBasis, j), ui), Vector.sub (Vector.sub (basisVec, j), i)))
                  in
                    gatherRays (i + 1, normal :: acc)
                  end
            in
              gatherRays (0, [])
            end
          val allIneqs = List.concat (List.map coneInequalities maxCones)
        in
          C.fromInequalitiesWithBudget pbdg (rho, allIneqs)
        end
    end

  fun moriCone (bdg : budget) (x : toric_var) : C.t =
    let
      val () = SchemeBudget.validate (bdg, "ToricVar.moriCone")
    in
      C.dual (nefCone bdg x)
    end

  (* ---- Toric Morphisms ---- *)

  fun toricMap (src : toric_var, dst : toric_var, latMat : IntMat.t) : toric_map =
    let
      val oper = "ToricVar.toricMap"
      val d1 = dimension src
      val d2 = dimension dst
      val () =
        if IntMat.rows latMat <> d1 orelse IntMat.cols latMat <> d2 then
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "lattice map matrix must be " ^ Int.toString d1 ^ "x" ^ Int.toString d2)
        else ()
      val dstCones = maximalCones dst
      fun coneCompatible (sigma : C.t) : bool =
        let
          val imgRays = List.map (fn r => qvecFromInt (rowMulMat (r, latMat))) (C.minimalRays sigma)
        in
          List.exists (fn tau => List.all (fn ir => C.contains (tau, ir)) imgRays) dstCones
        end
      val () =
        if not (List.all coneCompatible (maximalCones src)) then
          MathError.raiseError (MathError.Domain, oper, "lattice homomorphism is not compatible with fans")
        else ()
    in
      {source = src, target = dst, matrix = latMat}
    end

  fun mapSource (phi : toric_map) : toric_var = #source phi
  fun mapTarget (phi : toric_map) : toric_var = #target phi
  fun mapMatrix (phi : toric_map) : IntMat.t = #matrix phi

  fun composeToricMap (phi : toric_map, psi : toric_map) : toric_map =
    if not (sameVariety (#target phi, #source psi)) then
      MathError.raiseError
        (MathError.Domain, "ToricVar.composeToricMap",
         "target of first toric map does not match source of second")
    else
      toricMap (#source phi, #target psi, IntMat.mul (#matrix phi, #matrix psi))

  fun isBirationalMap (phi : toric_map) : bool =
    let
      val m = #matrix phi
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      r = c andalso (r = 0 orelse IntInf.compare (IntInf.abs (IntMat.det m), z1) = EQUAL)
    end

  (* Preimage cone phi^{-1}(tau) = {v in Q^{d1} : v * M in tau}. *)
  fun preimageCone (d1 : int, m : IntMat.t, tau : C.t) : C.t =
    let
      val d2 = C.ambientDim tau
      (* (v * M) . a = v . (M * a) *)
      fun pullVec (a : IntInf.int vector) : R.t vector =
        Vector.tabulate (d1, fn i =>
          let
            fun go (j, acc) =
              if j >= d2 then acc
              else go (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), Vector.sub (a, j))))
          in
            R.fromIntInf (go (0, z0))
          end)
      val ineqs = List.map pullVec (C.minimalInequalities tau)
      val eqs = List.map pullVec (C.equations tau)
    in
      C.fromHalfspaces {ambientDim = d1, inequalities = ineqs, equations = eqs}
    end

  fun coneCompare (c1 : C.t, c2 : C.t) : order =
    let
      fun listCmp ([], []) = EQUAL
        | listCmp ([], _ :: _) = LESS
        | listCmp (_ :: _, []) = GREATER
        | listCmp (x :: xs, y :: ys) =
            case ivecCompare (x, y) of
              EQUAL => listCmp (xs, ys)
            | ord => ord
    in
      case Int.compare (C.ambientDim c1, C.ambientDim c2) of
        EQUAL =>
          (case listCmp (C.minimalRays c1, C.minimalRays c2) of
             EQUAL => listCmp (C.lineality c1, C.lineality c2)
           | ord => ord)
      | ord => ord
    end

  fun isProperMap (phi : toric_map) : bool =
    let
      val src = #source phi
      val dst = #target phi
    in
      if isComplete src then true
      else if isComplete dst then false
      else
        let
          val d1 = dimension src
          val m = #matrix phi
          val srcCones = maximalCones src
          (* Check for every maximal cone tau of dst that preimage P_tau is covered by srcCones cap P_tau. *)
          fun coversTau (tau : C.t) : bool =
            let
              val pTau = preimageCone (d1, m, tau)
              val k = C.dimension pTau
            in
              if k = 0 then not (List.null srcCones)
              else
                let
                  val pieces =
                    List.filter (fn sc => C.dimension sc = k)
                      (List.map (fn sc => C.intersection (sc, pTau)) srcCones)
                in
                  if List.null pieces then false
                  else
                    let
                      val pIneqs = C.minimalInequalities pTau
                      fun onBoundary (w : C.t) : bool =
                        List.exists (fn a =>
                          List.all (fn r => IntInf.compare (ivecDot (a, r), z0) = EQUAL) (C.minimalRays w)
                          andalso List.all (fn l => IntInf.compare (ivecDot (a, l), z0) = EQUAL) (C.lineality w))
                          pIneqs
                      fun wallsOf (sc : C.t) : C.t list =
                        let
                          val rVec = Vector.fromList (C.minimalRays sc)
                        in
                          List.map (fn fc =>
                            C.fromIntRays (d1, List.map (fn i => Vector.sub (rVec, i)) (#rayIndices fc)))
                            (C.faces (sc, k - 1))
                        end
                      val interiorWalls =
                        ListSort.sort coneCompare
                          (List.filter (fn w => not (onBoundary w))
                            (List.concat (List.map wallsOf pieces)))
                      fun checkPairs [] = true
                        | checkPairs [_] = false
                        | checkPairs (w1 :: w2 :: rest) =
                            if w1 = w2 then
                              (case rest of
                                 w3 :: _ => if w2 = w3 then false else checkPairs rest
                               | [] => true)
                            else false
                    in
                      checkPairs interiorWalls
                    end
                end
            end
        in
          List.all coversTau (maximalCones dst)
        end
    end

  fun pullbackDivisor (phi : toric_map, d : toric_divisor) : toric_divisor =
    let
      val oper = "ToricVar.pullbackDivisor"
      val dst = #target phi
      val src = #source phi
      val () =
        if not (sameVariety (#variety d, dst)) then
          MathError.raiseError (MathError.Domain, oper, "divisor does not lie on target of toric map")
        else ()
    in
      case globalCartierData d of
        NONE => MathError.raiseError (MathError.Domain, oper, "pullbackDivisor requires a Cartier divisor")
      | SOME {index, coneData} =>
          if IntInf.compare (index, z1) <> EQUAL then
            MathError.raiseError (MathError.Domain, oper, "pullbackDivisor requires a Cartier divisor")
          else
            let
              val m = #matrix phi
              val intConeData = List.map (fn (tau, _, mQ) => (tau, Vector.map R.num mQ)) coneData
              fun pullCoeff (v : IntInf.int vector) : IntInf.int =
                let
                  val img = rowMulMat (v, m)
                  val qImg = qvecFromInt img
                in
                  case List.find (fn (tau, _) => C.contains (tau, qImg)) intConeData of
                    SOME (_, mInt) => IntInf.~ (ivecDot (mInt, img))
                  | NONE => MathError.raiseError (MathError.Domain, oper, "internal fan compatibility failure")
                end
              val pulledCoeffs = Vector.fromList (List.map pullCoeff (#rays src))
            in
              {variety = src, coeffs = pulledCoeffs}
            end
    end

  (* ---- Blowups and Smooth Toric Resolutions ---- *)

  fun assignBlowupNames (oldX : toric_var, newRays : IntInf.int vector list) : string vector =
    let
      val oldRays = #rays oldX
      val oldNames = #varNames oldX
      val existing = Vector.foldr op :: [] oldNames
      fun freshName (k : int, used : string list) : string * int =
        let val cand = "e" ^ Int.toString k
        in
          if List.exists (fn s => s = cand) used then freshName (k + 1, used)
          else (cand, k + 1)
        end
      fun assign ([], _, _, acc) = Vector.fromList (List.rev acc)
        | assign (r :: rs, nextK, used, acc) =
            (case rayIndexOpt (oldRays, r) of
               SOME idx => assign (rs, nextK, used, Vector.sub (oldNames, idx) :: acc)
             | NONE =>
                 let val (nm, nextK') = freshName (nextK, used)
                 in assign (rs, nextK', nm :: used, nm :: acc) end)
    in
      assign (newRays, 0, existing, [])
    end

  fun blowupRay (bdg : budget) (x : toric_var, ray : IntInf.int vector) : toric_var * toric_map =
    let
      val oper = "ToricVar.blowupRay"
      val () = SchemeBudget.validate (bdg, oper)
      val d = dimension x
      val () =
        if Vector.length ray <> d then
          MathError.raiseError (MathError.DimensionMismatch, oper, "blowup ray dimension mismatch")
        else ()
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val f' = C.starSubdivisionWithBudget pbdg (#fan x, ray)
      val () = SchemeBudget.checkFanCones (bdg, oper, List.length (C.fanMaximalCones f'))
      val newRays = C.fanRays f'
      val newNames = assignBlowupNames (x, newRays)
      val x' = {fan = f', rays = newRays, varNames = newNames}
      val pi = toricMap (x', x, IntMat.identity d)
    in
      (x', pi)
    end

  (* Cone multiplicity (lattice index of ray sublattice in span(sigma) cap Z^d) for simplicial cone. *)
  fun simplicialMultiplicity (c : C.t) : IntInf.int =
    case C.minimalRays c of
      [] => z1
    | rs =>
        let val divs = IntMat.elementaryDivisors (IntMat.fromRows (Vector.fromList rs))
        in List.foldl IntInf.* z1 divs end

  (* Find a primitive lattice vector in the semi-open fundamental parallelepiped of non-smooth
     simplicial cone c (guaranteed nonempty by CLS Lemma 11.1.8 via Hilbert basis). *)
  fun pickParallelepipedRay (pbdg : PolytopeBudget.t, c : C.t) : IntInf.int vector =
    let
      val rs = C.minimalRays c
      val hb = C.hilbertBasisWithBudget pbdg c
      val interior = List.filter (fn h => not (List.exists (fn r => ivecEqual (r, h)) rs)) hb
    in
      case interior of
        [] => MathError.raiseError (MathError.Domain, "ToricVar.resolution", "internal error: non-smooth cone had trivial Hilbert basis")
      | h :: hs =>
          (* Prefer element with smallest L1 norm to keep coordinates compact. *)
          let
            fun l1 v = Vector.foldl (fn (a, acc) => IntInf.+ (acc, IntInf.abs a)) z0 v
            fun best (cur, curN, []) = cur
              | best (cur, curN, y :: ys) =
                  let val yn = l1 y
                  in if IntInf.< (yn, curN) then best (y, yn, ys) else best (cur, curN, ys) end
          in
            best (h, l1 h, hs)
          end
    end

  fun resolution (bdg : budget) (x : toric_var) : toric_var * toric_map =
    let
      val oper = "ToricVar.resolution"
      val () = SchemeBudget.validate (bdg, oper)
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val d = dimension x
      (* Stage 1: Make fan simplicial by pulling star subdivisions along existing rays of non-simplicial cones. *)
      fun makeSimplicial (f : C.fan, step : int) : C.fan * int =
        let
          val cones = C.fanMaximalCones f
          val () = SchemeBudget.checkFanCones (bdg, oper, List.length cones)
        in
          case List.find (fn c => not (C.isSimplicial c)) cones of
            NONE => (f, step)
          | SOME c =>
              let
                val () = SchemeBudget.checkBlowupSteps (bdg, oper, step + 1)
                val ray = List.hd (C.minimalRays c)
                val f' = C.starSubdivisionWithBudget pbdg (f, ray)
              in
                makeSimplicial (f', step + 1)
              end
        end
      (* Stage 2: Resolve all non-smooth simplicial cones by subdividing along fundamental-parallelepiped rays,
         strictly decreasing the lexicographic multiset of cone multiplicities (CLS Theorem 11.1.9). *)
      fun makeSmooth (f : C.fan, step : int) : C.fan =
        let
          val cones = C.fanMaximalCones f
          val () = SchemeBudget.checkFanCones (bdg, oper, List.length cones)
          fun worstCone ([], bestOpt) = bestOpt
            | worstCone (c :: cs, bestOpt) =
                if C.isSmooth c then worstCone (cs, bestOpt)
                else
                  let val mult = simplicialMultiplicity c
                  in
                    case bestOpt of
                      NONE => worstCone (cs, SOME (c, mult))
                    | SOME (_, bestM) =>
                        if IntInf.> (mult, bestM) then worstCone (cs, SOME (c, mult))
                        else worstCone (cs, bestOpt)
                  end
        in
          case worstCone (cones, NONE) of
            NONE => f
          | SOME (c, _) =>
              let
                val () = SchemeBudget.checkBlowupSteps (bdg, oper, step + 1)
                val w = pickParallelepipedRay (pbdg, c)
                val f' = C.starSubdivisionWithBudget pbdg (f, w)
              in
                makeSmooth (f', step + 1)
              end
        end
      val (fSimp, step1) = makeSimplicial (#fan x, 0)
      val fSmooth = makeSmooth (fSimp, step1)
      val newRays = C.fanRays fSmooth
      val newNames = assignBlowupNames (x, newRays)
      val x' = {fan = fSmooth, rays = newRays, varNames = newNames}
      val pi = toricMap (x', x, IntMat.identity d)
    in
      (x', pi)
    end

  (* ---- Projective Toric Embedding (`toProjectiveScheme`) ---- *)

  fun toProjectiveScheme (bdg : budget) (fctx : 'a RingCtx.field_ctx) (d : toric_divisor)
      : ('a scheme, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val oper = "ToricVar.toProjectiveScheme"
      val () = SchemeBudget.validate (bdg, oper)
      val x = #variety d
      val dimX = dimension x
      val () =
        if not (isComplete x) then
          MathError.raiseError (MathError.Domain, oper, "toProjectiveScheme requires a complete toric variety")
        else if not (isCartier d) then
          MathError.raiseError (MathError.Domain, oper, "toProjectiveScheme requires a Cartier divisor")
        else if not (isAmple bdg d) then
          MathError.raiseError (MathError.Domain, oper, "toProjectiveScheme requires an ample divisor")
        else ()
      val pbdg = SchemeBudget.toPolytopeBudget bdg
      val pts = riemannRochBasis bdg d
      val s = List.length pts
      val () =
        if s < 2 then
          MathError.raiseError (MathError.Domain, oper, "very ample divisor must have at least 2 global sections")
        else ()
      (* Exact very ampleness check (CLS Theorem 2.2.12): for every maximal cone sigma with vertex m_sigma,
         every minimal Hilbert basis element h of sigma^v must satisfy m_sigma + h in P_D cap M. *)
      fun hasPoint (pt : IntInf.int vector) : bool =
        List.exists (fn q => ivecEqual (pt, q)) pts
      val coneData =
        case globalCartierData d of
          SOME {coneData, ...} => coneData
        | NONE => MathError.raiseError (MathError.Domain, oper, "divisor is not Cartier")
      val isVeryAmple =
        List.all (fn (sigma, _, mQ) =>
          let
            val mSigma = Vector.map R.num mQ
            val hb = C.hilbertBasisWithBudget pbdg (C.dual sigma)
          in
            List.all (fn h => hasPoint (ivecAdd (mSigma, h))) hb
          end)
          coneData
      val () =
        if not isVeryAmple then
          MathError.raiseError (MathError.Domain, oper, "divisor is ample but not very ample")
        else ()
      val rctx = #ring fctx
      val oneF = #one rctx
      val negOneF = #neg rctx oneF
      val zVars = Vector.tabulate (s, fn i => "z" ^ Int.toString i)
      val spec : MPoly.ring_spec = {vars = zVars}
      val ring : GroebnerCtx.ring = {spec = spec, order = GroebnerCtx.GrevLex}
      val gbdg = SchemeBudget.toGroebnerBudget bdg
      (* Affine relations among {(1, m_0), ..., (1, m_{s-1})} in Z^{d+1}. *)
      val homogMat =
        IntMat.fromRows
          (Vector.fromList
            (List.map (fn pt =>
              Vector.tabulate (dimX + 1, fn i => if i = 0 then z1 else Vector.sub (pt, i - 1)))
              pts))
      val kerMat = IntMat.kerInt homogMat
      val nRel = IntMat.rows kerMat
      fun binomialFromRow (rowIdx : int) : 'a GroebnerCtx.poly =
        let
          val posExp = Vector.tabulate (s, fn j =>
            let val v = IntMat.sub (kerMat, rowIdx, j)
            in if IntInf.sign v > 0 then IntInf.toInt v else 0 end)
          val negExp = Vector.tabulate (s, fn j =>
            let val v = IntMat.sub (kerMat, rowIdx, j)
            in if IntInf.sign v < 0 then IntInf.toInt (IntInf.~ v) else 0 end)
        in
          GroebnerCtx.fromTerms rctx (ring, [(oneF, posExp), (negOneF, negExp)])
        end
      val initGens = List.tabulate (nRel, binomialFromRow)
    in
      if List.null initGens then
        MathError.Decided (Scheme.ambientAsScheme (Scheme.projectiveSpace (fctx, zVars)))
      else
        let
          (* Saturate I by each variable z_i using auxiliary elimination variable t:
             I : z_i^inf = (I + <t * z_i - 1>) cap K[z_0..z_{s-1}]. *)
          val auxVars = Vector.tabulate (s + 1, fn i => if i = 0 then "_t" else Vector.sub (zVars, i - 1))
          val auxSpec : MPoly.ring_spec = {vars = auxVars}
          val auxRing : GroebnerCtx.ring = {
            spec = auxSpec,
            order = GroebnerCtx.Block (1, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
          }
          fun liftPoly (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
            let
              val ts =
                List.map (fn (c, m) =>
                  (c, Vector.tabulate (s + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                  (GroebnerCtx.toTerms p)
            in
              GroebnerCtx.fromTerms rctx (auxRing, ts)
            end
          fun dropPolyOpt (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly option =
            let
              val ts = GroebnerCtx.toTerms p
            in
              if List.exists (fn (_, m) => Vector.sub (m, 0) <> 0) ts then NONE
              else
                SOME (GroebnerCtx.fromTerms rctx
                  (ring, List.map (fn (c, m) => (c, Vector.tabulate (s, fn i => Vector.sub (m, i + 1)))) ts))
            end
          fun satLoop (varIdx : int, curGens : 'a GroebnerCtx.poly list)
              : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
            if varIdx >= s then MathError.Decided curGens
            else
              let
                val tzMono = Vector.tabulate (s + 1, fn i => if i = 0 orelse i = varIdx + 1 then 1 else 0)
                val constMono = Vector.tabulate (s + 1, fn _ => 0)
                val satEq = GroebnerCtx.fromTerms rctx (auxRing, [(oneF, tzMono), (negOneF, constMono)])
                val auxGens = satEq :: List.map liftPoly curGens
              in
                case GroebnerCtx.eliminateField gbdg fctx (auxRing, auxGens, 1) of
                  MathError.Undetermined {reason, partial} =>
                    let val dropped = List.mapPartial dropPolyOpt (#partialBasis partial)
                    in MathError.Undetermined {reason = reason, partial = if List.null dropped then curGens else dropped} end
                | MathError.Decided info =>
                    let val nextGens = List.mapPartial dropPolyOpt (#basis info)
                    in satLoop (varIdx + 1, nextGens) end
              end
        in
          case satLoop (0, initGens) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided satGens =>
              (case GroebnerCtx.groebnerField gbdg fctx (ring, satGens) of
                 MathError.Undetermined {reason, partial} =>
                   MathError.Undetermined {reason = reason, partial = #partialBasis partial}
               | MathError.Decided info =>
                   let
                     val amb = Scheme.projectiveSpace (fctx, zVars)
                     val eqs = List.map (GroebnerCtx.toMPoly rctx) (#basis info)
                   in
                     MathError.Decided (Scheme.fromPolys (amb, eqs))
                   end)
        end
    end
end
