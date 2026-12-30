# signature SLP_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **SLP_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/group/slp\_group\_sig.sml](../../../../../lib/math/group/slp_group_sig.sml) |

## Synopsis

```sml
signature SLP_GROUP
structure SlpGroup :> SLP_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SlpGroup`](../str/SlpGroup.md) | Straight-line program (SLP) groups (`H85`) representing group elements as immutable DAGs of products, inverses, powers, conjugates, and commutators. | [lib/math/group/slp\_group.sml](../../../../../lib/math/group/slp_group.sml) |

Straight-line program (SLP) groups (`H85`) representing group elements as
immutable DAGs of products, inverses, powers, conjugates, and commutators.

Provides exact DAG construction, dead-code and common-subexpression
compression, evaluation into any [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx), SLP composition, and
homomorphisms for black-box and composition-tree constructive membership.

**Equivalents** Magma V2.30 `H85` (`Groups of Straight-Line Programs`),
`SLPGroup`, `Evaluate`, `Length`, `NumberOfGenerators`; GAP 4.12.1
`StraightLineProgram`, `ResultOfStraightLineProgram`.

## Contents

[Types](#types) &middot;
[Parent construction and inspection](#parent-construction-and-inspection) &middot;
[DAG algebra and compression](#dag-algebra-and-compression) &middot;
[Evaluation, word conversion, and homomorphisms](#evaluation-word-conversion-and-homomorphisms)

## Interface

<pre>
signature SLP_GROUP =
sig
  type <a href="#type-group">group</a>
  type <a href="#type-slp">slp</a>
  datatype <a href="#type-step">step</a> =
      <a href="#con-identity">Identity</a>
    | <a href="#con-gen">Gen</a> of int
    | <a href="#con-inv">Inv</a> of int
    | <a href="#con-mul">Mul</a> of int * int
    | <a href="#con-pow">Pow</a> of int * IntInf.int
    | <a href="#con-conj">Conj</a> of int * int
    | <a href="#con-comm">Comm</a> of int * int
  val <a href="#val-makegroup">makeGroup</a> : int -&gt; group
  val <a href="#val-rank">rank</a> : group -&gt; int
  val <a href="#val-identity">identity</a> : group -&gt; slp
  val <a href="#val-generator">generator</a> : group * int -&gt; slp
  val <a href="#val-generators">generators</a> : group -&gt; slp list
  val <a href="#val-fromsteps">fromSteps</a> : group * step vector * int -&gt; slp
  val <a href="#val-tosteps">toSteps</a> : slp -&gt; {<a href="#fld-tosteps.rank">rank</a> : int, <a href="#fld-tosteps.steps">steps</a> : step vector, <a href="#fld-tosteps.output">output</a> : int}
  val <a href="#val-slprank">slpRank</a> : slp -&gt; int
  val <a href="#val-length">length</a> : slp -&gt; int
  val <a href="#val-mul">mul</a> : slp * slp -&gt; slp
  val <a href="#val-inv">inv</a> : slp -&gt; slp
  val <a href="#val-pow">pow</a> : slp * IntInf.int -&gt; slp
  val <a href="#val-conjugate">conjugate</a> : slp * slp -&gt; slp
  val <a href="#val-commutator">commutator</a> : slp * slp -&gt; slp
  val <a href="#val-compose">compose</a> : slp * slp vector -&gt; slp
  val <a href="#val-compress">compress</a> : slp -&gt; slp
  val <a href="#val-evaluate">evaluate</a> : 'g RingCtx.group_ctx -&gt; slp * 'g vector -&gt; 'g
  val <a href="#val-evaluatemany">evaluateMany</a> : 'g RingCtx.group_ctx -&gt; slp vector * 'g vector -&gt; 'g vector
  val <a href="#val-fromword">fromWord</a> : group * int vector -&gt; slp
  val <a href="#val-towordopt">toWordOpt</a> : int -&gt; slp -&gt; int vector option
  val <a href="#val-homfromimages">homFromImages</a> : group * 'g RingCtx.group_ctx * 'g vector -&gt; (slp, 'g) MathMap.hom
end
</pre>

## Types

### <a name="type-group"></a>`group`

```sml
type group
```

Straight-line program parent group of fixed generator rank `n >= 0`.

### <a name="type-slp"></a>`slp`

```sml
type slp
```

Immutable DAG straight-line program element over its parent rank.

### <a name="type-step"></a>`step`

```sml
datatype step =
    Identity
  | Gen of int
  | Inv of int
  | Mul of int * int
  | Pow of int * IntInf.int
  | Conj of int * int
  | Comm of int * int
```

Single primitive instruction node in an SLP DAG (0-based node indices).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-identity"></a>`Identity` |  | Constant group identity element. |
| <a name="con-gen"></a>`Gen` | `int` | Input generator `i` (`0 <= i < rank`). |
| <a name="con-inv"></a>`Inv` | `int` | Inverse `node[a]^-1`. |
| <a name="con-mul"></a>`Mul` | `int * int` | Product `node[a] * node[b]`. |
| <a name="con-pow"></a>`Pow` | `int * IntInf.int` | Integer power `node[a]^k`. |
| <a name="con-conj"></a>`Conj` | `int * int` | Right-action conjugate `node[b]^-1 * node[a] * node[b]`. |
| <a name="con-comm"></a>`Comm` | `int * int` | Right-action commutator `[node[a], node[b]]`. |

## Parent construction and inspection

### <a name="val-makegroup"></a>`makeGroup`

```sml
val makeGroup : int -> group
```

`makeGroup n` creates an SLP parent group on `n` generators (`n >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `SLPGroup`.

### <a name="val-rank"></a>`rank`

```sml
val rank : group -> int
```

`rank g` returns the number of generators of `g`.

**Equivalents** Magma V2.30 `Ngens`.

### <a name="val-identity"></a>`identity`

```sml
val identity : group -> slp
```

`identity g` returns the identity SLP of `g`.

### <a name="val-generator"></a>`generator`

```sml
val generator : group * int -> slp
```

`generator (g, i)` returns the `i`\-th generator SLP (`1 <= i <= rank g`, 1-based).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 1` or `i > rank g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : group -> slp list
```

`generators g` returns all `rank g` generator SLPs in order.

### <a name="val-fromsteps"></a>`fromSteps`

```sml
val fromSteps : group * step vector * int -> slp
```

`fromSteps (g, steps, outIdx)` validates and builds an acyclic SLP DAG outputting `steps[outIdx]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any node index references a future or out-of-range node.

### <a name="val-tosteps"></a>`toSteps`

```sml
val toSteps : slp -> {rank : int, steps : step vector, output : int}
```

`toSteps p` exposes the validated DAG steps and output node index of `p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tosteps.rank"></a>`rank` | `int` |  |
| <a name="fld-tosteps.steps"></a>`steps` | `step vector` |  |
| <a name="fld-tosteps.output"></a>`output` | `int` |  |

### <a name="val-slprank"></a>`slpRank`

```sml
val slpRank : slp -> int
```

`slpRank p` returns the generator rank of `p`.

### <a name="val-length"></a>`length`

```sml
val length : slp -> int
```

`length p` returns the number of DAG instructions in `p`.

**Equivalents** Magma V2.30 `Length`.

## DAG algebra and compression

### <a name="val-mul"></a>`mul`

```sml
val mul : slp * slp -> slp
```

`mul (a, b)` constructs the DAG for `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if generator ranks differ.

### <a name="val-inv"></a>`inv`

```sml
val inv : slp -> slp
```

`inv a` constructs the DAG for `a^-1`.

### <a name="val-pow"></a>`pow`

```sml
val pow : slp * IntInf.int -> slp
```

`pow (a, k)` constructs the DAG for `a^k`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : slp * slp -> slp
```

`conjugate (a, b)` constructs the DAG for `b^-1 * a * b`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : slp * slp -> slp
```

`commutator (a, b)` constructs the DAG for `a^-1 * b^-1 * a * b`.

### <a name="val-compose"></a>`compose`

```sml
val compose : slp * slp vector -> slp
```

`compose (p, substs)` substitutes input generator `i` of `p` with `substs[i]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length substs <> slpRank p`.

### <a name="val-compress"></a>`compress`

```sml
val compress : slp -> slp
```

`compress p` eliminates dead nodes and merges identical subexpressions in `p`.

## Evaluation, word conversion, and homomorphisms

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : 'g RingCtx.group_ctx -> slp * 'g vector -> 'g
```

`evaluate ctx (p, gens)` evaluates `p` at generator tuple `gens` in `ctx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length gens <> slpRank p`.

**Equivalents** Magma V2.30 `Evaluate`.

### <a name="val-evaluatemany"></a>`evaluateMany`

```sml
val evaluateMany : 'g RingCtx.group_ctx -> slp vector * 'g vector -> 'g vector
```

`evaluateMany ctx (ps, gens)` evaluates a vector of SLPs sharing common generator images `gens`.

### <a name="val-fromword"></a>`fromWord`

```sml
val fromWord : group * int vector -> slp
```

`fromWord (g, word)` converts signed 1-based word `word` (`+i` gen, `~i` inv) into an SLP.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is `0` or exceeds `rank g`.

### <a name="val-towordopt"></a>`toWordOpt`

```sml
val toWordOpt : int -> slp -> int vector option
```

`toWordOpt maxLen p` expands `p` to a signed 1-based word if its length is `<= maxLen`, else `NONE`.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : group * 'g RingCtx.group_ctx * 'g vector -> (slp, 'g) MathMap.hom
```

`homFromImages (g, dst, gens)` constructs the evaluation homomorphism `slp -> dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length gens <> rank g`.

---

<sub>Generated by runedoc from lib/math/group/slp\_group\_sig.sml; do not edit.</sub>
