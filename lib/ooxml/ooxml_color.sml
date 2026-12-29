(* DrawingML, WordprocessingML, and SpreadsheetML color model, 28 transforms,
   Themes, and lib/color bridge (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_COLOR *)
structure OoxmlColor :> OOXML_COLOR =
struct
  datatype scheme_slot =
      Dk1 | Lt1 | Dk2 | Lt2
    | Accent1 | Accent2 | Accent3 | Accent4 | Accent5 | Accent6
    | Hlink | FolHlink
    | Bg1 | Tx1 | Bg2 | Tx2 | PhClr

  datatype color_transform =
      Tint of real | Shade of real
    | Alpha of real | AlphaMod of real | AlphaOff of real
    | Hue of real | HueMod of real | HueOff of real
    | Sat of real | SatMod of real | SatOff of real
    | Lum of real | LumMod of real | LumOff of real
    | Red of real | RedMod of real | RedOff of real
    | Green of real | GreenMod of real | GreenOff of real
    | Blue of real | BlueMod of real | BlueOff of real
    | Comp | Inv | Gray | Gamma | InvGamma

  datatype color_spec =
      Srgb of string * color_transform list
    | Scrgb of {r : real, g : real, b : real, transforms : color_transform list}
    | Hsl of {h : real, s : real, l : real, transforms : color_transform list}
    | Preset of string * color_transform list
    | System of {name : string, lastClr : string option, transforms : color_transform list}
    | Scheme of scheme_slot * color_transform list
    | ExcelIndexed of int * real option

  type font_collection = {
    latin : string,
    eastAsia : string,
    complexScript : string,
    scripts : (string * string) list
  }

  type theme = {
    name : string,
    clrSchemeName : string,
    colors : (scheme_slot * color_spec) list,
    fontSchemeName : string,
    majorFont : font_collection,
    minorFont : font_collection,
    raw : Xml.document option
  }

  type color_map = (scheme_slot * scheme_slot) list

  fun slotToName s =
    case s of
      Dk1 => "dk1" | Lt1 => "lt1" | Dk2 => "dk2" | Lt2 => "lt2"
    | Accent1 => "accent1" | Accent2 => "accent2" | Accent3 => "accent3"
    | Accent4 => "accent4" | Accent5 => "accent5" | Accent6 => "accent6"
    | Hlink => "hlink" | FolHlink => "folHlink"
    | Bg1 => "bg1" | Tx1 => "tx1" | Bg2 => "bg2" | Tx2 => "tx2" | PhClr => "phClr"

  fun slotFromName s =
    case s of
      "dk1" => SOME Dk1 | "lt1" => SOME Lt1 | "dk2" => SOME Dk2 | "lt2" => SOME Lt2
    | "accent1" => SOME Accent1 | "accent2" => SOME Accent2 | "accent3" => SOME Accent3
    | "accent4" => SOME Accent4 | "accent5" => SOME Accent5 | "accent6" => SOME Accent6
    | "hlink" => SOME Hlink | "folHlink" => SOME FolHlink
    | "bg1" => SOME Bg1 | "tx1" => SOME Tx1 | "bg2" => SOME Bg2 | "tx2" => SOME Tx2
    | "phClr" => SOME PhClr | _ => NONE

  val defaultOfficeTheme : theme = {
    name = "Office Theme",
    clrSchemeName = "Office",
    colors = [
      (Dk1, System {name = "windowText", lastClr = SOME "000000", transforms = []}),
      (Lt1, System {name = "window", lastClr = SOME "FFFFFF", transforms = []}),
      (Dk2, Srgb ("44546A", [])),
      (Lt2, Srgb ("E7E6E6", [])),
      (Accent1, Srgb ("4472C4", [])),
      (Accent2, Srgb ("ED7D31", [])),
      (Accent3, Srgb ("A5A5A5", [])),
      (Accent4, Srgb ("FFC000", [])),
      (Accent5, Srgb ("5B9BD5", [])),
      (Accent6, Srgb ("70AD47", [])),
      (Hlink, Srgb ("0563C1", [])),
      (FolHlink, Srgb ("954F72", []))
    ],
    fontSchemeName = "Office",
    majorFont = {latin = "Calibri Light", eastAsia = "", complexScript = "", scripts = []},
    minorFont = {latin = "Calibri", eastAsia = "", complexScript = "", scripts = []},
    raw = NONE
  }

  (* Legacy 64-entry Excel indexed color palette (ECMA-376 section 18.8.27) *)
  val excelPalette : string vector = Vector.fromList [
    "000000","FFFFFF","FF0000","00FF00","0000FF","FFFF00","FF00FF","00FFFF",
    "000000","FFFFFF","FF0000","00FF00","0000FF","FFFF00","FF00FF","00FFFF",
    "800000","008000","000080","808000","800080","008080","C0C0C0","808080",
    "9999FF","993366","FFFFCC","CCFFFF","660066","FF8080","0066CC","CCCCFF",
    "000080","FF00FF","FFFF00","00FFFF","800080","800000","008080","0000FF",
    "00CCFF","CCFFFF","CCFFCC","FFFF99","99CCFF","FF99CC","CC99FF","FFCC99",
    "3366FF","33CCCC","99CC00","FFCC00","FF9900","FF6600","666699","969696",
    "003366","339966","003300","333300","993300","993366","333399","333333"
  ]

  fun clamp01 x =
    if Real.isNan x then 0.0
    else if x < 0.0 then 0.0
    else if x > 1.0 then 1.0
    else x

  fun wrap360 h =
    if not (Real.isFinite h) then 0.0
    else
      let
        val r = Real.rem (h, 360.0)
        val r1 = if r < 0.0 then r + 360.0 else r
      in
        if r1 >= 360.0 orelse Real.== (r1, 0.0) then 0.0 else r1
      end

  fun parseHexColor (s : string) : Color.t =
    let
      val t = Ascii.trim s
      val cleaned =
        if String.size t > 0 andalso String.sub (t, 0) = #"#" then String.extract (t, 1, NONE)
        else t
      val n = String.size cleaned
      val cssHexOpt =
        if n = 6 then SOME ("#" ^ cleaned)
        else if n = 8 then
          (* OOXML AARRGGBB -> CSS #RRGGBBAA *)
          SOME ("#" ^ String.extract (cleaned, 2, NONE) ^ String.substring (cleaned, 0, 2))
        else NONE
    in
      case Option.mapPartial Color.fromHex cssHexOpt of
        SOME c => c
      | NONE => Color.fromRgb8 (0, 0, 0)
    end

  fun presetColor (name : string) : Color.t option =
    let
      val low = Ascii.toLower (Ascii.trim name)
      val alias =
        case low of
          "dkblue" => "darkblue" | "dkcyan" => "darkcyan" | "dkgoldenrod" => "darkgoldenrod"
        | "dkgray" => "darkgray" | "dkgreen" => "darkgreen" | "dkgrey" => "darkgrey"
        | "dkkhaki" => "darkkhaki" | "dkmagenta" => "darkmagenta" | "dkolivegreen" => "darkolivegreen"
        | "dkorange" => "darkorange" | "dkorchid" => "darkorchid" | "dkred" => "darkred"
        | "dksalmon" => "darksalmon" | "dkseagreen" => "darkseagreen" | "dkslateblue" => "darkslateblue"
        | "dkslategray" => "darkslategray" | "dkslategrey" => "darkslategrey" | "dkturquoise" => "darkturquoise"
        | "dkviolet" => "darkviolet" | "ltblue" => "lightblue" | "ltcoral" => "lightcoral"
        | "ltcyan" => "lightcyan" | "ltgoldenrodyellow" => "lightgoldenrodyellow"
        | "ltgray" => "lightgray" | "ltgreen" => "lightgreen" | "ltgrey" => "lightgrey"
        | "ltpink" => "lightpink" | "ltsalmon" => "lightsalmon" | "ltseagreen" => "lightseagreen"
        | "ltskyblue" => "lightskyblue" | "ltslategray" => "lightslategray"
        | "ltslategrey" => "lightslategrey" | "ltsteelblue" => "lightsteelblue"
        | "ltyellow" => "lightyellow" | "medaquamarine" => "mediumaquamarine"
        | "medblue" => "mediumblue" | "medorchid" => "mediumorchid" | "medpurple" => "mediumpurple"
        | "medseagreen" => "mediumseagreen" | "medslateblue" => "mediumslateblue"
        | "medspringgreen" => "mediumspringgreen" | "medturquoise" => "mediumturquoise"
        | "medvioletred" => "mediumvioletred" | _ => low
    in
      if alias = "transparent" orelse alias = "rebeccapurple" then NONE
      else Color.named alias
    end

  fun systemColorDefault (name : string) : Color.t =
    case Ascii.toLower (Ascii.trim name) of
      "window" => Color.fromRgb8 (255, 255, 255)
    | "windowtext" => Color.fromRgb8 (0, 0, 0)
    | "btnface" => Color.fromRgb8 (240, 240, 240)
    | "btntext" => Color.fromRgb8 (0, 0, 0)
    | "btnhighlight" => Color.fromRgb8 (255, 255, 255)
    | "btnshadow" => Color.fromRgb8 (160, 160, 160)
    | "highlight" => Color.fromRgb8 (0, 120, 215)
    | "highlighttext" => Color.fromRgb8 (255, 255, 255)
    | "graytext" => Color.fromRgb8 (109, 109, 109)
    | "infobk" => Color.fromRgb8 (255, 255, 225)
    | "infotext" => Color.fromRgb8 (0, 0, 0)
    | "menu" => Color.fromRgb8 (240, 240, 240)
    | "menutext" => Color.fromRgb8 (0, 0, 0)
    | "captiontext" => Color.fromRgb8 (0, 0, 0)
    | "activecaption" => Color.fromRgb8 (153, 180, 209)
    | "inactivecaption" => Color.fromRgb8 (191, 205, 219)
    | _ => Color.fromRgb8 (0, 0, 0)

  fun excelIndexedColor (idx : int) : Color.t option =
    if idx >= 0 andalso idx < Vector.length excelPalette then
      SOME (parseHexColor (Vector.sub (excelPalette, idx)))
    else NONE

  fun applyTransform (tr : color_transform, c : Color.t) : Color.t =
    case tr of
      Tint f =>
        let val {r, g, b, a} = Color.toLinearRgb c
        in Color.fromLinearRgb {r = clamp01 (r * f + (1.0 - f)), g = clamp01 (g * f + (1.0 - f)), b = clamp01 (b * f + (1.0 - f)), a = a} end
    | Shade f =>
        let val {r, g, b, a} = Color.toLinearRgb c
        in Color.fromLinearRgb {r = clamp01 (r * f), g = clamp01 (g * f), b = clamp01 (b * f), a = a} end
    | Alpha v =>
        let val {r, g, b, ...} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = b, a = clamp01 v} end
    | AlphaMod v =>
        let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = b, a = clamp01 (a * v)} end
    | AlphaOff v =>
        let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = b, a = clamp01 (a + v)} end
    | Hue deg =>
        let val {s, l, a, ...} = Color.toHsl c in Color.fromHsl {h = wrap360 deg, s = s, l = l, a = a} end
    | HueMod v =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = wrap360 (h * v), s = s, l = l, a = a} end
    | HueOff deg =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = wrap360 (h + deg), s = s, l = l, a = a} end
    | Sat v =>
        let val {h, l, a, ...} = Color.toHsl c in Color.fromHsl {h = h, s = clamp01 v, l = l, a = a} end
    | SatMod v =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = h, s = clamp01 (s * v), l = l, a = a} end
    | SatOff v =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = h, s = clamp01 (s + v), l = l, a = a} end
    | Lum v =>
        let val {h, s, a, ...} = Color.toHsl c in Color.fromHsl {h = h, s = s, l = clamp01 v, a = a} end
    | LumMod v =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = h, s = s, l = clamp01 (l * v), a = a} end
    | LumOff v =>
        let val {h, s, l, a} = Color.toHsl c in Color.fromHsl {h = h, s = s, l = clamp01 (l + v), a = a} end
    | Red v => let val {g, b, a, ...} = Color.toSrgb c in Color.fromSrgb {r = clamp01 v, g = g, b = b, a = a} end
    | RedMod v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = clamp01 (r * v), g = g, b = b, a = a} end
    | RedOff v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = clamp01 (r + v), g = g, b = b, a = a} end
    | Green v => let val {r, b, a, ...} = Color.toSrgb c in Color.fromSrgb {r = r, g = clamp01 v, b = b, a = a} end
    | GreenMod v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = clamp01 (g * v), b = b, a = a} end
    | GreenOff v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = clamp01 (g + v), b = b, a = a} end
    | Blue v => let val {r, g, a, ...} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = clamp01 v, a = a} end
    | BlueMod v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = clamp01 (b * v), a = a} end
    | BlueOff v => let val {r, g, b, a} = Color.toSrgb c in Color.fromSrgb {r = r, g = g, b = clamp01 (b + v), a = a} end
    | Comp =>
        let val {r, g, b, a} = Color.toSrgb c
            val mx = Real.max (r, Real.max (g, b))
            val mn = Real.min (r, Real.min (g, b))
            val s = mx + mn
        in Color.fromSrgb {r = clamp01 (s - r), g = clamp01 (s - g), b = clamp01 (s - b), a = a} end
    | Inv =>
        let val {r, g, b, a} = Color.toSrgb c
        in Color.fromSrgb {r = clamp01 (1.0 - r), g = clamp01 (1.0 - g), b = clamp01 (1.0 - b), a = a} end
    | Gray =>
        let val {r, g, b, a} = Color.toSrgb c
            val y = clamp01 (0.2126 * r + 0.7152 * g + 0.0722 * b)
        in Color.fromSrgb {r = y, g = y, b = y, a = a} end
    | Gamma =>
        let val {r, g, b, a} = Color.toSrgb c
        in Color.fromLinearRgb {r = r, g = g, b = b, a = a} end
    | InvGamma =>
        let val {r, g, b, a} = Color.toLinearRgb c
        in Color.fromSrgb {r = r, g = g, b = b, a = a} end

  fun resolve {theme, colorMap, phClr} (spec : color_spec) : Color.t =
    let
      fun applyAll (base, trs) = List.foldl applyTransform base trs
      fun mapSlot s =
        case List.find (fn (k, _) => k = s) colorMap of
          SOME (_, mapped) => mapped
        | NONE =>
            (case s of Bg1 => Lt1 | Tx1 => Dk1 | Bg2 => Lt2 | Tx2 => Dk2 | other => other)
      fun resolveWith (visited : scheme_slot list) (sp0 : color_spec) : Color.t =
        case sp0 of
          Srgb (hex, trs) => applyAll (parseHexColor hex, trs)
        | Scrgb {r, g, b, transforms} => applyAll (Color.fromLinearRgb {r = clamp01 r, g = clamp01 g, b = clamp01 b, a = 1.0}, transforms)
        | Hsl {h, s, l, transforms} => applyAll (Color.fromHsl {h = wrap360 h, s = clamp01 s, l = clamp01 l, a = 1.0}, transforms)
        | Preset (nm, trs) => applyAll (Option.getOpt (presetColor nm, Color.fromRgb8 (0, 0, 0)), trs)
        | System {name, lastClr, transforms} =>
            let
              val base =
                case lastClr of
                  SOME h => parseHexColor h
                | NONE => systemColorDefault name
            in applyAll (base, transforms) end
        | Scheme (PhClr, trs) => applyAll (Option.getOpt (phClr, Color.fromRgb8 (0, 0, 0)), trs)
        | Scheme (sl, trs) =>
            let
              val eff = mapSlot sl
            in
              if List.exists (fn v => v = eff) visited orelse length visited >= 16 then
                applyAll (Color.fromRgb8 (0, 0, 0), trs)
              else
                let
                  val th = Option.getOpt (theme, defaultOfficeTheme)
                  val base =
                    case List.find (fn (k, _) => k = eff) (#colors th) of
                      SOME (_, sp) => resolveWith (eff :: visited) sp
                    | NONE => Color.fromRgb8 (0, 0, 0)
                in applyAll (base, trs) end
            end
        | ExcelIndexed (idx, tintOpt) =>
            let val base = Option.getOpt (excelIndexedColor idx, Color.fromRgb8 (0, 0, 0))
            in
              case tintOpt of
                NONE => base
              | SOME t =>
                  if not (Real.isFinite t) then base
                  else
                    let
                      val tc = if t < ~1.0 then ~1.0 else if t > 1.0 then 1.0 else t
                      val {h, s, l, a} = Color.toHsl base
                      val l' = if tc < 0.0 then l * (1.0 + tc) else l * (1.0 - tc) + tc
                    in Color.fromHsl {h = h, s = s, l = clamp01 l', a = a} end
            end
    in
      resolveWith [] spec
    end

  (* ---- XML parsing & serialization ---- *)

  fun isAsciiDigit c = c >= #"0" andalso c <= #"9"

  fun parseStrictInf (raw : string) : IntInf.int option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 orelse n > 32 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            if i >= n then true
            else if isAsciiDigit (String.sub (s, i)) then allDigits (i + 1)
            else false
        in
          if start >= n orelse not (allDigits start) then NONE
          else
            let val body = String.extract (s, start, NONE)
            in IntInf.fromString (if neg then "~" ^ body else body) end
        end
    end

  (* Strict ASCII real parser: rejects SML '~', trailing junk, NaN/Inf;
     normalizes "1.e5" -> "1.0e5", "1." -> "1.0", ".5" -> "0.5" for Real.fromString. *)
  fun parseStrictReal (raw : string) : real option =
    let
      val s = Ascii.trim raw
      val n = String.size s
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 orelse n > 64 then NONE
      else
        let
          val (neg, i0) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          val i1 = scanDigits i0
          val hasInt = i1 > i0
          val (hasDot, fracStart, i2) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              (true, i1 + 1, scanDigits (i1 + 1))
            else (false, i1, i1)
          val hasFrac = hasDot andalso i2 > fracStart
        in
          if not hasInt andalso not hasFrac then NONE
          else
            let
              val intPart = if hasInt then String.substring (s, i0, i1 - i0) else "0"
              val fracPart =
                if hasFrac then "." ^ String.substring (s, fracStart, i2 - fracStart)
                else if hasDot then ".0"
                else ""
              val (expOk, expPart) =
                if i2 = n then (true, "")
                else if String.sub (s, i2) = #"e" orelse String.sub (s, i2) = #"E" then
                  let
                    val (eNeg, e0) =
                      if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"-" then (true, i2 + 2)
                      else if i2 + 1 < n andalso String.sub (s, i2 + 1) = #"+" then (false, i2 + 2)
                      else (false, i2 + 1)
                    val e1 = scanDigits e0
                  in
                    if e1 > e0 andalso e1 = n then
                      (true, "e" ^ (if eNeg then "~" else "") ^ String.substring (s, e0, e1 - e0))
                    else (false, "")
                  end
                else (false, "")
            in
              if not expOk then NONE
              else
                let
                  val smlStr = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
                in
                  case Real.fromString smlStr of
                    SOME r => if Real.isFinite r then SOME r else NONE
                  | NONE => NONE
                end
            end
        end
    end

  fun parsePctVal s =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n > 0 andalso String.sub (t, n - 1) = #"%" then
        Option.map (fn r => r / 100.0) (parseStrictReal (String.substring (t, 0, n - 1)))
      else
        Option.map OoxmlUnit.pct1000ToFrac (parseStrictInf t)
    end

  fun parseAngleVal s =
    Option.map OoxmlUnit.angle60000ToDeg (parseStrictInf s)

  fun parseTransforms (el : Xml.element) : color_transform list =
    List.mapPartial
      (fn ch =>
        let
          val vOpt = Xml.attrVal (ch, "val")
          fun pct f = Option.map f (Option.mapPartial parsePctVal vOpt)
          fun ang f = Option.map f (Option.mapPartial parseAngleVal vOpt)
        in
          case #localName (#name ch) of
            "tint" => pct Tint | "shade" => pct Shade
          | "alpha" => pct Alpha | "alphaMod" => pct AlphaMod | "alphaOff" => pct AlphaOff
          | "hue" => ang Hue | "hueMod" => pct HueMod | "hueOff" => ang HueOff
          | "sat" => pct Sat | "satMod" => pct SatMod | "satOff" => pct SatOff
          | "lum" => pct Lum | "lumMod" => pct LumMod | "lumOff" => pct LumOff
          | "red" => pct Red | "redMod" => pct RedMod | "redOff" => pct RedOff
          | "green" => pct Green | "greenMod" => pct GreenMod | "greenOff" => pct GreenOff
          | "blue" => pct Blue | "blueMod" => pct BlueMod | "blueOff" => pct BlueOff
          | "comp" => SOME Comp | "inv" => SOME Inv | "gray" => SOME Gray
          | "gamma" => SOME Gamma | "invGamma" => SOME InvGamma
          | _ => NONE
        end)
      (Xml.childElements el)

  fun parseColorElement (el : Xml.element) : color_spec option =
    let val trs = parseTransforms el
    in
      case #localName (#name el) of
        "srgbClr" => Option.map (fn v => Srgb (v, trs)) (Xml.attrVal (el, "val"))
      | "scrgbClr" =>
          (case (Option.mapPartial parsePctVal (Xml.attrVal (el, "r")),
                 Option.mapPartial parsePctVal (Xml.attrVal (el, "g")),
                 Option.mapPartial parsePctVal (Xml.attrVal (el, "b"))) of
             (SOME r, SOME g, SOME b) => SOME (Scrgb {r = r, g = g, b = b, transforms = trs})
           | _ => NONE)
      | "hslClr" =>
          (case (Option.mapPartial parseAngleVal (Xml.attrVal (el, "hue")),
                 Option.mapPartial parsePctVal (Xml.attrVal (el, "sat")),
                 Option.mapPartial parsePctVal (Xml.attrVal (el, "lum"))) of
             (SOME h, SOME s, SOME l) => SOME (Hsl {h = h, s = s, l = l, transforms = trs})
           | _ => NONE)
      | "prstClr" => Option.map (fn v => Preset (v, trs)) (Xml.attrVal (el, "val"))
      | "sysClr" =>
          Option.map (fn nm => System {name = nm, lastClr = Xml.attrVal (el, "lastClr"), transforms = trs})
            (Xml.attrVal (el, "val"))
      | "schemeClr" =>
          Option.map (fn sl => Scheme (sl, trs)) (Option.mapPartial slotFromName (Xml.attrVal (el, "val")))
      | _ => NONE
    end

  fun fmtIntInf n = if IntInf.< (n, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n

  fun safePct1000 (v : real) : string =
    if Real.isFinite v then
      (fmtIntInf (OoxmlUnit.fracToPct1000 v) handle Overflow => "0" | Domain => "0")
    else "0"

  fun safeAngle60000 (v : real) : string =
    if Real.isFinite v then
      (fmtIntInf (OoxmlUnit.degToAngle60000 v) handle Overflow => "0" | Domain => "0")
    else "0"

  fun writeColorElement (conf : OoxmlNs.conformance) (spec : color_spec) : Xml.element =
    let
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      fun wrTr tr =
        let
          fun p (nm, v) = #node a nm [XmlBuild.attr ("val", safePct1000 v)] []
          fun d (nm, v) = #node a nm [XmlBuild.attr ("val", safeAngle60000 v)] []
        in
          case tr of
            Tint v => p ("tint", v) | Shade v => p ("shade", v)
          | Alpha v => p ("alpha", v) | AlphaMod v => p ("alphaMod", v) | AlphaOff v => p ("alphaOff", v)
          | Hue v => d ("hue", v) | HueMod v => p ("hueMod", v) | HueOff v => d ("hueOff", v)
          | Sat v => p ("sat", v) | SatMod v => p ("satMod", v) | SatOff v => p ("satOff", v)
          | Lum v => p ("lum", v) | LumMod v => p ("lumMod", v) | LumOff v => p ("lumOff", v)
          | Red v => p ("red", v) | RedMod v => p ("redMod", v) | RedOff v => p ("redOff", v)
          | Green v => p ("green", v) | GreenMod v => p ("greenMod", v) | GreenOff v => p ("greenOff", v)
          | Blue v => p ("blue", v) | BlueMod v => p ("blueMod", v) | BlueOff v => p ("blueOff", v)
          | Comp => #node a "comp" [] [] | Inv => #node a "inv" [] [] | Gray => #node a "gray" [] []
          | Gamma => #node a "gamma" [] [] | InvGamma => #node a "invGamma" [] []
        end
    in
      case spec of
        Srgb (hex, trs) => #el a "srgbClr" [XmlBuild.attr ("val", hex)] (List.map wrTr trs)
      | Scrgb {r, g, b, transforms} =>
          #el a "scrgbClr" [
            XmlBuild.attr ("r", safePct1000 r),
            XmlBuild.attr ("g", safePct1000 g),
            XmlBuild.attr ("b", safePct1000 b)
          ] (List.map wrTr transforms)
      | Hsl {h, s, l, transforms} =>
          #el a "hslClr" [
            XmlBuild.attr ("hue", safeAngle60000 h),
            XmlBuild.attr ("sat", safePct1000 s),
            XmlBuild.attr ("lum", safePct1000 l)
          ] (List.map wrTr transforms)
      | Preset (nm, trs) => #el a "prstClr" [XmlBuild.attr ("val", nm)] (List.map wrTr trs)
      | System {name, lastClr, transforms} =>
          let val attrs = XmlBuild.attr ("val", name) :: (case lastClr of SOME h => [XmlBuild.attr ("lastClr", h)] | NONE => [])
          in #el a "sysClr" attrs (List.map wrTr transforms) end
      | Scheme (sl, trs) => #el a "schemeClr" [XmlBuild.attr ("val", slotToName sl)] (List.map wrTr trs)
      | ExcelIndexed (idx, _) =>
          let val hex = if idx >= 0 andalso idx < Vector.length excelPalette then Vector.sub (excelPalette, idx) else "000000"
          in #el a "srgbClr" [XmlBuild.attr ("val", hex)] [] end
    end

  fun parseFontColl (el : Xml.element) : font_collection =
    let
      val chs = Xml.childElements el
      fun tf loc =
        case List.find (fn c => #localName (#name c) = loc) chs of
          SOME c => Option.getOpt (Xml.attrVal (c, "typeface"), "")
        | NONE => ""
      val scripts =
        List.mapPartial (fn c =>
          if #localName (#name c) = "font" then
            case (Xml.attrVal (c, "script"), Xml.attrVal (c, "typeface")) of
              (SOME sc, SOME t) => SOME (sc, t)
            | _ => NONE
          else NONE) chs
    in
      {latin = tf "latin", eastAsia = tf "ea", complexScript = tf "cs", scripts = scripts}
    end

  fun parseTheme (doc : Xml.document) : theme =
    let
      val root = #root doc
      val name = Option.getOpt (Xml.attrVal (root, "name"), "Office Theme")
      val elemsOpt = List.find (fn e => #localName (#name e) = "themeElements") (Xml.childElements root)
    in
      case elemsOpt of
        NONE => {
          name = name, clrSchemeName = "Office", colors = #colors defaultOfficeTheme,
          fontSchemeName = "Office", majorFont = #majorFont defaultOfficeTheme,
          minorFont = #minorFont defaultOfficeTheme, raw = SOME doc
        }
      | SOME te =>
          let
            val chs = Xml.childElements te
            val (clrName, colors) =
              case List.find (fn e => #localName (#name e) = "clrScheme") chs of
                NONE => ("Office", #colors defaultOfficeTheme)
              | SOME cs =>
                  let
                    val nm = Option.getOpt (Xml.attrVal (cs, "name"), "Office")
                    val clrs =
                      List.mapPartial (fn slotEl =>
                        case slotFromName (#localName (#name slotEl)) of
                          NONE => NONE
                        | SOME sl =>
                            (case Xml.childElements slotEl of
                               ce :: _ => Option.map (fn sp => (sl, sp)) (parseColorElement ce)
                             | [] => NONE)) (Xml.childElements cs)
                  in (nm, clrs) end
            val (fontName, maj, minf) =
              case List.find (fn e => #localName (#name e) = "fontScheme") chs of
                NONE => ("Office", #majorFont defaultOfficeTheme, #minorFont defaultOfficeTheme)
              | SOME fs =>
                  let
                    val nm = Option.getOpt (Xml.attrVal (fs, "name"), "Office")
                    val fchs = Xml.childElements fs
                    val mj = case List.find (fn e => #localName (#name e) = "majorFont") fchs of SOME e => parseFontColl e | NONE => #majorFont defaultOfficeTheme
                    val mn = case List.find (fn e => #localName (#name e) = "minorFont") fchs of SOME e => parseFontColl e | NONE => #minorFont defaultOfficeTheme
                  in (nm, mj, mn) end
          in
            {
              name = name, clrSchemeName = clrName, colors = colors,
              fontSchemeName = fontName, majorFont = maj, minorFont = minf,
              raw = SOME doc
            }
          end
    end

  fun writeTheme (conf : OoxmlNs.conformance) (th : theme) : Xml.document =
    let
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val clrNodes =
        List.map (fn (sl, sp) => #node a (slotToName sl) [] [Xml.Element (writeColorElement conf sp)]) (#colors th)
      fun wrFontColl (tag, fc : font_collection) =
        #node a tag [] (
          [#node a "latin" [XmlBuild.attr ("typeface", #latin fc)] [],
           #node a "ea" [XmlBuild.attr ("typeface", #eastAsia fc)] [],
           #node a "cs" [XmlBuild.attr ("typeface", #complexScript fc)] []]
          @ List.map (fn (sc, tf) => #node a "font" [XmlBuild.attr ("script", sc), XmlBuild.attr ("typeface", tf)] []) (#scripts fc)
        )
      val fmtScheme =
        #node a "fmtScheme" [XmlBuild.attr ("name", "Office")] [
          #node a "fillStyleLst" [] [
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []],
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []],
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []]
          ],
          #node a "lnStyleLst" [] [
            #node a "ln" [XmlBuild.attr ("w", "6350")] [#node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []]],
            #node a "ln" [XmlBuild.attr ("w", "12700")] [#node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []]],
            #node a "ln" [XmlBuild.attr ("w", "19050")] [#node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []]]
          ],
          #node a "effectStyleLst" [] [
            #node a "effectStyle" [] [#node a "effectLst" [] []],
            #node a "effectStyle" [] [#node a "effectLst" [] []],
            #node a "effectStyle" [] [#node a "effectLst" [] []]
          ],
          #node a "bgFillStyleLst" [] [
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []],
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []],
            #node a "solidFill" [] [#node a "schemeClr" [XmlBuild.attr ("val", "phClr")] []]
          ]
        ]
      val root =
        #el a "theme" [#decl a, XmlBuild.attr ("name", #name th)] [
          #node a "themeElements" [] [
            #node a "clrScheme" [XmlBuild.attr ("name", #clrSchemeName th)] clrNodes,
            #node a "fontScheme" [XmlBuild.attr ("name", #fontSchemeName th)] [
              wrFontColl ("majorFont", #majorFont th),
              wrFontColl ("minorFont", #minorFont th)
            ],
            fmtScheme
          ]
        ]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end
end
