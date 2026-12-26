(* Bit-exact GGML, K-Quant, IQ, and TQ block quantization, dequantization, and
   fused integer-activation quantized matrix multiplication kernels.

   External equivalents: llama.cpp / `ggml` (`ggml-quants.c`, `vec_dot`),
   `candle-core::quantized`.

   Area: Machine learning, NLP, and vision *)
signature GGUF_QUANT =
sig
  (* GGML tensor storage and quantization format tag matching GGUF enum IDs. *)
  datatype ggml_type =
      F32    (* 32-bit IEEE binary32 float (ID 0, block size 1, 4 bytes). *)
    | F16    (* 16-bit IEEE binary16 float (ID 1, block size 1, 2 bytes). *)
    | Q4_0   (* 4-bit symmetric legacy quant (ID 2, block size 32, 18 bytes). *)
    | Q4_1   (* 4-bit affine legacy quant (ID 3, block size 32, 20 bytes). *)
    | Q5_0   (* 5-bit symmetric legacy quant (ID 6, block size 32, 22 bytes). *)
    | Q5_1   (* 5-bit affine legacy quant (ID 7, block size 32, 24 bytes). *)
    | Q8_0   (* 8-bit symmetric legacy quant (ID 8, block size 32, 34 bytes). *)
    | Q8_1   (* 8-bit legacy quant with block sum (ID 9, block size 32, 36 bytes). *)
    | Q2_K   (* 2-bit K-quant super-block (ID 10, block size 256, 84 bytes). *)
    | Q3_K   (* 3-bit K-quant super-block (ID 11, block size 256, 110 bytes). *)
    | Q4_K   (* 4-bit K-quant super-block (ID 12, block size 256, 144 bytes). *)
    | Q5_K   (* 5-bit K-quant super-block (ID 13, block size 256, 176 bytes). *)
    | Q6_K   (* 6-bit K-quant super-block (ID 14, block size 256, 210 bytes). *)
    | Q8_K   (* 8-bit K-quant super-block (ID 15, block size 256, 292 bytes). *)
    | IQ4_NL (* 4-bit non-linear lookup quant (ID 20, block size 32, 18 bytes). *)
    | IQ4_XS (* 4-bit non-linear super-block quant (ID 23, block size 256, 136 bytes). *)
    | TQ1_0  (* Ternary BitNet base-3 packed quant (ID 34, block size 256, 54 bytes). *)
    | TQ2_0  (* Ternary BitNet 2-bit packed quant (ID 35, block size 256, 66 bytes). *)
    | I8     (* 8-bit signed integer (ID 24, block size 1, 1 byte). *)
    | I16    (* 16-bit signed integer (ID 25, block size 1, 2 bytes). *)
    | I32    (* 32-bit signed integer (ID 26, block size 1, 4 bytes). *)
    | I64    (* 64-bit signed integer (ID 27, block size 1, 8 bytes). *)
    | F64    (* 64-bit IEEE binary64 float (ID 28, block size 1, 8 bytes). *)
    | BF16   (* 16-bit brain floating-point scalar (ID 30, block size 1, 2 bytes). *)

  (* Packed quantized weight tensor carrying its `ggml_type`, row-major shape, and raw bytes. *)
  type qtensor = {
    qtype : ggml_type,           (* GGML quantization or scalar format tag. *)
    shape : int list,            (* Row-major logical dimensions `[..., cols]`. *)
    bytes : Word8Vector.vector   (* Packed little-endian GGML block payload bytes. *)
  }

  (* ---- Type Metadata & Layout Queries ---- *)

  (* `typeToId qt` returns the canonical GGML enum integer ID for `qt`. *)
  val typeToId : ggml_type -> int

  (* `idToType id` decodes a GGML enum integer ID into `ggml_type`.

     Raises: `NnError` with `UnsupportedOp` if `id` is unknown or unsupported. *)
  val idToType : int -> ggml_type

  (* `typeName qt` returns the canonical uppercase GGML name of `qt`. *)
  val typeName : ggml_type -> string

  (* `parseTypeName name` parses a GGML type name (case-insensitive) into `ggml_type`. *)
  val parseTypeName : string -> ggml_type option

  (* `blockSize qt` returns the element count per block (`1`, `32`, or `256`) for `qt`. *)
  val blockSize : ggml_type -> int

  (* `blockBytes qt` returns the exact byte size of one block of `qt`. *)
  val blockBytes : ggml_type -> int

  (* `rowBytes qt cols` computes the packed byte size of one row of `cols` elements.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` if `cols < 0` or not a multiple of `blockSize qt`. *)
  val rowBytes : ggml_type -> int -> int

  (* `tensorBytes qt shape` computes the exact packed byte size for `shape` under `qt`.

     Raises: `NnError` with `ShapeMismatch` on negative dimensions or total element count not aligned to `blockSize qt`. *)
  val tensorBytes : ggml_type -> int list -> IntInf.int

  (* `isQuantized qt` returns `true` iff `qt` is a block-quantized format (`blockSize qt > 1`). *)
  val isQuantized : ggml_type -> bool

  (* ---- Quantization & Dequantization ---- *)

  (* `quantize qt x` quantizes `Tensor.f32` `x` into a packed `qtensor` of format `qt`.

     Raises: `NnError` with `ShapeMismatch` if the innermost dimension is not a multiple of `blockSize qt`. *)
  val quantize : ggml_type -> Tensor.f32 -> qtensor

  (* `quantizeF64 qt x` quantizes `Tensor.f64` `x` into a packed `qtensor` of format `qt`.

     Raises: `NnError` with `ShapeMismatch` if the innermost dimension is not a multiple of `blockSize qt`. *)
  val quantizeF64 : ggml_type -> Tensor.f64 -> qtensor

  (* `dequantizeF32 qt` reconstructs a `Tensor.f32` from packed `qt`.

     Raises: `NnError` with `FormatError` or `ShapeMismatch` if `bytes` does not match `shape` and `qtype`. *)
  val dequantizeF32 : qtensor -> Tensor.f32

  (* `dequantizeF64 qt` reconstructs a `Tensor.f64` from packed `qt`.

     Raises: `NnError` with `FormatError` or `ShapeMismatch` if `bytes` does not match `shape` and `qtype`. *)
  val dequantizeF64 : qtensor -> Tensor.f64

  (* `dequantizeRowF32 qt (bytes, byteOffset, cols)` decodes one row of `cols` elements into 1-D `Tensor.f32`.

     Raises: `NnError` with `ShapeMismatch` or `FormatError` on invalid `cols` or out-of-bounds `byteOffset`. *)
  val dequantizeRowF32 : ggml_type -> Word8Vector.vector * int * int -> Tensor.f32

  (* `dequantizeRowF64 qt (bytes, byteOffset, cols)` decodes one row of `cols` elements into 1-D `Tensor.f64`.

     Raises: `NnError` with `ShapeMismatch` or `FormatError` on invalid `cols` or out-of-bounds `byteOffset`. *)
  val dequantizeRowF64 : ggml_type -> Word8Vector.vector * int * int -> Tensor.f64

  (* ---- Fused Quantized Dot Products, GEMV & GEMM ---- *)

  (* `vecDot (w, x)` computes the fused dot product of 1-D `qtensor` `w` and `Tensor.f32` `x`.

     Quantizes `x` on the fly to `Q8_0`/`Q8_1`/`Q8_K` for quantized `w` without
     materializing float weights.

     Raises: `NnError` with `ShapeMismatch` if `w` and `x` are not 1-D of equal length. *)
  val vecDot : qtensor * Tensor.f32 -> real

  (* `vecDotQuant (w, x)` computes the fused integer dot product of two 1-D `qtensor`s.

     Uses direct integer block dot products when `x` is `Q8_0`, `Q8_1`, or `Q8_K`.

     Raises: `NnError` with `ShapeMismatch` if `w` and `x` are not 1-D of equal length. *)
  val vecDotQuant : qtensor * qtensor -> real

  (* `matVec (w, x)` computes fused quantized GEMV `w * x` for `[rows, cols]` `w` and `[cols]` `x`.

     Dispatches to `NnBackend.currentBackend ()` `#qgemv` hook when available,
     otherwise quantizing `x` once to `Q8_0`/`Q8_1`/`Q8_K`.

     Raises: `NnError` with `ShapeMismatch` on incompatible shapes. *)
  val matVec : qtensor * Tensor.f32 -> Tensor.f32

  (* `matMul (w, x)` computes fused quantized GEMM `x * w^T` for `[rows, cols]` `w` and `[..., cols]` `x`.

     Dispatches to `NnBackend.currentBackend ()` `#qgemm` hook when available,
     otherwise quantizing each row of `x` once to `Q8_0`/`Q8_1`/`Q8_K`.

     Raises: `NnError` with `ShapeMismatch` on incompatible shapes. *)
  val matMul : qtensor * Tensor.f32 -> Tensor.f32
end
