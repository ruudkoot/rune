(* NAG Mark 31.1 Chapter `E04` compatibility facade covering the immutable
   handle-based Optimization Modelling Suite (`e04ra`-`e04zz`), MPS/SDPA/binary
   codecs (`e04sa`, `e04sb`), LP/QP/SOCP/SDP/NLP/NLLS/DFO solvers (`e04mt`,
   `e04pt`, `e04st`, `e04sr`, `e04sv`, `e04kf`, `e04gg`, `e04gn`, `e04jd`/
   `e04je`, `e04ff`/`e04fg`), derivative checker (`e04ya`), legacy aliases
   (`e04ab`, `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`, `e04nf`, `e04nk`,
   `e04nq`, `e04uc`, `e04uf`, `e04wd`), and pure step-state reverse
   communication (`revInit`, `revStep`).

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E04`; `OptModel`, `OptCodec`, `OptIo`,
   `OptAutograd`, `OptLp`, `OptQp`, `OptSocp`, `OptSdp`, `OptNlp`, `OptNls`,
   `OptDfo`, `OptPretty`, `Optimize`. *)
signature NAG_E04 =
sig
  (* Immutable NOMS optimization handle backed directly by `OptModel` (zero mutable references). *)
  type noms_handle = OptModel.t

  (* Pure immutable reverse-communication solver state (`irevcm` adapter, zero mutable references). *)
  type rev_state

  (* Action requested from the caller by the pure reverse-communication adapter. *)
  datatype rev_action =
      RevEvalObjGrad of RealVector.vector  (* Evaluate objective and gradient at the requested point. *)
    | RevDone of OptNlp.solution           (* Optimization terminated with final solution record. *)

  (* Caller response supplying objective and gradient values to `revStep`. *)
  datatype rev_response =
      RevObjGrad of {
        obj : real,                  (* Evaluated scalar objective value `f(x)`. *)
        grad : RealVector.vector     (* Evaluated gradient vector `grad f(x)`. *)
      }

  (* ---- Immutable NOMS Handle Lifecycle (`e04ra`, `e04re`-`e04rz`, `e04zm`) ---- *)

  (* `e04ra n` initializes an immutable NOMS handle with `n` unbounded continuous variables.

     Equivalents: NAG `e04ra` (`nag_opt_handle_init`). *)
  val e04ra : int -> noms_handle

  (* `nag_opt_handle_init n` initializes an immutable NOMS handle (`e04ra`). *)
  val nag_opt_handle_init : int -> noms_handle

  (* `e04re spec h` sets the linear objective coefficients and offset on handle `h`.

     Equivalents: NAG `e04re` (`nag_opt_handle_set_linobj`). *)
  val e04re : {coeffs : RealVector.vector, offset : real} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_linobj spec h` sets the linear objective on `h` (`e04re`). *)
  val nag_opt_handle_set_linobj : {coeffs : RealVector.vector, offset : real} -> noms_handle -> noms_handle

  (* `e04rf spec h` sets linear and symmetric sparse quadratic objective terms on `h`.

     Equivalents: NAG `e04rf` (`nag_opt_handle_set_quadobj`). *)
  val e04rf : {lin : RealVector.vector option, quad : SparseMat.f64} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_quadobj spec h` sets the quadratic objective on `h` (`e04rf`). *)
  val nag_opt_handle_set_quadobj : {lin : RealVector.vector option, quad : SparseMat.f64} -> noms_handle -> noms_handle

  (* `e04rg obj h` attaches a smooth nonlinear objective callback bundle to `h`.

     Equivalents: NAG `e04rg` (`nag_opt_handle_set_nlnobj`). *)
  val e04rg : OptModel.nonlin_obj -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_nlnobj obj h` attaches a nonlinear objective to `h` (`e04rg`). *)
  val nag_opt_handle_set_nlnobj : OptModel.nonlin_obj -> noms_handle -> noms_handle

  (* `e04rh bounds h` sets simple box bounds for all variables in `h`.

     Equivalents: NAG `e04rh` (`nag_opt_handle_set_simplebounds`). *)
  val e04rh : {lower : RealVector.vector, upper : RealVector.vector} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_simplebounds bounds h` sets simple variable bounds (`e04rh`). *)
  val nag_opt_handle_set_simplebounds : {lower : RealVector.vector, upper : RealVector.vector} -> noms_handle -> noms_handle

  (* `e04rj cons h` appends a list of linear constraints to `h`.

     Equivalents: NAG `e04rj` (`nag_opt_handle_set_linconstr`). *)
  val e04rj : OptModel.lin_con list -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_linconstr cons h` appends linear constraints to `h` (`e04rj`). *)
  val nag_opt_handle_set_linconstr : OptModel.lin_con list -> noms_handle -> noms_handle

  (* `e04rk con h` appends a nonlinear vector constraint block to `h`.

     Equivalents: NAG `e04rk` (`nag_opt_handle_set_nlnconstr`). *)
  val e04rk : OptModel.nonlin_con -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_nlnconstr con h` appends nonlinear constraints to `h` (`e04rk`). *)
  val nag_opt_handle_set_nlnconstr : OptModel.nonlin_con -> noms_handle -> noms_handle

  (* `e04rl con h` appends a quadratic constraint to `h`.

     Equivalents: NAG `e04rl` (`nag_opt_handle_set_qconstr`). *)
  val e04rl : OptModel.quad_con -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_qconstr con h` appends a quadratic constraint to `h` (`e04rl`). *)
  val nag_opt_handle_set_qconstr : OptModel.quad_con -> noms_handle -> noms_handle

  (* `e04rm spec h` configures a nonlinear least-squares objective `0.5 ||r(x)||_2^2` on `h`.

     Equivalents: NAG `e04rm` (`nag_opt_handle_set_nlnls`). *)
  val e04rm : {
    evalRes : RealVector.vector -> RealVector.vector,
    evalJac : (RealVector.vector -> Tensor.f64) option
  } -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_nlnls spec h` configures an NLLS objective on `h` (`e04rm`). *)
  val nag_opt_handle_set_nlnls : {
    evalRes : RealVector.vector -> RealVector.vector,
    evalJac : (RealVector.vector -> Tensor.f64) option
  } -> noms_handle -> noms_handle

  (* `e04rn con h` appends a linear or bilinear matrix inequality (SDP/BMI) constraint to `h`.

     Equivalents: NAG `e04rn` (`nag_opt_handle_set_linmatineq`). *)
  val e04rn : OptModel.sdp_con -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_linmatineq con h` appends an SDP/BMI matrix inequality (`e04rn`). *)
  val nag_opt_handle_set_linmatineq : OptModel.sdp_con -> noms_handle -> noms_handle

  (* `e04rp spec h` sets the integrality kind (`Continuous`, `Integer`, `Binary`) of variable `idx`.

     Equivalents: NAG `e04rp` (`nag_opt_handle_set_property`). *)
  val e04rp : {idx : int, kind : OptModel.var_kind} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_property spec h` sets a variable integrality kind (`e04rp`). *)
  val nag_opt_handle_set_property : {idx : int, kind : OptModel.var_kind} -> noms_handle -> noms_handle

  (* `e04rq con h` appends a standard or rotated second-order cone constraint to `h`.

     Equivalents: NAG `e04rq` (`nag_opt_handle_set_qconstr_fac`). *)
  val e04rq : OptModel.soc_con -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_qconstr_fac con h` appends a second-order cone constraint (`e04rq`). *)
  val nag_opt_handle_set_qconstr_fac : OptModel.soc_con -> noms_handle -> noms_handle

  (* `e04rr spec h` sets model name and optimization sense (`Minimize` or `Maximize`) on `h`.

     Equivalents: NAG `e04rr` (`nag_opt_handle_set_group`). *)
  val e04rr : {name : string option, sense : OptLp.sense} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_group spec h` sets model sense and name (`e04rr`). *)
  val nag_opt_handle_set_group : {name : string option, sense : OptLp.sense} -> noms_handle -> noms_handle

  (* `e04rs hess h` attaches or replaces the sparse objective Hessian callback on `h`.

     Equivalents: NAG `e04rs` (`nag_opt_handle_set_nlnhess`). *)
  val e04rs : (RealVector.vector -> SparseMat.f64) -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_nlnhess hess h` attaches an objective Hessian callback (`e04rs`). *)
  val nag_opt_handle_set_nlnhess : (RealVector.vector -> SparseMat.f64) -> noms_handle -> noms_handle

  (* `e04rt spec h` updates the lower and upper bounds of a single variable `idx`.

     Equivalents: NAG `e04rt` (`nag_opt_handle_set_bound`). *)
  val e04rt : {idx : int, lower : real, upper : real} -> noms_handle -> noms_handle

  (* `nag_opt_handle_set_bound spec h` updates a single variable's bounds (`e04rt`). *)
  val nag_opt_handle_set_bound : {idx : int, lower : real, upper : real} -> noms_handle -> noms_handle

  (* `e04ru h` formats a human-readable summary string of handle `h` via `OptPretty`.

     Equivalents: NAG `e04ru` (`nag_opt_handle_print`). *)
  val e04ru : noms_handle -> string

  (* `nag_opt_handle_print h` formats handle `h` (`e04ru`). *)
  val nag_opt_handle_print : noms_handle -> string

  (* `e04rv (key, h)` enables boolean solver option `key` (`true`) on handle `h`.

     Equivalents: NAG `e04rv` (`nag_opt_handle_enable`). *)
  val e04rv : string * noms_handle -> noms_handle

  (* `nag_opt_handle_enable (key, h)` enables option `key` on `h` (`e04rv`). *)
  val nag_opt_handle_enable : string * noms_handle -> noms_handle

  (* `e04rw (key, h)` disables boolean solver option `key` (`false`) on handle `h`.

     Equivalents: NAG `e04rw` (`nag_opt_handle_disable`). *)
  val e04rw : string * noms_handle -> noms_handle

  (* `nag_opt_handle_disable (key, h)` disables option `key` on `h` (`e04rw`). *)
  val nag_opt_handle_disable : string * noms_handle -> noms_handle

  (* `e04rx h` returns structural summary metadata and inferred problem class of `h`.

     Equivalents: NAG `e04rx` (`nag_opt_handle_get_info`). *)
  val e04rx : noms_handle -> OptModel.summary

  (* `nag_opt_handle_get_info h` returns model summary metadata (`e04rx`). *)
  val nag_opt_handle_get_info : noms_handle -> OptModel.summary

  (* `e04ry (key, h)` queries solver option `key` on handle `h`.

     Equivalents: NAG `e04ry` (`nag_opt_handle_opt_get`). *)
  val e04ry : string * noms_handle -> OptModel.option_val option

  (* `nag_opt_handle_opt_get (key, h)` queries an option on `h` (`e04ry`). *)
  val nag_opt_handle_opt_get : string * noms_handle -> OptModel.option_val option

  (* `e04rz h` is a pure no-op lifecycle terminator for immutable handle `h`.

     Equivalents: NAG `e04rz` (`nag_opt_handle_free`). *)
  val e04rz : noms_handle -> unit

  (* `nag_opt_handle_free h` releases immutable handle `h` as a no-op (`e04rz`). *)
  val nag_opt_handle_free : noms_handle -> unit

  (* `e04zm (key, value) h` sets typed solver option `key` to `value` on handle `h`.

     Equivalents: NAG `e04zm` (`nag_opt_handle_opt_set`). *)
  val e04zm : string * OptModel.option_val -> noms_handle -> noms_handle

  (* `nag_opt_handle_opt_set (key, value) h` sets a solver option on `h` (`e04zm`). *)
  val nag_opt_handle_opt_set : string * OptModel.option_val -> noms_handle -> noms_handle

  (* ---- Codecs & Snapshots (`e04sa`, `e04sb`) ---- *)

  (* `e04sa lim text` parses MPS or SDPA text (auto-detecting `ENDATA` vs SDPA) into an immutable handle.

     Equivalents: NAG `e04sa` (`nag_opt_read_sdpa` / `nag_opt_read_mps`). *)
  val e04sa : OptLimits.t -> string -> noms_handle

  (* `e04saFile lim path` reads a plain or `.gz` MPS/QPS/SDPA/binary file into an immutable handle via `OptIo`. *)
  val e04saFile : OptLimits.t -> string -> noms_handle

  (* `nag_opt_read_sdpa lim text` parses SDPA sparse text into an immutable handle (`e04sa`). *)
  val nag_opt_read_sdpa : OptLimits.t -> string -> noms_handle

  (* `e04sb h` encodes handle `h` into a compact deterministic binary byte vector via `OptCodec`.

     Equivalents: NAG `e04sb` (`nag_opt_handle_snapshot`). *)
  val e04sb : noms_handle -> Word8Vector.vector

  (* `e04sbDecode lim bytes` decodes a binary snapshot byte vector back into an immutable handle. *)
  val e04sbDecode : OptLimits.t -> Word8Vector.vector -> noms_handle

  (* `nag_opt_handle_snapshot h` encodes handle `h` into a binary snapshot (`e04sb`). *)
  val nag_opt_handle_snapshot : noms_handle -> Word8Vector.vector

  (* ---- Handle-Based NOMS Solvers (`e04mt`, `e04pt`, `e04st`, `e04sr`, `e04sv`, `e04kf`, `e04gg`, `e04gn`, `e04jd`/`je`, `e04ff`/`fg`, `e04ya`) ---- *)

  (* `e04mt h` solves an LP handle using sparse primal-dual IPM (`OptLp`).

     Equivalents: NAG `e04mt` (`nag_opt_handle_solve_lp_ipm`). *)
  val e04mt : noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_lp_ipm h` solves an LP handle via IPM (`e04mt`). *)
  val nag_opt_handle_solve_lp_ipm : noms_handle -> OptModel.solution

  (* `e04pt h` solves a QP, QCQP, or SOCP handle via `OptModel` dispatch.

     Equivalents: NAG `e04pt` (`nag_opt_handle_solve_socp`). *)
  val e04pt : noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_socp h` solves a QP/QCQP/SOCP handle (`e04pt`). *)
  val nag_opt_handle_solve_socp : noms_handle -> OptModel.solution

  (* `e04st (x0, h)` solves a general smooth NLP handle via IPOPT-class IPM (`OptNlp`).

     Equivalents: NAG `e04st` (`nag_opt_handle_solve_ipopt`). *)
  val e04st : RealVector.vector * noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_ipopt (x0, h)` solves an NLP handle via IPM (`e04st`). *)
  val nag_opt_handle_solve_ipopt : RealVector.vector * noms_handle -> OptModel.solution

  (* `e04sr (x0, h)` solves a general smooth NLP handle via active-set SQP (`OptNlp`).

     Equivalents: NAG `e04sr` (`nag_opt_handle_solve_sqp`). *)
  val e04sr : RealVector.vector * noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_sqp (x0, h)` solves an NLP handle via SQP (`e04sr`). *)
  val nag_opt_handle_solve_sqp : RealVector.vector * noms_handle -> OptModel.solution

  (* `e04sv h` solves an SDP or BMI-SDP handle via `OptSdp` / PENNON.

     Equivalents: NAG `e04sv` (`nag_opt_handle_solve_pennon`). *)
  val e04sv : noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_pennon h` solves an SDP/BMI-SDP handle (`e04sv`). *)
  val nag_opt_handle_solve_pennon : noms_handle -> OptModel.solution

  (* `e04kf (x0, h)` solves a box-constrained smooth handle via first-order active-set L-BFGS-B.

     Equivalents: NAG `e04kf` (`nag_opt_handle_solve_bounds_foas`). *)
  val e04kf : RealVector.vector * noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_bounds_foas (x0, h)` solves a box-constrained handle via FOAS (`e04kf`). *)
  val nag_opt_handle_solve_bounds_foas : RealVector.vector * noms_handle -> OptModel.solution

  (* `e04gg opts prob` solves bound-constrained nonlinear least squares via TRF/Dogbox (`OptNls`).

     Equivalents: NAG `e04gg` (`nag_opt_handle_solve_bxnl`). *)
  val e04gg : OptNls.options -> OptNls.problem -> OptNls.solution

  (* `nag_opt_handle_solve_bxnl opts prob` solves bound-constrained NLLS (`e04gg`). *)
  val nag_opt_handle_solve_bxnl : OptNls.options -> OptNls.problem -> OptNls.solution

  (* `e04gn opts prob` solves general constrained robust data fitting (`OptNls`).

     Equivalents: NAG `e04gn` (`nag_opt_handle_solve_nldf`). *)
  val e04gn : OptNls.options -> OptNls.data_fit_problem -> OptNls.solution

  (* `nag_opt_handle_solve_nldf opts prob` solves robust data fitting (`e04gn`). *)
  val nag_opt_handle_solve_nldf : OptNls.options -> OptNls.data_fit_problem -> OptNls.solution

  (* `e04jd opts prob` solves bound-constrained derivative-free optimization via Powell BOBYQA (`OptDfo`).

     Equivalents: NAG `e04jd` (`nag_opt_handle_solve_dfno`). *)
  val e04jd : OptDfo.options -> {
    sense : OptLp.sense,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalObj : RealVector.vector -> real
  } -> OptDfo.solution

  (* `e04je opts prob` solves bound-constrained derivative-free optimization via BOBYQA (`e04jd`).

     Equivalents: NAG `e04je` (`nag_opt_handle_solve_bobyqa`). *)
  val e04je : OptDfo.options -> {
    sense : OptLp.sense,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalObj : RealVector.vector -> real
  } -> OptDfo.solution

  (* `nag_opt_handle_solve_dfno opts prob` solves bound-constrained DFO via BOBYQA (`e04jd`). *)
  val nag_opt_handle_solve_dfno : OptDfo.options -> {
    sense : OptLp.sense,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalObj : RealVector.vector -> real
  } -> OptDfo.solution

  (* `e04ff opts prob` solves derivative-free nonlinear least squares via DFO-LS (`OptDfo`).

     Equivalents: NAG `e04ff` (`nag_opt_handle_solve_dfo_ls`). *)
  val e04ff : OptDfo.options -> {
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    m : int,
    evalRes : RealVector.vector -> RealVector.vector
  } -> OptDfo.ls_solution

  (* `e04fg opts prob` solves derivative-free bound-constrained NLLS via DFO-LS (`e04ff`).

     Equivalents: NAG `e04fg` (`nag_opt_handle_solve_dfo_ls_bounds`). *)
  val e04fg : OptDfo.options -> {
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    m : int,
    evalRes : RealVector.vector -> RealVector.vector
  } -> OptDfo.ls_solution

  (* `nag_opt_handle_solve_dfo_ls opts prob` solves derivative-free NLLS via DFO-LS (`e04ff`). *)
  val nag_opt_handle_solve_dfo_ls : OptDfo.options -> {
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    m : int,
    evalRes : RealVector.vector -> RealVector.vector
  } -> OptDfo.ls_solution

  (* `e04ya opts spec x` verifies analytic gradients against numerical finite differences (`OptAutograd`).

     Equivalents: NAG `e04ya` (`nag_opt_check_deriv`). *)
  val e04ya : OptAutograd.check_options -> {
    f : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    fComplex : (Complex.t vector -> Complex.t) option
  } -> RealVector.vector -> OptAutograd.check_report

  (* `nag_opt_check_deriv opts spec x` checks analytic gradients (`e04ya`). *)
  val nag_opt_check_deriv : OptAutograd.check_options -> {
    f : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    fComplex : (Complex.t vector -> Complex.t) option
  } -> RealVector.vector -> OptAutograd.check_report

  (* ---- Legacy NAG Chapter `E04` Aliases ---- *)

  (* `e04ab spec` performs 1-D bounded derivative-free minimization via Brent's method (`Optimize`).

     Equivalents: NAG `e04ab` (`nag_opt_one_var_no_deriv`). *)
  val e04ab : {f : real -> real, a : real, b : real, tol : real, maxIter : int} -> Optimize.min1d_result

  (* `e04cb opts prob` performs unconstrained Nelder-Mead simplex minimization (`OptDfo`).

     Equivalents: NAG `e04cb` (`nag_opt_simplex`). *)
  val e04cb : OptDfo.options -> {
    sense : OptLp.sense,
    x0 : RealVector.vector,
    step : RealVector.vector option,
    evalObj : RealVector.vector -> real
  } -> OptDfo.solution

  (* `e04dg spec` performs Polak-Ribiere+ conjugate gradient minimization (`Optimize`).

     Equivalents: NAG `e04dg` (`nag_opt_conj_grad`). *)
  val e04dg : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    gradTol : real,
    maxIter : int
  } -> Optimize.opt_result

  (* `e04fc spec` solves unconstrained nonlinear least squares via Levenberg-Marquardt (`Optimize`).

     Equivalents: NAG `e04fc` (`nag_opt_lsq_no_deriv`). *)
  val e04fc : {
    residuals : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    tol : real,
    maxIter : int
  } -> Optimize.opt_result

  (* `e04mf opts prob` solves a linear program via dual revised simplex (`OptLp`).

     Equivalents: NAG `e04mf` (`nag_opt_lp_solve`). *)
  val e04mf : OptLp.options -> OptLp.problem -> OptLp.solution

  (* `e04nc spec` solves bounded-variable linear least squares via Stark-Parker BVLS (`OptQp`).

     Equivalents: NAG `e04nc` (`nag_opt_lsq_lin_constr`). *)
  val e04nc : {
    a : Tensor.f64,
    b : RealVector.vector,
    lower : RealVector.vector,
    upper : RealVector.vector,
    tol : real option,
    maxIter : int option,
    limits : OptLimits.t option
  } -> OptQp.lsq_solution

  (* `e04nf opts prob` solves a quadratic program via active-set QP (`OptQp`).

     Equivalents: NAG `e04nf` (`nag_opt_qp_solve`). *)
  val e04nf : OptQp.options -> OptQp.problem -> OptQp.solution

  (* `e04nk opts prob` solves a sparse quadratic program via `OptQp`.

     Equivalents: NAG `e04nk` (`nag_opt_qp_sparse`). *)
  val e04nk : OptQp.options -> OptQp.problem -> OptQp.solution

  (* `e04nq opts prob` solves a sparse convex quadratic program via `OptQp`.

     Equivalents: NAG `e04nq` (`nag_opt_qp_sparse_sqp`). *)
  val e04nq : OptQp.options -> OptQp.problem -> OptQp.solution

  (* `e04uc opts prob` solves a dense/general smooth NLP via active-set SQP (`OptNlp`).

     Equivalents: NAG `e04uc` (`nag_opt_nlp_solve`). *)
  val e04uc : OptNlp.options -> OptNlp.problem -> OptNlp.solution

  (* `e04uf opts prob` solves a smooth NLP via active-set SQP (`e04uc`).

     Equivalents: NAG `e04uf` (`nag_opt_nlp_sqp`). *)
  val e04uf : OptNlp.options -> OptNlp.problem -> OptNlp.solution

  (* `e04wd opts prob` solves a sparse smooth NLP via active-set SQP (`OptNlp`).

     Equivalents: NAG `e04wd` (`nag_opt_nlp_sparse_sqp`). *)
  val e04wd : OptNlp.options -> OptNlp.problem -> OptNlp.solution

  (* ---- Pure Step-State Reverse-Communication Adapter (`irevcm`) ---- *)

  (* `revInit spec` initializes a pure immutable reverse-communication box-constrained optimizer.

     Returns `(state, action)` requesting the first objective and gradient evaluation at `x0`. *)
  val revInit : {
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    tol : real,
    maxIter : int
  } -> rev_state * rev_action

  (* `revStep (state, response)` advances the pure reverse-communication optimizer by one evaluation step.

     Returns `(state', action')` with either the next evaluation point or the final `OptNlp` solution. *)
  val revStep : rev_state * rev_response -> rev_state * rev_action
end
