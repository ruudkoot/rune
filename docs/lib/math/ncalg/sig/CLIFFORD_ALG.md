# signature CLIFFORD_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **CLIFFORD_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/clifford\_alg\_sig.sml](../../../../../lib/math/ncalg/clifford_alg_sig.sml) |

## Synopsis

```sml
signature CLIFFORD_ALG
structure CliffordAlg :> CLIFFORD_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CliffordAlg`](../str/CliffordAlg.md) | Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields `'k RingCtx.field_ctx`, including full characteristic-2 quadratic form support (`v^2 = Q(v) * 1`, `u*v + v*u = B_Q(u, v) * 1`). | [lib/math/ncalg/clifford\_alg.sml](../../../../../lib/math/ncalg/clifford_alg.sml) |

Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields
`'k RingCtx.field_ctx` including full characteristic-2 support.

Represents `Cl(V, Q)` of dimension `2^n` via bitmask-indexed basis elements
with quadratic form `Q(v) = v * A * v^T` (`v^2 = Q(v) * 1`, `u*v + v*u = B(u, v) * 1`),
providing Z/2-grading, even subalgebra `Cl_0`, main/reversion/Clifford
conjugations, center, spinor norm, twisted adjoint action, and faithful
spinor/matrix representations.

**Equivalents** Magma V2.30 `H97` (`Clifford Algebras`), `CliffordAlgebra`,
`EvenSubalgebra`, `MainInvolution`, `MainAntiautomorphism`, `Centre`,
`SpinorNorm`, `HomogeneousComponent`, `RepresentationMatrix`; SymPy
`CliffordAlgebra`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, Z/2-grading, and conjugations](#arithmetic-z2-grading-and-conjugations) &middot;
[Even subalgebra, center, spinor norm, and representations](#even-subalgebra-center-spinor-norm-and-representations)

## Interface

<pre>
signature CLIFFORD_ALG =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a>
  datatype <a href="#type-parity">parity</a> =
      <a href="#con-even">Even</a>
    | <a href="#con-odd">Odd</a>
  type 'k <a href="#type-spinor_rep">spinor_rep</a> = {
    <a href="#fld-spinor_rep.repdim">repDim</a> : int,
    <a href="#fld-spinor_rep.field">field</a> : 'k RingCtx.field_ctx,
    <a href="#fld-spinor_rep.genimages">genImages</a> : 'k MatCtx.mat vector,
    <a href="#fld-spinor_rep.eval">eval</a> : 'k elt -&gt; 'k MatCtx.mat,
    <a href="#fld-spinor_rep.isfaithful">isFaithful</a> : bool
  }
  val <a href="#val-fromquadmatrix">fromQuadMatrix</a> : budget -&gt; 'k RingCtx.field_ctx * 'k MatCtx.mat -&gt; 'k t
  val <a href="#val-fromdiagonal">fromDiagonal</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector -&gt; 'k t
  val <a href="#val-frompolarspace">fromPolarSpace</a> : budget -&gt; 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-vectordim">vectorDim</a> : 'k t -&gt; int
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-quadmatrix">quadMatrix</a> : 'k t -&gt; 'k MatCtx.mat
  val <a href="#val-bilinearmatrix">bilinearMatrix</a> : 'k t -&gt; 'k MatCtx.mat
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-one">one</a> : 'k t -&gt; 'k elt
  val <a href="#val-fromscalar">fromScalar</a> : 'k t * 'k -&gt; 'k elt
  val <a href="#val-fromvector">fromVector</a> : 'k t * 'k vector -&gt; 'k elt
  val <a href="#val-basiselt">basisElt</a> : 'k t * int -&gt; 'k elt
  val <a href="#val-frombitmaskterms">fromBitmaskTerms</a> : 'k t * (int * 'k) list -&gt; 'k elt
  val <a href="#val-fromcoords">fromCoords</a> : 'k t * 'k vector -&gt; 'k elt
  val <a href="#val-tocoords">toCoords</a> : 'k t * 'k elt -&gt; 'k vector
  val <a href="#val-iszero">isZero</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-equal">equal</a> : 'k t * 'k elt * 'k elt -&gt; bool
  val <a href="#val-tostring">toString</a> : 'k t * 'k elt -&gt; string
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-pow">pow</a> : 'k t * 'k elt * IntInf.int -&gt; 'k elt
  val <a href="#val-invopt">invOpt</a> : 'k t * 'k elt -&gt; 'k elt option
  val <a href="#val-evenpart">evenPart</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-oddpart">oddPart</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-iseven">isEven</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-isodd">isOdd</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-parityopt">parityOpt</a> : 'k t * 'k elt -&gt; parity option
  val <a href="#val-gradepart">gradePart</a> : 'k t * 'k elt * int -&gt; 'k elt
  val <a href="#val-maininvolution">mainInvolution</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-reversion">reversion</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-cliffordconjugation">cliffordConjugation</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-evensubalgebra">evenSubalgebra</a> : 'k t -&gt; {<a href="#fld-evensubalgebra.dim">dim</a> : int, <a href="#fld-evensubalgebra.basis">basis</a> : 'k elt vector, <a href="#fld-evensubalgebra.multables">mulTables</a> : 'k MatCtx.mat vector}
  val <a href="#val-center">center</a> : 'k t -&gt; {<a href="#fld-center.dim">dim</a> : int, <a href="#fld-center.basis">basis</a> : 'k elt vector, <a href="#fld-center.pseudoscalaropt">pseudoscalarOpt</a> : 'k elt option}
  val <a href="#val-isinlipschitzgroup">isInLipschitzGroup</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-spinornorm">spinorNorm</a> : 'k t * 'k elt -&gt; 'k option
  val <a href="#val-twistedadjointaction">twistedAdjointAction</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat option
  val <a href="#val-regularmatrixrep">regularMatrixRep</a> : 'k t -&gt; 'k spinor_rep
  val <a href="#val-spinorrep">spinorRep</a> : budget -&gt; 'k t -&gt; 'k spinor_rep
  val <a href="#val-tomultables">toMulTables</a> : 'k t -&gt; 'k MatCtx.mat vector
  val <a href="#val-algebractx">algebraCtx</a> : 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Clifford algebra `Cl(V, Q)` over `'k RingCtx.field_ctx` of vector dimension `n` and algebra dimension `2^n`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Element of `Cl(V, Q)` represented over the `2^n` canonical bitmask basis `e_S`.

### <a name="type-parity"></a>`parity`

```sml
datatype parity =
    Even
  | Odd
```

Z/2-grading parity of a homogeneous Clifford element.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-even"></a>`Even` |  | Lies in the even subalgebra `Cl_0(V, Q)`. |
| <a name="con-odd"></a>`Odd` |  | Lies in the odd subspace `Cl_1(V, Q)`. |

### <a name="type-spinor_rep"></a>`spinor_rep`

```sml
type 'k spinor_rep = {
  repDim : int,
  field : 'k RingCtx.field_ctx,
  genImages : 'k MatCtx.mat vector,
  eval : 'k elt -> 'k MatCtx.mat,
  isFaithful : bool
}
```

Faithful matrix or spinor representation of `Cl(V, Q)` over `'k RingCtx.field_ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spinor_rep.repdim"></a>`repDim` | `int` |  |
| <a name="fld-spinor_rep.field"></a>`field` | `'k RingCtx.field_ctx` |  |
| <a name="fld-spinor_rep.genimages"></a>`genImages` | `'k MatCtx.mat vector` |  |
| <a name="fld-spinor_rep.eval"></a>`eval` | `'k elt -> 'k MatCtx.mat` |  |
| <a name="fld-spinor_rep.isfaithful"></a>`isFaithful` | `bool` |  |

## Construction and inspection

### <a name="val-fromquadmatrix"></a>`fromQuadMatrix`

```sml
val fromQuadMatrix : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k t
```

`fromQuadMatrix bdg (ctx, qMat)` builds `Cl(K^n, Q)` with `Q(v) = v * qMat * v^T` (valid in all characteristics including char `2`).

Enforces `0 <= n <= #maxCliffordDim bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Budget` if `qMat` is non-square or `n` exceeds budget.

**Equivalents** Magma V2.30 `CliffordAlgebra`.

### <a name="val-fromdiagonal"></a>`fromDiagonal`

```sml
val fromDiagonal : budget -> 'k RingCtx.field_ctx * 'k vector -> 'k t
```

`fromDiagonal bdg (ctx, diag)` builds `Cl(K^n, Q)` for diagonal quadratic form `Q(v) = sum diag[i] * v_i^2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `Vector.length diag > #maxCliffordDim bdg`.

### <a name="val-frompolarspace"></a>`fromPolarSpace`

```sml
val fromPolarSpace : budget -> 'k PolarSpace.t -> 'k t
```

`fromPolarSpace bdg space` builds `Cl(V, Q)` from an orthogonal [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t) (`OrthogonalSym` or `OrthogonalQuad`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `space` is not orthogonal or dimension exceeds budget.

**Equivalents** Magma V2.30 `CliffordAlgebra(V)`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field cl` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-vectordim"></a>`vectorDim`

```sml
val vectorDim : 'k t -> int
```

`vectorDim cl` returns `n = dim(V)`.

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim cl` returns `2^n = dim(Cl(V, Q))`.

### <a name="val-quadmatrix"></a>`quadMatrix`

```sml
val quadMatrix : 'k t -> 'k MatCtx.mat
```

`quadMatrix cl` returns the upper-triangular quadratic form matrix `A` with `Q(v) = v * A * v^T`.

### <a name="val-bilinearmatrix"></a>`bilinearMatrix`

```sml
val bilinearMatrix : 'k t -> 'k MatCtx.mat
```

`bilinearMatrix cl` returns the symmetric polar form matrix `B = A + A^T` with `u*v + v*u = B(u, v) * 1`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero cl` returns `0` in `cl`.

### <a name="val-one"></a>`one`

```sml
val one : 'k t -> 'k elt
```

`one cl` returns `1 = e_0` in `cl`.

### <a name="val-fromscalar"></a>`fromScalar`

```sml
val fromScalar : 'k t * 'k -> 'k elt
```

`fromScalar (cl, c)` embeds scalar `c * 1` into `cl`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : 'k t * 'k vector -> 'k elt
```

`fromVector (cl, v)` embeds degree-1 vector `v in V` into `cl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> vectorDim cl`.

### <a name="val-basiselt"></a>`basisElt`

```sml
val basisElt : 'k t * int -> 'k elt
```

`basisElt (cl, mask)` returns basis blade `e_{i_1} * ... * e_{i_k}` indexed by bitmask `mask` (`0 <= mask < dim cl`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mask` is out of range.

### <a name="val-frombitmaskterms"></a>`fromBitmaskTerms`

```sml
val fromBitmaskTerms : 'k t * (int * 'k) list -> 'k elt
```

`fromBitmaskTerms (cl, terms)` builds an element from `(mask, coeff)` pairs, combining duplicates.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any bitmask is out of range.

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : 'k t * 'k vector -> 'k elt
```

`fromCoords (cl, cs)` builds an element from a length-`2^n` bitmask coordinate vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length cs <> dim cl`.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : 'k t * 'k elt -> 'k vector
```

`toCoords (cl, x)` returns the length-`2^n` bitmask coordinate vector of `x`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'k t * 'k elt -> bool
```

`isZero (cl, x)` tests whether `x = 0`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k t * 'k elt * 'k elt -> bool
```

`equal (cl, x, y)` tests equality `x = y`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k t * 'k elt -> string
```

`toString (cl, x)` formats `x` in readable blade notation.

## Arithmetic, Z/2-grading, and conjugations

### <a name="val-add"></a>`add`

```sml
val add : 'k t * 'k elt * 'k elt -> 'k elt
```

`add (cl, x, y)` computes `x + y`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k t * 'k elt * 'k elt -> 'k elt
```

`sub (cl, x, y)` computes `x - y`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k t * 'k elt -> 'k elt
```

`neg (cl, x)` computes `-x`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k t * 'k * 'k elt -> 'k elt
```

`scale (cl, c, x)` computes `c * x`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k t * 'k elt * 'k elt -> 'k elt
```

`mul (cl, x, y)` computes the Clifford product `x * y`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'k t * 'k elt * IntInf.int -> 'k elt
```

`pow (cl, x, k)` computes `x^k` for signed integer `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `k < 0` and `x` is not invertible.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : 'k t * 'k elt -> 'k elt option
```

`invOpt (cl, x)` returns `SOME (x^-1)` if `x` is invertible in `cl`, else `NONE`.

### <a name="val-evenpart"></a>`evenPart`

```sml
val evenPart : 'k t * 'k elt -> 'k elt
```

`evenPart (cl, x)` projects `x` onto the even subalgebra `Cl_0(V, Q)`.

### <a name="val-oddpart"></a>`oddPart`

```sml
val oddPart : 'k t * 'k elt -> 'k elt
```

`oddPart (cl, x)` projects `x` onto the odd subspace `Cl_1(V, Q)`.

### <a name="val-iseven"></a>`isEven`

```sml
val isEven : 'k t * 'k elt -> bool
```

`isEven (cl, x)` returns `true` iff `oddPart (cl, x)` is zero.

### <a name="val-isodd"></a>`isOdd`

```sml
val isOdd : 'k t * 'k elt -> bool
```

`isOdd (cl, x)` returns `true` iff `evenPart (cl, x)` is zero.

### <a name="val-parityopt"></a>`parityOpt`

```sml
val parityOpt : 'k t * 'k elt -> parity option
```

`parityOpt (cl, x)` returns `SOME Even` or `SOME Odd` for nonzero Z/2-homogeneous `x`, else `NONE`.

### <a name="val-gradepart"></a>`gradePart`

```sml
val gradePart : 'k t * 'k elt * int -> 'k elt
```

`gradePart (cl, x, k)` returns the degree-`k` blade projection of `x` (`0 <= k <= vectorDim cl`).

**Equivalents** Magma V2.30 `HomogeneousComponent`.

### <a name="val-maininvolution"></a>`mainInvolution`

```sml
val mainInvolution : 'k t * 'k elt -> 'k elt
```

`mainInvolution (cl, x)` applies the grade automorphism `alpha(v) = -v` (`alpha(e_S) = (-1)^|S| e_S`).

**Equivalents** Magma V2.30 `MainInvolution`.

### <a name="val-reversion"></a>`reversion`

```sml
val reversion : 'k t * 'k elt -> 'k elt
```

`reversion (cl, x)` applies the main anti-involution `beta(v_1 * ... * v_k) = v_k * ... * v_1`.

**Equivalents** Magma V2.30 `MainAntiautomorphism`.

### <a name="val-cliffordconjugation"></a>`cliffordConjugation`

```sml
val cliffordConjugation : 'k t * 'k elt -> 'k elt
```

`cliffordConjugation (cl, x)` applies `bar(x) = alpha(beta(x))`.

## Even subalgebra, center, spinor norm, and representations

### <a name="val-evensubalgebra"></a>`evenSubalgebra`

```sml
val evenSubalgebra : 'k t -> {dim : int, basis : 'k elt vector, mulTables : 'k MatCtx.mat vector}
```

`evenSubalgebra cl` returns the basis and right-multiplication tables of `Cl_0(V, Q)`.

**Equivalents** Magma V2.30 `EvenSubalgebra`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evensubalgebra.dim"></a>`dim` | `int` |  |
| <a name="fld-evensubalgebra.basis"></a>`basis` | `'k elt vector` |  |
| <a name="fld-evensubalgebra.multables"></a>`mulTables` | `'k MatCtx.mat vector` |  |

### <a name="val-center"></a>`center`

```sml
val center : 'k t -> {dim : int, basis : 'k elt vector, pseudoscalarOpt : 'k elt option}
```

`center cl` returns a basis of `Z(Cl(V, Q))` and the pseudoscalar generator when central.

**Equivalents** Magma V2.30 `Centre`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-center.dim"></a>`dim` | `int` |  |
| <a name="fld-center.basis"></a>`basis` | `'k elt vector` |  |
| <a name="fld-center.pseudoscalaropt"></a>`pseudoscalarOpt` | `'k elt option` |  |

### <a name="val-isinlipschitzgroup"></a>`isInLipschitzGroup`

```sml
val isInLipschitzGroup : 'k t * 'k elt -> bool
```

`isInLipschitzGroup (cl, x)` tests whether invertible Z/2-homogeneous `x` normalizes `V` via `alpha(x) * V * x^-1 <= V`.

### <a name="val-spinornorm"></a>`spinorNorm`

```sml
val spinorNorm : 'k t * 'k elt -> 'k option
```

`spinorNorm (cl, x)` returns `SOME (x * beta(x))` as a scalar in `K` when `x` lies in the Lipschitz group, else `NONE`.

**Equivalents** Magma V2.30 `SpinorNorm`.

### <a name="val-twistedadjointaction"></a>`twistedAdjointAction`

```sml
val twistedAdjointAction : 'k t * 'k elt -> 'k MatCtx.mat option
```

`twistedAdjointAction (cl, x)` returns the orthogonal matrix on `V` induced by `v |-> alpha(x) * v * x^-1` for Lipschitz `x`, else `NONE`.

### <a name="val-regularmatrixrep"></a>`regularMatrixRep`

```sml
val regularMatrixRep : 'k t -> 'k spinor_rep
```

`regularMatrixRep cl` constructs the faithful `2^n`\-dimensional regular matrix representation of `cl`.

**Equivalents** Magma V2.30 `RepresentationMatrix`.

### <a name="val-spinorrep"></a>`spinorRep`

```sml
val spinorRep : budget -> 'k t -> 'k spinor_rep
```

`spinorRep bdg cl` constructs a compact faithful spinor matrix representation of `cl` over `field cl`.

Uses minimal left ideals (isotropic Witt blades when split) falling back to faithful matrix realization.

### <a name="val-tomultables"></a>`toMulTables`

```sml
val toMulTables : 'k t -> 'k MatCtx.mat vector
```

`toMulTables cl` returns the `2^n` right-multiplication matrices of `cl`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx cl` exposes `cl` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/clifford\_alg\_sig.sml; do not edit.</sub>
