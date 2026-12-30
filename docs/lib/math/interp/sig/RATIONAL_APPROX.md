# signature RATIONAL_APPROX

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **RATIONAL_APPROX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/rational\_approx\_sig.sml](../../../../../lib/math/interp/rational_approx_sig.sml) |

## Synopsis

```sml
signature RATIONAL_APPROX
structure RationalApprox :> RATIONAL_APPROX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RationalApprox`](../str/RationalApprox.md) | Floating-point rational approximation: Gonnet-Guttel-Trefethen SVD-stabilized Robust Pade approximants (immune to Froissart doublets) and Nakatsukasa-Sete- Trefethen real and complex AAA barycentric rational approximants with exact pole, residue, and zero extraction. | [lib/math/interp/rational\_approx.sml](../../../../../lib/math/interp/rational_approx.sml) |

Floating-point rational approximation: Gonnet-Guttel-Trefethen SVD-stabilized
Robust Pade approximants (immune to Froissart doublets) and Nakatsukasa-Sete-
Trefethen real and complex AAA barycentric rational approximants with exact
pole, residue, and zero extraction.

**Equivalents** NAG Mark 31.1 `E02` (`e02ra`, `e02rb`); SciPy
`scipy.interpolate.pade`; Chebfun `padeapprox`, [`aaa`](#val-aaa).

## Contents

[Robust Pade approximation](#robust-pade-approximation) &middot;
[Real and complex AAA rational approximation](#real-and-complex-aaa-rational-approximation) &middot;
[Inspection and evaluation on real approximants](#inspection-and-evaluation-on-real-approximants) &middot;
[Inspection and evaluation on complex approximants](#inspection-and-evaluation-on-complex-approximants)

## Interface

<pre>
signature RATIONAL_APPROX =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-complex_t">complex_t</a>
  datatype <a href="#type-repr_kind">repr_kind</a> =
      <a href="#con-reprpade">ReprPade</a>
    | <a href="#con-repraaa">ReprAaa</a>
  val <a href="#val-pade">pade</a> : {
    <a href="#fld-pade.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-pade.numdeg">numDeg</a> : int,
    <a href="#fld-pade.dendeg">denDeg</a> : int,
    <a href="#fld-pade.tol">tol</a> : real option,
    <a href="#fld-pade.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-frompolyquotient">fromPolyQuotient</a> : {
    <a href="#fld-frompolyquotient.num">num</a> : RealVector.vector,
    <a href="#fld-frompolyquotient.den">den</a> : RealVector.vector
  } -&gt; t
  val <a href="#val-aaa">aaa</a> : {
    <a href="#fld-aaa.xs">xs</a> : RealVector.vector,
    <a href="#fld-aaa.ys">ys</a> : RealVector.vector,
    <a href="#fld-aaa.tol">tol</a> : real option,
    <a href="#fld-aaa.maxterms">maxTerms</a> : int option,
    <a href="#fld-aaa.cleanup">cleanup</a> : bool option,
    <a href="#fld-aaa.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-aaacomplex">aaaComplex</a> : {
    <a href="#fld-aaacomplex.zs">zs</a> : Complex.t vector,
    <a href="#fld-aaacomplex.fs">fs</a> : Complex.t vector,
    <a href="#fld-aaacomplex.tol">tol</a> : real option,
    <a href="#fld-aaacomplex.maxterms">maxTerms</a> : int option,
    <a href="#fld-aaacomplex.cleanup">cleanup</a> : bool option,
    <a href="#fld-aaacomplex.limits">limits</a> : InterpLimits.t option
  } -&gt; complex_t
  val <a href="#val-tocomplex">toComplex</a> : t -&gt; complex_t
  val <a href="#val-kind">kind</a> : t -&gt; repr_kind
  val <a href="#val-degrees">degrees</a> : t -&gt; int * int
  val <a href="#val-padecoeffs">padeCoeffs</a> : t -&gt; {<a href="#fld-padecoeffs.num">num</a> : RealVector.vector, <a href="#fld-padecoeffs.den">den</a> : RealVector.vector} option
  val <a href="#val-aaadata">aaaData</a> : t -&gt; {
    <a href="#fld-aaadata.nodes">nodes</a> : RealVector.vector,
    <a href="#fld-aaadata.values">values</a> : RealVector.vector,
    <a href="#fld-aaadata.weights">weights</a> : RealVector.vector
  } option
  val <a href="#val-maxerror">maxError</a> : t -&gt; real
  val <a href="#val-eval">eval</a> : t * real -&gt; real
  val <a href="#val-evalbatch">evalBatch</a> : t * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-evalrealascomplex">evalRealAsComplex</a> : t * Complex.t -&gt; Complex.t
  val <a href="#val-deriv">deriv</a> : t * real -&gt; real
  val <a href="#val-poles">poles</a> : t -&gt; Complex.t vector
  val <a href="#val-residues">residues</a> : t -&gt; (Complex.t * Complex.t) vector
  val <a href="#val-zeros">zeros</a> : t -&gt; Complex.t vector
  val <a href="#val-evalcomplex">evalComplex</a> : complex_t * Complex.t -&gt; Complex.t
  val <a href="#val-maxerrorcomplex">maxErrorComplex</a> : complex_t -&gt; real
  val <a href="#val-aaacomplexdata">aaaComplexData</a> : complex_t -&gt; {
    <a href="#fld-aaacomplexdata.nodes">nodes</a> : Complex.t vector,
    <a href="#fld-aaacomplexdata.values">values</a> : Complex.t vector,
    <a href="#fld-aaacomplexdata.weights">weights</a> : Complex.t vector
  } option
  val <a href="#val-polescomplex">polesComplex</a> : complex_t -&gt; Complex.t vector
  val <a href="#val-residuescomplex">residuesComplex</a> : complex_t -&gt; (Complex.t * Complex.t) vector
  val <a href="#val-zeroscomplex">zerosComplex</a> : complex_t -&gt; Complex.t vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable real-valued rational approximant (Pade or real AAA).

### <a name="type-complex_t"></a>`complex_t`

```sml
type complex_t
```

Immutable complex-valued rational approximant (complex AAA or promoted real rational).

### <a name="type-repr_kind"></a>`repr_kind`

```sml
datatype repr_kind =
    ReprPade
  | ReprAaa
```

Representation family of a rational approximant.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reprpade"></a>`ReprPade` |  | Power-series numerator/denominator quotient `P(x) / Q(x)` with `Q(0) = 1`. |
| <a name="con-repraaa"></a>`ReprAaa` |  | Barycentric rational `sum (w_k f_k / (z - z_k)) / sum (w_k / (z - z_k))`. |

## Robust Pade approximation

### <a name="val-pade"></a>`pade`

```sml
val pade : {
  coeffs : RealVector.vector,
  numDeg : int,
  denDeg : int,
  tol : real option,
  limits : InterpLimits.t option
} -> t
```

`pade cfg` computes the SVD-stabilized Robust Pade approximant of type `(numDeg, denDeg)` from Taylor coefficients `coeffs`.

Automatically deflates near-singular Toeplitz blocks to eliminate Froissart doublets and normalizes `den[0] = 1.0`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on negative degrees, insufficient `coeffs`, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02ra`; SciPy `scipy.interpolate.pade`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pade.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-pade.numdeg"></a>`numDeg` | `int` |  |
| <a name="fld-pade.dendeg"></a>`denDeg` | `int` |  |
| <a name="fld-pade.tol"></a>`tol` | `real option` |  |
| <a name="fld-pade.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-frompolyquotient"></a>`fromPolyQuotient`

```sml
val fromPolyQuotient : {
  num : RealVector.vector,
  den : RealVector.vector
} -> t
```

`fromPolyQuotient {num, den}` constructs a [`ReprPade`](#con-reprpade) rational approximant directly from polynomial coefficients.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on empty/zero denominator or non-finite coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompolyquotient.num"></a>`num` | `RealVector.vector` |  |
| <a name="fld-frompolyquotient.den"></a>`den` | `RealVector.vector` |  |

## Real and complex AAA rational approximation

### <a name="val-aaa"></a>`aaa`

```sml
val aaa : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  tol : real option,
  maxTerms : int option,
  cleanup : bool option,
  limits : InterpLimits.t option
} -> t
```

`aaa cfg` computes a real Nakatsukasa-Sete-Trefethen AAA rational approximant on sample points `(xs, ys)`.

Performs greedy Loewner SVD selection and optional Froissart doublet cleanup.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on mismatched/empty inputs, duplicate nodes, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aaa.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-aaa.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-aaa.tol"></a>`tol` | `real option` |  |
| <a name="fld-aaa.maxterms"></a>`maxTerms` | `int option` |  |
| <a name="fld-aaa.cleanup"></a>`cleanup` | `bool option` |  |
| <a name="fld-aaa.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-aaacomplex"></a>`aaaComplex`

```sml
val aaaComplex : {
  zs : Complex.t vector,
  fs : Complex.t vector,
  tol : real option,
  maxTerms : int option,
  cleanup : bool option,
  limits : InterpLimits.t option
} -> complex_t
```

`aaaComplex cfg` computes a complex Nakatsukasa-Sete-Trefethen AAA rational approximant on complex points `(zs, fs)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on mismatched/empty inputs, duplicate nodes, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aaacomplex.zs"></a>`zs` | `Complex.t vector` |  |
| <a name="fld-aaacomplex.fs"></a>`fs` | `Complex.t vector` |  |
| <a name="fld-aaacomplex.tol"></a>`tol` | `real option` |  |
| <a name="fld-aaacomplex.maxterms"></a>`maxTerms` | `int option` |  |
| <a name="fld-aaacomplex.cleanup"></a>`cleanup` | `bool option` |  |
| <a name="fld-aaacomplex.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-tocomplex"></a>`toComplex`

```sml
val toComplex : t -> complex_t
```

`toComplex r` lifts real rational approximant `r` into a [`complex_t`](#type-complex_t).

## Inspection and evaluation on real approximants

### <a name="val-kind"></a>`kind`

```sml
val kind : t -> repr_kind
```

`kind r` returns whether `r` is stored in [`ReprPade`](#con-reprpade) or [`ReprAaa`](#con-repraaa) form.

### <a name="val-degrees"></a>`degrees`

```sml
val degrees : t -> int * int
```

`degrees r` returns `(numDegree, denDegree)` of `r`.

### <a name="val-padecoeffs"></a>`padeCoeffs`

```sml
val padeCoeffs : t -> {num : RealVector.vector, den : RealVector.vector} option
```

`padeCoeffs r` returns `SOME {num, den}` when `r` is [`ReprPade`](#con-reprpade), or `NONE` for [`ReprAaa`](#con-repraaa).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padecoeffs.num"></a>`num` | `RealVector.vector` |  |
| <a name="fld-padecoeffs.den"></a>`den` | `RealVector.vector` |  |

### <a name="val-aaadata"></a>`aaaData`

```sml
val aaaData : t -> {
  nodes : RealVector.vector,
  values : RealVector.vector,
  weights : RealVector.vector
} option
```

`aaaData r` returns `SOME {nodes, values, weights}` when `r` is [`ReprAaa`](#con-repraaa), or `NONE` for [`ReprPade`](#con-reprpade).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aaadata.nodes"></a>`nodes` | `RealVector.vector` |  |
| <a name="fld-aaadata.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-aaadata.weights"></a>`weights` | `RealVector.vector` |  |

### <a name="val-maxerror"></a>`maxError`

```sml
val maxError : t -> real
```

`maxError r` returns the achieved sample maximum error (`0.0` for Pade).

### <a name="val-eval"></a>`eval`

```sml
val eval : t * real -> real
```

`eval (r, x)` evaluates real rational approximant `r` at scalar `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

**Equivalents** NAG `e02rb`.

### <a name="val-evalbatch"></a>`evalBatch`

```sml
val evalBatch : t * Tensor.f64 -> Tensor.f64
```

`evalBatch (r, xs)` evaluates `r` across every element of `f64` tensor `xs`, preserving shape.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if any element is non-finite.

### <a name="val-evalrealascomplex"></a>`evalRealAsComplex`

```sml
val evalRealAsComplex : t * Complex.t -> Complex.t
```

`evalRealAsComplex (r, z)` evaluates real rational approximant `r` at complex point `z`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t * real -> real
```

`deriv (r, x)` evaluates the first derivative `r'(x)` at scalar `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

### <a name="val-poles"></a>`poles`

```sml
val poles : t -> Complex.t vector
```

`poles r` returns the finite complex poles of `r`.

### <a name="val-residues"></a>`residues`

```sml
val residues : t -> (Complex.t * Complex.t) vector
```

`residues r` returns the complex `(pole, residue)` pairs of `r`.

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : t -> Complex.t vector
```

`zeros r` returns the finite complex zeros of `r`.

## Inspection and evaluation on complex approximants

### <a name="val-evalcomplex"></a>`evalComplex`

```sml
val evalComplex : complex_t * Complex.t -> Complex.t
```

`evalComplex (r, z)` evaluates complex rational approximant `r` at `z`.

### <a name="val-maxerrorcomplex"></a>`maxErrorComplex`

```sml
val maxErrorComplex : complex_t -> real
```

`maxErrorComplex r` returns the achieved sample maximum error of `r`.

### <a name="val-aaacomplexdata"></a>`aaaComplexData`

```sml
val aaaComplexData : complex_t -> {
  nodes : Complex.t vector,
  values : Complex.t vector,
  weights : Complex.t vector
} option
```

`aaaComplexData r` returns `SOME {nodes, values, weights}` when `r` is in AAA form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aaacomplexdata.nodes"></a>`nodes` | `Complex.t vector` |  |
| <a name="fld-aaacomplexdata.values"></a>`values` | `Complex.t vector` |  |
| <a name="fld-aaacomplexdata.weights"></a>`weights` | `Complex.t vector` |  |

### <a name="val-polescomplex"></a>`polesComplex`

```sml
val polesComplex : complex_t -> Complex.t vector
```

`polesComplex r` returns the finite complex poles of `r`.

### <a name="val-residuescomplex"></a>`residuesComplex`

```sml
val residuesComplex : complex_t -> (Complex.t * Complex.t) vector
```

`residuesComplex r` returns the complex `(pole, residue)` pairs of `r`.

### <a name="val-zeroscomplex"></a>`zerosComplex`

```sml
val zerosComplex : complex_t -> Complex.t vector
```

`zerosComplex r` returns the finite complex zeros of `r`.

---

<sub>Generated by runedoc from lib/math/interp/rational\_approx\_sig.sml; do not edit.</sub>
