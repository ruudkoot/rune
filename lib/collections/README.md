# Collections

<!-- Area: Data structures, binary, and I/O -->

Portable pure-SML data structures, sorting, searching, glob matching, and graph
algorithms.

Provides persistent AVL ordered maps and sets (`OrdMapFn`, `OrdSetFn`,
`StringMap`, `IntMap`, `StringSet`, `IntSet`), 31-bit-safe `Word32.word`
non-cryptographic hashing (`Hash`), mutable hash and dense interning tables
(`HashTableFn`, `StringTable`, `IntTable`, `InternTableFn`, `StringIntern`),
growable arrays and bounded character buffers (`DynArray`, `CharBuf`),
persistent FIFO queues (`Queue`), binary min-heap priority queues
(`PriorityQueue`), O(1) bounded LRU caches (`LruCacheFn`), linear-time glob
matching (`Glob`), stable and in-place sorting (`ListSort`, `ArraySort`,
`VectorSort`), binary search (`BinarySearch`), iterative stack-safe graph
algorithms (`DigraphOrder`), ranking and permutations (`Rank`), and range-query
structures (`FenwickTree`, `SegmentTree`, `SparseTable`).
