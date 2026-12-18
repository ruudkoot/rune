(* Internationalized Domain Names for Applications (IDNA):
   Unicode Technical Standard #46 Revision 36 (Unicode 18.0.0),
   IETF IDNA2008 (RFC 5890-5894), and WHATWG URL Standard section 3.3.

   Default operations use UTS #46 Nontransitional Processing (Conformance
   Clause C2) with `UseSTD3ASCIIRules`, `CheckHyphens`, `CheckBidi`,
   `CheckJoiners`, and `VerifyDnsLength` enabled. Plain lowercase ASCII LDH
   domains take a zero-table-load fast path.

   Area: XML and Web *)
signature IDNA =
sig
  (* The Unicode / UTS #46 version followed (`"18.0.0"`).

     Example: `Idna.version = "18.0.0"` *)
  val version : string

  (* Which IDNA validation profile `config` applies. *)
  datatype standard =
      Uts46                    (* UTS #46 compatibility processing (C1/C2) *)
    | Idna2008                 (* Strict RFC 5890-5894 without UTS #46 mapping *)
    | Idna2008WithUts46Mapping (* UTS #46 Clause C3 preprocessing + RFC 5890-5894 *)

  (* Opaque processing configuration. *)
  type config

  (* Exact error codes corresponding 1-to-1 to UTS #46 IdnaTestV2.txt status
     codes and RFC 5891-5893 rules. *)
  datatype error_code =
      InvalidUtf8           (* ill-formed UTF-8 byte sequence *)
    | InputTooLong          (* input exceeded configured maxInputBytes cap *)
    | EmptyDomain           (* A4_1: empty domain name *)
    | DomainTooLong         (* A4_1: ASCII domain > 253 octets excluding root dot *)
    | EmptyLabel            (* A4_2 / X4_2: empty label *)
    | LabelTooLong          (* A4_2: ASCII label > 63 octets *)
    | NotNfc                (* V1: label not in Unicode Normalization Form C *)
    | HyphenIn3And4         (* V2: '-' at both 3rd and 4th positions *)
    | LeadingHyphen         (* V3: label begins with '-' *)
    | TrailingHyphen        (* V3: label ends with '-' *)
    | AcePrefixDisallowed   (* V4: label begins with "xn--" when CheckHyphens=false *)
    | LabelContainsDot      (* V5: decoded label contains U+002E '.' *)
    | LeadingCombiningMark  (* V6: label begins with General_Category=Mark *)
    | DisallowedCodePoint   (* V7: code point disallowed by UTS #46 or IDNA2008 *)
    | DisallowedAsciiStd3   (* U1: ASCII outside [a-z0-9-] under UseSTD3ASCIIRules *)
    | PunycodeInvalid       (* P4: invalid Punycode or non-ASCII in xn-- label *)
    | PunycodeEmptyOrAscii  (* P4: decoded xn-- label is empty or all-ASCII *)
    | PunycodeEncodeError   (* A3: Punycode encoding failure *)
    | BidiFirstChar         (* B1: RFC 5893 rule 1 *)
    | BidiRtlChar           (* B2: RFC 5893 rule 2 *)
    | BidiRtlEnd            (* B3: RFC 5893 rule 3 *)
    | BidiMixedDigits       (* B4: RFC 5893 rule 4 *)
    | BidiLtrChar           (* B5: RFC 5893 rule 5 *)
    | BidiLtrEnd            (* B6: RFC 5893 rule 6 *)
    | ContextJInvalidZwnj   (* C1: RFC 5892 Appendix A.1 *)
    | ContextJInvalidZwj    (* C2: RFC 5892 Appendix A.2 *)
    | ContextOInvalid       (* RFC 5892 Appendix A.3-A.9 *)
    | UnassignedCodePoint   (* RFC 5891/5892 UNASSIGNED code point *)
    | RoundTripMismatch     (* RFC 5891 section 5.5 A-label/U-label mismatch *)

  (* Structured diagnostic recorded during IDNA processing. *)
  type error = {
    code : error_code,
    labelIndex : int,        (* 0-based label index, or ~1 for whole-domain error *)
    codePoint : int option,  (* offending Unicode scalar value, if applicable *)
    message : string
  }

  (* Raised by raising convenience functions (`toAscii`, `toUnicode`, etc.). *)
  exception InvalidDomain of error list

  (* RFC 5890 section 2.3.2.1 classification of a single domain label. *)
  datatype label_kind =
      AsciiLdh      (* valid non-ACE NR-LDH ASCII label *)
    | ALabel        (* valid RFC 5890 A-label ("xn--..." round-tripping a U-label) *)
    | ULabel        (* valid non-ASCII RFC 5890 U-label *)
    | NonLdhAscii   (* ASCII label containing non-LDH chars such as '_' *)
    | InvalidLabel  (* fails label validity or fake A-label *)

  (* ---- Configuration presets and builders ---- *)

  (* Strict UTS #46 Nontransitional Processing (Clause C2): all checks enabled,
     `transitional = false`, `ignoreInvalidPunycode = false`. *)
  val default : config

  (* Alias for `default`. *)
  val uts46 : config

  (* Relaxed UTS #46 Nontransitional: `useStd3AsciiRules = false`,
     `checkHyphens = false`, `verifyDnsLength = false` (admits `_service`
     labels and trailing root dots). *)
  val uts46Relaxed : config

  (* Deprecated UTS #46 Transitional Processing (Clause C1), retained for
     IdnaTestV2.txt conformance and legacy interop. *)
  val uts46Transitional : config

  (* Strict RFC 5891 section 5 IDNA2008 lookup profile (rejects NV8/symbols
     and UNASSIGNED; enforces CONTEXTJ, Bidi, and A-label round-trip). *)
  val idna2008Lookup : config

  (* Strict RFC 5891 section 4 IDNA2008 registration profile (adds mandatory
     CONTEXTO Appendix A.3-A.9 validation). *)
  val idna2008Register : config

  (* DNS FQDN resolver profile: UTS #46 Nontransitional with
     `allowTrailingDot = true`, `useStd3AsciiRules = false`, and strict
     non-root 1..63 / 1..253 length limits. *)
  val dns : config

  (* `withStandard s cfg` selects `Uts46`, `Idna2008`, or `Idna2008WithUts46Mapping`. *)
  val withStandard : standard -> config -> config

  (* `withUseStd3AsciiRules b cfg` sets UTS #46 `UseSTD3ASCIIRules`. *)
  val withUseStd3AsciiRules : bool -> config -> config

  (* `withCheckHyphens b cfg` sets UTS #46 `CheckHyphens`. *)
  val withCheckHyphens : bool -> config -> config

  (* `withCheckBidi b cfg` sets UTS #46 `CheckBidi` (RFC 5893). *)
  val withCheckBidi : bool -> config -> config

  (* `withCheckJoiners b cfg` sets UTS #46 `CheckJoiners` (RFC 5892 CONTEXTJ). *)
  val withCheckJoiners : bool -> config -> config

  (* `withCheckContextO b cfg` enables or disables RFC 5892 Appendix A.3-A.9
     CONTEXTO validation. *)
  val withCheckContextO : bool -> config -> config

  (* `withVerifyDnsLength b cfg` sets UTS #46 `VerifyDnsLength`. *)
  val withVerifyDnsLength : bool -> config -> config

  (* `withTransitional b cfg` sets deprecated UTS #46 `Transitional_Processing`. *)
  val withTransitional : bool -> config -> config

  (* `withIgnoreInvalidPunycode b cfg` sets UTS #46 `IgnoreInvalidPunycode`. *)
  val withIgnoreInvalidPunycode : bool -> config -> config

  (* `withAllowTrailingDot b cfg` permits a single trailing DNS root dot `.`
     even when `verifyDnsLength` is enabled. *)
  val withAllowTrailingDot : bool -> config -> config

  (* `withMaxInputBytes n cfg` bounds input byte length (default `4096`) to
     prevent expansion DoS; `n <= 0` disables the cap. *)
  val withMaxInputBytes : int -> config -> config

  (* ---- Core UTS #46 and IDNA2008 processing ---- *)

  (* `toAsciiResult cfg domain` executes UTS #46 section 4.2 or IDNA2008
     ToASCII, returning the best-effort ASCII string and all recorded errors.

     Example: `let val r = Idna.toAsciiResult Idna.default "B\195\188cher.de" in #ascii r = "xn--bcher-kva.de" andalso null (#errors r) end` *)
  val toAsciiResult : config -> string -> {ascii : string, errors : error list}

  (* `toUnicodeResult cfg domain` executes UTS #46 section 4.3 or IDNA2008
     ToUnicode, always returning the Unicode string and all recorded errors.

     Example: `let val r = Idna.toUnicodeResult Idna.default "xn--bcher-kva.de" in #unicode r = "b\195\188cher.de" andalso null (#errors r) end` *)
  val toUnicodeResult : config -> string -> {unicode : string, errors : error list}

  (* `toAscii domain` converts `domain` to canonical DNS ASCII under `default`.

     Raises: `InvalidDomain` if any validity error is recorded.

     Example: `Idna.toAscii "Fa\195\159.de" = "xn--fa-hia.de"` *)
  val toAscii : string -> string

  (* `toAsciiWith cfg domain` converts `domain` to DNS ASCII under `cfg`.

     Raises: `InvalidDomain` if any validity error is recorded. *)
  val toAsciiWith : config -> string -> string

  (* `toAsciiOpt domain` is `SOME (toAscii domain)` or `NONE` on error.

     Example: `Idna.toAsciiOpt "B\195\188cher.de" = SOME "xn--bcher-kva.de"` *)
  val toAsciiOpt : string -> string option

  (* `toAsciiOptWith cfg domain` is `SOME (toAsciiWith cfg domain)` or `NONE`. *)
  val toAsciiOptWith : config -> string -> string option

  (* `toUnicode domain` converts `domain` to normalized Unicode under `default`.

     Raises: `InvalidDomain` if any validity error is recorded.

     Law: `Idna.toAscii (Idna.toUnicode (Idna.toAscii s)) = Idna.toAscii s` when `Idna.isValid s`

     Example: `Idna.toUnicode "xn--fa-hia.de" = "fa\195\159.de"` *)
  val toUnicode : string -> string

  (* `toUnicodeWith cfg domain` converts `domain` to Unicode under `cfg`.

     Raises: `InvalidDomain` if any validity error is recorded. *)
  val toUnicodeWith : config -> string -> string

  (* `toUnicodeLossy domain` converts `domain` to Unicode under `default`
     without raising, returning `#unicode (toUnicodeResult default domain)`. *)
  val toUnicodeLossy : string -> string

  (* `toUnicodeLossyWith cfg domain` returns `#unicode (toUnicodeResult cfg domain)`. *)
  val toUnicodeLossyWith : config -> string -> string

  (* `preprocessForIdna2008 domain` implements UTS #46 Conformance Clause C3
     (section 4.4 preprocessing for IDNA2008). *)
  val preprocessForIdna2008 : string -> {unicode : string, errors : error list}

  (* `isValid domain` is `true` iff `toAsciiResult default domain` has no errors.

     Example: `Idna.isValid "b\195\188cher.de" andalso not (Idna.isValid "-bad.de")` *)
  val isValid : string -> bool

  (* `isValidWith cfg domain` is `true` iff `toAsciiResult cfg domain` has no errors. *)
  val isValidWith : config -> string -> bool

  (* ---- WHATWG URL Standard section 3.3 ---- *)

  (* `domainToAscii {beStrict} domain` implements WHATWG URL Standard section
     3.3 "domain to ASCII", returning `NONE` on failure.

     Example: `Idna.domainToAscii {beStrict = false} "B\195\188cher.example" = SOME "xn--bcher-kva.example"` *)
  val domainToAscii : {beStrict : bool} -> string -> string option

  (* `domainToUnicode domain` implements WHATWG URL Standard section 3.3
     "domain to Unicode".

     Example: `Idna.domainToUnicode "xn--bcher-kva.example" = "b\195\188cher.example"` *)
  val domainToUnicode : string -> string

  (* ---- Comparison and label-level operations ---- *)

  (* `equalDomain (a, b)` is `true` iff both `a` and `b` are valid under
     `default` and map to identical canonical ASCII domains.

     Example: `Idna.equalDomain ("B\195\188cher.de", "xn--bcher-kva.DE")` *)
  val equalDomain : string * string -> bool

  (* `compareDomain (a, b)` compares canonical ASCII domains lexicographically.

     Raises: `InvalidDomain` if either domain is invalid under `default`. *)
  val compareDomain : string * string -> order

  (* `splitLabels domain` splits `domain` on UTS #46 label separators
     (`.`), after mapping `U+3002`, `U+FF0E`, and `U+FF61` to `.`. *)
  val splitLabels : string -> string list

  (* `classifyLabel label` classifies a single label under RFC 5890 section
     2.3.2.1.

     Example: `Idna.classifyLabel "xn--bcher-kva" = Idna.ALabel andalso Idna.classifyLabel "example" = Idna.AsciiLdh` *)
  val classifyLabel : string -> label_kind

  (* `isALabel label` is `true` iff `classifyLabel label = ALabel`. *)
  val isALabel : string -> bool

  (* `isULabel label` is `true` iff `classifyLabel label = ULabel`. *)
  val isULabel : string -> bool

  (* `checkBidiDomain labels` checks RFC 5893 section 2 across the decoded
     scalar labels of a domain, returning any `B1`-`B6` errors. *)
  val checkBidiDomain : int list list -> error list

  (* `checkContextJ label` checks RFC 5892 Appendix A.1-A.2 on scalar `label`. *)
  val checkContextJ : int list -> error list

  (* `checkContextO label` checks RFC 5892 Appendix A.3-A.9 on scalar `label`. *)
  val checkContextO : int list -> error list

  (* ---- Error formatting ---- *)

  (* `errorCodeTag code` returns the official UTS #46 IdnaTestV2.txt status
     code tag ("P4", "V1".."V7", "U1", "A3", "A4_1", "A4_2", "B1".."B6",
     "C1", "C2", etc.).

     Example: `Idna.errorCodeTag Idna.BidiMixedDigits = "B4"` *)
  val errorCodeTag : error_code -> string

  (* `formatError e` formats `e` as a concise human-readable diagnostic line. *)
  val formatError : error -> string
end
