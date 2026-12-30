(* NAG Mark 31.1 Chapter `D02` compatibility facade covering Adams, stiff BDF,
   explicit RK, DAE, Lobatto collocation BVP, deferred-correction FD BVP,
   shooting BVP, and regular/singular Sturm-Liouville routines.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D02` (`d02cj`, `d02ej`, `d02ga`, `d02gb`,
   `d02ha`, `d02ka`, `d02kd`, `d02ke`, `d02mv`, `d02nb`, `d02nc`, `d02ne`,
   `d02pe`, `d02pv`, `d02qf`, `d02tk`, `d02tv`, `d02tz`); `Ivp`, `Dae`,
   `Bvp`, `SturmLiouville`. *)
signature NAG_D02 =
sig
  (* ---- Explicit Runge-Kutta IVP (`D02PV`, `D02PE`) ---- *)

  (* `d02pv args` constructs explicit RK solver options for `RK23`, `RK45`, or `DOP853`.

     Equivalents: NAG `d02pv` (`nag_ode_ivp_rk_setup`); `Ivp.defaultOptions`. *)
  val d02pv : {
    method : Ivp.method,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option
  } -> Ivp.options

  (* `nag_ode_ivp_rk_setup args` constructs explicit RK solver options (`d02pv`). *)
  val nag_ode_ivp_rk_setup : {
    method : Ivp.method,
    rtol : real,
    atol : real,
    initialStep : real option,
    maxStep : real option
  } -> Ivp.options

  (* `d02pe opts prob` integrates a non-stiff IVP over `[t0, t1]` using explicit RK setup `opts`.

     Equivalents: NAG `d02pe` (`nag_ode_ivp_rk_range`); `Ivp.solve`. *)
  val d02pe : Ivp.options -> {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    events : Ivp.event_spec list
  } -> Ivp.solution

  (* `nag_ode_ivp_rk_range opts prob` integrates an explicit RK IVP (`d02pe`). *)
  val nag_ode_ivp_rk_range : Ivp.options -> {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    events : Ivp.event_spec list
  } -> Ivp.solution

  (* ---- Variable-Order Adams IVP (`D02CJ`, `D02QF`) ---- *)

  (* `d02cj prob` integrates a non-stiff IVP via variable-order Adams with optional root stopping.

     Equivalents: NAG `d02cj` (`nag_ode_ivp_adams_roots`); `Ivp.solve`. *)
  val d02cj : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `nag_ode_ivp_adams_roots prob` integrates via Adams with root stopping (`d02cj`). *)
  val nag_ode_ivp_adams_roots : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `d02qf prob` integrates a general IVP via variable-order Adams-Bashforth-Moulton (orders 1-12).

     Equivalents: NAG `d02qf` (`nag_ode_ivp_adams_gen`); `Ivp.solve`. *)
  val d02qf : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    rtol : real,
    atol : real,
    events : Ivp.event_spec list
  } -> Ivp.solution

  (* `nag_ode_ivp_adams_gen prob` integrates a general IVP via Adams-Bashforth-Moulton (`d02qf`). *)
  val nag_ode_ivp_adams_gen : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    rtol : real,
    atol : real,
    events : Ivp.event_spec list
  } -> Ivp.solution

  (* ---- Stiff BDF & DAE Solvers (`D02EJ`, `D02MV`, `D02NB`, `D02NC`, `D02NE`) ---- *)

  (* `d02ej prob` integrates a stiff IVP via BDF with optional analytic Jacobian and root stopping.

     Equivalents: NAG `d02ej` (`nag_ode_ivp_bdf_roots`); `Ivp.solve`. *)
  val d02ej : {
    rhs : real * RealVector.vector -> RealVector.vector,
    jacobian : (real * RealVector.vector -> Tensor.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `nag_ode_ivp_bdf_roots prob` integrates a stiff IVP via BDF with root stopping (`d02ej`). *)
  val nag_ode_ivp_bdf_roots : {
    rhs : real * RealVector.vector -> RealVector.vector,
    jacobian : (real * RealVector.vector -> Tensor.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `d02mv args` constructs stiff BDF/DASSL solver options for `d02nb`, `d02nc`, and `d02ne`.

     Equivalents: NAG `d02mv` (`nag_ode_ivp_stiff_dassl_setup`); `Dae.defaultOptions`. *)
  val d02mv : {
    rtol : real,
    atol : real,
    maxOrder : int option,
    initialStep : real option,
    maxStep : real option
  } -> Dae.options

  (* `nag_ode_ivp_stiff_dassl_setup args` constructs stiff BDF/DASSL options (`d02mv`). *)
  val nag_ode_ivp_stiff_dassl_setup : {
    rtol : real,
    atol : real,
    maxOrder : int option,
    initialStep : real option,
    maxStep : real option
  } -> Dae.options

  (* `d02nb opts prob` integrates an implicit stiff ODE/DAE `F(t, y, y') = 0` using a dense Jacobian.

     Equivalents: NAG `d02nb` (`nag_ode_ivp_stiff_full_jac`); `Dae.solve`. *)
  val d02nb : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    jacobian : (real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* `nag_ode_ivp_stiff_full_jac opts prob` integrates a stiff DAE with dense Jacobian (`d02nb`). *)
  val nag_ode_ivp_stiff_full_jac : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    jacobian : (real * RealVector.vector * RealVector.vector * real -> Tensor.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* `d02nc opts prob` integrates an implicit stiff ODE/DAE using a banded Jacobian of bandwidth `(ml, mu)`.

     Equivalents: NAG `d02nc` (`nag_ode_ivp_stiff_band_jac`); `Dae.solve`. *)
  val d02nc : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    ml : int,
    mu : int,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* `nag_ode_ivp_stiff_band_jac opts prob` integrates a stiff DAE with banded Jacobian (`d02nc`). *)
  val nag_ode_ivp_stiff_band_jac : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    ml : int,
    mu : int,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* `d02ne opts prob` integrates an implicit stiff ODE/DAE using a sparse Jacobian or pattern.

     Equivalents: NAG `d02ne` (`nag_ode_ivp_stiff_spar_jac`); `Dae.solve`. *)
  val d02ne : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    pattern : SparseMat.bool_t option,
    jacobian : (real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* `nag_ode_ivp_stiff_spar_jac opts prob` integrates a stiff DAE with sparse Jacobian (`d02ne`). *)
  val nag_ode_ivp_stiff_spar_jac : Dae.options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    pattern : SparseMat.bool_t option,
    jacobian : (real * RealVector.vector * RealVector.vector * real -> SparseMat.f64) option,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : Dae.var_kind vector option
  } -> Dae.solution

  (* ---- Boundary-Value Problems (`D02GA`, `D02GB`, `D02HA`, `D02TV`, `D02TK`, `D02TZ`) ---- *)

  (* `d02ga prob` solves a nonlinear two-point BVP via finite differences with deferred correction.

     Equivalents: NAG `d02ga` (`nag_ode_bvp_fd_nonlin_fixedbc`); `Bvp.deferredCorr`. *)
  val d02ga : {
    rhs : real * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    tol : real
  } -> Bvp.solution

  (* `nag_ode_bvp_fd_nonlin_fixedbc prob` solves a nonlinear BVP via deferred-correction FD (`d02ga`). *)
  val nag_ode_bvp_fd_nonlin_fixedbc : {
    rhs : real * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    tol : real
  } -> Bvp.solution

  (* `d02gb prob` solves a linear two-point BVP `y' = C(x) y + d(x)`, `A y(a) + B y(b) = gamma` via deferred-correction FD.

     Equivalents: NAG `d02gb` (`nag_ode_bvp_fd_lin_gen`); `Bvp.deferredCorr`. *)
  val d02gb : {
    coeffC : real -> Tensor.f64,
    forcingD : real -> RealVector.vector,
    bcA : Tensor.f64,
    bcB : Tensor.f64,
    gamma : RealVector.vector,
    xs : RealVector.vector,
    tol : real
  } -> Bvp.solution

  (* `nag_ode_bvp_fd_lin_gen prob` solves a general linear two-point BVP via deferred-correction FD (`d02gb`). *)
  val nag_ode_bvp_fd_lin_gen : {
    coeffC : real -> Tensor.f64,
    forcingD : real -> RealVector.vector,
    bcA : Tensor.f64,
    bcB : Tensor.f64,
    gamma : RealVector.vector,
    xs : RealVector.vector,
    tol : real
  } -> Bvp.solution

  (* `d02ha prob` solves a nonlinear two-point BVP with optional unknown parameters via shooting.

     Equivalents: NAG `d02ha` (`nag_ode_bvp_shoot_bval`); `Bvp.shooting`. *)
  val d02ha : {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector,
    tol : real
  } -> Bvp.solution

  (* `nag_ode_bvp_shoot_bval prob` solves a two-point BVP via single or multiple shooting (`d02ha`). *)
  val nag_ode_bvp_shoot_bval : {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector,
    tol : real
  } -> Bvp.solution

  (* `d02tv args` constructs Lobatto IIIA collocation BVP setup options for `d02tk`.

     Equivalents: NAG `d02tv` (`nag_ode_bvp_coll_nlin_setup`); `Bvp.defaultCollocateOptions`. *)
  val d02tv : {
    order : Bvp.collocation_order,
    tol : real,
    maxMeshNodes : int
  } -> Bvp.collocate_options

  (* `nag_ode_bvp_coll_nlin_setup args` constructs collocation BVP setup options (`d02tv`). *)
  val nag_ode_bvp_coll_nlin_setup : {
    order : Bvp.collocation_order,
    tol : real,
    maxMeshNodes : int
  } -> Bvp.collocate_options

  (* `d02tk opts prob` solves a nonlinear two-point BVP with unknown parameters via Lobatto IIIA collocation.

     Equivalents: NAG `d02tk` (`nag_ode_bvp_coll_nlin_solve`); `Bvp.collocate`. *)
  val d02tk : Bvp.collocate_options -> {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector
  } -> Bvp.solution

  (* `nag_ode_bvp_coll_nlin_solve opts prob` solves a nonlinear BVP via collocation (`d02tk`). *)
  val nag_ode_bvp_coll_nlin_solve : Bvp.collocate_options -> {
    rhs : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    bc : RealVector.vector * RealVector.vector * RealVector.vector -> RealVector.vector,
    xs : RealVector.vector,
    yInit : RealVector.vector vector,
    pInit : RealVector.vector
  } -> Bvp.solution

  (* `d02tz (sol, x)` evaluates collocation BVP solution `sol` and its first derivative at `x`.

     Equivalents: NAG `d02tz` (`nag_ode_bvp_coll_nlin_interp`); `Bvp.solution`. *)
  val d02tz : Bvp.solution * real -> {y : RealVector.vector, yp : RealVector.vector}

  (* `nag_ode_bvp_coll_nlin_interp (sol, x)` evaluates collocation BVP solution and derivative (`d02tz`). *)
  val nag_ode_bvp_coll_nlin_interp : Bvp.solution * real -> {y : RealVector.vector, yp : RealVector.vector}

  (* ---- Sturm-Liouville Eigenvalue Problems (`D02KA`, `D02KD`, `D02KE`) ---- *)

  (* `d02ka prob` computes the `k`-th eigenvalue of a regular finite-domain Sturm-Liouville problem.

     Equivalents: NAG `d02ka` (`nag_ode_sl2_reg_finite`); `SturmLiouville.eigenvalue`. *)
  val d02ka : {
    p : real -> real,
    q : real -> real,
    w : real -> real,
    a : real,
    b : real,
    alphaA : real,
    betaA : real,
    alphaB : real,
    betaB : real,
    k : int,
    tol : real
  } -> SturmLiouville.eigenvalue_result

  (* `nag_ode_sl2_reg_finite prob` computes a regular Sturm-Liouville eigenvalue (`d02ka`). *)
  val nag_ode_sl2_reg_finite : {
    p : real -> real,
    q : real -> real,
    w : real -> real,
    a : real,
    b : real,
    alphaA : real,
    betaA : real,
    alphaB : real,
    betaB : real,
    k : int,
    tol : real
  } -> SturmLiouville.eigenvalue_result

  (* `d02kd prob` computes the `k`-th eigenvalue of a general regular or singular Sturm-Liouville problem.

     Equivalents: NAG `d02kd` (`nag_ode_sl2_brk_finite`); `SturmLiouville.eigenvalue`. *)
  val d02kd : {
    problem : SturmLiouville.problem,
    k : int,
    tol : real,
    splitPoint : real option
  } -> SturmLiouville.eigenvalue_result

  (* `nag_ode_sl2_brk_finite prob` computes a general Sturm-Liouville eigenvalue (`d02kd`). *)
  val nag_ode_sl2_brk_finite : {
    problem : SturmLiouville.problem,
    k : int,
    tol : real,
    splitPoint : real option
  } -> SturmLiouville.eigenvalue_result

  (* `d02ke prob` computes the `k`-th eigenvalue and L2-normalized eigenfunction of a Sturm-Liouville problem.

     Equivalents: NAG `d02ke` (`nag_ode_sl2_brk_finite_ef`); `SturmLiouville.eigenpair`. *)
  val d02ke : {
    problem : SturmLiouville.problem,
    k : int,
    tol : real,
    splitPoint : real option,
    outputNodes : int
  } -> SturmLiouville.eigenpair_result

  (* `nag_ode_sl2_brk_finite_ef prob` computes a Sturm-Liouville eigenvalue and eigenfunction (`d02ke`). *)
  val nag_ode_sl2_brk_finite_ef : {
    problem : SturmLiouville.problem,
    k : int,
    tol : real,
    splitPoint : real option,
    outputNodes : int
  } -> SturmLiouville.eigenpair_result
end
