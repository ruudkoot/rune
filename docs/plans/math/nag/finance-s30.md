# Pillar 9 Roadmap: Financial Option Pricing, Greeks & Implied Volatility (`lib/finance` & `lib/compat/nag/finance`)

Sub-roadmap of [../nag.md](../nag.md) (`P9`). Completes Rune's standalone
scalar and `Tensor.f64`-vectorized option-pricing kernel module
(**`lib/finance/OptionPricing`**, refactored cleanly alongside `Pricing`) to
deliver complete NAG Mark 31.1 parity for Chapter **`S30`** (*Options
Schemes*), paired with **`lib/compat/nag/finance`**.

Depends on: **Pillar 0** (`OptionPricing` contract in `lib/finance`,
`FloatConst`) and **Pillar 1** (`Special` bivariate Normal / Gauss-Laguerre /
`Integrate` / `Complex` for Heston, Bates, Reiner-Rubinstein, and Geske
formulas).

---

## NAG Mark 31.1 Chapter `S30` Coverage Ledger

| NAG `S30` Family | Routines | Layer 1 Kernel (`lib/finance/OptionPricing`) | `lib/compat/nag/finance` | Primary Oracles |
|---|---|---|---|---|
| **Black-Scholes-Merton** | `s30aa`, `s30ab` | `blackScholes`, `blackScholesGrid` (price + $\Delta,\Gamma,\mathcal{V},\Theta,\rho$, vanna, volga, charm, speed, color) | `NagS30` | Closed-form, Haug fixtures, `mpmath` |
| **Lookback (Floating & Fixed)** | `s30ba`, `s30bb`, `s30bc`, `s30bd` | `lookback`, `lookbackGrid` (Conze-Viswanathan / Goldman-Sosin-Gatto + Greeks) | `NagS30` | Haug fixtures, MC (`lib/finance/MonteCarlo`) |
| **Binary / Digital & Gap** | `s30ca`, `s30cb`, `s30cc`, `s30cd` | `digital` (cash-or-nothing, asset-or-nothing, supershare, gap + Greeks) | `NagS30` | Closed-form, Haug fixtures, FD Greeks |
| **Barrier (Single & Double)** | `s30fa`, `s30fb` | `barrier`, `doubleBarrier` (Reiner-Rubinstein single + Ikeda-Kunitomo double + Broadie-Glasserman-Kou discrete monitoring adjustment + Greeks) | `NagS30` | Haug fixtures, `Pde1d` Crank-Nicolson cross-check |
| **Merton Jump-Diffusion & Bates** | `s30ja`, `s30jb` | `mertonJump`, `bates` (truncated Poisson BSM series + Bates jump-SV Fourier + analytical Greeks) | `NagS30` | `mpmath` series, Haug fixtures, MC cross-check |
| **Heston Stochastic Volatility** | `s30na`, `s30nb`, `s30nc` | `heston`, `hestonTermStructure`, `hestonCalibrate` (Little-Trap / Fang-Oosterlee COS Fourier + analytical Greeks + term-structure piecewise-constant params) | `NagS30` | `mpmath` Fourier, Andersen QE MC (`MonteCarlo`), FD Greeks |
| **American Approximations & Trees** | `s30qc`, `s30qd` | `americanBjerksundStensland` (2002), `americanBaw` (Barone-Adesi-Whaley), `americanTree` (CRR & Leisen-Reimer binomial trees w/ Richardson extrapolation) | `NagS30` | `Pde1d` Rannacher-PSOR ground truth, Haug fixtures |
| **Asian (Geometric & Arithmetic)** | `s30sa`, `s30sb` | `asianGeometric` (Kemna-Vorst exact + Greeks), `asianArithmetic` (Turnbull-Wakeman, Levy moment-matching, Curran conditioning lower/upper bounds) | `NagS30` | Haug fixtures, MC control-variate cross-check |
| **Exotics & Multi-Asset Analytical** | `s30*` extensions | `chooser` (Rubinstein simple/complex), `compound` (Geske 1979 w/ bivariate Normal), `forwardStart`, `exchange` (Margrabe), `spread` (Kirk / Bjerksund-Stensland), `quanto` | `NagS30` | Haug fixtures, bivariate Normal `mpmath`, MC cross-check |
| **Implied Volatility** | `S30` IV | `impliedVolBlack` (J\"ackel *Let's Be Rational* machine-precision solver, scalar & `Tensor.f64` vectorized), `impliedVolNormal` (Bachelier normal IV supporting negative strikes/forwards) | `NagS30` | Round-trip $\|V(\sigma_{\text{iv}}) - V_{\text{target}}\| < 10^{-13}$ across extreme moneyness/maturities |

---

## Acyclic `library.build` Blueprint

```text
lib/finance/library.build:
  requires unicode random digest checksum collections math/algebra math/float stats/core tensor calendar pretty pretty/repl end
  exports (... FinanceError, FinanceLimits, OptionPricing, Pricing, VolSurface, MonteCarlo, ...)
  (* OptionPricing sits BEFORE pricing.sml so Pricing delegates closed-form/exotic kernels to OptionPricing cleanly *)

lib/compat/nag/finance/library.build:
  requires collections math/algebra math/float tensor finance end
  exports (signature NAG_S30, structure NagS30)
```

---

## SML '97 Design Principles & Conventions

1. **Zero Duplication Between `OptionPricing` and `Pricing`:**
   `OptionPricing` holds pure mathematical option-pricing formulas taking plain
   `real` / `Tensor.f64` parameters (zero `Market.t`/`Calendar`/`Money`
   overhead), while `Pricing` adapts institutional `Instrument.t` + `Market.t`
   structures onto `OptionPricing` (removing the private `priceGeometricAsian`
   duplication inside `pricing.sml`).
2. **Vectorized Strike-Maturity Grids:** Every major NAG `S30` kernel provides
   both scalar (`real -> greeks`) and vectorized (`strikes : Tensor.f64,
   expiries : Tensor.f64 -> Tensor.f64`) entry points guarded by
   `FinanceLimits.t` (`Area: Time and finance`, `FinanceError.Error`).
3. **Analytical + Cross-Checked Greeks:** First-order ($\Delta, \Gamma,
   \mathcal{V}, \Theta, \rho$) and second-order (vanna, volga) Greeks are
   derived analytically (or via analytic Fourier integrand differentiation for
   Heston/Bates) and cross-verified in tests against central finite differences
   and `lib/autograd`.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p9`):**
  - Committed **Haug (*Complete Guide to Option Pricing Formulas*)** golden
    reference tables covering vanilla, barrier, lookback, Asian, digital,
    compound, chooser, exchange, spread, Merton jump-diffusion, and Bjerksund-
    Stensland American options.
  - **Self-Verifiers & Internal Cross-Checks:** Put-call parity, knock-in +
    knock-out = vanilla parity for every barrier type, Heston $\xi \to 0$
    convergence to Black-Scholes, Merton $\lambda \to 0$ convergence to
    Black-Scholes, analytical barrier/American agreement with `Pricing.Pde1d`
    Crank-Nicolson-PSOR, Asian/Lookback/Heston agreement with `MonteCarlo`
    control-variate prices, and exact `impliedVol` round-trip inversion.
- **16 MiB Fixed-Heap Bombs:** Oversized strike-maturity grids exceeding
  `FinanceLimits.strict`, out-of-arbitrage-bound implied-vol targets, negative
  volatilities/expiries, and Feller-violating extreme Heston parameters -- all
  handled cleanly without OOM or `NaN` propagation.

---

## Milestone DAG (`P9.M0`-`P9.M5`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P9.M0** | Verify expanded `lib/finance/option_pricing_sig.sml` and `lib/compat/nag/finance` verbatim headers with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P1.M2` |
| **P9.M1** | Implement core & stochastic-vol/jump kernels in `OptionPricing`: Black-Scholes + vectorized grids, Heston + term-structure + analytical Greeks (COS/Little-Trap), Merton jump-diffusion, Bates, and J\"ackel Black & Bachelier normal IV (scalar & vectorized) | `P9.M0` |
| **P9.M2** | Implement exotic & American kernels in `OptionPricing`: single/double Reiner-Rubinstein/Ikeda-Kunitomo Barrier, Geometric & Arithmetic Asian, Floating/Fixed Lookback, Digital/Gap/Chooser/Compound (Geske)/Forward-Start/Margrabe/Spread/Quanto, Bjerksund-Stensland 2002 / BAW / CRR & Leisen-Reimer trees; refactor `Pricing` to delegate cleanly | `P9.M1` |
| **P9.M3** | Implement `lib/compat/nag/finance` (`NagS30`) with canonical `s30*` short names and descriptive long-name aliases | `P9.M2` |
| **P9.M4** | Pillar 9 sign-off: `nagconf --only p9 --oracle-check`, QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P9.M3` |
