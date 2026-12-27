(* Pure-SML multi-array NumPy `.npz` archive reader and writer backed by
   `lib/zip` with ZIP-bomb and shape-overflow pre-allocation protection.

   Equivalents: NumPy `numpy.savez` / `numpy.savez_compressed` / `numpy.load`.

   Area: Numerical computing and statistics *)
signature TENSOR_NPZ =
sig
  (* `listNames lim bytes` returns the logical array names stored in `.npz` archive `bytes`.

     Strips trailing `".npy"` suffixes matching NumPy's NpzFile.files convention
     while enforcing `lim` without decompressing array payloads.

     Raises: `TensorError` with `InvalidFormat` or `LimitExceeded`. *)
  val listNames : TensorError.limits -> Word8Vector.vector -> string list

  (* `decode lim bytes` reads all tensors from `.npz` archive `bytes` under limits `lim`.

     Enforces `maxEntries`, `maxBytes`, `maxElements`, and `maxRank` across
     archive entries before decompressing or allocating array payloads.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val decode : TensorError.limits -> Word8Vector.vector -> (string * DynTensor.t) list

  (* `encode {compress} namedTensors` serializes `namedTensors` into `.npz` archive bytes.

     Uses Deflate when `compress` is `true` and Store otherwise.

     Raises: `TensorError` with `InvalidFormat` or `UnsupportedDtype`. *)
  val encode : {compress : bool} -> (string * DynTensor.t) list -> Word8Vector.vector

  (* `readFile lim path` reads and decodes `.npz` archive `path` under limits `lim`.

     Raises: `TensorError` or `IO.Io` if the file cannot be opened. *)
  val readFile : TensorError.limits -> string -> (string * DynTensor.t) list

  (* `writeFile {compress} (path, namedTensors)` writes `.npz` archive `namedTensors` to `path`.

     Raises: `TensorError` or `IO.Io` if the file cannot be written. *)
  val writeFile : {compress : bool} -> string * (string * DynTensor.t) list -> unit
end
