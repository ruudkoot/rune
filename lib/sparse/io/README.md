# Sparse I/O & Compressed Archives

<!-- Area: Numerical computing and statistics -->

SciPy-compatible `.npz` sparse matrix and N-D sparse tensor archives (`SparseNpz`)
and streaming Gzip and Zstandard compressed Matrix Market, Harwell-Boeing, and
FROSTT readers and writers (`SparseCompressIo`).

All decoders enforce `SparseLimits.t` pre-allocation bounds on archive
entries, uncompressed stream sizes, matrix dimensions, non-zero counts, and
non-finite scalar values.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
