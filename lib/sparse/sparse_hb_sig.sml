(* Streaming Harwell-Boeing and Rutherford-Boeing (`.hb` / `.rb`) sparse
   matrix reader and writer with Fortran `I`/`E`/`D`/`F` format descriptors,
   pre-allocation resource limits, pointer/index validation, finite-input
   checks, and optional dense right-hand side support.

   External equivalents: SciPy hb_read and hb_write, Harwell-Boeing /
   Rutherford-Boeing format, Julia HarwellRutherfordBoeing.

   Area: Mathematics, time, and finance *)
signature SPARSE_HB =
sig
  (* Harwell-Boeing scalar value classification from `MXTYPE[0]`. *)
  datatype hb_value_type =
      HbReal     (* Real floating-point entries (`R`, `F64`). *)
    | HbComplex  (* Complex floating-point pairs (`C`, `C128`). *)
    | HbPattern  (* Structural pattern entries without values (`P`, `Bool`). *)
    | HbInteger  (* Signed integer entries (`I`, `I64`). *)

  (* Harwell-Boeing structural symmetry classification from `MXTYPE[1]`. *)
  datatype hb_symmetry =
      HbUnsymmetric  (* Square unsymmetric matrix (`U`). *)
    | HbSymmetric    (* Square symmetric matrix (`S`). *)
    | HbHermitian    (* Square Hermitian complex matrix (`H`). *)
    | HbSkew         (* Square skew-symmetric matrix (`Z`). *)
    | HbRectangular  (* General rectangular matrix (`R`). *)

  (* Parsed 4-line or 5-line Harwell-Boeing / Rutherford-Boeing header metadata. *)
  type header = {
    title : string,              (* Matrix title from line 1 (up to 72 characters). *)
    key : string,                (* Matrix identifier key from line 1 (up to 8 characters). *)
    valueType : hb_value_type,   (* Scalar value classification. *)
    symmetry : hb_symmetry,      (* Matrix symmetry classification. *)
    rows : int,                  (* Number of matrix rows (`NROW`). *)
    cols : int,                  (* Number of matrix columns (`NCOL`). *)
    nnz : int,                   (* Number of stored entries in the file (`NNZERO`). *)
    nrhs : int                   (* Number of right-hand side columns (`0` if absent). *)
  }

  (* `inspectSource lim src` reads and validates the 4-line/5-line Harwell-Boeing header in O(1) entry memory.

     Enforces `maxFormatBytes`, `maxDim`, `maxNnz`, Fortran format width bounds,
     and square shape for symmetric/Hermitian/skew matrices before allocating arrays.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, `NotSquare`,
     or `UnsupportedOperation`). *)
  val inspectSource : SparseError.limits -> ByteSource.source -> header

  (* `readSource lim {expandSymmetry} src` parses a Harwell-Boeing source into `{header, mat, rhs}`.

     Validates 1-based monotonic column pointers, in-bounds row indices, and
     finite scalar values, optionally expanding symmetric/Hermitian/skew triangles.

     Raises: `SparseError.SparseError` (`LimitExceeded`, `InvalidFormat`, `IndexOutOfBounds`,
     `NotSquare`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val readSource : SparseError.limits -> {expandSymmetry : bool} -> ByteSource.source -> {
    header : header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }

  (* `readFile lim {expandSymmetry} path` reads a Harwell-Boeing `.hb`/`.rb` file enforcing `lim`.

     Raises: `SparseError.SparseError` or `IO.Io` on file, format, limit, or non-finite value errors. *)
  val readFile : SparseError.limits -> {expandSymmetry : bool} -> string -> {
    header : header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }

  (* `writeSink {title, key, symmetry} (sink, mat, rhsOpt)` writes `mat` and optional `rhsOpt` in HB format.

     Emits assembled CSC storage with 1-based Fortran `(8I10)` pointers/indices
     and `(3E26.18)` or `(4I20)` numeric data.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `NotSquare`,
     `NotSymmetric`, `NotHermitian`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val writeSink : {title : string, key : string, symmetry : hb_symmetry} -> ByteSink.sink * DynSparse.t * DynTensor.t option -> unit

  (* `writeFile {title, key, symmetry} (path, mat, rhsOpt)` atomically writes HB output to `path`.

     Raises: `SparseError.SparseError` or `IO.Io` on write, dtype, symmetry, or non-finite errors. *)
  val writeFile : {title : string, key : string, symmetry : hb_symmetry} -> string * DynSparse.t * DynTensor.t option -> unit
end
