# signature INV_ALG

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **INV_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/ncalg/inv\_alg\_sig.sml](../../../../../lib/math/ncalg/inv_alg_sig.sml) |

## Synopsis

```sml
signature INV_ALG
structure InvAlg :> INV_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InvAlg`](../str/InvAlg.md) | Brooksbank-Wilson algebras with involution (`H96`): `*`\-algebras, adjoint algebras of systems of reflexive bilinear forms, Cohen-Ivanyos-Wales Jacobson radical across all characteristics, Taft `*`\-invariant Wedderburn decomposition, Brooksbank-Wilson classification of simple `*`\-algebras into [`SymplecticStar`](#con-symplecticstar) / [`OrthogonalStar`](#con-orthogonalstar) / [`UnitaryStar`](#con-unitarystar) / [`ExchangeStar`](#con-exchangestar), and isometry / pseudo-isometry group generators over finite fields. | [lib/math/ncalg/inv\_alg.sml](../../../../../lib/math/ncalg/inv_alg.sml) |

Brooksbank-Wilson algebras with involution (`H96`): `*`\-algebras, adjoint
algebras of bilinear/quadratic forms, Taft `*`\-invariant Wedderburn
decompositions, simple `*`\-algebra classification, and isometry groups.

Classifies finite-field simple `*`\-algebras into symplectic, orthogonal,
unitary, and exchange types and computes generators of isometry and
pseudo-isometry groups preserving systems of reflexive forms.

**Equivalents** Magma V2.30 `H96` (`Algebras with Involution`), `StarAlgebra`,
`AdjointAlgebra`, `TaftDecomposition`, `RecogniseStarAlgebra`,
`SimpleParameters`, `IsometryGroup`, `PseudoIsometryGroup`, `Star`.

## Contents

[Types](#types) &middot;
[Construction and verification](#construction-and-verification) &middot;
[Arithmetic and involution subspaces](#arithmetic-and-involution-subspaces) &middot;
[Taft decomposition, simple classification, and isometry groups](#taft-decomposition-simple-classification-and-isometry-groups)

## Interface

<pre>
signature INV_ALG =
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
  datatype <a href="#type-star_simple_type">star_simple_type</a> =
      <a href="#con-symplecticstar">SymplecticStar</a>
    | <a href="#con-orthogonalstar">OrthogonalStar</a>
    | <a href="#con-unitarystar">UnitaryStar</a>
    | <a href="#con-exchangestar">ExchangeStar</a>
  datatype <a href="#type-star_kind">star_kind</a> =
      <a href="#con-transposestar">TransposeStar</a>
    | <a href="#con-adjointformstar">AdjointFormStar</a>
    | <a href="#con-groupinvolutionstar">GroupInvolutionStar</a>
    | <a href="#con-explicitstar">ExplicitStar</a>
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-elt">elt</a>
  type 'k <a href="#type-simple_star_factor">simple_star_factor</a> = {
    <a href="#fld-simple_star_factor.factor">factor</a> : 'k t,
    <a href="#fld-simple_star_factor.startype">starType</a> : star_simple_type,
    <a href="#fld-simple_star_factor.dim">dim</a> : int,
    <a href="#fld-simple_star_factor.idempotent">idempotent</a> : 'k elt,
    <a href="#fld-simple_star_factor.formopt">formOpt</a> : 'k MatCtx.mat option,
    <a href="#fld-simple_star_factor.fieldinvolutionopt">fieldInvolutionOpt</a> : ('k -&gt; 'k) option
  }
  type 'k <a href="#type-taft_decomp">taft_decomp</a> = {
    <a href="#fld-taft_decomp.radicalbasis">radicalBasis</a> : 'k elt vector,
    <a href="#fld-taft_decomp.semisimplesubalg">semisimpleSubalg</a> : 'k t,
    <a href="#fld-taft_decomp.simplesummands">simpleSummands</a> : 'k simple_star_factor list,
    <a href="#fld-taft_decomp.isrecognised">isRecognised</a> : bool
  }
  type 'k <a href="#type-isometry_group">isometry_group</a> = {
    <a href="#fld-isometry_group.degree">degree</a> : int,
    <a href="#fld-isometry_group.generators">generators</a> : 'k MatCtx.mat list,
    <a href="#fld-isometry_group.forms">forms</a> : 'k MatCtx.mat list,
    <a href="#fld-isometry_group.ispseudoisometry">isPseudoIsometry</a> : bool
  }
  val <a href="#val-frommultablesandstar">fromMulTablesAndStar</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector * 'k MatCtx.mat -&gt; 'k t
  val <a href="#val-frommatrixgensandstar">fromMatrixGensAndStar</a> :
      budget -&gt; 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -&gt; 'k MatCtx.mat) -&gt; 'k t
  val <a href="#val-adjointalgebra">adjointAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k MatCtx.mat list -&gt; 'k t
  val <a href="#val-adjointofpolarspace">adjointOfPolarSpace</a> : budget -&gt; 'k PolarSpace.t -&gt; 'k t
  val <a href="#val-fromgroupinvolution">fromGroupInvolution</a> : budget -&gt; 'k RingCtx.field_ctx * 'g RingCtx.group_ctx * 'g vector -&gt; 'k t
  val <a href="#val-verifyinvolution">verifyInvolution</a> : 'k t -&gt; bool
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-degreeopt">degreeOpt</a> : 'k t -&gt; int option
  val <a href="#val-starkind">starKind</a> : 'k t -&gt; star_kind
  val <a href="#val-basis">basis</a> : 'k t -&gt; 'k elt vector
  val <a href="#val-zero">zero</a> : 'k t -&gt; 'k elt
  val <a href="#val-oneopt">oneOpt</a> : 'k t -&gt; 'k elt option
  val <a href="#val-fromcoords">fromCoords</a> : 'k t * 'k vector -&gt; 'k elt
  val <a href="#val-tocoords">toCoords</a> : 'k t * 'k elt -&gt; 'k vector
  val <a href="#val-tomatrixopt">toMatrixOpt</a> : 'k t * 'k elt -&gt; 'k MatCtx.mat option
  val <a href="#val-add">add</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-sub">sub</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-neg">neg</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-scale">scale</a> : 'k t * 'k * 'k elt -&gt; 'k elt
  val <a href="#val-mul">mul</a> : 'k t * 'k elt * 'k elt -&gt; 'k elt
  val <a href="#val-star">star</a> : 'k t * 'k elt -&gt; 'k elt
  val <a href="#val-issymmetric">isSymmetric</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-isskewsymmetric">isSkewSymmetric</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-isunitaryelt">isUnitaryElt</a> : 'k t * 'k elt -&gt; bool
  val <a href="#val-symmetricspace">symmetricSpace</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-skewsymmetricspace">skewSymmetricSpace</a> : 'k t -&gt; 'k VecSpace.t
  val <a href="#val-jacobsonradical">jacobsonRadical</a> : budget -&gt; 'k t -&gt; 'k elt vector
  val <a href="#val-issimplestar">isSimpleStar</a> : budget -&gt; 'k t -&gt; bool
  val <a href="#val-taftdecomposition">taftDecomposition</a> :
      budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k t -&gt; 'k taft_decomp
  val <a href="#val-taftdecompositionfinite">taftDecompositionFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k t -&gt; 'k taft_decomp * Random.gen
  val <a href="#val-classifysimplestar">classifySimpleStar</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k t -&gt; star_simple_type * Random.gen
  val <a href="#val-isometrygroup">isometryGroup</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k MatCtx.mat list -&gt; 'k isometry_group * Random.gen
  val <a href="#val-pseudoisometrygroup">pseudoIsometryGroup</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k MatCtx.mat list -&gt; 'k isometry_group * Random.gen
  val <a href="#val-isisometryofforms">isIsometryOfForms</a> : 'k RingCtx.field_ctx -&gt; 'k MatCtx.mat list * 'k MatCtx.mat -&gt; bool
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

### <a name="type-star_simple_type"></a>`star_simple_type`

```sml
datatype star_simple_type =
    SymplecticStar
  | OrthogonalStar
  | UnitaryStar
  | ExchangeStar
```

Brooksbank-Wilson classification of finite-dimensional simple `*`\-algebras.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-symplecticstar"></a>`SymplecticStar` |  | Simple algebra with involution adjoint to a symplectic form. |
| <a name="con-orthogonalstar"></a>`OrthogonalStar` |  | Simple algebra with involution adjoint to an orthogonal form. |
| <a name="con-unitarystar"></a>`UnitaryStar` |  | Simple algebra with involution of second kind (unitary/Hermitian form). |
| <a name="con-exchangestar"></a>`ExchangeStar` |  | Direct sum `S (+) S^op` with exchange involution `(a, b)* = (b, a)`. |

### <a name="type-star_kind"></a>`star_kind`

```sml
datatype star_kind =
    TransposeStar
  | AdjointFormStar
  | GroupInvolutionStar
  | ExplicitStar
```

Origin of the involution attached to a `*`\-algebra.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transposestar"></a>`TransposeStar` |  | Matrix transpose involution `X \|-> X^T`. |
| <a name="con-adjointformstar"></a>`AdjointFormStar` |  | Adjoint involution `(X, Y)* = (Y, X)` on a system of forms. |
| <a name="con-groupinvolutionstar"></a>`GroupInvolutionStar` |  | Group algebra involution `g \|-> g^-1`. |
| <a name="con-explicitstar"></a>`ExplicitStar` |  | General linear anti-automorphism `S` with `S^2 = I`. |

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Associative algebra equipped with a validated order-2 anti-automorphism `*`.

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Element of a `*`\-algebra `'k t`.

### <a name="type-simple_star_factor"></a>`simple_star_factor`

```sml
type 'k simple_star_factor = {
  factor : 'k t,
  starType : star_simple_type,
  dim : int,
  idempotent : 'k elt,
  formOpt : 'k MatCtx.mat option,
  fieldInvolutionOpt : ('k -> 'k) option
}
```

Simple `*`\-algebra direct summand produced by Brooksbank-Wilson / Taft decomposition.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_star_factor.factor"></a>`factor` | `'k t` |  |
| <a name="fld-simple_star_factor.startype"></a>`starType` | `star_simple_type` |  |
| <a name="fld-simple_star_factor.dim"></a>`dim` | `int` |  |
| <a name="fld-simple_star_factor.idempotent"></a>`idempotent` | `'k elt` |  |
| <a name="fld-simple_star_factor.formopt"></a>`formOpt` | `'k MatCtx.mat option` |  |
| <a name="fld-simple_star_factor.fieldinvolutionopt"></a>`fieldInvolutionOpt` | `('k -> 'k) option` |  |

### <a name="type-taft_decomp"></a>`taft_decomp`

```sml
type 'k taft_decomp = {
  radicalBasis : 'k elt vector,
  semisimpleSubalg : 'k t,
  simpleSummands : 'k simple_star_factor list,
  isRecognised : bool
}
```

Taft `*`\-invariant Wedderburn decomposition `A = S (+) J(A)` with `S* = S` and `J(A)* = J(A)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-taft_decomp.radicalbasis"></a>`radicalBasis` | `'k elt vector` |  |
| <a name="fld-taft_decomp.semisimplesubalg"></a>`semisimpleSubalg` | `'k t` |  |
| <a name="fld-taft_decomp.simplesummands"></a>`simpleSummands` | `'k simple_star_factor list` |  |
| <a name="fld-taft_decomp.isrecognised"></a>`isRecognised` | `bool` |  |

### <a name="type-isometry_group"></a>`isometry_group`

```sml
type 'k isometry_group = {
  degree : int,
  generators : 'k MatCtx.mat list,
  forms : 'k MatCtx.mat list,
  isPseudoIsometry : bool
}
```

Generators of the isometry or pseudo-isometry group of a system of forms in `GL(n, q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isometry_group.degree"></a>`degree` | `int` |  |
| <a name="fld-isometry_group.generators"></a>`generators` | `'k MatCtx.mat list` |  |
| <a name="fld-isometry_group.forms"></a>`forms` | `'k MatCtx.mat list` |  |
| <a name="fld-isometry_group.ispseudoisometry"></a>`isPseudoIsometry` | `bool` |  |

## Construction and verification

### <a name="val-frommultablesandstar"></a>`fromMulTablesAndStar`

```sml
val fromMulTablesAndStar : 'k RingCtx.field_ctx * 'k MatCtx.mat vector * 'k MatCtx.mat -> 'k t
```

`fromMulTablesAndStar (ctx, mulTables, starMat)` validates an associative `*`\-algebra with involution matrix `starMat`.

Requires `starMat^2 = I` and `(x * y)* = y* * x*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if non-associative or `starMat` is not a valid involution.

**Equivalents** Magma V2.30 `StarAlgebra`.

### <a name="val-frommatrixgensandstar"></a>`fromMatrixGensAndStar`

```sml
val fromMatrixGensAndStar :
    budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -> 'k MatCtx.mat) -> 'k t
```

`fromMatrixGensAndStar bdg (ctx, deg, gens, starFn)` spins the unital `*`\-subalgebra of `M_deg(K)` closed under `starFn`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if `starFn` fails anti-involution laws.

**Equivalents** Magma V2.30 `StarAlgebra`.

### <a name="val-adjointalgebra"></a>`adjointAlgebra`

```sml
val adjointAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat list -> 'k t
```

`adjointAlgebra bdg (ctx, forms)` computes the Brooksbank-Wilson adjoint `*`\-algebra of reflexive bilinear forms `forms`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` if `forms` is empty or inconsistent.

**Equivalents** Magma V2.30 `AdjointAlgebra`.

### <a name="val-adjointofpolarspace"></a>`adjointOfPolarSpace`

```sml
val adjointOfPolarSpace : budget -> 'k PolarSpace.t -> 'k t
```

`adjointOfPolarSpace bdg space` builds the adjoint `*`\-algebra of a non-degenerate [`PolarSpace.t`](../../linalg/sig/POLAR_SPACE.md#type-t).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-fromgroupinvolution"></a>`fromGroupInvolution`

```sml
val fromGroupInvolution : budget -> 'k RingCtx.field_ctx * 'g RingCtx.group_ctx * 'g vector -> 'k t
```

`fromGroupInvolution bdg (ctx, gCtx, elems)` builds the group `*`\-algebra `(K[G], g |-> g^-1)` on finite `elems`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

### <a name="val-verifyinvolution"></a>`verifyInvolution`

```sml
val verifyInvolution : 'k t -> bool
```

`verifyInvolution alg` checks `star (star x) = x` and `star (x * y) = star y * star x` across the entire basis of `alg`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field alg` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim alg` returns the dimension of `alg`.

### <a name="val-degreeopt"></a>`degreeOpt`

```sml
val degreeOpt : 'k t -> int option
```

`degreeOpt alg` returns `SOME n` if `alg` carries an ambient matrix degree `n`, else `NONE`.

### <a name="val-starkind"></a>`starKind`

```sml
val starKind : 'k t -> star_kind
```

`starKind alg` returns the [`star_kind`](#type-star_kind) origin of the involution on `alg`.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'k t -> 'k elt vector
```

`basis alg` returns the canonical basis elements of `alg`.

### <a name="val-zero"></a>`zero`

```sml
val zero : 'k t -> 'k elt
```

`zero alg` returns `0` in `alg`.

### <a name="val-oneopt"></a>`oneOpt`

```sml
val oneOpt : 'k t -> 'k elt option
```

`oneOpt alg` returns `SOME 1` if `alg` is unital, else `NONE`.

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : 'k t * 'k vector -> 'k elt
```

`fromCoords (alg, cs)` constructs an element from basis coordinates `cs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length cs <> dim alg`.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : 'k t * 'k elt -> 'k vector
```

`toCoords (alg, x)` extracts basis coordinates of `x`.

### <a name="val-tomatrixopt"></a>`toMatrixOpt`

```sml
val toMatrixOpt : 'k t * 'k elt -> 'k MatCtx.mat option
```

`toMatrixOpt (alg, x)` returns the ambient matrix representation of `x` when available.

## Arithmetic and involution subspaces

### <a name="val-add"></a>`add`

```sml
val add : 'k t * 'k elt * 'k elt -> 'k elt
```

`add (alg, x, y)` computes `x + y`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'k t * 'k elt * 'k elt -> 'k elt
```

`sub (alg, x, y)` computes `x - y`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'k t * 'k elt -> 'k elt
```

`neg (alg, x)` computes `-x`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'k t * 'k * 'k elt -> 'k elt
```

`scale (alg, c, x)` computes `c * x`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'k t * 'k elt * 'k elt -> 'k elt
```

`mul (alg, x, y)` computes `x * y`.

### <a name="val-star"></a>`star`

```sml
val star : 'k t * 'k elt -> 'k elt
```

`star (alg, x)` applies the involution `x |-> x*`.

**Equivalents** Magma V2.30 `Star`.

### <a name="val-issymmetric"></a>`isSymmetric`

```sml
val isSymmetric : 'k t * 'k elt -> bool
```

`isSymmetric (alg, x)` returns `true` iff `x* = x`.

### <a name="val-isskewsymmetric"></a>`isSkewSymmetric`

```sml
val isSkewSymmetric : 'k t * 'k elt -> bool
```

`isSkewSymmetric (alg, x)` returns `true` iff `x* = -x`.

### <a name="val-isunitaryelt"></a>`isUnitaryElt`

```sml
val isUnitaryElt : 'k t * 'k elt -> bool
```

`isUnitaryElt (alg, x)` returns `true` iff `alg` is unital and `x * x* = 1` and `x* * x = 1`.

### <a name="val-symmetricspace"></a>`symmetricSpace`

```sml
val symmetricSpace : 'k t -> 'k VecSpace.t
```

`symmetricSpace alg` returns a basis of the symmetric subspace `{x in alg : x* = x}`.

### <a name="val-skewsymmetricspace"></a>`skewSymmetricSpace`

```sml
val skewSymmetricSpace : 'k t -> 'k VecSpace.t
```

`skewSymmetricSpace alg` returns a basis of the skew-symmetric Lie subspace `{x in alg : x* = -x}`.

## Taft decomposition, simple classification, and isometry groups

### <a name="val-jacobsonradical"></a>`jacobsonRadical`

```sml
val jacobsonRadical : budget -> 'k t -> 'k elt vector
```

`jacobsonRadical bdg alg` computes the `*`\-invariant Jacobson radical `J(alg)`.

### <a name="val-issimplestar"></a>`isSimpleStar`

```sml
val isSimpleStar : budget -> 'k t -> bool
```

`isSimpleStar bdg alg` returns `true` iff `alg` has no proper nonzero `*`\-invariant two-sided ideal.

### <a name="val-taftdecomposition"></a>`taftDecomposition`

```sml
val taftDecomposition :
    budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t -> 'k taft_decomp
```

`taftDecomposition bdg factorPoly alg` computes a `*`\-invariant Taft-Wedderburn decomposition over general fields (char `<> 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `char(K) = 2` and no `*`\-invariant complement exists.

**Equivalents** Magma V2.30 `TaftDecomposition`.

### <a name="val-taftdecompositionfinite"></a>`taftDecompositionFinite`

```sml
val taftDecompositionFinite :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k t -> 'k taft_decomp * Random.gen
```

`taftDecompositionFinite bdg ffCtx (rng, alg)` computes the Taft decomposition and simple `*`\-types over finite field `ffCtx`.

**Equivalents** Magma V2.30 `TaftDecomposition`, `RecogniseStarAlgebra`.

### <a name="val-classifysimplestar"></a>`classifySimpleStar`

```sml
val classifySimpleStar :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k t -> star_simple_type * Random.gen
```

`classifySimpleStar bdg ffCtx (rng, alg)` classifies a simple finite-field `*`\-algebra as symplectic, orthogonal, unitary, or exchange.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `alg` is not `*`\-simple.

**Equivalents** Magma V2.30 `SimpleParameters`, `RecogniseStarAlgebra`.

### <a name="val-isometrygroup"></a>`isometryGroup`

```sml
val isometryGroup :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k isometry_group * Random.gen
```

`isometryGroup bdg ffCtx (rng, forms)` computes generators of the common isometry group `{g in GL(n, q) : g * F_i * g^T = F_i}`.

**Equivalents** Magma V2.30 `IsometryGroup`.

### <a name="val-pseudoisometrygroup"></a>`pseudoIsometryGroup`

```sml
val pseudoIsometryGroup :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k isometry_group * Random.gen
```

`pseudoIsometryGroup bdg ffCtx (rng, forms)` computes generators of the pseudo-isometry group normalizing the form span.

**Equivalents** Magma V2.30 `PseudoIsometryGroup`.

### <a name="val-isisometryofforms"></a>`isIsometryOfForms`

```sml
val isIsometryOfForms : 'k RingCtx.field_ctx -> 'k MatCtx.mat list * 'k MatCtx.mat -> bool
```

`isIsometryOfForms ctx (forms, g)` checks that invertible `g` satisfies `g * F_i * g^T = F_i` for every `F_i` in `forms`.

---

<sub>Generated by runedoc from lib/math/ncalg/inv\_alg\_sig.sml; do not edit.</sub>
