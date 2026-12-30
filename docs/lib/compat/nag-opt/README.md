# NAG Compatibility: Optimization &amp; Operations Research (E04, E05, H)

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/opt`) covering
Chapter `E04` (\*Minimizing or Maximizing a Function\*, including the immutable
handle-based NAG Optimization Modelling Suite [`e04ra`](sig/NAG_E04.md#val-nag_opt_handle_init)\-`e04zz` and pure
reverse-communication `irevcm` adapters), Chapter `E05` (\*Global
Optimization\*), and Chapter `H` (\*Operations Research\*) via shallow delegation
over `lib/math/opt` and `lib/math/opt/io`.

\#\# Isolation Boundary

`lib/compat/nag/opt` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All optimization, modelling,
codec, and operations research kernels live in Layer 1 (`lib/math/opt` and
`lib/math/opt/io`); every chapter module exposes canonical NAG short names
alongside descriptive long-name aliases as thin wrappers over immutable handles.

\#\# Signatures

- \*\*Local &amp; Conic Optimization (`E04`):\*\* [`NAG_E04`](sig/NAG_E04.md) ([`NagE04`](str/NagE04.md)) covering the
  immutable NOMS handle lifecycle ([`e04ra`](sig/NAG_E04.md#val-nag_opt_handle_init), [`e04re`](sig/NAG_E04.md#val-nag_opt_handle_set_linobj)\-[`e04rz`](sig/NAG_E04.md#val-nag_opt_handle_free), [`e04zm`](sig/NAG_E04.md#val-nag_opt_handle_opt_set)), MPS/SDPA/
  binary snapshot codecs (`e04sa`, [`e04sb`](sig/NAG_E04.md#val-nag_opt_handle_snapshot)), LP/QP/SOCP/SDP/NLP/NLLS/DFO
  solvers ([`e04mt`](sig/NAG_E04.md#val-nag_opt_handle_solve_lp_ipm), [`e04pt`](sig/NAG_E04.md#val-nag_opt_handle_solve_socp), [`e04st`](sig/NAG_E04.md#val-nag_opt_handle_solve_ipopt), [`e04sr`](sig/NAG_E04.md#val-nag_opt_handle_solve_sqp), [`e04sv`](sig/NAG_E04.md#val-nag_opt_handle_solve_pennon), [`e04kf`](sig/NAG_E04.md#val-nag_opt_handle_solve_bounds_foas), [`e04gg`](sig/NAG_E04.md#val-nag_opt_handle_solve_bxnl),
  [`e04gn`](sig/NAG_E04.md#val-nag_opt_handle_solve_nldf), [`e04jd`](sig/NAG_E04.md#val-e04je)/`e04je`, [`e04ff`](sig/NAG_E04.md#val-e04fg)/`e04fg`), derivative checking ([`e04ya`](sig/NAG_E04.md#val-nag_opt_check_deriv)),
  legacy aliases (`e04ab`, `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`,
  `e04nf`, `e04nk`, `e04nq`, [`e04uc`](sig/NAG_E04.md#val-e04uf), `e04uf`, `e04wd`), and pure step-state
  reverse-communication (`revInit`/`revStep`).
- \*\*Global Optimization (`E05`):\*\* [`NAG_E05`](sig/NAG_E05.md) ([`NagE05`](str/NagE05.md)) covering deterministic
  Multi-Level Coordinate Search ([`e05jb`](sig/NAG_E05.md#val-nag_glopt_bnd_mcs_solve)), Particle Swarm Optimization
  ([`e05sa`](sig/NAG_E05.md#val-nag_glopt_bnd_pso), [`e05sb`](sig/NAG_E05.md#val-nag_glopt_nlp_pso)), Multi-Start Constrained SQP ([`e05uc`](sig/NAG_E05.md#val-nag_glopt_nlp_multistart_sqp)), Differential
  Evolution, Dual Annealing, and Gaussian Process Bayesian Optimization.
- \*\*Operations Research (`H`):\*\* [`NAG_H`](sig/NAG_H.md) ([`NagH`](str/NagH.md)) covering sparse branch-and-cut
  MILP ([`h02bk`](sig/NAG_H.md#val-nag_mip_ilp_sparse)), outer-approximation / B&amp;B MINLP ([`h02da`](sig/NAG_H.md#val-nag_mip_minlp)), Transportation
  ([`h03ab`](sig/NAG_H.md#val-nag_mip_transportation)), Traveling Salesman ([`h03bb`](sig/NAG_H.md#val-nag_mip_tsp)), Best-Subset branch-and-bound
  ([`h05aa`](sig/NAG_H.md#val-h05ab), `h05ab`), Assignment, and 0-1 / bounded Knapsack.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`NAG_E04`](sig/NAG_E04.md) | NAG Mark 31.1 Chapter `E04` compatibility facade covering the immutable handle-based Optimization Modelling Suite ([`e04ra`](sig/NAG_E04.md#val-nag_opt_handle_init)\-`e04zz`), MPS/SDPA/binary codecs (`e04sa`, [`e04sb`](sig/NAG_E04.md#val-nag_opt_handle_snapshot)), LP/QP/SOCP/SDP/NLP/NLLS/DFO solvers ([`e04mt`](sig/NAG_E04.md#val-nag_opt_handle_solve_lp_ipm), [`e04pt`](sig/NAG_E04.md#val-nag_opt_handle_solve_socp), [`e04st`](sig/NAG_E04.md#val-nag_opt_handle_solve_ipopt), [`e04sr`](sig/NAG_E04.md#val-nag_opt_handle_solve_sqp), [`e04sv`](sig/NAG_E04.md#val-nag_opt_handle_solve_pennon), [`e04kf`](sig/NAG_E04.md#val-nag_opt_handle_solve_bounds_foas), [`e04gg`](sig/NAG_E04.md#val-nag_opt_handle_solve_bxnl), [`e04gn`](sig/NAG_E04.md#val-nag_opt_handle_solve_nldf), [`e04jd`](sig/NAG_E04.md#val-e04je)/ `e04je`, [`e04ff`](sig/NAG_E04.md#val-e04fg)/`e04fg`), derivative checker ([`e04ya`](sig/NAG_E04.md#val-nag_opt_check_deriv)), legacy aliases (`e04ab`, `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`, `e04nf`, `e04nk`, `e04nq`, [`e04uc`](sig/NAG_E04.md#val-e04uf), `e04uf`, `e04wd`), and pure step-state reverse communication (`revInit`, `revStep`). |
| [`NAG_E05`](sig/NAG_E05.md) | NAG Mark 31.1 Chapter `E05` Global Optimization compatibility facade covering deterministic Multi-Level Coordinate Search ([`e05jb`](sig/NAG_E05.md#val-nag_glopt_bnd_mcs_solve)), Particle Swarm Optimization ([`e05sa`](sig/NAG_E05.md#val-nag_glopt_bnd_pso), [`e05sb`](sig/NAG_E05.md#val-nag_glopt_nlp_pso)), Multi-Start Constrained Local Optimization ([`e05uc`](sig/NAG_E05.md#val-nag_glopt_nlp_multistart_sqp)), Differential Evolution, Dual Annealing, and Gaussian Process Bayesian Optimization over `OptGlobal`. |
| [`NAG_H`](sig/NAG_H.md) | NAG Mark 31.1 Chapter `H` Operations Research compatibility facade covering sparse branch-and-cut MILP ([`h02bk`](sig/NAG_H.md#val-nag_mip_ilp_sparse)), outer-approximation and B&amp;B MINLP ([`h02da`](sig/NAG_H.md#val-nag_mip_minlp)), Transportation ([`h03ab`](sig/NAG_H.md#val-nag_mip_transportation)), Traveling Salesman ([`h03bb`](sig/NAG_H.md#val-nag_mip_tsp)), exact best-k-subset branch-and-bound ([`h05aa`](sig/NAG_H.md#val-h05ab), `h05ab`), linear assignment, and 0-1 / bounded knapsack over `OptMilp`, `OptMinlp`, and `OptOr`. |

---

<sub>Generated by runedoc; do not edit.</sub>
