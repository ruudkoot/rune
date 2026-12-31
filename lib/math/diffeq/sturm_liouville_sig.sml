(* Regular and singular Sturm-Liouville eigenvalue problems
   `-(p(x) y')' + q(x) y = lambda * w(x) * y` via Pryce scaled Prufer angle
   shooting.

   Tracks exact eigenvalue index `k = 0, 1, 2, ...` via the Sturm oscillation
   theorem, supports interior matching, asymptotic truncation of finite and
   infinite singular endpoints, and returns L2-normalized eigenfunctions.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D02` (`d02ka`, `d02kd`, `d02ke`); Pryce
   `SL02F`/`SLEIGN2`. *)
signature STURM_LIOUVILLE =
sig
  (* ---- Endpoint, problem, and result types ---- *)

  (* Domain endpoint coordinate (finite, negative infinity, or positive infinity). *)
  datatype endpoint =
      Finite of real (* Finite endpoint coordinate. *)
    | NegInf         (* Left infinite endpoint `-inf`. *)
    | PosInf         (* Right infinite endpoint `+inf`. *)

  (* Boundary condition at an endpoint `e` of the Sturm-Liouville interval. *)
  datatype endpoint_bc =
      Regular of {alpha : real, beta : real} (* Regular separated BC `alpha * y(e) + beta * p(e) * y'(e) = 0`. *)
    | SingularAuto                           (* Singular endpoint with automatic asymptotic truncation and refinement. *)
    | SingularTruncated of {cutoff : real}   (* Singular endpoint truncated at explicit interior coordinate `cutoff`. *)

  (* Self-adjoint Sturm-Liouville problem `-(p(x) y')' + q(x) y = lambda * w(x) * y`. *)
  type problem = {
    p : real -> real,
    q : real -> real,
    w : real -> real,
    a : endpoint,
    b : endpoint,
    bcA : endpoint_bc,
    bcB : endpoint_bc
  }

  (* Configuration options for scaled Prufer shooting. *)
  type options = {
    tol : real,
    splitPoint : real option,
    initialBracket : (real * real) option,
    outputNodes : int,
    limits : DiffEqLimits.t option
  }

  (* Eigenvalue diagnostic result returned by `eigenvalue`. *)
  type eigenvalue_result = {
    index : int,
    lambda : real,
    estError : real,
    matchPoint : real,
    truncA : real,
    truncB : real,
    iterations : int,
    converged : bool
  }

  (* Eigenvalue and L2-normalized eigenfunction returned by `eigenpair`. *)
  type eigenpair_result = {
    index : int,
    lambda : real,
    estError : real,
    matchPoint : real,
    truncA : real,
    truncB : real,
    xs : RealVector.vector,
    ys : RealVector.vector,
    pyps : RealVector.vector,
    eval : real -> real,
    evalPyDeriv : real -> real,
    l2Norm : real,
    iterations : int,
    converged : bool
  }

  (* Default Sturm-Liouville options (`tol = 1e-8`, `outputNodes = 201`). *)
  val defaultOptions : options

  (* `eigenvalue opts prob k` computes the `k`-th eigenvalue (`k >= 0`) of `prob` via scaled Prufer shooting.

     Index `k` counts the exact number of strict interior zeros of the
     corresponding eigenfunction in `(a, b)`.

     Raises: `DiffEqError.Error` if `k < 0`, endpoints or BCs are invalid,
     `p(x) <= 0` or `w(x) <= 0` on the interior, or limits are exceeded. *)
  val eigenvalue : options -> problem -> int -> eigenvalue_result

  (* `eigenpair opts prob k` computes the `k`-th eigenvalue and w-weighted L2-normalized eigenfunction of `prob`.

     Guarantees `integral_a^b w(x) y(x)^2 dx = 1` over the active interval and
     provides C1 cubic Hermite continuous evaluators `eval` and `evalPyDeriv`.

     Raises: `DiffEqError.Error` on invalid problem, negative `k`, non-finite
     evaluations, or exceeded limits. *)
  val eigenpair : options -> problem -> int -> eigenpair_result

  (* `spectrum opts prob ks` computes eigenvalues for every index `k` in list `ks`.

     Raises: `DiffEqError.Error` if any index or problem parameter is invalid. *)
  val spectrum : options -> problem -> int list -> eigenvalue_result list
end
