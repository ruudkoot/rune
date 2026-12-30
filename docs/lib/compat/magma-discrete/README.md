# Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade

Typed Magma V2.30 compatibility facade (`lib/compat/magma/discrete`) layered
over `lib/math/algebra`, `lib/math/nt`, `lib/math/realinf`, `lib/math/linalg`,
`lib/sparse/exact`, `lib/math/rep`, `lib/math/nf`, `lib/math/comb`,
`lib/math/code`, and `lib/math/polytope`, exposing exact Magma V2.30 intrinsic
names across all 34 Pillar 8 chapters (`H18`\-`H22`, `H26`\-`H35`, `H59`\-`H60`,
`H62`\-`H63`, and `H157`\-`H173`).

\#\# Isolation Boundary

`lib/compat/magma/discrete` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, and zero Layer 1 `lib/math/*` libraries
may depend on `lib/compat/magma/*`. All core mathematical algorithms live in
Layer 1 libraries (`lib/math/*`, `lib/sparse/exact`, `lib/graph`, and
`lib/simplex`).

\#\# Signatures

- \*\*Basic Rings, Dense Matrices &amp; Sparse Matrices (`H18`\-`H22`, `H26`\-`H28`):\*\*
  [`MAGMA_RING`](sig/MAGMA_RING.md), [`MAGMA_MAT`](sig/MAGMA_MAT.md), [`MAGMA_SMAT`](sig/MAGMA_SMAT.md).
- \*\*Vector Spaces, Polar Spaces, Modules, Chain Complexes &amp; Tensor Spaces (`H29`\-`H30`, `H59`\-`H60`, `H62`\-`H63`):\*\*
  [`MAGMA_MOD_TUP_FLD`](sig/MAGMA_MOD_TUP_FLD.md), [`MAGMA_FLD_FORMS`](sig/MAGMA_FLD_FORMS.md), [`MAGMA_MOD_RNG`](sig/MAGMA_MOD_RNG.md), [`MAGMA_MOD_CPX`](sig/MAGMA_MOD_CPX.md),
  [`MAGMA_TEN_SPC`](sig/MAGMA_TEN_SPC.md).
- \*\*Lattices, Number-Field Lattices, G-Lattices &amp; Quadratic Forms (`H31`\-`H35`):\*\*
  [`MAGMA_LAT`](sig/MAGMA_LAT.md), [`MAGMA_LAT_NF`](sig/MAGMA_LAT_NF.md), [`MAGMA_GLAT`](sig/MAGMA_GLAT.md), [`MAGMA_QUAD_FORM`](sig/MAGMA_QUAD_FORM.md),
  [`MAGMA_QUAD_BIN`](sig/MAGMA_QUAD_BIN.md).
- \*\*Combinatorics, Tableaux, Symmetric Functions, Designs, Hadamard, Graphs, Multigraphs &amp; Networks (`H157`\-`H164`):\*\*
  [`MAGMA_ENUM_COMB`](sig/MAGMA_ENUM_COMB.md), [`MAGMA_TABLEAU`](sig/MAGMA_TABLEAU.md), [`MAGMA_ALG_SYM`](sig/MAGMA_ALG_SYM.md), [`MAGMA_DESIGN`](sig/MAGMA_DESIGN.md),
  [`MAGMA_HADAMARD`](sig/MAGMA_HADAMARD.md), [`MAGMA_GRAPH`](sig/MAGMA_GRAPH.md), [`MAGMA_MULTI_GRAPH`](sig/MAGMA_MULTI_GRAPH.md), [`MAGMA_NETWORK`](sig/MAGMA_NETWORK.md).
- \*\*Linear, AG, LDPC, Ring, Z4, Additive &amp; Quantum Codes, LFSRs &amp; Linear Programming (`H165`\-`H173`):\*\*
  [`MAGMA_CODE_FLD`](sig/MAGMA_CODE_FLD.md), [`MAGMA_CODE_ALG`](sig/MAGMA_CODE_ALG.md), [`MAGMA_CODE_LDPC`](sig/MAGMA_CODE_LDPC.md), [`MAGMA_CODE_RNG`](sig/MAGMA_CODE_RNG.md),
  [`MAGMA_CODE_Z4`](sig/MAGMA_CODE_Z4.md), [`MAGMA_CODE_ADD`](sig/MAGMA_CODE_ADD.md), [`MAGMA_QECC`](sig/MAGMA_QECC.md), [`MAGMA_PSEUDO_RANDOM`](sig/MAGMA_PSEUDO_RANDOM.md),
  [`MAGMA_LP`](sig/MAGMA_LP.md).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`MAGMA_ALG_SYM`](sig/MAGMA_ALG_SYM.md) | Magma V2.30 Symmetric Functions compatibility facade (`H159`). |
| [`MAGMA_CODE_ADD`](sig/MAGMA_CODE_ADD.md) | Magma V2.30 Additive Codes compatibility facade (`H170`). |
| [`MAGMA_CODE_ALG`](sig/MAGMA_CODE_ALG.md) | Magma V2.30 Algebraic-Geometric Codes compatibility facade (`H166`). |
| [`MAGMA_CODE_FLD`](sig/MAGMA_CODE_FLD.md) | Magma V2.30 Linear Codes over Finite Fields compatibility facade (`H165`). |
| [`MAGMA_CODE_LDPC`](sig/MAGMA_CODE_LDPC.md) | Magma V2.30 Low Density Parity Check Codes compatibility facade (`H167`). |
| [`MAGMA_CODE_RNG`](sig/MAGMA_CODE_RNG.md) | Magma V2.30 Linear Codes over Finite Rings compatibility facade (`H168`). |
| [`MAGMA_CODE_Z4`](sig/MAGMA_CODE_Z4.md) | Magma V2.30 Linear Codes over Z\_4 compatibility facade (`H169`). |
| [`MAGMA_DESIGN`](sig/MAGMA_DESIGN.md) | Magma V2.30 Incidence Structures and Designs compatibility facade (`H160`). |
| [`MAGMA_ENUM_COMB`](sig/MAGMA_ENUM_COMB.md) | Magma V2.30 Enumerative Combinatorics compatibility facade (`H157`). |
| [`MAGMA_FLD_FORMS`](sig/MAGMA_FLD_FORMS.md) | Magma V2.30 Polar Spaces compatibility facade (`H30`). |
| [`MAGMA_GLAT`](sig/MAGMA_GLAT.md) | Magma V2.30 Lattices with Group Action compatibility facade (`H33`). |
| [`MAGMA_GRAPH`](sig/MAGMA_GRAPH.md) | Magma V2.30 Graphs compatibility facade (`H162`). |
| [`MAGMA_HADAMARD`](sig/MAGMA_HADAMARD.md) | Magma V2.30 Hadamard Matrices compatibility facade (`H161`). |
| [`MAGMA_LAT`](sig/MAGMA_LAT.md) | Magma V2.30 Lattices compatibility facade (`H31`). |
| [`MAGMA_LAT_NF`](sig/MAGMA_LAT_NF.md) | Magma V2.30 Lattices over Number Fields compatibility facade (`H32`). |
| [`MAGMA_LP`](sig/MAGMA_LP.md) | Magma V2.30 Linear Programming compatibility facade (`H173`). |
| [`MAGMA_MAT`](sig/MAGMA_MAT.md) | Magma V2.30 Dense Matrices compatibility facade (`H27`). |
| [`MAGMA_MOD_CPX`](sig/MAGMA_MOD_CPX.md) | Magma V2.30 Chain Complexes compatibility facade (`H62`). |
| [`MAGMA_MOD_RNG`](sig/MAGMA_MOD_RNG.md) | Magma V2.30 Modules over Rings compatibility facade (`H59`\-`H60`). |
| [`MAGMA_MOD_TUP_FLD`](sig/MAGMA_MOD_TUP_FLD.md) | Magma V2.30 Vector Spaces compatibility facade (`H29`). |
| [`MAGMA_MULTI_GRAPH`](sig/MAGMA_MULTI_GRAPH.md) | Magma V2.30 Multigraphs compatibility facade (`H163`). |
| [`MAGMA_NETWORK`](sig/MAGMA_NETWORK.md) | Magma V2.30 Networks compatibility facade (`H164`). |
| [`MAGMA_PSEUDO_RANDOM`](sig/MAGMA_PSEUDO_RANDOM.md) | Magma V2.30 Pseudo-Random Bit Sequences compatibility facade (`H172`). |
| [`MAGMA_QECC`](sig/MAGMA_QECC.md) | Magma V2.30 Quantum Codes compatibility facade (`H171`). |
| [`MAGMA_QUAD_BIN`](sig/MAGMA_QUAD_BIN.md) | Magma V2.30 Binary Quadratic Forms compatibility facade (`H35`). |
| [`MAGMA_QUAD_FORM`](sig/MAGMA_QUAD_FORM.md) | Magma V2.30 Quadratic Forms compatibility facade (`H34`). |
| [`MAGMA_RING`](sig/MAGMA_RING.md) | Magma V2.30 Basic Rings compatibility facade (`H18`\-`H22`, `H26`). |
| [`MAGMA_SMAT`](sig/MAGMA_SMAT.md) | Magma V2.30 Sparse Matrices compatibility facade (`H28`). |
| [`MAGMA_TABLEAU`](sig/MAGMA_TABLEAU.md) | Magma V2.30 Partitions, Words, and Young Tableaux compatibility facade (`H158`). |
| [`MAGMA_TEN_SPC`](sig/MAGMA_TEN_SPC.md) | Magma V2.30 Multilinear Algebra and Tensor Spaces compatibility facade (`H63`). |

---

<sub>Generated by runedoc; do not edit.</sub>
