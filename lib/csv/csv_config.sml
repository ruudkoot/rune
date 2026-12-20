(* Configuration and resource-limit presets for RFC 4180 CSV and TSV parsing.

   Implements: CSV_CONFIG *)
structure CsvConfig :> CSV_CONFIG =
struct
  type limits = {
    maxRows : int,
    maxFields : int,
    maxCellBytes : int,
    maxInputBytes : IntInf.int
  }

  type config = {
    delim : char,
    quote : char,
    hasHeader : bool,
    trimWhitespace : bool,
    missingTokens : string list,
    limits : limits
  }

  val oneMiB : IntInf.int = IntInf.fromInt 1048576

  val defaultLimits : limits = {
    maxRows = 1000000,
    maxFields = 4096,
    maxCellBytes = 1048576,
    maxInputBytes = IntInf.* (IntInf.fromInt 128, oneMiB)
  }

  val strictLimits : limits = {
    maxRows = 100000,
    maxFields = 512,
    maxCellBytes = 65536,
    maxInputBytes = IntInf.* (IntInf.fromInt 16, oneMiB)
  }

  val defaultMissing : string list = ["", "NA", "N/A", "null", "NULL", "NaN"]

  val defaultConfig : config = {
    delim = #",",
    quote = #"\"",
    hasHeader = true,
    trimWhitespace = false,
    missingTokens = defaultMissing,
    limits = defaultLimits
  }

  val tsvConfig : config = {
    delim = #"\t",
    quote = #"\"",
    hasHeader = true,
    trimWhitespace = false,
    missingTokens = defaultMissing,
    limits = defaultLimits
  }
end
