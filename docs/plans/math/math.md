# Overall Design: Rune's Mathematical Libraries

Architecture, global mathematical conventions, and standing design principles
for Rune's three-layer mathematical ecosystem, established during the
2026-12-20 PARI/GP `/grill-me` review ([pari.md](pari.md)), evolved during
the 2026-12-29 Magma V2.30 `/grill-me` review ([magma.md](magma.md)), and
extended to full numerical, optimization, PDE/ODE, statistical, and financial
computing during the 2026-12-30 NAG Mark 31.1 `/grill-me` review
([nag.md](nag.md)), and completed for discrete/combinatorial optimization,
CP-SAT, FlatZinc, MathOpt, and vehicle routing during the 2026-12-31 Google
OR-Tools v10.0 `/grill-me` review ([or-tools.md](or-tools.md)).

## Three-Layer Mathematical Architecture

Rune's mathematical ecosystem is organized into three strictly layered tiers
with acyclic dependencies:

1. **Layer 1 -- Domain-Specific Algorithmic Libraries (`lib/math/*`, plus Tier-A `lib/rational` and pure lightweight solver cores `lib/sparse/exact`, `lib/logic/rewrite`, `lib/graph`, `lib/simplex`):**
   A coherent, strictly acyclic suite of 100% pure-SML '97 libraries
   implementing high-performance mathematical algorithms and data structures
   over Rune's GMP-backed `IntInf` (zero `_prim`, zero C FFI, zero graphics,
   zero `io`/`compress` outside `lib/math/data`, Rune-only; `lib/rational`
   remains Tier-A 6-host portable at `lib/rational`). Counterparts outside Rune
   include PARI/GP, Magma, FLINT/Arb/Calcium, GAP, Singular, Normaliz,
   Polymake, BLAS/LAPACK, NAG, CPLEX, and NumPy/SciPy.

   **Core & Algebraic Foundations:**
   - `lib/math/algebra` -- core algebraic signature hierarchy (`EQ_TYPE` through
     `UFD`, `PID`, `DEDEKIND_DOMAIN`, `LOCAL_RING`, `VALUED_FIELD`,
     `NEAR_FIELD`), first-class runtime domain dictionaries (`RingCtx` v2:
     `ring_ctx`, `ring_caps`, `integral_domain_ctx`, `ufd_ctx`, `pid_ctx`,
     `euclidean_ctx`, `dedekind_ctx`, `field_ctx`, `ordered_field_ctx`,
     `finite_field_ctx`, `valued_field_ctx`, `group_ctx`, `module_ctx`,
     `algebra_ctx`), first-class morphisms (`MathMap`: `map`, `hom`, `iso`),
     `Zn`, Conway-default `FiniteField`, finitely generated `AbelianGroup`,
     right-action `Perm`, `GaloisRing`, constructive `AlgClosure`, `ValRing`,
     `NearField`, `MathBits`, `MathError`, and `MathBudget`.
   - `lib/math/data` -- pure-hook isolation boundary (`MathData`, `MathTables`)
     handling all bounded plain/binary/`.gz` external dataset I/O (PARI data
     packages, Conway polynomials, GAP group libraries, BKLC code bounds,
     PALP/Kreuzer-Skarke reflexive polytopes, LMFDB JSON/TSV tables) so every
     core `lib/math/*` library remains 100% I/O-free.
   - `lib/math/float` -- zero-`tensor`, unboxed-`RealVector` IEEE-754 binary64
     numerical core (`FloatConst`, `DotAcc`, `Complex`, `Special` covering NAG
     `S01`-`S22`, `PolyRoots`, `RootFind`, `Series`, `NumDiff`, `Integrate`
     1D/multi-D/Smolyak/QMC, `Optimize`, `Spline`, `Ode`); statistical modeling
     lives in `lib/stats` (+ zero-`tensor` `lib/stats/core` and shared
     `lib/stats/multivar`), dense/randomized numerical linear algebra in
     `lib/tensor` (`Blas`, `Lapack`, `RandLinAlg`), sparse solvers/FEAST in
     `lib/sparse`, FFT/FGT/3D wavelets in `lib/fft`, option pricing in
     `lib/finance` (`OptionPricing`), and PRNG engines/QMC in `lib/random`.
   - `lib/math/realinf` -- arbitrary-precision dyadic floats (`BigFloat`),
     certified Arb-style balls (`Mag`, `RealBall`, `ComplexBall`), constants,
     elementary & special functions (`SpecialBall`), power series (`BallSeries`),
     arbitrary-precision linear algebra + LLL/PSLQ (`BallLinAlg`), certified
     calculus (`BallCalc`), numerical analysis (`BallAnalysis`), analytic
     Dokchitser/Molin $L$-series core (`LSeries`), demand-driven computable
     reals/complexes (`RealInf`, `ComplexInf`), and REPL printers
     (`RealInfRepl`).

   **Number Theory, Polynomials, Local/Global Fields & Linear/Multilinear Algebra:**
   - `lib/math/nt` -- primes, APR-CL/ECPP certificates, integer factoring
     (Rho/SQUFOF/ECM/MPQS), arithmetic functions, Dirichlet series,
     $(\mathbb{Z}/N\mathbb{Z})^\times$ & Conrey Dirichlet characters,
     enumerative combinatorics, lazy mathematical streams, and binary quadratic
     forms (`Qfb`).
   - `lib/math/poly` -- univariate & multivariate polynomials, rational
     functions, formal power/Laurent/Puiseux/lazy/algebraic series, Newton
     polygons, finite-field & $\mathbb{Z}[x]$/$K[x_1,\dots,x_n]$ factorization,
     Sturm/VCA real roots, Sch\"onhage complex roots, special/class/modular
     polynomials, and runtime-context Groebner bases (`Groebner`, `GroebnerCtx`).
   - `lib/math/padic` -- $p$-adic rings/fields $\mathbb{Q}_p$, general
     unramified/ramified local extensions (`LocalField`), $p$-adic slope rings,
     Teichm\"uller lifts, $p$-adic transcendental/Gamma functions, Montes/Round-4
     factorization, local Galois groups & local Galois/Weil-Deligne
     representations.
   - `lib/math/linalg` -- exact dense/modular linear algebra over $\mathbb{Z}$,
     $\mathbb{Q}$, $\mathbb{Z}/d\mathbb{Z}$, $\mathbb{F}_q$, and Euclidean
     domains (row HNF, ascending SNF, left kernels, Frobenius/PrimaryRational/
     Jordan/Hessenberg, Pfaffian), exact sparse linear algebra bridge over
     `lib/sparse/exact`, vector spaces & free/Dedekind modules, polar/
     sesquilinear spaces, multilinear tensor spaces (centroids/nuclei/
     derivations), row-basis lattices (LLL/L$^2$/BKZ/Seysen, Fincke-Pohst,
     Plesken-Souvignier, Kneser neighbours, genus, lattices over number fields
     & with group action), and quadratic forms (Simon `qfsolve`/`qfparam`,
     Witt/Hasse invariants).
   - `lib/math/nf` -- algebraic number fields (`Nf`), Dedekind ideals (`Ideal`),
     Buchmann class/unit groups with unconditional certification (`Bnf`),
     quadratic & cyclotomic fields, Thue equations (`Thue`), relative
     extensions & Dedekind pseudo-matrices (`Rnf`), ray class groups & Class
     Field Theory (`Bnr`, Kummer, Stark), Galois groups (`Galois`, Fieker-Kl\"uners),
     \'etale algebras over $\mathbb{Q}$ (`EtaleAlg`), Hecke Grossencharacters
     (`GChar`), Artin representations (`ArtinRep`), and field tables (`NfTables`).
   - `lib/math/funfield` -- rational & algebraic function fields $F/k(x)$
     (finite/infinite maximal orders, places, valuations, divisors, Hess
     Riemann-Roch spaces, differentials, class/unit groups, global function
     field CFT, Witt vectors, Artin-Schreier-Witt extensions, rank-1 Drinfeld
     & Carlitz modules).

   **Group Theory, Non-Commutative Algebras, Representation Theory & Lie Theory:**
   - `lib/math/group` -- finite & infinite groups: permutation groups
     (Schreier-Sims BSGS, backtrack, subgroup lattice, conjugacy, automorphisms),
     matrix groups over finite/infinite/$\mathbb{Q}$/$\mathbb{Z}$ fields
     (Aschbacher/Composition Tree, Polenta), soluble/PC groups & infinite
     polycyclic groups, black-box/SLP/almost-simple groups, free & finitely
     presented groups (Todd-Coxeter, Reidemeister-Schreier, Tietze, quotients),
     braid groups (Garside/BKL), dedicated free-monoid/group string rewriting
     & automatic/hyperbolic groups (KBMAG), FP semigroups/monoids, group
     cohomology ($H^0, H^1, H^2$ & extensions), and group databases via
     `MathTables`.
   - `lib/math/ncalg` -- finite-dimensional general, structure-constant,
     associative (`AssocAlg`, split out from `lib/math/csa` with zero
     `lib/math/nf` dependency), matrix, group, basic/quiver (projective
     resolutions, Ext/Tor, $A_\infty$), finitely presented (non-commutative
     Groebner/PBW), involution ($*$-algebras), Clifford, and non-associative
     (composition/octonion/Jordan) algebras.
   - `lib/math/rep` -- $K[G]$-modules & $A$-modules (Holt-Rees MeatAxe,
     indecomposables, Hom/tensor/induction), ordinary & Brauer character tables
     (Dixon-Schneider, Schur indices), symmetric group Specht representations,
     mod-$p$ $(\varphi,\Gamma)$/Breuil-Kisin Galois representations, and
     abstract group representations.
   - `lib/math/lie` -- Cartan/Coxeter systems, root systems & root data,
     Coxeter & real/complex reflection groups, reductive algebraic groups,
     semisimple/reductive/solvable/FP Lie algebras, Kac-Moody algebras,
     quantized universal enveloping algebras (quantum groups & Lusztig
     canonical bases), groups of Lie type (Chevalley/twisted), and
     highest-weight / Weyl / Freudenthal / crystal representations.

   **Commutative Algebra, Algebraic/Arithmetic Geometry & Modular Forms:**
   - `lib/math/commalg` -- Faug\`ere $F_4$, FGLM, Groebner walk, Hilbert-driven
     Groebner bases, polynomial ideal theory (GTZ/SY primary decomposition,
     radical, saturation, colon, normalization, triangular sets), local
     polynomial rings (Mora standard bases), affine algebras (Noether
     normalization), graded/free modules (syzygies, minimal free resolutions,
     Betti tables, Ext/Tor), finite & reductive invariant theory (Molien,
     primary/secondary invariants, Derksen), and differential rings/operators.
   - `lib/math/scheme` -- affine/projective/weighted/product schemes, coherent
     sheaves & cohomology, general algebraic curves (singularities, places,
     Riemann-Roch, canonical maps, Weierstrass points, parametrization),
     resolution graphs & splice diagrams, algebraic surfaces (Kodaira-Enriques,
     Del Pezzo, K3, formal desingularization), numerical Riemann surfaces
     (period matrices, Abel-Jacobi), Hilbert series of polarised varieties, and
     toric varieties.
   - `lib/math/csa` -- central simple, cyclic, and quaternion algebras over
     global fields (number fields and function fields), local Hasse invariants,
     Schur index, splitting, Skolem-Noether, maximal & Eichler orders, left
     ideal classes, and lattices.
   - `lib/math/curve` -- rational curves & conics, elliptic curves over
     $\mathbb{Q}, K, \mathbb{F}_q, F(t), \mathbb{R}, \mathbb{C}, \mathbb{Q}_p$
     (Tate reduction, SEA/Satoh/Kedlaya, pairings, V\'elu isogenies, heights,
     BSD, Heegner, 2/3/4/8-descent, Cassels-Tate, $S$-integral points, Cremona
     `EllDb`), genus-1 models (degrees 2-5), plane quartics (genus-3,
     Dixmier-Ohno), hyperelliptic curves & Jacobians (Liu reduction, Igusa/
     Shioda, Cantor arithmetic, Kedlaya-Harvey, 2-Selmer, Chabauty-Coleman,
     Richelot isogenies, Kummer surfaces), modular curves $X_0(N)/X_1(N)$, and
     Shimura curves / arithmetic Fuchsian groups.
   - `lib/math/modform` -- congruence subgroups of $\mathrm{PSL}_2(\mathbb{R})$,
     classical & half-integral modular forms, modular symbols & Pollack-Stevens
     overconvergent $p$-adic $L$-functions, Brandt modules, supersingular
     modules, modular abelian varieties (`ModAbVar`), Hilbert modular forms,
     Bianchi modular forms, algebraic/orthogonal/unitary modular forms, and
     admissible representations of $\mathrm{GL}_2(\mathbb{Q}_p)$.
   - `lib/math/lfun` -- general motivic/automorphic $L$-functions (`LFun`) and
     hypergeometric motives (`Hgm`).

   **Topology, Discrete Geometry, Algebraic Combinatorics & Coding Theory:**
   - `lib/math/topology` -- abstract simplicial complexes, chain complexes,
     boundary matrices, and integral/field homology & cohomology.
   - `lib/math/polytope` -- exact rational convex polytopes, cones, and
     polyhedra (vertices/facets, Ehrhart polynomials, lattice points,
     triangulations, polar duality, reflexive/Fano polytopes, bridged to
     `lib/simplex` for exact rational LP/MILP), plus finite projective/affine
     planes and Buekenhout-Tits incidence/coset geometries.
   - `lib/math/comb` -- partitions, words, Young tableaux (RSK, Jeu de Taquin,
     plactic monoid), symmetric functions (Schur/elementary/homogeneous/
     power-sum/monomial, plethysm, Kostka, Littlewood-Richardson), incidence
     structures & $t$-designs, Hadamard matrices, and algebraic graph/multigraph/
     network bridges over `lib/graph` (automorphism groups via `GraphIso.canonicalNauty`
     + `lib/math/group`, Cayley/strongly-regular graphs, Tutte/chromatic
     polynomials, exact integer capacities).
   - `lib/math/code` -- linear codes over $\mathbb{F}_q$ (BCH, RS, RM, Golay,
     cyclic, QR, Zimmermann minimum weight, weight enumerators, MacWilliams,
     decoding, automorphism groups, BKLC hook), algebraic-geometric Goppa codes
     over `lib/math/funfield`, LDPC codes, linear codes over finite rings &
     $\mathbb{Z}_4$ (Kerdock, Preparata, Gray maps), additive codes, quantum
     stabilizer & CSS codes, and pseudo-random bit sequences / LFSRs /
     Berlekamp-Massey.

   **Numerical Analysis, Differential Equations, PDEs & Optimization (Tensor/Sparse-Backed, `<Lib>Error` + `<Lib>Limits`):**
   - `lib/math/interp` -- 1D advanced interpolation (barycentric, Floater-Hormann,
     Hermite), 2D/nD gridded interpolation, 2D/3D/nD scattered data (Renka
     modified Shepard, RBF, Delaunay/Clough-Tocher/natural-neighbor), FITPACK
     weighted LS & smoothing B-spline curves/surfaces, 1D/2D Chebyshev series,
     $L_1$/$L_\infty$ minimax Remez, and Robust Pad\'e / AAA rational
     approximation (`InterpError`/`InterpLimits`, zero `lib/io`).
   - `lib/math/diffeq` -- high-order explicit RK (`DOP853`), Adams-Bashforth-
     Moulton, stiff BDF (1-5) & Radau IIA (dense/banded/sparse/JFNK Jacobians,
     mass matrices, events), index-1/2/3 DAEs (DASSL/Radau), BVPs (Lobatto IIIA
     collocation, deferred-correction FD, shooting), regular/singular Sturm-
     Liouville Pr\"ufer eigensolvers, and Fredholm/Volterra/weakly-singular
     Abel integral equations (`DiffEqError`/`DiffEqLimits`, zero `lib/io`).
   - `lib/math/pde` -- 1D/2D Method of Lines (FD, Chebyshev $C^0$, Keller box,
     moving mesh, ALUGR), 1D hyperbolic Riemann solvers (Roe/Osher/HLL/MUSCL/
     WENO5), 2D/3D elliptic (FFT fast Poisson, SIP, multigrid), 2D P1/P2 FEM
     assembly over `lib/geom2d`/`lib/mesh`, and 1D Black-Scholes PDE
     (`PdeError`/`PdeLimits`, zero `lib/io`).
   - `lib/math/opt` (+ `lib/math/opt/io` I/O & Protobuf boundary) -- dual API
     pairing a composable immutable `OptModel` builder (backing both NAG NOMS
     and OR-Tools MathOpt/MPSolver with indicators, SOS1/SOS2, prioritized
     multi-objectives, incremental edits, warm hints, callbacks, and `OptIis`)
     with direct typed solvers and `Autograd` hooks: sparse LP (presolve,
     primal/dual revised simplex, sifting, warm-start, decomposition, Mehrotra
     IPM), matrix-free `OptPdlp` (PDHG), QP/QCQP/SOCP, SDP/BMI-SDP, sparse
     NLP, NLLS, DFO, global optimization, branch-and-cut MILP, MINLP,
     `PiecewiseLinear`, `.lp`/`.sol`/`.mps`/`MPModelProto`/`ModelProto` codecs
     (`OptError`/`OptLimits`, core 100% free of `lib/io`).
   - `lib/math/cpsat` (+ `lib/math/cpsat/io` I/O & Protobuf boundary) -- pure
     Lazy-Clause-Generation hybrid CP-SAT solver (`CpModel`, `CpModelChecker`,
     `CpPresolve` w/ `GraphIso.canonicalNauty` symmetries & orbitopes,
     warm-started LP cutting planes, explaining global/scheduling/2D/routing
     propagators, deterministic interleaved portfolio with Core-Guided OLL,
     LNS/RINS, Feasibility Pump, Violation-LS, UNSAT assumption cores), `Bop`
     0-1 portfolio optimizer, and complete `FlatZinc` 2.0 lexer/parser/flattener/
     checker (`CpSatError`/`CpSatLimits`, core 100% free of `lib/io`).
   - `lib/math/routing` (+ `lib/math/routing/io` I/O & Protobuf boundary) --
     vehicle routing engine covering TSP/CVRP/VRPTW/PDPTW (LIFO/FIFO,
     disjunctions, driver breaks, soft & PWL cumul costs, 15 first-solution
     strategies, 15+ local-search neighborhoods, GLS/Tabu/SA/ILS, exact CP-SAT
     `RoutingSat`, TSPLIB/CVRPLIB/Solomon/Li-Lim/TSPTW/PDTSP/CARP codecs, and
     independent `RoutingChecker`, core 100% free of `lib/io`).
   - `lib/math/combopt` (+ `lib/math/combopt/io` I/O & Protobuf boundary) --
     unified acyclic multi-backend `OptDispatch` over `OptModel.t` (13 backends
     + immutable incremental warm-start sessions + network-flow LP detection)
     and combinatorial OR solvers: multi-dimensional exact `IntInf` `Knapsack`
     (6 algorithms), weighted & capacitated `SetCover` (incl. Caprara-Fischetti-
     Toth Lagrangian dual), Brandao-Pedroso Arc-Flow & 2D `BinPack`, JSSP/FJSSP/
     RCPSP/Course `Schedule`, `Qap` (exact & Robust Tabu), and Beasley/Rail/VBP/
     PSPLIB/Taillard/QAPLIB codecs (core 100% free of `lib/io`).

   **Shared Pure Lightweight Cores Outside `lib/math/*`:**
   - `lib/stats/multivar` -- shared pure classical multivariate statistics &
     regularized linear modeling core (PCA, FA + rotations, CCA, MDS,
     Procrustes, LDA/QDA, K-Means/Hierarchical/GMM, Qi-Sun Nearest Correlation,
     Ridge/Lasso/LARS) consumed by both `lib/stats` and `lib/ml` with zero
     duplicated kernels.
   - `lib/random` -- pure immutable `Random` (SplitMix64), `RandomEngine`
     (MT19937-64, MRG32k3a, Wichmann-Hill, NagBasic, PCG64, Xoshiro256++,
     skip-ahead & leapfrog), and `Qmc` (Sobol w/ Joe-Kuo, Halton, Faure,
     Niederreiter, Owen scrambling, Latin Hypercube).
   - `lib/sparse/exact` -- pure zero-`io`/zero-`pretty`/zero-`tensor` exact
     sparse linear algebra over `RingCtx` extracted from `lib/sparse` (CSR/CSC,
     Markowitz LU, structured GE, Wiedemann, 64-bit GF(2) Block Wiedemann,
     Dixon lifting, sparse HNF/SNF).
   - `lib/logic/rewrite` and `lib/logic/sat` -- pure zero-`bdd`/zero-`dot`/
     zero-`io` first-order term rewriting (`lib/logic/rewrite`) and CDCL SAT,
     Pseudo-Boolean, Core-Guided OLL MaxSAT, and RUP/DRAT/LRAT proof checker
     (`lib/logic/sat`) extracted from `lib/logic`.
   - `lib/graph` (+ `lib/graph/exact`) and `lib/simplex` -- lightweight
     existing libraries reused directly by `lib/math/comb`, `lib/math/polytope`,
     and Magma Optimization (`H173`) without duplication.

2. **Layer 2 -- Symbolic Mathematics (`lib/symbolic`, future roadmap):**
   A Rune/SML '97 library for symbolic expressions, simplification, symbolic
   differentiation/integration (Risch), Calcium-style exact algebraic/
   transcendental zero-equivalence, and equation solving, deferring numeric and
   algebraic heavy lifting to Layer 1 (`lib/math/*`) and `lib/logic`. Counterpart
   outside Rune: SymPy.

3. **Layer 3 -- Interactive Computer Algebra System (`src/rsym`, future roadmap):**
   A user-friendly interactive CAS over `lib/symbolic` and Layer 1 `lib/math/*`
   with rich REPL / Jupyter / MathML / plotting ergonomics and interactive
   automatic coercion. Counterparts outside Rune: Wolfram Mathematica and
   SageMath.

## Global Layer 1 Mathematical Conventions

To keep Rune's Layer 1 ecosystem completely uniform across PARI, Magma, GAP,
Singular, FLINT, and future SageMath-class ports (zero split-brain between
column-oriented and row-oriented libraries), Layer 1 adopts the **Magma / GAP
row-vector and right-action algebraic conventions globally** (refactored
uniformly in Magma Pillar 0, with `lib/compat/pari` cleanly adapting back to
PARI/GP conventions and `pariconf` proving zero regressions):

- **Permutations (`Perm`):** 1-based points `{1, ..., n}` with **right-action
  multiplication** `i^(p * q) = (i^p)^q = q(p(i))` (`compose (p, q)`),
  conjugation `g^-1 * p * g`, and commutator `p^-1 * q^-1 * p * q` (with
  explicit `composeLeft` retained for PARI compatibility).
- **Matrices & Subspaces (`IntMat`, `RatMat`, `MatCtx`, `SparseExactCore`):**
  SML-native **0-based** indexing `(row, col)` with **row-vector** action
  `v * A`: `hnf` is **row** Hermite Normal Form (`T * A = H`), `snf` /
  `elementaryDivisors` are in **ascending** divisibility order
  `d_1 | d_2 | ... | d_k` (followed by zeros in `snf`), `ker` / `kerInt` is
  the **left** kernel `{v : v * A = 0}` as rows, `image` is the **row space**,
  and `solveOpt` solves `X * A = B` (with explicit `colHnf`, `rightKer`,
  `colSpace`, `solveRightOpt` helpers available where column orientation is
  needed).
- **Lattices (`Lattice`):** **Row-basis** vectors (`G = B * B^T`, reduction
  `T * B` and `T * G * T^T`, norm `v * G * v^T`, automorphisms
  `U * G * U^T = G`).
- **Abelian Groups (`AbelianGroup`):** Finitely generated abelian groups
  $\mathbb{Z}^r \oplus \bigoplus \mathbb{Z}/d_i\mathbb{Z}$ with explicit
  `freeRank : int` and **ascending** torsion invariants `1 < d_1 | ... | d_k`.
- **Finite Fields (`FiniteField`):** **Conway polynomials** by default
  (built-in table + `MathTables.conwayHook`, deterministic fallback outside
  table) so subfield embeddings form a canonical compatible lattice (`initSparse`
  retained for explicit PARI `ffinit` compatibility).

## Standing Engineering Principles

- **Dual-Layer SML '97 Algebraic API + First-Class Morphisms:** Combine
  zero-overhead monomorphic structures (`IntPoly`, `RatPoly`, `IntMat`, `RatMat`)
  and static SML functors (`RING`..`VALUED_FIELD`, `PolyFn`, `MatFn`,
  `GroebnerFn`) with first-class immutable runtime domain dictionaries
  (`RingCtx` v2: rings, domains, UFDs, PIDs, Dedekind domains, fields, groups,
  modules, algebras + `ring_caps` probes) and first-class morphisms (`MathMap`).
  Conversions in Layer 1 are **strictly explicit**; automatic coercion belongs
  solely to `lib/compat/magma` (`MagmaVal`), Layer 2 (`lib/symbolic`), and
  Layer 3 (`src/rsym`).
- **Strict Zero-`ref` Immutability in Layer 1:** Every Layer 1 `lib/math/*`
  domain type is purely immutable with zero hidden mutable caches. Expensive
  derived invariants (BSGS chains, reduced Groebner bases, maximal orders,
  Riemann-Roch bases, character tables, dynamic algebraic closure splits) are
  explicit immutable enriched handles or returned witnesses (`with*`
  constructors / state-threading). Any stateful convenience caching lives
  solely in `lib/compat/*` or Layer 3 `src/rsym`.
- **Continuous Refactoring & Zero Duplication:** Whenever porting a new
  mathematical domain, refactor shared abstractions across `lib/math/*` and
  adjacent libraries (`lib/sparse/exact`, `lib/logic/rewrite`, `lib/graph`,
  `lib/simplex`) so the ecosystem stays uniform with minimal duplication. Rune
  is a research language with no external users; backwards compatibility never
  overrides clean architecture.
- **Explicit Precision, Determinism, Rigor & Semi-Decidability:** Never hide
  numerical precision, RNG state, or proof assumptions in mutable globals.
  - Arbitrary-precision routines take explicit `prec : int` (bits), default to
    certified `RealBall.t`/`ComplexBall.t` enclosures, and tag `Certified` vs
    `Heuristic`.
  - Randomized algebraic algorithms (Schreier-Sims, Product Replacement,
    MeatAxe, Composition Tree, Wiedemann, Cantor-Zassenhaus) take explicit
    `Random.gen`, default to `LasVegas` (verified exact, `Proven`), and offer
    opt-in `MonteCarlo {errorBound}` tagged `Probable`.
  - Semi-decidable procedures (Todd-Coxeter coset enumeration, Knuth-Bendix
    completion, higher descent, integral points) return explicit
    `('a, 'p) MathError.decision = Decided of 'a | Undetermined of {reason, partial}`
    bounded by `MathBudget.t` + domain-specific budgets (keeping `MathBudget.t`'s
    7-field record stable).
  - Primality, factoring, and class groups record `Proven | Probable` and
    `Unconditional | AssumedGRH` explicitly in result types.
- **Per-Vendor Isolated Compatibility Facades (`lib/compat/*`):** Shallow
  compatibility inventories (`lib/compat/pari*`, `lib/compat/magma/*`,
  `lib/compat/nag/*`, `lib/compat/ortools/*`) wrap Layer 1 libraries for
  completeness tracking and differential oracle testing. **No library under
  `lib/` outside `lib/compat/*` may depend on `lib/compat/*`, and
  `lib/compat/<vendor>/*` may depend only on `compat/<vendor>` or
  `compat/<vendor>/*`** (enforced mechanically by `docs-compat-isolation` in
  `bin/rune-doc-check` / CI).
- **Offline-First Multi-Oracle Correctness Verification:** Every ported library
  is tested against local installed independent reference oracles (PARI/GP
  2.19.1, FLINT 3 / Arb / Calcium, MPFR, GAP 4.12, Singular 4.3, Normaliz,
  Polymake, nauty/bliss, R 4.3 `stats`/`MASS`/`Matrix`/`mgcv`/`nlme`/
  `survival`/`splines`/`cluster`, Python `SciPy`/`NumPy`/`SymPy`/`mpmath`/
  `gmpy2`/`PyWavelets`/`scikit-learn`/`NetworkX`, Z3, published LMFDB /
  Cremona / DLMF / NIST StRD / Hock-Schittkowski / Mor\'e-Garbow-Hillstrom /
  Hairer-Wanner / Netlib / Haug fixtures) plus independent mathematical
  self-verifiers, supplemented for Magma-unique domains by a strictly
  sequential, throttled, cache-backed `https://magma-maths.org/calc/`
  golden-vector recorder committing deterministic offline fixtures.
- **First-Class External Cross-References (`Equivalents:`):** Every `lib/math/*`
  signature and member documents its external counterparts (PARI/GP, Magma,
  NAG Mark 31.1, FLINT/Arb, GAP, Singular, SciPy/NumPy, R, SageMath,
  Mathematica, SymPy) using `runedoc`'s checked `Equivalents:` reserved
  paragraph.

## Roadmaps

- [pari.md](pari.md) -- Completed roadmap porting PARI/GP 2.19.1 into
  `lib/math/*`, `lib/compat/pari`, and `lib/compat/pari/plot` (`M0`-`M34`,
  done 2026-12-21).
- [magma.md](magma.md) -- Completed master umbrella roadmap porting Magma V2.30
  (all 173 Handbook chapters across 23 Parts: 156 mathematical chapters in
  scope, 17 language/aggregate chapters mapped cleanly to SML '97 / `MathMap`)
  via Pillar 0 (foundations & refactoring) and nine domain pillar sub-roadmaps
  under [docs/plans/math/magma/](magma/) (`P0`-`P9`, done 2026-12-30).
- [nag.md](nag.md) -- Completed master umbrella roadmap porting NAG Library
  Mark 31.1 (all 51 FL / 50 CL chapters, 1,953 FL / 1,664 CL routines: 44
  active math/stats chapters in scope, 2 utility chapters mapped, 5 platform
  chapters excluded) by extending Rune's existing numerical/statistical
  libraries in-place, extracting shared `lib/stats/multivar`, adding four new
  tensor/sparse-backed `lib/math/{interp,diffeq,pde,opt}` (+ `opt/io`)
  libraries, and delivering ten domain pillar sub-roadmaps under
  [docs/plans/math/nag/](nag/) (`P0`-`P10`, done 2026-12-30).
- [or-tools.md](or-tools.md) -- Completed master umbrella roadmap porting
  Google OR-Tools v10.0 (all 31 `ortools/` subdirectories: 16 in-scope math
  directories, 1 mapped existing, 14 excluded platform/bindings) by extracting
  `lib/logic/sat`, extending `lib/fd`, `lib/graph`, `lib/collections`, and
  `lib/math/opt` (+ `opt/io`) in-place, adding `lib/math/{cpsat,routing,combopt}`
  (+ `*/io`), unifying seven vendor-isolated slices under `lib/compat/ortools`,
  and delivering 4-tier hybrid `ortoolsconf`, 16 MiB bombs, benchmarks, and
  six standalone examples (`P0`-`P7`, done 2026-12-31).
