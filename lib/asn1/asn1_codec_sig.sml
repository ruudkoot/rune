(* Schema-driven multi-transfer-syntax encoder, decoder, and transcoder
   implementing ITU-T X.690 (DER/BER/CER), X.696 (OER/COER), X.691
   (UPER/CUPER/APER/CAPER), X.693 (XER/CXER over `lib/xml`), and X.697
   (JER over `lib/json`) over a compiled `Asn1Schema.schema`.

   Area: Data formats *)
signature ASN1_CODEC =
sig
  (* Schema-resolved typed ASN.1 value carrying field names, chosen `CHOICE`
     alternative names, enum/bit names, and preserved unknown extensions. *)
  datatype typed_value =
      VBool of bool
    | VInt of IntInf.int
    | VEnum of {name : string option, value : IntInf.int}
    | VBitString of Asn1.bit_string
    | VOctetString of Word8Vector.vector
    | VNull
    | VOid of Asn1Oid.oid
    | VRelOid of Asn1Oid.rel_oid
    | VReal of Asn1.real_val
    | VString of string
    | VRawString of Word8Vector.vector
    | VUtcTime of Asn1Time.utc_time
    | VGeneralizedTime of Asn1Time.generalized_time
    | VDate of CivilDate.t
    | VTimeOfDay of TimeOfDay.t
    | VDateTime of DateTime.plain
    | VDuration of DateTime.duration
    | VSequence of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSet of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSequenceOf of typed_value list
    | VSetOf of typed_value list
    | VChoice of {alternative : string, value : typed_value}
    | VOpen of {resolved : typed_value option, raw : Word8Vector.vector}

  (* Target selector pairing a compiled schema with a root type name
     (`"TypeName"` or `"ModuleName.TypeName"`). *)
  type target = {
    schema : Asn1Schema.schema,
    typeName : string
  }

  (* ---- Generic Rule-Parameterized Decode and Encode ---- *)

  (* `decode cfg target bytes` decodes `bytes` using `Asn1Config.rule cfg` into `typed_value`.

     Raises: `Asn1Pos.Asn1Error` on malformed wire bytes or schema mismatch. *)
  val decode : Asn1Config.config -> target -> Word8Vector.vector -> typed_value

  (* `encode cfg target v` encodes `v` under `Asn1Config.rule cfg`.

     Raises: `Asn1Pos.Asn1Error` on schema or constraint violation. *)
  val encode : Asn1Config.config -> target -> typed_value -> Word8Vector.vector

  (* ---- Explicit Transfer-Syntax Shortcuts ---- *)

  (* `decodeDer target bytes` decodes strict DER against `target`. *)
  val decodeDer : target -> Word8Vector.vector -> typed_value

  (* `encodeDer target v` encodes `v` as strict canonical DER against `target`. *)
  val encodeDer : target -> typed_value -> Word8Vector.vector

  (* `decodeBer target bytes` decodes BER against `target`. *)
  val decodeBer : target -> Word8Vector.vector -> typed_value

  (* `encodeBer target v` encodes `v` as BER against `target`. *)
  val encodeBer : target -> typed_value -> Word8Vector.vector

  (* `decodeCer target bytes` decodes strict CER against `target`. *)
  val decodeCer : target -> Word8Vector.vector -> typed_value

  (* `encodeCer target v` encodes `v` as strict CER against `target`. *)
  val encodeCer : target -> typed_value -> Word8Vector.vector

  (* `decodeOer target bytes` decodes ITU-T X.696 Basic OER against `target`. *)
  val decodeOer : target -> Word8Vector.vector -> typed_value

  (* `encodeOer target v` encodes `v` as ITU-T X.696 Basic OER. *)
  val encodeOer : target -> typed_value -> Word8Vector.vector

  (* `decodeCoer target bytes` decodes ITU-T X.696 Canonical OER against `target`. *)
  val decodeCoer : target -> Word8Vector.vector -> typed_value

  (* `encodeCoer target v` encodes `v` as ITU-T X.696 Canonical OER. *)
  val encodeCoer : target -> typed_value -> Word8Vector.vector

  (* `decodeUper target bytes` decodes ITU-T X.691 Basic Unaligned PER against `target`. *)
  val decodeUper : target -> Word8Vector.vector -> typed_value

  (* `encodeUper target v` encodes `v` as ITU-T X.691 Basic Unaligned PER. *)
  val encodeUper : target -> typed_value -> Word8Vector.vector

  (* `decodeCuper target bytes` decodes ITU-T X.691 Canonical Unaligned PER. *)
  val decodeCuper : target -> Word8Vector.vector -> typed_value

  (* `encodeCuper target v` encodes `v` as ITU-T X.691 Canonical Unaligned PER. *)
  val encodeCuper : target -> typed_value -> Word8Vector.vector

  (* `decodeAper target bytes` decodes ITU-T X.691 Basic Aligned PER. *)
  val decodeAper : target -> Word8Vector.vector -> typed_value

  (* `encodeAper target v` encodes `v` as ITU-T X.691 Basic Aligned PER. *)
  val encodeAper : target -> typed_value -> Word8Vector.vector

  (* `decodeCaper target bytes` decodes ITU-T X.691 Canonical Aligned PER. *)
  val decodeCaper : target -> Word8Vector.vector -> typed_value

  (* `encodeCaper target v` encodes `v` as ITU-T X.691 Canonical Aligned PER. *)
  val encodeCaper : target -> typed_value -> Word8Vector.vector

  (* ---- ITU-T X.693 XER / CXER (`lib/xml` Bridge) ---- *)

  (* `toXml target v` encodes `v` into an ITU-T X.693 XER `Xml.document`. *)
  val toXml : target -> typed_value -> Xml.document

  (* `toCanonicalXml target v` encodes `v` into an ITU-T X.693 CXER `Xml.document`. *)
  val toCanonicalXml : target -> typed_value -> Xml.document

  (* `fromXml target doc` decodes an XER/CXER `Xml.document` into `typed_value`. *)
  val fromXml : target -> Xml.document -> typed_value

  (* ---- ITU-T X.697 JER (`lib/json` Bridge) ---- *)

  (* `toJson target v` encodes `v` into an ITU-T X.697 JER `Json.value`. *)
  val toJson : target -> typed_value -> Json.value

  (* `fromJson target j` decodes a JER `Json.value` into `typed_value`. *)
  val fromJson : target -> Json.value -> typed_value

  (* ---- Cross-Syntax Transcoding, Value Notation and Equality ---- *)

  (* `transcode {target, from, to, bytes}` decodes `bytes` under `from` and
     re-encodes under `to` across any pair of transfer syntaxes. *)
  val transcode : {
    target : target,
    from : Asn1Config.config,
    to : Asn1Config.config,
    bytes : Word8Vector.vector
  } -> Word8Vector.vector

  (* `toValueNotation emit target v` renders `v` as labeled ITU-T X.680 Value Notation. *)
  val toValueNotation : Asn1Config.emit_config -> target -> typed_value -> string

  (* `parseValueNotation target text` parses labeled X.680 Value Notation using `target`. *)
  val parseValueNotation : target -> string -> typed_value

  (* `equal (a, b)` tests deterministic structural equality of `typed_value`. *)
  val equal : typed_value * typed_value -> bool
end
