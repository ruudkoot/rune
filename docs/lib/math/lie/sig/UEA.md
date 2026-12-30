# signature UEA

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **UEA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/uea\_sig.sml](../../../../../lib/math/lie/uea_sig.sml) |

## Synopsis

```sml
signature UEA
structure Uea :> UEA where type 'k lie_alg = 'k LieAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Uea`](../str/Uea.md) | Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt (PBW) basis multiplication via commutation straightening, filtration degree, Hopf antipode, quadratic Casimir element, central subalgebra basis, and finite-dimensional highest-weight Verma quotients `L(lambda) = U(g) / I_lambda`. | [lib/math/lie/uea.sml](../../../../../lib/math/lie/uea.sml) |

Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt
(PBW) basis multiplication via Chevalley commutation, filtration, Casimir and
central elements, and finite-dimensional Verma quotients.

All PBW straightening enforces `#maxPbwDegree` from [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t) to prevent
unbounded degree growth inside a 16 MiB fixed-heap VM.

**Equivalents** Magma V2.30 `H110` (`Universal Enveloping Algebras`),
`UniversalEnvelopingAlgebra`, `IntegralUEA`, `CasimirElement`, `Centre`,
`HighestWeightModule`; GAP 4.12.1 `UniversalEnvelopingAlgebra`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[PBW arithmetic, Hopf antipode, Casimir, center, and Verma quotients](#pbw-arithmetic-hopf-antipode-casimir-center-and-verma-quotients)

## Interface

<pre>
signature UEA =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxliedim">maxLieDim</a> : int,
    <a href="#fld-budget.maxroots">maxRoots</a> : int,
    <a href="#fld-budget.maxweylorder">maxWeylOrder</a> : int,
    <a href="#fld-budget.maxpbwdegree">maxPbwDegree</a> : int,
    <a href="#fld-budget.maxweightdim">maxWeightDim</a> : int,
    <a href="#fld-budget.maxkllength">maxKlLength</a> : int,
    <a href="#fld-budget.maxkmheight">maxKmHeight</a> : int
  }
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type <a href="#type-pbw_mono">pbw_mono</a> = (int * int) list
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a>
  type 'k <a href="#type-verma_quotient">verma_quotient</a> = {
    <a href="#fld-verma_quotient.highestweight">highestWeight</a> : 'k vector,
    <a href="#fld-verma_quotient.dim">dim</a> : int,
    <a href="#fld-verma_quotient.basis">basis</a> : pbw_mono vector,
    <a href="#fld-verma_quotient.actionmatrices">actionMatrices</a> : 'k MatCtx.mat vector
  }
  val <a href="#val-make">make</a> : budget -&gt; 'k lie_alg -&gt; 'k t
  val <a href="#val-liealgebra">lieAlgebra</a> : 'k t -&gt; 'k lie_alg
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-numgenerators">numGenerators</a> : 'k t -&gt; int
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-one">one</a> : 'k t -&gt; 'k elt
  val <a href="#val-fromscalar">fromScalar</a> : 'k t * 'k -&gt; 'k elt
  val <a href="#val-generator">generator</a> : 'k t * int -&gt; 'k elt
  val <a href="#val-fromlieelt">fromLieElt</a> : 'k t * 'k vector -&gt; 'k elt
  val <a href="#val-fromterms">fromTerms</a> : 'k t * ('k * pbw_mono) list -&gt; 'k elt
  val <a href="#val-toterms">toTerms</a> : 'k elt -&gt; ('k * pbw_mono) list
  val <a href="#val-iszero">isZero</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-equal">equal</a> : 'k t * 'k elt * 'k elt -&gt; bool
  val <a href="#val-filtrationdegree">filtrationDegree</a> : 'k elt -&gt; int
  val <a href="#val-tostring">toString</a> : 'k t * 'k elt -&gt; string
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : budget -&gt; 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-pow">pow</a> : budget -&gt; 'k t * 'k elt * int -&gt; 'k elt
  val <a href="#val-commutator">commutator</a> : budget -&gt; 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-antipode">antipode</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-casimirelement">casimirElement</a> : budget -&gt; 'k t -&gt; 'k elt
  val <a href="#val-iscentral">isCentral</a> : budget -&gt; 'k t * 'k elt -&gt; bool
  val <a href="#val-centerbasisuptodegree">centerBasisUpToDegree</a> : budget -&gt; 'k t * int -&gt; ('k elt list, 'k elt list) MathError.decision
  val <a href="#val-vermaquotient">vermaQuotient</a> :
      budget -&gt; 'k t * 'k vector -&gt; ('k verma_quotient, int) MathError.decision
  val <a href="#val-algebractx">algebraCtx</a> : budget -&gt; 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxLieDim : int,
  maxRoots : int,
  maxWeylOrder : int,
  maxPbwDegree : int,
  maxWeightDim : int,
  maxKlLength : int,
  maxKmHeight : int
}
```

Explicit Lie-theory resource budget matching [`LIE_BUDGET.t`](../sig/LIE_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxliedim"></a>`maxLieDim` | `int` |  |
| <a name="fld-budget.maxroots"></a>`maxRoots` | `int` |  |
| <a name="fld-budget.maxweylorder"></a>`maxWeylOrder` | `int` |  |
| <a name="fld-budget.maxpbwdegree"></a>`maxPbwDegree` | `int` |  |
| <a name="fld-budget.maxweightdim"></a>`maxWeightDim` | `int` |  |
| <a name="fld-budget.maxkllength"></a>`maxKlLength` | `int` |  |
| <a name="fld-budget.maxkmheight"></a>`maxKmHeight` | `int` |  |

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-pbw_mono"></a>`pbw_mono`

```sml
type pbw_mono = (int * int) list
```

Canonical PBW monomial `x_{i_1}^{e_1} * ... * x_{i_k}^{e_k}` with strictly ascending 0-based `i_j` and `e_j > 0`.

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Universal enveloping algebra `U(g)` over `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Element of `U(g)` stored as a canonical sparse PBW linear combination.

### <a name="type-verma_quotient"></a>`verma_quotient`

```sml
type 'k verma_quotient = {
  highestWeight : 'k vector,
  dim : int,
  basis : pbw_mono vector,
  actionMatrices : 'k MatCtx.mat vector
}
```

Finite-dimensional irreducible Verma quotient `L(lambda) = U(g) / I_lambda` with explicit PBW action matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verma_quotient.highestweight"></a>`highestWeight` | `'k vector` |  |
| <a name="fld-verma_quotient.dim"></a>`dim` | `int` |  |
| <a name="fld-verma_quotient.basis"></a>`basis` | `pbw_mono vector` |  |
| <a name="fld-verma_quotient.actionmatrices"></a>`actionMatrices` | `'k MatCtx.mat vector` |  |

## Construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : budget -> 'k lie_alg -> 'k t
```

`make bdg l` constructs the universal enveloping algebra `U(l)` using the ordered basis of `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `dim l` exceeds `#maxLieDim bdg`.

**Equivalents** Magma V2.30 `UniversalEnvelopingAlgebra`.

### <a name="val-liealgebra"></a>`lieAlgebra`

```sml
val lieAlgebra : 'k t -> 'k lie_alg
```

`lieAlgebra u` returns the underlying Lie algebra `g` of `u`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field u` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `u`.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : 'k t -> int
```

`numGenerators u` returns `dim g`, the number of PBW generators of `u`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero u` returns the zero element `0` of `u`.

### <a name="val-one"></a>`one`

```sml
val one : 'k t -> 'k elt
```

`one u` returns the multiplicative identity `1` of `u`.

### <a name="val-fromscalar"></a>`fromScalar`

```sml
val fromScalar : 'k t * 'k -> 'k elt
```

`fromScalar (u, c)` embeds base scalar `c` into `u`.

### <a name="val-generator"></a>`generator`

```sml
val generator : 'k t * int -> 'k elt
```

`generator (u, i)` returns the `i`\-th PBW basis generator `x_i` (`0 <= i < numGenerators u`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i` is out of bounds.

### <a name="val-fromlieelt"></a>`fromLieElt`

```sml
val fromLieElt : 'k t * 'k vector -> 'k elt
```

`fromLieElt (u, v)` embeds Lie algebra element `v` into degree `<= 1` of `u`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if length of `v` differs from `numGenerators u`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'k t * ('k * pbw_mono) list -> 'k elt
```

`fromTerms (u, terms)` builds a canonical PBW element from `(coeff, pbw_mono)` terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any monomial has non-positive exponent or out-of-range index.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'k elt -> ('k * pbw_mono) list
```

`toTerms x` extracts canonical sorted nonzero `(coeff, pbw_mono)` pairs of `x`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'k t * 'k elt -> bool
```

`isZero (u, x)` tests whether `x = 0` in `u`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k t * 'k elt * 'k elt -> bool
```

`equal (u, x, y)` tests exact PBW equality `x = y` in `u`.

### <a name="val-filtrationdegree"></a>`filtrationDegree`

```sml
val filtrationDegree : 'k elt -> int
```

`filtrationDegree x` returns the PBW filtration degree `max sum e_j` (`~1` for zero).

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k t * 'k elt -> string
```

`toString (u, x)` formats `x` in canonical ASCII PBW monomial notation.

## PBW arithmetic, Hopf antipode, Casimir, center, and Verma quotients

### <a name="val-add"></a>`add`

```sml
val add : 'k t * 'k elt * 'k elt -> 'k elt
```

`add (u, x, y)` computes `x + y` in `u`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k t * 'k elt * 'k elt -> 'k elt
```

`sub (u, x, y)` computes `x - y` in `u`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k t * 'k elt -> 'k elt
```

`neg (u, x)` computes `-x` in `u`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k t * 'k * 'k elt -> 'k elt
```

`scale (u, c, x)` computes `c * x` in `u`.

### <a name="val-mul"></a>`mul`

```sml
val mul : budget -> 'k t * 'k elt * 'k elt -> 'k elt
```

`mul bdg (u, x, y)` multiplies `x * y` via exact PBW commutation straightening bounded by `#maxPbwDegree bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the resulting filtration degree exceeds `#maxPbwDegree bdg`.

### <a name="val-pow"></a>`pow`

```sml
val pow : budget -> 'k t * 'k elt * int -> 'k elt
```

`pow bdg (u, x, k)` computes `x^k` (`k >= 0`) in `u` bounded by `#maxPbwDegree bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `k < 0` or degree exceeds budget.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : budget -> 'k t * 'k elt * 'k elt -> 'k elt
```

`commutator bdg (u, x, y)` computes `[x, y] = x * y - y * x` in `u`.

### <a name="val-antipode"></a>`antipode`

```sml
val antipode : 'k t * 'k elt -> 'k elt
```

`antipode (u, x)` applies the Hopf algebra antipode `S(x_i) = -x_i`, `S(ab) = S(b)S(a)` in `u`.

### <a name="val-casimirelement"></a>`casimirElement`

```sml
val casimirElement : budget -> 'k t -> 'k elt
```

`casimirElement bdg u` computes the quadratic Casimir element `sum e_i * e^i` for semisimple `g` via dual Killing basis.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Singular` if the Killing form of `g` is degenerate.

**Equivalents** Magma V2.30 `CasimirElement`.

### <a name="val-iscentral"></a>`isCentral`

```sml
val isCentral : budget -> 'k t * 'k elt -> bool
```

`isCentral bdg (u, x)` tests `[x, g_i] = 0` for all Lie generators `g_i` of `u`.

### <a name="val-centerbasisuptodegree"></a>`centerBasisUpToDegree`

```sml
val centerBasisUpToDegree : budget -> 'k t * int -> ('k elt list, 'k elt list) MathError.decision
```

`centerBasisUpToDegree bdg (u, maxDeg)` computes a basis of central elements in filtration degree `<= maxDeg`.

**Equivalents** Magma V2.30 `Centre`.

### <a name="val-vermaquotient"></a>`vermaQuotient`

```sml
val vermaQuotient :
    budget -> 'k t * 'k vector -> ('k verma_quotient, int) MathError.decision
```

`vermaQuotient bdg (u, highestWeight)` builds the finite-dimensional irreducible quotient of Verma module `M(highestWeight)`.

Requires `g` to be given in a Chevalley/triangular basis and enforces `#maxWeightDim bdg`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : budget -> 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx bdg u` exposes `u` as a first-class associative [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx) guarded by `bdg`.

---

<sub>Generated by runedoc from lib/math/lie/uea\_sig.sml; do not edit.</sub>
