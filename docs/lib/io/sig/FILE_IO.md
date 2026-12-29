# signature FILE_IO

[I/O](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **FILE_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/io/file\_io\_sig.sml](../../../../lib/io/file_io_sig.sml) |

## Synopsis

```sml
signature FILE_IO
structure FileIo :> FILE_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FileIo`](../str/FileIo.md) | Portable bounded file reads, crash-atomic file replacement, directory helpers, and seekable in-place R/W patching over the Standard ML Basis Library. | [lib/io/file\_io.sml](../../../../lib/io/file_io.sml) |

Portable bounded file reads, crash-atomic file replacement, directory
helpers, and seekable in-place R/W patching over the Standard ML Basis
Library (replacing ad-hoc POSIX and [`BinIO`](../../basis/str/BinIO.md) copies across data formats
and archives).

## Interface

<pre>
signature FILE_IO =
sig
  exception <a href="#exn-filetoolarge">FileTooLarge</a> of {<a href="#fld-filetoolarge.path">path</a> : string, <a href="#fld-filetoolarge.limit">limit</a> : IntInf.int}
  type <a href="#type-patch_file">patch_file</a>
  val <a href="#val-readbytes">readBytes</a> : string -&gt; Word8Vector.vector
  val <a href="#val-readbytesbounded">readBytesBounded</a> : IntInf.int * string -&gt; Word8Vector.vector
  val <a href="#val-readprefixbytes">readPrefixBytes</a> : int * string -&gt; Word8Vector.vector
  val <a href="#val-readtext">readText</a> : string -&gt; string
  val <a href="#val-readtextbounded">readTextBounded</a> : IntInf.int * string -&gt; string
  val <a href="#val-writebytes">writeBytes</a> : string * Word8Vector.vector -&gt; unit
  val <a href="#val-writetext">writeText</a> : string * string -&gt; unit
  val <a href="#val-withatomicfile">withAtomicFile</a> : string -&gt; (ByteSink.sink -&gt; 'a) -&gt; 'a
  val <a href="#val-writebytesatomic">writeBytesAtomic</a> : string * Word8Vector.vector -&gt; unit
  val <a href="#val-writetextatomic">writeTextAtomic</a> : string * string -&gt; unit
  val <a href="#val-withpatchfile">withPatchFile</a> : string -&gt; (patch_file -&gt; 'a) -&gt; 'a
  val <a href="#val-patchwriteat">patchWriteAt</a> : patch_file * IntInf.int * Word8VectorSlice.slice -&gt; unit
  val <a href="#val-patchtruncate">patchTruncate</a> : patch_file * IntInf.int -&gt; unit
  val <a href="#val-mkdirs">mkdirs</a> : string -&gt; unit
  val <a href="#val-removetree">removeTree</a> : string -&gt; unit
end
</pre>

### <a name="exn-filetoolarge"></a>`FileTooLarge`

```sml
exception FileTooLarge of {path : string, limit : IntInf.int}
```

Raised when a bounded read exceeds its configured byte limit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-filetoolarge.path"></a>`path` | `string` |  |
| <a name="fld-filetoolarge.limit"></a>`limit` | `IntInf.int` |  |

### <a name="type-patch_file"></a>`patch_file`

```sml
type patch_file
```

Open random-access read-write file handle for in-place patching and truncation.

### <a name="val-readbytes"></a>`readBytes`

```sml
val readBytes : string -> Word8Vector.vector
```

`readBytes path` reads the entire contents of `path` as raw bytes.

### <a name="val-readbytesbounded"></a>`readBytesBounded`

```sml
val readBytesBounded : IntInf.int * string -> Word8Vector.vector
```

`readBytesBounded (maxBytes, path)` reads `path` strictly capped at `maxBytes` bytes.

**Raises** [`FileTooLarge`](#exn-filetoolarge) if `path` exceeds `maxBytes`; [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`.

### <a name="val-readprefixbytes"></a>`readPrefixBytes`

```sml
val readPrefixBytes : int * string -> Word8Vector.vector
```

`readPrefixBytes (maxBytes, path)` reads at most the first `maxBytes` bytes of `path` without raising on larger files.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`.

### <a name="val-readtext"></a>`readText`

```sml
val readText : string -> string
```

`readText path` reads the entire contents of `path` as a raw `string`.

### <a name="val-readtextbounded"></a>`readTextBounded`

```sml
val readTextBounded : IntInf.int * string -> string
```

`readTextBounded (maxBytes, path)` reads `path` as a `string` capped at `maxBytes` bytes.

**Raises** [`FileTooLarge`](#exn-filetoolarge) if `path` exceeds `maxBytes`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxBytes < 0`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : string * Word8Vector.vector -> unit
```

`writeBytes (path, data)` writes `data` directly to `path`.

### <a name="val-writetext"></a>`writeText`

```sml
val writeText : string * string -> unit
```

`writeText (path, text)` writes `text` directly to `path`.

### <a name="val-withatomicfile"></a>`withAtomicFile`

```sml
val withAtomicFile : string -> (ByteSink.sink -> 'a) -> 'a
```

`withAtomicFile path f` runs `f` on a sibling temp sink, flushes, closes, and atomically renames onto `path`.

Removes the temporary file if `f` or the rename raises an exception.

### <a name="val-writebytesatomic"></a>`writeBytesAtomic`

```sml
val writeBytesAtomic : string * Word8Vector.vector -> unit
```

`writeBytesAtomic (path, data)` atomically replaces `path` with `data`.

### <a name="val-writetextatomic"></a>`writeTextAtomic`

```sml
val writeTextAtomic : string * string -> unit
```

`writeTextAtomic (path, text)` atomically replaces `path` with `text`.

### <a name="val-withpatchfile"></a>`withPatchFile`

```sml
val withPatchFile : string -> (patch_file -> 'a) -> 'a
```

`withPatchFile path f` opens `path` for in-place random-access writes and guarantees closing on exit.

### <a name="val-patchwriteat"></a>`patchWriteAt`

```sml
val patchWriteAt : patch_file * IntInf.int * Word8VectorSlice.slice -> unit
```

`patchWriteAt (pf, offset, sl)` writes all bytes of `sl` at byte `offset` in `pf`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `offset < 0`; [`IO.Io`](../../basis/sig/IO.md#exn-io) if `pf` is closed or a short write occurs.

### <a name="val-patchtruncate"></a>`patchTruncate`

```sml
val patchTruncate : patch_file * IntInf.int -> unit
```

`patchTruncate (pf, newSize)` truncates or extends `pf` to `newSize` bytes.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `newSize < 0`; [`IO.Io`](../../basis/sig/IO.md#exn-io) if `pf` is closed.

### <a name="val-mkdirs"></a>`mkdirs`

```sml
val mkdirs : string -> unit
```

`mkdirs dir` creates `dir` and any missing parent directories (idempotent if `dir` exists).

### <a name="val-removetree"></a>`removeTree`

```sml
val removeTree : string -> unit
```

`removeTree path` recursively removes `path` (file, symlink, or directory tree); succeeds if absent.

---

<sub>Generated by runedoc from lib/io/file\_io\_sig.sml; do not edit.</sub>
