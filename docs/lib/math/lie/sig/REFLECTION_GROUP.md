# signature REFLECTION_GROUP

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **REFLECTION_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/reflection\_group\_sig.sml](../../../../../lib/math/lie/reflection_group_sig.sml) |

## Synopsis

```sml
signature REFLECTION_GROUP
structure ReflectionGroup :> REFLECTION_GROUP where type root_sys = RootSys.t and type coxeter_grp = CoxeterGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ReflectionGroup`](../str/ReflectionGroup.md) | Real finite reflection groups and Shephard-Todd complex reflection groups (`H109`) over exact cyclotomic fields and `AlgClosure`. | [lib/math/lie/reflection\_group.sml](../../../../../lib/math/lie/reflection_group.sml) |

Real finite reflection groups and Shephard-Todd complex reflection groups
(`H109`) over exact cyclotomic fields and [`AlgClosure`](../../algebra/str/AlgClosure.md).

Covers the infinite imprimitive family `G(m, p, n)` and all 34 exceptional
Shephard-Todd groups `G_4..G_37`, pseudo-reflections, fundamental invariant
degrees and codegrees, reflection subgroups, and Steinberg Poincare
polynomials with zero `lib/math/nf` dependency.

**Equivalents** Magma V2.30 `H109` (`Reflection Groups`), `ShephardTodd`,
`ComplexReflectionGroup`, [`ReflectionGroup`](../str/ReflectionGroup.md), `PseudoReflection`,
`BasicDegrees`, `BasicCodegrees`, `Roots`, `Coroots`, `Reflections`,
`ReflectionSubgroup`, `IsRealReflectionGroup`, `IsWellGenerated`; GAP
`CHEVIE`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Structural invariants, Steinberg degrees, and reflections](#structural-invariants-steinberg-degrees-and-reflections)

## Interface

<pre>
signature REFLECTION_GROUP =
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
  type <a href="#type-cyc_val">cyc_val</a> = {
    <a href="#fld-cyc_val.conductor">conductor</a> : int,
    <a href="#fld-cyc_val.coeffs">coeffs</a> : Rational.t vector
  }
  type <a href="#type-root_sys">root_sys</a>
  type <a href="#type-coxeter_grp">coxeter_grp</a>
  datatype <a href="#type-st_class">st_class</a> =
      <a href="#con-imprimitive">Imprimitive</a> of {<a href="#fld-imprimitive.m">m</a> : int, <a href="#fld-imprimitive.p">p</a> : int, <a href="#fld-imprimitive.n">n</a> : int}
    | <a href="#con-exceptional">Exceptional</a> of int
    | <a href="#con-realcoxeter">RealCoxeter</a> of string
    | <a href="#con-composite">Composite</a> of st_class list
    | <a href="#con-customreflection">CustomReflection</a>
  type <a href="#type-pseudo_reflection">pseudo_reflection</a> = {
    <a href="#fld-pseudo_reflection.root">root</a> : cyc_val vector,
    <a href="#fld-pseudo_reflection.coroot">coroot</a> : cyc_val vector,
    <a href="#fld-pseudo_reflection.order">order</a> : int,
    <a href="#fld-pseudo_reflection.eigenvalue">eigenvalue</a> : cyc_val,
    <a href="#fld-pseudo_reflection.matrix">matrix</a> : cyc_val MatCtx.mat
  }
  type <a href="#type-t">t</a>
  val <a href="#val-shephardtoddimprimitive">shephardToddImprimitive</a> : budget -&gt; {<a href="#fld-shephardtoddimprimitive.m">m</a> : int, <a href="#fld-shephardtoddimprimitive.p">p</a> : int, <a href="#fld-shephardtoddimprimitive.n">n</a> : int} -&gt; t
  val <a href="#val-shephardtoddexceptional">shephardToddExceptional</a> : budget -&gt; int -&gt; t
  val <a href="#val-fromrootsystem">fromRootSystem</a> : budget -&gt; root_sys -&gt; t
  val <a href="#val-fromcoxetergroup">fromCoxeterGroup</a> : budget -&gt; coxeter_grp -&gt; t
  val <a href="#val-frompseudoreflections">fromPseudoReflections</a> : budget -&gt; int * pseudo_reflection list -&gt; t
  val <a href="#val-fromrootcorootmatrices">fromRootCorootMatrices</a> :
      budget -&gt; {<a href="#fld-fromrootcorootmatrices.roots">roots</a> : cyc_val MatCtx.mat, <a href="#fld-fromrootcorootmatrices.coroots">coroots</a> : cyc_val MatCtx.mat, <a href="#fld-fromrootcorootmatrices.orders">orders</a> : int vector} -&gt; t
  val <a href="#val-directproduct">directProduct</a> : t * t -&gt; t
  val <a href="#val-reflectionsubgroup">reflectionSubgroup</a> : budget -&gt; t * int list -&gt; t
  val <a href="#val-classification">classification</a> : t -&gt; st_class
  val <a href="#val-dimension">dimension</a> : t -&gt; int
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-isreal">isReal</a> : t -&gt; bool
  val <a href="#val-iscrystallographic">isCrystallographic</a> : t -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : t -&gt; bool
  val <a href="#val-iswellgenerated">isWellGenerated</a> : t -&gt; bool
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-conductor">conductor</a> : t -&gt; int
  val <a href="#val-generators">generators</a> : t -&gt; cyc_val MatCtx.mat list
  val <a href="#val-generatingreflections">generatingReflections</a> : t -&gt; pseudo_reflection list
  val <a href="#val-roots">roots</a> : t -&gt; cyc_val MatCtx.mat
  val <a href="#val-coroots">coroots</a> : t -&gt; cyc_val MatCtx.mat
  val <a href="#val-numreflections">numReflections</a> : t -&gt; int
  val <a href="#val-numhyperplanes">numHyperplanes</a> : t -&gt; int
  val <a href="#val-fundamentaldegrees">fundamentalDegrees</a> : t -&gt; int list
  val <a href="#val-fundamentalcodegrees">fundamentalCodegrees</a> : t -&gt; int list
  val <a href="#val-steinbergpoincarepoly">steinbergPoincarePoly</a> : t -&gt; IntPoly.t
  val <a href="#val-makepseudoreflection">makePseudoReflection</a> : cyc_val vector * cyc_val vector * int -&gt; pseudo_reflection
  val <a href="#val-ispseudoreflection">isPseudoReflection</a> : cyc_val MatCtx.mat -&gt; pseudo_reflection option
  val <a href="#val-pseudoreflections">pseudoReflections</a> :
      budget -&gt; t -&gt; (pseudo_reflection list, pseudo_reflection list) MathError.decision
  val <a href="#val-elements">elements</a> :
      budget -&gt; t -&gt; (cyc_val MatCtx.mat list, cyc_val MatCtx.mat list) MathError.decision
  val <a href="#val-toalgclosurematrices">toAlgClosureMatrices</a> :
      t -&gt; Rational.t AlgClosure.closure * Rational.t AlgClosure.elt MatCtx.mat list
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; cyc_val MatCtx.mat RingCtx.group_ctx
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

### <a name="type-cyc_val"></a>`cyc_val`

```sml
type cyc_val = {
  conductor : int,
  coeffs : Rational.t vector
}
```

Exact cyclotomic number in `Q(zeta_conductor)` reduced modulo `Phi_conductor(x)`, matching [`CHAR_TABLE.cyc_val`](../../rep/sig/CHAR_TABLE.md#type-cyc_val).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyc_val.conductor"></a>`conductor` | `int` |  |
| <a name="fld-cyc_val.coeffs"></a>`coeffs` | `Rational.t vector` |  |

### <a name="type-root_sys"></a>`root_sys`

```sml
type root_sys
```

Root system handle ([`ROOT_SYS.t`](../sig/ROOT_SYS.md#type-t), refined via `where type`).

### <a name="type-coxeter_grp"></a>`coxeter_grp`

```sml
type coxeter_grp
```

Coxeter group handle ([`COXETER_GROUP.t`](../sig/COXETER_GROUP.md#type-t), refined via `where type`).

### <a name="type-st_class"></a>`st_class`

```sml
datatype st_class =
    Imprimitive of {m : int, p : int, n : int}
  | Exceptional of int
  | RealCoxeter of string
  | Composite of st_class list
  | CustomReflection
```

Shephard-Todd classification tag for an irreducible or composite finite reflection group.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-imprimitive"></a>`Imprimitive` | `{m : int, p : int, n : int}` | Infinite family `G(m, p, n)` with `p \| m`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imprimitive.m"></a>`m` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imprimitive.p"></a>`p` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-imprimitive.n"></a>`n` | `int` |  |
| <a name="con-exceptional"></a>`Exceptional` | `int` | Exceptional complex reflection group `G_k` (`4 <= k <= 37`). |
| <a name="con-realcoxeter"></a>`RealCoxeter` | `string` | Real finite Coxeter/Weyl reflection group named by Cartan type. |
| <a name="con-composite"></a>`Composite` | `st_class list` | Direct product of irreducible reflection groups. |
| <a name="con-customreflection"></a>`CustomReflection` |  | Reflection group specified by explicit pseudo-reflection matrices. |

### <a name="type-pseudo_reflection"></a>`pseudo_reflection`

```sml
type pseudo_reflection = {
  root : cyc_val vector,
  coroot : cyc_val vector,
  order : int,
  eigenvalue : cyc_val,
  matrix : cyc_val MatCtx.mat
}
```

Pseudo-reflection `s(v) = v - (v . coroot) * root` of finite order `order >= 2` with non-trivial eigenvalue `eigenvalue`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pseudo_reflection.root"></a>`root` | `cyc_val vector` |  |
| <a name="fld-pseudo_reflection.coroot"></a>`coroot` | `cyc_val vector` |  |
| <a name="fld-pseudo_reflection.order"></a>`order` | `int` |  |
| <a name="fld-pseudo_reflection.eigenvalue"></a>`eigenvalue` | `cyc_val` |  |
| <a name="fld-pseudo_reflection.matrix"></a>`matrix` | `cyc_val MatCtx.mat` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable finite real or complex reflection group acting on `C^dim` over exact cyclotomic scalars.

## Construction

### <a name="val-shephardtoddimprimitive"></a>`shephardToddImprimitive`

```sml
val shephardToddImprimitive : budget -> {m : int, p : int, n : int} -> t
```

`shephardToddImprimitive bdg {m, p, n}` constructs the imprimitive complex reflection group `G(m, p, n)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `m < 1`, `p < 1`, `n < 1`, or `m mod p <> 0`.

**Equivalents** Magma V2.30 `ShephardTodd(m, p, n)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shephardtoddimprimitive.m"></a>`m` | `int` |  |
| <a name="fld-shephardtoddimprimitive.p"></a>`p` | `int` |  |
| <a name="fld-shephardtoddimprimitive.n"></a>`n` | `int` |  |

### <a name="val-shephardtoddexceptional"></a>`shephardToddExceptional`

```sml
val shephardToddExceptional : budget -> int -> t
```

`shephardToddExceptional bdg k` constructs the exceptional Shephard-Todd group `G_k` (`4 <= k <= 37`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `k < 4` or `k > 37`.

**Equivalents** Magma V2.30 `ShephardTodd(k)`.

### <a name="val-fromrootsystem"></a>`fromRootSystem`

```sml
val fromRootSystem : budget -> root_sys -> t
```

`fromRootSystem bdg rs` constructs the real finite reflection group of root system `rs`.

**Equivalents** Magma V2.30 [`ReflectionGroup`](../str/ReflectionGroup.md).

### <a name="val-fromcoxetergroup"></a>`fromCoxeterGroup`

```sml
val fromCoxeterGroup : budget -> coxeter_grp -> t
```

`fromCoxeterGroup bdg w` constructs the real finite reflection group of finite Coxeter group `w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `w` is infinite.

### <a name="val-frompseudoreflections"></a>`fromPseudoReflections`

```sml
val fromPseudoReflections : budget -> int * pseudo_reflection list -> t
```

`fromPseudoReflections bdg (dim, refs)` builds a finite reflection group in `GL_dim` generated by `refs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

**Equivalents** Magma V2.30 `ComplexReflectionGroup`.

### <a name="val-fromrootcorootmatrices"></a>`fromRootCorootMatrices`

```sml
val fromRootCorootMatrices :
    budget -> {roots : cyc_val MatCtx.mat, coroots : cyc_val MatCtx.mat, orders : int vector} -> t
```

`fromRootCorootMatrices bdg {roots, coroots, orders}` constructs a reflection group from root/coroot row matrices and orders.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrootcorootmatrices.roots"></a>`roots` | `cyc_val MatCtx.mat` |  |
| <a name="fld-fromrootcorootmatrices.coroots"></a>`coroots` | `cyc_val MatCtx.mat` |  |
| <a name="fld-fromrootcorootmatrices.orders"></a>`orders` | `int vector` |  |

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : t * t -> t
```

`directProduct (g1, g2)` constructs the block-diagonal direct product `g1 x g2`.

### <a name="val-reflectionsubgroup"></a>`reflectionSubgroup`

```sml
val reflectionSubgroup : budget -> t * int list -> t
```

`reflectionSubgroup bdg (g, genIndices)` builds the reflection subgroup generated by 1-based subset `genIndices`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget`.

**Equivalents** Magma V2.30 `ReflectionSubgroup`.

## Structural invariants, Steinberg degrees, and reflections

### <a name="val-classification"></a>`classification`

```sml
val classification : t -> st_class
```

`classification g` returns the Shephard-Todd [`st_class`](#type-st_class) of `g`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : t -> int
```

`dimension g` returns the ambient vector-space dimension `n`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank g` returns the essential reflection rank (dimension of the root span).

### <a name="val-isreal"></a>`isReal`

```sml
val isReal : t -> bool
```

`isReal g` returns `true` iff `g` is conjugate to a real finite reflection group.

**Equivalents** Magma V2.30 `IsRealReflectionGroup`.

### <a name="val-iscrystallographic"></a>`isCrystallographic`

```sml
val isCrystallographic : t -> bool
```

`isCrystallographic g` returns `true` iff `g` stabilizes a full lattice over `Z` or `Z[zeta_m]` (`m in {3, 4, 6}`).

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : t -> bool
```

`isIrreducible g` returns `true` iff `g` acts irreducibly on its essential space.

### <a name="val-iswellgenerated"></a>`isWellGenerated`

```sml
val isWellGenerated : t -> bool
```

`isWellGenerated g` returns `true` iff `g` can be generated by `rank g` pseudo-reflections.

**Equivalents** Magma V2.30 `IsWellGenerated`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns the exact group order `|g| = prod fundamentalDegrees g`.

### <a name="val-conductor"></a>`conductor`

```sml
val conductor : t -> int
```

`conductor g` returns the minimal cyclotomic conductor `m` containing all matrix entries of `g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> cyc_val MatCtx.mat list
```

`generators g` returns the generating pseudo-reflection matrices of `g`.

### <a name="val-generatingreflections"></a>`generatingReflections`

```sml
val generatingReflections : t -> pseudo_reflection list
```

`generatingReflections g` returns the generating [`pseudo_reflection`](#type-pseudo_reflection) descriptors of `g`.

### <a name="val-roots"></a>`roots`

```sml
val roots : t -> cyc_val MatCtx.mat
```

`roots g` returns the root row matrix of the generating pseudo-reflections of `g`.

**Equivalents** Magma V2.30 `Roots`.

### <a name="val-coroots"></a>`coroots`

```sml
val coroots : t -> cyc_val MatCtx.mat
```

`coroots g` returns the coroot row matrix of the generating pseudo-reflections of `g`.

**Equivalents** Magma V2.30 `Coroots`.

### <a name="val-numreflections"></a>`numReflections`

```sml
val numReflections : t -> int
```

`numReflections g` returns the exact number of pseudo-reflections `N = sum (d_i - 1)` in `g`.

### <a name="val-numhyperplanes"></a>`numHyperplanes`

```sml
val numHyperplanes : t -> int
```

`numHyperplanes g` returns the exact number of reflecting hyperplanes `N^* = sum (d_i^* + 1)` of `g`.

### <a name="val-fundamentaldegrees"></a>`fundamentalDegrees`

```sml
val fundamentalDegrees : t -> int list
```

`fundamentalDegrees g` returns the sorted Shephard-Todd / Steinberg invariant degrees `[d_1, ..., d_r]`.

**Equivalents** Magma V2.30 `BasicDegrees`.

### <a name="val-fundamentalcodegrees"></a>`fundamentalCodegrees`

```sml
val fundamentalCodegrees : t -> int list
```

`fundamentalCodegrees g` returns the sorted Orlik-Solomon / Lehrer-Michel codegrees `[d_1^*, ..., d_r^*]`.

**Equivalents** Magma V2.30 `BasicCodegrees`.

### <a name="val-steinbergpoincarepoly"></a>`steinbergPoincarePoly`

```sml
val steinbergPoincarePoly : t -> IntPoly.t
```

`steinbergPoincarePoly g` returns the invariant degree polynomial `prod_{i=1}^r (1 + (d_i - 1) * t)` in `Z[t]`.

### <a name="val-makepseudoreflection"></a>`makePseudoReflection`

```sml
val makePseudoReflection : cyc_val vector * cyc_val vector * int -> pseudo_reflection
```

`makePseudoReflection (root, coroot, order)` builds the pseudo-reflection matrix of order `order` from `(root, coroot)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `order < 2` or lengths disagree.

**Equivalents** Magma V2.30 `PseudoReflection`.

### <a name="val-ispseudoreflection"></a>`isPseudoReflection`

```sml
val isPseudoReflection : cyc_val MatCtx.mat -> pseudo_reflection option
```

`isPseudoReflection mat` tests whether `mat` is a finite-order pseudo-reflection and extracts its descriptor.

### <a name="val-pseudoreflections"></a>`pseudoReflections`

```sml
val pseudoReflections :
    budget -> t -> (pseudo_reflection list, pseudo_reflection list) MathError.decision
```

`pseudoReflections bdg g` enumerates all pseudo-reflections in `g` within `#maxWeylOrder bdg`.

**Equivalents** Magma V2.30 `Reflections`.

### <a name="val-elements"></a>`elements`

```sml
val elements :
    budget -> t -> (cyc_val MatCtx.mat list, cyc_val MatCtx.mat list) MathError.decision
```

`elements bdg g` enumerates all matrix elements of `g` within `#maxWeylOrder bdg`.

### <a name="val-toalgclosurematrices"></a>`toAlgClosureMatrices`

```sml
val toAlgClosureMatrices :
    t -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt MatCtx.mat list
```

`toAlgClosureMatrices g` embeds `generators g` into an exact `Rational.t AlgClosure.closure`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> cyc_val MatCtx.mat RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) over cyclotomic matrices.

---

<sub>Generated by runedoc from lib/math/lie/reflection\_group\_sig.sml; do not edit.</sub>
