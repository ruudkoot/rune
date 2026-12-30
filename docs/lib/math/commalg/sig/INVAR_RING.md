# signature INVAR_RING

[Commutative Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **INVAR_RING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/commalg/invar\_ring\_sig.sml](../../../../../lib/math/commalg/invar_ring_sig.sml) |

## Synopsis

```sml
signature INVAR_RING
structure InvarRing :> INVAR_RING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InvarRing`](../str/InvarRing.md) |  | [lib/math/commalg/invar\_ring.sml](../../../../../lib/math/commalg/invar_ring.sml) |

Invariant theory of finite matrix groups, finite permutation groups,
abstract [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) representations, and linearly reductive
algebraic groups (tori and `SL_n`), decoupled from `lib/math/group`.

Covers non-modular (`p` not dividing `|G|`) Molien series, Reynolds
operator, Kemper's optimal primary invariants (HSOP), Hironaka secondary
invariants, fundamental invariants, modular (`p | |G|`) homogeneous linear
algebra and Kemper modular primary/secondary invariants, and Derksen's
algorithm for reductive algebraic groups.

**Equivalents** Magma `InvariantRing`, `MolienSeries`, `ReynoldsOperator`,
`InvariantsOfDegree`, `PrimaryInvariants`, `SecondaryInvariants`,
`FundamentalInvariants`, `Algebra`, `DerksenIdeal`, `IsCohenMacaulay`;
Singular `finvar.lib`, `ainvar.lib`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Group actions, Reynolds operator, and Molien series](#group-actions-reynolds-operator-and-molien-series) &middot;
[Homogeneous, primary, secondary, fundamental, and Derksen invariants](#homogeneous-primary-secondary-fundamental-and-derksen-invariants)

## Interface

<pre>
signature INVAR_RING =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxspolys">maxSPolys</a> : int,
    <a href="#fld-budget.maxmatrixrows">maxMatrixRows</a> : int,
    <a href="#fld-budget.maxmatrixcols">maxMatrixCols</a> : int,
    <a href="#fld-budget.maxnnz">maxNnz</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxterms">maxTerms</a> : int
  }
  datatype 'a <a href="#type-group_action">group_action</a> =
      <a href="#con-matrixgroup">MatrixGroup</a> of 'a MatCtx.mat list
    | <a href="#con-permgroup">PermGroup</a> of Perm.t list
    | <a href="#con-torusaction">TorusAction</a> of IntInf.int vector vector
    | <a href="#con-slaction">SLAction</a> of {<a href="#fld-slaction.dim">dim</a> : int, <a href="#fld-slaction.reps">reps</a> : 'a MatCtx.mat list}
  type 'a <a href="#type-invar_ring">invar_ring</a>
  type 'a <a href="#type-hironaka">hironaka</a> = {
    <a href="#fld-hironaka.primary">primary</a> : 'a MPoly.mpoly list,
    <a href="#fld-hironaka.secondary">secondary</a> : 'a MPoly.mpoly list,
    <a href="#fld-hironaka.irreduciblesecondary">irreducibleSecondary</a> : 'a MPoly.mpoly list,
    <a href="#fld-hironaka.iscohenmacaulay">isCohenMacaulay</a> : bool
  }
  val <a href="#val-init">init</a> : 'a RingCtx.field_ctx * MPoly.ring_spec * 'a group_action -&gt; 'a invar_ring
  val <a href="#val-fromgroupctx">fromGroupCtx</a> :
      'a RingCtx.field_ctx * MPoly.ring_spec * 'g RingCtx.group_ctx * 'g list * ('g -&gt; 'a MatCtx.mat)
      -&gt; 'a invar_ring
  val <a href="#val-spec">spec</a> : 'a invar_ring -&gt; MPoly.ring_spec
  val <a href="#val-isfinitegroup">isFiniteGroup</a> : 'a invar_ring -&gt; bool
  val <a href="#val-ismodular">isModular</a> : budget -&gt; 'a invar_ring -&gt; bool
  val <a href="#val-grouporderopt">groupOrderOpt</a> : budget -&gt; 'a invar_ring -&gt; IntInf.int option
  val <a href="#val-applymatrix">applyMatrix</a> : 'a RingCtx.ring_ctx -&gt; 'a MatCtx.mat * 'a MPoly.mpoly -&gt; 'a MPoly.mpoly
  val <a href="#val-applyperm">applyPerm</a> : 'a RingCtx.ring_ctx -&gt; Perm.t * 'a MPoly.mpoly -&gt; 'a MPoly.mpoly
  val <a href="#val-isinvariant">isInvariant</a> : 'a invar_ring * 'a MPoly.mpoly -&gt; bool
  val <a href="#val-reynoldsoperator">reynoldsOperator</a> :
      budget -&gt; 'a invar_ring * 'a MPoly.mpoly
      -&gt; ('a MPoly.mpoly, unit) MathError.decision
  val <a href="#val-molienseries">molienSeries</a> :
      budget -&gt; 'a invar_ring
      -&gt; (Rational.t RatFunc.rfrac, unit) MathError.decision
  val <a href="#val-invariantsofdegree">invariantsOfDegree</a> :
      budget -&gt; 'a invar_ring * int
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-primaryinvariants">primaryInvariants</a> :
      budget -&gt; 'a invar_ring
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-secondaryinvariants">secondaryInvariants</a> :
      budget -&gt; 'a invar_ring * 'a MPoly.mpoly list
      -&gt; ('a hironaka, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-fundamentalinvariants">fundamentalInvariants</a> :
      budget -&gt; 'a invar_ring
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
  val <a href="#val-algebrarelations">algebraRelations</a> :
      budget -&gt; 'a invar_ring * 'a MPoly.mpoly list
      -&gt; ({<a href="#fld-algebrarelations.spec">spec</a> : MPoly.ring_spec, <a href="#fld-algebrarelations.relations">relations</a> : 'a MPoly.mpoly list}, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-derksenideal">derksenIdeal</a> :
      budget -&gt; 'a invar_ring
      -&gt; ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-reductiveinvariants">reductiveInvariants</a> :
      budget -&gt; 'a invar_ring
      -&gt; ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxSPolys : int,
  maxMatrixRows : int,
  maxMatrixCols : int,
  maxNnz : int,
  maxBasisSize : int,
  maxDegree : int,
  maxTerms : int
}
```

Commutative algebra resource budget matching [`COMM_ALG_BUDGET.t`](../sig/COMM_ALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxspolys"></a>`maxSPolys` | `int` |  |
| <a name="fld-budget.maxmatrixrows"></a>`maxMatrixRows` | `int` |  |
| <a name="fld-budget.maxmatrixcols"></a>`maxMatrixCols` | `int` |  |
| <a name="fld-budget.maxnnz"></a>`maxNnz` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxterms"></a>`maxTerms` | `int` |  |

### <a name="type-group_action"></a>`group_action`

```sml
datatype 'a group_action =
    MatrixGroup of 'a MatCtx.mat list
  | PermGroup of Perm.t list
  | TorusAction of IntInf.int vector vector
  | SLAction of {dim : int, reps : 'a MatCtx.mat list}
```

Decoupled group-action descriptor requiring zero dependency on `lib/math/group`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-matrixgroup"></a>`MatrixGroup` | `'a MatCtx.mat list` | Finite matrix group generated by `n`\-by-`n` matrices acting on rows. |
| <a name="con-permgroup"></a>`PermGroup` | `Perm.t list` | Finite permutation group on `{1, ..., n}` permuting variables. |
| <a name="con-torusaction"></a>`TorusAction` | `IntInf.int vector vector` | Multiplicative torus `G_m^r` weight matrix (`r` rows of length `n`). |
| <a name="con-slaction"></a>`SLAction` | `{dim : int, reps : 'a MatCtx.mat list}` | Reductive `SL_dim` linear representation descriptors. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-slaction.dim"></a>`dim` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-slaction.reps"></a>`reps` | `'a MatCtx.mat list` |  |

### <a name="type-invar_ring"></a>`invar_ring`

```sml
type 'a invar_ring
```

Immutable invariant ring handle `K[x_1, ..., x_n]^G`.

### <a name="type-hironaka"></a>`hironaka`

```sml
type 'a hironaka = {
  primary : 'a MPoly.mpoly list,
  secondary : 'a MPoly.mpoly list,
  irreducibleSecondary : 'a MPoly.mpoly list,
  isCohenMacaulay : bool
}
```

Hironaka decomposition `K[x]^G = bigoplus_j s_j * K[p_1, ..., p_n]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hironaka.primary"></a>`primary` | `'a MPoly.mpoly list` |  |
| <a name="fld-hironaka.secondary"></a>`secondary` | `'a MPoly.mpoly list` |  |
| <a name="fld-hironaka.irreduciblesecondary"></a>`irreducibleSecondary` | `'a MPoly.mpoly list` |  |
| <a name="fld-hironaka.iscohenmacaulay"></a>`isCohenMacaulay` | `bool` |  |

## Construction and inspection

### <a name="val-init"></a>`init`

```sml
val init : 'a RingCtx.field_ctx * MPoly.ring_spec * 'a group_action -> 'a invar_ring
```

`init (fctx, spec, action)` constructs the invariant ring `K[x]^G` for group action `action`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if action dimensions disagree with `spec`.

**Equivalents** Magma `InvariantRing`.

### <a name="val-fromgroupctx"></a>`fromGroupCtx`

```sml
val fromGroupCtx :
    'a RingCtx.field_ctx * MPoly.ring_spec * 'g RingCtx.group_ctx * 'g list * ('g -> 'a MatCtx.mat)
    -> 'a invar_ring
```

`fromGroupCtx (fctx, spec, gCtx, gens, toMatrix)` constructs `K[x]^G` from any [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) representation without depending on `lib/math/group`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid matrices.

### <a name="val-spec"></a>`spec`

```sml
val spec : 'a invar_ring -> MPoly.ring_spec
```

`spec r` returns the ambient polynomial variable descriptor of `r`.

### <a name="val-isfinitegroup"></a>`isFiniteGroup`

```sml
val isFiniteGroup : 'a invar_ring -> bool
```

`isFiniteGroup r` returns `true` for finite matrix/permutation actions and `false` for reductive algebraic groups.

### <a name="val-ismodular"></a>`isModular`

```sml
val isModular : budget -> 'a invar_ring -> bool
```

`isModular bdg r` returns `true` iff `char(K) > 0` divides `|G|` for finite group `r`.

### <a name="val-grouporderopt"></a>`groupOrderOpt`

```sml
val groupOrderOpt : budget -> 'a invar_ring -> IntInf.int option
```

`groupOrderOpt bdg r` returns `SOME |G|` for finite groups (enumerated within `bdg`), or `NONE` for infinite reductive groups.

## Group actions, Reynolds operator, and Molien series

### <a name="val-applymatrix"></a>`applyMatrix`

```sml
val applyMatrix : 'a RingCtx.ring_ctx -> 'a MatCtx.mat * 'a MPoly.mpoly -> 'a MPoly.mpoly
```

`applyMatrix ctx (g, f)` evaluates the right action `f^g(x) = f(x * g)` of matrix `g` on `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `g` size mismatches `f`.

### <a name="val-applyperm"></a>`applyPerm`

```sml
val applyPerm : 'a RingCtx.ring_ctx -> Perm.t * 'a MPoly.mpoly -> 'a MPoly.mpoly
```

`applyPerm ctx (p, f)` evaluates the right permutation action `f^p(x_1, ..., x_n) = f(x_{1^p}, ..., x_{n^p})`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Perm.degree p` mismatches `f`.

### <a name="val-isinvariant"></a>`isInvariant`

```sml
val isInvariant : 'a invar_ring * 'a MPoly.mpoly -> bool
```

`isInvariant (r, f)` certifies `f^g = f` for every generator `g` of `r`.

**Equivalents** Magma `IsInvariant`.

### <a name="val-reynoldsoperator"></a>`reynoldsOperator`

```sml
val reynoldsOperator :
    budget -> 'a invar_ring * 'a MPoly.mpoly
    -> ('a MPoly.mpoly, unit) MathError.decision
```

`reynoldsOperator bdg (r, f)` applies `(1/|G|) * sum_{g in G} f^g` for non-modular finite `r`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `r` is modular or infinite.

**Equivalents** Magma `ReynoldsOperator`.

### <a name="val-molienseries"></a>`molienSeries`

```sml
val molienSeries :
    budget -> 'a invar_ring
    -> (Rational.t RatFunc.rfrac, unit) MathError.decision
```

`molienSeries bdg r` computes the exact rational Molien series `sum dim(K[x]^G_d) t^d` for non-modular finite `r` (char 0).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` in modular characteristic or for infinite groups.

**Equivalents** Magma `MolienSeries`.

## Homogeneous, primary, secondary, fundamental, and Derksen invariants

### <a name="val-invariantsofdegree"></a>`invariantsOfDegree`

```sml
val invariantsOfDegree :
    budget -> 'a invar_ring * int
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`invariantsOfDegree bdg (r, deg)` computes a `K`\-vector-space basis of homogeneous degree-`deg` invariants (both non-modular and modular!).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0`.

**Equivalents** Magma `InvariantsOfDegree`.

### <a name="val-primaryinvariants"></a>`primaryInvariants`

```sml
val primaryInvariants :
    budget -> 'a invar_ring
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`primaryInvariants bdg r` computes optimal primary invariants (homogeneous system of parameters) via Kemper's algorithm.

**Equivalents** Magma `PrimaryInvariants`; Singular `primary_invariants`.

### <a name="val-secondaryinvariants"></a>`secondaryInvariants`

```sml
val secondaryInvariants :
    budget -> 'a invar_ring * 'a MPoly.mpoly list
    -> ('a hironaka, 'a MPoly.mpoly list) MathError.decision
```

`secondaryInvariants bdg (r, primaries)` computes Hironaka secondary invariants (and irreducible secondaries) relative to `primaries`.

**Equivalents** Magma `SecondaryInvariants`; Singular `secondary_and_irreducible_invariants`.

### <a name="val-fundamentalinvariants"></a>`fundamentalInvariants`

```sml
val fundamentalInvariants :
    budget -> 'a invar_ring
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`fundamentalInvariants bdg r` computes a minimal generating set of `K[x]^G` as a `K`\-algebra.

**Equivalents** Magma `FundamentalInvariants`.

### <a name="val-algebrarelations"></a>`algebraRelations`

```sml
val algebraRelations :
    budget -> 'a invar_ring * 'a MPoly.mpoly list
    -> ({spec : MPoly.ring_spec, relations : 'a MPoly.mpoly list}, 'a GroebnerCtx.poly list) MathError.decision
```

`algebraRelations bdg (r, fundInvars)` computes the syzygy ideal of polynomial relations among `fundInvars`.

**Equivalents** Magma `Algebra`, `Relations`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algebrarelations.spec"></a>`spec` | `MPoly.ring_spec` |  |
| <a name="fld-algebrarelations.relations"></a>`relations` | `'a MPoly.mpoly list` |  |

### <a name="val-derksenideal"></a>`derksenIdeal`

```sml
val derksenIdeal :
    budget -> 'a invar_ring
    -> ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision
```

`derksenIdeal bdg r` computes the Derksen ideal of a reductive group action ([`TorusAction`](#con-torusaction) or [`SLAction`](#con-slaction)).

**Equivalents** Magma `DerksenIdeal`.

### <a name="val-reductiveinvariants"></a>`reductiveInvariants`

```sml
val reductiveInvariants :
    budget -> 'a invar_ring
    -> ('a MPoly.mpoly list, 'a MPoly.mpoly list) MathError.decision
```

`reductiveInvariants bdg r` computes algebra generators of `K[x]^G` for linearly reductive groups via Derksen's algorithm.

**Equivalents** Magma `FundamentalInvariants` for reductive groups.

---

<sub>Generated by runedoc from lib/math/commalg/invar\_ring\_sig.sml; do not edit.</sub>
