# Google OR-Tools Base Compatibility

<!-- Area: Mathematics -->

Shallow vendor-isolated Google OR-Tools v10.0 base facade wrapping graph flows,
assignment, domain/affine/PWL utilities, and classical CP.

## Isolation Boundary

`lib/compat/ortools/base` is a strictly isolated vendor compatibility facade.
It never imports `lib/compat/pari*`, `lib/compat/magma*`, `lib/compat/nag*`,
or `lib/io`, and zero libraries outside `lib/compat/ortools*` may depend on
it. All algorithmic kernels live in Rune Layer 1 (`lib/graph`,
`lib/graph/exact`, `lib/fd`, `lib/math/opt`, and `lib/collections`); this
library provides zero-logic immutable handle adapters and signed 64-bit
boundary validation.

## Signatures

- **Graph Flows & Assignment:** `ORTOOLS_GRAPH` (`OrToolsGraph`) mirroring
  `SimpleMaxFlow`, `SimpleMinCostFlow` (including `solveMaxFlowWithMinCost`),
  and `SimpleLinearSumAssignment` over `GraphFlowInt` and `GraphMatchInt` with
  signed 64-bit range checks.
- **Domain, Affine & Piecewise-Linear Utilities:** `ORTOOLS_UTIL`
  (`OrToolsUtil`) mirroring `Domain`, `PiecewiseLinearFunction`, and
  `AffineRelation` over `FdDomain`, `PiecewiseLinear`, and `AffineRelation`.
- **Legacy Classical Constraint Programming:** `ORTOOLS_CP` (`OrToolsCp`)
  mirroring legacy `ortools/constraint_solver` as a pure immutable model
  builder delegating 100% of propagation and search to `FdSolver`.
