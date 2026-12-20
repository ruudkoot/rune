(* Constant-memory incremental pull and push streaming interface for RFC 4180 CSV/TSV.

   Area: Data formats *)
signature CSV_STREAM =
sig
  (* One streamed CSV record event. *)
  datatype event =
      Header of string vector       (* Column header row emitted when `hasHeader = true`. *)
    | Row of int * string vector    (* Zero-based data row index and cell values. *)
    | EndOfStream                   (* End-of-stream sentinel after all records. *)

  (* Incremental pull-parser state over a `ByteSource.source` or string. *)
  type reader

  (* Streaming CSV row writer over a `ByteSink.sink`. *)
  type writer

  (* `fromSource cfg src` creates a streaming CSV reader over `src` enforcing `#limits cfg`.

     Raises: `CsvPos.CsvError` if `cfg` is invalid. *)
  val fromSource : CsvConfig.config -> ByteSource.source -> reader

  (* `fromString cfg text` creates a streaming CSV reader over `text`.

     Raises: `CsvPos.CsvError` if `cfg` is invalid. *)
  val fromString : CsvConfig.config -> string -> reader

  (* `next r` pulls the next CSV event from `r`.

     Raises: `CsvPos.CsvError` on syntax errors or limit violations.

     Example: `CsvStream.next (CsvStream.fromString CsvConfig.defaultConfig "a,b\n1,2\n") = CsvStream.Header (Vector.fromList ["a", "b"])` *)
  val next : reader -> event

  (* `fold f init r` folds all remaining `Header` and `Row` events from `r` in constant memory. *)
  val fold : (event * 'a -> 'a) -> 'a -> reader -> 'a

  (* `toList r` collects all remaining `Header` and `Row` events from `r` into a list. *)
  val toList : reader -> event list

  (* `writerToSink cfg sink` creates a streaming RFC 4180 writer emitting CRLF binary output to `sink`.

     Raises: `CsvPos.CsvError` if `cfg` is invalid. *)
  val writerToSink : CsvConfig.config -> ByteSink.sink -> writer

  (* `writeRow (w, fields)` writes one properly quoted RFC 4180 record to `w`. *)
  val writeRow : writer * string vector -> unit

  (* `finishWriter w` flushes `w`. *)
  val finishWriter : writer -> unit
end
