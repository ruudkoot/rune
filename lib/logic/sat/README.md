# Propositional SAT, Pseudo-Boolean, and MaxSAT

<!-- Area: Logic and solvers -->

Pure Standard ML propositional CDCL SAT, arbitrary-precision pseudo-Boolean,
core-guided MaxSAT, and RUP/DRAT/LRAT proof verification library.

Extracted from `lib/logic` over `lib/collections` and `lib/random` alone, with
zero `lib/bdd`, `lib/dot`, `lib/pretty`, `lib/source`, `lib/unicode`, or
`lib/io` dependencies.

Provides structured `SatError` diagnostics, immutable incremental CDCL solver
`SatCore` (2-watched literals, 1-UIP conflict learning with LBD, EVSIDS, Luby
and Glucose LBD restarts, phase saving, assumption solving with UNSAT core
extraction, bounded inprocessing via unit propagation, subsumption, probing,
vivification, and BVE, plus RUP/DRAT/LRAT proof logging and DIMACS codecs),
exact `IntInf.int` pseudo-Boolean normalization, CNF encoding, optimization,
and OPB codecs in `SatPb`, core-guided Weighted Partial MaxSAT (`Oll`,
`FuMalik`, `LinearDown`, stratification, core minimization, and WCNF codecs)
in `SatMax`, and independent RUP, DRAT, and linear-time LRAT refutation
checkers and codecs in `SatProof`.
