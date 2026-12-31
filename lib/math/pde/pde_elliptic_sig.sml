(* 2D and 3D steady-state elliptic PDE solvers: O(N log N) FFT/DCT/DST fast
   Poisson and Helmholtz solvers, Stone's Strongly Implicit Procedure (SIP)
   for 5-point 2D and 7-point 3D stencils, geometric Red-Black Gauss-Seidel
   V/W-cycle multigrid, and Algebraic Multigrid (`SparsePrecond` + `SparseKrylov`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` (`d03ea`, `d03eb`, `d03ec`, `d03ed`,
   `d03ee`, `d03ef`, `d03fa`, `d03ua`). *)
signature PDE_ELLIPTIC =
sig
  (* ---- Boundary, cycle, and solver method types ---- *)

  (* Separable per-axis boundary condition type for O(N log N) FFT/DCT/DST solvers. *)
  datatype fast_bc =
      FastDirichlet (* Prescribed Dirichlet values on both ends of the axis (DST-I interior solve). *)
    | FastNeumann   (* Prescribed outward normal flux on both ends of the axis (DCT-I solve). *)
    | FastPeriodic  (* Periodic wrap-around boundary condition along the axis (FFT solve). *)

  (* Boundary condition on one face of a general 2D elliptic domain. *)
  datatype bc_2d =
      Dirichlet2d of real * real -> real
      (* Essential condition `u(x, y) = g(x, y)`. *)
    | Neumann2d of real * real -> real
      (* Outward normal derivative `du/dn(x, y) = g(x, y)`. *)
    | Robin2d of real * real -> {alpha : real, beta : real, gamma : real}
      (* Robin condition `alpha * u + beta * du/dn = gamma`. *)

  (* Boundary condition on one face of a general 3D elliptic domain. *)
  datatype bc_3d =
      Dirichlet3d of real * real * real -> real
      (* Essential condition `u(x, y, z) = g(x, y, z)`. *)
    | Neumann3d of real * real * real -> real
      (* Outward normal derivative `du/dn(x, y, z) = g(x, y, z)`. *)
    | Robin3d of real * real * real -> {alpha : real, beta : real, gamma : real}
      (* Robin condition `alpha * u + beta * du/dn = gamma`. *)

  (* Multigrid cycling strategy for geometric multigrid solvers. *)
  datatype mg_cycle =
      VCycle (* Standard V-cycle visiting each coarse grid once per level. *)
    | WCycle (* W-cycle visiting each coarse grid twice per level for sharper convergence. *)

  (* Linear solver backend for general variable-coefficient 2D/3D elliptic systems. *)
  datatype elliptic_solver =
      GeometricMg of mg_cycle (* Geometric Red-Black Gauss-Seidel V/W-cycle multigrid. *)
    | AlgebraicMg             (* Algebraic Multigrid (SparsePrecond.setupAmg) + Krylov acceleration. *)
    | StoneSip                (* Stone's Strongly Implicit Procedure (5-point 2D or 7-point 3D). *)
    | DirectSparse            (* Direct sparse LU/Cholesky factorization (SparseDirect.solve). *)

  (* Configuration for Stone's Strongly Implicit Procedure (`d03ea`, `d03eb`, `d03ec`). *)
  type sip_options = {
    alpha : real,
    cyclicAlpha : bool,
    omega : real,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  (* Configuration for geometric multigrid, AMG, or direct general elliptic solvers. *)
  type mg_options = {
    solver : elliptic_solver,
    preSmooth : int,
    postSmooth : int,
    tol : real,
    maxIter : int,
    limits : PdeLimits.t option
  }

  (* 2D 5-point stencil system `aS u_{i,j-1} + aW u_{i-1,j} + aP u_{i,j} + aE u_{i+1,j} + aN u_{i,j+1} = rhs`. *)
  type stencil_2d = {
    nx : int,
    ny : int,
    aS : Tensor.f64,
    aW : Tensor.f64,
    aP : Tensor.f64,
    aE : Tensor.f64,
    aN : Tensor.f64,
    rhs : Tensor.f64
  }

  (* 3D 7-point stencil system over `[nz, ny, nx]` tensors `aB, aS, aW, aP, aE, aN, aT` and `rhs`. *)
  type stencil_3d = {
    nx : int,
    ny : int,
    nz : int,
    aB : Tensor.f64,
    aS : Tensor.f64,
    aW : Tensor.f64,
    aP : Tensor.f64,
    aE : Tensor.f64,
    aN : Tensor.f64,
    aT : Tensor.f64,
    rhs : Tensor.f64
  }

  (* General 2D variable-coefficient elliptic PDE `-div(a grad u) + bx u_x + by u_y + c u = f`. *)
  type elliptic_2d = {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    a : real * real -> real,
    bx : real * real -> real,
    by : real * real -> real,
    c : real * real -> real,
    f : real * real -> real,
    leftBc : bc_2d,
    rightBc : bc_2d,
    bottomBc : bc_2d,
    topBc : bc_2d
  }

  (* General 3D variable-coefficient elliptic PDE `-div(a grad u) + bx u_x + by u_y + bz u_z + c u = f`. *)
  type elliptic_3d = {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    zMin : real,
    zMax : real,
    nx : int,
    ny : int,
    nz : int,
    a : real * real * real -> real,
    bx : real * real * real -> real,
    by : real * real * real -> real,
    bz : real * real * real -> real,
    c : real * real * real -> real,
    f : real * real * real -> real,
    xMinBc : bc_3d,
    xMaxBc : bc_3d,
    yMinBc : bc_3d,
    yMaxBc : bc_3d,
    zMinBc : bc_3d,
    zMaxBc : bc_3d
  }

  (* Result of a 2D elliptic PDE solve with `[ny, nx]` solution tensor and convergence diagnostics. *)
  type result_2d = {
    method : string,
    nx : int,
    ny : int,
    u : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  (* Result of a 3D elliptic PDE solve with `[nz, ny, nx]` solution tensor and convergence diagnostics. *)
  type result_3d = {
    method : string,
    nx : int,
    ny : int,
    nz : int,
    u : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  (* ---- Default configurations ---- *)

  (* Default Stone SIP options (`alpha = 0.92`, `cyclicAlpha = true`, `omega = 1.0`, `tol = 1e-10`, `maxIter = 500`). *)
  val defaultSipOptions : sip_options

  (* Default general elliptic options (`GeometricMg VCycle`, `preSmooth = 2`, `postSmooth = 2`, `tol = 1e-10`, `maxIter = 200`). *)
  val defaultMgOptions : mg_options

  (* ---- 2D and 3D O(N log N) FFT/DCT/DST Fast Poisson & Helmholtz ---- *)

  (* `solveFastPoisson2d spec` solves `-Delta u + lambda * u = f` on a 2D grid in O(N log N).

     Uses DST-I for `FastDirichlet`, DCT-I for `FastNeumann`, and FFT for `FastPeriodic`
     axes via `lib/fft`, lifting optional inhomogeneous boundary values into `f`.

     Raises: `PdeError.Error` on invalid grid dimensions, `SingularSystem` resonance, non-finite inputs, or limits.

     Equivalents: NAG Mark 31.1 `d03fa` (2D slice). *)
  val solveFastPoisson2d : {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    nx : int,
    ny : int,
    lambda : real,
    xBc : fast_bc,
    yBc : fast_bc,
    rhs : Tensor.f64,
    xMinVals : RealVector.vector option,
    xMaxVals : RealVector.vector option,
    yMinVals : RealVector.vector option,
    yMaxVals : RealVector.vector option,
    limits : PdeLimits.t option
  } -> result_2d

  (* `solveFastPoisson3d spec` solves `-Delta u + lambda * u = f` on a 3D grid in O(N log N).

     Uses separable DST-I, DCT-I, and FFT transforms along `z`, `y`, and `x` via `lib/fft`,
     lifting optional 2D face boundary tensors into `f` (`d03fa`).

     Raises: `PdeError.Error` on invalid dimensions, `SingularSystem` resonance, non-finite inputs, or limits.

     Equivalents: NAG Mark 31.1 `d03fa`. *)
  val solveFastPoisson3d : {
    xMin : real,
    xMax : real,
    yMin : real,
    yMax : real,
    zMin : real,
    zMax : real,
    nx : int,
    ny : int,
    nz : int,
    lambda : real,
    xBc : fast_bc,
    yBc : fast_bc,
    zBc : fast_bc,
    rhs : Tensor.f64,
    xMinFace : Tensor.f64 option,
    xMaxFace : Tensor.f64 option,
    yMinFace : Tensor.f64 option,
    yMaxFace : Tensor.f64 option,
    zMinFace : Tensor.f64 option,
    zMaxFace : Tensor.f64 option,
    limits : PdeLimits.t option
  } -> result_3d

  (* ---- Stone's Strongly Implicit Procedure (`SIP`) ---- *)

  (* `solveSip2d opts stencil` solves a 2D 5-point elliptic FD system via Stone's SIP (`d03ea`, `d03eb`).

     Raises: `PdeError.Error` on shape mismatch, singular pivot, non-finite inputs, or exceeded limits.

     Equivalents: NAG Mark 31.1 `d03ea`, `d03eb`. *)
  val solveSip2d : sip_options -> stencil_2d -> result_2d

  (* `solveSip3d opts stencil` solves a 3D 7-point elliptic FD system via Weinstein-Stone-Kwan 3D SIP (`d03ec`).

     Raises: `PdeError.Error` on shape mismatch, singular pivot, non-finite inputs, or exceeded limits.

     Equivalents: NAG Mark 31.1 `d03ec`. *)
  val solveSip3d : sip_options -> stencil_3d -> result_3d

  (* ---- General Variable-Coefficient 2D/3D Assembly, Multigrid & AMG ---- *)

  (* `assemble2d prob` discretizes general 2D elliptic PDE `prob` into a 5-point stencil and CSR matrix.

     Raises: `PdeError.Error` on invalid domain, boundary, non-finite coefficients, or exceeded limits.

     Equivalents: NAG Mark 31.1 `d03ee`, `d03ef`. *)
  val assemble2d : elliptic_2d -> {stencil : stencil_2d, matrix : SparseMat.f64, rhs : Tensor.f64}

  (* `assemble3d prob` discretizes general 3D elliptic PDE `prob` into a 7-point stencil and CSR matrix.

     Raises: `PdeError.Error` on invalid domain, boundary, non-finite coefficients, or exceeded limits. *)
  val assemble3d : elliptic_3d -> {stencil : stencil_3d, matrix : SparseMat.f64, rhs : Tensor.f64}

  (* `solve2d opts prob` solves general 2D elliptic PDE `prob` using geometric multigrid, AMG, SIP, or direct sparse LU.

     Raises: `PdeError.Error` on invalid options, domain, singularity, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03ed`, `d03eb`. *)
  val solve2d : mg_options -> elliptic_2d -> result_2d

  (* `solve3d opts prob` solves general 3D elliptic PDE `prob` using geometric multigrid, AMG, SIP, or direct sparse LU.

     Raises: `PdeError.Error` on invalid options, domain, singularity, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03ua`, `d03ec`. *)
  val solve3d : mg_options -> elliptic_3d -> result_3d

  (* `solveAmg opts {matrix, rhs, symmetric}` solves sparse elliptic system `matrix * x = rhs` via AMG-preconditioned Krylov.

     Uses SparsePrecond.setupAmg with SparseKrylov.cg when `symmetric = true` and
     SparseKrylov.gmres otherwise.

     Raises: `PdeError.Error` on invalid dimensions, non-finite inputs, or solver failure. *)
  val solveAmg : {
    tol : real,
    maxIter : int,
    amgOptions : SparsePrecond.amg_options option
  } -> {
    matrix : SparseMat.f64,
    rhs : Tensor.f64,
    symmetric : bool
  } -> {
    solution : Tensor.f64,
    residualNorm : real,
    iterations : int,
    converged : bool
  }
end
