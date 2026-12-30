# Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade

<!-- Area: Mathematics -->

Typed Magma V2.30 compatibility facade (`lib/compat/magma/discrete`) layered
over `lib/math/algebra`, `lib/math/nt`, `lib/math/realinf`, `lib/math/linalg`,
`lib/sparse/exact`, `lib/math/rep`, `lib/math/nf`, `lib/math/comb`,
`lib/math/code`, and `lib/math/polytope`, exposing exact Magma V2.30 intrinsic
names across all 34 Pillar 8 chapters (`H18`-`H22`, `H26`-`H35`, `H59`-`H60`,
`H62`-`H63`, and `H157`-`H173`).

## Isolation Boundary

`lib/compat/magma/discrete` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core mathematical algorithms live in
Layer 1 libraries (`lib/math/*`, `lib/sparse/exact`, `lib/graph`, and
`lib/simplex`).

## Signatures

- **Basic Rings, Dense Matrices & Sparse Matrices (`H18`-`H22`, `H26`-`H28`):**
  `MAGMA_RING`, `MAGMA_MAT`, `MAGMA_SMAT`.
- **Vector Spaces, Polar Spaces, Modules, Chain Complexes & Tensor Spaces (`H29`-`H30`, `H59`-`H60`, `H62`-`H63`):**
  `MAGMA_MOD_TUP_FLD`, `MAGMA_FLD_FORMS`, `MAGMA_MOD_RNG`, `MAGMA_MOD_CPX`,
  `MAGMA_TEN_SPC`.
- **Lattices, Number-Field Lattices, G-Lattices & Quadratic Forms (`H31`-`H35`):**
  `MAGMA_LAT`, `MAGMA_LAT_NF`, `MAGMA_GLAT`, `MAGMA_QUAD_FORM`,
  `MAGMA_QUAD_BIN`.
- **Combinatorics, Tableaux, Symmetric Functions, Designs, Hadamard, Graphs, Multigraphs & Networks (`H157`-`H164`):**
  `MAGMA_ENUM_COMB`, `MAGMA_TABLEAU`, `MAGMA_ALG_SYM`, `MAGMA_DESIGN`,
  `MAGMA_HADAMARD`, `MAGMA_GRAPH`, `MAGMA_MULTI_GRAPH`, `MAGMA_NETWORK`.
- **Linear, AG, LDPC, Ring, Z4, Additive & Quantum Codes, LFSRs & Linear Programming (`H165`-`H173`):**
  `MAGMA_CODE_FLD`, `MAGMA_CODE_ALG`, `MAGMA_CODE_LDPC`, `MAGMA_CODE_RNG`,
  `MAGMA_CODE_Z4`, `MAGMA_CODE_ADD`, `MAGMA_QECC`, `MAGMA_PSEUDO_RANDOM`,
  `MAGMA_LP`.
