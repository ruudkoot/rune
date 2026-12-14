# Roadmap: Financial Instruments, Multi-Curve & Volatility Calibration, Derivative Contract Combinators, Monte Carlo / PDE Pricing, Risk & XVA (`lib/finance`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`), 3D Geometry / Numerical
Math & Statistics / Font Shaping & LaTeX Math / 2D & 3D Vector Graphics /
Mathematical & Statistical Plotting ([plot.md](plot.md), `3bbec81121`), and
Human, Astronomical & Financial Calendars, Time Zones, Recurrences & Economic
Time Series ([calendar.md](calendar.md), `8ece67a7bc`) established Rune's
standards-compliant data-format, numerical, graphics, plotting, and financial
calendar foundations. Building cleanly on those sealed foundations—and keeping
`lib/unicode`, `lib/random`, `lib/digest`, `lib/math`, `lib/calendar`,
`lib/plot`, the compiler build plans (`rune.plan`, `runedoc.plan`,
`runeopt.plan`, `runeisa.plan`), and
[libhosts.sml](../../../tests/runner/libhosts.sml) completely untouched—this
roadmap designs and specifies **a strictly acyclic, zero-graphics, Rune-only
pure-SML '97 quantitative finance, derivatives pricing, risk, and XVA library
(`lib/finance`, `Area: Finance`)**, with zero C FFI (`no _prim`), compiled,
tested, and executed exclusively by Rune (`bin/rune` on `bin/runevm`, following
`D9` of [plot.md](plot.md) and [calendar.md](calendar.md), and `D42` of
[haskell98.md](../language/haskell98.md)):

- **Currency-Safe Monetary Algebra & Risk-Factor Taxonomy (`Money`):**
  ISO 4217 `Money.currency` codes with minor-unit decimal scales and default
  spot settlement lags, currency-checked `Money.amount` arithmetic preventing
  silent cross-currency addition, deterministic multi-currency `Money.bag`
  balances, typed `Money.market_id` / `Money.market_id_set` dependency
  identifiers, structured `Money.risk_factor_key` pillar keys, and ISDA SIMM /
  Basel III FRTB `Money.risk_class` tags (`Girr`, `CsrNonSec`, `EquityRisk`,
  `FxRisk`, `CommodityRisk`).
- **Multi-Curve Yield, ISDA Credit & Arbitrage-Free Volatility Calibration (`YieldCurve`, `CreditCurve`, `VolSurface`):**
  Post-2008 multi-curve bootstrapping separating **OIS / CSA discount curves**
  (`SOFR`, `ESTR`, `SONIA`, `TONA`), **tenor projection curves** (`3M`/`6M`
  IBOR/Term), and **FX-swap-implied cross-currency basis discount curves**
  enforcing covered interest-rate parity, paired with `LogLinearDiscount`,
  `MonotonePchipZero` (via `Spline.MonotonePchip`), and `LogCubicDiscount`
  interpolants; ISDA Standard piecewise-constant hazard-rate `CreditCurve`
  bootstrapping from par CDS quotes; and total-variance `VolSurface` models
  supporting **Gatheral `SVI`**, **Hagan `SABR`** (lognormal Black & normal
  Bachelier), **FX Delta smiles** (`ATM`, `25D`/`10D` Risk Reversal &
  Butterfly), Dupire local volatility, and calendar/butterfly arbitrage checks.
- **Point-in-Time Market, Immutable Historical Fixings & Realistic Synthetic Generators (`Market`, `SyntheticMarket`):**
  Strict separation between forward-looking bumpable **`Market.t`** quotes /
  calibrated curves / PSD correlation matrices (with **Higham 2002** nearest
  correlation matrix repair and Cholesky factorization) and immutable
  historical **`Market.fixings`** (past index resets and historical credit
  default events that are never bumped during sensitivity runs), per-component
  `Sha256` content fingerprints (`lib/digest`) with selective
  `Market.applyBump` recalibration, and `Random.gen`-seeded arbitrage-free
  **`SyntheticMarket`** generators (Nelson-Siegel-Svensson par curves, SVI/SABR
  surfaces, rating-tiered `AAA`..`CCC` CDS curves, factor-model PSD
  correlations, and historical fixing series).
- **Point-in-Time Legal Agreements & Netting/Collateral Hierarchy (`Legal`):**
  Point-in-time (`asOf`-filtered) counterparties (credit curves + positive /
  negative funding spreads), **ISDA 1992 / 2002 Master Agreements** governing
  close-out netting, and **VM / IM Credit Support Annexes (`CSA`)** modeling
  two-way / one-way posting, bilateral thresholds, minimum transfer amounts
  (`MTA`), independent amounts (`IA`), collateral remuneration curves, and
  **Margin Period of Risk (`MPoR`)**, with `Legal.resolveNettingSets`
  deterministically partitioning portfolios into unnetted singletons (where no
  enforceable ISDA MA exists), ISDA close-out netting sets, and CSA collateral
  pools.
- **Composable Derivative Contract Language & Canonical Asset-Class Instruments (`Contract`, `Instrument`):**
  Dual-layer representation pairing a **Peyton Jones–Eber–Seward (2000) /
  Bahr–Berthold–Elsman (2015)** multi-currency contract combinator DSL
  (`Contract.t` with path functionals `RunningMax`/`RunningMin`/`RunningAvg`,
  credit default triggers `DefaultedBy`, Bermudan/American `Anytime`, knock-out
  `Until`, static `dependencies`, algebraic `simplify`, and path-step residual
  reduction `advance`) with a strongly typed **`Instrument.t`** covering all 11
  canonical asset classes (`Cash`, `FxForward`, `FxSwap`, `FxOption`,
  `EquitySpot`, `EquityOption`, `EquityBasketOption`, `Bond`,
  `InterestRateSwap`, `Swaption`, `CapFloor`, `CreditDefaultSwap`) plus
  `CustomContract`, connected by a lossless canonical lowering
  `Instrument.toContract` and directed **`Instrument.trade`** (`ourParty` vs.
  `counterparty`) and **`Instrument.portfolio`** containers.
- **Analytical, 1D PDE & General Multi-Factor Correlated Monte Carlo Engines (`Pricing`, `MonteCarlo`):**
  Exact closed-form & semi-analytical engines (Black-Scholes-Merton,
  Garman-Kohlhagen, Black-76, Bachelier, **Heston 1993** Fourier integration
  via `Complex`, **Levy 1992** moment-matched basket approximation, multi-curve
  swap/bond/CDS analytics, Hull-White 1F Jamshidian swaptions), **1D
  Crank-Nicolson + Rannacher (1984) + Brennan-Schwartz PSOR PDE** (European,
  American, Bermudan, Barrier, discrete dividends), and a universal correlated
  multi-currency **`MonteCarlo`** engine combining **Hull-White 1-Factor**
  short rates (with exact affine conditional bond reconstruction
  $P_c(t_k, T; r_c(t_k))$), correlated FX, Equity (`GBM` / Local-Vol /
  **Andersen 2008 `QE` Heston**), and Cox credit intensities with counter-based
  **Common Random Numbers (`CRN`)** via `Random.hash`, antithetic variates, and
  **Longstaff-Schwartz (2001) `LSM`** QR regression (`LinAlg.leastSquaresQr`).
- **Portfolio Fair Value, Netting-Set XVA & Incremental Dependency-Filtered Risk (`Xva`, `Risk`):**
  Unified Fair Value (`valuePortfolioFairValue`) and linearized bilateral XVA
  (`valuePortfolioXva` across `UnilateralCva`, `BilateralCvaDva`,
  `FullLinearXva`: `EPE`, `ENE`, `EE`, `EffEPE`, `PFE`, `CVA`, `DVA`, `FCA`,
  `FBA`, `ColVA`, `MVA`, plus pre-deal marginal `incrementalXva`), zero nested
  Monte Carlo, and a dependency-filtered **`Risk.valuation_cache`** bump-and-reprice
  engine emitting **ISDA SIMM CRIF / Basel III FRTB SBA**-ready structured
  `Risk.sensitivity` records and desk risk ladders (`pv01`, `dv01Ladder`,
  `cs01Ladder`, `fxDeltaTable`, `eqGreeksTable`, `vegaMatrix`, `xvaSensitivities`).
- **Three Standalone `RuneOnly` Plot-Integrated Examples (`examples/finance/`):**
  `curves_surfaces_and_calibration`, `contracts_mc_and_pde`, and
  `portfolio_xva_and_risk` composing `lib/finance` directly with `lib/plot` and
  `PlotCalendar` (`-> Png`, `SvgDraw`, `PdfDraw`, all supporting `--out DIR`).
- **Explicit non-goals (with clean future-roadmap handoffs):**
  Real-time market data feeds, quote storage databases, and vendor adapters
  belong to a future market-data system roadmap (`SyntheticMarket` fills the
  gap cleanly in the interim). Full self-adjusting incremental pricing graphs
  and adjoint algorithmic differentiation (`AAD`) belong to a future
  incremental-pricing / fast-Greeks roadmap (prepared here via static
  `dependencies`, `Sha256` component fingerprints, selective `Market.applyBump`,
  and `Risk.valuation_cache`). Historical / Monte Carlo **Value-at-Risk
  (`VaR`) / Expected Shortfall (`ES`)**, **ISDA SIMM** aggregation weights, and
  **Basel III FRTB** capital rules belong to future regulatory-risk roadmaps
  (prepared here via `Money.risk_class`, `Money.risk_factor_key`, and
  CRIF-compatible `Risk.sensitivity` records). Compilation on non-Rune SML '97
  compilers (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope (`D11`).

Written on 2026-12-08 in the `xml_roadmap_documentation` worktree on top of
XML Part 1 (`c721e789cb`), XML Part 2 (`0b21e11455`), SVG (`68a43e2e9b`),
Image (`975bd07569`), PDF (`5b57373796`), Plot (`3bbec81121`), and Calendar
(`8ece67a7bc`). All eleven architectural decisions (`D1`–`D11`) were approved
by the owner on 2026-12-08.

What it rests on:

- **The codebase.** Inspection of sealed public interfaces across
  [civil_date_sig.sml](../../../lib/calendar/civil_date_sig.sml),
  [business_calendar_sig.sml](../../../lib/calendar/business_calendar_sig.sml),
  [date_range_sig.sml](../../../lib/calendar/date_range_sig.sml),
  [calendar_series_sig.sml](../../../lib/calendar/calendar_series_sig.sml),
  [complex_sig.sml](../../../lib/math/complex_sig.sml),
  [special_sig.sml](../../../lib/math/special_sig.sml),
  [dist_sig.sml](../../../lib/math/dist_sig.sml),
  [spline_sig.sml](../../../lib/math/spline_sig.sml),
  [linalg_sig.sml](../../../lib/math/linalg_sig.sml),
  [stats_sig.sml](../../../lib/math/stats_sig.sml),
  [random_sig.sml](../../../lib/random/random_sig.sml),
  [digest_sig.sml](../../../lib/digest/digest_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml), and
  [plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml), plus
  repository wiring in [Makefile](../../../Makefile),
  [AGENTS.md](../../../AGENTS.md), [tools.sml](../../../tests/runner/tools.sml),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **The specifications.** ISO 4217 currency codes, ISDA 1992 / 2002 Master
  Agreements & 2016 Variation Margin / Initial Margin Credit Support Annexes,
  ISDA 2006 / 2021 Definitions, ISDA Standard CDS Model (2009), ISDA SIMM CRIF
  sensitivity interchange conventions, and Basel III FRTB Sensitivities-Based
  Approach (`SBA`).
- **The literature & host reference oracles.** Peyton Jones, Eber & Seward
  (ICFP 2000), Bahr, Berthold & Elsman (ICFP 2015), Andersen & Piterbarg
  (2010), Henrard (2014), Hull & White (1990), Black & Scholes (1973),
  Garman & Kohlhagen (1983), Black (1976), Bachelier (1900), Heston (1993),
  Andersen (2008 `QE`), Hagan et al. (2002 `SABR`), Gatheral (2006/2014 `SVI`),
  Dupire (1994), Rannacher (1984), Longstaff & Schwartz (2001 `LSM`),
  Levy (1992), Higham (2002), Gregory (2020), Green (2015), Burgard & Kjaer
  (2011), and the host-installed **Python 3** with **`SciPy 1.11.4`**,
  **`NumPy 1.26.4`**, arbitrary-precision **`mpmath 1.2.1`**, and symbolic
  **`SymPy 1.12`**.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/finance.md`, `D1`–`D11`, all 13 compiler-verified SML '97 signatures) | Calendar (`8ece67a7bc`) | done 2026-12-08 |
| M1 | `Money`: ISO 4217 currencies, currency-checked `amount`, multi-currency `bag`, SIMM/FRTB `risk_class`, `market_id`/`market_id_set`, `risk_factor_key`, `FinanceError`, and `lib/finance/{library.build,README.md}` | M0 | done 2026-12-08 |
| M2 | `YieldCurve` & `CreditCurve`: multi-curve OIS discount, IBOR/RFR tenor projection, and FX-basis bootstrappers (`LogLinearDiscount`, `MonotonePchipZero`, `LogCubicDiscount`) + ISDA piecewise-constant hazard `bootstrapCds` | M1 | done 2026-12-08 |
| M3 | `VolSurface`: total-variance interpolation, Gatheral `SVI` & Hagan `SABR` (Black & Bachelier normal) calibrators, FX Delta-smile converter, Dupire local vol, and calendar/butterfly arbitrage diagnostics | M2 | done 2026-12-08 |
| M4 | `Market` & `SyntheticMarket`: immutable `fixings`, PSD `correlation_matrix` + Higham nearest-correlation repair + Cholesky `L`, `Sha256` component fingerprints, selective `applyBump`, and `Random.gen`-seeded NSS / SVI / SABR / CDS / fixing generators | M2, M3 | done 2026-12-08 |
| M5 | `Legal`: counterparties (credit curves + pos/neg funding spreads), ISDA 1992/2002 Master Agreements, VM/IM CSAs (`TwoWay`/`OneWay`, thresholds, MTAs, IA, `MPoR`), and `asOf`-filtered `resolveNettingSets` | M1 | done 2026-12-08 |
| M6 | `Contract`: composable Peyton Jones–Eber–Seward / Bahr–Berthold–Elsman payoff combinators (`obs`, `cond`, `t`, path functionals, credit default triggers, `Anytime`, `Until`), static `dependencies`, `simplify`, and path-step residual `advance` | M1, M4 | done 2026-12-08 |
| M7 | `Instrument`: all 11 canonical asset-class instruments (`Cash`, `FxForward`, `FxSwap`, `FxOption`, `EquitySpot`, `EquityOption`, `EquityBasketOption`, `Bond`, `InterestRateSwap`, `Swaption`, `CapFloor`, `CreditDefaultSwap`) + `CustomContract`, lossless `toContract`, directed `trade`, and `portfolio` | M5, M6 | done 2026-12-08 |
| M8 | `Pricing` (Analytical & 1D PDE): Black-Scholes, Garman-Kohlhagen, Black-76, Bachelier, Heston Fourier (`Complex`), Levy basket, multi-curve IRS/Bond/CDS/Swaption analytics, and 1D Crank-Nicolson-Rannacher-PSOR PDE (American/Barrier/dividends) | M4, M7 | done 2026-12-08 |
| M9 | `MonteCarlo`: correlated multi-currency `HW1F` (exact affine $P(t_k, T; r_c(t_k))$), FX, Equity (`GBM`/`LocalVol`/`HestonQe`), and Cox Credit joint simulator with counter-based `CRN` (`Random.hash`), antithetic variates, and Longstaff-Schwartz `LSM` QR regression | M4, M6 | done 2026-12-08 |
| M10 | `Xva`: portfolio Fair Value and linearized bilateral XVA (`UnilateralCva`, `BilateralCvaDva`, `FullLinearXva`), CSA + `MPoR` collateral simulation, `EPE`/`ENE`/`EffEPE`/`PFE`, `CVA`/`DVA`/`FCA`/`FBA`/`ColVA`/`MVA`, and pre-deal marginal `incrementalXva` | M5, M8, M9 | done 2026-12-08 |
| M11 | `Risk`: dependency-filtered incremental `valuation_cache`, `CRN` bump-and-reprice Fair Value & XVA sensitivities (`ForwardDiff`/`CentralDiff`), ISDA SIMM CRIF / FRTB SBA `sensitivity` records, and desk risk ladders (`pv01`, `dv01Ladder`, `cs01Ladder`, `fxDeltaTable`, `eqGreeksTable`, `vegaMatrix`) | M8, M10 | done 2026-12-08 |
| M12 | External conformance runner `bin/rune-external financeconf` (`tests/runner/financeconf.sml`) verifying live parity against `SciPy`, `NumPy`, 50-digit `mpmath`, symbolic `SymPy`, universal `toContract` MC-vs-Analytical equivalence, and analytical Gaussian XVA | M11 | done 2026-12-08 |
| M13 | Three standalone Rune-only plot-integrated example projects under `examples/finance/` (`curves_surfaces_and_calibration`, `contracts_mc_and_pde`, `portfolio_xva_and_risk`, `gate = RuneOnly`, all with `--out DIR`) | M12 | done 2026-12-08 |
| M14 | `-O2 --count` benchmarks (`tests/lib/finance/bench.sml`, incl. incremental bump-cache speedup) & 16 MiB fixed-heap bomb-resistance proof (`tests/runner/finance-bomb-bound.sml` -> `finance/@bomb-bound`) | M12 | done 2026-12-08 |
| M15 | Full `runedoc` pages (`docs/lib/finance/`, refreshed `docs/lib/README.md`), `Makefile`/`tools.sml`/`AGENTS.md` wiring, `make check-docs-generated`, `--tier test-lib`, `cross/@examples`, `scenarios/install/rbc`, and `## Outcome` sign-off | M13, M14 | done 2026-12-08 |

Parallelism in the DAG:

- After `M1` seals `Money` and all 13 `*_sig.sml` interfaces, the market
  calibration chain (**`M2 -> M3 -> M4`**) and **`M5` (`Legal`)** are mutually
  independent and execute concurrently.
- After `M6 -> M7` complete `Contract` and `Instrument`, **`M8` (`Pricing`
  Analytical & 1D PDE)** and **`M9` (`MonteCarlo`)** execute concurrently.
- After `M10 -> M11` complete `Xva` and `Risk`, **`M12` (`financeconf`)**,
  **`M13` (`examples/finance/*`)**, and **`M14` (`bench.sml` + 16 MiB
  `finance-bomb-bound.sml`)** run in parallel prior to `M15` final wiring.

---

## Architectural Decisions (D1-D11)

```mermaid
flowchart BT
  unicode["lib/unicode (existing, untouched)"]
  random["lib/random (existing, untouched)"]
  digest["lib/digest (existing, untouched)"]
  math["lib/math (existing, untouched)"]
  calendar["lib/calendar (existing, untouched)"]
  plot["lib/plot (existing, untouched)"]
  finance["lib/finance (NEW, zero-graphics, Rune-only: 13 public signatures)"]
  examples["examples/finance (3 RuneOnly apps with --out DIR)"]
  future["future roadmaps (Incremental DAG / AAD, Market Data, VaR, ISDA SIMM, FRTB)"]

  math --> unicode
  calendar --> unicode
  finance --> unicode
  finance --> random
  finance --> digest
  finance --> math
  finance --> calendar
  examples --> finance
  examples --> plot
  future -.-> finance
```

### `D1` — Domain Ontology: Adding `Money`, Immutable Historical `Fixings`, and Directed Trade Perspective

A minimal four-object model (`Instrument`, `Trade`, `Market`, `Legal`) hides
three structural hazards in multi-currency derivatives and XVA valuation:

1. **Currency-safe money (`Money`):** Bare `real` scalars allow silent
   cross-currency addition (`100.0 USD + 100.0 JPY`). `Money` defines ISO 4217
   `currency` values, currency-checked `Money.amount` arithmetic raising
   `Money.FinanceError` on currency mismatch, and canonical multi-currency
   `Money.bag` balances converted explicitly to a reporting currency numeraire.
2. **Separating immutable historical `Market.fixings` from forward `Market.t`:**
   Seasoned swaps, FRNs, FX swaps, and Asian/barrier options depend on past
   index resets and historical credit defaults strictly prior to `asOf`.
   Storing past fixings inside bumpable forward market data creates an
   infamous quant bug where `DV01` accidentally bumps already-fixed current
   coupons. Keeping `Market.fixings` strictly immutable and separate from
   `Market.t` prevents that bug and naturally models path-realized fixings
   during forward Monte Carlo simulation.
3. **Directed `Trade` perspective (`ourParty` vs. `counterparty`):** Base Fair
   Value is antisymmetric ($V_A = -V_B$), **but XVA is asymmetric**: `CVA`
   depends on the counterparty's credit curve and recovery, `DVA`/`FVA` depend
   on *our* own hazard curve and positive/negative funding spreads, and CSAs
   specify asymmetric thresholds, MTAs, and one-way posting directions. Every
   `Instrument.trade` therefore explicitly binds `ourParty` and `counterparty`.

### `D2` — Dual-Layer `Instrument.t` + Canonical Lowering `Instrument.toContract` (Not Raw Combinators Alone)

Following **Peyton Jones, Eber & Seward (ICFP 2000)** and **Bahr, Berthold &
Elsman (ICFP 2015)**, a composable multi-currency contract language
(`Contract.t`) provides a universal payoff semantics for Monte Carlo and
American/Bermudan `LSM` valuation. **However**, erasing `Instrument.t`
immediately into raw combinators breaks: (a) fast exact analytical and 1D PDE
dispatch, (b) structured multi-curve and CDS par-instrument bootstrapping, and
(c) regulatory product-class / asset-class metadata required by future ISDA
SIMM and Basel III FRTB roadmaps.

`lib/finance` therefore retains **both**:
- A strongly typed `Instrument.t` algebraic sum covering all 9 initially
  requested instrument families (`Cash`, `FxForward`, `FxSwap`, `FxOption`,
  `EquitySpot`, `EquityOption`, `EquityBasketOption`, `Bond`,
  `InterestRateSwap`, `CreditDefaultSwap`), plus **`Swaption`** and
  **`CapFloor`** (so interest-rate volatility surfaces calibrate and price
  natively), plus **`CustomContract`** wrapping any user-authored `Contract.t`.
- A lossless lowering `Instrument.toContract` backed by a strict conformance
  invariant in `financeconf`: pricing `toContract inst` with `MonteCarlo` must
  agree with `Pricing.Analytical` / `Pde1d` within Monte Carlo standard error
  for every canonical instrument.

### `D3` — Multi-Curve OIS/IBOR/FX-Basis Bootstrapping, Total-Variance `SVI`/`SABR` Vol Surfaces & ISDA Credit Curves

- **Post-2008 multi-curve discounting (`YieldCurve`):** Separates CSA/OIS
  discount curves (`SOFR`, `ESTR`, `SONIA`, `TONA`), tenor projection curves
  (`3M`/`6M` IBOR/Term rates bootstrapped given an OIS discount curve), and
  FX-swap-implied cross-currency basis discount curves preserving covered
  interest-rate parity, interpolated via arbitrage-aware `LogLinearDiscount`,
  `MonotonePchipZero` (`Spline.MonotonePchip`), and `LogCubicDiscount`.
- **Arbitrage-aware volatility surfaces (`VolSurface`):** Interpolates **total
  implied variance** $w(k, T) = T \sigma_{\text{imp}}^2(k, T)$ in
  log-moneyness $k = \ln(K / F(0, T))$, supporting **Gatheral `SVI`**, **Hagan
  `SABR`** (Black lognormal & Bachelier normal), **FX Delta smiles** (`ATM`,
  `25D`/`10D` Risk Reversal & Butterfly), Dupire local volatility, and explicit
  calendar/butterfly arbitrage verification (`checkArbitrage`).
- **ISDA credit hazard curves (`CreditCurve`):** Bootstraps piecewise-constant
  hazard intensities $S(0, t) = \exp(-\int_0^t \lambda(u)\,du)$ from par CDS
  quotes, serving both `CreditDefaultSwap` valuation and XVA default weights.

### `D4` — Legal Netting vs. CSAs, `MPoR` Lag, Linearized XVA & Zero Nested Monte Carlo

- **ISDA Master Agreements vs. CSAs (`Legal`):** An ISDA Master Agreement
  (`Isda1992` / `Isda2002`) governs close-out netting across eligible trades;
  zero, one, or more CSAs attach collateral pools underneath it.
  `Legal.resolveNettingSets` filters agreements active at `asOf`, isolates
  trades lacking an enforceable ISDA MA into **unnetted singleton sets** (never
  allowing illegal cross-trade offset), groups netted trades per MA, and models
  CSA variation/initial margin $C_N(t_k)$ with `thresholdCpty`, `thresholdOwn`,
  `mtaCpty`, `mtaOwn`, `independentAmount`, `TwoWay`/`OneWay` posting, and
  **Margin Period of Risk (`MPoR`)** lookback lag so even zero-threshold daily
  VM CSAs produce realistic close-out gap exposure.
- **Linearized bilateral XVA (`Xva`):** Provides `UnilateralCva`,
  `BilateralCvaDva`, and `FullLinearXva` (`CVA`, `DVA`, `FCA`, `FBA`, `ColVA`,
  `MVA`, plus pre-deal marginal `incrementalXva`), avoiding non-unique
  recursive BSDE fixed points while keeping IFRS 13 and Basel CVA views clean.
- **No nested Monte Carlo:** Eliminates $O(N_{\text{paths}}^2 M_{\text{steps}})$
  inner simulations by evolving correlated multi-currency **Hull-White
  1-Factor (`HW1F`)** short rates (whose conditional discount factors
  $P_c(t_k, T; r_c(t_k))$ are exact closed-form exponential-affine!), FX spots,
  Equities (`GBM` / Local-Vol / Andersen `QE` Heston), and Cox credit
  intensities (capturing Wrong-Way Risk), then evaluating pathwise MtMs
  $V_i(t_k, \omega)$ in $O(N_{\text{paths}} M_{\text{steps}})$ linear time via
  exact state-conditional analytical formulas for linear/vanilla trades and
  **Longstaff-Schwartz (`LSM`)** backward QR regression
  (`LinAlg.leastSquaresQr`) for general `Contract.t`, basket, and Bermudan
  payoffs.

### `D5` — Incremental-Pricing DAG Readiness & Counter-Based Common Random Numbers (`CRN`)

- Every market component carries a canonical `Money.market_id` and `Sha256`
  digest (`Market.componentFingerprint`); every `Instrument.t`, `Contract.t`,
  and `Legal.netting_set` exposes static `dependencies : ... -> Money.market_id_set`.
- `Market.applyBump` selectively re-bootstraps **only** curves/surfaces
  affected by a bumped `Money.risk_factor_key` and returns `(bumpedMarket,
  dirtyIds)`.
- `Risk.valuation_cache` memoizes unbumped trade PVs and netting-set exposure
  profiles keyed by `(tradeId, dependencyFingerprints)`, skipping unaffected
  curves, trades, and netting sets during bump-and-reprice today and preserving
  source-compatible signatures for a future Salsa-style incremental DAG or AAD
  engine.
- All Monte Carlo draws derive from counter-based **Common Random Numbers
  (`CRN`)** via `Random.hash` over `(seed, path, step, factorId)` plus
  antithetic variates (`+Z`/`-Z`), ensuring low-variance, portfolio-order-independent
  finite-difference Greeks.

### `D6` — Future VaR, ISDA SIMM & Basel III FRTB Readiness

`Risk.sensitivity` outputs a standardized **ISDA SIMM CRIF / Basel III FRTB
SBA**-ready schema (`tradeId`, `nettingSetId`, `riskClass`, `factor`, `bucket`,
`tenor`, `qualifier`, `measure`, `currency`, `value`), alongside ergonomic desk
aggregators (`pv01`, `dv01Ladder`, `cs01Ladder`, `fxDeltaTable`,
`eqGreeksTable`, `vegaMatrix`, `xvaSensitivities`).

### `D7` — Reproducible Arbitrage-Free Synthetic Market Generators (`SyntheticMarket`)

Seeded deterministically by `Random.gen`, `SyntheticMarket` generates
Nelson-Siegel-Svensson par quote sets (`NormalUpward`, `InvertedCurve`,
`HumpedCurve`, `LowRateCurve`) that bootstrap cleanly, arbitrage-free SVI
equity smirks and SABR FX/IR smiles, rating-tiered (`AAA`..`CCC`) CDS spread
curves, factor-structured PSD cross-asset correlation matrices (projected via
Higham 2002), OU/GBM historical `Fixings` series over `BusinessCalendar`
trading days, and one-call `standardMultiCurrency`.

### `D8` — Strictly Zero-Graphics `lib/finance` & Untouched `lib/plot`

`lib/finance` requires only `{unicode, random, digest, math, calendar}` and has
zero graphics dependencies; `lib/plot` remains completely untouched and never
depends on `lib/finance`. All financial charts in `examples/finance/*` compose
`lib/finance` outputs directly with `Plot` (`fun2d`, `ribbon`, `surface3d`,
`contour2d`, `groupedBar`, `heatmap`, `kde`) and `PlotCalendar` (`dateAxis`,
`timeSeries2d`, `stepHold2d`) -> `Png`, `SvgDraw`, `PdfDraw`.

### `D9` — Pure-SML Live Differential Conformance Runner (`bin/rune-external financeconf`)

`tests/runner/financeconf.sml` cross-checks `lib/finance` live against host
Python 3 (`SciPy 1.11.4`, `NumPy 1.26.4`, 50-digit `mpmath 1.2.1`, symbolic
`SymPy 1.12`) across multi-curve bootstrap par repricing, closed-form/Fourier
option prices & symbolic Greeks, 1D Crank-Nicolson-Rannacher-PSOR PDE barriers
and American puts, bond/CDS analytics, universal `toContract` MC-vs-Analytical
convergence across all 11 canonical instruments, and analytical Gaussian swap
and forward `EPE(t)`/`CVA` benchmarks, plus `--no-oracle` offline mode.

### `D10` — 16 MiB Fixed-Heap DoS & Numerical Bomb Bounds (`finance/@bomb-bound`)

All parsing, AST traversal, curve bootstrapping, PDE grids, Monte Carlo
simulations, correlation repair, and portfolio bump matrices enforce explicit
bounds and raise `Money.FinanceError` cleanly inside
`bin/runevm --heap-size 16777216 --heap-limit 16777216`.

### `D11` — Rune-Only Policy & Untouched Core Invariants

Identical to `D9` of [plot.md](plot.md) and [calendar.md](calendar.md) and
`D42` of [haskell98.md](../language/haskell98.md), `lib/finance` and
`examples/finance/*` (`gate = RuneOnly`) are built and verified exclusively on
Rune (`make test-lib`), leaving `lib/unicode`, `*.plan`, `build/*`,
[libhosts.sml](../../../tests/runner/libhosts.sml), and non-Rune host builds
completely untouched.

---

## Mathematical, Financial & Algorithmic Foundations

### 1. Multi-Curve Yield Bootstrapping & Covered Interest Parity

Given valuation date $t_0$ and day-count fraction $\tau(d_1, d_2)$ from
`BusinessCalendar.yearFraction`:

- **OIS Discount Curve $P_d(0, T)$:** Continuous zero rate
  $z(T) = -\frac{1}{T}\ln P_d(0, T)$ and instantaneous forward rate
  $f(0, T) = -\frac{\partial}{\partial T}\ln P_d(0, T)$. Supported interpolants
  enforce $P_d(0, 0) = 1$ and $P_d(0, T) > 0$:
  - `LogLinearDiscount`: piecewise-constant instantaneous forward rate
    $\ln P_d(0, T)$ linear in $T$ between pillars;
  - `MonotonePchipZero`: Fritsch-Carlson shape-preserving cubic Hermite spline
    on zero rates via `Spline.MonotonePchip` (eliminating overshoot);
  - `LogCubicDiscount`: not-a-knot cubic spline on $\ln P_d(0, T)$ via
    `Spline.NotAKnotCubic` with flat-forward boundary extrapolation.
- **Sequential OIS & Tenor Projection Bootstrapping:** Each pillar $T_k$ is
  stripped in chronological order using safeguarded Brent root-finding
  ($|\text{PV}(\text{helper}_k)| < 10^{-13}$):
  - Deposits: $P(0, T) = P(0, T_{\text{spot}}) / (1 + R \cdot \tau)$.
  - OIS Swaps: $\sum_{i} \tau_i^{\text{fix}} S_{\text{par}} P_d(0, T_i) = P_d(0, T_0) - P_d(0, T_n)$.
  - IBOR Swaps (dual-curve): given the already-bootstrapped OIS discount curve
    $P_d$, solve for the projection curve $P_{\text{proj}}(0, T_n)$ such that
    $$\sum_{j} \tau_j^{\text{flt}} L_{\text{proj}}(0; T_{j-1}, T_j) P_d(0, T_j) = S_{\text{par}} \sum_{i} \tau_i^{\text{fix}} P_d(0, T_i), \qquad L_{\text{proj}}(0; T_{j-1}, T_j) = \frac{1}{\tau_j^{\text{flt}}}\!\left(\frac{P_{\text{proj}}(0, T_{j-1})}{P_{\text{proj}}(0, T_j)} - 1\right).$$
  - Compounded-in-arrears RFR over $[T_1, T_2]$:
    $R_{\text{comp}} = \frac{1}{\tau(T_1, T_2)}\left(\prod_{k}(1 + r_k \delta_k) - 1\right)$
    combining realized `Market.fixings` on $d_k < t_0$ with forward curve
    projections on $d_k \ge t_0$.
- **FX-Implied Cross-Currency Basis Discount Curve:** Given spot $S_0$ (quote
  per base), outright forward $F(0, T)$, and base OIS discount factor
  $P_{\text{base}}(0, T)$, covered interest-rate parity uniquely defines the
  collateralized quote-currency basis discount factor:
  $$P_{\text{quote}}^{\text{basis}}(0, T) = \frac{S_0}{F(0, T)} P_{\text{base}}(0, T).$$

### 2. ISDA Standard Credit Hazard Bootstrapping

Under piecewise-constant hazard intensity $\lambda(t) = \lambda_m \ge 0$ on
$(t_{m-1}, t_m]$, survival probability is
$S(0, t) = \exp(-\int_0^t \lambda(u)\,du)$ and default probability is
$\text{PD}(0, t) = 1 - S(0, t)$. For a par single-name CDS with running coupon
$c$, recovery $R \in [0, 1)$, OIS discount curve $P_d$, and quarterly IMM
schedule $\{T_i\}$:
$$\text{PV}_{\text{prot}} = (1 - R) \int_0^T P_d(0, u)\,(-dS(0, u)), \qquad \text{PV}_{\text{prem}} = c \sum_{i=1}^n \tau_i P_d(0, T_i) S(0, T_i) + \text{AccruedOnDefault},$$
evaluated via exact exponential sub-interval integration on the union of
discount, hazard, and coupon knots; Brent stripping solves
$\text{PV}_{\text{prot}}(\lambda_m) = \text{PV}_{\text{prem}}(\lambda_m)$ to
$< 10^{-12}$ per maturity pillar.

### 3. Arbitrage-Free Implied Volatility (`SVI`, `SABR`, FX Delta Smile & Dupire)

All strike-space surfaces operate in **total implied variance**
$w(k, T) = T \sigma_{\text{imp}}^2(k, T)$ where $k = \ln(K / F(0, T))$:

- **Gatheral Raw `SVI`:**
  $$w(k) = a + b\left(\rho (k - m) + \sqrt{(k - m)^2 + \sigma^2}\right), \qquad b \ge 0,\; |\rho| < 1,\; \sigma > 0,\; a + b\sigma\sqrt{1 - \rho^2} \ge 0.$$
  Across expiries $T_1 < T_2$, linear interpolation in total variance
  $w(k, T) = (1 - \alpha) w(k, T_1) + \alpha w(k, T_2)$ guarantees calendar-free
  monotonicity whenever slices do not cross ($\partial_T w \ge 0$). Butterfly
  arbitrage is verified via Durrleman's density factor:
  $$g(k) = \left(1 - \frac{k w'(k)}{2 w(k)}\right)^2 - \frac{(w'(k))^2}{4}\left(\frac{1}{w(k)} + \frac{1}{4}\right) + \frac{w''(k)}{2} \ge 0.$$
- **Hagan et al. (2002) `SABR` ($\alpha > 0, \beta \in [0, 1], |\rho| < 1, \nu \ge 0$):**
  Implements both the lognormal Black asymptotic implied volatility expansion
  (with smooth Taylor continuation as $K \to F$ where $z / x(z) \to 1$) and the
  normal Bachelier expansion ($\beta = 0$ exact normal case and general
  $\beta \in [0, 1]$) for low/negative interest rates, plus bounded damped
  Gauss-Newton / Nelder-Mead slice calibration.
- **FX Delta-Quoted Smiles:** Converts `(ATM, 25D-RR, 25D-BF[, 10D-RR, 10D-BF])`
  by solving the market-standard Black-Scholes / Garman-Kohlhagen delta
  equations $\Delta_C(K_{25C}, \sigma_{25C}) = +0.25$ and
  $\Delta_P(K_{25P}, \sigma_{25P}) = -0.25$ via Brent's method, then fitting an
  arbitrage-free SABR slice through the resolved strike pillars.
- **Dupire (1994) Local Volatility:** Computed from total variance derivatives
  $\partial_T w, \partial_k w, \partial_{kk} w$ via:
  $$\sigma_{\text{loc}}^2(K, T) = \frac{\partial_T w}{1 - \frac{k}{w}\partial_k w + \frac{1}{4}\left(-\frac{1}{4} - \frac{1}{w} + \frac{k^2}{w^2}\right)(\partial_k w)^2 + \frac{1}{2}\partial_{kk} w},$$
  clamped safely only where numerical boundary noise threatens negativity, with
  non-arbitrage violations reported via `checkArbitrage`.

### 4. Analytical & Semi-Analytical Pricing Kernels

- **Black-Scholes-Merton (1973) & Garman-Kohlhagen (1983):** Closed-form price
  and exact analytical first- and second-order Greeks (`delta`, `gamma`,
  `vega`, `thetaPerDay`, `rho`, `foreignRho`, `vanna`, `volga`) using
  `Dist.cdf` / `Dist.pdf` on `Dist.Normal {mu = 0.0, sigma = 1.0}`.
- **Black-76 & Bachelier (Normal):** Forward-measure lognormal and normal
  option formulas for `Swaption` and `CapFloor` pricing, supporting negative
  strikes and forwards under `NormalBachelier`.
- **Heston (1993) Stochastic Volatility Fourier Pricer:** Uses the continuous
  branch-cut-free **"Little Heston Trap"** characteristic function (Albrecher
  et al. 2007) over `lib/math`'s `Complex` arithmetic, integrated via adaptive
  Gauss-Legendre / Simpson quadrature on the Lewis (2001) damped Fourier
  integral.
- **Levy (1992) Multi-Asset Basket Approximation:** Matches exact first and
  second moments $M_1, M_2$ of $\sum_{i=1}^d w_i S_i(T)$ under correlated GBM
  to an equivalent lognormal distribution, serving both as a fast analytical
  basket estimate and as a variance-reducing control variate in Monte Carlo.
- **Bonds & Swaptions:** Exact schedule-based clean/dirty price, accrued
  interest, Brent YTM solver, Macaulay/Modified duration, convexity, Z-spread
  solver over discount curve $P_d$, risky credit-adjusted bond valuation, and
  **Hull-White 1F Jamshidian (1989)** analytical European swaption pricing.

### 5. 1D Crank-Nicolson-Rannacher-PSOR Finite-Difference PDE

For single-asset European, American, Bermudan, Barrier, and discrete-dividend
options, transform to log-spot $x = \ln(S / K)$ on
$[x_{\min}, x_{\max}] = [\ln(S_0 / K) - n_\sigma \sigma \sqrt{T},\; \ln(S_0 / K) + n_\sigma \sigma \sqrt{T}]$
(truncated cleanly at active barrier levels when present):
$$\frac{\partial V}{\partial \tau} = \frac{1}{2}\sigma^2 \frac{\partial^2 V}{\partial x^2} + \left(r - q - \frac{1}{2}\sigma^2\right)\frac{\partial V}{\partial x} - r V, \qquad \tau = T - t.$$
- Apply **Rannacher (1984) smoothing**: 4 implicit Euler ($\theta = 1$)
  half-steps at $\tau = 0$ to damp strike/barrier kink oscillations before
  switching to second-order Crank-Nicolson ($\theta = 1/2$).
- Solve each tridiagonal system in $O(N_x)$ via the Thomas algorithm for
  European/Barrier payoffs, and via Brennan-Schwartz / Projected SOR (`PSOR`)
  enforcing $V_j^n \ge \psi(S_j)$ for American/Bermudan exercise.
- Handle discrete cash dividends $D_k$ at ex-dates via cubic/linear
  interpolation $V(S, t_k^-) = V(\max(S - D_k, 0), t_k^+)$.

### 6. Multi-Factor Correlated Monte Carlo, `HW1F` Affine Bonds, `CRN` & `LSM`

- **Correlation Conditioning & Cholesky Factor:** Given symmetric matrix
  $\Sigma \in \mathbb{R}^{d \times d}$, validate unit diagonal and symmetry
  and factor $\Sigma = L L^T$ (or project perturbed matrices onto the PSD
  correlation cone via **Higham 2002** alternating projections + cyclic Jacobi
  eigen-clipping).
- **Counter-Based Common Random Numbers (`CRN`):** Draw uniform
  $u = (\text{toReal}(\text{Random.hash}(h)) + 0.5) / 2^{64}$ keyed directly by
  `(seed, pathIdx, stepIdx, factorIdx)` and invert via
  `Dist.quantile (Dist.Normal {mu = 0.0, sigma = 1.0}) u`, pairing path $2p$
  with antithetic path $2p + 1$ (`-Z`). Adding or removing trades never shifts
  existing paths' random numbers.
- **Hull-White 1-Factor (`HW1F`) Exact Short-Rate Transition & Conditional Bond
  Reconstruction:** For each currency $c$ with mean reversion $a_c > 0$ and
  volatility $\sigma_c \ge 0$, evolve state $x_c(t) = r_c(t) - \varphi_c(t)$
  analytically across $\Delta t = t_{k+1} - t_k$:
  $$x_c(t_{k+1}) = e^{-a_c \Delta t} x_c(t_k) + \sigma_c \sqrt{\frac{1 - e^{-2 a_c \Delta t}}{2 a_c}}\,Z_{c, k},$$
  where the deterministic shift $\varphi_c(t) = f_c(0, t) + \frac{\sigma_c^2}{2 a_c^2}(1 - e^{-a_c t})^2$
  fits the initial `YieldCurve.t` **exactly**. At any future date $t_k$ on any
  path $\omega$, any zero-coupon bond maturity $T \ge t_k$ is reconstructed in
  $O(1)$ closed form without nested Monte Carlo:
  $$P_c(t_k, T; x_c(t_k)) = \frac{P_c(0, T)}{P_c(0, t_k)} \exp\!\left(-B_c(t_k, T) x_c(t_k) - \frac{1}{2}\left(V_c(0, T) - V_c(0, t_k) - V_c(t_k, T)\right)\right), \qquad B_c(t, T) = \frac{1 - e^{-a_c (T - t)}}{a_c}.$$
- **Joint FX, Equity (`GBM` / Local-Vol / Andersen `QE` Heston) & Cox Credit:**
  FX rates evolve with stochastic domestic/foreign short-rate drift
  $r_d(t) - r_f(t)$ (plus exact quanto covariance adjustment for foreign-quoted
  equities); equities evolve under correlated GBM, Dupire local volatility, or
  Andersen (2008) moment-matched Quadratic-Exponential (`QE`) Heston variance
  steps; entity default times $\tau_j$ are sampled via Gaussian-copula uniform
  draws inverted against $S_j(0, t)$ correlated with market factors (enabling
  Wrong-Way Risk).
- **Longstaff-Schwartz (`LSM`) Backward Regression:** For `Contract.Anytime`
  early exercise and conditional MtM exposure cubes of arbitrary `Contract.t`
  and multi-asset baskets, regress discounted continuation cashflows onto a
  degree-$p$ Laguerre/monomial basis of the active Markov state variables via
  `LinAlg.leastSquaresQr`.

### 7. Legal Netting Resolution, CSA `MPoR` Collateral & Linearized XVA

For each netting set $N$ resolved at `asOf` by `Legal.resolveNettingSets`:
- **Uncollateralized Netting-Set MtM:** $V_N(t_k, \omega) = \sum_{i \in N} V_i(t_k, \omega)$
  (or $V_i(t_k, \omega)$ alone for unnetted singleton trades without an active
  enforceable ISDA Master Agreement).
- **Stylized CSA Collateral Balance with `MPoR` Lag $\delta$:** At each exposure
  date $t_k$, evaluate the lagged mark-to-market $V_{\text{lag}} = V_N(t_k - \delta, \omega)$
  (interpolated on the exposure grid using `marginPeriodOfRiskDays` business
  days on `marginCalendar`), apply `independentAmount`, bilateral thresholds
  $H_{\text{cpty}}, H_{\text{own}}$, `MTA` dead-bands, and `postingDirection`
  (`TwoWay`, `OneWayCounterpartyPosts`, `OneWayWePost`) to update $C_N(t_k, \omega)$.
- **Exposure Profiles:**
  $$E_N^+(t_k, \omega) = \max\bigl(V_N(t_k, \omega) - C_N(t_k, \omega),\, 0\bigr), \qquad E_N^-(t_k, \omega) = \max\bigl(C_N(t_k, \omega) - V_N(t_k, \omega),\, 0\bigr),$$
  $$\text{EPE}(t_k) = \mathbb{E}[E_N^+(t_k)], \quad \text{ENE}(t_k) = \mathbb{E}[E_N^-(t_k)], \quad \text{EffEPE}(t_k) = \max_{u \le t_k} \text{EPE}(u), \quad \text{PFE}_q(t_k) = Q_q\bigl(E_N^+(t_k)\bigr).$$
- **Linearized XVA Integrals** (reported as valuation adjustments added to
  `baseFairValue`, so `CVA <= 0`, `DVA >= 0`, `FCA <= 0`, `FBA >= 0`,
  `adjustedValue = baseFairValue + totalXva`):
  $$\text{CVA}_N = -(1 - R_{\text{cpty}}) \sum_{k=1}^{m} P_d(0, \bar{t}_k)\,\overline{\text{EPE}}_N(t_{k-1}, t_k)\,S_{\text{own}}(\bar{t}_k)\,\bigl(S_{\text{cpty}}(t_{k-1}) - S_{\text{cpty}}(t_k)\bigr),$$
  $$\text{DVA}_N = +(1 - R_{\text{own}}) \sum_{k=1}^{m} P_d(0, \bar{t}_k)\,\overline{\text{ENE}}_N(t_{k-1}, t_k)\,S_{\text{cpty}}(\bar{t}_k)\,\bigl(S_{\text{own}}(t_{k-1}) - S_{\text{own}}(t_k)\bigr),$$
  $$\text{FCA}_N = -\sum_{k=1}^{m} P_d(0, \bar{t}_k)\,s_F^+\,\overline{\text{EPE}}_N^{\text{uncol}}(t_{k-1}, t_k)\,S_{\text{own}}(\bar{t}_k) S_{\text{cpty}}(\bar{t}_k)\,\Delta t_k,$$
  $$\text{FBA}_N = +\sum_{k=1}^{m} P_d(0, \bar{t}_k)\,s_F^-\,\overline{\text{ENE}}_N^{\text{uncol}}(t_{k-1}, t_k)\,S_{\text{own}}(\bar{t}_k) S_{\text{cpty}}(\bar{t}_k)\,\Delta t_k,$$
  with `ColVA` integrating the collateral-vs-OIS rate spread over
  $\mathbb{E}[C_N(t_k)]$ and `MVA` integrating funding cost over dynamic
  quantile initial margin. Under `UnilateralCva`, $S_{\text{own}} \equiv 1$ and
  `DVA = FVA = ColVA = MVA = 0`.
- **Pre-Deal Marginal / Incremental XVA:**
  $\Delta\text{XVA}(\text{trade} \mid \text{portfolio}) = \text{XVA}(\text{portfolio} \cup \{\text{trade}\}) - \text{XVA}(\text{portfolio})$,
  computed on identical `CRN` scenarios so hedging trades can show negative
  incremental CVA cost (netting benefit).

### 8. Dependency-Filtered Incremental Repricing & CRIF Sensitivity Taxonomy

Given a bump `(factorKey, bumpVal)`:
1. `Market.applyBump` updates the raw quote for `factorKey`, re-bootstraps
   **only** curves/surfaces whose calibration recipe depends on `factorKey`,
   recomputes their `Sha256` component fingerprints, and returns
   `(bumpedMarket, dirtyIds)`.
2. `Risk.pricePortfolioCached` compares each trade's `Instrument.dependencies`
   against `dirtyIds` (and checks cached `(tradeId, depFingerprints)`):
   unaffected trades return their cached `Money.amount` in $O(1)$ without
   re-running analytical, PDE, or Monte Carlo valuation.
3. For XVA sensitivities, only netting sets whose union of trade + legal
   dependencies intersects `dirtyIds` are re-simulated under identical `CRN`
   streams.
4. Every sensitivity entry is emitted as a CRIF-ready `Risk.sensitivity` record
   carrying `riskClass`, `factor`, `bucket`, `tenor`, `qualifier`, `measure`,
   `currency`, and `value` so future VaR, ISDA SIMM, and FRTB aggregators can
   consume `Risk` output without changing `lib/finance`.

---

## Library Build File & Complete Public SML '97 Signatures

### `lib/finance/library.build`

```sml
(* Financial instruments, multi-curve and volatility calibration, derivative
   contract combinators, Monte Carlo and PDE pricing, risk, and XVA
   (docs/plans/lib/finance.md). *)
requires unicode random digest math calendar end
exports (structure Money, signature MONEY,
         structure YieldCurve, signature YIELD_CURVE,
         structure CreditCurve, signature CREDIT_CURVE,
         structure VolSurface, signature VOL_SURFACE,
         structure Market, signature MARKET,
         structure SyntheticMarket, signature SYNTHETIC_MARKET,
         structure Legal, signature LEGAL,
         structure Contract, signature CONTRACT,
         structure Instrument, signature INSTRUMENT,
         structure MonteCarlo, signature MONTE_CARLO,
         structure Pricing, signature PRICING,
         structure Xva, signature XVA,
         structure Risk, signature RISK)
annotate "demand" in
  money_sig.sml
  money.sml
  yield_curve_sig.sml
  yield_curve.sml
  credit_curve_sig.sml
  credit_curve.sml
  vol_surface_sig.sml
  vol_surface.sml
  market_sig.sml
  market.sml
  synthetic_market_sig.sml
  synthetic_market.sml
  legal_sig.sml
  legal.sml
  contract_sig.sml
  contract.sml
  instrument_sig.sml
  instrument.sml
  monte_carlo_sig.sml
  monte_carlo.sml
  pricing_sig.sml
  pricing.sml
  xva_sig.sml
  xva.sml
  risk_sig.sml
  risk.sml
end
```

### `lib/finance/README.md`

```markdown
# Financial instruments, derivatives pricing, risk, and XVA

<!-- Area: Finance -->

Pure native Standard ML quantitative finance, derivatives pricing, risk, and
XVA library built over `lib/calendar`, `lib/math`, `lib/random`, `lib/digest`,
and `lib/unicode`, with zero graphics dependencies and zero C FFI.
```

All 13 public signatures of `lib/finance` are specified below token-for-token
in pure 7-bit ASCII Standard ML '97 (`no withtype`, zero SML '97 reserved-word
identifier collisions, `runedoc`-complete).

### 1. `MONEY` (`lib/finance/money_sig.sml`)

```sml
(* Currency-safe ISO 4217 monetary amounts, multi-currency cash bags, typed
   market dependency identifiers, structured risk-factor pillar keys, and
   ISDA SIMM / Basel III FRTB risk-class taxonomy.

   Area: Finance *)
signature MONEY =
sig
  (* Unified domain, calibration, pricing, currency-mismatch, and DoS-guard exception. *)
  exception FinanceError of string

  (* ISO 4217 currency identifier carrying minor-unit precision and default spot lag. *)
  eqtype currency

  (* Currency-tagged monetary quantity (`amount` in major currency units). *)
  type amount = {currency : currency, amount : real}

  (* Immutable canonically sorted multi-currency cash balance map. *)
  type bag

  (* Regulatory sensitivity asset-class taxonomy aligned with ISDA SIMM and Basel III FRTB SBA. *)
  datatype risk_class =
      Girr          (* General Interest Rate Risk (OIS, IBOR, cross-currency basis). *)
    | CsrNonSec     (* Credit Spread Risk (non-securitization single-name / index credit). *)
    | EquityRisk    (* Equity spot, dividend, and equity volatility risk. *)
    | FxRisk        (* Foreign exchange spot and FX volatility risk. *)
    | CommodityRisk (* Commodity spot and volatility risk (reserved for future extensions). *)

  (* Canonical identifier of a calibrated market object for static dependency tracking. *)
  datatype market_id =
      YieldCurveId of string               (* Named OIS discount, projection, or FX-basis yield curve. *)
    | FxSpotId of currency * currency      (* Directed or canonical FX spot pair `(base, quote)`. *)
    | VolSurfaceId of string               (* Named implied volatility surface. *)
    | EquitySpotId of string               (* Named equity or index ticker spot and dividend state. *)
    | DividendCurveId of string            (* Named equity dividend yield / schedule identifier. *)
    | CreditCurveId of string              (* Named issuer or counterparty hazard/survival curve. *)
    | CorrelationMatrixId                  (* Global cross-factor correlation matrix. *)

  (* Canonical sorted set of `market_id` values used by incremental pricing caches. *)
  type market_id_set

  (* Structured individual market risk-factor pillar key for bumping and CRIF reporting. *)
  datatype risk_factor_key =
      RatePillar of {curveId : string, tenor : string}                      (* Single yield-curve helper pillar. *)
    | FxSpotFactor of {base : currency, quote : currency}                   (* Spot exchange rate `base/quote`. *)
    | VolFactor of {surfaceId : string, expiry : string, strikeOrDelta : string} (* Single vol surface node or slice. *)
    | EquitySpotFactor of {ticker : string}                                 (* Equity spot price for `ticker`. *)
    | DividendFactor of {ticker : string}                                   (* Equity continuous dividend yield for `ticker`. *)
    | CreditPillar of {entityId : string, tenor : string}                   (* Single par CDS maturity pillar. *)
    | CorrelationFactor of {factorA : string, factorB : string}             (* Pairwise correlation entry `(factorA, factorB)`. *)

  (* Built-in ISO 4217 United States Dollar (`USD`, 2 minor units, T+2). *)
  val usd : currency

  (* Built-in ISO 4217 Euro (`EUR`, 2 minor units, T+2). *)
  val eur : currency

  (* Built-in ISO 4217 British Pound Sterling (`GBP`, 2 minor units, T+2). *)
  val gbp : currency

  (* Built-in ISO 4217 Japanese Yen (`JPY`, 0 minor units, T+2). *)
  val jpy : currency

  (* Built-in ISO 4217 Swiss Franc (`CHF`, 2 minor units, T+2). *)
  val chf : currency

  (* Built-in ISO 4217 Canadian Dollar (`CAD`, 2 minor units, T+1). *)
  val cad : currency

  (* Built-in ISO 4217 Australian Dollar (`AUD`, 2 minor units, T+2). *)
  val aud : currency

  (* Built-in ISO 4217 New Zealand Dollar (`NZD`, 2 minor units, T+2). *)
  val nzd : currency

  (* Built-in ISO 4217 Swedish Krona (`SEK`, 2 minor units, T+2). *)
  val sek : currency

  (* Built-in ISO 4217 Norwegian Krone (`NOK`, 2 minor units, T+2). *)
  val nok : currency

  (* Built-in ISO 4217 Danish Krone (`DKK`, 2 minor units, T+2). *)
  val dkk : currency

  (* Built-in ISO 4217 Hong Kong Dollar (`HKD`, 2 minor units, T+2). *)
  val hkd : currency

  (* Built-in ISO 4217 Singapore Dollar (`SGD`, 2 minor units, T+2). *)
  val sgd : currency

  (* Built-in ISO 4217 Chinese Yuan Renminbi (`CNY`, 2 minor units, T+2). *)
  val cny : currency

  (* Built-in ISO 4217 Brazilian Real (`BRL`, 2 minor units, T+2). *)
  val brl : currency

  (* Built-in ISO 4217 Mexican Peso (`MXN`, 2 minor units, T+2). *)
  val mxn : currency

  (* Built-in ISO 4217 South African Rand (`ZAR`, 2 minor units, T+2). *)
  val zar : currency

  (* `currencyFromCode code` looks up a built-in uppercase 3-letter ISO 4217 currency code.

     Raises: `FinanceError` if `code` is not a recognized built-in currency code.

     Example: `currencyFromCode "USD" = usd` *)
  val currencyFromCode : string -> currency

  (* `customCurrency spec` constructs a custom 3-letter uppercase ISO currency with validated `minorUnits` (`0..6`) and `spotLagDays` (`0..5`).

     Raises: `FinanceError` if `code` is not 3 ASCII uppercase letters or counts are out of range. *)
  val customCurrency : {code : string, minorUnits : int, spotLagDays : int} -> currency

  (* `currencyCode c` returns the 3-letter ISO 4217 code string of `c`.

     Example: `currencyCode eur = "EUR"` *)
  val currencyCode : currency -> string

  (* `minorUnits c` returns the number of decimal minor-unit digits of `c` (`0` for `JPY`, `2` for `USD`). *)
  val minorUnits : currency -> int

  (* `spotLagDays c` returns the standard FX/money-market spot settlement lag in business days for `c`. *)
  val spotLagDays : currency -> int

  (* `compareCurrency (a, b)` defines a strict total lexicographic order on ISO currency codes. *)
  val compareCurrency : currency * currency -> order

  (* `money (c, x)` constructs a finite currency-tagged `amount`.

     Raises: `FinanceError` if `x` is NaN or infinite. *)
  val money : currency * real -> amount

  (* `zero c` returns `{currency = c, amount = 0.0}`. *)
  val zero : currency -> amount

  (* `add (a, b)` adds two same-currency monetary amounts.

     Raises: `FinanceError` if `#currency a <> #currency b` or the sum is non-finite.

     Example: `Real.abs (#amount (add (money (usd, 10.0), money (usd, 2.5))) - 12.5) < 1.0e~12` *)
  val add : amount * amount -> amount

  (* `sub (a, b)` subtracts `b` from `a` in the same currency.

     Raises: `FinanceError` if `#currency a <> #currency b` or the difference is non-finite. *)
  val sub : amount * amount -> amount

  (* `neg a` negates the amount of `a` while preserving its currency. *)
  val neg : amount -> amount

  (* `scale (k, a)` multiplies the amount of `a` by finite scalar `k`.

     Raises: `FinanceError` if `k` or the product is non-finite. *)
  val scale : real * amount -> amount

  (* `roundMinor a` rounds `#amount a` to the nearest minor unit of `#currency a`. *)
  val roundMinor : amount -> amount

  (* `convert fxRate target a` converts `a` into `target` currency using `fxRate (source, target)` (quote-per-base multiplier).

     Raises: `FinanceError` if the FX rate is non-positive or non-finite. *)
  val convert : (currency * currency -> real) -> currency -> amount -> amount

  (* `formatAmount a` formats `a` as `"1234.50 USD"` rounded to its minor-unit decimals. *)
  val formatAmount : amount -> string

  (* The empty zero multi-currency cash bag. *)
  val emptyBag : bag

  (* `singleBag a` creates a `bag` containing only `a`. *)
  val singleBag : amount -> bag

  (* `fromAmounts xs` sums a list of possibly multi-currency amounts into a canonical `bag`. *)
  val fromAmounts : amount list -> bag

  (* `toAmounts b` returns the non-zero currency amounts in `b` sorted by `compareCurrency`. *)
  val toAmounts : bag -> amount list

  (* `amountIn (b, c)` returns the balance of currency `c` in `b` (`0.0` if absent). *)
  val amountIn : bag * currency -> real

  (* `addBag (a, b)` merges two multi-currency bags currency-by-currency. *)
  val addBag : bag * bag -> bag

  (* `subBag (a, b)` subtracts bag `b` from bag `a` currency-by-currency. *)
  val subBag : bag * bag -> bag

  (* `negBag b` negates every currency balance in `b`. *)
  val negBag : bag -> bag

  (* `scaleBag (k, b)` multiplies every balance in `b` by finite scalar `k`.

     Raises: `FinanceError` if `k` is non-finite. *)
  val scaleBag : real * bag -> bag

  (* `valueIn fxRate target b` converts and sums every currency balance in `b` into `target`. *)
  val valueIn : (currency * currency -> real) -> currency -> bag -> amount

  (* `compareMarketId (a, b)` defines a strict total order on `market_id` keys. *)
  val compareMarketId : market_id * market_id -> order

  (* The empty `market_id_set`. *)
  val emptyIds : market_id_set

  (* `singleId id` builds a singleton `market_id_set`. *)
  val singleId : market_id -> market_id_set

  (* `idsFromList xs` constructs a deduplicated sorted `market_id_set`. *)
  val idsFromList : market_id list -> market_id_set

  (* `idsToList s` lists all elements of `s` in canonical sorted order. *)
  val idsToList : market_id_set -> market_id list

  (* `idMember (s, id)` tests membership in `s` in O(log n). *)
  val idMember : market_id_set * market_id -> bool

  (* `unionIds (a, b)` computes the set union of `a` and `b`. *)
  val unionIds : market_id_set * market_id_set -> market_id_set

  (* `intersectIds (a, b)` computes the set intersection of `a` and `b`. *)
  val intersectIds : market_id_set * market_id_set -> market_id_set

  (* `disjointIds (a, b)` returns `true` iff `a` and `b` share no `market_id`. *)
  val disjointIds : market_id_set * market_id_set -> bool

  (* `compareRiskFactor (a, b)` defines a strict total order on `risk_factor_key` values. *)
  val compareRiskFactor : risk_factor_key * risk_factor_key -> order

  (* `riskClassOf k` maps risk-factor pillar `k` to its ISDA SIMM / FRTB `risk_class`.

     Example: `riskClassOf (RatePillar {curveId = "USD-SOFR", tenor = "5Y"}) = Girr` *)
  val riskClassOf : risk_factor_key -> risk_class

  (* `riskFactorToString k` renders a canonical ASCII identifier string for `k`. *)
  val riskFactorToString : risk_factor_key -> string
end
```

### 2. `YIELD_CURVE` (`lib/finance/yield_curve_sig.sml`)

```sml
(* Multi-curve interest-rate term structures: OIS/CSA discount curves, IBOR/RFR
   tenor projection curves, FX-swap-implied cross-currency basis curves,
   arbitrage-aware interpolation, and Brent sequential bootstrapping.

   Area: Finance *)
signature YIELD_CURVE =
sig
  (* Immutable calibrated yield term structure anchored at a valuation date `asOf`. *)
  type t

  (* Arbitrage-aware curve interpolation scheme between calibrated maturity pillars. *)
  datatype interp_kind =
      LogLinearDiscount (* Piecewise-linear log discount factor (piecewise-constant instantaneous forward rate). *)
    | MonotonePchipZero (* Fritsch-Carlson shape-preserving PCHIP cubic spline on continuous zero rates. *)
    | LogCubicDiscount  (* Not-a-knot cubic spline on log discount factors with flat-forward extrapolation. *)

  (* Rate compounding convention for zero-rate extraction and construction. *)
  datatype rate_compounding =
      Continuous      (* Continuous compounding `P(0, t) = exp(-r * t)`. *)
    | Simple          (* Simple money-market compounding `P(0, t) = 1 / (1 + r * t)`. *)
    | Periodic of int (* Periodic compounding `m` times per year `P(0, t) = (1 + r / m)^(-m * t)`. *)

  (* Par market calibration instrument consumed by single- and dual-curve bootstrappers. *)
  datatype rate_helper =
      DepositHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        maturity : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      } (* Cash / money-market deposit quote. *)
    | FraHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        endDate : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      } (* Forward Rate Agreement fixing over `[startDate, endDate]`. *)
    | OisSwapHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      } (* Single-curve par OIS swap quote bootstrapping the CSA discount curve. *)
    | IborSwapHelper of {
        tenorLabel : string,
        fixedSchedule : BusinessCalendar.schedule_spec,
        floatSchedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      } (* Par fixed-vs-floating IBOR swap quote bootstrapping a tenor projection curve given an OIS discount curve. *)
    | ZeroBondHelper of {
        tenorLabel : string,
        maturity : CivilDate.t,
        pricePct : real
      } (* Zero-coupon bond quoted in percent of par (`100.0 = par`). *)
    | CouponBondHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        couponRate : real,
        dirtyPricePct : real,
        dayCount : BusinessCalendar.day_count
      } (* Fixed-coupon bond quoted at dirty price in percent of par. *)

  (* Maximum number of calibration pillars permitted per curve (`512`) to bound bootstrap work. *)
  val maxPillars : int

  (* `flat spec` builds a flat continuously compounded yield curve at `#continuousRate spec`.

     Raises: `Money.FinanceError` if `#continuousRate spec` is non-finite.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val c = flat {id = "USD-OIS", currency = Money.usd, asOf = d0, continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (discount (c, d0) - 1.0) < 1.0e~15 end` *)
  val flat : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    continuousRate : real,
    dayCount : BusinessCalendar.day_count
  } -> t

  (* `fromDiscountFactors spec` builds a curve directly from strictly increasing pillar dates and positive discount factors.

     Raises: `Money.FinanceError` if pillars are empty, unsorted, exceed `maxPillars`, or have non-positive discount factors. *)
  val fromDiscountFactors : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    pillars : (CivilDate.t * real) vector
  } -> t

  (* `fromZeroRates spec` builds a curve from strictly increasing pillar dates and zero rates under `#compounding spec`.

     Raises: `Money.FinanceError` if pillars are invalid or produce non-positive discount factors. *)
  val fromZeroRates : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    compounding : rate_compounding,
    interp : interp_kind,
    pillars : (CivilDate.t * real) vector
  } -> t

  (* `bootstrapDiscount spec` sequentially bootstraps an OIS/discount curve from `#helpers spec` via safeguarded Brent root-finding.

     Raises: `Money.FinanceError` on duplicate/unsorted maturities, arbitrage violations, or solver failure. *)
  val bootstrapDiscount : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    helpers : rate_helper list
  } -> t

  (* `bootstrapProjection spec` bootstraps a multi-curve tenor projection curve given an already calibrated `#discountCurve spec`.

     Raises: `Money.FinanceError` on invalid helpers, currency mismatch, or solver failure. *)
  val bootstrapProjection : {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    discountCurve : t,
    helpers : rate_helper list
  } -> t

  (* `bootstrapFxImpliedDiscount spec` constructs a cross-currency basis-adjusted quote-currency discount curve satisfying covered interest-rate parity against `#baseDiscountCurve spec`.

     Raises: `Money.FinanceError` if spot or outright forwards are non-positive or pillars are invalid. *)
  val bootstrapFxImpliedDiscount : {
    id : string,
    quoteCurrency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    spotQuotePerBase : real,
    baseDiscountCurve : t,
    pillars : {tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list
  } -> t

  (* `id c` returns the curve identifier string of `c`. *)
  val id : t -> string

  (* `currency c` returns the ISO currency of `c`. *)
  val currency : t -> Money.currency

  (* `asOf c` returns the valuation anchor date of `c`. *)
  val asOf : t -> CivilDate.t

  (* `dayCount c` returns the internal curve year-fraction convention of `c`. *)
  val dayCount : t -> BusinessCalendar.day_count

  (* `interp c` returns the interpolation scheme of `c`. *)
  val interp : t -> interp_kind

  (* `pillars c` returns the calibrated `(maturityDate, discountFactor)` pillar vector of `c`. *)
  val pillars : t -> (CivilDate.t * real) vector

  (* `yearFrac (c, d)` computes the curve time in years from `asOf c` to `d`. *)
  val yearFrac : t * CivilDate.t -> real

  (* `discount (c, d)` evaluates the discount factor `P(asOf, d)` (`1.0` at `d = asOf`).

     Raises: `Money.FinanceError` if `d` precedes `asOf c`. *)
  val discount : t * CivilDate.t -> real

  (* `discountAtTime (c, tYears)` evaluates `P(0, tYears)` for `tYears >= 0.0`.

     Raises: `Money.FinanceError` if `tYears < 0.0` or non-finite. *)
  val discountAtTime : t * real -> real

  (* `forwardDiscount (c, d1, d2)` evaluates `P(asOf, d2) / P(asOf, d1)` for `asOf <= d1 <= d2`.

     Raises: `Money.FinanceError` if `d1 < asOf c` or `d2 < d1`. *)
  val forwardDiscount : t * CivilDate.t * CivilDate.t -> real

  (* `zeroRate (c, comp, d)` returns the zero rate at `d` under compounding convention `comp`.

     Raises: `Money.FinanceError` if `d < asOf c` or `Periodic m` has `m <= 0`. *)
  val zeroRate : t * rate_compounding * CivilDate.t -> real

  (* `zeroRateAtTime (c, tYears)` returns the continuously compounded zero rate at `tYears >= 0.0`. *)
  val zeroRateAtTime : t * real -> real

  (* `instForwardAtTime (c, tYears)` evaluates the instantaneous forward rate `f(0, tYears) = -d/dt ln P(0, t)`. *)
  val instForwardAtTime : t * real -> real

  (* `forwardRate (c, dc, d1, d2)` evaluates the simply compounded forward rate `(P(0, d1)/P(0, d2) - 1) / tau(d1, d2)`.

     Raises: `Money.FinanceError` if `d2 <= d1` or `d1 < asOf c`. *)
  val forwardRate : t * BusinessCalendar.day_count * CivilDate.t * CivilDate.t -> real

  (* `compoundedRfr spec` computes the backward-looking daily compounded RFR over `[#startDate spec, #endDate spec]` combining historical `#lookupFixing spec` on dates `< asOf c` with projected overnight forward rates from `c` on dates `>= asOf c`. *)
  val compoundedRfr : {
    curve : t,
    calendar : BusinessCalendar.t,
    dayCount : BusinessCalendar.day_count,
    startDate : CivilDate.t,
    endDate : CivilDate.t,
    lookupFixing : CivilDate.t -> real option
  } -> real

  (* `parallelShiftBps (c, bps)` returns a curve whose continuous zero rates are shifted uniformly by `bps * 1e~4`. *)
  val parallelShiftBps : t * real -> t
end
```

### 3. `CREDIT_CURVE` (`lib/finance/credit_curve_sig.sml`)

```sml
(* Single-name credit survival and piecewise-constant hazard-rate curves
   bootstrapped from ISDA standard par CDS spread quotes.

   Area: Finance *)
signature CREDIT_CURVE =
sig
  (* Immutable calibrated credit survival curve for a reference entity or counterparty. *)
  type t

  (* Par single-name Credit Default Swap calibration quote. *)
  type cds_quote = {
    tenorLabel : string,
    maturity : CivilDate.t,
    parSpreadBps : real,
    runningCouponBps : real,
    paymentTenor : BusinessCalendar.tenor,
    calendar : BusinessCalendar.t,
    roll : BusinessCalendar.roll_convention,
    dayCount : BusinessCalendar.day_count,
    accruedOnDefault : bool
  }

  (* Maximum number of hazard-rate knots permitted per credit curve (`256`). *)
  val maxKnots : int

  (* `flat spec` builds a constant-hazard credit curve `S(0, t) = exp(-hazardRate * t)` with `#recoveryRate spec` in `[0, 1)`.

     Raises: `Money.FinanceError` if `hazardRate < 0.0` or `recoveryRate` is outside `[0.0, 1.0)`.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val cc = flat {entityId = "ACME", currency = Money.usd, asOf = d0, hazardRate = 0.02, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (survivalAtTime (cc, 1.0) - Math.exp ~0.02) < 1.0e~14 end` *)
  val flat : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    hazardRate : real,
    recoveryRate : real,
    dayCount : BusinessCalendar.day_count
  } -> t

  (* `fromPiecewiseHazard spec` builds a credit curve from strictly increasing knot dates and non-negative piecewise-constant hazard intensities.

     Raises: `Money.FinanceError` if knots are empty, unsorted, exceed `maxKnots`, contain negative hazard rates, or have invalid recovery. *)
  val fromPiecewiseHazard : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    recoveryRate : real,
    dayCount : BusinessCalendar.day_count,
    knots : (CivilDate.t * real) vector
  } -> t

  (* `bootstrapCds spec` sequentially strips piecewise-constant hazard rates from `#quotes spec` discounted on `#discountCurve spec` under the ISDA standard CDS integral.

     Raises: `Money.FinanceError` on invalid quotes, non-positive spreads, or negative implied hazard intensity. *)
  val bootstrapCds : {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    recoveryRate : real,
    discountCurve : YieldCurve.t,
    quotes : cds_quote list
  } -> t

  (* `entityId c` returns the reference entity or counterparty identifier of `c`. *)
  val entityId : t -> string

  (* `currency c` returns the denomination currency of `c`. *)
  val currency : t -> Money.currency

  (* `asOf c` returns the valuation anchor date of `c`. *)
  val asOf : t -> CivilDate.t

  (* `recoveryRate c` returns the assumed recovery fraction `R` in `[0, 1)` of `c`. *)
  val recoveryRate : t -> real

  (* `knots c` returns the calibrated `(knotDate, hazardRate)` vector of `c`. *)
  val knots : t -> (CivilDate.t * real) vector

  (* `survival (c, d)` evaluates the survival probability `S(asOf, d)` in `(0, 1]`.

     Raises: `Money.FinanceError` if `d < asOf c`. *)
  val survival : t * CivilDate.t -> real

  (* `survivalAtTime (c, tYears)` evaluates `S(0, tYears)` for `tYears >= 0.0`. *)
  val survivalAtTime : t * real -> real

  (* `forwardSurvival (c, d1, d2)` evaluates conditional survival `S(0, d2) / S(0, d1)` for `asOf <= d1 <= d2`. *)
  val forwardSurvival : t * CivilDate.t * CivilDate.t -> real

  (* `defaultProb (c, d)` evaluates cumulative default probability `1.0 - survival (c, d)`. *)
  val defaultProb : t * CivilDate.t -> real

  (* `hazardRateAtTime (c, tYears)` returns the piecewise-constant hazard intensity `lambda(tYears)` at `tYears >= 0.0`. *)
  val hazardRateAtTime : t * real -> real

  (* `shiftHazardBps (c, bps)` returns a credit curve whose piecewise hazard rates are shifted by `bps * 1e~4` (floored at `0.0`). *)
  val shiftHazardBps : t * real -> t
end
```

### 4. `VOL_SURFACE` (`lib/finance/vol_surface_sig.sml`)

```sml
(* Arbitrage-aware implied volatility surfaces: total-variance interpolation,
   Gatheral SVI, Hagan SABR (lognormal Black and normal Bachelier), FX Delta
   risk-reversal/butterfly smile inversion, Dupire local volatility, and
   calendar/butterfly no-arbitrage checks.

   Area: Finance *)
signature VOL_SURFACE =
sig
  (* Immutable calibrated implied volatility surface. *)
  type t

  (* Volatility quoting convention (lognormal Black vs. normal Bachelier for low/negative rates). *)
  datatype vol_quote_type =
      LognormalBlack  (* Geometric Brownian / Black-76 lognormal volatility `sigma_B`. *)
    | NormalBachelier (* Arithmetic Brownian / Bachelier normal volatility `sigma_N`. *)

  (* Gatheral raw SVI total-variance slice parameters `w(k) = a + b*(rho*(k - m) + sqrt((k - m)^2 + sigma^2))`. *)
  type svi_params = {a : real, b : real, rho : real, m : real, sigma : real}

  (* Hagan et al. (2002) SABR stochastic-volatility parameters (`alpha > 0`, `beta in [0, 1]`, `|rho| < 1`, `nu >= 0`). *)
  type sabr_params = {alpha : real, beta : real, rho : real, nu : real}

  (* Market-standard FX Delta-quoted smile slice (ATM straddle + 25D/10D Risk Reversal and Butterfly). *)
  type fx_delta_slice = {
    expiry : real,
    forward : real,
    atmVol : real,
    rr25 : real,
    bf25 : real,
    rr10 : real option,
    bf10 : real option
  }

  (* Diagnostic report of calendar-spread (`d_T w >= 0`) and Durrleman butterfly (`g(k) >= 0`) no-arbitrage checks. *)
  type arbitrage_report = {
    calendarFree : bool,
    butterflyFree : bool,
    minTotalVarianceSlope : real,
    minDensityProxy : real,
    notes : string list
  }

  (* Maximum expiry slices permitted on a surface (`128`). *)
  val maxSlices : int

  (* `flatBlack spec` constructs a constant lognormal Black volatility surface.

     Raises: `Money.FinanceError` if `#vol spec <= 0.0` or non-finite.

     Example: `let val s = flatBlack {id = "SPX", asOf = CivilDate.fromYmd {year = 2026, month = 1, day = 1}, dayCount = BusinessCalendar.Act365Fixed, vol = 0.2} in Real.abs (impliedVolBlack s {expiry = 1.0, forward = 100.0, strike = 100.0} - 0.2) < 1.0e~15 end` *)
  val flatBlack : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    vol : real
  } -> t

  (* `flatNormal spec` constructs a constant Bachelier normal volatility surface.

     Raises: `Money.FinanceError` if `#normalVol spec <= 0.0` or non-finite. *)
  val flatNormal : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    normalVol : real
  } -> t

  (* `fromStrikeGrid spec` builds a total-variance surface interpolated via PCHIP in log-moneyness and linear total variance across expiries.

     Raises: `Money.FinanceError` on mismatched dimensions, non-increasing expiries/strikes, or non-positive volatilities. *)
  val fromStrikeGrid : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    quoteType : vol_quote_type,
    expiries : real vector,
    forwards : real vector,
    strikes : real vector,
    vols : real vector vector
  } -> t

  (* `fromSviSlices spec` builds a surface from calibrated Gatheral SVI expiry slices interpolated linearly in total variance.

     Raises: `Money.FinanceError` on invalid SVI constraints or non-increasing expiries. *)
  val fromSviSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    slices : {expiry : real, forward : real, params : svi_params} vector
  } -> t

  (* `fromSabrSlices spec` builds a surface from Hagan SABR expiry slices under `#quoteType spec`.

     Raises: `Money.FinanceError` on invalid SABR parameters or non-increasing expiries. *)
  val fromSabrSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    quoteType : vol_quote_type,
    slices : {expiry : real, forward : real, params : sabr_params} vector
  } -> t

  (* `fromFxDeltaSlices spec` inverts market-standard FX Delta quotes (`ATM`, `25D`/`10D` RR & BF) to strike space and fits SABR expiry slices.

     Raises: `Money.FinanceError` on non-positive forwards/ATM vols or invalid delta spreads. *)
  val fromFxDeltaSlices : {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    slices : fx_delta_slice vector
  } -> t

  (* `sviTotalVariance params k` evaluates Gatheral raw SVI total variance `w(k)` at log-moneyness `k = ln(K / F)`. *)
  val sviTotalVariance : svi_params -> real -> real

  (* `sabrImpliedVolBlack params q` evaluates the Hagan (2002) lognormal Black implied volatility for `q`.

     Raises: `Money.FinanceError` if `forward <= 0`, `strike <= 0`, `expiry <= 0`, or SABR parameters are invalid. *)
  val sabrImpliedVolBlack : sabr_params -> {forward : real, strike : real, expiry : real} -> real

  (* `sabrImpliedVolNormal params q` evaluates the Hagan (2002) Bachelier normal implied volatility for `q`.

     Raises: `Money.FinanceError` if `expiry <= 0` or SABR parameters are invalid. *)
  val sabrImpliedVolNormal : sabr_params -> {forward : real, strike : real, expiry : real} -> real

  (* `calibrateSviSlice spec` fits no-arbitrage-constrained SVI parameters to strike/Black-vol pairs via damped least squares.

     Raises: `Money.FinanceError` if fewer than 3 valid quotes are supplied. *)
  val calibrateSviSlice : {
    expiry : real,
    forward : real,
    strikes : real vector,
    blackVols : real vector
  } -> {params : svi_params, rmseVol : real}

  (* `calibrateSabrSlice spec` fits SABR `(alpha, rho, nu)` for fixed `#beta spec` to strike/vol quotes under `#quoteType spec`.

     Raises: `Money.FinanceError` if fewer than 3 valid quotes are supplied or `beta` is outside `[0, 1]`. *)
  val calibrateSabrSlice : {
    expiry : real,
    forward : real,
    beta : real,
    strikes : real vector,
    vols : real vector,
    quoteType : vol_quote_type
  } -> {params : sabr_params, rmseVol : real}

  (* `id s` returns the surface identifier of `s`. *)
  val id : t -> string

  (* `asOf s` returns the anchor valuation date of `s`. *)
  val asOf : t -> CivilDate.t

  (* `dayCount s` returns the year-fraction convention of `s`. *)
  val dayCount : t -> BusinessCalendar.day_count

  (* `quoteType s` returns the native quoting convention of `s`. *)
  val quoteType : t -> vol_quote_type

  (* `impliedVolBlack s q` evaluates the lognormal Black implied volatility at `q`. *)
  val impliedVolBlack : t -> {expiry : real, forward : real, strike : real} -> real

  (* `impliedVolBlackAtDate s q` evaluates the lognormal Black implied volatility at `#expiryDate q`. *)
  val impliedVolBlackAtDate : t -> {expiryDate : CivilDate.t, forward : real, strike : real} -> real

  (* `impliedVolNormal s q` evaluates the Bachelier normal implied volatility at `q`. *)
  val impliedVolNormal : t -> {expiry : real, forward : real, strike : real} -> real

  (* `totalVariance s q` evaluates total lognormal variance `w(k, T) = T * sigma_B^2`. *)
  val totalVariance : t -> {expiry : real, forward : real, strike : real} -> real

  (* `localVolDupire s q` evaluates Dupire local volatility `sigma_loc(K, T)` from total-variance finite differences. *)
  val localVolDupire : t -> {expiry : real, forward : real, strike : real} -> real

  (* `checkArbitrage s grid` checks calendar-spread and Durrleman butterfly no-arbitrage across `grid`. *)
  val checkArbitrage : t -> {
    expiries : real vector,
    forwards : real vector,
    logMoneynessGrid : real vector
  } -> arbitrage_report

  (* `parallelShiftVol (s, shiftAbs)` shifts the surface volatility uniformly by `shiftAbs` (floored at `1e~4`). *)
  val parallelShiftVol : t * real -> t
end
```

### 5. `MARKET` (`lib/finance/market_sig.sml`)

```sml
(* Point-in-time market environment separating forward bumpable quotes and
   calibrated curves/surfaces from immutable historical fixings, paired with
   PSD correlation matrices (Higham 2002 repair), Sha256 component fingerprints,
   and selective incremental recalibration on factor bumps.

   Area: Finance *)
signature MARKET =
sig
  (* Immutable store of past rate/FX/equity fixings and past credit default events strictly prior to `asOf`. *)
  type fixings

  (* Validated symmetric unit-diagonal positive-semidefinite correlation matrix over named risk factors. *)
  type correlation_matrix

  (* Discrete ex-date cash dividend payment for an equity underlying. *)
  type discrete_dividend = {exDate : CivilDate.t, cashAmount : real}

  (* Equity market data record bound to its denomination currency, discount curve, and volatility surface. *)
  type equity_data = {
    ticker : string,
    currency : Money.currency,
    spot : real,
    dividendYield : real,
    discreteDividends : discrete_dividend list,
    discountCurveId : string,
    volSurfaceId : string
  }

  (* Magnitude and convention of a market risk-factor bump. *)
  datatype bump_value =
      ShiftAbsolute of real (* Add raw delta `dx` (e.g. `0.0001` for +1 bp or `0.01` for +1% vol). *)
    | ShiftRelative of real (* Multiply quote by `1.0 + rel` (e.g. `0.01` for +1% relative spot bump). *)
    | OverrideValue of real (* Replace quote directly with the given finite value. *)

  (* Immutable point-in-time market snapshot at `asOf` holding raw quote recipes, calibrated curves/surfaces, and component digests. *)
  type t

  (* The empty historical `fixings` store. *)
  val emptyFixings : fixings

  (* `addFixing (fx, indexId, date, value)` records a historical fixing observation for `(indexId, date)`.

     Raises: `Money.FinanceError` if `value` is non-finite.

     Example: `let val d = CivilDate.fromYmd {year = 2026, month = 1, day = 2} val fx = addFixing (emptyFixings, "USD-SOFR", d, 0.0425) in case lookupFixing (fx, "USD-SOFR", d) of SOME v => Real.abs (v - 0.0425) < 1.0e~15 | NONE => false end` *)
  val addFixing : fixings * string * CivilDate.t * real -> fixings

  (* `addFixings (fx, indexId, rows)` bulk-inserts `(date, value)` fixing rows for `indexId`. *)
  val addFixings : fixings * string * (CivilDate.t * real) list -> fixings

  (* `lookupFixing (fx, indexId, date)` looks up a recorded fixing for `(indexId, date)`. *)
  val lookupFixing : fixings * string * CivilDate.t -> real option

  (* `requireFixing (fx, indexId, date)` returns the recorded fixing or raises `Money.FinanceError` if missing. *)
  val requireFixing : fixings * string * CivilDate.t -> real

  (* `recordDefault (fx, entityId, info)` records a historical credit default event prior to `asOf`.

     Raises: `Money.FinanceError` if `#realizedRecovery info` is outside `[0.0, 1.0]`. *)
  val recordDefault : fixings * string * {defaultDate : CivilDate.t, realizedRecovery : real} -> fixings

  (* `lookupDefault (fx, entityId)` returns `SOME` historical default event if `entityId` has already defaulted. *)
  val lookupDefault : fixings * string -> {defaultDate : CivilDate.t, realizedRecovery : real} option

  (* `identityCorrelation factors` creates an identity correlation matrix over distinct `factors`.

     Raises: `Money.FinanceError` if `factors` contains duplicate names. *)
  val identityCorrelation : string vector -> correlation_matrix

  (* `correlationFromMatrix (factors, mat)` validates symmetry, unit diagonal, `[-1, 1]` bounds, and positive-semidefiniteness of `mat`.

     Raises: `Money.FinanceError` if `mat` is not a valid PSD correlation matrix. *)
  val correlationFromMatrix : string vector * LinAlg.mat -> correlation_matrix

  (* `nearestCorrelationMatrix opts (factors, mat)` projects symmetric matrix `mat` onto the nearest PSD unit-diagonal correlation matrix via Higham (2002) alternating projections.

     Raises: `Money.FinanceError` if `mat` is not square, non-finite, or `factors` mismatches dimension. *)
  val nearestCorrelationMatrix : {maxIters : int, tol : real} -> string vector * LinAlg.mat -> correlation_matrix

  (* `correlationFactors cm` returns the ordered factor name vector of `cm`. *)
  val correlationFactors : correlation_matrix -> string vector

  (* `correlationOf (cm, factorA, factorB)` returns the pairwise correlation (`1.0` if `factorA = factorB`, `0.0` if absent). *)
  val correlationOf : correlation_matrix * string * string -> real

  (* `correlationMatrix cm` returns the dense `LinAlg.mat` view of `cm`. *)
  val correlationMatrix : correlation_matrix -> LinAlg.mat

  (* `choleskyFactor cm` returns the lower-triangular Cholesky / pivoted-PSD factor `L` satisfying `L * L^T = cm`. *)
  val choleskyFactor : correlation_matrix -> LinAlg.mat

  (* `empty asOf` creates an empty market snapshot anchored at `asOf`. *)
  val empty : CivilDate.t -> t

  (* `asOf m` returns the valuation date of `m`. *)
  val asOf : t -> CivilDate.t

  (* `withYieldCurve (m, curve)` installs pre-built yield curve `curve` under `YieldCurve.id curve`. *)
  val withYieldCurve : t * YieldCurve.t -> t

  (* `withBootstrappedDiscountCurve (m, spec)` bootstraps an OIS/discount curve, records its raw helper recipe for pillar bumping, and installs it in `m`. *)
  val withBootstrappedDiscountCurve : t * {
    id : string,
    currency : Money.currency,
    dayCount : BusinessCalendar.day_count,
    interp : YieldCurve.interp_kind,
    helpers : YieldCurve.rate_helper list
  } -> t

  (* `withBootstrappedProjectionCurve (m, spec)` bootstraps a projection curve against `#discountCurveId spec`, records its recipe, and installs it in `m`.

     Raises: `Money.FinanceError` if `#discountCurveId spec` is missing or forms a dependency cycle. *)
  val withBootstrappedProjectionCurve : t * {
    id : string,
    currency : Money.currency,
    dayCount : BusinessCalendar.day_count,
    interp : YieldCurve.interp_kind,
    discountCurveId : string,
    helpers : YieldCurve.rate_helper list
  } -> t

  (* `withCurrencyDiscountCurve (m, ccy, curveId)` binds `curveId` as the default CSA/OIS discount curve for currency `ccy`. *)
  val withCurrencyDiscountCurve : t * Money.currency * string -> t

  (* `yieldCurve (m, curveId)` retrieves the calibrated yield curve `curveId`.

     Raises: `Money.FinanceError` if `curveId` is not present in `m`. *)
  val yieldCurve : t * string -> YieldCurve.t

  (* `discountCurveForCurrency (m, ccy)` retrieves the default OIS discount curve bound to `ccy`.

     Raises: `Money.FinanceError` if no default discount curve is registered for `ccy`. *)
  val discountCurveForCurrency : t * Money.currency -> YieldCurve.t

  (* `withFxSpot (m, base, quote, rate)` registers spot exchange rate `rate` (quote units per 1 base unit).

     Raises: `Money.FinanceError` if `base = quote` or `rate <= 0.0` or non-finite. *)
  val withFxSpot : t * Money.currency * Money.currency * real -> t

  (* `fxSpot (m, base, quote)` returns `1.0` when `base = quote`, direct or inverse spot, or triangular cross rate via available hub currencies.

     Raises: `Money.FinanceError` if no FX path connects `base` and `quote`. *)
  val fxSpot : t * Money.currency * Money.currency -> real

  (* `fxForward (m, base, quote, maturity)` computes the covered-interest-parity outright FX forward `S * P_base(0, T) / P_quote(0, T)`. *)
  val fxForward : t * Money.currency * Money.currency * CivilDate.t -> real

  (* `withEquity (m, eq)` installs equity spot, dividend yield, discrete dividends, and curve/vol bindings in `m`.

     Raises: `Money.FinanceError` if `#spot eq <= 0.0` or non-finite. *)
  val withEquity : t * equity_data -> t

  (* `equity (m, ticker)` retrieves equity market data for `ticker`.

     Raises: `Money.FinanceError` if `ticker` is absent. *)
  val equity : t * string -> equity_data

  (* `equityForward (m, ticker, maturity)` computes the no-arbitrage forward equity price adjusted for continuous dividend yield and discrete ex-date cash dividends. *)
  val equityForward : t * string * CivilDate.t -> real

  (* `withVolSurface (m, surf)` installs calibrated volatility surface `surf` under `VolSurface.id surf`. *)
  val withVolSurface : t * VolSurface.t -> t

  (* `volSurface (m, surfaceId)` retrieves volatility surface `surfaceId`.

     Raises: `Money.FinanceError` if `surfaceId` is absent. *)
  val volSurface : t * string -> VolSurface.t

  (* `withCreditCurve (m, cc)` installs pre-built credit curve `cc` under `CreditCurve.entityId cc`. *)
  val withCreditCurve : t * CreditCurve.t -> t

  (* `withBootstrappedCreditCurve (m, spec)` bootstraps a par-CDS credit curve against `#discountCurveId spec`, stores its quote recipe, and installs it in `m`. *)
  val withBootstrappedCreditCurve : t * {
    entityId : string,
    currency : Money.currency,
    recoveryRate : real,
    discountCurveId : string,
    quotes : CreditCurve.cds_quote list
  } -> t

  (* `creditCurve (m, entityId)` retrieves the credit survival curve for `entityId`.

     Raises: `Money.FinanceError` if `entityId` is absent. *)
  val creditCurve : t * string -> CreditCurve.t

  (* `withCorrelations (m, cm)` installs global cross-factor correlation matrix `cm` in `m`. *)
  val withCorrelations : t * correlation_matrix -> t

  (* `correlations m` returns the installed `correlation_matrix` (or empty identity matrix if none was set). *)
  val correlations : t -> correlation_matrix

  (* `riskFactors m` enumerates all bumpable `Money.risk_factor_key` pillars currently registered in `m`. *)
  val riskFactors : t -> Money.risk_factor_key list

  (* `fingerprint m` returns the deterministic SHA-256 hex digest of all calibrated market state in `m`. *)
  val fingerprint : t -> string

  (* `componentFingerprint (m, id)` returns the deterministic SHA-256 hex digest of a single market component `id`. *)
  val componentFingerprint : t * Money.market_id -> string

  (* `applyBump (m, (factor, bump))` applies `bump` to `factor`, selectively re-bootstraps ONLY curves/surfaces depending on `factor`, and returns `(bumpedMarket, dirtyIds)`.

     Raises: `Money.FinanceError` if `factor` is unknown or the bumped quote violates positivity/arbitrage bounds. *)
  val applyBump : t * (Money.risk_factor_key * bump_value) -> t * Money.market_id_set

  (* `rollAsOf (m, newAsOf)` advances `asOf m` forward to `newAsOf >= asOf m` holding term-structure zero rates and implied vols fixed by residual tenor (for Theta calculation).

     Raises: `Money.FinanceError` if `newAsOf < asOf m`. *)
  val rollAsOf : t * CivilDate.t -> t
end
```

### 6. `SYNTHETIC_MARKET` (`lib/finance/synthetic_market_sig.sml`)

```sml
(* Reproducible arbitrage-free synthetic market data generators seeded by
   `Random.gen`: Nelson-Siegel-Svensson yield curves, SVI equity smirks, SABR
   FX/IR smiles, rating-tiered CDS curves, PSD cross-asset correlation matrices,
   historical fixing paths, and a standard multi-currency environment.

   Area: Finance *)
signature SYNTHETIC_MARKET =
sig
  (* Parametric yield-curve regime shape for Nelson-Siegel-Svensson quote generation. *)
  datatype curve_shape =
      NormalUpward  (* Upward-sloping normal term structure. *)
    | InvertedCurve (* Short-end policy-tightening inversion. *)
    | HumpedCurve   (* Mid-belly hump around 2Y-5Y maturities. *)
    | LowRateCurve  (* Low / near-zero front-end regime testing normal-vol stability. *)

  (* Broad credit quality tier controlling par CDS spread levels and curve slope. *)
  datatype credit_tier =
      TierAAA (* Prime sovereign / supranational spread tier (~15-30 bps). *)
    | TierAA  (* High-grade financial / corporate spread tier (~30-55 bps). *)
    | TierA   (* Upper-medium investment-grade spread tier (~55-90 bps). *)
    | TierBBB (* Lower-medium investment-grade spread tier (~100-175 bps). *)
    | TierBB  (* High-yield crossover spread tier (~220-350 bps). *)
    | TierB   (* Non-investment-grade spread tier (~400-600 bps). *)
    | TierCCC (* Distressed / inverted hazard curve tier (~850+ bps). *)

  (* Nelson-Siegel-Svensson 6-parameter continuous zero-rate model. *)
  type nss_params = {
    beta0 : real,
    beta1 : real,
    beta2 : real,
    beta3 : real,
    tau1 : real,
    tau2 : real
  }

  (* `defaultNss shape` returns calibrated realistic NSS parameters for `shape`. *)
  val defaultNss : curve_shape -> nss_params

  (* `nssZeroRate params tYears` evaluates the NSS continuous zero rate at `tYears >= 0.0`.

     Example: `Real.abs (nssZeroRate (defaultNss NormalUpward) 0.0 - (#beta0 (defaultNss NormalUpward) + #beta1 (defaultNss NormalUpward))) < 1.0e~12` *)
  val nssZeroRate : nss_params -> real -> real

  (* `genYieldHelpers spec rng` generates realistic deposit + OIS/IBOR swap calibration helpers from `#shape spec` plus optional bounded random quote jitter (`#jitterBps spec`). *)
  val genYieldHelpers : {
    asOf : CivilDate.t,
    currency : Money.currency,
    calendar : BusinessCalendar.t,
    shape : curve_shape,
    iborBasisBps : real option,
    jitterBps : real
  } -> Random.gen -> YieldCurve.rate_helper list * Random.gen

  (* `genEquitySviSurface spec rng` builds a guaranteed calendar- and butterfly-arbitrage-free multi-expiry SVI equity volatility surface with realistic negative downside skew. *)
  val genEquitySviSurface : {
    id : string,
    asOf : CivilDate.t,
    spot : real,
    rate : real,
    divYield : real,
    atmVol1Y : real,
    skew : real
  } -> Random.gen -> VolSurface.t * Random.gen

  (* `genFxSabrSurface spec rng` builds an arbitrage-free multi-expiry SABR FX volatility surface matching `#atmVol1Y spec`, `#rr25 spec`, and `#bf25 spec`. *)
  val genFxSabrSurface : {
    id : string,
    asOf : CivilDate.t,
    spot : real,
    domRate : real,
    forRate : real,
    atmVol1Y : real,
    rr25 : real,
    bf25 : real
  } -> Random.gen -> VolSurface.t * Random.gen

  (* `genCdsQuotes spec rng` generates realistic 1Y/3Y/5Y/7Y/10Y par CDS quotes and standard recovery rate for `#tier spec`. *)
  val genCdsQuotes : {
    asOf : CivilDate.t,
    calendar : BusinessCalendar.t,
    tier : credit_tier,
    jitterBps : real
  } -> Random.gen -> {recoveryRate : real, quotes : CreditCurve.cds_quote list} * Random.gen

  (* `genCorrelationMatrix spec rng` generates a realistic factor-structured PSD `Market.correlation_matrix` over `#factors spec`. *)
  val genCorrelationMatrix : {
    factors : string vector,
    numLatentFactors : int
  } -> Random.gen -> Market.correlation_matrix * Random.gen

  (* `genFixingHistory spec rng` generates deterministic daily historical fixings on `#calendar spec` business days in `[#startDate spec .. #endDate spec]` via OU or GBM dynamics. *)
  val genFixingHistory : {
    indexId : string,
    calendar : BusinessCalendar.t,
    startDate : CivilDate.t,
    endDate : CivilDate.t,
    initialValue : real,
    meanRevertLevel : real,
    speed : real,
    vol : real,
    lognormal : bool
  } -> Random.gen -> (CivilDate.t * real) list * Random.gen

  (* `standardMultiCurrency asOf rng` builds a complete calibrated 4-currency (`USD`, `EUR`, `GBP`, `JPY`) multi-curve, FX, 5-equity, 6-credit-entity, PSD-correlated market plus 1-year historical fixings ready for demos, tests, and benchmarks. *)
  val standardMultiCurrency : CivilDate.t -> Random.gen -> {
    market : Market.t,
    fixings : Market.fixings,
    nextGen : Random.gen
  }
end
```

### 7. `LEGAL` (`lib/finance/legal_sig.sml`)

```sml
(* Point-in-time legal agreements: counterparty credit and funding profiles,
   ISDA 1992/2002 Master Agreements, VM/IM Credit Support Annexes (thresholds,
   MTAs, independent amounts, one-way/two-way posting, Margin Period of Risk),
   and deterministic as-of netting-set and collateral-pool resolution.

   Area: Finance *)
signature LEGAL =
sig
  (* Canonical counterparty or legal-entity identifier string. *)
  type party_id = string

  (* Product-class eligibility tag governing ISDA Master Agreement and CSA scope. *)
  datatype product_class =
      CashProduct   (* Cash balances and money-market deposits. *)
    | FxProduct     (* FX forwards, FX swaps, NDFs, and FX options. *)
    | EquityProduct (* Equity spots, single-name options, and equity basket options. *)
    | RatesProduct  (* Bonds, interest rate swaps, swaptions, and caps/floors. *)
    | CreditProduct (* Single-name credit default swaps and credit-linked trades. *)
    | HybridProduct (* Multi-asset or bespoke custom `Contract.t` derivatives. *)

  (* Counterparty or reporting-institution legal entity carrying credit and funding terms. *)
  type party = {
    id : party_id,
    name : string,
    creditCurveId : string,
    fundingSpreadPosBps : real,
    fundingSpreadNegBps : real,
    rating : string option
  }

  (* Governing ISDA Master Agreement edition. *)
  datatype isda_version =
      Isda1992 (* 1992 ISDA Master Agreement. *)
    | Isda2002 (* 2002 ISDA Master Agreement. *)

  (* Point-in-time ISDA Master Agreement defining close-out netting across eligible trades. *)
  type master_agreement = {
    id : string,
    version : isda_version,
    partyA : party_id,
    partyB : party_id,
    effectiveDate : CivilDate.t,
    terminationDate : CivilDate.t option,
    closeOutNettingEnforceable : bool,
    eligibleProducts : product_class list option
  }

  (* Variation-margin collateral posting asymmetry under a Credit Support Annex. *)
  datatype posting_direction =
      TwoWay                  (* Bilateral CSA: both parties post variation margin against negative MtM. *)
    | OneWayCounterpartyPosts (* Unilateral CSA: only the external counterparty posts collateral to us. *)
    | OneWayWePost            (* Unilateral CSA: only we post collateral to the external counterparty. *)

  (* Point-in-time Credit Support Annex attached beneath an ISDA Master Agreement. *)
  type csa = {
    id : string,
    masterAgreementId : string,
    effectiveDate : CivilDate.t,
    terminationDate : CivilDate.t option,
    baseCurrency : Money.currency,
    collateralCurveId : string,
    postingDirection : posting_direction,
    thresholdCpty : real,
    thresholdOwn : real,
    mtaCpty : real,
    mtaOwn : real,
    independentAmount : real,
    marginPeriodOfRiskDays : int,
    marginCalendar : BusinessCalendar.t,
    eligibleProducts : product_class list option
  }

  (* Immutable repository of legal entities, ISDA Master Agreements, and CSAs. *)
  type book

  (* Lightweight trade legal-routing descriptor extracted from `Instrument.portfolio`. *)
  type trade_ref = {
    tradeId : string,
    ourParty : party_id,
    counterparty : party_id,
    productClass : product_class,
    masterAgreementId : string option,
    csaId : string option
  }

  (* Resolved collateral sub-pool beneath a close-out netting set (`csa = NONE` indicates uncollateralized trades). *)
  type collateral_pool = {
    poolId : string,
    csa : csa option,
    tradeIds : string list
  }

  (* Resolved close-out netting set at valuation date `asOf` (`isNetted = false` for singleton unnetted trades). *)
  type netting_set = {
    nettingSetId : string,
    counterparty : party_id,
    masterAgreement : master_agreement option,
    isNetted : bool,
    pools : collateral_pool list,
    allTradeIds : string list
  }

  (* The empty legal agreement `book`. *)
  val emptyBook : book

  (* `withParty (b, p)` registers or updates party `p` in `b`.

     Raises: `Money.FinanceError` if `#id p` is empty or funding spreads are non-finite.

     Example: `let val p = {id = "US", name = "Rune Bank", creditCurveId = "US-CDS", fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 35.0, rating = SOME "AA"} val b = withParty (emptyBook, p) in #id (party (b, "US")) = "US" end` *)
  val withParty : book * party -> book

  (* `withMasterAgreement (b, ma)` registers ISDA Master Agreement `ma` in `b`.

     Raises: `Money.FinanceError` if `partyA = partyB`, dates are inverted, or ID is empty. *)
  val withMasterAgreement : book * master_agreement -> book

  (* `withCsa (b, annex)` registers Credit Support Annex `annex` in `b`.

     Raises: `Money.FinanceError` if thresholds/MTAs/MPoR are negative, dates are inverted, or parent MA is missing. *)
  val withCsa : book * csa -> book

  (* `party (b, pid)` looks up legal entity `pid` in `b`.

     Raises: `Money.FinanceError` if `pid` is not registered. *)
  val party : book * party_id -> party

  (* `masterAgreement (b, maId)` looks up ISDA Master Agreement `maId` in `b`.

     Raises: `Money.FinanceError` if `maId` is not registered. *)
  val masterAgreement : book * string -> master_agreement

  (* `csa (b, csaId)` looks up Credit Support Annex `csaId` in `b`.

     Raises: `Money.FinanceError` if `csaId` is not registered. *)
  val csa : book * string -> csa

  (* `isMasterActiveOn (ma, asOf)` returns `true` iff `ma` is effective and not terminated on `asOf`. *)
  val isMasterActiveOn : master_agreement * CivilDate.t -> bool

  (* `isCsaActiveOn (annex, asOf)` returns `true` iff `annex` is effective and not terminated on `asOf`. *)
  val isCsaActiveOn : csa * CivilDate.t -> bool

  (* `resolveNettingSets spec` partitions `#trades spec` deterministically into unnetted singletons (where no active enforceable ISDA MA governs a trade) and ISDA close-out netting sets with active CSA collateral pools as of `#asOf spec`.

     Raises: `Money.FinanceError` on duplicate trade IDs, unknown counterparties, or mismatched explicit agreement references. *)
  val resolveNettingSets : {
    asOf : CivilDate.t,
    ourParty : party_id,
    legalBook : book,
    trades : trade_ref list
  } -> netting_set list

  (* `dependenciesOfNettingSet (b, ns)` returns all `Money.market_id` credit curves and collateral discount curves required to evaluate XVA on `ns`. *)
  val dependenciesOfNettingSet : book * netting_set -> Money.market_id_set
end
```

### 8. `CONTRACT` (`lib/finance/contract_sig.sml`)

```sml
(* Composable multi-currency financial contract combinator language
   (Peyton Jones, Eber & Seward 2000; Bahr, Berthold & Elsman 2015) with
   path functionals, credit default triggers, Bermudan/American exercise,
   static market-dependency extraction, algebraic simplification, and
   path-step residual reduction.

   Area: Finance *)
signature CONTRACT =
sig
  (* Maximum nesting depth permitted in a validated contract or observable AST (`512`). *)
  val maxContractDepth : int

  (* Maximum total AST node count permitted in a validated contract (`100000`). *)
  val maxContractNodes : int

  (* Maximum discrete exercise dates permitted in a single `Anytime` node (`2500`). *)
  val maxExerciseDates : int

  (* Contract observation date anchor. *)
  datatype obs_date =
      AtDate of CivilDate.t (* Fixed civil calendar observation or settlement date. *)

  (* Real-valued stochastic or deterministic market observable evaluated along a path. *)
  datatype obs =
      Const of real                                                                    (* Constant real scalar. *)
    | DaysSince of CivilDate.t                                                         (* Signed calendar day offset from anchor date. *)
    | EquitySpotObs of string                                                          (* Spot price of equity `ticker` at current evaluation date. *)
    | FxRateObs of Money.currency * Money.currency                                     (* Spot FX rate `(base, quote)` at current evaluation date. *)
    | DiscountFactorObs of {curveId : string, maturity : CivilDate.t}                  (* Conditional zero-coupon bond `P(t, maturity)` on `curveId`. *)
    | ForwardRateObs of {
        curveId : string,
        dayCount : BusinessCalendar.day_count,
        startDate : CivilDate.t,
        endDate : CivilDate.t
      }                                                                                (* Conditional simple forward rate over `[startDate, endDate]`. *)
    | FixingObs of {indexId : string, date : CivilDate.t}                              (* Realized historical or path-simulated fixing of `indexId` on `date`. *)
    | SurvivalObs of string                                                            (* Conditional survival indicator (`1.0` alive, `0.0` defaulted) for `entityId`. *)
    | RunningMaxObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise running maximum of `underlying` over observation `dates`. *)
    | RunningMinObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise running minimum of `underlying` over observation `dates`. *)
    | RunningAvgObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise arithmetic average of `underlying` over observation `dates`. *)
    | NegObs of obs                                                                    (* Arithmetic negation `-x`. *)
    | AbsObs of obs                                                                    (* Absolute value `|x|`. *)
    | ExpObs of obs                                                                    (* Exponential `exp(x)`. *)
    | LogObs of obs                                                                    (* Natural logarithm `ln(x)`. *)
    | SqrtObs of obs                                                                   (* Square root `sqrt(x)`. *)
    | AddObs of obs * obs                                                              (* Sum `x + y`. *)
    | SubObs of obs * obs                                                              (* Difference `x - y`. *)
    | MulObs of obs * obs                                                              (* Product `x * y`. *)
    | DivObs of obs * obs                                                              (* Quotient `x / y`. *)
    | MaxObs of obs * obs                                                              (* Pointwise maximum `max(x, y)`. *)
    | MinObs of obs * obs                                                              (* Pointwise minimum `min(x, y)`. *)
    | CondObs of cond * obs * obs                                                      (* Branching observable `if p then a else b`. *)

  (* Boolean stochastic event or barrier condition evaluated along a path. *)
  and cond =
      TrueCond                                                         (* Always true condition. *)
    | FalseCond                                                        (* Always false condition. *)
    | NotCond of cond                                                  (* Logical negation. *)
    | AndCond of cond * cond                                           (* Logical conjunction. *)
    | OrCond of cond * cond                                            (* Logical disjunction. *)
    | DefaultedBy of {entityId : string, byDate : CivilDate.t}         (* True iff `entityId` defaulted on or before `byDate`. *)
    | LtObs of obs * obs                                               (* Strict inequality `a < b`. *)
    | LeObs of obs * obs                                               (* Non-strict inequality `a <= b`. *)
    | GtObs of obs * obs                                               (* Strict inequality `a > b`. *)
    | GeObs of obs * obs                                               (* Non-strict inequality `a >= b`. *)

  (* Composable multi-currency derivative contract combinator AST. *)
  datatype t =
      Zero                                                                             (* Worthless contract with no rights or obligations. *)
    | One of Money.currency                                                            (* Receive 1 unit of `currency` immediately upon acquisition. *)
    | Give of t                                                                        (* Reverse all rights and obligations (`-c`). *)
    | Scale of obs * t                                                                 (* Acquire `c` scaled by observable `obs` evaluated at acquisition time. *)
    | And of t * t                                                                     (* Acquire both `c1` and `c2`. *)
    | Or of t * t                                                                      (* Holder chooses the higher-valued contract between `c1` and `c2`. *)
    | Cond of cond * t * t                                                             (* Acquire `c1` if `cond` holds at acquisition time, otherwise `c2`. *)
    | When of obs_date * t                                                             (* Acquire `c` on `#1 obs_date`. *)
    | Anytime of {window : DateRange.t, exerciseDates : CivilDate.t vector, inner : t} (* Holder may acquire `inner` once on any date in `exerciseDates` inside `window` (Bermudan/American). *)
    | Until of cond * t                                                                (* Acquire `c` provided `cond` has not triggered; terminates (knocks out) once `cond` becomes true. *)

  (* `cashflow (d, ccy, amt)` builds `When (AtDate d, Scale (Const amt, One ccy))`.

     Example: `horizon (cashflow (CivilDate.fromYmd {year = 2027, month = 6, day = 15}, Money.usd, 100.0)) = SOME (CivilDate.fromYmd {year = 2027, month = 6, day = 15})` *)
  val cashflow : CivilDate.t * Money.currency * real -> t

  (* `allOf cs` combines a list of contracts with `And` (returning `Zero` on `[]`). *)
  val allOf : t list -> t

  (* `europeanCall spec` builds a standard European call payoff `max(underlying - strike, 0) * notional` settled on `#settlement spec`. *)
  val europeanCall : {
    expiry : CivilDate.t,
    settlement : CivilDate.t,
    currency : Money.currency,
    notional : real,
    underlying : obs,
    strike : real
  } -> t

  (* `europeanPut spec` builds a standard European put payoff `max(strike - underlying, 0) * notional` settled on `#settlement spec`. *)
  val europeanPut : {
    expiry : CivilDate.t,
    settlement : CivilDate.t,
    currency : Money.currency,
    notional : real,
    underlying : obs,
    strike : real
  } -> t

  (* `validate c` checks `maxContractDepth`, `maxContractNodes`, `maxExerciseDates`, and finiteness of all `Const` scalars.

     Raises: `Money.FinanceError` if any safety bound or invariant is violated. *)
  val validate : t -> unit

  (* `nodeCount c` returns the total number of contract, observable, and condition AST nodes in `c`. *)
  val nodeCount : t -> int

  (* `depth c` returns the maximum nesting depth of `c`. *)
  val depth : t -> int

  (* `horizon c` returns `SOME` of the latest observation, settlement, or exercise date in `c`, or `NONE` if `c` has no dated obligations. *)
  val horizon : t -> CivilDate.t option

  (* `eventDates c` returns all distinct observation, fixing, settlement, and exercise dates in `c` in strict chronological order. *)
  val eventDates : t -> CivilDate.t vector

  (* `currencies c` returns all distinct `Money.currency` values referenced by `c` in canonical order. *)
  val currencies : t -> Money.currency list

  (* `dependencies c` statically extracts the complete `Money.market_id_set` read by `c` for incremental pricing invalidation. *)
  val dependencies : t -> Money.market_id_set

  (* `simplify c` performs semantics-preserving algebraic simplification (`Give (Give c) = c`, `And (Zero, c) = c`, `Scale (Const 0.0, c) = Zero`, constant folding).

     Example: `(case simplify (Give (Give (One Money.usd))) of One c => c = Money.usd | _ => false)` *)
  val simplify : t -> t

  (* `advance env c` performs one Bahr-Berthold-Elsman horizon step across `(fromDate, toDate]`, returning `(realizedCashflows, simplifiedResidualContract)`. *)
  val advance : {
    fromDate : CivilDate.t,
    toDate : CivilDate.t,
    evalObsAt : CivilDate.t * obs -> real,
    evalCondAt : CivilDate.t * cond -> bool,
    chooseOr : CivilDate.t * t * t -> bool
  } -> t -> Money.bag * t
end
```

### 9. `INSTRUMENT` (`lib/finance/instrument_sig.sml`)

```sml
(* Strongly typed canonical financial instruments across Cash, FX, Equity,
   Fixed Income, Interest Rate Derivatives, Credit Default Swaps, and bespoke
   `CustomContract` payoffs, with lossless lowering to `Contract.t`, directed
   `trade` perspective, and `portfolio` containers.

   Area: Finance *)
signature INSTRUMENT =
sig
  (* Option payoff parity (call vs. put). *)
  datatype call_put =
      Call (* Right to buy at strike `max(S - K, 0)`. *)
    | Put  (* Right to sell at strike `max(K - S, 0)`. *)

  (* Interest-rate swap fixed-leg direction. *)
  datatype pay_receive =
      PayFixed     (* Pay fixed coupon, receive floating index. *)
    | ReceiveFixed (* Receive fixed coupon, pay floating index. *)

  (* Credit Default Swap protection direction. *)
  datatype protection_side =
      ProtectionBuyer  (* Pay running spread, receive `(1 - R) * notional` upon credit event. *)
    | ProtectionSeller (* Receive running spread, pay `(1 - R) * notional` upon credit event. *)

  (* Option exercise schedule style. *)
  datatype exercise_style =
      EuropeanExercise                      (* Exercise permitted only at `expiryDate`. *)
    | BermudanExercise of CivilDate.t vector (* Exercise permitted on the listed chronological dates. *)
    | AmericanExercise of {gridSteps : int} (* Continuous exercise discretized on `gridSteps` dates for PDE/MC. *)

  (* Single or double barrier monitoring type. *)
  datatype barrier_kind =
      UpAndOut             (* Knocks out if underlying reaches or exceeds `level`. *)
    | DownAndOut           (* Knocks out if underlying reaches or falls below `level`. *)
    | UpAndIn              (* Activates if underlying reaches or exceeds `level`. *)
    | DownAndIn            (* Activates if underlying reaches or falls below `level`. *)
    | DoubleKnockOut of real (* Knocks out if underlying exits `(level, upperLevel)`. *)

  (* Barrier monitoring specification (`observationDates = NONE` implies continuous / PDE monitoring). *)
  type barrier_spec = {
    kind : barrier_kind,
    level : real,
    rebate : real,
    observationDates : CivilDate.t vector option
  }

  (* Asian option averaging convention. *)
  datatype asian_kind =
      ArithmeticAverage (* Arithmetic mean of underlying fixings across observation dates. *)
    | GeometricAverage  (* Geometric mean of underlying fixings across observation dates. *)

  (* Multi-underlying equity basket aggregation function. *)
  datatype basket_payoff =
      WeightedSumBasket of real vector  (* Weighted sum `sum_i w_i * S_i(T)`. *)
    | BestOfBasket of real vector       (* Maximum normalized performance `max_i (S_i(T) / ref_i)`. *)
    | WorstOfBasket of real vector      (* Minimum normalized performance `min_i (S_i(T) / ref_i)`. *)
    | OutperformanceBasket of real * real (* Spread `w1 * S_1(T) - w2 * S_2(T)`. *)

  (* Bond coupon leg structure. *)
  datatype bond_coupon =
      ZeroCouponBond (* Single principal redemption at maturity with zero interim coupons. *)
    | FixedCouponBond of {
        couponRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      } (* Fixed-rate coupon bond over `schedule`. *)
    | FloatingRateBond of {
        indexCurveId : string,
        indexName : string,
        spreadBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      } (* Floating-rate note projecting off `indexCurveId` plus `spreadBps`. *)

  (* Interest-rate caplet / floorlet polarity. *)
  datatype cap_floor_kind =
      Cap   (* Sequence of caplets paying `max(L - K, 0)`. *)
    | Floor (* Sequence of floorlets paying `max(K - L, 0)`. *)

  (* Underlying fixed-vs-floating swap parameters for a European `Swaption`. *)
  type swaption_swap = {
    currency : Money.currency,
    notional : real,
    strikeRate : real,
    fixedSchedule : BusinessCalendar.schedule_spec,
    fixedDayCount : BusinessCalendar.day_count,
    floatSchedule : BusinessCalendar.schedule_spec,
    floatDayCount : BusinessCalendar.day_count,
    discountCurveId : string,
    projectionCurveId : string
  }

  (* Canonical financial instrument sum type across all initial asset classes plus arbitrary `CustomContract`. *)
  datatype t =
      Cash of {
        currency : Money.currency,
        amount : real,
        settlementDate : CivilDate.t
      } (* Spot or future-dated single-currency cashflow. *)
    | FxForward of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        strike : real,
        deliveryDate : CivilDate.t,
        settlementCcy : Money.currency option
      } (* Deliverable FX forward (`settlementCcy = NONE`) or cash-settled NDF (`SOME ccy`). *)
    | FxSwap of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        nearDate : CivilDate.t,
        nearRate : real,
        farDate : CivilDate.t,
        farRate : real
      } (* Simultaneous near-leg and opposite far-leg FX exchange. *)
    | FxOption of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        volSurfaceId : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        notionalBase : real,
        strike : real,
        expiryDate : CivilDate.t,
        deliveryDate : CivilDate.t
      } (* Vanilla, American/Bermudan, or Barrier FX option on `baseCcy/quoteCcy`. *)
    | EquitySpot of {
        ticker : string,
        shares : real
      } (* Funded equity share position (`shares` positive = long, negative = short). *)
    | EquityOption of {
        ticker : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        asian : (asian_kind * CivilDate.t vector) option,
        contracts : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      } (* Single-name equity European, American, Bermudan, Asian, or Barrier option. *)
    | EquityBasketOption of {
        tickers : string vector,
        payoff : basket_payoff,
        optionKind : call_put,
        exercise : exercise_style,
        currency : Money.currency,
        notional : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      } (* Multi-asset correlated equity basket / rainbow option. *)
    | Bond of {
        currency : Money.currency,
        notional : real,
        issueDate : CivilDate.t,
        maturityDate : CivilDate.t,
        discountCurveId : string,
        issuerEntityId : string option,
        coupon : bond_coupon
      } (* Risk-free (`issuerEntityId = NONE`) or risky defaultable zero, fixed, or floating bond. *)
    | InterestRateSwap of {
        currency : Money.currency,
        side : pay_receive,
        notional : real,
        notionalSchedule : (CivilDate.t * real) list option,
        fixedRate : real,
        fixedSchedule : BusinessCalendar.schedule_spec,
        fixedDayCount : BusinessCalendar.day_count,
        floatSchedule : BusinessCalendar.schedule_spec,
        floatDayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        fixingIndexId : string,
        floatSpreadBps : real
      } (* Multi-curve fixed-vs-floating IRS / OIS with optional amortizing notional schedule. *)
    | Swaption of {
        optionSide : pay_receive,
        expiryDate : CivilDate.t,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        underlyingSwap : swaption_swap
      } (* European payer or receiver swaption calibrated against an IR volatility surface. *)
    | CapFloor of {
        currency : Money.currency,
        kind : cap_floor_kind,
        notional : real,
        strikeRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        fixingIndexId : string
      } (* Strip of interest-rate caplets or floorlets. *)
    | CreditDefaultSwap of {
        referenceEntityId : string,
        currency : Money.currency,
        side : protection_side,
        notional : real,
        runningCouponBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        upfrontAmount : real,
        upfrontDate : CivilDate.t option,
        accruedOnDefault : bool
      } (* ISDA standard single-name Credit Default Swap. *)
    | CustomContract of {
        label : string,
        productClass : Legal.product_class,
        reportingCcy : Money.currency,
        contract : Contract.t
      } (* Arbitrary bespoke derivative expressed directly in `Contract.t`. *)

  (* Directed financial trade binding an instrument to `ourParty` (reporting institution) and external `counterparty`. *)
  type trade = {
    id : string,
    instrument : t,
    ourParty : Legal.party_id,
    counterparty : Legal.party_id,
    tradeDate : CivilDate.t,
    masterAgreementId : string option,
    csaId : string option,
    book : string option
  }

  (* Named collection of trades valued under a shared reporting perspective and reporting currency. *)
  type portfolio = {
    id : string,
    ourParty : Legal.party_id,
    reportingCurrency : Money.currency,
    trades : trade vector
  }

  (* Maximum trades permitted in a single portfolio validation call (`100000`). *)
  val maxPortfolioTrades : int

  (* `productClass inst` returns the legal/regulatory `Legal.product_class` of `inst`.

     Example: `productClass (Cash {currency = Money.usd, amount = 100.0, settlementDate = CivilDate.fromYmd {year = 2026, month = 6, day = 1}}) = Legal.CashProduct` *)
  val productClass : t -> Legal.product_class

  (* `maturity inst` returns the final cashflow, delivery, or exercise maturity date of `inst`. *)
  val maturity : t -> CivilDate.t

  (* `currencies (m, inst)` returns all distinct ISO currencies involved in `inst`. *)
  val currencies : Market.t * t -> Money.currency list

  (* `dependencies (m, inst)` statically extracts all `Money.market_id` dependencies of `inst` for incremental repricing. *)
  val dependencies : Market.t * t -> Money.market_id_set

  (* `toContract env inst` canonically lowers any `Instrument.t` into an equivalent `Contract.t` payoff representation (substituting realized `#fixings env` for resets prior to `#asOf env`).

     Raises: `Money.FinanceError` if required historical fixings or schedules are invalid. *)
  val toContract : {
    asOf : CivilDate.t,
    market : Market.t,
    fixings : Market.fixings
  } -> t -> Contract.t

  (* `validatePortfolio pf` checks unique trade IDs, consistent `ourParty`, `maxPortfolioTrades`, and valid underlying contracts.

     Raises: `Money.FinanceError` if any portfolio invariant fails. *)
  val validatePortfolio : portfolio -> unit

  (* `toLegalRefs pf` extracts `Legal.trade_ref` descriptors for `Legal.resolveNettingSets`. *)
  val toLegalRefs : portfolio -> Legal.trade_ref list
end
```

### 10. `MONTE_CARLO` (`lib/finance/monte_carlo_sig.sml`)

```sml
(* Correlated multi-currency, multi-asset Monte Carlo engine: Hull-White
   1-Factor short rates with closed-form affine discount bond reconstruction,
   FX diffusion, Equity GBM / Local-Vol / Andersen QE Heston, Cox credit
   defaults, counter-based CRN (`Random.hash`), antithetic variates, and
   Longstaff-Schwartz (`LSM`) backward QR regression.

   Area: Finance *)
signature MONTE_CARLO =
sig
  (* Maximum `(numPaths * numSteps * numFactors)` simulation cell budget (`25000000`) to prevent allocation bombs. *)
  val maxScenarioCells : int

  (* Hull-White 1-Factor Gaussian short-rate parameters (`meanReversion > 0`, `sigma >= 0`). *)
  type hw1f_params = {meanReversion : real, sigma : real}

  (* Equity spot diffusion process choice. *)
  datatype equity_dynamics =
      LognormalGbm    (* Black-Scholes correlated geometric Brownian motion using ATM/term-structure vol. *)
    | DupireLocalVol  (* Dupire local-volatility diffusion extracted from the equity's `VolSurface.t`. *)
    | HestonQe of {
        v0 : real,
        kappa : real,
        theta : real,
        xi : real,
        rhoSpotVar : real
      } (* Heston stochastic volatility simulated via Andersen (2008) Quadratic-Exponential (`QE`) scheme. *)

  (* Multi-asset diffusion model calibration specification. *)
  type model_spec = {
    defaultHw1f : hw1f_params,
    currencyHw1f : (Money.currency * hw1f_params) list,
    equityModels : (string * equity_dynamics) list,
    lsmPolynomialDegree : int
  }

  (* Monte Carlo simulation configuration with deterministic `seed`, antithetic pairing, and time-grid controls. *)
  type config = {
    numPaths : int,
    antithetic : bool,
    seed : Word64.word,
    timeGrid : CivilDate.t vector option,
    maxStepsPerYear : int,
    model : model_spec
  }

  (* Monte Carlo price estimate with standard error and 95% asymptotic confidence interval. *)
  type mc_estimate = {
    mean : Money.amount,
    stdError : real,
    ci95Lo : real,
    ci95Hi : real,
    effectivePaths : int
  }

  (* Immutable simulated multi-factor joint scenario cube over `(stepIdx, pathIdx)` with exact HW1F affine bond reconstruction. *)
  type scenario_cube

  (* Default multi-factor diffusion parameters (`a = 0.05`, `sigma = 0.01`, `LognormalGbm`, degree-3 LSM basis). *)
  val defaultModelSpec : model_spec

  (* Default Monte Carlo configuration (`4096` antithetic paths, deterministic seed, quarterly/monthly grid). *)
  val defaultConfig : config

  (* `buildTimeGrid spec` constructs a sorted deduplicated simulation date grid starting at `#asOf spec`, including all `#requiredDates spec`, and subdividing long gaps by `#maxStepsPerYear spec`.

     Raises: `Money.FinanceError` if `#horizon spec < #asOf spec` or `#maxStepsPerYear spec < 1`.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val d1 = CivilDate.fromYmd {year = 2027, month = 1, day = 1} val g = buildTimeGrid {asOf = d0, horizon = d1, requiredDates = Vector.fromList [d1], maxStepsPerYear = 4} in Vector.length g >= 5 andalso Vector.sub (g, 0) = d0 end` *)
  val buildTimeGrid : {
    asOf : CivilDate.t,
    horizon : CivilDate.t,
    requiredDates : CivilDate.t vector,
    maxStepsPerYear : int
  } -> CivilDate.t vector

  (* `simulate cfg spec` generates a correlated joint `scenario_cube` covering all factors in `#dependencies spec` across `#dates spec` using counter-based `CRN` draws.

     Raises: `Money.FinanceError` if cell count exceeds `maxScenarioCells` or model parameters are invalid. *)
  val simulate : config -> {
    market : Market.t,
    dependencies : Money.market_id_set,
    dates : CivilDate.t vector
  } -> scenario_cube

  (* `cubeDates cube` returns the chronological simulation date grid of `cube`. *)
  val cubeDates : scenario_cube -> CivilDate.t vector

  (* `cubePaths cube` returns the number of simulated paths in `cube`. *)
  val cubePaths : scenario_cube -> int

  (* `hw1fBondPrice cube q` computes the exact closed-form Hull-White 1F conditional discount factor `P_c(t_k, maturity)` at `(#stepIdx q, #pathIdx q)`. *)
  val hw1fBondPrice : scenario_cube -> {
    currency : Money.currency,
    stepIdx : int,
    pathIdx : int,
    maturity : CivilDate.t
  } -> real

  (* `fxSpotAt cube q` reads the simulated FX rate `(base, quote)` at `(#stepIdx q, #pathIdx q)`. *)
  val fxSpotAt : scenario_cube -> {
    base : Money.currency,
    quote : Money.currency,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `equitySpotAt cube q` reads the simulated spot price of `#ticker q` at `(#stepIdx q, #pathIdx q)`. *)
  val equitySpotAt : scenario_cube -> {
    ticker : string,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `numeraireAt cube q` reads the simulated money-market account `M_c(t_k)` in `#currency q` at `(#stepIdx q, #pathIdx q)`. *)
  val numeraireAt : scenario_cube -> {
    currency : Money.currency,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `defaultedByAt cube q` tests whether `#entityId q` has defaulted on or before `#stepIdx q` on path `#pathIdx q`. *)
  val defaultedByAt : scenario_cube -> {
    entityId : string,
    stepIdx : int,
    pathIdx : int
  } -> bool

  (* `priceContract cfg env` prices any `Contract.t` (including path-dependent and Bermudan/American `Anytime` contracts via `LSM`) under `cfg`. *)
  val priceContract : config -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    contract : Contract.t
  } -> mc_estimate

  (* `exposurePathsContract env c` computes the conditional clean mark-to-market matrix `V[stepIdx][pathIdx]` of `c` in `#reportingCurrency env` across `#cube env` using backward `LSM` regression (zero nested MC). *)
  val exposurePathsContract : {
    cube : scenario_cube,
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    lsmDegree : int
  } -> Contract.t -> real vector vector
end
```

### 11. `PRICING` (`lib/finance/pricing_sig.sml`)

```sml
(* Fair-value pricing dispatcher combining exact closed-form / Fourier
   analytical kernels, 1D Crank-Nicolson-Rannacher-PSOR finite-difference PDE,
   and contract-lowered Monte Carlo, plus fixed-income, swap, CDS, and option
   analytics.

   Area: Finance *)
signature PRICING =
sig
  (* Maximum `(spaceNodes * timeSteps)` cell cap (`5000000`) and single-axis node cap (`50000`) for 1D PDE grids. *)
  val maxPdeGridNodes : int

  (* 1D log-spot Crank-Nicolson finite-difference PDE configuration with Rannacher half-step smoothing. *)
  type pde_config = {
    spaceNodes : int,
    timeSteps : int,
    rannacherSteps : int,
    stdDevs : real
  }

  (* Heston (1993) stochastic-volatility parameters for Fourier characteristic-function pricing. *)
  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  (* Pricing engine selection strategy. *)
  datatype method =
      Analytical                       (* Exact closed-form, multi-curve, ISDA CDS, or Levy moment-matched analytical engine. *)
    | HestonFourier of heston_params   (* Semi-analytical Heston (1993) Little-Trap Fourier quadrature over `Complex`. *)
    | Pde1d of pde_config              (* 1D Crank-Nicolson + Rannacher + PSOR finite-difference PDE solver. *)
    | MonteCarloMethod of MonteCarlo.config (* Universal `Contract.t`-lowered correlated Monte Carlo engine. *)
    | AutoMethod                       (* Dispatches `Analytical` for closed-form vanilla, `Pde1d` for single-asset American/barrier, and `MonteCarloMethod` for baskets/exotics. *)

  (* Fair-value pricing result in reporting currency plus native multi-currency PV breakdown. *)
  type valuation = {
    npv : Money.amount,
    nativeNpv : Money.bag,
    methodUsed : string,
    stdError : real option
  }

  (* Complete first- and second-order analytical or PDE/FD option Greeks. *)
  type option_greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    thetaPerDay : real,
    rho : real,
    foreignRho : real option,
    vanna : real,
    volga : real
  }

  (* Institutional fixed-income bond analytics. *)
  type bond_metrics = {
    cleanPricePct : real,
    dirtyPricePct : real,
    accruedInterestPct : real,
    npv : Money.amount,
    ytm : real,
    macaulayDuration : real,
    modifiedDuration : real,
    convexity : real,
    zSpreadBps : real
  }

  (* Multi-curve interest-rate swap analytics. *)
  type swap_metrics = {
    npv : Money.amount,
    parRate : real,
    annuity : real,
    fixedLegPv : real,
    floatLegPv : real
  }

  (* ISDA standard Credit Default Swap analytics. *)
  type cds_metrics = {
    npv : Money.amount,
    cleanNpv : real,
    parSpreadBps : real,
    rpv01 : real,
    protectionLegPv : real,
    premiumLegPv : real,
    accruedPremium : real
  }

  (* Default 1D PDE configuration (`200` space nodes, `100` time steps, `4` Rannacher half-steps, `6.0` stdDevs). *)
  val defaultPdeConfig : pde_config

  (* `blackScholes spec` evaluates exact Black-Scholes-Merton (1973) price and first/second-order Greeks.

     Raises: `Money.FinanceError` if `spot <= 0`, `strike <= 0`, `vol <= 0`, or `expiry < 0`.

     Example: `let val g = blackScholes {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0} in Real.abs (#price g - 10.450583572185565) < 1.0e~9 end` *)
  val blackScholes : {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> option_greeks

  (* `garmanKohlhagen spec` evaluates exact Garman-Kohlhagen (1983) FX option price and domestic/foreign Greeks. *)
  val garmanKohlhagen : {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    domRate : real,
    forRate : real,
    vol : real,
    expiry : real
  } -> option_greeks

  (* `black76 spec` evaluates the Black (1976) lognormal forward-measure option price and forward Greeks. *)
  val black76 : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    vol : real,
    expiry : real
  } -> {price : real, deltaFwd : real, gammaFwd : real, vega : real}

  (* `bachelier spec` evaluates the Bachelier (1900) normal forward-measure option price and Greeks (supporting negative rates/strikes). *)
  val bachelier : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    normalVol : real,
    expiry : real
  } -> {price : real, deltaFwd : real, gammaFwd : real, normalVega : real}

  (* `hestonEuropean params spec` evaluates a European option under Heston (1993) stochastic volatility via Little-Trap Fourier quadrature. *)
  val hestonEuropean : heston_params -> {
    optionKind : Instrument.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    expiry : real
  } -> real

  (* `impliedVolBlack spec` inverts `black76` via safeguarded Brent root-finding to recover lognormal Black implied volatility.

     Raises: `Money.FinanceError` if `#targetPrice spec` violates no-arbitrage intrinsic bounds. *)
  val impliedVolBlack : {
    optionKind : Instrument.call_put,
    forward : real,
    strike : real,
    discountFactor : real,
    expiry : real,
    targetPrice : real
  } -> real

  (* `priceContract cfg env c` prices arbitrary `Contract.t` `c` via `MonteCarlo.priceContract`. *)
  val priceContract : MonteCarlo.config -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency
  } -> Contract.t -> valuation

  (* `priceInstrument meth env inst` prices any `Instrument.t` under pricing strategy `meth`.

     Raises: `Money.FinanceError` if `meth` is incompatible with `inst` (e.g. `Pde1d` on a 5-stock basket) or market inputs are missing. *)
  val priceInstrument : method -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency
  } -> Instrument.t -> valuation

  (* `priceTrade meth env tr` prices directed `Instrument.trade` `tr` from `#perspective env` (`+1` for `ourParty`, `-1` for `counterparty`). *)
  val priceTrade : method -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    perspective : Legal.party_id
  } -> Instrument.trade -> valuation

  (* `optionGreeks meth env inst` computes first- and second-order option Greeks for `FxOption` or `EquityOption`. *)
  val optionGreeks : method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> option_greeks

  (* `bondMetrics env inst` computes clean/dirty price, accrued interest, YTM, Macaulay/Modified duration, convexity, and Z-spread for `Instrument.Bond`. *)
  val bondMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> bond_metrics

  (* `swapMetrics env inst` computes NPV, par fixed rate, annuity, and leg present values for `Instrument.InterestRateSwap`. *)
  val swapMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> swap_metrics

  (* `cdsMetrics env inst` computes NPV, clean NPV, par spread (bps), risky PV01, and protection/premium legs for `Instrument.CreditDefaultSwap`. *)
  val cdsMetrics : {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.t -> cds_metrics
end
```

### 12. `XVA` (`lib/finance/xva_sig.sml`)

```sml
(* Portfolio fair-value and linearized bilateral XVA valuation engine:
   ISDA Master Agreement netting-set resolution, CSA collateral dynamics with
   Margin Period of Risk (MPoR), exposure profiles (EPE/ENE/EffEPE/PFE),
   CVA/DVA/FCA/FBA/ColVA/MVA, and pre-deal marginal incremental XVA.

   Area: Finance *)
signature XVA =
sig
  (* Linearized XVA valuation scope controlling bilateral survival conditioning and funding terms. *)
  datatype xva_mode =
      UnilateralCva   (* Counterparty CVA only (`S_own = 1`, `DVA = FVA = ColVA = MVA = 0`). *)
    | BilateralCvaDva (* Bilateral survival-conditioned CVA and DVA (`FVA = ColVA = MVA = 0`). *)
    | FullLinearXva   (* Full linearized decomposition: CVA + DVA + FVA (`FCA + FBA`) + ColVA + MVA. *)

  (* Portfolio XVA simulation and quantile configuration. *)
  type config = {
    mode : xva_mode,
    mc : MonteCarlo.config,
    pfeQuantile1 : real,
    pfeQuantile2 : real,
    mvaInitialMarginQuantile : real,
    wrongWayCorrelation : bool
  }

  (* Term-structure exposure profile on the simulation grid for plotting and regulatory reporting. *)
  type exposure_profile = {
    dates : CivilDate.t vector,
    yearFracs : real vector,
    expectedMtM : real vector,
    epe : real vector,
    ene : real vector,
    effectiveEpe : real vector,
    pfe1 : real vector,
    pfe2 : real vector,
    expectedCollateral : real vector
  }

  (* Signed valuation adjustments in reporting currency (`adjustedValue = baseFairValue + totalXva`, with `cva <= 0`, `dva >= 0`). *)
  type xva_amounts = {
    currency : Money.currency,
    baseFairValue : real,
    cva : real,
    dva : real,
    fca : real,
    fba : real,
    fva : real,
    colva : real,
    mva : real,
    totalXva : real,
    adjustedValue : real
  }

  (* Per-netting-set XVA report comparing uncollateralized and CSA-collateralized exposure profiles. *)
  type netting_set_report = {
    nettingSet : Legal.netting_set,
    uncollateralizedProfile : exposure_profile,
    collateralizedProfile : exposure_profile,
    amounts : xva_amounts
  }

  (* Portfolio Fair Value mode summary with per-trade valuations. *)
  type portfolio_fair_value = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totalNpv : Money.amount,
    tradeNpvs : (string * Money.amount) vector
  }

  (* Complete portfolio XVA report aggregating all unnetted singletons and ISDA netting sets. *)
  type portfolio_xva_report = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totals : xva_amounts,
    unnettedEpePeak : real,
    nettedUncollateralizedEpePeak : real,
    collateralizedEpePeak : real,
    nettingBenefitRatio : real,
    nettingSets : netting_set_report vector
  }

  (* Default XVA configuration (`FullLinearXva`, `pfeQuantile1 = 0.95`, `pfeQuantile2 = 0.99`, `mvaInitialMarginQuantile = 0.99`). *)
  val defaultConfig : config

  (* `valuePortfolioFairValue meth env pf` values all trades in `pf` in Fair Value mode under `meth` (zero credit/funding adjustments).

     Example: `let val pf = {id = "EMPTY", ourParty = "US", reportingCurrency = Money.usd, trades = Vector.fromList []} val m = Market.empty (CivilDate.fromYmd {year = 2026, month = 1, day = 1}) val fv = valuePortfolioFairValue Pricing.Analytical {market = m, fixings = Market.emptyFixings} pf in Real.abs (#amount (#totalNpv fv)) < 1.0e~15 end` *)
  val valuePortfolioFairValue : Pricing.method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> portfolio_fair_value

  (* `valuePortfolioXva cfg env pf` resolves `Legal.resolveNettingSets` as of `Market.asOf (#market env)`, simulates joint correlated scenarios, evaluates pathwise trade MtMs without nested MC, models CSA `MPoR` collateral, and computes portfolio XVA. *)
  val valuePortfolioXva : config -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book
  } -> Instrument.portfolio -> portfolio_xva_report

  (* `incrementalXva cfg env` computes both standalone XVA and pre-deal marginal XVA (`XVA(pf + trade) - XVA(pf)`) of `#candidateTrade env` on common random numbers. *)
  val incrementalXva : config -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book,
    existingPortfolio : Instrument.portfolio,
    candidateTrade : Instrument.trade
  } -> {standaloneXva : xva_amounts, marginalXva : xva_amounts}
end
```

### 13. `RISK` (`lib/finance/risk_sig.sml`)

```sml
(* Dependency-filtered incremental bump-and-reprice sensitivity engine with
   valuation caching, CRN variance reduction, ISDA SIMM CRIF / Basel III FRTB
   SBA-ready risk records, Fair Value and XVA Greeks, and desk risk ladders.

   Area: Finance *)
signature RISK =
sig
  (* Finite-difference numerical differentiation stencil. *)
  datatype diff_scheme =
      ForwardDiff (* One-sided `(V(x + h) - V(x)) / scale` (half the bump count). *)
    | CentralDiff (* Symmetric `(V(x + h) - V(x - h)) / (2 * scale)` (second-order accurate, also yields Gamma/Curvature). *)

  (* Standardized sensitivity measure tag aligned with ISDA SIMM CRIF and FRTB SBA. *)
  datatype measure_kind =
      BaseValue        (* Unbumped base present value or XVA. *)
    | DeltaMeasure     (* First-order linear sensitivity (`DV01`, `CS01`, FX/Equity Delta). *)
    | GammaMeasure     (* Second-order local convexity / Gamma sensitivity. *)
    | VegaMeasure      (* First-order implied volatility sensitivity (per +1% vol shift). *)
    | CurvatureMeasure (* FRTB-style nonlinear curvature risk charge component. *)
    | ThetaMeasure     (* Time-decay sensitivity over `#thetaDays` calendar/business days. *)

  (* Standard bump sizes and differencing stencil configuration. *)
  type bump_config = {
    scheme : diff_scheme,
    rateBumpBps : real,
    creditBumpBps : real,
    fxSpotPct : real,
    equitySpotPct : real,
    volShiftAbs : real,
    correlationShift : real,
    thetaDays : int
  }

  (* Structured additive sensitivity record ready for downstream VaR, ISDA SIMM CRIF, and FRTB SBA aggregation. *)
  type sensitivity = {
    tradeId : string option,
    nettingSetId : string option,
    riskClass : Money.risk_class,
    factor : Money.risk_factor_key,
    bucket : string,
    tenor : string option,
    qualifier : string option,
    measure : measure_kind,
    currency : Money.currency,
    value : real
  }

  (* Mutable incremental pricing cache keyed by `(tradeId, dependencySha256Fingerprints)` skipping unaffected trades and curves on bumps. *)
  type valuation_cache

  (* Maximum distinct risk factors permitted in one automatic bump sweep (`4096`). *)
  val maxBumpFactors : int

  (* Default desk bump configuration (`CentralDiff`, 1 bp rate/credit, 1% FX/equity, 1% vol, 1% corr, 1-day Theta). *)
  val defaultBumpConfig : bump_config

  (* `newCache ()` creates an empty incremental `valuation_cache`.

     Example: `#tradeHits (cacheStats (newCache ())) = 0` *)
  val newCache : unit -> valuation_cache

  (* `clearCache cache` evicts all cached valuations and resets hit/miss counters. *)
  val clearCache : valuation_cache -> unit

  (* `cacheStats cache` returns cumulative incremental cache telemetry `(tradeHits, tradeMisses, curveRebuildsSaved)`. *)
  val cacheStats : valuation_cache -> {
    tradeHits : int,
    tradeMisses : int,
    curveRebuildsSaved : int
  }

  (* `pricePortfolioCached cache meth env pf` values `pf` reusing cached trade PVs whenever a trade's `Instrument.dependencies` fingerprints are unchanged. *)
  val pricePortfolioCached : valuation_cache -> Pricing.method -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> Xva.portfolio_fair_value

  (* `fairValueSensitivities opts env pf` computes dependency-filtered bump-and-reprice Fair Value sensitivities for `#factors opts` (or all `Market.riskFactors` relevant to `pf` when `NONE`). *)
  val fairValueSensitivities : {
    cache : valuation_cache option,
    method : Pricing.method,
    bumps : bump_config,
    factors : Money.risk_factor_key list option
  } -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> sensitivity vector

  (* `xvaSensitivities opts env pf` computes Fair Value, CVA, and Total XVA sensitivities across `#factors opts` on shared `CRN` streams, re-simulating ONLY netting sets whose trade + legal dependencies are dirtied by each bump. *)
  val xvaSensitivities : {
    cache : valuation_cache option,
    xvaConfig : Xva.config,
    bumps : bump_config,
    factors : Money.risk_factor_key list option
  } -> {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book
  } -> Instrument.portfolio -> {
    fairValueRisks : sensitivity vector,
    cvaRisks : sensitivity vector,
    totalXvaRisks : sensitivity vector
  }

  (* `pv01 opts env pf` computes parallel +1 bp Present Value of a Basis Point on `#curveId opts`. *)
  val pv01 : {
    cache : valuation_cache option,
    method : Pricing.method,
    curveId : string
  } -> {
    market : Market.t,
    fixings : Market.fixings
  } -> Instrument.portfolio -> Money.amount

  (* `dv01Ladder (risks, curveId)` extracts sorted `(tenorLabel, dv01Value)` pillars for `curveId` from `risks`. *)
  val dv01Ladder : sensitivity vector * string -> (string * real) vector

  (* `cs01Ladder (risks, entityId)` extracts sorted `(tenorLabel, cs01Value)` credit pillars for `entityId` from `risks`. *)
  val cs01Ladder : sensitivity vector * string -> (string * real) vector

  (* `fxDeltaTable risks` aggregates net FX spot delta per currency pair from `risks`. *)
  val fxDeltaTable : sensitivity vector -> {pair : string, delta : real} vector

  (* `eqGreeksTable risks` aggregates net equity Delta, Gamma, and Vega per ticker from `risks`. *)
  val eqGreeksTable : sensitivity vector -> {ticker : string, delta : real, gamma : real, vega : real} vector

  (* `vegaMatrix (risks, surfaceId)` pivots surface Vega sensitivities for `surfaceId` into an expiry-by-strike `LinAlg.mat`. *)
  val vegaMatrix : sensitivity vector * string -> {
    expiries : string vector,
    strikes : string vector,
    values : LinAlg.mat
  }
end
```

---

## Security, Numerical Stability & 16 MiB Bounded-Memory Invariants

Every public entry point of `lib/finance` validates inputs eagerly and raises
`Money.FinanceError` (never crashing with `Overflow`, `Div`, `Subscript`,
silent `NaN` propagation, or heap exhaustion). Six adversarial bomb classes are
enforced by `tests/lib/finance/security.sml` and proven under a hard 16 MiB
fixed heap (`bin/runevm --heap-size 16777216 --heap-limit 16777216`) in
`tests/runner/finance-bomb-bound.sml` (`finance/@bomb-bound`):

1. **Contract AST Depth, Node-Count & Exercise-Grid Bombs:** Deeply nested
   `Give`/`Scale`/`And` trees (`depth > 512`), DAG-expanded contract bombs
   (`nodeCount > 100000`), `Anytime` arrays exceeding `2500` dates, and
   `NaN`/`Inf` constants are rejected up front by `Contract.validate`.
2. **Monte Carlo Cell-Budget & Streaming Bombs:** `MonteCarlo.simulate` and
   `priceContract` verify `numPaths * numSteps * numFactors <= maxScenarioCells`
   before allocation (rejecting `numPaths = 100000000` or `maxStepsPerYear = 50000`
   in $O(1)$ without allocating), and `priceContract` uses online Welford
   streaming accumulators for European/pathwise contracts that do not require
   `LSM` backward storage.
3. **1D PDE Grid & Degenerate-Domain Bombs:** `Pricing.Pde1d` enforces
   `spaceNodes <= maxPdeGridNodes`, `spaceNodes * timeSteps <= 5000000`,
   strictly positive `spot`, `strike`, `vol`, and bounded barrier geometry;
   degenerate zero-expiry or extreme-moneyness inputs return exact intrinsic
   values without division by zero.
4. **Arbitrage, Non-Convergent Bootstrap & Non-PSD Correlation Bombs:**
   Negative discount factors, crossed FRA/deposit rates, negative implied
   hazard rates, SVI butterfly violations (`b < 0`, `|rho| >= 1`), non-symmetric
   or out-of-range $|\rho_{ij}| > 1$ correlation matrices, and unbracketed
   YTM / implied-vol targets are cleanly detected and rejected (with bounded
   Brent/Higham iteration limits).
5. **Currency-Mismatch, Missing-Fixing & Cyclic-Dependency Bombs:** Adding
   `USD` + `EUR` without conversion, omitting a required historical fixing on a
   seasoned floating swap leg, registering cyclic curve recipes
   (`CurveA -> CurveB -> CurveA`), or supplying inconsistent FX cross pairs
   raises `Money.FinanceError` immediately.
6. **Portfolio, Legal-Agreement & Bump-Matrix Expansion Bombs:** Duplicate
   trade/agreement IDs, negative CSA thresholds/MTAs/MPoR, portfolios exceeding
   `maxPortfolioTrades`, and bump sweeps exceeding `maxBumpFactors` are
   rejected cleanly before simulation begins.

---

## Testing, Live Differential Oracles (`financeconf`) & Standalone Examples

### Unit, Property, Security & Benchmark Suites (`tests/lib/finance/`)

- `tests/lib/finance/money_curves.sml`: ISO 4217 money safety, `Money.bag`,
  multi-curve OIS/IBOR/FX-basis bootstrap par repricing (`< 1e-12`), covered
  interest parity, and ISDA CDS hazard stripping.
- `tests/lib/finance/vol_market.sml`: `SVI` and `SABR` (Black & Bachelier)
  calibration, FX 25D/10D delta-smile inversion, Dupire local vol,
  `checkArbitrage`, `Market.fixings`, Higham nearest correlation matrix +
  Cholesky `L * L^T = Sigma`, `Sha256` fingerprints, selective `applyBump`, and
  `SyntheticMarket` reproducibility.
- `tests/lib/finance/legal_contracts.sml`: `Legal.resolveNettingSets` as-of
  filtering (1992/2002 ISDA MA, active/terminated CSA amendments, unnetted
  singletons), `Contract` simplification, static `dependencies`, and
  Bahr–Berthold–Elsman `advance` residual tests.
- `tests/lib/finance/pricing_engines.sml`: All 11 canonical instruments +
  `CustomContract`, analytical BSM/GK/Black-76/Bachelier/Heston/Levy kernels,
  bond metrics (clean/dirty/accrued/YTM/duration/convexity/Z-spread), multi-curve
  IRS, Swaption/CapFloor, ISDA CDS, and 1D Crank-Nicolson-Rannacher-PSOR PDE
  (European, Barrier, American, discrete dividends).
- `tests/lib/finance/mc_xva_risk.sml`: `HW1F` exact initial curve fit &
  conditional bond reconstruction, `CRN` invariance, `LSM` American put,
  universal `Instrument.toContract` MC-vs-Analytical parity, netting-set
  convexity ($\text{EPE}_{\text{netted}} \le \sum_i \text{EPE}_i$), CSA `MPoR`
  collateral impact, `UnilateralCva`/`BilateralCvaDva`/`FullLinearXva`,
  pre-deal `incrementalXva`, `Risk.valuation_cache` hit rates, and CRIF risk
  ladders.
- `tests/lib/finance/props.sml`: Seeded SplitMix64 randomized property laws
  (put-call parity, FX spot-forward parity, discount factor monotonicity,
  Cholesky reconstruction error `< 1e-12`, trade antisymmetry
  `PV(us) + PV(cpty) = 0`, netting subadditivity, zero-bump sensitivity = 0).
- `tests/lib/finance/security.sml`: All 6 adversarial DoS & numerical bomb
  classes verified under `--heap-limit 16777216`.
- `tests/lib/finance/bench.sml`: Smoke mode (fast `test-lib` check) +
  `--bench` `-O2 --count` timing table measuring multi-curve bootstrap,
  SVI/SABR calibration, BSM/Heston/PDE pricing, 10k-path correlated HW1F+FX+Eq
  MC simulation, 50-trade portfolio XVA, and uncached vs. dependency-filtered
  `Risk.valuation_cache` incremental bump-and-reprice speedup.

### External Conformance Runner (`bin/rune-external financeconf`)

`tests/runner/financeconf.sml` (wired into
[external-main.sml](../../../tests/runner/external-main.sml) and
[Makefile](../../../Makefile), supporting `--oracle-check`, `--no-oracle`,
`--filter SUBSTR`, and `-v`) validates live numerical parity against installed
Python 3 **`SciPy 1.11.4`**, **`NumPy 1.26.4`**, 50-digit **`mpmath 1.2.1`**,
and symbolic **`SymPy 1.12`**:
1. Multi-curve OIS/IBOR/FX-basis bootstrapper repricing error `< 1e-12` vs.
   `SciPy` `brentq` reference.
2. Black-Scholes-Merton, Garman-Kohlhagen, Black-76, Bachelier, and Hagan SABR
   prices & all first/second-order Greeks vs. 50-digit `mpmath` & symbolic
   `SymPy` derivatives (`< 1e-11`).
3. Heston (1993) Fourier pricer vs. 50-digit `mpmath.quad` integral (`< 1e-8`)
   and Andersen `QE` Monte Carlo convergence.
4. 1D Crank-Nicolson-Rannacher-PSOR PDE vs. analytical Reiner-Rubinstein
   barriers and high-resolution `SciPy` binomial/PDE American put references
   (`< 5e-4`).
5. Bond clean/dirty/YTM/duration/convexity/Z-spread & ISDA CDS par-spread
   stripping vs. `SciPy`/`mpmath` reference (`< 1e-10`).
6. Universal `Instrument.toContract` Monte Carlo equivalence across all 11
   canonical instruments (`|MC - Ref| < 2.5 * SE`).
7. Analytical Gaussian XVA benchmark: uncollateralized & `MPoR`-collateralized
   IRS and FX forward `EPE(t)` & `CVA` vs. closed-form Hull-White swaption-strip
   and Bachelier analytical integrals computed in `mpmath`.

### Three Standalone Rune-Only Examples (`examples/finance/`, `gate = RuneOnly`)

All three examples support default self-cleaning temporary-directory execution,
`--out DIR` / `--out=DIR`, and `-h` / `--help`, compose `lib/finance` directly
with `lib/plot` and `PlotCalendar` (validating every exported SVG 2 with
`SvgValidate` and `%PDF-2.0` with `PdfValidate` at 0 diagnostics), and are
registered in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml)
under `gate = RuneOnly`:

1. **`examples/finance/curves_surfaces_and_calibration.{build,sml}`:**
   Multi-curve `USD` (`SOFR` + `Term/IBOR`) & `EUR` (`ESTR` + `EURIBOR 6M`) +
   FX-basis bootstrap, rating-tiered CDS survival strip, SVI/SABR smile
   calibration, and a 4-panel `lib/plot` figure (`PNG`, `SVG 2`, `PDF 2.0`).
2. **`examples/finance/contracts_mc_and_pde.{build,sml}`:**
   All 11 canonical instruments + a bespoke autocallable/range-accrual
   `Contract.t`, Analytical vs. 1D PDE vs. `Contract` MC convergence, bump
   Greeks (`Delta`, `Gamma`, `Vega`, `DV01`, `CS01`, `Cega`), and a 3-panel
   `lib/plot` figure (`PNG`, `SVG 2`, `PDF 2.0`).
3. **`examples/finance/portfolio_xva_and_risk.{build,sml}`:**
   Multi-counterparty portfolio governed by a 2002 ISDA MA + zero-threshold
   10-business-day `MPoR` CSA, a 1992 ISDA MA + asymmetric threshold CSA, and
   an unnetted counterparty without an ISDA MA; joint HW1F+FX+Eq+Credit XVA,
   marginal `incrementalXva`, dependency-filtered incremental CRIF risk ladders
   reporting exact cache hit ratio, and a 3-panel `lib/plot` + `PlotCalendar`
   figure (`PNG`, `SVG 2`, `PDF 2.0`).

---

## Milestone Specifications (M0-M15)

### M0: This roadmap (`docs/plans/lib/finance.md`) — `done 2026-12-08`

- **Deliverables:** Complete architectural specification (`D1`–`D11`),
  mathematical and numerical formulations, all 13 compiler-verified verbatim
  7-bit ASCII SML '97 public signatures, security/DoS invariants, `financeconf`
  and `examples/finance/` specifications, and 16-milestone DAG (`M0`–`M15`) in
  [finance.md](finance.md).
- **Acceptance:** All 13 extracted signatures pass `bin/rune --typecheck-only`
  and `bin/runedoc --lint`, static link/ASCII/KaTeX audit passes, and
  `bin/rune-test run --tier docs-consistency` passes `11/11`.

### M1: `Money` & `lib/finance` Foundation — `done 2026-12-08`

- **Deliverables:** `lib/finance/library.build` (`requires unicode random digest
  math calendar end`, `annotate "demand"`), `lib/finance/README.md`
  (`Area: Finance`), all 13 verbatim `lib/finance/*_sig.sml` headers,
  `lib/finance/money.sml`, and `tests/lib/finance/money_curves.sml` (Part 1).
- **Acceptance:** Currency-mismatch rejection, `Money.bag` algebra,
  `market_id_set` set laws, SIMM/FRTB `riskClassOf` mapping, `runedoc --lint`,
  and `Money` doc examples pass.

### M2: Multi-Curve `YieldCurve` & ISDA `CreditCurve` — `done 2026-12-08`

- **Deliverables:** `lib/finance/yield_curve.sml`,
  `lib/finance/credit_curve.sml`, completing
  `tests/lib/finance/money_curves.sml`.
- **Acceptance:** Sequential OIS discount, dual-curve IBOR projection, and
  FX-implied cross-currency basis bootstrappers reprice all input helpers to
  `< 1e-12`; `LogLinearDiscount`, `MonotonePchipZero`, and `LogCubicDiscount`
  pass positivity/monotonicity checks; `CreditCurve.bootstrapCds` reprices all
  par CDS spreads to `< 1e-10` bps.

### M3: Arbitrage-Aware `VolSurface` (`SVI`, `SABR`, FX Delta & Dupire) — `done 2026-12-08`

- **Deliverables:** `lib/finance/vol_surface.sml` and
  `tests/lib/finance/vol_market.sml` (Part 1).
- **Acceptance:** Gatheral SVI and Hagan SABR (Black & Bachelier normal) slice
  evaluation & calibration match `mpmath` reference (`< 1e-11` eval, `< 5e-4`
  RMSE calibration); FX 25D/10D Delta smile inversion round-trips deltas to
  `< 1e-9`; `checkArbitrage` detects planted calendar & butterfly arbitrage;
  Dupire local vol matches finite-difference Black-Scholes PDE consistency.

### M4: `Market` (`Fixings`, PSD Correlations, Fingerprints, `applyBump`) & `SyntheticMarket` — `done 2026-12-08`

- **Deliverables:** `lib/finance/market.sml`,
  `lib/finance/synthetic_market.sml`, completing
  `tests/lib/finance/vol_market.sml`.
- **Acceptance:** `Market.fixings` strictly unaffected by `applyBump`; Higham
  `nearestCorrelationMatrix` produces valid symmetric unit-diagonal PSD
  matrices with `||L * L^T - Sigma||_inf < 1e-12`; `applyBump` dirties ONLY
  dependent curve/surface fingerprints; `SyntheticMarket.standardMultiCurrency`
  generates an arbitrage-free, repeatable 4-currency market & fixing history.

### M5: Point-in-Time `Legal` Agreements & Netting Resolution — `done 2026-12-08`

- **Deliverables:** `lib/finance/legal.sml` and
  `tests/lib/finance/legal_contracts.sml` (Part 1).
- **Acceptance:** `Legal.resolveNettingSets` enforces `asOf` effective and
  termination date windows, isolates trades without an active enforceable ISDA
  MA into unnetted singletons, enforces product-class eligibility, groups
  multiple CSAs cleanly beneath one ISDA MA, and extracts exact credit &
  collateral curve dependencies.

### M6: Composable `Contract` Combinator Language — `done 2026-12-08`

- **Deliverables:** `lib/finance/contract.sml`, completing
  `tests/lib/finance/legal_contracts.sml`.
- **Acceptance:** `validate` enforces `maxContractDepth`, `maxContractNodes`,
  and `maxExerciseDates`; `simplify` preserves valuation semantics; static
  `dependencies` covers every referenced market object; `advance` accurately
  settles interim cashflows and simplifies residual contracts across multi-date
  paths.

### M7: `Instrument`, `Trade`, `Portfolio` & Lossless `toContract` — `done 2026-12-08`

- **Deliverables:** `lib/finance/instrument.sml` and unit tests covering all 11
  canonical instruments + `CustomContract`, `dependencies`, `toContract`,
  `validatePortfolio`, and `toLegalRefs`.
- **Acceptance:** Every canonical instrument lowers cleanly via `toContract`
  with identical `dependencies` superset and respects historical `fixings` on
  seasoned resets; `validatePortfolio` rejects duplicate trade IDs and
  mismatched perspectives.

### M8: Analytical & 1D Crank-Nicolson-Rannacher-PSOR PDE `Pricing` — `done 2026-12-08`

- **Deliverables:** `lib/finance/pricing.sml` (Analytical, `HestonFourier`,
  `Pde1d`, plus `optionGreeks`, `bondMetrics`, `swapMetrics`, `cdsMetrics`) and
  `tests/lib/finance/pricing_engines.sml`.
- **Acceptance:** Closed-form BSM, Garman-Kohlhagen, Black-76, Bachelier, and
  analytical Greeks match `mpmath`/`SymPy` (`< 1e-11`); Heston Fourier matches
  50-digit `mpmath.quad` (`< 1e-8`); 1D Crank-Nicolson-Rannacher-PSOR PDE
  matches Reiner-Rubinstein barriers & high-resolution American put references;
  bond YTM/Z-spread round-trip dirty prices to `< 1e-11`; multi-curve IRS &
  ISDA CDS repricing exact.

### M9: Multi-Factor Correlated `MonteCarlo` Engine (`HW1F`, `CRN`, `LSM`) — `done 2026-12-08`

- **Deliverables:** `lib/finance/monte_carlo.sml`, completing
  `Pricing.MonteCarloMethod` & `Pricing.AutoMethod`, and
  `tests/lib/finance/mc_xva_risk.sml` (Part 1).
- **Acceptance:** `HW1F` simulated discount bonds reprice initial
  `YieldCurve.t` to `< 1e-3` MC SE and satisfy exact affine reconstruction
  $P(t_k, T; r_c(t_k))$; Andersen `QE` Heston converges to `HestonFourier`;
  `LSM` American put matches 1D PDE within `< 2.5 * SE`; `toContract` MC
  converges to `Analytical` across all 11 canonical instruments; `CRN` draws
  are invariant to portfolio reordering.

### M10: Portfolio Fair Value & Linearized Bilateral `Xva` — `done 2026-12-08`

- **Deliverables:** `lib/finance/xva.sml`, extending
  `tests/lib/finance/mc_xva_risk.sml`.
- **Acceptance:** Verifies netting subadditivity
  ($\text{EPE}_{\text{netted}} \le \sum_i \text{EPE}_i$), CSA collateral
  reduction with realistic non-zero `MPoR` gap exposure on zero-threshold CSAs,
  sign invariants (`cva <= 0`, `dva >= 0`, `fca <= 0`, `fba >= 0`),
  uncollateralized & `MPoR` IRS/Forward EPE convergence against analytical
  Gaussian benchmarks, and hedging netting benefit in pre-deal
  `incrementalXva`.

### M11: Incremental Dependency-Filtered `Risk` Engine & CRIF Ladders — `done 2026-12-08`

- **Deliverables:** `lib/finance/risk.sml`, completing
  `tests/lib/finance/mc_xva_risk.sml` and `tests/lib/finance/props.sml`.
- **Acceptance:** `Risk.valuation_cache` skips repricing all unaffected trades
  and netting sets when bumping a single currency's curve pillar (verified via
  `cacheStats` hit counts); finite-difference Fair Value Greeks agree with
  analytical BSM/GK/swap/CDS sensitivities; XVA sensitivities compute `CVA
  CS01` and `CVA IR DV01` smoothly under `CRN`; CRIF `sensitivity` records
  populate valid `riskClass`/`bucket`/`tenor`/`measure` fields.

### M12: External Differential Conformance Runner (`bin/rune-external financeconf`) — `done 2026-12-08`

- **Deliverables:** `tests/runner/financeconf.sml`, wired into
  [external-main.sml](../../../tests/runner/external-main.sml) and
  [Makefile](../../../Makefile), plus `tests/lib/finance/security.sml`.
- **Acceptance:** `bin/rune-external financeconf` exits 0 with 0 failures and
  0 skips on host live `SciPy`/`NumPy`/`mpmath`/`SymPy` oracles, plus clean
  `--no-oracle` offline self-check mode.

### M13: Three Standalone Rune-Only Examples (`examples/finance/`) — `done 2026-12-08`

- **Deliverables:** `examples/finance/curves_surfaces_and_calibration.{build,sml}`,
  `examples/finance/contracts_mc_and_pde.{build,sml}`, and
  `examples/finance/portfolio_xva_and_risk.{build,sml}` (all supporting default
  temp cleanup, `--out DIR` / `--out=DIR`, `--help`, and exporting valid PNG,
  SVG 2, and `%PDF-2.0` figures via `lib/plot` + `PlotCalendar`), registered
  under `gate = RuneOnly` in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml).
- **Acceptance:** All three compile with 0 warnings on `bin/rune`, exit 0 on
  `bin/runevm` in default and `--out DIR` modes, pass `ExampleProjects.audit ()`
  and `bin/rune-test run 'lib/examples/finance/*'`.

### M14: Benchmarks & 16 MiB Fixed-Heap Bomb Proof — `done 2026-12-08`

- **Deliverables:** `tests/lib/finance/bench.sml` (`-O2 --count` benchmarks
  including uncached vs. `Risk.valuation_cache` incremental bump speedup) and
  `tests/runner/finance-bomb-bound.sml` wired into
  [tools.sml](../../../tests/runner/tools.sml) as `finance/@bomb-bound`.
- **Acceptance:** `bench.sml` smoke passes in `test-lib`, full `-O2 --count`
  metrics recorded in `## Outcome`, and `finance-bomb-bound.sml` rejects all 6
  bomb classes cleanly inside `--heap-size 16777216 --heap-limit 16777216`.

### M15: Full `runedoc` Pages, Install Verification & Final Sign-Off — `done 2026-12-08`

- **Deliverables:** Generated `docs/lib/finance/`, refreshed `docs/lib/README.md`
  (`## Finance`), `lib/finance` wired into `REPL_LIBS` / `docs_lib` /
  `DOCS_OVERVIEW` in [Makefile](../../../Makefile) and `replLibs` /
  `exampleLibraries` in [tools.sml](../../../tests/runner/tools.sml), Rune-only
  note updated in [AGENTS.md](../../../AGENTS.md), and `## Outcome` recorded in
  [finance.md](finance.md).
- **Acceptance:** `make docs`, `make check-docs-generated`,
  `bin/rune-test run --tier docs-consistency` (`11/11`),
  `bin/rune-test run --tier test-lib` (100% PASS incl. `finance/@bomb-bound`,
  `finance/@check`, `finance/@examples`, and all 3 `RuneOnly` examples),
  `bin/rune-external financeconf` (`0` fail, `0` skipped),
  `bin/rune-test run 'cross/@examples'`,
  `bin/rune-test run 'scenarios/install/rbc'`, and `0` non-ASCII bytes across
  all created/modified `.sml`/`.build`/`README.md` files.

---

## References

### Primary Specifications

- **ISO 4217**, *Codes for the representation of currencies*
- **ISDA 1992 / 2002 Master Agreement** & **2016 Credit Support Annex (CSA)** for Variation Margin / Initial Margin
- **ISDA 2006 / 2021 Interest Rate Derivatives Definitions** & **ISDA Standard CDS Model (2009)**
- **ISDA SIMM** (*Standard Initial Margin Model*) & **CRIF** (*Common Risk Interchange Format*)
- **BCBS (2019)**, *Minimum capital requirements for market risk (Basel III FRTB)*

### Foundational Books & Papers

- **S. Peyton Jones, J.-M. Eber & J. Seward (2000)**, *Composing Contracts: An Adventure in Financial Engineering*, ICFP 2000.
- **P. Bahr, J. Berthold & M. Elsman (2015)**, *Certified Symbolic Management of Financial Multi-Party Contracts*, ICFP 2015.
- **L. B. G. Andersen & V. V. Piterbarg (2010)**, *Interest Rate Modeling* (Vols. I–III, Atlantic Financial Press).
- **M. Henrard (2014)**, *Interest Rate Modelling in the Multi-Curve Framework* (Palgrave Macmillan).
- **J. Hull & A. White (1990)**, *Pricing Interest-Rate-Derivative Securities*, Review of Financial Studies 3(4), 573–592.
- **F. Black & M. Scholes (1973)**; **M. Garman & S. Kohlhagen (1983)**; **F. Black (1976)**; **L. Bachelier (1900)**.
- **S. L. Heston (1993)**, *A Closed-Form Solution for Options with Stochastic Volatility with Applications to Bond and Currency Options*, RFS 6(2), 327–343; **L. Andersen (2008)**, *Simple and Efficient Simulation of the Heston Stochastic Volatility Model*, Journal of Computational Finance 11(3), 1–42.
- **P. S. Hagan, D. Kumar, A. S. Lesniewski & D. E. Woodward (2002)**, *Managing Smile Risk*, Wilmott Magazine, 84–108.
- **J. Gatheral & A. Jacquier (2014)**, *Arbitrage-Free SVI Volatility Surfaces*, Quantitative Finance 14(1), 59–71; **B. Dupire (1994)**, *Pricing with a Smile*, Risk 7(1).
- **R. Rannacher (1984)**, *Finite Element Solution of Diffusion Problems with Irregular Data*, Numerische Mathematik 43, 309–327.
- **F. A. Longstaff & E. S. Schwartz (2001)**, *Valuing American Options by Simulation: A Simple Least-Squares Approach*, RFS 14(1), 113–147.
- **E. Levy (1992)**, *Pricing European Average Rate Currency Options*, Journal of International Money and Finance 11(5), 474–491.
- **N. J. Higham (2002)**, *Computing the Nearest Correlation Matrix — A Problem from Finance*, IMA Journal of Numerical Analysis 22(3), 329–343.
- **J. Gregory (2020)**, *The xVA Challenge: Counterparty Risk, Funding, Collateral, Capital and Initial Margin* (4th ed., Wiley); **A. Green (2015)**, *XVA: Credit, Funding and Capital Valuation Adjustments* (Wiley); **C. Burgard & M. Kjaer (2011)**, *Partial Differential Equation Representations of Derivatives with Bilateral Counterparty Risk and Funding Costs*, Journal of Credit Risk 7(3).

### Reference Implementations & Host Oracles

- **Python 3** with **`SciPy 1.11.4`**, **`NumPy 1.26.4`**, **`mpmath 1.2.1`**, and **`SymPy 1.12`**; industry reference designs from **QuantLib**, **Open Source Risk Engine (`ORE`)**, and **OpenGamma Strata**.

### Related Rune Documents

- [calendar.md](calendar.md) (`lib/calendar`: `CivilDate`, `DateRange`, `BusinessCalendar` tenors/schedules/exact ISDA day counts, `CalendarSeries` & `PlotCalendar`)
- [plot.md](plot.md) (`lib/geom3d`, `lib/math`, `lib/font`, `lib/draw`, `lib/plot`, Rune-only `D9`)
- [pdf.md](pdf.md), [image.md](image.md), [svg.md](svg.md), [xml.md](xml.md), [xml-part2.md](xml-part2.md)
- [haskell98.md](../language/haskell98.md) (`D42` Rune-only library precedent)

---

## Outcome

All sixteen milestones (`M0`-`M15`) completed on 2026-12-08 in the
`xml_roadmap_documentation` worktree with strict scope isolation (`lib/unicode`,
`lib/random`, `lib/digest`, `lib/math`, `lib/calendar`, `lib/plot`, compiler
plans `*.plan` / `build/*`, and [libhosts.sml](../../../tests/runner/libhosts.sml)
left completely untouched).

### What Shipped

- **Zero-graphics, Rune-only `lib/finance` (`Area: Finance`, 13 public signatures & 13 structures, 26 `.sml` files + `library.build` + `README.md`):**
  `Money`, `YieldCurve`, `CreditCurve`, `VolSurface`, `Market`, `SyntheticMarket`,
  `Legal`, `Contract`, `Instrument`, `MonteCarlo`, `Pricing`, `Xva`, and `Risk`
  (`0` `_prim`, `0` non-ASCII bytes, `RUNE_LINT=2 --basis-check` OK,
  `runedoc --lint` 0 diagnostics, `13/13` signature doc examples passing, `60`
  generated documentation files in [docs/lib/finance/](../../lib/finance/README.md),
  and `## Finance` added to [docs/lib/README.md](../../lib/README.md)).
- **Unit, Property, Security & Benchmark Suites (`tests/lib/finance/`, 10 files):**
  `money_curves.sml` (`6/6`), `vol_surface_test.sml` (`8/8`), `vol_market.sml`
  (`9/9`, 131 assertions), `legal_contracts.sml` (`6/6`), `instruments.sml`
  (`6/6`), `pricing_engines.sml` (`6/6`), `monte_carlo_test.sml` (`11/11`),
  `mc_xva_risk.sml` (`10/10`), `props.sml` (`7/7`), `security.sml` (`6/6`), and
  `bench.sml` (`7/7` smoke + `-O2 --count --bench`).
- **Live Differential Conformance Runner ([financeconf.sml](../../../tests/runner/financeconf.sml), wired into `bin/rune-external financeconf`):**
  Verified `12/12 PASS` (`0 fail, 0 skipped`) under `--oracle-check` against live
  host `SciPy 1.11.4`, `NumPy 1.26.4`, `mpmath 1.2.1`, and `SymPy 1.12`, plus
  `2 pass, 0 fail, 10 skipped` under `--no-oracle`:
  - `yield-curve-scipy-pchip-cubic`: `max_err = 6.66e-16` (63 checks)
  - `yield-curve-bootstrap-scipy-brentq`: `max_df_err = 3.33e-15`, `max_reprice = 3.33e-15`
  - `credit-curve-isda-cds-scipy-quad`: `haz_err = 3.47e-16`, `met_rel = 5.94e-14`
  - `vol-surface-svi-sabr-mpmath`: `max_err = 3.37e-14` (31 checks) + `checkArbitrage`
  - `higham-correlation-numpy-scipy`: `chol_inf = 0.00e+00`, `frob = 3.02e-13`, `min_eig = 1.00e-13`
  - `bsm-gk-bachelier-sympy-mpmath`: `max_err = 3.30e-15` (54 checks)
  - `heston-little-trap-mpmath`: `max_err = 2.51e-14` (7 regimes incl. 15Y)
  - `pde1d-american-barrier-scipy`: `max_err = 3.78e-04` (2000-step CRR + Reiner-Rubinstein barriers)
  - `bond-swap-analytics-scipy`: `max_rel = 5.74e-14`
  - `to-contract-mc-equivalence`: `toContract` + `MonteCarlo` matches `Analytical` within `3*SE` across 7 instruments + `HestonQe` vs. `HestonFourier` (`diff = 0.0685`, `3*SE = 0.3379`)
  - `xva-analytical-gaussian-and-csa`: `cash_rel = 8.05e-14`, `fx_rel = 9.40e-04`, `nettingBenefit = 0.889`
  - `risk-crif-cache-consistency`: cached==uncached (`< 1e-12`), DV01/CS01 ladder parity, selective netting-set skip (`curveRebuildsSaved = 1`)
- **Three Standalone `RuneOnly` Plot-Integrated Examples (`examples/finance/`):**
  `curves_surfaces_and_calibration`, `contracts_mc_and_pde`, and
  `portfolio_xva_and_risk` registered under `gate = RuneOnly` in
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml). Each supports
  default self-cleaning temp-directory runs, `--out DIR` / `--out=DIR`, and
  `-h` / `--help`, exports validated PNG + SVG 2 (`SvgValidate`, 0 diagnostics)
  + PDF 2.0 (`PdfValidate`, `%PDF-2.0`, 0 diagnostics) via `lib/plot` and
  `PlotCalendar`, and was visually inspected across all 12 figure panels.
- **16 MiB Fixed-Heap Bomb-Resistance Proof ([finance-bomb-bound.sml](../../../tests/runner/finance-bomb-bound.sml) -> `finance/@bomb-bound`):**
  `PASS finance-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit`
  (`0.15s` under `--heap-size 16777216 --heap-limit 16777216`).

### Benchmarks (`-O2 --count`, `tests/lib/finance/bench.sml --bench`)

`runevm: count: 6856225641 instructions, 1012674888 bytes, 38332081 objects`

| Workload | Scope | Time (ms) | Throughput | Details |
|---|---|---:|---:|---|
| OIS Bootstrap (`PCHIP`) | 10 x 12 pillars | 701.9 | 14.2 crv/s | 70.19 ms/curve, 10Y DF=0.5941 |
| IBOR Projection Bootstrap | 5 x 12 pillars | 2417.9 | 2.1 crv/s | 483.59 ms/curve, 10Y DF=0.5853 |
| ISDA CDS Bootstrap | 40 x 5 tenors | 232.5 | 172.1 crv/s | 5.81 ms/curve, 5Y S=0.8884 |
| SVI Slice Calibration (11 strikes) | 15 slices | 250.6 | 59.9 slc/s | 16.71 ms/slice, RMSE=0.000000 |
| SABR Slice Calibration (9 strikes) | 25 slices | 36.7 | 680.7 slc/s | 1.47 ms/slice, RMSE=0.000000 |
| Black-Scholes (price + 8 Greeks) | 20,000 options | 90.8 | 220.2 k opt/s | 100% finite |
| Garman-Kohlhagen (FX Greeks) | 20,000 options | 94.1 | 212.5 k opt/s | 100% finite |
| Bachelier (Normal Rates) | 20,000 options | 70.7 | 282.8 k opt/s | neg+pos strikes |
| Heston Fourier (Little-Trap) | 200 options | 871.8 | 229.4 opt/s | 4.36 ms/opt |
| 1D CN-Rannacher-PSOR American Put | 5 x (200x100) | 1168.1 | 85.6 k cell/s | 233.61 ms/solve |
| MC Correlated Cube (`HW1F+FX+3Eq`) | 4,096 paths x 14 steps | 492.3 | 116.5 k p*st/s | antithetic CRN |
| MC Contract Basket Pricing | 4,096 antithetic paths | 60.1 | 68.2 k path/s | PV=715.86 +/- 11.19 USD |
| Portfolio XVA (`FullLinearXva`) | 10T / 4NS / CSA, 1024p | 3441.3 | 297.6 path/s | netting benefit 39.3% |
| Risk Bump Sweep (Uncached) | 70 factors x 20T | 37387.6 | 1.9 fac/s | full recompute |
| Risk Bump Sweep (`valuation_cache`) | 70 factors x 20T | 6618.0 | 10.6 fac/s | **5.65x speedup**, 839 hits (85.6%), 22 rebuilds saved, maxDiff=0.0 |

### Verification Gates

- `make docs && make check-docs-generated`: **PASS** (`lint-docs: OK`, `docs/lib/finance` 60 files, `docs/lib/README.md` up to date, `50/50` files `0` non-ASCII / `0` `_prim`).
- `bin/rune-test run 'lib/finance/*' 'lib/examples/finance/*'`: **22/22 PASS** (`105.5s`).
- `bin/rune-external financeconf --oracle-check`: **12/12 PASS** (`0 fail, 0 skipped`); `--no-oracle`: **2 pass, 0 fail, 10 skipped**.
- Regression conformance: `bin/rune-external calendarconf --oracle-check` (**14/14 PASS**), `bin/rune-external plotconf` (**17/17 PASS**).
- `bin/rune-test run --tier test-lib`: **426/426 PASS** (`1069.3s`).
- `bin/rune-test run 'cross/@examples'`: **6/6 PASS** (`1.2s`).
- `bin/rune-test run 'scenarios/install/rbc'`: **6/6 PASS** (`109.4s`).
- `bin/rune-test run --tier docs-consistency`: **11/11 PASS**.

### Minor Implementation Notes

- Fifteen `val` doc-comment summary paragraphs across 8 `lib/finance/*_sig.sml`
  files were split into a `<= 160`-character first summary paragraph plus a
  detail paragraph to satisfy `runedoc`'s 160-character summary limit (zero
  changes to types, constructors, or value signatures).
- `Instrument.productClass` maps `Bond` to `Legal.RatesProduct`, matching the
  verbatim `Legal.product_class` datatype in [legal_sig.sml](../../../lib/finance/legal_sig.sml).
- `Pricing.Pde1d` validates barrier levels (`finite` and `> 0.0`) before
  computing `ln(level)`, raising `Money.FinanceError` consistently.
- [architecture.md](../../architecture.md), [language.md](../../language.md), [build.md](../../build.md), [building.md](../../building.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)
- [utf8.md](../utf8.md), [quickcheck.md](../quickcheck.md), [unit-testing.md](../unit-testing.md), [unit-testing-part2.md](../unit-testing-part2.md)
