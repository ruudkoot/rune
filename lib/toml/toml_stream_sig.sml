(* Bounded-memory TOML 1.1.0 / 1.0.0 streaming event parser, pure incremental
   push decoder, and symmetric streaming event writer.

   Events carry lexical representations and pure `eqtype` payloads so streaming
   runs in O(depth) live heap over multi-hundred-megabyte TOML inputs.

   Area: Data formats *)
signature TOML_STREAM =
sig
  (* Presentation style of a TOML string literal. *)
  datatype string_style =
      Basic
    | MultilineBasic
    | Literal
    | MultilineLiteral

  (* Radix presentation of a TOML integer literal. *)
  datatype int_radix =
      Decimal
    | Hex
    | Octal
    | Binary

  (* Key presentation style for a single key segment. *)
  datatype key_style =
      BareKey
    | BasicKey
    | LiteralKey

  (* A key segment paired with its source presentation style. *)
  type key_part = {name : string, style : key_style}

  (* A streaming TOML event (pure `eqtype`). *)
  datatype event =
      DocumentStart
    | DocumentEnd
    | TableHeader of key_part list
    | ArrayTableHeader of key_part list
    | Key of key_part list
    | BoolVal of bool
    | IntVal of {value : IntInf.int, raw : string, radix : int_radix}
    | FloatVal of {raw : string}
    | StringVal of {value : string, style : string_style}
    | TemporalVal of TomlDateTime.temporal
    | ArrayStart
    | ArrayEnd
    | InlineTableStart
    | InlineTableEnd
    | Comment of {text : string, inline : bool}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding TOML events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : TomlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : TomlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : TomlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : TomlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : TomlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw UTF-8 byte
     chunks from `refill ()` until `NONE`. *)
  val fromChunks : TomlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `DocumentEnd`.

     Raises: `TomlPos.TomlError` on lexical, syntax, UTF-8, version, or limit errors. *)
  val next : reader -> (event * TomlPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * TomlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * TomlPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * TomlPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental TOML event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : TomlConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Raises: `TomlPos.TomlError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * TomlPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-document events from `dec`.

     Raises: `TomlPos.TomlError` on truncated input or unclosed collections. *)
  val finishPush : push_decoder -> (event * TomlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming TOML event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`. *)
  val writerToSink : TomlConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : TomlConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter writing UTF-8 bytes to `outs`. *)
  val writerToBinStream : TomlConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `ev` violates TOML event grammar. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates document completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
