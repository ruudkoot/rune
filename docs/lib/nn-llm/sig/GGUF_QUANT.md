# signature GGUF_QUANT

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **GGUF_QUANT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/gguf\_quant\_sig.sml](../../../../lib/nn/llm/gguf_quant_sig.sml) |

## Synopsis

```sml
signature GGUF_QUANT
structure GgufQuant :> GGUF_QUANT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GgufQuant`](../str/GgufQuant.md) | Bit-exact GGML, K-Quant, IQ, and TQ block quantization, dequantization, and fused integer-activation quantized matrix multiplication kernels. | [lib/nn/llm/gguf\_quant.sml](../../../../lib/nn/llm/gguf_quant.sml) |

Bit-exact GGML, K-Quant, IQ, and TQ block quantization, dequantization, and
fused integer-activation quantized matrix multiplication kernels.

External equivalents: llama.cpp / `ggml` (`ggml-quants.c`, `vec_dot`),
`candle-core::quantized`.

## Contents

[Type Metadata &amp; Layout Queries](#type-metadata--layout-queries) &middot;
[Quantization &amp; Dequantization](#quantization--dequantization) &middot;
[Fused Quantized Dot Products, GEMV &amp; GEMM](#fused-quantized-dot-products-gemv--gemm)

## Interface

<pre>
signature GGUF_QUANT =
sig
  datatype <a href="#type-ggml_type">ggml_type</a> =
      <a href="#con-f32">F32</a>
    | <a href="#con-f16">F16</a>
    | <a href="#con-q4_0">Q4_0</a>
    | <a href="#con-q4_1">Q4_1</a>
    | <a href="#con-q5_0">Q5_0</a>
    | <a href="#con-q5_1">Q5_1</a>
    | <a href="#con-q8_0">Q8_0</a>
    | <a href="#con-q8_1">Q8_1</a>
    | <a href="#con-q2_k">Q2_K</a>
    | <a href="#con-q3_k">Q3_K</a>
    | <a href="#con-q4_k">Q4_K</a>
    | <a href="#con-q5_k">Q5_K</a>
    | <a href="#con-q6_k">Q6_K</a>
    | <a href="#con-q8_k">Q8_K</a>
    | <a href="#con-iq4_nl">IQ4_NL</a>
    | <a href="#con-iq4_xs">IQ4_XS</a>
    | <a href="#con-tq1_0">TQ1_0</a>
    | <a href="#con-tq2_0">TQ2_0</a>
    | <a href="#con-i8">I8</a>
    | <a href="#con-i16">I16</a>
    | <a href="#con-i32">I32</a>
    | <a href="#con-i64">I64</a>
    | <a href="#con-f64">F64</a>
    | <a href="#con-bf16">BF16</a>
  type <a href="#type-qtensor">qtensor</a> = {
    <a href="#fld-qtensor.qtype">qtype</a> : ggml_type,
    <a href="#fld-qtensor.shape">shape</a> : int list,
    <a href="#fld-qtensor.bytes">bytes</a> : Word8Vector.vector
  }
  val <a href="#val-typetoid">typeToId</a> : ggml_type -&gt; int
  val <a href="#val-idtotype">idToType</a> : int -&gt; ggml_type
  val <a href="#val-typename">typeName</a> : ggml_type -&gt; string
  val <a href="#val-parsetypename">parseTypeName</a> : string -&gt; ggml_type option
  val <a href="#val-blocksize">blockSize</a> : ggml_type -&gt; int
  val <a href="#val-blockbytes">blockBytes</a> : ggml_type -&gt; int
  val <a href="#val-rowbytes">rowBytes</a> : ggml_type -&gt; int -&gt; int
  val <a href="#val-tensorbytes">tensorBytes</a> : ggml_type -&gt; int list -&gt; IntInf.int
  val <a href="#val-isquantized">isQuantized</a> : ggml_type -&gt; bool
  val <a href="#val-quantize">quantize</a> : ggml_type -&gt; Tensor.f32 -&gt; qtensor
  val <a href="#val-quantizef64">quantizeF64</a> : ggml_type -&gt; Tensor.f64 -&gt; qtensor
  val <a href="#val-dequantizef32">dequantizeF32</a> : qtensor -&gt; Tensor.f32
  val <a href="#val-dequantizef64">dequantizeF64</a> : qtensor -&gt; Tensor.f64
  val <a href="#val-dequantizerowf32">dequantizeRowF32</a> : ggml_type -&gt; Word8Vector.vector * int * int -&gt; Tensor.f32
  val <a href="#val-dequantizerowf64">dequantizeRowF64</a> : ggml_type -&gt; Word8Vector.vector * int * int -&gt; Tensor.f64
  val <a href="#val-vecdot">vecDot</a> : qtensor * Tensor.f32 -&gt; real
  val <a href="#val-vecdotquant">vecDotQuant</a> : qtensor * qtensor -&gt; real
  val <a href="#val-matvec">matVec</a> : qtensor * Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-matmul">matMul</a> : qtensor * Tensor.f32 -&gt; Tensor.f32
end
</pre>

### <a name="type-ggml_type"></a>`ggml_type`

```sml
datatype ggml_type =
    F32
  | F16
  | Q4_0
  | Q4_1
  | Q5_0
  | Q5_1
  | Q8_0
  | Q8_1
  | Q2_K
  | Q3_K
  | Q4_K
  | Q5_K
  | Q6_K
  | Q8_K
  | IQ4_NL
  | IQ4_XS
  | TQ1_0
  | TQ2_0
  | I8
  | I16
  | I32
  | I64
  | F64
  | BF16
```

GGML tensor storage and quantization format tag matching GGUF enum IDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-f32"></a>`F32` |  | 32-bit IEEE binary32 float (ID 0, block size 1, 4 bytes). |
| <a name="con-f16"></a>`F16` |  | 16-bit IEEE binary16 float (ID 1, block size 1, 2 bytes). |
| <a name="con-q4_0"></a>`Q4_0` |  | 4-bit symmetric legacy quant (ID 2, block size 32, 18 bytes). |
| <a name="con-q4_1"></a>`Q4_1` |  | 4-bit affine legacy quant (ID 3, block size 32, 20 bytes). |
| <a name="con-q5_0"></a>`Q5_0` |  | 5-bit symmetric legacy quant (ID 6, block size 32, 22 bytes). |
| <a name="con-q5_1"></a>`Q5_1` |  | 5-bit affine legacy quant (ID 7, block size 32, 24 bytes). |
| <a name="con-q8_0"></a>`Q8_0` |  | 8-bit symmetric legacy quant (ID 8, block size 32, 34 bytes). |
| <a name="con-q8_1"></a>`Q8_1` |  | 8-bit legacy quant with block sum (ID 9, block size 32, 36 bytes). |
| <a name="con-q2_k"></a>`Q2_K` |  | 2-bit K-quant super-block (ID 10, block size 256, 84 bytes). |
| <a name="con-q3_k"></a>`Q3_K` |  | 3-bit K-quant super-block (ID 11, block size 256, 110 bytes). |
| <a name="con-q4_k"></a>`Q4_K` |  | 4-bit K-quant super-block (ID 12, block size 256, 144 bytes). |
| <a name="con-q5_k"></a>`Q5_K` |  | 5-bit K-quant super-block (ID 13, block size 256, 176 bytes). |
| <a name="con-q6_k"></a>`Q6_K` |  | 6-bit K-quant super-block (ID 14, block size 256, 210 bytes). |
| <a name="con-q8_k"></a>`Q8_K` |  | 8-bit K-quant super-block (ID 15, block size 256, 292 bytes). |
| <a name="con-iq4_nl"></a>`IQ4_NL` |  | 4-bit non-linear lookup quant (ID 20, block size 32, 18 bytes). |
| <a name="con-iq4_xs"></a>`IQ4_XS` |  | 4-bit non-linear super-block quant (ID 23, block size 256, 136 bytes). |
| <a name="con-tq1_0"></a>`TQ1_0` |  | Ternary BitNet base-3 packed quant (ID 34, block size 256, 54 bytes). |
| <a name="con-tq2_0"></a>`TQ2_0` |  | Ternary BitNet 2-bit packed quant (ID 35, block size 256, 66 bytes). |
| <a name="con-i8"></a>`I8` |  | 8-bit signed integer (ID 24, block size 1, 1 byte). |
| <a name="con-i16"></a>`I16` |  | 16-bit signed integer (ID 25, block size 1, 2 bytes). |
| <a name="con-i32"></a>`I32` |  | 32-bit signed integer (ID 26, block size 1, 4 bytes). |
| <a name="con-i64"></a>`I64` |  | 64-bit signed integer (ID 27, block size 1, 8 bytes). |
| <a name="con-f64"></a>`F64` |  | 64-bit IEEE binary64 float (ID 28, block size 1, 8 bytes). |
| <a name="con-bf16"></a>`BF16` |  | 16-bit brain floating-point scalar (ID 30, block size 1, 2 bytes). |

### <a name="type-qtensor"></a>`qtensor`

```sml
type qtensor = {
  qtype : ggml_type,
  shape : int list,
  bytes : Word8Vector.vector
}
```

Packed quantized weight tensor carrying its [`ggml_type`](#type-ggml_type), row-major shape, and raw bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qtensor.qtype"></a>`qtype` | `ggml_type` | GGML quantization or scalar format tag. |
| <a name="fld-qtensor.shape"></a>`shape` | `int list` | Row-major logical dimensions `[..., cols]`. |
| <a name="fld-qtensor.bytes"></a>`bytes` | `Word8Vector.vector` | Packed little-endian GGML block payload bytes. |

## Type Metadata &amp; Layout Queries

### <a name="val-typetoid"></a>`typeToId`

```sml
val typeToId : ggml_type -> int
```

`typeToId qt` returns the canonical GGML enum integer ID for `qt`.

### <a name="val-idtotype"></a>`idToType`

```sml
val idToType : int -> ggml_type
```

`idToType id` decodes a GGML enum integer ID into [`ggml_type`](#type-ggml_type).

**Raises** [`NnError`](../../nn/str/NnError.md) with `UnsupportedOp` if `id` is unknown or unsupported.

### <a name="val-typename"></a>`typeName`

```sml
val typeName : ggml_type -> string
```

`typeName qt` returns the canonical uppercase GGML name of `qt`.

### <a name="val-parsetypename"></a>`parseTypeName`

```sml
val parseTypeName : string -> ggml_type option
```

`parseTypeName name` parses a GGML type name (case-insensitive) into [`ggml_type`](#type-ggml_type).

### <a name="val-blocksize"></a>`blockSize`

```sml
val blockSize : ggml_type -> int
```

`blockSize qt` returns the element count per block (`1`, `32`, or `256`) for `qt`.

### <a name="val-blockbytes"></a>`blockBytes`

```sml
val blockBytes : ggml_type -> int
```

`blockBytes qt` returns the exact byte size of one block of `qt`.

### <a name="val-rowbytes"></a>`rowBytes`

```sml
val rowBytes : ggml_type -> int -> int
```

`rowBytes qt cols` computes the packed byte size of one row of `cols` elements.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` or `ShapeMismatch` if `cols < 0` or not a multiple of `blockSize qt`.

### <a name="val-tensorbytes"></a>`tensorBytes`

```sml
val tensorBytes : ggml_type -> int list -> IntInf.int
```

`tensorBytes qt shape` computes the exact packed byte size for `shape` under `qt`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` on negative dimensions or total element count not aligned to `blockSize qt`.

### <a name="val-isquantized"></a>`isQuantized`

```sml
val isQuantized : ggml_type -> bool
```

`isQuantized qt` returns `true` iff `qt` is a block-quantized format (`blockSize qt > 1`).

## Quantization &amp; Dequantization

### <a name="val-quantize"></a>`quantize`

```sml
val quantize : ggml_type -> Tensor.f32 -> qtensor
```

`quantize qt x` quantizes [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32) `x` into a packed [`qtensor`](#type-qtensor) of format `qt`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` if the innermost dimension is not a multiple of `blockSize qt`.

### <a name="val-quantizef64"></a>`quantizeF64`

```sml
val quantizeF64 : ggml_type -> Tensor.f64 -> qtensor
```

`quantizeF64 qt x` quantizes [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) `x` into a packed [`qtensor`](#type-qtensor) of format `qt`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` if the innermost dimension is not a multiple of `blockSize qt`.

### <a name="val-dequantizef32"></a>`dequantizeF32`

```sml
val dequantizeF32 : qtensor -> Tensor.f32
```

`dequantizeF32 qt` reconstructs a [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32) from packed `qt`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` or `ShapeMismatch` if `bytes` does not match `shape` and `qtype`.

### <a name="val-dequantizef64"></a>`dequantizeF64`

```sml
val dequantizeF64 : qtensor -> Tensor.f64
```

`dequantizeF64 qt` reconstructs a [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) from packed `qt`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` or `ShapeMismatch` if `bytes` does not match `shape` and `qtype`.

### <a name="val-dequantizerowf32"></a>`dequantizeRowF32`

```sml
val dequantizeRowF32 : ggml_type -> Word8Vector.vector * int * int -> Tensor.f32
```

`dequantizeRowF32 qt (bytes, byteOffset, cols)` decodes one row of `cols` elements into 1-D [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32).

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` or `FormatError` on invalid `cols` or out-of-bounds `byteOffset`.

### <a name="val-dequantizerowf64"></a>`dequantizeRowF64`

```sml
val dequantizeRowF64 : ggml_type -> Word8Vector.vector * int * int -> Tensor.f64
```

`dequantizeRowF64 qt (bytes, byteOffset, cols)` decodes one row of `cols` elements into 1-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` or `FormatError` on invalid `cols` or out-of-bounds `byteOffset`.

## Fused Quantized Dot Products, GEMV &amp; GEMM

### <a name="val-vecdot"></a>`vecDot`

```sml
val vecDot : qtensor * Tensor.f32 -> real
```

`vecDot (w, x)` computes the fused dot product of 1-D [`qtensor`](#type-qtensor) `w` and [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32) `x`.

Quantizes `x` on the fly to [`Q8_0`](#con-q8_0)/[`Q8_1`](#con-q8_1)/[`Q8_K`](#con-q8_k) for quantized `w` without
materializing float weights.

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` if `w` and `x` are not 1-D of equal length.

### <a name="val-vecdotquant"></a>`vecDotQuant`

```sml
val vecDotQuant : qtensor * qtensor -> real
```

`vecDotQuant (w, x)` computes the fused integer dot product of two 1-D [`qtensor`](#type-qtensor)s.

Uses direct integer block dot products when `x` is [`Q8_0`](#con-q8_0), [`Q8_1`](#con-q8_1), or [`Q8_K`](#con-q8_k).

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` if `w` and `x` are not 1-D of equal length.

### <a name="val-matvec"></a>`matVec`

```sml
val matVec : qtensor * Tensor.f32 -> Tensor.f32
```

`matVec (w, x)` computes fused quantized GEMV `w * x` for `[rows, cols]` `w` and `[cols]` `x`.

Dispatches to `NnBackend.currentBackend ()` `#qgemv` hook when available,
otherwise quantizing `x` once to [`Q8_0`](#con-q8_0)/[`Q8_1`](#con-q8_1)/[`Q8_K`](#con-q8_k).

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` on incompatible shapes.

### <a name="val-matmul"></a>`matMul`

```sml
val matMul : qtensor * Tensor.f32 -> Tensor.f32
```

`matMul (w, x)` computes fused quantized GEMM `x * w^T` for `[rows, cols]` `w` and `[..., cols]` `x`.

Dispatches to `NnBackend.currentBackend ()` `#qgemm` hook when available,
otherwise quantizing each row of `x` once to [`Q8_0`](#con-q8_0)/[`Q8_1`](#con-q8_1)/[`Q8_K`](#con-q8_k).

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch` on incompatible shapes.

---

<sub>Generated by runedoc from lib/nn/llm/gguf\_quant\_sig.sml; do not edit.</sub>
