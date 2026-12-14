(* Bounded-memory streaming ISO 8879 SGML pull reader, pure 1-byte-chunk-
   invariant push decoder, and syntax-aware streaming writer.

   Area: XML and Web *)
signature SGML_STREAM =
sig
  (* An attribute value reported on `StartElement`. *)
  type attr_value = {
    name : string,
    value : string,
    attrType : SgmlDtd.attr_type,
    specified : bool
  }

  (* Active status of an SGML marked section `<![ status [ ... ]]>`. *)
  datatype marked_section_status =
      MsInclude | MsIgnore | MsCData | MsRCData | MsTemp

  (* An SGML event emitted in depth-first document order. *)
  datatype event =
      SgmlDeclEvent of SgmlDecl.decl
    | Doctype of {
        name : string,
        publicId : string option,
        systemId : string option,
        dtd : SgmlDtd.dtd
      }
    | Linktype of SgmlDtd.linktype_decl
    | StartElement of {
        gi : string,
        concurDoctype : string option,
        attributes : attr_value list,
        linkAttributes : (string * attr_value list) list,
        omitted : bool,
        included : bool,
        empty : bool
      }
    | EndElement of {
        gi : string,
        concurDoctype : string option,
        omitted : bool
      }
    | Characters of {text : string, ignorable : bool}
    | Sdata of {entityName : string, text : string}
    | ExternalDataEntity of string
    | SubdocStart of string
    | SubdocEnd of string
    | PI of string
    | Comment of string
    | EntityRefStart of string
    | EntityRefEnd of string
    | MarkedSectionStart of marked_section_status
    | MarkedSectionEnd
    | UseMap of string option
    | UseLink of {linkSet : string option, linkType : string}

  (* Stateful bounded-memory pull reader over an SGML input source. *)
  type reader

  (* `fromString cfg s` opens a pull reader over UTF-8 string `s`.

     Example: `length (SgmlStream.toList (SgmlStream.fromString SgmlConfig.webSgml "<a>hi</a>")) >= 3` *)
  val fromString : SgmlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` opens a pull reader over UTF-8 substring `ss`. *)
  val fromSubstring : SgmlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bv` opens a pull reader over raw bytes `bv`. *)
  val fromBytes : SgmlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` opens a bounded-memory pull reader over `ins`. *)
  val fromBinStream : SgmlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` opens a bounded-memory pull reader over `ins`. *)
  val fromTextStream : SgmlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` opens a pull reader pulling byte slices from `refill`. *)
  val fromChunks : SgmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` at EOF. *)
  val next : reader -> (event * SgmlPos.span) option

  (* `fold f init r` folds `f (ev, span, acc)` over every event of `r`. *)
  val fold : (event * SgmlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f (ev, span)` to every event of `r` in document order. *)
  val app : (event * SgmlPos.span -> unit) -> reader -> unit

  (* `toList r` materializes every remaining `(event, span)` of `r`. *)
  val toList : reader -> (event * SgmlPos.span) list

  (* Pure immutable 1-byte-chunk-invariant incremental push decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates an initial incremental push decoder. *)
  val pushDecoder : SgmlConfig.config -> push_decoder

  (* `feed (d, chunk)` advances `d` by raw byte slice `chunk`, returning all
     complete `(event, span)` pairs produced so far and the updated decoder. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * SgmlPos.span) list * push_decoder

  (* `finishPush d` signals end of input and flushes any remaining events. *)
  val finishPush : push_decoder -> (event * SgmlPos.span) list

  (* Stateful streaming SGML writer honoring active concrete syntax delimiters. *)
  type writer

  (* Options controlling `SgmlStream.writer` output. *)
  type write_options = {
    decl : SgmlDecl.decl,
    writeDecl : bool,
    encoding : Encoding.scheme
  }

  (* Default writer options (`SgmlDecl.basic`, UTF-8, omit `<!SGML>`). *)
  val defaultWriteOptions : write_options

  (* `writerToSink opts emit` creates a streaming writer emitting UTF-8 chunks. *)
  val writerToSink : write_options -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming writer to `outs`. *)
  val writerToTextStream : write_options -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming writer encoding bytes to `outs`. *)
  val writerToBinStream : write_options -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` validates and emits `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` flushes buffered output and verifies balanced tags. *)
  val finishWriter : writer -> unit
end
