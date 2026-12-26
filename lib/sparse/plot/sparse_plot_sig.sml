(* Publication-grade sparse matrix and solver `Plot.figure` builders over
   `lib/plot` and `lib/viz`: sparsity spy plots, ordering fill-in comparisons,
   elimination trees, Krylov convergence traces, spectra, and AMG hierarchies.

   Area: Numerical computing and statistics

   Equivalents: Matplotlib `pyplot.spy`; SciPy / PyAMG convergence and
   elimination-tree diagnostic plots. *)
signature SPARSE_PLOT =
sig
  (* Figure configuration options shared across all sparse diagnostic plot builders. *)
  type plot_opts = {
    title : string option,       (* Optional main figure or panel title. *)
    xLabel : string option,      (* Optional horizontal axis label override. *)
    yLabel : string option,      (* Optional vertical axis label override. *)
    widthPt : real,              (* Nominal figure width in typographic points. *)
    heightPt : real,             (* Nominal figure height in typographic points. *)
    theme : SparsePlotTheme.t    (* Visual theme controlling palette, colormap, and typography. *)
  }

  (* Default sparse plot options (`widthPt = 432.0`, `heightPt = 288.0`, `SparsePlotTheme.publication`). *)
  val defaultOpts : plot_opts

  (* `spyPlot opts {bins} a` builds a sparsity pattern figure for `a`.

     Uses direct scatter markers when `bins = NONE`, `max(rows a, cols a) <= 2000`,
     and `nnz a <= 50000`, and a density-binned heatmap otherwise. *)
  val spyPlot : plot_opts -> {bins : int option} -> 'a SparseMat.t -> Plot.figure

  (* `orderingComparePlot opts {orderings, showCholFill} a` compares reordered sparsity patterns side-by-side.

     Annotates each panel with `nnz` and, when `showCholFill = true` on a square matrix,
     symbolic Cholesky factor fill counts from `SparseOrder.symbolicCholesky`. *)
  val orderingComparePlot : plot_opts -> {
    orderings : (string * SparseOrder.ordering) list,
    showCholFill : bool
  } -> 'a SparseMat.t -> Plot.figure

  (* `eliminationTreePlot opts {parent, colCounts}` plots an elimination forest and optional column counts. *)
  val eliminationTreePlot : plot_opts -> {
    parent : int vector,
    colCounts : int vector option
  } -> Plot.figure

  (* `krylovConvergencePlot opts {curves}` plots semilogy residual convergence traces across solvers. *)
  val krylovConvergencePlot : plot_opts -> {
    curves : {label : string, history : real vector} list
  } -> Plot.figure

  (* `spectrumPlot opts {eigenvalues, singularValues}` plots complex eigenvalues and/or a singular-value scree curve. *)
  val spectrumPlot : plot_opts -> {
    eigenvalues : Tensor.c128 option,
    singularValues : Tensor.f64 option
  } -> Plot.figure

  (* `amgHierarchyPlot opts h` plots per-level unknowns and matrix nonzeros across AMG hierarchy `h`. *)
  val amgHierarchyPlot : plot_opts -> 'a SparsePrecond.amg_hierarchy -> Plot.figure
end
