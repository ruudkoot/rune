# signature FD_DOMAIN

[Finite-domain constraint solver](../README.md) &rsaquo; Logic and solvers &rsaquo; **FD_DOMAIN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/fd/fd\_domain\_sig.sml](../../../../lib/fd/fd_domain_sig.sml) |

## Synopsis

```sml
signature FD_DOMAIN
structure FdDomain :> FD_DOMAIN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FdDomain`](../str/FdDomain.md) |  | [lib/fd/fd\_domain.sml](../../../../lib/fd/fd_domain.sml) |

Finite-domain integer sets represented as canonical sorted disjoint
non-adjacent closed intervals over arbitrary-precision integers.

A domain is a value representing a subset of the integers, possibly
unbounded below ([`NegInf`](#con-neginf)) or above ([`PosInf`](#con-posinf)). Consecutive intervals
always have a gap of at least one integer between them, so [`empty`](#val-empty) is
represented by the empty list, [`universal`](#val-universal) by `[(NegInf, PosInf)]`, and
two domains are equal if and only if their interval lists agree.

**Equivalents** Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`
([`Domain`](../../basis/sig/GENERAL.md#exn-domain), `SortedDisjointIntervalList`); Gecode [`IntSet`](../../collections/str/IntSet.md).

## Contents

[Types](#types) &middot;
[Bounds](#bounds) &middot;
[Constructors](#constructors) &middot;
[Queries](#queries) &middot;
[Set operations](#set-operations) &middot;
[Interval arithmetic](#interval-arithmetic)

## Interface

<pre>
signature FD_DOMAIN =
sig
  datatype <a href="#type-bound">bound</a> =
      <a href="#con-neginf">NegInf</a>
    | <a href="#con-finite">Finite</a> of IntInf.int
    | <a href="#con-posinf">PosInf</a>
  type <a href="#type-t">t</a>
  val <a href="#val-comparebound">compareBound</a> : bound * bound -&gt; order
  val <a href="#val-minbound">minBound</a> : bound * bound -&gt; bound
  val <a href="#val-maxbound">maxBound</a> : bound * bound -&gt; bound
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-universal">universal</a> : t
  val <a href="#val-singleton">singleton</a> : IntInf.int -&gt; t
  val <a href="#val-interval">interval</a> : bound * bound -&gt; t
  val <a href="#val-fromlist">fromList</a> : IntInf.int list -&gt; t
  val <a href="#val-fromintervals">fromIntervals</a> : (bound * bound) list -&gt; t
  val <a href="#val-fromflatintervals">fromFlatIntervals</a> : IntInf.int list -&gt; t
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-issingleton">isSingleton</a> : t -&gt; IntInf.int option
  val <a href="#val-isbounded">isBounded</a> : t -&gt; bool
  val <a href="#val-size">size</a> : t -&gt; IntInf.int option
  val <a href="#val-min">min</a> : t -&gt; bound
  val <a href="#val-max">max</a> : t -&gt; bound
  val <a href="#val-member">member</a> : t * IntInf.int -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-subset">subset</a> : t * t -&gt; bool
  val <a href="#val-disjoint">disjoint</a> : t * t -&gt; bool
  val <a href="#val-intervals">intervals</a> : t -&gt; (bound * bound) list
  val <a href="#val-toflatintervals">toFlatIntervals</a> : t -&gt; IntInf.int list option
  val <a href="#val-tolist">toList</a> : t -&gt; IntInf.int list option
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-union">union</a> : t * t -&gt; t
  val <a href="#val-inter">inter</a> : t * t -&gt; t
  val <a href="#val-diff">diff</a> : t * t -&gt; t
  val <a href="#val-complement">complement</a> : t -&gt; t
  val <a href="#val-addelement">addElement</a> : t * IntInf.int -&gt; t
  val <a href="#val-delelement">delElement</a> : t * IntInf.int -&gt; t
  val <a href="#val-removebelow">removeBelow</a> : t * IntInf.int -&gt; t
  val <a href="#val-removeabove">removeAbove</a> : t * IntInf.int -&gt; t
  val <a href="#val-simplifyusingdomain">simplifyUsingDomain</a> : t * t -&gt; t
  val <a href="#val-relaxmaxintervals">relaxMaxIntervals</a> : int * t -&gt; t
  val <a href="#val-neg">neg</a> : t -&gt; t
  val <a href="#val-shift">shift</a> : t * IntInf.int -&gt; t
  val <a href="#val-scale">scale</a> : IntInf.int * t -&gt; t
  val <a href="#val-inversemul">inverseMul</a> : t * IntInf.int -&gt; t
  val <a href="#val-continuousmul">continuousMul</a> : t * IntInf.int -&gt; t
  val <a href="#val-add">add</a> : t * t -&gt; t
  val <a href="#val-sub">sub</a> : t * t -&gt; t
  val <a href="#val-mul">mul</a> : t * t -&gt; t
  val <a href="#val-divfloor">divFloor</a> : t * t -&gt; t
  val <a href="#val-modfloor">modFloor</a> : t * t -&gt; t
  val <a href="#val-quottrunc">quotTrunc</a> : t * t -&gt; t
  val <a href="#val-remtrunc">remTrunc</a> : t * t -&gt; t
  val <a href="#val-abs">abs</a> : t -&gt; t
end
</pre>

## Types

### <a name="type-bound"></a>`bound`

```sml
datatype bound =
    NegInf
  | Finite of IntInf.int
  | PosInf
```

An endpoint of a closed integer interval.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-neginf"></a>`NegInf` |  | negative infinity, below every integer |
| <a name="con-finite"></a>`Finite` | `IntInf.int` | a finite arbitrary-precision integer |
| <a name="con-posinf"></a>`PosInf` |  | positive infinity, above every integer |

### <a name="type-t"></a>`t`

```sml
type t
```

A canonical set of arbitrary-precision integers.

## Bounds

### <a name="val-comparebound"></a>`compareBound`

```sml
val compareBound : bound * bound -> order
```

`compareBound (a, b)` compares `a` and `b` with `NegInf < Finite x < PosInf`.

**Example** `compareBound (NegInf, Finite 0) = LESS`

### <a name="val-minbound"></a>`minBound`

```sml
val minBound : bound * bound -> bound
```

`minBound (a, b)` is the smaller of `a` and `b` under [`compareBound`](#val-comparebound).

**Example** `minBound (Finite 3, PosInf) = Finite 3`

### <a name="val-maxbound"></a>`maxBound`

```sml
val maxBound : bound * bound -> bound
```

`maxBound (a, b)` is the larger of `a` and `b` under [`compareBound`](#val-comparebound).

**Example** `maxBound (NegInf, Finite 3) = Finite 3`

## Constructors

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty domain, containing no integers.

### <a name="val-universal"></a>`universal`

```sml
val universal : t
```

The universal domain, containing every integer from [`NegInf`](#con-neginf) to [`PosInf`](#con-posinf).

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : IntInf.int -> t
```

`singleton x` is the domain containing only the integer `x`.

**Example** `isSingleton (singleton 42) = SOME 42`

### <a name="val-interval"></a>`interval`

```sml
val interval : bound * bound -> t
```

`interval (lo, hi)` is the closed interval of integers between `lo` and `hi`.

Returns [`empty`](#val-empty) whenever `lo` exceeds `hi`, `lo` is [`PosInf`](#con-posinf), or `hi` is
[`NegInf`](#con-neginf).

**Example** `size (interval (Finite 1, Finite 5)) = SOME 5`

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : IntInf.int list -> t
```

`fromList xs` is the domain containing exactly the integers in `xs`.

**Example** `intervals (fromList [3, 1, 2, 5]) = [(Finite 1, Finite 3), (Finite 5, Finite 5)]`

### <a name="val-fromintervals"></a>`fromIntervals`

```sml
val fromIntervals : (bound * bound) list -> t
```

`fromIntervals is` is the union of all closed intervals in `is`, normalized.

**Example** `intervals (fromIntervals [(Finite 4, Finite 5), (Finite 1, Finite 3)]) = [(Finite 1, Finite 5)]`

### <a name="val-fromflatintervals"></a>`fromFlatIntervals`

```sml
val fromFlatIntervals : IntInf.int list -> t
```

`fromFlatIntervals xs` builds a finite domain from flattened `[lo0, hi0, ...]` pairs.

Empty pairs with `lo > hi` are skipped, and overlapping or adjacent
intervals are normalized.

**Equivalents** OR-Tools `Domain::FromFlatIntervals`.

**Example** `intervals (fromFlatIntervals [4, 5, 1, 3]) = [(Finite 1, Finite 5)]`

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `length xs` is odd.

## Queries

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty d` is `true` if `d` contains no integers.

**Example** `isEmpty empty = true`

### <a name="val-issingleton"></a>`isSingleton`

```sml
val isSingleton : t -> IntInf.int option
```

`isSingleton d` is `SOME x` if `d` contains only `x`, and `NONE` otherwise.

**Example** `isSingleton (interval (Finite 7, Finite 7)) = SOME 7`

### <a name="val-isbounded"></a>`isBounded`

```sml
val isBounded : t -> bool
```

`isBounded d` is `true` if `d` is finite (including [`empty`](#val-empty)).

**Example** `isBounded universal = false`

### <a name="val-size"></a>`size`

```sml
val size : t -> IntInf.int option
```

`size d` is `SOME n` when `d` contains `n` integers, or `NONE` if unbounded.

**Example** `size empty = SOME 0`

### <a name="val-min"></a>`min`

```sml
val min : t -> bound
```

`min d` is the least lower bound (infimum) of `d`, or [`PosInf`](#con-posinf) when empty.

**Example** `min (fromList [5, 2, 9]) = Finite 2`

### <a name="val-max"></a>`max`

```sml
val max : t -> bound
```

`max d` is the greatest upper bound (supremum) of `d`, or [`NegInf`](#con-neginf) when empty.

**Example** `max (fromList [5, 2, 9]) = Finite 9`

### <a name="val-member"></a>`member`

```sml
val member : t * IntInf.int -> bool
```

`member (d, x)` is `true` if the integer `x` belongs to `d`.

**Example** `member (interval (Finite 1, Finite 3), 2) = true`

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (a, b)` is `true` if `a` and `b` contain the exact same integers.

**Example** `equal (fromList [1, 2, 3], interval (Finite 1, Finite 3)) = true`

### <a name="val-subset"></a>`subset`

```sml
val subset : t * t -> bool
```

`subset (a, b)` is `true` if every integer in `a` also belongs to `b`.

**Example** `subset (singleton 2, interval (Finite 1, Finite 3)) = true`

### <a name="val-disjoint"></a>`disjoint`

```sml
val disjoint : t * t -> bool
```

`disjoint (a, b)` is `true` if `a` and `b` share no integers.

**Example** `disjoint (singleton 1, singleton 2) = true`

### <a name="val-intervals"></a>`intervals`

```sml
val intervals : t -> (bound * bound) list
```

`intervals d` is the canonical sorted disjoint non-adjacent interval list of `d`.

**Example** `intervals empty = []`

### <a name="val-toflatintervals"></a>`toFlatIntervals`

```sml
val toFlatIntervals : t -> IntInf.int list option
```

`toFlatIntervals d` returns `SOME [lo0, hi0, ...]` when `d` is bounded, else `NONE`.

**Equivalents** OR-Tools `Domain::FlattenedIntervals`.

**Example** `toFlatIntervals (fromList [1, 2, 5]) = SOME [1, 2, 5, 5]`

### <a name="val-tolist"></a>`toList`

```sml
val toList : t -> IntInf.int list option
```

`toList d` is `SOME xs` with all integers of `d` in ascending order, or `NONE` if unbounded.

Only call on domains with manageable finite size.

**Example** `toList (interval (Finite 1, Finite 3)) = SOME [1, 2, 3]`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString d` formats `d` in readable interval-union notation.

**Example** `toString empty = "{}"`

## Set operations

### <a name="val-union"></a>`union`

```sml
val union : t * t -> t
```

`union (a, b)` is the set union of `a` and `b`.

**Example** `equal (union (interval (Finite 1, Finite 2), interval (Finite 3, Finite 4)), interval (Finite 1, Finite 4))`

### <a name="val-inter"></a>`inter`

```sml
val inter : t * t -> t
```

`inter (a, b)` is the set intersection of `a` and `b`.

**Example** `equal (inter (interval (Finite 1, Finite 4), interval (Finite 3, Finite 6)), interval (Finite 3, Finite 4))`

### <a name="val-diff"></a>`diff`

```sml
val diff : t * t -> t
```

`diff (a, b)` is the set difference of integers in `a` and not in `b`.

**Example** `intervals (diff (interval (Finite 1, Finite 5), singleton 3)) = [(Finite 1, Finite 2), (Finite 4, Finite 5)]`

### <a name="val-complement"></a>`complement`

```sml
val complement : t -> t
```

`complement d` is the set of all integers not belonging to `d`.

**Example** `equal (complement universal, empty)`

### <a name="val-addelement"></a>`addElement`

```sml
val addElement : t * IntInf.int -> t
```

`addElement (d, x)` is `union (d, singleton x)`.

**Example** `equal (addElement (interval (Finite 1, Finite 2), 3), interval (Finite 1, Finite 3))`

### <a name="val-delelement"></a>`delElement`

```sml
val delElement : t * IntInf.int -> t
```

`delElement (d, x)` is `diff (d, singleton x)`.

**Example** `equal (delElement (interval (Finite 1, Finite 3), 2), fromList [1, 3])`

### <a name="val-removebelow"></a>`removeBelow`

```sml
val removeBelow : t * IntInf.int -> t
```

`removeBelow (d, lo)` keeps only integers `x` in `d` with `x >= lo`.

**Example** `equal (removeBelow (interval (Finite 1, Finite 5), 3), interval (Finite 3, Finite 5))`

### <a name="val-removeabove"></a>`removeAbove`

```sml
val removeAbove : t * IntInf.int -> t
```

`removeAbove (d, hi)` keeps only integers `x` in `d` with `x <= hi`.

**Example** `equal (removeAbove (interval (Finite 1, Finite 5), 3), interval (Finite 1, Finite 3))`

### <a name="val-simplifyusingdomain"></a>`simplifyUsingDomain`

```sml
val simplifyUsingDomain : t * t -> t
```

`simplifyUsingDomain (d, refDom)` returns the simplest superset matching `d` on `refDom`.

Merges consecutive intervals of `d` across gaps containing no elements of
`refDom`, preserving `inter (result, refDom) = inter (d, refDom)`.

**Equivalents** OR-Tools `Domain::SimplifyUsingDomain`.

**Example** `equal (simplifyUsingDomain (fromList [1, 2, 4], fromList [1, 4]), interval (Finite 1, Finite 4))`

### <a name="val-relaxmaxintervals"></a>`relaxMaxIntervals`

```sml
val relaxMaxIntervals : int * t -> t
```

`relaxMaxIntervals (maxK, d)` merges smallest gaps so `d` uses at most `maxK` intervals.

**Example** `equal (relaxMaxIntervals (1, fromList [1, 2, 5]), interval (Finite 1, Finite 5))`

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxK < 1`.

## Interval arithmetic

### <a name="val-neg"></a>`neg`

```sml
val neg : t -> t
```

`neg d` is the exact set of negated integers `~x` for `x` in `d`.

**Example** `intervals (neg (interval (Finite 1, Finite 3))) = [(Finite ~3, Finite ~1)]`

### <a name="val-shift"></a>`shift`

```sml
val shift : t * IntInf.int -> t
```

`shift (d, k)` is the exact set of integers `x + k` for `x` in `d`.

**Example** `intervals (shift (interval (Finite 1, Finite 3), 10)) = [(Finite 11, Finite 13)]`

### <a name="val-scale"></a>`scale`

```sml
val scale : IntInf.int * t -> t
```

`scale (c, d)` is a sound enclosure of `{c * x | x in d}`.

Exact when `c` is `0`, `1`, or `~1`, or when `d` is a singleton.

**Example** `equal (scale (0, universal), singleton 0)`

### <a name="val-inversemul"></a>`inverseMul`

```sml
val inverseMul : t * IntInf.int -> t
```

`inverseMul (d, c)` is the exact set `{x in Z | c * x in d}` (`c <> 0`).

**Equivalents** OR-Tools `Domain::InverseMultiplicationBy`.

**Example** `equal (inverseMul (interval (Finite 1, Finite 7), 2), interval (Finite 1, Finite 3))`

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `c = 0`.

### <a name="val-continuousmul"></a>`continuousMul`

```sml
val continuousMul : t * IntInf.int -> t
```

`continuousMul (d, c)` is the per-interval hull of `{c * x | x in d}`.

**Equivalents** OR-Tools `Domain::ContinuousMultiplicationBy`.

**Example** `equal (continuousMul (interval (Finite 1, Finite 3), 2), interval (Finite 2, Finite 6))`

### <a name="val-add"></a>`add`

```sml
val add : t * t -> t
```

`add (a, b)` is a sound enclosure of `{x + y | x in a, y in b}`.

Exact when `a` and `b` have few intervals, and falls back to the tightest
enclosing interval otherwise.

**Example** `equal (add (interval (Finite 1, Finite 2), interval (Finite 10, Finite 20)), interval (Finite 11, Finite 22))`

### <a name="val-sub"></a>`sub`

```sml
val sub : t * t -> t
```

`sub (a, b)` is a sound enclosure of `{x - y | x in a, y in b}`.

**Example** `equal (sub (interval (Finite 10, Finite 20), interval (Finite 1, Finite 2)), interval (Finite 8, Finite 19))`

### <a name="val-mul"></a>`mul`

```sml
val mul : t * t -> t
```

`mul (a, b)` is a sound enclosure of `{x * y | x in a, y in b}`.

Splits operands around zero to handle infinite bounds cleanly without
spurious `0 * infinity` widening.

**Example** `equal (mul (singleton 0, universal), singleton 0)`

### <a name="val-divfloor"></a>`divFloor`

```sml
val divFloor : t * t -> t
```

`divFloor (a, b)` is a sound enclosure of `{IntInf.div (x, y) | x in a, y in b, y <> 0}`.

Uses floored division toward negative infinity.

**Example** `equal (divFloor (singleton ~7, singleton 2), singleton ~4)`

### <a name="val-modfloor"></a>`modFloor`

```sml
val modFloor : t * t -> t
```

`modFloor (a, b)` is a sound enclosure of `{IntInf.mod (x, y) | x in a, y in b, y <> 0}`.

Remainder has the sign of the divisor `y`.

**Example** `equal (modFloor (singleton ~7, singleton 2), singleton 1)`

### <a name="val-quottrunc"></a>`quotTrunc`

```sml
val quotTrunc : t * t -> t
```

`quotTrunc (a, b)` is a sound enclosure of `{IntInf.quot (x, y) | x in a, y in b, y <> 0}`.

Uses truncated division toward zero.

**Example** `equal (quotTrunc (singleton ~7, singleton 2), singleton ~3)`

### <a name="val-remtrunc"></a>`remTrunc`

```sml
val remTrunc : t * t -> t
```

`remTrunc (a, b)` is a sound enclosure of `{IntInf.rem (x, y) | x in a, y in b, y <> 0}`.

Remainder has the sign of the dividend `x`.

**Example** `equal (remTrunc (singleton ~7, singleton 2), singleton ~1)`

### <a name="val-abs"></a>`abs`

```sml
val abs : t -> t
```

`abs d` is the exact set of absolute values `IntInf.abs x` for `x` in `d`.

**Example** `equal (abs (interval (Finite ~3, Finite 2)), interval (Finite 0, Finite 3))`

---

<sub>Generated by runedoc from lib/fd/fd\_domain\_sig.sml; do not edit.</sub>
