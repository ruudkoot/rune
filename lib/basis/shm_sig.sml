(* Shared memory-mapped file regions with atomic 32-bit word access and
   memory barriers, backing multi-process WAL-index (`-shm`) sharing.

   POSIX supplies `mmap`/`munmap` with `MAP_SHARED`; Windows supplies
   `CreateFileMappingW`/`MapViewOfFile`; freestanding builds (`sys_none`)
   report `OS.SysErr` with `ENOSYS`. Numeric file descriptors keep this
   extension independent of `Posix`'s abstract client types, as `Pty` does.
   A mapped region is an external resource: call `unmap` explicitly, and do
   not expect a mapping to survive saved-image restoration.

   Area: The runtime

   Status: extension

   Deviation: `SHM/not-in-the-specification`. Shared memory-mapped files and
   atomic word access are outside the Standard ML Basis Library specification;
   this structure is Rune's own extension and does not port to other SML
   compilers.

   See also: `POSIX_IO`, `POSIX_FILE_SYS`, `PTY` *)
signature SHM =
sig
  (* An owned memory-mapped region of an open file. *)
  type region

  (* What reading, writing, or atomically accessing an unmapped region raises. *)
  exception Closed

  (* What writing or storing into a read-only mapping raises. *)
  exception ReadOnly

  (* `map {fd, offset, length, writable}` maps `length` bytes of `fd` from
     `offset` into shared memory.

     `fd` is a numeric file descriptor (`SysWord.toInt o Posix.FileSys.fdToWord`).
     `length` must be positive and `offset` non-negative and page-aligned (or
     a multiple of 32768 for SQLite `-shm` regions); invalid arguments raise
     `Domain`. The region lies within the file: `OS.SysErr` (`EINVAL`) if the
     file is shorter than `offset + length` bytes, which
     `Posix.FileSys.ftruncate` makes it first. Raises `OS.SysErr` too if the
     mapping fails or the backend is unavailable (`ENOSYS`).

     Limitation: `Shm.map/file-cut-afterwards`. A file that is made shorter
     while a region of it is mapped leaves part of the region without
     anything behind it, and what touches that part ends the program with the
     system's signal (SIGBUS) and no exception, as a program in C would end.
     Windows does not let a mapped file be cut. *)
  val map : {fd : int, offset : Position.int, length : int, writable : bool} -> region

  (* `unmap r` releases the operating-system mapping `r`.

     Idempotent; subsequent data operations on `r` raise `Closed`. *)
  val unmap : region -> unit

  (* `length r` is the mapped size of `r` in bytes. *)
  val length : region -> int

  (* `writable r` is `true` if `r` was mapped with write permission. *)
  val writable : region -> bool

  (* `read (r, off, len)` copies `len` bytes starting at byte offset `off` from `r`.

     Raises `Closed` if `r` was unmapped, or `Subscript` if `off < 0`,
     `len < 0`, or `off + len > length r`. *)
  val read : region * int * int -> Word8Vector.vector

  (* `write (r, off, bytes)` copies `bytes` into `r` starting at byte offset `off`.

     Raises `Closed` if `r` was unmapped, `ReadOnly` if `r` is read-only, or
     `Subscript` if `off < 0` or `off + Word8Vector.length bytes > length r`. *)
  val write : region * int * Word8Vector.vector -> unit

  (* `load32 (r, off)` atomically loads a 32-bit native-endian word at `off`
     with acquire memory ordering.

     Raises `Closed` if unmapped, `Domain` if `off mod 4 <> 0`, or `Subscript`
     if `off < 0` or `off + 4 > length r`. *)
  val load32 : region * int -> Word32.word

  (* `store32 (r, off, w)` atomically stores `w` at `off` in native endianness
     with release memory ordering.

     Raises `Closed` if unmapped, `ReadOnly` if read-only, `Domain` if
     `off mod 4 <> 0`, or `Subscript` if `off < 0` or `off + 4 > length r`. *)
  val store32 : region * int * Word32.word -> unit

  (* `fence ()` issues a full sequential-consistency memory barrier across
     processes sharing mapped regions. *)
  val fence : unit -> unit

  (* `withRegion spec f` maps `spec`, evaluates `f r`, and unmaps `r` before
     returning or re-raising. *)
  val withRegion : {fd : int, offset : Position.int, length : int, writable : bool}
                   -> (region -> 'a) -> 'a
end
