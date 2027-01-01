# signature SHM

[The Standard ML Basis Library](../README.md) &rsaquo; The runtime &rsaquo; **SHM**

|  |  |
| --- | --- |
| Status | extension |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | 22 checks of 12 entries |
| Source | [lib/basis/shm\_sig.sml](../../../../lib/basis/shm_sig.sml) |

## Synopsis

```sml
signature SHM
structure Shm :> SHM  (* extension *)
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Shm`](../str/Shm.md) | Shared memory-mapped file regions over the system-layer Shm operations. | [lib/basis/shm.sml](../../../../lib/basis/shm.sml) |

Shared memory-mapped file regions with atomic 32-bit word access and
memory barriers, backing multi-process WAL-index (`-shm`) sharing.

POSIX supplies `mmap`/`munmap` with `MAP_SHARED`; Windows supplies
`CreateFileMappingW`/`MapViewOfFile`; freestanding builds (`sys_none`)
report [`OS.SysErr`](../sig/OS.md#exn-syserr) with `ENOSYS`. Numeric file descriptors keep this
extension independent of [`Posix`](../str/Posix.md)'s abstract client types, as [`Pty`](../str/Pty.md) does.
A mapped region is an external resource: call [`unmap`](#val-unmap) explicitly, and do
not expect a mapping to survive saved-image restoration.

> **Deviation** `SHM/not-in-the-specification`. Shared memory-mapped files and
> atomic word access are outside the Standard ML Basis Library specification;
> this structure is Rune's own extension and does not port to other SML
> compilers.

## Interface

<pre>
signature SHM =
sig
  type <a href="#type-region">region</a>
  exception <a href="#exn-closed">Closed</a>
  exception <a href="#exn-readonly">ReadOnly</a>
  val <a href="#val-map">map</a> : {<a href="#fld-map.fd">fd</a> : int, <a href="#fld-map.offset">offset</a> : Position.int, <a href="#fld-map.length">length</a> : int, <a href="#fld-map.writable">writable</a> : bool} -&gt; region
  val <a href="#val-unmap">unmap</a> : region -&gt; unit
  val <a href="#val-length">length</a> : region -&gt; int
  val <a href="#val-writable">writable</a> : region -&gt; bool
  val <a href="#val-read">read</a> : region * int * int -&gt; Word8Vector.vector
  val <a href="#val-write">write</a> : region * int * Word8Vector.vector -&gt; unit
  val <a href="#val-load32">load32</a> : region * int -&gt; Word32.word
  val <a href="#val-store32">store32</a> : region * int * Word32.word -&gt; unit
  val <a href="#val-fence">fence</a> : unit -&gt; unit
  val <a href="#val-withregion">withRegion</a> : {<a href="#fld-withregion.fd">fd</a> : int, <a href="#fld-withregion.offset">offset</a> : Position.int, <a href="#fld-withregion.length">length</a> : int, <a href="#fld-withregion.writable">writable</a> : bool}
                   -&gt; (region -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-region"></a>`region`

```sml
type region
```

An owned memory-mapped region of an open file.

### <a name="exn-closed"></a>`Closed`

```sml
exception Closed
```

What reading, writing, or atomically accessing an unmapped region raises.

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `read-after-unmap` (raises)

</details>

### <a name="exn-readonly"></a>`ReadOnly`

```sml
exception ReadOnly
```

What writing or storing into a read-only mapping raises.

<details><summary>Tests (2)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `write` (raises) &middot; `store32` (raises)

</details>

### <a name="val-map"></a>`map`

```sml
val map : {fd : int, offset : Position.int, length : int, writable : bool} -> region
```

`map {fd, offset, length, writable}` maps `length` bytes of `fd` from
`offset` into shared memory.

`fd` is a numeric file descriptor (`SysWord.toInt o Posix.FileSys.fdToWord`).
`length` must be positive and `offset` non-negative and page-aligned (or
a multiple of 32768 for SQLite `-shm` regions); invalid arguments raise
[`Domain`](../sig/GENERAL.md#exn-domain). The region lies within the file: [`OS.SysErr`](../sig/OS.md#exn-syserr) (`EINVAL`) if the
file is shorter than `offset + length` bytes, which
[`Posix.FileSys.ftruncate`](../sig/POSIX_FILE_SYS.md#val-ftruncate) makes it first. Raises [`OS.SysErr`](../sig/OS.md#exn-syserr) too if the
mapping fails or the backend is unavailable (`ENOSYS`).

> **Limitation** `Shm.map/file-cut-afterwards`. A file that is made shorter
> while a region of it is mapped leaves part of the region without
> anything behind it, and what touches that part ends the program with the
> system's signal (SIGBUS) and no exception, as a program in C would end.
> Windows does not let a mapped file be cut.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map.fd"></a>`fd` | `int` |  |
| <a name="fld-map.offset"></a>`offset` | `Position.int` |  |
| <a name="fld-map.length"></a>`length` | `int` |  |
| <a name="fld-map.writable"></a>`writable` | `bool` |  |

<details><summary>Tests (6)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `negative-fd` (raises) &middot; `zero-length` (raises) &middot; `negative-offset` (raises) &middot; `unaligned-offset` (raises) &middot; `32k-region` &middot; `to-the-end`

</details>

### <a name="val-unmap"></a>`unmap`

```sml
val unmap : region -> unit
```

`unmap r` releases the operating-system mapping `r`.

Idempotent; subsequent data operations on `r` raise [`Closed`](#exn-closed).

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `idempotent`

</details>

### <a name="val-length"></a>`length`

```sml
val length : region -> int
```

`length r` is the mapped size of `r` in bytes.

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `mapped`

</details>

### <a name="val-writable"></a>`writable`

```sml
val writable : region -> bool
```

`writable r` is `true` if `r` was mapped with write permission.

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `false`

</details>

### <a name="val-read"></a>`read`

```sml
val read : region * int * int -> Word8Vector.vector
```

`read (r, off, len)` copies `len` bytes starting at byte offset `off` from `r`.

Raises [`Closed`](#exn-closed) if `r` was unmapped, or [`Subscript`](../sig/GENERAL.md#exn-subscript) if `off < 0`,
`len < 0`, or `off + len > length r`.

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `bounds` (raises)

</details>

### <a name="val-write"></a>`write`

```sml
val write : region * int * Word8Vector.vector -> unit
```

`write (r, off, bytes)` copies `bytes` into `r` starting at byte offset `off`.

Raises [`Closed`](#exn-closed) if `r` was unmapped, [`ReadOnly`](#exn-readonly) if `r` is read-only, or
[`Subscript`](../sig/GENERAL.md#exn-subscript) if `off < 0` or `off + Word8Vector.length bytes > length r`.

<details><summary>Tests (2)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `read-roundtrip` &middot; `bounds` (raises)

</details>

### <a name="val-load32"></a>`load32`

```sml
val load32 : region * int -> Word32.word
```

`load32 (r, off)` atomically loads a 32-bit native-endian word at `off`
with acquire memory ordering.

Raises [`Closed`](#exn-closed) if unmapped, [`Domain`](../sig/GENERAL.md#exn-domain) if `off mod 4 <> 0`, or [`Subscript`](../sig/GENERAL.md#exn-subscript)
if `off < 0` or `off + 4 > length r`.

<details><summary>Tests (2)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `unaligned` (raises) &middot; `bounds` (raises)

</details>

### <a name="val-store32"></a>`store32`

```sml
val store32 : region * int * Word32.word -> unit
```

`store32 (r, off, w)` atomically stores `w` at `off` in native endianness
with release memory ordering.

Raises [`Closed`](#exn-closed) if unmapped, [`ReadOnly`](#exn-readonly) if read-only, [`Domain`](../sig/GENERAL.md#exn-domain) if
`off mod 4 <> 0`, or [`Subscript`](../sig/GENERAL.md#exn-subscript) if `off < 0` or `off + 4 > length r`.

<details><summary>Tests (3)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `load32-atomic` &middot; `unaligned` (raises) &middot; `bounds` (raises)

</details>

### <a name="val-fence"></a>`fence`

```sml
val fence : unit -> unit
```

`fence ()` issues a full sequential-consistency memory barrier across
processes sharing mapped regions.

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `barrier`

</details>

### <a name="val-withregion"></a>`withRegion`

```sml
val withRegion : {fd : int, offset : Position.int, length : int, writable : bool}
                 -> (region -> 'a) -> 'a
```

`withRegion spec f` maps `spec`, evaluates `f r`, and unmaps `r` before
returning or re-raising.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withregion.fd"></a>`fd` | `int` |  |
| <a name="fld-withregion.offset"></a>`offset` | `Position.int` |  |
| <a name="fld-withregion.length"></a>`length` | `int` |  |
| <a name="fld-withregion.writable"></a>`writable` | `bool` |  |

<details><summary>Tests (1)</summary>

For `Shm`, in [tests/basis/shm.sml](../../../../tests/basis/shm.sml): `returns`

</details>

## See also

[`POSIX_IO`](../sig/POSIX_IO.md), [`POSIX_FILE_SYS`](../sig/POSIX_FILE_SYS.md), [`PTY`](../sig/PTY.md)

---

<sub>Generated by runedoc from lib/basis/shm\_sig.sml; do not edit.</sub>
