# Pillar 10 Roadmap: Unified `lib/compat/nag`, `nagconf` Multi-Oracle Harness, 16 MiB Bombs, Benchmarks & Examples

Sub-roadmap of [../nag.md](../nag.md) (`P10`). Unifies the ten vertically
sliced chapter-scoped facades (`lib/compat/nag/{base,core,linalg,sparsefft,
interp,diffeq,pde,opt,stats,finance}`) under a top-level **`lib/compat/nag`**
(`Nag`) facade, delivers the complete 100%-offline multi-oracle verification
harness **`bin/rune-external nagconf`** with mechanical 51-chapter Mark 31.1
completeness checking, proves 16 MiB fixed-heap bomb bounds across all new and
extended numerical libraries, and ships deterministic `-O2 --count` benchmarks,
six standalone `RuneOnly` examples, and complete `runedoc` / `math.md` sign-off.

Depends on: **Pillars 1-9** (note: `tests/runner/nagconf.sml` and
`lib/compat/nag/base` are scaffolded at `P0.M6` so Pillars `P1`-`P9` plug in
their vertical slices incrementally, while Pillar 10 performs final
cross-pillar integration and campaign sign-off).

---

## Per-Vendor Isolated `lib/compat/nag/*` Architecture (`D10`)

```text
lib/compat/nag/
  base/       -> NagA02, NagM01, NagX01, NagX02, NagX03, NagX05
  core/       -> NagC02, NagC05, NagC06Series, NagD01, NagD04, NagS
  linalg/     -> NagF01, NagF02, NagF03, NagF04, NagF05, NagF06, NagF07, NagF08, NagF10, NagF16
  sparsefft/  -> NagC06, NagC09, NagF11, NagF12
  interp/     -> NagE01, NagE02
  diffeq/     -> NagD02, NagD05
  pde/        -> NagD03, NagD06
  opt/        -> NagE04, NagE05, NagH
  stats/      -> NagG01, NagG02, NagG03, NagG04, NagG05, NagG07, NagG08, NagG10, NagG11, NagG12, NagG13, NagG22
  finance/    -> NagS30
  library.build -> Nag (unified chapter index + convenience short-name & long-name re-exports)
```

### Standing Compatibility Invariants
1. **Strict Per-Vendor Isolation (`docs-compat-isolation`):** Zero libraries
   under `lib/` outside `lib/compat/nag*` may depend on `compat/nag*`, and
   `lib/compat/nag*` may NEVER depend on `compat/pari*` or `compat/magma*`.
2. **Two-Level Flattened `runedoc` Paths:** Every sub-library renders cleanly
   under `docs/lib/compat/nag-<slice>` (e.g., `docs/lib/compat/nag-opt`,
   `docs/lib/compat/nag-stats`), keeping `--basis-docs ../../basis` uniform.
3. **Zero Algorithmic Logic Inside `lib/compat/nag/*`:** Every routine is a
   thin adapter unpacking NAG-shaped records/options/handles, delegating to
   Layer 1 (`lib/math/*`, `lib/tensor`, `lib/sparse`, `lib/fft`, `lib/stats*`,
   `lib/finance`, `lib/geom2d`, `lib/mesh`, `lib/random`, `lib/collections`,
   `lib/calendar`), and formatting outputs/status codes.
4. **Canonical Dual Naming + Pure Immutable Handles:** Every active routine is
   exposed under its canonical 5/6-character NAG short name (`c02af`, `d01rj`,
   `e04ra`, `f07ad`, `f10ca`, `g01ea`, `s15ae`, `s30aa`) AND its descriptive
   CL/FL long-name alias (`nag_zeros_poly_complex`, `nag_opt_handle_init`,
   ...), with superseded legacy routines cleanly aliased to modern replacements
   and `E04`/`G05`/`G22`/`C09`/`F11`/`F12` handles modeled as pure immutable
   SML values.

---

## Five-Tier 100%-Offline Multi-Oracle Harness (`bin/rune-external nagconf`)

`tests/runner/nagconf.sml` follows `ConfHarness` (`--oracle-check` strict,
`--no-oracle` offline golden-only, `--only <p0..p9|chapter|suite>`,
`--filter SUBSTR`, `--list`, `--max-failures N`, `-v`, zero hardcoded host
paths; env-var overrides + `PATH` discovery):

| Tier | Offline Oracle / Fixture Source | Probed Binary / Path | Chapters Verified |
|---|---|---|---|
| **Tier 1** | **Python 3.12 Scientific Stack** (`SciPy 1.11`, `NumPy 1.26`, `mpmath 1.2`, `SymPy 1.12`, `PyWavelets 1.1`, `scikit-learn 1.4`, `NetworkX 2.8`) | `PYTHON_BIN` / `python3` | `A02`, `C02`, `C05`, `C06`, `C09`, `D01`, `D02`, `D04`, `E01`, `E02`, `E04`, `E05`, `F01`-`F12`, `F16`, `G01`-`G05`, `H`, `S01`-`S22`, `X01`-`X03` |
| **Tier 2** | **R 4.3.3 Statistical Stack** (`stats`, `MASS`, `Matrix`, `mgcv`, `nlme`, `survival`, `splines`, `cluster`, `boot`, `KernSmooth`, `spatial`) | `RSCRIPT_BIN` / `Rscript` | `E01`/`E02` splines, `G01`-`G04`, `G07`, `G08`, `G10`-`G13`, `G22`, `M01` ranking |
| **Tier 3** | **High-Precision C & Certified Rune Oracles** (`FLINT 3 / Arb`, `MPFR`, `PARI/GP`, and Rune's own `lib/math/realinf` `RealBall`/`ComplexBall`) | `PARI_GP_BIN`, built-in `realinf` | ULP-level checks on `S01`-`S22`, `X03` exact inner products, `C02` polynomials, `D01` quadrature, `F01` matrix functions |
| **Tier 4** | **Independent Mathematical Self-Verifiers** | Built into Rune | KKT optimality & strong duality, backward stability $\|Ax-b\|/(\|A\|\|x\|)$, $\|Q^T Q - I\|$, Wronskians, PDE/ODE/DAE/BVP/IE empirical convergence order $O(h^p)$, Parseval/wavelet perfect reconstruction, mesh Euler/Delaunay/angle invariants, put-call & PDE-analytic option parity, PELT exact DP equivalence |
| **Tier 5** | **Committed Published Reference Suites** (`tests/external/nag/golden/`) | 100% offline JSON/TSV in repo | **NIST StRD** (univariate, ANOVA, linear/nonlinear regression), **DLMF / Cody / Amos** special-function edge vectors, **Hock-Schittkowski** (30+ NLP problems), **Mor\'e-Garbow-Hillstrom** (35 NLLS/root problems), **Hairer-Wanner / DETEST** (stiff ODE/DAE/BVP), **Netlib LP / Maros-M\'esz\'aros QP / MIPLIB-small**, **Matrix Market**, **Joe-Kuo Sobol** vectors, and **Haug `S30`** option tables |

Optional soft-detection: if additional open-source packages (`statsmodels`,
`cvxpy`, `glpsol`, `octave`) are present on a workstation, `nagconf` enables
extra cross-checks automatically without making them mandatory dependencies.

---

## 16 MiB Fixed-Heap Bomb Suite, Benchmarks & Standalone Examples

### 1. 16 MiB Fixed-Heap Bomb Proof (`tests/runner/nag-bomb-bound.sml` -> `math/@nag-bomb-bound`)
Runs under `--heap-size 16777216 --heap-limit 16777216` exercising adversarial
inputs across every new and extended numerical library:
- `lib/math/float`: degree-1000 Wilkinson polynomial, $1/x^2$ non-integrable
  singularity, 50-D cubature cap, divergent series acceleration.
- `lib/tensor` & `lib/sparse` & `lib/fft`: oversized matrix/FEAST/3D-DWT cap
  checks, singular systems in `gesvx`/`CARE`.
- `lib/math/interp`: collinear/duplicate scattered sites, oversized grid/knot
  counts, degenerate high-degree Remez/Pad\'e.
- `lib/math/diffeq` & `lib/math/pde` & `lib/geom2d`: finite-time blowup ODE
  $y'=y^2$, inconsistent singular DAE, unsolvable BVP, self-intersecting CDT
  polygon, impossible quality angle bound, oversized 3D elliptic grid.
- `lib/math/opt` & `lib/math/opt/io`: infeasible/unbounded LP/SOCP/SDP/NLP,
  exponential MILP branch-and-bound capped by `OptLimits.strict.maxBbNodes`,
  oversized MPS byte cap.
- `lib/stats*` & `lib/finance`: high-dim MV CDF / excessive VARMA lag / huge
  formula interaction explosion / huge PELT series / out-of-bounds implied vol
  and oversized option grid.
Every single bomb must terminate cleanly with a structured status or
`<Lib>Error.Error` / `MathError.Error` with zero VM OOM aborts.

### 2. Deterministic `-O2 --count` Benchmarks (`tests/lib/math/nag_bench.sml`)
Tracks instruction and allocation counts across representative workloads in
all 10 numerical pillars: Bessel/Airy/hypergeometric evaluation bursts,
Genz-Malik 6D & Smolyak 10D quadrature, `Lapack` `ggsvd3`/`funm`/`rsvd`,
FEAST interior cluster eigensolve, 3D DWT, FITPACK 2D B-spline surface &
modified Shepard scattered interpolation, Hairer-Wanner stiff Robertson/HIRES
Radau & BVP collocation, 2D CDT + P1-FEM Poisson solve & Sod shock tube WENO5,
Netlib LP + SOCP + Hock-Schittkowski filter-IPM + small MILP, Genz 8D MV Normal
CDF + Qi-Sun 100x100 Nearest Correlation + PELT 10,000-point changepoints, and
vectorized Heston/Barrier/J\"ackel IV option grids.

### 3. Six Standalone `RuneOnly` Examples (`examples/math/`)
Registered in `tests/runner/exampleprojects.sml`, each supporting default run,
`--help`, and optional `--out DIR` plot/report export:
1. `examples/math/chemical_dae_pde/` -- Stiff Robertson DAE (`lib/math/diffeq`)
   + 1D advection-diffusion-reaction MOL (`lib/math/pde`) + sensitivity check.
2. `examples/math/fem_mesh_poisson/` -- Planar multi-hole domain -> 2D CDT
   Ruppert refinement (`lib/geom2d`) -> P2-FEM Poisson & FEAST interior
   eigenmodes (`lib/math/pde` + `lib/sparse`).
3. `examples/math/portfolio_conic_opt/` -- Historical returns -> Qi-Sun
   Nearest Correlation Matrix (`lib/stats/multivar`) -> SOCP mean-variance /
   CVaR portfolio optimization (`lib/math/opt`) -> MPS/SDPA export (`opt/io`).
4. `examples/math/scattered_surface_fit/` -- Noisy 2D/3D scattered terrain ->
   Renka modified Shepard & FITPACK automatic-knot smoothing surface
   (`lib/math/interp`) -> Sobol QMC volume integration (`lib/math/float`).
5. `examples/math/time_series_changepoints/` -- Financial/sensor series ->
   PELT changepoint segmentation + VARMA & Unscented Kalman tracking + circulant-
   embedding fBm simulation (`lib/stats` + `lib/random`).
6. `examples/math/exotic_options_desk/` -- Vectorized Heston calibration +
   Reiner-Rubinstein Barrier + Asian/Lookback + Bjerksund-Stensland American +
   J\"ackel implied vol smile (`lib/finance/OptionPricing` `S30`).

---

## Milestone DAG (`P10.M0`-`P10.M6`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P10.M0** | Draft and verify verbatim `lib/compat/nag/nag_sig.sml` with `rune --typecheck-only` & `runedoc --lint` (note: `tests/runner/nagconf.sml` is already scaffolded at `P0.M6`) | `P1`-`P9` |
| **P10.M1** | Implement unified `lib/compat/nag` (`Nag`) re-exporting all 10 chapter-scoped compat facades with canonical short names & descriptive long-name aliases | `P10.M0` |
| **P10.M2** | Complete `bin/rune-external nagconf` unifying all 5 offline oracle tiers + mechanical 51-chapter Mark 31.1 completeness ledger verifier | `P10.M1` |
| **P10.M3** | Complete 16 MiB fixed-heap `math/@nag-bomb-bound` across all new and extended numerical libraries + `tests/lib/math/nag_bench.sml` `-O2 --count` benchmarks | `P10.M1` |
| **P10.M4** | Six standalone `RuneOnly` examples under `examples/math/` registered in `tests/runner/exampleprojects.sml` | `P10.M1` |
| **P10.M5** | Full `runedoc` pages (`docs/lib/math/{interp,diffeq,pde,opt}*`, `docs/lib/stats/multivar`, `docs/lib/compat/nag*`, refreshed `docs/lib/README.md`), `Makefile`/`components.tsv`/`docs/plans/math/math.md` wiring, and REPL `:load` verification | `P10.M2`-`P10.M4` |
| **P10.M6** | Final campaign sign-off: `make plans`, `make docs`, `make check-docs`, `make check-docs-generated`, `bin/rune-test --tier test-lib`, `test-repl`, `test-doc`, `pariconf --oracle-check`, `magmaconf --oracle-check`, `nagconf --oracle-check`, `math/@nag-bomb-bound`, `cross/@examples`, `make check-hosts HOSTS='mlton polyml'`, and `## Outcome` | `P10.M5` |
