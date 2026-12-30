(* Structural path expressions for addressing and updating ASN.1 trees.

   Addresses both untyped TLV trees (`[0]/[3]/@ctx(1)`) and schema-resolved
   ASN.1 trees (`/tbsCertificate/validity/notAfter`).

   Area: Data formats *)
signature ASN1_PATH =
sig
  (* A single navigation step in an ASN.1 path. *)
  datatype segment =
      Index of int          (* 0-based (or negative from-end) child TLV/sequence index. *)
    | Field of string       (* Schema-resolved component or CHOICE alternative name. *)
    | ByTag of Asn1Tag.tag  (* First child matching `(tagClass, number)`. *)
    | PemIndex of int       (* 0-based PEM block index inside a multi-block PEM bundle. *)
    | Wildcard              (* `*`: all children at this level. *)
    | Recursive             (* `..`: recursive descent over descendant nodes. *)

  (* A compiled ASN.1 structural path. *)
  type path

  (* Empty root path. *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `field (p, name)` appends `Field name` to `p`. *)
  val field : path * string -> path

  (* `byTag (p, tag)` appends `ByTag tag` to `p`. *)
  val byTag : path * Asn1Tag.tag -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive` steps. *)
  val isConcrete : path -> bool

  (* `parse s` parses path syntax (`""`, `"[0]/[1]"`, `"/tbsCertificate/serialNumber"`,
     `"@ctx(3)/[0]"`, `"#pem[1]/[0]/[2]"`).

     Raises: `Asn1Pos.Asn1Error` (`Path`) on invalid syntax.

     Example: `Asn1Path.toString (Asn1Path.parse "[0]/[2]") = "[0]/[2]"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical path syntax. *)
  val toString : path -> string

  (* `getTlv (p, t)` resolves concrete path `p` against raw TLV tree `t`. *)
  val getTlv : path * Asn1.tlv -> Asn1.tlv option

  (* `getAllTlv (p, t)` evaluates general path `p` against `t` in document order. *)
  val getAllTlv : path * Asn1.tlv -> Asn1.tlv list

  (* `existsTlv (p, t)` is `true` iff `getAllTlv (p, t)` matches at least one node. *)
  val existsTlv : path * Asn1.tlv -> bool

  (* `getTyped (p, v)` resolves concrete path `p` (including `Field`, `Index`, `Wildcard`-free steps) against schema-resolved `v`. *)
  val getTyped : path * Asn1Codec.typed_value -> Asn1Codec.typed_value option

  (* `getAllTyped (p, v)` evaluates general path `p` (including `Field`, `Wildcard`, `Recursive`) against `v` in document order. *)
  val getAllTyped : path * Asn1Codec.typed_value -> Asn1Codec.typed_value list

  (* `existsTyped (p, v)` is `true` iff `getAllTyped (p, v)` matches at least one value. *)
  val existsTyped : path * Asn1Codec.typed_value -> bool

  (* `getTlvWithTarget (p, target, t)` resolves concrete path `p` (including `Field`) over raw `t` guided by `target`. *)
  val getTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> Asn1.tlv option

  (* `getAllTlvWithTarget (p, target, t)` evaluates general path `p` (including `Field`, `Wildcard`, `Recursive`) over `t` guided by `target`. *)
  val getAllTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> Asn1.tlv list

  (* `existsTlvWithTarget (p, target, t)` is `true` iff `getAllTlvWithTarget (p, target, t)` matches at least one node. *)
  val existsTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> bool

  (* `equal (a, b)` tests structural path equality. *)
  val equal : path * path -> bool
end
