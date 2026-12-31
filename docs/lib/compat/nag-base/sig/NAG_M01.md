# signature NAG_M01

[NAG Compatibility: Base Utilities](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_M01**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/base/nag\_m01\_sig.sml](../../../../../lib/compat/nag/base/nag_m01_sig.sml) |

## Synopsis

```sml
signature NAG_M01
structure NagM01 :> NAG_M01
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagM01`](../str/NagM01.md) | NAG Mark 31.1 Chapter M01 sorting, ranking, reordering, and searching compatibility facade. | [lib/compat/nag/base/nag\_m01.sml](../../../../../lib/compat/nag/base/nag_m01.sml) |

NAG Mark 31.1 Chapter `M01` sorting, ranking, reordering, and searching
compatibility facade.

Shallow delegation over [`Rank`](../../../collections/str/Rank.md), [`VectorSort`](../../../collections/str/VectorSort.md), and [`BinarySearch`](../../../collections/str/BinarySearch.md) using
0-based indexing and canonical NAG `M01` short and long names.

**Equivalents** NAG Mark 31.1 `M01` ([`m01ca`](#val-m01ca), [`m01cb`](#val-m01cb), [`m01da`](#val-m01da), [`m01db`](#val-m01db),
[`m01dc`](#val-m01dc), [`m01ea`](#val-m01ea), [`m01eb`](#val-m01eb), [`m01nb`](#val-m01nb), [`m01nc`](#val-m01nc), [`m01za`](#val-m01za), [`m01zb`](#val-m01zb)); R `rank`,
[`order`](../../../basis/sig/GENERAL.md#type-order); SciPy `scipy.stats.rankdata`.

## Contents

[Sorting (\`m01ca\`, \`m01cb\`)](#sorting-m01ca-m01cb) &middot;
[Ranking and sort-order index permutations (\`m01da\`, \`m01db\`, \`m01dc\`)](#ranking-and-sort-order-index-permutations-m01da-m01db-m01dc) &middot;
[Reordering (\`m01ea\`, \`m01eb\`)](#reordering-m01ea-m01eb) &middot;
[Binary search (\`m01nb\`, \`m01nc\`)](#binary-search-m01nb-m01nc) &middot;
[Permutation utilities (\`m01za\`, \`m01zb\`)](#permutation-utilities-m01za-m01zb)

## Interface

<pre>
signature NAG_M01 =
sig
  datatype <a href="#type-sort_order">sort_order</a> =
      <a href="#con-ascending">Ascending</a>
    | <a href="#con-descending">Descending</a>
  type <a href="#type-tie_method">tie_method</a> = Rank.tie_method
  val <a href="#val-m01ca">m01ca</a> : sort_order -&gt; real vector -&gt; real vector
  val <a href="#val-nag_real_sort">nag_real_sort</a> : sort_order -&gt; real vector -&gt; real vector
  val <a href="#val-m01cb">m01cb</a> : sort_order -&gt; int vector -&gt; int vector
  val <a href="#val-nag_int_sort">nag_int_sort</a> : sort_order -&gt; int vector -&gt; int vector
  val <a href="#val-m01da">m01da</a> : sort_order -&gt; real vector -&gt; int vector
  val <a href="#val-nag_real_rank">nag_real_rank</a> : sort_order -&gt; real vector -&gt; int vector
  val <a href="#val-m01db">m01db</a> : sort_order -&gt; int vector -&gt; int vector
  val <a href="#val-nag_int_rank">nag_int_rank</a> : sort_order -&gt; int vector -&gt; int vector
  val <a href="#val-m01dc">m01dc</a> : sort_order -&gt; string vector -&gt; int vector
  val <a href="#val-nag_string_rank">nag_string_rank</a> : sort_order -&gt; string vector -&gt; int vector
  val <a href="#val-nag_real_ranks">nag_real_ranks</a> : tie_method -&gt; real vector -&gt; real vector
  val <a href="#val-nag_rank_by">nag_rank_by</a> : tie_method -&gt; ('a * 'a -&gt; order) -&gt; 'a vector -&gt; real vector
  val <a href="#val-m01ea">m01ea</a> : int vector * 'a vector -&gt; 'a vector
  val <a href="#val-nag_reorder_vector">nag_reorder_vector</a> : int vector * 'a vector -&gt; 'a vector
  val <a href="#val-m01eb">m01eb</a> : int vector * int vector -&gt; int vector
  val <a href="#val-nag_reorder_int_vector">nag_reorder_int_vector</a> : int vector * int vector -&gt; int vector
  val <a href="#val-m01nb">m01nb</a> : real vector * real -&gt; int option
  val <a href="#val-nag_real_bsearch">nag_real_bsearch</a> : real vector * real -&gt; int option
  val <a href="#val-nag_real_lower_bound">nag_real_lower_bound</a> : real vector * real -&gt; int
  val <a href="#val-m01nc">m01nc</a> : string vector * string -&gt; int option
  val <a href="#val-nag_string_bsearch">nag_string_bsearch</a> : string vector * string -&gt; int option
  val <a href="#val-m01za">m01za</a> : int vector -&gt; int vector
  val <a href="#val-nag_invert_perm">nag_invert_perm</a> : int vector -&gt; int vector
  val <a href="#val-m01zb">m01zb</a> : int vector -&gt; bool
  val <a href="#val-nag_check_perm">nag_check_perm</a> : int vector -&gt; bool
end
</pre>

### <a name="type-sort_order"></a>`sort_order`

```sml
datatype sort_order =
    Ascending
  | Descending
```

Sort and rank ordering direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ascending"></a>`Ascending` |  | Non-decreasing order from smallest to largest. |
| <a name="con-descending"></a>`Descending` |  | Non-increasing order from largest to smallest. |

### <a name="type-tie_method"></a>`tie_method`

```sml
type tie_method = Rank.tie_method
```

Tie-breaking rule for fractional or competition ranking ([`Rank.tie_method`](../../../collections/sig/RANK.md#type-tie_method)).

## Sorting (\`m01ca\`, \`m01cb\`)

### <a name="val-m01ca"></a>`m01ca`

```sml
val m01ca : sort_order -> real vector -> real vector
```

`m01ca ord v` returns a stably sorted copy of finite [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` in direction `ord`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

**Equivalents** NAG [`m01ca`](#val-m01ca) ([`nag_real_sort`](#val-nag_real_sort)); [`VectorSort.sort`](../../../collections/sig/VECTOR_SORT.md#val-sort).

### <a name="val-nag_real_sort"></a>`nag_real_sort`

```sml
val nag_real_sort : sort_order -> real vector -> real vector
```

`nag_real_sort ord v` returns a stably sorted copy of finite [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` ([`m01ca`](#val-m01ca)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

**Equivalents** NAG [`m01ca`](#val-m01ca) ([`nag_real_sort`](#val-nag_real_sort)).

### <a name="val-m01cb"></a>`m01cb`

```sml
val m01cb : sort_order -> int vector -> int vector
```

`m01cb ord v` returns a stably sorted copy of `int` vector `v` in direction `ord`.

**Equivalents** NAG [`m01cb`](#val-m01cb) ([`nag_int_sort`](#val-nag_int_sort)); [`VectorSort.sort`](../../../collections/sig/VECTOR_SORT.md#val-sort).

### <a name="val-nag_int_sort"></a>`nag_int_sort`

```sml
val nag_int_sort : sort_order -> int vector -> int vector
```

`nag_int_sort ord v` returns a stably sorted copy of `int` vector `v` ([`m01cb`](#val-m01cb)).

**Equivalents** NAG [`m01cb`](#val-m01cb) ([`nag_int_sort`](#val-nag_int_sort)).

## Ranking and sort-order index permutations (\`m01da\`, \`m01db\`, \`m01dc\`)

### <a name="val-m01da"></a>`m01da`

```sml
val m01da : sort_order -> real vector -> int vector
```

`m01da ord v` returns the 0-based stable sort-order permutation of [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` under `ord`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

**Equivalents** NAG [`m01da`](#val-m01da) ([`nag_real_rank`](#val-nag_real_rank)); [`Rank.orderReal`](../../../collections/sig/RANK.md#val-orderreal).

### <a name="val-nag_real_rank"></a>`nag_real_rank`

```sml
val nag_real_rank : sort_order -> real vector -> int vector
```

`nag_real_rank ord v` returns the 0-based stable sort-order permutation of [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` ([`m01da`](#val-m01da)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

**Equivalents** NAG [`m01da`](#val-m01da) ([`nag_real_rank`](#val-nag_real_rank)).

### <a name="val-m01db"></a>`m01db`

```sml
val m01db : sort_order -> int vector -> int vector
```

`m01db ord v` returns the 0-based stable sort-order permutation of `int` vector `v` under `ord`.

**Equivalents** NAG [`m01db`](#val-m01db) ([`nag_int_rank`](#val-nag_int_rank)); [`Rank.orderBy`](../../../collections/sig/RANK.md#val-orderby).

### <a name="val-nag_int_rank"></a>`nag_int_rank`

```sml
val nag_int_rank : sort_order -> int vector -> int vector
```

`nag_int_rank ord v` returns the 0-based stable sort-order permutation of `int` vector `v` ([`m01db`](#val-m01db)).

**Equivalents** NAG [`m01db`](#val-m01db) ([`nag_int_rank`](#val-nag_int_rank)).

### <a name="val-m01dc"></a>`m01dc`

```sml
val m01dc : sort_order -> string vector -> int vector
```

`m01dc ord v` returns the 0-based stable sort-order permutation of `string` vector `v` under `ord`.

**Equivalents** NAG [`m01dc`](#val-m01dc) ([`nag_string_rank`](#val-nag_string_rank)); [`Rank.orderBy`](../../../collections/sig/RANK.md#val-orderby).

### <a name="val-nag_string_rank"></a>`nag_string_rank`

```sml
val nag_string_rank : sort_order -> string vector -> int vector
```

`nag_string_rank ord v` returns the 0-based stable sort-order permutation of `string` vector `v` ([`m01dc`](#val-m01dc)).

**Equivalents** NAG [`m01dc`](#val-m01dc) ([`nag_string_rank`](#val-nag_string_rank)).

### <a name="val-nag_real_ranks"></a>`nag_real_ranks`

```sml
val nag_real_ranks : tie_method -> real vector -> real vector
```

`nag_real_ranks tie v` assigns 1-based [`real`](../../../basis/sig/REAL.md#val-fromint) ranks to finite elements of `v` under tie policy `tie`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any element of `v` is `NaN`.

**Equivalents** [`Rank.rankReal`](../../../collections/sig/RANK.md#val-rankreal); R `rank(ties.method=...)`.

### <a name="val-nag_rank_by"></a>`nag_rank_by`

```sml
val nag_rank_by : tie_method -> ('a * 'a -> order) -> 'a vector -> real vector
```

`nag_rank_by tie cmp v` assigns 1-based [`real`](../../../basis/sig/REAL.md#val-fromint) ranks to elements of `v` under comparator `cmp` and tie rule `tie`.

**Equivalents** [`Rank.rankBy`](../../../collections/sig/RANK.md#val-rankby); R `rank(ties.method=...)`.

## Reordering (\`m01ea\`, \`m01eb\`)

### <a name="val-m01ea"></a>`m01ea`

```sml
val m01ea : int vector * 'a vector -> 'a vector
```

`m01ea (p, v)` reorders vector `v` according to 0-based permutation `p` so `out[i] = v[p[i]]`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Vector.length v`.

**Equivalents** NAG [`m01ea`](#val-m01ea) ([`nag_reorder_vector`](#val-nag_reorder_vector)); [`Rank.applyPerm`](../../../collections/sig/RANK.md#val-applyperm).

### <a name="val-nag_reorder_vector"></a>`nag_reorder_vector`

```sml
val nag_reorder_vector : int vector * 'a vector -> 'a vector
```

`nag_reorder_vector (p, v)` reorders vector `v` according to 0-based permutation `p` ([`m01ea`](#val-m01ea)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Vector.length v`.

**Equivalents** NAG [`m01ea`](#val-m01ea) ([`nag_reorder_vector`](#val-nag_reorder_vector)).

### <a name="val-m01eb"></a>`m01eb`

```sml
val m01eb : int vector * int vector -> int vector
```

`m01eb (p, v)` reorders `int` vector `v` according to 0-based permutation `p`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Vector.length v`.

**Equivalents** NAG [`m01eb`](#val-m01eb) ([`nag_reorder_int_vector`](#val-nag_reorder_int_vector)); [`Rank.applyPerm`](../../../collections/sig/RANK.md#val-applyperm).

### <a name="val-nag_reorder_int_vector"></a>`nag_reorder_int_vector`

```sml
val nag_reorder_int_vector : int vector * int vector -> int vector
```

`nag_reorder_int_vector (p, v)` reorders `int` vector `v` according to 0-based permutation `p` ([`m01eb`](#val-m01eb)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid permutation of length `Vector.length v`.

**Equivalents** NAG [`m01eb`](#val-m01eb) ([`nag_reorder_int_vector`](#val-nag_reorder_int_vector)).

## Binary search (\`m01nb\`, \`m01nc\`)

### <a name="val-m01nb"></a>`m01nb`

```sml
val m01nb : real vector * real -> int option
```

`m01nb (v, key)` binary-searches ascending finite [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` for exact match `key`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `key` or any compared element is `NaN`.

**Equivalents** NAG [`m01nb`](#val-m01nb) ([`nag_real_bsearch`](#val-nag_real_bsearch)); [`BinarySearch.find`](../../../collections/sig/BINARY_SEARCH.md#val-find).

### <a name="val-nag_real_bsearch"></a>`nag_real_bsearch`

```sml
val nag_real_bsearch : real vector * real -> int option
```

`nag_real_bsearch (v, key)` binary-searches ascending [`real`](../../../basis/sig/REAL.md#val-fromint) vector `v` for exact match `key` ([`m01nb`](#val-m01nb)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `key` or any compared element is `NaN`.

**Equivalents** NAG [`m01nb`](#val-m01nb) ([`nag_real_bsearch`](#val-nag_real_bsearch)).

### <a name="val-nag_real_lower_bound"></a>`nag_real_lower_bound`

```sml
val nag_real_lower_bound : real vector * real -> int
```

`nag_real_lower_bound (v, key)` returns the least index `i` in ascending `v` with `v[i] >= key`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `key` or any compared element is `NaN`.

**Equivalents** [`BinarySearch.lowerBound`](../../../collections/sig/BINARY_SEARCH.md#val-lowerbound).

### <a name="val-m01nc"></a>`m01nc`

```sml
val m01nc : string vector * string -> int option
```

`m01nc (v, key)` binary-searches ascending `string` vector `v` for exact match `key`.

**Equivalents** NAG [`m01nc`](#val-m01nc) ([`nag_string_bsearch`](#val-nag_string_bsearch)); [`BinarySearch.find`](../../../collections/sig/BINARY_SEARCH.md#val-find).

### <a name="val-nag_string_bsearch"></a>`nag_string_bsearch`

```sml
val nag_string_bsearch : string vector * string -> int option
```

`nag_string_bsearch (v, key)` binary-searches ascending `string` vector `v` for exact match `key` ([`m01nc`](#val-m01nc)).

**Equivalents** NAG [`m01nc`](#val-m01nc) ([`nag_string_bsearch`](#val-nag_string_bsearch)).

## Permutation utilities (\`m01za\`, \`m01zb\`)

### <a name="val-m01za"></a>`m01za`

```sml
val m01za : int vector -> int vector
```

`m01za p` returns the inverse 0-based permutation `q` satisfying `q[p[i]] = i`.

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid 0-based permutation.

**Equivalents** NAG [`m01za`](#val-m01za) ([`nag_invert_perm`](#val-nag_invert_perm)); [`Rank.invertPerm`](../../../collections/sig/RANK.md#val-invertperm).

### <a name="val-nag_invert_perm"></a>`nag_invert_perm`

```sml
val nag_invert_perm : int vector -> int vector
```

`nag_invert_perm p` returns the inverse of 0-based permutation `p` ([`m01za`](#val-m01za)).

**Raises** [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` is not a valid 0-based permutation.

**Equivalents** NAG [`m01za`](#val-m01za) ([`nag_invert_perm`](#val-nag_invert_perm)).

### <a name="val-m01zb"></a>`m01zb`

```sml
val m01zb : int vector -> bool
```

`m01zb p` returns `true` when `p` is a valid 0-based permutation of `{0, ..., length p - 1}`.

**Equivalents** NAG [`m01zb`](#val-m01zb) ([`nag_check_perm`](#val-nag_check_perm)); [`Rank.isValidPerm`](../../../collections/sig/RANK.md#val-isvalidperm).

### <a name="val-nag_check_perm"></a>`nag_check_perm`

```sml
val nag_check_perm : int vector -> bool
```

`nag_check_perm p` returns `true` when `p` is a valid 0-based permutation ([`m01zb`](#val-m01zb)).

**Equivalents** NAG [`m01zb`](#val-m01zb) ([`nag_check_perm`](#val-nag_check_perm)).

---

<sub>Generated by runedoc from lib/compat/nag/base/nag\_m01\_sig.sml; do not edit.</sub>
