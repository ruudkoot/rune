(* Bounded-memory RFC 8259 / JSONC / JSON5 streaming event parser, NDJSON and
   RFC 7464 JSON Text Sequence reader, pure incremental push decoder, and
   symmetric streaming writer.

   Area: Data formats *)
signature JSON_STREAM =
sig
  (* Style of a JSONC / JSON5 comment event. *)
  datatype comment_kind =
      LineComment  (* `// ...` *)
    | BlockComment (* `/* ... */` *)

  (* Framing mode for multi-value JSON streams. *)
  datatype stream_mode =
      SingleValue  (* Exactly one RFC 8259/JSONC/JSON5 root value. *)
    | Ndjson       (* Zero or more newline-delimited JSON values (JSON Lines). *)
    | Rfc7464Seq   (* RFC 7464 `0x1E` RS-delimited JSON Text Sequences. *)

  (* A streaming JSON event (pure `eqtype`). *)
  datatype event =
      NullVal
    | BoolVal of bool
    | NumberVal of string
    | StringVal of string
    | ArrayStart
    | ArrayEnd
    | ObjectStart
    | ObjectKey of string
    | ObjectEnd
    | Comment of {kind : comment_kind, text : string}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding JSON events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a single-value pull reader over `s`. *)
  val fromString : JsonConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over `ss`. *)
  val fromSubstring : JsonConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : JsonConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : JsonConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : JsonConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling byte chunks from
     `refill ()` until `NONE`. *)
  val fromChunks : JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `fromChunksMode mode cfg refill` constructs a pull reader in `SingleValue`,
     `Ndjson`, or `Rfc7464Seq` framing mode. *)
  val fromChunksMode : stream_mode -> JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `fromStringMode mode cfg s` constructs a pull reader over `s` in `mode`. *)
  val fromStringMode : stream_mode -> JsonConfig.config -> string -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` at EOF.

     Raises: `JsonPos.JsonError` on syntax, UTF-8, dialect, or limit errors. *)
  val next : reader -> (event * JsonPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * JsonPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * JsonPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * JsonPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental JSON event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh single-value incremental decoder. *)
  val pushDecoder : JsonConfig.config -> push_decoder

  (* `pushDecoderMode mode cfg` creates a fresh incremental decoder in `mode`. *)
  val pushDecoderMode : stream_mode -> JsonConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * JsonPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-stream events and validates completion. *)
  val finishPush : push_decoder -> (event * JsonPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming JSON event writer. *)
  type writer

  (* `writerToSink opts sink` creates a streaming JSON writer writing to `sink`. *)
  val writerToSink : JsonConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` writes streaming JSON to `outs`. *)
  val writerToTextStream : JsonConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` writes streaming UTF-8 JSON to `outs`. *)
  val writerToBinStream : JsonConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `JsonPos.JsonError` (`Serialization`) on invalid event sequence. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
