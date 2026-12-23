# Overall Design: Rune's Mathematical Libraries

Architecture and standing design principles for Rune's three-layer mathematical
ecosystem, refined during the 2026-12-20 `/grill-me` review alongside the first
major Layer 1 roadmap ([pari.md](pari.md)).

## Three-Layer Mathematical Architecture

Rune's mathematical ecosystem is organized into three strictly layered tiers
with acyclic dependencies:

1. **Layer 1 -- Domain-Specific Algorithmic Libraries (`lib/math/*`, plus Tier-A `lib/rational`):**
   A coherent, strictly acyclic suite of pure-SML '97 libraries implementing
   high-performance mathematical algorithms and data structures over Rune's
   GMP-backed `IntInf` (zero `_prim`, zero C FFI, Rune-only; `lib/rational`
   remains Tier-A 6-host portable at `lib/rational`). Counterparts outside Rune
   include PARI/GP, FLINT/Arb/Calcium, BLAS/LAPACK, NAG, CPLEX, NumPy/SciPy,
   and GAP.
   - `lib/math/algebra` -- core algebraic signature hierarchy (`EQ_TYPE` through
     `VALUED_FIELD`), first-class runtime domain dictionaries (`RingCtx`,
     `FieldCtx`, `EuclideanCtx`, `FiniteFieldCtx`, `ValuedFieldCtx`), `Zn`,
     `FiniteField`, `AbelianGroup`, `Perm`, `MathBits`, `MathError`,
     `MathBudget`, and `MathData`.
   - `lib/math/float` -- IEEE-754 binary64 numerical analysis (`Complex`,
     `Special`, `LinAlg`, `Optimize`, `Spline`, `Ode`), split out from legacy
     `lib/math`.
   - `lib/math/stats` -- binary64 probability distributions and R-compatible
     statistics (`Dist`, `Stats`), split out from legacy `lib/math`.
   - `lib/math/realinf` -- arbitrary-precision dyadic floats (`BigFloat`),
     certified Arb-style balls (`Mag`, `RealBall`, `ComplexBall`), constants,
     elementary & special functions (`SpecialBall`), power series (`BallSeries`),
     arbitrary-precision linear algebra + LLL/PSLQ (`BallLinAlg`), certified
     calculus (`BallCalc`), numerical analysis (`BallAnalysis`), analytic
     Dokchitser/Molin $L$-series core (`LSeries`), demand-driven computable
     reals/complexes (`RealInf`, `ComplexInf`), and REPL printers
     (`RealInfRepl`), moved from `lib/realinf`.
   - `lib/math/nt` -- primes, APR-CL/ECPP certificates, integer factoring
     (Rho/SQUFOF/ECM/MPQS), arithmetic functions, Dirichlet series,
     $(\mathbb{Z}/N\mathbb{Z})^\times$ & Conrey Dirichlet characters,
     combinatorics, lazy mathematical streams, and binary quadratic forms
     (`Qfb`).
   - `lib/math/poly` -- univariate & multivariate polynomials, rational
     functions, formal power/Laurent series, finite-field & $\mathbb{Z}[x]$
     factorization (van Hoeij LLL), Sturm/VCA real roots, Sch\"onhage complex
     roots, special/class/modular polynomials, and unified Groebner bridge with
     `lib/logic`.
   - `lib/math/padic` -- $p$-adic fields $\mathbb{Q}_p$, Teichm\"uller lifts,
     $p$-adic transcendental/Gamma functions, $p$-adic polynomial factorization,
     and local field enumeration.
   - `lib/math/linalg` -- exact dense/modular linear algebra over $\mathbb{Z}$,
     $\mathbb{Q}$, $\mathbb{Z}/d\mathbb{Z}$, $\mathbb{F}_q$, and $K[x]$ (HNF,
     SNF, Frobenius/Hessenberg), LLL/L$^2$, Fincke-Pohst SVP/CVP,
     Plesken-Souvignier lattice automorphisms/isomorphisms, and $n$-ary
     quadratic forms (Simon's `qfsolve`, `qfparam`).
   - `lib/math/nf` -- algebraic number fields (`Nf`), Dedekind ideals (`Ideal`),
     Buchmann class/unit groups with unconditional certification (`Bnf`),
     quadratic fields (`QuadField`), Thue equations (`Thue`), relative
     extensions & pseudo-matrices (`Rnf`), ray class groups & Class Field Theory
     (`Bnr`, Kummer, Stark), Galois groups & resolvents (`Galois`), Hecke
     Grossencharacters (`GChar`), and field tables (`NfTables`).
   - `lib/math/csa` -- finite-dimensional associative algebras (`AssocAlg`,
     Wedderburn-Malcev) and central simple / cyclic / quaternion algebras over
     number fields (`CsAlg`, Hasse invariants, splitting, Skolem-Noether,
     maximal orders & lattices).
   - `lib/math/curve` -- elliptic curves over $\mathbb{Q}, K, \mathbb{R},
     \mathbb{C}, \mathbb{Q}_p, \mathbb{F}_q$ (`Ell`: group law, Tate reduction,
     SEA, pairings, isogenies, Weierstrass/periods, heights, BSD, Heegner,
     2-descent, $p$-adic heights, Cremona `EllDb`) and hyperelliptic / genus-2
     curves (`Hyperell`: Liu reduction, Igusa, Kedlaya-Harvey Frobenius,
     periods, rational points).
   - `lib/math/modform` -- modular forms (`ModForm`: trace formula, Hecke,
     Atkin-Lehner, Petersson, period polynomials, Shimura/Kohnen, Galois reps)
     and modular symbols (`ModSym`: Farey, Weil curves, Pollack-Stevens
     overconvergent $p$-adic $L$-functions).
   - `lib/math/lfun` -- general motivic $L$-functions (`LFun`) and
     hypergeometric motives (`Hgm`).
   - Future Layer 1 libraries (dense/sparse BLAS/LAPACK, convex/MIP optimization
     beyond `lib/simplex`, group theory, graph theory, PDE/ODE) slot into the
     same `lib/math/*` taxonomy over `lib/math/algebra`.

2. **Layer 2 -- Symbolic Mathematics (`lib/symbolic`, future roadmap):**
   A Rune/SML '97 library for symbolic expressions, simplification, symbolic
   differentiation/integration (Risch), Calcium-style exact algebraic/
   transcendental zero-equivalence, and equation solving, deferring numeric and
   algebraic heavy lifting to Layer 1 (`lib/math/*`) and `lib/logic`. Counterpart
   outside Rune: SymPy.

3. **Layer 3 -- Interactive Computer Algebra System (`src/rsym`, future roadmap):**
   A user-friendly interactive CAS over `lib/symbolic` and Layer 1 `lib/math/*`
   with rich REPL / Jupyter / MathML / plotting ergonomics. Counterparts outside
   Rune: Wolfram Mathematica and SageMath.

## Standing Engineering Principles

- **Dual-Layer SML '97 Algebraic API:** Combine zero-overhead monomorphic
  structures (`IntPoly`, `RatPoly`, `IntMat`, `RatMat`) and static SML functors
  (`RING`..`VALUED_FIELD`, `PolyFn`, `MatrixFn`, `GroebnerFn`) with first-class
  immutable runtime domain dictionaries (`'a RingCtx.ring_ctx`, `'a field_ctx`,
  inspired by FLINT 3's `gr_ctx`) so dynamic domains ($\mathbb{Z}/n\mathbb{Z}$,
  $\mathbb{F}_{p^n}$, $\mathbb{Q}_p$, $K = \mathbb{Q}(\alpha)$, $L/K$) compose
  uniformly across arbitrary algebraic towers without dynamic-tag pollution.
- **Continuous Refactoring & Zero Duplication:** Whenever porting a new
  mathematical domain, refactor shared abstractions across `lib/math/*` and
  `lib/logic` so the ecosystem stays uniform with minimal duplication. Rune is
  a research language with no external users; backwards compatibility never
  overrides clean architecture.
- **Explicit Precision, Rigor & Proof Provenance:** Never hide numerical
  precision or proof assumptions in mutable globals. Arbitrary-precision
  routines take explicit `prec : int` (bits), default to certified
  `RealBall.t`/`ComplexBall.t` enclosures, honestly distinguish `Certified` vs
  `Heuristic` numerical methods, and record `Proven | Probable` and
  `Unconditional | AssumedGRH` explicitly in result types.
- **Isolated Compatibility Facades (`lib/compat/*`):** Shallow compatibility
  inventories (such as `lib/compat/pari` and `lib/compat/pari/plot`) may wrap
  Layer 1 libraries for completeness tracking and 1-to-1 differential oracle
  testing, but **no library under `lib/` may ever depend on `lib/compat/*`**
  (enforced mechanically in `bin/rune-doc-check` / CI).
- **Multi-Oracle Correctness Verification:** Every ported library is tested
  against multiple independent live reference oracles (PARI/GP 2.19.1, FLINT
  3.0.1 / Arb / Calcium, SymPy, `mpmath`, `gmpy2`, SciPy, published LMFDB /
  Cremona / DLMF fixtures) plus independent mathematical self-verifiers
  (primality certificates, unimodular decompositions, functional equations,
  Hecke/pairing identities).
- **First-Class External Cross-References (`Equivalents:`):** Every `lib/math/*`
  signature and member documents its external counterparts (PARI/GP, FLINT/Arb,
  SageMath, Mathematica, Magma, SymPy) using `runedoc`'s checked `Equivalents:`
  reserved paragraph so generated documentation renders structured cross-system
  mappings automatically.

## Roadmaps

- [pari.md](pari.md) -- Full roadmap porting PARI/GP 2.19.1 into `lib/math/*`,
  `lib/compat/pari`, and `lib/compat/pari/plot` (`M0`-`M34`).
