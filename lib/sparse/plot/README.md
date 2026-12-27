# Sparse Matrix & Solver Visualizations

<!-- Area: Numerical computing and statistics -->

Publication-grade sparse matrix and solver diagnostics (`SparsePlotTheme`,
`SparsePlot`) built over `lib/plot` and `lib/viz`, producing composable
`Plot.figure` values exportable to SVG, PNG, and PDF.

Includes exact and density-binned sparsity spy plots (`spyPlot`), side-by-side
fill-reducing ordering comparisons (`orderingComparePlot`), elimination tree
visualizations (`eliminationTreePlot`), semilogy Krylov convergence curves
(`krylovConvergencePlot`), complex eigenvalue and singular-value spectra
(`spectrumPlot`), and algebraic multigrid hierarchy charts (`amgHierarchyPlot`).

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
