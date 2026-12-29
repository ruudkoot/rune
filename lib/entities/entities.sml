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

  fun setIndex s =
    case s of
      HtmlMathMl => 0
    | W3cAll => 1
    | Xhtml1Lat1 => 2
    | Xhtml1Symbol => 3
    | Xhtml1Special => 4
    | IsoLat1 => 5
    | IsoLat2 => 6
    | IsoNum => 7
    | IsoPub => 8
    | IsoTech => 9
    | IsoDia => 10
    | IsoBox => 11
    | IsoGrk1 => 12
    | IsoGrk2 => 13
    | IsoGrk3 => 14
    | IsoGrk4 => 15
    | IsoCyr1 => 16
    | IsoCyr2 => 17
    | IsoAmsA => 18
    | IsoAmsB => 19
    | IsoAmsC => 20
    | IsoAmsN => 21
    | IsoAmsO => 22
    | IsoAmsR => 23
    | MmlExtra => 24
    | MmlAlias => 25

  fun setBit s = Word.<< (0w1, Word.fromInt (setIndex s))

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

  val setCache : (string * string) vector option array = Array.array (26, NONE)

  fun buildSetEntries s =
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

  fun setEntries s =
    let val idx = setIndex s
    in
      case Array.sub (setCache, idx) of
        SOME v => v
      | NONE =>
          let val v = buildSetEntries s
          in Array.update (setCache, idx, SOME v); v end
    end

  fun normalizeSpaces s =
    String.concatWith " " (String.tokens Char.isSpace s)

  fun stripPrefix (pre, s) =
    if String.isPrefix pre s then
      SOME (String.extract (s, String.size pre, NONE))
    else NONE

  fun stripSuffix (suf, s) =
    if String.isSuffix suf s then
      SOME (String.substring (s, 0, String.size s - String.size suf))
    else NONE

  fun stripLanguageSuffix s =
    case stripSuffix ("//EN//XML", s) of
      SOME d => SOME d
    | NONE => stripSuffix ("//EN", s)

  fun matchIsoDesc desc =
    case desc of
      "Added Latin 1" => SOME IsoLat1
    | "Added Latin 2" => SOME IsoLat2
    | "Numeric and Special Graphic" => SOME IsoNum
    | "Publishing" => SOME IsoPub
    | "General Technical" => SOME IsoTech
    | "Diacritical Marks" => SOME IsoDia
    | "Box and Line Drawing" => SOME IsoBox
    | "Greek Letters" => SOME IsoGrk1
    | "Monotoniko Greek" => SOME IsoGrk2
    | "Greek Symbols" => SOME IsoGrk3
    | "Alternative Greek Symbols" => SOME IsoGrk4
    | "Russian Cyrillic" => SOME IsoCyr1
    | "Non-Russian Cyrillic" => SOME IsoCyr2
    | "Added Math Symbols: Arrow Relations" => SOME IsoAmsA
    | "Added Math Symbols: Binary Operators" => SOME IsoAmsB
    | "Added Math Symbols: Delimiters" => SOME IsoAmsC
    | "Added Math Symbols: Negated Relations" => SOME IsoAmsN
    | "Added Math Symbols: Ordinary" => SOME IsoAmsO
    | "Added Math Symbols: Relations" => SOME IsoAmsR
    | _ => NONE

  fun matchPublic pub =
    let val norm = normalizeSpaces pub
    in
      case norm of
        "-//W3C//ENTITIES Combined Set//EN//XML" => SOME W3cAll
      | "-//W3C//ENTITIES HTML MathML Set//EN//XML" => SOME HtmlMathMl
      | "-//W3C//ENTITIES Latin 1 for XHTML//EN" => SOME Xhtml1Lat1
      | "-//W3C//ENTITIES Latin 1 for XHTML//EN//XML" => SOME Xhtml1Lat1
      | "-//W3C//ENTITIES Symbols for XHTML//EN" => SOME Xhtml1Symbol
      | "-//W3C//ENTITIES Symbols for XHTML//EN//XML" => SOME Xhtml1Symbol
      | "-//W3C//ENTITIES Special for XHTML//EN" => SOME Xhtml1Special
      | "-//W3C//ENTITIES Special for XHTML//EN//XML" => SOME Xhtml1Special
      | "-//W3C//ENTITIES MathML Extra//EN//XML" => SOME MmlExtra
      | "-//W3C//ENTITIES MathML Aliases//EN//XML" => SOME MmlAlias
      | "-//W3C//DTD MathML 2.0//EN" => SOME HtmlMathMl
      | "-//W3C//DTD MathML 3.0//EN" => SOME HtmlMathMl
      | "-//W3C//DTD XHTML 1.1 plus MathML 2.0//EN" => SOME HtmlMathMl
      | "-//W3C//DTD XHTML 1.1 plus MathML 2.0 plus SVG 1.1//EN" => SOME HtmlMathMl
      | _ =>
          let
            val isoRest =
              case stripPrefix ("-//W3C//ENTITIES ", norm) of
                SOME r => stripSuffix ("//EN//XML", r)
              | NONE =>
                  (case stripPrefix ("ISO 8879:1986//ENTITIES ", norm) of
                     SOME r => stripLanguageSuffix r
                   | NONE =>
                       (case stripPrefix ("ISO 8879-1986//ENTITIES ", norm) of
                          SOME r => stripLanguageSuffix r
                        | NONE =>
                            (case stripPrefix ("-//ISO 8879:1986//ENTITIES ", norm) of
                               SOME r => stripLanguageSuffix r
                             | NONE =>
                                 (case stripPrefix ("ISO 9573-13:1991//ENTITIES ", norm) of
                                    SOME r => stripLanguageSuffix r
                                  | NONE =>
                                      (case stripPrefix ("-//ISO 9573-13:1991//ENTITIES ", norm) of
                                         SOME r => stripLanguageSuffix r
                                       | NONE => NONE)))))
          in
            case isoRest of
              SOME desc => matchIsoDesc desc
            | NONE => NONE
          end
    end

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
