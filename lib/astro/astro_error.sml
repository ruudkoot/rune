(* Structured error diagnostics and unified pre-allocation DoS resource limits.

   Implements: ASTRO_ERROR *)
structure AstroError :> ASTRO_ERROR =
struct
  datatype code =
      InvalidArgument
    | OutOfRange
    | SingularTransform
    | ConvergenceFailure
    | FormatError
    | ChecksumMismatch
    | LimitExceeded
    | UnsupportedFeature
    | MissingData
    | IoError
    | SolveFailure

  exception AstroError of {
    code : code,
    context : string,
    message : string
  }

  type limits = {
    maxFileBytes : IntInf.int,
    maxHeaderCards : int,
    maxHdus : int,
    maxAxes : int,
    maxElements : IntInf.int,
    maxHeapBytes : IntInf.int,
    maxTileBytes : int,
    maxTableRows : int,
    maxTableCols : int,
    maxSpkSegments : int,
    maxMocRanges : int,
    maxSources : int,
    maxXmlDepth : int
  }

  val defaultLimits : limits = {
    maxFileBytes = 512 * 1024 * 1024,
    maxHeaderCards = 65536,
    maxHdus = 4096,
    maxAxes = 16,
    maxElements = 67108864,
    maxHeapBytes = 128 * 1024 * 1024,
    maxTileBytes = 32 * 1024 * 1024,
    maxTableRows = 2000000,
    maxTableCols = 2048,
    maxSpkSegments = 16384,
    maxMocRanges = 2000000,
    maxSources = 500000,
    maxXmlDepth = 128
  }

  val strictLimits : limits = {
    maxFileBytes = 16 * 1024 * 1024,
    maxHeaderCards = 4096,
    maxHdus = 256,
    maxAxes = 8,
    maxElements = 4194304,
    maxHeapBytes = 16 * 1024 * 1024,
    maxTileBytes = 8 * 1024 * 1024,
    maxTableRows = 100000,
    maxTableCols = 512,
    maxSpkSegments = 1024,
    maxMocRanges = 100000,
    maxSources = 50000,
    maxXmlDepth = 64
  }

  fun codeToString c =
    case c of
      InvalidArgument => "INVALID_ARGUMENT"
    | OutOfRange => "OUT_OF_RANGE"
    | SingularTransform => "SINGULAR_TRANSFORM"
    | ConvergenceFailure => "CONVERGENCE_FAILURE"
    | FormatError => "FORMAT_ERROR"
    | ChecksumMismatch => "CHECKSUM_MISMATCH"
    | LimitExceeded => "LIMIT_EXCEEDED"
    | UnsupportedFeature => "UNSUPPORTED_FEATURE"
    | MissingData => "MISSING_DATA"
    | IoError => "IO_ERROR"
    | SolveFailure => "SOLVE_FAILURE"

  fun format {code, context, message} =
    let
      val tag = codeToString code
    in
      if context = "" then tag ^ ": " ^ message
      else tag ^ " [" ^ context ^ "]: " ^ message
    end

  fun validateLimits (lim : limits) =
    let
      fun checkInt (name, v) =
        if v <= 0 then
          raise AstroError {
            code = InvalidArgument,
            context = "AstroError.validateLimits",
            message = name ^ " must be positive"
          }
        else ()
      fun checkInf (name, v : IntInf.int) =
        if v <= 0 then
          raise AstroError {
            code = InvalidArgument,
            context = "AstroError.validateLimits",
            message = name ^ " must be positive"
          }
        else ()
    in
      checkInf ("maxFileBytes", #maxFileBytes lim);
      checkInt ("maxHeaderCards", #maxHeaderCards lim);
      checkInt ("maxHdus", #maxHdus lim);
      checkInt ("maxAxes", #maxAxes lim);
      checkInf ("maxElements", #maxElements lim);
      checkInf ("maxHeapBytes", #maxHeapBytes lim);
      checkInt ("maxTileBytes", #maxTileBytes lim);
      checkInt ("maxTableRows", #maxTableRows lim);
      checkInt ("maxTableCols", #maxTableCols lim);
      checkInt ("maxSpkSegments", #maxSpkSegments lim);
      checkInt ("maxMocRanges", #maxMocRanges lim);
      checkInt ("maxSources", #maxSources lim);
      checkInt ("maxXmlDepth", #maxXmlDepth lim)
    end
end
