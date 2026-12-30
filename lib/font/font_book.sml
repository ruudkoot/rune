(* CSS Fonts Level 4 font discovery, optical-size selection, x-height matched
   prose+math typeface pairs, host directory scanning, and codepoint fallback. *)

(* Implements: FONT_BOOK *)
structure FontBook :> FONT_BOOK =
struct
  datatype slant = Upright | Italic | Oblique

  datatype stretch =
      UltraCondensed
    | ExtraCondensed
    | Condensed
    | SemiCondensed
    | NormalStretch
    | SemiExpanded
    | Expanded
    | ExtraExpanded
    | UltraExpanded

  type query = {
    families : string list,
    weight : int,
    slant : slant,
    stretch : stretch,
    monospace : bool
  }

  type face_info = {
    family : string,
    style : string,
    weight : int,
    slant : slant,
    monospace : bool,
    opticalSizePt : real option,
    hasMathTable : bool
  }

  type typeface_pair = {
    prose : query,
    mathFamily : string,
    scaleMathToExHeight : bool
  }

  type entry = {
    font : OpenType.font,
    info : face_info,
    familyLower : string,
    psLower : string,
    stretchClass : int,
    isBuiltin : bool
  }

  type t = {entries : entry list, builtin : entry}

  val defaultQuery : query = {
    families = ["Rune Sans", "sans-serif"],
    weight = 400,
    slant = Upright,
    stretch = NormalStretch,
    monospace = false
  }

  val mathQuery : query = {
    families = ["Latin Modern Math", "DejaVu Math TeX Gyre", "Rune Sans"],
    weight = 400,
    slant = Upright,
    stretch = NormalStretch,
    monospace = false
  }

  val latinModernPair : typeface_pair = {
    prose = {
      families = ["Latin Modern Roman", "DejaVu Serif", "Rune Sans"],
      weight = 400,
      slant = Upright,
      stretch = NormalStretch,
      monospace = false
    },
    mathFamily = "Latin Modern Math",
    scaleMathToExHeight = true
  }

  val dejaVuPair : typeface_pair = {
    prose = {
      families = ["DejaVu Serif", "Rune Sans"],
      weight = 400,
      slant = Upright,
      stretch = NormalStretch,
      monospace = false
    },
    mathFamily = "DejaVu Math TeX Gyre",
    scaleMathToExHeight = true
  }

  (* ---- String & metadata helpers ---- *)

  val toLower = Ascii.toLower

  fun containsSub (hay : string, needle : string) : bool =
    let
      val hn = String.size hay
      val nn = String.size needle
      fun matchAt i =
        let
          fun lp j =
            if j >= nn then true
            else if String.sub (hay, i + j) = String.sub (needle, j) then lp (j + 1)
            else false
        in lp 0 end
      fun scan i =
        if i + nn > hn then false
        else if matchAt i then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun findNameId (recs : OpenType.name_record list, wantId : int) : string option =
    let
      fun score (r : OpenType.name_record) =
        if #nameId r <> wantId orelse String.size (#text r) = 0 then ~1
        else if #platformId r = 3 andalso #languageId r = 0x0409 then 100
        else if #platformId r = 3 then 80
        else if #platformId r = 0 then 60
        else if #platformId r = 1 andalso #languageId r = 0 then 40
        else 10
      fun pick ([], bestScore, bestText) = bestText
        | pick (r :: rs, bestScore, bestText) =
            let val sc = score r
            in
              if sc > bestScore then pick (rs, sc, SOME (#text r))
              else pick (rs, bestScore, bestText)
            end
    in
      pick (recs, 0, NONE)
    end

  fun parseLeadingOptSize (s : string) : real option =
    let
      val n = String.size s
      fun skipSp i = if i < n andalso String.sub (s, i) = #" " then skipSp (i + 1) else i
      val i0 = skipSp 0
      fun readDigits (i, acc, count) =
        if i < n andalso Char.isDigit (String.sub (s, i)) then
          let
            val d = Char.ord (String.sub (s, i)) - 48
            val acc' = if acc > 1000 then acc else acc * 10 + d
          in
            readDigits (i + 1, acc', count + 1)
          end
        else (i, acc, count)
      val (i1, v, cnt) = readDigits (i0, 0, 0)
    in
      if cnt > 0 andalso v >= 4 andalso v <= 72
         andalso (i1 = n orelse String.sub (s, i1) = #" " orelse String.sub (s, i1) = #"-")
      then SOME (Real.fromInt v)
      else NONE
    end

  fun parsePsOptSize (ps : string) : real option =
    let
      val n = String.size ps
      fun findDash i =
        if i >= n then n
        else if String.sub (ps, i) = #"-" then i
        else findDash (i + 1)
      val dPos = findDash 0
      fun scanBack i =
        if i > 0 andalso Char.isDigit (String.sub (ps, i - 1)) then scanBack (i - 1)
        else i
      val startPos = scanBack dPos
    in
      if startPos < dPos then
        let
          val sub = String.substring (ps, startPos, dPos - startPos)
        in
          case Int.fromString sub of
            SOME v => if v >= 4 andalso v <= 72 then SOME (Real.fromInt v) else NONE
          | NONE => NONE
        end
      else NONE
    end

  fun extractEntry (font : OpenType.font, isBuiltin : bool) : entry =
    let
      val recs = OpenType.names font
      val m = OpenType.metrics font
      val family =
        case findNameId (recs, 16) of
          SOME s => s
        | NONE =>
            (case OpenType.familyName font of
               SOME s => s
             | NONE => "Unknown")
      val style =
        case findNameId (recs, 17) of
          SOME s => s
        | NONE =>
            (case OpenType.styleName font of
               SOME s => s
             | NONE => "Regular")
      val psName =
        case OpenType.postScriptName font of
          SOME s => s
        | NONE => ""
      val famL = toLower family
      val styL = toLower style
      val psL = toLower psName
      val weight =
        case #weightClass m of
          SOME w => if w > 0 then w else 400
        | NONE =>
            if containsSub (styL, "black") orelse containsSub (styL, "heavy") then 900
            else if containsSub (styL, "extrabold") then 800
            else if containsSub (styL, "semibold") orelse containsSub (styL, "demi") then 600
            else if containsSub (styL, "bold") orelse Word.andb (Word.fromInt (#macStyle m), 0w1) <> 0w0 then 700
            else if containsSub (styL, "medium") then 500
            else if containsSub (styL, "extralight") then 200
            else if containsSub (styL, "light") then 300
            else if containsSub (styL, "thin") then 100
            else 400
      val slant =
        if containsSub (styL, "oblique") orelse containsSub (famL, "slanted")
           orelse containsSub (psL, "oblique") orelse containsSub (psL, "slant") then
          Oblique
        else if containsSub (styL, "italic") orelse containsSub (psL, "italic")
                orelse Word.andb (Word.fromInt (#macStyle m), 0w2) <> 0w0
                orelse Real.abs (#italicAngle m) > 0.5 then
          Italic
        else Upright
      val mono =
        FontOtTables.isFixedPitch font
        orelse (containsSub (famL, "mono") andalso not (containsSub (famL, "prop")))
        orelse containsSub (famL, "courier")
      val optSize =
        case parseLeadingOptSize style of
          SOME pt => SOME pt
        | NONE =>
            (case FontOtTables.readOpticalSizeFromGpos font of
               SOME pt => SOME pt
             | NONE => parsePsOptSize psName)
      val hasMath = Option.isSome (OpenType.rawTable (font, "MATH"))
      val stretchCls =
        case OpenType.rawTable (font, "OS/2") of
          SOME os2 =>
            if Word8Vector.length os2 >= 8 then FontOtTables.u16 (os2, 6)
            else 5
        | NONE => 5
      val info : face_info = {
        family = family,
        style = style,
        weight = weight,
        slant = slant,
        monospace = mono,
        opticalSizePt = optSize,
        hasMathTable = hasMath
      }
    in
      {
        font = font,
        info = info,
        familyLower = famL,
        psLower = psL,
        stretchClass = stretchCls,
        isBuiltin = isBuiltin
      }
    end

  fun makeBuiltinEntry () : entry =
    extractEntry (FontBuiltin.defaultFont (), true)

  fun default () : t =
    let val b = makeBuiltinEntry ()
    in {entries = [b], builtin = b} end

  fun addFont (book : t, font : OpenType.font) : t =
    let val e = extractEntry (font, false)
    in {entries = e :: #entries book, builtin = #builtin book} end

  fun addFontBytes (book : t, bytes : Word8Vector.vector) : t =
    let
      val parsed = OpenType.parseCollection bytes
      fun foldVec (i, b) =
        if i >= Vector.length parsed then b
        else foldVec (i + 1, addFont (b, Vector.sub (parsed, i)))
    in
      foldVec (0, book)
    end

  (* Guard against unbounded font file reads (~64 MiB max per face/collection). *)
  val maxFontFileBytes : IntInf.int = 67108864

  fun readAllBytes (path : string) : Word8Vector.vector option =
    SOME (FileIo.readBytesBounded (maxFontFileBytes, path))
    handle FileIo.FileTooLarge _ => NONE
         | IO.Io _ => NONE
         | OS.SysErr _ => NONE

  fun hasFontExt (name : string) : bool =
    let
      val lo = toLower name
      val n = String.size lo
    in
      if n < 5 then false
      else
        let val ext = String.substring (lo, n - 4, 4)
        in ext = ".ttf" orelse ext = ".otf" orelse ext = ".ttc" orelse ext = ".otc" end
    end

  val sortStrings : string list -> string list =
    ListSort.sort String.compare

  val maxScanFiles : int = 4096

  fun collectFontFiles (dir : string, depth : int) : string list =
    let
      val found = ref 0
      fun walkDir (curDir : string, d : int, acc : string list) : string list =
        if d > 6 orelse !found >= maxScanFiles then acc
        else
          let
            val isD = OS.FileSys.isDir curDir handle OS.SysErr _ => false
          in
            if not isD then acc
            else
              let
                val ds = OS.FileSys.openDir curDir
                fun readAll ns =
                  case OS.FileSys.readDir ds of
                    NONE => ns
                  | SOME nm =>
                      if nm = "." orelse nm = ".." then readAll ns
                      else readAll (nm :: ns)
                val names = sortStrings (readAll [] handle ex => (OS.FileSys.closeDir ds; raise ex))
                val () = OS.FileSys.closeDir ds
                fun walk ([], a) = a
                  | walk (nm :: rest, a) =
                      if !found >= maxScanFiles then a
                      else
                        let
                          val full = curDir ^ "/" ^ nm
                          val subIsDir = OS.FileSys.isDir full handle OS.SysErr _ => false
                        in
                          if subIsDir then
                            walk (rest, walkDir (full, d + 1, a))
                          else if hasFontExt nm then
                            (found := !found + 1; walk (rest, full :: a))
                          else
                            walk (rest, a)
                        end
              in
                walk (names, acc)
              end
              handle OS.SysErr _ => acc
          end
    in
      List.rev (walkDir (dir, depth, []))
    end

  fun addFontFiles (book : t, paths : string list) : t =
    List.foldl (fn (p, b) =>
      case readAllBytes p of
        NONE => b
      | SOME bytes =>
          (addFontBytes (b, bytes)
           handle OpenType.OpenTypeError _ => b))
      book paths

  fun addDirectory (book : t, dir : string) : t =
    addFontFiles (book, collectFontFiles (dir, 0))

  val systemFontsCache : t option ref = ref NONE

  fun dedupStrings (xs : string list) : string list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: r, seen, acc) =
            if StringSet.member (seen, x) then go (r, seen, acc)
            else go (r, StringSet.add (seen, x), x :: acc)
    in go (xs, StringSet.empty, []) end

  fun withSystemFonts () : t =
    case !systemFontsCache of
      SOME b => b
    | NONE =>
        let
          val dirs = [
            "/usr/share/texmf/fonts/opentype/public/lm",
            "/usr/share/texmf/fonts/opentype/public/lm-math",
            "/usr/share/fonts/truetype/dejavu",
            "/usr/share/fonts"
          ]
          val allPaths = dedupStrings (List.concat (List.map (fn d => collectFontFiles (d, 0)) dirs))
          val b = addFontFiles (default (), allPaths)
          val () = systemFontsCache := SOME b
        in
          b
        end

  fun faces (book : t) : face_info list =
    List.map #info (#entries book)

  (* ---- CSS Fonts Level 4 scoring & optical-size resolution ---- *)

  fun stretchToClass UltraCondensed = 1
    | stretchToClass ExtraCondensed = 2
    | stretchToClass Condensed = 3
    | stretchToClass SemiCondensed = 4
    | stretchToClass NormalStretch = 5
    | stretchToClass SemiExpanded = 6
    | stretchToClass Expanded = 7
    | stretchToClass ExtraExpanded = 8
    | stretchToClass UltraExpanded = 9

  fun expandFamilyAliases (fams : string list) : string list =
    let
      fun expandOne f =
        case toLower f of
          "serif" => ["latin modern roman", "dejavu serif", "liberation serif", "noto serif", "rune sans"]
        | "sans-serif" => ["latin modern sans", "dejavu sans", "liberation sans", "noto sans", "rune sans"]
        | "monospace" => ["latin modern mono", "dejavu sans mono", "liberation mono", "rune sans"]
        | "math" => ["latin modern math", "dejavu math tex gyre", "rune sans"]
        | lo => [lo]
    in
      List.concat (List.map expandOne fams)
    end

  fun familyRank (e : entry, expandedFams : string list) : int =
    let
      fun find (i, []) = 10000
        | find (i, f :: fs) =
            if #familyLower e = f orelse #psLower e = f then i
            else find (i + 1, fs)
    in
      find (0, expandedFams)
    end

  fun slantPenalty (want : slant, got : slant) : int =
    if want = got then 0
    else
      case (want, got) of
        (Italic, Oblique) => 1
      | (Oblique, Italic) => 1
      | _ => 5

  fun weightPenalty (want0 : int, got0 : int) : int =
    let
      val want = Int.max (1, Int.min (1000, want0))
      val got = Int.max (1, Int.min (1000, got0))
    in
      if want = got then 0
      else if want >= 400 andalso want <= 500 then
        if got >= 400 andalso got <= 500 then Int.abs (got - want)
        else 100 + Int.abs (got - want)
      else if want < 400 then
        if got < want then want - got
        else 200 + (got - want)
      else
        if got > want then got - want
        else 200 + (want - got)
    end

  fun scoreEntry (q : query, expandedFams : string list, optTargetPt : real option, e : entry)
      : real =
    let
      val fr = familyRank (e, expandedFams)
      val monoPen =
        if #monospace q andalso not (#monospace (#info e)) then 5000.0
        else if (not (#monospace q)) andalso #monospace (#info e) andalso fr >= 10000 then 2000.0
        else 0.0
      val slPen = Real.fromInt (slantPenalty (#slant q, #slant (#info e))) * 1000.0
      val stPen = Real.fromInt (Int.abs (stretchToClass (#stretch q) - #stretchClass e)) * 200.0
      val wtPen = Real.fromInt (weightPenalty (#weight q, #weight (#info e)))
      val validTarget =
        case optTargetPt of
          SOME t => if Real.isFinite t andalso t > 0.0 then SOME t else NONE
        | NONE => NONE
      val optPen =
        case validTarget of
          NONE =>
            (case #opticalSizePt (#info e) of
               SOME pt => Real.abs (pt - 10.0) * 5.0
             | NONE => 0.0)
        | SOME target =>
            (case #opticalSizePt (#info e) of
               SOME pt => Real.abs (pt - target) * 25.0
             | NONE => 15.0)
      val builtinBias = if #isBuiltin e andalso fr >= 10000 then 50000.0 else 0.0
    in
      Real.fromInt fr * 100000.0 + monoPen + slPen + stPen + wtPen + optPen + builtinBias
    end

  fun pickBest (book : t, q : query, optTargetPt : real option, pred : entry -> bool) : entry option =
    let
      val expanded = expandFamilyAliases (#families q)
      fun lp ([], best) = best
        | lp (e :: es, best) =
            if not (pred e) then lp (es, best)
            else
              let val sc = scoreEntry (q, expanded, optTargetPt, e)
              in
                case best of
                  NONE => lp (es, SOME (sc, e))
                | SOME (bsc, _) =>
                    if sc < bsc then lp (es, SOME (sc, e))
                    else lp (es, best)
              end
    in
      Option.map #2 (lp (#entries book, NONE))
    end

  fun resolveOptical (book : t, q : query, sizePt : real) : OpenType.font =
    case pickBest (book, q, SOME sizePt, fn _ => true) of
      SOME e => #font e
    | NONE => #font (#builtin book)

  fun resolve (book : t, q : query) : OpenType.font =
    case pickBest (book, q, NONE, fn _ => true) of
      SOME e => #font e
    | NONE => #font (#builtin book)

  fun resolveForCodepoint (book : t, q : query, cp : int) : OpenType.font =
    let
      val primary = resolve (book, q)
    in
      if Option.isSome (OpenType.glyphId (primary, cp)) then primary
      else
        case pickBest (book, q, NONE, fn e => Option.isSome (OpenType.glyphId (#font e, cp))) of
          SOME e => #font e
        | NONE => primary
    end

  fun mathFont (book : t) : OpenType.font =
    let
      val preferred = ["latin modern math", "dejavu math tex gyre", "stix two math", "xits math", "cambria math"]
      fun findPref [] = NONE
        | findPref (nm :: rest) =
            (case List.find (fn e => #familyLower e = nm) (#entries book) of
               SOME e => SOME (#font e)
             | NONE => findPref rest)
    in
      case findPref preferred of
        SOME f => f
      | NONE =>
          (case List.find (fn e =>
             (not (#isBuiltin e))
             andalso #hasMathTable (#info e)
             andalso containsSub (#familyLower e, "math")) (#entries book) of
             SOME e => #font e
           | NONE => #font (#builtin book))
    end

  fun normalizedXHeight (font : OpenType.font) : real =
    let
      val m = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
    in
      case #xHeight m of
        SOME xh => if xh > 0 then Real.fromInt xh / upm else 0.5
      | NONE =>
          (case OpenType.glyphId (font, Char.ord #"x") of
             NONE => 0.5
           | SOME gid =>
               let val out = OpenTypeOutline.glyphOutline (font, gid)
               in
                 case #bbox out of
                   Geom2d.Box b => if #maxY b > 0.0 then #maxY b / upm else 0.5
                 | Geom2d.EmptyBox => 0.5
               end
               handle OpenType.OpenTypeError _ => 0.5)
    end

  fun resolveMath (book : t, pair : typeface_pair, sizePt : real)
      : {font : OpenType.font, effectiveSizePt : real} =
    let
      val wantMath = toLower (#mathFamily pair)
      val mFont =
        case List.find (fn e => #familyLower e = wantMath) (#entries book) of
          SOME e => #font e
        | NONE => mathFont book
      val effSize =
        if not (Real.isFinite sizePt) orelse sizePt <= 0.0 then 0.0
        else if not (#scaleMathToExHeight pair) then sizePt
        else
          let
            val proseFont = resolveOptical (book, #prose pair, sizePt)
            val exProse = normalizedXHeight proseFont
            val exMath = normalizedXHeight mFont
            val ratio = if exMath > 0.05 then exProse / exMath else 1.0
            val clamped = Real.max (0.5, Real.min (2.0, ratio))
          in
            sizePt * clamped
          end
    in
      {font = mFont, effectiveSizePt = effSize}
    end
end
