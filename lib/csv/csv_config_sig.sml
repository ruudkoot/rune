(* Configuration and resource-limit presets for RFC 4180 CSV and TSV parsing.

   Area: Data formats *)
signature CSV_CONFIG =
sig
  (* Resource limits guarding CSV ingestion against DoS payloads. *)
  type limits = {
    maxRows : int,             (* Maximum data rows allowed before raising `CsvPos.CsvError`. *)
    maxFields : int,           (* Maximum fields per row allowed before raising `CsvPos.CsvError`. *)
    maxCellBytes : int,        (* Maximum byte length of a single cell. *)
    maxInputBytes : IntInf.int (* Maximum total input bytes read by a streaming reader. *)
  }

  (* Full CSV parser and serializer configuration. *)
  type config = {
    delim : char,                (* Field separator, e.g. `#","` or `#"\t"`. *)
    quote : char,                (* Field quote character, typically `#"\""`. *)
    hasHeader : bool,            (* `true` when the first non-empty record is a header. *)
    trimWhitespace : bool,       (* Trim leading/trailing ASCII space/tab outside quotes. *)
    missingTokens : string list, (* Tokens recognized as missing during inference. *)
    limits : limits              (* Resource limits guarding parsing against DoS payloads. *)
  }

  (* Standard bounded limits (1M rows, 4,096 fields/row, 1 MiB cell, 128 MiB input). *)
  val defaultLimits : limits

  (* Strict limits for untrusted network or upload CSV payloads. *)
  val strictLimits : limits

  (* Default RFC 4180 comma-separated configuration. *)
  val defaultConfig : config

  (* Tab-separated configuration with headers enabled. *)
  val tsvConfig : config
end
