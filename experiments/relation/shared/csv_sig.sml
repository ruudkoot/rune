(* RFC 4180 CSV/TSV parser, streaming reader, serializer, and schema inference. *)
signature CSV =
sig
  type config = {
    delim : char,
    quote : char,
    hasHeader : bool,
    missingTokens : string list
  }

  datatype inferred_type = TInt | TReal | TDate | TBool | TString

  type col_schema = {
    name : string,
    ty : inferred_type,
    nullable : bool
  }

  type table = {
    headers : string list,
    rows : string list list
  }

  exception CsvError of string

  val defaultConfig : config
  val tsvConfig : config

  val parseString : config -> string -> table
  val parseFile : config -> string -> table
  val streamFile : config -> string -> (string list -> unit) -> string list
  val foldFile : config -> string -> (string list * 'a -> 'a) -> 'a -> string list * 'a

  val writeString : config -> table -> string
  val writeFile : config -> string -> table -> unit

  val inferSchema : config -> table -> col_schema list
  val typeToString : inferred_type -> string
end
