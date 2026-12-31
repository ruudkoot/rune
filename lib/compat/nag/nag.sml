(* Unified NAG Mark 31.1 compatibility facade (`Nag`) re-exporting all 48
   chapter sub-structures across all ten domain slices, the mechanical
   51-chapter Mark 31.1 completeness ledger, and flagship short-name and
   descriptive long-name aliases with zero algorithmic logic.

   Implements: NAG *)
structure Nag : NAG =
struct
  (* ---- Mark 31.1 51-chapter completeness ledger ---- *)

  val markVersion = "Mark 31.1"

  datatype chapter_status =
      InScopeMath
    | MappedExisting
    | ExcludedPlatform

  type chapter_info = {
    chapter : string,
    title : string,
    status : chapter_status,
    slice : string,
    moduleName : string,
    nativeLibs : string list,
    note : string
  }

  val chapters : chapter_info list = [
    {chapter = "A00",
     title = "Library Identification",
     status = ExcludedPlatform,
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Commercial license and library mark identification excluded in Rune"},
    {chapter = "A02",
     title = "Complex Arithmetic",
     status = InScopeMath,
     slice = "compat/nag/base",
     moduleName = "NagA02",
     nativeLibs = ["math/float"],
     note = "Complex arithmetic, sqrt, modulus, division, expm1, log1p, and hypot"},
    {chapter = "C02",
     title = "Zeros of Polynomials",
     status = InScopeMath,
     slice = "compat/nag/core",
     moduleName = "NagC02",
     nativeLibs = ["math/float"],
     note = "Complex and real polynomial root finding via Jenkins-Traub, Laguerre, and closed forms"},
    {chapter = "C05",
     title = "Roots of One or More Transcendental Equations",
     status = InScopeMath,
     slice = "compat/nag/core",
     moduleName = "NagC05",
     nativeLibs = ["math/float"],
     note = "1D bracketed/derivative/rcomm root finding, Lambert W, and nD nonlinear systems"},
    {chapter = "C06",
     title = "Summation of Series and Fast Fourier Transforms",
     status = InScopeMath,
     slice = "compat/nag/core, compat/nag/sparsefft",
     moduleName = "NagC06Series, NagC06",
     nativeLibs = ["math/float", "fft"],
     note = "Levin/Wynn series acceleration, inverse Laplace, 1D/2D/ND FFT/DCT/DST, and Fast Gauss Transform"},
    {chapter = "C09",
     title = "Wavelet Transforms",
     status = InScopeMath,
     slice = "compat/nag/sparsefft",
     moduleName = "NagC09",
     nativeLibs = ["fft"],
     note = "1D/2D/3D DWT, MODWT, CWT, wavelet packets, and integer lifting wavelets"},
    {chapter = "D01",
     title = "Quadrature",
     status = InScopeMath,
     slice = "compat/nag/core",
     moduleName = "NagD01",
     nativeLibs = ["math/float", "random"],
     note = "1D QUADPACK/Gauss/tanh-sinh/rcomm quadrature and multi-D Genz-Malik/Smolyak/MC/QMC"},
    {chapter = "D02",
     title = "Ordinary Differential Equations",
     status = InScopeMath,
     slice = "compat/nag/diffeq",
     moduleName = "NagD02",
     nativeLibs = ["math/diffeq", "math/float"],
     note = "Explicit RK/DOP853, Adams, stiff BDF/Radau, DAE, BVP, and Sturm-Liouville solvers"},
    {chapter = "D03",
     title = "Partial Differential Equations",
     status = InScopeMath,
     slice = "compat/nag/pde",
     moduleName = "NagD03",
     nativeLibs = ["math/pde"],
     note = "1D/2D MOL parabolic and hyperbolic PDEs, 2D/3D elliptic solvers, 2D FEM, and Black-Scholes PDE"},
    {chapter = "D04",
     title = "Numerical Differentiation",
     status = InScopeMath,
     slice = "compat/nag/core",
     moduleName = "NagD04",
     nativeLibs = ["math/float"],
     note = "Neville high-order derivatives, Richardson gradients/Jacobians/Hessians, complex-step, and Savitzky-Golay"},
    {chapter = "D05",
     title = "Integral Equations",
     status = InScopeMath,
     slice = "compat/nag/diffeq",
     moduleName = "NagD05",
     nativeLibs = ["math/diffeq"],
     note = "Linear Fredholm 2nd-kind, Volterra 1st/2nd-kind, and weakly singular Abel integral equations"},
    {chapter = "D06",
     title = "Mesh Generation",
     status = InScopeMath,
     slice = "compat/nag/pde",
     moduleName = "NagD06",
     nativeLibs = ["geom2d", "mesh", "math/pde"],
     note = "2D boundary discretization, CDT/Ruppert refinement, advancing front, smoothing, and FEM sparsity"},
    {chapter = "E01",
     title = "Interpolation",
     status = InScopeMath,
     slice = "compat/nag/interp",
     moduleName = "NagE01",
     nativeLibs = ["math/interp", "math/float"],
     note = "1D Hermite/cubic/rational, 2D/nD gridded B-spline, and scattered Shepard/RBF/Delaunay interpolation"},
    {chapter = "E02",
     title = "Curve and Surface Fitting",
     status = InScopeMath,
     slice = "compat/nag/interp",
     moduleName = "NagE02",
     nativeLibs = ["math/interp"],
     note = "FITPACK B-spline curves and surfaces, 1D/2D Chebyshev series, L1/minimax Remez, and Pade/AAA"},
    {chapter = "E04",
     title = "Minimizing or Maximizing a Function",
     status = InScopeMath,
     slice = "compat/nag/opt",
     moduleName = "NagE04",
     nativeLibs = ["math/opt", "math/opt/io"],
     note = "NOMS OptModel handles and LP, QP, QCQP, SOCP, SDP, NLP, NLLS, and derivative-free solvers"},
    {chapter = "E05",
     title = "Global Optimization of a Function",
     status = InScopeMath,
     slice = "compat/nag/opt",
     moduleName = "NagE05",
     nativeLibs = ["math/opt"],
     note = "Multilevel coordinate search, PSO, multi-start SQP, differential evolution, dual annealing, and BO"},
    {chapter = "F01",
     title = "Matrix Operations, Including Inversion",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF01",
     nativeLibs = ["tensor"],
     note = "Matrix exp/log/sqrt/trig/power/funm, Frechet derivatives, Riccati equations, and format conversions"},
    {chapter = "F02",
     title = "Eigenvalues and Eigenvectors",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF02",
     nativeLibs = ["tensor"],
     note = "High-level dense symmetric/general/generalized eigensolvers, SVD, and quadratic/polynomial eigenproblems"},
    {chapter = "F03",
     title = "Determinants",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF03",
     nativeLibs = ["tensor"],
     note = "General, SPD, and banded matrix determinant and overflow-safe log-determinant wrappers"},
    {chapter = "F04",
     title = "Simultaneous Linear Equations",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF04",
     nativeLibs = ["tensor"],
     note = "Dense, tridiagonal, banded, Toeplitz Levinson-Durbin/Trench, least-squares, and expert refined solvers"},
    {chapter = "F05",
     title = "Orthogonalization",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF05",
     nativeLibs = ["tensor"],
     note = "Modified Gram-Schmidt with reorthogonalization and Householder orthogonalization"},
    {chapter = "F06",
     title = "Linear Algebra Support Routines",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF06",
     nativeLibs = ["tensor"],
     note = "Dense, banded, and packed BLAS Level 1, 2, and 3 operations and Givens rotations"},
    {chapter = "F07",
     title = "Linear Equations (LAPACK)",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF07",
     nativeLibs = ["tensor"],
     note = "LAPACK LU, Cholesky, Bunch-Kaufman LDLT, banded, packed, RFP, equilibration, and rank-1 updates"},
    {chapter = "F08",
     title = "Least-squares and Eigenvalue Problems (LAPACK)",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF08",
     nativeLibs = ["tensor"],
     note = "LAPACK QR/LQ/RQ, GSVD, GQR/GRQ, LSE/GLM, MRRR/subset EVD, Schur/QZ reordering, and condition numbers"},
    {chapter = "F10",
     title = "Randomized Numerical Linear Algebra",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF10",
     nativeLibs = ["tensor"],
     note = "Mark 31.1 randomized SVD, fast SRDCT random projections, adaptive QB, and Nystrom approximations"},
    {chapter = "F11",
     title = "Large Scale Linear Systems",
     status = InScopeMath,
     slice = "compat/nag/sparsefft",
     moduleName = "NagF11",
     nativeLibs = ["sparse"],
     note = "Sparse direct LU/Cholesky/LDLT/QR, preconditioners including additive Schwarz, and Krylov rcomm drivers"},
    {chapter = "F12",
     title = "Large Scale Eigenproblems",
     status = InScopeMath,
     slice = "compat/nag/sparsefft",
     moduleName = "NagF12",
     nativeLibs = ["sparse"],
     note = "Lanczos/Krylov-Schur/SVDS, FEAST contour-integration eigensolvers, sparse QEP/PEP, and rcomm drivers"},
    {chapter = "F16",
     title = "Further Linear Algebra Support Routines",
     status = InScopeMath,
     slice = "compat/nag/linalg",
     moduleName = "NagF16",
     nativeLibs = ["tensor", "math/float"],
     note = "Extended-precision BLAS L1/L2 via DotAcc, matrix norms and scaling, and integer vector kernels"},
    {chapter = "G01",
     title = "Simple Calculations on Statistical Data",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG01",
     nativeLibs = ["stats/core", "stats"],
     note = "Summary statistics, univariate/multivariate Normal and Student-t CDFs, Grubbs, and Durbin-Watson"},
    {chapter = "G02",
     title = "Correlation and Regression Analysis",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG02",
     nativeLibs = ["stats/multivar", "stats"],
     note = "Qi-Sun nearest correlation matrix, linear/GLM/mixed/stepwise/PLS/PCR/Ridge/Lasso/LARS regression"},
    {chapter = "G03",
     title = "Multivariate Methods",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG03",
     nativeLibs = ["stats/multivar", "stats"],
     note = "PCA, MANOVA, CCA, Procrustes, factor rotations, LDA/QDA, clustering, and correspondence analysis"},
    {chapter = "G04",
     title = "Analysis of Variance",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG04",
     nativeLibs = ["stats"],
     note = "Factorial/Latin-square/split-plot/BIBD ANOVA, contrasts, multiple comparisons, and optimal designs"},
    {chapter = "G05",
     title = "Random Number Generators",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG05",
     nativeLibs = ["random", "stats"],
     note = "Multi-engine PRNGs with skip/leapfrog, Sobol/Halton/Faure/Niederreiter QMC, copulas, and stochastic processes"},
    {chapter = "G07",
     title = "Univariate Estimation",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG07",
     nativeLibs = ["stats"],
     note = "Censored and grouped Normal/Weibull/GPD MLE, Huber M-estimation, trimmed means, and Peirce outliers"},
    {chapter = "G08",
     title = "Nonparametric Statistics",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG08",
     nativeLibs = ["stats"],
     note = "Sign, Wilcoxon, Mann-Whitney, Kruskal-Wallis, Friedman, Cochran Q, Mood, Siegel-Tukey, and KS/AD tests"},
    {chapter = "G10",
     title = "Smoothing in Statistics",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG10",
     nativeLibs = ["stats"],
     note = "Reinsch cubic smoothing splines with GCV, kernel density estimation, running medians, and PAVA isotonic fit"},
    {chapter = "G11",
     title = "Contingency Table Analysis",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG11",
     nativeLibs = ["stats"],
     note = "Chi-squared, multi-way marginalization, iterative proportional fitting log-linear, and probit models"},
    {chapter = "G12",
     title = "Survival Analysis",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG12",
     nativeLibs = ["stats"],
     note = "Actuarial life tables, Kaplan-Meier, Nelson-Aalen, log-rank, Cox proportional hazards, and AFT models"},
    {chapter = "G13",
     title = "Time Series Analysis",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG13",
     nativeLibs = ["stats"],
     note = "ARIMA, VARMA, square-root/EKF/UKF/particle filters, transfer functions, GARCH/BEKK/CCC, and PELT changepoints"},
    {chapter = "G22",
     title = "Linear Model Specification",
     status = InScopeMath,
     slice = "compat/nag/stats",
     moduleName = "NagG22",
     nativeLibs = ["stats"],
     note = "Immutable handle-based Wilkinson formula specification, contrast management, and design matrix construction"},
    {chapter = "H",
     title = "Operations Research",
     status = InScopeMath,
     slice = "compat/nag/opt",
     moduleName = "NagH",
     nativeLibs = ["math/opt"],
     note = "Sparse branch-and-cut MILP, MINLP, transportation, TSP, exact best-k-subset, assignment, and knapsack"},
    {chapter = "M01",
     title = "Sorting and Searching",
     status = MappedExisting,
     slice = "compat/nag/base",
     moduleName = "NagM01",
     nativeLibs = ["collections", "tensor"],
     note = "Mapped to lib/collections (VectorSort, BinarySearch, Rank) and lib/tensor"},
    {chapter = "P01",
     title = "Error Trapping",
     status = ExcludedPlatform,
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Fortran-only ifail error trapping replaced by structured SML exceptions"},
    {chapter = "S",
     title = "Approximations of Special Functions (S01-S22) and Options Schemes (S30)",
     status = InScopeMath,
     slice = "compat/nag/core, compat/nag/finance",
     moduleName = "NagS, NagS30",
     nativeLibs = ["math/float", "finance"],
     note = "Special functions S01-S22 in NagS (lib/math/float) and S30 financial option pricing in NagS30 (lib/finance)"},
    {chapter = "X01",
     title = "Mathematical Constants",
     status = InScopeMath,
     slice = "compat/nag/base",
     moduleName = "NagX01",
     nativeLibs = ["math/float"],
     note = "IEEE-754 binary64 pi and Euler-Mascheroni constants via FloatConst"},
    {chapter = "X02",
     title = "Machine Constants",
     status = InScopeMath,
     slice = "compat/nag/base",
     moduleName = "NagX02",
     nativeLibs = ["math/float"],
     note = "IEEE-754 binary64 precision, exponent, range, and ULP inquiries via FloatConst"},
    {chapter = "X03",
     title = "Inner Products",
     status = InScopeMath,
     slice = "compat/nag/base",
     moduleName = "NagX03",
     nativeLibs = ["math/float"],
     note = "Ogita-Rump-Oishi compensated and Shewchuk exact real/complex inner products via DotAcc"},
    {chapter = "X04",
     title = "Input/Output Utilities",
     status = ExcludedPlatform,
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Fortran unit and formatted matrix I/O excluded; Rune uses Pretty and PrettyRepl"},
    {chapter = "X05",
     title = "Date and Time Utilities",
     status = MappedExisting,
     slice = "compat/nag/base",
     moduleName = "NagX05",
     nativeLibs = ["calendar"],
     note = "Mapped to lib/calendar and Standard Basis Time/Date/Timer"},
    {chapter = "X06",
     title = "OpenMP Utilities",
     status = ExcludedPlatform,
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "OpenMP thread-count controls excluded because the Rune VM is single-threaded"},
    {chapter = "X07",
     title = "IEEE Arithmetic",
     status = ExcludedPlatform,
     slice = "",
     moduleName = "",
     nativeLibs = [],
     note = "Hardware sticky IEEE exception flags excluded; Rune uses Basis IEEEReal and Real.isFinite/isNan"}
  ]

  local
    fun upperAscii (s : string) : string =
      String.map Char.toUpper s

    fun isSChapterSubcode (u : string) : bool =
      String.size u = 3
      andalso String.sub (u, 0) = #"S"
      andalso Char.isDigit (String.sub (u, 1))
      andalso Char.isDigit (String.sub (u, 2))
      andalso (case Int.fromString (String.extract (u, 1, NONE)) of
                 SOME n => (n >= 1 andalso n <= 22) orelse n = 30
               | NONE => false)
  in
    fun chapterInfo (code : string) : chapter_info option =
      let
        val u = upperAscii code
        val key = if isSChapterSubcode u then "S" else u
      in
        List.find (fn info => #chapter info = key) chapters
      end
  end

  val inScopeChapters =
    List.filter (fn info => #status info = InScopeMath) chapters

  val mappedExistingChapters =
    List.filter (fn info => #status info = MappedExisting) chapters

  val excludedPlatformChapters =
    List.filter (fn info => #status info = ExcludedPlatform) chapters

  (* ---- Chapter sub-structures (all 10 slices, 48 modules) ---- *)

  structure A02 = NagA02
  structure C02 = NagC02
  structure C05 = NagC05
  structure C06Series = NagC06Series
  structure C06 = NagC06
  structure C09 = NagC09
  structure D01 = NagD01
  structure D02 = NagD02
  structure D03 = NagD03
  structure D04 = NagD04
  structure D05 = NagD05
  structure D06 = NagD06
  structure E01 = NagE01
  structure E02 = NagE02
  structure E04 = NagE04
  structure E05 = NagE05
  structure F01 = NagF01
  structure F02 = NagF02
  structure F03 = NagF03
  structure F04 = NagF04
  structure F05 = NagF05
  structure F06 = NagF06
  structure F07 = NagF07
  structure F08 = NagF08
  structure F10 = NagF10
  structure F11 = NagF11
  structure F12 = NagF12
  structure F16 = NagF16
  structure G01 = NagG01
  structure G02 = NagG02
  structure G03 = NagG03
  structure G04 = NagG04
  structure G05 = NagG05
  structure G07 = NagG07
  structure G08 = NagG08
  structure G10 = NagG10
  structure G11 = NagG11
  structure G12 = NagG12
  structure G13 = NagG13
  structure G22 = NagG22
  structure H = NagH
  structure M01 = NagM01
  structure S = NagS
  structure S30 = NagS30
  structure X01 = NagX01
  structure X02 = NagX02
  structure X03 = NagX03
  structure X05 = NagX05

  (* ---- Flagship aliases: base utilities ---- *)

  val x01aa = NagX01.x01aa
  val nag_pi = NagX01.nag_pi
  val x01ab = NagX01.x01ab
  val nag_euler = NagX01.nag_euler
  val x02aj = NagX02.x02aj
  val nag_machine_precision = NagX02.nag_machine_precision
  val x03aa = NagX03.x03aa
  val nag_real_inner_prod = NagX03.nag_real_inner_prod
  val a02aa = NagA02.a02aa
  val nag_complex_sqrt = NagA02.nag_complex_sqrt
  val a02ab = NagA02.a02ab
  val nag_complex_abs = NagA02.nag_complex_abs
  val m01ca = NagM01.m01ca
  val nag_real_sort = NagM01.nag_real_sort
  val x05aa = NagX05.x05aa
  val nag_date_time = NagX05.nag_date_time

  (* ---- Flagship aliases: core ---- *)

  val c02af = NagC02.c02af
  val nag_zeros_poly_complex = NagC02.nag_zeros_poly_complex
  val c02ag = NagC02.c02ag
  val nag_zeros_poly_real = NagC02.nag_zeros_poly_real
  val c05ay = NagC05.c05ay
  val nag_zero_cont_func_bd_1 = NagC05.nag_zero_cont_func_bd_1
  val c06ba = NagC06Series.c06ba
  val nag_sum_accelerate_levin = NagC06Series.nag_sum_accelerate_levin
  val d01aj = NagD01.d01aj
  val nag_quad_1d_fin_gen = NagD01.nag_quad_1d_fin_gen
  val d04aa = NagD04.d04aa
  val nag_numdiff_1d_high_order = NagD04.nag_numdiff_1d_high_order
  val s15ae = NagS.s15ae
  val nag_specfun_erf = NagS.nag_specfun_erf
  val s17ae = NagS.s17ae
  val nag_specfun_bessel_j0 = NagS.nag_specfun_bessel_j0

  (* ---- Flagship aliases: linalg ---- *)

  val f01ec = NagF01.f01ec
  val nag_real_mat_exp = NagF01.nag_real_mat_exp
  val f02fa = NagF02.f02fa
  val nag_real_symm_all_eigenvalues = NagF02.nag_real_symm_all_eigenvalues
  val f03ba = NagF03.f03ba
  val nag_real_gen_slogdet = NagF03.nag_real_gen_slogdet
  val f04ba = NagF04.f04ba
  val nag_real_lin_eqn = NagF04.nag_real_lin_eqn
  val f07ad = NagF07.f07ad
  val nag_dgetrf = NagF07.nag_dgetrf
  val f08fa = NagF08.f08fa
  val nag_dsyev = NagF08.nag_dsyev
  val f10ca = NagF10.f10ca
  val nag_rand_svd = NagF10.nag_rand_svd
  val f16ea = NagF16.f16ea
  val nag_ddot_ex = NagF16.nag_ddot_ex

  (* ---- Flagship aliases: sparsefft ---- *)

  val c06pa = NagC06.c06pa
  val nag_fft_real_1d = NagC06.nag_fft_real_1d
  val c06pc = NagC06.c06pc
  val nag_fft_complex_1d = NagC06.nag_fft_complex_1d
  val c09ca = NagC09.c09ca
  val nag_dwt_1d = NagC09.nag_dwt_1d
  val f11ja = NagF11.f11ja
  val nag_sparse_chol_factor = NagF11.nag_sparse_chol_factor
  val f11md = NagF11.f11md
  val nag_sparse_lu_factor = NagF11.nag_sparse_lu_factor
  val f12ja = NagF12.f12ja
  val nag_feast_default_opts = NagF12.nag_feast_default_opts
  val f12jb = NagF12.f12jb
  val nag_feast_hermitian = NagF12.nag_feast_hermitian

  (* ---- Flagship aliases: interp ---- *)

  val e01be = NagE01.e01be
  val nag_1d_monotonic_interpolant = NagE01.nag_1d_monotonic_interpolant
  val e01bf = NagE01.e01bf
  val nag_1d_monotonic_eval = NagE01.nag_1d_monotonic_eval
  val e02ba = NagE02.e02ba
  val nag_1d_spline_fit_knots = NagE02.nag_1d_spline_fit_knots
  val e02ad = NagE02.e02ad
  val nag_1d_cheb_fit = NagE02.nag_1d_cheb_fit

  (* ---- Flagship aliases: diffeq ---- *)

  val d02cj = NagD02.d02cj
  val nag_ode_ivp_adams_roots = NagD02.nag_ode_ivp_adams_roots
  val d05aa = NagD05.d05aa
  val nag_inteq_fredholm2_smooth = NagD05.nag_inteq_fredholm2_smooth

  (* ---- Flagship aliases: pde ---- *)

  val d03pc = NagD03.d03pc
  val nag_pde_1d_parab_fd = NagD03.nag_pde_1d_parab_fd
  val d06aa = NagD06.d06aa
  val nag_mesh2d_inc = NagD06.nag_mesh2d_inc

  (* ---- Flagship aliases: opt ---- *)

  val e04ra = NagE04.e04ra
  val nag_opt_handle_init = NagE04.nag_opt_handle_init
  val e04mt = NagE04.e04mt
  val nag_opt_handle_solve_lp_ipm = NagE04.nag_opt_handle_solve_lp_ipm
  val e05jb = NagE05.e05jb
  val nag_glopt_bnd_mcs_solve = NagE05.nag_glopt_bnd_mcs_solve
  val h02bk = NagH.h02bk
  val nag_mip_ilp_sparse = NagH.nag_mip_ilp_sparse

  (* ---- Flagship aliases: stats ---- *)

  val g01aa = NagG01.g01aa
  val nag_summary_stats_1var = NagG01.nag_summary_stats_1var
  val g01ea = NagG01.g01ea
  val nag_prob_normal = NagG01.nag_prob_normal
  val g02aa = NagG02.g02aa
  val nag_correg_corrmat_nearest = NagG02.nag_correg_corrmat_nearest
  val g03aa = NagG03.g03aa
  val nag_mv_prin_comp = NagG03.nag_mv_prin_comp
  val g05kf = NagG05.g05kf
  val nag_rand_init_repeat = NagG05.nag_rand_init_repeat
  val g13na = NagG13.g13na
  val nag_tsa_cp_pelt = NagG13.nag_tsa_cp_pelt
  val g22ya = NagG22.g22ya
  val nag_lm_formula_init = NagG22.nag_lm_formula_init

  (* ---- Flagship aliases: finance ---- *)

  val s30aa = NagS30.s30aa
  val nag_opt_bsm_price = NagS30.nag_opt_bsm_price
  val s30ab = NagS30.s30ab
  val nag_opt_bsm_greeks = NagS30.nag_opt_bsm_greeks
end
