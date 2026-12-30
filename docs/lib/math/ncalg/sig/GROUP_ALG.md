# signature GROUP_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 47 of 47 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/group\_alg\_sig.sml](../../../../../lib/math/ncalg/group_alg_sig.sml) |

## Synopsis

```sml
signature GROUP_ALG
structure GroupAlg :> GROUP_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupAlg`](../str/GroupAlg.md) |  | [lib/math/ncalg/group\_alg.sml](../../../../../lib/math/ncalg/group_alg.sml) |

Group algebras `R[G]` (`H93`) over arbitrary rings `'r RingCtx.ring_ctx` and
generic groups `'g RingCtx.group_ctx` in dense vector or sparse term form.

Supports finite dense vector representations and sparse infinite/large group
representations, augmentation maps and ideals, conjugacy class sums spanning
the center `Z(R[G])`, class multiplication matrices, involution, and central
primitive character idempotents.

**Equivalents** Magma V2.30 `H93` (`Group Algebras`), `GroupAlgebra`,
`Augmentation`, `AugmentationIdeal`, `CentralIdempotents`, `Centre`,
`ClassSum`, `Support`, `Trace`, `Involution`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element construction and arithmetic](#element-construction-and-arithmetic) &middot;
[Augmentation ideal, class sums, center, and character idempotents](#augmentation-ideal-class-sums-center-and-character-idempotents)

## Interface

<pre>
signature GROUP_ALG =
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
  datatype <a href="#type-rep_mode">rep_mode</a> =
      <a href="#con-vectorrep">VectorRep</a>
    | <a href="#con-sparserep">SparseRep</a>
  type ('r, 'g) <a href="#type-t">t</a>
  type ('r, 'g) <a href="#type-elt">elt</a>
  type 'g <a href="#type-conj_class">conj_class</a> = {
    <a href="#fld-conj_class.rep">rep</a> : 'g,
    <a href="#fld-conj_class.elements">elements</a> : 'g vector,
    <a href="#fld-conj_class.size">size</a> : int
  }
  type ('k, 'g) <a href="#type-central_idempotent">central_idempotent</a> = {
    <a href="#fld-central_idempotent.idempotent">idempotent</a> : ('k, 'g) elt,
    <a href="#fld-central_idempotent.degree">degree</a> : int,
    <a href="#fld-central_idempotent.classcoeffs">classCoeffs</a> : 'k vector
  }
  val <a href="#val-vectorgroupalgebra">vectorGroupAlgebra</a> : budget -&gt; 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -&gt; ('r, 'g) t
  val <a href="#val-fromgroupgenerators">fromGroupGenerators</a> :
      budget -&gt; 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g list -&gt; (('r, 'g) t, 'g list) MathError.decision
  val <a href="#val-sparsegroupalgebra">sparseGroupAlgebra</a> : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -&gt; ('r, 'g) t
  val <a href="#val-permgroupalgebra">permGroupAlgebra</a> : budget -&gt; 'r RingCtx.ring_ctx * Perm.t list -&gt; ('r, Perm.t) t
  val <a href="#val-ringctx">ringCtx</a> : ('r, 'g) t -&gt; 'r RingCtx.ring_ctx
  val <a href="#val-groupctx">groupCtx</a> : ('r, 'g) t -&gt; 'g RingCtx.group_ctx
  val <a href="#val-repmode">repMode</a> : ('r, 'g) t -&gt; rep_mode
  val <a href="#val-grouporderopt">groupOrderOpt</a> : ('r, 'g) t -&gt; IntInf.int option
  val <a href="#val-groupelementsopt">groupElementsOpt</a> : ('r, 'g) t -&gt; 'g vector option
  val <a href="#val-zero">zero</a> : ('r, 'g) t -&gt; ('r, 'g) elt
  val <a href="#val-one">one</a> : ('r, 'g) t -&gt; ('r, 'g) elt
  val <a href="#val-fromgroupelt">fromGroupElt</a> : ('r, 'g) t * 'g -&gt; ('r, 'g) elt
  val <a href="#val-fromscalar">fromScalar</a> : ('r, 'g) t * 'r -&gt; ('r, 'g) elt
  val <a href="#val-fromterms">fromTerms</a> : ('r, 'g) t * ('g * 'r) list -&gt; ('r, 'g) elt
  val <a href="#val-toterms">toTerms</a> : ('r, 'g) t * ('r, 'g) elt -&gt; ('g * 'r) list
  val <a href="#val-fromvector">fromVector</a> : ('r, 'g) t * 'r vector -&gt; ('r, 'g) elt
  val <a href="#val-tovectoropt">toVectorOpt</a> : ('r, 'g) t * ('r, 'g) elt -&gt; 'r vector option
  val <a href="#val-coeff">coeff</a> : ('r, 'g) t * ('r, 'g) elt * 'g -&gt; 'r
  val <a href="#val-support">support</a> : ('r, 'g) t * ('r, 'g) elt -&gt; 'g list
  val <a href="#val-iszero">isZero</a> : ('r, 'g) t * ('r, 'g) elt -&gt; bool
  val <a href="#val-equal">equal</a> : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -&gt; bool
  val <a href="#val-add">add</a> : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-sub">sub</a> : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-neg">neg</a> : ('r, 'g) t * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-scale">scale</a> : ('r, 'g) t * 'r * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-mul">mul</a> : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-pow">pow</a> : ('r, 'g) t * ('r, 'g) elt * IntInf.int -&gt; ('r, 'g) elt
  val <a href="#val-involution">involution</a> : ('r, 'g) t * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-augmentation">augmentation</a> : ('r, 'g) t * ('r, 'g) elt -&gt; 'r
  val <a href="#val-trace">trace</a> : ('r, 'g) t * ('r, 'g) elt -&gt; 'r
  val <a href="#val-tostring">toString</a> : ('r, 'g) t * ('r, 'g) elt -&gt; string
  val <a href="#val-augmentationidealbasis">augmentationIdealBasis</a> : ('r, 'g) t -&gt; ('r, 'g) elt list
  val <a href="#val-rightmulmatrix">rightMulMatrix</a> : ('r, 'g) t * ('r, 'g) elt -&gt; 'r MatCtx.mat
  val <a href="#val-tomultables">toMulTables</a> : ('r, 'g) t -&gt; 'r MatCtx.mat vector
  val <a href="#val-conjugacyclasses">conjugacyClasses</a> : ('r, 'g) t -&gt; 'g conj_class vector
  val <a href="#val-classsums">classSums</a> : ('r, 'g) t -&gt; ('r, 'g) elt vector
  val <a href="#val-classmultiplicationmatrix">classMultiplicationMatrix</a> : ('r, 'g) t * int -&gt; IntInf.int MatCtx.mat
  val <a href="#val-issemisimple">isSemisimple</a> : 'k RingCtx.field_ctx -&gt; ('k, 'g) t -&gt; bool
  val <a href="#val-centralprimitiveidempotents">centralPrimitiveIdempotents</a> :
      budget -&gt; 'k RingCtx.field_ctx -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list)
      -&gt; ('k, 'g) t -&gt; ('k, 'g) central_idempotent list
  val <a href="#val-centralidempotentfromchar">centralIdempotentFromChar</a> : 'k RingCtx.field_ctx -&gt; ('k, 'g) t * int * ('g -&gt; 'k) -&gt; ('k, 'g) elt
  val <a href="#val-algebractx">algebraCtx</a> : ('r, 'g) t -&gt; ('r, ('r, 'g) elt) RingCtx.algebra_ctx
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

### <a name="type-rep_mode"></a>`rep_mode`

```sml
datatype rep_mode =
    VectorRep
  | SparseRep
```

Internal element storage representation for `R[G]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vectorrep"></a>`VectorRep` |  | Dense coefficient vector indexed by enumerated finite group elements. |
| <a name="con-sparserep"></a>`SparseRep` |  | Canonical sorted sparse `(groupElt, coeff)` term list supporting arbitrary groups. |

### <a name="type-t"></a>`t`

```sml
type ('r, 'g) t
```

Group algebra `R[G]` over base ring `'r` and group `'g`.

### <a name="type-elt"></a>`elt`

```sml
type ('r, 'g) elt
```

Element `sum c_g * g` of group algebra `('r, 'g) t`.

### <a name="type-conj_class"></a>`conj_class`

```sml
type 'g conj_class = {
  rep : 'g,
  elements : 'g vector,
  size : int
}
```

Conjugacy class of a finite group inside `R[G]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conj_class.rep"></a>`rep` | `'g` |  |
| <a name="fld-conj_class.elements"></a>`elements` | `'g vector` |  |
| <a name="fld-conj_class.size"></a>`size` | `int` |  |

### <a name="type-central_idempotent"></a>`central_idempotent`

```sml
type ('k, 'g) central_idempotent = {
  idempotent : ('k, 'g) elt,
  degree : int,
  classCoeffs : 'k vector
}
```

Central primitive idempotent of semisimple `K[G]` with character degree and class-sum coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-central_idempotent.idempotent"></a>`idempotent` | `('k, 'g) elt` |  |
| <a name="fld-central_idempotent.degree"></a>`degree` | `int` |  |
| <a name="fld-central_idempotent.classcoeffs"></a>`classCoeffs` | `'k vector` |  |

## Construction and inspection

### <a name="val-vectorgroupalgebra"></a>`vectorGroupAlgebra`

```sml
val vectorGroupAlgebra : budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -> ('r, 'g) t
```

`vectorGroupAlgebra bdg (rCtx, gCtx, elements)` constructs dense `R[G]` from finite group element list `elements`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `elements` is empty, missing identity, or exceeds `#maxGroupOrder bdg`.

**Equivalents** Magma V2.30 `GroupAlgebra` ([`Vector`](../../../basis/str/Vector.md) representation).

### <a name="val-fromgroupgenerators"></a>`fromGroupGenerators`

```sml
val fromGroupGenerators :
    budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g list -> (('r, 'g) t, 'g list) MathError.decision
```

`fromGroupGenerators bdg (rCtx, gCtx, gens)` closes finite `<gens>` within `#maxGroupOrder bdg` to build dense `R[G]`.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial element list if group closure exceeds `#maxGroupOrder bdg`.

**Equivalents** Magma V2.30 `GroupAlgebra`.

### <a name="val-sparsegroupalgebra"></a>`sparseGroupAlgebra`

```sml
val sparseGroupAlgebra : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -> ('r, 'g) t
```

`sparseGroupAlgebra (rCtx, gCtx)` constructs sparse `R[G]` for arbitrary (possibly large or infinite) groups.

**Equivalents** Magma V2.30 `GroupAlgebra` (`Terms` representation).

### <a name="val-permgroupalgebra"></a>`permGroupAlgebra`

```sml
val permGroupAlgebra : budget -> 'r RingCtx.ring_ctx * Perm.t list -> ('r, Perm.t) t
```

`permGroupAlgebra bdg (rCtx, gens)` builds dense `R[G]` for finite permutation group `<gens>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

### <a name="val-ringctx"></a>`ringCtx`

```sml
val ringCtx : ('r, 'g) t -> 'r RingCtx.ring_ctx
```

`ringCtx ga` returns the coefficient [`RingCtx.ring_ctx`](../../algebra/sig/RING_CTX.md#type-ring_ctx).

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : ('r, 'g) t -> 'g RingCtx.group_ctx
```

`groupCtx ga` returns the underlying [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

### <a name="val-repmode"></a>`repMode`

```sml
val repMode : ('r, 'g) t -> rep_mode
```

`repMode ga` returns [`VectorRep`](#con-vectorrep) or [`SparseRep`](#con-sparserep).

### <a name="val-grouporderopt"></a>`groupOrderOpt`

```sml
val groupOrderOpt : ('r, 'g) t -> IntInf.int option
```

`groupOrderOpt ga` returns `SOME |G|` when `ga` carries a finite group order, else `NONE`.

### <a name="val-groupelementsopt"></a>`groupElementsOpt`

```sml
val groupElementsOpt : ('r, 'g) t -> 'g vector option
```

`groupElementsOpt ga` returns `SOME elems` for finite [`VectorRep`](#con-vectorrep) algebras, else `NONE`.

## Element construction and arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : ('r, 'g) t -> ('r, 'g) elt
```

`zero ga` returns `0` in `ga`.

### <a name="val-one"></a>`one`

```sml
val one : ('r, 'g) t -> ('r, 'g) elt
```

`one ga` returns `1 * id_G` in `ga`.

### <a name="val-fromgroupelt"></a>`fromGroupElt`

```sml
val fromGroupElt : ('r, 'g) t * 'g -> ('r, 'g) elt
```

`fromGroupElt (ga, g)` embeds `g in G` as `1 * g` in `ga`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is [`VectorRep`](#con-vectorrep) and `g` is not among its elements.

### <a name="val-fromscalar"></a>`fromScalar`

```sml
val fromScalar : ('r, 'g) t * 'r -> ('r, 'g) elt
```

`fromScalar (ga, c)` embeds scalar `c * id_G` into `ga`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : ('r, 'g) t * ('g * 'r) list -> ('r, 'g) elt
```

`fromTerms (ga, terms)` constructs `sum c_i * g_i`, combining duplicate group elements and dropping zeros.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : ('r, 'g) t * ('r, 'g) elt -> ('g * 'r) list
```

`toTerms (ga, x)` returns all nonzero `(g, c_g)` pairs in canonical order.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : ('r, 'g) t * 'r vector -> ('r, 'g) elt
```

`fromVector (ga, coords)` builds an element of [`VectorRep`](#con-vectorrep) `ga` from its coordinate vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `ga` is sparse or length mismatches.

### <a name="val-tovectoropt"></a>`toVectorOpt`

```sml
val toVectorOpt : ('r, 'g) t * ('r, 'g) elt -> 'r vector option
```

`toVectorOpt (ga, x)` returns `SOME coords` for [`VectorRep`](#con-vectorrep) `ga`, or `NONE` for [`SparseRep`](#con-sparserep).

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : ('r, 'g) t * ('r, 'g) elt * 'g -> 'r
```

`coeff (ga, x, g)` returns the coefficient of `g` in `x`.

### <a name="val-support"></a>`support`

```sml
val support : ('r, 'g) t * ('r, 'g) elt -> 'g list
```

`support (ga, x)` returns the list of group elements having nonzero coefficient in `x`.

**Equivalents** Magma V2.30 `Support`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : ('r, 'g) t * ('r, 'g) elt -> bool
```

`isZero (ga, x)` returns `true` iff `x = 0`.

### <a name="val-equal"></a>`equal`

```sml
val equal : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> bool
```

`equal (ga, x, y)` tests element equality `x = y`.

### <a name="val-add"></a>`add`

```sml
val add : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt
```

`add (ga, x, y)` computes `x + y`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt
```

`sub (ga, x, y)` computes `x - y`.

### <a name="val-neg"></a>`neg`

```sml
val neg : ('r, 'g) t * ('r, 'g) elt -> ('r, 'g) elt
```

`neg (ga, x)` computes `-x`.

### <a name="val-scale"></a>`scale`

```sml
val scale : ('r, 'g) t * 'r * ('r, 'g) elt -> ('r, 'g) elt
```

`scale (ga, c, x)` computes `c * x`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt
```

`mul (ga, x, y)` computes convolution product `x * y` in `R[G]`.

### <a name="val-pow"></a>`pow`

```sml
val pow : ('r, 'g) t * ('r, 'g) elt * IntInf.int -> ('r, 'g) elt
```

`pow (ga, x, n)` computes `x^n` for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-involution"></a>`involution`

```sml
val involution : ('r, 'g) t * ('r, 'g) elt -> ('r, 'g) elt
```

`involution (ga, x)` applies the canonical anti-involution `sum c_g * g |-> sum c_g * g^-1`.

**Equivalents** Magma V2.30 `Involution`.

### <a name="val-augmentation"></a>`augmentation`

```sml
val augmentation : ('r, 'g) t * ('r, 'g) elt -> 'r
```

`augmentation (ga, x)` computes `eps(sum c_g * g) = sum c_g`.

**Equivalents** Magma V2.30 `Augmentation`.

### <a name="val-trace"></a>`trace`

```sml
val trace : ('r, 'g) t * ('r, 'g) elt -> 'r
```

`trace (ga, x)` returns the coefficient `c_{id}` of the group identity in `x`.

**Equivalents** Magma V2.30 `Trace` on `AlgGrp`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : ('r, 'g) t * ('r, 'g) elt -> string
```

`toString (ga, x)` formats `x` as a readable sum of group terms.

## Augmentation ideal, class sums, center, and character idempotents

### <a name="val-augmentationidealbasis"></a>`augmentationIdealBasis`

```sml
val augmentationIdealBasis : ('r, 'g) t -> ('r, 'g) elt list
```

`augmentationIdealBasis ga` returns `{g - 1 : g in G \ {1}}` for finite [`VectorRep`](#con-vectorrep) `ga`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not a finite [`VectorRep`](#con-vectorrep) algebra.

**Equivalents** Magma V2.30 `AugmentationIdeal`.

### <a name="val-rightmulmatrix"></a>`rightMulMatrix`

```sml
val rightMulMatrix : ('r, 'g) t * ('r, 'g) elt -> 'r MatCtx.mat
```

`rightMulMatrix (ga, x)` returns the `|G| x |G|` matrix of right multiplication by `x` on [`VectorRep`](#con-vectorrep) `ga`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not [`VectorRep`](#con-vectorrep).

### <a name="val-tomultables"></a>`toMulTables`

```sml
val toMulTables : ('r, 'g) t -> 'r MatCtx.mat vector
```

`toMulTables ga` returns the `|G|` right-multiplication matrices of [`VectorRep`](#con-vectorrep) `ga`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not [`VectorRep`](#con-vectorrep).

### <a name="val-conjugacyclasses"></a>`conjugacyClasses`

```sml
val conjugacyClasses : ('r, 'g) t -> 'g conj_class vector
```

`conjugacyClasses ga` partitions the finite group of [`VectorRep`](#con-vectorrep) `ga` into conjugacy classes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not [`VectorRep`](#con-vectorrep).

### <a name="val-classsums"></a>`classSums`

```sml
val classSums : ('r, 'g) t -> ('r, 'g) elt vector
```

`classSums ga` returns the conjugacy class sums `K_0, ..., K_{c-1}` spanning `Z(R[G])`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not [`VectorRep`](#con-vectorrep).

**Equivalents** Magma V2.30 `Centre`, `ClassSum`.

### <a name="val-classmultiplicationmatrix"></a>`classMultiplicationMatrix`

```sml
val classMultiplicationMatrix : ('r, 'g) t * int -> IntInf.int MatCtx.mat
```

`classMultiplicationMatrix (ga, i)` computes the integer matrix `M_i` where `K_i * K_j = sum_k (M_i)_{j, k} K_k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not [`VectorRep`](#con-vectorrep) or `i` is out of range.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : 'k RingCtx.field_ctx -> ('k, 'g) t -> bool
```

`isSemisimple fCtx ga` tests Maschke's criterion `char(K) = 0` or `char(K)` does not divide `|G|`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not finite.

### <a name="val-centralprimitiveidempotents"></a>`centralPrimitiveIdempotents`

```sml
val centralPrimitiveIdempotents :
    budget -> 'k RingCtx.field_ctx -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
    -> ('k, 'g) t -> ('k, 'g) central_idempotent list
```

`centralPrimitiveIdempotents bdg fCtx factorPoly ga` computes orthogonal central primitive idempotents of semisimple `K[G]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ga` is not finite or not semisimple over `fCtx`.

**Equivalents** Magma V2.30 `CentralIdempotents`.

### <a name="val-centralidempotentfromchar"></a>`centralIdempotentFromChar`

```sml
val centralIdempotentFromChar : 'k RingCtx.field_ctx -> ('k, 'g) t * int * ('g -> 'k) -> ('k, 'g) elt
```

`centralIdempotentFromChar fCtx (ga, deg, charFn)` forms `e_chi = (deg / |G|) * sum_{g in G} charFn(g^-1) * g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` if `ga` is not finite or `|G| = 0` in `fCtx`.

### <a name="val-algebractx"></a>`algebraCtx`

```sml
val algebraCtx : ('r, 'g) t -> ('r, ('r, 'g) elt) RingCtx.algebra_ctx
```

`algebraCtx ga` exposes `ga` as a first-class [`RingCtx.algebra_ctx`](../../algebra/sig/RING_CTX.md#type-algebra_ctx).

---

<sub>Generated by runedoc from lib/math/ncalg/group\_alg\_sig.sml; do not edit.</sub>
