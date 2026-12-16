(* IETF BCP 47 (RFC 5646) language tag validation, parsing, canonicalization,
   and RFC 4647 Basic / Extended language-range filtering.

   Shared by W3C RDF 1.1/1.2 (`rdf:langString`, `rdf:dirLangString`), SPARQL
   `LANGMATCHES`, SHACL `sh:languageIn`, CSS Selectors `:lang(...)`, and
   XSD `xs:language`.

   Area: Protocols

   See also: `URI` *)
signature BCP47 =
sig
  (* Structured components of a validated RFC 5646 language tag. *)
  type tag = {
    raw : string,
    language : string,
    extlangs : string list,
    script : string option,
    region : string option,
    variants : string list,
    extensions : (char * string list) list,
    privateUse : string list,
    grandfathered : bool
  }

  (* `parse s` parses and validates `s` against the RFC 5646 section 2.1 ABNF.

     Example: `case Bcp47.parse "zh-Hans-CN" of SOME t => #script t = SOME "Hans" andalso #region t = SOME "CN" | NONE => false` *)
  val parse : string -> tag option

  (* `isValid s` is `true` iff `s` is a well-formed RFC 5646 language tag.

     Example: `Bcp47.isValid "en-US" andalso Bcp47.isValid "x-default" andalso not (Bcp47.isValid "en-")` *)
  val isValid : string -> bool

  (* `isXsdLanguage s` checks the W3C XSD 1.1 `xs:language` lexical space
     (`[a-zA-Z]{1,8}(-[a-zA-Z0-9]{1,8})*`).

     Example: `Bcp47.isXsdLanguage "en-US" andalso not (Bcp47.isXsdLanguage "123")` *)
  val isXsdLanguage : string -> bool

  (* `canonicalize s` formats a valid BCP 47 tag with RFC 5646 section 2.1.1
     recommended casing (`ll-Ssss-RR`).

     Example: `Bcp47.canonicalize "ZH-hans-cn" = SOME "zh-Hans-CN"` *)
  val canonicalize : string -> string option

  (* `toLower s` converts ASCII letters in language tag `s` to lowercase.

     Example: `Bcp47.toLower "en-GB" = "en-gb"` *)
  val toLower : string -> string

  (* `matchBasic {tag, range}` implements RFC 4647 section 3.3.1 Basic Filtering
     (normative for SPARQL 1.1/1.2 `LANGMATCHES` and SHACL `sh:languageIn`).

     Example: `Bcp47.matchBasic {tag = "en-US", range = "en"} andalso Bcp47.matchBasic {tag = "fr", range = "*"} andalso not (Bcp47.matchBasic {tag = "en-US", range = "de"})` *)
  val matchBasic : {tag : string, range : string} -> bool

  (* `matchExtended {tag, range}` implements RFC 4647 section 3.3.2 Extended
     Filtering (normative for CSS Selectors Level 4 `:lang(...)`).

     Example: `Bcp47.matchExtended {tag = "de-Latn-DE-1996", range = "de-*-DE"} andalso Bcp47.matchExtended {tag = "zh-Hant-TW", range = "*-Hant"}` *)
  val matchExtended : {tag : string, range : string} -> bool
end
