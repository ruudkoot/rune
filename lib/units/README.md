# Physical Units and Dimensional Analysis

<!-- Area: Science and engineering -->

Pure Standard ML '97 physical units, extensible dimensional analysis over
exact `Rational.t` exponents with ISO 80000 quantity-kind safety, exact
symbolic `(Rational.t * pi^p)` and empirical conversion factors, SI 2019 /
CGS / Imperial / US Customary / Nautical / Astronomical / Atomic / Planck /
Typography / IEC binary systems, Pint/Astropy equivalency contexts, affine
Point vs. Delta scales, logarithmic scales, functorized `QuantityFn` (`real`
and `Rational.t`), correlated GUM linear Gaussian uncertainty propagation,
unboxed `RealVector` bulk unit arrays, NIST CODATA 2022 physical constants,
concrete-phantom compile-time `StaticQty`, UCUM v2.1, UDUNITS-2 / CF-1.11
epoch time axes, ASCII/Unicode/LaTeX/`siunitx`/`Pretty` formatting, exact
Buckingham Pi dimensional analysis, and REPL pretty-printing.

`lib/units` is 100% pure Standard ML '97 with zero C FFI (`no _prim`), and is
`RuneOnly` per `docs/plans/lib/units.md` (`D6`, `D10`).

## Modules

- `UnitError`, `UnitLimits` -- structured error taxonomy with `SourcePos.span` diagnostics and pre-allocation / `IntInf` factor-bit DoS limits.
- `Dimension` -- extensible base dimensions over exact `Rational.t` exponents and ISO 80000 quantity-kind tags (`StrictKinds` and `IgnoreKinds`).
- `Unit` -- exact symbolic `(Rational.t * pi^p)` and empirical conversion factors, 24 SI (2022) and 8 IEC prefixes, linear/affine/logarithmic/special scales, and compound unit terms.
- `UnitRegistry` -- immutable persistent registry across 13 unit systems, equivalency contexts (`Spectroscopy`, `Boltzmann`, `MassEnergy`, `Chemistry`, `GaussianEm`), and Pint-style DSL loader with cycle detection.
- `UnitConvert` -- linear, affine, logarithmic, special, and context-aware conversion engine, smart simplification, auto-prefixing, system conversion, and mixed-unit decomposition/composition.
- `QuantityFn`, `Quantity`, `ExactQuantity` -- functorized dynamic quantities for IEEE-754 `real` and exact `Rational.t`, enforcing strict affine Point vs. linear Delta safety.
- `UncertainQuantity`, `QuantityVec` -- correlated GUM first-order uncertainty propagation and `RealVector`-backed bulk quantity arrays.
- `SiUnits`, `PhysConst` -- pre-built unit catalogs across all 13 systems, `DateTime.duration` bridges, and NIST CODATA 2022 + IAU 2012/2015 physical constants.
- `StaticDimFn`, `StaticAffineFn`, `StaticQty` -- compile-time phantom-typed linear/delta and affine-point quantities with generative user functors and lossless dynamic bridges.
- `Ucum`, `Udunits`, `UnitFormat` -- UCUM v2.1 parser/canonicalizer (with all 21 special functions), UDUNITS-2 / CF-1.11 epoch-time axes, and Human/Pint/Unicode/LaTeX/`siunitx`/`Pretty` codecs.
- `DimAnalysis`, `UnitsRepl` -- exact `Rational.t` Buckingham Pi theorem, scaling-law solver, equation homogeneity checker, and REPL pretty-printers.
