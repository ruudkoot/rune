(* Structured error diagnostics and unified pre-allocation DoS resource limits
   shared across `lib/astro`, `lib/astro/plot`, and `lib/astro/relation`.

   Area: Science and engineering *)
signature ASTRO_ERROR =
sig
  (* ---- Error Categories ---- *)

  (* Structured failure classification carried by `AstroError`. *)
  datatype code =
      InvalidArgument     (* Non-finite, out-of-domain, or inconsistent caller input. *)
    | OutOfRange          (* Coordinate, pixel index, HDU index, epoch, or table row out of bounds. *)
    | SingularTransform   (* Non-invertible WCS projection, Jacobian, or coordinate matrix. *)
    | ConvergenceFailure  (* Iterative solver (Kepler, Lambert, WCS inverse, PSF fit, or zAtValue) did not converge. *)
    | FormatError         (* Malformed FITS, SPK/DAF, JPL DE, IERS EOP, TLE/OMM, VOTable, MOC, or region syntax. *)
    | ChecksumMismatch    (* Invalid FITS CHECKSUM/DATASUM or TLE modulo-10 checksum. *)
    | LimitExceeded       (* Input exceeded a configured `limits` memory, dimension, or iteration cap. *)
    | UnsupportedFeature  (* Unrecognized FITS extension, SPK data type, WCS projection, or schema version. *)
    | MissingData         (* Required EOP epoch, SPK body segment, header keyword, or column is absent. *)
    | IoError             (* Underlying `ByteSource` / `ByteSink` or file-system read/write failure. *)
    | SolveFailure        (* Blind plate solver could not find a verified astrometric match. *)

  (* Raised on invalid astronomical inputs, malformed files, convergence failures, or limit breaches. *)
  exception AstroError of {
    code : code,
    context : string,
    message : string
  }

  (* ---- Pre-Allocation & Parsing Resource Limits ---- *)

  (* Bounded DoS limits enforced before bulk allocation across all parsers and solvers. *)
  type limits = {
    maxFileBytes : IntInf.int,     (* Maximum total byte length read into memory (`default: 512 MiB`). *)
    maxHeaderCards : int,          (* Maximum 80-byte FITS header cards per HDU (`default: 65536`). *)
    maxHdus : int,                 (* Maximum HDUs inspected or loaded per FITS file (`default: 4096`). *)
    maxAxes : int,                 (* Maximum FITS array rank `NAXIS` (`default: 16`). *)
    maxElements : IntInf.int,      (* Maximum array elements materialized in one `FitsArray.t` (`default: 67108864`). *)
    maxHeapBytes : IntInf.int,     (* Maximum FITS `BINTABLE` VLA heap bytes (`default: 128 MiB`). *)
    maxTileBytes : int,            (* Maximum uncompressed single FITS tile byte size (`default: 32 MiB`). *)
    maxTableRows : int,            (* Maximum rows materialized in one `FitsTable.t` or VOTable (`default: 2000000`). *)
    maxTableCols : int,            (* Maximum columns in one FITS or VOTable (`default: 2048`). *)
    maxSpkSegments : int,          (* Maximum SPK/DAF segments indexed per kernel (`default: 16384`). *)
    maxMocRanges : int,            (* Maximum disjoint intervals in one `AstroMoc` (`default: 2000000`). *)
    maxSources : int,              (* Maximum detected sources or plate-solve catalog stars (`default: 500000`). *)
    maxXmlDepth : int              (* Maximum nesting depth for VOTable / OMM XML parsing (`default: 128`). *)
  }

  (* Production default limits suitable for observatory images, catalogs, and JPL kernels. *)
  val defaultLimits : limits

  (* Tight limits suitable for untrusted network or multi-tenant file inspection (`16 MiB` caps). *)
  val strictLimits : limits

  (* `codeToString c` formats error code `c` as an uppercase ASCII identifier. *)
  val codeToString : code -> string

  (* `format {code, context, message}` renders a concise diagnostic line for logs and errors. *)
  val format : {code : code, context : string, message : string} -> string

  (* `validateLimits lim` raises `AstroError` (`InvalidArgument`) if any bound in `lim` is non-positive. *)
  val validateLimits : limits -> unit
end
