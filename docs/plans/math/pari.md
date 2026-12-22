# Roadmap: Computational Number Theory, Algebra, Arithmetic Geometry & PARI/GP 2.19.1 Compatibility (`lib/math/*` & `lib/compat/pari`)

XML Part 1 ([xml.md](../lib/xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](../lib/xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry
([svg.md](../lib/svg.md), `68a43e2e9b`), Raster Images / PNG-3 / JPEG
([image.md](../lib/image.md), `975bd07569`), TIFF / OpenType / PDF 2.0
([pdf.md](../lib/pdf.md), `5b57373796`), 3D Geometry / Numerical Math &
Statistics / Mathematical Plotting ([plot.md](../lib/plot.md), `3bbec81121`),
Calendars ([calendar.md](../lib/calendar.md), `8ece67a7bc`), Quantitative
Finance ([finance.md](../lib/finance.md), `c7874403e8`), Computational Logic,
Universal Algebra & Buchberger Groebner Bases ([logic.md](../lib/logic.md)),
Arbitrary-Precision Dyadic Floats, Arb Ball Arithmetic, Special Functions,
Linear Algebra, LLL/PSLQ & REPL Integration ([realinf.md](../lib/realinf.md)),
GMP-backed `IntInf` ([gmp.md](../gmp.md)), and Exact Arbitrary-Precision
Rationals (`lib/rational`, [prolog.md](../language/prolog.md) `M1`/`D17`)
established Rune's arbitrary-precision integer, exact rational, certified ball
arithmetic, special-function, symbolic polynomial, plotting, and interactive
REPL foundations.

As the **first major mathematical library port** under Rune's three-layer
mathematical architecture ([math.md](math.md)), this roadmap ports **all
mathematical and plotting functionality of PARI/GP 2.19.1** (accounting
mechanically for all **1,364** function descriptions across **27** categories
in `/home/ruud/math/pari/pari-2.19.1/src/functions/`, roughly **270,835** lines
of C in `src/basemath/` + `src/modules/`) into **a strictly acyclic, zero-`_prim`,
zero-C-FFI, Rune-only pure-SML '97 Layer 1 taxonomy under `lib/math/*`** --
while keeping `lib/rational` untouched as Tier-A 6-host portable, unifying
existing `lib/math`, `lib/realinf`, and `lib/logic`'s `Groebner` into one
coherent ecosystem, extending `src/doc` (`runedoc`) with a first-class checked
`Equivalents:` reserved paragraph, and providing a strictly isolated shallow
completeness facade in `lib/compat/pari` + `lib/compat/pari/plot`:

- **First-Class `Equivalents:` Cross-References in `runedoc` (`M1`):**
  Extends `src/doc/{doctext,docextract,docpage}.sml`, [doc-comments.md](../../doc-comments.md),
  and `tests/doc/` with a checked reserved `Equivalents:` paragraph so every
  mathematical signature and member documents its counterparts in PARI/GP,
  FLINT/Arb, SageMath, Mathematica, Magma, and SymPy, paired with a mechanical
  build-graph check enforcing that **no library under `lib/` may ever depend on
  `lib/compat/*`**.
- **Unified Layer 1 `lib/math/*` Refactoring (`M2`-`M3`):**
  Splits legacy `lib/math` cleanly into `lib/math/float` (`Complex`, `Special`,
  `LinAlg`, `Optimize`, `Spline`, `Ode`) and `lib/math/stats` (`Dist`, `Stats`),
  moves `lib/realinf` to `lib/math/realinf`, updates all internal Rune callers
  (including `rune-repl :load math/realinf`, `lib/plot`, `lib/finance`,
  `lib/mathml/eval`, `lib/audio`, `lib/formula`, `lib/cube`, `lib/language/{lisp,scheme}`),
  and unifies `lib/logic`'s `COEFF_FIELD` with `lib/math/algebra`'s `FIELD`.
- **Dual-Layer SML '97 Algebraic Core (`lib/math/algebra`, `M3`-`M4`):**
  Combines a clean static algebraic signature hierarchy (`EQ_TYPE`, `MONOID`,
  `GROUP`, `SEMI_RING`, `RING`, `COMM_RING`, `INTEGRAL_DOMAIN`,
  `EUCLIDEAN_DOMAIN`, `FIELD`, `ORDERED_FIELD`, `FINITE_FIELD`, `VALUED_FIELD`)
  and zero-overhead concrete structures/functors with first-class immutable
  runtime domain dictionaries (`'a RingCtx.ring_ctx`, `'a euclidean_ctx`,
  `'a field_ctx`, `'a finite_field_ctx`, `'a valued_field_ctx`, inspired by
  FLINT 3's `gr_ctx`) for dynamic domains ($\mathbb{Z}/n\mathbb{Z}$,
  $\mathbb{F}_{p^n}$, $\mathbb{Q}_p$, $K = \mathbb{Q}(\alpha)$, $L/K$). Also
  provides `Zn`, `FiniteField` (all 13 `ff*`), `AbelianGroup` (`subgrouplist`,
  characters), `Perm`, `MathBits`, `MathError`, `MathBudget`, and `MathData`
  (bounded pure-SML reader for PARI's plain-text external data packages).
- **Extended Arbitrary-Precision Analysis & Analytic $L$-Series Core (`lib/math/realinf`, `M5`-`M6`):**
  Extends `SpecialBall` in-place with PARI's remaining special functions
  (`gammah`, `hyperu`, `besselh1`/`h2`/`jh`/`jzero`/`yzero`, `lerchphi`/`zeta`,
  `polylogmult`, `zetamult*`, `gammamellininv*`, `eta`, `weber`, `thetanull*`,
  `elljacobi`, `rootsof1`), adds `BallAnalysis` (all 39 PARI `sums` routines:
  double-exponential `intnum*`, `intcirc`, `intnumosc`, `intnumromb`,
  Cohen-Villegas-Zagier `sumalt`, `sumpos`, `sumnum*`, `sumeulerrat`,
  `prodeuler*`, `limitnum`, `asympnum*`, `derivnum`, `solve*`, `contfrac*`,
  `laurentseries`, each tagged `Certified | Heuristic`), and places the pure
  analytic Dokchitser / Cohen-Molin functional-equation core `LSeries` below
  `nf`/`curve`/`modform` so every domain shares one engine with zero cycles.
- **Elementary Number Theory, Primality Proving, Factoring & Binary Forms (`lib/math/nt`, `M7`-`M8`):**
  BPSW, unconditional **APR-CL** and **ECPP** with independently verifiable
  `Prime.cert` witnesses, multi-stage integer factoring (trial, Pollard $\rho$/Brent,
  SQUFOF, **ECM**, **MPQS**) with explicit `Proven | Probable` provenance,
  Lehmer/half-GCD, arithmetic functions & Dirichlet series, $(\mathbb{Z}/N\mathbb{Z})^\times$
  with Coppersmith and Conrey Dirichlet characters + Gauss sums (`ZnStar`),
  combinatorics (`Comb`, Hardy-Ramanujan-Rademacher `numbpart`), all 12 pure-math
  lazy `for*` streams (`MathIter`), and definite/indefinite binary quadratic
  forms (`Qfb`, NUCOMP, class/Hurwitz numbers, Cornacchia, `qfbsolve`).
- **Polynomials, Factorization, Root Isolation & Formal Power Series (`lib/math/poly`, `M9`-`M11`):**
  Fast `IntPoly` and `RatPoly` (Karatsuba/Kronecker, subresultant PRS, half-GCD,
  resultants/discriminants, Hensel lifting), generic `PolyFn` & `PolyCtx`
  (finite-field SQF/DDF/Cantor-Zassenhaus, radix-2 FFT), `PolyFactor`
  (Hensel + **van Hoeij LLL** factorization over $\mathbb{Z}[x]/\mathbb{Q}[x]$,
  Sturm/VCA real roots, **Sch\"onhage** complex roots, Pad\'e/`bestappr`),
  `SpecialPoly` (cyclotomic, orthogonal, Zagier, Hilbert class polynomials,
  modular polynomials via Sutherland + `seadata`), `MPoly` (multivariate
  factoring, `substvec`, `diffop`, Groebner bridge), `RatFunc`, and
  `PowerSeries` (`serreverse`, `serconvol`, `serlaplace`, `seralgdep`,
  `serdiffdep`).
- **$p$-adic Numbers & Local Fields (`lib/math/padic`, `M12`):**
  $\mathbb{Q}_p$ arithmetic, Teichm\"uller lifts, $p$-adic `exp`/`log`/`sqrt`/
  `sqrtn`/Morita `gamma`/`lngamma`, Newton polygons, Hensel `padicappr`,
  Round-4 / Montes `factorpadic`, `polteichmuller`, and `padicfields`.
- **Exact & Modular Linear Algebra, Lattices & Quadratic Forms (`lib/math/linalg`, `M13`-`M14`):**
  `IntMat`, `RatMat`, `MatFn`, and `MatCtx` (Bareiss/modular `det`, `HNF`,
  `SNF`, `ker`/`kerInt`/`kerMod`, Howell `modHnf`, `charpoly`/`minpoly`,
  Frobenius & Hessenberg normal forms, Ryser permanent, `matrixqz`), `Lattice`
  (exact & Gram **LLL / L$^2$**, `lindep`, `algdep`, Fincke-Pohst `qfminim`/
  `qfcvp`/`qfrep`/`forqfvec`, Plesken-Souvignier `qfauto`/`qfisom`/`qforbits`,
  `qfperfection`), and `QuadForm` (Gauss reduction, signature, Cholesky/Jacobi,
  **Denis Simon's `qfsolve` & `qfparam`**, `qfminimize`, `matqr`/`mateigen`/
  `normlp`).
- **Algebraic Number Theory, Class Field Theory & Galois Theory (`lib/math/nf`, `M15`-`M20`):**
  Round 2/4 `Nf` (`nfinit`, `polred*`, `nfelt*`, `nfmodpr*`, `nffactor`,
  subfields, composita, splitting fields), Dedekind `Ideal` (`idealprimedec`,
  `idealfactor`, `idealstar`/`ideallog`, Frobenius/ramification groups),
  Buchmann `Bnf` with explicit `AssumedGRH | Unconditional` tracking and
  unconditional **`bnfcertify`**, `QuadField`, Baker/Bilu-Hanrot `Thue`,
  relative extensions & Dedekind pseudo-matrices `Rnf`, ray class groups &
  Class Field Theory `Bnr` (Kummer, Stark units, `bnrL1`, Grunwald-Wang),
  Allombert/Stauduhar `Galois` (+ `galdata`/`galpol` readers, character tables,
  resolvents), Hecke Grossencharacters `GChar`, and `NfTables` (`nflist` +
  `nflistdata`/`nftables` readers, cyclotomic Iwasawa invariants).
- **Associative & Central Simple / Quaternion Algebras (`lib/math/csa`, `M21`-`M22`):**
  Finite-dimensional `AssocAlg` (radical, **Wedderburn-Malcev `algsimpledec`**,
  center, quotients, tensor products, group algebras) and central simple /
  cyclic / quaternion algebras `CsAlg` over number fields (local Hasse
  invariants, Schur index, splitting, **Skolem-Noether**, Eichler orders,
  `algmodpr`, maximal orders & lattices `alglat*`).
- **Elliptic & Hyperelliptic / Genus-2 Curves (`lib/math/curve`, `M23`-`M25`):**
  `Ell` over $\mathbb{Q}, K, \mathbb{R}, \mathbb{C}, \mathbb{Q}_p, \mathbb{F}_q$
  (Weierstrass models, group law, torsion, Weil & Tate pairings, V\'elu
  isogenies & isogeny classes, **Tate's algorithm**, **SEA** + `seadata`,
  complex periods/Weierstrass/Taniyama/formal groups, N\'eron-Tate heights,
  BSD, **Heegner points**, **2-descent Mordell-Weil rank** with explicit
  proven bounds, $p$-adic Frobenius & Mazur-Tate heights), Cremona `EllDb`
  (+ `elldata`, `forell`), and `Hyperell` (**Qing Liu's `genus2red`**, Igusa
  invariants, minimal/extremal models, **Kedlaya-Harvey `padicfrobenius`**,
  complex periods, Stoll `ratpoints`, automorphisms).
- **Modular Forms & Modular Symbols (`lib/math/modform`, `M26`-`M28`):**
  Integer and half-integral weight `ModForm` (trace formula, basis & newform
  eigenbasis, Hecke, Atkin-Lehner, cusps, Petersson, period polynomials,
  Rankin-Cohen brackets, **Shimura/Kohnen lifts**, weight-1 Galois projective
  representations) and `ModSym` (Farey polygons, Hecke, `ellweilcurve`,
  **Pollack-Stevens overconvergent modular symbols & $p$-adic $L$-functions**
  including `ellpadicL`, `ellpadiclambdamu`, `ellpadicbsd`).
- **General Motivic $L$-Functions & Hypergeometric Motives (`lib/math/lfun`, `M29`):**
  `LFun` (Riemann, Dirichlet, Dedekind, Hecke, Grossencharacter, Artin,
  elliptic, genus-2, modular form, eta quotient, Epstein zeta, twists,
  symmetric powers, large-height evaluation, `mffromlfun`) and `Hgm`
  (all 12 hypergeometric motive functions including `lfunhgm`).
- **Isolated Shallow Completeness Facade (`lib/compat/pari` + `lib/compat/pari/plot`, `M30`-`M31`):**
  Full `PariGen.gen` dynamic ADT + immutable `PariGen.ctx` + GP text parser/
  formatter + exact 1-to-1 shallow GP wrappers for all **1,101** mathematical
  GP functions (`Pari`) and all **33** `graphic` plotting functions over
  `lib/plot`/`lib/draw` (`PariPlot`), with zero reverse dependencies allowed.
- **Explicit Non-Goals (with Clean Future-Layer Handoffs):**
  GP's interactive scripting language/interpreter/debugger/parallel-runtime
  builtins (`230` excluded entries in `default`, `gp2c`, `gp2c_internal`,
  `symbolic_operators`, and non-math `programming`) are NOT ported -- Rune
  already provides SML '97, `rune-repl`, and future Layer 2 (`lib/symbolic`) /
  Layer 3 (`src/rsym`) CAS roadmaps. VM/GMP primitive additions (`mpz_gcd`,
  `mpz_powm`, `mpz_sqrt`) are deferred to a separate runtime optimization
  roadmap if profiling later warrants them. Compilation on non-Rune SML '97
  hosts (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope for
  `lib/math/*` and `lib/compat/*` (`D6`).

Written on 2026-12-20 in the `pari_math_roadmap` worktree. All fifteen
architectural decisions (`D1`-`D15`) were reviewed and approved by the owner
during the 2026-12-20 `/grill-me` design interview. All **56** verbatim
`*_sig.sml` headers (**57** structures: **53** Layer 1 `lib/math/*`
signatures plus `PARI_GEN`, `PARI` with all `1,101` mathematical GP functions,
and `PARI_PLOT` with all `33` plotting functions) were verified before writing
this document with `/home/ruud/rune/bin/runedoc --lint` (`0` diagnostics) and
`/home/ruud/rune/bin/rune --typecheck-only` (`0` errors, `0` non-ASCII bytes,
`0` `_prim`).

What it rests on:

- **PARI/GP 2.19.1 sources, manuals & data packages.** Direct inspection of
  `/home/ruud/math/pari/pari-2.19.1/src/functions/` (`1,364` function
  description files across `27` directories), `src/basemath/` + `src/modules/`
  (`270,835` lines of C), `Olinux-x86_64/libpari-gmp.so.2.19.1`, manuals at
  `/home/ruud/math/pari/manuals/{users,libpari,tutorial,tutorial-mf,develop,refcard*}.pdf`,
  and all six optional data packages (`elldata`, `seadata`, `galdata`, `galpol`,
  `nflistdata`, `nftables`).
- **The Rune codebase.** Direct inspection of [math.md](math.md),
  [realinf.md](../lib/realinf.md), [logic.md](../lib/logic.md),
  [intinf.sml](../../../lib/basis/intinf.sml), [rational_sig.sml](../../../lib/rational/rational_sig.sml),
  [lib/math/](../../../lib/math/library.build), [lib/realinf/](../../../lib/realinf/library.build),
  [groebner_sig.sml](../../../lib/logic/groebner_sig.sml), [random_sig.sml](../../../lib/random/random_sig.sml),
  [src/doc/{doctext,docextract,docpage,docir}.sml](../../../src/doc/doctext.sml),
  [docs/doc-comments.md](../../doc-comments.md), [docs/build.md](../../build.md),
  [docs/lib/README.md](../../lib/README.md), [AGENTS.md](../../../AGENTS.md),
  and [tests/runner/{external-main,librarymodel}.sml](../../../tests/runner/external-main.sml).
- **Five-tier live verification oracles.** Live host-installed **PARI/GP 2.19.1**
  (`/home/ruud/math/pari/pari-2.19.1` + `src/test/` vectors + `/usr/bin/gp`
  2.15.4), **FLINT 3.0.1 / Arb / Calcium** (`/usr/include/flint`, `-lflint`),
  **Python 3.12.3 + SymPy 1.12 + `mpmath` 1.2.1 + `gmpy2` + NumPy 1.26.4 +
  SciPy 1.11.4**, curated **LMFDB / Cremona / NIST DLMF** golden fixtures, and
  independent mathematical self-verifiers (plus optional auto-detected hooks for
  SageMath / GAP / Singular when present).

---

## Critical Review of Drafts & Comparative System Survey

Both `docs/plans/math/math.md` and `docs/plans/math/pari.md` asked to read the
drafts critically and object wherever improvements are needed. Comparing the
five dominant computational algebra / number-theory systems clarifies exactly
where Rune's SML '97 design can improve upon both PARI/GP and SageMath:

| System | Type & Abstraction Model | Precision & Rigor Model | Strengths to Adopt | Pitfalls to Avoid in Rune |
|---|---|---|---|---|
| **PARI/GP 2.19.1** | Single untyped C `GEN` pointer + manual stack-frame GC (`avma`/`gerepile`) + ~4,000 type-mangled C symbols; dynamic GP user API with bitmask `flag` ints | Uncertified `t_REAL`/`t_COMPLEX`, mutable global `realbitprecision`, global `factor_proven`, silent GRH in `bnfinit` | World-class number-theory algorithms (APR-CL/ECPP, Buchmann + `bnfcertify`, Allombert `galoisinit`, Liu `genus2red`, Cohen-Molin `lfun`, Pollack-Stevens `mspadic*`, `mf*`, `alg*`) | Never leak `GEN` or integer `flag` bitmasks or mutable global precision/proof flags into Layer 1 SML; never copy `libpari` C stack plumbing |
| **FLINT 3 / Arb / Calcium** | Specialized C types (`fmpz`, `fmpq`, `nmod`, `fq`, `padic`, `nf`, `arb`, `acb`) + generic runtime ring context `gr_ctx_t` | Rigorous midpoint-radius ball arithmetic (`arb`/`acb`) with explicit `prec` and three-valued `truth_t` | **Explicit `prec` + `RealBall`/`ComplexBall` rigor + `gr_ctx`-style runtime domain dictionaries + specialized fast paths** | C void-pointer `gr_ptr` lacks static type checking; SML '97 parametric `'a RingCtx.ring_ctx` gives full static type safety! |
| **SageMath** | Dynamic Python `Parent`/`Element` OO hierarchy with global coercion graph wrapping PARI/FLINT/GAP/Singular | Mixed (inherits backend semantics; `RBF`/`CBF` balls alongside uncertified `RR`/`CC`) | Clean mathematical domain boundaries across 20+ domains, rich cross-domain bridges | Dynamic Python coercion quirks, runtime `TypeError` surprises, MRO fragility, and boxed per-element parent pointers |
| **Magma** | Strongly typed custom algebraic language with first-class runtime structures (`GF(q)`, `NumberField(f)`, `EllipticCurve(E)`) | Exact algebraic types + explicit precision for completions & analytic invariants | Explicit parent-owned element semantics and clean algebraic-geometry / CSA / modular-form abstractions | Closed-source proprietary DSL; SML '97 achieves the same clarity with explicit domain handles `(K, a, b)` + `'a FieldCtx.t` |
| **Axiom / FriCAS & Nemo/Oscar** | Parameterized algebraic categories (`Ring`, `EuclideanDomain`, `Field`) + generic algorithms over type-safe rings | Rigorous Arb balls (`ArbField`) + exact generic algebra | Clean category hierarchy (`SEMI_RING`..`VALUED_FIELD`) + zero-duplication generic `Poly`/`Matrix`/`Series` engines | Over-abstracting every scalar through dynamic dispatch hurts inner loops; pair generic functors/contexts with concrete `IntPoly`/`RatPoly`/`IntMat`/`RatMat` |

### Four Critical Objections to the Drafts (and Adopted Resolutions)

1. **Objection 1 (Scale & structure of porting 271K lines of C / 1,364 functions):**
   PARI/GP 2.19.1 is 5-10x larger than `lib/realinf` or `lib/logic`, and ~230
   of its 1,364 function descriptions are GP scripting, REPL `default`, `gp2c`,
   and syntax operators rather than mathematics.
   - **Resolution (`D1`, `D2`):** Keep one single comprehensive monolithic
     roadmap in `docs/plans/math/pari.md` with **35 bounded milestones
     (`M0`-`M34`)**, an exhaustive **1,364-function completeness ledger**, and
     all **56** compiler- and `runedoc`-verified verbatim `*_sig.sml` headers
     upfront. Port all **1,101** mathematical functions (including the 13
     mathematical `for*` iterators and 46 member accessors) into `lib/math/*` +
     `lib/compat/pari`, port all **33** `graphic` plotting functions into
     `lib/compat/pari/plot` over `lib/plot`/`lib/draw`, and record the **230**
     GP-language/compiler/REPL entries explicitly as `N/A`.
2. **Objection 2 (Existing `lib/math`, `lib/realinf`, and `lib/logic` fragmentation & duplication):**
   Legacy `lib/math` squats on the top-level `lib/math` name for binary64
   plotting/statistics helpers, `lib/realinf` already implements ~60% of PARI's
   transcendental/series/LLL/PSLQ/calculus stack, and `lib/logic` defines its
   own `COEFF_FIELD`. Leaving them fragmented would create massive duplication.
   - **Resolution (`D3`, `D4`):** Following `math.md`'s explicit mandate to
     refactor freely, split legacy `lib/math` into `lib/math/float` +
     `lib/math/stats`, move and extend `lib/realinf` -> `lib/math/realinf`
     in-place (adding PARI's missing special functions, `BallAnalysis`, and the
     cycle-free `LSeries` core), unify `lib/logic`'s `COEFF_FIELD` with
     `lib/math/algebra`, and organize all new domains under a strictly acyclic
     `lib/math/*` taxonomy (keeping `lib/rational` untouched as Tier-A 6-host
     portable).
3. **Objection 3 (PARI's uncertified floats, mutable global precision, and silent GRH assumptions):**
   Mutable globals (`realbitprecision`, `factor_proven`, `addprimes`) break SML
   referential transparency, and silently assuming GRH in `bnfinit` hides proof
   obligations from callers.
   - **Resolution (`D5`):** Every arbitrary-precision Layer 1 function takes
     explicit `prec : int` (bits) and returns `RealBall.t` / `ComplexBall.t`
     enclosures (using `BigFloat` internally only for warm starts before
     certification). Heuristic numerical acceleration (`sumalt`, `limitnum`,
     `asympnum`, heuristic `lfun`) is tagged `MathError.Heuristic` vs
     `MathError.Certified`. Primality, factoring, and class groups expose
     explicit `Proven | Probable`, `Unconditional | AssumedGRH`, and checkable
     `Prime.cert` types -- zero hidden global flags!
4. **Objection 4 (`lib/compat/pari` "closely following PARI's type signatures"):**
   Mirroring `libpari`'s C API (`avma`, `gerepileupto`, 4,000 `Flx_`/`FpX_`
   symbols) in SML would be pointless and unmaintainable, while splitting GP's
   dynamically polymorphic entry points (`factor`, `gcd`, `matdet`, `exp`,
   `ellinit`) would break 1-to-1 GP differential testing.
   - **Resolution (`D9`):** Keep `lib/math/*` 100% strongly typed and flag-free.
     Give `lib/compat/pari` a full shallow `PariGen.gen` dynamic ADT +
     immutable `PariGen.ctx` + exact 1-to-1 GP-named functions (`Pari`, 1,101
     entries) plus `lib/compat/pari/plot` (`PariPlot`, 33 entries). Every
     function is a shallow wrapper into `lib/math/*` (or `lib/plot`), doubling
     as an automated 1-to-1 differential test bridge against `gp 2.19.1`, and
     an enforced lint rule forbids any library under `lib/` from depending on
     `lib/compat/*`.

---

## Status & Milestone DAG (`M0`-`M34`)

| Milestone | What | Depends on | State |
|---|---|---|---|
| **M0** | This roadmap (`docs/plans/math/pari.md`, `docs/plans/math/math.md`, `D1`-`D15`, 1,364-function ledger, and all 56 compiler- & `runedoc`-verified `*_sig.sml` headers) | `lib/realinf`, `lib/logic`, `lib/rational` | **done 2026-12-20** |
| **M1** | `runedoc` first-class `Equivalents:` reserved paragraph (`src/doc/{doctext,docextract,docpage}.sml`, `docs/doc-comments.md`, `tests/doc/` golden test) + `lib/compat/*` isolation check | M0 | **done 2026-12-20** |
| **M2** | Layer 1 namespace refactor: split `lib/math` -> `lib/math/float` + `lib/math/stats`; move `lib/realinf` -> `lib/math/realinf`; update all internal callers, `rune-repl` `:load math/realinf`, `Makefile`, `tools.sml`, `AGENTS.md` | M1 | **done 2026-12-20** |
| **M3** | `lib/math/algebra` Part 1: `MathError`, `MathBudget`, `MathAlg` (`EQ_TYPE`..`VALUED_FIELD`, `IntRing`, `RatField`, `Gf2Field`, `PrimeFieldFn`), `RingCtx`, `MathBits`, `MathData` (PARI data reader) + unify `lib/logic` `Groebner` | M2 | **done 2026-12-20** |
| **M4** | `lib/math/algebra` Part 2: `Zn` ($\mathbb{Z}/n\mathbb{Z}$, CRT), `FiniteField` ($\mathbb{F}_{p^n}$, all 13 `ff*`), `AbelianGroup` (`subgrouplist`, character duality), `Perm` | M3 | **done 2026-12-20** |
| **M5** | `lib/math/realinf` Ext Part 1: `SpecialBall` additions (`gammaHalf`, `hyperU`, `besselH1/H2/JH/JZero/YZero`, `lerchPhi/Zeta`, `polylogMult`, `zetaMult*`, `gammaMellinInv*`, `dedekindEta`, `weber`, `thetaNull*`, `ellJacobi`, `rootsOf1`) | M3 | **done 2026-12-20** |
| **M6** | `lib/math/realinf` Ext Part 2: `BallAnalysis` (all 39 PARI `sums` routines, explicit `Certified | Heuristic`) + `LSeries` core Dokchitser/Cohen-Molin functional-equation engine | M5 | **done 2026-12-20** |
| **M7** | `lib/math/nt` Part 1: `Prime` (sieves, `primePi`, BPSW, **APR-CL**, **ECPP** + verifiable `Prime.cert`, `isRegularPrime`) & `FactorInt` (trial, Rho, SQUFOF, **ECM**, **MPQS**, explicit `Proven | Probable`, Lehmer/half-GCD, `divisorsLenstra`) | M4 | **done 2026-12-20** |
| **M8** | `lib/math/nt` Part 2: `ArithFn` (`eulerPhi`, `moebius`, `sigma`, `kronecker`, `hilbert`, `sumDedekind`, `ramanujanTau`, Dirichlet series), `ZnStar` ($(\mathbb{Z}/N\mathbb{Z})^\times$, `znLog`, Coppersmith, Conrey characters + Gauss sums), `Comb`, `MathIter` (12 streams), `Qfb` (definite/indefinite, NUCOMP, class/Hurwitz numbers, Cornacchia, `qfbsolve`) | M7, M5 | **done 2026-12-20** |
| **M9** | `lib/math/poly` Part 1: `IntPoly`, `RatPoly`, `PolyFn`, `PolyCtx` (Karatsuba/Kronecker, subresultant PRS, half-GCD, resultants/discriminants, Hensel lift, radix-2 FFT, finite-field SQF/DDF/Cantor-Zassenhaus, `factormod*`, `polrootsmod`/`ff`) | M4, M7 | **done 2026-12-20** |
| **M10** | `lib/math/poly` Part 2: `PolyFactor` (Hensel + **van Hoeij LLL** factoring over $\mathbb{Z}[x]/\mathbb{Q}[x]$, Sturm/VCA real roots, **Sch\"onhage** complex roots, Pad\'e/`bestappr`/`contfrac`) & `SpecialPoly` (cyclotomic, orthogonal, Zagier, `polclass`, `polmodular` Sutherland + `seadata`) | M9, M8, M6 | **done 2026-12-20** |
| **M11** | `lib/math/poly` Part 3: `MPoly` (multivariate factoring, `substvec`, `diffop`, Groebner bridge), `RatFunc`, `PowerSeries` (`serreverse`, `serconvol`, `serlaplace`, `seralgdep`, `serdiffdep`, `taylor`) | M10 | **done 2026-12-20** |
| **M12** | `lib/math/padic`: `Padic` ($\mathbb{Q}_p$, Teichm\"uller, $p$-adic `exp`/`log`/`sqrt`/`sqrtn`/Morita `gamma`/`lngamma`) & `PadicPoly` (`newtonPoly`, `padicAppr`, `rootsPadic`, Round-4/Montes `factorPadic`, `polTeichmuller`, `padicFields`) | M9, M8 | **done 2026-12-20** |
| **M13** | `lib/math/linalg` Part 1: `IntMat`, `RatMat`, `MatFn`, `MatCtx` (Bareiss/modular `det`, `HNF`, `SNF`, `ker`/`kerInt`/`kerMod`, Howell `modHnf`, `charPoly`/`minPoly`, Frobenius & Hessenberg normal forms, permanent, `matrixqz`) | M9 | **done 2026-12-20** |
| **M14** | `lib/math/linalg` Part 2: `Lattice` (exact & Gram **LLL/L$^2$**, `lindep`, `algdep`, Fincke-Pohst `qfMinim`/`qfCvp`/`qfRep`/`forQfVec`, Plesken-Souvignier `qfAuto`/`qfIsom`/`qfOrbits`, `qfPerfection`) & `QuadForm` (Gauss red, signature, Cholesky/Jacobi, **Simon `qfSolve`/`qfParam`**, `qfMinimize`, `matQr`/`Eigen`/`normLp`) | M13, M6 | **done 2026-12-20** |
| **M15** | `lib/math/nf` Part 1: `Nf` core (Round 2/4 `nfBasis`/`nfDisc`/`nfInit`/`nfCertify`, `polRed*`, `polTschirnhaus`, `nfElt*`, `nfModPr*`, `nfHilbert`, `nfIsLocalPower`, `nfRootsOf1`, `nfWeilHeight`) | M10, M12, M14 | **done 2026-12-20** |
| **M16** | `lib/math/nf` Part 2: `Nf` morphisms & polys (`nfFactor`/`factorNf`/`nfRoots`/`nfFactorMod`/`nfPolSturm`, `nfIsIsom`/`Incl`/`Compositum`/`Splitting`/`Subfields*`, `nfGaloisConj`/`Apply`, `modReverse`, `bestApprNf`) + `Ideal` (HNF/two-elt, arithmetic, `primeDec`, `factor`, `star`/`log`, `principalUnits`, `frobenius`, `ramGroups`, `list*`, `min`/`red*`) | M15 | **done 2026-12-20** |
| **M17** | `lib/math/nf` Part 3: `Bnf` (**Buchmann class & unit groups**, unconditional **`bnfCertify`**, `isPrincipal`, `units`/`sUnits`, `signUnit`, `narrow`, `isNorm`/`isIntNorm`, `bnfLog*`, `dirZetaK`), `QuadField` (`quad*`), and `Thue` (Baker + Bilu-Hanrot) | M16 | **done 2026-12-20** |
| **M18** | `lib/math/nf` Part 4: `Rnf` (Dedekind pseudo-matrices `nfHnf`/`nfSnf`/`nfDetInt`, relative extensions `rnfInit`..`rnfSteinitz`, `rnfKummer`, `rnfIsNorm*`, `rnfNormGroup`, `rnfElt*`, `rnfIdeal*`, `rnfPolRed*`, `rnfLllGram`) | M17 | **done 2026-12-20** |
| **M19** | `lib/math/nf` Part 5: `Bnr` (ray class groups & **Class Field Theory**: `bnrInit`, conductors, `bnrClassField` Kummer/Stark, `bnrL1` via `LSeries`, `bnrRootNumber`, `bnrStark*`, `nfGrunwaldWang`) | M18 | **done 2026-12-20** |
| **M20** | `lib/math/nf` Part 6: `Galois` (**Allombert/Stauduhar** `galoisInit`/`polGalois` + `galdata`/`galpol` readers, character tables, subgroups/subfields, `nfResolvent`, `galoisExport`), `GChar` (Hecke Grossencharacters), `NfTables` (`nfList` + `nflistdata`/`nftables` readers, `subcyclo*`) | M19 | **done 2026-12-21** |
| **M21** | `lib/math/csa` Part 1: `AssocAlg` (finite-dimensional associative algebras over $\mathbb{Q}$/$\mathbb{F}_p$: multiplication tables, radical, **Wedderburn-Malcev `simpleDec`**, center, subalgebras, quotients, tensor products, group algebras) | M16 | **done 2026-12-20** |
| **M22** | `lib/math/csa` Part 2: `CsAlg` (cyclic, quaternion & central simple algebras over number fields: `algInit`, Hasse invariants, Schur index, ramified places, `algSplit`, **Skolem-Noether**, Eichler orders, `algModPr*`, maximal orders & lattices `alglat*`) | M21, M19 | **done 2026-12-21** |
| **M23** | `lib/math/curve` Part 1: `Ell` algebraic & finite-field core (models/changes over $\mathbb{Q}, K, \mathbb{F}_q$, group law, `divPol`/`xn`, torsion, **Weil & Tate pairings**, V\'elu isogenies & `isomat`/`isotree`, CM/supersingular $j$, **Tate reduction**, `ap`/`ak`/`an`, **SEA** + `seadata`, `modularEqn`) | M16, M10 | **done 2026-12-20** |
| **M24** | `lib/math/curve` Part 2: `Ell` analytic, arithmetic & $p$-adic (`periods`/`eta`/`eisNum`/`wp`/`zeta`/`sigma`/`ellJ`/`pointToZ`/`zToPoint`/`taniyama`/`formal*`, N\'eron-Tate heights, `l1`/`analyticRank`/`bsd`/`modDegree`/`maninConstant`, **Heegner**, **2-descent rank/generators/saturation/ratPoints**, $p$-adic Frobenius/log/$s_2$/heights/regulator) + `EllDb` (Cremona `elldata`, `forell`) | M23, M17, M6 | **done 2026-12-20** |
| **M25** | `lib/math/curve` Part 3: `Hyperell` (**Qing Liu `genus2Red`**, Igusa invariants, `genus2CharPoly`, minimal/extremal models, **Kedlaya-Harvey `padicFrobenius`**, complex `periods`, Stoll `ratPoints`, `auto`/`isIsom`) | M23, M12, M6 | **done 2026-12-21** |
| **M26** | `lib/math/modform` Part 1: `ModForm` core (`init`/`space`/`dim`/`basis`/`eigenBasis`/`eigenSearch`/`split`, trace formula, Eisenstein, `delta`/`ek`/`eh`/`theta`/`fromEll`/`fromEtaQuo`/`fromQf`, Hecke, Atkin-Lehner, cusps/cosets, Sturm) | M24 | **done 2026-12-21** |
| **M27** | `lib/math/modform` Part 2: `ModForm` advanced (`eval`, period polynomials, Petersson, `deriv`/`derivE2`/`bracket`, `mul`/`div`/`pow`/`shift`/`bd`/`toNew`/`twist`, **Shimura/Kohnen**, weight-1 Galois reps, `symbol*`, `taylor`, `search`) | M26 | **done 2026-12-21** |
| **M28** | `lib/math/modform` Part 3: `ModSym` (Farey polygons, Hecke/Atkin-Lehner/star, `split`/`lattice`/`qExpansion`/`petersson`, `fromEll`/`Hecke`/`Cusp`, `ellWeilCurve`, **Pollack-Stevens overconvergent $p$-adic $L$-functions** `msPadic*` + `ellPadicL`/`LambdaMu`/`Bsd`) | M26, M24 | **done 2026-12-21** |
| **M29** | `lib/math/lfun`: `LFun` (general motivic $L$-functions: Riemann, Dirichlet, Dedekind, Hecke, Grossencharacter, Artin, elliptic, genus-2, MF, eta quotient, QF, twists, `symPow`, `large`, `mfFromLfun`) + `Hgm` (**Hypergeometric Motives**, all 12 functions) | M25, M27, M28, M20 | **done 2026-12-21** |
| **M30** | `lib/compat/pari` Part 1: `PariGen` dynamic ADT + immutable `PariGen.ctx` + GP text parser/formatter + shallow 1-to-1 GP wrappers for NT, combinatorics, `znstar`, conversions, operators, 12 math iterators, polynomials, series, $p$-adics, linear algebra, quadratic forms, transcendental & sums | M11, M12, M14, M6 | **done 2026-12-20** |
| **M31** | `lib/compat/pari` Part 2: shallow GP wrappers for `nf`/`bnf`/`rnf`/`bnr`/`galois`/`gchar`/`nflist`/`thue`, `alg*`, `ell*`/`hyperell*`/`genus2*`/`forell`, `mf*`/`ms*`, `lfun*`/`hgm*`, all 46 member functions, PLUS `lib/compat/pari/plot` (`PariPlot`: all 33 `graphic` functions over `lib/plot`/`lib/draw`) + mechanical 1,364-function completeness verifier | M22, M29, M30 | **done 2026-12-21** |
| **M32** | 5-Tier Multi-Oracle Differential Harness (`bin/rune-external pariconf`, `tests/runner/pariconf.sml` vs live **PARI/GP 2.19.1**, **FLINT 3.0.1 / Arb / Calcium**, **Python SymPy / `mpmath` / `gmpy2` / SciPy**, **LMFDB / Cremona / DLMF fixtures**, and independent self-checkers) + QuickCheck `props.sml` suites across all libraries | M31 | **done 2026-12-21** |
| **M33** | 16 MiB Fixed-Heap Bomb Proof (`tests/runner/math-bomb-bound.sml` -> `math/@bomb-bound`), `-O2 --count` Benchmark Suite (`tests/lib/math/bench.sml`), and Four Standalone `RuneOnly` Examples (`examples/math/*`) | M31 | **done 2026-12-21** |
| **M34** | Full `runedoc` Pages (`docs/lib/math/*`, `docs/lib/compat/pari*`, refreshed `docs/lib/README.md`), `Makefile`/`tools.sml`/`exampleprojects.sml`/`AGENTS.md` wiring, `lib/compat/*` isolation check, `make docs`, `make check-docs-generated`, `--tier test-lib`, `test-repl`, `test-doc`, `pariconf --oracle-check`, `cross/@examples`, `scenarios/install/rbc`, `make check`, and `## Outcome` | M32, M33 | **done 2026-12-21** |

Parallelism in the DAG:

- After `M3` completes `lib/math/algebra` Part 1, **`M5 -> M6`** (`lib/math/realinf` extensions + `BallAnalysis` + `LSeries`) executes completely in parallel with **`M4 -> M7 -> M8`** (`Zn`/`FiniteField`/`nt`) and **`M9`** (`poly` Part 1).
- Once `M9` finishes, **`M12`** (`lib/math/padic`), **`M13 -> M14`** (`lib/math/linalg`), and **`M10 -> M11`** (`lib/math/poly` Parts 2-3) run in parallel.
- Once `M16` finishes (`Nf` + `Ideal`), **`M21 -> M22`** (`lib/math/csa`), **`M23 -> M24 -> M25`** (`lib/math/curve`), and **`M17 -> M18 -> M19 -> M20`** (`Bnf`/`Rnf`/`Bnr`/`Galois`/`GChar`) execute in three parallel tracks!
- Once `M26` finishes (`ModForm` core), **`M27`** (`ModForm` advanced) and **`M28`** (`ModSym` + overconvergent $p$-adic $L$-functions) execute in parallel.
- Once `M11`/`M12`/`M14`/`M6` finish, **`M30`** (`lib/compat/pari` Part 1) runs in parallel with the upper arithmetic-geometry stack (`M15`-`M29`).
- Once `M31` completes, **`M32`** (`pariconf` + `props`) and **`M33`** (`math/@bomb-bound` + `bench` + 4 `examples/math/` apps) run in parallel before `M34` final sign-off.

---

## Architectural Decisions (`D1`-`D15`)

```mermaid
flowchart BT
  rat["lib/rational (Tier-A 6-host, untouched)"]
  alg["lib/math/algebra (RING..FIELD, RingCtx, Zn, FiniteField, AbelianGroup, Perm, MathBits, MathData)"]
  flt["lib/math/float (refactored binary64)"]
  sts["lib/math/stats (refactored Dist, Stats)"]
  ri["lib/math/realinf (moved + SpecialBallExt + BallAnalysis + LSeries)"]
  nt["lib/math/nt (Prime, FactorInt, ArithFn, ZnStar, Comb, MathIter, Qfb)"]
  poly["lib/math/poly (IntPoly, RatPoly, PolyCtx, PolyFactor, SpecialPoly, MPoly, RatFunc, PowerSeries)"]
  padic["lib/math/padic (Padic, PadicPoly)"]
  la["lib/math/linalg (IntMat, RatMat, MatCtx, Lattice, QuadForm)"]
  nf["lib/math/nf (Nf, Ideal, Bnf, QuadField, Thue, Rnf, Bnr, Galois, GChar, NfTables)"]
  csa["lib/math/csa (AssocAlg, CsAlg)"]
  cur["lib/math/curve (Ell, EllDb, Hyperell)"]
  mf["lib/math/modform (ModForm, ModSym)"]
  lf["lib/math/lfun (LFun, Hgm)"]
  logic["lib/logic (Groebner unified on MathAlg.FIELD)"]
  cpari["lib/compat/pari (PariGen, Pari -- ISOLATED)"]
  cplot["lib/compat/pari/plot (PariPlot over lib/plot -- ISOLATED)"]

  rat --> alg
  rat --> ri
  alg --> ri
  alg --> logic
  flt --> sts
  alg --> nt
  ri --> nt
  nt --> poly
  ri --> poly
  poly --> padic
  nt --> padic
  poly --> la
  ri --> la
  nt --> la
  padic --> nf
  la --> nf
  poly --> nf
  ri --> nf
  nf --> csa
  nf --> cur
  padic --> cur
  poly --> cur
  ri --> cur
  cur --> mf
  nf --> mf
  padic --> mf
  la --> mf
  cur --> lf
  mf --> lf
  nf --> lf
  csa --> cpari
  lf --> cpari
  cpari --> cplot
```

### `D1` -- Single Comprehensive Monolithic Roadmap with Upfront Verified Signatures

`docs/plans/math/pari.md` serves as the complete, self-contained single source
of truth for the entire PARI/GP 2.19.1 port (`M0`-`M34`): all 15 architectural
decisions, algorithmic specifications across all 14 domains, the complete
1,364-function completeness ledger, and all **56** verbatim compiler-verified
and `runedoc --lint`-verified `*_sig.sml` headers upfront before any library
code is written.

### `D2` -- Exact PARI/GP 2.19.1 Functional Scope (1,364-Item Accounting)

Every one of the **1,364** description files in
`/home/ruud/math/pari/pari-2.19.1/src/functions/` is explicitly accounted for:

- **1,101 mathematical functions (`InScopeMath`):** all 19 pure mathematical
  categories (`algebras`, `combinatorics`, `elliptic_curves`,
  `hyperelliptic_curves`, `hypergeometric_motives`, `l_functions`,
  `linear_algebra`, `modular_forms`, `modular_symbols`, `number_fields`,
  `number_fields_galois`, `number_fields_relative`, `number_theoretical`,
  `operators`, `polynomials`, `quadratic`, `sums`, `transcendental`, `znstar`),
  all **63** `conversions`, all **46** `member_functions`, and all **13**
  mathematical generators in `programming` (`forprime`, `forprimestep`,
  `forcomposite`, `fordiv`, `fordivfactored`, `forfactored`, `forsquarefree`,
  `forpart`, `forperm`, `forsubgroup`, `forsubset`, `forvec`, `forell`).
- **33 plotting functions (`InScopePlot`):** all 33 `graphic` functions ported
  as a thin bridge (`lib/compat/pari/plot`, `PariPlot`) over Rune's existing
  `lib/plot` and `lib/draw`, keeping every Layer 1 `lib/math/*` library and
  core `lib/compat/pari` 100% zero-graphics.
- **230 excluded GP language/compiler/REPL entries (`ExcludedGP`):** `default`
  (48), `gp2c` (4), `gp2c_internal` (17), `symbolic_operators` (45), and the
  116 non-math scripting/I/O/REPL/debugger/parallel builtins in `programming`,
  each documented with its native Rune/SML equivalent in the ledger.

### `D3` -- Strictly Acyclic Nested `lib/math/*` Layer 1 Taxonomy

All Rune-only Layer 1 mathematical libraries live uniformly under `lib/math/*`
(parallel to `lib/language/*`, `lib/ffi/*`, `lib/test/*`): `lib/math/algebra`,
`lib/math/float`, `lib/math/stats`, `lib/math/realinf`, `lib/math/nt`,
`lib/math/poly`, `lib/math/padic`, `lib/math/linalg`, `lib/math/nf`,
`lib/math/csa`, `lib/math/curve`, `lib/math/modform`, and `lib/math/lfun`.
`lib/rational` remains untouched as Tier-A 6-host portable at `lib/rational`.
Notice how three subtle mathematical dependencies are resolved without cycles:

1. The pure analytic Dokchitser/Cohen-Molin functional-equation engine
   `LSeries` sits in `lib/math/realinf` (below `nf`, `curve`, `modform`, and
   `lfun`), so `Bnr.l1`, `Ell.l1`/`analyticRank`/`bsd`/`heegner`, `ModForm`,
   and `LFun` all share one engine with zero cycles.
2. Modular-symbol-dependent elliptic curve functions (`ellweilcurve`,
   `ellpadicL`, `ellpadiclambdamu`, `ellpadicbsd`) sit in `ModSym` inside
   `lib/math/modform` (above `curve`) and are re-exported under their GP names
   in `lib/compat/pari`.
3. `mffromlfun` sits in `LFun` inside `lib/math/lfun` (above `modform`), and
   `Thue` sits in `lib/math/nf` (above `Bnf`).

### `D4` -- Aggressive Refactoring of Existing `lib/math`, `lib/realinf`, and `lib/logic`

Per [math.md](math.md) (zero external users; backwards compatibility never
overrides architectural coherence):

- Legacy `lib/math` splits cleanly into `lib/math/float` (`Complex`, `Special`,
  `LinAlg`, `Optimize`, `Spline`, `Ode`) and `lib/math/stats` (`Dist`, `Stats`),
  with all internal callers updated in `M2`.
- `lib/realinf` moves to `lib/math/realinf` (`rune-repl --library math/realinf`
  and `:load math/realinf`), keeping all 14 existing modules intact and
  extending `SpecialBall` plus adding `BallAnalysis` and `LSeries` in-place
  (zero duplication with PARI's `transcendental` and `sums`).
- `lib/logic`'s `COEFF_FIELD` (`GroebnerFn`) unifies cleanly with
  `lib/math/algebra`'s `FIELD` (`RatField`, `Gf2Field`, `PrimeFieldFn`) in `M3`.

### `D5` -- Dual-Layer SML '97 Algebraic API (Static Functors + Runtime `RingCtx`)

To surpass both PARI's untyped `GEN` C API and SageMath's dynamic Python
`Parent`/`Element` hierarchy within SML '97:

1. **Static layer (`MathAlg`, `PolyFn`, `MatFn`, concrete `IntPoly`/`RatPoly`/`IntMat`/`RatMat`):**
   Compile-time rings implement the algebraic signature hierarchy (`EQ_TYPE` ->
   `MONOID` -> `GROUP` / `SEMI_RING` -> `RING` -> `COMM_RING` ->
   `INTEGRAL_DOMAIN` -> `EUCLIDEAN_DOMAIN` -> `FIELD` -> `ORDERED_FIELD` /
   `FINITE_FIELD` / `VALUED_FIELD`). Concrete specializations over `IntInf.int`
   and `Rational.t` incur zero dictionary indirection.
2. **Runtime layer (`RingCtx` + explicit domain handles):**
   Runtime-parameterized domains (`Zn.ring`, `FiniteField.field`, `Padic.field`,
   `Nf.t`, `Rnf.t`, `AssocAlg.t`, `CsAlg.t`, `Ell.curve_*`) pass their domain
   handle explicitly (`Nf.eltMul (k, a, b)`, `Ell.addCtx ctx (w, p, q)`) so
   elements remain lean and unboxed, and every runtime domain exposes a
   one-line conversion (`Zn.ringCtx`, `FiniteField.finiteFieldCtx`,
   `Padic.valuedFieldCtx`, `Nf.fieldCtx`, `AssocAlg.ringCtx`) into first-class
   immutable dictionaries `'a RingCtx.ring_ctx` / `'a field_ctx`. Generic
   engines (`PolyCtx`, `MatCtx`, `MPoly`, `RatFunc`, `PowerSeries`,
   `Ell.*Ctx`) therefore compose over arbitrary dynamic algebraic towers
   (e.g., $E(\mathbb{F}_{p^n})$, $K[x]$ over $K = \mathbb{Q}(\alpha)$,
   $M_d(K)$, $K((t))$) with full static SML type safety.

### `D6` -- Explicit Precision, Ball-First Rigor & Type-Level Proof Provenance

- **Zero mutable globals in Layer 1:** Every arbitrary-precision routine takes
  explicit `prec : int` (bits). Factoring, primality, and databases take
  explicit option records (`FactorInt.opts`, `MathData.config`) rather than
  global `realbitprecision`, `factor_proven`, `addprimes`, or `datadir`.
- **Ball-first numerical outputs:** Arbitrary-precision analytic routines
  return `RealBall.t` / `ComplexBall.t` enclosures (`BigFloat` used internally
  only for fast heuristic warm starts before certifying).
- **Honest rigor tagging:** Numerical acceleration routines without formal
  truncation theorems (`sumAlt`, `sumPos`, `limitNum`, `asympNum`, heuristic
  `LSeries` truncation) wrap outputs in `'a BallAnalysis.approx = {value, rigor}`
  distinguishing `MathError.Certified` from `MathError.Heuristic`.
- **Explicit proof provenance:** Primality and factoring expose
  `MathError.Proven | MathError.Probable` plus independently verifiable
  `Prime.cert`; class groups and Thue solvers expose
  `MathError.Unconditional | MathError.AssumedGRH` (only `Bnf.certify` or
  small-discriminant bounds promote to `Unconditional`); Mordell-Weil rank
  exposes `{lower, upper, sha2Rank, generators, proven}`.

### `D7` -- 100% Pure SML '97 Over GMP-Backed `IntInf` (Zero `_prim`, Rune-Only)

Every library under `lib/math/*` and `lib/compat/*` is 100% pure Standard ML
'97 (`0` `_prim`, `0` C FFI, `0` non-ASCII bytes, `0` top-level `open`),
leaving `runtime/`, `src/isa/`, `src/opt/`, `lib/basis/`, and `lib/rational/`
untouched. Asymptotically fast pure-SML algorithms over Rune's GMP-backed
`IntInf` (Lehmer/half-GCD, windowed Montgomery `modPow`, Newton `isqrt`/
`sqrtnInt`, Karatsuba/Kronecker/NTT polynomial multiplication, ECM/MPQS,
APR-CL/ECPP) provide strong performance; any future GMP VM primitive additions
(`mpz_gcd`/`mpz_powm`) remain cleanly decoupled in a separate runtime roadmap.
All `lib/math/*` and `lib/compat/*` libraries and `examples/math/*` are
Rune-only (excluded from `tests/runner/libhosts.sml` and `make check-cross`,
matching `lib/realinf`, `lib/logic`, `lib/crypto`, and `lib/binfmt`).

### `D8` -- External PARI Data Packages (`MathData` + Built-In Small Tables)

Never commit PARI's ~100 MiB external databases (`elldata`, `seadata`,
`galdata`, `galpol`, `nflistdata`, `nftables`) into git. Instead:

- `MathData` (`lib/math/algebra`) parses PARI's plain-text GP-literal data
  files under explicit `MathBudget.maxDataBytes` bounds from `cfg.dataDir`
  (falling back to `RUNE_MATH_DATA` / `PARI_DATADIR`).
- Built-in tiny tables handle small inputs offline with zero external files
  (`polGalois` degrees $\le 7$, Cremona conductors $N \le 100$, small modular
  polynomials), and `SpecialPoly.modularPoly` computes arbitrary levels on the
  fly via Sutherland's algorithm when `seadata` is absent.
- Missing external datasets raise `MathError.Error {kind = DataMissing, ...}`
  cleanly with instructions naming the required package.

### `D9` -- Full-`PariGen` Shallow `lib/compat/pari` + `lib/compat/pari/plot` & Isolation Rule

- `lib/compat/pari` exposes `PariGen` (a full dynamic `gen` sum type wrapping
  Layer 1 values, an immutable `ctx` record replacing GP's global defaults, and
  canonical GP text `parseGen`/`formatGen`) plus `Pari` exposing all **1,101**
  in-scope mathematical GP functions under exact GP names (member functions as
  `m_a1`..`m_zkst` to avoid SML `mod` and `Pari.eta`/`sign` clashes).
- `lib/compat/pari/plot` exposes `PariPlot` covering all **33** `graphic`
  functions over `lib/plot` and `lib/draw`.
- **Strict architectural isolation invariant:** No library under `lib/` (other
  than `lib/compat/pari/plot` requiring `compat/pari`) may ever list
  `compat/*` in its `library.build` `requires` clause. Enforced mechanically in
  `M1` inside `bin/rune-doc-check` (`docs-consistency` / `make check-docs`).

### `D10` -- First-Class Checked `Equivalents:` Paragraph in `runedoc`

In `M1`, `src/doc` (`runedoc`) gains `"Equivalents"` as a checked reserved
paragraph alongside `"Complexity"` and `"See also"`:

- Valid on signatures, structures, functors, types, exceptions, and values
  (`docextract.sml`).
- Syntax checked in `doctext.sml`: non-empty semicolon-separated clauses, each
  naming an external system and at least one backquoted symbol, e.g.
  `Equivalents: PARI/GP \`factorint\`; FLINT \`fmpz_factor\`; SageMath \`Integer.factor\`; Mathematica \`FactorInteger\`; SymPy \`factorint\`.`
- Rendered as a dedicated **Equivalents** cross-reference block in
  `docpage.sml`, documented in `docs/doc-comments.md`, and pinned by a golden
  `.ir`/`.md`/`.diag` test in `tests/doc/`.

### `D11` -- Structured Error Taxonomy & 16 MiB Fixed-Heap DoS Budgets

Every Layer 1 module uses `MathError.Error {kind, oper, msg}` for precondition
or resource violations and `option`/sum types for normal mathematical non-
existence (`invOpt`, `sqrtOpt`, `dlog`, `isPrincipal`, `solveOpt`, `isIsom`).
`MathBudget.t` caps bit lengths, polynomial/extension degrees, matrix
dimensions, series truncation orders, sieve/search iterations, factoring work,
and external data file sizes before allocation, proved inside a 16 MiB fixed
heap (`--heap-size 16777216 --heap-limit 16777216`) by `math/@bomb-bound`
(`M33`).

### `D12` -- Five-Tier Live Multi-Oracle Differential Verification (`pariconf`)

`bin/rune-external pariconf` (`tests/runner/pariconf.sml`, `M32`) verifies both
Layer 1 `lib/math/*` and `lib/compat/pari` across five independent tiers using
tools already installed on this workstation (with optional auto-detected hooks
for SageMath/GAP/Singular when present):

1. **PARI/GP 2.19.1** (`/home/ruud/math/pari/pari-2.19.1` via `gp-dyn` / C
   driver against `libpari-gmp.so.2.19.1` + translated `src/test/in/*` vectors).
2. **FLINT 3.0.1 / Arb / Calcium** (`/usr/include/flint`, `-lflint`).
3. **Python 3.12 + SymPy 1.12 + `mpmath` 1.2.1 + `gmpy2` + SciPy 1.11.4**.
4. **Curated LMFDB / Cremona / NIST DLMF golden fixtures** (genus-2 curves,
   modular forms/symbols, Artin representations, Stark units, CSAs, HGM).
5. **Independent mathematical self-verifiers** (ECPP/Pratt `verifyCert`,
   factor multiplication, $UA = H$ / $UAV = S$ unimodular HNF/SNF checks,
   Lov\'asz LLL checks, ideal product checks, Thue/`qfsolve` substitution,
   elliptic group associativity & Weil pairing bilinearity, Hecke commutativity
   $T_m T_n = T_{mn}$, Sturm equality, functional equation `checkFeq`, Dedekind
   zeta factorizations $\zeta_K(s) = \prod L(s, \chi)$).

### `D13` -- REPL Ergonomics (`rune-repl --library math/...`)

Building on Option R2 REPL library loading (`realinf.md` `D5`), `:load math/realinf`
continues to register automatic pretty-printers for `BigFloat`, `RealBall`,
`ComplexBall`, `RealInf`, and `ComplexInf`, and `math/algebra`..`math/lfun`
load cleanly via `:load math/nt`, `:load math/nf`, `:load math/curve`, or
`:load compat/pari`.

### `D14` -- Four Standalone `RuneOnly` Examples & `-O2 --count` Benchmarks

`M33` ships four standalone `RuneOnly` examples under `examples/math/`
(registered in `tests/runner/exampleprojects.sml`, each supporting default,
`--help`, and optional `--out DIR` PNG/SVG/PDF rendering via `lib/plot`) plus a
deterministic `-O2 --count` benchmark suite `tests/lib/math/bench.sml`.

### `D15` -- Clean Handoff to Layer 2 (`lib/symbolic`) and Layer 3 (`src/rsym`)

Every Layer 1 type in `lib/math/*` is immutable, referentially transparent,
explicitly parameterized by precision/domain contexts, and free of global
state or plotting dependencies -- allowing future `lib/symbolic` (SymPy-style
symbolic expressions & Calcium exact zero-equivalence) and `src/rsym`
(Mathematica/SageMath-style interactive CAS) to wrap `lib/math/*` directly.

---

## Mathematical, Algebraic & Algorithmic Specifications

### 1. `runedoc` First-Class `Equivalents:` Tag & `lib/compat/*` Isolation (`M1`)

#### 1.1 Extending `src/doc` (`runedoc`)
- **`src/doc/doctext.sml`:** Add `"Equivalents"` to `val keywords` alongside
  `"Complexity"` and `"See also"`. Add validation in `checkReserved`: require
  non-empty body containing at least one backquoted code span (`hasCode`),
  matching the exact rule used for `"See also"`. Reject modifiers on
  `"Equivalents"` (`modifier = NONE`).
- **`src/doc/docextract.sml`:** Allow `"Equivalents"` on `Signature`, `Struct`,
  `Functor`, `Type`, `Datatype`, `Exception`, `Value`, and `DeclarationDoc`
  places.
- **`src/doc/docpage.sml`:** Render `Reserved {keyword = "Equivalents", body, ...}`
  as `labelled ("Equivalents", body)` in both member cards and signature/module
  overview blocks (just below `See also` / `Complexity`).
- **`docs/doc-comments.md` & `tests/doc/`:** Add `Equivalents:` to the
  reserved-paragraph reference table and add a golden test
  `tests/doc/equivalents.{sml,ir,md,diag}` verifying valid rendering and
  diagnostic rejection of unquoted/empty `Equivalents:` paragraphs.

#### 1.2 Mechanical `lib/compat/*` Isolation Guard
- Add a check in `bin/rune-doc-check` (`docs-consistency` tier, run by
  `make check-docs`): scan every `lib/**/library.build` in the workspace; fail
  immediately if any library outside `lib/compat/` lists any `compat` or
  `compat/*` entry in its `requires` header (or `libraries` block).

### 2. Layer 1 Namespace Refactoring & `library.build` Blueprints (`M2`)

#### 2.1 Existing Callers Updated in `M2`
Splitting legacy `lib/math` -> `lib/math/float` + `lib/math/stats` and moving
`lib/realinf` -> `lib/math/realinf` touches a small, exact, audited set of
files (zero external users):

- **Libraries:** `lib/audio/library.build`, `lib/cube/library.build`,
  `lib/finance/library.build`, `lib/formula/library.build`,
  `lib/plot/library.build`, `lib/mathml/eval/library.build`,
  `lib/language/lisp/library.build`, `lib/language/scheme/library.build`
  (replacing `math` with `math/float` and/or `math/stats`, and `realinf` with
  `math/realinf`).
- **Tests, REPL & Examples:** `tests/lib/math/` -> `tests/lib/math/{float,stats}/`,
  `tests/lib/realinf/` -> `tests/lib/math/realinf/`,
  `tests/repl/library_realinf.{in,expected}` & `library_realinf_cli.in`
  (`:load math/realinf`, `--library math/realinf`),
  `tests/runner/{components.tsv,levels.tsv,tools.sml,exampleprojects.sml,realinfconf.sml,realinf-bomb-bound.sml,plotconf.sml,mathmlconf.sml}`,
  `examples/{plot,realinf,relation}/*`, `Makefile`, and `AGENTS.md`.
- **Zero changes** to `lib/rational/`, `lib/basis/`, `runtime/`,
  `tests/runner/libhosts.sml`, or any compiler build plan (`rune.plan`, etc.).

#### 2.2 Acyclic `library.build` Dependency Table

| Library Path | `requires` | Key Exported Structures & Functors |
|---|---|---|
| `lib/math/algebra` | `rational collections io` | `MathError`, `MathBudget`, `MathAlg`, `PrimeFieldFn`, `RingCtx`, `Zn`, `FiniteField`, `AbelianGroup`, `Perm`, `MathBits`, `MathData` |
| `lib/math/float` | `collections` | `Complex`, `Special`, `LinAlg`, `Optimize`, `Spline`, `Ode` |
| `lib/math/stats` | `collections math/float` | `Dist`, `Stats` |
| `lib/math/realinf` | `rational collections math/algebra` | `Mag`, `BigFloat`, `RealBall`, `ComplexBall`, `RealConst`, `RealElem`, `ComplexElem`, `BallSeries`, `SpecialBall`, `BallLinAlg`, `BallCalc`, `BallAnalysis`, `LSeries`, `RealInf`, `ComplexInf`, `RealInfRepl` |
| `lib/math/nt` | `rational collections random math/algebra math/realinf` | `Prime`, `FactorInt`, `ArithFn`, `ZnStar`, `Comb`, `MathIter`, `Qfb` |
| `lib/math/poly` | `rational collections math/algebra math/realinf math/nt` | `IntPoly`, `RatPoly`, `PolyFn`, `PolyCtx`, `PolyFactor`, `SpecialPoly`, `MPoly`, `RatFunc`, `PowerSeries` |
| `lib/math/padic` | `rational collections math/algebra math/nt math/poly` | `Padic`, `PadicPoly` |
| `lib/math/linalg` | `rational collections math/algebra math/realinf math/nt math/poly` | `IntMat`, `RatMat`, `MatFn`, `MatCtx`, `Lattice`, `QuadForm` |
| `lib/math/nf` | `rational collections random math/algebra math/realinf math/nt math/poly math/padic math/linalg` | `Nf`, `Ideal`, `Bnf`, `QuadField`, `Thue`, `Rnf`, `Bnr`, `Galois`, `GChar`, `NfTables` |
| `lib/math/csa` | `rational collections random math/algebra math/realinf math/nt math/poly math/padic math/linalg math/nf` | `AssocAlg`, `CsAlg` |
| `lib/math/curve` | `rational collections random math/algebra math/realinf math/nt math/poly math/padic math/linalg math/nf` | `Ell`, `EllDb`, `Hyperell` |
| `lib/math/modform` | `rational collections math/algebra math/realinf math/nt math/poly math/padic math/linalg math/nf math/curve` | `ModForm`, `ModSym` |
| `lib/math/lfun` | `rational collections math/algebra math/realinf math/nt math/poly math/linalg math/nf math/curve math/modform` | `LFun`, `Hgm` |
| `lib/compat/pari` | `rational collections random math/algebra math/realinf math/nt math/poly math/padic math/linalg math/nf math/csa math/curve math/modform math/lfun` | `PariGen`, `Pari` *(isolated; zero reverse deps)* |
| `lib/compat/pari/plot` | `compat/pari plot draw image svg pdf color geom2d` | `PariPlot` *(isolated; zero reverse deps)* |

### 3. Core Algebra, Finite Fields, Groups & Data Reader (`lib/math/algebra`, `M3`-`M4`)

- **`MathAlg` & `RingCtx`:** Every static `RING`/`FIELD` structure lifts into
  `'a RingCtx.ring_ctx` / `'a field_ctx` with zero algorithm duplication.
  `lib/logic`'s `COEFF_FIELD` becomes a structural supertype/alias compatible
  with `MathAlg.FIELD` (`RatField`, `Gf2Field`, `PrimeFieldFn`).
- **`Zn` ($\mathbb{Z}/n\mathbb{Z}$):** Montgomery multiplication for large odd
  moduli $n \ge 2^{128}$, extended-GCD inversion, arbitrary-modulus CRT
  (`chinese` handling non-coprime moduli via $\gcd(n_1, n_2) \mid (a_1 - a_2)$).
- **`FiniteField` ($\mathbb{F}_{p^n}$):** Deterministic Conway/sparse monic
  irreducible selection (`ffinit`) via Rabin irreducibility testing, fast
  Frobenius matrix precomputation for $x^{p^k}$, Pohlig-Hellman + Pollard-$\rho$
  / index-calculus discrete logarithms (`fflog`), and Lenstra/Allombert
  compatible subfield lattice embeddings (`ffembed`, `ffextend`, `ffmaprel`)
  making diagrams commute canonically across towers $\mathbb{F}_p \subset
  \mathbb{F}_{p^d} \subset \mathbb{F}_{p^n}$.
- **`AbelianGroup` & `Perm`:** Descending-divisibility SNF invariants
  $d_r \mid \dots \mid d_1$ (matching PARI's `.cyc`), canonical HNF subgroup
  enumeration (`subgrouplist` via prime-power Sylow decomposition + Hermite
  backtracking), Pontryagin dual character arithmetic, and Lehmer-ranked
  permutations (`numtoperm`/`permtonum`).
- **`MathData`:** Pure-SML recursive-descent parser for PARI's GP data literal
  subset (`[a, b, ...]`, integers, rationals, strings, `Vecsmall([...])`,
  univariate/bivariate polynomials in `x`, `y`), enforcing `maxDataBytes` and
  explicit nesting depth caps before allocation.

### 4. Arbitrary-Precision Analysis & Analytic $L$-Series Core (`lib/math/realinf`, `M5`-`M6`)

- **`SpecialBall` extensions (`M5`):**
  - **Tricomi $U(a, b, z)$ (`hyperU`):** Connection formula via ${}_1F_1$ for
    moderate $|z|$ and rigorous Poincare/Olver asymptotic expansion for large
    $|z|$ (matching Arb `acb_hypgeom_u`).
  - **Hankel $H_\nu^{(1,2)}$ & Bessel zeros (`besselJZero`, `besselYZero`):**
    McMahon asymptotic initial guesses polished with certified interval Newton
    on $J_\nu, Y_\nu$ using Wronskian/derivative recurrences.
  - **Lerch transcendent $\Phi(\lambda, s, a)$ & MZVs (`zetaMult*`, `polylogMult`):**
    Euler-Maclaurin + Borwein/Broadhurst-Bradley-Crandall Holder convolution
    and Lyndon-word dual conversion.
  - **Inverse Mellin Gamma kernels (`gammaMellinInvInit/Inv/Asymp`):**
    Dokchitser (2004) / Molin (2010) power-series + asymptotic ODE evaluation
    of $K(t) = \frac{1}{2\pi i}\int \gamma(s) t^{-s}\,ds$ powering `LSeries`.
  - **Modular/elliptic (`dedekindEta`, `weber`, `thetaNull*`, `ellJacobi`):**
    $SL(2, \mathbb{Z})$ fundamental-domain reduction with exact 24th-root-of-
    unity multiplier system for $\eta(\tau)$ and Weber $f, f_1, f_2$.
- **`BallAnalysis` (`M6`):**
  - Double-exponential Takahasi-Mori / Molin `intNum` handling finite,
    semi-infinite, doubly-infinite, algebraic-singularity, and exponential-decay
    endpoints; Cauchy `intCirc`; alternating-zero `intNumOsc`; Romberg
    `intNumRomb`; Gauss-Legendre `intNumGauss`.
  - Cohen-Villegas-Zagier Chebyshev acceleration (`sumAlt`), van Wijngaarden
    condensation (`sumPos`), Euler-Maclaurin (`sumNum`), Abel-Plana (`sumNumAp`),
    Lagrange (`sumNumLagrange`), Monien (`sumNumMonien`), Sidi (`sumNumSidi`),
    exact polygamma rational sums (`sumNumRat`), prime-zeta Euler sums/products
    (`sumEulerRat`, `prodEulerRat`), Zagier/Richardson `limitNum` & `asympNum*`,
    and numerical derivatives `derivNum`. Every heuristic routine tags its
    result `MathError.Heuristic`; certified routines tag `MathError.Certified`.
- **`LSeries` (`M6`):**
  Implements the complete Dokchitser / Cohen-Molin approximate functional
  equation engine:
  $$\Lambda(s) = N^{s/2} \gamma(s) L(s) = \varepsilon \Lambda^*(k - s),$$
  with automatic term-count and working-bit-precision sizing (`cost`), inverse
  Mellin table caching (`init`), arbitrary-order derivatives (`eval`, `lambda`),
  Hardy $Z$-function (`hardy`), analytic order of vanishing (`orderZero`),
  Turing/sign-change critical-line zero isolation (`zeros`), functional-equation
  self-check (`checkFeq`), root-number/residue solver (`rootRes`), theta
  series (`theta*`), and algebraic combinators (`mul`, `divL`, `dual`, `shift`).

### 5. Elementary Number Theory, Primality Proving, Factoring & Binary Forms (`lib/math/nt`, `M7`-`M8`)

- **Primality & Certificates (`Prime`):**
  - Fast small-prime wheel sieve + segmented Meissel-Lehmer / LMO `primePi`.
  - Deterministic Miller-Rabin for $n < 2^{64}$ (7-base Sinclair/Sorenson-
    Webster set) and strong Baillie-PSW (`isPseudoPrime`, Lucas + Miller-Rabin).
  - Unconditional proving (`isPrime`): **APR-CL** (Adleman-Pomerance-Rumely /
    Cohen-Lenstra Jacobi sums) and **Atkin-Morain ECPP** (CM elliptic curves
    over $\mathbb{Z}/n\mathbb{Z}$ via `Qfb` + Hilbert/Weber class polynomials),
    emitting an independently verifiable `Prime.cert` chain (`verifyCert` checks
    every downrun step using only modular arithmetic and curve group ops!).
- **Multi-Stage Integer Factoring (`FactorInt`):**
  Trial division (up to adaptive bound) -> perfect-power check -> Pollard
  $\rho$ (Brent cycle detection with batched GCD) -> Shanks **SQUFOF** (for
  60-110 bit factors) -> **Lenstra ECM** (Montgomery $XZ$ coordinates, stage 1
  + stage 2 baby-step giant-step) -> **Self-Initializing MPQS** (sieve +
  GF(2) structured Gaussian elimination / Lanczos). Returns explicit
  `provenance = Proven | Probable`. Includes Lehmer/half-GCD `gcd`/`gcdExt`/
  `halfGcd` and Coppersmith/Lenstra `divisorsLenstra`.
- **`ZnStar`, Conrey Characters & `Comb`:**
  Structure of $(\mathbb{Z}/N\mathbb{Z})^\times$, Pohlig-Hellman + Pollard-$\rho$
  / BSGS / Gaussian-integer index-calculus `znLog`, Coppersmith small-root
  finder (`zncoppersmith` using `Lattice.lll`), Conrey Dirichlet character
  bijection, conductor/primitive reduction, Gauss sums, exact Bernoulli/Euler
  via binary splitting, Hardy-Ramanujan-Rademacher `numbPart`, and all 12
  pure-math `MathIter` lazy streams.
- **Binary Quadratic Forms (`Qfb`):**
  Definite ($D < 0$) and indefinite ($D > 0$) composition, Shanks NUCOMP/NUDUPL
  with $L = \lfloor |D/4|^{1/4} \rfloor$, reduction with explicit `SL_2(Z)`
  matrices (`redSl2`), Shanks BSGS / subexponential class numbers (`classNo`),
  Kronecker-Hurwitz `hurwitzClassNo`, Cornacchia's algorithm, and `qfbsolve`.

### 6. Polynomials, Factorization, Root Finding & Series (`lib/math/poly`, `M9`-`M11`)

- **Fast Multiplication & GCD (`IntPoly`, `RatPoly`):**
  Schoolbook ($d < 24$), Karatsuba ($24 \le d < 128$), Kronecker integer
  packing delegating directly to GMP `IntInf.*` ($d \ge 128$)! Subresultant
  PRS and modular CRT GCD/resultant/discriminant, half-GCD, quadratic Hensel
  lifting.
- **Factorization (`PolyCtx`, `PolyFactor`):**
  - Over $\mathbb{F}_p$ and $\mathbb{F}_{p^n}$: Yun square-free (`factorSqf`),
    distinct-degree (`factorDdf`), Cantor-Zassenhaus equal-degree
    (`factorCantor`), cyclotomic splitting (`factorModCyclo`).
  - Over $\mathbb{Z}[x]$ and $\mathbb{Q}[x]$: primitive square-free reduction,
    good-prime modular factorization, quadratic Hensel lift to Landau-Mignotte
    bound, and **van Hoeij's (2002) LLL knapsack recombination** (polynomial
    time even on Swinnerton-Dyer polynomials, falling back to Zassenhaus only
    for tiny factor counts $r \le 4$).
- **Roots & Special Polynomials:**
  Sturm sequences + Descartes/Vincent-Collins-Akritas (VCA) real root isolation
  (`rootsReal`), **Sch\"onhage splitting-circle** + Aberth-Ehrlich/Krawczyk
  complex root certification (`rootsComplex`), cyclotomic/subcyclotomic/
  orthogonal/Zagier polynomials, Hilbert/Weber class polynomials (`polClass`),
  and modular polynomials $\Phi_\ell(X, Y)$ (`polModular`: reads `seadata` when
  present, or computes via Sutherland's CRT/isogeny algorithm on the fly).
- **Multivariate, Rational Functions & Power Series (`MPoly`, `RatFunc`, `PowerSeries`):**
  Multivariate factoring over $\mathbb{Z}[x_1,\dots,x_n]$ (Wang/Kaltofen Hensel
  lifting), `diffOp`, `substVec`, canonical $K(x)$ rational functions, and
  truncated Laurent series $K((x))$ with Newton inversion/reversion/exp/log/sqrt,
  Hadamard convolution, Laplace transform, and LLL/Hermite-Pad\'e `serAlgDep` &
  `serDiffDep`.

### 7. $p$-adic Fields & Local Extensions (`lib/math/padic`, `M12`)

- Canonical $p$-adic representation $p^v (u + O(p^e))$ with $u \in [1, p^e)$
  coprime to $p$, Hensel square/`n`-th roots, Teichm\"uller lifts via Newton
  iteration $x \mapsto x - (x^p - x)/(p x^{p-1} - 1)$, $p$-adic `exp`/`log`
  (argument reduction + binary splitting), Morita $\Gamma_p(a)$ (Mahler /
  Dwork series), Newton polygons (`newtonPoly`), Hensel lifting (`padicAppr`),
  **Round-4 / Montes** $p$-adic polynomial factorization (`factorPadic`),
  Teichm\"uller polynomials, and Pauli-Roblot local field enumeration
  (`padicFields`).

### 8. Exact Linear Algebra, Lattices & Quadratic Forms (`lib/math/linalg`, `M13`-`M14`)

- **Exact & Modular Matrices (`IntMat`, `RatMat`, `MatCtx`):**
  Fraction-free Bareiss & CRT-modular determinants, Dixon $p$-adic lifting
  rational linear solves, **column Hermite Normal Form** (`hnf`, `hnfMod`,
  `hnfModId`, matching PARI's column-lattice convention, with optional
  unimodular transform $A U = H$), **Smith Normal Form** (`snf` with
  $d_{i+1} \mid d_i$ and unimodular $U A V = D$), Howell normal form over
  $\mathbb{Z}/d\mathbb{Z}$ (`modHnf`, `kerMod`, `imageMod`, `solveMod`),
  Frobenius rational canonical form, Hessenberg reduction, Ryser permanent,
  and `matrixqz`.
- **Lattices (`Lattice`):**
  Nguyen-Stehl\'e **L$^2$** exact/Gram LLL (`lll`, `lllGram`, `lllBall`),
  LLL/PSLQ integer and algebraic relation finders (`linDep`, `algDep`),
  Fincke-Pohst / Schnorr-Euchner short- and closest-vector enumeration
  (`qfMinim`, `qfCvp`, `qfRep`, lazy `forQfVec`), **Plesken-Souvignier**
  lattice automorphism & isomorphism backtracking (`qfAuto`, `qfIsomInit`,
  `qfIsom`, `qfOrbits`), and Voronoi perfection rank (`qfPerfection`).
- **Quadratic Forms (`QuadForm`):**
  Lagrange/Gauss diagonalization, Sylvester inertia (`qfsign`), certified
  Cholesky/Jacobi via `BallLinAlg`, determinant minimization (`qfMinimize`),
  and **Denis Simon's `qfSolve` & `qfParam`** (indefinite isotropic vectors in
  dimension $n \ge 3$ using indefinite LLL + Hasse-Minkowski local obstruction
  certificates!).

### 9. Algebraic Number Fields, CFT & Galois Theory (`lib/math/nf`, `M15`-`M20`)

- **Maximal Orders & Elements (`Nf`, `Ideal`):**
  Dedekind criterion + **Zassenhaus Round 2 & Ford-Zassenhaus Round 4** for
  maximal orders $\mathcal{O}_K$ and discriminants, `polred`/`polredbest`/
  `polredabs` via Fincke-Pohst on the $T_2$ lattice, Trager/Belabas polynomial
  factorization over $K$ (`nffactor`), Dedekind-Kummer & Buchmann-Lenstra prime
  ideal decomposition (`idealprimedec`), ideal HNF & two-element arithmetic,
  ray-modulus unit groups $(\mathcal{O}_K / \mathfrak{m})^*$ (`idealstar`/
  `ideallog`), Frobenius & higher ramification groups, and Kl\"uners-Pohst
  subfield enumeration (`nfsubfields*`).
- **Class Groups, Units & Thue (`Bnf`, `QuadField`, `Thue`):**
  **Buchmann's subexponential relation-lattice algorithm** (smooth ideals over
  factor base, HNF relation matrix, Dirichlet regulator & LLL compact unit
  representation), **unconditional GRH-free certification (`bnfCertify`)**
  proving every prime ideal up to the Bach/Minkowski bound lies in the
  generated subgroup, principal ideal testing (`bnfisprincipal`), $S$-units,
  norm equations (`bnfisnorm`/`bnfisintnorm`), Jaulent $l$-adic logarithmic
  class groups (`bnflog*`), quadratic specializations (`QuadField`), and
  **Baker + Bilu-Hanrot** Thue equation solving (`Thue`).
- **Relative Extensions & Class Field Theory (`Rnf`, `Bnr`):**
  Cohen's Dedekind pseudo-matrix HNF/SNF (`nfHnf`, `nfSnf`), Steinitz classes,
  relative orders/ideals, Kummer theory (`rnfKummer`), ray class groups
  (`bnrInit`), Artin conductors, abelian class field construction
  (`bnrClassField` combining Kummer extensions and **Stark units** over totally
  real bases via `LSeries`), `bnrL1`, Artin root numbers, and Grunwald-Wang.
- **Galois Groups, Grossencharacters & Field Tables (`Galois`, `GChar`, `NfTables`):**
  **Allombert's $p$-adic Galois group algorithm** (`galoisInit`,
  `galoisSplittingInit`), Stauduhar transitive group identification
  (`polGalois`: built-in for $\deg \le 7$, `galdata` for $8 \le \deg \le 11$),
  `galpol` queries, Dixon character tables (`galoisCharTable`), Hecke
  Grossencharacters (`GChar`), `nfList` (`nflistdata`/`nftables`), and
  cyclotomic Iwasawa invariants (`subcyclo*`).

### 10. Associative & Central Simple Algebras (`lib/math/csa`, `M21`-`M22`)

- **`AssocAlg`:** Finite-dimensional algebras over $\mathbb{Q}$ and
  $\mathbb{F}_p$, Jacobson radical (Dickson/Ronyai trace-form & Meataxe
  criteria), **Wedderburn-Malcev** simple decomposition (`simpleDec`), central
  idempotents, center, quotients, tensor products, group algebras, and
  isomorphism checking.
- **`CsAlg`:** Cyclic algebras $(L/K, \sigma, b)$ and quaternion algebras
  $(a, b)_K$ over arbitrary number fields $K$, local Hasse invariants at all
  finite and real places (`hasse*`), Albert-Brauer-Hasse-Noether global
  splitting test & explicit splitting isomorphism (`split`, Aurel Page's
  algorithm), Skolem-Noether conjugation, Eichler orders, residue matrix
  reductions `algModPr`, and maximal orders / lattice transporter arithmetic
  (`lat*`).

### 11. Elliptic & Hyperelliptic / Genus-2 Curves (`lib/math/curve`, `M23`-`M25`)

- **`Ell` & `EllDb`:**
  - General Weierstrass group law over any `FieldCtx` plus specialized fast
    implementations over $\mathbb{Q}$, $K$, $\mathbb{F}_q$, $\mathbb{C}$,
    $\mathbb{Q}_p$.
  - **Tate's algorithm** (`localRed`/`globalRed`, Kodaira types, Tamagawa
    numbers, minimal models, root numbers via Rohrlich/Halberstadt formulas).
  - **Point counting over $\mathbb{F}_q$:** Baby-Step Giant-Step / Pollard
    $\rho$ for small $q$, **Schoof-Elkies-Atkin (SEA)** using `seadata` (or
    on-the-fly modular polynomials) for large $q$, Miller's algorithm for Weil
    and Tate pairings, V\'elu isogenies & full $\mathbb{Q}$-isogeny graphs
    (`isomat`/`isotree`).
  - **Complex analytic:** AGM periods $(\omega_1, \omega_2)$, quasi-periods
    $(\eta_1, \eta_2)$, Weierstrass $\wp, \wp', \zeta, \sigma$ directly via
    `lib/math/realinf`'s `SpecialBall`, elliptic log/exp (`pointToZ`/`zToPoint`),
    modular parametrization `taniyama`, formal group series.
  - **Arithmetic & BSD:** Silverman/Cremona N\'eron-Tate heights, `LSeries`-
    backed `l1`/`analyticRank`/`bsd`/`modDegree`, **Gross-Zagier Heegner
    points** (`heegner`), **Cremona/Simon 2-descent** (`rankInit`/`rank`/
    `twoCover`/`generators`/`saturation`/`ratPoints`), Kedlaya/Harvey $p$-adic
    Frobenius & Mazur-Tate $p$-adic heights, and Cremona `EllDb` (`elldata`,
    `forell`).
- **`Hyperell`:**
  - **Qing Liu's genus-2 reduction** (`genus2Red`, Namikawa-Ueno types,
    conductor), Igusa-Clebsch / Igusa invariants (`genus2Igusa`), Stoll-Cremona
    reduction & minimal/extremal integral models, **Kedlaya-Harvey** $p$-adic
    Frobenius on Monsky-Washnitzer cohomology (`padicFrobenius`, `charPoly`,
    `genus2CharPoly`), Molin-Neurohr complex Abel-Jacobi period matrices
    (`periods`), Stoll's `ratpoints` sieve, and geometric automorphisms /
    isomorphisms (`auto`, `isIsom`).

### 12. Modular Forms & Modular Symbols (`lib/math/modform`, `M26`-`M28`)

- **`ModForm`:**
  Belabas-Cohen modular forms engine: closed-form Riemann-Roch/Selberg-Eichler
  dimensions & trace forms (`dim`, `traceForm`), space bases via Eisenstein
  products + trace-form Hecke translates (`init`, `basis`), eigenform splitting
  over number fields (`eigenBasis`, `split`), Atkin-Lehner involutions, cusp
  widths/valuations, Sturm bounds, Collins/Nelson Petersson inner products &
  period polynomials, Rankin-Cohen brackets, **Kohnen plus-space & Shimura
  lifts** for half-integral weight, and Schaeffer/Belabas weight-1 dihedral/
  exotic Galois projective representations (`galoisType`, `galoisProjRep`).
- **`ModSym`:**
  Manin symbols on $\Gamma_0(N)$, Kulkarni Farey symbols & hyperbolic polygons,
  Hecke/Atkin-Lehner/star operators, rational/integral lattices, $q$-expansions,
  strong Weil curve extraction (`ellWeilCurve`), and **Pollack-Stevens
  overconvergent $p$-adic modular symbols** (`padicInit`, `toOms`, `omsEval`,
  `padicMoments`, `padicSeries`, `padicL`, `ellPadicL`, `ellPadicLambdaMu`,
  `ellPadicBsd`).

### 13. Motivic $L$-Functions & Hypergeometric Motives (`lib/math/lfun`, `M29`)

- **`LFun`:** Wires all arithmetic objects into `LSeries`: Riemann zeta,
  Dirichlet, Dedekind, Hecke, Grossencharacter, Dokchitser/Tim-Dokchitser
  Artin $L$-functions (Brauer induction over `Galois.charTable`), elliptic and
  genus-2 curves, modular forms, eta quotients, Epstein zeta of quadratic
  forms, twists, symmetric powers, Booker/Molin large-$t$ evaluation
  (`lfunLarge`), critical period polynomials (`mfSpec`), and `mfFromLfun`.
- **`Hgm`:** Roberts-Rodriguez-Villegas-Watkins hypergeometric motives:
  cyclotomic/alpha/gamma parameter conversions, Beukers-Cohen-Mellit finite-
  field hypergeometric trace formula (`coef`, `coefs`, `eulerFactor`),
  enumeration by degree (`byDegree`), quadratic twists, and wild-conductor
  motivic $L$-functions (`toLFun`).

### 14. Isolated Shallow Compatibility Facade (`lib/compat/pari` + `lib/compat/pari/plot`, `M30`-`M31`)

- Every function in `Pari` (`1,101` vals) and `PariPlot` (`33` vals) is strictly
  a **shallow adapter** (argument unpacking from `PariGen.gen list`, flag
  decoding to explicit Layer 1 record options, single call into `lib/math/*` or
  `lib/plot`/`lib/draw`, re-wrapping into `PariGen.gen`). Zero non-trivial
  mathematical algorithms live in `lib/compat/pari`.
- `PariGen.parseGen` and `PariGen.formatGen` round-trip GP values cleanly so
  `pariconf` can evaluate identical GP expressions in `/home/ruud/math/pari/pari-2.19.1`
  and `lib/compat/pari` and compare outputs mechanically.

### 15. Multi-Oracle Conformance, Security Budgets, Benchmarks & Examples (`M32`-`M33`)

- **`bin/rune-external pariconf` (`tests/runner/pariconf.sml`):**
  Organized into **20 domain check suites** (1. `algebra-zn-ff-perm`,
  2. `special-ball-ext-vs-pari-arb-mpmath`, 3. `analysis-sums-intnum-vs-pari-mpmath`,
  4. `primes-aprcl-ecpp-vs-pari-flint-sympy`, 5. `factorint-ecm-mpqs-vs-pari-flint-sympy`,
  6. `arithfn-znstar-conrey-vs-pari-flint`, 7. `comb-partitions-qfb-vs-pari-flint`,
  8. `poly-arith-ff-factor-vs-pari-flint-sympy`, 9. `poly-zfactor-roots-special-vs-pari-flint`,
  10. `mpoly-rfrac-series-vs-pari-flint-sympy`, 11. `padic-fields-factor-vs-pari-flint`,
  12. `linalg-hnf-snf-mod-vs-pari-flint-sympy`, 13. `lattice-lll-svp-auto-qfsolve-vs-pari-flint`,
  14. `nf-ideal-polred-vs-pari-flint-sympy`, 15. `bnf-certify-quad-thue-vs-pari-lmfdb`,
  16. `rnf-bnr-galois-gchar-vs-pari-lmfdb`, 17. `csa-assoc-hasse-split-vs-pari-lmfdb`,
  18. `ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona`, 19. `hyperell-genus2-modform-modsym-vs-pari-lmfdb`,
  20. `lfun-hgm-compat-pari-plot-vs-pari-arb`).
  Supports `--no-oracle` (offline self-verifiers + golden LMFDB/Cremona/DLMF
  fixtures) and `--oracle-check` (all 5 live tiers; auto-detects optional
  SageMath/GAP/Singular).
- **16 MiB Fixed-Heap Bomb Proof (`tests/runner/math-bomb-bound.sml` -> `math/@bomb-bound`):**
  Runs under `--heap-size 16777216 --heap-limit 16777216` proving clean
  `MathError.Error {kind = Budget | Domain | DataMissing, ...}` rejection on
  10 bomb classes: giant-exponent factoring/ECPP budget exhaustion, degree-
  10,000 polynomial/matrix DoS, deeply nested GP data-file bomb (`MathData`),
  huge `numbPart`/`partitions` cap, singular/degenerate elliptic & genus-2
  curves, high-level/weight `ModForm`/`ModSym` dimension bomb, unseparated
  `BallAnalysis` / `LSeries` divergence bomb, huge `Ideal.list`/`NfTables`
  enumeration cap, and `PariPlot` extreme-sample bomb.
- **Four Standalone `RuneOnly` Examples (`examples/math/`):**
  1. `nt_factoring_and_ecpp.{build,sml}` -- RSA-scale ECM/MPQS factoring,
     independent ECPP certificate generation/verification, Conrey character
     Gauss sums, and prime-counting plots (`--out DIR`).
  2. `number_fields_and_class_groups.{build,sml}` -- Round-4 maximal orders,
     unconditional `Bnf.certify` on cubic/quartic/sextic fields, Thue equation
     solving, Stark ray class fields, and quaternion Hasse invariants.
  3. `elliptic_curves_bsd_and_heegner.{build,sml}` -- Cremona curves (rank 0,
     1, 2), Tate reduction, SEA over large finite fields, Heegner point
     construction, 2-descent verification, BSD ratios, and genus-2 Liu
     reduction + real-locus plots (`--out DIR`).
  4. `modular_forms_and_lfunctions.{build,sml}` -- Newform eigenbases, Hecke
     eigenvalues, Shimura/Kohnen lifts, Pollack-Stevens $p$-adic $L$-functions,
     critical-line Hardy $Z$ zeros of motivic & HGM $L$-functions, plus
     critical-strip plots (`--out DIR`).

---

## Complete 1,364-Function PARI/GP 2.19.1 Completeness Ledger

Total PARI/GP 2.19.1 function descriptions accounted for: **1364 / 1,364 (100.0%)** -- **1101** mathematical functions (`lib/math/*` + `lib/compat/pari`), **33** plotting functions (`lib/compat/pari/plot` over `lib/plot`/`lib/draw`), and **230** GP scripting/REPL/compiler/operator items explicitly documented as `N/A`.

| PARI/GP 2.19.1 Category | Total | Math (`lib/math/*` + `Pari`) | Plot (`PariPlot`) | Excluded GP (`N/A`) |
|---|---:|---:|---:|---:|
| `algebras` | 80 | 80 | 0 | 0 |
| `combinatorics` | 21 | 21 | 0 | 0 |
| `conversions` | 63 | 63 | 0 | 0 |
| `default` | 48 | 0 | 0 | 48 |
| `elliptic_curves` | 95 | 95 | 0 | 0 |
| `gp2c` | 4 | 0 | 0 | 4 |
| `gp2c_internal` | 17 | 0 | 0 | 17 |
| `graphic` | 33 | 0 | 33 | 0 |
| `hyperelliptic_curves` | 21 | 21 | 0 | 0 |
| `hypergeometric_motives` | 12 | 12 | 0 | 0 |
| `l_functions` | 29 | 29 | 0 | 0 |
| `linear_algebra` | 91 | 91 | 0 | 0 |
| `member_functions` | 46 | 46 | 0 | 0 |
| `modular_forms` | 69 | 69 | 0 | 0 |
| `modular_symbols` | 31 | 31 | 0 | 0 |
| `number_fields` | 112 | 112 | 0 | 0 |
| `number_fields_galois` | 55 | 55 | 0 | 0 |
| `number_fields_relative` | 45 | 45 | 0 | 0 |
| `number_theoretical` | 67 | 67 | 0 | 0 |
| `operators` | 22 | 22 | 0 | 0 |
| `polynomials` | 65 | 65 | 0 | 0 |
| `programming` | 129 | 13 | 0 | 116 |
| `quadratic` | 23 | 23 | 0 | 0 |
| `sums` | 39 | 39 | 0 | 0 |
| `symbolic_operators` | 45 | 0 | 0 | 45 |
| `transcendental` | 75 | 75 | 0 | 0 |
| `znstar` | 27 | 27 | 0 | 0 |
| **TOTAL** | **1364** | **1101** | **33** | **230** |

#### Category `algebras` (80 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `algadd` (`algadd`) | Ported (Math) | `lib/math/csa`: AssocAlg (algadd) | `Pari.algadd` |
| `algalgtobasis` (`algalgtobasis`) | Ported (Math) | `lib/math/csa`: CsAlg (algalgtobasis) | `Pari.algalgtobasis` |
| `algaut` (`algaut`) | Ported (Math) | `lib/math/csa`: CsAlg (algaut) | `Pari.algaut` |
| `algb` (`algb`) | Ported (Math) | `lib/math/csa`: CsAlg (algb) | `Pari.algb` |
| `algbasis` (`algbasis`) | Ported (Math) | `lib/math/csa`: CsAlg (algbasis) | `Pari.algbasis` |
| `algbasistoalg` (`algbasistoalg`) | Ported (Math) | `lib/math/csa`: CsAlg (algbasistoalg) | `Pari.algbasistoalg` |
| `algbasistoquat` (`algbasistoquat`) | Ported (Math) | `lib/math/csa`: CsAlg (algbasistoquat) | `Pari.algbasistoquat` |
| `algcenter` (`algcenter`) | Ported (Math) | `lib/math/csa`: AssocAlg (algcenter) | `Pari.algcenter` |
| `algcentralproj` (`algcentralproj`) | Ported (Math) | `lib/math/csa`: AssocAlg (algcentralproj) | `Pari.algcentralproj` |
| `algchar` (`algchar`) | Ported (Math) | `lib/math/csa`: AssocAlg (algchar) | `Pari.algchar` |
| `algcharpoly` (`algcharpoly`) | Ported (Math) | `lib/math/csa`: AssocAlg (algcharpoly) | `Pari.algcharpoly` |
| `algdegree` (`algdegree`) | Ported (Math) | `lib/math/csa`: CsAlg (algdegree) | `Pari.algdegree` |
| `algdim` (`algdim`) | Ported (Math) | `lib/math/csa`: AssocAlg (algdim) | `Pari.algdim` |
| `algdisc` (`algdisc`) | Ported (Math) | `lib/math/csa`: CsAlg (algdisc) | `Pari.algdisc` |
| `algdivl` (`algdivl`) | Ported (Math) | `lib/math/csa`: AssocAlg (algdivl) | `Pari.algdivl` |
| `algdivr` (`algdivr`) | Ported (Math) | `lib/math/csa`: AssocAlg (algdivr) | `Pari.algdivr` |
| `algeichlerbasis` (`algeichlerbasis`) | Ported (Math) | `lib/math/csa`: CsAlg (algeichlerbasis) | `Pari.algeichlerbasis` |
| `algeltfromnf` (`algeltfromnf`) | Ported (Math) | `lib/math/csa`: CsAlg (algeltfromnf) | `Pari.algeltfromnf` |
| `alggroup` (`alggroup`) | Ported (Math) | `lib/math/csa`: AssocAlg (alggroup) | `Pari.alggroup` |
| `alggroupcenter` (`alggroupcenter`) | Ported (Math) | `lib/math/csa`: AssocAlg (alggroupcenter) | `Pari.alggroupcenter` |
| `alghasse` (`alghasse`) | Ported (Math) | `lib/math/csa`: CsAlg (alghasse) | `Pari.alghasse` |
| `alghassef` (`alghassef`) | Ported (Math) | `lib/math/csa`: CsAlg (alghassef) | `Pari.alghassef` |
| `alghassei` (`alghassei`) | Ported (Math) | `lib/math/csa`: CsAlg (alghassei) | `Pari.alghassei` |
| `algindex` (`algindex`) | Ported (Math) | `lib/math/csa`: CsAlg (algindex) | `Pari.algindex` |
| `alginit` (`alginit`) | Ported (Math) | `lib/math/csa`: CsAlg (alginit) | `Pari.alginit` |
| `alginv` (`alginv`) | Ported (Math) | `lib/math/csa`: AssocAlg (alginv) | `Pari.alginv` |
| `alginvbasis` (`alginvbasis`) | Ported (Math) | `lib/math/csa`: CsAlg (alginvbasis) | `Pari.alginvbasis` |
| `alginvol` (`alginvol`) | Ported (Math) | `lib/math/csa`: AssocAlg (alginvol) | `Pari.alginvol` |
| `algisassociative` (`algisassociative`) | Ported (Math) | `lib/math/csa`: AssocAlg (algisassociative) | `Pari.algisassociative` |
| `algiscommutative` (`algiscommutative`) | Ported (Math) | `lib/math/csa`: AssocAlg (algiscommutative) | `Pari.algiscommutative` |
| `algisdivision` (`algisdivision`) | Ported (Math) | `lib/math/csa`: AssocAlg (algisdivision) | `Pari.algisdivision` |
| `algisdivl` (`algisdivl`) | Ported (Math) | `lib/math/csa`: AssocAlg (algisdivl) | `Pari.algisdivl` |
| `algisinv` (`algisinv`) | Ported (Math) | `lib/math/csa`: AssocAlg (algisinv) | `Pari.algisinv` |
| `algisisom` (`algisisom`) | Ported (Math) | `lib/math/csa`: AssocAlg (algisisom) | `Pari.algisisom` |
| `algisquatalg` (`algisquatalg`) | Ported (Math) | `lib/math/csa`: CsAlg (algisquatalg) | `Pari.algisquatalg` |
| `algisramified` (`algisramified`) | Ported (Math) | `lib/math/csa`: CsAlg (algisramified) | `Pari.algisramified` |
| `algissemisimple` (`algissemisimple`) | Ported (Math) | `lib/math/csa`: AssocAlg (algissemisimple) | `Pari.algissemisimple` |
| `algissimple` (`algissimple`) | Ported (Math) | `lib/math/csa`: AssocAlg (algissimple) | `Pari.algissimple` |
| `algissplit` (`algissplit`) | Ported (Math) | `lib/math/csa`: CsAlg (algissplit) | `Pari.algissplit` |
| `alglatadd` (`alglatadd`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatadd) | `Pari.alglatadd` |
| `alglatcontains` (`alglatcontains`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatcontains) | `Pari.alglatcontains` |
| `alglatelement` (`alglatelement`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatelement) | `Pari.alglatelement` |
| `alglathnf` (`alglathnf`) | Ported (Math) | `lib/math/csa`: CsAlg (alglathnf) | `Pari.alglathnf` |
| `alglatindex` (`alglatindex`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatindex) | `Pari.alglatindex` |
| `alglatinter` (`alglatinter`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatinter) | `Pari.alglatinter` |
| `alglatlefttransporter` (`alglatlefttransporter`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatlefttransporter) | `Pari.alglatlefttransporter` |
| `alglatmul` (`alglatmul`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatmul) | `Pari.alglatmul` |
| `alglatrighttransporter` (`alglatrighttransporter`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatrighttransporter) | `Pari.alglatrighttransporter` |
| `alglatsubset` (`alglatsubset`) | Ported (Math) | `lib/math/csa`: CsAlg (alglatsubset) | `Pari.alglatsubset` |
| `algmakeintegral` (`algmakeintegral`) | Ported (Math) | `lib/math/csa`: CsAlg (algmakeintegral) | `Pari.algmakeintegral` |
| `algmodpr` (`algmodpr`) | Ported (Math) | `lib/math/csa`: CsAlg (algmodpr) | `Pari.algmodpr` |
| `algmodprinit` (`algmodprinit`) | Ported (Math) | `lib/math/csa`: CsAlg (algmodprinit) | `Pari.algmodprinit` |
| `algmodprlift` (`algmodprlift`) | Ported (Math) | `lib/math/csa`: CsAlg (algmodprlift) | `Pari.algmodprlift` |
| `algmul` (`algmul`) | Ported (Math) | `lib/math/csa`: AssocAlg (algmul) | `Pari.algmul` |
| `algmultable` (`algmultable`) | Ported (Math) | `lib/math/csa`: AssocAlg (algmultable) | `Pari.algmultable` |
| `algneg` (`algneg`) | Ported (Math) | `lib/math/csa`: AssocAlg (algneg) | `Pari.algneg` |
| `algnewprec` (`algnewprec`) | Ported (Math) | `lib/math/csa`: CsAlg (algnewprec) | `Pari.algnewprec` |
| `algnorm` (`algnorm`) | Ported (Math) | `lib/math/csa`: AssocAlg (algnorm) | `Pari.algnorm` |
| `algpoleval` (`algpoleval`) | Ported (Math) | `lib/math/csa`: AssocAlg (algpoleval) | `Pari.algpoleval` |
| `algpow` (`algpow`) | Ported (Math) | `lib/math/csa`: AssocAlg (algpow) | `Pari.algpow` |
| `algprimesubalg` (`algprimesubalg`) | Ported (Math) | `lib/math/csa`: AssocAlg (algprimesubalg) | `Pari.algprimesubalg` |
| `algquattobasis` (`algquattobasis`) | Ported (Math) | `lib/math/csa`: CsAlg (algquattobasis) | `Pari.algquattobasis` |
| `algquotient` (`algquotient`) | Ported (Math) | `lib/math/csa`: AssocAlg (algquotient) | `Pari.algquotient` |
| `algradical` (`algradical`) | Ported (Math) | `lib/math/csa`: AssocAlg (algradical) | `Pari.algradical` |
| `algramifiedplaces` (`algramifiedplaces`) | Ported (Math) | `lib/math/csa`: CsAlg (algramifiedplaces) | `Pari.algramifiedplaces` |
| `algrandom` (`algrandom`) | Ported (Math) | `lib/math/csa`: AssocAlg (algrandom) | `Pari.algrandom` |
| `algrelmultable` (`algrelmultable`) | Ported (Math) | `lib/math/csa`: CsAlg (algrelmultable) | `Pari.algrelmultable` |
| `algsimpledec` (`algsimpledec`) | Ported (Math) | `lib/math/csa`: AssocAlg (algsimpledec) | `Pari.algsimpledec` |
| `algskolemnoether` (`algskolemnoether`) | Ported (Math) | `lib/math/csa`: CsAlg (algskolemnoether) | `Pari.algskolemnoether` |
| `algsplit` (`algsplit`) | Ported (Math) | `lib/math/csa`: CsAlg (algsplit) | `Pari.algsplit` |
| `algsplittingdata` (`algsplittingdata`) | Ported (Math) | `lib/math/csa`: CsAlg (algsplittingdata) | `Pari.algsplittingdata` |
| `algsplittingfield` (`algsplittingfield`) | Ported (Math) | `lib/math/csa`: CsAlg (algsplittingfield) | `Pari.algsplittingfield` |
| `algsqr` (`algsqr`) | Ported (Math) | `lib/math/csa`: AssocAlg (algsqr) | `Pari.algsqr` |
| `algsub` (`algsub`) | Ported (Math) | `lib/math/csa`: AssocAlg (algsub) | `Pari.algsub` |
| `algsubalg` (`algsubalg`) | Ported (Math) | `lib/math/csa`: AssocAlg (algsubalg) | `Pari.algsubalg` |
| `algtableinit` (`algtableinit`) | Ported (Math) | `lib/math/csa`: AssocAlg (algtableinit) | `Pari.algtableinit` |
| `algtensor` (`algtensor`) | Ported (Math) | `lib/math/csa`: AssocAlg (algtensor) | `Pari.algtensor` |
| `algtomatrix` (`algtomatrix`) | Ported (Math) | `lib/math/csa`: AssocAlg (algtomatrix) | `Pari.algtomatrix` |
| `algtrace` (`algtrace`) | Ported (Math) | `lib/math/csa`: AssocAlg (algtrace) | `Pari.algtrace` |
| `algtype` (`algtype`) | Ported (Math) | `lib/math/csa`: AssocAlg (algtype) | `Pari.algtype` |

#### Category `combinatorics` (21 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `bernfrac` (`bernfrac`) | Ported (Math) | `lib/math/nt`: Comb (bernfrac) | `Pari.bernfrac` |
| `bernpol` (`bernpol`) | Ported (Math) | `lib/math/poly`: SpecialPoly (bernpol) | `Pari.bernpol` |
| `bernreal` (`bernreal`) | Ported (Math) | `lib/math/nt`: Comb (bernreal) | `Pari.bernreal` |
| `bernvec` (`bernvec`) | Ported (Math) | `lib/math/nt`: Comb (bernvec) | `Pari.bernvec` |
| `binomial` (`binomial`) | Ported (Math) | `lib/math/nt`: Comb (binomial) | `Pari.binomial` |
| `eulerfrac` (`eulerfrac`) | Ported (Math) | `lib/math/nt`: Comb (eulerfrac) | `Pari.eulerfrac` |
| `eulerianpol` (`eulerianpol`) | Ported (Math) | `lib/math/poly`: SpecialPoly (eulerianpol) | `Pari.eulerianpol` |
| `eulerpol` (`eulerpol`) | Ported (Math) | `lib/math/poly`: SpecialPoly (eulerpol) | `Pari.eulerpol` |
| `eulerreal` (`eulerreal`) | Ported (Math) | `lib/math/nt`: Comb (eulerreal) | `Pari.eulerreal` |
| `eulervec` (`eulervec`) | Ported (Math) | `lib/math/nt`: Comb (eulervec) | `Pari.eulervec` |
| `fibonacci` (`fibonacci`) | Ported (Math) | `lib/math/nt`: Comb (fibonacci) | `Pari.fibonacci` |
| `hammingweight` (`hammingweight`) | Ported (Math) | `lib/math/algebra`: MathBits.hammingweight | `Pari.hammingweight` |
| `harmonic` (`harmonic`) | Ported (Math) | `lib/math/nt`: Comb (harmonic) | `Pari.harmonic` |
| `numbpart` (`numbpart`) | Ported (Math) | `lib/math/nt`: Comb (numbpart) | `Pari.numbpart` |
| `numtoperm` (`numtoperm`) | Ported (Math) | `lib/math/algebra`: Perm (numtoperm) | `Pari.numtoperm` |
| `partitions` (`partitions`) | Ported (Math) | `lib/math/nt`: Comb (partitions) | `Pari.partitions` |
| `permcycles` (`permcycles`) | Ported (Math) | `lib/math/algebra`: Perm (permcycles) | `Pari.permcycles` |
| `permorder` (`permorder`) | Ported (Math) | `lib/math/algebra`: Perm (permorder) | `Pari.permorder` |
| `permsign` (`permsign`) | Ported (Math) | `lib/math/algebra`: Perm (permsign) | `Pari.permsign` |
| `permtonum` (`permtonum`) | Ported (Math) | `lib/math/algebra`: Perm (permtonum) | `Pari.permtonum` |
| `stirling` (`stirling`) | Ported (Math) | `lib/math/nt`: Comb (stirling) | `Pari.stirling` |

#### Category `conversions` (63 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `Col` (`Col`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Col) | `Pari.Col` |
| `Colrev` (`Colrev`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Colrev) | `Pari.Colrev` |
| `List` (`List`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (List) | `Pari.List` |
| `Map` (`Map`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Map) | `Pari.Map` |
| `Mat` (`Mat`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Mat) | `Pari.Mat` |
| `Mod` (`Mod`) | Ported (Math) | `lib/math/algebra`: Zn (Mod) | `Pari.Mod` |
| `Pol` (`Pol`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (Pol) | `Pari.Pol` |
| `Polrev` (`Polrev`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (Polrev) | `Pari.Polrev` |
| `Qfb` (`Qfb`) | Ported (Math) | `lib/math/nt`: Qfb.make | `Pari.Qfb` |
| `Ser` (`Ser`) | Ported (Math) | `lib/math/poly`: PowerSeries (Ser) | `Pari.Ser` |
| `Set` (`Set`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Set) | `Pari.Set` |
| `Str` (`Str`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Str) | `Pari.Str` |
| `Vec` (`Vec`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Vec) | `Pari.Vec` |
| `Vecrev` (`Vecrev`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Vecrev) | `Pari.Vecrev` |
| `Vecsmall` (`Vecsmall`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (Vecsmall) | `Pari.Vecsmall` |
| `binary` (`binary`) | Ported (Math) | `lib/math/algebra`: MathBits (binary) | `Pari.binary` |
| `bitand` (`bitand`) | Ported (Math) | `lib/math/algebra`: MathBits (bitand) | `Pari.bitand` |
| `bitclear` (`bitclear`) | Ported (Math) | `lib/math/algebra`: MathBits (bitclear) | `Pari.bitclear` |
| `bitflip` (`bitflip`) | Ported (Math) | `lib/math/algebra`: MathBits (bitflip) | `Pari.bitflip` |
| `bitneg` (`bitneg`) | Ported (Math) | `lib/math/algebra`: MathBits (bitneg) | `Pari.bitneg` |
| `bitnegimply` (`bitnegimply`) | Ported (Math) | `lib/math/algebra`: MathBits (bitnegimply) | `Pari.bitnegimply` |
| `bitor` (`bitor`) | Ported (Math) | `lib/math/algebra`: MathBits (bitor) | `Pari.bitor` |
| `bitprecision` (`bitprecision`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (bitprecision) | `Pari.bitprecision` |
| `bitset` (`bitset`) | Ported (Math) | `lib/math/algebra`: MathBits (bitset) | `Pari.bitset` |
| `bittest` (`bittest`) | Ported (Math) | `lib/math/algebra`: MathBits (bittest) | `Pari.bittest` |
| `bitxor` (`bitxor`) | Ported (Math) | `lib/math/algebra`: MathBits (bitxor) | `Pari.bitxor` |
| `ceil` (`ceil`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (ceil) | `Pari.ceil` |
| `centerlift` (`centerlift`) | Ported (Math) | `lib/math/algebra`: Zn (centerlift) | `Pari.centerlift` |
| `characteristic` (`characteristic`) | Ported (Math) | `lib/math/algebra`: Zn (characteristic) | `Pari.characteristic` |
| `component` (`component`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (component) | `Pari.component` |
| `conj` (`conj`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (conj) | `Pari.conj` |
| `conjvec` (`conjvec`) | Ported (Math) | `lib/math/nf`: Nf.eltEmbed | `Pari.conjvec` |
| `denominator` (`denominator`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (denominator) | `Pari.denominator` |
| `digits` (`digits`) | Ported (Math) | `lib/math/algebra`: MathBits (digits) | `Pari.digits` |
| `exponent` (`exponent`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (exponent) | `Pari.exponent` |
| `floor` (`floor`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (floor) | `Pari.floor` |
| `frac` (`frac`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (frac) | `Pari.frac` |
| `fromdigits` (`fromdigits`) | Ported (Math) | `lib/math/algebra`: MathBits (fromdigits) | `Pari.fromdigits` |
| `imag` (`imag`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (imag) | `Pari.imag` |
| `length` (`length`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (length) | `Pari.length` |
| `lift` (`lift`) | Ported (Math) | `lib/math/algebra`: Zn (lift) | `Pari.lift` |
| `liftall` (`liftall`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (liftall) | `Pari.liftall` |
| `liftint` (`liftint`) | Ported (Math) | `lib/math/algebra`: Zn (liftint) | `Pari.liftint` |
| `liftpol` (`liftpol`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (liftpol) | `Pari.liftpol` |
| `norm` (`norm`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (norm) | `Pari.norm` |
| `numerator` (`numerator`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (numerator) | `Pari.numerator` |
| `oo` (`oo`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (oo) | `Pari.oo` |
| `padicprec` (`padicprec`) | Ported (Math) | `lib/math/padic`: Padic.relPrec | `Pari.padicprec` |
| `precision` (`precision`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (precision) | `Pari.precision` |
| `random` (`random`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (random) | `Pari.random` |
| `real` (`real`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (real) | `Pari.real` |
| `round` (`round`) | Ported (Math) | `lib/math/realinf`: RealBall / ComplexBall / BigFloat (round) | `Pari.round` |
| `serchop` (`serchop`) | Ported (Math) | `lib/math/poly`: PowerSeries (serchop) | `Pari.serchop` |
| `serprec` (`serprec`) | Ported (Math) | `lib/math/poly`: PowerSeries (serprec) | `Pari.serprec` |
| `simplify` (`simplify`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (simplify) | `Pari.simplify` |
| `sizebyte` (`sizebyte`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (sizebyte) | `Pari.sizebyte` |
| `sizedigit` (`sizedigit`) | Ported (Math) | `lib/compat/pari`: PariGen container/conversion (sizedigit) | `Pari.sizedigit` |
| `truncate` (`truncate`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (truncate) | `Pari.truncate` |
| `valuation` (`valuation`) | Ported (Math) | `lib/math/algebra`: MathBits (valuation) | `Pari.valuation` |
| `varhigher` (`varhigher`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (varhigher) | `Pari.varhigher` |
| `variable` (`variable`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (variable) | `Pari.variable` |
| `variables` (`variables`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (variables) | `Pari.variables` |
| `varlower` (`varlower`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (varlower) | `Pari.varlower` |

#### Category `default` (48 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `_def_TeXstyle` (`TeXstyle`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_breakloop` (`breakloop`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_colors` (`colors`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_compatible` (`compatible`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_datadir` (`datadir`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_debug` (`debug`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_debugfiles` (`debugfiles`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_debugmem` (`debugmem`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_doctest` (`doctest`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_echo` (`echo`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_factor_add_primes` (`factor_add_primes`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_factor_proven` (`factor_proven`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_factorlimit` (`factorlimit`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_format` (`format`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_graphcolormap` (`graphcolormap`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_graphcolors` (`graphcolors`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_help` (`help`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_histfile` (`histfile`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_histsize` (`histsize`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_lines` (`lines`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_linewrap` (`linewrap`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_log` (`log`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_logfile` (`logfile`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_nbthreads` (`nbthreads`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_new_galois_format` (`new_galois_format`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_output` (`output`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_parisize` (`parisize`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_parisizemax` (`parisizemax`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_path` (`path`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_plothsizes` (`plothsizes`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_prettyprinter` (`prettyprinter`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_primelimit` (`primelimit`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_prompt` (`prompt`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_prompt_cont` (`prompt_cont`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_psfile` (`psfile`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_readline` (`readline`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_realbitprecision` (`realbitprecision`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_realprecision` (`realprecision`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_recover` (`recover`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_secure` (`secure`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_seriesprecision` (`seriesprecision`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_simplify` (`simplify`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_sopath` (`sopath`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_strictargs` (`strictargs`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_strictmatch` (`strictmatch`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_threadsize` (`threadsize`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_threadsizemax` (`threadsizemax`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |
| `_def_timer` (`timer`) | Excluded (GP) | N/A (GP REPL default; explicit opts/PariGen.ctx in Rune) | -- |

#### Category `elliptic_curves` (95 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `ell2cover` (`ell2cover`) | Ported (Math) | `lib/math/curve`: Ell (ell2cover) | `Pari.ell2cover` |
| `ellL1` (`ellL1`) | Ported (Math) | `lib/math/curve`: Ell (ellL1) | `Pari.ellL1` |
| `elladd` (`elladd`) | Ported (Math) | `lib/math/curve`: Ell (elladd) | `Pari.elladd` |
| `ellak` (`ellak`) | Ported (Math) | `lib/math/curve`: Ell (ellak) | `Pari.ellak` |
| `ellan` (`ellan`) | Ported (Math) | `lib/math/curve`: Ell (ellan) | `Pari.ellan` |
| `ellanalyticrank` (`ellanalyticrank`) | Ported (Math) | `lib/math/curve`: Ell (ellanalyticrank) | `Pari.ellanalyticrank` |
| `ellap` (`ellap`) | Ported (Math) | `lib/math/curve`: Ell (ellap) | `Pari.ellap` |
| `ellbil` (`ellbil`) | Ported (Math) | `lib/math/curve`: Ell (ellbil) | `Pari.ellbil` |
| `ellbsd` (`ellbsd`) | Ported (Math) | `lib/math/curve`: Ell (ellbsd) | `Pari.ellbsd` |
| `ellcard` (`ellcard`) | Ported (Math) | `lib/math/curve`: Ell (ellcard) | `Pari.ellcard` |
| `ellchangecompose` (`ellchangecompose`) | Ported (Math) | `lib/math/curve`: Ell (ellchangecompose) | `Pari.ellchangecompose` |
| `ellchangecurve` (`ellchangecurve`) | Ported (Math) | `lib/math/curve`: Ell (ellchangecurve) | `Pari.ellchangecurve` |
| `ellchangeinvert` (`ellchangeinvert`) | Ported (Math) | `lib/math/curve`: Ell (ellchangeinvert) | `Pari.ellchangeinvert` |
| `ellchangepoint` (`ellchangepoint`) | Ported (Math) | `lib/math/curve`: Ell (ellchangepoint) | `Pari.ellchangepoint` |
| `ellchangepointinv` (`ellchangepointinv`) | Ported (Math) | `lib/math/curve`: Ell (ellchangepointinv) | `Pari.ellchangepointinv` |
| `ellcharpoly` (`ellcharpoly`) | Ported (Math) | `lib/math/curve`: Ell (ellcharpoly) | `Pari.ellcharpoly` |
| `ellconvertname` (`ellconvertname`) | Ported (Math) | `lib/math/curve`: EllDb (ellconvertname) | `Pari.ellconvertname` |
| `elldivpol` (`elldivpol`) | Ported (Math) | `lib/math/curve`: Ell (elldivpol) | `Pari.elldivpol` |
| `elleisnum` (`elleisnum`) | Ported (Math) | `lib/math/curve`: Ell (elleisnum) | `Pari.elleisnum` |
| `elleta` (`elleta`) | Ported (Math) | `lib/math/curve`: Ell (elleta) | `Pari.elleta` |
| `ellformaldifferential` (`ellformaldifferential`) | Ported (Math) | `lib/math/curve`: Ell (ellformaldifferential) | `Pari.ellformaldifferential` |
| `ellformalexp` (`ellformalexp`) | Ported (Math) | `lib/math/curve`: Ell (ellformalexp) | `Pari.ellformalexp` |
| `ellformallog` (`ellformallog`) | Ported (Math) | `lib/math/curve`: Ell (ellformallog) | `Pari.ellformallog` |
| `ellformalpoint` (`ellformalpoint`) | Ported (Math) | `lib/math/curve`: Ell (ellformalpoint) | `Pari.ellformalpoint` |
| `ellformalw` (`ellformalw`) | Ported (Math) | `lib/math/curve`: Ell (ellformalw) | `Pari.ellformalw` |
| `ellfromeqn` (`ellfromeqn`) | Ported (Math) | `lib/math/curve`: Ell (ellfromeqn) | `Pari.ellfromeqn` |
| `ellfromj` (`ellfromj`) | Ported (Math) | `lib/math/curve`: Ell (ellfromj) | `Pari.ellfromj` |
| `ellgenerators` (`ellgenerators`) | Ported (Math) | `lib/math/curve`: Ell (ellgenerators) | `Pari.ellgenerators` |
| `ellglobalred` (`ellglobalred`) | Ported (Math) | `lib/math/curve`: Ell (ellglobalred) | `Pari.ellglobalred` |
| `ellgroup` (`ellgroup`) | Ported (Math) | `lib/math/curve`: Ell (ellgroup) | `Pari.ellgroup` |
| `ellheegner` (`ellheegner`) | Ported (Math) | `lib/math/curve`: Ell (ellheegner) | `Pari.ellheegner` |
| `ellheegnertwist` (`ellheegnertwist`) | Ported (Math) | `lib/math/curve`: Ell (ellheegnertwist) | `Pari.ellheegnertwist` |
| `ellheight` (`ellheight`) | Ported (Math) | `lib/math/curve`: Ell (ellheight) | `Pari.ellheight` |
| `ellheightmatrix` (`ellheightmatrix`) | Ported (Math) | `lib/math/curve`: Ell (ellheightmatrix) | `Pari.ellheightmatrix` |
| `ellidentify` (`ellidentify`) | Ported (Math) | `lib/math/curve`: EllDb (ellidentify) | `Pari.ellidentify` |
| `ellinit` (`ellinit`) | Ported (Math) | `lib/math/curve`: Ell (ellinit) | `Pari.ellinit` |
| `ellintegralmodel` (`ellintegralmodel`) | Ported (Math) | `lib/math/curve`: Ell (ellintegralmodel) | `Pari.ellintegralmodel` |
| `elliscm` (`elliscm`) | Ported (Math) | `lib/math/curve`: Ell (elliscm) | `Pari.elliscm` |
| `ellisdivisible` (`ellisdivisible`) | Ported (Math) | `lib/math/curve`: Ell (ellisdivisible) | `Pari.ellisdivisible` |
| `ellisisom` (`ellisisom`) | Ported (Math) | `lib/math/curve`: Ell (ellisisom) | `Pari.ellisisom` |
| `ellisogeny` (`ellisogeny`) | Ported (Math) | `lib/math/curve`: Ell (ellisogeny) | `Pari.ellisogeny` |
| `ellisogenyapply` (`ellisogenyapply`) | Ported (Math) | `lib/math/curve`: Ell (ellisogenyapply) | `Pari.ellisogenyapply` |
| `ellisomat` (`ellisomat`) | Ported (Math) | `lib/math/curve`: Ell (ellisomat) | `Pari.ellisomat` |
| `ellisoncurve` (`ellisoncurve`) | Ported (Math) | `lib/math/curve`: Ell (ellisoncurve) | `Pari.ellisoncurve` |
| `ellisotree` (`ellisotree`) | Ported (Math) | `lib/math/curve`: Ell (ellisotree) | `Pari.ellisotree` |
| `ellissupersingular` (`ellissupersingular`) | Ported (Math) | `lib/math/curve`: Ell (ellissupersingular) | `Pari.ellissupersingular` |
| `ellj` (`ellj`) | Ported (Math) | `lib/math/curve`: Ell (ellj) | `Pari.ellj` |
| `elllocalred` (`elllocalred`) | Ported (Math) | `lib/math/curve`: Ell (elllocalred) | `Pari.elllocalred` |
| `elllog` (`elllog`) | Ported (Math) | `lib/math/curve`: Ell (elllog) | `Pari.elllog` |
| `elllseries` (`elllseries`) | Ported (Math) | `lib/math/curve`: Ell (elllseries) | `Pari.elllseries` |
| `ellmaninconstant` (`ellmaninconstant`) | Ported (Math) | `lib/math/curve`: Ell (ellmaninconstant) | `Pari.ellmaninconstant` |
| `ellminimaldisc` (`ellminimaldisc`) | Ported (Math) | `lib/math/curve`: Ell (ellminimaldisc) | `Pari.ellminimaldisc` |
| `ellminimalmodel` (`ellminimalmodel`) | Ported (Math) | `lib/math/curve`: Ell (ellminimalmodel) | `Pari.ellminimalmodel` |
| `ellminimaltwist` (`ellminimaltwist`) | Ported (Math) | `lib/math/curve`: Ell (ellminimaltwist) | `Pari.ellminimaltwist` |
| `ellmoddegree` (`ellmoddegree`) | Ported (Math) | `lib/math/curve`: Ell (ellmoddegree) | `Pari.ellmoddegree` |
| `ellmodulareqn` (`ellmodulareqn`) | Ported (Math) | `lib/math/curve`: Ell (ellmodulareqn) | `Pari.ellmodulareqn` |
| `ellmul` (`ellmul`) | Ported (Math) | `lib/math/curve`: Ell (ellmul) | `Pari.ellmul` |
| `ellneg` (`ellneg`) | Ported (Math) | `lib/math/curve`: Ell (ellneg) | `Pari.ellneg` |
| `ellnonsingularmultiple` (`ellnonsingularmultiple`) | Ported (Math) | `lib/math/curve`: Ell (ellnonsingularmultiple) | `Pari.ellnonsingularmultiple` |
| `ellorder` (`ellorder`) | Ported (Math) | `lib/math/curve`: Ell (ellorder) | `Pari.ellorder` |
| `ellordinate` (`ellordinate`) | Ported (Math) | `lib/math/curve`: Ell (ellordinate) | `Pari.ellordinate` |
| `ellpadicL` (`ellpadicL`) | Ported (Math) | `lib/math/modform`: ModSym (ellpadicL) | `Pari.ellpadicL` |
| `ellpadicbsd` (`ellpadicbsd`) | Ported (Math) | `lib/math/modform`: ModSym (ellpadicbsd) | `Pari.ellpadicbsd` |
| `ellpadicfrobenius` (`ellpadicfrobenius`) | Ported (Math) | `lib/math/curve`: Ell (ellpadicfrobenius) | `Pari.ellpadicfrobenius` |
| `ellpadicheight` (`ellpadicheight`) | Ported (Math) | `lib/math/curve`: Ell (ellpadicheight) | `Pari.ellpadicheight` |
| `ellpadicheightmatrix` (`ellpadicheightmatrix`) | Ported (Math) | `lib/math/curve`: Ell (ellpadicheightmatrix) | `Pari.ellpadicheightmatrix` |
| `ellpadiclambdamu` (`ellpadiclambdamu`) | Ported (Math) | `lib/math/modform`: ModSym (ellpadiclambdamu) | `Pari.ellpadiclambdamu` |
| `ellpadiclog` (`ellpadiclog`) | Ported (Math) | `lib/math/curve`: Ell (ellpadiclog) | `Pari.ellpadiclog` |
| `ellpadicregulator` (`ellpadicregulator`) | Ported (Math) | `lib/math/curve`: Ell (ellpadicregulator) | `Pari.ellpadicregulator` |
| `ellpadics2` (`ellpadics2`) | Ported (Math) | `lib/math/curve`: Ell (ellpadics2) | `Pari.ellpadics2` |
| `ellperiods` (`ellperiods`) | Ported (Math) | `lib/math/curve`: Ell (ellperiods) | `Pari.ellperiods` |
| `ellpointtoz` (`ellpointtoz`) | Ported (Math) | `lib/math/curve`: Ell (ellpointtoz) | `Pari.ellpointtoz` |
| `ellpow` (`ellpow`) | Ported (Math) | `lib/math/curve`: Ell (ellpow) | `Pari.ellpow` |
| `ellrank` (`ellrank`) | Ported (Math) | `lib/math/curve`: Ell (ellrank) | `Pari.ellrank` |
| `ellrankinit` (`ellrankinit`) | Ported (Math) | `lib/math/curve`: Ell (ellrankinit) | `Pari.ellrankinit` |
| `ellratpoints` (`ellratpoints`) | Ported (Math) | `lib/math/curve`: Ell (ellratpoints) | `Pari.ellratpoints` |
| `ellrootno` (`ellrootno`) | Ported (Math) | `lib/math/curve`: Ell (ellrootno) | `Pari.ellrootno` |
| `ellsaturation` (`ellsaturation`) | Ported (Math) | `lib/math/curve`: Ell (ellsaturation) | `Pari.ellsaturation` |
| `ellsea` (`ellsea`) | Ported (Math) | `lib/math/curve`: Ell (ellsea) | `Pari.ellsea` |
| `ellsearch` (`ellsearch`) | Ported (Math) | `lib/math/curve`: EllDb (ellsearch) | `Pari.ellsearch` |
| `ellsigma` (`ellsigma`) | Ported (Math) | `lib/math/curve`: Ell (ellsigma) | `Pari.ellsigma` |
| `ellsub` (`ellsub`) | Ported (Math) | `lib/math/curve`: Ell (ellsub) | `Pari.ellsub` |
| `ellsupersingularj` (`ellsupersingularj`) | Ported (Math) | `lib/math/curve`: Ell (ellsupersingularj) | `Pari.ellsupersingularj` |
| `elltamagawa` (`elltamagawa`) | Ported (Math) | `lib/math/curve`: Ell (elltamagawa) | `Pari.elltamagawa` |
| `elltaniyama` (`elltaniyama`) | Ported (Math) | `lib/math/curve`: Ell (elltaniyama) | `Pari.elltaniyama` |
| `elltatepairing` (`elltatepairing`) | Ported (Math) | `lib/math/curve`: Ell (elltatepairing) | `Pari.elltatepairing` |
| `elltors` (`elltors`) | Ported (Math) | `lib/math/curve`: Ell (elltors) | `Pari.elltors` |
| `elltrace` (`elltrace`) | Ported (Math) | `lib/math/curve`: Ell (elltrace) | `Pari.elltrace` |
| `elltwist` (`elltwist`) | Ported (Math) | `lib/math/curve`: Ell (elltwist) | `Pari.elltwist` |
| `ellweilcurve` (`ellweilcurve`) | Ported (Math) | `lib/math/modform`: ModSym (ellweilcurve) | `Pari.ellweilcurve` |
| `ellweilpairing` (`ellweilpairing`) | Ported (Math) | `lib/math/curve`: Ell (ellweilpairing) | `Pari.ellweilpairing` |
| `ellwp` (`ellwp`) | Ported (Math) | `lib/math/curve`: Ell (ellwp) | `Pari.ellwp` |
| `ellxn` (`ellxn`) | Ported (Math) | `lib/math/curve`: Ell (ellxn) | `Pari.ellxn` |
| `ellzeta` (`ellzeta`) | Ported (Math) | `lib/math/curve`: Ell (ellzeta) | `Pari.ellzeta` |
| `ellztopoint` (`ellztopoint`) | Ported (Math) | `lib/math/curve`: Ell (ellztopoint) | `Pari.ellztopoint` |

#### Category `gp2c` (4 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `DEBUGLEVEL` (`DEBUGLEVEL`) | Excluded (GP) | N/A (GP-to-C compiler internal) | -- |
| `clone` (`clone`) | Excluded (GP) | N/A (GP-to-C compiler internal) | -- |
| `copy` (`copy`) | Excluded (GP) | N/A (GP-to-C compiler internal) | -- |
| `unclone` (`unclone`) | Excluded (GP) | N/A (GP-to-C compiler internal) | -- |

#### Category `gp2c_internal` (17 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `_avma` (`_avma`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_badtype` (`_badtype`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_type_preorder` (`_cast`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_cgetg` (`_cgetg`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_const_smallreal` (`_const`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_formatcode` (`_formatcode`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_gc_needed` (`_gc_needed`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_gerepileall` (`_gerepileall`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_gerepileupto` (`_gerepileupto`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_maxprime` (`_maxprime`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_norange` (`_norange`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_ndec2prec` (`_prec`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_stack_lim` (`_stack_lim`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_strtoclosure` (`_strtoclosure`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_tovec` (`_tovec`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_decl_base` (`_typedef`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |
| `_wrap_G` (`_wrap`) | Excluded (GP) | N/A (GP-to-C C-stack internal) | -- |

#### Category `graphic` (33 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `plot` (`plot`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plot | `PariPlot.plot` |
| `plotarc` (`plotarc`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotarc | `PariPlot.plotarc` |
| `plotbox` (`plotbox`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotbox | `PariPlot.plotbox` |
| `plotclip` (`plotclip`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotclip | `PariPlot.plotclip` |
| `plotcolor` (`plotcolor`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotcolor | `PariPlot.plotcolor` |
| `plotcopy` (`plotcopy`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotcopy | `PariPlot.plotcopy` |
| `plotcursor` (`plotcursor`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotcursor | `PariPlot.plotcursor` |
| `plotdraw` (`plotdraw`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotdraw | `PariPlot.plotdraw` |
| `plotexport` (`plotexport`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotexport | `PariPlot.plotexport` |
| `ploth` (`ploth`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.ploth | `PariPlot.ploth` |
| `plothexport` (`plothexport`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plothexport | `PariPlot.plothexport` |
| `plothraw` (`plothraw`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plothraw | `PariPlot.plothraw` |
| `plothrawexport` (`plothrawexport`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plothrawexport | `PariPlot.plothrawexport` |
| `plothsizes` (`plothsizes`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plothsizes | `PariPlot.plothsizes` |
| `plotinit` (`plotinit`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotinit | `PariPlot.plotinit` |
| `plotkill` (`plotkill`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotkill | `PariPlot.plotkill` |
| `plotlines` (`plotlines`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotlines | `PariPlot.plotlines` |
| `plotlinetype` (`plotlinetype`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotlinetype | `PariPlot.plotlinetype` |
| `plotmove` (`plotmove`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotmove | `PariPlot.plotmove` |
| `plotpoints` (`plotpoints`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotpoints | `PariPlot.plotpoints` |
| `plotpointsize` (`plotpointsize`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotpointsize | `PariPlot.plotpointsize` |
| `plotpointtype` (`plotpointtype`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotpointtype | `PariPlot.plotpointtype` |
| `plotrbox` (`plotrbox`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrbox | `PariPlot.plotrbox` |
| `plotrecth` (`plotrecth`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrecth | `PariPlot.plotrecth` |
| `plotrecthraw` (`plotrecthraw`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrecthraw | `PariPlot.plotrecthraw` |
| `plotrline` (`plotrline`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrline | `PariPlot.plotrline` |
| `plotrmove` (`plotrmove`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrmove | `PariPlot.plotrmove` |
| `plotrpoint` (`plotrpoint`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotrpoint | `PariPlot.plotrpoint` |
| `plotscale` (`plotscale`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotscale | `PariPlot.plotscale` |
| `plotstring` (`plotstring`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.plotstring | `PariPlot.plotstring` |
| `psdraw` (`psdraw`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.psdraw | `PariPlot.psdraw` |
| `psploth` (`psploth`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.psploth | `PariPlot.psploth` |
| `psplothraw` (`psplothraw`) | Ported (Plot) | `lib/compat/pari/plot`: PariPlot.psplothraw | `PariPlot.psplothraw` |

#### Category `hyperelliptic_curves` (21 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `genus2charpoly` (`genus2charpoly`) | Ported (Math) | `lib/math/curve`: Hyperell (genus2charpoly) | `Pari.genus2charpoly` |
| `genus2igusa` (`genus2igusa`) | Ported (Math) | `lib/math/curve`: Hyperell (genus2igusa) | `Pari.genus2igusa` |
| `genus2red` (`genus2red`) | Ported (Math) | `lib/math/curve`: Hyperell (genus2red) | `Pari.genus2red` |
| `hyperellauto` (`hyperellauto`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellauto) | `Pari.hyperellauto` |
| `hyperellchangecompose` (`hyperellchangecompose`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellchangecompose) | `Pari.hyperellchangecompose` |
| `hyperellchangecurve` (`hyperellchangecurve`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellchangecurve) | `Pari.hyperellchangecurve` |
| `hyperellchangeinvert` (`hyperellchangeinvert`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellchangeinvert) | `Pari.hyperellchangeinvert` |
| `hyperellchangepoint` (`hyperellchangepoint`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellchangepoint) | `Pari.hyperellchangepoint` |
| `hyperellchangepointinv` (`hyperellchangepointinv`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellchangepointinv) | `Pari.hyperellchangepointinv` |
| `hyperellcharpoly` (`hyperellcharpoly`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellcharpoly) | `Pari.hyperellcharpoly` |
| `hyperelldisc` (`hyperelldisc`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperelldisc) | `Pari.hyperelldisc` |
| `hyperellextremalmodels` (`hyperellextremalmodels`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellextremalmodels) | `Pari.hyperellextremalmodels` |
| `hyperellisisom` (`hyperellisisom`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellisisom) | `Pari.hyperellisisom` |
| `hyperellisoncurve` (`hyperellisoncurve`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellisoncurve) | `Pari.hyperellisoncurve` |
| `hyperellminimaldisc` (`hyperellminimaldisc`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellminimaldisc) | `Pari.hyperellminimaldisc` |
| `hyperellminimalmodel` (`hyperellminimalmodel`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellminimalmodel) | `Pari.hyperellminimalmodel` |
| `hyperellordinate` (`hyperellordinate`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellordinate) | `Pari.hyperellordinate` |
| `hyperellpadicfrobenius` (`hyperellpadicfrobenius`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellpadicfrobenius) | `Pari.hyperellpadicfrobenius` |
| `hyperellperiods` (`hyperellperiods`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellperiods) | `Pari.hyperellperiods` |
| `hyperellratpoints` (`hyperellratpoints`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellratpoints) | `Pari.hyperellratpoints` |
| `hyperellred` (`hyperellred`) | Ported (Math) | `lib/math/curve`: Hyperell (hyperellred) | `Pari.hyperellred` |

#### Category `hypergeometric_motives` (12 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `hgmalpha` (`hgmalpha`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmalpha) | `Pari.hgmalpha` |
| `hgmbydegree` (`hgmbydegree`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmbydegree) | `Pari.hgmbydegree` |
| `hgmcoef` (`hgmcoef`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmcoef) | `Pari.hgmcoef` |
| `hgmcoefs` (`hgmcoefs`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmcoefs) | `Pari.hgmcoefs` |
| `hgmcyclo` (`hgmcyclo`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmcyclo) | `Pari.hgmcyclo` |
| `hgmeulerfactor` (`hgmeulerfactor`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmeulerfactor) | `Pari.hgmeulerfactor` |
| `hgmgamma` (`hgmgamma`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmgamma) | `Pari.hgmgamma` |
| `hgminit` (`hgminit`) | Ported (Math) | `lib/math/lfun`: Hgm (hgminit) | `Pari.hgminit` |
| `hgmissymmetrical` (`hgmissymmetrical`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmissymmetrical) | `Pari.hgmissymmetrical` |
| `hgmparams` (`hgmparams`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmparams) | `Pari.hgmparams` |
| `hgmtwist` (`hgmtwist`) | Ported (Math) | `lib/math/lfun`: Hgm (hgmtwist) | `Pari.hgmtwist` |
| `lfunhgm` (`lfunhgm`) | Ported (Math) | `lib/math/lfun`: Hgm (lfunhgm) | `Pari.lfunhgm` |

#### Category `l_functions` (29 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `lfun` (`lfun`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfun) | `Pari.lfun` |
| `lfunan` (`lfunan`) | Ported (Math) | `lib/math/lfun`: LFun (lfunan) | `Pari.lfunan` |
| `lfunartin` (`lfunartin`) | Ported (Math) | `lib/math/lfun`: LFun (lfunartin) | `Pari.lfunartin` |
| `lfuncheckfeq` (`lfuncheckfeq`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfuncheckfeq) | `Pari.lfuncheckfeq` |
| `lfunconductor` (`lfunconductor`) | Ported (Math) | `lib/math/lfun`: LFun (lfunconductor) | `Pari.lfunconductor` |
| `lfuncost` (`lfuncost`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfuncost) | `Pari.lfuncost` |
| `lfuncreate` (`lfuncreate`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfuncreate) | `Pari.lfuncreate` |
| `lfundiv` (`lfundiv`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfundiv) | `Pari.lfundiv` |
| `lfundual` (`lfundual`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfundual) | `Pari.lfundual` |
| `lfunetaquo` (`lfunetaquo`) | Ported (Math) | `lib/math/lfun`: LFun (lfunetaquo) | `Pari.lfunetaquo` |
| `lfuneuler` (`lfuneuler`) | Ported (Math) | `lib/math/lfun`: LFun (lfuneuler) | `Pari.lfuneuler` |
| `lfungenus2` (`lfungenus2`) | Ported (Math) | `lib/math/lfun`: LFun (lfungenus2) | `Pari.lfungenus2` |
| `lfunhardy` (`lfunhardy`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunhardy) | `Pari.lfunhardy` |
| `lfuninit` (`lfuninit`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfuninit) | `Pari.lfuninit` |
| `lfunlambda` (`lfunlambda`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunlambda) | `Pari.lfunlambda` |
| `_parsumprimefun_worker` (`lfunlarge`) | Ported (Math) | `lib/math/lfun`: LFun (lfunlarge) | `Pari.lfunlarge` |
| `lfunmfspec` (`lfunmfspec`) | Ported (Math) | `lib/math/lfun`: LFun (lfunmfspec) | `Pari.lfunmfspec` |
| `lfunmul` (`lfunmul`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunmul) | `Pari.lfunmul` |
| `lfunorderzero` (`lfunorderzero`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunorderzero) | `Pari.lfunorderzero` |
| `lfunparams` (`lfunparams`) | Ported (Math) | `lib/math/lfun`: LFun (lfunparams) | `Pari.lfunparams` |
| `lfunqf` (`lfunqf`) | Ported (Math) | `lib/math/lfun`: LFun (lfunqf) | `Pari.lfunqf` |
| `lfunrootres` (`lfunrootres`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunrootres) | `Pari.lfunrootres` |
| `lfunshift` (`lfunshift`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunshift) | `Pari.lfunshift` |
| `lfunsympow` (`lfunsympow`) | Ported (Math) | `lib/math/lfun`: LFun (lfunsympow) | `Pari.lfunsympow` |
| `lfuntheta` (`lfuntheta`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfuntheta) | `Pari.lfuntheta` |
| `lfunthetacost` (`lfunthetacost`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunthetacost) | `Pari.lfunthetacost` |
| `lfunthetainit` (`lfunthetainit`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunthetainit) | `Pari.lfunthetainit` |
| `lfuntwist` (`lfuntwist`) | Ported (Math) | `lib/math/lfun`: LFun (lfuntwist) | `Pari.lfuntwist` |
| `lfunzeros` (`lfunzeros`) | Ported (Math) | `lib/math/realinf + lib/math/lfun`: LSeries / LFun (lfunzeros) | `Pari.lfunzeros` |

#### Category `linear_algebra` (91 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `algdep` (`algdep`) | Ported (Math) | `lib/math/linalg`: Lattice (algdep) | `Pari.algdep` |
| `charpoly` (`charpoly`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (charpoly) | `Pari.charpoly` |
| `concat` (`concat`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (concat) | `Pari.concat` |
| `dirpowers` (`dirpowers`) | Ported (Math) | `lib/math/nt`: ArithFn.dirPowers | `Pari.dirpowers` |
| `forqfvec` (`forqfvec`) | Ported (Math) | `lib/math/linalg`: Lattice (forqfvec) | `Pari.forqfvec` |
| `lindep` (`lindep`) | Ported (Math) | `lib/math/linalg`: Lattice (lindep) | `Pari.lindep` |
| `matadjoint` (`matadjoint`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matadjoint) | `Pari.matadjoint` |
| `matcompanion` (`matcompanion`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matcompanion) | `Pari.matcompanion` |
| `matconcat` (`matconcat`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matconcat) | `Pari.matconcat` |
| `matdet` (`matdet`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matdet) | `Pari.matdet` |
| `matdetint` (`matdetint`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matdetint) | `Pari.matdetint` |
| `matdetmod` (`matdetmod`) | Ported (Math) | `lib/math/linalg`: MatCtx (matdetmod) | `Pari.matdetmod` |
| `matdiagonal` (`matdiagonal`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matdiagonal) | `Pari.matdiagonal` |
| `mateigen` (`mateigen`) | Ported (Math) | `lib/math/linalg`: QuadForm (mateigen) | `Pari.mateigen` |
| `matfrobenius` (`matfrobenius`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matfrobenius) | `Pari.matfrobenius` |
| `mathess` (`mathess`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mathess) | `Pari.mathess` |
| `mathilbert` (`mathilbert`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mathilbert) | `Pari.mathilbert` |
| `mathnf` (`mathnf`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mathnf) | `Pari.mathnf` |
| `mathnfmod` (`mathnfmod`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mathnfmod) | `Pari.mathnfmod` |
| `mathnfmodid` (`mathnfmodid`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mathnfmodid) | `Pari.mathnfmodid` |
| `mathouseholder` (`mathouseholder`) | Ported (Math) | `lib/math/linalg`: QuadForm (mathouseholder) | `Pari.mathouseholder` |
| `matid` (`matid`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matid) | `Pari.matid` |
| `matimage` (`matimage`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matimage) | `Pari.matimage` |
| `matimagecompl` (`matimagecompl`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matimagecompl) | `Pari.matimagecompl` |
| `matimagemod` (`matimagemod`) | Ported (Math) | `lib/math/linalg`: MatCtx (matimagemod) | `Pari.matimagemod` |
| `matindexrank` (`matindexrank`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matindexrank) | `Pari.matindexrank` |
| `matintersect` (`matintersect`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matintersect) | `Pari.matintersect` |
| `matinverseimage` (`matinverseimage`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matinverseimage) | `Pari.matinverseimage` |
| `matinvmod` (`matinvmod`) | Ported (Math) | `lib/math/linalg`: MatCtx (matinvmod) | `Pari.matinvmod` |
| `matisdiagonal` (`matisdiagonal`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matisdiagonal) | `Pari.matisdiagonal` |
| `matker` (`matker`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matker) | `Pari.matker` |
| `matkerint` (`matkerint`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matkerint) | `Pari.matkerint` |
| `matkermod` (`matkermod`) | Ported (Math) | `lib/math/linalg`: MatCtx (matkermod) | `Pari.matkermod` |
| `matmodhnf` (`matmodhnf`) | Ported (Math) | `lib/math/linalg`: MatCtx (matmodhnf) | `Pari.matmodhnf` |
| `matmuldiagonal` (`matmuldiagonal`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matmuldiagonal) | `Pari.matmuldiagonal` |
| `matmultodiagonal` (`matmultodiagonal`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matmultodiagonal) | `Pari.matmultodiagonal` |
| `matpascal` (`matpascal`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matpascal) | `Pari.matpascal` |
| `matpermanent` (`matpermanent`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matpermanent) | `Pari.matpermanent` |
| `matqr` (`matqr`) | Ported (Math) | `lib/math/linalg`: QuadForm (matqr) | `Pari.matqr` |
| `matrank` (`matrank`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matrank) | `Pari.matrank` |
| `matreduce` (`matreduce`) | Ported (Math) | `lib/math/linalg`: MatCtx (matreduce) | `Pari.matreduce` |
| `matrix` (`matrix`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (matrix) | `Pari.matrix` |
| `matrixqz` (`matrixqz`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matrixqz) | `Pari.matrixqz` |
| `matsize` (`matsize`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matsize) | `Pari.matsize` |
| `matsnf` (`matsnf`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matsnf) | `Pari.matsnf` |
| `matsolve` (`matsolve`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matsolve) | `Pari.matsolve` |
| `matsolvemod` (`matsolvemod`) | Ported (Math) | `lib/math/linalg`: MatCtx (matsolvemod) | `Pari.matsolvemod` |
| `matsupplement` (`matsupplement`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (matsupplement) | `Pari.matsupplement` |
| `mattranspose` (`mattranspose`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (mattranspose) | `Pari.mattranspose` |
| `minpoly` (`minpoly`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (minpoly) | `Pari.minpoly` |
| `norml2` (`norml2`) | Ported (Math) | `lib/math/linalg`: QuadForm (norml2) | `Pari.norml2` |
| `normlp` (`normlp`) | Ported (Math) | `lib/math/linalg`: QuadForm (normlp) | `Pari.normlp` |
| `powers` (`powers`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (powers) | `Pari.powers` |
| `qfauto` (`qfauto`) | Ported (Math) | `lib/math/linalg`: Lattice (qfauto) | `Pari.qfauto` |
| `qfautoexport` (`qfautoexport`) | Ported (Math) | `lib/math/linalg`: Lattice (qfautoexport) | `Pari.qfautoexport` |
| `qfbil` (`qfbil`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfbil) | `Pari.qfbil` |
| `qfcholesky` (`qfcholesky`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfcholesky) | `Pari.qfcholesky` |
| `qfcvp` (`qfcvp`) | Ported (Math) | `lib/math/linalg`: Lattice (qfcvp) | `Pari.qfcvp` |
| `qfeval` (`qfeval`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfeval) | `Pari.qfeval` |
| `qfgaussred` (`qfgaussred`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfgaussred) | `Pari.qfgaussred` |
| `qfisom` (`qfisom`) | Ported (Math) | `lib/math/linalg`: Lattice (qfisom) | `Pari.qfisom` |
| `qfisominit` (`qfisominit`) | Ported (Math) | `lib/math/linalg`: Lattice (qfisominit) | `Pari.qfisominit` |
| `qfjacobi` (`qfjacobi`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfjacobi) | `Pari.qfjacobi` |
| `qflll` (`qflll`) | Ported (Math) | `lib/math/linalg`: Lattice (qflll) | `Pari.qflll` |
| `qflllgram` (`qflllgram`) | Ported (Math) | `lib/math/linalg`: Lattice (qflllgram) | `Pari.qflllgram` |
| `qfminim` (`qfminim`) | Ported (Math) | `lib/math/linalg`: Lattice (qfminim) | `Pari.qfminim` |
| `qfminimize` (`qfminimize`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfminimize) | `Pari.qfminimize` |
| `qfnorm` (`qfnorm`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfnorm) | `Pari.qfnorm` |
| `qforbits` (`qforbits`) | Ported (Math) | `lib/math/linalg`: Lattice (qforbits) | `Pari.qforbits` |
| `qfparam` (`qfparam`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfparam) | `Pari.qfparam` |
| `qfperfection` (`qfperfection`) | Ported (Math) | `lib/math/linalg`: Lattice (qfperfection) | `Pari.qfperfection` |
| `qfrep` (`qfrep`) | Ported (Math) | `lib/math/linalg`: Lattice (qfrep) | `Pari.qfrep` |
| `qfsign` (`qfsign`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfsign) | `Pari.qfsign` |
| `qfsolve` (`qfsolve`) | Ported (Math) | `lib/math/linalg`: QuadForm (qfsolve) | `Pari.qfsolve` |
| `setbinop` (`setbinop`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setbinop) | `Pari.setbinop` |
| `setdelta` (`setdelta`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setdelta) | `Pari.setdelta` |
| `setintersect` (`setintersect`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setintersect) | `Pari.setintersect` |
| `setisset` (`setisset`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setisset) | `Pari.setisset` |
| `setminus` (`setminus`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setminus) | `Pari.setminus` |
| `setsearch` (`setsearch`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setsearch) | `Pari.setsearch` |
| `setunion` (`setunion`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (setunion) | `Pari.setunion` |
| `snfrank` (`snfrank`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (snfrank) | `Pari.snfrank` |
| `trace` (`trace`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat (trace) | `Pari.trace` |
| `vecextract` (`vecextract`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vecextract) | `Pari.vecextract` |
| `vecprod` (`vecprod`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vecprod) | `Pari.vecprod` |
| `vecsearch` (`vecsearch`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vecsearch) | `Pari.vecsearch` |
| `vecsort` (`vecsort`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vecsort) | `Pari.vecsort` |
| `vecsum` (`vecsum`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vecsum) | `Pari.vecsum` |
| `vector` (`vector`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vector) | `Pari.vector` |
| `vectorsmall` (`vectorsmall`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vectorsmall) | `Pari.vectorsmall` |
| `vectorv` (`vectorv`) | Ported (Math) | `lib/math/linalg`: IntMat / RatMat / MatCtx (vectorv) | `Pari.vectorv` |

#### Category `member_functions` (46 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `_.a1` (`a1`) | Ported (Math) | `lib/math/curve`: Ell accessor (.a1) | `Pari.m_a1` |
| `_.a2` (`a2`) | Ported (Math) | `lib/math/curve`: Ell accessor (.a2) | `Pari.m_a2` |
| `_.a3` (`a3`) | Ported (Math) | `lib/math/curve`: Ell accessor (.a3) | `Pari.m_a3` |
| `_.a4` (`a4`) | Ported (Math) | `lib/math/curve`: Ell accessor (.a4) | `Pari.m_a4` |
| `_.a6` (`a6`) | Ported (Math) | `lib/math/curve`: Ell accessor (.a6) | `Pari.m_a6` |
| `_.area` (`area`) | Ported (Math) | `lib/math/curve`: Ell accessor (.area) | `Pari.m_area` |
| `_.b2` (`b2`) | Ported (Math) | `lib/math/curve`: Ell accessor (.b2) | `Pari.m_b2` |
| `_.b4` (`b4`) | Ported (Math) | `lib/math/curve`: Ell accessor (.b4) | `Pari.m_b4` |
| `_.b6` (`b6`) | Ported (Math) | `lib/math/curve`: Ell accessor (.b6) | `Pari.m_b6` |
| `_.b8` (`b8`) | Ported (Math) | `lib/math/curve`: Ell accessor (.b8) | `Pari.m_b8` |
| `_.bid` (`bid`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.bid) | `Pari.m_bid` |
| `_.bnf` (`bnf`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.bnf) | `Pari.m_bnf` |
| `_.c4` (`c4`) | Ported (Math) | `lib/math/curve`: Ell accessor (.c4) | `Pari.m_c4` |
| `_.c6` (`c6`) | Ported (Math) | `lib/math/curve`: Ell accessor (.c6) | `Pari.m_c6` |
| `_.clgp` (`clgp`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.clgp) | `Pari.m_clgp` |
| `_.codiff` (`codiff`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.codiff) | `Pari.m_codiff` |
| `_.cyc` (`cyc`) | Ported (Math) | `lib/math/algebra + lib/math/nf`: AbelianGroup / Galois / Bnf accessor (.cyc) | `Pari.m_cyc` |
| `_.diff` (`diff`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.diff) | `Pari.m_diff` |
| `_.disc` (`disc`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.disc) | `Pari.m_disc` |
| `_.e` (`e`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.e) | `Pari.m_e` |
| `_.eta` (`eta`) | Ported (Math) | `lib/math/curve`: Ell accessor (.eta) | `Pari.m_eta` |
| `_.f` (`f`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.f) | `Pari.m_f` |
| `_.fu` (`fu`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.fu) | `Pari.m_fu` |
| `_.gen` (`gen`) | Ported (Math) | `lib/math/algebra + lib/math/nf`: AbelianGroup / Galois / Bnf accessor (.gen) | `Pari.m_gen` |
| `_.group` (`group`) | Ported (Math) | `lib/math/algebra + lib/math/nf`: AbelianGroup / Galois / Bnf accessor (.group) | `Pari.m_group` |
| `_.index` (`index`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.index) | `Pari.m_index` |
| `_.j` (`j`) | Ported (Math) | `lib/math/curve`: Ell accessor (.j) | `Pari.m_j` |
| `_.mod` (`mod`) | Ported (Math) | `lib/math/algebra + lib/math/padic`: Zn / Padic / Nf accessor (.mod) | `Pari.m_mod` |
| `_.nf` (`nf`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.nf) | `Pari.m_nf` |
| `_.no` (`no`) | Ported (Math) | `lib/math/algebra + lib/math/nf`: AbelianGroup / Galois / Bnf accessor (.no) | `Pari.m_no` |
| `_.normfu` (`normfu`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.normfu) | `Pari.m_normfu` |
| `_.omega` (`omega`) | Ported (Math) | `lib/math/curve`: Ell accessor (.omega) | `Pari.m_omega` |
| `_.orders` (`orders`) | Ported (Math) | `lib/math/algebra + lib/math/nf`: AbelianGroup / Galois / Bnf accessor (.orders) | `Pari.m_orders` |
| `_.p` (`p`) | Ported (Math) | `lib/math/algebra + lib/math/padic`: Zn / Padic / Nf accessor (.p) | `Pari.m_p` |
| `_.pol` (`pol`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.pol) | `Pari.m_pol` |
| `_.polabs` (`polabs`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.polabs) | `Pari.m_polabs` |
| `_.r1` (`r1`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.r1) | `Pari.m_r1` |
| `_.r2` (`r2`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.r2) | `Pari.m_r2` |
| `_.reg` (`reg`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.reg) | `Pari.m_reg` |
| `_.roots` (`roots`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.roots) | `Pari.m_roots` |
| `_.sign` (`sign`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.sign) | `Pari.m_sign` |
| `_.t2` (`t2`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.t2) | `Pari.m_t2` |
| `_.tate` (`tate`) | Ported (Math) | `lib/math/curve`: Ell accessor (.tate) | `Pari.m_tate` |
| `_.tu` (`tu`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.tu) | `Pari.m_tu` |
| `_.zk` (`zk`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.zk) | `Pari.m_zk` |
| `_.zkst` (`zkst`) | Ported (Math) | `lib/math/nf`: Nf / Ideal / Bnf / Bnr accessor (.zkst) | `Pari.m_zkst` |

#### Category `modular_forms` (69 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `lfunmf` (`lfunmf`) | Ported (Math) | `lib/math/modform`: ModForm (lfunmf) | `Pari.lfunmf` |
| `mfDelta` (`mfDelta`) | Ported (Math) | `lib/math/modform`: ModForm (mfDelta) | `Pari.mfDelta` |
| `mfEH` (`mfEH`) | Ported (Math) | `lib/math/modform`: ModForm (mfEH) | `Pari.mfEH` |
| `mfEk` (`mfEk`) | Ported (Math) | `lib/math/modform`: ModForm (mfEk) | `Pari.mfEk` |
| `mfTheta` (`mfTheta`) | Ported (Math) | `lib/math/modform`: ModForm (mfTheta) | `Pari.mfTheta` |
| `mfatkin` (`mfatkin`) | Ported (Math) | `lib/math/modform`: ModForm (mfatkin) | `Pari.mfatkin` |
| `mfatkineigenvalues` (`mfatkineigenvalues`) | Ported (Math) | `lib/math/modform`: ModForm (mfatkineigenvalues) | `Pari.mfatkineigenvalues` |
| `mfatkininit` (`mfatkininit`) | Ported (Math) | `lib/math/modform`: ModForm (mfatkininit) | `Pari.mfatkininit` |
| `mfbasis` (`mfbasis`) | Ported (Math) | `lib/math/modform`: ModForm (mfbasis) | `Pari.mfbasis` |
| `mfbd` (`mfbd`) | Ported (Math) | `lib/math/modform`: ModForm (mfbd) | `Pari.mfbd` |
| `mfbracket` (`mfbracket`) | Ported (Math) | `lib/math/modform`: ModForm (mfbracket) | `Pari.mfbracket` |
| `mfcoef` (`mfcoef`) | Ported (Math) | `lib/math/modform`: ModForm (mfcoef) | `Pari.mfcoef` |
| `mfcoefs` (`mfcoefs`) | Ported (Math) | `lib/math/modform`: ModForm (mfcoefs) | `Pari.mfcoefs` |
| `mfconductor` (`mfconductor`) | Ported (Math) | `lib/math/modform`: ModForm (mfconductor) | `Pari.mfconductor` |
| `mfcosets` (`mfcosets`) | Ported (Math) | `lib/math/modform`: ModForm (mfcosets) | `Pari.mfcosets` |
| `mfcuspisregular` (`mfcuspisregular`) | Ported (Math) | `lib/math/modform`: ModForm (mfcuspisregular) | `Pari.mfcuspisregular` |
| `mfcusps` (`mfcusps`) | Ported (Math) | `lib/math/modform`: ModForm (mfcusps) | `Pari.mfcusps` |
| `mfcuspval` (`mfcuspval`) | Ported (Math) | `lib/math/modform`: ModForm (mfcuspval) | `Pari.mfcuspval` |
| `mfcuspwidth` (`mfcuspwidth`) | Ported (Math) | `lib/math/modform`: ModForm (mfcuspwidth) | `Pari.mfcuspwidth` |
| `mfderiv` (`mfderiv`) | Ported (Math) | `lib/math/modform`: ModForm (mfderiv) | `Pari.mfderiv` |
| `mfderivE2` (`mfderivE2`) | Ported (Math) | `lib/math/modform`: ModForm (mfderivE2) | `Pari.mfderivE2` |
| `mfdescribe` (`mfdescribe`) | Ported (Math) | `lib/math/modform`: ModForm (mfdescribe) | `Pari.mfdescribe` |
| `mfdim` (`mfdim`) | Ported (Math) | `lib/math/modform`: ModForm (mfdim) | `Pari.mfdim` |
| `mfdiv` (`mfdiv`) | Ported (Math) | `lib/math/modform`: ModForm (mfdiv) | `Pari.mfdiv` |
| `mfeigenbasis` (`mfeigenbasis`) | Ported (Math) | `lib/math/modform`: ModForm (mfeigenbasis) | `Pari.mfeigenbasis` |
| `mfeigensearch` (`mfeigensearch`) | Ported (Math) | `lib/math/modform`: ModForm (mfeigensearch) | `Pari.mfeigensearch` |
| `mfeisenstein` (`mfeisenstein`) | Ported (Math) | `lib/math/modform`: ModForm (mfeisenstein) | `Pari.mfeisenstein` |
| `mfembed` (`mfembed`) | Ported (Math) | `lib/math/modform`: ModForm (mfembed) | `Pari.mfembed` |
| `mfeval` (`mfeval`) | Ported (Math) | `lib/math/modform`: ModForm (mfeval) | `Pari.mfeval` |
| `mffields` (`mffields`) | Ported (Math) | `lib/math/modform`: ModForm (mffields) | `Pari.mffields` |
| `mffromell` (`mffromell`) | Ported (Math) | `lib/math/modform`: ModForm (mffromell) | `Pari.mffromell` |
| `mffrometaquo` (`mffrometaquo`) | Ported (Math) | `lib/math/modform`: ModForm (mffrometaquo) | `Pari.mffrometaquo` |
| `mffromlfun` (`mffromlfun`) | Ported (Math) | `lib/math/lfun`: LFun.mfFromLfun | `Pari.mffromlfun` |
| `mffromqf` (`mffromqf`) | Ported (Math) | `lib/math/modform`: ModForm (mffromqf) | `Pari.mffromqf` |
| `mfgaloisprojrep` (`mfgaloisprojrep`) | Ported (Math) | `lib/math/modform`: ModForm (mfgaloisprojrep) | `Pari.mfgaloisprojrep` |
| `mfgaloistype` (`mfgaloistype`) | Ported (Math) | `lib/math/modform`: ModForm (mfgaloistype) | `Pari.mfgaloistype` |
| `mfhecke` (`mfhecke`) | Ported (Math) | `lib/math/modform`: ModForm (mfhecke) | `Pari.mfhecke` |
| `mfheckemat` (`mfheckemat`) | Ported (Math) | `lib/math/modform`: ModForm (mfheckemat) | `Pari.mfheckemat` |
| `mfinit` (`mfinit`) | Ported (Math) | `lib/math/modform`: ModForm (mfinit) | `Pari.mfinit` |
| `mfisCM` (`mfisCM`) | Ported (Math) | `lib/math/modform`: ModForm (mfisCM) | `Pari.mfisCM` |
| `mfisequal` (`mfisequal`) | Ported (Math) | `lib/math/modform`: ModForm (mfisequal) | `Pari.mfisequal` |
| `mfisetaquo` (`mfisetaquo`) | Ported (Math) | `lib/math/modform`: ModForm (mfisetaquo) | `Pari.mfisetaquo` |
| `mfkohnenbasis` (`mfkohnenbasis`) | Ported (Math) | `lib/math/modform`: ModForm (mfkohnenbasis) | `Pari.mfkohnenbasis` |
| `mfkohnenbijection` (`mfkohnenbijection`) | Ported (Math) | `lib/math/modform`: ModForm (mfkohnenbijection) | `Pari.mfkohnenbijection` |
| `mfkohneneigenbasis` (`mfkohneneigenbasis`) | Ported (Math) | `lib/math/modform`: ModForm (mfkohneneigenbasis) | `Pari.mfkohneneigenbasis` |
| `mflinear` (`mflinear`) | Ported (Math) | `lib/math/modform`: ModForm (mflinear) | `Pari.mflinear` |
| `mfmanin` (`mfmanin`) | Ported (Math) | `lib/math/modform`: ModForm (mfmanin) | `Pari.mfmanin` |
| `mfmul` (`mfmul`) | Ported (Math) | `lib/math/modform`: ModForm (mfmul) | `Pari.mfmul` |
| `mfnumcusps` (`mfnumcusps`) | Ported (Math) | `lib/math/modform`: ModForm (mfnumcusps) | `Pari.mfnumcusps` |
| `mfparams` (`mfparams`) | Ported (Math) | `lib/math/modform`: ModForm (mfparams) | `Pari.mfparams` |
| `mfperiodpol` (`mfperiodpol`) | Ported (Math) | `lib/math/modform`: ModForm (mfperiodpol) | `Pari.mfperiodpol` |
| `mfperiodpolbasis` (`mfperiodpolbasis`) | Ported (Math) | `lib/math/modform`: ModForm (mfperiodpolbasis) | `Pari.mfperiodpolbasis` |
| `mfpetersson` (`mfpetersson`) | Ported (Math) | `lib/math/modform`: ModForm (mfpetersson) | `Pari.mfpetersson` |
| `mfpow` (`mfpow`) | Ported (Math) | `lib/math/modform`: ModForm (mfpow) | `Pari.mfpow` |
| `mfsearch` (`mfsearch`) | Ported (Math) | `lib/math/modform`: ModForm (mfsearch) | `Pari.mfsearch` |
| `mfshift` (`mfshift`) | Ported (Math) | `lib/math/modform`: ModForm (mfshift) | `Pari.mfshift` |
| `mfshimura` (`mfshimura`) | Ported (Math) | `lib/math/modform`: ModForm (mfshimura) | `Pari.mfshimura` |
| `mfslashexpansion` (`mfslashexpansion`) | Ported (Math) | `lib/math/modform`: ModForm (mfslashexpansion) | `Pari.mfslashexpansion` |
| `mfspace` (`mfspace`) | Ported (Math) | `lib/math/modform`: ModForm (mfspace) | `Pari.mfspace` |
| `mfsplit` (`mfsplit`) | Ported (Math) | `lib/math/modform`: ModForm (mfsplit) | `Pari.mfsplit` |
| `mfsturm` (`mfsturm`) | Ported (Math) | `lib/math/modform`: ModForm (mfsturm) | `Pari.mfsturm` |
| `mfsymbol` (`mfsymbol`) | Ported (Math) | `lib/math/modform`: ModForm (mfsymbol) | `Pari.mfsymbol` |
| `mfsymboleval` (`mfsymboleval`) | Ported (Math) | `lib/math/modform`: ModForm (mfsymboleval) | `Pari.mfsymboleval` |
| `mftaylor` (`mftaylor`) | Ported (Math) | `lib/math/modform`: ModForm (mftaylor) | `Pari.mftaylor` |
| `mftobasis` (`mftobasis`) | Ported (Math) | `lib/math/modform`: ModForm (mftobasis) | `Pari.mftobasis` |
| `mftocoset` (`mftocoset`) | Ported (Math) | `lib/math/modform`: ModForm (mftocoset) | `Pari.mftocoset` |
| `mftonew` (`mftonew`) | Ported (Math) | `lib/math/modform`: ModForm (mftonew) | `Pari.mftonew` |
| `mftraceform` (`mftraceform`) | Ported (Math) | `lib/math/modform`: ModForm (mftraceform) | `Pari.mftraceform` |
| `mftwist` (`mftwist`) | Ported (Math) | `lib/math/modform`: ModForm (mftwist) | `Pari.mftwist` |

#### Category `modular_symbols` (31 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `msatkinlehner` (`msatkinlehner`) | Ported (Math) | `lib/math/modform`: ModSym (msatkinlehner) | `Pari.msatkinlehner` |
| `mscosets` (`mscosets`) | Ported (Math) | `lib/math/modform`: ModSym (mscosets) | `Pari.mscosets` |
| `mscuspidal` (`mscuspidal`) | Ported (Math) | `lib/math/modform`: ModSym (mscuspidal) | `Pari.mscuspidal` |
| `msdim` (`msdim`) | Ported (Math) | `lib/math/modform`: ModSym (msdim) | `Pari.msdim` |
| `mseisenstein` (`mseisenstein`) | Ported (Math) | `lib/math/modform`: ModSym (mseisenstein) | `Pari.mseisenstein` |
| `mseval` (`mseval`) | Ported (Math) | `lib/math/modform`: ModSym (mseval) | `Pari.mseval` |
| `msfarey` (`msfarey`) | Ported (Math) | `lib/math/modform`: ModSym (msfarey) | `Pari.msfarey` |
| `msfromcusp` (`msfromcusp`) | Ported (Math) | `lib/math/modform`: ModSym (msfromcusp) | `Pari.msfromcusp` |
| `msfromell` (`msfromell`) | Ported (Math) | `lib/math/modform`: ModSym (msfromell) | `Pari.msfromell` |
| `msfromhecke` (`msfromhecke`) | Ported (Math) | `lib/math/modform`: ModSym (msfromhecke) | `Pari.msfromhecke` |
| `msgetlevel` (`msgetlevel`) | Ported (Math) | `lib/math/modform`: ModSym (msgetlevel) | `Pari.msgetlevel` |
| `msgetsign` (`msgetsign`) | Ported (Math) | `lib/math/modform`: ModSym (msgetsign) | `Pari.msgetsign` |
| `msgetweight` (`msgetweight`) | Ported (Math) | `lib/math/modform`: ModSym (msgetweight) | `Pari.msgetweight` |
| `mshecke` (`mshecke`) | Ported (Math) | `lib/math/modform`: ModSym (mshecke) | `Pari.mshecke` |
| `msinit` (`msinit`) | Ported (Math) | `lib/math/modform`: ModSym (msinit) | `Pari.msinit` |
| `msissymbol` (`msissymbol`) | Ported (Math) | `lib/math/modform`: ModSym (msissymbol) | `Pari.msissymbol` |
| `mslattice` (`mslattice`) | Ported (Math) | `lib/math/modform`: ModSym (mslattice) | `Pari.mslattice` |
| `msnew` (`msnew`) | Ported (Math) | `lib/math/modform`: ModSym (msnew) | `Pari.msnew` |
| `msomseval` (`msomseval`) | Ported (Math) | `lib/math/modform`: ModSym (msomseval) | `Pari.msomseval` |
| `mspadicL` (`mspadicL`) | Ported (Math) | `lib/math/modform`: ModSym (mspadicL) | `Pari.mspadicL` |
| `mspadicinit` (`mspadicinit`) | Ported (Math) | `lib/math/modform`: ModSym (mspadicinit) | `Pari.mspadicinit` |
| `mspadicmoments` (`mspadicmoments`) | Ported (Math) | `lib/math/modform`: ModSym (mspadicmoments) | `Pari.mspadicmoments` |
| `mspadicseries` (`mspadicseries`) | Ported (Math) | `lib/math/modform`: ModSym (mspadicseries) | `Pari.mspadicseries` |
| `mspathgens` (`mspathgens`) | Ported (Math) | `lib/math/modform`: ModSym (mspathgens) | `Pari.mspathgens` |
| `mspathlog` (`mspathlog`) | Ported (Math) | `lib/math/modform`: ModSym (mspathlog) | `Pari.mspathlog` |
| `mspetersson` (`mspetersson`) | Ported (Math) | `lib/math/modform`: ModSym (mspetersson) | `Pari.mspetersson` |
| `mspolygon` (`mspolygon`) | Ported (Math) | `lib/math/modform`: ModSym (mspolygon) | `Pari.mspolygon` |
| `msqexpansion` (`msqexpansion`) | Ported (Math) | `lib/math/modform`: ModSym (msqexpansion) | `Pari.msqexpansion` |
| `mssplit` (`mssplit`) | Ported (Math) | `lib/math/modform`: ModSym (mssplit) | `Pari.mssplit` |
| `msstar` (`msstar`) | Ported (Math) | `lib/math/modform`: ModSym (msstar) | `Pari.msstar` |
| `mstooms` (`mstooms`) | Ported (Math) | `lib/math/modform`: ModSym (mstooms) | `Pari.mstooms` |

#### Category `number_fields` (112 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `bnfcertify` (`bnfcertify`) | Ported (Math) | `lib/math/nf`: Bnf (bnfcertify) | `Pari.bnfcertify` |
| `bnfdecodemodule` (`bnfdecodemodule`) | Ported (Math) | `lib/math/nf`: Bnf (bnfdecodemodule) | `Pari.bnfdecodemodule` |
| `bnfinit` (`bnfinit`) | Ported (Math) | `lib/math/nf`: Bnf (bnfinit) | `Pari.bnfinit` |
| `bnfisintnorm` (`bnfisintnorm`) | Ported (Math) | `lib/math/nf`: Bnf (bnfisintnorm) | `Pari.bnfisintnorm` |
| `bnfisnorm` (`bnfisnorm`) | Ported (Math) | `lib/math/nf`: Bnf (bnfisnorm) | `Pari.bnfisnorm` |
| `bnfisprincipal` (`bnfisprincipal`) | Ported (Math) | `lib/math/nf`: Bnf (bnfisprincipal) | `Pari.bnfisprincipal` |
| `bnfissunit` (`bnfissunit`) | Ported (Math) | `lib/math/nf`: Bnf (bnfissunit) | `Pari.bnfissunit` |
| `bnfisunit` (`bnfisunit`) | Ported (Math) | `lib/math/nf`: Bnf (bnfisunit) | `Pari.bnfisunit` |
| `bnflog` (`bnflog`) | Ported (Math) | `lib/math/nf`: Bnf (bnflog) | `Pari.bnflog` |
| `bnflogdegree` (`bnflogdegree`) | Ported (Math) | `lib/math/nf`: Bnf (bnflogdegree) | `Pari.bnflogdegree` |
| `bnflogef` (`bnflogef`) | Ported (Math) | `lib/math/nf`: Bnf (bnflogef) | `Pari.bnflogef` |
| `bnfnarrow` (`bnfnarrow`) | Ported (Math) | `lib/math/nf`: Bnf (bnfnarrow) | `Pari.bnfnarrow` |
| `bnfsignunit` (`bnfsignunit`) | Ported (Math) | `lib/math/nf`: Bnf (bnfsignunit) | `Pari.bnfsignunit` |
| `bnfsunit` (`bnfsunit`) | Ported (Math) | `lib/math/nf`: Bnf (bnfsunit) | `Pari.bnfsunit` |
| `bnfunits` (`bnfunits`) | Ported (Math) | `lib/math/nf`: Bnf (bnfunits) | `Pari.bnfunits` |
| `dirzetak` (`dirzetak`) | Ported (Math) | `lib/math/nf`: Bnf (dirzetak) | `Pari.dirzetak` |
| `factornf` (`factornf`) | Ported (Math) | `lib/math/nf`: Nf (factornf) | `Pari.factornf` |
| `idealadd` (`idealadd`) | Ported (Math) | `lib/math/nf`: Ideal (idealadd) | `Pari.idealadd` |
| `idealaddtoone` (`idealaddtoone`) | Ported (Math) | `lib/math/nf`: Ideal (idealaddtoone) | `Pari.idealaddtoone` |
| `idealappr` (`idealappr`) | Ported (Math) | `lib/math/nf`: Ideal (idealappr) | `Pari.idealappr` |
| `idealchinese` (`idealchinese`) | Ported (Math) | `lib/math/nf`: Ideal (idealchinese) | `Pari.idealchinese` |
| `idealcoprime` (`idealcoprime`) | Ported (Math) | `lib/math/nf`: Ideal (idealcoprime) | `Pari.idealcoprime` |
| `idealdiv` (`idealdiv`) | Ported (Math) | `lib/math/nf`: Ideal (idealdiv) | `Pari.idealdiv` |
| `idealdown` (`idealdown`) | Ported (Math) | `lib/math/nf`: Ideal (idealdown) | `Pari.idealdown` |
| `idealfactor` (`idealfactor`) | Ported (Math) | `lib/math/nf`: Ideal (idealfactor) | `Pari.idealfactor` |
| `idealfactorback` (`idealfactorback`) | Ported (Math) | `lib/math/nf`: Ideal (idealfactorback) | `Pari.idealfactorback` |
| `idealfrobenius` (`idealfrobenius`) | Ported (Math) | `lib/math/nf`: Ideal (idealfrobenius) | `Pari.idealfrobenius` |
| `idealfromgens` (`idealfromgens`) | Ported (Math) | `lib/math/nf`: Ideal (idealfromgens) | `Pari.idealfromgens` |
| `idealhnf` (`idealhnf`) | Ported (Math) | `lib/math/nf`: Ideal (idealhnf) | `Pari.idealhnf` |
| `idealintersect` (`idealintersect`) | Ported (Math) | `lib/math/nf`: Ideal (idealintersect) | `Pari.idealintersect` |
| `idealinv` (`idealinv`) | Ported (Math) | `lib/math/nf`: Ideal (idealinv) | `Pari.idealinv` |
| `idealismaximal` (`idealismaximal`) | Ported (Math) | `lib/math/nf`: Ideal (idealismaximal) | `Pari.idealismaximal` |
| `idealispower` (`idealispower`) | Ported (Math) | `lib/math/nf`: Ideal (idealispower) | `Pari.idealispower` |
| `ideallist` (`ideallist`) | Ported (Math) | `lib/math/nf`: Ideal (ideallist) | `Pari.ideallist` |
| `ideallistarch` (`ideallistarch`) | Ported (Math) | `lib/math/nf`: Ideal (ideallistarch) | `Pari.ideallistarch` |
| `ideallog` (`ideallog`) | Ported (Math) | `lib/math/nf`: Ideal (ideallog) | `Pari.ideallog` |
| `idealmin` (`idealmin`) | Ported (Math) | `lib/math/nf`: Ideal (idealmin) | `Pari.idealmin` |
| `idealmul` (`idealmul`) | Ported (Math) | `lib/math/nf`: Ideal (idealmul) | `Pari.idealmul` |
| `idealnorm` (`idealnorm`) | Ported (Math) | `lib/math/nf`: Ideal (idealnorm) | `Pari.idealnorm` |
| `idealnumden` (`idealnumden`) | Ported (Math) | `lib/math/nf`: Ideal (idealnumden) | `Pari.idealnumden` |
| `idealpow` (`idealpow`) | Ported (Math) | `lib/math/nf`: Ideal (idealpow) | `Pari.idealpow` |
| `idealprimedec` (`idealprimedec`) | Ported (Math) | `lib/math/nf`: Ideal (idealprimedec) | `Pari.idealprimedec` |
| `idealprincipalunits` (`idealprincipalunits`) | Ported (Math) | `lib/math/nf`: Ideal (idealprincipalunits) | `Pari.idealprincipalunits` |
| `idealramgroups` (`idealramgroups`) | Ported (Math) | `lib/math/nf`: Ideal (idealramgroups) | `Pari.idealramgroups` |
| `idealred` (`idealred`) | Ported (Math) | `lib/math/nf`: Ideal (idealred) | `Pari.idealred` |
| `idealredmodpower` (`idealredmodpower`) | Ported (Math) | `lib/math/nf`: Ideal (idealredmodpower) | `Pari.idealredmodpower` |
| `idealstar` (`idealstar`) | Ported (Math) | `lib/math/nf`: Ideal (idealstar) | `Pari.idealstar` |
| `idealtwoelt` (`idealtwoelt`) | Ported (Math) | `lib/math/nf`: Ideal (idealtwoelt) | `Pari.idealtwoelt` |
| `idealval` (`idealval`) | Ported (Math) | `lib/math/nf`: Ideal (idealval) | `Pari.idealval` |
| `matalgtobasis` (`matalgtobasis`) | Ported (Math) | `lib/math/nf`: Nf (matalgtobasis) | `Pari.matalgtobasis` |
| `matbasistoalg` (`matbasistoalg`) | Ported (Math) | `lib/math/nf`: Nf (matbasistoalg) | `Pari.matbasistoalg` |
| `modreverse` (`modreverse`) | Ported (Math) | `lib/math/nf`: Nf (modreverse) | `Pari.modreverse` |
| `newtonpoly` (`newtonpoly`) | Ported (Math) | `lib/math/padic`: PadicPoly.newtonPoly | `Pari.newtonpoly` |
| `nfalgtobasis` (`nfalgtobasis`) | Ported (Math) | `lib/math/nf`: Nf (nfalgtobasis) | `Pari.nfalgtobasis` |
| `nfbasis` (`nfbasis`) | Ported (Math) | `lib/math/nf`: Nf (nfbasis) | `Pari.nfbasis` |
| `nfbasistoalg` (`nfbasistoalg`) | Ported (Math) | `lib/math/nf`: Nf (nfbasistoalg) | `Pari.nfbasistoalg` |
| `nfcertify` (`nfcertify`) | Ported (Math) | `lib/math/nf`: Nf (nfcertify) | `Pari.nfcertify` |
| `nfcompositum` (`nfcompositum`) | Ported (Math) | `lib/math/nf`: Nf (nfcompositum) | `Pari.nfcompositum` |
| `nfdisc` (`nfdisc`) | Ported (Math) | `lib/math/nf`: Nf (nfdisc) | `Pari.nfdisc` |
| `nfdiscfactors` (`nfdiscfactors`) | Ported (Math) | `lib/math/nf`: Nf (nfdiscfactors) | `Pari.nfdiscfactors` |
| `nfeltadd` (`nfeltadd`) | Ported (Math) | `lib/math/nf`: Nf (nfeltadd) | `Pari.nfeltadd` |
| `nfeltdiv` (`nfeltdiv`) | Ported (Math) | `lib/math/nf`: Nf (nfeltdiv) | `Pari.nfeltdiv` |
| `nfeltdiveuc` (`nfeltdiveuc`) | Ported (Math) | `lib/math/nf`: Nf (nfeltdiveuc) | `Pari.nfeltdiveuc` |
| `nfeltdivmodpr` (`nfeltdivmodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfeltdivmodpr) | `Pari.nfeltdivmodpr` |
| `nfeltdivrem` (`nfeltdivrem`) | Ported (Math) | `lib/math/nf`: Nf (nfeltdivrem) | `Pari.nfeltdivrem` |
| `nfeltembed` (`nfeltembed`) | Ported (Math) | `lib/math/nf`: Nf (nfeltembed) | `Pari.nfeltembed` |
| `nfeltispower` (`nfeltispower`) | Ported (Math) | `lib/math/nf`: Nf (nfeltispower) | `Pari.nfeltispower` |
| `nfeltissquare` (`nfeltissquare`) | Ported (Math) | `lib/math/nf`: Nf (nfeltissquare) | `Pari.nfeltissquare` |
| `nfeltmod` (`nfeltmod`) | Ported (Math) | `lib/math/nf`: Nf (nfeltmod) | `Pari.nfeltmod` |
| `nfeltmul` (`nfeltmul`) | Ported (Math) | `lib/math/nf`: Nf (nfeltmul) | `Pari.nfeltmul` |
| `nfeltmulmodpr` (`nfeltmulmodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfeltmulmodpr) | `Pari.nfeltmulmodpr` |
| `nfeltnorm` (`nfeltnorm`) | Ported (Math) | `lib/math/nf`: Nf (nfeltnorm) | `Pari.nfeltnorm` |
| `nfeltpow` (`nfeltpow`) | Ported (Math) | `lib/math/nf`: Nf (nfeltpow) | `Pari.nfeltpow` |
| `nfeltpowmodpr` (`nfeltpowmodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfeltpowmodpr) | `Pari.nfeltpowmodpr` |
| `nfeltreduce` (`nfeltreduce`) | Ported (Math) | `lib/math/nf`: Nf (nfeltreduce) | `Pari.nfeltreduce` |
| `nfeltreducemodpr` (`nfeltreducemodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfeltreducemodpr) | `Pari.nfeltreducemodpr` |
| `nfeltsign` (`nfeltsign`) | Ported (Math) | `lib/math/nf`: Nf (nfeltsign) | `Pari.nfeltsign` |
| `nfelttrace` (`nfelttrace`) | Ported (Math) | `lib/math/nf`: Nf (nfelttrace) | `Pari.nfelttrace` |
| `nfeltval` (`nfeltval`) | Ported (Math) | `lib/math/nf`: Nf (nfeltval) | `Pari.nfeltval` |
| `nffactor` (`nffactor`) | Ported (Math) | `lib/math/nf`: Nf (nffactor) | `Pari.nffactor` |
| `nffactorback` (`nffactorback`) | Ported (Math) | `lib/math/nf`: Nf (nffactorback) | `Pari.nffactorback` |
| `nffactormod` (`nffactormod`) | Ported (Math) | `lib/math/nf`: Nf (nffactormod) | `Pari.nffactormod` |
| `nfgaloisapply` (`nfgaloisapply`) | Ported (Math) | `lib/math/nf`: Nf (nfgaloisapply) | `Pari.nfgaloisapply` |
| `nfgaloisconj` (`nfgaloisconj`) | Ported (Math) | `lib/math/nf`: Nf (nfgaloisconj) | `Pari.nfgaloisconj` |
| `nfhilbert` (`nfhilbert`) | Ported (Math) | `lib/math/nf`: Nf (nfhilbert) | `Pari.nfhilbert` |
| `nfinit` (`nfinit`) | Ported (Math) | `lib/math/nf`: Nf (nfinit) | `Pari.nfinit` |
| `nfisideal` (`nfisideal`) | Ported (Math) | `lib/math/nf`: Nf (nfisideal) | `Pari.nfisideal` |
| `nfisincl` (`nfisincl`) | Ported (Math) | `lib/math/nf`: Nf (nfisincl) | `Pari.nfisincl` |
| `nfisisom` (`nfisisom`) | Ported (Math) | `lib/math/nf`: Nf (nfisisom) | `Pari.nfisisom` |
| `nfislocalpower` (`nfislocalpower`) | Ported (Math) | `lib/math/nf`: Nf (nfislocalpower) | `Pari.nfislocalpower` |
| `nfkermodpr` (`nfkermodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfkermodpr) | `Pari.nfkermodpr` |
| `nfmodpr` (`nfmodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfmodpr) | `Pari.nfmodpr` |
| `nfmodprinit` (`nfmodprinit`) | Ported (Math) | `lib/math/nf`: Nf (nfmodprinit) | `Pari.nfmodprinit` |
| `nfmodprlift` (`nfmodprlift`) | Ported (Math) | `lib/math/nf`: Nf (nfmodprlift) | `Pari.nfmodprlift` |
| `nfnewprec` (`nfnewprec`) | Ported (Math) | `lib/math/nf`: Nf (nfnewprec) | `Pari.nfnewprec` |
| `nfpolsturm` (`nfpolsturm`) | Ported (Math) | `lib/math/nf`: Nf (nfpolsturm) | `Pari.nfpolsturm` |
| `nfroots` (`nfroots`) | Ported (Math) | `lib/math/nf`: Nf (nfroots) | `Pari.nfroots` |
| `nfrootsof1` (`nfrootsof1`) | Ported (Math) | `lib/math/nf`: Nf (nfrootsof1) | `Pari.nfrootsof1` |
| `nfsolvemodpr` (`nfsolvemodpr`) | Ported (Math) | `lib/math/nf`: Nf (nfsolvemodpr) | `Pari.nfsolvemodpr` |
| `nfsplitting` (`nfsplitting`) | Ported (Math) | `lib/math/nf`: Nf (nfsplitting) | `Pari.nfsplitting` |
| `nfsubfields` (`nfsubfields`) | Ported (Math) | `lib/math/nf`: Nf (nfsubfields) | `Pari.nfsubfields` |
| `nfsubfieldscm` (`nfsubfieldscm`) | Ported (Math) | `lib/math/nf`: Nf (nfsubfieldscm) | `Pari.nfsubfieldscm` |
| `nfsubfieldsmax` (`nfsubfieldsmax`) | Ported (Math) | `lib/math/nf`: Nf (nfsubfieldsmax) | `Pari.nfsubfieldsmax` |
| `nfweilheight` (`nfweilheight`) | Ported (Math) | `lib/math/nf`: Nf (nfweilheight) | `Pari.nfweilheight` |
| `polcompositum` (`polcompositum`) | Ported (Math) | `lib/math/nf`: Nf (polcompositum) | `Pari.polcompositum` |
| `polgalois` (`polgalois`) | Ported (Math) | `lib/math/nf`: Galois.polGalois | `Pari.polgalois` |
| `polred` (`polred`) | Ported (Math) | `lib/math/nf`: Nf (polred) | `Pari.polred` |
| `polredabs` (`polredabs`) | Ported (Math) | `lib/math/nf`: Nf (polredabs) | `Pari.polredabs` |
| `polredbest` (`polredbest`) | Ported (Math) | `lib/math/nf`: Nf (polredbest) | `Pari.polredbest` |
| `polredord` (`polredord`) | Ported (Math) | `lib/math/nf`: Nf (polredord) | `Pari.polredord` |
| `poltschirnhaus` (`poltschirnhaus`) | Ported (Math) | `lib/math/nf`: Nf (poltschirnhaus) | `Pari.poltschirnhaus` |
| `subgrouplist` (`subgrouplist`) | Ported (Math) | `lib/math/algebra`: AbelianGroup.subgroupList | `Pari.subgrouplist` |

#### Category `number_fields_galois` (55 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `bnrL1` (`bnrL1`) | Ported (Math) | `lib/math/nf`: Bnr (bnrL1) | `Pari.bnrL1` |
| `bnrchar` (`bnrchar`) | Ported (Math) | `lib/math/nf`: Bnr (bnrchar) | `Pari.bnrchar` |
| `bnrclassfield` (`bnrclassfield`) | Ported (Math) | `lib/math/nf`: Bnr (bnrclassfield) | `Pari.bnrclassfield` |
| `bnrclassno` (`bnrclassno`) | Ported (Math) | `lib/math/nf`: Bnr (bnrclassno) | `Pari.bnrclassno` |
| `bnrclassnolist` (`bnrclassnolist`) | Ported (Math) | `lib/math/nf`: Bnr (bnrclassnolist) | `Pari.bnrclassnolist` |
| `bnrcompositum` (`bnrcompositum`) | Ported (Math) | `lib/math/nf`: Bnr (bnrcompositum) | `Pari.bnrcompositum` |
| `bnrconductor` (`bnrconductor`) | Ported (Math) | `lib/math/nf`: Bnr (bnrconductor) | `Pari.bnrconductor` |
| `bnrconductorofchar` (`bnrconductorofchar`) | Ported (Math) | `lib/math/nf`: Bnr (bnrconductorofchar) | `Pari.bnrconductorofchar` |
| `bnrdisc` (`bnrdisc`) | Ported (Math) | `lib/math/nf`: Bnr (bnrdisc) | `Pari.bnrdisc` |
| `bnrdisclist` (`bnrdisclist`) | Ported (Math) | `lib/math/nf`: Bnr (bnrdisclist) | `Pari.bnrdisclist` |
| `bnrgaloisapply` (`bnrgaloisapply`) | Ported (Math) | `lib/math/nf`: Bnr (bnrgaloisapply) | `Pari.bnrgaloisapply` |
| `bnrgaloismatrix` (`bnrgaloismatrix`) | Ported (Math) | `lib/math/nf`: Bnr (bnrgaloismatrix) | `Pari.bnrgaloismatrix` |
| `bnrinit` (`bnrinit`) | Ported (Math) | `lib/math/nf`: Bnr (bnrinit) | `Pari.bnrinit` |
| `bnrisconductor` (`bnrisconductor`) | Ported (Math) | `lib/math/nf`: Bnr (bnrisconductor) | `Pari.bnrisconductor` |
| `bnrisgalois` (`bnrisgalois`) | Ported (Math) | `lib/math/nf`: Bnr (bnrisgalois) | `Pari.bnrisgalois` |
| `bnrisprincipal` (`bnrisprincipal`) | Ported (Math) | `lib/math/nf`: Bnr (bnrisprincipal) | `Pari.bnrisprincipal` |
| `bnrmap` (`bnrmap`) | Ported (Math) | `lib/math/nf`: Bnr (bnrmap) | `Pari.bnrmap` |
| `bnrrootnumber` (`bnrrootnumber`) | Ported (Math) | `lib/math/nf`: Bnr (bnrrootnumber) | `Pari.bnrrootnumber` |
| `bnrstark` (`bnrstark`) | Ported (Math) | `lib/math/nf`: Bnr (bnrstark) | `Pari.bnrstark` |
| `bnrstarkunit` (`bnrstarkunit`) | Ported (Math) | `lib/math/nf`: Bnr (bnrstarkunit) | `Pari.bnrstarkunit` |
| `galoischardet` (`galoischardet`) | Ported (Math) | `lib/math/nf`: Galois (galoischardet) | `Pari.galoischardet` |
| `galoischarpoly` (`galoischarpoly`) | Ported (Math) | `lib/math/nf`: Galois (galoischarpoly) | `Pari.galoischarpoly` |
| `galoischartable` (`galoischartable`) | Ported (Math) | `lib/math/nf`: Galois (galoischartable) | `Pari.galoischartable` |
| `galoisconjclasses` (`galoisconjclasses`) | Ported (Math) | `lib/math/nf`: Galois (galoisconjclasses) | `Pari.galoisconjclasses` |
| `galoisexport` (`galoisexport`) | Ported (Math) | `lib/math/nf`: Galois (galoisexport) | `Pari.galoisexport` |
| `galoisfixedfield` (`galoisfixedfield`) | Ported (Math) | `lib/math/nf`: Galois (galoisfixedfield) | `Pari.galoisfixedfield` |
| `galoisgetgroup` (`galoisgetgroup`) | Ported (Math) | `lib/math/nf`: Galois (galoisgetgroup) | `Pari.galoisgetgroup` |
| `galoisgetname` (`galoisgetname`) | Ported (Math) | `lib/math/nf`: Galois (galoisgetname) | `Pari.galoisgetname` |
| `galoisgetpol` (`galoisgetpol`) | Ported (Math) | `lib/math/nf`: Galois (galoisgetpol) | `Pari.galoisgetpol` |
| `galoisidentify` (`galoisidentify`) | Ported (Math) | `lib/math/nf`: Galois (galoisidentify) | `Pari.galoisidentify` |
| `galoisinit` (`galoisinit`) | Ported (Math) | `lib/math/nf`: Galois (galoisinit) | `Pari.galoisinit` |
| `galoisisabelian` (`galoisisabelian`) | Ported (Math) | `lib/math/nf`: Galois (galoisisabelian) | `Pari.galoisisabelian` |
| `galoisisnormal` (`galoisisnormal`) | Ported (Math) | `lib/math/nf`: Galois (galoisisnormal) | `Pari.galoisisnormal` |
| `galoisorder` (`galoisorder`) | Ported (Math) | `lib/math/nf`: Galois (galoisorder) | `Pari.galoisorder` |
| `galoispermtopol` (`galoispermtopol`) | Ported (Math) | `lib/math/nf`: Galois (galoispermtopol) | `Pari.galoispermtopol` |
| `galoissplittinginit` (`galoissplittinginit`) | Ported (Math) | `lib/math/nf`: Galois (galoissplittinginit) | `Pari.galoissplittinginit` |
| `galoissubcyclo` (`galoissubcyclo`) | Ported (Math) | `lib/math/nf`: Galois (galoissubcyclo) | `Pari.galoissubcyclo` |
| `galoissubfields` (`galoissubfields`) | Ported (Math) | `lib/math/nf`: Galois (galoissubfields) | `Pari.galoissubfields` |
| `galoissubgroups` (`galoissubgroups`) | Ported (Math) | `lib/math/nf`: Galois (galoissubgroups) | `Pari.galoissubgroups` |
| `gcharalgebraic` (`gcharalgebraic`) | Ported (Math) | `lib/math/nf`: GChar (gcharalgebraic) | `Pari.gcharalgebraic` |
| `gcharconductor` (`gcharconductor`) | Ported (Math) | `lib/math/nf`: GChar (gcharconductor) | `Pari.gcharconductor` |
| `gcharduallog` (`gcharduallog`) | Ported (Math) | `lib/math/nf`: GChar (gcharduallog) | `Pari.gcharduallog` |
| `gchareval` (`gchareval`) | Ported (Math) | `lib/math/nf`: GChar (gchareval) | `Pari.gchareval` |
| `gcharidentify` (`gcharidentify`) | Ported (Math) | `lib/math/nf`: GChar (gcharidentify) | `Pari.gcharidentify` |
| `gcharinit` (`gcharinit`) | Ported (Math) | `lib/math/nf`: GChar (gcharinit) | `Pari.gcharinit` |
| `gcharisalgebraic` (`gcharisalgebraic`) | Ported (Math) | `lib/math/nf`: GChar (gcharisalgebraic) | `Pari.gcharisalgebraic` |
| `gcharlocal` (`gcharlocal`) | Ported (Math) | `lib/math/nf`: GChar (gcharlocal) | `Pari.gcharlocal` |
| `gcharlog` (`gcharlog`) | Ported (Math) | `lib/math/nf`: GChar (gcharlog) | `Pari.gcharlog` |
| `gcharnewprec` (`gcharnewprec`) | Ported (Math) | `lib/math/nf`: GChar (gcharnewprec) | `Pari.gcharnewprec` |
| `nfgrunwaldwang` (`nfgrunwaldwang`) | Ported (Math) | `lib/math/nf`: Bnr (nfgrunwaldwang) | `Pari.nfgrunwaldwang` |
| `nflist` (`nflist`) | Ported (Math) | `lib/math/nf`: NfTables (nflist) | `Pari.nflist` |
| `nfresolvent` (`nfresolvent`) | Ported (Math) | `lib/math/nf`: Galois (nfresolvent) | `Pari.nfresolvent` |
| `subcyclohminus` (`subcyclohminus`) | Ported (Math) | `lib/math/nf`: NfTables (subcyclohminus) | `Pari.subcyclohminus` |
| `subcycloiwasawa` (`subcycloiwasawa`) | Ported (Math) | `lib/math/nf`: NfTables (subcycloiwasawa) | `Pari.subcycloiwasawa` |
| `subcyclopclgp` (`subcyclopclgp`) | Ported (Math) | `lib/math/nf`: NfTables (subcyclopclgp) | `Pari.subcyclopclgp` |

#### Category `number_fields_relative` (45 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `nfdetint` (`nfdetint`) | Ported (Math) | `lib/math/nf`: Rnf (nfdetint) | `Pari.nfdetint` |
| `nfhnf` (`nfhnf`) | Ported (Math) | `lib/math/nf`: Rnf (nfhnf) | `Pari.nfhnf` |
| `nfhnfmod` (`nfhnfmod`) | Ported (Math) | `lib/math/nf`: Rnf (nfhnfmod) | `Pari.nfhnfmod` |
| `nfsnf` (`nfsnf`) | Ported (Math) | `lib/math/nf`: Rnf (nfsnf) | `Pari.nfsnf` |
| `rnfalgtobasis` (`rnfalgtobasis`) | Ported (Math) | `lib/math/nf`: Rnf (rnfalgtobasis) | `Pari.rnfalgtobasis` |
| `rnfbasis` (`rnfbasis`) | Ported (Math) | `lib/math/nf`: Rnf (rnfbasis) | `Pari.rnfbasis` |
| `rnfbasistoalg` (`rnfbasistoalg`) | Ported (Math) | `lib/math/nf`: Rnf (rnfbasistoalg) | `Pari.rnfbasistoalg` |
| `rnfcharpoly` (`rnfcharpoly`) | Ported (Math) | `lib/math/nf`: Rnf (rnfcharpoly) | `Pari.rnfcharpoly` |
| `rnfconductor` (`rnfconductor`) | Ported (Math) | `lib/math/nf`: Rnf (rnfconductor) | `Pari.rnfconductor` |
| `rnfdedekind` (`rnfdedekind`) | Ported (Math) | `lib/math/nf`: Rnf (rnfdedekind) | `Pari.rnfdedekind` |
| `rnfdet` (`rnfdet`) | Ported (Math) | `lib/math/nf`: Rnf (rnfdet) | `Pari.rnfdet` |
| `rnfdisc` (`rnfdisc`) | Ported (Math) | `lib/math/nf`: Rnf (rnfdisc) | `Pari.rnfdisc` |
| `rnfeltabstorel` (`rnfeltabstorel`) | Ported (Math) | `lib/math/nf`: Rnf (rnfeltabstorel) | `Pari.rnfeltabstorel` |
| `rnfeltdown` (`rnfeltdown`) | Ported (Math) | `lib/math/nf`: Rnf (rnfeltdown) | `Pari.rnfeltdown` |
| `rnfeltnorm` (`rnfeltnorm`) | Ported (Math) | `lib/math/nf`: Rnf (rnfeltnorm) | `Pari.rnfeltnorm` |
| `rnfeltreltoabs` (`rnfeltreltoabs`) | Ported (Math) | `lib/math/nf`: Rnf (rnfeltreltoabs) | `Pari.rnfeltreltoabs` |
| `rnfelttrace` (`rnfelttrace`) | Ported (Math) | `lib/math/nf`: Rnf (rnfelttrace) | `Pari.rnfelttrace` |
| `rnfeltup` (`rnfeltup`) | Ported (Math) | `lib/math/nf`: Rnf (rnfeltup) | `Pari.rnfeltup` |
| `rnfequation` (`rnfequation`) | Ported (Math) | `lib/math/nf`: Rnf (rnfequation) | `Pari.rnfequation` |
| `rnfhnfbasis` (`rnfhnfbasis`) | Ported (Math) | `lib/math/nf`: Rnf (rnfhnfbasis) | `Pari.rnfhnfbasis` |
| `rnfidealabstorel` (`rnfidealabstorel`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealabstorel) | `Pari.rnfidealabstorel` |
| `rnfidealdown` (`rnfidealdown`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealdown) | `Pari.rnfidealdown` |
| `rnfidealfactor` (`rnfidealfactor`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealfactor) | `Pari.rnfidealfactor` |
| `rnfidealhnf` (`rnfidealhnf`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealhnf) | `Pari.rnfidealhnf` |
| `rnfidealmul` (`rnfidealmul`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealmul) | `Pari.rnfidealmul` |
| `rnfidealnormabs` (`rnfidealnormabs`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealnormabs) | `Pari.rnfidealnormabs` |
| `rnfidealnormrel` (`rnfidealnormrel`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealnormrel) | `Pari.rnfidealnormrel` |
| `rnfidealprimedec` (`rnfidealprimedec`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealprimedec) | `Pari.rnfidealprimedec` |
| `rnfidealreltoabs` (`rnfidealreltoabs`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealreltoabs) | `Pari.rnfidealreltoabs` |
| `rnfidealtwoelt` (`rnfidealtwoelt`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealtwoelt) | `Pari.rnfidealtwoelt` |
| `rnfidealup` (`rnfidealup`) | Ported (Math) | `lib/math/nf`: Rnf (rnfidealup) | `Pari.rnfidealup` |
| `rnfinit` (`rnfinit`) | Ported (Math) | `lib/math/nf`: Rnf (rnfinit) | `Pari.rnfinit` |
| `rnfisabelian` (`rnfisabelian`) | Ported (Math) | `lib/math/nf`: Rnf (rnfisabelian) | `Pari.rnfisabelian` |
| `rnfisfree` (`rnfisfree`) | Ported (Math) | `lib/math/nf`: Rnf (rnfisfree) | `Pari.rnfisfree` |
| `rnfislocalcyclo` (`rnfislocalcyclo`) | Ported (Math) | `lib/math/nf`: Rnf (rnfislocalcyclo) | `Pari.rnfislocalcyclo` |
| `rnfisnorm` (`rnfisnorm`) | Ported (Math) | `lib/math/nf`: Rnf (rnfisnorm) | `Pari.rnfisnorm` |
| `rnfisnorminit` (`rnfisnorminit`) | Ported (Math) | `lib/math/nf`: Rnf (rnfisnorminit) | `Pari.rnfisnorminit` |
| `rnfkummer` (`rnfkummer`) | Ported (Math) | `lib/math/nf`: Rnf (rnfkummer) | `Pari.rnfkummer` |
| `rnflllgram` (`rnflllgram`) | Ported (Math) | `lib/math/nf`: Rnf (rnflllgram) | `Pari.rnflllgram` |
| `rnfnormgroup` (`rnfnormgroup`) | Ported (Math) | `lib/math/nf`: Rnf (rnfnormgroup) | `Pari.rnfnormgroup` |
| `rnfpolred` (`rnfpolred`) | Ported (Math) | `lib/math/nf`: Rnf (rnfpolred) | `Pari.rnfpolred` |
| `rnfpolredabs` (`rnfpolredabs`) | Ported (Math) | `lib/math/nf`: Rnf (rnfpolredabs) | `Pari.rnfpolredabs` |
| `rnfpolredbest` (`rnfpolredbest`) | Ported (Math) | `lib/math/nf`: Rnf (rnfpolredbest) | `Pari.rnfpolredbest` |
| `rnfpseudobasis` (`rnfpseudobasis`) | Ported (Math) | `lib/math/nf`: Rnf (rnfpseudobasis) | `Pari.rnfpseudobasis` |
| `rnfsteinitz` (`rnfsteinitz`) | Ported (Math) | `lib/math/nf`: Rnf (rnfsteinitz) | `Pari.rnfsteinitz` |

#### Category `number_theoretical` (67 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `addprimes` (`addprimes`) | Ported (Math) | `lib/math/nt`: FactorInt (addprimes) | `Pari.addprimes` |
| `bigomega` (`bigomega`) | Ported (Math) | `lib/math/nt`: ArithFn (bigomega) | `Pari.bigomega` |
| `core` (`core`) | Ported (Math) | `lib/math/nt`: ArithFn (core) | `Pari.core` |
| `coredisc` (`coredisc`) | Ported (Math) | `lib/math/nt`: ArithFn (coredisc) | `Pari.coredisc` |
| `dirdiv` (`dirdiv`) | Ported (Math) | `lib/math/nt`: ArithFn (dirdiv) | `Pari.dirdiv` |
| `direuler` (`direuler`) | Ported (Math) | `lib/math/nt`: ArithFn (direuler) | `Pari.direuler` |
| `dirmul` (`dirmul`) | Ported (Math) | `lib/math/nt`: ArithFn (dirmul) | `Pari.dirmul` |
| `dirpowerssum` (`dirpowerssum`) | Ported (Math) | `lib/math/nt`: ArithFn (dirpowerssum) | `Pari.dirpowerssum` |
| `divisors` (`divisors`) | Ported (Math) | `lib/math/nt`: FactorInt (divisors) | `Pari.divisors` |
| `divisorslenstra` (`divisorslenstra`) | Ported (Math) | `lib/math/nt`: FactorInt (divisorslenstra) | `Pari.divisorslenstra` |
| `eulerphi` (`eulerphi`) | Ported (Math) | `lib/math/nt`: ArithFn (eulerphi) | `Pari.eulerphi` |
| `factor` (`factor`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factor) | `Pari.factor` |
| `factorback` (`factorback`) | Ported (Math) | `lib/math/nt`: FactorInt (factorback) | `Pari.factorback` |
| `factorcantor` (`factorcantor`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factorcantor) | `Pari.factorcantor` |
| `factorff` (`factorff`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factorff) | `Pari.factorff` |
| `factorial` (`factorial`) | Ported (Math) | `lib/math/nt`: Comb.factorial | `Pari.factorial` |
| `factorint` (`factorint`) | Ported (Math) | `lib/math/nt`: FactorInt (factorint) | `Pari.factorint` |
| `factormod` (`factormod`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factormod) | `Pari.factormod` |
| `factormodDDF` (`factormodDDF`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factormodDDF) | `Pari.factormodDDF` |
| `factormodSQF` (`factormodSQF`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factormodSQF) | `Pari.factormodSQF` |
| `factormodcyclo` (`factormodcyclo`) | Ported (Math) | `lib/math/poly`: PolyCtx / PolyFactor (factormodcyclo) | `Pari.factormodcyclo` |
| `ffcompomap` (`ffcompomap`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffcompomap) | `Pari.ffcompomap` |
| `ffembed` (`ffembed`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffembed) | `Pari.ffembed` |
| `ffextend` (`ffextend`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffextend) | `Pari.ffextend` |
| `fffrobenius` (`fffrobenius`) | Ported (Math) | `lib/math/algebra`: FiniteField (fffrobenius) | `Pari.fffrobenius` |
| `ffgen` (`ffgen`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffgen) | `Pari.ffgen` |
| `ffinit` (`ffinit`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffinit) | `Pari.ffinit` |
| `ffinvmap` (`ffinvmap`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffinvmap) | `Pari.ffinvmap` |
| `fflog` (`fflog`) | Ported (Math) | `lib/math/algebra`: FiniteField (fflog) | `Pari.fflog` |
| `ffmap` (`ffmap`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffmap) | `Pari.ffmap` |
| `ffmaprel` (`ffmaprel`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffmaprel) | `Pari.ffmaprel` |
| `ffnbirred` (`ffnbirred`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffnbirred) | `Pari.ffnbirred` |
| `fforder` (`fforder`) | Ported (Math) | `lib/math/algebra`: FiniteField (fforder) | `Pari.fforder` |
| `ffprimroot` (`ffprimroot`) | Ported (Math) | `lib/math/algebra`: FiniteField (ffprimroot) | `Pari.ffprimroot` |
| `hilbert` (`hilbert`) | Ported (Math) | `lib/math/nt`: ArithFn (hilbert) | `Pari.hilbert` |
| `isfundamental` (`isfundamental`) | Ported (Math) | `lib/math/nt`: ArithFn (isfundamental) | `Pari.isfundamental` |
| `ispolygonal` (`ispolygonal`) | Ported (Math) | `lib/math/algebra`: MathBits (ispolygonal) | `Pari.ispolygonal` |
| `ispower` (`ispower`) | Ported (Math) | `lib/math/algebra`: MathBits (ispower) | `Pari.ispower` |
| `ispowerful` (`ispowerful`) | Ported (Math) | `lib/math/nt`: ArithFn (ispowerful) | `Pari.ispowerful` |
| `isprime` (`isprime`) | Ported (Math) | `lib/math/nt`: Prime (isprime) | `Pari.isprime` |
| `isprimepower` (`isprimepower`) | Ported (Math) | `lib/math/nt`: Prime (isprimepower) | `Pari.isprimepower` |
| `ispseudoprime` (`ispseudoprime`) | Ported (Math) | `lib/math/nt`: Prime (ispseudoprime) | `Pari.ispseudoprime` |
| `ispseudoprimepower` (`ispseudoprimepower`) | Ported (Math) | `lib/math/nt`: Prime (ispseudoprimepower) | `Pari.ispseudoprimepower` |
| `issquare` (`issquare`) | Ported (Math) | `lib/math/algebra`: MathBits (issquare) | `Pari.issquare` |
| `issquarefree` (`issquarefree`) | Ported (Math) | `lib/math/nt`: ArithFn (issquarefree) | `Pari.issquarefree` |
| `istotient` (`istotient`) | Ported (Math) | `lib/math/nt`: ArithFn (istotient) | `Pari.istotient` |
| `logint` (`logint`) | Ported (Math) | `lib/math/algebra`: MathBits (logint) | `Pari.logint` |
| `moebius` (`moebius`) | Ported (Math) | `lib/math/nt`: ArithFn (moebius) | `Pari.moebius` |
| `nextprime` (`nextprime`) | Ported (Math) | `lib/math/nt`: Prime (nextprime) | `Pari.nextprime` |
| `numdiv` (`numdiv`) | Ported (Math) | `lib/math/nt`: ArithFn (numdiv) | `Pari.numdiv` |
| `omega` (`omega`) | Ported (Math) | `lib/math/nt`: ArithFn (omega) | `Pari.omega` |
| `precprime` (`precprime`) | Ported (Math) | `lib/math/nt`: Prime (precprime) | `Pari.precprime` |
| `prime` (`prime`) | Ported (Math) | `lib/math/nt`: Prime (prime) | `Pari.prime` |
| `primecert` (`primecert`) | Ported (Math) | `lib/math/nt`: Prime (primecert) | `Pari.primecert` |
| `primecertexport` (`primecertexport`) | Ported (Math) | `lib/math/nt`: Prime (primecertexport) | `Pari.primecertexport` |
| `primecertisvalid` (`primecertisvalid`) | Ported (Math) | `lib/math/nt`: Prime (primecertisvalid) | `Pari.primecertisvalid` |
| `primeisregular` (`primeisregular`) | Ported (Math) | `lib/math/nt`: Prime (primeisregular) | `Pari.primeisregular` |
| `primepi` (`primepi`) | Ported (Math) | `lib/math/nt`: Prime (primepi) | `Pari.primepi` |
| `primes` (`primes`) | Ported (Math) | `lib/math/nt`: Prime (primes) | `Pari.primes` |
| `ramanujantau` (`ramanujantau`) | Ported (Math) | `lib/math/nt`: ArithFn (ramanujantau) | `Pari.ramanujantau` |
| `randomprime` (`randomprime`) | Ported (Math) | `lib/math/nt`: Prime (randomprime) | `Pari.randomprime` |
| `removeprimes` (`removeprimes`) | Ported (Math) | `lib/math/nt`: FactorInt (removeprimes) | `Pari.removeprimes` |
| `sigma` (`sigma`) | Ported (Math) | `lib/math/nt`: ArithFn (sigma) | `Pari.sigma` |
| `sqrtint` (`sqrtint`) | Ported (Math) | `lib/math/algebra`: MathBits (sqrtint) | `Pari.sqrtint` |
| `sqrtnint` (`sqrtnint`) | Ported (Math) | `lib/math/algebra`: MathBits (sqrtnint) | `Pari.sqrtnint` |
| `sumdedekind` (`sumdedekind`) | Ported (Math) | `lib/math/nt`: ArithFn (sumdedekind) | `Pari.sumdedekind` |
| `sumdigits` (`sumdigits`) | Ported (Math) | `lib/math/algebra`: MathBits (sumdigits) | `Pari.sumdigits` |

#### Category `operators` (22 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `bestappr` (`bestappr`) | Ported (Math) | `lib/math/poly`: PolyFactor (bestappr) | `Pari.bestappr` |
| `bestapprPade` (`bestapprPade`) | Ported (Math) | `lib/math/poly`: PolyFactor (bestapprPade) | `Pari.bestapprPade` |
| `bestapprnf` (`bestapprnf`) | Ported (Math) | `lib/math/nf`: Nf.bestApprNf | `Pari.bestapprnf` |
| `bezout` (`bezout`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (bezout) | `Pari.bezout` |
| `chinese` (`chinese`) | Ported (Math) | `lib/math/algebra`: Zn.chinese | `Pari.chinese` |
| `cmp` (`cmp`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (cmp) | `Pari.cmp` |
| `content` (`content`) | Ported (Math) | `lib/math/poly`: IntPoly.content | `Pari.content` |
| `contfrac` (`contfrac`) | Ported (Math) | `lib/math/poly`: PolyFactor (contfrac) | `Pari.contfrac` |
| `contfracpnqn` (`contfracpnqn`) | Ported (Math) | `lib/math/poly`: PolyFactor (contfracpnqn) | `Pari.contfracpnqn` |
| `divrem` (`divrem`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (divrem) | `Pari.divrem` |
| `gcd` (`gcd`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (gcd) | `Pari.gcd` |
| `gcdext` (`gcdext`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (gcdext) | `Pari.gcdext` |
| `halfgcd` (`halfgcd`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (halfgcd) | `Pari.halfgcd` |
| `lcm` (`lcm`) | Ported (Math) | `lib/math/nt + lib/math/poly`: FactorInt / IntPoly / RatPoly (lcm) | `Pari.lcm` |
| `lex` (`lex`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (lex) | `Pari.lex` |
| `max` (`max`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (max) | `Pari.max` |
| `min` (`min`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (min) | `Pari.min` |
| `shift` (`shift`) | Ported (Math) | `lib/math/algebra`: MathBits (shift) | `Pari.shift` |
| `shiftmul` (`shiftmul`) | Ported (Math) | `lib/math/algebra`: MathBits (shiftmul) | `Pari.shiftmul` |
| `sign` (`sign`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (sign) | `Pari.sign` |
| `vecmax` (`vecmax`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (vecmax) | `Pari.vecmax` |
| `vecmin` (`vecmin`) | Ported (Math) | `lib/math/algebra`: MathAlg / RingCtx (vecmin) | `Pari.vecmin` |

#### Category `polynomials` (65 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `O(_^_)` (`O`) | Ported (Math) | `lib/math/poly`: PowerSeries (O) | `Pari.O` |
| `bezoutres` (`bezoutres`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (bezoutres) | `Pari.bezoutres` |
| `deriv` (`deriv`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (deriv) | `Pari.deriv` |
| `derivn` (`derivn`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (derivn) | `Pari.derivn` |
| `diffop` (`diffop`) | Ported (Math) | `lib/math/poly`: MPoly (diffop) | `Pari.diffop` |
| `eval` (`eval`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (eval) | `Pari.eval` |
| `factorpadic` (`factorpadic`) | Ported (Math) | `lib/math/padic`: PadicPoly (factorpadic) | `Pari.factorpadic` |
| `fft` (`fft`) | Ported (Math) | `lib/math/poly`: PolyCtx (fft) | `Pari.fft` |
| `fftinv` (`fftinv`) | Ported (Math) | `lib/math/poly`: PolyCtx (fftinv) | `Pari.fftinv` |
| `intformal` (`intformal`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (intformal) | `Pari.intformal` |
| `padicappr` (`padicappr`) | Ported (Math) | `lib/math/padic`: PadicPoly (padicappr) | `Pari.padicappr` |
| `padicfields` (`padicfields`) | Ported (Math) | `lib/math/padic`: PadicPoly (padicfields) | `Pari.padicfields` |
| `polchebyshev` (`polchebyshev`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polchebyshev) | `Pari.polchebyshev` |
| `polclass` (`polclass`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polclass) | `Pari.polclass` |
| `polcoef` (`polcoef`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polcoef) | `Pari.polcoef` |
| `polcoeff` (`polcoeff`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polcoeff) | `Pari.polcoeff` |
| `polcyclo` (`polcyclo`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polcyclo) | `Pari.polcyclo` |
| `polcyclofactors` (`polcyclofactors`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polcyclofactors) | `Pari.polcyclofactors` |
| `poldegree` (`poldegree`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (poldegree) | `Pari.poldegree` |
| `poldisc` (`poldisc`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (poldisc) | `Pari.poldisc` |
| `poldiscfactors` (`poldiscfactors`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (poldiscfactors) | `Pari.poldiscfactors` |
| `poldiscreduced` (`poldiscreduced`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (poldiscreduced) | `Pari.poldiscreduced` |
| `polfromroots` (`polfromroots`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polfromroots) | `Pari.polfromroots` |
| `polgraeffe` (`polgraeffe`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polgraeffe) | `Pari.polgraeffe` |
| `polhensellift` (`polhensellift`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polhensellift) | `Pari.polhensellift` |
| `polhermite` (`polhermite`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polhermite) | `Pari.polhermite` |
| `polinterpolate` (`polinterpolate`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polinterpolate) | `Pari.polinterpolate` |
| `polisclass` (`polisclass`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polisclass) | `Pari.polisclass` |
| `poliscyclo` (`poliscyclo`) | Ported (Math) | `lib/math/poly`: SpecialPoly (poliscyclo) | `Pari.poliscyclo` |
| `poliscycloprod` (`poliscycloprod`) | Ported (Math) | `lib/math/poly`: SpecialPoly (poliscycloprod) | `Pari.poliscycloprod` |
| `polisirreducible` (`polisirreducible`) | Ported (Math) | `lib/math/poly`: PolyFactor (polisirreducible) | `Pari.polisirreducible` |
| `pollaguerre` (`pollaguerre`) | Ported (Math) | `lib/math/poly`: SpecialPoly (pollaguerre) | `Pari.pollaguerre` |
| `pollead` (`pollead`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (pollead) | `Pari.pollead` |
| `pollegendre` (`pollegendre`) | Ported (Math) | `lib/math/poly`: SpecialPoly (pollegendre) | `Pari.pollegendre` |
| `polmodular` (`polmodular`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polmodular) | `Pari.polmodular` |
| `polrecip` (`polrecip`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polrecip) | `Pari.polrecip` |
| `polresultant` (`polresultant`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polresultant) | `Pari.polresultant` |
| `polresultantext` (`polresultantext`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polresultantext) | `Pari.polresultantext` |
| `polroots` (`polroots`) | Ported (Math) | `lib/math/poly`: PolyFactor (polroots) | `Pari.polroots` |
| `polrootsbound` (`polrootsbound`) | Ported (Math) | `lib/math/poly`: PolyFactor (polrootsbound) | `Pari.polrootsbound` |
| `polrootsff` (`polrootsff`) | Ported (Math) | `lib/math/poly`: PolyCtx (polrootsff) | `Pari.polrootsff` |
| `polrootsmod` (`polrootsmod`) | Ported (Math) | `lib/math/poly`: PolyCtx (polrootsmod) | `Pari.polrootsmod` |
| `polrootspadic` (`polrootspadic`) | Ported (Math) | `lib/math/padic`: PadicPoly (polrootspadic) | `Pari.polrootspadic` |
| `polrootsreal` (`polrootsreal`) | Ported (Math) | `lib/math/poly`: PolyFactor (polrootsreal) | `Pari.polrootsreal` |
| `polsturm` (`polsturm`) | Ported (Math) | `lib/math/poly`: PolyFactor (polsturm) | `Pari.polsturm` |
| `polsubcyclo` (`polsubcyclo`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polsubcyclo) | `Pari.polsubcyclo` |
| `polsubcyclofast` (`polsubcyclofast`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polsubcyclofast) | `Pari.polsubcyclofast` |
| `polsylvestermatrix` (`polsylvestermatrix`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polsylvestermatrix) | `Pari.polsylvestermatrix` |
| `polsym` (`polsym`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (polsym) | `Pari.polsym` |
| `poltchebi` (`poltchebi`) | Ported (Math) | `lib/math/poly`: SpecialPoly (poltchebi) | `Pari.poltchebi` |
| `polteichmuller` (`polteichmuller`) | Ported (Math) | `lib/math/padic`: PadicPoly (polteichmuller) | `Pari.polteichmuller` |
| `poltomonic` (`poltomonic`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (poltomonic) | `Pari.poltomonic` |
| `polzagier` (`polzagier`) | Ported (Math) | `lib/math/poly`: SpecialPoly (polzagier) | `Pari.polzagier` |
| `seralgdep` (`seralgdep`) | Ported (Math) | `lib/math/poly`: PowerSeries (seralgdep) | `Pari.seralgdep` |
| `serconvol` (`serconvol`) | Ported (Math) | `lib/math/poly`: PowerSeries (serconvol) | `Pari.serconvol` |
| `serdiffdep` (`serdiffdep`) | Ported (Math) | `lib/math/poly`: PowerSeries (serdiffdep) | `Pari.serdiffdep` |
| `serlaplace` (`serlaplace`) | Ported (Math) | `lib/math/poly`: PowerSeries (serlaplace) | `Pari.serlaplace` |
| `serreverse` (`serreverse`) | Ported (Math) | `lib/math/poly`: PowerSeries (serreverse) | `Pari.serreverse` |
| `subst` (`subst`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (subst) | `Pari.subst` |
| `substpol` (`substpol`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (substpol) | `Pari.substpol` |
| `substvec` (`substvec`) | Ported (Math) | `lib/math/poly`: MPoly (substvec) | `Pari.substvec` |
| `sumformal` (`sumformal`) | Ported (Math) | `lib/math/poly`: IntPoly / RatPoly / PolyCtx (sumformal) | `Pari.sumformal` |
| `taylor` (`taylor`) | Ported (Math) | `lib/math/poly`: PowerSeries (taylor) | `Pari.taylor` |
| `thue` (`thue`) | Ported (Math) | `lib/math/nf`: Thue (thue) | `Pari.thue` |
| `thueinit` (`thueinit`) | Ported (Math) | `lib/math/nf`: Thue (thueinit) | `Pari.thueinit` |

#### Category `programming` (129 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `_eval_mnemonic` (`_eval_mnemonic`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `addhelp` (`addhelp`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `alarm` (`alarm`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `alias` (`alias`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `allocatemem` (`allocatemem`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `apply` (`apply`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `arity` (`arity`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `break` (`break`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `breakpoint` (`breakpoint`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `call` (`call`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `dbg_down` (`dbg_down`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `dbg_err` (`dbg_err`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `dbg_up` (`dbg_up`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `dbg_x` (`dbg_x`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `default` (`default`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `errname` (`errname`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_err_primes` (`error`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `export` (`export`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `exportall` (`exportall`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `extern` (`extern`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `externstr` (`externstr`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fileclose` (`fileclose`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fileextern` (`fileextern`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fileflush` (`fileflush`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fileopen` (`fileopen`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fileread` (`fileread`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `filereadstr` (`filereadstr`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `filewrite` (`filewrite`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `filewrite1` (`filewrite1`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fingerprint` (`fingerprint`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `fold` (`fold`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `for` (`for`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_forcomposite_init` (`forcomposite`) | Ported (Math) | `lib/math/nt`: MathIter.forcomposite | `Pari.forcomposite` |
| `fordiv` (`fordiv`) | Ported (Math) | `lib/math/nt`: MathIter.fordiv | `Pari.fordiv` |
| `fordivfactored` (`fordivfactored`) | Ported (Math) | `lib/math/nt`: MathIter.fordivfactored | `Pari.fordivfactored` |
| `foreach` (`foreach`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `forell` (`forell`) | Ported (Math) | `lib/math/curve`: EllDb.forEll | `Pari.forell` |
| `forfactored` (`forfactored`) | Ported (Math) | `lib/math/nt`: MathIter.forfactored | `Pari.forfactored` |
| `_forpart_init` (`forpart`) | Ported (Math) | `lib/math/nt`: MathIter.forpart | `Pari.forpart` |
| `_forperm_init` (`forperm`) | Ported (Math) | `lib/math/nt`: MathIter.forperm | `Pari.forperm` |
| `_diffptr` (`forprime`) | Ported (Math) | `lib/math/nt`: MathIter.forprime | `Pari.forprime` |
| `_forprimestep_init` (`forprimestep`) | Ported (Math) | `lib/math/nt`: MathIter.forprimestep | `Pari.forprimestep` |
| `forsquarefree` (`forsquarefree`) | Ported (Math) | `lib/math/nt`: MathIter.forsquarefree | `Pari.forsquarefree` |
| `forstep` (`forstep`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `forsubgroup` (`forsubgroup`) | Ported (Math) | `lib/math/nt`: MathIter.forsubgroup | `Pari.forsubgroup` |
| `_forsubset_init` (`forsubset`) | Ported (Math) | `lib/math/nt`: MathIter.forsubset | `Pari.forsubset` |
| `_forvec_init` (`forvec`) | Ported (Math) | `lib/math/nt`: MathIter.forvec | `Pari.forvec` |
| `getabstime` (`getabstime`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getcache` (`getcache`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getenv` (`getenv`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getheap` (`getheap`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getlocalbitprec` (`getlocalbitprec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getlocalprec` (`getlocalprec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getrand` (`getrand`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getstack` (`getstack`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `gettime` (`gettime`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `getwalltime` (`getwalltime`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `global` (`global`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `if` (`if`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_iferr_CATCH` (`iferr`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `inline` (`inline`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `input` (`input`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `install` (`install`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `kill` (`kill`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `listinsert` (`listinsert`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `listpop` (`listpop`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `listput` (`listput`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `listsort` (`listsort`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `local` (`local`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `localbitprec` (`localbitprec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `localprec` (`localprec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `mapapply` (`mapapply`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `mapdelete` (`mapdelete`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `mapget` (`mapget`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `mapisdefined` (`mapisdefined`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `mapput` (`mapput`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `my` (`my`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `next` (`next`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parapply` (`parapply`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `pareval` (`pareval`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parfor_init` (`parfor`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parforeach_init` (`parforeach`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parforprime_init` (`parforprime`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parforprimestep_init` (`parforprimestep`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parforstep_init` (`parforstep`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `_parforvec_init` (`parforvec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parmatrix` (`parmatrix`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parploth` (`parploth`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parplothexport` (`parplothexport`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parselect` (`parselect`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parsum` (`parsum`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `parvector` (`parvector`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `print` (`print`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `print1` (`print1`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `printf` (`printf`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `printp` (`printp`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `printsep` (`printsep`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `printsep1` (`printsep1`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `printtex` (`printtex`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `quit` (`quit`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `read` (`read`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `readstr` (`readstr`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `readvec` (`readvec`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `return` (`return`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `select` (`select`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `self` (`self`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `setdebug` (`setdebug`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `setrand` (`setrand`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strchr` (`strchr`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strexpand` (`strexpand`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strjoin` (`strjoin`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strprintf` (`strprintf`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strsplit` (`strsplit`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strtex` (`strtex`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `strtime` (`strtime`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `system` (`system`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `type` (`type`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `unexport` (`unexport`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `unexportall` (`unexportall`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `uninline` (`uninline`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `until` (`until`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `version` (`version`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `warning` (`warning`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `whatnow` (`whatnow`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `while` (`while`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `write` (`write`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `write1` (`write1`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `writebin` (`writebin`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |
| `writetex` (`writetex`) | Excluded (GP) | N/A (GP scripting/I/O/REPL/parallel builtin; native SML / Basis) | -- |

#### Category `quadratic` (23 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `qfbclassno` (`qfbclassno`) | Ported (Math) | `lib/math/nt`: Qfb (qfbclassno) | `Pari.qfbclassno` |
| `qfbcomp` (`qfbcomp`) | Ported (Math) | `lib/math/nt`: Qfb (qfbcomp) | `Pari.qfbcomp` |
| `qfbcompraw` (`qfbcompraw`) | Ported (Math) | `lib/math/nt`: Qfb (qfbcompraw) | `Pari.qfbcompraw` |
| `qfbcornacchia` (`qfbcornacchia`) | Ported (Math) | `lib/math/nt`: Qfb (qfbcornacchia) | `Pari.qfbcornacchia` |
| `qfbhclassno` (`qfbhclassno`) | Ported (Math) | `lib/math/nt`: Qfb (qfbhclassno) | `Pari.qfbhclassno` |
| `qfbnucomp` (`qfbnucomp`) | Ported (Math) | `lib/math/nt`: Qfb (qfbnucomp) | `Pari.qfbnucomp` |
| `qfbnupow` (`qfbnupow`) | Ported (Math) | `lib/math/nt`: Qfb (qfbnupow) | `Pari.qfbnupow` |
| `qfbpow` (`qfbpow`) | Ported (Math) | `lib/math/nt`: Qfb (qfbpow) | `Pari.qfbpow` |
| `qfbpowraw` (`qfbpowraw`) | Ported (Math) | `lib/math/nt`: Qfb (qfbpowraw) | `Pari.qfbpowraw` |
| `qfbprimeform` (`qfbprimeform`) | Ported (Math) | `lib/math/nt`: Qfb (qfbprimeform) | `Pari.qfbprimeform` |
| `qfbred` (`qfbred`) | Ported (Math) | `lib/math/nt`: Qfb (qfbred) | `Pari.qfbred` |
| `qfbredsl2` (`qfbredsl2`) | Ported (Math) | `lib/math/nt`: Qfb (qfbredsl2) | `Pari.qfbredsl2` |
| `qfbsolve` (`qfbsolve`) | Ported (Math) | `lib/math/nt`: Qfb (qfbsolve) | `Pari.qfbsolve` |
| `quadclassunit` (`quadclassunit`) | Ported (Math) | `lib/math/nf`: QuadField (quadclassunit) | `Pari.quadclassunit` |
| `quaddisc` (`quaddisc`) | Ported (Math) | `lib/math/nf`: QuadField (quaddisc) | `Pari.quaddisc` |
| `quadgen` (`quadgen`) | Ported (Math) | `lib/math/nf`: QuadField (quadgen) | `Pari.quadgen` |
| `quadhilbert` (`quadhilbert`) | Ported (Math) | `lib/math/nf`: QuadField (quadhilbert) | `Pari.quadhilbert` |
| `quadpoly` (`quadpoly`) | Ported (Math) | `lib/math/nf`: QuadField (quadpoly) | `Pari.quadpoly` |
| `quadray` (`quadray`) | Ported (Math) | `lib/math/nf`: QuadField (quadray) | `Pari.quadray` |
| `quadregulator` (`quadregulator`) | Ported (Math) | `lib/math/nf`: QuadField (quadregulator) | `Pari.quadregulator` |
| `quadunit` (`quadunit`) | Ported (Math) | `lib/math/nf`: QuadField (quadunit) | `Pari.quadunit` |
| `quadunitindex` (`quadunitindex`) | Ported (Math) | `lib/math/nf`: QuadField (quadunitindex) | `Pari.quadunitindex` |
| `quadunitnorm` (`quadunitnorm`) | Ported (Math) | `lib/math/nf`: QuadField (quadunitnorm) | `Pari.quadunitnorm` |

#### Category `sums` (39 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `asympnum` (`asympnum`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (asympnum) | `Pari.asympnum` |
| `asympnumraw` (`asympnumraw`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (asympnumraw) | `Pari.asympnumraw` |
| `contfraceval` (`contfraceval`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (contfraceval) | `Pari.contfraceval` |
| `contfracinit` (`contfracinit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (contfracinit) | `Pari.contfracinit` |
| `derivnum` (`derivnum`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (derivnum) | `Pari.derivnum` |
| `intcirc` (`intcirc`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intcirc) | `Pari.intcirc` |
| `intfuncinit` (`intfuncinit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intfuncinit) | `Pari.intfuncinit` |
| `intnum` (`intnum`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnum) | `Pari.intnum` |
| `intnumgauss` (`intnumgauss`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnumgauss) | `Pari.intnumgauss` |
| `intnumgaussinit` (`intnumgaussinit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnumgaussinit) | `Pari.intnumgaussinit` |
| `intnuminit` (`intnuminit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnuminit) | `Pari.intnuminit` |
| `intnumosc` (`intnumosc`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnumosc) | `Pari.intnumosc` |
| `intnumromb` (`intnumromb`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (intnumromb) | `Pari.intnumromb` |
| `laurentseries` (`laurentseries`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (laurentseries) | `Pari.laurentseries` |
| `limitnum` (`limitnum`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (limitnum) | `Pari.limitnum` |
| `prod` (`prod`) | Ported (Math) | `lib/math/algebra`: RingCtx (prod) | `Pari.prod` |
| `prodeuler` (`prodeuler`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (prodeuler) | `Pari.prodeuler` |
| `prodeulerrat` (`prodeulerrat`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (prodeulerrat) | `Pari.prodeulerrat` |
| `prodinf` (`prodinf`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (prodinf) | `Pari.prodinf` |
| `prodnumrat` (`prodnumrat`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (prodnumrat) | `Pari.prodnumrat` |
| `solve` (`solve`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (solve) | `Pari.solve` |
| `solvestep` (`solvestep`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (solvestep) | `Pari.solvestep` |
| `sum` (`sum`) | Ported (Math) | `lib/math/algebra`: RingCtx (sum) | `Pari.sum` |
| `sumalt` (`sumalt`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumalt) | `Pari.sumalt` |
| `sumdiv` (`sumdiv`) | Ported (Math) | `lib/math/nt`: ArithFn (sumdiv) | `Pari.sumdiv` |
| `sumdivmult` (`sumdivmult`) | Ported (Math) | `lib/math/nt`: ArithFn (sumdivmult) | `Pari.sumdivmult` |
| `sumeulerrat` (`sumeulerrat`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumeulerrat) | `Pari.sumeulerrat` |
| `suminf` (`suminf`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (suminf) | `Pari.suminf` |
| `sumnum` (`sumnum`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnum) | `Pari.sumnum` |
| `sumnumap` (`sumnumap`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumap) | `Pari.sumnumap` |
| `sumnumapinit` (`sumnumapinit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumapinit) | `Pari.sumnumapinit` |
| `sumnuminit` (`sumnuminit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnuminit) | `Pari.sumnuminit` |
| `sumnumlagrange` (`sumnumlagrange`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumlagrange) | `Pari.sumnumlagrange` |
| `sumnumlagrangeinit` (`sumnumlagrangeinit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumlagrangeinit) | `Pari.sumnumlagrangeinit` |
| `sumnummonien` (`sumnummonien`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnummonien) | `Pari.sumnummonien` |
| `sumnummonieninit` (`sumnummonieninit`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnummonieninit) | `Pari.sumnummonieninit` |
| `sumnumrat` (`sumnumrat`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumrat) | `Pari.sumnumrat` |
| `sumnumsidi` (`sumnumsidi`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumnumsidi) | `Pari.sumnumsidi` |
| `sumpos` (`sumpos`) | Ported (Math) | `lib/math/realinf`: BallAnalysis (sumpos) | `Pari.sumpos` |

#### Category `symbolic_operators` (45 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `_+_` (`add`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_+=_` (`adde`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_&&_` (`and`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_(_)` (`call`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_[_,_]` (`coeff`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `[_|_<-_,_;_]` (`compr`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `__` (`concat`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_'_` (`deriv`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_/_` (`div`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_/=_` (`dive`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_\_` (`divent`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_\=_` (`divente`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_\/_` (`divround`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_\/=_` (`divrounde`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_==_` (`eq`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_!` (`fact`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_>=_` (`ge`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_>_` (`gt`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `%` (`hist`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_===_` (`id`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_<=_` (`le`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_<_` (`lt`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_--` (`mm`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_%_` (`mod`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_%=_` (`mode`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_*_` (`mul`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_*=_` (`mule`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_!=_` (`ne`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `-_` (`neg`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `!_` (`not`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_||_` (`or`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `+_` (`pl`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `#_` (`pound`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_^_` (`pow`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_++` (`pp`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_#` (`prim`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `[_.._]` (`range`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_<<_` (`shiftl`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_<<=_` (`shiftle`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_>>_` (`shiftr`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_>>=_` (`shiftre`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_[_.._]` (`slice`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_-_` (`sub`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_-=_` (`sube`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |
| `_~` (`trans`) | Excluded (GP) | N/A (GP syntax operator; native SML operators / RingCtx) | -- |

#### Category `transcendental` (75 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `Catalan` (`Catalan`) | Ported (Math) | `lib/math/realinf`: RealConst (Catalan) | `Pari.Catalan` |
| `Euler` (`Euler`) | Ported (Math) | `lib/math/realinf`: RealConst (Euler) | `Pari.Euler` |
| `I` (`I`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (I) | `Pari.I` |
| `Pi` (`Pi`) | Ported (Math) | `lib/math/realinf`: RealConst (Pi) | `Pari.Pi` |
| `abs` (`abs`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (abs) | `Pari.abs` |
| `acos` (`acos`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (acos) | `Pari.acos` |
| `acosh` (`acosh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (acosh) | `Pari.acosh` |
| `agm` (`agm`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (agm) | `Pari.agm` |
| `airy` (`airy`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (airy) | `Pari.airy` |
| `arg` (`arg`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (arg) | `Pari.arg` |
| `asin` (`asin`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (asin) | `Pari.asin` |
| `asinh` (`asinh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (asinh) | `Pari.asinh` |
| `atan` (`atan`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (atan) | `Pari.atan` |
| `atanh` (`atanh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (atanh) | `Pari.atanh` |
| `besselh1` (`besselh1`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besselh1) | `Pari.besselh1` |
| `besselh2` (`besselh2`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besselh2) | `Pari.besselh2` |
| `besseli` (`besseli`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besseli) | `Pari.besseli` |
| `besselj` (`besselj`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besselj) | `Pari.besselj` |
| `besseljh` (`besseljh`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besseljh) | `Pari.besseljh` |
| `besseljzero` (`besseljzero`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besseljzero) | `Pari.besseljzero` |
| `besselk` (`besselk`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besselk) | `Pari.besselk` |
| `besseln` (`besseln`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besseln) | `Pari.besseln` |
| `bessely` (`bessely`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (bessely) | `Pari.bessely` |
| `besselyzero` (`besselyzero`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (besselyzero) | `Pari.besselyzero` |
| `cos` (`cos`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (cos) | `Pari.cos` |
| `cosh` (`cosh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (cosh) | `Pari.cosh` |
| `cotan` (`cotan`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (cotan) | `Pari.cotan` |
| `cotanh` (`cotanh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (cotanh) | `Pari.cotanh` |
| `dilog` (`dilog`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (dilog) | `Pari.dilog` |
| `eint1` (`eint1`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (eint1) | `Pari.eint1` |
| `ellE` (`ellE`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (ellE) | `Pari.ellE` |
| `ellK` (`ellK`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (ellK) | `Pari.ellK` |
| `elljacobi` (`elljacobi`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (elljacobi) | `Pari.elljacobi` |
| `erfc` (`erfc`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (erfc) | `Pari.erfc` |
| `eta` (`eta`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (eta) | `Pari.eta` |
| `exp` (`exp`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (exp) | `Pari.exp` |
| `expm1` (`expm1`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (expm1) | `Pari.expm1` |
| `gamma` (`gamma`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (gamma) | `Pari.gamma` |
| `gammah` (`gammah`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (gammah) | `Pari.gammah` |
| `gammamellininv` (`gammamellininv`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (gammamellininv) | `Pari.gammamellininv` |
| `gammamellininvasymp` (`gammamellininvasymp`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (gammamellininvasymp) | `Pari.gammamellininvasymp` |
| `gammamellininvinit` (`gammamellininvinit`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (gammamellininvinit) | `Pari.gammamellininvinit` |
| `hypergeom` (`hypergeom`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (hypergeom) | `Pari.hypergeom` |
| `hyperu` (`hyperu`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (hyperu) | `Pari.hyperu` |
| `incgam` (`incgam`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (incgam) | `Pari.incgam` |
| `incgamc` (`incgamc`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (incgamc) | `Pari.incgamc` |
| `lambertw` (`lambertw`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (lambertw) | `Pari.lambertw` |
| `lerchphi` (`lerchphi`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (lerchphi) | `Pari.lerchphi` |
| `lerchzeta` (`lerchzeta`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (lerchzeta) | `Pari.lerchzeta` |
| `lngamma` (`lngamma`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (lngamma) | `Pari.lngamma` |
| `log` (`log`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (log) | `Pari.log` |
| `log1p` (`log1p`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (log1p) | `Pari.log1p` |
| `polylog` (`polylog`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (polylog) | `Pari.polylog` |
| `polylogmult` (`polylogmult`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (polylogmult) | `Pari.polylogmult` |
| `psi` (`psi`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (psi) | `Pari.psi` |
| `rootsof1` (`rootsof1`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (rootsof1) | `Pari.rootsof1` |
| `sin` (`sin`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sin) | `Pari.sin` |
| `sinc` (`sinc`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sinc) | `Pari.sinc` |
| `sinh` (`sinh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sinh) | `Pari.sinh` |
| `sqr` (`sqr`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sqr) | `Pari.sqr` |
| `sqrt` (`sqrt`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sqrt) | `Pari.sqrt` |
| `sqrtn` (`sqrtn`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (sqrtn) | `Pari.sqrtn` |
| `tan` (`tan`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (tan) | `Pari.tan` |
| `tanh` (`tanh`) | Ported (Math) | `lib/math/realinf`: RealElem / ComplexElem / ComplexBall (tanh) | `Pari.tanh` |
| `teichmuller` (`teichmuller`) | Ported (Math) | `lib/math/padic`: Padic.teichmuller | `Pari.teichmuller` |
| `theta` (`theta`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (theta) | `Pari.theta` |
| `thetanull` (`thetanull`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (thetanull) | `Pari.thetanull` |
| `thetanullk` (`thetanullk`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (thetanullk) | `Pari.thetanullk` |
| `weber` (`weber`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (weber) | `Pari.weber` |
| `zeta` (`zeta`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zeta) | `Pari.zeta` |
| `zetahurwitz` (`zetahurwitz`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zetahurwitz) | `Pari.zetahurwitz` |
| `zetamult` (`zetamult`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zetamult) | `Pari.zetamult` |
| `zetamultall` (`zetamultall`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zetamultall) | `Pari.zetamultall` |
| `zetamultconvert` (`zetamultconvert`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zetamultconvert) | `Pari.zetamultconvert` |
| `zetamultdual` (`zetamultdual`) | Ported (Math) | `lib/math/realinf`: SpecialBall / SpecialBallExt (zetamultdual) | `Pari.zetamultdual` |

#### Category `znstar` (27 entries)

| PARI/GP Function | Status | Layer 1 Rune Target | `lib/compat/pari` Entry |
|---|---|---|---|
| `charconj` (`charconj`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (charconj) | `Pari.charconj` |
| `chardiv` (`chardiv`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (chardiv) | `Pari.chardiv` |
| `chareval` (`chareval`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (chareval) | `Pari.chareval` |
| `chargalois` (`chargalois`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (chargalois) | `Pari.chargalois` |
| `charker` (`charker`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (charker) | `Pari.charker` |
| `charmul` (`charmul`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (charmul) | `Pari.charmul` |
| `charorder` (`charorder`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (charorder) | `Pari.charorder` |
| `charpow` (`charpow`) | Ported (Math) | `lib/math/algebra + lib/math/nt`: AbelianGroup / ZnStar (charpow) | `Pari.charpow` |
| `kronecker` (`kronecker`) | Ported (Math) | `lib/math/nt`: ArithFn.kronecker | `Pari.kronecker` |
| `znchar` (`znchar`) | Ported (Math) | `lib/math/nt`: ZnStar (znchar) | `Pari.znchar` |
| `zncharconductor` (`zncharconductor`) | Ported (Math) | `lib/math/nt`: ZnStar (zncharconductor) | `Pari.zncharconductor` |
| `znchardecompose` (`znchardecompose`) | Ported (Math) | `lib/math/nt`: ZnStar (znchardecompose) | `Pari.znchardecompose` |
| `znchargauss` (`znchargauss`) | Ported (Math) | `lib/math/nt`: ZnStar (znchargauss) | `Pari.znchargauss` |
| `zncharinduce` (`zncharinduce`) | Ported (Math) | `lib/math/nt`: ZnStar (zncharinduce) | `Pari.zncharinduce` |
| `zncharisodd` (`zncharisodd`) | Ported (Math) | `lib/math/nt`: ZnStar (zncharisodd) | `Pari.zncharisodd` |
| `znchartokronecker` (`znchartokronecker`) | Ported (Math) | `lib/math/nt`: ZnStar (znchartokronecker) | `Pari.znchartokronecker` |
| `znchartoprimitive` (`znchartoprimitive`) | Ported (Math) | `lib/math/nt`: ZnStar (znchartoprimitive) | `Pari.znchartoprimitive` |
| `znconreychar` (`znconreychar`) | Ported (Math) | `lib/math/nt`: ZnStar (znconreychar) | `Pari.znconreychar` |
| `znconreyconductor` (`znconreyconductor`) | Ported (Math) | `lib/math/nt`: ZnStar (znconreyconductor) | `Pari.znconreyconductor` |
| `znconreyexp` (`znconreyexp`) | Ported (Math) | `lib/math/nt`: ZnStar (znconreyexp) | `Pari.znconreyexp` |
| `znconreylog` (`znconreylog`) | Ported (Math) | `lib/math/nt`: ZnStar (znconreylog) | `Pari.znconreylog` |
| `zncoppersmith` (`zncoppersmith`) | Ported (Math) | `lib/math/nt`: ZnStar (zncoppersmith) | `Pari.zncoppersmith` |
| `znlog` (`znlog`) | Ported (Math) | `lib/math/nt`: ZnStar (znlog) | `Pari.znlog` |
| `znorder` (`znorder`) | Ported (Math) | `lib/math/nt`: ZnStar (znorder) | `Pari.znorder` |
| `znprimroot` (`znprimroot`) | Ported (Math) | `lib/math/nt`: ZnStar (znprimroot) | `Pari.znprimroot` |
| `znstar` (`znstar`) | Ported (Math) | `lib/math/nt`: ZnStar (znstar) | `Pari.znstar` |
| `znsubgroupgenerators` (`znsubgroupgenerators`) | Ported (Math) | `lib/math/nt`: ZnStar (znsubgroupgenerators) | `Pari.znsubgroupgenerators` |

---

## Verbatim Compiler- & `runedoc`-Verified Signatures (56 Files, 57 Structures)

Every signature below was elaborated cleanly with `/home/ruud/rune/bin/rune --typecheck-only` (`0` errors across all 57 structures against Rune's Basis, `lib/rational`, `lib/realinf`, `lib/collections`, `lib/random`, `lib/io`, `lib/plot`, and `lib/draw`) and linted with `/home/ruud/rune/bin/runedoc --lint` (`0` diagnostics, `0` non-ASCII bytes, `0` `_prim`).

### `lib/math/algebra` (9 signature files)

#### `lib/math/algebra/math_error_sig.sml`

```sml
(* Structured error taxonomy, mathematical rigor markers, and proof-status
   types shared across all `lib/math/*` libraries.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `errname`, `factor_proven`; FLINT `truth_t`. *)
signature MATH_ERROR =
sig
  (* ---- Error classification ---- *)

  (* Structured classification of mathematical and resource failures. *)
  datatype kind =
      Domain              (* Input lies outside the mathematical domain of definition. *)
    | DivByZero           (* Division or inversion by zero or a non-unit zero-divisor. *)
    | Singular            (* Singular matrix, degenerate curve, or vanishing discriminant. *)
    | NotPrime            (* Prime modulus or prime ideal required where composite given. *)
    | NotIrreducible      (* Irreducible defining polynomial required. *)
    | DimensionMismatch   (* Incompatible vector, matrix, lattice, or basis dimensions. *)
    | RingMismatch        (* Elements belong to incompatible rings, fields, or curves. *)
    | Precision           (* Insufficient bit, p-adic, or power-series precision. *)
    | Budget              (* Operation exceeded an explicit time, size, or degree budget. *)
    | DataMissing         (* Optional external mathematical table (elldata/seadata/...) absent. *)
    | Unsupported         (* Operation not defined for the requested parameter regime. *)

  (* Uniform structured exception raised by `lib/math/*` on precondition or budget failure. *)
  exception Error of {kind : kind, oper : string, msg : string}

  (* ---- Rigor and proof provenance ---- *)

  (* Distinguishes unconditionally proved primality/factorization from probable results. *)
  datatype provenance =
      Proven              (* Unconditionally proved (APR-CL, ECPP, or trial bound). *)
    | Probable            (* Strong pseudoprime (BPSW); no unconditional proof computed. *)

  (* Distinguishes unconditional class-group/unit results from GRH-conditional ones. *)
  datatype grh_status =
      Unconditional       (* Certified free of GRH via `Bnf.certify` or small-discriminant bound. *)
    | AssumedGRH          (* Computed assuming the Generalized Riemann Hypothesis. *)

  (* Distinguishes mathematically certified ball enclosures from heuristic numerical estimates. *)
  datatype rigor =
      Certified           (* Enclosing ball carries a rigorous mathematical error proof. *)
    | Heuristic           (* Numerical acceleration/extrapolation without a formal tail proof. *)

  (* ---- Helpers ---- *)

  (* `raiseError (kind, oper, msg)` raises `Error {kind = kind, oper = oper, msg = msg}`.

     Raises: `Error` unconditionally with the supplied diagnostic payload. *)
  val raiseError : kind * string * string -> 'a

  (* `kindToString k` returns a lowercase ASCII identifier naming error kind `k`.

     Example: `MathError.kindToString MathError.DivByZero = "div-by-zero"` *)
  val kindToString : kind -> string

  (* `format {kind, oper, msg}` formats an error payload as a concise single-line diagnostic. *)
  val format : {kind : kind, oper : string, msg : string} -> string
end
```

#### `lib/math/algebra/math_budget_sig.sml`

```sml
(* Explicit resource budgets preventing DoS allocation across polynomial,
   matrix, factoring, number-field, modular-form, and data-loading algorithms.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `parisizemax`, `factorlimit`, `primelimit`. *)
signature MATH_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit ceilings enforced before large allocations or exponential searches. *)
  type t = {
    maxBits : int,          (* Maximum integer or working precision bit length. *)
    maxDegree : int,        (* Maximum polynomial or field extension degree. *)
    maxMatrixDim : int,     (* Maximum dense matrix dimension (`rows` or `cols`). *)
    maxSeriesTerms : int,   (* Maximum power-series or q-expansion truncation order. *)
    maxIters : int,         (* Maximum solver, lattice, or sieve iterations. *)
    maxFactorWork : int,    (* Maximum ECM/MPQS curve or relation budget. *)
    maxDataBytes : int      (* Maximum external PARI data file size read into memory. *)
  }

  (* Default workstation budget balanced for interactive and library use. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Guards ---- *)

  (* `checkBits (b, oper, bits)` raises `MathError.Error` with `Budget` if `bits <= 0` or `bits > #maxBits b`.

     Raises: `MathError.Error` when `bits` exceeds `#maxBits b` or is non-positive. *)
  val checkBits : t * string * int -> unit

  (* `checkDegree (b, oper, deg)` raises `MathError.Error` with `Budget` if `deg > #maxDegree b`.

     Raises: `MathError.Error` when `deg` exceeds `#maxDegree b`. *)
  val checkDegree : t * string * int -> unit

  (* `checkMatrixDim (b, oper, r, c)` raises `MathError.Error` if `r` or `c` is negative or exceeds `#maxMatrixDim b`.

     Raises: `MathError.Error` on negative or oversized dimensions. *)
  val checkMatrixDim : t * string * int * int -> unit

  (* `checkSeriesTerms (b, oper, n)` raises `MathError.Error` if `n < 0` or `n > #maxSeriesTerms b`.

     Raises: `MathError.Error` on negative or oversized series order. *)
  val checkSeriesTerms : t * string * int -> unit

  (* `checkDataBytes (b, oper, n)` raises `MathError.Error` if `n > #maxDataBytes b`.

     Raises: `MathError.Error` when a data file exceeds `#maxDataBytes b`. *)
  val checkDataBytes : t * string * int -> unit
end
```

#### `lib/math/algebra/math_alg_sig.sml`

```sml
(* Core SML '97 algebraic signature hierarchy and canonical static ring/field
   instantiations (`IntRing`, `RatField`, `Gf2Field`, `PrimeFieldFn`).

   Area: Mathematics, time, and finance

   Equivalents: SageMath `Rings`, `Fields`, `EuclideanDomains`; FLINT `gr.h`;
   Axiom/FriCAS `Ring`, `EuclideanDomain`, `Field`. *)

(* Types equipped with mathematical equality, total ordering, and ASCII formatting.

   Area: Mathematics, time, and finance *)
signature EQ_TYPE =
sig
  (* Underlying value type. *)
  type t

  (* `equal (a, b)` tests exact mathematical equality of `a` and `b`. *)
  val equal : t * t -> bool

  (* `compare (a, b)` gives a deterministic total order compatible with `equal`. *)
  val compare : t * t -> order

  (* `toString a` renders `a` in canonical ASCII notation. *)
  val toString : t -> string
end

(* Associative unital monoid.

   Area: Mathematics, time, and finance *)
signature MONOID =
sig
  include EQ_TYPE

  (* Identity element of the monoid. *)
  val identity : t

  (* `combine (a, b)` computes the monoid product of `a` and `b`. *)
  val combine : t * t -> t

  (* `pow (a, n)` computes the `n`-th monoid power of `a` for `n >= 0`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Group with exact inverses.

   Area: Mathematics, time, and finance *)
signature GROUP =
sig
  include MONOID

  (* `inv a` returns the two-sided inverse of `a`. *)
  val inv : t -> t

  (* `powSigned (a, n)` computes `a^n` for any integer `n` (including `n < 0`). *)
  val powSigned : t * IntInf.int -> t
end

(* Unital semiring.

   Area: Mathematics, time, and finance *)
signature SEMI_RING =
sig
  include EQ_TYPE

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `isZero a` returns `true` iff `equal (a, zero)`. *)
  val isZero : t -> bool

  (* `isOne a` returns `true` iff `equal (a, one)`. *)
  val isOne : t -> bool

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` for non-negative `n`.

     Raises: `MathError.Error` if `n < 0`. *)
  val pow : t * IntInf.int -> t
end

(* Unital associative ring (not necessarily commutative).

   Area: Mathematics, time, and finance *)
signature RING =
sig
  include SEMI_RING

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `fromInt n` embeds integer `n` into the ring via the canonical homomorphism `Z -> R`. *)
  val fromInt : IntInf.int -> t

  (* Characteristic of the ring (`0` for characteristic zero). *)
  val characteristic : IntInf.int

  (* `invOpt a` returns `SOME (a^-1)` if `a` is a unit, or `NONE` otherwise. *)
  val invOpt : t -> t option
end

(* Commutative unital ring.

   Area: Mathematics, time, and finance *)
signature COMM_RING =
sig
  include RING
end

(* Commutative integral domain (no nonzero zero-divisors) with exact divisibility.

   Area: Mathematics, time, and finance *)
signature INTEGRAL_DOMAIN =
sig
  include COMM_RING

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b`, or `NONE` if `b` does not divide `a`. *)
  val exactDiv : t * t -> t option

  (* `unitNormal a` splits `a = u * c` into unit `u` and canonical associate `c` (with `c = 0` iff `a = 0`). *)
  val unitNormal : t -> {unitPart : t, canonical : t}
end

(* Euclidean domain with division with remainder and extended GCD.

   Area: Mathematics, time, and finance *)
signature EUCLIDEAN_DOMAIN =
sig
  include INTEGRAL_DOMAIN

  (* `divRem (a, b)` returns `(q, r)` satisfying `a = q * b + r` with `r = 0` or smaller Euclidean norm.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divRem : t * t -> t * t

  (* `gcd (a, b)` returns the canonical greatest common divisor of `a` and `b`. *)
  val gcd : t * t -> t

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}

  (* `lcm (a, b)` returns the canonical least common multiple of `a` and `b`. *)
  val lcm : t * t -> t
end

(* Exact field with total multiplicative inversion on nonzero elements.

   Area: Mathematics, time, and finance

   Equivalents: `lib/logic` `COEFF_FIELD`; SageMath `Field`; FLINT `gr_ctx`. *)
signature FIELD =
sig
  include EUCLIDEAN_DOMAIN

  (* `inv a` returns `a^-1`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : t -> t

  (* `divF (a, b)` returns `a * inv b`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : t * t -> t

  (* `fromRational r` embeds exact rational `r` when denominator is invertible in the field.

     Raises: `MathError.Error` with `DivByZero` if the denominator vanishes in this characteristic. *)
  val fromRational : Rational.t -> t
end

(* Totally ordered field (`Q`, real algebraic subfields).

   Area: Mathematics, time, and finance *)
signature ORDERED_FIELD =
sig
  include FIELD

  (* `sign a` returns `~1`, `0`, or `1`. *)
  val sign : t -> int

  (* `abs a` returns `|a|`. *)
  val abs : t -> t
end

(* Static finite field `F_q`.

   Area: Mathematics, time, and finance *)
signature FINITE_FIELD =
sig
  include FIELD

  (* Prime characteristic `p` of the field. *)
  val prime : IntInf.int

  (* Extension degree `n = [F_q : F_p]`. *)
  val degree : int

  (* Cardinality `q = p^n`. *)
  val order : IntInf.int

  (* Multiplicative generator of `F_q^*`. *)
  val primRoot : t

  (* `frobenius (a, k)` computes `a^(p^k)` efficiently. *)
  val frobenius : t * int -> t
end

(* Discrete valuation field (such as `Q_p` or Laurent series `K((x))`).

   Area: Mathematics, time, and finance *)
signature VALUED_FIELD =
sig
  include FIELD

  (* `valuation a` returns `SOME v` for nonzero `a` and `NONE` for `0` (`+oo`). *)
  val valuation : t -> int option

  (* `precision a` returns the relative precision (in digits/terms) of `a`, or `NONE` if exact. *)
  val precision : t -> int option
end

(* Canonical static ring and field structures shared by `lib/math/*` and `lib/logic`.

   Area: Mathematics, time, and finance *)
signature MATH_ALG =
sig
  (* Arbitrary-precision integer Euclidean domain `Z` over `IntInf.int`. *)
  structure IntRing : EUCLIDEAN_DOMAIN where type t = IntInf.int

  (* Exact arbitrary-precision rational ordered field `Q` over `Rational.t`. *)
  structure RatField : ORDERED_FIELD where type t = Rational.t

  (* Two-element finite field `F_2`. *)
  structure Gf2Field : FINITE_FIELD where type t = bool
end
```

#### `lib/math/algebra/ring_ctx_sig.sml`

```sml
(* First-class immutable runtime algebraic domain dictionaries (`RingCtx`,
   `EuclideanCtx`, `FieldCtx`, `FiniteFieldCtx`, `ValuedFieldCtx`) enabling
   generic polynomial, matrix, series, algebra, and curve algorithms over both
   static SML rings and runtime-parameterized domains (`Z/nZ`, `F_q`, `Q_p`,
   number fields `K`, relative extensions `L/K`).

   Area: Mathematics, time, and finance

   Equivalents: FLINT `gr_ctx_t`; SageMath `Parent`; Nemo `Ring`. *)
signature RING_CTX =
sig
  (* ---- Runtime algebraic domain dictionaries ---- *)

  (* Runtime dictionary for a unital ring (possibly non-commutative). *)
  type 'a ring_ctx = {
    name : string,
    isCommutative : bool,
    characteristic : IntInf.int,
    zero : 'a,
    one : 'a,
    isZero : 'a -> bool,
    equal : 'a * 'a -> bool,
    compare : 'a * 'a -> order,
    toString : 'a -> string,
    add : 'a * 'a -> 'a,
    sub : 'a * 'a -> 'a,
    neg : 'a -> 'a,
    mul : 'a * 'a -> 'a,
    fromInt : IntInf.int -> 'a,
    invOpt : 'a -> 'a option
  }

  (* Runtime dictionary for a Euclidean domain. *)
  type 'a euclidean_ctx = {
    ring : 'a ring_ctx,
    exactDiv : 'a * 'a -> 'a option,
    unitNormal : 'a -> {unitPart : 'a, canonical : 'a},
    divRem : 'a * 'a -> 'a * 'a,
    gcd : 'a * 'a -> 'a,
    gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}
  }

  (* Runtime dictionary for an exact field. *)
  type 'a field_ctx = {
    ring : 'a ring_ctx,
    inv : 'a -> 'a,
    divF : 'a * 'a -> 'a,
    fromRational : Rational.t -> 'a
  }

  (* Runtime dictionary for a finite field `F_{p^n}`. *)
  type 'a finite_field_ctx = {
    field : 'a field_ctx,
    prime : IntInf.int,
    degree : int,
    order : IntInf.int,
    primRoot : 'a,
    frobenius : 'a * int -> 'a
  }

  (* Runtime dictionary for a discrete valuation field (`Q_p`, `K((t))`). *)
  type 'a valued_field_ctx = {
    field : 'a field_ctx,
    valuation : 'a -> int option,
    precision : 'a -> int option
  }

  (* ---- Built-in canonical contexts ---- *)

  (* Runtime Euclidean context for `Z = IntInf.int`. *)
  val intEuclideanCtx : IntInf.int euclidean_ctx

  (* Runtime ring context for `Z = IntInf.int`. *)
  val intRingCtx : IntInf.int ring_ctx

  (* Runtime field context for `Q = Rational.t`. *)
  val ratFieldCtx : Rational.t field_ctx

  (* Runtime finite-field context for `F_2 = bool`. *)
  val gf2FiniteFieldCtx : bool finite_field_ctx

  (* ---- Generic operations over any context ---- *)

  (* `pow ctx (a, n)` computes `a^n` in `ctx` by binary exponentiation (`n < 0` uses `invOpt`).

     Raises: `MathError.Error` with `DivByZero` if `n < 0` and `a` is not a unit. *)
  val pow : 'a ring_ctx -> 'a * IntInf.int -> 'a

  (* `sum ctx xs` sums the elements of `xs` in `ctx`, returning `#zero ctx` for `[]`. *)
  val sum : 'a ring_ctx -> 'a list -> 'a

  (* `prod ctx xs` multiplies the elements of `xs` in `ctx`, returning `#one ctx` for `[]`. *)
  val prod : 'a ring_ctx -> 'a list -> 'a

  (* `lcm ctx (a, b)` computes the canonical least common multiple in `ctx`. *)
  val lcm : 'a euclidean_ctx -> 'a * 'a -> 'a

  (* `fieldToEuclidean ctx` views any `field_ctx` as a `euclidean_ctx`. *)
  val fieldToEuclidean : 'a field_ctx -> 'a euclidean_ctx

  (* `polyQuotientRing ctx (modulus, varName)` builds a ring context for `K[x]/(modulus)` when `K` is a field.

     Raises: `MathError.Error` with `Domain` if `modulus` is constant or empty. *)
  val polyQuotientRing : 'a field_ctx -> 'a vector * string -> 'a vector ring_ctx
end
```

#### `lib/math/algebra/zn_sig.sml`

```sml
(* Modular integer rings `Z/nZ` with runtime modulus `n >= 1`, Chinese
   Remainder Theorem, centered lifting, and first-class `RingCtx` / `FieldCtx`
   adapters.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Mod`, `lift`, `liftint`, `centerlift`, `chinese`,
   `characteristic`; FLINT `fmpz_mod`; SageMath `IntegerModRing`. *)
signature ZN =
sig
  (* ---- Types ---- *)

  (* Handle for the residue ring `Z/nZ` (`n >= 1`). *)
  type ring

  (* Canonical residue class in `[0, n)` relative to a `ring`. *)
  eqtype elem

  (* ---- Ring construction and inspection ---- *)

  (* `make n` constructs the residue ring `Z/nZ` for `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `n <= 0`.

     Equivalents: PARI/GP `Mod`; FLINT `fmpz_mod_ctx_init`; SageMath `Zmod`. *)
  val make : IntInf.int -> ring

  (* `modulus r` returns the positive modulus `n` of `r`.

     Equivalents: PARI/GP `characteristic`, `.mod`; SageMath `IntegerModRing.order`. *)
  val modulus : ring -> IntInf.int

  (* `characteristic r` returns `modulus r` (with `Z/1Z` having characteristic `1`). *)
  val characteristic : ring -> IntInf.int

  (* ---- Elements and lifting ---- *)

  (* `ofInt (r, a)` reduces `a` to its canonical residue in `[0, modulus r)`.

     Equivalents: PARI/GP `Mod(a, n)`; FLINT `fmpz_mod_set_fmpz`. *)
  val ofInt : ring * IntInf.int -> elem

  (* `lift x` returns the canonical non-negative representative in `[0, n)`.

     Equivalents: PARI/GP `lift`, `liftint`; SageMath `IntegerMod.lift`. *)
  val lift : elem -> IntInf.int

  (* `centerLift (r, x)` returns the unique representative in `(-n/2, n/2]`.

     Equivalents: PARI/GP `centerlift`; SageMath `IntegerMod.lift_centered`. *)
  val centerLift : ring * elem -> IntInf.int

  (* ---- Arithmetic ---- *)

  (* `zero r` returns `0 mod n`. *)
  val zero : ring -> elem

  (* `one r` returns `1 mod n`. *)
  val one : ring -> elem

  (* `isZero x` returns `true` iff `x` represents `0 mod n`. *)
  val isZero : elem -> bool

  (* `add (r, a, b)` returns `(a + b) mod n`. *)
  val add : ring * elem * elem -> elem

  (* `sub (r, a, b)` returns `(a - b) mod n`. *)
  val sub : ring * elem * elem -> elem

  (* `neg (r, a)` returns `(-a) mod n`. *)
  val neg : ring * elem -> elem

  (* `mul (r, a, b)` returns `(a * b) mod n`. *)
  val mul : ring * elem * elem -> elem

  (* `invOpt (r, a)` returns `SOME (a^-1 mod n)` if `gcd (a, n) = 1`, or `NONE` otherwise. *)
  val invOpt : ring * elem -> elem option

  (* `divOpt (r, a, b)` returns `SOME (a * b^-1 mod n)` when `b` is a unit, or `NONE`. *)
  val divOpt : ring * elem * elem -> elem option

  (* `pow (r, a, e)` computes `a^e mod n` for any signed integer `e`.

     Raises: `MathError.Error` with `DivByZero` if `e < 0` and `a` is not a unit. *)
  val pow : ring * elem * IntInf.int -> elem

  (* ---- Chinese Remainder Theorem ---- *)

  (* `chinese ((r1, a1), (r2, a2))` solves `x = a1 (mod n1)` and `x = a2 (mod n2)`, returning `SOME (Z/lcm, x)` when consistent or `NONE` if incompatible.

     Equivalents: PARI/GP `chinese`; FLINT `fmpz_CRT`; SageMath `crt`; Mathematica `ChineseRemainder`; SymPy `crt`. *)
  val chinese : (ring * elem) * (ring * elem) -> (ring * elem) option

  (* `chineseList eqs` solves a list of simultaneous congruences `(r_i, a_i)`, returning `NONE` if inconsistent. *)
  val chineseList : (ring * elem) list -> (ring * elem) option

  (* ---- Runtime algebraic contexts ---- *)

  (* `ringCtx r` exposes `Z/nZ` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : ring -> elem RingCtx.ring_ctx

  (* `fieldCtxOpt r` returns `SOME ctx` if `modulus r` is prime (checked via BPSW/trial), else `NONE`. *)
  val fieldCtxOpt : ring -> elem RingCtx.field_ctx option
end
```

#### `lib/math/algebra/finite_field_sig.sml`

```sml
(* Arbitrary finite fields `F_{p^n}` with Conway/sparse irreducible defining
   polynomials, Frobenius endomorphisms, discrete logarithms, subfield
   embeddings, extensions, and first-class `FiniteFieldCtx` adapters.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `ffinit`, `ffgen`, `ffprimroot`, `fforder`, `fflog`,
   `fffrobenius`, `ffnbirred`, `ffmap`, `ffcompomap`, `ffinvmap`, `ffembed`,
   `ffextend`, `ffmaprel`; FLINT `fq_default`; SageMath `GF`. *)
signature FINITE_FIELD_MOD =
sig
  (* ---- Types ---- *)

  (* Handle for a finite field `F_{p^n} = F_p[t]/(P(t))`. *)
  type field

  (* Element of a finite field `F_{p^n}`. *)
  eqtype elt

  (* Field homomorphism `sigma : F_{p^m} -> F_{p^n}` (`m | n`). *)
  type morphism

  (* ---- Construction and inspection ---- *)

  (* `init (p, n)` constructs `F_{p^n}` using a deterministic sparse monic irreducible polynomial over `F_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `n < 1`.

     Equivalents: PARI/GP `ffinit`, `ffgen`; FLINT `fq_ctx_init`; SageMath `GF(p^n)`. *)
  val init : IntInf.int * int -> field

  (* `fromPoly (p, coeffs)` constructs `F_p[t]/(P)` from ascending `F_p` coefficients `coeffs` of monic irreducible `P`.

     Raises: `MathError.Error` with `NotPrime` or `NotIrreducible` if invalid.

     Equivalents: PARI/GP `ffgen(T)`. *)
  val fromPoly : IntInf.int * IntInf.int vector -> field

  (* `prime f` returns the prime characteristic `p` of `f`. *)
  val prime : field -> IntInf.int

  (* `degree f` returns the extension degree `n = [f : F_p]`. *)
  val degree : field -> int

  (* `order f` returns the cardinality `q = p^n`. *)
  val order : field -> IntInf.int

  (* `modulusPoly f` returns the defining monic irreducible polynomial coefficients over `F_p` (ascending). *)
  val modulusPoly : field -> IntInf.int vector

  (* `gen f` returns the canonical generator `t mod P(t)` of `f`.

     Equivalents: PARI/GP `ffgen`. *)
  val gen : field -> elt

  (* `nbIrred (p, n)` returns the exact number of monic irreducible polynomials of degree `n` over `F_p`.

     Equivalents: PARI/GP `ffnbirred`. *)
  val nbIrred : IntInf.int * int -> IntInf.int

  (* ---- Element conversions and arithmetic ---- *)

  (* `zero f` returns `0` in `f`. *)
  val zero : field -> elt

  (* `one f` returns `1` in `f`. *)
  val one : field -> elt

  (* `ofInt (f, k)` embeds integer `k` into `f`. *)
  val ofInt : field * IntInf.int -> elt

  (* `fromCoeffs (f, cs)` creates an element from ascending `F_p` coefficients reduced modulo `modulusPoly f`. *)
  val fromCoeffs : field * IntInf.int vector -> elt

  (* `toCoeffs (f, x)` returns the canonical ascending `F_p` coefficient vector of length `<= degree f`. *)
  val toCoeffs : field * elt -> IntInf.int vector

  (* `isZero x` tests whether `x = 0`. *)
  val isZero : elt -> bool

  (* `add (f, a, b)` computes `a + b` in `f`. *)
  val add : field * elt * elt -> elt

  (* `sub (f, a, b)` computes `a - b` in `f`. *)
  val sub : field * elt * elt -> elt

  (* `neg (f, a)` computes `-a` in `f`. *)
  val neg : field * elt -> elt

  (* `mul (f, a, b)` computes `a * b` in `f`. *)
  val mul : field * elt * elt -> elt

  (* `inv (f, a)` computes `a^-1` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * elt -> elt

  (* `divF (f, a, b)` computes `a / b` in `f`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divF : field * elt * elt -> elt

  (* `pow (f, a, e)` computes `a^e` in `f` for any integer `e`. *)
  val pow : field * elt * IntInf.int -> elt

  (* ---- Frobenius, multiplicative group, and discrete logarithm ---- *)

  (* `frobenius (f, x, k)` computes `x^(p^k)` for integer `k` (supporting negative `k` mod `degree f`).

     Equivalents: PARI/GP `fffrobenius`; FLINT `fq_frobenius`; SageMath `FiniteField.frobenius_endomorphism`. *)
  val frobenius : field * elt * int -> elt

  (* `trace (f, x)` returns the absolute trace `Tr_{F_q/F_p}(x)` in `[0, p)`. *)
  val trace : field * elt -> IntInf.int

  (* `norm (f, x)` returns the absolute norm `N_{F_q/F_p}(x)` in `[0, p)`. *)
  val norm : field * elt -> IntInf.int

  (* `minPoly (f, x)` returns the monic minimal polynomial of `x` over `F_p` (ascending coefficients). *)
  val minPoly : field * elt -> IntInf.int vector

  (* `charPoly (f, x)` returns the monic characteristic polynomial of `x` over `F_p` (ascending coefficients). *)
  val charPoly : field * elt -> IntInf.int vector

  (* `primRoot f` returns a multiplicative generator of `F_q^*` along with the factorization of `q - 1`.

     Equivalents: PARI/GP `ffprimroot`; SageMath `FiniteField.multiplicative_generator`. *)
  val primRoot : field -> {gen : elt, groupOrderFactors : (IntInf.int * int) list}

  (* `elemOrder (f, x, orderOpt)` computes the exact multiplicative order of nonzero `x` in `F_q^*`.

     Raises: `MathError.Error` with `Domain` if `isZero x`.

     Equivalents: PARI/GP `fforder`; SageMath `FiniteFieldElement.multiplicative_order`. *)
  val elemOrder : field * elt * (IntInf.int * int) list option -> IntInf.int

  (* `dlog (f, x, base, baseOrderOpt)` computes the discrete logarithm `e >= 0` such that `base^e = x`, or `NONE` if no solution exists.

     Equivalents: PARI/GP `fflog`; SageMath `FiniteFieldElement.log`. *)
  val dlog : field * elt * elt * (IntInf.int * int) list option -> IntInf.int option

  (* `sqrtOpt (f, x)` returns `SOME r` with `r^2 = x` in `f`, or `NONE` if `x` is a non-square. *)
  val sqrtOpt : field * elt -> elt option

  (* `toString (f, varName, x)` formats `x` as a polynomial in `varName`. *)
  val toString : field * string * elt -> string

  (* ---- Field morphisms, embeddings, and extensions ---- *)

  (* `embed (src, dst)` constructs a canonical embedding `src -> dst` whenever `prime src = prime dst` and `degree src | degree dst`.

     Raises: `MathError.Error` with `Domain` if no embedding exists.

     Equivalents: PARI/GP `ffembed`. *)
  val embed : field * field -> morphism

  (* `extend (base, relPoly)` constructs an extension `L/base` defined by irreducible `relPoly` over `base`, returning `(L, embedding)`.

     Raises: `MathError.Error` with `NotIrreducible` if `relPoly` is reducible over `base`.

     Equivalents: PARI/GP `ffextend`. *)
  val extend : field * elt vector -> field * morphism

  (* `applyMap (m, x)` evaluates morphism `m` at `x`.

     Equivalents: PARI/GP `ffmap`. *)
  val applyMap : morphism * elt -> elt

  (* `compoMap (m1, m2)` returns the composite morphism `m1 o m2`.

     Raises: `MathError.Error` with `RingMismatch` if codomain of `m2` differs from domain of `m1`.

     Equivalents: PARI/GP `ffcompomap`. *)
  val compoMap : morphism * morphism -> morphism

  (* `invMap m` returns the partial inverse (or full inverse for isomorphisms) of `m`.

     Equivalents: PARI/GP `ffinvmap`. *)
  val invMap : morphism -> morphism

  (* `mapRel (m, relPoly)` computes the relative polynomial of `codomain m` over `image m` or expresses elements via `m`.

     Equivalents: PARI/GP `ffmaprel`. *)
  val mapRel : morphism * elt vector -> elt vector

  (* ---- Runtime algebraic contexts ---- *)

  (* `fieldCtx f` exposes `f` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : field -> elt RingCtx.field_ctx

  (* `finiteFieldCtx f` exposes `f` as a first-class `RingCtx.finite_field_ctx`. *)
  val finiteFieldCtx : field -> elt RingCtx.finite_field_ctx
end
```

#### `lib/math/algebra/abelian_group_sig.sml`

```sml
(* Finite abelian groups (elementary divisors, subgroup lattice enumeration,
   character duality) and finite permutations (`Perm`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `subgrouplist`, `charconj`, `chardiv`, `chareval`,
   `chargalois`, `charker`, `charmul`, `charorder`, `charpow`, `numtoperm`,
   `permtonum`, `permcycles`, `permorder`, `permsign`; SageMath
   `AdditiveAbelianGroup`, `Permutation`. *)
signature ABELIAN_GROUP =
sig
  (* ---- Types ---- *)

  (* Finite abelian group given by elementary divisors `d_1 | ... | d_r` (`cyc` in descending divisibility order matching PARI: `d_k | d_{k-1}`). *)
  type t = {
    order : IntInf.int,
    cyc : IntInf.int list
  }

  (* Finite abelian group character represented by exponents modulo `cyc`. *)
  type char_elem = IntInf.int list

  (* HNF subgroup descriptor (columns generating a subgroup of `Z^r / diag(cyc)`). *)
  type subgroup = {
    index : IntInf.int,
    hnfCols : IntInf.int vector vector
  }

  (* ---- Group structure and subgroup enumeration ---- *)

  (* `fromCyc cyc` normalizes positive cyclic invariants into descending divisibility chain `d_r | ... | d_1`.

     Raises: `MathError.Error` with `Domain` if any entry is `<= 0`. *)
  val fromCyc : IntInf.int list -> t

  (* `order g` returns the cardinality `|g|`. *)
  val order : t -> IntInf.int

  (* `cyc g` returns the elementary divisors `[d_1, ..., d_r]` with `d_{i+1} | d_i`. *)
  val cyc : t -> IntInf.int list

  (* `subgroupList {bound, exactIndex} g` enumerates all subgroups of `g` of index `<= bound` (or exact index when `exactIndex = true`).

     Equivalents: PARI/GP `subgrouplist`. *)
  val subgroupList : {bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list

  (* ---- Character group operations ---- *)

  (* `charMul (g, c1, c2)` multiplies characters `c1` and `c2` in the dual group `g^`.

     Equivalents: PARI/GP `charmul`. *)
  val charMul : t * char_elem * char_elem -> char_elem

  (* `charDiv (g, c1, c2)` computes `c1 * c2^-1` in `g^`.

     Equivalents: PARI/GP `chardiv`. *)
  val charDiv : t * char_elem * char_elem -> char_elem

  (* `charConj (g, c)` returns the complex-conjugate (inverse) character `c^-1`.

     Equivalents: PARI/GP `charconj`. *)
  val charConj : t * char_elem -> char_elem

  (* `charPow (g, c, k)` raises character `c` to signed integer power `k`.

     Equivalents: PARI/GP `charpow`. *)
  val charPow : t * char_elem * IntInf.int -> char_elem

  (* `charOrder (g, c)` returns the exact multiplicative order of character `c`.

     Equivalents: PARI/GP `charorder`. *)
  val charOrder : t * char_elem -> IntInf.int

  (* `charKer (g, c)` returns the HNF subgroup `ker(c) <= g`.

     Equivalents: PARI/GP `charker`. *)
  val charKer : t * char_elem -> subgroup

  (* `charEvalRational (g, c, x)` returns `r in Q/Z` such that `c(x) = exp(2*pi*i*r)`.

     Equivalents: PARI/GP `chareval`. *)
  val charEvalRational : t * char_elem * IntInf.int list -> Rational.t

  (* `charGalois (g, c)` returns the Galois-conjugacy orbit of character `c`.

     Equivalents: PARI/GP `chargalois`. *)
  val charGalois : t * char_elem -> char_elem list
end

(* Finite permutations on `{1, ..., n}` with Lehmer coding, disjoint cycle
   decomposition, order, and parity.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `numtoperm`, `permtonum`, `permcycles`, `permorder`,
   `permsign`; SymPy `Permutation`; SageMath `Permutation`. *)
signature PERM =
sig
  (* Permutation of `{1, ..., n}` stored as a validated 1-based image vector. *)
  eqtype t

  (* `identity n` returns the identity permutation on `{1, ..., n}` (`n >= 0`). *)
  val identity : int -> t

  (* `fromImages v` validates a 1-based permutation image vector of `{1, ..., n}`.

     Raises: `MathError.Error` with `Domain` if `v` is not a bijection of `{1, ..., n}`. *)
  val fromImages : int vector -> t

  (* `toImages p` returns the 1-based image vector `[p(1), ..., p(n)]`. *)
  val toImages : t -> int vector

  (* `degree p` returns `n`. *)
  val degree : t -> int

  (* `apply (p, i)` returns `p(i)` for `1 <= i <= degree p`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val apply : t * int -> int

  (* `compose (p, q)` returns `(p o q)(i) = p(q(i))`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ. *)
  val compose : t * t -> t

  (* `inv p` returns the inverse permutation `p^-1`. *)
  val inv : t -> t

  (* `cycles p` decomposes `p` into canonical disjoint cycles (including 1-cycles).

     Equivalents: PARI/GP `permcycles`; SymPy `Permutation.full_cyclic_form`. *)
  val cycles : t -> int list list

  (* `order p` computes the multiplicative order of `p` as the LCM of cycle lengths.

     Equivalents: PARI/GP `permorder`; SymPy `Permutation.order`. *)
  val order : t -> IntInf.int

  (* `sign p` returns `1` for even permutations and `~1` for odd permutations.

     Equivalents: PARI/GP `permsign`; SymPy `Permutation.signature`. *)
  val sign : t -> int

  (* `numToPerm (n, k)` returns the `k`-th permutation of `S_n` (`0 <= k < n!`) in PARI's Lehmer order.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k` is out of range.

     Equivalents: PARI/GP `numtoperm`. *)
  val numToPerm : int * IntInf.int -> t

  (* `permToNum p` returns the PARI Lehmer rank `k in [0, n!)` of `p`.

     Equivalents: PARI/GP `permtonum`. *)
  val permToNum : t -> IntInf.int
end
```

#### `lib/math/algebra/math_bits_sig.sml`

```sml
(* Exact integer bit, radix-digit, shift, valuation, and integer-root
   operations over Rune's GMP-backed `IntInf.int`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `binary`, `digits`, `fromdigits`, `bitand`, `bitor`,
   `bitxor`, `bitneg`, `bitnegimply`, `bittest`, `bitset`, `bitclear`,
   `bitflip`, `hammingweight`, `sumdigits`, `shift`, `shiftmul`, `valuation`,
   `logint`, `sqrtint`, `sqrtnint`, `issquare`, `ispower`, `ispolygonal`,
   `exponent`. *)
signature MATH_BITS =
sig
  (* ---- Radix digits and bit operations ---- *)

  (* `digits (x, base)` returns the big-endian digits of `|x|` in `base >= 2` (`[]` for `0`).

     Raises: `MathError.Error` with `Domain` if `base < 2`.

     Equivalents: PARI/GP `digits`; Mathematica `IntegerDigits`; SageMath `Integer.digits`. *)
  val digits : IntInf.int * IntInf.int -> IntInf.int list

  (* `fromDigits (ds, base)` evaluates big-endian digits `ds` in `base >= 2`.

     Raises: `MathError.Error` with `Domain` if `base < 2`.

     Equivalents: PARI/GP `fromdigits`; Mathematica `FromDigits`. *)
  val fromDigits : IntInf.int list * IntInf.int -> IntInf.int

  (* `binary x` returns the big-endian binary digits (`0`/`1`) of `|x|`.

     Equivalents: PARI/GP `binary`. *)
  val binary : IntInf.int -> int list

  (* `sumDigits (x, base)` returns the sum of base-`base` digits of `|x|`.

     Equivalents: PARI/GP `sumdigits`. *)
  val sumDigits : IntInf.int * IntInf.int -> IntInf.int

  (* `hammingWeight x` returns the number of 1-bits in `|x|` (`popcount`).

     Equivalents: PARI/GP `hammingweight`; FLINT `fmpz_popcnt`; SageMath `Integer.popcount`. *)
  val hammingWeight : IntInf.int -> int

  (* `bitLength x` returns the bit length of `|x|` (`0` for `0`).

     Equivalents: FLINT `fmpz_bits`; SageMath `Integer.nbits`. *)
  val bitLength : IntInf.int -> int

  (* `bitTest (x, n)` tests bit `n >= 0` of two's-complement `x`.

     Equivalents: PARI/GP `bittest`. *)
  val bitTest : IntInf.int * int -> bool

  (* `bitSet (x, n)` returns `x` with bit `n >= 0` set to `1`.

     Equivalents: PARI/GP `bitset`. *)
  val bitSet : IntInf.int * int -> IntInf.int

  (* `bitClear (x, n)` returns `x` with bit `n >= 0` cleared to `0`.

     Equivalents: PARI/GP `bitclear`. *)
  val bitClear : IntInf.int * int -> IntInf.int

  (* `bitFlip (x, n)` returns `x` with bit `n >= 0` toggled.

     Equivalents: PARI/GP `bitflip`. *)
  val bitFlip : IntInf.int * int -> IntInf.int

  (* `bitNeg (x, nOpt)` computes bitwise negation (`~x - 1`), truncated to `n` bits when `SOME n` (`n >= 0`).

     Equivalents: PARI/GP `bitneg`. *)
  val bitNeg : IntInf.int * int option -> IntInf.int

  (* `bitNegImply (x, y)` computes `x andb (notb y)`.

     Equivalents: PARI/GP `bitnegimply`. *)
  val bitNegImply : IntInf.int * IntInf.int -> IntInf.int

  (* `shift (x, n)` shifts `x` left by `n` bits (`n >= 0`) or right by `-n` bits toward zero (`n < 0`).

     Equivalents: PARI/GP `shift`. *)
  val shift : IntInf.int * int -> IntInf.int

  (* ---- Valuations, logarithms, and exact integer roots ---- *)

  (* `valuation (x, p)` returns `(v, u)` with `x = p^v * u` and `p` not dividing `u`, or `NONE` if `x = 0`.

     Raises: `MathError.Error` with `Domain` if `|p| <= 1`.

     Equivalents: PARI/GP `valuation`; FLINT `fmpz_remove`; SageMath `Integer.valuation`. *)
  val valuation : IntInf.int * IntInf.int -> (int * IntInf.int) option

  (* `valuationRat (r, p)` returns the signed `p`-adic valuation of nonzero rational `r`, or `NONE` if `r = 0`. *)
  val valuationRat : Rational.t * IntInf.int -> int option

  (* `logInt (x, b)` returns `(e, b^e)` where `e = floor(log_b x)` for `x >= 1`, `b >= 2`.

     Raises: `MathError.Error` with `Domain` if `x < 1` or `b < 2`.

     Equivalents: PARI/GP `logint`; FLINT `fmpz_flog`. *)
  val logInt : IntInf.int * IntInf.int -> int * IntInf.int

  (* `sqrtInt x` returns `(s, rem)` with `s = floor(sqrt x)` and `rem = x - s^2` for `x >= 0`.

     Raises: `MathError.Error` with `Domain` if `x < 0`.

     Equivalents: PARI/GP `sqrtint`; FLINT `fmpz_sqrtrem`; SymPy `integer_nthroot`. *)
  val sqrtInt : IntInf.int -> IntInf.int * IntInf.int

  (* `sqrtnInt (x, n)` returns `floor(x^(1/n))` for `x >= 0`, `n >= 1`.

     Raises: `MathError.Error` with `Domain` if `x < 0` or `n < 1`.

     Equivalents: PARI/GP `sqrtnint`; FLINT `fmpz_root`; SymPy `integer_nthroot`. *)
  val sqrtnInt : IntInf.int * int -> IntInf.int

  (* `isSquare x` returns `SOME s` (`s >= 0`) if `x = s^2`, or `NONE` otherwise.

     Equivalents: PARI/GP `issquare`; FLINT `fmpz_is_square`; SageMath `Integer.is_square`. *)
  val isSquare : IntInf.int -> IntInf.int option

  (* `isPower (x, kOpt)` checks whether `x = r^k` (for specific `k >= 2`, or largest `k >= 2` when `NONE`).

     Equivalents: PARI/GP `ispower`; FLINT `fmpz_is_perfect_power`; SymPy `perfect_power`. *)
  val isPower : IntInf.int * int option -> (int * IntInf.int) option

  (* `isPolygonal (x, s)` returns `SOME n` if `x` is the `n`-th `s`-gonal number (`s >= 3`), or `NONE`.

     Raises: `MathError.Error` with `Domain` if `s < 3`.

     Equivalents: PARI/GP `ispolygonal`. *)
  val isPolygonal : IntInf.int * IntInf.int -> IntInf.int option
end
```

#### `lib/math/algebra/math_data_sig.sml`

```sml
(* Bounded pure-SML reader for PARI/GP external mathematical data packages
   (`elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `datadir`, `read`, `readvec`. *)
signature MATH_DATA =
sig
  (* ---- Parsed GP data literals ---- *)

  (* Minimal AST for plain-text GP literal expressions used across PARI's data packages. *)
  datatype datum =
      DInt of IntInf.int
    | DRat of Rational.t
    | DStr of string
    | DVec of datum vector
    | DVecSmall of int vector
    | DVar of string
    | DAdd of datum * datum
    | DSub of datum * datum
    | DMul of datum * datum
    | DPow of datum * int
    | DNeg of datum

  (* Named PARI external dataset packages. *)
  datatype package =
      EllData
    | SeaData
    | GalData
    | GalPol
    | NfListData
    | NfTables

  (* Data-directory configuration passed explicitly to database-backed queries. *)
  type config = {
    dataDir : string option,    (* Explicit root containing `elldata/`, `seadata/`, etc. *)
    budget : MathBudget.t       (* Maximum file byte size and parse depth. *)
  }

  (* Default configuration checking `RUNE_MATH_DATA` and `PARI_DATADIR` when `dataDir = NONE`. *)
  val defaultConfig : config

  (* `resolveDataDir cfg` resolves the active data root directory, or `NONE` if unavailable. *)
  val resolveDataDir : config -> string option

  (* `packageName pkg` returns the PARI subdirectory name (`"elldata"`, `"seadata"`, etc.). *)
  val packageName : package -> string

  (* `hasPackage (cfg, pkg)` returns `true` iff the package directory is present and readable. *)
  val hasPackage : config * package -> bool

  (* `parseDatum (bdg, text)` parses a single GP literal expression under `bdg`.

     Raises: `MathError.Error` with `Domain` or `Budget` on syntax or size violation. *)
  val parseDatum : MathBudget.t * string -> datum

  (* `loadPackageFile (cfg, pkg, relPath)` reads and parses `<dataDir>/<pkg>/<relPath>`.

     Raises: `MathError.Error` with `DataMissing` if absent or `Budget` if oversized. *)
  val loadPackageFile : config * package * string -> datum

  (* `loadPackageLines (cfg, pkg, relPath)` reads non-empty lines from `<dataDir>/<pkg>/<relPath>` as data literals.

     Raises: `MathError.Error` with `DataMissing` or `Budget`. *)
  val loadPackageLines : config * package * string -> datum list
end
```

### `lib/math/realinf` Extensions (3 signature files, alongside existing 14 `lib/realinf` signatures)

#### `lib/math/realinf/special_ball_sig.sml (PARI extensions)`

```sml
(* PARI/GP 2.19.1 special-function additions merged directly into
   `lib/math/realinf`'s `SPECIAL_BALL` signature (alongside its existing 95
   certified members).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `gammah`, `hyperu`, `besselh1`, `besselh2`, `besseljh`,
   `besseljzero`, `besselyzero`, `lerchphi`, `lerchzeta`, `polylogmult`,
   `zetamult`, `zetamultall`, `zetamultconvert`, `zetamultdual`,
   `gammamellininvinit`, `gammamellininv`, `gammamellininvasymp`, `eta`,
   `weber`, `thetanull`, `thetanullk`, `elljacobi`, `rootsof1`. *)
signature SPECIAL_BALL_EXT =
sig
  (* ---- Gamma half-integers, Tricomi U, and Bessel/Hankel additions ---- *)

  (* Precomputed inverse Mellin transform data for Gamma products (`L`-function kernels). *)
  type gamma_mellin_data

  (* `gammaHalf prec n` computes `Gamma(n + 1/2)` as a certified `RealBall.t`.

     Equivalents: PARI/GP `gammah`. *)
  val gammaHalf : int -> int -> RealBall.t

  (* `hyperU prec (a, b, z)` computes Tricomi's confluent hypergeometric function `U(a, b, z)`.

     Equivalents: PARI/GP `hyperu`; FLINT `acb_hypgeom_u`; Mathematica `HypergeometricU`; mpmath `hyperu`. *)
  val hyperU : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselH1 prec (nu, z)` computes the Hankel function of the first kind `H_nu^(1)(z)`.

     Equivalents: PARI/GP `besselh1`; Mathematica `HankelH1`; mpmath `hankel1`. *)
  val besselH1 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselH2 prec (nu, z)` computes the Hankel function of the second kind `H_nu^(2)(z)`.

     Equivalents: PARI/GP `besselh2`; Mathematica `HankelH2`; mpmath `hankel2`. *)
  val besselH2 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselJH prec (n, z)` computes `J_{n + 1/2}(z)` for integer `n`.

     Equivalents: PARI/GP `besseljh`. *)
  val besselJH : int -> int * ComplexBall.t -> ComplexBall.t

  (* `besselJZero prec (nu, k)` computes the `k`-th positive zero (`k >= 1`) of `J_nu(x)` (`nu > ~1`).

     Equivalents: PARI/GP `besseljzero`; Mathematica `BesselJZero`; mpmath `besseljzero`. *)
  val besselJZero : int -> RealBall.t * int -> RealBall.t

  (* `besselYZero prec (nu, k)` computes the `k`-th positive zero (`k >= 1`) of `Y_nu(x)` (`nu > ~1`).

     Equivalents: PARI/GP `besselyzero`; Mathematica `BesselYZero`; mpmath `besselyzero`. *)
  val besselYZero : int -> RealBall.t * int -> RealBall.t

  (* ---- Lerch transcendent, multiple polylogarithms, and multiple zeta values ---- *)

  (* `lerchPhi prec (lam, s, a)` computes the Lerch transcendent `Phi(lam, s, a) = sum_{n>=0} lam^n / (n + a)^s`.

     Equivalents: PARI/GP `lerchphi`; FLINT `acb_dirichlet_lerch_phi`; Mathematica `LerchPhi`; mpmath `lerchphi`. *)
  val lerchPhi : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `lerchZeta prec (lam, s, a)` computes the Lerch zeta function `L(lam, s, a) = sum_{n>=0} exp(2*pi*i*n*lam) / (n + a)^s`.

     Equivalents: PARI/GP `lerchzeta`. *)
  val lerchZeta : int -> RealBall.t * ComplexBall.t * RealBall.t -> ComplexBall.t

  (* `polylogMult prec (sList, zList)` computes the multiple polylogarithm `Li_{s_1, ..., s_r}(z_1, ..., z_r)`.

     Equivalents: PARI/GP `polylogmult`. *)
  val polylogMult : int -> int list * ComplexBall.t list -> ComplexBall.t

  (* `zetaMult prec sList` computes the multiple zeta value `zeta(s_1, ..., s_r)` (`s_1 >= 2`).

     Equivalents: PARI/GP `zetamult`. *)
  val zetaMult : int -> int list -> RealBall.t

  (* `zetaMultAll prec weight` computes all multiple zeta values up to `weight` indexed by binary compositions.

     Equivalents: PARI/GP `zetamultall`. *)
  val zetaMultAll : int -> int -> RealBall.t vector

  (* `zetaMultConvert (sList, formatFlag)` converts between evec, avec, and index MZV representations.

     Equivalents: PARI/GP `zetamultconvert`. *)
  val zetaMultConvert : int list * int -> int list

  (* `zetaMultDual sList` computes the dual admissible MZV index tuple of `sList`.

     Equivalents: PARI/GP `zetamultdual`. *)
  val zetaMultDual : int list -> int list

  (* ---- Inverse Mellin transforms of Gamma products (Dokchitser/Molin kernels) ---- *)

  (* `gammaMellinInvInit prec {gammaShifts, derivOrder}` precomputes inverse Mellin data for `prod Gamma((s + a_j)/2)`.

     Equivalents: PARI/GP `gammamellininvinit`. *)
  val gammaMellinInvInit : int -> {gammaShifts : ComplexBall.t list, derivOrder : int} -> gamma_mellin_data

  (* `gammaMellinInv prec (data, t)` evaluates the inverse Mellin transform `K(t)` at `t`.

     Equivalents: PARI/GP `gammamellininv`. *)
  val gammaMellinInv : int -> gamma_mellin_data * ComplexBall.t -> ComplexBall.t

  (* `gammaMellinInvAsymp prec (gammaShifts, t, derivOrder)` evaluates the asymptotic expansion of `K(t)` for large `t`.

     Equivalents: PARI/GP `gammamellininvasymp`. *)
  val gammaMellinInvAsymp : int -> ComplexBall.t list * ComplexBall.t * int -> ComplexBall.t

  (* ---- Dedekind eta, Weber functions, theta nulls, Jacobi elliptic, and roots of unity ---- *)

  (* `dedekindEta prec tau` computes Dedekind's eta function `eta(tau)` on the upper half-plane `Im(tau) > 0`.

     Equivalents: PARI/GP `eta`; FLINT `acb_modular_eta`; Mathematica `DedekindEta`; SageMath `dedekind_eta`. *)
  val dedekindEta : int -> ComplexBall.t -> ComplexBall.t

  (* `weber prec (kind, tau)` computes Weber's modular functions `f(tau)` (`kind=0`), `f_1(tau)` (`kind=1`), or `f_2(tau)` (`kind=2`).

     Equivalents: PARI/GP `weber`. *)
  val weber : int -> int * ComplexBall.t -> ComplexBall.t

  (* `thetaNull prec (q, k)` evaluates `theta_1^(k)(0, q)` / theta nullwert derivatives.

     Equivalents: PARI/GP `thetanull`, `thetanullk`. *)
  val thetaNull : int -> ComplexBall.t * int -> ComplexBall.t

  (* `ellJacobi prec (z, tau)` computes the Jacobi elliptic triple `(sn, cn, dn)` at `(z, tau)`.

     Equivalents: PARI/GP `elljacobi`; FLINT `acb_elliptic_p`; Mathematica `JacobiSN`, `JacobiCN`, `JacobiDN`; mpmath `ellipfun`. *)
  val ellJacobi : int -> ComplexBall.t * ComplexBall.t -> {sn : ComplexBall.t, cn : ComplexBall.t, dn : ComplexBall.t}

  (* `rootsOf1 prec n` computes the primitive `n`-th root of unity `exp(2*pi*i/n)` (`n >= 1`).

     Equivalents: PARI/GP `rootsof1`. *)
  val rootsOf1 : int -> int -> ComplexBall.t
end
```

#### `lib/math/realinf/ball_analysis_sig.sml`

```sml
(* Arbitrary-precision numerical integration, infinite sums and products,
   limit and asymptotic extrapolation, numerical differentiation, continued
   fractions, and real root finding on `RealBall.t` / `ComplexBall.t`.

   Functions that use heuristic acceleration without a formal truncation proof
   return `{value, rigor}` tagged `MathError.Heuristic` alongside certified
   routines tagged `MathError.Certified`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `intnum*`, `intcirc`, `sumalt`, `sumpos`, `sumnum*`,
   `sumeulerrat`, `suminf`, `prodeuler`, `prodeulerrat`, `prodinf`,
   `prodnumrat`, `limitnum`, `asympnum`, `asympnumraw`, `derivnum`, `solve`,
   `solvestep`, `contfracinit`, `contfraceval`, `laurentseries`. *)
signature BALL_ANALYSIS =
sig
  (* ---- Types ---- *)

  (* Numerical result tagged with explicit mathematical certification status. *)
  type 'a approx = {
    value : 'a,
    rigor : MathError.rigor
  }

  (* Integration endpoint with optional algebraic/exponential singularity behavior. *)
  datatype endpoint =
      Finite of RealBall.t
    | PosInf
    | NegInf
    | SingFinite of {point : RealBall.t, alpha : RealBall.t}   (* `(x - point)^alpha` endpoint behavior. *)
    | ExpDecay of {sign : int, rate : RealBall.t}              (* `exp(-rate * |x|)` decay at `+/- oo`. *)

  (* Precomputed double-exponential integration weights (`intnuminit`). *)
  type intnum_tab

  (* Precomputed Gauss-Legendre integration nodes and weights (`intnumgaussinit`). *)
  type gauss_tab

  (* Precomputed function-sampling table for numerical integration (`intfuncinit`). *)
  type intfunc_tab

  (* Precomputed Euler-Maclaurin / Abel-Plana / Lagrange / Monien summation table. *)
  type sumnum_tab

  (* Precomputed continued-fraction evaluation structure (`contfracinit`). *)
  type cf_tab

  (* ---- Numerical integration ---- *)

  (* `intNumInit prec (a, b, mOpt)` precomputes double-exponential quadrature weights for interval `[a, b]`.

     Equivalents: PARI/GP `intnuminit`. *)
  val intNumInit : int -> endpoint * endpoint * int option -> intnum_tab

  (* `intNum prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` using double-exponential quadrature.

     Equivalents: PARI/GP `intnum`; mpmath `quad`. *)
  val intNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> ComplexBall.t approx

  (* `intNumGaussInit prec nOpt` precomputes `n`-point Gauss-Legendre nodes and weights on `[-1, 1]`.

     Equivalents: PARI/GP `intnumgaussinit`. *)
  val intNumGaussInit : int -> int option -> gauss_tab

  (* `intNumGauss prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` via Gauss-Legendre quadrature.

     Equivalents: PARI/GP `intnumgauss`. *)
  val intNumGauss : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t * gauss_tab option -> ComplexBall.t approx

  (* `intCirc prec (f, center, radius, tabOpt)` computes the Cauchy contour integral `(1/(2*pi*i)) * oint f(z) dz` around `|z - center| = radius`.

     Equivalents: PARI/GP `intcirc`. *)
  val intCirc : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * RealBall.t * intnum_tab option -> ComplexBall.t approx

  (* `intNumOsc prec (f, a, phaseFunc)` integrates an oscillatory function on `[a, +oo)` via alternating zero-to-zero summation.

     Equivalents: PARI/GP `intnumosc`; mpmath `quadosc`. *)
  val intNumOsc : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * (int -> RealBall.t -> RealBall.t) -> RealBall.t approx

  (* `intNumRomb prec (f, a, b)` integrates `f` on `[a, b]` using Romberg extrapolation.

     Equivalents: PARI/GP `intnumromb`. *)
  val intNumRomb : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx

  (* `intFuncInit prec (f, a, b, tabOpt)` tabulates `f` at double-exponential abscissas for repeated parameterized integrals.

     Equivalents: PARI/GP `intfuncinit`. *)
  val intFuncInit : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> intfunc_tab

  (* ---- Infinite sums and products ---- *)

  (* `sumAlt prec (f, start)` accelerates an alternating series `sum_{k >= start} f(k)` via Cohen-Villegas-Zagier Chebyshev acceleration.

     Equivalents: PARI/GP `sumalt`; mpmath `nsum`. *)
  val sumAlt : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumPos prec (f, start)` accelerates a positive series `sum_{k >= start} f(k)` via van Wijngaarden's condensation trick + `sumAlt`.

     Equivalents: PARI/GP `sumpos`. *)
  val sumPos : int -> (int -> IntInf.int -> RealBall.t) * IntInf.int -> RealBall.t approx

  (* `sumInf prec (f, start)` sums a rapidly convergent series until terms drop below working precision.

     Equivalents: PARI/GP `suminf`. *)
  val sumInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumNumInit prec asympOpt` precomputes Euler-Maclaurin summation weights.

     Equivalents: PARI/GP `sumnuminit`. *)
  val sumNumInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNum prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Euler-Maclaurin summation.

     Equivalents: PARI/GP `sumnum`. *)
  val sumNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumApInit prec asympOpt` precomputes Abel-Plana summation weights.

     Equivalents: PARI/GP `sumnumapinit`. *)
  val sumNumApInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumAp prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Abel-Plana quadrature.

     Equivalents: PARI/GP `sumnumap`. *)
  val sumNumAp : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumLagrangeInit prec asympOpt` precomputes Lagrange-interpolation summation weights.

     Equivalents: PARI/GP `sumnumlagrangeinit`. *)
  val sumNumLagrangeInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumLagrange prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Lagrange extrapolation.

     Equivalents: PARI/GP `sumnumlagrange`. *)
  val sumNumLagrange : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumMonienInit prec asympOpt` precomputes Monien Gaussian-quadrature summation weights.

     Equivalents: PARI/GP `sumnummonieninit`. *)
  val sumNumMonienInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumMonien prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Monien summation.

     Equivalents: PARI/GP `sumnummonien`. *)
  val sumNumMonien : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumRat prec (numCoeffs, denCoeffs, start)` computes the exact/high-precision sum `sum_{n >= start} P(n) / Q(n)` using digamma/polygamma.

     Equivalents: PARI/GP `sumnumrat`. *)
  val sumNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t

  (* `sumNumSidi prec (f, start)` accelerates `sum_{k >= start} f(k)` using Sidi's d-transformation.

     Equivalents: PARI/GP `sumnumsidi`. *)
  val sumNumSidi : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumEulerRat prec (numCoeffs, denCoeffs, startPrime)` sums `sum_{p >= startPrime} P(p)/Q(p)` over primes via prime zeta `P(s)`.

     Equivalents: PARI/GP `sumeulerrat`. *)
  val sumEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t

  (* `prodInf prec (f, start)` computes `prod_{k >= start} (1 + f(k))` until factors converge to working precision.

     Equivalents: PARI/GP `prodinf`. *)
  val prodInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `prodEuler prec (f, startPrime, endPrime)` computes `prod_{p in [startPrime, endPrime]} f(p)` over primes.

     Equivalents: PARI/GP `prodeuler`. *)
  val prodEuler : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int * IntInf.int -> ComplexBall.t

  (* `prodEulerRat prec (numCoeffs, denCoeffs, startPrime)` computes `prod_{p >= startPrime} P(p)/Q(p)` over all primes via zeta/Mobius expansion.

     Equivalents: PARI/GP `prodeulerrat`. *)
  val prodEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t

  (* `prodNumRat prec (numCoeffs, denCoeffs, start)` computes `prod_{n >= start} P(n)/Q(n)` via Gamma ratios.

     Equivalents: PARI/GP `prodnumrat`. *)
  val prodNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t

  (* ---- Limits, asymptotics, numerical derivatives, roots, and continued fractions ---- *)

  (* `limitNum prec (f, alphaOpt)` extrapolates `lim_{n -> oo} f(n)` using Zagier/Richardson acceleration.

     Equivalents: PARI/GP `limitnum`; mpmath `limit`. *)
  val limitNum : int -> (int -> IntInf.int -> ComplexBall.t) * RealBall.t option -> ComplexBall.t approx

  (* `asympNum prec (f, alphaOpt)` extracts rational leading asymptotic coefficients of `f(n)` as `n -> oo`.

     Equivalents: PARI/GP `asympnum`. *)
  val asympNum : int -> (int -> IntInf.int -> RealBall.t) * RealBall.t option -> Rational.t list approx

  (* `asympNumRaw prec (f, limitVal, alphaOpt)` extracts floating-point asymptotic expansion coefficients of `f(n)`.

     Equivalents: PARI/GP `asympnumraw`. *)
  val asympNumRaw : int -> (int -> IntInf.int -> ComplexBall.t) * ComplexBall.t * RealBall.t option -> ComplexBall.t list approx

  (* `derivNum prec (f, z, order)` computes the `order`-th numerical derivative `f^(order)(z)` via Cauchy contour or AD jets.

     Equivalents: PARI/GP `derivnum`; mpmath `diff`. *)
  val derivNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> ComplexBall.t approx

  (* `solveReal prec (f, a, b)` finds a root of continuous real `f` on sign-changing bracket `[a, b]` by Brent/Dekker bisection.

     Equivalents: PARI/GP `solve`; mpmath `findroot`. *)
  val solveReal : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx

  (* `solveStep prec (f, a, b, step)` scans `[a, b]` by `step` for a sign change and refines the first root.

     Equivalents: PARI/GP `solvestep`. *)
  val solveStep : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t * RealBall.t -> RealBall.t option approx

  (* `contFracInit (terms, maxDepthOpt)` precomputes partial-quotient combinators for continued fraction evaluation.

     Equivalents: PARI/GP `contfracinit`. *)
  val contFracInit : RealBall.t vector * int option -> cf_tab

  (* `contFracEval prec (tab, z)` evaluates the continued fraction represented by `tab` at `z`.

     Equivalents: PARI/GP `contfraceval`. *)
  val contFracEval : int -> cf_tab * ComplexBall.t -> ComplexBall.t

  (* `laurentSeries prec (f, z0, order)` computes the Laurent expansion of meromorphic `f` around `z0` up to `order` terms.

     Equivalents: PARI/GP `laurentseries`. *)
  val laurentSeries : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> {valuation : int, coeffs : ComplexBall.t vector} approx
end
```

#### `lib/math/realinf/l_series_sig.sml`

```sml
(* Pure analytic Dokchitser / Cohen-Molin functional-equation L-series engine
   sitting in `lib/math/realinf` so `lib/math/nf` (`bnrL1`), `lib/math/curve`
   (`ellL1`, `ellAnalyticRank`, `ellBsd`, `ellHeegner`), `lib/math/modform`,
   and `lib/math/lfun` share one cycle-free analytic L-series core.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunlambda`,
   `lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`, `lfunrootres`,
   `lfuntheta`, `lfunthetainit`, `lfunthetacost`, `lfuncost`; FLINT
   `acb_dirichlet`; SageMath `Dokchitser`. *)
signature L_SERIES =
sig
  (* ---- Types ---- *)

  (* Polar singularity `{pole, residue}` of a completed L-function `Lambda(s)`. *)
  type polar_part = {
    pole : ComplexBall.t,
    principalPart : ComplexBall.t list   (* Laurent coefficients `(s - pole)^(-1), (s - pole)^(-2), ...`. *)
  }

  (* Functional-equation specification of a motivic/analytic L-series `L(s) = sum a_n n^(-s)`. *)
  type spec = {
    an : int -> int -> ComplexBall.t vector,          (* `an prec n` returns `[a_1, ..., a_n]`. *)
    dualAn : (int -> int -> ComplexBall.t vector) option, (* Dual coefficients `a*_n` (`NONE` if self-dual or conjugate). *)
    gammaShifts : ComplexBall.t list,                 (* `V_j` in `gamma(s) = prod Gamma_R(s + V_j)`. *)
    weight : int,                                     (* Motivic weight `k` (`s <-> k - s`). *)
    conductor : RealBall.t,                           (* Analytic conductor `N > 0`. *)
    rootNumber : ComplexBall.t option,                (* Root number `eps` (`|eps| = 1`); `NONE` to compute from feq. *)
    poles : polar_part list                           (* Poles of `Lambda(s)` (`[]` if entire). *)
  }

  (* Precomputed evaluation context for a domain box `[sigma_min, sigma_max] x [-tMax, tMax]`. *)
  type ldata

  (* Precomputed theta-function evaluator `theta(t)` for `L(s)`. *)
  type theta_data

  (* Domain box for precomputation. *)
  type domain_box = {
    center : RealBall.t,
    halfWidth : RealBall.t,
    tMax : RealBall.t,
    derivOrder : int
  }

  (* ---- Initialization and cost estimation ---- *)

  (* `cost prec (s, box)` estimates `(numTerms, workingBitPrec)` required to evaluate `s` on `box`.

     Equivalents: PARI/GP `lfuncost`. *)
  val cost : int -> spec * domain_box -> {terms : int, workBits : int}

  (* `init prec (s, box)` precomputes inverse-Mellin tables and Dirichlet coefficients for `s` on `box`.

     Equivalents: PARI/GP `lfuninit`. *)
  val init : int -> spec * domain_box -> ldata

  (* `specOf h` returns the underlying functional-equation specification of `h`. *)
  val specOf : ldata -> spec

  (* ---- Evaluation, derivatives, zeros, and functional equation ---- *)

  (* `eval prec (h, s, derivOrder)` evaluates the `derivOrder`-th derivative `L^(derivOrder)(s)`.

     Equivalents: PARI/GP `lfun`. *)
  val eval : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* `lambda prec (h, s, derivOrder)` evaluates the completed L-function `Lambda^(derivOrder)(s)`.

     Equivalents: PARI/GP `lfunlambda`. *)
  val lambda : int -> ldata * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* `hardy prec (h, t)` evaluates the real-valued Hardy Z-function on the critical line `Re(s) = k/2`.

     Equivalents: PARI/GP `lfunhardy`. *)
  val hardy : int -> ldata * RealBall.t -> RealBall.t BallAnalysis.approx

  (* `orderZero prec (h, tolBitsOpt)` computes the analytic order of vanishing at the central point `k/2` and leading derivative.

     Equivalents: PARI/GP `lfunorderzero`. *)
  val orderZero : int -> ldata * int option -> {order : int, leadingCoeff : ComplexBall.t} BallAnalysis.approx

  (* `zeros prec (h, tRange)` locates zeros of `L(k/2 + i*t)` for `t` in `[tMin, tMax]`.

     Equivalents: PARI/GP `lfunzeros`. *)
  val zeros : int -> ldata * (RealBall.t * RealBall.t) -> RealBall.t list BallAnalysis.approx

  (* `checkFeq prec (h, tOpt)` checks the functional equation at test points, returning the bit accuracy of agreement (`< 0` means good).

     Equivalents: PARI/GP `lfuncheckfeq`. *)
  val checkFeq : int -> ldata * RealBall.t option -> int

  (* `rootRes prec h` computes the missing root number `eps` and polar residues from the functional equation.

     Equivalents: PARI/GP `lfunrootres`. *)
  val rootRes : int -> ldata -> {rootNumber : ComplexBall.t, poles : polar_part list} BallAnalysis.approx

  (* ---- Theta series ---- *)

  (* `thetaCost prec (s, tMin, derivOrder)` estimates the number of terms needed for `theta(t)`.

     Equivalents: PARI/GP `lfunthetacost`. *)
  val thetaCost : int -> spec * RealBall.t * int -> int

  (* `thetaInit prec (s, tMin, derivOrder)` precomputes a theta-series evaluator for `s`.

     Equivalents: PARI/GP `lfunthetainit`. *)
  val thetaInit : int -> spec * RealBall.t * int -> theta_data

  (* `theta prec (th, t, derivOrder)` evaluates the `derivOrder`-th derivative of the theta function at `t`.

     Equivalents: PARI/GP `lfuntheta`. *)
  val theta : int -> theta_data * ComplexBall.t * int -> ComplexBall.t BallAnalysis.approx

  (* ---- Algebraic combinators on L-series ---- *)

  (* `mul (s1, s2)` forms the product L-series `L_1(s) * L_2(s)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val mul : spec * spec -> spec

  (* `divL (s1, s2)` forms the quotient L-series `L_1(s) / L_2(s)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val divL : spec * spec -> spec

  (* `dual s` forms the dual L-series `L*(s)`.

     Equivalents: PARI/GP `lfundual`. *)
  val dual : spec -> spec

  (* `shift (s, d)` forms the shifted L-series `L(s - d)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val shift : spec * Rational.t -> spec
end
```

### `lib/math/nt` (7 signature files)

#### `lib/math/nt/prime_sig.sml`

```sml
(* Prime generation, sieves, primality testing (BPSW, APR-CL, ECPP),
   independently verifiable primality certificates, and prime counting.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `isprime`, `ispseudoprime`, `isprimepower`,
   `ispseudoprimepower`, `primecert`, `primecertisvalid`, `primecertexport`,
   `prime`, `primes`, `nextprime`, `precprime`, `primepi`, `randomprime`,
   `primeisregular`; FLINT `n_is_prime`, `fmpz_is_probabprime`, `aprcl`;
   SageMath `is_prime`, `next_prime`, `prime_pi`; SymPy `isprime`, `primepi`. *)
signature PRIME =
sig
  (* ---- Types ---- *)

  (* Independently checkable primality certificate (Pratt / Pocklington / Atkin-Morain ECPP chain). *)
  type cert

  (* Output format for exporting primality certificates. *)
  datatype cert_format =
      CertPari     (* PARI/GP nested-vector ECPP/Pratt certificate format. *)
    | CertPrimo    (* Primo-compatible text certificate format. *)
    | CertJson     (* Structured JSON certificate for external verifiers. *)

  (* ---- Primality testing and unconditional certificates ---- *)

  (* `isPseudoPrime n` tests whether `n > 1` is a Baillie-PSW strong pseudoprime.

     Equivalents: PARI/GP `ispseudoprime`; FLINT `fmpz_is_probabprime`; SymPy `isprime`. *)
  val isPseudoPrime : IntInf.int -> bool

  (* `isPseudoPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` a BPSW pseudoprime, or `NONE`.

     Equivalents: PARI/GP `ispseudoprimepower`. *)
  val isPseudoPrimePower : IntInf.int -> (IntInf.int * int) option

  (* `isPrime n` proves unconditionally whether `n > 1` is prime via trial division, deterministic Miller-Rabin, APR-CL, or ECPP.

     Equivalents: PARI/GP `isprime`; FLINT `is_prime_aprcl`; Mathematica `PrimeQ`; SageMath `is_prime`. *)
  val isPrime : IntInf.int -> bool

  (* `isPrimePower n` returns `SOME (p, k)` (`k >= 1`) if `n = p^k` with `p` unconditionally prime, or `NONE`.

     Equivalents: PARI/GP `isprimepower`; SageMath `is_prime_power`. *)
  val isPrimePower : IntInf.int -> (IntInf.int * int) option

  (* `provePrime n` constructs an unconditionally checkable ECPP/Pratt primality certificate for `n`, or `NONE` if composite.

     Equivalents: PARI/GP `primecert`. *)
  val provePrime : IntInf.int -> cert option

  (* `verifyCert c` independently checks every step of certificate `c` without trusting the prover.

     Equivalents: PARI/GP `primecertisvalid`. *)
  val verifyCert : cert -> bool

  (* `certifiedPrime c` returns the integer `n` whose primality `c` certifies. *)
  val certifiedPrime : cert -> IntInf.int

  (* `exportCert (fmt, c)` serializes certificate `c` into format `fmt`.

     Equivalents: PARI/GP `primecertexport`. *)
  val exportCert : cert_format * cert -> string

  (* ---- Prime enumeration and counting ---- *)

  (* `nextPrime n` returns the smallest prime `p >= n`.

     Equivalents: PARI/GP `nextprime`; FLINT `fmpz_nextprime`; SymPy `nextprime`. *)
  val nextPrime : IntInf.int -> IntInf.int

  (* `precPrime n` returns `SOME p` for the largest prime `p <= n`, or `NONE` if `n < 2`.

     Equivalents: PARI/GP `precprime`; SymPy `prevprime`. *)
  val precPrime : IntInf.int -> IntInf.int option

  (* `nthPrime k` returns the `k`-th prime (`k >= 1`, with `nthPrime 1 = 2`).

     Raises: `MathError.Error` with `Domain` if `k < 1`.

     Equivalents: PARI/GP `prime`; SymPy `prime`; Mathematica `Prime`. *)
  val nthPrime : int -> IntInf.int

  (* `firstPrimes n` returns the vector of the first `n` primes (`n >= 0`).

     Equivalents: PARI/GP `primes(n)`. *)
  val firstPrimes : int -> IntInf.int vector

  (* `primesInRange (lo, hi)` returns all primes `p` with `lo <= p <= hi` in ascending order.

     Equivalents: PARI/GP `primes([lo, hi])`; SymPy `primerange`. *)
  val primesInRange : IntInf.int * IntInf.int -> IntInf.int vector

  (* `primePi x` computes the exact prime-counting function `pi(x)` (Meissel-Lehmer / Lagarias-Miller-Odlyzko).

     Equivalents: PARI/GP `primepi`; Mathematica `PrimePi`; SymPy `primepi`. *)
  val primePi : IntInf.int -> IntInf.int

  (* `randomPrime (rng, bound, congruenceOpt)` draws a uniform random prime `< bound` (optionally congruent to `a mod q`), returning `(p, nextRng)`.

     Raises: `MathError.Error` with `Domain` if `bound <= 2` or no prime exists in the class.

     Equivalents: PARI/GP `randomprime`; SageMath `random_prime`. *)
  val randomPrime : Random.gen * IntInf.int * (IntInf.int * IntInf.int) option -> IntInf.int * Random.gen

  (* `isRegularPrime p` tests whether odd prime `p` is regular (does not divide the numerators of `B_2, ..., B_{p-3}`).

     Raises: `MathError.Error` with `NotPrime` if `p` is not an odd prime.

     Equivalents: PARI/GP `primeisregular`. *)
  val isRegularPrime : IntInf.int -> bool
end
```

#### `lib/math/nt/factor_int_sig.sml`

```sml
(* Multi-stage arbitrary-precision integer factorization (trial division,
   Pollard rho/Brent, Shanks SQUFOF, Lenstra ECM, and MPQS), fast Lehmer/
   half-GCD arithmetic, and divisor enumeration with explicit proof provenance.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factorint`, `factorback`, `divisors`,
   `divisorslenstra`, `gcd`, `gcdext`, `bezout`, `halfgcd`, `lcm`, `divrem`,
   `addprimes`, `removeprimes`; FLINT `fmpz_factor`, `qsieve`; SageMath
   `factor`; SymPy `factorint`. *)
signature FACTOR_INT =
sig
  (* ---- Types ---- *)

  (* Explicit factorization options replacing PARI's global `factor_proven`, `factorlimit`, and `addprimes`. *)
  type opts = {
    prove : bool,                      (* If `true`, prove every prime factor unconditionally (`Proven`). *)
    trialLimit : IntInf.int option,    (* Optional partial trial-division bound (`NONE` = complete factorization). *)
    extraPrimes : IntInf.int list,     (* Explicit auxiliary primes tested before general factoring (replaces `addprimes`). *)
    budget : MathBudget.t              (* Work budget capping ECM/MPQS effort. *)
  }

  (* Canonical prime-power factorization of a nonzero integer `n = sign * prod p_i^e_i`. *)
  type factorization = {
    sign : int,                           (* `1` for positive, `~1` for negative, `0` for zero. *)
    factors : (IntInf.int * int) list,    (* Strictly ascending `(prime, positiveExponent)` pairs. *)
    provenance : MathError.provenance     (* `Proven` iff every factor passed unconditional primality proof. *)
  }

  (* Default options: complete factorization with BPSW primality (`prove = false`) and `MathBudget.default`. *)
  val defaultOpts : opts

  (* ---- Integer factorization ---- *)

  (* `factor opts n` factors `n` into canonical prime powers according to `opts`.

     Equivalents: PARI/GP `factorint`; FLINT `fmpz_factor`; Mathematica `FactorInteger`; SymPy `factorint`. *)
  val factor : opts -> IntInf.int -> factorization

  (* `factorInt n` factors `n` completely using `defaultOpts`.

     Equivalents: PARI/GP `factorint(n)`. *)
  val factorInt : IntInf.int -> factorization

  (* `factorIntProven n` factors `n` completely with unconditional primality proofs on every factor.

     Equivalents: PARI/GP `factorint` with `factor_proven = 1`. *)
  val factorIntProven : IntInf.int -> factorization

  (* `factorRational opts r` factors nonzero rational `r` into signed prime powers (negative exponents for denominator primes).

     Raises: `MathError.Error` with `Domain` if `Rational.isZero r`.

     Equivalents: PARI/GP `factor(p/q)`. *)
  val factorRational : opts -> Rational.t -> {sign : int, factors : (IntInf.int * int) list, provenance : MathError.provenance}

  (* `factorBack f` multiplies `sign * prod p^e` back into an exact `IntInf.int`.

     Equivalents: PARI/GP `factorback`. *)
  val factorBack : factorization -> IntInf.int

  (* `factorBackList (pairs, modOpt)` multiplies `prod b_i^e_i` (optionally reduced modulo `m`).

     Equivalents: PARI/GP `factorback(fa, nf_or_mod)`. *)
  val factorBackList : (IntInf.int * int) list * IntInf.int option -> IntInf.int

  (* ---- Divisors and GCD / half-GCD ---- *)

  (* `divisors n` returns all positive divisors of `|n|` in ascending order.

     Raises: `MathError.Error` with `Domain` if `n = 0`.

     Equivalents: PARI/GP `divisors`; SymPy `divisors`; Mathematica `Divisors`. *)
  val divisors : IntInf.int -> IntInf.int vector

  (* `divisorsFactored n` returns each positive divisor of `|n|` paired with its prime factorization. *)
  val divisorsFactored : IntInf.int -> (IntInf.int * factorization) vector

  (* `divisorsLenstra (n, r, s)` returns all divisors `d` of `n` satisfying `d = r (mod s)` with `s > n^(1/3)` via Coppersmith/Lenstra.

     Raises: `MathError.Error` with `Domain` if `s <= 0` or `n <= 0`.

     Equivalents: PARI/GP `divisorslenstra`. *)
  val divisorsLenstra : IntInf.int * IntInf.int * IntInf.int -> IntInf.int list

  (* `gcd (a, b)` computes the non-negative greatest common divisor of `a` and `b` via Lehmer/binary GCD.

     Equivalents: PARI/GP `gcd`; FLINT `fmpz_gcd`. *)
  val gcd : IntInf.int * IntInf.int -> IntInf.int

  (* `gcdExt (a, b)` returns `{g, u, v}` satisfying `u * a + v * b = g = gcd (a, b)`.

     Equivalents: PARI/GP `gcdext`, `bezout`; FLINT `fmpz_xgcd`. *)
  val gcdExt : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int}

  (* `halfGcd (a, b)` performs one Lehmer/Schonhage half-GCD step returning the `2x2` unimodular matrix `M` and reduced pair `(a', b')`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfGcd : IntInf.int * IntInf.int -> {m00 : IntInf.int, m01 : IntInf.int, m10 : IntInf.int, m11 : IntInf.int, a : IntInf.int, b : IntInf.int}

  (* `lcm (a, b)` computes the non-negative least common multiple of `a` and `b`.

     Equivalents: PARI/GP `lcm`; FLINT `fmpz_lcm`. *)
  val lcm : IntInf.int * IntInf.int -> IntInf.int

  (* `divRem (a, b)` returns Euclidean quotient and remainder `(q, r)` matching PARI's `divrem`.

     Raises: `MathError.Error` with `DivByZero` if `b = 0`.

     Equivalents: PARI/GP `divrem`. *)
  val divRem : IntInf.int * IntInf.int -> IntInf.int * IntInf.int
end
```

#### `lib/math/nt/arith_fn_sig.sml`

```sml
(* Classical multiplicative arithmetic functions, quadratic/Hilbert symbols,
   Dedekind sums, Ramanujan tau, and finite Dirichlet series arithmetic.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `eulerphi`, `moebius`, `sigma`, `numdiv`, `omega`,
   `bigomega`, `core`, `coredisc`, `isfundamental`, `issquarefree`,
   `ispowerful`, `istotient`, `kronecker`, `hilbert`, `sumdedekind`,
   `ramanujantau`, `dirmul`, `dirdiv`, `direuler`, `dirpowers`,
   `dirpowerssum`, `sumdiv`, `sumdivmult`; FLINT `arith.h`; SymPy `ntheory`. *)
signature ARITH_FN =
sig
  (* ---- Classical arithmetic functions ---- *)

  (* `eulerPhi n` computes Euler's totient function `phi(|n|)`.

     Equivalents: PARI/GP `eulerphi`; FLINT `fmpz_euler_phi`; Mathematica `EulerPhi`; SymPy `totient`. *)
  val eulerPhi : IntInf.int -> IntInf.int

  (* `isTotient n` returns `SOME k` if `eulerPhi k = n`, or `NONE` if `n` is a nontotient.

     Equivalents: PARI/GP `istotient`. *)
  val isTotient : IntInf.int -> IntInf.int option

  (* `moebius n` returns the Mobius function `mu(n)` in `{~1, 0, 1}`.

     Equivalents: PARI/GP `moebius`; FLINT `fmpz_moebius_mu`; Mathematica `MoebiusMu`; SymPy `mobius`. *)
  val moebius : IntInf.int -> int

  (* `sigma (n, k)` returns the sum of `k`-th powers of positive divisors `sigma_k(n)` (`k >= 0`).

     Equivalents: PARI/GP `sigma`; FLINT `fmpz_divisor_sigma`; Mathematica `DivisorSigma`. *)
  val sigma : IntInf.int * int -> IntInf.int

  (* `numDiv n` returns the number of positive divisors `d(n) = sigma_0(n)`.

     Equivalents: PARI/GP `numdiv`; Mathematica `DivisorSigma[0, n]`. *)
  val numDiv : IntInf.int -> IntInf.int

  (* `omega n` returns the number of distinct prime factors of `n`.

     Equivalents: PARI/GP `omega`; Mathematica `PrimeNu`. *)
  val omega : IntInf.int -> int

  (* `bigOmega n` returns the number of prime factors of `n` counted with multiplicity.

     Equivalents: PARI/GP `bigomega`; Mathematica `PrimeOmega`. *)
  val bigOmega : IntInf.int -> int

  (* `core n` returns `(c, f)` with `n = c * f^2` where `c` is squarefree (`f >= 0`).

     Equivalents: PARI/GP `core`; SageMath `squarefree_part`. *)
  val core : IntInf.int -> IntInf.int * IntInf.int

  (* `coreDisc n` returns `(d, f)` with `n = d * f^2` where `d` is a fundamental discriminant (or `1`).

     Equivalents: PARI/GP `coredisc`; SageMath `fundamental_discriminant`. *)
  val coreDisc : IntInf.int -> IntInf.int * IntInf.int

  (* `isFundamental d` returns `true` iff `d` is a fundamental discriminant (`d = 1` or field discriminant of a quadratic field).

     Equivalents: PARI/GP `isfundamental`; SageMath `is_fundamental_discriminant`. *)
  val isFundamental : IntInf.int -> bool

  (* `isSquareFree n` returns `true` iff `n <> 0` and no square prime divides `n`.

     Equivalents: PARI/GP `issquarefree`. *)
  val isSquareFree : IntInf.int -> bool

  (* `isPowerful n` returns `true` iff every prime factor of `n` divides `n` at least twice.

     Equivalents: PARI/GP `ispowerful`. *)
  val isPowerful : IntInf.int -> bool

  (* ---- Quadratic reciprocity, Hilbert symbol, Dedekind sums, Ramanujan tau ---- *)

  (* `kronecker (a, b)` computes the Kronecker-Jacobi-Legendre symbol `(a / b)` in `{~1, 0, 1}`.

     Equivalents: PARI/GP `kronecker`; FLINT `fmpz_jacobi`; SageMath `kronecker_symbol`. *)
  val kronecker : IntInf.int * IntInf.int -> int

  (* `hilbert (a, b, pOpt)` computes the local Hilbert symbol `(a, b)_p` in `{~1, 1}` (`NONE` = real archimedean place `oo`).

     Raises: `MathError.Error` with `Domain` if `a = 0`, `b = 0`, or `p` is not prime.

     Equivalents: PARI/GP `hilbert`; SageMath `hilbert_symbol`. *)
  val hilbert : Rational.t * Rational.t * IntInf.int option -> int

  (* `sumDedekind (h, k)` computes the exact Dedekind sum `s(h, k)` for `k > 0`, `gcd (h, k) = 1`.

     Raises: `MathError.Error` with `Domain` if `k <= 0` or `gcd (h, k) <> 1`.

     Equivalents: PARI/GP `sumdedekind`; FLINT `arith_dedekind_sum`; Mathematica `DedekindSum`. *)
  val sumDedekind : IntInf.int * IntInf.int -> Rational.t

  (* `ramanujanTau n` computes Ramanujan's tau function `tau(n)` (coefficient of `q^n` in `Delta(q)`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `ramanujantau`; FLINT `arith_ramanujan_tau`; Mathematica `RamanujanTau`. *)
  val ramanujanTau : IntInf.int -> IntInf.int

  (* ---- Divisor sums and Dirichlet series ---- *)

  (* `sumDiv ctx (n, f)` computes `sum_{d | n} f(d)` in ring context `ctx`.

     Equivalents: PARI/GP `sumdiv`. *)
  val sumDiv : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int -> 'a) -> 'a

  (* `sumDivMult ctx (n, f)` computes `sum_{d | n} f(d)` exploiting multiplicativity of `f` on prime powers.

     Equivalents: PARI/GP `sumdivmult`. *)
  val sumDivMult : 'a RingCtx.ring_ctx -> IntInf.int * (IntInf.int * int -> 'a) -> 'a

  (* `dirMul ctx (a, b)` computes the Dirichlet convolution `(a * b)(n) = sum_{d | n} a(d) b(n/d)` on 1-based coefficient vectors.

     Equivalents: PARI/GP `dirmul`. *)
  val dirMul : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector

  (* `dirDiv ctx (a, b)` computes the Dirichlet quotient `a / b` (requires `b(1)` invertible in `ctx`).

     Raises: `MathError.Error` with `DivByZero` if `b(1)` is not invertible.

     Equivalents: PARI/GP `dirdiv`. *)
  val dirDiv : 'a RingCtx.ring_ctx -> 'a vector * 'a vector -> 'a vector

  (* `dirEuler ctx (localFactor, maxN)` expands an Euler product `prod_{p <= maxN} F_p(p^(-s))^(-1)` up to `maxN`.

     Equivalents: PARI/GP `direuler`. *)
  val dirEuler : 'a RingCtx.ring_ctx -> (IntInf.int -> 'a vector) * int -> 'a vector

  (* `dirPowers prec (n, s)` returns `[1^s, 2^s, ..., n^s]` as `ComplexBall.t` values.

     Equivalents: PARI/GP `dirpowers`. *)
  val dirPowers : int -> int * ComplexBall.t -> ComplexBall.t vector

  (* `dirPowersSum prec (n, s, fOpt)` computes `sum_{k=1}^n f(k) k^s` (`fOpt = NONE` means `f(k) = 1`).

     Equivalents: PARI/GP `dirpowerssum`. *)
  val dirPowersSum : int -> int * ComplexBall.t * (IntInf.int -> ComplexBall.t) option -> ComplexBall.t
end
```

#### `lib/math/nt/zn_star_sig.sml`

```sml
(* Multiplicative groups `(Z/NZ)^*`, primitive roots, discrete logarithms,
   Coppersmith small-root attack, and Conrey Dirichlet characters with Gauss
   sums and conductor decomposition.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `znstar`, `znprimroot`, `znorder`, `znlog`,
   `zncoppersmith`, `znsubgroupgenerators`, `znchar`, `znconreychar`,
   `znconreyexp`, `znconreylog`, `znconreyconductor`, `znchardecompose`,
   `zncharconductor`, `zncharinduce`, `zncharisodd`, `znchartokronecker`,
   `znchartoprimitive`, `znchargauss`; FLINT `dirichlet.h`; SageMath
   `DirichletGroup`. *)
signature ZN_STAR =
sig
  (* ---- Types ---- *)

  (* Precomputed structure of `(Z/NZ)^*` (`G = {modulus, order, cyc, gens}`). *)
  type group

  (* Dirichlet character modulo `N` in canonical `group` coordinates. *)
  type dchar

  (* ---- Structure of `(Z/NZ)^*` ---- *)

  (* `init n` computes the abelian group structure of `(Z/nZ)^*` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `znstar`; FLINT `dirichlet_group_init`. *)
  val init : IntInf.int -> group

  (* `modulus g` returns `N`. *)
  val modulus : group -> IntInf.int

  (* `abelianGroup g` returns the abstract finite abelian group invariants of `g`. *)
  val abelianGroup : group -> AbelianGroup.t

  (* `gens g` returns the canonical generators `[g_1, ..., g_r]` of `(Z/NZ)^*` as residues in `[0, N)`. *)
  val gens : group -> IntInf.int list

  (* `primRoot n` returns the smallest primitive root modulo `n`, or `NONE` if `(Z/nZ)^*` is not cyclic.

     Equivalents: PARI/GP `znprimroot`; FLINT `n_primitive_root_prime`; SymPy `primitive_root`. *)
  val primRoot : IntInf.int -> IntInf.int option

  (* `elemOrder (a, n, orderOpt)` returns the multiplicative order of `a` in `(Z/nZ)^*`.

     Raises: `MathError.Error` with `Domain` if `gcd (a, n) <> 1`.

     Equivalents: PARI/GP `znorder`; SymPy `n_order`. *)
  val elemOrder : IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int

  (* `dlog (x, base, n, orderOpt)` solves `base^e = x (mod n)` for minimal `e >= 0`, or `NONE` if no solution exists.

     Equivalents: PARI/GP `znlog`; FLINT `dlog.h`; SymPy `discrete_log`. *)
  val dlog : IntInf.int * IntInf.int * IntInf.int * (IntInf.int * int) list option -> IntInf.int option

  (* `subgroupGenerators (g, hnfSubgroup)` returns residue generators of a subgroup of `(Z/NZ)^*`.

     Equivalents: PARI/GP `znsubgroupgenerators`. *)
  val subgroupGenerators : group * AbelianGroup.subgroup -> IntInf.int list

  (* `coppersmith {polyCoeffs, modulus, xBound, betaOpt}` finds all integer roots `|x| <= xBound` of `P(x) = 0 (mod b)` for divisors `b | modulus` with `b >= modulus^beta` via Coppersmith's LLL method.

     Equivalents: PARI/GP `zncoppersmith`. *)
  val coppersmith : {polyCoeffs : IntInf.int vector, modulus : IntInf.int, xBound : IntInf.int, betaOpt : Rational.t option} -> IntInf.int list

  (* ---- Dirichlet characters and Conrey numbering ---- *)

  (* `charFromVec (g, exps)` constructs a Dirichlet character from exponent coordinates relative to `gens g`.

     Equivalents: PARI/GP `znchar`. *)
  val charFromVec : group * IntInf.int list -> dchar

  (* `conreyChar (g, m)` converts Conrey label `m` (`gcd (m, N) = 1`) into a `dchar`.

     Raises: `MathError.Error` with `Domain` if `gcd (m, N) <> 1`.

     Equivalents: PARI/GP `znconreychar`; FLINT `dirichlet_char_index`. *)
  val conreyChar : group * IntInf.int -> dchar

  (* `conreyExp (g, chi)` converts `chi` back to its canonical Conrey integer label `m in [1, N]`.

     Equivalents: PARI/GP `znconreyexp`. *)
  val conreyExp : group * dchar -> IntInf.int

  (* `conreyLog (g, m)` returns the discrete-log coordinate vector of `m` in `(Z/NZ)^*`.

     Equivalents: PARI/GP `znconreylog`. *)
  val conreyLog : group * IntInf.int -> IntInf.int list

  (* `conreyConductor (g, m)` returns the exact conductor of Conrey character `m`.

     Equivalents: PARI/GP `znconreyconductor`. *)
  val conreyConductor : group * IntInf.int -> IntInf.int

  (* `charConductor (g, chi)` returns the minimal conductor `f | N` of `chi`.

     Equivalents: PARI/GP `zncharconductor`; FLINT `dirichlet_conductor_char`. *)
  val charConductor : group * dchar -> IntInf.int

  (* `charToPrimitive (g, chi)` returns `(g0, chi0)` where `g0 = (Z/fZ)^*` and `chi0` is the primitive character inducing `chi`.

     Equivalents: PARI/GP `znchartoprimitive`. *)
  val charToPrimitive : group * dchar -> group * dchar

  (* `charInduce (g, chi, newMod)` induces `chi` to a multiple `newMod` of `modulus g`.

     Raises: `MathError.Error` with `Domain` if `modulus g` does not divide `newMod`.

     Equivalents: PARI/GP `zncharinduce`. *)
  val charInduce : group * dchar * IntInf.int -> group * dchar

  (* `charDecompose (g, chi, q)` splits `chi` into its `q`-part and coprime part (`q | N`).

     Equivalents: PARI/GP `znchardecompose`. *)
  val charDecompose : group * dchar * IntInf.int -> dchar * dchar

  (* `charIsOdd (g, chi)` returns `true` iff `chi(~1) = ~1`.

     Equivalents: PARI/GP `zncharisodd`; FLINT `dirichlet_parity_char`. *)
  val charIsOdd : group * dchar -> bool

  (* `charToKronecker (g, chi)` returns `SOME D` (fundamental discriminant) if `chi` is quadratic (`order <= 2`), else `NONE`.

     Equivalents: PARI/GP `znchartokronecker`. *)
  val charToKronecker : group * dchar -> IntInf.int option

  (* `charEval prec (g, chi, x)` evaluates `chi(x)` as a `ComplexBall.t` (`0` when `gcd (x, N) > 1`).

     Equivalents: PARI/GP `chareval`; FLINT `acb_dirichlet_chi`. *)
  val charEval : int -> group * dchar * IntInf.int -> ComplexBall.t

  (* `charGauss prec (g, chi, a)` computes the Gauss sum `tau_a(chi) = sum_{x mod N} chi(x) exp(2*pi*i*a*x/N)`.

     Equivalents: PARI/GP `znchargauss`; FLINT `acb_dirichlet_gauss_sum`. *)
  val charGauss : int -> group * dchar * IntInf.int -> ComplexBall.t

  (* `charMul (g, c1, c2)` multiplies two Dirichlet characters modulo `N`. *)
  val charMul : group * dchar * dchar -> dchar

  (* `charDiv (g, c1, c2)` computes `c1 * c2^-1`. *)
  val charDiv : group * dchar * dchar -> dchar

  (* `charConj (g, c)` returns the conjugate character `c^-1`. *)
  val charConj : group * dchar -> dchar

  (* `charPow (g, c, k)` raises `c` to signed power `k`. *)
  val charPow : group * dchar * IntInf.int -> dchar

  (* `charOrder (g, c)` returns the exact multiplicative order of `c`. *)
  val charOrder : group * dchar -> IntInf.int

  (* `charKer (g, c)` returns the HNF kernel subgroup `ker(c) <= (Z/NZ)^*`. *)
  val charKer : group * dchar -> AbelianGroup.subgroup

  (* `charGalois (g, c)` returns the Galois orbit of `c`. *)
  val charGalois : group * dchar -> dchar list
end
```

#### `lib/math/nt/comb_sig.sml`

```sml
(* Exact combinatorics: factorials, binomials, Fibonacci, Stirling numbers,
   harmonic numbers, Bernoulli and Euler numbers, and integer partitions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factorial`, `binomial`, `fibonacci`, `stirling`,
   `harmonic`, `bernfrac`, `bernreal`, `bernvec`, `eulerfrac`, `eulerreal`,
   `eulervec`, `numbpart`, `partitions`; FLINT `partitions.h`, `bernoulli.h`;
   SymPy `combinatorics`; Mathematica `PartitionsP`, `BernoulliB`, `EulerE`. *)
signature COMB =
sig
  (* ---- Partition bounds ---- *)

  (* Optional constraints on integer partitions (`partitions` / `forPart`). *)
  type part_opts = {
    maxPart : int option,      (* Largest allowed part (`NONE` = unbounded). *)
    minPart : int option,      (* Smallest allowed part (`NONE` = `1`). *)
    maxLen : int option,       (* Maximum number of parts. *)
    minLen : int option        (* Minimum number of parts. *)
  }

  (* Unconstrained partition options. *)
  val unconstrainedPart : part_opts

  (* ---- Factorials, binomials, Fibonacci, Stirling, harmonic ---- *)

  (* `factorial n` computes exact `n!` via binary splitting (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `factorial`; FLINT `fmpz_fac_ui`. *)
  val factorial : int -> IntInf.int

  (* `binomial (n, k)` computes exact integer binomial coefficient `C(n, k)` for any `n in Z` and `k in Z`.

     Equivalents: PARI/GP `binomial`; FLINT `fmpz_bin_uiui`; Mathematica `Binomial`. *)
  val binomial : IntInf.int * int -> IntInf.int

  (* `binomialRow n` returns `[C(n, 0), C(n, 1), ..., C(n, n)]` for `n >= 0`.

     Equivalents: PARI/GP `binomial(n)`. *)
  val binomialRow : int -> IntInf.int vector

  (* `fibonacci n` computes exact `F_n` for any signed integer `n` in `O(M(n))` fast doubling.

     Equivalents: PARI/GP `fibonacci`; FLINT `fmpz_fib_ui`; Mathematica `Fibonacci`. *)
  val fibonacci : int -> IntInf.int

  (* `stirling1 (n, k)` computes the signed Stirling number of the first kind `s(n, k)`.

     Equivalents: PARI/GP `stirling(n, k, 1)`; FLINT `arith_stirling_number_1`. *)
  val stirling1 : int * int -> IntInf.int

  (* `stirling2 (n, k)` computes the Stirling number of the second kind `S(n, k)`.

     Equivalents: PARI/GP `stirling(n, k, 2)`; FLINT `arith_stirling_number_2`. *)
  val stirling2 : int * int -> IntInf.int

  (* `harmonic (n, r)` computes the exact generalized harmonic number `H_n^(r) = sum_{k=1}^n 1/k^r` (`n >= 0`, `r >= 1`).

     Equivalents: PARI/GP `harmonic`; Mathematica `HarmonicNumber`. *)
  val harmonic : int * int -> Rational.t

  (* ---- Bernoulli and Euler numbers ---- *)

  (* `bernFrac n` returns the exact `n`-th Bernoulli number `B_n` (`B_1 = ~1/2`).

     Equivalents: PARI/GP `bernfrac`; FLINT `bernoulli_fmpq_ui`; Mathematica `BernoulliB`. *)
  val bernFrac : int -> Rational.t

  (* `bernReal prec n` returns `B_n` as a certified `RealBall.t` at `prec` bits.

     Equivalents: PARI/GP `bernreal`. *)
  val bernReal : int -> int -> RealBall.t

  (* `bernVec n` returns `[B_0, B_2, B_4, ..., B_{2n}]` efficiently.

     Equivalents: PARI/GP `bernvec`. *)
  val bernVec : int -> Rational.t vector

  (* `eulerFrac n` returns the exact `n`-th Euler number `E_n` (`E_0 = 1, E_2 = ~1, E_4 = 5, ...`).

     Equivalents: PARI/GP `eulerfrac`; FLINT `arith_euler_number`; Mathematica `EulerE`. *)
  val eulerFrac : int -> IntInf.int

  (* `eulerReal prec n` returns `E_n` as a certified `RealBall.t` at `prec` bits.

     Equivalents: PARI/GP `eulerreal`. *)
  val eulerReal : int -> int -> RealBall.t

  (* `eulerVec n` returns `[E_0, E_2, E_4, ..., E_{2n}]`.

     Equivalents: PARI/GP `eulervec`. *)
  val eulerVec : int -> IntInf.int vector

  (* ---- Integer partitions ---- *)

  (* `numbPart n` computes the exact unrestricted partition count `p(n)` via Hardy-Ramanujan-Rademacher (`BallCalc` + `RealBall`).

     Equivalents: PARI/GP `numbpart`; FLINT `partitions_fmpz_ui`; Mathematica `PartitionsP`. *)
  val numbPart : int -> IntInf.int

  (* `partitions opts n` enumerates all partitions of `n` matching `opts` as ascending part vectors.

     Raises: `MathError.Error` with `Budget` if output exceeds `MathBudget.default`.

     Equivalents: PARI/GP `partitions`. *)
  val partitions : part_opts -> int -> int vector list
end
```

#### `lib/math/nt/math_iter_sig.sml`

```sml
(* Lazy mathematical streams and fold iterators covering all 12 pure-math
   number-theoretic and combinatorial `for*` generators from PARI/GP 2.19.1.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `forprime`, `forprimestep`, `forcomposite`, `fordiv`,
   `fordivfactored`, `forfactored`, `forsquarefree`, `forpart`, `forperm`,
   `forsubgroup`, `forsubset`, `forvec`. *)
signature MATH_ITER =
sig
  (* ---- Lazy stream type ---- *)

  (* Pure lazy stream node producing one mathematical object at a time with `O(1)` working memory. *)
  datatype 'a stream = Nil | Cons of 'a * (unit -> 'a stream)

  (* `fold f acc s` folds `f` strictly over finite stream `s`. *)
  val fold : ('a * 'b -> 'b) -> 'b -> 'a stream -> 'b

  (* `app f s` applies `f` to every element of finite stream `s`. *)
  val app : ('a -> unit) -> 'a stream -> unit

  (* `take (n, s)` materializes up to the first `n` elements of `s`. *)
  val take : int * 'a stream -> 'a list

  (* ---- Number-theoretic streams ---- *)

  (* `primes (lo, hiOpt)` streams primes `p >= lo` (up to `hi` when `SOME hi`).

     Equivalents: PARI/GP `forprime`. *)
  val primes : IntInf.int * IntInf.int option -> IntInf.int stream

  (* `primeStep (lo, hiOpt, residue, modulus)` streams primes `p >= lo` with `p = residue (mod modulus)`.

     Equivalents: PARI/GP `forprimestep`. *)
  val primeStep : IntInf.int * IntInf.int option * IntInf.int * IntInf.int -> IntInf.int stream

  (* `composites (lo, hiOpt)` streams composite integers `c >= lo` (up to `hi` when `SOME hi`).

     Equivalents: PARI/GP `forcomposite`. *)
  val composites : IntInf.int * IntInf.int option -> IntInf.int stream

  (* `divisors n` streams positive divisors of `|n|` in ascending order.

     Equivalents: PARI/GP `fordiv`. *)
  val divisors : IntInf.int -> IntInf.int stream

  (* `divisorsFactored n` streams `(d, factorization(d))` over positive divisors of `|n|`.

     Equivalents: PARI/GP `fordivfactored`. *)
  val divisorsFactored : IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* `factored (lo, hi)` streams `(n, factorization(n))` for `lo <= n <= hi` using a segmented factor sieve.

     Equivalents: PARI/GP `forfactored`. *)
  val factored : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* `squareFree (lo, hi)` streams squarefree integers `n` in `[lo, hi]` with their factorizations.

     Equivalents: PARI/GP `forsquarefree`. *)
  val squareFree : IntInf.int * IntInf.int -> (IntInf.int * FactorInt.factorization) stream

  (* ---- Combinatorial streams ---- *)

  (* `parts (opts, n)` streams all integer partitions of `n` obeying `opts`.

     Equivalents: PARI/GP `forpart`. *)
  val parts : Comb.part_opts * int -> int vector stream

  (* `perms n` streams all permutations of `{1, ..., n}` in lexicographic order.

     Equivalents: PARI/GP `forperm`. *)
  val perms : int -> Perm.t stream

  (* `subgroups {bound, exactIndex} g` streams subgroups of finite abelian group `g`.

     Equivalents: PARI/GP `forsubgroup`. *)
  val subgroups : {bound : IntInf.int option, exactIndex : bool} -> AbelianGroup.t -> AbelianGroup.subgroup stream

  (* `subsets (n, kOpt)` streams subsets of `{1, ..., n}` (of exact size `k` when `SOME k`, or all sizes when `NONE`).

     Equivalents: PARI/GP `forsubset`. *)
  val subsets : int * int option -> int vector stream

  (* `vecs {bounds, ordering}` streams integer tuples `v` with `lo_i <= v_i <= hi_i` (`ordering`: `0` unrestricted, `1` non-decreasing, `2` strictly increasing).

     Equivalents: PARI/GP `forvec`. *)
  val vecs : {bounds : (IntInf.int * IntInf.int) vector, ordering : int} -> IntInf.int vector stream
end
```

#### `lib/math/nt/qfb_sig.sml`

```sml
(* Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative
   discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with
   `SL_2(Z)` transforms, class numbers, Hurwitz class numbers, Cornacchia's
   algorithm, and representation solving.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Qfb`, `qfbcomp`, `qfbcompraw`, `qfbnucomp`,
   `qfbnupow`, `qfbpow`, `qfbpowraw`, `qfbred`, `qfbredsl2`, `qfbprimeform`,
   `qfbclassno`, `qfbhclassno`, `qfbcornacchia`, `qfbsolve`; FLINT `qfb.h`;
   SageMath `BinaryQF`. *)
signature QFB =
sig
  (* ---- Types ---- *)

  (* Binary quadratic form `a*x^2 + b*x*y + c*y^2` of discriminant `D = b^2 - 4*a*c`. *)
  eqtype t

  (* Unimodular `2x2` integer matrix in `SL_2(Z)`. *)
  type sl2 = {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int}

  (* ---- Construction and inspection ---- *)

  (* `make (a, b, c)` constructs the binary quadratic form `a*x^2 + b*x*y + c*y^2`.

     Raises: `MathError.Error` with `Domain` if `b^2 - 4*a*c` is a perfect square or `0`.

     Equivalents: PARI/GP `Qfb`; FLINT `qfb_t`; SageMath `BinaryQF`. *)
  val make : IntInf.int * IntInf.int * IntInf.int -> t

  (* `coeffs q` returns `(a, b, c)`. *)
  val coeffs : t -> IntInf.int * IntInf.int * IntInf.int

  (* `disc q` returns `D = b^2 - 4*a*c`. *)
  val disc : t -> IntInf.int

  (* `isPositiveDefinite q` returns `true` iff `disc q < 0` and `a > 0`. *)
  val isPositiveDefinite : t -> bool

  (* `eval (q, x, y)` evaluates `a*x^2 + b*x*y + c*y^2`. *)
  val eval : t * IntInf.int * IntInf.int -> IntInf.int

  (* ---- Reduction and `SL_2(Z)` equivalence ---- *)

  (* `red q` reduces `q` to its canonical reduced form (or one cycle step for indefinite `D > 0`).

     Equivalents: PARI/GP `qfbred`; FLINT `qfb_reduce`. *)
  val red : t -> t

  (* `redSl2 q` reduces `q` and returns `(reducedForm, M)` where `M in SL_2(Z)` transforms `q` to `reducedForm`.

     Equivalents: PARI/GP `qfbredsl2`. *)
  val redSl2 : t -> t * sl2

  (* ---- Composition and exponentiation ---- *)

  (* `comp (q1, q2)` computes the reduced Gauss composition of forms `q1` and `q2` of equal discriminant.

     Raises: `MathError.Error` with `RingMismatch` if discriminants differ.

     Equivalents: PARI/GP `qfbcomp`; FLINT `qfb_nucomp`. *)
  val comp : t * t -> t

  (* `compRaw (q1, q2)` computes unreduced Dirichlet/Gauss composition of `q1` and `q2`.

     Equivalents: PARI/GP `qfbcompraw`. *)
  val compRaw : t * t -> t

  (* `nucomp (q1, q2, l)` computes Shanks's NUCOMP composition with reduction bound `l = floor(|D/4|^(1/4))`.

     Equivalents: PARI/GP `qfbnucomp`; FLINT `qfb_nucomp`. *)
  val nucomp : t * t * IntInf.int -> t

  (* `pow (q, n)` computes the reduced `n`-th power of `q` in the form class group (`n in Z`).

     Equivalents: PARI/GP `qfbpow`; FLINT `qfb_pow`. *)
  val pow : t * IntInf.int -> t

  (* `powRaw (q, n)` computes the unreduced `n`-th power of `q`.

     Equivalents: PARI/GP `qfbpowraw`. *)
  val powRaw : t * IntInf.int -> t

  (* `nupow (q, n, l)` computes the `n`-th power of `q` via Shanks's NUDUPL/NUCOMP.

     Equivalents: PARI/GP `qfbnupow`. *)
  val nupow : t * IntInf.int * IntInf.int -> t

  (* `primeForm (d, p)` constructs a primitive form of discriminant `d` with leading coefficient `p`, or `NONE` if `(d/p) = ~1`.

     Equivalents: PARI/GP `qfbprimeform`; FLINT `qfb_prime_form`. *)
  val primeForm : IntInf.int * IntInf.int -> t option

  (* ---- Class numbers and Diophantine equations ---- *)

  (* `classNo d` computes the class number `h(d)` of discriminant `d` (Shanks baby-step giant-step for `d < 0`, regulator/cycles for `d > 0`).

     Raises: `MathError.Error` with `Domain` if `d` is not a valid non-square discriminant (`d mod 4 in {0, 1}`).

     Equivalents: PARI/GP `qfbclassno`. *)
  val classNo : IntInf.int -> IntInf.int

  (* `hurwitzClassNo n` computes the exact rational Hurwitz class number `H(n)` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: PARI/GP `qfbhclassno`. *)
  val hurwitzClassNo : IntInf.int -> Rational.t

  (* `cornacchia (d, n)` solves `x^2 + d*y^2 = n` (or `4*n` with `cornacchia4`) in positive coprime integers for `d > 0`.

     Equivalents: PARI/GP `qfbcornacchia`. *)
  val cornacchia : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `cornacchia4 (d, n)` solves `x^2 + d*y^2 = 4*n` in positive coprime integers (`d > 0`). *)
  val cornacchia4 : IntInf.int * IntInf.int -> (IntInf.int * IntInf.int) option

  (* `solve (q, n, allFlag)` solves `q(x, y) = n` in integers (returning one solution or all primitive solutions up to units when `allFlag = true`).

     Equivalents: PARI/GP `qfbsolve`. *)
  val solve : t * IntInf.int * bool -> (IntInf.int * IntInf.int) list
end
```

### `lib/math/poly` (8 signature files)

#### `lib/math/poly/int_poly_sig.sml`

```sml
(* Dense univariate polynomials over `Z` (`IntInf.int`) with Karatsuba/Kronecker
   multiplication, subresultant PRS, half-GCD, resultants, discriminants,
   Hensel lifting, and symbolic calculus.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Pol`, `Polrev`, `poldegree`, `pollead`, `polcoef`,
   `content`, `deriv`, `derivn`, `intformal`, `sumformal`, `eval`, `subst`,
   `substpol`, `polresultant`, `polresultantext`, `bezoutres`, `poldisc`,
   `poldiscfactors`, `poldiscreduced`, `polsylvestermatrix`, `polsym`,
   `polrecip`, `poltomonic`, `polgraeffe`, `polhensellift`; FLINT `fmpz_poly.h`;
   SageMath `ZZ[x]`. *)
signature INT_POLY =
sig
  (* Dense univariate integer polynomial `sum_{k=0}^d c_k x^k` with nonzero leading term (zero poly has degree `~1`). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate polynomial `x`. *)
  val x : t

  (* `const c` constructs the constant polynomial `c`. *)
  val const : IntInf.int -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending coefficients `[c_0, c_1, ..., c_d]`.

     Equivalents: PARI/GP `Polrev`. *)
  val fromCoeffs : IntInf.int vector -> t

  (* `fromDescCoeffs cs` constructs a canonical polynomial from descending coefficients `[c_d, ..., c_0]`.

     Equivalents: PARI/GP `Pol`. *)
  val fromDescCoeffs : IntInf.int list -> t

  (* `toCoeffs p` returns the canonical ascending coefficient vector (length `0` for `zero`). *)
  val toCoeffs : t -> IntInf.int vector

  (* `isZero p` returns `true` iff `p = zero`. *)
  val isZero : t -> bool

  (* `degree p` returns the degree of `p`, or `~1` for `zero`.

     Equivalents: PARI/GP `poldegree`. *)
  val degree : t -> int

  (* `lead p` returns the leading coefficient of `p` (`0` for `zero`).

     Equivalents: PARI/GP `pollead`. *)
  val lead : t -> IntInf.int

  (* `coeff (p, k)` returns the coefficient of `x^k` (`0` if `k < 0` or `k > degree p`).

     Equivalents: PARI/GP `polcoef`, `polcoeff`. *)
  val coeff : t * int -> IntInf.int

  (* `content p` returns the non-negative GCD of all coefficients of `p`.

     Equivalents: PARI/GP `content`; FLINT `fmpz_poly_content`. *)
  val content : t -> IntInf.int

  (* `primitivePart p` returns `p / content p` normalized with positive leading coefficient.

     Equivalents: FLINT `fmpz_poly_primitive_part`. *)
  val primitivePart : t -> t

  (* ---- Arithmetic, division, GCD, resultants, and discriminants ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : IntInf.int * t -> t

  (* `mul (a, b)` returns `a * b` (Karatsuba / Kronecker substitution for large degree). *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` (`n >= 0`). *)
  val pow : t * int -> t

  (* `pseudoDivRem (a, b)` returns `(q, r)` with `lead(b)^(deg a - deg b + 1) * a = q * b + r`. *)
  val pseudoDivRem : t * t -> t * t

  (* `exactDiv (a, b)` returns `SOME q` with `a = q * b` in `Z[x]`, or `NONE`. *)
  val exactDiv : t * t -> t option

  (* `gcd (a, b)` computes the canonical primitive GCD in `Z[x]` via modular / subresultant algorithm.

     Equivalents: PARI/GP `gcd`; FLINT `fmpz_poly_gcd`. *)
  val gcd : t * t -> t

  (* `resultant (a, b)` computes the exact Sylvester resultant `Res(a, b)`.

     Equivalents: PARI/GP `polresultant`; FLINT `fmpz_poly_resultant`. *)
  val resultant : t * t -> IntInf.int

  (* `resultantExt (a, b)` returns `{res, u, v}` satisfying `u * a + v * b = res = Res(a, b)`.

     Equivalents: PARI/GP `polresultantext`, `bezoutres`. *)
  val resultantExt : t * t -> {res : IntInf.int, u : t, v : t}

  (* `disc p` computes the exact polynomial discriminant `Disc(p)`.

     Equivalents: PARI/GP `poldisc`; FLINT `fmpz_poly_discriminant`. *)
  val disc : t -> IntInf.int

  (* `discFactors (p, partial)` returns `(disc p, factorization)` computed via discriminant factoring shortcuts.

     Equivalents: PARI/GP `poldiscfactors`. *)
  val discFactors : t * bool -> IntInf.int * FactorInt.factorization

  (* `discReduced p` returns the reduced discriminant (smallest positive `d` in `p * Z[x] + p' * Z[x]`).

     Equivalents: PARI/GP `poldiscreduced`. *)
  val discReduced : t -> IntInf.int

  (* `sylvesterMatrix (a, b)` returns the `(deg a + deg b)`-by-`(deg a + deg b)` Sylvester matrix rows.

     Equivalents: PARI/GP `polsylvestermatrix`. *)
  val sylvesterMatrix : t * t -> IntInf.int vector vector

  (* `newtonSym (p, k)` returns the Newton power sums `[s_0, s_1, ..., s_k]` of the roots of monic `p`.

     Equivalents: PARI/GP `polsym`. *)
  val newtonSym : t * int -> IntInf.int vector

  (* ---- Calculus, evaluation, substitution, and transforms ---- *)

  (* `deriv p` returns the formal derivative `p'`.

     Equivalents: PARI/GP `deriv`. *)
  val deriv : t -> t

  (* `derivN (p, k)` returns the `k`-th formal derivative `p^(k)` (`k >= 0`).

     Equivalents: PARI/GP `derivn`. *)
  val derivN : t * int -> t

  (* `eval (p, v)` evaluates `p(v)` at integer `v` via Horner's rule.

     Equivalents: PARI/GP `eval`. *)
  val eval : t * IntInf.int -> IntInf.int

  (* `subst (p, q)` computes the polynomial composition `p(q(x))`.

     Equivalents: PARI/GP `subst`. *)
  val subst : t * t -> t

  (* `substPol (p, oldSub, newSub)` replaces occurrences of polynomial `oldSub` in `p` by `newSub`.

     Equivalents: PARI/GP `substpol`. *)
  val substPol : t * t * t -> t

  (* `recip p` returns the reciprocal polynomial `x^(deg p) * p(1/x)`.

     Equivalents: PARI/GP `polrecip`. *)
  val recip : t -> t

  (* `toMonic p` returns monic `a^(d-1) * p(x / a)` (`a = lead p`, `d = deg p`), preserving the splitting field.

     Equivalents: PARI/GP `poltomonic`. *)
  val toMonic : t -> t

  (* `graeffe p` returns `g` such that `g(x^2) = p(x) * p(-x)` (roots squared).

     Equivalents: PARI/GP `polgraeffe`. *)
  val graeffe : t -> t

  (* `henselLift {poly, factors, prime, liftExp}` lifts a pairwise-coprime factorization modulo `prime` to `prime^liftExp`.

     Equivalents: PARI/GP `polhensellift`; FLINT `fmpz_poly_hensel_lift`. *)
  val henselLift : {poly : t, factors : t list, prime : IntInf.int, liftExp : int} -> t list

  (* `toString (varName, p)` formats `p` in canonical descending ASCII notation. *)
  val toString : string * t -> string

  (* `ringCtx` exposes `Z[x]` as a first-class `RingCtx.ring_ctx`. *)
  val ringCtx : t RingCtx.ring_ctx
end
```

#### `lib/math/poly/rat_poly_sig.sml`

```sml
(* Dense univariate polynomials over `Q` (`Rational.t`) forming a Euclidean
   domain with Lagrange interpolation, formal integration/summation, half-GCD,
   and exact `Z[x]` primitive-part conversions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Pol`, `divrem`, `gcd`, `gcdext`, `halfgcd`,
   `intformal`, `sumformal`, `polinterpolate`, `polfromroots`, `numerator`,
   `denominator`; FLINT `fmpq_poly.h`; SageMath `QQ[x]`. *)
signature RAT_POLY =
sig
  (* Dense univariate rational polynomial `sum_{k=0}^d c_k x^k`. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate polynomial `x`. *)
  val x : t

  (* `const c` constructs the constant rational polynomial `c`. *)
  val const : Rational.t -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending rational coefficients. *)
  val fromCoeffs : Rational.t vector -> t

  (* `fromIntPoly p` embeds `IntPoly.t` into `Q[x]`. *)
  val fromIntPoly : IntPoly.t -> t

  (* `toCoeffs p` returns ascending coefficients (empty for `zero`). *)
  val toCoeffs : t -> Rational.t vector

  (* `clearDenom p` returns `(prim, denom)` with `p = (1/denom) * prim`, `denom > 0`, `prim in Z[x]`.

     Equivalents: PARI/GP `numerator`, `denominator`, `content`. *)
  val clearDenom : t -> IntPoly.t * IntInf.int

  (* `isZero p` tests `p = zero`. *)
  val isZero : t -> bool

  (* `degree p` returns `deg p` (`~1` for `zero`). *)
  val degree : t -> int

  (* `lead p` returns the leading coefficient (`Rational.zero` for `zero`). *)
  val lead : t -> Rational.t

  (* `coeff (p, k)` returns coefficient `c_k`. *)
  val coeff : t * int -> Rational.t

  (* `makeMonic p` divides nonzero `p` by `lead p`. *)
  val makeMonic : t -> t

  (* ---- Euclidean arithmetic ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : Rational.t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n` (`n >= 0`). *)
  val pow : t * int -> t

  (* `divRem (a, b)` returns `(q, r)` with `a = q * b + r`, `deg r < deg b`.

     Raises: `MathError.Error` with `DivByZero` if `isZero b`. *)
  val divRem : t * t -> t * t

  (* `gcd (a, b)` returns the canonical monic GCD of `a` and `b`. *)
  val gcd : t * t -> t

  (* `gcdExt (a, b)` returns `{g, u, v}` with `u * a + v * b = g = gcd (a, b)`. *)
  val gcdExt : t * t -> {g : t, u : t, v : t}

  (* `halfGcd (a, b)` performs one half-GCD step on `(a, b)` in `Q[x]`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfGcd : t * t -> {m00 : t, m01 : t, m10 : t, m11 : t, a : t, b : t}

  (* `lcm (a, b)` returns the monic LCM of `a` and `b`. *)
  val lcm : t * t -> t

  (* `resultant (a, b)` computes `Res(a, b)` in `Q`. *)
  val resultant : t * t -> Rational.t

  (* `disc p` computes `Disc(p)` in `Q`. *)
  val disc : t -> Rational.t

  (* ---- Calculus, interpolation, and evaluation ---- *)

  (* `deriv p` computes `p'`. *)
  val deriv : t -> t

  (* `derivN (p, k)` computes `p^(k)`. *)
  val derivN : t * int -> t

  (* `intFormal p` computes the formal antiderivative `integral_0^x p(t) dt`.

     Equivalents: PARI/GP `intformal`; FLINT `fmpq_poly_integral`. *)
  val intFormal : t -> t

  (* `sumFormal p` computes the polynomial `S(x)` satisfying `S(n) - S(n - 1) = p(n)` with `S(0) = 0`.

     Equivalents: PARI/GP `sumformal`. *)
  val sumFormal : t -> t

  (* `eval (p, v)` evaluates `p(v)` at rational `v`. *)
  val eval : t * Rational.t -> Rational.t

  (* `subst (p, q)` computes `p(q(x))`. *)
  val subst : t * t -> t

  (* `interpolate (xs, ys)` computes the unique Lagrange interpolating polynomial of degree `< n` through `(xs_i, ys_i)`.

     Raises: `MathError.Error` with `Domain` if lengths differ or `xs` has duplicates.

     Equivalents: PARI/GP `polinterpolate`. *)
  val interpolate : Rational.t vector * Rational.t vector -> t

  (* `fromRoots rs` returns `prod (x - r_i)`.

     Equivalents: PARI/GP `polfromroots`. *)
  val fromRoots : Rational.t list -> t

  (* `toString (varName, p)` formats `p` in canonical ASCII notation. *)
  val toString : string * t -> string

  (* `euclideanCtx` exposes `Q[x]` as a first-class `RingCtx.euclidean_ctx`. *)
  val euclideanCtx : t RingCtx.euclidean_ctx
end
```

#### `lib/math/poly/poly_sig.sml`

```sml
(* Generic univariate polynomials over any static `RING`/`FIELD` (functor
   signature `POLY`) or runtime `RingCtx`/`FieldCtx` (`POLY_CTX`), including
   modular and finite-field factorization (`factormod`, `factorff`, `polrootsmod`,
   `polrootsff`) and discrete FFT / NTT.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factormod`, `factormodSQF`, `factormodDDF`,
   `factorcantor`, `factorff`, `factormodcyclo`, `polrootsmod`, `polrootsff`,
   `polisirreducible`, `fft`, `fftinv`; FLINT `fmpz_mod_poly_factor.h`,
   `fq_poly_factor.h`; SageMath `PolynomialRing`. *)

(* Static functor signature for univariate polynomials over a compile-time `RING`.

   Area: Mathematics, time, and finance *)
signature POLY =
sig
  (* Coefficient type. *)
  type coeff

  (* Univariate polynomial `sum c_k x^k`. *)
  type t

  (* Zero polynomial. *)
  val zero : t

  (* Constant polynomial `1`. *)
  val one : t

  (* Indeterminate `x`. *)
  val x : t

  (* `const c` constructs constant polynomial `c`. *)
  val const : coeff -> t

  (* `fromCoeffs cs` constructs a canonical polynomial from ascending coefficients. *)
  val fromCoeffs : coeff vector -> t

  (* `toCoeffs p` returns ascending coefficients. *)
  val toCoeffs : t -> coeff vector

  (* `degree p` returns `deg p` (`~1` for `zero`). *)
  val degree : t -> int

  (* `lead p` returns leading coefficient (`zero` coeff for `zero`). *)
  val lead : t -> coeff

  (* `coeff (p, k)` returns the `k`-th coefficient. *)
  val coeff : t * int -> coeff

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `pow (a, n)` returns `a^n`. *)
  val pow : t * int -> t

  (* `deriv p` returns formal derivative `p'`. *)
  val deriv : t -> t

  (* `eval (p, v)` evaluates `p(v)`. *)
  val eval : t * coeff -> coeff

  (* `subst (p, q)` computes `p(q(x))`. *)
  val subst : t * t -> t
end

(* Runtime-context univariate polynomials over any `RingCtx` / `FieldCtx` /
   `FiniteFieldCtx`, plus finite-field factorization and complex FFT.

   Area: Mathematics, time, and finance *)
signature POLY_CTX =
sig
  (* Ascending dense polynomial over coefficient type `'a` (no trailing zeros). *)
  type 'a poly = 'a vector

  (* ---- Core arithmetic over any ring/field context ---- *)

  (* `normalize ctx cs` strips trailing zeros using `#isZero ctx`. *)
  val normalize : 'a RingCtx.ring_ctx -> 'a vector -> 'a poly

  (* `degree p` returns `Vector.length p - 1` (`~1` for zero). *)
  val degree : 'a poly -> int

  (* `add ctx (a, b)` returns `a + b` in `R[x]`. *)
  val add : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `sub ctx (a, b)` returns `a - b` in `R[x]`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `neg ctx a` returns `-a` in `R[x]`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly

  (* `mul ctx (a, b)` returns `a * b` in `R[x]`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a poly * 'a poly -> 'a poly

  (* `divRem ctx (a, b)` returns `(q, r)` in `K[x]` over field `ctx`.

     Raises: `MathError.Error` with `DivByZero` if `b` is zero. *)
  val divRem : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly * 'a poly

  (* `gcd ctx (a, b)` computes the monic GCD in `K[x]`. *)
  val gcd : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a poly

  (* `gcdExt ctx (a, b)` returns `{g, u, v}` with `u * a + v * b = g` in `K[x]`. *)
  val gcdExt : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> {g : 'a poly, u : 'a poly, v : 'a poly}

  (* `powMod ctx (a, e, modulus)` computes `a^e mod modulus` in `K[x]`. *)
  val powMod : 'a RingCtx.field_ctx -> 'a poly * IntInf.int * 'a poly -> 'a poly

  (* `resultant ctx (a, b)` computes `Res(a, b)` in `K`. *)
  val resultant : 'a RingCtx.field_ctx -> 'a poly * 'a poly -> 'a

  (* `disc ctx p` computes `Disc(p)` in `K`. *)
  val disc : 'a RingCtx.field_ctx -> 'a poly -> 'a

  (* `deriv ctx p` computes `p'` in `R[x]`. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a poly -> 'a poly

  (* `eval ctx (p, v)` evaluates `p(v)` in `R`. *)
  val eval : 'a RingCtx.ring_ctx -> 'a poly * 'a -> 'a

  (* `interpolate ctx (xs, ys)` computes Lagrange interpolation over field `ctx`. *)
  val interpolate : 'a RingCtx.field_ctx -> 'a vector * 'a vector -> 'a poly

  (* `fromRoots ctx rs` returns `prod (x - r_i)` in `R[x]`. *)
  val fromRoots : 'a RingCtx.ring_ctx -> 'a list -> 'a poly

  (* `polyRingCtx ctx` lifts `R` to a `RingCtx.ring_ctx` for `R[x]`. *)
  val polyRingCtx : 'a RingCtx.ring_ctx -> 'a poly RingCtx.ring_ctx

  (* `polyEuclideanCtx ctx` lifts field `K` to a `RingCtx.euclidean_ctx` for `K[x]`. *)
  val polyEuclideanCtx : 'a RingCtx.field_ctx -> 'a poly RingCtx.euclidean_ctx

  (* ---- Factorization and roots over finite fields `F_p` and `F_{p^n}` ---- *)

  (* `factorSqf ctx p` computes Yun/Musser square-free decomposition `[(g_i, e_i)]` over finite field `ctx`.

     Equivalents: PARI/GP `factormodSQF`. *)
  val factorSqf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list

  (* `factorDdf ctx p` computes distinct-degree factorization `[(h_d, d)]` of square-free monic `p` over `ctx`.

     Equivalents: PARI/GP `factormodDDF`. *)
  val factorDdf : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a poly * int) list

  (* `factorCantor ctx (p, d)` splits a product `p` of distinct irreducible degree-`d` factors over `ctx` via Cantor-Zassenhaus.

     Equivalents: PARI/GP `factorcantor`. *)
  val factorCantor : 'a RingCtx.finite_field_ctx -> 'a poly * int -> 'a poly list

  (* `factorFiniteField ctx p` completely factors `p` over finite field `ctx` into `(leadCoeff, [(irredMonic, mult)])`.

     Equivalents: PARI/GP `factormod`, `factorff`; FLINT `fq_poly_factor`. *)
  val factorFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> 'a * ('a poly * int) list

  (* `isIrreducibleFiniteField ctx p` tests irreducibility of `p` over `ctx` via Rabin's test.

     Equivalents: PARI/GP `polisirreducible`. *)
  val isIrreducibleFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> bool

  (* `rootsFiniteField ctx p` returns all distinct roots of `p` in `ctx` with multiplicities.

     Equivalents: PARI/GP `polrootsmod`, `polrootsff`. *)
  val rootsFiniteField : 'a RingCtx.finite_field_ctx -> 'a poly -> ('a * int) list

  (* `factorModPrime (p, poly)` factors an integer polynomial `poly` modulo prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: PARI/GP `factormod(T, p)`. *)
  val factorModPrime : IntInf.int * IntPoly.t -> IntInf.int * (IntPoly.t * int) list

  (* `factorModCyclo (n, p)` factors the `n`-th cyclotomic polynomial `Phi_n(x)` modulo prime `p`.

     Equivalents: PARI/GP `factormodcyclo`. *)
  val factorModCyclo : int * IntInf.int -> IntPoly.t list

  (* `rootsModPrime (p, poly)` returns all distinct roots of `poly` in `F_p` as canonical residues in `[0, p)`.

     Equivalents: PARI/GP `polrootsmod(T, p)`. *)
  val rootsModPrime : IntInf.int * IntPoly.t -> IntInf.int list

  (* ---- Complex Fast Fourier Transform ---- *)

  (* `fft prec (rootsOf1, v)` computes the radix-2 discrete Fourier transform of power-of-two length vector `v`.

     Raises: `MathError.Error` with `Domain` if length is not a power of 2.

     Equivalents: PARI/GP `fft`; FLINT `acb_dft`. *)
  val fft : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector

  (* `fftInv prec (rootsOf1, v)` computes the inverse discrete Fourier transform of `v`.

     Equivalents: PARI/GP `fftinv`. *)
  val fftInv : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector
end
```

#### `lib/math/poly/poly_factor_sig.sml`

```sml
(* Exact univariate polynomial factorization over `Z[x]` and `Q[x]` (Hensel
   lifting + van Hoeij LLL recombination), Sturm root counting, VCA/Uspensky
   real root isolation, Schonhage complex roots, and continued-fraction / Pade
   approximation.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `factor`, `polisirreducible`, `polrootsbound`,
   `polsturm`, `polrootsreal`, `polroots`, `contfrac`, `contfracpnqn`,
   `bestappr`, `bestapprPade`; FLINT `fmpz_poly_factor`, `arb_fmpz_poly`;
   SageMath `Polynomial.factor`, `Polynomial.roots`. *)
signature POLY_FACTOR =
sig
  (* ---- Factorization over `Z[x]` and `Q[x]` ---- *)

  (* `factorIntPoly p` factors `p in Z[x]` into `(content, [(irredPrimitive, mult)])` via Hensel + van Hoeij LLL.

     Equivalents: PARI/GP `factor(P)`; FLINT `fmpz_poly_factor`; SymPy `factor_list`. *)
  val factorIntPoly : IntPoly.t -> IntInf.int * (IntPoly.t * int) list

  (* `factorRatPoly p` factors `p in Q[x]` into `(leadCoeff, [(irredMonic, mult)])`.

     Equivalents: PARI/GP `factor(P)`; FLINT `fmpq_poly_factor`. *)
  val factorRatPoly : RatPoly.t -> Rational.t * (RatPoly.t * int) list

  (* `isIrreducibleInt p` tests irreducibility of primitive `p in Z[x]`.

     Equivalents: PARI/GP `polisirreducible`. *)
  val isIrreducibleInt : IntPoly.t -> bool

  (* `isIrreducibleRat p` tests irreducibility of `p in Q[x]`. *)
  val isIrreducibleRat : RatPoly.t -> bool

  (* ---- Root bounds, Sturm sequences, real and complex roots ---- *)

  (* `rootsBound prec p` computes a sharp certified upper bound (Fujiwara/Cauchy/Graeffe) on `max |z|` over roots of `p`.

     Equivalents: PARI/GP `polrootsbound`. *)
  val rootsBound : int -> RatPoly.t -> RealBall.t

  (* `sturmCount (p, rangeOpt)` returns the exact number of distinct real roots of `p` in `(a, b]` (or `(-oo, +oo)` when `NONE`).

     Equivalents: PARI/GP `polsturm`; SymPy `count_roots`. *)
  val sturmCount : RatPoly.t * (Rational.t * Rational.t) option -> int

  (* `rootsReal prec (p, rangeOpt)` computes certified ascending `RealBall.t` enclosures of all real roots of `p` in `[a, b]` (with multiplicities).

     Equivalents: PARI/GP `polrootsreal`; FLINT `arb_fmpz_poly_complex_roots`. *)
  val rootsReal : int -> RatPoly.t * (Rational.t * Rational.t) option -> (RealBall.t * int) list

  (* `rootsComplex prec p` computes certified `ComplexBall.t` enclosures of all complex roots of `p` via Schonhage splitting-circle + Aberth/Krawczyk polishing.

     Equivalents: PARI/GP `polroots`; FLINT `arb_fmpz_poly_complex_roots`. *)
  val rootsComplex : int -> RatPoly.t -> (ComplexBall.t * int) list

  (* `rootsComplexBall prec coeffs` computes roots of an arbitrary-precision complex ball polynomial `sum c_k z^k`.

     Equivalents: PARI/GP `polroots` on `t_REAL`/`t_COMPLEX` polynomials. *)
  val rootsComplexBall : int -> ComplexBall.t vector -> ComplexBall.t list

  (* ---- Continued fractions and Pade / rational approximation ---- *)

  (* `contFracRat r` returns the exact canonical finite simple continued fraction `[a_0, a_1, ..., a_k]` of rational `r`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracRat : Rational.t -> IntInf.int list

  (* `contFracBall (x, maxTerms)` extracts provably determined simple continued fraction quotients of `x`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracBall : RealBall.t * int -> IntInf.int list

  (* `contFracPnqn (terms, keepAll)` computes convergents `(p_k, q_k)` from partial quotients `terms`.

     Equivalents: PARI/GP `contfracpnqn`. *)
  val contFracPnqn : IntInf.int list * bool -> (IntInf.int * IntInf.int) list

  (* `bestAppr (x, maxDenom)` finds the best rational approximation `p/q` (`1 <= q <= maxDenom`) to `x`.

     Equivalents: PARI/GP `bestappr`. *)
  val bestAppr : RealBall.t * IntInf.int -> Rational.t

  (* `bestApprPade {series, numDeg, denDeg}` computes the `[numDeg / denDeg]` Pade rational approximant `(P, Q)` of `series`.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestApprPade : {series : Rational.t vector, numDeg : int, denDeg : int} -> RatPoly.t * RatPoly.t
end
```

#### `lib/math/poly/special_poly_sig.sml`

```sml
(* Named families of exact number-theoretic and orthogonal polynomials:
   cyclotomic, subcyclotomic, Chebyshev, Legendre, Hermite, Laguerre,
   Bernoulli, Euler, Eulerian, Zagier, Hilbert class polynomials, and classical
   / Weber / Atkin modular polynomials (`seadata` + Sutherland).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `polcyclo`, `polcyclofactors`, `poliscyclo`,
   `poliscycloprod`, `polsubcyclo`, `polsubcyclofast`, `polchebyshev`,
   `poltchebi`, `pollegendre`, `polhermite`, `pollaguerre`, `bernpol`,
   `eulerpol`, `eulerianpol`, `polzagier`, `polclass`, `polisclass`,
   `polmodular`. *)
signature SPECIAL_POLY =
sig
  (* Modular invariant family for `polclass` and `polmodular`. *)
  datatype modular_inv =
      InvJ          (* Classical j-invariant (`0`). *)
    | InvWeberF     (* Weber `f` function (`1`). *)
    | InvDoubleEta  (* Double eta quotient / Atkin canonical invariant. *)
    | InvCode of int (* Explicit PARI invariant code `inv`. *)

  (* ---- Cyclotomic and subcyclotomic polynomials ---- *)

  (* `cyclo n` computes the `n`-th cyclotomic polynomial `Phi_n(x) in Z[x]` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: PARI/GP `polcyclo`; FLINT `fmpz_poly_cyclotomic`; Mathematica `Cyclotomic`. *)
  val cyclo : int -> IntPoly.t

  (* `cycloFactors p` returns all irreducible cyclotomic factors of `p in Z[x]` (product of `Phi_d` dividing `p`).

     Equivalents: PARI/GP `polcyclofactors`. *)
  val cycloFactors : IntPoly.t -> IntPoly.t list

  (* `isCyclo p` returns `SOME n` if `p = Phi_n(x)`, or `NONE`.

     Equivalents: PARI/GP `poliscyclo`. *)
  val isCyclo : IntPoly.t -> int option

  (* `isCycloProd p` returns `true` iff `p` is a product of cyclotomic polynomials.

     Equivalents: PARI/GP `poliscycloprod`. *)
  val isCycloProd : IntPoly.t -> bool

  (* `subcyclo (n, d)` returns defining polynomials of all subfields of `Q(zeta_n)` of degree `d`.

     Equivalents: PARI/GP `polsubcyclo`. *)
  val subcyclo : IntInf.int * int -> IntPoly.t list

  (* `subcycloFast (p, d)` rapidly computes the unique degree-`d` subfield polynomial of `Q(zeta_p)` for prime `p` (`d | p - 1`).

     Equivalents: PARI/GP `polsubcyclofast`. *)
  val subcycloFast : IntInf.int * int -> IntPoly.t

  (* ---- Classical orthogonal, Bernoulli, Euler, and Zagier polynomials ---- *)

  (* `chebyshev (n, kind)` computes Chebyshev `T_n(x)` (`kind = 1`) or `U_n(x)` (`kind = 2`) in `Z[x]`.

     Equivalents: PARI/GP `polchebyshev`, `poltchebi`; FLINT `fmpz_poly_chebyshev_t`. *)
  val chebyshev : int * int -> IntPoly.t

  (* `legendre n` computes the `n`-th Legendre polynomial `P_n(x) in Q[x]`.

     Equivalents: PARI/GP `pollegendre`; FLINT `fmpq_poly_legendre_p`. *)
  val legendre : int -> RatPoly.t

  (* `hermite n` computes the physicist's Hermite polynomial `H_n(x) in Z[x]`.

     Equivalents: PARI/GP `polhermite`. *)
  val hermite : int -> IntPoly.t

  (* `laguerre (n, alphaOpt)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)` (`alpha = 0` when `NONE`).

     Equivalents: PARI/GP `pollaguerre`. *)
  val laguerre : int * Rational.t option -> RatPoly.t

  (* `bernPol n` computes the `n`-th Bernoulli polynomial `B_n(x) in Q[x]`.

     Equivalents: PARI/GP `bernpol`. *)
  val bernPol : int -> RatPoly.t

  (* `eulerPol n` computes the `n`-th Euler polynomial `E_n(x) in Q[x]`.

     Equivalents: PARI/GP `eulerpol`. *)
  val eulerPol : int -> RatPoly.t

  (* `eulerianPol n` computes the `n`-th Eulerian polynomial `A_n(x) in Z[x]`.

     Equivalents: PARI/GP `eulerianpol`. *)
  val eulerianPol : int -> IntPoly.t

  (* `zagier (n, m)` computes Zagier's polynomial `P_n^(m)(x) in Q[x]`.

     Equivalents: PARI/GP `polzagier`. *)
  val zagier : int * int -> RatPoly.t

  (* ---- Hilbert class polynomials and modular polynomials ---- *)

  (* `hilbertClassPoly {disc, inv}` computes the Hilbert (or Weber/class-invariant) class polynomial `H_D(x) in Z[x]` for imaginary quadratic discriminant `disc < 0`.

     Raises: `MathError.Error` with `Domain` if `disc >= 0` or `disc mod 4` not in `{0, 1}`.

     Equivalents: PARI/GP `polclass`; FLINT `acb_modular_hilbert_class_poly`. *)
  val hilbertClassPoly : {disc : IntInf.int, inv : modular_inv} -> IntPoly.t

  (* `isClassPoly (p, discOpt)` tests whether `p` is a class polynomial and returns `SOME (D, inv)` when identified.

     Equivalents: PARI/GP `polisclass`. *)
  val isClassPoly : IntPoly.t * IntInf.int option -> (IntInf.int * modular_inv) option

  (* `modularPoly {level, inv, dataCfg}` computes the symmetric bivariate modular polynomial `Phi_level(X, Y)` (loading from `seadata` when available or computing on the fly via Sutherland/CRT).

     Equivalents: PARI/GP `polmodular`. *)
  val modularPoly : {level : int, inv : modular_inv, dataCfg : MathData.config} -> IntPoly.t vector
end
```

#### `lib/math/poly/mpoly_sig.sml`

```sml
(* Sparse multivariate polynomials over any `RingCtx` / `FieldCtx`,
   multivariate substitution, differential operators (`diffop`), and
   multivariate factorization.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `substvec`, `diffop`, `variables`, `factor`
   (multivariate); FLINT `fmpz_mpoly.h`, `fmpq_mpoly.h`; SageMath
   `MPolynomialRing`. *)
signature MPOLY_CTX =
sig
  (* Sparse canonical multivariate polynomial over coefficient type `'a`. *)
  type 'a mpoly

  (* Monomial exponent tuple `[e_0, ..., e_{n-1}]`. *)
  type mono = int vector

  (* Variable ordering descriptor. *)
  type ring_spec = {vars : string vector}

  (* `zero spec` returns the zero multivariate polynomial in `spec`. *)
  val zero : ring_spec -> 'a mpoly

  (* `const ctx (spec, c)` returns the constant polynomial `c`. *)
  val const : 'a RingCtx.ring_ctx -> ring_spec * 'a -> 'a mpoly

  (* `var ctx (spec, idx)` returns the `idx`-th indeterminate `x_idx`. *)
  val var : 'a RingCtx.ring_ctx -> ring_spec * int -> 'a mpoly

  (* `fromTerms ctx (spec, terms)` builds a canonical multivariate polynomial from `(coeff, mono)` terms. *)
  val fromTerms : 'a RingCtx.ring_ctx -> ring_spec * ('a * mono) list -> 'a mpoly

  (* `toTerms p` extracts canonical sorted `(coeff, mono)` pairs. *)
  val toTerms : 'a mpoly -> ('a * mono) list

  (* `variables p` returns the list of variable names appearing with positive degree in `p`.

     Equivalents: PARI/GP `variables`. *)
  val variables : 'a mpoly -> string list

  (* `add ctx (a, b)` returns `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `sub ctx (a, b)` returns `a - b`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `mul ctx (a, b)` returns `a * b`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mpoly * 'a mpoly -> 'a mpoly

  (* `deriv ctx (p, varIdx)` computes the partial derivative `dp / dx_{varIdx}`. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a mpoly * int -> 'a mpoly

  (* `eval ctx (p, vals)` evaluates `p` at point `vals`. *)
  val eval : 'a RingCtx.ring_ctx -> 'a mpoly * 'a vector -> 'a

  (* `substVec ctx (p, varIndices, replacements)` performs simultaneous parallel substitution of multiple variables.

     Equivalents: PARI/GP `substvec`. *)
  val substVec : 'a RingCtx.ring_ctx -> 'a mpoly * int vector * 'a mpoly vector -> 'a mpoly

  (* `diffOp ctx {expr, derivs, order}` applies the derivation `D = sum derivs_i * d/dx_i` `order` times to `expr`.

     Equivalents: PARI/GP `diffop`. *)
  val diffOp : 'a RingCtx.ring_ctx -> {expr : 'a mpoly, derivs : 'a mpoly vector, order : int} -> 'a mpoly

  (* `factorIntMPoly p` completely factors a multivariate integer polynomial over `Z[x_1, ..., x_n]`.

     Equivalents: PARI/GP `factor` on multivariate polynomials; FLINT `fmpz_mpoly_factor`. *)
  val factorIntMPoly : IntInf.int mpoly -> IntInf.int * (IntInf.int mpoly * int) list
end
```

#### `lib/math/poly/rat_func_sig.sml`

```sml
(* Univariate rational function fields `K(x)` in canonical reduced form over
   any `FieldCtx`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_RFRAC`, `numerator`, `denominator`, `deriv`, `eval`,
   `subst`; FLINT `fmpz_poly_q.h`; SageMath `FractionField(K[x])`. *)
signature RAT_FUNC_CTX =
sig
  (* Reduced rational function `num / den` with monic nonzero `den` and `gcd (num, den) = 1`. *)
  type 'a rfrac

  (* `make ctx (num, den)` builds the canonical reduced fraction `num / den`.

     Raises: `MathError.Error` with `DivByZero` if `den` is zero. *)
  val make : 'a RingCtx.field_ctx -> 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a rfrac

  (* `numerator f` returns the reduced numerator polynomial.

     Equivalents: PARI/GP `numerator`. *)
  val numerator : 'a rfrac -> 'a PolyCtx.poly

  (* `denominator f` returns the canonical monic denominator polynomial.

     Equivalents: PARI/GP `denominator`. *)
  val denominator : 'a rfrac -> 'a PolyCtx.poly

  (* `add ctx (a, b)` computes `a + b` in `K(x)`. *)
  val add : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `sub ctx (a, b)` computes `a - b` in `K(x)`. *)
  val sub : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `neg ctx a` computes `-a` in `K(x)`. *)
  val neg : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `mul ctx (a, b)` computes `a * b` in `K(x)`. *)
  val mul : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `inv ctx a` computes `1 / a` in `K(x)`.

     Raises: `MathError.Error` with `DivByZero` if `a = 0`. *)
  val inv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `divF ctx (a, b)` computes `a / b` in `K(x)`. *)
  val divF : 'a RingCtx.field_ctx -> 'a rfrac * 'a rfrac -> 'a rfrac

  (* `deriv ctx f` computes the formal derivative `f'(x)` in `K(x)`. *)
  val deriv : 'a RingCtx.field_ctx -> 'a rfrac -> 'a rfrac

  (* `eval ctx (f, v)` evaluates `f(v)` in `K`.

     Raises: `MathError.Error` with `DivByZero` if `denominator f` vanishes at `v`. *)
  val eval : 'a RingCtx.field_ctx -> 'a rfrac * 'a -> 'a

  (* `fieldCtx ctx` exposes `K(x)` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : 'a RingCtx.field_ctx -> 'a rfrac RingCtx.field_ctx
end
```

#### `lib/math/poly/power_series_sig.sml`

```sml
(* Formal power and Laurent series `x^v * (c_0 + c_1*x + ... + O(x^n))` over
   any `RingCtx` / `FieldCtx`: reversion, Hadamard convolution, Laplace
   transform, Taylor expansion, and algebraic/differential dependence detection.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Ser`, `O`, `serprec`, `serchop`, `serreverse`,
   `serconvol`, `serlaplace`, `seralgdep`, `serdiffdep`, `taylor`, `truncate`;
   SageMath `LaurentSeriesRing`. *)
signature POWER_SERIES_CTX =
sig
  (* Truncated formal Laurent series `x^valn * sum_{k=0}^{n-1} c_k x^k + O(x^{valn + n})`. *)
  type 'a ser

  (* ---- Construction and inspection ---- *)

  (* `zero (valn, prec)` returns `O(x^valn)` (zero series with precision `valn`).

     Equivalents: PARI/GP `O(x^valn)`. *)
  val zero : int -> 'a ser

  (* `fromPoly ctx (p, prec)` converts polynomial `p` to a series truncated to `prec` significant terms.

     Equivalents: PARI/GP `Ser`. *)
  val fromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly * int -> 'a ser

  (* `fromCoeffs ctx {valuation, coeffs}` constructs a normalized Laurent series from explicit valuation and coefficients. *)
  val fromCoeffs : 'a RingCtx.ring_ctx -> {valuation : int, coeffs : 'a vector} -> 'a ser

  (* `valuation s` returns the valuation `v` of `s`.

     Equivalents: PARI/GP `valuation`. *)
  val valuation : 'a ser -> int

  (* `relPrec s` returns the relative precision (number of significant terms `n`).

     Equivalents: PARI/GP `serprec`. *)
  val relPrec : 'a ser -> int

  (* `coeff ctx (s, k)` returns the coefficient of `x^k` (`#zero ctx` if `k < valuation s`).

     Raises: `MathError.Error` with `Precision` if `k >= valuation s + relPrec s`. *)
  val coeff : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a

  (* `truncate ctx s` drops the `O(x^N)` remainder and returns the polynomial part (requiring `valuation s >= 0`).

     Equivalents: PARI/GP `truncate`. *)
  val truncate : 'a RingCtx.ring_ctx -> 'a ser -> 'a PolyCtx.poly

  (* `chop ctx (s, minDeg)` removes all terms of degree `< minDeg` from `s`.

     Equivalents: PARI/GP `serchop`. *)
  val chop : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a ser

  (* ---- Arithmetic, calculus, and series transforms ---- *)

  (* `add ctx (a, b)` returns `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `sub ctx (a, b)` returns `a - b`. *)
  val sub : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `neg ctx a` returns `-a`. *)
  val neg : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `mul ctx (a, b)` returns `a * b`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `inv ctx a` returns `1 / a` in `K((x))`.

     Raises: `MathError.Error` with `DivByZero` if `a` is `O(x^v)`. *)
  val inv : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `divF ctx (a, b)` returns `a / b` in `K((x))`. *)
  val divF : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser

  (* `deriv ctx s` computes the formal derivative `ds/dx`. *)
  val deriv : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `intFormal ctx s` computes the formal antiderivative (requiring no `x^(-1)` term). *)
  val intFormal : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `compose ctx (f, g)` computes `f(g(x))` (requiring `valuation g >= 1`). *)
  val compose : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser

  (* `reverse ctx s` computes the compositional inverse `s^(-1)(x)` (requiring `valuation s = 1`).

     Equivalents: PARI/GP `serreverse`. *)
  val reverse : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `convol ctx (a, b)` computes the Hadamard product `sum a_k * b_k * x^k`.

     Equivalents: PARI/GP `serconvol`. *)
  val convol : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser

  (* `laplace ctx s` computes the formal Borel-Laplace transform `sum k! * a_k * x^k` (`valuation s >= 0`).

     Equivalents: PARI/GP `serlaplace`. *)
  val laplace : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser

  (* `taylor ctx (rfrac, prec)` expands rational function `rfrac` as a power/Laurent series of relative precision `prec`.

     Equivalents: PARI/GP `taylor`. *)
  val taylor : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac * int -> 'a ser

  (* `exp ctx s` computes `exp(s)` in characteristic 0 (`valuation s >= 1`, or `s_0 = 0`). *)
  val exp : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `log ctx s` computes `log(s)` in characteristic 0 (`valuation s = 0`, constant term `1`). *)
  val log : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* `sqrt ctx s` computes `sqrt(s)` in characteristic `<> 2` (even valuation). *)
  val sqrt : 'a RingCtx.field_ctx -> 'a ser -> 'a ser

  (* ---- Algebraic and differential relations ---- *)

  (* `algDep ctx {series, polyDeg, coeffDeg}` searches for a nonzero bivariate polynomial `P(x, y)` of `deg_y <= polyDeg`, `deg_x <= coeffDeg` with `P(x, series(x)) = 0`.

     Equivalents: PARI/GP `seralgdep`. *)
  val algDep : 'a RingCtx.field_ctx -> {series : 'a ser, polyDeg : int, coeffDeg : int} -> 'a PolyCtx.poly vector option

  (* `diffDep ctx {series, order, coeffDeg}` searches for a linear ODE `sum_{k=0}^order P_k(x) * s^(k)(x) = 0` with `deg P_k <= coeffDeg`.

     Equivalents: PARI/GP `serdiffdep`. *)
  val diffDep : 'a RingCtx.field_ctx -> {series : 'a ser, order : int, coeffDeg : int} -> 'a PolyCtx.poly vector option

  (* `valuedFieldCtx ctx` exposes `K((x))` as a `RingCtx.valued_field_ctx`. *)
  val valuedFieldCtx : 'a RingCtx.field_ctx -> 'a ser RingCtx.valued_field_ctx
end
```

### `lib/math/padic` (2 signature files)

#### `lib/math/padic/padic_sig.sml`

```sml
(* Arbitrary-precision p-adic numbers `Q_p`, Teichmuller lifts, and p-adic
   elementary and Morita Gamma functions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `O(p^e)`, `padicprec`, `valuation`, `lift`, `liftint`,
   `teichmuller`, `exp`, `log`, `sqrt`, `sqrtn`, `gamma`, `lngamma`; FLINT
   `padic.h`; SageMath `Qp`. *)
signature PADIC =
sig
  (* ---- Types ---- *)

  (* Handle for the p-adic field `Q_p` at prime `p`. *)
  type field

  (* Truncated p-adic number `p^v * (u + O(p^e))` (`u in [1, p^e)` coprime to `p`) or zero `O(p^v)`. *)
  eqtype t

  (* ---- Field and element construction ---- *)

  (* `makeField p` constructs the p-adic field handle `Q_p` for prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val makeField : IntInf.int -> field

  (* `prime f` returns the prime `p` of `f`. *)
  val prime : field -> IntInf.int

  (* `zero (f, valn)` constructs p-adic zero `O(p^valn)`.

     Equivalents: PARI/GP `O(p^valn)`. *)
  val zero : field * int -> t

  (* `fromInt (f, n, relPrec)` embeds integer `n` into `Q_p` with `relPrec >= 1` significant p-adic digits.

     Raises: `MathError.Error` with `Precision` if `relPrec < 1`. *)
  val fromInt : field * IntInf.int * int -> t

  (* `fromRat (f, r, relPrec)` embeds exact rational `r` into `Q_p` with `relPrec >= 1` significant digits. *)
  val fromRat : field * Rational.t * int -> t

  (* `valuation x` returns `v_p(x)` (the exponent of `O(p^v)` for zero).

     Equivalents: PARI/GP `valuation`. *)
  val valuation : t -> int

  (* `relPrec x` returns the number of significant p-adic digits (`0` for `O(p^v)`).

     Equivalents: PARI/GP `padicprec`. *)
  val relPrec : t -> int

  (* `isZero x` returns `true` iff `x` represents `O(p^v)`. *)
  val isZero : t -> bool

  (* `lift (f, x)` returns a rational approximation `r` agreeing with `x` to its precision.

     Equivalents: PARI/GP `lift`, `liftint`. *)
  val lift : field * t -> Rational.t

  (* `changePrec (f, x, newRelPrec)` truncates or extends `x` to `newRelPrec` digits. *)
  val changePrec : field * t * int -> t

  (* ---- Arithmetic ---- *)

  (* `add (f, a, b)` computes `a + b` in `Q_p`. *)
  val add : field * t * t -> t

  (* `sub (f, a, b)` computes `a - b` in `Q_p`. *)
  val sub : field * t * t -> t

  (* `neg (f, a)` computes `-a` in `Q_p`. *)
  val neg : field * t -> t

  (* `mul (f, a, b)` computes `a * b` in `Q_p`. *)
  val mul : field * t * t -> t

  (* `inv (f, a)` computes `a^-1` in `Q_p`.

     Raises: `MathError.Error` with `DivByZero` if `isZero a`. *)
  val inv : field * t -> t

  (* `divF (f, a, b)` computes `a / b` in `Q_p`. *)
  val divF : field * t * t -> t

  (* `pow (f, a, n)` computes `a^n` for signed integer `n`. *)
  val pow : field * t * IntInf.int -> t

  (* ---- p-adic roots, Teichmuller lifts, and transcendental functions ---- *)

  (* `sqrtOpt (f, a)` returns `SOME s` with `s^2 = a` in `Q_p`, or `NONE` if `a` is not a square in `Q_p`.

     Equivalents: PARI/GP `sqrt`; FLINT `padic_sqrt`. *)
  val sqrtOpt : field * t -> t option

  (* `sqrtnOpt (f, a, n)` returns `SOME r` with `r^n = a` in `Q_p`, or `NONE` if no `n`-th root exists.

     Equivalents: PARI/GP `sqrtn`. *)
  val sqrtnOpt : field * t * int -> t option

  (* `teichmuller (f, a)` computes the `(p-1)`-st root of unity in `Z_p` congruent to unit `a` mod `p` (or `+/- 1` for `p = 2`).

     Equivalents: PARI/GP `teichmuller`; FLINT `padic_teichmuller`. *)
  val teichmuller : field * t -> t

  (* `exp (f, a)` computes the p-adic exponential `exp_p(a)` on its convergence disk (`v_p(a) > 1/(p-1)`).

     Raises: `MathError.Error` with `Domain` if outside the convergence disk.

     Equivalents: PARI/GP `exp`; FLINT `padic_exp`. *)
  val exp : field * t -> t

  (* `log (f, a)` computes the Iwasawa p-adic logarithm `log_p(a)` (with `log_p(p) = 0`).

     Equivalents: PARI/GP `log`; FLINT `padic_log`. *)
  val log : field * t -> t

  (* `gamma (f, a)` computes Morita's p-adic Gamma function `Gamma_p(a)` for `a in Z_p`.

     Equivalents: PARI/GP `gamma`. *)
  val gamma : field * t -> t

  (* `lnGamma (f, a)` computes `log_p(Gamma_p(a))` / Diamond's p-adic log-gamma function.

     Equivalents: PARI/GP `lngamma`. *)
  val lnGamma : field * t -> t

  (* `toString (f, x)` formats `x` as `c_0 + c_1*p + ... + O(p^N)`. *)
  val toString : field * t -> string

  (* `valuedFieldCtx (f, defaultPrec)` exposes `Q_p` as a `RingCtx.valued_field_ctx`. *)
  val valuedFieldCtx : field * int -> t RingCtx.valued_field_ctx
end
```

#### `lib/math/padic/padic_poly_sig.sml`

```sml
(* p-adic polynomial operations: Newton polygons, Hensel root lifting,
   p-adic root finding, Round-4 / Montes factorization over `Q_p[x]`,
   Teichmuller polynomials, and local field enumeration (`padicfields`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `newtonpoly`, `padicappr`, `polrootspadic`,
   `factorpadic`, `polteichmuller`, `padicfields`. *)
signature PADIC_POLY =
sig
  (* Local field extension descriptor returned by `padicFields`. *)
  type local_ext = {
    definingPoly : IntPoly.t,
    ramIndex : int,
    inertiaDeg : int,
    discVal : int,
    numAuto : int
  }

  (* `newtonPoly (poly, p)` computes the lower convex hull slopes `[s_1, ..., s_d]` of the `p`-adic Newton polygon of `poly`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: PARI/GP `newtonpoly`. *)
  val newtonPoly : IntPoly.t * IntInf.int -> Rational.t list

  (* `rootsPadic (f, poly, relPrec)` computes all roots of `poly` in `Q_p` to `relPrec` digits.

     Equivalents: PARI/GP `polrootspadic`. *)
  val rootsPadic : Padic.field * IntPoly.t * int -> Padic.t list

  (* `padicAppr (f, poly, approxRoot, relPrec)` refines an approximate root `approxRoot` of `poly` in `Q_p` to `relPrec` digits via Hensel lifting.

     Equivalents: PARI/GP `padicappr`. *)
  val padicAppr : Padic.field * IntPoly.t * Padic.t * int -> Padic.t list

  (* `factorPadic (f, poly, relPrec)` factors `poly` over `Q_p[x]` to `relPrec` p-adic digits via Round-4 / Montes algorithm.

     Equivalents: PARI/GP `factorpadic`. *)
  val factorPadic : Padic.field * IntPoly.t * int -> (Padic.t PolyCtx.poly * int) list

  (* `polTeichmuller (p, deg, relPrec)` computes the Teichmuller polynomial of degree `deg` over `Q_p` (whose roots are `(p^deg - 1)`-st roots of unity lifted to `relPrec` digits).

     Equivalents: PARI/GP `polteichmuller`. *)
  val polTeichmuller : IntInf.int * int * int -> IntPoly.t

  (* `padicFields (p, deg, onlyPols)` enumerates defining polynomials (and invariants) of all isomorphism classes of degree-`deg` extensions of `Q_p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `deg < 1`.

     Equivalents: PARI/GP `padicfields`. *)
  val padicFields : IntInf.int * int * bool -> local_ext list
end
```

### `lib/math/linalg` (5 signature files)

#### `lib/math/linalg/int_mat_sig.sml`

```sml
(* Exact dense integer linear algebra over `Z`: Bareiss/modular determinant,
   Hermite Normal Form (HNF), Smith Normal Form (SNF), integer kernels,
   images, linear solving, permanents, characteristic/minimal polynomials,
   Frobenius normal form, and `matrixqz`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Mat`, `matid`, `matsize`, `mattranspose`, `matconcat`,
   `matdiagonal`, `matisdiagonal`, `matmuldiagonal`, `matmultodiagonal`,
   `matdet`, `matdetint`, `matkerint`, `mathnf`, `mathnfmod`, `mathnfmodid`,
   `matsnf`, `snfrank`, `matrank`, `matindexrank`, `matadjoint`, `matpermanent`,
   `matpascal`, `matcompanion`, `charpoly`, `minpoly`, `matfrobenius`, `trace`,
   `matrixqz`; FLINT `fmpz_mat.h`; SageMath `MatrixSpace(ZZ)`. *)
signature INT_MAT =
sig
  (* Immutable exact `m`-by-`n` integer matrix stored row-major. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular integer matrix (enforcing `MathBudget.default`).

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or `Budget` if oversized. *)
  val fromRows : IntInf.int vector vector -> t

  (* `fromCols cols` builds a matrix whose columns are `cols`. *)
  val fromCols : IntInf.int vector vector -> t

  (* `tabulate (r, c, f)` builds an `r`-by-`c` matrix with entry `(i, j)` equal to `f (i, j)`. *)
  val tabulate : int * int * (int * int -> IntInf.int) -> t

  (* `zero (r, c)` returns the `r`-by-`c` zero matrix. *)
  val zero : int * int -> t

  (* `identity n` returns the `n`-by-`n` identity matrix.

     Equivalents: PARI/GP `matid`. *)
  val identity : int -> t

  (* `diagonal ds` builds a square diagonal matrix from `ds`.

     Equivalents: PARI/GP `matdiagonal`. *)
  val diagonal : IntInf.int vector -> t

  (* `pascal (n, qOpt)` returns the `(n+1)`-by-`(n+1)` Pascal triangle matrix (with `q`-binomial entries when `SOME q`).

     Equivalents: PARI/GP `matpascal`. *)
  val pascal : int * IntInf.int option -> t

  (* `companion p` returns the companion matrix of monic integer polynomial `p`.

     Equivalents: PARI/GP `matcompanion`. *)
  val companion : IntPoly.t -> t

  (* `rows m` returns the row count of `m`. *)
  val rows : t -> int

  (* `cols m` returns the column count of `m`. *)
  val cols : t -> int

  (* `size m` returns `(rows m, cols m)`.

     Equivalents: PARI/GP `matsize`. *)
  val size : t -> int * int

  (* `sub (m, i, j)` returns entry `(i, j)` (0-indexed). *)
  val sub : t * int * int -> IntInf.int

  (* `toRows m` extracts the row vectors of `m`. *)
  val toRows : t -> IntInf.int vector vector

  (* `toCols m` extracts the column vectors of `m`. *)
  val toCols : t -> IntInf.int vector vector

  (* `isDiagonal m` returns `true` iff `m` is square and all off-diagonal entries are zero.

     Equivalents: PARI/GP `matisdiagonal`. *)
  val isDiagonal : t -> bool

  (* ---- Basic arithmetic and block assembly ---- *)

  (* `transpose m` returns `m^T`.

     Equivalents: PARI/GP `mattranspose`. *)
  val transpose : t -> t

  (* `concatBlocks blocks` assembles a block matrix from a 2D grid of matrices.

     Equivalents: PARI/GP `matconcat`. *)
  val concatBlocks : t vector vector -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : IntInf.int * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `mulDiag (a, diagVec)` multiplies `a * diag(diagVec)`.

     Equivalents: PARI/GP `matmuldiagonal`. *)
  val mulDiag : t * IntInf.int vector -> t

  (* `mulToDiag (a, b)` computes the diagonal vector of `a * b` in `O(m*n)`.

     Equivalents: PARI/GP `matmultodiagonal`. *)
  val mulToDiag : t * t -> IntInf.int vector

  (* `pow (a, n)` returns `a^n` for square `a` and `n >= 0`. *)
  val pow : t * IntInf.int -> t

  (* `trace a` returns the trace of square matrix `a`.

     Equivalents: PARI/GP `trace`. *)
  val trace : t -> IntInf.int

  (* ---- Exact determinants, adjoint, permanent, rank, and polynomials ---- *)

  (* `det a` computes exact `det(a)` via fraction-free Bareiss / CRT modular algorithm.

     Equivalents: PARI/GP `matdet`; FLINT `fmpz_mat_det`. *)
  val det : t -> IntInf.int

  (* `detInt a` computes a multiple of the lattice determinant of `a` via Gauss-Bareiss.

     Equivalents: PARI/GP `matdetint`. *)
  val detInt : t -> IntInf.int

  (* `adjoint a` computes the classical adjugate matrix `adj(a)` with `a * adj(a) = det(a) * I`.

     Equivalents: PARI/GP `matadjoint`. *)
  val adjoint : t -> t

  (* `permanent a` computes the matrix permanent via Ryser's Gray-code algorithm.

     Equivalents: PARI/GP `matpermanent`. *)
  val permanent : t -> IntInf.int

  (* `rank a` returns the exact rank of `a` over `Q`.

     Equivalents: PARI/GP `matrank`. *)
  val rank : t -> int

  (* `indexRank a` returns `(rowIndices, colIndices)` of a maximal nonsingular submatrix of `a`.

     Equivalents: PARI/GP `matindexrank`. *)
  val indexRank : t -> int vector * int vector

  (* `charPoly a` computes `det(x * I - a)` in `Z[x]`.

     Equivalents: PARI/GP `charpoly`; FLINT `fmpz_mat_charpoly`. *)
  val charPoly : t -> IntPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Z[x]`.

     Equivalents: PARI/GP `minpoly`. *)
  val minPoly : t -> IntPoly.t

  (* ---- Hermite Normal Form, Smith Normal Form, integer kernel, and `matrixqz` ---- *)

  (* `hnf a` computes the upper-triangular column Hermite Normal Form `H` of `a` (PARI convention: columns generate the lattice).

     Equivalents: PARI/GP `mathnf`; FLINT `fmpz_mat_hnf`; SymPy `hermite_normal_form`. *)
  val hnf : t -> t

  (* `hnfWithTransform a` computes `{h, u}` where `a * u = h`, `u` unimodular, and `h` is in column HNF.

     Equivalents: PARI/GP `mathnf(a, 1)`. *)
  val hnfWithTransform : t -> {h : t, u : t}

  (* `hnfMod (a, detMultiple)` computes column HNF of full-rank `a` using modular HNF modulo `detMultiple`.

     Equivalents: PARI/GP `mathnfmod`. *)
  val hnfMod : t * IntInf.int -> t

  (* `hnfModId (a, d)` computes column HNF of `[a | d * I]` efficiently.

     Equivalents: PARI/GP `mathnfmodid`. *)
  val hnfModId : t * IntInf.int -> t

  (* `snf a` returns the invariant factors `[d_1, ..., d_n]` (with `d_{i+1} | d_i`, matching PARI's `matsnf`).

     Equivalents: PARI/GP `matsnf`; FLINT `fmpz_mat_snf`. *)
  val snf : t -> IntInf.int vector

  (* `snfWithTransforms a` returns `{u, v, d}` with unimodular `u, v` satisfying `u * a * v = diag(d)`.

     Equivalents: PARI/GP `matsnf(a, 1)`. *)
  val snfWithTransforms : t -> {u : t, v : t, d : IntInf.int vector}

  (* `snfRank (d, rankOpt)` computes the rank/structure summary from SNF diagonal `d`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfRank : IntInf.int vector * int option -> int

  (* `kerInt a` computes an LLL-reduced Z-basis of the integer right kernel `{x in Z^n : a * x = 0}`.

     Equivalents: PARI/GP `matkerint`; FLINT `fmpz_mat_nullspace`. *)
  val kerInt : t -> t

  (* `matrixQz (a, p)` modifies integer matrix `a` (`rows >= cols`) so its columns have prime-`p` content saturated (`p = 0`: all primes; `p = ~1`: Z-basis of intersection with `Z^m`; `p = ~2`: Z-basis of `Q^m cap Z^m`).

     Equivalents: PARI/GP `matrixqz`. *)
  val matrixQz : t * IntInf.int -> t
end
```

#### `lib/math/linalg/rat_mat_sig.sml`

```sml
(* Exact dense rational linear algebra over `Q`: Gaussian elimination, kernel,
   image, inverse image, intersection, basis supplement, Hilbert matrices,
   Frobenius and Hessenberg normal forms, and exact linear solves.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `matsolve`, `matinverseimage`, `matker`, `matimage`,
   `matimagecompl`, `matintersect`, `matsupplement`, `mathilbert`,
   `matfrobenius`, `mathess`, `matreduce`, `charpoly`, `minpoly`; FLINT
   `fmpq_mat.h`; SageMath `MatrixSpace(QQ)`. *)
signature RAT_MAT =
sig
  (* Immutable exact `m`-by-`n` rational matrix stored row-major. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular rational matrix. *)
  val fromRows : Rational.t vector vector -> t

  (* `fromIntMat m` embeds `IntMat.t` into `Q^{r x c}`. *)
  val fromIntMat : IntMat.t -> t

  (* `clearDenom m` returns `(intMat, denom)` with `m = (1/denom) * intMat`, `denom > 0`. *)
  val clearDenom : t -> IntMat.t * IntInf.int

  (* `identity n` returns the `n`-by-`n` rational identity matrix. *)
  val identity : int -> t

  (* `hilbert n` returns the exact `n`-by-`n` Hilbert matrix `H_{i,j} = 1/(i + j + 1)`.

     Equivalents: PARI/GP `mathilbert`; FLINT `fmpq_mat_hilbert_matrix`. *)
  val hilbert : int -> t

  (* `rows m` returns the row count. *)
  val rows : t -> int

  (* `cols m` returns the column count. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> Rational.t

  (* `toRows m` extracts the rows of `m`. *)
  val toRows : t -> Rational.t vector vector

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* ---- Exact arithmetic and subspaces ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : Rational.t * t -> t

  (* `det a` computes exact `det(a)` in `Q`. *)
  val det : t -> Rational.t

  (* `invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular. *)
  val invOpt : t -> t option

  (* `solveOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` if singular.

     Equivalents: PARI/GP `matsolve`; FLINT `fmpq_mat_solve_dixon`. *)
  val solveOpt : t * t -> t option

  (* `inverseImage (a, b)` finds one `X` with `a * X = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

     Equivalents: PARI/GP `matinverseimage`. *)
  val inverseImage : t * t -> t option

  (* `ker a` returns a matrix whose columns form a basis of `ker(a)`.

     Equivalents: PARI/GP `matker`. *)
  val ker : t -> t

  (* `image a` returns a matrix whose columns form a basis of `im(a)`.

     Equivalents: PARI/GP `matimage`. *)
  val image : t -> t

  (* `imageCompl a` returns the column indices of a basis of a complement of `im(a)`.

     Equivalents: PARI/GP `matimagecompl`. *)
  val imageCompl : t -> int vector

  (* `intersect (a, b)` returns a basis of `im(a) cap im(b)`.

     Equivalents: PARI/GP `matintersect`. *)
  val intersect : t * t -> t

  (* `supplement a` extends linearly independent columns of `a` to an invertible square matrix.

     Equivalents: PARI/GP `matsupplement`. *)
  val supplement : t -> t

  (* `rank a` returns `rank(a)`. *)
  val rank : t -> int

  (* `charPoly a` computes `det(x * I - a)` in `Q[x]`. *)
  val charPoly : t -> RatPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Q[x]`. *)
  val minPoly : t -> RatPoly.t

  (* `frobenius a` returns `{form, basis, blocks}` giving the rational canonical (Frobenius) normal form of `a`.

     Equivalents: PARI/GP `matfrobenius`. *)
  val frobenius : t -> {form : t, basis : t, invariantFactors : RatPoly.t list}

  (* `hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

     Equivalents: PARI/GP `mathess`. *)
  val hessenberg : t -> t
end
```

#### `lib/math/linalg/mat_sig.sml`

```sml
(* Generic exact matrices over any static `RING`/`FIELD` (`MATRIX`) or runtime
   `RingCtx`/`FieldCtx` (`MAT_CTX`), including modular linear algebra over
   `Z/nZ` and `F_q` (`matdetmod`, `matkermod`, `matimagemod`, `matinvmod`,
   `matsolvemod`, `matmodhnf`, `matreduce`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `matdetmod`, `matkermod`, `matimagemod`, `matinvmod`,
   `matsolvemod`, `matmodhnf`, `matreduce`; FLINT `fmpz_mod_mat.h`,
   `fq_default_mat.h`. *)

(* Static functor signature for dense matrices over a compile-time `RING`.

   Area: Mathematics, time, and finance *)
signature MATRIX =
sig
  (* Entry ring element type. *)
  type elem

  (* Dense immutable `m`-by-`n` matrix. *)
  type t

  (* `fromRows rows` builds a validated rectangular matrix. *)
  val fromRows : elem vector vector -> t

  (* `identity n` returns the `n`-by-`n` identity matrix. *)
  val identity : int -> t

  (* `rows m` returns the number of rows. *)
  val rows : t -> int

  (* `cols m` returns the number of columns. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> elem

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `trace a` returns the trace of square `a`. *)
  val trace : t -> elem
end

(* Runtime-context exact linear algebra over any `RingCtx` / `FieldCtx` and
   modular linear algebra over `Z/dZ`.

   Area: Mathematics, time, and finance *)
signature MAT_CTX =
sig
  (* Rectangular row-major matrix over `'a`. *)
  type 'a mat = 'a vector vector

  (* ---- Generic field linear algebra ---- *)

  (* `add ctx (a, b)` computes `a + b` over `ctx`. *)
  val add : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `mul ctx (a, b)` computes `a * b` over `ctx`. *)
  val mul : 'a RingCtx.ring_ctx -> 'a mat * 'a mat -> 'a mat

  (* `transpose m` transposes rectangular matrix `m`. *)
  val transpose : 'a mat -> 'a mat

  (* `det ctx a` computes `det(a)` over field `ctx`. *)
  val det : 'a RingCtx.field_ctx -> 'a mat -> 'a

  (* `rank ctx a` computes `rank(a)` over field `ctx`. *)
  val rank : 'a RingCtx.field_ctx -> 'a mat -> int

  (* `invOpt ctx a` computes `a^(-1)` over field `ctx`, or `NONE` if singular. *)
  val invOpt : 'a RingCtx.field_ctx -> 'a mat -> 'a mat option

  (* `solveOpt ctx (a, b)` solves `a * X = b` over field `ctx`, or `NONE`. *)
  val solveOpt : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `inverseImage ctx (a, b)` finds one `X` with `a * X = b` over field `ctx`, or `NONE`. *)
  val inverseImage : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat option

  (* `ker ctx a` returns a column basis of `ker(a)` over field `ctx`. *)
  val ker : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `image ctx a` returns a column basis of `im(a)` over field `ctx`. *)
  val image : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `intersect ctx (a, b)` computes a basis of `im(a) cap im(b)` over field `ctx`. *)
  val intersect : 'a RingCtx.field_ctx -> 'a mat * 'a mat -> 'a mat

  (* `supplement ctx a` extends linearly independent columns of `a` to a square basis over `ctx`. *)
  val supplement : 'a RingCtx.field_ctx -> 'a mat -> 'a mat

  (* `charPoly ctx a` computes `det(x * I - a)` in `K[x]`. *)
  val charPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `minPoly ctx a` computes the monic minimal polynomial of `a` in `K[x]`. *)
  val minPoly : 'a RingCtx.field_ctx -> 'a mat -> 'a PolyCtx.poly

  (* `frobenius ctx a` computes the Frobenius rational canonical form over field `ctx`. *)
  val frobenius : 'a RingCtx.field_ctx -> 'a mat -> {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list}

  (* ---- Modular integer matrix operations over `Z/dZ` (arbitrary `d >= 1`) ---- *)

  (* `detMod (a, d)` computes `det(a) mod d` for arbitrary `d >= 1`.

     Equivalents: PARI/GP `matdetmod`. *)
  val detMod : IntMat.t * IntInf.int -> IntInf.int

  (* `kerMod (a, d)` computes a Howell-form generating matrix of `{x mod d : a * x = 0 (mod d)}`.

     Equivalents: PARI/GP `matkermod`. *)
  val kerMod : IntMat.t * IntInf.int -> IntMat.t

  (* `imageMod (a, d)` computes a Howell-form basis of the column span of `a` in `(Z/dZ)^m`.

     Equivalents: PARI/GP `matimagemod`. *)
  val imageMod : IntMat.t * IntInf.int -> IntMat.t

  (* `invMod (a, d)` computes `a^(-1) mod d`, or `NONE` if `gcd (det a, d) <> 1`.

     Equivalents: PARI/GP `matinvmod`. *)
  val invMod : IntMat.t * IntInf.int -> IntMat.t option

  (* `solveMod (a, d, b, allFlag)` solves `a * x = b (mod d)` returning `NONE` if inconsistent or `SOME (x0, kerBasis)`.

     Equivalents: PARI/GP `matsolvemod`. *)
  val solveMod : IntMat.t * IntInf.int vector * IntInf.int vector * bool -> (IntInf.int vector * IntMat.t) option

  (* `modHnf (a, d)` computes the Howell normal form of `a` modulo `d`.

     Equivalents: PARI/GP `matmodhnf`. *)
  val modHnf : IntMat.t * IntInf.int -> IntMat.t

  (* `matReduce cmp pairs` collects and merges `(key, multiplicity)` entries into canonical sorted reduced form (PARI `matreduce`).

     Equivalents: PARI/GP `matreduce`. *)
  val matReduce : ('a * 'a -> order) -> ('a * IntInf.int) list -> ('a * IntInf.int) list
end
```

#### `lib/math/linalg/lattice_sig.sml`

```sml
(* Lattice reduction (exact and Gram LLL / L^2), integer relation detection
   (`lindep`, `algdep`), Fincke-Pohst short/closest vector enumeration
   (`qfminim`, `qfcvp`, `qfrep`, `forqfvec`), Plesken-Souvignier lattice
   automorphisms and isomorphisms (`qfauto`, `qfisom`, `qforbits`), and
   perfection rank (`qfperfection`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `qflll`, `qflllgram`, `lindep`, `algdep`, `qfminim`,
   `qfcvp`, `qfrep`, `forqfvec`, `qfauto`, `qfautoexport`, `qfisominit`,
   `qfisom`, `qforbits`, `qfperfection`; FLINT `fmpz_lll.h`; SageMath
   `IntegerLattice`. *)
signature LATTICE =
sig
  (* ---- Types ---- *)

  (* Precomputed invariants for Plesken-Souvignier lattice isomorphism testing (`qfisominit`). *)
  type isom_data

  (* Result of Fincke-Pohst short-vector enumeration (`qfminim`). *)
  type minim_result = {
    count : IntInf.int,                 (* Total count of nonzero lattice vectors of norm `<= bound` (both `+/- v`). *)
    maxNorm : Rational.t,               (* Maximum norm among enumerated vectors. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` half-space representatives `v`. *)
  }

  (* Result of closest vector problem (`qfcvp`). *)
  type cvp_result = {
    count : IntInf.int,
    maxDist : RealBall.t,
    vectors : IntInf.int vector list
  }

  (* Result of lattice automorphism group computation (`qfauto`). *)
  type auto_group = {
    order : IntInf.int,
    generators : IntMat.t list
  }

  (* ---- LLL / L^2 reduction and integer relations ---- *)

  (* `lll {delta, removeDeps} basisCols` computes the unimodular LLL / L^2 transformation matrix `U` reducing column lattice `basisCols`.

     Equivalents: PARI/GP `qflll`; FLINT `fmpz_lll`. *)
  val lll : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t

  (* `lllGram {delta} gram` computes unimodular `U` reducing symmetric positive-semidefinite Gram matrix `gram` (`U^T * gram * U`).

     Equivalents: PARI/GP `qflllgram`. *)
  val lllGram : {delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `lllBall {prec, delta} basisCols` computes unimodular LLL transformation `U` for a real ball basis matrix.

     Equivalents: PARI/GP `qflll` on real matrices. *)
  val lllBall : {prec : int, delta : Rational.t} -> BallLinAlg.real_mat -> IntMat.t

  (* `linDep {prec, bitDrop} xs` finds a small nonzero integer vector `m` with `sum m_i * x_i ~ 0` via LLL / PSLQ.

     Equivalents: PARI/GP `lindep`; mpmath `identify`. *)
  val linDep : {prec : int, bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector

  (* `algDep {prec, degree, bitDrop} z` finds an irreducible integer polynomial of degree `<= degree` nearly vanishing at `z`.

     Equivalents: PARI/GP `algdep`; SageMath `algdep`. *)
  val algDep : {prec : int, degree : int, bitDrop : int option} -> ComplexBall.t -> IntPoly.t

  (* ---- Fincke-Pohst short/closest vectors and representation counts ---- *)

  (* `qfMinim {gram, boundOpt, maxVecsOpt}` enumerates all nonzero `x in Z^n` with `x^T * gram * x <= bound` (minimal norm when `boundOpt = NONE`).

     Raises: `MathError.Error` with `Domain` if `gram` is not positive definite.

     Equivalents: PARI/GP `qfminim`. *)
  val qfMinim : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result

  (* `qfCvp prec {gram, target, boundOpt, maxVecsOpt}` finds lattice vectors `x in Z^n` closest to `target` under quadratic form `gram`.

     Equivalents: PARI/GP `qfcvp`. *)
  val qfCvp : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result

  (* `qfRep {gram, bound, oddOnly}` returns the vector `[r_1, ..., r_bound]` counting half-representations `x^T * gram * x = 2*k` (or `k`).

     Equivalents: PARI/GP `qfrep`. *)
  val qfRep : {gram : IntMat.t, bound : int, oddOnly : bool} -> IntInf.int vector

  (* `forQfVec (gram, bound)` lazily streams all nonzero half-space lattice vectors `x` with `x^T * gram * x <= bound`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forQfVec : IntMat.t * IntInf.int -> IntInf.int vector MathIter.stream

  (* ---- Lattice automorphisms, isomorphisms, orbits, and perfection ---- *)

  (* `qfAuto (gram, extraGrams)` computes the finite automorphism group `Aut(gram)` via Plesken-Souvignier backtracking.

     Equivalents: PARI/GP `qfauto`. *)
  val qfAuto : IntMat.t * IntMat.t list -> auto_group

  (* `qfAutoExport (grp, format)` exports `grp` as a GAP (`"gap"`) or Magma (`"magma"`) group specification string.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfAutoExport : auto_group * string -> string

  (* `qfIsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for isomorphism testing against `gram`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfIsomInit : IntMat.t * IntInf.int option -> isom_data

  (* `qfIsom (g1, g2)` returns `SOME U` (unimodular with `U^T * g1 * U = g2`) if lattices `g1` and `g2` are isometric, else `NONE`.

     Equivalents: PARI/GP `qfisom`. *)
  val qfIsom : isom_data * IntMat.t -> IntMat.t option

  (* `qfOrbits (grp, vecs)` partitions `vecs` into disjoint orbits under the finite matrix group `grp`.

     Equivalents: PARI/GP `qforbits`. *)
  val qfOrbits : auto_group * IntInf.int vector list -> IntInf.int vector list list

  (* `qfPerfection gram` computes the perfection rank of positive-definite Gram matrix `gram`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfPerfection : IntMat.t -> int
end
```

#### `lib/math/linalg/quad_form_sig.sml`

```sml
(* General n-ary quadratic forms (Gauss reduction, signature, Cholesky, Jacobi
   eigendecomposition, minimization, Simon's `qfsolve` isotropic vector solver,
   `qfparam` conic parametrization) plus arbitrary-precision QR / Householder /
   eigenvalue and Lp-norm wrappers over `BallLinAlg`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `qfbil`, `qfeval`, `qfnorm`, `qfgaussred`, `qfsign`,
   `qfcholesky`, `qfjacobi`, `qfminimize`, `qfsolve`, `qfparam`, `matqr`,
   `mathouseholder`, `mateigen`, `norml2`, `normlp`; SageMath `QuadraticForm`. *)
signature QUAD_FORM =
sig
  (* Outcome of Simon's `qfsolve` over `Q`: isotropic vector or local obstruction prime / `~1` for `oo`. *)
  datatype solve_result =
      Isotropic of IntInf.int vector    (* Nonzero integer solution `x` with `x^T * G * x = 0`. *)
    | LocalObstruction of IntInf.int    (* Prime `p` (or `~1` for real place) where `G` is anisotropic. *)

  (* ---- Evaluation, Gauss reduction, signature, Cholesky, Jacobi ---- *)

  (* `bil (g, x, y)` evaluates the symmetric bilinear form `x^T * g * y`.

     Equivalents: PARI/GP `qfbil`. *)
  val bil : RatMat.t * Rational.t vector * Rational.t vector -> Rational.t

  (* `eval (g, x)` evaluates the quadratic form `x^T * g * x` (and matrix form `X^T * g * X` via `evalMat`).

     Equivalents: PARI/GP `qfeval`, `qfnorm`. *)
  val eval : RatMat.t * Rational.t vector -> Rational.t

  (* `evalMat (g, xMat)` evaluates `xMat^T * g * xMat`. *)
  val evalMat : RatMat.t * RatMat.t -> RatMat.t

  (* `gaussRed g` computes Lagrange/Gauss diagonalization of symmetric `g`, returning upper-triangular transform and diagonal weights.

     Equivalents: PARI/GP `qfgaussred`. *)
  val gaussRed : RatMat.t -> {transform : RatMat.t, diag : Rational.t vector}

  (* `sign g` returns `(pos, neg)` counts of positive and negative eigenvalues of symmetric `g`.

     Equivalents: PARI/GP `qfsign`. *)
  val sign : RatMat.t -> int * int

  (* `cholesky prec g` computes the upper-triangular Cholesky factor `R` (`R^T * R = g`) of positive-definite `g`.

     Equivalents: PARI/GP `qfcholesky`. *)
  val cholesky : int -> BallLinAlg.real_mat -> BallLinAlg.real_mat option

  (* `jacobi prec g` computes certified eigenvalues and orthonormal eigenvectors of real symmetric `g`.

     Equivalents: PARI/GP `qfjacobi`. *)
  val jacobi : int -> BallLinAlg.real_mat -> {values : RealBall.t vector, vectors : BallLinAlg.real_mat}

  (* ---- Minimization, isotropic solving (Simon), and parametrization ---- *)

  (* `minimize g` minimizes the determinant of symmetric integer matrix `g`, returning `(minG, transform, scale)`.

     Equivalents: PARI/GP `qfminimize`. *)
  val minimize : IntMat.t -> {form : IntMat.t, transform : RatMat.t, scale : IntInf.int}

  (* `solve g` finds a nontrivial rational isotropic vector `x^T * g * x = 0` or certifies a local Hasse obstruction via Denis Simon's algorithm.

     Equivalents: PARI/GP `qfsolve`. *)
  val solve : IntMat.t -> solve_result

  (* `param (g, sol, degFlag)` parametrizes all rational points on the ternary conic `x^T * g * x = 0` from known point `sol`.

     Equivalents: PARI/GP `qfparam`. *)
  val param : IntMat.t * IntInf.int vector * bool -> IntPoly.t vector

  (* ---- Arbitrary-precision QR, Householder, eigenvalues, and Lp norms ---- *)

  (* `matQr prec a` computes certified QR factorization `(Q, R)` of real/complex ball matrix `a`.

     Equivalents: PARI/GP `matqr`. *)
  val matQr : int -> BallLinAlg.complex_mat -> {q : BallLinAlg.complex_mat, r : BallLinAlg.complex_mat}

  (* `matHouseholder prec (qFactor, rhs)` applies a Householder reflector decomposition to `rhs`.

     Equivalents: PARI/GP `mathouseholder`. *)
  val matHouseholder : int -> BallLinAlg.complex_mat * BallLinAlg.complex_mat -> BallLinAlg.complex_mat

  (* `matEigen prec a` computes certified eigenvalues and eigenvectors of complex matrix `a`.

     Equivalents: PARI/GP `mateigen`. *)
  val matEigen : int -> BallLinAlg.complex_mat -> {values : ComplexBall.t list, vectors : BallLinAlg.complex_mat}

  (* `normL2 prec xs` computes the squared Euclidean norm `sum |x_i|^2` (matching PARI's `norml2`).

     Equivalents: PARI/GP `norml2`. *)
  val normL2 : int -> ComplexBall.t vector -> RealBall.t

  (* `normLp prec (xs, pOpt)` computes the `L^p` norm (`L^oo` when `pOpt = NONE`).

     Equivalents: PARI/GP `normlp`. *)
  val normLp : int -> ComplexBall.t vector * RealBall.t option -> RealBall.t
end
```

### `lib/math/nf` (10 signature files)

#### `lib/math/nf/nf_sig.sml`

```sml
(* Algebraic number fields `K = Q[x]/(T(x))`: Round 2/4 maximal orders,
   discriminants, polynomial reduction (`polred*`), element arithmetic,
   prime-ideal reduction (`modpr`), polynomial factoring/roots over `K`,
   local Hilbert symbols, subfields, composita, and Galois conjugates.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nfinit`, `nfbasis`, `nfdisc`, `nfdiscfactors`,
   `nfcertify`, `nfnewprec`, `polred`, `polredabs`, `polredbest`, `polredord`,
   `poltschirnhaus`, `nfalgtobasis`, `nfbasistoalg`, `matalgtobasis`,
   `matbasistoalg`, `nfelt*`, `nfmodpr*`, `nfkermodpr`, `nfsolvemodpr`,
   `nffactor`, `factornf`, `nfroots`, `nffactormod`, `nfpolsturm`, `nfhilbert`,
   `nfislocalpower`, `nfrootsof1`, `nfweilheight`, `nfisisom`, `nfisincl`,
   `nfcompositum`, `polcompositum`, `nfsplitting`, `nfsubfields*`,
   `nfgaloisconj`, `nfgaloisapply`, `modreverse`, `bestapprnf`, `conjvec`;
   FLINT `nf.h`, `nf_elem.h`; SageMath `NumberField`. *)
signature NF =
sig
  (* ---- Types ---- *)

  (* Precomputed number field structure `K = Q[x]/(T)` with maximal order `O_K`, signature `(r1, r2)`, roots, and embeddings. *)
  type t

  (* Algebraic element of `K` stored in the integral basis `Z_K` (length `n = deg T`). *)
  eqtype elt

  (* Prime ideal `pr` of `O_K` (lying above rational prime `p`, with ramification `e`, inertia `f`, two-element gens). *)
  type prime_ideal = {
    p : IntInf.int,
    gen : elt,
    e : int,
    f : int,
    antiUniformizer : elt
  }

  (* Precomputed residue field reduction context `O_K / pr` (`nfmodprinit`). *)
  type modpr

  (* ---- Maximal orders, discriminants, initialization, and polynomial reduction ---- *)

  (* `basis {poly, maxPrimeOpt}` computes an integral basis of `O_K` via Round 2 / Round 4 (`NONE` = full factorization).

     Equivalents: PARI/GP `nfbasis`. *)
  val basis : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> RatPoly.t vector

  (* `disc {poly, maxPrimeOpt}` computes the exact field discriminant `d_K` of `Q[x]/(poly)`.

     Equivalents: PARI/GP `nfdisc`. *)
  val disc : {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} -> IntInf.int

  (* `discFactors poly` returns `(d_K, factorization)` of the field discriminant.

     Equivalents: PARI/GP `nfdiscfactors`. *)
  val discFactors : IntPoly.t -> IntInf.int * FactorInt.factorization

  (* `init {poly, prec, partialMaxOrder}` initializes a full `Nf.t` structure at `prec` bits of complex precision.

     Raises: `MathError.Error` with `NotIrreducible` if `poly` is reducible over `Q`.

     Equivalents: PARI/GP `nfinit`; FLINT `nf_init`; SageMath `NumberField`. *)
  val init : {poly : IntPoly.t, prec : int, partialMaxOrder : bool} -> t

  (* `certify k` verifies that the cached maximal order of `k` is unconditionally maximal (returns empty list if certified, else composite factors to re-check).

     Equivalents: PARI/GP `nfcertify`. *)
  val certify : t -> IntInf.int list

  (* `newPrec (k, prec)` recomputes complex embeddings, roots, and `T_2` matrix of `k` to `prec` bits.

     Equivalents: PARI/GP `nfnewprec`. *)
  val newPrec : t * int -> t

  (* `pol k` returns the defining monic irreducible polynomial `T(x) in Z[x]`.

     Equivalents: PARI/GP `.pol`. *)
  val pol : t -> IntPoly.t

  (* `degree k` returns `n = [K : Q]`. *)
  val degree : t -> int

  (* `sign k` returns `(r1, r2)` (real and pairs of complex embeddings).

     Equivalents: PARI/GP `.sign`, `.r1`, `.r2`. *)
  val sign : t -> int * int

  (* `fieldDisc k` returns the field discriminant `d_K`.

     Equivalents: PARI/GP `.disc`. *)
  val fieldDisc : t -> IntInf.int

  (* `index k` returns the equation-order index `[O_K : Z[theta]]`.

     Equivalents: PARI/GP `.index`. *)
  val index : t -> IntInf.int

  (* `zk k` returns the integral basis `[w_1, ..., w_n]` as polynomials in `Q[x]`.

     Equivalents: PARI/GP `.zk`. *)
  val zk : t -> RatPoly.t vector

  (* `roots k` returns the `r1` real roots followed by `r2` upper-half-plane complex roots of `T`.

     Equivalents: PARI/GP `.roots`. *)
  val roots : t -> ComplexBall.t vector

  (* `t2Matrix k` returns the real positive-definite `T_2` Gram matrix of `O_K`.

     Equivalents: PARI/GP `.t2`. *)
  val t2Matrix : t -> BallLinAlg.real_mat

  (* `diff k` returns the different ideal `D_K` as a column HNF integer matrix.

     Equivalents: PARI/GP `.diff`. *)
  val diff : t -> IntMat.t

  (* `codiff k` returns the codifferent ideal `D_K^(-1)` as a rational HNF matrix.

     Equivalents: PARI/GP `.codiff`. *)
  val codiff : t -> RatMat.t

  (* `polRed poly` computes small defining polynomials for `Q[x]/(poly)` and its subfields via LLL on `T_2`.

     Equivalents: PARI/GP `polred`. *)
  val polRed : IntPoly.t -> IntPoly.t list

  (* `polRedAbs poly` computes the canonical minimal-`T_2` defining polynomial of `Q[x]/(poly)` and change-of-variable map.

     Equivalents: PARI/GP `polredabs`. *)
  val polRedAbs : IntPoly.t -> IntPoly.t * RatPoly.t

  (* `polRedBest poly` computes a strongly reduced (polynomial-time) defining polynomial and reverse map.

     Equivalents: PARI/GP `polredbest`. *)
  val polRedBest : IntPoly.t -> IntPoly.t * RatPoly.t

  (* `polRedOrd poly` computes reduced defining polynomials for the equation order `Z[x]/(poly)`.

     Equivalents: PARI/GP `polredord`. *)
  val polRedOrd : IntPoly.t -> IntPoly.t list

  (* `polTschirnhaus (rng, poly)` applies a random Tschirnhausen transformation to `poly`.

     Equivalents: PARI/GP `poltschirnhaus`. *)
  val polTschirnhaus : Random.gen * IntPoly.t -> IntPoly.t * Random.gen

  (* ---- Element conversions, arithmetic, and residue fields ---- *)

  (* `algToBasis (k, p)` converts algebraic expression `p(theta)` into `Z_K`-basis coordinates.

     Equivalents: PARI/GP `nfalgtobasis`. *)
  val algToBasis : t * RatPoly.t -> elt

  (* `basisToAlg (k, x)` converts `Z_K`-basis coordinates `x` back to `RatPoly.t` modulo `T`.

     Equivalents: PARI/GP `nfbasistoalg`. *)
  val basisToAlg : t * elt -> RatPoly.t

  (* `matAlgToBasis (k, m)` applies `algToBasis` entrywise to a matrix of `RatPoly.t`.

     Equivalents: PARI/GP `matalgtobasis`. *)
  val matAlgToBasis : t * RatPoly.t vector vector -> elt vector vector

  (* `matBasisToAlg (k, m)` applies `basisToAlg` entrywise to a matrix of `elt`.

     Equivalents: PARI/GP `matbasistoalg`. *)
  val matBasisToAlg : t * elt vector vector -> RatPoly.t vector vector

  (* `fromCoords cs` builds an `elt` from `Z_K`-basis rational coordinates. *)
  val fromCoords : Rational.t vector -> elt

  (* `toCoords x` returns the `Z_K`-basis rational coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `zero k` returns `0 in K`. *)
  val zero : t -> elt

  (* `one k` returns `1 in K`. *)
  val one : t -> elt

  (* `eltAdd (k, a, b)` returns `a + b` in `K`.

     Equivalents: PARI/GP `nfeltadd`. *)
  val eltAdd : t * elt * elt -> elt

  (* `eltSub (k, a, b)` returns `a - b` in `K`. *)
  val eltSub : t * elt * elt -> elt

  (* `eltMul (k, a, b)` returns `a * b` in `K`.

     Equivalents: PARI/GP `nfeltmul`. *)
  val eltMul : t * elt * elt -> elt

  (* `eltDiv (k, a, b)` returns `a / b` in `K`.

     Equivalents: PARI/GP `nfeltdiv`. *)
  val eltDiv : t * elt * elt -> elt

  (* `eltPow (k, a, e)` returns `a^e` for signed integer `e`.

     Equivalents: PARI/GP `nfeltpow`. *)
  val eltPow : t * elt * IntInf.int -> elt

  (* `eltDivRem (k, a, b)` returns `(q, r)` with `q in O_K`, `a = q * b + r` and small `r`.

     Equivalents: PARI/GP `nfeltdivrem`, `nfeltdiveuc`, `nfeltmod`. *)
  val eltDivRem : t * elt * elt -> elt * elt

  (* `eltReduce (k, a, idealHnf)` reduces `a` modulo integral ideal `idealHnf`.

     Equivalents: PARI/GP `nfeltreduce`. *)
  val eltReduce : t * elt * IntMat.t -> elt

  (* `eltNorm (k, a)` computes the absolute norm `N_{K/Q}(a)`.

     Equivalents: PARI/GP `nfeltnorm`. *)
  val eltNorm : t * elt -> Rational.t

  (* `eltTrace (k, a)` computes the absolute trace `Tr_{K/Q}(a)`.

     Equivalents: PARI/GP `nfelttrace`. *)
  val eltTrace : t * elt -> Rational.t

  (* `eltEmbed prec (k, a)` returns the `r1 + r2` archimedean embeddings of `a` (`conjVec`).

     Equivalents: PARI/GP `nfeltembed`, `conjvec`. *)
  val eltEmbed : int -> t * elt -> ComplexBall.t vector

  (* `eltSign (k, a)` returns the signs in `{~1, 0, 1}` of `a` at all `r1` real places of `k`.

     Equivalents: PARI/GP `nfeltsign`. *)
  val eltSign : t * elt -> int vector

  (* `eltVal (k, a, pr)` returns the `pr`-adic valuation `v_pr(a)` (`NONE` if `a = 0`).

     Equivalents: PARI/GP `nfeltval`. *)
  val eltVal : t * elt * prime_ideal -> int option

  (* `eltIsSquare (k, a)` returns `SOME s` if `a = s^2` in `K`, or `NONE`.

     Equivalents: PARI/GP `nfeltissquare`. *)
  val eltIsSquare : t * elt -> elt option

  (* `eltIsPower (k, a, n)` returns `SOME r` if `a = r^n` in `K`, or `NONE`.

     Equivalents: PARI/GP `nfeltispower`. *)
  val eltIsPower : t * elt * int -> elt option

  (* `modPrInit (k, pr)` initializes the residue field `O_K / pr`.

     Equivalents: PARI/GP `nfmodprinit`. *)
  val modPrInit : t * prime_ideal -> modpr

  (* `modPr (k, a, mp)` reduces `pr`-integral `a` into `O_K / pr`.

     Equivalents: PARI/GP `nfmodpr`, `nfeltreducemodpr`. *)
  val modPr : t * elt * modpr -> FiniteField.elt

  (* `modPrLift (k, x, mp)` lifts an element of `O_K / pr` back to `O_K`.

     Equivalents: PARI/GP `nfmodprlift`. *)
  val modPrLift : t * FiniteField.elt * modpr -> elt

  (* `eltMulModPr (k, a, b, mp)` multiplies two elements modulo `pr`.

     Equivalents: PARI/GP `nfeltmulmodpr`. *)
  val eltMulModPr : t * elt * elt * modpr -> elt

  (* `eltDivModPr (k, a, b, mp)` divides `a` by `b` modulo `pr`.

     Equivalents: PARI/GP `nfeltdivmodpr`. *)
  val eltDivModPr : t * elt * elt * modpr -> elt

  (* `eltPowModPr (k, a, e, mp)` computes `a^e mod pr`.

     Equivalents: PARI/GP `nfeltpowmodpr`. *)
  val eltPowModPr : t * elt * IntInf.int * modpr -> elt

  (* `kerModPr (k, mat, mp)` computes the kernel of `mat` over `O_K / pr`.

     Equivalents: PARI/GP `nfkermodpr`. *)
  val kerModPr : t * elt vector vector * modpr -> elt vector vector

  (* `solveModPr (k, mat, rhs, mp)` solves `mat * x = rhs` over `O_K / pr`.

     Equivalents: PARI/GP `nfsolvemodpr`. *)
  val solveModPr : t * elt vector vector * elt vector * modpr -> elt vector option

  (* ---- Polynomials, local symbols, roots of unity, subfields, and morphisms ---- *)

  (* `factorPoly (k, poly)` factors `poly in K[y]` into irreducible factors over `K`.

     Equivalents: PARI/GP `nffactor`, `factornf`. *)
  val factorPoly : t * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list

  (* `factorPolyMod (k, poly, pr)` factors `poly in O_K[y]` modulo prime ideal `pr`.

     Equivalents: PARI/GP `nffactormod`. *)
  val factorPolyMod : t * elt PolyCtx.poly * prime_ideal -> (elt PolyCtx.poly * int) list

  (* `rootsPoly (k, poly)` returns all roots of `poly` lying in `K`.

     Equivalents: PARI/GP `nfroots`. *)
  val rootsPoly : t * elt PolyCtx.poly -> elt list

  (* `polSturm (k, poly, rangeOpt)` counts real roots of `poly in K[y]` at each real embedding of `K`.

     Equivalents: PARI/GP `nfpolsturm`. *)
  val polSturm : t * elt PolyCtx.poly * (Rational.t * Rational.t) option -> int vector

  (* `hilbert (k, a, b, prOpt)` computes the local Hilbert symbol `(a, b)_pr` in `K` (or at real place `idx` when `NONE`).

     Equivalents: PARI/GP `nfhilbert`. *)
  val hilbert : t * elt * elt * prime_ideal option -> int

  (* `isLocalPower (k, pr, a, n)` tests whether `a` is an `n`-th power in the completion `K_pr`.

     Equivalents: PARI/GP `nfislocalpower`. *)
  val isLocalPower : t * prime_ideal * elt * int -> bool

  (* `rootsOf1 k` computes the cyclic torsion subgroup of roots of unity in `K^*`: `(order, generator)`.

     Equivalents: PARI/GP `nfrootsof1`. *)
  val rootsOf1 : t -> int * elt

  (* `weilHeight prec (k, a)` computes the absolute logarithmic Weil height `h(a)` of `a in K`.

     Equivalents: PARI/GP `nfweilheight`. *)
  val weilHeight : int -> t * elt -> RealBall.t

  (* `isIsom (k1, k2)` returns all field isomorphisms `K_1 -> K_2` (images of generator `theta_1` in `K_2`).

     Equivalents: PARI/GP `nfisisom`. *)
  val isIsom : t * t -> RatPoly.t list

  (* `isIncl (k1, k2)` returns all field embeddings `K_1 -> K_2`.

     Equivalents: PARI/GP `nfisincl`. *)
  val isIncl : t * t -> RatPoly.t list

  (* `compositum (p1, p2)` computes all irreducible composita of `Q[x]/(p1)` and `Q[x]/(p2)` with embeddings.

     Equivalents: PARI/GP `nfcompositum`, `polcompositum`. *)
  val compositum : IntPoly.t * IntPoly.t -> {poly : IntPoly.t, emb1 : RatPoly.t, emb2 : RatPoly.t, k : int} list

  (* `splittingField (poly, degBoundOpt)` computes a defining polynomial of the splitting field of `poly` over `Q`.

     Equivalents: PARI/GP `nfsplitting`. *)
  val splittingField : IntPoly.t * int option -> IntPoly.t

  (* `subfields (k, degOpt)` returns all subfields `(definingPoly, embedding)` of `K` (of degree `d` when `SOME d`).

     Equivalents: PARI/GP `nfsubfields`. *)
  val subfields : t * int option -> (IntPoly.t * RatPoly.t) list

  (* `subfieldsMax k` returns all maximal proper subfields of `K`.

     Equivalents: PARI/GP `nfsubfieldsmax`. *)
  val subfieldsMax : t -> (IntPoly.t * RatPoly.t) list

  (* `subfieldsCm k` returns the maximal CM subfield of `K`, or `NONE` if none exists.

     Equivalents: PARI/GP `nfsubfieldscm`. *)
  val subfieldsCm : t -> (IntPoly.t * RatPoly.t) option

  (* `galoisConj k` returns all `Q`-automorphisms of `K` as polynomials in `theta`.

     Equivalents: PARI/GP `nfgaloisconj`. *)
  val galoisConj : t -> RatPoly.t list

  (* `galoisApply (k, auto, x)` applies automorphism `auto` to element `x in K`.

     Equivalents: PARI/GP `nfgaloisapply`. *)
  val galoisApply : t * RatPoly.t * elt -> elt

  (* `modReverse (a, modulus)` computes the reverse polynomial `Q` such that `Q(a(x)) = x mod modulus`.

     Equivalents: PARI/GP `modreverse`. *)
  val modReverse : RatPoly.t * RatPoly.t -> RatPoly.t

  (* `bestApprNf (k, z, bound)` finds an algebraic number in `K` of bounded height closest to `z`.

     Equivalents: PARI/GP `bestapprnf`. *)
  val bestApprNf : int -> t * ComplexBall.t * IntInf.int -> elt

  (* `fieldCtx k` exposes `K` as a first-class `RingCtx.field_ctx`. *)
  val fieldCtx : t -> elt RingCtx.field_ctx
end
```

#### `lib/math/nf/ideal_sig.sml`

```sml
(* Fractional and integral ideals of a Dedekind domain `O_K`: HNF and
   two-element forms, ideal arithmetic, Dedekind prime decomposition, ideal
   factorization, Chinese remainder theorem, `(O_K / I)^*` (`idealstar` /
   `ideallog`), Frobenius and ramification groups, LLL reduction, and bounded-norm
   enumeration.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `idealhnf`, `idealtwoelt`, `idealfromgens`, `nfisideal`,
   `idealadd`, `idealaddtoone`, `idealmul`, `idealdiv`, `idealinv`, `idealpow`,
   `idealintersect`, `idealnorm`, `idealnumden`, `idealval`, `idealcoprime`,
   `idealchinese`, `idealappr`, `idealprimedec`, `idealfactor`,
   `idealfactorback`, `idealismaximal`, `idealispower`, `idealmin`, `idealred`,
   `idealredmodpower`, `idealstar`, `ideallog`, `idealprincipalunits`,
   `idealfrobenius`, `idealramgroups`, `ideallist`, `ideallistarch`,
   `idealdown`. *)
signature IDEAL =
sig
  (* ---- Types ---- *)

  (* Fractional ideal represented in canonical scaled column HNF `(1/denom) * hnfMat` in `Z_K`-basis. *)
  eqtype t

  (* Structure of `(O_K / mod)^*` including archimedean signature signs (`idealstar` / `bid`). *)
  type bid

  (* Modulus `(integralIdeal, realPlaces)` where `realPlaces` is a boolean mask of length `r1`. *)
  type modulus = t * bool vector

  (* ---- Construction and inspection ---- *)

  (* `hnf (k, gens)` computes the canonical HNF fractional ideal generated by `gens` in `K`.

     Equivalents: PARI/GP `idealhnf`, `idealfromgens`. *)
  val hnf : Nf.t * Nf.elt list -> t

  (* `fromTwoElt (k, a, b)` computes the HNF ideal `a * O_K + b * O_K`. *)
  val fromTwoElt : Nf.t * Nf.elt * Nf.elt -> t

  (* `fromPrime (k, pr)` converts prime ideal `pr` into HNF form. *)
  val fromPrime : Nf.t * Nf.prime_ideal -> t

  (* `fromInt (k, n)` returns the principal ideal `n * O_K`. *)
  val fromInt : Nf.t * IntInf.int -> t

  (* `twoElt (k, idl)` returns a two-element representation `(a, b)` of `idl` with `a in Q` and `b in K`.

     Equivalents: PARI/GP `idealtwoelt`. *)
  val twoElt : Nf.t * t -> Rational.t * Nf.elt

  (* `isIdeal (k, mat)` tests whether the column span of rational matrix `mat` is an `O_K`-ideal.

     Equivalents: PARI/GP `nfisideal`. *)
  val isIdeal : Nf.t * RatMat.t -> bool

  (* `toMatrix idl` returns `(hnfIntMat, denom)` representing `(1/denom) * hnfIntMat`. *)
  val toMatrix : t -> IntMat.t * IntInf.int

  (* `numDen (k, idl)` splits fractional ideal `idl = num / den` into coprime integral ideals.

     Equivalents: PARI/GP `idealnumden`. *)
  val numDen : Nf.t * t -> t * t

  (* `norm (k, idl)` computes the exact absolute norm `N(idl) in Q_{>0}`.

     Equivalents: PARI/GP `idealnorm`. *)
  val norm : Nf.t * t -> Rational.t

  (* `down (k, idl)` returns the positive rational generator of `idl cap Q`.

     Equivalents: PARI/GP `idealdown`. *)
  val down : Nf.t * t -> Rational.t

  (* ---- Arithmetic, factorization, and CRT ---- *)

  (* `add (k, i1, i2)` returns `i1 + i2`.

     Equivalents: PARI/GP `idealadd`. *)
  val add : Nf.t * t * t -> t

  (* `addToOne (k, ideals)` finds `[e_1, ..., e_m]` with `e_j in ideals_j` and `sum e_j = 1`.

     Raises: `MathError.Error` with `Domain` if the ideals are not jointly coprime.

     Equivalents: PARI/GP `idealaddtoone`. *)
  val addToOne : Nf.t * t list -> Nf.elt list

  (* `mul (k, i1, i2)` returns `i1 * i2`.

     Equivalents: PARI/GP `idealmul`. *)
  val mul : Nf.t * t * t -> t

  (* `inv (k, idl)` returns `idl^(-1)`.

     Equivalents: PARI/GP `idealinv`. *)
  val inv : Nf.t * t -> t

  (* `divI (k, i1, i2)` returns `i1 * i2^(-1)`.

     Equivalents: PARI/GP `idealdiv`. *)
  val divI : Nf.t * t * t -> t

  (* `pow (k, idl, n)` returns `idl^n` for any signed integer `n`.

     Equivalents: PARI/GP `idealpow`. *)
  val pow : Nf.t * t * IntInf.int -> t

  (* `intersect (k, i1, i2)` returns `i1 cap i2`.

     Equivalents: PARI/GP `idealintersect`. *)
  val intersect : Nf.t * t * t -> t

  (* `primeDec (k, p, maxRamOpt)` computes the Dedekind prime decomposition `p * O_K = prod pr_i^(e_i)`.

     Equivalents: PARI/GP `idealprimedec`. *)
  val primeDec : Nf.t * IntInf.int * int option -> Nf.prime_ideal list

  (* `factor (k, idl)` factors fractional ideal `idl` into prime ideals `[(pr_i, e_i)]`.

     Equivalents: PARI/GP `idealfactor`. *)
  val factor : Nf.t * t -> (Nf.prime_ideal * int) list

  (* `factorBack (k, pairs)` multiplies `prod idl_i^e_i`.

     Equivalents: PARI/GP `idealfactorback`. *)
  val factorBack : Nf.t * (t * int) list -> t

  (* `valAt (k, idl, pr)` returns `v_pr(idl)`.

     Equivalents: PARI/GP `idealval`. *)
  val valAt : Nf.t * t * Nf.prime_ideal -> int

  (* `isMaximal (k, idl)` returns `SOME pr` if `idl` is a prime ideal of `O_K`, else `NONE`.

     Equivalents: PARI/GP `idealismaximal`. *)
  val isMaximal : Nf.t * t -> Nf.prime_ideal option

  (* `isPower (k, idl, n)` returns `SOME rootIdl` if `idl = rootIdl^n`, else `NONE`.

     Equivalents: PARI/GP `idealispower`. *)
  val isPower : Nf.t * t * int -> t option

  (* `coprime (k, i1, i2)` returns `beta in K` such that `beta * i1` is an integral ideal coprime to `i2`.

     Equivalents: PARI/GP `idealcoprime`. *)
  val coprime : Nf.t * t * t -> Nf.elt

  (* `chinese (k, congruences, archSignsOpt)` solves simultaneous ideal/archimedean congruences `x = a_i (mod pr_i^e_i)`.

     Equivalents: PARI/GP `idealchinese`. *)
  val chinese : Nf.t * (Nf.prime_ideal * int * Nf.elt) list * int vector option -> Nf.elt

  (* `appr (k, idl)` computes an element `x in K` with `v_pr(x) = v_pr(idl)` at all primes dividing `idl` and `>= 0` elsewhere.

     Equivalents: PARI/GP `idealappr`. *)
  val appr : Nf.t * t -> Nf.elt

  (* ---- Reduction, ray-modulus units (`idealstar`), Galois inertia, and enumeration ---- *)

  (* `min (k, idl, weightsOpt)` computes a short nonzero element in `idl` via LLL.

     Equivalents: PARI/GP `idealmin`. *)
  val min : Nf.t * t * RealBall.t vector option -> Nf.elt

  (* `red (k, idl, weightsOpt)` computes an LLL-reduced equivalent ideal `(redIdl, factor)` with `redIdl = factor * idl`.

     Equivalents: PARI/GP `idealred`. *)
  val red : Nf.t * t * RealBall.t vector option -> t * Nf.elt

  (* `redModPower (k, idl, n)` reduces `idl` modulo `n`-th powers of principal ideals.

     Equivalents: PARI/GP `idealredmodpower`. *)
  val redModPower : Nf.t * t * int -> Nf.elt

  (* `star (k, modl)` computes the finite abelian group `bid = (O_K / modl)^*` with discrete-log tables.

     Equivalents: PARI/GP `idealstar`. *)
  val star : Nf.t * modulus -> bid

  (* `bidGroup b` returns the abstract abelian group structure of `b`.

     Equivalents: PARI/GP `.clgp`, `.cyc`, `.no`, `.zkst`. *)
  val bidGroup : bid -> AbelianGroup.t

  (* `bidGens b` returns generators of `(O_K / modl)^*` in `O_K`. *)
  val bidGens : bid -> Nf.elt list

  (* `log (k, x, b)` computes the discrete logarithm of `x` in `b = (O_K / modl)^*`.

     Equivalents: PARI/GP `ideallog`. *)
  val log : Nf.t * Nf.elt * bid -> IntInf.int list

  (* `principalUnits (k, pr, e)` computes the group of 1-units `(1 + pr) / (1 + pr^e)`.

     Equivalents: PARI/GP `idealprincipalunits`. *)
  val principalUnits : Nf.t * Nf.prime_ideal * int -> AbelianGroup.t * Nf.elt list

  (* `frobenius (k, galAutos, pr)` computes the Frobenius automorphism at unramified prime `pr` in Galois `k`.

     Equivalents: PARI/GP `idealfrobenius`. *)
  val frobenius : Nf.t * RatPoly.t list * Nf.prime_ideal -> Perm.t

  (* `ramGroups (k, galAutos, pr)` returns the chain of higher ramification groups `G_0 >= G_1 >= ...` at `pr`.

     Equivalents: PARI/GP `idealramgroups`. *)
  val ramGroups : Nf.t * RatPoly.t list * Nf.prime_ideal -> Perm.t list list

  (* `list (k, bound)` lists all integral ideals of `O_K` of norm `<= bound` grouped by norm.

     Equivalents: PARI/GP `ideallist`. *)
  val list : Nf.t * int -> t list vector

  (* `listArch (k, ideals, archMask)` pairs ideals with their `bid` structures for archimedean signature `archMask`.

     Equivalents: PARI/GP `ideallistarch`. *)
  val listArch : Nf.t * t list vector * bool vector -> (t * bid) list vector
end
```

#### `lib/math/nf/bnf_sig.sml`

```sml
(* Buchmann's subexponential class group and fundamental unit group engine
   (`bnf`), unconditional GRH-free certification (`bnfcertify`), principal ideal
   testing, S-units, norm equations, and Dedekind zeta Dirichlet coefficients.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `bnfinit`, `bnfcertify`, `bnfisprincipal`, `bnfunits`,
   `bnfisunit`, `bnfsunit`, `bnfissunit`, `bnfsignunit`, `bnfnarrow`,
   `bnfisnorm`, `bnfisintnorm`, `bnfdecodemodule`, `bnflog`, `bnflogdegree`,
   `bnflogef`, `dirzetak`; SageMath `NumberField.class_group`, `UnitGroup`. *)
signature BNF =
sig
  (* ---- Types ---- *)

  (* Class-group and unit-group data for a number field `K`, carrying explicit `grh_status`. *)
  type t

  (* Precomputed S-unit group data for a finite set of prime ideals `S`. *)
  type sunit_data

  (* ---- Initialization and unconditional certification ---- *)

  (* `init {poly, prec, tech}` computes class group, regulator, and fundamental units of `Q[x]/(poly)` via Buchmann's algorithm (tagged `AssumedGRH` until certified).

     Equivalents: PARI/GP `bnfinit`. *)
  val init : {poly : IntPoly.t, prec : int, tech : {c1 : real, c2 : real} option} -> t

  (* `certify b` proves unconditionally (without GRH) that the class group and regulator of `b` are exact, returning an `Unconditional` `Bnf.t`.

     Equivalents: PARI/GP `bnfcertify`. *)
  val certify : t -> t

  (* `status b` returns `Unconditional` if certified free of GRH, else `AssumedGRH`. *)
  val status : t -> MathError.grh_status

  (* `nf b` extracts the underlying `Nf.t`.

     Equivalents: PARI/GP `.nf`. *)
  val nf : t -> Nf.t

  (* `classGroup b` returns the finite abelian class group `Cl(K)` (`order`, `cyc`) and generator ideals.

     Equivalents: PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`. *)
  val classGroup : t -> {group : AbelianGroup.t, gens : Ideal.t list}

  (* `regulator b` returns the certified regulator `R_K` of `K`.

     Equivalents: PARI/GP `.reg`. *)
  val regulator : t -> RealBall.t

  (* `torsionUnit b` returns `(w, zeta)` where `w` is the number of roots of unity in `K`.

     Equivalents: PARI/GP `.tu`. *)
  val torsionUnit : t -> int * Nf.elt

  (* `fundUnits b` returns the fundamental units `[u_1, ..., u_{r1+r2-1}]` (compact or expanded).

     Equivalents: PARI/GP `.fu`, `bnfunits`. *)
  val fundUnits : t -> Nf.elt list

  (* `sUnits (b, primes)` computes the `S`-unit group for finite prime-ideal list `primes`.

     Equivalents: PARI/GP `bnfsunit`. *)
  val sUnits : t * Nf.prime_ideal list -> sunit_data

  (* ---- Principal ideals, unit tests, narrow class group, and norm equations ---- *)

  (* `isPrincipal (b, idl)` expresses ideal `idl` in `Cl(K)` coordinates and returns `SOME alpha` with `idl = alpha * O_K` when principal.

     Equivalents: PARI/GP `bnfisprincipal`. *)
  val isPrincipal : t * Ideal.t -> {classCoords : IntInf.int list, generator : Nf.elt option}

  (* `isUnit (b, x)` expresses unit `x in O_K^*` in terms of `fundUnits b` and `torsionUnit b`, or `NONE` if `x` is not a unit.

     Equivalents: PARI/GP `bnfisunit`. *)
  val isUnit : t * Nf.elt -> IntInf.int list option

  (* `isSUnit (b, su, x)` expresses `x` in terms of `S`-units `su`, or `NONE` if `x` is not an `S`-unit.

     Equivalents: PARI/GP `bnfissunit`. *)
  val isSUnit : t * sunit_data * Nf.elt -> IntInf.int list option

  (* `signUnit b` returns the `r1`-by-`(r1+r2-1)` sign matrix of fundamental units at all real embeddings.

     Equivalents: PARI/GP `bnfsignunit`. *)
  val signUnit : t -> int vector vector

  (* `narrow b` returns the narrow class group `Cl^+(K)` and generator ideals.

     Equivalents: PARI/GP `bnfnarrow`. *)
  val narrow : t -> {group : AbelianGroup.t, gens : Ideal.t list}

  (* `isNorm (b, x, prove)` solves `N_{K/Q}(alpha) = x` in `K` (returning `SOME alpha` or `NONE` / obstruction).

     Equivalents: PARI/GP `bnfisnorm`. *)
  val isNorm : t * Rational.t * bool -> {solution : Nf.elt, obstruction : IntInf.int}

  (* `isIntNorm (b, n)` returns all integral elements `alpha in O_K` (up to units) with `N_{K/Q}(alpha) = n`.

     Equivalents: PARI/GP `bnfisintnorm`. *)
  val isIntNorm : t * IntInf.int -> Nf.elt list

  (* `decodeModule (k, encoded)` decodes PARI's compact module/conductor representation.

     Equivalents: PARI/GP `bnfdecodemodule`. *)
  val decodeModule : Nf.t * IntInf.int -> Ideal.modulus

  (* `logClassGroup (b, l)` computes the `l`-adic logarithmic class group `Cl_l~(K)` for prime `l`.

     Equivalents: PARI/GP `bnflog`. *)
  val logClassGroup : t * IntInf.int -> AbelianGroup.t

  (* `logDegree (k, pr, l)` computes the logarithmic degree of `pr` for prime `l`.

     Equivalents: PARI/GP `bnflogdegree`. *)
  val logDegree : Nf.t * Nf.prime_ideal * IntInf.int -> int

  (* `logEf (k, pr, l)` computes the logarithmic ramification and inertia `(e~, f~)` at `pr`.

     Equivalents: PARI/GP `bnflogef`. *)
  val logEf : Nf.t * Nf.prime_ideal * IntInf.int -> int * int

  (* `dirZetaK (k, maxN)` computes the first `maxN` Dirichlet coefficients of the Dedekind zeta function `zeta_K(s)`.

     Equivalents: PARI/GP `dirzetak`. *)
  val dirZetaK : Nf.t * int -> IntInf.int vector
end
```

#### `lib/math/nf/quad_field_sig.sml`

```sml
(* Specialized quadratic number field operations: discriminants, fundamental
   units, regulators, class groups via binary quadratic forms, Hilbert class
   fields, and ray class fields of quadratic fields.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `quaddisc`, `quadpoly`, `quadgen`, `quadunit`,
   `quadunitindex`, `quadunitnorm`, `quadregulator`, `quadclassunit`,
   `quadhilbert`, `quadray`. *)
signature QUAD_FIELD =
sig
  (* Quadratic integer `a + b * w` where `w = (D + sqrt(D))/2` (`D = 0, 1 mod 4`). *)
  eqtype quad_elt

  (* Class group and regulator result for a quadratic order of discriminant `D`. *)
  type class_unit = {
    disc : IntInf.int,
    group : AbelianGroup.t,
    gens : Qfb.t list,
    regulator : RealBall.t,
    status : MathError.grh_status
  }

  (* `disc x` returns the fundamental discriminant of `Q(sqrt(x))` for non-square rational `x`.

     Equivalents: PARI/GP `quaddisc`. *)
  val disc : Rational.t -> IntInf.int

  (* `poly d` returns the canonical minimal polynomial `x^2 - (d mod 2)*x + ((d mod 2) - d)/4` of discriminant `d`.

     Equivalents: PARI/GP `quadpoly`. *)
  val poly : IntInf.int -> IntPoly.t

  (* `gen d` returns the quadratic generator `w` of discriminant `d`.

     Equivalents: PARI/GP `quadgen`. *)
  val gen : IntInf.int -> quad_elt

  (* `unit d` returns the fundamental unit `epsilon > 1` of the real quadratic order of discriminant `d > 0`.

     Raises: `MathError.Error` with `Domain` if `d <= 0` or `d` is a square.

     Equivalents: PARI/GP `quadunit`. *)
  val unit : IntInf.int -> quad_elt

  (* `unitIndex d` returns the Hasse unit index `[O_K^* : O_K^+*]` (or `[O^* : O_f^*]`) for discriminant `d`.

     Equivalents: PARI/GP `quadunitindex`. *)
  val unitIndex : IntInf.int -> IntInf.int

  (* `unitNorm d` returns the norm `N(epsilon)` in `{~1, 1}` of the fundamental unit for `d > 0`.

     Equivalents: PARI/GP `quadunitnorm`. *)
  val unitNorm : IntInf.int -> int

  (* `regulator prec d` computes the regulator `ln(epsilon)` of real quadratic discriminant `d > 0` at `prec` bits.

     Equivalents: PARI/GP `quadregulator`. *)
  val regulator : int -> IntInf.int -> RealBall.t

  (* `classUnit prec d` computes the class group, generators, and regulator of discriminant `d` via subexponential McCurley/Buchmann.

     Equivalents: PARI/GP `quadclassunit`. *)
  val classUnit : int -> IntInf.int -> class_unit

  (* `hilbert d` computes a defining polynomial over `Q` of the Hilbert class field of `Q(sqrt(d))`.

     Equivalents: PARI/GP `quadhilbert`. *)
  val hilbert : IntInf.int -> IntPoly.t

  (* `ray (d, conductor)` computes a defining polynomial of the ray class field modulo `conductor` over `Q(sqrt(d))`.

     Equivalents: PARI/GP `quadray`. *)
  val ray : IntInf.int * IntInf.int -> IntPoly.t
end
```

#### `lib/math/nf/thue_sig.sml`

```sml
(* Thue Diophantine equation solver `F(x, y) = a` (`deg F >= 3`, irreducible)
   using Baker's linear forms in logarithms, Bilu-Hanrot reduction, LLL, and
   `Bnf` unit/norm computations.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `thueinit`, `thue`. *)
signature THUE =
sig
  (* Precomputed Thue solver context carrying `Bnf.t`, Baker bounds, and explicit GRH status. *)
  type t

  (* `init {poly, unconditional}` initializes the Thue solver for binary form `y^d * poly(x/y)` (`unconditional = true` runs `Bnf.certify`).

     Raises: `MathError.Error` with `Domain` if `deg poly < 1`.

     Equivalents: PARI/GP `thueinit`. *)
  val init : {poly : IntPoly.t, unconditional : bool} -> t

  (* `status th` returns `Unconditional` or `AssumedGRH`. *)
  val status : t -> MathError.grh_status

  (* `solve (th, rhs, rhsFactorOpt)` finds all integer solutions `(x, y)` to `F(x, y) = rhs`.

     Equivalents: PARI/GP `thue`. *)
  val solve : t * IntInf.int * FactorInt.factorization option -> (IntInf.int * IntInf.int) list
end
```

#### `lib/math/nf/rnf_sig.sml`

```sml
(* Relative number field extensions `L / K` and Dedekind pseudo-matrices:
   HNF/SNF over `O_K`, pseudo-bases, Steinitz classes, relative discriminants,
   conductors, Kummer extensions, relative norm equations, and relative ideal
   arithmetic.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nfhnf`, `nfhnfmod`, `nfsnf`, `nfdetint`, `rnfinit`,
   `rnfequation`, `rnfbasis`, `rnfhnfbasis`, `rnfpseudobasis`, `rnfsteinitz`,
   `rnfdisc`, `rnfdet`, `rnfdedekind`, `rnfconductor`, `rnfisabelian`,
   `rnfisfree`, `rnfislocalcyclo`, `rnfkummer`, `rnfisnorminit`, `rnfisnorm`,
   `rnfnormgroup`, `rnfeltabstorel`, `rnfeltreltoabs`, `rnfeltup`, `rnfeltdown`,
   `rnfeltnorm`, `rnfelttrace`, `rnfalgtobasis`, `rnfbasistoalg`, `rnfcharpoly`,
   `rnfidealabstorel`, `rnfidealreltoabs`, `rnfidealup`, `rnfidealdown`,
   `rnfidealhnf`, `rnfidealmul`, `rnfidealfactor`, `rnfidealprimedec`,
   `rnfidealnormabs`, `rnfidealnormrel`, `rnfidealtwoelt`, `rnfpolred`,
   `rnfpolredabs`, `rnfpolredbest`, `rnflllgram`. *)
signature RNF =
sig
  (* ---- Types ---- *)

  (* Relative extension `L = K[y]/(P(y))` over base number field `K`. *)
  type t

  (* Element of `L` in relative `O_K`-pseudo-basis or polynomial coordinates. *)
  eqtype rel_elt

  (* Dedekind pseudo-matrix `(A, [I_1, ..., I_m])` over `O_K`. *)
  type pseudo_mat = {
    mat : Nf.elt vector vector,
    ideals : Ideal.t vector
  }

  (* Relative fractional ideal of `O_L` as a pseudo-matrix over `O_K`. *)
  type rel_ideal = pseudo_mat

  (* Precomputed norm-equation context for `L / K` (`rnfisnorminit`). *)
  type norm_ctx

  (* ---- Dedekind pseudo-matrix HNF / SNF over `O_K` ---- *)

  (* `nfHnf (k, pm)` computes the Hermite Normal Form of pseudo-matrix `pm` over `O_K`.

     Equivalents: PARI/GP `nfhnf`. *)
  val nfHnf : Nf.t * pseudo_mat -> pseudo_mat

  (* `nfHnfMod (k, pm, detIdeal)` computes modular HNF of `pm` given a multiple `detIdeal` of its determinant ideal.

     Equivalents: PARI/GP `nfhnfmod`. *)
  val nfHnfMod : Nf.t * pseudo_mat * Ideal.t -> pseudo_mat

  (* `nfSnf (k, pm)` computes the Smith Normal Form invariant ideals of `pm` over `O_K`.

     Equivalents: PARI/GP `nfsnf`. *)
  val nfSnf : Nf.t * pseudo_mat -> Ideal.t list

  (* `nfDetInt (k, pm)` computes an integral ideal multiple of the determinant ideal of `pm`.

     Equivalents: PARI/GP `nfdetint`. *)
  val nfDetInt : Nf.t * pseudo_mat -> Ideal.t

  (* ---- Relative extension construction and invariants ---- *)

  (* `init (baseNf, relPoly)` initializes relative extension `L = K[y]/(relPoly)`.

     Equivalents: PARI/GP `rnfinit`. *)
  val init : Nf.t * Nf.elt PolyCtx.poly -> t

  (* `baseNf r` returns the base field `K`. *)
  val baseNf : t -> Nf.t

  (* `absNf r` returns the absolute number field `L / Q`. *)
  val absNf : t -> Nf.t

  (* `equation (baseNf, relPoly)` computes an absolute defining polynomial `P_abs(x) in Z[x]` for `L / Q` and the shift `k`.

     Equivalents: PARI/GP `rnfequation`. *)
  val equation : Nf.t * Nf.elt PolyCtx.poly -> {absPoly : IntPoly.t, baseRoot : RatPoly.t, shift : int}

  (* `pseudoBasis r` returns the pseudo-basis of `O_L` as a projective `O_K`-module.

     Equivalents: PARI/GP `rnfpseudobasis`. *)
  val pseudoBasis : t -> pseudo_mat

  (* `steinitz (baseBnf, relPoly)` returns the Steinitz class of `O_L` over `O_K` in `Cl(K)`.

     Equivalents: PARI/GP `rnfsteinitz`. *)
  val steinitz : Bnf.t * Nf.elt PolyCtx.poly -> pseudo_mat * Ideal.t

  (* `isFree (baseBnf, relPoly)` returns `true` iff `O_L` is a free `O_K`-module.

     Equivalents: PARI/GP `rnfisfree`. *)
  val isFree : Bnf.t * Nf.elt PolyCtx.poly -> bool

  (* `basis (baseBnf, relPoly)` returns an explicit `O_K`-basis of `O_L` when `O_L` is free over `O_K`.

     Equivalents: PARI/GP `rnfbasis`. *)
  val basis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly vector option

  (* `hnfBasis (baseBnf, relPoly)` returns the HNF `O_K`-basis of `O_L` when free, else `NONE`.

     Equivalents: PARI/GP `rnfhnfbasis`. *)
  val hnfBasis : Bnf.t * Nf.elt PolyCtx.poly -> Nf.elt vector vector option

  (* `disc (baseNf, relPoly)` returns `(relDiscIdeal, relDiscElem)` of `L / K`.

     Equivalents: PARI/GP `rnfdisc`. *)
  val disc : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t * Nf.elt

  (* `det (baseNf, relPoly)` returns the determinant ideal of the relative order `O_L` over `O_K`.

     Equivalents: PARI/GP `rnfdet`. *)
  val det : Nf.t * Nf.elt PolyCtx.poly -> Ideal.t

  (* `dedekind (baseNf, relPoly, pr)` applies the relative Dedekind criterion at prime ideal `pr` of `O_K`.

     Equivalents: PARI/GP `rnfdedekind`. *)
  val dedekind : Nf.t * Nf.elt PolyCtx.poly * Nf.prime_ideal -> {isMaximal : bool, factor : Nf.elt PolyCtx.poly, valDisc : int}

  (* `isAbelian (baseNf, relPoly)` tests whether `L / K` is an abelian Galois extension.

     Equivalents: PARI/GP `rnfisabelian`. *)
  val isAbelian : Nf.t * Nf.elt PolyCtx.poly -> bool

  (* `conductor (baseBnf, relPoly)` computes the Artin conductor, ray class group, and norm subgroup of abelian `L / K`.

     Equivalents: PARI/GP `rnfconductor`. *)
  val conductor : Bnf.t * Nf.elt PolyCtx.poly -> {modulus : Ideal.modulus, normSubgroup : AbelianGroup.subgroup} option

  (* `isLocalCyclo r` tests whether `L / K` is locally cyclotomic everywhere.

     Equivalents: PARI/GP `rnfislocalcyclo`. *)
  val isLocalCyclo : t -> bool

  (* `kummer (baseBnf, modl, normSubgroup)` constructs a Kummer defining polynomial for a prime-degree cyclic extension of `K`.

     Equivalents: PARI/GP `rnfkummer`. *)
  val kummer : Bnf.t * Ideal.modulus * AbelianGroup.subgroup -> Nf.elt PolyCtx.poly

  (* `normGroup (baseBnf, modl, relPoly)` returns the HNF norm subgroup of `L / K` inside the ray class group modulo `modl`.

     Equivalents: PARI/GP `rnfnormgroup`. *)
  val normGroup : Bnf.t * Ideal.modulus * Nf.elt PolyCtx.poly -> AbelianGroup.subgroup

  (* `isNormInit (baseNf, relPoly, prove)` precomputes data to solve relative norm equations `N_{L/K}(y) = x`.

     Equivalents: PARI/GP `rnfisnorminit`. *)
  val isNormInit : Nf.t * Nf.elt PolyCtx.poly * bool -> norm_ctx

  (* `isNorm (ctx, x)` solves `N_{L/K}(y) = x` returning `(y, obstruction)`.

     Equivalents: PARI/GP `rnfisnorm`. *)
  val isNorm : norm_ctx * Nf.elt -> rel_elt * Nf.elt

  (* ---- Relative elements, ideals, and reduction ---- *)

  (* `eltAbsToRel (r, x)` converts absolute element `x in L` to relative representation over `K`.

     Equivalents: PARI/GP `rnfeltabstorel`. *)
  val eltAbsToRel : t * Nf.elt -> rel_elt

  (* `eltRelToAbs (r, y)` converts relative element `y` to absolute representation in `absNf r`.

     Equivalents: PARI/GP `rnfeltreltoabs`. *)
  val eltRelToAbs : t * rel_elt -> Nf.elt

  (* `eltUp (r, a)` lifts base element `a in K` into `L`.

     Equivalents: PARI/GP `rnfeltup`. *)
  val eltUp : t * Nf.elt -> rel_elt

  (* `eltDown (r, y)` projects `y in L` down to `K`, or `NONE` if `y` is not in `K`.

     Equivalents: PARI/GP `rnfeltdown`. *)
  val eltDown : t * rel_elt -> Nf.elt option

  (* `eltNorm (r, y)` computes the relative norm `N_{L/K}(y) in K`.

     Equivalents: PARI/GP `rnfeltnorm`. *)
  val eltNorm : t * rel_elt -> Nf.elt

  (* `eltTrace (r, y)` computes the relative trace `Tr_{L/K}(y) in K`.

     Equivalents: PARI/GP `rnfelttrace`. *)
  val eltTrace : t * rel_elt -> Nf.elt

  (* `algToBasis (r, p)` converts relative polynomial `p(y)` to pseudo-basis coordinates.

     Equivalents: PARI/GP `rnfalgtobasis`. *)
  val algToBasis : t * Nf.elt PolyCtx.poly -> rel_elt

  (* `basisToAlg (r, y)` converts relative coordinates `y` to a polynomial in `K[y]`.

     Equivalents: PARI/GP `rnfbasistoalg`. *)
  val basisToAlg : t * rel_elt -> Nf.elt PolyCtx.poly

  (* `charPoly (baseNf, relPoly, elem)` computes the relative characteristic polynomial of `elem` over `K`.

     Equivalents: PARI/GP `rnfcharpoly`. *)
  val charPoly : Nf.t * Nf.elt PolyCtx.poly * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `idealAbsToRel (r, idl)` converts an absolute ideal of `O_L` to a relative pseudo-matrix ideal.

     Equivalents: PARI/GP `rnfidealabstorel`. *)
  val idealAbsToRel : t * Ideal.t -> rel_ideal

  (* `idealRelToAbs (r, ridl)` converts a relative ideal of `O_L` to an absolute HNF ideal.

     Equivalents: PARI/GP `rnfidealreltoabs`. *)
  val idealRelToAbs : t * rel_ideal -> Ideal.t

  (* `idealUp (r, idl)` lifts an ideal of `O_K` to `idl * O_L`.

     Equivalents: PARI/GP `rnfidealup`. *)
  val idealUp : t * Ideal.t -> rel_ideal

  (* `idealDown (r, ridl)` computes `ridl cap O_K`.

     Equivalents: PARI/GP `rnfidealdown`. *)
  val idealDown : t * rel_ideal -> Ideal.t

  (* `idealHnf (r, ridl)` normalizes a relative ideal into HNF over `O_K`.

     Equivalents: PARI/GP `rnfidealhnf`. *)
  val idealHnf : t * rel_ideal -> rel_ideal

  (* `idealMul (r, i1, i2)` multiplies two relative ideals of `O_L`.

     Equivalents: PARI/GP `rnfidealmul`. *)
  val idealMul : t * rel_ideal * rel_ideal -> rel_ideal

  (* `idealPrimeDec (r, pr)` factors `pr * O_L` into relative prime ideals.

     Equivalents: PARI/GP `rnfidealprimedec`. *)
  val idealPrimeDec : t * Nf.prime_ideal -> (Nf.prime_ideal * int * int) list

  (* `idealFactor (r, ridl)` factors a relative ideal into prime ideals of `O_L`.

     Equivalents: PARI/GP `rnfidealfactor`. *)
  val idealFactor : t * rel_ideal -> (Nf.prime_ideal * int) list

  (* `idealNormAbs (r, ridl)` computes the absolute rational norm `N_{L/Q}(ridl)`.

     Equivalents: PARI/GP `rnfidealnormabs`. *)
  val idealNormAbs : t * rel_ideal -> Rational.t

  (* `idealNormRel (r, ridl)` computes the relative norm ideal `N_{L/K}(ridl)` in `O_K`.

     Equivalents: PARI/GP `rnfidealnormrel`. *)
  val idealNormRel : t * rel_ideal -> Ideal.t

  (* `idealTwoElt (r, ridl)` returns a two-element relative representation of `ridl`.

     Equivalents: PARI/GP `rnfidealtwoelt`. *)
  val idealTwoElt : t * rel_ideal -> rel_elt * rel_elt

  (* `polRed (baseNf, relPoly)` computes reduced relative defining polynomials for `L / K`.

     Equivalents: PARI/GP `rnfpolred`. *)
  val polRed : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly list

  (* `polRedAbs (baseNf, relPoly)` computes a canonical minimal relative defining polynomial for `L / K`.

     Equivalents: PARI/GP `rnfpolredabs`. *)
  val polRedAbs : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `polRedBest (baseNf, relPoly)` computes a fast strongly reduced relative polynomial for `L / K`.

     Equivalents: PARI/GP `rnfpolredbest`. *)
  val polRedBest : Nf.t * Nf.elt PolyCtx.poly -> Nf.elt PolyCtx.poly

  (* `lllGram (baseNf, relPoly, gram)` performs relative LLL reduction on a Hermitian/Gram matrix over `K`.

     Equivalents: PARI/GP `rnflllgram`. *)
  val lllGram : Nf.t * Nf.elt PolyCtx.poly * BallLinAlg.real_mat -> pseudo_mat
end
```

#### `lib/math/nf/bnr_sig.sml`

```sml
(* Ray class groups and computational Class Field Theory (`bnr`): conductors,
   class numbers, discriminant enumeration, Kummer & Stark class-field
   construction, Hecke L-values `L(1, chi)`, root numbers, Stark units, and
   Grunwald-Wang extensions.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `bnrinit`, `bnrconductor`, `bnrconductorofchar`,
   `bnrisconductor`, `bnrclassno`, `bnrclassnolist`, `bnrdisc`, `bnrdisclist`,
   `bnrclassfield`, `bnrcompositum`, `bnrgaloisapply`, `bnrgaloismatrix`,
   `bnrisgalois`, `bnrisprincipal`, `bnrmap`, `bnrchar`, `bnrL1`,
   `bnrrootnumber`, `bnrstark`, `bnrstarkunit`, `nfgrunwaldwang`. *)
signature BNR =
sig
  (* ---- Types ---- *)

  (* Ray class group structure `Cl_m(K)` for base `Bnf.t` and modulus `m`. *)
  type t

  (* Character on the ray class group `Cl_m(K)`. *)
  type ray_char = AbelianGroup.char_elem

  (* ---- Ray class group construction and invariants ---- *)

  (* `init (baseBnf, modl, computeGens)` computes the ray class group `Cl_modl(K)`.

     Equivalents: PARI/GP `bnrinit`. *)
  val init : Bnf.t * Ideal.modulus * bool -> t

  (* `bnf r` returns the underlying `Bnf.t`. *)
  val bnf : t -> Bnf.t

  (* `modulus r` returns the defining modulus `(f, arch)`. *)
  val modulus : t -> Ideal.modulus

  (* `group r` returns the finite abelian ray class group `Cl_m(K)`.

     Equivalents: PARI/GP `.clgp`, `.no`, `.cyc`, `.gen`. *)
  val group : t -> AbelianGroup.t

  (* `classNo (baseBnf, modl, subOpt)` computes `|Cl_modl(K) / sub|` efficiently without full generators.

     Equivalents: PARI/GP `bnrclassno`. *)
  val classNo : Bnf.t * Ideal.modulus * AbelianGroup.subgroup option -> IntInf.int

  (* `classNoList (baseBnf, idealsWithBid)` computes ray class numbers for every modulus in `idealsWithBid`.

     Equivalents: PARI/GP `bnrclassnolist`. *)
  val classNoList : Bnf.t * (Ideal.t * Ideal.bid) list vector -> IntInf.int list vector

  (* `isPrincipal (r, idl)` returns ray class coordinates and optional totally-positive congruent generator.

     Equivalents: PARI/GP `bnrisprincipal`. *)
  val isPrincipal : t * Ideal.t -> {coords : IntInf.int list, generator : Nf.elt option}

  (* ---- Conductors, discriminants, Galois action, and characters ---- *)

  (* `conductor (r, subOpt)` computes the exact conductor modulus of the class field corresponding to `subOpt`.

     Equivalents: PARI/GP `bnrconductor`. *)
  val conductor : t * AbelianGroup.subgroup option -> Ideal.modulus

  (* `conductorOfChar (r, chi)` computes the exact conductor of ray class character `chi`.

     Equivalents: PARI/GP `bnrconductorofchar`. *)
  val conductorOfChar : t * ray_char -> Ideal.modulus

  (* `isConductor (r, subOpt)` returns `true` iff `modulus r` equals the exact conductor of `subOpt`.

     Equivalents: PARI/GP `bnrisconductor`. *)
  val isConductor : t * AbelianGroup.subgroup option -> bool

  (* `disc (r, subOpt)` returns `(degree, r1, absDisc)` of the class field corresponding to `subOpt`.

     Equivalents: PARI/GP `bnrdisc`. *)
  val disc : t * AbelianGroup.subgroup option -> {degree : IntInf.int, r1 : int, absDisc : IntInf.int}

  (* `discList (baseBnf, bound, archMask)` enumerates conductors and discriminants of abelian extensions of `K` with `N(f) <= bound`.

     Equivalents: PARI/GP `bnrdisclist`. *)
  val discList : Bnf.t * int * bool vector option -> {modulus : Ideal.modulus, degree : IntInf.int, absDisc : IntInf.int} list

  (* `charList (r, subgroup, valsOpt)` lists all ray class characters trivial on `subgroup` (matching `valsOpt` on extra generators).

     Equivalents: PARI/GP `bnrchar`. *)
  val charList : t * AbelianGroup.subgroup * (Nf.elt * Rational.t) list option -> ray_char list

  (* `galoisApply (r, auto, x)` applies a base-field automorphism `auto` to an ideal/ray element.

     Equivalents: PARI/GP `bnrgaloisapply`. *)
  val galoisApply : t * RatPoly.t * Ideal.t -> IntInf.int list

  (* `galoisMatrix (r, auto)` returns the integer matrix of `auto` acting on `Cl_m(K)`.

     Equivalents: PARI/GP `bnrgaloismatrix`. *)
  val galoisMatrix : t * RatPoly.t -> IntMat.t

  (* `isGalois (r, subgroup)` tests whether the class field for `subgroup` is Galois over `Q`.

     Equivalents: PARI/GP `bnrisgalois`. *)
  val isGalois : t * AbelianGroup.subgroup -> bool

  (* `map (r1, r2)` computes the canonical projection homomorphism `Cl_{m1}(K) -> Cl_{m2}(K)` (`m2 | m1`).

     Equivalents: PARI/GP `bnrmap`. *)
  val map : t * t -> IntMat.t

  (* `compositum (r1, s1, r2, s2)` computes the subgroup of the LCM ray class group giving the compositum of two abelian extensions.

     Equivalents: PARI/GP `bnrcompositum`. *)
  val compositum : t * AbelianGroup.subgroup * t * AbelianGroup.subgroup -> t * AbelianGroup.subgroup

  (* ---- Class field construction, Hecke L-values, Stark units, and Grunwald-Wang ---- *)

  (* `classField (r, subOpt)` computes relative (or absolute) defining polynomials for the abelian class field of `subOpt` via Kummer + Stark.

     Equivalents: PARI/GP `bnrclassfield`. *)
  val classField : t * AbelianGroup.subgroup option -> Nf.elt PolyCtx.poly list

  (* `l1 prec (r, subOpt)` evaluates `L(1, chi)` for all non-trivial characters trivial on `subOpt` via `LSeries`.

     Equivalents: PARI/GP `bnrL1`. *)
  val l1 : int -> t * AbelianGroup.subgroup option -> (ray_char * ComplexBall.t) list

  (* `rootNumber prec (r, chi)` computes the Artin root number `W(chi)` (`|W(chi)| = 1`) of ray class character `chi`.

     Equivalents: PARI/GP `bnrrootnumber`. *)
  val rootNumber : int -> t * ray_char -> ComplexBall.t

  (* `stark prec (r, subOpt)` computes defining polynomials of real abelian extensions of totally real `K` via Stark's conjecture.

     Equivalents: PARI/GP `bnrstark`. *)
  val stark : int -> t * AbelianGroup.subgroup option -> IntPoly.t list

  (* `starkUnit prec (r, subOpt)` computes the numerical Stark unit(s) for totally real `K` and `subOpt`.

     Equivalents: PARI/GP `bnrstarkunit`. *)
  val starkUnit : int -> t * AbelianGroup.subgroup option -> RealBall.t list

  (* `grunwaldWang {baseNf, localExps, degree}` constructs a cyclic extension of `baseNf` of given `degree` matching prescribed local degrees at finite primes.

     Equivalents: PARI/GP `nfgrunwaldwang`. *)
  val grunwaldWang : {baseNf : Nf.t, localExps : (Nf.prime_ideal * int) list, degree : int} -> Nf.elt PolyCtx.poly
end
```

#### `lib/math/nf/galois_sig.sml`

```sml
(* Galois group computation (Allombert weakly-super-solvable `galoisinit`,
   Stauduhar `polgalois` + `galdata`/`galpol` readers), group structure,
   character tables, Artin resolvents, fixed fields, and subgroup/subfield
   lattices.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `galoisinit`, `polgalois`, `galoisidentify`,
   `galoisgetgroup`, `galoisgetname`, `galoisgetpol`, `galoisisabelian`,
   `galoisisnormal`, `galoisorder`, `galoisconjclasses`, `galoischartable`,
   `galoischarpoly`, `galoischardet`, `galoissubgroups`, `galoissubfields`,
   `galoisfixedfield`, `galoispermtopol`, `galoissplittinginit`,
   `galoissubcyclo`, `galoisexport`, `nfresolvent`. *)
signature GALOIS =
sig
  (* ---- Types ---- *)

  (* Galois group handle for a weakly-super-solvable Galois extension (`galoisinit`). *)
  type t

  (* Subgroup represented by generators and relative orders. *)
  type subgroup = {
    gens : Perm.t list,
    orders : int list
  }

  (* Transitive group identification `(order, signature, indexInDeg, name)`. *)
  type group_id = {
    order : int,
    sign : int,
    index : int,
    name : string
  }

  (* Character table of finite group `G`: conjugacy class sizes and character values (as cyclotomic polynomials or `ComplexBall.t`). *)
  type char_table = {
    conjClasses : Perm.t list list,
    table : ComplexBall.t vector vector
  }

  (* ---- Galois group computation and database queries ---- *)

  (* `init (poly, primeOpt)` computes the Galois group `t` of Galois polynomial `poly` via Allombert's p-adic algorithm (returns `NONE` if not Galois or not weakly super-solvable).

     Equivalents: PARI/GP `galoisinit`. *)
  val init : IntPoly.t * IntInf.int option -> t option

  (* `splittingInit (poly, degBoundOpt)` computes the Galois group of the splitting field of arbitrary irreducible `poly`.

     Equivalents: PARI/GP `galoissplittinginit`. *)
  val splittingInit : IntPoly.t * int option -> t

  (* `polGalois (dataCfg, poly)` identifies the Galois group of irreducible `poly` (built-in for `deg <= 7`, `galdata` for `8 <= deg <= 11`).

     Equivalents: PARI/GP `polgalois`. *)
  val polGalois : MathData.config * IntPoly.t -> group_id

  (* `identify g` returns the GAP/PARI abstract group ID `(order, index)` of `g`.

     Equivalents: PARI/GP `galoisidentify`. *)
  val identify : t -> int * int

  (* `getGroup (dataCfg, order, index)` retrieves generators of abstract group `(order, index)` from `galpol`.

     Equivalents: PARI/GP `galoisgetgroup`. *)
  val getGroup : MathData.config * int * int -> Perm.t list

  (* `getName (dataCfg, order, index)` returns the human-readable name of group `(order, index)` from `galpol`.

     Equivalents: PARI/GP `galoisgetname`. *)
  val getName : MathData.config * int * int -> string

  (* `getPol (dataCfg, order, index, subIndexOpt)` returns a realization polynomial for group `(order, index)` from `galpol`.

     Equivalents: PARI/GP `galoisgetpol`. *)
  val getPol : MathData.config * int * int * int option -> IntPoly.t

  (* ---- Group structure, characters, subgroups, and fixed fields ---- *)

  (* `group g` returns the list of permutation elements of `g`.

     Equivalents: PARI/GP `.group`, `.gen`, `.orders`. *)
  val group : t -> Perm.t list

  (* `order g` returns `|g|`.

     Equivalents: PARI/GP `galoisorder`. *)
  val order : t -> int

  (* `isAbelian g` tests whether `g` is abelian.

     Equivalents: PARI/GP `galoisisabelian`. *)
  val isAbelian : t -> bool

  (* `isNormal (g, sub)` tests whether subgroup `sub` is normal in `g`.

     Equivalents: PARI/GP `galoisisnormal`. *)
  val isNormal : t * subgroup -> bool

  (* `conjClasses g` partitions `g` into conjugacy classes.

     Equivalents: PARI/GP `galoisconjclasses`. *)
  val conjClasses : t -> Perm.t list list

  (* `charTable prec g` computes the complex character table of `g` at `prec` bits.

     Equivalents: PARI/GP `galoischartable`. *)
  val charTable : int -> t -> char_table

  (* `charPoly prec (g, chi, elem)` computes the characteristic polynomial of `elem` in representation with character `chi`.

     Equivalents: PARI/GP `galoischarpoly`. *)
  val charPoly : int -> t * ComplexBall.t vector * Perm.t -> ComplexBall.t PolyCtx.poly

  (* `charDet prec (g, chi)` computes the determinant 1-dimensional character `det(chi)`.

     Equivalents: PARI/GP `galoischardet`. *)
  val charDet : int -> t * ComplexBall.t vector -> ComplexBall.t vector

  (* `subgroups g` enumerates all subgroups of `g`.

     Equivalents: PARI/GP `galoissubgroups`. *)
  val subgroups : t -> subgroup list

  (* `fixedField (g, sub)` computes a defining polynomial and embedding of the fixed field `K^sub`.

     Equivalents: PARI/GP `galoisfixedfield`. *)
  val fixedField : t * subgroup -> IntPoly.t * RatPoly.t

  (* `subfields g` returns defining polynomials and embeddings of all subfields of `K`.

     Equivalents: PARI/GP `galoissubfields`. *)
  val subfields : t -> (IntPoly.t * RatPoly.t) list

  (* `permToPol (g, perm)` converts Galois permutation `perm` into the corresponding automorphism polynomial in `Q[x]`.

     Equivalents: PARI/GP `galoispermtopol`. *)
  val permToPol : t * Perm.t -> RatPoly.t

  (* `subcyclo (znGroup, subgroup)` constructs the fixed subfield of `Q(zeta_n)` for subgroup `H <= (Z/nZ)^*`.

     Equivalents: PARI/GP `galoissubcyclo`. *)
  val subcyclo : ZnStar.group * AbelianGroup.subgroup -> IntPoly.t

  (* `export (g, format)` exports `g` as a GAP (`"gap"`) or Magma (`"magma"`) permutation group string.

     Equivalents: PARI/GP `galoisexport`. *)
  val export : t * string -> string

  (* `nfResolvent (poly, invariantSpec)` computes a Galois resolvent polynomial of `poly` (Stauduhar/absolute resolvents).

     Equivalents: PARI/GP `nfresolvent`. *)
  val nfResolvent : IntPoly.t * int -> IntPoly.t
end
```

#### `lib/math/nf/gchar_sig.sml`

```sml
(* Hecke Grossencharacters over number fields (`gchar*`): initialization,
   evaluation on ideals and elements, conductors, algebraic Grossencharacters,
   local components, and discrete logarithms.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `gcharinit`, `gchareval`, `gcharconductor`,
   `gcharalgebraic`, `gcharisalgebraic`, `gcharlocal`, `gcharlog`,
   `gcharduallog`, `gcharidentify`, `gcharnewprec`. *)
signature GCHAR =
sig
  (* Precomputed Grossencharacter group structure for modulus `m` over `Bnf.t`. *)
  type t

  (* Grossencharacter specified by discrete and continuous frequency coordinates. *)
  type chi

  (* `init prec (baseBnf, modl)` initializes the space of Grossencharacters of modulus `modl` at `prec` bits.

     Equivalents: PARI/GP `gcharinit`. *)
  val init : int -> Bnf.t * Ideal.modulus -> t

  (* `newPrec (gc, prec)` recomputes real/complex precision data of `gc` to `prec` bits.

     Equivalents: PARI/GP `gcharnewprec`. *)
  val newPrec : t * int -> t

  (* `eval prec (gc, c, idl)` evaluates Grossencharacter `c` at fractional ideal `idl` coprime to the modulus.

     Equivalents: PARI/GP `gchareval`. *)
  val eval : int -> t * chi * Ideal.t -> ComplexBall.t

  (* `conductor (gc, c)` computes the minimal finite ideal conductor of `c`.

     Equivalents: PARI/GP `gcharconductor`. *)
  val conductor : t * chi -> Ideal.t

  (* `algebraic (gc, infType, finitePart)` constructs an algebraic Grossencharacter (type `A_0`) with prescribed infinity type.

     Equivalents: PARI/GP `gcharalgebraic`. *)
  val algebraic : t * int vector * IntInf.int list -> chi

  (* `isAlgebraic (gc, c)` tests whether `c` is algebraic (type `A_0`) and returns its infinity weights if so.

     Equivalents: PARI/GP `gcharisalgebraic`. *)
  val isAlgebraic : t * chi -> int vector option

  (* `localComponent prec (gc, c, pr, x)` evaluates the local character `c_pr(x)` at prime `pr`.

     Equivalents: PARI/GP `gcharlocal`. *)
  val localComponent : int -> t * chi * Nf.prime_ideal * Nf.elt -> ComplexBall.t

  (* `log prec (gc, idl)` computes the dual basis coordinates of `idl` in the Grossencharacter lattice.

     Equivalents: PARI/GP `gcharlog`. *)
  val log : int -> t * Ideal.t -> RealBall.t vector

  (* `dualLog prec (gc, c)` extracts the character coordinates of `c` in `gc`.

     Equivalents: PARI/GP `gcharduallog`. *)
  val dualLog : int -> t * chi -> RealBall.t vector

  (* `identify prec (gc, c)` identifies a Grossencharacter in canonical generator coordinates.

     Equivalents: PARI/GP `gcharidentify`. *)
  val identify : int -> t * chi -> RealBall.t vector
end
```

#### `lib/math/nf/nf_tables_sig.sml`

```sml
(* Number field enumeration (`nflist` with `nflistdata`/`nftables` readers) and
   cyclotomic Iwasawa invariants (`subcyclohminus`, `subcycloiwasawa`,
   `subcyclopclgp`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `nflist`, `subcyclohminus`, `subcycloiwasawa`,
   `subcyclopclgp`. *)
signature NF_TABLES =
sig
  (* Specification for enumerating number fields of given Galois group and discriminant range (`nflist`). *)
  type list_query = {
    groupName : string,          (* Transitive group name such as `"C3"`, `"S3"`, `"D4"`, `"A4"`, `"S4"`, `"A5"`, `"M11"`. *)
    discMin : IntInf.int,        (* Lower bound on `|d_K|`. *)
    discMax : IntInf.int,        (* Upper bound on `|d_K|`. *)
    onlyReal : bool option,      (* `SOME true` = totally real, `SOME false` = non-totally-real, `NONE` = all. *)
    dataCfg : MathData.config    (* External `nflistdata`/`nftables` directory config. *)
  }

  (* `nfList query` enumerates defining polynomials of all number fields matching `query`.

     Equivalents: PARI/GP `nflist`. *)
  val nfList : list_query -> IntPoly.t list

  (* `subcycloHMinus (n, sub)` computes the relative class number `h^-` of the imaginary subfield of `Q(zeta_n)` fixed by `sub`.

     Equivalents: PARI/GP `subcyclohminus`. *)
  val subcycloHMinus : IntInf.int * AbelianGroup.subgroup -> IntInf.int

  (* `subcycloIwasawa (p, conductor, sub)` computes the Iwasawa invariants `(lambda, mu, nu)` of the cyclotomic `Z_p`-extension of a subcyclotomic field.

     Equivalents: PARI/GP `subcycloiwasawa`. *)
  val subcycloIwasawa : IntInf.int * IntInf.int * AbelianGroup.subgroup -> {lambda : int, mu : int, nu : int}

  (* `subcycloPClGp (p, conductor, sub)` computes the `p`-part of the class group of an abelian subfield of `Q(zeta_conductor)`.

     Equivalents: PARI/GP `subcyclopclgp`. *)
  val subcycloPClGp : IntInf.int * IntInf.int * AbelianGroup.subgroup -> AbelianGroup.t
end
```

### `lib/math/csa` (2 signature files)

#### `lib/math/csa/assoc_alg_sig.sml`

```sml
(* Finite-dimensional associative algebras over `Q`, `F_p`, or a number field
   given by multiplication tables: Wedderburn-Malcev radical and simple
   decomposition, center, subalgebras, quotients, tensor products, group
   algebras, and isomorphism testing.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `algtableinit`, `algadd`, `algsub`, `algneg`, `algmul`,
   `algsqr`, `algpow`, `alginv`, `algdivl`, `algdivr`, `algpoleval`, `algdim`,
   `algchar`, `algcharpoly`, `algnorm`, `algtrace`, `algtomatrix`, `algcenter`,
   `algradical`, `algisassociative`, `algiscommutative`, `algissimple`,
   `algissemisimple`, `algisdivision`, `algisinv`, `algisdivl`, `algisisom`,
   `algsimpledec`, `algcentralproj`, `algsubalg`, `algquotient`, `algtensor`,
   `algprimesubalg`, `alggroup`, `alggroupcenter`, `algrandom`, `alginvol`,
   `algtype`, `algmultable`. *)
signature ASSOC_ALG =
sig
  (* ---- Types ---- *)

  (* Finite-dimensional associative algebra over `Q` or `F_p` specified by left-multiplication matrices `[M_1, ..., M_d]`. *)
  type t

  (* Element represented as a coordinate vector in the algebra's basis. *)
  eqtype elt

  (* Algebra representation kind matching PARI `algtype`. *)
  datatype alg_kind = TableAlg | CyclicAlg | QuatAlg

  (* ---- Construction and inspection ---- *)

  (* `tableInit (mulTables, primeOpt)` builds an associative algebra from left-multiplication matrices over `Q` (`NONE`) or `F_p` (`SOME p`).

     Equivalents: PARI/GP `algtableinit`. *)
  val tableInit : RatMat.t vector * IntInf.int option -> t

  (* `groupAlg (group, primeOpt)` builds the group algebra `K[G]` of finite permutation group `group`.

     Equivalents: PARI/GP `alggroup`. *)
  val groupAlg : Perm.t list * IntInf.int option -> t

  (* `groupCenter (group, primeOpt)` builds the center `Z(K[G])` of the group algebra `K[G]`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val groupCenter : Perm.t list * IntInf.int option -> t

  (* `dim al` returns the dimension `d` of `al` over its base field.

     Equivalents: PARI/GP `algdim`. *)
  val dim : t -> int

  (* `char al` returns the characteristic `p` (`0` for `Q`).

     Equivalents: PARI/GP `algchar`. *)
  val char : t -> IntInf.int

  (* `algType al` returns the representation kind of `al`.

     Equivalents: PARI/GP `algtype`. *)
  val algType : t -> alg_kind

  (* `mulTable al` returns the left-multiplication matrices `[M_1, ..., M_d]`.

     Equivalents: PARI/GP `algmultable`. *)
  val mulTable : t -> RatMat.t vector

  (* ---- Element arithmetic and linear representation ---- *)

  (* `fromCoords cs` builds an algebra element from basis coordinates. *)
  val fromCoords : Rational.t vector -> elt

  (* `toCoords x` returns basis coordinates of `x`. *)
  val toCoords : elt -> Rational.t vector

  (* `add (al, x, y)` computes `x + y`.

     Equivalents: PARI/GP `algadd`. *)
  val add : t * elt * elt -> elt

  (* `sub (al, x, y)` computes `x - y`.

     Equivalents: PARI/GP `algsub`. *)
  val sub : t * elt * elt -> elt

  (* `neg (al, x)` computes `-x`.

     Equivalents: PARI/GP `algneg`. *)
  val neg : t * elt -> elt

  (* `mul (al, x, y)` computes `x * y`.

     Equivalents: PARI/GP `algmul`. *)
  val mul : t * elt * elt -> elt

  (* `sqr (al, x)` computes `x^2`.

     Equivalents: PARI/GP `algsqr`. *)
  val sqr : t * elt -> elt

  (* `pow (al, x, n)` computes `x^n` for signed integer `n`.

     Equivalents: PARI/GP `algpow`. *)
  val pow : t * elt * IntInf.int -> elt

  (* `isInv (al, x)` returns `SOME (x^-1)` if `x` is invertible, else `NONE`.

     Equivalents: PARI/GP `algisinv`, `alginv`. *)
  val isInv : t * elt -> elt option

  (* `isDivL (al, x, y)` returns `SOME z` with `x * z = y`, or `NONE` if no left quotient exists.

     Equivalents: PARI/GP `algisdivl`, `algdivl`. *)
  val isDivL : t * elt * elt -> elt option

  (* `divR (al, x, y)` returns `SOME z` with `z * y = x`, or `NONE`.

     Equivalents: PARI/GP `algdivr`. *)
  val divR : t * elt * elt -> elt option

  (* `polEval (al, poly, x)` evaluates scalar polynomial `poly(x)` in `al`.

     Equivalents: PARI/GP `algpoleval`. *)
  val polEval : t * RatPoly.t * elt -> elt

  (* `toMatrix (al, x, rightMul)` returns the matrix of left (or right when `rightMul = true`) multiplication by `x`.

     Equivalents: PARI/GP `algtomatrix`. *)
  val toMatrix : t * elt * bool -> RatMat.t

  (* `charPoly (al, x)` returns the reduced/regular characteristic polynomial of `x`.

     Equivalents: PARI/GP `algcharpoly`. *)
  val charPoly : t * elt -> RatPoly.t

  (* `norm (al, x)` returns the norm `det(L_x)` of `x`.

     Equivalents: PARI/GP `algnorm`. *)
  val norm : t * elt -> Rational.t

  (* `trace (al, x)` returns the trace `Tr(L_x)` of `x`.

     Equivalents: PARI/GP `algtrace`. *)
  val trace : t * elt -> Rational.t

  (* `invol (al, x)` applies the canonical involution to `x`.

     Equivalents: PARI/GP `alginvol`. *)
  val invol : t * elt -> elt

  (* `random (rng, al, bound)` draws a random element of `al` with bounded coefficients.

     Equivalents: PARI/GP `algrandom`. *)
  val random : Random.gen * t * IntInf.int -> elt * Random.gen

  (* ---- Structural predicates, Wedderburn decomposition, and algebra constructions ---- *)

  (* `isAssociative (mulTables, primeOpt)` checks whether multiplication tables define an associative algebra.

     Equivalents: PARI/GP `algisassociative`. *)
  val isAssociative : RatMat.t vector * IntInf.int option -> bool

  (* `isCommutative al` checks whether `al` is commutative.

     Equivalents: PARI/GP `algiscommutative`. *)
  val isCommutative : t -> bool

  (* `isSimple al` checks whether `al` is a simple algebra.

     Equivalents: PARI/GP `algissimple`. *)
  val isSimple : t -> bool

  (* `isSemisimple al` checks whether the Jacobson radical of `al` is zero.

     Equivalents: PARI/GP `algissemisimple`. *)
  val isSemisimple : t -> bool

  (* `isDivision al` checks whether `al` is a division algebra.

     Equivalents: PARI/GP `algisdivision`. *)
  val isDivision : t -> bool

  (* `radical al` returns a basis matrix of the Jacobson radical `rad(al)`.

     Equivalents: PARI/GP `algradical`. *)
  val radical : t -> RatMat.t

  (* `center al` returns `(centerAlg, inclusionMat)` for the center `Z(al)`.

     Equivalents: PARI/GP `algcenter`. *)
  val center : t -> t * RatMat.t

  (* `simpleDec al` computes `(radicalBasis, [(simpleFactor, projMat)])` via Wedderburn-Malcev decomposition.

     Equivalents: PARI/GP `algsimpledec`. *)
  val simpleDec : t -> RatMat.t * (t * RatMat.t) list

  (* `centralProj (al, idempotents)` decomposes `al` along central orthogonal idempotents.

     Equivalents: PARI/GP `algcentralproj`. *)
  val centralProj : t * elt list -> (t * RatMat.t) list

  (* `subAlg (al, basisMat)` constructs the subalgebra generated by the columns of `basisMat`.

     Equivalents: PARI/GP `algsubalg`. *)
  val subAlg : t * RatMat.t -> t * RatMat.t

  (* `quotient (al, idealBasis)` constructs the quotient algebra `al / I`.

     Equivalents: PARI/GP `algquotient`. *)
  val quotient : t * RatMat.t -> t * RatMat.t

  (* `tensor (al1, al2)` constructs the tensor product algebra `al1 (x) al2`.

     Equivalents: PARI/GP `algtensor`. *)
  val tensor : t * t -> t

  (* `primeSubAlg al` computes the prime subalgebra (over `F_p` or `Q`) of `al`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val primeSubAlg : t -> t * RatMat.t

  (* `isIsom (al1, al2)` returns `SOME isoMat` if `al1` and `al2` are isomorphic algebras, else `NONE`.

     Equivalents: PARI/GP `algisisom`. *)
  val isIsom : t * t -> RatMat.t option

  (* `ringCtx al` exposes `al` as a first-class (possibly non-commutative) `RingCtx.ring_ctx`. *)
  val ringCtx : t -> elt RingCtx.ring_ctx
end
```

#### `lib/math/csa/cs_alg_sig.sml`

```sml
(* Central simple, cyclic, and quaternion algebras over number fields:
   Hasse invariants, Schur index, ramified places, splitting and Skolem-Noether
   isomorphisms, Eichler orders, residue reductions (`algmodpr`), and full
   order/lattice arithmetic (`alglat*`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `alginit`, `algdegree`, `algdisc`, `algaut`, `algb`,
   `algbasis`, `alginvbasis`, `algrelmultable`, `algalgtobasis`,
   `algbasistoalg`, `algeltfromnf`, `algisquatalg`, `algquattobasis`,
   `algbasistoquat`, `alghasse`, `alghassef`, `alghassei`, `algindex`,
   `algisramified`, `algramifiedplaces`, `algissplit`, `algsplit`,
   `algsplittingdata`, `algsplittingfield`, `algskolemnoether`,
   `algeichlerbasis`, `algmakeintegral`, `algnewprec`, `algmodprinit`,
   `algmodpr`, `algmodprlift`, `alglatadd`, `alglatcontains`, `alglatelement`,
   `alglathnf`, `alglatindex`, `alglatinter`, `alglatlefttransporter`,
   `alglatrighttransporter`, `alglatmul`, `alglatsubset`; Magma `AlgAss`,
   `AlgQuat`. *)
signature CS_ALG =
sig
  (* ---- Types ---- *)

  (* Central simple / cyclic / quaternion algebra `A` over a center number field `K` with a maximal order `O_A`. *)
  type t

  (* Element in algebraic (cyclic) or `Z`-basis coordinates of `O_A`. *)
  eqtype elt

  (* Full `Z`-lattice (or fractional order/ideal) inside `A` stored in HNF. *)
  eqtype lattice

  (* Residue algebra reduction `O_A / pr * O_A` (`algmodprinit`). *)
  type modpr

  (* Place of center field `K` (finite prime ideal or 0-based real embedding index). *)
  datatype place = FinitePlace of Nf.prime_ideal | RealPlace of int

  (* ---- Initialization (cyclic, quaternion, and Hasse-invariant) ---- *)

  (* `initCyclic {center, relPoly, aut, b, maxOrder}` constructs cyclic algebra `(L/K, aut, b)`.

     Equivalents: PARI/GP `alginit(nf, [P, aut, b])`. *)
  val initCyclic : {center : Nf.t, relPoly : Nf.elt PolyCtx.poly, aut : Nf.elt PolyCtx.poly, b : Nf.elt, maxOrder : bool} -> t

  (* `initQuaternion {center, a, b, maxOrder}` constructs quaternion algebra `(a, b)_K`.

     Equivalents: PARI/GP `alginit(nf, [a, b])`. *)
  val initQuaternion : {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} -> t

  (* `initFromHasse {center, degree, finiteHasse, realHasse, maxOrder}` constructs a CSA over `center` with prescribed local Hasse invariants.

     Equivalents: PARI/GP `alginit(nf, [d, hf, hi])`. *)
  val initFromHasse : {center : Nf.t, degree : int, finiteHasse : (Nf.prime_ideal * int) list, realHasse : int vector, maxOrder : bool} -> t

  (* `newPrec (a, prec)` increases numerical precision of the underlying center/splitting fields of `a`.

     Equivalents: PARI/GP `algnewprec`. *)
  val newPrec : t * int -> t

  (* ---- Structure invariants, bases, and conversions ---- *)

  (* `centerNf a` returns the center number field `K`. *)
  val centerNf : t -> Nf.t

  (* `degree a` returns the degree `d` (`dim_K A = d^2`).

     Equivalents: PARI/GP `algdegree`. *)
  val degree : t -> int

  (* `disc a` returns the discriminant of the maximal order `O_A`.

     Equivalents: PARI/GP `algdisc`. *)
  val disc : t -> IntInf.int

  (* `aut a` returns the cyclic Galois automorphism `sigma` of `L/K`.

     Equivalents: PARI/GP `algaut`. *)
  val aut : t -> Nf.elt PolyCtx.poly

  (* `bElem a` returns the cyclic parameter `b in K^*`.

     Equivalents: PARI/GP `algb`. *)
  val bElem : t -> Nf.elt

  (* `basis a` returns the `Z`-basis matrix of the maximal order `O_A`.

     Equivalents: PARI/GP `algbasis`. *)
  val basis : t -> RatMat.t

  (* `invBasis a` returns the inverse of `basis a`.

     Equivalents: PARI/GP `alginvbasis`. *)
  val invBasis : t -> RatMat.t

  (* `relMulTable a` returns the relative multiplication table of `A` over its center `K`.

     Equivalents: PARI/GP `algrelmultable`. *)
  val relMulTable : t -> Nf.elt vector vector vector

  (* `algToBasis (a, x)` converts cyclic/algebraic element `x` into `O_A` basis coordinates.

     Equivalents: PARI/GP `algalgtobasis`. *)
  val algToBasis : t * elt -> Rational.t vector

  (* `basisToAlg (a, coords)` converts `O_A` basis coordinates back to algebraic form.

     Equivalents: PARI/GP `algbasistoalg`. *)
  val basisToAlg : t * Rational.t vector -> elt

  (* `eltFromNf (a, x)` embeds a center-field element `x in K` into `A`.

     Equivalents: PARI/GP `algeltfromnf`. *)
  val eltFromNf : t * Nf.elt -> elt

  (* `isQuatAlg a` returns `SOME (x, y)` if `a` is isomorphic to quaternion algebra `(x, y)_K`, else `NONE`.

     Equivalents: PARI/GP `algisquatalg`. *)
  val isQuatAlg : t -> (Nf.elt * Nf.elt) option

  (* `quatToBasis (a, qCoords)` converts quaternion `(1, i, j, k)` coordinates to `O_A` basis.

     Equivalents: PARI/GP `algquattobasis`. *)
  val quatToBasis : t * Nf.elt vector -> Rational.t vector

  (* `basisToQuat (a, coords)` converts `O_A` basis coordinates to quaternion `(1, i, j, k)` coordinates.

     Equivalents: PARI/GP `algbasistoquat`. *)
  val basisToQuat : t * Rational.t vector -> Nf.elt vector

  (* `makeIntegral (mulTables, maxOrder)` constructs an integral multiplication table representation.

     Equivalents: PARI/GP `algmakeintegral`. *)
  val makeIntegral : RatMat.t vector * bool -> IntMat.t vector * IntInf.int

  (* ---- Hasse invariants, splitting, Skolem-Noether, Eichler orders, and `modpr` ---- *)

  (* `hasse (a, pl)` computes the local Hasse invariant `inv_pl(A) in Q/Z` at place `pl`.

     Equivalents: PARI/GP `alghasse`. *)
  val hasse : t * place -> Rational.t

  (* `hasseFinite a` returns all non-trivial finite-place Hasse invariants `[(pr, h_pr)]`.

     Equivalents: PARI/GP `alghassef`. *)
  val hasseFinite : t -> (Nf.prime_ideal * Rational.t) list

  (* `hasseInf a` returns the Hasse invariants at all real embeddings of `K`.

     Equivalents: PARI/GP `alghassei`. *)
  val hasseInf : t -> Rational.t vector

  (* `index (a, plOpt)` returns the global Schur index (when `NONE`) or local index at `pl` (when `SOME pl`).

     Equivalents: PARI/GP `algindex`. *)
  val index : t * place option -> int

  (* `isRamified (a, pl)` returns `true` iff `A` is ramified at `pl`.

     Equivalents: PARI/GP `algisramified`. *)
  val isRamified : t * place -> bool

  (* `ramifiedPlaces a` lists all finite and infinite places where `A` ramifies.

     Equivalents: PARI/GP `algramifiedplaces`. *)
  val ramifiedPlaces : t -> place list

  (* `isSplit a` returns `true` iff `A ~= M_d(K)` is globally split.

     Equivalents: PARI/GP `algissplit`. *)
  val isSplit : t -> bool

  (* `split a` computes an explicit isomorphism `A -> M_d(K)` when `A` is split, or `NONE`.

     Equivalents: PARI/GP `algsplit`. *)
  val split : t -> (elt -> Nf.elt vector vector) option

  (* `splittingData a` returns the cyclic splitting extension data `(L, sigma, b)`.

     Equivalents: PARI/GP `algsplittingdata`. *)
  val splittingData : t -> Rnf.t * Nf.elt PolyCtx.poly * Nf.elt

  (* `splittingField a` returns the cyclic splitting field `L` of `A`.

     Equivalents: PARI/GP `algsplittingfield`. *)
  val splittingField : t -> Rnf.t

  (* `skolemNoether (a, subAlgEmbed)` finds an invertible `u in A^*` realizing an automorphism/embedding by conjugation `x |-> u*x*u^-1`.

     Equivalents: PARI/GP `algskolemnoether`. *)
  val skolemNoether : t * (elt -> elt) -> elt

  (* `eichlerBasis (a, levelIdeal)` computes a basis of an Eichler order of level `levelIdeal` inside `O_A`.

     Equivalents: PARI/GP `algeichlerbasis`. *)
  val eichlerBasis : t * Ideal.t -> lattice

  (* `modPrInit (a, pr)` initializes the residue matrix algebra `O_A / pr * O_A ~= M_d(F_q)` at unramified `pr`.

     Equivalents: PARI/GP `algmodprinit`. *)
  val modPrInit : t * Nf.prime_ideal -> modpr

  (* `modPr (a, x, mp)` reduces an integral element `x in O_A` into `M_d(F_q)`.

     Equivalents: PARI/GP `algmodpr`. *)
  val modPr : t * elt * modpr -> FiniteField.elt vector vector

  (* `modPrLift (a, m, mp)` lifts a matrix in `M_d(F_q)` back to `O_A`.

     Equivalents: PARI/GP `algmodprlift`. *)
  val modPrLift : t * FiniteField.elt vector vector * modpr -> elt

  (* ---- Lattice and order arithmetic (`alglat*`) ---- *)

  (* `latHnf (a, mat)` constructs a canonical HNF `Z`-lattice in `A` from column generators.

     Equivalents: PARI/GP `alglathnf`. *)
  val latHnf : t * RatMat.t -> lattice

  (* `latAdd (a, l1, l2)` returns the sum lattice `l1 + l2`.

     Equivalents: PARI/GP `alglatadd`. *)
  val latAdd : t * lattice * lattice -> lattice

  (* `latInter (a, l1, l2)` returns the intersection lattice `l1 cap l2`.

     Equivalents: PARI/GP `alglatinter`. *)
  val latInter : t * lattice * lattice -> lattice

  (* `latMul (a, l1, l2)` returns the product lattice `l1 * l2`.

     Equivalents: PARI/GP `alglatmul`. *)
  val latMul : t * lattice * lattice -> lattice

  (* `latContains (a, l, x)` tests membership `x in l`, returning `SOME coords` if so.

     Equivalents: PARI/GP `alglatcontains`. *)
  val latContains : t * lattice * elt -> IntInf.int vector option

  (* `latElement (a, l, coords)` reconstructs the element of `l` from integer lattice coordinates.

     Equivalents: PARI/GP `alglatelement`. *)
  val latElement : t * lattice * IntInf.int vector -> elt

  (* `latIndex (a, l1, l2)` computes the generalized index `[l1 : l2] in Q_{>0}`.

     Equivalents: PARI/GP `alglatindex`. *)
  val latIndex : t * lattice * lattice -> Rational.t

  (* `latSubset (a, l1, l2)` returns `SOME index` if `l1 <= l2`, else `NONE`.

     Equivalents: PARI/GP `alglatsubset`. *)
  val latSubset : t * lattice * lattice -> IntInf.int option

  (* `latLeftTransporter (a, l1, l2)` computes `{x in A : x * l2 <= l1}` (left order when `l1 = l2`).

     Equivalents: PARI/GP `alglatlefttransporter`. *)
  val latLeftTransporter : t * lattice * lattice -> lattice

  (* `latRightTransporter (a, l1, l2)` computes `{x in A : l2 * x <= l1}` (right order when `l1 = l2`).

     Equivalents: PARI/GP `alglatrighttransporter`. *)
  val latRightTransporter : t * lattice * lattice -> lattice
end
```

### `lib/math/curve` (3 signature files)

#### `lib/math/curve/ell_sig.sml`

```sml
(* Elliptic curves over `Q`, number fields `K`, `R`, `C`, `Q_p`, and finite
   fields `F_q`: Weierstrass models, group law, torsion, pairings, Velu
   isogenies, Tate local/global reduction, SEA point counting, complex periods
   and Weierstrass functions, Neron-Tate heights, analytic rank/BSD/Heegner
   points, 2-descent Mordell-Weil rank, and p-adic Frobenius/heights.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `ellinit`, `ellfromj`, `ellfromeqn`, `ellchangecurve`,
   `ellchangepoint`, `ellchangepointinv`, `ellchangecompose`,
   `ellchangeinvert`, `ellisoncurve`, `ellordinate`, `elladd`, `ellsub`,
   `ellneg`, `ellmul`, `ellpow`, `elldivpol`, `ellxn`, `ellisdivisible`,
   `ellnonsingularmultiple`, `elltors`, `ellorder`, `elllog`, `ellweilpairing`,
   `elltatepairing`, `ellisogeny`, `ellisogenyapply`, `ellisomat`, `ellisotree`,
   `ellisisom`, `elliscm`, `ellissupersingular`, `ellsupersingularj`,
   `elllocalred`, `ellglobalred`, `ellminimalmodel`, `ellminimaldisc`,
   `ellintegralmodel`, `ellminimaltwist`, `elltamagawa`, `ellrootno`,
   `elltwist`, `ellap`, `ellak`, `ellan`, `ellcard`, `ellsea`, `ellgroup`,
   `ellcharpoly`, `elltrace`, `ellmodulareqn`, `ellperiods`, `elleta`,
   `elleisnum`, `ellwp`, `ellzeta`, `ellsigma`, `ellj`, `ellpointtoz`,
   `ellztopoint`, `elltaniyama`, `ellformal*`, `ellheight`, `ellheightmatrix`,
   `ellbil`, `ellL1`, `ellanalyticrank`, `ellbsd`, `elllseries`,
   `ellmoddegree`, `ellmaninconstant`, `ellheegner`, `ellheegnertwist`,
   `ellrankinit`, `ellrank`, `ell2cover`, `ellgenerators`, `ellsaturation`,
   `ellratpoints`, `ellpadicfrobenius`, `ellpadiclog`, `ellpadics2`,
   `ellpadicheight`, `ellpadicheightmatrix`, `ellpadicregulator`; FLINT
   `acb_elliptic.h`; SageMath `EllipticCurve`. *)
signature ELL =
sig
  (* ---- Types ---- *)

  (* General Weierstrass coefficients `[a1, a2, a3, a4, a6]` over coefficient type `'a`. *)
  type 'a weierstrass = {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}

  (* Affine or projective point on an elliptic curve over `'a`. *)
  datatype 'a point = Inf | Affine of 'a * 'a

  (* Admissible Weierstrass coordinate change `[u, r, s, t]`. *)
  type 'a change = {u : 'a, r : 'a, s : 'a, t : 'a}

  (* Precomputed elliptic curve over `Q` (with invariants `b2..b8`, `c4`, `c6`, `disc`, `j`). *)
  type curve_q

  (* Precomputed elliptic curve over a number field `K`. *)
  type curve_nf

  (* Precomputed elliptic curve over a finite field `F_q`. *)
  type curve_ff

  (* Precomputed elliptic curve over `C` (with periods and quasi-periods). *)
  type curve_c

  (* Precomputed elliptic curve over `Q_p` (with Tate parameterization when multiplicative). *)
  type curve_padic

  (* Precomputed 2-descent rank structure (`ellrankinit`). *)
  type rank_ctx

  (* Tate local reduction data at a prime `p` (`elllocalred`). *)
  type local_red = {
    condExp : int,             (* Exponent `f_p` of `p` in conductor `N`. *)
    kodairaCode : string,      (* Kodaira fiber type (`I0`, `In`, `II`, `III`, `IV`, `I*n`, `IV*`, `III*`, `II*`). *)
    change : Rational.t change,
    tamagawa : int             (* Local Tamagawa number `c_p`. *)
  }

  (* Global minimal reduction data over `Q` (`ellglobalred`). *)
  type global_red = {
    conductor : IntInf.int,
    change : Rational.t change,
    tamagawaProd : IntInf.int,
    localReds : (IntInf.int * local_red) list
  }

  (* Isogeny map `(numX, denX, numY, denY)` of degree `d`. *)
  type 'a isogeny_map = {
    degree : int,
    target : 'a weierstrass,
    mapX : 'a RatFunc.rfrac,
    mapY : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly
  }

  (* Mordell-Weil rank result with explicit proof status. *)
  type rank_result = {
    lower : int,
    upper : int,
    sha2Rank : int,
    generators : Rational.t point list,
    proven : bool
  }

  (* ---- Generic curve arithmetic over any `FieldCtx` ---- *)

  (* `invariantsCtx ctx w` computes `(b2, b4, b6, b8, c4, c6, disc, j)` for Weierstrass model `w`.

     Equivalents: PARI/GP `.b2`, `.b4`, `.b6`, `.b8`, `.c4`, `.c6`, `.disc`, `.j`. *)
  val invariantsCtx : 'a RingCtx.field_ctx -> 'a weierstrass -> {
    b2 : 'a, b4 : 'a, b6 : 'a, b8 : 'a, c4 : 'a, c6 : 'a, disc : 'a, j : 'a
  }

  (* `fromJCtx ctx j` constructs a Weierstrass model over `ctx` with j-invariant `j`.

     Equivalents: PARI/GP `ellfromj`. *)
  val fromJCtx : 'a RingCtx.field_ctx -> 'a -> 'a weierstrass

  (* `isOnCurveCtx ctx (w, p)` tests whether point `p` lies on `w`.

     Equivalents: PARI/GP `ellisoncurve`. *)
  val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> bool

  (* `addCtx ctx (w, p, q)` computes `p + q` in the chord-and-tangent group law.

     Equivalents: PARI/GP `elladd`. *)
  val addCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `negCtx ctx (w, p)` computes `-p`.

     Equivalents: PARI/GP `ellneg`. *)
  val negCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point -> 'a point

  (* `subCtx ctx (w, p, q)` computes `p - q`.

     Equivalents: PARI/GP `ellsub`. *)
  val subCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point -> 'a point

  (* `mulCtx ctx (w, p, n)` computes `[n]p` by double-and-add (`n in Z`).

     Equivalents: PARI/GP `ellmul`, `ellpow`. *)
  val mulCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * IntInf.int -> 'a point

  (* `changeCurveCtx ctx (w, ch)` transforms Weierstrass model `w` by `ch = [u, r, s, t]`.

     Equivalents: PARI/GP `ellchangecurve`. *)
  val changeCurveCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a change -> 'a weierstrass

  (* `changePointCtx ctx (p, ch)` transforms point `p` under `ch`.

     Equivalents: PARI/GP `ellchangepoint`. *)
  val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changePointInvCtx ctx (p, ch)` applies the inverse coordinate change to `p`.

     Equivalents: PARI/GP `ellchangepointinv`. *)
  val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changeComposeCtx ctx (c1, c2)` composes two coordinate changes.

     Equivalents: PARI/GP `ellchangecompose`. *)
  val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `changeInvertCtx ctx c` inverts coordinate change `c`.

     Equivalents: PARI/GP `ellchangeinvert`. *)
  val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* `divPolCtx ctx (w, n)` computes the `n`-th division polynomial `psi_n(x)` over `ctx`.

     Equivalents: PARI/GP `elldivpol`. *)
  val divPolCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly

  (* `xnCtx ctx (w, n)` returns `(phi_n(x), psi_n^2(x))` giving the x-coordinate of `[n]P`.

     Equivalents: PARI/GP `ellxn`. *)
  val xnCtx : 'a RingCtx.field_ctx -> 'a weierstrass * int -> 'a PolyCtx.poly * 'a PolyCtx.poly

  (* `isogenyCtx ctx (w, kernelPoly)` computes the Velu isogeny with kernel polynomial `kernelPoly`.

     Equivalents: PARI/GP `ellisogeny`. *)
  val isogenyCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a PolyCtx.poly -> 'a isogeny_map

  (* `isogenyApplyCtx ctx (iso, p)` evaluates isogeny `iso` at point `p`.

     Equivalents: PARI/GP `ellisogenyapply`. *)
  val isogenyApplyCtx : 'a RingCtx.field_ctx -> 'a isogeny_map * 'a point -> 'a point

  (* `weilPairingCtx ctx (w, p, q, m)` computes the Weil pairing `e_m(p, q)` for `m`-torsion points `p, q`.

     Equivalents: PARI/GP `ellweilpairing`. *)
  val weilPairingCtx : 'a RingCtx.field_ctx -> 'a weierstrass * 'a point * 'a point * IntInf.int -> 'a

  (* ---- Elliptic curves over `Q` ---- *)

  (* `initQ {model, prec}` initializes an elliptic curve over `Q` (with real/complex periods to `prec` bits).

     Raises: `MathError.Error` with `Singular` if discriminant is zero.

     Equivalents: PARI/GP `ellinit`. *)
  val initQ : {model : Rational.t weierstrass, prec : int} -> curve_q

  (* `fromEqn (cubicCoeffs, basePointOpt)` converts a genus-1 cubic or quartic plane equation to a Weierstrass model.

     Equivalents: PARI/GP `ellfromeqn`. *)
  val fromEqn : Rational.t vector * (Rational.t * Rational.t) option -> Rational.t weierstrass

  (* `modelQ e` returns the Weierstrass coefficients `[a1, a2, a3, a4, a6]`.

     Equivalents: PARI/GP `.a1`, `.a2`, `.a3`, `.a4`, `.a6`. *)
  val modelQ : curve_q -> Rational.t weierstrass

  (* `ordinateQ (e, x)` returns all rational `y` with `(x, y)` on `e`.

     Equivalents: PARI/GP `ellordinate`. *)
  val ordinateQ : curve_q * Rational.t -> Rational.t list

  (* `localRed (e, p)` runs Tate's algorithm at rational prime `p`.

     Equivalents: PARI/GP `elllocalred`. *)
  val localRed : curve_q * IntInf.int -> local_red

  (* `globalRed e` computes the conductor, minimal-model transform, and Tamagawa numbers of `e / Q`.

     Equivalents: PARI/GP `ellglobalred`. *)
  val globalRed : curve_q -> global_red

  (* `minimalModel e` returns `(minCurve, change)` for the global minimal Weierstrass model of `e`.

     Equivalents: PARI/GP `ellminimalmodel`. *)
  val minimalModel : curve_q -> curve_q * Rational.t change

  (* `minimalDisc e` returns the minimal discriminant `Delta_min` of `e / Q`.

     Equivalents: PARI/GP `ellminimaldisc`. *)
  val minimalDisc : curve_q -> IntInf.int

  (* `integralModel e` returns `(intCurve, change)` with integer Weierstrass coefficients.

     Equivalents: PARI/GP `ellintegralmodel`. *)
  val integralModel : curve_q -> curve_q * Rational.t change

  (* `minimalTwist e` returns the fundamental discriminant `D` of the quadratic twist of minimal conductor.

     Equivalents: PARI/GP `ellminimaltwist`. *)
  val minimalTwist : curve_q -> IntInf.int

  (* `tamagawa (e, pOpt)` returns local Tamagawa number `c_p` (`SOME p`) or global product (`NONE`).

     Equivalents: PARI/GP `elltamagawa`. *)
  val tamagawa : curve_q * IntInf.int option -> IntInf.int

  (* `rootNo (e, pOpt)` returns the local (`SOME p`) or global (`NONE`) root number in `{~1, 1}`.

     Equivalents: PARI/GP `ellrootno`. *)
  val rootNo : curve_q * IntInf.int option -> int

  (* `twist (e, disc)` returns the quadratic twist of `e` by discriminant `disc`.

     Equivalents: PARI/GP `elltwist`. *)
  val twist : curve_q * IntInf.int -> curve_q

  (* `torsQ e` computes the rational torsion subgroup `E(Q)_tors` (Mazur's theorem).

     Equivalents: PARI/GP `elltors`. *)
  val torsQ : curve_q -> {group : AbelianGroup.t, gens : Rational.t point list}

  (* `orderQ (e, p)` returns `SOME m` if `p` is a torsion point of order `m`, or `NONE` if infinite order.

     Equivalents: PARI/GP `ellorder`. *)
  val orderQ : curve_q * Rational.t point -> int option

  (* `isDivisible (e, p, n)` returns `SOME q` with `[n]q = p` over `Q`, or `NONE`.

     Equivalents: PARI/GP `ellisdivisible`. *)
  val isDivisible : curve_q * Rational.t point * int -> Rational.t point option

  (* `nonSingularMultiple (e, p, pPrime)` returns the smallest `m >= 1` such that `[m]p` reduces to a nonsingular point mod `pPrime`.

     Equivalents: PARI/GP `ellnonsingularmultiple`. *)
  val nonSingularMultiple : curve_q * Rational.t point * IntInf.int -> int

  (* `isIsomQ (e1, e2)` returns `SOME ch` if `e1 ~= e2` over `Q`, else `NONE`.

     Equivalents: PARI/GP `ellisisom`. *)
  val isIsomQ : curve_q * curve_q -> Rational.t change option

  (* `isCmQ e` returns `SOME D` (CM order discriminant `< 0`) if `e` has complex multiplication, else `NONE`.

     Equivalents: PARI/GP `elliscm`. *)
  val isCmQ : curve_q -> IntInf.int option

  (* `isomatQ e` computes the complete `Q`-isogeny class of `e`, isogeny degree matrix, and maps.

     Equivalents: PARI/GP `ellisomat`. *)
  val isomatQ : curve_q -> {curves : curve_q list, degrees : IntMat.t}

  (* `isotreeQ e` returns the isogeny graph/tree of `e`.

     Equivalents: PARI/GP `ellisotree`. *)
  val isotreeQ : curve_q -> {curves : curve_q list, edges : (int * int * int) list}

  (* ---- Finite fields `F_q`, `ellap`, `ellsea`, Tate pairing ---- *)

  (* `initFf (f, w)` initializes an elliptic curve over finite field `f`.

     Equivalents: PARI/GP `ellinit(E, ffgen)`. *)
  val initFf : FiniteField.field * FiniteField.elt weierstrass -> curve_ff

  (* `cardFf (dataCfg, e)` computes `#E(F_q)` via Baby-Step Giant-Step / Schoof-Elkies-Atkin (`seadata`).

     Equivalents: PARI/GP `ellcard`, `ellsea`. *)
  val cardFf : MathData.config * curve_ff -> IntInf.int

  (* `traceFf (dataCfg, e)` returns the Frobenius trace `a_q = q + 1 - #E(F_q)`.

     Equivalents: PARI/GP `elltrace`. *)
  val traceFf : MathData.config * curve_ff -> IntInf.int

  (* `charPolyFf (dataCfg, e)` returns the Frobenius characteristic polynomial `x^2 - a_q * x + q`.

     Equivalents: PARI/GP `ellcharpoly`. *)
  val charPolyFf : MathData.config * curve_ff -> IntPoly.t

  (* `groupFf (dataCfg, e)` computes the finite abelian group structure and generators of `E(F_q)`.

     Equivalents: PARI/GP `ellgroup`. *)
  val groupFf : MathData.config * curve_ff -> {group : AbelianGroup.t, gens : FiniteField.elt point list}

  (* `logFf (dataCfg, e, p, base, orderOpt)` computes the discrete logarithm `k` with `[k]base = p` in `E(F_q)`.

     Equivalents: PARI/GP `elllog`. *)
  val logFf : MathData.config * curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int option -> IntInf.int option

  (* `tatePairingFf (e, p, q, m)` computes the reduced Tate pairing `t_m(p, q)` in `F_q^*`.

     Equivalents: PARI/GP `elltatepairing`. *)
  val tatePairingFf : curve_ff * FiniteField.elt point * FiniteField.elt point * IntInf.int -> FiniteField.elt

  (* `isSupersingularFf e` tests whether `e / F_q` is supersingular.

     Equivalents: PARI/GP `ellissupersingular`. *)
  val isSupersingularFf : curve_ff -> bool

  (* `supersingularJ p` returns a supersingular j-invariant in `F_{p^2}` for prime `p`.

     Equivalents: PARI/GP `ellsupersingularj`. *)
  val supersingularJ : IntInf.int -> FiniteField.field * FiniteField.elt

  (* `ap (e, p)` computes the Frobenius trace `a_p` of `e / Q` at prime `p`.

     Equivalents: PARI/GP `ellap`. *)
  val ap : curve_q * IntInf.int -> IntInf.int

  (* `ak (e, n)` computes the `n`-th L-series coefficient `a_n` of `e / Q`.

     Equivalents: PARI/GP `ellak`. *)
  val ak : curve_q * IntInf.int -> IntInf.int

  (* `an (e, maxN)` returns `[a_1, ..., a_maxN]` for `e / Q`.

     Equivalents: PARI/GP `ellan`. *)
  val an : curve_q * int -> IntInf.int vector

  (* `modularEqn (dataCfg, level)` returns the classical modular polynomial `Phi_level(x, y)` for SEA.

     Equivalents: PARI/GP `ellmodulareqn`. *)
  val modularEqn : MathData.config * int -> IntPoly.t vector

  (* ---- Number-field curves `E / K` ---- *)

  (* `initNf (k, w)` initializes an elliptic curve over number field `k`. *)
  val initNf : Nf.t * Nf.elt weierstrass -> curve_nf

  (* `torsNf e` computes the torsion subgroup `E(K)_tors` over number field `K`. *)
  val torsNf : curve_nf -> {group : AbelianGroup.t, gens : Nf.elt point list}

  (* `localRedNf (e, pr)` runs Tate's algorithm at prime ideal `pr` of `O_K`. *)
  val localRedNf : curve_nf * Nf.prime_ideal -> {condExp : int, kodairaCode : string, tamagawa : int}

  (* `globalRedNf (b, e)` computes conductor ideal and global reduction over `Bnf.t`. *)
  val globalRedNf : Bnf.t * curve_nf -> {conductor : Ideal.t, tamagawaProd : IntInf.int}

  (* ---- Complex elliptic curves, periods, Weierstrass, and formal groups ---- *)

  (* `initC prec w` initializes a complex elliptic curve with periods `(omega1, omega2)` at `prec` bits. *)
  val initC : int -> ComplexBall.t weierstrass -> curve_c

  (* `periods prec e` computes the fundamental period lattice `(omega1, omega2)` and area.

     Equivalents: PARI/GP `ellperiods`, `.omega`, `.area`. *)
  val periods : int -> curve_c -> {omega1 : ComplexBall.t, omega2 : ComplexBall.t, area : RealBall.t}

  (* `eta prec e` computes the quasi-periods `(eta1, eta2)` satisfying Legendre's relation.

     Equivalents: PARI/GP `elleta`, `.eta`. *)
  val eta : int -> curve_c -> ComplexBall.t * ComplexBall.t

  (* `eisNum prec (e, k, flag)` computes numerical Eisenstein series `E_k(omega1, omega2)`.

     Equivalents: PARI/GP `elleisnum`. *)
  val eisNum : int -> curve_c * int * bool -> ComplexBall.t

  (* `wp prec (e, z)` evaluates Weierstrass `wp(z)` (and `wp'(z)`).

     Equivalents: PARI/GP `ellwp`. *)
  val wp : int -> curve_c * ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `zeta prec (e, z)` evaluates Weierstrass `zeta(z)` on `e`.

     Equivalents: PARI/GP `ellzeta`. *)
  val zeta : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `sigma prec (e, z)` evaluates Weierstrass `sigma(z)` on `e`.

     Equivalents: PARI/GP `ellsigma`. *)
  val sigma : int -> curve_c * ComplexBall.t -> ComplexBall.t

  (* `ellJ prec tau` evaluates the modular j-invariant `j(tau)` for `Im(tau) > 0`.

     Equivalents: PARI/GP `ellj`; FLINT `acb_modular_j`. *)
  val ellJ : int -> ComplexBall.t -> ComplexBall.t

  (* `pointToZ prec (e, p)` computes the elliptic logarithm `z in C / Lambda` of point `p`.

     Equivalents: PARI/GP `ellpointtoz`. *)
  val pointToZ : int -> curve_c * ComplexBall.t point -> ComplexBall.t

  (* `zToPoint prec (e, z)` maps `z in C / Lambda` back to a point `(x, y)` on `e`.

     Equivalents: PARI/GP `ellztopoint`. *)
  val zToPoint : int -> curve_c * ComplexBall.t -> ComplexBall.t point

  (* `taniyama (e, precTerms)` computes the modular parametrization `(x(q), y(q))` of `e / Q` to `precTerms` terms.

     Equivalents: PARI/GP `elltaniyama`. *)
  val taniyama : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* `formalDiff (e, n)` computes the invariant differential expansion `omega = (1 + ...) dt` to order `n`.

     Equivalents: PARI/GP `ellformaldifferential`. *)
  val formalDiff : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalLog (e, n)` computes the formal group logarithm to order `n`.

     Equivalents: PARI/GP `ellformallog`. *)
  val formalLog : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalExp (e, n)` computes the formal group exponential to order `n`.

     Equivalents: PARI/GP `ellformalexp`. *)
  val formalExp : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalW (e, n)` computes the formal group series `w(t) = -1/y` to order `n`.

     Equivalents: PARI/GP `ellformalw`. *)
  val formalW : curve_q * int -> Rational.t PowerSeries.ser

  (* `formalPoint (e, n)` computes `(x(t), y(t))` in the formal group parameter `t = -x/y` to order `n`.

     Equivalents: PARI/GP `ellformalpoint`. *)
  val formalPoint : curve_q * int -> Rational.t PowerSeries.ser * Rational.t PowerSeries.ser

  (* ---- Heights, BSD, Heegner points, Mordell-Weil 2-descent, and p-adic invariants ---- *)

  (* `height prec (e, p)` computes the canonical Neron-Tate height `h^(p)` of `p in E(Q)`.

     Equivalents: PARI/GP `ellheight`. *)
  val height : int -> curve_q * Rational.t point -> RealBall.t

  (* `bil prec (e, p, q)` computes the Neron-Tate bilinear height pairing `<p, q>`.

     Equivalents: PARI/GP `ellbil`. *)
  val bil : int -> curve_q * Rational.t point * Rational.t point -> RealBall.t

  (* `heightMatrix prec (e, pts)` computes the Neron-Tate regulator height matrix of `pts`.

     Equivalents: PARI/GP `ellheightmatrix`. *)
  val heightMatrix : int -> curve_q * Rational.t point list -> BallLinAlg.real_mat

  (* `lSeriesSpec e` constructs the `LSeries.spec` of `L(E, s)` for `e / Q`.

     Equivalents: PARI/GP `elllseries`. *)
  val lSeriesSpec : curve_q -> LSeries.spec

  (* `l1 prec (e, derivOrder)` evaluates `L^(derivOrder)(E, 1)`.

     Equivalents: PARI/GP `ellL1`. *)
  val l1 : int -> curve_q * int -> RealBall.t BallAnalysis.approx

  (* `analyticRank prec (e, epsOpt)` computes the analytic rank `r` and leading derivative `L^(r)(E, 1)`.

     Equivalents: PARI/GP `ellanalyticrank`. *)
  val analyticRank : int -> curve_q * RealBall.t option -> {rank : int, leadingDeriv : RealBall.t} BallAnalysis.approx

  (* `bsd prec e` computes the BSD constant `Omega * prod c_p / |E(Q)_tors|^2` (predicting `|Sha| * R` when paired with `L^(r)(E, 1)/r!`).

     Equivalents: PARI/GP `ellbsd`. *)
  val bsd : int -> curve_q -> RealBall.t

  (* `modDegree prec e` computes the modular degree `deg(phi_E)` of `e / Q`.

     Equivalents: PARI/GP `ellmoddegree`. *)
  val modDegree : int -> curve_q -> IntInf.int * RealBall.t

  (* `maninConstant e` computes the Manin constant `c_E` of `e / Q`.

     Equivalents: PARI/GP `ellmaninconstant`. *)
  val maninConstant : curve_q -> IntInf.int

  (* `heegner prec e` computes a non-torsion rational point of analytic-rank-1 curve `e / Q` via Heegner points.

     Equivalents: PARI/GP `ellheegner`. *)
  val heegner : int -> curve_q -> Rational.t point

  (* `heegnerTwist (e, discBound)` finds a suitable Heegner fundamental discriminant `D < 0` for `e`.

     Equivalents: PARI/GP `ellheegnertwist`. *)
  val heegnerTwist : curve_q * IntInf.int option -> IntInf.int

  (* `rankInit e` initializes 2-descent data for `e / Q`.

     Equivalents: PARI/GP `ellrankinit`. *)
  val rankInit : curve_q -> rank_ctx

  (* `rank (ctx, effort, knownPts)` performs 2-descent to bound/prove the Mordell-Weil rank and find independent points.

     Equivalents: PARI/GP `ellrank`. *)
  val rank : rank_ctx * int * Rational.t point list -> rank_result

  (* `twoCover (e, quartic)` computes a rational point on a 2-cover quartic `y^2 = g(x)` if found within effort bound.

     Equivalents: PARI/GP `ell2cover`. *)
  val twoCover : curve_q * IntPoly.t -> Rational.t point option

  (* `generators (dataCfg, e)` computes Mordell-Weil generators of `e / Q` (using `elldata` or 2-descent + Heegner + saturation).

     Equivalents: PARI/GP `ellgenerators`. *)
  val generators : MathData.config * curve_q -> Rational.t point list * RealBall.t

  (* `saturation (e, pts, maxPrime)` saturates independent points `pts` in `E(Q)` at all primes `<= maxPrime`.

     Equivalents: PARI/GP `ellsaturation`. *)
  val saturation : curve_q * Rational.t point list * int -> Rational.t point list * IntInf.int

  (* `ratPoints (e, heightBound)` searches for all rational points on `e` of naive x-height `<= heightBound`.

     Equivalents: PARI/GP `ellratpoints`. *)
  val ratPoints : curve_q * IntInf.int -> Rational.t point list

  (* `initPadic (f, w, relPrec)` initializes a p-adic elliptic curve over `Q_p` (with Tate invariants when split multiplicative).

     Equivalents: PARI/GP `ellinit(E, O(p^n))`, `.tate`. *)
  val initPadic : Padic.field * Padic.t weierstrass * int -> curve_padic

  (* `padicFrobenius (e, p, relPrec)` computes the matrix of Frobenius on Monsky-Washnitzer cohomology `H^1_{dR}(E / Q_p)`.

     Equivalents: PARI/GP `ellpadicfrobenius`. *)
  val padicFrobenius : curve_q * IntInf.int * int -> Padic.t vector vector

  (* `padicS2 (e, p, relPrec)` computes the p-adic modular form / sigma parameter `s_2` for `e` at good prime `p`.

     Equivalents: PARI/GP `ellpadics2`. *)
  val padicS2 : curve_q * IntInf.int * int -> Padic.t

  (* `padicLog (e, p, relPrec, pt)` computes the p-adic elliptic logarithm of `pt in E(Q_p)`.

     Equivalents: PARI/GP `ellpadiclog`. *)
  val padicLog : curve_q * IntInf.int * int * Rational.t point -> Padic.t

  (* `padicHeight (e, p, relPrec, pt)` computes the Mazur-Tate p-adic height of `pt` at good ordinary/supersingular prime `p`.

     Equivalents: PARI/GP `ellpadicheight`. *)
  val padicHeight : curve_q * IntInf.int * int * Rational.t point -> Padic.t

  (* `padicHeightMatrix (e, p, relPrec, pts)` computes the p-adic height pairing matrix of `pts`.

     Equivalents: PARI/GP `ellpadicheightmatrix`. *)
  val padicHeightMatrix : curve_q * IntInf.int * int * Rational.t point list -> Padic.t vector vector

  (* `padicRegulator (e, p, relPrec, pts)` computes the p-adic regulator `det(padicHeightMatrix)`.

     Equivalents: PARI/GP `ellpadicregulator`. *)
  val padicRegulator : curve_q * IntInf.int * int * Rational.t point list -> Padic.t
end
```

#### `lib/math/curve/ell_db_sig.sml`

```sml
(* Cremona elliptic curve database reader (`elldata`): curve identification,
   label conversion, conductor/isogeny-class search, and lazy streaming
   iteration (`forell`), with a compact built-in table for small conductors and
   lazy loading of PARI's full `elldata` package.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `ellidentify`, `ellsearch`, `ellconvertname`, `forell`. *)
signature ELL_DB =
sig
  (* Database record for a Cremona elliptic curve over `Q`. *)
  type entry = {
    name : string,                             (* Cremona label such as `"37a1"`. *)
    conductor : int,                           (* Conductor `N`. *)
    isoClass : string,                         (* Isogeny class letter(s) such as `"a"`. *)
    curveNum : int,                            (* 1-based index within the isogeny class. *)
    model : Rational.t Ell.weierstrass,        (* Global minimal Weierstrass model `[a1, a2, a3, a4, a6]`. *)
    generators : Rational.t Ell.point list     (* Mordell-Weil generators stored in Cremona's table. *)
  }

  (* `convertName name` parses a Cremona label `"37a1"` into `(conductor, isoClassIndex, curveNum)`.

     Raises: `MathError.Error` with `Domain` on malformed label.

     Equivalents: PARI/GP `ellconvertname`. *)
  val convertName : string -> {conductor : int, isoClass : int, curveNum : int}

  (* `formatName {conductor, isoClass, curveNum}` formats numeric Cremona coordinates back to `"37a1"`. *)
  val formatName : {conductor : int, isoClass : int, curveNum : int} -> string

  (* `identify (dataCfg, e)` identifies curve `e / Q` in Cremona's table, returning `(entry, minimalChange)` or `NONE`.

     Equivalents: PARI/GP `ellidentify`. *)
  val identify : MathData.config * Ell.curve_q -> (entry * Rational.t Ell.change) option

  (* `searchByName (dataCfg, pattern)` looks up curves matching a conductor, isogeny class (`"37a"`), or full label (`"37a1"`).

     Equivalents: PARI/GP `ellsearch`. *)
  val searchByName : MathData.config * string -> entry list

  (* `searchByConductor (dataCfg, conductor)` returns all Cremona curves of exact conductor `conductor`.

     Equivalents: PARI/GP `ellsearch(N)`. *)
  val searchByConductor : MathData.config * int -> entry list

  (* `forEll (dataCfg, loCond, hiCond, optimalOnly)` lazily streams Cremona curves with `loCond <= N <= hiCond`.

     Equivalents: PARI/GP `forell`. *)
  val forEll : MathData.config * int * int * bool -> entry MathIter.stream
end
```

#### `lib/math/curve/hyperell_sig.sml`

```sml
(* Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)`: Liu's genus-2
   reduction, Igusa invariants, minimal and extremal integral models, Kedlaya-
   Harvey p-adic Frobenius and zeta characteristic polynomials, complex period
   matrices, rational points, automorphisms, and isomorphism testing.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `genus2red`, `genus2igusa`, `genus2charpoly`,
   `hyperellred`, `hyperellminimalmodel`, `hyperellminimaldisc`,
   `hyperellextremalmodels`, `hyperellcharpoly`, `hyperelldisc`,
   `hyperellisoncurve`, `hyperellordinate`, `hyperellchangecurve`,
   `hyperellchangepoint`, `hyperellchangepointinv`, `hyperellchangecompose`,
   `hyperellchangeinvert`, `hyperellpadicfrobenius`, `hyperellperiods`,
   `hyperellratpoints`, `hyperellauto`, `hyperellisisom`; SageMath
   `HyperellipticCurve`. *)
signature HYPERELL =
sig
  (* ---- Types ---- *)

  (* Hyperelliptic curve model `y^2 + q(x)*y = p(x)` over coefficient type `'a`. *)
  type 'a curve = {p : 'a PolyCtx.poly, q : 'a PolyCtx.poly}

  (* Affine or infinity point on a hyperelliptic curve. *)
  datatype 'a point = InfPlus | InfMinus | Affine of 'a * 'a

  (* Projective coordinate change `(M in GL_2, e in K^*, H(x))` on `y^2 + Q*y = P`. *)
  type 'a change = {
    m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a,
    e : 'a,
    h : 'a PolyCtx.poly
  }

  (* Igusa-Clebsch / Igusa invariants `[J2, J4, J6, J8, J10]` of a genus-2 curve. *)
  type igusa_invs = {
    j2 : Rational.t,
    j4 : Rational.t,
    j6 : Rational.t,
    j8 : Rational.t,
    j10 : Rational.t
  }

  (* Liu's genus-2 reduction report (`genus2red`). *)
  type genus2_red = {
    conductor : IntInf.int,
    conductorFactor : FactorInt.factorization,
    minimalModel : Rational.t curve,
    localTypes : (IntInf.int * string * string) list
  }

  (* ---- Models, invariants, points, and coordinate changes ---- *)

  (* `discQ c` computes the exact discriminant of hyperelliptic curve `c / Q`.

     Equivalents: PARI/GP `hyperelldisc`. *)
  val discQ : Rational.t curve -> Rational.t

  (* `genus (p, q)` returns the arithmetic genus `g = floor((max(deg p, 2*deg q) - 1)/2)`. *)
  val genus : 'a curve -> int

  (* `isOnCurveCtx ctx (c, pt)` tests whether `pt` lies on `c`.

     Equivalents: PARI/GP `hyperellisoncurve`. *)
  val isOnCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a point -> bool

  (* `ordinateQ (c, x)` computes all rational `y` with `(x, y)` on `c / Q`.

     Equivalents: PARI/GP `hyperellordinate`. *)
  val ordinateQ : Rational.t curve * Rational.t -> Rational.t list

  (* `changeCurveCtx ctx (c, ch)` transforms `c` under coordinate change `ch`.

     Equivalents: PARI/GP `hyperellchangecurve`. *)
  val changeCurveCtx : 'a RingCtx.field_ctx -> 'a curve * 'a change -> 'a curve

  (* `changePointCtx ctx (pt, ch)` transforms point `pt` under `ch`.

     Equivalents: PARI/GP `hyperellchangepoint`. *)
  val changePointCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changePointInvCtx ctx (pt, ch)` applies inverse transform of `ch` to `pt`.

     Equivalents: PARI/GP `hyperellchangepointinv`. *)
  val changePointInvCtx : 'a RingCtx.field_ctx -> 'a point * 'a change -> 'a point

  (* `changeComposeCtx ctx (c1, c2)` composes two hyperelliptic coordinate changes.

     Equivalents: PARI/GP `hyperellchangecompose`. *)
  val changeComposeCtx : 'a RingCtx.field_ctx -> 'a change * 'a change -> 'a change

  (* `changeInvertCtx ctx ch` inverts coordinate change `ch`.

     Equivalents: PARI/GP `hyperellchangeinvert`. *)
  val changeInvertCtx : 'a RingCtx.field_ctx -> 'a change -> 'a change

  (* ---- Reduction, minimal models, and genus-2 invariants ---- *)

  (* `genus2Igusa c` computes Igusa invariants `[J2, J4, J6, J8, J10]` of genus-2 curve `c`.

     Equivalents: PARI/GP `genus2igusa`. *)
  val genus2Igusa : Rational.t curve -> igusa_invs

  (* `genus2Red (c, primeOpt)` runs Qing Liu's genus-2 reduction algorithm globally (`NONE`) or at prime `p` (`SOME p`).

     Equivalents: PARI/GP `genus2red`. *)
  val genus2Red : Rational.t curve * IntInf.int option -> genus2_red

  (* `red c` reduces the binary form / coefficients of `c / Q` via Stoll-Cremona reduction.

     Equivalents: PARI/GP `hyperellred`. *)
  val red : Rational.t curve -> Rational.t curve * Rational.t change

  (* `minimalModel c` computes a global minimal integral model of `c / Q` and coordinate transform.

     Equivalents: PARI/GP `hyperellminimalmodel`. *)
  val minimalModel : Rational.t curve -> Rational.t curve * Rational.t change

  (* `minimalDisc c` returns the minimal integral discriminant of `c / Q`.

     Equivalents: PARI/GP `hyperellminimaldisc`. *)
  val minimalDisc : Rational.t curve -> IntInf.int

  (* `extremalModels (c, prime)` computes all extremal integral models of `c` at prime `prime`.

     Equivalents: PARI/GP `hyperellextremalmodels`. *)
  val extremalModels : Rational.t curve * IntInf.int -> (Rational.t curve * Rational.t change) list

  (* ---- Point counting, Kedlaya-Harvey p-adic Frobenius, periods, rational points, isomorphisms ---- *)

  (* `padicFrobenius (c, p, relPrec)` computes the `2g`-by-`2g` Frobenius matrix on Monsky-Washnitzer cohomology via Kedlaya-Harvey.

     Equivalents: PARI/GP `hyperellpadicfrobenius`. *)
  val padicFrobenius : Rational.t curve * IntInf.int * int -> Padic.t vector vector

  (* `charPoly (c, p)` computes the Frobenius characteristic polynomial `L_p(T)` of `c` at good odd prime `p`.

     Equivalents: PARI/GP `hyperellcharpoly`. *)
  val charPoly : Rational.t curve * IntInf.int -> IntPoly.t

  (* `genus2CharPoly (c, p)` computes the Frobenius characteristic polynomial of genus-2 curve `c` mod `p`.

     Equivalents: PARI/GP `genus2charpoly`. *)
  val genus2CharPoly : Rational.t curve * IntInf.int -> IntPoly.t

  (* `periods prec c` computes the `g`-by-`2g` big period matrix `(Omega_1 | Omega_2)` of `c / C` at `prec` bits.

     Equivalents: PARI/GP `hyperellperiods`. *)
  val periods : int -> ComplexBall.t curve -> BallLinAlg.complex_mat

  (* `ratPoints (c, heightBound)` finds all rational points on `c / Q` of naive x-height `<= heightBound` (Stoll's ratpoints sieve).

     Equivalents: PARI/GP `hyperellratpoints`. *)
  val ratPoints : Rational.t curve * IntInf.int -> Rational.t point list

  (* `auto c` computes the geometric/rational automorphism group of `c`.

     Equivalents: PARI/GP `hyperellauto`. *)
  val auto : Rational.t curve -> Rational.t change list

  (* `isIsom (c1, c2)` tests isomorphism between `c1` and `c2`, returning all isomorphisms `c1 -> c2`.

     Equivalents: PARI/GP `hyperellisisom`. *)
  val isIsom : Rational.t curve * Rational.t curve -> Rational.t change list
end
```

### `lib/math/modform` (2 signature files)

#### `lib/math/modform/mod_form_sig.sml`

```sml
(* Classical modular forms of integer and half-integral weight on `Gamma_0(N)`
   and `Gamma_1(N)` with Nebentypus: trace formula, basis and newform
   eigenbasis decomposition, Hecke operators, Atkin-Lehner involutions, cusps,
   Petersson inner products, period polynomials, Rankin-Cohen brackets,
   Shimura/Kohnen lifts, and modular Galois representations.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `mfinit`, `mfspace`, `mfdim`, `mfbasis`,
   `mfeigenbasis`, `mfeigensearch`, `mfsplit`, `mfhecke`, `mfheckemat`,
   `mfcoef`, `mfcoefs`, `mfDelta`, `mfEk`, `mfEH`, `mfTheta`, `mfeisenstein`,
   `mffromell`, `mffrometaquo`, `mffromqf`, `mfatkininit`, `mfatkin`,
   `mfatkineigenvalues`, `mfcusps`, `mfnumcusps`, `mfcuspval`, `mfcuspwidth`,
   `mfcuspisregular`, `mfcosets`, `mftocoset`, `mfconductor`, `mfeval`,
   `mfperiodpol`, `mfperiodpolbasis`, `mfpetersson`, `mfderiv`, `mfderivE2`,
   `mfbracket`, `mfmul`, `mfdiv`, `mfpow`, `mflinear`, `mfshift`, `mfbd`,
   `mftonew`, `mftwist`, `mfshimura`, `mfkohnenbasis`, `mfkohnenbijection`,
   `mfkohneneigenbasis`, `mfgaloisprojrep`, `mfgaloistype`, `mftraceform`,
   `mfsturm`, `mfsymbol`, `mfsymboleval`, `mftaylor`, `mftobasis`, `mfembed`,
   `mffields`, `mfparams`, `mfdescribe`, `mfisCM`, `mfisequal`, `mfisetaquo`,
   `mfmanin`, `mfslashexpansion`, `mfsearch`, `lfunmf`; SageMath `ModularForms`. *)
signature MOD_FORM =
sig
  (* ---- Types ---- *)

  (* Subspace selector matching PARI `mfinit` space codes (`0` = cuspidal new, `1` = cuspidal, `2` = old, `3` = Eisenstein, `4` = full). *)
  datatype subspace_kind =
      NewCuspidal
    | Cuspidal
    | OldCuspidal
    | Eisenstein
    | FullSpace
    | DihedralWeight1

  (* Modular form space `M_k(N, chi)` (integer or half-integral weight `k in (1/2)Z`). *)
  type space

  (* Modular form element belonging to a space or constructed directly (`Delta`, `E_k`, eta quotient, theta, etc.). *)
  type form

  (* Precomputed Atkin-Lehner `W_Q` operator data (`mfatkininit`). *)
  type atkin_data

  (* Precomputed modular symbol attached to a modular form (`mfsymbol`). *)
  type mf_symbol

  (* Space parameters `(N, k, chi)` where `k` is a half-integer rational and `chi` is a Dirichlet character. *)
  type params = {
    level : int,
    weight : Rational.t,
    nebentypus : ZnStar.group * ZnStar.dchar
  }

  (* ---- Spaces, dimensions, bases, and eigenforms ---- *)

  (* `dim (p, kind)` computes `dim M_k(N, chi)` (or subspace `kind`) in closed form via Riemann-Roch / trace formula.

     Equivalents: PARI/GP `mfdim`. *)
  val dim : params * subspace_kind -> int

  (* `sturm (p, kind)` returns the Sturm bound `B` such that `f = 0` iff `a_n(f) = 0` for all `n <= B`.

     Equivalents: PARI/GP `mfsturm`. *)
  val sturm : params * subspace_kind -> int

  (* `init (p, kind)` initializes the modular form space `M_k(N, chi)` with its basis and trace-form tables.

     Equivalents: PARI/GP `mfinit`. *)
  val init : params * subspace_kind -> space

  (* `spaceOf (p, kind)` returns the subspace descriptor.

     Equivalents: PARI/GP `mfspace`. *)
  val spaceOf : params * subspace_kind -> space

  (* `basis s` returns a basis of modular forms spanning `s`.

     Equivalents: PARI/GP `mfbasis`. *)
  val basis : space -> form list

  (* `eigenBasis s` decomposes the new cuspidal space `s` into Galois-conjugacy orbits of normalized Hecke eigenforms.

     Equivalents: PARI/GP `mfeigenbasis`. *)
  val eigenBasis : space -> form list

  (* `split (s, dimBoundOpt)` splits `s` into Hecke-irreducible eigenspaces with minimal polynomials.

     Equivalents: PARI/GP `mfsplit`. *)
  val split : space * int option -> {forms : form list, fields : IntPoly.t list}

  (* `toBasis (s, f)` expresses `f` as a coordinate vector in `basis s`.

     Equivalents: PARI/GP `mftobasis`. *)
  val toBasis : space * form -> Rational.t vector option

  (* `params f` returns `(level, weight, nebentypus, fieldPoly)` of `f`.

     Equivalents: PARI/GP `mfparams`. *)
  val params : form -> params * IntPoly.t

  (* `describe f` returns a human-readable description of how `f` was constructed.

     Equivalents: PARI/GP `mfdescribe`. *)
  val describe : form -> string

  (* `fields s` returns the Hecke coefficient field defining polynomials of newforms in `s`.

     Equivalents: PARI/GP `mffields`. *)
  val fields : space -> IntPoly.t list

  (* `embed prec (f, embeddingIdxOpt)` computes complex embeddings of the coefficient field of `f`.

     Equivalents: PARI/GP `mfembed`. *)
  val embed : int -> form * int option -> ComplexBall.t vector

  (* ---- Built-in modular forms and constructors ---- *)

  (* `delta ()` constructs Ramanujan's cusp form `Delta(z) in S_{12}(SL_2(Z))`.

     Equivalents: PARI/GP `mfDelta`. *)
  val delta : unit -> form

  (* `ek k` constructs the normalized Eisenstein series `E_k(z)` for even `k >= 2`.

     Equivalents: PARI/GP `mfEk`. *)
  val ek : int -> form

  (* `eh k` constructs Cohen's half-integral weight Eisenstein series `H_k` (`k in (1/2) + Z`).

     Equivalents: PARI/GP `mfEH`. *)
  val eh : Rational.t -> form

  (* `theta psiOpt` constructs the classical weight-`1/2` (or `3/2`) Jacobi theta series.

     Equivalents: PARI/GP `mfTheta`. *)
  val theta : (ZnStar.group * ZnStar.dchar) option -> form

  (* `eisenstein (k, chi1, chi2)` constructs the Eisenstein series `E_k(chi1, chi2)`.

     Equivalents: PARI/GP `mfeisenstein`. *)
  val eisenstein : int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form

  (* `traceForm p` constructs the trace form `Tr M_k(N, chi)`.

     Equivalents: PARI/GP `mftraceform`. *)
  val traceForm : params -> form

  (* `fromEll e` constructs the weight-2 newform attached to elliptic curve `e / Q` by modularity.

     Equivalents: PARI/GP `mffromell`. *)
  val fromEll : Ell.curve_q -> form

  (* `fromEtaQuo pairs` constructs the eta quotient `prod eta(d_i * tau)^{r_i}` from `(d_i, r_i)` pairs.

     Equivalents: PARI/GP `mffrometaquo`. *)
  val fromEtaQuo : (int * int) list -> form

  (* `fromQf (gram, harmonicPolyOpt)` constructs the theta series attached to positive-definite even lattice `gram`.

     Equivalents: PARI/GP `mffromqf`. *)
  val fromQf : IntMat.t * IntPoly.t option -> form

  (* ---- Fourier expansions, Hecke, Atkin-Lehner, cusps, and operations ---- *)

  (* `coef (f, n)` computes the `n`-th Fourier coefficient `a_n(f)` (`n >= 0`).

     Equivalents: PARI/GP `mfcoef`. *)
  val coef : form * int -> RatPoly.t

  (* `coefs (f, n, stepOpt)` returns `[a_0(f), a_1(f), ..., a_n(f)]` (optionally stepping by `step`).

     Equivalents: PARI/GP `mfcoefs`. *)
  val coefs : form * int * int option -> RatPoly.t vector

  (* `hecke (s, f, n)` applies the `n`-th Hecke operator `T_n` to `f in s`.

     Equivalents: PARI/GP `mfhecke`. *)
  val hecke : space * form * int -> form

  (* `heckeMat (s, n)` computes the matrix of Hecke operator `T_n` on `basis s`.

     Equivalents: PARI/GP `mfheckemat`. *)
  val heckeMat : space * int -> RatMat.t

  (* `atkinInit (s, q)` precomputes the Atkin-Lehner involution `W_q` on `s` (`q || N`).

     Equivalents: PARI/GP `mfatkininit`. *)
  val atkinInit : space * int -> atkin_data

  (* `atkin (atkinData, f)` applies `W_q` to `f`.

     Equivalents: PARI/GP `mfatkin`. *)
  val atkin : atkin_data * form -> form

  (* `atkinEigenvalues (s, q)` computes the Atkin-Lehner eigenvalues on newforms of `s` at `q || N`.

     Equivalents: PARI/GP `mfatkineigenvalues`. *)
  val atkinEigenvalues : space * int -> ComplexBall.t vector list

  (* `cusps level` lists all inequivalent cusps of `Gamma_0(level)` as rationals (with `NONE` = `oo`).

     Equivalents: PARI/GP `mfcusps`. *)
  val cusps : int -> Rational.t option list

  (* `numCusps level` returns the exact number of cusps of `Gamma_0(level)`.

     Equivalents: PARI/GP `mfnumcusps`. *)
  val numCusps : int -> int

  (* `cuspWidth (level, cusp)` computes the width of `cusp` on `Gamma_0(level)`.

     Equivalents: PARI/GP `mfcuspwidth`. *)
  val cuspWidth : int * Rational.t option -> int

  (* `cuspIsRegular (p, cusp)` tests whether `cusp` is regular for `(N, k, chi)`.

     Equivalents: PARI/GP `mfcuspisregular`. *)
  val cuspIsRegular : params * Rational.t option -> bool

  (* `cuspVal (s, f, cusp)` computes the order of vanishing of `f` at `cusp`.

     Equivalents: PARI/GP `mfcuspval`. *)
  val cuspVal : space * form * Rational.t option -> Rational.t

  (* `cosets level` returns right coset representatives of `Gamma_0(level)` in `SL_2(Z)`.

     Equivalents: PARI/GP `mfcosets`. *)
  val cosets : int -> Qfb.sl2 vector

  (* `toCoset (level, m)` decomposes `m in SL_2(Z)` as `gamma * r` where `gamma in Gamma_0(level)` and `r` is a coset rep.

     Equivalents: PARI/GP `mftocoset`. *)
  val toCoset : int * Qfb.sl2 -> Qfb.sl2 * int

  (* `conductor (s, f)` computes the minimal level of modular form `f`.

     Equivalents: PARI/GP `mfconductor`. *)
  val conductor : space * form -> int

  (* `linear (forms, coeffs)` forms the linear combination `sum coeffs_i * forms_i`.

     Equivalents: PARI/GP `mflinear`. *)
  val linear : form list * Rational.t list -> form

  (* `mul (f1, f2)` multiplies modular forms `f1` and `f2`.

     Equivalents: PARI/GP `mfmul`. *)
  val mul : form * form -> form

  (* `divF (f1, f2)` divides modular form `f1` by `f2` when holomorphic/meromorphic.

     Equivalents: PARI/GP `mfdiv`. *)
  val divF : form * form -> form

  (* `pow (f, n)` computes `f^n` (`n >= 0`).

     Equivalents: PARI/GP `mfpow`. *)
  val pow : form * int -> form

  (* `shift (f, m)` shifts the `q`-expansion by `q^m` (dividing by `q^m` when `m < 0`).

     Equivalents: PARI/GP `mfshift`. *)
  val shift : form * int -> form

  (* `bd (f, d)` applies the degeneracy operator `B_d(f)(tau) = f(d * tau)`.

     Equivalents: PARI/GP `mfbd`. *)
  val bd : form * int -> form

  (* `deriv (f, order)` applies the Ramanujan `theta = q d/dq` operator `order` times.

     Equivalents: PARI/GP `mfderiv`. *)
  val deriv : form * int -> form

  (* `derivE2 (f, order)` applies the Serre derivative `partial_k = q d/dq - (k/12)*E_2` `order` times.

     Equivalents: PARI/GP `mfderivE2`. *)
  val derivE2 : form * int -> form

  (* `bracket (f1, f2, m)` computes the `m`-th Rankin-Cohen bracket `[f1, f2]_m`.

     Equivalents: PARI/GP `mfbracket`. *)
  val bracket : form * form * int -> form

  (* `toNew (s, f)` expresses `f` as a sum of `B_d(g)` for newforms `g` of levels dividing `N`.

     Equivalents: PARI/GP `mftonew`. *)
  val toNew : space * form -> (int * form) list

  (* `twist (f, disc)` twists `f` by the Kronecker character `(disc / .)`.

     Equivalents: PARI/GP `mftwist`. *)
  val twist : form * IntInf.int -> form

  (* ---- Analytic evaluation, Petersson, Shimura/Kohnen, Galois reps, and search ---- *)

  (* `eval prec (s, f, tau)` numerically evaluates `f(tau)` at `tau` in the upper half-plane.

     Equivalents: PARI/GP `mfeval`. *)
  val eval : int -> space * form * ComplexBall.t -> ComplexBall.t

  (* `slashExpansion (s, f, m, nTerms)` computes the Fourier expansion of `(f |_k m)(tau)` at cusp `m(oo)`.

     Equivalents: PARI/GP `mfslashexpansion`. *)
  val slashExpansion : space * form * Qfb.sl2 * int -> ComplexBall.t vector

  (* `symbol (s, f)` attaches a modular symbol evaluator to cusp form `f`.

     Equivalents: PARI/GP `mfsymbol`. *)
  val symbol : space * form -> mf_symbol

  (* `symbolEval prec (sym, cusp1, cusp2)` integrates `f` between cusps `cusp1` and `cusp2`.

     Equivalents: PARI/GP `mfsymboleval`. *)
  val symbolEval : int -> mf_symbol * Rational.t option * Rational.t option -> ComplexBall.t

  (* `periodPol prec (sym, parityOpt)` computes the period polynomial of cusp form `f`.

     Equivalents: PARI/GP `mfperiodpol`. *)
  val periodPol : int -> mf_symbol * int option -> ComplexBall.t PolyCtx.poly

  (* `periodPolBasis (weight, parityOpt)` computes a basis of period polynomials for weight `weight` on `SL_2(Z)`.

     Equivalents: PARI/GP `mfperiodpolbasis`. *)
  val periodPolBasis : int * int option -> RatPoly.t list

  (* `petersson prec (sym1, sym2)` computes the Petersson inner product `<f1, f2>`.

     Equivalents: PARI/GP `mfpetersson`. *)
  val petersson : int -> mf_symbol * mf_symbol -> ComplexBall.t

  (* `manin sym` computes the Manin period constants `(omega^+, omega^-)`.

     Equivalents: PARI/GP `mfmanin`. *)
  val manin : int -> mf_symbol -> ComplexBall.t * ComplexBall.t

  (* `taylor prec (f, tau0, order)` computes the Taylor expansion of `f` around `tau0` in the upper half-plane.

     Equivalents: PARI/GP `mftaylor`. *)
  val taylor : int -> form * ComplexBall.t * int -> ComplexBall.t vector

  (* `shimura (s, f, disc)` computes the Shimura lift of half-integral weight form `f` at squarefree `disc`.

     Equivalents: PARI/GP `mfshimura`. *)
  val shimura : space * form * IntInf.int -> space * form

  (* `kohnenBasis s` computes a basis of the Kohnen plus-space `S_{k+1/2}^+(4N, chi)`.

     Equivalents: PARI/GP `mfkohnenbasis`. *)
  val kohnenBasis : space -> form list

  (* `kohnenEigenBasis (s, plusBasis)` computes the Hecke eigenbasis of the Kohnen plus-space.

     Equivalents: PARI/GP `mfkohneneigenbasis`. *)
  val kohnenEigenBasis : space * form list -> form list

  (* `kohnenBijection s` computes the explicit Shimura-Shintani matrix isomorphism between Kohnen plus-space and `S_{2k}^{new}(N)`.

     Equivalents: PARI/GP `mfkohnenbijection`. *)
  val kohnenBijection : space -> RatMat.t

  (* `galoisType (s, f)` determines the projective image type (`D_n`, `A_4`, `S_4`, `A_5`) of a weight-1 eigenform `f`.

     Equivalents: PARI/GP `mfgaloistype`. *)
  val galoisType : space * form -> string

  (* `galoisProjRep (s, f)` computes a defining polynomial of the projective Galois field of weight-1 form `f`.

     Equivalents: PARI/GP `mfgaloisprojrep`. *)
  val galoisProjRep : space * form -> IntPoly.t

  (* `isCm f` returns `SOME D` if newform `f` has complex multiplication by discriminant `D < 0`, else `NONE`.

     Equivalents: PARI/GP `mfisCM`. *)
  val isCm : form -> IntInf.int option

  (* `isEqual (f1, f2)` checks exact equality of two modular forms using the Sturm bound.

     Equivalents: PARI/GP `mfisequal`. *)
  val isEqual : form * form -> bool

  (* `isEtaQuo f` returns `SOME pairs` if `f` is an eta quotient, else `NONE`.

     Equivalents: PARI/GP `mfisetaquo`. *)
  val isEtaQuo : form -> (int * int) list option

  (* `search (p, maxDim)` searches for newforms matching space parameters `p`.

     Equivalents: PARI/GP `mfsearch`. *)
  val search : params * int -> form list

  (* `eigenSearch (p, apConstraints)` searches for newforms matching prescribed Fourier coefficients `[(p_i, a_{p_i})]`.

     Equivalents: PARI/GP `mfeigensearch`. *)
  val eigenSearch : params * (int * IntInf.int) list -> form list

  (* `lSeriesSpec (s, f)` builds the `LSeries.spec` of `L(f, s)` for newform `f`.

     Equivalents: PARI/GP `lfunmf`. *)
  val lSeriesSpec : space * form -> LSeries.spec
end
```

#### `lib/math/modform/mod_sym_sig.sml`

```sml
(* Modular symbols on `Gamma_0(N)` (Manin symbols, Farey symbols, Hecke and
   Atkin-Lehner operators, eigenform splitting, q-expansions, elliptic Weil
   curves) and Pollack-Stevens overconvergent p-adic modular symbols & p-adic
   L-functions (`mspadic*`, `ellpadicL`, `ellpadicbsd`, `ellpadiclambdamu`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `msinit`, `msdim`, `mscuspidal`, `mseisenstein`,
   `msnew`, `mshecke`, `msatkinlehner`, `msstar`, `mssplit`, `mslattice`,
   `msqexpansion`, `mspetersson`, `msfromell`, `msfromhecke`, `msfromcusp`,
   `mseval`, `msissymbol`, `msgetlevel`, `msgetsign`, `msgetweight`,
   `mscosets`, `msfarey`, `mspolygon`, `mspathgens`, `mspathlog`, `mstooms`,
   `msomseval`, `mspadicinit`, `mspadicL`, `mspadicmoments`, `mspadicseries`,
   `ellweilcurve`, `ellpadicL`, `ellpadiclambdamu`, `ellpadicbsd`; SageMath
   `ModularSymbols`. *)
signature MOD_SYM =
sig
  (* ---- Types ---- *)

  (* Modular symbol space `M = Hom_{Gamma_0(N)}(Delta_0, V_{k-2})` with sign `0`, `+1`, or `~1`. *)
  type space

  (* Subspace represented by a rational basis matrix in `space`. *)
  type subspace

  (* Modular symbol element in `space`. *)
  type sym

  (* Overconvergent p-adic modular symbol (`mstooms` / Pollack-Stevens). *)
  type oms

  (* Precomputed p-adic L-function context (`mspadicinit`). *)
  type padic_ctx

  (* Precomputed p-adic moments (`mspadicmoments`). *)
  type padic_moments

  (* Farey symbol / hyperbolic polygon of `Gamma_0(N)`. *)
  type farey_poly = {
    cusps : Rational.t option vector,
    pairing : int vector,
    gens : Qfb.sl2 vector
  }

  (* ---- Initialization, spaces, and Farey geometry ---- *)

  (* `init {level, weight, sign}` constructs the modular symbols space of level `level`, weight `weight >= 2`, and sign in `{~1, 0, 1}`.

     Equivalents: PARI/GP `msinit`. *)
  val init : {level : int, weight : int, sign : int} -> space

  (* `getLevel m` returns the level `N`.

     Equivalents: PARI/GP `msgetlevel`. *)
  val getLevel : space -> int

  (* `getWeight m` returns the weight `k`.

     Equivalents: PARI/GP `msgetweight`. *)
  val getWeight : space -> int

  (* `getSign m` returns the involution sign in `{~1, 0, 1}`.

     Equivalents: PARI/GP `msgetsign`. *)
  val getSign : space -> int

  (* `dim m` returns the total dimension of `m`.

     Equivalents: PARI/GP `msdim`. *)
  val dim : space -> int

  (* `cuspidal m` returns the cuspidal subspace `S` (and optionally Eisenstein complement).

     Equivalents: PARI/GP `mscuspidal`. *)
  val cuspidal : space -> subspace

  (* `eisenstein m` returns the Eisenstein subspace `E` of `m`.

     Equivalents: PARI/GP `mseisenstein`. *)
  val eisenstein : space -> subspace

  (* `newSpace m` returns the cuspidal new subspace `S^{new}` of `m`.

     Equivalents: PARI/GP `msnew`. *)
  val newSpace : space -> subspace

  (* `cosets m` returns coset representatives of `Gamma_0(N)` in `SL_2(Z)`.

     Equivalents: PARI/GP `mscosets`. *)
  val cosets : space -> Qfb.sl2 vector

  (* `farey level` computes the Kulkarni Farey symbol of `Gamma_0(level)`.

     Equivalents: PARI/GP `msfarey`. *)
  val farey : int -> farey_poly

  (* `polygon level` computes the fundamental hyperbolic polygon of `Gamma_0(level)`.

     Equivalents: PARI/GP `mspolygon`. *)
  val polygon : int -> farey_poly

  (* `pathGens m` returns generators of `H_1(X_0(N), cusps; Z)` and their relations.

     Equivalents: PARI/GP `mspathgens`. *)
  val pathGens : space -> Qfb.sl2 vector * IntMat.t

  (* `pathLog (m, gamma)` expresses `gamma in Gamma_0(N)` as a word in `pathGens m`.

     Equivalents: PARI/GP `mspathlog`. *)
  val pathLog : space * Qfb.sl2 -> int list

  (* ---- Hecke operators, splitting, evaluation, and elliptic Weil curves ---- *)

  (* `hecke (m, p, subOpt)` computes the matrix of Hecke operator `T_p` on `m` (or `subOpt`).

     Equivalents: PARI/GP `mshecke`. *)
  val hecke : space * int * subspace option -> RatMat.t

  (* `atkinLehner (m, q, subOpt)` computes the matrix of Atkin-Lehner involution `W_q`.

     Equivalents: PARI/GP `msatkinlehner`. *)
  val atkinLehner : space * int * subspace option -> RatMat.t

  (* `star (m, subOpt)` computes the matrix of the complex-conjugation involution `*`.

     Equivalents: PARI/GP `msstar`. *)
  val star : space * subspace option -> RatMat.t

  (* `split (m, subOpt, dimBoundOpt)` splits `m` into Hecke-irreducible eigenspaces.

     Equivalents: PARI/GP `mssplit`. *)
  val split : space * subspace option * int option -> subspace list

  (* `lattice (m, sub)` computes a canonical integral lattice basis of subspace `sub`.

     Equivalents: PARI/GP `mslattice`. *)
  val lattice : space * subspace -> IntMat.t

  (* `qExpansion (m, sub, maxTerms)` extracts the normalized eigenform q-expansion `sum a_n q^n` from eigenspace `sub`.

     Equivalents: PARI/GP `msqexpansion`. *)
  val qExpansion : space * subspace * int -> RatPoly.t vector

  (* `petersson (m, s1, s2)` computes the algebraic intersection / Petersson pairing of modular symbols `s1, s2`.

     Equivalents: PARI/GP `mspetersson`. *)
  val petersson : space * sym * sym -> Rational.t

  (* `fromEll (e, sign)` constructs the modular symbol space and symbol attached to elliptic curve `e / Q`.

     Equivalents: PARI/GP `msfromell`. *)
  val fromEll : Ell.curve_q * int -> space * sym

  (* `fromHecke (m, constraints)` locates the eigenspace matching Hecke constraints `[(p_i, poly_i)]`.

     Equivalents: PARI/GP `msfromhecke`. *)
  val fromHecke : space * (int * IntPoly.t) list -> subspace

  (* `fromCusp (m, cusp)` constructs the Eisenstein symbol associated with `cusp`.

     Equivalents: PARI/GP `msfromcusp`. *)
  val fromCusp : space * Rational.t option -> sym

  (* `eval (m, s, pathOpt)` evaluates modular symbol `s` on unimodular path `[a, b]` (default `[0, oo]`).

     Equivalents: PARI/GP `mseval`. *)
  val eval : space * sym * (Rational.t option * Rational.t option) option -> RatPoly.t

  (* `isSymbol (m, s)` verifies that `s` satisfies all Manin modular-symbol relations.

     Equivalents: PARI/GP `msissymbol`. *)
  val isSymbol : space * sym -> bool

  (* `ellWeilCurve e` computes all curves in the isogeny class of `e / Q` together with the strong Weil curve via modular symbols.

     Equivalents: PARI/GP `ellweilcurve`. *)
  val ellWeilCurve : Ell.curve_q -> {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list}

  (* ---- Pollack-Stevens overconvergent modular symbols and p-adic L-functions ---- *)

  (* `padicInit (m, p, relPrec, slopeOpt)` initializes Pollack-Stevens p-adic modular symbols at prime `p` to `relPrec` digits.

     Equivalents: PARI/GP `mspadicinit`. *)
  val padicInit : space * IntInf.int * int * int option -> padic_ctx

  (* `toOms (ctx, eigSym)` lifts classical eigensymbol `eigSym` to an overconvergent modular symbol `oms`.

     Equivalents: PARI/GP `mstooms`. *)
  val toOms : padic_ctx * sym -> oms

  (* `omsEval (ctx, phi, path)` evaluates overconvergent modular symbol `phi` on path `[a, b]`.

     Equivalents: PARI/GP `msomseval`. *)
  val omsEval : padic_ctx * oms * (Rational.t option * Rational.t option) -> Padic.t vector

  (* `padicMoments (ctx, eigSym, twistDiscOpt)` precomputes p-adic distribution moments for `eigSym`.

     Equivalents: PARI/GP `mspadicmoments`. *)
  val padicMoments : padic_ctx * sym * IntInf.int option -> padic_moments

  (* `padicSeries (moments, derivOrder)` returns the Amice/Iwasawa power series `L_p(f, T)` in `Z_p[[T]]`.

     Equivalents: PARI/GP `mspadicseries`. *)
  val padicSeries : padic_moments * int -> Padic.t PowerSeries.ser

  (* `padicL (moments, charOpt, derivOrder)` evaluates `L_p^(derivOrder)(f, chi, s)` at character `charOpt`.

     Equivalents: PARI/GP `mspadicL`. *)
  val padicL : padic_moments * int option * int -> Padic.t

  (* `ellPadicL (e, p, relPrec, derivOrder, twistDiscOpt)` computes the p-adic L-function derivative `L_p^(derivOrder)(E, D, 1)` for `e / Q`.

     Equivalents: PARI/GP `ellpadicL`. *)
  val ellPadicL : Ell.curve_q * IntInf.int * int * int * IntInf.int option -> Padic.t

  (* `ellPadicLambdaMu (e, p, twistDiscOpt)` computes the Iwasawa invariants `(lambda, mu)` of `L_p(E, D, T)`.

     Equivalents: PARI/GP `ellpadiclambdamu`. *)
  val ellPadicLambdaMu : Ell.curve_q * IntInf.int * IntInf.int option -> int * int

  (* `ellPadicBsd (e, p, relPrec, twistDiscOpt)` computes the Mazur-Tate-Teitelbaum p-adic BSD analytic rank and leading term.

     Equivalents: PARI/GP `ellpadicbsd`. *)
  val ellPadicBsd : Ell.curve_q * IntInf.int * int * IntInf.int option -> {rank : int, leadingTerm : Padic.t}
end
```

### `lib/math/lfun` (2 signature files)

#### `lib/math/lfun/lfun_sig.sml`

```sml
(* General motivic L-functions built on `LSeries`: constructors for Riemann
   zeta, Dirichlet L-functions, Dedekind zeta, Hecke L-functions, Artin
   L-functions, elliptic curves, genus-2 curves, modular forms, eta quotients,
   quadratic forms, twists, symmetric powers, large-height evaluation, and
   reconstruction of modular forms from L-functions (`mffromlfun`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `lfuncreate`, `lfuninit`, `lfun`, `lfunan`,
   `lfunlambda`, `lfunhardy`, `lfunzeros`, `lfunorderzero`, `lfuncheckfeq`,
   `lfunconductor`, `lfunrootres`, `lfuncost`, `lfunparams`, `lfuntheta`,
   `lfunthetainit`, `lfunthetacost`, `lfunmul`, `lfundiv`, `lfundual`,
   `lfunshift`, `lfuntwist`, `lfunsympow`, `lfunartin`, `lfunetaquo`,
   `lfungenus2`, `lfunmf`, `lfunmfspec`, `lfunqf`, `lfunlarge`, `mffromlfun`. *)
signature LFUN =
sig
  (* High-level motivic L-function object wrapping `LSeries.spec` with arithmetic metadata. *)
  type t

  (* ---- Motivic constructors ---- *)

  (* `create spec` wraps a user-supplied functional-equation `LSeries.spec` as an `LFun.t`.

     Equivalents: PARI/GP `lfuncreate`. *)
  val create : LSeries.spec -> t

  (* `riemannZeta ()` returns the Riemann zeta L-function `zeta(s)`. *)
  val riemannZeta : unit -> t

  (* `fromDirichlet (g, chi)` constructs the Dirichlet L-function `L(s, chi)`. *)
  val fromDirichlet : ZnStar.group * ZnStar.dchar -> t

  (* `fromNf k` constructs the Dedekind zeta function `zeta_K(s)` of number field `k`. *)
  val fromNf : Nf.t -> t

  (* `fromHecke (bnr, chi)` constructs the Hecke L-function `L(s, chi)` of ray class character `chi`. *)
  val fromHecke : Bnr.t * Bnr.ray_char -> t

  (* `fromGChar (gc, chi)` constructs the Hecke Grossencharacter L-function `L(s, chi)`. *)
  val fromGChar : GChar.t * GChar.chi -> t

  (* `fromEll e` constructs the Hasse-Weil L-function `L(E, s)` of elliptic curve `e / Q`. *)
  val fromEll : Ell.curve_q -> t

  (* `fromGenus2 c` constructs the Hasse-Weil L-function `L(C, s)` of genus-2 curve `c / Q`.

     Equivalents: PARI/GP `lfungenus2`. *)
  val fromGenus2 : Rational.t Hyperell.curve -> t

  (* `fromMf (s, f)` constructs the L-function `L(f, s)` of modular eigenform `f`.

     Equivalents: PARI/GP `lfunmf`. *)
  val fromMf : ModForm.space * ModForm.form -> t

  (* `fromEtaQuo pairs` constructs the L-function attached to an eigenform eta quotient.

     Equivalents: PARI/GP `lfunetaquo`. *)
  val fromEtaQuo : (int * int) list -> t

  (* `fromQf gram` constructs the Epstein zeta function `Z_Q(s)` of positive-definite quadratic form `gram`.

     Equivalents: PARI/GP `lfunqf`. *)
  val fromQf : IntMat.t -> t

  (* `fromArtin (k, gal, repMatrices, order)` constructs the Artin L-function `L(rho, s)` of representation `rho` of `Gal(K/Q)`.

     Equivalents: PARI/GP `lfunartin`. *)
  val fromArtin : Nf.t * Galois.t * BallLinAlg.complex_mat list * int -> t

  (* ---- Algebraic L-function operations ---- *)

  (* `mul (l1, l2)` returns `L_1(s) * L_2(s)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val mul : t * t -> t

  (* `divL (l1, l2)` returns `L_1(s) / L_2(s)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val divL : t * t -> t

  (* `dual l` returns the dual L-function `L*(s)`.

     Equivalents: PARI/GP `lfundual`. *)
  val dual : t -> t

  (* `shift (l, d)` returns `L(s - d)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val shift : t * Rational.t -> t

  (* `twist (l, g, chi)` twists `l` by primitive Dirichlet character `chi`.

     Equivalents: PARI/GP `lfuntwist`. *)
  val twist : t * ZnStar.group * ZnStar.dchar -> t

  (* `symPow (l, m)` constructs the `m`-th symmetric power L-function `L(Sym^m, s)` (for elliptic curves / GL_2 forms).

     Equivalents: PARI/GP `lfunsympow`. *)
  val symPow : t * int -> t

  (* ---- Evaluation, inspection, large-t, and modular-form reconstruction ---- *)

  (* `toSpec l` returns the underlying `LSeries.spec`. *)
  val toSpec : t -> LSeries.spec

  (* `an prec (l, n)` returns `[a_1, ..., a_n]` of `l`.

     Equivalents: PARI/GP `lfunan`. *)
  val an : int -> t * int -> ComplexBall.t vector

  (* `params l` returns `(conductor, weight, gammaShifts, rootNumber)` of `l`.

     Equivalents: PARI/GP `lfunparams`. *)
  val params : t -> {conductor : RealBall.t, weight : int, gammaShifts : ComplexBall.t list, rootNumber : ComplexBall.t option}

  (* `conductor prec (l, setOpt)` numerically identifies an unknown integer conductor `N` of `l` from its functional equation.

     Equivalents: PARI/GP `lfunconductor`. *)
  val conductor : int -> t * (IntInf.int * IntInf.int) option -> IntInf.int option

  (* `large prec (l, s)` evaluates `L(s)` at large imaginary height `|Im(s)|` via approximate functional equation / Riemann-Siegel.

     Equivalents: PARI/GP `lfunlarge`. *)
  val large : int -> t * ComplexBall.t -> ComplexBall.t BallAnalysis.approx

  (* `mfSpec prec (l, s)` computes even and odd critical-value period polynomials of a modular-form L-function.

     Equivalents: PARI/GP `lfunmfspec`. *)
  val mfSpec : int -> t * ModForm.space -> ComplexBall.t vector * ComplexBall.t vector

  (* `mfFromLfun (l, space)` reconstructs a modular form `f` in `space` matching the Dirichlet coefficients of `l`.

     Equivalents: PARI/GP `mffromlfun`. *)
  val mfFromLfun : t * ModForm.space -> ModForm.form option
end
```

#### `lib/math/lfun/hgm_sig.sml`

```sml
(* Hypergeometric motives (`hgm*`): cyclotomic/gamma/alpha parameter
   representations, trace formulas, Euler factors, enumeration by degree,
   twists, and L-function construction (`lfunhgm`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `hgminit`, `hgmalpha`, `hgmgamma`, `hgmparams`,
   `hgmcyclo`, `hgmcoef`, `hgmcoefs`, `hgmeulerfactor`, `hgmbydegree`,
   `hgmtwist`, `hgmissymmetrical`, `lfunhgm`. *)
signature HGM =
sig
  (* Precomputed hypergeometric motive family `H(alpha, beta; t)`. *)
  type t

  (* ---- Construction and parameter conversions ---- *)

  (* `init (cycloA, cycloB)` initializes a hypergeometric motive from cyclotomic parameter lists `(A, B)`.

     Equivalents: PARI/GP `hgminit`. *)
  val init : int list * int list -> t

  (* `alpha h` returns the sorted rational parameter vectors `(alpha, beta)` in `(0, 1]^d`.

     Equivalents: PARI/GP `hgmalpha`. *)
  val alpha : t -> Rational.t vector * Rational.t vector

  (* `gamma h` returns the signed integer Gamma-factor exponents `gamma_v` (`sum v * gamma_v = 0`).

     Equivalents: PARI/GP `hgmgamma`. *)
  val gamma : t -> (int * int) list

  (* `cyclo h` returns the cyclotomic index lists `(A, B)`.

     Equivalents: PARI/GP `hgmcyclo`. *)
  val cyclo : t -> int list * int list

  (* `params h` returns `(degree, weight, HodgeVector, M_constant)` of `h`.

     Equivalents: PARI/GP `hgmparams`. *)
  val params : t -> {degree : int, weight : int, hodge : int vector, mConst : Rational.t}

  (* `isSymmetrical h` returns `true` iff `h` is self-twist symmetrical (`alpha + beta = 1` up to shift).

     Equivalents: PARI/GP `hgmissymmetrical`. *)
  val isSymmetrical : t -> bool

  (* `twist (h, d)` twists hypergeometric motive `h` by quadratic discriminant `d`.

     Equivalents: PARI/GP `hgmtwist`. *)
  val twist : t * IntInf.int -> t

  (* `byDegree (deg, weightOpt)` enumerates all irreducible hypergeometric motive families of degree `deg` (and optional weight).

     Equivalents: PARI/GP `hgmbydegree`. *)
  val byDegree : int * int option -> t list

  (* ---- Trace coefficients, Euler factors, and motivic L-functions ---- *)

  (* `coef (h, tVal, p)` computes the Frobenius trace `a_p(H(tVal))` at prime `p`.

     Equivalents: PARI/GP `hgmcoef`. *)
  val coef : t * Rational.t * IntInf.int -> IntInf.int

  (* `coefs (h, tVal, maxN)` computes `[a_1, ..., a_maxN]` of `H(tVal)`.

     Equivalents: PARI/GP `hgmcoefs`. *)
  val coefs : t * Rational.t * int -> IntInf.int vector

  (* `eulerFactor (h, tVal, p)` computes the local Euler factor `L_p(H(tVal), T) in Z[T]` at prime `p`.

     Equivalents: PARI/GP `hgmeulerfactor`. *)
  val eulerFactor : t * Rational.t * IntInf.int -> IntPoly.t

  (* `toLFun (h, tVal)` constructs the global motivic `LFun.t` of `H(tVal)` (with wild-prime conductor determination).

     Equivalents: PARI/GP `lfunhgm`. *)
  val toLFun : t * Rational.t -> LFun.t
end
```

### `lib/compat/pari` and `lib/compat/pari/plot` (3 signature files -- strictly isolated)

#### `lib/compat/pari/pari_gen_sig.sml`

```sml
(* Shallow dynamic GP value model (`PariGen.gen`), immutable GP execution
   context (`PariGen.ctx`), and GP expression text parser/formatter for
   `lib/compat/pari`.

   Every `PariGen` value is a thin wrapper around Rune's strongly typed Layer 1
   `lib/math/*` values. No Rune library under `lib/` may ever depend on
   `lib/compat/*`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `GEN`, `t_INT`..`t_MAP`, `type`, `default`. *)
signature PARI_GEN =
sig
  (* ---- Dynamic GP value sum type ---- *)

  (* Variable identifier for GP polynomials and power series (`"x"`, `"y"`, ...). *)
  type var_name = string

  (* Immutable execution context replacing GP's mutable global defaults (`realbitprecision`, `seriesprecision`, `factor_proven`, `datadir`, `addprimes`, `setrand`). *)
  type ctx = {
    bitPrec : int,
    seriesPrec : int,
    factorProven : bool,
    extraPrimes : IntInf.int list,
    varOrder : var_name list,
    dataCfg : MathData.config,
    budget : MathBudget.t,
    rng : Random.gen
  }

  (* Shallow dynamic GP value wrapping Rune's strongly typed `lib/math/*` objects. *)
  datatype gen =
      GInt of IntInf.int
    | GReal of RealBall.t
    | GIntMod of Zn.ring * Zn.elem
    | GFrac of Rational.t
    | GFfElt of FiniteField.field * FiniteField.elt
    | GComplex of ComplexBall.t
    | GPadic of Padic.field * Padic.t
    | GQuad of IntInf.int * QuadField.quad_elt
    | GPolMod of var_name * gen * gen
    | GPol of var_name * gen vector
    | GSer of var_name * int * gen vector
    | GRFrac of var_name * gen * gen
    | GQfb of Qfb.t
    | GVec of gen vector
    | GCol of gen vector
    | GMat of gen vector vector
    | GList of gen list
    | GStr of string
    | GVecSmall of int vector
    | GInf of int                                (* `+1` for `+oo`, `~1` for `-oo`. *)
    | GMap of (gen * gen) list
    | GClosure of ctx * gen list -> gen
    | GNf of Nf.t
    | GBnf of Bnf.t
    | GBnr of Bnr.t
    | GRnf of Rnf.t
    | GBid of Ideal.bid
    | GGal of Galois.t
    | GGChar of GChar.t
    | GZnStar of ZnStar.group
    | GAssocAlg of AssocAlg.t
    | GCsAlg of CsAlg.t
    | GEllQ of Ell.curve_q
    | GEllNf of Ell.curve_nf
    | GEllFf of Ell.curve_ff
    | GEllC of Ell.curve_c
    | GEllPadic of Ell.curve_padic
    | GEllRank of Ell.rank_ctx
    | GHyperell of Rational.t Hyperell.curve
    | GMfSpace of ModForm.space
    | GMfForm of ModForm.form
    | GMfAtkin of ModForm.atkin_data
    | GMfSym of ModForm.mf_symbol
    | GMsSpace of ModSym.space
    | GMsSub of ModSym.subspace
    | GMsSym of ModSym.sym
    | GMsOms of ModSym.oms
    | GMsPadic of ModSym.padic_ctx
    | GMsMoments of ModSym.padic_moments
    | GLFun of LFun.t
    | GLData of LSeries.ldata
    | GLTheta of LSeries.theta_data
    | GHgm of Hgm.t
    | GThue of Thue.t
    | GPrimeCert of Prime.cert
    | GIntNumTab of BallAnalysis.intnum_tab
    | GGaussTab of BallAnalysis.gauss_tab
    | GIntFuncTab of BallAnalysis.intfunc_tab
    | GSumNumTab of BallAnalysis.sumnum_tab
    | GCfTab of BallAnalysis.cf_tab
    | GGammaMellin of SpecialBallExt.gamma_mellin_data
    | GIsomData of Lattice.isom_data

  (* ---- Context management ---- *)

  (* Default immutable GP compatibility context (`bitPrec = 128`, `seriesPrec = 16`, `factorProven = false`). *)
  val defaultCtx : ctx

  (* `withBitPrec (c, bits)` returns `c` with `bitPrec = bits`. *)
  val withBitPrec : ctx * int -> ctx

  (* `withSeriesPrec (c, n)` returns `c` with `seriesPrec = n`. *)
  val withSeriesPrec : ctx * int -> ctx

  (* `withFactorProven (c, flag)` returns `c` with `factorProven = flag`. *)
  val withFactorProven : ctx * bool -> ctx

  (* `withDataDir (c, dirOpt)` returns `c` with explicit PARI external data directory `dirOpt`. *)
  val withDataDir : ctx * string option -> ctx

  (* `withExtraPrimes (c, ps)` returns `c` with extra primes `ps` appended. *)
  val withExtraPrimes : ctx * IntInf.int list -> ctx

  (* `withSeed (c, seed)` returns `c` with PRNG reseeded to `seed`. *)
  val withSeed : ctx * Word64.word -> ctx

  (* ---- Inspection, type tags, and GP text interchange ---- *)

  (* `typeName g` returns the exact PARI/GP type string (`"t_INT"`, `"t_FRAC"`, `"t_POL"`, ...).

     Equivalents: PARI/GP `type`. *)
  val typeName : gen -> string

  (* `equal (a, b)` tests mathematical equality of two `gen` values. *)
  val equal : gen * gen -> bool

  (* `formatGen (c, g)` formats `g` in canonical PARI/GP syntax suitable for differential testing against `gp 2.19.1`. *)
  val formatGen : ctx * gen -> string

  (* `parseGen (c, text)` parses a PARI/GP output literal expression into `gen`.

     Raises: `MathError.Error` with `Domain` on malformed input. *)
  val parseGen : ctx * string -> gen

  (* `toIntOpt g` extracts `SOME n` if `g = GInt n`, else `NONE`. *)
  val toIntOpt : gen -> IntInf.int option

  (* `toRatOpt g` extracts `SOME r` if `g` is `GInt` or `GFrac`, else `NONE`. *)
  val toRatOpt : gen -> Rational.t option

  (* `toRealBall (c, g)` converts numeric `g` into a `RealBall.t` at `#bitPrec c` bits. *)
  val toRealBall : ctx * gen -> RealBall.t

  (* `toComplexBall (c, g)` converts numeric `g` into a `ComplexBall.t` at `#bitPrec c` bits. *)
  val toComplexBall : ctx * gen -> ComplexBall.t
end
```

#### `lib/compat/pari/pari_sig.sml`

```sml
(* Complete shallow PARI/GP 2.19.1 mathematical compatibility facade.
   Every one of the 1101 in-scope mathematical GP functions is
   exposed as a thin shallow call into Rune's strongly typed `lib/math/*`
   libraries over `PariGen.ctx` and `PariGen.gen`.

   No library under `lib/` may ever depend on `lib/compat/*`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP 2.19.1 complete mathematical user API. *)
signature PARI =
sig
  (* Argument list passed to a GP function (`[a1, a2, ...]`, matching GP's optional trailing arguments and flags). *)
  type args = PariGen.gen list

  (* ---- Algebras (80 functions) ---- *)

  (* `algadd ctx args` invokes PARI/GP `algadd` via `lib/math/csa` `AssocAlg (algadd)`.

     Equivalents: PARI/GP `algadd`. *)
  val algadd : PariGen.ctx -> args -> PariGen.gen

  (* `algalgtobasis ctx args` invokes PARI/GP `algalgtobasis` via `lib/math/csa` `CsAlg (algalgtobasis)`.

     Equivalents: PARI/GP `algalgtobasis`. *)
  val algalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `algaut ctx args` invokes PARI/GP `algaut` via `lib/math/csa` `CsAlg (algaut)`.

     Equivalents: PARI/GP `algaut`. *)
  val algaut : PariGen.ctx -> args -> PariGen.gen

  (* `algb ctx args` invokes PARI/GP `algb` via `lib/math/csa` `CsAlg (algb)`.

     Equivalents: PARI/GP `algb`. *)
  val algb : PariGen.ctx -> args -> PariGen.gen

  (* `algbasis ctx args` invokes PARI/GP `algbasis` via `lib/math/csa` `CsAlg (algbasis)`.

     Equivalents: PARI/GP `algbasis`. *)
  val algbasis : PariGen.ctx -> args -> PariGen.gen

  (* `algbasistoalg ctx args` invokes PARI/GP `algbasistoalg` via `lib/math/csa` `CsAlg (algbasistoalg)`.

     Equivalents: PARI/GP `algbasistoalg`. *)
  val algbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `algbasistoquat ctx args` invokes PARI/GP `algbasistoquat` via `lib/math/csa` `CsAlg (algbasistoquat)`.

     Equivalents: PARI/GP `algbasistoquat`. *)
  val algbasistoquat : PariGen.ctx -> args -> PariGen.gen

  (* `algcenter ctx args` invokes PARI/GP `algcenter` via `lib/math/csa` `AssocAlg (algcenter)`.

     Equivalents: PARI/GP `algcenter`. *)
  val algcenter : PariGen.ctx -> args -> PariGen.gen

  (* `algcentralproj ctx args` invokes PARI/GP `algcentralproj` via `lib/math/csa` `AssocAlg (algcentralproj)`.

     Equivalents: PARI/GP `algcentralproj`. *)
  val algcentralproj : PariGen.ctx -> args -> PariGen.gen

  (* `algchar ctx args` invokes PARI/GP `algchar` via `lib/math/csa` `AssocAlg (algchar)`.

     Equivalents: PARI/GP `algchar`. *)
  val algchar : PariGen.ctx -> args -> PariGen.gen

  (* `algcharpoly ctx args` invokes PARI/GP `algcharpoly` via `lib/math/csa` `AssocAlg (algcharpoly)`.

     Equivalents: PARI/GP `algcharpoly`. *)
  val algcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `algdegree ctx args` invokes PARI/GP `algdegree` via `lib/math/csa` `CsAlg (algdegree)`.

     Equivalents: PARI/GP `algdegree`. *)
  val algdegree : PariGen.ctx -> args -> PariGen.gen

  (* `algdim ctx args` invokes PARI/GP `algdim` via `lib/math/csa` `AssocAlg (algdim)`.

     Equivalents: PARI/GP `algdim`. *)
  val algdim : PariGen.ctx -> args -> PariGen.gen

  (* `algdisc ctx args` invokes PARI/GP `algdisc` via `lib/math/csa` `CsAlg (algdisc)`.

     Equivalents: PARI/GP `algdisc`. *)
  val algdisc : PariGen.ctx -> args -> PariGen.gen

  (* `algdivl ctx args` invokes PARI/GP `algdivl` via `lib/math/csa` `AssocAlg (algdivl)`.

     Equivalents: PARI/GP `algdivl`. *)
  val algdivl : PariGen.ctx -> args -> PariGen.gen

  (* `algdivr ctx args` invokes PARI/GP `algdivr` via `lib/math/csa` `AssocAlg (algdivr)`.

     Equivalents: PARI/GP `algdivr`. *)
  val algdivr : PariGen.ctx -> args -> PariGen.gen

  (* `algeichlerbasis ctx args` invokes PARI/GP `algeichlerbasis` via `lib/math/csa` `CsAlg (algeichlerbasis)`.

     Equivalents: PARI/GP `algeichlerbasis`. *)
  val algeichlerbasis : PariGen.ctx -> args -> PariGen.gen

  (* `algeltfromnf ctx args` invokes PARI/GP `algeltfromnf` via `lib/math/csa` `CsAlg (algeltfromnf)`.

     Equivalents: PARI/GP `algeltfromnf`. *)
  val algeltfromnf : PariGen.ctx -> args -> PariGen.gen

  (* `alggroup ctx args` invokes PARI/GP `alggroup` via `lib/math/csa` `AssocAlg (alggroup)`.

     Equivalents: PARI/GP `alggroup`. *)
  val alggroup : PariGen.ctx -> args -> PariGen.gen

  (* `alggroupcenter ctx args` invokes PARI/GP `alggroupcenter` via `lib/math/csa` `AssocAlg (alggroupcenter)`.

     Equivalents: PARI/GP `alggroupcenter`. *)
  val alggroupcenter : PariGen.ctx -> args -> PariGen.gen

  (* `alghasse ctx args` invokes PARI/GP `alghasse` via `lib/math/csa` `CsAlg (alghasse)`.

     Equivalents: PARI/GP `alghasse`. *)
  val alghasse : PariGen.ctx -> args -> PariGen.gen

  (* `alghassef ctx args` invokes PARI/GP `alghassef` via `lib/math/csa` `CsAlg (alghassef)`.

     Equivalents: PARI/GP `alghassef`. *)
  val alghassef : PariGen.ctx -> args -> PariGen.gen

  (* `alghassei ctx args` invokes PARI/GP `alghassei` via `lib/math/csa` `CsAlg (alghassei)`.

     Equivalents: PARI/GP `alghassei`. *)
  val alghassei : PariGen.ctx -> args -> PariGen.gen

  (* `algindex ctx args` invokes PARI/GP `algindex` via `lib/math/csa` `CsAlg (algindex)`.

     Equivalents: PARI/GP `algindex`. *)
  val algindex : PariGen.ctx -> args -> PariGen.gen

  (* `alginit ctx args` invokes PARI/GP `alginit` via `lib/math/csa` `CsAlg (alginit)`.

     Equivalents: PARI/GP `alginit`. *)
  val alginit : PariGen.ctx -> args -> PariGen.gen

  (* `alginv ctx args` invokes PARI/GP `alginv` via `lib/math/csa` `AssocAlg (alginv)`.

     Equivalents: PARI/GP `alginv`. *)
  val alginv : PariGen.ctx -> args -> PariGen.gen

  (* `alginvbasis ctx args` invokes PARI/GP `alginvbasis` via `lib/math/csa` `CsAlg (alginvbasis)`.

     Equivalents: PARI/GP `alginvbasis`. *)
  val alginvbasis : PariGen.ctx -> args -> PariGen.gen

  (* `alginvol ctx args` invokes PARI/GP `alginvol` via `lib/math/csa` `AssocAlg (alginvol)`.

     Equivalents: PARI/GP `alginvol`. *)
  val alginvol : PariGen.ctx -> args -> PariGen.gen

  (* `algisassociative ctx args` invokes PARI/GP `algisassociative` via `lib/math/csa` `AssocAlg (algisassociative)`.

     Equivalents: PARI/GP `algisassociative`. *)
  val algisassociative : PariGen.ctx -> args -> PariGen.gen

  (* `algiscommutative ctx args` invokes PARI/GP `algiscommutative` via `lib/math/csa` `AssocAlg (algiscommutative)`.

     Equivalents: PARI/GP `algiscommutative`. *)
  val algiscommutative : PariGen.ctx -> args -> PariGen.gen

  (* `algisdivision ctx args` invokes PARI/GP `algisdivision` via `lib/math/csa` `AssocAlg (algisdivision)`.

     Equivalents: PARI/GP `algisdivision`. *)
  val algisdivision : PariGen.ctx -> args -> PariGen.gen

  (* `algisdivl ctx args` invokes PARI/GP `algisdivl` via `lib/math/csa` `AssocAlg (algisdivl)`.

     Equivalents: PARI/GP `algisdivl`. *)
  val algisdivl : PariGen.ctx -> args -> PariGen.gen

  (* `algisinv ctx args` invokes PARI/GP `algisinv` via `lib/math/csa` `AssocAlg (algisinv)`.

     Equivalents: PARI/GP `algisinv`. *)
  val algisinv : PariGen.ctx -> args -> PariGen.gen

  (* `algisisom ctx args` invokes PARI/GP `algisisom` via `lib/math/csa` `AssocAlg (algisisom)`.

     Equivalents: PARI/GP `algisisom`. *)
  val algisisom : PariGen.ctx -> args -> PariGen.gen

  (* `algisquatalg ctx args` invokes PARI/GP `algisquatalg` via `lib/math/csa` `CsAlg (algisquatalg)`.

     Equivalents: PARI/GP `algisquatalg`. *)
  val algisquatalg : PariGen.ctx -> args -> PariGen.gen

  (* `algisramified ctx args` invokes PARI/GP `algisramified` via `lib/math/csa` `CsAlg (algisramified)`.

     Equivalents: PARI/GP `algisramified`. *)
  val algisramified : PariGen.ctx -> args -> PariGen.gen

  (* `algissemisimple ctx args` invokes PARI/GP `algissemisimple` via `lib/math/csa` `AssocAlg (algissemisimple)`.

     Equivalents: PARI/GP `algissemisimple`. *)
  val algissemisimple : PariGen.ctx -> args -> PariGen.gen

  (* `algissimple ctx args` invokes PARI/GP `algissimple` via `lib/math/csa` `AssocAlg (algissimple)`.

     Equivalents: PARI/GP `algissimple`. *)
  val algissimple : PariGen.ctx -> args -> PariGen.gen

  (* `algissplit ctx args` invokes PARI/GP `algissplit` via `lib/math/csa` `CsAlg (algissplit)`.

     Equivalents: PARI/GP `algissplit`. *)
  val algissplit : PariGen.ctx -> args -> PariGen.gen

  (* `alglatadd ctx args` invokes PARI/GP `alglatadd` via `lib/math/csa` `CsAlg (alglatadd)`.

     Equivalents: PARI/GP `alglatadd`. *)
  val alglatadd : PariGen.ctx -> args -> PariGen.gen

  (* `alglatcontains ctx args` invokes PARI/GP `alglatcontains` via `lib/math/csa` `CsAlg (alglatcontains)`.

     Equivalents: PARI/GP `alglatcontains`. *)
  val alglatcontains : PariGen.ctx -> args -> PariGen.gen

  (* `alglatelement ctx args` invokes PARI/GP `alglatelement` via `lib/math/csa` `CsAlg (alglatelement)`.

     Equivalents: PARI/GP `alglatelement`. *)
  val alglatelement : PariGen.ctx -> args -> PariGen.gen

  (* `alglathnf ctx args` invokes PARI/GP `alglathnf` via `lib/math/csa` `CsAlg (alglathnf)`.

     Equivalents: PARI/GP `alglathnf`. *)
  val alglathnf : PariGen.ctx -> args -> PariGen.gen

  (* `alglatindex ctx args` invokes PARI/GP `alglatindex` via `lib/math/csa` `CsAlg (alglatindex)`.

     Equivalents: PARI/GP `alglatindex`. *)
  val alglatindex : PariGen.ctx -> args -> PariGen.gen

  (* `alglatinter ctx args` invokes PARI/GP `alglatinter` via `lib/math/csa` `CsAlg (alglatinter)`.

     Equivalents: PARI/GP `alglatinter`. *)
  val alglatinter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatlefttransporter ctx args` invokes PARI/GP `alglatlefttransporter` via `lib/math/csa` `CsAlg (alglatlefttransporter)`.

     Equivalents: PARI/GP `alglatlefttransporter`. *)
  val alglatlefttransporter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatmul ctx args` invokes PARI/GP `alglatmul` via `lib/math/csa` `CsAlg (alglatmul)`.

     Equivalents: PARI/GP `alglatmul`. *)
  val alglatmul : PariGen.ctx -> args -> PariGen.gen

  (* `alglatrighttransporter ctx args` invokes PARI/GP `alglatrighttransporter` via `lib/math/csa` `CsAlg (alglatrighttransporter)`.

     Equivalents: PARI/GP `alglatrighttransporter`. *)
  val alglatrighttransporter : PariGen.ctx -> args -> PariGen.gen

  (* `alglatsubset ctx args` invokes PARI/GP `alglatsubset` via `lib/math/csa` `CsAlg (alglatsubset)`.

     Equivalents: PARI/GP `alglatsubset`. *)
  val alglatsubset : PariGen.ctx -> args -> PariGen.gen

  (* `algmakeintegral ctx args` invokes PARI/GP `algmakeintegral` via `lib/math/csa` `CsAlg (algmakeintegral)`.

     Equivalents: PARI/GP `algmakeintegral`. *)
  val algmakeintegral : PariGen.ctx -> args -> PariGen.gen

  (* `algmodpr ctx args` invokes PARI/GP `algmodpr` via `lib/math/csa` `CsAlg (algmodpr)`.

     Equivalents: PARI/GP `algmodpr`. *)
  val algmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `algmodprinit ctx args` invokes PARI/GP `algmodprinit` via `lib/math/csa` `CsAlg (algmodprinit)`.

     Equivalents: PARI/GP `algmodprinit`. *)
  val algmodprinit : PariGen.ctx -> args -> PariGen.gen

  (* `algmodprlift ctx args` invokes PARI/GP `algmodprlift` via `lib/math/csa` `CsAlg (algmodprlift)`.

     Equivalents: PARI/GP `algmodprlift`. *)
  val algmodprlift : PariGen.ctx -> args -> PariGen.gen

  (* `algmul ctx args` invokes PARI/GP `algmul` via `lib/math/csa` `AssocAlg (algmul)`.

     Equivalents: PARI/GP `algmul`. *)
  val algmul : PariGen.ctx -> args -> PariGen.gen

  (* `algmultable ctx args` invokes PARI/GP `algmultable` via `lib/math/csa` `AssocAlg (algmultable)`.

     Equivalents: PARI/GP `algmultable`. *)
  val algmultable : PariGen.ctx -> args -> PariGen.gen

  (* `algneg ctx args` invokes PARI/GP `algneg` via `lib/math/csa` `AssocAlg (algneg)`.

     Equivalents: PARI/GP `algneg`. *)
  val algneg : PariGen.ctx -> args -> PariGen.gen

  (* `algnewprec ctx args` invokes PARI/GP `algnewprec` via `lib/math/csa` `CsAlg (algnewprec)`.

     Equivalents: PARI/GP `algnewprec`. *)
  val algnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `algnorm ctx args` invokes PARI/GP `algnorm` via `lib/math/csa` `AssocAlg (algnorm)`.

     Equivalents: PARI/GP `algnorm`. *)
  val algnorm : PariGen.ctx -> args -> PariGen.gen

  (* `algpoleval ctx args` invokes PARI/GP `algpoleval` via `lib/math/csa` `AssocAlg (algpoleval)`.

     Equivalents: PARI/GP `algpoleval`. *)
  val algpoleval : PariGen.ctx -> args -> PariGen.gen

  (* `algpow ctx args` invokes PARI/GP `algpow` via `lib/math/csa` `AssocAlg (algpow)`.

     Equivalents: PARI/GP `algpow`. *)
  val algpow : PariGen.ctx -> args -> PariGen.gen

  (* `algprimesubalg ctx args` invokes PARI/GP `algprimesubalg` via `lib/math/csa` `AssocAlg (algprimesubalg)`.

     Equivalents: PARI/GP `algprimesubalg`. *)
  val algprimesubalg : PariGen.ctx -> args -> PariGen.gen

  (* `algquattobasis ctx args` invokes PARI/GP `algquattobasis` via `lib/math/csa` `CsAlg (algquattobasis)`.

     Equivalents: PARI/GP `algquattobasis`. *)
  val algquattobasis : PariGen.ctx -> args -> PariGen.gen

  (* `algquotient ctx args` invokes PARI/GP `algquotient` via `lib/math/csa` `AssocAlg (algquotient)`.

     Equivalents: PARI/GP `algquotient`. *)
  val algquotient : PariGen.ctx -> args -> PariGen.gen

  (* `algradical ctx args` invokes PARI/GP `algradical` via `lib/math/csa` `AssocAlg (algradical)`.

     Equivalents: PARI/GP `algradical`. *)
  val algradical : PariGen.ctx -> args -> PariGen.gen

  (* `algramifiedplaces ctx args` invokes PARI/GP `algramifiedplaces` via `lib/math/csa` `CsAlg (algramifiedplaces)`.

     Equivalents: PARI/GP `algramifiedplaces`. *)
  val algramifiedplaces : PariGen.ctx -> args -> PariGen.gen

  (* `algrandom ctx args` invokes PARI/GP `algrandom` via `lib/math/csa` `AssocAlg (algrandom)`.

     Equivalents: PARI/GP `algrandom`. *)
  val algrandom : PariGen.ctx -> args -> PariGen.gen

  (* `algrelmultable ctx args` invokes PARI/GP `algrelmultable` via `lib/math/csa` `CsAlg (algrelmultable)`.

     Equivalents: PARI/GP `algrelmultable`. *)
  val algrelmultable : PariGen.ctx -> args -> PariGen.gen

  (* `algsimpledec ctx args` invokes PARI/GP `algsimpledec` via `lib/math/csa` `AssocAlg (algsimpledec)`.

     Equivalents: PARI/GP `algsimpledec`. *)
  val algsimpledec : PariGen.ctx -> args -> PariGen.gen

  (* `algskolemnoether ctx args` invokes PARI/GP `algskolemnoether` via `lib/math/csa` `CsAlg (algskolemnoether)`.

     Equivalents: PARI/GP `algskolemnoether`. *)
  val algskolemnoether : PariGen.ctx -> args -> PariGen.gen

  (* `algsplit ctx args` invokes PARI/GP `algsplit` via `lib/math/csa` `CsAlg (algsplit)`.

     Equivalents: PARI/GP `algsplit`. *)
  val algsplit : PariGen.ctx -> args -> PariGen.gen

  (* `algsplittingdata ctx args` invokes PARI/GP `algsplittingdata` via `lib/math/csa` `CsAlg (algsplittingdata)`.

     Equivalents: PARI/GP `algsplittingdata`. *)
  val algsplittingdata : PariGen.ctx -> args -> PariGen.gen

  (* `algsplittingfield ctx args` invokes PARI/GP `algsplittingfield` via `lib/math/csa` `CsAlg (algsplittingfield)`.

     Equivalents: PARI/GP `algsplittingfield`. *)
  val algsplittingfield : PariGen.ctx -> args -> PariGen.gen

  (* `algsqr ctx args` invokes PARI/GP `algsqr` via `lib/math/csa` `AssocAlg (algsqr)`.

     Equivalents: PARI/GP `algsqr`. *)
  val algsqr : PariGen.ctx -> args -> PariGen.gen

  (* `algsub ctx args` invokes PARI/GP `algsub` via `lib/math/csa` `AssocAlg (algsub)`.

     Equivalents: PARI/GP `algsub`. *)
  val algsub : PariGen.ctx -> args -> PariGen.gen

  (* `algsubalg ctx args` invokes PARI/GP `algsubalg` via `lib/math/csa` `AssocAlg (algsubalg)`.

     Equivalents: PARI/GP `algsubalg`. *)
  val algsubalg : PariGen.ctx -> args -> PariGen.gen

  (* `algtableinit ctx args` invokes PARI/GP `algtableinit` via `lib/math/csa` `AssocAlg (algtableinit)`.

     Equivalents: PARI/GP `algtableinit`. *)
  val algtableinit : PariGen.ctx -> args -> PariGen.gen

  (* `algtensor ctx args` invokes PARI/GP `algtensor` via `lib/math/csa` `AssocAlg (algtensor)`.

     Equivalents: PARI/GP `algtensor`. *)
  val algtensor : PariGen.ctx -> args -> PariGen.gen

  (* `algtomatrix ctx args` invokes PARI/GP `algtomatrix` via `lib/math/csa` `AssocAlg (algtomatrix)`.

     Equivalents: PARI/GP `algtomatrix`. *)
  val algtomatrix : PariGen.ctx -> args -> PariGen.gen

  (* `algtrace ctx args` invokes PARI/GP `algtrace` via `lib/math/csa` `AssocAlg (algtrace)`.

     Equivalents: PARI/GP `algtrace`. *)
  val algtrace : PariGen.ctx -> args -> PariGen.gen

  (* `algtype ctx args` invokes PARI/GP `algtype` via `lib/math/csa` `AssocAlg (algtype)`.

     Equivalents: PARI/GP `algtype`. *)
  val algtype : PariGen.ctx -> args -> PariGen.gen

  (* ---- Combinatorics (21 functions) ---- *)

  (* `bernfrac ctx args` invokes PARI/GP `bernfrac` via `lib/math/nt` `Comb (bernfrac)`.

     Equivalents: PARI/GP `bernfrac`. *)
  val bernfrac : PariGen.ctx -> args -> PariGen.gen

  (* `bernpol ctx args` invokes PARI/GP `bernpol` via `lib/math/poly` `SpecialPoly (bernpol)`.

     Equivalents: PARI/GP `bernpol`. *)
  val bernpol : PariGen.ctx -> args -> PariGen.gen

  (* `bernreal ctx args` invokes PARI/GP `bernreal` via `lib/math/nt` `Comb (bernreal)`.

     Equivalents: PARI/GP `bernreal`. *)
  val bernreal : PariGen.ctx -> args -> PariGen.gen

  (* `bernvec ctx args` invokes PARI/GP `bernvec` via `lib/math/nt` `Comb (bernvec)`.

     Equivalents: PARI/GP `bernvec`. *)
  val bernvec : PariGen.ctx -> args -> PariGen.gen

  (* `binomial ctx args` invokes PARI/GP `binomial` via `lib/math/nt` `Comb (binomial)`.

     Equivalents: PARI/GP `binomial`. *)
  val binomial : PariGen.ctx -> args -> PariGen.gen

  (* `eulerfrac ctx args` invokes PARI/GP `eulerfrac` via `lib/math/nt` `Comb (eulerfrac)`.

     Equivalents: PARI/GP `eulerfrac`. *)
  val eulerfrac : PariGen.ctx -> args -> PariGen.gen

  (* `eulerianpol ctx args` invokes PARI/GP `eulerianpol` via `lib/math/poly` `SpecialPoly (eulerianpol)`.

     Equivalents: PARI/GP `eulerianpol`. *)
  val eulerianpol : PariGen.ctx -> args -> PariGen.gen

  (* `eulerpol ctx args` invokes PARI/GP `eulerpol` via `lib/math/poly` `SpecialPoly (eulerpol)`.

     Equivalents: PARI/GP `eulerpol`. *)
  val eulerpol : PariGen.ctx -> args -> PariGen.gen

  (* `eulerreal ctx args` invokes PARI/GP `eulerreal` via `lib/math/nt` `Comb (eulerreal)`.

     Equivalents: PARI/GP `eulerreal`. *)
  val eulerreal : PariGen.ctx -> args -> PariGen.gen

  (* `eulervec ctx args` invokes PARI/GP `eulervec` via `lib/math/nt` `Comb (eulervec)`.

     Equivalents: PARI/GP `eulervec`. *)
  val eulervec : PariGen.ctx -> args -> PariGen.gen

  (* `fibonacci ctx args` invokes PARI/GP `fibonacci` via `lib/math/nt` `Comb (fibonacci)`.

     Equivalents: PARI/GP `fibonacci`. *)
  val fibonacci : PariGen.ctx -> args -> PariGen.gen

  (* `hammingweight ctx args` invokes PARI/GP `hammingweight` via `lib/math/algebra` `MathBits.hammingweight`.

     Equivalents: PARI/GP `hammingweight`. *)
  val hammingweight : PariGen.ctx -> args -> PariGen.gen

  (* `harmonic ctx args` invokes PARI/GP `harmonic` via `lib/math/nt` `Comb (harmonic)`.

     Equivalents: PARI/GP `harmonic`. *)
  val harmonic : PariGen.ctx -> args -> PariGen.gen

  (* `numbpart ctx args` invokes PARI/GP `numbpart` via `lib/math/nt` `Comb (numbpart)`.

     Equivalents: PARI/GP `numbpart`. *)
  val numbpart : PariGen.ctx -> args -> PariGen.gen

  (* `numtoperm ctx args` invokes PARI/GP `numtoperm` via `lib/math/algebra` `Perm (numtoperm)`.

     Equivalents: PARI/GP `numtoperm`. *)
  val numtoperm : PariGen.ctx -> args -> PariGen.gen

  (* `partitions ctx args` invokes PARI/GP `partitions` via `lib/math/nt` `Comb (partitions)`.

     Equivalents: PARI/GP `partitions`. *)
  val partitions : PariGen.ctx -> args -> PariGen.gen

  (* `permcycles ctx args` invokes PARI/GP `permcycles` via `lib/math/algebra` `Perm (permcycles)`.

     Equivalents: PARI/GP `permcycles`. *)
  val permcycles : PariGen.ctx -> args -> PariGen.gen

  (* `permorder ctx args` invokes PARI/GP `permorder` via `lib/math/algebra` `Perm (permorder)`.

     Equivalents: PARI/GP `permorder`. *)
  val permorder : PariGen.ctx -> args -> PariGen.gen

  (* `permsign ctx args` invokes PARI/GP `permsign` via `lib/math/algebra` `Perm (permsign)`.

     Equivalents: PARI/GP `permsign`. *)
  val permsign : PariGen.ctx -> args -> PariGen.gen

  (* `permtonum ctx args` invokes PARI/GP `permtonum` via `lib/math/algebra` `Perm (permtonum)`.

     Equivalents: PARI/GP `permtonum`. *)
  val permtonum : PariGen.ctx -> args -> PariGen.gen

  (* `stirling ctx args` invokes PARI/GP `stirling` via `lib/math/nt` `Comb (stirling)`.

     Equivalents: PARI/GP `stirling`. *)
  val stirling : PariGen.ctx -> args -> PariGen.gen

  (* ---- Conversions (63 functions) ---- *)

  (* `Col ctx args` invokes PARI/GP `Col` via `lib/compat/pari` `PariGen container/conversion (Col)`.

     Equivalents: PARI/GP `Col`. *)
  val Col : PariGen.ctx -> args -> PariGen.gen

  (* `Colrev ctx args` invokes PARI/GP `Colrev` via `lib/compat/pari` `PariGen container/conversion (Colrev)`.

     Equivalents: PARI/GP `Colrev`. *)
  val Colrev : PariGen.ctx -> args -> PariGen.gen

  (* `List ctx args` invokes PARI/GP `List` via `lib/compat/pari` `PariGen container/conversion (List)`.

     Equivalents: PARI/GP `List`. *)
  val List : PariGen.ctx -> args -> PariGen.gen

  (* `Map ctx args` invokes PARI/GP `Map` via `lib/compat/pari` `PariGen container/conversion (Map)`.

     Equivalents: PARI/GP `Map`. *)
  val Map : PariGen.ctx -> args -> PariGen.gen

  (* `Mat ctx args` invokes PARI/GP `Mat` via `lib/compat/pari` `PariGen container/conversion (Mat)`.

     Equivalents: PARI/GP `Mat`. *)
  val Mat : PariGen.ctx -> args -> PariGen.gen

  (* `Mod ctx args` invokes PARI/GP `Mod` via `lib/math/algebra` `Zn (Mod)`.

     Equivalents: PARI/GP `Mod`. *)
  val Mod : PariGen.ctx -> args -> PariGen.gen

  (* `Pol ctx args` invokes PARI/GP `Pol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Pol)`.

     Equivalents: PARI/GP `Pol`. *)
  val Pol : PariGen.ctx -> args -> PariGen.gen

  (* `Polrev ctx args` invokes PARI/GP `Polrev` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Polrev)`.

     Equivalents: PARI/GP `Polrev`. *)
  val Polrev : PariGen.ctx -> args -> PariGen.gen

  (* `Qfb ctx args` invokes PARI/GP `Qfb` via `lib/math/nt` `Qfb.make`.

     Equivalents: PARI/GP `Qfb`. *)
  val Qfb : PariGen.ctx -> args -> PariGen.gen

  (* `Ser ctx args` invokes PARI/GP `Ser` via `lib/math/poly` `PowerSeries (Ser)`.

     Equivalents: PARI/GP `Ser`. *)
  val Ser : PariGen.ctx -> args -> PariGen.gen

  (* `Set ctx args` invokes PARI/GP `Set` via `lib/compat/pari` `PariGen container/conversion (Set)`.

     Equivalents: PARI/GP `Set`. *)
  val Set : PariGen.ctx -> args -> PariGen.gen

  (* `Str ctx args` invokes PARI/GP `Str` via `lib/compat/pari` `PariGen container/conversion (Str)`.

     Equivalents: PARI/GP `Str`. *)
  val Str : PariGen.ctx -> args -> PariGen.gen

  (* `Vec ctx args` invokes PARI/GP `Vec` via `lib/compat/pari` `PariGen container/conversion (Vec)`.

     Equivalents: PARI/GP `Vec`. *)
  val Vec : PariGen.ctx -> args -> PariGen.gen

  (* `Vecrev ctx args` invokes PARI/GP `Vecrev` via `lib/compat/pari` `PariGen container/conversion (Vecrev)`.

     Equivalents: PARI/GP `Vecrev`. *)
  val Vecrev : PariGen.ctx -> args -> PariGen.gen

  (* `Vecsmall ctx args` invokes PARI/GP `Vecsmall` via `lib/compat/pari` `PariGen container/conversion (Vecsmall)`.

     Equivalents: PARI/GP `Vecsmall`. *)
  val Vecsmall : PariGen.ctx -> args -> PariGen.gen

  (* `binary ctx args` invokes PARI/GP `binary` via `lib/math/algebra` `MathBits (binary)`.

     Equivalents: PARI/GP `binary`. *)
  val binary : PariGen.ctx -> args -> PariGen.gen

  (* `bitand ctx args` invokes PARI/GP `bitand` via `lib/math/algebra` `MathBits (bitand)`.

     Equivalents: PARI/GP `bitand`. *)
  val bitand : PariGen.ctx -> args -> PariGen.gen

  (* `bitclear ctx args` invokes PARI/GP `bitclear` via `lib/math/algebra` `MathBits (bitclear)`.

     Equivalents: PARI/GP `bitclear`. *)
  val bitclear : PariGen.ctx -> args -> PariGen.gen

  (* `bitflip ctx args` invokes PARI/GP `bitflip` via `lib/math/algebra` `MathBits (bitflip)`.

     Equivalents: PARI/GP `bitflip`. *)
  val bitflip : PariGen.ctx -> args -> PariGen.gen

  (* `bitneg ctx args` invokes PARI/GP `bitneg` via `lib/math/algebra` `MathBits (bitneg)`.

     Equivalents: PARI/GP `bitneg`. *)
  val bitneg : PariGen.ctx -> args -> PariGen.gen

  (* `bitnegimply ctx args` invokes PARI/GP `bitnegimply` via `lib/math/algebra` `MathBits (bitnegimply)`.

     Equivalents: PARI/GP `bitnegimply`. *)
  val bitnegimply : PariGen.ctx -> args -> PariGen.gen

  (* `bitor ctx args` invokes PARI/GP `bitor` via `lib/math/algebra` `MathBits (bitor)`.

     Equivalents: PARI/GP `bitor`. *)
  val bitor : PariGen.ctx -> args -> PariGen.gen

  (* `bitprecision ctx args` invokes PARI/GP `bitprecision` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (bitprecision)`.

     Equivalents: PARI/GP `bitprecision`. *)
  val bitprecision : PariGen.ctx -> args -> PariGen.gen

  (* `bitset ctx args` invokes PARI/GP `bitset` via `lib/math/algebra` `MathBits (bitset)`.

     Equivalents: PARI/GP `bitset`. *)
  val bitset : PariGen.ctx -> args -> PariGen.gen

  (* `bittest ctx args` invokes PARI/GP `bittest` via `lib/math/algebra` `MathBits (bittest)`.

     Equivalents: PARI/GP `bittest`. *)
  val bittest : PariGen.ctx -> args -> PariGen.gen

  (* `bitxor ctx args` invokes PARI/GP `bitxor` via `lib/math/algebra` `MathBits (bitxor)`.

     Equivalents: PARI/GP `bitxor`. *)
  val bitxor : PariGen.ctx -> args -> PariGen.gen

  (* `ceil ctx args` invokes PARI/GP `ceil` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (ceil)`.

     Equivalents: PARI/GP `ceil`. *)
  val ceil : PariGen.ctx -> args -> PariGen.gen

  (* `centerlift ctx args` invokes PARI/GP `centerlift` via `lib/math/algebra` `Zn (centerlift)`.

     Equivalents: PARI/GP `centerlift`. *)
  val centerlift : PariGen.ctx -> args -> PariGen.gen

  (* `characteristic ctx args` invokes PARI/GP `characteristic` via `lib/math/algebra` `Zn (characteristic)`.

     Equivalents: PARI/GP `characteristic`. *)
  val characteristic : PariGen.ctx -> args -> PariGen.gen

  (* `component ctx args` invokes PARI/GP `component` via `lib/compat/pari` `PariGen container/conversion (component)`.

     Equivalents: PARI/GP `component`. *)
  val component : PariGen.ctx -> args -> PariGen.gen

  (* `conj ctx args` invokes PARI/GP `conj` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (conj)`.

     Equivalents: PARI/GP `conj`. *)
  val conj : PariGen.ctx -> args -> PariGen.gen

  (* `conjvec ctx args` invokes PARI/GP `conjvec` via `lib/math/nf` `Nf.eltEmbed`.

     Equivalents: PARI/GP `conjvec`. *)
  val conjvec : PariGen.ctx -> args -> PariGen.gen

  (* `denominator ctx args` invokes PARI/GP `denominator` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (denominator)`.

     Equivalents: PARI/GP `denominator`. *)
  val denominator : PariGen.ctx -> args -> PariGen.gen

  (* `digits ctx args` invokes PARI/GP `digits` via `lib/math/algebra` `MathBits (digits)`.

     Equivalents: PARI/GP `digits`. *)
  val digits : PariGen.ctx -> args -> PariGen.gen

  (* `exponent ctx args` invokes PARI/GP `exponent` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (exponent)`.

     Equivalents: PARI/GP `exponent`. *)
  val exponent : PariGen.ctx -> args -> PariGen.gen

  (* `floor ctx args` invokes PARI/GP `floor` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (floor)`.

     Equivalents: PARI/GP `floor`. *)
  val floor : PariGen.ctx -> args -> PariGen.gen

  (* `frac ctx args` invokes PARI/GP `frac` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (frac)`.

     Equivalents: PARI/GP `frac`. *)
  val frac : PariGen.ctx -> args -> PariGen.gen

  (* `fromdigits ctx args` invokes PARI/GP `fromdigits` via `lib/math/algebra` `MathBits (fromdigits)`.

     Equivalents: PARI/GP `fromdigits`. *)
  val fromdigits : PariGen.ctx -> args -> PariGen.gen

  (* `imag ctx args` invokes PARI/GP `imag` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (imag)`.

     Equivalents: PARI/GP `imag`. *)
  val imag : PariGen.ctx -> args -> PariGen.gen

  (* `length ctx args` invokes PARI/GP `length` via `lib/compat/pari` `PariGen container/conversion (length)`.

     Equivalents: PARI/GP `length`. *)
  val length : PariGen.ctx -> args -> PariGen.gen

  (* `lift ctx args` invokes PARI/GP `lift` via `lib/math/algebra` `Zn (lift)`.

     Equivalents: PARI/GP `lift`. *)
  val lift : PariGen.ctx -> args -> PariGen.gen

  (* `liftall ctx args` invokes PARI/GP `liftall` via `lib/compat/pari` `PariGen container/conversion (liftall)`.

     Equivalents: PARI/GP `liftall`. *)
  val liftall : PariGen.ctx -> args -> PariGen.gen

  (* `liftint ctx args` invokes PARI/GP `liftint` via `lib/math/algebra` `Zn (liftint)`.

     Equivalents: PARI/GP `liftint`. *)
  val liftint : PariGen.ctx -> args -> PariGen.gen

  (* `liftpol ctx args` invokes PARI/GP `liftpol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (liftpol)`.

     Equivalents: PARI/GP `liftpol`. *)
  val liftpol : PariGen.ctx -> args -> PariGen.gen

  (* `norm ctx args` invokes PARI/GP `norm` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (norm)`.

     Equivalents: PARI/GP `norm`. *)
  val norm : PariGen.ctx -> args -> PariGen.gen

  (* `numerator ctx args` invokes PARI/GP `numerator` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (numerator)`.

     Equivalents: PARI/GP `numerator`. *)
  val numerator : PariGen.ctx -> args -> PariGen.gen

  (* `oo ctx args` invokes PARI/GP `oo` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (oo)`.

     Equivalents: PARI/GP `oo`. *)
  val oo : PariGen.ctx -> args -> PariGen.gen

  (* `padicprec ctx args` invokes PARI/GP `padicprec` via `lib/math/padic` `Padic.relPrec`.

     Equivalents: PARI/GP `padicprec`. *)
  val padicprec : PariGen.ctx -> args -> PariGen.gen

  (* `precision ctx args` invokes PARI/GP `precision` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (precision)`.

     Equivalents: PARI/GP `precision`. *)
  val precision : PariGen.ctx -> args -> PariGen.gen

  (* `random ctx args` invokes PARI/GP `random` via `lib/compat/pari` `PariGen container/conversion (random)`.

     Equivalents: PARI/GP `random`. *)
  val random : PariGen.ctx -> args -> PariGen.gen

  (* `real ctx args` invokes PARI/GP `real` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (real)`.

     Equivalents: PARI/GP `real`. *)
  val real : PariGen.ctx -> args -> PariGen.gen

  (* `round ctx args` invokes PARI/GP `round` via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (round)`.

     Equivalents: PARI/GP `round`. *)
  val round : PariGen.ctx -> args -> PariGen.gen

  (* `serchop ctx args` invokes PARI/GP `serchop` via `lib/math/poly` `PowerSeries (serchop)`.

     Equivalents: PARI/GP `serchop`. *)
  val serchop : PariGen.ctx -> args -> PariGen.gen

  (* `serprec ctx args` invokes PARI/GP `serprec` via `lib/math/poly` `PowerSeries (serprec)`.

     Equivalents: PARI/GP `serprec`. *)
  val serprec : PariGen.ctx -> args -> PariGen.gen

  (* `simplify ctx args` invokes PARI/GP `simplify` via `lib/compat/pari` `PariGen container/conversion (simplify)`.

     Equivalents: PARI/GP `simplify`. *)
  val simplify : PariGen.ctx -> args -> PariGen.gen

  (* `sizebyte ctx args` invokes PARI/GP `sizebyte` via `lib/compat/pari` `PariGen container/conversion (sizebyte)`.

     Equivalents: PARI/GP `sizebyte`. *)
  val sizebyte : PariGen.ctx -> args -> PariGen.gen

  (* `sizedigit ctx args` invokes PARI/GP `sizedigit` via `lib/compat/pari` `PariGen container/conversion (sizedigit)`.

     Equivalents: PARI/GP `sizedigit`. *)
  val sizedigit : PariGen.ctx -> args -> PariGen.gen

  (* `truncate ctx args` invokes PARI/GP `truncate` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (truncate)`.

     Equivalents: PARI/GP `truncate`. *)
  val truncate : PariGen.ctx -> args -> PariGen.gen

  (* `valuation ctx args` invokes PARI/GP `valuation` via `lib/math/algebra` `MathBits (valuation)`.

     Equivalents: PARI/GP `valuation`. *)
  val valuation : PariGen.ctx -> args -> PariGen.gen

  (* `varhigher ctx args` invokes PARI/GP `varhigher` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varhigher)`.

     Equivalents: PARI/GP `varhigher`. *)
  val varhigher : PariGen.ctx -> args -> PariGen.gen

  (* `variable ctx args` invokes PARI/GP `variable` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variable)`.

     Equivalents: PARI/GP `variable`. *)
  val variable : PariGen.ctx -> args -> PariGen.gen

  (* `variables ctx args` invokes PARI/GP `variables` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variables)`.

     Equivalents: PARI/GP `variables`. *)
  val variables : PariGen.ctx -> args -> PariGen.gen

  (* `varlower ctx args` invokes PARI/GP `varlower` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varlower)`.

     Equivalents: PARI/GP `varlower`. *)
  val varlower : PariGen.ctx -> args -> PariGen.gen

  (* ---- Elliptic curves (95 functions) ---- *)

  (* `ell2cover ctx args` invokes PARI/GP `ell2cover` via `lib/math/curve` `Ell (ell2cover)`.

     Equivalents: PARI/GP `ell2cover`. *)
  val ell2cover : PariGen.ctx -> args -> PariGen.gen

  (* `ellL1 ctx args` invokes PARI/GP `ellL1` via `lib/math/curve` `Ell (ellL1)`.

     Equivalents: PARI/GP `ellL1`. *)
  val ellL1 : PariGen.ctx -> args -> PariGen.gen

  (* `elladd ctx args` invokes PARI/GP `elladd` via `lib/math/curve` `Ell (elladd)`.

     Equivalents: PARI/GP `elladd`. *)
  val elladd : PariGen.ctx -> args -> PariGen.gen

  (* `ellak ctx args` invokes PARI/GP `ellak` via `lib/math/curve` `Ell (ellak)`.

     Equivalents: PARI/GP `ellak`. *)
  val ellak : PariGen.ctx -> args -> PariGen.gen

  (* `ellan ctx args` invokes PARI/GP `ellan` via `lib/math/curve` `Ell (ellan)`.

     Equivalents: PARI/GP `ellan`. *)
  val ellan : PariGen.ctx -> args -> PariGen.gen

  (* `ellanalyticrank ctx args` invokes PARI/GP `ellanalyticrank` via `lib/math/curve` `Ell (ellanalyticrank)`.

     Equivalents: PARI/GP `ellanalyticrank`. *)
  val ellanalyticrank : PariGen.ctx -> args -> PariGen.gen

  (* `ellap ctx args` invokes PARI/GP `ellap` via `lib/math/curve` `Ell (ellap)`.

     Equivalents: PARI/GP `ellap`. *)
  val ellap : PariGen.ctx -> args -> PariGen.gen

  (* `ellbil ctx args` invokes PARI/GP `ellbil` via `lib/math/curve` `Ell (ellbil)`.

     Equivalents: PARI/GP `ellbil`. *)
  val ellbil : PariGen.ctx -> args -> PariGen.gen

  (* `ellbsd ctx args` invokes PARI/GP `ellbsd` via `lib/math/curve` `Ell (ellbsd)`.

     Equivalents: PARI/GP `ellbsd`. *)
  val ellbsd : PariGen.ctx -> args -> PariGen.gen

  (* `ellcard ctx args` invokes PARI/GP `ellcard` via `lib/math/curve` `Ell (ellcard)`.

     Equivalents: PARI/GP `ellcard`. *)
  val ellcard : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangecompose ctx args` invokes PARI/GP `ellchangecompose` via `lib/math/curve` `Ell (ellchangecompose)`.

     Equivalents: PARI/GP `ellchangecompose`. *)
  val ellchangecompose : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangecurve ctx args` invokes PARI/GP `ellchangecurve` via `lib/math/curve` `Ell (ellchangecurve)`.

     Equivalents: PARI/GP `ellchangecurve`. *)
  val ellchangecurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangeinvert ctx args` invokes PARI/GP `ellchangeinvert` via `lib/math/curve` `Ell (ellchangeinvert)`.

     Equivalents: PARI/GP `ellchangeinvert`. *)
  val ellchangeinvert : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangepoint ctx args` invokes PARI/GP `ellchangepoint` via `lib/math/curve` `Ell (ellchangepoint)`.

     Equivalents: PARI/GP `ellchangepoint`. *)
  val ellchangepoint : PariGen.ctx -> args -> PariGen.gen

  (* `ellchangepointinv ctx args` invokes PARI/GP `ellchangepointinv` via `lib/math/curve` `Ell (ellchangepointinv)`.

     Equivalents: PARI/GP `ellchangepointinv`. *)
  val ellchangepointinv : PariGen.ctx -> args -> PariGen.gen

  (* `ellcharpoly ctx args` invokes PARI/GP `ellcharpoly` via `lib/math/curve` `Ell (ellcharpoly)`.

     Equivalents: PARI/GP `ellcharpoly`. *)
  val ellcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `ellconvertname ctx args` invokes PARI/GP `ellconvertname` via `lib/math/curve` `EllDb (ellconvertname)`.

     Equivalents: PARI/GP `ellconvertname`. *)
  val ellconvertname : PariGen.ctx -> args -> PariGen.gen

  (* `elldivpol ctx args` invokes PARI/GP `elldivpol` via `lib/math/curve` `Ell (elldivpol)`.

     Equivalents: PARI/GP `elldivpol`. *)
  val elldivpol : PariGen.ctx -> args -> PariGen.gen

  (* `elleisnum ctx args` invokes PARI/GP `elleisnum` via `lib/math/curve` `Ell (elleisnum)`.

     Equivalents: PARI/GP `elleisnum`. *)
  val elleisnum : PariGen.ctx -> args -> PariGen.gen

  (* `elleta ctx args` invokes PARI/GP `elleta` via `lib/math/curve` `Ell (elleta)`.

     Equivalents: PARI/GP `elleta`. *)
  val elleta : PariGen.ctx -> args -> PariGen.gen

  (* `ellformaldifferential ctx args` invokes PARI/GP `ellformaldifferential` via `lib/math/curve` `Ell (ellformaldifferential)`.

     Equivalents: PARI/GP `ellformaldifferential`. *)
  val ellformaldifferential : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalexp ctx args` invokes PARI/GP `ellformalexp` via `lib/math/curve` `Ell (ellformalexp)`.

     Equivalents: PARI/GP `ellformalexp`. *)
  val ellformalexp : PariGen.ctx -> args -> PariGen.gen

  (* `ellformallog ctx args` invokes PARI/GP `ellformallog` via `lib/math/curve` `Ell (ellformallog)`.

     Equivalents: PARI/GP `ellformallog`. *)
  val ellformallog : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalpoint ctx args` invokes PARI/GP `ellformalpoint` via `lib/math/curve` `Ell (ellformalpoint)`.

     Equivalents: PARI/GP `ellformalpoint`. *)
  val ellformalpoint : PariGen.ctx -> args -> PariGen.gen

  (* `ellformalw ctx args` invokes PARI/GP `ellformalw` via `lib/math/curve` `Ell (ellformalw)`.

     Equivalents: PARI/GP `ellformalw`. *)
  val ellformalw : PariGen.ctx -> args -> PariGen.gen

  (* `ellfromeqn ctx args` invokes PARI/GP `ellfromeqn` via `lib/math/curve` `Ell (ellfromeqn)`.

     Equivalents: PARI/GP `ellfromeqn`. *)
  val ellfromeqn : PariGen.ctx -> args -> PariGen.gen

  (* `ellfromj ctx args` invokes PARI/GP `ellfromj` via `lib/math/curve` `Ell (ellfromj)`.

     Equivalents: PARI/GP `ellfromj`. *)
  val ellfromj : PariGen.ctx -> args -> PariGen.gen

  (* `ellgenerators ctx args` invokes PARI/GP `ellgenerators` via `lib/math/curve` `Ell (ellgenerators)`.

     Equivalents: PARI/GP `ellgenerators`. *)
  val ellgenerators : PariGen.ctx -> args -> PariGen.gen

  (* `ellglobalred ctx args` invokes PARI/GP `ellglobalred` via `lib/math/curve` `Ell (ellglobalred)`.

     Equivalents: PARI/GP `ellglobalred`. *)
  val ellglobalred : PariGen.ctx -> args -> PariGen.gen

  (* `ellgroup ctx args` invokes PARI/GP `ellgroup` via `lib/math/curve` `Ell (ellgroup)`.

     Equivalents: PARI/GP `ellgroup`. *)
  val ellgroup : PariGen.ctx -> args -> PariGen.gen

  (* `ellheegner ctx args` invokes PARI/GP `ellheegner` via `lib/math/curve` `Ell (ellheegner)`.

     Equivalents: PARI/GP `ellheegner`. *)
  val ellheegner : PariGen.ctx -> args -> PariGen.gen

  (* `ellheegnertwist ctx args` invokes PARI/GP `ellheegnertwist` via `lib/math/curve` `Ell (ellheegnertwist)`.

     Equivalents: PARI/GP `ellheegnertwist`. *)
  val ellheegnertwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellheight ctx args` invokes PARI/GP `ellheight` via `lib/math/curve` `Ell (ellheight)`.

     Equivalents: PARI/GP `ellheight`. *)
  val ellheight : PariGen.ctx -> args -> PariGen.gen

  (* `ellheightmatrix ctx args` invokes PARI/GP `ellheightmatrix` via `lib/math/curve` `Ell (ellheightmatrix)`.

     Equivalents: PARI/GP `ellheightmatrix`. *)
  val ellheightmatrix : PariGen.ctx -> args -> PariGen.gen

  (* `ellidentify ctx args` invokes PARI/GP `ellidentify` via `lib/math/curve` `EllDb (ellidentify)`.

     Equivalents: PARI/GP `ellidentify`. *)
  val ellidentify : PariGen.ctx -> args -> PariGen.gen

  (* `ellinit ctx args` invokes PARI/GP `ellinit` via `lib/math/curve` `Ell (ellinit)`.

     Equivalents: PARI/GP `ellinit`. *)
  val ellinit : PariGen.ctx -> args -> PariGen.gen

  (* `ellintegralmodel ctx args` invokes PARI/GP `ellintegralmodel` via `lib/math/curve` `Ell (ellintegralmodel)`.

     Equivalents: PARI/GP `ellintegralmodel`. *)
  val ellintegralmodel : PariGen.ctx -> args -> PariGen.gen

  (* `elliscm ctx args` invokes PARI/GP `elliscm` via `lib/math/curve` `Ell (elliscm)`.

     Equivalents: PARI/GP `elliscm`. *)
  val elliscm : PariGen.ctx -> args -> PariGen.gen

  (* `ellisdivisible ctx args` invokes PARI/GP `ellisdivisible` via `lib/math/curve` `Ell (ellisdivisible)`.

     Equivalents: PARI/GP `ellisdivisible`. *)
  val ellisdivisible : PariGen.ctx -> args -> PariGen.gen

  (* `ellisisom ctx args` invokes PARI/GP `ellisisom` via `lib/math/curve` `Ell (ellisisom)`.

     Equivalents: PARI/GP `ellisisom`. *)
  val ellisisom : PariGen.ctx -> args -> PariGen.gen

  (* `ellisogeny ctx args` invokes PARI/GP `ellisogeny` via `lib/math/curve` `Ell (ellisogeny)`.

     Equivalents: PARI/GP `ellisogeny`. *)
  val ellisogeny : PariGen.ctx -> args -> PariGen.gen

  (* `ellisogenyapply ctx args` invokes PARI/GP `ellisogenyapply` via `lib/math/curve` `Ell (ellisogenyapply)`.

     Equivalents: PARI/GP `ellisogenyapply`. *)
  val ellisogenyapply : PariGen.ctx -> args -> PariGen.gen

  (* `ellisomat ctx args` invokes PARI/GP `ellisomat` via `lib/math/curve` `Ell (ellisomat)`.

     Equivalents: PARI/GP `ellisomat`. *)
  val ellisomat : PariGen.ctx -> args -> PariGen.gen

  (* `ellisoncurve ctx args` invokes PARI/GP `ellisoncurve` via `lib/math/curve` `Ell (ellisoncurve)`.

     Equivalents: PARI/GP `ellisoncurve`. *)
  val ellisoncurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellisotree ctx args` invokes PARI/GP `ellisotree` via `lib/math/curve` `Ell (ellisotree)`.

     Equivalents: PARI/GP `ellisotree`. *)
  val ellisotree : PariGen.ctx -> args -> PariGen.gen

  (* `ellissupersingular ctx args` invokes PARI/GP `ellissupersingular` via `lib/math/curve` `Ell (ellissupersingular)`.

     Equivalents: PARI/GP `ellissupersingular`. *)
  val ellissupersingular : PariGen.ctx -> args -> PariGen.gen

  (* `ellj ctx args` invokes PARI/GP `ellj` via `lib/math/curve` `Ell (ellj)`.

     Equivalents: PARI/GP `ellj`. *)
  val ellj : PariGen.ctx -> args -> PariGen.gen

  (* `elllocalred ctx args` invokes PARI/GP `elllocalred` via `lib/math/curve` `Ell (elllocalred)`.

     Equivalents: PARI/GP `elllocalred`. *)
  val elllocalred : PariGen.ctx -> args -> PariGen.gen

  (* `elllog ctx args` invokes PARI/GP `elllog` via `lib/math/curve` `Ell (elllog)`.

     Equivalents: PARI/GP `elllog`. *)
  val elllog : PariGen.ctx -> args -> PariGen.gen

  (* `elllseries ctx args` invokes PARI/GP `elllseries` via `lib/math/curve` `Ell (elllseries)`.

     Equivalents: PARI/GP `elllseries`. *)
  val elllseries : PariGen.ctx -> args -> PariGen.gen

  (* `ellmaninconstant ctx args` invokes PARI/GP `ellmaninconstant` via `lib/math/curve` `Ell (ellmaninconstant)`.

     Equivalents: PARI/GP `ellmaninconstant`. *)
  val ellmaninconstant : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimaldisc ctx args` invokes PARI/GP `ellminimaldisc` via `lib/math/curve` `Ell (ellminimaldisc)`.

     Equivalents: PARI/GP `ellminimaldisc`. *)
  val ellminimaldisc : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimalmodel ctx args` invokes PARI/GP `ellminimalmodel` via `lib/math/curve` `Ell (ellminimalmodel)`.

     Equivalents: PARI/GP `ellminimalmodel`. *)
  val ellminimalmodel : PariGen.ctx -> args -> PariGen.gen

  (* `ellminimaltwist ctx args` invokes PARI/GP `ellminimaltwist` via `lib/math/curve` `Ell (ellminimaltwist)`.

     Equivalents: PARI/GP `ellminimaltwist`. *)
  val ellminimaltwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellmoddegree ctx args` invokes PARI/GP `ellmoddegree` via `lib/math/curve` `Ell (ellmoddegree)`.

     Equivalents: PARI/GP `ellmoddegree`. *)
  val ellmoddegree : PariGen.ctx -> args -> PariGen.gen

  (* `ellmodulareqn ctx args` invokes PARI/GP `ellmodulareqn` via `lib/math/curve` `Ell (ellmodulareqn)`.

     Equivalents: PARI/GP `ellmodulareqn`. *)
  val ellmodulareqn : PariGen.ctx -> args -> PariGen.gen

  (* `ellmul ctx args` invokes PARI/GP `ellmul` via `lib/math/curve` `Ell (ellmul)`.

     Equivalents: PARI/GP `ellmul`. *)
  val ellmul : PariGen.ctx -> args -> PariGen.gen

  (* `ellneg ctx args` invokes PARI/GP `ellneg` via `lib/math/curve` `Ell (ellneg)`.

     Equivalents: PARI/GP `ellneg`. *)
  val ellneg : PariGen.ctx -> args -> PariGen.gen

  (* `ellnonsingularmultiple ctx args` invokes PARI/GP `ellnonsingularmultiple` via `lib/math/curve` `Ell (ellnonsingularmultiple)`.

     Equivalents: PARI/GP `ellnonsingularmultiple`. *)
  val ellnonsingularmultiple : PariGen.ctx -> args -> PariGen.gen

  (* `ellorder ctx args` invokes PARI/GP `ellorder` via `lib/math/curve` `Ell (ellorder)`.

     Equivalents: PARI/GP `ellorder`. *)
  val ellorder : PariGen.ctx -> args -> PariGen.gen

  (* `ellordinate ctx args` invokes PARI/GP `ellordinate` via `lib/math/curve` `Ell (ellordinate)`.

     Equivalents: PARI/GP `ellordinate`. *)
  val ellordinate : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicL ctx args` invokes PARI/GP `ellpadicL` via `lib/math/modform` `ModSym (ellpadicL)`.

     Equivalents: PARI/GP `ellpadicL`. *)
  val ellpadicL : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicbsd ctx args` invokes PARI/GP `ellpadicbsd` via `lib/math/modform` `ModSym (ellpadicbsd)`.

     Equivalents: PARI/GP `ellpadicbsd`. *)
  val ellpadicbsd : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicfrobenius ctx args` invokes PARI/GP `ellpadicfrobenius` via `lib/math/curve` `Ell (ellpadicfrobenius)`.

     Equivalents: PARI/GP `ellpadicfrobenius`. *)
  val ellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicheight ctx args` invokes PARI/GP `ellpadicheight` via `lib/math/curve` `Ell (ellpadicheight)`.

     Equivalents: PARI/GP `ellpadicheight`. *)
  val ellpadicheight : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicheightmatrix ctx args` invokes PARI/GP `ellpadicheightmatrix` via `lib/math/curve` `Ell (ellpadicheightmatrix)`.

     Equivalents: PARI/GP `ellpadicheightmatrix`. *)
  val ellpadicheightmatrix : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadiclambdamu ctx args` invokes PARI/GP `ellpadiclambdamu` via `lib/math/modform` `ModSym (ellpadiclambdamu)`.

     Equivalents: PARI/GP `ellpadiclambdamu`. *)
  val ellpadiclambdamu : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadiclog ctx args` invokes PARI/GP `ellpadiclog` via `lib/math/curve` `Ell (ellpadiclog)`.

     Equivalents: PARI/GP `ellpadiclog`. *)
  val ellpadiclog : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadicregulator ctx args` invokes PARI/GP `ellpadicregulator` via `lib/math/curve` `Ell (ellpadicregulator)`.

     Equivalents: PARI/GP `ellpadicregulator`. *)
  val ellpadicregulator : PariGen.ctx -> args -> PariGen.gen

  (* `ellpadics2 ctx args` invokes PARI/GP `ellpadics2` via `lib/math/curve` `Ell (ellpadics2)`.

     Equivalents: PARI/GP `ellpadics2`. *)
  val ellpadics2 : PariGen.ctx -> args -> PariGen.gen

  (* `ellperiods ctx args` invokes PARI/GP `ellperiods` via `lib/math/curve` `Ell (ellperiods)`.

     Equivalents: PARI/GP `ellperiods`. *)
  val ellperiods : PariGen.ctx -> args -> PariGen.gen

  (* `ellpointtoz ctx args` invokes PARI/GP `ellpointtoz` via `lib/math/curve` `Ell (ellpointtoz)`.

     Equivalents: PARI/GP `ellpointtoz`. *)
  val ellpointtoz : PariGen.ctx -> args -> PariGen.gen

  (* `ellpow ctx args` invokes PARI/GP `ellpow` via `lib/math/curve` `Ell (ellpow)`.

     Equivalents: PARI/GP `ellpow`. *)
  val ellpow : PariGen.ctx -> args -> PariGen.gen

  (* `ellrank ctx args` invokes PARI/GP `ellrank` via `lib/math/curve` `Ell (ellrank)`.

     Equivalents: PARI/GP `ellrank`. *)
  val ellrank : PariGen.ctx -> args -> PariGen.gen

  (* `ellrankinit ctx args` invokes PARI/GP `ellrankinit` via `lib/math/curve` `Ell (ellrankinit)`.

     Equivalents: PARI/GP `ellrankinit`. *)
  val ellrankinit : PariGen.ctx -> args -> PariGen.gen

  (* `ellratpoints ctx args` invokes PARI/GP `ellratpoints` via `lib/math/curve` `Ell (ellratpoints)`.

     Equivalents: PARI/GP `ellratpoints`. *)
  val ellratpoints : PariGen.ctx -> args -> PariGen.gen

  (* `ellrootno ctx args` invokes PARI/GP `ellrootno` via `lib/math/curve` `Ell (ellrootno)`.

     Equivalents: PARI/GP `ellrootno`. *)
  val ellrootno : PariGen.ctx -> args -> PariGen.gen

  (* `ellsaturation ctx args` invokes PARI/GP `ellsaturation` via `lib/math/curve` `Ell (ellsaturation)`.

     Equivalents: PARI/GP `ellsaturation`. *)
  val ellsaturation : PariGen.ctx -> args -> PariGen.gen

  (* `ellsea ctx args` invokes PARI/GP `ellsea` via `lib/math/curve` `Ell (ellsea)`.

     Equivalents: PARI/GP `ellsea`. *)
  val ellsea : PariGen.ctx -> args -> PariGen.gen

  (* `ellsearch ctx args` invokes PARI/GP `ellsearch` via `lib/math/curve` `EllDb (ellsearch)`.

     Equivalents: PARI/GP `ellsearch`. *)
  val ellsearch : PariGen.ctx -> args -> PariGen.gen

  (* `ellsigma ctx args` invokes PARI/GP `ellsigma` via `lib/math/curve` `Ell (ellsigma)`.

     Equivalents: PARI/GP `ellsigma`. *)
  val ellsigma : PariGen.ctx -> args -> PariGen.gen

  (* `ellsub ctx args` invokes PARI/GP `ellsub` via `lib/math/curve` `Ell (ellsub)`.

     Equivalents: PARI/GP `ellsub`. *)
  val ellsub : PariGen.ctx -> args -> PariGen.gen

  (* `ellsupersingularj ctx args` invokes PARI/GP `ellsupersingularj` via `lib/math/curve` `Ell (ellsupersingularj)`.

     Equivalents: PARI/GP `ellsupersingularj`. *)
  val ellsupersingularj : PariGen.ctx -> args -> PariGen.gen

  (* `elltamagawa ctx args` invokes PARI/GP `elltamagawa` via `lib/math/curve` `Ell (elltamagawa)`.

     Equivalents: PARI/GP `elltamagawa`. *)
  val elltamagawa : PariGen.ctx -> args -> PariGen.gen

  (* `elltaniyama ctx args` invokes PARI/GP `elltaniyama` via `lib/math/curve` `Ell (elltaniyama)`.

     Equivalents: PARI/GP `elltaniyama`. *)
  val elltaniyama : PariGen.ctx -> args -> PariGen.gen

  (* `elltatepairing ctx args` invokes PARI/GP `elltatepairing` via `lib/math/curve` `Ell (elltatepairing)`.

     Equivalents: PARI/GP `elltatepairing`. *)
  val elltatepairing : PariGen.ctx -> args -> PariGen.gen

  (* `elltors ctx args` invokes PARI/GP `elltors` via `lib/math/curve` `Ell (elltors)`.

     Equivalents: PARI/GP `elltors`. *)
  val elltors : PariGen.ctx -> args -> PariGen.gen

  (* `elltrace ctx args` invokes PARI/GP `elltrace` via `lib/math/curve` `Ell (elltrace)`.

     Equivalents: PARI/GP `elltrace`. *)
  val elltrace : PariGen.ctx -> args -> PariGen.gen

  (* `elltwist ctx args` invokes PARI/GP `elltwist` via `lib/math/curve` `Ell (elltwist)`.

     Equivalents: PARI/GP `elltwist`. *)
  val elltwist : PariGen.ctx -> args -> PariGen.gen

  (* `ellweilcurve ctx args` invokes PARI/GP `ellweilcurve` via `lib/math/modform` `ModSym (ellweilcurve)`.

     Equivalents: PARI/GP `ellweilcurve`. *)
  val ellweilcurve : PariGen.ctx -> args -> PariGen.gen

  (* `ellweilpairing ctx args` invokes PARI/GP `ellweilpairing` via `lib/math/curve` `Ell (ellweilpairing)`.

     Equivalents: PARI/GP `ellweilpairing`. *)
  val ellweilpairing : PariGen.ctx -> args -> PariGen.gen

  (* `ellwp ctx args` invokes PARI/GP `ellwp` via `lib/math/curve` `Ell (ellwp)`.

     Equivalents: PARI/GP `ellwp`. *)
  val ellwp : PariGen.ctx -> args -> PariGen.gen

  (* `ellxn ctx args` invokes PARI/GP `ellxn` via `lib/math/curve` `Ell (ellxn)`.

     Equivalents: PARI/GP `ellxn`. *)
  val ellxn : PariGen.ctx -> args -> PariGen.gen

  (* `ellzeta ctx args` invokes PARI/GP `ellzeta` via `lib/math/curve` `Ell (ellzeta)`.

     Equivalents: PARI/GP `ellzeta`. *)
  val ellzeta : PariGen.ctx -> args -> PariGen.gen

  (* `ellztopoint ctx args` invokes PARI/GP `ellztopoint` via `lib/math/curve` `Ell (ellztopoint)`.

     Equivalents: PARI/GP `ellztopoint`. *)
  val ellztopoint : PariGen.ctx -> args -> PariGen.gen

  (* ---- Hyperelliptic curves (21 functions) ---- *)

  (* `genus2charpoly ctx args` invokes PARI/GP `genus2charpoly` via `lib/math/curve` `Hyperell (genus2charpoly)`.

     Equivalents: PARI/GP `genus2charpoly`. *)
  val genus2charpoly : PariGen.ctx -> args -> PariGen.gen

  (* `genus2igusa ctx args` invokes PARI/GP `genus2igusa` via `lib/math/curve` `Hyperell (genus2igusa)`.

     Equivalents: PARI/GP `genus2igusa`. *)
  val genus2igusa : PariGen.ctx -> args -> PariGen.gen

  (* `genus2red ctx args` invokes PARI/GP `genus2red` via `lib/math/curve` `Hyperell (genus2red)`.

     Equivalents: PARI/GP `genus2red`. *)
  val genus2red : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellauto ctx args` invokes PARI/GP `hyperellauto` via `lib/math/curve` `Hyperell (hyperellauto)`.

     Equivalents: PARI/GP `hyperellauto`. *)
  val hyperellauto : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangecompose ctx args` invokes PARI/GP `hyperellchangecompose` via `lib/math/curve` `Hyperell (hyperellchangecompose)`.

     Equivalents: PARI/GP `hyperellchangecompose`. *)
  val hyperellchangecompose : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangecurve ctx args` invokes PARI/GP `hyperellchangecurve` via `lib/math/curve` `Hyperell (hyperellchangecurve)`.

     Equivalents: PARI/GP `hyperellchangecurve`. *)
  val hyperellchangecurve : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangeinvert ctx args` invokes PARI/GP `hyperellchangeinvert` via `lib/math/curve` `Hyperell (hyperellchangeinvert)`.

     Equivalents: PARI/GP `hyperellchangeinvert`. *)
  val hyperellchangeinvert : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangepoint ctx args` invokes PARI/GP `hyperellchangepoint` via `lib/math/curve` `Hyperell (hyperellchangepoint)`.

     Equivalents: PARI/GP `hyperellchangepoint`. *)
  val hyperellchangepoint : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellchangepointinv ctx args` invokes PARI/GP `hyperellchangepointinv` via `lib/math/curve` `Hyperell (hyperellchangepointinv)`.

     Equivalents: PARI/GP `hyperellchangepointinv`. *)
  val hyperellchangepointinv : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellcharpoly ctx args` invokes PARI/GP `hyperellcharpoly` via `lib/math/curve` `Hyperell (hyperellcharpoly)`.

     Equivalents: PARI/GP `hyperellcharpoly`. *)
  val hyperellcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `hyperelldisc ctx args` invokes PARI/GP `hyperelldisc` via `lib/math/curve` `Hyperell (hyperelldisc)`.

     Equivalents: PARI/GP `hyperelldisc`. *)
  val hyperelldisc : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellextremalmodels ctx args` invokes PARI/GP `hyperellextremalmodels` via `lib/math/curve` `Hyperell (hyperellextremalmodels)`.

     Equivalents: PARI/GP `hyperellextremalmodels`. *)
  val hyperellextremalmodels : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellisisom ctx args` invokes PARI/GP `hyperellisisom` via `lib/math/curve` `Hyperell (hyperellisisom)`.

     Equivalents: PARI/GP `hyperellisisom`. *)
  val hyperellisisom : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellisoncurve ctx args` invokes PARI/GP `hyperellisoncurve` via `lib/math/curve` `Hyperell (hyperellisoncurve)`.

     Equivalents: PARI/GP `hyperellisoncurve`. *)
  val hyperellisoncurve : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellminimaldisc ctx args` invokes PARI/GP `hyperellminimaldisc` via `lib/math/curve` `Hyperell (hyperellminimaldisc)`.

     Equivalents: PARI/GP `hyperellminimaldisc`. *)
  val hyperellminimaldisc : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellminimalmodel ctx args` invokes PARI/GP `hyperellminimalmodel` via `lib/math/curve` `Hyperell (hyperellminimalmodel)`.

     Equivalents: PARI/GP `hyperellminimalmodel`. *)
  val hyperellminimalmodel : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellordinate ctx args` invokes PARI/GP `hyperellordinate` via `lib/math/curve` `Hyperell (hyperellordinate)`.

     Equivalents: PARI/GP `hyperellordinate`. *)
  val hyperellordinate : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellpadicfrobenius ctx args` invokes PARI/GP `hyperellpadicfrobenius` via `lib/math/curve` `Hyperell (hyperellpadicfrobenius)`.

     Equivalents: PARI/GP `hyperellpadicfrobenius`. *)
  val hyperellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellperiods ctx args` invokes PARI/GP `hyperellperiods` via `lib/math/curve` `Hyperell (hyperellperiods)`.

     Equivalents: PARI/GP `hyperellperiods`. *)
  val hyperellperiods : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellratpoints ctx args` invokes PARI/GP `hyperellratpoints` via `lib/math/curve` `Hyperell (hyperellratpoints)`.

     Equivalents: PARI/GP `hyperellratpoints`. *)
  val hyperellratpoints : PariGen.ctx -> args -> PariGen.gen

  (* `hyperellred ctx args` invokes PARI/GP `hyperellred` via `lib/math/curve` `Hyperell (hyperellred)`.

     Equivalents: PARI/GP `hyperellred`. *)
  val hyperellred : PariGen.ctx -> args -> PariGen.gen

  (* ---- Hypergeometric motives (12 functions) ---- *)

  (* `hgmalpha ctx args` invokes PARI/GP `hgmalpha` via `lib/math/lfun` `Hgm (hgmalpha)`.

     Equivalents: PARI/GP `hgmalpha`. *)
  val hgmalpha : PariGen.ctx -> args -> PariGen.gen

  (* `hgmbydegree ctx args` invokes PARI/GP `hgmbydegree` via `lib/math/lfun` `Hgm (hgmbydegree)`.

     Equivalents: PARI/GP `hgmbydegree`. *)
  val hgmbydegree : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcoef ctx args` invokes PARI/GP `hgmcoef` via `lib/math/lfun` `Hgm (hgmcoef)`.

     Equivalents: PARI/GP `hgmcoef`. *)
  val hgmcoef : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcoefs ctx args` invokes PARI/GP `hgmcoefs` via `lib/math/lfun` `Hgm (hgmcoefs)`.

     Equivalents: PARI/GP `hgmcoefs`. *)
  val hgmcoefs : PariGen.ctx -> args -> PariGen.gen

  (* `hgmcyclo ctx args` invokes PARI/GP `hgmcyclo` via `lib/math/lfun` `Hgm (hgmcyclo)`.

     Equivalents: PARI/GP `hgmcyclo`. *)
  val hgmcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `hgmeulerfactor ctx args` invokes PARI/GP `hgmeulerfactor` via `lib/math/lfun` `Hgm (hgmeulerfactor)`.

     Equivalents: PARI/GP `hgmeulerfactor`. *)
  val hgmeulerfactor : PariGen.ctx -> args -> PariGen.gen

  (* `hgmgamma ctx args` invokes PARI/GP `hgmgamma` via `lib/math/lfun` `Hgm (hgmgamma)`.

     Equivalents: PARI/GP `hgmgamma`. *)
  val hgmgamma : PariGen.ctx -> args -> PariGen.gen

  (* `hgminit ctx args` invokes PARI/GP `hgminit` via `lib/math/lfun` `Hgm (hgminit)`.

     Equivalents: PARI/GP `hgminit`. *)
  val hgminit : PariGen.ctx -> args -> PariGen.gen

  (* `hgmissymmetrical ctx args` invokes PARI/GP `hgmissymmetrical` via `lib/math/lfun` `Hgm (hgmissymmetrical)`.

     Equivalents: PARI/GP `hgmissymmetrical`. *)
  val hgmissymmetrical : PariGen.ctx -> args -> PariGen.gen

  (* `hgmparams ctx args` invokes PARI/GP `hgmparams` via `lib/math/lfun` `Hgm (hgmparams)`.

     Equivalents: PARI/GP `hgmparams`. *)
  val hgmparams : PariGen.ctx -> args -> PariGen.gen

  (* `hgmtwist ctx args` invokes PARI/GP `hgmtwist` via `lib/math/lfun` `Hgm (hgmtwist)`.

     Equivalents: PARI/GP `hgmtwist`. *)
  val hgmtwist : PariGen.ctx -> args -> PariGen.gen

  (* `lfunhgm ctx args` invokes PARI/GP `lfunhgm` via `lib/math/lfun` `Hgm (lfunhgm)`.

     Equivalents: PARI/GP `lfunhgm`. *)
  val lfunhgm : PariGen.ctx -> args -> PariGen.gen

  (* ---- L functions (29 functions) ---- *)

  (* `lfun ctx args` invokes PARI/GP `lfun` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfun)`.

     Equivalents: PARI/GP `lfun`. *)
  val lfun : PariGen.ctx -> args -> PariGen.gen

  (* `lfunan ctx args` invokes PARI/GP `lfunan` via `lib/math/lfun` `LFun (lfunan)`.

     Equivalents: PARI/GP `lfunan`. *)
  val lfunan : PariGen.ctx -> args -> PariGen.gen

  (* `lfunartin ctx args` invokes PARI/GP `lfunartin` via `lib/math/lfun` `LFun (lfunartin)`.

     Equivalents: PARI/GP `lfunartin`. *)
  val lfunartin : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncheckfeq ctx args` invokes PARI/GP `lfuncheckfeq` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncheckfeq)`.

     Equivalents: PARI/GP `lfuncheckfeq`. *)
  val lfuncheckfeq : PariGen.ctx -> args -> PariGen.gen

  (* `lfunconductor ctx args` invokes PARI/GP `lfunconductor` via `lib/math/lfun` `LFun (lfunconductor)`.

     Equivalents: PARI/GP `lfunconductor`. *)
  val lfunconductor : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncost ctx args` invokes PARI/GP `lfuncost` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncost)`.

     Equivalents: PARI/GP `lfuncost`. *)
  val lfuncost : PariGen.ctx -> args -> PariGen.gen

  (* `lfuncreate ctx args` invokes PARI/GP `lfuncreate` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncreate)`.

     Equivalents: PARI/GP `lfuncreate`. *)
  val lfuncreate : PariGen.ctx -> args -> PariGen.gen

  (* `lfundiv ctx args` invokes PARI/GP `lfundiv` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundiv)`.

     Equivalents: PARI/GP `lfundiv`. *)
  val lfundiv : PariGen.ctx -> args -> PariGen.gen

  (* `lfundual ctx args` invokes PARI/GP `lfundual` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundual)`.

     Equivalents: PARI/GP `lfundual`. *)
  val lfundual : PariGen.ctx -> args -> PariGen.gen

  (* `lfunetaquo ctx args` invokes PARI/GP `lfunetaquo` via `lib/math/lfun` `LFun (lfunetaquo)`.

     Equivalents: PARI/GP `lfunetaquo`. *)
  val lfunetaquo : PariGen.ctx -> args -> PariGen.gen

  (* `lfuneuler ctx args` invokes PARI/GP `lfuneuler` via `lib/math/lfun` `LFun (lfuneuler)`.

     Equivalents: PARI/GP `lfuneuler`. *)
  val lfuneuler : PariGen.ctx -> args -> PariGen.gen

  (* `lfungenus2 ctx args` invokes PARI/GP `lfungenus2` via `lib/math/lfun` `LFun (lfungenus2)`.

     Equivalents: PARI/GP `lfungenus2`. *)
  val lfungenus2 : PariGen.ctx -> args -> PariGen.gen

  (* `lfunhardy ctx args` invokes PARI/GP `lfunhardy` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunhardy)`.

     Equivalents: PARI/GP `lfunhardy`. *)
  val lfunhardy : PariGen.ctx -> args -> PariGen.gen

  (* `lfuninit ctx args` invokes PARI/GP `lfuninit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuninit)`.

     Equivalents: PARI/GP `lfuninit`. *)
  val lfuninit : PariGen.ctx -> args -> PariGen.gen

  (* `lfunlambda ctx args` invokes PARI/GP `lfunlambda` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunlambda)`.

     Equivalents: PARI/GP `lfunlambda`. *)
  val lfunlambda : PariGen.ctx -> args -> PariGen.gen

  (* `lfunlarge ctx args` invokes PARI/GP `_parsumprimefun_worker` via `lib/math/lfun` `LFun (lfunlarge)`.

     Equivalents: PARI/GP `_parsumprimefun_worker`. *)
  val lfunlarge : PariGen.ctx -> args -> PariGen.gen

  (* `lfunmfspec ctx args` invokes PARI/GP `lfunmfspec` via `lib/math/lfun` `LFun (lfunmfspec)`.

     Equivalents: PARI/GP `lfunmfspec`. *)
  val lfunmfspec : PariGen.ctx -> args -> PariGen.gen

  (* `lfunmul ctx args` invokes PARI/GP `lfunmul` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunmul)`.

     Equivalents: PARI/GP `lfunmul`. *)
  val lfunmul : PariGen.ctx -> args -> PariGen.gen

  (* `lfunorderzero ctx args` invokes PARI/GP `lfunorderzero` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunorderzero)`.

     Equivalents: PARI/GP `lfunorderzero`. *)
  val lfunorderzero : PariGen.ctx -> args -> PariGen.gen

  (* `lfunparams ctx args` invokes PARI/GP `lfunparams` via `lib/math/lfun` `LFun (lfunparams)`.

     Equivalents: PARI/GP `lfunparams`. *)
  val lfunparams : PariGen.ctx -> args -> PariGen.gen

  (* `lfunqf ctx args` invokes PARI/GP `lfunqf` via `lib/math/lfun` `LFun (lfunqf)`.

     Equivalents: PARI/GP `lfunqf`. *)
  val lfunqf : PariGen.ctx -> args -> PariGen.gen

  (* `lfunrootres ctx args` invokes PARI/GP `lfunrootres` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunrootres)`.

     Equivalents: PARI/GP `lfunrootres`. *)
  val lfunrootres : PariGen.ctx -> args -> PariGen.gen

  (* `lfunshift ctx args` invokes PARI/GP `lfunshift` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunshift)`.

     Equivalents: PARI/GP `lfunshift`. *)
  val lfunshift : PariGen.ctx -> args -> PariGen.gen

  (* `lfunsympow ctx args` invokes PARI/GP `lfunsympow` via `lib/math/lfun` `LFun (lfunsympow)`.

     Equivalents: PARI/GP `lfunsympow`. *)
  val lfunsympow : PariGen.ctx -> args -> PariGen.gen

  (* `lfuntheta ctx args` invokes PARI/GP `lfuntheta` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuntheta)`.

     Equivalents: PARI/GP `lfuntheta`. *)
  val lfuntheta : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetacost ctx args` invokes PARI/GP `lfunthetacost` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetacost)`.

     Equivalents: PARI/GP `lfunthetacost`. *)
  val lfunthetacost : PariGen.ctx -> args -> PariGen.gen

  (* `lfunthetainit ctx args` invokes PARI/GP `lfunthetainit` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetainit)`.

     Equivalents: PARI/GP `lfunthetainit`. *)
  val lfunthetainit : PariGen.ctx -> args -> PariGen.gen

  (* `lfuntwist ctx args` invokes PARI/GP `lfuntwist` via `lib/math/lfun` `LFun (lfuntwist)`.

     Equivalents: PARI/GP `lfuntwist`. *)
  val lfuntwist : PariGen.ctx -> args -> PariGen.gen

  (* `lfunzeros ctx args` invokes PARI/GP `lfunzeros` via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunzeros)`.

     Equivalents: PARI/GP `lfunzeros`. *)
  val lfunzeros : PariGen.ctx -> args -> PariGen.gen

  (* ---- Linear algebra (91 functions) ---- *)

  (* `algdep ctx args` invokes PARI/GP `algdep` via `lib/math/linalg` `Lattice (algdep)`.

     Equivalents: PARI/GP `algdep`. *)
  val algdep : PariGen.ctx -> args -> PariGen.gen

  (* `charpoly ctx args` invokes PARI/GP `charpoly` via `lib/math/linalg` `IntMat / RatMat (charpoly)`.

     Equivalents: PARI/GP `charpoly`. *)
  val charpoly : PariGen.ctx -> args -> PariGen.gen

  (* `concat ctx args` invokes PARI/GP `concat` via `lib/math/linalg` `IntMat / RatMat / MatCtx (concat)`.

     Equivalents: PARI/GP `concat`. *)
  val concat : PariGen.ctx -> args -> PariGen.gen

  (* `dirpowers ctx args` invokes PARI/GP `dirpowers` via `lib/math/nt` `ArithFn.dirPowers`.

     Equivalents: PARI/GP `dirpowers`. *)
  val dirpowers : PariGen.ctx -> args -> PariGen.gen

  (* `forqfvec ctx args` invokes PARI/GP `forqfvec` via `lib/math/linalg` `Lattice (forqfvec)`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forqfvec : PariGen.ctx -> args -> PariGen.gen

  (* `lindep ctx args` invokes PARI/GP `lindep` via `lib/math/linalg` `Lattice (lindep)`.

     Equivalents: PARI/GP `lindep`. *)
  val lindep : PariGen.ctx -> args -> PariGen.gen

  (* `matadjoint ctx args` invokes PARI/GP `matadjoint` via `lib/math/linalg` `IntMat / RatMat (matadjoint)`.

     Equivalents: PARI/GP `matadjoint`. *)
  val matadjoint : PariGen.ctx -> args -> PariGen.gen

  (* `matcompanion ctx args` invokes PARI/GP `matcompanion` via `lib/math/linalg` `IntMat / RatMat (matcompanion)`.

     Equivalents: PARI/GP `matcompanion`. *)
  val matcompanion : PariGen.ctx -> args -> PariGen.gen

  (* `matconcat ctx args` invokes PARI/GP `matconcat` via `lib/math/linalg` `IntMat / RatMat (matconcat)`.

     Equivalents: PARI/GP `matconcat`. *)
  val matconcat : PariGen.ctx -> args -> PariGen.gen

  (* `matdet ctx args` invokes PARI/GP `matdet` via `lib/math/linalg` `IntMat / RatMat (matdet)`.

     Equivalents: PARI/GP `matdet`. *)
  val matdet : PariGen.ctx -> args -> PariGen.gen

  (* `matdetint ctx args` invokes PARI/GP `matdetint` via `lib/math/linalg` `IntMat / RatMat (matdetint)`.

     Equivalents: PARI/GP `matdetint`. *)
  val matdetint : PariGen.ctx -> args -> PariGen.gen

  (* `matdetmod ctx args` invokes PARI/GP `matdetmod` via `lib/math/linalg` `MatCtx (matdetmod)`.

     Equivalents: PARI/GP `matdetmod`. *)
  val matdetmod : PariGen.ctx -> args -> PariGen.gen

  (* `matdiagonal ctx args` invokes PARI/GP `matdiagonal` via `lib/math/linalg` `IntMat / RatMat (matdiagonal)`.

     Equivalents: PARI/GP `matdiagonal`. *)
  val matdiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `mateigen ctx args` invokes PARI/GP `mateigen` via `lib/math/linalg` `QuadForm (mateigen)`.

     Equivalents: PARI/GP `mateigen`. *)
  val mateigen : PariGen.ctx -> args -> PariGen.gen

  (* `matfrobenius ctx args` invokes PARI/GP `matfrobenius` via `lib/math/linalg` `IntMat / RatMat (matfrobenius)`.

     Equivalents: PARI/GP `matfrobenius`. *)
  val matfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `mathess ctx args` invokes PARI/GP `mathess` via `lib/math/linalg` `IntMat / RatMat (mathess)`.

     Equivalents: PARI/GP `mathess`. *)
  val mathess : PariGen.ctx -> args -> PariGen.gen

  (* `mathilbert ctx args` invokes PARI/GP `mathilbert` via `lib/math/linalg` `IntMat / RatMat (mathilbert)`.

     Equivalents: PARI/GP `mathilbert`. *)
  val mathilbert : PariGen.ctx -> args -> PariGen.gen

  (* `mathnf ctx args` invokes PARI/GP `mathnf` via `lib/math/linalg` `IntMat / RatMat (mathnf)`.

     Equivalents: PARI/GP `mathnf`. *)
  val mathnf : PariGen.ctx -> args -> PariGen.gen

  (* `mathnfmod ctx args` invokes PARI/GP `mathnfmod` via `lib/math/linalg` `IntMat / RatMat (mathnfmod)`.

     Equivalents: PARI/GP `mathnfmod`. *)
  val mathnfmod : PariGen.ctx -> args -> PariGen.gen

  (* `mathnfmodid ctx args` invokes PARI/GP `mathnfmodid` via `lib/math/linalg` `IntMat / RatMat (mathnfmodid)`.

     Equivalents: PARI/GP `mathnfmodid`. *)
  val mathnfmodid : PariGen.ctx -> args -> PariGen.gen

  (* `mathouseholder ctx args` invokes PARI/GP `mathouseholder` via `lib/math/linalg` `QuadForm (mathouseholder)`.

     Equivalents: PARI/GP `mathouseholder`. *)
  val mathouseholder : PariGen.ctx -> args -> PariGen.gen

  (* `matid ctx args` invokes PARI/GP `matid` via `lib/math/linalg` `IntMat / RatMat (matid)`.

     Equivalents: PARI/GP `matid`. *)
  val matid : PariGen.ctx -> args -> PariGen.gen

  (* `matimage ctx args` invokes PARI/GP `matimage` via `lib/math/linalg` `IntMat / RatMat (matimage)`.

     Equivalents: PARI/GP `matimage`. *)
  val matimage : PariGen.ctx -> args -> PariGen.gen

  (* `matimagecompl ctx args` invokes PARI/GP `matimagecompl` via `lib/math/linalg` `IntMat / RatMat (matimagecompl)`.

     Equivalents: PARI/GP `matimagecompl`. *)
  val matimagecompl : PariGen.ctx -> args -> PariGen.gen

  (* `matimagemod ctx args` invokes PARI/GP `matimagemod` via `lib/math/linalg` `MatCtx (matimagemod)`.

     Equivalents: PARI/GP `matimagemod`. *)
  val matimagemod : PariGen.ctx -> args -> PariGen.gen

  (* `matindexrank ctx args` invokes PARI/GP `matindexrank` via `lib/math/linalg` `IntMat / RatMat (matindexrank)`.

     Equivalents: PARI/GP `matindexrank`. *)
  val matindexrank : PariGen.ctx -> args -> PariGen.gen

  (* `matintersect ctx args` invokes PARI/GP `matintersect` via `lib/math/linalg` `IntMat / RatMat (matintersect)`.

     Equivalents: PARI/GP `matintersect`. *)
  val matintersect : PariGen.ctx -> args -> PariGen.gen

  (* `matinverseimage ctx args` invokes PARI/GP `matinverseimage` via `lib/math/linalg` `IntMat / RatMat (matinverseimage)`.

     Equivalents: PARI/GP `matinverseimage`. *)
  val matinverseimage : PariGen.ctx -> args -> PariGen.gen

  (* `matinvmod ctx args` invokes PARI/GP `matinvmod` via `lib/math/linalg` `MatCtx (matinvmod)`.

     Equivalents: PARI/GP `matinvmod`. *)
  val matinvmod : PariGen.ctx -> args -> PariGen.gen

  (* `matisdiagonal ctx args` invokes PARI/GP `matisdiagonal` via `lib/math/linalg` `IntMat / RatMat (matisdiagonal)`.

     Equivalents: PARI/GP `matisdiagonal`. *)
  val matisdiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matker ctx args` invokes PARI/GP `matker` via `lib/math/linalg` `IntMat / RatMat (matker)`.

     Equivalents: PARI/GP `matker`. *)
  val matker : PariGen.ctx -> args -> PariGen.gen

  (* `matkerint ctx args` invokes PARI/GP `matkerint` via `lib/math/linalg` `IntMat / RatMat (matkerint)`.

     Equivalents: PARI/GP `matkerint`. *)
  val matkerint : PariGen.ctx -> args -> PariGen.gen

  (* `matkermod ctx args` invokes PARI/GP `matkermod` via `lib/math/linalg` `MatCtx (matkermod)`.

     Equivalents: PARI/GP `matkermod`. *)
  val matkermod : PariGen.ctx -> args -> PariGen.gen

  (* `matmodhnf ctx args` invokes PARI/GP `matmodhnf` via `lib/math/linalg` `MatCtx (matmodhnf)`.

     Equivalents: PARI/GP `matmodhnf`. *)
  val matmodhnf : PariGen.ctx -> args -> PariGen.gen

  (* `matmuldiagonal ctx args` invokes PARI/GP `matmuldiagonal` via `lib/math/linalg` `IntMat / RatMat (matmuldiagonal)`.

     Equivalents: PARI/GP `matmuldiagonal`. *)
  val matmuldiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matmultodiagonal ctx args` invokes PARI/GP `matmultodiagonal` via `lib/math/linalg` `IntMat / RatMat (matmultodiagonal)`.

     Equivalents: PARI/GP `matmultodiagonal`. *)
  val matmultodiagonal : PariGen.ctx -> args -> PariGen.gen

  (* `matpascal ctx args` invokes PARI/GP `matpascal` via `lib/math/linalg` `IntMat / RatMat (matpascal)`.

     Equivalents: PARI/GP `matpascal`. *)
  val matpascal : PariGen.ctx -> args -> PariGen.gen

  (* `matpermanent ctx args` invokes PARI/GP `matpermanent` via `lib/math/linalg` `IntMat / RatMat (matpermanent)`.

     Equivalents: PARI/GP `matpermanent`. *)
  val matpermanent : PariGen.ctx -> args -> PariGen.gen

  (* `matqr ctx args` invokes PARI/GP `matqr` via `lib/math/linalg` `QuadForm (matqr)`.

     Equivalents: PARI/GP `matqr`. *)
  val matqr : PariGen.ctx -> args -> PariGen.gen

  (* `matrank ctx args` invokes PARI/GP `matrank` via `lib/math/linalg` `IntMat / RatMat (matrank)`.

     Equivalents: PARI/GP `matrank`. *)
  val matrank : PariGen.ctx -> args -> PariGen.gen

  (* `matreduce ctx args` invokes PARI/GP `matreduce` via `lib/math/linalg` `MatCtx (matreduce)`.

     Equivalents: PARI/GP `matreduce`. *)
  val matreduce : PariGen.ctx -> args -> PariGen.gen

  (* `matrix ctx args` invokes PARI/GP `matrix` via `lib/math/linalg` `IntMat / RatMat / MatCtx (matrix)`.

     Equivalents: PARI/GP `matrix`. *)
  val matrix : PariGen.ctx -> args -> PariGen.gen

  (* `matrixqz ctx args` invokes PARI/GP `matrixqz` via `lib/math/linalg` `IntMat / RatMat (matrixqz)`.

     Equivalents: PARI/GP `matrixqz`. *)
  val matrixqz : PariGen.ctx -> args -> PariGen.gen

  (* `matsize ctx args` invokes PARI/GP `matsize` via `lib/math/linalg` `IntMat / RatMat (matsize)`.

     Equivalents: PARI/GP `matsize`. *)
  val matsize : PariGen.ctx -> args -> PariGen.gen

  (* `matsnf ctx args` invokes PARI/GP `matsnf` via `lib/math/linalg` `IntMat / RatMat (matsnf)`.

     Equivalents: PARI/GP `matsnf`. *)
  val matsnf : PariGen.ctx -> args -> PariGen.gen

  (* `matsolve ctx args` invokes PARI/GP `matsolve` via `lib/math/linalg` `IntMat / RatMat (matsolve)`.

     Equivalents: PARI/GP `matsolve`. *)
  val matsolve : PariGen.ctx -> args -> PariGen.gen

  (* `matsolvemod ctx args` invokes PARI/GP `matsolvemod` via `lib/math/linalg` `MatCtx (matsolvemod)`.

     Equivalents: PARI/GP `matsolvemod`. *)
  val matsolvemod : PariGen.ctx -> args -> PariGen.gen

  (* `matsupplement ctx args` invokes PARI/GP `matsupplement` via `lib/math/linalg` `IntMat / RatMat (matsupplement)`.

     Equivalents: PARI/GP `matsupplement`. *)
  val matsupplement : PariGen.ctx -> args -> PariGen.gen

  (* `mattranspose ctx args` invokes PARI/GP `mattranspose` via `lib/math/linalg` `IntMat / RatMat (mattranspose)`.

     Equivalents: PARI/GP `mattranspose`. *)
  val mattranspose : PariGen.ctx -> args -> PariGen.gen

  (* `minpoly ctx args` invokes PARI/GP `minpoly` via `lib/math/linalg` `IntMat / RatMat (minpoly)`.

     Equivalents: PARI/GP `minpoly`. *)
  val minpoly : PariGen.ctx -> args -> PariGen.gen

  (* `norml2 ctx args` invokes PARI/GP `norml2` via `lib/math/linalg` `QuadForm (norml2)`.

     Equivalents: PARI/GP `norml2`. *)
  val norml2 : PariGen.ctx -> args -> PariGen.gen

  (* `normlp ctx args` invokes PARI/GP `normlp` via `lib/math/linalg` `QuadForm (normlp)`.

     Equivalents: PARI/GP `normlp`. *)
  val normlp : PariGen.ctx -> args -> PariGen.gen

  (* `powers ctx args` invokes PARI/GP `powers` via `lib/math/linalg` `IntMat / RatMat / MatCtx (powers)`.

     Equivalents: PARI/GP `powers`. *)
  val powers : PariGen.ctx -> args -> PariGen.gen

  (* `qfauto ctx args` invokes PARI/GP `qfauto` via `lib/math/linalg` `Lattice (qfauto)`.

     Equivalents: PARI/GP `qfauto`. *)
  val qfauto : PariGen.ctx -> args -> PariGen.gen

  (* `qfautoexport ctx args` invokes PARI/GP `qfautoexport` via `lib/math/linalg` `Lattice (qfautoexport)`.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfautoexport : PariGen.ctx -> args -> PariGen.gen

  (* `qfbil ctx args` invokes PARI/GP `qfbil` via `lib/math/linalg` `QuadForm (qfbil)`.

     Equivalents: PARI/GP `qfbil`. *)
  val qfbil : PariGen.ctx -> args -> PariGen.gen

  (* `qfcholesky ctx args` invokes PARI/GP `qfcholesky` via `lib/math/linalg` `QuadForm (qfcholesky)`.

     Equivalents: PARI/GP `qfcholesky`. *)
  val qfcholesky : PariGen.ctx -> args -> PariGen.gen

  (* `qfcvp ctx args` invokes PARI/GP `qfcvp` via `lib/math/linalg` `Lattice (qfcvp)`.

     Equivalents: PARI/GP `qfcvp`. *)
  val qfcvp : PariGen.ctx -> args -> PariGen.gen

  (* `qfeval ctx args` invokes PARI/GP `qfeval` via `lib/math/linalg` `QuadForm (qfeval)`.

     Equivalents: PARI/GP `qfeval`. *)
  val qfeval : PariGen.ctx -> args -> PariGen.gen

  (* `qfgaussred ctx args` invokes PARI/GP `qfgaussred` via `lib/math/linalg` `QuadForm (qfgaussred)`.

     Equivalents: PARI/GP `qfgaussred`. *)
  val qfgaussred : PariGen.ctx -> args -> PariGen.gen

  (* `qfisom ctx args` invokes PARI/GP `qfisom` via `lib/math/linalg` `Lattice (qfisom)`.

     Equivalents: PARI/GP `qfisom`. *)
  val qfisom : PariGen.ctx -> args -> PariGen.gen

  (* `qfisominit ctx args` invokes PARI/GP `qfisominit` via `lib/math/linalg` `Lattice (qfisominit)`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfisominit : PariGen.ctx -> args -> PariGen.gen

  (* `qfjacobi ctx args` invokes PARI/GP `qfjacobi` via `lib/math/linalg` `QuadForm (qfjacobi)`.

     Equivalents: PARI/GP `qfjacobi`. *)
  val qfjacobi : PariGen.ctx -> args -> PariGen.gen

  (* `qflll ctx args` invokes PARI/GP `qflll` via `lib/math/linalg` `Lattice (qflll)`.

     Equivalents: PARI/GP `qflll`. *)
  val qflll : PariGen.ctx -> args -> PariGen.gen

  (* `qflllgram ctx args` invokes PARI/GP `qflllgram` via `lib/math/linalg` `Lattice (qflllgram)`.

     Equivalents: PARI/GP `qflllgram`. *)
  val qflllgram : PariGen.ctx -> args -> PariGen.gen

  (* `qfminim ctx args` invokes PARI/GP `qfminim` via `lib/math/linalg` `Lattice (qfminim)`.

     Equivalents: PARI/GP `qfminim`. *)
  val qfminim : PariGen.ctx -> args -> PariGen.gen

  (* `qfminimize ctx args` invokes PARI/GP `qfminimize` via `lib/math/linalg` `QuadForm (qfminimize)`.

     Equivalents: PARI/GP `qfminimize`. *)
  val qfminimize : PariGen.ctx -> args -> PariGen.gen

  (* `qfnorm ctx args` invokes PARI/GP `qfnorm` via `lib/math/linalg` `QuadForm (qfnorm)`.

     Equivalents: PARI/GP `qfnorm`. *)
  val qfnorm : PariGen.ctx -> args -> PariGen.gen

  (* `qforbits ctx args` invokes PARI/GP `qforbits` via `lib/math/linalg` `Lattice (qforbits)`.

     Equivalents: PARI/GP `qforbits`. *)
  val qforbits : PariGen.ctx -> args -> PariGen.gen

  (* `qfparam ctx args` invokes PARI/GP `qfparam` via `lib/math/linalg` `QuadForm (qfparam)`.

     Equivalents: PARI/GP `qfparam`. *)
  val qfparam : PariGen.ctx -> args -> PariGen.gen

  (* `qfperfection ctx args` invokes PARI/GP `qfperfection` via `lib/math/linalg` `Lattice (qfperfection)`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfperfection : PariGen.ctx -> args -> PariGen.gen

  (* `qfrep ctx args` invokes PARI/GP `qfrep` via `lib/math/linalg` `Lattice (qfrep)`.

     Equivalents: PARI/GP `qfrep`. *)
  val qfrep : PariGen.ctx -> args -> PariGen.gen

  (* `qfsign ctx args` invokes PARI/GP `qfsign` via `lib/math/linalg` `QuadForm (qfsign)`.

     Equivalents: PARI/GP `qfsign`. *)
  val qfsign : PariGen.ctx -> args -> PariGen.gen

  (* `qfsolve ctx args` invokes PARI/GP `qfsolve` via `lib/math/linalg` `QuadForm (qfsolve)`.

     Equivalents: PARI/GP `qfsolve`. *)
  val qfsolve : PariGen.ctx -> args -> PariGen.gen

  (* `setbinop ctx args` invokes PARI/GP `setbinop` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setbinop)`.

     Equivalents: PARI/GP `setbinop`. *)
  val setbinop : PariGen.ctx -> args -> PariGen.gen

  (* `setdelta ctx args` invokes PARI/GP `setdelta` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setdelta)`.

     Equivalents: PARI/GP `setdelta`. *)
  val setdelta : PariGen.ctx -> args -> PariGen.gen

  (* `setintersect ctx args` invokes PARI/GP `setintersect` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setintersect)`.

     Equivalents: PARI/GP `setintersect`. *)
  val setintersect : PariGen.ctx -> args -> PariGen.gen

  (* `setisset ctx args` invokes PARI/GP `setisset` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setisset)`.

     Equivalents: PARI/GP `setisset`. *)
  val setisset : PariGen.ctx -> args -> PariGen.gen

  (* `setminus ctx args` invokes PARI/GP `setminus` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setminus)`.

     Equivalents: PARI/GP `setminus`. *)
  val setminus : PariGen.ctx -> args -> PariGen.gen

  (* `setsearch ctx args` invokes PARI/GP `setsearch` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setsearch)`.

     Equivalents: PARI/GP `setsearch`. *)
  val setsearch : PariGen.ctx -> args -> PariGen.gen

  (* `setunion ctx args` invokes PARI/GP `setunion` via `lib/math/linalg` `IntMat / RatMat / MatCtx (setunion)`.

     Equivalents: PARI/GP `setunion`. *)
  val setunion : PariGen.ctx -> args -> PariGen.gen

  (* `snfrank ctx args` invokes PARI/GP `snfrank` via `lib/math/linalg` `IntMat / RatMat (snfrank)`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfrank : PariGen.ctx -> args -> PariGen.gen

  (* `trace ctx args` invokes PARI/GP `trace` via `lib/math/linalg` `IntMat / RatMat (trace)`.

     Equivalents: PARI/GP `trace`. *)
  val trace : PariGen.ctx -> args -> PariGen.gen

  (* `vecextract ctx args` invokes PARI/GP `vecextract` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecextract)`.

     Equivalents: PARI/GP `vecextract`. *)
  val vecextract : PariGen.ctx -> args -> PariGen.gen

  (* `vecprod ctx args` invokes PARI/GP `vecprod` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecprod)`.

     Equivalents: PARI/GP `vecprod`. *)
  val vecprod : PariGen.ctx -> args -> PariGen.gen

  (* `vecsearch ctx args` invokes PARI/GP `vecsearch` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsearch)`.

     Equivalents: PARI/GP `vecsearch`. *)
  val vecsearch : PariGen.ctx -> args -> PariGen.gen

  (* `vecsort ctx args` invokes PARI/GP `vecsort` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsort)`.

     Equivalents: PARI/GP `vecsort`. *)
  val vecsort : PariGen.ctx -> args -> PariGen.gen

  (* `vecsum ctx args` invokes PARI/GP `vecsum` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsum)`.

     Equivalents: PARI/GP `vecsum`. *)
  val vecsum : PariGen.ctx -> args -> PariGen.gen

  (* `vector ctx args` invokes PARI/GP `vector` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vector)`.

     Equivalents: PARI/GP `vector`. *)
  val vector : PariGen.ctx -> args -> PariGen.gen

  (* `vectorsmall ctx args` invokes PARI/GP `vectorsmall` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorsmall)`.

     Equivalents: PARI/GP `vectorsmall`. *)
  val vectorsmall : PariGen.ctx -> args -> PariGen.gen

  (* `vectorv ctx args` invokes PARI/GP `vectorv` via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorv)`.

     Equivalents: PARI/GP `vectorv`. *)
  val vectorv : PariGen.ctx -> args -> PariGen.gen

  (* ---- Member functions (46 functions) ---- *)

  (* `m_a1 ctx x` extracts PARI/GP member `_.a1` from `x` via `lib/math/curve` `Ell accessor (.a1)`.

     Equivalents: PARI/GP `_.a1`. *)
  val m_a1 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a2 ctx x` extracts PARI/GP member `_.a2` from `x` via `lib/math/curve` `Ell accessor (.a2)`.

     Equivalents: PARI/GP `_.a2`. *)
  val m_a2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a3 ctx x` extracts PARI/GP member `_.a3` from `x` via `lib/math/curve` `Ell accessor (.a3)`.

     Equivalents: PARI/GP `_.a3`. *)
  val m_a3 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a4 ctx x` extracts PARI/GP member `_.a4` from `x` via `lib/math/curve` `Ell accessor (.a4)`.

     Equivalents: PARI/GP `_.a4`. *)
  val m_a4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_a6 ctx x` extracts PARI/GP member `_.a6` from `x` via `lib/math/curve` `Ell accessor (.a6)`.

     Equivalents: PARI/GP `_.a6`. *)
  val m_a6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_area ctx x` extracts PARI/GP member `_.area` from `x` via `lib/math/curve` `Ell accessor (.area)`.

     Equivalents: PARI/GP `_.area`. *)
  val m_area : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b2 ctx x` extracts PARI/GP member `_.b2` from `x` via `lib/math/curve` `Ell accessor (.b2)`.

     Equivalents: PARI/GP `_.b2`. *)
  val m_b2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b4 ctx x` extracts PARI/GP member `_.b4` from `x` via `lib/math/curve` `Ell accessor (.b4)`.

     Equivalents: PARI/GP `_.b4`. *)
  val m_b4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b6 ctx x` extracts PARI/GP member `_.b6` from `x` via `lib/math/curve` `Ell accessor (.b6)`.

     Equivalents: PARI/GP `_.b6`. *)
  val m_b6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_b8 ctx x` extracts PARI/GP member `_.b8` from `x` via `lib/math/curve` `Ell accessor (.b8)`.

     Equivalents: PARI/GP `_.b8`. *)
  val m_b8 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_bid ctx x` extracts PARI/GP member `_.bid` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bid)`.

     Equivalents: PARI/GP `_.bid`. *)
  val m_bid : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_bnf ctx x` extracts PARI/GP member `_.bnf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bnf)`.

     Equivalents: PARI/GP `_.bnf`. *)
  val m_bnf : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_c4 ctx x` extracts PARI/GP member `_.c4` from `x` via `lib/math/curve` `Ell accessor (.c4)`.

     Equivalents: PARI/GP `_.c4`. *)
  val m_c4 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_c6 ctx x` extracts PARI/GP member `_.c6` from `x` via `lib/math/curve` `Ell accessor (.c6)`.

     Equivalents: PARI/GP `_.c6`. *)
  val m_c6 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_clgp ctx x` extracts PARI/GP member `_.clgp` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.clgp)`.

     Equivalents: PARI/GP `_.clgp`. *)
  val m_clgp : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_codiff ctx x` extracts PARI/GP member `_.codiff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.codiff)`.

     Equivalents: PARI/GP `_.codiff`. *)
  val m_codiff : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_cyc ctx x` extracts PARI/GP member `_.cyc` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.cyc)`.

     Equivalents: PARI/GP `_.cyc`. *)
  val m_cyc : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_diff ctx x` extracts PARI/GP member `_.diff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.diff)`.

     Equivalents: PARI/GP `_.diff`. *)
  val m_diff : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_disc ctx x` extracts PARI/GP member `_.disc` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.disc)`.

     Equivalents: PARI/GP `_.disc`. *)
  val m_disc : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_e ctx x` extracts PARI/GP member `_.e` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.e)`.

     Equivalents: PARI/GP `_.e`. *)
  val m_e : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_eta ctx x` extracts PARI/GP member `_.eta` from `x` via `lib/math/curve` `Ell accessor (.eta)`.

     Equivalents: PARI/GP `_.eta`. *)
  val m_eta : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_f ctx x` extracts PARI/GP member `_.f` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.f)`.

     Equivalents: PARI/GP `_.f`. *)
  val m_f : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_fu ctx x` extracts PARI/GP member `_.fu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.fu)`.

     Equivalents: PARI/GP `_.fu`. *)
  val m_fu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_gen ctx x` extracts PARI/GP member `_.gen` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.gen)`.

     Equivalents: PARI/GP `_.gen`. *)
  val m_gen : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_group ctx x` extracts PARI/GP member `_.group` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.group)`.

     Equivalents: PARI/GP `_.group`. *)
  val m_group : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_index ctx x` extracts PARI/GP member `_.index` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.index)`.

     Equivalents: PARI/GP `_.index`. *)
  val m_index : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_j ctx x` extracts PARI/GP member `_.j` from `x` via `lib/math/curve` `Ell accessor (.j)`.

     Equivalents: PARI/GP `_.j`. *)
  val m_j : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_mod ctx x` extracts PARI/GP member `_.mod` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.mod)`.

     Equivalents: PARI/GP `_.mod`. *)
  val m_mod : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_nf ctx x` extracts PARI/GP member `_.nf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.nf)`.

     Equivalents: PARI/GP `_.nf`. *)
  val m_nf : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_no ctx x` extracts PARI/GP member `_.no` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.no)`.

     Equivalents: PARI/GP `_.no`. *)
  val m_no : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_normfu ctx x` extracts PARI/GP member `_.normfu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.normfu)`.

     Equivalents: PARI/GP `_.normfu`. *)
  val m_normfu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_omega ctx x` extracts PARI/GP member `_.omega` from `x` via `lib/math/curve` `Ell accessor (.omega)`.

     Equivalents: PARI/GP `_.omega`. *)
  val m_omega : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_orders ctx x` extracts PARI/GP member `_.orders` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.orders)`.

     Equivalents: PARI/GP `_.orders`. *)
  val m_orders : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_p ctx x` extracts PARI/GP member `_.p` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.p)`.

     Equivalents: PARI/GP `_.p`. *)
  val m_p : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_pol ctx x` extracts PARI/GP member `_.pol` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.pol)`.

     Equivalents: PARI/GP `_.pol`. *)
  val m_pol : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_polabs ctx x` extracts PARI/GP member `_.polabs` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.polabs)`.

     Equivalents: PARI/GP `_.polabs`. *)
  val m_polabs : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_r1 ctx x` extracts PARI/GP member `_.r1` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r1)`.

     Equivalents: PARI/GP `_.r1`. *)
  val m_r1 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_r2 ctx x` extracts PARI/GP member `_.r2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r2)`.

     Equivalents: PARI/GP `_.r2`. *)
  val m_r2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_reg ctx x` extracts PARI/GP member `_.reg` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.reg)`.

     Equivalents: PARI/GP `_.reg`. *)
  val m_reg : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_roots ctx x` extracts PARI/GP member `_.roots` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.roots)`.

     Equivalents: PARI/GP `_.roots`. *)
  val m_roots : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_sign ctx x` extracts PARI/GP member `_.sign` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.sign)`.

     Equivalents: PARI/GP `_.sign`. *)
  val m_sign : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_t2 ctx x` extracts PARI/GP member `_.t2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.t2)`.

     Equivalents: PARI/GP `_.t2`. *)
  val m_t2 : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_tate ctx x` extracts PARI/GP member `_.tate` from `x` via `lib/math/curve` `Ell accessor (.tate)`.

     Equivalents: PARI/GP `_.tate`. *)
  val m_tate : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_tu ctx x` extracts PARI/GP member `_.tu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.tu)`.

     Equivalents: PARI/GP `_.tu`. *)
  val m_tu : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_zk ctx x` extracts PARI/GP member `_.zk` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zk)`.

     Equivalents: PARI/GP `_.zk`. *)
  val m_zk : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* `m_zkst ctx x` extracts PARI/GP member `_.zkst` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zkst)`.

     Equivalents: PARI/GP `_.zkst`. *)
  val m_zkst : PariGen.ctx -> PariGen.gen -> PariGen.gen

  (* ---- Modular forms (69 functions) ---- *)

  (* `lfunmf ctx args` invokes PARI/GP `lfunmf` via `lib/math/modform` `ModForm (lfunmf)`.

     Equivalents: PARI/GP `lfunmf`. *)
  val lfunmf : PariGen.ctx -> args -> PariGen.gen

  (* `mfDelta ctx args` invokes PARI/GP `mfDelta` via `lib/math/modform` `ModForm (mfDelta)`.

     Equivalents: PARI/GP `mfDelta`. *)
  val mfDelta : PariGen.ctx -> args -> PariGen.gen

  (* `mfEH ctx args` invokes PARI/GP `mfEH` via `lib/math/modform` `ModForm (mfEH)`.

     Equivalents: PARI/GP `mfEH`. *)
  val mfEH : PariGen.ctx -> args -> PariGen.gen

  (* `mfEk ctx args` invokes PARI/GP `mfEk` via `lib/math/modform` `ModForm (mfEk)`.

     Equivalents: PARI/GP `mfEk`. *)
  val mfEk : PariGen.ctx -> args -> PariGen.gen

  (* `mfTheta ctx args` invokes PARI/GP `mfTheta` via `lib/math/modform` `ModForm (mfTheta)`.

     Equivalents: PARI/GP `mfTheta`. *)
  val mfTheta : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkin ctx args` invokes PARI/GP `mfatkin` via `lib/math/modform` `ModForm (mfatkin)`.

     Equivalents: PARI/GP `mfatkin`. *)
  val mfatkin : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkineigenvalues ctx args` invokes PARI/GP `mfatkineigenvalues` via `lib/math/modform` `ModForm (mfatkineigenvalues)`.

     Equivalents: PARI/GP `mfatkineigenvalues`. *)
  val mfatkineigenvalues : PariGen.ctx -> args -> PariGen.gen

  (* `mfatkininit ctx args` invokes PARI/GP `mfatkininit` via `lib/math/modform` `ModForm (mfatkininit)`.

     Equivalents: PARI/GP `mfatkininit`. *)
  val mfatkininit : PariGen.ctx -> args -> PariGen.gen

  (* `mfbasis ctx args` invokes PARI/GP `mfbasis` via `lib/math/modform` `ModForm (mfbasis)`.

     Equivalents: PARI/GP `mfbasis`. *)
  val mfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfbd ctx args` invokes PARI/GP `mfbd` via `lib/math/modform` `ModForm (mfbd)`.

     Equivalents: PARI/GP `mfbd`. *)
  val mfbd : PariGen.ctx -> args -> PariGen.gen

  (* `mfbracket ctx args` invokes PARI/GP `mfbracket` via `lib/math/modform` `ModForm (mfbracket)`.

     Equivalents: PARI/GP `mfbracket`. *)
  val mfbracket : PariGen.ctx -> args -> PariGen.gen

  (* `mfcoef ctx args` invokes PARI/GP `mfcoef` via `lib/math/modform` `ModForm (mfcoef)`.

     Equivalents: PARI/GP `mfcoef`. *)
  val mfcoef : PariGen.ctx -> args -> PariGen.gen

  (* `mfcoefs ctx args` invokes PARI/GP `mfcoefs` via `lib/math/modform` `ModForm (mfcoefs)`.

     Equivalents: PARI/GP `mfcoefs`. *)
  val mfcoefs : PariGen.ctx -> args -> PariGen.gen

  (* `mfconductor ctx args` invokes PARI/GP `mfconductor` via `lib/math/modform` `ModForm (mfconductor)`.

     Equivalents: PARI/GP `mfconductor`. *)
  val mfconductor : PariGen.ctx -> args -> PariGen.gen

  (* `mfcosets ctx args` invokes PARI/GP `mfcosets` via `lib/math/modform` `ModForm (mfcosets)`.

     Equivalents: PARI/GP `mfcosets`. *)
  val mfcosets : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspisregular ctx args` invokes PARI/GP `mfcuspisregular` via `lib/math/modform` `ModForm (mfcuspisregular)`.

     Equivalents: PARI/GP `mfcuspisregular`. *)
  val mfcuspisregular : PariGen.ctx -> args -> PariGen.gen

  (* `mfcusps ctx args` invokes PARI/GP `mfcusps` via `lib/math/modform` `ModForm (mfcusps)`.

     Equivalents: PARI/GP `mfcusps`. *)
  val mfcusps : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspval ctx args` invokes PARI/GP `mfcuspval` via `lib/math/modform` `ModForm (mfcuspval)`.

     Equivalents: PARI/GP `mfcuspval`. *)
  val mfcuspval : PariGen.ctx -> args -> PariGen.gen

  (* `mfcuspwidth ctx args` invokes PARI/GP `mfcuspwidth` via `lib/math/modform` `ModForm (mfcuspwidth)`.

     Equivalents: PARI/GP `mfcuspwidth`. *)
  val mfcuspwidth : PariGen.ctx -> args -> PariGen.gen

  (* `mfderiv ctx args` invokes PARI/GP `mfderiv` via `lib/math/modform` `ModForm (mfderiv)`.

     Equivalents: PARI/GP `mfderiv`. *)
  val mfderiv : PariGen.ctx -> args -> PariGen.gen

  (* `mfderivE2 ctx args` invokes PARI/GP `mfderivE2` via `lib/math/modform` `ModForm (mfderivE2)`.

     Equivalents: PARI/GP `mfderivE2`. *)
  val mfderivE2 : PariGen.ctx -> args -> PariGen.gen

  (* `mfdescribe ctx args` invokes PARI/GP `mfdescribe` via `lib/math/modform` `ModForm (mfdescribe)`.

     Equivalents: PARI/GP `mfdescribe`. *)
  val mfdescribe : PariGen.ctx -> args -> PariGen.gen

  (* `mfdim ctx args` invokes PARI/GP `mfdim` via `lib/math/modform` `ModForm (mfdim)`.

     Equivalents: PARI/GP `mfdim`. *)
  val mfdim : PariGen.ctx -> args -> PariGen.gen

  (* `mfdiv ctx args` invokes PARI/GP `mfdiv` via `lib/math/modform` `ModForm (mfdiv)`.

     Equivalents: PARI/GP `mfdiv`. *)
  val mfdiv : PariGen.ctx -> args -> PariGen.gen

  (* `mfeigenbasis ctx args` invokes PARI/GP `mfeigenbasis` via `lib/math/modform` `ModForm (mfeigenbasis)`.

     Equivalents: PARI/GP `mfeigenbasis`. *)
  val mfeigenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfeigensearch ctx args` invokes PARI/GP `mfeigensearch` via `lib/math/modform` `ModForm (mfeigensearch)`.

     Equivalents: PARI/GP `mfeigensearch`. *)
  val mfeigensearch : PariGen.ctx -> args -> PariGen.gen

  (* `mfeisenstein ctx args` invokes PARI/GP `mfeisenstein` via `lib/math/modform` `ModForm (mfeisenstein)`.

     Equivalents: PARI/GP `mfeisenstein`. *)
  val mfeisenstein : PariGen.ctx -> args -> PariGen.gen

  (* `mfembed ctx args` invokes PARI/GP `mfembed` via `lib/math/modform` `ModForm (mfembed)`.

     Equivalents: PARI/GP `mfembed`. *)
  val mfembed : PariGen.ctx -> args -> PariGen.gen

  (* `mfeval ctx args` invokes PARI/GP `mfeval` via `lib/math/modform` `ModForm (mfeval)`.

     Equivalents: PARI/GP `mfeval`. *)
  val mfeval : PariGen.ctx -> args -> PariGen.gen

  (* `mffields ctx args` invokes PARI/GP `mffields` via `lib/math/modform` `ModForm (mffields)`.

     Equivalents: PARI/GP `mffields`. *)
  val mffields : PariGen.ctx -> args -> PariGen.gen

  (* `mffromell ctx args` invokes PARI/GP `mffromell` via `lib/math/modform` `ModForm (mffromell)`.

     Equivalents: PARI/GP `mffromell`. *)
  val mffromell : PariGen.ctx -> args -> PariGen.gen

  (* `mffrometaquo ctx args` invokes PARI/GP `mffrometaquo` via `lib/math/modform` `ModForm (mffrometaquo)`.

     Equivalents: PARI/GP `mffrometaquo`. *)
  val mffrometaquo : PariGen.ctx -> args -> PariGen.gen

  (* `mffromlfun ctx args` invokes PARI/GP `mffromlfun` via `lib/math/lfun` `LFun.mfFromLfun`.

     Equivalents: PARI/GP `mffromlfun`. *)
  val mffromlfun : PariGen.ctx -> args -> PariGen.gen

  (* `mffromqf ctx args` invokes PARI/GP `mffromqf` via `lib/math/modform` `ModForm (mffromqf)`.

     Equivalents: PARI/GP `mffromqf`. *)
  val mffromqf : PariGen.ctx -> args -> PariGen.gen

  (* `mfgaloisprojrep ctx args` invokes PARI/GP `mfgaloisprojrep` via `lib/math/modform` `ModForm (mfgaloisprojrep)`.

     Equivalents: PARI/GP `mfgaloisprojrep`. *)
  val mfgaloisprojrep : PariGen.ctx -> args -> PariGen.gen

  (* `mfgaloistype ctx args` invokes PARI/GP `mfgaloistype` via `lib/math/modform` `ModForm (mfgaloistype)`.

     Equivalents: PARI/GP `mfgaloistype`. *)
  val mfgaloistype : PariGen.ctx -> args -> PariGen.gen

  (* `mfhecke ctx args` invokes PARI/GP `mfhecke` via `lib/math/modform` `ModForm (mfhecke)`.

     Equivalents: PARI/GP `mfhecke`. *)
  val mfhecke : PariGen.ctx -> args -> PariGen.gen

  (* `mfheckemat ctx args` invokes PARI/GP `mfheckemat` via `lib/math/modform` `ModForm (mfheckemat)`.

     Equivalents: PARI/GP `mfheckemat`. *)
  val mfheckemat : PariGen.ctx -> args -> PariGen.gen

  (* `mfinit ctx args` invokes PARI/GP `mfinit` via `lib/math/modform` `ModForm (mfinit)`.

     Equivalents: PARI/GP `mfinit`. *)
  val mfinit : PariGen.ctx -> args -> PariGen.gen

  (* `mfisCM ctx args` invokes PARI/GP `mfisCM` via `lib/math/modform` `ModForm (mfisCM)`.

     Equivalents: PARI/GP `mfisCM`. *)
  val mfisCM : PariGen.ctx -> args -> PariGen.gen

  (* `mfisequal ctx args` invokes PARI/GP `mfisequal` via `lib/math/modform` `ModForm (mfisequal)`.

     Equivalents: PARI/GP `mfisequal`. *)
  val mfisequal : PariGen.ctx -> args -> PariGen.gen

  (* `mfisetaquo ctx args` invokes PARI/GP `mfisetaquo` via `lib/math/modform` `ModForm (mfisetaquo)`.

     Equivalents: PARI/GP `mfisetaquo`. *)
  val mfisetaquo : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohnenbasis ctx args` invokes PARI/GP `mfkohnenbasis` via `lib/math/modform` `ModForm (mfkohnenbasis)`.

     Equivalents: PARI/GP `mfkohnenbasis`. *)
  val mfkohnenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohnenbijection ctx args` invokes PARI/GP `mfkohnenbijection` via `lib/math/modform` `ModForm (mfkohnenbijection)`.

     Equivalents: PARI/GP `mfkohnenbijection`. *)
  val mfkohnenbijection : PariGen.ctx -> args -> PariGen.gen

  (* `mfkohneneigenbasis ctx args` invokes PARI/GP `mfkohneneigenbasis` via `lib/math/modform` `ModForm (mfkohneneigenbasis)`.

     Equivalents: PARI/GP `mfkohneneigenbasis`. *)
  val mfkohneneigenbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mflinear ctx args` invokes PARI/GP `mflinear` via `lib/math/modform` `ModForm (mflinear)`.

     Equivalents: PARI/GP `mflinear`. *)
  val mflinear : PariGen.ctx -> args -> PariGen.gen

  (* `mfmanin ctx args` invokes PARI/GP `mfmanin` via `lib/math/modform` `ModForm (mfmanin)`.

     Equivalents: PARI/GP `mfmanin`. *)
  val mfmanin : PariGen.ctx -> args -> PariGen.gen

  (* `mfmul ctx args` invokes PARI/GP `mfmul` via `lib/math/modform` `ModForm (mfmul)`.

     Equivalents: PARI/GP `mfmul`. *)
  val mfmul : PariGen.ctx -> args -> PariGen.gen

  (* `mfnumcusps ctx args` invokes PARI/GP `mfnumcusps` via `lib/math/modform` `ModForm (mfnumcusps)`.

     Equivalents: PARI/GP `mfnumcusps`. *)
  val mfnumcusps : PariGen.ctx -> args -> PariGen.gen

  (* `mfparams ctx args` invokes PARI/GP `mfparams` via `lib/math/modform` `ModForm (mfparams)`.

     Equivalents: PARI/GP `mfparams`. *)
  val mfparams : PariGen.ctx -> args -> PariGen.gen

  (* `mfperiodpol ctx args` invokes PARI/GP `mfperiodpol` via `lib/math/modform` `ModForm (mfperiodpol)`.

     Equivalents: PARI/GP `mfperiodpol`. *)
  val mfperiodpol : PariGen.ctx -> args -> PariGen.gen

  (* `mfperiodpolbasis ctx args` invokes PARI/GP `mfperiodpolbasis` via `lib/math/modform` `ModForm (mfperiodpolbasis)`.

     Equivalents: PARI/GP `mfperiodpolbasis`. *)
  val mfperiodpolbasis : PariGen.ctx -> args -> PariGen.gen

  (* `mfpetersson ctx args` invokes PARI/GP `mfpetersson` via `lib/math/modform` `ModForm (mfpetersson)`.

     Equivalents: PARI/GP `mfpetersson`. *)
  val mfpetersson : PariGen.ctx -> args -> PariGen.gen

  (* `mfpow ctx args` invokes PARI/GP `mfpow` via `lib/math/modform` `ModForm (mfpow)`.

     Equivalents: PARI/GP `mfpow`. *)
  val mfpow : PariGen.ctx -> args -> PariGen.gen

  (* `mfsearch ctx args` invokes PARI/GP `mfsearch` via `lib/math/modform` `ModForm (mfsearch)`.

     Equivalents: PARI/GP `mfsearch`. *)
  val mfsearch : PariGen.ctx -> args -> PariGen.gen

  (* `mfshift ctx args` invokes PARI/GP `mfshift` via `lib/math/modform` `ModForm (mfshift)`.

     Equivalents: PARI/GP `mfshift`. *)
  val mfshift : PariGen.ctx -> args -> PariGen.gen

  (* `mfshimura ctx args` invokes PARI/GP `mfshimura` via `lib/math/modform` `ModForm (mfshimura)`.

     Equivalents: PARI/GP `mfshimura`. *)
  val mfshimura : PariGen.ctx -> args -> PariGen.gen

  (* `mfslashexpansion ctx args` invokes PARI/GP `mfslashexpansion` via `lib/math/modform` `ModForm (mfslashexpansion)`.

     Equivalents: PARI/GP `mfslashexpansion`. *)
  val mfslashexpansion : PariGen.ctx -> args -> PariGen.gen

  (* `mfspace ctx args` invokes PARI/GP `mfspace` via `lib/math/modform` `ModForm (mfspace)`.

     Equivalents: PARI/GP `mfspace`. *)
  val mfspace : PariGen.ctx -> args -> PariGen.gen

  (* `mfsplit ctx args` invokes PARI/GP `mfsplit` via `lib/math/modform` `ModForm (mfsplit)`.

     Equivalents: PARI/GP `mfsplit`. *)
  val mfsplit : PariGen.ctx -> args -> PariGen.gen

  (* `mfsturm ctx args` invokes PARI/GP `mfsturm` via `lib/math/modform` `ModForm (mfsturm)`.

     Equivalents: PARI/GP `mfsturm`. *)
  val mfsturm : PariGen.ctx -> args -> PariGen.gen

  (* `mfsymbol ctx args` invokes PARI/GP `mfsymbol` via `lib/math/modform` `ModForm (mfsymbol)`.

     Equivalents: PARI/GP `mfsymbol`. *)
  val mfsymbol : PariGen.ctx -> args -> PariGen.gen

  (* `mfsymboleval ctx args` invokes PARI/GP `mfsymboleval` via `lib/math/modform` `ModForm (mfsymboleval)`.

     Equivalents: PARI/GP `mfsymboleval`. *)
  val mfsymboleval : PariGen.ctx -> args -> PariGen.gen

  (* `mftaylor ctx args` invokes PARI/GP `mftaylor` via `lib/math/modform` `ModForm (mftaylor)`.

     Equivalents: PARI/GP `mftaylor`. *)
  val mftaylor : PariGen.ctx -> args -> PariGen.gen

  (* `mftobasis ctx args` invokes PARI/GP `mftobasis` via `lib/math/modform` `ModForm (mftobasis)`.

     Equivalents: PARI/GP `mftobasis`. *)
  val mftobasis : PariGen.ctx -> args -> PariGen.gen

  (* `mftocoset ctx args` invokes PARI/GP `mftocoset` via `lib/math/modform` `ModForm (mftocoset)`.

     Equivalents: PARI/GP `mftocoset`. *)
  val mftocoset : PariGen.ctx -> args -> PariGen.gen

  (* `mftonew ctx args` invokes PARI/GP `mftonew` via `lib/math/modform` `ModForm (mftonew)`.

     Equivalents: PARI/GP `mftonew`. *)
  val mftonew : PariGen.ctx -> args -> PariGen.gen

  (* `mftraceform ctx args` invokes PARI/GP `mftraceform` via `lib/math/modform` `ModForm (mftraceform)`.

     Equivalents: PARI/GP `mftraceform`. *)
  val mftraceform : PariGen.ctx -> args -> PariGen.gen

  (* `mftwist ctx args` invokes PARI/GP `mftwist` via `lib/math/modform` `ModForm (mftwist)`.

     Equivalents: PARI/GP `mftwist`. *)
  val mftwist : PariGen.ctx -> args -> PariGen.gen

  (* ---- Modular symbols (31 functions) ---- *)

  (* `msatkinlehner ctx args` invokes PARI/GP `msatkinlehner` via `lib/math/modform` `ModSym (msatkinlehner)`.

     Equivalents: PARI/GP `msatkinlehner`. *)
  val msatkinlehner : PariGen.ctx -> args -> PariGen.gen

  (* `mscosets ctx args` invokes PARI/GP `mscosets` via `lib/math/modform` `ModSym (mscosets)`.

     Equivalents: PARI/GP `mscosets`. *)
  val mscosets : PariGen.ctx -> args -> PariGen.gen

  (* `mscuspidal ctx args` invokes PARI/GP `mscuspidal` via `lib/math/modform` `ModSym (mscuspidal)`.

     Equivalents: PARI/GP `mscuspidal`. *)
  val mscuspidal : PariGen.ctx -> args -> PariGen.gen

  (* `msdim ctx args` invokes PARI/GP `msdim` via `lib/math/modform` `ModSym (msdim)`.

     Equivalents: PARI/GP `msdim`. *)
  val msdim : PariGen.ctx -> args -> PariGen.gen

  (* `mseisenstein ctx args` invokes PARI/GP `mseisenstein` via `lib/math/modform` `ModSym (mseisenstein)`.

     Equivalents: PARI/GP `mseisenstein`. *)
  val mseisenstein : PariGen.ctx -> args -> PariGen.gen

  (* `mseval ctx args` invokes PARI/GP `mseval` via `lib/math/modform` `ModSym (mseval)`.

     Equivalents: PARI/GP `mseval`. *)
  val mseval : PariGen.ctx -> args -> PariGen.gen

  (* `msfarey ctx args` invokes PARI/GP `msfarey` via `lib/math/modform` `ModSym (msfarey)`.

     Equivalents: PARI/GP `msfarey`. *)
  val msfarey : PariGen.ctx -> args -> PariGen.gen

  (* `msfromcusp ctx args` invokes PARI/GP `msfromcusp` via `lib/math/modform` `ModSym (msfromcusp)`.

     Equivalents: PARI/GP `msfromcusp`. *)
  val msfromcusp : PariGen.ctx -> args -> PariGen.gen

  (* `msfromell ctx args` invokes PARI/GP `msfromell` via `lib/math/modform` `ModSym (msfromell)`.

     Equivalents: PARI/GP `msfromell`. *)
  val msfromell : PariGen.ctx -> args -> PariGen.gen

  (* `msfromhecke ctx args` invokes PARI/GP `msfromhecke` via `lib/math/modform` `ModSym (msfromhecke)`.

     Equivalents: PARI/GP `msfromhecke`. *)
  val msfromhecke : PariGen.ctx -> args -> PariGen.gen

  (* `msgetlevel ctx args` invokes PARI/GP `msgetlevel` via `lib/math/modform` `ModSym (msgetlevel)`.

     Equivalents: PARI/GP `msgetlevel`. *)
  val msgetlevel : PariGen.ctx -> args -> PariGen.gen

  (* `msgetsign ctx args` invokes PARI/GP `msgetsign` via `lib/math/modform` `ModSym (msgetsign)`.

     Equivalents: PARI/GP `msgetsign`. *)
  val msgetsign : PariGen.ctx -> args -> PariGen.gen

  (* `msgetweight ctx args` invokes PARI/GP `msgetweight` via `lib/math/modform` `ModSym (msgetweight)`.

     Equivalents: PARI/GP `msgetweight`. *)
  val msgetweight : PariGen.ctx -> args -> PariGen.gen

  (* `mshecke ctx args` invokes PARI/GP `mshecke` via `lib/math/modform` `ModSym (mshecke)`.

     Equivalents: PARI/GP `mshecke`. *)
  val mshecke : PariGen.ctx -> args -> PariGen.gen

  (* `msinit ctx args` invokes PARI/GP `msinit` via `lib/math/modform` `ModSym (msinit)`.

     Equivalents: PARI/GP `msinit`. *)
  val msinit : PariGen.ctx -> args -> PariGen.gen

  (* `msissymbol ctx args` invokes PARI/GP `msissymbol` via `lib/math/modform` `ModSym (msissymbol)`.

     Equivalents: PARI/GP `msissymbol`. *)
  val msissymbol : PariGen.ctx -> args -> PariGen.gen

  (* `mslattice ctx args` invokes PARI/GP `mslattice` via `lib/math/modform` `ModSym (mslattice)`.

     Equivalents: PARI/GP `mslattice`. *)
  val mslattice : PariGen.ctx -> args -> PariGen.gen

  (* `msnew ctx args` invokes PARI/GP `msnew` via `lib/math/modform` `ModSym (msnew)`.

     Equivalents: PARI/GP `msnew`. *)
  val msnew : PariGen.ctx -> args -> PariGen.gen

  (* `msomseval ctx args` invokes PARI/GP `msomseval` via `lib/math/modform` `ModSym (msomseval)`.

     Equivalents: PARI/GP `msomseval`. *)
  val msomseval : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicL ctx args` invokes PARI/GP `mspadicL` via `lib/math/modform` `ModSym (mspadicL)`.

     Equivalents: PARI/GP `mspadicL`. *)
  val mspadicL : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicinit ctx args` invokes PARI/GP `mspadicinit` via `lib/math/modform` `ModSym (mspadicinit)`.

     Equivalents: PARI/GP `mspadicinit`. *)
  val mspadicinit : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicmoments ctx args` invokes PARI/GP `mspadicmoments` via `lib/math/modform` `ModSym (mspadicmoments)`.

     Equivalents: PARI/GP `mspadicmoments`. *)
  val mspadicmoments : PariGen.ctx -> args -> PariGen.gen

  (* `mspadicseries ctx args` invokes PARI/GP `mspadicseries` via `lib/math/modform` `ModSym (mspadicseries)`.

     Equivalents: PARI/GP `mspadicseries`. *)
  val mspadicseries : PariGen.ctx -> args -> PariGen.gen

  (* `mspathgens ctx args` invokes PARI/GP `mspathgens` via `lib/math/modform` `ModSym (mspathgens)`.

     Equivalents: PARI/GP `mspathgens`. *)
  val mspathgens : PariGen.ctx -> args -> PariGen.gen

  (* `mspathlog ctx args` invokes PARI/GP `mspathlog` via `lib/math/modform` `ModSym (mspathlog)`.

     Equivalents: PARI/GP `mspathlog`. *)
  val mspathlog : PariGen.ctx -> args -> PariGen.gen

  (* `mspetersson ctx args` invokes PARI/GP `mspetersson` via `lib/math/modform` `ModSym (mspetersson)`.

     Equivalents: PARI/GP `mspetersson`. *)
  val mspetersson : PariGen.ctx -> args -> PariGen.gen

  (* `mspolygon ctx args` invokes PARI/GP `mspolygon` via `lib/math/modform` `ModSym (mspolygon)`.

     Equivalents: PARI/GP `mspolygon`. *)
  val mspolygon : PariGen.ctx -> args -> PariGen.gen

  (* `msqexpansion ctx args` invokes PARI/GP `msqexpansion` via `lib/math/modform` `ModSym (msqexpansion)`.

     Equivalents: PARI/GP `msqexpansion`. *)
  val msqexpansion : PariGen.ctx -> args -> PariGen.gen

  (* `mssplit ctx args` invokes PARI/GP `mssplit` via `lib/math/modform` `ModSym (mssplit)`.

     Equivalents: PARI/GP `mssplit`. *)
  val mssplit : PariGen.ctx -> args -> PariGen.gen

  (* `msstar ctx args` invokes PARI/GP `msstar` via `lib/math/modform` `ModSym (msstar)`.

     Equivalents: PARI/GP `msstar`. *)
  val msstar : PariGen.ctx -> args -> PariGen.gen

  (* `mstooms ctx args` invokes PARI/GP `mstooms` via `lib/math/modform` `ModSym (mstooms)`.

     Equivalents: PARI/GP `mstooms`. *)
  val mstooms : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields (112 functions) ---- *)

  (* `bnfcertify ctx args` invokes PARI/GP `bnfcertify` via `lib/math/nf` `Bnf (bnfcertify)`.

     Equivalents: PARI/GP `bnfcertify`. *)
  val bnfcertify : PariGen.ctx -> args -> PariGen.gen

  (* `bnfdecodemodule ctx args` invokes PARI/GP `bnfdecodemodule` via `lib/math/nf` `Bnf (bnfdecodemodule)`.

     Equivalents: PARI/GP `bnfdecodemodule`. *)
  val bnfdecodemodule : PariGen.ctx -> args -> PariGen.gen

  (* `bnfinit ctx args` invokes PARI/GP `bnfinit` via `lib/math/nf` `Bnf (bnfinit)`.

     Equivalents: PARI/GP `bnfinit`. *)
  val bnfinit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisintnorm ctx args` invokes PARI/GP `bnfisintnorm` via `lib/math/nf` `Bnf (bnfisintnorm)`.

     Equivalents: PARI/GP `bnfisintnorm`. *)
  val bnfisintnorm : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisnorm ctx args` invokes PARI/GP `bnfisnorm` via `lib/math/nf` `Bnf (bnfisnorm)`.

     Equivalents: PARI/GP `bnfisnorm`. *)
  val bnfisnorm : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisprincipal ctx args` invokes PARI/GP `bnfisprincipal` via `lib/math/nf` `Bnf (bnfisprincipal)`.

     Equivalents: PARI/GP `bnfisprincipal`. *)
  val bnfisprincipal : PariGen.ctx -> args -> PariGen.gen

  (* `bnfissunit ctx args` invokes PARI/GP `bnfissunit` via `lib/math/nf` `Bnf (bnfissunit)`.

     Equivalents: PARI/GP `bnfissunit`. *)
  val bnfissunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfisunit ctx args` invokes PARI/GP `bnfisunit` via `lib/math/nf` `Bnf (bnfisunit)`.

     Equivalents: PARI/GP `bnfisunit`. *)
  val bnfisunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnflog ctx args` invokes PARI/GP `bnflog` via `lib/math/nf` `Bnf (bnflog)`.

     Equivalents: PARI/GP `bnflog`. *)
  val bnflog : PariGen.ctx -> args -> PariGen.gen

  (* `bnflogdegree ctx args` invokes PARI/GP `bnflogdegree` via `lib/math/nf` `Bnf (bnflogdegree)`.

     Equivalents: PARI/GP `bnflogdegree`. *)
  val bnflogdegree : PariGen.ctx -> args -> PariGen.gen

  (* `bnflogef ctx args` invokes PARI/GP `bnflogef` via `lib/math/nf` `Bnf (bnflogef)`.

     Equivalents: PARI/GP `bnflogef`. *)
  val bnflogef : PariGen.ctx -> args -> PariGen.gen

  (* `bnfnarrow ctx args` invokes PARI/GP `bnfnarrow` via `lib/math/nf` `Bnf (bnfnarrow)`.

     Equivalents: PARI/GP `bnfnarrow`. *)
  val bnfnarrow : PariGen.ctx -> args -> PariGen.gen

  (* `bnfsignunit ctx args` invokes PARI/GP `bnfsignunit` via `lib/math/nf` `Bnf (bnfsignunit)`.

     Equivalents: PARI/GP `bnfsignunit`. *)
  val bnfsignunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfsunit ctx args` invokes PARI/GP `bnfsunit` via `lib/math/nf` `Bnf (bnfsunit)`.

     Equivalents: PARI/GP `bnfsunit`. *)
  val bnfsunit : PariGen.ctx -> args -> PariGen.gen

  (* `bnfunits ctx args` invokes PARI/GP `bnfunits` via `lib/math/nf` `Bnf (bnfunits)`.

     Equivalents: PARI/GP `bnfunits`. *)
  val bnfunits : PariGen.ctx -> args -> PariGen.gen

  (* `dirzetak ctx args` invokes PARI/GP `dirzetak` via `lib/math/nf` `Bnf (dirzetak)`.

     Equivalents: PARI/GP `dirzetak`. *)
  val dirzetak : PariGen.ctx -> args -> PariGen.gen

  (* `factornf ctx args` invokes PARI/GP `factornf` via `lib/math/nf` `Nf (factornf)`.

     Equivalents: PARI/GP `factornf`. *)
  val factornf : PariGen.ctx -> args -> PariGen.gen

  (* `idealadd ctx args` invokes PARI/GP `idealadd` via `lib/math/nf` `Ideal (idealadd)`.

     Equivalents: PARI/GP `idealadd`. *)
  val idealadd : PariGen.ctx -> args -> PariGen.gen

  (* `idealaddtoone ctx args` invokes PARI/GP `idealaddtoone` via `lib/math/nf` `Ideal (idealaddtoone)`.

     Equivalents: PARI/GP `idealaddtoone`. *)
  val idealaddtoone : PariGen.ctx -> args -> PariGen.gen

  (* `idealappr ctx args` invokes PARI/GP `idealappr` via `lib/math/nf` `Ideal (idealappr)`.

     Equivalents: PARI/GP `idealappr`. *)
  val idealappr : PariGen.ctx -> args -> PariGen.gen

  (* `idealchinese ctx args` invokes PARI/GP `idealchinese` via `lib/math/nf` `Ideal (idealchinese)`.

     Equivalents: PARI/GP `idealchinese`. *)
  val idealchinese : PariGen.ctx -> args -> PariGen.gen

  (* `idealcoprime ctx args` invokes PARI/GP `idealcoprime` via `lib/math/nf` `Ideal (idealcoprime)`.

     Equivalents: PARI/GP `idealcoprime`. *)
  val idealcoprime : PariGen.ctx -> args -> PariGen.gen

  (* `idealdiv ctx args` invokes PARI/GP `idealdiv` via `lib/math/nf` `Ideal (idealdiv)`.

     Equivalents: PARI/GP `idealdiv`. *)
  val idealdiv : PariGen.ctx -> args -> PariGen.gen

  (* `idealdown ctx args` invokes PARI/GP `idealdown` via `lib/math/nf` `Ideal (idealdown)`.

     Equivalents: PARI/GP `idealdown`. *)
  val idealdown : PariGen.ctx -> args -> PariGen.gen

  (* `idealfactor ctx args` invokes PARI/GP `idealfactor` via `lib/math/nf` `Ideal (idealfactor)`.

     Equivalents: PARI/GP `idealfactor`. *)
  val idealfactor : PariGen.ctx -> args -> PariGen.gen

  (* `idealfactorback ctx args` invokes PARI/GP `idealfactorback` via `lib/math/nf` `Ideal (idealfactorback)`.

     Equivalents: PARI/GP `idealfactorback`. *)
  val idealfactorback : PariGen.ctx -> args -> PariGen.gen

  (* `idealfrobenius ctx args` invokes PARI/GP `idealfrobenius` via `lib/math/nf` `Ideal (idealfrobenius)`.

     Equivalents: PARI/GP `idealfrobenius`. *)
  val idealfrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `idealfromgens ctx args` invokes PARI/GP `idealfromgens` via `lib/math/nf` `Ideal (idealfromgens)`.

     Equivalents: PARI/GP `idealfromgens`. *)
  val idealfromgens : PariGen.ctx -> args -> PariGen.gen

  (* `idealhnf ctx args` invokes PARI/GP `idealhnf` via `lib/math/nf` `Ideal (idealhnf)`.

     Equivalents: PARI/GP `idealhnf`. *)
  val idealhnf : PariGen.ctx -> args -> PariGen.gen

  (* `idealintersect ctx args` invokes PARI/GP `idealintersect` via `lib/math/nf` `Ideal (idealintersect)`.

     Equivalents: PARI/GP `idealintersect`. *)
  val idealintersect : PariGen.ctx -> args -> PariGen.gen

  (* `idealinv ctx args` invokes PARI/GP `idealinv` via `lib/math/nf` `Ideal (idealinv)`.

     Equivalents: PARI/GP `idealinv`. *)
  val idealinv : PariGen.ctx -> args -> PariGen.gen

  (* `idealismaximal ctx args` invokes PARI/GP `idealismaximal` via `lib/math/nf` `Ideal (idealismaximal)`.

     Equivalents: PARI/GP `idealismaximal`. *)
  val idealismaximal : PariGen.ctx -> args -> PariGen.gen

  (* `idealispower ctx args` invokes PARI/GP `idealispower` via `lib/math/nf` `Ideal (idealispower)`.

     Equivalents: PARI/GP `idealispower`. *)
  val idealispower : PariGen.ctx -> args -> PariGen.gen

  (* `ideallist ctx args` invokes PARI/GP `ideallist` via `lib/math/nf` `Ideal (ideallist)`.

     Equivalents: PARI/GP `ideallist`. *)
  val ideallist : PariGen.ctx -> args -> PariGen.gen

  (* `ideallistarch ctx args` invokes PARI/GP `ideallistarch` via `lib/math/nf` `Ideal (ideallistarch)`.

     Equivalents: PARI/GP `ideallistarch`. *)
  val ideallistarch : PariGen.ctx -> args -> PariGen.gen

  (* `ideallog ctx args` invokes PARI/GP `ideallog` via `lib/math/nf` `Ideal (ideallog)`.

     Equivalents: PARI/GP `ideallog`. *)
  val ideallog : PariGen.ctx -> args -> PariGen.gen

  (* `idealmin ctx args` invokes PARI/GP `idealmin` via `lib/math/nf` `Ideal (idealmin)`.

     Equivalents: PARI/GP `idealmin`. *)
  val idealmin : PariGen.ctx -> args -> PariGen.gen

  (* `idealmul ctx args` invokes PARI/GP `idealmul` via `lib/math/nf` `Ideal (idealmul)`.

     Equivalents: PARI/GP `idealmul`. *)
  val idealmul : PariGen.ctx -> args -> PariGen.gen

  (* `idealnorm ctx args` invokes PARI/GP `idealnorm` via `lib/math/nf` `Ideal (idealnorm)`.

     Equivalents: PARI/GP `idealnorm`. *)
  val idealnorm : PariGen.ctx -> args -> PariGen.gen

  (* `idealnumden ctx args` invokes PARI/GP `idealnumden` via `lib/math/nf` `Ideal (idealnumden)`.

     Equivalents: PARI/GP `idealnumden`. *)
  val idealnumden : PariGen.ctx -> args -> PariGen.gen

  (* `idealpow ctx args` invokes PARI/GP `idealpow` via `lib/math/nf` `Ideal (idealpow)`.

     Equivalents: PARI/GP `idealpow`. *)
  val idealpow : PariGen.ctx -> args -> PariGen.gen

  (* `idealprimedec ctx args` invokes PARI/GP `idealprimedec` via `lib/math/nf` `Ideal (idealprimedec)`.

     Equivalents: PARI/GP `idealprimedec`. *)
  val idealprimedec : PariGen.ctx -> args -> PariGen.gen

  (* `idealprincipalunits ctx args` invokes PARI/GP `idealprincipalunits` via `lib/math/nf` `Ideal (idealprincipalunits)`.

     Equivalents: PARI/GP `idealprincipalunits`. *)
  val idealprincipalunits : PariGen.ctx -> args -> PariGen.gen

  (* `idealramgroups ctx args` invokes PARI/GP `idealramgroups` via `lib/math/nf` `Ideal (idealramgroups)`.

     Equivalents: PARI/GP `idealramgroups`. *)
  val idealramgroups : PariGen.ctx -> args -> PariGen.gen

  (* `idealred ctx args` invokes PARI/GP `idealred` via `lib/math/nf` `Ideal (idealred)`.

     Equivalents: PARI/GP `idealred`. *)
  val idealred : PariGen.ctx -> args -> PariGen.gen

  (* `idealredmodpower ctx args` invokes PARI/GP `idealredmodpower` via `lib/math/nf` `Ideal (idealredmodpower)`.

     Equivalents: PARI/GP `idealredmodpower`. *)
  val idealredmodpower : PariGen.ctx -> args -> PariGen.gen

  (* `idealstar ctx args` invokes PARI/GP `idealstar` via `lib/math/nf` `Ideal (idealstar)`.

     Equivalents: PARI/GP `idealstar`. *)
  val idealstar : PariGen.ctx -> args -> PariGen.gen

  (* `idealtwoelt ctx args` invokes PARI/GP `idealtwoelt` via `lib/math/nf` `Ideal (idealtwoelt)`.

     Equivalents: PARI/GP `idealtwoelt`. *)
  val idealtwoelt : PariGen.ctx -> args -> PariGen.gen

  (* `idealval ctx args` invokes PARI/GP `idealval` via `lib/math/nf` `Ideal (idealval)`.

     Equivalents: PARI/GP `idealval`. *)
  val idealval : PariGen.ctx -> args -> PariGen.gen

  (* `matalgtobasis ctx args` invokes PARI/GP `matalgtobasis` via `lib/math/nf` `Nf (matalgtobasis)`.

     Equivalents: PARI/GP `matalgtobasis`. *)
  val matalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `matbasistoalg ctx args` invokes PARI/GP `matbasistoalg` via `lib/math/nf` `Nf (matbasistoalg)`.

     Equivalents: PARI/GP `matbasistoalg`. *)
  val matbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `modreverse ctx args` invokes PARI/GP `modreverse` via `lib/math/nf` `Nf (modreverse)`.

     Equivalents: PARI/GP `modreverse`. *)
  val modreverse : PariGen.ctx -> args -> PariGen.gen

  (* `newtonpoly ctx args` invokes PARI/GP `newtonpoly` via `lib/math/padic` `PadicPoly.newtonPoly`.

     Equivalents: PARI/GP `newtonpoly`. *)
  val newtonpoly : PariGen.ctx -> args -> PariGen.gen

  (* `nfalgtobasis ctx args` invokes PARI/GP `nfalgtobasis` via `lib/math/nf` `Nf (nfalgtobasis)`.

     Equivalents: PARI/GP `nfalgtobasis`. *)
  val nfalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `nfbasis ctx args` invokes PARI/GP `nfbasis` via `lib/math/nf` `Nf (nfbasis)`.

     Equivalents: PARI/GP `nfbasis`. *)
  val nfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `nfbasistoalg ctx args` invokes PARI/GP `nfbasistoalg` via `lib/math/nf` `Nf (nfbasistoalg)`.

     Equivalents: PARI/GP `nfbasistoalg`. *)
  val nfbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `nfcertify ctx args` invokes PARI/GP `nfcertify` via `lib/math/nf` `Nf (nfcertify)`.

     Equivalents: PARI/GP `nfcertify`. *)
  val nfcertify : PariGen.ctx -> args -> PariGen.gen

  (* `nfcompositum ctx args` invokes PARI/GP `nfcompositum` via `lib/math/nf` `Nf (nfcompositum)`.

     Equivalents: PARI/GP `nfcompositum`. *)
  val nfcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `nfdisc ctx args` invokes PARI/GP `nfdisc` via `lib/math/nf` `Nf (nfdisc)`.

     Equivalents: PARI/GP `nfdisc`. *)
  val nfdisc : PariGen.ctx -> args -> PariGen.gen

  (* `nfdiscfactors ctx args` invokes PARI/GP `nfdiscfactors` via `lib/math/nf` `Nf (nfdiscfactors)`.

     Equivalents: PARI/GP `nfdiscfactors`. *)
  val nfdiscfactors : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltadd ctx args` invokes PARI/GP `nfeltadd` via `lib/math/nf` `Nf (nfeltadd)`.

     Equivalents: PARI/GP `nfeltadd`. *)
  val nfeltadd : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdiv ctx args` invokes PARI/GP `nfeltdiv` via `lib/math/nf` `Nf (nfeltdiv)`.

     Equivalents: PARI/GP `nfeltdiv`. *)
  val nfeltdiv : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdiveuc ctx args` invokes PARI/GP `nfeltdiveuc` via `lib/math/nf` `Nf (nfeltdiveuc)`.

     Equivalents: PARI/GP `nfeltdiveuc`. *)
  val nfeltdiveuc : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdivmodpr ctx args` invokes PARI/GP `nfeltdivmodpr` via `lib/math/nf` `Nf (nfeltdivmodpr)`.

     Equivalents: PARI/GP `nfeltdivmodpr`. *)
  val nfeltdivmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltdivrem ctx args` invokes PARI/GP `nfeltdivrem` via `lib/math/nf` `Nf (nfeltdivrem)`.

     Equivalents: PARI/GP `nfeltdivrem`. *)
  val nfeltdivrem : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltembed ctx args` invokes PARI/GP `nfeltembed` via `lib/math/nf` `Nf (nfeltembed)`.

     Equivalents: PARI/GP `nfeltembed`. *)
  val nfeltembed : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltispower ctx args` invokes PARI/GP `nfeltispower` via `lib/math/nf` `Nf (nfeltispower)`.

     Equivalents: PARI/GP `nfeltispower`. *)
  val nfeltispower : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltissquare ctx args` invokes PARI/GP `nfeltissquare` via `lib/math/nf` `Nf (nfeltissquare)`.

     Equivalents: PARI/GP `nfeltissquare`. *)
  val nfeltissquare : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmod ctx args` invokes PARI/GP `nfeltmod` via `lib/math/nf` `Nf (nfeltmod)`.

     Equivalents: PARI/GP `nfeltmod`. *)
  val nfeltmod : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmul ctx args` invokes PARI/GP `nfeltmul` via `lib/math/nf` `Nf (nfeltmul)`.

     Equivalents: PARI/GP `nfeltmul`. *)
  val nfeltmul : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltmulmodpr ctx args` invokes PARI/GP `nfeltmulmodpr` via `lib/math/nf` `Nf (nfeltmulmodpr)`.

     Equivalents: PARI/GP `nfeltmulmodpr`. *)
  val nfeltmulmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltnorm ctx args` invokes PARI/GP `nfeltnorm` via `lib/math/nf` `Nf (nfeltnorm)`.

     Equivalents: PARI/GP `nfeltnorm`. *)
  val nfeltnorm : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltpow ctx args` invokes PARI/GP `nfeltpow` via `lib/math/nf` `Nf (nfeltpow)`.

     Equivalents: PARI/GP `nfeltpow`. *)
  val nfeltpow : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltpowmodpr ctx args` invokes PARI/GP `nfeltpowmodpr` via `lib/math/nf` `Nf (nfeltpowmodpr)`.

     Equivalents: PARI/GP `nfeltpowmodpr`. *)
  val nfeltpowmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltreduce ctx args` invokes PARI/GP `nfeltreduce` via `lib/math/nf` `Nf (nfeltreduce)`.

     Equivalents: PARI/GP `nfeltreduce`. *)
  val nfeltreduce : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltreducemodpr ctx args` invokes PARI/GP `nfeltreducemodpr` via `lib/math/nf` `Nf (nfeltreducemodpr)`.

     Equivalents: PARI/GP `nfeltreducemodpr`. *)
  val nfeltreducemodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltsign ctx args` invokes PARI/GP `nfeltsign` via `lib/math/nf` `Nf (nfeltsign)`.

     Equivalents: PARI/GP `nfeltsign`. *)
  val nfeltsign : PariGen.ctx -> args -> PariGen.gen

  (* `nfelttrace ctx args` invokes PARI/GP `nfelttrace` via `lib/math/nf` `Nf (nfelttrace)`.

     Equivalents: PARI/GP `nfelttrace`. *)
  val nfelttrace : PariGen.ctx -> args -> PariGen.gen

  (* `nfeltval ctx args` invokes PARI/GP `nfeltval` via `lib/math/nf` `Nf (nfeltval)`.

     Equivalents: PARI/GP `nfeltval`. *)
  val nfeltval : PariGen.ctx -> args -> PariGen.gen

  (* `nffactor ctx args` invokes PARI/GP `nffactor` via `lib/math/nf` `Nf (nffactor)`.

     Equivalents: PARI/GP `nffactor`. *)
  val nffactor : PariGen.ctx -> args -> PariGen.gen

  (* `nffactorback ctx args` invokes PARI/GP `nffactorback` via `lib/math/nf` `Nf (nffactorback)`.

     Equivalents: PARI/GP `nffactorback`. *)
  val nffactorback : PariGen.ctx -> args -> PariGen.gen

  (* `nffactormod ctx args` invokes PARI/GP `nffactormod` via `lib/math/nf` `Nf (nffactormod)`.

     Equivalents: PARI/GP `nffactormod`. *)
  val nffactormod : PariGen.ctx -> args -> PariGen.gen

  (* `nfgaloisapply ctx args` invokes PARI/GP `nfgaloisapply` via `lib/math/nf` `Nf (nfgaloisapply)`.

     Equivalents: PARI/GP `nfgaloisapply`. *)
  val nfgaloisapply : PariGen.ctx -> args -> PariGen.gen

  (* `nfgaloisconj ctx args` invokes PARI/GP `nfgaloisconj` via `lib/math/nf` `Nf (nfgaloisconj)`.

     Equivalents: PARI/GP `nfgaloisconj`. *)
  val nfgaloisconj : PariGen.ctx -> args -> PariGen.gen

  (* `nfhilbert ctx args` invokes PARI/GP `nfhilbert` via `lib/math/nf` `Nf (nfhilbert)`.

     Equivalents: PARI/GP `nfhilbert`. *)
  val nfhilbert : PariGen.ctx -> args -> PariGen.gen

  (* `nfinit ctx args` invokes PARI/GP `nfinit` via `lib/math/nf` `Nf (nfinit)`.

     Equivalents: PARI/GP `nfinit`. *)
  val nfinit : PariGen.ctx -> args -> PariGen.gen

  (* `nfisideal ctx args` invokes PARI/GP `nfisideal` via `lib/math/nf` `Nf (nfisideal)`.

     Equivalents: PARI/GP `nfisideal`. *)
  val nfisideal : PariGen.ctx -> args -> PariGen.gen

  (* `nfisincl ctx args` invokes PARI/GP `nfisincl` via `lib/math/nf` `Nf (nfisincl)`.

     Equivalents: PARI/GP `nfisincl`. *)
  val nfisincl : PariGen.ctx -> args -> PariGen.gen

  (* `nfisisom ctx args` invokes PARI/GP `nfisisom` via `lib/math/nf` `Nf (nfisisom)`.

     Equivalents: PARI/GP `nfisisom`. *)
  val nfisisom : PariGen.ctx -> args -> PariGen.gen

  (* `nfislocalpower ctx args` invokes PARI/GP `nfislocalpower` via `lib/math/nf` `Nf (nfislocalpower)`.

     Equivalents: PARI/GP `nfislocalpower`. *)
  val nfislocalpower : PariGen.ctx -> args -> PariGen.gen

  (* `nfkermodpr ctx args` invokes PARI/GP `nfkermodpr` via `lib/math/nf` `Nf (nfkermodpr)`.

     Equivalents: PARI/GP `nfkermodpr`. *)
  val nfkermodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodpr ctx args` invokes PARI/GP `nfmodpr` via `lib/math/nf` `Nf (nfmodpr)`.

     Equivalents: PARI/GP `nfmodpr`. *)
  val nfmodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodprinit ctx args` invokes PARI/GP `nfmodprinit` via `lib/math/nf` `Nf (nfmodprinit)`.

     Equivalents: PARI/GP `nfmodprinit`. *)
  val nfmodprinit : PariGen.ctx -> args -> PariGen.gen

  (* `nfmodprlift ctx args` invokes PARI/GP `nfmodprlift` via `lib/math/nf` `Nf (nfmodprlift)`.

     Equivalents: PARI/GP `nfmodprlift`. *)
  val nfmodprlift : PariGen.ctx -> args -> PariGen.gen

  (* `nfnewprec ctx args` invokes PARI/GP `nfnewprec` via `lib/math/nf` `Nf (nfnewprec)`.

     Equivalents: PARI/GP `nfnewprec`. *)
  val nfnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `nfpolsturm ctx args` invokes PARI/GP `nfpolsturm` via `lib/math/nf` `Nf (nfpolsturm)`.

     Equivalents: PARI/GP `nfpolsturm`. *)
  val nfpolsturm : PariGen.ctx -> args -> PariGen.gen

  (* `nfroots ctx args` invokes PARI/GP `nfroots` via `lib/math/nf` `Nf (nfroots)`.

     Equivalents: PARI/GP `nfroots`. *)
  val nfroots : PariGen.ctx -> args -> PariGen.gen

  (* `nfrootsof1 ctx args` invokes PARI/GP `nfrootsof1` via `lib/math/nf` `Nf (nfrootsof1)`.

     Equivalents: PARI/GP `nfrootsof1`. *)
  val nfrootsof1 : PariGen.ctx -> args -> PariGen.gen

  (* `nfsolvemodpr ctx args` invokes PARI/GP `nfsolvemodpr` via `lib/math/nf` `Nf (nfsolvemodpr)`.

     Equivalents: PARI/GP `nfsolvemodpr`. *)
  val nfsolvemodpr : PariGen.ctx -> args -> PariGen.gen

  (* `nfsplitting ctx args` invokes PARI/GP `nfsplitting` via `lib/math/nf` `Nf (nfsplitting)`.

     Equivalents: PARI/GP `nfsplitting`. *)
  val nfsplitting : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfields ctx args` invokes PARI/GP `nfsubfields` via `lib/math/nf` `Nf (nfsubfields)`.

     Equivalents: PARI/GP `nfsubfields`. *)
  val nfsubfields : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfieldscm ctx args` invokes PARI/GP `nfsubfieldscm` via `lib/math/nf` `Nf (nfsubfieldscm)`.

     Equivalents: PARI/GP `nfsubfieldscm`. *)
  val nfsubfieldscm : PariGen.ctx -> args -> PariGen.gen

  (* `nfsubfieldsmax ctx args` invokes PARI/GP `nfsubfieldsmax` via `lib/math/nf` `Nf (nfsubfieldsmax)`.

     Equivalents: PARI/GP `nfsubfieldsmax`. *)
  val nfsubfieldsmax : PariGen.ctx -> args -> PariGen.gen

  (* `nfweilheight ctx args` invokes PARI/GP `nfweilheight` via `lib/math/nf` `Nf (nfweilheight)`.

     Equivalents: PARI/GP `nfweilheight`. *)
  val nfweilheight : PariGen.ctx -> args -> PariGen.gen

  (* `polcompositum ctx args` invokes PARI/GP `polcompositum` via `lib/math/nf` `Nf (polcompositum)`.

     Equivalents: PARI/GP `polcompositum`. *)
  val polcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `polgalois ctx args` invokes PARI/GP `polgalois` via `lib/math/nf` `Galois.polGalois`.

     Equivalents: PARI/GP `polgalois`. *)
  val polgalois : PariGen.ctx -> args -> PariGen.gen

  (* `polred ctx args` invokes PARI/GP `polred` via `lib/math/nf` `Nf (polred)`.

     Equivalents: PARI/GP `polred`. *)
  val polred : PariGen.ctx -> args -> PariGen.gen

  (* `polredabs ctx args` invokes PARI/GP `polredabs` via `lib/math/nf` `Nf (polredabs)`.

     Equivalents: PARI/GP `polredabs`. *)
  val polredabs : PariGen.ctx -> args -> PariGen.gen

  (* `polredbest ctx args` invokes PARI/GP `polredbest` via `lib/math/nf` `Nf (polredbest)`.

     Equivalents: PARI/GP `polredbest`. *)
  val polredbest : PariGen.ctx -> args -> PariGen.gen

  (* `polredord ctx args` invokes PARI/GP `polredord` via `lib/math/nf` `Nf (polredord)`.

     Equivalents: PARI/GP `polredord`. *)
  val polredord : PariGen.ctx -> args -> PariGen.gen

  (* `poltschirnhaus ctx args` invokes PARI/GP `poltschirnhaus` via `lib/math/nf` `Nf (poltschirnhaus)`.

     Equivalents: PARI/GP `poltschirnhaus`. *)
  val poltschirnhaus : PariGen.ctx -> args -> PariGen.gen

  (* `subgrouplist ctx args` invokes PARI/GP `subgrouplist` via `lib/math/algebra` `AbelianGroup.subgroupList`.

     Equivalents: PARI/GP `subgrouplist`. *)
  val subgrouplist : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields galois (55 functions) ---- *)

  (* `bnrL1 ctx args` invokes PARI/GP `bnrL1` via `lib/math/nf` `Bnr (bnrL1)`.

     Equivalents: PARI/GP `bnrL1`. *)
  val bnrL1 : PariGen.ctx -> args -> PariGen.gen

  (* `bnrchar ctx args` invokes PARI/GP `bnrchar` via `lib/math/nf` `Bnr (bnrchar)`.

     Equivalents: PARI/GP `bnrchar`. *)
  val bnrchar : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassfield ctx args` invokes PARI/GP `bnrclassfield` via `lib/math/nf` `Bnr (bnrclassfield)`.

     Equivalents: PARI/GP `bnrclassfield`. *)
  val bnrclassfield : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassno ctx args` invokes PARI/GP `bnrclassno` via `lib/math/nf` `Bnr (bnrclassno)`.

     Equivalents: PARI/GP `bnrclassno`. *)
  val bnrclassno : PariGen.ctx -> args -> PariGen.gen

  (* `bnrclassnolist ctx args` invokes PARI/GP `bnrclassnolist` via `lib/math/nf` `Bnr (bnrclassnolist)`.

     Equivalents: PARI/GP `bnrclassnolist`. *)
  val bnrclassnolist : PariGen.ctx -> args -> PariGen.gen

  (* `bnrcompositum ctx args` invokes PARI/GP `bnrcompositum` via `lib/math/nf` `Bnr (bnrcompositum)`.

     Equivalents: PARI/GP `bnrcompositum`. *)
  val bnrcompositum : PariGen.ctx -> args -> PariGen.gen

  (* `bnrconductor ctx args` invokes PARI/GP `bnrconductor` via `lib/math/nf` `Bnr (bnrconductor)`.

     Equivalents: PARI/GP `bnrconductor`. *)
  val bnrconductor : PariGen.ctx -> args -> PariGen.gen

  (* `bnrconductorofchar ctx args` invokes PARI/GP `bnrconductorofchar` via `lib/math/nf` `Bnr (bnrconductorofchar)`.

     Equivalents: PARI/GP `bnrconductorofchar`. *)
  val bnrconductorofchar : PariGen.ctx -> args -> PariGen.gen

  (* `bnrdisc ctx args` invokes PARI/GP `bnrdisc` via `lib/math/nf` `Bnr (bnrdisc)`.

     Equivalents: PARI/GP `bnrdisc`. *)
  val bnrdisc : PariGen.ctx -> args -> PariGen.gen

  (* `bnrdisclist ctx args` invokes PARI/GP `bnrdisclist` via `lib/math/nf` `Bnr (bnrdisclist)`.

     Equivalents: PARI/GP `bnrdisclist`. *)
  val bnrdisclist : PariGen.ctx -> args -> PariGen.gen

  (* `bnrgaloisapply ctx args` invokes PARI/GP `bnrgaloisapply` via `lib/math/nf` `Bnr (bnrgaloisapply)`.

     Equivalents: PARI/GP `bnrgaloisapply`. *)
  val bnrgaloisapply : PariGen.ctx -> args -> PariGen.gen

  (* `bnrgaloismatrix ctx args` invokes PARI/GP `bnrgaloismatrix` via `lib/math/nf` `Bnr (bnrgaloismatrix)`.

     Equivalents: PARI/GP `bnrgaloismatrix`. *)
  val bnrgaloismatrix : PariGen.ctx -> args -> PariGen.gen

  (* `bnrinit ctx args` invokes PARI/GP `bnrinit` via `lib/math/nf` `Bnr (bnrinit)`.

     Equivalents: PARI/GP `bnrinit`. *)
  val bnrinit : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisconductor ctx args` invokes PARI/GP `bnrisconductor` via `lib/math/nf` `Bnr (bnrisconductor)`.

     Equivalents: PARI/GP `bnrisconductor`. *)
  val bnrisconductor : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisgalois ctx args` invokes PARI/GP `bnrisgalois` via `lib/math/nf` `Bnr (bnrisgalois)`.

     Equivalents: PARI/GP `bnrisgalois`. *)
  val bnrisgalois : PariGen.ctx -> args -> PariGen.gen

  (* `bnrisprincipal ctx args` invokes PARI/GP `bnrisprincipal` via `lib/math/nf` `Bnr (bnrisprincipal)`.

     Equivalents: PARI/GP `bnrisprincipal`. *)
  val bnrisprincipal : PariGen.ctx -> args -> PariGen.gen

  (* `bnrmap ctx args` invokes PARI/GP `bnrmap` via `lib/math/nf` `Bnr (bnrmap)`.

     Equivalents: PARI/GP `bnrmap`. *)
  val bnrmap : PariGen.ctx -> args -> PariGen.gen

  (* `bnrrootnumber ctx args` invokes PARI/GP `bnrrootnumber` via `lib/math/nf` `Bnr (bnrrootnumber)`.

     Equivalents: PARI/GP `bnrrootnumber`. *)
  val bnrrootnumber : PariGen.ctx -> args -> PariGen.gen

  (* `bnrstark ctx args` invokes PARI/GP `bnrstark` via `lib/math/nf` `Bnr (bnrstark)`.

     Equivalents: PARI/GP `bnrstark`. *)
  val bnrstark : PariGen.ctx -> args -> PariGen.gen

  (* `bnrstarkunit ctx args` invokes PARI/GP `bnrstarkunit` via `lib/math/nf` `Bnr (bnrstarkunit)`.

     Equivalents: PARI/GP `bnrstarkunit`. *)
  val bnrstarkunit : PariGen.ctx -> args -> PariGen.gen

  (* `galoischardet ctx args` invokes PARI/GP `galoischardet` via `lib/math/nf` `Galois (galoischardet)`.

     Equivalents: PARI/GP `galoischardet`. *)
  val galoischardet : PariGen.ctx -> args -> PariGen.gen

  (* `galoischarpoly ctx args` invokes PARI/GP `galoischarpoly` via `lib/math/nf` `Galois (galoischarpoly)`.

     Equivalents: PARI/GP `galoischarpoly`. *)
  val galoischarpoly : PariGen.ctx -> args -> PariGen.gen

  (* `galoischartable ctx args` invokes PARI/GP `galoischartable` via `lib/math/nf` `Galois (galoischartable)`.

     Equivalents: PARI/GP `galoischartable`. *)
  val galoischartable : PariGen.ctx -> args -> PariGen.gen

  (* `galoisconjclasses ctx args` invokes PARI/GP `galoisconjclasses` via `lib/math/nf` `Galois (galoisconjclasses)`.

     Equivalents: PARI/GP `galoisconjclasses`. *)
  val galoisconjclasses : PariGen.ctx -> args -> PariGen.gen

  (* `galoisexport ctx args` invokes PARI/GP `galoisexport` via `lib/math/nf` `Galois (galoisexport)`.

     Equivalents: PARI/GP `galoisexport`. *)
  val galoisexport : PariGen.ctx -> args -> PariGen.gen

  (* `galoisfixedfield ctx args` invokes PARI/GP `galoisfixedfield` via `lib/math/nf` `Galois (galoisfixedfield)`.

     Equivalents: PARI/GP `galoisfixedfield`. *)
  val galoisfixedfield : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetgroup ctx args` invokes PARI/GP `galoisgetgroup` via `lib/math/nf` `Galois (galoisgetgroup)`.

     Equivalents: PARI/GP `galoisgetgroup`. *)
  val galoisgetgroup : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetname ctx args` invokes PARI/GP `galoisgetname` via `lib/math/nf` `Galois (galoisgetname)`.

     Equivalents: PARI/GP `galoisgetname`. *)
  val galoisgetname : PariGen.ctx -> args -> PariGen.gen

  (* `galoisgetpol ctx args` invokes PARI/GP `galoisgetpol` via `lib/math/nf` `Galois (galoisgetpol)`.

     Equivalents: PARI/GP `galoisgetpol`. *)
  val galoisgetpol : PariGen.ctx -> args -> PariGen.gen

  (* `galoisidentify ctx args` invokes PARI/GP `galoisidentify` via `lib/math/nf` `Galois (galoisidentify)`.

     Equivalents: PARI/GP `galoisidentify`. *)
  val galoisidentify : PariGen.ctx -> args -> PariGen.gen

  (* `galoisinit ctx args` invokes PARI/GP `galoisinit` via `lib/math/nf` `Galois (galoisinit)`.

     Equivalents: PARI/GP `galoisinit`. *)
  val galoisinit : PariGen.ctx -> args -> PariGen.gen

  (* `galoisisabelian ctx args` invokes PARI/GP `galoisisabelian` via `lib/math/nf` `Galois (galoisisabelian)`.

     Equivalents: PARI/GP `galoisisabelian`. *)
  val galoisisabelian : PariGen.ctx -> args -> PariGen.gen

  (* `galoisisnormal ctx args` invokes PARI/GP `galoisisnormal` via `lib/math/nf` `Galois (galoisisnormal)`.

     Equivalents: PARI/GP `galoisisnormal`. *)
  val galoisisnormal : PariGen.ctx -> args -> PariGen.gen

  (* `galoisorder ctx args` invokes PARI/GP `galoisorder` via `lib/math/nf` `Galois (galoisorder)`.

     Equivalents: PARI/GP `galoisorder`. *)
  val galoisorder : PariGen.ctx -> args -> PariGen.gen

  (* `galoispermtopol ctx args` invokes PARI/GP `galoispermtopol` via `lib/math/nf` `Galois (galoispermtopol)`.

     Equivalents: PARI/GP `galoispermtopol`. *)
  val galoispermtopol : PariGen.ctx -> args -> PariGen.gen

  (* `galoissplittinginit ctx args` invokes PARI/GP `galoissplittinginit` via `lib/math/nf` `Galois (galoissplittinginit)`.

     Equivalents: PARI/GP `galoissplittinginit`. *)
  val galoissplittinginit : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubcyclo ctx args` invokes PARI/GP `galoissubcyclo` via `lib/math/nf` `Galois (galoissubcyclo)`.

     Equivalents: PARI/GP `galoissubcyclo`. *)
  val galoissubcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubfields ctx args` invokes PARI/GP `galoissubfields` via `lib/math/nf` `Galois (galoissubfields)`.

     Equivalents: PARI/GP `galoissubfields`. *)
  val galoissubfields : PariGen.ctx -> args -> PariGen.gen

  (* `galoissubgroups ctx args` invokes PARI/GP `galoissubgroups` via `lib/math/nf` `Galois (galoissubgroups)`.

     Equivalents: PARI/GP `galoissubgroups`. *)
  val galoissubgroups : PariGen.ctx -> args -> PariGen.gen

  (* `gcharalgebraic ctx args` invokes PARI/GP `gcharalgebraic` via `lib/math/nf` `GChar (gcharalgebraic)`.

     Equivalents: PARI/GP `gcharalgebraic`. *)
  val gcharalgebraic : PariGen.ctx -> args -> PariGen.gen

  (* `gcharconductor ctx args` invokes PARI/GP `gcharconductor` via `lib/math/nf` `GChar (gcharconductor)`.

     Equivalents: PARI/GP `gcharconductor`. *)
  val gcharconductor : PariGen.ctx -> args -> PariGen.gen

  (* `gcharduallog ctx args` invokes PARI/GP `gcharduallog` via `lib/math/nf` `GChar (gcharduallog)`.

     Equivalents: PARI/GP `gcharduallog`. *)
  val gcharduallog : PariGen.ctx -> args -> PariGen.gen

  (* `gchareval ctx args` invokes PARI/GP `gchareval` via `lib/math/nf` `GChar (gchareval)`.

     Equivalents: PARI/GP `gchareval`. *)
  val gchareval : PariGen.ctx -> args -> PariGen.gen

  (* `gcharidentify ctx args` invokes PARI/GP `gcharidentify` via `lib/math/nf` `GChar (gcharidentify)`.

     Equivalents: PARI/GP `gcharidentify`. *)
  val gcharidentify : PariGen.ctx -> args -> PariGen.gen

  (* `gcharinit ctx args` invokes PARI/GP `gcharinit` via `lib/math/nf` `GChar (gcharinit)`.

     Equivalents: PARI/GP `gcharinit`. *)
  val gcharinit : PariGen.ctx -> args -> PariGen.gen

  (* `gcharisalgebraic ctx args` invokes PARI/GP `gcharisalgebraic` via `lib/math/nf` `GChar (gcharisalgebraic)`.

     Equivalents: PARI/GP `gcharisalgebraic`. *)
  val gcharisalgebraic : PariGen.ctx -> args -> PariGen.gen

  (* `gcharlocal ctx args` invokes PARI/GP `gcharlocal` via `lib/math/nf` `GChar (gcharlocal)`.

     Equivalents: PARI/GP `gcharlocal`. *)
  val gcharlocal : PariGen.ctx -> args -> PariGen.gen

  (* `gcharlog ctx args` invokes PARI/GP `gcharlog` via `lib/math/nf` `GChar (gcharlog)`.

     Equivalents: PARI/GP `gcharlog`. *)
  val gcharlog : PariGen.ctx -> args -> PariGen.gen

  (* `gcharnewprec ctx args` invokes PARI/GP `gcharnewprec` via `lib/math/nf` `GChar (gcharnewprec)`.

     Equivalents: PARI/GP `gcharnewprec`. *)
  val gcharnewprec : PariGen.ctx -> args -> PariGen.gen

  (* `nfgrunwaldwang ctx args` invokes PARI/GP `nfgrunwaldwang` via `lib/math/nf` `Bnr (nfgrunwaldwang)`.

     Equivalents: PARI/GP `nfgrunwaldwang`. *)
  val nfgrunwaldwang : PariGen.ctx -> args -> PariGen.gen

  (* `nflist ctx args` invokes PARI/GP `nflist` via `lib/math/nf` `NfTables (nflist)`.

     Equivalents: PARI/GP `nflist`. *)
  val nflist : PariGen.ctx -> args -> PariGen.gen

  (* `nfresolvent ctx args` invokes PARI/GP `nfresolvent` via `lib/math/nf` `Galois (nfresolvent)`.

     Equivalents: PARI/GP `nfresolvent`. *)
  val nfresolvent : PariGen.ctx -> args -> PariGen.gen

  (* `subcyclohminus ctx args` invokes PARI/GP `subcyclohminus` via `lib/math/nf` `NfTables (subcyclohminus)`.

     Equivalents: PARI/GP `subcyclohminus`. *)
  val subcyclohminus : PariGen.ctx -> args -> PariGen.gen

  (* `subcycloiwasawa ctx args` invokes PARI/GP `subcycloiwasawa` via `lib/math/nf` `NfTables (subcycloiwasawa)`.

     Equivalents: PARI/GP `subcycloiwasawa`. *)
  val subcycloiwasawa : PariGen.ctx -> args -> PariGen.gen

  (* `subcyclopclgp ctx args` invokes PARI/GP `subcyclopclgp` via `lib/math/nf` `NfTables (subcyclopclgp)`.

     Equivalents: PARI/GP `subcyclopclgp`. *)
  val subcyclopclgp : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number fields relative (45 functions) ---- *)

  (* `nfdetint ctx args` invokes PARI/GP `nfdetint` via `lib/math/nf` `Rnf (nfdetint)`.

     Equivalents: PARI/GP `nfdetint`. *)
  val nfdetint : PariGen.ctx -> args -> PariGen.gen

  (* `nfhnf ctx args` invokes PARI/GP `nfhnf` via `lib/math/nf` `Rnf (nfhnf)`.

     Equivalents: PARI/GP `nfhnf`. *)
  val nfhnf : PariGen.ctx -> args -> PariGen.gen

  (* `nfhnfmod ctx args` invokes PARI/GP `nfhnfmod` via `lib/math/nf` `Rnf (nfhnfmod)`.

     Equivalents: PARI/GP `nfhnfmod`. *)
  val nfhnfmod : PariGen.ctx -> args -> PariGen.gen

  (* `nfsnf ctx args` invokes PARI/GP `nfsnf` via `lib/math/nf` `Rnf (nfsnf)`.

     Equivalents: PARI/GP `nfsnf`. *)
  val nfsnf : PariGen.ctx -> args -> PariGen.gen

  (* `rnfalgtobasis ctx args` invokes PARI/GP `rnfalgtobasis` via `lib/math/nf` `Rnf (rnfalgtobasis)`.

     Equivalents: PARI/GP `rnfalgtobasis`. *)
  val rnfalgtobasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfbasis ctx args` invokes PARI/GP `rnfbasis` via `lib/math/nf` `Rnf (rnfbasis)`.

     Equivalents: PARI/GP `rnfbasis`. *)
  val rnfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfbasistoalg ctx args` invokes PARI/GP `rnfbasistoalg` via `lib/math/nf` `Rnf (rnfbasistoalg)`.

     Equivalents: PARI/GP `rnfbasistoalg`. *)
  val rnfbasistoalg : PariGen.ctx -> args -> PariGen.gen

  (* `rnfcharpoly ctx args` invokes PARI/GP `rnfcharpoly` via `lib/math/nf` `Rnf (rnfcharpoly)`.

     Equivalents: PARI/GP `rnfcharpoly`. *)
  val rnfcharpoly : PariGen.ctx -> args -> PariGen.gen

  (* `rnfconductor ctx args` invokes PARI/GP `rnfconductor` via `lib/math/nf` `Rnf (rnfconductor)`.

     Equivalents: PARI/GP `rnfconductor`. *)
  val rnfconductor : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdedekind ctx args` invokes PARI/GP `rnfdedekind` via `lib/math/nf` `Rnf (rnfdedekind)`.

     Equivalents: PARI/GP `rnfdedekind`. *)
  val rnfdedekind : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdet ctx args` invokes PARI/GP `rnfdet` via `lib/math/nf` `Rnf (rnfdet)`.

     Equivalents: PARI/GP `rnfdet`. *)
  val rnfdet : PariGen.ctx -> args -> PariGen.gen

  (* `rnfdisc ctx args` invokes PARI/GP `rnfdisc` via `lib/math/nf` `Rnf (rnfdisc)`.

     Equivalents: PARI/GP `rnfdisc`. *)
  val rnfdisc : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltabstorel ctx args` invokes PARI/GP `rnfeltabstorel` via `lib/math/nf` `Rnf (rnfeltabstorel)`.

     Equivalents: PARI/GP `rnfeltabstorel`. *)
  val rnfeltabstorel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltdown ctx args` invokes PARI/GP `rnfeltdown` via `lib/math/nf` `Rnf (rnfeltdown)`.

     Equivalents: PARI/GP `rnfeltdown`. *)
  val rnfeltdown : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltnorm ctx args` invokes PARI/GP `rnfeltnorm` via `lib/math/nf` `Rnf (rnfeltnorm)`.

     Equivalents: PARI/GP `rnfeltnorm`. *)
  val rnfeltnorm : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltreltoabs ctx args` invokes PARI/GP `rnfeltreltoabs` via `lib/math/nf` `Rnf (rnfeltreltoabs)`.

     Equivalents: PARI/GP `rnfeltreltoabs`. *)
  val rnfeltreltoabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfelttrace ctx args` invokes PARI/GP `rnfelttrace` via `lib/math/nf` `Rnf (rnfelttrace)`.

     Equivalents: PARI/GP `rnfelttrace`. *)
  val rnfelttrace : PariGen.ctx -> args -> PariGen.gen

  (* `rnfeltup ctx args` invokes PARI/GP `rnfeltup` via `lib/math/nf` `Rnf (rnfeltup)`.

     Equivalents: PARI/GP `rnfeltup`. *)
  val rnfeltup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfequation ctx args` invokes PARI/GP `rnfequation` via `lib/math/nf` `Rnf (rnfequation)`.

     Equivalents: PARI/GP `rnfequation`. *)
  val rnfequation : PariGen.ctx -> args -> PariGen.gen

  (* `rnfhnfbasis ctx args` invokes PARI/GP `rnfhnfbasis` via `lib/math/nf` `Rnf (rnfhnfbasis)`.

     Equivalents: PARI/GP `rnfhnfbasis`. *)
  val rnfhnfbasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealabstorel ctx args` invokes PARI/GP `rnfidealabstorel` via `lib/math/nf` `Rnf (rnfidealabstorel)`.

     Equivalents: PARI/GP `rnfidealabstorel`. *)
  val rnfidealabstorel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealdown ctx args` invokes PARI/GP `rnfidealdown` via `lib/math/nf` `Rnf (rnfidealdown)`.

     Equivalents: PARI/GP `rnfidealdown`. *)
  val rnfidealdown : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealfactor ctx args` invokes PARI/GP `rnfidealfactor` via `lib/math/nf` `Rnf (rnfidealfactor)`.

     Equivalents: PARI/GP `rnfidealfactor`. *)
  val rnfidealfactor : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealhnf ctx args` invokes PARI/GP `rnfidealhnf` via `lib/math/nf` `Rnf (rnfidealhnf)`.

     Equivalents: PARI/GP `rnfidealhnf`. *)
  val rnfidealhnf : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealmul ctx args` invokes PARI/GP `rnfidealmul` via `lib/math/nf` `Rnf (rnfidealmul)`.

     Equivalents: PARI/GP `rnfidealmul`. *)
  val rnfidealmul : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealnormabs ctx args` invokes PARI/GP `rnfidealnormabs` via `lib/math/nf` `Rnf (rnfidealnormabs)`.

     Equivalents: PARI/GP `rnfidealnormabs`. *)
  val rnfidealnormabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealnormrel ctx args` invokes PARI/GP `rnfidealnormrel` via `lib/math/nf` `Rnf (rnfidealnormrel)`.

     Equivalents: PARI/GP `rnfidealnormrel`. *)
  val rnfidealnormrel : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealprimedec ctx args` invokes PARI/GP `rnfidealprimedec` via `lib/math/nf` `Rnf (rnfidealprimedec)`.

     Equivalents: PARI/GP `rnfidealprimedec`. *)
  val rnfidealprimedec : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealreltoabs ctx args` invokes PARI/GP `rnfidealreltoabs` via `lib/math/nf` `Rnf (rnfidealreltoabs)`.

     Equivalents: PARI/GP `rnfidealreltoabs`. *)
  val rnfidealreltoabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealtwoelt ctx args` invokes PARI/GP `rnfidealtwoelt` via `lib/math/nf` `Rnf (rnfidealtwoelt)`.

     Equivalents: PARI/GP `rnfidealtwoelt`. *)
  val rnfidealtwoelt : PariGen.ctx -> args -> PariGen.gen

  (* `rnfidealup ctx args` invokes PARI/GP `rnfidealup` via `lib/math/nf` `Rnf (rnfidealup)`.

     Equivalents: PARI/GP `rnfidealup`. *)
  val rnfidealup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfinit ctx args` invokes PARI/GP `rnfinit` via `lib/math/nf` `Rnf (rnfinit)`.

     Equivalents: PARI/GP `rnfinit`. *)
  val rnfinit : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisabelian ctx args` invokes PARI/GP `rnfisabelian` via `lib/math/nf` `Rnf (rnfisabelian)`.

     Equivalents: PARI/GP `rnfisabelian`. *)
  val rnfisabelian : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisfree ctx args` invokes PARI/GP `rnfisfree` via `lib/math/nf` `Rnf (rnfisfree)`.

     Equivalents: PARI/GP `rnfisfree`. *)
  val rnfisfree : PariGen.ctx -> args -> PariGen.gen

  (* `rnfislocalcyclo ctx args` invokes PARI/GP `rnfislocalcyclo` via `lib/math/nf` `Rnf (rnfislocalcyclo)`.

     Equivalents: PARI/GP `rnfislocalcyclo`. *)
  val rnfislocalcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisnorm ctx args` invokes PARI/GP `rnfisnorm` via `lib/math/nf` `Rnf (rnfisnorm)`.

     Equivalents: PARI/GP `rnfisnorm`. *)
  val rnfisnorm : PariGen.ctx -> args -> PariGen.gen

  (* `rnfisnorminit ctx args` invokes PARI/GP `rnfisnorminit` via `lib/math/nf` `Rnf (rnfisnorminit)`.

     Equivalents: PARI/GP `rnfisnorminit`. *)
  val rnfisnorminit : PariGen.ctx -> args -> PariGen.gen

  (* `rnfkummer ctx args` invokes PARI/GP `rnfkummer` via `lib/math/nf` `Rnf (rnfkummer)`.

     Equivalents: PARI/GP `rnfkummer`. *)
  val rnfkummer : PariGen.ctx -> args -> PariGen.gen

  (* `rnflllgram ctx args` invokes PARI/GP `rnflllgram` via `lib/math/nf` `Rnf (rnflllgram)`.

     Equivalents: PARI/GP `rnflllgram`. *)
  val rnflllgram : PariGen.ctx -> args -> PariGen.gen

  (* `rnfnormgroup ctx args` invokes PARI/GP `rnfnormgroup` via `lib/math/nf` `Rnf (rnfnormgroup)`.

     Equivalents: PARI/GP `rnfnormgroup`. *)
  val rnfnormgroup : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolred ctx args` invokes PARI/GP `rnfpolred` via `lib/math/nf` `Rnf (rnfpolred)`.

     Equivalents: PARI/GP `rnfpolred`. *)
  val rnfpolred : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolredabs ctx args` invokes PARI/GP `rnfpolredabs` via `lib/math/nf` `Rnf (rnfpolredabs)`.

     Equivalents: PARI/GP `rnfpolredabs`. *)
  val rnfpolredabs : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpolredbest ctx args` invokes PARI/GP `rnfpolredbest` via `lib/math/nf` `Rnf (rnfpolredbest)`.

     Equivalents: PARI/GP `rnfpolredbest`. *)
  val rnfpolredbest : PariGen.ctx -> args -> PariGen.gen

  (* `rnfpseudobasis ctx args` invokes PARI/GP `rnfpseudobasis` via `lib/math/nf` `Rnf (rnfpseudobasis)`.

     Equivalents: PARI/GP `rnfpseudobasis`. *)
  val rnfpseudobasis : PariGen.ctx -> args -> PariGen.gen

  (* `rnfsteinitz ctx args` invokes PARI/GP `rnfsteinitz` via `lib/math/nf` `Rnf (rnfsteinitz)`.

     Equivalents: PARI/GP `rnfsteinitz`. *)
  val rnfsteinitz : PariGen.ctx -> args -> PariGen.gen

  (* ---- Number theoretical (67 functions) ---- *)

  (* `addprimes ctx args` invokes PARI/GP `addprimes` via `lib/math/nt` `FactorInt (addprimes)`.

     Equivalents: PARI/GP `addprimes`. *)
  val addprimes : PariGen.ctx -> args -> PariGen.gen

  (* `bigomega ctx args` invokes PARI/GP `bigomega` via `lib/math/nt` `ArithFn (bigomega)`.

     Equivalents: PARI/GP `bigomega`. *)
  val bigomega : PariGen.ctx -> args -> PariGen.gen

  (* `core ctx args` invokes PARI/GP `core` via `lib/math/nt` `ArithFn (core)`.

     Equivalents: PARI/GP `core`. *)
  val core : PariGen.ctx -> args -> PariGen.gen

  (* `coredisc ctx args` invokes PARI/GP `coredisc` via `lib/math/nt` `ArithFn (coredisc)`.

     Equivalents: PARI/GP `coredisc`. *)
  val coredisc : PariGen.ctx -> args -> PariGen.gen

  (* `dirdiv ctx args` invokes PARI/GP `dirdiv` via `lib/math/nt` `ArithFn (dirdiv)`.

     Equivalents: PARI/GP `dirdiv`. *)
  val dirdiv : PariGen.ctx -> args -> PariGen.gen

  (* `direuler ctx args` invokes PARI/GP `direuler` via `lib/math/nt` `ArithFn (direuler)`.

     Equivalents: PARI/GP `direuler`. *)
  val direuler : PariGen.ctx -> args -> PariGen.gen

  (* `dirmul ctx args` invokes PARI/GP `dirmul` via `lib/math/nt` `ArithFn (dirmul)`.

     Equivalents: PARI/GP `dirmul`. *)
  val dirmul : PariGen.ctx -> args -> PariGen.gen

  (* `dirpowerssum ctx args` invokes PARI/GP `dirpowerssum` via `lib/math/nt` `ArithFn (dirpowerssum)`.

     Equivalents: PARI/GP `dirpowerssum`. *)
  val dirpowerssum : PariGen.ctx -> args -> PariGen.gen

  (* `divisors ctx args` invokes PARI/GP `divisors` via `lib/math/nt` `FactorInt (divisors)`.

     Equivalents: PARI/GP `divisors`. *)
  val divisors : PariGen.ctx -> args -> PariGen.gen

  (* `divisorslenstra ctx args` invokes PARI/GP `divisorslenstra` via `lib/math/nt` `FactorInt (divisorslenstra)`.

     Equivalents: PARI/GP `divisorslenstra`. *)
  val divisorslenstra : PariGen.ctx -> args -> PariGen.gen

  (* `eulerphi ctx args` invokes PARI/GP `eulerphi` via `lib/math/nt` `ArithFn (eulerphi)`.

     Equivalents: PARI/GP `eulerphi`. *)
  val eulerphi : PariGen.ctx -> args -> PariGen.gen

  (* `factor ctx args` invokes PARI/GP `factor` via `lib/math/poly` `PolyCtx / PolyFactor (factor)`.

     Equivalents: PARI/GP `factor`. *)
  val factor : PariGen.ctx -> args -> PariGen.gen

  (* `factorback ctx args` invokes PARI/GP `factorback` via `lib/math/nt` `FactorInt (factorback)`.

     Equivalents: PARI/GP `factorback`. *)
  val factorback : PariGen.ctx -> args -> PariGen.gen

  (* `factorcantor ctx args` invokes PARI/GP `factorcantor` via `lib/math/poly` `PolyCtx / PolyFactor (factorcantor)`.

     Equivalents: PARI/GP `factorcantor`. *)
  val factorcantor : PariGen.ctx -> args -> PariGen.gen

  (* `factorff ctx args` invokes PARI/GP `factorff` via `lib/math/poly` `PolyCtx / PolyFactor (factorff)`.

     Equivalents: PARI/GP `factorff`. *)
  val factorff : PariGen.ctx -> args -> PariGen.gen

  (* `factorial ctx args` invokes PARI/GP `factorial` via `lib/math/nt` `Comb.factorial`.

     Equivalents: PARI/GP `factorial`. *)
  val factorial : PariGen.ctx -> args -> PariGen.gen

  (* `factorint ctx args` invokes PARI/GP `factorint` via `lib/math/nt` `FactorInt (factorint)`.

     Equivalents: PARI/GP `factorint`. *)
  val factorint : PariGen.ctx -> args -> PariGen.gen

  (* `factormod ctx args` invokes PARI/GP `factormod` via `lib/math/poly` `PolyCtx / PolyFactor (factormod)`.

     Equivalents: PARI/GP `factormod`. *)
  val factormod : PariGen.ctx -> args -> PariGen.gen

  (* `factormodDDF ctx args` invokes PARI/GP `factormodDDF` via `lib/math/poly` `PolyCtx / PolyFactor (factormodDDF)`.

     Equivalents: PARI/GP `factormodDDF`. *)
  val factormodDDF : PariGen.ctx -> args -> PariGen.gen

  (* `factormodSQF ctx args` invokes PARI/GP `factormodSQF` via `lib/math/poly` `PolyCtx / PolyFactor (factormodSQF)`.

     Equivalents: PARI/GP `factormodSQF`. *)
  val factormodSQF : PariGen.ctx -> args -> PariGen.gen

  (* `factormodcyclo ctx args` invokes PARI/GP `factormodcyclo` via `lib/math/poly` `PolyCtx / PolyFactor (factormodcyclo)`.

     Equivalents: PARI/GP `factormodcyclo`. *)
  val factormodcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `ffcompomap ctx args` invokes PARI/GP `ffcompomap` via `lib/math/algebra` `FiniteField (ffcompomap)`.

     Equivalents: PARI/GP `ffcompomap`. *)
  val ffcompomap : PariGen.ctx -> args -> PariGen.gen

  (* `ffembed ctx args` invokes PARI/GP `ffembed` via `lib/math/algebra` `FiniteField (ffembed)`.

     Equivalents: PARI/GP `ffembed`. *)
  val ffembed : PariGen.ctx -> args -> PariGen.gen

  (* `ffextend ctx args` invokes PARI/GP `ffextend` via `lib/math/algebra` `FiniteField (ffextend)`.

     Equivalents: PARI/GP `ffextend`. *)
  val ffextend : PariGen.ctx -> args -> PariGen.gen

  (* `fffrobenius ctx args` invokes PARI/GP `fffrobenius` via `lib/math/algebra` `FiniteField (fffrobenius)`.

     Equivalents: PARI/GP `fffrobenius`. *)
  val fffrobenius : PariGen.ctx -> args -> PariGen.gen

  (* `ffgen ctx args` invokes PARI/GP `ffgen` via `lib/math/algebra` `FiniteField (ffgen)`.

     Equivalents: PARI/GP `ffgen`. *)
  val ffgen : PariGen.ctx -> args -> PariGen.gen

  (* `ffinit ctx args` invokes PARI/GP `ffinit` via `lib/math/algebra` `FiniteField (ffinit)`.

     Equivalents: PARI/GP `ffinit`. *)
  val ffinit : PariGen.ctx -> args -> PariGen.gen

  (* `ffinvmap ctx args` invokes PARI/GP `ffinvmap` via `lib/math/algebra` `FiniteField (ffinvmap)`.

     Equivalents: PARI/GP `ffinvmap`. *)
  val ffinvmap : PariGen.ctx -> args -> PariGen.gen

  (* `fflog ctx args` invokes PARI/GP `fflog` via `lib/math/algebra` `FiniteField (fflog)`.

     Equivalents: PARI/GP `fflog`. *)
  val fflog : PariGen.ctx -> args -> PariGen.gen

  (* `ffmap ctx args` invokes PARI/GP `ffmap` via `lib/math/algebra` `FiniteField (ffmap)`.

     Equivalents: PARI/GP `ffmap`. *)
  val ffmap : PariGen.ctx -> args -> PariGen.gen

  (* `ffmaprel ctx args` invokes PARI/GP `ffmaprel` via `lib/math/algebra` `FiniteField (ffmaprel)`.

     Equivalents: PARI/GP `ffmaprel`. *)
  val ffmaprel : PariGen.ctx -> args -> PariGen.gen

  (* `ffnbirred ctx args` invokes PARI/GP `ffnbirred` via `lib/math/algebra` `FiniteField (ffnbirred)`.

     Equivalents: PARI/GP `ffnbirred`. *)
  val ffnbirred : PariGen.ctx -> args -> PariGen.gen

  (* `fforder ctx args` invokes PARI/GP `fforder` via `lib/math/algebra` `FiniteField (fforder)`.

     Equivalents: PARI/GP `fforder`. *)
  val fforder : PariGen.ctx -> args -> PariGen.gen

  (* `ffprimroot ctx args` invokes PARI/GP `ffprimroot` via `lib/math/algebra` `FiniteField (ffprimroot)`.

     Equivalents: PARI/GP `ffprimroot`. *)
  val ffprimroot : PariGen.ctx -> args -> PariGen.gen

  (* `hilbert ctx args` invokes PARI/GP `hilbert` via `lib/math/nt` `ArithFn (hilbert)`.

     Equivalents: PARI/GP `hilbert`. *)
  val hilbert : PariGen.ctx -> args -> PariGen.gen

  (* `isfundamental ctx args` invokes PARI/GP `isfundamental` via `lib/math/nt` `ArithFn (isfundamental)`.

     Equivalents: PARI/GP `isfundamental`. *)
  val isfundamental : PariGen.ctx -> args -> PariGen.gen

  (* `ispolygonal ctx args` invokes PARI/GP `ispolygonal` via `lib/math/algebra` `MathBits (ispolygonal)`.

     Equivalents: PARI/GP `ispolygonal`. *)
  val ispolygonal : PariGen.ctx -> args -> PariGen.gen

  (* `ispower ctx args` invokes PARI/GP `ispower` via `lib/math/algebra` `MathBits (ispower)`.

     Equivalents: PARI/GP `ispower`. *)
  val ispower : PariGen.ctx -> args -> PariGen.gen

  (* `ispowerful ctx args` invokes PARI/GP `ispowerful` via `lib/math/nt` `ArithFn (ispowerful)`.

     Equivalents: PARI/GP `ispowerful`. *)
  val ispowerful : PariGen.ctx -> args -> PariGen.gen

  (* `isprime ctx args` invokes PARI/GP `isprime` via `lib/math/nt` `Prime (isprime)`.

     Equivalents: PARI/GP `isprime`. *)
  val isprime : PariGen.ctx -> args -> PariGen.gen

  (* `isprimepower ctx args` invokes PARI/GP `isprimepower` via `lib/math/nt` `Prime (isprimepower)`.

     Equivalents: PARI/GP `isprimepower`. *)
  val isprimepower : PariGen.ctx -> args -> PariGen.gen

  (* `ispseudoprime ctx args` invokes PARI/GP `ispseudoprime` via `lib/math/nt` `Prime (ispseudoprime)`.

     Equivalents: PARI/GP `ispseudoprime`. *)
  val ispseudoprime : PariGen.ctx -> args -> PariGen.gen

  (* `ispseudoprimepower ctx args` invokes PARI/GP `ispseudoprimepower` via `lib/math/nt` `Prime (ispseudoprimepower)`.

     Equivalents: PARI/GP `ispseudoprimepower`. *)
  val ispseudoprimepower : PariGen.ctx -> args -> PariGen.gen

  (* `issquare ctx args` invokes PARI/GP `issquare` via `lib/math/algebra` `MathBits (issquare)`.

     Equivalents: PARI/GP `issquare`. *)
  val issquare : PariGen.ctx -> args -> PariGen.gen

  (* `issquarefree ctx args` invokes PARI/GP `issquarefree` via `lib/math/nt` `ArithFn (issquarefree)`.

     Equivalents: PARI/GP `issquarefree`. *)
  val issquarefree : PariGen.ctx -> args -> PariGen.gen

  (* `istotient ctx args` invokes PARI/GP `istotient` via `lib/math/nt` `ArithFn (istotient)`.

     Equivalents: PARI/GP `istotient`. *)
  val istotient : PariGen.ctx -> args -> PariGen.gen

  (* `logint ctx args` invokes PARI/GP `logint` via `lib/math/algebra` `MathBits (logint)`.

     Equivalents: PARI/GP `logint`. *)
  val logint : PariGen.ctx -> args -> PariGen.gen

  (* `moebius ctx args` invokes PARI/GP `moebius` via `lib/math/nt` `ArithFn (moebius)`.

     Equivalents: PARI/GP `moebius`. *)
  val moebius : PariGen.ctx -> args -> PariGen.gen

  (* `nextprime ctx args` invokes PARI/GP `nextprime` via `lib/math/nt` `Prime (nextprime)`.

     Equivalents: PARI/GP `nextprime`. *)
  val nextprime : PariGen.ctx -> args -> PariGen.gen

  (* `numdiv ctx args` invokes PARI/GP `numdiv` via `lib/math/nt` `ArithFn (numdiv)`.

     Equivalents: PARI/GP `numdiv`. *)
  val numdiv : PariGen.ctx -> args -> PariGen.gen

  (* `omega ctx args` invokes PARI/GP `omega` via `lib/math/nt` `ArithFn (omega)`.

     Equivalents: PARI/GP `omega`. *)
  val omega : PariGen.ctx -> args -> PariGen.gen

  (* `precprime ctx args` invokes PARI/GP `precprime` via `lib/math/nt` `Prime (precprime)`.

     Equivalents: PARI/GP `precprime`. *)
  val precprime : PariGen.ctx -> args -> PariGen.gen

  (* `prime ctx args` invokes PARI/GP `prime` via `lib/math/nt` `Prime (prime)`.

     Equivalents: PARI/GP `prime`. *)
  val prime : PariGen.ctx -> args -> PariGen.gen

  (* `primecert ctx args` invokes PARI/GP `primecert` via `lib/math/nt` `Prime (primecert)`.

     Equivalents: PARI/GP `primecert`. *)
  val primecert : PariGen.ctx -> args -> PariGen.gen

  (* `primecertexport ctx args` invokes PARI/GP `primecertexport` via `lib/math/nt` `Prime (primecertexport)`.

     Equivalents: PARI/GP `primecertexport`. *)
  val primecertexport : PariGen.ctx -> args -> PariGen.gen

  (* `primecertisvalid ctx args` invokes PARI/GP `primecertisvalid` via `lib/math/nt` `Prime (primecertisvalid)`.

     Equivalents: PARI/GP `primecertisvalid`. *)
  val primecertisvalid : PariGen.ctx -> args -> PariGen.gen

  (* `primeisregular ctx args` invokes PARI/GP `primeisregular` via `lib/math/nt` `Prime (primeisregular)`.

     Equivalents: PARI/GP `primeisregular`. *)
  val primeisregular : PariGen.ctx -> args -> PariGen.gen

  (* `primepi ctx args` invokes PARI/GP `primepi` via `lib/math/nt` `Prime (primepi)`.

     Equivalents: PARI/GP `primepi`. *)
  val primepi : PariGen.ctx -> args -> PariGen.gen

  (* `primes ctx args` invokes PARI/GP `primes` via `lib/math/nt` `Prime (primes)`.

     Equivalents: PARI/GP `primes`. *)
  val primes : PariGen.ctx -> args -> PariGen.gen

  (* `ramanujantau ctx args` invokes PARI/GP `ramanujantau` via `lib/math/nt` `ArithFn (ramanujantau)`.

     Equivalents: PARI/GP `ramanujantau`. *)
  val ramanujantau : PariGen.ctx -> args -> PariGen.gen

  (* `randomprime ctx args` invokes PARI/GP `randomprime` via `lib/math/nt` `Prime (randomprime)`.

     Equivalents: PARI/GP `randomprime`. *)
  val randomprime : PariGen.ctx -> args -> PariGen.gen

  (* `removeprimes ctx args` invokes PARI/GP `removeprimes` via `lib/math/nt` `FactorInt (removeprimes)`.

     Equivalents: PARI/GP `removeprimes`. *)
  val removeprimes : PariGen.ctx -> args -> PariGen.gen

  (* `sigma ctx args` invokes PARI/GP `sigma` via `lib/math/nt` `ArithFn (sigma)`.

     Equivalents: PARI/GP `sigma`. *)
  val sigma : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtint ctx args` invokes PARI/GP `sqrtint` via `lib/math/algebra` `MathBits (sqrtint)`.

     Equivalents: PARI/GP `sqrtint`. *)
  val sqrtint : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtnint ctx args` invokes PARI/GP `sqrtnint` via `lib/math/algebra` `MathBits (sqrtnint)`.

     Equivalents: PARI/GP `sqrtnint`. *)
  val sqrtnint : PariGen.ctx -> args -> PariGen.gen

  (* `sumdedekind ctx args` invokes PARI/GP `sumdedekind` via `lib/math/nt` `ArithFn (sumdedekind)`.

     Equivalents: PARI/GP `sumdedekind`. *)
  val sumdedekind : PariGen.ctx -> args -> PariGen.gen

  (* `sumdigits ctx args` invokes PARI/GP `sumdigits` via `lib/math/algebra` `MathBits (sumdigits)`.

     Equivalents: PARI/GP `sumdigits`. *)
  val sumdigits : PariGen.ctx -> args -> PariGen.gen

  (* ---- Operators (22 functions) ---- *)

  (* `bestappr ctx args` invokes PARI/GP `bestappr` via `lib/math/poly` `PolyFactor (bestappr)`.

     Equivalents: PARI/GP `bestappr`. *)
  val bestappr : PariGen.ctx -> args -> PariGen.gen

  (* `bestapprPade ctx args` invokes PARI/GP `bestapprPade` via `lib/math/poly` `PolyFactor (bestapprPade)`.

     Equivalents: PARI/GP `bestapprPade`. *)
  val bestapprPade : PariGen.ctx -> args -> PariGen.gen

  (* `bestapprnf ctx args` invokes PARI/GP `bestapprnf` via `lib/math/nf` `Nf.bestApprNf`.

     Equivalents: PARI/GP `bestapprnf`. *)
  val bestapprnf : PariGen.ctx -> args -> PariGen.gen

  (* `bezout ctx args` invokes PARI/GP `bezout` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (bezout)`.

     Equivalents: PARI/GP `bezout`. *)
  val bezout : PariGen.ctx -> args -> PariGen.gen

  (* `chinese ctx args` invokes PARI/GP `chinese` via `lib/math/algebra` `Zn.chinese`.

     Equivalents: PARI/GP `chinese`. *)
  val chinese : PariGen.ctx -> args -> PariGen.gen

  (* `cmp ctx args` invokes PARI/GP `cmp` via `lib/math/algebra` `MathAlg / RingCtx (cmp)`.

     Equivalents: PARI/GP `cmp`. *)
  val cmp : PariGen.ctx -> args -> PariGen.gen

  (* `content ctx args` invokes PARI/GP `content` via `lib/math/poly` `IntPoly.content`.

     Equivalents: PARI/GP `content`. *)
  val content : PariGen.ctx -> args -> PariGen.gen

  (* `contfrac ctx args` invokes PARI/GP `contfrac` via `lib/math/poly` `PolyFactor (contfrac)`.

     Equivalents: PARI/GP `contfrac`. *)
  val contfrac : PariGen.ctx -> args -> PariGen.gen

  (* `contfracpnqn ctx args` invokes PARI/GP `contfracpnqn` via `lib/math/poly` `PolyFactor (contfracpnqn)`.

     Equivalents: PARI/GP `contfracpnqn`. *)
  val contfracpnqn : PariGen.ctx -> args -> PariGen.gen

  (* `divrem ctx args` invokes PARI/GP `divrem` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (divrem)`.

     Equivalents: PARI/GP `divrem`. *)
  val divrem : PariGen.ctx -> args -> PariGen.gen

  (* `gcd ctx args` invokes PARI/GP `gcd` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcd)`.

     Equivalents: PARI/GP `gcd`. *)
  val gcd : PariGen.ctx -> args -> PariGen.gen

  (* `gcdext ctx args` invokes PARI/GP `gcdext` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (gcdext)`.

     Equivalents: PARI/GP `gcdext`. *)
  val gcdext : PariGen.ctx -> args -> PariGen.gen

  (* `halfgcd ctx args` invokes PARI/GP `halfgcd` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (halfgcd)`.

     Equivalents: PARI/GP `halfgcd`. *)
  val halfgcd : PariGen.ctx -> args -> PariGen.gen

  (* `lcm ctx args` invokes PARI/GP `lcm` via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (lcm)`.

     Equivalents: PARI/GP `lcm`. *)
  val lcm : PariGen.ctx -> args -> PariGen.gen

  (* `lex ctx args` invokes PARI/GP `lex` via `lib/math/algebra` `MathAlg / RingCtx (lex)`.

     Equivalents: PARI/GP `lex`. *)
  val lex : PariGen.ctx -> args -> PariGen.gen

  (* `max ctx args` invokes PARI/GP `max` via `lib/math/algebra` `MathAlg / RingCtx (max)`.

     Equivalents: PARI/GP `max`. *)
  val max : PariGen.ctx -> args -> PariGen.gen

  (* `min ctx args` invokes PARI/GP `min` via `lib/math/algebra` `MathAlg / RingCtx (min)`.

     Equivalents: PARI/GP `min`. *)
  val min : PariGen.ctx -> args -> PariGen.gen

  (* `shift ctx args` invokes PARI/GP `shift` via `lib/math/algebra` `MathBits (shift)`.

     Equivalents: PARI/GP `shift`. *)
  val shift : PariGen.ctx -> args -> PariGen.gen

  (* `shiftmul ctx args` invokes PARI/GP `shiftmul` via `lib/math/algebra` `MathBits (shiftmul)`.

     Equivalents: PARI/GP `shiftmul`. *)
  val shiftmul : PariGen.ctx -> args -> PariGen.gen

  (* `sign ctx args` invokes PARI/GP `sign` via `lib/math/algebra` `MathAlg / RingCtx (sign)`.

     Equivalents: PARI/GP `sign`. *)
  val sign : PariGen.ctx -> args -> PariGen.gen

  (* `vecmax ctx args` invokes PARI/GP `vecmax` via `lib/math/algebra` `MathAlg / RingCtx (vecmax)`.

     Equivalents: PARI/GP `vecmax`. *)
  val vecmax : PariGen.ctx -> args -> PariGen.gen

  (* `vecmin ctx args` invokes PARI/GP `vecmin` via `lib/math/algebra` `MathAlg / RingCtx (vecmin)`.

     Equivalents: PARI/GP `vecmin`. *)
  val vecmin : PariGen.ctx -> args -> PariGen.gen

  (* ---- Polynomials (65 functions) ---- *)

  (* `O ctx args` invokes PARI/GP `O(_^_)` via `lib/math/poly` `PowerSeries (O)`.

     Equivalents: PARI/GP `O(_^_)`. *)
  val O : PariGen.ctx -> args -> PariGen.gen

  (* `bezoutres ctx args` invokes PARI/GP `bezoutres` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (bezoutres)`.

     Equivalents: PARI/GP `bezoutres`. *)
  val bezoutres : PariGen.ctx -> args -> PariGen.gen

  (* `deriv ctx args` invokes PARI/GP `deriv` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (deriv)`.

     Equivalents: PARI/GP `deriv`. *)
  val deriv : PariGen.ctx -> args -> PariGen.gen

  (* `derivn ctx args` invokes PARI/GP `derivn` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (derivn)`.

     Equivalents: PARI/GP `derivn`. *)
  val derivn : PariGen.ctx -> args -> PariGen.gen

  (* `diffop ctx args` invokes PARI/GP `diffop` via `lib/math/poly` `MPoly (diffop)`.

     Equivalents: PARI/GP `diffop`. *)
  val diffop : PariGen.ctx -> args -> PariGen.gen

  (* `eval ctx args` invokes PARI/GP `eval` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (eval)`.

     Equivalents: PARI/GP `eval`. *)
  val eval : PariGen.ctx -> args -> PariGen.gen

  (* `factorpadic ctx args` invokes PARI/GP `factorpadic` via `lib/math/padic` `PadicPoly (factorpadic)`.

     Equivalents: PARI/GP `factorpadic`. *)
  val factorpadic : PariGen.ctx -> args -> PariGen.gen

  (* `fft ctx args` invokes PARI/GP `fft` via `lib/math/poly` `PolyCtx (fft)`.

     Equivalents: PARI/GP `fft`. *)
  val fft : PariGen.ctx -> args -> PariGen.gen

  (* `fftinv ctx args` invokes PARI/GP `fftinv` via `lib/math/poly` `PolyCtx (fftinv)`.

     Equivalents: PARI/GP `fftinv`. *)
  val fftinv : PariGen.ctx -> args -> PariGen.gen

  (* `intformal ctx args` invokes PARI/GP `intformal` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (intformal)`.

     Equivalents: PARI/GP `intformal`. *)
  val intformal : PariGen.ctx -> args -> PariGen.gen

  (* `padicappr ctx args` invokes PARI/GP `padicappr` via `lib/math/padic` `PadicPoly (padicappr)`.

     Equivalents: PARI/GP `padicappr`. *)
  val padicappr : PariGen.ctx -> args -> PariGen.gen

  (* `padicfields ctx args` invokes PARI/GP `padicfields` via `lib/math/padic` `PadicPoly (padicfields)`.

     Equivalents: PARI/GP `padicfields`. *)
  val padicfields : PariGen.ctx -> args -> PariGen.gen

  (* `polchebyshev ctx args` invokes PARI/GP `polchebyshev` via `lib/math/poly` `SpecialPoly (polchebyshev)`.

     Equivalents: PARI/GP `polchebyshev`. *)
  val polchebyshev : PariGen.ctx -> args -> PariGen.gen

  (* `polclass ctx args` invokes PARI/GP `polclass` via `lib/math/poly` `SpecialPoly (polclass)`.

     Equivalents: PARI/GP `polclass`. *)
  val polclass : PariGen.ctx -> args -> PariGen.gen

  (* `polcoef ctx args` invokes PARI/GP `polcoef` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoef)`.

     Equivalents: PARI/GP `polcoef`. *)
  val polcoef : PariGen.ctx -> args -> PariGen.gen

  (* `polcoeff ctx args` invokes PARI/GP `polcoeff` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoeff)`.

     Equivalents: PARI/GP `polcoeff`. *)
  val polcoeff : PariGen.ctx -> args -> PariGen.gen

  (* `polcyclo ctx args` invokes PARI/GP `polcyclo` via `lib/math/poly` `SpecialPoly (polcyclo)`.

     Equivalents: PARI/GP `polcyclo`. *)
  val polcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `polcyclofactors ctx args` invokes PARI/GP `polcyclofactors` via `lib/math/poly` `SpecialPoly (polcyclofactors)`.

     Equivalents: PARI/GP `polcyclofactors`. *)
  val polcyclofactors : PariGen.ctx -> args -> PariGen.gen

  (* `poldegree ctx args` invokes PARI/GP `poldegree` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldegree)`.

     Equivalents: PARI/GP `poldegree`. *)
  val poldegree : PariGen.ctx -> args -> PariGen.gen

  (* `poldisc ctx args` invokes PARI/GP `poldisc` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldisc)`.

     Equivalents: PARI/GP `poldisc`. *)
  val poldisc : PariGen.ctx -> args -> PariGen.gen

  (* `poldiscfactors ctx args` invokes PARI/GP `poldiscfactors` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscfactors)`.

     Equivalents: PARI/GP `poldiscfactors`. *)
  val poldiscfactors : PariGen.ctx -> args -> PariGen.gen

  (* `poldiscreduced ctx args` invokes PARI/GP `poldiscreduced` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscreduced)`.

     Equivalents: PARI/GP `poldiscreduced`. *)
  val poldiscreduced : PariGen.ctx -> args -> PariGen.gen

  (* `polfromroots ctx args` invokes PARI/GP `polfromroots` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polfromroots)`.

     Equivalents: PARI/GP `polfromroots`. *)
  val polfromroots : PariGen.ctx -> args -> PariGen.gen

  (* `polgraeffe ctx args` invokes PARI/GP `polgraeffe` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polgraeffe)`.

     Equivalents: PARI/GP `polgraeffe`. *)
  val polgraeffe : PariGen.ctx -> args -> PariGen.gen

  (* `polhensellift ctx args` invokes PARI/GP `polhensellift` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polhensellift)`.

     Equivalents: PARI/GP `polhensellift`. *)
  val polhensellift : PariGen.ctx -> args -> PariGen.gen

  (* `polhermite ctx args` invokes PARI/GP `polhermite` via `lib/math/poly` `SpecialPoly (polhermite)`.

     Equivalents: PARI/GP `polhermite`. *)
  val polhermite : PariGen.ctx -> args -> PariGen.gen

  (* `polinterpolate ctx args` invokes PARI/GP `polinterpolate` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polinterpolate)`.

     Equivalents: PARI/GP `polinterpolate`. *)
  val polinterpolate : PariGen.ctx -> args -> PariGen.gen

  (* `polisclass ctx args` invokes PARI/GP `polisclass` via `lib/math/poly` `SpecialPoly (polisclass)`.

     Equivalents: PARI/GP `polisclass`. *)
  val polisclass : PariGen.ctx -> args -> PariGen.gen

  (* `poliscyclo ctx args` invokes PARI/GP `poliscyclo` via `lib/math/poly` `SpecialPoly (poliscyclo)`.

     Equivalents: PARI/GP `poliscyclo`. *)
  val poliscyclo : PariGen.ctx -> args -> PariGen.gen

  (* `poliscycloprod ctx args` invokes PARI/GP `poliscycloprod` via `lib/math/poly` `SpecialPoly (poliscycloprod)`.

     Equivalents: PARI/GP `poliscycloprod`. *)
  val poliscycloprod : PariGen.ctx -> args -> PariGen.gen

  (* `polisirreducible ctx args` invokes PARI/GP `polisirreducible` via `lib/math/poly` `PolyFactor (polisirreducible)`.

     Equivalents: PARI/GP `polisirreducible`. *)
  val polisirreducible : PariGen.ctx -> args -> PariGen.gen

  (* `pollaguerre ctx args` invokes PARI/GP `pollaguerre` via `lib/math/poly` `SpecialPoly (pollaguerre)`.

     Equivalents: PARI/GP `pollaguerre`. *)
  val pollaguerre : PariGen.ctx -> args -> PariGen.gen

  (* `pollead ctx args` invokes PARI/GP `pollead` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (pollead)`.

     Equivalents: PARI/GP `pollead`. *)
  val pollead : PariGen.ctx -> args -> PariGen.gen

  (* `pollegendre ctx args` invokes PARI/GP `pollegendre` via `lib/math/poly` `SpecialPoly (pollegendre)`.

     Equivalents: PARI/GP `pollegendre`. *)
  val pollegendre : PariGen.ctx -> args -> PariGen.gen

  (* `polmodular ctx args` invokes PARI/GP `polmodular` via `lib/math/poly` `SpecialPoly (polmodular)`.

     Equivalents: PARI/GP `polmodular`. *)
  val polmodular : PariGen.ctx -> args -> PariGen.gen

  (* `polrecip ctx args` invokes PARI/GP `polrecip` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polrecip)`.

     Equivalents: PARI/GP `polrecip`. *)
  val polrecip : PariGen.ctx -> args -> PariGen.gen

  (* `polresultant ctx args` invokes PARI/GP `polresultant` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultant)`.

     Equivalents: PARI/GP `polresultant`. *)
  val polresultant : PariGen.ctx -> args -> PariGen.gen

  (* `polresultantext ctx args` invokes PARI/GP `polresultantext` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultantext)`.

     Equivalents: PARI/GP `polresultantext`. *)
  val polresultantext : PariGen.ctx -> args -> PariGen.gen

  (* `polroots ctx args` invokes PARI/GP `polroots` via `lib/math/poly` `PolyFactor (polroots)`.

     Equivalents: PARI/GP `polroots`. *)
  val polroots : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsbound ctx args` invokes PARI/GP `polrootsbound` via `lib/math/poly` `PolyFactor (polrootsbound)`.

     Equivalents: PARI/GP `polrootsbound`. *)
  val polrootsbound : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsff ctx args` invokes PARI/GP `polrootsff` via `lib/math/poly` `PolyCtx (polrootsff)`.

     Equivalents: PARI/GP `polrootsff`. *)
  val polrootsff : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsmod ctx args` invokes PARI/GP `polrootsmod` via `lib/math/poly` `PolyCtx (polrootsmod)`.

     Equivalents: PARI/GP `polrootsmod`. *)
  val polrootsmod : PariGen.ctx -> args -> PariGen.gen

  (* `polrootspadic ctx args` invokes PARI/GP `polrootspadic` via `lib/math/padic` `PadicPoly (polrootspadic)`.

     Equivalents: PARI/GP `polrootspadic`. *)
  val polrootspadic : PariGen.ctx -> args -> PariGen.gen

  (* `polrootsreal ctx args` invokes PARI/GP `polrootsreal` via `lib/math/poly` `PolyFactor (polrootsreal)`.

     Equivalents: PARI/GP `polrootsreal`. *)
  val polrootsreal : PariGen.ctx -> args -> PariGen.gen

  (* `polsturm ctx args` invokes PARI/GP `polsturm` via `lib/math/poly` `PolyFactor (polsturm)`.

     Equivalents: PARI/GP `polsturm`. *)
  val polsturm : PariGen.ctx -> args -> PariGen.gen

  (* `polsubcyclo ctx args` invokes PARI/GP `polsubcyclo` via `lib/math/poly` `SpecialPoly (polsubcyclo)`.

     Equivalents: PARI/GP `polsubcyclo`. *)
  val polsubcyclo : PariGen.ctx -> args -> PariGen.gen

  (* `polsubcyclofast ctx args` invokes PARI/GP `polsubcyclofast` via `lib/math/poly` `SpecialPoly (polsubcyclofast)`.

     Equivalents: PARI/GP `polsubcyclofast`. *)
  val polsubcyclofast : PariGen.ctx -> args -> PariGen.gen

  (* `polsylvestermatrix ctx args` invokes PARI/GP `polsylvestermatrix` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsylvestermatrix)`.

     Equivalents: PARI/GP `polsylvestermatrix`. *)
  val polsylvestermatrix : PariGen.ctx -> args -> PariGen.gen

  (* `polsym ctx args` invokes PARI/GP `polsym` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsym)`.

     Equivalents: PARI/GP `polsym`. *)
  val polsym : PariGen.ctx -> args -> PariGen.gen

  (* `poltchebi ctx args` invokes PARI/GP `poltchebi` via `lib/math/poly` `SpecialPoly (poltchebi)`.

     Equivalents: PARI/GP `poltchebi`. *)
  val poltchebi : PariGen.ctx -> args -> PariGen.gen

  (* `polteichmuller ctx args` invokes PARI/GP `polteichmuller` via `lib/math/padic` `PadicPoly (polteichmuller)`.

     Equivalents: PARI/GP `polteichmuller`. *)
  val polteichmuller : PariGen.ctx -> args -> PariGen.gen

  (* `poltomonic ctx args` invokes PARI/GP `poltomonic` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poltomonic)`.

     Equivalents: PARI/GP `poltomonic`. *)
  val poltomonic : PariGen.ctx -> args -> PariGen.gen

  (* `polzagier ctx args` invokes PARI/GP `polzagier` via `lib/math/poly` `SpecialPoly (polzagier)`.

     Equivalents: PARI/GP `polzagier`. *)
  val polzagier : PariGen.ctx -> args -> PariGen.gen

  (* `seralgdep ctx args` invokes PARI/GP `seralgdep` via `lib/math/poly` `PowerSeries (seralgdep)`.

     Equivalents: PARI/GP `seralgdep`. *)
  val seralgdep : PariGen.ctx -> args -> PariGen.gen

  (* `serconvol ctx args` invokes PARI/GP `serconvol` via `lib/math/poly` `PowerSeries (serconvol)`.

     Equivalents: PARI/GP `serconvol`. *)
  val serconvol : PariGen.ctx -> args -> PariGen.gen

  (* `serdiffdep ctx args` invokes PARI/GP `serdiffdep` via `lib/math/poly` `PowerSeries (serdiffdep)`.

     Equivalents: PARI/GP `serdiffdep`. *)
  val serdiffdep : PariGen.ctx -> args -> PariGen.gen

  (* `serlaplace ctx args` invokes PARI/GP `serlaplace` via `lib/math/poly` `PowerSeries (serlaplace)`.

     Equivalents: PARI/GP `serlaplace`. *)
  val serlaplace : PariGen.ctx -> args -> PariGen.gen

  (* `serreverse ctx args` invokes PARI/GP `serreverse` via `lib/math/poly` `PowerSeries (serreverse)`.

     Equivalents: PARI/GP `serreverse`. *)
  val serreverse : PariGen.ctx -> args -> PariGen.gen

  (* `subst ctx args` invokes PARI/GP `subst` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (subst)`.

     Equivalents: PARI/GP `subst`. *)
  val subst : PariGen.ctx -> args -> PariGen.gen

  (* `substpol ctx args` invokes PARI/GP `substpol` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (substpol)`.

     Equivalents: PARI/GP `substpol`. *)
  val substpol : PariGen.ctx -> args -> PariGen.gen

  (* `substvec ctx args` invokes PARI/GP `substvec` via `lib/math/poly` `MPoly (substvec)`.

     Equivalents: PARI/GP `substvec`. *)
  val substvec : PariGen.ctx -> args -> PariGen.gen

  (* `sumformal ctx args` invokes PARI/GP `sumformal` via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (sumformal)`.

     Equivalents: PARI/GP `sumformal`. *)
  val sumformal : PariGen.ctx -> args -> PariGen.gen

  (* `taylor ctx args` invokes PARI/GP `taylor` via `lib/math/poly` `PowerSeries (taylor)`.

     Equivalents: PARI/GP `taylor`. *)
  val taylor : PariGen.ctx -> args -> PariGen.gen

  (* `thue ctx args` invokes PARI/GP `thue` via `lib/math/nf` `Thue (thue)`.

     Equivalents: PARI/GP `thue`. *)
  val thue : PariGen.ctx -> args -> PariGen.gen

  (* `thueinit ctx args` invokes PARI/GP `thueinit` via `lib/math/nf` `Thue (thueinit)`.

     Equivalents: PARI/GP `thueinit`. *)
  val thueinit : PariGen.ctx -> args -> PariGen.gen

  (* ---- Programming (13 functions) ---- *)

  (* `forcomposite ctx args body` runs PARI/GP `_forcomposite_init` iterator via `lib/math/nt` `MathIter.forcomposite`.

     Equivalents: PARI/GP `_forcomposite_init`. *)
  val forcomposite : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordiv ctx args body` runs PARI/GP `fordiv` iterator via `lib/math/nt` `MathIter.fordiv`.

     Equivalents: PARI/GP `fordiv`. *)
  val fordiv : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `fordivfactored ctx args body` runs PARI/GP `fordivfactored` iterator via `lib/math/nt` `MathIter.fordivfactored`.

     Equivalents: PARI/GP `fordivfactored`. *)
  val fordivfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forell ctx args body` runs PARI/GP `forell` iterator via `lib/math/curve` `EllDb.forEll`.

     Equivalents: PARI/GP `forell`. *)
  val forell : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forfactored ctx args body` runs PARI/GP `forfactored` iterator via `lib/math/nt` `MathIter.forfactored`.

     Equivalents: PARI/GP `forfactored`. *)
  val forfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forpart ctx args body` runs PARI/GP `_forpart_init` iterator via `lib/math/nt` `MathIter.forpart`.

     Equivalents: PARI/GP `_forpart_init`. *)
  val forpart : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forperm ctx args body` runs PARI/GP `_forperm_init` iterator via `lib/math/nt` `MathIter.forperm`.

     Equivalents: PARI/GP `_forperm_init`. *)
  val forperm : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forprime ctx args body` runs PARI/GP `_diffptr` iterator via `lib/math/nt` `MathIter.forprime`.

     Equivalents: PARI/GP `_diffptr`. *)
  val forprime : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forprimestep ctx args body` runs PARI/GP `_forprimestep_init` iterator via `lib/math/nt` `MathIter.forprimestep`.

     Equivalents: PARI/GP `_forprimestep_init`. *)
  val forprimestep : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsquarefree ctx args body` runs PARI/GP `forsquarefree` iterator via `lib/math/nt` `MathIter.forsquarefree`.

     Equivalents: PARI/GP `forsquarefree`. *)
  val forsquarefree : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsubgroup ctx args body` runs PARI/GP `forsubgroup` iterator via `lib/math/nt` `MathIter.forsubgroup`.

     Equivalents: PARI/GP `forsubgroup`. *)
  val forsubgroup : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forsubset ctx args body` runs PARI/GP `_forsubset_init` iterator via `lib/math/nt` `MathIter.forsubset`.

     Equivalents: PARI/GP `_forsubset_init`. *)
  val forsubset : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* `forvec ctx args body` runs PARI/GP `_forvec_init` iterator via `lib/math/nt` `MathIter.forvec`.

     Equivalents: PARI/GP `_forvec_init`. *)
  val forvec : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit

  (* ---- Quadratic (23 functions) ---- *)

  (* `qfbclassno ctx args` invokes PARI/GP `qfbclassno` via `lib/math/nt` `Qfb (qfbclassno)`.

     Equivalents: PARI/GP `qfbclassno`. *)
  val qfbclassno : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcomp ctx args` invokes PARI/GP `qfbcomp` via `lib/math/nt` `Qfb (qfbcomp)`.

     Equivalents: PARI/GP `qfbcomp`. *)
  val qfbcomp : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcompraw ctx args` invokes PARI/GP `qfbcompraw` via `lib/math/nt` `Qfb (qfbcompraw)`.

     Equivalents: PARI/GP `qfbcompraw`. *)
  val qfbcompraw : PariGen.ctx -> args -> PariGen.gen

  (* `qfbcornacchia ctx args` invokes PARI/GP `qfbcornacchia` via `lib/math/nt` `Qfb (qfbcornacchia)`.

     Equivalents: PARI/GP `qfbcornacchia`. *)
  val qfbcornacchia : PariGen.ctx -> args -> PariGen.gen

  (* `qfbhclassno ctx args` invokes PARI/GP `qfbhclassno` via `lib/math/nt` `Qfb (qfbhclassno)`.

     Equivalents: PARI/GP `qfbhclassno`. *)
  val qfbhclassno : PariGen.ctx -> args -> PariGen.gen

  (* `qfbnucomp ctx args` invokes PARI/GP `qfbnucomp` via `lib/math/nt` `Qfb (qfbnucomp)`.

     Equivalents: PARI/GP `qfbnucomp`. *)
  val qfbnucomp : PariGen.ctx -> args -> PariGen.gen

  (* `qfbnupow ctx args` invokes PARI/GP `qfbnupow` via `lib/math/nt` `Qfb (qfbnupow)`.

     Equivalents: PARI/GP `qfbnupow`. *)
  val qfbnupow : PariGen.ctx -> args -> PariGen.gen

  (* `qfbpow ctx args` invokes PARI/GP `qfbpow` via `lib/math/nt` `Qfb (qfbpow)`.

     Equivalents: PARI/GP `qfbpow`. *)
  val qfbpow : PariGen.ctx -> args -> PariGen.gen

  (* `qfbpowraw ctx args` invokes PARI/GP `qfbpowraw` via `lib/math/nt` `Qfb (qfbpowraw)`.

     Equivalents: PARI/GP `qfbpowraw`. *)
  val qfbpowraw : PariGen.ctx -> args -> PariGen.gen

  (* `qfbprimeform ctx args` invokes PARI/GP `qfbprimeform` via `lib/math/nt` `Qfb (qfbprimeform)`.

     Equivalents: PARI/GP `qfbprimeform`. *)
  val qfbprimeform : PariGen.ctx -> args -> PariGen.gen

  (* `qfbred ctx args` invokes PARI/GP `qfbred` via `lib/math/nt` `Qfb (qfbred)`.

     Equivalents: PARI/GP `qfbred`. *)
  val qfbred : PariGen.ctx -> args -> PariGen.gen

  (* `qfbredsl2 ctx args` invokes PARI/GP `qfbredsl2` via `lib/math/nt` `Qfb (qfbredsl2)`.

     Equivalents: PARI/GP `qfbredsl2`. *)
  val qfbredsl2 : PariGen.ctx -> args -> PariGen.gen

  (* `qfbsolve ctx args` invokes PARI/GP `qfbsolve` via `lib/math/nt` `Qfb (qfbsolve)`.

     Equivalents: PARI/GP `qfbsolve`. *)
  val qfbsolve : PariGen.ctx -> args -> PariGen.gen

  (* `quadclassunit ctx args` invokes PARI/GP `quadclassunit` via `lib/math/nf` `QuadField (quadclassunit)`.

     Equivalents: PARI/GP `quadclassunit`. *)
  val quadclassunit : PariGen.ctx -> args -> PariGen.gen

  (* `quaddisc ctx args` invokes PARI/GP `quaddisc` via `lib/math/nf` `QuadField (quaddisc)`.

     Equivalents: PARI/GP `quaddisc`. *)
  val quaddisc : PariGen.ctx -> args -> PariGen.gen

  (* `quadgen ctx args` invokes PARI/GP `quadgen` via `lib/math/nf` `QuadField (quadgen)`.

     Equivalents: PARI/GP `quadgen`. *)
  val quadgen : PariGen.ctx -> args -> PariGen.gen

  (* `quadhilbert ctx args` invokes PARI/GP `quadhilbert` via `lib/math/nf` `QuadField (quadhilbert)`.

     Equivalents: PARI/GP `quadhilbert`. *)
  val quadhilbert : PariGen.ctx -> args -> PariGen.gen

  (* `quadpoly ctx args` invokes PARI/GP `quadpoly` via `lib/math/nf` `QuadField (quadpoly)`.

     Equivalents: PARI/GP `quadpoly`. *)
  val quadpoly : PariGen.ctx -> args -> PariGen.gen

  (* `quadray ctx args` invokes PARI/GP `quadray` via `lib/math/nf` `QuadField (quadray)`.

     Equivalents: PARI/GP `quadray`. *)
  val quadray : PariGen.ctx -> args -> PariGen.gen

  (* `quadregulator ctx args` invokes PARI/GP `quadregulator` via `lib/math/nf` `QuadField (quadregulator)`.

     Equivalents: PARI/GP `quadregulator`. *)
  val quadregulator : PariGen.ctx -> args -> PariGen.gen

  (* `quadunit ctx args` invokes PARI/GP `quadunit` via `lib/math/nf` `QuadField (quadunit)`.

     Equivalents: PARI/GP `quadunit`. *)
  val quadunit : PariGen.ctx -> args -> PariGen.gen

  (* `quadunitindex ctx args` invokes PARI/GP `quadunitindex` via `lib/math/nf` `QuadField (quadunitindex)`.

     Equivalents: PARI/GP `quadunitindex`. *)
  val quadunitindex : PariGen.ctx -> args -> PariGen.gen

  (* `quadunitnorm ctx args` invokes PARI/GP `quadunitnorm` via `lib/math/nf` `QuadField (quadunitnorm)`.

     Equivalents: PARI/GP `quadunitnorm`. *)
  val quadunitnorm : PariGen.ctx -> args -> PariGen.gen

  (* ---- Sums (39 functions) ---- *)

  (* `asympnum ctx args` invokes PARI/GP `asympnum` via `lib/math/realinf` `BallAnalysis (asympnum)`.

     Equivalents: PARI/GP `asympnum`. *)
  val asympnum : PariGen.ctx -> args -> PariGen.gen

  (* `asympnumraw ctx args` invokes PARI/GP `asympnumraw` via `lib/math/realinf` `BallAnalysis (asympnumraw)`.

     Equivalents: PARI/GP `asympnumraw`. *)
  val asympnumraw : PariGen.ctx -> args -> PariGen.gen

  (* `contfraceval ctx args` invokes PARI/GP `contfraceval` via `lib/math/realinf` `BallAnalysis (contfraceval)`.

     Equivalents: PARI/GP `contfraceval`. *)
  val contfraceval : PariGen.ctx -> args -> PariGen.gen

  (* `contfracinit ctx args` invokes PARI/GP `contfracinit` via `lib/math/realinf` `BallAnalysis (contfracinit)`.

     Equivalents: PARI/GP `contfracinit`. *)
  val contfracinit : PariGen.ctx -> args -> PariGen.gen

  (* `derivnum ctx args` invokes PARI/GP `derivnum` via `lib/math/realinf` `BallAnalysis (derivnum)`.

     Equivalents: PARI/GP `derivnum`. *)
  val derivnum : PariGen.ctx -> args -> PariGen.gen

  (* `intcirc ctx args` invokes PARI/GP `intcirc` via `lib/math/realinf` `BallAnalysis (intcirc)`.

     Equivalents: PARI/GP `intcirc`. *)
  val intcirc : PariGen.ctx -> args -> PariGen.gen

  (* `intfuncinit ctx args` invokes PARI/GP `intfuncinit` via `lib/math/realinf` `BallAnalysis (intfuncinit)`.

     Equivalents: PARI/GP `intfuncinit`. *)
  val intfuncinit : PariGen.ctx -> args -> PariGen.gen

  (* `intnum ctx args` invokes PARI/GP `intnum` via `lib/math/realinf` `BallAnalysis (intnum)`.

     Equivalents: PARI/GP `intnum`. *)
  val intnum : PariGen.ctx -> args -> PariGen.gen

  (* `intnumgauss ctx args` invokes PARI/GP `intnumgauss` via `lib/math/realinf` `BallAnalysis (intnumgauss)`.

     Equivalents: PARI/GP `intnumgauss`. *)
  val intnumgauss : PariGen.ctx -> args -> PariGen.gen

  (* `intnumgaussinit ctx args` invokes PARI/GP `intnumgaussinit` via `lib/math/realinf` `BallAnalysis (intnumgaussinit)`.

     Equivalents: PARI/GP `intnumgaussinit`. *)
  val intnumgaussinit : PariGen.ctx -> args -> PariGen.gen

  (* `intnuminit ctx args` invokes PARI/GP `intnuminit` via `lib/math/realinf` `BallAnalysis (intnuminit)`.

     Equivalents: PARI/GP `intnuminit`. *)
  val intnuminit : PariGen.ctx -> args -> PariGen.gen

  (* `intnumosc ctx args` invokes PARI/GP `intnumosc` via `lib/math/realinf` `BallAnalysis (intnumosc)`.

     Equivalents: PARI/GP `intnumosc`. *)
  val intnumosc : PariGen.ctx -> args -> PariGen.gen

  (* `intnumromb ctx args` invokes PARI/GP `intnumromb` via `lib/math/realinf` `BallAnalysis (intnumromb)`.

     Equivalents: PARI/GP `intnumromb`. *)
  val intnumromb : PariGen.ctx -> args -> PariGen.gen

  (* `laurentseries ctx args` invokes PARI/GP `laurentseries` via `lib/math/realinf` `BallAnalysis (laurentseries)`.

     Equivalents: PARI/GP `laurentseries`. *)
  val laurentseries : PariGen.ctx -> args -> PariGen.gen

  (* `limitnum ctx args` invokes PARI/GP `limitnum` via `lib/math/realinf` `BallAnalysis (limitnum)`.

     Equivalents: PARI/GP `limitnum`. *)
  val limitnum : PariGen.ctx -> args -> PariGen.gen

  (* `prod ctx args` invokes PARI/GP `prod` via `lib/math/algebra` `RingCtx (prod)`.

     Equivalents: PARI/GP `prod`. *)
  val prod : PariGen.ctx -> args -> PariGen.gen

  (* `prodeuler ctx args` invokes PARI/GP `prodeuler` via `lib/math/realinf` `BallAnalysis (prodeuler)`.

     Equivalents: PARI/GP `prodeuler`. *)
  val prodeuler : PariGen.ctx -> args -> PariGen.gen

  (* `prodeulerrat ctx args` invokes PARI/GP `prodeulerrat` via `lib/math/realinf` `BallAnalysis (prodeulerrat)`.

     Equivalents: PARI/GP `prodeulerrat`. *)
  val prodeulerrat : PariGen.ctx -> args -> PariGen.gen

  (* `prodinf ctx args` invokes PARI/GP `prodinf` via `lib/math/realinf` `BallAnalysis (prodinf)`.

     Equivalents: PARI/GP `prodinf`. *)
  val prodinf : PariGen.ctx -> args -> PariGen.gen

  (* `prodnumrat ctx args` invokes PARI/GP `prodnumrat` via `lib/math/realinf` `BallAnalysis (prodnumrat)`.

     Equivalents: PARI/GP `prodnumrat`. *)
  val prodnumrat : PariGen.ctx -> args -> PariGen.gen

  (* `solve ctx args` invokes PARI/GP `solve` via `lib/math/realinf` `BallAnalysis (solve)`.

     Equivalents: PARI/GP `solve`. *)
  val solve : PariGen.ctx -> args -> PariGen.gen

  (* `solvestep ctx args` invokes PARI/GP `solvestep` via `lib/math/realinf` `BallAnalysis (solvestep)`.

     Equivalents: PARI/GP `solvestep`. *)
  val solvestep : PariGen.ctx -> args -> PariGen.gen

  (* `sum ctx args` invokes PARI/GP `sum` via `lib/math/algebra` `RingCtx (sum)`.

     Equivalents: PARI/GP `sum`. *)
  val sum : PariGen.ctx -> args -> PariGen.gen

  (* `sumalt ctx args` invokes PARI/GP `sumalt` via `lib/math/realinf` `BallAnalysis (sumalt)`.

     Equivalents: PARI/GP `sumalt`. *)
  val sumalt : PariGen.ctx -> args -> PariGen.gen

  (* `sumdiv ctx args` invokes PARI/GP `sumdiv` via `lib/math/nt` `ArithFn (sumdiv)`.

     Equivalents: PARI/GP `sumdiv`. *)
  val sumdiv : PariGen.ctx -> args -> PariGen.gen

  (* `sumdivmult ctx args` invokes PARI/GP `sumdivmult` via `lib/math/nt` `ArithFn (sumdivmult)`.

     Equivalents: PARI/GP `sumdivmult`. *)
  val sumdivmult : PariGen.ctx -> args -> PariGen.gen

  (* `sumeulerrat ctx args` invokes PARI/GP `sumeulerrat` via `lib/math/realinf` `BallAnalysis (sumeulerrat)`.

     Equivalents: PARI/GP `sumeulerrat`. *)
  val sumeulerrat : PariGen.ctx -> args -> PariGen.gen

  (* `suminf ctx args` invokes PARI/GP `suminf` via `lib/math/realinf` `BallAnalysis (suminf)`.

     Equivalents: PARI/GP `suminf`. *)
  val suminf : PariGen.ctx -> args -> PariGen.gen

  (* `sumnum ctx args` invokes PARI/GP `sumnum` via `lib/math/realinf` `BallAnalysis (sumnum)`.

     Equivalents: PARI/GP `sumnum`. *)
  val sumnum : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumap ctx args` invokes PARI/GP `sumnumap` via `lib/math/realinf` `BallAnalysis (sumnumap)`.

     Equivalents: PARI/GP `sumnumap`. *)
  val sumnumap : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumapinit ctx args` invokes PARI/GP `sumnumapinit` via `lib/math/realinf` `BallAnalysis (sumnumapinit)`.

     Equivalents: PARI/GP `sumnumapinit`. *)
  val sumnumapinit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnuminit ctx args` invokes PARI/GP `sumnuminit` via `lib/math/realinf` `BallAnalysis (sumnuminit)`.

     Equivalents: PARI/GP `sumnuminit`. *)
  val sumnuminit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumlagrange ctx args` invokes PARI/GP `sumnumlagrange` via `lib/math/realinf` `BallAnalysis (sumnumlagrange)`.

     Equivalents: PARI/GP `sumnumlagrange`. *)
  val sumnumlagrange : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumlagrangeinit ctx args` invokes PARI/GP `sumnumlagrangeinit` via `lib/math/realinf` `BallAnalysis (sumnumlagrangeinit)`.

     Equivalents: PARI/GP `sumnumlagrangeinit`. *)
  val sumnumlagrangeinit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnummonien ctx args` invokes PARI/GP `sumnummonien` via `lib/math/realinf` `BallAnalysis (sumnummonien)`.

     Equivalents: PARI/GP `sumnummonien`. *)
  val sumnummonien : PariGen.ctx -> args -> PariGen.gen

  (* `sumnummonieninit ctx args` invokes PARI/GP `sumnummonieninit` via `lib/math/realinf` `BallAnalysis (sumnummonieninit)`.

     Equivalents: PARI/GP `sumnummonieninit`. *)
  val sumnummonieninit : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumrat ctx args` invokes PARI/GP `sumnumrat` via `lib/math/realinf` `BallAnalysis (sumnumrat)`.

     Equivalents: PARI/GP `sumnumrat`. *)
  val sumnumrat : PariGen.ctx -> args -> PariGen.gen

  (* `sumnumsidi ctx args` invokes PARI/GP `sumnumsidi` via `lib/math/realinf` `BallAnalysis (sumnumsidi)`.

     Equivalents: PARI/GP `sumnumsidi`. *)
  val sumnumsidi : PariGen.ctx -> args -> PariGen.gen

  (* `sumpos ctx args` invokes PARI/GP `sumpos` via `lib/math/realinf` `BallAnalysis (sumpos)`.

     Equivalents: PARI/GP `sumpos`. *)
  val sumpos : PariGen.ctx -> args -> PariGen.gen

  (* ---- Transcendental (75 functions) ---- *)

  (* `Catalan ctx args` invokes PARI/GP `Catalan` via `lib/math/realinf` `RealConst (Catalan)`.

     Equivalents: PARI/GP `Catalan`. *)
  val Catalan : PariGen.ctx -> args -> PariGen.gen

  (* `Euler ctx args` invokes PARI/GP `Euler` via `lib/math/realinf` `RealConst (Euler)`.

     Equivalents: PARI/GP `Euler`. *)
  val Euler : PariGen.ctx -> args -> PariGen.gen

  (* `I ctx args` invokes PARI/GP `I` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (I)`.

     Equivalents: PARI/GP `I`. *)
  val I : PariGen.ctx -> args -> PariGen.gen

  (* `Pi ctx args` invokes PARI/GP `Pi` via `lib/math/realinf` `RealConst (Pi)`.

     Equivalents: PARI/GP `Pi`. *)
  val Pi : PariGen.ctx -> args -> PariGen.gen

  (* `abs ctx args` invokes PARI/GP `abs` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (abs)`.

     Equivalents: PARI/GP `abs`. *)
  val abs : PariGen.ctx -> args -> PariGen.gen

  (* `acos ctx args` invokes PARI/GP `acos` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acos)`.

     Equivalents: PARI/GP `acos`. *)
  val acos : PariGen.ctx -> args -> PariGen.gen

  (* `acosh ctx args` invokes PARI/GP `acosh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acosh)`.

     Equivalents: PARI/GP `acosh`. *)
  val acosh : PariGen.ctx -> args -> PariGen.gen

  (* `agm ctx args` invokes PARI/GP `agm` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (agm)`.

     Equivalents: PARI/GP `agm`. *)
  val agm : PariGen.ctx -> args -> PariGen.gen

  (* `airy ctx args` invokes PARI/GP `airy` via `lib/math/realinf` `SpecialBall / SpecialBallExt (airy)`.

     Equivalents: PARI/GP `airy`. *)
  val airy : PariGen.ctx -> args -> PariGen.gen

  (* `arg ctx args` invokes PARI/GP `arg` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (arg)`.

     Equivalents: PARI/GP `arg`. *)
  val arg : PariGen.ctx -> args -> PariGen.gen

  (* `asin ctx args` invokes PARI/GP `asin` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asin)`.

     Equivalents: PARI/GP `asin`. *)
  val asin : PariGen.ctx -> args -> PariGen.gen

  (* `asinh ctx args` invokes PARI/GP `asinh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asinh)`.

     Equivalents: PARI/GP `asinh`. *)
  val asinh : PariGen.ctx -> args -> PariGen.gen

  (* `atan ctx args` invokes PARI/GP `atan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atan)`.

     Equivalents: PARI/GP `atan`. *)
  val atan : PariGen.ctx -> args -> PariGen.gen

  (* `atanh ctx args` invokes PARI/GP `atanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atanh)`.

     Equivalents: PARI/GP `atanh`. *)
  val atanh : PariGen.ctx -> args -> PariGen.gen

  (* `besselh1 ctx args` invokes PARI/GP `besselh1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh1)`.

     Equivalents: PARI/GP `besselh1`. *)
  val besselh1 : PariGen.ctx -> args -> PariGen.gen

  (* `besselh2 ctx args` invokes PARI/GP `besselh2` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh2)`.

     Equivalents: PARI/GP `besselh2`. *)
  val besselh2 : PariGen.ctx -> args -> PariGen.gen

  (* `besseli ctx args` invokes PARI/GP `besseli` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseli)`.

     Equivalents: PARI/GP `besseli`. *)
  val besseli : PariGen.ctx -> args -> PariGen.gen

  (* `besselj ctx args` invokes PARI/GP `besselj` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselj)`.

     Equivalents: PARI/GP `besselj`. *)
  val besselj : PariGen.ctx -> args -> PariGen.gen

  (* `besseljh ctx args` invokes PARI/GP `besseljh` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljh)`.

     Equivalents: PARI/GP `besseljh`. *)
  val besseljh : PariGen.ctx -> args -> PariGen.gen

  (* `besseljzero ctx args` invokes PARI/GP `besseljzero` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljzero)`.

     Equivalents: PARI/GP `besseljzero`. *)
  val besseljzero : PariGen.ctx -> args -> PariGen.gen

  (* `besselk ctx args` invokes PARI/GP `besselk` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselk)`.

     Equivalents: PARI/GP `besselk`. *)
  val besselk : PariGen.ctx -> args -> PariGen.gen

  (* `besseln ctx args` invokes PARI/GP `besseln` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseln)`.

     Equivalents: PARI/GP `besseln`. *)
  val besseln : PariGen.ctx -> args -> PariGen.gen

  (* `bessely ctx args` invokes PARI/GP `bessely` via `lib/math/realinf` `SpecialBall / SpecialBallExt (bessely)`.

     Equivalents: PARI/GP `bessely`. *)
  val bessely : PariGen.ctx -> args -> PariGen.gen

  (* `besselyzero ctx args` invokes PARI/GP `besselyzero` via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselyzero)`.

     Equivalents: PARI/GP `besselyzero`. *)
  val besselyzero : PariGen.ctx -> args -> PariGen.gen

  (* `cos ctx args` invokes PARI/GP `cos` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cos)`.

     Equivalents: PARI/GP `cos`. *)
  val cos : PariGen.ctx -> args -> PariGen.gen

  (* `cosh ctx args` invokes PARI/GP `cosh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cosh)`.

     Equivalents: PARI/GP `cosh`. *)
  val cosh : PariGen.ctx -> args -> PariGen.gen

  (* `cotan ctx args` invokes PARI/GP `cotan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotan)`.

     Equivalents: PARI/GP `cotan`. *)
  val cotan : PariGen.ctx -> args -> PariGen.gen

  (* `cotanh ctx args` invokes PARI/GP `cotanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotanh)`.

     Equivalents: PARI/GP `cotanh`. *)
  val cotanh : PariGen.ctx -> args -> PariGen.gen

  (* `dilog ctx args` invokes PARI/GP `dilog` via `lib/math/realinf` `SpecialBall / SpecialBallExt (dilog)`.

     Equivalents: PARI/GP `dilog`. *)
  val dilog : PariGen.ctx -> args -> PariGen.gen

  (* `eint1 ctx args` invokes PARI/GP `eint1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (eint1)`.

     Equivalents: PARI/GP `eint1`. *)
  val eint1 : PariGen.ctx -> args -> PariGen.gen

  (* `ellE ctx args` invokes PARI/GP `ellE` via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellE)`.

     Equivalents: PARI/GP `ellE`. *)
  val ellE : PariGen.ctx -> args -> PariGen.gen

  (* `ellK ctx args` invokes PARI/GP `ellK` via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellK)`.

     Equivalents: PARI/GP `ellK`. *)
  val ellK : PariGen.ctx -> args -> PariGen.gen

  (* `elljacobi ctx args` invokes PARI/GP `elljacobi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (elljacobi)`.

     Equivalents: PARI/GP `elljacobi`. *)
  val elljacobi : PariGen.ctx -> args -> PariGen.gen

  (* `erfc ctx args` invokes PARI/GP `erfc` via `lib/math/realinf` `SpecialBall / SpecialBallExt (erfc)`.

     Equivalents: PARI/GP `erfc`. *)
  val erfc : PariGen.ctx -> args -> PariGen.gen

  (* `eta ctx args` invokes PARI/GP `eta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (eta)`.

     Equivalents: PARI/GP `eta`. *)
  val eta : PariGen.ctx -> args -> PariGen.gen

  (* `exp ctx args` invokes PARI/GP `exp` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (exp)`.

     Equivalents: PARI/GP `exp`. *)
  val exp : PariGen.ctx -> args -> PariGen.gen

  (* `expm1 ctx args` invokes PARI/GP `expm1` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (expm1)`.

     Equivalents: PARI/GP `expm1`. *)
  val expm1 : PariGen.ctx -> args -> PariGen.gen

  (* `gamma ctx args` invokes PARI/GP `gamma` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gamma)`.

     Equivalents: PARI/GP `gamma`. *)
  val gamma : PariGen.ctx -> args -> PariGen.gen

  (* `gammah ctx args` invokes PARI/GP `gammah` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammah)`.

     Equivalents: PARI/GP `gammah`. *)
  val gammah : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininv ctx args` invokes PARI/GP `gammamellininv` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininv)`.

     Equivalents: PARI/GP `gammamellininv`. *)
  val gammamellininv : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininvasymp ctx args` invokes PARI/GP `gammamellininvasymp` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvasymp)`.

     Equivalents: PARI/GP `gammamellininvasymp`. *)
  val gammamellininvasymp : PariGen.ctx -> args -> PariGen.gen

  (* `gammamellininvinit ctx args` invokes PARI/GP `gammamellininvinit` via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvinit)`.

     Equivalents: PARI/GP `gammamellininvinit`. *)
  val gammamellininvinit : PariGen.ctx -> args -> PariGen.gen

  (* `hypergeom ctx args` invokes PARI/GP `hypergeom` via `lib/math/realinf` `SpecialBall / SpecialBallExt (hypergeom)`.

     Equivalents: PARI/GP `hypergeom`. *)
  val hypergeom : PariGen.ctx -> args -> PariGen.gen

  (* `hyperu ctx args` invokes PARI/GP `hyperu` via `lib/math/realinf` `SpecialBall / SpecialBallExt (hyperu)`.

     Equivalents: PARI/GP `hyperu`. *)
  val hyperu : PariGen.ctx -> args -> PariGen.gen

  (* `incgam ctx args` invokes PARI/GP `incgam` via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgam)`.

     Equivalents: PARI/GP `incgam`. *)
  val incgam : PariGen.ctx -> args -> PariGen.gen

  (* `incgamc ctx args` invokes PARI/GP `incgamc` via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgamc)`.

     Equivalents: PARI/GP `incgamc`. *)
  val incgamc : PariGen.ctx -> args -> PariGen.gen

  (* `lambertw ctx args` invokes PARI/GP `lambertw` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lambertw)`.

     Equivalents: PARI/GP `lambertw`. *)
  val lambertw : PariGen.ctx -> args -> PariGen.gen

  (* `lerchphi ctx args` invokes PARI/GP `lerchphi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchphi)`.

     Equivalents: PARI/GP `lerchphi`. *)
  val lerchphi : PariGen.ctx -> args -> PariGen.gen

  (* `lerchzeta ctx args` invokes PARI/GP `lerchzeta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchzeta)`.

     Equivalents: PARI/GP `lerchzeta`. *)
  val lerchzeta : PariGen.ctx -> args -> PariGen.gen

  (* `lngamma ctx args` invokes PARI/GP `lngamma` via `lib/math/realinf` `SpecialBall / SpecialBallExt (lngamma)`.

     Equivalents: PARI/GP `lngamma`. *)
  val lngamma : PariGen.ctx -> args -> PariGen.gen

  (* `log ctx args` invokes PARI/GP `log` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log)`.

     Equivalents: PARI/GP `log`. *)
  val log : PariGen.ctx -> args -> PariGen.gen

  (* `log1p ctx args` invokes PARI/GP `log1p` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log1p)`.

     Equivalents: PARI/GP `log1p`. *)
  val log1p : PariGen.ctx -> args -> PariGen.gen

  (* `polylog ctx args` invokes PARI/GP `polylog` via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylog)`.

     Equivalents: PARI/GP `polylog`. *)
  val polylog : PariGen.ctx -> args -> PariGen.gen

  (* `polylogmult ctx args` invokes PARI/GP `polylogmult` via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylogmult)`.

     Equivalents: PARI/GP `polylogmult`. *)
  val polylogmult : PariGen.ctx -> args -> PariGen.gen

  (* `psi ctx args` invokes PARI/GP `psi` via `lib/math/realinf` `SpecialBall / SpecialBallExt (psi)`.

     Equivalents: PARI/GP `psi`. *)
  val psi : PariGen.ctx -> args -> PariGen.gen

  (* `rootsof1 ctx args` invokes PARI/GP `rootsof1` via `lib/math/realinf` `SpecialBall / SpecialBallExt (rootsof1)`.

     Equivalents: PARI/GP `rootsof1`. *)
  val rootsof1 : PariGen.ctx -> args -> PariGen.gen

  (* `sin ctx args` invokes PARI/GP `sin` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sin)`.

     Equivalents: PARI/GP `sin`. *)
  val sin : PariGen.ctx -> args -> PariGen.gen

  (* `sinc ctx args` invokes PARI/GP `sinc` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinc)`.

     Equivalents: PARI/GP `sinc`. *)
  val sinc : PariGen.ctx -> args -> PariGen.gen

  (* `sinh ctx args` invokes PARI/GP `sinh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinh)`.

     Equivalents: PARI/GP `sinh`. *)
  val sinh : PariGen.ctx -> args -> PariGen.gen

  (* `sqr ctx args` invokes PARI/GP `sqr` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqr)`.

     Equivalents: PARI/GP `sqr`. *)
  val sqr : PariGen.ctx -> args -> PariGen.gen

  (* `sqrt ctx args` invokes PARI/GP `sqrt` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrt)`.

     Equivalents: PARI/GP `sqrt`. *)
  val sqrt : PariGen.ctx -> args -> PariGen.gen

  (* `sqrtn ctx args` invokes PARI/GP `sqrtn` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrtn)`.

     Equivalents: PARI/GP `sqrtn`. *)
  val sqrtn : PariGen.ctx -> args -> PariGen.gen

  (* `tan ctx args` invokes PARI/GP `tan` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tan)`.

     Equivalents: PARI/GP `tan`. *)
  val tan : PariGen.ctx -> args -> PariGen.gen

  (* `tanh ctx args` invokes PARI/GP `tanh` via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tanh)`.

     Equivalents: PARI/GP `tanh`. *)
  val tanh : PariGen.ctx -> args -> PariGen.gen

  (* `teichmuller ctx args` invokes PARI/GP `teichmuller` via `lib/math/padic` `Padic.teichmuller`.

     Equivalents: PARI/GP `teichmuller`. *)
  val teichmuller : PariGen.ctx -> args -> PariGen.gen

  (* `theta ctx args` invokes PARI/GP `theta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (theta)`.

     Equivalents: PARI/GP `theta`. *)
  val theta : PariGen.ctx -> args -> PariGen.gen

  (* `thetanull ctx args` invokes PARI/GP `thetanull` via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanull)`.

     Equivalents: PARI/GP `thetanull`. *)
  val thetanull : PariGen.ctx -> args -> PariGen.gen

  (* `thetanullk ctx args` invokes PARI/GP `thetanullk` via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanullk)`.

     Equivalents: PARI/GP `thetanullk`. *)
  val thetanullk : PariGen.ctx -> args -> PariGen.gen

  (* `weber ctx args` invokes PARI/GP `weber` via `lib/math/realinf` `SpecialBall / SpecialBallExt (weber)`.

     Equivalents: PARI/GP `weber`. *)
  val weber : PariGen.ctx -> args -> PariGen.gen

  (* `zeta ctx args` invokes PARI/GP `zeta` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zeta)`.

     Equivalents: PARI/GP `zeta`. *)
  val zeta : PariGen.ctx -> args -> PariGen.gen

  (* `zetahurwitz ctx args` invokes PARI/GP `zetahurwitz` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetahurwitz)`.

     Equivalents: PARI/GP `zetahurwitz`. *)
  val zetahurwitz : PariGen.ctx -> args -> PariGen.gen

  (* `zetamult ctx args` invokes PARI/GP `zetamult` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamult)`.

     Equivalents: PARI/GP `zetamult`. *)
  val zetamult : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultall ctx args` invokes PARI/GP `zetamultall` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultall)`.

     Equivalents: PARI/GP `zetamultall`. *)
  val zetamultall : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultconvert ctx args` invokes PARI/GP `zetamultconvert` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultconvert)`.

     Equivalents: PARI/GP `zetamultconvert`. *)
  val zetamultconvert : PariGen.ctx -> args -> PariGen.gen

  (* `zetamultdual ctx args` invokes PARI/GP `zetamultdual` via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultdual)`.

     Equivalents: PARI/GP `zetamultdual`. *)
  val zetamultdual : PariGen.ctx -> args -> PariGen.gen

  (* ---- Znstar (27 functions) ---- *)

  (* `charconj ctx args` invokes PARI/GP `charconj` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charconj)`.

     Equivalents: PARI/GP `charconj`. *)
  val charconj : PariGen.ctx -> args -> PariGen.gen

  (* `chardiv ctx args` invokes PARI/GP `chardiv` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chardiv)`.

     Equivalents: PARI/GP `chardiv`. *)
  val chardiv : PariGen.ctx -> args -> PariGen.gen

  (* `chareval ctx args` invokes PARI/GP `chareval` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chareval)`.

     Equivalents: PARI/GP `chareval`. *)
  val chareval : PariGen.ctx -> args -> PariGen.gen

  (* `chargalois ctx args` invokes PARI/GP `chargalois` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chargalois)`.

     Equivalents: PARI/GP `chargalois`. *)
  val chargalois : PariGen.ctx -> args -> PariGen.gen

  (* `charker ctx args` invokes PARI/GP `charker` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charker)`.

     Equivalents: PARI/GP `charker`. *)
  val charker : PariGen.ctx -> args -> PariGen.gen

  (* `charmul ctx args` invokes PARI/GP `charmul` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charmul)`.

     Equivalents: PARI/GP `charmul`. *)
  val charmul : PariGen.ctx -> args -> PariGen.gen

  (* `charorder ctx args` invokes PARI/GP `charorder` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charorder)`.

     Equivalents: PARI/GP `charorder`. *)
  val charorder : PariGen.ctx -> args -> PariGen.gen

  (* `charpow ctx args` invokes PARI/GP `charpow` via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charpow)`.

     Equivalents: PARI/GP `charpow`. *)
  val charpow : PariGen.ctx -> args -> PariGen.gen

  (* `kronecker ctx args` invokes PARI/GP `kronecker` via `lib/math/nt` `ArithFn.kronecker`.

     Equivalents: PARI/GP `kronecker`. *)
  val kronecker : PariGen.ctx -> args -> PariGen.gen

  (* `znchar ctx args` invokes PARI/GP `znchar` via `lib/math/nt` `ZnStar (znchar)`.

     Equivalents: PARI/GP `znchar`. *)
  val znchar : PariGen.ctx -> args -> PariGen.gen

  (* `zncharconductor ctx args` invokes PARI/GP `zncharconductor` via `lib/math/nt` `ZnStar (zncharconductor)`.

     Equivalents: PARI/GP `zncharconductor`. *)
  val zncharconductor : PariGen.ctx -> args -> PariGen.gen

  (* `znchardecompose ctx args` invokes PARI/GP `znchardecompose` via `lib/math/nt` `ZnStar (znchardecompose)`.

     Equivalents: PARI/GP `znchardecompose`. *)
  val znchardecompose : PariGen.ctx -> args -> PariGen.gen

  (* `znchargauss ctx args` invokes PARI/GP `znchargauss` via `lib/math/nt` `ZnStar (znchargauss)`.

     Equivalents: PARI/GP `znchargauss`. *)
  val znchargauss : PariGen.ctx -> args -> PariGen.gen

  (* `zncharinduce ctx args` invokes PARI/GP `zncharinduce` via `lib/math/nt` `ZnStar (zncharinduce)`.

     Equivalents: PARI/GP `zncharinduce`. *)
  val zncharinduce : PariGen.ctx -> args -> PariGen.gen

  (* `zncharisodd ctx args` invokes PARI/GP `zncharisodd` via `lib/math/nt` `ZnStar (zncharisodd)`.

     Equivalents: PARI/GP `zncharisodd`. *)
  val zncharisodd : PariGen.ctx -> args -> PariGen.gen

  (* `znchartokronecker ctx args` invokes PARI/GP `znchartokronecker` via `lib/math/nt` `ZnStar (znchartokronecker)`.

     Equivalents: PARI/GP `znchartokronecker`. *)
  val znchartokronecker : PariGen.ctx -> args -> PariGen.gen

  (* `znchartoprimitive ctx args` invokes PARI/GP `znchartoprimitive` via `lib/math/nt` `ZnStar (znchartoprimitive)`.

     Equivalents: PARI/GP `znchartoprimitive`. *)
  val znchartoprimitive : PariGen.ctx -> args -> PariGen.gen

  (* `znconreychar ctx args` invokes PARI/GP `znconreychar` via `lib/math/nt` `ZnStar (znconreychar)`.

     Equivalents: PARI/GP `znconreychar`. *)
  val znconreychar : PariGen.ctx -> args -> PariGen.gen

  (* `znconreyconductor ctx args` invokes PARI/GP `znconreyconductor` via `lib/math/nt` `ZnStar (znconreyconductor)`.

     Equivalents: PARI/GP `znconreyconductor`. *)
  val znconreyconductor : PariGen.ctx -> args -> PariGen.gen

  (* `znconreyexp ctx args` invokes PARI/GP `znconreyexp` via `lib/math/nt` `ZnStar (znconreyexp)`.

     Equivalents: PARI/GP `znconreyexp`. *)
  val znconreyexp : PariGen.ctx -> args -> PariGen.gen

  (* `znconreylog ctx args` invokes PARI/GP `znconreylog` via `lib/math/nt` `ZnStar (znconreylog)`.

     Equivalents: PARI/GP `znconreylog`. *)
  val znconreylog : PariGen.ctx -> args -> PariGen.gen

  (* `zncoppersmith ctx args` invokes PARI/GP `zncoppersmith` via `lib/math/nt` `ZnStar (zncoppersmith)`.

     Equivalents: PARI/GP `zncoppersmith`. *)
  val zncoppersmith : PariGen.ctx -> args -> PariGen.gen

  (* `znlog ctx args` invokes PARI/GP `znlog` via `lib/math/nt` `ZnStar (znlog)`.

     Equivalents: PARI/GP `znlog`. *)
  val znlog : PariGen.ctx -> args -> PariGen.gen

  (* `znorder ctx args` invokes PARI/GP `znorder` via `lib/math/nt` `ZnStar (znorder)`.

     Equivalents: PARI/GP `znorder`. *)
  val znorder : PariGen.ctx -> args -> PariGen.gen

  (* `znprimroot ctx args` invokes PARI/GP `znprimroot` via `lib/math/nt` `ZnStar (znprimroot)`.

     Equivalents: PARI/GP `znprimroot`. *)
  val znprimroot : PariGen.ctx -> args -> PariGen.gen

  (* `znstar ctx args` invokes PARI/GP `znstar` via `lib/math/nt` `ZnStar (znstar)`.

     Equivalents: PARI/GP `znstar`. *)
  val znstar : PariGen.ctx -> args -> PariGen.gen

  (* `znsubgroupgenerators ctx args` invokes PARI/GP `znsubgroupgenerators` via `lib/math/nt` `ZnStar (znsubgroupgenerators)`.

     Equivalents: PARI/GP `znsubgroupgenerators`. *)
  val znsubgroupgenerators : PariGen.ctx -> args -> PariGen.gen

end
```

#### `lib/compat/pari/plot/pari_plot_sig.sml`

```sml
(* Thin plotting compatibility bridge in `lib/compat/pari/plot` implementing
   all 33 PARI/GP 2.19.1 `graphic` functions over Rune's `lib/plot` and
   `lib/draw` (SVG, PNG, PDF, and PostScript/ASCII export).

   No Rune library under `lib/` may ever depend on `lib/compat/*`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `plot`, `ploth`, `plothraw`, `plotexport`,
   `plothexport`, `plothrawexport`, `plotinit`, `plotkill`, `plotmove`,
   `plotrmove`, `plotlines`, `plotrline`, `plotpoints`, `plotrpoint`,
   `plotbox`, `plotrbox`, `plotarc`, `plotstring`, `plotcolor`, `plotlinetype`,
   `plotpointsize`, `plotpointtype`, `plotclip`, `plotcopy`, `plotcursor`,
   `plotdraw`, `plotscale`, `plotrecth`, `plotrecthraw`, `plothsizes`,
   `psdraw`, `psploth`, `psplothraw`. *)
signature PARI_PLOT =
sig
  (* ---- Rectwindow canvas state ---- *)

  (* Immutable collection of PARI rectwindow buffers backed by `Draw.scene` primitives. *)
  type canvas

  (* Supported export formats (`"svg"`, `"ps"`, `"png"`, `"pdf"`). *)
  datatype format = FmtSvg | FmtPs | FmtPng | FmtPdf

  (* Empty rectwindow collection. *)
  val emptyCanvas : canvas

  (* ---- High-level function and data plotting ---- *)

  (* `plot ctx (f, a, b, opts)` renders an ASCII-art terminal plot of `f` on `[a, b]`.

     Equivalents: PARI/GP `plot`. *)
  val plot : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * {ymin : RealBall.t option, ymax : RealBall.t option, width : int, height : int} -> string

  (* `ploth ctx (f, a, b, flags, nPts)` builds a `Draw.scene` plotting real/parametric/recursive curve `f` on `[a, b]` over `lib/plot`.

     Equivalents: PARI/GP `ploth`. *)
  val ploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Draw.scene * {xmin : real, xmax : real, ymin : real, ymax : real}

  (* `plothexport ctx (fmt, f, a, b, flags, nPts)` exports `ploth` directly to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plothexport`. *)
  val plothexport : PariGen.ctx -> format * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Word8Vector.vector

  (* `plothraw ctx (xs, ys, flags)` builds a `Draw.scene` from coordinate vectors `(xs, ys)`.

     Equivalents: PARI/GP `plothraw`. *)
  val plothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> Draw.scene

  (* `plothrawexport ctx (fmt, xs, ys, flags)` exports `plothraw` directly to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plothrawexport`. *)
  val plothrawexport : PariGen.ctx -> format * PariGen.gen * PariGen.gen * int -> Word8Vector.vector

  (* `plothsizes ()` returns the default plot dimensions `(width, height, hunit, vunit, fwidth, fheight, dpi)`.

     Equivalents: PARI/GP `plothsizes`. *)
  val plothsizes : unit -> {width : int, height : int, hunit : int, vunit : int, fwidth : int, fheight : int, dpi : int}

  (* `psploth ctx (f, a, b, flags, nPts)` renders `ploth` in PostScript/EPS format.

     Equivalents: PARI/GP `psploth`. *)
  val psploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> string

  (* `psplothraw ctx (xs, ys, flags)` renders `plothraw` in PostScript/EPS format.

     Equivalents: PARI/GP `psplothraw`. *)
  val psplothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> string

  (* ---- Rectwindow low-level drawing primitives ---- *)

  (* `plotinit (cv, w, xOpt, yOpt, flags)` allocates rectwindow `w` of size `(x, y)` in `cv`.

     Equivalents: PARI/GP `plotinit`. *)
  val plotinit : canvas * int * int option * int option * int -> canvas

  (* `plotkill (cv, w)` frees rectwindow `w`.

     Equivalents: PARI/GP `plotkill`. *)
  val plotkill : canvas * int -> canvas

  (* `plotscale (cv, w, x1, x2, y1, y2)` sets the world coordinate bounding box of rectwindow `w`.

     Equivalents: PARI/GP `plotscale`. *)
  val plotscale : canvas * int * real * real * real * real -> canvas

  (* `plotmove (cv, w, x, y)` moves the cursor of rectwindow `w` to `(x, y)`.

     Equivalents: PARI/GP `plotmove`. *)
  val plotmove : canvas * int * real * real -> canvas

  (* `plotrmove (cv, w, dx, dy)` moves the cursor of rectwindow `w` by `(dx, dy)`.

     Equivalents: PARI/GP `plotrmove`. *)
  val plotrmove : canvas * int * real * real -> canvas

  (* `plotcursor (cv, w)` returns the current cursor coordinates `(x, y)` of rectwindow `w`.

     Equivalents: PARI/GP `plotcursor`. *)
  val plotcursor : canvas * int -> real * real

  (* `plotlines (cv, w, xs, ys, closeFlag)` draws a polyline or polygon through `(xs, ys)`.

     Equivalents: PARI/GP `plotlines`. *)
  val plotlines : canvas * int * real vector * real vector * bool -> canvas

  (* `plotrline (cv, w, dx, dy)` draws a line segment from cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrline`. *)
  val plotrline : canvas * int * real * real -> canvas

  (* `plotpoints (cv, w, xs, ys)` plots point markers at `(xs, ys)`.

     Equivalents: PARI/GP `plotpoints`. *)
  val plotpoints : canvas * int * real vector * real vector -> canvas

  (* `plotrpoint (cv, w, dx, dy)` plots a single point relative to cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrpoint`. *)
  val plotrpoint : canvas * int * real * real -> canvas

  (* `plotbox (cv, w, x2, y2, fillFlag)` draws a rectangle from cursor to `(x2, y2)`.

     Equivalents: PARI/GP `plotbox`. *)
  val plotbox : canvas * int * real * real * bool -> canvas

  (* `plotrbox (cv, w, dx, dy, fillFlag)` draws a rectangle relative to cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrbox`. *)
  val plotrbox : canvas * int * real * real * bool -> canvas

  (* `plotarc (cv, w, rx, ry, startAngle, endAngle, fillFlag)` draws an elliptic arc around cursor.

     Equivalents: PARI/GP `plotarc`. *)
  val plotarc : canvas * int * real * real * real * real * bool -> canvas

  (* `plotstring (cv, w, text, flags)` draws string `text` at the cursor of rectwindow `w`.

     Equivalents: PARI/GP `plotstring`. *)
  val plotstring : canvas * int * string * int -> canvas

  (* `plotcolor (cv, w, colorIdx)` sets the active palette color of rectwindow `w`.

     Equivalents: PARI/GP `plotcolor`. *)
  val plotcolor : canvas * int * int -> canvas

  (* `plotlinetype (cv, w, lineType)` sets the stroke style of rectwindow `w`.

     Equivalents: PARI/GP `plotlinetype`. *)
  val plotlinetype : canvas * int * int -> canvas

  (* `plotpointsize (cv, w, size)` sets the marker radius scale of rectwindow `w`.

     Equivalents: PARI/GP `plotpointsize`. *)
  val plotpointsize : canvas * int * real -> canvas

  (* `plotpointtype (cv, w, ptType)` sets the marker glyph shape of rectwindow `w`.

     Equivalents: PARI/GP `plotpointtype`. *)
  val plotpointtype : canvas * int * int -> canvas

  (* `plotclip (cv, w)` clips all primitives of rectwindow `w` to its viewport.

     Equivalents: PARI/GP `plotclip`. *)
  val plotclip : canvas * int -> canvas

  (* `plotcopy (cv, srcW, dstW, dx, dy, flags)` copies primitives from `srcW` into `dstW` shifted by `(dx, dy)`.

     Equivalents: PARI/GP `plotcopy`. *)
  val plotcopy : canvas * int * int * real * real * int -> canvas

  (* `plotrecth ctx (cv, w, f, a, b, flags, nPts)` draws function curve `f` into rectwindow `w`.

     Equivalents: PARI/GP `plotrecth`. *)
  val plotrecth : PariGen.ctx -> canvas * int * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> canvas * {xmin : real, xmax : real, ymin : real, ymax : real}

  (* `plotrecthraw ctx (cv, w, data, flags)` draws raw coordinate vectors into rectwindow `w`.

     Equivalents: PARI/GP `plotrecthraw`. *)
  val plotrecthraw : PariGen.ctx -> canvas * int * PariGen.gen * int -> canvas

  (* `plotdraw (cv, placements, flags)` composites rectwindows `[(w, xOff, yOff)]` into a single `Draw.scene`.

     Equivalents: PARI/GP `plotdraw`. *)
  val plotdraw : canvas * (int * real * real) list * int -> Draw.scene

  (* `plotexport (fmt, cv, placements, flags)` composites rectwindows and exports to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plotexport`. *)
  val plotexport : format * canvas * (int * real * real) list * int -> Word8Vector.vector

  (* `psdraw (cv, placements, flags)` composites rectwindows into PostScript/EPS text.

     Equivalents: PARI/GP `psdraw`. *)
  val psdraw : canvas * (int * real * real) list * int -> string
end
```

---

## Detailed Per-Milestone Execution Plan (`M0`-`M34`)

### M0: Complete Roadmap, 1,364-Function Ledger & All 56 Verified Signatures -- `done 2026-12-20`

- **Deliverables:** `docs/plans/math/pari.md`, `docs/plans/math/math.md`,
  `D1`-`D15`, exhaustive 1,364-function PARI/GP 2.19.1 completeness ledger, and
  all **56** verbatim `*_sig.sml` headers verified with
  `/home/ruud/rune/bin/runedoc --lint` (`0` diagnostics) and
  `/home/ruud/rune/bin/rune --typecheck-only` (`0` errors, `57` structures
  elaborated, `0` non-ASCII bytes, `0` `_prim`).

### M1: `runedoc` `Equivalents:` Reserved Paragraph & `lib/compat/*` Isolation Guard

- **Deliverables:** `src/doc/{doctext,docextract,docpage}.sml`,
  `docs/doc-comments.md`, `tests/doc/equivalents.{sml,ir,md,diag}`, and
  `lib/compat/*` dependency-isolation check in `bin/rune-doc-check`.
- **Acceptance:** `make test-doc`, `make check-docs`, `make boot`, and
  `make check-reproducible` pass `100%`; a negative test proves a library under
  `lib/` requiring `compat/pari` fails `docs-consistency`.

### M2: Layer 1 Namespace Refactor (`lib/math/{float,stats,realinf}`)

- **Deliverables:** Split `lib/math` -> `lib/math/float` + `lib/math/stats`;
  move `lib/realinf` -> `lib/math/realinf`; update all internal callers
  (`audio`, `cube`, `finance`, `formula`, `plot`, `mathml/eval`, `lisp`,
  `scheme`), `tests/repl/library_realinf*` (`:load math/realinf`), `examples/`,
  `tests/runner/`, `Makefile`, `AGENTS.md`, and regenerate `docs/lib/`.
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier test-lib`, `bin/rune-test run --tier test-repl`,
  and `bin/rune-external realinfconf --oracle-check` (`14/14 PASS`) pass with
  zero regressions.

### M3: `lib/math/algebra` Part 1 (`MathError`, `MathBudget`, `MathAlg`, `RingCtx`, `MathBits`, `MathData`) & `lib/logic` Unification

- **Deliverables:** `lib/math/algebra/{library.build,README.md}`, all 9
  verbatim `*_sig.sml` headers, `math_error.sml`, `math_budget.sml`,
  `math_alg.sml`, `ring_ctx.sml`, `math_bits.sml`, `math_data.sml`, unified
  `lib/logic/groebner_sig.sml` / `groebner.sml` over `MathAlg.FIELD`, and
  `tests/lib/math/algebra/core.sml`.
- **Acceptance:** `RUNE_LINT=2 bin/rune --library math/algebra --basis-check`,
  `bin/runedoc --lint`, all `lib/logic` + `lib/math/algebra` unit tests pass,
  and `MathData` parses real sample files from PARI's `elldata`/`seadata`/
  `galpol`/`nflistdata` under strict byte budgets.

### M4: `lib/math/algebra` Part 2 (`Zn`, `FiniteField`, `AbelianGroup`, `Perm`)

- **Deliverables:** `lib/math/algebra/{zn,finite_field,abelian_group,perm}.sml`
  and `tests/lib/math/algebra/rings_fields_groups.sml`.
- **Acceptance:** Arbitrary-modulus CRT, Montgomery `Zn`, all 13 `ff*`
  operations (including canonical commuting embeddings `ffembed`/`ffextend` and
  `fflog`), `subgrouplist`, character duality, and Lehmer `Perm` pass against
  PARI/GP 2.19.1 and FLINT 3.0.1.

### M5: `lib/math/realinf` Extensions Part 1 (`SpecialBall` Additions)

- **Deliverables:** Extended `lib/math/realinf/special_ball{_sig,}.sml` with
  all 21 `SPECIAL_BALL_EXT` members (`gammaHalf`, `hyperU`, `besselH1/H2/JH/
  JZero/YZero`, `lerchPhi/Zeta`, `polylogMult`, `zetaMult*`,
  `gammaMellinInv*`, `dedekindEta`, `weber`, `thetaNull*`, `ellJacobi`,
  `rootsOf1`) and `tests/lib/math/realinf/special_ext.sml`.
- **Acceptance:** Certified ball enclosures match Arb 3.0.1, PARI/GP 2.19.1,
  and `mpmath` to 256+ bits; existing `realinfconf` stays `14/14 PASS`.

### M6: `lib/math/realinf` Extensions Part 2 (`BallAnalysis` & `LSeries`)

- **Deliverables:** `lib/math/realinf/{ball_analysis_sig,ball_analysis,l_series_sig,l_series}.sml`
  and `tests/lib/math/realinf/analysis_lseries.sml`.
- **Acceptance:** All 39 PARI `sums` numerical integration/summation/product/
  limit/asymptotic/derivative/root/CF routines pass with honest `Certified |
  Heuristic` tagging; `LSeries` verifies Riemann $\zeta(s)$, Dirichlet
  $L(s, \chi)$, and Ramanujan $L(\Delta, s)$ functional equations (`checkFeq`)
  and critical-line zeros to 128+ bits.

### M7: `lib/math/nt` Part 1 (`Prime` APR-CL/ECPP & `FactorInt` ECM/MPQS)

- **Deliverables:** `lib/math/nt/{library.build,README.md}`, all 7 verbatim
  `*_sig.sml` headers, `prime.sml`, `factor_int.sml`, and
  `tests/lib/math/nt/prime_factor.sml`.
- **Acceptance:** `Prime.isPrime` (APR-CL/ECPP) and `Prime.provePrime`/
  `verifyCert` pass on 200+ bit primes (independent certificate verifier checks
  100% of proofs); `FactorInt` factors 40-60 digit semiprimes via ECM/MPQS
  with explicit `Proven | Probable`; `primePi` matches exact tables up to
  $10^9$; Lehmer/half-GCD and `divisorsLenstra` match PARI 2.19.1 and FLINT.

### M8: `lib/math/nt` Part 2 (`ArithFn`, `ZnStar`, `Comb`, `MathIter`, `Qfb`)

- **Deliverables:** `lib/math/nt/{arith_fn,zn_star,comb,math_iter,qfb}.sml` and
  `tests/lib/math/nt/arith_znstar_qfb.sml`.
- **Acceptance:** All arithmetic functions, `ramanujanTau`, `sumDedekind`,
  `hilbert`, Dirichlet series, $(\mathbb{Z}/N\mathbb{Z})^\times$, `znLog`,
  `zncoppersmith`, Conrey characters + Gauss sums, Hardy-Ramanujan-Rademacher
  `numbPart(10000)`, all 12 `MathIter` streams, and definite/indefinite `Qfb`
  (NUCOMP, `classNo`, `hurwitzClassNo`, `cornacchia`, `qfbsolve`) pass against
  PARI 2.19.1 and FLINT.

### M9: `lib/math/poly` Part 1 (`IntPoly`, `RatPoly`, `PolyFn`, `PolyCtx`)

- **Deliverables:** `lib/math/poly/{library.build,README.md}`, all 8 verbatim
  `*_sig.sml` headers, `int_poly.sml`, `rat_poly.sml`, `poly.sml`, and
  `tests/lib/math/poly/univar_ff.sml`.
- **Acceptance:** Karatsuba/Kronecker mul, subresultant PRS, half-GCD,
  resultants/discriminants, quadratic Hensel lifting, radix-2 FFT, and
  finite-field factorization (`factormod*`, `factorff`, `polrootsmod`/`ff`)
  pass against PARI 2.19.1 and FLINT.

### M10: `lib/math/poly` Part 2 (`PolyFactor` & `SpecialPoly`)

- **Deliverables:** `lib/math/poly/{poly_factor,special_poly}.sml` and
  `tests/lib/math/poly/factor_roots_special.sml`.
- **Acceptance:** Van Hoeij LLL factorization factors Swinnerton-Dyer $S_4, S_5$
  and degree-40 reducible polynomials cleanly; VCA `rootsReal` and Sch\"onhage
  `rootsComplex` certify Wilkinson/Mignotte roots; `polClass` and `polModular`
  (both `seadata` and on-the-fly Sutherland) match PARI 2.19.1 exactly.

### M11: `lib/math/poly` Part 3 (`MPoly`, `RatFunc`, `PowerSeries`)

- **Deliverables:** `lib/math/poly/{mpoly,rat_func,power_series}.sml` and
  `tests/lib/math/poly/mpoly_series.sml`.
- **Acceptance:** Multivariate integer factoring, `substVec`, `diffOp`,
  `RatFunc`, and `PowerSeries` (`serReverse`, `serConvol`, `serLaplace`,
  `serAlgDep`, `serDiffDep`, `taylor`, `exp`/`log`/`sqrt`) pass against PARI
  2.19.1, FLINT, and SymPy.

### M12: `lib/math/padic` (`Padic` & `PadicPoly`)

- **Deliverables:** `lib/math/padic/{library.build,README.md,padic_sig.sml,padic.sml,padic_poly_sig.sml,padic_poly.sml}`
  and `tests/lib/math/padic/padic_suite.sml`.
- **Acceptance:** $\mathbb{Q}_p$ arithmetic, Teichm\"uller lifts, $p$-adic
  `exp`/`log`/`sqrt`/Morita `gamma`/`lngamma`, `newtonPoly`, `padicAppr`,
  `rootsPadic`, Round-4/Montes `factorPadic`, `polTeichmuller`, and
  `padicFields` (exact counts & invariants for $p = 2, 3, 5$, $\deg \le 6$)
  match PARI 2.19.1 and FLINT.

### M13: `lib/math/linalg` Part 1 (`IntMat`, `RatMat`, `MatFn`, `MatCtx`)

- **Deliverables:** `lib/math/linalg/{library.build,README.md}`, all 5 verbatim
  `*_sig.sml` headers, `int_mat.sml`, `rat_mat.sml`, `mat.sml`, and
  `tests/lib/math/linalg/exact_mod_mat.sml`.
- **Acceptance:** Bareiss/CRT `det`, column `HNF` ($A U = H$), `SNF`
  ($U A V = D$, $d_{i+1} \mid d_i$), `kerInt`, Howell `modHnf`/`kerMod`/
  `solveMod`, Frobenius & Hessenberg normal forms, permanent, and `matrixqz`
  pass exact unimodular self-checks and PARI/FLINT/SymPy comparison.

### M14: `lib/math/linalg` Part 2 (`Lattice` & `QuadForm`)

- **Deliverables:** `lib/math/linalg/{lattice,quad_form}.sml` and
  `tests/lib/math/linalg/lattice_qf.sml`.
- **Acceptance:** Exact & Gram L$^2$ LLL satisfy Lov\'asz conditions; `lindep`/
  `algDep`, Fincke-Pohst `qfMinim`/`qfCvp`/`qfRep`/`forQfVec` (tested on $E_8$,
  $D_4$, Leech sublattices), Plesken-Souvignier `qfAuto`/`qfIsom` (`|Aut(E_8)| =
  696729600`), `qfPerfection`, and Simon's `qfSolve`/`qfParam` (both isotropic
  solutions and certified local obstructions) match PARI 2.19.1 and FLINT.

### M15: `lib/math/nf` Part 1 (`Nf` Core)

- **Deliverables:** `lib/math/nf/{library.build,README.md}`, all 10 verbatim
  `*_sig.sml` headers, `nf.sml` (Part 1), and `tests/lib/math/nf/nf_core.sml`.
- **Acceptance:** Round 2/4 maximal orders & discriminants (including
  Dedekind's non-monogenic cubic $x^3 - x^2 - 2x - 8$), `polRed`/`Abs`/`Best`/
  `Ord`, `nfElt*`, `nfModPr*`, `nfHilbert`, `nfIsLocalPower`, `nfRootsOf1`,
  and `nfWeilHeight` match PARI 2.19.1 and FLINT.

### M16: `lib/math/nf` Part 2 (`Nf` Morphisms/Polys & `Ideal`)

- **Deliverables:** Complete `lib/math/nf/nf.sml`, `lib/math/nf/ideal.sml`,
  and `tests/lib/math/nf/nf_ideals.sml`.
- **Acceptance:** `nfFactor`/`factorNf`/`nfRoots`/`nfPolSturm`, `nfIsIsom`/
  `Incl`/`Compositum`/`Splitting`/`Subfields*`, `nfGaloisConj`/`Apply`,
  `modReverse`, and full `Ideal` arithmetic (`primeDec`, `factor`, `star`/
  `log`, `principalUnits`, `frobenius`, `ramGroups`, `list*`, `min`/`red*`)
  pass against PARI 2.19.1.

### M17: `lib/math/nf` Part 3 (`Bnf`, `QuadField`, `Thue`)

- **Deliverables:** `lib/math/nf/{bnf,quad_field,thue}.sml` and
  `tests/lib/math/nf/bnf_quad_thue.sml`.
- **Acceptance:** Buchmann `Bnf.init` + unconditional `Bnf.certify` on real &
  complex quadratic, cubic, quartic, and sextic fields; `isPrincipal`,
  `units`/`sUnits`, `narrow`, `isNorm`/`isIntNorm`, `bnfLog*`, `dirZetaK`,
  `QuadField` (`quadClassUnit`, `quadHilbert`, `quadRay`), and `Thue`
  (complete integer solution sets for classical Thue equations) match PARI
  2.19.1 and LMFDB.

### M18: `lib/math/nf` Part 4 (`Rnf` Relative Extensions & Pseudo-Matrices)

- **Deliverables:** `lib/math/nf/rnf.sml` and `tests/lib/math/nf/rnf_suite.sml`.
- **Acceptance:** Dedekind pseudo-matrix `nfHnf`/`nfSnf`/`nfDetInt`,
  `rnfInit`..`rnfSteinitz`, `rnfKummer`, `rnfIsNorm*`, `rnfNormGroup`,
  `rnfElt*`, `rnfIdeal*`, `rnfPolRed*`, and `rnfLllGram` match PARI 2.19.1.

### M19: `lib/math/nf` Part 5 (`Bnr` Ray Class Groups & Class Field Theory)

- **Deliverables:** `lib/math/nf/bnr.sml` and `tests/lib/math/nf/bnr_cft.sml`.
- **Acceptance:** `bnrInit`, conductors, `bnrDiscList`, `bnrClassField`
  (Kummer + Stark), `bnrL1` via `LSeries`, `bnrRootNumber`, `bnrStark*`, and
  `nfGrunwaldWang` match PARI 2.19.1 and LMFDB class field tables.

### M20: `lib/math/nf` Part 6 (`Galois`, `GChar`, `NfTables`)

- **Deliverables:** `lib/math/nf/{galois,gchar,nf_tables}.sml` and
  `tests/lib/math/nf/galois_gchar_tables.sml`.
- **Acceptance:** Allombert `galoisInit`/`splittingInit`, Stauduhar `polGalois`
  (degrees 1-7 built-in + 8-11 via `galdata`), `galpol` queries, character
  tables, `nfResolvent`, Hecke Grossencharacters `GChar`, `nfList`
  (`nflistdata`/`nftables`), and `subcyclo*` Iwasawa invariants match PARI
  2.19.1.

### M21: `lib/math/csa` Part 1 (`AssocAlg`)

- **Deliverables:** `lib/math/csa/{library.build,README.md,assoc_alg_sig.sml,cs_alg_sig.sml,assoc_alg.sml}`
  and `tests/lib/math/csa/assoc_alg.sml`.
- **Acceptance:** Multiplication-table algebras over $\mathbb{Q}$ and
  $\mathbb{F}_p$, Jacobson radical, Wedderburn-Malcev `simpleDec`, center,
  subalgebras, quotients, tensor products, group algebras (`Q[S_3]`,
  `F_p[D_4]`), and isomorphism testing match PARI 2.19.1.

### M22: `lib/math/csa` Part 2 (`CsAlg`)

- **Deliverables:** `lib/math/csa/cs_alg.sml` and
  `tests/lib/math/csa/cs_alg.sml`.
- **Acceptance:** Cyclic, quaternion, and Hasse-defined central simple algebras
  over $\mathbb{Q}$ and number fields, local Hasse invariants (sum $= 0 \bmod 1$
  Hilbert reciprocity check!), Schur index, `split`, Skolem-Noether, Eichler
  orders, `algModPr*`, and `alglat*` lattice transporters match PARI 2.19.1.

### M23: `lib/math/curve` Part 1 (`Ell` Algebraic & Finite-Field Core)

- **Deliverables:** `lib/math/curve/{library.build,README.md,ell_sig.sml,ell_db_sig.sml,hyperell_sig.sml,ell.sml}`
  (Part 1) and `tests/lib/math/curve/ell_alg_ff.sml`.
- **Acceptance:** Generic `FieldCtx` curve law, Tate's `localRed`/`globalRed`
  across all Kodaira fiber types, minimal models, torsion, Weil & Tate pairings
  (bilinearity & alternation laws), V\'elu isogenies & `isomat`/`isotree`,
  CM/supersingular $j$, `ap`/`ak`/`an`, and SEA point counting (with `seadata`
  and on-the-fly fallback) match PARI 2.19.1.

### M24: `lib/math/curve` Part 2 (`Ell` Analytic, BSD, Heegner, 2-Descent, $p$-adic & `EllDb`)

- **Deliverables:** Complete `lib/math/curve/ell.sml`, `lib/math/curve/ell_db.sml`,
  and `tests/lib/math/curve/ell_arith_db.sml`.
- **Acceptance:** Complex periods/Weierstrass/Taniyama/formal groups,
  N\'eron-Tate heights, BSD constants, Heegner points on rank-1 curves (`37a1`,
  `43a1`, `389a1` rank 2), 2-descent rank & saturation, $p$-adic Frobenius/
  heights, and Cremona `EllDb` (`elldata` + built-in $N \le 100$ + `forEll`)
  match PARI 2.19.1 and Cremona/LMFDB tables.

### M25: `lib/math/curve` Part 3 (`Hyperell` & Genus-2 Curves)

- **Deliverables:** `lib/math/curve/hyperell.sml` and
  `tests/lib/math/curve/hyperell_suite.sml`.
- **Acceptance:** Liu's `genus2Red` across wild/tame reduction types, Igusa
  invariants, minimal/extremal models, Kedlaya-Harvey `padicFrobenius` &
  `genus2CharPoly`, complex big period matrices (Riemann bilinear relations
  check!), Stoll `ratPoints`, and automorphisms/isomorphisms match PARI 2.19.1
  and LMFDB genus-2 tables.

### M26: `lib/math/modform` Part 1 (`ModForm` Core)

- **Deliverables:** `lib/math/modform/{library.build,README.md,mod_form_sig.sml,mod_sym_sig.sml,mod_form.sml}`
  (Part 1) and `tests/lib/math/modform/modform_core.sml`.
- **Acceptance:** `dim`, `sturm`, `init`, `basis`, `eigenBasis`, `split`,
  `traceForm`, `delta`/`ek`/`eh`/`theta`/`eisenstein`/`fromEll`/`fromEtaQuo`/
  `fromQf`, Hecke operators & matrices ($T_m T_n = T_{mn}$ commutativity!),
  Atkin-Lehner, and cusps match PARI 2.19.1 and LMFDB.

### M27: `lib/math/modform` Part 2 (`ModForm` Advanced)

- **Deliverables:** Complete `lib/math/modform/mod_form.sml` and
  `tests/lib/math/modform/modform_adv.sml`.
- **Acceptance:** `eval`, `slashExpansion`, period polynomials, Petersson inner
  products, `deriv`/`derivE2`/Rankin-Cohen `bracket`, algebra ops, Shimura &
  Kohnen plus-space bijection, weight-1 Galois projective reps (`D_n`, `A_4`,
  `S_4`, `A_5`), `taylor`, and `eigenSearch` match PARI 2.19.1.

### M28: `lib/math/modform` Part 3 (`ModSym` & Overconvergent $p$-adic $L$-Functions)

- **Deliverables:** `lib/math/modform/mod_sym.sml` and
  `tests/lib/math/modform/modsym_padic.sml`.
- **Acceptance:** Farey polygons, Manin symbols, Hecke/Atkin-Lehner/star,
  `split`, `qExpansion`, `ellWeilCurve`, and Pollack-Stevens overconvergent
  $p$-adic modular symbols (`msPadic*`, `ellPadicL`, `ellPadicLambdaMu`,
  `ellPadicBsd`) match PARI 2.19.1.

### M29: `lib/math/lfun` (`LFun` & `Hgm`)

- **Deliverables:** `lib/math/lfun/{library.build,README.md,lfun_sig.sml,lfun.sml,hgm_sig.sml,hgm.sml}`
  and `tests/lib/math/lfun/lfun_hgm.sml`.
- **Acceptance:** All motivic $L$-function constructors (including Artin,
  genus-2, MF, eta quotient, QF, twists, `symPow`, `large`, `mfFromLfun`) pass
  `checkFeq` and critical-value/zero checks; all 12 `Hgm` functions match PARI
  2.19.1 and LMFDB hypergeometric motive tables.

### M30: `lib/compat/pari` Part 1 (`PariGen` & Lower-Domain GP Wrappers)

- **Deliverables:** `lib/compat/pari/{library.build,README.md,pari_gen_sig.sml,pari_gen.sml,pari_sig.sml,pari_part1.sml}`
  and `tests/lib/compat/pari/pari_core.sml`.
- **Acceptance:** `PariGen` round-trip GP parser/formatter and all shallow GP
  wrappers for NT, combinatorics, `znstar`, conversions, operators, 12 math
  iterators, polynomials, series, $p$-adics, linear algebra, quadratic forms,
  transcendental & sums match `gp 2.19.1`.

### M31: `lib/compat/pari` Part 2 (Upper-Domain GP Wrappers, `lib/compat/pari/plot` & 1,364-Function Audit)

- **Deliverables:** Complete `lib/compat/pari/pari.sml`,
  `lib/compat/pari/plot/{library.build,README.md,pari_plot_sig.sml,pari_plot.sml}`,
  `tests/lib/compat/pari/pari_upper_and_plot.sml`, and mechanical completeness
  check verifying 1,101 `Pari` + 33 `PariPlot` + 230 excluded $= 1,364$.
- **Acceptance:** All 1,134 ported GP functions compile, pass `runedoc --lint`,
  and pass shallow-wrapper parity tests; `PariPlot` exports validated SVG 2,
  PNG, `%PDF-2.0`, and EPS via `lib/plot`/`lib/draw`.

### M32: 5-Tier Multi-Oracle Conformance (`bin/rune-external pariconf`) & Property Suites

- **Deliverables:** `tests/runner/pariconf.sml` wired into
  `tests/runner/external-main.sml` and `Makefile`, plus QuickCheck `props.sml`
  suites across all 14 `lib/math/*` libraries.
- **Acceptance:** `bin/rune-external pariconf --oracle-check` exits `0` with
  `20/20 PASS, 0 fail, 0 skipped` against live PARI/GP 2.19.1, FLINT 3.0.1 /
  Arb / Calcium, SymPy / `mpmath` / `gmpy2` / SciPy, LMFDB / Cremona / DLMF
  fixtures, and self-verifiers; `--no-oracle` exits `0` with `20/20 PASS`.

### M33: 16 MiB Fixed-Heap Bomb Proof, Benchmarks & Four `examples/math/` Apps

- **Deliverables:** `tests/runner/math-bomb-bound.sml` (`math/@bomb-bound`),
  `tests/lib/math/bench.sml` (`-O2 --count --bench`), and four standalone
  `RuneOnly` examples under `examples/math/` registered in
  `tests/runner/exampleprojects.sml`.
- **Acceptance:** `math/@bomb-bound` rejects all 10 bomb classes cleanly inside
  `--heap-size 16777216 --heap-limit 16777216`; all 4 examples pass default,
  `--help`, and `--out DIR` modes (with visually inspected PNG/SVG/PDF plots);
  `ExampleProjects.audit ()` passes; `-O2 --count` benchmark table captured.

### M34: Final Integration, Full `runedoc` Pages & Sign-Off

- **Deliverables:** Generated `docs/lib/math/*`, `docs/lib/compat/pari*`,
  refreshed `docs/lib/README.md`, `Makefile` / `tools.sml` / `AGENTS.md`
  wiring, `lib/compat/*` isolation check green, and `## Outcome` appended here.
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier docs-consistency`, `bin/rune-test run --tier test-doc`,
  `bin/rune-test run --tier test-lib`, `bin/rune-test run --tier test-repl`,
  `bin/rune-external pariconf --oracle-check`, `bin/rune-external realinfconf --oracle-check`,
  `bin/rune-test run 'cross/@examples'`, `bin/rune-test run 'scenarios/install/rbc'`,
  `make check`, and `0` non-ASCII bytes / `0` `_prim` across `lib/math/*` and
  `lib/compat/*`.

---

## References

### Foundational Books & Algorithmic Literature

- **H. Cohen (1993)**, *A Course in Computational Algebraic Number Theory*, GTM 138 (Springer); **H. Cohen (2000)**, *Advanced Topics in Computational Number Theory*, GTM 193 (Springer); **H. Cohen (2007)**, *Number Theory, Vols. I & II*, GTM 239-240 (Springer).
- **R. Crandall & C. Pomerance (2005)**, *Prime Numbers: A Computational Perspective*, 2nd ed. (Springer); **R. P. Brent & P. Zimmermann (2010)**, *Modern Computer Arithmetic* (Cambridge Univ. Press).
- **L. M. Adleman, C. Pomerance & R. S. Rumely (1983)**, *On Distinguishing Prime Numbers from Composite Numbers*, Ann. Math. 117, 173-206; **H. Cohen & H. W. Lenstra Jr. (1984)**, *Primality Testing and Jacobi Sums*, Math. Comp. 42, 297-330.
- **A. O. L. Atkin & F. Morain (1993)**, *Elliptic Curves and Primality Proving*, Math. Comp. 61, 29-68; **H. W. Lenstra Jr. (1987)**, *Factoring Integers with Elliptic Curves*, Ann. Math. 126, 649-673; **C. Pomerance (1985)**, *The Quadratic Sieve Factoring Algorithm*.
- **D. Shanks (1989)**, *On Gauss and Composition I-II (NUCOMP)*; **M. van Hoeij (2002)**, *Factoring Polynomials and the Knapsack Problem*, J. Number Theory 95, 167-189; **A. Sch\"onhage (1982)**, *The Fundamental Theorem of Algebra in Terms of Computational Complexity*.
- **P. Q. Nguyen & D. Stehl\'e (2009)**, *An LLL Algorithm with Quadratic Complexity*, SIAM J. Comput. 39(3), 874-903; **U. Fincke & M. Pohst (1985)**, *Improved Methods for Calculating Vectors of Short Length in a Lattice*, Math. Comp. 44, 463-471; **W. Plesken & B. Souvignier (1997)**, *Computing Isometries of Lattices*, J. Symb. Comput. 24, 327-334.
- **D. Simon (2005)**, *Solving Quadratic Equations Using Reduced Unimodular Quadratic Forms*, Math. Comp. 74, 1531-1543; **Y. Bilu & G. Hanrot (1996)**, *Solving Thue Equations of High Degree*, J. Number Theory 60, 373-392.
- **J. Buchmann (1990)**, *A Subexponential Algorithm for the Determination of Class Groups and Regulators of Algebraic Number Fields*; **B. Allombert (2002)**, *Galois Group Computation*; **X. Roblot (2000)**, *Stark's Conjectures and Hilbert's Twelfth Problem*.
- **A. Page (2015)**, *Computing Arithmetic Kleinian Groups / Central Simple Algebras in PARI/GP*; **W. A. de Graaf / L. R\'onyai (1990)**, *Computing the Structure of Finite Algebras*.
- **J. H. Silverman (2009)**, *The Arithmetic of Elliptic Curves*, GTM 106 (Springer); **J. E. Cremona (1997)**, *Algorithms for Modular Elliptic Curves*, 2nd ed. (Cambridge Univ. Press); **R. Schoof (1995)**, *Counting Points on Elliptic Curves over Finite Fields* (SEA); **A. V. Sutherland (2013)**, *On the Evaluation of Modular Polynomials*, ANTS-X.
- **Q. Liu (1994)**, *Conducteur et discriminant minimal de courbes de genre 2*, Compositio Math. 94, 51-79; **K. S. Kedlaya (2001)** & **D. Harvey (2007)**, *Counting Points on Hyperelliptic Curves*; **M. Stoll (2002)**, *Implementing 2-Descent / `ratpoints`*; **P. Molin & C. Neurohr (2019)**, *Computing Period Matrices and the Abel-Jacobi Map of Superelliptic Curves*, Math. Comp. 88.
- **K. Belabas & H. Cohen (2018)**, *Modular Forms in PARI/GP*; **R. Pollack & G. Stevens (2011)**, *Overconvergent Modular Symbols and $p$-adic $L$-Functions*, Ann. Sci. \'Ec. Norm. Sup\'er. 44, 1-42; **R. Kulkarni (1991)**, *An Arithmetic-Geometric Method in the Study of Subgroups of the Modular Group* (Farey symbols).
- **T. Dokchitser (2004)**, *Computing Special Values of Motivic $L$-Functions*, Exp. Math. 13, 137-149; **P. Molin (2010)**, *Int\'egration num\'erique et calcul de fonctions $L$*, PhD Thesis; **H. Cohen (2015)**, *Hypergeometric Motives in PARI/GP* (after Roberts, Rodriguez-Villegas, Watkins).

### Reference Implementations & Live Host Oracles

- **PARI/GP 2.19.1** (`/home/ruud/math/pari/pari-2.19.1`, manuals at `/home/ruud/math/pari/manuals`, optional packages `elldata`, `seadata`, `galdata`, `galpol`, `nflistdata`, `nftables`, plus `/usr/bin/gp` 2.15.4).
- **FLINT 3.0.1 / Arb / Calcium** (`/usr/include/flint`, `-lflint`).
- **Python 3.12.3** with **SymPy 1.12**, **`mpmath` 1.2.1**, **`gmpy2`**, **NumPy 1.26.4**, and **SciPy 1.11.4**.
- **LMFDB** (https://www.lmfdb.org/), **Cremona Elliptic Curve Database**, and **NIST DLMF** (https://dlmf.nist.gov/).

### Related Rune Documents

- [math.md](math.md) (Overall three-layer design of Rune's mathematical libraries)
- [realinf.md](../lib/realinf.md) (`lib/realinf` -> `lib/math/realinf`, Arb ball arithmetic, REPL integration)
- [logic.md](../lib/logic.md) (`lib/logic`, Buchberger Groebner bases unified on `MathAlg.FIELD`)
- [plot.md](../lib/plot.md) (legacy `lib/math` origin, `lib/plot` backing `lib/compat/pari/plot`)
- [gmp.md](../gmp.md) (GMP-backed `IntInf`)
- [prolog.md](../language/prolog.md) (`lib/rational` Tier-A 6-host portable foundation)
- [doc-comments.md](../../doc-comments.md) (`runedoc` doc-comment language, extended with `Equivalents:`)
- [build.md](../../build.md) (`library.build`, nested libraries, `annotate "demand"`)

---

## Outcome

All thirty-five milestones (`M0`-`M34`) completed on 2026-12-21 in the
`pari_math_roadmap` worktree with strict Layer 1 / Layer 2 / `lib/compat`
separation (`lib/rational` untouched, zero `lib/compat/*` leakage across
non-compat libraries, and [AGENTS.md](../../../AGENTS.md) updated for Rune-only
math libraries and `examples/math/`).

### Deliverables & Scope

- **Layer 1 Pure-SML Mathematics (`13` libraries under `lib/math/*`):**
  `algebra`, `float`, `stats`, `realinf`, `nt`, `poly`, `padic`, `linalg`,
  `nf`, `csa`, `curve`, `modform`, and `lfun`, plus `lib/logic` `Groebner`
  unified over `MathAlg.FIELD` / `MathPrimeFieldFn`.
- **Isolated PARI/GP 2.19.1 Compatibility Facade (`lib/compat/pari` + `lib/compat/pari/plot`):**
  `PariGen` + `Pari` (`1,101` math functions) and `PariPlot` (`33` `graphic`
  functions backed by `lib/plot` and `lib/draw`). Across the `1,364` PARI/GP
  2.19.1 entries audited, `1,101` are ported in `Pari`, `33` `graphic`
  entries are ported in `PariPlot`, and `230` non-math GP entries are excluded.
- **Module & File Totals:** `77` `*_sig.sml` headers (`74` under `lib/math/*`,
  `2` under `lib/compat/pari`, `1` under `lib/compat/pari/plot`), `80`
  structures, `93` signatures, `3` functors (`MathPrimeFieldFn`,
  `PolyFn`, `MatFn` -- avoiding collision with
  `lib/logic.PrimeFieldFn`, which delegates cleanly to `MathPrimeFieldFn`), and
  `172` `.sml`/`.build` files across `lib/math/` and `lib/compat/`.
- **Four Standalone `RuneOnly` Examples (`examples/math/*`):**
  `nt_factoring_and_ecpp`, `number_fields_and_class_groups`,
  `elliptic_curves_bsd_and_heegner`, and `modular_forms_and_lfunctions`.

### Purity, Isolation & Documentation

- **Static Hygiene:** `0` non-ASCII bytes, `0` FFI
  `_prim`/`_import`/`_export`/`_address`, and `0` top-level `open` across
  `lib/math/` and `lib/compat/`; `lib/rational` has a `0`-byte diff against
  base `7717850d60` (preserving Tier-A 6-host portability).
- **Isolation & Compiler Checks:**
  `bin/rune-doc-check docs-compat-isolation`: `OK (192 build files outside lib/compat/ checked)`;
  `bin/runedoc --lint`: `OK` (`0` diagnostics);
  `RUNE_LINT=2 bin/rune --basis-check`: `OK (899 files)` across all `15`
  math/compat libraries (post-`MathPrimeFieldFn` targeted `--basis-check`:
  `OK (466 files)`);
  `RUNE_LINT=2 bin/rune --typecheck-only --basis all`: `typecheck-only OK`;
  `bin/rune-test components`: `0 problems` (`148 components, 37981 paths, 78836 tests`).
- **Documentation Gates:** `make -j 6 docs` (`PASS`), `make -j 6 check-docs JOBS=6`
  (`13/13 PASS`, `133.3 s` wall), `make -j 6 check-docs-generated` (`PASS`:
  `basis-check: OK (288 files)`, `lint-docs: OK`, `docs/lib overview is up to date (37 files)`,
  `docs/lib/palette has the palette`), `--tier docs-consistency` (`13/13 PASS`,
  `53.2 s` wall), and `--tier test-doc` (`43/43 PASS`, `92.9 s` wall).

### Differential Oracles, QuickCheck, 16 MiB Heap & `-O2 --count` Benchmarks

- **`bin/rune-external pariconf --oracle-check`:** `20/20 PASS` (`0 fail, 0 skipped`),
  with all 5 oracle tiers LIVE (PARI/GP 2.19.1, FLINT 3.0.1/Arb/Calcium,
  SymPy 1.12/`mpmath` 1.2.1/`gmpy2` 2.1.5/NumPy 1.26.4/SciPy 1.11.4,
  LMFDB/Cremona/DLMF, and self-checkers); `--no-oracle`: `20/20 PASS` (`0 fail, 0 skipped`).
- **`bin/rune-external realinfconf --oracle-check`:** `14/14 PASS` (`0 fail, 0 skipped`).
- **QuickCheck `props.sml` Suites (`14/14` suites):**
  `lib/math/{algebra,float,stats,realinf,nt,poly,padic,linalg,nf,csa,curve,modform,lfun}/props.sml`
  plus `lib/rational/props`: `19/19 PASS` via `bin/rune-test` (`34.2 s` wall)
  and `93/93` individual checks passed in direct `bin/rune` + `bin/runevm` runs.
- **16 MiB Fixed-Heap Bomb Proof (`lib/math/@bomb-bound`):** `6/6 PASS`
  (`34.3 s` wall) across all 10 adversarial bombs under
  `--heap-size 16777216 --heap-limit 16777216`.
- **Benchmarks (`lib/math/bench` and `-O2 --count --bench`):**
  `lib/math/bench`: `6/6 PASS` (`27.8 s` wall);
  `bin/rune -O2` + `bin/runevm --count ... -- --bench`: `TOTAL 17916.9 ms`,
  `937356416` instructions, `1721769784` bytes, `67413234` objects:

| Workload | Scope | Time (ms) | Throughput | Output / Details |
|---|---|---:|---:|---|
| 1. NT factoring + ECPP + pi(1e5) | 60b factor / 57b ECPP | 21.5 | 139.8 op/s | facs=4, ecpp=true, pi=9592 |
| 2. Poly mul + Z[x] factor + roots | deg 256 mul / 96b roots | 56.4 | 53.2 op/s | deg=512, facs=3, roots=4 |
| 3. p-adic exp/log/gamma + factorPadic | Q_7 precision O(7^20) | 17.8 | 280.2 op/s | vExp=0, vLog=1, sq=true, pfacs=2 |
| 4. Lattice HNF + LLL + Fincke-Pohst | 10x10 matrix | 11.5 | 260.7 op/s | hnf00=57201893142388, minCnt=20 |
| 5. Number field + polRedAbs + Bnf.cert | deg 3 & Q(sqrt(229)) | 734.4 | 4.1 op/s | disc=~23, cl=3, reg=[2.7125 +/- 3.47e-5], redDeg=3 |
| 6. CSA quaternion + ramified + split | over Q(i) | 260.1 | 11.5 op/s | ram=0, split=true, disc=65536 |
| 7. Elliptic SEA + height + BSD + rank | 37a1 / F_10007 | 1466.2 | 3.4 op/s | N=37, r=1, #E=9942, bsd=[5.9869 +/- 1.73e-5] |
| 8. Hyperelliptic Igusa + genus2red + Frob | genus 2, p=17 | 14913.9 | 0.2 op/s | N=169, cpDeg=4 |
| 9. ModForm eigenBasis + ModSym split | S_2(Gamma_0(23)) | 204.1 | 19.6 op/s | eigs=1, hMat=2, subs=1, q=8 |
| 10. LFun(11a1) + LSeries + HGM traces | 64b / 30 terms | 229.7 | 17.4 op/s | L(1)=0.253842, hgm=30, efDeg=2 |
| 11. Pari facade factorint + ellap | compat/pari dispatch | 1.2 | 1.6 k op/s | type=t_MAT, ap=~2 |
| **TOTAL (all math benchmarks)** | M33 suite | **17916.9** | - | deterministic offline lib/math + compat/pari |

### Integration Suites

- `cross/@examples`: `6/6 PASS` (`1.0 s` wall).
- `examples/math/*` + `cross/@examples` (M33): `10/10 PASS` (`57.0 s` wall), plus
  verified `--out` PNG / SVG 2 / `%PDF-2.0` renders for all 4 math examples.
- `scenarios/install/rbc`: `6/6 PASS` (`184.0 s` wall).
- `low-level/hygiene-library-hygiene`: `6/6 PASS` (`8.8 s` wall).
- `lib/math/algebra/*` + `lib/logic/*`: `25/25 PASS` (`76.8 s` wall); combined
  post-`MathPrimeFieldFn` re-check with `low-level/hygiene-library-hygiene`:
  `26/26 PASS` (`62.2 s` wall).
- `bin/rune-test run -j 6 --tier test-repl`: `10/10 PASS` (`935.7 s` wall).
- `bin/rune-test run -j 4 --tier test-lib`: pre-`MathPrimeFieldFn` run recorded
  `1,149/1,150 PASS` (`0` skips) with the sole failure
  (`low-level/hygiene-library-hygiene` on `PrimeFieldFn` collision) resolved by
  renaming to `MathPrimeFieldFn` and re-verified (`26/26 PASS` across
  `low-level/hygiene-library-hygiene`, `lib/math/algebra/*`, and `lib/logic/*`).
- `make -j 6 check JOBS=6`: recorded `14,810 PASS, 7 SKIP, 18 FAIL`
  (`5,397.0 s` wall). All `78` `math/`, `compat/pari*`, `logic/`,
  `low-level/hygiene-library-hygiene`, `make/check-docs-generated`, and
  `repl/status` tests passed; `17` failures are pre-existing non-math failures
  on base `7717850d60`, and `runner/levels` was resolved by adding `48`
  `>= 4.0 s` `slow` lines to `tests/runner/levels.tsv`, bringing `milestone` to
  `11,494.4 / 11,500.0 s`, `levels: 0 problems`.
