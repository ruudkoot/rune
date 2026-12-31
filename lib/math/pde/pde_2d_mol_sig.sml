(* 2D time-dependent parabolic and convection-diffusion Method of Lines solver
   with Trompert-Verwer Adaptive Local Uniform Grid Refinement (ALUGR) nested
   patches coupled to implicit BDF2 and Rosenbrock time stepping over `SparseLu`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` (`d03ra`, `d03rb`). *)
signature PDE_2D_MOL =
sig
  (* ---- Boundary, time-stepper, and patch types ---- *)

  (* Boundary condition on one edge of the 2D rectangular domain `[xMin, xMax] x [yMin, yMax]`. *)
  datatype bc_2d =
      Dirichlet2d of real * real * real -> RealVector.vector
      (* Essential boundary condition `u(x, y, t) = g(x, y, t)`. *)
    | Neumann2d of real * real * real -> RealVector.vector
      (* Outward normal derivative `du/dn(x, y, t) = g(x, y, t)`. *)
    | Robin2d of real * real * real -> {
        alpha : RealVector.vector,
        beta : RealVector.vector,
        gamma : RealVector.vector
      }
      (* Robin boundary condition `alpha * u + beta * du/dn = gamma`. *)

  (* Implicit time-integration scheme for 2D parabolic MOL steps. *)
  datatype time_method =
      Bdf2        (* Second-order L-stable BDF2 with BDF1 startup and sparse Newton-LU solves. *)
    | Rosenbrock2 (* Two-stage L-stable linearly implicit ROS2 with one `SparseLu` factor per step. *)

  (* A single nested uniform grid patch at refinement level `level` (`0` is base grid). *)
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

  (* Configuration options for 2D parabolic MOL with ALUGR patch refinement. *)
  type options = {
    method : time_method,
    numSteps : int,
    maxLevels : int,
    spaceTol : real,
    newtonTol : real,
    maxNewtonIter : int,
    limits : PdeLimits.t option
  }

  (* 2D parabolic PDE `u_t = pde {x, y, t, u, ux, uy, uxx, uyy}` on a rectangular domain. *)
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

  (* Immutable 2D ALUGR solution containing base grid, refined patches, and point evaluator. *)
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

  (* Default 2D ALUGR MOL options (`Bdf2`, `numSteps = 40`, `maxLevels = 2`, `spaceTol = 1e-2`). *)
  val defaultOptions : options

  (* `solve opts prob` integrates 2D parabolic PDE `prob` from `t0` to `t1` with ALUGR refinement.

     Advances the base grid with implicit `SparseLu` steps, monitors spatial curvature
     `hx^2 |u_xx| + hy^2 |u_yy|` to spawn nested refined patches up to `maxLevels`,
     and injects refined patch values onto coarser grids at each time step.

     Raises: `PdeError.Error` on invalid domain, configuration, singularity, convergence failure, or limits.

     Equivalents: NAG Mark 31.1 `d03ra`. *)
  val solve : options -> problem -> solution

  (* `continue opts prev {t1, prob}` continues an existing 2D ALUGR solution `prev` from `#tEnd prev` to `t1`.

     Uses the finest available solution field from `prev` as initial condition for the
     continuation interval `[#tEnd prev, t1]` (`d03rb`).

     Raises: `PdeError.Error` on invalid continuation time, mismatched dimensions, or solver failure.

     Equivalents: NAG Mark 31.1 `d03rb`. *)
  val continue : options -> solution -> {t1 : real, prob : problem} -> solution
end
