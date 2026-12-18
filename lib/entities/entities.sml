(* W3C XML Entity Definitions for Characters (docs/plans/lib/xml.md, M3). *)

(* Implements: ENTITIES *)
structure Entities :> ENTITIES =
struct
  val version = EntitiesData.version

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

  fun setBit s =
    let
      val idx =
        case s of
          HtmlMathMl => 0w0
        | W3cAll => 0w1
        | Xhtml1Lat1 => 0w2
        | Xhtml1Symbol => 0w3
        | Xhtml1Special => 0w4
        | IsoLat1 => 0w5
        | IsoLat2 => 0w6
        | IsoNum => 0w7
        | IsoPub => 0w8
        | IsoTech => 0w9
        | IsoDia => 0w10
        | IsoBox => 0w11
        | IsoGrk1 => 0w12
        | IsoGrk2 => 0w13
        | IsoGrk3 => 0w14
        | IsoGrk4 => 0w15
        | IsoCyr1 => 0w16
        | IsoCyr2 => 0w17
        | IsoAmsA => 0w18
        | IsoAmsB => 0w19
        | IsoAmsC => 0w20
        | IsoAmsN => 0w21
        | IsoAmsO => 0w22
        | IsoAmsR => 0w23
        | MmlExtra => 0w24
        | MmlAlias => 0w25
    in
      Word.<< (0w1, idx)
    end

  fun findRow name =
    let
      val t = EntitiesData.table ()
      fun go (lo, hi) =
        if lo >= hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val row as (n, _, _, _) = Vector.sub (t, mid)
          in
            case String.compare (name, n) of
              EQUAL => SOME row
            | LESS => go (lo, mid)
            | GREATER => go (mid + 1, hi)
          end
    in
      go (0, Vector.length t)
    end

  fun lookup name =
    case findRow name of
      SOME (_, bare, _, mask) =>
        if Word.andb (mask, 0w1) <> 0w0 then SOME bare else NONE
    | NONE => NONE

  fun lookupIn (s, name) =
    let val bit = setBit s
    in
      case findRow name of
        SOME (_, _, xmlVal, mask) =>
          if Word.andb (mask, bit) <> 0w0 then SOME xmlVal else NONE
      | NONE => NONE
    end

  val entries : (string * string) vector =
    let
      val t = EntitiesData.table ()
      val n = Vector.length t
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (name, bare, _, mask) = Vector.sub (t, i)
          in
            if Word.andb (mask, 0w1) <> 0w0 then collect (i + 1, (name, bare) :: acc)
            else collect (i + 1, acc)
          end
    in
      collect (0, [])
    end

  fun setEntries s =
    let
      val bit = setBit s
      val t = EntitiesData.table ()
      val n = Vector.length t
      fun collect (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val (name, _, xmlVal, mask) = Vector.sub (t, i)
          in
            if Word.andb (mask, bit) <> 0w0 then collect (i + 1, (name, xmlVal) :: acc)
            else collect (i + 1, acc)
          end
    in
      collect (0, [])
    end

  fun normalizeSpaces s =
    String.concatWith " " (String.tokens Char.isSpace s)

  fun matchPublic pub =
    case normalizeSpaces pub of
      "-//W3C//ENTITIES Combined Set//EN//XML" => SOME W3cAll
    | "-//W3C//ENTITIES HTML MathML Set//EN//XML" => SOME HtmlMathMl
    | "-//W3C//ENTITIES Latin 1 for XHTML//EN" => SOME Xhtml1Lat1
    | "-//W3C//ENTITIES Symbols for XHTML//EN" => SOME Xhtml1Symbol
    | "-//W3C//ENTITIES Special for XHTML//EN" => SOME Xhtml1Special
    | "-//W3C//ENTITIES Added Latin 1//EN//XML" => SOME IsoLat1
    | "-//ISO 8879:1986//ENTITIES Added Latin 1//EN//XML" => SOME IsoLat1
    | "-//W3C//ENTITIES Added Latin 2//EN//XML" => SOME IsoLat2
    | "-//ISO 8879:1986//ENTITIES Added Latin 2//EN//XML" => SOME IsoLat2
    | "-//W3C//ENTITIES Numeric and Special Graphic//EN//XML" => SOME IsoNum
    | "-//ISO 8879:1986//ENTITIES Numeric and Special Graphic//EN//XML" => SOME IsoNum
    | "-//W3C//ENTITIES Publishing//EN//XML" => SOME IsoPub
    | "-//ISO 8879:1986//ENTITIES Publishing//EN//XML" => SOME IsoPub
    | "-//W3C//ENTITIES General Technical//EN//XML" => SOME IsoTech
    | "-//ISO 8879:1986//ENTITIES General Technical//EN//XML" => SOME IsoTech
    | "-//W3C//ENTITIES Diacritical Marks//EN//XML" => SOME IsoDia
    | "-//ISO 8879:1986//ENTITIES Diacritical Marks//EN//XML" => SOME IsoDia
    | "-//W3C//ENTITIES Box and Line Drawing//EN//XML" => SOME IsoBox
    | "-//ISO 8879:1986//ENTITIES Box and Line Drawing//EN//XML" => SOME IsoBox
    | "-//W3C//ENTITIES Greek Letters//EN//XML" => SOME IsoGrk1
    | "-//W3C//ENTITIES Monotoniko Greek//EN//XML" => SOME IsoGrk2
    | "-//W3C//ENTITIES Greek Symbols//EN//XML" => SOME IsoGrk3
    | "-//W3C//ENTITIES Alternative Greek Symbols//EN//XML" => SOME IsoGrk4
    | "-//W3C//ENTITIES Russian Cyrillic//EN//XML" => SOME IsoCyr1
    | "-//W3C//ENTITIES Non-Russian Cyrillic//EN//XML" => SOME IsoCyr2
    | "-//W3C//ENTITIES Added Math Symbols: Arrow Relations//EN//XML" => SOME IsoAmsA
    | "-//W3C//ENTITIES Added Math Symbols: Binary Operators//EN//XML" => SOME IsoAmsB
    | "-//W3C//ENTITIES Added Math Symbols: Delimiters//EN//XML" => SOME IsoAmsC
    | "-//W3C//ENTITIES Added Math Symbols: Negated Relations//EN//XML" => SOME IsoAmsN
    | "-//W3C//ENTITIES Added Math Symbols: Ordinary//EN//XML" => SOME IsoAmsO
    | "-//W3C//ENTITIES Added Math Symbols: Relations//EN//XML" => SOME IsoAmsR
    | "-//W3C//ENTITIES MathML Extra//EN//XML" => SOME MmlExtra
    | "-//W3C//ENTITIES MathML Aliases//EN//XML" => SOME MmlAlias
    | "-//W3C//DTD MathML 2.0//EN" => SOME HtmlMathMl
    | "-//W3C//DTD MathML 3.0//EN" => SOME HtmlMathMl
    | "-//W3C//DTD XHTML 1.1 plus MathML 2.0//EN" => SOME HtmlMathMl
    | "-//W3C//DTD XHTML 1.1 plus MathML 2.0 plus SVG 1.1//EN" => SOME HtmlMathMl
    | _ => NONE

  fun basename s =
    let
      fun lastSlash i =
        if i < 0 then ~1
        else if String.sub (s, i) = #"/" then i
        else lastSlash (i - 1)
      val idx = lastSlash (size s - 1)
    in
      if idx < 0 then s else String.extract (s, idx + 1, NONE)
    end

  fun matchSystem sys =
    case basename sys of
      "w3centities-f.ent" => SOME W3cAll
    | "htmlmathml-f.ent" => SOME HtmlMathMl
    | "xhtml1-lat1.ent" => SOME Xhtml1Lat1
    | "xhtml-lat1.ent" => SOME Xhtml1Lat1
    | "xhtml1-symbol.ent" => SOME Xhtml1Symbol
    | "xhtml-symbol.ent" => SOME Xhtml1Symbol
    | "xhtml1-special.ent" => SOME Xhtml1Special
    | "xhtml-special.ent" => SOME Xhtml1Special
    | "isolat1.ent" => SOME IsoLat1
    | "isolat2.ent" => SOME IsoLat2
    | "isonum.ent" => SOME IsoNum
    | "isopub.ent" => SOME IsoPub
    | "isotech.ent" => SOME IsoTech
    | "isodia.ent" => SOME IsoDia
    | "isobox.ent" => SOME IsoBox
    | "isogrk1.ent" => SOME IsoGrk1
    | "isogrk2.ent" => SOME IsoGrk2
    | "isogrk3.ent" => SOME IsoGrk3
    | "isogrk4.ent" => SOME IsoGrk4
    | "isocyr1.ent" => SOME IsoCyr1
    | "isocyr2.ent" => SOME IsoCyr2
    | "isoamsa.ent" => SOME IsoAmsA
    | "isoamsb.ent" => SOME IsoAmsB
    | "isoamsc.ent" => SOME IsoAmsC
    | "isoamsn.ent" => SOME IsoAmsN
    | "isoamso.ent" => SOME IsoAmsO
    | "isoamsr.ent" => SOME IsoAmsR
    | "mmlextra.ent" => SOME MmlExtra
    | "mmlalias.ent" => SOME MmlAlias
    | "mathml2.dtd" => SOME HtmlMathMl
    | "mathml3.dtd" => SOME HtmlMathMl
    | "xhtml-math11-f.dtd" => SOME HtmlMathMl
    | "xhtml-math-svg.dtd" => SOME HtmlMathMl
    | "xhtml-math-svg-flat.dtd" => SOME HtmlMathMl
    | _ => NONE

  fun resolveCatalog {publicId, systemId} =
    case publicId of
      SOME p =>
        (case matchPublic p of
           SOME s => SOME s
         | NONE => matchSystem systemId)
    | NONE => matchSystem systemId

  type html_match = EntitiesHtml.html_match
  val lookupHtmlLegacy = EntitiesHtml.lookupHtmlLegacy
  val htmlLegacyEntries = EntitiesHtml.htmlLegacyEntries
  val matchHtmlPrefix = EntitiesHtml.matchHtmlPrefix
end
