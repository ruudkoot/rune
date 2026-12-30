# signature MESH_ERROR

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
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

Structured diagnostic error categories and formatting for `lib/mesh`,
`lib/mesh/csg`, `lib/mesh/geom`, `lib/mesh/io`, and `lib/mesh/draw`.

Normalizes the canonical [`Error`](#exn-error) exception alias alongside [`MeshError`](#exn-mesherror) so
`lib/mesh` matches Rune's `<Lib>Error.Error` convention.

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
    <a href="#fld-error.message">message</a> : string
  }
  exception <a href="#exn-error">Error</a> of error
  exception <a href="#exn-mesherror">MeshError</a> of error
  val <a href="#val-categorytostring">categoryToString</a> : category -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
  val <a href="#val-fail">fail</a> : category * string * string -&gt; 'a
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
  message : string
}
```

Diagnostic payload carried by [`Error`](#exn-error) and [`MeshError`](#exn-mesherror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.category"></a>`category` | `category` |  |
| <a name="fld-error.code"></a>`code` | `string` |  |
| <a name="fld-error.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of error
```

Canonical exception raised across `lib/mesh*` (identical to [`MeshError`](#exn-mesherror)).

### <a name="exn-mesherror"></a>`MeshError`

```sml
exception MeshError of error
```

Legacy exception alias for [`Error`](#exn-error) preserved for existing callers.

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

### <a name="val-fail"></a>`fail`

```sml
val fail : category * string * string -> 'a
```

`fail (cat, code, msg)` raises [`Error`](#exn-error) ([`MeshError`](#exn-mesherror)).

**Raises** [`Error`](#exn-error) unconditionally.

---

<sub>Generated by runedoc from lib/mesh/mesh\_error\_sig.sml; do not edit.</sub>
