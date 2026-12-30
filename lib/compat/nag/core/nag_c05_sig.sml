(* NAG Mark 31.1 Chapter `C05` transcendental roots and nonlinear systems facade.

   Shallow delegation over `RootFind` and `Special` exposing canonical NAG
   `C05` short names (`c05ay`, `c05az`, `c05ba`, `c05bb`, `c05qb`, `c05qc`,
   `c05rb`, `c05rc`), descriptive long aliases, and a pure immutable step-state
   reverse-communication adapter for `c05az`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C05` (`c05ay`, `c05az`, `c05ba`, `c05bb`,
   `c05qb`, `c05qc`, `c05rb`, `c05rc`); `RootFind`; `Special`. *)
signature NAG_C05 =
sig
  (* ---- Re-exported domain types ---- *)

  (* Scalar 1D root-finding result (`RootFind.root_result`). *)
  type root_result = RootFind.root_result

  (* Sign-changing bracket result (`RootFind.bracket_result`). *)
  type bracket_result = RootFind.bracket_result

  (* Multivariate nonlinear system result (`RootFind.sys_result`). *)
  type sys_result = RootFind.sys_result

  (* Broyden update selector (`RootFind.broyden_kind`). *)
  type broyden_kind = RootFind.broyden_kind

  (* Anderson projection selector (`RootFind.anderson_kind`). *)
  type anderson_kind = RootFind.anderson_kind

  (* Real Lambert W branch selector for `c05ba`. *)
  datatype lambert_branch =
      PrincipalBranch (* Principal branch `W_0(x)` for `x >= ~exp(~1)`. *)
    | LowerBranch     (* Lower real branch `W_{~1}(x)` for `~exp(~1) <= x <= 0`. *)

  (* ---- Pure immutable reverse-communication types (`c05az`) ---- *)

  (* Pure immutable reverse-communication state for `c05az`. *)
  type c05az_state

  (* Input step passed to `c05az` (`C05azStart` initializes; `C05azEval` supplies `f x`). *)
  datatype c05az_input =
      C05azStart of {
        a : real,
        b : real,
        tol : real,
        maxIter : int
      } (* Start a reverse-communication Brent/Bus-Dekker solve on bracket `[a, b]`. *)
    | C05azEval of {
        state : c05az_state,
        fx : real
      } (* Supply function evaluation `fx = f x` for the previously requested abscissa. *)

  (* Output step returned by `c05az`, requesting an evaluation or reporting completion. *)
  datatype c05az_step =
      C05azNeedEval of {
        x : real,
        state : c05az_state
      } (* Caller should evaluate `f x` and pass it back with `state`. *)
    | C05azDone of root_result (* Root-finding terminated with `root_result`. *)

  (* ---- Canonical NAG C05 short names ---- *)

  (* `c05ay spec` finds a 1D root on bracket `[a, b]` by safeguarded Brent/Bus-Dekker iteration.

     Raises: `MathError.Error` if `[a, b]` does not bracket a root or inputs are invalid.

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`); `RootFind.brent`. *)
  val c05ay : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `c05az input` advances a pure step-state reverse-communication Brent/Bus-Dekker solve.

     Delegates every step to `RootFind.brent` via a persistent immutable evaluation table.

     Raises: `MathError.Error` on invalid bounds/options, unbracketed endpoints, or non-finite `fx`.

     Equivalents: NAG `c05az` (`nag_zero_cont_func_bd_rcomm`). *)
  val c05az : c05az_input -> c05az_step

  (* `c05azInit spec` initializes a reverse-communication Brent/Bus-Dekker solve (`c05az`).

     Raises: `MathError.Error` if bounds or tolerances are invalid.

     Equivalents: NAG `c05az` (`irevcm = 0`). *)
  val c05azInit : {
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> c05az_step

  (* `c05azStep (state, fx)` feeds evaluation `fx` into reverse-communication state `state`.

     Raises: `MathError.Error` on unbracketed endpoints or non-finite `fx`.

     Equivalents: NAG `c05az` (`irevcm = 1`). *)
  val c05azStep : c05az_state * real -> c05az_step

  (* `c05ba (branch, x)` evaluates the real Lambert W function on the chosen branch.

     Equivalents: NAG `c05ba` (`nag_lambert_w`); `Special.lambertW0`, `Special.lambertWm1`. *)
  val c05ba : lambert_branch * real -> real

  (* `c05bb (k, z)` evaluates the `k`-th complex branch `W_k(z)` of the Lambert W function.

     Equivalents: NAG `c05bb` (`nag_lambert_w_complex`); `Special.lambertWComplex`. *)
  val c05bb : int * Complex.t -> Complex.t

  (* `c05qb spec` solves a dense nonlinear system via derivative-free Powell hybrid dogleg (easy interface).

     Automatically budgets `maxEval = 200 * (n + 1)` evaluations.

     Raises: `MathError.Error` on empty `x0`, mismatched dimensions, invalid `tol`, or non-finite values.

     Equivalents: NAG `c05qb` (`nag_zero_nonlin_eqns_hybrd_easy`); `RootFind.powellHybrid`. *)
  val c05qb : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    tol : real
  } -> sys_result

  (* `c05qc spec` solves a dense nonlinear system via derivative-free Powell hybrid dogleg.

     Raises: `MathError.Error` on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

     Equivalents: NAG `c05qc` (`nag_zero_nonlin_eqns_hybrd`); `RootFind.powellHybrid`. *)
  val c05qc : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    tol : real,
    maxEval : int
  } -> sys_result

  (* `c05rb spec` solves a dense nonlinear system via Powell hybrid dogleg with user Jacobian (easy interface).

     Automatically budgets `maxEval = 100 * (n + 1)` evaluations.

     Raises: `MathError.Error` on empty `x0`, mismatched dimensions, invalid `tol`, or non-finite values.

     Equivalents: NAG `c05rb` (`nag_zero_nonlin_eqns_hybrj_easy`); `RootFind.powellHybrid`. *)
  val c05rb : {
    f : RealVector.vector -> RealVector.vector,
    jac : RealVector.vector -> RealVector.vector vector,
    x0 : RealVector.vector,
    tol : real
  } -> sys_result

  (* `c05rc spec` solves a dense nonlinear system via Powell hybrid dogleg with user Jacobian.

     Raises: `MathError.Error` on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

     Equivalents: NAG `c05rc` (`nag_zero_nonlin_eqns_hybrj`); `RootFind.powellHybrid`. *)
  val c05rc : {
    f : RealVector.vector -> RealVector.vector,
    jac : RealVector.vector -> RealVector.vector vector,
    x0 : RealVector.vector,
    tol : real,
    maxEval : int
  } -> sys_result

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_zero_cont_func_bd_1 spec` finds a 1D bracketed root via Brent/Bus-Dekker (`c05ay`).

     Raises: `MathError.Error` if `[a, b]` does not bracket a root or inputs are invalid.

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`). *)
  val nag_zero_cont_func_bd_1 : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `nag_zero_cont_func_bd_rcomm input` advances reverse-communication 1D root finding (`c05az`).

     Raises: `MathError.Error` on invalid bounds/options, unbracketed endpoints, or non-finite `fx`.

     Equivalents: NAG `c05az` (`nag_zero_cont_func_bd_rcomm`). *)
  val nag_zero_cont_func_bd_rcomm : c05az_input -> c05az_step

  (* `nag_lambert_w (branch, x)` evaluates the real Lambert W function (`c05ba`).

     Equivalents: NAG `c05ba` (`nag_lambert_w`). *)
  val nag_lambert_w : lambert_branch * real -> real

  (* `nag_lambert_w0 x` evaluates the principal real branch `W_0(x)`.

     Equivalents: NAG `c05ba`; `Special.lambertW0`. *)
  val nag_lambert_w0 : real -> real

  (* `nag_lambert_wm1 x` evaluates the lower real branch `W_{~1}(x)`.

     Equivalents: NAG `c05ba`; `Special.lambertWm1`. *)
  val nag_lambert_wm1 : real -> real

  (* `nag_lambert_w_complex (k, z)` evaluates the `k`-th complex Lambert W branch (`c05bb`).

     Equivalents: NAG `c05bb` (`nag_lambert_w_complex`). *)
  val nag_lambert_w_complex : int * Complex.t -> Complex.t

  (* `nag_zero_nonlin_eqns_hybrd_easy spec` solves a dense nonlinear system without Jacobian (`c05qb`).

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite evaluations.

     Equivalents: NAG `c05qb`. *)
  val nag_zero_nonlin_eqns_hybrd_easy : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    tol : real
  } -> sys_result

  (* `nag_zero_nonlin_eqns_hybrd spec` solves a dense nonlinear system without Jacobian (`c05qc`).

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite evaluations.

     Equivalents: NAG `c05qc` (`nag_zero_nonlin_eqns_hybrd`). *)
  val nag_zero_nonlin_eqns_hybrd : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    tol : real,
    maxEval : int
  } -> sys_result

  (* `nag_zero_nonlin_eqns_hybrj_easy spec` solves a dense nonlinear system with user Jacobian (`c05rb`).

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite evaluations.

     Equivalents: NAG `c05rb`. *)
  val nag_zero_nonlin_eqns_hybrj_easy : {
    f : RealVector.vector -> RealVector.vector,
    jac : RealVector.vector -> RealVector.vector vector,
    x0 : RealVector.vector,
    tol : real
  } -> sys_result

  (* `nag_zero_nonlin_eqns_hybrj spec` solves a dense nonlinear system with user Jacobian (`c05rc`).

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite evaluations.

     Equivalents: NAG `c05rc` (`nag_zero_nonlin_eqns_hybrj`). *)
  val nag_zero_nonlin_eqns_hybrj : {
    f : RealVector.vector -> RealVector.vector,
    jac : RealVector.vector -> RealVector.vector vector,
    x0 : RealVector.vector,
    tol : real,
    maxEval : int
  } -> sys_result

  (* `nag_zero_bracket spec` geometrically expands `[a, b]` to bracket a root.

     Raises: `MathError.Error` on invalid bounds, factor, or non-finite evaluations.

     Equivalents: `RootFind.bracket`. *)
  val nag_zero_bracket : {
    f : real -> real,
    a : real,
    b : real,
    factor : real,
    maxIter : int
  } -> bracket_result option

  (* `nag_zero_cont_func_toms748 spec` finds a bracketed 1D root via TOMS 748.

     Raises: `MathError.Error` if unbracketed or inputs are invalid.

     Equivalents: `RootFind.toms748`. *)
  val nag_zero_cont_func_toms748 : {
    f : real -> real,
    a : real,
    b : real,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* `nag_zero_cont_func_newton spec` finds a 1D root via safeguarded Newton-Raphson.

     Raises: `MathError.Error` on invalid tolerances, bracket, or non-finite values.

     Equivalents: `RootFind.newton1d`. *)
  val nag_zero_cont_func_newton : {
    f : real -> real,
    df : real -> real,
    x0 : real,
    bracket : (real * real) option,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* `nag_zero_cont_func_halley spec` finds a 1D root via safeguarded Halley iteration.

     Raises: `MathError.Error` on invalid tolerances, bracket, or non-finite values.

     Equivalents: `RootFind.halley1d`. *)
  val nag_zero_cont_func_halley : {
    f : real -> real,
    df : real -> real,
    d2f : real -> real,
    x0 : real,
    bracket : (real * real) option,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* `nag_zero_nonlin_eqns_newton spec` solves a dense nonlinear system via Armijo damped Newton.

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite values.

     Equivalents: `RootFind.dampedNewton`. *)
  val nag_zero_nonlin_eqns_newton : {
    f : RealVector.vector -> RealVector.vector,
    jac : (RealVector.vector -> RealVector.vector vector) option,
    x0 : RealVector.vector,
    tol : real,
    maxIter : int
  } -> sys_result

  (* `nag_zero_nonlin_eqns_broyden spec` solves a dense nonlinear system via Broyden updates.

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite values.

     Equivalents: `RootFind.broyden`. *)
  val nag_zero_nonlin_eqns_broyden : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    kind : broyden_kind,
    tol : real,
    maxIter : int
  } -> sys_result

  (* `nag_fixed_point_anderson spec` solves `g x = x` via Type-I or Type-II Anderson acceleration.

     Raises: `MathError.Error` on invalid dimensions, options, or non-finite values.

     Equivalents: `RootFind.anderson`. *)
  val nag_fixed_point_anderson : {
    g : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    kind : anderson_kind,
    m : int,
    beta : real,
    tol : real,
    maxIter : int
  } -> sys_result
end
