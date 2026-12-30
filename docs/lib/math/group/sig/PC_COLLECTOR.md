# signature PC_COLLECTOR

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **PC_COLLECTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/group/pc\_collector\_sig.sml](../../../../../lib/math/group/pc_collector_sig.sml) |

## Synopsis

```sml
signature PC_COLLECTOR
structure PcCollector :> PC_COLLECTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PcCollector`](../str/PcCollector.md) | Collection-From-The-Left (CFTL) collector and consistency verifier for finite power-conjugate presentations (Magma V2.30 Chapter `H70`). | [lib/math/group/pc\_collector.sml](../../../../../lib/math/group/pc_collector.sml) |

Collection-From-The-Left (CFTL) collector and consistency verifier for
finite power-conjugate presentations (`H70`).

Represents elements as canonical exponent vectors `[e_0, ..., e_{n-1}]` with
`0 <= e_i < relOrders[i]`, supporting exact CFTL multiplication, inversion,
conjugation, commutator, element order, and Newman-Vaughan-Lee consistency
verification.

**Equivalents** Magma V2.30 `H70` (`Finite Soluble Groups`), `IsConsistent`,
`ElementToSequence`, `PCPrimes`; GAP 4.12.1 `SingleCollector`,
`CollectWord`, `IsConfluent`.

## Contents

[Types](#types) &middot;
[Construction and consistency verification](#construction-and-consistency-verification) &middot;
[Inspection](#inspection) &middot;
[Collection and element arithmetic](#collection-and-element-arithmetic)

## Interface

<pre>
signature PC_COLLECTOR =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-exp_vec">exp_vec</a> = int vector
  type <a href="#type-gen_power">gen_power</a> = int * int
  type <a href="#type-word">word</a> = gen_power list
  type <a href="#type-presentation">presentation</a> = {
    <a href="#fld-presentation.relorders">relOrders</a> : int vector,
    <a href="#fld-presentation.powers">powers</a> : word vector,
    <a href="#fld-presentation.conjugates">conjugates</a> : (int * int * word) list
  }
  type <a href="#type-t">t</a>
  val <a href="#val-init">init</a> : presentation -&gt; t
  val <a href="#val-isconsistent">isConsistent</a> : budget -&gt; t -&gt; bool
  val <a href="#val-numgens">numGens</a> : t -&gt; int
  val <a href="#val-relorders">relOrders</a> : t -&gt; int vector
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-identity">identity</a> : t -&gt; exp_vec
  val <a href="#val-generator">generator</a> : t * int -&gt; exp_vec
  val <a href="#val-collectword">collectWord</a> : budget -&gt; t * word -&gt; exp_vec
  val <a href="#val-mul">mul</a> : budget -&gt; t * exp_vec * exp_vec -&gt; exp_vec
  val <a href="#val-inv">inv</a> : budget -&gt; t * exp_vec -&gt; exp_vec
  val <a href="#val-pow">pow</a> : budget -&gt; t * exp_vec * IntInf.int -&gt; exp_vec
  val <a href="#val-conjugate">conjugate</a> : budget -&gt; t * exp_vec * exp_vec -&gt; exp_vec
  val <a href="#val-commutator">commutator</a> : budget -&gt; t * exp_vec * exp_vec -&gt; exp_vec
  val <a href="#val-depth">depth</a> : exp_vec -&gt; int
  val <a href="#val-leadingexp">leadingExp</a> : exp_vec -&gt; int
  val <a href="#val-elemorder">elemOrder</a> : budget -&gt; t * exp_vec -&gt; IntInf.int
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-exp_vec"></a>`exp_vec`

```sml
type exp_vec = int vector
```

Canonical exponent vector `[e_0, ..., e_{n-1}]` with `0 <= e_i < relOrders[i]`.

### <a name="type-gen_power"></a>`gen_power`

```sml
type gen_power = int * int
```

Generator power `(genIndex, exponent)` using 0-based `genIndex`.

### <a name="type-word"></a>`word`

```sml
type word = gen_power list
```

Uncollected syllable word in the PC generators.

### <a name="type-presentation"></a>`presentation`

```sml
type presentation = {
  relOrders : int vector,
  powers : word vector,
  conjugates : (int * int * word) list
}
```

Finite power-conjugate presentation specifying relative orders, power RHS, and conjugate RHS.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-presentation.relorders"></a>`relOrders` | `int vector` | Relative orders `p_i >= 2` (prime for refined PC series). |
| <a name="fld-presentation.powers"></a>`powers` | `word vector` | Tail words for `g_i^{p_i} = powers[i]` (generators `> i`). |
| <a name="fld-presentation.conjugates"></a>`conjugates` | `(int * int * word) list` | Relations `(j, i, w)` giving `g_i^-1 * g_j * g_i = w` (`i < j`). |

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled immutable CFTL collector table.

## Construction and consistency verification

### <a name="val-init"></a>`init`

```sml
val init : presentation -> t
```

`init pres` validates indices and compiles `pres` into a CFTL collector table.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any relative order is `< 2` or relation is not upper-triangular.

### <a name="val-isconsistent"></a>`isConsistent`

```sml
val isConsistent : budget -> t -> bool
```

`isConsistent bdg col` runs the complete Newman-Vaughan-Lee consistency checks on `col`.

**Equivalents** Magma V2.30 `IsConsistent`.

## Inspection

### <a name="val-numgens"></a>`numGens`

```sml
val numGens : t -> int
```

`numGens col` returns the number of PC generators `n`.

### <a name="val-relorders"></a>`relOrders`

```sml
val relOrders : t -> int vector
```

`relOrders col` returns the vector of relative orders `[p_0, ..., p_{n-1}]`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order col` returns the product of relative orders (exact group order when consistent).

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> exp_vec
```

`identity col` returns the all-zero canonical exponent vector.

### <a name="val-generator"></a>`generator`

```sml
val generator : t * int -> exp_vec
```

`generator (col, i)` returns the canonical exponent vector for 0-based generator `g_i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 0` or `i >= numGens col`.

## Collection and element arithmetic

### <a name="val-collectword"></a>`collectWord`

```sml
val collectWord : budget -> t * word -> exp_vec
```

`collectWord bdg (col, w)` reduces syllable word `w` to canonical exponent vector via CFTL.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid generator index or `Budget` on step overflow.

### <a name="val-mul"></a>`mul`

```sml
val mul : budget -> t * exp_vec * exp_vec -> exp_vec
```

`mul bdg (col, a, b)` collects `a * b` into canonical form.

### <a name="val-inv"></a>`inv`

```sml
val inv : budget -> t * exp_vec -> exp_vec
```

`inv bdg (col, a)` computes `a^-1` in canonical form.

### <a name="val-pow"></a>`pow`

```sml
val pow : budget -> t * exp_vec * IntInf.int -> exp_vec
```

`pow bdg (col, a, k)` computes `a^k` for signed integer `k`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : budget -> t * exp_vec * exp_vec -> exp_vec
```

`conjugate bdg (col, x, y)` computes `y^-1 * x * y`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : budget -> t * exp_vec * exp_vec -> exp_vec
```

`commutator bdg (col, x, y)` computes `x^-1 * y^-1 * x * y`.

### <a name="val-depth"></a>`depth`

```sml
val depth : exp_vec -> int
```

`depth v` returns the smallest index `i` with `v[i] <> 0`, or `Vector.length v` for identity.

### <a name="val-leadingexp"></a>`leadingExp`

```sml
val leadingExp : exp_vec -> int
```

`leadingExp v` returns the leading nonzero exponent of `v`, or `0` for identity.

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : budget -> t * exp_vec -> IntInf.int
```

`elemOrder bdg (col, a)` returns the exact multiplicative order of `a`.

---

<sub>Generated by runedoc from lib/math/group/pc\_collector\_sig.sml; do not edit.</sub>
