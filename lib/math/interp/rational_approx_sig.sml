(* Floating-point rational approximation: Gonnet-Guttel-Trefethen SVD-stabilized
   Robust Pade approximants (immune to Froissart doublets) and Nakatsukasa-Sete-
   Trefethen real and complex AAA barycentric rational approximants with exact
   pole, residue, and zero extraction.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E02` (`e02ra`, `e02rb`); SciPy
   `scipy.interpolate.pade`; Chebfun `padeapprox`, `aaa`. *)
signature RATIONAL_APPROX =
sig
  (* Immutable real-valued rational approximant (Pade or real AAA). *)
  type t

  (* Immutable complex-valued rational approximant (complex AAA or promoted real rational). *)
  type complex_t

  (* Representation family of a rational approximant. *)
  datatype repr_kind =
      ReprPade (* Power-series numerator/denominator quotient `P(x) / Q(x)` with `Q(0) = 1`. *)
    | ReprAaa  (* Barycentric rational `sum (w_k f_k / (z - z_k)) / sum (w_k / (z - z_k))`. *)

  (* ---- Robust Pade approximation ---- *)

  (* `pade cfg` computes the SVD-stabilized Robust Pade approximant of type `(numDeg, denDeg)` from Taylor coefficients `coeffs`.

     Automatically deflates near-singular Toeplitz blocks to eliminate Froissart doublets and normalizes `den[0] = 1.0`.

     Raises: `InterpError.Error` on negative degrees, insufficient `coeffs`, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02ra`; SciPy `scipy.interpolate.pade`. *)
  val pade : {
    coeffs : RealVector.vector,
    numDeg : int,
    denDeg : int,
    tol : real option,
    limits : InterpLimits.t option
  } -> t

  (* `fromPolyQuotient {num, den}` constructs a `ReprPade` rational approximant directly from polynomial coefficients.

     Raises: `InterpError.Error` on empty/zero denominator or non-finite coefficients. *)
  val fromPolyQuotient : {
    num : RealVector.vector,
    den : RealVector.vector
  } -> t

  (* ---- Real and complex AAA rational approximation ---- *)

  (* `aaa cfg` computes a real Nakatsukasa-Sete-Trefethen AAA rational approximant on sample points `(xs, ys)`.

     Performs greedy Loewner SVD selection and optional Froissart doublet cleanup.

     Raises: `InterpError.Error` on mismatched/empty inputs, duplicate nodes, non-finite inputs, or exceeded limits. *)
  val aaa : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    tol : real option,
    maxTerms : int option,
    cleanup : bool option,
    limits : InterpLimits.t option
  } -> t

  (* `aaaComplex cfg` computes a complex Nakatsukasa-Sete-Trefethen AAA rational approximant on complex points `(zs, fs)`.

     Raises: `InterpError.Error` on mismatched/empty inputs, duplicate nodes, non-finite inputs, or exceeded limits. *)
  val aaaComplex : {
    zs : Complex.t vector,
    fs : Complex.t vector,
    tol : real option,
    maxTerms : int option,
    cleanup : bool option,
    limits : InterpLimits.t option
  } -> complex_t

  (* `toComplex r` lifts real rational approximant `r` into a `complex_t`. *)
  val toComplex : t -> complex_t

  (* ---- Inspection and evaluation on real approximants ---- *)

  (* `kind r` returns whether `r` is stored in `ReprPade` or `ReprAaa` form. *)
  val kind : t -> repr_kind

  (* `degrees r` returns `(numDegree, denDegree)` of `r`. *)
  val degrees : t -> int * int

  (* `padeCoeffs r` returns `SOME {num, den}` when `r` is `ReprPade`, or `NONE` for `ReprAaa`. *)
  val padeCoeffs : t -> {num : RealVector.vector, den : RealVector.vector} option

  (* `aaaData r` returns `SOME {nodes, values, weights}` when `r` is `ReprAaa`, or `NONE` for `ReprPade`. *)
  val aaaData : t -> {
    nodes : RealVector.vector,
    values : RealVector.vector,
    weights : RealVector.vector
  } option

  (* `maxError r` returns the achieved sample maximum error (`0.0` for Pade). *)
  val maxError : t -> real

  (* `eval (r, x)` evaluates real rational approximant `r` at scalar `x`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite.

     Equivalents: NAG `e02rb`. *)
  val eval : t * real -> real

  (* `evalBatch (r, xs)` evaluates `r` across every element of `f64` tensor `xs`, preserving shape.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if any element is non-finite. *)
  val evalBatch : t * Tensor.f64 -> Tensor.f64

  (* `evalRealAsComplex (r, z)` evaluates real rational approximant `r` at complex point `z`. *)
  val evalRealAsComplex : t * Complex.t -> Complex.t

  (* `deriv (r, x)` evaluates the first derivative `r'(x)` at scalar `x`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite. *)
  val deriv : t * real -> real

  (* `poles r` returns the finite complex poles of `r`. *)
  val poles : t -> Complex.t vector

  (* `residues r` returns the complex `(pole, residue)` pairs of `r`. *)
  val residues : t -> (Complex.t * Complex.t) vector

  (* `zeros r` returns the finite complex zeros of `r`. *)
  val zeros : t -> Complex.t vector

  (* ---- Inspection and evaluation on complex approximants ---- *)

  (* `evalComplex (r, z)` evaluates complex rational approximant `r` at `z`. *)
  val evalComplex : complex_t * Complex.t -> Complex.t

  (* `maxErrorComplex r` returns the achieved sample maximum error of `r`. *)
  val maxErrorComplex : complex_t -> real

  (* `aaaComplexData r` returns `SOME {nodes, values, weights}` when `r` is in AAA form. *)
  val aaaComplexData : complex_t -> {
    nodes : Complex.t vector,
    values : Complex.t vector,
    weights : Complex.t vector
  } option

  (* `polesComplex r` returns the finite complex poles of `r`. *)
  val polesComplex : complex_t -> Complex.t vector

  (* `residuesComplex r` returns the complex `(pole, residue)` pairs of `r`. *)
  val residuesComplex : complex_t -> (Complex.t * Complex.t) vector

  (* `zerosComplex r` returns the finite complex zeros of `r`. *)
  val zerosComplex : complex_t -> Complex.t vector
end
