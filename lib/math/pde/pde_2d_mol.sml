(* 2D time-dependent parabolic and convection-diffusion Method of Lines solver
   with Trompert-Verwer Adaptive Local Uniform Grid Refinement (ALUGR) nested
   patches coupled to implicit BDF2 and Rosenbrock2 time stepping over `SparseLu`.

   Implements: PDE_2D_MOL *)
structure Pde2dMol :> PDE_2D_MOL =
struct
  datatype bc_2d =
      Dirichlet2d of real * real * real -> RealVector.vector
    | Neumann2d of real * real * real -> RealVector.vector
    | Robin2d of real * real * real -> {
        alpha : RealVector.vector,
        beta : RealVector.vector,
        gamma : RealVector.vector
      }

  datatype time_method =
      Bdf2
    | Rosenbrock2

  type grid_patch = {
    level : int,
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    hx : real,
    hy : real,
    values : Tensor.f64
  }

  type options = {
    method : time_method,
    numSteps : int,
    maxLevels : int,
    spaceTol : real,
    newtonTol : real,
    maxNewtonIter : int,
    limits : PdeLimits.t option
  }

  type problem = {
    numPde : int,
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    t0 : real,
    t1 : real,
    pde : {
      x : real,
      y : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      uy : RealVector.vector,
      uxx : RealVector.vector,
      uyy : RealVector.vector
    } -> RealVector.vector,
    u0 : real * real -> RealVector.vector,
    leftBc : bc_2d,
    rightBc : bc_2d,
    bottomBc : bc_2d,
    topBc : bc_2d
  }

  type solution = {
    method : time_method,
    t0 : real,
    tEnd : real,
    numPde : int,
    baseGrid : grid_patch,
    patches : grid_patch vector,
    maxLevelUsed : int,
    steps : int,
    evalAt : real * real -> RealVector.vector
  }

  val defaultOptions : options = {
    method = Bdf2,
    numSteps = 40,
    maxLevels = 2,
    spaceTol = 1.0e~2,
    newtonTol = 1.0e~9,
    maxNewtonIter = 15,
    limits = NONE
  }

  (* ---- Bilinear evaluation on a uniform rectangular grid patch ---- *)

  fun evalPatchRaw (xMin : real, hx : real, yMin : real, hy : real,
                    nx : int, ny : int, npde : int, vals : RealVector.vector)
                   (x : real, y : real) : RealVector.vector =
    let
      val fx = (x - xMin) / hx
      val fy = (y - yMin) / hy
      val i0 = Int.max (0, Int.min (nx - 2, Real.floor fx))
      val j0 = Int.max (0, Int.min (ny - 2, Real.floor fy))
      val tx = Real.max (0.0, Real.min (1.0, fx - Real.fromInt i0))
      val ty = Real.max (0.0, Real.min (1.0, fy - Real.fromInt j0))
      val b00 = (j0 * nx + i0) * npde
      val b10 = (j0 * nx + (i0 + 1)) * npde
      val b01 = ((j0 + 1) * nx + i0) * npde
      val b11 = ((j0 + 1) * nx + (i0 + 1)) * npde
      val w00 = (1.0 - tx) * (1.0 - ty)
      val w10 = tx * (1.0 - ty)
      val w01 = (1.0 - tx) * ty
      val w11 = tx * ty
    in
      RealVector.tabulate (npde, fn c =>
        w00 * RealVector.sub (vals, b00 + c)
        + w10 * RealVector.sub (vals, b10 + c)
        + w01 * RealVector.sub (vals, b01 + c)
        + w11 * RealVector.sub (vals, b11 + c))
    end

  fun evalPatch (p : grid_patch, npde : int) (x : real, y : real) : RealVector.vector =
    evalPatchRaw (#xMin p, #hx p, #yMin p, #hy p, #nx p, #ny p, npde, Tensor.toRealVector (#values p)) (x, y)

  fun pointInPatch (p : grid_patch) (x : real, y : real) : bool =
    let val tolX = 1.0e~12 * (#xMax p - #xMin p)
        val tolY = 1.0e~12 * (#yMax p - #yMin p)
    in
      x >= #xMin p - tolX andalso x <= #xMax p + tolX
      andalso y >= #yMin p - tolY andalso y <= #yMax p + tolY
    end

  fun makeEvaluator (base : grid_patch, patches : grid_patch vector, npde : int) (x : real, y : real) : RealVector.vector =
    let
      val () = PdeInternal.checkFiniteReal ("Pde2dMol.evalAt x", x)
      val () = PdeInternal.checkFiniteReal ("Pde2dMol.evalAt y", y)
      val np = Vector.length patches
      fun findBest (k, bestPatch) =
        if k >= np then bestPatch
        else
          let val p = Vector.sub (patches, k)
          in
            if #level p > #level bestPatch andalso pointInPatch p (x, y) then
              findBest (k + 1, p)
            else findBest (k + 1, bestPatch)
          end
      val chosen = findBest (0, base)
    in
      evalPatch (chosen, npde) (x, y)
    end

  (* ---- Single-patch semi-discrete evaluation, 5-color sparse Jacobian & implicit steppers ---- *)

  type patch_spec = {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    hx : real,
    hy : real,
    leftBc : bc_2d,
    rightBc : bc_2d,
    bottomBc : bc_2d,
    topBc : bc_2d
  }

  fun isDirichletOnEdge (spec : patch_spec, i : int, j : int) : (real * real * real -> RealVector.vector) option =
    let
      val nx = #nx spec
      val ny = #ny spec
      fun asDir (Dirichlet2d f) = SOME f | asDir _ = NONE
    in
      if i = 0 then
        (case asDir (#leftBc spec) of
           SOME f => SOME f
         | NONE =>
             if j = 0 then asDir (#bottomBc spec)
             else if j = ny - 1 then asDir (#topBc spec)
             else NONE)
      else if i = nx - 1 then
        (case asDir (#rightBc spec) of
           SOME f => SOME f
         | NONE =>
             if j = 0 then asDir (#bottomBc spec)
             else if j = ny - 1 then asDir (#topBc spec)
             else NONE)
      else if j = 0 then asDir (#bottomBc spec)
      else if j = ny - 1 then asDir (#topBc spec)
      else NONE
    end

  (* Evaluate semi-discrete PDE RHS F(t, u) on all non-Dirichlet nodes, and 0 on Dirichlet nodes *)
  fun evalPatchRhs (ctx : string, pdeFn, npde : int, spec : patch_spec)
                   (t : real, uVec : RealVector.vector) : RealVector.vector =
    let
      val nx = #nx spec
      val ny = #ny spec
      val hx = #hx spec
      val hy = #hy spec
      val inv2Hx = 0.5 / hx
      val inv2Hy = 0.5 / hy
      val invHx2 = 1.0 / (hx * hx)
      val invHy2 = 1.0 / (hy * hy)
      val dim = nx * ny * npde
      val out = RealArray.array (dim, 0.0)

      fun getComp (i, j, c) = RealVector.sub (uVec, (j * nx + i) * npde + c)
      fun getNode (i, j) = RealVector.tabulate (npde, fn c => getComp (i, j, c))

      fun derivX (i : int, j : int, x : real, y : real, uNode : RealVector.vector) : RealVector.vector * RealVector.vector =
        if i > 0 andalso i < nx - 1 then
          let
            val ux = RealVector.tabulate (npde, fn c => inv2Hx * (getComp (i + 1, j, c) - getComp (i - 1, j, c)))
            val uxx = RealVector.tabulate (npde, fn c => invHx2 * (getComp (i + 1, j, c) - 2.0 * getComp (i, j, c) + getComp (i - 1, j, c)))
          in (ux, uxx) end
        else if i = 0 then
          (case #leftBc spec of
             Neumann2d gFn =>
               let
                 val g = gFn (x, y, t)
                 val () = PdeInternal.checkVecLen (ctx ^ " leftBc", npde, g)
                 val ux = RealVector.tabulate (npde, fn c => ~(RealVector.sub (g, c)))
                 val uxx = RealVector.tabulate (npde, fn c =>
                   invHx2 * (2.0 * getComp (1, j, c) - 2.0 * getComp (0, j, c) + 2.0 * hx * RealVector.sub (g, c)))
               in (ux, uxx) end
           | Robin2d rFn =>
               let
                 val {alpha, beta, gamma} = rFn (x, y, t)
                 val ux = RealVector.tabulate (npde, fn c =>
                   let val bc = RealVector.sub (beta, c)
                   in if Real.abs bc < 1.0e~14 then 0.0
                      else (RealVector.sub (alpha, c) * RealVector.sub (uNode, c) - RealVector.sub (gamma, c)) / bc end)
                 val uxx = RealVector.tabulate (npde, fn c =>
                   invHx2 * (2.0 * getComp (1, j, c) - 2.0 * getComp (0, j, c) - 2.0 * hx * RealVector.sub (ux, c)))
               in (ux, uxx) end
           | Dirichlet2d _ => (PdeInternal.vecZero npde, PdeInternal.vecZero npde))
        else
          (case #rightBc spec of
             Neumann2d gFn =>
               let
                 val g = gFn (x, y, t)
                 val () = PdeInternal.checkVecLen (ctx ^ " rightBc", npde, g)
                 val ux = g
                 val uxx = RealVector.tabulate (npde, fn c =>
                   invHx2 * (2.0 * getComp (nx - 2, j, c) - 2.0 * getComp (nx - 1, j, c) + 2.0 * hx * RealVector.sub (g, c)))
               in (ux, uxx) end
           | Robin2d rFn =>
               let
                 val {alpha, beta, gamma} = rFn (x, y, t)
                 val ux = RealVector.tabulate (npde, fn c =>
                   let val bc = RealVector.sub (beta, c)
                   in if Real.abs bc < 1.0e~14 then 0.0
                      else (RealVector.sub (gamma, c) - RealVector.sub (alpha, c) * RealVector.sub (uNode, c)) / bc end)
                 val uxx = RealVector.tabulate (npde, fn c =>
                   invHx2 * (2.0 * getComp (nx - 2, j, c) - 2.0 * getComp (nx - 1, j, c) + 2.0 * hx * RealVector.sub (ux, c)))
               in (ux, uxx) end
           | Dirichlet2d _ => (PdeInternal.vecZero npde, PdeInternal.vecZero npde))

      fun derivY (i : int, j : int, x : real, y : real, uNode : RealVector.vector) : RealVector.vector * RealVector.vector =
        if j > 0 andalso j < ny - 1 then
          let
            val uy = RealVector.tabulate (npde, fn c => inv2Hy * (getComp (i, j + 1, c) - getComp (i, j - 1, c)))
            val uyy = RealVector.tabulate (npde, fn c => invHy2 * (getComp (i, j + 1, c) - 2.0 * getComp (i, j, c) + getComp (i, j - 1, c)))
          in (uy, uyy) end
        else if j = 0 then
          (case #bottomBc spec of
             Neumann2d gFn =>
               let
                 val g = gFn (x, y, t)
                 val () = PdeInternal.checkVecLen (ctx ^ " bottomBc", npde, g)
                 val uy = RealVector.tabulate (npde, fn c => ~(RealVector.sub (g, c)))
                 val uyy = RealVector.tabulate (npde, fn c =>
                   invHy2 * (2.0 * getComp (i, 1, c) - 2.0 * getComp (i, 0, c) + 2.0 * hy * RealVector.sub (g, c)))
               in (uy, uyy) end
           | Robin2d rFn =>
               let
                 val {alpha, beta, gamma} = rFn (x, y, t)
                 val uy = RealVector.tabulate (npde, fn c =>
                   let val bc = RealVector.sub (beta, c)
                   in if Real.abs bc < 1.0e~14 then 0.0
                      else (RealVector.sub (alpha, c) * RealVector.sub (uNode, c) - RealVector.sub (gamma, c)) / bc end)
                 val uyy = RealVector.tabulate (npde, fn c =>
                   invHy2 * (2.0 * getComp (i, 1, c) - 2.0 * getComp (i, 0, c) - 2.0 * hy * RealVector.sub (uy, c)))
               in (uy, uyy) end
           | Dirichlet2d _ => (PdeInternal.vecZero npde, PdeInternal.vecZero npde))
        else
          (case #topBc spec of
             Neumann2d gFn =>
               let
                 val g = gFn (x, y, t)
                 val () = PdeInternal.checkVecLen (ctx ^ " topBc", npde, g)
                 val uy = g
                 val uyy = RealVector.tabulate (npde, fn c =>
                   invHy2 * (2.0 * getComp (i, ny - 2, c) - 2.0 * getComp (i, ny - 1, c) + 2.0 * hy * RealVector.sub (g, c)))
               in (uy, uyy) end
           | Robin2d rFn =>
               let
                 val {alpha, beta, gamma} = rFn (x, y, t)
                 val uy = RealVector.tabulate (npde, fn c =>
                   let val bc = RealVector.sub (beta, c)
                   in if Real.abs bc < 1.0e~14 then 0.0
                      else (RealVector.sub (gamma, c) - RealVector.sub (alpha, c) * RealVector.sub (uNode, c)) / bc end)
                 val uyy = RealVector.tabulate (npde, fn c =>
                   invHy2 * (2.0 * getComp (i, ny - 2, c) - 2.0 * getComp (i, ny - 1, c) + 2.0 * hy * RealVector.sub (uy, c)))
               in (uy, uyy) end
           | Dirichlet2d _ => (PdeInternal.vecZero npde, PdeInternal.vecZero npde))

      fun loopJ j =
        if j >= ny then ()
        else
          let
            val y = #yMin spec + Real.fromInt j * hy
            fun loopI i =
              if i >= nx then ()
              else
                let
                  val x = #xMin spec + Real.fromInt i * hx
                  val base = (j * nx + i) * npde
                in
                  case isDirichletOnEdge (spec, i, j) of
                    SOME _ => loopI (i + 1)
                  | NONE =>
                      let
                        val uNode = getNode (i, j)
                        val (ux, uxx) = derivX (i, j, x, y, uNode)
                        val (uy, uyy) = derivY (i, j, x, y, uNode)
                        val fv = pdeFn {x = x, y = y, t = t, u = uNode, ux = ux, uy = uy, uxx = uxx, uyy = uyy}
                        val () = PdeInternal.checkVecLen (ctx ^ " pde", npde, fv)
                        fun lp c = if c >= npde then () else (
                          RealArray.update (out, base + c, RealVector.sub (fv, c)); lp (c + 1))
                      in
                        lp 0; loopI (i + 1)
                      end
                end
          in
            loopI 0; loopJ (j + 1)
          end
      val () = loopJ 0
    in
      RealArray.vector out
    end

  (* Enforce Dirichlet values directly on vector uVec at time t *)
  fun applyDirichletVals (ctx : string, npde : int, spec : patch_spec, t : real, uVec : RealVector.vector) : RealVector.vector =
    let
      val nx = #nx spec
      val ny = #ny spec
      val hx = #hx spec
      val hy = #hy spec
      val arr = RealArray.tabulate (nx * ny * npde, fn k => RealVector.sub (uVec, k))
      fun loopJ j =
        if j >= ny then ()
        else
          let
            val y = #yMin spec + Real.fromInt j * hy
            fun loopI i =
              if i >= nx then ()
              else
                let val x = #xMin spec + Real.fromInt i * hx
                in
                  case isDirichletOnEdge (spec, i, j) of
                    NONE => loopI (i + 1)
                  | SOME gFn =>
                      let
                        val g = gFn (x, y, t)
                        val () = PdeInternal.checkVecLen (ctx ^ " dirichlet", npde, g)
                        val base = (j * nx + i) * npde
                        fun lp c = if c >= npde then () else (
                          RealArray.update (arr, base + c, RealVector.sub (g, c)); lp (c + 1))
                      in lp 0; loopI (i + 1) end
                end
          in loopI 0; loopJ (j + 1) end
      val () = loopJ 0
    in
      RealArray.vector arr
    end

  (* Exact 5-color sparse assembly of M = alphaDiag * I - betaJac * J(t, u)
     with Dirichlet rows set to the identity row (1 on diagonal, 0 off-diagonal). *)
  fun assembleShiftedJac (ctx : string, pdeFn, npde : int, spec : patch_spec,
                          t : real, uVec : RealVector.vector, f0 : RealVector.vector,
                          alphaDiag : real, betaJac : real) : SparseMat.f64 =
    let
      val nx = #nx spec
      val ny = #ny spec
      val dim = nx * ny * npde
      val builder = SparseBuild.CooBuilder.create TensorDtype.f64 (dim, dim)
      val uWork = RealArray.tabulate (dim, fn k => RealVector.sub (uVec, k))
      val hArr = RealArray.array (dim, 0.0)

      (* Add identity rows for Dirichlet nodes, and diagonal alphaDiag for interior/Neumann/Robin *)
      fun addDiags j =
        if j >= ny then ()
        else
          let
            fun lpI i =
              if i >= nx then ()
              else
                let
                  val isDir = Option.isSome (isDirichletOnEdge (spec, i, j))
                  val base = (j * nx + i) * npde
                  val dVal = if isDir then 1.0 else alphaDiag
                  fun lpC c = if c >= npde then () else (
                    SparseBuild.CooBuilder.push (builder, base + c, base + c, dVal); lpC (c + 1))
                in lpC 0; lpI (i + 1) end
          in lpI 0; addDiags (j + 1) end
      val () = addDiags 0

      (* Exact 5-color distance-2 coloring: color(i, j) = (i + 2*j) mod 5 *)
      fun colorPass (colId : int, comp : int) =
        if colId >= 5 then ()
        else if comp >= npde then colorPass (colId + 1, 0)
        else
          let
            fun pertJ j =
              if j >= ny then ()
              else
                let
                  fun pertI i =
                    if i >= nx then ()
                    else (
                      if (i + 2 * j) mod 5 = colId then
                        let
                          val idx = (j * nx + i) * npde + comp
                          val ui = RealVector.sub (uVec, idx)
                          val hi = PdeInternal.sqrtEps * Real.max (1.0, Real.abs ui)
                        in
                          RealArray.update (hArr, idx, hi);
                          RealArray.update (uWork, idx, ui + hi)
                        end
                      else ();
                      pertI (i + 1)
                    )
                in pertI 0; pertJ (j + 1) end
            val () = pertJ 0
            val fp = evalPatchRhs (ctx, pdeFn, npde, spec) (t, RealArray.vector uWork)
            val offsets = [(0, 0), (~1, 0), (1, 0), (0, ~1), (0, 1)]
            fun fillJ j =
              if j >= ny then ()
              else
                let
                  fun fillI i =
                    if i >= nx then ()
                    else (
                      if (i + 2 * j) mod 5 = colId then
                        let
                          val colIdx = (j * nx + i) * npde + comp
                          val hi = RealArray.sub (hArr, colIdx)
                          val () = RealArray.update (uWork, colIdx, RealVector.sub (uVec, colIdx))
                        in
                          List.app (fn (di, dj) =>
                            let
                              val ri = i + di
                              val rj = j + dj
                            in
                              if ri >= 0 andalso ri < nx andalso rj >= 0 andalso rj < ny
                                 andalso not (Option.isSome (isDirichletOnEdge (spec, ri, rj))) then
                                let
                                  val rowBase = (rj * nx + ri) * npde
                                  fun lpC rComp =
                                    if rComp >= npde then ()
                                    else
                                      let
                                        val rIdx = rowBase + rComp
                                        val df = (RealVector.sub (fp, rIdx) - RealVector.sub (f0, rIdx)) / hi
                                        val entry = ~betaJac * df
                                      in
                                        if Real.abs entry > 0.0 then
                                          SparseBuild.CooBuilder.push (builder, rIdx, colIdx, entry)
                                        else ();
                                        lpC (rComp + 1)
                                      end
                                in lpC 0 end
                              else ()
                            end) offsets
                        end
                      else ();
                      fillI (i + 1)
                    )
                in fillI 0; fillJ (j + 1) end
            val () = fillJ 0
          in
            colorPass (colId, comp + 1)
          end
      val () = colorPass (0, 0)
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum builder
    end

  (* Advance one patch from tPrev to tNext using BDF1/BDF2 or L-stable ROS2 over SparseLu *)
  fun advancePatchStep (ctx : string, opts : options, pdeFn, npde : int, spec : patch_spec,
                        tPrev : real, tNext : real, uPrev : RealVector.vector,
                        uPrev2Opt : RealVector.vector option) : RealVector.vector =
    let
      val dt = tNext - tPrev
      val nx = #nx spec
      val ny = #ny spec
      val dim = nx * ny * npde
      val luOpts = SparseLu.defaultOptions
    in
      case #method opts of
        Rosenbrock2 =>
          let
            val gamma = 1.0 - 1.0 / Math.sqrt 2.0
            val u0 = applyDirichletVals (ctx, npde, spec, tPrev, uPrev)
            val f0 = evalPatchRhs (ctx, pdeFn, npde, spec) (tPrev, u0)
            (* Approximate time derivative Ft for non-autonomous forcing/BCs *)
            val epsT = PdeInternal.sqrtEps * Real.max (1.0, Real.abs tPrev + dt)
            val uT = applyDirichletVals (ctx, npde, spec, tPrev + epsT, u0)
            val fT = evalPatchRhs (ctx, pdeFn, npde, spec) (tPrev + epsT, uT)
            val dfDt = RealVector.tabulate (dim, fn k => (RealVector.sub (fT, k) - RealVector.sub (f0, k)) / epsT)

            val wMat = assembleShiftedJac (ctx, pdeFn, npde, spec, tPrev, u0, f0, 1.0, gamma * dt)
            val sym = PdeInternal.wrapSparse (ctx, fn () => SparseLu.analyze luOpts wMat)
            val fac = PdeInternal.wrapSparse (ctx, fn () => SparseLu.factorize (sym, wMat))

            val rhs1 = RealVector.tabulate (dim, fn k =>
              RealVector.sub (f0, k) + gamma * dt * RealVector.sub (dfDt, k))
            val k1 = Tensor.toRealVector (PdeInternal.wrapSparse (ctx, fn () =>
              SparseLu.solveVec (fac, Tensor.fromRealVector ([dim], rhs1))))

            val uMid = applyDirichletVals (ctx, npde, spec, tNext,
              RealVector.tabulate (dim, fn k => RealVector.sub (u0, k) + dt * RealVector.sub (k1, k)))
            val f1 = evalPatchRhs (ctx, pdeFn, npde, spec) (tNext, uMid)
            val rhs2 = RealVector.tabulate (dim, fn k =>
              RealVector.sub (f1, k) - 2.0 * RealVector.sub (k1, k) - gamma * dt * RealVector.sub (dfDt, k))
            val k2 = Tensor.toRealVector (PdeInternal.wrapSparse (ctx, fn () =>
              SparseLu.solveVec (fac, Tensor.fromRealVector ([dim], rhs2))))

            val uRaw = RealVector.tabulate (dim, fn k =>
              RealVector.sub (u0, k) + dt * (1.5 * RealVector.sub (k1, k) + 0.5 * RealVector.sub (k2, k)))
            val uFin = applyDirichletVals (ctx, npde, spec, tNext, uRaw)
            val () = PdeInternal.checkFiniteVec (ctx ^ " ROS2", uFin)
          in
            uFin
          end
      | Bdf2 =>
          let
            (* BDF2: (3 u^{n+1} - 4 u^n + u^{n-1}) / (2 dt) = F(tNext, u^{n+1})
               Step 0 (uPrev2Opt = NONE): BDF1 (u^{n+1} - u^n) / dt = F(tNext, u^{n+1}) *)
            val (alphaDiag, betaJac, histVec) =
              case uPrev2Opt of
                NONE => (1.0, dt, uPrev)
              | SOME uPrev2 =>
                  (1.5, dt,
                   RealVector.tabulate (dim, fn k =>
                     2.0 * RealVector.sub (uPrev, k) - 0.5 * RealVector.sub (uPrev2, k)))
            val uStart = applyDirichletVals (ctx, npde, spec, tNext, uPrev)
            val dirVals = applyDirichletVals (ctx, npde, spec, tNext, PdeInternal.vecZero dim)

            fun evalNonlinRes (uCur : RealVector.vector) : RealVector.vector * RealVector.vector =
              let
                val fCur = evalPatchRhs (ctx, pdeFn, npde, spec) (tNext, uCur)
                val r = RealVector.tabulate (dim, fn k =>
                  let
                    val node = k div npde
                    val j = node div nx
                    val i = node mod nx
                  in
                    if Option.isSome (isDirichletOnEdge (spec, i, j)) then
                      RealVector.sub (uCur, k) - RealVector.sub (dirVals, k)
                    else
                      alphaDiag * RealVector.sub (uCur, k) - RealVector.sub (histVec, k) - betaJac * RealVector.sub (fCur, k)
                  end)
              in (r, fCur) end

            fun newton (iter : int, uCur : RealVector.vector) : RealVector.vector =
              let
                val (res, fCur) = evalNonlinRes uCur
                val resNorm = PdeInternal.vecNormInf res
              in
                if resNorm <= #newtonTol opts then uCur
                else if iter >= #maxNewtonIter opts then
                  PdeError.fail (PdeError.ConvergenceFailure,
                    ctx ^ ": BDF2 Newton did not converge (residual=" ^ Real.toString resNorm ^ ")")
                else
                  let
                    val jMat = assembleShiftedJac (ctx, pdeFn, npde, spec, tNext, uCur, fCur, alphaDiag, betaJac)
                    val negRes = RealVector.tabulate (dim, fn k => ~(RealVector.sub (res, k)))
                    val delta = Tensor.toRealVector (PdeInternal.wrapSparse (ctx, fn () =>
                      SparseLu.solve luOpts (jMat, Tensor.fromRealVector ([dim], negRes))))
                    val uNext = RealVector.tabulate (dim, fn k =>
                      RealVector.sub (uCur, k) + RealVector.sub (delta, k))
                    val () = PdeInternal.checkFiniteVec (ctx ^ " BDF2", uNext)
                  in
                    newton (iter + 1, uNext)
                  end
              end
          in
            newton (0, uStart)
          end
    end

  (* ---- Spatial Curvature Monitor & Trompert-Verwer ALUGR Nested Patch Builder ---- *)

  fun findFlaggedBox (spec : patch_spec, npde : int, uVec : RealVector.vector, spaceTol : real)
                     : (int * int * int * int) option =
    let
      val nx = #nx spec
      val ny = #ny spec
      fun getC (i, j, c) = RealVector.sub (uVec, (j * nx + i) * npde + c)
      fun scan (j, i, found, iMin, iMax, jMin, jMax) =
        if j >= ny - 1 then
          if not found then NONE
          else
            let
              (* Add 1-cell safety buffer around flagged region *)
              val loI = Int.max (0, iMin - 1)
              val hiI = Int.min (nx - 1, iMax + 1)
              val loJ = Int.max (0, jMin - 1)
              val hiJ = Int.min (ny - 1, jMax + 1)
            in
              if hiI - loI >= 2 andalso hiJ - loJ >= 2 then SOME (loI, hiI, loJ, hiJ)
              else NONE
            end
        else if i >= nx - 1 then
          scan (j + 1, 1, found, iMin, iMax, jMin, jMax)
        else
          let
            fun maxCurv (c, m) =
              if c >= npde then m
              else
                let
                  val uC = getC (i, j, c)
                  val dxx = Real.abs (getC (i + 1, j, c) - 2.0 * uC + getC (i - 1, j, c))
                  val dyy = Real.abs (getC (i, j + 1, c) - 2.0 * uC + getC (i, j - 1, c))
                  val mon = dxx + dyy
                in maxCurv (c + 1, if mon > m then mon else m) end
            val m = maxCurv (0, 0.0)
          in
            if m > spaceTol then
              if not found then scan (j, i + 1, true, i, i, j, j)
              else scan (j, i + 1, true, Int.min (iMin, i), Int.max (iMax, i), Int.min (jMin, j), Int.max (jMax, j))
            else scan (j, i + 1, found, iMin, iMax, jMin, jMax)
          end
    in
      scan (1, 1, false, nx, 0, ny, 0)
    end

  fun solveWithInit (ctx : string, opts : options, prob : problem, initFn : real * real -> RealVector.vector) : solution =
    let
      val lim = PdeInternal.resolveLimits (#limits opts)
      val npde = #numPde prob
      val nx = #nx prob
      val ny = #ny prob
      val () = PdeInternal.checkComponents (lim, ctx, npde)
      val () = PdeInternal.checkSpan (ctx ^ " x", #xMin prob, #xMax prob)
      val () = PdeInternal.checkSpan (ctx ^ " y", #yMin prob, #yMax prob)
      val () =
        if nx < 3 orelse ny < 3 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": nx and ny must be at least 3")
        else ()
      val () = PdeInternal.checkGridNodes (lim, ctx, nx * ny)
      val () = PdeInternal.checkTimeSteps (lim, ctx, #numSteps opts)
      val () = PdeInternal.checkLevels (lim, ctx, #maxLevels opts)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t0", #t0 prob)
      val () = PdeInternal.checkFiniteReal (ctx ^ " t1", #t1 prob)
      val () =
        if #t1 prob < #t0 prob then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": t1 must be >= t0")
        else if not (Real.isFinite (#spaceTol opts)) orelse #spaceTol opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": spaceTol must be positive")
        else if not (Real.isFinite (#newtonTol opts)) orelse #newtonTol opts <= 0.0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": newtonTol must be positive")
        else if #maxNewtonIter opts <= 0 then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": maxNewtonIter must be positive")
        else ()
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (nx * ny * npde * 128))

      val hx = (#xMax prob - #xMin prob) / Real.fromInt (nx - 1)
      val hy = (#yMax prob - #yMin prob) / Real.fromInt (ny - 1)
      val baseSpec : patch_spec = {
        xMin = #xMin prob, xMax = #xMax prob,
        yMin = #yMin prob, yMax = #yMax prob,
        nx = nx, ny = ny, hx = hx, hy = hy,
        leftBc = #leftBc prob, rightBc = #rightBc prob,
        bottomBc = #bottomBc prob, topBc = #topBc prob
      }

      val uInitArr = RealArray.array (nx * ny * npde, 0.0)
      fun fillInit j =
        if j >= ny then ()
        else
          let
            val y = #yMin prob + Real.fromInt j * hy
            fun lpI i =
              if i >= nx then ()
              else
                let
                  val x = #xMin prob + Real.fromInt i * hx
                  val v = initFn (x, y)
                  val () = PdeInternal.checkVecLen (ctx ^ " u0", npde, v)
                  val base = (j * nx + i) * npde
                  fun lpC c = if c >= npde then () else (
                    RealArray.update (uInitArr, base + c, RealVector.sub (v, c)); lpC (c + 1))
                in lpC 0; lpI (i + 1) end
          in lpI 0; fillInit (j + 1) end
      val () = fillInit 0
      val uInit = RealArray.vector uInitArr
    in
      if Real.== (#t1 prob, #t0 prob) then
        let
          val basePatch : grid_patch = {
            level = 0, xMin = #xMin prob, xMax = #xMax prob, yMin = #yMin prob, yMax = #yMax prob,
            nx = nx, ny = ny, hx = hx, hy = hy,
            values = Tensor.fromRealVector ([ny, nx, npde], uInit)
          }
          val patches = Vector.fromList [basePatch]
        in
          {
            method = #method opts,
            t0 = #t0 prob,
            tEnd = #t1 prob,
            numPde = npde,
            baseGrid = basePatch,
            patches = patches,
            maxLevelUsed = 0,
            steps = 0,
            evalAt = makeEvaluator (basePatch, patches, npde)
          }
        end
      else
        let
          val nSteps = #numSteps opts
          val dt = (#t1 prob - #t0 prob) / Real.fromInt nSteps

          (* Recursive ALUGR refinement of a patch from tPrev to tNext *)
          fun refineAndInject (lev : int, parentSpec : patch_spec,
                               uParPrev : RealVector.vector, uParNext : RealVector.vector,
                               tPrev : real, tNext : real,
                               prevFineOpt : (grid_patch * RealVector.vector) option)
                              : RealVector.vector * grid_patch list =
            if lev + 1 >= #maxLevels opts then (uParNext, [])
            else
              case findFlaggedBox (parentSpec, npde, uParNext, #spaceTol opts) of
                NONE => (uParNext, [])
              | SOME (loI, hiI, loJ, hiJ) =>
                  let
                    val fnx = 2 * (hiI - loI) + 1
                    val fny = 2 * (hiJ - loJ) + 1
                    val totalFineNodes = fnx * fny
                  in
                    if totalFineNodes > #maxGridNodes lim then (uParNext, [])
                    else
                      let
                        val fxMin = #xMin parentSpec + Real.fromInt loI * #hx parentSpec
                        val fxMax = #xMin parentSpec + Real.fromInt hiI * #hx parentSpec
                        val fyMin = #yMin parentSpec + Real.fromInt loJ * #hy parentSpec
                        val fyMax = #yMin parentSpec + Real.fromInt hiJ * #hy parentSpec
                        val fhx = 0.5 * #hx parentSpec
                        val fhy = 0.5 * #hy parentSpec

                        (* Coarse interface Dirichlet interpolation in space & time *)
                        fun coarseInterpBc (x : real, y : real, t : real) : RealVector.vector =
                          let
                            val s = if tNext > tPrev then Real.max (0.0, Real.min (1.0, (t - tPrev) / (tNext - tPrev))) else 1.0
                            val v0 = evalPatchRaw (#xMin parentSpec, #hx parentSpec, #yMin parentSpec, #hy parentSpec,
                                                   #nx parentSpec, #ny parentSpec, npde, uParPrev) (x, y)
                            val v1 = evalPatchRaw (#xMin parentSpec, #hx parentSpec, #yMin parentSpec, #hy parentSpec,
                                                   #nx parentSpec, #ny parentSpec, npde, uParNext) (x, y)
                          in
                            RealVector.tabulate (npde, fn c =>
                              (1.0 - s) * RealVector.sub (v0, c) + s * RealVector.sub (v1, c))
                          end

                        val fLeftBc = if loI = 0 then #leftBc parentSpec else Dirichlet2d coarseInterpBc
                        val fRightBc = if hiI = #nx parentSpec - 1 then #rightBc parentSpec else Dirichlet2d coarseInterpBc
                        val fBottomBc = if loJ = 0 then #bottomBc parentSpec else Dirichlet2d coarseInterpBc
                        val fTopBc = if hiJ = #ny parentSpec - 1 then #topBc parentSpec else Dirichlet2d coarseInterpBc

                        val fineSpec : patch_spec = {
                          xMin = fxMin, xMax = fxMax, yMin = fyMin, yMax = fyMax,
                          nx = fnx, ny = fny, hx = fhx, hy = fhy,
                          leftBc = fLeftBc, rightBc = fRightBc,
                          bottomBc = fBottomBc, topBc = fTopBc
                        }

                        (* Initialize fine patch from previous step fine patch where overlapping, else parent *)
                        val fPrevArr = RealArray.array (fnx * fny * npde, 0.0)
                        fun fillF j =
                          if j >= fny then ()
                          else
                            let
                              val y = fyMin + Real.fromInt j * fhy
                              fun lpI i =
                                if i >= fnx then ()
                                else
                                  let
                                    val x = fxMin + Real.fromInt i * fhx
                                    val v =
                                      case prevFineOpt of
                                        SOME (pf, pfVec) =>
                                          if pointInPatch pf (x, y) then
                                            evalPatchRaw (#xMin pf, #hx pf, #yMin pf, #hy pf, #nx pf, #ny pf, npde, pfVec) (x, y)
                                          else
                                            evalPatchRaw (#xMin parentSpec, #hx parentSpec, #yMin parentSpec, #hy parentSpec,
                                                          #nx parentSpec, #ny parentSpec, npde, uParPrev) (x, y)
                                      | NONE =>
                                          evalPatchRaw (#xMin parentSpec, #hx parentSpec, #yMin parentSpec, #hy parentSpec,
                                                        #nx parentSpec, #ny parentSpec, npde, uParPrev) (x, y)
                                    val base = (j * fnx + i) * npde
                                    fun lpC c = if c >= npde then () else (
                                      RealArray.update (fPrevArr, base + c, RealVector.sub (v, c)); lpC (c + 1))
                                  in lpC 0; lpI (i + 1) end
                            in lpI 0; fillF (j + 1) end
                        val () = fillF 0
                        val uFinePrev = RealArray.vector fPrevArr
                        val uFineStep = advancePatchStep (ctx, opts, #pde prob, npde, fineSpec, tPrev, tNext, uFinePrev, NONE)

                        (* Recurse to deeper refinement levels if configured *)
                        val (uFineRefined, childPatches) =
                          refineAndInject (lev + 1, fineSpec, uFinePrev, uFineStep, tPrev, tNext, NONE)

                        val finePatch : grid_patch = {
                          level = lev + 1,
                          xMin = fxMin, xMax = fxMax, yMin = fyMin, yMax = fyMax,
                          nx = fnx, ny = fny, hx = fhx, hy = fhy,
                          values = Tensor.fromRealVector ([fny, fnx, npde], uFineRefined)
                        }

                        (* Inject fine interior nodes back onto coinciding parent grid nodes *)
                        val parOut = RealArray.tabulate (RealVector.length uParNext, fn k => RealVector.sub (uParNext, k))
                        val pnx = #nx parentSpec
                        fun injJ dj =
                          if dj > hiJ - loJ then ()
                          else
                            let
                              val pj = loJ + dj
                              val fj = 2 * dj
                              fun injI di =
                                if di > hiI - loI then ()
                                else
                                  let
                                    val pi = loI + di
                                    val fi = 2 * di
                                  in
                                    if pi > 0 andalso pi < #nx parentSpec - 1 andalso pj > 0 andalso pj < #ny parentSpec - 1 then
                                      let
                                        val pBase = (pj * pnx + pi) * npde
                                        val fBase = (fj * fnx + fi) * npde
                                        fun lpC c = if c >= npde then () else (
                                          RealArray.update (parOut, pBase + c, RealVector.sub (uFineRefined, fBase + c));
                                          lpC (c + 1))
                                      in lpC 0 end
                                    else ();
                                    injI (di + 1)
                                  end
                            in injI 0; injJ (dj + 1) end
                        val () = injJ 0
                      in
                        (RealArray.vector parOut, finePatch :: childPatches)
                      end
                  end

          fun timeLoop (step : int, uPrev : RealVector.vector, uPrev2Opt : RealVector.vector option,
                        prevL1Opt : (grid_patch * RealVector.vector) option, lastPatches : grid_patch list,
                        maxLevSeen : int) =
            if step >= nSteps then (uPrev, lastPatches, maxLevSeen)
            else
              let
                val tPrev = #t0 prob + Real.fromInt step * dt
                val tNext = if step = nSteps - 1 then #t1 prob else tPrev + dt
                val uBaseRaw = advancePatchStep (ctx, opts, #pde prob, npde, baseSpec, tPrev, tNext, uPrev, uPrev2Opt)
                val (uBaseInj, finePatches) =
                  refineAndInject (0, baseSpec, uPrev, uBaseRaw, tPrev, tNext, prevL1Opt)
                val nextL1 =
                  case finePatches of
                    p1 :: _ => SOME (p1, Tensor.toRealVector (#values p1))
                  | [] => NONE
                val stepMaxLev =
                  List.foldl (fn (p, m) => Int.max (m, #level p)) maxLevSeen finePatches
              in
                timeLoop (step + 1, uBaseInj, SOME uPrev, nextL1, finePatches, stepMaxLev)
              end

          val (uFinal, finePatches, maxLev) = timeLoop (0, uInit, NONE, NONE, [], 0)
          val basePatch : grid_patch = {
            level = 0, xMin = #xMin prob, xMax = #xMax prob, yMin = #yMin prob, yMax = #yMax prob,
            nx = nx, ny = ny, hx = hx, hy = hy,
            values = Tensor.fromRealVector ([ny, nx, npde], uFinal)
          }
          val allPatches = Vector.fromList (basePatch :: finePatches)
        in
          {
            method = #method opts,
            t0 = #t0 prob,
            tEnd = #t1 prob,
            numPde = npde,
            baseGrid = basePatch,
            patches = allPatches,
            maxLevelUsed = maxLev,
            steps = nSteps,
            evalAt = makeEvaluator (basePatch, allPatches, npde)
          }
        end
    end

  fun solve (opts : options) (prob : problem) : solution =
    solveWithInit ("Pde2dMol.solve", opts, prob, #u0 prob)

  fun continue (opts : options) (prev : solution) {t1 : real, prob : problem} : solution =
    let
      val ctx = "Pde2dMol.continue"
      val () =
        if #numPde prev <> #numPde prob then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": numPde mismatch with previous solution")
        else if t1 < #tEnd prev then
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": continuation t1 must be >= #tEnd prev")
        else ()
      val contProb : problem = {
        numPde = #numPde prob,
        xMin = #xMin prob, xMax = #xMax prob,
        yMin = #yMin prob, yMax = #yMax prob,
        nx = #nx prob, ny = #ny prob,
        t0 = #tEnd prev,
        t1 = t1,
        pde = #pde prob,
        u0 = #evalAt prev,
        leftBc = #leftBc prob,
        rightBc = #rightBc prob,
        bottomBc = #bottomBc prob,
        topBc = #topBc prob
      }
    in
      solveWithInit (ctx, opts, contProb, #evalAt prev)
    end
end
