(* Streaming WHATWG HTML5 section 13.2.5 tokenizer and streaming writer.

   Provides the full 80-state tokenizer as a pull reader and pure incremental
   push decoder, paired with a symmetric bounded-memory streaming HTML writer.

   Area: XML and Web *)
signature HTML_STREAM =
sig
  (* The starting tokenizer state for fragment or spec-driven tokenization. *)
  datatype initial_state =
      DataState
    | RcdataState
    | RawtextState
    | ScriptDataState
    | PlaintextState
    | CdataSectionState

  (* Tokenization mode controlling state switches and context awareness.

     `TrackContext` approximates tree construction from the tag names alone:
     after the start tag of `script`, of an RCDATA element (`title`,
     `textarea`), of a raw text element (`style`, `xmp`, `iframe`, `noembed`,
     `noframes`, and `noscript` when scripting is enabled) or of `plaintext`
     the tokenizer switches to that state, and a CDATA section is a bogus
     comment. It does not know foreign content, so `<svg><style>` starts raw
     text here. `Html.parse` does not use it: its tree construction drives the
     tokenizer itself (WHATWG section 13.2.6), switching states and allowing CDATA
     sections in SVG and MathML exactly. `RawSpec` never switches and is the
     mode of the html5lib tokenizer tests. *)
  datatype token_mode =
      TrackContext
    | RawSpec of {
        initialState : initial_state,
        lastStartTag : string option,
        allowCdata : bool
      }

  (* An unescaped HTML element attribute name-value pair. *)
  type raw_attr = {name : string, value : string}

  (* Tokens emitted by the WHATWG section 13.2.5 tokenizer.

     `ProcessingInstruction {target, data}` is `<?target data?>` (13.2.5.72 to
     13.2.5.76): the target is ASCII letters, digits, `-` and `_`, not
     starting with a digit or `-`, and not `xml` or `xml-stylesheet` (those and
     any other `<?` are bogus comments); one cut off by the end of the input is
     not emitted. *)
  datatype token =
      Doctype of {
        name : string option,
        publicId : string option,
        systemId : string option,
        forceQuirks : bool
      }
    | StartTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | EndTag of {
        name : string,
        attributes : raw_attr list,
        selfClosing : bool
      }
    | Comment of string
    | ProcessingInstruction of {target : string, data : string}
    | Characters of string
    | Eof

  (* ---- Pull Reader ---- *)

  (* An active pull reader producing tokens on demand. *)
  type reader

  (* `fromString cfg s` constructs a reader tokenizing UTF-8 string `s`. *)
  val fromString : HtmlConfig.config -> string -> reader

  (* `fromStringWith cfg mode s` constructs a reader in `mode`. *)
  val fromStringWith : HtmlConfig.config -> token_mode -> string -> reader

  (* `fromSubstring cfg ss` constructs a reader from substring `ss`. *)
  val fromSubstring : HtmlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a reader from raw byte vector `bytes`. *)
  val fromBytes : HtmlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg strm` constructs a reader from binary input stream `strm`. *)
  val fromBinStream : HtmlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg strm` constructs a reader from text input stream `strm`. *)
  val fromTextStream : HtmlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg getChunk` constructs a reader reading chunks from `getChunk`. *)
  val fromChunks : HtmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` pulls the next token and its source span from reader `r`. *)
  val next : reader -> (token * HtmlPos.span) option

  (* `errors r` returns all parse errors accumulated by reader `r`. *)
  val errors : reader -> HtmlPos.error list

  (* `fold f init r` folds `f` over all tokens in reader `r`. *)
  val fold : (token * HtmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to each token in reader `r`. *)
  val app : (token * HtmlPos.span -> unit) -> reader -> unit

  (* ---- Pure Incremental Push Decoder ---- *)

  (* Pure immutable incremental push decoder state. *)
  type push_decoder

  (* `pushDecoder cfg` creates an initial push decoder with default context tracking. *)
  val pushDecoder : HtmlConfig.config -> push_decoder

  (* `pushDecoderWith cfg mode` creates an initial push decoder in `mode`. *)
  val pushDecoderWith : HtmlConfig.config -> token_mode -> push_decoder

  (* `feed (dec, slice)` feeds byte `slice` into `dec`, returning new tokens and next decoder. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (token * HtmlPos.span) list * push_decoder

  (* `finishPush dec` flushes remaining buffered tokens and collected parse errors. *)
  val finishPush : push_decoder -> (token * HtmlPos.span) list * HtmlPos.error list

  (* ---- Streaming HTML Writer ---- *)

  (* Structured events written to an HTML output stream. A
     `WriteProcessingInstruction` is written as `<?target data?>`. *)
  datatype write_event =
      WriteDoctype of {name : string option, publicId : string option, systemId : string option}
    | WriteStartTag of {name : string, attributes : (string * string) list}
    | WriteVoidTag of {name : string, attributes : (string * string) list}
    | WriteEndTag of string
    | WriteText of string
    | WriteRawText of string
    | WriteComment of string
    | WriteProcessingInstruction of {target : string, data : string}

  (* Serialization options for the streaming writer. *)
  type write_options = {
    encoding : Encoding.scheme,
    escapeNbsp : bool,
    escapeNonAscii : bool,
    minimizeBooleanAttrs : bool,
    validateBalance : bool
  }

  (* Default streaming writer options. *)
  val defaultWriteOptions : write_options

  (* An active streaming HTML serializer. *)
  type writer

  (* `writerToSink opts sink` constructs a streaming writer emitting chunks to `sink`. *)
  val writerToSink : write_options -> (string -> unit) -> writer

  (* `writerToTextStream opts strm` constructs a streaming writer targeting `strm`. *)
  val writerToTextStream : write_options -> TextIO.outstream -> writer

  (* `writerToBinStream opts strm` constructs a streaming writer targeting `strm`. *)
  val writerToBinStream : write_options -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits event `ev` through writer `w`. *)
  val writeEvent : writer * write_event -> unit

  (* `finishWriter w` finalizes writer `w`, validating tag nesting balance. *)
  val finishWriter : writer -> unit
end
