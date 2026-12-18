(* Forward-compatible configuration, ITU-T transfer-syntax presets, strictness
   policies, DoS resource bounds, and emission options for `lib/asn1`.

   Area: Data formats *)
signature ASN1_CONFIG =
sig
  (* ITU-T ASN.1 transfer syntax (encoding rule). *)
  datatype encoding_rule =
      Der   (* ITU-T X.690 Distinguished Encoding Rules (default, canonical). *)
    | Ber   (* ITU-T X.690 Basic Encoding Rules (general TLV). *)
    | Cer   (* ITU-T X.690 Canonical Encoding Rules (indefinite + 1000-byte chunks). *)
    | Oer   (* ITU-T X.696 Basic Octet Encoding Rules. *)
    | Coer  (* ITU-T X.696 Canonical Octet Encoding Rules. *)
    | Uper  (* ITU-T X.691 Basic Unaligned Packed Encoding Rules. *)
    | Cuper (* ITU-T X.691 Canonical Unaligned Packed Encoding Rules. *)
    | Aper  (* ITU-T X.691 Basic Aligned Packed Encoding Rules. *)
    | Caper (* ITU-T X.691 Canonical Aligned Packed Encoding Rules. *)
    | Xer   (* ITU-T X.693 Basic XML Encoding Rules. *)
    | Cxer  (* ITU-T X.693 Canonical XML Encoding Rules. *)
    | Jer   (* ITU-T X.697 JSON Encoding Rules. *)

  (* Policy when trailing bytes follow a complete top-level ASN.1 value. *)
  datatype trailing_policy =
      RejectTrailing (* Strict default: raise `Asn1Error` (`Content`). *)
    | AllowTrailing  (* Stop cleanly at end of first complete value. *)

  (* Policy for RFC 7468 PEM whitespace, headers, and line length. *)
  datatype pem_mode =
      PemStrict  (* Strict RFC 7468: exact 64-char Base64 lines, no Proc-Type headers. *)
    | PemLenient (* Accepts legacy OpenSSL PEM headers, varied wrapping, and surrounding text. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxLengthBytes : int option,
    maxChildren : int option,
    maxOidArcs : int option,
    maxFragments : int option,
    maxPemBlocks : int option,
    maxInputBytes : int option,
    maxSchemaExpansion : int option
  }

  (* Formatting options for Value Notation, `.asn` schema, PEM, XER, and JER emission. *)
  type emit_config = {
    indent : int,
    width : int,
    pemLineWidth : int,
    hexUppercase : bool,
    resolveOidNames : bool,
    lineEnding : string
  }

  (* Abstract ASN.1 parser, codec, and validator configuration. *)
  type config

  (* Strict ITU-T X.690 DER preset with safe resource bounds (default). *)
  val der : config

  (* Default configuration (alias for `der`). *)
  val default : config

  (* General ITU-T X.690 BER preset (allows indefinite lengths and constructed strings). *)
  val ber : config

  (* ITU-T X.690 CER preset (enforces indefinite constructed and 1000-byte chunking). *)
  val cer : config

  (* `forRule r` constructs a preset configuration targeting transfer syntax `r`.

     Example: `Asn1Config.ruleOf (Asn1Config.forRule Asn1Config.Uper) = Asn1Config.Uper` *)
  val forRule : encoding_rule -> config

  (* Safe default resource bounds preventing deep-nesting, length-claim, and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`Asn1Stream`). *)
  val unlimited : limits

  (* Default formatting options (2-space indent, width 80, 64-char PEM lines, LF). *)
  val defaultEmit : emit_config

  (* `withRule r cfg` selects transfer syntax `r`. *)
  val withRule : encoding_rule -> config -> config

  (* `withTrailing p cfg` sets the trailing-bytes policy. *)
  val withTrailing : trailing_policy -> config -> config

  (* `withPemMode m cfg` selects strict RFC 7468 or lenient PEM parsing. *)
  val withPemMode : pem_mode -> config -> config

  (* `withStrictStrings b cfg` controls strict restricted character-set validation. *)
  val withStrictStrings : bool -> config -> config

  (* `withUtcTimePivot year cfg` sets the 2-digit `UTCTime` pivot year (default `1950`,
     mapping `50..99` -> `1950..1999` and `00..49` -> `2000..2049` per RFC 5280). *)
  val withUtcTimePivot : int -> config -> config

  (* `withLimits lim cfg` installs resource bounds `lim`. *)
  val withLimits : limits -> config -> config

  (* `withSourceName name cfg` attaches an optional source filename or label for diagnostics. *)
  val withSourceName : string option -> config -> config

  (* `ruleOf cfg` returns the active transfer syntax of `cfg`. *)
  val ruleOf : config -> encoding_rule

  (* `trailingOf cfg` returns the trailing-bytes policy of `cfg`. *)
  val trailingOf : config -> trailing_policy

  (* `pemModeOf cfg` returns the PEM strictness mode of `cfg`. *)
  val pemModeOf : config -> pem_mode

  (* `strictStringsOf cfg` returns whether restricted character-string sets are strictly validated. *)
  val strictStringsOf : config -> bool

  (* `utcTimePivotOf cfg` returns the 2-digit `UTCTime` pivot year. *)
  val utcTimePivotOf : config -> int

  (* `limitsOf cfg` returns the DoS resource bounds of `cfg`. *)
  val limitsOf : config -> limits

  (* `sourceNameOf cfg` returns the optional source name attached to `cfg`. *)
  val sourceNameOf : config -> string option
end
