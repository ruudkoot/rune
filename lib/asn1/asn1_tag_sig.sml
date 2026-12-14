(* ASN.1 tag classes, universal tag constants (ITU-T X.680 Table 1), canonical
   DER/PER tag ordering, and ITU-T X.690 short/long tag wire encoding.

   Area: Data formats *)
signature ASN1_TAG =
sig
  (* The four ITU-T X.680 tag classes in canonical DER/PER order. *)
  datatype tag_class =
      Universal   (* Bits 8..7 = 00 *)
    | Application (* Bits 8..7 = 01 *)
    | Context     (* Bits 8..7 = 10 *)
    | Private     (* Bits 8..7 = 11 *)

  (* Tagging mode in ASN.1 type definitions. *)
  datatype tag_mode = Explicit | Implicit

  (* An ASN.1 tag identifying class, constructed bit, and arbitrary non-negative number. *)
  type tag = {
    tagClass : tag_class,
    constructed : bool,
    number : IntInf.int
  }

  (* `make (cls, constructed, n)` constructs a tag after verifying `n >= 0`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) if `n < 0`. *)
  val make : tag_class * bool * int -> tag

  (* `makeInf (cls, constructed, n)` constructs a tag with arbitrary-precision `n >= 0`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) if `n < 0`. *)
  val makeInf : tag_class * bool * IntInf.int -> tag

  (* `context (constructed, n)` builds a context-specific tag `[n]`. *)
  val context : bool * int -> tag

  (* `application (constructed, n)` builds an application tag `[APPLICATION n]`. *)
  val application : bool * int -> tag

  (* `privateTag (constructed, n)` builds a private tag `[PRIVATE n]`. *)
  val privateTag : bool * int -> tag

  (* Universal tag 1 (`BOOLEAN`, primitive). *)
  val boolTag : tag
  (* Universal tag 2 (`INTEGER`, primitive). *)
  val integerTag : tag
  (* Universal tag 3 (`BIT STRING`, primitive). *)
  val bitStringTag : tag
  (* Universal tag 4 (`OCTET STRING`, primitive). *)
  val octetStringTag : tag
  (* Universal tag 5 (`NULL`, primitive). *)
  val nullTag : tag
  (* Universal tag 6 (`OBJECT IDENTIFIER`, primitive). *)
  val oidTag : tag
  (* Universal tag 7 (`ObjectDescriptor`, primitive). *)
  val objectDescriptorTag : tag
  (* Universal tag 8 (`EXTERNAL`, constructed). *)
  val externalTag : tag
  (* Universal tag 9 (`REAL`, primitive). *)
  val realTag : tag
  (* Universal tag 10 (`ENUMERATED`, primitive). *)
  val enumeratedTag : tag
  (* Universal tag 11 (`EMBEDDED PDV`, constructed). *)
  val embeddedPdvTag : tag
  (* Universal tag 12 (`UTF8String`, primitive). *)
  val utf8StringTag : tag
  (* Universal tag 13 (`RELATIVE-OID`, primitive). *)
  val relOidTag : tag
  (* Universal tag 14 (`TIME`, primitive). *)
  val timeTag : tag
  (* Universal tag 16 (`SEQUENCE` / `SEQUENCE OF`, constructed). *)
  val sequenceTag : tag
  (* Universal tag 17 (`SET` / `SET OF`, constructed). *)
  val setTag : tag
  (* Universal tag 18 (`NumericString`, primitive). *)
  val numericStringTag : tag
  (* Universal tag 19 (`PrintableString`, primitive). *)
  val printableStringTag : tag
  (* Universal tag 20 (`TeletexString` / `T61String`, primitive). *)
  val teletexStringTag : tag
  (* Universal tag 21 (`VideotexString`, primitive). *)
  val videotexStringTag : tag
  (* Universal tag 22 (`IA5String`, primitive). *)
  val ia5StringTag : tag
  (* Universal tag 23 (`UTCTime`, primitive). *)
  val utcTimeTag : tag
  (* Universal tag 24 (`GeneralizedTime`, primitive). *)
  val generalizedTimeTag : tag
  (* Universal tag 25 (`GraphicString`, primitive). *)
  val graphicStringTag : tag
  (* Universal tag 26 (`VisibleString` / `ISO646String`, primitive). *)
  val visibleStringTag : tag
  (* Universal tag 27 (`GeneralString`, primitive). *)
  val generalStringTag : tag
  (* Universal tag 28 (`UniversalString`, primitive). *)
  val universalStringTag : tag
  (* Universal tag 29 (`CHARACTER STRING`, constructed). *)
  val characterStringTag : tag
  (* Universal tag 30 (`BMPString`, primitive). *)
  val bmpStringTag : tag
  (* Universal tag 31 (`DATE`, primitive). *)
  val dateTag : tag
  (* Universal tag 32 (`TIME-OF-DAY`, primitive). *)
  val timeOfDayTag : tag
  (* Universal tag 33 (`DATE-TIME`, primitive). *)
  val dateTimeTag : tag
  (* Universal tag 34 (`DURATION`, primitive). *)
  val durationTag : tag

  (* `sameIdentity (a, b)` tests equality of `(tagClass, number)` ignoring `constructed`. *)
  val sameIdentity : tag * tag -> bool

  (* `equal (a, b)` tests exact equality of class, constructed bit, and number. *)
  val equal : tag * tag -> bool

  (* `compareCanonical (a, b)` orders tags per X.690 section 6.4 / 11.5:
     `Universal < Application < Context < Private`, then ascending `number`. *)
  val compareCanonical : tag * tag -> order

  (* `encodeTag t` encodes `t` in minimal ITU-T X.690 short or long form.

     Example: `Word8Vector.sub (Asn1Tag.encodeTag Asn1Tag.sequenceTag, 0) = 0wx30` *)
  val encodeTag : tag -> Word8Vector.vector

  (* `decodeTag (bytes, offset)` decodes an X.690 tag starting at `offset`,
     returning `(tag, nextOffset)`. Rejects non-minimal long forms and leading `0x80`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) on truncation or invalid tag octets. *)
  val decodeTag : Word8Vector.vector * int -> tag * int

  (* `toString t` formats `t` for diagnostics (for example `"UNIVERSAL 16 (SEQUENCE)"`
     or `"[0] CONSTRUCTED"`). *)
  val toString : tag -> string
end
