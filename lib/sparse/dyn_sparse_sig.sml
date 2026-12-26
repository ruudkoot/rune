(* Dynamically-typed existential 2-D sparse matrix wrapper with NEP-50 dtype
   promotion for heterogeneous scientific I/O and pipelines.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.sparse.sparray`; `DynTensor`. *)
signature DYN_SPARSE =
sig
  (* Opaque existential payload for user-defined `TensorDtype.Boxed` sparse matrices. *)
  type boxed_dyn

  (* Existentially tagged 2-D sparse matrix covering all 17 built-in dtypes and open boxed dtypes. *)
  datatype t =
      F64 of SparseMat.f64                        (* 64-bit IEEE binary64 sparse matrix. *)
    | F32 of SparseMat.f32                        (* 32-bit IEEE binary32 sparse matrix. *)
    | F16 of TensorDtype.Float16.t SparseMat.t    (* 16-bit IEEE binary16 sparse matrix. *)
    | BF16 of TensorDtype.BFloat16.t SparseMat.t  (* 16-bit bfloat16 sparse matrix. *)
    | C128 of SparseMat.c128                      (* 128-bit double-precision complex sparse matrix. *)
    | C64 of SparseMat.c64                        (* 64-bit single-precision complex sparse matrix. *)
    | I64 of SparseMat.i64                        (* 64-bit signed integer sparse matrix. *)
    | I32 of Int32.int SparseMat.t                (* 32-bit signed integer sparse matrix. *)
    | I16 of Int16.int SparseMat.t                (* 16-bit signed integer sparse matrix. *)
    | I8 of Int8.int SparseMat.t                  (* 8-bit signed integer sparse matrix. *)
    | U64 of Word64.word SparseMat.t              (* 64-bit unsigned integer sparse matrix. *)
    | U32 of Word32.word SparseMat.t              (* 32-bit unsigned integer sparse matrix. *)
    | U16 of Word16.word SparseMat.t              (* 16-bit unsigned integer sparse matrix. *)
    | U8 of Word8.word SparseMat.t                (* 8-bit unsigned byte sparse matrix. *)
    | Bool of SparseMat.bool_t                    (* Boolean pattern sparse matrix. *)
    | IntInf of SparseMat.z_t                     (* Exact arbitrary-precision `IntInf.int` sparse matrix. *)
    | Rational of SparseMat.q_t                   (* Canonical exact `Rational.t` sparse matrix. *)
    | Boxed of boxed_dyn                          (* Open custom boxed sparse matrix. *)

  (* `pack a` wraps statically-typed sparse matrix `a` into a `DynSparse.t`. *)
  val pack : 'a SparseMat.t -> t

  (* `unpack dt d` extracts `SOME typed` when `d`'s dtype matches `dt`, else `NONE`. *)
  val unpack : 'a TensorDtype.dtype -> t -> 'a SparseMat.t option

  (* `unpackExn dt d` extracts the statically-typed sparse matrix matching `dt`.

     Raises: `SparseError.Error` (`InvalidDtype`) on dtype mismatch. *)
  val unpackExn : 'a TensorDtype.dtype -> t -> 'a SparseMat.t

  (* `dtypeId d` returns the runtime `TensorDtype.dtype_id` of `d`. *)
  val dtypeId : t -> TensorDtype.dtype_id

  (* `shape d` returns `(rows d, cols d)`. *)
  val shape : t -> int * int

  (* `rows d` returns the number of rows of `d`. *)
  val rows : t -> int

  (* `cols d` returns the number of columns of `d`. *)
  val cols : t -> int

  (* `nnz d` returns the number of stored entries in `d`. *)
  val nnz : t -> int

  (* `format d` returns the current `SparseMat.format` of `d`. *)
  val format : t -> SparseMat.format

  (* `cast dtId d` converts `d` to target runtime dtype `dtId`.

     Raises: `SparseError.Error` (`InvalidDtype`) if `dtId` is incompatible or an unmapped `Boxed` ID. *)
  val cast : TensorDtype.dtype_id -> t -> t

  (* `promotePair (a, b)` casts `a` and `b` to their NEP-50 common dtype.

     Raises: `SparseError.Error` (`InvalidDtype`) if `a` and `b` have no common dtype. *)
  val promotePair : t * t -> t * t

  (* `toCsr d` converts `d` to canonical CSR format. *)
  val toCsr : t -> t

  (* `toCsc d` converts `d` to canonical CSC format. *)
  val toCsc : t -> t

  (* `toCoo d` converts `d` to COO format. *)
  val toCoo : t -> t

  (* `toBsr blockShape d` converts `d` to BSR format with tile `blockShape`. *)
  val toBsr : int * int -> t -> t

  (* `toBsc blockShape d` converts `d` to BSC format with tile `blockShape`. *)
  val toBsc : int * int -> t -> t

  (* `toDia d` converts `d` to DIA format. *)
  val toDia : t -> t

  (* `eliminateZeros d` strips explicit stored zeros from `d`. *)
  val eliminateZeros : t -> t

  (* `add (a, b)` promotes `a` and `b` via NEP-50 and computes sparse `a + b`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val add : t * t -> t

  (* `matMul (a, b)` promotes `a` and `b` via NEP-50 and computes sparse `a * b`.

     Raises: `SparseError.Error` (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`). *)
  val matMul : t * t -> t

  (* `matVec (a, x)` promotes `a` and 1-D `x` via NEP-50 and computes `a * x`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val matVec : t * DynTensor.t -> DynTensor.t
end
