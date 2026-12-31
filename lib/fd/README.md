# Finite-domain constraint solver

<!-- Area: Logic and solvers -->

Finite-domain constraint satisfaction and optimization over arbitrary-precision
integers (`IntInf.int`), with canonical interval-set domains, trail-reversible
backtracking, global propagators, and branch-and-bound search.

`FdDomain` represents sets of integers as canonical sorted disjoint
non-adjacent closed intervals with explicit negative and positive infinities,
supporting Boolean set algebra, sound interval arithmetic, flat-interval
conversions (`fromFlatIntervals`, `toFlatIntervals`), domain simplification
(`simplifyUsingDomain`), bounded-interval relaxation (`relaxMaxIntervals`),
and exact inverse or continuous linear scaling (`inverseMul`, `continuousMul`).
`AffineRelation` provides an immutable weighted union-find maintaining exact
arbitrary-precision affine equivalences `x = coeff * y + offset` for presolve
variable substitution. `FdSolver` provides a trail-reversible constraint store
with event-driven propagation for linear and non-linear arithmetic, reification
and Boolean connectives, `allDifferent`, Regin domain-consistent `allDistinct`,
`allDifferentExcept0`, flow-based `globalCardinality`, `count`, `element`,
`inverse`, `tuplesIn`, `tableNegated`, `cumulative`, `diffn`, `pack`,
`reservoir`, `deviation`, `circuit`, `automaton`, and `lexChain`, together
with configurable variable/value labeling, branch-and-bound optimization, and
deterministic feasibility-preserving `localSearch`.
