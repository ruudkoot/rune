# signature AG_CODE

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; **AG_CODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/math/code/ag\_code\_sig.sml](../../../../../lib/math/code/ag_code_sig.sml) |

## Synopsis

```sml
signature AG_CODE
structure AgCode :> AG_CODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AgCode`](../str/AgCode.md) | Algebraic-geometric Goppa codes `C_L(D, G)` and differential residue codes `C_Omega(D, G)` over global algebraic function fields `F / F_q`, following Magma V2.30 Chapter `H166`. | [lib/math/code/ag\_code.sml](../../../../../lib/math/code/ag_code.sml) |

Algebraic-geometric Goppa codes `C_L(D, G)` and differential residue codes
`C_Omega(D, G)` over global algebraic function fields `F / F_q`, following
Magma V2.30 Chapter `H166`.

Builds evaluation and differential codes directly over [`AlgFunField`](../../funfield/str/AlgFunField.md),
[`Places`](../../funfield/str/Places.md), [`Divisor`](../../funfield/str/Divisor.md), [`RiemannRoch`](../../funfield/str/RiemannRoch.md), and [`LinCode`](../str/LinCode.md), certifies exact duality
`C_L(D, G)^perp = C_Omega(D, G)` via the Residue Theorem, provides built-in
Hermitian, elliptic, and genus-0 rational (GRS) AG code families, and
implements Skorobogatov-Vladut algebraic error-locator decoding up to
`floor((d* - 1 - g) / 2)` errors.

**Equivalents** Magma V2.30 `H166`, `AlgebraicGeometricCode`, `AGCode`,
`AlgebraicGeometricDualCode`, `AGDualCode`, `HermitianCode`,
`DesignedMinimumDistance`, `GoppaDecode`, `Curve`, [`Divisor`](../../funfield/str/Divisor.md), [`Places`](../../funfield/str/Places.md).

## Contents

[Types](#types) &middot;
[General AG code constructions](#general-ag-code-constructions) &middot;
[Built-in classical AG code families](#built-in-classical-ag-code-families) &middot;
[Inspection and LinCode projection](#inspection-and-lincode-projection) &middot;
[Algebraic decoding (Skorobogatov-Vladut error-locator algorithm)](#algebraic-decoding-skorobogatov-vladut-error-locator-algorithm)

## Interface

<pre>
signature AG_CODE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-evalcode">EvalCode</a>
    | <a href="#con-diffcode">DiffCode</a>
  type <a href="#type-codeword">codeword</a> = FiniteField.elt vector
  type <a href="#type-decode_result">decode_result</a> = {
    <a href="#fld-decode_result.codeword">codeword</a> : codeword,
    <a href="#fld-decode_result.error">error</a> : codeword,
    <a href="#fld-decode_result.errorpositions">errorPositions</a> : int list,
    <a href="#fld-decode_result.locator">locator</a> : FiniteField.elt AlgFunField.elt option,
    <a href="#fld-decode_result.auxdivisor">auxDivisor</a> : FiniteField.elt Divisor.divisor option
  }
  val <a href="#val-evalcode">evalCode</a> : {
    <a href="#fld-evalcode.field">field</a> : FiniteField.field,
    <a href="#fld-evalcode.places">places</a> : FiniteField.elt Places.place vector,
    <a href="#fld-evalcode.divisor">divisor</a> : FiniteField.elt Divisor.divisor
  } -&gt; t
  val <a href="#val-diffcode">diffCode</a> : {
    <a href="#fld-diffcode.field">field</a> : FiniteField.field,
    <a href="#fld-diffcode.places">places</a> : FiniteField.elt Places.place vector,
    <a href="#fld-diffcode.divisor">divisor</a> : FiniteField.elt Divisor.divisor
  } -&gt; t
  val <a href="#val-dualcode">dualCode</a> : t -&gt; t
  val <a href="#val-hermitiancode">hermitianCode</a> : int * int -&gt; t
  val <a href="#val-hermitiandualcode">hermitianDualCode</a> : int * int -&gt; t
  val <a href="#val-ellipticcode">ellipticCode</a> : {
    <a href="#fld-ellipticcode.field">field</a> : FiniteField.field,
    <a href="#fld-ellipticcode.a1">a1</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a2">a2</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a3">a3</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a4">a4</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a6">a6</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.m">m</a> : int
  } -&gt; t
  val <a href="#val-ellipticshortcode">ellipticShortCode</a> : {
    <a href="#fld-ellipticshortcode.field">field</a> : FiniteField.field,
    <a href="#fld-ellipticshortcode.a">a</a> : FiniteField.elt,
    <a href="#fld-ellipticshortcode.b">b</a> : FiniteField.elt,
    <a href="#fld-ellipticshortcode.m">m</a> : int
  } -&gt; t
  val <a href="#val-rationalagcode">rationalAgCode</a> : {
    <a href="#fld-rationalagcode.field">field</a> : FiniteField.field,
    <a href="#fld-rationalagcode.evalpoints">evalPoints</a> : FiniteField.elt vector,
    <a href="#fld-rationalagcode.multipliers">multipliers</a> : FiniteField.elt vector option,
    <a href="#fld-rationalagcode.dimension">dimension</a> : int
  } -&gt; t
  val <a href="#val-kindof">kindOf</a> : t -&gt; kind
  val <a href="#val-field">field</a> : t -&gt; FiniteField.field
  val <a href="#val-funfield">funField</a> : t -&gt; FiniteField.elt AlgFunField.field
  val <a href="#val-places">places</a> : t -&gt; FiniteField.elt Places.place vector
  val <a href="#val-supportdivisor">supportDivisor</a> : t -&gt; FiniteField.elt Divisor.divisor
  val <a href="#val-divisor">divisor</a> : t -&gt; FiniteField.elt Divisor.divisor
  val <a href="#val-genus">genus</a> : t -&gt; int
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-designedminimumdistance">designedMinimumDistance</a> : t -&gt; int
  val <a href="#val-decodingradius">decodingRadius</a> : t -&gt; int
  val <a href="#val-tolincode">toLinCode</a> : t -&gt; LinCode.t
  val <a href="#val-generatormatrix">generatorMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-paritycheckmatrix">parityCheckMatrix</a> : t -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-member">member</a> : t * codeword -&gt; bool
  val <a href="#val-encode">encode</a> : t * codeword -&gt; codeword
  val <a href="#val-evalfunction">evalFunction</a> : t * FiniteField.elt AlgFunField.elt -&gt; codeword
  val <a href="#val-residuedifferential">residueDifferential</a> : t * FiniteField.elt Divisor.differential -&gt; codeword
  val <a href="#val-decode">decode</a> : t * codeword -&gt; codeword option
  val <a href="#val-decodewithinfo">decodeWithInfo</a> : t * codeword -&gt; decode_result option
  val <a href="#val-decodewithdivisor">decodeWithDivisor</a> : t * FiniteField.elt Divisor.divisor * codeword -&gt; decode_result option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable algebraic-geometric code `C_L(D, G)` or `C_Omega(D, G)` over [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field).

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    EvalCode
  | DiffCode
```

Distinguishes Goppa evaluation codes `C_L(D, G)` from differential residue codes `C_Omega(D, G)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-evalcode"></a>`EvalCode` |  | Evaluation AG code `C_L(D, G) = {(f(P_1), ..., f(P_n)) : f in L(G)}`. |
| <a name="con-diffcode"></a>`DiffCode` |  | Differential AG code `C_Omega(D, G) = {(res_{P_1}(w), ..., res_{P_n}(w)) : w in Omega(G - D)}`. |

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = FiniteField.elt vector
```

Row-vector codeword of length `n` over [`FiniteField.elt`](../../algebra/sig/FINITE_FIELD_MOD.md#type-elt).

### <a name="type-decode_result"></a>`decode_result`

```sml
type decode_result = {
  codeword : codeword,
  error : codeword,
  errorPositions : int list,
  locator : FiniteField.elt AlgFunField.elt option,
  auxDivisor : FiniteField.elt Divisor.divisor option
}
```

Exact diagnostic witness returned by Skorobogatov-Vladut algebraic decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_result.codeword"></a>`codeword` | `codeword` | Decoded codeword `c` belonging to the AG code. |
| <a name="fld-decode_result.error"></a>`error` | `codeword` | Recovered error vector `e = received - c`. |
| <a name="fld-decode_result.errorpositions"></a>`errorPositions` | `int list` | Sorted 0-based coordinates where `e_i <> 0`. |
| <a name="fld-decode_result.locator"></a>`locator` | `FiniteField.elt AlgFunField.elt option` | Error-locator function `f in L(F)` when errors occurred. |
| <a name="fld-decode_result.auxdivisor"></a>`auxDivisor` | `FiniteField.elt Divisor.divisor option` | Auxiliary divisor `F` used to locate errors. |

## General AG code constructions

### <a name="val-evalcode"></a>`evalCode`

```sml
val evalCode : {
  field : FiniteField.field,
  places : FiniteField.elt Places.place vector,
  divisor : FiniteField.elt Divisor.divisor
} -> t
```

`evalCode {field, places, divisor}` constructs the evaluation AG code `C_L(D, G)` over `field`.

Requires `places` to be a non-empty vector of pairwise distinct rational
places of degree `1` over `field` whose support `D` is disjoint from
`divisor`, on a separable global function field over `field`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `RingMismatch`, `Unsupported`, or `Budget` on invalid inputs.

**Equivalents** Magma V2.30 `H166`, `AlgebraicGeometricCode`, `AGCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evalcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-evalcode.places"></a>`places` | `FiniteField.elt Places.place vector` |  |
| <a name="fld-evalcode.divisor"></a>`divisor` | `FiniteField.elt Divisor.divisor` |  |

### <a name="val-diffcode"></a>`diffCode`

```sml
val diffCode : {
  field : FiniteField.field,
  places : FiniteField.elt Places.place vector,
  divisor : FiniteField.elt Divisor.divisor
} -> t
```

`diffCode {field, places, divisor}` constructs the differential AG code `C_Omega(D, G)` over `field`.

Computes `Omega(G - D)` via [`RiemannRoch.differentialSpace`](../../funfield/sig/RIEMANN_ROCH.md#val-differentialspace) and evaluates
local residues at each place via [`Divisor.residue`](../../funfield/sig/DIVISOR.md#val-residue), yielding the exact
orthogonal dual of `evalCode {field, places, divisor}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `RingMismatch`, `Unsupported`, or `Budget` on invalid inputs.

**Equivalents** Magma V2.30 `H166`, `AlgebraicGeometricDualCode`, `AGDualCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-diffcode.places"></a>`places` | `FiniteField.elt Places.place vector` |  |
| <a name="fld-diffcode.divisor"></a>`divisor` | `FiniteField.elt Divisor.divisor` |  |

### <a name="val-dualcode"></a>`dualCode`

```sml
val dualCode : t -> t
```

`dualCode c` returns the complementary geometric dual AG code ([`DiffCode`](#con-diffcode) for [`EvalCode`](#con-evalcode) and vice versa).

By the Residue Theorem, `toLinCode (dualCode c)` equals `LinCode.dual (toLinCode c)`.

**Equivalents** Magma V2.30 `H166`, `Dual`, `AGDualCode`.

## Built-in classical AG code families

### <a name="val-hermitiancode"></a>`hermitianCode`

```sml
val hermitianCode : int * int -> t
```

`hermitianCode (q, m)` constructs the Hermitian code `C_L(D, m * P_oo)` on `y^q + y = x^(q+1)` over `F_(q^2)`.

Requires `q >= 2` to be a prime power; uses all `n = q^3` affine rational
places as `D` and the unique infinite place `P_oo` (genus `g = q*(q-1)/2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power `>= 2` or `Budget` if `q^3` exceeds limits.

**Equivalents** Magma V2.30 `H166`, `HermitianCode`.

### <a name="val-hermitiandualcode"></a>`hermitianDualCode`

```sml
val hermitianDualCode : int * int -> t
```

`hermitianDualCode (q, m)` constructs the Hermitian differential code `C_Omega(D, m * P_oo)` over `F_(q^2)`.

Uses all `n = q^3` affine rational places of `y^q + y = x^(q+1)` over
`F_(q^2)` and satisfies `hermitianDualCode (q, m) = dualCode (hermitianCode (q, m))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `q` is not a prime power `>= 2` or `Budget` if `q^3` exceeds limits.

**Equivalents** Magma V2.30 `H166`, `HermitianCode`, `AGDualCode`.

### <a name="val-ellipticcode"></a>`ellipticCode`

```sml
val ellipticCode : {
  field : FiniteField.field,
  a1 : FiniteField.elt,
  a2 : FiniteField.elt,
  a3 : FiniteField.elt,
  a4 : FiniteField.elt,
  a6 : FiniteField.elt,
  m : int
} -> t
```

`ellipticCode spec` constructs the one-point elliptic AG code `C_L(D, m * P_oo)` on a smooth Weierstrass curve.

Models `y^2 + a1*x*y + a3*y = x^3 + a2*x^2 + a4*x + a6` over [`field`](#val-field) in any
characteristic, evaluating at all affine rational places with `G = m * P_oo`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` if singular or lacking affine rational places.

**Equivalents** Magma V2.30 `H166`, `AlgebraicGeometricCode` (elliptic curve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-ellipticcode.a1"></a>`a1` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a2"></a>`a2` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a3"></a>`a3` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a4"></a>`a4` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a6"></a>`a6` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.m"></a>`m` | `int` |  |

### <a name="val-ellipticshortcode"></a>`ellipticShortCode`

```sml
val ellipticShortCode : {
  field : FiniteField.field,
  a : FiniteField.elt,
  b : FiniteField.elt,
  m : int
} -> t
```

`ellipticShortCode {field, a, b, m}` constructs the elliptic AG code `C_L(D, m * P_oo)` on `y^2 = x^3 + a*x + b`.

Delegates to [`ellipticCode`](#val-ellipticcode) with `a1 = a2 = a3 = 0`, `a4 = a`, and `a6 = b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` if singular or lacking affine rational places.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticshortcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-ellipticshortcode.a"></a>`a` | `FiniteField.elt` |  |
| <a name="fld-ellipticshortcode.b"></a>`b` | `FiniteField.elt` |  |
| <a name="fld-ellipticshortcode.m"></a>`m` | `int` |  |

### <a name="val-rationalagcode"></a>`rationalAgCode`

```sml
val rationalAgCode : {
  field : FiniteField.field,
  evalPoints : FiniteField.elt vector,
  multipliers : FiniteField.elt vector option,
  dimension : int
} -> t
```

`rationalAgCode spec` constructs a genus-0 AG code over `F_q(x)` realizing Generalized Reed-Solomon codes.

Evaluates at finite places `P_alpha` for distinct `evalPoints` with
`G = (dimension - 1) * P_oo` (plus a principal interpolation divisor when
nonzero `multipliers` are given).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on duplicate points, zero multipliers, or bad dimension.

**Equivalents** Magma V2.30 `H166`, `AlgebraicGeometricCode`, `GRSCode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rationalagcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-rationalagcode.evalpoints"></a>`evalPoints` | `FiniteField.elt vector` |  |
| <a name="fld-rationalagcode.multipliers"></a>`multipliers` | `FiniteField.elt vector option` |  |
| <a name="fld-rationalagcode.dimension"></a>`dimension` | `int` |  |

## Inspection and LinCode projection

### <a name="val-kindof"></a>`kindOf`

```sml
val kindOf : t -> kind
```

`kindOf c` returns whether `c` is an [`EvalCode`](#con-evalcode) (`C_L`) or a [`DiffCode`](#con-diffcode) (`C_Omega`).

### <a name="val-field"></a>`field`

```sml
val field : t -> FiniteField.field
```

`field c` returns the underlying finite field [`FiniteField.field`](../../algebra/sig/FINITE_FIELD_MOD.md#type-field) of `c`.

### <a name="val-funfield"></a>`funField`

```sml
val funField : t -> FiniteField.elt AlgFunField.field
```

`funField c` returns the underlying global algebraic function field `F / F_q`.

**Equivalents** Magma V2.30 `H166`, `FunctionField`.

### <a name="val-places"></a>`places`

```sml
val places : t -> FiniteField.elt Places.place vector
```

`places c` returns the ordered vector of distinct rational evaluation places `P_1, ..., P_n`.

**Equivalents** Magma V2.30 `H166`, [`Places`](../../funfield/str/Places.md).

### <a name="val-supportdivisor"></a>`supportDivisor`

```sml
val supportDivisor : t -> FiniteField.elt Divisor.divisor
```

`supportDivisor c` returns the support divisor `D = P_1 + ... + P_n`.

### <a name="val-divisor"></a>`divisor`

```sml
val divisor : t -> FiniteField.elt Divisor.divisor
```

`divisor c` returns the defining divisor `G` of `c`.

**Equivalents** Magma V2.30 `H166`, [`Divisor`](../../funfield/str/Divisor.md).

### <a name="val-genus"></a>`genus`

```sml
val genus : t -> int
```

`genus c` returns the geometric genus `g` of the underlying function field.

**Equivalents** Magma V2.30 `H166`, `Genus`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length c` returns the block length `n` of `c`.

**Equivalents** Magma V2.30 `H166`, `Length`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension c` returns the `F_q`\-dimension `k` of `c`.

**Equivalents** Magma V2.30 `H166`, `Dimension`.

### <a name="val-designedminimumdistance"></a>`designedMinimumDistance`

```sml
val designedMinimumDistance : t -> int
```

`designedMinimumDistance c` returns the Goppa designed minimum distance `d*` of `c`.

Returns `0` when `dimension c = 0`, `max(1, n - deg(G))` for [`EvalCode`](#con-evalcode),
and `max(1, deg(G) - 2*g + 2)` for [`DiffCode`](#con-diffcode).

**Equivalents** Magma V2.30 `H166`, `DesignedMinimumDistance`.

### <a name="val-decodingradius"></a>`decodingRadius`

```sml
val decodingRadius : t -> int
```

`decodingRadius c` returns the Skorobogatov-Vladut error-correction radius `max(0, floor((d* - 1 - g) / 2))`.

### <a name="val-tolincode"></a>`toLinCode`

```sml
val toLinCode : t -> LinCode.t
```

`toLinCode c` returns the underlying canonical [`LinCode.t`](../sig/LIN_CODE.md#type-t) of `c`.

### <a name="val-generatormatrix"></a>`generatorMatrix`

```sml
val generatorMatrix : t -> FiniteField.elt MatCtx.mat
```

`generatorMatrix c` returns the canonical RREF generator matrix of `c`.

**Equivalents** Magma V2.30 `H166`, `GeneratorMatrix`.

### <a name="val-paritycheckmatrix"></a>`parityCheckMatrix`

```sml
val parityCheckMatrix : t -> FiniteField.elt MatCtx.mat
```

`parityCheckMatrix c` returns the canonical RREF parity-check matrix of `c`.

**Equivalents** Magma V2.30 `H166`, `ParityCheckMatrix`.

### <a name="val-member"></a>`member`

```sml
val member : t * codeword -> bool
```

`member (c, v)` tests whether row vector `v` is a codeword of `c`.

**Equivalents** Magma V2.30 `H166`, `in`.

### <a name="val-encode"></a>`encode`

```sml
val encode : t * codeword -> codeword
```

`encode (c, msg)` maps an information vector `msg` of length `dimension c` to a codeword of `c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length msg <> dimension c`.

### <a name="val-evalfunction"></a>`evalFunction`

```sml
val evalFunction : t * FiniteField.elt AlgFunField.elt -> codeword
```

`evalFunction (c, f)` evaluates function `f` at `places c` to produce a length-`n` vector over `field c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `f` has a pole at any place in `places c`.

### <a name="val-residuedifferential"></a>`residueDifferential`

```sml
val residueDifferential : t * FiniteField.elt Divisor.differential -> codeword
```

`residueDifferential (c, w)` computes `(res_{P_1}(w), ..., res_{P_n}(w))` via [`Divisor.residue`](../../funfield/sig/DIVISOR.md#val-residue).

## Algebraic decoding (Skorobogatov-Vladut error-locator algorithm)

### <a name="val-decode"></a>`decode`

```sml
val decode : t * codeword -> codeword option
```

`decode (c, received)` decodes `received` via the Skorobogatov-Vladut algorithm up to `decodingRadius c` errors.

Automatically selects an auxiliary divisor `F` disjoint from `D` of degree
`>= decodingRadius c + genus c`, solves for an error-locator function in
`L(F)`, and recovers exact error values from parity-check syndromes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length received <> length c`.

**Equivalents** Magma V2.30 `H166`, `GoppaDecode`, `Decode`.

### <a name="val-decodewithinfo"></a>`decodeWithInfo`

```sml
val decodeWithInfo : t * codeword -> decode_result option
```

`decodeWithInfo (c, received)` decodes `received` and returns codeword, error vector, positions, locator, and auxiliary divisor.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length received <> length c`.

**Equivalents** Magma V2.30 `H166`, `GoppaDecode`.

### <a name="val-decodewithdivisor"></a>`decodeWithDivisor`

```sml
val decodeWithDivisor : t * FiniteField.elt Divisor.divisor * codeword -> decode_result option
```

`decodeWithDivisor (c, auxDiv, received)` runs Skorobogatov-Vladut decoding using explicit auxiliary divisor `auxDiv`.

Requires `auxDiv` to be a divisor of `funField c` whose support is disjoint
from `places c`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

**Equivalents** Magma V2.30 `H166`, `GoppaDecode`.

---

<sub>Generated by runedoc from lib/math/code/ag\_code\_sig.sml; do not edit.</sub>
