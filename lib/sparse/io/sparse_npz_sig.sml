(* SciPy-compatible `.npz` sparse matrix and N-D sparse tensor archive codec
   built directly over `lib/zip` and `TensorNpy`, with zero-decompression
   header inspection and pre-allocation bomb limits.

   External equivalents: SciPy save_npz and load_npz, NumPy NPZ format.

   Area: Mathematics, time, and finance *)
signature SPARSE_NPZ =
sig
  (* Metadata header extracted from a sparse `.npz` archive without decompressing array payloads. *)
  type header = {
    format : string,     (* Format tag (`"csr"`, `"csc"`, `"coo"`, `"bsr"`, `"dia"`, `"sparse_tensor_coo"`, or `"sparse_tensor_csf"`). *)
    shape : int list,    (* Matrix or tensor dimension extents. *)
    nnz : int,           (* Stored entry or element count inferred from header metadata. *)
    dtypeName : string   (* Canonical scalar dtype name (e.g. `"float64"`, `"complex128"`). *)
  }

  (* `inspectHeader lim bytes` inspects `.npz` metadata enforcing `lim` without decompressing data or index payloads.

     Raises: `SparseError.SparseError` (`InvalidFormat`, `InvalidDtype`, or `LimitExceeded`). *)
  val inspectHeader : SparseError.limits -> Word8Vector.vector -> header

  (* `decode lim bytes` decodes a SciPy-compatible sparse `.npz` buffer into `DynSparse.t`.

     Accepts CSR, CSC, COO, BSR (`[nblocks, br, bc]` array data), and DIA formats
     with `<i4` or `<i8` index and shape arrays while preserving explicit zeros.

     Raises: `SparseError.SparseError` (`InvalidFormat`, `InvalidDtype`, `DimensionMismatch`,
     `IndexOutOfBounds`, or `LimitExceeded`). *)
  val decode : SparseError.limits -> Word8Vector.vector -> DynSparse.t

  (* `encode {compress} dyn` serializes `dyn` into a SciPy-compatible `.npz` byte vector.

     Uses Deflate when `compress = true` and Store otherwise. Converts `Bsc` to
     `Csc` before serialization.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `InvalidFormat`) for exact/boxed dtypes. *)
  val encode : {compress : bool} -> DynSparse.t -> Word8Vector.vector

  (* `readFile lim path` reads and decodes a sparse `.npz` file at `path` enforcing `lim`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, format, or limit errors. *)
  val readFile : SparseError.limits -> string -> DynSparse.t

  (* `writeFile {compress} (path, dyn)` writes `dyn` as a SciPy-compatible `.npz` file at `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write or dtype errors. *)
  val writeFile : {compress : bool} -> string * DynSparse.t -> unit

  (* `encodeTensor {compress} t` serializes an N-D `SparseTensor.t` (`Coo` or `Csf`) into `.npz` bytes.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `InvalidFormat`) for exact/boxed dtypes. *)
  val encodeTensor : {compress : bool} -> 'a SparseTensor.t -> Word8Vector.vector

  (* `decodeTensor lim dt bytes` decodes an N-D sparse tensor `.npz` archive and checks dtype `dt`.

     Raises: `SparseError.SparseError` (`InvalidFormat`, `InvalidDtype`, `DimensionMismatch`,
     `IndexOutOfBounds`, or `LimitExceeded`). *)
  val decodeTensor : SparseError.limits -> 'a TensorDtype.dtype -> Word8Vector.vector -> 'a SparseTensor.t
end
