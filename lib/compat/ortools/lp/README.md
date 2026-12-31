# Google OR-Tools LP and PDLP Compatibility

<!-- Area: Numerical computing and statistics -->

Shallow vendor-isolated Google OR-Tools v10.0 LP and PDLP compatibility facade
(`lib/compat/ortools/lp`) providing immutable handle-passing `LinearProgram`
and `QuadraticProgram` adapters delegating 100% to `OptLp`, `OptPdlp`,
`OptCodec`, and `OptProto`.

## Isolation Boundary

`lib/compat/ortools/lp` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, `lib/compat/nag*`,
or `lib/compat/ortools/base`, and zero libraries outside `lib/compat/ortools*`
may depend on it. All simplex, sifting, presolve, decomposition, first-order
PDHG, CPLEX `.lp`, and Protobuf wire kernels live in Rune Layer 1
(`lib/math/opt` and `lib/math/opt/io`).

## Modules

- **Glop LP Facade:** `OrToolsGlop` (`ORTOOLS_GLOP`) mirrors
  `operations_research::glop::LinearProgram` and `GlopParameters` as pure
  immutable handle operations delegating strictly to `OptLp`, `OptCodec`, and
  `OptProto`.
- **PDLP First-Order LP/QP Facade:** `OrToolsPdlp` (`ORTOOLS_PDLP`) mirrors
  `operations_research::pdlp::QuadraticProgram`, `PrimalDualHybridGradient`,
  and `PrimalDualHybridGradientParams` as pure immutable handle operations
  delegating strictly to `OptPdlp` and `OptProto`.
