# Financial instruments, derivatives pricing, risk, and XVA

Pure native Standard ML quantitative finance, derivatives pricing, risk, and
XVA library built over `lib/unicode`, `lib/random`,
`lib/digest`, `lib/checksum`, `lib/collections`, `lib/math/float`, `lib/stats/core`, and
`lib/calendar`, with zero graphics dependencies and zero C FFI.

Provides ISO 4217 currency-safe [`Money`](str/Money.md) and SIMM/FRTB risk-factor taxonomy;
post-2008 multi-curve OIS/IBOR/FX-basis [`YieldCurve`](str/YieldCurve.md) and ISDA [`CreditCurve`](str/CreditCurve.md)
bootstrappers; arbitrage-aware total-variance `SVI`/`SABR`/FX-delta/Dupire
[`VolSurface`](str/VolSurface.md); point-in-time [`Market`](str/Market.md) separating forward bumpable quotes and
Higham-repaired PSD correlations from immutable historical `fixings`, paired
with [`SyntheticMarket`](str/SyntheticMarket.md) generators; point-in-time [`Legal`](str/Legal.md) ISDA Master Agreement
and CSA netting resolution; composable [`Contract`](str/Contract.md) payoff combinators and
strongly typed canonical [`Instrument`](str/Instrument.md) definitions with lossless `toContract`
lowering; Analytical, Heston Fourier, 1D Crank-Nicolson-Rannacher-PSOR PDE, and
correlated multi-factor `HW1F` \+ `CRN` \+ `LSM` [`MonteCarlo`](str/MonteCarlo.md) engines; portfolio
Fair Value and linearized bilateral [`Xva`](str/Xva.md) with CSA `MPoR` collateral modeling;
and dependency-filtered incremental [`Risk`](str/Risk.md) sensitivities (Rune-only; see
`docs/plans/lib/finance.md`, D11).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Time and finance

| Signature |  |
| --- | --- |
| [`CONTRACT`](sig/CONTRACT.md) | Composable multi-currency financial contract combinator language (Peyton Jones, Eber &amp; Seward 2000; Bahr, Berthold &amp; Elsman 2015) with path functionals, credit default triggers, Bermudan/American exercise, static market-dependency extraction, algebraic simplification, and path-step residual reduction. |
| [`CREDIT_CURVE`](sig/CREDIT_CURVE.md) | Single-name credit survival and piecewise-constant hazard-rate curves bootstrapped from ISDA standard par CDS spread quotes. |
| [`FINANCE_ERROR`](sig/FINANCE_ERROR.md) | Structured diagnostic error codes and exception for `lib/finance`, replacing unstructured `Money.FinanceError of string` under Rune's canonical `<Lib>Error` convention. |
| [`FINANCE_LIMITS`](sig/FINANCE_LIMITS.md) | Explicit resource ceilings for Monte Carlo simulation, PDE grids, and XVA exposure engines in `lib/finance`, replacing hardcoded module-internal caps. |
| [`FINANCE_PRETTY`](sig/FINANCE_PRETTY.md) | Pretty-printing documents and summaries for monetary values, term structures, volatility surfaces, market environments, contracts, instruments, and Monte Carlo scenario cubes in `lib/finance`. |
| [`FINANCE_REPL`](sig/FINANCE_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for [`Money.currency`](sig/MONEY.md#type-currency), [`Money.bag`](sig/MONEY.md#type-bag), [`YieldCurve.t`](sig/YIELD_CURVE.md#type-t), [`CreditCurve.t`](sig/CREDIT_CURVE.md#type-t), [`VolSurface.t`](sig/VOL_SURFACE.md#type-t), [`Market.t`](sig/MARKET.md#type-t), [`Legal.book`](sig/LEGAL.md#type-book), [`Contract.t`](sig/CONTRACT.md#type-t), [`Instrument.t`](sig/INSTRUMENT.md#type-t), and [`MonteCarlo.scenario_cube`](sig/MONTE_CARLO.md#type-scenario_cube). |
| [`INSTRUMENT`](sig/INSTRUMENT.md) | Strongly typed canonical financial instruments across Cash, FX, Equity, Fixed Income, Interest Rate Derivatives, Credit Default Swaps, and bespoke `CustomContract` payoffs, with lossless lowering to [`Contract.t`](sig/CONTRACT.md#type-t), directed `trade` perspective, and `portfolio` containers. |
| [`LEGAL`](sig/LEGAL.md) | Point-in-time legal agreements: counterparty credit and funding profiles, ISDA 1992/2002 Master Agreements, VM/IM Credit Support Annexes (thresholds, MTAs, independent amounts, one-way/two-way posting, Margin Period of Risk), and deterministic as-of netting-set and collateral-pool resolution. |
| [`MARKET`](sig/MARKET.md) | Point-in-time market environment separating forward bumpable quotes and calibrated curves/surfaces from immutable historical fixings, paired with PSD correlation matrices (Higham 2002 repair), Sha256 component fingerprints, and selective incremental recalibration on factor bumps. |
| [`MONEY`](sig/MONEY.md) | Currency-safe ISO 4217 monetary amounts, multi-currency cash bags, typed market dependency identifiers, structured risk-factor pillar keys, and ISDA SIMM / Basel III FRTB risk-class taxonomy. |
| [`MONTE_CARLO`](sig/MONTE_CARLO.md) | Correlated multi-currency, multi-asset Monte Carlo engine: Hull-White 1-Factor short rates with closed-form affine discount bond reconstruction, FX diffusion, Equity GBM / Local-Vol / Andersen QE Heston, Cox credit defaults, counter-based CRN (`Random.hash`), antithetic variates, and Longstaff-Schwartz (`LSM`) backward QR regression. |
| [`OPTION_PRICING`](sig/OPTION_PRICING.md) | Standalone scalar and `Tensor.f64`\-vectorized option-pricing kernels, Greeks, and implied volatility inverters covering NAG Chapter `S30`. |
| [`PRICING`](sig/PRICING.md) | Fair-value pricing dispatcher combining exact closed-form / Fourier analytical kernels, 1D Crank-Nicolson-Rannacher-PSOR finite-difference PDE, and contract-lowered Monte Carlo, plus fixed-income, swap, CDS, and option analytics. |
| [`RISK`](sig/RISK.md) | Dependency-filtered incremental bump-and-reprice sensitivity engine with valuation caching, CRN variance reduction, ISDA SIMM CRIF / Basel III FRTB SBA-ready risk records, Fair Value and XVA Greeks, and desk risk ladders. |
| [`SYNTHETIC_MARKET`](sig/SYNTHETIC_MARKET.md) | Reproducible arbitrage-free synthetic market data generators seeded by `Random.gen`: Nelson-Siegel-Svensson yield curves, SVI equity smirks, SABR FX/IR smiles, rating-tiered CDS curves, PSD cross-asset correlation matrices, historical fixing paths, and a standard multi-currency environment. |
| [`VOL_SURFACE`](sig/VOL_SURFACE.md) | Arbitrage-aware implied volatility surfaces: total-variance interpolation, Gatheral SVI, Hagan SABR (lognormal Black and normal Bachelier), FX Delta risk-reversal/butterfly smile inversion, Dupire local volatility, and calendar/butterfly no-arbitrage checks. |
| [`XVA`](sig/XVA.md) | Portfolio fair-value and linearized bilateral XVA valuation engine: ISDA Master Agreement netting-set resolution, CSA collateral dynamics with Margin Period of Risk (MPoR), exposure profiles (EPE/ENE/EffEPE/PFE), CVA/DVA/FCA/FBA/ColVA/MVA, and pre-deal marginal incremental XVA. |
| [`YIELD_CURVE`](sig/YIELD_CURVE.md) | Multi-curve interest-rate term structures: OIS/CSA discount curves, IBOR/RFR tenor projection curves, FX-swap-implied cross-currency basis curves, arbitrage-aware interpolation, and Brent sequential bootstrapping. |

---

<sub>Generated by runedoc; do not edit.</sub>
