# Pillar 8 Roadmap: Linear/Multilinear Algebra, Lattices/Forms, Combinatorics, Coding Theory & Optimization (`lib/math/{linalg,comb,code}` & `lib/compat/magma/discrete`)

Sub-roadmap of [../magma.md](../magma.md) (`P8`). Implements **34** Magma
V2.30 chapters across **Parts III, IV, V, VIII, XX, XXI, XXII & XXIII**:
completing Magma extensions to basic rings (`H18`-`H22`, `H26`), dense/sparse
linear algebra, vector spaces, polar spaces, free modules, chain complexes &
multilinear algebra (`H27`-`H30`, `H59`-`H60`, `H62`-`H63`), lattices &
quadratic forms (`H31`-`H35`), algebraic combinatorics, designs, Hadamard
matrices & graph/multigraph/network bridges over `lib/graph` (`H157`-`H164`),
all **7** coding-theory chapters + pseudo-random bit sequences (`H165`-`H172`),
and exact/MILP linear programming over `lib/simplex` (`H173`).

Depends on: **Pillar 0** (lower track starts immediately after `P0`!), syncing
with **Pillar 1** (`lib/math/group` for `GLattice`, design/code/graph
automorphism groups), **Pillar 2** (`lib/math/ncalg` for Clifford/adjoint
bridges), and **Pillar 5** (`lib/math/funfield` for `H166` AG Goppa codes &
`lib/math/nf` for `H32` number-field lattices).

---

## Magma V2.30 Chapter Coverage Ledger (`34` Chapters)

| Ch | Magma Handbook Chapter | Layer 1 Modules | `lib/compat/magma/discrete` | Primary Oracles |
|---|---|---|---|---|
| `H18`-`H22`, `H26` | Basic Rings (`Rng`, `Z`, `Z/mZ`, `Q`, `F_q`, `R`/`C`) | `math/algebra`, `math/nt`, `math/realinf` (Magma wrapper parity) | `MagmaRing` | PARI 2.19.1, FLINT 3, GAP, `mpmath` |
| `H27` | Matrices (Magma extensions) | `math/linalg` (`IntMat`, `RatMat`, `MatCtx`), `math/realinf` (`BallLinAlg`) | `MagmaMat` | FLINT 3, PARI, GAP, SymPy |
| `H28` | Sparse Matrices | `lib/sparse/exact` (`SparseExactCore`), `math/linalg` (`SparseMatBridge`) | `MagmaSMat` | Singular, FLINT, SciPy, Magma golden |
| `H29` | Vector Spaces | `math/linalg` (`VecSpace`) | `MagmaModTupFld` | GAP 4.12.1, SymPy |
| `H30` | Polar Spaces | `math/linalg` (`PolarSpace`) | `MagmaFldForms` | GAP (`forms`), Magma golden |
| `H31` | Lattices (Magma extensions) | `math/linalg` (`Lattice`: Voronoi cell, Genus, Kneser neighbours, root/standard lattices) | `MagmaLat` | PARI 2.19.1, FLINT, Magma golden |
| `H32` | Lattices over Number Fields | `math/nf` (`NfLattice`: Dedekind pseudobases, genera, isometry, Kneser neighbors) | `MagmaLatNF` | Magma V2.30 golden + mass check |
| `H33` | Lattices with Group Action | `math/linalg` + `math/group` (`GLattice`: invariant forms, sublattices, Bravais) | `MagmaGLat` | GAP, PARI `qfauto`, Magma golden |
| `H34` | Quadratic Forms (Magma extensions) | `math/linalg` (`QuadForm`: Witt/Hasse over `Q`/`F_q`/`Q_p`/`K`, isometry) | `MagmaQuadForm` | PARI 2.19.1, Magma golden |
| `H35` | Binary Quadratic Forms (Magma extensions) | `math/nt` (`Qfb`: class group, fundamental/ambiguous forms, Weber) | `MagmaQuadBin` | PARI 2.19.1, FLINT |
| `H59`-`H60` | Introduction to Modules & Free Modules | `math/linalg` (`ModRng`: PID/Euclidean/general $R$-modules, submodules, quotients, Hom) | `MagmaModRng` | GAP, Singular, Magma golden |
| `H62` | Chain Complexes | `math/linalg` (`ChainComplex`: boundary maps, homology, chain maps, cones) | `MagmaModCpx` | Singular, Magma golden |
| `H63` | Multilinear Algebra | `math/linalg` (`Multilinear`: tensor spaces, derivations, centroids, nuclei, adjoints, homotopisms) | `MagmaTenSpc` | Magma V2.30 golden + self-check |
| `H157` | Enumerative Combinatorics | `math/nt` (`Comb`: extended Stirling, Bell, Catalan, Eulerian, multinomial, subsets/perms) | `MagmaEnumComb` | PARI 2.19.1, SymPy, FLINT |
| `H158` | Partitions, Words and Young Tableaux | `math/comb` (`Tableau`: skew/SYT/SSYT, RSK, Jeu de Taquin, evacuation, plactic) | `MagmaTableau` | SymPy, Magma golden |
| `H159` | Symmetric Functions | `math/comb` (`SymFn`: Schur/$e$/$h$/$p$/$m$, transitions, plethysm, Kostka, LR) | `MagmaAlgSym` | SymPy, Magma golden |
| `H160` | Incidence Structures and Designs | `math/comb` (`Design`: $t$-designs, BIBDs, Steiner, difference sets, resolutions, autos) | `MagmaDesign` | GAP (`design`), nauty/bliss, Magma golden |
| `H161` | Hadamard Matrices | `math/comb` (`Hadamard`: constructions, normalization, canonical form, 4-profiles, autos) | `MagmaHadamard` | nauty/bliss, Magma golden |
| `H162` | Graphs | `math/comb` (`AlgGraph` bridging `lib/graph` + `lib/graph/exact` + `GraphIso.canonicalNauty` + `math/group`) | `MagmaGraph` | NetworkX, nauty/bliss, GAP |
| `H163` | Multigraphs | `math/comb` (`AlgGraph` multigraph/multidigraph bridge over `lib/graph`) | `MagmaMultiGraph` | NetworkX, Magma golden |
| `H164` | Networks | `math/comb` (`AlgNetwork`: exact integer-capacity flow/cut/disjoint-paths over `lib/graph`) | `MagmaNetwork` | NetworkX, `lib/simplex`, Magma golden |
| `H165` | Linear Codes over Finite Fields | `math/code` (`LinCode`: BCH/RS/RM/Golay/QR/cyclic, Zimmermann min weight, weight dist, decode, autos, BKLC) | `MagmaCodeFld` | GAP (`GUAVA`), nauty/bliss, Magma golden |
| `H166` | Algebraic-Geometric Codes | `math/code` (`AgCode`: Goppa evaluation & differential codes over `math/funfield`) | `MagmaCodeAlG` | Magma V2.30 golden + Singleton/RR |
| `H167` | Low Density Parity Check Codes | `math/code` (`LdpcCode`: sparse over `lib/sparse/exact`, Gallager/Margulis, girth, BP decode) | `MagmaCodeLDPC` | Magma golden + syndrome check |
| `H168` | Linear Codes over Finite Rings | `math/code` (`RingCode`: over `Zn` & `GaloisRing`, Lee/Euclidean/Hamming weights, duals) | `MagmaCodeRng` | Magma V2.30 golden + MacWilliams |
| `H169` | Linear Codes over $\mathbb{Z}_4$ | `math/code` (`Z4Code`: Kerdock, Preparata, RM-$\mathbb{Z}_4$, Hadamard-$\mathbb{Z}_4$, Gray map, Lee dist, autos) | `MagmaCodeZ4` | Magma V2.30 golden + Gray isometry |
| `H170` | Additive Codes | `math/code` (`AddCode`: $K$-additive codes over $\mathbb{F}_{q^r}$, trace/symplectic/Hermitian duals, autos) | `MagmaCodeAdd` | Magma V2.30 golden + dual check |
| `H171` | Quantum Codes | `math/code` (`QuantumCode`: stabilizer & CSS codes, symplectic weights, min weight, BKQC) | `MagmaQECC` | Magma V2.30 golden + Pauli check |
| `H172` | Pseudo-Random Bit Sequences *(folded into Part XXI in V2.30)* | `math/code` (`Lfsr`: LFSRs, Berlekamp-Massey, shrinking/alternating-step, correlation, decimation; SHA-1 via `lib/digest`) | `MagmaPseudoRandom` | Magma golden + recurrence check |
| `H173` | Linear Programming | `math/polytope` (`LpBridge` over `lib/simplex`: exact rational, float, MILP, 0-1 LP, duals) | `MagmaLP` | SciPy (`linprog`/`milp`), Z3, Magma golden |

---

## Acyclic `library.build` Blueprint

```text
lib/math/linalg/library.build (extended in-place):
  requires collections random rational math/algebra math/nt math/poly math/realinf sparse/exact end
  (* VecSpace, PolarSpace, ModRng, ChainComplex, Multilinear, Lattice/QuadForm extensions *)

lib/math/comb/library.build (NEW):
  requires collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/group end
  (* Reuses lib/graph + GraphIso.canonicalNauty directly; ZERO lib/io *)

lib/math/code/library.build (NEW):
  requires collections random rational digest graph math/algebra math/nt math/poly math/linalg sparse/exact math/group math/funfield end
  (* Uses lib/sparse/exact for LDPC/sparse parity-check, lib/graph nauty for code autos, math/funfield for AG codes, lib/digest for SHA-1 *)

lib/compat/magma/discrete/library.build:
  requires collections random rational graph simplex math/algebra math/data math/nt math/poly math/realinf math/linalg sparse/exact math/group math/nf math/funfield math/polytope math/comb math/code end
```

*(Note: `GLattice` (`H33`) and `NfLattice` (`H32`) live cleanly in `lib/math/group` or `lib/math/nf` / a leaf module above `group` + `nf` so `lib/math/linalg` never cycles back to `group` or `nf`!)*

---

## Algorithmic Specifications by Subsystem

### 1. Vector Spaces, Polar Spaces, Free Modules, Chain Complexes & Multilinear Algebra (`H27`-`H30`, `H59`-`H60`, `H62`-`H63`)
- **Vector Spaces (`VecSpace`, `H29`) & Free Modules (`ModRng`, `H59`-`H60`):**
  Row-vector embedded & abstract spaces over any `FieldCtx` / `EuclideanCtx` /
  `RingCtx`, subspaces, sums, intersections, complements, quotients,
  coordinates, `homSpace`, dual spaces, direct sums, inner-product spaces,
  invariant factors & primary invariants over PIDs via `MatCtx.snfEuclidean`.
- **Polar Spaces (`PolarSpace`, `H30`):** Reflexive sesquilinear forms
  (symplectic, unitary with involution, symmetric/quadratic orthogonal over
  arbitrary `FieldCtx` including char $2$!), radical, **Witt decomposition** &
  Witt index, hyperbolic bases, maximal totally isotropic/singular subspaces,
  standard form transformation matrices (`transformForm`), and isometries.
- **Chain Complexes (`ChainComplex`, `H62`):** Graded complexes of free /
  finitely generated modules over `RingCtx`, boundary verification
  ($d_k \circ d_{k-1} = 0$), `homology` (`AbelianGroup` / `VecSpace`), chain
  maps, mapping cones, long exact sequences, and shifts.
- **Multilinear Algebra (`Multilinear`, `H63`):** Brooksbank-Wilson tensor
  spaces $V_1 \times \cdots \times V_v \to V_0$ (`Tensor`, `TensorSpace`),
  contractions, radicals, **derivations**, **centroid**, **nuclei** (left/mid/
  right), **adjoint algebra**, homotopisms & isotopisms, and orthogonal /
  Tucker / central decompositions (directly serving $p$-group isomorphism and
  non-associative algebras!).

### 2. Lattices & Quadratic Forms Extensions (`H31`-`H35`)
- **Lattices (`Lattice`, `H31`):** Adds **Voronoi cell** computation (via
  relevant vectors / `Polytope`), **local & global Conway-Sloane genus
  symbols**, **Smith-Minkowski-Siegel mass formula**, **Kneser $p$-neighbor
  method** (`neighbours`, `genusRepresentatives` verified against exact mass!),
  root lattices ($A_n, D_n, E_6, E_7, E_8$, Leech $\Lambda_{24}$), sublattices,
  overlay lattices, and rational lattices.
- **Number-Field & Group-Action Lattices (`NfLattice`, `GLattice`, `H32`-`H33`):**
  Kirschmer's Hermitian/quadratic lattices over Dedekind orders $\mathcal{O}_K$
  (pseudobases, local Jordan decompositions, genus, Kneser neighbors, mass
  check, isometry); Plesken-Souvignier $G$-invariant lattices (`invariantForms`,
  `sublattices` via MeatAxe minimal submodules, `bravaisGroup`).
- **Quadratic Forms (`QuadForm`, `H34`):** Extends `QuadForm` over finite
  fields $\mathbb{F}_q$, local fields $\mathbb{Q}_p$, and number fields $K$:
  diagonalization, Arf invariant (char 2), **Hasse-Witt invariants**,
  Hasse-Minkowski local-global isometry test (`isIsometric`), and isotropic
  subspaces.

### 3. Algebraic Combinatorics, Designs, Hadamard & Graph/Network Bridges (`lib/math/comb`, `H157`-`H164`)
- **Partitions, Words & Young Tableaux (`Tableau`, `H158`):** Standard,
  semistandard, and skew Young tableaux, hook-length formula, **Robinson-
  Schensted-Knuth (`rsk`)** correspondence (both insertion & inverse!),
  **Jeu de Taquin** rectification, **Sch\"utzenberger evacuation**, and
  plactic monoid equivalence.
- **Symmetric Functions (`SymFn`, `H159`):** All five classical bases
  (Schur $s_\lambda$, elementary $e_\lambda$, complete homogeneous $h_\lambda$,
  power-sum $p_\lambda$, monomial $m_\lambda$) over any commutative `RingCtx`,
  exact transition matrices (Jacobi-Trudi, Kostka numbers $K_{\lambda\mu}$,
  Murnaghan-Nakayama), Hall inner product, **Littlewood-Richardson rule**
  (`s_\mu s_\nu = \sum c^\lambda_{\mu\nu} s_\lambda`), **plethysm**
  $f[g]$, and Frobenius characteristic map bridging directly to Pillar 2's
  `SymRep`!
- **Incidence Structures, Designs & Hadamard (`Design`, `Hadamard`, `H160`-`H161`):**
  - General incidence structures, $t$-$(v, k, \lambda)$ designs, BIBDs,
    Steiner triple/quadruple systems, Witt designs ($S(5,8,24)$, $S(5,6,12)$),
    difference sets, derived/residual/complementary/dual designs, block &
    incidence graphs, parallel classes & resolutions, **automorphism groups &
    isomorphism via `lib/graph`'s `GraphIso.canonicalNauty` -> `PermGroup`!**
  - Hadamard matrices: Sylvester, Paley I/II, Williamson constructions,
    `isHadamard`, normalization, **McKay graph-reduction canonical form &
    equivalence / automorphism group** via `GraphIso.canonicalNauty`, and
    4-profiles.
- **Graphs, Multigraphs & Networks (`AlgGraph`, `AlgNetwork`, `H162`-`H164`):**
  Zero duplication of `lib/graph`! Thin algebraic layer wrapping `lib/graph`
  + `lib/graph/exact` to add: **1-based Magma vertex view**, `PermGroup`
  automorphism groups directly from `GraphIso.canonicalNauty` (converting
  0-based `int vector` generators -> 1-based right-action `Perm.t`!), Cayley
  & Schreier graphs from `lib/math/group`, strongly regular / distance-regular
  checks, **Tutte & chromatic polynomials** (deletion-contraction with
  chordal/biconnected memoization), multigraph/multidigraph planar/triconnected
  views, and **exact integer-capacity Dinic max-flow / min-cut / edge-disjoint
  paths (`AlgNetwork`)** (avoiding `lib/graph`'s binary64 `real` capacities!).

### 4. Coding Theory, Quantum Codes, LFSRs & Linear Programming (`lib/math/code`, `H165`-`H173`)
- **Linear Codes over $\mathbb{F}_q$ (`LinCode`, `H165`):** Generator &
  parity-check matrices in standard form (row-vector convention!), dual,
  puncture, shorten, extend, Plotkin $(u|u+v)$, direct sum; algebraic code
  families (Hamming, Simplex, Golay $G_{23}/G_{24}/G_{11}/G_{12}$, cyclic,
  BCH, Reed-Solomon, Reed-Muller, Quadratic Residue, classical Goppa,
  constacyclic); **Brouwer-Zimmermann minimum weight algorithm** (with
  information-set enumeration & lower-bound pruning), weight enumerator &
  **MacWilliams identity**, syndrome & Berlekamp-Massey/Sugiyama/Guruswami-
  Sudan decoding, **Leon / nauty code automorphism group & monomial
  equivalence** (`GraphIso.canonicalNauty` -> `PermGroup`), Singleton/Hamming/
  Plotkin/Griesmer/GV bounds, and compact built-in BKLC table +
  `MathTables.bklcHook`.
- **Algebraic-Geometric Codes (`AgCode`, `H166`):** Goppa evaluation codes
  $C_{\mathcal{L}}(D, G)$ and differential codes $C_\Omega(D, G)$ built
  directly over Pillar 5's `AlgFunField` + `Places` + `RiemannRoch`, designed
  minimum distance, Hermitian/Klein-quartic/Suzuki codes, and Feng-Rao /
  Skorobogatov-Vl\u{a}du\c{t} decoding.
- **LDPC Codes (`LdpcCode`, `H167`):** Sparse parity-check matrices in
  `SparseExactCore.csr`, Gallager/Margulis/QC-LDPC ensembles, Tanner-graph
  girth & density (via `lib/graph`), and iterative sum-product / min-sum
  belief-propagation decoding (`LDPCDecode`, explicit iteration cap).
- **Ring, $\mathbb{Z}_4$, Additive & Quantum Codes (`H168`-`H171`):**
  - `RingCode` (`H168`): linear codes over `Zn` and Pillar 0's `GaloisRing`
    $\operatorname{GR}(p^k, r)$ (row-Howell standard form, Hamming/Lee/
    Euclidean weight distributions, duals).
  - `Z4Code` (`H169`): Kerdock, Preparata, $\mathbb{Z}_4$-Reed-Muller,
    $\mathbb{Z}_4$-Hadamard codes, exact **Gray map** $\mathbb{Z}_4^n \to
    \mathbb{F}_2^{2n}$, Lee weight enumerator, $\mathbb{Z}_4$ automorphism
    group, and permutation decoding.
  - `AddCode` (`H170`): $K$-additive codes over $\mathbb{F}_{q^r}$ with trace,
    symplectic, and Hermitian inner products, duals, weight distributions,
    and automorphism groups.
  - `QuantumCode` (`H171`): **Calderbank-Rains-Shor-Sloane stabilizer codes**
    over $\mathbb{F}_2$ and $\mathbb{F}_q$ (symplectic self-orthogonal additive
    codes over $\mathbb{F}_{q^2}$), **CSS construction**, quasi-cyclic quantum
    codes, symplectic weight enumerators ($A(z), B(z)$), exact quantum minimum
    distance (Zimmermann on $C^\perp \setminus C$), and built-in small BKQC
    tables.
- **Pseudo-Random Bit Sequences (`Lfsr`, `H172`):** LFSR stepping & full
  sequence generation over $\mathbb{F}_q$, **Berlekamp-Massey** linear
  complexity & minimal connection polynomial, shrinking & alternating-step
  generators, periodic auto/cross-correlation, decimation, and SHA-1 digest
  bridging directly to Rune's existing `lib/digest`!
- **Linear Programming (`LpBridge`, `H173`):** Thin wrapper in
  `lib/math/polytope` directly over Rune's existing `lib/simplex`
  (`RationalSimplex` & `FloatSimplex`) exposing Magma's `LPProcess`,
  `MaximalSolution`, `MinimalSolution`, `MaximalIntegerSolution`,
  `MinimalIntegerSolution`, `MaximalZeroOneSolution`, dual shadow prices, and
  tableau status cleanly with zero LP duplication.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Primary Local Offline Oracles:**
  - **GAP 4.12.1** (+ `GUAVA`/`forms`/`design`): vector spaces, polar spaces,
    linear codes, designs, automorphism groups.
  - **nauty (`dreadnaut`) & bliss**: graph, design, Hadamard, and code
    canonical forms & automorphism group orders.
  - **NetworkX, SymPy, SciPy, Z3**: graphs/flows/chromatic polys, tableaux/RSK/
    symmetric functions/LR coefficients, LP/MILP (`scipy.optimize.milp` + Z3).
  - **PARI/GP 2.19.1 & FLINT 3**: matrices, lattices, quadratic forms, `Qfb`,
    enumerative combinatorics.
- **Magma V2.30 Golden Fixtures (`tests/external/magma/golden/discrete.json`):**
  Kneser lattice genera & mass, number-field lattices, Brooksbank-Wilson
  tensor centroids/nuclei, plethysm, Witt designs, Hadamard 4-profiles,
  Brouwer-Zimmermann minimum weights, AG Goppa codes, $\mathbb{Z}_4$ Kerdock/
  Preparata Gray maps, quantum stabilizer codes, LFSR correlation.
- **Self-Verifiers:** MacWilliams identity for linear/ring/additive/quantum
  codes; Gray-map Lee-to-Hamming isometry; stabilizer Pauli commutation
  ($H_x H_z^T + H_z H_x^T = 0$); RSK round-trip bijection; $H H^T = n I$ for
  Hadamard; max-flow = min-cut & flow conservation; LP primal-dual strong
  duality; Smith-Minkowski-Siegel mass formula for lattice genera.
- **16 MiB Bomb Bounds:** Oversized Zimmermann minimum-weight searches,
  high-degree plethysms, huge Kneser genus enumerations, and giant MILP trees
  terminate cleanly under budget inside 16 MiB fixed heap.

---

## Milestone DAG (`P8.M0`-`P8.M9`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P8.M0** | Draft and verify verbatim extended `lib/math/linalg/*_sig.sml`, `lib/math/{comb,code}/*_sig.sml`, and `lib/compat/magma/discrete/*_sig.sml` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7` |
| **P8.M1** | `lib/math/linalg` extensions: `SparseMatBridge` (`H28`), `VecSpace` (`H29`), `PolarSpace` (`H30`), `ModRng` (`H59`-`H60`), `ChainComplex` (`H62`), `Multilinear` (`H63`) | `P8.M0` |
| **P8.M2** | Lattices & forms extensions: `Lattice` Voronoi/Genus/Neighbours (`H31`), `QuadForm` over $\mathbb{F}_q/\mathbb{Q}_p/K$ (`H34`), `Qfb` extensions (`H35`), `GLattice` (`H33`), `NfLattice` (`H32`) | `P8.M1`, `P1.M3`, `P5.M2` |
| **P8.M3** | `lib/math/comb` tableaux & symmetric functions: `Comb` ext (`H157`), `Tableau` (`H158`: RSK, Jeu de Taquin, plactic), `SymFn` (`H159`: 5 bases, LR, plethysm) | `P8.M0` |
| **P8.M4** | `lib/math/comb` structures & graphs: `Design` (`H160`), `Hadamard` (`H161`), `AlgGraph` & `AlgNetwork` over `lib/graph` + `GraphIso.canonicalNauty` (`H162`-`H164`) | `P8.M3`, `P1.M1` |
| **P8.M5** | `lib/math/code` linear & sparse codes: `LinCode` (`H165`: families, Zimmermann, MacWilliams, decode, autos, BKLC), `LdpcCode` (`H167`), `Lfsr` (`H172`) | `P8.M1`, `P8.M4` |
| **P8.M6** | `lib/math/code` advanced codes: `RingCode` (`H168`), `Z4Code` (`H169`), `AddCode` (`H170`), `QuantumCode` (`H171`), `AgCode` (`H166` over `math/funfield`) | `P8.M5`, `P5.M5` |
| **P8.M7** | `LpBridge` (`H173` over `lib/simplex`) + basic ring Magma wrapper completeness (`H18`-`H22`, `H26`, `H27`) | `P8.M1` |
| **P8.M8** | Typed `lib/compat/magma/discrete` facade (`MagmaRing`, `MagmaMat`, `MagmaSMat`, `MagmaModTupFld`, `MagmaFldForms`, `MagmaLat*`, `MagmaQuad*`, `MagmaModRng`, `MagmaModCpx`, `MagmaTenSpc`, `MagmaEnumComb`, `MagmaTableau`, `MagmaAlgSym`, `MagmaDesign`, `MagmaHadamard`, `MagmaGraph`, `MagmaMultiGraph`, `MagmaNetwork`, `MagmaCode*`, `MagmaQECC`, `MagmaPseudoRandom`, `MagmaLP`) | `P8.M2`, `P8.M4`, `P8.M6`, `P8.M7` |
| **P8.M9** | Pillar 8 vertical-slice verification gate: GAP/nauty/bliss/NetworkX/SymPy/SciPy/Z3/PARI/Magma-golden `magmaconf`, `props.sml`, 16 MiB bombs, `runedoc`, `make check-docs` | `P8.M8` |
