# signature RANK

[Collections](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **RANK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/collections/rank\_sig.sml](../../../../lib/collections/rank_sig.sml) |

## Synopsis

```sml
signature RANK
structure Rank :> RANK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rank`](../str/Rank.md) | Ranking with tie-breaking, sort-order index vectors, and permutation utilities. | [lib/collections/rank.sml](../../../../lib/collections/rank.sml) |

Ranking with tie-breaking, sort-order index vectors, and permutation utilities.

Portable Tier-A SML '97 module (zero Rune-only Basis extensions) serving
`lib/stats`, `lib/math/*`, and NAG `M01` compatibility.

**Equivalents** NAG Mark 31.1 `M01` (`m01da`, `m01db`, `m01dc`, `m01ea`,
`m01eb`, `m01za`, `m01zb`); R `rank`, [`order`](../../basis/sig/GENERAL.md#type-order); SciPy `scipy.stats.rankdata`.

## Interface

<pre>
signature RANK =
sig
  datatype <a href="#type-tie_method">tie_method</a> =
      <a href="#con-average">Average</a>
    | <a href="#con-min">Min</a>
    | <a href="#con-max">Max</a>
    | <a href="#con-dense">Dense</a>
    | <a href="#con-ordinal">Ordinal</a>
  val <a href="#val-orderby">orderBy</a> : ('a * 'a -&gt; order) -&gt; 'a vector -&gt; int vector
  val <a href="#val-orderreal">orderReal</a> : real vector -&gt; int vector
  val <a href="#val-rankby">rankBy</a> : tie_method -&gt; ('a * 'a -&gt; order) -&gt; 'a vector -&gt; real vector
  val <a href="#val-rankreal">rankReal</a> : tie_method -&gt; real vector -&gt; real vector
  val <a href="#val-isvalidperm">isValidPerm</a> : int vector -&gt; bool
  val <a href="#val-invertperm">invertPerm</a> : int vector -&gt; int vector
  val <a href="#val-applyperm">applyPerm</a> : int vector * 'a vector -&gt; 'a vector
  val <a href="#val-applyperminplace">applyPermInPlace</a> : int vector * 'a array -&gt; unit
end
</pre>

### <a name="type-tie_method"></a>`tie_method`

```sml
datatype tie_method =
    Average
  | Min
  | Max
  | Dense
  | Ordinal
```

Tie-breaking policy for equal elements during ranking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-average"></a>`Average` |  | Assign the arithmetic mean of 1-based ordinal positions to tied elements (midranks). |
| <a name="con-min"></a>`Min` |  | Assign the minimum 1-based position to all tied elements (competition ranking). |
| <a name="con-max"></a>`Max` |  | Assign the maximum 1-based position to all tied elements. |
| <a name="con-dense"></a>`Dense` |  | Assign consecutive 1-based ranks with no gaps after ties. |
| <a name="con-ordinal"></a>`Ordinal` |  | Assign distinct 1-based ranks in stable input order. |

### <a name="val-orderby"></a>`orderBy`

```sml
val orderBy : ('a * 'a -> order) -> 'a vector -> int vector
```

`orderBy cmp v` returns a 0-based index permutation `p` such that `v[p[0]] <= v[p[1]] <= ...` stably.

**Equivalents** NAG `m01da`; R [`order`](../../basis/sig/GENERAL.md#type-order); NumPy `argsort(kind="stable")`.

### <a name="val-orderreal"></a>`orderReal`

```sml
val orderReal : real vector -> int vector
```

`orderReal v` returns a 0-based index permutation sorting finite [`real`](../../basis/sig/REAL.md#val-fromint) values ascending stably.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

### <a name="val-rankby"></a>`rankBy`

```sml
val rankBy : tie_method -> ('a * 'a -> order) -> 'a vector -> real vector
```

`rankBy tie cmp v` assigns 1-based [`real`](../../basis/sig/REAL.md#val-fromint) ranks to each element of `v` under comparator `cmp` and tie rule `tie`.

**Equivalents** R `rank(ties.method=...)`; SciPy `scipy.stats.rankdata`.

### <a name="val-rankreal"></a>`rankReal`

```sml
val rankReal : tie_method -> real vector -> real vector
```

`rankReal tie v` assigns 1-based [`real`](../../basis/sig/REAL.md#val-fromint) ranks to finite elements of `v` under tie rule `tie`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

### <a name="val-isvalidperm"></a>`isValidPerm`

```sml
val isValidPerm : int vector -> bool
```

`isValidPerm p` returns `true` when `p` is a bijection on `{0, ..., length p - 1}`.

**Equivalents** NAG `m01zb` (`nag_check_perm`).

### <a name="val-invertperm"></a>`invertPerm`

```sml
val invertPerm : int vector -> int vector
```

`invertPerm p` returns the inverse 0-based permutation `q` satisfying `q[p[i]] = i`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid 0-based permutation.

**Equivalents** NAG `m01za` (`nag_invert_perm`).

### <a name="val-applyperm"></a>`applyPerm`

```sml
val applyPerm : int vector * 'a vector -> 'a vector
```

`applyPerm (p, v)` returns the reordered vector `w` with `w[i] = v[p[i]]`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Vector.length v`.

**Equivalents** NAG `m01ea` (`nag_reorder_vector`).

### <a name="val-applyperminplace"></a>`applyPermInPlace`

```sml
val applyPermInPlace : int vector * 'a array -> unit
```

`applyPermInPlace (p, a)` reorders array `a` in-place via cycle decomposition so `a'[i] = a[p[i]]`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Array.length a`.

---

<sub>Generated by runedoc from lib/collections/rank\_sig.sml; do not edit.</sub>
