(* ITU-T X.693 Basic and Canonical XML Encoding Rules (XER / CXER) encoder,
   decoder, and `Xml.document` bridge over a compiled `Asn1Schema.schema`.

   Area: Data formats *)
signature ASN1_XER =
sig
  (* `toXml target v` encodes `v` into an ITU-T X.693 Basic XER `Xml.document`.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val toXml : Asn1Codec.target -> Asn1Codec.typed_value -> Xml.document

  (* `toCanonicalXml target v` encodes `v` into an ITU-T X.693 CXER `Xml.document`.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val toCanonicalXml : Asn1Codec.target -> Asn1Codec.typed_value -> Xml.document

  (* `fromXml target doc` decodes an XER or CXER `Xml.document` into `Asn1Codec.typed_value`.

     Raises: `Asn1Pos.Asn1Error` on malformed XML content or schema mismatch. *)
  val fromXml : Asn1Codec.target -> Xml.document -> Asn1Codec.typed_value

  (* `encode target v` encodes `v` as UTF-8 Basic XER wire bytes.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val encode : Asn1Codec.target -> Asn1Codec.typed_value -> Word8Vector.vector

  (* `encodeCanonical target v` encodes `v` as UTF-8 Canonical XER (CXER) bytes.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val encodeCanonical : Asn1Codec.target -> Asn1Codec.typed_value -> Word8Vector.vector

  (* `decode target bytes` decodes UTF-8 XER/CXER wire bytes against `target`.

     Raises: `Asn1Pos.Asn1Error` on malformed XML or schema mismatch. *)
  val decode : Asn1Codec.target -> Word8Vector.vector -> Asn1Codec.typed_value
end
