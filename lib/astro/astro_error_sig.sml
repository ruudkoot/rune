(* Structured error diagnostics shared across `lib/astro`, `lib/astro/io`,
   `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`, and
   `lib/astro/relation`.

   Area: Science and engineering

   Equivalents: Astropy `astropy.utils.exceptions.AstropyError`; ERFA/SOFA status codes.

   See also: `ASTRO_LIMITS` *)
signature ASTRO_ERROR =
sig
  (* ---- Error Categories ---- *)

  (* Structured failure classification carried by `Error`. *)
  datatype error_code =
      InvalidArgument     (* Non-finite, out-of-domain, or inconsistent caller input. *)
    | OutOfRange          (* Coordinate, pixel index, HDU index, epoch, or table row out of bounds. *)
    | SingularTransform   (* Non-invertible WCS projection, Jacobian, or coordinate matrix. *)
    | ConvergenceFailure  (* Iterative solver (Kepler, Lambert, WCS inverse, PSF fit, or zAtValue) did not converge. *)
    | FormatError         (* Malformed FITS, SPK/DAF, JPL DE, IERS EOP, TLE/OMM, VOTable, MOC, or region syntax. *)
    | ChecksumMismatch    (* Invalid FITS CHECKSUM/DATASUM or TLE modulo-10 checksum. *)
    | LimitExceeded       (* Input exceeded a configured `AstroLimits.t` memory, dimension, or iteration cap. *)
    | UnsupportedFeature  (* Unrecognized FITS extension, SPK data type, WCS projection, or schema version. *)
    | MissingData         (* Required EOP epoch, SPK body segment, header keyword, or column is absent. *)
    | IoError             (* Underlying `ByteSource` / `ByteSink` or file-system read/write failure. *)
    | SolveFailure        (* Blind plate solver could not find a verified astrometric match. *)

  (* Backwards-compatible alias for `error_code`. *)
  type code = error_code

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {
    code : error_code,
    context : string,
    message : string
  }

  (* Raised on invalid astronomical inputs, malformed files, convergence failures, or limit breaches. *)
  exception Error of info

  (* `codeToString c` formats error code `c` as an uppercase ASCII identifier. *)
  val codeToString : error_code -> string

  (* `format info` renders a concise diagnostic line for logs and errors. *)
  val format : info -> string

  (* `fail (c, msg)` raises `Error {code = c, context = "", message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
