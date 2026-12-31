# Google OR-Tools FlatZinc Compatibility

<!-- Area: Numerical computing and statistics -->

Shallow vendor-isolated Google OR-Tools v10.0 FlatZinc 2.0 compatibility facade
(`lib/compat/ortools/flatzinc`) providing `OrToolsFlatZinc` delegating 100% of
parsing, flattening, CP-SAT solving, AST checking, and MiniZinc solution
formatting to `FlatZinc` and `CpSatIo`.

## Isolation Boundary

`lib/compat/ortools/flatzinc` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, `lib/compat/nag*`,
or any other `compat/*` library, and zero Layer 1 libraries may depend on it.
All FlatZinc 2.0 lexing, parsing, mznlib predicate flattening, checking, and
bounded file I/O live in Rune Layer 1 (`lib/math/cpsat` and `lib/math/cpsat/io`).

## Modules

- **OR-Tools FlatZinc Facade:** `OrToolsFlatZinc` (`ORTOOLS_FLATZINC`) wraps
  `FlatZinc` and `CpSatIo.readFlatZinc` for string and file-based FlatZinc 2.0
  parsing, solving, independent verification, and MiniZinc solution formatting.
