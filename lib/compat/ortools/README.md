# Google OR-Tools Compatibility

<!-- Area: Numerical computing and statistics -->

Unified Google OR-Tools v10.0 compatibility facade (`lib/compat/ortools`)
exposing `OrTools`, the 31-directory ledger, and all 18 slice sub-structures.

## Isolation Boundary

`lib/compat/ortools` is a strictly isolated vendor compatibility facade. It
never imports `compat/pari*`, `compat/magma*`, or `compat/nag*`, and zero
libraries under `lib/` outside `lib/compat/ortools*` may depend on
`lib/compat/ortools*`. Every sub-structure in `OrTools` is a pure re-export
over the seven vertical slices under `lib/compat/ortools/*`, with zero
algorithmic logic implemented in the compatibility layer.

## Seven Domain-Scoped Slices (18 Modules)

- **`compat/ortools/base`:** `OrToolsGraph`, `OrToolsUtil`, `OrToolsCp`
  (exact integer max-flow, min-cost flow, linear sum assignment, integer
  domains, piecewise-linear functions, affine relations, and classical CP).
- **`compat/ortools/lp`:** `OrToolsGlop`, `OrToolsPdlp` (Glop primal/dual
  revised simplex, sifting, warm-start, decomposition, and matrix-free PDLP
  first-order LP and diagonal convex QP).
- **`compat/ortools/sat`:** `OrToolsCpModel`, `OrToolsCpSolver`,
  `OrToolsCpProto`, `OrToolsBop` (immutable CP-SAT model builder, LCG solver,
  Protobuf wire codecs, and BOP 0-1 portfolio optimizer).
- **`compat/ortools/flatzinc`:** `OrToolsFlatZinc` (FlatZinc 2.0 parsing,
  mznlib flattening, CP-SAT solving, AST checking, and MiniZinc formatting).
- **`compat/ortools/mathopt`:** `OrToolsMathOpt`, `OrToolsLinearSolver`
  (unified MathOpt incremental multi-backend optimization, indicators,
  SOS1/SOS2, multi-objective, IIS, Protobuf codecs, and legacy `MPSolver`).
- **`compat/ortools/routing`:** `OrToolsRouting` (multi-depot vehicle routing,
  cumulative dimensions, pickup and delivery, driver breaks, disjunctions,
  local search metaheuristics, and search parameter Protobuf codecs).
- **`compat/ortools/combopt`:** `OrToolsKnapsack`, `OrToolsSetCover`,
  `OrToolsPacking`, `OrToolsScheduling`, `OrToolsQap` (multi-dimensional
  knapsack, set cover with Caprara-Fischetti-Toth, Brandao-Pedroso Arc-Flow
  vector bin packing, 2D orthogonal packing, JSSP/RCPSP/course scheduling,
  and QAPLIB quadratic assignment).

## 31-Directory OR-Tools v10.0 Ledger

All 31 canonical `ortools/` subdirectories of Google OR-Tools v10.0 are
accounted for mechanically in `OrTools.directories`:

- **16 `InScopeMath` directories:** `algorithms`, `bop`, `flatzinc`, `glop`,
  `graph`, `linear_solver`, `lp_data`, `math_opt`, `model_builder`, `packing`,
  `pdlp`, `routing`, `sat`, `scheduling`, `set_cover`, and `util`.
- **1 `MappedExisting` directory:** `constraint_solver` (deprecated general
  CP mapped onto extended `lib/fd` with VRP local search in `lib/math/routing`).
- **14 `ExcludedPlatform` directories:** `base`, `copts`, `cpp`, `dotnet`,
  `doxygen`, `gurobi`, `init`, `java`, `javatests`, `julia`, `port`, `python`,
  `service`, and `third_party_solvers`.
