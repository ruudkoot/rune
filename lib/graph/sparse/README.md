# Graph Sparse

<!-- Area: Mathematics, time, and finance -->

Sparse linear-algebra bridges (`GraphSparse`) and spectral community clustering
(`GraphCommunitySpectral`) for `lib/graph` over `lib/sparse` and `lib/tensor`.

Provides zero-copy `GraphCsr.view` conversions to/from `SparseMat.f64`
(adjacency, combinatorial/normalized/random-walk Laplacians, incidence, and
Markov transition matrices) alongside Lanczos-based `spectralBipartition` and
`spectralKWay` clustering.

This library is Rune-only, extracted from `lib/graph` so core graph algorithms
have zero dependency on `lib/tensor` or `lib/sparse`.
