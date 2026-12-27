(* W3C XML Entity Definitions for Characters (Third Edition, 2023): lookup
   of named character references across the HTML/MathML and ISO entity sets,
   plus offline W3C Public/System catalog resolution for XML DTD external
   subsets.

   Several W3C character entities expand to two Unicode scalar values (for
   example `bne` and `fjlig`), so replacement values are UTF-8 strings rather
   than single code points. `lookup` returns bare Unicode characters matching
   HTML5 and CommonMark; `setEntries` and `lookupIn` for XML DTD catalog
   expansion preserve the leading space that W3C `.ent` files prepend to the
   four combining-mark entities (`DotDot`, `DownBreve`, `TripleDot`, `tdot`)
   for XML 1.1 full-normalization safety.

   Area: Text and terminals *)
signature ENTITIES =
sig
  (* The pinned edition of W3C XML Entity Definitions for Characters.

     Example: `version = "3e-20230307"` *)
  val version : string

  (* Standard named entity sets defined by W3C `xml-entity-names` (3e). *)
  datatype set =
      HtmlMathMl
    | W3cAll
    | Xhtml1Lat1
    | Xhtml1Symbol
    | Xhtml1Special
    | IsoLat1
    | IsoLat2
    | IsoNum
    | IsoPub
    | IsoTech
    | IsoDia
    | IsoBox
    | IsoGrk1
    | IsoGrk2
    | IsoGrk3
    | IsoGrk4
    | IsoCyr1
    | IsoCyr2
    | IsoAmsA
    | IsoAmsB
    | IsoAmsC
    | IsoAmsN
    | IsoAmsO
    | IsoAmsR
    | MmlExtra
    | MmlAlias

  (* `lookup name` is the UTF-8 character string of the HTML5 / MathML named
     entity `name` (without `&` or `;`), or `NONE` if `name` is not in the
     2,125-entry `HtmlMathMl` set.

     Example: `lookup "amp" = SOME "&" andalso lookup "copy" = SOME "\194\169" andalso lookup "notAnEntity" = NONE` *)
  val lookup : string -> string option

  (* `lookupIn (s, name)` is the XML DTD replacement string of `name` in the
     entity set `s`, or `NONE` if `s` does not define `name`.

     Example: `lookupIn (Xhtml1Lat1, "nbsp") = SOME "\194\160" andalso lookupIn (Xhtml1Lat1, "alpha") = NONE` *)
  val lookupIn : set * string -> string option

  (* All 2,125 `(name, utf8Value)` pairs of the `HtmlMathMl` set, sorted by
     `name`. *)
  val entries : (string * string) vector

  (* `setEntries s` is the sorted `(name, xmlReplacement)` vector for the
     W3C entity set `s`.

     Example: `Vector.length (setEntries HtmlMathMl) = 2125` *)
  val setEntries : set -> (string * string) vector

  (* `resolveCatalog {publicId, systemId}` matches standard W3C Public IDs or
     System URIs to their offline entity set.

     Recognises W3C and ISO 8879 / ISO 9573-13 Public IDs, and
     `http://www.w3.org/2003/entities/2007/*.ent` (or `xhtml-*.ent`) System
     URIs, returning `NONE` when unrecognised.

     Example: `resolveCatalog {publicId = SOME "-//W3C//ENTITIES Combined Set//EN//XML", systemId = ""} = SOME W3cAll` *)
  val resolveCatalog : {publicId : string option, systemId : string} -> set option

  (* ---- WHATWG HTML5 section 13.5 Character Reference Additions ---- *)

  (* Result of matching an HTML5 named character reference after `&`. *)
  type html_match = {
    name : string,
    value : string,
    consumed : int,
    terminated : bool
  }

  (* `lookupHtmlLegacy name` is the UTF-8 string of legacy reference `name`.

     Matches one of the 106 HTML5 legacy entries permitted without `;`,
     or returns `NONE` if `name` requires a semicolon or is unknown.

     Example: `lookupHtmlLegacy "copy" = SOME "\194\169" andalso lookupHtmlLegacy "notin" = NONE` *)
  val lookupHtmlLegacy : string -> string option

  (* All 106 legacy semicolon-less `(name, utf8Value)` pairs, sorted by `name`.

     Example: `Vector.length htmlLegacyEntries = 106` *)
  val htmlLegacyEntries : (string * string) vector

  (* `matchHtmlPrefix (s, offset)` finds the longest HTML5 named reference.

     Matches `s` starting at byte index `offset` (immediately after `&`),
     checking all 2,231 WHATWG HTML section 13.5 entries (2,125 semicolon-terminated
     and 106 legacy semicolon-less).

     Example: `case matchHtmlPrefix ("notit;rest", 0) of SOME m => #name m = "not" andalso not (#terminated m) andalso #consumed m = 3 | NONE => false` *)
  val matchHtmlPrefix : string * int -> html_match option
end
