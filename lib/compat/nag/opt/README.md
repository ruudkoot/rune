# NAG Compatibility: Optimization & Operations Research (E04, E05, H)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/opt`) covering
Chapter `E04` (*Minimizing or Maximizing a Function*, including the immutable
handle-based NAG Optimization Modelling Suite `e04ra`-`e04zz` and pure
reverse-communication `irevcm` adapters), Chapter `E05` (*Global
Optimization*), and Chapter `H` (*Operations Research*) via shallow delegation
over `lib/math/opt` and `lib/math/opt/io`.

## Isolation Boundary

`lib/compat/nag/opt` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All optimization, modelling,
codec, and operations research kernels live in Layer 1 (`lib/math/opt` and
`lib/math/opt/io`); every chapter module exposes canonical NAG short names
alongside descriptive long-name aliases as thin wrappers over immutable handles.

## Signatures

- **Local & Conic Optimization (`E04`):** `NAG_E04` (`NagE04`) covering the
  immutable NOMS handle lifecycle (`e04ra`, `e04re`-`e04rz`, `e04zm`), MPS/SDPA/
  binary snapshot codecs (`e04sa`, `e04sb`), LP/QP/SOCP/SDP/NLP/NLLS/DFO
  solvers (`e04mt`, `e04pt`, `e04st`, `e04sr`, `e04sv`, `e04kf`, `e04gg`,
  `e04gn`, `e04jd`/`e04je`, `e04ff`/`e04fg`), derivative checking (`e04ya`),
  legacy aliases (`e04ab`, `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`,
  `e04nf`, `e04nk`, `e04nq`, `e04uc`, `e04uf`, `e04wd`), and pure step-state
  reverse-communication (`revInit`/`revStep`).
- **Global Optimization (`E05`):** `NAG_E05` (`NagE05`) covering deterministic
  Multi-Level Coordinate Search (`e05jb`), Particle Swarm Optimization
  (`e05sa`, `e05sb`), Multi-Start Constrained SQP (`e05uc`), Differential
  Evolution, Dual Annealing, and Gaussian Process Bayesian Optimization.
- **Operations Research (`H`):** `NAG_H` (`NagH`) covering sparse branch-and-cut
  MILP (`h02bk`), outer-approximation / B&B MINLP (`h02da`), Transportation
  (`h03ab`), Traveling Salesman (`h03bb`), Best-Subset branch-and-bound
  (`h05aa`, `h05ab`), Assignment, and 0-1 / bounded Knapsack.
