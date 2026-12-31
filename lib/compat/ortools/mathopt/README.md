# Google OR-Tools MathOpt and Linear Solver Compatibility

<!-- Area: Numerical computing and statistics -->

Shallow vendor-isolated Google OR-Tools v10.0 MathOpt and `MPSolver` facades delegating to `OptModel`, `OptDispatch`, `OptIis`, `OptCodec`, and `OptProto`.

## Isolation Boundary

`lib/compat/ortools/mathopt` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, `lib/compat/nag*`,
or any other `lib/compat/*` library, and zero libraries outside
`lib/compat/ortools*` may depend on it. All optimization models, multi-backend
routing, IIS extraction, LP/MPS codecs, and Protobuf wire serialization live
in Rune Layer 1 (`lib/math/opt`, `lib/math/opt/io`, `lib/math/cpsat`, and
`lib/math/combopt`).

## Modules

- **Unified MathOpt Facade:** `OrToolsMathOpt` (`ORTOOLS_MATHOPT`) mirrors
  Google OR-Tools `ortools/math_opt` with pure immutable model builders
  (continuous/integer/binary variables, linear/quadratic/SOC/indicator/SOS1/SOS2
  constraints, primary and prioritized auxiliary objectives, warm starts,
  incremental updates), multi-backend solving via `OptDispatch`, immutable
  incremental solver sessions, IIS extraction, and MathOpt Protobuf codecs.
- **Legacy Linear Solver Facade:** `OrToolsLinearSolver` (`ORTOOLS_LINEAR_SOLVER`)
  mirrors Google OR-Tools `ortools/linear_solver` (`MPSolver`) and
  `ortools/model_builder` as pure immutable handle operations over `OptModel`,
  `OptCodec`, `OptProto`, `OptDispatch`, and `OptIis`.
