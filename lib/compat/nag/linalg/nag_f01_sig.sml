(* NAG Mark 31.1 Chapter `F01` matrix operations, matrix functions, Frechet
   derivatives, Riccati equations, and storage conversions compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F01` (`f01ec`, `f01fc`, `f01ej`, `f01fj`,
   `f01en`, `f01fn`, `f01em`, `f01el`, `f01ek`, `f01eh`, `f01eq`, `f01fq`,
   `f01ef`, `f01ff`, `f01gb`, `f01hb`, `f01jd`, `f01kd`, `f01jf`, `f01kf`,
   `f01ga`, `f01jc`, `f01je`); `Lapack`. *)
signature NAG_F01 =
sig
  (* Triangle selector (`Lapack.uplo`). *)
  type uplo = Lapack.uplo

  (* Matrix transpose selector (`Blas.trans`). *)
  type trans = Blas.trans

  (* Side selector (`Blas.side`). *)
  type side = Blas.side

  (* Packed/banded/RFP symmetry interpretation (`Lapack.pack_kind`). *)
  type pack_kind = Lapack.pack_kind

  (* General banded matrix descriptor (`Blas.banded`). *)
  type 'a banded = 'a Blas.banded

  (* Packed triangular/symmetric/Hermitian descriptor (`Blas.packed`). *)
  type 'a packed = 'a Blas.packed

  (* Rectangular Full Packed descriptor (`Lapack.rfp`). *)
  type 'a rfp = 'a Lapack.rfp

  (* ---- Matrix functions ---- *)

  (* `f01ec a` computes the real matrix exponential `expm(A)`.

     Equivalents: NAG `f01ec` (`nag_real_mat_exp`); `Lapack.expm`. *)
  val f01ec : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_exp a` computes the real matrix exponential (`f01ec`). *)
  val nag_real_mat_exp : Tensor.f64 -> Tensor.f64

  (* `f01fc a` computes the complex matrix exponential `expm(A)`.

     Equivalents: NAG `f01fc` (`nag_complex_mat_exp`); `Lapack.expm`. *)
  val f01fc : Tensor.c128 -> Tensor.c128

  (* `nag_complex_mat_exp a` computes the complex matrix exponential (`f01fc`). *)
  val nag_complex_mat_exp : Tensor.c128 -> Tensor.c128

  (* `f01ej a` computes the principal matrix logarithm of real matrix `a`.

     Equivalents: NAG `f01ej` (`nag_real_mat_log`); `Lapack.logmReal`. *)
  val f01ej : Tensor.f64 -> Tensor.c128

  (* `nag_real_mat_log a` computes the principal matrix logarithm of real `a` (`f01ej`). *)
  val nag_real_mat_log : Tensor.f64 -> Tensor.c128

  (* `f01fj a` computes the principal matrix logarithm of complex matrix `a`.

     Equivalents: NAG `f01fj` (`nag_complex_mat_log`); `Lapack.logm`. *)
  val f01fj : Tensor.c128 -> Tensor.c128

  (* `nag_complex_mat_log a` computes the principal complex matrix logarithm (`f01fj`). *)
  val nag_complex_mat_log : Tensor.c128 -> Tensor.c128

  (* `f01en a` computes the principal matrix square root of real matrix `a`.

     Equivalents: NAG `f01en` (`nag_real_mat_sqrt`); `Lapack.sqrtmReal`. *)
  val f01en : Tensor.f64 -> Tensor.c128

  (* `nag_real_mat_sqrt a` computes the principal matrix square root of real `a` (`f01en`). *)
  val nag_real_mat_sqrt : Tensor.f64 -> Tensor.c128

  (* `f01fn a` computes the principal matrix square root of complex matrix `a`.

     Equivalents: NAG `f01fn` (`nag_complex_mat_sqrt`); `Lapack.sqrtm`. *)
  val f01fn : Tensor.c128 -> Tensor.c128

  (* `nag_complex_mat_sqrt a` computes the principal complex matrix square root (`f01fn`). *)
  val nag_complex_mat_sqrt : Tensor.c128 -> Tensor.c128

  (* `f01em a` computes the real matrix sine `sin(A)`.

     Equivalents: NAG `f01em` (`nag_real_mat_sin`); `Lapack.sinm`. *)
  val f01em : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_sin a` computes the real matrix sine (`f01em`). *)
  val nag_real_mat_sin : Tensor.f64 -> Tensor.f64

  (* `f01el a` computes the real matrix cosine `cos(A)`.

     Equivalents: NAG `f01el` (`nag_real_mat_cos`); `Lapack.cosm`. *)
  val f01el : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_cos a` computes the real matrix cosine (`f01el`). *)
  val nag_real_mat_cos : Tensor.f64 -> Tensor.f64

  (* `f01ek a` computes the real hyperbolic matrix sine `sinh(A)`.

     Equivalents: NAG `f01ek` (`nag_real_mat_sinh`); `Lapack.sinhm`. *)
  val f01ek : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_sinh a` computes the real hyperbolic matrix sine (`f01ek`). *)
  val nag_real_mat_sinh : Tensor.f64 -> Tensor.f64

  (* `f01eh a` computes the real hyperbolic matrix cosine `cosh(A)`.

     Equivalents: NAG `f01eh` (`nag_real_mat_cosh`); `Lapack.coshm`. *)
  val f01eh : Tensor.f64 -> Tensor.f64

  (* `nag_real_mat_cosh a` computes the real hyperbolic matrix cosine (`f01eh`). *)
  val nag_real_mat_cosh : Tensor.f64 -> Tensor.f64

  (* `f01eq (a, p)` computes the principal real matrix power `A^p` of real matrix `a`.

     Equivalents: NAG `f01eq` (`nag_real_mat_pow`); `Lapack.matrixRealPowerReal`. *)
  val f01eq : Tensor.f64 * real -> Tensor.c128

  (* `nag_real_mat_pow (a, p)` computes the real matrix power `A^p` (`f01eq`). *)
  val nag_real_mat_pow : Tensor.f64 * real -> Tensor.c128

  (* `f01fq (a, p)` computes the principal real matrix power `A^p` of complex matrix `a`.

     Equivalents: NAG `f01fq` (`nag_complex_mat_pow`); `Lapack.matrixRealPower`. *)
  val f01fq : Tensor.c128 * real -> Tensor.c128

  (* `nag_complex_mat_pow (a, p)` computes the complex matrix power `A^p` (`f01fq`). *)
  val nag_complex_mat_pow : Tensor.c128 * real -> Tensor.c128

  (* `f01ef spec a` evaluates general analytic matrix function `f(A)` on real `a` via Schur-Parlett.

     Equivalents: NAG `f01ef` (`nag_real_mat_fun`); `Lapack.funmReal`. *)
  val f01ef : {f : TensorDtype.complex128 -> TensorDtype.complex128,
               deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128

  (* `nag_real_mat_fun spec a` evaluates general matrix function `f(A)` on real `a` (`f01ef`). *)
  val nag_real_mat_fun : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                          deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128

  (* `f01ff spec a` evaluates general analytic matrix function `f(A)` on complex `a` via Schur-Parlett.

     Equivalents: NAG `f01ff` (`nag_complex_mat_fun`); `Lapack.funm`. *)
  val f01ff : {f : TensorDtype.complex128 -> TensorDtype.complex128,
               deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128

  (* `nag_complex_mat_fun spec a` evaluates general matrix function `f(A)` on complex `a` (`f01ff`). *)
  val nag_complex_mat_fun : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                             deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128

  (* ---- Frechet derivatives & condition numbers ---- *)

  (* `f01gb (a, e)` computes real `expm(A)` and its Frechet derivative `L_exp(A, E)`.

     Equivalents: NAG `f01gb` (`nag_real_mat_exp_frechet`); `Lapack.expmFrechet`. *)
  val f01gb : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}

  (* `nag_real_mat_exp_frechet (a, e)` computes real `expm` and Frechet derivative (`f01gb`). *)
  val nag_real_mat_exp_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}

  (* `f01hb (a, e)` computes complex `expm(A)` and its Frechet derivative `L_exp(A, E)`.

     Equivalents: NAG `f01hb` (`nag_complex_mat_exp_frechet`); `Lapack.expmFrechetComplex`. *)
  val f01hb : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `nag_complex_mat_exp_frechet (a, e)` computes complex `expm` and Frechet derivative (`f01hb`). *)
  val nag_complex_mat_exp_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `f01jd (a, e)` computes real `logm(A)` and its Frechet derivative `L_log(A, E)`.

     Equivalents: NAG `f01jd` (`nag_real_mat_log_frechet`); `Lapack.logmFrechetReal`. *)
  val f01jd : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `nag_real_mat_log_frechet (a, e)` computes real `logm` and Frechet derivative (`f01jd`). *)
  val nag_real_mat_log_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `f01kd (a, e)` computes complex `logm(A)` and its Frechet derivative `L_log(A, E)`.

     Equivalents: NAG `f01kd` (`nag_complex_mat_log_frechet`); `Lapack.logmFrechet`. *)
  val f01kd : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `nag_complex_mat_log_frechet (a, e)` computes complex `logm` and Frechet derivative (`f01kd`). *)
  val nag_complex_mat_log_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `f01jf (a, e)` computes real `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`.

     Equivalents: NAG `f01jf` (`nag_real_mat_sqrt_frechet`); `Lapack.sqrtmFrechetReal`. *)
  val f01jf : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `nag_real_mat_sqrt_frechet (a, e)` computes real `sqrtm` and Frechet derivative (`f01jf`). *)
  val nag_real_mat_sqrt_frechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `f01kf (a, e)` computes complex `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`.

     Equivalents: NAG `f01kf` (`nag_complex_mat_sqrt_frechet`); `Lapack.sqrtmFrechet`. *)
  val f01kf : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `nag_complex_mat_sqrt_frechet (a, e)` computes complex `sqrtm` and Frechet derivative (`f01kf`). *)
  val nag_complex_mat_sqrt_frechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `f01ga a` estimates the 1-norm condition number of `expm(A)`.

     Equivalents: NAG `f01ga` (`nag_real_mat_exp_cond`); `Lapack.expmCond`. *)
  val f01ga : Tensor.f64 -> real

  (* `nag_real_mat_exp_cond a` estimates the 1-norm condition number of `expm(A)` (`f01ga`). *)
  val nag_real_mat_exp_cond : Tensor.f64 -> real

  (* `f01jc a` estimates the 1-norm condition number of `logm(A)`.

     Equivalents: NAG `f01jc` (`nag_complex_mat_log_cond`); `Lapack.logmCond`. *)
  val f01jc : Tensor.c128 -> real

  (* `nag_complex_mat_log_cond a` estimates the 1-norm condition number of `logm(A)` (`f01jc`). *)
  val nag_complex_mat_log_cond : Tensor.c128 -> real

  (* `f01je a` estimates the 1-norm condition number of `sqrtm(A)`.

     Equivalents: NAG `f01je` (`nag_complex_mat_sqrt_cond`); `Lapack.sqrtmCond`. *)
  val f01je : Tensor.c128 -> real

  (* `nag_complex_mat_sqrt_cond a` estimates the 1-norm condition number of `sqrtm(A)` (`f01je`). *)
  val nag_complex_mat_sqrt_cond : Tensor.c128 -> real

  (* ---- Polar, Sylvester, Lyapunov & Riccati equations ---- *)

  (* `f01fa {side} a` computes the polar decomposition of `a`.

     Equivalents: `Lapack.polar`. *)
  val f01fa : {side : side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}

  (* `nag_polar {side} a` computes the polar decomposition of `a` (`f01fa`). *)
  val nag_polar : {side : side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}

  (* `f01fb (a, b, c)` solves Sylvester equation `A X + X B = C`.

     Equivalents: `Lapack.sylvester`. *)
  val f01fb : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_sylvester (a, b, c)` solves Sylvester equation `A X + X B = C` (`f01fb`). *)
  val nag_sylvester : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f01ag (a, q)` solves continuous Lyapunov equation `A X + X A^H = Q`.

     Equivalents: `Lapack.lyapunovContinuous`. *)
  val f01ag : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_lyapunov_continuous (a, q)` solves continuous Lyapunov equation (`f01ag`). *)
  val nag_lyapunov_continuous : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f01ah (a, q)` solves discrete Lyapunov equation `A X A^H - X + Q = 0`.

     Equivalents: `Lapack.lyapunovDiscrete`. *)
  val f01ah : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_lyapunov_discrete (a, q)` solves discrete Lyapunov equation (`f01ah`). *)
  val nag_lyapunov_discrete : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f01ab args` solves the continuous-time algebraic Riccati equation (CARE).

     Equivalents: `Lapack.care`. *)
  val f01ab : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64

  (* `nag_care args` solves the continuous-time algebraic Riccati equation (`f01ab`). *)
  val nag_care : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64

  (* `f01ac args` solves the discrete-time algebraic Riccati equation (DARE).

     Equivalents: `Lapack.dare`. *)
  val f01ac : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64

  (* `nag_dare args` solves the discrete-time algebraic Riccati equation (`f01ac`). *)
  val nag_dare : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64

  (* ---- Storage format conversions ---- *)

  (* `f01za {uplo} a` packs triangle `uplo` of `a` into 1-D packed storage.

     Equivalents: `Lapack.fullToPacked`. *)
  val f01za : {uplo : uplo} -> 'a Tensor.t -> 'a packed

  (* `nag_full_to_packed {uplo} a` packs triangle `uplo` of `a` (`f01za`). *)
  val nag_full_to_packed : {uplo : uplo} -> 'a Tensor.t -> 'a packed

  (* `f01zb {kind} ap` expands packed matrix `ap` into full square storage.

     Equivalents: `Lapack.packedToFull`. *)
  val f01zb : {kind : pack_kind} -> 'a packed -> 'a Tensor.t

  (* `nag_packed_to_full {kind} ap` expands packed matrix `ap` (`f01zb`). *)
  val nag_packed_to_full : {kind : pack_kind} -> 'a packed -> 'a Tensor.t

  (* `f01zc {kl, ku} a` extracts general banded matrix from full 2-D `a`.

     Equivalents: `Lapack.fullToBanded`. *)
  val f01zc : {kl : int, ku : int} -> 'a Tensor.t -> 'a banded

  (* `nag_full_to_banded {kl, ku} a` extracts banded matrix (`f01zc`). *)
  val nag_full_to_banded : {kl : int, ku : int} -> 'a Tensor.t -> 'a banded

  (* `f01zd ab` expands general banded matrix `ab` into full 2-D storage.

     Equivalents: `Lapack.bandedToFull`. *)
  val f01zd : 'a banded -> 'a Tensor.t

  (* `nag_banded_to_full ab` expands banded matrix `ab` (`f01zd`). *)
  val nag_banded_to_full : 'a banded -> 'a Tensor.t

  (* `f01ze {transr, uplo} a` converts triangle `uplo` of `a` into RFP format.

     Equivalents: `Lapack.fullToRfp`. *)
  val f01ze : {transr : trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp

  (* `nag_full_to_rfp {transr, uplo} a` converts `a` into RFP format (`f01ze`). *)
  val nag_full_to_rfp : {transr : trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp

  (* `f01zf {kind} rf` expands RFP matrix `rf` into full square storage.

     Equivalents: `Lapack.rfpToFull`. *)
  val f01zf : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t

  (* `nag_rfp_to_full {kind} rf` expands RFP matrix `rf` (`f01zf`). *)
  val nag_rfp_to_full : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t
end
