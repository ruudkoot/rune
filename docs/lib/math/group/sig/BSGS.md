# signature BSGS

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **BSGS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/group/bsgs\_sig.sml](../../../../../lib/math/group/bsgs_sig.sml) |

## Synopsis

```sml
signature BSGS
structure Bsgs :> BSGS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bsgs`](../str/Bsgs.md) | Base and Strong Generating Set (BSGS) engine (`H65`) for finite right-action permutation groups on `{1, ..., n}` with deterministic Schreier-Sims, randomized Schreier-Sims with shallow Schreier trees, exact Sims verification, conjugation + cyclic base-swap base change, exact sifting, and uniform random sampling. | [lib/math/group/bsgs.sml](../../../../../lib/math/group/bsgs.sml) |

Base and Strong Generating Set (BSGS) engine (`H65`) for finite right-action
permutation groups on `{1, ..., n}`.

Provides deterministic Schreier-Sims, randomized Schreier-Sims with shallow
Schreier trees, exact Sims verification ([`simsVerify`](#val-simsverify)), base change,
sifting, exact transversal lookup, and uniform random element sampling.

**Equivalents** Magma V2.30 [`BSGS`](BSGS.md), `RandomSchreier`, `Verify`, `Base`,
`StrongGenerators`, `BasicOrbitLengths`, `ChangeBase`, [`Random`](../../../random/str/Random.md); GAP 4.12.1
`StabChain`, `StabChainOp`, `BaseOfGroup`, `SiftedPermutation`.

## Contents

[Types](#types) &middot;
[Construction and verification](#construction-and-verification) &middot;
[Inspection, sifting, and transversals](#inspection-sifting-and-transversals) &middot;
[Base change, stabilizers, and enumeration](#base-change-stabilizers-and-enumeration)

## Interface

<pre>
signature BSGS =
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
  type <a href="#type-t">t</a>
  type <a href="#type-random_opts">random_opts</a> = {
    <a href="#fld-random_opts.degree">degree</a> : int,
    <a href="#fld-random_opts.gens">gens</a> : Perm.t list,
    <a href="#fld-random_opts.knownorderopt">knownOrderOpt</a> : IntInf.int option,
    <a href="#fld-random_opts.basehint">baseHint</a> : int list
  }
  type <a href="#type-sift_result">sift_result</a> = {
    <a href="#fld-sift_result.remainder">remainder</a> : Perm.t,
    <a href="#fld-sift_result.word">word</a> : Perm.t list
  }
  val <a href="#val-trivial">trivial</a> : int -&gt; t
  val <a href="#val-schreiersims">schreierSims</a> : budget -&gt; int * Perm.t list -&gt; t
  val <a href="#val-randomschreiersims">randomSchreierSims</a> :
      budget -&gt; MathError.rand_mode -&gt; random_opts -&gt; Random.gen
      -&gt; t MathError.verified * Random.gen
  val <a href="#val-simsverify">simsVerify</a> : budget -&gt; t -&gt; bool
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-base">base</a> : t -&gt; int list
  val <a href="#val-stronggens">strongGens</a> : t -&gt; Perm.t list
  val <a href="#val-basicorbitsizes">basicOrbitSizes</a> : t -&gt; int list
  val <a href="#val-basicorbit">basicOrbit</a> : t * int -&gt; int list
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-sift">sift</a> : t * Perm.t -&gt; sift_result
  val <a href="#val-member">member</a> : t * Perm.t -&gt; bool
  val <a href="#val-transversal">transversal</a> : t * int -&gt; (int * Perm.t) list
  val <a href="#val-cosetrep">cosetRep</a> : t * int * int -&gt; Perm.t option
  val <a href="#val-changebase">changeBase</a> : budget -&gt; t * int list -&gt; t
  val <a href="#val-conjugatebase">conjugateBase</a> : t * Perm.t -&gt; t
  val <a href="#val-stabilizer">stabilizer</a> : budget -&gt; t * int -&gt; t
  val <a href="#val-reducestronggens">reduceStrongGens</a> : t -&gt; t
  val <a href="#val-randomelement">randomElement</a> : t * Random.gen -&gt; Perm.t * Random.gen
  val <a href="#val-elements">elements</a> : budget -&gt; t -&gt; Perm.t list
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

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable Base and Strong Generating Set with shallow Schreier trees.

### <a name="type-random_opts"></a>`random_opts`

```sml
type random_opts = {
  degree : int,
  gens : Perm.t list,
  knownOrderOpt : IntInf.int option,
  baseHint : int list
}
```

Options for randomized Schreier-Sims construction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-random_opts.degree"></a>`degree` | `int` |  |
| <a name="fld-random_opts.gens"></a>`gens` | `Perm.t list` |  |
| <a name="fld-random_opts.knownorderopt"></a>`knownOrderOpt` | `IntInf.int option` |  |
| <a name="fld-random_opts.basehint"></a>`baseHint` | `int list` |  |

### <a name="type-sift_result"></a>`sift_result`

```sml
type sift_result = {
  remainder : Perm.t,
  word : Perm.t list
}
```

Result of sifting a permutation through a BSGS stabilizer chain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sift_result.remainder"></a>`remainder` | `Perm.t` | Residual permutation (`isIdentity` iff element lies in the group). |
| <a name="fld-sift_result.word"></a>`word` | `Perm.t list` | Transversal factor list multiplying to `x * remainder^-1`. |

## Construction and verification

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : int -> t
```

`trivial n` returns the trivial BSGS on `{1, ..., n}` (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-schreiersims"></a>`schreierSims`

```sml
val schreierSims : budget -> int * Perm.t list -> t
```

`schreierSims bdg (n, gens)` builds an unconditionally proved BSGS via deterministic Schreier-Sims.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid degree or generators.

**Equivalents** Magma V2.30 [`BSGS`](BSGS.md), `SchreierSims`.

### <a name="val-randomschreiersims"></a>`randomSchreierSims`

```sml
val randomSchreierSims :
    budget -> MathError.rand_mode -> random_opts -> Random.gen
    -> t MathError.verified * Random.gen
```

`randomSchreierSims bdg mode opts rng` builds a BSGS via randomized Schreier-Sims.

Under [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas) (default), runs exact [`simsVerify`](#val-simsverify) (or matches `knownOrderOpt`) and
returns [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven). Under [`MathError.MonteCarlo`](../../algebra/sig/MATH_ERROR.md#con-montecarlo), returns [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable).

**Equivalents** Magma V2.30 `RandomSchreier`, `Verify`.

### <a name="val-simsverify"></a>`simsVerify`

```sml
val simsVerify : budget -> t -> bool
```

`simsVerify bdg bsgs` performs exact Sims verification confirming that `bsgs` generates the full group.

**Equivalents** Magma V2.30 `Verify`.

## Inspection, sifting, and transversals

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree bsgs` returns the permutation degree `n`.

### <a name="val-base"></a>`base`

```sml
val base : t -> int list
```

`base bsgs` returns the ordered list of base points `[b_1, ..., b_k]` in `1..n`.

**Equivalents** Magma V2.30 `Base`.

### <a name="val-stronggens"></a>`strongGens`

```sml
val strongGens : t -> Perm.t list
```

`strongGens bsgs` returns the strong generating set of `bsgs`.

**Equivalents** Magma V2.30 `StrongGenerators`.

### <a name="val-basicorbitsizes"></a>`basicOrbitSizes`

```sml
val basicOrbitSizes : t -> int list
```

`basicOrbitSizes bsgs` returns the orbit sizes `[|Delta_1|, ..., |Delta_k|]` along the chain.

**Equivalents** Magma V2.30 `BasicOrbitLengths`.

### <a name="val-basicorbit"></a>`basicOrbit`

```sml
val basicOrbit : t * int -> int list
```

`basicOrbit (bsgs, level)` returns the basic orbit at 0-based stabilizer chain index `level`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level` is out of range.

**Equivalents** Magma V2.30 `BasicOrbit`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order bsgs` returns the exact product of basic orbit sizes.

### <a name="val-sift"></a>`sift`

```sml
val sift : t * Perm.t -> sift_result
```

`sift (bsgs, p)` sifts `p` through the stabilizer chain of `bsgs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Perm.degree p <> degree bsgs`.

### <a name="val-member"></a>`member`

```sml
val member : t * Perm.t -> bool
```

`member (bsgs, p)` returns `true` iff `p` sifts to the identity in `bsgs`.

### <a name="val-transversal"></a>`transversal`

```sml
val transversal : t * int -> (int * Perm.t) list
```

`transversal (bsgs, level)` returns all `(point, cosetRep)` pairs at 0-based chain `level`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level` is out of range.

### <a name="val-cosetrep"></a>`cosetRep`

```sml
val cosetRep : t * int * int -> Perm.t option
```

`cosetRep (bsgs, level, pt)` returns `SOME u` sending base point `level` to `pt`, or `NONE`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `level` is out of range.

## Base change, stabilizers, and enumeration

### <a name="val-changebase"></a>`changeBase`

```sml
val changeBase : budget -> t * int list -> t
```

`changeBase bdg (bsgs, newBase)` returns an equivalent BSGS starting with prefix `newBase`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `newBase` contains out-of-range or duplicate points.

**Equivalents** Magma V2.30 `ChangeBase`.

### <a name="val-conjugatebase"></a>`conjugateBase`

```sml
val conjugateBase : t * Perm.t -> t
```

`conjugateBase (bsgs, g)` conjugates `bsgs` by `g` (yielding `g^-1 * G * g` on base `base^g`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Perm.degree g <> degree bsgs`.

### <a name="val-stabilizer"></a>`stabilizer`

```sml
val stabilizer : budget -> t * int -> t
```

`stabilizer bdg (bsgs, pt)` returns a BSGS for the point stabilizer `G_pt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` is outside `1..degree bsgs`.

### <a name="val-reducestronggens"></a>`reduceStrongGens`

```sml
val reduceStrongGens : t -> t
```

`reduceStrongGens bsgs` removes redundant strong generators while preserving the stabilizer chain.

### <a name="val-randomelement"></a>`randomElement`

```sml
val randomElement : t * Random.gen -> Perm.t * Random.gen
```

`randomElement (bsgs, rng)` draws an exact uniformly distributed element of `bsgs`.

**Equivalents** Magma V2.30 [`Random`](../../../random/str/Random.md).

### <a name="val-elements"></a>`elements`

```sml
val elements : budget -> t -> Perm.t list
```

`elements bdg bsgs` materializes all elements of `bsgs` up to `#maxCosets bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `order bsgs` exceeds `#maxCosets bdg`.

---

<sub>Generated by runedoc from lib/math/group/bsgs\_sig.sml; do not edit.</sub>
