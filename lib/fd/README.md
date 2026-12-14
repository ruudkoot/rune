# Finite-domain constraint solver

<!-- Area: Logic and solvers -->

Finite-domain constraint satisfaction and optimization over arbitrary-precision
integers (`IntInf.int`), with canonical interval-set domains, trail-reversible
backtracking, global propagators, and branch-and-bound search.

`FdDomain` represents sets of integers as canonical sorted disjoint
non-adjacent closed intervals with explicit negative and positive infinities,
supporting Boolean set algebra and sound interval arithmetic. `FdSolver`
provides a trail-reversible constraint store with event-driven propagation for
linear and non-linear arithmetic, reification and Boolean connectives,
`allDifferent`, Regin domain-consistent `allDistinct`, flow-based
`globalCardinality`, `element`, `tuplesIn`, `cumulative`, `circuit`,
`automaton`, and `lexChain`, together with configurable variable/value labeling
and branch-and-bound optimization.
