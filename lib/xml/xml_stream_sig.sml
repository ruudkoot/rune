(* Streaming XML 1.0 (Fifth Edition) and XML 1.1 (Second Edition) pull
   reader, pure incremental push decoder and symmetric streaming writer.

   Events follow the XML Infoset in document order with bounded memory
   proportional to element nesting depth plus DTD size. Character runs are
   emitted as bounded UTF-8 chunks unless `XmlConfig.withCoalesceText true`
   is set.

   Area: XML and Web *)
signature XML_STREAM =
sig
  (* A namespace declaration (`xmlns="uri"` or `xmlns:p="uri"`).
     `prefix = NONE` denotes the default namespace declaration. *)
  type ns_decl = {prefix : string option, uri : string}

  (* An attribute reported on a `StartElement` event, excluding `xmlns`
     namespace declarations (which appear in `namespaces`). *)
  type raw_attr = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  (* An XML stream event emitted in depth-first document order. *)
  datatype event =
      XmlDecl of {
        version : XmlName.version,
        encoding : string option,
        standalone : bool option
      }
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : XmlDtd.dtd
      }
    | StartElement of {
        name : XmlName.qname,
        namespaces : ns_decl list,
        attributes : raw_attr list,
        empty : bool
      }
    | EndElement of XmlName.qname
    | Characters of {text : string, ignorable : bool, cdata : bool}
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  (* ---- Pull reader (primary streaming API) ---- *)

  (* Stateful pull reader over an XML source. *)
  type reader

  (* `fromString cfg s` opens a pull reader over UTF-8 string `s`.

     Example: `case next (fromString XmlConfig.default "<a/>") of SOME (StartElement {name, empty = true, ...}, _) => #localName name = "a" | _ => false` *)
  val fromString : XmlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` opens a pull reader over UTF-8 substring `ss`. *)
  val fromSubstring : XmlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bv` opens a pull reader over raw bytes `bv`, running
     XML Appendix F encoding autodetection unless `cfg` fixes an encoding. *)
  val fromBytes : XmlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` opens a bounded-memory pull reader over binary
     stream `ins`. *)
  val fromBinStream : XmlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` opens a bounded-memory pull reader over UTF-8
     text stream `ins`. *)
  val fromTextStream : XmlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` opens a pull reader pulling byte slices from
     `refill ()` until it returns `NONE`. *)
  val fromChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` at end
     of document.

     Raises `XmlPos.XmlError` on any well-formedness, namespace, validity,
     encoding, normalization or resource-limit violation. *)
  val next : reader -> (event * XmlPos.span) option

  (* `fold f init r` folds `f (ev, span, acc)` over every event of `r`.

     Example: `fold (fn (StartElement _, _, n) => n + 1 | (_, _, n) => n) 0 (fromString XmlConfig.default "<a><b/><c/></a>") = 3` *)
  val fold : (event * XmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f (ev, span)` to every event of `r` in order. *)
  val app : (event * XmlPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining `(event, span)` pairs from `r` in
     document order. *)
  val toList : reader -> (event * XmlPos.span) list

  (* ---- Pure incremental push decoder (for non-blocking I/O loops) ---- *)

  (* Pure immutable incremental XML push decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates an initial push decoder configured by `cfg`. *)
  val pushDecoder : XmlConfig.config -> push_decoder

  (* `feed (d, chunk)` advances `d` by raw byte slice `chunk`, returning all
     complete `(event, span)` pairs produced so far and the updated decoder. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * XmlPos.span) list * push_decoder

  (* `finishPush d` signals end of input and returns any remaining events,
     raising `XmlPos.XmlError` if the document is incomplete or invalid. *)
  val finishPush : push_decoder -> (event * XmlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* Stateful streaming XML writer checking tag balance and well-formedness. *)
  type writer

  (* Options controlling `XmlStream.writer` output. *)
  type write_options = {
    version : XmlName.version,
    writeXmlDecl : bool,
    encoding : Encoding.scheme,
    emptyElementSyntax : bool
  }

  (* Default writer options: XML 1.0, UTF-8, no XML declaration, `<e/>` empty
     elements. *)
  val defaultWriteOptions : write_options

  (* `writerToSink opts emit` creates a streaming writer passing UTF-8
     fragments to `emit`. *)
  val writerToSink : write_options -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming writer writing UTF-8
     to `outs`. *)
  val writerToTextStream : write_options -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming writer encoding output
     with `#encoding opts` and writing bytes to `outs`. *)
  val writerToBinStream : write_options -> BinIO.outstream -> writer

  (* `writerToByteSink opts emitBytes` creates a streaming writer encoding
     output with `#encoding opts` and passing byte slices to `emitBytes`. *)
  val writerToByteSink : write_options -> (Word8VectorSlice.slice -> unit) -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`, validating well-formedness and
     escaping character data and attribute values losslessly.

     Raises `XmlPos.XmlError` (`Serialization`) on unbalanced tags, invalid
     names or illegal character sequences. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` flushes any buffered output and verifies that a root
     element was written and every opened element was closed. *)
  val finishWriter : writer -> unit
end
