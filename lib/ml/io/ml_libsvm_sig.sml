(* Constant-memory streaming LIBSVM sparse dataset reader/writer and official
   `svm-train` `.model` text codec (`MlSvm.svc_model` and `MlSvm.svr_model`).

   1-based strictly ascending positive feature indices in LIBSVM text files
   translate to 0-based `SparseLinAlg.csr_mat` column indices on read and back
   to 1-based indices on write.

   External equivalents: `LIBSVM` (`svm-train`/`svm-predict`), scikit-learn
   sklearn.datasets.load_svmlight_file / dump_svmlight_file.

   Area: Machine learning, NLP, and vision *)
signature ML_LIBSVM =
sig
  (* `readSparseSource lim src` streams a LIBSVM sparse dataset from `src` in bounded memory.

     Translates 1-based feature indices to 0-based `SparseLinAlg.csr_mat`
     columns while enforcing `lim` pre-allocation bounds (`maxBytes`,
     `maxSamples`, `maxFeatures`).

     Raises: `MlError.MlError` on invalid syntax, non-positive or non-increasing indices, exceeded limits, or empty data, or `IO.Io` on read error. *)
  val readSparseSource : MlError.limits -> ByteSource.source -> {
    x : SparseLinAlg.csr_mat,
    y : Tensor.f64,
    nFeatures : int
  }

  (* `readSparseFile lim path` streams a LIBSVM sparse dataset from `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized data, or `IO.Io` if `path` cannot be opened. *)
  val readSparseFile : MlError.limits -> string -> {
    x : SparseLinAlg.csr_mat,
    y : Tensor.f64,
    nFeatures : int
  }

  (* `writeSparseFile (path, {x, y})` atomically writes sparse matrix `x` and 1-D targets `y` in LIBSVM text format.

     Raises: `MlError.MlError` on shape mismatch, empty data, or non-finite values, or `IO.Io` if `path` cannot be written. *)
  val writeSparseFile : string * {x : SparseLinAlg.csr_mat, y : Tensor.f64} -> unit

  (* `encodeSvcModel model` serializes `model` in official LIBSVM `svm-train` `.model` text format.

     Raises: `MlError.MlError` if `model` cannot be serialized. *)
  val encodeSvcModel : MlSvm.svc_model -> string

  (* `decodeSvcModel lim text` parses a LIBSVM `.model` string under `lim` and reconstructs `MlSvm.svc_model`.

     Raises: `MlError.MlError` on malformed header/SV lines, non-increasing indices, exceeded limits, or unsupported `svm_type`. *)
  val decodeSvcModel : MlError.limits -> string -> MlSvm.svc_model

  (* `encodeSvrModel model` serializes `model` in official LIBSVM `epsilon_svr` `.model` text format.

     Raises: `MlError.MlError` if `model` cannot be serialized. *)
  val encodeSvrModel : MlSvm.svr_model -> string

  (* `decodeSvrModel lim text` parses a LIBSVM `epsilon_svr` `.model` string under `lim` and reconstructs `MlSvm.svr_model`.

     Raises: `MlError.MlError` on malformed header/SV lines, non-increasing indices, exceeded limits, or unsupported `svm_type`. *)
  val decodeSvrModel : MlError.limits -> string -> MlSvm.svr_model

  (* `readSvcModelFile lim path` reads and decodes a LIBSVM SVC `.model` file from `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readSvcModelFile : MlError.limits -> string -> MlSvm.svc_model

  (* `writeSvcModelFile (path, model)` atomically encodes and writes `model` in LIBSVM `.model` format to `path`.

     Raises: `MlError.MlError` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeSvcModelFile : string * MlSvm.svc_model -> unit

  (* `readSvrModelFile lim path` reads and decodes a LIBSVM SVR `.model` file from `path` under `lim`.

     Raises: `MlError.MlError` on invalid or oversized input, or `IO.Io` if `path` cannot be opened. *)
  val readSvrModelFile : MlError.limits -> string -> MlSvm.svr_model

  (* `writeSvrModelFile (path, model)` atomically encodes and writes `model` in LIBSVM `.model` format to `path`.

     Raises: `MlError.MlError` on serialization failure, or `IO.Io` if `path` cannot be written. *)
  val writeSvrModelFile : string * MlSvm.svr_model -> unit
end
