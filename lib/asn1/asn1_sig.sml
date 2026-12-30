(* Primary ASN.1 facade for X.690 DER/BER/CER, RFC 7468 PEM, and Value Notation.

   Provides raw TLV and typed universal value models, strict DER (default),
   BER, and CER codecs, multi-block PEM, ITU-T X.680 Value Notation parsing and
   `lib/pretty` rendering, deterministic ordering, atomic file I/O, and typed
   accessors.

   Area: Data formats *)
signature ASN1 =
sig
  (* Exact ITU-T X.690 `REAL` representation preserving full symbolic precision. *)
  datatype real_val =
      RealZero
    | RealNegZero
    | RealPosInf
    | RealNegInf
    | RealNaN
    | RealBinary of {mantissa : IntInf.int, base : int, exp : IntInf.int}
    | RealDecimal of string

  (* An ASN.1 `BIT STRING` with `0 <= unusedBits <= 7`. *)
  type bit_string = {
    bytes : Word8Vector.vector,
    unusedBits : int
  }

  (* Raw X.690 Tag-Length-Value tree (schema-independent). *)
  datatype tlv =
      TlvPrimitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector}
    | TlvConstructed of {tag : Asn1Tag.tag, children : tlv list}

  (* Typed universal and tagged ASN.1 value model. *)
  datatype value =
      Bool of bool
    | Integer of IntInf.int
    | Enumerated of IntInf.int
    | BitString of bit_string
    | OctetString of Word8Vector.vector
    | Null
    | Oid of Asn1Oid.oid
    | RelOid of Asn1Oid.rel_oid
    | Real of real_val
    | Utf8String of string
    | NumericString of string
    | PrintableString of string
    | TeletexString of Word8Vector.vector
    | VideotexString of Word8Vector.vector
    | IA5String of string
    | GraphicString of Word8Vector.vector
    | VisibleString of string
    | GeneralString of Word8Vector.vector
    | UniversalString of string
    | BmpString of string
    | ObjectDescriptor of string
    | UtcTime of Asn1Time.utc_time
    | GeneralizedTime of Asn1Time.generalized_time
    | Time of string
    | Date of CivilDate.t
    | TimeOfDay of TimeOfDay.t
    | DateTime of DateTime.plain
    | Duration of DateTime.duration
    | Sequence of value list
    | Set of value list
    | Tagged of {tag : Asn1Tag.tag, explicit : bool, inner : value}
    | RawTlv of tlv

  (* A single RFC 7468 PEM block (`-----BEGIN <label>----- ... -----END <label>-----`). *)
  type pem_block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  (* Syntax-highlighting roles for `lib/pretty` rendering. *)
  datatype role =
      Keyword
    | TagRole
    | FieldName
    | NumberRole
    | StringRole
    | HexRole
    | OidRole
    | TimeRole
    | Punctuation
    | CommentRole

  (* ---- X.690 TLV Parsing and Encoding ---- *)

  (* `parseTlvDer bytes` strictly parses a DER TLV tree.

     Raises: `Asn1Pos.Asn1Error` on any non-DER encoding or trailing bytes. *)
  val parseTlvDer : Word8Vector.vector -> tlv

  (* `parseTlvBer bytes` parses a general BER TLV tree (definite or indefinite). *)
  val parseTlvBer : Word8Vector.vector -> tlv

  (* `parseTlvCer bytes` strictly parses a CER TLV tree. *)
  val parseTlvCer : Word8Vector.vector -> tlv

  (* `parseTlvWith cfg bytes` parses a TLV tree under `cfg`. *)
  val parseTlvWith : Asn1Config.config -> Word8Vector.vector -> tlv

  (* `encodeTlvDer t` encodes `t` in canonical DER. *)
  val encodeTlvDer : tlv -> Word8Vector.vector

  (* `encodeTlvWith cfg t` encodes `t` under `cfg` (`Der`, `Ber`, or `Cer`). *)
  val encodeTlvWith : Asn1Config.config -> tlv -> Word8Vector.vector

  (* ---- Typed Universal X.690 Parsing and Encoding ---- *)

  (* `parseDer bytes` parses strict DER into a typed `value`.

     Example: `Asn1.equal (Asn1.parseDer (Asn1.encodeDer (Asn1.Integer (IntInf.fromInt 42))), Asn1.Integer (IntInf.fromInt 42))` *)
  val parseDer : Word8Vector.vector -> value

  (* `parseBer bytes` parses BER into a typed `value`. *)
  val parseBer : Word8Vector.vector -> value

  (* `parseCer bytes` parses strict CER into a typed `value`. *)
  val parseCer : Word8Vector.vector -> value

  (* `parseWith cfg bytes` parses bytes under `cfg` into a typed `value`. *)
  val parseWith : Asn1Config.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a binary DER/BER/CER file. *)
  val parseFile : Asn1Config.config -> string -> value

  (* `fromTlv cfg t` decodes a raw `tlv` into a typed universal `value`. *)
  val fromTlv : Asn1Config.config -> tlv -> value

  (* `toTlv cfg v` converts a typed `value` into a raw `tlv`. *)
  val toTlv : Asn1Config.config -> value -> tlv

  (* `encodeDer v` encodes `v` in strict canonical DER (sorting `Set` by tag). *)
  val encodeDer : value -> Word8Vector.vector

  (* `encodeBer v` encodes `v` in BER. *)
  val encodeBer : value -> Word8Vector.vector

  (* `encodeCer v` encodes `v` in strict canonical CER (indefinite and 1000-byte chunks). *)
  val encodeCer : value -> Word8Vector.vector

  (* `encodeWith cfg v` encodes `v` under `cfg` (`Der`, `Ber`, or `Cer`). *)
  val encodeWith : Asn1Config.config -> value -> Word8Vector.vector

  (* `writeFile (path, bytes)` writes `bytes` atomically via sibling temp, `fsync`, and `rename`. *)
  val writeFile : string * Word8Vector.vector -> unit

  (* ---- RFC 7468 PEM Codecs ---- *)

  (* `parsePem text` parses a single strict RFC 7468 PEM block. *)
  val parsePem : string -> pem_block

  (* `parsePemWith cfg text` parses a single PEM block under `cfg`. *)
  val parsePemWith : Asn1Config.config -> string -> pem_block

  (* `parsePemAll cfg text` parses all PEM blocks in a multi-block PEM bundle. *)
  val parsePemAll : Asn1Config.config -> string -> pem_block list

  (* `parsePemFile cfg path` reads and parses all PEM blocks from `path`. *)
  val parsePemFile : Asn1Config.config -> string -> pem_block list

  (* `encodePem block` emits canonical RFC 7468 PEM (64-char lines, LF). *)
  val encodePem : pem_block -> string

  (* `encodePemWith emit block` emits PEM using `emit` (`pemLineWidth`, `lineEnding`). *)
  val encodePemWith : Asn1Config.emit_config -> pem_block -> string

  (* `encodePemAll emit blocks` emits a multi-block PEM bundle. *)
  val encodePemAll : Asn1Config.emit_config -> pem_block list -> string

  (* `writePemFile (path, emit, blocks)` writes a PEM bundle atomically to `path`. *)
  val writePemFile : string * Asn1Config.emit_config * pem_block list -> unit

  (* ---- ITU-T X.680 Value Notation and `lib/pretty` Rendering ---- *)

  (* `parseValueNotation text` parses ITU-T X.680 ASN.1 Value Notation into `value`. *)
  val parseValueNotation : string -> value

  (* `toDoc emit v` builds a syntax-annotated `role Pretty.doc` in ASN.1 Value Notation. *)
  val toDoc : Asn1Config.emit_config -> value -> role Pretty.doc

  (* `tlvToDoc emit t` builds a syntax-annotated diagnostic `role Pretty.doc` of raw `tlv`. *)
  val tlvToDoc : Asn1Config.emit_config -> tlv -> role Pretty.doc

  (* `pretty width v` renders `v` in ASN.1 Value Notation wrapped to line width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith emit v` renders `v` in ASN.1 Value Notation using `emit`. *)
  val prettyWith : Asn1Config.emit_config -> value -> string

  (* ---- REAL IEEE-754 Bridge, Equality, Ordering and Typed Accessors ---- *)

  (* `realFromIeee x` converts an IEEE-754 `real` into canonical base-2 `real_val`. *)
  val realFromIeee : real -> real_val

  (* `realToIeee r` converts `r` to nearest IEEE-754 `real`. *)
  val realToIeee : real_val -> real

  (* `bitLength bs` returns the exact number of significant bits in `bs`. *)
  val bitLength : bit_string -> int

  (* `getBit (bs, i)` returns the `i`-th MSB-first bit of `bs` (0-based). *)
  val getBit : bit_string * int -> bool

  (* `equalTlv (a, b)` tests exact structural equality of raw TLVs. *)
  val equalTlv : tlv * tlv -> bool

  (* `compareTlv (a, b)` defines a strict total order on raw TLVs. *)
  val compareTlv : tlv * tlv -> order

  (* `equal (a, b)` tests deterministic structural equality of typed values. *)
  val equal : value * value -> bool

  (* `compare (a, b)` defines a strict total order on typed values. *)
  val compare : value * value -> order

  (* `toBool v` projects `Bool b` to `SOME b`, else `NONE`. *)
  val toBool : value -> bool option

  (* `toInt v` projects `Integer i` fitting in `int` to `SOME n`, else `NONE`. *)
  val toInt : value -> int option

  (* `toIntInf v` projects `Integer i` to `SOME i`, else `NONE`. *)
  val toIntInf : value -> IntInf.int option

  (* `toBitString v` projects `BitString bs` to `SOME bs`, else `NONE`. *)
  val toBitString : value -> bit_string option

  (* `toOctetString v` projects `OctetString bv` to `SOME bv`, else `NONE`. *)
  val toOctetString : value -> Word8Vector.vector option

  (* `toOid v` projects `Oid o` to `SOME o`, else `NONE`. *)
  val toOid : value -> Asn1Oid.oid option

  (* `toStringVal v` projects any textual string value to `SOME s`, else `NONE`. *)
  val toStringVal : value -> string option

  (* `toSequence v` projects `Sequence vs` to `SOME vs`, else `NONE`. *)
  val toSequence : value -> value list option

  (* `toSet v` projects `Set vs` to `SOME vs`, else `NONE`. *)
  val toSet : value -> value list option
end
