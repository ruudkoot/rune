(* NAG Mark 31.1 Chapter `F07` LAPACK linear equations compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F07` (`f07aa`-`f07te`, banded `f07hd`/`f07he`,
   packed `f07gd`-`f07qe`, equilibration `f07aq`/`f07fq`, condition `f07ag`/
   `f07fg`, expert `f07ab`/`f07fb`/`f07mb`, Cholesky rank-1 updates); `Lapack`. *)
signature NAG_F07 =
sig
  (* Triangle selector (`Lapack.uplo`). *)
  type uplo = Lapack.uplo

  (* Matrix norm selector (`Lapack.matrix_norm`). *)
  type matrix_norm = Lapack.matrix_norm

  (* Symmetric/Hermitian banded matrix (`Blas.sym_banded`). *)
  type 'a sym_banded = 'a Blas.sym_banded

  (* Packed triangular/symmetric/Hermitian matrix (`Blas.packed`). *)
  type 'a packed = 'a Blas.packed

  (* Packed Bunch-Kaufman factorization (`Lapack.packed_ldlt`). *)
  type 'a packed_ldlt = 'a Lapack.packed_ldlt

  (* Expert solver result (`Lapack.expert_solve_result`). *)
  type 'a expert_solve_result = 'a Lapack.expert_solve_result

  (* `f07ad a` computes partial-pivoted LU factorization `A[..., p, :] = L @ U`.

     Equivalents: NAG `f07ad` (`nag_dgetrf`); `Lapack.lu`. *)
  val f07ad : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}

  (* `nag_dgetrf a` computes LU factorization (`f07ad`). *)
  val nag_dgetrf : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}

  (* `f07aa (a, b)` solves linear system `A X = B`.

     Equivalents: NAG `f07aa` (`nag_dgesv`); `Lapack.solve`. *)
  val f07aa : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dgesv (a, b)` solves `A X = B` (`f07aa`). *)
  val nag_dgesv : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f07ab {equilibrate} (a, b)` solves `A X = B` via expert driver with iterative refinement.

     Equivalents: NAG `f07ab` (`nag_dgesvx`); `Lapack.gesvx`. *)
  val f07ab : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_dgesvx {equilibrate} (a, b)` solves `A X = B` via `gesvx` (`f07ab`). *)
  val nag_dgesvx : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f07ag {norm} a` estimates reciprocal 1-norm or inf-norm condition number.

     Equivalents: NAG `f07ag` (`nag_dgecon`); `Lapack.gecon`. *)
  val f07ag : {norm : matrix_norm} -> 'a Tensor.t -> real

  (* `nag_dgecon {norm} a` estimates reciprocal condition number (`f07ag`). *)
  val nag_dgecon : {norm : matrix_norm} -> 'a Tensor.t -> real

  (* `f07aq a` computes row and column equilibration scale factors.

     Equivalents: NAG `f07aq` (`nag_dgeequ`); `Lapack.geequ`. *)
  val f07aq : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}

  (* `nag_dgeequ a` computes row and column equilibration factors (`f07aq`). *)
  val nag_dgeequ : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}

  (* `f07fd {uplo} a` computes the dense Cholesky factor of SPD/HPD `a`.

     Equivalents: NAG `f07fd` (`nag_dpotrf`); `Lapack.cholesky`. *)
  val f07fd : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `nag_dpotrf {uplo} a` computes dense Cholesky factor (`f07fd`). *)
  val nag_dpotrf : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `f07fe {uplo} (fac, b)` solves `A X = B` given dense Cholesky factor `fac`.

     Equivalents: NAG `f07fe` (`nag_dpotrs`); `Lapack.choleskySolve`. *)
  val f07fe : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dpotrs {uplo} (fac, b)` solves given Cholesky factor (`f07fe`). *)
  val nag_dpotrs : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f07fj {uplo} fac` computes `A^-1` given dense Cholesky factor `fac`.

     Equivalents: NAG `f07fj` (`nag_dpotri`); `Lapack.choleskyInv`. *)
  val f07fj : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `nag_dpotri {uplo} fac` computes `A^-1` from Cholesky factor (`f07fj`). *)
  val nag_dpotri : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `f07fb {uplo, equilibrate} (a, b)` solves SPD/HPD `A X = B` via expert Cholesky driver.

     Equivalents: NAG `f07fb` (`nag_dposvx`); `Lapack.posvx`. *)
  val f07fb : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_dposvx opts (a, b)` solves SPD/HPD `A X = B` via `posvx` (`f07fb`). *)
  val nag_dposvx : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f07fg {uplo} a` estimates reciprocal 1-norm condition number of SPD/HPD `a`.

     Equivalents: NAG `f07fg` (`nag_dpocon`); `Lapack.pocon`. *)
  val f07fg : {uplo : uplo} -> 'a Tensor.t -> real

  (* `nag_dpocon {uplo} a` estimates SPD reciprocal condition number (`f07fg`). *)
  val nag_dpocon : {uplo : uplo} -> 'a Tensor.t -> real

  (* `f07fq a` computes diagonal equilibration scale factors for SPD/HPD `a`.

     Equivalents: NAG `f07fq` (`nag_dpoequ`); `Lapack.poequ`. *)
  val f07fq : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}

  (* `nag_dpoequ a` computes SPD diagonal equilibration factors (`f07fq`). *)
  val nag_dpoequ : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}

  (* `f07gd ap` computes the packed Cholesky factorization of SPD/HPD `ap`.

     Equivalents: NAG `f07gd` (`nag_dpptrf`); `Lapack.pptrf`. *)
  val f07gd : 'a packed -> 'a packed

  (* `nag_dpptrf ap` computes packed Cholesky factor (`f07gd`). *)
  val nag_dpptrf : 'a packed -> 'a packed

  (* `f07ge (fac, b)` solves `A X = B` given packed Cholesky factor `fac`.

     Equivalents: NAG `f07ge` (`nag_dpptrs`); `Lapack.pptrs`. *)
  val f07ge : 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dpptrs (fac, b)` solves given packed Cholesky factor (`f07ge`). *)
  val nag_dpptrs : 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `f07hd ab` computes the banded Cholesky factorization of SPD/HPD `ab`.

     Equivalents: NAG `f07hd` (`nag_dpbtrf`); `Lapack.pbtrf`. *)
  val f07hd : 'a sym_banded -> 'a sym_banded

  (* `nag_dpbtrf ab` computes banded Cholesky factor (`f07hd`). *)
  val nag_dpbtrf : 'a sym_banded -> 'a sym_banded

  (* `f07he (fac, b)` solves `A X = B` given banded Cholesky factor `fac`.

     Equivalents: NAG `f07he` (`nag_dpbtrs`); `Lapack.pbtrs`. *)
  val f07he : 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dpbtrs (fac, b)` solves given banded Cholesky factor (`f07he`). *)
  val nag_dpbtrs : 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `f07md {uplo} a` computes dense Bunch-Kaufman factorization of symmetric/Hermitian `a`.

     Equivalents: NAG `f07md` (`nag_dsytrf`); `Lapack.ldlt`. *)
  val f07md : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}

  (* `nag_dsytrf {uplo} a` computes dense Bunch-Kaufman factorization (`f07md`). *)
  val nag_dsytrf : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}

  (* `f07mb {uplo} (a, b)` solves symmetric `A X = B` via expert Bunch-Kaufman driver.

     Equivalents: NAG `f07mb` (`nag_dsysvx`); `Lapack.sysvx`. *)
  val f07mb : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `nag_dsysvx {uplo} (a, b)` solves symmetric `A X = B` via `sysvx` (`f07mb`). *)
  val nag_dsysvx : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `f07pd ap` computes packed symmetric Bunch-Kaufman factorization.

     Equivalents: NAG `f07pd` (`nag_dsptrf`); `Lapack.sptrf`. *)
  val f07pd : 'a packed -> 'a packed_ldlt

  (* `nag_dsptrf ap` computes packed symmetric Bunch-Kaufman factor (`f07pd`). *)
  val nag_dsptrf : 'a packed -> 'a packed_ldlt

  (* `f07pe (fac, b)` solves symmetric `A X = B` given packed factor `fac`.

     Equivalents: NAG `f07pe` (`nag_dsptrs`); `Lapack.sptrs`. *)
  val f07pe : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dsptrs (fac, b)` solves packed symmetric system (`f07pe`). *)
  val nag_dsptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `f07qd ap` computes packed Hermitian Bunch-Kaufman factorization.

     Equivalents: NAG `f07qd` (`nag_zhptrf`); `Lapack.hptrf`. *)
  val f07qd : 'a packed -> 'a packed_ldlt

  (* `nag_zhptrf ap` computes packed Hermitian Bunch-Kaufman factor (`f07qd`). *)
  val nag_zhptrf : 'a packed -> 'a packed_ldlt

  (* `f07qe (fac, b)` solves Hermitian `A X = B` given packed factor `fac`.

     Equivalents: NAG `f07qe` (`nag_zhptrs`); `Lapack.hptrs`. *)
  val f07qe : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `nag_zhptrs (fac, b)` solves packed Hermitian system (`f07qe`). *)
  val nag_zhptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `f07te opts (a, b)` solves triangular system `op(A) X = B`.

     Equivalents: NAG `f07te` (`nag_dtrtrs`); `Lapack.solveTriangular`. *)
  val f07te : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtrtrs opts (a, b)` solves triangular system (`f07te`). *)
  val nag_dtrtrs : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `f07cu {uplo} (fac, x)` computes rank-1 Cholesky update for `A + x x^T`.

     Equivalents: `Lapack.cholUpdate`. *)
  val f07cu : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `nag_chol_update {uplo} (fac, x)` computes rank-1 Cholesky update (`f07cu`). *)
  val nag_chol_update : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `f07cd {uplo} (fac, x)` computes rank-1 Cholesky downdate for `A - x x^T`.

     Equivalents: `Lapack.cholDowndate`. *)
  val f07cd : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `nag_chol_downdate {uplo} (fac, x)` computes rank-1 Cholesky downdate (`f07cd`). *)
  val nag_chol_downdate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
end
