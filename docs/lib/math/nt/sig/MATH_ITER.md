# signature MATH_ITER

[Number Theory](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MATH_ITER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/nt/math\_iter\_sig.sml](../../../../../lib/math/nt/math_iter_sig.sml) |

## Synopsis

```sml
signature MATH_ITER
structure MathIter :> MATH_ITER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathIter`](../str/MathIter.md) |  | [lib/math/nt/math\_iter.sml](../../../../../lib/math/nt/math_iter.sml) |

Lazy mathematical streams and fold iterators covering all 12 pure-math
number-theoretic and combinatorial `for*` generators from PARI/GP 2.19.1.

**Equivalents** PARI/GP `forprime`, `forprimestep`, `forcomposite`, `fordiv`,
`fordivfactored`, `forfactored`, `forsquarefree`, `forpart`, `forperm`,
`forsubgroup`, `forsubset`, `forvec`.

## Contents

[Lazy stream type](#lazy-stream-type) &middot;
[Number-theoretic streams](#number-theoretic-streams) &middot;
[Combinatorial streams](#combinatorial-streams)

## Interface

<pre>
signature MATH_ITER =
sig
  datatype 'a <a href="#type-stream">stream</a> = <a href="#con-nil">Nil</a> | <a href="#con-cons">Cons</a> of 'a * (unit -&gt; 'a stream)
  val <a href="#val-fold">fold</a> : ('a * 'b -&gt; 'b) -&gt; 'b -&gt; 'a stream -&gt; 'b
  val <a href="#val-app">app</a> : ('a -&gt; unit) -&gt; 'a stream -&gt; unit
  val <a href="#val-take">take</a> : int * 'a stream -&gt; 'a list
  val <a href="#val-primes">primes</a> : IntInf.int * IntInf.int option -&gt; IntInf.int stream
  val <a href="#val-primestep">primeStep</a> : IntInf.int * IntInf.int option * IntInf.int * IntInf.int -&gt; IntInf.int stream
  val <a href="#val-composites">composites</a> : IntInf.int * IntInf.int option -&gt; IntInf.int stream
  val <a href="#val-divisors">divisors</a> : IntInf.int -&gt; IntInf.int stream
  val <a href="#val-divisorsfactored">divisorsFactored</a> : IntInf.int -&gt; (IntInf.int * FactorInt.factorization) stream
  val <a href="#val-factored">factored</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * FactorInt.factorization) stream
  val <a href="#val-squarefree">squareFree</a> : IntInf.int * IntInf.int -&gt; (IntInf.int * FactorInt.factorization) stream
  val <a href="#val-parts">parts</a> : Comb.part_opts * int -&gt; int vector stream
  val <a href="#val-perms">perms</a> : int -&gt; Perm.t stream
  val <a href="#val-subgroups">subgroups</a> : {<a href="#fld-subgroups.bound">bound</a> : IntInf.int option, <a href="#fld-subgroups.exactindex">exactIndex</a> : bool} -&gt; AbelianGroup.t -&gt; AbelianGroup.subgroup stream
  val <a href="#val-subsets">subsets</a> : int * int option -&gt; int vector stream
  val <a href="#val-vecs">vecs</a> : {<a href="#fld-vecs.bounds">bounds</a> : (IntInf.int * IntInf.int) vector, <a href="#fld-vecs.ordering">ordering</a> : int} -&gt; IntInf.int vector stream
end
</pre>

## Lazy stream type

### <a name="type-stream"></a>`stream`

```sml
datatype 'a stream = Nil | Cons of 'a * (unit -> 'a stream)
```

Pure lazy stream node producing one mathematical object at a time with `O(1)` working memory.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nil"></a>`Nil` |  |  |
| <a name="con-cons"></a>`Cons` | `'a * (unit -> 'a stream)` |  |

### <a name="val-fold"></a>`fold`

```sml
val fold : ('a * 'b -> 'b) -> 'b -> 'a stream -> 'b
```

`fold f acc s` folds `f` strictly over finite stream `s`.

### <a name="val-app"></a>`app`

```sml
val app : ('a -> unit) -> 'a stream -> unit
```

`app f s` applies `f` to every element of finite stream `s`.

### <a name="val-take"></a>`take`

```sml
val take : int * 'a stream -> 'a list
```

`take (n, s)` materializes up to the first `n` elements of `s`.

## Number-theoretic streams

### <a name="val-primes"></a>`primes`

```sml
val primes : IntInf.int * IntInf.int option -> IntInf.int stream
```

`primes (lo, hiOpt)` streams primes `p >= lo` (up to `hi` when `SOME hi`).

**Equivalents** PARI/GP `forprime`.

### <a name="val-primestep"></a>`primeStep`

```sml
val primeStep : IntInf.int * IntInf.int option * IntInf.int * IntInf.int -> IntInf.int stream
```

`primeStep (lo, hiOpt, residue, modulus)` streams primes `p >= lo` with `p = residue (mod modulus)`.

**Equivalents** PARI/GP `forprimestep`.

### <a name="val-composites"></a>`composites`

```sml
val composites : IntInf.int * IntInf.int option -> IntInf.int stream
```

`composites (lo, hiOpt)` streams composite integers `c >= lo` (up to `hi` when `SOME hi`).

**Equivalents** PARI/GP `forcomposite`.

### <a name="val-divisors"></a>`divisors`

```sml
val divisors : IntInf.int -> IntInf.int stream
```

`divisors n` streams positive divisors of `|n|` in ascending order.

**Equivalents** PARI/GP `fordiv`.

### <a name="val-divisorsfactored"></a>`divisorsFactored`

```sml
val divisorsFactored : IntInf.int -> (IntInf.int * FactorInt.factorization) stream
```

`divisorsFactored n` streams `(d, factorization(d))` over positive divisors of `|n|`.

**Equivalents** PARI/GP `fordivfactored`.

### <a name="val-factored"></a>`factored`

```sml
val factored : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream
```

`factored (lo, hi)` streams `(n, factorization(n))` for `lo <= n <= hi` using a segmented factor sieve.

**Equivalents** PARI/GP `forfactored`.

### <a name="val-squarefree"></a>`squareFree`

```sml
val squareFree : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream
```

`squareFree (lo, hi)` streams squarefree integers `n` in `[lo, hi]` with their factorizations.

**Equivalents** PARI/GP `forsquarefree`.

## Combinatorial streams

### <a name="val-parts"></a>`parts`

```sml
val parts : Comb.part_opts * int -> int vector stream
```

`parts (opts, n)` streams all integer partitions of `n` obeying `opts`.

**Equivalents** PARI/GP `forpart`.

### <a name="val-perms"></a>`perms`

```sml
val perms : int -> Perm.t stream
```

`perms n` streams all permutations of `{1, ..., n}` in lexicographic order.

**Equivalents** PARI/GP `forperm`.

### <a name="val-subgroups"></a>`subgroups`

```sml
val subgroups : {bound : IntInf.int option, exactIndex : bool} -> AbelianGroup.t -> AbelianGroup.subgroup stream
```

`subgroups {bound, exactIndex} g` streams subgroups of finite abelian group `g`.

**Equivalents** PARI/GP `forsubgroup`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroups.bound"></a>`bound` | `IntInf.int option` |  |
| <a name="fld-subgroups.exactindex"></a>`exactIndex` | `bool` |  |

### <a name="val-subsets"></a>`subsets`

```sml
val subsets : int * int option -> int vector stream
```

`subsets (n, kOpt)` streams subsets of `{1, ..., n}` (of exact size `k` when `SOME k`, or all sizes when `NONE`).

**Equivalents** PARI/GP `forsubset`.

### <a name="val-vecs"></a>`vecs`

```sml
val vecs : {bounds : (IntInf.int * IntInf.int) vector, ordering : int} -> IntInf.int vector stream
```

`vecs {bounds, ordering}` streams integer tuples `v` with `lo_i <= v_i <= hi_i` (`ordering`: `0` unrestricted, `1` non-decreasing, `2` strictly increasing).

**Equivalents** PARI/GP `forvec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vecs.bounds"></a>`bounds` | `(IntInf.int * IntInf.int) vector` |  |
| <a name="fld-vecs.ordering"></a>`ordering` | `int` |  |

---

<sub>Generated by runedoc from lib/math/nt/math\_iter\_sig.sml; do not edit.</sub>
