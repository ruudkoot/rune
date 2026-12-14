(* Constant-memory O(depth) streaming pull reader, pure 1-byte-chunk-invariant
   push decoder, streaming RFC 7468 PEM frame reader, and symmetric streaming
   TLV/CER writer for ITU-T X.690 BER, DER, and CER.

   Area: Data formats *)
signature ASN1_STREAM =
sig
  (* Length encoding form recorded on each TLV header event. *)
  datatype length_form =
      Definite of int
    | Indefinite

  (* A streaming X.690 TLV or PEM framing event. *)
  datatype event =
      StartConstructed of {tag : Asn1Tag.tag, length : length_form, span : Asn1Pos.span}
    | EndConstructed of {tag : Asn1Tag.tag, span : Asn1Pos.span}
    | Primitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, span : Asn1Pos.span}
    | PrimitiveChunk of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, final : bool, span : Asn1Pos.span}
    | PemStart of {label : string, headers : (string * string) list, span : Asn1Pos.span}
    | PemEnd of {label : string, span : Asn1Pos.span}

  (* Pull reader holding O(depth) open container frames and a rolling byte window. *)
  type reader

  (* Pure immutable incremental push decoder state. *)
  type push_decoder

  (* Symmetric streaming TLV / CER / PEM writer. *)
  type writer

  (* ---- Pull reader constructors ---- *)

  (* `fromBytes cfg bv` creates a streaming X.690 reader over `bv`. *)
  val fromBytes : Asn1Config.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` creates a streaming reader over `BinIO.instream` (multi-value capable). *)
  val fromBinStream : Asn1Config.config -> BinIO.instream -> reader

  (* `fromChunks cfg nextChunk` creates a streaming reader pulling byte chunks until `NONE`. *)
  val fromChunks : Asn1Config.config -> (unit -> Word8Vector.vector option) -> reader

  (* `fromPemStream cfg ins` streams a multi-block RFC 7468 PEM file in O(depth) memory.

     Emits `PemStart`, inner TLV events, and `PemEnd` without buffering entire blocks. *)
  val fromPemStream : Asn1Config.config -> TextIO.instream -> reader

  (* `next r` pulls the next event from `r`, or `NONE` at clean EOF.

     Raises: `Asn1Pos.Asn1Error` on malformed tag/length/EOC/PEM or limit breach. *)
  val next : reader -> event option

  (* `fold f init r` folds all events of `r` strictly in O(depth) heap space. *)
  val fold : (event * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` visits every event of `r` in order. *)
  val app : (event -> unit) -> reader -> unit

  (* ---- Pure incremental push decoder (1-byte chunk invariant) ---- *)

  (* `pushDecoder cfg` creates a fresh pure push decoder under `cfg`. *)
  val pushDecoder : Asn1Config.config -> push_decoder

  (* `feed (d, chunk)` consumes `chunk`, returning completed events and the next state.

     Raises: `Asn1Pos.Asn1Error` on malformed tag/length/EOC or limit breach. *)
  val feed : push_decoder * Word8VectorSlice.slice -> event list * push_decoder

  (* `finishPush d` signals EOF and validates all open containers are cleanly closed.

     Raises: `Asn1Pos.Asn1Error` on truncated TLV or unclosed container. *)
  val finishPush : push_decoder -> event list

  (* ---- Symmetric streaming writer (DER, BER, CER 1000-octet chunking) ---- *)

  (* `writerToSink cfg sink` creates a streaming writer emitting byte chunks to `sink`.

     In `Cer` mode, automatically emits indefinite-length containers and 1000-octet string chunks. *)
  val writerToSink : Asn1Config.config -> (Word8Vector.vector -> unit) -> writer

  (* `writerToBinStream cfg outs` creates a streaming writer targeting `BinIO.outstream`. *)
  val writerToBinStream : Asn1Config.config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` writes event `ev` to `w`.

     Raises: `Asn1Pos.Asn1Error` on unbalanced events or invalid DER/CER length. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates balanced containers and flushes final output.

     Raises: `Asn1Pos.Asn1Error` if any constructed container remains unclosed. *)
  val finishWriter : writer -> unit
end
