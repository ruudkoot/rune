(* Eagerly validating SML '97 combinators for building ASN.1 values and PEM blocks.

   Supports canonical DER collections, named bit strings, validated restricted
   character strings, tagged wrappers, and RFC 7468 PEM blocks.

   Area: Data formats *)
signature ASN1_BUILD =
sig
  (* `bool b` constructs `Asn1.Bool b`. *)
  val bool : bool -> Asn1.value

  (* `int n` constructs `Asn1.Integer (IntInf.fromInt n)`.

     Example: `Asn1.toInt (Asn1Build.int 42) = SOME 42` *)
  val int : int -> Asn1.value

  (* `intInf n` constructs `Asn1.Integer n`. *)
  val intInf : IntInf.int -> Asn1.value

  (* `enumerated n` constructs `Asn1.Enumerated (IntInf.fromInt n)`. *)
  val enumerated : int -> Asn1.value

  (* The ASN.1 `NULL` value. *)
  val null : Asn1.value

  (* `octetString bv` constructs `Asn1.OctetString bv`. *)
  val octetString : Word8Vector.vector -> Asn1.value

  (* `octetStringFromAscii s` wraps the raw bytes of `s` as an `OctetString`. *)
  val octetStringFromAscii : string -> Asn1.value

  (* `real x` converts IEEE-754 `x` to canonical base-2 `Asn1.Real`. *)
  val real : real -> Asn1.value

  (* `oid arcs` validates `arcs` and builds `Asn1.Oid`. *)
  val oid : int list -> Asn1.value

  (* `oidFromString s` parses dotted or brace OID text into `Asn1.Oid`. *)
  val oidFromString : string -> Asn1.value

  (* `relOid arcs` validates `arcs` and builds `Asn1.RelOid`. *)
  val relOid : int list -> Asn1.value

  (* `bitString (bytes, unusedBits)` validates `0 <= unusedBits <= 7`, non-empty
     when `unusedBits > 0`, and zeroed trailing unused bits.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid `unusedBits` or non-zero pad bits. *)
  val bitString : Word8Vector.vector * int -> Asn1.value

  (* `bitStringFromBools bits` packs MSB-first boolean flags into a canonical `BitString`. *)
  val bitStringFromBools : bool list -> Asn1.value

  (* `namedBits bits` encodes a DER `NamedBitList`, stripping trailing `false` bits. *)
  val namedBits : bool list -> Asn1.value

  (* `utf8String s` validates UTF-8 and builds `Asn1.Utf8String s`. *)
  val utf8String : string -> Asn1.value

  (* `printableString s` validates PrintableString charset and builds `Asn1.PrintableString s`. *)
  val printableString : string -> Asn1.value

  (* `numericString s` validates NumericString charset and builds `Asn1.NumericString s`. *)
  val numericString : string -> Asn1.value

  (* `ia5String s` validates 7-bit IA5String charset and builds `Asn1.IA5String s`. *)
  val ia5String : string -> Asn1.value

  (* `visibleString s` validates VisibleString charset and builds `Asn1.VisibleString s`. *)
  val visibleString : string -> Asn1.value

  (* `bmpString s` validates BMP (UCS-2) scalars and builds `Asn1.BmpString s`. *)
  val bmpString : string -> Asn1.value

  (* `universalString s` validates UTF-8 scalars and builds `Asn1.UniversalString s`. *)
  val universalString : string -> Asn1.value

  (* `utcTime inst` builds a canonical UTC `Asn1.UtcTime`. *)
  val utcTime : DateTime.instant -> Asn1.value

  (* `generalizedTime inst` builds a canonical UTC `Asn1.GeneralizedTime`. *)
  val generalizedTime : DateTime.instant -> Asn1.value

  (* `date d` builds `Asn1.Date d`. *)
  val date : CivilDate.t -> Asn1.value

  (* `timeOfDay t` builds `Asn1.TimeOfDay t`. *)
  val timeOfDay : TimeOfDay.t -> Asn1.value

  (* `dateTime p` builds `Asn1.DateTime p`. *)
  val dateTime : DateTime.plain -> Asn1.value

  (* `duration d` builds `Asn1.Duration d`. *)
  val duration : DateTime.duration -> Asn1.value

  (* `sequence vs` constructs `Asn1.Sequence vs`. *)
  val sequence : Asn1.value list -> Asn1.value

  (* `set vs` constructs `Asn1.Set vs`. *)
  val set : Asn1.value list -> Asn1.value

  (* `setOfDer vs` constructs `Asn1.Set` with elements sorted by DER encoding. *)
  val setOfDer : Asn1.value list -> Asn1.value

  (* `explicit (cls, num, v)` wraps `v` in an explicit constructed tag. *)
  val explicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value

  (* `implicit (cls, num, v)` wraps `v` in an implicit tag. *)
  val implicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value

  (* `contextExplicit (num, v)` wraps `v` in explicit context tag `[num]`. *)
  val contextExplicit : int * Asn1.value -> Asn1.value

  (* `contextImplicit (num, v)` wraps `v` in implicit context tag `[num]`. *)
  val contextImplicit : int * Asn1.value -> Asn1.value

  (* `opt vo` converts `SOME v` to `[v]` and `NONE` to `[]` for `sequence` building. *)
  val opt : Asn1.value option -> Asn1.value list

  (* `pem {label, der}` validates RFC 7468 label characters and wraps `der`. *)
  val pem : {label : string, der : Word8Vector.vector} -> Asn1.pem_block
end
