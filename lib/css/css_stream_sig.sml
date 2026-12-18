(* Bounded-memory O(depth) incremental streaming CSS parser, pure
   1-byte-chunk-invariant push decoder, and symmetric streaming CSS writer.

   Area: XML and Web *)
signature CSS_STREAM =
sig
  (* A streaming CSS rule or declaration event. *)
  datatype event =
      StartRule of {selectors : string}
    | EndRule
    | StartAtRule of {name : string, prelude : string}
    | EndAtRule of {name : string}
    | AtRuleStatement of {name : string, prelude : string}
    | Declaration of {name : string, value : string, important : bool}

  (* Pull reader holding O(depth) open rule frames backed by `PullBuf`. *)
  type reader

  (* Pure immutable incremental push decoder state. *)
  type push_decoder

  (* Symmetric streaming CSS writer. *)
  type writer

  (* ---- Pull reader constructors ---- *)

  (* `fromString cfg s` creates a streaming CSS reader over string `s`. *)
  val fromString : CssConfig.config -> string -> reader

  (* `fromBytes cfg bv` creates a streaming CSS reader over UTF-8 bytes `bv`. *)
  val fromBytes : CssConfig.config -> Word8Vector.vector -> reader

  (* `fromChunks cfg nextChunk` creates a streaming reader pulling byte slices until `NONE`. *)
  val fromChunks : CssConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `fromBinStream cfg ins` creates a streaming reader over `BinIO.instream`. *)
  val fromBinStream : CssConfig.config -> BinIO.instream -> reader

  (* `next r` pulls the next `(event, span)` pair from `r`, or `NONE` at clean EOF.

     Raises: `CssPos.CssError` on limit breach or strict syntax/selector errors. *)
  val next : reader -> (event * CssPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * CssPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` visits every `(event, span)` of `r` in order. *)
  val app : (event * CssPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining `(event, span)` pairs from `r` into a list.

     Example: `List.length (CssStream.toList (CssStream.fromString CssConfig.default "a { color: red; }")) = 3` *)
  val toList : reader -> (event * CssPos.span) list

  (* ---- Pure incremental push decoder (1-byte chunk invariant) ---- *)

  (* `pushDecoder cfg` creates a fresh pure push decoder under `cfg`. *)
  val pushDecoder : CssConfig.config -> push_decoder

  (* `feed (d, chunk)` consumes `chunk`, returning completed `(event, span)` pairs and the next state.

     Raises: `CssPos.CssError` on limit breach or strict syntax/selector errors. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * CssPos.span) list * push_decoder

  (* `finishPush d` signals EOF and flushes any trailing blockless statement or declaration.

     Raises: `CssPos.CssError` on strict mode unclosed blocks/strings. *)
  val finishPush : push_decoder -> (event * CssPos.span) list

  (* ---- Symmetric streaming writer ---- *)

  (* `writerToSink cfg sink` creates a streaming CSS writer emitting UTF-8 byte chunks to `sink`. *)
  val writerToSink : CssConfig.config -> (Word8Vector.vector -> unit) -> writer

  (* `writerToBinStream cfg outs` creates a streaming CSS writer targeting `BinIO.outstream`. *)
  val writerToBinStream : CssConfig.config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` writes event `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates balanced open rules/at-rules and finishes output.

     Raises: `CssPos.CssError` (`Serialization`) if any rule or at-rule block remains unclosed. *)
  val finishWriter : writer -> unit
end
