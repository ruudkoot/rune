# Roadmap: Pure Standard ML Physical Units, Dimensional Analysis, UCUM v2.1, UDUNITS-2, CODATA 2022 & GUM Uncertainty Suite (`lib/units`, `lib/units/tensor`, `lib/units/realinf`, `lib/units/relation`, `lib/units/plot`)

**Status:** Planned (`M0`–`M18`, 2026-12-23; promoted from `CAP-A053` of `docs/plans/lib/missing1.md` after a 10-branch `/grill-me` design review confirming `D1`–`D10`).

Building strictly additively on Rune's sealed pure-SML libraries (`lib/collections`, `lib/unicode`, `lib/rational`, `lib/pretty`, `lib/source`, `lib/calendar`, plus `lib/tensor`, `lib/autograd`, `lib/math/float`, `lib/math/realinf`, `lib/relation`, `lib/color`, `lib/geom2d`, `lib/draw`, `lib/viz`, and `lib/plot` in the four optional sibling bridges) — while keeping every existing Rune library (`lib/basis/`, `lib/rational/`, `lib/calendar/`, `lib/math/*`, `lib/tensor/`, `lib/autograd/`, `lib/relation/`, `lib/plot/`, `lib/astro/`, `lib/bio/`, `lib/chem/`, `lib/gis/`, `lib/finance/`, `lib/compiler/`), all compiler build plans (`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`), and [libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** — this roadmap specifies **five strictly acyclic, 100% pure Standard ML '97, zero-FFI (`no _prim`), `RuneOnly` libraries** under canonical `Area: Science and engineering`:

1. **`lib/units` (Ultra-Light, Zero-Tensor, Zero-Graphics Core — 20 Public Signatures across 17 Module Families):**
   - **Errors & Resource Bounds (`UnitError`, `UnitLimits`):** Structured diagnostic error taxonomy (`DimensionMismatch`, `KindMismatch`, `AffineScaleError`, `LogScaleError`, `UnknownUnit`, `ParseError`, `CyclicDefinition`, `NonExactConversion`, `SingularSystem`, `Overflow`, `LimitExceeded`, `InvalidArgument`) with caret-underlined `SourcePos.span` formatting and unified pre-allocation / `IntInf` factor-bit-length DoS caps.
   - **Extensible Dimensional Algebra & ISO 80000 Quantity Kinds (`Dimension`):** The 7 SI base dimensions (`L`, `M`, `T`, `I`, `Theta`, `N`, `J`), `Information`, and arbitrary user `Custom` base dimensions over **exact `Rational.t` exponents** (handling `Hz^(-1/2)` noise spectral density and CGS-Gaussian `g^(1/2)*cm^(3/2)/s` fractional exponents natively), paired with safe-by-default **ISO 80000 / VIM `quantity_kind` tags** (`KindAngle`, `KindSolidAngle`, `KindTorque` vs. `KindEnergy`, `KindFrequency` vs. `KindAngularVelocity` vs. `KindActivity`, `KindAbsorbedDose` vs. `KindEquivalentDose`, `KindLogRatio`, `KindCustom`) plus `KindPlain` interop and permissive `IgnoreKinds` mode for strict UCUM/UDUNITS commensurability.
   - **Exact Symbolic Unit Values & Scale Transforms (`Unit`, `UnitRegistry`, `UnitConvert`):** Exact symbolic linear factors (`ExactFactor of {rat : Rational.t, piExp : Rational.t}` so `360 deg -> 1 turn` and `12 in -> 1 ft` cancel with **zero** floating-point rounding drift!) alongside `MeasuredFactor of {value, stdUnc}` for empirical constants; all 24 SI (2022 `quecto`..`quetta`) and 8 IEC binary (`kibi`..`quebi`) prefixes; linear, **affine offset** (`degC`, `degF`, `psig`), **logarithmic** (`dB`, `dBm`, `dBW`, `dBV`, `dBSPL`, `Np`, `B`, `pH`, `octave`, `decade`), and **UCUM special non-linear** scales; immutable persistent `UnitRegistry.t` with declarative Pint-style text DSL, 13 built-in unit systems (SI 2019, CGS/ESU/EMU/Gaussian, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree, Planck, Typography/CSS, IEC binary), Pint/Astropy-style explicit domain **equivalency contexts** (`Spectroscopy`, `Boltzmann`, `MassEnergy`, `Chemistry`, `GaussianEm`, custom), smart simplification (`toBaseUnit`, `toReducedUnit`, `toPreferredUnit`, `toCompactPrefix`, `inSystem`), and compound mixed-unit decomposition/composition (`1.82 m <-> 5 ft 11.65 in`).
   - **Functorized Dynamic Quantities, GUM Uncertainty & Bulk Vectors (`QuantityFn`, `Quantity`, `ExactQuantity`, `UncertainQuantity`, `QuantityVec`):** Generic `QuantityFn (S : UNIT_SCALAR)` pre-instantiated for IEEE-754 `real` (`Quantity`) and arbitrary-precision `Rational.t` (`ExactQuantity`), strictly separating linear/relative quantities (`t`) from affine absolute points (`point`, rejecting `20 degC + 10 degC` while permitting `pointAdd (20 degC, 10 delta_degC) = 30 degC` and `pointSub (30 degC, 20 degC) = 10 delta_degC`); **GUM correlated linear Gaussian uncertainty** (`UncertainQuantity`, tracking first-order partial derivatives per independent `var_id` so `x - x = 0 +/- 0` and `x / x = 1 +/- 0`, plus Cholesky correlated inputs and automatic propagation of empirical conversion-factor uncertainties); and lightweight unboxed `RealVector`-backed **`QuantityVec`** with O(1) dimensional checks and zero `lib/tensor` dependency.
   - **Built-In Catalogs & Complete CODATA 2022 (`SiUnits`, `PhysConst`):** Pre-constructed `Unit.t` constants across all 13 systems plus exact `DateTime.duration` bridges (`lib/calendar`), and demand-loaded complete **NIST CODATA 2022** (~354 official physical constants with exact 2019 SI definitions and measured standard uncertainties) plus **IAU 2012/2015** nominal astronomical constants.
   - **Ergonomic Compile-Time Static Layer (`StaticQty`, `StaticDimFn`, `StaticAffineFn`):** Concrete phantom types (`'d qty` linear/deltas and `'d point` affine absolute scales) across 38 standard SI/engineering dimension tags (`length`, `time`, `velocity`, `energy`, `torque`, `temp`, `angle`, ...), curated compile-time cross-dimension combinators, generative user-dimension functors (`StaticDimFn`, `StaticAffineFn`), and lossless `toDyn`/`fromDyn` bridges — completely avoiding SML '97 HM difference-list occurs-check (`mul (x, x)`) and top-level value-restriction traps.
   - **Standards Parsers, Multi-Style Formatter, Buckingham Pi & REPL (`Ucum`, `Udunits`, `UnitFormat`, `DimAnalysis`, `UnitsRepl`):** Complete **UCUM v2.1** (`c/s`, `c/i`, `{annotations}`, `[arbitrary]`, all 21 special functions, canonicalization); complete **UDUNITS-2 / CF-Conventions** (including `lg(re 1 mW)` and epoch-referenced time axes `"days since 1970-01-01 00:00:00 UTC"` across all 7 CF calendars bridged to `lib/calendar`); Human/Pint/Unicode/ASCII/`Pretty`/LaTeX/`siunitx`/mixed-unit/uncertainty parser & formatter; exact `Rational.t` **Buckingham Pi theorem**, scaling-law solver, formula homogeneity checker, and dimensional change-of-basis; and `UnitsRepl` pretty-printers for `REPL_LIBS`.
2. **`lib/units/tensor` (N-Dimensional Unit Tensors & Differentiable Physics — 2 Public Signatures):**
   - `UnitTensor` (unit-checked `Tensor.f64`/`f32`/`c128`/`q_t` broadcasting, `matmul`, `dot`, `einsum`, `solve`, `det`, `symEigen`).
   - `UnitAutograd` (unit-aware forward-mode `Dual`/hyper-dual and reverse-mode `Autograd` tape differentiation automatically computing exact derivative units `d(y)/d(x) : unit(y) / unit(x)` and `d^2(y)/(dx dy)`).
3. **`lib/units/realinf` (Certified Arbitrary-Precision Ball & Exact-Real Quantities — 1 Public Signature):**
   - `UnitBall` (arbitrary-precision `RealBall.t` and demand-driven `RealInf.t` quantities evaluating `(rat * pi^p)` factors via certified `RealConst.pi` and wrapping CODATA 2022 constants as rigorous `[value +/- k * stdUnc]` enclosures).
4. **`lib/units/relation` (Unit-Tagged Columnar DataFrames — 1 Public Signature):**
   - `UnitRel` (column-unit schemas over `Rel.t`, unit-checked column conversions, derived arithmetic columns, unit-aligned joins, and CF/UDUNITS metadata round-trip).
5. **`lib/units/plot` (Unit-Aware Scientific Plotting — 1 Public Signature):**
   - `UnitPlot` (automatic series conversion onto display X/Y units, auto-formatted `"Label (unit)"` axes, unit-checked error bars directly from `UncertainQuantity.t`, and adaptive `Quantity.t -> Quantity.t` function plotting lowered to `Plot.plot2d` and `VizFigure.panel`).

Written on 2026-12-23 on the `units_roadmap_plan` worktree. All ten architectural decisions (`D1`–`D10`) were confirmed through a `/grill-me` design review, and **all 5 `library.build` manifests and all 25 verbatim SML '97 signatures (`919` `val` specifications, 100% 7-bit ASCII, `0` doc-comment audit issues) below were verified live against `RUNE_LINT=2 rune --library units --library units/tensor --library units/realinf --library units/relation --library units/plot --basis-check` (`basis-check: OK (868 files)`), positive `RUNE_LINT=2 rune --typecheck-only` (`0` errors, `0` warnings), and 3 negative compile-time safety proofs in an isolated scratch harness with zero modifications to `lib/`.**

What it rests on:

- **The codebase.** Existing sealed libraries across
  [rational_sig.sml](../../../lib/rational/rational_sig.sml),
  [source_pos_sig.sml](../../../lib/source/source_pos_sig.sml),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [date_time_sig.sml](../../../lib/calendar/date_time_sig.sml),
  [calendar_system_sig.sml](../../../lib/calendar/calendar_system_sig.sml),
  [tensor_sig.sml](../../../lib/tensor/tensor_sig.sml),
  [dual_sig.sml](../../../lib/autograd/dual_sig.sml),
  [autograd_sig.sml](../../../lib/autograd/autograd_sig.sml),
  [real_ball_sig.sml](../../../lib/math/realinf/real_ball_sig.sml),
  [real_inf_sig.sml](../../../lib/math/realinf/real_inf_sig.sml),
  [rel_col_sig.sml](../../../lib/relation/rel_col_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml),
  [viz_figure_sig.sml](../../../lib/viz/viz_figure_sig.sml),
  [chem_repl_sig.sml](../../../lib/chem/chem_repl_sig.sml), and repository wiring in
  [buildchecks.sml](../../../tests/runner/buildchecks.sml),
  [external-main.sml](../../../tests/runner/external-main.sml),
  [Makefile](../../../Makefile), and [AGENTS.md](../../../AGENTS.md).
- **The specifications & standards.** BIPM SI Brochure (9th Edition, 2019; 2022 prefixes `ronna`/`quetta`/`ronto`/`quecto`), ISO/IEC 80000 Quantities and Units & JCGM 200 (VIM 3), JCGM 100:2008 (GUM — Guide to the Expression of Uncertainty in Measurement), NIST Special Publication 811 (2008), NIST CODATA 2022 Recommended Values of the Fundamental Physical Constants (Mohr et al., 2024), IAU 2012 Resolution B2 & IAU 2015 Resolution B3, Regenstrief / HL7 / ISO 11240 UCUM v2.1 (`ucum-essence.xml` and `UcumFunctionalTests.xml`), Unidata UDUNITS-2 (`2.2.28`), CF Metadata Conventions 1.11 (Time Coordinates & Calendar Attributes), IEC 80000-13 Binary Prefixes.
- **Prior art & external oracles.** Python `pint`, `quantities`, `scipy.constants`, and `uncertainties`; Unidata C `libudunits2` and R `units` (`r-cran-units`, `r-cran-udunits2`); C++ `mp-units` 2.0 (quantity-kind and affine point/delta architecture); Rust `uom`; Haskell `dimensional`; Julia `Unitful.jl` & `Measurements.jl`; Kennedy (1996) *Programming Languages and Dimensions*; Buckingham (1914) *On Physically Similar Systems*.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D10`)

| ID | Topic | Confirmed Decision |
|---|---|---|
| **D1** | **Static vs. dynamic dimensional typing** | **Dual-layer architecture:** full dynamic core (`Dimension`, `Unit`, `Quantity`, `UnitRegistry`) paired with an ergonomic concrete-phantom static layer (`StaticQty`, `StaticDimFn`, `StaticAffineFn`) and lossless `toDyn`/`fromDyn` bridges, explicitly avoiding SML '97 HM difference-list occurs-check (`mul (x, x)`) and value-restriction traps. |
| **D2** | **Dimensional algebra & non-linear scales** | 7 SI + `Information` + extensible user `Custom` base dimensions; exact `Rational.t` exponents (for `Hz^(-1/2)`, CGS-Gaussian charge, and rational roots); SI-dimensionless `rad`/`sr` paired with ISO 80000 `quantity_kind` tags; strict affine **Point vs. Delta** (`degC`/`degF`/`psig`); and full logarithmic/non-linear scales (`dB`, `dBm`, `Np`, `pH`, `octave`, `decade`, all 21 UCUM special functions). |
| **D3** | **Conversion factors, scalars & uncertainty** | Exact symbolic conversion factors (`ExactFactor of {rat : Rational.t, piExp : Rational.t}`) + `MeasuredFactor of {value, stdUnc}` for empirical constants so exact rational and `pi`-canceling conversions (`360 deg -> 1 turn`, `12 in -> 1 ft`) incur zero floating-point drift; functorized `QuantityFn (S : UNIT_SCALAR)` pre-instantiated as `Quantity` (`real`) and `ExactQuantity` (`Rational.t`); plus pure-core correlation/covariance-tracked **GUM `UncertainQuantity`** (unique source `var_id` sensitivity maps, Cholesky correlated inputs, zero `lib/math/realinf` dependency in core). |
| **D4** | **Standards, grammars, systems, contexts & constants** | Full **UCUM v2.1** (`c/s`, `c/i`, `{annotations}`, `[arbitrary]`, 21 special functions), **UDUNITS-2 / CF-Conventions** (log units + epoch-offset time axes bridged to `lib/calendar`), Human/Pint/Unicode/ASCII/`Pretty`/LaTeX/`siunitx` parser & formatter, declarative Pint-style registry DSL, 13 unit systems (SI 2019, CGS/ESU/EMU/Gaussian, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree, Planck, Typography/CSS, IEC binary), Pint/Astropy equivalency contexts (`Spectroscopy`, `Boltzmann`, `MassEnergy`, `Chemistry`, `GaussianEm`, custom), and complete **CODATA 2022** (~354 constants with uncertainties) + IAU 2015 nominal constants. |
| **D5** | **Dimensional analysis, simplification & core vectors** | Exact `Rational.t` **Buckingham Pi theorem** (canonical integer-cleared basis + user-chosen repeating variables), scaling-law exponent solver, symbolic formula homogeneity checker, dimension rank/independence & change-of-basis; smart simplification (`toBaseUnit`, `toReducedUnit`, `toPreferredUnit`, `toCompactPrefix`, `inSystem`, mixed-unit `decompose`/`compose`); plus lightweight unboxed `RealVector`-backed **`QuantityVec`** in core (zero `lib/tensor` dependency). |
| **D6** | **Package layering, core deps & upstream policy** | **Strictly additive (`0` edits to existing libraries, compiler plans, or `libhosts.sml`)**, `RuneOnly`, `Area: Science and engineering`: ultra-light core **`lib/units`** (`requires collections unicode rational pretty source calendar end` — intentionally omitting `lib/math/float` because `math/float` pulls in `lib/tensor`!) plus **4 optional sibling bridges**: `lib/units/tensor`, `lib/units/realinf`, `lib/units/relation`, and `lib/units/plot`. |
| **D7** | **`StaticQty` API ergonomics** | Single polymorphic concrete-phantom `'d qty` (linear/deltas) + `'d point` (affine absolute scales) across 38 standard SI/engineering dimension tags (`energy` statically distinct from `torque`, `temp point` statically distinct from `temp qty`), curated cross-dimension physics/engineering combinators, generative `StaticDimFn`/`StaticAffineFn` functors for user domains, and lossless `toDyn`/`fromDyn` bridges via `'d dim_tag` witnesses. |
| **D8** | **Data-table provenance & external oracles** | Demand-loaded pure-SML data tables with SHA-256 provenance comments (`phys_const_data.sml`, `ucum_data.sml`, `udunits_data.sml`) + 3-tier **`bin/rune-external unitsconf`** (Tier 1 offline UCUM/CODATA/NIST SP 811/CF/Buckingham-Pi/GUM KATs; Tier 2 live differential oracles against Python `pint`, `scipy.constants`, `uncertainties`, and `libudunits2` / R `units`; Tier 3 corpus hooks for official `ucum-essence.xml`, `UcumFunctionalTests.xml`, NIST `allascii.txt`, and Unidata UDUNITS-2 XML). |
| **D9** | **ISO 80000 quantity-kind enforcement policy** | **Safe-by-default `StrictKinds`:** distinct named kinds (`Angle` vs. `Plain`, `SolidAngle`, `Torque` vs. `Energy`, `Frequency` vs. `AngularVelocity` vs. `Activity`, `AbsorbedDose` vs. `EquivalentDose`, `CustomKind`) reject accidental cross-kind addition/conversion; `KindPlain` interops smoothly with compound products (`N*m -> J`); trig functions accept `Angle` (auto-converting `deg`/`rad`/`grad`/`turn`) or `Plain`; explicit `stripKind`/`castKind` + permissive `IgnoreKinds` policy for strict UCUM/UDUNITS commensurability checks. |
| **D10** | **Specification depth & verification discipline** | Full `astro.md`/`bio.md`-grade specification with live-verified verbatim `library.build` manifests and all 25 SML '97 public signatures, 16 MiB fixed-heap `lib/units/@bomb-bound` security proof, `UnitsRepl` (`REPL_LIBS`), `-O2 --count` benchmark suite, 6 standalone `RuneOnly` examples under `examples/units/`, and complete repository wiring checklist. |

---

## Status & Milestone DAG (`M0`–`M18`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote this roadmap to `docs/plans/lib/units.md` (all 5 manifests & 25 signatures already live-verified in scratch) | Owner approval | Planned |
| **M1** | **Foundation (`UnitError`, `UnitLimits`, `Dimension`):** `lib/units/{library.build,README.md}`, structured `SourcePos` diagnostics, pre-allocation & `IntInf` factor-bit DoS limits, extensible base dimensions, exact `Rational.t` exponent algebra, ISO 80000 `quantity_kind` rules (`StrictKinds` & `IgnoreKinds`), and QuickCheck group-axiom suite | M0 | Planned |
| **M2** | **Unit Values & Factor Algebra (`Unit`):** exact symbolic `(Rational.t * pi^p)` + empirical `(value, stdUnc)` factor arithmetic with `IntInf` bit-cap guards, all 24 SI (2022) + 8 IEC binary prefixes, linear/affine/logarithmic/special scales, compound term canonicalization, and `deltaOf`/`withKind`/`stripKind` | M1 | Planned |
| **M3** | **Registries, Systems & Contexts (`UnitRegistry`):** immutable persistent registry, all 13 built-in unit systems (SI, CGS/ESU/EMU/Gaussian, Imperial, US Customary, Nautical, Astro, Atomic, Planck, Typography, IEC), Pint/Astropy equivalency contexts (`Spectroscopy`, `Boltzmann`, `MassEnergy`, `Chemistry`, `GaussianEm`, custom), and declarative text definition parser with cycle detection | M2 | Planned |
| **M4** | **Conversion Engine & Simplification (`UnitConvert`):** linear, affine (Point vs. Delta), logarithmic, special, and context-aware conversion planner; `toBaseUnit`, `toReducedUnit`, `toPreferredUnit`, `toCompactPrefix`, `inSystem`; exact rational and floating-point compound mixed-unit `decompose`/`compose` | M3 | Planned |
| **M5** | **Dynamic Quantities & Functor Layer (`QuantityFn`, `Quantity`, `ExactQuantity`):** `UNIT_SCALAR` + `QUANTITY_POLY` + `QuantityFn`, pre-instantiated `Quantity` (`real`) and `ExactQuantity` (`Rational.t`), strict affine `point` vs. linear `t` enforcement, angle/dimensionless-checked elementary functions, and property tests | M4 | Planned |
| **M6** | **GUM Correlated Uncertainty & Core Bulk Vectors (`UncertainQuantity`, `QuantityVec`):** first-order sensitivity maps keyed by unique `var_id` (exact `x - x = 0`, `x / x = 1`), Cholesky `fromCorrelated`, empirical conversion-factor uncertainty propagation, PDG parenthesis formatting `1.234(56)`, and unboxed `RealVector`-backed `QuantityVec` with compensated reductions | M5 | Planned |
| **M7** | **Built-In Catalog & Complete CODATA 2022 (`SiUnits`, `PhysConst`, `phys_const_data.sml`):** ergonomic unit constants across all 13 systems, lossless `DateTime.duration` bridges (`lib/calendar`), SHA-256-verified demand-loaded NIST CODATA 2022 (~354 constants) + IAU 2012/2015 nominal constants, and CODATA self-consistency test suite | M5, M6 | Planned |
| **M8** | **Compile-Time Static Layer (`StaticQty`, `StaticDimFn`, `StaticAffineFn`):** concrete phantom `'d qty` & `'d point` across 38 dimension tags, curated physics/engineering combinators, generative user-dimension functors, `toDyn`/`fromDyn` bridges, and negative compile-error test suite under `tests/errors/` | M5, M7 | Planned |
| **M9** | **UCUM v2.1 Standard (`Ucum`, `ucum_data.sml`):** SHA-256-verified demand-loaded `ucum-essence.xml` table, case-sensitive (`c/s`) & case-insensitive (`c/i`) lexer/parser, `{annotations}`, `[arbitrary]` units, all 21 UCUM special non-linear functions, canonicalizer, and official UCUM Functional Test KATs | M4, M7 | Planned |
| **M10** | **UDUNITS-2 & CF-Conventions (`Udunits`, `udunits_data.sml`):** demand-loaded Unidata XML registry tables, UDUNITS-2 parser/formatter (`m s-1`, `degC`, `lg(re 1 mW)`), and CF-1.11 `"<unit> since <timestamp>"` epoch-referenced time axes across all 7 CF calendars (`Standard`, `ProlepticGregorian`, `Julian`, `NoLeap`, `AllLeap`, `360Day`) bridged to `lib/calendar` | M4, M7 | Planned |
| **M11** | **Human / Pint / Unicode / LaTeX / Pretty Codec (`UnitFormat`, `UnitsRepl`):** human/Pint expression parser (ASCII + UTF-8 superscripts/Greek/degree/angstrom, mixed units, uncertainty strings), ASCII/Unicode/LaTeX/`siunitx`/`Pretty` formatters, and `UnitsRepl` (`REPL_LIBS` + `tests/repl/library_units.{in,expected}`) | M6, M9, M10 | Planned |
| **M12** | **Dimensional Analysis Engine (`DimAnalysis`):** exact `Rational.t` Gaussian elimination & nullspace for Buckingham Pi theorem (default + user repeating variables), scaling-law exponent solver, symbolic `dim_expr` homogeneity/equation checker, rank/independence, and dimensional change-of-basis | M1, M7 | Planned |
| **M13** | **Tensor & Autograd Bridge (`lib/units/tensor`):** `UnitTensor` (`Tensor.f64`/`f32`/`c128`/`q_t`, broadcasting, `matmul`, `dot`, `einsum`, `solve`, `det`, `symEigen`) and `UnitAutograd` (unit-checked forward `Dual`/hyper-dual + reverse `Autograd.tape` gradients automatically computing derivative units) | M6, M7 | Planned |
| **M14** | **Certified Ball & Exact-Real Bridge (`lib/units/realinf`):** `UnitBall` over `RealBall.t`, `BigFloat.t`, `RealConst.pi`, and `RealInf.t` with certified arbitrary-precision `(rat * pi^p)` factor evaluation and CODATA 2022 `[val +/- k*unc]` ball enclosures | M6, M7 | Planned |
| **M15** | **DataFrame & Plotting Bridges (`lib/units/relation`, `lib/units/plot`):** `UnitRel` (column unit schemas, conversions, derived arithmetic columns, unit-aligned joins, CF/UDUNITS metadata) and `UnitPlot` (auto-converting series, `"Label (unit)"` axes, `UncertainQuantity` error bars, adaptive `Quantity.t -> Quantity.t` curves) | M6, M10, M11 | Planned |
| **M16** | **Unit, QuickCheck, Benchmarks & 16 MiB Fixed-Heap Bomb Proof (`tests/lib/units/*`, `lib/units/@bomb-bound`):** exhaustive unit/property suites across all 5 libraries, `-O2 --count` benchmarks (`tests/lib/units/bench.sml`), and `tests/runner/units-bomb-bound.sml` proving 10+ adversarial bombs rejected and 100k-element conversions / 50k-line registry loads handled inside 16 MiB heap | M8, M11, M12, M13, M14, M15 | Planned |
| **M17** | **3-Tier External Differential Conformance Runner (`bin/rune-external unitsconf`):** `tests/runner/unitsconf.sml` wired into `external-main.sml` running Tier 1 offline KATs (`--no-oracle`), Tier 2 live differential checks against Python `pint`, `scipy.constants`, `uncertainties`, and `libudunits2`/R `units` (`--require-oracles`), and Tier 3 corpus hooks (`--ucum-xml`, `--codata-file`, `--udunits-dir`) | M16 | Planned |
| **M18** | **6 Standalone Examples (`examples/units/`), `runedoc` Docs, CI Wiring & Final Sign-Off:** 6 `RuneOnly` examples in `exampleprojects.sml`, `README.md` headers, `Makefile` (`REPL_LIBS`, `DOCS_OVERVIEW`), `AGENTS.md`, `tests/runner/{components.tsv,tools.sml,external-main.sml}`, `make docs && make check-docs`, `test-repl`, `lib/units/@bomb-bound`, `unitsconf`, and `make check` | M17 | Planned |

```mermaid
flowchart TD
  M0["M0: Roadmap Promotion"]
  M1["M1: UnitError, UnitLimits, Dimension"]
  M2["M2: Unit (Symbolic Factors, Prefixes, Scales)"]
  M3["M3: UnitRegistry (13 Systems, Contexts, DSL)"]
  M4["M4: UnitConvert (Affine, Log, Mixed Decomp)"]
  M5["M5: QuantityFn, Quantity, ExactQuantity"]
  M6["M6: UncertainQuantity (GUM) & QuantityVec"]
  M7["M7: SiUnits & PhysConst (CODATA 2022 + IAU)"]
  M8["M8: StaticQty, StaticDimFn, StaticAffineFn"]
  M9["M9: Ucum (UCUM v2.1 + 21 Special Units)"]
  M10["M10: Udunits (UDUNITS-2 + CF Epoch Time)"]
  M11["M11: UnitFormat (Human/LaTeX/siunitx) & UnitsRepl"]
  M12["M12: DimAnalysis (Buckingham Pi & Solver)"]
  M13["M13: lib/units/tensor (UnitTensor + UnitAutograd)"]
  M14["M14: lib/units/realinf (UnitBall + RealInf)"]
  M15["M15: lib/units/relation & lib/units/plot"]
  M16["M16: QuickCheck, Benchmarks & 16 MiB Bomb-Bound"]
  M17["M17: bin/rune-external unitsconf (3-Tier Oracle)"]
  M18["M18: 6 Examples, runedoc, CI Wiring & Sign-Off"]

  M0 --> M1 --> M2 --> M3 --> M4 --> M5
  M5 --> M6
  M5 --> M7
  M6 --> M7
  M5 --> M8
  M7 --> M8
  M4 --> M9
  M7 --> M9
  M4 --> M10
  M7 --> M10
  M6 --> M11
  M9 --> M11
  M10 --> M11
  M1 --> M12
  M7 --> M12
  M6 --> M13
  M7 --> M13
  M6 --> M14
  M7 --> M14
  M6 --> M15
  M10 --> M15
  M11 --> M15
  M8 --> M16
  M11 --> M16
  M12 --> M16
  M13 --> M16
  M14 --> M16
  M15 --> M16
  M16 --> M17 --> M18
```

---

## Dependency Graph & Package Hygiene

All five libraries are strictly acyclic, `RuneOnly` (excluded from `tests/runner/libhosts.sml`, `make test-lib-hosts`, and `make check-cross`, per the 2026-12-20 policy in `AGENTS.md`), 100% pure Standard ML '97, 7-bit ASCII sources, zero `_prim`, zero C FFI, and **zero modifications** to any existing library or compiler build plan:

```text
lib/units (Area: Science and engineering, RuneOnly — ZERO tensor / math/float / graphics / sqlite / ffi deps)
  requires:
    collections unicode rational pretty source calendar
  end

lib/units/tensor (Area: Science and engineering, RuneOnly)
  requires:
    units rational tensor autograd math/float
  end

lib/units/realinf (Area: Science and engineering, RuneOnly)
  requires:
    units rational math/realinf
  end

lib/units/relation (Area: Science and engineering, RuneOnly)
  requires:
    units collections pretty relation
  end

lib/units/plot (Area: Science and engineering, RuneOnly)
  requires:
    units collections color geom2d draw viz plot
  end
```

### Key Architectural Hygiene Notes

1. **Why core `lib/units` intentionally omits `lib/math/float`:** In Rune's refactored math tree, `lib/math/float/library.build` has `requires collections tensor end`. Omitting `math/float` from core `lib/units` (using Basis `Math` for scalar transcendental functions and exact `Rational.t` Gaussian elimination for Buckingham Pi) keeps `lib/units` completely free of `lib/tensor` (BLAS/LAPACK), `lib/math/realinf`, `lib/relation`, and all graphics libraries.
2. **Strict Demand-Loading Discipline:** Every file across all five libraries lives inside `annotate "demand" in` with strictly one top-level `signature`, `structure`, or `functor` per file (verified live via `rune --basis-check`). A program using only `StaticQty` or `SiUnits` + `Quantity` never compiles `phys_const_data.sml`, `ucum_data.sml`, `udunits_data.sml`, `dim_analysis.sml`, or any sibling bridge.
3. **Compile-Time Safety Without SML '97 HM Traps (`D1`, `D7`):** Rather than encoding arbitrary dimension exponents as Hindley–Milner difference-pairs (which break on `mul (x, x)` via occurs-check failure and trigger top-level free type variables under the SML '97 value restriction), `StaticQty` uses concrete phantom types (`'d qty` and `'d point`) with zero runtime overhead. Verified live by `rune --typecheck-only`:
   - `StaticQty.add (StaticQty.meters 1.0, StaticQty.seconds 1.0)` -> compile-time error: `type constructor mismatch: StaticQty.length vs StaticQty.time`
   - `StaticQty.add (StaticQty.joules 10.0, StaticQty.newtonMeters 10.0)` -> compile-time error: `type constructor mismatch: StaticQty.energy vs StaticQty.torque`
   - `StaticQty.pointAdd (StaticQty.celsiusPoint 20.0, StaticQty.celsiusPoint 10.0)` -> compile-time error: `type constructor mismatch: StaticQty.qty vs StaticQty.point`

---

## External Library Parity & API Cross-Reference

Consolidates all `CAP-A053` Ubuntu/upstream equivalents into one coherent Rune stack:

| Capability | External Reference Ecosystems | Rune Module(s) |
|---|---|---|
| Runtime unit algebra, registries, systems, contexts, DSL | Python `pint`, `quantities`; Julia `Unitful.jl`; Perl `Math::Calc::Units` | `Dimension`, `Unit`, `UnitRegistry`, `UnitConvert`, `Quantity` |
| Exact rational & symbolic `pi` unit conversions | Julia `Unitful.jl` (rational factors), Haskell `dimensional` | `Unit.factor` (`ExactFactor {rat, piExp}`), `ExactQuantity` |
| Compile-time dimensional & affine Point/Delta safety | Rust `uom`, Haskell `dimensional`, C++ `mp-units` 2.0, Go `units` | `StaticQty`, `StaticDimFn`, `StaticAffineFn` |
| ISO 80000 quantity-kind safety (`Torque` vs `Energy`, `Gy` vs `Sv`) | C++ `mp-units` 2.0, VIM 3 / ISO 80000 | `Dimension.quantity_kind`, `Dimension.StrictKinds` / `IgnoreKinds` |
| UCUM v2.1 codes, annotations, arbitrary & 21 special units | Regenstrief `ucum-essence.xml`, HL7/FHIR UCUM, R `units` | `Ucum`, `ucum_data.sml` |
| UDUNITS-2 & CF-Conventions epoch-referenced time axes | Unidata C `libudunits2`, R `udunits2`/`units`, Python `cf-units` | `Udunits`, `udunits_data.sml` + `lib/calendar` |
| Complete CODATA 2022 + IAU 2015 physical constants | Python `scipy.constants`, NIST CODATA 2022, `astropy.constants` | `PhysConst`, `phys_const_data.sml` |
| Correlated GUM linear Gaussian uncertainty propagation | Python `uncertainties` + `pint`, Julia `Measurements.jl` | `UncertainQuantity` |
| Certified arbitrary-precision interval/ball quantities | Fredrik Johansson Arb + units (`lib/math/realinf`) | `lib/units/realinf` (`UnitBall`) |
| Exact Buckingham Pi & dimensional homogeneity solver | `pint.pi_theorem`, SymPy physics units | `DimAnalysis` |
| Unit-checked bulk arrays, N-D tensors & autodiff | NumPy + `pint`/`astropy.units`, PyTorch/JAX physical AD | `QuantityVec`, `lib/units/tensor` (`UnitTensor`, `UnitAutograd`) |
| Unit-tagged DataFrames & scientific plots | `pint-pandas`, `pint` + Matplotlib, R `units` + `ggplot2` | `lib/units/relation` (`UnitRel`), `lib/units/plot` (`UnitPlot`) |

---

## Data-Table Provenance & Demand-Loaded Pure-SML Tables

All three reference tables are embedded as pure-SML 7-bit ASCII demand-loaded modules with zero external file I/O at runtime, zero C FFI, and deterministic SHA-256 provenance comments + offline reproduction scripts under `tools/units/`:

| Internal Table Module | Upstream Normative Source | Approximate Size | Provenance & Verification |
|---|---|---|---|
| `lib/units/phys_const_data.sml` | NIST CODATA 2022 `allascii.txt` (~354 constants) + IAU 2012 B2 / IAU 2015 B3 | ~354 compact entries (~45 KiB SML) | Header records upstream URL, release date, and SHA-256 of `allascii.txt`; `unitsconf` verifies exact defining constants and 20+ exact CODATA identities (`R = N_A * k_B`, `F = N_A * e`, `alpha`, `sigma`, `R_inf`, `a_0`, `E_h`) |
| `lib/units/ucum_data.sml` | Regenstrief / NLM UCUM v2.1 `ucum-essence.xml` (~300 unit atoms, 24 SI + 8 IEC prefixes, 21 special functions) | ~330 compact entries (~55 KiB SML) | Header records SHA-256 of `ucum-essence.xml`; `unitsconf` validates against official `UcumFunctionalTests.xml` vectors |
| `lib/units/udunits_data.sml` | Unidata UDUNITS-2 `2.2.28` (`udunits2-{prefixes,base,derived,accepted,common}.xml`) | ~450 alias/unit entries (~40 KiB SML) | Header records SHA-256 of all 5 XML files; `unitsconf` differentially compares parsed dimensions, scale factors, and offsets against live `libudunits2` / R `units` |

---

## Library Build Manifests & Verbatim SML '97 Signatures

All **5 `library.build` manifests** and **25 public signatures** (`919` `val` specifications, 100% 7-bit ASCII) below were verified live in an isolated scratch harness against `RUNE_LINT=2 rune --basis-check` (`basis-check: OK (868 files)`) and `RUNE_LINT=2 rune --typecheck-only` (`0` errors, `0` warnings).

### Library Build Manifests (`5` Libraries)

#### 1. `lib/units/library.build`

```sml
(* Pure Standard ML '97 physical units, dimensional analysis, UCUM v2.1,
   UDUNITS-2 / CF-Conventions, CODATA 2022 constants, GUM uncertainty
   propagation, exact rational and concrete-phantom static quantities,
   and Buckingham Pi dimensional analysis (docs/plans/lib/units.md). *)
requires collections unicode rational pretty source calendar end
exports (signature UNIT_ERROR, structure UnitError,
         signature UNIT_LIMITS, structure UnitLimits,
         signature DIMENSION, structure Dimension,
         signature UNIT, structure Unit,
         signature UNIT_REGISTRY, structure UnitRegistry,
         signature UNIT_CONVERT, structure UnitConvert,
         signature UNIT_SCALAR, signature QUANTITY_POLY,
         functor QuantityFn, structure Quantity, structure ExactQuantity,
         signature UNCERTAIN_QUANTITY, structure UncertainQuantity,
         signature QUANTITY_VEC, structure QuantityVec,
         signature SI_UNITS, structure SiUnits,
         signature PHYS_CONST, structure PhysConst,
         signature STATIC_DIM_QTY, signature STATIC_AFFINE_QTY,
         signature STATIC_QTY,
         functor StaticDimFn, functor StaticAffineFn, structure StaticQty,
         signature UCUM, structure Ucum,
         signature UDUNITS, structure Udunits,
         signature UNIT_FORMAT, structure UnitFormat,
         signature DIM_ANALYSIS, structure DimAnalysis,
         signature UNITS_REPL, structure UnitsRepl)
annotate "demand" in
  unit_error_sig.sml
  unit_error.sml
  unit_limits_sig.sml
  unit_limits.sml
  dimension_sig.sml
  dimension.sml
  unit_sig.sml
  unit.sml
  unit_registry_sig.sml
  unit_registry.sml
  unit_convert_sig.sml
  unit_convert.sml
  unit_scalar_sig.sml
  quantity_poly_sig.sml
  quantity_fn.sml
  quantity.sml
  exact_quantity.sml
  uncertain_quantity_sig.sml
  uncertain_quantity.sml
  quantity_vec_sig.sml
  quantity_vec.sml
  si_units_sig.sml
  si_units.sml
  phys_const_data.sml
  phys_const_sig.sml
  phys_const.sml
  static_dim_qty_sig.sml
  static_affine_qty_sig.sml
  static_dim_fn.sml
  static_affine_fn.sml
  static_qty_sig.sml
  static_qty.sml
  ucum_data.sml
  ucum_sig.sml
  ucum.sml
  udunits_data.sml
  udunits_sig.sml
  udunits.sml
  unit_format_sig.sml
  unit_format.sml
  dim_analysis_sig.sml
  dim_analysis.sml
  units_repl_sig.sml
  units_repl.sml
end
```

#### 2. `lib/units/tensor/library.build`

```sml
(* Unit-checked N-dimensional tensors and forward/reverse automatic
   differentiation over `lib/units`, `lib/tensor`, `lib/autograd`, and
   `lib/math/float` (docs/plans/lib/units.md). *)
requires units rational tensor autograd math/float end
exports (signature UNIT_TENSOR, structure UnitTensor,
         signature UNIT_AUTOGRAD, structure UnitAutograd)
annotate "demand" in
  unit_tensor_sig.sml
  unit_tensor.sml
  unit_autograd_sig.sml
  unit_autograd.sml
end
```

#### 3. `lib/units/realinf/library.build`

```sml
(* Certified arbitrary-precision ball and exact-real physical quantities
   over `lib/units`, `lib/rational`, and `lib/math/realinf`
   (docs/plans/lib/units.md). *)
requires units rational math/realinf end
exports (signature UNIT_BALL, structure UnitBall)
annotate "demand" in
  unit_ball_sig.sml
  unit_ball.sml
end
```

#### 4. `lib/units/relation/library.build`

```sml
(* Unit-tagged columnar DataFrames and unit-aligned relational queries
   over `lib/units` and `lib/relation` (docs/plans/lib/units.md). *)
requires units collections pretty relation end
exports (signature UNIT_REL, structure UnitRel)
annotate "demand" in
  unit_rel_sig.sml
  unit_rel.sml
end
```

#### 5. `lib/units/plot/library.build`

```sml
(* Unit-aware scientific plotting, automatic axis unit conversion and
   labeling, and uncertainty error bars over `lib/units`, `lib/plot`, and
   `lib/viz` (docs/plans/lib/units.md). *)
requires units collections color geom2d draw viz plot end
exports (signature UNIT_PLOT, structure UnitPlot)
annotate "demand" in
  unit_plot_sig.sml
  unit_plot.sml
end
```

### Verbatim Public SML '97 Signatures (`25` Signatures, `919` `val` Specs)

#### 1. `lib/units/unit_error_sig.sml` (`UNIT_ERROR`)

```sml
(* Structured diagnostic error taxonomy, source spans, and caret-underlined
   formatting shared across `lib/units` and all sibling bridge libraries.

   Area: Science and engineering *)
signature UNIT_ERROR =
sig
  (* Machine-readable classification of unit, dimensional, parser, and resource errors. *)
  datatype code =
      DimensionMismatch    (* Incompatible physical dimensions in addition, comparison, or conversion. *)
    | KindMismatch         (* Incompatible ISO 80000 quantity kinds (e.g., Torque vs Energy, Gy vs Sv). *)
    | AffineScaleError     (* Disallowed affine operation such as adding two temperature points or scaling a point. *)
    | LogScaleError        (* Invalid logarithmic or non-linear scale operation or non-positive domain input. *)
    | UnknownUnit          (* Unrecognized unit symbol, alias, prefix, or constant identifier. *)
    | ParseError           (* Syntax error in UCUM, UDUNITS-2, human unit expression, or registry DSL. *)
    | CyclicDefinition     (* Circular unit or alias definition detected while loading a registry. *)
    | NonExactConversion   (* Exact rational operation attempted on an empirical or irrational conversion factor. *)
    | SingularSystem       (* Inconsistent or degenerate dimensional-analysis system. *)
    | Overflow             (* Numeric overflow, non-finite IEEE-754 result, or division by zero. *)
    | LimitExceeded        (* Pre-allocation or parse resource cap in `UnitLimits.t` exceeded. *)
    | InvalidArgument      (* Out-of-range parameter, empty sequence, or mismatched vector/tensor length. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type detail = {
    code : code,
    message : string,
    span : SourcePos.span option,
    context : string option
  }

  (* Unified exception raised across `lib/units` and `lib/units/*`. *)
  exception Error of detail

  (* `codeToString c` renders `c` as a stable ASCII error code identifier. *)
  val codeToString : code -> string

  (* `make {code, message, span, context}` constructs a `detail` record. *)
  val make : {
    code : code,
    message : string,
    span : SourcePos.span option,
    context : string option
  } -> detail

  (* `fail (code, message)` raises `Error` with `span = NONE` and `context = NONE`. *)
  val fail : code * string -> 'a

  (* `failAt (code, span, message)` raises `Error` annotated with source `span`. *)
  val failAt : code * SourcePos.span * string -> 'a

  (* `format d` renders `d` as a single human-readable diagnostic line. *)
  val format : detail -> string

  (* `formatWithSource (src, d)` renders `d` with the offending source line and caret underline when `#span d` is present. *)
  val formatWithSource : string * detail -> string

  (* `toSourceDiagnostic d` converts `d` to a `code SourcePos.diagnostic` using `SourcePos.emptySpan` when `#span d` is `NONE`. *)
  val toSourceDiagnostic : detail -> code SourcePos.diagnostic
end
```

#### 2. `lib/units/unit_limits_sig.sml` (`UNIT_LIMITS`)

```sml
(* Unified pre-allocation, parser, rational-growth, and matrix-size DoS
   limits shared across all parsers, registries, and solvers in `lib/units`.

   Area: Science and engineering *)
signature UNIT_LIMITS =
sig
  (* Resource bounds enforced before allocating or iterating on untrusted inputs. *)
  type t = {
    maxInputBytes : int,      (* Maximum UTF-8 byte length of a unit expression or definition source. *)
    maxTokens : int,          (* Maximum lexer tokens accepted per unit expression. *)
    maxDepth : int,           (* Maximum parenthesized nesting or recursive definition depth. *)
    maxTerms : int,           (* Maximum distinct unit or dimension factors in a compound expression. *)
    maxExponentNum : int,     (* Maximum absolute numerator of a rational dimension or unit exponent. *)
    maxExponentDen : int,     (* Maximum denominator of a rational dimension or unit exponent. *)
    maxFactorBits : int,      (* Maximum bit length of `IntInf` numerators/denominators in exact unit factors. *)
    maxRegistryUnits : int,   (* Maximum total unit definitions permitted in one `UnitRegistry.t`. *)
    maxDefinitionLines : int, (* Maximum lines accepted by `UnitRegistry.loadDefinitions`. *)
    maxPiVars : int,          (* Maximum physical variables accepted by `DimAnalysis.buckinghamPi`. *)
    maxVecLen : int           (* Maximum element count accepted by `QuantityVec` constructors. *)
  }

  (* Generous production defaults (`maxInputBytes = 1048576`, `maxTokens = 8192`, `maxDepth = 64`, `maxFactorBits = 4096`). *)
  val default : t

  (* Tight limits suitable for untrusted network or user-supplied unit strings (`maxInputBytes = 4096`, `maxDepth = 16`, `maxFactorBits = 512`). *)
  val strict : t

  (* `validate lim` verifies that every field of `lim` is strictly positive; raises `UnitError.Error` with `InvalidArgument` otherwise. *)
  val validate : t -> unit
end
```

#### 3. `lib/units/dimension_sig.sml` (`DIMENSION`)

```sml
(* Extensible physical dimensions over exact `Rational.t` exponents paired
   with safe-by-default ISO 80000 quantity-kind tags.

   Supports the seven SI base dimensions, `Information`, arbitrary user-defined
   base dimensions, exact rational exponents (such as `Hz^(-1/2)` and
   CGS-Gaussian fractional exponents), and quantity-kind discrimination
   (e.g., `Torque` vs `Energy`, `Angle` vs `Plain`, `Frequency` vs `Activity`,
   `AbsorbedDose` vs `EquivalentDose`).

   Area: Science and engineering *)
signature DIMENSION =
sig
  (* Fundamental orthogonal base dimension. *)
  datatype base_dim =
      Length            (* SI length `L` (metre). *)
    | Mass              (* SI mass `M` (kilogram). *)
    | Time              (* SI time `T` (second). *)
    | Current           (* SI electric current `I` (ampere). *)
    | Temperature       (* SI thermodynamic temperature `Theta` (kelvin). *)
    | Amount            (* SI amount of substance `N` (mole). *)
    | LuminousIntensity (* SI luminous intensity `J` (candela). *)
    | Information       (* Information entropy / data capacity `Info` (bit). *)
    | Custom of string  (* User-defined orthogonal base dimension (e.g., `"Currency"`, `"Pixel"`). *)

  (* ISO 80000 / VIM quantity-kind tag distinguishing dimensionally identical quantities. *)
  datatype quantity_kind =
      KindPlain           (* Generic untagged dimension compatible with compound products such as `N*m -> J`. *)
    | KindAngle           (* Plane angle (`rad`, `deg`, `arcsec`, `turn`). *)
    | KindSolidAngle      (* Solid angle (`sr`, `deg^2`). *)
    | KindTorque          (* Moment of force / torque (`N*m`), distinct from `KindEnergy`. *)
    | KindEnergy          (* Work, heat, or energy (`J`, `eV`, `cal`, `Btu`). *)
    | KindFrequency       (* Periodic frequency (`Hz`), distinct from `KindAngularVelocity` and `KindActivity`. *)
    | KindAngularVelocity (* Angular rate (`rad/s`, `rpm`). *)
    | KindActivity        (* Radionuclide activity (`Bq`, `Ci`). *)
    | KindAbsorbedDose    (* Ionizing radiation absorbed dose (`Gy`, `rad_dose`). *)
    | KindEquivalentDose  (* Ionizing radiation equivalent/effective dose (`Sv`, `rem`). *)
    | KindLogRatio        (* Logarithmic level/ratio (`dB`, `Np`, `B`, `pH`). *)
    | KindCustom of string (* Domain-specific user quantity kind. *)

  (* Enforcement policy for quantity-kind checks in comparisons and conversions. *)
  datatype kind_policy =
      StrictKinds (* Reject operations mixing two distinct named kinds while allowing `KindPlain` interop. *)
    | IgnoreKinds (* Compare underlying base-dimension exponent vectors only (UCUM / UDUNITS-2 mode). *)

  (* Canonical physical dimension mapping each non-zero `base_dim` to a `Rational.t` exponent plus a `quantity_kind`. *)
  type t

  (* ---- Standard Base & Derived Dimensions ---- *)

  (* Dimensionless unity (`1`, `KindPlain`). *)
  val one : t

  (* SI base dimension of length (`L`). *)
  val length : t

  (* SI base dimension of mass (`M`). *)
  val mass : t

  (* SI base dimension of time (`T`). *)
  val time : t

  (* SI base dimension of electric current (`I`). *)
  val current : t

  (* SI base dimension of thermodynamic temperature (`Theta`). *)
  val temperature : t

  (* SI base dimension of amount of substance (`N`). *)
  val amount : t

  (* SI base dimension of luminous intensity (`J`). *)
  val luminousIntensity : t

  (* Base dimension of information capacity (`Info`). *)
  val information : t

  (* Dimensionless plane angle (`1`, `KindAngle`). *)
  val angle : t

  (* Dimensionless solid angle (`1`, `KindSolidAngle`). *)
  val solidAngle : t

  (* Derived area (`L^2`). *)
  val area : t

  (* Derived volume (`L^3`). *)
  val volume : t

  (* Derived velocity (`L * T^-1`). *)
  val velocity : t

  (* Derived acceleration (`L * T^-2`). *)
  val acceleration : t

  (* Derived force (`M * L * T^-2`). *)
  val force : t

  (* Derived energy (`M * L^2 * T^-2`, `KindEnergy`). *)
  val energy : t

  (* Derived torque (`M * L^2 * T^-2`, `KindTorque`). *)
  val torque : t

  (* Derived power (`M * L^2 * T^-3`). *)
  val power : t

  (* Derived pressure or stress (`M * L^-1 * T^-2`). *)
  val pressure : t

  (* Derived periodic frequency (`T^-1`, `KindFrequency`). *)
  val frequency : t

  (* Derived angular velocity (`T^-1`, `KindAngularVelocity`). *)
  val angularVelocity : t

  (* Derived radionuclide activity (`T^-1`, `KindActivity`). *)
  val activity : t

  (* Derived electric charge (`I * T`). *)
  val charge : t

  (* Derived electric potential / voltage (`M * L^2 * T^-3 * I^-1`). *)
  val voltage : t

  (* Derived electric resistance (`M * L^2 * T^-3 * I^-2`). *)
  val resistance : t

  (* Derived electric conductance (`M^-1 * L^-2 * T^3 * I^2`). *)
  val conductance : t

  (* Derived electric capacitance (`M^-1 * L^-2 * T^4 * I^2`). *)
  val capacitance : t

  (* Derived inductance (`M * L^2 * T^-2 * I^-2`). *)
  val inductance : t

  (* Derived magnetic flux (`M * L^2 * T^-2 * I^-1`). *)
  val magneticFlux : t

  (* Derived magnetic flux density (`M * T^-2 * I^-1`). *)
  val magneticField : t

  (* Derived mass density (`M * L^-3`). *)
  val density : t

  (* Derived linear momentum (`M * L * T^-1`). *)
  val momentum : t

  (* Derived dynamic viscosity (`M * L^-1 * T^-1`). *)
  val dynamicViscosity : t

  (* Derived entropy / heat capacity (`M * L^2 * T^-2 * Theta^-1`). *)
  val entropy : t

  (* Derived absorbed radiation dose (`L^2 * T^-2`, `KindAbsorbedDose`). *)
  val absorbedDose : t

  (* Derived equivalent radiation dose (`L^2 * T^-2`, `KindEquivalentDose`). *)
  val equivalentDose : t

  (* ---- Constructors & Kind Tagging ---- *)

  (* `base b` creates the unit-exponent dimension for base dimension `b` with `KindPlain`. *)
  val base : base_dim -> t

  (* `fromExponents exps` builds a dimension with `KindPlain` from `(base_dim, Rational.t)` pairs, summing duplicates and dropping zero exponents. *)
  val fromExponents : (base_dim * Rational.t) list -> t

  (* `withKind (k, d)` returns `d` tagged with quantity kind `k`. *)
  val withKind : quantity_kind * t -> t

  (* `stripKind d` resets the quantity kind of `d` to `KindPlain`. *)
  val stripKind : t -> t

  (* ---- Algebra ---- *)

  (* `mul (a, b)` multiplies dimensions `a` and `b` by adding base exponents and combining compatible kinds. *)
  val mul : t * t -> t

  (* `divOp (a, b)` divides dimension `a` by `b` by subtracting base exponents. *)
  val divOp : t * t -> t

  (* `inv d` negates every base exponent of `d`. *)
  val inv : t -> t

  (* `pow (d, n)` raises `d` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (d, q)` raises `d` to exact rational power `q`, checking `UnitLimits.default` exponent bounds. *)
  val powRat : t * Rational.t -> t

  (* `powRatWith lim (d, q)` raises `d` to exact rational power `q` enforcing `lim`. *)
  val powRatWith : UnitLimits.t -> t * Rational.t -> t

  (* ---- Inspection, Comparison & Formatting ---- *)

  (* `exponents d` returns the canonically sorted list of non-zero `(base_dim, Rational.t)` exponents of `d`. *)
  val exponents : t -> (base_dim * Rational.t) list

  (* `exponentOf (d, b)` returns the exact rational exponent of `b` in `d` (`Rational.zero` if absent). *)
  val exponentOf : t * base_dim -> Rational.t

  (* `kind d` returns the `quantity_kind` tag of `d`. *)
  val kind : t -> quantity_kind

  (* `isDimensionless d` returns `true` iff all base exponents of `d` are zero (regardless of kind). *)
  val isDimensionless : t -> bool

  (* `isPlainDimensionless d` returns `true` iff `d` is dimensionless and has `KindPlain`. *)
  val isPlainDimensionless : t -> bool

  (* `isAngle d` returns `true` iff `d` is dimensionless with `KindAngle` or `KindPlain`. *)
  val isAngle : t -> bool

  (* `equal (a, b)` tests exact equality of both exponent maps and `quantity_kind` tags. *)
  val equal : t * t -> bool

  (* `sameExponents (a, b)` tests equality of base-dimension exponent maps ignoring `quantity_kind`. *)
  val sameExponents : t * t -> bool

  (* `compatible (a, b)` tests whether `a` and `b` are compatible under `StrictKinds`. *)
  val compatible : t * t -> bool

  (* `compatibleWith policy (a, b)` tests dimensional and kind compatibility under `policy`. *)
  val compatibleWith : kind_policy -> t * t -> bool

  (* `compareBase (a, b)` gives a deterministic total order on `base_dim`. *)
  val compareBase : base_dim * base_dim -> order

  (* `compareKind (a, b)` gives a deterministic total order on `quantity_kind`. *)
  val compareKind : quantity_kind * quantity_kind -> order

  (* `compare (a, b)` gives a deterministic total order on `Dimension.t`. *)
  val compare : t * t -> order

  (* `baseToString b` formats `b` in canonical ASCII (`"L"`, `"M"`, `"T"`, `"I"`, `"Theta"`, `"N"`, `"J"`, `"Info"`, or custom name). *)
  val baseToString : base_dim -> string

  (* `kindToString k` formats `k` as a human-readable ASCII identifier. *)
  val kindToString : quantity_kind -> string

  (* `toString d` formats `d` in canonical ASCII dimensional notation (e.g., `"[M * L^2 * T^-2] (Energy)"`). *)
  val toString : t -> string
end
```

#### 4. `lib/units/unit_sig.sml` (`UNIT`)

```sml
(* Physical unit values with exact symbolic `(Rational.t * pi^p)` and empirical
   conversion factors, SI/IEC prefixes, compound unit terms, affine offset
   scales, logarithmic scales, and UCUM special non-linear scale transforms.

   Area: Science and engineering *)
signature UNIT =
sig
  (* Exact symbolic or empirical linear scale factor relative to coherent base units. *)
  datatype factor =
      ExactFactor of {
        rat : Rational.t,   (* Exact rational multiplier (> 0). *)
        piExp : Rational.t  (* Exact rational exponent of `pi` (e.g., `1` for `deg = pi/180 rad`). *)
      }
    | MeasuredFactor of {
        value : real,       (* Empirically determined positive scale factor in base units. *)
        stdUnc : real       (* Non-negative 1-sigma standard uncertainty in base units. *)
      }

  (* Metric SI (10^n) or IEC binary (2^n) scaling prefix. *)
  type prefix = {
    name : string,          (* Full lowercase English name (e.g., `"kilo"`, `"kibi"`). *)
    symbol : string,        (* Canonical ASCII symbol (e.g., `"k"`, `"u"`, `"Ki"`). *)
    unicodeSymbol : string, (* UTF-8 display symbol (e.g., `"k"`, Greek mu, `"Ki"`). *)
    ucumCode : string,      (* UCUM case-sensitive prefix code (e.g., `"k"`, `"u"`, `"Ki"`). *)
    base : int,             (* `10` for SI prefixes or `2` for IEC binary prefixes. *)
    exponent : int          (* Integer power of `base` (`~30..30` for SI, `10..80` for IEC). *)
  }

  (* Scale transformation kind linking a unit's numeric value to coherent linear base units. *)
  datatype scale =
      ScaleLinear                                                      (* Proportional linear scale `x_base = factor * x`. *)
    | ScaleAffine of {offset : factor}                                 (* Affine offset scale `x_base = factor * x + offset` (e.g., `degC`, `degF`). *)
    | ScaleLog of {base : real, refFactor : factor, multiplier : real} (* Logarithmic scale `x_base = ref * base^(x / multiplier)` (e.g., `dB`, `dBm`, `Np`). *)
    | ScaleSpecial of {
        id : string,                                                   (* Canonical special-scale identifier (e.g., `"ucum:pH"`, `"ucum:degRe"`). *)
        name : string,                                                 (* Human-readable description of the non-linear transform. *)
        toLinear : real -> real,                                       (* Forward map from special scale reading to linear base units. *)
        fromLinear : real -> real                                      (* Inverse map from linear base units to special scale reading. *)
      }

  (* Single symbolic factor inside a compound unit expression. *)
  type term = {
    symbol : string,
    prefix : prefix option,
    exp : Rational.t
  }

  (* Immutable physical unit value carrying dimension, symbolic factor, scale, and display terms. *)
  type t

  (* ---- Factor Algebra ---- *)

  (* Exact unity factor (`1 * pi^0`). *)
  val factorOne : factor

  (* `factorFromInt n` creates an exact positive integer factor; raises `UnitError.Error` (`InvalidArgument`) if `n <= 0`. *)
  val factorFromInt : int -> factor

  (* `factorFromRational q` creates an exact positive rational factor; raises `UnitError.Error` (`InvalidArgument`) if `q <= 0`. *)
  val factorFromRational : Rational.t -> factor

  (* `factorFromPi (rat, piExp)` creates exact symbolic factor `rat * pi^piExp`. *)
  val factorFromPi : Rational.t * Rational.t -> factor

  (* `factorMeasured (value, stdUnc)` creates an empirical conversion factor with 1-sigma uncertainty `stdUnc >= 0`. *)
  val factorMeasured : real * real -> factor

  (* `factorMul (a, b)` multiplies two conversion factors, preserving exactness whenever both operands are exact. *)
  val factorMul : factor * factor -> factor

  (* `factorDiv (a, b)` divides factor `a` by `b`, cancelling exact rational and `pi` powers whenever possible. *)
  val factorDiv : factor * factor -> factor

  (* `factorInv a` computes `1 / a`. *)
  val factorInv : factor -> factor

  (* `factorPow (a, n)` raises factor `a` to integer power `n`. *)
  val factorPow : factor * int -> factor

  (* `factorPowRat (a, q)` raises factor `a` to rational power `q`, preserving exactness when exact roots exist. *)
  val factorPowRat : factor * Rational.t -> factor

  (* `factorToReal a` evaluates `a` as an IEEE-754 binary64 `real`. *)
  val factorToReal : factor -> real

  (* `factorToRationalOpt a` returns `SOME q` iff `a` is an exact rational with `piExp = 0`. *)
  val factorToRationalOpt : factor -> Rational.t option

  (* `factorStdUnc a` returns the 1-sigma standard uncertainty of `a` (`0.0` for exact factors). *)
  val factorStdUnc : factor -> real

  (* `factorIsExact a` returns `true` iff `a` is an `ExactFactor`. *)
  val factorIsExact : factor -> bool

  (* ---- Prefix Catalog ---- *)

  (* All 24 official 2022 SI decimal prefixes (`quecto` `10^-30` through `quetta` `10^30`). *)
  val siPrefixes : prefix list

  (* All 8 official IEC 80000-13 binary prefixes (`kibi` `2^10` through `quebi` `2^80`). *)
  val iecPrefixes : prefix list

  (* `prefixFactor p` returns the exact `Rational.t` multiplier of prefix `p`. *)
  val prefixFactor : prefix -> Rational.t

  (* `lookupPrefix s` looks up an SI or IEC prefix by symbol, Unicode symbol, UCUM code, or name. *)
  val lookupPrefix : string -> prefix option

  (* ---- Unit Constructors & Modifiers ---- *)

  (* Dimensionless unity unit (`1`). *)
  val dimensionless : t

  (* `baseUnit {name, symbol, dim}` creates a coherent linear base unit with factor `1` for `dim`. *)
  val baseUnit : {name : string, symbol : string, dim : Dimension.t} -> t

  (* `derived {name, symbol, factor, dim}` creates a linear derived unit `symbol = factor * base(dim)`. *)
  val derived : {name : string, symbol : string, factor : factor, dim : Dimension.t} -> t

  (* `withPrefix (p, u)` applies SI or IEC prefix `p` to linear unit `u`; raises `UnitError.Error` (`AffineScaleError` or `LogScaleError`) on non-linear units. *)
  val withPrefix : prefix * t -> t

  (* `withAffine {name, symbol, factor, offset, dim}` creates an affine offset unit such as `degC` or `degF`. *)
  val withAffine : {name : string, symbol : string, factor : factor, offset : factor, dim : Dimension.t} -> t

  (* `withLog {name, symbol, base, refFactor, multiplier, dim}` creates a logarithmic unit such as `dB`, `dBm`, or `Np`. *)
  val withLog : {
    name : string,
    symbol : string,
    base : real,
    refFactor : factor,
    multiplier : real,
    dim : Dimension.t
  } -> t

  (* `withSpecial {name, symbol, id, dim, toLinear, fromLinear}` creates a UCUM-style non-linear special unit. *)
  val withSpecial : {
    name : string,
    symbol : string,
    id : string,
    dim : Dimension.t,
    toLinear : real -> real,
    fromLinear : real -> real
  } -> t

  (* `withKind (k, u)` retags the quantity kind of `u` to `k`. *)
  val withKind : Dimension.quantity_kind * t -> t

  (* `stripKind u` resets the quantity kind of `u` to `Dimension.KindPlain`. *)
  val stripKind : t -> t

  (* `deltaOf u` returns the linear relative/delta unit corresponding to affine unit `u` (identity on linear units). *)
  val deltaOf : t -> t

  (* ---- Compound Unit Algebra ---- *)

  (* `mul (a, b)` multiplies linear units `a` and `b`; raises `UnitError.Error` on affine/log/special operands. *)
  val mul : t * t -> t

  (* `divOp (a, b)` divides linear unit `a` by `b`; raises `UnitError.Error` on affine/log/special operands. *)
  val divOp : t * t -> t

  (* `inv u` returns `1 / u` for linear unit `u`. *)
  val inv : t -> t

  (* `pow (u, n)` raises linear unit `u` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (u, q)` raises linear unit `u` to exact rational power `q`. *)
  val powRat : t * Rational.t -> t

  (* `powRatWith lim (u, q)` raises linear unit `u` to exact rational power `q` enforcing `lim`. *)
  val powRatWith : UnitLimits.t -> t * Rational.t -> t

  (* ---- Inspection & Comparison ---- *)

  (* `name u` returns the human-readable name of `u`. *)
  val name : t -> string

  (* `symbol u` returns the canonical ASCII symbol of `u`. *)
  val symbol : t -> string

  (* `dimension u` returns the physical `Dimension.t` of `u`. *)
  val dimension : t -> Dimension.t

  (* `kind u` returns the ISO 80000 `Dimension.quantity_kind` of `u`. *)
  val kind : t -> Dimension.quantity_kind

  (* `factor u` returns the linear conversion factor of `u` relative to coherent base units. *)
  val factor : t -> factor

  (* `scale u` returns the scale transformation descriptor of `u`. *)
  val scale : t -> scale

  (* `terms u` returns the symbolic factor breakdown of `u`. *)
  val terms : t -> term list

  (* `isLinear u` returns `true` iff `scale u = ScaleLinear`. *)
  val isLinear : t -> bool

  (* `isAffine u` returns `true` iff `scale u` is `ScaleAffine`. *)
  val isAffine : t -> bool

  (* `isLog u` returns `true` iff `scale u` is `ScaleLog`. *)
  val isLog : t -> bool

  (* `isSpecial u` returns `true` iff `scale u` is `ScaleSpecial`. *)
  val isSpecial : t -> bool

  (* `isDimensionless u` returns `true` iff `Dimension.isDimensionless (dimension u)`. *)
  val isDimensionless : t -> bool

  (* `isCompatible (a, b)` tests whether `a` and `b` are convertible under `Dimension.StrictKinds`. *)
  val isCompatible : t * t -> bool

  (* `isCompatibleWith policy (a, b)` tests whether `a` and `b` are convertible under `policy`. *)
  val isCompatibleWith : Dimension.kind_policy -> t * t -> bool

  (* `sameUnit (a, b)` tests whether `a` and `b` have identical dimension, factor, scale, and terms. *)
  val sameUnit : t * t -> bool

  (* `sameMagnitude (a, b)` tests whether `a` and `b` represent the same physical unit scale (ignoring display aliases). *)
  val sameMagnitude : t * t -> bool

  (* `compare (a, b)` gives a deterministic total order on `Unit.t`. *)
  val compare : t * t -> order
end
```

#### 5. `lib/units/unit_registry_sig.sml` (`UNIT_REGISTRY`)

```sml
(* Immutable persistent unit registries, unit systems (SI, CGS/Gaussian/ESU/EMU,
   Imperial, US Customary, Astronomical, Atomic, Planck, Typography, IEC),
   Pint/Astropy-style domain equivalency contexts, and declarative registry DSL.

   Area: Science and engineering *)
signature UNIT_REGISTRY =
sig
  (* Built-in or user-named coherent unit system. *)
  datatype system =
      Si                      (* 2019 SI (m, kg, s, A, K, mol, cd). *)
    | Cgs                     (* Mechanical CGS (cm, g, s). *)
    | CgsEsu                  (* Electrostatic CGS (statC, statV, statA). *)
    | CgsEmu                  (* Electromagnetic CGS (abC, abV, abA, G, Oe). *)
    | CgsGaussian             (* Symmetric Gaussian CGS electromagnetic system. *)
    | Imperial                (* British Imperial system (ft, lb, UK gal). *)
    | UsCustomary             (* US Customary system (ft, lb, US gal, degF). *)
    | Nautical                (* Nautical navigation system (nmi, kt, fathom). *)
    | Astronomical            (* Astronomical units (AU, pc, M_sun, L_sun, Jy). *)
    | Atomic                  (* Hartree atomic units (a_0, m_e, hbar, e, E_h). *)
    | Planck                  (* Planck natural units (l_P, m_P, t_P, T_P). *)
    | Typography              (* Print and CSS typography units (pt, pc, px, in, mm). *)
    | IecBinary               (* IEC 80000-13 binary information units (bit, B, KiB..QiB). *)
    | CustomSystem of string  (* User-registered unit system. *)

  (* Single bidirectional cross-dimension equivalency transformation inside a `context`. *)
  type equivalency_rule = {
    name : string,
    srcDim : Dimension.t,
    dstDim : Dimension.t,
    forward : real -> real,
    backward : real -> real
  }

  (* Named collection of explicit domain-specific dimension equivalencies (never applied implicitly). *)
  type context

  (* Immutable persistent unit, alias, prefix, preferred-unit, and system registry. *)
  type t

  (* ---- Built-In Registries ---- *)

  (* Complete default registry preloaded with SI, CGS, Imperial, US Customary, Astro, Atomic, Planck, Typography, and IEC units. *)
  val default : t

  (* Empty registry containing only dimensionless unity and no prefixes or aliases. *)
  val empty : t

  (* Minimal coherent SI 2019 registry (7 base units, 22 coherent derived units, 24 SI prefixes). *)
  val minimalSi : t

  (* ---- Limits & Configuration ---- *)

  (* `limits reg` returns the `UnitLimits.t` enforced by `reg`. *)
  val limits : t -> UnitLimits.t

  (* `withLimits lim reg` returns a copy of `reg` enforcing `lim`. *)
  val withLimits : UnitLimits.t -> t -> t

  (* ---- Programmatic Registration (Pure / Persistent) ---- *)

  (* `registerBaseDim (name, baseUnit, reg)` adds a custom orthogonal base dimension and its coherent unit to `reg`. *)
  val registerBaseDim : string * Unit.t * t -> t

  (* `registerUnit {unit, aliases, prefixable} reg` registers `unit` with optional alias spellings and SI/IEC prefix eligibility. *)
  val registerUnit : {
    unit : Unit.t,
    aliases : string list,
    prefixable : bool
  } -> t -> t

  (* `registerAlias (alias, targetSymbol, reg)` binds `alias` to the unit currently named `targetSymbol`. *)
  val registerAlias : string * string * t -> t

  (* `registerPrefix (p, reg)` adds custom scaling prefix `p` to `reg`. *)
  val registerPrefix : Unit.prefix * t -> t

  (* `registerPreferred (u, reg)` designates `u` as the preferred display unit for `Unit.dimension u` in `reg`. *)
  val registerPreferred : Unit.t * t -> t

  (* `registerSystem (sys, baseUnits, reg)` associates coherent base units with `sys` in `reg`. *)
  val registerSystem : system * Unit.t list * t -> t

  (* `loadDefinitions {sourceName, text} reg` parses declarative Pint-style unit/prefix/alias/dimension lines into `reg`.

     Raises: `UnitError.Error` with `ParseError`, `CyclicDefinition`, or `LimitExceeded` carrying `SourcePos.span`. *)
  val loadDefinitions : {sourceName : string option, text : string} -> t -> t

  (* ---- Lookup & Introspection ---- *)

  (* `lookup (reg, nameOrSymbol)` finds an exact unit or alias match in `reg` without prefix decomposition. *)
  val lookup : t * string -> Unit.t option

  (* `lookupWithPrefix (reg, nameOrSymbol)` resolves `nameOrSymbol` as an exact unit or as `prefix + prefixable unit`. *)
  val lookupWithPrefix : t * string -> Unit.t option

  (* `preferredFor (reg, dim)` returns the preferred display unit registered for `dim`, if any. *)
  val preferredFor : t * Dimension.t -> Unit.t option

  (* `systemBaseUnits (reg, sys)` returns the ordered coherent base units registered for `sys`. *)
  val systemBaseUnits : t * system -> Unit.t list

  (* `allUnits reg` returns all registered canonical units in deterministic sorted order. *)
  val allUnits : t -> Unit.t list

  (* `allAliases reg` returns all `(alias, canonicalSymbol)` bindings in deterministic sorted order. *)
  val allAliases : t -> (string * string) list

  (* `unitCount reg` returns the number of registered canonical units in `reg`. *)
  val unitCount : t -> int

  (* `systemToString sys` formats `sys` as a human-readable ASCII identifier. *)
  val systemToString : system -> string

  (* ---- Built-In & Custom Equivalency Contexts ---- *)

  (* `spectroscopy ()` creates the wavelength <-> frequency <-> wavenumber <-> photon-energy equivalency context (`c`, `h`). *)
  val spectroscopy : unit -> context

  (* `boltzmann ()` creates the thermodynamic temperature <-> thermal energy (`E = k_B * T`) context. *)
  val boltzmann : unit -> context

  (* `massEnergy ()` creates the relativistic mass <-> energy (`E = m * c^2`) context. *)
  val massEnergy : unit -> context

  (* `chemistry {molarMassKgPerMol}` creates the amount (`mol`) <-> mass (`kg`) equivalency context for a substance of given molar mass. *)
  val chemistry : {molarMassKgPerMol : real} -> context

  (* `gaussianEm ()` creates the SI <-> CGS-Gaussian/ESU/EMU electromagnetic quantity equivalency context. *)
  val gaussianEm : unit -> context

  (* `customContext {name, rules}` builds a custom equivalency context from explicit bidirectional rules. *)
  val customContext : {name : string, rules : equivalency_rule list} -> context

  (* `composeContexts (name, ctxs)` merges multiple equivalency contexts in priority order. *)
  val composeContexts : string * context list -> context

  (* `contextName ctx` returns the descriptive name of `ctx`. *)
  val contextName : context -> string

  (* `contextRules ctx` returns the equivalency rules contained in `ctx`. *)
  val contextRules : context -> equivalency_rule list
end
```

#### 6. `lib/units/unit_convert_sig.sml` (`UNIT_CONVERT`)

```sml
(* Unit conversion planning and execution across linear, affine (Point vs
   Delta), logarithmic, UCUM special, and context-equivalent units, plus
   smart simplification, auto-prefixing, system conversion, and mixed-unit
   decomposition.

   Area: Science and engineering *)
signature UNIT_CONVERT =
sig
  (* Compiled conversion plan between two compatible units. *)
  datatype conversion_plan =
      ConvLinear of {scale : Unit.factor}                                 (* `y = scale * x`. *)
    | ConvAffine of {scale : Unit.factor, offset : Unit.factor}           (* `y = scale * x + offset`. *)
    | ConvNonLinear of {forward : real -> real, inverse : real -> real}   (* General monotone non-linear transform. *)

  (* Policy governing quantity-kind checking and optional equivalency context during conversion. *)
  type policy = {
    kindPolicy : Dimension.kind_policy,
    context : UnitRegistry.context option
  }

  (* Default safe policy (`kindPolicy = Dimension.StrictKinds`, `context = NONE`). *)
  val defaultPolicy : policy

  (* Permissive policy ignoring ISO 80000 quantity kinds (`kindPolicy = Dimension.IgnoreKinds`, `context = NONE`). *)
  val ignoreKindsPolicy : policy

  (* `withContext ctx` returns a `StrictKinds` policy enabling equivalency context `ctx`. *)
  val withContext : UnitRegistry.context -> policy

  (* ---- Planning & Raw Conversions ---- *)

  (* `plan {src, dst, policy}` computes a `conversion_plan` from `src` to `dst`; raises `UnitError.Error` if incompatible. *)
  val plan : {src : Unit.t, dst : Unit.t, policy : policy} -> conversion_plan

  (* `canConvert {src, dst, policy}` returns `true` iff a valid conversion exists from `src` to `dst` under `policy`. *)
  val canConvert : {src : Unit.t, dst : Unit.t, policy : policy} -> bool

  (* `convertReal {src, dst, value}` converts an absolute/linear IEEE-754 `value` from `src` to `dst` under `defaultPolicy`. *)
  val convertReal : {src : Unit.t, dst : Unit.t, value : real} -> real

  (* `convertRealWith policy {src, dst, value}` converts `value` from `src` to `dst` under `policy`. *)
  val convertRealWith : policy -> {src : Unit.t, dst : Unit.t, value : real} -> real

  (* `convertRealDelta {src, dst, delta}` converts a relative/delta value between linear or affine units (ignoring zero offsets). *)
  val convertRealDelta : {src : Unit.t, dst : Unit.t, delta : real} -> real

  (* `convertRationalOpt {src, dst, value}` converts an exact `Rational.t` between exact linear or affine units, returning `NONE` if irrational or empirical. *)
  val convertRationalOpt : {src : Unit.t, dst : Unit.t, value : Rational.t} -> Rational.t option

  (* `convertRationalDeltaOpt {src, dst, delta}` converts an exact `Rational.t` delta between exact linear or affine units. *)
  val convertRationalDeltaOpt : {src : Unit.t, dst : Unit.t, delta : Rational.t} -> Rational.t option

  (* ---- Simplification, Auto-Prefixing & Unit Systems ---- *)

  (* `toBaseUnit (reg, u)` returns the coherent SI base compound unit corresponding to `Unit.dimension u`. *)
  val toBaseUnit : UnitRegistry.t * Unit.t -> Unit.t

  (* `toReducedUnit u` cancels commensurate duplicate terms inside `u` (e.g., `m * km / cm` -> `m` with scale factor). *)
  val toReducedUnit : Unit.t -> {scale : Unit.factor, unit : Unit.t}

  (* `toPreferredUnit (reg, u)` chooses the registered preferred unit in `reg` for `Unit.dimension u` (e.g., `kg*m^2/s^2` -> `J`), if any. *)
  val toPreferredUnit : UnitRegistry.t * Unit.t -> Unit.t option

  (* `toCompactPrefix {value, unit, binary}` selects an SI (or IEC binary when `binary = true`) prefix keeping `|scaled|` in `[1, 1000)` (or `[1, 1024)`). *)
  val toCompactPrefix : {value : real, unit : Unit.t, binary : bool} -> {value : real, unit : Unit.t}

  (* `inSystem (reg, sys, u)` computes the target unit for `Unit.dimension u` expressed in coherent units of `sys`. *)
  val inSystem : UnitRegistry.t * UnitRegistry.system * Unit.t -> Unit.t

  (* ---- Compound Mixed-Unit Decomposition & Composition ---- *)

  (* `decomposeReal {value, src, targets}` decomposes `value` in `src` greedily across descending `targets` (e.g., `1.82 m` -> `[(5.0, ft), (11.6535, in)]`). *)
  val decomposeReal : {value : real, src : Unit.t, targets : Unit.t list} -> (real * Unit.t) list

  (* `composeReal {parts, dst}` sums mixed-unit `parts` and converts the total into `dst`. *)
  val composeReal : {parts : (real * Unit.t) list, dst : Unit.t} -> real

  (* `decomposeRational {value, src, targets}` performs exact integer-quotient greedy decomposition with an exact rational remainder in the final unit. *)
  val decomposeRational : {value : Rational.t, src : Unit.t, targets : Unit.t list} -> (Rational.t * Unit.t) list

  (* `composeRational {parts, dst}` sums exact mixed-unit `parts` into `dst`; raises `UnitError.Error` (`NonExactConversion`) if any factor is irrational or empirical. *)
  val composeRational : {parts : (Rational.t * Unit.t) list, dst : Unit.t} -> Rational.t
end
```

#### 7. `lib/units/unit_scalar_sig.sml` (`UNIT_SCALAR`)

```sml
(* Scalar numeric domain contract for functorized physical quantities
   (`QuantityFn`) supporting IEEE-754 `real`, exact `Rational.t`, and
   caller-defined numeric rings or fields.

   Area: Science and engineering *)
signature UNIT_SCALAR =
sig
  (* Underlying numeric scalar type. *)
  type t

  (* Additive identity `0`. *)
  val zero : t

  (* Multiplicative identity `1`. *)
  val one : t

  (* `fromInt n` embeds integer `n` into `t`. *)
  val fromInt : int -> t

  (* `fromReal x` converts IEEE-754 `real` `x` into `t`. *)
  val fromReal : real -> t

  (* `fromRationalOpt q` embeds exact rational `q` into `t`, returning `NONE` if not representable. *)
  val fromRationalOpt : Rational.t -> t option

  (* `toReal x` projects `x` to IEEE-754 binary64 `real`. *)
  val toReal : t -> real

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `divOp (a, b)` returns `a / b`. *)
  val divOp : t * t -> t

  (* `neg x` returns `-x`. *)
  val neg : t -> t

  (* `abs x` returns `|x|`. *)
  val abs : t -> t

  (* `powInt (x, n)` computes `x^n` for integer `n`. *)
  val powInt : t * int -> t

  (* `powRealOpt (x, p)` computes `x^p` for real exponent `p`, returning `NONE` if unsupported or out of domain. *)
  val powRealOpt : t * real -> t option

  (* `sqrtOpt x` computes `sqrt(x)`, returning `NONE` if exact square root is unavailable or `x < 0`. *)
  val sqrtOpt : t -> t option

  (* `cbrtOpt x` computes the real cube root of `x`, returning `NONE` if unavailable. *)
  val cbrtOpt : t -> t option

  (* `sinOpt x` computes `sin(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val sinOpt : t -> t option

  (* `cosOpt x` computes `cos(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val cosOpt : t -> t option

  (* `tanOpt x` computes `tan(x)` in radians, returning `NONE` if unsupported on exact domains. *)
  val tanOpt : t -> t option

  (* `asinOpt x` computes `asin(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`. *)
  val asinOpt : t -> t option

  (* `acosOpt x` computes `acos(x)` in radians, returning `NONE` if unsupported or out of `[-1, 1]`. *)
  val acosOpt : t -> t option

  (* `atanOpt x` computes `atan(x)` in radians, returning `NONE` if unsupported. *)
  val atanOpt : t -> t option

  (* `atan2Opt (y, x)` computes `atan2(y, x)` in radians, returning `NONE` if unsupported. *)
  val atan2Opt : t * t -> t option

  (* `expOpt x` computes `exp(x)`, returning `NONE` if unsupported. *)
  val expOpt : t -> t option

  (* `lnOpt x` computes `ln(x)`, returning `NONE` if unsupported or `x <= 0`. *)
  val lnOpt : t -> t option

  (* `log10Opt x` computes `log10(x)`, returning `NONE` if unsupported or `x <= 0`. *)
  val log10Opt : t -> t option

  (* `compare (a, b)` orders `a` and `b`. *)
  val compare : t * t -> order

  (* `isFinite x` returns `true` iff `x` is finite (not `NaN` or infinity). *)
  val isFinite : t -> bool

  (* `toString x` renders `x` in canonical ASCII notation. *)
  val toString : t -> string
end
```

#### 8. `lib/units/quantity_poly_sig.sml` (`QUANTITY_POLY`)

```sml
(* Dynamically checked physical quantities parameterized over a scalar type
   `scalar`, separating linear/relative quantities (`t`) from affine
   absolute-scale points (`point`, such as `20 degC` vs `10 delta_degC`).

   Pre-instantiated as `Quantity` (`scalar = real`) and `ExactQuantity`
   (`scalar = Rational.t`), and available generically via `QuantityFn`.

   Area: Science and engineering *)
signature QUANTITY_POLY =
sig
  (* Underlying scalar numeric type. *)
  type scalar

  (* Linear or relative physical quantity pairing a `scalar` magnitude with a `Unit.t`. *)
  type t

  (* Affine absolute-scale point (e.g., `20 degC`, `68 degF`, `14.7 psig`) preventing meaningless point addition. *)
  type point

  (* ---- Linear Quantity Construction & Inspection ---- *)

  (* `make (v, u)` creates a linear quantity `v u`; raises `UnitError.Error` (`AffineScaleError`) if `u` is affine (use `point` or `Unit.deltaOf u`). *)
  val make : scalar * Unit.t -> t

  (* `scalar v` creates a plain dimensionless quantity `v * 1`. *)
  val scalar : scalar -> t

  (* `value q` returns the numeric magnitude of `q` in `unit q`. *)
  val value : t -> scalar

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* `stripKind q` returns `q` with its ISO 80000 quantity kind reset to `Dimension.KindPlain`. *)
  val stripKind : t -> t

  (* `castKind (k, q)` retags `q` with quantity kind `k`. *)
  val castKind : Dimension.quantity_kind * t -> t

  (* ---- Conversions & Simplification ---- *)

  (* `to (q, dst)` converts `q` into unit `dst` under `UnitConvert.defaultPolicy`. *)
  val to : t * Unit.t -> t

  (* `toWith policy (q, dst)` converts `q` into `dst` under `policy` (e.g., with a domain equivalency context or `IgnoreKinds`). *)
  val toWith : UnitConvert.policy -> t * Unit.t -> t

  (* `valueIn (q, dst)` returns the scalar magnitude of `q` converted to `dst`. *)
  val valueIn : t * Unit.t -> scalar

  (* `toBase (reg, q)` converts `q` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toReduced q` simplifies commensurate duplicate unit terms in `q`. *)
  val toReduced : t -> t

  (* `toPreferred (reg, q)` converts `q` to the preferred display unit registered for its dimension, if any. *)
  val toPreferred : UnitRegistry.t * t -> t

  (* `toCompact {binary} q` selects an SI (or IEC binary) prefix keeping `|value|` in `[1, 1000)` (or `[1, 1024)`). *)
  val toCompact : {binary : bool} -> t -> t

  (* `inSystem (reg, sys, q)` converts `q` to coherent units of `sys`. *)
  val inSystem : UnitRegistry.t * UnitRegistry.system * t -> t

  (* ---- Arithmetic & Comparison ---- *)

  (* `add (a, b)` converts `b` to `unit a` and returns `a + b`; raises `UnitError.Error` on dimension or kind mismatch. *)
  val add : t * t -> t

  (* `sub (a, b)` converts `b` to `unit a` and returns `a - b`. *)
  val sub : t * t -> t

  (* `mul (a, b)` returns the physical product `a * b` with combined unit `Unit.mul (unit a, unit b)`. *)
  val mul : t * t -> t

  (* `divOp (a, b)` returns the physical quotient `a / b` with unit `Unit.divOp (unit a, unit b)`. *)
  val divOp : t * t -> t

  (* `scale (k, q)` multiplies the magnitude of `q` by dimensionless scalar `k`. *)
  val scale : scalar * t -> t

  (* `neg q` returns `-q`. *)
  val neg : t -> t

  (* `abs q` returns `|q|`. *)
  val abs : t -> t

  (* `inv q` returns `1 / q`. *)
  val inv : t -> t

  (* `pow (q, n)` raises `q` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (q, r)` raises `q` to exact rational power `r`. *)
  val powRat : t * Rational.t -> t

  (* `sqrt q` computes `q^(1/2)`, halving every dimension exponent. *)
  val sqrt : t -> t

  (* `cbrt q` computes `q^(1/3)`, dividing every dimension exponent by `3`. *)
  val cbrt : t -> t

  (* `compare (a, b)` converts `b` to `unit a` and compares magnitudes. *)
  val compare : t * t -> order

  (* `equal (a, b)` returns `true` iff `a` and `b` are compatible and have equal converted magnitudes. *)
  val equal : t * t -> bool

  (* `close {relTol, absTol} (a, b)` checks whether compatible quantities `a` and `b` agree within relative and absolute tolerances in `unit a`. *)
  val close : {relTol : real, absTol : real} -> t * t -> bool

  (* `min (a, b)` returns the smaller of compatible quantities `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the larger of compatible quantities `a` and `b`. *)
  val max : t * t -> t

  (* ---- Dimension-Checked Elementary Functions ---- *)

  (* `sin q` computes `sin(q)` after verifying `q` has `KindAngle` or `KindPlain` dimensionless unit and converting to radians. *)
  val sin : t -> t

  (* `cos q` computes `cos(q)` for an angular or plain dimensionless quantity `q`. *)
  val cos : t -> t

  (* `tan q` computes `tan(q)` for an angular or plain dimensionless quantity `q`. *)
  val tan : t -> t

  (* `asin q` computes `asin(q)` as a `KindAngle` quantity in radians after verifying `q` is plain dimensionless. *)
  val asin : t -> t

  (* `acos q` computes `acos(q)` as a `KindAngle` quantity in radians. *)
  val acos : t -> t

  (* `atan q` computes `atan(q)` as a `KindAngle` quantity in radians. *)
  val atan : t -> t

  (* `atan2 (y, x)` computes `atan2(y, x)` in radians after verifying `y` and `x` have compatible dimensions. *)
  val atan2 : t * t -> t

  (* `exp q` computes `exp(q)` after verifying `q` is plain dimensionless. *)
  val exp : t -> t

  (* `ln q` computes `ln(q)` after verifying `q` is plain dimensionless. *)
  val ln : t -> t

  (* `log10 q` computes `log10(q)` after verifying `q` is plain dimensionless. *)
  val log10 : t -> t

  (* ---- Affine Absolute Points vs Relative Deltas ---- *)

  (* `point (v, u)` constructs an absolute-scale `point` in linear or affine unit `u` (e.g., `20.0 degC` or `293.15 K`). *)
  val point : scalar * Unit.t -> point

  (* `pointValue p` returns the numeric coordinate of `p` in `pointUnit p`. *)
  val pointValue : point -> scalar

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo (p, dst)` converts absolute point `p` to unit `dst`, applying scale and zero offset (e.g., `0 degC -> 32 degF -> 273.15 K`). *)
  val pointTo : point * Unit.t -> point

  (* `pointAdd (p, d)` shifts absolute point `p` by compatible linear/delta displacement `d` (e.g., `20 degC + 10 delta_degC = 30 degC`). *)
  val pointAdd : point * t -> point

  (* `pointSub (p1, p2)` computes the linear displacement `p1 - p2` in `Unit.deltaOf (pointUnit p1)` (e.g., `30 degC - 20 degC = 10 delta_degC`). *)
  val pointSub : point * point -> t

  (* `pointCompare (p1, p2)` compares compatible absolute points on a common scale. *)
  val pointCompare : point * point -> order

  (* `pointToLinear p` converts a point on a ratio scale (such as Kelvin) to a linear quantity; raises `AffineScaleError` on offset units such as `degC`. *)
  val pointToLinear : point -> t

  (* ---- Mixed-Unit Decomposition & Composition ---- *)

  (* `decompose (q, targets)` splits `q` across descending compatible `targets` (e.g., `m -> [ft, in]`). *)
  val decompose : t * Unit.t list -> t list

  (* `compose (parts, dst)` sums compatible mixed-unit `parts` into unit `dst`. *)
  val compose : t list * Unit.t -> t
end
```

#### 9. `lib/units/uncertain_quantity_sig.sml` (`UNCERTAIN_QUANTITY`)

```sml
(* GUM (Guide to the Expression of Uncertainty in Measurement) linear Gaussian
   uncertainty propagation for physical quantities with full correlation and
   covariance tracking via unique independent variable sensitivities.

   Tracks first-order partial derivatives with respect to independent source
   variable IDs so self-cancellations (`x - x = 0 +/- 0`, `x / x = 1 +/- 0`)
   and correlated derived expressions propagate exact linear covariance.

   Area: Science and engineering *)
signature UNCERTAIN_QUANTITY =
sig
  (* Unique identifier of an underlying independent random error source. *)
  eqtype var_id

  (* Linear/relative uncertain quantity carrying nominal value, sensitivity map, and `Unit.t`. *)
  type t

  (* Affine absolute-scale uncertain point (e.g., `20.0 +/- 0.1 degC`). *)
  type point

  (* ---- Construction & Correlated Inputs ---- *)

  (* `exact (v, u)` creates a zero-uncertainty linear quantity `v +/- 0` in unit `u`. *)
  val exact : real * Unit.t -> t

  (* `fromValUnc {value, stdUnc, unit, tag}` constructs a fresh independent uncertain quantity with 1-sigma `stdUnc >= 0`. *)
  val fromValUnc : {
    value : real,
    stdUnc : real,
    unit : Unit.t,
    tag : string option
  } -> t

  (* `fromRelUnc {value, relUnc, unit, tag}` constructs a fresh independent uncertain quantity with relative 1-sigma uncertainty `relUnc >= 0`. *)
  val fromRelUnc : {
    value : real,
    relUnc : real,
    unit : Unit.t,
    tag : string option
  } -> t

  (* `fromCorrelated {means, covMatrix, units, tags}` constructs jointly correlated quantities from a symmetric PSD covariance matrix via Cholesky decomposition. *)
  val fromCorrelated : {
    means : real vector,
    covMatrix : real vector vector,
    units : Unit.t vector,
    tags : string option vector
  } -> t vector

  (* `fromQuantity q` lifts a deterministic `Quantity.t` with zero uncertainty. *)
  val fromQuantity : Quantity.t -> t

  (* `fromExact q` lifts an `ExactQuantity.t` with zero uncertainty. *)
  val fromExact : ExactQuantity.t -> t

  (* ---- Inspection & Statistics ---- *)

  (* `value q` returns the nominal central value of `q` in `unit q`. *)
  val value : t -> real

  (* `stdUnc q` returns the combined 1-sigma standard uncertainty `u(q) >= 0` in `unit q`. *)
  val stdUnc : t -> real

  (* `variance q` returns `stdUnc q ^ 2` in `(unit q)^2`. *)
  val variance : t -> real

  (* `relUnc q` returns `stdUnc q / |value q|`, or `NONE` when `value q = 0.0`. *)
  val relUnc : t -> real option

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* `isExact q` returns `true` iff `stdUnc q = 0.0`. *)
  val isExact : t -> bool

  (* `toQuantity q` drops the uncertainty component and returns nominal `Quantity.t`. *)
  val toQuantity : t -> Quantity.t

  (* `contributions q` returns each source variable's `(var_id, tag, signedSensitivity)` contribution to `q`. *)
  val contributions : t -> (var_id * string option * real) list

  (* `covariance (a, b)` returns the linear covariance `Cov(a, b)` in units `unit a * unit b`. *)
  val covariance : t * t -> real

  (* `correlation (a, b)` returns the Pearson correlation coefficient in `[-1, 1]`, or `NONE` if either quantity is exact. *)
  val correlation : t * t -> real option

  (* `coverageInterval {k} q` returns `(value q - k * stdUnc q, value q + k * stdUnc q)` for coverage factor `k > 0`. *)
  val coverageInterval : {k : real} -> t -> real * real

  (* ---- Conversions (Propagating Empirical Factor Uncertainties) ---- *)

  (* `to (q, dst)` converts `q` to `dst`, automatically propagating empirical conversion-factor standard uncertainty when present. *)
  val to : t * Unit.t -> t

  (* `toWith policy (q, dst)` converts `q` to `dst` under `policy`. *)
  val toWith : UnitConvert.policy -> t * Unit.t -> t

  (* `toBase (reg, q)` converts `q` to coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toCompact {binary} q` selects an SI or IEC prefix keeping `|value|` compact. *)
  val toCompact : {binary : bool} -> t -> t

  (* ---- Correlated Arithmetic & Elementary Functions ---- *)

  (* `add (a, b)` computes `a + b` preserving cross-correlations. *)
  val add : t * t -> t

  (* `sub (a, b)` computes `a - b` preserving exact self-cancellation (`x - x = 0 +/- 0`). *)
  val sub : t * t -> t

  (* `mul (a, b)` computes `a * b` with linear sensitivity propagation. *)
  val mul : t * t -> t

  (* `divOp (a, b)` computes `a / b` preserving exact self-cancellation (`x / x = 1 +/- 0`). *)
  val divOp : t * t -> t

  (* `scale (k, q)` multiplies `q` by exact dimensionless scalar `k`. *)
  val scale : real * t -> t

  (* `neg q` returns `-q`. *)
  val neg : t -> t

  (* `abs q` returns `|q|`. *)
  val abs : t -> t

  (* `inv q` returns `1 / q`. *)
  val inv : t -> t

  (* `pow (q, n)` raises `q` to exact integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (q, r)` raises `q` to exact rational power `r`. *)
  val powRat : t * Rational.t -> t

  (* `sqrt q` computes `q^(1/2)` with linear error propagation. *)
  val sqrt : t -> t

  (* `cbrt q` computes `q^(1/3)` with linear error propagation. *)
  val cbrt : t -> t

  (* `sin q` computes `sin(q)` for an angular or plain dimensionless uncertain quantity. *)
  val sin : t -> t

  (* `cos q` computes `cos(q)` for an angular or plain dimensionless uncertain quantity. *)
  val cos : t -> t

  (* `tan q` computes `tan(q)` for an angular or plain dimensionless uncertain quantity. *)
  val tan : t -> t

  (* `exp q` computes `exp(q)` for a plain dimensionless uncertain quantity. *)
  val exp : t -> t

  (* `ln q` computes `ln(q)` for a positive plain dimensionless uncertain quantity. *)
  val ln : t -> t

  (* `log10 q` computes `log10(q)` for a positive plain dimensionless uncertain quantity. *)
  val log10 : t -> t

  (* ---- Affine Uncertain Points ---- *)

  (* `point {value, stdUnc, unit, tag}` constructs an absolute-scale uncertain point (e.g., `25.0 +/- 0.2 degC`). *)
  val point : {
    value : real,
    stdUnc : real,
    unit : Unit.t,
    tag : string option
  } -> point

  (* `pointValue p` returns the nominal coordinate of `p`. *)
  val pointValue : point -> real

  (* `pointStdUnc p` returns the 1-sigma standard uncertainty of `p`. *)
  val pointStdUnc : point -> real

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo (p, dst)` converts uncertain absolute point `p` to `dst`. *)
  val pointTo : point * Unit.t -> point

  (* `pointAdd (p, d)` shifts uncertain absolute point `p` by uncertain delta `d`. *)
  val pointAdd : point * t -> point

  (* `pointSub (p1, p2)` computes the correlated uncertain displacement `p1 - p2`. *)
  val pointSub : point * point -> t

  (* ---- Metrological Formatting ---- *)

  (* `formatParen {uncDigits} q` formats `q` in concise PDG/CODATA parenthesis notation (e.g., `"1.234(56) m/s"`). *)
  val formatParen : {uncDigits : int} -> t -> string

  (* `formatPlusMinus {ascii, sigDigits} q` formats `q` as `value +/- unc unit` (or UTF-8 plus-minus when `ascii = false`). *)
  val formatPlusMinus : {ascii : bool, sigDigits : int} -> t -> string
end
```

#### 10. `lib/units/quantity_vec_sig.sml` (`QUANTITY_VEC`)

```sml
(* Lightweight unboxed `RealVector`-backed bulk physical quantity arrays
   storing one shared `Unit.t` per vector for O(1) dimensional checks and
   zero `lib/tensor` dependency.

   Area: Science and engineering *)
signature QUANTITY_VEC =
sig
  (* Immutable 1D array of IEEE-754 binary64 values sharing a single `Unit.t`. *)
  type t

  (* ---- Construction & Extraction ---- *)

  (* `fromVector (v, u)` wraps `v` with linear unit `u`; enforces `UnitLimits.default`. *)
  val fromVector : RealVector.vector * Unit.t -> t

  (* `fromVectorWith lim (v, u)` wraps `v` with linear unit `u` enforcing `lim`. *)
  val fromVectorWith : UnitLimits.t -> RealVector.vector * Unit.t -> t

  (* `fromList (xs, u)` constructs a `QuantityVec.t` from `xs` in linear unit `u`. *)
  val fromList : real list * Unit.t -> t

  (* `fromQuantities qs` converts a non-empty list of compatible `Quantity.t` values into a `QuantityVec.t` in the unit of the first element. *)
  val fromQuantities : Quantity.t list -> t

  (* `tabulate (n, f, u)` builds a length-`n` vector in unit `u` with element `i` given by `f i`. *)
  val tabulate : int * (int -> real) * Unit.t -> t

  (* `fill (n, x, u)` builds a length-`n` constant vector of `x u`. *)
  val fill : int * real * Unit.t -> t

  (* `length v` returns the number of elements in `v`. *)
  val length : t -> int

  (* `unit v` returns the shared `Unit.t` of `v`. *)
  val unit : t -> Unit.t

  (* `dimension v` returns `Unit.dimension (unit v)`. *)
  val dimension : t -> Dimension.t

  (* `toVector v` returns the underlying unboxed `RealVector.vector` in `unit v`. *)
  val toVector : t -> RealVector.vector

  (* `toList v` returns the elements of `v` as a `real list` in `unit v`. *)
  val toList : t -> real list

  (* `toQuantities v` materializes each element of `v` as a `Quantity.t`. *)
  val toQuantities : t -> Quantity.t vector

  (* `sub (v, i)` returns the `i`-th element of `v` as a `Quantity.t`. *)
  val sub : t * int -> Quantity.t

  (* `slice (v, start, len)` extracts a contiguous sub-vector sharing `unit v`. *)
  val slice : t * int * int -> t

  (* ---- Conversions ---- *)

  (* `convert (v, dst)` converts every element of `v` into `dst` with one O(1) conversion plan. *)
  val convert : t * Unit.t -> t

  (* `convertWith policy (v, dst)` converts `v` into `dst` under `policy`. *)
  val convertWith : UnitConvert.policy -> t * Unit.t -> t

  (* `toBase (reg, v)` converts `v` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toCompact {binary} v` picks a compact SI or IEC prefix based on the median/RMS magnitude of `v`. *)
  val toCompact : {binary : bool} -> t -> t

  (* ---- Elementwise Arithmetic & Reductions ---- *)

  (* `add (a, b)` converts `b` to `unit a` and performs elementwise addition. *)
  val add : t * t -> t

  (* `subVec (a, b)` converts `b` to `unit a` and performs elementwise subtraction. *)
  val subVec : t * t -> t

  (* `mulElem (a, b)` computes elementwise product `a_i * b_i` in `Unit.mul (unit a, unit b)`. *)
  val mulElem : t * t -> t

  (* `divElem (a, b)` computes elementwise quotient `a_i / b_i` in `Unit.divOp (unit a, unit b)`. *)
  val divElem : t * t -> t

  (* `scale (k, v)` scales every element of `v` by dimensionless `k`. *)
  val scale : real * t -> t

  (* `scaleQty (q, v)` multiplies every element of `v` by scalar quantity `q`. *)
  val scaleQty : Quantity.t * t -> t

  (* `neg v` negates every element of `v`. *)
  val neg : t -> t

  (* `abs v` takes the elementwise absolute value of `v`. *)
  val abs : t -> t

  (* `sqrt v` takes the elementwise square root of `v`, halving unit exponents. *)
  val sqrt : t -> t

  (* `dot (a, b)` computes the Euclidean inner product `sum(a_i * b_i)` in `Unit.mul (unit a, unit b)`. *)
  val dot : t * t -> Quantity.t

  (* `sum v` returns the compensated sum of `v` in `unit v`. *)
  val sum : t -> Quantity.t

  (* `mean v` returns the arithmetic mean of non-empty `v` in `unit v`. *)
  val mean : t -> Quantity.t

  (* `norm2 v` returns the overflow-safe Euclidean 2-norm `||v||_2` in `unit v`. *)
  val norm2 : t -> Quantity.t

  (* `min v` returns the minimum element of non-empty `v` in `unit v`. *)
  val min : t -> Quantity.t

  (* `max v` returns the maximum element of non-empty `v` in `unit v`. *)
  val max : t -> Quantity.t

  (* `mapValues f v` maps `f` over raw numeric values preserving `unit v`. *)
  val mapValues : (real -> real) -> t -> t
end
```

#### 11. `lib/units/si_units_sig.sml` (`SI_UNITS`)

```sml
(* Ergonomic pre-constructed `Unit.t` constants across SI 2019, CGS/Gaussian/
   ESU/EMU, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree,
   Planck, Typography/CSS, IEC binary, affine temperatures, and logarithmic
   scales, plus lossless `lib/calendar` temporal bridges.

   Area: Science and engineering *)
signature SI_UNITS =
sig
  (* ---- SI Base & Coherent Derived Units ---- *)

  (* Dimensionless unity `1`. *)
  val one : Unit.t

  (* Percentage `%` (`1/100`). *)
  val percent : Unit.t

  (* Parts per million `ppm` (`10^-6`). *)
  val ppm : Unit.t

  (* Parts per billion `ppb` (`10^-9`). *)
  val ppb : Unit.t

  (* SI base unit of length: metre (`m`). *)
  val meter : Unit.t

  (* SI base unit of mass: kilogram (`kg`). *)
  val kilogram : Unit.t

  (* Gram (`g = 10^-3 kg`). *)
  val gram : Unit.t

  (* Metric tonne (`t = 1000 kg`). *)
  val tonne : Unit.t

  (* SI base unit of time: second (`s`). *)
  val second : Unit.t

  (* SI base unit of electric current: ampere (`A`). *)
  val ampere : Unit.t

  (* SI base unit of thermodynamic temperature: kelvin (`K`). *)
  val kelvin : Unit.t

  (* SI base unit of amount of substance: mole (`mol`). *)
  val mole : Unit.t

  (* SI base unit of luminous intensity: candela (`cd`). *)
  val candela : Unit.t

  (* Plane angle radian (`rad`, `KindAngle`). *)
  val radian : Unit.t

  (* Solid angle steradian (`sr`, `KindSolidAngle`). *)
  val steradian : Unit.t

  (* Plane angle degree (`deg = pi/180 rad`, `KindAngle`). *)
  val degree : Unit.t

  (* Plane angle arcminute (`arcmin = deg/60`, `KindAngle`). *)
  val arcmin : Unit.t

  (* Plane angle arcsecond (`arcsec = deg/3600`, `KindAngle`). *)
  val arcsec : Unit.t

  (* Full revolution / turn (`turn = 2*pi rad`, `KindAngle`). *)
  val turn : Unit.t

  (* Gradian (`gon = pi/200 rad`, `KindAngle`). *)
  val gradian : Unit.t

  (* Frequency hertz (`Hz`, `KindFrequency`). *)
  val hertz : Unit.t

  (* Force newton (`N = kg*m/s^2`). *)
  val newton : Unit.t

  (* Pressure pascal (`Pa = N/m^2`). *)
  val pascal : Unit.t

  (* Energy joule (`J = N*m`, `KindEnergy`). *)
  val joule : Unit.t

  (* Torque newton-metre (`N*m`, `KindTorque`, distinct from `joule`). *)
  val newtonMeter : Unit.t

  (* Power watt (`W = J/s`). *)
  val watt : Unit.t

  (* Electric charge coulomb (`C = A*s`). *)
  val coulomb : Unit.t

  (* Electric potential volt (`V = W/A`). *)
  val volt : Unit.t

  (* Capacitance farad (`F = C/V`). *)
  val farad : Unit.t

  (* Resistance ohm (`ohm = V/A`). *)
  val ohm : Unit.t

  (* Conductance siemens (`S = 1/ohm`). *)
  val siemens : Unit.t

  (* Magnetic flux weber (`Wb = V*s`). *)
  val weber : Unit.t

  (* Magnetic flux density tesla (`T = Wb/m^2`). *)
  val tesla : Unit.t

  (* Inductance henry (`H = Wb/A`). *)
  val henry : Unit.t

  (* Luminous flux lumen (`lm = cd*sr`). *)
  val lumen : Unit.t

  (* Illuminance lux (`lx = lm/m^2`). *)
  val lux : Unit.t

  (* Radionuclide activity becquerel (`Bq`, `KindActivity`). *)
  val becquerel : Unit.t

  (* Absorbed radiation dose gray (`Gy`, `KindAbsorbedDose`). *)
  val gray : Unit.t

  (* Equivalent radiation dose sievert (`Sv`, `KindEquivalentDose`). *)
  val sievert : Unit.t

  (* Catalytic activity katal (`kat = mol/s`). *)
  val katal : Unit.t

  (* ---- Common SI Multiples & Non-SI Accepted Units ---- *)

  (* Kilometre (`km = 1000 m`). *)
  val kilometer : Unit.t

  (* Centimetre (`cm = 10^-2 m`). *)
  val centimeter : Unit.t

  (* Millimetre (`mm = 10^-3 m`). *)
  val millimeter : Unit.t

  (* Micrometre (`um = 10^-6 m`). *)
  val micrometer : Unit.t

  (* Nanometre (`nm = 10^-9 m`). *)
  val nanometer : Unit.t

  (* Angstrom (`A = 10^-10 m`). *)
  val angstrom : Unit.t

  (* Millisecond (`ms = 10^-3 s`). *)
  val millisecond : Unit.t

  (* Microsecond (`us = 10^-6 s`). *)
  val microsecond : Unit.t

  (* Nanosecond (`ns = 10^-9 s`). *)
  val nanosecond : Unit.t

  (* Minute (`min = 60 s`). *)
  val minute : Unit.t

  (* Hour (`h = 3600 s`). *)
  val hour : Unit.t

  (* Day (`d = 86400 s`). *)
  val day : Unit.t

  (* Week (`wk = 7 d`). *)
  val week : Unit.t

  (* Julian year (`a_j = 365.25 d`). *)
  val julianYear : Unit.t

  (* Litre (`L = 10^-3 m^3`). *)
  val liter : Unit.t

  (* Millilitre (`mL = 10^-6 m^3`). *)
  val milliliter : Unit.t

  (* Hectare (`ha = 10^4 m^2`). *)
  val hectare : Unit.t

  (* Bar (`bar = 10^5 Pa`). *)
  val bar : Unit.t

  (* Standard atmosphere (`atm = 101325 Pa`). *)
  val atm : Unit.t

  (* Torr (`Torr = 101325/760 Pa`). *)
  val torr : Unit.t

  (* Millimetre of mercury (`mmHg = 133.322387415 Pa`). *)
  val mmHg : Unit.t

  (* Exact 2019 SI electronvolt (`eV = 1.602176634e-19 J`). *)
  val electronVolt : Unit.t

  (* Unified atomic mass unit / dalton (`Da` / `u`, CODATA 2022 measured). *)
  val dalton : Unit.t

  (* Barn nuclear cross-section (`b = 10^-28 m^2`). *)
  val barn : Unit.t

  (* Kilowatt-hour (`kWh = 3.6e6 J`). *)
  val kilowattHour : Unit.t

  (* ---- Affine Temperatures & Relative Temperature Deltas ---- *)

  (* Affine Celsius temperature scale (`degC = K - 273.15`). *)
  val degC : Unit.t

  (* Affine Fahrenheit temperature scale (`degF = (5/9) K - 459.67/1.8`). *)
  val degF : Unit.t

  (* Linear Rankine absolute temperature scale (`degR = (5/9) K`). *)
  val degR : Unit.t

  (* Linear Celsius / Kelvin temperature interval (`delta_degC = K`). *)
  val deltaDegC : Unit.t

  (* Linear Fahrenheit / Rankine temperature interval (`delta_degF = (5/9) K`). *)
  val deltaDegF : Unit.t

  (* ---- Logarithmic & Non-Linear Scales ---- *)

  (* Decibel power ratio (`dB`, `10 * log10(P / P_0)`). *)
  val decibel : Unit.t

  (* Power level relative to 1 mW (`dBm`). *)
  val dBm : Unit.t

  (* Power level relative to 1 W (`dBW`). *)
  val dBW : Unit.t

  (* Voltage level relative to 1 V (`dBV`, `20 * log10(V / 1 V)`). *)
  val dBV : Unit.t

  (* Sound pressure level relative to 20 uPa (`dBSPL`). *)
  val dBSPL : Unit.t

  (* Neper natural-logarithmic ratio (`Np`). *)
  val neper : Unit.t

  (* Bel base-10 logarithmic ratio (`B`). *)
  val bel : Unit.t

  (* Acidity / hydrogen-ion scale (`pH = -log10([H+] / (1 mol/L))`). *)
  val pH : Unit.t

  (* Base-2 frequency ratio octave (`oct`). *)
  val octave : Unit.t

  (* Base-10 ratio decade (`dec`). *)
  val decade : Unit.t

  (* ---- CGS, ESU, EMU & Gaussian Units ---- *)

  (* CGS force dyne (`dyn = 10^-5 N`). *)
  val dyne : Unit.t

  (* CGS energy erg (`erg = 10^-7 J`). *)
  val erg : Unit.t

  (* CGS dynamic viscosity poise (`P = 0.1 Pa*s`). *)
  val poise : Unit.t

  (* CGS kinematic viscosity stokes (`St = 10^-4 m^2/s`). *)
  val stokes : Unit.t

  (* CGS-EMU magnetic flux density gauss (`G = 10^-4 T`). *)
  val gauss : Unit.t

  (* CGS-EMU magnetic flux maxwell (`Mx = 10^-8 Wb`). *)
  val maxwell : Unit.t

  (* CGS-EMU magnetic field strength oersted (`Oe = 1000/(4*pi) A/m`). *)
  val oersted : Unit.t

  (* CGS-ESU / Gaussian electric charge statcoulomb / franklin (`statC`, fractional exponents `g^(1/2)*cm^(3/2)/s`). *)
  val statCoulomb : Unit.t

  (* CGS-EMU electric current abampere / biot (`abA = 10 A`). *)
  val abAmpere : Unit.t

  (* ---- Imperial, US Customary & Nautical Units ---- *)

  (* International inch (`in = 254/10000 m`). *)
  val inch : Unit.t

  (* International foot (`ft = 3048/10000 m`). *)
  val foot : Unit.t

  (* US Survey foot (`us_ft = 1200/3937 m`). *)
  val usSurveyFoot : Unit.t

  (* International yard (`yd = 3 ft`). *)
  val yard : Unit.t

  (* International statute mile (`mi = 5280 ft`). *)
  val mile : Unit.t

  (* International nautical mile (`nmi = 1852 m`). *)
  val nauticalMile : Unit.t

  (* Nautical speed knot (`kt = nmi/h`). *)
  val knot : Unit.t

  (* International acre (`acre = 43560 ft^2`). *)
  val acre : Unit.t

  (* International avoirdupois pound (`lb = 45359237/100000000 kg`). *)
  val pound : Unit.t

  (* International avoirdupois ounce (`oz = lb/16`). *)
  val ounce : Unit.t

  (* Troy ounce (`ozt = 311034768/10000000000 kg`). *)
  val troyOunce : Unit.t

  (* Pound-force (`lbf = lb * g0`). *)
  val poundForce : Unit.t

  (* Pound-force per square inch (`psi = lbf / in^2`). *)
  val psi : Unit.t

  (* US liquid gallon (`gal_us = 231 in^3`). *)
  val gallonUs : Unit.t

  (* UK Imperial gallon (`gal_uk = 454609/100000000 m^3`). *)
  val gallonUk : Unit.t

  (* International Table calorie (`cal_IT = 4.1868 J`). *)
  val calorieIt : Unit.t

  (* Thermochemical calorie (`cal_th = 4.184 J`). *)
  val calorieTh : Unit.t

  (* International Table British thermal unit (`Btu_IT = 1055.05585262 J`). *)
  val btuIt : Unit.t

  (* Mechanical horsepower (`hp = 550 ft*lbf/s`). *)
  val horsepower : Unit.t

  (* ---- Astronomical, Atomic/Planck, Typography & Information Units ---- *)

  (* Exact IAU 2012 Astronomical Unit (`AU = 149597870700 m`). *)
  val au : Unit.t

  (* Exact Julian light-year (`ly = c * 365.25 d`). *)
  val lightYear : Unit.t

  (* Exact parsec (`pc = 648000/pi AU`). *)
  val parsec : Unit.t

  (* Jansky spectral flux density (`Jy = 10^-26 W/(m^2*Hz)`). *)
  val jansky : Unit.t

  (* Atomic length Bohr radius (`a_0`). *)
  val bohr : Unit.t

  (* Atomic energy Hartree (`E_h`). *)
  val hartree : Unit.t

  (* Desktop-publishing PostScript point (`pt = in/72`). *)
  val typographicPoint : Unit.t

  (* PostScript pica (`pc_typo = 12 pt`). *)
  val pica : Unit.t

  (* CSS reference pixel (`px = in/96`). *)
  val cssPixel : Unit.t

  (* Information bit (`bit`). *)
  val bit : Unit.t

  (* Information byte (`B = 8 bit`). *)
  val byte : Unit.t

  (* IEC kibibyte (`KiB = 1024 B`). *)
  val kibibyte : Unit.t

  (* IEC mebibyte (`MiB = 1024^2 B`). *)
  val mebibyte : Unit.t

  (* IEC gibibyte (`GiB = 1024^3 B`). *)
  val gibibyte : Unit.t

  (* IEC tebibyte (`TiB = 1024^4 B`). *)
  val tebibyte : Unit.t

  (* SI kilobyte (`kB = 1000 B`). *)
  val kilobyte : Unit.t

  (* SI megabyte (`MB = 10^6 B`). *)
  val megabyte : Unit.t

  (* SI gigabyte (`GB = 10^9 B`). *)
  val gigabyte : Unit.t

  (* SI terabyte (`TB = 10^12 B`). *)
  val terabyte : Unit.t

  (* ---- `lib/calendar` Bridges ---- *)

  (* `fromDuration d` converts an exact `DateTime.duration` into an `ExactQuantity.t` in seconds (exact nanosecond fraction). *)
  val fromDuration : DateTime.duration -> ExactQuantity.t

  (* `fromDurationReal d` converts `DateTime.duration` into a `Quantity.t` in seconds. *)
  val fromDurationReal : DateTime.duration -> Quantity.t

  (* `toDuration q` converts a time `Quantity.t` to `DateTime.duration` rounded to nearest nanosecond. *)
  val toDuration : Quantity.t -> DateTime.duration

  (* `toDurationExact q` converts an exact rational time `ExactQuantity.t` to `DateTime.duration` (rounded half-to-even at 1 ns). *)
  val toDurationExact : ExactQuantity.t -> DateTime.duration
end
```

#### 12. `lib/units/phys_const_sig.sml` (`PHYS_CONST`)

```sml
(* Complete NIST CODATA 2022 fundamental physical constants (~354 entries with
   exact 2019 SI defining values and measured standard uncertainties) plus
   IAU 2015 nominal astronomical constants, exposed as typed `Quantity.t`,
   `UncertainQuantity.t`, and (where exact) `ExactQuantity.t`.

   Area: Science and engineering *)
signature PHYS_CONST =
sig
  (* Metadata and metrological record for one physical constant. *)
  type const_entry = {
    id : string,                       (* Canonical lowercase snake_case key (e.g., `"speed_of_light_in_vacuum"`). *)
    name : string,                     (* Official NIST CODATA 2022 or IAU 2015 display name. *)
    symbol : string,                   (* UTF-8 symbolic notation (e.g., `"c"`, `"h"`, `"k_B"`). *)
    asciiSymbol : string,              (* Strict 7-bit ASCII symbol. *)
    value : real,                      (* Central value in `unit`. *)
    stdUnc : real,                     (* 1-sigma standard uncertainty in `unit` (`0.0` when exact). *)
    exactFactor : Unit.factor option,  (* `SOME f` when defined exactly by rational/pi SI/IAU relation. *)
    unit : Unit.t,                     (* Coherent physical unit of `value` and `stdUnc`. *)
    isExact : bool,                    (* `true` iff defined exact by 2019 SI or IAU 2012/2015. *)
    source : string                    (* Provenance tag (`"CODATA-2022"` or `"IAU-2015"`). *)
  }

  (* Official CODATA edition tag (`"CODATA 2022"`). *)
  val codataVersion : string

  (* ---- Table Lookup & Projection ---- *)

  (* `lookup key` looks up a constant by canonical `id`, exact NIST name, or ASCII symbol. *)
  val lookup : string -> const_entry option

  (* `search query` returns all constants whose `id`, `name`, or symbol contains `query` (case-insensitive). *)
  val search : string -> const_entry list

  (* `all ()` returns the complete sorted catalog of CODATA 2022 and IAU 2015 constants. *)
  val all : unit -> const_entry list

  (* `count ()` returns the total number of constants in the catalog. *)
  val count : unit -> int

  (* `asQuantity e` converts `e` to a nominal `Quantity.t`. *)
  val asQuantity : const_entry -> Quantity.t

  (* `asUncertain e` converts `e` to a GUM `UncertainQuantity.t` carrying `#stdUnc e`. *)
  val asUncertain : const_entry -> UncertainQuantity.t

  (* `asExactOpt e` converts exact rational constant `e` to `SOME ExactQuantity.t`, or `NONE` if irrational or measured. *)
  val asExactOpt : const_entry -> ExactQuantity.t option

  (* ---- Exact 2019 SI Defining Constants ---- *)

  (* Speed of light in vacuum `c = 299792458 m/s` (exact). *)
  val c : UncertainQuantity.t

  (* Planck constant `h = 6.62607015e-34 J*s` (exact). *)
  val h : UncertainQuantity.t

  (* Reduced Planck constant `hbar = h / (2*pi)`. *)
  val hbar : UncertainQuantity.t

  (* Elementary charge `e = 1.602176634e-19 C` (exact). *)
  val eCharge : UncertainQuantity.t

  (* Boltzmann constant `k_B = 1.380649e-23 J/K` (exact). *)
  val kB : UncertainQuantity.t

  (* Avogadro constant `N_A = 6.02214076e23 mol^-1` (exact). *)
  val nA : UncertainQuantity.t

  (* Luminous efficacy `K_cd = 683 lm/W` (exact). *)
  val kCd : UncertainQuantity.t

  (* Caesium-133 hyperfine transition frequency `Delta_nu_Cs = 9192631770 Hz` (exact). *)
  val deltaNuCs : UncertainQuantity.t

  (* ---- Key CODATA 2022 Derived & Measured Constants ---- *)

  (* Newtonian constant of gravitation `G` (CODATA 2022, measured). *)
  val gravG : UncertainQuantity.t

  (* Vacuum electric permittivity `eps_0` (CODATA 2022, measured). *)
  val eps0 : UncertainQuantity.t

  (* Vacuum magnetic permeability `mu_0` (CODATA 2022, measured). *)
  val mu0 : UncertainQuantity.t

  (* Characteristic impedance of vacuum `Z_0 = mu_0 * c`. *)
  val z0 : UncertainQuantity.t

  (* Fine-structure constant `alpha` (dimensionless, CODATA 2022). *)
  val alpha : UncertainQuantity.t

  (* Electron mass `m_e` (CODATA 2022). *)
  val mElectron : UncertainQuantity.t

  (* Proton mass `m_p` (CODATA 2022). *)
  val mProton : UncertainQuantity.t

  (* Neutron mass `m_n` (CODATA 2022). *)
  val mNeutron : UncertainQuantity.t

  (* Muon mass `m_mu` (CODATA 2022). *)
  val mMuon : UncertainQuantity.t

  (* Atomic mass constant `m_u = 1 Da` (CODATA 2022). *)
  val atomicMassUnit : UncertainQuantity.t

  (* Rydberg constant `R_inf` (CODATA 2022). *)
  val rydberg : UncertainQuantity.t

  (* Bohr radius `a_0` (CODATA 2022). *)
  val bohrRadius : UncertainQuantity.t

  (* Hartree energy `E_h` (CODATA 2022). *)
  val hartreeEnergy : UncertainQuantity.t

  (* Stefan-Boltzmann constant `sigma` (exact derived from 2019 SI). *)
  val stefanBoltzmann : UncertainQuantity.t

  (* Molar gas constant `R = N_A * k_B` (exact). *)
  val gasConstantR : UncertainQuantity.t

  (* Faraday constant `F = N_A * e` (exact). *)
  val faraday : UncertainQuantity.t

  (* Bohr magneton `mu_B` (CODATA 2022). *)
  val bohrMagneton : UncertainQuantity.t

  (* Nuclear magneton `mu_N` (CODATA 2022). *)
  val nuclearMagneton : UncertainQuantity.t

  (* Standard acceleration of gravity `g_0 = 9.80665 m/s^2` (exact). *)
  val g0 : UncertainQuantity.t

  (* Standard atmosphere `atm = 101325 Pa` (exact). *)
  val atmStd : UncertainQuantity.t

  (* ---- IAU 2012 / 2015 Nominal Astronomical Constants ---- *)

  (* Exact IAU 2012 Astronomical Unit (`149597870700 m`). *)
  val au : UncertainQuantity.t

  (* Exact parsec (`648000 / pi * AU`). *)
  val parsec : UncertainQuantity.t

  (* Exact Julian light-year (`c * 365.25 d`). *)
  val lightYear : UncertainQuantity.t

  (* IAU 2015 nominal solar mass parameter `GM_sun`. *)
  val gmSun : UncertainQuantity.t

  (* IAU 2015 nominal terrestrial mass parameter `GM_earth`. *)
  val gmEarth : UncertainQuantity.t

  (* IAU 2015 nominal solar equatorial radius `R_sun`. *)
  val solarRadius : UncertainQuantity.t

  (* IAU 2015 nominal solar luminosity `L_sun`. *)
  val solarLuminosity : UncertainQuantity.t
end
```

#### 13. `lib/units/static_dim_qty_sig.sml` (`STATIC_DIM_QTY`)

```sml
(* Signature of a freshly minted opaque static linear dimension created by
   `StaticDimFn`.

   Area: Science and engineering *)
signature STATIC_DIM_QTY =
sig
  (* Fresh opaque phantom dimension tag minted by functor application. *)
  type dim

  (* Linear quantity in canonical base unit of `dim`. *)
  type t

  (* Runtime `Unit.t` corresponding to canonical unit `1.0` of `t`. *)
  val canonicalUnit : Unit.t

  (* Zero quantity (`0.0`). *)
  val zero : t

  (* `fromCanonical x` wraps canonical magnitude `x` in `t`. *)
  val fromCanonical : real -> t

  (* `toCanonical q` unwraps `q` to its canonical `real` magnitude. *)
  val toCanonical : t -> real

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `abs a` returns `|a|`. *)
  val abs : t -> t

  (* `scale (k, a)` returns `k * a`. *)
  val scale : real * t -> t

  (* `ratio (a, b)` returns the dimensionless ratio `a / b`. *)
  val ratio : t * t -> real

  (* `compare (a, b)` compares `a` and `b`. *)
  val compare : t * t -> order

  (* `toDyn q` converts `q` losslessly to a dynamic `Quantity.t`. *)
  val toDyn : t -> Quantity.t

  (* `fromDyn q` checks `q` against `canonicalUnit` and converts into `t`. *)
  val fromDyn : Quantity.t -> t
end
```

#### 14. `lib/units/static_affine_qty_sig.sml` (`STATIC_AFFINE_QTY`)

```sml
(* Signature of a freshly minted opaque static affine point/delta pair created
   by `StaticAffineFn` (preventing point+point addition at compile time).

   Area: Science and engineering *)
signature STATIC_AFFINE_QTY =
sig
  (* Fresh opaque phantom tag minted by functor application. *)
  type dim

  (* Absolute affine coordinate point. *)
  type point

  (* Relative linear displacement / delta. *)
  type delta

  (* Runtime canonical affine unit for `point`. *)
  val pointUnit : Unit.t

  (* Runtime canonical linear delta unit for `delta`. *)
  val deltaUnit : Unit.t

  (* `pointFromCanonical x` wraps canonical coordinate `x` as a `point`. *)
  val pointFromCanonical : real -> point

  (* `pointToCanonical p` unwraps `p` to its canonical `real` coordinate. *)
  val pointToCanonical : point -> real

  (* `deltaFromCanonical x` wraps canonical displacement `x` as a `delta`. *)
  val deltaFromCanonical : real -> delta

  (* `deltaToCanonical d` unwraps `d` to its canonical `real` displacement. *)
  val deltaToCanonical : delta -> real

  (* `pointAdd (p, d)` shifts `p` by relative `d`. *)
  val pointAdd : point * delta -> point

  (* `pointSub (p1, p2)` computes relative displacement `p1 - p2`. *)
  val pointSub : point * point -> delta

  (* `deltaAdd (a, b)` sums two relative displacements. *)
  val deltaAdd : delta * delta -> delta

  (* `deltaSub (a, b)` subtracts two relative displacements. *)
  val deltaSub : delta * delta -> delta

  (* `deltaScale (k, d)` scales relative displacement `d` by `k`. *)
  val deltaScale : real * delta -> delta

  (* `comparePoint (a, b)` orders two absolute points. *)
  val comparePoint : point * point -> order

  (* `pointToDyn p` converts `p` to a dynamic `Quantity.point`. *)
  val pointToDyn : point -> Quantity.point

  (* `pointFromDyn p` checks and converts dynamic `Quantity.point` to `point`. *)
  val pointFromDyn : Quantity.point -> point

  (* `deltaToDyn d` converts `d` to a dynamic `Quantity.t`. *)
  val deltaToDyn : delta -> Quantity.t

  (* `deltaFromDyn q` checks and converts dynamic `Quantity.t` to `delta`. *)
  val deltaFromDyn : Quantity.t -> delta
end
```

#### 15. `lib/units/static_qty_sig.sml` (`STATIC_QTY`)

```sml
(* Ergonomic Standard ML '97 compile-time static dimensional layer using
   concrete phantom types (`'d qty` for linear/relative quantities and
   `'d point` for affine absolute scales) across 38 standard SI/engineering
   dimensions, avoiding HM difference-list occurs-check and value-restriction
   hazards while providing curated cross-dimension combinators and lossless
   bridges to dynamic `Quantity.t`.

   Area: Science and engineering *)
signature STATIC_QTY =
sig
  (* ---- Concrete Phantom Dimension Tags ---- *)

  (* Phantom tag for dimensionless scalars (`1`). *)
  type dimensionless
  (* Phantom tag for length (`L`). *)
  type length
  (* Phantom tag for mass (`M`). *)
  type mass
  (* Phantom tag for time (`T`). *)
  type time
  (* Phantom tag for electric current (`I`). *)
  type current
  (* Phantom tag for temperature (`Theta`). *)
  type temp
  (* Phantom tag for amount of substance (`N`). *)
  type amount
  (* Phantom tag for luminous intensity (`J`). *)
  type luminosity
  (* Phantom tag for information capacity (`Info`). *)
  type info
  (* Phantom tag for plane angle (`KindAngle`). *)
  type angle
  (* Phantom tag for solid angle (`KindSolidAngle`). *)
  type solid_angle
  (* Phantom tag for area (`L^2`). *)
  type area
  (* Phantom tag for volume (`L^3`). *)
  type volume
  (* Phantom tag for velocity (`L/T`). *)
  type velocity
  (* Phantom tag for acceleration (`L/T^2`). *)
  type acceleration
  (* Phantom tag for force (`M*L/T^2`). *)
  type force
  (* Phantom tag for energy (`M*L^2/T^2`, `KindEnergy`). *)
  type energy
  (* Phantom tag for torque (`M*L^2/T^2`, `KindTorque`, statically distinct from `energy`). *)
  type torque
  (* Phantom tag for power (`M*L^2/T^3`). *)
  type power
  (* Phantom tag for pressure / stress (`M/(L*T^2)`). *)
  type pressure
  (* Phantom tag for periodic frequency (`1/T`, `KindFrequency`). *)
  type frequency
  (* Phantom tag for angular velocity (`rad/s`, `KindAngularVelocity`). *)
  type angular_vel
  (* Phantom tag for radionuclide activity (`Bq`, `KindActivity`). *)
  type activity
  (* Phantom tag for electric charge (`I*T`). *)
  type charge
  (* Phantom tag for electric potential (`V`). *)
  type voltage
  (* Phantom tag for electric resistance (`ohm`). *)
  type resistance
  (* Phantom tag for electric conductance (`S`). *)
  type conductance
  (* Phantom tag for electric capacitance (`F`). *)
  type capacitance
  (* Phantom tag for inductance (`H`). *)
  type inductance
  (* Phantom tag for magnetic flux (`Wb`). *)
  type magnetic_flux
  (* Phantom tag for magnetic flux density (`T`). *)
  type magnetic_field
  (* Phantom tag for mass density (`M/L^3`). *)
  type density
  (* Phantom tag for linear momentum (`M*L/T`). *)
  type momentum
  (* Phantom tag for dynamic viscosity (`Pa*s`). *)
  type dynamic_viscosity
  (* Phantom tag for entropy / heat capacity (`J/K`). *)
  type entropy
  (* Phantom tag for molar mass (`kg/mol`). *)
  type molar_mass
  (* Phantom tag for molar concentration (`mol/m^3`). *)
  type concentration
  (* Phantom tag for ionizing absorbed dose (`Gy`, `KindAbsorbedDose`). *)
  type absorbed_dose
  (* Phantom tag for ionizing equivalent dose (`Sv`, `KindEquivalentDose`). *)
  type equivalent_dose

  (* ---- Core Phantom Quantity Types ---- *)

  (* Compile-time dimension-checked linear or relative quantity stored in canonical SI base value. *)
  type 'd qty

  (* Compile-time dimension-checked affine absolute point (e.g., `temp point` for `degC`/`degF`/`K`). *)
  type 'd point

  (* Runtime dimension witness tying static phantom `'d` to its canonical `Unit.t` for dynamic bridging. *)
  type 'd dim_tag

  (* ---- Runtime Witness Tags for Dynamic Bridges ---- *)

  (* Tag for `dimensionless` (`SiUnits.one`). *)
  val tagDimensionless : dimensionless dim_tag
  (* Tag for `length` (`SiUnits.meter`). *)
  val tagLength : length dim_tag
  (* Tag for `mass` (`SiUnits.kilogram`). *)
  val tagMass : mass dim_tag
  (* Tag for `time` (`SiUnits.second`). *)
  val tagTime : time dim_tag
  (* Tag for `current` (`SiUnits.ampere`). *)
  val tagCurrent : current dim_tag
  (* Tag for `temp` (`SiUnits.kelvin`). *)
  val tagTemp : temp dim_tag
  (* Tag for `amount` (`SiUnits.mole`). *)
  val tagAmount : amount dim_tag
  (* Tag for `luminosity` (`SiUnits.candela`). *)
  val tagLuminosity : luminosity dim_tag
  (* Tag for `info` (`SiUnits.bit`). *)
  val tagInfo : info dim_tag
  (* Tag for `angle` (`SiUnits.radian`). *)
  val tagAngle : angle dim_tag
  (* Tag for `solid_angle` (`SiUnits.steradian`). *)
  val tagSolidAngle : solid_angle dim_tag
  (* Tag for `area` (`m^2`). *)
  val tagArea : area dim_tag
  (* Tag for `volume` (`m^3`). *)
  val tagVolume : volume dim_tag
  (* Tag for `velocity` (`m/s`). *)
  val tagVelocity : velocity dim_tag
  (* Tag for `acceleration` (`m/s^2`). *)
  val tagAcceleration : acceleration dim_tag
  (* Tag for `force` (`N`). *)
  val tagForce : force dim_tag
  (* Tag for `energy` (`J`). *)
  val tagEnergy : energy dim_tag
  (* Tag for `torque` (`N*m`, `KindTorque`). *)
  val tagTorque : torque dim_tag
  (* Tag for `power` (`W`). *)
  val tagPower : power dim_tag
  (* Tag for `pressure` (`Pa`). *)
  val tagPressure : pressure dim_tag
  (* Tag for `frequency` (`Hz`). *)
  val tagFrequency : frequency dim_tag
  (* Tag for `angular_vel` (`rad/s`). *)
  val tagAngularVel : angular_vel dim_tag
  (* Tag for `activity` (`Bq`). *)
  val tagActivity : activity dim_tag
  (* Tag for `charge` (`C`). *)
  val tagCharge : charge dim_tag
  (* Tag for `voltage` (`V`). *)
  val tagVoltage : voltage dim_tag
  (* Tag for `resistance` (`ohm`). *)
  val tagResistance : resistance dim_tag
  (* Tag for `conductance` (`S`). *)
  val tagConductance : conductance dim_tag
  (* Tag for `capacitance` (`F`). *)
  val tagCapacitance : capacitance dim_tag
  (* Tag for `inductance` (`H`). *)
  val tagInductance : inductance dim_tag
  (* Tag for `magnetic_flux` (`Wb`). *)
  val tagMagneticFlux : magnetic_flux dim_tag
  (* Tag for `magnetic_field` (`T`). *)
  val tagMagneticField : magnetic_field dim_tag
  (* Tag for `density` (`kg/m^3`). *)
  val tagDensity : density dim_tag
  (* Tag for `momentum` (`kg*m/s`). *)
  val tagMomentum : momentum dim_tag
  (* Tag for `dynamic_viscosity` (`Pa*s`). *)
  val tagDynamicViscosity : dynamic_viscosity dim_tag
  (* Tag for `entropy` (`J/K`). *)
  val tagEntropy : entropy dim_tag
  (* Tag for `molar_mass` (`kg/mol`). *)
  val tagMolarMass : molar_mass dim_tag
  (* Tag for `concentration` (`mol/m^3`). *)
  val tagConcentration : concentration dim_tag
  (* Tag for `absorbed_dose` (`Gy`). *)
  val tagAbsorbedDose : absorbed_dose dim_tag
  (* Tag for `equivalent_dose` (`Sv`). *)
  val tagEquivalentDose : equivalent_dose dim_tag

  (* ---- Polymorphic Same-Dimension Operations ---- *)

  (* `zero ()` returns the zero quantity `0.0` at any linear dimension `'d`. *)
  val zero : unit -> 'd qty

  (* `add (a, b)` sums two quantities of identical static dimension `'d`. *)
  val add : 'd qty * 'd qty -> 'd qty

  (* `sub (a, b)` subtracts two quantities of identical static dimension `'d`. *)
  val sub : 'd qty * 'd qty -> 'd qty

  (* `neg a` negates `a`. *)
  val neg : 'd qty -> 'd qty

  (* `abs a` takes the absolute value of `a`. *)
  val abs : 'd qty -> 'd qty

  (* `scale (k, a)` multiplies `a` by dimensionless `real` scalar `k`. *)
  val scale : real * 'd qty -> 'd qty

  (* `ratio (a, b)` returns the dimensionless ratio `a / b` of two identically dimensioned quantities. *)
  val ratio : 'd qty * 'd qty -> real

  (* `compare (a, b)` orders two identically dimensioned quantities. *)
  val compare : 'd qty * 'd qty -> order

  (* `min (a, b)` returns the smaller of `a` and `b`. *)
  val min : 'd qty * 'd qty -> 'd qty

  (* `max (a, b)` returns the larger of `a` and `b`. *)
  val max : 'd qty * 'd qty -> 'd qty

  (* `clamp {lo, hi} x` clamps `x` into `[lo, hi]`. *)
  val clamp : {lo : 'd qty, hi : 'd qty} -> 'd qty -> 'd qty

  (* `lerp (a, b, t)` linearly interpolates `a + t * (b - a)`. *)
  val lerp : 'd qty * 'd qty * real -> 'd qty

  (* `sum xs` returns the compensated sum of `xs`. *)
  val sum : 'd qty list -> 'd qty

  (* `mean xs` returns the arithmetic mean of non-empty `xs`. *)
  val mean : 'd qty list -> 'd qty

  (* `close {relTol, absTol} (a, b)` checks tolerance agreement in canonical base units. *)
  val close : {relTol : real, absTol : real} -> 'd qty * 'd qty -> bool

  (* ---- Affine Point Operations ---- *)

  (* `pointAdd (p, d)` shifts affine point `p` by relative displacement `d` of matching phantom `'d`. *)
  val pointAdd : 'd point * 'd qty -> 'd point

  (* `pointSub (p1, p2)` computes the relative displacement `p1 - p2` between two affine points. *)
  val pointSub : 'd point * 'd point -> 'd qty

  (* `pointCompare (p1, p2)` orders two affine points of dimension `'d`. *)
  val pointCompare : 'd point * 'd point -> order

  (* `pointMin (p1, p2)` returns the lower of `p1` and `p2`. *)
  val pointMin : 'd point * 'd point -> 'd point

  (* `pointMax (p1, p2)` returns the higher of `p1` and `p2`. *)
  val pointMax : 'd point * 'd point -> 'd point

  (* ---- Ergonomic Typed Constructors & Extractors ---- *)

  (* `meters x` and `inMeters q` construct and extract lengths in metres. *)
  val meters : real -> length qty
  val inMeters : length qty -> real

  (* `kilometers x` and `inKilometers q` construct and extract lengths in kilometres. *)
  val kilometers : real -> length qty
  val inKilometers : length qty -> real

  (* `feet x` and `inFeet q` construct and extract lengths in international feet. *)
  val feet : real -> length qty
  val inFeet : length qty -> real

  (* `inches x` and `inInches q` construct and extract lengths in international inches. *)
  val inches : real -> length qty
  val inInches : length qty -> real

  (* `miles x` and `inMiles q` construct and extract lengths in statute miles. *)
  val miles : real -> length qty
  val inMiles : length qty -> real

  (* `kilograms x` and `inKilograms q` construct and extract masses in kilograms. *)
  val kilograms : real -> mass qty
  val inKilograms : mass qty -> real

  (* `grams x` and `inGrams q` construct and extract masses in grams. *)
  val grams : real -> mass qty
  val inGrams : mass qty -> real

  (* `pounds x` and `inPounds q` construct and extract masses in avoirdupois pounds. *)
  val pounds : real -> mass qty
  val inPounds : mass qty -> real

  (* `seconds x` and `inSeconds q` construct and extract durations in seconds. *)
  val seconds : real -> time qty
  val inSeconds : time qty -> real

  (* `minutes x` and `inMinutes q` construct and extract durations in minutes. *)
  val minutes : real -> time qty
  val inMinutes : time qty -> real

  (* `hours x` and `inHours q` construct and extract durations in hours. *)
  val hours : real -> time qty
  val inHours : time qty -> real

  (* `kelvinPoint x` and `inKelvin p` construct and extract absolute temperatures in kelvins. *)
  val kelvinPoint : real -> temp point
  val inKelvin : temp point -> real

  (* `celsiusPoint x` and `inCelsius p` construct and extract absolute temperatures in degrees Celsius. *)
  val celsiusPoint : real -> temp point
  val inCelsius : temp point -> real

  (* `fahrenheitPoint x` and `inFahrenheit p` construct and extract absolute temperatures in degrees Fahrenheit. *)
  val fahrenheitPoint : real -> temp point
  val inFahrenheit : temp point -> real

  (* `kelvinDelta x` and `inKelvinDelta d` construct and extract relative temperature intervals in kelvins/Celsius. *)
  val kelvinDelta : real -> temp qty
  val inKelvinDelta : temp qty -> real

  (* `fahrenheitDelta x` and `inFahrenheitDelta d` construct and extract relative temperature intervals in degrees Fahrenheit. *)
  val fahrenheitDelta : real -> temp qty
  val inFahrenheitDelta : temp qty -> real

  (* `radians x` and `inRadians a` construct and extract plane angles in radians. *)
  val radians : real -> angle qty
  val inRadians : angle qty -> real

  (* `degrees x` and `inDegrees a` construct and extract plane angles in degrees. *)
  val degrees : real -> angle qty
  val inDegrees : angle qty -> real

  (* `metersPerSec x` and `inMetersPerSec v` construct and extract speeds in m/s. *)
  val metersPerSec : real -> velocity qty
  val inMetersPerSec : velocity qty -> real

  (* `kmPerHour x` and `inKmPerHour v` construct and extract speeds in km/h. *)
  val kmPerHour : real -> velocity qty
  val inKmPerHour : velocity qty -> real

  (* `milesPerHour x` and `inMilesPerHour v` construct and extract speeds in mph. *)
  val milesPerHour : real -> velocity qty
  val inMilesPerHour : velocity qty -> real

  (* `metersPerSec2 x` and `inMetersPerSec2 a` construct and extract accelerations in m/s^2. *)
  val metersPerSec2 : real -> acceleration qty
  val inMetersPerSec2 : acceleration qty -> real

  (* `newtons x` and `inNewtons f` construct and extract forces in newtons. *)
  val newtons : real -> force qty
  val inNewtons : force qty -> real

  (* `joules x` and `inJoules e` construct and extract energies in joules. *)
  val joules : real -> energy qty
  val inJoules : energy qty -> real

  (* `newtonMeters x` and `inNewtonMeters tau` construct and extract torques in N*m (distinct from energy). *)
  val newtonMeters : real -> torque qty
  val inNewtonMeters : torque qty -> real

  (* `watts x` and `inWatts p` construct and extract powers in watts. *)
  val watts : real -> power qty
  val inWatts : power qty -> real

  (* `pascals x` and `inPascals p` construct and extract pressures in pascals. *)
  val pascals : real -> pressure qty
  val inPascals : pressure qty -> real

  (* `bars x` and `inBars p` construct and extract pressures in bar. *)
  val bars : real -> pressure qty
  val inBars : pressure qty -> real

  (* `psi x` and `inPsi p` construct and extract pressures in psi. *)
  val psi : real -> pressure qty
  val inPsi : pressure qty -> real

  (* `hertz x` and `inHertz f` construct and extract periodic frequencies in Hz. *)
  val hertz : real -> frequency qty
  val inHertz : frequency qty -> real

  (* `amperes x` and `inAmperes i` construct and extract currents in amperes. *)
  val amperes : real -> current qty
  val inAmperes : current qty -> real

  (* `volts x` and `inVolts v` construct and extract electric potentials in volts. *)
  val volts : real -> voltage qty
  val inVolts : voltage qty -> real

  (* `ohms x` and `inOhms r` construct and extract resistances in ohms. *)
  val ohms : real -> resistance qty
  val inOhms : resistance qty -> real

  (* `bytes x` and `inBytes b` construct and extract data sizes in bytes. *)
  val bytes : real -> info qty
  val inBytes : info qty -> real

  (* `kibibytes x` and `inKibibytes b` construct and extract data sizes in KiB. *)
  val kibibytes : real -> info qty
  val inKibibytes : info qty -> real

  (* ---- Curated Cross-Dimension Physics & Engineering Combinators ---- *)

  (* `areaFromLengths (w, h)` computes area `w * h`. *)
  val areaFromLengths : length qty * length qty -> area qty

  (* `volumeFromAreaLength (a, h)` computes volume `a * h`. *)
  val volumeFromAreaLength : area qty * length qty -> volume qty

  (* `velocityFromLengthTime (d, t)` computes velocity `d / t`. *)
  val velocityFromLengthTime : length qty * time qty -> velocity qty

  (* `lengthFromVelocityTime (v, t)` computes distance `v * t`. *)
  val lengthFromVelocityTime : velocity qty * time qty -> length qty

  (* `timeFromLengthVelocity (d, v)` computes travel time `d / v`. *)
  val timeFromLengthVelocity : length qty * velocity qty -> time qty

  (* `accelFromVelocityTime (dv, t)` computes acceleration `dv / t`. *)
  val accelFromVelocityTime : velocity qty * time qty -> acceleration qty

  (* `velocityFromAccelTime (a, t)` computes velocity change `a * t`. *)
  val velocityFromAccelTime : acceleration qty * time qty -> velocity qty

  (* `forceFromMassAccel (m, a)` computes Newton's second law `F = m * a`. *)
  val forceFromMassAccel : mass qty * acceleration qty -> force qty

  (* `accelFromForceMass (f, m)` computes `a = F / m`. *)
  val accelFromForceMass : force qty * mass qty -> acceleration qty

  (* `energyFromForceLength (f, d)` computes mechanical work `W = F * d`. *)
  val energyFromForceLength : force qty * length qty -> energy qty

  (* `torqueFromForceLength (f, r)` computes torque `tau = F * r` (distinct static type from `energy`). *)
  val torqueFromForceLength : force qty * length qty -> torque qty

  (* `powerFromEnergyTime (e, t)` computes `P = E / t`. *)
  val powerFromEnergyTime : energy qty * time qty -> power qty

  (* `energyFromPowerTime (p, t)` computes `E = P * t`. *)
  val energyFromPowerTime : power qty * time qty -> energy qty

  (* `pressureFromForceArea (f, a)` computes `p = F / A`. *)
  val pressureFromForceArea : force qty * area qty -> pressure qty

  (* `forceFromPressureArea (p, a)` computes `F = p * A`. *)
  val forceFromPressureArea : pressure qty * area qty -> force qty

  (* `densityFromMassVolume (m, v)` computes `rho = m / V`. *)
  val densityFromMassVolume : mass qty * volume qty -> density qty

  (* `massFromDensityVolume (rho, v)` computes `m = rho * V`. *)
  val massFromDensityVolume : density qty * volume qty -> mass qty

  (* `momentumFromMassVelocity (m, v)` computes `p = m * v`. *)
  val momentumFromMassVelocity : mass qty * velocity qty -> momentum qty

  (* `freqFromPeriod t` computes `f = 1 / T`. *)
  val freqFromPeriod : time qty -> frequency qty

  (* `periodFromFreq f` computes `T = 1 / f`. *)
  val periodFromFreq : frequency qty -> time qty

  (* `angularVelFromAngleTime (theta, t)` computes `omega = theta / t`. *)
  val angularVelFromAngleTime : angle qty * time qty -> angular_vel qty

  (* `voltageFromCurrentResistance (i, r)` computes Ohm's law `V = I * R`. *)
  val voltageFromCurrentResistance : current qty * resistance qty -> voltage qty

  (* `powerFromVoltageCurrent (v, i)` computes electrical power `P = V * I`. *)
  val powerFromVoltageCurrent : voltage qty * current qty -> power qty

  (* `chargeFromCurrentTime (i, t)` computes electric charge `Q = I * t`. *)
  val chargeFromCurrentTime : current qty * time qty -> charge qty

  (* `kineticEnergy (m, v)` computes `0.5 * m * v^2`. *)
  val kineticEnergy : mass qty * velocity qty -> energy qty

  (* `potentialEnergy (m, g, h)` computes gravitational potential energy `m * g * h`. *)
  val potentialEnergy : mass qty * acceleration qty * length qty -> energy qty

  (* `sinAngle a` computes `sin(a)` from a typed `angle qty`. *)
  val sinAngle : angle qty -> real

  (* `cosAngle a` computes `cos(a)` from a typed `angle qty`. *)
  val cosAngle : angle qty -> real

  (* `tanAngle a` computes `tan(a)` from a typed `angle qty`. *)
  val tanAngle : angle qty -> real

  (* `atan2Same (y, x)` computes `atan2(y, x)` as an `angle qty` for two quantities of identical static dimension `'d`. *)
  val atan2Same : 'd qty * 'd qty -> angle qty

  (* ---- Lossless Dynamic `Quantity` Bridges ---- *)

  (* `tagUnit tag` returns the canonical SI `Unit.t` associated with witness `tag`. *)
  val tagUnit : 'd dim_tag -> Unit.t

  (* `toDyn tag q` converts static `q` into a dynamic `Quantity.t` in `tagUnit tag`. *)
  val toDyn : 'd dim_tag -> 'd qty -> Quantity.t

  (* `fromDyn tag q` validates dynamic `q` against `tagUnit tag` and wraps it as a static `'d qty`. *)
  val fromDyn : 'd dim_tag -> Quantity.t -> 'd qty

  (* `pointToDyn tag p` converts static affine point `p` to dynamic `Quantity.point`. *)
  val pointToDyn : 'd dim_tag -> 'd point -> Quantity.point

  (* `pointFromDyn tag p` validates dynamic `p` against `tagUnit tag` and wraps it as `'d point`. *)
  val pointFromDyn : 'd dim_tag -> Quantity.point -> 'd point
end
```

#### 16. `lib/units/ucum_sig.sml` (`UCUM`)

```sml
(* Unified Code for Units of Measure (UCUM v2.1, Regenstrief Institute / ISO
   11240) parser, validator, formatter, canonicalizer, and non-linear special
   unit evaluator over the demand-loaded `ucum-essence.xml` table.

   Area: Science and engineering *)
signature UCUM =
sig
  (* UCUM code sensitivity mode. *)
  datatype code_mode =
      CaseSensitive   (* Official UCUM `c/s` case-sensitive syntax (recommended default). *)
    | CaseInsensitive (* Official UCUM `c/i` case-insensitive syntax. *)

  (* Curly-brace annotation preserved alongside a parsed UCUM expression (e.g., `{RBC}`, `{beats}`). *)
  type annotation = {
    text : string,
    position : int
  }

  (* Parsed UCUM expression carrying the resolved `Unit.t`, any `{annotations}`, and optional `[arbitrary]` unit marker. *)
  type parsed = {
    unit : Unit.t,
    annotations : annotation list,
    arbitrary : string option,
    canonicalCode : string
  }

  (* Supported UCUM specification version (`"2.1"`). *)
  val ucumVersion : string

  (* `parse code` parses a case-sensitive UCUM v2.1 unit expression under `UnitLimits.default`. *)
  val parse : string -> parsed

  (* `parseWith {mode, limits} code` parses a UCUM expression using `mode` and DoS `limits`. *)
  val parseWith : {mode : code_mode, limits : UnitLimits.t} -> string -> parsed

  (* `parseQuantity text` parses `"value ucum_code"` into a `Quantity.t` (or raises on affine/special non-linear units). *)
  val parseQuantity : string -> Quantity.t

  (* `validate {mode} code` returns `NONE` when `code` is valid UCUM v2.1, or `SOME detail` on syntax/semantic errors. *)
  val validate : {mode : code_mode} -> string -> UnitError.detail option

  (* `format {mode} u` formats `u` as a UCUM v2.1 expression in `mode`. *)
  val format : {mode : code_mode} -> Unit.t -> string

  (* `formatCanonical u` formats `u` reduced to the seven UCUM canonical base units (`m`, `g`, `s`, `rad`, `K`, `C`, `cd`). *)
  val formatCanonical : Unit.t -> {factor : real, code : string}

  (* `isCommensurable (codeA, codeB)` checks official UCUM commensurability between two UCUM expressions (ignoring annotations and ISO kinds). *)
  val isCommensurable : string * string -> bool

  (* `convert {value, fromCode, toCode}` converts `value` between two commensurable UCUM codes, including all 21 UCUM special non-linear units (`Cel`, `[degF]`, `[degRe]`, `[pH]`, `B`, `B[SPL]`, `B[V]`, `B[W]`, `Np`, `bit_s`, `[p'diop]`, `%[slope]`, `[mesh_i]`, `[Ch]`, etc.). *)
  val convert : {value : real, fromCode : string, toCode : string} -> real

  (* `isSpecialCode code` returns `true` iff `code` denotes a UCUM non-linear special unit. *)
  val isSpecialCode : string -> bool

  (* `specialUnitIds ()` returns the sorted list of all 21 built-in UCUM special unit codes. *)
  val specialUnitIds : unit -> string list
end
```

#### 17. `lib/units/udunits_sig.sml` (`UDUNITS`)

```sml
(* Unidata UDUNITS-2 and CF-Conventions unit parser, formatter, logarithmic
   unit evaluator, and reference-epoch time-axis codec (`"seconds since ..."`,
   `"days since ..."`) bridged directly to `lib/calendar`.

   Area: Science and engineering *)
signature UDUNITS =
sig
  (* CF-Conventions calendar variant attached to a reference-epoch time axis. *)
  datatype cf_calendar =
      CfStandard           (* Mixed Julian/Gregorian reform cutover (`1582-10-15`, CF default). *)
    | CfGregorian          (* Alias of `CfStandard` per CF-1.11. *)
    | CfProlepticGregorian (* Proleptic Gregorian calendar (`CalendarSystem.Gregorian`). *)
    | CfJulian             (* Proleptic Julian calendar (`CalendarSystem.Julian`). *)
    | CfNoLeap             (* Fixed 365-day calendar without leap days (`365_day`). *)
    | CfAllLeap            (* Fixed 366-day calendar where every year is a leap year (`366_day`). *)
    | Cf360Day             (* Idealized 12 x 30 = 360-day climate model calendar (`360_day`). *)

  (* Reference-epoch time unit such as `"days since 1970-01-01 00:00:00 UTC"`. *)
  type time_ref = {
    unit : Unit.t,            (* Time step unit (e.g., `second`, `hour`, `day`). *)
    origin : DateTime.instant,(* Resolved reference timestamp instant. *)
    calendar : cf_calendar    (* CF calendar model governing date arithmetic. *)
  }

  (* Result of parsing a UDUNITS-2 specification string. *)
  datatype parsed =
      UdUnit of Unit.t       (* Ordinary linear, affine, or logarithmic UDUNITS-2 unit (incl. `lg(re 1 mW)`). *)
    | UdTimeRef of time_ref  (* Epoch-referenced CF time unit (`"<time_unit> since <timestamp>"`). *)

  (* Supported UDUNITS-2 compatibility version (`"2.2.28"`). *)
  val udunitsVersion : string

  (* `parse spec` parses any UDUNITS-2 unit or CF `"since"`/`"after"`/`"from"`/`"ref"`/`"@"` expression under `UnitLimits.default`. *)
  val parse : string -> parsed

  (* `parseWith {limits, calendar} spec` parses a UDUNITS-2 specification enforcing `limits` and default CF `calendar`. *)
  val parseWith : {limits : UnitLimits.t, calendar : cf_calendar} -> string -> parsed

  (* `parseUnit spec` parses a non-epoch UDUNITS-2 unit expression; raises `UnitError.Error` (`ParseError`) on epoch time refs. *)
  val parseUnit : string -> Unit.t

  (* `parseTimeRef {calendar} spec` parses a CF `"<unit> since <timestamp>"` time reference unit. *)
  val parseTimeRef : {calendar : cf_calendar} -> string -> time_ref

  (* `format u` formats `u` in canonical UDUNITS-2 syntax (e.g., `"m s-1"`, `"degC"`). *)
  val format : Unit.t -> string

  (* `formatTimeRef tref` formats `tref` as `"<unit> since YYYY-MM-DD HH:MM:SS UTC"`. *)
  val formatTimeRef : time_ref -> string

  (* `offsetToInstant (tref, offset)` maps a numeric time-axis coordinate `offset` to a `DateTime.instant`. *)
  val offsetToInstant : time_ref * real -> DateTime.instant

  (* `instantToOffset (tref, inst)` maps a `DateTime.instant` to its numeric coordinate on `tref`. *)
  val instantToOffset : time_ref * DateTime.instant -> real

  (* `convertTimeRef {src, dst, offset}` converts a numeric coordinate from epoch `src` to epoch `dst`. *)
  val convertTimeRef : {src : time_ref, dst : time_ref, offset : real} -> real

  (* `isCompatible (specA, specB)` tests UDUNITS-2 convertibility between two unit strings (ignoring ISO kinds). *)
  val isCompatible : string * string -> bool

  (* `convert {value, fromSpec, toSpec}` converts `value` between two compatible UDUNITS-2 strings. *)
  val convert : {value : real, fromSpec : string, toSpec : string} -> real

  (* `calendarToString c` returns the official CF-Conventions calendar attribute name (e.g., `"proleptic_gregorian"`, `"360_day"`). *)
  val calendarToString : cf_calendar -> string

  (* `calendarFromString s` parses an official CF-Conventions calendar attribute string. *)
  val calendarFromString : string -> cf_calendar option
end
```

#### 18. `lib/units/unit_format_sig.sml` (`UNIT_FORMAT`)

```sml
(* Human / Pint / SI expression parser and multi-style formatter supporting
   ASCII, Unicode superscripts and symbols, `lib/pretty` documents, LaTeX
   math, LaTeX `siunitx` (`\qty{...}{...}`), UCUM, UDUNITS-2, mixed compound
   quantities (`5 ft 11 in`), and metrological uncertainty notation.

   Area: Science and engineering *)
signature UNIT_FORMAT =
sig
  (* Output notation style for units and quantities. *)
  datatype style =
      StyleAscii    (* 7-bit ASCII notation (`"m/s^2"`, `"degC"`, `"um"`, `"ohm"`). *)
    | StyleUnicode  (* Rich UTF-8 notation (`m*s^-2` with middle dot, superscripts, degree/mu/ohm). *)
    | StyleLatex    (* LaTeX math mode (`"\\mathrm{m\\cdot s^{-2}}"`). *)
    | StyleSiunitx  (* LaTeX `siunitx` macros (`"\\qty{9.81}{\\metre\\per\\second\\squared}"`). *)
    | StyleUcum     (* Canonical UCUM v2.1 case-sensitive notation (`"m.s-2"`). *)
    | StyleUdunits  (* Canonical UDUNITS-2 notation (`"m s-2"`). *)

  (* Display style for `UncertainQuantity.t` values. *)
  datatype unc_style =
      UncParen          (* Concise PDG/CODATA parenthesis notation (`"1.234(56) m/s"`). *)
    | UncPlusMinus      (* UTF-8 plus-minus notation. *)
    | UncPlusMinusAscii (* 7-bit ASCII `"+/-"` notation (`"1.234 +/- 0.056 m/s"`). *)

  (* Formatting options for units, dimensions, and quantities. *)
  type fmt_config = {
    style : style,          (* Target output notation style. *)
    sigDigits : int option, (* Optional significant-digit count (`NONE` uses shortest round-trip). *)
    uncStyle : unc_style,   (* Uncertainty formatting convention. *)
    uncDigits : int,        (* Significant uncertainty digits for `UncParen` (`1` or `2`). *)
    useSlash : bool,        (* Render negative powers with `/` (`"m/s"`) instead of `"m*s^-1"`. *)
    showKind : bool         (* Append ISO 80000 kind annotation when non-plain. *)
  }

  (* Default ASCII-safe configuration (`StyleAscii`, `useSlash = true`, `uncDigits = 2`, `showKind = false`). *)
  val defaultConfig : fmt_config

  (* Default Unicode publication configuration (`StyleUnicode`, `UncPlusMinus`). *)
  val unicodeConfig : fmt_config

  (* Default LaTeX `siunitx` configuration (`StyleSiunitx`). *)
  val siunitxConfig : fmt_config

  (* ---- Parsing (Human / Pint / Unicode / Mixed Units) ---- *)

  (* `parseUnit text` parses a human/Pint/SI unit expression against `UnitRegistry.default` (accepting ASCII and UTF-8 superscripts/symbols). *)
  val parseUnit : string -> Unit.t

  (* `parseUnitWith {registry, limits} text` parses a unit expression against `registry` under DoS `limits`. *)
  val parseUnitWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Unit.t

  (* `parseQuantity text` parses `"value unit"` (e.g., `"9.80665 m/s^2"`, `"60 mph"`, `"25 degC"` rejected for affine) into `Quantity.t`. *)
  val parseQuantity : string -> Quantity.t

  (* `parseQuantityWith {registry, limits} text` parses a linear quantity against `registry` under `limits`. *)
  val parseQuantityWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Quantity.t

  (* `parsePoint text` parses an affine or linear absolute quantity such as `"25 degC"` or `"68 degF"` into `Quantity.point`. *)
  val parsePoint : string -> Quantity.point

  (* `parseExact text` parses an exact decimal or rational quantity `"p/q unit"` into `ExactQuantity.t`. *)
  val parseExact : string -> ExactQuantity.t

  (* `parseUncertain text` parses `"1.234(56) m/s"` or `"1.234 +/- 0.056 m/s"` into `UncertainQuantity.t`. *)
  val parseUncertain : string -> UncertainQuantity.t

  (* `parseMixed text` parses a compound mixed-unit string such as `"5 ft 11.5 in"` or `"2 h 30 min 15 s"` into a list of `Quantity.t` terms. *)
  val parseMixed : string -> Quantity.t list

  (* ---- Formatting ---- *)

  (* `formatUnit cfg u` renders `u` according to `cfg`. *)
  val formatUnit : fmt_config -> Unit.t -> string

  (* `formatDimension cfg d` renders `d` according to `cfg`. *)
  val formatDimension : fmt_config -> Dimension.t -> string

  (* `formatQuantity cfg q` renders `q` according to `cfg`. *)
  val formatQuantity : fmt_config -> Quantity.t -> string

  (* `formatPoint cfg p` renders affine point `p` according to `cfg`. *)
  val formatPoint : fmt_config -> Quantity.point -> string

  (* `formatExact cfg q` renders exact rational quantity `q` according to `cfg`. *)
  val formatExact : fmt_config -> ExactQuantity.t -> string

  (* `formatUncertain cfg q` renders uncertain quantity `q` according to `cfg`. *)
  val formatUncertain : fmt_config -> UncertainQuantity.t -> string

  (* `formatMixed cfg parts` renders a mixed-unit decomposition such as `"5 ft 11.65 in"`. *)
  val formatMixed : fmt_config -> Quantity.t list -> string

  (* `prettyUnit cfg u` builds a Wadler-Lindig `unit Pretty.doc` for `u`. *)
  val prettyUnit : fmt_config -> Unit.t -> unit Pretty.doc

  (* `prettyQuantity cfg q` builds a `unit Pretty.doc` for `q`. *)
  val prettyQuantity : fmt_config -> Quantity.t -> unit Pretty.doc

  (* `prettyUncertain cfg q` builds a `unit Pretty.doc` for `q`. *)
  val prettyUncertain : fmt_config -> UncertainQuantity.t -> unit Pretty.doc
end
```

#### 19. `lib/units/dim_analysis_sig.sml` (`DIM_ANALYSIS`)

```sml
(* Exact `Rational.t` dimensional analysis engine: Buckingham Pi theorem,
   scaling-law exponent solver, symbolic formula homogeneity checking,
   dimension-matrix rank and independence, and dimensional change of basis.

   Area: Science and engineering *)
signature DIM_ANALYSIS =
sig
  (* Named physical variable with its assigned `Dimension.t`. *)
  type var_spec = {
    name : string,
    dim : Dimension.t
  }

  (* Canonical dimensionless Pi group expressed as a product of variable powers. *)
  type pi_group = {
    label : string,
    factors : (string * Rational.t) list
  }

  (* Result of solving `target = prod(var_i ^ e_i)` over exact rationals. *)
  datatype scaling_solution =
      Unique of (string * Rational.t) list
    | Underdetermined of {
        particular : (string * Rational.t) list,
        nullspace : (string * Rational.t) list list
      }
    | Inconsistent of string

  (* Symbolic expression AST for static dimensional homogeneity checking. *)
  datatype dim_expr =
      DimConst of Dimension.t
    | DimVar of string
    | DimAdd of dim_expr * dim_expr
    | DimSub of dim_expr * dim_expr
    | DimMul of dim_expr * dim_expr
    | DimDiv of dim_expr * dim_expr
    | DimPow of dim_expr * int
    | DimPowRat of dim_expr * Rational.t
    | DimUnaryDimless of string * dim_expr
    | DimTrig of string * dim_expr

  (* Result of checking dimensional homogeneity of a `dim_expr` or equation `lhs = rhs`. *)
  datatype check_result =
      Homogeneous of Dimension.t
    | Inhomogeneous of {
        message : string,
        expected : Dimension.t option,
        actual : Dimension.t option
      }

  (* `buckinghamPi vars` computes a canonical integer-cleared basis of dimensionless Pi groups via exact rational Gaussian elimination.

     Raises: `UnitError.Error` with `LimitExceeded` if `length vars > #maxPiVars UnitLimits.default`. *)
  val buckinghamPi : var_spec list -> pi_group list

  (* `buckinghamPiWith lim vars` runs Buckingham Pi enforcing DoS limits `lim`. *)
  val buckinghamPiWith : UnitLimits.t -> var_spec list -> pi_group list

  (* `buckinghamPiWithRepeating {vars, repeating}` computes Pi groups normalized over the caller-chosen independent `repeating` variable names. *)
  val buckinghamPiWithRepeating : {
    vars : var_spec list,
    repeating : string list
  } -> pi_group list

  (* `solveScaling {target, vars}` solves `target = prod(var_i ^ e_i)` for exact rational exponents over `Q`. *)
  val solveScaling : {
    target : Dimension.t,
    vars : var_spec list
  } -> scaling_solution

  (* `checkFormula {env, expr}` verifies dimensional consistency of `expr` under variable dimension environment `env`. *)
  val checkFormula : {
    env : var_spec list,
    expr : dim_expr
  } -> check_result

  (* `checkEquation {env, lhs, rhs}` verifies that `lhs` and `rhs` are both homogeneous and share compatible dimensions. *)
  val checkEquation : {
    env : var_spec list,
    lhs : dim_expr,
    rhs : dim_expr
  } -> check_result

  (* `dimensionRank dims` computes the exact linear rank of `dims` over `Q`. *)
  val dimensionRank : Dimension.t list -> int

  (* `isIndependent dims` returns `true` iff `dims` are dimensionally linearly independent over `Q`. *)
  val isIndependent : Dimension.t list -> bool

  (* `changeBasis {newBasis, target}` expresses `target` as exact rational powers of an independent `newBasis` (e.g., `{c, hbar, G}` Planck basis or `{F, L, T}`). *)
  val changeBasis : {
    newBasis : var_spec list,
    target : Dimension.t
  } -> (string * Rational.t) list

  (* `formatPiGroup g` renders `g` in readable ASCII product/quotient form (e.g., `"Pi1 = rho * v * L / mu"`). *)
  val formatPiGroup : pi_group -> string
end
```

#### 20. `lib/units/units_repl_sig.sml` (`UNITS_REPL`)

```sml
(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Dimension.t`, `Unit.t`, `Quantity.t`, `Quantity.point`,
   `ExactQuantity.t`, `UncertainQuantity.t`, and `QuantityVec.t`, activated
   upon `rune-repl --library units` or `:load units`.

   Area: Science and engineering *)
signature UNITS_REPL =
sig
  (* When `true`, render 7-bit ASCII unit formatting instead of UTF-8 symbols (default `false`). *)
  val ascii : bool ref

  (* Maximum vector elements previewed in REPL output for `QuantityVec.t` (default `8`). *)
  val maxVecPreview : int ref

  (* Optional significant digits for REPL quantity display (`NONE` uses round-trip formatting). *)
  val sigDigits : int option ref

  (* `prettyDim d` formats `d` as a `unit Pretty.doc` using `!ascii`. *)
  val prettyDim : Dimension.t -> unit Pretty.doc

  (* `prettyUnit u` formats `u` as a `unit Pretty.doc` using `!ascii`. *)
  val prettyUnit : Unit.t -> unit Pretty.doc

  (* `prettyQty q` formats `q` as a `unit Pretty.doc` using `!ascii` and `!sigDigits`. *)
  val prettyQty : Quantity.t -> unit Pretty.doc

  (* `prettyPoint p` formats affine point `p` as a `unit Pretty.doc`. *)
  val prettyPoint : Quantity.point -> unit Pretty.doc

  (* `prettyExact q` formats exact rational quantity `q` as a `unit Pretty.doc`. *)
  val prettyExact : ExactQuantity.t -> unit Pretty.doc

  (* `prettyUncertain q` formats uncertain quantity `q` as a `unit Pretty.doc`. *)
  val prettyUncertain : UncertainQuantity.t -> unit Pretty.doc

  (* `prettyVec v` formats `QuantityVec.t` summary and preview as a `unit Pretty.doc`. *)
  val prettyVec : QuantityVec.t -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for core `lib/units` types; zero-cost no-op outside the REPL. *)
  val installPrinters : unit -> unit
end
```

#### 21. `lib/units/tensor/unit_tensor_sig.sml` (`UNIT_TENSOR`)

```sml
(* Unit-checked N-dimensional tensors pairing a single `Unit.t` with any
   `lib/tensor` unboxed or exact `'a Tensor.t`, enforcing dimensional safety
   across broadcasting, contractions (`matmul`, `dot`, `einsum`), reductions,
   and BLAS/LAPACK solvers.

   Area: Science and engineering *)
signature UNIT_TENSOR =
sig
  (* Immutable N-dimensional tensor paired with a physical `Unit.t`. *)
  type 'a t

  (* 64-bit IEEE binary64 unit tensor. *)
  type f64 = real t

  (* 32-bit IEEE binary32 unit tensor. *)
  type f32 = Real32.real t

  (* 128-bit complex unit tensor. *)
  type c128 = TensorDtype.complex128 t

  (* Exact rational unit tensor. *)
  type q_t = Rational.t t

  (* ---- Construction & Inspection ---- *)

  (* `make (tensor, u)` tags `tensor` with linear unit `u`; raises `UnitError.Error` (`AffineScaleError`) on affine units. *)
  val make : 'a Tensor.t * Unit.t -> 'a t

  (* `fromScalar q` wraps scalar `Quantity.t` as a rank-0 `f64` unit tensor. *)
  val fromScalar : Quantity.t -> f64

  (* `fromQuantityVec v` converts a 1D `QuantityVec.t` into a rank-1 `f64` unit tensor. *)
  val fromQuantityVec : QuantityVec.t -> f64

  (* `toQuantityVec t` converts a rank-1 `f64` unit tensor into a `QuantityVec.t`. *)
  val toQuantityVec : f64 -> QuantityVec.t

  (* `values t` extracts the underlying raw `'a Tensor.t` in `unit t`. *)
  val values : 'a t -> 'a Tensor.t

  (* `unit t` returns the `Unit.t` of `t`. *)
  val unit : 'a t -> Unit.t

  (* `dimension t` returns `Unit.dimension (unit t)`. *)
  val dimension : 'a t -> Dimension.t

  (* `shape t` returns the shape of `t`. *)
  val shape : 'a t -> int list

  (* `rank t` returns the rank (number of axes) of `t`. *)
  val rank : 'a t -> int

  (* `size t` returns the total element count of `t`. *)
  val size : 'a t -> int

  (* ---- Conversions & Shape Views ---- *)

  (* `convert (t, dst)` converts `f64` unit tensor `t` into unit `dst` in one O(1) unit check. *)
  val convert : f64 * Unit.t -> f64

  (* `convertWith policy (t, dst)` converts `t` into `dst` under `policy`. *)
  val convertWith : UnitConvert.policy -> f64 * Unit.t -> f64

  (* `convertF32 (t, dst)` converts `f32` unit tensor `t` into `dst`. *)
  val convertF32 : f32 * Unit.t -> f32

  (* `convertExact (t, dst)` converts exact rational `q_t` tensor `t` into `dst`; raises `NonExactConversion` if irrational/empirical. *)
  val convertExact : q_t * Unit.t -> q_t

  (* `toBase (reg, t)` converts `t` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * f64 -> f64

  (* `reshape (shape, t)` returns a reshaped view preserving `unit t`. *)
  val reshape : int list * 'a t -> 'a t

  (* `transpose t` transposes the axes of `t` preserving `unit t`. *)
  val transpose : 'a t -> 'a t

  (* `slice (items, t)` extracts a strided sub-tensor view preserving `unit t`. *)
  val slice : Tensor.slice_item list * 'a t -> 'a t

  (* ---- Broadcasted Elementwise Arithmetic & Elementary Functions ---- *)

  (* `add (a, b)` converts `b` to `unit a` and performs broadcasted elementwise addition. *)
  val add : f64 * f64 -> f64

  (* `sub (a, b)` converts `b` to `unit a` and performs broadcasted elementwise subtraction. *)
  val sub : f64 * f64 -> f64

  (* `mul (a, b)` performs broadcasted elementwise multiplication with unit `Unit.mul (unit a, unit b)`. *)
  val mul : f64 * f64 -> f64

  (* `divOp (a, b)` performs broadcasted elementwise division with unit `Unit.divOp (unit a, unit b)`. *)
  val divOp : f64 * f64 -> f64

  (* `scale (k, t)` multiplies every element of `t` by dimensionless scalar `k`. *)
  val scale : real * f64 -> f64

  (* `neg t` negates `t`. *)
  val neg : f64 -> f64

  (* `abs t` takes elementwise absolute value preserving `unit t`. *)
  val abs : f64 -> f64

  (* `pow (t, n)` raises `t` elementwise to integer power `n`. *)
  val pow : f64 * int -> f64

  (* `powRat (t, q)` raises `t` elementwise to rational power `q`. *)
  val powRat : f64 * Rational.t -> f64

  (* `sqrt t` computes elementwise square root halving unit exponents. *)
  val sqrt : f64 -> f64

  (* `sin t` computes elementwise `sin` verifying `unit t` is `KindAngle` or `KindPlain` dimensionless. *)
  val sin : f64 -> f64

  (* `cos t` computes elementwise `cos` on an angular or plain dimensionless unit tensor. *)
  val cos : f64 -> f64

  (* `exp t` computes elementwise `exp` on a plain dimensionless unit tensor. *)
  val exp : f64 -> f64

  (* `ln t` computes elementwise `ln` on a plain dimensionless unit tensor. *)
  val ln : f64 -> f64

  (* ---- Linear Algebra, Contractions & Reductions ---- *)

  (* `matmul (a, b)` computes matrix product `A * B` with unit `Unit.mul (unit a, unit b)`. *)
  val matmul : f64 * f64 -> f64

  (* `dot (a, b)` computes inner product with unit `Unit.mul (unit a, unit b)`. *)
  val dot : f64 * f64 -> Quantity.t

  (* `einsum (spec, inputs)` evaluates Einstein summation multiplying the units of all `inputs`. *)
  val einsum : string * f64 list -> f64

  (* `sum t` sums all elements of `t` returning a scalar `Quantity.t` in `unit t`. *)
  val sum : f64 -> Quantity.t

  (* `mean t` averages all elements of `t` returning a scalar `Quantity.t` in `unit t`. *)
  val mean : f64 -> Quantity.t

  (* `norm (kind, t)` computes tensor norm `kind` returning a scalar `Quantity.t` in `unit t`. *)
  val norm : Tensor.norm_kind * f64 -> Quantity.t

  (* `solve (a, b)` solves linear system `A * X = B` returning `X` in unit `Unit.divOp (unit b, unit a)`. *)
  val solve : f64 * f64 -> f64

  (* `det a` computes determinant of square `n x n` matrix `a` with unit `Unit.pow (unit a, n)`. *)
  val det : f64 -> Quantity.t

  (* `symEigen a` computes symmetric eigendecomposition returning eigenvalues in `unit a` and dimensionless eigenvectors. *)
  val symEigen : f64 -> {values : f64, vectors : Tensor.f64}
end
```

#### 22. `lib/units/tensor/unit_autograd_sig.sml` (`UNIT_AUTOGRAD`)

```sml
(* Unit-aware forward-mode (`Dual`) and reverse-mode (`Autograd` tape)
   automatic differentiation automatically computing exact derivative units
   `d(y)/d(x) : unit(y) / unit(x)` and second-derivative units
   `d^2(y)/(d(x1) d(x2)) : unit(y) / (unit(x1) * unit(x2))`.

   Area: Science and engineering *)
signature UNIT_AUTOGRAD =
sig
  (* First-order forward-mode dual physical quantity tracking primal unit and tangent unit. *)
  type dual_qty

  (* Second-order hyper-dual physical quantity tracking primal, first, and mixed second derivative units. *)
  type hyper_qty

  (* Reverse-mode traced tensor variable paired with its physical `Unit.t`. *)
  type var_qty

  (* ---- Forward-Mode Scalar Dual Quantities ---- *)

  (* `dualVar q` seeds an independent differentiable scalar `q` with primal unit `u` and derivative unit `u / u = 1`. *)
  val dualVar : Quantity.t -> dual_qty

  (* `dualConst q` lifts a constant quantity `q` with zero derivative. *)
  val dualConst : Quantity.t -> dual_qty

  (* `dualPrimal d` extracts the primal `Quantity.t` of `d`. *)
  val dualPrimal : dual_qty -> Quantity.t

  (* `dualDeriv d` extracts the first derivative `Quantity.t` (in `unit(primal) / seedUnit`). *)
  val dualDeriv : dual_qty -> Quantity.t

  (* `dualRaw d` returns the underlying `Dual.t` in primal/tangent units. *)
  val dualRaw : dual_qty -> Dual.t

  (* `dualAdd (a, b)` adds dual quantities `a` and `b` verifying compatible primal and seed units. *)
  val dualAdd : dual_qty * dual_qty -> dual_qty

  (* `dualSub (a, b)` subtracts dual quantity `b` from `a`. *)
  val dualSub : dual_qty * dual_qty -> dual_qty

  (* `dualMul (a, b)` multiplies dual quantities via the unit-checked product rule. *)
  val dualMul : dual_qty * dual_qty -> dual_qty

  (* `dualDiv (a, b)` divides dual quantity `a` by `b` via the unit-checked quotient rule. *)
  val dualDiv : dual_qty * dual_qty -> dual_qty

  (* `dualScale (k, d)` scales `d` by dimensionless constant `k`. *)
  val dualScale : real * dual_qty -> dual_qty

  (* `dualNeg d` negates `d`. *)
  val dualNeg : dual_qty -> dual_qty

  (* `dualPow (d, n)` raises `d` to integer power `n`. *)
  val dualPow : dual_qty * int -> dual_qty

  (* `dualSqrt d` computes `sqrt(d)` halving primal unit exponents. *)
  val dualSqrt : dual_qty -> dual_qty

  (* `dualSin d` computes `sin(d)` for an angular or plain dimensionless dual quantity. *)
  val dualSin : dual_qty -> dual_qty

  (* `dualCos d` computes `cos(d)` for an angular or plain dimensionless dual quantity. *)
  val dualCos : dual_qty -> dual_qty

  (* `dualExp d` computes `exp(d)` for a plain dimensionless dual quantity. *)
  val dualExp : dual_qty -> dual_qty

  (* `dualLn d` computes `ln(d)` for a plain dimensionless dual quantity. *)
  val dualLn : dual_qty -> dual_qty

  (* `diffScalar f x` evaluates `f` at `x` returning `{value : Quantity.t, deriv : Quantity.t}` where `unit(deriv) = unit(value) / unit(x)`. *)
  val diffScalar : (dual_qty -> dual_qty) -> Quantity.t -> {value : Quantity.t, deriv : Quantity.t}

  (* ---- Second-Order Hyper-Dual Quantities ---- *)

  (* `hyperDiff2 f (x, y)` evaluates mixed second partial `d^2 f / (dx dy)` with exact unit `unit(f) / (unit(x) * unit(y))`. *)
  val hyperDiff2 : (hyper_qty * hyper_qty -> hyper_qty) -> Quantity.t * Quantity.t -> {
    value : Quantity.t,
    dfDx : Quantity.t,
    dfDy : Quantity.t,
    d2fDxDy : Quantity.t
  }

  (* `hyperAdd (a, b)` adds two hyper-dual quantities. *)
  val hyperAdd : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperSub (a, b)` subtracts two hyper-dual quantities. *)
  val hyperSub : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperMul (a, b)` multiplies two hyper-dual quantities. *)
  val hyperMul : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperDiv (a, b)` divides two hyper-dual quantities. *)
  val hyperDiv : hyper_qty * hyper_qty -> hyper_qty

  (* `hyperPow (h, n)` raises hyper-dual quantity `h` to integer power `n`. *)
  val hyperPow : hyper_qty * int -> hyper_qty

  (* ---- Reverse-Mode Traced Unit Tensors (`Autograd.tape`) ---- *)

  (* `varFromTensor tape ut` registers `ut` as a tracked leaf variable on `tape`. *)
  val varFromTensor : Autograd.tape -> UnitTensor.f64 -> var_qty

  (* `varConst ut` wraps `ut` as an untracked constant variable. *)
  val varConst : UnitTensor.f64 -> var_qty

  (* `varPrimal v` extracts the primal `UnitTensor.f64` of `v`. *)
  val varPrimal : var_qty -> UnitTensor.f64

  (* `varUnit v` returns the physical `Unit.t` of `v`. *)
  val varUnit : var_qty -> Unit.t

  (* `varAdd (a, b)` adds two traced unit tensor variables. *)
  val varAdd : var_qty * var_qty -> var_qty

  (* `varSub (a, b)` subtracts two traced unit tensor variables. *)
  val varSub : var_qty * var_qty -> var_qty

  (* `varMul (a, b)` multiplies two traced unit tensor variables. *)
  val varMul : var_qty * var_qty -> var_qty

  (* `varDiv (a, b)` divides two traced unit tensor variables. *)
  val varDiv : var_qty * var_qty -> var_qty

  (* `varMatmul (a, b)` computes differentiable matrix multiplication with product units. *)
  val varMatmul : var_qty * var_qty -> var_qty

  (* `varSum v` sums all elements of `v` into a rank-0 scalar `var_qty`. *)
  val varSum : var_qty -> var_qty

  (* `gradTensor f x` runs reverse-mode AD on scalar-valued `f` returning `{loss : Quantity.t, grad : UnitTensor.f64}` with `unit(grad) = unit(loss) / unit(x)`. *)
  val gradTensor : (Autograd.tape -> var_qty -> var_qty) -> UnitTensor.f64 -> {
    loss : Quantity.t,
    grad : UnitTensor.f64
  }
end
```

#### 23. `lib/units/realinf/unit_ball_sig.sml` (`UNIT_BALL`)

```sml
(* Certified arbitrary-precision midpoint-radius ball (`RealBall.t`) and
   demand-driven exact real (`RealInf.t`) physical quantities over
   `lib/units`, `lib/rational`, and `lib/math/realinf`.

   Evaluates symbolic `(Rational.t * pi^p)` conversion factors at arbitrary
   bit precision using certified `RealConst.pi` enclosures and wraps CODATA
   2022 constants as rigorous `[value +/- stdUnc]` balls.

   Area: Science and engineering *)
signature UNIT_BALL =
sig
  (* Certified linear physical quantity enclosing true value in `RealBall.t` with `Unit.t`. *)
  type t

  (* Certified affine absolute-scale point enclosing true coordinate in `RealBall.t`. *)
  type point

  (* Demand-driven exact real physical quantity backed by `RealInf.t`. *)
  type real_inf_qty

  (* ---- Construction & CODATA Enclosures ---- *)

  (* `make (b, u)` wraps `RealBall.t` `b` with linear unit `u`. *)
  val make : RealBall.t * Unit.t -> t

  (* `fromMidRad {mid, rad, unit}` constructs `[mid +/- rad] unit`. *)
  val fromMidRad : {mid : BigFloat.t, rad : Mag.t, unit : Unit.t} -> t

  (* `fromQuantity q` wraps IEEE-754 `Quantity.t` as an exact binary64 ball. *)
  val fromQuantity : Quantity.t -> t

  (* `fromExact {prec} q` encloses exact rational `ExactQuantity.t` at `prec` bits. *)
  val fromExact : {prec : int} -> ExactQuantity.t -> t

  (* `fromUncertain {prec, k} q` constructs a certified ball `[value +/- k * stdUnc]` enclosing `q`. *)
  val fromUncertain : {prec : int, k : real} -> UncertainQuantity.t -> t

  (* `fromCodata {prec, k} entry` encloses a CODATA 2022 / IAU 2015 `PhysConst.const_entry` at `prec` bits (`k`-sigma radius for measured constants, tight certified enclosure for exact `pi`-dependent constants). *)
  val fromCodata : {prec : int, k : real} -> PhysConst.const_entry -> t

  (* `ball q` extracts the underlying `RealBall.t`. *)
  val ball : t -> RealBall.t

  (* `mid q` returns the `BigFloat.t` midpoint of `q`. *)
  val mid : t -> BigFloat.t

  (* `rad q` returns the `Mag.t` error radius of `q`. *)
  val rad : t -> Mag.t

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* ---- Precision-Controlled Certified Conversions & Arithmetic ---- *)

  (* `evalFactor {prec} f` evaluates exact symbolic `(rat * pi^p)` or empirical `Unit.factor` to a certified `RealBall.t` at `prec` bits. *)
  val evalFactor : {prec : int} -> Unit.factor -> RealBall.t

  (* `to {prec} (q, dst)` converts `q` to `dst` at `prec` bits with guaranteed rigorous error propagation. *)
  val to : {prec : int} -> t * Unit.t -> t

  (* `toBase {prec} (reg, q)` converts `q` to coherent base units of `reg` at `prec` bits. *)
  val toBase : {prec : int} -> UnitRegistry.t * t -> t

  (* `add {prec} (a, b)` converts `b` to `unit a` and computes certified `a + b`. *)
  val add : {prec : int} -> t * t -> t

  (* `sub {prec} (a, b)` converts `b` to `unit a` and computes certified `a - b`. *)
  val sub : {prec : int} -> t * t -> t

  (* `mul {prec} (a, b)` computes certified `a * b` in `Unit.mul (unit a, unit b)`. *)
  val mul : {prec : int} -> t * t -> t

  (* `divOp {prec} (a, b)` computes certified `a / b` in `Unit.divOp (unit a, unit b)`. *)
  val divOp : {prec : int} -> t * t -> t

  (* `neg q` negates `q` exactly. *)
  val neg : t -> t

  (* `abs q` computes certified `|q|`. *)
  val abs : t -> t

  (* `pow {prec} (q, n)` computes certified `q^n`. *)
  val pow : {prec : int} -> t * int -> t

  (* `sqrt {prec} q` computes certified `sqrt(q)` halving unit exponents. *)
  val sqrt : {prec : int} -> t -> t

  (* `sin {prec} q` computes certified `sin(q)` verifying angular or plain dimensionless unit. *)
  val sin : {prec : int} -> t -> t

  (* `cos {prec} q` computes certified `cos(q)` verifying angular or plain dimensionless unit. *)
  val cos : {prec : int} -> t -> t

  (* `exp {prec} q` computes certified `exp(q)` verifying plain dimensionless unit. *)
  val exp : {prec : int} -> t -> t

  (* `ln {prec} q` computes certified `ln(q)` verifying plain dimensionless unit. *)
  val ln : {prec : int} -> t -> t

  (* `lt {prec} (a, b)` returns a three-valued certified comparison `a < b` after converting `b` to `unit a`. *)
  val lt : {prec : int} -> t * t -> RealBall.tri

  (* ---- Certified Affine Points ---- *)

  (* `point (b, u)` constructs a certified affine point in unit `u`. *)
  val point : RealBall.t * Unit.t -> point

  (* `pointBall p` returns the underlying `RealBall.t`. *)
  val pointBall : point -> RealBall.t

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo {prec} (p, dst)` converts certified affine point `p` to `dst` at `prec` bits. *)
  val pointTo : {prec : int} -> point * Unit.t -> point

  (* `pointAdd {prec} (p, d)` shifts certified point `p` by certified delta `d`. *)
  val pointAdd : {prec : int} -> point * t -> point

  (* `pointSub {prec} (p1, p2)` computes certified displacement `p1 - p2`. *)
  val pointSub : {prec : int} -> point * point -> t

  (* ---- Demand-Driven Exact Real Quantities (`RealInf.t`) ---- *)

  (* `makeRealInf (x, u)` wraps exact real `x` with linear unit `u`. *)
  val makeRealInf : RealInf.t * Unit.t -> real_inf_qty

  (* `realInfValue q` extracts `RealInf.t` from `q`. *)
  val realInfValue : real_inf_qty -> RealInf.t

  (* `realInfUnit q` extracts `Unit.t` from `q`. *)
  val realInfUnit : real_inf_qty -> Unit.t

  (* `realInfTo (q, dst)` converts exact real quantity `q` to `dst` symbolically using exact `RealInf.pi`. *)
  val realInfTo : real_inf_qty * Unit.t -> real_inf_qty

  (* `realInfToBall {prec} q` evaluates `q` to a certified `UnitBall.t` at `prec` bits. *)
  val realInfToBall : {prec : int} -> real_inf_qty -> t

  (* `formatBall {mode, digits} q` formats `q` as a certified ball string followed by its unit symbol. *)
  val formatBall : {mode : RealBall.fmt_mode, digits : int} -> t -> string
end
```

#### 24. `lib/units/relation/unit_rel_sig.sml` (`UNIT_REL`)

```sml
(* Unit-tagged columnar DataFrames and unit-aligned relational operations
   bridging `lib/units` and `lib/relation` (`Rel.t`, `RelCol.col`).

   Area: Science and engineering *)
signature UNIT_REL =
sig
  (* Immutable schema mapping column names to their physical `Unit.t`. *)
  type unit_schema

  (* Immutable columnar `Rel.t` paired with its validated `unit_schema`. *)
  type t

  (* ---- Schema Management ---- *)

  (* Empty unit schema with no column unit bindings. *)
  val emptySchema : unit_schema

  (* `bindUnit (colName, u, schema)` associates column `colName` with `u` in `schema`. *)
  val bindUnit : string * Unit.t * unit_schema -> unit_schema

  (* `unbindUnit (colName, schema)` removes any unit binding for `colName`. *)
  val unbindUnit : string * unit_schema -> unit_schema

  (* `lookupUnit (schema, colName)` returns the bound `Unit.t` for `colName`, if any. *)
  val lookupUnit : unit_schema * string -> Unit.t option

  (* `schemaBindings schema` returns all `(colName, unit)` bindings in deterministic sorted order. *)
  val schemaBindings : unit_schema -> (string * Unit.t) list

  (* ---- Construction & Extraction ---- *)

  (* `attach (r, schema)` pairs relation `r` with `schema`, verifying every bound column exists in `r`. *)
  val attach : Rel.t * unit_schema -> t

  (* `rel ur` returns the underlying `Rel.t`. *)
  val rel : t -> Rel.t

  (* `schema ur` returns the `unit_schema` of `ur`. *)
  val schema : t -> unit_schema

  (* `fromQuantityVec (col, qv)` creates a single-column `UnitRel.t` from `qv` bound to `col`. *)
  val fromQuantityVec : real RelCol.col * QuantityVec.t -> t

  (* `toQuantityVec (ur, col)` extracts real column `col` with its bound unit as a `QuantityVec.t`. *)
  val toQuantityVec : t * real RelCol.col -> QuantityVec.t

  (* `toQuantities (ur, col)` extracts real column `col` as a `Quantity.t option vector` preserving nulls. *)
  val toQuantities : t * real RelCol.col -> Quantity.t option vector

  (* ---- Unit-Checked Column Transformations & Joins ---- *)

  (* `convertCol (ur, col, dst)` converts all non-null values in `col` to `dst` and updates `schema ur`. *)
  val convertCol : t * real RelCol.col * Unit.t -> t

  (* `convertColWith policy (ur, col, dst)` converts `col` to `dst` under `policy` (e.g., equivalency context). *)
  val convertColWith : UnitConvert.policy -> t * real RelCol.col * Unit.t -> t

  (* `deriveAdd {ur, left, right, dst}` computes `dst = left + right` (converting `right` to `left`'s unit) and records the unit on `dst`. *)
  val deriveAdd : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveSub {ur, left, right, dst}` computes `dst = left - right` with automatic unit conversion. *)
  val deriveSub : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveMul {ur, left, right, dst}` computes `dst = left * right` with product unit `Unit.mul (uL, uR)`. *)
  val deriveMul : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `deriveDiv {ur, left, right, dst}` computes `dst = left / right` with quotient unit `Unit.divOp (uL, uR)`. *)
  val deriveDiv : {ur : t, left : real RelCol.col, right : real RelCol.col, dst : real RelCol.col} -> t

  (* `alignJoin {left, right, leftKey, rightKey}` aligns `rightKey` to `leftKey`'s unit before performing an equi-join and merges both schemas. *)
  val alignJoin : {
    left : t,
    right : t,
    leftKey : real RelCol.col,
    rightKey : real RelCol.col
  } -> t

  (* `sumCol (ur, col)` computes the sum of non-null entries in `col` as a `Quantity.t`. *)
  val sumCol : t * real RelCol.col -> Quantity.t

  (* `meanCol (ur, col)` computes the mean of non-null entries in `col` as a `Quantity.t`. *)
  val meanCol : t * real RelCol.col -> Quantity.t

  (* ---- CF / UDUNITS Metadata & Pretty Formatting ---- *)

  (* `fromUdunitsMeta pairs` parses `(colName, udunitsSpec)` metadata pairs into a `unit_schema`. *)
  val fromUdunitsMeta : (string * string) list -> unit_schema

  (* `toUdunitsMeta schema` exports `schema` as `(colName, udunitsSpec)` metadata pairs. *)
  val toUdunitsMeta : unit_schema -> (string * string) list

  (* `pretty {maxRows, fmtConfig} ur` renders `ur` as a `unit Pretty.doc` table showing unit annotations in column headers. *)
  val pretty : {maxRows : int, fmtConfig : UnitFormat.fmt_config} -> t -> unit Pretty.doc
end
```

#### 25. `lib/units/plot/unit_plot_sig.sml` (`UNIT_PLOT`)

```sml
(* Unit-aware 2D scientific plotting over `lib/units`, `lib/plot`, and
   `lib/viz`: automatic series conversion to target display axis units,
   auto-formatted axis labels (`"Velocity (km/h)"`), unit-checked error bars
   directly from `UncertainQuantity.t`, and delayed adaptive function plotting
   over `Quantity.t -> Quantity.t`.

   Area: Science and engineering *)
signature UNIT_PLOT =
sig
  (* Axis display specification binding a physical display `Unit.t` and human label. *)
  type axis_spec = {
    label : string,
    unit : Unit.t,
    fmtConfig : UnitFormat.fmt_config
  }

  (* Visual style options for one plotted unit-checked series. *)
  type series_style = {
    name : string option,
    color : Color.t option,
    marker : Plot.marker,
    lineWidthPt : real option
  }

  (* Unit-checked 2D plot layer awaiting target X/Y axis units during assembly. *)
  type unit_layer

  (* Complete configured unit-aware 2D plot. *)
  type unit_plot2d

  (* Default series style (`name = NONE`, automatic theme color, `Plot.MarkerNone`, default width). *)
  val defaultSeriesStyle : series_style

  (* `axis {label, unit}` creates an `axis_spec` using `UnitFormat.unicodeConfig`. *)
  val axis : {label : string, unit : Unit.t} -> axis_spec

  (* ---- Unit-Checked 2D Layers ---- *)

  (* `line2d style {x, y}` creates a line series from unit-checked `QuantityVec.t` vectors `x` and `y`. *)
  val line2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer

  (* `scatter2d style {x, y}` creates a scatter series from unit-checked `QuantityVec.t` vectors. *)
  val scatter2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer

  (* `errorBars2d style {x, y, k}` creates a scatter + error-bar layer directly from `UncertainQuantity.t vector` inputs using `k`-sigma half-widths. *)
  val errorBars2d : series_style -> {
    x : UncertainQuantity.t vector,
    y : UncertainQuantity.t vector,
    k : real
  } -> unit_layer

  (* `band2d style {x, yLo, yHi}` creates a shaded confidence/envelope band between compatible `yLo` and `yHi`. *)
  val band2d : series_style -> {
    x : QuantityVec.t,
    yLo : QuantityVec.t,
    yHi : QuantityVec.t
  } -> unit_layer

  (* `fun2d style {xDomain, f}` creates an adaptive curve layer sampling physical function `f : Quantity.t -> Quantity.t` over `[#1 xDomain, #2 xDomain]`. *)
  val fun2d : series_style -> {
    xDomain : Quantity.t * Quantity.t,
    f : Quantity.t -> Quantity.t
  } -> unit_layer

  (* `histogram style {values, bins}` creates a unit-checked histogram over `QuantityVec.t` values. *)
  val histogram : series_style -> {
    values : QuantityVec.t,
    bins : int
  } -> unit_layer

  (* ---- Plot Assembly & Rendering Bridges ---- *)

  (* `unitPlot2d {xAxis, yAxis, title, sizePt, policy, layers}` validates and converts every layer onto `xAxis` and `yAxis`, formatting axis labels as `"label (unit)"`. *)
  val unitPlot2d : {
    xAxis : axis_spec,
    yAxis : axis_spec,
    title : string option,
    sizePt : (real * real) option,
    policy : UnitConvert.policy,
    layers : unit_layer list
  } -> unit_plot2d

  (* `toPlot2d up` lowers `up` into a native `Plot.plot2d` for further styling or `Plot.toDraw` export. *)
  val toPlot2d : unit_plot2d -> Plot.plot2d

  (* `toPanel up` lowers `up` into a `VizFigure.panel` for heterogeneous multi-panel compositions. *)
  val toPanel : unit_plot2d -> VizFigure.panel
end
```

---

## Numerical Accuracy Contracts & Property Invariants

Every milestone enforces both deterministic QuickCheck properties (`lib/test/property`) and quantitative metrological tolerances:

| Subsystem | Quantitative Tolerance / Invariant | Verification Method |
|---|---|---|
| `Dimension` | Free abelian group axioms over `Rational.t` exponents: associativity, commutativity, identity `one`, inverse `mul (d, inv d) = one`, `powRat (powRat (d, p), q) = powRat (d, p * q)`; `StrictKinds` rejects `Torque + Energy`, `Frequency + Activity`, `AbsorbedDose + EquivalentDose`, `Angle + Plain`, while `IgnoreKinds` accepts same-exponent pairs | QuickCheck group/kind axioms (`tests/lib/units/dimension_test.sml`) |
| `Unit` & `ExactQuantity` | **Bit-exact (`0` error)** for all exact rational & `pi`-canceling conversions: `12 in = 1 ft`, `5280 ft = 1 mi`, `360 deg = 1 turn`, `100 degC = 212 degF = 373.15 K`, `1 cal_IT = 4.1868 J`, `1 eV = 1.602176634e-19 J`, `1 GiB = 1073741824 B`; `ExactQuantity.to (ExactQuantity.to (q, u2), u1) = q` strictly | Exact rational equality + QuickCheck loop-closure (`tests/lib/units/exact_test.sml`) |
| `Quantity` & `UnitConvert` | Linear & affine IEEE-754 conversions within `< 4 ulp` (`< 1e-14` relative); strict affine invariants: `point (v, degC)` rejected by `Quantity.make`, `pointSub (pointAdd (p, d), p) = d`, `pointAdd (p, pointSub (p2, p)) = p2`; logarithmic `dBm <-> W` and `pH <-> mol/L` round-trip `< 1e-13` | QuickCheck affine-torsor laws + NIST SP 811 tables + live `pint` differential |
| `UncertainQuantity` | Exact self-cancellation: `stdUnc (sub (x, x)) = 0.0` and `stdUnc (divOp (x, x)) = 0.0`; linear combinations match exact matrix propagation $J \Sigma J^T$ to `< 1e-13`; `fromCorrelated` recovers input covariance matrix `covariance (v_i, v_j) = covMatrix[i][j]` to `< 1e-12`; nonlinear operations (`pow`, `sqrt`, `sin`, `exp`, `ln`) match Python `uncertainties` and analytic Jacobian derivatives to `< 1e-12` | QuickCheck correlation laws + finite-diff Jacobian checks + live `uncertainties` differential |
| `PhysConst` | All 7 defining 2019 SI constants exact to last digit (`c`, `h`, `e`, `k_B`, `N_A`, `K_cd`, `Delta_nu_Cs`); derived CODATA 2022 constants satisfy exact physical identities (`R = N_A * k_B`, `F = N_A * e`, $\sigma = \pi^2 k_B^4 / (60 \hbar^3 c^2)$, $\alpha = e^2/(4\pi\varepsilon_0\hbar c)$) within official CODATA 2022 standard uncertainty | CODATA 2022 KAT suite + live `scipy.constants` differential |
| `StaticQty` | Zero runtime overhead (`'d qty` = canonical `real`); compile-time rejection of dimension mismatches, kind mismatches (`energy` vs `torque`), and affine point mismatches (`point` vs `qty`); lossless `fromDyn tag (toDyn tag q) = q` across all 38 tags | Positive + negative compile-error suite (`tests/errors/err.units_static_*`) + QuickCheck bridge round-trips |
| `Ucum` | 100% pass on curated official `UcumFunctionalTests.xml` KATs (`c/s`, `c/i`, `{annotations}`, `[arbitrary]`, all 21 special functions including `Cel`, `[degF]`, `[degRe]`, `[pH]`, `B[SPL]`, `B[W]`, `Np`, `bit_s`, `[p'diop]`, `%[slope]`); conversion agreement `< 1e-12` relative | Official UCUM Functional Test KATs + `--ucum-xml` corpus hook |
| `Udunits` | Exact parity with Unidata UDUNITS-2 on unit parsing, `lg(re 1 mW)` log units, and CF-1.11 epoch-offset time conversions (`offsetToInstant` / `instantToOffset` exact to `< 1 us` across all 7 CF calendars) | CF-1.11 KATs + live `libudunits2` / R `units` differential |
| `DimAnalysis` | Exact `Rational.t` Buckingham Pi nullspace: every returned $\Pi_i$ satisfies $\prod_j \text{dim}(v_j)^{e_{ij}} = 1$ identically, basis vectors are linearly independent over $\mathbb{Q}$, and count equals $n - r$ (variables minus dimension rank); recovers exact Reynolds, Froude, Mach, Nusselt, Prandtl, Weber, and Rayleigh numbers | Exact algebraic verification + QuickCheck random matrix nullspace invariant |
| `UnitTensor` & `UnitAutograd` | `UnitTensor.solve (A, b)` satisfies `A * x = b` with `unit(x) = unit(b) / unit(A)`; `UnitAutograd.diffScalar` and `gradTensor` match central finite differences to `< 1e-9` with exact derivative units `unit(y) / unit(x)` | Analytic vs. finite-difference gradient & unit-dimension checks |
| `UnitBall` | Certified containment: exact rational and high-precision (`256`-bit) conversions contain the true mathematical value inside `[mid - rad, mid + rad]`, and `RealBall.SurelyTrue` holds for all separated physical inequalities | Certified ball-enclosure invariants (`tests/lib/units/realinf/`) |
| `UnitRel` & `UnitPlot` | `UnitRel.alignJoin` matches manually pre-converted `Rel.t` joins row-for-row; `UnitPlot.toPlot2d` / `toPanel` produces non-empty `Draw.scene` with converted axis bounds and formatted `"Label (unit)"` labels | Deterministic relational & SVG/scene invariants |

---

## 16 MiB Fixed-Heap Bomb-Bound & Resource Proof (`lib/units/@bomb-bound`)

Implemented in `tests/runner/units-bomb-bound.sml` and wired as `lib/units/@bomb-bound` (executed under `bin/runevm --heap 16M`):

1. **Adversarial Input Bomb Rejection (All Rejected Pre-Allocation with `UnitError.Error` `LimitExceeded` / `ParseError` / `CyclicDefinition` / `Overflow`):**
   - **Rational Exponent Explosion Bomb (`IntInf` DoS):** `"(10^9999999) m"`, `"km^1000000"`, `"((m^100)^100)^100"` rejected before creating giant `IntInf` conversion factors (`maxExponentNum`, `maxFactorBits`).
   - **Deep Parenthesis Nesting Bomb:** `10,000` nested parentheses `"((((...m...))))"` rejected at `maxDepth`.
   - **Token / Term Flood Bomb:** `"m*m*m*..."` (`50,000` factors) rejected at `maxTokens` / `maxTerms`.
   - **UCUM Annotation & Arbitrary Bracket Bomb:** Unterminated `{...` or `[...` spanning megabytes, nested braces `{{{{...`, and multi-megabyte input strings rejected at `maxInputBytes`.
   - **Registry Cyclic Alias / Unit Definition Bomb:** `a = b`, `b = c`, `c = a` and exponential alias chains (`u0 = m; u1 = u0*u0; ...; u40 = u39*u39`) rejected via cycle detection, `maxDepth`, and `maxFactorBits`.
   - **Registry Line & Unit Flood Bomb:** `200,000`-line definition text exceeding `maxDefinitionLines` / `maxRegistryUnits`.
   - **Buckingham Pi Matrix Bomb:** `1,000` variables with pathological rational exponents rejected at `maxPiVars`.
   - **UDUNITS-2 Malformed Epoch / Extreme Year Bomb:** `"nanoseconds since 999999999999-01-01"` rejected cleanly without `Int` overflow.
   - **QuantityVec Allocation Bomb:** `tabulate (100000000, ...)` rejected pre-allocation at `maxVecLen`.
   - **UncertainQuantity Cholesky Non-PSD / Giant Covariance Matrix Bomb:** Non-symmetric, non-PSD, or oversized covariance matrices rejected cleanly with `InvalidArgument` / `LimitExceeded`.
2. **Bounded-Memory Throughput Proofs Inside the Same 16 MiB Heap:**
   - Convert and reduce a **`250,000`-element `QuantityVec.t`** (`m/s -> mph -> km/h`) and verify compensated `sum`/`mean`/`norm2` inside `< 16 MiB` total heap.
   - Parse, convert, and format **`10,000` UCUM & UDUNITS-2 expressions** sequentially without retaining heap garbage.
   - Load and verify the entire **CODATA 2022 (~354 constants)** + **UCUM v2.1** + **UDUNITS-2** tables simultaneously inside `< 16 MiB` heap.

---

## 3-Tier External Differential Conformance Runner (`bin/rune-external unitsconf`)

Implemented in `tests/runner/unitsconf.sml` and wired into `tests/runner/external-main.sml` (`bin/rune-external unitsconf`), mirroring `astroconf`, `bioconf`, and `chemconf`:

- **Tier 1 (`--no-oracle`, always runnable offline in `make check` / CI):**
  - Official **UCUM Functional Tests** subset (`c/s`, `c/i`, `{annotations}`, `[arbitrary]`, all 21 special functions, invalid code rejection).
  - Official **NIST CODATA 2022** exact constants & cross-constant identity checks + **IAU 2012/2015** nominal constants.
  - Official **NIST SP 811** SI / Imperial / US Customary / Survey Foot / Troy / calorie / BTU conversion tables.
  - **CF-Conventions 1.11 / UDUNITS-2** reference-epoch calendar & logarithmic unit KATs.
  - **Buckingham Pi** classical fluid mechanics / heat transfer KATs (`Re`, `Fr`, `Ma`, `Nu`, `Pr`, `We`, `Ra`) and **GUM** correlated uncertainty KATs.
- **Tier 2 (`--require-oracles`, live differential testing against installed ecosystems):**
  - Auto-probes host Python/C/R oracles:
    - **Python `pint`** (`python3-pint`): randomized compound conversions, affine temperatures, domain contexts (`spectroscopy`, `boltzmann`, `chemistry`, `Gaussian`), and `pi_theorem`.
    - **Python `scipy.constants`** (`python3-scipy`): exhaustive cross-check of all ~354 CODATA 2022 values, uncertainties, and units.
    - **Python `uncertainties`** (`python3-uncertainties`): correlated GUM arithmetic, `correlated_values`, and nonlinear error propagation cross-checks.
    - **Unidata `libudunits2` / R `units` (`r-cran-units`, `r-cran-udunits2`)**: UDUNITS-2 expression parsing, conversions, logarithmic scales, and CF time-axis offsets.
  - Skips cleanly with apt/pip installation hints when an oracle is absent unless `--require-oracles` is specified.
  - Documented Ubuntu setup: `sudo apt install python3-pint python3-scipy libudunits2-dev r-cran-units r-cran-udunits2` (plus optional `pip install uncertainties`).
- **Tier 3 (External Corpus Hooks):**
  - `--ucum-xml DIR` — ingests official upstream `ucum-essence.xml` and runs 100% of `UcumFunctionalTests.xml` against `Ucum`.
  - `--codata-file FILE` — ingests official NIST `allascii.txt` and verifies 100% entry-by-entry parity with `PhysConst`.
  - `--udunits-dir DIR` — ingests upstream Unidata `udunits2-*.xml` database and tests every registered symbol and alias against `Udunits`.

---

## Performance Benchmarks (`tests/lib/units/bench.sml`, `-O2 --count`)

Deterministic instruction-count and throughput benchmarks run at `-O2 --count`:
1. `StaticQty` tight kinematics loop (`1,000,000` iterations) vs. raw `real` arithmetic (proving zero phantom-type overhead).
2. `Quantity` dynamic linear & affine conversions (`100,000` conversions across SI/Imperial/Celsius/Fahrenheit).
3. `ExactQuantity` arbitrary-precision rational conversions (`50,000` exact conversions including `deg -> turn` `pi`-cancellation).
4. `QuantityVec` bulk conversion & `dot`/`norm2` (`100,000` elements) vs. scalar `Quantity` loop.
5. `UncertainQuantity` correlated 5-variable propagation (`10,000` nonlinear evaluations).
6. `Ucum.parse` + `Ucum.convert` & `Udunits.parse` (`10,000` complex compound & special expressions).
7. `DimAnalysis.buckinghamPi` (`1,000` 8-variable dimensional matrices over `Rational.t`).
8. `UnitTensor.matmul` (64x64) + `UnitAutograd.gradTensor` overhead vs. raw `Tensor` / `Autograd`.

---

## Standalone `RuneOnly` Examples (`examples/units/`)

All 6 examples build via `.build` files under `examples/units/`, accept `--out DIR` for generated reports/plots, and register in `tests/runner/exampleprojects.sml` with `gate = RuneOnly`:

1. **`examples/units/rocket_kinematics_static_vs_dynamic.build`** (`libraries = ["units"]`) —
   Models a two-stage orbital launch using compile-time `StaticQty` (`meters`, `seconds`, `newtons`, `kilograms`, `celsiusPoint`/`kelvinDelta`, custom `StaticDimFn` specific impulse), verifies lossless `toDyn`/`fromDyn` handoff, and formats mixed Imperial/SI telemetry via `UnitFormat` (`StyleUnicode` and `StyleSiunitx`).
2. **`examples/units/codata_gum_metrology_lab.build`** (`libraries = ["units", "units/realinf", "math/realinf", "rational"]`) —
   Re-derives fundamental physical constants ($\alpha$, $R_\infty$, $a_0$, $E_h$, $\sigma$) from `PhysConst` using both correlated GUM `UncertainQuantity` (showing exact covariance cancellation and PDG parenthesis formatting `1.234(56)`) and certified 256-bit `UnitBall` interval enclosures.
3. **`examples/units/ucum_clinical_and_udunits_climate.build`** (`libraries = ["units", "calendar", "units/relation", "relation"]`) —
   Demonstrates HL7/FHIR clinical lab conversions via `Ucum` (`mg/dL <-> mmol/L` via `UnitRegistry.chemistry`, `[pH]`, `{RBC}`, `Cel <-> [degF]`) alongside CF-1.11 climate time series via `Udunits` (`"days since 1850-01-01 00:00:00 UTC"`, `CfNoLeap`/`Cf360Day`) loaded into unit-checked `UnitRel` DataFrames with `alignJoin`.
4. **`examples/units/buckingham_pi_fluid_mechanics.build`** (`libraries = ["units", "rational"]`) —
   Applies `DimAnalysis.buckinghamPi` and `buckinghamPiWithRepeating` to pipe flow, ship drag, and convective heat transfer to automatically derive Reynolds (`Re`), Froude (`Fr`), Mach (`Ma`), Nusselt (`Nu`), and Prandtl (`Pr`) numbers, checks Navier–Stokes dimensional homogeneity via `checkEquation`, and transforms SI dimensions into the `{c, hbar, G}` Planck basis via `changeBasis`.
5. **`examples/units/spectroscopy_and_cgs_gaussian.build`** (`libraries = ["units", "units/plot", "plot", "viz", "draw", "font", "color", "geom2d", "svg", "svg/draw"]`) —
   Uses `UnitRegistry.spectroscopy` and `UnitRegistry.boltzmann` contexts to convert emission lines across `nm`, `THz`, `cm^-1`, `eV`, and `K`, converts electromagnetic field strengths across SI and CGS-Gaussian (`UnitRegistry.gaussianEm`), and plots a unit-aware blackbody spectrum with `UncertainQuantity` error bars to SVG via `UnitPlot`.
6. **`examples/units/differentiable_physics_tensor_ad.build`** (`libraries = ["units", "units/tensor", "tensor", "autograd", "math/float"]`) —
   Solves a coupled spring-mass stiffness system via `UnitTensor.solve` & `symEigen` (getting natural frequencies in `Hz` automatically), and computes exact physical force gradients `F = -dU/dx` (in `J/m = N`) and Hessian stiffness matrices (in `N/m`) via `UnitAutograd.gradTensor` and `hyperDiff2`.

---

## Repository Wiring & Final Verification Checklist (`M18`)

When implementation milestones `M0`–`M17` complete, `M18` wires and verifies:

- **`Makefile`:** Register `units`, `units/tensor`, `units/realinf`, `units/relation`, and `units/plot` in `REPL_LIBS`, `DOCS_OVERVIEW` (`runedoc` generation under existing canonical `Area: Science and engineering`), and library test targets.
- **`AGENTS.md`:** Append `lib/units`, `lib/units/tensor`, `lib/units/realinf`, `lib/units/relation`, `lib/units/plot`, `examples/units/`, and `bin/rune-external unitsconf` (`tests/runner/unitsconf.sml`) to the `RuneOnly` library policy list (referencing `docs/plans/lib/units.md`, D6).
- **`tests/runner/{components.tsv,tools.sml,exampleprojects.sml,external-main.sml}`:** Register components `units`, `units/tensor`, `units/realinf`, `units/relation`, `units/plot`, bomb-bound test `lib/units/@bomb-bound`, 6 `RuneOnly` examples under `examples/units/`, and `bin/rune-external unitsconf`.
- **REPL & Compile-Error Tests:** Add `tests/repl/library_units.{in,expected}` for `UnitsRepl` (`--library units`) and negative compile-time tests `tests/errors/err.units_static_{dim,kind,affine}.{sml,expected}` pinning `StaticQty` type safety.
- **`runedoc` & Documentation Sync:**
  - Author `README.md` for all 5 libraries with `<!-- Area: Science and engineering -->`.
  - Run `make docs && make check-docs` and commit generated `docs/lib/{units,units-tensor,units-realinf,units-relation,units-plot,README.md,depends.md,index/*}`.
- **Verification Gates (under WSL2 memory guard `systemd-run --user` scope, capped `-j 6`):**
  - `RUNE_LINT=2 bin/rune --library units --library units/tensor --library units/realinf --library units/relation --library units/plot --basis-check`
  - `bin/rune-test run --level milestone --changed -j 6`
  - `bin/rune-test run 'lib/units/@bomb-bound' -j 1`
  - `bin/rune-test run 'repl/library_units' -j 1`
  - `bin/rune-external unitsconf --no-oracle` (and `--require-oracles` on an oracle-equipped machine)
  - `make check` (`0` failures, `0` warnings; zero diff in `rune.plan`, `libhosts.sml`, or any pre-existing `lib/*` directory).
