(* Pure-SML NumPy `.npy` v1.0/v2.0/v3.0 codec with pre-allocation resource
   bomb protection, big/little-endian byte swapping, and C/Fortran order
   preservation across all 15 unboxed dtypes.

   Equivalents: NumPy `numpy.save` / `numpy.load` / `numpy.lib.format`.

   Area: Numerical computing and statistics *)
signature TENSOR_NPY =
sig
  (* Parsed `.npy` header metadata without allocating payload data. *)
  type header = {
    version : int * int,
    dtype : TensorDtype.dtype_id,
    fortranOrder : bool,
    byteOrder : Binary.order,
    shape : int list,
    dataOffset : IntInf.int,
    dataBytes : IntInf.int
  }

  (* `inspectHeader lim bytes` parses and validates the `.npy` header of `bytes`.

     Enforces `lim` (`maxHeaderBytes`, `maxRank`, `maxElements`, `maxBytes`)
     and checks payload completeness without copying tensor data.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val inspectHeader : TensorError.limits -> Word8Vector.vector -> header

  (* `inspectSource lim src` inspects the `.npy` header from `src` in O(header) memory.

     Reads only the preamble and header dictionary from `src` without loading
     payload bytes.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val inspectSource : TensorError.limits -> ByteSource.source -> header

  (* `decode lim bytes` parses an `.npy` payload from `bytes` into a `DynTensor.t`.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val decode : TensorError.limits -> Word8Vector.vector -> DynTensor.t

  (* `decodeAs lim dt bytes` decodes `bytes` and validates that its dtype matches `dt`.

     Raises: `TensorError` with `DtypeMismatch`, `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val decodeAs : TensorError.limits -> 'a TensorDtype.dtype -> Word8Vector.vector -> 'a Tensor.t

  (* `encode dyn` serializes unboxed `dyn` as a NumPy `.npy` byte vector.

     Raises: `TensorError` with `UnsupportedDtype` for `IntInf`, `Rational`, or `Boxed`. *)
  val encode : DynTensor.t -> Word8Vector.vector

  (* `encodeTyped t` serializes statically-typed unboxed tensor `t` as `.npy` bytes.

     Raises: `TensorError` with `UnsupportedDtype` for boxed dtypes. *)
  val encodeTyped : 'a Tensor.t -> Word8Vector.vector

  (* `readFile lim path` reads and decodes an `.npy` file at `path` under limits `lim`.

     Raises: `TensorError` or `IO.Io` if the file cannot be opened. *)
  val readFile : TensorError.limits -> string -> DynTensor.t

  (* `writeFile (path, dyn)` encodes and writes `dyn` to `.npy` file `path`.

     Raises: `TensorError` or `IO.Io` if the file cannot be written. *)
  val writeFile : string * DynTensor.t -> unit

  (* `readSource lim src` reads and decodes an `.npy` stream from `src` under `lim`.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val readSource : TensorError.limits -> ByteSource.source -> DynTensor.t

  (* `writeSink (sink, dyn)` encodes and writes `dyn` in `.npy` format into `sink`.

     Raises: `TensorError` with `UnsupportedDtype` for boxed dtypes. *)
  val writeSink : ByteSink.sink * DynTensor.t -> unit
end
