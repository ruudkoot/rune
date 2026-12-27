(* Validated ITU-T X.680 `OBJECT IDENTIFIER` and `RELATIVE-OID` codecs.

   Uses arbitrary-precision `IntInf.int` arcs with strict minimal X.690
   base-128 VLQ codecs, ASN.1 brace notation, and an extensible well-known OID
   name registry.

   Area: Data formats *)
signature ASN1_OID =
sig
  (* Validated `OBJECT IDENTIFIER` (`>= 2` arcs; `arc0 in 0..2`; `arc1 <= 39` when `arc0 < 2`). *)
  eqtype oid

  (* Validated `RELATIVE-OID` (`>= 1` non-negative `IntInf.int` arcs). *)
  eqtype rel_oid

  (* `fromInts arcs` constructs an `oid` from `int` arcs.

     Raises: `Asn1Pos.Asn1Error` (`Content`) if `arcs` violates ITU-T X.680 rules.

     Example: `Asn1Oid.toString (Asn1Oid.fromInts [1, 2, 840, 113549]) = "1.2.840.113549"` *)
  val fromInts : int list -> oid

  (* `fromIntInfs arcs` constructs an `oid` from arbitrary-precision `IntInf.int` arcs
     (supporting UUID OIDs `2.25.<128-bit>`).

     Raises: `Asn1Pos.Asn1Error` (`Content`) if invalid. *)
  val fromIntInfs : IntInf.int list -> oid

  (* `toArcs oidVal` returns the arc sequence of `oidVal` as `IntInf.int list`. *)
  val toArcs : oid -> IntInf.int list

  (* `parse s` parses dotted-decimal `"1.2.840.113549.1.1.11"` or ASN.1 brace
     notation `"{ iso(1) member-body(2) us(840) 113549 }"`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax or arc rules.

     Example: `Asn1Oid.toString (Asn1Oid.parse "{ iso(1) member-body(2) 840 }") = "1.2.840"` *)
  val parse : string -> oid

  (* `toString oidVal` renders `oidVal` in canonical dotted-decimal notation. *)
  val toString : oid -> string

  (* `toBraceNotation oidVal` renders `oidVal` as `"{ 1 2 840 ... }"`. *)
  val toBraceNotation : oid -> string

  (* `encodeContent oidVal` encodes `oidVal` as X.690 section 8.19 content octets. *)
  val encodeContent : oid -> Word8Vector.vector

  (* `decodeContent bytes` decodes X.690 section 8.19 content octets into an `oid`,
     rejecting empty input, trailing truncated VLQs, and non-minimal leading `0x80`.

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Limit`) on malformed octets. *)
  val decodeContent : Word8Vector.vector -> oid

  (* `decodeContentWith cfg bytes` decodes OID content octets enforcing `cfg` limits. *)
  val decodeContentWith : Asn1Config.config -> Word8Vector.vector -> oid

  (* `isPrefixOf (prefix, full)` is `true` iff `prefix` is a leading arc prefix of `full`. *)
  val isPrefixOf : oid * oid -> bool

  (* `appendRel (base, rel)` appends relative arcs `rel` onto `base`. *)
  val appendRel : oid * rel_oid -> oid

  (* `compare (a, b)` defines a lexicographic total order over `oid` arc sequences. *)
  val compare : oid * oid -> order

  (* ---- RELATIVE-OID ---- *)

  (* `relFromIntInfs arcs` constructs a validated `RELATIVE-OID` (`>= 1` non-negative arcs).

     Raises: `Asn1Pos.Asn1Error` (`Content`) if `arcs` is empty or contains negatives. *)
  val relFromIntInfs : IntInf.int list -> rel_oid

  (* `relToArcs r` returns the arc sequence of `r`. *)
  val relToArcs : rel_oid -> IntInf.int list

  (* `parseRel s` parses dotted `"840.113549"` or brace `"{ 840 113549 }"` `RELATIVE-OID`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax. *)
  val parseRel : string -> rel_oid

  (* `relToString r` formats `r` as dotted-decimal text. *)
  val relToString : rel_oid -> string

  (* `encodeRelContent r` encodes `r` as X.690 section 8.20 content octets. *)
  val encodeRelContent : rel_oid -> Word8Vector.vector

  (* `decodeRelContentWith cfg bytes` decodes X.690 section 8.20 `RELATIVE-OID` content.

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Limit`) on malformed octets. *)
  val decodeRelContentWith : Asn1Config.config -> Word8Vector.vector -> rel_oid

  (* `compareRel (a, b)` orders two `RELATIVE-OID`s lexicographically. *)
  val compareRel : rel_oid * rel_oid -> order

  (* ---- Extensible Well-Known OID Registry ---- *)

  (* Immutable map of well-known OIDs to short human names for diagnostics and pretty-printing. *)
  type registry

  (* Built-in compact registry of common ITU-T/ISO/IETF OIDs (X.500, PKIX, digest/key IDs). *)
  val standardRegistry : registry

  (* `register (reg, oidVal, name)` returns an updated registry binding `oidVal` to `name`. *)
  val register : registry * oid * string -> registry

  (* `lookupName (reg, oidVal)` returns `SOME shortName` if `oidVal` is registered, or `NONE`. *)
  val lookupName : registry * oid -> string option

  (* `lookupOid (reg, name)` looks up a registered OID by short name. *)
  val lookupOid : registry * string -> oid option
end
