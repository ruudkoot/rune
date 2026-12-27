(* Dynamically-typed existential tensor wrapper with NEP-50 dtype promotion,
   for `.npy`/`.npz`/`.safetensors` codecs and heterogeneous pipelines.

   Area: Numerical computing and statistics

   Equivalents: NumPy heterogeneous `ndarray` (`dtype`); PyTorch
   type-erased `at::Tensor`; ONNX Runtime `OrtValue`. *)
signature DYN_TENSOR =
sig
  (* Opaque existential payload for user-defined `TensorDtype.Boxed` tensors. *)
  type boxed_dyn

  (* Existentially tagged tensor covering all 17 built-in dtypes and open boxed dtypes. *)
  datatype t =
      F64 of Tensor.f64                        (* 64-bit IEEE binary64 tensor. *)
    | F32 of Tensor.f32                        (* 32-bit IEEE binary32 tensor. *)
    | F16 of Tensor.f16                        (* 16-bit IEEE binary16 tensor. *)
    | BF16 of Tensor.bf16                      (* 16-bit bfloat16 tensor. *)
    | C128 of Tensor.c128                      (* 128-bit double-precision complex tensor. *)
    | C64 of Tensor.c64                        (* 64-bit single-precision complex tensor. *)
    | I64 of Tensor.i64                        (* 64-bit signed integer tensor. *)
    | I32 of Tensor.i32                        (* 32-bit signed integer tensor. *)
    | I16 of Int16.int Tensor.t                (* 16-bit signed integer tensor. *)
    | I8 of Int8.int Tensor.t                  (* 8-bit signed integer tensor. *)
    | U64 of Word64.word Tensor.t              (* 64-bit unsigned integer tensor. *)
    | U32 of Word32.word Tensor.t              (* 32-bit unsigned integer tensor. *)
    | U16 of Word16.word Tensor.t              (* 16-bit unsigned integer tensor. *)
    | U8 of Tensor.u8                          (* 8-bit unsigned byte tensor. *)
    | Bool of Tensor.mask                      (* Boolean mask tensor. *)
    | IntInf of Tensor.z_t                     (* Exact arbitrary-precision `IntInf.int` tensor. *)
    | Rational of Tensor.q_t                   (* Canonical exact `Rational.t` tensor. *)
    | Boxed of boxed_dyn                       (* Open custom boxed tensor. *)

  (* `pack x` wraps statically-typed tensor `x` into a `DynTensor.t`. *)
  val pack : 'a Tensor.t -> t

  (* `unpack dt x` extracts `SOME typed` when `x`'s dtype matches `dt`, else `NONE`. *)
  val unpack : 'a TensorDtype.dtype -> t -> 'a Tensor.t option

  (* `unpackExn dt x` extracts the statically-typed tensor matching `dt`, raising `TensorError` on mismatch. *)
  val unpackExn : 'a TensorDtype.dtype -> t -> 'a Tensor.t

  (* `dtypeId x` returns the runtime `TensorDtype.dtype_id` of `x`. *)
  val dtypeId : t -> TensorDtype.dtype_id

  (* `shape x` returns the dimension sizes of `x`. *)
  val shape : t -> int list

  (* `rank x` returns the number of dimensions of `x`. *)
  val rank : t -> int

  (* `size x` returns the total element count of `x`. *)
  val size : t -> int

  (* `cast dtId x` converts `x` to target runtime dtype `dtId`. *)
  val cast : TensorDtype.dtype_id -> t -> t

  (* `promotePair (a, b)` casts `a` and `b` to their NEP-50 common dtype. *)
  val promotePair : t * t -> t * t

  (* `add (a, b)` promotes `a` and `b` via NEP-50 and adds elementwise with broadcasting. *)
  val add : t * t -> t

  (* `sub (a, b)` promotes `a` and `b` via NEP-50 and subtracts elementwise with broadcasting. *)
  val sub : t * t -> t

  (* `mul (a, b)` promotes `a` and `b` via NEP-50 and multiplies elementwise with broadcasting. *)
  val mul : t * t -> t

  (* `a div b` promotes `a` and `b` via NEP-50 and divides elementwise with broadcasting. *)
  val div : t * t -> t

  (* `matmul (a, b)` promotes `a` and `b` via NEP-50 and performs NumPy matrix multiplication. *)
  val matmul : t * t -> t

  (* `reshape (x, shape)` reshapes `x`, zero-copy when layout permits. *)
  val reshape : t * int list -> t

  (* `transpose x` reverses all axes of `x` in O(1) zero-copy. *)
  val transpose : t -> t

  (* `slice (x, items)` returns an O(1) zero-copy strided slice of `x`. *)
  val slice : t * Tensor.slice_item list -> t

  (* `contiguous x` ensures `x` is compact C-contiguous. *)
  val contiguous : t -> t
end
