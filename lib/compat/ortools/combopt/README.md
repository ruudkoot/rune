# Google OR-Tools Combinatorial OR Compatibility

<!-- Area: Numerical computing and statistics -->

Shallow vendor-isolated Google OR-Tools v10.0 compatibility facades for knapsack, set cover, bin packing, scheduling, and QAP over `lib/math/combopt`.

## Isolation Boundary

`lib/compat/ortools/combopt` is a strictly isolated vendor compatibility facade.
It imports zero other `lib/compat/*` libraries and provides pure immutable
handle-passing adapters delegating all algorithms, codecs, and Protobuf wire
serialization to `lib/math/combopt` and `lib/math/combopt/io`.

## Signatures

- **Knapsack (`ORTOOLS_KNAPSACK` / `OrToolsKnapsack`):** Pure immutable adapter for `KnapsackSolver` with all OR-Tools solver types.
- **Set Cover (`ORTOOLS_SET_COVER` / `OrToolsSetCover`):** Pure immutable adapter for `SetCoverModel`, `CapacityModel`, heuristics, CFT, and exact MIP/CP-SAT solvers.
- **Packing (`ORTOOLS_PACKING` / `OrToolsPacking`):** Pure immutable adapter for Brandao-Pedroso Arc-Flow vector bin packing and 2D orthogonal bin packing.
- **Scheduling (`ORTOOLS_SCHEDULING` / `OrToolsScheduling`):** Pure immutable adapter for JSSP/FJSSP, RCPSP, and Course Scheduling models and codecs.
- **QAP (`ORTOOLS_QAP` / `OrToolsQap`):** Pure immutable adapter for QAPLIB reading, exact CP-SAT/MILP solving, and Robust Tabu Search.
