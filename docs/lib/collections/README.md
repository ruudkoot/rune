# Collections

Portable pure-SML data structures, sorting, searching, glob matching, and graph
algorithms.

Provides persistent AVL ordered maps and sets ([`OrdMapFn`](fun/OrdMapFn.md), [`OrdSetFn`](fun/OrdSetFn.md),
[`StringMap`](str/StringMap.md), [`IntMap`](str/IntMap.md), [`StringSet`](str/StringSet.md), [`IntSet`](str/IntSet.md)), 31-bit-safe `Word32.word`
non-cryptographic hashing ([`Hash`](str/Hash.md)), mutable hash and dense interning tables
([`HashTableFn`](fun/HashTableFn.md), [`StringTable`](str/StringTable.md), [`IntTable`](str/IntTable.md), [`InternTableFn`](fun/InternTableFn.md), [`StringIntern`](str/StringIntern.md)),
growable arrays and bounded character buffers ([`DynArray`](str/DynArray.md), [`CharBuf`](str/CharBuf.md)),
persistent FIFO queues ([`Queue`](str/Queue.md)), binary min-heap priority queues
([`PriorityQueue`](str/PriorityQueue.md)), O(1) bounded LRU caches ([`LruCacheFn`](fun/LruCacheFn.md)), linear-time glob
matching ([`Glob`](str/Glob.md)), stable and in-place sorting ([`ListSort`](str/ListSort.md), [`ArraySort`](str/ArraySort.md),
[`VectorSort`](str/VectorSort.md)), binary search ([`BinarySearch`](str/BinarySearch.md)), iterative stack-safe graph
algorithms ([`DigraphOrder`](str/DigraphOrder.md)), ranking and permutations ([`Rank`](str/Rank.md)), and range-query
structures ([`FenwickTree`](str/FenwickTree.md), [`SegmentTree`](str/SegmentTree.md), [`SparseTable`](str/SparseTable.md)).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Data structures, binary, and I/O

| Signature |  |
| --- | --- |
| [`ARRAY_SORT`](sig/ARRAY_SORT.md) | Stable mergesort and zero-extra-allocation in-place heapsort for `'a array`. |
| [`BINARY_SEARCH`](sig/BINARY_SEARCH.md) | Index-based and sequence binary search over sorted ranges, vectors, and arrays. |
| [`CHAR_BUF`](sig/CHAR_BUF.md) | Growable mutable `CharArray`\-backed string builder with optional capacity cap. |
| [`DIGRAPH_ORDER`](sig/DIGRAPH_ORDER.md) | Iterative stack-safe Tarjan strongly connected components and deterministic topological sort. |
| [`DYN_ARRAY`](sig/DYN_ARRAY.md) | Mutable dynamically resizing polymorphic arrays. |
| [`FENWICK_TREE`](sig/FENWICK_TREE.md) | Tier-A portable 0-based Fenwick Tree (Binary Indexed Tree) supporting O(log n) point updates and prefix-sum queries over arbitrary commutative groups. |
| [`GLOB`](sig/GLOB.md) | Linear-time O(n \* m) worst-case glob pattern matching supporting `*`, `?`, and `[...]` / `[!...]` / `[^...]` character classes (`lib/collections`). |
| [`HASH`](sig/HASH.md) | Portable 31-bit-safe `Word32.word` non-cryptographic hash combinators for hash tables. |
| [`HASH_KEY`](sig/HASH_KEY.md) | Hashable equality keys for mutable hash tables and interning tables. |
| [`HASH_TABLE`](sig/HASH_TABLE.md) | Mutable resizing hash tables without unspecified-order iteration. |
| [`INTERN_TABLE`](sig/INTERN_TABLE.md) | Bijective dense integer interning tables mapping keys to `0 .. size - 1`. |
| [`LIST_SORT`](sig/LIST_SORT.md) | Stable natural bottom-up mergesort and sorted-list utilities for `'a list`. |
| [`LRU_CACHE`](sig/LRU_CACHE.md) | Mutable O(1) bounded Least-Recently-Used cache with entry and weight budgets (`lib/collections`). |
| [`ORD_KEY`](sig/ORD_KEY.md) | Totally ordered keys for persistent maps and sets. |
| [`ORD_MAP`](sig/ORD_MAP.md) | Persistent AVL ordered maps with deterministic ascending key order and O(1) size. |
| [`ORD_SET`](sig/ORD_SET.md) | Persistent AVL ordered sets with deterministic ascending order and O(1) cardinality. |
| [`PRIORITY_QUEUE`](sig/PRIORITY_QUEUE.md) | Mutable dynamically resizing binary min-heap priority queue (`lib/collections`). |
| [`QUEUE`](sig/QUEUE.md) | Persistent amortized O(1) two-list FIFO queues. |
| [`RANK`](sig/RANK.md) | Ranking with tie-breaking, sort-order index vectors, and permutation utilities. |
| [`SEGMENT_TREE`](sig/SEGMENT_TREE.md) | Tier-A portable generic associative-monoid Segment Tree supporting O(log n) point updates and arbitrary `[lo, hi]` range fold queries. |
| [`SPARSE_TABLE`](sig/SPARSE_TABLE.md) | Tier-A portable immutable Sparse Table for O(1) idempotent range queries. |
| [`VECTOR_SORT`](sig/VECTOR_SORT.md) | Stable sorting and deduplication for immutable `'a vector`. |

## Functors

| Functor |  |
| --- | --- |
| [`OrdMapFn`](fun/OrdMapFn.md) | Persistent AVL ordered maps parameterized by a total key order. |
| [`OrdSetFn`](fun/OrdSetFn.md) | Persistent AVL ordered sets parameterized by a total element order. |
| [`HashTableFn`](fun/HashTableFn.md) | Mutable resizing separate-chaining hash tables omitting bucket-order iteration. |
| [`InternTableFn`](fun/InternTableFn.md) | Mutable bijective dense integer interning tables. |
| [`LruCacheFn`](fun/LruCacheFn.md) | Mutable O(1) bounded Least-Recently-Used cache with entry and weight budgets. |

---

<sub>Generated by runedoc; do not edit.</sub>
