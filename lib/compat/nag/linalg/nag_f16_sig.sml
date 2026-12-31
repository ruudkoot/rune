(* NAG Mark 31.1 Chapter `F16` Further Linear Algebra Support (BLAS Technical
   Forum extensions: extended-precision `DotAcc` inner products & GEMV, matrix
   norms/scaling, and integer vector operations) compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F16` (`f16ea`, `f16ga`, `f16pa`, `f16sa`,
   `f16ra`, `f16qa`, `f16da`-`f16dt`); `Blas`. *)
signature NAG_F16 =
sig
  (* Matrix transpose selector (`Blas.trans`). *)
  type trans = Blas.trans

  (* Side selector (`Blas.side`). *)
  type side = Blas.side

  (* Extended accumulation precision mode (`Blas.acc_prec`). *)
  type acc_prec = Blas.acc_prec

  (* Matrix norm kind (`Blas.mat_norm_kind`). *)
  type mat_norm_kind = Blas.mat_norm_kind

  (* `f16ea {prec} (x, y)` computes extended-precision real inner product via `DotAcc`.

     Equivalents: NAG `f16ea` (`nag_ddot_ex`); `Blas.dotEx`. *)
  val f16ea : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real

  (* `nag_ddot_ex {prec} (x, y)` computes extended-precision real dot (`f16ea`). *)
  val nag_ddot_ex : {prec : acc_prec} -> Tensor.f64 * Tensor.f64 -> real

  (* `f16ga {conj, prec} (x, y)` computes extended-precision complex inner product via `DotAcc`.

     Equivalents: NAG `f16ga` (`nag_zdot_ex`); `Blas.dotComplexEx`. *)
  val f16ga : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128

  (* `nag_zdot_ex {conj, prec} (x, y)` computes extended-precision complex dot (`f16ga`). *)
  val nag_zdot_ex : {conj : bool, prec : acc_prec} -> Tensor.c128 * Tensor.c128 -> TensorDtype.complex128

  (* `f16pa args` computes extended-precision real `alpha op(A) x + beta y` via `DotAcc`.

     Equivalents: NAG `f16pa` (`nag_dgemv_ex`); `Blas.gemvEx`. *)
  val f16pa : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64

  (* `nag_dgemv_ex args` computes extended-precision real `gemv` (`f16pa`). *)
  val nag_dgemv_ex : {trans : trans, alpha : real, a : Tensor.f64, x : Tensor.f64, beta : real, y : Tensor.f64 option, prec : acc_prec} -> Tensor.f64

  (* `f16sa args` computes extended-precision complex `alpha op(A) x + beta y` via `DotAcc`.

     Equivalents: NAG `f16sa` (`nag_zgemv_ex`); `Blas.gemvComplexEx`. *)
  val f16sa : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128

  (* `nag_zgemv_ex args` computes extended-precision complex `gemv` (`f16sa`). *)
  val nag_zgemv_ex : {trans : trans, alpha : TensorDtype.complex128, a : Tensor.c128, x : Tensor.c128, beta : TensorDtype.complex128, y : Tensor.c128 option, prec : acc_prec} -> Tensor.c128

  (* `f16ra kind a` computes matrix norm `kind` (`Fro`/`One`/`Inf`/`Max`).

     Equivalents: NAG `f16ra` (`nag_ge_norm`); `Blas.geNorm`. *)
  val f16ra : mat_norm_kind -> 'a Tensor.t -> real

  (* `nag_ge_norm kind a` computes matrix norm `kind` (`f16ra`). *)
  val nag_ge_norm : mat_norm_kind -> 'a Tensor.t -> real

  (* `f16qa args` computes scaled matrix linear combination `alpha A + beta B`.

     Equivalents: NAG `f16qa` (`nag_ge_scale`); `Blas.geScale`. *)
  val f16qa : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_ge_scale args` computes scaled matrix combination (`f16qa`). *)
  val nag_ge_scale : {alpha : 'a, beta : 'a, a : 'a Tensor.t, b : 'a Tensor.t option} -> 'a Tensor.t

  (* `f16da args` scales rows (`Left`) or columns (`Right`) of `a` by vector `d`.

     Equivalents: NAG `f16da` (`nag_ge_scale_diag`); `Blas.geScaleDiag`. *)
  val f16da : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_ge_scale_diag args` applies diagonal row/column scaling (`f16da`). *)
  val nag_ge_scale_diag : {side : side, d : 'a Tensor.t, a : 'a Tensor.t} -> 'a Tensor.t

  (* `f16db x` computes exact sum of 1-D `i64` tensor `x`.

     Equivalents: NAG `f16db` (`nag_int_sum`); `Blas.intSum`. *)
  val f16db : Tensor.i64 -> Int64.int

  (* `nag_int_sum x` sums 1-D `i64` tensor (`f16db`). *)
  val nag_int_sum : Tensor.i64 -> Int64.int

  (* `f16dc x` computes sum of absolute values of 1-D `i64` tensor `x`.

     Equivalents: NAG `f16dc` (`nag_int_asum`); `Blas.intAsum`. *)
  val f16dc : Tensor.i64 -> Int64.int

  (* `nag_int_asum x` computes integer L1 norm (`f16dc`). *)
  val nag_int_asum : Tensor.i64 -> Int64.int

  (* `f16dn x` returns index and value of maximum element of 1-D `i64` tensor `x`.

     Equivalents: NAG `f16dn` (`nag_int_max_val`); `Blas.intMaxVal`. *)
  val f16dn : Tensor.i64 -> {index : int, value : Int64.int}

  (* `nag_int_max_val x` returns maximum index and value (`f16dn`). *)
  val nag_int_max_val : Tensor.i64 -> {index : int, value : Int64.int}

  (* `f16dp x` returns index and value of minimum element of 1-D `i64` tensor `x`.

     Equivalents: NAG `f16dp` (`nag_int_min_val`); `Blas.intMinVal`. *)
  val f16dp : Tensor.i64 -> {index : int, value : Int64.int}

  (* `nag_int_min_val x` returns minimum index and value (`f16dp`). *)
  val nag_int_min_val : Tensor.i64 -> {index : int, value : Int64.int}

  (* `f16dq x` returns 0-based index of maximum absolute element of 1-D `i64` tensor `x`.

     Equivalents: NAG `f16dq` (`nag_int_iamax`); `Blas.intIamax`. *)
  val f16dq : Tensor.i64 -> int

  (* `nag_int_iamax x` returns index of maximum absolute element (`f16dq`). *)
  val nag_int_iamax : Tensor.i64 -> int

  (* `f16dr (x, y)` computes `Int64.int` inner product of 1-D `i64` tensors.

     Equivalents: NAG `f16dr` (`nag_int_dot`); `Blas.intDot`. *)
  val f16dr : Tensor.i64 * Tensor.i64 -> Int64.int

  (* `nag_int_dot (x, y)` computes integer inner product (`f16dr`). *)
  val nag_int_dot : Tensor.i64 * Tensor.i64 -> Int64.int

  (* `f16ds args` computes `alpha * x + y` on 1-D `i64` tensors.

     Equivalents: NAG `f16ds` (`nag_int_axpy`); `Blas.intAxpy`. *)
  val f16ds : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64

  (* `nag_int_axpy args` computes integer `axpy` (`f16ds`). *)
  val nag_int_axpy : {alpha : Int64.int, x : Tensor.i64, y : Tensor.i64} -> Tensor.i64

  (* `f16dt (alpha, x)` computes `alpha * x` on 1-D `i64` tensor `x`.

     Equivalents: NAG `f16dt` (`nag_int_scal`); `Blas.intScal`. *)
  val f16dt : Int64.int * Tensor.i64 -> Tensor.i64

  (* `nag_int_scal (alpha, x)` scales integer vector (`f16dt`). *)
  val nag_int_scal : Int64.int * Tensor.i64 -> Tensor.i64
end
