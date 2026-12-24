(* Streaming Gzip and Zstandard compressed Matrix Market (`.mtx.gz`/`.mtx.zst`),
   Harwell-Boeing (`.hb.gz`), and FROSTT (`.tns.gz`/`.tns.zst`) sparse matrix
   and tensor readers and writers with decompressed-byte bomb limits.

   Area: Mathematics, time, and finance *)
signature SPARSE_COMPRESS_IO =
sig
  (* `readMtxGzip lim {expandSymmetry} path` streams and decompresses a `.mtx.gz` file enforcing `lim`.

     Enforces `#maxFormatBytes lim` on the decompressed byte stream before parsing.

     Raises: `SparseError.SparseError` or `IO.Io` on file, compression, limit, format, or non-finite errors. *)
  val readMtxGzip : SparseError.limits -> {expandSymmetry : bool} -> string -> SparseMtx.header * DynSparse.t

  (* `writeMtxGzip {symmetry, comments} (path, dyn)` writes `dyn` as Gzip-compressed Matrix Market to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, dtype, symmetry, or non-finite errors. *)
  val writeMtxGzip : {symmetry : SparseMtx.mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit

  (* `readMtxZstd lim {expandSymmetry} path` streams and decompresses a `.mtx.zst` file enforcing `lim`.

     Enforces `#maxFormatBytes lim` on the decompressed byte stream before parsing.

     Raises: `SparseError.SparseError` or `IO.Io` on file, compression, limit, format, or non-finite errors. *)
  val readMtxZstd : SparseError.limits -> {expandSymmetry : bool} -> string -> SparseMtx.header * DynSparse.t

  (* `writeMtxZstd {symmetry, comments} (path, dyn)` writes `dyn` as Zstandard-compressed Matrix Market to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, dtype, symmetry, or non-finite errors. *)
  val writeMtxZstd : {symmetry : SparseMtx.mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit

  (* `readHbGzip lim {expandSymmetry} path` streams and decompresses a `.hb.gz` file enforcing `lim`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, compression, limit, format, or non-finite errors. *)
  val readHbGzip : SparseError.limits -> {expandSymmetry : bool} -> string -> {
    header : SparseHb.header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }

  (* `writeHbGzip {title, key, symmetry} (path, dyn, rhsOpt)` writes Gzip-compressed Harwell-Boeing output to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, dtype, symmetry, or non-finite errors. *)
  val writeHbGzip : {title : string, key : string, symmetry : SparseHb.hb_symmetry} -> string * DynSparse.t * DynTensor.t option -> unit

  (* `readTnsGzip lim dt {shape} path` streams and decompresses a `.tns.gz` file into a canonical `SparseTensor.t`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, compression, limit, format, or non-finite errors. *)
  val readTnsGzip : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> string -> 'a SparseTensor.t

  (* `writeTnsGzip (path, t)` writes `t` as Gzip-compressed FROSTT `.tns.gz` to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, format, or non-finite errors. *)
  val writeTnsGzip : string * 'a SparseTensor.t -> unit

  (* `readTnsZstd lim dt {shape} path` streams and decompresses a `.tns.zst` file into a canonical `SparseTensor.t`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, compression, limit, format, or non-finite errors. *)
  val readTnsZstd : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> string -> 'a SparseTensor.t

  (* `writeTnsZstd (path, t)` writes `t` as Zstandard-compressed FROSTT `.tns.zst` to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, format, or non-finite errors. *)
  val writeTnsZstd : string * 'a SparseTensor.t -> unit

  (* `readAuto lim {expandSymmetry} path` dispatches by file extension to read `.mtx`, `.mtx.gz`, `.mtx.zst`, `.hb`, `.hb.gz`, `.rb`, `.rb.gz`, or `.npz`.

     Raises: `SparseError.SparseError` or `IO.Io` on unsupported extensions, limits, or format errors. *)
  val readAuto : SparseError.limits -> {expandSymmetry : bool} -> string -> DynSparse.t
end
