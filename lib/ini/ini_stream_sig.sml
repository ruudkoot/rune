(* Bounded-memory multi-dialect INI streaming event parser, pure 1-byte-chunk-
   invariant push decoder, and symmetric streaming event writer.

   Streams run in O(line) live heap over multi-hundred-megabyte INI files,
   transparently decoding UTF-8, UTF-16LE/BE, UTF-32, ISO-8859-1, and
   Windows-1252 via `lib/encoding`.

   Area: Data formats *)
signature INI_STREAM =
sig
  (* Optional PHP-style array key suffix parsed from `key[]` or `key[sub]`. *)
  datatype array_key =
      ArrayPush             (* `key[] = v` *)
    | ArrayAssoc of string  (* `key[sub] = v` *)

  (* A streaming INI event (pure `eqtype`). *)
  datatype event =
      StartDocument of {encoding : Encoding.scheme, hasBom : bool}
    | SectionHeader of {
        name : string,
        subsection : string option,
        rawHeader : string
      }
    | Entry of {
        key : string,
        arrayKey : array_key option,
        delimiter : char option,
        value : string option,
        rawValue : string option
      }
    | Comment of {prefix : char, text : string, inline : bool}
    | BlankLine
    | EndDocument

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding INI events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : IniConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : IniConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over encoded `bytes`. *)
  val fromBytes : IniConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : IniConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : IniConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw byte slices
     from `refill ()` until `NONE`. *)
  val fromChunks : IniConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `EndDocument`.

     Raises: `IniPos.IniError` on lexical, syntax, encoding, or limit errors.

     Example: `let val r = IniStream.fromString IniConfig.default "[a]\nk=1\n" in List.length (IniStream.toList r) = 4 end` *)
  val next : reader -> (event * IniPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * IniPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * IniPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * IniPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental INI event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : IniConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Invariant: splitting any valid input at 1-byte boundaries yields the exact
     same event and span sequence as whole-buffer parsing.

     Raises: `IniPos.IniError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * IniPos.span) list * push_decoder

  (* `finishPush dec` flushes any final unterminated line and `EndDocument`.

     Raises: `IniPos.IniError` on truncated quoted strings or encoding errors. *)
  val finishPush : push_decoder -> (event * IniPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming INI event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing text chunks to `sink`. *)
  val writerToSink : IniConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : IniConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter encoding bytes
     under `#encoding opts` (with optional BOM) to `outs`. *)
  val writerToBinStream : IniConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `IniPos.IniError` (`Serialization`) if `ev` violates INI grammar
     for `#dialect opts`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
