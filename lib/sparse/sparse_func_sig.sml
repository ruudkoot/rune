(* Sparse matrix exponential action (`expmv` via Al-Mohy and Higham 2011)
   and Krylov matrix-function action `f(t A) v` (`Exp`, `Phi`, `Sqrt`,
   `CosSqrt`, `SincSqrt`, and `Custom`) across `F64`, `F32`, `C128`, and `C64`.

   External equivalents: SciPy scipy.sparse.linalg.expm_multiply, Expokit,
   SLEPc MFN, Julia ExponentialUtilities.jl and KrylovKit.expintegrator.

   Area: Mathematics, time, and finance *)
signature SPARSE_FUNC =
sig
  (* Matrix function selector for Krylov action `f(t A) v`. *)
  datatype mat_fn =
      Exp                                (* Matrix exponential `exp(t A) v`. *)
    | Phi of int                         (* Exponential integrator `phi_k(t A) v` for `k >= 0`. *)
    | Sqrt                               (* Principal matrix square root `sqrt(t A) v`. *)
    | CosSqrt                            (* Cosine of square root `cos(t sqrt(A)) v`. *)
    | SincSqrt                           (* Unnormalized sinc of square root `sinc(t sqrt(A)) v`. *)
    | Custom of Tensor.c128 -> Tensor.c128  (* User-supplied dense function applied to `[m, m]` projected `t H_m`. *)

  (* Configuration options for Al-Mohy-Higham `expmv` routines. *)
  type expmv_options = {
    tol : real,          (* Backward error and series truncation tolerance (`>= 0.0`). *)
    traceShift : bool,   (* Shift `A` by `(tr(A) / n) * I` to reduce 1-norm before scaling. *)
    seed : Word64.word   (* Deterministic SplitMix64 seed passed to `LinearOp.onenormest`. *)
  }

  (* Configuration options for Krylov `f(t A) v` action. *)
  type action_options = {
    tol : real,          (* Relative error estimate target (`>= 0.0`). *)
    krylovDim : int,     (* Maximum Arnoldi basis dimension per cycle (`>= 1`). *)
    maxRestarts : int,   (* Maximum adaptive restarts or substeps (`>= 1`). *)
    seed : Word64.word   (* Deterministic SplitMix64 seed. *)
  }

  (* Default `expmv` options (`tol = 1e-12`, `traceShift = true`). *)
  val defaultExpmvOptions : expmv_options

  (* Default `action` options (`tol = 1e-10`, `krylovDim = 30`, `maxRestarts = 20`). *)
  val defaultActionOptions : action_options

  (* `expmv opts {a, t, v}` computes `exp(t A) v` without forming dense `exp(t A)`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val expmv : expmv_options -> {a : 'a SparseMat.t, t : real, v : 'a Tensor.t} -> 'a Tensor.t

  (* `expmvOp opts {a, trace, t, v}` computes `exp(t a) v` for matrix-free `'a LinearOp.t`.

     When `trace = SOME tr`, shifts `a` by `(tr / n) * I` before estimating norms.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val expmvOp : expmv_options -> {a : 'a LinearOp.t, trace : 'a option, t : real, v : 'a Tensor.t} -> 'a Tensor.t

  (* `expmvMulti opts {a, t, b}` computes `exp(t A) B` for rank-2 `[n, k]` dense matrix `B`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val expmvMulti : expmv_options -> {a : 'a SparseMat.t, t : real, b : 'a Tensor.t} -> 'a Tensor.t

  (* `expmvGrid opts {a, t0, t1, numSteps, v}` evaluates `exp(t_j A) v` on `numSteps` equispaced times `t0 .. t1`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val expmvGrid : expmv_options -> {a : 'a SparseMat.t, t0 : real, t1 : real, numSteps : int, v : 'a Tensor.t} -> 'a Tensor.t list

  (* `action opts {a, func, t, v}` approximates `f(t A) v` via Arnoldi Krylov projection.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val action : action_options -> {a : 'a LinearOp.t, func : mat_fn, t : real, v : 'a Tensor.t} -> {
    result : 'a Tensor.t,
    errorEst : real,
    matvecs : int,
    converged : bool
  }
end
