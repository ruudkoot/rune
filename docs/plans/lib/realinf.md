# Roadmap: Arbitrary-Precision Real & Complex Numbers, Ball Arithmetic, Special Functions, Linear Algebra & REPL Integration (`lib/realinf`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`), 3D Geometry / Numerical
Math & Statistics / Font Shaping & LaTeX Math / 2D & 3D Vector Graphics /
Mathematical & Statistical Plotting ([plot.md](plot.md), `3bbec81121`),
Human, Astronomical & Financial Calendars, Time Zones, Recurrences & Economic
Time Series ([calendar.md](calendar.md), `8ece67a7bc`), Quantitative Finance,
Derivatives Pricing, Risk & XVA ([finance.md](finance.md), `c7874403e8`),
Computational Logic, Universal Algebra, Term Rewriting, Unification Theory &
Buchberger Groebner Bases ([logic.md](logic.md)), GMP-backed `IntInf`
([gmp.md](../gmp.md)), and Exact Arbitrary-Precision Rationals (`lib/rational`,
[prolog.md](../language/prolog.md) `M1`/`D17`) established Rune's high-speed
arbitrary-precision integer, exact rational, numerical binary64, symbolic
polynomial, and interactive REPL foundations. Building cleanly on Rune's
GMP-backed `IntInf` and `lib/rational` -- while keeping `lib/basis`,
`lib/rational`, `lib/math`, `lib/logic`, `lib/plot`, and
[libhosts.sml](../../../tests/runner/libhosts.sml) completely untouched -- this
roadmap specifies **a strictly acyclic, zero-graphics, Rune-only pure-SML '97
arbitrary-precision real and complex mathematics library (`lib/realinf`,
`Area: Mathematics`)**, with zero C FFI (`0` `_prim`), paired with general
library loading (`--library NAME` / `:load NAME`) and automatic
`Compiler.addPrettyPrinter` activation in `rune-repl` (`src/repl/`):

- **Layer 1 -- Arbitrary-Precision Dyadic Floating-Point (`BigFloat`):**
  Canonical normalized dyadic numbers $m \cdot 2^e$ ($m \in \mathbb{Z}$ odd or
  $0$, unbounded exponent $e \in \mathbb{Z}$, plus $\pm\infty$ and `NaN`)
  implemented in pure SML '97 directly over Rune's GMP-backed `IntInf`, with
  explicit bit precision $p \ge 1$ and all five IEEE-754 rounding modes
  (`ToNearestEven`, `ToPosInf`, `ToNegInf`, `ToZero`, `AwayFromZero`), Newton
  $O(M(n))$ integer square root, fused multiply-add, exact lossless
  `Rational`/`Real` conversions, and decimal/hexadecimal codecs.
- **Layer 2 -- Rigorous Midpoint-Radius Ball Arithmetic (`Mag`, `RealBall`, `ComplexBall`):**
  Fredrik Johansson's **Arb** midpoint-radius interval representation
  $B(m, r) = [m - r, m + r]$ where the midpoint $m$ is a `BigFloat.t` and the
  radius $r$ is a fast $O(1)$ unsigned 30-bit-significand + arbitrary-exponent
  upper bound `Mag.t` (always rounded up), plus rectangular complex balls
  $B_x + i B_y$ (`ComplexBall.t`). Delivers 100% mathematically certified
  enclosures at ~1x floating-point cost (half the work of MPFI endpoint
  intervals), honest three-valued comparisons (`SurelyTrue | SurelyFalse |
  Unknown`), exact branch-cut crossing detection, and a scoped iRRAM-style
  adaptive precision-doubling combinator (`refine`) for iterative CAS loops.
- **Comprehensive Certified Mathematical Library (`RealConst`, `RealElem`, `ComplexElem`, `BallSeries`, `SpecialBall`, `BallLinAlg`, `BallCalc`):**
  - **Cached Constants (`RealConst`):** $\pi$ (Chudnovsky binary splitting),
    $\tau$, $\pi/2$, $e$, $\ln 2$, $\ln 10$, Euler-Mascheroni $\gamma$
    (Brent-McMillan Bessel algorithm with Johansson's rigorous bound),
    Catalan's $G$, Ap\'ery's $\zeta(3)$, golden ratio $\phi$, $\sqrt{2}$,
    $\sqrt{\pi}$, $\ln\pi$, Glaisher-Kinkelin $A$, and Khinchin's constant $K_0$.
  - **Real & Complex Elementary Functions (`RealElem`, `ComplexElem`):** Full
    exponential, logarithmic, power, AGM, trigonometric (including exact-node
    `sinPi`, `cosPi`, `expPiI`, `sinc`, `sincPi`), inverse trigonometric,
    hyperbolic, and inverse hyperbolic suites with exact NIST DLMF / Kahan
    (1987) principal branch cuts and rigorous branch-cut crossing widening.
  - **Truncated Power Series & AD Jets (`BallSeries`):** Real & complex
    truncated power series (`add`, `mul`, `div`, `inv`, `deriv`, `integral`,
    `compose`, `revert`, `sqrt`, `exp`, `ln`, `sinCos`, `atan`, Horner &
    rectangular-splitting polynomial evaluation) powering Euler-Maclaurin
    derivatives, Taylor error bounds, and CAS Taylor/Laurent expansions.
  - **Special Functions (`SpecialBall`):** Exact/ball Bernoulli numbers; Gamma
    family ($\Gamma, 1/\Gamma, \ln\Gamma, \psi, \psi^{(n)}, B, \ln B$,
    Pochhammer, binomial, lower/upper/regularized incomplete $\Gamma$ and $B$);
    error, Fresnel & exponential/trigonometric integrals ($\operatorname{erf}$,
    $\operatorname{erfc}$, $\operatorname{erfi}$, $\operatorname{erfinv}$,
    $\operatorname{erfcinv}$, $S, C, \operatorname{Ei}, E_1, E_n,
    \operatorname{li}, \operatorname{Si}, \operatorname{Ci},
    \operatorname{Shi}, \operatorname{Chi}$); Riemann $\zeta$, Hurwitz
    $\zeta(s, a)$, Dirichlet $\eta$, polylogarithm $\operatorname{Li}_s(z)$,
    Clausen $\operatorname{Cl}_2$; Bessel $J_\nu, Y_\nu, I_\nu, K_\nu$ and Airy
    $\operatorname{Ai}, \operatorname{Bi}, \operatorname{Ai}',
    \operatorname{Bi}'$; classical orthogonal polynomials ($T_n, U_n, P_n, Q_n,
    H_n, L_n, P_n^{(\alpha,\beta)}, C_n^{(\lambda)}$); hypergeometric
    ${}_0F_1, {}_1F_1, {}_2F_1, {}_pF_q$; complete elliptic integrals
    $K, E, \Pi$, Carlson symmetric forms $R_F, R_D, R_J$, Jacobi theta
    $\theta_1 \dots \theta_4$ with modular reduction, **Weierstrass elliptic
    functions** ($\wp, \wp', \zeta, \sigma$, invariants $g_2, g_3, \Delta$);
    and real/complex Lambert $W_k$.
  - **Arbitrary-Precision Linear Algebra & Lattice Reduction (`BallLinAlg`):**
    Certified real & complex dense matrix arithmetic, LU with partial pivoting,
    linear solves, inverse, determinant, characteristic polynomial, Householder
    QR, Cholesky, scaling-and-squaring matrix exponential $\exp(A)$, certified
    eigenvalue enclosures (symmetric Jacobi + complex Schur/Krawczyk), plus
    arbitrary-precision **LLL lattice basis reduction** and **PSLQ integer
    relation detection** for the future CAS.
  - **Certified Calculus & Algebraic Root Lifting (`BallCalc`):** Adaptive
    Gauss-Legendre (Petras / Johansson holomorphic Cauchy bounds) and tanh-sinh
    double-exponential quadrature, certified Euler-Maclaurin infinite
    summation, certified 1D real & complex interval Newton / Krawczyk root
    finding, and exact-polynomial real/complex root isolation & polishing.
- **Layer 3 -- Demand-Driven Exact Computable Reals & Complexes (`RealInf`, `ComplexInf`):**
  Precision-free value types (`type t`, intentionally NOT `eqtype`) combining:
  (1) an **exact `Rational.t` / Gaussian-rational fast-path** (Boehm PLDI 2020
  & Calcium inspired) so integer/rational subexpressions remain exact,
  (2) **precision-cached lazy ball refinement** (`int -> RealBall.t` /
  `ComplexBall.t`, Kone\v{c}n\'y `AERN2` / SageMath `RLF`-over-`RBF` pattern),
  and (3) **first-class CAS lifting constructors** (`fromBallOracle`,
  `fromAdaptive`, `fromPolyRoot`, `fromIntegral`). Ships bounded certified
  comparisons (`compareAt`, `decideCompare`, `decideSign`, `floorAt`) and
  always-terminating decimal/scientific/ball formatters that never hang on
  unseparated zeros (`sin(pi)`, `exp(i*pi) + 1`) or midpoint ties.
- **REPL Integration (`RealInfRepl` + Option R2 `rune-repl --library` / `:load`):**
  Extends `src/repl/` with repeatable `--library NAME` and interactive
  `:load NAME` (resolving transitive `requires` via `LibraryIndex` and
  compiling units with `Translate.printerTarget` active), so loading
  `lib/realinf` in `rune-repl` automatically installs `Compiler.addPrettyPrinter`
  printers for `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and
  `ComplexInf.t` reading the global display refs `RealInf.replDigits`,
  `RealInf.replMaxBits`, `RealInf.replStyle`, and `RealInf.replAscii`
  dynamically, rendering spaced `±` enclosures, parenthesized uncertain complex
  components (`(0 ± 1.9e-64) + (0 ± 1.9e-64)i`), faint radii, and italic `i`
  via a semantic `"syn.imaginary"` palette role in `lib/compiler/util/color.sml`.
- **Explicit Non-Goals (with Clean Future-CAS Handoffs):**
  Exact symbolic zero-equivalence and algebraic/transcendental reduction ideals
  (Johansson's **Calcium** / SymPy symbolic simplification, deciding identities
  such as $\sin^2 x + \cos^2 x - 1 = 0$ or $\sqrt{2}\cdot\sqrt{3} = \sqrt{6}$)
  belong to the future CAS roadmap built atop `lib/realinf`, `lib/rational`,
  and `lib/logic` (`Groebner`). Symbolic differentiation/integration, ODE/PDE
  boundary-value solvers at arbitrary precision, and compilation on non-Rune
  SML '97 host compilers (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) are outside
  scope (`D13`).

Written on 2026-12-10 in the `realinf_roadmap_plan` worktree on top of Logic,
Finance, Calendar, Plot, GMP `IntInf`, and `lib/rational`. All thirteen
architectural decisions (`D1`-`D13`) -- including public exposure of all three
layers, Option R2 REPL library loading with automatic pretty-printing,
Rune-only pure-SML '97 policy, arbitrary-precision linear algebra + LLL/PSLQ,
and Weierstrass elliptic functions -- were reviewed and approved by the owner
on 2026-12-10.

What it rests on:

- **The codebase.** Inspection of [intinf.sml](../../../lib/basis/intinf.sml),
  [sig_int_inf.sml](../../../lib/basis/sig_int_inf.sml),
  [sig_real.sml](../../../lib/basis/sig_real.sml),
  [sig_math.sml](../../../lib/basis/sig_math.sml),
  [compiler_sig.sml](../../../lib/basis/compiler_sig.sml),
  [repl_sig.sml](../../../lib/basis/repl_sig.sml),
  [rational_sig.sml](../../../lib/rational/rational_sig.sml),
  [complex_sig.sml](../../../lib/math/complex_sig.sml),
  [special_sig.sml](../../../lib/math/special_sig.sml),
  [translate.sml](../../../lib/compiler/core/translate.sml),
  [libraryindex.sml](../../../lib/compiler/driver/libraryindex.sml),
  [front.sml](../../../src/repl/front.sml),
  [commands.sml](../../../src/repl/commands.sml),
  [session.sml](../../../src/repl/session.sml),
  [repl.sml](../../../src/repl/repl.sml), [docs/repl.md](../../repl.md),
  [docs/build.md](../../build.md), [docs/doc-comments.md](../../doc-comments.md),
  [Makefile](../../../Makefile), [AGENTS.md](../../../AGENTS.md),
  [tools.sml](../../../tests/runner/tools.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The literature & standards.** NIST Digital Library of Mathematical
  Functions (DLMF); IEEE 754-2019; Kahan (1987) principal complex branch cuts;
  Brent & Zimmermann (2010), *Modern Computer Arithmetic*; Fousse et al. (2007,
  MPFR); Enge et al. (MPC); Revol & Rouillier (2005, MPFI); Johansson (2014
  thesis, 2017 Arb, 2018 rigorous quadrature, 2019 hypergeometric functions,
  2021 Calcium); Boehm et al. (1986) & Boehm (PLDI 2020, Android Calculator
  reals); M\'enissier-Morain (1994) & Filli\^atre (2007, OCaml `Creal`);
  O'Connor (2008, Haskell `exact-real`); Kone\v{c}n\'y (`AERN2`); M\"uller
  (2000, `iRRAM`); Lambov (2006, `RealLib`); Vuillemin (1990) & Edalat / Potts
  (1997) LFT streams; Richardson (1968); Chudnovsky & Chudnovsky (1988);
  Brent & McMillan (1980); Haible & Papanikolaou (1998, binary splitting);
  Paterson & Stockmeyer (1973); Smith (1989); Borwein (1995); Spira (1971);
  Olver (1997); Carlson (1995); Corless et al. (1996, Lambert $W$); Higham
  (2005, 2009, matrix exponential); Rump (1999, 2010, verified linear algebra);
  Lenstra, Lenstra & Lov\'asz (1982, LLL); Ferguson, Bailey & Arno (1999,
  PSLQ); Takahasi & Mori (1974) / Bailey, Jeyabalan & Li (2005, tanh-sinh);
  and Moore (1966) / Krawczyk (1969) interval Newton certification.
- **Seven live host differential reference oracles.** Live host-installed
  **FLINT 3.0.1 / Arb** (`/usr/include/flint/{arb,acb,acb_elliptic,acb_hypgeom,acb_mat,arb_calc}.h`,
  `-lflint`), **PARI/GP 2.15.4** (`/usr/bin/gp -q`), **GNU MPFR 4.2.1**
  (`python3-gmpy2 2.1.5` & `/usr/include/mpfr.h`), **GNU MPC 1.3.1**
  (`python3-gmpy2 2.1.5` & `/usr/include/mpc.h`), **Python 3.12.3 +
  `mpmath 1.2.1`** (`mpmath.mp` + `mpmath.iv`), **Python `SymPy 1.12`**
  (exact symbolic identities, `evalf`, `DomainMatrix.lll`), and **GNU `bc`
  (`/usr/bin/bc -l`) + Python `decimal 1.70` / `fractions`**.

---

## Critical Review of Draft & Literature Survey

The initial draft proposed adding pure-SML '97 `RealInf` and `ComplexInf` types
under `lib/` for a future CAS, with `toString` taking a required precision, a
REPL global controlling printed precision, a sizeable math library, multi-oracle
verification, and examples -- and asked for a critical literature survey and
explicit objections wherever the draft could be improved.

### Exploration of the Six-Paradigm Design Space

Fifty years of research and production CAS engineering divide arbitrary-precision
real and complex arithmetic into six distinct paradigms (plus symbolic exact
fields sitting one layer above them):

| Paradigm | Representative Systems | Error Rigor | Demand-Driven Refinement | Asymptotic Overhead | Strengths | Fatal Failure Mode if Used Alone in a CAS |
|---|---|---|---|---|---|---|
| **1. Fixed-precision floating-point** | **MPFR** (Fousse et al. 2007), **MPC**, **`mpmath.mp`**, Java `BigDecimal` | None (silent rounding/cancellation) | No (fixed at call or global context) | 1x | Fastest raw ops; exact IEEE-754 rounding modes (Ziv's strategy) | Silent catastrophic cancellation (e.g., Rump's polynomial, $e^{\pi\sqrt{163}}$); `val x = pi` freezes precision at creation; global `dps` breaks SML referential transparency |
| **2. Heuristic significance arithmetic** | **Mathematica** (`Precision`/`Accuracy`) | Heuristic linear error tracking only | Partial (drops uncertain digits) | ~1.2x | Convenient interactive feel | **Unsound:** Johansson (2017) and Fateman show nonlinear cancellation and wrapped dependencies can report false digits as accurate or collapse valid precision |
| **3. Endpoint interval arithmetic** | **MPFI** (Revol & Rouillier 2005), **`mpmath.iv`**, Moore (1966) | **Rigorous** | No (fixed per call) | 2x real / 4x complex | Proven enclosures $[a, b]$ with directed rounding | Doubles high-precision mantissa work in $\mathbb{R}$ and quadruples it in $\mathbb{C}$; cannot refine an already-too-wide interval |
| **4. Midpoint-radius ball arithmetic** | **Arb / FLINT 3** (Johansson 2017), **SageMath `RBF`/`CBF`**, **Nemo/Oscar** | **Rigorous** | Explicit `prec` per op | **~1x** ($O(1)$ 30-bit radius) | Matches MPFR speed with full mathematical proof of enclosure; ideal for special functions, matrices, quadrature, root certification | Requires caller to supply `prec` and manage precision-doubling loops when building high-level precision-free values |
| **5. Lazy computable reals (DAG / Cauchy / streams)** | **Boehm `CR`** (1986, PLDI 2020 Android Calc), **Filli\^atre `Creal`** (OCaml), **O'Connor `exact-real`**, **Kone\v{c}n\'y `AERN2`** (Haskell), **SageMath `RLF`/`CLF`**, **Vuillemin / Edalat** LFT streams | **Rigorous** | **Yes** (arbitrary accuracy on demand) | Fast on shallow trees; **exponential DAG/memory blowup** on deep loops (and quadratic/slow for bit-streams) | True precision-free value semantics (`toString (p, x)` always works for any `p`); matches `IntInf` ergonomics | Naive DAGs explode on Newton iteration, matrix inversion, quadrature, or 100-step loops; ad-hoc per-node error formulas are fragile for complex special functions; `=` / `<` / `toString` hang on unseparated zeros |
| **6. Re-executing Real-RAM** | **M\"uller `iRRAM`** (2000), **Lambov `RealLib`** (2006) | **Rigorous** | Yes (restarts whole block at $2p$) | ~1x (no DAG) | Imperative-speed loops without DAG accumulation | Global block-restart model clashes catastrophically with SML I/O, mutable refs, exceptions, and first-class REPL values unless scoped to a pure combinator |

*(Above these six numerical paradigms sits **exact symbolic/algebraic-transcendental field arithmetic** such as Johansson's **Calcium** (2021), which represents numbers in formal extension fields $\mathbb{Q}(a_1,\dots,a_n)$ modulo polynomial reduction ideals while calling Arb ball arithmetic underneath for numerical certification and fast non-zero proofs. Calcium-style reduction belongs naturally in Rune's future CAS layer combining `lib/realinf`, `lib/rational`, and `lib/logic`'s `Groebner`.)*

### Five Critical Objections to a Naive Single-Type Realization (and Adopted Resolutions)

1. **Objection 1 (Single type vs. 3-layer stack):**
   A single lazy `RealInf`/`ComplexInf` type fails iterative CAS workloads
   (Newton/Halley polishing, LU/QR/Cholesky/eigenvalues, quadrature, power
   series) due to DAG accumulation, while a single fixed-precision float fails
   value semantics and cancellation safety.
   - **Resolution (`D1`, `D2`, `D3`):** Expose all three cleanly layered
     abstractions in one library `lib/realinf`: **Layer 1 `BigFloat`**
     (explicit-precision dyadic floats with 5 rounding modes), **Layer 2
     `Mag` / `RealBall` / `ComplexBall`** (Arb-style ball arithmetic where all
     elementary, special, series, linear-algebra, and calculus algorithms live
     once with certified bounds, plus a scoped iRRAM-style `refine` combinator),
     and **Layer 3 `RealInf` / `ComplexInf`** (demand-driven lazy ball reals
     with an exact `Rational.t` / Gaussian-rational fast-path and CAS lifting
     constructors).
2. **Objection 2 (Undecidability of `=`, `<`, `sign`, `floor`, and naive `toString`):**
   By Richardson's theorem (1968) and computable analysis, exact zero testing,
   ordering, discontinuous rounding, and 0.5-ULP decimal formatting at midpoint
   ties are undecidable for general computable reals (e.g., `sin(pi)`,
   `exp(i*pi) + 1`, `sqrt(2)^2 - 2`). Naive `toString` requesting significant
   digits or exact equality will hang the REPL forever!
   - **Resolution (`D4`):** `RealInf.t` and `ComplexInf.t` are abstract
     `type t` (NOT `eqtype`). Balls expose three-valued certified comparisons
     (`SurelyTrue | SurelyFalse | Unknown`). `RealInf`/`ComplexInf` expose
     explicitly budgeted comparisons (`compareAt`, `decideCompare {maxBits}`,
     `decideSign {maxBits}`) and always-terminating formatters (`toBallString`,
     `toDecimalFixed`, `toDecimalSci`, `toStringAt`) that gracefully emit a
     certified ball enclosure (e.g., `[0 +/- 1.4e-64]`) if a zero or midpoint
     tie cannot be separated within `maxBits`.
3. **Objection 3 (Global precision scope & Rune's actual REPL printer mechanics):**
   Using a mutable global precision to drive *arithmetic* (as in `mpmath.mp.dps`
   or Python `decimal`) destroys referential transparency in SML and causes
   subtle precision-contamination bugs in CAS code. Furthermore, in Rune today
   `Compiler.addPrettyPrinter` is compiled to a no-op in batch `rune --library`
   builds (`!Translate.printerTarget = NONE`), and `rune-repl` currently
   preloads only `lib/basis` with no `--library` or `:load` command.
   - **Resolution (`D5`):** Mutable globals (`RealInf.replDigits`,
     `RealInf.replMaxBits`, `RealInf.replStyle`) govern **display only**, never
     arithmetic (paralleling `Compiler.printDepth` / `printLength`). And via
     **Option R2**, `src/repl/` gains general `--library NAME` and `:load NAME`
     over `LibraryIndex`, compiling library units with `Translate.printerTarget`
     active so `RealInfRepl`'s `Compiler.addPrettyPrinter` registrations fire
     automatically upon `:load realinf` or `rune-repl --library realinf`.
4. **Objection 4 (Pure SML '97 performance without C FFI):**
   Signed-digit / LFT streams are orders of magnitude slower than GMP-backed
   multi-precision arithmetic, while naive $O(p^2)$ Taylor loops stall past
   500 digits. Because Rune's `IntInf` ([gmp.md](../gmp.md)) already delegates
   large `+`, `-`, `*`, `div`/`quot`, shifts, `pow`, and decimal conversion to
   GMP 6.3.0 on `bin/runevm` (with a 30-bit-limb SML fallback), pure SML '97
   code over `IntInf` inherits asymptotically fast big-integer multiplication
   with zero `_prim`.
   - **Resolution (`D6`):** Pair `IntInf` with asymptotically strong algorithms:
     $O(M(n))$ Newton `isqrt`, $O(M(n)\log n)$ Chudnovsky & general binary
     splitting, Paterson-Stockmeyer / Smith rectangular splitting for moderate
     precision, Brent-McMillan $\gamma$, quadratic AGM for high-precision $\ln$
     and elliptic integrals, Stirling + Euler-Maclaurin with rigorous
     remainder bounds, and explicit DoS resource budgets proved inside a 16 MiB
     capped heap (`D11`).
5. **Objection 5 (Exact symbolic zero-equivalence boundary):**
   Deciding general identities like $\ln(e^2) - 2 = 0$ or
   $\wp(2z) = \dots$ symbolically requires a symbolic term / reduction-ideal
   engine, not pure numerical analysis.
   - **Resolution (`D10`):** Keep `lib/realinf` focused on exact rationals,
     certified numerical enclosures, algebraic root lifting, and PSLQ/LLL
     numerical relation discovery; hand off symbolic zero-equivalence to the
     future CAS layer built over `lib/realinf` + `lib/rational` + `lib/logic`.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/realinf.md`, `D1`-`D13`, literature survey, Option R2 REPL spec, all 14 compiler- and `runedoc`-verified SML '97 signatures) | `lib/rational`, GMP `IntInf`, Logic | done 2026-12-10 |
| M1 | `Mag` & `BigFloat`: `lib/realinf/{library.build,README.md}`, all 14 verbatim `*_sig.sml` headers, $O(1)$ upward/lower-rounded `Mag`, canonical dyadic `BigFloat` with all 5 IEEE-754 rounding modes, Newton `isqrt`, `fma`, exact `Rational`/`Real`/decimal codecs | M0 | done 2026-12-10 |
| M2 | `RealBall` & `ComplexBall`: Arb midpoint-radius real & rectangular complex balls, `tri` three-valued certified comparisons, rigorous arithmetic (`sqrt`, `cbrt`, `rootN`, `powInt`, `hypot`, `abs`, `arg`, `polar`), certified decimal/interval parsing & formatting, and scoped `refine` combinator | M1 | done 2026-12-10 |
| M3 | `RealConst`: precision-cached certified constants (`pi` via Chudnovsky binary splitting, `tau`, `halfPi`, `e`, `ln2`, `ln10`, `eulerGamma` via Brent-McMillan + Johansson bound, `catalan`, `apery`, `goldenRatio`, `sqrt2`, `sqrtPi`, `lnPi`, `glaisher`, `khinchin`) | M2 | done 2026-12-10 |
| M4 | `RealElem`: rigorous real elementary functions on `RealBall` (`exp`/`expm1`/`exp2`/`exp10`, `ln`/`log1p`/`log2`/`log10`/`logBase`, `pow`, `agm`, `sin`/`cos`/`sinCos`/`tan`/`cot`/`sec`/`csc`, `sinPi`/`cosPi`/`sinCosPi`/`tanPi`/`sinc`/`sincPi`, inverse trig & hyperbolic suites) with binary/rectangular splitting | M3 | done 2026-12-10 |
| M5 | `ComplexElem`: rigorous complex elementary functions on `ComplexBall` with exact NIST DLMF / Kahan branch cuts, branch-cut crossing widening, `expPiI`, complex `agm`, and full complex trig/hyp/inverse suites | M4 | done 2026-12-10 |
| M6 | `BallSeries`: truncated power series (AD jets) and dense polynomials over `RealBall` & `ComplexBall` (`add`, `mul`, `div`, `inv`, `deriv`, `integral`, `compose`, `revert`, `sqrt`, `exp`, `ln`, `sinCos`, `atan`, Horner/rectangular eval) | M5 | done 2026-12-10 |
| M7 | `SpecialBall` Part 1: exact/ball `bernoulli`, Gamma family (`gamma`, `rgamma`, `lgamma`, `digamma`, `polygamma`, `beta`, `lbeta`, `factorial`, `risingFactorial`, `binomial`, incomplete `lowerGamma`/`upperGamma`/`regGammaP`/`regGammaQ`/`regBetaI`), plus `erf`/`erfc`/`erfi`/`erfinv`/`erfcinv`, Fresnel `S`/`C`, and `Ei`/`E1`/`En`/`Li`/`Si`/`Ci`/`Shi`/`Chi` | M6 | done 2026-12-10 |
| M8 | `SpecialBall` Part 2: real & complex Riemann `zeta`, `hurwitzZeta`, `dirichletEta`, `polylog`, `clausen`, Bessel `J`/`Y`/`I`/`K`, and Airy `Ai`/`Bi`/`Ai'`/`Bi'` (ascending series + rigorous Hankel/Euler-Maclaurin remainders) | M7 | done 2026-12-10 |
| M9 | `SpecialBall` Part 3: classical orthogonal polynomials (`T`, `U`, `P`, `Q`, `H`, `L`, Jacobi, Gegenbauer), hypergeometric `${}_0F_1`/`{}_1F_1`/`{}_2F_1`/`{}_pF_q`, elliptic `K`/`E`/`Pi` & Carlson `RF`/`RD`/`RJ`, Jacobi theta $\theta_1\dots\theta_4$, **Weierstrass** $\wp, \wp', \zeta, \sigma, g_2, g_3, \Delta$, and real/complex Lambert $W_k$ | M8 | done 2026-12-10 |
| M10 | `BallLinAlg`: certified real & complex arbitrary-precision dense matrices (`add`, `mul`, `pow`, partial-pivot `lu`, `solve`, `inv`, `det`, `trace`, `charPoly`, Householder `qr`, `cholesky`, scaling-and-squaring `expMat`, certified eigenvalues) + arbitrary-precision **LLL** lattice reduction & **PSLQ** integer-relation detection | M5, M6 | done 2026-12-10 |
| M11 | `BallCalc`: certified adaptive Gauss-Legendre (Cauchy holomorphic bounds) & tanh-sinh quadrature, certified Euler-Maclaurin summation, 1D real & complex interval Newton / Krawczyk root finding, and exact-polynomial real/complex root isolation & polishing | M6, M9 | done 2026-12-10 |
| M12 | `RealInf` & `ComplexInf`: demand-driven exact computable reals & complexes with exact `Rational` / Gaussian-rational fast-path, precision-cached lazy ball DAG, CAS lifting constructors (`fromBallOracle`, `fromAdaptive`, `fromPolyRoot`, `fromIntegral`), full elementary + special math API, budgeted comparisons, and always-terminating formatters | M9, M11 | done 2026-12-10 |
| M13 | `RealInfRepl` & Option R2 `rune-repl` Integration: `RealInfRepl` (`replDigits`/`replMaxBits`/`replStyle` + `Compiler.pretty` printers + automatic `Compiler.addPrettyPrinter`), plus `--library NAME` and `:load NAME` in `src/repl/` (`front.sml`, `session.sml`, `commands.sml`, `complete.sml`, `repl.sml`), `docs/repl.md`, and `tests/repl/` live transcript tests | M12 | done 2026-12-10 |
| M14 | External 7-oracle differential conformance runner `bin/rune-external realinfconf` (`tests/runner/realinfconf.sml` vs live **FLINT 3.0.1 / Arb**, **PARI/GP 2.15.4**, **GNU MPFR 4.2.1** & **GNU MPC 1.3.1** via `gmpy2 2.1.5` / C headers, **Python `mpmath 1.2.1`** `mp` + `iv`, **SymPy 1.12**, and **GNU `bc` / Python `decimal`**), plus `props.sml` and `security.sml` | M10, M12 | done 2026-12-10 |
| M15 | Three standalone Rune-only examples (`examples/realinf/*`, `gate = RuneOnly`), `-O2 --count --bench` suite (`tests/lib/realinf/bench.sml`), and 16 MiB fixed-heap bomb-resistance proof (`tests/runner/realinf-bomb-bound.sml` -> `realinf/@bomb-bound`) | M10, M12, M13 | done 2026-12-10 |
| M16 | Full `runedoc` pages (`docs/lib/realinf/`, refreshed `docs/lib/README.md`), `Makefile`/`tools.sml`/`AGENTS.md` wiring, `make check-docs-generated`, `--tier test-lib`, `test-repl`, `cross/@examples`, `scenarios/install/rbc`, `docs-consistency`, and `## Outcome` | M13, M14, M15 | done 2026-12-10 |

Parallelism in the DAG:

- Once `M1` seals `Mag`, `BigFloat`, and all 14 `*_sig.sml` headers and `M2` completes `RealBall`/`ComplexBall`, the special-function chain (`M3 -> M4 -> M5 -> M6 -> M7 -> M8 -> M9`) drives the mathematical core.
- As soon as `M6` (`BallSeries`) finishes, **`M10` (`BallLinAlg` + LLL + PSLQ)** executes completely in parallel with **`M7 -> M8 -> M9 -> M11`** (`SpecialBall` + `BallCalc`).
- Once `M12` completes `RealInf` & `ComplexInf`, **`M13` (`RealInfRepl` + Option R2 `rune-repl`)**, **`M14` (`realinfconf` + `props` + `security`)**, and **`M15` (`examples/realinf/*` + `bench` + 16 MiB `realinf-bomb-bound`)** execute largely in parallel prior to `M16` final integration.

---

## Architectural Decisions (D1-D13)

```mermaid
flowchart BT
  rat["lib/rational (existing, untouched)"]
  mag["Mag (MAG)"]
  bf["BigFloat (BIG_FLOAT)"]
  rb["RealBall (REAL_BALL)"]
  cb["ComplexBall (COMPLEX_BALL)"]
  rc["RealConst (REAL_CONST)"]
  re["RealElem (REAL_ELEM)"]
  ce["ComplexElem (COMPLEX_ELEM)"]
  ser["BallSeries (BALL_SERIES)"]
  sp["SpecialBall (SPECIAL_BALL)"]
  la["BallLinAlg (BALL_LINALG)"]
  calc["BallCalc (BALL_CALC)"]
  ri["RealInf (REAL_INF)"]
  ci["ComplexInf (COMPLEX_INF)"]
  rrepl["RealInfRepl (REAL_INF_REPL)"]
  repl["src/repl (--library / :load)"]
  ex["examples/realinf (3 RuneOnly apps)"]

  rat --> bf
  mag --> rb
  bf --> rb
  rb --> cb
  rb --> rc
  rc --> re
  cb --> ce
  re --> ce
  cb --> ser
  ce --> ser
  ser --> sp
  ce --> sp
  ser --> la
  ce --> la
  sp --> calc
  ser --> calc
  rat --> ri
  sp --> ri
  calc --> ri
  ri --> ci
  sp --> ci
  calc --> ci
  ci --> rrepl
  rrepl -.-> repl
  la --> ex
  rrepl --> ex
```

### `D1` -- Three Publicly Exposed, Strictly Acyclic Numeric Layers

`lib/realinf` exposes all three layers publicly inside a single acyclic library:

1. **Layer 1 (`BigFloat`):** Explicit-precision dyadic floating-point with all
   five IEEE-754 rounding modes. Serves as `RealBall`'s exact midpoint type,
   powers unverified high-speed heuristic phases (initial Aberth-Ehrlich roots,
   fast LLL/PSLQ Gram-Schmidt, plotting), and enables bit-for-bit differential
   verification against GNU MPFR 4.2.1.
2. **Layer 2 (`Mag`, `RealBall`, `ComplexBall` + `RealConst`, `RealElem`,
   `ComplexElem`, `BallSeries`, `SpecialBall`, `BallLinAlg`, `BallCalc`):**
   Rigorous midpoint-radius ball arithmetic modeled on Fredrik Johansson's Arb.
   Every elementary, special, series, linear-algebra, and calculus algorithm is
   implemented here once with mathematically certified error bounds. Iterative
   CAS algorithms execute directly in Layer 2 (inside explicit or
   `RealBall.refine` precision-doubling loops) without DAG accumulation.
3. **Layer 3 (`RealInf`, `ComplexInf` + `RealInfRepl`):** Precision-free,
   demand-driven computable real and complex values combining an exact
   `Rational.t` / Gaussian-rational fast-path, precision-cached lazy ball
   evaluation, and CAS lifting constructors (`fromBallOracle`, `fromAdaptive`,
   `fromPolyRoot`, `fromIntegral`).

### `D2` -- Arb Midpoint-Radius Representation (`Mag`, `BigFloat`, `RealBall`, `ComplexBall`)

- **`Mag.t`:** Unsigned non-negative error bound: `Zero | PosInf | Fin {man : int, exp : IntInf.int}`
  with normalized 30-bit mantissa $2^{29} \le \text{man} < 2^{30}$ (always an
  immediate Rune 63-bit `int`, so products `man1 * man2` fit without overflow
  in 60 bits!) and unbounded `IntInf.int` exponent. Every `Mag` upper-bound op
  runs in $O(1)$ allocations and rounds strictly upward; paired `*Lower` helpers
  round strictly downward for denominator lower bounds and separation proofs.
- **`BigFloat.t`:** Canonical normalized dyadic float: `Zero | PosInf | NegInf
  | Nan | Fin {man : IntInf.int, exp : IntInf.int}` where nonzero `man` is odd
  (trailing binary zeros stripped into `exp`). Every finite dyadic rational has
  a unique representation, making exact comparison, `toRational`, and exact
  rounding unambiguous across precisions.
- **`RealBall.t`:** `{mid : BigFloat.t, rad : Mag.t}` denoting
  $\{x \in \mathbb{R} : |x - m| \le r\}$ when finite, exact when $r = 0$, and
  indeterminate (`[NaN +/- inf]`) on domain violations, poles, or non-finite
  uncertainty.
- **`ComplexBall.t`:** Rectangular Cartesian ball `{re : RealBall.t, im : RealBall.t}`
  denoting $\{x + iy : x \in \text{re},\; y \in \text{im}\}$, matching Arb's
  `acb_t` (avoiding circular-ball projection overhead on addition/subtraction
  while offering tight modulus/argument bounds via `abs`, `absSq`, `arg`).

### `D3` -- Demand-Driven `RealInf` & `ComplexInf` with Exact Rational Fast-Path & CAS Lifting

Each `RealInf.t` value is internally one of:

- `ExactRat of Rational.t` -- stays closed under `+`, `-`, `*`, `/`, `~`, `abs`,
  `inv`, `powInt`, `min`, `max`, exact comparisons, exact `floor`/`ceil`, and
  exact zero recognition (Boehm PLDI 2020 & Calcium fast-path);
- `LazyBall of {cache : (int * RealBall.t) ref, eval : int -> RealBall.t, depth : int}`
  -- evaluates an operation graph (or lifted CAS oracle) at working precision
  `p` bits, caches the sharpest certified ball computed so far, and doubles
  working precision adaptively (`64 -> 128 -> 256 -> ...`) up to a budget until
  the requested output accuracy is certified.

`ComplexInf.t` mirrors this with `ExactGaussRat of Rational.t * Rational.t` and
`LazyComplex of {cache : (int * ComplexBall.t) ref, eval : int -> ComplexBall.t, depth : int}`.
First-class lifting constructors (`fromBallOracle`, `fromAdaptive`,
`fromPolyRoot`, `fromIntegral`) let the future CAS run iterative algorithms
cleanly in Layer 2 and expose the resulting algebraic root, integral, or limit
as an ordinary immutable `RealInf.t` / `ComplexInf.t` value.

### `D4` -- Non-`eqtype`, Three-Valued Ball Predicates & Always-Terminating Formatters

By Richardson's theorem and computable analysis, exact equality, ordering,
`sign`, `floor`, and correctly-rounded decimal formatting at midpoint ties are
undecidable on computable reals. Therefore:

- `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t`
  are all abstract `type t` (**NOT** `eqtype`).
- `RealBall` exposes `datatype tri = SurelyTrue | SurelyFalse | Unknown` for
  `lt`, `le`, `gt`, `ge`, `eq`, `ne` (plus convenience boolean provability
  predicates `provablyLt`, `provablyNe`, etc. matching Arb's `arb_lt`/`arb_ne`
  semantics where `true` is a mathematical proof).
- `RealInf` / `ComplexInf` expose explicitly budgeted comparisons (`compareAt`,
  `decideCompare {maxBits}`, `signAt`, `decideSign {maxBits}`, `apartAt`,
  `floorAt`, `ceilAt`, `truncAt`, `roundAt`) returning `'a option` (`NONE` when
  unseparated at `maxBits`) rather than looping forever.
- Formatting never hangs:
  - `toBallString {prec, digits}` evaluates at fixed bit precision `prec` and
    formats ASCII `[m +/- r]` (always terminates, exact mathematical enclosure
    suitable for logs and programmatic interchange).
  - `toDecimalFixed {digits, maxBits}`, `toDecimalSci {sigDigits, maxBits}`,
    and `toStringAt (digits, x)` refine adaptively up to `maxBits`; when the
    certified ball lies strictly within a single rounded decimal bucket (or
    `<= 0.5` ULP with proven separation from the half-ULP tie), they return the
    exact decimal string; if unseparated at `maxBits` (e.g., `sin(pi)` or a
    half-ULP tie), they return the certified ball string `[0 +/- 1.4e-64]` or
    `[2.0000000000 +/- 1.2e-60]` rather than hanging or lying.
  - REPL pretty-printing (`RealInf.pretty`, `ComplexInf.pretty`, `RealBall.pretty`,
    `ComplexBall.pretty`) uses spaced `±` notation (`0 ± 1.4e-64`, and
    parenthesized `(0 ± 1.9e-64) + (0 ± 1.9e-64)i` in complex sums to avoid
    juxtaposition precedence ambiguity) with faint error radii and italic `i`
    via Rune's palette roles (`D5`), plus an optional ASCII mode (`replAscii`).

### `D5` -- Option R2 REPL Integration: `rune-repl --library` / `:load`, Palette Roles & Display-Only Globals

Mutable globals in `RealInf` (`replDigits : int ref`, default `20`;
`replMaxBits : int ref`, default `1024`; `replStyle : repl_style ref`, default
`StyleAuto`; `replAscii : bool ref`, default `false`) govern **REPL/default
string display only** and NEVER influence arithmetic precision (paralleling
`Compiler.printDepth`, `Compiler.printLength`, and `Compiler.lineLength` in
[compiler_sig.sml](../../../lib/basis/compiler_sig.sml)).

To make `RealInf` and `ComplexInf` pretty-print **automatically** in `rune-repl`
without requiring manual `use` scripts (Option R2):

1. `src/repl/front.sml` adds repeatable `--library NAME` (and `--lib DIR`
   override where needed) to `rune-repl`.
2. `src/repl/session.sml` adds `loadLibrary : string -> unit`, which queries
   `LibraryIndex.libraries (lib, [name])` for the topological `requires`
   closure, skips already-loaded libraries (`loadedLibraries : string list ref`,
   reset on `:reload!`), compiles each library file through `ReplSession.compile`
   with `Translate.printerTarget = SOME RuneShow.addPrinterAt` active (caching
   compiled REPL units via `UnitCache` keyed distinctly from batch units), and
   exposes the library's `exports` and fixities in `!ReplSession.env`.
3. `src/repl/commands.sml` and `src/repl/complete.sml` add `:load NAME` with
   tab completion over `lib/` library directories; `Repl.command ":load realinf"`
   works automatically with zero changes to `lib/basis/repl_sig.sml`.
4. `lib/compiler/util/color.sml` adds a semantic `"syn.imaginary"` role styled
   with SGR `3` (italic) across `auto`/`dark`/`light`/`wide` (automatically
   rendering as ANSI italic on color terminals, CSS `font-style: italic` in
   Jupyter, and plain ASCII `i` under `--color=never`, `--basic`, `NO_COLOR`,
   and pipes -- never raw ANSI escapes and never Unicode `U+1D456`).
5. Inside `lib/realinf/real_inf_repl.sml` (`annotate "demand"`, placed after
   `real_inf.sml` and `complex_inf.sml`), `structure RealInfRepl` registers
   `Compiler.addPrettyPrinter` callbacks for `BigFloat.t`, `RealBall.t`,
   `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t` reading `!RealInf.replDigits`,
   `!RealInf.replMaxBits`, `!RealInf.replStyle`, and `!RealInf.replAscii` at
   print time. Midpoints use `"syn.number"`, error tails `± r` use `"faint"`,
   `i` uses `"syn.imaginary"`, and UTF-8 `±` (`"\194\177"` in 7-bit ASCII
   source) is emitted via `Compiler.PrettyStringWithWidth ("\194\177", 1)` so
   both `ReplFront` and `Compiler.prettyPrint` compute exact 1-column width.
   In batch `rune --library realinf`, `real_inf_repl.sml` is demand-loaded only
   if referenced and `Compiler.addPrettyPrinter` compiles away to `()`; in
   `rune-repl --library realinf` or `:load realinf`, all five printers register
   automatically!

### `D6` -- Asymptotically Fast Pure-SML Algorithms Over GMP-Backed `IntInf`

Because Rune's `IntInf` ([gmp.md](../gmp.md)) uses GMP 6.3.0 on `bin/runevm`
(with a 30-bit-limb SML fallback) for `+`, `-`, `*`, `div`/`quot`, shifts,
`pow`, and decimal string conversion, pure SML '97 code over `IntInf` achieves
subquadratic big-integer performance with zero C FFI. `lib/realinf` exploits
this systematically:

- **Integer square root (`isqrt`):** Newton iteration over GMP `IntInf.quot`
  and `IntInf.~>>` ($O(M(n))$).
- **Binary splitting ($O(M(n)\log n)$ / $O(M(n)\log^2 n)$):** Chudnovsky $\pi$,
  $e$, $\ln 2$, Catalan $G$, Ap\'ery $\zeta(3)$, and high-precision hypergeometric
  / Taylor series (`exp`, `sin`/`cos`, `atan`, `erf`, `besselJ`).
- **Paterson-Stockmeyer / Smith rectangular splitting:** Minimizes full-precision
  ball multiplications to $O(\sqrt{N})$ at moderate precision (64--4096 bits).
- **AGM (quadratic convergence):** High-precision $\ln x$ (Sasaki-Kanada /
  Brent AGM above crossover $p \ge 4096$ bits) and complete elliptic integrals
  $K(m), E(m)$ across all precisions.
- **Brent-McMillan algorithm with Johansson's explicit remainder bound:**
  Arbitrary-precision Euler-Mascheroni constant $\gamma$.

### `D7` -- Exact NIST DLMF / Kahan (1987) Complex Branch Cuts & Crossing Detection

Every multi-valued complex function (`sqrt`, `ln`, `pow`, `arg`, `asin`,
`acos`, `atan`, `acot`, `asinh`, `acosh`, `atanh`, `lgamma`, `polylog`,
`hypergeom2F1`, `lambertW`, `ellipticK`) follows the **NIST DLMF / Kahan
(1987) / Arb** principal branch-cut conventions strictly. Whenever a
`ComplexBall.t` intersects a branch cut (e.g., $\ln(z)$ on a ball containing
points with $\operatorname{Re}(z) \le 0$ and $0 \in \operatorname{Im}(z)$) or
encloses a pole/branch point, the resulting ball rigorously widens to enclose
all values across the cut (or returns `indeterminate` if enclosing a pole/branch
point), NEVER silently returning a single-sided evaluation that excludes valid
points in the input ball. Exact-axis helpers (`sinPi`, `cosPi`, `expPiI`,
`sincPi`) eliminate rounding noise at integer and half-integer multiples of
$\pi$.

### `D8` -- Truncated Power Series (`BallSeries`), Linear Algebra (`BallLinAlg`) & Certified Calculus (`BallCalc`)

A modern CAS requires three certified computational engines on top of scalar
ball arithmetic:

1. **`BallSeries`:** Truncated real and complex power series up to order $N$,
   supporting exact arithmetic, derivatives/integrals, composition, reversion,
   and elementary series lifts (`exp`, `ln`, `sqrt`, `sinCos`, `atan`). Used
   internally for Euler-Maclaurin derivatives and Taylor truncation bounds, and
   publicly for CAS Taylor/Laurent expansions.
2. **`BallLinAlg`:** Arbitrary-precision certified dense real and complex
   matrices (LU, linear solve, inverse, determinant, characteristic polynomial,
   QR, Cholesky, scaling-and-squaring matrix exponential $\exp(A)$, certified
   eigenvalues via symmetric Jacobi + Gershgorin/Krawczyk & complex
   Schur/Bauer-Fike) plus **arbitrary-precision LLL lattice basis reduction**
   and **PSLQ integer-relation detection** (key CAS algorithms for discovering
   minimal polynomials and symbolic constant identities!).
3. **`BallCalc`:** Certified adaptive Gauss-Legendre (using holomorphic Cauchy
   integral bounds on Bernstein ellipses, Petras 2002 / Johansson 2018) and
   tanh-sinh double-exponential quadrature, certified Euler-Maclaurin infinite
   summation, 1D real & complex interval Newton / Krawczyk root certification,
   and exact-polynomial real/complex root isolation & polishing (`fromPolyRoot`).

### `D9` -- Complete Elliptic, Jacobi Theta & Weierstrass Elliptic Functions

Beyond standard elementary and hypergeometric functions, `SpecialBall` (and
`RealInf`/`ComplexInf`) implements the full elliptic-function hierarchy needed
by a CAS and number-theory toolkit:

- Complete elliptic integrals $K(m)$, $E(m)$, $\Pi(n, m)$ via AGM / Carlson
  symmetric integrals $R_F, R_D, R_J$ (Carlson 1995),
- All four Jacobi theta functions $\theta_1(z, \tau), \theta_2(z, \tau),
  \theta_3(z, \tau), \theta_4(z, \tau)$ with $SL(2, \mathbb{Z})$ modular
  reduction of $\tau \in \mathbb{H}$ into the fundamental domain
  $|\operatorname{Re}(\tau)| \le \frac{1}{2}$, $|\tau| \ge 1$ so $q = e^{i\pi\tau}$
  satisfies $|q| \le e^{-\pi\sqrt{3}/2} \approx 0.0658$ for rapid $O(\sqrt{p})$
  theta-series convergence,
- **Weierstrass elliptic functions** directly over $\theta_1\dots\theta_4$:
  lattice invariants $(g_2(\tau), g_3(\tau), \Delta(\tau))$, Weierstrass
  $\wp(z, \tau)$, derivative $\wp'(z, \tau)$, Weierstrass $\zeta(z, \tau)$,
  and Weierstrass $\sigma(z, \tau)$ (plus period-lattice reduction of $z$ into
  the fundamental parallelogram $[0, 1) + [0, 1)\tau$ and verification via the
  cubic ODE $(\wp')^2 = 4\wp^3 - g_2\wp - g_3$).

### `D10` -- Explicit Non-Goals & Future-CAS Boundary

`lib/realinf` stays strictly focused on certified numerical and demand-driven
exact real/complex arithmetic. The following belong cleanly to future roadmaps:

- **Calcium-style symbolic zero-equivalence & extension fields**
  ($\mathbb{Q}(\pi, e, \sqrt{2}, \dots) / I$): built in the future CAS over
  `lib/realinf` (`RealBall`/`ComplexBall` fast non-zero tests + `PSLQ`) +
  `lib/rational` + `lib/logic` (`Groebner`),
- **Symbolic differentiation, symbolic integration (Risch), and algebraic
  simplification:** future CAS roadmap,
- **Arbitrary-precision ODE/PDE solvers & multi-dimensional quadrature:** future
  scientific-computing roadmap built on `BallSeries` and `BallCalc`.

### `D11` -- Zero-Graphics, Zero-`_prim` Pure-SML Library (`requires rational end`)

`lib/realinf` declares `requires rational end` and nothing else -- zero
graphics, zero plotting, zero `_prim`, zero C FFI, zero top-level `open`, 100%
7-bit ASCII exported identifiers and source files. Plotting and rendering live
exclusively in optional `--out DIR` modes of `examples/realinf/`.

### `D12` -- Resource Budgets & 16 MiB Capped-Heap DoS Invariants

Every precision, exponent, series, matrix, quadrature, and DAG operation
enforces explicit configurable caps (checked *before* allocating huge `IntInf`
magnitudes so Rune's `--intinf-max-bits` limit is never tripped unexpectedly):

- Default `maxPrecBits = 1048576` ($10^6$ bits, ~315,000 decimal digits;
  configurable per call or budget),
- Default `maxExpBits = 1000000000` (rejects `exp(10^100)` or `"1e999999999999"`
  cleanly as overflow/indeterminate without building huge powers of 10 or 2),
- Default `maxDagDepth = 4096` and DAG sharing memoization so iterated squaring
  or `x + x` trees evaluate in linear DAG size,
- Explicit `maxSeriesTerms`, `maxQuadDepth`, `maxEvals`, `maxIters`, and
  `maxMatrixDim` guards proved inside `--heap-size 16777216 --heap-limit 16777216`
  by `tests/runner/realinf-bomb-bound.sml` (`realinf/@bomb-bound`).

### `D13` -- Rune-Only Policy, 7-Oracle `realinfconf` & Three `examples/realinf/` Apps

Following `D9` of [plot.md](plot.md) and [calendar.md](calendar.md), `D11` of
[finance.md](finance.md) and [logic.md](logic.md), and `D17` of
[prolog.md](../language/prolog.md) (which makes `lib/rational` Rune-only),
`lib/realinf` and `examples/realinf/*` are built and tested exclusively by Rune
(`make test-lib`), while `tests/runner/libhosts.sml` and `make check-cross`
leave them out. Note that `src/repl/` changes for Option R2 (`--library` /
`:load`) remain fully host-portable across all seven compiler builds so
`make boot` and `make check-reproducible` stay 100% identical byte for byte!
Numerical accuracy is verified via `bin/rune-external realinfconf` against
seven independent live host oracles: **FLINT 3.0.1 / Arb**, **PARI/GP 2.15.4**,
**GNU MPFR 4.2.1**, **GNU MPC 1.3.1** (via `python3-gmpy2 2.1.5` and C
headers), **Python `mpmath 1.2.1`** (`mp` + `iv`), **SymPy 1.12**, and **GNU
`bc` / Python `decimal`**.

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Fast Error-Radius Arithmetic (`Mag`)

A finite positive `Mag.t` stores $(m, e)$ with integer $m \in [2^{29}, 2^{30}-1]$
and $e \in \mathbb{Z}$, representing $m \cdot 2^{e - 30} \in [2^{e-1}, 2^e)$.

- **Invariant:** Every upper-bound operation $f^\uparrow$ satisfies
  $f^\uparrow(\bar{x}) \ge f(\bar{x})$ for all exact inputs, and every
  lower-bound operation $f^\downarrow$ satisfies $0 \le f^\downarrow(\bar{x})
  \le f(\bar{x})$.
- **Addition ($x + y$):** Align the smaller mantissa right by $\Delta e = e_x - e_y$;
  if $\Delta e \ge 30$, replace the shifted-out nonzero operand by $+1$ ULP in
  bit 0 before normalizing, guaranteeing strict upward rounding in $O(1)$ time.
- **Multiplication ($x \cdot y$):** Compute $p = m_x \cdot m_y$ in 63-bit
  signed `int` ($p < 2^{60}$, zero overflow!), shift right by 30 (or 29) bits,
  and add `1` whenever any discarded low bit is nonzero.
- **Division ($x / y$):** Using lower-bounded $y^\downarrow$, form
  $\lceil (m_x \cdot 2^{30}) / m_y \rceil$ in 63-bit `int` (or `IntInf` when
  $m_x \cdot 2^{30}$ exceeds 62 bits; using 29-bit top shift keeps it in 60-bit
  immediate `int`!), giving a strict upper bound in $O(1)$ time.
- **Geometric tail (`geomSeries (c, n)`):** For $c < 1$, bounds
  $\sum_{k=n}^\infty c^k = c^n / (1 - c)$ using $c^n$ rounded up divided by
  $(1 - c)$ rounded down via `subLower`; returns `posInf` when $c \ge 1$.
- **Transcendental radius bounds (`exp`, `expm1`, `expNeg`, `log1p`, `sqrt`,
  `rsqrt`, `pow`):** Use rigorous precomputed 30-bit rational/polynomial
  enclosures with explicit $+2$ ULP safety margin so radius propagation for
  special functions never calls `RealBall` recursively.

### 2. Canonical Dyadic Floating-Point (`BigFloat`) & Five Rounding Modes

A finite nonzero `BigFloat.t` is uniquely represented as $m \cdot 2^e$ with
$m \in \mathbb{Z}$ odd and $e \in \mathbb{Z}$. Let $b(m) = \lfloor\log_2 |m|\rfloor + 1$
be the bit length of $|m|$.

- **Rounding `round (prec, mode, x)`:** If $b(m) \le p$, $x$ is already exact.
  Otherwise let $s = b(m) - p > 0$, write $|m| = q \cdot 2^s + r$ with
  $0 \le r < 2^s$ via `IntInf.~>>` and bitmasking (using `IntInf.<<` / `andb`
  or subtraction). Increment $q$ by 1 iff:
  - `ToNearestEven`: $2r > 2^s$, or ($2r = 2^s$ and $q$ is odd),
  - `ToPosInf`: $m > 0$ and $r > 0$,
  - `ToNegInf`: $m < 0$ and $r > 0$,
  - `ToZero`: never,
  - `AwayFromZero`: $r > 0$.
  Then strip trailing zeros from $q$ (using binary search or 30-bit chunk scan
  on `IntInf.andb`) and adjust `exp`. This guarantees **single-rounding
  exactness** matching IEEE 754 and MPFR bit for bit!
- **Addition / Subtraction:** If the exponents differ by more than $p + 3$ bits,
  do NOT shift the smaller operand to full alignment (which would blow up on
  $2^{1000000} + 2^{-1000000}$!); collapse the smaller operand into a single
  sticky bit at bit $e_{\text{hi}} - p - 2$, then round once! This guarantees
  exact single rounding in $O(p)$ time independent of exponent separation.
- **Multiplication & FMA:** Exact `IntInf.*` (GMP-accelerated!) followed by one
  `round` call. `fma (prec, mode, a, b, c)` computes exact $a \cdot b + c$
  (using sticky-bit truncation when exponents of $ab$ and $c$ are far apart)
  and rounds once.
- **Division (`divide (prec, mode, a, b)`):** Shift $|m_a|$ left so the
  integer quotient $q = \lfloor m_a' / |m_b| \rfloor$ has $p + 2$ bits, capture
  the exact remainder $r = m_a' \bmod |m_b| \ne 0$ as the sticky bit, and round
  once.
- **Square Root (`sqrt (prec, mode, x)`):** Shift $m_x$ so its exponent is even
  and bit length is $2p + 4$, run **Newton's integer square root**
  $u_{k+1} = \lfloor (u_k + \lfloor N / u_k \rfloor) / 2 \rfloor$ seeded from
  `IntInf.log2 N` (with precision doubling from 32 bits to $p + 2$ bits so
  total cost is $\le 2$ divisions of size $p$!), check $N - u^2 > 0$ for the
  sticky bit, and round once.
- **Exact Conversions:**
  - `fromRealExact x`: decomposes finite IEEE-754 binary64 via `Real.toManExp`,
    multiplying `man` by $2^{53}$ into an exact `IntInf.int`, zero rounding loss.
  - `toRational x`: for $e \ge 0$ returns $(m \cdot 2^e) / 1$; for $e < 0$
    returns $m / 2^{-e}$ directly (since $m$ is odd, $\gcd(|m|, 2^{-e}) = 1$
    automatically -- zero `gcd` needed!).
  - `fromDecimalString (prec, mode, s)` and `toDecimalString (digits, mode, x)`:
    uses exact integer scaling by $10^k$ / $2^k$ (via GMP `IntInf.pow`) with
    single sticky-bit rounding, rejecting exponent magnitudes beyond
    `maxExpBits` before calling `pow`.

### 3. Midpoint-Radius Ball Arithmetic (`RealBall`, `ComplexBall`)

For $x = B(m_x, r_x)$ and $y = B(m_y, r_y)$:

- **Addition:** $m = \operatorname{round}_p(m_x + m_y)$ with rounding error
  $e_{\text{rnd}} \le \operatorname{ulp}_p(m)$ (computed directly from the
  discarded bits or bounded by $\frac{1}{2}\operatorname{ulp}_p(m)$);
  $r = r_x +^\uparrow r_y +^\uparrow e_{\text{rnd}}$.
- **Multiplication:** $m = \operatorname{round}_p(m_x m_y)$,
  $r = |m_x|^\uparrow r_y +^\uparrow |m_y|^\uparrow r_x +^\uparrow r_x r_y +^\uparrow e_{\text{rnd}}$.
- **Division ($x / y$):** Require $y_{\text{lo}} = |m_y|^\downarrow -^\downarrow r_y > 0$
  (else return `indeterminate`). Compute $m = \operatorname{round}_p(m_x / m_y)$
  and rigorously bound:
  $$\left|\frac{x}{y} - \frac{m_x}{m_y}\right| \le \frac{|m_y|^\uparrow r_x +^\uparrow |m_x|^\uparrow r_y}{|m_y|^\downarrow \cdot^\downarrow y_{\text{lo}}},$$
  adding $e_{\text{rnd}}$ upward.
- **Square Root:** For $m_x - r_x \ge 0$, $m = \operatorname{round}_p(\sqrt{m_x})$;
  if $m_x - r_x > 0$ use mean-value derivative bound
  $r \le r_x / (2 \sqrt{m_x - r_x}^\downarrow) +^\uparrow e_{\text{rnd}}$; if
  $0 \in x$ with $m_x + r_x \ge 0$, enclose $[0, \sqrt{m_x + r_x}^\uparrow]$
  directly (so $\sqrt{[0 \pm \varepsilon]}$ returns a tight ball around
  $\frac{1}{2}\sqrt{\varepsilon}$, never falsely NaN!).
- **Three-Valued Comparisons (`tri`):**
  - `lt (x, y)`: `SurelyTrue` if $m_x + r_x < m_y - r_y$ (checked exactly via
    non-overlapping test); `SurelyFalse` if $m_x - r_x \ge m_y + r_y$; else
    `Unknown`.
  - `eq (x, y)`: `SurelyTrue` iff both are exact (`isExact`) and $m_x = m_y$;
    `SurelyFalse` iff disjoint (`not (overlaps (x, y))`); else `Unknown`.
- **Complex Multiplication & Division (`ComplexBall`):**
  - Multiplication uses Gauss 3-multiplication trick above high-precision
    crossover ($p \ge 512$ bits) with exact ball radius propagation:
    $r_{\text{re}} = |x_r| r_{y_r} + |y_r| r_{x_r} + r_{x_r} r_{y_r} + |x_i| r_{y_i} + |y_i| r_{x_i} + r_{x_i} r_{y_i} + e_{\text{rnd}}$.
  - Division uses power-of-two rescaling of $(c, d)$ so $|c|^2 + |d|^2$ cannot
    spuriously overflow/underflow, dividing $(ac + bd) + i(bc - ad)$ by
    $c^2 + d^2$ (returning `indeterminate` if $0 \in c^2 + d^2$).
  - Complex `sqrt`: uses the branch-cut-aware half-angle formula
    $u = \sqrt{(|z| + \operatorname{Re} z)/2}$, $v = \operatorname{Im} z / (2u)$
    for $\operatorname{Re} z \ge 0$, and the conjugate-axis formula for
    $\operatorname{Re} z < 0$ when $\operatorname{Im} z$ has proven sign; if
    the ball crosses $(-\infty, 0]$, encloses $\pm i \sqrt{|z|}$ rigorously.
- **Scoped Adaptive Refinement (`refine`):**
  `refine {initPrec, maxPrec} f ok` runs `p = initPrec, 2*initPrec, ...` up to
  `maxPrec`, evaluating `val b = f p`, stopping as soon as `ok b` holds. Gives
  full iRRAM-style adaptive precision inside pure SML with zero global state!

### 4. High-Precision Constants & Binary Splitting (`RealConst`)

Each constant maintains a monotonic cache `(int * RealBall.t) ref`. Requesting
precision `p <= cachedPrec` returns the cached ball rounded to `p` in $O(1)$
time; requesting `p > cachedPrec` computes at `max (p + 32, 2 * cachedPrec)`
and updates the cache.

- **$\pi$ (Chudnovsky 1988 Binary Splitting):**
  $$\frac{1}{\pi} = 12 \sum_{k=0}^\infty \frac{(-1)^k (6k)!\,(13591409 + 545140134k)}{(3k)!\,(k!)^3\,640320^{3k + 3/2}},$$
  yielding $14.181647\dots$ decimal digits (~47.11 bits) per term. Binary
  splitting maintains integer triples $(P(a,b), Q(a,b), T(a,b))$ over
  GMP-backed `IntInf` with explicit tail bound
  $|R_N| < 2 \cdot |a_N|$ (alternating decreasing series!).
- **$e = \exp(1)$:** Binary splitting on $\sum_{k=0}^{N-1} 1/k!$ with
  remainder $R_N \le \frac{2}{N!}$, $N$ chosen via Stirling's lower bound so
  $N! > 2^{p + 16}$.
- **$\ln 2$ & $\ln 10$:** Binary splitting on the rapidly convergent
  Machin-type hyperbolic-arctangent identities:
  $$\ln 2 = 18\,\operatorname{atanh}\!\left(\tfrac{1}{26}\right) - 2\,\operatorname{atanh}\!\left(\tfrac{1}{4801}\right) + 8\,\operatorname{atanh}\!\left(\tfrac{1}{8749}\right),$$
  $$\ln 10 = 46\,\operatorname{atanh}\!\left(\tfrac{1}{31}\right) + 34\,\operatorname{atanh}\!\left(\tfrac{1}{49}\right) + 20\,\operatorname{atanh}\!\left(\tfrac{1}{161}\right),$$
  each evaluated via integer binary splitting with trivial geometric tail bound.
- **Euler-Mascheroni $\gamma$ (Brent-McMillan 1980 + Johansson 2014 bound):**
  $$\gamma = \frac{S_0(n)}{I_0(2n)} - \ln n - \frac{K_0(2n)}{I_0(2n)}, \quad
    S_0(n) = \sum_{k=0}^\infty \left(\frac{n^k}{k!}\right)^2 H_k,\quad
    I_0(2n) = \sum_{k=0}^\infty \left(\frac{n^k}{k!}\right)^2,$$
  evaluated by binary splitting on $(P, Q, T, U, V)$ with $n = \lceil \frac{1}{4} p \ln 2 + 2 \rceil$,
  truncating at $K = \lceil 3.5911215 n + 10 \rceil$ and rigorously bounding
  $0 < K_0(2n) / I_0(2n) < \pi e^{-4n}$ plus explicit tail error.
- **Catalan's $G$ & Ap\'ery's $\zeta(3)$:**
  - Lupas / Broadhurst binary-splitting series for $G$:
    $$G = \frac{1}{64}\sum_{k=1}^\infty \frac{256^k (580k^2 - 184k + 15)}{k^3 (2k-1) \binom{6k}{3k} \binom{6k}{4k} \binom{4k}{2k}} \quad\text{(or Guillera/Pilehrood binary splitting)},$$
  - Amdeberhan-Zeilberger (1997) binary-splitting series for $\zeta(3)$:
    $$\zeta(3) = \frac{1}{64}\sum_{k=0}^\infty \frac{(-1)^k (k!)^10 (205k^2 + 250k + 77)}{((2k+1)!)^5} \quad\text{(10 bits/term!)}.$$
- **Glaisher-Kinkelin $A$ & Khinchin $K_0$:** Computed rigorously from
  $\ln A = \frac{1}{12} - \zeta'(-1)$ (using `BallSeries` derivative of
  Euler-Maclaurin $\zeta$) and the rapidly convergent Bailey-Borwein-Crandall
  $\zeta(2n)$ series for $\ln K_0$.

### 5. Real & Complex Elementary Functions (`RealElem`, `ComplexElem`)

All elementary functions propagate input ball radii via first-order Lipschitz /
mean-value bounds (e.g., $|\exp(m + \delta) - \exp(m)| \le \exp(m) \cdot \operatorname{expm1}(r)$,
$|\sin(m + \delta) - \sin(m)| \le \min(2, r)$) and evaluate the midpoint
$m$ with guard bits $g = \max(16, \lceil 2\log_2 p \rceil)$:

- **$\exp(x)$ & $\operatorname{expm1}(x)$:** Write $x = k \ln 2 + t$ with
  $k = \operatorname{round}(x / \ln 2)$, $|t| \le \frac{\ln 2}{2}$; halve $t$
  $r = \lceil \sqrt{p} \rceil$ times (or bit-burst / binary splitting for
  $p > 2048$), evaluate $\operatorname{expm1}(t / 2^r)$ via Paterson-Stockmeyer
  rectangular splitting, and square $r$ times using
  $\operatorname{expm1}(2u) = 2\operatorname{expm1}(u) + \operatorname{expm1}(u)^2$
  to prevent cancellation near $x = 0$, then `mul2Exp k`.
- **$\ln(x)$ & $\operatorname{log1p}(x)$:** Reduce $x = 2^k \cdot u$ with
  $u \in [\frac{1}{\sqrt{2}}, \sqrt{2}]$.
  - For $p < 4096$: Newton inversion of $\exp(y) = u$ (doubling precision each
    step!) or $\operatorname{atanh}((u-1)/(u+1))$ with argument halving
    $v \mapsto v / (1 + \sqrt{1 - v^2})$ + rectangular splitting.
  - For $p \ge 4096$: **Brent-Salamin AGM formula**
    $$\ln u = \frac{\pi}{2\,\operatorname{AGM}(1, 4 / (u \cdot 2^m))} - m \ln 2 + O(2^{-2m})$$
    with explicit Johansson rigorous AGM error bound ($O(M(p)\log p)$!).
- **$\sin(x), \cos(x), \operatorname{sinCos}(x)$ & `sinPi`/`cosPi`:**
  Reduce $x = q \cdot (\pi/2) + t$ with $|t| \le \pi/4$ (working at extra
  precision $\ge \max(0, \lfloor\log_2 |x|\rfloor) + p + 32$ when $|x|$ is
  large so range reduction never loses significance!). Halve $t$ $r$ times,
  compute $\sin(t/2^r)$ and $\cos(t/2^r) - 1$ via rectangular/binary splitting,
  and apply exact double-angle recurrences. For `sinPi(x)`/`cosPi(x)`, reduce
  $x$ modulo 2 *before* multiplying by $\pi$ so `sinPi(fromInt n) = zero` and
  `cosPi(fromRational (1/2)) = zero` **exact with zero radius**!
- **$\operatorname{atan}(x), \operatorname{asin}(x), \operatorname{acos}(x), \operatorname{atan2}(y, x)$:**
  Use $\operatorname{atan}(x) = \frac{\pi}{2} - \operatorname{atan}(1/x)$ for
  $|x| > 1$, apply halving $x \mapsto x / (1 + \sqrt{1 + x^2})$ until
  $|x| < 2^{-r}$, then rectangular/binary splitting on the alternating Taylor
  series; compute $\operatorname{asin}(x) = \operatorname{atan}(x / \sqrt{1 - x^2})$
  and $\operatorname{acos}(x) = \frac{\pi}{2} - \operatorname{asin}(x)$ (using
  $2\operatorname{atan}(\sqrt{(1-x)/(1+x)})$ near $x = 1$ to eliminate
  cancellation!).
- **Complex Branch Cuts (`ComplexElem`, NIST DLMF / Kahan 1987):**
  - `ln z` & `arg z`: branch cut on $(-\infty, 0]$; $\operatorname{Im}(\ln z) \in (-\pi, \pi]$.
  - `sqrt z`: branch cut on $(-\infty, 0)$; $\operatorname{Re}(\sqrt{z}) \ge 0$.
  - `asin z = -i ln(i z + sqrt(1 - z^2))`: cuts $(-\infty, -1)$ and $(1, +\infty)$.
  - `acos z = pi/2 - asin z`: cuts $(-\infty, -1)$ and $(1, +\infty)$.
  - `atan z = (i/2)(ln(1 - i z) - ln(1 + i z))`: cuts $(-i\infty, -i]$ and $[i, +i\infty)$.
  - `asinh z`, `acosh z`, `atanh z`: exact DLMF cuts $(-i\infty, -i) \cup (i, i\infty)$, $(-\infty, 1)$, and $(-\infty, -1] \cup [1, +\infty)$.
  - Every cut check inspects the rectangular ball; if the ball strictly crosses
    a cut, the imaginary (or real) component is widened by the full branch jump
    (e.g., $[-\pi, \pi]$ for `arg`/`ln`) so containment is 100% preserved.

### 6. Truncated Power Series (`BallSeries`)

A `real_series` (or `complex_series`) of truncation length $N$ represents
$f(x) = \sum_{k=0}^{N-1} a_k x^k \bmod x^N$ as a `Vector` of certified balls.

- Multiplication uses schoolbook for $N < 32$ and Karatsuba above $N \ge 32$.
- `inv`, `sqrt`, `exp`, `ln`, `atan`, and `revert` use **Newton iteration on
  power series** (doubling valid order $1 \to 2 \to 4 \to \dots \to N$ at each
  step, achieving $O(M(N))$ series complexity!) with base cases from
  `RealElem` / `ComplexElem` at the constant term $a_0$.
- `realEval` / `complexEval` use Paterson-Stockmeyer baby-step giant-step
  polynomial evaluation for degree $d \ge 16$ (and Horner below), cutting ball
  multiplications from $d$ to $O(\sqrt{d})$ and sharply reducing interval
  wrapping.

### 7. Special Functions (`SpecialBall`)

Every special function carries a **mathematically proven truncation/asymptotic
remainder bound** added via `RealBall.addError` / `ComplexBall.addError`:

1. **Bernoulli Numbers & Gamma Family:**
   - Exact Bernoulli numbers $B_{2k} \in \mathbb{Q}$ cached via Akiyama-Tanigawa /
     tangent-number / von Staudt-Clausen + $\zeta(2k)$ reconstruction at large
     $k$ (computing $B_{2k}$ in $O(k \log^2 k)$!).
   - **$\Gamma(z), 1/\Gamma(z), \ln\Gamma(z), \psi(z), \psi^{(n)}(z)$:**
     Shift $z \mapsto z + r$ using the functional recurrence
     $\Gamma(z) = \Gamma(z+r) / (z)_r$ (and reflection
     $\Gamma(z)\Gamma(1-z) = \pi / \sin(\pi z)$ when $\operatorname{Re}(z) < \frac{1}{2}$)
     so $\operatorname{Re}(z + r) \ge R$ with $R \approx 1.1 p \ln 2 + 4$.
     Evaluate **Stirling's asymptotic series** up to $K$ terms with **Spira's
     (1971) / Johansson's (2014) explicit complex remainder bound**:
     $$\left|R_K(z)\right| \le \frac{|B_{2K}|}{2K(2K-1)|z|^{2K-1}} \cdot \frac{1}{\cos^{2K}(\theta/2)}, \quad \theta = |\arg(z)| < \pi.$$
     Evaluate $\psi^{(n)}(z)$ via `BallSeries` differentiation of $\ln\Gamma(z + \varepsilon)$
     (or direct Stirling derivative series), and compute `rgamma` smoothly
     across non-positive integers ($1/\Gamma(-n) = 0$ exact!).
   - **Incomplete Gamma & Beta ($\gamma(s, z), \Gamma(s, z), P, Q, I_x(a, b)$):**
     Power series $\gamma^*(s, z) = e^{-z} \sum_{k=0}^\infty z^k / \Gamma(s+k+1)$
     for $|z|$ small/moderate, Lentz-certified continued fraction / asymptotic
     expansion for large $|z|$ away from $(-\infty, 0)$, and ${}_2F_1$ /
     continued fraction with symmetry $I_x(a, b) = 1 - I_{1-x}(b, a)$ for
     $I_x(a, b)$.
2. **Error, Fresnel & Exponential/Trigonometric Integrals:**
   - `erf`, `erfc`, `erfi`: ascending series $\frac{2}{\sqrt{\pi}} \sum \frac{(-1)^k z^{2k+1}}{k!(2k+1)}$
     (or $e^{-z^2}$ factorized Kummer series) for moderate $|z|$; asymptotic
     expansion / continued fraction with rigorous remainder for large $|z|$
     (avoiding cancellation in $\operatorname{erfc}(x)$ for $x \gg 1$!).
   - `erfinv`, `erfcinv`: IEEE-754 seed + Halley/Newton refinement certified by
     monotone ball bracketing.
   - `fresnelS`, `fresnelC`, `expIntEi`, `expIntE1`, `expIntEn`, `logIntLi`,
     `sinIntSi`, `cosIntCi`, `sinhIntShi`, `coshIntChi`: ascending hypergeometric
     series with geometric tail bounds for small/moderate $|z|$, and asymptotic
     expansions with Olver/Johansson remainder bounds for large $|z|$.
3. **Riemann $\zeta$, Hurwitz $\zeta(s, a)$, Dirichlet $\eta$ & Polylogarithm:**
   - **Euler-Maclaurin Formula (Johansson 2014/2015):** For
     $\zeta(s, a) = \sum_{n=0}^{N-1} (a+n)^{-s} + \frac{(a+N)^{1-s}}{s-1} + \frac{1}{2}(a+N)^{-s} + \sum_{k=1}^{M} \frac{B_{2k}}{(2k)!}(s)_{2k-1}(a+N)^{-s-2k+1} + R_{N,M}$,
     choose $N, M$ dynamically from $(p, |s|, \operatorname{Re} s)$ and add the
     explicit Euler-Maclaurin integral remainder bound:
     $$|R_{N,M}| \le \frac{4}{(2\pi)^{2M}} \frac{|(s)_{2M}|}{\operatorname{Re}(s) + 2M - 1} \frac{1}{|a+N|^{\operatorname{Re}(s)+2M-1}} \cdot \text{angle factor}.$$
     For $\operatorname{Re}(s) < \frac{1}{2}$, apply the **Riemann functional
     equation** $\zeta(s) = 2^s \pi^{s-1} \sin(\pi s / 2) \Gamma(1-s) \zeta(1-s)$
     (handling trivial zeros $\zeta(-2n) = 0$ exact and $s = 1$ pole cleanly!).
   - **Polylogarithm $\operatorname{Li}_s(z)$ & Clausen $\operatorname{Cl}_2(x)$:**
     Direct power series for $|z| < \frac{3}{4}$, Jonqui\`ere inversion /
     Cr\"andall-Johansson Hurwitz-zeta expansion around $z = 1$ via
     $\operatorname{Li}_s(e^w) = \Gamma(1-s)(-w)^{s-1} + \sum_{k=0}^\infty \zeta(s-k) w^k / k!$
     for $|z|$ near 1, and inversion $z \mapsto 1/z$ for $|z| > 1$ (with
     principal branch cut $[1, +\infty)$).
4. **Bessel & Airy Functions:**
   - $J_\nu(z), I_\nu(z)$: ascending ${}_0F_1$ series for small/moderate $|z|$
     and Hankel asymptotic expansion with explicit Olver (1997) / Johansson
     remainder bound for large $|z|$.
   - $Y_\nu(z), K_\nu(z)$: connection formulas for non-integer $\nu$, limiting
     psi-series for integer $\nu$ (avoiding $0/0$ cancellation!), and
     asymptotic expansion for large $|z|$.
   - $\operatorname{Ai}(z), \operatorname{Bi}(z)$ and derivatives: ascending
     series + Hankel asymptotic expansion in the Stokes sectors.
5. **Orthogonal Polynomials & Hypergeometric Functions:**
   - Three-term recurrences / closed hypergeometric representations for
     $T_n, U_n, P_n, Q_n, H_n, L_n, P_n^{(\alpha,\beta)}, C_n^{(\lambda)}$
     (using binary-exponentiation Chebyshev recurrence for huge integer $n$ in
     $T_n, U_n$!).
   - Generalized hypergeometric ${}_0F_1, {}_1F_1, {}_2F_1, {}_pF_q$ via
     Johansson's (2019) rigorous bounding-ratio tail method: for $|z| < 1$
     bound the remaining series tail by a geometric majorant once terms decay;
     for ${}_2F_1(a, b; c; z)$ outside $|z| \le \frac{1}{2}$, apply **Pfaff,
     Euler, $1 - z$, $1/z$, and $1/(1-z)$ linear transformations** (with
     logarithmic limiting forms when $c - a - b \in \mathbb{Z}$ or
     $a - b \in \mathbb{Z}$) and analytic continuation around the corners
     $z = e^{\pm i\pi/3}$ (Johansson 2019)!
6. **Elliptic Integrals, Jacobi Theta & Weierstrass Elliptic Functions:**
   - Complete $K(m) = \frac{\pi}{2 \operatorname{AGM}(1, \sqrt{1-m})}$ and
     $E(m)$ via AGM step accumulation (quadratic convergence!); Carlson
     $R_F, R_D, R_J$ via duplication theorems (Carlson 1995) with explicit 6th-order
     polynomial remainder bounds; complete $\Pi(n, m)$ via $R_F$ and $R_J$.
   - **Jacobi Theta $\theta_1, \theta_2, \theta_3, \theta_4 (z, \tau)$:**
     Apply $SL(2, \mathbb{Z})$ modular reduction ($\tau \mapsto \tau + k$ and
     $\tau \mapsto -1/\tau$ with exact Jacobi imaginary transformation factors)
     until $\tau$ lies in the fundamental domain ($|\operatorname{Re}\tau| \le \frac{1}{2}$,
     $|\tau| \ge 1$, hence $|q| = |e^{i\pi\tau}| \le e^{-\pi\sqrt{3}/2}$),
     reduce $z$ modulo $\mathbb{Z} + \tau\mathbb{Z}$, and sum the rapidly
     converging $q^{n^2}$ series ($O(\sqrt{p})$ terms!) with trivial geometric
     tail bound.
   - **Weierstrass Elliptic Functions (`weierstrassInvariants`, `weierstrassP`,
     `weierstrassPPrime`, `weierstrassZeta`, `weierstrassSigma`):**
     For lattice $\Lambda = \mathbb{Z} + \tau\mathbb{Z}$ ($\operatorname{Im}\tau > 0$):
     $$g_2(\tau) = \frac{4\pi^4}{3}\left(\theta_2(0,\tau)^8 - \theta_2(0,\tau)^4\theta_3(0,\tau)^4 + \theta_3(0,\tau)^8\right),$$
     $$g_3(\tau) = \frac{4\pi^6}{27}\left(\theta_2(0,\tau)^4 + \theta_3(0,\tau)^4\right)\left(\theta_3(0,\tau)^4 + \theta_4(0,\tau)^4\right)\left(\theta_4(0,\tau)^4 - \theta_2(0,\tau)^4\right),$$
     $$\Delta(\tau) = g_2^3 - 27 g_3^2 = (2\pi)^{12} \left(\frac{\theta_2(0,\tau)\theta_3(0,\tau)\theta_4(0,\tau)}{2}\right)^8,$$
     $$\wp(z, \tau) = \pi^2 \theta_2(0,\tau)^2 \theta_3(0,\tau)^2 \frac{\theta_4(z,\tau)^2}{\theta_1(z,\tau)^2} - \frac{\pi^2}{3}\left(\theta_2(0,\tau)^4 + \theta_3(0,\tau)^4\right),$$
     with $\wp'(z, \tau)$, $\zeta(z, \tau)$, and $\sigma(z, \tau)$ computed
     via `BallSeries` jets of $\theta_1(z + \varepsilon, \tau)$ (exact
     logarithmic derivatives $\theta_1'/\theta_1$, $(\theta_1'/\theta_1)'$, and
     quasi-periodicity shifts $\eta_1 = -\frac{\pi^2}{3}\frac{\theta_1'''(0)}{\theta_1'(0)}$!).
7. **Lambert $W_k(z)$:**
   Asymptotic/branch-point initializer (Corless et al. 1996) + Halley
   iteration in `BigFloat`/`ComplexBall`, certified rigorously by a single
   **Krawczyk / interval Newton step** on $f(w) = w e^w - z$ (proving
   existence and uniqueness of $W_k(z)$ inside the returned ball!).

### 8. Arbitrary-Precision Linear Algebra, LLL & PSLQ (`BallLinAlg`)

- **Dense Certified Matrices (`real_mat`, `complex_mat`):**
  - Partial-pivot LU (`lu`), certified linear solve (`solve`), inverse (`inv`),
    and determinant (`det`) using **Rump's (1999) verified Krawczyk / residual
    refinement**: compute an approximate inverse $R \approx A^{-1}$ in
    `BigFloat`, compute certified residual $E = I - R A$ in `RealBall`/`ComplexBall`,
    and if $\|E\|_\infty < 1$, certify $A^{-1} \in R + \frac{\|R\|_\infty \|E\|_\infty}{1 - \|E\|_\infty} [-1, 1]$
    (dramatically tighter than naive interval Gaussian elimination, which
    suffers exponential wrapping blowup on $n \ge 20$!).
  - **Householder QR & Cholesky:** Certified column-by-column reflections /
    positive-definite square-root factorization returning `NONE` if positive
    definiteness cannot be proven.
  - **Characteristic Polynomial (`charPoly`):** Hessenberg reduction +
    Berkowitz division-free algorithm (works even on singular/ill-conditioned
    matrices without pivot zero tests!).
  - **Matrix Exponential (`expMat`):** Scaling and squaring
    $\exp(A) = (\exp(A / 2^s))^{2^s}$ with $\|A / 2^s\|_\infty \le 2^{-k}$,
    Paterson-Stockmeyer Taylor evaluation, and rigorous remainder bound
    $\|R_N\|_\infty \le \frac{\|B\|_\infty^{N+1}}{(N+1)!(1 - \|B\|_\infty / (N+2))}$.
  - **Certified Eigenvalues:** Symmetric real matrices via Jacobi rotations +
    Gershgorin / Rayleigh residual bounds; general complex matrices via
    shifted QR / Schur + Bauer-Fike / Krawczyk simple-eigenvalue certification.
- **Arbitrary-Precision LLL (`lllReduce`):**
  Exact `IntInf` integer lattice basis $B \in \mathbb{Z}^{m \times n}$ reduced
  with Lov\'asz factor $\delta \in (\frac{1}{4}, 1)$ (default $3/4$ or $99/100$),
  computing Gram-Schmidt orthogonalization in `RealBall` at `prec` bits (and
  auto-doubling precision internally if any Gram-Schmidt ball overlaps a
  rounding threshold, so the output basis is guaranteed exact unimodular and
  genuinely $\delta$-LLL reduced!).
- **Arbitrary-Precision PSLQ (`pslq`):**
  Ferguson-Bailey-Arno (1999) one-level PSLQ on a `RealBall.t list`
  $[x_1, \dots, x_n]$: initializes Hermite-reduced $H$, iterates diagonal
  selection, swaps, and Hermite reductions up to `maxSteps`, stopping when a
  column of $B$ yields an integer vector $m \in \mathbb{Z}^n \setminus \{0\}$
  satisfying `RealBall.containsZero (sum m_i x_i)` with $\|m\|_\infty < 2^{\text{maxCoeffBits}}$
  and certified norm-exclusion margin.

### 9. Certified Calculus & Algebraic Root Lifting (`BallCalc`)

- **Certified Quadrature (`integrateReal`, `integrateRealTanhSinh`, `integrateComplex`):**
  - **Adaptive Gauss-Legendre:** Computes Gauss-Legendre nodes/weights to
    precision `prec` via Newton on Legendre $P_n$ (`SpecialBall.legendreP`),
    and bounds the error on $[a, b]$ either via Petras / Johansson (2018)
    holomorphic Cauchy bound on a Bernstein ellipse $E_\rho$ (evaluating the
    complexified integrand $f(z)$ on balls covering $\partial E_\rho$:
    $|I - Q_n| \le \frac{64 M}{15(\rho - 1)\rho^{2n}}$!) or via real
    $2n$-th derivative bound from `BallSeries`, subdividing adaptively up to
    `maxDepth` / `maxEvals`.
  - **Tanh-Sinh Double-Exponential (`integrateRealTanhSinh`):** Transforms
    $x(t) = \tanh(\frac{\pi}{2}\sinh t)$ to handle integrable algebraic or
    logarithmic endpoint singularities (e.g., $\int_0^1 \frac{\ln x}{1-x}\,dx$,
    $\int_0^1 x^{-1/2} e^{-x}\,dx$) with rigorous tail and step-size bounds.
- **Certified Euler-Maclaurin Summation (`sumEulerMaclaurin`):**
  Computes $\sum_{k=N}^\infty f(k)$ using `BallSeries` derivatives at $N$ +
  Bernoulli numbers + rigorous integral remainder bound.
- **Certified Root Finding & Polynomial Root Isolation:**
  - `findRootReal` / `findRootComplex`: Interval Newton / Krawczyk operator
    $K(X) = m - f(m)/f'(X)$ (using `BallSeries` automatic differentiation for
    $f'(X)$!). By Miranda's / Brouwer's / Banach's fixed-point theorem,
    $K(X) \subsetneq \operatorname{int}(X)$ **mathematically proves** existence
    and uniqueness of a simple root inside $K(X)$, and quadratic Newton
    contraction polishes it to `tolBits`!
  - `isolateRealPolyRoots`: Takes exact `Rational.t list` polynomial $p(x)$,
    clears denominators to $\mathbb{Z}[x]$, extracts the square-free part
    $p / \gcd(p, p')$, bounds roots via Cauchy's bound, isolates every real
    root using exact Sturm sequences / Descartes sign variations, and certifies
    each root with an isolating `RealBall.t` ready for `RealInf.fromPolyRoot`!

### 10. Demand-Driven Computable Reals (`RealInf`, `ComplexInf`) & Formatting

- **Evaluation & Memoization:** Each `LazyBall` node caches `(cachedPrec, cachedBall)`.
  Calling `approxBall p x` checks whether `cachedBall` already has
  `absAccuracyBits >= p` (or `relAccuracyBits >= p` when nonzero); if so, it
  returns immediately in $O(1)$. Otherwise it runs `eval` at working precision
  $w = \max(p + 32, 2 \cdot \text{cachedPrec})$, doubling $w$ until the
  requested target accuracy is met or `maxBits` is reached, and updates the
  cache monotonically (never replacing a sharper ball with a coarser one).
- **Always-Terminating Decimal Formatting (`toDecimalFixed`, `toDecimalSci`, `toStringAt`):**
  - If `x` is `ExactRat q` and `StyleAuto` / `toDecimalFixed`: exact decimal
    rounding via `Rational` integer arithmetic (zero loop, exact ties to even!).
  - For `LazyBall`: to format $d$ decimal places after the point (fixed),
    refine until `rad(x) < 10^{-d} / 4`, then check whether the closed ball
    $[m - r, m + r]$ straddles a half-ULP rounding midpoint $(k + \frac{1}{2}) \cdot 10^{-d}$.
    If it does not straddle, every point in the ball rounds to the **exact same
    decimal string** (provably correctly rounded!). If it straddles, double
    working precision up to `maxBits`; if still straddling at `maxBits` (e.g.,
    exact zero `sin(pi)` or exact tie `sqrt(2)^2 = 2.00000...`), emit the
    certified ball string `[m +/- r]` (e.g., `[0 +/- 1.4e-64]`) -- NEVER
    looping forever and NEVER printing an uncertified digit!
- **Complex & REPL Formatting:**
  - Programmatic ASCII formatters (`toStringAt`, `toDecimalFixed`,
    `toDecimalSci`, `toBallString`) render `a + bi`, `a - bi`, `a` (when
    imaginary part is exact zero), or `bi` (when real part is exact zero),
    falling back per uncertain component to ASCII `[m +/- r]` (e.g.,
    `[0 +/- 1.9e-64] + [0 +/- 1.9e-64]i`).
  - REPL pretty-printers (`RealInf.pretty`, `ComplexInf.pretty`,
    `RealBall.pretty`, `ComplexBall.pretty`) render standalone uncertain reals
    as `m ± r` (with spaces around `±`, `"faint"` radius styling, and
    `PrettyStringWithWidth ("\194\177", 1)`), certified complexes without
    parentheses (`a + bi` with italic `i` via `"syn.imaginary"`), and uncertain
    complex components parenthesized around `±` (`(m_r ± r_r) + (m_i ± r_i)i`
    or `1 + (0 ± 1.9e-64)i`) so juxtaposition of `i` and unary signs remain
    100% unambiguous. Setting `RealInf.replAscii := true` switches `±` to
    ASCII `+/-` while preserving the same spacing and parenthesization.
  - `RealBall.fromString` and `ComplexBall.fromString` accept all of `[m +/- r]`,
    `(m ± r)`, `m ± r`, `a + bi`, and `a + b*i` so REPL output round-trips back
    into `fromString`.

---

## Library Layout & Verbatim Public Signatures

All 14 signatures below are 7-bit ASCII Standard ML '97, use zero `_prim`
declarations, depend strictly on `lib/basis` and `lib/rational`, and are
verified verbatim against `RUNE_LINT=2 bin/rune --basis-check`,
`bin/runedoc --lint`, full `runedoc` generation, and `runedoc --examples`.

### `lib/realinf/library.build`

```sml
(* Arbitrary-precision dyadic floats, Arb-style real and complex ball arithmetic,
   elementary and special functions, truncated power series, arbitrary-precision
   linear algebra (with LLL/PSLQ), certified numerical calculus, demand-driven
   exact real and complex numbers, and REPL pretty-printers
   (docs/plans/lib/realinf.md). *)
requires rational end
exports (signature MAG, structure Mag,
         signature BIG_FLOAT, structure BigFloat,
         signature REAL_BALL, structure RealBall,
         signature COMPLEX_BALL, structure ComplexBall,
         signature REAL_CONST, structure RealConst,
         signature REAL_ELEM, structure RealElem,
         signature COMPLEX_ELEM, structure ComplexElem,
         signature BALL_SERIES, structure BallSeries,
         signature SPECIAL_BALL, structure SpecialBall,
         signature BALL_LINALG, structure BallLinAlg,
         signature BALL_CALC, structure BallCalc,
         signature REAL_INF, structure RealInf,
         signature COMPLEX_INF, structure ComplexInf,
         signature REAL_INF_REPL, structure RealInfRepl)
annotate "demand" in
  mag_sig.sml
  mag.sml
  big_float_sig.sml
  big_float.sml
  real_ball_sig.sml
  real_ball.sml
  complex_ball_sig.sml
  complex_ball.sml
  real_const_sig.sml
  real_const.sml
  real_elem_sig.sml
  real_elem.sml
  complex_elem_sig.sml
  complex_elem.sml
  ball_series_sig.sml
  ball_series.sml
  special_ball_sig.sml
  special_ball.sml
  ball_linalg_sig.sml
  ball_linalg.sml
  ball_calc_sig.sml
  ball_calc.sml
  real_inf_sig.sml
  real_inf.sml
  complex_inf_sig.sml
  complex_inf.sml
  real_inf_repl_sig.sml
  real_inf_repl.sml
end
```

### `lib/realinf/README.md`

```markdown
# Arbitrary-precision real and complex numbers

<!-- Area: Mathematics -->

Pure Standard ML arbitrary-precision dyadic floating-point (`BigFloat`),
rigorous midpoint-radius ball arithmetic (`Mag`, `RealBall`, `ComplexBall`),
high-precision constants, elementary and special functions (including Jacobi
theta and Weierstrass elliptic functions), truncated power series
(`BallSeries`), arbitrary-precision linear algebra with LLL and PSLQ
(`BallLinAlg`), certified numerical calculus (`BallCalc`), demand-driven exact
real and complex numbers (`RealInf`, `ComplexInf`), and REPL pretty-printing
(`RealInfRepl`).

Built purely in Standard ML '97 over Rune's GMP-backed `IntInf` and
`lib/rational`, with zero C FFI (`_prim`) and zero graphics dependencies.
Compiled, documented, and executed exclusively with `rune` and `runevm` per
`docs/plans/lib/realinf.md` `D13`.
```

### 1. `lib/realinf/mag_sig.sml` (`MAG`)

```sml
(* Fast unsigned error-radius bounds with 30-bit significand and unbounded
   exponent, modeled on Arb `mag_t`.

   Upper-bound operations round strictly upward in O(1) time; `*Lower` helpers
   round strictly downward for denominator bounds and separation checks.

   Area: Mathematics *)
signature MAG =
sig
  (* ---- Types ---- *)

  (* Unsigned non-negative error bound: zero, finite `m * 2^(e - 30)`, or `+inf`. *)
  type t

  (* ---- Constants and constructors ---- *)

  (* Exact zero radius (`0`). *)
  val zero : t

  (* Exact unit radius (`1`). *)
  val one : t

  (* Positive infinity bound (`+inf`), representing an unbounded error radius. *)
  val posInf : t

  (* `fromInt n` returns an exact upper bound for `|n|`.

     Example: `isZero (fromInt 0) andalso not (isZero (fromInt 5))` *)
  val fromInt : int -> t

  (* `fromIntInf n` returns a tight upper bound for `|n|`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromIntInfLower n` returns a tight lower bound for `|n|`. *)
  val fromIntInfLower : IntInf.int -> t

  (* `from2Exp e` returns the exact radius `2^e`. *)
  val from2Exp : IntInf.int -> t

  (* `fromReal x` returns an upper bound for `|x|`, or `posInf` for non-finite `x`. *)
  val fromReal : real -> t

  (* ---- Inspection and ordering ---- *)

  (* `isZero r` returns `true` iff `r` is exact zero. *)
  val isZero : t -> bool

  (* `isFinite r` returns `true` iff `r` is not `posInf`. *)
  val isFinite : t -> bool

  (* `isInf r` returns `true` iff `r` is `posInf`. *)
  val isInf : t -> bool

  (* `toManExp r` returns `SOME {man, exp}` with `2^29 <= man < 2^30` for positive finite `r`, else `NONE`. *)
  val toManExp : t -> {man : int, exp : IntInf.int} option

  (* `toReal r` converts `r` upward to IEEE-754 binary64, returning `Real.posInf` on overflow. *)
  val toReal : t -> real

  (* `compare (a, b)` orders two bounds totally (`zero < finite < posInf`).

     Example: `compare (zero, one) = LESS` *)
  val compare : t * t -> order

  (* `min (a, b)` returns the smaller of `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the larger of `a` and `b`. *)
  val max : t * t -> t

  (* ---- Arithmetic ---- *)

  (* `mul2Exp (r, e)` scales `r` exactly by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `add (a, b)` returns an upper bound for `a + b`. *)
  val add : t * t -> t

  (* `add2Exp (r, e)` returns an upper bound for `r + 2^e`. *)
  val add2Exp : t * IntInf.int -> t

  (* `subLower (a, b)` returns a non-negative lower bound for `max (0, a - b)`. *)
  val subLower : t * t -> t

  (* `mul (a, b)` returns an upper bound for `a * b` (`0 * inf = 0`). *)
  val mul : t * t -> t

  (* `mulLower (a, b)` returns a lower bound for `a * b`. *)
  val mulLower : t * t -> t

  (* `divide (a, b)` returns an upper bound for `a / b`, or `posInf` if `b` is zero. *)
  val divide : t * t -> t

  (* `divideLower (a, b)` returns a lower bound for `a / b`, or `zero` if `b` is infinite. *)
  val divideLower : t * t -> t

  (* `inv r` returns an upper bound for `1 / r`, or `posInf` if `r` is zero. *)
  val inv : t -> t

  (* `invLower r` returns a lower bound for `1 / r`, or `zero` if `r` is infinite. *)
  val invLower : t -> t

  (* `sqr r` returns an upper bound for `r^2`. *)
  val sqr : t -> t

  (* `sqrt r` returns an upper bound for `sqrt r`. *)
  val sqrt : t -> t

  (* `sqrtLower r` returns a lower bound for `sqrt r`. *)
  val sqrtLower : t -> t

  (* `rsqrt r` returns an upper bound for `1 / sqrt r`. *)
  val rsqrt : t -> t

  (* `pow (r, n)` returns an upper bound for `r^n` with `n >= 0`.

     Raises: `Domain` if `n < 0`. *)
  val pow : t * int -> t

  (* ---- Transcendental error bounds ---- *)

  (* `exp r` returns an upper bound for `exp r`. *)
  val exp : t -> t

  (* `expm1 r` returns an upper bound for `exp r - 1` without cancellation near zero. *)
  val expm1 : t -> t

  (* `expNeg r` returns an upper bound for `exp (~r)`. *)
  val expNeg : t -> t

  (* `log1p r` returns an upper bound for `ln (1 + r)` without cancellation near zero. *)
  val log1p : t -> t

  (* `geomSeries (c, n)` returns an upper bound for `sum_{k >= n} c^k`, or `posInf` if `c >= 1`.

     Raises: `Domain` if `n < 0`. *)
  val geomSeries : t * int -> t

  (* ---- Formatting ---- *)

  (* `toString r` formats `r` in compact scientific notation (e.g. `"1.2e-20"`, `"0"`, `"inf"`). *)
  val toString : t -> string
end
```

### 2. `lib/realinf/big_float_sig.sml` (`BIG_FLOAT`)

```sml
(* Canonical arbitrary-precision dyadic floating-point numbers with explicit bit
   precision and all five IEEE-754 rounding modes.

   Every finite nonzero value is normalized as `man * 2^exp` with odd `man` and
   unbounded `exp : IntInf.int`. Arithmetic operations never rely on hidden
   global precision state.

   Area: Mathematics *)
signature BIG_FLOAT =
sig
  (* ---- Types and exceptions ---- *)

  (* Arbitrary-precision dyadic float (`Zero`, finite odd-mantissa `man * 2^exp`, `+/-inf`, or `NaN`). *)
  type t

  (* All five IEEE-754 rounding directions. *)
  datatype rounding =
      ToNearestEven (* Round to nearest representable value, ties to even significand. *)
    | ToPosInf      (* Round toward `+infinity` (ceiling). *)
    | ToNegInf      (* Round toward `-infinity` (floor). *)
    | ToZero        (* Round toward zero (truncation). *)
    | AwayFromZero  (* Round away from zero. *)

  (* Value classification of a `BigFloat.t`. *)
  datatype class =
      ClassZero   (* Exact zero. *)
    | ClassFinite (* Nonzero finite dyadic rational `man * 2^exp`. *)
    | ClassPosInf (* Positive infinity. *)
    | ClassNegInf (* Negative infinity. *)
    | ClassNan    (* Not a number. *)

  (* Raised on invalid precision (`prec < 1`) or resource budget violations. *)
  exception BudgetError of string

  (* ---- Operational defaults ---- *)

  (* Maximum bit precision permitted by default (`1048576` bits). *)
  val maxPrecBits : int

  (* Maximum decimal/binary exponent magnitude permitted during parsing (`1000000000`). *)
  val maxExpBits : IntInf.int

  (* ---- Constants and constructors ---- *)

  (* Exact zero (`0`). *)
  val zero : t

  (* Exact one (`1`). *)
  val one : t

  (* Exact minus one (`~1`). *)
  val negOne : t

  (* Positive infinity (`+inf`). *)
  val posInf : t

  (* Negative infinity (`-inf`). *)
  val negInf : t

  (* Quiet not-a-number (`NaN`). *)
  val nan : t

  (* `fromInt n` constructs the exact dyadic value `n`.

     Example: `toDecimalString (6, ToNearestEven, fromInt ~42) = "-42"` *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact dyadic value `n`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromManExp (man, exp)` constructs the exact canonical dyadic `man * 2^exp`. *)
  val fromManExp : IntInf.int * IntInf.int -> t

  (* `from2Exp e` constructs the exact power of two `2^e`. *)
  val from2Exp : IntInf.int -> t

  (* `fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a `BigFloat.t`. *)
  val fromRealExact : real -> t

  (* `fromRational (prec, mode, q)` rounds exact rational `q` once to `prec` bits in `mode`.

     Raises: `BudgetError` if `prec < 1` or `prec > maxPrecBits`. *)
  val fromRational : int * rounding * Rational.t -> t

  (* `fromString (prec, mode, s)` parses a decimal or hex float string and rounds once to `prec` bits.

     Returns `NONE` if `s` is malformed or its exponent exceeds `maxExpBits`. *)
  val fromString : int * rounding * string -> t option

  (* ---- Classification, inspection and ordering ---- *)

  (* `classOf x` returns the classification of `x`. *)
  val classOf : t -> class

  (* `isZero x` returns `true` iff `x` is exact zero. *)
  val isZero : t -> bool

  (* `isFinite x` returns `true` iff `x` is zero or finite nonzero. *)
  val isFinite : t -> bool

  (* `isInf x` returns `true` iff `x` is `+inf` or `-inf`. *)
  val isInf : t -> bool

  (* `isNan x` returns `true` iff `x` is `NaN`. *)
  val isNan : t -> bool

  (* `sign x` returns `~1`, `0`, or `1` as `x` is negative, zero, or positive.

     Raises: `Domain` if `x` is `NaN`. *)
  val sign : t -> int

  (* `toManExp x` returns `SOME {man, exp}` with odd `man` for finite nonzero `x`, else `NONE`. *)
  val toManExp : t -> {man : IntInf.int, exp : IntInf.int} option

  (* `bitLength x` returns the exact significant bit length of finite `x` (`0` for zero). *)
  val bitLength : t -> int

  (* `magUpper x` returns an upper `Mag.t` bound on `|x|`. *)
  val magUpper : t -> Mag.t

  (* `magLower x` returns a lower `Mag.t` bound on `|x|`. *)
  val magLower : t -> Mag.t

  (* `equal (x, y)` returns IEEE numerical equality (`false` if either operand is `NaN`). *)
  val equal : t * t -> bool

  (* `same (x, y)` returns canonical structural equality (`same (nan, nan) = true`). *)
  val same : t * t -> bool

  (* `compare (x, y)` compares two non-`NaN` floats totally.

     Raises: `Domain` if either operand is `NaN`. *)
  val compare : t * t -> order

  (* `lt (x, y)` returns `true` iff `x < y` (false if either is `NaN`). *)
  val lt : t * t -> bool

  (* `le (x, y)` returns `true` iff `x <= y` (false if either is `NaN`). *)
  val le : t * t -> bool

  (* `gt (x, y)` returns `true` iff `x > y` (false if either is `NaN`). *)
  val gt : t * t -> bool

  (* `ge (x, y)` returns `true` iff `x >= y` (false if either is `NaN`). *)
  val ge : t * t -> bool

  (* `min (x, y)` returns the smaller of `x` and `y`, or `NaN` if either is `NaN`. *)
  val min : t * t -> t

  (* `max (x, y)` returns the larger of `x` and `y`, or `NaN` if either is `NaN`. *)
  val max : t * t -> t

  (* ---- Correctly rounded arithmetic ---- *)

  (* `neg x` returns the exact additive inverse `-x`. *)
  val neg : t -> t

  (* `abs x` returns the exact magnitude `|x|`. *)
  val abs : t -> t

  (* `mul2Exp (x, e)` returns the exact product `x * 2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `round (prec, mode, x)` rounds `x` once to `prec` significant bits using `mode`.

     Raises: `BudgetError` if `prec < 1` or `prec > maxPrecBits`. *)
  val round : int * rounding * t -> t

  (* `add (prec, mode, x, y)` computes `x + y` with a single rounding to `prec` bits. *)
  val add : int * rounding * t * t -> t

  (* `sub (prec, mode, x, y)` computes `x - y` with a single rounding to `prec` bits. *)
  val sub : int * rounding * t * t -> t

  (* `mul (prec, mode, x, y)` computes `x * y` with a single rounding to `prec` bits. *)
  val mul : int * rounding * t * t -> t

  (* `divide (prec, mode, x, y)` computes `x / y` with a single rounding to `prec` bits. *)
  val divide : int * rounding * t * t -> t

  (* `inv (prec, mode, x)` computes `1 / x` with a single rounding to `prec` bits. *)
  val inv : int * rounding * t -> t

  (* `sqr (prec, mode, x)` computes `x^2` with a single rounding to `prec` bits. *)
  val sqr : int * rounding * t -> t

  (* `sqrt (prec, mode, x)` computes `sqrt x` with a single rounding to `prec` bits (`NaN` for `x < 0`). *)
  val sqrt : int * rounding * t -> t

  (* `fma (prec, mode, a, b, c)` computes `a * b + c` with a single rounding to `prec` bits. *)
  val fma : int * rounding * t * t * t -> t

  (* ---- Integral rounding and conversions ---- *)

  (* `floor x` returns the greatest integer `<= x`.

     Raises: `Domain` if `x` is not finite. *)
  val floor : t -> IntInf.int

  (* `ceil x` returns the least integer `>= x`.

     Raises: `Domain` if `x` is not finite. *)
  val ceil : t -> IntInf.int

  (* `trunc x` rounds finite `x` toward zero to an `IntInf.int`.

     Raises: `Domain` if `x` is not finite. *)
  val trunc : t -> IntInf.int

  (* `roundInt x` rounds finite `x` to nearest integer, ties to even.

     Raises: `Domain` if `x` is not finite. *)
  val roundInt : t -> IntInf.int

  (* `toRational x` converts finite `x` losslessly to a `Rational.t`, or `NONE` if non-finite. *)
  val toRational : t -> Rational.t option

  (* `toReal (mode, x)` rounds `x` once to IEEE-754 binary64 using `mode`. *)
  val toReal : rounding * t -> real

  (* ---- Formatting ---- *)

  (* `toDecimalString (sigDigits, mode, x)` formats `x` in decimal with `sigDigits` significant digits. *)
  val toDecimalString : int * rounding * t -> string

  (* `toHexString x` formats `x` losslessly as hexadecimal binary floating-point (`0x...p...`). *)
  val toHexString : t -> string

  (* `pretty (sigDigits, x)` builds a `Compiler.pretty` document for REPL display of `x`. *)
  val pretty : int * t -> Compiler.pretty
end
```

### 3. `lib/realinf/real_ball_sig.sml` (`REAL_BALL`)

```sml
(* Rigorous real midpoint-radius ball arithmetic `[mid - rad, mid + rad]`,
   modeled on Fredrik Johansson's Arb (`arb_t`).

   Every operation propagates rounding and input uncertainties upward into
   `rad : Mag.t` so the true mathematical value is guaranteed to lie inside the
   returned ball.

   Area: Mathematics *)
signature REAL_BALL =
sig
  (* ---- Types ---- *)

  (* Certified real enclosure `[mid - rad, mid + rad]`. *)
  type t

  (* Honest three-valued truth value for ball predicates. *)
  datatype tri =
      SurelyTrue  (* Holds for every real point in the input ball(s). *)
    | SurelyFalse (* Fails for every real point in the input ball(s). *)
    | Unknown     (* Overlapping balls or indeterminate values prevent a proof. *)

  (* Formatting style for `RealBall.toString`. *)
  datatype fmt_mode =
      FmtBall     (* Midpoint-radius notation `[3.14159 +/- 4.2e-6]`. *)
    | FmtMidpoint (* Certified decimal digits matching the ball accuracy. *)
    | FmtInterval (* Lower-upper interval notation `[3.14158, 3.14160]`. *)

  (* ---- Constants and constructors ---- *)

  (* Exact ball `[0 +/- 0]`. *)
  val zero : t

  (* Exact ball `[1 +/- 0]`. *)
  val one : t

  (* Exact ball `[-1 +/- 0]`. *)
  val negOne : t

  (* Exact positive infinity `[+inf +/- 0]`. *)
  val posInf : t

  (* Exact negative infinity `[-inf +/- 0]`. *)
  val negInf : t

  (* Indeterminate ball `[NaN +/- inf]` containing all extended reals. *)
  val indeterminate : t

  (* `fromInt n` constructs the exact ball `[n +/- 0]`.

     Example: `isExact (fromInt 7) andalso isPositive (fromInt 7)` *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact ball `[n +/- 0]`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromBigFloat x` constructs the exact ball `[x +/- 0]`. *)
  val fromBigFloat : BigFloat.t -> t

  (* `fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a ball (`indeterminate` for `NaN`). *)
  val fromRealExact : real -> t

  (* `fromMidRad (mid, rad)` constructs `[mid +/- rad]`, returning `indeterminate` if `mid` is `NaN`. *)
  val fromMidRad : BigFloat.t * Mag.t -> t

  (* `fromRational prec q` constructs a certified ball enclosing exact rational `q` at `prec` bits. *)
  val fromRational : int -> Rational.t -> t

  (* `fromInterval prec (lo, hi)` constructs the tightest ball at `prec` bits enclosing `[lo, hi]`. *)
  val fromInterval : int -> BigFloat.t * BigFloat.t -> t

  (* `fromString prec s` parses a decimal literal, `[m +/- r]`, or `(m +/- r)` / UTF-8 plus-minus ball into an enclosing ball. *)
  val fromString : int -> string -> t option

  (* ---- Inspection and containment ---- *)

  (* `mid x` returns the midpoint of `x`. *)
  val mid : t -> BigFloat.t

  (* `rad x` returns the error radius of `x`. *)
  val rad : t -> Mag.t

  (* `lower prec x` returns a `BigFloat.t` lower bound `<= mid x - rad x` rounded downward. *)
  val lower : int -> t -> BigFloat.t

  (* `upper prec x` returns a `BigFloat.t` upper bound `>= mid x + rad x` rounded upward. *)
  val upper : int -> t -> BigFloat.t

  (* `isExact x` returns `true` iff `rad x` is zero and `mid x` is not `NaN`. *)
  val isExact : t -> bool

  (* `isFinite x` returns `true` iff `mid x` and `rad x` are both finite. *)
  val isFinite : t -> bool

  (* `isZero x` returns `true` iff `x` is the exact zero ball `[0 +/- 0]`. *)
  val isZero : t -> bool

  (* `isNonzero x` returns `true` iff `0` is strictly outside `x`. *)
  val isNonzero : t -> bool

  (* `isPositive x` returns `true` iff every point of `x` is strictly positive. *)
  val isPositive : t -> bool

  (* `isNegative x` returns `true` iff every point of `x` is strictly negative. *)
  val isNegative : t -> bool

  (* `isNonNegative x` returns `true` iff every point of `x` is `>= 0`. *)
  val isNonNegative : t -> bool

  (* `isNonPositive x` returns `true` iff every point of `x` is `<= 0`. *)
  val isNonPositive : t -> bool

  (* `containsZero x` returns `true` iff `0` belongs to `x`. *)
  val containsZero : t -> bool

  (* `containsInt (x, n)` returns `true` iff integer `n` belongs to `x`. *)
  val containsInt : t * IntInf.int -> bool

  (* `containsBigFloat (x, a)` returns `true` iff exact dyadic `a` belongs to `x`. *)
  val containsBigFloat : t * BigFloat.t -> bool

  (* `contains (outer, inner)` returns `true` iff every point of `inner` belongs to `outer`. *)
  val contains : t * t -> bool

  (* `overlaps (x, y)` returns `true` iff `x` and `y` share at least one point. *)
  val overlaps : t * t -> bool

  (* `relAccuracyBits x` returns certified relative accuracy bits (`~maxInt` if `0` is contained, exact large if exact). *)
  val relAccuracyBits : t -> int

  (* `absAccuracyBits x` returns certified absolute accuracy `-ceil (log2 (rad x))` if `rad x > 0`. *)
  val absAccuracyBits : t -> int option

  (* `trim x` strips trailing midpoint bits well below `rad x` while preserving strict containment. *)
  val trim : t -> t

  (* `addError (x, err)` widens `rad x` upward by `err`. *)
  val addError : t * Mag.t -> t

  (* `addError2Exp (x, e)` widens `rad x` upward by `2^e`. *)
  val addError2Exp : t * IntInf.int -> t

  (* ---- Certified three-valued comparisons ---- *)

  (* `compare (x, y)` returns `SOME ord` if every pair `(a, b) in x * y` has order `ord`, else `NONE`. *)
  val compare : t * t -> order option

  (* `lt (x, y)` returns `SurelyTrue` if `x < y`, `SurelyFalse` if `x >= y`, else `Unknown`. *)
  val lt : t * t -> tri

  (* `le (x, y)` returns `SurelyTrue` if `x <= y`, `SurelyFalse` if `x > y`, else `Unknown`. *)
  val le : t * t -> tri

  (* `gt (x, y)` returns `SurelyTrue` if `x > y`, `SurelyFalse` if `x <= y`, else `Unknown`. *)
  val gt : t * t -> tri

  (* `ge (x, y)` returns `SurelyTrue` if `x >= y`, `SurelyFalse` if `x < y`, else `Unknown`. *)
  val ge : t * t -> tri

  (* `eq (x, y)` returns `SurelyTrue` iff both are exact and equal, `SurelyFalse` if disjoint, else `Unknown`. *)
  val eq : t * t -> tri

  (* `ne (x, y)` returns `SurelyTrue` if disjoint, `SurelyFalse` if both exact and equal, else `Unknown`. *)
  val ne : t * t -> tri

  (* `provablyLt (x, y)` returns `true` iff `lt (x, y) = SurelyTrue`. *)
  val provablyLt : t * t -> bool

  (* `provablyLe (x, y)` returns `true` iff `le (x, y) = SurelyTrue`. *)
  val provablyLe : t * t -> bool

  (* `provablyGt (x, y)` returns `true` iff `gt (x, y) = SurelyTrue`. *)
  val provablyGt : t * t -> bool

  (* `provablyGe (x, y)` returns `true` iff `ge (x, y) = SurelyTrue`. *)
  val provablyGe : t * t -> bool

  (* `provablyNe (x, y)` returns `true` iff `ne (x, y) = SurelyTrue`. *)
  val provablyNe : t * t -> bool

  (* ---- Certified arithmetic ---- *)

  (* `neg x` returns the exact negated ball `[-mid +/- rad]`. *)
  val neg : t -> t

  (* `abs x` returns a tight ball enclosing `{|a| : a in x}`. *)
  val abs : t -> t

  (* `mul2Exp (x, e)` scales both midpoint and radius by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `add prec (x, y)` computes a certified enclosure of `x + y` at `prec` bits. *)
  val add : int -> t * t -> t

  (* `sub prec (x, y)` computes a certified enclosure of `x - y` at `prec` bits. *)
  val sub : int -> t * t -> t

  (* `mul prec (x, y)` computes a certified enclosure of `x * y` at `prec` bits. *)
  val mul : int -> t * t -> t

  (* `divide prec (x, y)` computes a certified enclosure of `x / y` (`indeterminate` if `0 in y`). *)
  val divide : int -> t * t -> t

  (* `inv prec x` computes a certified enclosure of `1 / x` (`indeterminate` if `0 in x`). *)
  val inv : int -> t -> t

  (* `sqr prec x` computes a tight certified enclosure of `x^2` (always non-negative when finite). *)
  val sqr : int -> t -> t

  (* `sqrt prec x` computes a certified enclosure of `sqrt x` (`indeterminate` if `x` contains negatives). *)
  val sqrt : int -> t -> t

  (* `rsqrt prec x` computes a certified enclosure of `1 / sqrt x`. *)
  val rsqrt : int -> t -> t

  (* `cbrt prec x` computes a certified enclosure of the real cube root `x^(1/3)`. *)
  val cbrt : int -> t -> t

  (* `rootN prec (n, x)` computes a certified enclosure of the real `n`-th root (`n >= 1`). *)
  val rootN : int -> int * t -> t

  (* `powInt prec (x, n)` computes a certified enclosure of `x^n` for any integer `n`. *)
  val powInt : int -> t * IntInf.int -> t

  (* `hypot prec (x, y)` computes an overflow-safe certified enclosure of `sqrt (x^2 + y^2)`. *)
  val hypot : int -> t * t -> t

  (* `fma prec (a, b, c)` computes a certified enclosure of `a * b + c`. *)
  val fma : int -> t * t * t -> t

  (* `min prec (x, y)` computes a certified enclosure of `{min (a, b) : a in x, b in y}`. *)
  val min : int -> t * t -> t

  (* `max prec (x, y)` computes a certified enclosure of `{max (a, b) : a in x, b in y}`. *)
  val max : int -> t * t -> t

  (* `union prec (x, y)` returns the smallest ball at `prec` bits containing both `x` and `y`. *)
  val union : int -> t * t -> t

  (* `intersect prec (x, y)` returns `SOME b` enclosing `x cap y` if they overlap, else `NONE`. *)
  val intersect : int -> t * t -> t option

  (* `floor x` returns `SOME n` if every point of `x` has the same floor `n`, else `NONE`. *)
  val floor : t -> IntInf.int option

  (* `ceil x` returns `SOME n` if every point of `x` has the same ceiling `n`, else `NONE`. *)
  val ceil : t -> IntInf.int option

  (* `trunc x` returns `SOME n` if every point of `x` truncates to `n`, else `NONE`. *)
  val trunc : t -> IntInf.int option

  (* `roundInt x` returns `SOME n` if every point of `x` rounds to integer `n` (ties to even), else `NONE`. *)
  val roundInt : t -> IntInf.int option

  (* `toReal x` converts the midpoint of `x` to IEEE-754 binary64 (nearest-even). *)
  val toReal : t -> real

  (* ---- Formatting and adaptive precision ---- *)

  (* `toString {digits, mode} x` formats `x` using `mode` with up to `digits` decimal digits. *)
  val toString : {digits : int, mode : fmt_mode} -> t -> string

  (* `toBallString (digits, x)` formats `x` as `[mid +/- rad]` with `digits` midpoint digits. *)
  val toBallString : int * t -> string

  (* `toIntervalString (digits, x)` formats `x` as `[lo, hi]` rounded outward to `digits` digits. *)
  val toIntervalString : int * t -> string

  (* `pretty (digits, x)` builds a `Compiler.pretty` document for REPL display of `x`. *)
  val pretty : int * t -> Compiler.pretty

  (* `refine {initPrec, maxPrec} f ok` doubles precision from `initPrec` up to `maxPrec` until `ok (f p)` holds. *)
  val refine : {initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option
end
```

### 4. `lib/realinf/complex_ball_sig.sml` (`COMPLEX_BALL`)

```sml
(* Rigorous complex rectangular ball arithmetic `re + i * im`, modeled on
   Fredrik Johansson's Arb (`acb_t`).

   Every complex ball denotes the closed Cartesian rectangle
   `{x + i*y : x in re, y in im}` and preserves strict mathematical containment.

   Area: Mathematics *)
signature COMPLEX_BALL =
sig
  (* ---- Types ---- *)

  (* Certified complex rectangular enclosure `re + i * im`. *)
  type t

  (* ---- Constants and constructors ---- *)

  (* Exact complex zero `0 + 0i`. *)
  val zero : t

  (* Exact complex one `1 + 0i`. *)
  val one : t

  (* Exact imaginary unit `0 + 1i`. *)
  val i : t

  (* Indeterminate complex ball containing all complex values. *)
  val indeterminate : t

  (* `rect (re, im)` constructs the complex ball `re + i * im`.

     Example: `isZero (rect (RealBall.zero, RealBall.zero))` *)
  val rect : RealBall.t * RealBall.t -> t

  (* `fromRealBall x` embeds real ball `x` as `x + 0i`. *)
  val fromRealBall : RealBall.t -> t

  (* `fromInt n` constructs the exact complex integer `n + 0i`. *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact complex integer `n + 0i`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational prec q` constructs a certified complex ball enclosing real rational `q`. *)
  val fromRational : int -> Rational.t -> t

  (* `fromRationalPair prec (re, im)` constructs a certified complex ball enclosing `re + i * im`. *)
  val fromRationalPair : int -> Rational.t * Rational.t -> t

  (* `fromString prec s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or parenthesized/bracketed ball forms into a complex ball. *)
  val fromString : int -> string -> t option

  (* ---- Projections and predicates ---- *)

  (* `re z` returns the real component ball of `z`. *)
  val re : t -> RealBall.t

  (* `im z` returns the imaginary component ball of `z`. *)
  val im : t -> RealBall.t

  (* `conj z` returns the exact complex conjugate `re z - i * im z`. *)
  val conj : t -> t

  (* `neg z` returns the exact additive inverse `-z`. *)
  val neg : t -> t

  (* `isExact z` returns `true` iff both `re z` and `im z` are exact. *)
  val isExact : t -> bool

  (* `isFinite z` returns `true` iff both `re z` and `im z` are finite. *)
  val isFinite : t -> bool

  (* `isReal z` returns `true` iff `im z` is exact zero. *)
  val isReal : t -> bool

  (* `isZero z` returns `true` iff both `re z` and `im z` are exact zero. *)
  val isZero : t -> bool

  (* `containsZero z` returns `true` iff `0` belongs to both `re z` and `im z`. *)
  val containsZero : t -> bool

  (* `contains (outer, inner)` returns `true` iff `inner` is a subset of `outer`. *)
  val contains : t * t -> bool

  (* `overlaps (z, w)` returns `true` iff `z` and `w` share at least one complex point. *)
  val overlaps : t * t -> bool

  (* `relAccuracyBits z` returns certified relative accuracy bits of `z` against `|z|`. *)
  val relAccuracyBits : t -> int

  (* `trim z` trims insignificant trailing midpoint bits of both components while preserving containment. *)
  val trim : t -> t

  (* `addError (z, err)` widens both `re z` and `im z` radii upward by `err`. *)
  val addError : t * Mag.t -> t

  (* `addError2Exp (z, e)` widens both `re z` and `im z` radii upward by `2^e`. *)
  val addError2Exp : t * IntInf.int -> t

  (* ---- Certified three-valued predicates ---- *)

  (* `eq (z, w)` returns `SurelyTrue` iff both are exact and equal, `SurelyFalse` if disjoint, else `Unknown`. *)
  val eq : t * t -> RealBall.tri

  (* `ne (z, w)` returns `SurelyTrue` if disjoint, `SurelyFalse` if both exact and equal, else `Unknown`. *)
  val ne : t * t -> RealBall.tri

  (* `provablyNe (z, w)` returns `true` iff `z` and `w` are provably distinct. *)
  val provablyNe : t * t -> bool

  (* ---- Certified arithmetic ---- *)

  (* `add prec (z, w)` computes a certified enclosure of `z + w` at `prec` bits. *)
  val add : int -> t * t -> t

  (* `sub prec (z, w)` computes a certified enclosure of `z - w` at `prec` bits. *)
  val sub : int -> t * t -> t

  (* `mul prec (z, w)` computes a certified enclosure of `z * w` at `prec` bits. *)
  val mul : int -> t * t -> t

  (* `divide prec (z, w)` computes an overflow-safe certified enclosure of `z / w` (`indeterminate` if `0 in w`). *)
  val divide : int -> t * t -> t

  (* `inv prec z` computes a certified enclosure of `1 / z` (`indeterminate` if `0 in z`). *)
  val inv : int -> t -> t

  (* `sqr prec z` computes a certified enclosure of `z^2`. *)
  val sqr : int -> t -> t

  (* `mulI z` returns the exact product `i * z = (-im z) + i * (re z)`. *)
  val mulI : t -> t

  (* `divI z` returns the exact quotient `z / i = (im z) - i * (re z)`. *)
  val divI : t -> t

  (* `scale prec (s, z)` multiplies both components of `z` by real ball `s`. *)
  val scale : int -> RealBall.t * t -> t

  (* `mul2Exp (z, e)` scales both components of `z` exactly by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `powInt prec (z, n)` computes a certified enclosure of `z^n` for any integer `n`. *)
  val powInt : int -> t * IntInf.int -> t

  (* `abs prec z` computes an overflow-safe certified enclosure of `|z| = sqrt (re^2 + im^2)`. *)
  val abs : int -> t -> RealBall.t

  (* `absSq prec z` computes a certified enclosure of `|z|^2 = re^2 + im^2`. *)
  val absSq : int -> t -> RealBall.t

  (* `arg prec z` computes the principal argument in `(-pi, pi]`, widening across the cut `(-inf, 0]`. *)
  val arg : int -> t -> RealBall.t

  (* `sqrt prec z` computes the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`). *)
  val sqrt : int -> t -> t

  (* `rsqrt prec z` computes the principal reciprocal square root `1 / sqrt z`. *)
  val rsqrt : int -> t -> t

  (* `union prec (z, w)` returns the tightest rectangular complex ball enclosing both `z` and `w`. *)
  val union : int -> t * t -> t

  (* `intersect prec (z, w)` returns `SOME b` enclosing `z cap w` if they overlap, else `NONE`. *)
  val intersect : int -> t * t -> t option

  (* ---- Formatting and adaptive refinement ---- *)

  (* `toString {digits, mode} z` formats `z` using `mode` with up to `digits` decimal digits per part. *)
  val toString : {digits : int, mode : RealBall.fmt_mode} -> t -> string

  (* `toBallString (digits, z)` formats `z` in rectangular midpoint-radius notation. *)
  val toBallString : int * t -> string

  (* `pretty (digits, z)` builds a `Compiler.pretty` document for REPL display of `z`. *)
  val pretty : int * t -> Compiler.pretty

  (* `refine {initPrec, maxPrec} f ok` doubles precision from `initPrec` up to `maxPrec` until `ok (f p)` holds. *)
  val refine : {initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option
end
```

### 5. `lib/realinf/real_const_sig.sml` (`REAL_CONST`)

```sml
(* High-precision certified mathematical constants computed with asymptotically
   fast binary splitting and Brent-McMillan algorithms, cached monotonically by
   precision.

   Area: Mathematics *)
signature REAL_CONST =
sig
  (* `pi prec` computes a certified ball enclosing `pi` to `prec` bits via Chudnovsky binary splitting.

     Example: `RealBall.provablyGt (pi 64, RealBall.fromInt 3)` *)
  val pi : int -> RealBall.t

  (* `tau prec` computes a certified ball enclosing `2 * pi` to `prec` bits. *)
  val tau : int -> RealBall.t

  (* `halfPi prec` computes a certified ball enclosing `pi / 2` to `prec` bits. *)
  val halfPi : int -> RealBall.t

  (* `e prec` computes a certified ball enclosing Euler's number `e = exp 1` via binary splitting. *)
  val e : int -> RealBall.t

  (* `ln2 prec` computes a certified ball enclosing `ln 2` via Machin-type binary splitting. *)
  val ln2 : int -> RealBall.t

  (* `ln10 prec` computes a certified ball enclosing `ln 10` via Machin-type binary splitting. *)
  val ln10 : int -> RealBall.t

  (* `eulerGamma prec` computes Euler-Mascheroni's `gamma` via Brent-McMillan with Johansson's error bound. *)
  val eulerGamma : int -> RealBall.t

  (* `catalan prec` computes Catalan's constant `G` via binary splitting. *)
  val catalan : int -> RealBall.t

  (* `apery prec` computes Apery's constant `zeta(3)` via Amdeberhan-Zeilberger binary splitting. *)
  val apery : int -> RealBall.t

  (* `goldenRatio prec` computes the golden ratio `(1 + sqrt 5) / 2`. *)
  val goldenRatio : int -> RealBall.t

  (* `sqrt2 prec` computes `sqrt 2` to `prec` bits. *)
  val sqrt2 : int -> RealBall.t

  (* `sqrtPi prec` computes `sqrt pi` to `prec` bits. *)
  val sqrtPi : int -> RealBall.t

  (* `lnPi prec` computes `ln pi` to `prec` bits. *)
  val lnPi : int -> RealBall.t

  (* `glaisher prec` computes the Glaisher-Kinkelin constant `A = exp (1/12 - zeta'(-1))`. *)
  val glaisher : int -> RealBall.t

  (* `khinchin prec` computes Khinchin's constant `K_0` to `prec` bits. *)
  val khinchin : int -> RealBall.t

  (* `cachedPrec name` returns the highest cached precision in bits for constant `name`, or `0`. *)
  val cachedPrec : string -> int

  (* `clearCache ()` releases all cached high-precision constant balls to reclaim memory. *)
  val clearCache : unit -> unit
end
```

### 6. `lib/realinf/real_elem_sig.sml` (`REAL_ELEM`)

```sml
(* Rigorous real elementary functions on `RealBall.t` using range reduction,
   Paterson-Stockmeyer rectangular splitting, binary splitting, and AGM.

   Area: Mathematics *)
signature REAL_ELEM =
sig
  (* ---- Exponential, logarithmic, power and AGM ---- *)

  (* `exp prec x` computes a certified enclosure of `e^x` at `prec` bits.

     Example: `RealBall.containsInt (exp 64 RealBall.zero, IntInf.fromInt 1)` *)
  val exp : int -> RealBall.t -> RealBall.t

  (* `expm1 prec x` computes `e^x - 1` accurately without cancellation near zero. *)
  val expm1 : int -> RealBall.t -> RealBall.t

  (* `exp2 prec x` computes `2^x` at `prec` bits. *)
  val exp2 : int -> RealBall.t -> RealBall.t

  (* `exp10 prec x` computes `10^x` at `prec` bits. *)
  val exp10 : int -> RealBall.t -> RealBall.t

  (* `ln prec x` computes the natural logarithm `ln x` (`indeterminate` if `x` is not strictly positive). *)
  val ln : int -> RealBall.t -> RealBall.t

  (* `log1p prec x` computes `ln (1 + x)` accurately without cancellation near zero. *)
  val log1p : int -> RealBall.t -> RealBall.t

  (* `log2 prec x` computes the base-2 logarithm of `x`. *)
  val log2 : int -> RealBall.t -> RealBall.t

  (* `log10 prec x` computes the base-10 logarithm of `x`. *)
  val log10 : int -> RealBall.t -> RealBall.t

  (* `logBase prec (base, x)` computes `ln x / ln base`. *)
  val logBase : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `pow prec (x, y)` computes `x^y` for positive `x` (or exact integer `y`). *)
  val pow : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `agm prec (a, b)` computes the real arithmetic-geometric mean `AGM(a, b)` for non-negative `a`, `b`. *)
  val agm : int -> RealBall.t * RealBall.t -> RealBall.t

  (* ---- Trigonometric functions ---- *)

  (* `sin prec x` computes a certified enclosure of `sin x` (radians). *)
  val sin : int -> RealBall.t -> RealBall.t

  (* `cos prec x` computes a certified enclosure of `cos x` (radians). *)
  val cos : int -> RealBall.t -> RealBall.t

  (* `sinCos prec x` computes `(sin x, cos x)` simultaneously in one range reduction. *)
  val sinCos : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tan prec x` computes `tan x`, returning `indeterminate` if `x` encloses an odd multiple of `pi / 2`. *)
  val tan : int -> RealBall.t -> RealBall.t

  (* `cot prec x` computes `cot x = cos x / sin x`. *)
  val cot : int -> RealBall.t -> RealBall.t

  (* `sec prec x` computes `sec x = 1 / cos x`. *)
  val sec : int -> RealBall.t -> RealBall.t

  (* `csc prec x` computes `csc x = 1 / sin x`. *)
  val csc : int -> RealBall.t -> RealBall.t

  (* `sinPi prec x` computes `sin (pi * x)` exactly at integers and half-integers. *)
  val sinPi : int -> RealBall.t -> RealBall.t

  (* `cosPi prec x` computes `cos (pi * x)` exactly at integers and half-integers. *)
  val cosPi : int -> RealBall.t -> RealBall.t

  (* `sinCosPi prec x` computes `(sin (pi * x), cos (pi * x))` simultaneously. *)
  val sinCosPi : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tanPi prec x` computes `tan (pi * x)` exactly at integers. *)
  val tanPi : int -> RealBall.t -> RealBall.t

  (* `sinc prec x` computes the unnormalized cardinal sine `sin x / x` (`1` at `0`). *)
  val sinc : int -> RealBall.t -> RealBall.t

  (* `sincPi prec x` computes the normalized cardinal sine `sin (pi * x) / (pi * x)` (`1` at `0`). *)
  val sincPi : int -> RealBall.t -> RealBall.t

  (* ---- Inverse trigonometric functions ---- *)

  (* `asin prec x` computes `arcsin x` in `[-pi/2, pi/2]` (`indeterminate` if `x` leaves `[-1, 1]`). *)
  val asin : int -> RealBall.t -> RealBall.t

  (* `acos prec x` computes `arccos x` in `[0, pi]` accurately near `1`. *)
  val acos : int -> RealBall.t -> RealBall.t

  (* `atan prec x` computes `arctan x` in `(-pi/2, pi/2)`. *)
  val atan : int -> RealBall.t -> RealBall.t

  (* `atan2 prec (y, x)` computes the quadrant-aware angle in `(-pi, pi]`. *)
  val atan2 : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `acot prec x` computes `arccot x = atan (1 / x)` for positive `x` and principal DLMF convention. *)
  val acot : int -> RealBall.t -> RealBall.t

  (* `asec prec x` computes `arcsec x = acos (1 / x)` for `|x| >= 1`. *)
  val asec : int -> RealBall.t -> RealBall.t

  (* `acsc prec x` computes `arccsc x = asin (1 / x)` for `|x| >= 1`. *)
  val acsc : int -> RealBall.t -> RealBall.t

  (* ---- Hyperbolic and inverse hyperbolic functions ---- *)

  (* `sinh prec x` computes `sinh x = (e^x - e^(-x)) / 2`. *)
  val sinh : int -> RealBall.t -> RealBall.t

  (* `cosh prec x` computes `cosh x = (e^x + e^(-x)) / 2`. *)
  val cosh : int -> RealBall.t -> RealBall.t

  (* `sinhCosh prec x` computes `(sinh x, cosh x)` simultaneously. *)
  val sinhCosh : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tanh prec x` computes `tanh x` without overflow at large `|x|`. *)
  val tanh : int -> RealBall.t -> RealBall.t

  (* `coth prec x` computes `coth x = cosh x / sinh x`. *)
  val coth : int -> RealBall.t -> RealBall.t

  (* `sech prec x` computes `sech x = 1 / cosh x`. *)
  val sech : int -> RealBall.t -> RealBall.t

  (* `csch prec x` computes `csch x = 1 / sinh x`. *)
  val csch : int -> RealBall.t -> RealBall.t

  (* `asinh prec x` computes `arsinh x = ln (x + sqrt (x^2 + 1))`. *)
  val asinh : int -> RealBall.t -> RealBall.t

  (* `acosh prec x` computes `arcosh x` for `x >= 1`. *)
  val acosh : int -> RealBall.t -> RealBall.t

  (* `atanh prec x` computes `artanh x` for `x in (-1, 1)`. *)
  val atanh : int -> RealBall.t -> RealBall.t

  (* `acoth prec x` computes `arcoth x` for `|x| > 1`. *)
  val acoth : int -> RealBall.t -> RealBall.t

  (* `asech prec x` computes `arsech x` for `x in (0, 1]`. *)
  val asech : int -> RealBall.t -> RealBall.t

  (* `acsch prec x` computes `arcsch x` for `x <> 0`. *)
  val acsch : int -> RealBall.t -> RealBall.t
end
```

### 7. `lib/realinf/complex_elem_sig.sml` (`COMPLEX_ELEM`)

```sml
(* Rigorous complex elementary functions on `ComplexBall.t` following NIST DLMF
   and Kahan (1987) principal branch cuts, with certified branch-cut crossing
   detection.

   Area: Mathematics *)
signature COMPLEX_ELEM =
sig
  (* ---- Exponential, logarithmic, polar, power and AGM ---- *)

  (* `exp prec z` computes a certified enclosure of `e^z`.

     Example: `ComplexBall.contains (exp 64 ComplexBall.zero, ComplexBall.one)` *)
  val exp : int -> ComplexBall.t -> ComplexBall.t

  (* `expm1 prec z` computes `e^z - 1` accurately without cancellation near `0`. *)
  val expm1 : int -> ComplexBall.t -> ComplexBall.t

  (* `expPiI prec z` computes `e^(i * pi * z)` exactly at integers and half-integers. *)
  val expPiI : int -> ComplexBall.t -> ComplexBall.t

  (* `polar prec (r, theta)` constructs `r * (cos theta + i * sin theta)`. *)
  val polar : int -> RealBall.t * RealBall.t -> ComplexBall.t

  (* `ln prec z` computes the principal complex logarithm with branch cut along `(-inf, 0]`. *)
  val ln : int -> ComplexBall.t -> ComplexBall.t

  (* `log1p prec z` computes `ln (1 + z)` accurately near `0` with branch cut along `(-inf, -1]`. *)
  val log1p : int -> ComplexBall.t -> ComplexBall.t

  (* `pow prec (z, w)` computes the principal complex power `z^w = exp (w * ln z)`. *)
  val pow : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `powReal prec (z, p)` computes the principal complex power `z^p` for real exponent `p`. *)
  val powReal : int -> ComplexBall.t * RealBall.t -> ComplexBall.t

  (* `agm prec (a, b)` computes the optimal-sign complex arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* ---- Complex trigonometric functions ---- *)

  (* `sin prec z` computes the complex sine of `z`. *)
  val sin : int -> ComplexBall.t -> ComplexBall.t

  (* `cos prec z` computes the complex cosine of `z`. *)
  val cos : int -> ComplexBall.t -> ComplexBall.t

  (* `sinCos prec z` computes `(sin z, cos z)` simultaneously. *)
  val sinCos : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tan prec z` computes the complex tangent without overflow at large `|Im z|`. *)
  val tan : int -> ComplexBall.t -> ComplexBall.t

  (* `cot prec z` computes `cot z = cos z / sin z`. *)
  val cot : int -> ComplexBall.t -> ComplexBall.t

  (* `sec prec z` computes `sec z = 1 / cos z`. *)
  val sec : int -> ComplexBall.t -> ComplexBall.t

  (* `csc prec z` computes `csc z = 1 / sin z`. *)
  val csc : int -> ComplexBall.t -> ComplexBall.t

  (* `sinPi prec z` computes `sin (pi * z)` accurately at real integers and half-integers. *)
  val sinPi : int -> ComplexBall.t -> ComplexBall.t

  (* `cosPi prec z` computes `cos (pi * z)` accurately at real integers and half-integers. *)
  val cosPi : int -> ComplexBall.t -> ComplexBall.t

  (* `sinCosPi prec z` computes `(sin (pi * z), cos (pi * z))` simultaneously. *)
  val sinCosPi : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tanPi prec z` computes `tan (pi * z)`. *)
  val tanPi : int -> ComplexBall.t -> ComplexBall.t

  (* `sinc prec z` computes `sin z / z` (`1` at `0`). *)
  val sinc : int -> ComplexBall.t -> ComplexBall.t

  (* `sincPi prec z` computes `sin (pi * z) / (pi * z)` (`1` at `0`). *)
  val sincPi : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Complex inverse trigonometric functions ---- *)

  (* `asin prec z` computes principal complex `arcsin z` with cuts `(-inf, -1)` and `(1, +inf)`. *)
  val asin : int -> ComplexBall.t -> ComplexBall.t

  (* `acos prec z` computes principal complex `arccos z` with cuts `(-inf, -1)` and `(1, +inf)`. *)
  val acos : int -> ComplexBall.t -> ComplexBall.t

  (* `atan prec z` computes principal complex `arctan z` with cuts `(-i*inf, -i]` and `[i, +i*inf)`. *)
  val atan : int -> ComplexBall.t -> ComplexBall.t

  (* `acot prec z` computes principal complex `arccot z = atan (1 / z)`. *)
  val acot : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Complex hyperbolic and inverse hyperbolic functions ---- *)

  (* `sinh prec z` computes the complex hyperbolic sine of `z`. *)
  val sinh : int -> ComplexBall.t -> ComplexBall.t

  (* `cosh prec z` computes the complex hyperbolic cosine of `z`. *)
  val cosh : int -> ComplexBall.t -> ComplexBall.t

  (* `sinhCosh prec z` computes `(sinh z, cosh z)` simultaneously. *)
  val sinhCosh : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tanh prec z` computes the complex hyperbolic tangent without overflow at large `|Re z|`. *)
  val tanh : int -> ComplexBall.t -> ComplexBall.t

  (* `coth prec z` computes `coth z = cosh z / sinh z`. *)
  val coth : int -> ComplexBall.t -> ComplexBall.t

  (* `asinh prec z` computes principal complex `arsinh z` with cuts `(-i*inf, -i)` and `(i, +i*inf)`. *)
  val asinh : int -> ComplexBall.t -> ComplexBall.t

  (* `acosh prec z` computes principal complex `arcosh z` with cut `(-inf, 1)`. *)
  val acosh : int -> ComplexBall.t -> ComplexBall.t

  (* `atanh prec z` computes principal complex `artanh z` with cuts `(-inf, -1]` and `[1, +inf)`. *)
  val atanh : int -> ComplexBall.t -> ComplexBall.t
end
```

### 8. `lib/realinf/ball_series_sig.sml` (`BALL_SERIES`)

```sml
(* Truncated power series (automatic differentiation jets) and dense polynomials
   over `RealBall.t` and `ComplexBall.t`.

   Area: Mathematics *)
signature BALL_SERIES =
sig
  (* ---- Types ---- *)

  (* Truncated real power series `sum_{k = 0}^{n - 1} a_k x^k mod x^n`. *)
  type real_series

  (* Truncated complex power series `sum_{k = 0}^{n - 1} a_k z^k mod z^n`. *)
  type complex_series

  (* ---- Real power series and polynomials ---- *)

  (* Zero real series of truncation length `0`. *)
  val realZero : real_series

  (* `realConst c` builds the degree-0 real series `c`. *)
  val realConst : RealBall.t -> real_series

  (* `realVar x0` builds the linear jet `x0 + 1*t` for automatic differentiation at `x0`. *)
  val realVar : RealBall.t -> real_series

  (* `realFromList coeffs` builds a real series `[a_0, a_1, ..., a_{n-1}]`.

     Example: `realLength (realFromList [RealBall.one, RealBall.zero]) = 2` *)
  val realFromList : RealBall.t list -> real_series

  (* `realToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`. *)
  val realToList : real_series -> RealBall.t list

  (* `realLength s` returns the truncation length `n` of `s`. *)
  val realLength : real_series -> int

  (* `realCoeff (s, k)` returns coefficient `a_k`, or `RealBall.zero` if `k >= realLength s`. *)
  val realCoeff : real_series * int -> RealBall.t

  (* `realTruncate (n, s)` truncates `s` to length `min (n, realLength s)`. *)
  val realTruncate : int * real_series -> real_series

  (* `realAdd prec (a, b)` computes `a + b` over `RealBall.t`. *)
  val realAdd : int -> real_series * real_series -> real_series

  (* `realSub prec (a, b)` computes `a - b` over `RealBall.t`. *)
  val realSub : int -> real_series * real_series -> real_series

  (* `realNeg a` negates every coefficient of `a`. *)
  val realNeg : real_series -> real_series

  (* `realScale prec (c, a)` scales every coefficient of `a` by `c`. *)
  val realScale : int -> RealBall.t * real_series -> real_series

  (* `realMul prec (n, a, b)` computes `a * b mod x^n` using schoolbook/Karatsuba multiplication. *)
  val realMul : int -> int * real_series * real_series -> real_series

  (* `realInv prec (n, a)` computes `1 / a mod x^n` via Newton series inversion. *)
  val realInv : int -> int * real_series -> real_series

  (* `realDivide prec (n, a, b)` computes `a / b mod x^n`. *)
  val realDivide : int -> int * real_series * real_series -> real_series

  (* `realDeriv prec a` computes the formal derivative `a'(x)`. *)
  val realDeriv : int -> real_series -> real_series

  (* `realIntegral prec a` computes the formal antiderivative `integral_0^x a(t) dt`. *)
  val realIntegral : int -> real_series -> real_series

  (* `realCompose prec (n, f, g)` computes `f (g (x)) mod x^n` (requires `g(0) = 0` or finite `f`). *)
  val realCompose : int -> int * real_series * real_series -> real_series

  (* `realRevert prec (n, f)` computes the compositional inverse `f^(-1)(x) mod x^n` (`f(0)=0`, `f'(0)<>0`). *)
  val realRevert : int -> int * real_series -> real_series

  (* `realSqrt prec (n, a)` computes `sqrt (a(x)) mod x^n` via Newton iteration. *)
  val realSqrt : int -> int * real_series -> real_series

  (* `realExp prec (n, a)` computes `exp (a(x)) mod x^n` via Newton iteration. *)
  val realExp : int -> int * real_series -> real_series

  (* `realLn prec (n, a)` computes `ln (a(x)) mod x^n`. *)
  val realLn : int -> int * real_series -> real_series

  (* `realSinCos prec (n, a)` computes `(sin (a(x)), cos (a(x))) mod x^n`. *)
  val realSinCos : int -> int * real_series -> real_series * real_series

  (* `realAtan prec (n, a)` computes `atan (a(x)) mod x^n`. *)
  val realAtan : int -> int * real_series -> real_series

  (* `realEval prec (p, x)` evaluates polynomial `p` at `x` via Horner / Paterson-Stockmeyer splitting. *)
  val realEval : int -> real_series * RealBall.t -> RealBall.t

  (* `realEvalDeriv prec (p, x)` evaluates `(p(x), p'(x))` simultaneously. *)
  val realEvalDeriv : int -> real_series * RealBall.t -> RealBall.t * RealBall.t

  (* ---- Complex power series and polynomials ---- *)

  (* Zero complex series of truncation length `0`. *)
  val complexZero : complex_series

  (* `complexConst c` builds the degree-0 complex series `c`. *)
  val complexConst : ComplexBall.t -> complex_series

  (* `complexVar z0` builds the linear jet `z0 + 1*t` for complex automatic differentiation at `z0`. *)
  val complexVar : ComplexBall.t -> complex_series

  (* `complexFromList coeffs` builds a complex series `[a_0, a_1, ..., a_{n-1}]`. *)
  val complexFromList : ComplexBall.t list -> complex_series

  (* `complexToList s` extracts the coefficient list `[a_0, ..., a_{n-1}]`. *)
  val complexToList : complex_series -> ComplexBall.t list

  (* `complexLength s` returns the truncation length `n` of `s`. *)
  val complexLength : complex_series -> int

  (* `complexCoeff (s, k)` returns coefficient `a_k`, or `ComplexBall.zero` if `k >= complexLength s`. *)
  val complexCoeff : complex_series * int -> ComplexBall.t

  (* `complexTruncate (n, s)` truncates `s` to length `min (n, complexLength s)`. *)
  val complexTruncate : int * complex_series -> complex_series

  (* `complexAdd prec (a, b)` computes `a + b` over `ComplexBall.t`. *)
  val complexAdd : int -> complex_series * complex_series -> complex_series

  (* `complexSub prec (a, b)` computes `a - b` over `ComplexBall.t`. *)
  val complexSub : int -> complex_series * complex_series -> complex_series

  (* `complexNeg a` negates every coefficient of `a`. *)
  val complexNeg : complex_series -> complex_series

  (* `complexScale prec (c, a)` scales every coefficient of `a` by `c`. *)
  val complexScale : int -> ComplexBall.t * complex_series -> complex_series

  (* `complexMul prec (n, a, b)` computes `a * b mod z^n`. *)
  val complexMul : int -> int * complex_series * complex_series -> complex_series

  (* `complexInv prec (n, a)` computes `1 / a mod z^n` via Newton iteration. *)
  val complexInv : int -> int * complex_series -> complex_series

  (* `complexDivide prec (n, a, b)` computes `a / b mod z^n`. *)
  val complexDivide : int -> int * complex_series * complex_series -> complex_series

  (* `complexDeriv prec a` computes the formal derivative `a'(z)`. *)
  val complexDeriv : int -> complex_series -> complex_series

  (* `complexIntegral prec a` computes the formal antiderivative `integral_0^z a(t) dt`. *)
  val complexIntegral : int -> complex_series -> complex_series

  (* `complexCompose prec (n, f, g)` computes `f (g (z)) mod z^n`. *)
  val complexCompose : int -> int * complex_series * complex_series -> complex_series

  (* `complexRevert prec (n, f)` computes the compositional inverse `f^(-1)(z) mod z^n`. *)
  val complexRevert : int -> int * complex_series -> complex_series

  (* `complexSqrt prec (n, a)` computes `sqrt (a(z)) mod z^n`. *)
  val complexSqrt : int -> int * complex_series -> complex_series

  (* `complexExp prec (n, a)` computes `exp (a(z)) mod z^n`. *)
  val complexExp : int -> int * complex_series -> complex_series

  (* `complexLn prec (n, a)` computes `ln (a(z)) mod z^n`. *)
  val complexLn : int -> int * complex_series -> complex_series

  (* `complexSinCos prec (n, a)` computes `(sin (a(z)), cos (a(z))) mod z^n`. *)
  val complexSinCos : int -> int * complex_series -> complex_series * complex_series

  (* `complexAtan prec (n, a)` computes `atan (a(z)) mod z^n`. *)
  val complexAtan : int -> int * complex_series -> complex_series

  (* `complexEval prec (p, z)` evaluates complex polynomial `p` at `z`. *)
  val complexEval : int -> complex_series * ComplexBall.t -> ComplexBall.t

  (* `complexEvalDeriv prec (p, z)` evaluates `(p(z), p'(z))` simultaneously. *)
  val complexEvalDeriv : int -> complex_series * ComplexBall.t -> ComplexBall.t * ComplexBall.t
end
```

### 9. `lib/realinf/special_ball_sig.sml` (`SPECIAL_BALL`)

```sml
(* Rigorous real and complex special mathematical functions on `RealBall.t` and
   `ComplexBall.t` with mathematically proven truncation and asymptotic bounds.

   Area: Mathematics *)
signature SPECIAL_BALL =
sig
  (* ---- Bernoulli, Gamma, Beta and combinatorial functions ---- *)

  (* `bernoulliRat n` computes the exact `n`-th Bernoulli number `B_n` (`B_1 = -1/2`).

     Raises: `Domain` if `n < 0`.

     Example: `Rational.toString (bernoulliRat 2) = "1/6"` *)
  val bernoulliRat : int -> Rational.t

  (* `bernoulli prec n` encloses `B_n` as a `RealBall.t` at `prec` bits. *)
  val bernoulli : int -> int -> RealBall.t

  (* `gammaReal prec x` computes real Euler `Gamma(x)` via Stirling + Spira/Johansson bound. *)
  val gammaReal : int -> RealBall.t -> RealBall.t

  (* `gammaComplex prec z` computes complex `Gamma(z)` via recurrence, reflection, and Stirling. *)
  val gammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `rgammaReal prec x` computes the entire reciprocal gamma function `1 / Gamma(x)`. *)
  val rgammaReal : int -> RealBall.t -> RealBall.t

  (* `rgammaComplex prec z` computes the entire complex reciprocal gamma function `1 / Gamma(z)`. *)
  val rgammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `lgammaReal prec x` computes `ln (Gamma(x))` for positive real `x`. *)
  val lgammaReal : int -> RealBall.t -> RealBall.t

  (* `lgammaComplex prec z` computes the principal branch of `ln Gamma(z)` (DLMF cut `(-inf, 0]`). *)
  val lgammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `digammaReal prec x` computes the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`. *)
  val digammaReal : int -> RealBall.t -> RealBall.t

  (* `digammaComplex prec z` computes complex `psi(z) = Gamma'(z) / Gamma(z)`. *)
  val digammaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `polygammaReal prec (n, x)` computes `psi^(n)(x)` for integer order `n >= 0`. *)
  val polygammaReal : int -> int * RealBall.t -> RealBall.t

  (* `polygammaComplex prec (n, z)` computes complex `psi^(n)(z)` for integer order `n >= 0`. *)
  val polygammaComplex : int -> int * ComplexBall.t -> ComplexBall.t

  (* `betaReal prec (a, b)` computes Euler's beta function `Gamma(a) * Gamma(b) / Gamma(a + b)`. *)
  val betaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `betaComplex prec (a, b)` computes complex `B(a, b) = Gamma(a) * Gamma(b) / Gamma(a + b)`. *)
  val betaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `lbetaReal prec (a, b)` computes `ln B(a, b)` for positive `a` and `b`. *)
  val lbetaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `factorial prec n` computes `n!` as a `RealBall.t` (`n >= 0`). *)
  val factorial : int -> int -> RealBall.t

  (* `risingFactorialReal prec (x, n)` computes Pochhammer `(x)_n = Gamma(x + n) / Gamma(x)`. *)
  val risingFactorialReal : int -> RealBall.t * int -> RealBall.t

  (* `risingFactorialComplex prec (z, n)` computes complex Pochhammer `(z)_n`. *)
  val risingFactorialComplex : int -> ComplexBall.t * int -> ComplexBall.t

  (* `binomialReal prec (x, k)` computes generalized binomial coefficient `C(x, k)` (`k >= 0`). *)
  val binomialReal : int -> RealBall.t * int -> RealBall.t

  (* `lowerGammaReal prec (s, x)` computes the lower incomplete gamma `gamma(s, x)`. *)
  val lowerGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `lowerGammaComplex prec (s, z)` computes complex lower incomplete gamma `gamma(s, z)`. *)
  val lowerGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `upperGammaReal prec (s, x)` computes the upper incomplete gamma `Gamma(s, x)`. *)
  val upperGammaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `upperGammaComplex prec (s, z)` computes complex upper incomplete gamma `Gamma(s, z)`. *)
  val upperGammaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `regGammaP prec (a, x)` computes regularized lower incomplete gamma `P(a, x) = gamma(a, x) / Gamma(a)`. *)
  val regGammaP : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `regGammaQ prec (a, x)` computes regularized upper incomplete gamma `Q(a, x) = Gamma(a, x) / Gamma(a)`. *)
  val regGammaQ : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `regBetaI prec (a, b, x)` computes regularized incomplete beta `I_x(a, b)` for `a, b > 0`, `x in [0, 1]`. *)
  val regBetaI : int -> RealBall.t * RealBall.t * RealBall.t -> RealBall.t

  (* ---- Error, Fresnel, exponential and trigonometric integrals ---- *)

  (* `erfReal prec x` computes the real Gauss error function `erf x`. *)
  val erfReal : int -> RealBall.t -> RealBall.t

  (* `erfComplex prec z` computes the entire complex error function `erf z`. *)
  val erfComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfcReal prec x` computes `1 - erf x` accurately in the tails. *)
  val erfcReal : int -> RealBall.t -> RealBall.t

  (* `erfcComplex prec z` computes complex `erfc z = 1 - erf z`. *)
  val erfcComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfiReal prec x` computes the real imaginary error function `-i * erf (i * x)`. *)
  val erfiReal : int -> RealBall.t -> RealBall.t

  (* `erfiComplex prec z` computes complex `erfi z = -i * erf (i * z)`. *)
  val erfiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `erfinv prec y` computes the inverse error function on `(-1, 1)` with certified bracketing. *)
  val erfinv : int -> RealBall.t -> RealBall.t

  (* `erfcinv prec y` computes the inverse complementary error function on `(0, 2)`. *)
  val erfcinv : int -> RealBall.t -> RealBall.t

  (* `fresnelS prec x` computes the normalized Fresnel sine integral `S(x)`. *)
  val fresnelS : int -> RealBall.t -> RealBall.t

  (* `fresnelC prec x` computes the normalized Fresnel cosine integral `C(x)`. *)
  val fresnelC : int -> RealBall.t -> RealBall.t

  (* `expIntEi prec x` computes the Cauchy principal value exponential integral `Ei(x)`. *)
  val expIntEi : int -> RealBall.t -> RealBall.t

  (* `expIntE1 prec z` computes the principal complex exponential integral `E_1(z)`. *)
  val expIntE1 : int -> ComplexBall.t -> ComplexBall.t

  (* `expIntEn prec (n, z)` computes the generalized exponential integral `E_n(z)` (`n >= 0`). *)
  val expIntEn : int -> int * ComplexBall.t -> ComplexBall.t

  (* `logIntLi prec x` computes the logarithmic integral `li(x) = Ei(ln x)` for `x > 0`, `x <> 1`. *)
  val logIntLi : int -> RealBall.t -> RealBall.t

  (* `sinIntSi prec x` computes the sine integral `Si(x) = integral_0^x (sin t / t) dt`. *)
  val sinIntSi : int -> RealBall.t -> RealBall.t

  (* `cosIntCi prec x` computes the cosine integral `Ci(x)` for `x > 0`. *)
  val cosIntCi : int -> RealBall.t -> RealBall.t

  (* `sinhIntShi prec x` computes the hyperbolic sine integral `Shi(x)`. *)
  val sinhIntShi : int -> RealBall.t -> RealBall.t

  (* `coshIntChi prec x` computes the hyperbolic cosine integral `Chi(x)` for `x > 0`. *)
  val coshIntChi : int -> RealBall.t -> RealBall.t

  (* ---- Zeta, Hurwitz zeta, Dirichlet eta and polylogarithms ---- *)

  (* `zetaReal prec s` computes the real Riemann zeta function `zeta(s)` via Euler-Maclaurin. *)
  val zetaReal : int -> RealBall.t -> RealBall.t

  (* `zetaComplex prec s` computes the complex Riemann zeta function `zeta(s)` across all of C. *)
  val zetaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `hurwitzZetaReal prec (s, a)` computes the real Hurwitz zeta function `zeta(s, a)`. *)
  val hurwitzZetaReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `hurwitzZetaComplex prec (s, a)` computes the complex Hurwitz zeta function `zeta(s, a)`. *)
  val hurwitzZetaComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `dirichletEtaReal prec s` computes the entire Dirichlet eta function `(1 - 2^(1 - s)) * zeta(s)`. *)
  val dirichletEtaReal : int -> RealBall.t -> RealBall.t

  (* `dirichletEtaComplex prec s` computes the complex Dirichlet eta function `eta(s)`. *)
  val dirichletEtaComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `polylogReal prec (s, x)` computes the real polylogarithm `Li_s(x)` for `x < 1`. *)
  val polylogReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `polylogComplex prec (s, z)` computes the principal complex polylogarithm `Li_s(z)` (cut `[1, +inf)`). *)
  val polylogComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `clausen prec x` computes the Clausen function `Cl_2(x) = Im(Li_2(e^(i * x)))`. *)
  val clausen : int -> RealBall.t -> RealBall.t

  (* ---- Bessel and Airy functions ---- *)

  (* `besselJReal prec (nu, x)` computes the real Bessel function of the first kind `J_nu(x)`. *)
  val besselJReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselJComplex prec (nu, z)` computes complex `J_nu(z)`. *)
  val besselJComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselYReal prec (nu, x)` computes the real Bessel function of the second kind `Y_nu(x)`. *)
  val besselYReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselYComplex prec (nu, z)` computes complex `Y_nu(z)`. *)
  val besselYComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselIReal prec (nu, x)` computes the modified Bessel function of the first kind `I_nu(x)`. *)
  val besselIReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselIComplex prec (nu, z)` computes complex `I_nu(z)`. *)
  val besselIComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `besselKReal prec (nu, x)` computes the modified Bessel function of the second kind `K_nu(x)`. *)
  val besselKReal : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `besselKComplex prec (nu, z)` computes complex `K_nu(z)`. *)
  val besselKComplex : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `airyAiReal prec x` computes the real Airy function `Ai(x)`. *)
  val airyAiReal : int -> RealBall.t -> RealBall.t

  (* `airyAiComplex prec z` computes the entire complex Airy function `Ai(z)`. *)
  val airyAiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyBiReal prec x` computes the real Airy function `Bi(x)`. *)
  val airyBiReal : int -> RealBall.t -> RealBall.t

  (* `airyBiComplex prec z` computes the entire complex Airy function `Bi(z)`. *)
  val airyBiComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyAiPrimeReal prec x` computes the real derivative `Ai'(x)`. *)
  val airyAiPrimeReal : int -> RealBall.t -> RealBall.t

  (* `airyAiPrimeComplex prec z` computes complex `Ai'(z)`. *)
  val airyAiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t

  (* `airyBiPrimeReal prec x` computes the real derivative `Bi'(x)`. *)
  val airyBiPrimeReal : int -> RealBall.t -> RealBall.t

  (* `airyBiPrimeComplex prec z` computes complex `Bi'(z)`. *)
  val airyBiPrimeComplex : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Orthogonal polynomials and hypergeometric functions ---- *)

  (* `chebyshevT prec (n, x)` computes the Chebyshev polynomial of the first kind `T_n(x)`. *)
  val chebyshevT : int -> int * RealBall.t -> RealBall.t

  (* `chebyshevU prec (n, x)` computes the Chebyshev polynomial of the second kind `U_n(x)`. *)
  val chebyshevU : int -> int * RealBall.t -> RealBall.t

  (* `legendreP prec (n, x)` computes the Legendre polynomial `P_n(x)` (`n >= 0`). *)
  val legendreP : int -> int * RealBall.t -> RealBall.t

  (* `legendreQ prec (n, x)` computes the Legendre function of the second kind `Q_n(x)` on `(-1, 1)`. *)
  val legendreQ : int -> int * RealBall.t -> RealBall.t

  (* `hermiteH prec (n, x)` computes the physicist's Hermite polynomial `H_n(x)` (`n >= 0`). *)
  val hermiteH : int -> int * RealBall.t -> RealBall.t

  (* `laguerreL prec (n, alpha, x)` computes the generalized Laguerre polynomial `L_n^(alpha)(x)`. *)
  val laguerreL : int -> int * RealBall.t * RealBall.t -> RealBall.t

  (* `jacobiP prec (n, alpha, beta, x)` computes the Jacobi polynomial `P_n^(alpha, beta)(x)`. *)
  val jacobiP : int -> int * RealBall.t * RealBall.t * RealBall.t -> RealBall.t

  (* `gegenbauerC prec (n, lambda, x)` computes the Gegenbauer ultraspherical polynomial `C_n^(lambda)(x)`. *)
  val gegenbauerC : int -> int * RealBall.t * RealBall.t -> RealBall.t

  (* `hypergeom0F1 prec (b, z)` computes the confluent hypergeometric limit function `0F1(; b; z)`. *)
  val hypergeom0F1 : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeom1F1 prec (a, b, z)` computes Kummer's confluent hypergeometric function `1F1(a; b; z)`. *)
  val hypergeom1F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeom2F1 prec (a, b, c, z)` computes Gauss's hypergeometric function `2F1(a, b; c; z)` with analytic continuation. *)
  val hypergeom2F1 : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `hypergeomPFQ prec (aList, bList, z)` computes generalized `pFq(a_1..a_p; b_1..b_q; z)` on its convergence disk. *)
  val hypergeomPFQ : int -> ComplexBall.t list * ComplexBall.t list * ComplexBall.t -> ComplexBall.t

  (* ---- Elliptic integrals, Jacobi theta and Weierstrass elliptic functions ---- *)

  (* `ellipticK prec m` computes the complete elliptic integral of the first kind `K(m)` via AGM. *)
  val ellipticK : int -> ComplexBall.t -> ComplexBall.t

  (* `ellipticE prec m` computes the complete elliptic integral of the second kind `E(m)` via AGM. *)
  val ellipticE : int -> ComplexBall.t -> ComplexBall.t

  (* `ellipticPi prec (n, m)` computes the complete elliptic integral of the third kind `Pi(n, m)`. *)
  val ellipticPi : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRF prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_F(x, y, z)`. *)
  val carlsonRF : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRD prec (x, y, z)` computes Carlson's symmetric elliptic integral `R_D(x, y, z)`. *)
  val carlsonRD : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `carlsonRJ prec (x, y, z, p)` computes Carlson's symmetric elliptic integral `R_J(x, y, z, p)`. *)
  val carlsonRJ : int -> ComplexBall.t * ComplexBall.t * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `jacobiTheta prec (z, tau)` computes `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` with `Im tau > 0`. *)
  val jacobiTheta : int -> ComplexBall.t * ComplexBall.t ->
                    {t1 : ComplexBall.t, t2 : ComplexBall.t, t3 : ComplexBall.t, t4 : ComplexBall.t}

  (* `weierstrassInvariants prec tau` computes lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z` (`Im tau > 0`). *)
  val weierstrassInvariants : int -> ComplexBall.t ->
                              {g2 : ComplexBall.t, g3 : ComplexBall.t, delta : ComplexBall.t}

  (* `weierstrassP prec (z, tau)` computes Weierstrass elliptic function `wp(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassP : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassPPrime prec (z, tau)` computes the derivative `wp'(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassPPrime : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassZeta prec (z, tau)` computes the Weierstrass zeta function `zeta_W(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassZeta : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `weierstrassSigma prec (z, tau)` computes the entire Weierstrass sigma function `sigma(z; 1, tau)` (`Im tau > 0`). *)
  val weierstrassSigma : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* ---- Lambert W function ---- *)

  (* `lambertWReal prec (branch, x)` computes real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`). *)
  val lambertWReal : int -> int * RealBall.t -> RealBall.t

  (* `lambertWComplex prec (branch, z)` computes complex Lambert `W_k(z)` certified by Krawczyk iteration. *)
  val lambertWComplex : int -> int * ComplexBall.t -> ComplexBall.t
end
```

### 10. `lib/realinf/ball_linalg_sig.sml` (`BALL_LINALG`)

```sml
(* Certified arbitrary-precision real and complex dense linear algebra, plus
   arbitrary-precision LLL lattice reduction and PSLQ integer-relation finding.

   Area: Mathematics *)
signature BALL_LINALG =
sig
  (* ---- Types and exceptions ---- *)

  (* Certified dense matrix over `RealBall.t`. *)
  type real_mat

  (* Certified dense matrix over `ComplexBall.t`. *)
  type complex_mat

  (* Raised on dimension mismatch, out-of-bounds indices, or `maxMatrixDim` budget exceeded. *)
  exception LinAlgError of string

  (* Default maximum matrix dimension (`512`) to prevent quadratic/cubic DoS allocation. *)
  val maxMatrixDim : int

  (* ---- Real dense matrices ---- *)

  (* `realMat rows` constructs a real ball matrix from non-empty rectangular row lists.

     Raises: `LinAlgError` on empty input, ragged rows, or dimension exceeding `maxMatrixDim`.

     Example: `realRows (realIdentity 3) = 3 andalso realCols (realIdentity 3) = 3` *)
  val realMat : RealBall.t list list -> real_mat

  (* `realIdentity n` constructs the `n x n` exact real identity matrix. *)
  val realIdentity : int -> real_mat

  (* `realZero (m, n)` constructs the `m x n` exact zero matrix. *)
  val realZero : int * int -> real_mat

  (* `realRows a` returns the number of rows of `a`. *)
  val realRows : real_mat -> int

  (* `realCols a` returns the number of columns of `a`. *)
  val realCols : real_mat -> int

  (* `realSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed).

     Raises: `LinAlgError` if `(r, c)` is out of bounds. *)
  val realSub : real_mat * int * int -> RealBall.t

  (* `realToLists a` extracts the row-major entries of `a`. *)
  val realToLists : real_mat -> RealBall.t list list

  (* `realTranspose a` returns the transpose `a^T`. *)
  val realTranspose : real_mat -> real_mat

  (* `realFrobeniusNorm prec a` computes a certified enclosure of the Frobenius norm `||a||_F`. *)
  val realFrobeniusNorm : int -> real_mat -> RealBall.t

  (* `realInfNorm prec a` computes a certified enclosure of the infinity operator norm `||a||_inf`. *)
  val realInfNorm : int -> real_mat -> RealBall.t

  (* `realAdd prec (a, b)` computes `a + b`. *)
  val realAdd : int -> real_mat * real_mat -> real_mat

  (* `realSubMat prec (a, b)` computes `a - b`. *)
  val realSubMat : int -> real_mat * real_mat -> real_mat

  (* `realScale prec (s, a)` scales every entry of `a` by `s`. *)
  val realScale : int -> RealBall.t * real_mat -> real_mat

  (* `realMul prec (a, b)` computes the certified matrix product `a * b`. *)
  val realMul : int -> real_mat * real_mat -> real_mat

  (* `realPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`. *)
  val realPow : int -> real_mat * int -> real_mat

  (* `realTrace prec a` computes the trace of square matrix `a`. *)
  val realTrace : int -> real_mat -> RealBall.t

  (* `realLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero. *)
  val realLu : int -> real_mat -> {perm : int list, l : real_mat, u : real_mat, sign : int} option

  (* `realSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`. *)
  val realSolve : int -> real_mat * real_mat -> real_mat option

  (* `realInv prec a` computes the verified inverse `a^(-1)`, or `NONE` if nonsingularity cannot be certified. *)
  val realInv : int -> real_mat -> real_mat option

  (* `realDet prec a` computes a certified enclosure of `det(a)`. *)
  val realDet : int -> real_mat -> RealBall.t

  (* `realCharPoly prec a` computes the characteristic polynomial `det(x * I - a)` as a `BallSeries.real_series`. *)
  val realCharPoly : int -> real_mat -> BallSeries.real_series

  (* `realQr prec a` computes certified Householder factorization `a = Q * R`. *)
  val realQr : int -> real_mat -> {q : real_mat, r : real_mat}

  (* `realCholesky prec a` computes lower-triangular `L` with `a = L * L^T`, or `NONE` if not provably SPD. *)
  val realCholesky : int -> real_mat -> real_mat option

  (* `realExpMat prec a` computes the certified matrix exponential `exp(a)` via scaling and squaring. *)
  val realExpMat : int -> real_mat -> real_mat

  (* `realEigenvaluesSym prec a` computes certified enclosures of all eigenvalues of symmetric matrix `a`. *)
  val realEigenvaluesSym : int -> real_mat -> RealBall.t list

  (* ---- Complex dense matrices ---- *)

  (* `complexMat rows` constructs a complex ball matrix from non-empty rectangular row lists. *)
  val complexMat : ComplexBall.t list list -> complex_mat

  (* `complexIdentity n` constructs the `n x n` exact complex identity matrix. *)
  val complexIdentity : int -> complex_mat

  (* `complexZero (m, n)` constructs the `m x n` exact complex zero matrix. *)
  val complexZero : int * int -> complex_mat

  (* `complexRows a` returns the number of rows of `a`. *)
  val complexRows : complex_mat -> int

  (* `complexCols a` returns the number of columns of `a`. *)
  val complexCols : complex_mat -> int

  (* `complexSub (a, r, c)` returns entry `(r, c)` of `a` (0-indexed). *)
  val complexSub : complex_mat * int * int -> ComplexBall.t

  (* `complexToLists a` extracts the row-major entries of `a`. *)
  val complexToLists : complex_mat -> ComplexBall.t list list

  (* `complexTranspose a` returns the transpose `a^T`. *)
  val complexTranspose : complex_mat -> complex_mat

  (* `complexConjTranspose a` returns the Hermitian conjugate transpose `a^H`. *)
  val complexConjTranspose : complex_mat -> complex_mat

  (* `complexFrobeniusNorm prec a` computes a certified enclosure of `||a||_F`. *)
  val complexFrobeniusNorm : int -> complex_mat -> RealBall.t

  (* `complexInfNorm prec a` computes a certified enclosure of `||a||_inf`. *)
  val complexInfNorm : int -> complex_mat -> RealBall.t

  (* `complexAdd prec (a, b)` computes `a + b`. *)
  val complexAdd : int -> complex_mat * complex_mat -> complex_mat

  (* `complexSubMat prec (a, b)` computes `a - b`. *)
  val complexSubMat : int -> complex_mat * complex_mat -> complex_mat

  (* `complexScale prec (s, a)` scales every entry of `a` by `s`. *)
  val complexScale : int -> ComplexBall.t * complex_mat -> complex_mat

  (* `complexMul prec (a, b)` computes the certified complex matrix product `a * b`. *)
  val complexMul : int -> complex_mat * complex_mat -> complex_mat

  (* `complexPow prec (a, n)` computes `a^n` for square `a` and `n >= 0`. *)
  val complexPow : int -> complex_mat * int -> complex_mat

  (* `complexTrace prec a` computes the trace of square matrix `a`. *)
  val complexTrace : int -> complex_mat -> ComplexBall.t

  (* `complexLu prec a` computes partial-pivot `P * a = L * U`, or `NONE` if a pivot cannot be proven nonzero. *)
  val complexLu : int -> complex_mat -> {perm : int list, l : complex_mat, u : complex_mat, sign : int} option

  (* `complexSolve prec (a, b)` solves `a * X = b` via Rump's verified Krawczyk residual refinement, or `NONE`. *)
  val complexSolve : int -> complex_mat * complex_mat -> complex_mat option

  (* `complexInv prec a` computes the verified inverse `a^(-1)`, or `NONE`. *)
  val complexInv : int -> complex_mat -> complex_mat option

  (* `complexDet prec a` computes a certified enclosure of `det(a)`. *)
  val complexDet : int -> complex_mat -> ComplexBall.t

  (* `complexCharPoly prec a` computes `det(z * I - a)` as a `BallSeries.complex_series`. *)
  val complexCharPoly : int -> complex_mat -> BallSeries.complex_series

  (* `complexQr prec a` computes certified complex Householder factorization `a = Q * R`. *)
  val complexQr : int -> complex_mat -> {q : complex_mat, r : complex_mat}

  (* `complexCholesky prec a` computes lower-triangular `L` with `a = L * L^H`, or `NONE` if not provably HPD. *)
  val complexCholesky : int -> complex_mat -> complex_mat option

  (* `complexExpMat prec a` computes the certified complex matrix exponential `exp(a)`. *)
  val complexExpMat : int -> complex_mat -> complex_mat

  (* `complexEigenvalues prec a` computes certified eigenvalue enclosures of square matrix `a`. *)
  val complexEigenvalues : int -> complex_mat -> ComplexBall.t list

  (* ---- Arbitrary-precision lattice reduction and integer relations ---- *)

  (* `lllReduce {prec, delta} basis` computes a certified unimodular `delta`-LLL reduced basis of integer rows.

     Raises: `LinAlgError` if `delta` is not in `(1/4, 1)` or `basis` is ragged. *)
  val lllReduce : {prec : int, delta : Rational.t} -> IntInf.int list list -> IntInf.int list list

  (* `pslq {prec, maxSteps, maxCoeffBits} xs` searches for a nonzero integer vector `m` with `sum m_i x_i = 0`. *)
  val pslq : {prec : int, maxSteps : int, maxCoeffBits : int} -> RealBall.t list -> IntInf.int list option
end
```

### 11. `lib/realinf/ball_calc_sig.sml` (`BALL_CALC`)

```sml
(* Certified arbitrary-precision numerical calculus: adaptive Gauss-Legendre
   and tanh-sinh quadrature, Euler-Maclaurin summation, interval Newton /
   Krawczyk root finding, and exact-polynomial root isolation and polishing.

   Area: Mathematics *)
signature BALL_CALC =
sig
  (* ---- Configuration types ---- *)

  (* Resource and accuracy options for certified numerical quadrature. *)
  type quad_opts = {
    prec : int,
    relTolBits : int,
    absTolBits : int,
    maxEvals : int,
    maxDepth : int
  }

  (* Resource and accuracy options for certified root finding and polishing. *)
  type root_opts = {
    prec : int,
    tolBits : int,
    maxIters : int
  }

  (* Outcome of certified root isolation / polishing. *)
  datatype 'a root_result =
      UniqueRoot of 'a    (* Certified existence and uniqueness of a simple root inside the ball. *)
    | Uncertified of 'a   (* Enclosing ball narrowed to budget without a uniqueness proof. *)
    | NoRoot              (* Proven that no root lies in the initial search region. *)

  (* Default quadrature options (`prec = 128`, `relTolBits = 100`, `absTolBits = 100`, `maxEvals = 16384`, `maxDepth = 16`). *)
  val defaultQuadOpts : quad_opts

  (* Default root-finding options (`prec = 128`, `tolBits = 100`, `maxIters = 128`). *)
  val defaultRootOpts : root_opts

  (* ---- Certified quadrature and summation ---- *)

  (* `integrateReal opts (f, a, b)` computes a certified enclosure of `integral_a^b f(t) dt` via Gauss-Legendre.

     The integrand `f` accepts a `ComplexBall.t` so Cauchy holomorphic bounds on Bernstein ellipses certify error. *)
  val integrateReal : quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * RealBall.t * RealBall.t -> RealBall.t

  (* `integrateRealTanhSinh opts (f, a, b)` integrates `f` on `[a, b]` using tanh-sinh quadrature for endpoint singularities. *)
  val integrateRealTanhSinh : quad_opts -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t

  (* `integrateComplex opts (f, a, b)` computes a certified complex line integral along segment `[a, b]`. *)
  val integrateComplex : quad_opts -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `sumEulerMaclaurin opts {term, tailBound, start, order}` certifies `sum_{k >= start} term(k)`. *)
  val sumEulerMaclaurin : {prec : int, maxTerms : int} ->
                          {term : int -> BallSeries.real_series -> BallSeries.real_series,
                           tailBound : int -> int -> RealBall.t,
                           start : int,
                           order : int} -> RealBall.t

  (* ---- Certified root finding and exact-polynomial root isolation ---- *)

  (* `findRootReal opts (fJet, bracket)` certifies a simple real root inside `bracket` via interval Newton. *)
  val findRootReal : root_opts -> (int -> RealBall.t -> RealBall.t * RealBall.t) * RealBall.t -> RealBall.t root_result

  (* `findRootComplex opts (fJet, box)` certifies a simple complex root inside `box` via Krawczyk iteration. *)
  val findRootComplex : root_opts -> (int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t) * ComplexBall.t ->
                        ComplexBall.t root_result

  (* `refinePolyRootReal opts (coeffs, bracket)` polishes a real root of exact polynomial `sum c_k x^k`. *)
  val refinePolyRootReal : root_opts -> Rational.t list * RealBall.t -> RealBall.t root_result

  (* `refinePolyRootComplex opts (coeffs, box)` polishes a complex root of exact polynomial `sum c_k z^k`. *)
  val refinePolyRootComplex : root_opts -> Rational.t list * ComplexBall.t -> ComplexBall.t root_result

  (* `isolateRealPolyRoots prec coeffs` isolates all distinct real roots of exact polynomial `sum c_k x^k` in ascending order.

     Example: `List.length (isolateRealPolyRoots 64 [Rational.fromInt ~2, Rational.zero, Rational.one]) = 2` *)
  val isolateRealPolyRoots : int -> Rational.t list -> RealBall.t list
end
```

### 12. `lib/realinf/real_inf_sig.sml` (`REAL_INF`)

```sml
(* Demand-driven arbitrary-precision exact real numbers combining an exact
   `Rational.t` fast-path, precision-cached Arb ball evaluation, CAS lifting
   constructors, always-terminating formatters, and REPL display settings.

   `RealInf.t` is intentionally NOT an `eqtype`: comparisons and decimal
   formatting are explicitly budgeted so unseparated zeros such as `sin pi`
   never hang.

   Area: Mathematics *)
signature REAL_INF =
sig
  (* ---- Types and exceptions ---- *)

  (* Demand-driven exact real number (abstract, non-`eqtype`). *)
  type t

  (* Formatting style for REPL display (`RealInf.replStyle`). *)
  datatype repl_style =
      StyleAuto  (* Print exact rationals cleanly, certified decimals when separated, else spaced plus-minus ball. *)
    | StyleFixed (* Fixed decimal places (`replDigits` after point), falling back to ball if unseparated. *)
    | StyleSci   (* Scientific notation (`replDigits` significant digits), falling back to ball if unseparated. *)
    | StyleBall  (* Always print midpoint-radius ball enclosure (`m +/- r` or UTF-8 plus-minus). *)

  (* Raised when a computation exceeds an explicit precision, depth, or resource budget. *)
  exception PrecisionLimit of string

  (* ---- Global REPL display controls (display only, never arithmetic) ---- *)

  (* Default decimal digits printed in the REPL (`20`). *)
  val replDigits : int ref

  (* Maximum refinement bit budget used during REPL display (`1024`). *)
  val replMaxBits : int ref

  (* Formatting style used by REPL pretty-printers (`StyleAuto`). *)
  val replStyle : repl_style ref

  (* When `true`, REPL pretty-printers emit ASCII `+/-` instead of UTF-8 plus-minus (`false` by default). *)
  val replAscii : bool ref

  (* ---- Exact and mathematical constants ---- *)

  (* Exact real zero (`0`). *)
  val zero : t

  (* Exact real one (`1`). *)
  val one : t

  (* Exact real minus one (`-1`). *)
  val negOne : t

  (* Archimedes' constant `pi = 3.1415926535...`. *)
  val pi : t

  (* Circle constant `tau = 2 * pi`. *)
  val tau : t

  (* Half circle constant `pi / 2`. *)
  val halfPi : t

  (* Euler's number `e = 2.7182818284...`. *)
  val e : t

  (* Natural logarithm of 2 (`ln 2`). *)
  val ln2 : t

  (* Natural logarithm of 10 (`ln 10`). *)
  val ln10 : t

  (* Euler-Mascheroni constant `gamma = 0.5772156649...`. *)
  val eulerGamma : t

  (* Catalan's constant `G = 0.9159655941...`. *)
  val catalan : t

  (* Apery's constant `zeta(3) = 1.2020569031...`. *)
  val apery : t

  (* Golden ratio `phi = (1 + sqrt 5) / 2`. *)
  val goldenRatio : t

  (* Square root of 2 (`sqrt 2`). *)
  val sqrt2 : t

  (* Glaisher-Kinkelin constant `A`. *)
  val glaisher : t

  (* Khinchin's constant `K_0`. *)
  val khinchin : t

  (* ---- Constructors and CAS lifting ---- *)

  (* `fromInt n` embeds integer `n` on the exact rational fast-path.

     Example: `toStringAt (5, fromInt 42) = "42"` *)
  val fromInt : int -> t

  (* `fromIntInf n` embeds arbitrary-precision integer `n` exactly. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational q` embeds exact rational `q` on the fast-path. *)
  val fromRational : Rational.t -> t

  (* `fromBigFloat x` embeds finite dyadic `BigFloat.t` losslessly as an exact rational.

     Raises: `Domain` if `x` is infinite or `NaN`. *)
  val fromBigFloat : BigFloat.t -> t

  (* `fromRealExact x` embeds finite IEEE-754 binary64 `x` losslessly as an exact rational.

     Raises: `Domain` if `x` is infinite or `NaN`. *)
  val fromRealExact : real -> t

  (* `fromString s` parses an exact integer, rational `"p/q"`, or exact decimal `"3.14e-5"` as an exact rational. *)
  val fromString : string -> t option

  (* `fromBallOracle f` lifts a certified monotone ball generator `f : int -> RealBall.t` into `RealInf.t`. *)
  val fromBallOracle : (int -> RealBall.t) -> t

  (* `fromAdaptive f` lifts an adaptive precision computation `f : int -> RealBall.t` with caching into `RealInf.t`. *)
  val fromAdaptive : (int -> RealBall.t) -> t

  (* `fromPolyRoot (coeffs, isolate)` lifts an isolated real root of exact polynomial `sum c_k x^k` into `RealInf.t`. *)
  val fromPolyRoot : Rational.t list * RealBall.t -> t

  (* `fromIntegral (f, a, b)` lifts a certified holomorphic real definite integral `integral_a^b f(t) dt` into `RealInf.t`. *)
  val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t

  (* ---- Inspection, approximation and budgeted comparisons ---- *)

  (* `isExactRational x` returns `true` iff `x` is currently represented on the exact rational fast-path. *)
  val isExactRational : t -> bool

  (* `toRationalExact x` returns `SOME q` iff `x` is on the exact rational fast-path, else `NONE`. *)
  val toRationalExact : t -> Rational.t option

  (* `approxBall prec x` computes a certified `RealBall.t` enclosing `x` to at least `prec` working bits. *)
  val approxBall : int -> t -> RealBall.t

  (* `approxBigFloat prec x` approximates `x` as a `BigFloat.t` at `prec` bits. *)
  val approxBigFloat : int -> t -> BigFloat.t

  (* `toReal x` rounds `x` to IEEE-754 binary64 (nearest-even when separated within `1024` bits). *)
  val toReal : t -> real

  (* `compareAt prec (x, y)` returns `SOME ord` if certified at `prec` bits, else `NONE`. *)
  val compareAt : int -> t * t -> order option

  (* `decideCompare {maxBits} (x, y)` doubles precision up to `maxBits` to certify order, or `NONE` if unseparated. *)
  val decideCompare : {maxBits : int} -> t * t -> order option

  (* `signAt prec x` returns `SOME (~1 | 0 | 1)` if certified at `prec` bits, else `NONE`. *)
  val signAt : int -> t -> int option

  (* `decideSign {maxBits} x` doubles precision up to `maxBits` to certify the sign of `x`, or `NONE`. *)
  val decideSign : {maxBits : int} -> t -> int option

  (* `apartAt {maxBits} (x, y)` returns `true` iff `x <> y` is certified within `maxBits`. *)
  val apartAt : {maxBits : int} -> t * t -> bool

  (* `floorAt {maxBits} x` returns `SOME (floor x)` if certified within `maxBits`, else `NONE`. *)
  val floorAt : {maxBits : int} -> t -> IntInf.int option

  (* `ceilAt {maxBits} x` returns `SOME (ceil x)` if certified within `maxBits`, else `NONE`. *)
  val ceilAt : {maxBits : int} -> t -> IntInf.int option

  (* `truncAt {maxBits} x` returns `SOME (trunc x)` if certified within `maxBits`, else `NONE`. *)
  val truncAt : {maxBits : int} -> t -> IntInf.int option

  (* `roundAt {maxBits} x` returns `SOME (round x)` (ties to even) if certified within `maxBits`, else `NONE`. *)
  val roundAt : {maxBits : int} -> t -> IntInf.int option

  (* ---- Always-terminating string formatting ---- *)

  (* `toDecimalFixed {digits, maxBits} x` formats `x` to `digits` places after `.`, or `[m +/- r]` if unseparated. *)
  val toDecimalFixed : {digits : int, maxBits : int} -> t -> string

  (* `toDecimalSci {sigDigits, maxBits} x` formats `x` with `sigDigits` significant digits, or `[m +/- r]`. *)
  val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string

  (* `toBallString {prec, digits} x` evaluates `x` at `prec` bits and formats `[m +/- r]`. *)
  val toBallString : {prec : int, digits : int} -> t -> string

  (* `toStringAt (digits, x)` formats `x` to `digits` significant decimal digits using default budget, never hanging. *)
  val toStringAt : int * t -> string

  (* `toReplString x` formats `x` according to `!replDigits`, `!replMaxBits`, and `!replStyle`. *)
  val toReplString : t -> string

  (* `pretty x` builds a `Compiler.pretty` document using current REPL display globals. *)
  val pretty : t -> Compiler.pretty

  (* ---- Arithmetic ---- *)

  (* `x + y` returns the exact lazy sum of `x` and `y`.

     Example: `toStringAt (5, fromInt 2 + fromInt 3) = "5"` *)
  val + : t * t -> t

  (* `x - y` returns the exact lazy difference of `x` and `y`. *)
  val - : t * t -> t

  (* `x * y` returns the exact lazy product of `x` and `y`. *)
  val * : t * t -> t

  (* `x / y` returns the exact lazy quotient of `x` divided by `y`.

     Raises: `Div` immediately if `y` is exact rational zero. *)
  val / : t * t -> t

  (* `~x` returns the exact additive inverse `-x`. *)
  val ~ : t -> t

  (* `abs x` returns the exact magnitude `|x|`. *)
  val abs : t -> t

  (* `inv x` returns `1 / x` (raising `Div` immediately if `x` is exact zero). *)
  val inv : t -> t

  (* `sqr x` returns `x^2`. *)
  val sqr : t -> t

  (* `sqrt x` returns the real square root of `x >= 0`. *)
  val sqrt : t -> t

  (* `cbrt x` returns the real cube root `x^(1/3)`. *)
  val cbrt : t -> t

  (* `rootN (n, x)` returns the real `n`-th root of `x` (`n >= 1`). *)
  val rootN : int * t -> t

  (* `powInt (x, n)` returns `x^n` for any arbitrary-precision integer `n`. *)
  val powInt : t * IntInf.int -> t

  (* `pow (x, y)` returns `x^y`. *)
  val pow : t * t -> t

  (* `hypot (x, y)` returns `sqrt (x^2 + y^2)`. *)
  val hypot : t * t -> t

  (* `min (x, y)` returns `min (x, y)`. *)
  val min : t * t -> t

  (* `max (x, y)` returns `max (x, y)`. *)
  val max : t * t -> t

  (* `agm (a, b)` returns the real arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : t * t -> t

  (* ---- Elementary functions ---- *)

  (* `exp x` returns `e^x`. *)
  val exp : t -> t

  (* `expm1 x` returns `e^x - 1`. *)
  val expm1 : t -> t

  (* `exp2 x` returns `2^x`. *)
  val exp2 : t -> t

  (* `exp10 x` returns `10^x`. *)
  val exp10 : t -> t

  (* `ln x` returns the natural logarithm `ln x`. *)
  val ln : t -> t

  (* `log1p x` returns `ln (1 + x)`. *)
  val log1p : t -> t

  (* `log2 x` returns the base-2 logarithm of `x`. *)
  val log2 : t -> t

  (* `log10 x` returns the base-10 logarithm of `x`. *)
  val log10 : t -> t

  (* `logBase (base, x)` returns `ln x / ln base`. *)
  val logBase : t * t -> t

  (* `sin x` returns `sin x` (radians). *)
  val sin : t -> t

  (* `cos x` returns `cos x` (radians). *)
  val cos : t -> t

  (* `tan x` returns `tan x`. *)
  val tan : t -> t

  (* `cot x` returns `cot x`. *)
  val cot : t -> t

  (* `sec x` returns `sec x`. *)
  val sec : t -> t

  (* `csc x` returns `csc x`. *)
  val csc : t -> t

  (* `sinPi x` returns `sin (pi * x)` exactly at integers and half-integers. *)
  val sinPi : t -> t

  (* `cosPi x` returns `cos (pi * x)` exactly at integers and half-integers. *)
  val cosPi : t -> t

  (* `tanPi x` returns `tan (pi * x)`. *)
  val tanPi : t -> t

  (* `sinc x` returns `sin x / x`. *)
  val sinc : t -> t

  (* `sincPi x` returns `sin (pi * x) / (pi * x)`. *)
  val sincPi : t -> t

  (* `asin x` returns `arcsin x`. *)
  val asin : t -> t

  (* `acos x` returns `arccos x`. *)
  val acos : t -> t

  (* `atan x` returns `arctan x`. *)
  val atan : t -> t

  (* `atan2 (y, x)` returns the quadrant-aware angle in `(-pi, pi]`. *)
  val atan2 : t * t -> t

  (* `acot x` returns `arccot x`. *)
  val acot : t -> t

  (* `asec x` returns `arcsec x`. *)
  val asec : t -> t

  (* `acsc x` returns `arccsc x`. *)
  val acsc : t -> t

  (* `sinh x` returns `sinh x`. *)
  val sinh : t -> t

  (* `cosh x` returns `cosh x`. *)
  val cosh : t -> t

  (* `tanh x` returns `tanh x`. *)
  val tanh : t -> t

  (* `coth x` returns `coth x`. *)
  val coth : t -> t

  (* `sech x` returns `sech x`. *)
  val sech : t -> t

  (* `csch x` returns `csch x`. *)
  val csch : t -> t

  (* `asinh x` returns `arsinh x`. *)
  val asinh : t -> t

  (* `acosh x` returns `arcosh x`. *)
  val acosh : t -> t

  (* `atanh x` returns `artanh x`. *)
  val atanh : t -> t

  (* `acoth x` returns `arcoth x`. *)
  val acoth : t -> t

  (* `asech x` returns `arsech x`. *)
  val asech : t -> t

  (* `acsch x` returns `arcsch x`. *)
  val acsch : t -> t

  (* ---- Special functions ---- *)

  (* `gamma x` returns Euler `Gamma(x)`. *)
  val gamma : t -> t

  (* `rgamma x` returns `1 / Gamma(x)`. *)
  val rgamma : t -> t

  (* `lgamma x` returns `ln (Gamma(x))` for `x > 0`. *)
  val lgamma : t -> t

  (* `digamma x` returns `psi(x)`. *)
  val digamma : t -> t

  (* `polygamma (n, x)` returns `psi^(n)(x)` (`n >= 0`). *)
  val polygamma : int * t -> t

  (* `beta (a, b)` returns Euler `B(a, b)`. *)
  val beta : t * t -> t

  (* `lbeta (a, b)` returns `ln B(a, b)`. *)
  val lbeta : t * t -> t

  (* `factorial n` returns `n!` as an exact rational `RealInf.t` (`n >= 0`). *)
  val factorial : int -> t

  (* `risingFactorial (x, n)` returns Pochhammer `(x)_n`. *)
  val risingFactorial : t * int -> t

  (* `binomial (x, k)` returns generalized binomial `C(x, k)`. *)
  val binomial : t * int -> t

  (* `lowerGamma (s, x)` returns lower incomplete gamma `gamma(s, x)`. *)
  val lowerGamma : t * t -> t

  (* `upperGamma (s, x)` returns upper incomplete gamma `Gamma(s, x)`. *)
  val upperGamma : t * t -> t

  (* `regGammaP (a, x)` returns regularized lower incomplete gamma `P(a, x)`. *)
  val regGammaP : t * t -> t

  (* `regGammaQ (a, x)` returns regularized upper incomplete gamma `Q(a, x)`. *)
  val regGammaQ : t * t -> t

  (* `regBetaI (a, b, x)` returns regularized incomplete beta `I_x(a, b)`. *)
  val regBetaI : t * t * t -> t

  (* `erf x` returns Gauss error function `erf x`. *)
  val erf : t -> t

  (* `erfc x` returns complementary error function `erfc x`. *)
  val erfc : t -> t

  (* `erfi x` returns imaginary error function `erfi x`. *)
  val erfi : t -> t

  (* `erfinv y` returns inverse error function on `(-1, 1)`. *)
  val erfinv : t -> t

  (* `erfcinv y` returns inverse complementary error function on `(0, 2)`. *)
  val erfcinv : t -> t

  (* `fresnelS x` returns Fresnel sine integral `S(x)`. *)
  val fresnelS : t -> t

  (* `fresnelC x` returns Fresnel cosine integral `C(x)`. *)
  val fresnelC : t -> t

  (* `expIntEi x` returns exponential integral `Ei(x)`. *)
  val expIntEi : t -> t

  (* `logIntLi x` returns logarithmic integral `li(x)`. *)
  val logIntLi : t -> t

  (* `sinIntSi x` returns sine integral `Si(x)`. *)
  val sinIntSi : t -> t

  (* `cosIntCi x` returns cosine integral `Ci(x)`. *)
  val cosIntCi : t -> t

  (* `sinhIntShi x` returns hyperbolic sine integral `Shi(x)`. *)
  val sinhIntShi : t -> t

  (* `coshIntChi x` returns hyperbolic cosine integral `Chi(x)`. *)
  val coshIntChi : t -> t

  (* `zeta s` returns the real Riemann zeta function `zeta(s)`. *)
  val zeta : t -> t

  (* `hurwitzZeta (s, a)` returns real Hurwitz zeta `zeta(s, a)`. *)
  val hurwitzZeta : t * t -> t

  (* `dirichletEta s` returns Dirichlet eta `eta(s)`. *)
  val dirichletEta : t -> t

  (* `polylog (s, x)` returns real polylogarithm `Li_s(x)` for `x < 1`. *)
  val polylog : t * t -> t

  (* `clausen x` returns Clausen function `Cl_2(x)`. *)
  val clausen : t -> t

  (* `besselJ (nu, x)` returns real Bessel `J_nu(x)`. *)
  val besselJ : t * t -> t

  (* `besselY (nu, x)` returns real Bessel `Y_nu(x)`. *)
  val besselY : t * t -> t

  (* `besselI (nu, x)` returns real modified Bessel `I_nu(x)`. *)
  val besselI : t * t -> t

  (* `besselK (nu, x)` returns real modified Bessel `K_nu(x)`. *)
  val besselK : t * t -> t

  (* `airyAi x` returns Airy `Ai(x)`. *)
  val airyAi : t -> t

  (* `airyBi x` returns Airy `Bi(x)`. *)
  val airyBi : t -> t

  (* `airyAiPrime x` returns Airy `Ai'(x)`. *)
  val airyAiPrime : t -> t

  (* `airyBiPrime x` returns Airy `Bi'(x)`. *)
  val airyBiPrime : t -> t

  (* `chebyshevT (n, x)` returns Chebyshev `T_n(x)`. *)
  val chebyshevT : int * t -> t

  (* `chebyshevU (n, x)` returns Chebyshev `U_n(x)`. *)
  val chebyshevU : int * t -> t

  (* `legendreP (n, x)` returns Legendre `P_n(x)`. *)
  val legendreP : int * t -> t

  (* `legendreQ (n, x)` returns Legendre `Q_n(x)`. *)
  val legendreQ : int * t -> t

  (* `hermiteH (n, x)` returns Hermite `H_n(x)`. *)
  val hermiteH : int * t -> t

  (* `laguerreL (n, alpha, x)` returns generalized Laguerre `L_n^(alpha)(x)`. *)
  val laguerreL : int * t * t -> t

  (* `jacobiP (n, alpha, beta, x)` returns Jacobi `P_n^(alpha, beta)(x)`. *)
  val jacobiP : int * t * t * t -> t

  (* `gegenbauerC (n, lambda, x)` returns Gegenbauer `C_n^(lambda)(x)`. *)
  val gegenbauerC : int * t * t -> t

  (* `ellipticK m` returns complete elliptic integral `K(m)` for `m < 1`. *)
  val ellipticK : t -> t

  (* `ellipticE m` returns complete elliptic integral `E(m)` for `m <= 1`. *)
  val ellipticE : t -> t

  (* `lambertW (branch, x)` returns real Lambert `W_0(x)` (`branch = 0`) or `W_{-1}(x)` (`branch = ~1`). *)
  val lambertW : int * t -> t
end
```

### 13. `lib/realinf/complex_inf_sig.sml` (`COMPLEX_INF`)

```sml
(* Demand-driven arbitrary-precision exact complex numbers combining an exact
   Gaussian-rational fast-path, precision-cached Arb `ComplexBall.t` evaluation,
   NIST DLMF principal branch cuts, CAS lifting, and REPL formatting.

   Area: Mathematics *)
signature COMPLEX_INF =
sig
  (* ---- Types ---- *)

  (* Demand-driven exact complex number (abstract, non-`eqtype`). *)
  type t

  (* ---- Constants, constructors and CAS lifting ---- *)

  (* Exact complex zero `0 + 0i`. *)
  val zero : t

  (* Exact complex one `1 + 0i`. *)
  val one : t

  (* Exact imaginary unit `0 + 1i`. *)
  val i : t

  (* `rect (re, im)` constructs `re + i * im`.

     Example: `isExactGaussianRat (rect (RealInf.fromInt 3, RealInf.fromInt 4))` *)
  val rect : RealInf.t * RealInf.t -> t

  (* `polar (r, theta)` constructs `r * (cos theta + i * sin theta)`. *)
  val polar : RealInf.t * RealInf.t -> t

  (* `fromRealInf x` embeds `x` as `x + 0i`. *)
  val fromRealInf : RealInf.t -> t

  (* `fromInt n` embeds integer `n` as `n + 0i`. *)
  val fromInt : int -> t

  (* `fromIntInf n` embeds arbitrary-precision integer `n` as `n + 0i`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromRational q` embeds exact rational `q` as `q + 0i`. *)
  val fromRational : Rational.t -> t

  (* `fromRationalPair (re, im)` constructs an exact Gaussian rational `re + i * im`. *)
  val fromRationalPair : Rational.t * Rational.t -> t

  (* `fromString s` parses `"a"`, `"bi"`, `"b*i"`, `"a + bi"`, or `"a + b*i"` into an exact Gaussian rational `ComplexInf.t`. *)
  val fromString : string -> t option

  (* `fromBallOracle f` lifts a certified monotone complex ball generator `f : int -> ComplexBall.t`. *)
  val fromBallOracle : (int -> ComplexBall.t) -> t

  (* `fromAdaptive f` lifts an adaptive precision computation `f : int -> ComplexBall.t` with caching. *)
  val fromAdaptive : (int -> ComplexBall.t) -> t

  (* `fromPolyRoot (coeffs, box)` lifts an isolated complex root of exact polynomial `sum c_k z^k`. *)
  val fromPolyRoot : Rational.t list * ComplexBall.t -> t

  (* `fromIntegral (f, a, b)` lifts a certified complex line integral along `[a, b]` into `ComplexInf.t`. *)
  val fromIntegral : (int -> ComplexBall.t -> ComplexBall.t) * t * t -> t

  (* ---- Projections, exact fast-path and certified separation ---- *)

  (* `re z` returns the real part of `z` as a `RealInf.t`. *)
  val re : t -> RealInf.t

  (* `im z` returns the imaginary part of `z` as a `RealInf.t`. *)
  val im : t -> RealInf.t

  (* `conj z` returns the complex conjugate `re z - i * im z`. *)
  val conj : t -> t

  (* `abs z` returns the exact modulus `|z|` as a `RealInf.t`. *)
  val abs : t -> RealInf.t

  (* `absSq z` returns `|z|^2 = re^2 + im^2` as a `RealInf.t`. *)
  val absSq : t -> RealInf.t

  (* `arg z` returns the principal argument of `z` in `(-pi, pi]` as a `RealInf.t`. *)
  val arg : t -> RealInf.t

  (* `isExactGaussianRat z` returns `true` iff `z` is on the exact Gaussian-rational fast-path. *)
  val isExactGaussianRat : t -> bool

  (* `toGaussianRatExact z` returns `SOME (re, im)` iff `z` is an exact Gaussian rational, else `NONE`. *)
  val toGaussianRatExact : t -> (Rational.t * Rational.t) option

  (* `approxBall prec z` computes a certified `ComplexBall.t` enclosing `z` to at least `prec` bits. *)
  val approxBall : int -> t -> ComplexBall.t

  (* `decideZero {maxBits} z` returns `SOME true` if exact zero, `SOME false` if proven nonzero, else `NONE`. *)
  val decideZero : {maxBits : int} -> t -> bool option

  (* `apartAt {maxBits} (z, w)` returns `true` iff `z <> w` is certified within `maxBits`. *)
  val apartAt : {maxBits : int} -> t * t -> bool

  (* ---- Always-terminating formatting ---- *)

  (* `toDecimalFixed {digits, maxBits} z` formats `z` to `digits` places per component, never hanging. *)
  val toDecimalFixed : {digits : int, maxBits : int} -> t -> string

  (* `toDecimalSci {sigDigits, maxBits} z` formats `z` with `sigDigits` significant digits per component. *)
  val toDecimalSci : {sigDigits : int, maxBits : int} -> t -> string

  (* `toBallString {prec, digits} z` evaluates `z` at `prec` bits and formats rectangular balls. *)
  val toBallString : {prec : int, digits : int} -> t -> string

  (* `toStringAt (digits, z)` formats `z` to `digits` significant decimal digits using default budget. *)
  val toStringAt : int * t -> string

  (* `toReplString z` formats `z` according to `RealInf.replDigits`, `replMaxBits`, and `replStyle`. *)
  val toReplString : t -> string

  (* `pretty z` builds a `Compiler.pretty` document using current REPL display globals. *)
  val pretty : t -> Compiler.pretty

  (* ---- Arithmetic ---- *)

  (* `z + w` returns the exact lazy complex sum of `z` and `w`. *)
  val + : t * t -> t

  (* `z - w` returns the exact lazy complex difference of `z` and `w`. *)
  val - : t * t -> t

  (* `z * w` returns the exact lazy complex product of `z` and `w`. *)
  val * : t * t -> t

  (* `z / w` returns the exact lazy complex quotient (raising `Div` immediately if `w` is exact zero). *)
  val / : t * t -> t

  (* `~z` returns the exact additive inverse `-z`. *)
  val ~ : t -> t

  (* `inv z` returns `1 / z`. *)
  val inv : t -> t

  (* `sqr z` returns `z^2`. *)
  val sqr : t -> t

  (* `scale (s, z)` scales `z` by real scalar `s`. *)
  val scale : RealInf.t * t -> t

  (* `powInt (z, n)` returns `z^n` for any arbitrary-precision integer `n`. *)
  val powInt : t * IntInf.int -> t

  (* `pow (z, w)` returns the principal complex power `z^w`. *)
  val pow : t * t -> t

  (* `sqrt z` returns the principal complex square root (`Re >= 0`, cut on `(-inf, 0)`). *)
  val sqrt : t -> t

  (* `agm (a, b)` returns the complex arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : t * t -> t

  (* ---- Complex elementary functions ---- *)

  (* `exp z` returns `e^z`. *)
  val exp : t -> t

  (* `expm1 z` returns `e^z - 1`. *)
  val expm1 : t -> t

  (* `expPiI z` returns `e^(i * pi * z)`. *)
  val expPiI : t -> t

  (* `ln z` returns the principal complex logarithm (cut `(-inf, 0]`). *)
  val ln : t -> t

  (* `log1p z` returns `ln (1 + z)`. *)
  val log1p : t -> t

  (* `sin z` returns complex `sin z`. *)
  val sin : t -> t

  (* `cos z` returns complex `cos z`. *)
  val cos : t -> t

  (* `tan z` returns complex `tan z`. *)
  val tan : t -> t

  (* `cot z` returns complex `cot z`. *)
  val cot : t -> t

  (* `sec z` returns complex `sec z`. *)
  val sec : t -> t

  (* `csc z` returns complex `csc z`. *)
  val csc : t -> t

  (* `sinPi z` returns `sin (pi * z)`. *)
  val sinPi : t -> t

  (* `cosPi z` returns `cos (pi * z)`. *)
  val cosPi : t -> t

  (* `tanPi z` returns `tan (pi * z)`. *)
  val tanPi : t -> t

  (* `sinc z` returns `sin z / z`. *)
  val sinc : t -> t

  (* `sincPi z` returns `sin (pi * z) / (pi * z)`. *)
  val sincPi : t -> t

  (* `asin z` returns principal complex `arcsin z`. *)
  val asin : t -> t

  (* `acos z` returns principal complex `arccos z`. *)
  val acos : t -> t

  (* `atan z` returns principal complex `arctan z`. *)
  val atan : t -> t

  (* `acot z` returns principal complex `arccot z`. *)
  val acot : t -> t

  (* `sinh z` returns complex `sinh z`. *)
  val sinh : t -> t

  (* `cosh z` returns complex `cosh z`. *)
  val cosh : t -> t

  (* `tanh z` returns complex `tanh z`. *)
  val tanh : t -> t

  (* `coth z` returns complex `coth z`. *)
  val coth : t -> t

  (* `asinh z` returns principal complex `arsinh z`. *)
  val asinh : t -> t

  (* `acosh z` returns principal complex `arcosh z`. *)
  val acosh : t -> t

  (* `atanh z` returns principal complex `artanh z`. *)
  val atanh : t -> t

  (* ---- Complex special, hypergeometric, theta and Weierstrass elliptic functions ---- *)

  (* `gamma z` returns complex `Gamma(z)`. *)
  val gamma : t -> t

  (* `rgamma z` returns entire complex `1 / Gamma(z)`. *)
  val rgamma : t -> t

  (* `lgamma z` returns principal complex `ln Gamma(z)`. *)
  val lgamma : t -> t

  (* `digamma z` returns complex `psi(z)`. *)
  val digamma : t -> t

  (* `polygamma (n, z)` returns complex `psi^(n)(z)`. *)
  val polygamma : int * t -> t

  (* `beta (a, b)` returns complex `B(a, b)`. *)
  val beta : t * t -> t

  (* `risingFactorial (z, n)` returns complex Pochhammer `(z)_n`. *)
  val risingFactorial : t * int -> t

  (* `lowerGamma (s, z)` returns complex `gamma(s, z)`. *)
  val lowerGamma : t * t -> t

  (* `upperGamma (s, z)` returns complex `Gamma(s, z)`. *)
  val upperGamma : t * t -> t

  (* `erf z` returns entire complex `erf z`. *)
  val erf : t -> t

  (* `erfc z` returns complex `erfc z`. *)
  val erfc : t -> t

  (* `erfi z` returns complex `erfi z`. *)
  val erfi : t -> t

  (* `expIntE1 z` returns complex exponential integral `E_1(z)`. *)
  val expIntE1 : t -> t

  (* `expIntEn (n, z)` returns complex exponential integral `E_n(z)`. *)
  val expIntEn : int * t -> t

  (* `zeta s` returns complex Riemann `zeta(s)`. *)
  val zeta : t -> t

  (* `hurwitzZeta (s, a)` returns complex Hurwitz `zeta(s, a)`. *)
  val hurwitzZeta : t * t -> t

  (* `dirichletEta s` returns complex Dirichlet `eta(s)`. *)
  val dirichletEta : t -> t

  (* `polylog (s, z)` returns principal complex `Li_s(z)`. *)
  val polylog : t * t -> t

  (* `besselJ (nu, z)` returns complex Bessel `J_nu(z)`. *)
  val besselJ : t * t -> t

  (* `besselY (nu, z)` returns complex Bessel `Y_nu(z)`. *)
  val besselY : t * t -> t

  (* `besselI (nu, z)` returns complex modified Bessel `I_nu(z)`. *)
  val besselI : t * t -> t

  (* `besselK (nu, z)` returns complex modified Bessel `K_nu(z)`. *)
  val besselK : t * t -> t

  (* `airyAi z` returns complex Airy `Ai(z)`. *)
  val airyAi : t -> t

  (* `airyBi z` returns complex Airy `Bi(z)`. *)
  val airyBi : t -> t

  (* `airyAiPrime z` returns complex Airy `Ai'(z)`. *)
  val airyAiPrime : t -> t

  (* `airyBiPrime z` returns complex Airy `Bi'(z)`. *)
  val airyBiPrime : t -> t

  (* `hypergeom0F1 (b, z)` returns `0F1(; b; z)`. *)
  val hypergeom0F1 : t * t -> t

  (* `hypergeom1F1 (a, b, z)` returns Kummer `1F1(a; b; z)`. *)
  val hypergeom1F1 : t * t * t -> t

  (* `hypergeom2F1 (a, b, c, z)` returns Gauss `2F1(a, b; c; z)`. *)
  val hypergeom2F1 : t * t * t * t -> t

  (* `hypergeomPFQ (aList, bList, z)` returns generalized `pFq`. *)
  val hypergeomPFQ : t list * t list * t -> t

  (* `ellipticK m` returns complete elliptic integral `K(m)`. *)
  val ellipticK : t -> t

  (* `ellipticE m` returns complete elliptic integral `E(m)`. *)
  val ellipticE : t -> t

  (* `ellipticPi (n, m)` returns complete elliptic integral `Pi(n, m)`. *)
  val ellipticPi : t * t -> t

  (* `carlsonRF (x, y, z)` returns Carlson `R_F(x, y, z)`. *)
  val carlsonRF : t * t * t -> t

  (* `carlsonRD (x, y, z)` returns Carlson `R_D(x, y, z)`. *)
  val carlsonRD : t * t * t -> t

  (* `carlsonRJ (x, y, z, p)` returns Carlson `R_J(x, y, z, p)`. *)
  val carlsonRJ : t * t * t * t -> t

  (* `jacobiTheta (z, tau)` returns `(theta_1, theta_2, theta_3, theta_4)` at `(z, tau)` (`Im tau > 0`). *)
  val jacobiTheta : t * t -> {t1 : t, t2 : t, t3 : t, t4 : t}

  (* `weierstrassInvariants tau` returns lattice invariants `(g_2, g_3, Delta)` for `Z + tau * Z`. *)
  val weierstrassInvariants : t -> {g2 : t, g3 : t, delta : t}

  (* `weierstrassP (z, tau)` returns Weierstrass elliptic function `wp(z; 1, tau)`. *)
  val weierstrassP : t * t -> t

  (* `weierstrassPPrime (z, tau)` returns Weierstrass derivative `wp'(z; 1, tau)`. *)
  val weierstrassPPrime : t * t -> t

  (* `weierstrassZeta (z, tau)` returns Weierstrass zeta `zeta_W(z; 1, tau)`. *)
  val weierstrassZeta : t * t -> t

  (* `weierstrassSigma (z, tau)` returns Weierstrass sigma `sigma(z; 1, tau)`. *)
  val weierstrassSigma : t * t -> t

  (* `lambertW (branch, z)` returns complex Lambert `W_k(z)`. *)
  val lambertW : int * t -> t
end
```

### 14. `lib/realinf/real_inf_repl_sig.sml` (`REAL_INF_REPL`)

```sml
(* REPL display precision controls and `Compiler.addPrettyPrinter` hooks for
   `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t`.

   When `lib/realinf` is loaded in `rune-repl` via `--library realinf` or
   `:load realinf`, `RealInfRepl` automatically installs custom pretty-printers
   for all five numeric types. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Mathematics *)
signature REAL_INF_REPL =
sig
  (* `setDigits d` sets `RealInf.replDigits` to `d` (clamped to `[1, 100000]`).

     Example: `(setDigits 25; getDigits () = 25)` *)
  val setDigits : int -> unit

  (* `getDigits ()` returns the current REPL decimal digit count `!RealInf.replDigits`. *)
  val getDigits : unit -> int

  (* `setMaxBits bits` sets `RealInf.replMaxBits` to `bits` (clamped to `[64, 1048576]`). *)
  val setMaxBits : int -> unit

  (* `getMaxBits ()` returns the current REPL refinement bit cap `!RealInf.replMaxBits`. *)
  val getMaxBits : unit -> int

  (* `setStyle style` sets `RealInf.replStyle` to `style`. *)
  val setStyle : RealInf.repl_style -> unit

  (* `getStyle ()` returns the current REPL display style `!RealInf.replStyle`. *)
  val getStyle : unit -> RealInf.repl_style

  (* `setAscii flag` sets `RealInf.replAscii` (`true` for ASCII `+/-`, `false` for UTF-8 plus-minus). *)
  val setAscii : bool -> unit

  (* `getAscii ()` returns `!RealInf.replAscii`. *)
  val getAscii : unit -> bool

  (* `prettyBigFloat depth args x` formats `BigFloat.t` for `Compiler.addPrettyPrinter`. *)
  val prettyBigFloat : int -> unit -> BigFloat.t -> Compiler.pretty

  (* `prettyRealBall depth args x` formats `RealBall.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRealBall : int -> unit -> RealBall.t -> Compiler.pretty

  (* `prettyComplexBall depth args z` formats `ComplexBall.t` for `Compiler.addPrettyPrinter`. *)
  val prettyComplexBall : int -> unit -> ComplexBall.t -> Compiler.pretty

  (* `prettyRealInf depth args x` formats `RealInf.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRealInf : int -> unit -> RealInf.t -> Compiler.pretty

  (* `prettyComplexInf depth args z` formats `ComplexInf.t` for `Compiler.addPrettyPrinter`. *)
  val prettyComplexInf : int -> unit -> ComplexInf.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all five `Compiler.addPrettyPrinter` hooks in the active REPL session. *)
  val installPrinters : unit -> unit
end
```
---

## REPL Integration Specification (Option R2: `src/repl/`)

To deliver seamless interactive arbitrary-precision exploration in `rune-repl`
-- while keeping `lib/basis` untouched and keeping `src/repl/` decoupled from
`lib/realinf` -- `M13` adds general library loading to `rune-repl`:

### 1. Command-Line & Interactive UX

- **CLI flags (`src/repl/front.sml`):**
  - `--library NAME` (repeatable; e.g., `rune-repl --library realinf`): loads
    `lib/NAME` and its transitive `requires` closure before running `init.sml`,
    `FILE` arguments, `-e` expressions, or the interactive prompt.
  - `--lib DIR`: optional override for the library root directory (defaulting
    to the existing `lib` path computed relative to `bin/rune-repl.units/`).
- **Interactive command (`src/repl/commands.sml`, `src/repl/complete.sml`):**
  - `:load NAME`: resolves `NAME` under `lib/`, loads any not-yet-loaded
    dependencies and `NAME` itself, echoes loaded library names in `normal`
    feedback, and registers tab-completion candidates from `lib/` subdirectories
    containing a `library.build` file.
  - Accessible programmatically via `Repl.command ":load realinf"` without
    modifying `lib/basis/repl_sig.sml`.
  - `:reload!` resets `ReplSession.loadedLibraries` back to the session mark
    (preserving `--library` flags passed on startup, re-loading `:load`ed
    libraries cleanly when re-invoked).

### 2. Compilation, Export Scoping & Automatic `Compiler.addPrettyPrinter`

In `src/repl/session.sml`:

1. `ReplSession.loadLibrary (name : string) : unit` calls
   `LibraryIndex.libraries (libRoot, [name])` to obtain the acyclic topological
   load list (raising `Fail` with `BasisManifest.Usage` on unknown library or
   cycle).
2. For each library directory `dir` not yet in `!loadedLibraries`:
   - Reads ordered entries via `LibraryIndex.entries {root = libRoot, dir = dir}`
     and registers inline functors/values (`LibraryIndex.inlineFunctors`,
     `LibraryIndex.inlineValues`) and exported fixities (`LibraryIndex.fixities`).
   - Compiles each file in order using `ReplSession.compile` with
     `Translate.printerTarget = SOME RuneShow.addPrinterAt` active and a
     REPL-scoped unit-cache setting tag (e.g., `"repl-lib"`) so cached REPL
     units retain their `RuneShow.addPrinterAt` calls and never collide with
     batch `rune` cache entries.
   - Respects each library's `exports (...)` header when extending
     `!ReplSession.env` (internal non-exported helper structures stay hidden
     from the interactive top-level environment while remaining linked in the
     VM).
3. Inside `lib/realinf/real_inf_repl.sml` (loaded after `big_float.sml`,
   `real_ball.sml`, `complex_ball.sml`, `real_inf.sml`, `complex_inf.sml`),
   `structure RealInfRepl : REAL_INF_REPL` calls `installPrinters ()` at module
   initialization, invoking `Compiler.addPrettyPrinter` on the five concrete
   types `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and
   `ComplexInf.t`.
   - In `rune-repl --library realinf` or `:load realinf`, all five printers
     activate automatically.
   - In batch `rune --library realinf`, `real_inf_repl.sml` is demand-loaded
     only if referenced and `Compiler.addPrettyPrinter` compiles away to `()`.

### 3. Palette Styling, Italic `i`, UTF-8 Width & Engine Atomicity

To render mathematical ball enclosures cleanly across color terminals,
`--color=never`, `--basic`, pipes, and the Jupyter kernel without leaking raw
ANSI escape sequences:

1. **Palette roles (`lib/compiler/util/color.sml`):** Add `"syn.imaginary"` to
   `Color.table` (SGR `"3"` in `auto`, `"3;33"` in `dark`, `"3;35"` in `light`)
   and `Color.wide` (`"3;38;5;64"`), matching `"syn.number"` in color with SGR
   `3` (italic). `ReplFront.renderAs` renders `"syn.imaginary"` as `\027[3m...\027[0m`
   on color terminals, `Color.css` emits `font-style: italic` in Jupyter HTML,
   and `--color=never` / `--basic` / piped output strips styling cleanly to
   plain ASCII `i`. Refresh `docs/lib/palette` via `make docs`.
2. **Structured `Compiler.pretty` composition:**
   - Midpoint digits carry `ContextProperty ("role", "syn.number")`.
   - Error tails (` ± r`) carry `ContextProperty ("role", "faint")`, emitting
     UTF-8 `±` from 7-bit ASCII source as
     `Compiler.PrettyStringWithWidth ("\194\177", 1)` so both `lib/pretty`
     (`DisplayWidth.columns`) and `Compiler.prettyPrint` (`PrettyStringWithWidth`)
     account for exact 1-column display width.
   - Imaginary unit `i` carries `ContextProperty ("role", "syn.imaginary")` on
     plain ASCII `"i"` (never Unicode `U+1D456`).
   - Complex balls parenthesize any component carrying `±` inside a complex
     sum (e.g., `(0 ± 1.9e-64) + (0 ± 1.9e-64)i` and `1 + (0 ± 1.9e-64)i`),
     while standalone real balls omit outer parentheses (`0 ± 1.4e-64`) and
     certified complex values omit parentheses (`3.14159 + 2.71828i`).
   - Top-level formatted scalars wrap their `PrettyBlock` with a role context
     (or atomic leaf structure matching `ReplEngine.parts`) so `--engine` /
     Jupyter does not split one number into unnamed child handles.

### 4. Interactive Transcript Contract

```text
$ bin/rune-repl --library realinf
- RealInf.pi;
val it = 3.1415926535897932385 : RealInf.t
- RealInf.replDigits := 50;
val it = () : unit
- RealInf.pi;
val it = 3.1415926535897932384626433832795028841971693993751 : RealInf.t
- RealInf.sin RealInf.pi;
val it = 0 ± 1.4e-64 : RealInf.t
- ComplexInf.exp (ComplexInf.rect (RealInf.zero, RealInf.pi)) + ComplexInf.one;
val it = (0 ± 1.9e-64) + (0 ± 1.9e-64)i : ComplexInf.t     (* ± r faint, i italic *)
- ComplexInf.rect (RealInf.one, RealInf.sin RealInf.pi);
val it = 1 + (0 ± 1.4e-64)i : ComplexInf.t                 (* ± r faint, i italic *)
- ComplexInf.rect (RealInf.pi, RealInf.e);
val it = 3.1415926535897932384626433832795028841971693993751 + 2.7182818284590452353602874713526624977572470937i : ComplexInf.t
- RealInf.replStyle := RealInf.StyleBall;
val it = () : unit
- RealInf.sqrt (RealInf.fromInt 2);
val it = 1.4142135623730950488016887242096980785696718753769 ± 2.1e-53 : RealInf.t
- RealInf.replAscii := true;
val it = () : unit
- RealInf.sin RealInf.pi;
val it = 0 +/- 1.4e-64 : RealInf.t
```

All `src/repl/` additions stay strictly inside portable SML '97 so all seven
compiler builds (`make boot` and `make check-reproducible`) remain byte-for-byte
identical.

---

## Security, DoS Hardening & 16 MiB Capped-Heap Invariants

Arbitrary-precision arithmetic is a classic denial-of-service vector: naive
implementations can allocate gigabytes from a 15-byte string (`"1e9999999999"`)
or loop forever on `sin(pi)`. Every potentially unbounded path in `lib/realinf`
is guarded by explicit pre-allocation checks, tested in
`tests/lib/realinf/security.sml`, and proven inside a hard 16 MiB fixed VM heap
(`--heap-size 16777216 --heap-limit 16777216`) by
`tests/runner/realinf-bomb-bound.sml` (wired into
[tools.sml](../../../tests/runner/tools.sml) as `realinf/@bomb-bound`):

1. **Huge-Exponent Parse & Scale Bombs:**
   - Strings such as `"1e999999999999"`, `"1e-999999999999"`, or
     `BigFloat.mul2Exp` / `RealElem.exp (RealBall.fromString 64 "1e100")`
     check exponent magnitudes against `BigFloat.maxExpBits` BEFORE calling
     `IntInf.pow` or `IntInf.<<`, returning `NONE` / `posInf` / `indeterminate`
     cleanly in microseconds without tripping Rune's `--intinf-max-bits`.
2. **Extreme-Precision Request & Misaligned-Addition Bombs:**
   - `prec < 1` or `prec > BigFloat.maxPrecBits` raises `BigFloat.BudgetError`
     before allocation.
   - `BigFloat.add (64, ToNearestEven, from2Exp (IntInf.fromInt 100000000), from2Exp (IntInf.fromInt ~100000000))`
     uses sticky-bit truncation ($O(p)$ time, zero 200-million-bit shift!).
3. **Exponential Shared-DAG & Deep-Expression Bombs:**
   - Iterated `val x = x + x` repeated 80 times ($2^{80}$ logical tree paths)
     evaluates in $O(80)$ via per-node precision caching (`LazyBall.cache`),
     and DAG depths exceeding `maxDagDepth = 4096` raise
     `RealInf.PrecisionLimit` cleanly before stack overflow.
4. **Unseparated-Zero & Table-Maker's-Dilemma Bombs:**
   - Printing or comparing exact zeros (`sin(pi)`, `exp(i*pi) + 1`,
     `sqrt(2)^2 - 2`, `zeta(-2)`) or exact half-ULP ties always terminates at
     `maxBits` (or `replMaxBits`) and returns `NONE` / certified `[m +/- r]`
     ball notation -- zero infinite loops, bounded memory.
5. **Near-Pole, Divergent-Series & Huge-Order Special-Function Bombs:**
   - `gamma(~1000000)`, `zeta(1)`, `hypergeom2F1` at $z = 1$ or divergent
     ${}_pF_q$, `besselJ(1000000, 1000000)`, `weierstrassP(0, i)`, and
     `bernoulliRat 1000000` enforce `maxSeriesTerms` / pole detection and
     return `indeterminate` or raise `PrecisionLimit` / `Domain` cleanly.
6. **Pathological Quadrature, Multiple-Root & Oversized-Matrix Bombs:**
   - Non-analytic / wildly oscillatory integrands (`sin(1 / x)` on `[0, 1]`),
     high-multiplicity polynomial roots ($(x - 1)^{20}$), oversized matrix
     dimensions (`> maxMatrixDim = 512`), and non-converging PSLQ vectors
     terminate cleanly under `maxDepth`, `maxEvals`, `maxIters`, `maxSteps`,
     and `maxMatrixDim` inside 16 MiB.

---

## Verification Strategy, Live 7-Oracle Conformance (`realinfconf`) & Examples

### Unit, Property, Security, REPL & Benchmark Suites (`tests/lib/realinf/`)

1. `tests/lib/realinf/mag_bigfloat.sml`: `Mag` strict upper/lower bound
   invariants across all operations; `BigFloat` canonical normalization,
   sticky-bit misaligned addition, all 5 IEEE-754 rounding modes on half-ULP
   ties and `fma`, Newton `isqrt`, and lossless `Real`/`Rational`/decimal/hex
   round-trips.
2. `tests/lib/realinf/balls_const.sml`: `RealBall` & `ComplexBall` containment,
   `tri` three-valued comparisons, cancellation detection (Rump's polynomial),
   `refine` precision doubling, and `RealConst` precision-cache monotonicity
   and known digits of $\pi, e, \ln 2, \ln 10, \gamma, G, \zeta(3), \phi, A, K_0$.
3. `tests/lib/realinf/elem_series.sml`: `RealElem` & `ComplexElem` across all
   quadrants, exact `sinPi`/`cosPi`/`expPiI` nodes, NIST DLMF branch-cut
   crossing widening, AGM convergence, and `BallSeries` arithmetic, Newton
   inversion, composition/reversion, and elementary series identities.
4. `tests/lib/realinf/special_part1.sml`: Bernoulli numbers, Gamma/rgamma/
   lgamma/digamma/polygamma/beta, reflection & duplication identities,
   incomplete gamma & beta, `erf`/`erfc`/`erfi`/`erfinv`/`erfcinv`, Fresnel
   `S`/`C`, and `Ei`/`E1`/`En`/`Li`/`Si`/`Ci`/`Shi`/`Chi`.
5. `tests/lib/realinf/special_part2.sml`: Riemann & Hurwitz zeta (functional
   equation, nontrivial zeros on $\operatorname{Re} s = \frac{1}{2}$, trivial
   zeros at $-2n$), Dirichlet $\eta$, polylogarithm $\operatorname{Li}_s(z)$,
   Clausen $\operatorname{Cl}_2$, Bessel $J/Y/I/K$ (Wronskian check!), and
   Airy $\operatorname{Ai}/\operatorname{Bi}$ (Wronskian check!).
6. `tests/lib/realinf/special_part3.sml`: Orthogonal polynomials
   ($T_n, U_n, P_n, Q_n, H_n, L_n, P_n^{(\alpha,\beta)}, C_n^{(\lambda)}$),
   hypergeometric ${}_0F_1/{}_1F_1/{}_2F_1/{}_pF_q$ across all analytic
   continuation zones, elliptic $K/E/\Pi$ (Legendre relation!) & Carlson
   $R_F/R_D/R_J$, Jacobi $\theta_1\dots\theta_4$ (Jacobi identity
   $\theta_3^4 = \theta_2^4 + \theta_4^4$!), **Weierstrass** $\wp, \wp', \zeta,
   \sigma, g_2, g_3, \Delta$ (verifying $(\wp')^2 = 4\wp^3 - g_2\wp - g_3$
   and $\wp(z + 1) = \wp(z + \tau) = \wp(z)$!), and Lambert $W_k$
   ($W_k(z) e^{W_k(z)} = z$).
7. `tests/lib/realinf/linalg_calc.sml`: `BallLinAlg` certified LU/solve/inv/
   det/charPoly/QR/Cholesky/expMat/eigenvalues on Hilbert & ill-conditioned
   matrices, LLL unimodularity & Lov\'asz condition, PSLQ discovering minimal
   polynomials and Machin/$\pi$ relations; `BallCalc` Gauss-Legendre &
   tanh-sinh quadrature, Euler-Maclaurin sums, interval Newton / Krawczyk roots,
   and exact polynomial root isolation (Wilkinson & Mignotte polynomials).
8. `tests/lib/realinf/realinf_complexinf.sml`: `RealInf` & `ComplexInf` exact
   rational / Gaussian-rational fast-path preservation, precision-cached DAG
   refinement, `fromPolyRoot`/`fromIntegral`/`fromAdaptive`, budgeted
   comparisons, unseparated-zero non-hanging formatting, and `RealInfRepl`
   settings.
9. `tests/repl/library_realinf.in` (in `test-repl`): live `bin/rune-repl`
   tests for `--library realinf`, `:load realinf`, `:load` idempotency and
   `:reload!`, automatic pretty-printing of all 5 types, dynamic
   `RealInf.replDigits := 50`, and non-hanging REPL echo of `RealInf.sin RealInf.pi`.
10. `tests/lib/realinf/props.sml`: `Random.gen`-seeded QuickCheck laws
    (ball containment under precision doubling `contains (f p, f (2*p))`,
    `BigFloat` rounding monotonicity `ToNegInf <= ToNearestEven <= ToPosInf`,
    arithmetic field laws, trig/exp/log/gamma/zeta/Bessel/Weierstrass/Lambert
    functional equations, matrix $A \cdot A^{-1} \ni I$, and LLL unimodularity).
11. `tests/lib/realinf/security.sml`: all 6 DoS / bomb-resistance classes.
12. `tests/lib/realinf/bench.sml`: dual-mode smoke test (fast in `test-lib`) +
    `-O2 --count --bench` suite measuring 1,000- and 10,000-digit $\pi$/$e$/
    $\gamma$/$\zeta(3)$, 500-digit elementary & special functions, Weierstrass
    $\wp$, 30x30 certified Hilbert matrix solve, LLL/PSLQ, and tanh-sinh
    quadrature.

### Live 7-Oracle External Differential Conformance (`bin/rune-external realinfconf`)

`tests/runner/realinfconf.sml` wired into
[external-main.sml](../../../tests/runner/external-main.sml) and
[Makefile](../../../Makefile), supporting `--oracle-check` (`14/14 PASS`, 0
fail, 0 skip), `--no-oracle` (offline functional-equation, Wronskian, and
ball-containment checks, `14/14 PASS`), `--list`, and `--only NAME`. Runs **14
live differential cases** against seven independent host-installed oracles
(including a tiny C helper compiled on demand against `-lflint -lmpfr -lmpc`
for direct Arb/FLINT 3 ball-containment & radius-tightness cross-checks):

1. `bigfloat-5modes-vs-mpfr`: Bit-for-bit verification of `BigFloat`
   (`add`, `sub`, `mul`, `divide`, `sqrt`, `fma`, `round`) across all 5 IEEE-754
   rounding modes at 24, 53, 128, 512, and 2048 bits against live **GNU MPFR
   4.2.1** (`gmpy2 2.1.5` & `/usr/include/mpfr.h`) and **FLINT 3.0.1 `arf`**.
2. `decimal-codecs-vs-mpfr-bc-decimal`: Verify `BigFloat`/`RealBall`/`RealInf`
   decimal string parsing and formatting across extreme exponents and half-ULP
   ties against **GNU MPFR 4.2.1**, **GNU `bc` (`/usr/bin/bc -l`)**, and
   **Python `decimal 1.70` / `fractions`**.
3. `constants-1000digits-vs-arb-mpfr-mpmath`: Verify all 15 constants of
   `RealConst` ($\pi, \tau, e, \ln 2, \ln 10, \gamma, G, \zeta(3), \phi,
   \sqrt{2}, \sqrt{\pi}, \ln\pi, A, K_0$) at 128, 512, and 3500 bits (~1,050
   decimal digits) for strict ball overlap/containment against **FLINT 3.0.1 /
   Arb**, **MPFR 4.2.1**, **PARI/GP 2.15.4**, and **`mpmath 1.2.1`** (1,200 dps).
4. `real-elem-vs-arb-mpfr-mpmath`: Verify all real elementary functions (`exp`,
   `expm1`, `ln`, `log1p`, `pow`, `agm`, `sin`, `cos`, `tan`, `sinPi`, `cosPi`,
   `sinc`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`,
   `acosh`, `atanh`) across tiny, normal, huge, and near-singularity arguments
   against **FLINT 3.0.1 / Arb** (checking both enclosure soundness and radius
   tightness!), **MPFR 4.2.1**, and **`mpmath 1.2.1`**.
5. `complex-elem-branchcuts-vs-arb-mpc-mpmath`: Verify all complex elementary
   functions across all 4 quadrants, exact cut boundaries, and cut-crossing
   balls against **FLINT 3.0.1 / Arb `acb`**, **GNU MPC 1.3.1** (`gmpy2 2.1.5`),
   and **`mpmath 1.2.1`** (`mp` + `iv`).
6. `gamma-beta-incomplete-vs-arb-mpfr-mpmath`: Verify Bernoulli numbers,
   `gamma`/`rgamma`/`lgamma`/`digamma`/`polygamma`, `beta`/`lbeta`, Pochhammer,
   and incomplete `lowerGamma`/`upperGamma`/`regGammaP`/`regGammaQ`/`regBetaI`
   (real & complex, up to 300 digits) against **FLINT 3.0.1 / Arb**, **MPFR
   4.2.1**, **`mpmath 1.2.1`**, and **SymPy 1.12** + reflection/duplication
   identities.
7. `erf-fresnel-expint-vs-arb-mpfr-mpmath`: Verify `erf`/`erfc`/`erfi`/`erfinv`/
   `erfcinv`, Fresnel `S`/`C`, and `Ei`/`E1`/`En`/`Li`/`Si`/`Ci`/`Shi`/`Chi`
   in small, transitional, and large-tail regimes against **FLINT 3.0.1 / Arb**
   (`acb_hypgeom_erf*`, `arb_hypgeom_erfinv`, `acb_hypgeom_fresnel`,
   `acb_hypgeom_ei`/`si`/`ci`), **MPFR 4.2.1**, and **`mpmath 1.2.1`**.
8. `zeta-hurwitz-polylog-vs-arb-pari-mpmath`: Verify real & complex $\zeta(s)$
   (critical strip, nontrivial zeros, negative integers), Hurwitz $\zeta(s, a)$,
   Dirichlet $\eta(s)$, $\operatorname{Li}_s(z)$ (inside, near, and outside
   $|z| = 1$), and $\operatorname{Cl}_2(x)$ against **FLINT 3.0.1 / Arb**,
   **PARI/GP 2.15.4** (`zeta`, `zetahurwitz`, `polylog`), **`mpmath 1.2.1`**,
   and **SymPy 1.12**.
9. `bessel-airy-vs-arb-pari-mpfr-mpmath`: Verify real & complex $J_\nu, Y_\nu,
   I_\nu, K_\nu$ (integer, half-integer, and complex orders; small & asymptotic
   $|z|$) and Airy $\operatorname{Ai}, \operatorname{Bi}, \operatorname{Ai}',
   \operatorname{Bi}'$ against **FLINT 3.0.1 / Arb**, **PARI/GP 2.15.4**,
   **MPFR 4.2.1**, and **`mpmath 1.2.1`** + Wronskian checks.
10. `ortho-hypergeom-vs-arb-mpmath-sympy`: Verify all 8 orthogonal polynomial
    families and `${}_0F_1`, `${}_1F_1`, `${}_2F_1` (all transformation
    regimes, including near $z = e^{\pm i\pi/3}$ and logarithmic integer
    differences), and `${}_pF_q` against **FLINT 3.0.1 / Arb** (`acb_hypgeom_*`),
    **`mpmath 1.2.1`**, and **SymPy 1.12**.
11. `elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath`: Verify complete
    elliptic $K, E, \Pi$, Carlson $R_F, R_D, R_J$, Jacobi $\theta_1\dots\theta_4$
    (across non-fundamental $\tau$ requiring modular reduction), **Weierstrass**
    $g_2, g_3, \Delta, \wp, \wp', \zeta_W, \sigma$ (plus ODE
    $(\wp')^2 = 4\wp^3 - g_2\wp - g_3$), and Lambert $W_k$ ($k = -2, -1, 0, 1, 2$)
    directly against **FLINT 3.0.1 / Arb** (`acb_elliptic_p`,
    `acb_elliptic_p_prime`, `acb_elliptic_zeta`, `acb_elliptic_sigma`,
    `acb_elliptic_invariants`, `acb_modular_theta`, `acb_lambertw`),
    **PARI/GP 2.15.4** (`ellwp`, `ellzeta`, `ellsigma`, `lambertw`), and
    **`mpmath 1.2.1`** (`ellipk/e/pi`, `elliprf/rd/rj`, `jtheta`, `lambertw`).
12. `linalg-lll-pslq-vs-arb-pari-sympy`: Verify certified `BallLinAlg`
    `solve`/`inv`/`det`/`charPoly`/`qr`/`cholesky`/`expMat`/`eigenvalues`
    on Hilbert, Vandermonde, and complex Hermitian matrices against **FLINT
    3.0.1 / Arb** (`arb_mat`/`acb_mat`), **PARI/GP 2.15.4** (`matsolve`,
    `matdet`, `charpoly`, `mateigen`), **`mpmath 1.2.1`**, and **SymPy 1.12**
    exact rational/algebraic answers, plus `lllReduce` and `pslq` against
    **PARI/GP** (`qflll`, `lindep`), **SymPy `DomainMatrix.lll`**, and
    **`mpmath.pslq`**.
13. `quadrature-roots-series-vs-arb-pari-mpmath`: Verify `BallSeries`
    composition/reversion/exp/ln jets, `BallCalc` Gauss-Legendre & tanh-sinh
    definite integrals (including singular endpoints), Euler-Maclaurin sums,
    and Wilkinson/Mignotte polynomial root isolation against **FLINT 3.0.1 /
    Arb** (`acb_calc_integrate`, `arb_poly`), **PARI/GP 2.15.4** (`intnum`,
    `polroots`), **`mpmath 1.2.1`**, and **SymPy 1.12**.
14. `realinf-cancellation-cas-vs-arb-sympy-mpmath`: Verify `RealInf` &
    `ComplexInf` on Rump's polynomial, Ramanujan's
    $e^{\pi\sqrt{163}} - 262537412640768744$, algebraic `fromPolyRoot`
    identities, `fromIntegral` lifts, exact rational preservation, and
    non-hanging unseparated zeros (`sin(pi)`, `exp(i*pi) + 1`) against **FLINT
    3.0.1 / Arb**, **SymPy 1.12 `evalf(200)`**, and **`mpmath 1.2.1`**.

### Three Standalone Rune-Only Examples (`examples/realinf/`, `gate = RuneOnly`)

All three support default self-cleaning execution, `-h`/`--help`, and
`--out DIR` / `--out=DIR`, and are registered under `gate = RuneOnly` in
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml):

1. **`examples/realinf/constants_cancellation_and_precision.{build,sml}`**
   (pure CLI, zero graphics): computes $\pi, e, \ln 2, \gamma, G, \zeta(3)$ to
   1,000+ digits with timing/scaling tables; contrasts IEEE-754 binary64 failure
   against certified `RealBall` and exact `RealInf` on Rump's polynomial,
   Ramanujan's constant, and Wilkinson's polynomial; demonstrates non-hanging
   formatting of `sin(pi)` and `exp(i*pi) + 1` and dynamic `RealInf.replDigits`
   display formatting.
2. **`examples/realinf/special_functions_and_complex_plane.{build,sml}`**
   (CLI + optional `--out DIR` exporting validated PNG / SVG 2 / `%PDF-2.0` via
   `lib/plot` and `lib/draw`): certifies the first 10 nontrivial zeros of
   $\zeta(\frac{1}{2} + i t)$ to 50 digits via Hardy $Z(t)$ + interval Newton,
   evaluates complex $\Gamma(z)$, Bessel $J_\nu/Y_\nu/K_\nu$, ${}_2F_1$,
   Weierstrass $\wp(z; \tau)$ (verifying $(\wp')^2 = 4\wp^3 - g_2\wp - g_3$ to
   80 digits!), and Lambert $W_k$; in `--out DIR`, plots Hardy $Z(t)$ with
   certified zeros and complex modulus/phase portraits of $\zeta(s)$ and
   $\wp(z; i)$.
3. **`examples/realinf/cas_numerical_engine.{build,sml}`** (CLI + optional
   `--out DIR` exporting validated PNG / SVG 2 / `%PDF-2.0` via `lib/plot`):
   showcases `lib/realinf` as the numerical backbone of a future CAS --
   isolating and lifting real & complex algebraic roots of Wilkinson $W_{15}$
   and Mignotte polynomials into `RealInf.t` / `ComplexInf.t`, running
   arbitrary-precision `BallLinAlg` on 20x20 Hilbert matrices and `PSLQ` to
   discover minimal polynomials & Machin-like $\pi$ relations, and computing
   certified tanh-sinh singular integrals ($\int_0^1 \frac{\ln x}{1-x}\,dx =
   -\pi^2/6$), with precision-convergence plots in `--out DIR`.

---

## Milestone Specifications (M0-M16)

### M0: This roadmap (`docs/plans/lib/realinf.md`) -- `done 2026-12-10`

- **Deliverables:** Complete literature survey & critical review, architectural
  decisions (`D1`-`D13`), mathematical & algorithmic specifications, Option R2
  REPL integration spec, all 14 compiler- and `runedoc`-verified verbatim 7-bit
  ASCII SML '97 public signatures, security/DoS invariants, 7-oracle
  `realinfconf` and `examples/realinf/` specifications, and 17-milestone DAG
  (`M0`-`M16`) in [realinf.md](realinf.md).
- **Acceptance:** All 14 extracted signatures + stubs pass
  `RUNE_LINT=2 bin/rune --basis-check`, `bin/runedoc --lint`, full `runedoc`
  doc generation (0 summary-length errors), and `runedoc --examples`
  typechecking; relative links, ASCII/KaTeX audit, and
  `bin/rune-test run --tier docs-consistency` pass `100%`.

### M1: `Mag` & `BigFloat` Foundation -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/library.build`, `lib/realinf/README.md`
  (`Area: Mathematics`), all 14 verbatim `lib/realinf/*_sig.sml` headers,
  `lib/realinf/mag.sml`, `lib/realinf/big_float.sml`, and
  `tests/lib/realinf/mag_bigfloat.sml`.
- **Acceptance:** $O(1)$ strict upward/lower `Mag` bounds, canonical
  odd-mantissa `BigFloat` with single-rounding exactness across all 5 IEEE-754
  rounding modes (incl. misaligned sticky-bit add, `fma`, Newton `isqrt`,
  lossless `Real`/`Rational`/decimal/hex conversions), `BudgetError` guards,
  `basis-check`, `runedoc --lint`, and doc examples pass.

### M2: `RealBall` & `ComplexBall` -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/real_ball.sml`, `lib/realinf/complex_ball.sml`,
  and `tests/lib/realinf/balls_const.sml` (Part 1).
- **Acceptance:** Midpoint-radius arithmetic with strict containment, `tri`
  comparisons, exact/overlapping/disjoint predicates, Gauss 3-mul complex
  product, overflow-safe complex `divide`/`abs`/`sqrt`, decimal & `[m +/- r]`
  ball parsing/formatting, and `refine` precision-doubling combinator pass.

### M3: Cached Mathematical Constants (`RealConst`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/real_const.sml`, completing
  `tests/lib/realinf/balls_const.sml`.
- **Acceptance:** Monotonic precision cache + Chudnovsky $\pi$, binary-splitting
  $e, \ln 2, \ln 10, G, \zeta(3)$, Brent-McMillan $\gamma$ (with Johansson's
  bound), $\phi, \sqrt{2}, \sqrt{\pi}, \ln\pi, A, K_0$ verified to 1,000+
  digits with certified ball enclosures.

### M4: Real Elementary Functions (`RealElem`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/real_elem.sml` and
  `tests/lib/realinf/elem_series.sml` (Part 1).
- **Acceptance:** Full real exp/log/pow/agm/trig/inv-trig/hyp/inv-hyp suite
  with exact `sinPi`/`cosPi`/`sincPi` nodes, high-precision AGM $\ln$
  crossover, and binary/rectangular splitting passes containment and identity
  checks.

### M5: Complex Elementary Functions (`ComplexElem`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/complex_elem.sml`, extending
  `tests/lib/realinf/elem_series.sml`.
- **Acceptance:** Full complex elementary suite matching NIST DLMF / Kahan
  (1987) principal branch cuts, `expPiI`, complex `agm`, and rigorous widening
  on branch-cut-straddling balls.

### M6: Truncated Power Series (`BallSeries`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/ball_series.sml`, completing
  `tests/lib/realinf/elem_series.sml`.
- **Acceptance:** Real & complex series arithmetic (Karatsuba crossover),
  Newton `inv`/`sqrt`/`exp`/`ln`/`revert`, `compose`, `sinCos`, `atan`, and
  Paterson-Stockmeyer `eval`/`evalDeriv` pass composition/reversion and AD
  identities.

### M7: `SpecialBall` Part 1 (Gamma, Beta, Error, Fresnel & Exp/Trig Integrals) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/special_ball.sml` (Part 1) and
  `tests/lib/realinf/special_part1.sml`.
- **Acceptance:** Exact/ball Bernoulli numbers, Stirling + Spira/Johansson
  complex $\Gamma, 1/\Gamma, \ln\Gamma, \psi, \psi^{(n)}, B, \ln B$,
  Pochhammer, incomplete $\Gamma$ and $B$, `erf`/`erfc`/`erfi`/`erfinv`/
  `erfcinv`, Fresnel `S`/`C`, and `Ei`/`E1`/`En`/`Li`/`Si`/`Ci`/`Shi`/`Chi`
  pass all identities and domain-tail checks.

### M8: `SpecialBall` Part 2 (Zeta, Hurwitz, Polylog, Bessel & Airy) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/special_ball.sml` (Part 2) and
  `tests/lib/realinf/special_part2.sml`.
- **Acceptance:** Euler-Maclaurin real & complex $\zeta(s)$, $\zeta(s, a)$,
  $\eta(s)$, $\operatorname{Li}_s(z)$, $\operatorname{Cl}_2(x)$, Bessel
  $J_\nu, Y_\nu, I_\nu, K_\nu$, and Airy $\operatorname{Ai}, \operatorname{Bi},
  \operatorname{Ai}', \operatorname{Bi}'$ pass functional equations and
  Wronskian identities.

### M9: `SpecialBall` Part 3 (Orthogonal, Hypergeometric, Elliptic, Jacobi Theta, Weierstrass & Lambert $W$) -- `done 2026-12-10`

- **Deliverables:** Complete `lib/realinf/special_ball.sml` and
  `tests/lib/realinf/special_part3.sml`.
- **Acceptance:** All 8 orthogonal polynomial families, ${}_0F_1, {}_1F_1,
  {}_2F_1$ (all analytic continuation regimes), ${}_pF_q$, complete elliptic
  $K, E, \Pi$ & Carlson $R_F, R_D, R_J$, modular-reduced Jacobi
  $\theta_1\dots\theta_4$, Weierstrass $g_2, g_3, \Delta, \wp, \wp', \zeta_W,
  \sigma$ (satisfying $(\wp')^2 = 4\wp^3 - g_2\wp - g_3$), and Krawczyk-certified
  Lambert $W_k$ pass all tests.

### M10: Arbitrary-Precision Linear Algebra, LLL & PSLQ (`BallLinAlg`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/ball_linalg.sml` and
  `tests/lib/realinf/linalg_calc.sml` (Part 1).
- **Acceptance:** Certified real & complex dense matrices (`lu`, Rump-verified
  `solve`/`inv`, `det`, Berkowitz `charPoly`, Householder `qr`, `cholesky`,
  scaling-and-squaring `expMat`, certified symmetric & complex eigenvalues),
  unimodular arbitrary-precision `lllReduce`, and `pslq` integer-relation
  discovery pass on Hilbert, Vandermonde, Hermitian, and minimal-polynomial
  workloads.

### M11: Certified Calculus & Root Isolation (`BallCalc`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/ball_calc.sml`, completing
  `tests/lib/realinf/linalg_calc.sml`.
- **Acceptance:** Adaptive Gauss-Legendre (Cauchy Bernstein-ellipse bounds),
  tanh-sinh singular-endpoint quadrature, Euler-Maclaurin infinite summation,
  1D real & complex interval Newton / Krawczyk root certification, and exact
  polynomial real/complex root isolation (Wilkinson & Mignotte) pass.

### M12: Demand-Driven Exact Reals & Complexes (`RealInf`, `ComplexInf`) -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/real_inf.sml`, `lib/realinf/complex_inf.sml`,
  and `tests/lib/realinf/realinf_complexinf.sml`.
- **Acceptance:** Exact `Rational.t` / Gaussian-rational fast-path,
  precision-cached lazy ball evaluation, CAS lifting constructors
  (`fromBallOracle`, `fromAdaptive`, `fromPolyRoot`, `fromIntegral`), full
  elementary & special math API, budgeted comparisons, and always-terminating
  formatting (`sin(pi)`, `exp(i*pi) + 1`, half-ULP ties) pass.

### M13: `RealInfRepl` & Option R2 `rune-repl` Integration -- `done 2026-12-10`

- **Deliverables:** `lib/realinf/real_inf_repl.sml`, `"syn.imaginary"` italic
  palette role in [color.sml](../../../lib/compiler/util/color.sml) (plus
  refreshed `docs/lib/palette` via `make docs`), Option R2 `--library NAME` and
  `:load NAME` support in `src/repl/{front,session,commands,complete,repl}.sml`,
  updated [docs/repl.md](../../repl.md), regenerated plans (`make plans` if any
  new `src/repl/` file is added), and live `tests/repl/library_realinf.in`
  transcript tests.
- **Acceptance:** `rune-repl --library realinf` and `:load realinf` bring
  `lib/realinf` into scope and automatically pretty-print all 5 numeric types
  with spaced `±`, parenthesized uncertain complex components, faint radii,
  and italic `i` via `"syn.imaginary"`, honoring `RealInf.replDigits`/
  `replMaxBits`/`replStyle`/`replAscii`; `:load` works for other `lib/`
  libraries too; `make boot`, `make check-reproducible`, `test-diagnostics`,
  and `bin/rune-test run --tier test-repl` pass `100%`.

### M14: 7-Oracle Conformance (`bin/rune-external realinfconf`), Properties & Security -- `done 2026-12-10`

- **Deliverables:** `tests/runner/realinfconf.sml`, wired into
  [external-main.sml](../../../tests/runner/external-main.sml) and
  [Makefile](../../../Makefile), plus `tests/lib/realinf/props.sml` and
  `tests/lib/realinf/security.sml`.
- **Acceptance:** `bin/rune-external realinfconf --oracle-check` exits `0` with
  `14/14 PASS, 0 fail, 0 skipped` against live **FLINT 3.0.1 / Arb**, **PARI/GP
  2.15.4**, **GNU MPFR 4.2.1** & **GNU MPC 1.3.1** (`gmpy2 2.1.5` / C headers),
  **Python `mpmath 1.2.1`**, **SymPy 1.12**, and **GNU `bc` / Python
  `decimal`**; `--no-oracle` exits `0` with `14/14 PASS`; `props.sml` and
  `security.sml` pass cleanly.

### M15: Standalone Examples (`examples/realinf/`), Benchmarks & 16 MiB Bomb Proof -- `done 2026-12-10`

- **Deliverables:** `examples/realinf/constants_cancellation_and_precision.{build,sml}`,
  `examples/realinf/special_functions_and_complex_plane.{build,sml}`, and
  `examples/realinf/cas_numerical_engine.{build,sml}` registered as
  `gate = RuneOnly` in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  `tests/lib/realinf/bench.sml`, and `tests/runner/realinf-bomb-bound.sml` wired
  as `realinf/@bomb-bound` in [tools.sml](../../../tests/runner/tools.sml).
- **Acceptance:** All 3 examples compile cleanly (`RUNE_LINT=2`), pass default,
  `--help`, and `--out DIR` modes (with visually inspected PNG / validated
  SVG 2 / `%PDF-2.0` outputs on the 2 plotting examples),
  `ExampleProjects.audit ()` passes, `-O2 --count --bench` table captured, and
  `realinf-bomb-bound.sml` rejects all 6 bomb classes cleanly under
  `--heap-size 16777216 --heap-limit 16777216`.

### M16: Full `runedoc` Pages, Install Verification & Final Sign-Off -- `done 2026-12-10`

- **Deliverables:** Generated `docs/lib/realinf/`, refreshed `docs/lib/README.md`
  (`## Mathematics`), `lib/realinf` wired into `REPL_LIBS` / `docs_lib` /
  `DOCS_OVERVIEW` in [Makefile](../../../Makefile) and `replLibs` /
  `exampleLibraries` in [tools.sml](../../../tests/runner/tools.sml), Rune-only
  note updated in [AGENTS.md](../../../AGENTS.md), and `## Outcome` recorded in
  [realinf.md](realinf.md).
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier docs-consistency`, `bin/rune-test run --tier test-lib`
  (incl. `realinf/@bomb-bound`, `realinf/@check`, `realinf/@examples`, and all
  3 `RuneOnly` examples), `bin/rune-test run --tier test-repl`,
  `bin/rune-external realinfconf --oracle-check` (`14/14 PASS`),
  `bin/rune-test run 'cross/@examples'`, `bin/rune-test run 'scenarios/install/rbc'`,
  `make check`, and `0` non-ASCII bytes / `0` `_prim` across `lib/realinf/`.

---

## References

### Foundational Papers, Books & Standards

- **NIST DLMF**, *Digital Library of Mathematical Functions* (https://dlmf.nist.gov/); **IEEE Std 754-2019**; **W. Kahan (1987)**, *Branch Cuts for Complex Elementary Functions, or Much Ado About Nothing's Sign Bit*, in *The State of the Art in Numerical Analysis*, Oxford Univ. Press, 165-211.
- **R. P. Brent & P. Zimmermann (2010)**, *Modern Computer Arithmetic* (Cambridge University Press).
- **L. Fousse, G. Hanrot, V. Lef\`evre, P. P\'elissier & P. Zimmermann (2007)**, *MPFR: A Multiple-Precision Binary Floating-Point Library with Correct Rounding*, ACM TOMS 33(2), Article 13.
- **A. Enge, M. Gastineau, P. Th\'eveny & P. Zimmermann**, *MPC: A Library for Multiprecision Complex Arithmetic with Exact Rounding* (https://www.multiprecision.org/mpc/).
- **N. Revol & F. Rouillier (2005)**, *Motivations for an Arbitrary Precision Interval Arithmetic and the MPFI Library*, Reliable Computing 11(4), 275-290.
- **F. Johansson (2014)**, *Fast and Rigorous Computation of Special Functions to High Precision*, PhD Thesis, RISC, JKU Linz.
- **F. Johansson (2017)**, *Arb: Efficient Arbitrary-Precision Midpoint-Radius Interval Arithmetic*, IEEE Trans. Computers 66(8), 1281-1292 (arXiv:1611.02831).
- **F. Johansson (2018)**, *Numerical Integration in Arbitrary-Precision Ball Arithmetic*, ICMS 2018 / LNCS 10931, 255-263 (arXiv:1802.07942).
- **F. Johansson (2019)**, *Computing Hypergeometric Functions Rigorously*, ACM TOMS 45(3), Article 30 (arXiv:1606.06977).
- **F. Johansson (2021)**, *Calcium: Computing in Exact Real and Complex Fields*, ISSAC 2021, 225-232 (arXiv:2011.01760).
- **H.-J. Boehm, R. Cartwright, M. Riggle & M. J. O'Donnell (1986)**, *Exact Real Arithmetic: A Case Study in Higher Order Programming*, LFP 1986, 162-173; **H.-J. Boehm (2020)**, *Towards an API for the Real Numbers*, PLDI 2020, 562-576.
- **V. M\'enissier-Morain (1994)**, *Arithm\'etique exacte*, PhD Thesis, Universit\'e Paris 7; **J.-C. Filli\^atre (2007)**, *Creal: Exact Real Arithmetic in OCaml*.
- **R. O'Connor (2008)**, *Certified Exact Transcendental Real Number Computation in Coq*, TPHOLs 2008 / LNCS 5170, 246-261; **M. Kone\v{c}n\'y**, *AERN2: Approximating Exact Real Numbers in Haskell*.
- **N. T. M\"uller (2000)**, *The iRRAM: Exact Arithmetic in C++*, CCA 2000 / LNCS 2064, 222-252; **B. Lambov (2006)**, *RealLib: An Efficient Implementation of Exact Real Arithmetic*, Mathematical Structures in Computer Science 17(1), 81-98.
- **J. E. Vuillemin (1990)**, *Exact Real Computer Arithmetic with Continued Fractions*, IEEE Trans. Computers 39(8), 1087-1105; **A. Edalat & P. J. Potts (1997)**, *A New Representation for Exact Real Numbers*, MFPS 1997 / ENTCS 6, 119-132.
- **D. Richardson (1968)**, *Some Undecidable Problems Involving Elementary Functions of a Real Variable*, J. Symbolic Logic 33(4), 514-520.
- **D. V. Chudnovsky & G. V. Chudnovsky (1988)**, *Approximations and Complex Multiplication According to Ramanujan*, Ramanujan Revisited, 375-472; **B. Haible & T. Papanikolaou (1998)**, *Fast Multiprecision Evaluation of Series of Rational Numbers*, ANTS-III / LNCS 1423, 338-350.
- **R. P. Brent & E. M. McMillan (1980)**, *Some New Algorithms for High-Precision Computation of Euler's Constant*, Math. Comp. 34(149), 305-312; **T. Amdeberhan & D. Zeilberger (1997)**, *Hypergeometric Series Acceleration via the WZ Method*, Electron. J. Combin. 4(2).
- **M. S. Paterson & L. J. Stockmeyer (1973)**, *On the Number of Nonscalar Multiplications Necessary to Evaluate Polynomials*, SIAM J. Comput. 2(1), 60-66; **D. M. Smith (1989)**, *Efficient Multiple-Precision Evaluation of Elementary Functions*, Math. Comp. 52(185), 131-134.
- **R. Spira (1971)**, *Calculation of the Gamma Function by Stirling's Formula*, Math. Comp. 25(114), 317-322; **F. W. J. Olver (1997)**, *Asymptotics and Special Functions* (AK Peters).
- **B. C. Carlson (1995)**, *Numerical Computation of Real or Complex Elliptic Integrals*, Numerical Algorithms 10, 13-26; **R. M. Corless, G. H. Gonnet, D. E. G. Hare, D. J. Jeffrey & D. E. Knuth (1996)**, *On the Lambert W Function*, Adv. Comput. Math. 5, 329-359.
- **S. M. Rump (1999, 2010)**, *INTLAB -- Interval Laboratory* / *Verification Methods: Rigorous Results Using Floating-Point Arithmetic*, Acta Numerica 19, 287-449; **N. J. Higham (2009)**, *The Scaling and Squaring Method for the Matrix Exponential Revisited*, SIAM Review 51(4), 747-764.
- **A. K. Lenstra, H. W. Lenstra Jr. & L. Lov\'asz (1982)**, *Factoring Polynomials with Rational Coefficients*, Math. Ann. 261, 515-534; **H. R. P. Ferguson, D. H. Bailey & S. Arno (1999)**, *Analysis of PSLQ, an Integer Relation Finding Algorithm*, Math. Comp. 68(225), 351-369.
- **H. Takahasi & M. Mori (1974)**, *Double Exponential Formulas for Numerical Integration*, Publ. RIMS 9, 721-741; **D. H. Bailey, K. Jeyabalan & X. S. Li (2005)**, *A Comparison of Three High-Precision Quadrature Schemes*, Experimental Math. 14(3), 317-329; **K. Petras (2002)**, *Self-Validating Integration and Approximation of Piecewise Analytic Functions*, J. Comput. Appl. Math. 145, 345-359.
- **R. E. Moore (1966)**, *Interval Analysis* (Prentice-Hall); **R. Krawczyk (1969)**, *Newton-Algorithmen zur Bestimmung von Nullstellen mit Fehlerschranken*, Computing 4, 187-201.

### Reference Implementations & Live Host Oracles

- **FLINT 3.0.1 / Arb** (`/usr/include/flint/{arb,acb,acb_elliptic,acb_hypgeom,acb_mat,arb_calc}.h`, `-lflint`), **PARI/GP 2.15.4** (`/usr/bin/gp -q`), **GNU MPFR 4.2.1** & **GNU MPC 1.3.1** (`python3-gmpy2 2.1.5` & `/usr/include/{mpfr,mpc}.h`), **Python 3.12.3 + `mpmath 1.2.1`** (`mpmath.mp` & `mpmath.iv`), **Python `SymPy 1.12`**, and **GNU `bc` (`/usr/bin/bc -l`) + Python `decimal 1.70` / `fractions`**.

### Related Rune Documents

- [gmp.md](../gmp.md) (GMP-backed `IntInf` + 30-bit-limb SML fallback)
- [prolog.md](../language/prolog.md) (`lib/rational` `M1` & Rune-only `D17`)
- [logic.md](logic.md) (`lib/logic`: `Groebner` exact multivariate polynomials, Rune-only `D11`)
- [finance.md](finance.md), [calendar.md](calendar.md), [plot.md](plot.md) (Rune-only library, conformance & bomb-bound precedents)
- [repl.md](../../repl.md) & [plans/repl.md](../repl.md) (`rune-repl`, `Compiler.addPrettyPrinter`, `RuneShow`)
- [build.md](../../build.md) (`library.build`, `LibraryIndex`, `annotate "demand"`)
- [doc-comments.md](../../doc-comments.md) (`runedoc` doc-comment language, usage heads, `Example:` claims)

---

## Outcome

All seventeen milestones (`M0`-`M16`) completed on 2026-12-10 in the
`realinf_roadmap_plan` worktree with strict scope isolation (`lib/basis/`,
`lib/rational/`, `lib/math/`, `lib/logic/`, `lib/plot/`,
[libhosts.sml](../../../tests/runner/libhosts.sml), and the separate `notes`
worktree left completely untouched).

### What Shipped

- **Zero-graphics, Rune-only `lib/realinf` (`Area: Mathematics`, 14 public signatures & 14 structures, 28 `.sml` files totaling 28,816 lines + `library.build` + `README.md`):**
  - **Layer 1:** `Mag` (`MAG`) and `BigFloat` (`BIG_FLOAT`) -- $O(1)$ upward/lower-rounded 30-bit-significand error bounds, canonical odd-mantissa dyadic floating-point over GMP-backed `IntInf` with all 5 IEEE-754 rounding modes, Newton `isqrt`, `fma`, `BudgetError` guards, and lossless `Rational`/`Real`/decimal/hex codecs.
  - **Layer 2:** `RealBall` (`REAL_BALL`), `ComplexBall` (`COMPLEX_BALL`), `RealConst` (`REAL_CONST`, 15 cached constants incl. Chudnovsky $\pi$ and Brent-McMillan $\gamma$), `RealElem` (`REAL_ELEM`, 44 real elementary functions), `ComplexElem` (`COMPLEX_ELEM`, 34 complex elementary functions with NIST DLMF / Kahan branch cuts and cut-crossing widening), `BallSeries` (`BALL_SERIES`, truncated power series & AD jets), `SpecialBall` (`SPECIAL_BALL`, 95 members covering Bernoulli, Gamma/Beta/incomplete, `erf`/Fresnel/`Ei`/`Si`/`Ci`, Riemann/Hurwitz $\zeta$, polylog/Clausen, Bessel/Airy, 8 orthogonal polynomial families, ${}_0F_1$/${}_1F_1$/${}_2F_1$/${}_pF_q$, complete elliptic $K$/$E$/$\Pi$, Carlson $R_F$/$R_D$/$R_J$, modular-reduced Jacobi $\theta_1\dots\theta_4$, Weierstrass $g_2, g_3, \Delta, \wp, \wp', \zeta_W, \sigma$, and Lambert $W_k$), `BallLinAlg` (`BALL_LINALG`, dense real/complex certified linear algebra, eigenvalues, `lllReduce`, and `pslq`), and `BallCalc` (`BALL_CALC`, adaptive Gauss-Legendre, tanh-sinh quadrature, Euler-Maclaurin summation, interval Newton / Krawczyk roots, and exact polynomial root isolation).
  - **Layer 3 & REPL:** `RealInf` (`REAL_INF`), `ComplexInf` (`COMPLEX_INF`), and `RealInfRepl` (`REAL_INF_REPL`) -- demand-driven precision-cached computable reals & complexes with an exact `Rational` / Gaussian-rational fast-path, CAS lifting constructors (`fromBallOracle`, `fromAdaptive`, `fromPolyRoot`, `fromIntegral`), budgeted comparisons, always-terminating formatters, and automatic `Compiler.addPrettyPrinter` registrations for `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t`.
  - **Audit & `runedoc` coverage:** `0` non-ASCII bytes and `0` `_prim` occurrences across `lib/realinf/*.{sml,build}`; `RUNE_LINT=2 bin/rune --library realinf --basis-check` OK; `bin/runedoc --lint` `0` diagnostics; `835/835` (`100%`) signature entries and `765/765` (`100%`) functions documented with usage heads; `16/16` doc examples passing; `60` generated files in [docs/lib/realinf/](../../lib/realinf/README.md); `realinf` listed under `## Mathematics` in [docs/lib/README.md](../../lib/README.md).
- **Option R2 `rune-repl` Integration (`src/repl/` & `lib/compiler/util/color.sml`):**
  - Added repeatable `--library NAME` and `--lib DIR` CLI options in [front.sml](../../../src/repl/front.sml), `ReplSession.loadLibrary` / `setLibDir` / `markLibraries` / `restoreMarkedLibraries` in [session.sml](../../../src/repl/session.sml) (loading `requires` closure in `Source.Ascii` with `Translate.printerTarget` active and distinct `"repl-lib"` cache tags, exposing only `exports`), `:load NAME` command and tab completion in [commands.sml](../../../src/repl/commands.sml) / [complete.sml](../../../src/repl/complete.sml) / [repl.sml](../../../src/repl/repl.sml), semantic `"syn.imaginary"` italic role in [color.sml](../../../lib/compiler/util/color.sml) (with refreshed `docs/lib/palette/{palette.css,palette.json}`), documentation in [docs/repl.md](../../repl.md), and live transcript tests in [library_realinf.in](../../../tests/repl/library_realinf.in).
- **Unit, Property, Security & Benchmark Suites (`tests/lib/realinf/`, 11 files, 54 `Test.it` cases):**
  - `mag_bigfloat.sml` (`8`), `balls_const.sml` (`7`), `elem_series.sml` (`7`), `special_part1.sml` (`3`), `special_part2.sml` (`2`), `special_part3.sml` (`3`), `linalg_calc.sml` (`5`), `realinf_complexinf.sml` (`4`), `props.sml` (`5`), `security.sml` (`6`), and `bench.sml` (`4` smoke cases + `--bench`).
- **Live 7-Oracle Differential Conformance (`tests/runner/realinfconf.sml`, wired into `bin/rune-external realinfconf`):**
  - `14/14 PASS, 0 fail, 0 skipped` under both `--no-oracle` (offline functional equations, Wronskians, ODE & ball containment) and `--oracle-check` against all 7 live host reference oracles (**FLINT 3.0.1 / Arb**, **PARI/GP 2.15.4**, **GNU MPFR 4.2.1 & GNU MPC 1.3.1** via `gmpy2 2.1.5` / C headers, **Python `mpmath 1.2.1`**, **SymPy 1.12**, **GNU `bc 1.07.1`**, and **Python `decimal 1.70` / `fractions`**):
    1. `bigfloat-5modes-vs-mpfr`: `ARB_OK 975/975` + `gmpy2-MPFR 72` checks across 24..2048b.
    2. `decimal-codecs-vs-mpfr-bc-decimal`: `ARB_OK 270/270` + `decimal+fractions 22` checks + `bc`.
    3. `constants-1000digits-vs-arb-mpfr-mpmath`: `ARB_OK 45/45` + `mpmath` & `PARI/GP` 1,000+ digits (`15/15` constants at 128/512/3500b).
    4. `real-elem-vs-arb-mpfr-mpmath`: `ARB_OK 48/48` + `mpmath+MPFR 7+48` checks across all 44 real elementary functions.
    5. `complex-elem-branchcuts-vs-arb-mpc-mpmath`: `ARB_OK 113/113` + `MPC 1.3.1 + mpmath` across all 4 quadrants and branch-cut-crossing balls.
    6. `gamma-beta-incomplete-vs-arb-mpfr-mpmath`: `ARB_OK 22/22` + 300-digit `Arb+MPFR+mpmath+SymPy`.
    7. `erf-fresnel-expint-vs-arb-mpfr-mpmath`: `ARB_OK 22/22` + `MPFR+mpmath`.
    8. `zeta-hurwitz-polylog-vs-arb-pari-mpmath`: `ARB_OK 14/14` + `PARI` + `mpmath+SymPy`.
    9. `bessel-airy-vs-arb-pari-mpmath`: `ARB_OK 18/18` + `PARI` + `MPFR+mpmath` + Wronskians.
    10. `ortho-hypergeom-vs-arb-mpmath-sympy`: `ARB_OK 15/15` + `mpmath+SymPy` (8 orthogonal families + `0F1`/`1F1`/`2F1`/`3F2`).
    11. `elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath`: `ARB_OK 25/25` + `PARI` (`ellwp`/`ellzeta`/`ellsigma`/`lambertw`) + `mpmath`.
    12. `linalg-lll-pslq-vs-arb-pari-sympy`: `ARB_OK 3/3` + `PARI` (`mathilbert`/`qflll`/`lindep`) + `SymPy` + `mpmath.pslq`.
    13. `quadrature-roots-series-vs-arb-pari-mpmath`: `ARB_OK 4/4` + `PARI` (`intnum`/`polroots`) + `mpmath+SymPy`.
    14. `realinf-cancellation-cas-vs-arb-sympy-mpmath`: `ARB_OK 1/1` + `SymPy(evalf 200)+mpmath` (Rump exact `-54767/66192`, Ramanujan, `fromPolyRoot`, `fromIntegral`, unseparated zeros).
- **Three Standalone `RuneOnly` Examples (`examples/realinf/`, zero compile warnings, registered in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)):**
  - `constants_cancellation_and_precision` (1,000+ digit constants, Rump/Ramanujan/Wilkinson vs IEEE-754 cancellation, non-hanging `sin(pi)` and `exp(i*pi)+1`).
  - `special_functions_and_complex_plane` (50+ digit Hardy $Z(t)$ zeros, 80-digit Weierstrass ODE, `--out DIR` validated PNG + SVG 2 + `%PDF-2.0`).
  - `cas_numerical_engine` (Wilkinson $W_{15}$ & Mignotte root isolation/lifting, 20x20 Hilbert solve/inverse, PSLQ minimal polynomials & Machin relations, tanh-sinh singular integral, `--out DIR` validated PNG + SVG 2 + `%PDF-2.0`).
- **16 MiB Fixed-Heap Bomb-Resistance Proof ([realinf-bomb-bound.sml](../../../tests/runner/realinf-bomb-bound.sml) -> `realinf/@bomb-bound`):**
  - `PASS realinf-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit` under `--heap-size 16777216 --heap-limit 16777216` (huge-exponent parse/scale, extreme-precision & misaligned-addition, 80-doubling shared DAG & depth `> 4096` `PrecisionLimit`, unseparated zero & half-ULP tie termination, near-pole/divergent special bombs, and quadrature/multiplicity-20/oversized-matrix/PSLQ bombs).

### Benchmarks (`-O2 --count`, `tests/lib/realinf/bench.sml --bench`)

`runevm: count: 331306181 instructions, 679179136 bytes, 14036857 objects`

| Workload | Scope | Time (ms) | Throughput | Details |
|---|---|---:|---:|---|
| `RealConst` (`pi`, `e`, `gamma`, `zeta(3)`) | 1,000 digits (3322b) | 91.6 | 43.7 const/s | `acc=3320/3320b` |
| `RealConst` (`pi`, `e`, `gamma`, `zeta(3)`) | 10,000 digits (33220b) | 3285.5 | 1.2 const/s | `acc=33218/33218b` |
| `elem` + `special` + Weierstrass `wp` | 500 digits (1661b) | 956.5 | 7.3 eval/s | `wp acc=1655b` |
| Rump-verified Hilbert matrix solve | 30x30 at 384b | 2814.4 | 0.4 solve/s | `x0=[1 +/- 7.569e-92], acc=301b` |
| LLL (8x8) + PSLQ (Machin) | 192b / 256b | 67.9 | 29.4 op/s | `rows=8, pslq=ok` |
| tanh-sinh `int_0^1 ln(x)/sqrt(x)` | 160b / 110b tol | 1144.3 | 0.9 int/s | `[-4 +/- 8.879e-33], acc=107b` |
| **TOTAL (all realinf benchmarks)** | M16 suite | **8360.2** | -- | deterministic offline `lib/realinf` |

### Verification Gates

- `make docs && make check-docs-generated` (run with bootstrap inputs preserved via `-o build/bootstrap/boot.host`): **PASS (0)** (`basis-check: OK (278 files)`, `lint-docs: OK`, `docs/lib/realinf` 60 files up to date, `docs/lib/README.md` up to date, `docs/lib/palette` up to date).
- `bin/rune-test run 'lib/realinf/*' 'lib/examples/realinf/*'`: **22/22 PASS** (`161.4s` wall).
- `bin/rune-external realinfconf --oracle-check`: **14/14 PASS** (`0 fail, 0 skipped`); `--no-oracle`: **14/14 PASS** (`0 fail, 0 skipped`).
- `bin/rune-test run --tier test-repl`: **10/10 PASS** (`186.3s` wall).
- `bin/rune-test run --tier test-diagnostics`: **21/21 PASS** (`3.7s` wall).
- `bin/rune-test run 'cross/@examples'`: **6/6 PASS** (`5 PASS, 1 SKIP` -- host compilers skipped where absent on machine; `ExampleProjects.audit ()` PASS).
- `bin/rune-test run 'scenarios/install/rbc'`: **6/6 PASS** (`169.4s` wall).
- `bin/rune-test run --tier bootstrap`: **7/7 PASS** (`35.5s` wall).
- `bin/rune-test run low-level/plans`: **6/6 PASS** (`2.3s` wall).
- `bin/rune-test run --tier docs-consistency`: **11/11 PASS**.
- `bin/rune-test run --tier test-lib`: **494/496 PASS** (all `lib/realinf/*` and `lib/examples/realinf/*` suites passed `22/22`; only `lib/zmtp/@interop` and `lib/jupyter/@interop` failed due to sandbox socket restrictions).
- ASCII / `_prim` audit across `lib/realinf/`: **0** non-ASCII bytes and **0** `_prim` occurrences in `.sml`/`.build`.

### Related Rune Documents

- [build.md](../../build.md) (`library.build`, `LibraryIndex`, `annotate "demand"`)
- [doc-comments.md](../../doc-comments.md) (`runedoc` doc-comment language, usage heads, `Example:` claims)
