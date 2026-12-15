(* Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion
   and serialization bridges for `Rel.t`.

   Area: Databases *)
signature REL_IO =
sig
  (* ---- CSV / TSV (`lib/csv`) ---- *)

  (* `fromCsvString {schema, options} text` ingests RFC 4180 CSV `text` directly into unboxed columnar `Rel.t` via single-pass slice scanning. *)
  val fromCsvString : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t

  (* `fromCsvFile {schema, options} path` streams and ingests the CSV file at `path` into `Rel.t`. *)
  val fromCsvFile : {schema : RelCol.any_col list, options : Csv.options} -> string -> Rel.t

  (* `fromCsvInfer {options, sampleRows} text` infers column types automatically from up to `sampleRows` rows and ingests `text` into `Rel.t`. *)
  val fromCsvInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t

  (* `fromCsvFileInfer {options, sampleRows} path` infers column types and ingests the CSV file at `path` into `Rel.t`. *)
  val fromCsvFileInfer : {options : Csv.options, sampleRows : int} -> string -> Rel.t

  (* `toCsvString opts r` serializes `r` to RFC 4180 CSV text. *)
  val toCsvString : Csv.options -> Rel.t -> string

  (* `toCsvFile opts path r` writes `r` as RFC 4180 CSV text to `path`. *)
  val toCsvFile : Csv.options -> string -> Rel.t -> unit

  (* ---- JSON & NDJSON (`lib/json`) ---- *)

  (* `fromJson schema v` decodes a JSON array of objects `v` into `Rel.t` under `schema`. *)
  val fromJson : RelCol.any_col list -> Json.value -> Rel.t

  (* `fromJsonString schema text` parses JSON array text `text` into `Rel.t`. *)
  val fromJsonString : RelCol.any_col list -> string -> Rel.t

  (* `fromNdjson schema text` parses newline-delimited JSON objects into `Rel.t`. *)
  val fromNdjson : RelCol.any_col list -> string -> Rel.t

  (* `toJson r` encodes `r` as a JSON array of row objects. *)
  val toJson : Rel.t -> Json.value

  (* `toJsonString r` serializes `r` as compact JSON text. *)
  val toJsonString : Rel.t -> string

  (* `toNdjson r` serializes `r` as newline-delimited JSON objects. *)
  val toNdjson : Rel.t -> string
end
