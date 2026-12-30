# signature LIE_ALG

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **LIE_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/lie\_alg\_sig.sml](../../../../../lib/math/lie/lie_alg_sig.sml) |

## Synopsis

```sml
signature LIE_ALG
structure LieAlg :> LIE_ALG where type root_datum = RootDatum.t and type 'k gen_alg = 'k GenAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LieAlg`](../str/LieAlg.md) | Lie algebras (`H110`) over arbitrary runtime fields `'k RingCtx.field_ctx`: structure-constant, matrix, classical, Chevalley, Cartan-type modular (`W`, `S`, `H`, `K`), and degree-bounded Hall/Shirshov finitely presented Lie algebras. | [lib/math/lie/lie\_alg.sml](../../../../../lib/math/lie/lie_alg.sml) |

Lie algebras (`H110`) over arbitrary runtime fields `'k RingCtx.field_ctx`:
structure-constant, matrix, Chevalley, Cartan-type modular, and degree-bounded
finitely presented Lie algebras.

Supports exact skew-symmetric bilinear brackets, subalgebras, ideals,
quotients with [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) projections, centralizers, normalizers,
derivations, Cartan-type modular Lie algebras (`W`, `S`, `H`, `K`), and
Hall/Shirshov degree-bounded FP Lie algebras returning [`MathError.decision`](../../algebra/sig/MATH_ERROR.md#type-decision).

**Equivalents** Magma V2.30 `H110` (`Lie Algebras`), `LieAlgebra`,
`MatrixLieAlgebra`, `SimpleLieAlgebra`, `AbelianLieAlgebra`,
`WittLieAlgebra`, `SpecialLieAlgebra`, `HamiltonianLieAlgebra`,
`ContactLieAlgebra`, `FreeLieAlgebra`, `FPLieAlgebra`, [`sub`](#val-sub), [`ideal`](#val-ideal),
`quo`, `Centre`, `Centraliser`, `Normaliser`, `DerivationAlgebra`; GAP
4\.12.1 `LieAlgebra`.

## Contents

[Types](#types) &middot;
[Construction and conversions](#construction-and-conversions) &middot;
[Inspection and bracket arithmetic](#inspection-and-bracket-arithmetic) &middot;
[Subalgebras, ideals, quotients, centralizers, and derivations](#subalgebras-ideals-quotients-centralizers-and-derivations) &middot;
[Finitely presented Lie algebras (Hall/Shirshov basis)](#finitely-presented-lie-algebras-hallshirshov-basis)

## Interface

<pre>
signature LIE_ALG =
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
  type <a href="#type-root_datum">root_datum</a>
  type 'k <a href="#type-gen_alg">gen_alg</a>
  datatype <a href="#type-cartan_type_kind">cartan_type_kind</a> =
      <a href="#con-wittw">WittW</a>
    | <a href="#con-specials">SpecialS</a>
    | <a href="#con-hamiltonianh">HamiltonianH</a>
    | <a href="#con-contactk">ContactK</a>
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a> = 'k vector
  type 'k <a href="#type-subalg_result">subalg_result</a> = {
    <a href="#fld-subalg_result.subalg">subalg</a> : 'k t,
    <a href="#fld-subalg_result.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-subalg_result.inclusion">inclusion</a> : ('k elt, 'k elt) MathMap.hom
  }
  type 'k <a href="#type-ideal">ideal</a>
  type 'k <a href="#type-quotient_result">quotient_result</a> = {
    <a href="#fld-quotient_result.quot">quot</a> : 'k t,
    <a href="#fld-quotient_result.projection">projection</a> : ('k elt, 'k elt) MathMap.hom,
    <a href="#fld-quotient_result.lift">lift</a> : 'k elt -&gt; 'k elt
  }
  datatype <a href="#type-hall_tree">hall_tree</a> =
      <a href="#con-gen">Gen</a> of int
    | <a href="#con-bracket">Bracket</a> of hall_tree * hall_tree
  type 'k <a href="#type-fp_lie_elt">fp_lie_elt</a> = ('k * hall_tree) list
  type 'k <a href="#type-fp_lie">fp_lie</a>
  type 'k <a href="#type-fp_truncation">fp_truncation</a> = {
    <a href="#fld-fp_truncation.maxdegree">maxDegree</a> : int,
    <a href="#fld-fp_truncation.basis">basis</a> : hall_tree vector,
    <a href="#fld-fp_truncation.gradeddims">gradedDims</a> : int vector,
    <a href="#fld-fp_truncation.liealgopt">lieAlgOpt</a> : 'k t option
  }
  val <a href="#val-fromstructureconstants">fromStructureConstants</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k t
  val <a href="#val-frombasisbracket">fromBasisBracket</a> : budget -&gt; 'k RingCtx.field_ctx * int * (int * int -&gt; 'k vector) -&gt; 'k t
  val <a href="#val-frommatrixgenerators">fromMatrixGenerators</a> : budget -&gt; 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k t
  val <a href="#val-gl">gl</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-sl">sl</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-so">so</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-sp">sp</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-abelian">abelian</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-heisenberg">heisenberg</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-chevalley">chevalley</a> : budget -&gt; 'k RingCtx.field_ctx * root_datum -&gt; 'k t
  val <a href="#val-simplebyname">simpleByName</a> : budget -&gt; 'k RingCtx.field_ctx * string -&gt; 'k t
  val <a href="#val-cartantypemodular">cartanTypeModular</a> : budget -&gt; 'k RingCtx.field_ctx * cartan_type_kind * int vector -&gt; 'k t
  val <a href="#val-directsum">directSum</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-fromgenalgopt">fromGenAlgOpt</a> : 'k gen_alg -&gt; 'k t option
  val <a href="#val-togenalg">toGenAlg</a> : 'k t -&gt; 'k gen_alg
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-basis">basis</a> : 'k t -&gt; 'k elt vector
  val <a href="#val-structureconstants">structureConstants</a> : 'k t -&gt; 'k vector vector vector
  val <a href="#val-rootdatumopt">rootDatumOpt</a> : 'k t -&gt; root_datum option
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-equal">equal</a> : 'k t * 'k elt * 'k elt -&gt; bool
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-bracket">bracket</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-adjointmatrix">adjointMatrix</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat
  val <a href="#val-tostring">toString</a> : 'k t * 'k elt -&gt; string
  val <a href="#val-algebractx">algebraCtx</a> : 'k t -&gt; ('k, 'k elt) RingCtx.algebra_ctx
  val <a href="#val-subalgebra">subalgebra</a> : budget -&gt; 'k t * 'k elt list -&gt; 'k subalg_result
  val <a href="#val-ideal">ideal</a> : budget -&gt; 'k t * 'k elt list -&gt; 'k ideal
  val <a href="#val-idealdim">idealDim</a> : 'k ideal -&gt; int
  val <a href="#val-idealbasis">idealBasis</a> : 'k ideal -&gt; 'k MatCtx.mat
  val <a href="#val-idealspace">idealSpace</a> : 'k ideal -&gt; 'k VecSpace.t
  val <a href="#val-idealmember">idealMember</a> : 'k ideal * 'k elt -&gt; bool
  val <a href="#val-idealsum">idealSum</a> : 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-idealmeet">idealMeet</a> : 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-idealbracket">idealBracket</a> : budget -&gt; 'k ideal * 'k ideal -&gt; 'k ideal
  val <a href="#val-quotient">quotient</a> : 'k t * 'k ideal -&gt; 'k quotient_result
  val <a href="#val-center">center</a> : 'k t -&gt; 'k ideal
  val <a href="#val-centralizer">centralizer</a> : 'k t * 'k VecSpace.t -&gt; 'k subalg_result
  val <a href="#val-normalizer">normalizer</a> : 'k t * 'k VecSpace.t -&gt; 'k subalg_result
  val <a href="#val-derivations">derivations</a> : 'k t -&gt; 'k MatCtx.mat list
  val <a href="#val-freelie">freeLie</a> : 'k RingCtx.field_ctx * string vector -&gt; 'k fp_lie
  val <a href="#val-fplie">fpLie</a> : 'k RingCtx.field_ctx * string vector * 'k fp_lie_elt list -&gt; 'k fp_lie
  val <a href="#val-hallbasis">hallBasis</a> : budget -&gt; int * int -&gt; hall_tree list
  val <a href="#val-fptruncate">fpTruncate</a> : budget -&gt; 'k fp_lie * int -&gt; ('k fp_truncation, 'k fp_truncation) MathError.decision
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

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-gen_alg"></a>`gen_alg`

```sml
type 'k gen_alg
```

General algebra handle ([`GEN_ALG.t`](../../ncalg/sig/GEN_ALG.md#type-t), refined via `where type`).

### <a name="type-cartan_type_kind"></a>`cartan_type_kind`

```sml
datatype cartan_type_kind =
    WittW
  | SpecialS
  | HamiltonianH
  | ContactK
```

Family tag for Cartan-type modular Lie algebras in prime characteristic `p > 0`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wittw"></a>`WittW` |  | Witt / generalized Jacobson-Witt algebra `W(m; n)`. |
| <a name="con-specials"></a>`SpecialS` |  | Special divergence-zero algebra `S(m; n)`. |
| <a name="con-hamiltonianh"></a>`HamiltonianH` |  | Hamiltonian algebra `H(2r; n)`. |
| <a name="con-contactk"></a>`ContactK` |  | Contact algebra `K(2r + 1; n)`. |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Finite-dimensional Lie algebra over `'k RingCtx.field_ctx`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Lie algebra element represented as a coordinate row vector in the basis of [`t`](#type-t).

### <a name="type-subalg_result"></a>`subalg_result`

```sml
type 'k subalg_result = {
  subalg : 'k t,
  basis : 'k MatCtx.mat,
  inclusion : ('k elt, 'k elt) MathMap.hom
}
```

Subalgebra result carrying canonical basis matrix and inclusion homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subalg_result.subalg"></a>`subalg` | `'k t` |  |
| <a name="fld-subalg_result.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-subalg_result.inclusion"></a>`inclusion` | `('k elt, 'k elt) MathMap.hom` |  |

### <a name="type-ideal"></a>`ideal`

```sml
type 'k ideal
```

Two-sided Lie ideal represented by its canonical RREF row basis.

### <a name="type-quotient_result"></a>`quotient_result`

```sml
type 'k quotient_result = {
  quot : 'k t,
  projection : ('k elt, 'k elt) MathMap.hom,
  lift : 'k elt -> 'k elt
}
```

Quotient Lie algebra `L / I` with projection homomorphism and linear section.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient_result.quot"></a>`quot` | `'k t` |  |
| <a name="fld-quotient_result.projection"></a>`projection` | `('k elt, 'k elt) MathMap.hom` |  |
| <a name="fld-quotient_result.lift"></a>`lift` | `'k elt -> 'k elt` |  |

### <a name="type-hall_tree"></a>`hall_tree`

```sml
datatype hall_tree =
    Gen of int
  | Bracket of hall_tree * hall_tree
```

Lyndon/Hall bracket tree over 0-based generator indices for free and FP Lie algebras.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gen"></a>`Gen` | `int` | Degree-1 generator `x_i` (`i >= 0`). |
| <a name="con-bracket"></a>`Bracket` | `hall_tree * hall_tree` | Hall bracket `[left, right]` with `left < right`. |

### <a name="type-fp_lie_elt"></a>`fp_lie_elt`

```sml
type 'k fp_lie_elt = ('k * hall_tree) list
```

Sparse linear combination of Hall/Shirshov basis elements in a free Lie algebra.

### <a name="type-fp_lie"></a>`fp_lie`

```sml
type 'k fp_lie
```

Finitely presented Lie algebra `<x_0, ..., x_{m-1} | R>` over `'k RingCtx.field_ctx`.

### <a name="type-fp_truncation"></a>`fp_truncation`

```sml
type 'k fp_truncation = {
  maxDegree : int,
  basis : hall_tree vector,
  gradedDims : int vector,
  lieAlgOpt : 'k t option
}
```

Degree-bounded Hall/Shirshov quotient summary for a finitely presented Lie algebra.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fp_truncation.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-fp_truncation.basis"></a>`basis` | `hall_tree vector` |  |
| <a name="fld-fp_truncation.gradeddims"></a>`gradedDims` | `int vector` |  |
| <a name="fld-fp_truncation.liealgopt"></a>`lieAlgOpt` | `'k t option` |  |

## Construction and conversions

### <a name="val-fromstructureconstants"></a>`fromStructureConstants`

```sml
val fromStructureConstants : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t
```

`fromStructureConstants bdg (ctx, table)` validates skew-symmetry and Jacobi identity and builds a Lie algebra.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on invalid or non-Lie tables.

**Equivalents** Magma V2.30 `LieAlgebra`.

### <a name="val-frombasisbracket"></a>`fromBasisBracket`

```sml
val fromBasisBracket : budget -> 'k RingCtx.field_ctx * int * (int * int -> 'k vector) -> 'k t
```

`fromBasisBracket bdg (ctx, dim, bracketFn)` builds a `dim`\-dimensional Lie algebra from basis brackets `[e_i, e_j]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-frommatrixgenerators"></a>`fromMatrixGenerators`

```sml
val fromMatrixGenerators : budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k t
```

`fromMatrixGenerators bdg (ctx, deg, mats)` builds the Lie subalgebra of `gl_deg(K)` generated by `mats` under `[A, B] = AB - BA`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 `MatrixLieAlgebra`.

### <a name="val-gl"></a>`gl`

```sml
val gl : budget -> 'k RingCtx.field_ctx * int -> 'k t
```

`gl bdg (ctx, n)` builds the general linear Lie algebra `gl_n(K)` of dimension `n^2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-sl"></a>`sl`

```sml
val sl : budget -> 'k RingCtx.field_ctx * int -> 'k t
```

`sl bdg (ctx, n)` builds the special linear Lie algebra `sl_n(K)` of dimension `n^2 - 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-so"></a>`so`

```sml
val so : budget -> 'k RingCtx.field_ctx * int -> 'k t
```

`so bdg (ctx, n)` builds the orthogonal Lie algebra `so_n(K)` of dimension `n*(n-1)/2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-sp"></a>`sp`

```sml
val sp : budget -> 'k RingCtx.field_ctx * int -> 'k t
```

`sp bdg (ctx, twoN)` builds the symplectic Lie algebra `sp_{2n}(K)` of dimension `n*(2n+1)` for even `twoN = 2n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `twoN` is odd or non-positive.

### <a name="val-abelian"></a>`abelian`

```sml
val abelian : 'k RingCtx.field_ctx * int -> 'k t
```

`abelian (ctx, d)` constructs the `d`\-dimensional abelian Lie algebra with zero bracket.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d < 0`.

**Equivalents** Magma V2.30 `AbelianLieAlgebra`.

### <a name="val-heisenberg"></a>`heisenberg`

```sml
val heisenberg : 'k RingCtx.field_ctx * int -> 'k t
```

`heisenberg (ctx, n)` constructs the `(2n + 1)`\-dimensional Heisenberg Lie algebra (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-chevalley"></a>`chevalley`

```sml
val chevalley : budget -> 'k RingCtx.field_ctx * root_datum -> 'k t
```

`chevalley bdg (ctx, rd)` builds the split Chevalley simple/reductive Lie algebra of root datum `rd` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `LieAlgebra(R, K)`.

### <a name="val-simplebyname"></a>`simpleByName`

```sml
val simpleByName : budget -> 'k RingCtx.field_ctx * string -> 'k t
```

`simpleByName bdg (ctx, name)` builds the split Chevalley Lie algebra for Cartan name `name` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `SimpleLieAlgebra`.

### <a name="val-cartantypemodular"></a>`cartanTypeModular`

```sml
val cartanTypeModular : budget -> 'k RingCtx.field_ctx * cartan_type_kind * int vector -> 'k t
```

`cartanTypeModular bdg (ctx, kind, heights)` builds modular Cartan-type Lie algebra `W/S/H/K(m; heights)` in prime char `p > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` if `char(ctx) = 0` or parameters are invalid.

**Equivalents** Magma V2.30 `WittLieAlgebra`, `SpecialLieAlgebra`, `HamiltonianLieAlgebra`, `ContactLieAlgebra`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'k t * 'k t -> 'k t
```

`directSum (l1, l2)` forms the direct sum Lie algebra `l1 (+) l2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

### <a name="val-fromgenalgopt"></a>`fromGenAlgOpt`

```sml
val fromGenAlgOpt : 'k gen_alg -> 'k t option
```

`fromGenAlgOpt alg` views general algebra `alg` as a Lie algebra if it satisfies skew-symmetry and Jacobi, else `NONE`.

### <a name="val-togenalg"></a>`toGenAlg`

```sml
val toGenAlg : 'k t -> 'k gen_alg
```

`toGenAlg l` views Lie algebra `l` as a general algebra [`GEN_ALG.t`](../../ncalg/sig/GEN_ALG.md#type-t).

## Inspection and bracket arithmetic

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field l` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `l`.

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim l` returns the vector-space dimension of `l`.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'k t -> 'k elt vector
```

`basis l` returns the standard basis vectors `[e_0, ..., e_{d-1}]` of `l`.

### <a name="val-structureconstants"></a>`structureConstants`

```sml
val structureConstants : 'k t -> 'k vector vector vector
```

`structureConstants l` returns the 3D bracket table `table` with `table[i][j] = [e_i, e_j]`.

### <a name="val-rootdatumopt"></a>`rootDatumOpt`

```sml
val rootDatumOpt : 'k t -> root_datum option
```

`rootDatumOpt l` returns `SOME rd` if `l` was constructed from root datum `rd`, else `NONE`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero l` returns the zero element of `l`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'k t * 'k elt * 'k elt -> bool
```

`equal (l, x, y)` tests element equality in `l`.

### <a name="val-add"></a>`add`

```sml
val add : 'k t * 'k elt * 'k elt -> 'k elt
```

`add (l, x, y)` computes `x + y`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k t * 'k elt * 'k elt -> 'k elt
```

`sub (l, x, y)` computes `x - y`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k t * 'k elt -> 'k elt
```

`neg (l, x)` computes `-x`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k t * 'k * 'k elt -> 'k elt
```

`scale (l, c, x)` computes `c * x`.

### <a name="val-bracket"></a>`bracket`

```sml
val bracket : 'k t * 'k elt * 'k elt -> 'k elt
```

`bracket (l, x, y)` computes the Lie bracket `[x, y]`.

### <a name="val-adjointmatrix"></a>`adjointMatrix`

```sml
val adjointMatrix : 'k t * 'k elt -> 'k MatCtx.mat
```

`adjointMatrix (l, x)` returns the right-action adjoint matrix `ad_x` with row `i` equal to `[e_i, x]` (`v * ad_x = [v, x]`).

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'k t * 'k elt -> string
```

`toString (l, x)` formats `x` in readable ASCII basis notation.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
```

`algebraCtx l` exposes `l` as a first-class non-associative [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

## Subalgebras, ideals, quotients, centralizers, and derivations

### <a name="val-subalgebra"></a>`subalgebra`

```sml
val subalgebra : budget -> 'k t * 'k elt list -> 'k subalg_result
```

`subalgebra bdg (l, gens)` builds the smallest Lie subalgebra of `l` containing `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator has wrong length.

**Equivalents** Magma V2.30 [`sub`](#val-sub).

### <a name="val-ideal"></a>`ideal`

```sml
val ideal : budget -> 'k t * 'k elt list -> 'k ideal
```

`ideal bdg (l, gens)` constructs the Lie ideal of `l` generated by `gens`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if any generator has wrong length.

**Equivalents** Magma V2.30 [`ideal`](#val-ideal).

### <a name="val-idealdim"></a>`idealDim`

```sml
val idealDim : 'k ideal -> int
```

`idealDim id` returns the vector-space dimension of ideal `id`.

### <a name="val-idealbasis"></a>`idealBasis`

```sml
val idealBasis : 'k ideal -> 'k MatCtx.mat
```

`idealBasis id` returns the canonical RREF basis matrix of `id`.

### <a name="val-idealspace"></a>`idealSpace`

```sml
val idealSpace : 'k ideal -> 'k VecSpace.t
```

`idealSpace id` exposes `id` as a [`VecSpace.t`](../../linalg/sig/VEC_SPACE.md#type-t).

### <a name="val-idealmember"></a>`idealMember`

```sml
val idealMember : 'k ideal * 'k elt -> bool
```

`idealMember (id, x)` tests whether `x` belongs to `id`.

### <a name="val-idealsum"></a>`idealSum`

```sml
val idealSum : 'k ideal * 'k ideal -> 'k ideal
```

`idealSum (i1, i2)` computes the ideal sum `i1 + i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different Lie algebras.

### <a name="val-idealmeet"></a>`idealMeet`

```sml
val idealMeet : 'k ideal * 'k ideal -> 'k ideal
```

`idealMeet (i1, i2)` computes the ideal intersection `i1 cap i2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different Lie algebras.

### <a name="val-idealbracket"></a>`idealBracket`

```sml
val idealBracket : budget -> 'k ideal * 'k ideal -> 'k ideal
```

`idealBracket bdg (i1, i2)` computes the commutator ideal `[i1, i2]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if ideals belong to different Lie algebras.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'k t * 'k ideal -> 'k quotient_result
```

`quotient (l, id)` constructs the quotient Lie algebra `l / id` with projection and lift.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `id` is not an ideal of `l`.

**Equivalents** Magma V2.30 `quo`.

### <a name="val-center"></a>`center`

```sml
val center : 'k t -> 'k ideal
```

`center l` computes the center `Z(l) = {x in l : [x, l] = 0}` as an ideal.

**Equivalents** Magma V2.30 `Centre`.

### <a name="val-centralizer"></a>`centralizer`

```sml
val centralizer : 'k t * 'k VecSpace.t -> 'k subalg_result
```

`centralizer (l, sub)` computes the centralizer `{x in l : [x, sub] = 0}` as a subalgebra.

**Equivalents** Magma V2.30 `Centraliser`.

### <a name="val-normalizer"></a>`normalizer`

```sml
val normalizer : 'k t * 'k VecSpace.t -> 'k subalg_result
```

`normalizer (l, sub)` computes the normalizer `{x in l : [x, sub] <= sub}` as a subalgebra.

**Equivalents** Magma V2.30 `Normaliser`.

### <a name="val-derivations"></a>`derivations`

```sml
val derivations : 'k t -> 'k MatCtx.mat list
```

`derivations l` computes a matrix basis of the derivation Lie algebra `Der(l)`.

**Equivalents** Magma V2.30 `DerivationAlgebra`.

## Finitely presented Lie algebras (Hall/Shirshov basis)

### <a name="val-freelie"></a>`freeLie`

```sml
val freeLie : 'k RingCtx.field_ctx * string vector -> 'k fp_lie
```

`freeLie (ctx, vars)` constructs the free Lie algebra on generator names `vars` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` is empty.

**Equivalents** Magma V2.30 `FreeLieAlgebra`.

### <a name="val-fplie"></a>`fpLie`

```sml
val fpLie : 'k RingCtx.field_ctx * string vector * 'k fp_lie_elt list -> 'k fp_lie
```

`fpLie (ctx, vars, rels)` constructs the finitely presented Lie algebra `<vars | rels>` over `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vars` is empty or any relation references an invalid generator.

**Equivalents** Magma V2.30 `FPLieAlgebra`.

### <a name="val-hallbasis"></a>`hallBasis`

```sml
val hallBasis : budget -> int * int -> hall_tree list
```

`hallBasis bdg (numGens, maxDeg)` enumerates the Hall/Shirshov basis trees on `numGens` generators up to degree `maxDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if parameters are invalid or exceed `#maxPbwDegree bdg`.

### <a name="val-fptruncate"></a>`fpTruncate`

```sml
val fpTruncate : budget -> 'k fp_lie * int -> ('k fp_truncation, 'k fp_truncation) MathError.decision
```

`fpTruncate bdg (fp, maxDeg)` computes the Hall/Shirshov quotient of `fp` up to degree `maxDeg` under budget `bdg`.

Returns [`MathError.Decided`](../../algebra/sig/MATH_ERROR.md#con-decided) when complete up to `maxDeg` (including `lieAlgOpt = SOME L` if finite-dimensional), or [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial basis.

---

<sub>Generated by runedoc from lib/math/lie/lie\_alg\_sig.sml; do not edit.</sub>
