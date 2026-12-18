(* Bounded-memory YAML 1.2.2 / 1.1 streaming event parser, incremental push
   decoder, symmetric streaming writer, and official `yaml-test-suite`
   `.event` format codec.

   Area: Data formats *)
signature YAML_STREAM =
sig
  (* A `%YAML major.minor` version directive value. *)
  type version = {major : int, minor : int}

  (* A `%TAG handle prefix` directive binding. *)
  type tag_directive = {handleName : string, prefix : string}

  (* A YAML 1.2.2 presentation/serialization stream event (pure `eqtype`). *)
  datatype event =
      StreamStart of {encoding : Encoding.scheme}
    | StreamEnd
    | DocumentStart of {
        version : version option,
        tags : tag_directive list,
        implicit : bool
      }
    | DocumentEnd of {implicit : bool}
    | Alias of string
    | Scalar of {
        anchor : string option,
        tag : string option,
        value : string,
        style : YamlSchema.scalar_style,
        chomp : YamlSchema.chomp,
        plainImplicit : bool,
        quotedImplicit : bool
      }
    | SequenceStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | SequenceEnd
    | MappingStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | MappingEnd
    | Comment of {text : string, inline : bool}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding YAML events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : YamlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : YamlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over raw bytes with BOM
     and YAML section 5.2 encoding auto-detection. *)
  val fromBytes : YamlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : YamlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : YamlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw byte chunks
     from `refill ()` until `NONE`. *)
  val fromChunks : YamlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `StreamEnd`.

     Raises: `YamlPos.YamlError` on lexical, syntax, encoding, or limit errors. *)
  val next : reader -> (event * YamlPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * YamlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * YamlPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * YamlPos.span) list

  (* ---- Pure incremental push decoder (for non-blocking I/O loops) ---- *)

  (* An immutable incremental YAML event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : YamlConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Raises: `YamlPos.YamlError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * YamlPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-stream events from `dec`.

     Raises: `YamlPos.YamlError` on truncated input or unclosed collections. *)
  val finishPush : push_decoder -> (event * YamlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming YAML event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`. *)
  val writerToSink : YamlConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : YamlConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter encoding bytes to `outs`. *)
  val writerToBinStream : YamlConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `YamlPos.YamlError` (`Serialization`) if `ev` violates YAML event grammar. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit

  (* ---- Official yaml-test-suite `.event` format codec ---- *)

  (* `toTestEvents evs` formats `evs` in the canonical yaml-test-suite
     test.event line format (`+STR`, `+DOC`, `=VAL`, `=ALI`, `+SEQ`, `+MAP`, ...).

     Example: `YamlStream.toTestEvents [YamlStream.StreamStart {encoding = Encoding.Utf8}, YamlStream.StreamEnd] = "+STR\n-STR\n"` *)
  val toTestEvents : event list -> string

  (* `parseTestEvents text` parses a yaml-test-suite test.event transcript
     back into canonical events for differential comparison.

     Raises: `YamlPos.YamlError` (`Syntax`) on malformed event lines. *)
  val parseTestEvents : string -> event list
end
