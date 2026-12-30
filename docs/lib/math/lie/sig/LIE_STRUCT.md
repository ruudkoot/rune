# signature LIE_STRUCT

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; **LIE_STRUCT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/lie/lie\_struct\_sig.sml](../../../../../lib/math/lie/lie_struct_sig.sml) |

## Synopsis

```sml
signature LIE_STRUCT
structure LieStruct :> LIE_STRUCT where type cartan_name = Cartan.cartan_name and type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LieStruct`](../str/LieStruct.md) | de Graaf structure theory of finite-dimensional Lie algebras (`H110`): Jacobi validation, derived/central series, Killing form, solvable radical, nilradical, Cartan subalgebras, root space decomposition, Chevalley bases, Levi decomposition, semisimple/reductive classification, Jordan-Chevalley decomposition, Jacobson-Morozov `sl_2`\-triples, weighted Dynkin diagrams, and Dynkin-Kostant / Bala-Carter nilpotent orbits. | [lib/math/lie/lie\_struct.sml](../../../../../lib/math/lie/lie_struct.sml) |

de Graaf structure theory of finite-dimensional Lie algebras (`H110`):
series, radicals, Killing form, Cartan subalgebras, root spaces, Chevalley
bases, Levi decomposition, classification, and nilpotent orbits.

Implements the core algorithms of W. A. de Graaf's \*Lie Algebras: Theory and
Algorithms\* over arbitrary exact fields `'k RingCtx.field_ctx`, including
Dynkin-Kostant / Bala-Carter nilpotent orbit classification.

**Equivalents** Magma V2.30 `H110` (`Lie Algebras`), `IsLieAlgebra`,
`DerivedSeries`, `LowerCentralSeries`, `UpperCentralSeries`,
`SolvableRadical`, `Nilradical`, `KillingMatrix`, `IsSemisimple`,
`IsReductive`, `IsSolvable`, `IsNilpotent`, `CartanSubalgebra`,
`RootSpaceDecomposition`, `ChevalleyBasis`, `LeviDecomposition`,
`SemisimpleType`, `ReductiveType`, `NilpotentOrbits`, `SL2Triple`; GAP
4\.12.1 `SLA`.

## Contents

[Types](#types) &middot;
[Jacobi check, series, radicals, and Killing form](#jacobi-check-series-radicals-and-killing-form) &middot;
[Cartan subalgebras, root spaces, Levi, Chevalley, and nilpotent orbits](#cartan-subalgebras-root-spaces-levi-chevalley-and-nilpotent-orbits)

## Interface

<pre>
signature LIE_STRUCT =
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
  type <a href="#type-cartan_name">cartan_name</a>
  type <a href="#type-root_datum">root_datum</a>
  type 'k <a href="#type-lie_alg">lie_alg</a>
  type 'k <a href="#type-elt">elt</a> = 'k vector
  type 'k <a href="#type-root_space">root_space</a> = {
    <a href="#fld-root_space.root">root</a> : 'k vector,
    <a href="#fld-root_space.basis">basis</a> : 'k elt list
  }
  type 'k <a href="#type-root_decomp">root_decomp</a> = {
    <a href="#fld-root_decomp.cartanbasis">cartanBasis</a> : 'k elt list,
    <a href="#fld-root_decomp.rootspaces">rootSpaces</a> : 'k root_space list,
    <a href="#fld-root_decomp.issplit">isSplit</a> : bool
  }
  type 'k <a href="#type-chevalley_basis">chevalley_basis</a> = {
    <a href="#fld-chevalley_basis.posrootvecs">posRootVecs</a> : 'k elt vector,
    <a href="#fld-chevalley_basis.negrootvecs">negRootVecs</a> : 'k elt vector,
    <a href="#fld-chevalley_basis.cartanvecs">cartanVecs</a> : 'k elt vector,
    <a href="#fld-chevalley_basis.rootdatum">rootDatum</a> : root_datum
  }
  type 'k <a href="#type-levi_decomp">levi_decomp</a> = {
    <a href="#fld-levi_decomp.radicalbasis">radicalBasis</a> : 'k MatCtx.mat,
    <a href="#fld-levi_decomp.levibasis">leviBasis</a> : 'k MatCtx.mat,
    <a href="#fld-levi_decomp.levisubalg">leviSubalg</a> : 'k lie_alg,
    <a href="#fld-levi_decomp.radicalsubalg">radicalSubalg</a> : 'k lie_alg
  }
  type 'k <a href="#type-sl2_triple">sl2_triple</a> = {
    <a href="#fld-sl2_triple.e">e</a> : 'k elt,
    <a href="#fld-sl2_triple.h">h</a> : 'k elt,
    <a href="#fld-sl2_triple.f">f</a> : 'k elt
  }
  type 'k <a href="#type-nilpotent_orbit">nilpotent_orbit</a> = {
    <a href="#fld-nilpotent_orbit.weighteddynkin">weightedDynkin</a> : int vector,
    <a href="#fld-nilpotent_orbit.balacarterlabel">balaCarterLabel</a> : string,
    <a href="#fld-nilpotent_orbit.triple">triple</a> : 'k sl2_triple,
    <a href="#fld-nilpotent_orbit.orbitdim">orbitDim</a> : int,
    <a href="#fld-nilpotent_orbit.partitionopt">partitionOpt</a> : int list option
  }
  val <a href="#val-isliealgebra">isLieAlgebra</a> : 'k RingCtx.field_ctx * 'k vector vector vector -&gt; bool
  val <a href="#val-derivedseries">derivedSeries</a> : 'k lie_alg -&gt; 'k VecSpace.t list
  val <a href="#val-lowercentralseries">lowerCentralSeries</a> : 'k lie_alg -&gt; 'k VecSpace.t list
  val <a href="#val-uppercentralseries">upperCentralSeries</a> : 'k lie_alg -&gt; 'k VecSpace.t list
  val <a href="#val-isabelian">isAbelian</a> : 'k lie_alg -&gt; bool
  val <a href="#val-issolvable">isSolvable</a> : 'k lie_alg -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : 'k lie_alg -&gt; bool
  val <a href="#val-solvableradical">solvableRadical</a> : 'k lie_alg -&gt; 'k VecSpace.t
  val <a href="#val-nilradical">nilradical</a> : 'k lie_alg -&gt; 'k VecSpace.t
  val <a href="#val-killingform">killingForm</a> : 'k lie_alg -&gt; 'k MatCtx.mat
  val <a href="#val-killingeval">killingEval</a> : 'k lie_alg * 'k elt * 'k elt -&gt; 'k
  val <a href="#val-issemisimple">isSemisimple</a> : 'k lie_alg -&gt; bool
  val <a href="#val-isreductive">isReductive</a> : 'k lie_alg -&gt; bool
  val <a href="#val-issimple">isSimple</a> : 'k lie_alg -&gt; bool
  val <a href="#val-cartansubalgebra">cartanSubalgebra</a> : budget -&gt; Random.gen * 'k lie_alg -&gt; 'k VecSpace.t * Random.gen
  val <a href="#val-cartansubalgebradet">cartanSubalgebraDet</a> : budget -&gt; 'k lie_alg -&gt; 'k VecSpace.t
  val <a href="#val-issplitcartan">isSplitCartan</a> : 'k lie_alg * 'k VecSpace.t -&gt; bool
  val <a href="#val-rootspacedecomposition">rootSpaceDecomposition</a> : budget -&gt; 'k lie_alg * 'k VecSpace.t -&gt; 'k root_decomp
  val <a href="#val-directsumdecomposition">directSumDecomposition</a> : budget -&gt; 'k lie_alg -&gt; 'k lie_alg list
  val <a href="#val-levidecomposition">leviDecomposition</a> : budget -&gt; 'k lie_alg -&gt; 'k levi_decomp
  val <a href="#val-semisimpletype">semisimpleType</a> : budget -&gt; 'k lie_alg -&gt; cartan_name
  val <a href="#val-reductivetype">reductiveType</a> :
      budget -&gt; 'k lie_alg -&gt; {<a href="#fld-reductivetype.semisimple">semisimple</a> : cartan_name, <a href="#fld-reductivetype.toraldim">toralDim</a> : int, <a href="#fld-reductivetype.rootdatumopt">rootDatumOpt</a> : root_datum option}
  val <a href="#val-chevalleybasis">chevalleyBasis</a> : budget -&gt; 'k lie_alg * 'k VecSpace.t -&gt; 'k chevalley_basis
  val <a href="#val-jordandecomposition">jordanDecomposition</a> : 'k lie_alg * 'k elt -&gt; {<a href="#fld-jordandecomposition.semisimple">semisimple</a> : 'k elt, <a href="#fld-jordandecomposition.nilpotent">nilpotent</a> : 'k elt}
  val <a href="#val-sl2triple">sl2Triple</a> : budget -&gt; 'k lie_alg * 'k elt -&gt; 'k sl2_triple
  val <a href="#val-weighteddynkindiagram">weightedDynkinDiagram</a> : budget -&gt; 'k lie_alg * 'k elt -&gt; int vector
  val <a href="#val-nilpotentorbits">nilpotentOrbits</a> : budget -&gt; 'k lie_alg -&gt; 'k nilpotent_orbit list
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

### <a name="type-cartan_name"></a>`cartan_name`

```sml
type cartan_name
```

Canonical Cartan name handle ([`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name), refined via `where type`).

### <a name="type-root_datum"></a>`root_datum`

```sml
type root_datum
```

Root datum handle ([`ROOT_DATUM.t`](../sig/ROOT_DATUM.md#type-t), refined via `where type`).

### <a name="type-lie_alg"></a>`lie_alg`

```sml
type 'k lie_alg
```

Lie algebra handle ([`LIE_ALG.t`](../sig/LIE_ALG.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type 'k elt = 'k vector
```

Lie algebra element row coordinate vector.

### <a name="type-root_space"></a>`root_space`

```sml
type 'k root_space = {
  root : 'k vector,
  basis : 'k elt list
}
```

Single nonzero root space `g_alpha` paired with its weight functional `alpha` on the Cartan basis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_space.root"></a>`root` | `'k vector` |  |
| <a name="fld-root_space.basis"></a>`basis` | `'k elt list` |  |

### <a name="type-root_decomp"></a>`root_decomp`

```sml
type 'k root_decomp = {
  cartanBasis : 'k elt list,
  rootSpaces : 'k root_space list,
  isSplit : bool
}
```

Complete Cartan root-space decomposition `g = H (+) (+) g_alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-root_decomp.cartanbasis"></a>`cartanBasis` | `'k elt list` |  |
| <a name="fld-root_decomp.rootspaces"></a>`rootSpaces` | `'k root_space list` |  |
| <a name="fld-root_decomp.issplit"></a>`isSplit` | `bool` |  |

### <a name="type-chevalley_basis"></a>`chevalley_basis`

```sml
type 'k chevalley_basis = {
  posRootVecs : 'k elt vector,
  negRootVecs : 'k elt vector,
  cartanVecs : 'k elt vector,
  rootDatum : root_datum
}
```

Canonical Chevalley basis `{x_alpha, y_alpha, h_i}` of a split semisimple or reductive Lie algebra.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chevalley_basis.posrootvecs"></a>`posRootVecs` | `'k elt vector` |  |
| <a name="fld-chevalley_basis.negrootvecs"></a>`negRootVecs` | `'k elt vector` |  |
| <a name="fld-chevalley_basis.cartanvecs"></a>`cartanVecs` | `'k elt vector` |  |
| <a name="fld-chevalley_basis.rootdatum"></a>`rootDatum` | `root_datum` |  |

### <a name="type-levi_decomp"></a>`levi_decomp`

```sml
type 'k levi_decomp = {
  radicalBasis : 'k MatCtx.mat,
  leviBasis : 'k MatCtx.mat,
  leviSubalg : 'k lie_alg,
  radicalSubalg : 'k lie_alg
}
```

Levi decomposition `L = S (+) Rad(L)` with semisimple Levi factor `S` and solvable radical `Rad(L)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-levi_decomp.radicalbasis"></a>`radicalBasis` | `'k MatCtx.mat` |  |
| <a name="fld-levi_decomp.levibasis"></a>`leviBasis` | `'k MatCtx.mat` |  |
| <a name="fld-levi_decomp.levisubalg"></a>`leviSubalg` | `'k lie_alg` |  |
| <a name="fld-levi_decomp.radicalsubalg"></a>`radicalSubalg` | `'k lie_alg` |  |

### <a name="type-sl2_triple"></a>`sl2_triple`

```sml
type 'k sl2_triple = {
  e : 'k elt,
  h : 'k elt,
  f : 'k elt
}
```

Jacobson-Morozov `sl_2`\-triple `{e, h, f}` satisfying `[h, e] = 2e`, `[h, f] = -2f`, `[e, f] = h`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sl2_triple.e"></a>`e` | `'k elt` |  |
| <a name="fld-sl2_triple.h"></a>`h` | `'k elt` |  |
| <a name="fld-sl2_triple.f"></a>`f` | `'k elt` |  |

### <a name="type-nilpotent_orbit"></a>`nilpotent_orbit`

```sml
type 'k nilpotent_orbit = {
  weightedDynkin : int vector,
  balaCarterLabel : string,
  triple : 'k sl2_triple,
  orbitDim : int,
  partitionOpt : int list option
}
```

Dynkin-Kostant / Bala-Carter nilpotent orbit representative of a semisimple Lie algebra.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nilpotent_orbit.weighteddynkin"></a>`weightedDynkin` | `int vector` | Weighted Dynkin diagram labels in `{0, 1, 2}` on simple roots. |
| <a name="fld-nilpotent_orbit.balacarterlabel"></a>`balaCarterLabel` | `string` | Standard Bala-Carter classification label (e.g. `"A2"`, `"A2+A1"`). |
| <a name="fld-nilpotent_orbit.triple"></a>`triple` | `'k sl2_triple` | Representative Jacobson-Morozov `sl_2`\-triple `{e, h, f}`. |
| <a name="fld-nilpotent_orbit.orbitdim"></a>`orbitDim` | `int` | Dimension of the adjoint nilpotent orbit `G . e`. |
| <a name="fld-nilpotent_orbit.partitionopt"></a>`partitionOpt` | `int list option` | Jordan partition for classical types `A_n`, `B_n`, `C_n`, `D_n`. |

## Jacobi check, series, radicals, and Killing form

### <a name="val-isliealgebra"></a>`isLieAlgebra`

```sml
val isLieAlgebra : 'k RingCtx.field_ctx * 'k vector vector vector -> bool
```

`isLieAlgebra (ctx, table)` checks exact skew-symmetry (`table[i][i] = 0`, `table[i][j] = -table[j][i]`) and the Jacobi identity.

**Equivalents** Magma V2.30 `IsLieAlgebra`.

### <a name="val-derivedseries"></a>`derivedSeries`

```sml
val derivedSeries : 'k lie_alg -> 'k VecSpace.t list
```

`derivedSeries l` computes `L^(0) = L, L^(k+1) = [L^(k), L^(k)]` until stabilization.

**Equivalents** Magma V2.30 `DerivedSeries`.

### <a name="val-lowercentralseries"></a>`lowerCentralSeries`

```sml
val lowerCentralSeries : 'k lie_alg -> 'k VecSpace.t list
```

`lowerCentralSeries l` computes `L^0 = L, L^{k+1} = [L, L^k]` until stabilization.

**Equivalents** Magma V2.30 `LowerCentralSeries`.

### <a name="val-uppercentralseries"></a>`upperCentralSeries`

```sml
val upperCentralSeries : 'k lie_alg -> 'k VecSpace.t list
```

`upperCentralSeries l` computes `Z_0 = 0, Z_{k+1}/Z_k = Z(L/Z_k)` until stabilization.

**Equivalents** Magma V2.30 `UpperCentralSeries`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : 'k lie_alg -> bool
```

`isAbelian l` returns `true` iff `[l, l] = 0`.

### <a name="val-issolvable"></a>`isSolvable`

```sml
val isSolvable : 'k lie_alg -> bool
```

`isSolvable l` returns `true` iff the derived series of `l` terminates at `0`.

**Equivalents** Magma V2.30 `IsSolvable`.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : 'k lie_alg -> bool
```

`isNilpotent l` returns `true` iff the lower central series of `l` terminates at `0`.

**Equivalents** Magma V2.30 `IsNilpotent`.

### <a name="val-solvableradical"></a>`solvableRadical`

```sml
val solvableRadical : 'k lie_alg -> 'k VecSpace.t
```

`solvableRadical l` computes the unique maximal solvable ideal `Rad(l)`.

**Equivalents** Magma V2.30 `SolvableRadical`.

### <a name="val-nilradical"></a>`nilradical`

```sml
val nilradical : 'k lie_alg -> 'k VecSpace.t
```

`nilradical l` computes the unique maximal nilpotent ideal `Nil(l)`.

**Equivalents** Magma V2.30 `Nilradical`.

### <a name="val-killingform"></a>`killingForm`

```sml
val killingForm : 'k lie_alg -> 'k MatCtx.mat
```

`killingForm l` returns the symmetric Killing Gram matrix `K_{ij} = tr(ad(e_i) * ad(e_j))`.

**Equivalents** Magma V2.30 `KillingMatrix`.

### <a name="val-killingeval"></a>`killingEval`

```sml
val killingEval : 'k lie_alg * 'k elt * 'k elt -> 'k
```

`killingEval (l, x, y)` evaluates the Killing form `kappa(x, y) = tr(ad(x) * ad(y))`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : 'k lie_alg -> bool
```

`isSemisimple l` decides whether `l` is semisimple (non-degenerate Killing form in char 0, trivial solvable radical in general).

**Equivalents** Magma V2.30 `IsSemisimple`.

### <a name="val-isreductive"></a>`isReductive`

```sml
val isReductive : 'k lie_alg -> bool
```

`isReductive l` decides whether `Rad(l) = Z(l)` and `l / Z(l)` is semisimple.

**Equivalents** Magma V2.30 `IsReductive`.

### <a name="val-issimple"></a>`isSimple`

```sml
val isSimple : 'k lie_alg -> bool
```

`isSimple l` decides whether `l` is non-abelian with no proper nonzero ideals.

## Cartan subalgebras, root spaces, Levi, Chevalley, and nilpotent orbits

### <a name="val-cartansubalgebra"></a>`cartanSubalgebra`

```sml
val cartanSubalgebra : budget -> Random.gen * 'k lie_alg -> 'k VecSpace.t * Random.gen
```

`cartanSubalgebra bdg (rng, l)` finds a Cartan subalgebra of `l` via regular-element search, threading `rng` explicitly.

**Equivalents** Magma V2.30 `CartanSubalgebra`.

### <a name="val-cartansubalgebradet"></a>`cartanSubalgebraDet`

```sml
val cartanSubalgebraDet : budget -> 'k lie_alg -> 'k VecSpace.t
```

`cartanSubalgebraDet bdg l` deterministically computes a Cartan subalgebra over infinite or sufficiently large fields.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if the base field is too small for deterministic regular-element search.

### <a name="val-issplitcartan"></a>`isSplitCartan`

```sml
val isSplitCartan : 'k lie_alg * 'k VecSpace.t -> bool
```

`isSplitCartan (l, h)` returns `true` iff every element of Cartan subalgebra `h` acts with all eigenvalues in the base field.

### <a name="val-rootspacedecomposition"></a>`rootSpaceDecomposition`

```sml
val rootSpaceDecomposition : budget -> 'k lie_alg * 'k VecSpace.t -> 'k root_decomp
```

`rootSpaceDecomposition bdg (l, h)` decomposes `l` into simultaneous eigenspaces under split Cartan subalgebra `h`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` is not a split Cartan subalgebra of `l`.

**Equivalents** Magma V2.30 `RootSpaceDecomposition`.

### <a name="val-directsumdecomposition"></a>`directSumDecomposition`

```sml
val directSumDecomposition : budget -> 'k lie_alg -> 'k lie_alg list
```

`directSumDecomposition bdg l` decomposes semisimple or reductive `l` into simple and 1-dimensional toral ideals.

### <a name="val-levidecomposition"></a>`leviDecomposition`

```sml
val leviDecomposition : budget -> 'k lie_alg -> 'k levi_decomp
```

`leviDecomposition bdg l` computes a Levi subalgebra `S` with `l = S (+) Rad(l)` (char 0 via de Graaf's algorithm).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if `l` has no Levi complement in prime characteristic.

**Equivalents** Magma V2.30 `LeviDecomposition`.

### <a name="val-semisimpletype"></a>`semisimpleType`

```sml
val semisimpleType : budget -> 'k lie_alg -> cartan_name
```

`semisimpleType bdg l` identifies the canonical [`CARTAN.cartan_name`](../sig/CARTAN.md#type-cartan_name) of split semisimple `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not semisimple or not split.

**Equivalents** Magma V2.30 `SemisimpleType`.

### <a name="val-reductivetype"></a>`reductiveType`

```sml
val reductiveType :
    budget -> 'k lie_alg -> {semisimple : cartan_name, toralDim : int, rootDatumOpt : root_datum option}
```

`reductiveType bdg l` identifies the semisimple Cartan name, central toral dimension, and optional root datum of reductive `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `l` is not reductive.

**Equivalents** Magma V2.30 `ReductiveType`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reductivetype.semisimple"></a>`semisimple` | `cartan_name` |  |
| <a name="fld-reductivetype.toraldim"></a>`toralDim` | `int` |  |
| <a name="fld-reductivetype.rootdatumopt"></a>`rootDatumOpt` | `root_datum option` |  |

### <a name="val-chevalleybasis"></a>`chevalleyBasis`

```sml
val chevalleyBasis : budget -> 'k lie_alg * 'k VecSpace.t -> 'k chevalley_basis
```

`chevalleyBasis bdg (l, h)` computes a canonical Chevalley basis `{x_alpha, y_alpha, h_i}` relative to split Cartan `h`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `l` is not split reductive or char `2`/`3` degenerates.

**Equivalents** Magma V2.30 `ChevalleyBasis`.

### <a name="val-jordandecomposition"></a>`jordanDecomposition`

```sml
val jordanDecomposition : 'k lie_alg * 'k elt -> {semisimple : 'k elt, nilpotent : 'k elt}
```

`jordanDecomposition (l, x)` computes the abstract Jordan-Chevalley decomposition `x = x_s + x_n` in char-0 semisimple `l`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `l` is not char-0 semisimple.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jordandecomposition.semisimple"></a>`semisimple` | `'k elt` |  |
| <a name="fld-jordandecomposition.nilpotent"></a>`nilpotent` | `'k elt` |  |

### <a name="val-sl2triple"></a>`sl2Triple`

```sml
val sl2Triple : budget -> 'k lie_alg * 'k elt -> 'k sl2_triple
```

`sl2Triple bdg (l, e)` completes nonzero nilpotent `e` in char-0 semisimple `l` to a Jacobson-Morozov `sl_2`\-triple `{e, h, f}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e` is zero or not ad-nilpotent.

**Equivalents** Magma V2.30 `SL2Triple`.

### <a name="val-weighteddynkindiagram"></a>`weightedDynkinDiagram`

```sml
val weightedDynkinDiagram : budget -> 'k lie_alg * 'k elt -> int vector
```

`weightedDynkinDiagram bdg (l, e)` computes the weighted Dynkin labels in `{0, 1, 2}` for nilpotent element `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e` is not ad-nilpotent or `l` is not split semisimple.

### <a name="val-nilpotentorbits"></a>`nilpotentOrbits`

```sml
val nilpotentOrbits : budget -> 'k lie_alg -> 'k nilpotent_orbit list
```

`nilpotentOrbits bdg l` classifies all nonzero nilpotent orbits of split char-0 semisimple `l` via Dynkin-Kostant / Bala-Carter theory.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget`.

**Equivalents** Magma V2.30 `NilpotentOrbits`.

---

<sub>Generated by runedoc from lib/math/lie/lie\_struct\_sig.sml; do not edit.</sub>
