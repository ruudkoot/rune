(* 2D triangular P1 (linear) and P2 (quadratic) Lagrange finite-element method
   over Geom2dFemMesh.fem_mesh with exact Dunavant triangle quadrature (up
   to degree 6), Dirichlet/Neumann/Robin assembly matching
   Geom2dFemMesh.femSparsityPattern, and steady elliptic plus transient
   parabolic (Crank-Nicolson / BDF2) solvers.

   Implements: PDE_FEM_2D *)
structure PdeFem2d :> PDE_FEM_2D =
struct
  datatype order = datatype Geom2dFemMesh.fem_element_order

  type diffusion_tensor = {
    kxx : real,
    kxy : real,
    kyx : real,
    kyy : real
  }

  datatype fem_bc =
      FemDirichlet of Geom2d.point -> real
    | FemNeumann of Geom2d.point -> real
    | FemRobin of Geom2d.point -> {alpha : real, beta : real}

  datatype fem_solver =
      FemDirect
    | FemAmgCg
    | FemAmgGmres

  datatype parabolic_scheme =
      CrankNicolson
    | Bdf2

  type dof_map = {
    order : order,
    numDofs : int,
    dofCoords : Geom2d.point vector,
    dofMarkers : int vector,
    elemDofs : int vector vector,
    sparsity : Geom2dFemMesh.sparsity_pattern
  }

  type elliptic_problem = {
    diffusion : Geom2d.point -> diffusion_tensor,
    convection : (Geom2d.point -> Geom2d.vec) option,
    reaction : (Geom2d.point -> real) option,
    source : Geom2d.point -> real,
    bcForMarker : int -> fem_bc option
  }

  type parabolic_problem = {
    capacity : (Geom2d.point -> real) option,
    diffusion : Geom2d.point -> diffusion_tensor,
    convection : (Geom2d.point -> Geom2d.vec) option,
    reaction : (Geom2d.point -> real) option,
    source : Geom2d.point * real -> real,
    bcForMarker : int * real -> fem_bc option,
    u0 : Geom2d.point -> real,
    t0 : real,
    t1 : real
  }

  type elliptic_options = {
    order : order,
    quadDegree : int,
    solver : fem_solver,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  type parabolic_options = {
    order : order,
    quadDegree : int,
    scheme : parabolic_scheme,
    numSteps : int,
    solver : fem_solver,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  type assembly = {
    dofMap : dof_map,
    stiffness : SparseMat.f64,
    mass : SparseMat.f64,
    load : Tensor.f64,
    dirichletDofs : (int * real) vector
  }

  type solution = {
    order : order,
    mesh : Geom2dFemMesh.fem_mesh,
    dofMap : dof_map,
    values : RealVector.vector,
    residualNorm : real,
    iterations : int,
    converged : bool,
    evalAt : Geom2d.point -> real option
  }

  fun isotropic (k : real) : diffusion_tensor =
    {kxx = k, kxy = 0.0, kyx = 0.0, kyy = k}

  val defaultEllipticOptions : elliptic_options = {
    order = Geom2dFemMesh.P1,
    quadDegree = 6,
    solver = FemDirect,
    tol = 1.0e~10,
    maxIter = 500,
    limits = NONE
  }

  val defaultParabolicOptions : parabolic_options = {
    order = Geom2dFemMesh.P1,
    quadDegree = 6,
    scheme = CrankNicolson,
    numSteps = 40,
    solver = FemDirect,
    tol = 1.0e~10,
    maxIter = 500,
    limits = NONE
  }

  (* ---- Exact Dunavant Triangle Quadrature Rules (weights sum to 1.0) ---- *)

  type tri_qp = {l0 : real, l1 : real, l2 : real, w : real}

  fun sym3 (a : real, b : real, w : real) : tri_qp list =
    [{l0 = a, l1 = b, l2 = b, w = w},
     {l0 = b, l1 = a, l2 = b, w = w},
     {l0 = b, l1 = b, l2 = a, w = w}]

  fun sym6 (a : real, b : real, c : real, w : real) : tri_qp list =
    [{l0 = a, l1 = b, l2 = c, w = w},
     {l0 = a, l1 = c, l2 = b, w = w},
     {l0 = b, l1 = a, l2 = c, w = w},
     {l0 = b, l1 = c, l2 = a, w = w},
     {l0 = c, l1 = a, l2 = b, w = w},
     {l0 = c, l1 = b, l2 = a, w = w}]

  val dunavant1 : tri_qp vector =
    Vector.fromList [{l0 = 1.0 / 3.0, l1 = 1.0 / 3.0, l2 = 1.0 / 3.0, w = 1.0}]

  val dunavant2 : tri_qp vector =
    Vector.fromList (sym3 (2.0 / 3.0, 1.0 / 6.0, 1.0 / 3.0))

  val dunavant4 : tri_qp vector =
    Vector.fromList (
      sym3 (0.816847572980459, 0.0915762135097705, 0.109951743655322)
      @ sym3 (0.108103018168070, 0.445948490915965, 0.223381589678011))

  val dunavant6 : tri_qp vector =
    Vector.fromList (
      sym3 (0.873821971016996, 0.063089014491502, 0.050844906370207)
      @ sym3 (0.501426509658179, 0.2492867451709105, 0.116786275726379)
      @ sym6 (0.636502499121399, 0.310352451033785, 0.053145049844816, 0.082851075618374))

  fun getTriQuad (ctx : string, deg : int) : tri_qp vector =
    if deg < 1 orelse deg > 6 then
      PdeError.fail (PdeError.InvalidConfig, ctx ^ ": quadDegree must be in [1, 6]")
    else if deg <= 1 then dunavant1
    else if deg <= 2 then dunavant2
    else if deg <= 4 then dunavant4
    else dunavant6

  (* 3-point Gauss-Legendre on [0, 1] for boundary edges (exact up to degree 5) *)
  val edgeGl3 : (real * real) vector =
    Vector.fromList [
      (0.5 - 0.5 * Math.sqrt 0.6, 5.0 / 18.0),
      (0.5, 8.0 / 18.0),
      (0.5 + 0.5 * Math.sqrt 0.6, 5.0 / 18.0)
    ]

  (* ---- Deterministic Edge Indexing Matching `Geom2dFemMesh.femSparsityPattern` ---- *)

  fun canonPair (u : int, v : int) : int * int =
    if u <= v then (u, v) else (v, u)

  fun pairCmp ((a1, b1), (a2, b2)) : General.order =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun mergeSort (cmp : 'a * 'a -> General.order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            (case cmp (x, y) of
               GREATER => y :: merge (x :: xs', ys')
             | _ => x :: merge (xs', y :: ys'))
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort zs =
            let val (l, r) = split (zs, [], [])
            in merge (sort l, sort r) end
    in
      sort xs
    end

  fun dedupSorted (eq : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    let
      fun lp ([], acc) = List.rev acc
        | lp ([x], acc) = List.rev (x :: acc)
        | lp (x :: (rest as (y :: _)), acc) =
            if eq (x, y) then lp (rest, acc) else lp (rest, x :: acc)
    in lp (xs, []) end

  fun findEdgeId (sortedEdges : (int * int) vector, key : int * int) : int =
    let
      fun bsearch (lo, hi) =
        if lo > hi then ~1
        else
          let
            val mid = (lo + hi) div 2
          in
            case pairCmp (key, Vector.sub (sortedEdges, mid)) of
              EQUAL => mid
            | LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length sortedEdges - 1)
    end

  fun buildDofMapWithLimits (lim : PdeLimits.t) (ord : order) (mesh : Geom2dFemMesh.fem_mesh) : dof_map =
    let
      val ctx = "PdeFem2d.buildDofMap"
      val pts = #points mesh
      val tris = #triangles mesh
      val bEdges = #boundaryEdges mesh
      val pMarks = #pointMarkers mesh
      val nv = Vector.length pts
      val nt = Vector.length tris
      val () = PdeInternal.checkElements (lim, ctx, nt)
      val () =
        if nv < 3 orelse nt < 1 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": mesh must have at least 3 vertices and 1 triangle")
        else ()
      val () =
        if Vector.length pMarks <> nv then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": pointMarkers length must equal vertex count")
        else ()
      val sparsity =
        Geom2dFemMesh.femSparsityPattern ord mesh
        handle Geom2dError.Error {message, ...} =>
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": " ^ message)
      val numDofs = #numNodes sparsity
      val () = PdeInternal.checkGridNodes (lim, ctx, numDofs)
    in
      case ord of
        Geom2dFemMesh.P1 =>
          let
            val elemDofs = Vector.map (fn (a, b, c) => Vector.fromList [a, b, c]) tris
          in
            {
              order = Geom2dFemMesh.P1,
              numDofs = nv,
              dofCoords = pts,
              dofMarkers = pMarks,
              elemDofs = elemDofs,
              sparsity = sparsity
            }
          end
      | Geom2dFemMesh.P2 =>
          let
            val rawEdges =
              Vector.foldl (fn ((a, b, c), acc) =>
                canonPair (a, b) :: canonPair (b, c) :: canonPair (c, a) :: acc) [] tris
            val uniqueEdges =
              Vector.fromList (dedupSorted (fn (x, y) => x = y) (mergeSort pairCmp rawEdges))
            val ne = Vector.length uniqueEdges
            val edgeMarkers = Array.array (ne, 0)
            val () = Vector.app (fn (u, v, m) =>
              let val idx = findEdgeId (uniqueEdges, canonPair (u, v))
              in if idx >= 0 then Array.update (edgeMarkers, idx, m) else () end) bEdges
            val coords = Vector.tabulate (nv + ne, fn k =>
              if k < nv then Vector.sub (pts, k)
              else
                let
                  val (u, v) = Vector.sub (uniqueEdges, k - nv)
                  val pu = Vector.sub (pts, u)
                  val pv = Vector.sub (pts, v)
                in
                  {x = 0.5 * (#x pu + #x pv), y = 0.5 * (#y pu + #y pv)}
                end)
            val markers = Vector.tabulate (nv + ne, fn k =>
              if k < nv then Vector.sub (pMarks, k) else Array.sub (edgeMarkers, k - nv))
            val elemDofs = Vector.map (fn (a, b, c) =>
              let
                val e01 = nv + findEdgeId (uniqueEdges, canonPair (a, b))
                val e12 = nv + findEdgeId (uniqueEdges, canonPair (b, c))
                val e20 = nv + findEdgeId (uniqueEdges, canonPair (c, a))
              in
                Vector.fromList [a, b, c, e01, e12, e20]
              end) tris
          in
            {
              order = Geom2dFemMesh.P2,
              numDofs = nv + ne,
              dofCoords = coords,
              dofMarkers = markers,
              elemDofs = elemDofs,
              sparsity = sparsity
            }
          end
    end

  fun buildDofMap ord mesh = buildDofMapWithLimits PdeLimits.default ord mesh

  (* ---- CSR In-Place Accumulation Preserving Exact `d06cb` Pattern ---- *)

  fun csrAdd (rowPtr : int vector, colInd : int vector, vals : RealArray.array,
              row : int, col : int, v : real) : unit =
    let
      val lo = Vector.sub (rowPtr, row)
      val hi = Vector.sub (rowPtr, row + 1) - 1
      fun bsearch (a, b) =
        if a > b then
          PdeError.fail (PdeError.InvalidDomain,
            "PdeFem2d.csrAdd: entry (" ^ Int.toString row ^ "," ^ Int.toString col ^ ") missing from sparsity pattern")
        else
          let
            val mid = (a + b) div 2
            val cm = Vector.sub (colInd, mid)
          in
            if cm = col then RealArray.update (vals, mid, RealArray.sub (vals, mid) + v)
            else if col < cm then bsearch (a, mid - 1)
            else bsearch (mid + 1, b)
          end
    in
      bsearch (lo, hi)
    end

  (* ---- P1 and P2 Basis Values & Gradients on a Triangle ---- *)

  (* Given triangle vertices (p0, p1, p2) and barycentric coords (l0, l1, l2):
     returns area (> 0), basis values phi[0..nLoc-1], and physical gradients (dPhiDx, dPhiDy). *)
  fun evalElemBasis (ord : order, p0 : Geom2d.point, p1 : Geom2d.point, p2 : Geom2d.point,
                     l0 : real, l1 : real, l2 : real)
                    : real * RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val x0 = #x p0  val y0 = #y p0
      val x1 = #x p1  val y1 = #y p1
      val x2 = #x p2  val y2 = #y p2
      val det2 = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
      val () =
        if not (Real.isFinite det2) orelse det2 <= 1.0e~24 then
          PdeError.fail (PdeError.InvalidDomain, "PdeFem2d: degenerate or negatively oriented triangle")
        else ()
      val area = 0.5 * det2
      val invDet = 1.0 / det2
      (* Constant barycentric gradients grad(l_a) *)
      val gl0x = (y1 - y2) * invDet  val gl0y = (x2 - x1) * invDet
      val gl1x = (y2 - y0) * invDet  val gl1y = (x0 - x2) * invDet
      val gl2x = (y0 - y1) * invDet  val gl2y = (x1 - x0) * invDet
    in
      case ord of
        Geom2dFemMesh.P1 =>
          (area,
           RealVector.fromList [l0, l1, l2],
           RealVector.fromList [gl0x, gl1x, gl2x],
           RealVector.fromList [gl0y, gl1y, gl2y])
      | Geom2dFemMesh.P2 =>
          let
            val n0 = l0 * (2.0 * l0 - 1.0)
            val n1 = l1 * (2.0 * l1 - 1.0)
            val n2 = l2 * (2.0 * l2 - 1.0)
            val n3 = 4.0 * l0 * l1
            val n4 = 4.0 * l1 * l2
            val n5 = 4.0 * l2 * l0

            val c0 = 4.0 * l0 - 1.0
            val c1 = 4.0 * l1 - 1.0
            val c2 = 4.0 * l2 - 1.0

            val gx0 = c0 * gl0x  val gy0 = c0 * gl0y
            val gx1 = c1 * gl1x  val gy1 = c1 * gl1y
            val gx2 = c2 * gl2x  val gy2 = c2 * gl2y
            val gx3 = 4.0 * (l1 * gl0x + l0 * gl1x)
            val gy3 = 4.0 * (l1 * gl0y + l0 * gl1y)
            val gx4 = 4.0 * (l2 * gl1x + l1 * gl2x)
            val gy4 = 4.0 * (l2 * gl1y + l1 * gl2y)
            val gx5 = 4.0 * (l0 * gl2x + l2 * gl0x)
            val gy5 = 4.0 * (l0 * gl2y + l2 * gl0y)
          in
            (area,
             RealVector.fromList [n0, n1, n2, n3, n4, n5],
             RealVector.fromList [gx0, gx1, gx2, gx3, gx4, gx5],
             RealVector.fromList [gy0, gy1, gy2, gy3, gy4, gy5])
          end
    end

  (* ---- Core Assembly Engine (Steady & Transient Share This!) ---- *)

  fun assembleCore (ctx : string, lim : PdeLimits.t, ord : order, quadDeg : int,
                    mesh : Geom2dFemMesh.fem_mesh, dmap : dof_map,
                    capacityOpt : (Geom2d.point -> real) option,
                    diffusion : Geom2d.point -> diffusion_tensor,
                    convection : (Geom2d.point -> Geom2d.vec) option,
                    reaction : (Geom2d.point -> real) option,
                    source : Geom2d.point -> real,
                    bcForMarker : int -> fem_bc option) : assembly =
    let
      val qpts = getTriQuad (ctx, quadDeg)
      val nq = Vector.length qpts
      val sp = #sparsity dmap
      val nDof = #numDofs dmap
      val nnz = #nnz sp
      val rowPtr = #rowPtr sp
      val colInd = #colInd sp
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt ((nnz * 2 + nDof * 4) * 8))

      val kVals = RealArray.array (nnz, 0.0)
      val mVals = RealArray.array (nnz, 0.0)
      val fArr = RealArray.array (nDof, 0.0)

      val pts = #points mesh
      val tris = #triangles mesh
      val elemDofs = #elemDofs dmap
      val nt = Vector.length tris
      val nLoc = case ord of Geom2dFemMesh.P1 => 3 | Geom2dFemMesh.P2 => 6

      (* Volume element loop *)
      fun elemLoop e =
        if e >= nt then ()
        else
          let
            val (a, b, c) = Vector.sub (tris, e)
            val p0 = Vector.sub (pts, a)
            val p1 = Vector.sub (pts, b)
            val p2 = Vector.sub (pts, c)
            val dofs = Vector.sub (elemDofs, e)
            val kLoc = RealArray.array (nLoc * nLoc, 0.0)
            val mLoc = RealArray.array (nLoc * nLoc, 0.0)
            val fLoc = RealArray.array (nLoc, 0.0)

            fun quadLoop q =
              if q >= nq then ()
              else
                let
                  val {l0, l1, l2, w} = Vector.sub (qpts, q)
                  val (area, phi, gx, gy) = evalElemBasis (ord, p0, p1, p2, l0, l1, l2)
                  val xq = l0 * #x p0 + l1 * #x p1 + l2 * #x p2
                  val yq = l0 * #y p0 + l1 * #y p1 + l2 * #y p2
                  val pq : Geom2d.point = {x = xq, y = yq}
                  val wa = w * area

                  val {kxx, kxy, kyx, kyy} = diffusion pq
                  val () = (
                    PdeInternal.checkFiniteReal (ctx ^ " kxx", kxx);
                    PdeInternal.checkFiniteReal (ctx ^ " kxy", kxy);
                    PdeInternal.checkFiniteReal (ctx ^ " kyx", kyx);
                    PdeInternal.checkFiniteReal (ctx ^ " kyy", kyy)
                  )
                  val (bx, by) =
                    case convection of
                      NONE => (0.0, 0.0)
                    | SOME bFn =>
                        let val v = bFn pq
                            val () = (PdeInternal.checkFiniteReal (ctx ^ " bx", #dx v);
                                      PdeInternal.checkFiniteReal (ctx ^ " by", #dy v))
                        in (#dx v, #dy v) end
                  val cVal =
                    case reaction of
                      NONE => 0.0
                    | SOME cFn => let val v = cFn pq val () = PdeInternal.checkFiniteReal (ctx ^ " reaction", v) in v end
                  val rhoVal =
                    case capacityOpt of
                      NONE => 1.0
                    | SOME rFn => let val v = rFn pq val () = PdeInternal.checkFiniteReal (ctx ^ " capacity", v) in v end
                  val fVal = source pq
                  val () = PdeInternal.checkFiniteReal (ctx ^ " source", fVal)

                  fun loopI i =
                    if i >= nLoc then ()
                    else
                      let
                        val pi = RealVector.sub (phi, i)
                        val gix = RealVector.sub (gx, i)
                        val giy = RealVector.sub (gy, i)
                        val () = RealArray.update (fLoc, i, RealArray.sub (fLoc, i) + wa * fVal * pi)
                        fun loopJ j =
                          if j >= nLoc then ()
                          else
                            let
                              val pj = RealVector.sub (phi, j)
                              val gjx = RealVector.sub (gx, j)
                              val gjy = RealVector.sub (gy, j)
                              (* K_ij = int (grad phi_i)^T K (grad phi_j) + phi_i (b . grad phi_j) + c phi_i phi_j *)
                              val diffTerm =
                                gix * (kxx * gjx + kxy * gjy) + giy * (kyx * gjx + kyy * gjy)
                              val convTerm = pi * (bx * gjx + by * gjy)
                              val reactTerm = cVal * pi * pj
                              val idx = i * nLoc + j
                            in
                              RealArray.update (kLoc, idx, RealArray.sub (kLoc, idx) + wa * (diffTerm + convTerm + reactTerm));
                              RealArray.update (mLoc, idx, RealArray.sub (mLoc, idx) + wa * rhoVal * pi * pj);
                              loopJ (j + 1)
                            end
                      in loopJ 0; loopI (i + 1) end
                in
                  loopI 0; quadLoop (q + 1)
                end
            val () = quadLoop 0

            fun scatterI i =
              if i >= nLoc then ()
              else
                let
                  val gi = Vector.sub (dofs, i)
                  val () = RealArray.update (fArr, gi, RealArray.sub (fArr, gi) + RealArray.sub (fLoc, i))
                  fun scatterJ j =
                    if j >= nLoc then ()
                    else
                      let
                        val gj = Vector.sub (dofs, j)
                        val idx = i * nLoc + j
                      in
                        csrAdd (rowPtr, colInd, kVals, gi, gj, RealArray.sub (kLoc, idx));
                        csrAdd (rowPtr, colInd, mVals, gi, gj, RealArray.sub (mLoc, idx));
                        scatterJ (j + 1)
                      end
                in scatterJ 0; scatterI (i + 1) end
          in
            scatterI 0; elemLoop (e + 1)
          end
      val () = elemLoop 0

      (* Boundary edge assembly for Neumann & Robin, plus Dirichlet DOF collection *)
      val isDir = Array.array (nDof, false)
      val dirVal = RealArray.array (nDof, 0.0)
      val nv = Vector.length pts

      (* Build sorted edge lookup when P2 so boundary edges know their midpoint DOF *)
      val p2EdgesOpt =
        case ord of
          Geom2dFemMesh.P1 => NONE
        | Geom2dFemMesh.P2 =>
            let
              val rawEdges =
                Vector.foldl (fn ((a, b, c), acc) =>
                  canonPair (a, b) :: canonPair (b, c) :: canonPair (c, a) :: acc) [] tris
            in
              SOME (Vector.fromList (dedupSorted (fn (x, y) => x = y) (mergeSort pairCmp rawEdges)))
            end

      val bEdges = #boundaryEdges mesh
      val () = Vector.app (fn (u, v, marker) =>
        case bcForMarker marker of
          NONE => ()
        | SOME (FemDirichlet gFn) =>
            let
              val pu = Vector.sub (pts, u)
              val pv = Vector.sub (pts, v)
              val gu = gFn pu
              val gv = gFn pv
              val () = (PdeInternal.checkFiniteReal (ctx ^ " dirichlet", gu);
                        PdeInternal.checkFiniteReal (ctx ^ " dirichlet", gv))
              val () = (Array.update (isDir, u, true); RealArray.update (dirVal, u, gu))
              val () = (Array.update (isDir, v, true); RealArray.update (dirVal, v, gv))
            in
              case p2EdgesOpt of
                NONE => ()
              | SOME uEdges =>
                  let
                    val eIdx = findEdgeId (uEdges, canonPair (u, v))
                  in
                    if eIdx >= 0 then
                      let
                        val mDof = nv + eIdx
                        val pm : Geom2d.point = {x = 0.5 * (#x pu + #x pv), y = 0.5 * (#y pu + #y pv)}
                        val gm = gFn pm
                        val () = PdeInternal.checkFiniteReal (ctx ^ " dirichlet mid", gm)
                      in
                        Array.update (isDir, mDof, true);
                        RealArray.update (dirVal, mDof, gm)
                      end
                    else ()
                  end
            end
        | SOME (FemNeumann gFn) =>
            let
              val pu = Vector.sub (pts, u)
              val pv = Vector.sub (pts, v)
              val len = Math.sqrt ((#x pv - #x pu) * (#x pv - #x pu) + (#y pv - #y pu) * (#y pv - #y pu))
              val edgeDofs =
                case p2EdgesOpt of
                  NONE => [u, v]
                | SOME uEdges =>
                    let val eIdx = findEdgeId (uEdges, canonPair (u, v))
                    in if eIdx >= 0 then [u, v, nv + eIdx] else [u, v] end
              fun basis1d (s : real) : real list =
                case ord of
                  Geom2dFemMesh.P1 => [1.0 - s, s]
                | Geom2dFemMesh.P2 => [(1.0 - s) * (1.0 - 2.0 * s), s * (2.0 * s - 1.0), 4.0 * s * (1.0 - s)]
            in
              Vector.app (fn (s, w) =>
                let
                  val p : Geom2d.point = {x = (1.0 - s) * #x pu + s * #x pv, y = (1.0 - s) * #y pu + s * #y pv}
                  val g = gFn p
                  val () = PdeInternal.checkFiniteReal (ctx ^ " neumann", g)
                  val wl = w * len
                  fun addLoad ([], _) = ()
                    | addLoad (_, []) = ()
                    | addLoad (d :: ds, ph :: phs) = (
                        RealArray.update (fArr, d, RealArray.sub (fArr, d) + wl * g * ph);
                        addLoad (ds, phs)
                      )
                in addLoad (edgeDofs, basis1d s) end) edgeGl3
            end
        | SOME (FemRobin rFn) =>
            let
              val pu = Vector.sub (pts, u)
              val pv = Vector.sub (pts, v)
              val len = Math.sqrt ((#x pv - #x pu) * (#x pv - #x pu) + (#y pv - #y pu) * (#y pv - #y pu))
              val edgeDofs =
                case p2EdgesOpt of
                  NONE => Vector.fromList [u, v]
                | SOME uEdges =>
                    let val eIdx = findEdgeId (uEdges, canonPair (u, v))
                    in if eIdx >= 0 then Vector.fromList [u, v, nv + eIdx] else Vector.fromList [u, v] end
              val nEd = Vector.length edgeDofs
              fun basis1d (s : real) : RealVector.vector =
                case ord of
                  Geom2dFemMesh.P1 => RealVector.fromList [1.0 - s, s]
                | Geom2dFemMesh.P2 => RealVector.fromList [(1.0 - s) * (1.0 - 2.0 * s), s * (2.0 * s - 1.0), 4.0 * s * (1.0 - s)]
            in
              Vector.app (fn (s, w) =>
                let
                  val p : Geom2d.point = {x = (1.0 - s) * #x pu + s * #x pv, y = (1.0 - s) * #y pu + s * #y pv}
                  val {alpha, beta} = rFn p
                  val () = (PdeInternal.checkFiniteReal (ctx ^ " robin alpha", alpha);
                            PdeInternal.checkFiniteReal (ctx ^ " robin beta", beta))
                  val wl = w * len
                  val ph = basis1d s
                  fun lpI i =
                    if i >= nEd then ()
                    else
                      let
                        val di = Vector.sub (edgeDofs, i)
                        val pi = RealVector.sub (ph, i)
                        val () = RealArray.update (fArr, di, RealArray.sub (fArr, di) + wl * beta * pi)
                        fun lpJ j =
                          if j >= nEd then ()
                          else (
                            csrAdd (rowPtr, colInd, kVals, di, Vector.sub (edgeDofs, j), wl * alpha * pi * RealVector.sub (ph, j));
                            lpJ (j + 1)
                          )
                      in lpJ 0; lpI (i + 1) end
                in lpI 0 end) edgeGl3
            end) bEdges

      (* Collect Dirichlet DOFs list (also check vertex markers if boundaryEdges missed any corner) *)
      val dirList =
        let
          fun lp (d, acc) =
            if d < 0 then acc
            else if Array.sub (isDir, d) then lp (d - 1, (d, RealArray.sub (dirVal, d)) :: acc)
            else
              let val mk = Vector.sub (#dofMarkers dmap, d)
              in
                if mk <> 0 then
                  (case bcForMarker mk of
                     SOME (FemDirichlet gFn) =>
                       let val g = gFn (Vector.sub (#dofCoords dmap, d))
                           val () = PdeInternal.checkFiniteReal (ctx ^ " dirichlet dof", g)
                       in lp (d - 1, (d, g) :: acc) end
                   | _ => lp (d - 1, acc))
                else lp (d - 1, acc)
              end
        in lp (nDof - 1, []) end

      val kMat = PdeInternal.wrapSparse (ctx, fn () =>
        SparseMat.fromCsrReal {rows = nDof, cols = nDof, rowPtr = rowPtr, colIdx = colInd, values = RealArray.vector kVals})
      val mMat = PdeInternal.wrapSparse (ctx, fn () =>
        SparseMat.fromCsrReal {rows = nDof, cols = nDof, rowPtr = rowPtr, colIdx = colInd, values = RealArray.vector mVals})
    in
      {
        dofMap = dmap,
        stiffness = kMat,
        mass = mMat,
        load = Tensor.fromRealVector ([nDof], RealArray.vector fArr),
        dirichletDofs = Vector.fromList dirList
      }
    end

  fun assembleElliptic (opts : elliptic_options) (mesh : Geom2dFemMesh.fem_mesh) (prob : elliptic_problem) : assembly =
    let
      val lim = PdeInternal.resolveLimits (#limits opts)
      val dmap = buildDofMapWithLimits lim (#order opts) mesh
    in
      assembleCore ("PdeFem2d.assembleElliptic", lim, #order opts, #quadDegree opts, mesh, dmap,
        NONE, #diffusion prob, #convection prob, #reaction prob, #source prob, #bcForMarker prob)
    end

  (* Apply Dirichlet constraints symmetrically to raw CSR values array + RHS array *)
  fun applyDirichletToCsr (rowPtr : int vector, colInd : int vector,
                           aVals : RealArray.array, bArr : RealArray.array,
                           dirDofs : (int * real) vector) : unit =
    let
      val n = Vector.length rowPtr - 1
      val isDir = Array.array (n, false)
      val dVals = RealArray.array (n, 0.0)
      val () = Vector.app (fn (d, v) => (Array.update (isDir, d, true); RealArray.update (dVals, d, v))) dirDofs
      fun rowLoop i =
        if i >= n then ()
        else
          let
            val lo = Vector.sub (rowPtr, i)
            val hi = Vector.sub (rowPtr, i + 1)
          in
            if Array.sub (isDir, i) then
              let
                fun lp p =
                  if p >= hi then ()
                  else (
                    RealArray.update (aVals, p, if Vector.sub (colInd, p) = i then 1.0 else 0.0);
                    lp (p + 1)
                  )
              in
                lp lo;
                RealArray.update (bArr, i, RealArray.sub (dVals, i));
                rowLoop (i + 1)
              end
            else
              let
                fun lp (p, lift) =
                  if p >= hi then
                    RealArray.update (bArr, i, RealArray.sub (bArr, i) - lift)
                  else
                    let val col = Vector.sub (colInd, p)
                    in
                      if Array.sub (isDir, col) then
                        let val v = RealArray.sub (aVals, p)
                        in
                          RealArray.update (aVals, p, 0.0);
                          lp (p + 1, lift + v * RealArray.sub (dVals, col))
                        end
                      else lp (p + 1, lift)
                    end
              in
                lp (lo, 0.0);
                rowLoop (i + 1)
              end
          end
    in
      rowLoop 0
    end

  fun solveSparseSystem (ctx : string, solver : fem_solver, tol : real, maxIter : int,
                         mat : SparseMat.f64, rhs : Tensor.f64)
                        : RealVector.vector * real * int * bool =
    case solver of
      FemDirect =>
        let
          val sol = PdeInternal.wrapSparse (ctx, fn () =>
            SparseDirect.solve SparseDirect.defaultOptions (mat, rhs))
          val ax = PdeInternal.wrapSparse (ctx, fn () => LinearOp.matvec (LinearOp.fromSparse mat, sol))
          val rv = Tensor.toRealVector rhs
          val av = Tensor.toRealVector ax
          val rVec = RealVector.tabulate (RealVector.length rv, fn i =>
            RealVector.sub (rv, i) - RealVector.sub (av, i))
        in
          (Tensor.toRealVector sol, PdeInternal.vecNorm2 rVec, 1, true)
        end
    | FemAmgCg =>
        let
          val r = PdeElliptic.solveAmg {tol = tol, maxIter = maxIter, amgOptions = NONE}
                                       {matrix = mat, rhs = rhs, symmetric = true}
        in
          (Tensor.toRealVector (#solution r), #residualNorm r, #iterations r, #converged r)
        end
    | FemAmgGmres =>
        let
          val r = PdeElliptic.solveAmg {tol = tol, maxIter = maxIter, amgOptions = NONE}
                                       {matrix = mat, rhs = rhs, symmetric = false}
        in
          (Tensor.toRealVector (#solution r), #residualNorm r, #iterations r, #converged r)
        end

  (* ---- Point Location & Exact P1/P2 Evaluation ---- *)

  fun makeFemEvaluator (ord : order, mesh : Geom2dFemMesh.fem_mesh, dmap : dof_map,
                        vals : RealVector.vector) (q : Geom2d.point) : real option =
    let
      val () = (PdeInternal.checkFiniteReal ("PdeFem2d.evalAt x", #x q);
                PdeInternal.checkFiniteReal ("PdeFem2d.evalAt y", #y q))
      val pts = #points mesh
      val tris = #triangles mesh
      val elemDofs = #elemDofs dmap
      val nt = Vector.length tris
      val epsBary = ~1.0e~10
      fun search e =
        if e >= nt then NONE
        else
          let
            val (a, b, c) = Vector.sub (tris, e)
            val p0 = Vector.sub (pts, a)
            val p1 = Vector.sub (pts, b)
            val p2 = Vector.sub (pts, c)
            val det = (#x p1 - #x p0) * (#y p2 - #y p0) - (#x p2 - #x p0) * (#y p1 - #y p0)
            val l1 = ((#x q - #x p0) * (#y p2 - #y p0) - (#x p2 - #x p0) * (#y q - #y p0)) / det
            val l2 = ((#x p1 - #x p0) * (#y q - #y p0) - (#x q - #x p0) * (#y p1 - #y p0)) / det
            val l0 = 1.0 - l1 - l2
          in
            if l0 >= epsBary andalso l1 >= epsBary andalso l2 >= epsBary then
              let
                val (_, phi, _, _) = evalElemBasis (ord, p0, p1, p2, l0, l1, l2)
                val dofs = Vector.sub (elemDofs, e)
                val nLoc = Vector.length dofs
                fun dot (i, acc) =
                  if i >= nLoc then acc
                  else dot (i + 1, acc + RealVector.sub (phi, i) * RealVector.sub (vals, Vector.sub (dofs, i)))
              in SOME (dot (0, 0.0)) end
            else search (e + 1)
          end
    in
      search 0
    end

  fun csrValuesArray (m : SparseMat.f64) : RealArray.array =
    let
      val rv = SparseMat.valuesReal m
    in
      RealArray.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))
    end

  (* ---- Steady Elliptic Solver ---- *)

  fun solveElliptic (opts : elliptic_options) (mesh : Geom2dFemMesh.fem_mesh) (prob : elliptic_problem) : solution =
    let
      val ctx = "PdeFem2d.solveElliptic"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () =
        if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tol must be positive")
        else if #maxIter opts <= 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": maxIter must be positive")
        else ()
      val dmap = buildDofMapWithLimits lim (#order opts) mesh
      val assem = assembleCore (ctx, lim, #order opts, #quadDegree opts, mesh, dmap,
        NONE, #diffusion prob, #convection prob, #reaction prob, #source prob, #bcForMarker prob)
      val sp = #sparsity dmap
      val nDof = #numDofs dmap
      val kArr = csrValuesArray (#stiffness assem)
      val fVec = Tensor.toRealVector (#load assem)
      val fArr = RealArray.tabulate (nDof, fn i => RealVector.sub (fVec, i))
      val () = applyDirichletToCsr (#rowPtr sp, #colInd sp, kArr, fArr, #dirichletDofs assem)
      val kSys = PdeInternal.wrapSparse (ctx, fn () =>
        SparseMat.fromCsrReal {
          rows = nDof, cols = nDof,
          rowPtr = #rowPtr sp, colIdx = #colInd sp,
          values = RealArray.vector kArr
        })
      val rhsTen = Tensor.fromRealVector ([nDof], RealArray.vector fArr)
      val (solVec, resNorm, iters, conv) =
        solveSparseSystem (ctx, #solver opts, #tol opts, #maxIter opts, kSys, rhsTen)
    in
      {
        order = #order opts,
        mesh = mesh,
        dofMap = dmap,
        values = solVec,
        residualNorm = resNorm,
        iterations = iters,
        converged = conv,
        evalAt = makeFemEvaluator (#order opts, mesh, dmap, solVec)
      }
    end

  (* ---- Transient Parabolic FEM Solver (Crank-Nicolson / BDF2) ---- *)

  fun solveParabolic (opts : parabolic_options) (mesh : Geom2dFemMesh.fem_mesh) (prob : parabolic_problem) : solution =
    let
      val ctx = "PdeFem2d.solveParabolic"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", #t0 prob)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", #t1 prob)
      val () =
        if #t1 prob < #t0 prob then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0")
        else if not (Real.isFinite (#tol opts)) orelse #tol opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": tol must be positive")
        else if #maxIter opts <= 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": maxIter must be positive")
        else ()
      val () = PdeInternal.checkTimeSteps (lim, ctx, #numSteps opts)
      val dmap = buildDofMapWithLimits lim (#order opts) mesh
      val nDof = #numDofs dmap
      val sp = #sparsity dmap
      val rowPtr = #rowPtr sp
      val colInd = #colInd sp
      val nnz = #nnz sp

      val u0Vec = RealVector.tabulate (nDof, fn d =>
        let val v = (#u0 prob) (Vector.sub (#dofCoords dmap, d))
            val () = PdeInternal.checkFiniteReal (ctx ^ " u0", v)
        in v end)
    in
      if Real.== (#t1 prob, #t0 prob) then
        {
          order = #order opts, mesh = mesh, dofMap = dmap, values = u0Vec,
          residualNorm = 0.0, iterations = 0, converged = true,
          evalAt = makeFemEvaluator (#order opts, mesh, dmap, u0Vec)
        }
      else
        let
          val nSteps = #numSteps opts
          val dt = (#t1 prob - #t0 prob) / Real.fromInt nSteps

          fun csrSpMv (vals : RealVector.vector, x : RealVector.vector) : RealVector.vector =
            RealVector.tabulate (nDof, fn i =>
              let
                val lo = Vector.sub (rowPtr, i)
                val hi = Vector.sub (rowPtr, i + 1)
                fun lp (p, acc) =
                  if p >= hi then acc
                  else lp (p + 1, acc + RealVector.sub (vals, p) * RealVector.sub (x, Vector.sub (colInd, p)))
              in lp (lo, 0.0) end)

          fun assembleAt (t : real) =
            assembleCore (ctx, lim, #order opts, #quadDegree opts, mesh, dmap,
              #capacity prob, #diffusion prob, #convection prob, #reaction prob,
              fn p => (#source prob) (p, t), fn mk => (#bcForMarker prob) (mk, t))

          val assem0 = assembleAt (#t0 prob)
          val mVals = SparseMat.valuesReal (#mass assem0)
          val f0Vec = Tensor.toRealVector (#load assem0)

          fun stepLoop (step : int, uPrev : RealVector.vector, uPrev2Opt : RealVector.vector option,
                        fPrev : RealVector.vector, lastRes : real, totalIters : int) =
            if step >= nSteps then (uPrev, lastRes, totalIters)
            else
              let
                val tNext = if step = nSteps - 1 then #t1 prob else #t0 prob + Real.fromInt (step + 1) * dt
                val assemN = assembleAt tNext
                val kVals = SparseMat.valuesReal (#stiffness assemN)
                val fNext = Tensor.toRealVector (#load assemN)
                val dirN = #dirichletDofs assemN

                val (aArr, bArr) =
                  case #scheme opts of
                    CrankNicolson =>
                      let
                        val halfDt = 0.5 * dt
                        val lhsVals = RealArray.tabulate (nnz, fn p =>
                          RealVector.sub (mVals, p) + halfDt * RealVector.sub (kVals, p))
                        val rhsMatVals = RealVector.tabulate (nnz, fn p =>
                          RealVector.sub (mVals, p) - halfDt * RealVector.sub (kVals, p))
                        val mku = csrSpMv (rhsMatVals, uPrev)
                        val rhs = RealArray.tabulate (nDof, fn i =>
                          RealVector.sub (mku, i) + halfDt * (RealVector.sub (fPrev, i) + RealVector.sub (fNext, i)))
                      in (lhsVals, rhs) end
                  | Bdf2 =>
                      (case uPrev2Opt of
                         NONE =>
                           (* BDF1 startup step: (M + dt*K) u^1 = M u^0 + dt * F^1 *)
                           let
                             val lhsVals = RealArray.tabulate (nnz, fn p =>
                               RealVector.sub (mVals, p) + dt * RealVector.sub (kVals, p))
                             val mu = csrSpMv (mVals, uPrev)
                             val rhs = RealArray.tabulate (nDof, fn i =>
                               RealVector.sub (mu, i) + dt * RealVector.sub (fNext, i))
                           in (lhsVals, rhs) end
                       | SOME uPrev2 =>
                           (* BDF2: (3 M + 2 dt K) u^{n+1} = 4 M u^n - M u^{n-1} + 2 dt F^{n+1} *)
                           let
                             val lhsVals = RealArray.tabulate (nnz, fn p =>
                               3.0 * RealVector.sub (mVals, p) + 2.0 * dt * RealVector.sub (kVals, p))
                             val comb = RealVector.tabulate (nDof, fn i =>
                               4.0 * RealVector.sub (uPrev, i) - RealVector.sub (uPrev2, i))
                             val mc = csrSpMv (mVals, comb)
                             val rhs = RealArray.tabulate (nDof, fn i =>
                               RealVector.sub (mc, i) + 2.0 * dt * RealVector.sub (fNext, i))
                           in (lhsVals, rhs) end)

                val () = applyDirichletToCsr (rowPtr, colInd, aArr, bArr, dirN)
                val sysMat = PdeInternal.wrapSparse (ctx, fn () =>
                  SparseMat.fromCsrReal {
                    rows = nDof, cols = nDof,
                    rowPtr = rowPtr, colIdx = colInd,
                    values = RealArray.vector aArr
                  })
                val (uNext, rNorm, its, conv) =
                  solveSparseSystem (ctx, #solver opts, #tol opts, #maxIter opts,
                    sysMat, Tensor.fromRealVector ([nDof], RealArray.vector bArr))
                val () =
                  if conv then ()
                  else PdeError.fail (PdeError.ConvergenceFailure,
                    ctx ^ ": linear solver failed at step " ^ Int.toString (step + 1))
              in
                stepLoop (step + 1, uNext, SOME uPrev, fNext, rNorm, totalIters + its)
              end

          val (uFin, resNorm, totIters) = stepLoop (0, u0Vec, NONE, f0Vec, 0.0, 0)
        in
          {
            order = #order opts,
            mesh = mesh,
            dofMap = dmap,
            values = uFin,
            residualNorm = resNorm,
            iterations = totIters,
            converged = true,
            evalAt = makeFemEvaluator (#order opts, mesh, dmap, uFin)
          }
        end
    end

  (* ---- Exact Dunavant-Integrated L2 and H1 Error Norms ---- *)

  fun l2Error (sol : solution) (uExact : Geom2d.point -> real) : real =
    let
      val ctx = "PdeFem2d.l2Error"
      val mesh = #mesh sol
      val pts = #points mesh
      val tris = #triangles mesh
      val elemDofs = #elemDofs (#dofMap sol)
      val vals = #values sol
      val ord = #order sol
      val nt = Vector.length tris
      val nq = Vector.length dunavant6
      fun elemLoop (e, acc) =
        if e >= nt then Math.sqrt acc
        else
          let
            val (a, b, c) = Vector.sub (tris, e)
            val p0 = Vector.sub (pts, a)
            val p1 = Vector.sub (pts, b)
            val p2 = Vector.sub (pts, c)
            val dofs = Vector.sub (elemDofs, e)
            val nLoc = Vector.length dofs
            fun quadLoop (q, qAcc) =
              if q >= nq then qAcc
              else
                let
                  val {l0, l1, l2, w} = Vector.sub (dunavant6, q)
                  val (area, phi, _, _) = evalElemBasis (ord, p0, p1, p2, l0, l1, l2)
                  val pq : Geom2d.point = {
                    x = l0 * #x p0 + l1 * #x p1 + l2 * #x p2,
                    y = l0 * #y p0 + l1 * #y p1 + l2 * #y p2
                  }
                  fun evalUh (i, s) =
                    if i >= nLoc then s
                    else evalUh (i + 1, s + RealVector.sub (phi, i) * RealVector.sub (vals, Vector.sub (dofs, i)))
                  val uh = evalUh (0, 0.0)
                  val ue = uExact pq
                  val () = PdeInternal.checkFiniteReal (ctx ^ " uExact", ue)
                  val d = uh - ue
                in
                  quadLoop (q + 1, qAcc + w * area * d * d)
                end
          in
            elemLoop (e + 1, acc + quadLoop (0, 0.0))
          end
    in
      elemLoop (0, 0.0)
    end

  fun h1Error (sol : solution) (uExact : Geom2d.point -> real) (gradExact : Geom2d.point -> Geom2d.vec) =
    let
      val ctx = "PdeFem2d.h1Error"
      val mesh = #mesh sol
      val pts = #points mesh
      val tris = #triangles mesh
      val elemDofs = #elemDofs (#dofMap sol)
      val vals = #values sol
      val ord = #order sol
      val nt = Vector.length tris
      val nq = Vector.length dunavant6
      fun elemLoop (e, l2Acc, gAcc) =
        if e >= nt then
          {l2 = Math.sqrt l2Acc, h1Semi = Math.sqrt gAcc, h1 = Math.sqrt (l2Acc + gAcc)}
        else
          let
            val (a, b, c) = Vector.sub (tris, e)
            val p0 = Vector.sub (pts, a)
            val p1 = Vector.sub (pts, b)
            val p2 = Vector.sub (pts, c)
            val dofs = Vector.sub (elemDofs, e)
            val nLoc = Vector.length dofs
            fun quadLoop (q, ql, qg) =
              if q >= nq then (ql, qg)
              else
                let
                  val {l0, l1, l2, w} = Vector.sub (dunavant6, q)
                  val (area, phi, gx, gy) = evalElemBasis (ord, p0, p1, p2, l0, l1, l2)
                  val pq : Geom2d.point = {
                    x = l0 * #x p0 + l1 * #x p1 + l2 * #x p2,
                    y = l0 * #y p0 + l1 * #y p1 + l2 * #y p2
                  }
                  fun evalAll (i, su, sx, sy) =
                    if i >= nLoc then (su, sx, sy)
                    else
                      let val v = RealVector.sub (vals, Vector.sub (dofs, i))
                      in
                        evalAll (i + 1,
                          su + RealVector.sub (phi, i) * v,
                          sx + RealVector.sub (gx, i) * v,
                          sy + RealVector.sub (gy, i) * v)
                      end
                  val (uh, ux, uy) = evalAll (0, 0.0, 0.0, 0.0)
                  val ue = uExact pq
                  val ge = gradExact pq
                  val () = (
                    PdeInternal.checkFiniteReal (ctx ^ " uExact", ue);
                    PdeInternal.checkFiniteReal (ctx ^ " gradExact.dx", #dx ge);
                    PdeInternal.checkFiniteReal (ctx ^ " gradExact.dy", #dy ge)
                  )
                  val du = uh - ue
                  val dx = ux - #dx ge
                  val dy = uy - #dy ge
                  val wa = w * area
                in
                  quadLoop (q + 1, ql + wa * du * du, qg + wa * (dx * dx + dy * dy))
                end
            val (dl, dg) = quadLoop (0, 0.0, 0.0)
          in
            elemLoop (e + 1, l2Acc + dl, gAcc + dg)
          end
    in
      elemLoop (0, 0.0, 0.0)
    end
end
