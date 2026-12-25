# Graph Exact

<!-- Area: Mathematics, time, and finance -->

Budget-guarded exact branch-and-bound and ILP/FD combinatorial solvers for
`lib/graph` (`GraphExact`): exact maximum clique (Tomita MCQ/MCS), exact
chromatic vertex coloring (DSATUR branch-and-bound + `FdSolver`), exact
minimum-cost Hamiltonian cycle (Held-Karp DP + `FloatSimplex` subtour-cut ILP),
and exact minimum feedback arc set (SCC decomposition + cycle-cut ILP).

This library is Rune-only, extracted from `lib/graph` so core graph algorithms
have zero dependency on `lib/simplex` or `lib/fd`.
