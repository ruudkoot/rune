# Google OR-Tools CP-SAT and BOP Compatibility

<!-- Area: Numerical computing and statistics -->

Shallow vendor-isolated Google OR-Tools v10.0 CP-SAT and BOP compatibility
facade providing pure immutable handle-passing `OrToolsCpModel`,
`OrToolsCpSolver`, `OrToolsCpProto`, and `OrToolsBop` adapters delegating 100%
to `lib/math/cpsat` and `lib/math/cpsat/io`.

## Isolation Boundary

`lib/compat/ortools/sat` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, `lib/compat/nag*`,
or any other `compat/*` library, and zero Layer 1 libraries may depend on it.
All LCG propagation, global constraints, scheduling, portfolio search, BOP 0-1
optimization, and Protobuf wire codecs live in Rune Layer 1 (`lib/math/cpsat`
and `lib/math/cpsat/io`).

## Modules

- **CP-SAT Model Builder:** `OrToolsCpModel` (`ORTOOLS_CP_MODEL`) mirrors
  OR-Tools `CpModelBuilder` as a pure immutable handle over `CpModel.t`.
- **CP-SAT Solver Facade:** `OrToolsCpSolver` (`ORTOOLS_CP_SOLVER`) wraps
  `CpSolver` with OR-Tools solution accessors and enumeration helpers.
- **CP-SAT Protobuf Facade:** `OrToolsCpProto` (`ORTOOLS_CP_PROTO`) delegates
  wire encoding, decoding, and file export/import to `CpSatProto` and `CpSatIo`.
- **BOP 0-1 Optimizer Facade:** `OrToolsBop` (`ORTOOLS_BOP`) provides an
  immutable builder, portfolio solve, and Protobuf codecs over `Bop`.
