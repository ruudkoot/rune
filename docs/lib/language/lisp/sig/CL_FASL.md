# signature CL_FASL

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_FASL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/core/cl\_fasl\_sig.sml](../../../../../lib/language/lisp/core/cl_fasl_sig.sml) |

## Synopsis

```sml
signature CL_FASL
structure ClFasl :> CL_FASL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClFasl`](../str/ClFasl.md) |  | [lib/language/lisp/core/cl\_fasl.sml](../../../../../lib/language/lisp/core/cl_fasl.sml) |

Portable "RLF1" FASL binary codec for rlisp
(docs/plans/language/lisp.md, D7, M6, M25).

Encodes and decodes top-level compilation units containing package/symbol
interning tables, immutable constant literal graphs (`CGraph`),
`LoadTimeValue` records, macro definitions, and [`ClCore`](../str/ClCore.md) / [`ClCoreText`](../str/ClCoreText.md) /
`.rbu` payloads in a portable big-endian binary format.

## Interface

<pre>
signature CL_FASL =
sig
  exception <a href="#exn-faslerror">FaslError</a> of string
  val <a href="#val-magic">magic</a> : string
  val <a href="#val-formatversion">formatVersion</a> : int
  type <a href="#type-ltv_record">ltv_record</a> = {
    <a href="#fld-ltv_record.id">id</a> : int,
    <a href="#fld-ltv_record.form">form</a> : ClCore.cl_exp,
    <a href="#fld-ltv_record.readonly">readOnly</a> : bool
  }
  type <a href="#type-macro_record">macro_record</a> = {
    <a href="#fld-macro_record.name">name</a> : ClCore.sym_ref,
    <a href="#fld-macro_record.core">core</a> : ClCore.cl_lam
  }
  datatype <a href="#type-payload">payload</a> =
      <a href="#con-corepayload">CorePayload</a> of ClCore.program
    | <a href="#con-coretextpayload">CoreTextPayload</a> of string
    | <a href="#con-rbupayload">RbuPayload</a> of Word8Vector.vector
  type <a href="#type-fasl_unit">fasl_unit</a> = {
    <a href="#fld-fasl_unit.version">version</a> : int,
    <a href="#fld-fasl_unit.sourcefile">sourceFile</a> : string,
    <a href="#fld-fasl_unit.package">package</a> : string option,
    <a href="#fld-fasl_unit.symbols">symbols</a> : ClCore.sym_ref list,
    <a href="#fld-fasl_unit.literals">literals</a> : ClCore.const_datum list,
    <a href="#fld-fasl_unit.loadtimevalues">loadTimeValues</a> : ltv_record list,
    <a href="#fld-fasl_unit.macros">macros</a> : macro_record list,
    <a href="#fld-fasl_unit.payload">payload</a> : payload
  }
  val <a href="#val-encode">encode</a> : fasl_unit -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; fasl_unit
  val <a href="#val-encodeprogram">encodeProgram</a> : ClCore.program -&gt; Word8Vector.vector
  val <a href="#val-decodeprogram">decodeProgram</a> : Word8Vector.vector -&gt; ClCore.program
  val <a href="#val-writefile">writeFile</a> : string * fasl_unit -&gt; unit
  val <a href="#val-readfile">readFile</a> : string -&gt; fasl_unit
end
</pre>

### <a name="exn-faslerror"></a>`FaslError`

```sml
exception FaslError of string
```

Raised on malformed, truncated, or version-incompatible FASL data.

### <a name="val-magic"></a>`magic`

```sml
val magic : string
```

FASL magic header `"RLF1"`.

### <a name="val-formatversion"></a>`formatVersion`

```sml
val formatVersion : int
```

Current FASL format version (`1`).

### <a name="type-ltv_record"></a>`ltv_record`

```sml
type ltv_record = {
  id : int,
  form : ClCore.cl_exp,
  readOnly : bool
}
```

Serialized `LOAD-TIME-VALUE` initialization record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ltv_record.id"></a>`id` | `int` |  |
| <a name="fld-ltv_record.form"></a>`form` | `ClCore.cl_exp` |  |
| <a name="fld-ltv_record.readonly"></a>`readOnly` | `bool` |  |

### <a name="type-macro_record"></a>`macro_record`

```sml
type macro_record = {
  name : ClCore.sym_ref,
  core : ClCore.cl_lam
}
```

Serialized macro definition record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macro_record.name"></a>`name` | `ClCore.sym_ref` |  |
| <a name="fld-macro_record.core"></a>`core` | `ClCore.cl_lam` |  |

### <a name="type-payload"></a>`payload`

```sml
datatype payload =
    CorePayload of ClCore.program
  | CoreTextPayload of string
  | RbuPayload of Word8Vector.vector
```

Top-level code payload carried inside a `.rlf` FASL unit.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-corepayload"></a>`CorePayload` | `ClCore.program` | direct binary [`ClCore.program`](../sig/CL_CORE.md#type-program) AST |
| <a name="con-coretextpayload"></a>`CoreTextPayload` | `string` | serialized [`ClCoreText`](../str/ClCoreText.md) payload |
| <a name="con-rbupayload"></a>`RbuPayload` | `Word8Vector.vector` | precompiled Rune `.rbu` unit bytes |

### <a name="type-fasl_unit"></a>`fasl_unit`

```sml
type fasl_unit = {
  version : int,
  sourceFile : string,
  package : string option,
  symbols : ClCore.sym_ref list,
  literals : ClCore.const_datum list,
  loadTimeValues : ltv_record list,
  macros : macro_record list,
  payload : payload
}
```

Portable `.rlf` FASL compilation unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fasl_unit.version"></a>`version` | `int` |  |
| <a name="fld-fasl_unit.sourcefile"></a>`sourceFile` | `string` |  |
| <a name="fld-fasl_unit.package"></a>`package` | `string option` |  |
| <a name="fld-fasl_unit.symbols"></a>`symbols` | `ClCore.sym_ref list` |  |
| <a name="fld-fasl_unit.literals"></a>`literals` | `ClCore.const_datum list` |  |
| <a name="fld-fasl_unit.loadtimevalues"></a>`loadTimeValues` | `ltv_record list` |  |
| <a name="fld-fasl_unit.macros"></a>`macros` | `macro_record list` |  |
| <a name="fld-fasl_unit.payload"></a>`payload` | `payload` |  |

### <a name="val-encode"></a>`encode`

```sml
val encode : fasl_unit -> Word8Vector.vector
```

`encode unit` serializes `unit` into a portable `"RLF1"` byte vector.

**Raises** [`FaslError`](#exn-faslerror) if `unit` contains an unsupported version or invalid data.

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> fasl_unit
```

`decode bytes` parses and validates a `"RLF1"` FASL unit from `bytes`.

**Raises** [`FaslError`](#exn-faslerror) if `bytes` has invalid magic, version, tags, or truncation.

### <a name="val-encodeprogram"></a>`encodeProgram`

```sml
val encodeProgram : ClCore.program -> Word8Vector.vector
```

`encodeProgram prog` wraps `prog` into a default [`fasl_unit`](#type-fasl_unit) (collecting any
`LoadTimeValue` entries) and encodes it as `"RLF1"` bytes.

### <a name="val-decodeprogram"></a>`decodeProgram`

```sml
val decodeProgram : Word8Vector.vector -> ClCore.program
```

`decodeProgram bytes` decodes a `"RLF1"` FASL unit and extracts its [`ClCore.program`](../sig/CL_CORE.md#type-program)
(parsing [`CoreTextPayload`](#con-coretextpayload) if present).

**Raises** [`FaslError`](#exn-faslerror) if `bytes` is invalid or carries an [`RbuPayload`](#con-rbupayload).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * fasl_unit -> unit
```

`writeFile (path, unit)` writes an encoded `"RLF1"` FASL unit to `path`.

**Raises** [`FaslError`](#exn-faslerror) on encoding or I/O failure.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : string -> fasl_unit
```

`readFile path` reads and decodes a `"RLF1"` FASL unit from `path`.

**Raises** [`FaslError`](#exn-faslerror) on I/O or decoding failure.

---

<sub>Generated by runedoc from lib/language/lisp/core/cl\_fasl\_sig.sml; do not edit.</sub>
