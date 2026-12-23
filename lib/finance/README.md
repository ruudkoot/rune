# Financial instruments, derivatives pricing, risk, and XVA

<!-- Area: Mathematics, time, and finance -->

Pure native Standard ML quantitative finance, derivatives pricing, risk, and
XVA library built over `lib/unicode`, `lib/random`,
`lib/digest`, `lib/checksum`, `lib/collections`, `lib/math/float`, `lib/math/stats`, and
`lib/calendar`, with zero graphics dependencies and zero C FFI.

Provides ISO 4217 currency-safe `Money` and SIMM/FRTB risk-factor taxonomy;
post-2008 multi-curve OIS/IBOR/FX-basis `YieldCurve` and ISDA `CreditCurve`
bootstrappers; arbitrage-aware total-variance `SVI`/`SABR`/FX-delta/Dupire
`VolSurface`; point-in-time `Market` separating forward bumpable quotes and
Higham-repaired PSD correlations from immutable historical `fixings`, paired
with `SyntheticMarket` generators; point-in-time `Legal` ISDA Master Agreement
and CSA netting resolution; composable `Contract` payoff combinators and
strongly typed canonical `Instrument` definitions with lossless `toContract`
lowering; Analytical, Heston Fourier, 1D Crank-Nicolson-Rannacher-PSOR PDE, and
correlated multi-factor `HW1F` + `CRN` + `LSM` `MonteCarlo` engines; portfolio
Fair Value and linearized bilateral `Xva` with CSA `MPoR` collateral modeling;
and dependency-filtered incremental `Risk` sensitivities (Rune-only; see
`docs/plans/lib/finance.md`, D11).

