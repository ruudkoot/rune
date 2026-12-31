(* Adaptive initial-value ODE solvers over unboxed `RealVector.vector`:
   FSAL Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23.

   Zero-tensor lightweight ODE solver in `lib/math/float`; stiff BDF/Radau IIA,
   DAE, BVP, and Sturm-Liouville solvers live in `lib/math/diffeq`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D02` (`d02pe`, `d02pv`); SciPy
   `scipy.integrate.solve_ivp` (`RK45`, `ode23s`); MATLAB `ode45`, `ode23s`. *)
signature ODE =
sig
  (* Time-integration scheme for initial-value problems. *)
  datatype method =
      DormandPrince45    (* Explicit 7-stage FSAL Dormand-Prince 5(4) Runge-Kutta method with Shampine 4th-order dense output. *)
    | Rosenbrock23Stiff  (* Linearly implicit Shampine-Reichelt 2(3) Rosenbrock-W solver (`ode23s`) for stiff systems. *)

  (* Termination status of an initial-value integration. *)
  datatype status =
      Completed          (* Integration reached `t1` within tolerances. *)
    | StepLimitReached   (* Integration stopped after taking `maxSteps` accepted steps. *)
    | StepUnderflow      (* Step size shrank below `minStep` while meeting error tolerances. *)
    | StiffOrNonFinite   (* Derivative, state, or Jacobian became non-finite or singular. *)

  (* Adaptive solver configuration controlling method, tolerances, and step bounds. *)
  type options = {
    method : method,
    rtol : real,
    atol : real,
    minStep : real,
    maxStep : real option,
    initialStep : real option,
    maxSteps : int
  }

  (* Integration trajectory and continuous dense-output interpolant over `RealVector.vector`. *)
  type solution = {
    status : status,
    stepsTaken : int,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    eval : real -> RealVector.vector
  }

  (* Default solver options (`DormandPrince45`, `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-12`, `maxSteps = 100000`). *)
  val defaultOptions : options

  (* `solveIvp opts prob` integrates `y'(t) = rhs (t, y)` from `t0` to `t1` starting at `y0` under `opts`.

     Raises: `MathError.Error` with `MathError.Domain` if tolerances, step bounds, or initial state are invalid. *)
  val solveIvp : options -> {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector
  } -> solution
end
