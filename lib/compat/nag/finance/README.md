# NAG Compatibility: Financial Option Pricing (S30)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/finance`) covering
Chapter `S30` (*Options Schemes*) via shallow delegation over
`OptionPricing` in `lib/finance`.

## Isolation Boundary

`lib/compat/nag/finance` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All closed-form, Fourier,
binomial-tree, calibration, and implied-volatility kernels live in Layer 1
(`lib/finance/OptionPricing`); every routine here exposes canonical NAG `s30*`
short names alongside descriptive `nag_opt_*` long-name aliases as thin
wrappers.

## Signatures

- **Options Schemes (`S30`):** `NAG_S30` (`NagS30`) covering Black-Scholes-Merton
  (`s30aa`, `s30ab`), floating/fixed Lookback (`s30ba`-`s30bd`), Cash/Asset
  Binary & Gap (`s30ca`-`s30cd`), Single/Double Barrier (`s30fa`, `s30fb`),
  Merton Jump-Diffusion & Bates (`s30ja`, `s30jb`), Heston & Term-Structure
  Heston (`s30na`-`s30nc`), American Bjerksund-Stensland / BAW / Trees
  (`s30qc`, `s30qd`), Geometric & Arithmetic Asian (`s30sa`, `s30sb`), exotic
  multi-asset formulas, vectorized strike-maturity grids, and machine-precision
  Black-76 and Bachelier implied volatility.
