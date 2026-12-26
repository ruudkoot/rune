# signature NN_ERROR

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_error\_sig.sml](../../../../lib/nn/nn_error_sig.sml) |

## Synopsis

```sml
signature NN_ERROR
structure NnError :> NN_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnError`](../str/NnError.md) | Structured error codes, exception payload, and diagnostic helpers for `lib/nn`. | [lib/nn/nn\_error.sml](../../../../lib/nn/nn_error.sml) |

Structured error codes, exception payload, and diagnostic helpers for `lib/nn`.

**Equivalents** PyTorch `RuntimeError` / `ValueError` diagnostics,
JAX / Flax / ONNX Runtime status codes.

## Interface

<pre>
signature NN_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-shapemismatch">ShapeMismatch</a>
    | <a href="#con-dtypemismatch">DtypeMismatch</a>
    | <a href="#con-invalidargument">InvalidArgument</a>
    | <a href="#con-missingparameter">MissingParameter</a>
    | <a href="#con-formaterror">FormatError</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-unsupportedop">UnsupportedOp</a>
    | <a href="#con-numericalerror">NumericalError</a>
    | <a href="#con-ioerror">IoError</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.opname">opName</a> : string, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  exception <a href="#exn-nnerror">NnError</a> of info
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-opname">opName</a> : info -&gt; string
  val <a href="#val-message">message</a> : info -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string * string -&gt; 'a
  val <a href="#val-shapeerror">shapeError</a> : string * string -&gt; 'a
  val <a href="#val-dtypeerror">dtypeError</a> : string * string -&gt; 'a
  val <a href="#val-argerror">argError</a> : string * string -&gt; 'a
  val <a href="#val-paramerror">paramError</a> : string * string -&gt; 'a
  val <a href="#val-formaterror">formatError</a> : string * string -&gt; 'a
  val <a href="#val-limiterror">limitError</a> : string * string -&gt; 'a
  val <a href="#val-unsupportederror">unsupportedError</a> : string * string -&gt; 'a
  val <a href="#val-numericalerror">numericalError</a> : string * string -&gt; 'a
  val <a href="#val-ioerror">ioError</a> : string * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    ShapeMismatch
  | DtypeMismatch
  | InvalidArgument
  | MissingParameter
  | FormatError
  | LimitExceeded
  | UnsupportedOp
  | NumericalError
  | IoError
```

Diagnostic error classification for neural networks, codecs, and runtimes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shapemismatch"></a>`ShapeMismatch` |  | Tensor or layer shapes are incompatible. |
| <a name="con-dtypemismatch"></a>`DtypeMismatch` |  | Tensor element dtypes do not match. |
| <a name="con-invalidargument"></a>`InvalidArgument` |  | Invalid hyperparameter, axis, option, or state argument. |
| <a name="con-missingparameter"></a>`MissingParameter` |  | Required parameter or buffer key is absent from a tree. |
| <a name="con-formaterror"></a>`FormatError` |  | Malformed checkpoint, ONNX, GGUF, or tokenizer payload. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Resource, rank, size, or depth bound exceeded. |
| <a name="con-unsupportedop"></a>`UnsupportedOp` |  | Requested operation or dtype is unsupported. |
| <a name="con-numericalerror"></a>`NumericalError` |  | Non-finite, singular, or numerically invalid computation. |
| <a name="con-ioerror"></a>`IoError` |  | File system or stream I/O failure. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, opName : string, message : string}
```

Structured diagnostic payload carried by [`Error`](#exn-error) and [`NnError`](#exn-nnerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.opname"></a>`opName` | `string` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on neural-network, codec, and training errors.

### <a name="exn-nnerror"></a>`NnError`

```sml
exception NnError of info
```

Backwards-compatible alias for [`Error`](#exn-error).

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString code` returns the canonical string name of `code`.

### <a name="val-opname"></a>`opName`

```sml
val opName : info -> string
```

`opName info` returns the operation name field of `info`.

### <a name="val-message"></a>`message`

```sml
val message : info -> string
```

`message info` returns the diagnostic message field of `info`.

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` formats `info` as `"[<code>] <opName>: <message>"`.

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string * string -> 'a
```

`fail (code, opName, msg)` raises `Error {code = code, opName = opName, message = msg}`.

**Raises** [`Error`](#exn-error) unconditionally.

### <a name="val-shapeerror"></a>`shapeError`

```sml
val shapeError : string * string -> 'a
```

`shapeError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`ShapeMismatch`](#con-shapemismatch).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-dtypeerror"></a>`dtypeError`

```sml
val dtypeError : string * string -> 'a
```

`dtypeError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`DtypeMismatch`](#con-dtypemismatch).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-argerror"></a>`argError`

```sml
val argError : string * string -> 'a
```

`argError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`InvalidArgument`](#con-invalidargument).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-paramerror"></a>`paramError`

```sml
val paramError : string * string -> 'a
```

`paramError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`MissingParameter`](#con-missingparameter).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : string * string -> 'a
```

`formatError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`FormatError`](#con-formaterror).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-limiterror"></a>`limitError`

```sml
val limitError : string * string -> 'a
```

`limitError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`LimitExceeded`](#con-limitexceeded).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-unsupportederror"></a>`unsupportedError`

```sml
val unsupportedError : string * string -> 'a
```

`unsupportedError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`UnsupportedOp`](#con-unsupportedop).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-numericalerror"></a>`numericalError`

```sml
val numericalError : string * string -> 'a
```

`numericalError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`NumericalError`](#con-numericalerror).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

### <a name="val-ioerror"></a>`ioError`

```sml
val ioError : string * string -> 'a
```

`ioError (opName, msg)` raises [`NnError`](#exn-nnerror) with [`IoError`](#con-ioerror).

**Raises** [`NnError`](#exn-nnerror) unconditionally.

---

<sub>Generated by runedoc from lib/nn/nn\_error\_sig.sml; do not edit.</sub>
