# signature MAGMA_CODE_ALG

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_ALG
structure MagmaCodeAlG :> MAGMA_CODE_ALG where type code = AgCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeAlG`](../str/MagmaCodeAlG.md) | Magma V2.30 typed Algebraic-Geometric Codes compatibility facade (`H166`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Algebraic-Geometric Codes compatibility facade (`H166`).

**Equivalents** Magma V2.30 `H166` ([`AlgebraicGeometricCode`](#val-algebraicgeometriccode),
[`AlgebraicGeometricDualCode`](#val-algebraicgeometricdualcode), [`Dual`](#val-dual), [`HermitianCode`](#val-hermitiancode), [`FunctionField`](#val-functionfield),
[`Places`](#val-places), [`Divisor`](#val-divisor), [`Genus`](#val-genus), [`DesignedMinimumDistance`](#val-designedminimumdistance), [`GoppaDecode`](#val-goppadecode)).

## Interface

<pre>
signature MAGMA_CODE_ALG =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-kind">kind</a> = AgCode.kind
  type <a href="#type-codeword">codeword</a> = AgCode.codeword
  type <a href="#type-decode_result">decode_result</a> = AgCode.decode_result
  val <a href="#val-algebraicgeometriccode">AlgebraicGeometricCode</a> : {
    <a href="#fld-algebraicgeometriccode.field">field</a> : FiniteField.field,
    <a href="#fld-algebraicgeometriccode.places">places</a> : FiniteField.elt Places.place vector,
    <a href="#fld-algebraicgeometriccode.divisor">divisor</a> : FiniteField.elt Divisor.divisor
  } -&gt; code
  val <a href="#val-algebraicgeometricdualcode">AlgebraicGeometricDualCode</a> : {
    <a href="#fld-algebraicgeometricdualcode.field">field</a> : FiniteField.field,
    <a href="#fld-algebraicgeometricdualcode.places">places</a> : FiniteField.elt Places.place vector,
    <a href="#fld-algebraicgeometricdualcode.divisor">divisor</a> : FiniteField.elt Divisor.divisor
  } -&gt; code
  val <a href="#val-dual">Dual</a> : code -&gt; code
  val <a href="#val-hermitiancode">HermitianCode</a> : int * int -&gt; code
  val <a href="#val-hermitiandualcode">HermitianDualCode</a> : int * int -&gt; code
  val <a href="#val-ellipticcode">EllipticCode</a> : {
    <a href="#fld-ellipticcode.field">field</a> : FiniteField.field,
    <a href="#fld-ellipticcode.a1">a1</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a2">a2</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a3">a3</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a4">a4</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.a6">a6</a> : FiniteField.elt,
    <a href="#fld-ellipticcode.m">m</a> : int
  } -&gt; code
  val <a href="#val-ellipticshortcode">EllipticShortCode</a> : {
    <a href="#fld-ellipticshortcode.field">field</a> : FiniteField.field,
    <a href="#fld-ellipticshortcode.a">a</a> : FiniteField.elt,
    <a href="#fld-ellipticshortcode.b">b</a> : FiniteField.elt,
    <a href="#fld-ellipticshortcode.m">m</a> : int
  } -&gt; code
  val <a href="#val-rationalagcode">RationalAGCode</a> : {
    <a href="#fld-rationalagcode.field">field</a> : FiniteField.field,
    <a href="#fld-rationalagcode.evalpoints">evalPoints</a> : FiniteField.elt vector,
    <a href="#fld-rationalagcode.multipliers">multipliers</a> : FiniteField.elt vector option,
    <a href="#fld-rationalagcode.dimension">dimension</a> : int
  } -&gt; code
  val <a href="#val-kind">Kind</a> : code -&gt; kind
  val <a href="#val-basefield">BaseField</a> : code -&gt; FiniteField.field
  val <a href="#val-functionfield">FunctionField</a> : code -&gt; FiniteField.elt AlgFunField.field
  val <a href="#val-places">Places</a> : code -&gt; FiniteField.elt Places.place vector
  val <a href="#val-supportdivisor">SupportDivisor</a> : code -&gt; FiniteField.elt Divisor.divisor
  val <a href="#val-divisor">Divisor</a> : code -&gt; FiniteField.elt Divisor.divisor
  val <a href="#val-genus">Genus</a> : code -&gt; int
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-dimension">Dimension</a> : code -&gt; int
  val <a href="#val-designedminimumdistance">DesignedMinimumDistance</a> : code -&gt; int
  val <a href="#val-decodingradius">DecodingRadius</a> : code -&gt; int
  val <a href="#val-tolinearcode">ToLinearCode</a> : code -&gt; LinCode.t
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-paritycheckmatrix">ParityCheckMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-member">Member</a> : code * codeword -&gt; bool
  val <a href="#val-encode">Encode</a> : code * codeword -&gt; codeword
  val <a href="#val-evalfunction">EvalFunction</a> : code * FiniteField.elt AlgFunField.elt -&gt; codeword
  val <a href="#val-residuedifferential">ResidueDifferential</a> : code * FiniteField.elt Divisor.differential -&gt; codeword
  val <a href="#val-goppadecode">GoppaDecode</a> : code * codeword -&gt; codeword option
  val <a href="#val-goppadecodewithinfo">GoppaDecodeWithInfo</a> : code * codeword -&gt; decode_result option
  val <a href="#val-goppadecodewithdivisor">GoppaDecodeWithDivisor</a> : code * FiniteField.elt Divisor.divisor * codeword -&gt; decode_result option
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

Algebraic-geometric code handle ([`AgCode.t`](../../../math/code/sig/AG_CODE.md#type-t), refined via `where type`).

### <a name="type-kind"></a>`kind`

```sml
type kind = AgCode.kind
```

Evaluation vs differential AG code tag ([`AgCode.kind`](../../../math/code/sig/AG_CODE.md#type-kind)).

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = AgCode.codeword
```

Codeword row vector ([`AgCode.codeword`](../../../math/code/sig/AG_CODE.md#type-codeword)).

### <a name="type-decode_result"></a>`decode_result`

```sml
type decode_result = AgCode.decode_result
```

Skorobogatov-Vladut decoding witness ([`AgCode.decode_result`](../../../math/code/sig/AG_CODE.md#type-decode_result)).

### <a name="val-algebraicgeometriccode"></a>`AlgebraicGeometricCode`

```sml
val AlgebraicGeometricCode : {
  field : FiniteField.field,
  places : FiniteField.elt Places.place vector,
  divisor : FiniteField.elt Divisor.divisor
} -> code
```

`AlgebraicGeometricCode spec` constructs evaluation AG code `C_L(D, G)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algebraicgeometriccode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-algebraicgeometriccode.places"></a>`places` | `FiniteField.elt Places.place vector` |  |
| <a name="fld-algebraicgeometriccode.divisor"></a>`divisor` | `FiniteField.elt Divisor.divisor` |  |

### <a name="val-algebraicgeometricdualcode"></a>`AlgebraicGeometricDualCode`

```sml
val AlgebraicGeometricDualCode : {
  field : FiniteField.field,
  places : FiniteField.elt Places.place vector,
  divisor : FiniteField.elt Divisor.divisor
} -> code
```

`AlgebraicGeometricDualCode spec` constructs differential AG code `C_Omega(D, G)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algebraicgeometricdualcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-algebraicgeometricdualcode.places"></a>`places` | `FiniteField.elt Places.place vector` |  |
| <a name="fld-algebraicgeometricdualcode.divisor"></a>`divisor` | `FiniteField.elt Divisor.divisor` |  |

### <a name="val-dual"></a>`Dual`

```sml
val Dual : code -> code
```

`Dual c` returns the geometric dual AG code (`C_Omega` \<-\> `C_L`).

### <a name="val-hermitiancode"></a>`HermitianCode`

```sml
val HermitianCode : int * int -> code
```

`HermitianCode (q, m)` constructs the Hermitian code `C_L(D, m * P_oo)` over `F_{q^2}`.

### <a name="val-hermitiandualcode"></a>`HermitianDualCode`

```sml
val HermitianDualCode : int * int -> code
```

`HermitianDualCode (q, m)` constructs the Hermitian differential code `C_Omega(D, m * P_oo)`.

### <a name="val-ellipticcode"></a>`EllipticCode`

```sml
val EllipticCode : {
  field : FiniteField.field,
  a1 : FiniteField.elt,
  a2 : FiniteField.elt,
  a3 : FiniteField.elt,
  a4 : FiniteField.elt,
  a6 : FiniteField.elt,
  m : int
} -> code
```

`EllipticCode spec` constructs a one-point Weierstrass elliptic AG code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-ellipticcode.a1"></a>`a1` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a2"></a>`a2` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a3"></a>`a3` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a4"></a>`a4` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.a6"></a>`a6` | `FiniteField.elt` |  |
| <a name="fld-ellipticcode.m"></a>`m` | `int` |  |

### <a name="val-ellipticshortcode"></a>`EllipticShortCode`

```sml
val EllipticShortCode : {
  field : FiniteField.field,
  a : FiniteField.elt,
  b : FiniteField.elt,
  m : int
} -> code
```

`EllipticShortCode spec` constructs a one-point short-Weierstrass elliptic AG code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticshortcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-ellipticshortcode.a"></a>`a` | `FiniteField.elt` |  |
| <a name="fld-ellipticshortcode.b"></a>`b` | `FiniteField.elt` |  |
| <a name="fld-ellipticshortcode.m"></a>`m` | `int` |  |

### <a name="val-rationalagcode"></a>`RationalAGCode`

```sml
val RationalAGCode : {
  field : FiniteField.field,
  evalPoints : FiniteField.elt vector,
  multipliers : FiniteField.elt vector option,
  dimension : int
} -> code
```

`RationalAGCode spec` constructs a genus-0 rational AG code (GRS code).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rationalagcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-rationalagcode.evalpoints"></a>`evalPoints` | `FiniteField.elt vector` |  |
| <a name="fld-rationalagcode.multipliers"></a>`multipliers` | `FiniteField.elt vector option` |  |
| <a name="fld-rationalagcode.dimension"></a>`dimension` | `int` |  |

### <a name="val-kind"></a>`Kind`

```sml
val Kind : code -> kind
```

`Kind c` returns `EvalCode` or `DiffCode`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : code -> FiniteField.field
```

`BaseField c` returns the base finite field of `c`.

### <a name="val-functionfield"></a>`FunctionField`

```sml
val FunctionField : code -> FiniteField.elt AlgFunField.field
```

`FunctionField c` returns the global algebraic function field of `c`.

### <a name="val-places"></a>`Places`

```sml
val Places : code -> FiniteField.elt Places.place vector
```

`Places c` returns the evaluation places `P_1, ..., P_n`.

### <a name="val-supportdivisor"></a>`SupportDivisor`

```sml
val SupportDivisor : code -> FiniteField.elt Divisor.divisor
```

`SupportDivisor c` returns `D = P_1 + ... + P_n`.

### <a name="val-divisor"></a>`Divisor`

```sml
val Divisor : code -> FiniteField.elt Divisor.divisor
```

`Divisor c` returns the defining divisor `G`.

### <a name="val-genus"></a>`Genus`

```sml
val Genus : code -> int
```

`Genus c` returns the genus `g` of the underlying function field.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : code -> int
```

`Dimension c` returns the dimension `k`.

### <a name="val-designedminimumdistance"></a>`DesignedMinimumDistance`

```sml
val DesignedMinimumDistance : code -> int
```

`DesignedMinimumDistance c` returns the Goppa designed minimum distance `d*`.

### <a name="val-decodingradius"></a>`DecodingRadius`

```sml
val DecodingRadius : code -> int
```

`DecodingRadius c` returns the Skorobogatov-Vladut decoding radius.

### <a name="val-tolinearcode"></a>`ToLinearCode`

```sml
val ToLinearCode : code -> LinCode.t
```

`ToLinearCode c` projects `c` to its canonical [`LinCode.t`](../../../math/code/sig/LIN_CODE.md#type-t).

### <a name="val-generatormatrix"></a>`GeneratorMatrix`

```sml
val GeneratorMatrix : code -> FiniteField.elt MatCtx.mat
```

`GeneratorMatrix c` returns the canonical RREF generator matrix of `c`.

### <a name="val-paritycheckmatrix"></a>`ParityCheckMatrix`

```sml
val ParityCheckMatrix : code -> FiniteField.elt MatCtx.mat
```

`ParityCheckMatrix c` returns the canonical RREF parity-check matrix of `c`.

### <a name="val-member"></a>`Member`

```sml
val Member : code * codeword -> bool
```

`Member (c, v)` tests whether `v` is a codeword of `c`.

### <a name="val-encode"></a>`Encode`

```sml
val Encode : code * codeword -> codeword
```

`Encode (c, msg)` encodes information vector `msg` in `c`.

### <a name="val-evalfunction"></a>`EvalFunction`

```sml
val EvalFunction : code * FiniteField.elt AlgFunField.elt -> codeword
```

`EvalFunction (c, f)` evaluates `f` at `Places c`.

### <a name="val-residuedifferential"></a>`ResidueDifferential`

```sml
val ResidueDifferential : code * FiniteField.elt Divisor.differential -> codeword
```

`ResidueDifferential (c, w)` computes local residues of `w` at `Places c`.

### <a name="val-goppadecode"></a>`GoppaDecode`

```sml
val GoppaDecode : code * codeword -> codeword option
```

`GoppaDecode (c, received)` decodes `received` via Skorobogatov-Vladut.

### <a name="val-goppadecodewithinfo"></a>`GoppaDecodeWithInfo`

```sml
val GoppaDecodeWithInfo : code * codeword -> decode_result option
```

`GoppaDecodeWithInfo (c, received)` decodes `received` returning full error-locator diagnostics.

### <a name="val-goppadecodewithdivisor"></a>`GoppaDecodeWithDivisor`

```sml
val GoppaDecodeWithDivisor : code * FiniteField.elt Divisor.divisor * codeword -> decode_result option
```

`GoppaDecodeWithDivisor (c, auxDiv, received)` decodes `received` using explicit auxiliary divisor `auxDiv`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
