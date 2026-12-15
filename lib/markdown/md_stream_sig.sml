(* Bounded-memory CommonMark 0.31.2 / GFM 0.29 streaming event parser, pure
   incremental push decoder, and symmetric streaming HTML & Markdown writers.

   Streams block and inline events in O(depth) live heap over multi-hundred-MiB
   Markdown inputs.

   Area: Markdown *)
signature MD_STREAM =
sig
  (* Kind of frontmatter delimiter encountered at byte offset 0. *)
  datatype fm_kind =
      FmYaml
    | FmToml
    | FmJson

  (* A streaming Markdown event (pure `eqtype`). *)
  datatype event =
      DocumentStart
    | DocumentEnd
    | Frontmatter of {kind : fm_kind, raw : string}
    | HeadingStart of {level : int, id : string option}
    | HeadingEnd of int
    | ParagraphStart
    | ParagraphEnd
    | CodeBlock of {info : string, fenced : bool, text : string}
    | MathBlock of string
    | HtmlBlock of string
    | QuoteStart
    | QuoteEnd
    | AlertStart of MdAst.alert_kind
    | AlertEnd of MdAst.alert_kind
    | ListStart of {ordered : bool, start : int, tight : bool}
    | ListEnd
    | ListItemStart of {checked : bool option}
    | ListItemEnd
    | TableStart of MdAst.alignment list
    | TableEnd
    | TableHeadStart
    | TableHeadEnd
    | TableRowStart
    | TableRowEnd
    | TableCellStart
    | TableCellEnd
    | Rule
    | LinkDef of {label : string, destination : string, title : string option}
    | FootnoteStart of string
    | FootnoteEnd
    | Text of string
    | Code of string
    | EmphasisStart
    | EmphasisEnd
    | StrongStart
    | StrongEnd
    | StrikeStart
    | StrikeEnd
    | LinkStart of {destination : string, title : string option, label : string option}
    | LinkEnd
    | ImageStart of {source : string, title : string option, label : string option}
    | ImageEnd
    | InlineHtml of string
    | InlineMath of string
    | FootnoteRef of string
    | SoftBreak
    | HardBreak

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding Markdown events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : MdConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : MdConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : MdConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : MdConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : MdConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling byte chunks from
     `refill ()` until `NONE`. *)
  val fromChunks : MdConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `DocumentEnd`.

     Raises: `MdPos.MdError` on UTF-8 or resource limit violations. *)
  val next : reader -> (event * MdPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * MdPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * MdPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * MdPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental Markdown event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : MdConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * MdPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-document events from `dec`. *)
  val finishPush : push_decoder -> (event * MdPos.span) list

  (* ---- Symmetric streaming HTML & Markdown writers ---- *)

  (* A streaming event writer. *)
  type writer

  (* `htmlWriterToSink opts sink` streams CommonMark/GFM HTML chunks to `sink`. *)
  val htmlWriterToSink : MdConfig.html_config -> (string -> unit) -> writer

  (* `htmlWriterToTextStream opts outs` streams HTML to `outs`. *)
  val htmlWriterToTextStream : MdConfig.html_config -> TextIO.outstream -> writer

  (* `mdWriterToSink opts sink` streams formatted Markdown chunks to `sink`. *)
  val mdWriterToSink : MdConfig.emit_config -> (string -> unit) -> writer

  (* `mdWriterToTextStream opts outs` streams formatted Markdown to `outs`. *)
  val mdWriterToTextStream : MdConfig.emit_config -> TextIO.outstream -> writer

  (* `writeEvent (w, ev)` emits event `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
