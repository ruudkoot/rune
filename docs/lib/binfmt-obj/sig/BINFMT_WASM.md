# signature BINFMT_WASM

[Object Formats, Static Linker, and Binary Inspection](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_WASM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/obj/binfmt\_wasm\_sig.sml](../../../../lib/binfmt/obj/binfmt_wasm_sig.sml) |

## Synopsis

```sml
signature BINFMT_WASM
structure BinfmtWasm :> BINFMT_WASM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtWasm`](../str/BinfmtWasm.md) | WebAssembly binary module and LLVM relocatable object codec (docs/plans/lib/binfmt.md, M8). | [lib/binfmt/obj/binfmt\_wasm.sml](../../../../lib/binfmt/obj/binfmt_wasm.sml) |

WebAssembly binary module and LLVM relocatable object codec
(docs/plans/lib/binfmt.md, M8).

## Interface

<pre>
signature BINFMT_WASM =
sig
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.id">id</a> : int,
    <a href="#fld-section.customname">customName</a> : string option,
    <a href="#fld-section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-import_entry">import_entry</a> = {
    <a href="#fld-import_entry.modulename">moduleName</a> : string,
    <a href="#fld-import_entry.fieldname">fieldName</a> : string,
    <a href="#fld-import_entry.kind">kind</a> : int
  }
  type <a href="#type-export_entry">export_entry</a> = {
    <a href="#fld-export_entry.name">name</a> : string,
    <a href="#fld-export_entry.kind">kind</a> : int,
    <a href="#fld-export_entry.index">index</a> : int
  }
  type <a href="#type-linking_symbol">linking_symbol</a> = {
    <a href="#fld-linking_symbol.name">name</a> : string,
    <a href="#fld-linking_symbol.kind">kind</a> : int,
    <a href="#fld-linking_symbol.flags">flags</a> : int
  }
  type <a href="#type-wasm">wasm</a> = {
    <a href="#fld-wasm.version">version</a> : int,
    <a href="#fld-wasm.sections">sections</a> : section list,
    <a href="#fld-wasm.imports">imports</a> : import_entry list,
    <a href="#fld-wasm.exports">exports</a> : export_entry list,
    <a href="#fld-wasm.linkingsymbols">linkingSymbols</a> : linking_symbol list
  }
  val <a href="#val-iswasm">isWasm</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; wasm
  val <a href="#val-encode">encode</a> : section list -&gt; Word8Vector.vector
end
</pre>

### <a name="type-section"></a>`section`

```sml
type section = {
  id : int,
  customName : string option,
  data : Word8Vector.vector
}
```

One WebAssembly binary section (ID `0` custom or `1..12` standard).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.id"></a>`id` | `int` |  |
| <a name="fld-section.customname"></a>`customName` | `string option` |  |
| <a name="fld-section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-import_entry"></a>`import_entry`

```sml
type import_entry = {
  moduleName : string,
  fieldName : string,
  kind : int
}
```

Parsed WebAssembly import entry (`section 2`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_entry.modulename"></a>`moduleName` | `string` |  |
| <a name="fld-import_entry.fieldname"></a>`fieldName` | `string` |  |
| <a name="fld-import_entry.kind"></a>`kind` | `int` | `0`\=func, `1`\=table, `2`\=mem, `3`\=global, `4`\=tag |

### <a name="type-export_entry"></a>`export_entry`

```sml
type export_entry = {
  name : string,
  kind : int,
  index : int
}
```

Parsed WebAssembly export entry (`section 7`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-export_entry.name"></a>`name` | `string` |  |
| <a name="fld-export_entry.kind"></a>`kind` | `int` |  |
| <a name="fld-export_entry.index"></a>`index` | `int` |  |

### <a name="type-linking_symbol"></a>`linking_symbol`

```sml
type linking_symbol = {
  name : string,
  kind : int,
  flags : int
}
```

Parsed symbol from an LLVM/lld relocatable `linking` custom section.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linking_symbol.name"></a>`name` | `string` |  |
| <a name="fld-linking_symbol.kind"></a>`kind` | `int` | `0`\=func, `1`\=data, `2`\=global, `3`\=section |
| <a name="fld-linking_symbol.flags"></a>`flags` | `int` |  |

### <a name="type-wasm"></a>`wasm`

```sml
type wasm = {
  version : int,
  sections : section list,
  imports : import_entry list,
  exports : export_entry list,
  linkingSymbols : linking_symbol list
}
```

Complete decoded WebAssembly module or relocatable object.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wasm.version"></a>`version` | `int` |  |
| <a name="fld-wasm.sections"></a>`sections` | `section list` |  |
| <a name="fld-wasm.imports"></a>`imports` | `import_entry list` |  |
| <a name="fld-wasm.exports"></a>`exports` | `export_entry list` |  |
| <a name="fld-wasm.linkingsymbols"></a>`linkingSymbols` | `linking_symbol list` |  |

### <a name="val-iswasm"></a>`isWasm`

```sml
val isWasm : Word8Vector.vector -> bool
```

`isWasm bytes` returns `true` iff `bytes` begins with `\0asm`.

**Example** `BinfmtWasm.isWasm (Word8Vector.fromList [0w0, 0wx61, 0wx73, 0wx6D, 0w1, 0w0, 0w0, 0w0])`

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> wasm
```

`parse limits bytes` parses a WebAssembly binary module or `.o` relocatable object.

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) on invalid magic, truncated sections, malformed ULEB128, or exceeded limits.

### <a name="val-encode"></a>`encode`

```sml
val encode : section list -> Word8Vector.vector
```

`encode sections` encodes a WebAssembly v1 binary module from section definitions.

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) if any section id is outside `0..255`.

## See also

`BINFMT_ARCH`, [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md), `BINARY`

---

<sub>Generated by runedoc from lib/binfmt/obj/binfmt\_wasm\_sig.sml; do not edit.</sub>
