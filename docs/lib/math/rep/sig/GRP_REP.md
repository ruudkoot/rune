# signature GRP_REP

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GRP_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/grp\_rep\_sig.sml](../../../../../lib/math/rep/grp_rep_sig.sml) |

## Synopsis

```sml
signature GRP_REP
structure GrpRep :> GRP_REP where type 'k mod_t = 'k ModAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GrpRep`](../str/GrpRep.md) |  | [lib/math/rep/grp\_rep.sml](../../../../../lib/math/rep/grp_rep.sml) |

Abstract group representations (`H103`, new in Magma V2.29): unified
representation category wrapping [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) from any [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx)
into `GL_n(K)` over arbitrary exact fields `'k RingCtx.field_ctx`.

Supports character extraction, direct sums, tensor, exterior, and symmetric
powers, duals, restriction, induction, inflation, intertwining homomorphism
spaces, equivalence testing, and Maschke/MeatAxe decomposition.

**Equivalents** Magma V2.30 `H103` (`Group Representations`), `Representation`,
`Degree`, `Character`, `DirectSum`, `TensorProduct`, `Dual`,
`ExteriorPower`, `SymmetricPower`, `Restriction`, `Induction`, `Inflation`,
`IsIrreducible`, `IsFaithful`, `IsEquivalent`, `Decomposition`,
`HomomorphismSpace`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Character extraction and representation operations](#character-extraction-and-representation-operations) &middot;
[Hom spaces, equivalence, faithfulness, and Maschke/MeatAxe decomposition](#hom-spaces-equivalence-faithfulness-and-maschkemeataxe-decomposition)

## Interface

<pre>
signature GRP_REP =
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
  type 'k <a href="#type-mod_t">mod_t</a>
  type ('g, 'k) <a href="#type-t">t</a>
  type ('g, 'k) <a href="#type-rep_hom">rep_hom</a> = {
    <a href="#fld-rep_hom.domain">domain</a> : ('g, 'k) t,
    <a href="#fld-rep_hom.codomain">codomain</a> : ('g, 'k) t,
    <a href="#fld-rep_hom.matrix">matrix</a> : 'k MatCtx.mat
  }
  type ('g, 'k) <a href="#type-rep_decomp">rep_decomp</a> = {
    <a href="#fld-rep_decomp.summands">summands</a> : ('g, 'k) t list,
    <a href="#fld-rep_decomp.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-rep_decomp.multiplicities">multiplicities</a> : (int * int) list
  }
  val <a href="#val-fromhom">fromHom</a> :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
      -&gt; ('g, 'k) t
  val <a href="#val-fromgenimages">fromGenImages</a> :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * ('g * 'k MatCtx.mat) list * ('g -&gt; 'k MatCtx.mat)
      -&gt; ('g, 'k) t
  val <a href="#val-trivial">trivial</a> : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -&gt; ('g, 'k) t
  val <a href="#val-fromlinearchar">fromLinearChar</a> : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list * ('g -&gt; 'k) -&gt; ('g, 'k) t
  val <a href="#val-permutationrep">permutationRep</a> : 'k RingCtx.field_ctx * int * Perm.t list -&gt; (Perm.t, 'k) t
  val <a href="#val-regularrep">regularRep</a> :
      budget -&gt; 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list
      -&gt; (('g, 'k) t, 'g list) MathError.decision
  val <a href="#val-groupctx">groupCtx</a> : ('g, 'k) t -&gt; 'g RingCtx.group_ctx
  val <a href="#val-fieldctx">fieldCtx</a> : ('g, 'k) t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-degree">degree</a> : ('g, 'k) t -&gt; int
  val <a href="#val-generators">generators</a> : ('g, 'k) t -&gt; 'g list
  val <a href="#val-genimages">genImages</a> : ('g, 'k) t -&gt; 'k MatCtx.mat list
  val <a href="#val-tohom">toHom</a> : ('g, 'k) t -&gt; ('g, 'k MatCtx.mat) MathMap.hom
  val <a href="#val-eval">eval</a> : ('g, 'k) t * 'g -&gt; 'k MatCtx.mat
  val <a href="#val-tomodalg">toModAlg</a> : ('g, 'k) t -&gt; 'k mod_t
  val <a href="#val-verifyhomon">verifyHomOn</a> : ('g, 'k) t * 'g list -&gt; bool
  val <a href="#val-character">character</a> : ('g, 'k) t -&gt; 'g -&gt; 'k
  val <a href="#val-characteronclasses">characterOnClasses</a> : ('g, 'k) t * 'g vector -&gt; 'k vector
  val <a href="#val-determinantrep">determinantRep</a> : ('g, 'k) t -&gt; ('g, 'k) t
  val <a href="#val-directsum">directSum</a> : ('g, 'k) t list -&gt; ('g, 'k) t
  val <a href="#val-tensorproduct">tensorProduct</a> : ('g, 'k) t * ('g, 'k) t -&gt; ('g, 'k) t
  val <a href="#val-dual">dual</a> : ('g, 'k) t -&gt; ('g, 'k) t
  val <a href="#val-exteriorpower">exteriorPower</a> : budget -&gt; ('g, 'k) t * int -&gt; ('g, 'k) t
  val <a href="#val-symmetricpower">symmetricPower</a> : budget -&gt; ('g, 'k) t * int -&gt; ('g, 'k) t
  val <a href="#val-changebasis">changeBasis</a> : ('g, 'k) t * 'k MatCtx.mat -&gt; ('g, 'k) t
  val <a href="#val-restrict">restrict</a> : ('g, 'k) t * 'h RingCtx.group_ctx * 'h list * ('h -&gt; 'g) -&gt; ('h, 'k) t
  val <a href="#val-induce">induce</a> :
      budget
      -&gt; ('h, 'k) t * 'g RingCtx.group_ctx
         * {<a href="#fld-induce.groupgens">groupGens</a> : 'g list, <a href="#fld-induce.cosetreps">cosetReps</a> : 'g vector, <a href="#fld-induce.insub">inSub</a> : 'g -&gt; bool, <a href="#fld-induce.tosub">toSub</a> : 'g -&gt; 'h}
      -&gt; ('g, 'k) t
  val <a href="#val-inflate">inflate</a> : ('q, 'k) t * 'g RingCtx.group_ctx * 'g list * ('g -&gt; 'q) -&gt; ('g, 'k) t
  val <a href="#val-isintertwiner">isIntertwiner</a> : ('g, 'k) t * ('g, 'k) t * 'k MatCtx.mat -&gt; bool
  val <a href="#val-homspace">homSpace</a> :
      budget -&gt; ('g, 'k) t * ('g, 'k) t
      -&gt; {<a href="#fld-homspace.dim">dim</a> : int, <a href="#fld-homspace.basis">basis</a> : 'k MatCtx.mat list, <a href="#fld-homspace.tohom">toHom</a> : 'k vector -&gt; ('g, 'k) rep_hom}
  val <a href="#val-isfaithfulon">isFaithfulOn</a> : ('g, 'k) t * 'g vector -&gt; bool
  val <a href="#val-isirreduciblefinite">isIrreducibleFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * ('g, 'k) t
      -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isequivalentfinite">isEquivalentFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * ('g, 'k) t * ('g, 'k) t
      -&gt; 'k MatCtx.mat option * Random.gen
  val <a href="#val-decomposefinite">decomposeFinite</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * ('g, 'k) t
      -&gt; ('g, 'k) rep_decomp * Random.gen
  val <a href="#val-decomposemaschke">decomposeMaschke</a> :
      budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list)
      -&gt; ('g, 'k) t -&gt; ('g, 'k) rep_decomp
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

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../ncalg/sig/NCALG_BUDGET.md#type-t).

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

### <a name="type-mod_t"></a>`mod_t`

```sml
type 'k mod_t
```

Right module handle ([`MOD_ALG.t`](../sig/MOD_ALG.md#type-t), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type ('g, 'k) t
```

Group representation `rho : G -> GL_n(K)` over `'g RingCtx.group_ctx` and `'k RingCtx.field_ctx`.

### <a name="type-rep_hom"></a>`rep_hom`

```sml
type ('g, 'k) rep_hom = {
  domain : ('g, 'k) t,
  codomain : ('g, 'k) t,
  matrix : 'k MatCtx.mat
}
```

Intertwining homomorphism `T : rho_1 -> rho_2` satisfying `rho_1(g) * T = T * rho_2(g)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rep_hom.domain"></a>`domain` | `('g, 'k) t` |  |
| <a name="fld-rep_hom.codomain"></a>`codomain` | `('g, 'k) t` |  |
| <a name="fld-rep_hom.matrix"></a>`matrix` | `'k MatCtx.mat` |  |

### <a name="type-rep_decomp"></a>`rep_decomp`

```sml
type ('g, 'k) rep_decomp = {
  summands : ('g, 'k) t list,
  basis : 'k MatCtx.mat,
  multiplicities : (int * int) list
}
```

Direct-sum decomposition of a representation into irreducible/indecomposable summands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rep_decomp.summands"></a>`summands` | `('g, 'k) t list` |  |
| <a name="fld-rep_decomp.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-rep_decomp.multiplicities"></a>`multiplicities` | `(int * int) list` |  |

## Construction and inspection

### <a name="val-fromhom"></a>`fromHom`

```sml
val fromHom :
    'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
    -> ('g, 'k) t
```

`fromHom (gCtx, fCtx, deg, gens, hom)` constructs a degree-`deg` representation from homomorphism `hom : G -> GL_deg(K)`.

Validates that `hom` sends every generator in `gens` to an invertible `deg x deg` matrix.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` on invalid images.

**Equivalents** Magma V2.30 `Representation`.

### <a name="val-fromgenimages"></a>`fromGenImages`

```sml
val fromGenImages :
    'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * ('g * 'k MatCtx.mat) list * ('g -> 'k MatCtx.mat)
    -> ('g, 'k) t
```

`fromGenImages (gCtx, fCtx, deg, pairs, evalFn)` builds a representation from `(gen, matrix)` pairs and evaluator `evalFn`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular`.

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -> ('g, 'k) t
```

`trivial (gCtx, fCtx, gens)` constructs the 1-dimensional trivial representation of `gCtx` over `fCtx`.

### <a name="val-fromlinearchar"></a>`fromLinearChar`

```sml
val fromLinearChar : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list * ('g -> 'k) -> ('g, 'k) t
```

`fromLinearChar (gCtx, fCtx, gens, chi)` builds the 1-dimensional representation `g |-> [[chi g]]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `chi` vanishes on any generator in `gens`.

### <a name="val-permutationrep"></a>`permutationRep`

```sml
val permutationRep : 'k RingCtx.field_ctx * int * Perm.t list -> (Perm.t, 'k) t
```

`permutationRep (fCtx, deg, gens)` builds the `deg`\-dimensional permutation representation of `<gens>` over `fCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch`.

### <a name="val-regularrep"></a>`regularRep`

```sml
val regularRep :
    budget -> 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list
    -> (('g, 'k) t, 'g list) MathError.decision
```

`regularRep bdg (gCtx, fCtx, gens)` builds the right regular representation of finite `<gens>` over `fCtx`.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial elements if group closure exceeds `#maxGroupOrder bdg`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : ('g, 'k) t -> 'g RingCtx.group_ctx
```

`groupCtx r` returns the domain [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) of `r`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : ('g, 'k) t -> 'k RingCtx.field_ctx
```

`fieldCtx r` returns the codomain [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `r`.

### <a name="val-degree"></a>`degree`

```sml
val degree : ('g, 'k) t -> int
```

`degree r` returns the matrix degree `n` of `r`.

**Equivalents** Magma V2.30 `Degree`.

### <a name="val-generators"></a>`generators`

```sml
val generators : ('g, 'k) t -> 'g list
```

`generators r` returns the domain group generators stored on `r`.

### <a name="val-genimages"></a>`genImages`

```sml
val genImages : ('g, 'k) t -> 'k MatCtx.mat list
```

`genImages r` returns the invertible action matrices of `generators r`.

### <a name="val-tohom"></a>`toHom`

```sml
val toHom : ('g, 'k) t -> ('g, 'k MatCtx.mat) MathMap.hom
```

`toHom r` exposes the underlying homomorphism `G -> GL_n(K)` as a [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-eval"></a>`eval`

```sml
val eval : ('g, 'k) t * 'g -> 'k MatCtx.mat
```

`eval (r, g)` evaluates the representation matrix `rho(g) in GL_n(K)`.

### <a name="val-tomodalg"></a>`toModAlg`

```sml
val toModAlg : ('g, 'k) t -> 'k mod_t
```

`toModAlg r` views `r` as a right `K[G]`\-module [`MOD_ALG.t`](../sig/MOD_ALG.md#type-t).

### <a name="val-verifyhomon"></a>`verifyHomOn`

```sml
val verifyHomOn : ('g, 'k) t * 'g list -> bool
```

`verifyHomOn (r, sample)` verifies `rho(x * y) = rho(x) * rho(y)` for all pairs `(x, y)` in `sample`.

## Character extraction and representation operations

### <a name="val-character"></a>`character`

```sml
val character : ('g, 'k) t -> 'g -> 'k
```

`character r` returns the trace function `g |-> tr(rho(g))`.

**Equivalents** Magma V2.30 `Character`.

### <a name="val-characteronclasses"></a>`characterOnClasses`

```sml
val characterOnClasses : ('g, 'k) t * 'g vector -> 'k vector
```

`characterOnClasses (r, classReps)` evaluates `tr(rho(g_i))` on conjugacy class representatives `classReps`.

### <a name="val-determinantrep"></a>`determinantRep`

```sml
val determinantRep : ('g, 'k) t -> ('g, 'k) t
```

`determinantRep r` constructs the 1-dimensional determinant representation `g |-> [[det(rho(g))]]`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : ('g, 'k) t list -> ('g, 'k) t
```

`directSum reps` forms the block-diagonal direct sum `(+) reps`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `reps` is empty or incompatible.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : ('g, 'k) t * ('g, 'k) t -> ('g, 'k) t
```

`tensorProduct (r1, r2)` forms the Kronecker tensor product `r1 (x) r2`.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-dual"></a>`dual`

```sml
val dual : ('g, 'k) t -> ('g, 'k) t
```

`dual r` constructs the contragredient dual representation `g |-> (rho(g)^-1)^T`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-exteriorpower"></a>`exteriorPower`

```sml
val exteriorPower : budget -> ('g, 'k) t * int -> ('g, 'k) t
```

`exteriorPower bdg (r, k)` constructs the `k`\-th exterior power `Lambda^k(r)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `ExteriorPower`.

### <a name="val-symmetricpower"></a>`symmetricPower`

```sml
val symmetricPower : budget -> ('g, 'k) t * int -> ('g, 'k) t
```

`symmetricPower bdg (r, k)` constructs the `k`\-th symmetric power `Sym^k(r)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `SymmetricPower`.

### <a name="val-changebasis"></a>`changeBasis`

```sml
val changeBasis : ('g, 'k) t * 'k MatCtx.mat -> ('g, 'k) t
```

`changeBasis (r, p)` conjugates `r` by invertible matrix `p`: `g |-> p * rho(g) * p^-1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Singular`.

### <a name="val-restrict"></a>`restrict`

```sml
val restrict : ('g, 'k) t * 'h RingCtx.group_ctx * 'h list * ('h -> 'g) -> ('h, 'k) t
```

`restrict (r, subCtx, subGens, embed)` restricts `r` along group homomorphism `embed : H -> G`.

**Equivalents** Magma V2.30 `Restriction`.

### <a name="val-induce"></a>`induce`

```sml
val induce :
    budget
    -> ('h, 'k) t * 'g RingCtx.group_ctx
       * {groupGens : 'g list, cosetReps : 'g vector, inSub : 'g -> bool, toSub : 'g -> 'h}
    -> ('g, 'k) t
```

`induce bdg (subRep, grpCtx, args)` computes the induced representation `Ind_H^G(subRep)` from coset transversals.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `Induction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-induce.groupgens"></a>`groupGens` | `'g list` |  |
| <a name="fld-induce.cosetreps"></a>`cosetReps` | `'g vector` |  |
| <a name="fld-induce.insub"></a>`inSub` | `'g -> bool` |  |
| <a name="fld-induce.tosub"></a>`toSub` | `'g -> 'h` |  |

### <a name="val-inflate"></a>`inflate`

```sml
val inflate : ('q, 'k) t * 'g RingCtx.group_ctx * 'g list * ('g -> 'q) -> ('g, 'k) t
```

`inflate (quotRep, grpCtx, grpGens, proj)` inflates `quotRep` along quotient homomorphism `proj : G -> Q`.

**Equivalents** Magma V2.30 `Inflation`.

## Hom spaces, equivalence, faithfulness, and Maschke/MeatAxe decomposition

### <a name="val-isintertwiner"></a>`isIntertwiner`

```sml
val isIntertwiner : ('g, 'k) t * ('g, 'k) t * 'k MatCtx.mat -> bool
```

`isIntertwiner (r1, r2, mat)` tests `rho_1(g) * mat = mat * rho_2(g)` on all generators.

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace :
    budget -> ('g, 'k) t * ('g, 'k) t
    -> {dim : int, basis : 'k MatCtx.mat list, toHom : 'k vector -> ('g, 'k) rep_hom}
```

`homSpace bdg (r1, r2)` computes a basis of `Hom_G(r1, r2)` via [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md).

**Equivalents** Magma V2.30 `HomomorphismSpace`, `GHom`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-homspace.dim"></a>`dim` | `int` |  |
| <a name="fld-homspace.basis"></a>`basis` | `'k MatCtx.mat list` |  |
| <a name="fld-homspace.tohom"></a>`toHom` | `'k vector -> ('g, 'k) rep_hom` |  |

### <a name="val-isfaithfulon"></a>`isFaithfulOn`

```sml
val isFaithfulOn : ('g, 'k) t * 'g vector -> bool
```

`isFaithfulOn (r, elements)` tests whether `rho(g) = I` holds only for `g = id` among `elements`.

**Equivalents** Magma V2.30 `IsFaithful`.

### <a name="val-isirreduciblefinite"></a>`isIrreducibleFinite`

```sml
val isIrreducibleFinite :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * ('g, 'k) t
    -> bool MathError.verified * Random.gen
```

`isIrreducibleFinite bdg ffCtx mode (rng, r)` decides irreducibility over finite field `ffCtx` via MeatAxe.

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-isequivalentfinite"></a>`isEquivalentFinite`

```sml
val isEquivalentFinite :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * ('g, 'k) t * ('g, 'k) t
    -> 'k MatCtx.mat option * Random.gen
```

`isEquivalentFinite bdg ffCtx (rng, r1, r2)` returns `SOME P` with `P * r2(g) = r1(g) * P`, or `NONE`.

**Equivalents** Magma V2.30 `IsEquivalent`, `IsIsomorphic`.

### <a name="val-decomposefinite"></a>`decomposeFinite`

```sml
val decomposeFinite :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * ('g, 'k) t
    -> ('g, 'k) rep_decomp * Random.gen
```

`decomposeFinite bdg ffCtx (rng, r)` decomposes `r` into indecomposable summands over finite field `ffCtx`.

**Equivalents** Magma V2.30 `Decomposition`.

### <a name="val-decomposemaschke"></a>`decomposeMaschke`

```sml
val decomposeMaschke :
    budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
    -> ('g, 'k) t -> ('g, 'k) rep_decomp
```

`decomposeMaschke bdg factorPoly r` decomposes semisimple `r` into irreducibles via Maschke/Wedderburn splitting.

**Equivalents** Magma V2.30 `Decomposition`.

---

<sub>Generated by runedoc from lib/math/rep/grp\_rep\_sig.sml; do not edit.</sub>
