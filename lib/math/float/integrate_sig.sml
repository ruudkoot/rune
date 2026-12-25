(* Adaptive QUADPACK-style numerical integration (QAGS/QAGI) and Golub-Welsch
   Gaussian quadrature rules (Legendre, Hermite, generalized Laguerre).

   Area: Mathematics, time, and finance *)
signature INTEGRATE =
sig
  (* Endpoint specification for definite integrals over finite, semi-infinite, or infinite domains. *)
  datatype bound =
      Finite of real (* Finite integration endpoint. *)
    | NegInf         (* Negative infinity `-inf`. *)
    | PosInf         (* Positive infinity `+inf`. *)

  (* Configuration for adaptive Gauss-Kronrod quadrature (`quad`). *)
  type quad_opts = {
    absTol : real,
    relTol : real,
    maxSubdivisions : int
  }

  (* Result returned by `quad`, including estimated error and function-evaluation count. *)
  type quad_result = {
    value : real,
    absError : real,
    evaluations : int,
    converged : bool
  }

  (* Default quadrature options (`absTol = 1.0e~10`, `relTol = 1.0e~10`, `maxSubdivisions = 100`). *)
  val defaultQuadOpts : quad_opts

  (* `quad opts (f, a, b)` integrates `f` from `a` to `b` via adaptive 21-point Gauss-Kronrod with Wynn epsilon extrapolation.

     Raises: `MathError.Error` with `MathError.Domain` if tolerances are negative, `maxSubdivisions <= 0`, a finite bound is non-finite, or `f` returns a non-finite value.

     Example: `let val r = quad defaultQuadOpts (fn x => x * x, Finite 0.0, Finite 1.0) in #converged r andalso Real.abs (#value r - 1.0 / 3.0) < 1.0e~12 end` *)
  val quad : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `gaussLegendre n` returns ascending `n`-point Gauss-Legendre nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Example: `let val {nodes, weights} = gaussLegendre 2 in RealVector.length nodes = 2 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end` *)
  val gaussLegendre : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussHermite n` returns ascending `n`-point physicists' Gauss-Hermite nodes and weights on `(-inf, inf)` for `w(x) = exp(-x^2)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Example: `let val {weights, ...} = gaussHermite 2 in Real.abs (RealVector.sub (weights, 0) + RealVector.sub (weights, 1) - Math.sqrt Math.pi) < 1.0e~14 end` *)
  val gaussHermite : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussLaguerre (n, alpha)` returns ascending `n`-point generalized Gauss-Laguerre nodes and weights on `[0, inf)` for `x^alpha * exp(-x)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`, `alpha <= ~1.0`, or `alpha` is non-finite.

     Example: `let val {nodes, weights} = gaussLaguerre (1, 0.0) in Real.abs (RealVector.sub (nodes, 0) - 1.0) < 1.0e~14 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end` *)
  val gaussLaguerre : int * real -> {nodes : RealVector.vector, weights : RealVector.vector}
end
