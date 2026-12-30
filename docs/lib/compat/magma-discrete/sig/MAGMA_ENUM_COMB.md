# signature MAGMA_ENUM_COMB

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ENUM_COMB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_ENUM_COMB
structure MagmaEnumComb :> MAGMA_ENUM_COMB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaEnumComb`](../str/MagmaEnumComb.md) | Magma V2.30 typed compatibility facades for Enumerative Combinatorics (`H157`), Young Tableaux (`H158`), Symmetric Functions (`H159`), Incidence Structures and Designs (`H160`), Hadamard Matrices (`H161`), Graphs (`H162`), Multigraphs (`H163`), and Networks (`H164`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Enumerative Combinatorics compatibility facade (`H157`).

**Equivalents** Magma V2.30 `H157` ([`Factorial`](#val-factorial), [`Binomial`](#val-binomial), [`Multinomial`](#val-multinomial),
[`Fibonacci`](#val-fibonacci), [`StirlingFirst`](#val-stirlingfirst), [`StirlingSecond`](#val-stirlingsecond), [`Bell`](#val-bell), [`Catalan`](#val-catalan),
[`EulerianNumber`](#val-euleriannumber), [`BernoulliNumber`](#val-bernoullinumber), [`EulerNumber`](#val-eulernumber), [`NumberOfPartitions`](#val-numberofpartitions),
[`Partitions`](#val-partitions), [`RestrictedPartitions`](#val-restrictedpartitions), [`ConjugatePartition`](#val-conjugatepartition), [`Dominates`](#val-dominates),
[`Subsets`](#val-subsets), [`Permutations`](#val-permutations), [`NumberOfDerangements`](#val-numberofderangements), [`Derangements`](#val-derangements),
[`Compositions`](#val-compositions)).

## Interface

<pre>
signature MAGMA_ENUM_COMB =
sig
  type <a href="#type-part_opts">part_opts</a> = Comb.part_opts
  val <a href="#val-unconstrainedpartitions">UnconstrainedPartitions</a> : part_opts
  val <a href="#val-factorial">Factorial</a> : int -&gt; IntInf.int
  val <a href="#val-binomial">Binomial</a> : IntInf.int * int -&gt; IntInf.int
  val <a href="#val-binomialrow">BinomialRow</a> : int -&gt; IntInf.int vector
  val <a href="#val-multinomial">Multinomial</a> : int * int list -&gt; IntInf.int
  val <a href="#val-fibonacci">Fibonacci</a> : int -&gt; IntInf.int
  val <a href="#val-stirlingfirst">StirlingFirst</a> : int * int -&gt; IntInf.int
  val <a href="#val-stirlingfirstunsigned">StirlingFirstUnsigned</a> : int * int -&gt; IntInf.int
  val <a href="#val-stirlingsecond">StirlingSecond</a> : int * int -&gt; IntInf.int
  val <a href="#val-bell">Bell</a> : int -&gt; IntInf.int
  val <a href="#val-catalan">Catalan</a> : int -&gt; IntInf.int
  val <a href="#val-euleriannumber">EulerianNumber</a> : int * int -&gt; IntInf.int
  val <a href="#val-harmonicnumber">HarmonicNumber</a> : int * int -&gt; Rational.t
  val <a href="#val-bernoullinumber">BernoulliNumber</a> : int -&gt; Rational.t
  val <a href="#val-bernoullireal">BernoulliReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-bernoullivector">BernoulliVector</a> : int -&gt; Rational.t vector
  val <a href="#val-eulernumber">EulerNumber</a> : int -&gt; IntInf.int
  val <a href="#val-eulerreal">EulerReal</a> : int -&gt; int -&gt; RealBall.t
  val <a href="#val-eulervector">EulerVector</a> : int -&gt; IntInf.int vector
  val <a href="#val-numberofpartitions">NumberOfPartitions</a> : int -&gt; IntInf.int
  val <a href="#val-partitioncount">PartitionCount</a> : part_opts -&gt; int -&gt; IntInf.int
  val <a href="#val-partitions">Partitions</a> : part_opts -&gt; int -&gt; int vector list
  val <a href="#val-restrictedpartitions">RestrictedPartitions</a> : int * int list -&gt; int list list
  val <a href="#val-conjugatepartition">ConjugatePartition</a> : int list -&gt; int list
  val <a href="#val-dominates">Dominates</a> : int list * int list -&gt; bool
  val <a href="#val-subsets">Subsets</a> : 'a list * int -&gt; 'a list list
  val <a href="#val-permutations">Permutations</a> : 'a list -&gt; 'a list list
  val <a href="#val-numberofderangements">NumberOfDerangements</a> : int -&gt; IntInf.int
  val <a href="#val-derangements">Derangements</a> : int -&gt; int list list
  val <a href="#val-compositions">Compositions</a> : int * int option -&gt; int list list
end
</pre>

### <a name="type-part_opts"></a>`part_opts`

```sml
type part_opts = Comb.part_opts
```

Partition filter options ([`Comb.part_opts`](../../../math/nt/sig/COMB.md#type-part_opts)).

### <a name="val-unconstrainedpartitions"></a>`UnconstrainedPartitions`

```sml
val UnconstrainedPartitions : part_opts
```

Unconstrained partition options ([`Comb.unconstrainedPart`](../../../math/nt/sig/COMB.md#val-unconstrainedpart)).

### <a name="val-factorial"></a>`Factorial`

```sml
val Factorial : int -> IntInf.int
```

`Factorial n` computes exact `n!`.

### <a name="val-binomial"></a>`Binomial`

```sml
val Binomial : IntInf.int * int -> IntInf.int
```

`Binomial (n, k)` computes exact binomial coefficient `C(n, k)`.

### <a name="val-binomialrow"></a>`BinomialRow`

```sml
val BinomialRow : int -> IntInf.int vector
```

`BinomialRow n` returns `[C(n, 0), ..., C(n, n)]`.

### <a name="val-multinomial"></a>`Multinomial`

```sml
val Multinomial : int * int list -> IntInf.int
```

`Multinomial (n, ks)` computes exact `n! / (k_1! * ... * k_m!)`.

### <a name="val-fibonacci"></a>`Fibonacci`

```sml
val Fibonacci : int -> IntInf.int
```

`Fibonacci n` computes exact `F_n`.

### <a name="val-stirlingfirst"></a>`StirlingFirst`

```sml
val StirlingFirst : int * int -> IntInf.int
```

`StirlingFirst (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

### <a name="val-stirlingfirstunsigned"></a>`StirlingFirstUnsigned`

```sml
val StirlingFirstUnsigned : int * int -> IntInf.int
```

`StirlingFirstUnsigned (n, k)` computes the unsigned Stirling number of the first kind `c(n, k)`.

### <a name="val-stirlingsecond"></a>`StirlingSecond`

```sml
val StirlingSecond : int * int -> IntInf.int
```

`StirlingSecond (n, k)` computes the Stirling number of the second kind `S(n, k)`.

### <a name="val-bell"></a>`Bell`

```sml
val Bell : int -> IntInf.int
```

`Bell n` computes the `n`\-th Bell number `B_n`.

### <a name="val-catalan"></a>`Catalan`

```sml
val Catalan : int -> IntInf.int
```

`Catalan n` computes the `n`\-th Catalan number `C_n`.

### <a name="val-euleriannumber"></a>`EulerianNumber`

```sml
val EulerianNumber : int * int -> IntInf.int
```

`EulerianNumber (n, k)` computes the first-order Eulerian number `A(n, k)`.

### <a name="val-harmonicnumber"></a>`HarmonicNumber`

```sml
val HarmonicNumber : int * int -> Rational.t
```

`HarmonicNumber (n, r)` computes the generalized harmonic number `H_n^(r)`.

### <a name="val-bernoullinumber"></a>`BernoulliNumber`

```sml
val BernoulliNumber : int -> Rational.t
```

`BernoulliNumber n` computes the exact `n`\-th Bernoulli number `B_n`.

### <a name="val-bernoullireal"></a>`BernoulliReal`

```sml
val BernoulliReal : int -> int -> RealBall.t
```

`BernoulliReal prec n` computes a certified [`RealBall.t`](../../../math/realinf/sig/REAL_BALL.md#type-t) enclosure of `B_n`.

### <a name="val-bernoullivector"></a>`BernoulliVector`

```sml
val BernoulliVector : int -> Rational.t vector
```

`BernoulliVector n` computes `[B_0, B_2, ..., B_{2n}]`.

### <a name="val-eulernumber"></a>`EulerNumber`

```sml
val EulerNumber : int -> IntInf.int
```

`EulerNumber n` computes the exact `n`\-th Euler number `E_n`.

### <a name="val-eulerreal"></a>`EulerReal`

```sml
val EulerReal : int -> int -> RealBall.t
```

`EulerReal prec n` computes a certified [`RealBall.t`](../../../math/realinf/sig/REAL_BALL.md#type-t) enclosure of `E_n`.

### <a name="val-eulervector"></a>`EulerVector`

```sml
val EulerVector : int -> IntInf.int vector
```

`EulerVector n` computes `[E_0, E_2, ..., E_{2n}]`.

### <a name="val-numberofpartitions"></a>`NumberOfPartitions`

```sml
val NumberOfPartitions : int -> IntInf.int
```

`NumberOfPartitions n` computes the exact unrestricted partition count `p(n)`.

### <a name="val-partitioncount"></a>`PartitionCount`

```sml
val PartitionCount : part_opts -> int -> IntInf.int
```

`PartitionCount opts n` counts integer partitions of `n` matching `opts`.

### <a name="val-partitions"></a>`Partitions`

```sml
val Partitions : part_opts -> int -> int vector list
```

`Partitions opts n` enumerates integer partitions of `n` matching `opts`.

### <a name="val-restrictedpartitions"></a>`RestrictedPartitions`

```sml
val RestrictedPartitions : int * int list -> int list list
```

`RestrictedPartitions (n, allowed)` enumerates partitions of `n` using only parts in `allowed`.

### <a name="val-conjugatepartition"></a>`ConjugatePartition`

```sml
val ConjugatePartition : int list -> int list
```

`ConjugatePartition lambda` returns the conjugate partition `lambda'`.

### <a name="val-dominates"></a>`Dominates`

```sml
val Dominates : int list * int list -> bool
```

`Dominates (lambda, mu)` tests dominance order `lambda >=_D mu`.

### <a name="val-subsets"></a>`Subsets`

```sml
val Subsets : 'a list * int -> 'a list list
```

`Subsets (xs, k)` returns all `k`\-element subsets of `xs`.

### <a name="val-permutations"></a>`Permutations`

```sml
val Permutations : 'a list -> 'a list list
```

`Permutations xs` returns all permutations of `xs`.

### <a name="val-numberofderangements"></a>`NumberOfDerangements`

```sml
val NumberOfDerangements : int -> IntInf.int
```

`NumberOfDerangements n` computes the exact subfactorial `!n`.

### <a name="val-derangements"></a>`Derangements`

```sml
val Derangements : int -> int list list
```

`Derangements n` enumerates all derangements of `[1, ..., n]`.

### <a name="val-compositions"></a>`Compositions`

```sml
val Compositions : int * int option -> int list list
```

`Compositions (n, kOpt)` enumerates ordered positive compositions of `n`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
