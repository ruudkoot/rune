(* Curated NLP and speech visualization themes for UPOS tags, NER labels,
   subword bands, dependency arcs, and acoustic spectrogram colormaps.

   Implements: NLP_VIZ_THEME *)
structure NlpVizTheme :> NLP_VIZ_THEME =
struct
  type t = {
    name : string,
    base : VizTheme.t,
    uposPalette : (string * Color.t) list,
    nerPalette : (string * Color.t) list,
    subwordPalette : Color.t vector,
    defaultTagColor : Color.t,
    arcStroke : Color.t,
    rootStroke : Color.t,
    arcLabelFill : Color.t,
    arcLabelText : Color.t,
    tokenFill : Color.t,
    tokenBorder : Color.t,
    spectrogramCmap : (real * Color.t) list,
    waveformColor : Color.t,
    f0Color : Color.t,
    f0HaloColor : Color.t,
    vadFill : Color.t,
    vadBorder : Color.t,
    tierBg : Color.t,
    tierBorder : Color.t
  }

  fun toUpperAscii (s : string) : string =
    CharVector.map Char.toUpper s

  fun hashStr (s : string) : int =
    CharVector.foldl (fn (c, acc) => (acc * 33 + Char.ord c) mod 65521) 5381 s

  fun lightUpos () : (string * Color.t) list = [
    ("NOUN",  Color.fromRgb8 (33, 113, 181)),
    ("PROPN", Color.fromRgb8 (8, 81, 156)),
    ("VERB",  Color.fromRgb8 (35, 139, 69)),
    ("AUX",   Color.fromRgb8 (65, 171, 93)),
    ("ADJ",   Color.fromRgb8 (217, 95, 2)),
    ("ADV",   Color.fromRgb8 (230, 138, 0)),
    ("PRON",  Color.fromRgb8 (117, 107, 177)),
    ("DET",   Color.fromRgb8 (84, 39, 143)),
    ("ADP",   Color.fromRgb8 (166, 86, 40)),
    ("NUM",   Color.fromRgb8 (0, 136, 145)),
    ("CCONJ", Color.fromRgb8 (203, 24, 29)),
    ("SCONJ", Color.fromRgb8 (239, 59, 44)),
    ("CONJ",  Color.fromRgb8 (203, 24, 29)),
    ("PART",  Color.fromRgb8 (152, 78, 163)),
    ("INTJ",  Color.fromRgb8 (221, 52, 151)),
    ("PUNCT", Color.fromRgb8 (105, 115, 128)),
    ("SYM",   Color.fromRgb8 (125, 135, 145)),
    ("X",     Color.fromRgb8 (140, 148, 158))
  ]

  fun lightNer () : (string * Color.t) list = [
    ("PER",         Color.fromRgb8 (255, 205, 210)),
    ("PERSON",      Color.fromRgb8 (255, 205, 210)),
    ("ORG",         Color.fromRgb8 (187, 222, 251)),
    ("LOC",         Color.fromRgb8 (200, 230, 201)),
    ("GPE",         Color.fromRgb8 (178, 223, 219)),
    ("DATE",        Color.fromRgb8 (255, 224, 178)),
    ("TIME",        Color.fromRgb8 (255, 236, 179)),
    ("MONEY",       Color.fromRgb8 (225, 190, 231)),
    ("PERCENT",     Color.fromRgb8 (209, 196, 233)),
    ("PRODUCT",     Color.fromRgb8 (248, 187, 208)),
    ("EVENT",       Color.fromRgb8 (255, 213, 184)),
    ("WORK_OF_ART", Color.fromRgb8 (215, 204, 200)),
    ("MISC",        Color.fromRgb8 (224, 231, 238))
  ]

  fun darkUpos () : (string * Color.t) list = [
    ("NOUN",  Color.fromRgb8 (100, 181, 246)),
    ("PROPN", Color.fromRgb8 (66, 165, 245)),
    ("VERB",  Color.fromRgb8 (129, 199, 132)),
    ("AUX",   Color.fromRgb8 (165, 214, 167)),
    ("ADJ",   Color.fromRgb8 (255, 183, 77)),
    ("ADV",   Color.fromRgb8 (255, 202, 40)),
    ("PRON",  Color.fromRgb8 (179, 157, 219)),
    ("DET",   Color.fromRgb8 (149, 117, 205)),
    ("ADP",   Color.fromRgb8 (224, 160, 120)),
    ("NUM",   Color.fromRgb8 (77, 208, 225)),
    ("CCONJ", Color.fromRgb8 (239, 154, 154)),
    ("SCONJ", Color.fromRgb8 (229, 115, 115)),
    ("CONJ",  Color.fromRgb8 (239, 154, 154)),
    ("PART",  Color.fromRgb8 (206, 147, 216)),
    ("INTJ",  Color.fromRgb8 (244, 143, 177)),
    ("PUNCT", Color.fromRgb8 (160, 170, 182)),
    ("SYM",   Color.fromRgb8 (176, 184, 194)),
    ("X",     Color.fromRgb8 (144, 154, 165))
  ]

  fun darkNer () : (string * Color.t) list = [
    ("PER",         Color.fromRgb8 (142, 45, 58)),
    ("PERSON",      Color.fromRgb8 (142, 45, 58)),
    ("ORG",         Color.fromRgb8 (33, 86, 138)),
    ("LOC",         Color.fromRgb8 (38, 102, 62)),
    ("GPE",         Color.fromRgb8 (28, 105, 100)),
    ("DATE",        Color.fromRgb8 (145, 88, 24)),
    ("TIME",        Color.fromRgb8 (138, 100, 22)),
    ("MONEY",       Color.fromRgb8 (108, 52, 131)),
    ("PERCENT",     Color.fromRgb8 (82, 66, 140)),
    ("PRODUCT",     Color.fromRgb8 (138, 42, 92)),
    ("EVENT",       Color.fromRgb8 (140, 72, 34)),
    ("WORK_OF_ART", Color.fromRgb8 (98, 78, 70)),
    ("MISC",        Color.fromRgb8 (72, 82, 96))
  ]

  fun monoUpos () : (string * Color.t) list = [
    ("NOUN",  Color.fromRgb8 (45, 45, 45)),
    ("PROPN", Color.fromRgb8 (25, 25, 25)),
    ("VERB",  Color.fromRgb8 (75, 75, 75)),
    ("AUX",   Color.fromRgb8 (105, 105, 105)),
    ("ADJ",   Color.fromRgb8 (90, 90, 90)),
    ("ADV",   Color.fromRgb8 (120, 120, 120)),
    ("PRON",  Color.fromRgb8 (60, 60, 60)),
    ("DET",   Color.fromRgb8 (135, 135, 135)),
    ("ADP",   Color.fromRgb8 (150, 150, 150)),
    ("NUM",   Color.fromRgb8 (55, 55, 55)),
    ("CCONJ", Color.fromRgb8 (115, 115, 115)),
    ("SCONJ", Color.fromRgb8 (128, 128, 128)),
    ("CONJ",  Color.fromRgb8 (115, 115, 115)),
    ("PART",  Color.fromRgb8 (142, 142, 142)),
    ("INTJ",  Color.fromRgb8 (82, 82, 82)),
    ("PUNCT", Color.fromRgb8 (175, 175, 175)),
    ("SYM",   Color.fromRgb8 (165, 165, 165)),
    ("X",     Color.fromRgb8 (185, 185, 185))
  ]

  fun monoNer () : (string * Color.t) list = [
    ("PER",         Color.fromRgb8 (212, 212, 212)),
    ("PERSON",      Color.fromRgb8 (212, 212, 212)),
    ("ORG",         Color.fromRgb8 (228, 228, 228)),
    ("LOC",         Color.fromRgb8 (196, 196, 196)),
    ("GPE",         Color.fromRgb8 (204, 204, 204)),
    ("DATE",        Color.fromRgb8 (236, 236, 236)),
    ("TIME",        Color.fromRgb8 (242, 242, 242)),
    ("MONEY",       Color.fromRgb8 (188, 188, 188)),
    ("PERCENT",     Color.fromRgb8 (220, 220, 220)),
    ("PRODUCT",     Color.fromRgb8 (192, 192, 192)),
    ("EVENT",       Color.fromRgb8 (216, 216, 216)),
    ("WORK_OF_ART", Color.fromRgb8 (208, 208, 208)),
    ("MISC",        Color.fromRgb8 (232, 232, 232))
  ]

  fun okabeUpos () : (string * Color.t) list =
    let
      val oi = ColorPalette.okabeIto
      fun c i = Vector.sub (oi, i)
    in [
      ("NOUN",  c 4),
      ("PROPN", Color.fromRgb8 (0, 78, 130)),
      ("VERB",  c 2),
      ("AUX",   Color.fromRgb8 (45, 175, 135)),
      ("ADJ",   c 0),
      ("ADV",   Color.fromRgb8 (210, 155, 0)),
      ("PRON",  c 6),
      ("DET",   c 1),
      ("ADP",   c 5),
      ("NUM",   Color.fromRgb8 (0, 120, 155)),
      ("CCONJ", Color.fromRgb8 (185, 65, 95)),
      ("SCONJ", Color.fromRgb8 (165, 90, 135)),
      ("CONJ",  Color.fromRgb8 (185, 65, 95)),
      ("PART",  Color.fromRgb8 (115, 115, 140)),
      ("INTJ",  c 3),
      ("PUNCT", Color.fromRgb8 (110, 118, 126)),
      ("SYM",   Color.fromRgb8 (128, 136, 144)),
      ("X",     Color.fromRgb8 (145, 152, 160))
    ] end

  fun okabeNer () : (string * Color.t) list =
    let
      val oi = ColorPalette.okabeIto
      fun tint i = ColorPalette.mix ColorPalette.InterpSrgb 0.68 (Vector.sub (oi, i), Color.white)
    in [
      ("PER",         tint 5),
      ("PERSON",      tint 5),
      ("ORG",         tint 4),
      ("LOC",         tint 2),
      ("GPE",         tint 1),
      ("DATE",        tint 0),
      ("TIME",        tint 3),
      ("MONEY",       tint 6),
      ("PERCENT",     ColorPalette.mix ColorPalette.InterpSrgb 0.75 (Vector.sub (oi, 6), Color.white)),
      ("PRODUCT",     ColorPalette.mix ColorPalette.InterpSrgb 0.75 (Vector.sub (oi, 0), Color.white)),
      ("EVENT",       ColorPalette.mix ColorPalette.InterpSrgb 0.75 (Vector.sub (oi, 2), Color.white)),
      ("WORK_OF_ART", ColorPalette.mix ColorPalette.InterpSrgb 0.75 (Vector.sub (oi, 1), Color.white)),
      ("MISC",        Color.fromRgb8 (225, 230, 236))
    ] end

  val grayCmap : (real * Color.t) list =
    List.tabulate (11, fn i =>
      let
        val t = Real.fromInt i / 10.0
        val v = Real.round (20.0 + t * 228.0)
      in
        (t, Color.fromRgb8 (v, v, v))
      end)

  val lightSubwords : Color.t vector = Vector.fromList [
    Color.fromRgb8 (214, 234, 248),
    Color.fromRgb8 (213, 245, 227),
    Color.fromRgb8 (252, 243, 207),
    Color.fromRgb8 (245, 218, 223),
    Color.fromRgb8 (232, 218, 239),
    Color.fromRgb8 (209, 242, 235),
    Color.fromRgb8 (253, 235, 208),
    Color.fromRgb8 (229, 232, 232)
  ]

  val darkSubwords : Color.t vector = Vector.fromList [
    Color.fromRgb8 (41, 78, 112),
    Color.fromRgb8 (36, 94, 68),
    Color.fromRgb8 (112, 88, 34),
    Color.fromRgb8 (115, 48, 66),
    Color.fromRgb8 (84, 54, 108),
    Color.fromRgb8 (34, 96, 92),
    Color.fromRgb8 (116, 68, 38),
    Color.fromRgb8 (68, 76, 86)
  ]

  val monoSubwords : Color.t vector = Vector.fromList [
    Color.fromRgb8 (242, 242, 242),
    Color.fromRgb8 (224, 224, 224),
    Color.fromRgb8 (206, 206, 206),
    Color.fromRgb8 (234, 234, 234),
    Color.fromRgb8 (214, 214, 214)
  ]

  val light : t = {
    name = "light",
    base = VizTheme.publication,
    uposPalette = lightUpos (),
    nerPalette = lightNer (),
    subwordPalette = lightSubwords,
    defaultTagColor = Color.fromRgb8 (110, 120, 132),
    arcStroke = Color.fromRgb8 (52, 73, 94),
    rootStroke = Color.fromRgb8 (192, 57, 43),
    arcLabelFill = Color.fromRgb8 (248, 250, 252),
    arcLabelText = Color.fromRgb8 (24, 34, 48),
    tokenFill = Color.fromRgb8 (246, 248, 250),
    tokenBorder = Color.fromRgb8 (195, 205, 216),
    spectrogramCmap = ColorPalette.magma,
    waveformColor = Color.fromRgb8 (27, 94, 168),
    f0Color = Color.fromRgb8 (80, 245, 255),
    f0HaloColor = Color.fromRgb8 (12, 16, 28),
    vadFill = Color.withAlpha 0.16 (Color.fromRgb8 (46, 160, 67)),
    vadBorder = Color.fromRgb8 (34, 134, 54),
    tierBg = Color.fromRgb8 (248, 250, 252),
    tierBorder = Color.fromRgb8 (185, 195, 206)
  }

  val dark : t = {
    name = "dark",
    base = VizTheme.dark,
    uposPalette = darkUpos (),
    nerPalette = darkNer (),
    subwordPalette = darkSubwords,
    defaultTagColor = Color.fromRgb8 (150, 160, 175),
    arcStroke = Color.fromRgb8 (144, 194, 238),
    rootStroke = Color.fromRgb8 (255, 138, 128),
    arcLabelFill = Color.fromRgb8 (36, 44, 56),
    arcLabelText = Color.fromRgb8 (236, 242, 248),
    tokenFill = Color.fromRgb8 (40, 48, 60),
    tokenBorder = Color.fromRgb8 (82, 95, 112),
    spectrogramCmap = ColorPalette.plasma,
    waveformColor = Color.fromRgb8 (115, 195, 255),
    f0Color = Color.fromRgb8 (255, 230, 80),
    f0HaloColor = Color.fromRgb8 (15, 18, 26),
    vadFill = Color.withAlpha 0.22 (Color.fromRgb8 (86, 211, 100)),
    vadBorder = Color.fromRgb8 (86, 211, 100),
    tierBg = Color.fromRgb8 (32, 38, 48),
    tierBorder = Color.fromRgb8 (78, 90, 108)
  }

  val monochrome : t = {
    name = "monochrome",
    base = VizTheme.classic,
    uposPalette = monoUpos (),
    nerPalette = monoNer (),
    subwordPalette = monoSubwords,
    defaultTagColor = Color.fromRgb8 (120, 120, 120),
    arcStroke = Color.fromRgb8 (35, 35, 35),
    rootStroke = Color.fromRgb8 (0, 0, 0),
    arcLabelFill = Color.white,
    arcLabelText = Color.black,
    tokenFill = Color.fromRgb8 (246, 246, 246),
    tokenBorder = Color.fromRgb8 (80, 80, 80),
    spectrogramCmap = grayCmap,
    waveformColor = Color.fromRgb8 (28, 28, 28),
    f0Color = Color.white,
    f0HaloColor = Color.black,
    vadFill = Color.withAlpha 0.14 (Color.fromRgb8 (90, 90, 90)),
    vadBorder = Color.fromRgb8 (40, 40, 40),
    tierBg = Color.fromRgb8 (248, 248, 248),
    tierBorder = Color.fromRgb8 (90, 90, 90)
  }

  val colorblindSafe : t = {
    name = "colorblindSafe",
    base = VizTheme.publication,
    uposPalette = okabeUpos (),
    nerPalette = okabeNer (),
    subwordPalette = Vector.map (fn c => ColorPalette.mix ColorPalette.InterpSrgb 0.72 (c, Color.white)) ColorPalette.okabeIto,
    defaultTagColor = Color.fromRgb8 (105, 112, 122),
    arcStroke = Vector.sub (ColorPalette.okabeIto, 4),
    rootStroke = Vector.sub (ColorPalette.okabeIto, 5),
    arcLabelFill = Color.fromRgb8 (250, 251, 252),
    arcLabelText = Color.fromRgb8 (20, 24, 32),
    tokenFill = Color.fromRgb8 (245, 247, 250),
    tokenBorder = Color.fromRgb8 (178, 188, 200),
    spectrogramCmap = ColorPalette.cividis,
    waveformColor = Vector.sub (ColorPalette.okabeIto, 4),
    f0Color = Vector.sub (ColorPalette.okabeIto, 5),
    f0HaloColor = Color.white,
    vadFill = Color.withAlpha 0.18 (Vector.sub (ColorPalette.okabeIto, 2)),
    vadBorder = Vector.sub (ColorPalette.okabeIto, 2),
    tierBg = Color.fromRgb8 (248, 250, 252),
    tierBorder = Color.fromRgb8 (175, 185, 198)
  }

  val allPresets : t list = [light, dark, monochrome, colorblindSafe]

  fun lookupPair (pairs : (string * Color.t) list, key : string) : Color.t option =
    case List.find (fn (k, _) => k = key) pairs of
      SOME (_, col) => SOME col
    | NONE => NONE

  fun uposColor (th : t) (tag : string) : Color.t =
    let val k = toUpperAscii tag
    in
      case lookupPair (#uposPalette th, k) of
        SOME col => col
      | NONE =>
          let
            val n = List.length (#uposPalette th)
          in
            if n = 0 then #defaultTagColor th
            else #2 (List.nth (#uposPalette th, hashStr k mod n))
          end
    end

  fun stripBioPrefix (s : string) : string =
    if String.size s >= 3 andalso String.sub (s, 1) = #"-" then
      let val p = Char.toUpper (String.sub (s, 0))
      in
        if p = #"B" orelse p = #"I" orelse p = #"L"
           orelse p = #"U" orelse p = #"E" orelse p = #"S"
        then String.extract (s, 2, NONE)
        else s
      end
    else s

  fun nerColor (th : t) (label : string) : Color.t =
    let val k = toUpperAscii (stripBioPrefix label)
    in
      case lookupPair (#nerPalette th, k) of
        SOME col => col
      | NONE =>
          let
            val n = List.length (#nerPalette th)
          in
            if n = 0 then #defaultTagColor th
            else #2 (List.nth (#nerPalette th, hashStr k mod n))
          end
    end

  fun subwordBandColor (th : t) (idx : int) : Color.t =
    let
      val v = #subwordPalette th
      val n = Vector.length v
    in
      if n = 0 then #tokenFill th
      else
        let val m = idx mod n
        in Vector.sub (v, if m < 0 then m + n else m) end
    end

  fun sampleSpectrogram (th : t) (t : real) : Color.t =
    case #spectrogramCmap th of
      [] => #defaultTagColor th
    | cmap =>
        let val u = if Real.isFinite t then Real.max (0.0, Real.min (1.0, t)) else 0.0
        in ColorPalette.ramp ColorPalette.InterpOklab cmap u end

  fun withSpectrogramCmap (cmap : (real * Color.t) list) (th : t) : t = {
    name = #name th,
    base = #base th,
    uposPalette = #uposPalette th,
    nerPalette = #nerPalette th,
    subwordPalette = #subwordPalette th,
    defaultTagColor = #defaultTagColor th,
    arcStroke = #arcStroke th,
    rootStroke = #rootStroke th,
    arcLabelFill = #arcLabelFill th,
    arcLabelText = #arcLabelText th,
    tokenFill = #tokenFill th,
    tokenBorder = #tokenBorder th,
    spectrogramCmap = cmap,
    waveformColor = #waveformColor th,
    f0Color = #f0Color th,
    f0HaloColor = #f0HaloColor th,
    vadFill = #vadFill th,
    vadBorder = #vadBorder th,
    tierBg = #tierBg th,
    tierBorder = #tierBorder th
  }

  fun withBase (b : VizTheme.t) (th : t) : t =
    let
      val oldDark = Color.luminance (#background (#base th)) < 0.25
      val newDark = Color.luminance (#background b) < 0.25
      val flipped = oldDark <> newDark
      val surf = #surface b
      val fg = #foreground b
      val brd = #borderColor b
    in
      {
        name = #name th,
        base = b,
        uposPalette = #uposPalette th,
        nerPalette = #nerPalette th,
        subwordPalette =
          if flipped then
            Vector.map (fn c => ColorPalette.mix ColorPalette.InterpSrgb 0.35 (c, surf)) (#subwordPalette th)
          else #subwordPalette th,
        defaultTagColor = #defaultTagColor th,
        arcStroke = if flipped then #mutedForeground b else #arcStroke th,
        rootStroke = #rootStroke th,
        arcLabelFill = if flipped then surf else #arcLabelFill th,
        arcLabelText = if flipped then fg else #arcLabelText th,
        tokenFill = if flipped then surf else #tokenFill th,
        tokenBorder = if flipped then brd else #tokenBorder th,
        spectrogramCmap = #spectrogramCmap th,
        waveformColor = #waveformColor th,
        f0Color = #f0Color th,
        f0HaloColor = if flipped then #background b else #f0HaloColor th,
        vadFill = #vadFill th,
        vadBorder = #vadBorder th,
        tierBg = if flipped then surf else #tierBg th,
        tierBorder = if flipped then brd else #tierBorder th
      }
    end

  fun contrastTextColor (bg : Color.t) : Color.t =
    Color.bestTextColor bg
end
