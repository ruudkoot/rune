# Physical Units and Dimensional Analysis

Pure Standard ML '97 physical units, extensible dimensional analysis over
exact `Rational.t` exponents with ISO 80000 quantity-kind safety, exact
symbolic `(Rational.t * pi^p)` and empirical conversion factors, SI 2019 /
CGS / Imperial / US Customary / Nautical / Astronomical / Atomic / Planck /
Typography / IEC binary systems, Pint/Astropy equivalency contexts, affine
Point vs. Delta scales, logarithmic scales, functorized [`QuantityFn`](fun/QuantityFn.md) (`real`
and `Rational.t`), correlated GUM linear Gaussian uncertainty propagation,
unboxed `RealVector` bulk unit arrays, NIST CODATA 2022 physical constants,
concrete-phantom compile-time [`StaticQty`](str/StaticQty.md), UCUM v2.1, UDUNITS-2 / CF-1.11
epoch time axes, ASCII/Unicode/LaTeX/`siunitx`/`Pretty` formatting, exact
Buckingham Pi dimensional analysis, and REPL pretty-printing.

`lib/units` is 100% pure Standard ML '97 with zero C FFI (`no _prim`), and is
`RuneOnly` per `docs/plans/lib/units.md` (`D6`, `D10`).

\#\# Modules

- [`UnitError`](str/UnitError.md), [`UnitLimits`](str/UnitLimits.md) \-- structured error taxonomy with `SourcePos.span` diagnostics and pre-allocation / `IntInf` factor-bit DoS limits.
- [`Dimension`](str/Dimension.md) \-- extensible base dimensions over exact `Rational.t` exponents and ISO 80000 quantity-kind tags (`StrictKinds` and `IgnoreKinds`).
- [`Unit`](str/Unit.md) \-- exact symbolic `(Rational.t * pi^p)` and empirical conversion factors, 24 SI (2022) and 8 IEC prefixes, linear/affine/logarithmic/special scales, and compound unit terms.
- [`UnitRegistry`](str/UnitRegistry.md) \-- immutable persistent registry across 13 unit systems, equivalency contexts (`Spectroscopy`, `Boltzmann`, `MassEnergy`, `Chemistry`, `GaussianEm`), and Pint-style DSL loader with cycle detection.
- [`UnitConvert`](str/UnitConvert.md) \-- linear, affine, logarithmic, special, and context-aware conversion engine, smart simplification, auto-prefixing, system conversion, and mixed-unit decomposition/composition.
- [`QuantityFn`](fun/QuantityFn.md), [`Quantity`](str/Quantity.md), [`ExactQuantity`](str/ExactQuantity.md) \-- functorized dynamic quantities for IEEE-754 `real` and exact `Rational.t`, enforcing strict affine Point vs. linear Delta safety.
- [`UncertainQuantity`](str/UncertainQuantity.md), [`QuantityVec`](str/QuantityVec.md) \-- correlated GUM first-order uncertainty propagation and `RealVector`\-backed bulk quantity arrays.
- [`SiUnits`](str/SiUnits.md), [`PhysConst`](str/PhysConst.md) \-- pre-built unit catalogs across all 13 systems, `DateTime.duration` bridges, and NIST CODATA 2022 + IAU 2012/2015 physical constants.
- [`StaticDimFn`](fun/StaticDimFn.md), [`StaticAffineFn`](fun/StaticAffineFn.md), [`StaticQty`](str/StaticQty.md) \-- compile-time phantom-typed linear/delta and affine-point quantities with generative user functors and lossless dynamic bridges.
- [`Ucum`](str/Ucum.md), [`Udunits`](str/Udunits.md), [`UnitFormat`](str/UnitFormat.md) \-- UCUM v2.1 parser/canonicalizer (with all 21 special functions), UDUNITS-2 / CF-1.11 epoch-time axes, and Human/Pint/Unicode/LaTeX/`siunitx`/`Pretty` codecs.
- [`DimAnalysis`](str/DimAnalysis.md), [`UnitsRepl`](str/UnitsRepl.md) \-- exact `Rational.t` Buckingham Pi theorem, scaling-law solver, equation homogeneity checker, and REPL pretty-printers.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`DIMENSION`](sig/DIMENSION.md) | Extensible physical dimensions over exact `Rational.t` exponents paired with safe-by-default ISO 80000 quantity-kind tags. |
| [`DIM_ANALYSIS`](sig/DIM_ANALYSIS.md) | Exact `Rational.t` dimensional analysis engine (Buckingham Pi, scaling laws, formula homogeneity, rank, and change of basis). |
| [`PHYS_CONST`](sig/PHYS_CONST.md) | Complete NIST CODATA 2022 fundamental physical constants and IAU 2012/2015 nominal astronomical constants. |
| [`QUANTITY_POLY`](sig/QUANTITY_POLY.md) | Dynamically checked physical quantities parameterized over `scalar`. |
| [`QUANTITY_VEC`](sig/QUANTITY_VEC.md) | Lightweight unboxed `RealVector`\-backed bulk physical quantity arrays. |
| [`SI_UNITS`](sig/SI_UNITS.md) | Ergonomic pre-constructed [`Unit.t`](sig/UNIT.md#type-t) constants across all 13 unit systems plus lossless `lib/calendar` temporal bridges. |
| [`STATIC_AFFINE_QTY`](sig/STATIC_AFFINE_QTY.md) | Signature of a freshly minted opaque static affine point/delta pair created by [`StaticAffineFn`](fun/StaticAffineFn.md) (preventing point+point addition at compile time). |
| [`STATIC_DIM_QTY`](sig/STATIC_DIM_QTY.md) | Signature of a freshly minted opaque static linear dimension created by [`StaticDimFn`](fun/StaticDimFn.md). |
| [`STATIC_QTY`](sig/STATIC_QTY.md) | Ergonomic Standard ML '97 compile-time static dimensional layer using concrete phantom types (`'d qty` and `'d point`). |
| [`UCUM`](sig/UCUM.md) | Unified Code for Units of Measure (UCUM v2.1) parser, validator, formatter, canonicalizer, and non-linear special unit evaluator. |
| [`UDUNITS`](sig/UDUNITS.md) | Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, and epoch time-axis codec bridged directly to `lib/calendar`. |
| [`UNCERTAIN_QUANTITY`](sig/UNCERTAIN_QUANTITY.md) | GUM linear Gaussian uncertainty propagation with full correlation tracking. |
| [`UNIT`](sig/UNIT.md) | Physical unit values with exact symbolic and empirical conversion factors. |
| [`UNITS_REPL`](sig/UNITS_REPL.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for core `lib/units` types. |
| [`UNIT_CONVERT`](sig/UNIT_CONVERT.md) | Unit conversion planning and execution across linear, affine, and non-linear scales, plus simplification, auto-prefixing, and mixed-unit decomposition. |
| [`UNIT_ERROR`](sig/UNIT_ERROR.md) | Structured diagnostic error taxonomy, source spans, and caret-underlined formatting shared across `lib/units` and all sibling bridge libraries. |
| [`UNIT_FORMAT`](sig/UNIT_FORMAT.md) | Human / Pint / SI expression parser and multi-style formatter for units and quantities. |
| [`UNIT_LIMITS`](sig/UNIT_LIMITS.md) | Unified pre-allocation, parser, rational-growth, and matrix-size DoS limits shared across all parsers, registries, and solvers in `lib/units`. |
| [`UNIT_REGISTRY`](sig/UNIT_REGISTRY.md) | Immutable persistent unit registries, unit systems, and equivalency contexts. |
| [`UNIT_SCALAR`](sig/UNIT_SCALAR.md) | Scalar numeric domain contract for functorized physical quantities. |

## Functors

| Functor |  |
| --- | --- |
| [`QuantityFn`](fun/QuantityFn.md) | Dynamically checked physical quantities parameterized over [`UNIT_SCALAR`](sig/UNIT_SCALAR.md). |
| [`StaticDimFn`](fun/StaticDimFn.md) | Generative functor minting an opaque compile-time linear dimension with zero runtime overhead and lossless bridging to dynamic [`Quantity.t`](sig/QUANTITY_POLY.md#type-t). |
| [`StaticAffineFn`](fun/StaticAffineFn.md) | Generative functor minting an opaque compile-time affine point/delta pair. |

---

<sub>Generated by runedoc; do not edit.</sub>
