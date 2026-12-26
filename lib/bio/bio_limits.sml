(* Pre-allocation and streaming resource caps for lib/bio parsers and engines.

   Implements: BIO_LIMITS *)
structure BioLimits :> BIO_LIMITS =
struct
  type limits = {
    maxSequenceBytes : IntInf.int option,
    maxRecordBytes : IntInf.int option,
    maxLineBytes : int option,
    maxHeaderBytes : IntInf.int option,
    maxBgzfDecompressedBytes : IntInf.int option,
    maxCramSliceRecords : int option,
    maxIndexBins : int option,
    maxTreeDepth : int option,
    maxAlignmentCells : IntInf.int option,
    maxBigWigZoomLevels : int option,
    maxAuxTags : int option
  }

  type t = limits

  local
    fun mib (n : int) : IntInf.int =
      IntInf.* (IntInf.fromInt n, IntInf.fromInt 1048576)
  in
    val defaultLimits : limits = {
      maxSequenceBytes = SOME (mib 512),
      maxRecordBytes = SOME (mib 64),
      maxLineBytes = SOME 16777216,
      maxHeaderBytes = SOME (mib 64),
      maxBgzfDecompressedBytes = SOME (mib 1024),
      maxCramSliceRecords = SOME 1000000,
      maxIndexBins = SOME 1000000,
      maxTreeDepth = SOME 4096,
      maxAlignmentCells = SOME (IntInf.fromInt 100000000),
      maxBigWigZoomLevels = SOME 64,
      maxAuxTags = SOME 4096
    }

    val strictLimits : limits = {
      maxSequenceBytes = SOME (mib 64),
      maxRecordBytes = SOME (mib 8),
      maxLineBytes = SOME 1048576,
      maxHeaderBytes = SOME (mib 4),
      maxBgzfDecompressedBytes = SOME (mib 64),
      maxCramSliceRecords = SOME 100000,
      maxIndexBins = SOME 100000,
      maxTreeDepth = SOME 512,
      maxAlignmentCells = SOME (IntInf.fromInt 10000000),
      maxBigWigZoomLevels = SOME 16,
      maxAuxTags = SOME 256
    }
  end

  val default : t = defaultLimits
  val strict : t = strictLimits

  val unlimited : limits = {
    maxSequenceBytes = NONE,
    maxRecordBytes = NONE,
    maxLineBytes = NONE,
    maxHeaderBytes = NONE,
    maxBgzfDecompressedBytes = NONE,
    maxCramSliceRecords = NONE,
    maxIndexBins = NONE,
    maxTreeDepth = NONE,
    maxAlignmentCells = NONE,
    maxBigWigZoomLevels = NONE,
    maxAuxTags = NONE
  }

  fun checkIntOpt (name : string, NONE) = ()
    | checkIntOpt (name : string, SOME n) =
        if n <= 0 then
          BioError.fail {
            kind = BioError.InvalidArgument,
            code = "INVALID_LIMIT",
            message = "BioLimits." ^ name ^ " must be positive, got " ^ Int.toString n,
            source = NONE,
            line = NONE,
            offset = NONE
          }
        else ()

  fun checkIntInfOpt (name : string, NONE) = ()
    | checkIntInfOpt (name : string, SOME n) =
        if IntInf.<= (n, IntInf.fromInt 0) then
          BioError.fail {
            kind = BioError.InvalidArgument,
            code = "INVALID_LIMIT",
            message = "BioLimits." ^ name ^ " must be positive, got " ^ IntInf.toString n,
            source = NONE,
            line = NONE,
            offset = NONE
          }
        else ()

  fun validate (lim : limits) : unit =
    (checkIntInfOpt ("maxSequenceBytes", #maxSequenceBytes lim);
     checkIntInfOpt ("maxRecordBytes", #maxRecordBytes lim);
     checkIntOpt ("maxLineBytes", #maxLineBytes lim);
     checkIntInfOpt ("maxHeaderBytes", #maxHeaderBytes lim);
     checkIntInfOpt ("maxBgzfDecompressedBytes", #maxBgzfDecompressedBytes lim);
     checkIntOpt ("maxCramSliceRecords", #maxCramSliceRecords lim);
     checkIntOpt ("maxIndexBins", #maxIndexBins lim);
     checkIntOpt ("maxTreeDepth", #maxTreeDepth lim);
     checkIntInfOpt ("maxAlignmentCells", #maxAlignmentCells lim);
     checkIntOpt ("maxBigWigZoomLevels", #maxBigWigZoomLevels lim);
     checkIntOpt ("maxAuxTags", #maxAuxTags lim))
end
