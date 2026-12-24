(* Streaming 1-based FROSTT `.tns` sparse tensor reader and writer with
   pre-allocation resource limits (`maxFormatBytes`, `maxTensorRank`,
   `maxDim`, `maxNnz`) and finite-input validation.

   External equivalents: FROSTT `.tns` tensor format, SPLATT / TACO `.tns`
   readers.

   Area: Mathematics, time, and finance *)
signature SPARSE_TNS =
sig
  (* Metadata header inferred from streaming a FROSTT `.tns` file. *)
  type header = {
    rank : int,      (* Number of tensor modes (`0` if the file has no data lines). *)
    shape : int list, (* Per-mode maximum 1-based coordinate extents. *)
    nnz : int        (* Total number of coordinate-value entries. *)
  }

  (* `inspectSource lim src` streams `.tns` lines in O(1) entry memory to return `header`.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, or `IndexOutOfBounds`). *)
  val inspectSource : SparseError.limits -> ByteSource.source -> header

  (* `readSource lim dt {shape} src` streams a `.tns` source into a canonical `SparseTensor.t`.

     When `shape` is `NONE`, mode extents are inferred from maximum 1-based coordinates.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, `IndexOutOfBounds`, `NonFiniteInput`, or `InvalidDtype`). *)
  val readSource : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> ByteSource.source -> 'a SparseTensor.t

  (* `readFile lim dt {shape} path` reads a `.tns` file enforcing limits `lim`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, format, limit, or non-finite value errors. *)
  val readFile : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> string -> 'a SparseTensor.t

  (* `writeSink (sink, t)` writes sparse tensor `t` in 1-based FROSTT `.tns` text format to `sink`.

     Raises: `SparseError.SparseError` (`InvalidFormat` or `NonFiniteInput`). *)
  val writeSink : ByteSink.sink * 'a SparseTensor.t -> unit

  (* `writeFile (path, t)` atomically writes sparse tensor `t` in 1-based FROSTT `.tns` format to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, format, or non-finite value errors. *)
  val writeFile : string * 'a SparseTensor.t -> unit
end
