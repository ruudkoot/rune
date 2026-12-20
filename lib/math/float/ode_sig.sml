(* Adaptive initial-value ordinary differential equation solvers: FSAL
   Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23.

   Area: Mathematics, time, and finance *)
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

  (* Integration trajectory and continuous dense-output interpolant. *)
  type solution = {
    status : status,
    stepsTaken : int,
    ts : real vector,
    ys : real vector vector,
    eval : real -> real vector
  }

  (* Default solver options (`DormandPrince45`, `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-12`, `maxSteps = 100000`). *)
  val defaultOptions : options

  (* `solveIvp opts prob` integrates `y'(t) = rhs (t, y)` from `t0` to `t1` starting at `y0` under `opts`.

     Example: `let val sol = solveIvp defaultOptions {rhs = fn (_, y) => y, t0 = 0.0, t1 = 1.0, y0 = Vector.fromList [1.0]} in #status sol = Completed andalso Real.abs (Vector.sub (#eval sol 1.0, 0) - Math.e) < 1.0e~5 end` *)
  val solveIvp : options -> {
    rhs : real * real vector -> real vector,
    t0 : real,
    t1 : real,
    y0 : real vector
  } -> solution
end
