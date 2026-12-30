# signature G_LATTICE

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **G_LATTICE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/g\_lattice\_sig.sml](../../../../../lib/math/rep/g_lattice_sig.sml) |

## Synopsis

```sml
signature G_LATTICE
structure GLattice :> G_LATTICE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GLattice`](../str/GLattice.md) |  | [lib/math/rep/g\_lattice.sml](../../../../../lib/math/rep/g_lattice.sml) |

Lattices with group action (`H33`, Plesken-Souvignier algorithms):
immutable `G`\-lattices `Z^n` with finite integral matrix group action
`G <= GL_n(Z)`, exact invariant bilinear/symmetric/skew forms, positive-
definite invariant Gram matrices, `Hom_{Z[G]}` and `End_{Z[G]}` bases,
`G`\-lattice isomorphism and crystallographic `Z`\-class equivalence,
mod-`p` MeatAxe maximal sublattices and dual minimal superlattices,
Plesken-Souvignier centering trees, and Bravais groups.

Follows Rune's global Magma/GAP right row-vector convention: generators
`g in GL_n(Z)` act on row vectors on the right (`v |-> v * g`), so an
invariant bilinear form `F` satisfies `g * F * g^T = F`, contragredient
duals act via `g |-> (g^-1)^T`, and homomorphisms `X in Hom_{Z[G]}(L1, L2)`
satisfy `g_i^{(1)} * X = X * g_i^{(2)}`.

**Equivalents** Magma V2.30 `H33` (`Lattices with Group Action`), `GModule`,
`InvariantForms`, `SymmetricForms`, `AntisymmetricForms`,
`PositiveDefiniteForm`, `Hom`, `EndomorphismRing`, `IsIsomorphic`,
`MaximalSublattices`, `MinimalSuperlattices`, `Sublattices`,
`SublatticeClasses`, `ZClasses`, `BravaisGroup`, `BravaisDual`,
`IsBravaisGroup`; GAP 4.12.1 `BravaisGroup`, `IsBravaisGroup`,
`ZClassReps`.

## Contents

[Types](#types) &middot;
[Constructors and functorial operations](#constructors-and-functorial-operations) &middot;
[Basic accessors and group enumeration](#basic-accessors-and-group-enumeration) &middot;
[Invariant bilinear forms](#invariant-bilinear-forms) &middot;
[Homomorphisms, endomorphisms, and isomorphism](#homomorphisms-endomorphisms-and-isomorphism) &middot;
[Plesken-Souvignier sublattice and centering algorithms](#plesken-souvignier-sublattice-and-centering-algorithms) &middot;
[Bravais groups](#bravais-groups)

## Interface

<pre>
signature G_LATTICE =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-fromgenerators">fromGenerators</a> : IntMat.t list -&gt; t
  val <a href="#val-fromgeneratorswithform">fromGeneratorsWithForm</a> : IntMat.t list * IntMat.t -&gt; t
  val <a href="#val-frompermgroup">fromPermGroup</a> : PermGroup.t -&gt; t
  val <a href="#val-fromlattice">fromLattice</a> : LatticeExt.t -&gt; t
  val <a href="#val-fromgram">fromGram</a> : IntMat.t -&gt; t
  val <a href="#val-natural">natural</a> : MatGroupQZ.int_mat_group -&gt; t
  val <a href="#val-trivial">trivial</a> : int -&gt; t
  val <a href="#val-dual">dual</a> : t -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-tensorproduct">tensorProduct</a> : t * t -&gt; t
  val <a href="#val-symmetricsquare">symmetricSquare</a> : t -&gt; t
  val <a href="#val-exteriorsquare">exteriorSquare</a> : t -&gt; t
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-generators">generators</a> : t -&gt; IntMat.t list
  val <a href="#val-grammatrix">gramMatrix</a> : t -&gt; IntMat.t option
  val <a href="#val-tomatgroup">toMatGroup</a> : t -&gt; MatGroupQZ.int_mat_group
  val <a href="#val-grouporder">groupOrder</a> : GroupBudget.t -&gt; t -&gt; (IntInf.int, unit) MathError.decision
  val <a href="#val-groupelements">groupElements</a> : GroupBudget.t -&gt; t -&gt; (IntMat.t list, IntMat.t list) MathError.decision
  val <a href="#val-invariantforms">invariantForms</a> : t -&gt; IntMat.t list
  val <a href="#val-syminvariantforms">symInvariantForms</a> : t -&gt; IntMat.t list
  val <a href="#val-skewinvariantforms">skewInvariantForms</a> : t -&gt; IntMat.t list
  val <a href="#val-positivedefiniteform">positiveDefiniteForm</a> : GroupBudget.t -&gt; t -&gt; (IntMat.t, unit) MathError.decision
  val <a href="#val-homspace">homSpace</a> : t * t -&gt; IntMat.t list
  val <a href="#val-endomorphismring">endomorphismRing</a> : t -&gt; IntMat.t list
  val <a href="#val-isgisomorphic">isGIsomorphic</a> : GroupBudget.t -&gt; t * t -&gt; (IntMat.t option, unit) MathError.decision
  val <a href="#val-iszclassequivalent">isZClassEquivalent</a> : GroupBudget.t -&gt; t * t -&gt; (IntMat.t option, unit) MathError.decision
  val <a href="#val-sublatticefrombasis">sublatticeFromBasis</a> : t * IntMat.t -&gt; t
  val <a href="#val-maximalsublattices">maximalSublattices</a> : IntInf.int -&gt; t -&gt; (IntMat.t * t) list
  val <a href="#val-minimalsuperlattices">minimalSuperlattices</a> : IntInf.int -&gt; t -&gt; (IntMat.t * t) list
  val <a href="#val-centeredsublattices">centeredSublattices</a> :
      GroupBudget.t -&gt; IntInf.int list -&gt; t
      -&gt; ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
  val <a href="#val-zclassrepresentatives">zClassRepresentatives</a> :
      GroupBudget.t -&gt; IntInf.int list -&gt; t
      -&gt; ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
  val <a href="#val-gisomrepresentatives">gIsomRepresentatives</a> :
      GroupBudget.t -&gt; IntInf.int list -&gt; t
      -&gt; ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
  val <a href="#val-bravaisgroup">bravaisGroup</a> : GroupBudget.t -&gt; t -&gt; (t, unit) MathError.decision
  val <a href="#val-bravaisdual">bravaisDual</a> : GroupBudget.t -&gt; t -&gt; (t, unit) MathError.decision
  val <a href="#val-isbravaisgroup">isBravaisGroup</a> : GroupBudget.t -&gt; t -&gt; (bool, unit) MathError.decision
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable `G`\-lattice of rank `n >= 1`: `Z^n` with right row-action
generators in `GL_n(Z)` and optional validated positive-definite
invariant Gram matrix.

## Constructors and functorial operations

### <a name="val-fromgenerators"></a>`fromGenerators`

```sml
val fromGenerators : IntMat.t list -> t
```

`fromGenerators gens` constructs a `G`\-lattice from non-empty square unimodular integer matrices `gens` (`|det(g)| = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `gens` is empty, has zero dimension, mismatched sizes, or `|det(g)| <> 1`.

**Equivalents** Magma V2.30 `GModule`, `LatticeWithAction`.

### <a name="val-fromgeneratorswithform"></a>`fromGeneratorsWithForm`

```sml
val fromGeneratorsWithForm : IntMat.t list * IntMat.t -> t
```

`fromGeneratorsWithForm (gens, gram)` constructs a `G`\-lattice with validated symmetric positive-definite invariant Gram matrix `gram` (`g * gram * g^T = gram`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `gram` is empty or not symmetric positive definite, sizes mismatch, any `g` is not unimodular, or `g * gram * g^T <> gram`.

**Equivalents** Magma V2.30 `LatticeWithGram` (with group action).

### <a name="val-frompermgroup"></a>`fromPermGroup`

```sml
val fromPermGroup : PermGroup.t -> t
```

`fromPermGroup grp` builds the natural permutation `G`\-lattice `Z[Omega]` of rank `PermGroup.degree grp` with right row action `e_i * pi = e_{i^pi}` and Gram `I_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `PermGroup.degree grp < 1`.

**Equivalents** Magma V2.30 `PermutationModule` (over `Z`).

### <a name="val-fromlattice"></a>`fromLattice`

```sml
val fromLattice : LatticeExt.t -> t
```

`fromLattice lat` constructs the `G`\-lattice `(L, Aut(L))` from positive-definite lattice `lat` via [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `LatticeExt.rank lat < 1`.

**Equivalents** Magma V2.30 `AutomorphismGroup`, `GModule` of a lattice.

### <a name="val-fromgram"></a>`fromGram`

```sml
val fromGram : IntMat.t -> t
```

`fromGram gram` constructs the `G`\-lattice `(Z^n, Aut(Z^n, gram))` from symmetric positive-definite integer Gram matrix `gram` via [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `gram` is empty or not symmetric positive definite.

### <a name="val-natural"></a>`natural`

```sml
val natural : MatGroupQZ.int_mat_group -> t
```

`natural grp` builds the natural `G`\-lattice `Z^n` for integral matrix group `grp <= GL_n(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `MatGroupQZ.degreeInt grp < 1`.

**Equivalents** Magma V2.30 `NaturalGModule`, [`GLattice`](../str/GLattice.md).

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : int -> t
```

`trivial n` builds the rank-`n` `G`\-lattice with trivial group action and standard Euclidean Gram `I_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

### <a name="val-dual"></a>`dual`

```sml
val dual : t -> t
```

`dual lat` constructs the contragredient dual `G`\-lattice with generators `g |-> (g^-1)^T`.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (l1, l2)` forms the external direct sum `l1 (+) l2` with block-diagonal generators.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l1` and `l2` have different generator counts.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : t * t -> t
```

`tensorProduct (l1, l2)` forms the Kronecker tensor product `l1 (x) l2` (`g_i (x) h_i`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l1` and `l2` have different generator counts.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-symmetricsquare"></a>`symmetricSquare`

```sml
val symmetricSquare : t -> t
```

`symmetricSquare lat` constructs the symmetric square `Sym^2(lat)` of rank `n * (n + 1) / 2`.

**Equivalents** Magma V2.30 `SymmetricSquare`.

### <a name="val-exteriorsquare"></a>`exteriorSquare`

```sml
val exteriorSquare : t -> t
```

`exteriorSquare lat` constructs the exterior square `Lambda^2(lat)` of rank `n * (n - 1) / 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `dimension lat < 2`.

**Equivalents** Magma V2.30 `ExteriorSquare`.

## Basic accessors and group enumeration

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension lat` returns the `Z`\-rank `n >= 1` of `lat`.

**Equivalents** Magma V2.30 `Dimension`, [`Rank`](../../../collections/str/Rank.md).

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> IntMat.t list
```

`generators lat` returns the defining unimodular right-action generators `g_i in GL_n(Z)` of `lat`.

**Equivalents** Magma V2.30 `ActionGenerators`.

### <a name="val-grammatrix"></a>`gramMatrix`

```sml
val gramMatrix : t -> IntMat.t option
```

`gramMatrix lat` returns `SOME F` if a validated positive-definite invariant Gram matrix is stored on `lat`, else `NONE`.

### <a name="val-tomatgroup"></a>`toMatGroup`

```sml
val toMatGroup : t -> MatGroupQZ.int_mat_group
```

`toMatGroup lat` exposes the underlying integral matrix group `G <= GL_n(Z)` as a [`MatGroupQZ.int_mat_group`](../../group/sig/MAT_GROUP_QZ.md#type-int_mat_group).

### <a name="val-grouporder"></a>`groupOrder`

```sml
val groupOrder : GroupBudget.t -> t -> (IntInf.int, unit) MathError.decision
```

`groupOrder bdg lat` computes the exact finite group order `|G|` within `bdg`, returning [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) on budget.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `Order`.

### <a name="val-groupelements"></a>`groupElements`

```sml
val groupElements : GroupBudget.t -> t -> (IntMat.t list, IntMat.t list) MathError.decision
```

`groupElements bdg lat` enumerates all elements of `G` within `bdg`, returning [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial elements on budget.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

## Invariant bilinear forms

### <a name="val-invariantforms"></a>`invariantForms`

```sml
val invariantForms : t -> IntMat.t list
```

`invariantForms lat` computes a primitive `Z`\-basis of all invariant bilinear forms `{F in Z^{n x n} : g * F * g^T = F}`.

**Equivalents** Magma V2.30 `InvariantForms`.

### <a name="val-syminvariantforms"></a>`symInvariantForms`

```sml
val symInvariantForms : t -> IntMat.t list
```

`symInvariantForms lat` computes a primitive `Z`\-basis of symmetric invariant forms `{F = F^T : g * F * g^T = F}`.

**Equivalents** Magma V2.30 `SymmetricForms`.

### <a name="val-skewinvariantforms"></a>`skewInvariantForms`

```sml
val skewInvariantForms : t -> IntMat.t list
```

`skewInvariantForms lat` computes a primitive `Z`\-basis of skew-symmetric invariant forms `{F = -F^T : g * F * g^T = F}`.

**Equivalents** Magma V2.30 `AntisymmetricForms`.

### <a name="val-positivedefiniteform"></a>`positiveDefiniteForm`

```sml
val positiveDefiniteForm : GroupBudget.t -> t -> (IntMat.t, unit) MathError.decision
```

`positiveDefiniteForm bdg lat` finds a positive-definite integral symmetric invariant form `F` (`g * F * g^T = F`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `PositiveDefiniteForm`.

## Homomorphisms, endomorphisms, and isomorphism

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : t * t -> IntMat.t list
```

`homSpace (l1, l2)` computes a primitive `Z`\-basis of `Hom_{Z[G]}(l1, l2) = {X in Z^{m x n} : g_i^{(1)} * X = X * g_i^{(2)}}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l1` and `l2` have different generator counts.

**Equivalents** Magma V2.30 `Hom`, `GHom`.

### <a name="val-endomorphismring"></a>`endomorphismRing`

```sml
val endomorphismRing : t -> IntMat.t list
```

`endomorphismRing lat` computes a primitive `Z`\-basis of `End_{Z[G]}(lat)`.

**Equivalents** Magma V2.30 `EndomorphismRing`.

### <a name="val-isgisomorphic"></a>`isGIsomorphic`

```sml
val isGIsomorphic : GroupBudget.t -> t * t -> (IntMat.t option, unit) MathError.decision
```

`isGIsomorphic bdg (l1, l2)` finds unimodular `T in GL_n(Z)` with `T * g_i^{(2)} * T^-1 = g_i^{(1)}` for all `i`, or `NONE` if non-isomorphic.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if generator counts differ or either group is proved infinite.

**Equivalents** Magma V2.30 `IsIsomorphic` (on `G`\-lattices).

### <a name="val-iszclassequivalent"></a>`isZClassEquivalent`

```sml
val isZClassEquivalent : GroupBudget.t -> t * t -> (IntMat.t option, unit) MathError.decision
```

`isZClassEquivalent bdg (l1, l2)` finds unimodular `U in GL_n(Z)` with `U * G_2 * U^-1 = G_1` as subgroups of `GL_n(Z)`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either group is proved infinite.

**Equivalents** Magma V2.30 `IsGLZConjugate`; GAP 4.12.1 `IsZClassEquivalent`.

## Plesken-Souvignier sublattice and centering algorithms

### <a name="val-sublatticefrombasis"></a>`sublatticeFromBasis`

```sml
val sublatticeFromBasis : t * IntMat.t -> t
```

`sublatticeFromBasis (lat, basis)` constructs the `G`\-invariant sublattice with full-rank integral row basis `basis`, validating `basis * g * basis^-1 in GL_n(Z)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `Singular`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `basis` has wrong shape, is singular, or is not `G`\-invariant.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus) (on `G`\-lattices).

### <a name="val-maximalsublattices"></a>`maximalSublattices`

```sml
val maximalSublattices : IntInf.int -> t -> (IntMat.t * t) list
```

`maximalSublattices p lat` returns all maximal `G`\-invariant `p`\-sublattices `(B, M)` with `p * Z^n <= M < Z^n`.

Reduces `lat` modulo prime `p` via [`ModAlg`](../str/ModAlg.md) and [`MeatAxe`](../str/MeatAxe.md), lifting each maximal `F_p[G]`\-submodule to its canonical row-HNF basis `B`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 `MaximalSublattices`.

### <a name="val-minimalsuperlattices"></a>`minimalSuperlattices`

```sml
val minimalSuperlattices : IntInf.int -> t -> (IntMat.t * t) list
```

`minimalSuperlattices p lat` returns all minimal `G`\-invariant `p`\-superlattices `(H, M)` via duality on `dual lat`.

Each `H` is the canonical row-HNF basis of `p * M <= L` for minimal superlattice `L < M <= (1/p) * L`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 `MinimalSuperlattices`.

### <a name="val-centeredsublattices"></a>`centeredSublattices`

```sml
val centeredSublattices :
    GroupBudget.t -> IntInf.int list -> t
    -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
```

`centeredSublattices bdg primes lat` enumerates primitive `G`\-invariant sublattices over `primes` modulo homothety `Z_{>0}`.

Runs the Plesken-Souvignier centering tree and returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial results if `#maxSubgroups bdg` is exceeded.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if any entry of `primes` is not prime.

**Equivalents** Magma V2.30 `Sublattices`, `SublatticeClasses`.

### <a name="val-zclassrepresentatives"></a>`zClassRepresentatives`

```sml
val zClassRepresentatives :
    GroupBudget.t -> IntInf.int list -> t
    -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
```

`zClassRepresentatives bdg primes lat` returns one representative per crystallographic `Z`\-class from [`centeredSublattices`](#val-centeredsublattices).

Deduplicates centered sublattices modulo `GL_n(Z)`\-conjugacy ([`isZClassEquivalent`](#val-iszclassequivalent)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if any entry of `primes` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `ZClasses`, `SublatticeClasses`; GAP 4.12.1 `ZClassReps`.

### <a name="val-gisomrepresentatives"></a>`gIsomRepresentatives`

```sml
val gIsomRepresentatives :
    GroupBudget.t -> IntInf.int list -> t
    -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision
```

`gIsomRepresentatives bdg primes lat` deduplicates `centeredSublattices bdg primes lat` modulo strict `G`\-lattice isomorphism ([`isGIsomorphic`](#val-isgisomorphic)).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if any entry of `primes` is not prime, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

## Bravais groups

### <a name="val-bravaisgroup"></a>`bravaisGroup`

```sml
val bravaisGroup : GroupBudget.t -> t -> (t, unit) MathError.decision
```

`bravaisGroup bdg lat` computes the Bravais group `B(G) = cap_{F in F_sym(G)} Aut(Z^n, F)` via [`Lattice.qfAuto`](../../linalg/sig/LATTICE.md#val-qfauto).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `BravaisGroup`; GAP 4.12.1 `BravaisGroup`.

### <a name="val-bravaisdual"></a>`bravaisDual`

```sml
val bravaisDual : GroupBudget.t -> t -> (t, unit) MathError.decision
```

`bravaisDual bdg lat` computes the dual Bravais group `B(dual(G)) = dual(B(G))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `BravaisDual`.

### <a name="val-isbravaisgroup"></a>`isBravaisGroup`

```sml
val isBravaisGroup : GroupBudget.t -> t -> (bool, unit) MathError.decision
```

`isBravaisGroup bdg lat` tests whether `G = B(G)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `G` is proved infinite.

**Equivalents** Magma V2.30 `IsBravaisGroup`; GAP 4.12.1 `IsBravaisGroup`.

---

<sub>Generated by runedoc from lib/math/rep/g\_lattice\_sig.sml; do not edit.</sub>
