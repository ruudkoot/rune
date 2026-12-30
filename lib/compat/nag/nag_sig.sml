(* Unified NAG Mark 31.1 compatibility facade (`NAG`) unifying all ten
   chapter-scoped slices, all 48 chapter modules, and the 51-chapter ledger.

   Exposes the complete NAG Mark 31.1 chapter ledger (`44` active mathematical
   chapters, `2` mapped utility chapters, and `5` excluded platform chapters),
   every chapter sub-structure under `Nag.<Chapter>`, and flagship short-name
   and descriptive long-name convenience re-exports across all ten slices with
   zero algorithmic logic in the compatibility layer.

   Area: Mathematics

   Equivalents: NAG Library Mark 31.1 (`A02`, `C02`, `C05`, `C06`, `C09`,
   `D01`-`D06`, `E01`, `E02`, `E04`, `E05`, `F01`-`F08`, `F10`, `F11`, `F12`,
   `F16`, `G01`-`G05`, `G07`, `G08`, `G10`-`G13`, `G22`, `H`, `M01`, `S`,
   `S30`, `X01`-`X03`, `X05`). *)
signature NAG =
sig
  (* ---- Mark 31.1 51-chapter completeness ledger ---- *)

  (* NAG Library manual release string (`"Mark 31.1"`). *)
  val markVersion : string

  (* Mechanical disposition of a NAG Mark 31.1 chapter in Rune. *)
  datatype chapter_status =
      InScopeMath      (* Active mathematical or statistical chapter implemented in Layer 1 and exposed via a NAG slice. *)
    | MappedExisting   (* Utility chapter mapped onto existing Rune libraries (`M01` and `X05`). *)
    | ExcludedPlatform (* Non-math platform, license, Fortran I/O, OpenMP, or hardware-flag chapter (`A00`, `P01`, `X04`, `X06`, `X07`). *)

  (* Ledger record accounting for one canonical NAG Mark 31.1 chapter. *)
  type chapter_info = {
    chapter : string,          (* Canonical NAG chapter code (for example `"A02"`, `"F07"`, `"H"`, `"S"`). *)
    title : string,            (* Official NAG Mark 31.1 chapter title. *)
    status : chapter_status,   (* Coverage status (`InScopeMath`, `MappedExisting`, or `ExcludedPlatform`). *)
    slice : string,            (* Owning `compat/nag/*` library slice path(s), or `""` when excluded. *)
    moduleName : string,       (* Public chapter facade module name(s), or `""` when excluded. *)
    nativeLibs : string list,  (* Backing Layer 1 Rune library names, or `[]` when excluded. *)
    note : string              (* Scope summary or exclusion rationale. *)
  }

  (* All 51 NAG Mark 31.1 FL chapters (50 CL chapters; `P01` is FL-only) in canonical order. *)
  val chapters : chapter_info list

  (* `chapterInfo code` looks up a Mark 31.1 chapter case-insensitively.

     Sub-chapter codes under Chapter `S` (`"S01"`-`"S22"` and `"S30"`) resolve
     to the canonical `"S"` chapter record. Returns `NONE` for unknown codes. *)
  val chapterInfo : string -> chapter_info option

  (* The 44 active mathematical and statistical chapters (`status = InScopeMath`). *)
  val inScopeChapters : chapter_info list

  (* The 2 utility chapters mapped to existing Rune libraries (`M01` and `X05`). *)
  val mappedExistingChapters : chapter_info list

  (* The 5 excluded platform/non-math chapters (`A00`, `P01`, `X04`, `X06`, `X07`). *)
  val excludedPlatformChapters : chapter_info list

  (* ---- Chapter sub-structures (all 10 slices, 48 modules) ---- *)

  (* Chapter `A02` complex arithmetic (`NagA02` in `compat/nag/base`). *)
  structure A02 : NAG_A02

  (* Chapter `C02` polynomial roots (`NagC02` in `compat/nag/core`). *)
  structure C02 : NAG_C02

  (* Chapter `C05` transcendental roots and nonlinear systems (`NagC05` in `compat/nag/core`). *)
  structure C05 : NAG_C05

  (* Chapter `C06` series acceleration and inverse Laplace (`NagC06Series` in `compat/nag/core`). *)
  structure C06Series : NAG_C06_SERIES

  (* Chapter `C06` FFT, DCT/DST, and Fast Gauss Transform (`NagC06` in `compat/nag/sparsefft`). *)
  structure C06 : NAG_C06

  (* Chapter `C09` 1D/2D/3D wavelet transforms (`NagC09` in `compat/nag/sparsefft`). *)
  structure C09 : NAG_C09

  (* Chapter `D01` 1D and multidimensional quadrature (`NagD01` in `compat/nag/core`). *)
  structure D01 : NAG_D01

  (* Chapter `D02` ODE IVP, DAE, BVP, and Sturm-Liouville (`NagD02` in `compat/nag/diffeq`). *)
  structure D02 : NAG_D02

  (* Chapter `D03` parabolic, hyperbolic, elliptic, and FEM PDEs (`NagD03` in `compat/nag/pde`). *)
  structure D03 : NAG_D03

  (* Chapter `D04` numerical differentiation (`NagD04` in `compat/nag/core`). *)
  structure D04 : NAG_D04

  (* Chapter `D05` Fredholm, Volterra, and Abel integral equations (`NagD05` in `compat/nag/diffeq`). *)
  structure D05 : NAG_D05

  (* Chapter `D06` 2D boundary discretization and quality meshing (`NagD06` in `compat/nag/pde`). *)
  structure D06 : NAG_D06

  (* Chapter `E01` 1D, gridded, and scattered interpolation (`NagE01` in `compat/nag/interp`). *)
  structure E01 : NAG_E01

  (* Chapter `E02` B-spline, Chebyshev, minimax, and rational fitting (`NagE02` in `compat/nag/interp`). *)
  structure E02 : NAG_E02

  (* Chapter `E04` NOMS handle-based and direct local optimization (`NagE04` in `compat/nag/opt`). *)
  structure E04 : NAG_E04

  (* Chapter `E05` global optimization (`NagE05` in `compat/nag/opt`). *)
  structure E05 : NAG_E05

  (* Chapter `F01` matrix operations, matrix functions, and Riccati (`NagF01` in `compat/nag/linalg`). *)
  structure F01 : NAG_F01

  (* Chapter `F02` dense eigenvalues, eigenvectors, and QEP/PEP (`NagF02` in `compat/nag/linalg`). *)
  structure F02 : NAG_F02

  (* Chapter `F03` general, SPD, and banded determinants (`NagF03` in `compat/nag/linalg`). *)
  structure F03 : NAG_F03

  (* Chapter `F04` simultaneous linear equations and Toeplitz (`NagF04` in `compat/nag/linalg`). *)
  structure F04 : NAG_F04

  (* Chapter `F05` matrix orthogonalization (`NagF05` in `compat/nag/linalg`). *)
  structure F05 : NAG_F05

  (* Chapter `F06` BLAS linear algebra support (`NagF06` in `compat/nag/linalg`). *)
  structure F06 : NAG_F06

  (* Chapter `F07` LAPACK linear equations (`NagF07` in `compat/nag/linalg`). *)
  structure F07 : NAG_F07

  (* Chapter `F08` LAPACK least squares and eigenvalues (`NagF08` in `compat/nag/linalg`). *)
  structure F08 : NAG_F08

  (* Chapter `F10` randomized numerical linear algebra (`NagF10` in `compat/nag/linalg`). *)
  structure F10 : NAG_F10

  (* Chapter `F11` large-scale sparse linear systems (`NagF11` in `compat/nag/sparsefft`). *)
  structure F11 : NAG_F11

  (* Chapter `F12` large-scale sparse eigenproblems and FEAST (`NagF12` in `compat/nag/sparsefft`). *)
  structure F12 : NAG_F12

  (* Chapter `F16` extended-precision BLAS, norms, and integer vectors (`NagF16` in `compat/nag/linalg`). *)
  structure F16 : NAG_F16

  (* Chapter `G01` descriptive statistics and probability distributions (`NagG01` in `compat/nag/stats`). *)
  structure G01 : NAG_G01

  (* Chapter `G02` correlation, nearest correlation, and regression (`NagG02` in `compat/nag/stats`). *)
  structure G02 : NAG_G02

  (* Chapter `G03` multivariate methods (`NagG03` in `compat/nag/stats`). *)
  structure G03 : NAG_G03

  (* Chapter `G04` analysis of variance and design of experiments (`NagG04` in `compat/nag/stats`). *)
  structure G04 : NAG_G04

  (* Chapter `G05` random number generators, QMC, and stochastic processes (`NagG05` in `compat/nag/stats`). *)
  structure G05 : NAG_G05

  (* Chapter `G07` univariate estimation and robust statistics (`NagG07` in `compat/nag/stats`). *)
  structure G07 : NAG_G07

  (* Chapter `G08` nonparametric hypothesis tests (`NagG08` in `compat/nag/stats`). *)
  structure G08 : NAG_G08

  (* Chapter `G10` statistical smoothing splines, KDE, and isotonic regression (`NagG10` in `compat/nag/stats`). *)
  structure G10 : NAG_G10

  (* Chapter `G11` contingency tables and log-linear/probit models (`NagG11` in `compat/nag/stats`). *)
  structure G11 : NAG_G11

  (* Chapter `G12` survival analysis and life tables (`NagG12` in `compat/nag/stats`). *)
  structure G12 : NAG_G12

  (* Chapter `G13` time series, state space, GARCH, and changepoints (`NagG13` in `compat/nag/stats`). *)
  structure G13 : NAG_G13

  (* Chapter `G22` linear model formula specification (`NagG22` in `compat/nag/stats`). *)
  structure G22 : NAG_G22

  (* Chapter `H` operations research: MILP, MINLP, transport, TSP, subsets (`NagH` in `compat/nag/opt`). *)
  structure H : NAG_H

  (* Chapter `M01` sorting, ranking, and searching (`NagM01` in `compat/nag/base`). *)
  structure M01 : NAG_M01

  (* Chapter `S` (`S01`-`S22`) approximations of special functions (`NagS` in `compat/nag/core`). *)
  structure S : NAG_S

  (* Chapter `S30` financial option pricing, Greeks, and implied volatility (`NagS30` in `compat/nag/finance`). *)
  structure S30 : NAG_S30

  (* Chapter `X01` mathematical constants (`NagX01` in `compat/nag/base`). *)
  structure X01 : NAG_X01

  (* Chapter `X02` IEEE-754 machine constants (`NagX02` in `compat/nag/base`). *)
  structure X02 : NAG_X02

  (* Chapter `X03` extended-precision inner products (`NagX03` in `compat/nag/base`). *)
  structure X03 : NAG_X03

  (* Chapter `X05` date and time utilities (`NagX05` in `compat/nag/base`). *)
  structure X05 : NAG_X05

  (* ---- Flagship aliases: base utilities (`compat/nag/base`) ---- *)

  (* Ratio of a circle's circumference to its diameter (`NagX01.x01aa`).

     Equivalents: NAG `x01aa` (`nag_pi`). *)
  val x01aa : real

  (* Ratio of a circle's circumference to its diameter (`x01aa`). *)
  val nag_pi : real

  (* Euler-Mascheroni constant `gamma` (`NagX01.x01ab`).

     Equivalents: NAG `x01ab` (`nag_euler`). *)
  val x01ab : real

  (* Euler-Mascheroni constant `gamma` (`x01ab`). *)
  val nag_euler : real

  (* Unit roundoff `2^-53` (`NagX02.x02aj`).

     Equivalents: NAG `x02aj` (`nag_machine_precision`). *)
  val x02aj : real

  (* Unit roundoff `2^-53` (`x02aj`). *)
  val nag_machine_precision : real

  (* `x03aa (x, y)` computes the compensated extended-precision real inner product (`NagX03.x03aa`).

     Equivalents: NAG `x03aa` (`nag_real_inner_prod`). *)
  val x03aa : RealVector.vector * RealVector.vector -> real

  (* `nag_real_inner_prod (x, y)` computes the compensated real inner product (`x03aa`). *)
  val nag_real_inner_prod : RealVector.vector * RealVector.vector -> real

  (* `a02aa z` computes the principal complex square root (`NagA02.a02aa`).

     Equivalents: NAG `a02aa` (`nag_complex_sqrt`). *)
  val a02aa : A02.complex -> A02.complex

  (* `nag_complex_sqrt z` computes the principal complex square root (`a02aa`). *)
  val nag_complex_sqrt : A02.complex -> A02.complex

  (* `a02ab z` computes the overflow-safe complex modulus `|z|` (`NagA02.a02ab`).

     Equivalents: NAG `a02ab` (`nag_complex_abs`). *)
  val a02ab : A02.complex -> real

  (* `nag_complex_abs z` computes the overflow-safe complex modulus `|z|` (`a02ab`). *)
  val nag_complex_abs : A02.complex -> real

  (* `m01ca ord v` returns a sorted copy of real vector `v` in order `ord` (`NagM01.m01ca`).

     Equivalents: NAG `m01ca` (`nag_real_sort`). *)
  val m01ca : M01.sort_order -> real vector -> real vector

  (* `nag_real_sort ord v` returns a sorted copy of real vector `v` (`m01ca`). *)
  val nag_real_sort : M01.sort_order -> real vector -> real vector

  (* `x05aa ()` returns the current UTC calendar date and time (`NagX05.x05aa`).

     Equivalents: NAG `x05aa` (`nag_date_time`). *)
  val x05aa : unit -> X05.date_time

  (* `nag_date_time ()` returns the current UTC calendar date and time (`x05aa`). *)
  val nag_date_time : unit -> X05.date_time

  (* ---- Flagship aliases: special functions, roots, series, diff & quadrature (`compat/nag/core`) ---- *)

  (* `c02af coeffs` computes all roots of a complex polynomial in descending-degree order (`NagC02.c02af`).

     Equivalents: NAG `c02af` (`nag_zeros_poly_complex`). *)
  val c02af : C02.complex vector -> C02.complex vector

  (* `nag_zeros_poly_complex coeffs` computes all roots of a complex polynomial (`c02af`). *)
  val nag_zeros_poly_complex : C02.complex vector -> C02.complex vector

  (* `c02ag coeffs` computes all complex roots of a real polynomial (`NagC02.c02ag`).

     Equivalents: NAG `c02ag` (`nag_zeros_poly_real`). *)
  val c02ag : RealVector.vector -> C02.complex vector

  (* `nag_zeros_poly_real coeffs` computes all complex roots of a real polynomial (`c02ag`). *)
  val nag_zeros_poly_real : RealVector.vector -> C02.complex vector

  (* `c05ay spec` locates a simple root of a continuous 1D function on `[a, b]` (`NagC05.c05ay`).

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`). *)
  val c05ay : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> C05.root_result

  (* `nag_zero_cont_func_bd_1 spec` locates a bracketed 1D root (`c05ay`). *)
  val nag_zero_cont_func_bd_1 : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> C05.root_result

  (* `c06ba terms` accelerates convergence of a real series via Levin's u-transform (`NagC06Series.c06ba`).

     Equivalents: NAG `c06ba` (`nag_sum_accelerate_levin`). *)
  val c06ba : RealVector.vector -> C06Series.accel_result

  (* `nag_sum_accelerate_levin terms` accelerates a real series (`c06ba`). *)
  val nag_sum_accelerate_levin : RealVector.vector -> C06Series.accel_result

  (* `d01aj opts (f, a, b)` evaluates a finite-interval 1D integral via adaptive QAGS (`NagD01.d01aj`).

     Equivalents: NAG `d01aj` (`nag_quad_1d_fin_gen`). *)
  val d01aj : D01.quad_opts -> (real -> real) * real * real -> D01.quad_result

  (* `nag_quad_1d_fin_gen opts (f, a, b)` evaluates a finite 1D integral (`d01aj`). *)
  val nag_quad_1d_fin_gen : D01.quad_opts -> (real -> real) * real * real -> D01.quad_result

  (* `d04aa spec` estimates derivatives of a smooth 1D function via Neville extrapolation (`NagD04.d04aa`).

     Equivalents: NAG `d04aa` (`nag_numdiff_1d_high_order`). *)
  val d04aa : {
    f : real -> real,
    x : real,
    maxOrder : int,
    step : real
  } -> D04.deriv_result

  (* `nag_numdiff_1d_high_order spec` estimates high-order 1D derivatives (`d04aa`). *)
  val nag_numdiff_1d_high_order : {
    f : real -> real,
    x : real,
    maxOrder : int,
    step : real
  } -> D04.deriv_result

  (* `s15ae x` computes the error function `erf(x)` (`NagS.s15ae`).

     Equivalents: NAG `s15ae` (`nag_specfun_erf`). *)
  val s15ae : real -> real

  (* `nag_specfun_erf x` computes the error function `erf(x)` (`s15ae`). *)
  val nag_specfun_erf : real -> real

  (* `s17ae x` computes the Bessel function of the first kind `J_0(x)` (`NagS.s17ae`).

     Equivalents: NAG `s17ae` (`nag_specfun_bessel_j0`). *)
  val s17ae : real -> real

  (* `nag_specfun_bessel_j0 x` computes `J_0(x)` (`s17ae`). *)
  val nag_specfun_bessel_j0 : real -> real

  (* ---- Flagship aliases: dense linear algebra & RNLA (`compat/nag/linalg`) ---- *)

  (* `f01ec a` computes the matrix exponential `exp(A)` of real square matrix `a` (`NagF01.f01ec`).

     Equivalents: NAG `f01ec` (`nag_real_mat_exp`). *)
  val f01ec : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_exp a` computes `exp(A)` (`f01ec`). *)
  val nag_real_mat_exp : Tensor.f64 -> Tensor.f64

  (* `f02fa {uplo} a` computes all eigenvalues and eigenvectors of real symmetric `a` (`NagF02.f02fa`).

     Equivalents: NAG `f02fa` (`nag_real_symm_all_eigenvalues`). *)
  val f02fa : {uplo : F02.uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `nag_real_symm_all_eigenvalues {uplo} a` computes symmetric eigendecomposition (`f02fa`). *)
  val nag_real_symm_all_eigenvalues : {uplo : F02.uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `f03ba a` computes overflow-safe `{sign, logabsdet}` of square matrix `a` (`NagF03.f03ba`).

     Equivalents: NAG `f03ba` (`nag_real_gen_slogdet`). *)
  val f03ba : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}

  (* `nag_real_gen_slogdet a` computes `{sign, logabsdet}` of `a` (`f03ba`). *)
  val nag_real_gen_slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}

  (* `f04ba (a, b)` solves linear system `A X = B` via partial-pivoted LU (`NagF04.f04ba`).

     Equivalents: NAG `f04ba` (`nag_real_lin_eqn`). *)
  val f04ba : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_real_lin_eqn (a, b)` solves `A X = B` (`f04ba`). *)
  val nag_real_lin_eqn : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f07ad a` computes the partial-pivoted LU factorization `P A = L U` (`NagF07.f07ad`).

     Equivalents: NAG `f07ad` (`nag_dgetrf`). *)
  val f07ad : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}

  (* `nag_dgetrf a` computes LU factorization `P A = L U` (`f07ad`). *)
  val nag_dgetrf : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}

  (* `f08fa {uplo} a` computes all eigenvalues and eigenvectors of symmetric/Hermitian `a` (`NagF08.f08fa`).

     Equivalents: NAG `f08fa` (`nag_dsyev`). *)
  val f08fa : {uplo : F08.uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `nag_dsyev {uplo} a` computes symmetric/Hermitian eigendecomposition (`f08fa`). *)
  val nag_dsyev : {uplo : F08.uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `f10ca opts a gen` computes a deterministic truncated randomized SVD of `a` (`NagF10.f10ca`).

     Equivalents: NAG `f10ca` (`nag_rand_svd`). *)
  val f10ca : {rank : int, oversample : int, powerIter : int, sketch : F10.sketch_kind} ->
              Tensor.f64 -> Random.gen ->
              {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen

  (* `nag_rand_svd opts a gen` computes truncated randomized SVD (`f10ca`). *)
  val nag_rand_svd : {rank : int, oversample : int, powerIter : int, sketch : F10.sketch_kind} ->
                     Tensor.f64 -> Random.gen ->
                     {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen

  (* `f16ea {prec} (x, y)` computes extended-precision real dot product (`NagF16.f16ea`).

     Equivalents: NAG `f16ea` (`nag_ddot_ex`). *)
  val f16ea : {prec : F16.acc_prec} -> Tensor.f64 * Tensor.f64 -> real

  (* `nag_ddot_ex {prec} (x, y)` computes extended-precision real dot product (`f16ea`). *)
  val nag_ddot_ex : {prec : F16.acc_prec} -> Tensor.f64 * Tensor.f64 -> real

  (* ---- Flagship aliases: sparse linear algebra, FFT & wavelets (`compat/nag/sparsefft`) ---- *)

  (* `c06pa x` computes the 1D real-to-Hermitian forward FFT (`NagC06.c06pa`).

     Equivalents: NAG `c06pa` (`nag_fft_real_1d`). *)
  val c06pa : Tensor.f64 -> Tensor.c128

  (* `nag_fft_real_1d x` computes the 1D real-to-Hermitian forward FFT (`c06pa`). *)
  val nag_fft_real_1d : Tensor.f64 -> Tensor.c128

  (* `c06pc {forward} x` computes the 1D complex-to-complex FFT or inverse FFT (`NagC06.c06pc`).

     Equivalents: NAG `c06pc` (`nag_fft_complex_1d`). *)
  val c06pc : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `nag_fft_complex_1d {forward} x` computes the 1D complex FFT (`c06pc`). *)
  val nag_fft_complex_1d : {forward : bool} -> Tensor.c128 -> Tensor.c128

  (* `c09ca opts x` computes a single-level 1D discrete wavelet transform (`NagC09.c09ca`).

     Equivalents: NAG `c09ca` (`nag_dwt_1d`). *)
  val c09ca : {wavelet : C09.family, mode : C09.border_mode, limits : FftError.limits} ->
              Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}

  (* `nag_dwt_1d opts x` computes a single-level 1D DWT (`c09ca`). *)
  val nag_dwt_1d : {wavelet : C09.family, mode : C09.border_mode, limits : FftError.limits} ->
                   Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}

  (* `f11ja opts a` computes sparse Cholesky factorization of SPD/HPD matrix `a` (`NagF11.f11ja`).

     Equivalents: NAG `f11ja` (`nag_sparse_chol_factor`). *)
  val f11ja : F11.chol_options -> 'a SparseMat.t -> 'a F11.chol_factor

  (* `nag_sparse_chol_factor opts a` computes sparse Cholesky factorization (`f11ja`). *)
  val nag_sparse_chol_factor : F11.chol_options -> 'a SparseMat.t -> 'a F11.chol_factor

  (* `f11md opts a` computes sparse LU factorization of general matrix `a` (`NagF11.f11md`).

     Equivalents: NAG `f11md` (`nag_sparse_lu_factor`). *)
  val f11md : F11.lu_options -> 'a SparseMat.t -> 'a F11.lu_factor

  (* `nag_sparse_lu_factor opts a` computes sparse LU factorization (`f11md`). *)
  val nag_sparse_lu_factor : F11.lu_options -> 'a SparseMat.t -> 'a F11.lu_factor

  (* Default FEAST contour-integration subspace eigensolver options (`NagF12.f12ja`).

     Equivalents: NAG `f12ja` (`nag_feast_default_opts`). *)
  val f12ja : F12.feast_options

  (* Default FEAST eigensolver options (`f12ja`). *)
  val nag_feast_default_opts : F12.feast_options

  (* `f12jb opts spec` finds all Hermitian eigenvalues in `[emin, emax]` via FEAST (`NagF12.f12jb`).

     Equivalents: NAG `f12jb` (`nag_feast_hermitian`). *)
  val f12jb : F12.feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a F12.feast_hermitian_result

  (* `nag_feast_hermitian opts spec` finds interior Hermitian eigenpairs via FEAST (`f12jb`). *)
  val nag_feast_hermitian : F12.feast_options -> {a : 'a SparseMat.t, emin : real, emax : real} -> 'a F12.feast_hermitian_result

  (* ---- Flagship aliases: interpolation & curve/surface fitting (`compat/nag/interp`) ---- *)

  (* `e01be (x, f)` builds a monotonicity-preserving piecewise cubic Hermite interpolant (`NagE01.e01be`).

     Equivalents: NAG `e01be` (`nag_1d_monotonic_interpolant`). *)
  val e01be : RealVector.vector * RealVector.vector -> Spline.t

  (* `nag_1d_monotonic_interpolant (x, f)` builds a monotonic PCHIP interpolant (`e01be`). *)
  val nag_1d_monotonic_interpolant : RealVector.vector * RealVector.vector -> Spline.t

  (* `e01bf (s, px)` evaluates a monotonic cubic Hermite interpolant at points `px` (`NagE01.e01bf`).

     Equivalents: NAG `e01bf` (`nag_1d_monotonic_eval`). *)
  val e01bf : Spline.t * RealVector.vector -> RealVector.vector

  (* `nag_1d_monotonic_eval (s, px)` evaluates a monotonic interpolant (`e01bf`). *)
  val nag_1d_monotonic_eval : Spline.t * RealVector.vector -> RealVector.vector

  (* `e02ba spec` fits a weighted least-squares B-spline curve with given interior knots (`NagE02.e02ba`).

     Equivalents: NAG `e02ba` (`nag_1d_spline_fit_knots`). *)
  val e02ba : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int
  } -> BSplineFit.curve

  (* `nag_1d_spline_fit_knots spec` fits a weighted least-squares B-spline curve (`e02ba`). *)
  val nag_1d_spline_fit_knots : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int
  } -> BSplineFit.curve

  (* `e02ad spec` computes weighted least-squares 1D Chebyshev series fits (`NagE02.e02ad`).

     Equivalents: NAG `e02ad` (`nag_1d_cheb_fit`). *)
  val e02ad : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result

  (* `nag_1d_cheb_fit spec` computes a 1D Chebyshev series fit (`e02ad`). *)
  val nag_1d_cheb_fit : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result

  (* ---- Flagship aliases: ODEs, DAEs, BVPs & integral equations (`compat/nag/diffeq`) ---- *)

  (* `d02cj spec` integrates a non-stiff ODE IVP via Adams-Bashforth-Moulton (`NagD02.d02cj`).

     Equivalents: NAG `d02cj` (`nag_ode_ivp_adams_roots`). *)
  val d02cj : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `nag_ode_ivp_adams_roots spec` integrates an ODE IVP with Adams method (`d02cj`). *)
  val nag_ode_ivp_adams_roots : {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    tol : real,
    event : (real * RealVector.vector -> real) option
  } -> Ivp.solution

  (* `d05aa spec` solves a smooth linear Fredholm integral equation of the second kind (`NagD05.d05aa`).

     Equivalents: NAG `d05aa` (`nag_inteq_fredholm2_smooth`). *)
  val d05aa : {
    kernel : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* `nag_inteq_fredholm2_smooth spec` solves a Fredholm 2nd-kind equation (`d05aa`). *)
  val nag_inteq_fredholm2_smooth : {
    kernel : real * real -> real,
    g : real -> real,
    lambda : real,
    a : real,
    b : real,
    nodes : int,
    tol : real
  } -> IntEq.solution

  (* ---- Flagship aliases: PDEs & 2D mesh generation (`compat/nag/pde`) ---- *)

  (* `d03pc opts spec` solves a 1D parabolic PDE system via Method of Lines FD (`NagD03.d03pc`).

     Equivalents: NAG `d03pc` (`nag_pde_1d_parab_fd`). *)
  val d03pc : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `nag_pde_1d_parab_fd opts spec` solves a 1D parabolic PDE via MOL FD (`d03pc`). *)
  val nag_pde_1d_parab_fd : Pde1dMol.fd_options -> {
    pde : Pde1dMol.flux_pde,
    xs : RealVector.vector,
    t0 : real,
    t1 : real,
    u0 : real -> RealVector.vector
  } -> Pde1dMol.solution

  (* `d06aa pslg` builds a 2D constrained Delaunay triangulation of a PSLG (`NagD06.d06aa`).

     Equivalents: NAG `d06aa` (`nag_mesh2d_inc`). *)
  val d06aa : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* `nag_mesh2d_inc pslg` builds a 2D incremental CDT mesh (`d06aa`). *)
  val nag_mesh2d_inc : Geom2dFemMesh.pslg -> Geom2dFemMesh.fem_mesh

  (* ---- Flagship aliases: local/global optimization & OR (`compat/nag/opt`) ---- *)

  (* `e04ra nvar` initializes an immutable NOMS optimization handle with `nvar` variables (`NagE04.e04ra`).

     Equivalents: NAG `e04ra` (`nag_opt_handle_init`). *)
  val e04ra : int -> E04.noms_handle

  (* `nag_opt_handle_init nvar` initializes a NOMS handle (`e04ra`). *)
  val nag_opt_handle_init : int -> E04.noms_handle

  (* `e04mt h` solves an LP model in NOMS handle `h` via Mehrotra interior-point method (`NagE04.e04mt`).

     Equivalents: NAG `e04mt` (`nag_opt_handle_solve_lp_ipm`). *)
  val e04mt : E04.noms_handle -> OptModel.solution

  (* `nag_opt_handle_solve_lp_ipm h` solves a NOMS LP via IPM (`e04mt`). *)
  val nag_opt_handle_solve_lp_ipm : E04.noms_handle -> OptModel.solution

  (* `e05jb opts prob` performs box-constrained global optimization via MCS (`NagE05.e05jb`).

     Equivalents: NAG `e05jb` (`nag_glopt_bnd_mcs_solve`). *)
  val e05jb : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_bnd_mcs_solve opts prob` runs multilevel coordinate search (`e05jb`). *)
  val nag_glopt_bnd_mcs_solve : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `h02bk opts prob` solves a sparse Mixed-Integer Linear Program via branch-and-cut (`NagH.h02bk`).

     Equivalents: NAG `h02bk` (`nag_mip_ilp_sparse`). *)
  val h02bk : OptMilp.options -> OptMilp.problem -> OptMilp.solution

  (* `nag_mip_ilp_sparse opts prob` solves a sparse MILP (`h02bk`). *)
  val nag_mip_ilp_sparse : OptMilp.options -> OptMilp.problem -> OptMilp.solution

  (* ---- Flagship aliases: statistics, simulation & formulas (`compat/nag/stats`) ---- *)

  (* `g01aa x` computes one-variable summary statistics of sample `x` (`NagG01.g01aa`).

     Equivalents: NAG `g01aa` (`nag_summary_stats_1var`). *)
  val g01aa : real vector -> Stats.summary

  (* `nag_summary_stats_1var x` computes 1-variable summary statistics (`g01aa`). *)
  val nag_summary_stats_1var : real vector -> Stats.summary

  (* `g01ea x` computes the lower-tail standard Normal CDF `Phi(x)` (`NagG01.g01ea`).

     Equivalents: NAG `g01ea` (`nag_prob_normal`). *)
  val g01ea : real -> real

  (* `nag_prob_normal x` computes the standard Normal CDF `Phi(x)` (`g01ea`). *)
  val nag_prob_normal : real -> real

  (* `g02aa args` computes the nearest correlation matrix in Frobenius norm (`NagG02.g02aa`).

     Equivalents: NAG `g02aa` (`nag_correg_corrmat_nearest`). *)
  val g02aa : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `nag_correg_corrmat_nearest args` computes the nearest correlation matrix (`g02aa`). *)
  val nag_correg_corrmat_nearest : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `g03aa args` performs principal component analysis on data matrix `data` (`NagG03.g03aa`).

     Equivalents: NAG `g03aa` (`nag_mv_prin_comp`). *)
  val g03aa : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result

  (* `nag_mv_prin_comp args` performs principal component analysis (`g03aa`). *)
  val nag_mv_prin_comp : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result

  (* `g05kf (engine, seed)` initializes a repeatable immutable PRNG state (`NagG05.g05kf`).

     Equivalents: NAG `g05kf` (`nag_rand_init_repeat`). *)
  val g05kf : RandomEngine.engine * Word64.word -> G05.rng_state

  (* `nag_rand_init_repeat (engine, seed)` initializes a repeatable PRNG state (`g05kf`). *)
  val nag_rand_init_repeat : RandomEngine.engine * Word64.word -> G05.rng_state

  (* `g13na opts x` detects exact optimal multiple changepoints via PELT (`NagG13.g13na`).

     Equivalents: NAG `g13na` (`nag_tsa_cp_pelt`). *)
  val g13na : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int
  } -> RealVector.vector -> Changepoint.changepoint_result

  (* `nag_tsa_cp_pelt opts x` detects multiple changepoints via PELT (`g13na`). *)
  val nag_tsa_cp_pelt : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int
  } -> RealVector.vector -> Changepoint.changepoint_result

  (* `g22ya args` initializes an immutable Wilkinson linear-model formula handle (`NagG22.g22ya`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_init`). *)
  val g22ya : {
    limits : StatsLimits.t,
    vars : StatsFormula.var_spec vector,
    formula : string
  } -> G22.formula_handle

  (* `nag_lm_formula_init args` initializes a Wilkinson formula handle (`g22ya`). *)
  val nag_lm_formula_init : {
    limits : StatsLimits.t,
    vars : StatsFormula.var_spec vector,
    formula : string
  } -> G22.formula_handle

  (* ---- Flagship aliases: financial option pricing (`compat/nag/finance`) ---- *)

  (* `s30aa spec` computes the Black-Scholes-Merton European option price (`NagS30.s30aa`).

     Equivalents: NAG `s30aa` (`nag_opt_bsm_price`). *)
  val s30aa : {
    kind : S30.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `nag_opt_bsm_price spec` computes the BSM European option price (`s30aa`). *)
  val nag_opt_bsm_price : {
    kind : S30.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> real

  (* `s30ab spec` computes the BSM European option price and analytical Greeks (`NagS30.s30ab`).

     Equivalents: NAG `s30ab` (`nag_opt_bsm_greeks`). *)
  val s30ab : {
    kind : S30.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> S30.greeks

  (* `nag_opt_bsm_greeks spec` computes BSM price and analytical Greeks (`s30ab`). *)
  val nag_opt_bsm_greeks : {
    kind : S30.call_put,
    spot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real
  } -> S30.greeks
end
