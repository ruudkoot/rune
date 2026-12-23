# signature MESH_ERROR

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_error\_sig.sml](../../../../lib/mesh/mesh_error_sig.sml) |

## Synopsis

```sml
signature MESH_ERROR
structure MeshError :> MESH_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshError`](../str/MeshError.md) |  | [lib/mesh/mesh\_error.sml](../../../../lib/mesh/mesh_error.sml) |

Structured diagnostic error categories, spans, and formatting for `lib/mesh`,
`lib/mesh/io`, and `lib/mesh/draw`.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Formatting and helpers](#formatting-and-helpers)

## Interface

<pre>
signature MESH_ERROR =
sig
  datatype <a href="#type-category">category</a> =
      <a href="#con-syntax">Syntax</a>
    | <a href="#con-format">Format</a>
    | <a href="#con-topology">Topology</a>
    | <a href="#con-nonmanifold">NonManifold</a>
    | <a href="#con-degenerate">Degenerate</a>
    | <a href="#con-invalidattribute">InvalidAttribute</a>
    | <a href="#con-invalidindex">InvalidIndex</a>
    | <a href="#con-unsupported">Unsupported</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-convergence">Convergence</a>
    | <a href="#con-csgfailure">CsgFailure</a>
    | <a href="#con-compression">Compression</a>
    | <a href="#con-externalref">ExternalRef</a>
    | <a href="#con-ioerror">IoError</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.category">category</a> : category,
    <a href="#fld-error.code">code</a> : string,
    <a href="#fld-error.message">message</a> : string,
    <a href="#fld-error.span">span</a> : SourcePos.span option
  }
  exception <a href="#exn-mesherror">MeshError</a> of error
  val <a href="#val-categorytostring">categoryToString</a> : category -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-formaterrorwithsource">formatErrorWithSource</a> : string * error -&gt; string
  val <a href="#val-fail">fail</a> : category * string * string -&gt; 'a
  val <a href="#val-failat">failAt</a> : category * string * SourcePos.span * string -&gt; 'a
end
</pre>

## Types and exceptions

### <a name="type-category"></a>`category`

```sml
datatype category =
    Syntax
  | Format
  | Topology
  | NonManifold
  | Degenerate
  | InvalidAttribute
  | InvalidIndex
  | Unsupported
  | LimitExceeded
  | Convergence
  | CsgFailure
  | Compression
  | ExternalRef
  | IoError
```

Structured error classification across geometry, topology, CSG, codecs, and rendering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntax"></a>`Syntax` |  | Lexical or grammatical error in a text mesh or scene format. |
| <a name="con-format"></a>`Format` |  | Structural violation of a binary or container mesh specification. |
| <a name="con-topology"></a>`Topology` |  | Invalid topological invariant such as inconsistent orientation or broken links. |
| <a name="con-nonmanifold"></a>`NonManifold` |  | Non-manifold edge, vertex, or face encountered where a manifold surface is required. |
| <a name="con-degenerate"></a>`Degenerate` |  | Degenerate geometry such as zero-area triangles, NaN/Inf coordinates, or singular transforms. |
| <a name="con-invalidattribute"></a>`InvalidAttribute` |  | Mismatched attribute channel length, stride, component count, or normalization. |
| <a name="con-invalidindex"></a>`InvalidIndex` |  | Vertex, face, material, node, skin, or buffer index out of range. |
| <a name="con-unsupported"></a>`Unsupported` |  | Unrecognized format version, extension, compression scheme, or pixel layout. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation or recursion budget exceeded under [`MeshLimits.limits`](../sig/MESH_LIMITS.md#type-limits). |
| <a name="con-convergence"></a>`Convergence` |  | Iterative numerical solver or registration failed to converge. |
| <a name="con-csgfailure"></a>`CsgFailure` |  | CSG arrangement or classification encountered an unrecoverable invalid input. |
| <a name="con-compression"></a>`Compression` |  | Corrupted or unsupported Draco, meshopt, zlib, or ZIP compressed bitstream. |
| <a name="con-externalref"></a>`ExternalRef` |  | Blocked, missing, or path-traversing external buffer, MTL, or texture URI. |
| <a name="con-ioerror"></a>`IoError` |  | Underlying file or stream read/write error. |

### <a name="type-error"></a>`error`

```sml
type error = {
  category : category,
  code : string,
  message : string,
  span : SourcePos.span option
}
```

Diagnostic payload carried by [`MeshError`](#exn-mesherror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |
| <a name="fld-error.span"></a>`span` | `SourcePos.span option` |  |

### <a name="exn-mesherror"></a>`MeshError`

```sml
exception MeshError of error
```

Unified exception raised by `lib/mesh`, `lib/mesh/io`, and `lib/mesh/draw`.

## Formatting and helpers

### <a name="val-categorytostring"></a>`categoryToString`

```sml
val categoryToString : category -> string
```

`categoryToString cat` returns a canonical short ASCII label for `cat`.

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError err` renders `err` as a single human-readable diagnostic line.

### <a name="val-formaterrorwithsource"></a>`formatErrorWithSource`

```sml
val formatErrorWithSource : string * error -> string
```

`formatErrorWithSource (src, err)` renders `err` with source excerpt and caret underline when `#span err` is present.

### <a name="val-fail"></a>`fail`

```sml
val fail : category * string * string -> 'a
```

`fail (cat, code, msg)` raises [`MeshError`](#exn-mesherror) with `span = NONE`.

### <a name="val-failat"></a>`failAt`

```sml
val failAt : category * string * SourcePos.span * string -> 'a
```

`failAt (cat, code, span, msg)` raises [`MeshError`](#exn-mesherror) with `span = SOME span`.

---

<sub>Generated by runedoc from lib/mesh/mesh\_error\_sig.sml; do not edit.</sub>
