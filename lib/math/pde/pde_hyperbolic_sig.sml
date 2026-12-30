(* 1D finite-volume hyperbolic conservation laws and convection-diffusion:
   Upwind, Lax-Friedrichs, Roe (with Harten entropy fix), Osher-Solomon,
   HLL, HLLC, exact 1D Euler gas-dynamics Riemann solver, TVD MUSCL slope
   limiters, 5th-order WENO5 reconstruction, and SSP-RK3 / stiff BDF integration.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` (`d03pf`, `d03pl`, `d03ps`, `d03pu`,
   `d03pv`, `d03pw`, `d03px`). *)
signature PDE_HYPERBOLIC =
sig
  (* ---- Flux, limiter, reconstruction, and boundary types ---- *)

  (* Finite-volume numerical interface flux scheme. *)
  datatype flux_scheme =
      Upwind        (* Characteristic upwind flux with Harten entropy fix for transonic waves. *)
    | LaxFriedrichs (* Local Lax-Friedrichs (Rusanov) diffusive flux. *)
    | Roe           (* Roe approximate Riemann solver with Harten entropy fix. *)
    | Osher         (* Osher-Solomon path-integral flux via Gauss-Legendre quadrature. *)
    | Hll           (* Harten-Lax-van Leer two-wave approximate Riemann flux. *)
    | Hllc          (* HLLC three-wave contact-resolving approximate Riemann flux. *)

  (* Total-Variation-Diminishing (TVD) slope limiter for 2nd-order MUSCL reconstruction. *)
  datatype limiter =
      Minmod   (* Most diffusive TVD limiter `max(0, min(1, r))`. *)
    | VanLeer  (* Smooth harmonic TVD limiter `(r + |r|) / (1 + |r|)`. *)
    | Superbee (* Compressive TVD limiter `max(0, min(2r, 1), min(r, 2))`. *)
    | Mc       (* Monotonized central limiter `max(0, min(2r, (1 + r) / 2, 2))`. *)

  (* Spatial interface reconstruction accuracy order. *)
  datatype reconstruction =
      PieceConst       (* First-order piecewise-constant Godunov cell states. *)
    | Muscl of limiter (* Second-order piecewise-linear MUSCL with TVD slope limiting. *)
    | Weno5            (* Fifth-order Jiang-Shu/WENO-Z nonlinear weighted essentially non-oscillatory reconstruction. *)

  (* Time integration strategy for semi-discrete finite-volume hyperbolic systems. *)
  datatype time_integrator =
      SspRk3   (* Explicit 3-stage 3rd-order Strong-Stability-Preserving Shu-Osher Runge-Kutta. *)
    | BdfStiff (* Implicit stiff variable-order BDF (Ivp.Bdf) for stiff sources or diffusion. *)

  (* Boundary condition applied to ghost cells at the left or right domain edge. *)
  datatype bc_kind =
      Transmissive                (* Zero-gradient outflow extrapolation from boundary cells. *)
    | Periodic                    (* Periodic wrap-around matching left and right edges. *)
    | Reflective                  (* Solid-wall reflection negating momentum component `1` if present. *)
    | FixedState of RealVector.vector (* Constant prescribed ghost-cell conservative state. *)
    | TimeVarying of real -> RealVector.vector (* Time-dependent prescribed ghost-cell state. *)

  (* Primitive 1D compressible Euler gas-dynamics state `(density, velocity, pressure)`. *)
  type euler_state = {
    rho : real,
    u : real,
    p : real
  }

  (* Exact self-similar 1D Euler gas-dynamics Riemann problem solution. *)
  type euler_riemann_solution = {
    pStar : real,
    uStar : real,
    rhoStarL : real,
    rhoStarR : real,
    leftWave : string,
    rightWave : string,
    sample : real -> euler_state
  }

  (* Conservation law `U_t + F(U)_x = D(x, t, U)_x + S(x, t, U)` over `numVars` components. *)
  type conservation_law = {
    numVars : int,
    flux : RealVector.vector -> RealVector.vector,
    maxWaveSpeed : RealVector.vector -> real,
    roeFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    osherFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    hllcFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
    source : ({x : real, t : real, u : RealVector.vector} -> RealVector.vector) option,
    diffusion : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> RealVector.vector) option
  }

  (* Configuration options for 1D finite-volume hyperbolic integration. *)
  type options = {
    fluxScheme : flux_scheme,
    reconstruction : reconstruction,
    integrator : time_integrator,
    cfl : real,
    fixedDt : real option,
    entropyFix : real,
    rtol : real,
    atol : real,
    limits : PdeLimits.t option
  }

  (* Immutable finite-volume hyperbolic solution on cell centers `xs`. *)
  type solution = {
    fluxScheme : flux_scheme,
    reconstruction : reconstruction,
    t0 : real,
    tEnd : real,
    numVars : int,
    nx : int,
    dx : real,
    xs : RealVector.vector,
    uFinal : RealVector.vector vector,
    initialMass : RealVector.vector,
    finalMass : RealVector.vector,
    steps : int,
    maxSpeed : real
  }

  (* ---- Defaults and Euler gas-dynamics utilities ---- *)

  (* Default hyperbolic options (`Hll`, `Muscl VanLeer`, `SspRk3`, `cfl = 0.45`, `entropyFix = 1e-2`). *)
  val defaultOptions : options

  (* `eulerPrimToCons {gamma} s` converts primitive Euler state `s` to conservative `[rho, rho*u, E]`.

     Raises: `PdeError.Error` if `gamma <= 1.0`, `rho <= 0.0`, `p < 0.0`, or values are non-finite. *)
  val eulerPrimToCons : {gamma : real} -> euler_state -> RealVector.vector

  (* `eulerConsToPrim {gamma} u` converts conservative `[rho, rho*u, E]` to primitive `euler_state`.

     Raises: `PdeError.Error` if `u` length is not 3, `gamma <= 1.0`, or density is non-positive. *)
  val eulerConsToPrim : {gamma : real} -> RealVector.vector -> euler_state

  (* `eulerLaw {gamma}` constructs the 1D ideal-gas Euler conservation law with exact Roe, Osher, and HLLC fluxes.

     Raises: `PdeError.Error` if `gamma <= 1.0` or non-finite.

     Equivalents: NAG Mark 31.1 `d03pu`, `d03pv`, `d03pw`. *)
  val eulerLaw : {gamma : real} -> conservation_law

  (* `solveEulerRiemann {gamma, left, right}` solves the exact 1D ideal-gas Euler Riemann problem.

     Computes star-region `(pStar, uStar, rhoStarL, rhoStarR)` via Newton-Raphson
     and returns `sample` evaluating the exact self-similar wave structure at speed `s = x / t`.

     Raises: `PdeError.Error` on invalid `gamma`, non-positive density or pressure, vacuum failure, or non-finite inputs.

     Equivalents: NAG Mark 31.1 `d03px`. *)
  val solveEulerRiemann : {
    gamma : real,
    left : euler_state,
    right : euler_state
  } -> euler_riemann_solution

  (* ---- General finite-volume conservation-law solver ---- *)

  (* `solve opts spec` integrates `U_t + F(U)_x = D_x + S` on `[xMin, xMax]` over `nx` uniform cells.

     Supports Upwind, Lax-Friedrichs, Roe, Osher-Solomon, HLL, and HLLC fluxes
     paired with `PieceConst`, TVD `Muscl`, or 5th-order `Weno5` reconstruction
     and `SspRk3` or stiff `BdfStiff` time integration.

     Raises: `PdeError.Error` on invalid domain, `CflViolation`, non-finite state, or exceeded `PdeLimits.t`.

     Equivalents: NAG Mark 31.1 `d03pf`, `d03pl`, `d03ps`, `d03pu`, `d03pv`, `d03pw`. *)
  val solve : options -> {
    law : conservation_law,
    xMin : real,
    xMax : real,
    nx : int,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector,
    leftBc : bc_kind,
    rightBc : bc_kind
  } -> solution
end
