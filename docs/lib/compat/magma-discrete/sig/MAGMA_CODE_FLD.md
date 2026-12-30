# signature MAGMA_CODE_FLD

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_CODE_FLD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 81 of 81 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp\_sig.sml](../../../../../lib/compat/magma/discrete/magma_code_lp_sig.sml) |

## Synopsis

```sml
signature MAGMA_CODE_FLD
structure MagmaCodeFld :> MAGMA_CODE_FLD where type code = LinCode.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaCodeFld`](../str/MagmaCodeFld.md) | Magma V2.30 typed compatibility facades for Linear Codes over Finite Fields (`H165`), Algebraic-Geometric Codes (`H166`), LDPC Codes (`H167`), Linear Codes over Finite Rings (`H168`), Linear Codes over `Z_4` (`H169`), Additive Codes (`H170`), Quantum Codes (`H171`), Pseudo-Random Bit Sequences (`H172`), and Linear Programming (`H173`). | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

Magma V2.30 Linear Codes over Finite Fields compatibility facade (`H165`).

**Equivalents** Magma V2.30 `H165` ([`LinearCode`](#val-linearcode), [`StandardForm`](#val-standardform), [`Dual`](#val-dual),
[`PunctureCode`](#val-puncturecode), [`ShortenCode`](#val-shortencode), [`ExtendCode`](#val-extendcode), [`PlotkinSum`](#val-plotkinsum), [`DirectSum`](#val-directsum),
[`Hull`](#val-hull), [`HammingCode`](#val-hammingcode), [`SimplexCode`](#val-simplexcode), `GolayCode`, [`CyclicCode`](#val-cycliccode),
[`ConstaCyclicCode`](#val-constacycliccode), [`BCHCode`](#val-bchcode), [`ReedSolomonCode`](#val-reedsolomoncode), [`GRSCode`](#val-grscode),
[`ReedMullerCode`](#val-reedmullercode), [`QRCode`](#val-qrcode), [`GoppaCode`](#val-goppacode), [`MinimumWeight`](#val-minimumweight),
[`WeightDistribution`](#val-weightdistribution), [`WeightEnumerator`](#val-weightenumerator), [`MacWilliamsTransform`](#val-macwilliamstransform),
[`CosetLeaders`](#val-cosetleaders), [`CoveringRadius`](#val-coveringradius), `Decode`, [`AutomorphismGroup`](#val-automorphismgroup),
[`PermutationGroup`](#val-permutationgroup), [`IsEquivalent`](#val-isequivalent), [`BKLC`](#val-bklc)).

## Interface

<pre>
signature MAGMA_CODE_FLD =
sig
  type <a href="#type-code">code</a>
  type <a href="#type-codeword">codeword</a> = LinCode.codeword
  type <a href="#type-poly">poly</a> = LinCode.poly
  type <a href="#type-weight_dist">weight_dist</a> = LinCode.weight_dist
  type <a href="#type-min_weight_result">min_weight_result</a> = LinCode.min_weight_result
  type <a href="#type-min_weight_partial">min_weight_partial</a> = LinCode.min_weight_partial
  type <a href="#type-aut_group">aut_group</a> = LinCode.aut_group
  type <a href="#type-standard_form">standard_form</a> = LinCode.standard_form
  type <a href="#type-bklc_entry">bklc_entry</a> = LinCode.bklc_entry
  type <a href="#type-bklc_hook">bklc_hook</a> = LinCode.bklc_hook
  type <a href="#type-budget">budget</a> = CodeBudget.t
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-strict16mibbudget">Strict16MiBBudget</a> : budget
  val <a href="#val-linearcode">LinearCode</a> : FiniteField.field * FiniteField.elt MatCtx.mat -&gt; code
  val <a href="#val-linearcodefromparitycheck">LinearCodeFromParityCheck</a> : FiniteField.field * FiniteField.elt MatCtx.mat -&gt; code
  val <a href="#val-zerocode">ZeroCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-universecode">UniverseCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-repetitioncode">RepetitionCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-zerosumcode">ZeroSumCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-basefield">BaseField</a> : code -&gt; FiniteField.field
  val <a href="#val-length">Length</a> : code -&gt; int
  val <a href="#val-dimension">Dimension</a> : code -&gt; int
  val <a href="#val-redundancy">Redundancy</a> : code -&gt; int
  val <a href="#val-cardinality">Cardinality</a> : code -&gt; IntInf.int
  val <a href="#val-informationrate">InformationRate</a> : code -&gt; Rational.t
  val <a href="#val-generatormatrix">GeneratorMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-paritycheckmatrix">ParityCheckMatrix</a> : code -&gt; FiniteField.elt MatCtx.mat
  val <a href="#val-pivots">Pivots</a> : code -&gt; int vector
  val <a href="#val-standardform">StandardForm</a> : code -&gt; standard_form
  val <a href="#val-equal">Equal</a> : code * code -&gt; bool
  val <a href="#val-issubcode">IsSubcode</a> : code * code -&gt; bool
  val <a href="#val-member">Member</a> : code * codeword -&gt; bool
  val <a href="#val-encode">Encode</a> : code * codeword -&gt; codeword
  val <a href="#val-syndrome">Syndrome</a> : code * codeword -&gt; codeword
  val <a href="#val-weight">Weight</a> : codeword -&gt; int
  val <a href="#val-distance">Distance</a> : codeword * codeword -&gt; int
  val <a href="#val-applypermutation">ApplyPermutation</a> : Perm.t * codeword -&gt; codeword
  val <a href="#val-permutecode">PermuteCode</a> : Perm.t * code -&gt; code
  val <a href="#val-dual">Dual</a> : code -&gt; code
  val <a href="#val-isselforthogonal">IsSelfOrthogonal</a> : code -&gt; bool
  val <a href="#val-isselfdual">IsSelfDual</a> : code -&gt; bool
  val <a href="#val-puncturecode">PunctureCode</a> : code * int list -&gt; code
  val <a href="#val-shortencode">ShortenCode</a> : code * int list -&gt; code
  val <a href="#val-extendcode">ExtendCode</a> : code -&gt; code
  val <a href="#val-plotkinsum">PlotkinSum</a> : code * code -&gt; code
  val <a href="#val-directsum">DirectSum</a> : code * code -&gt; code
  val <a href="#val-sum">Sum</a> : code * code -&gt; code
  val <a href="#val-meet">Meet</a> : code * code -&gt; code
  val <a href="#val-hull">Hull</a> : code -&gt; code
  val <a href="#val-subcode">Subcode</a> : code * codeword list -&gt; code
  val <a href="#val-hammingcode">HammingCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-simplexcode">SimplexCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-golaycodebinary23">GolayCodeBinary23</a> : unit -&gt; code
  val <a href="#val-golaycodebinary24">GolayCodeBinary24</a> : unit -&gt; code
  val <a href="#val-golaycodeternary11">GolayCodeTernary11</a> : unit -&gt; code
  val <a href="#val-golaycodeternary12">GolayCodeTernary12</a> : unit -&gt; code
  val <a href="#val-cycliccode">CyclicCode</a> : FiniteField.field * int * poly -&gt; code
  val <a href="#val-constacycliccode">ConstaCyclicCode</a> : FiniteField.field * int * FiniteField.elt * poly -&gt; code
  val <a href="#val-bchcode">BCHCode</a> : {<a href="#fld-bchcode.field">field</a> : FiniteField.field, <a href="#fld-bchcode.length">length</a> : int, <a href="#fld-bchcode.delta">delta</a> : int, <a href="#fld-bchcode.b">b</a> : int} -&gt; code
  val <a href="#val-reedsolomoncode">ReedSolomonCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-grscode">GRSCode</a> : FiniteField.field * {<a href="#fld-grscode.evalpoints">evalPoints</a> : FiniteField.elt vector, <a href="#fld-grscode.multipliers">multipliers</a> : FiniteField.elt vector, <a href="#fld-grscode.dimension">dimension</a> : int} -&gt; code
  val <a href="#val-reedmullercode">ReedMullerCode</a> : int * int -&gt; code
  val <a href="#val-qrcode">QRCode</a> : FiniteField.field * int -&gt; code
  val <a href="#val-goppacode">GoppaCode</a> : {
    <a href="#fld-goppacode.basefield">baseField</a> : FiniteField.field,
    <a href="#fld-goppacode.extfield">extField</a> : FiniteField.field,
    <a href="#fld-goppacode.goppapoly">goppaPoly</a> : poly,
    <a href="#fld-goppacode.support">support</a> : FiniteField.elt vector
  } -&gt; code
  val <a href="#val-minimumweight">MinimumWeight</a> : budget -&gt; code -&gt; (min_weight_result, min_weight_partial) MathError.decision
  val <a href="#val-weightdistribution">WeightDistribution</a> : budget -&gt; code -&gt; weight_dist
  val <a href="#val-weightenumerator">WeightEnumerator</a> : budget -&gt; code -&gt; IntPoly.t
  val <a href="#val-macwilliamstransform">MacWilliamsTransform</a> : {<a href="#fld-macwilliamstransform.q">q</a> : IntInf.int, <a href="#fld-macwilliamstransform.length">length</a> : int, <a href="#fld-macwilliamstransform.card">card</a> : IntInf.int, <a href="#fld-macwilliamstransform.weightdist">weightDist</a> : weight_dist} -&gt; weight_dist
  val <a href="#val-cosetleaders">CosetLeaders</a> : budget -&gt; code -&gt; (codeword * codeword) list
  val <a href="#val-coveringradius">CoveringRadius</a> : budget -&gt; code -&gt; int
  val <a href="#val-syndromedecode">SyndromeDecode</a> : budget -&gt; code * codeword -&gt; codeword option
  val <a href="#val-decodebchrs">DecodeBchRs</a> : {
    <a href="#fld-decodebchrs.code">code</a> : code,
    <a href="#fld-decodebchrs.extfield">extField</a> : FiniteField.field,
    <a href="#fld-decodebchrs.alpha">alpha</a> : FiniteField.elt,
    <a href="#fld-decodebchrs.b">b</a> : int,
    <a href="#fld-decodebchrs.t">t</a> : int
  } -&gt; codeword -&gt; codeword option
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : budget -&gt; code -&gt; aut_group
  val <a href="#val-permutationgroup">PermutationGroup</a> : budget -&gt; code -&gt; aut_group
  val <a href="#val-isequivalent">IsEquivalent</a> : budget -&gt; code * code -&gt; bool
  val <a href="#val-singletonbound">SingletonBound</a> : int * int -&gt; int
  val <a href="#val-hammingbound">HammingBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-plotkinbound">PlotkinBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-griesmerbound">GriesmerBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-gilbertvarshamovlinearbound">GilbertVarshamovLinearBound</a> : IntInf.int * int * int -&gt; int
  val <a href="#val-bklc">BKLC</a> : bklc_hook option -&gt; IntInf.int * int * int -&gt; bklc_entry
end
</pre>

### <a name="type-code"></a>`code`

```sml
type code
```

Linear code handle ([`LinCode.t`](../../../math/code/sig/LIN_CODE.md#type-t), refined via `where type`).

### <a name="type-codeword"></a>`codeword`

```sml
type codeword = LinCode.codeword
```

Codeword vector over [`FiniteField.elt`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-elt) ([`LinCode.codeword`](../../../math/code/sig/LIN_CODE.md#type-codeword)).

### <a name="type-poly"></a>`poly`

```sml
type poly = LinCode.poly
```

Polynomial over [`FiniteField.elt`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-elt) ([`LinCode.poly`](../../../math/code/sig/LIN_CODE.md#type-poly)).

### <a name="type-weight_dist"></a>`weight_dist`

```sml
type weight_dist = LinCode.weight_dist
```

Weight distribution ([`LinCode.weight_dist`](../../../math/code/sig/LIN_CODE.md#type-weight_dist)).

### <a name="type-min_weight_result"></a>`min_weight_result`

```sml
type min_weight_result = LinCode.min_weight_result
```

Minimum weight result ([`LinCode.min_weight_result`](../../../math/code/sig/LIN_CODE.md#type-min_weight_result)).

### <a name="type-min_weight_partial"></a>`min_weight_partial`

```sml
type min_weight_partial = LinCode.min_weight_partial
```

Partial Brouwer-Zimmermann bounds ([`LinCode.min_weight_partial`](../../../math/code/sig/LIN_CODE.md#type-min_weight_partial)).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = LinCode.aut_group
```

Automorphism group summary ([`LinCode.aut_group`](../../../math/code/sig/LIN_CODE.md#type-aut_group)).

### <a name="type-standard_form"></a>`standard_form`

```sml
type standard_form = LinCode.standard_form
```

Systematic standard-form descriptor ([`LinCode.standard_form`](../../../math/code/sig/LIN_CODE.md#type-standard_form)).

### <a name="type-bklc_entry"></a>`bklc_entry`

```sml
type bklc_entry = LinCode.bklc_entry
```

BKLC minimum-distance interval ([`LinCode.bklc_entry`](../../../math/code/sig/LIN_CODE.md#type-bklc_entry)).

### <a name="type-bklc_hook"></a>`bklc_hook`

```sml
type bklc_hook = LinCode.bklc_hook
```

External BKLC lookup hook ([`LinCode.bklc_hook`](../../../math/code/sig/LIN_CODE.md#type-bklc_hook)).

### <a name="type-budget"></a>`budget`

```sml
type budget = CodeBudget.t
```

Coding-theory resource budget ([`CodeBudget.t`](../../../math/code/sig/CODE_BUDGET.md#type-t)).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default coding-theory budget ([`CodeBudget.default`](../../../math/code/sig/CODE_BUDGET.md#val-default)).

### <a name="val-strict16mibbudget"></a>`Strict16MiBBudget`

```sml
val Strict16MiBBudget : budget
```

Tight 16 MiB fixed-heap budget ([`CodeBudget.strict16MiB`](../../../math/code/sig/CODE_BUDGET.md#val-strict16mib)).

### <a name="val-linearcode"></a>`LinearCode`

```sml
val LinearCode : FiniteField.field * FiniteField.elt MatCtx.mat -> code
```

`LinearCode (f, g)` builds the linear code over `f` spanned by rows of `g`.

### <a name="val-linearcodefromparitycheck"></a>`LinearCodeFromParityCheck`

```sml
val LinearCodeFromParityCheck : FiniteField.field * FiniteField.elt MatCtx.mat -> code
```

`LinearCodeFromParityCheck (f, h)` builds `{c : c * h^T = 0}` over `f`.

### <a name="val-zerocode"></a>`ZeroCode`

```sml
val ZeroCode : FiniteField.field * int -> code
```

`ZeroCode (f, n)` constructs the `[n, 0]` zero code over `f`.

### <a name="val-universecode"></a>`UniverseCode`

```sml
val UniverseCode : FiniteField.field * int -> code
```

`UniverseCode (f, n)` constructs the `[n, n, 1]` ambient code over `f`.

### <a name="val-repetitioncode"></a>`RepetitionCode`

```sml
val RepetitionCode : FiniteField.field * int -> code
```

`RepetitionCode (f, n)` constructs the `[n, 1, n]` repetition code over `f`.

### <a name="val-zerosumcode"></a>`ZeroSumCode`

```sml
val ZeroSumCode : FiniteField.field * int -> code
```

`ZeroSumCode (f, n)` constructs the `[n, n - 1, 2]` zero-sum code over `f`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : code -> FiniteField.field
```

`BaseField c` returns the underlying [`FiniteField.field`](../../../math/algebra/sig/FINITE_FIELD_MOD.md#type-field) of `c`.

### <a name="val-length"></a>`Length`

```sml
val Length : code -> int
```

`Length c` returns the block length `n` of `c`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : code -> int
```

`Dimension c` returns the dimension `k` of `c`.

### <a name="val-redundancy"></a>`Redundancy`

```sml
val Redundancy : code -> int
```

`Redundancy c` returns `n - k`.

### <a name="val-cardinality"></a>`Cardinality`

```sml
val Cardinality : code -> IntInf.int
```

`Cardinality c` returns `q^k`.

### <a name="val-informationrate"></a>`InformationRate`

```sml
val InformationRate : code -> Rational.t
```

`InformationRate c` returns `k / n`.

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

### <a name="val-pivots"></a>`Pivots`

```sml
val Pivots : code -> int vector
```

`Pivots c` returns pivot column indices of `GeneratorMatrix c`.

### <a name="val-standardform"></a>`StandardForm`

```sml
val StandardForm : code -> standard_form
```

`StandardForm c` returns systematic `[I_k | A]` standard form of `c`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : code * code -> bool
```

`Equal (c1, c2)` tests equality of linear codes `c1` and `c2`.

### <a name="val-issubcode"></a>`IsSubcode`

```sml
val IsSubcode : code * code -> bool
```

`IsSubcode (sub, sup)` returns `true` iff `sub <= sup`.

### <a name="val-member"></a>`Member`

```sml
val Member : code * codeword -> bool
```

`Member (c, v)` tests whether `v` is a codeword of `c`.

### <a name="val-encode"></a>`Encode`

```sml
val Encode : code * codeword -> codeword
```

`Encode (c, msg)` encodes information vector `msg` into a codeword of `c`.

### <a name="val-syndrome"></a>`Syndrome`

```sml
val Syndrome : code * codeword -> codeword
```

`Syndrome (c, v)` computes the syndrome `v * H^T`.

### <a name="val-weight"></a>`Weight`

```sml
val Weight : codeword -> int
```

`Weight v` returns the Hamming weight of `v`.

### <a name="val-distance"></a>`Distance`

```sml
val Distance : codeword * codeword -> int
```

`Distance (u, v)` returns the Hamming distance between `u` and `v`.

### <a name="val-applypermutation"></a>`ApplyPermutation`

```sml
val ApplyPermutation : Perm.t * codeword -> codeword
```

`ApplyPermutation (p, v)` applies 1-based right-action permutation `p` to `v`.

### <a name="val-permutecode"></a>`PermuteCode`

```sml
val PermuteCode : Perm.t * code -> code
```

`PermuteCode (p, c)` permutes the coordinates of `c` by `p`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : code -> code
```

`Dual c` returns the orthogonal dual code `C^perp`.

### <a name="val-isselforthogonal"></a>`IsSelfOrthogonal`

```sml
val IsSelfOrthogonal : code -> bool
```

`IsSelfOrthogonal c` returns `true` iff `C <= C^perp`.

### <a name="val-isselfdual"></a>`IsSelfDual`

```sml
val IsSelfDual : code -> bool
```

`IsSelfDual c` returns `true` iff `C = C^perp`.

### <a name="val-puncturecode"></a>`PunctureCode`

```sml
val PunctureCode : code * int list -> code
```

`PunctureCode (c, coords)` punctures `c` at 0-based positions `coords`.

### <a name="val-shortencode"></a>`ShortenCode`

```sml
val ShortenCode : code * int list -> code
```

`ShortenCode (c, coords)` shortens `c` at 0-based positions `coords`.

### <a name="val-extendcode"></a>`ExtendCode`

```sml
val ExtendCode : code -> code
```

`ExtendCode c` extends `c` with an overall parity-check coordinate.

### <a name="val-plotkinsum"></a>`PlotkinSum`

```sml
val PlotkinSum : code * code -> code
```

`PlotkinSum (c1, c2)` forms the Plotkin `(u | u + v)` code.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : code * code -> code
```

`DirectSum (c1, c2)` forms the direct sum `[n1 + n2, k1 + k2]`.

### <a name="val-sum"></a>`Sum`

```sml
val Sum : code * code -> code
```

`Sum (c1, c2)` computes `c1 + c2`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : code * code -> code
```

`Meet (c1, c2)` computes `c1 cap c2`.

### <a name="val-hull"></a>`Hull`

```sml
val Hull : code -> code
```

`Hull c` returns `C cap C^perp`.

### <a name="val-subcode"></a>`Subcode`

```sml
val Subcode : code * codeword list -> code
```

`Subcode (c, gens)` builds the subcode of `c` spanned by `gens`.

### <a name="val-hammingcode"></a>`HammingCode`

```sml
val HammingCode : FiniteField.field * int -> code
```

`HammingCode (f, r)` constructs the Hamming code of redundancy `r` over `f`.

### <a name="val-simplexcode"></a>`SimplexCode`

```sml
val SimplexCode : FiniteField.field * int -> code
```

`SimplexCode (f, r)` constructs the simplex code dual to `HammingCode (f, r)`.

### <a name="val-golaycodebinary23"></a>`GolayCodeBinary23`

```sml
val GolayCodeBinary23 : unit -> code
```

`GolayCodeBinary23 ()` constructs the `[23, 12, 7]` binary Golay code `G_23`.

### <a name="val-golaycodebinary24"></a>`GolayCodeBinary24`

```sml
val GolayCodeBinary24 : unit -> code
```

`GolayCodeBinary24 ()` constructs the `[24, 12, 8]` extended binary Golay code `G_24`.

### <a name="val-golaycodeternary11"></a>`GolayCodeTernary11`

```sml
val GolayCodeTernary11 : unit -> code
```

`GolayCodeTernary11 ()` constructs the `[11, 6, 5]` ternary Golay code `G_11`.

### <a name="val-golaycodeternary12"></a>`GolayCodeTernary12`

```sml
val GolayCodeTernary12 : unit -> code
```

`GolayCodeTernary12 ()` constructs the `[12, 6, 6]` extended ternary Golay code `G_12`.

### <a name="val-cycliccode"></a>`CyclicCode`

```sml
val CyclicCode : FiniteField.field * int * poly -> code
```

`CyclicCode (f, n, genPoly)` constructs the cyclic code of length `n` generated by `genPoly`.

### <a name="val-constacycliccode"></a>`ConstaCyclicCode`

```sml
val ConstaCyclicCode : FiniteField.field * int * FiniteField.elt * poly -> code
```

`ConstaCyclicCode (f, n, lambda, genPoly)` constructs the `lambda`\-constacyclic code.

### <a name="val-bchcode"></a>`BCHCode`

```sml
val BCHCode : {field : FiniteField.field, length : int, delta : int, b : int} -> code
```

`BCHCode spec` constructs a BCH code from `{field, length, delta, b}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bchcode.field"></a>`field` | `FiniteField.field` |  |
| <a name="fld-bchcode.length"></a>`length` | `int` |  |
| <a name="fld-bchcode.delta"></a>`delta` | `int` |  |
| <a name="fld-bchcode.b"></a>`b` | `int` |  |

### <a name="val-reedsolomoncode"></a>`ReedSolomonCode`

```sml
val ReedSolomonCode : FiniteField.field * int -> code
```

`ReedSolomonCode (f, d)` constructs the narrow-sense `[q - 1, q - d, d]` Reed-Solomon code.

### <a name="val-grscode"></a>`GRSCode`

```sml
val GRSCode : FiniteField.field * {evalPoints : FiniteField.elt vector, multipliers : FiniteField.elt vector, dimension : int} -> code
```

`GRSCode (f, spec)` constructs a generalized Reed-Solomon code over `f`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grscode.evalpoints"></a>`evalPoints` | `FiniteField.elt vector` |  |
| <a name="fld-grscode.multipliers"></a>`multipliers` | `FiniteField.elt vector` |  |
| <a name="fld-grscode.dimension"></a>`dimension` | `int` |  |

### <a name="val-reedmullercode"></a>`ReedMullerCode`

```sml
val ReedMullerCode : int * int -> code
```

`ReedMullerCode (r, m)` constructs the binary Reed-Muller code `RM(r, m)`.

### <a name="val-qrcode"></a>`QRCode`

```sml
val QRCode : FiniteField.field * int -> code
```

`QRCode (f, p)` constructs the cyclic quadratic residue code of prime length `p`.

### <a name="val-goppacode"></a>`GoppaCode`

```sml
val GoppaCode : {
  baseField : FiniteField.field,
  extField : FiniteField.field,
  goppaPoly : poly,
  support : FiniteField.elt vector
} -> code
```

`GoppaCode spec` constructs the classical subfield-subcode Goppa code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-goppacode.basefield"></a>`baseField` | `FiniteField.field` |  |
| <a name="fld-goppacode.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-goppacode.goppapoly"></a>`goppaPoly` | `poly` |  |
| <a name="fld-goppacode.support"></a>`support` | `FiniteField.elt vector` |  |

### <a name="val-minimumweight"></a>`MinimumWeight`

```sml
val MinimumWeight : budget -> code -> (min_weight_result, min_weight_partial) MathError.decision
```

`MinimumWeight bdg c` computes exact minimum Hamming weight via Brouwer-Zimmermann.

### <a name="val-weightdistribution"></a>`WeightDistribution`

```sml
val WeightDistribution : budget -> code -> weight_dist
```

`WeightDistribution bdg c` computes exact weight distribution `[(w, A_w)]`.

### <a name="val-weightenumerator"></a>`WeightEnumerator`

```sml
val WeightEnumerator : budget -> code -> IntPoly.t
```

`WeightEnumerator bdg c` returns the weight enumerator polynomial in `Z[x]`.

### <a name="val-macwilliamstransform"></a>`MacWilliamsTransform`

```sml
val MacWilliamsTransform : {q : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist
```

`MacWilliamsTransform spec` transforms a weight distribution to its dual via Krawtchouk polynomials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macwilliamstransform.q"></a>`q` | `IntInf.int` |  |
| <a name="fld-macwilliamstransform.length"></a>`length` | `int` |  |
| <a name="fld-macwilliamstransform.card"></a>`card` | `IntInf.int` |  |
| <a name="fld-macwilliamstransform.weightdist"></a>`weightDist` | `weight_dist` |  |

### <a name="val-cosetleaders"></a>`CosetLeaders`

```sml
val CosetLeaders : budget -> code -> (codeword * codeword) list
```

`CosetLeaders bdg c` enumerates minimum-weight coset leaders `(syndrome, leader)`.

### <a name="val-coveringradius"></a>`CoveringRadius`

```sml
val CoveringRadius : budget -> code -> int
```

`CoveringRadius bdg c` computes the exact covering radius of `c`.

### <a name="val-syndromedecode"></a>`SyndromeDecode`

```sml
val SyndromeDecode : budget -> code * codeword -> codeword option
```

`SyndromeDecode bdg (c, r)` decodes received word `r` via coset-leader lookup.

### <a name="val-decodebchrs"></a>`DecodeBchRs`

```sml
val DecodeBchRs : {
  code : code,
  extField : FiniteField.field,
  alpha : FiniteField.elt,
  b : int,
  t : int
} -> codeword -> codeword option
```

`DecodeBchRs spec r` runs Berlekamp-Massey/Forney algebraic BCH/RS decoding on `r`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebchrs.code"></a>`code` | `code` |  |
| <a name="fld-decodebchrs.extfield"></a>`extField` | `FiniteField.field` |  |
| <a name="fld-decodebchrs.alpha"></a>`alpha` | `FiniteField.elt` |  |
| <a name="fld-decodebchrs.b"></a>`b` | `int` |  |
| <a name="fld-decodebchrs.t"></a>`t` | `int` |  |

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : budget -> code -> aut_group
```

`AutomorphismGroup bdg c` computes the monomial automorphism group of `c` via nauty.

### <a name="val-permutationgroup"></a>`PermutationGroup`

```sml
val PermutationGroup : budget -> code -> aut_group
```

`PermutationGroup bdg c` computes the coordinate permutation automorphism subgroup of `c`.

### <a name="val-isequivalent"></a>`IsEquivalent`

```sml
val IsEquivalent : budget -> code * code -> bool
```

`IsEquivalent bdg (c1, c2)` tests monomial equivalence of `c1` and `c2`.

### <a name="val-singletonbound"></a>`SingletonBound`

```sml
val SingletonBound : int * int -> int
```

`SingletonBound (n, k)` returns the Singleton upper bound on distance.

### <a name="val-hammingbound"></a>`HammingBound`

```sml
val HammingBound : IntInf.int * int * int -> int
```

`HammingBound (q, n, k)` returns the Hamming sphere-packing upper bound.

### <a name="val-plotkinbound"></a>`PlotkinBound`

```sml
val PlotkinBound : IntInf.int * int * int -> int
```

`PlotkinBound (q, n, k)` returns the linear Plotkin upper bound.

### <a name="val-griesmerbound"></a>`GriesmerBound`

```sml
val GriesmerBound : IntInf.int * int * int -> int
```

`GriesmerBound (q, k, d)` returns the Griesmer lower bound on length `n`.

### <a name="val-gilbertvarshamovlinearbound"></a>`GilbertVarshamovLinearBound`

```sml
val GilbertVarshamovLinearBound : IntInf.int * int * int -> int
```

`GilbertVarshamovLinearBound (q, n, k)` returns the Varshamov existence lower bound.

### <a name="val-bklc"></a>`BKLC`

```sml
val BKLC : bklc_hook option -> IntInf.int * int * int -> bklc_entry
```

`BKLC hookOpt (q, n, k)` returns best-known linear code distance bounds `[dMin, dMax]`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp\_sig.sml; do not edit.</sub>
