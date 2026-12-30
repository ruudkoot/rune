(* 1D parabolic and coupled ODE-DAE Method of Lines PDE solvers: conservative
   Skeel-Berzins flux-form finite differences (Cartesian, cylindrical, and
   spherical coordinates), Chebyshev/Gauss-Legendre C0 collocation, Keller Box
   first-order discretization, and adaptive moving meshes (`MMPDE5`/`MMPDE6`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` (`d03pc`, `d03pd`, `d03ph`, `d03pp`,
   `d03pr`). *)
signature PDE_1D_MOL =
sig
  (* ---- Coordinate, boundary, and method types ---- *)

  (* 1D spatial coordinate geometry determining polar divergence weight `x^m`. *)
  datatype geometry =
      Cartesian   (* Planar Cartesian coordinates (`m = 0`). *)
    | Cylindrical (* Axisymmetric cylindrical polar coordinates (`m = 1`). *)
    | Spherical   (* Spherically symmetric polar coordinates (`m = 2`). *)

  (* Boundary condition at `x = x0` or `x = xN` for an `npde`-component system. *)
  datatype boundary_cond =
      Dirichlet of real * RealVector.vector -> RealVector.vector
      (* Essential condition `u(t) = g(t, v)` where `v` is the auxiliary ODE vector. *)
    | Flux of real * RealVector.vector * RealVector.vector -> RealVector.vector
      (* Natural flux condition `R(t, u, u_x, v) = g(t, u, v)` at the boundary. *)
    | GeneralBc of {
        beta : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        gamma : real * RealVector.vector * RealVector.vector -> RealVector.vector
      }
      (* General NAG condition `beta_i(t, u, v) * R_i + gamma_i(t, u, v) = 0`. *)

  (* Moving-mesh PDE formulation for adaptive 1D front tracking (`d03pp`). *)
  datatype mmpde_kind =
      Mmpde5 (* Explicit-velocity parabolic moving-mesh PDE `tau * x_t = (M * x_xi)_xi`. *)
    | Mmpde6 (* Implicit elliptic-velocity moving-mesh PDE `-tau * x_{xi xi t} = (M * x_xi)_xi`. *)

  (* Optional coupled auxiliary ODE/DAE system `F(t, v, v', uGrid) = 0`. *)
  type coupled_ode = {
    numOde : int,
    v0 : RealVector.vector,
    vp0 : RealVector.vector option,
    varKinds : Dae.var_kind vector option,
    residual : {
      t : real,
      v : RealVector.vector,
      vp : RealVector.vector,
      uAt : int -> RealVector.vector
    } -> RealVector.vector
  }

  (* Flux-form 1D parabolic PDE `P(x,t,u,ux) u_t + Q(x,t,u,ux,v) = x^(-m) (x^m R(x,t,u,ux,v))_x`. *)
  type flux_pde = {
    numPde : int,
    geometry : geometry,
    pMatrix : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> Tensor.f64) option,
    flux : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
    source : {x : real, t : real, u : RealVector.vector, ux : RealVector.vector, v : RealVector.vector} -> RealVector.vector,
    leftBc : boundary_cond,
    rightBc : boundary_cond,
    coupledOde : coupled_ode option
  }

  (* Configuration options for Skeel-Berzins finite-difference MOL (`d03pc`, `d03ph`). *)
  type fd_options = {
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  (* Configuration options for piecewise C0 Chebyshev/Gauss-Legendre collocation (`d03pd`). *)
  type collocation_options = {
    polyDegree : int,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  (* Configuration options for the second-order Keller Box scheme (`d03pr`). *)
  type keller_options = {
    numSteps : int,
    newtonTol : real,
    maxNewtonIter : int,
    limits : PdeLimits.t option
  }

  (* Configuration options for adaptive moving-mesh PDE integration (`d03pp`). *)
  type moving_mesh_options = {
    mmpde : mmpde_kind,
    tau : real,
    alpha : real,
    beta : real,
    smoothPasses : int,
    monitor : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector, uxx : RealVector.vector} -> real) option,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option,
    limits : PdeLimits.t option
  }

  (* Immutable 1D MOL solution with final spatial profile, time history, and interpolation. *)
  type solution = {
    method : string,
    t0 : real,
    tEnd : real,
    numPde : int,
    numOde : int,
    xs : RealVector.vector,
    ts : RealVector.vector,
    uFinal : RealVector.vector vector,
    vFinal : RealVector.vector,
    xHistory : RealVector.vector vector,
    uHistory : RealVector.vector vector vector,
    evalAt : real -> RealVector.vector,
    steps : int
  }

  (* ---- Default options ---- *)

  (* Default Skeel-Berzins FD MOL options (`rtol = 1e-6`, `atol = 1e-9`). *)
  val defaultFdOptions : fd_options

  (* Default piecewise C0 collocation options (`polyDegree = 3`, `rtol = 1e-6`, `atol = 1e-9`). *)
  val defaultCollocationOptions : collocation_options

  (* Default Keller Box options (`numSteps = 100`, `newtonTol = 1e-10`, `maxNewtonIter = 20`). *)
  val defaultKellerOptions : keller_options

  (* Default moving-mesh options (`Mmpde5`, `tau = 1e-3`, `alpha = 1.0`, `beta = 0.0`, `smoothPasses = 3`). *)
  val defaultMovingMeshOptions : moving_mesh_options

  (* ---- Solvers ---- *)

  (* `solveFd opts spec` integrates a 1D flux-form PDE with optional coupled ODE/DAEs by Skeel-Berzins FD.

     Uses banded stiff BDF (Ivp.Bdf) when `pMatrix = NONE`, `coupledOde = NONE`,
     and boundary conditions are explicit `Dirichlet` or `Flux`, and delegates to
     Dae.solve (Dae.BdfDassl) for general `pMatrix`, `GeneralBc`, or coupled ODE/DAEs.

     Raises: `PdeError.Error` on invalid grid, configuration, boundaries, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03pc`, `d03ph`. *)
  val solveFd : fd_options -> {
    pde : flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> solution

  (* `solveCollocation opts spec` integrates a 1D flux-form PDE via piecewise C0 Gauss-Legendre collocation.

     Places `polyDegree + 1` Chebyshev-Gauss-Lobatto nodes on each subinterval of `breakpoints`,
     collocates the PDE at the `polyDegree - 1` interior Gauss-Legendre points, enforces
     flux continuity across breakpoints, and integrates the resulting banded DAE via Dae.solve.

     Raises: `PdeError.Error` on invalid degree, breakpoints, boundaries, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03pd`. *)
  val solveCollocation : collocation_options -> {
    pde : flux_pde,
    breakpoints : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> solution

  (* `solveKellerBox opts spec` integrates a 1D first-order PDE system via the second-order Keller Box scheme.

     Solves `residual {x, t, u, ux, ut} = 0` centered on each space-time cell
     `[x_j, x_{j+1}] x [t^n, t^{n+1}]` subject to `leftBc` (`numLeft` equations)
     and `rightBc` (`numVars - numLeft` equations) using Newton iteration with banded LU.

     Raises: `PdeError.Error` on invalid grid, boundary counts, convergence failure, singularity, or limits.

     Equivalents: NAG Mark 31.1 `d03pr`. *)
  val solveKellerBox : keller_options -> {
    numVars : int,
    numLeftBc : int,
    residual : {
      x : real,
      t : real,
      u : RealVector.vector,
      ux : RealVector.vector,
      ut : RealVector.vector
    } -> RealVector.vector,
    leftBc : real * RealVector.vector -> RealVector.vector,
    rightBc : real * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> solution

  (* `solveMovingMesh opts spec` integrates a 1D parabolic PDE with adaptive `MMPDE5` or `MMPDE6` moving nodes.

     Couples the ALE-frame PDE discretization to the smoothed monitor-driven moving-mesh
     equation over `[x_0, x_{N-1}]` and integrates the banded DAE via Dae.solve.

     Raises: `PdeError.Error` on invalid grid, configuration, mesh tangling, non-finite values, or limits.

     Equivalents: NAG Mark 31.1 `d03pp`. *)
  val solveMovingMesh : moving_mesh_options -> {
    pde : flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> solution
end
