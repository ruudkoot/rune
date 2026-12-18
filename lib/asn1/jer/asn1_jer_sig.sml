(* ITU-T X.697 JSON Encoding Rules (JER) encoder, decoder, and `Json.value`
   bridge over a compiled `Asn1Schema.schema`.

   Area: Data formats *)
signature ASN1_JER =
sig
  (* `toJson target v` encodes `v` into an ITU-T X.697 JER `Json.value`.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val toJson : Asn1Codec.target -> Asn1Codec.typed_value -> Json.value

  (* `fromJson target j` decodes a JER `Json.value` into `Asn1Codec.typed_value`.

     Raises: `Asn1Pos.Asn1Error` on malformed JSON values or schema mismatch. *)
  val fromJson : Asn1Codec.target -> Json.value -> Asn1Codec.typed_value

  (* `encode target v` encodes `v` as UTF-8 JER JSON wire bytes.

     Raises: `Asn1Pos.Asn1Error` on schema or typed-value mismatch. *)
  val encode : Asn1Codec.target -> Asn1Codec.typed_value -> Word8Vector.vector

  (* `decode target bytes` decodes UTF-8 JER JSON wire bytes against `target`.

     Raises: `Asn1Pos.Asn1Error` on malformed JSON or schema mismatch. *)
  val decode : Asn1Codec.target -> Word8Vector.vector -> Asn1Codec.typed_value
end
