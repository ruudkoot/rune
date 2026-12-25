(* Colorblind-safe bioinformatics color palettes and publication visual themes. *)

(* Implements: BIO_VIZ_THEME *)
structure BioVizTheme :> BIO_VIZ_THEME =
struct
  datatype protein_palette =
      ClustalX
    | RasMol
    | Hydrophobicity
    | Zappo

  type t = {
    base : VizTheme.t,
    nucleotideColor : char -> Color.t,
    proteinColor : protein_palette -> char -> Color.t,
    qualColor : int -> Color.t,
    exonFill : Color.t,
    cdsFill : Color.t,
    utrFill : Color.t,
    intronStroke : Color.t,
    plusStrandFill : Color.t,
    minusStrandFill : Color.t,
    mismatchFill : Color.t,
    indelStroke : Color.t,
    branchStroke : Color.t,
    cladePalette : Color.t vector
  }

  fun toUpperAscii (c : char) : char =
    if c >= #"a" andalso c <= #"z" then Char.chr (Char.ord c - 32)
    else c

  fun hydroScore (c : char) : real =
    case toUpperAscii c of
      #"I" => 4.5
    | #"V" => 4.2
    | #"L" => 3.8
    | #"F" => 2.8
    | #"C" => 2.5
    | #"M" => 1.9
    | #"A" => 1.8
    | #"G" => ~0.4
    | #"T" => ~0.7
    | #"S" => ~0.8
    | #"W" => ~0.9
    | #"Y" => ~1.3
    | #"P" => ~1.6
    | #"H" => ~3.2
    | #"E" => ~3.5
    | #"Q" => ~3.5
    | #"D" => ~3.5
    | #"N" => ~3.5
    | #"K" => ~3.9
    | #"R" => ~4.5
    | _ => 0.0

  fun makeProteinColor (isDark : bool, isGray : bool) (pal : protein_palette) (ch : char) : Color.t =
    let val c = toUpperAscii ch in
      if c = #"-" orelse c = #"." orelse c = #" " then
        if isDark then Color.fromRgb8 (70, 76, 88) else Color.fromRgb8 (215, 218, 224)
      else if isGray then
        let
          val t = (hydroScore c + 4.5) / 9.0
          val v = Real.round (40.0 + 185.0 * Real.max (0.0, Real.min (1.0, t)))
        in
          Color.fromRgb8 (v, v, v)
        end
      else
        case pal of
          ClustalX =>
            (case c of
               #"A" => Color.fromRgb8 (55, 130, 215)
             | #"I" => Color.fromRgb8 (55, 130, 215)
             | #"L" => Color.fromRgb8 (55, 130, 215)
             | #"M" => Color.fromRgb8 (55, 130, 215)
             | #"F" => Color.fromRgb8 (55, 130, 215)
             | #"W" => Color.fromRgb8 (55, 130, 215)
             | #"V" => Color.fromRgb8 (55, 130, 215)
             | #"C" => Color.fromRgb8 (225, 120, 145)
             | #"K" => Color.fromRgb8 (215, 60, 55)
             | #"R" => Color.fromRgb8 (215, 60, 55)
             | #"E" => Color.fromRgb8 (190, 70, 185)
             | #"D" => Color.fromRgb8 (190, 70, 185)
             | #"N" => Color.fromRgb8 (45, 165, 85)
             | #"Q" => Color.fromRgb8 (45, 165, 85)
             | #"S" => Color.fromRgb8 (45, 165, 85)
             | #"T" => Color.fromRgb8 (45, 165, 85)
             | #"G" => Color.fromRgb8 (230, 145, 30)
             | #"P" => Color.fromRgb8 (210, 190, 35)
             | #"H" => Color.fromRgb8 (35, 165, 175)
             | #"Y" => Color.fromRgb8 (35, 165, 175)
             | _ => if isDark then Color.fromRgb8 (135, 142, 155) else Color.fromRgb8 (145, 150, 160))
        | RasMol =>
            (case c of
               #"D" => Color.fromRgb8 (230, 25, 25)
             | #"E" => Color.fromRgb8 (230, 25, 25)
             | #"C" => Color.fromRgb8 (225, 205, 25)
             | #"M" => Color.fromRgb8 (225, 205, 25)
             | #"K" => Color.fromRgb8 (35, 105, 240)
             | #"R" => Color.fromRgb8 (35, 105, 240)
             | #"S" => Color.fromRgb8 (245, 145, 20)
             | #"T" => Color.fromRgb8 (245, 145, 20)
             | #"F" => Color.fromRgb8 (65, 75, 185)
             | #"Y" => Color.fromRgb8 (65, 75, 185)
             | #"N" => Color.fromRgb8 (20, 195, 205)
             | #"Q" => Color.fromRgb8 (20, 195, 205)
             | #"G" => Color.fromRgb8 (200, 204, 210)
             | #"L" => Color.fromRgb8 (30, 145, 45)
             | #"V" => Color.fromRgb8 (30, 145, 45)
             | #"I" => Color.fromRgb8 (30, 145, 45)
             | #"A" => Color.fromRgb8 (155, 160, 168)
             | #"W" => Color.fromRgb8 (180, 95, 180)
             | #"H" => Color.fromRgb8 (130, 135, 215)
             | #"P" => Color.fromRgb8 (215, 145, 125)
             | _ => Color.fromRgb8 (150, 154, 162))
        | Hydrophobicity =>
            let val t = Real.max (0.0, Real.min (1.0, (hydroScore c + 4.5) / 9.0))
            in ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.coolwarm t end
        | Zappo =>
            (case c of
               #"I" => Color.fromRgb8 (235, 145, 145)
             | #"L" => Color.fromRgb8 (235, 145, 145)
             | #"V" => Color.fromRgb8 (235, 145, 145)
             | #"A" => Color.fromRgb8 (235, 145, 145)
             | #"M" => Color.fromRgb8 (235, 145, 145)
             | #"F" => Color.fromRgb8 (235, 175, 30)
             | #"W" => Color.fromRgb8 (235, 175, 30)
             | #"Y" => Color.fromRgb8 (235, 175, 30)
             | #"K" => Color.fromRgb8 (80, 110, 235)
             | #"R" => Color.fromRgb8 (80, 110, 235)
             | #"H" => Color.fromRgb8 (80, 110, 235)
             | #"D" => Color.fromRgb8 (225, 45, 45)
             | #"E" => Color.fromRgb8 (225, 45, 45)
             | #"S" => Color.fromRgb8 (45, 185, 70)
             | #"T" => Color.fromRgb8 (45, 185, 70)
             | #"N" => Color.fromRgb8 (45, 185, 70)
             | #"Q" => Color.fromRgb8 (45, 185, 70)
             | #"P" => Color.fromRgb8 (205, 65, 205)
             | #"G" => Color.fromRgb8 (205, 65, 205)
             | #"C" => Color.fromRgb8 (225, 210, 35)
             | _ => Color.fromRgb8 (150, 154, 162))
    end

  val qualStopsLight : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (213, 94, 0)),
    (0.45, Color.fromRgb8 (230, 159, 0)),
    (0.75, Color.fromRgb8 (86, 180, 233)),
    (1.0, Color.fromRgb8 (0, 158, 115))
  ]

  val qualStopsDark : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (242, 108, 60)),
    (0.45, Color.fromRgb8 (246, 200, 68)),
    (0.75, Color.fromRgb8 (106, 198, 248)),
    (1.0, Color.fromRgb8 (46, 212, 158))
  ]

  val qualStopsGray : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (225, 225, 225)),
    (0.5, Color.fromRgb8 (135, 135, 135)),
    (1.0, Color.fromRgb8 (35, 35, 35))
  ]

  fun qualRamp (stops : (real * Color.t) list) (q : int) : Color.t =
    let
      val clamped = Int.max (0, Int.min (42, q))
      val t = Real.fromInt clamped / 42.0
    in
      ColorPalette.ramp ColorPalette.InterpOklab stops t
    end

  val okabe = ColorPalette.okabeIto

  fun pubNuc (ch : char) : Color.t =
    case toUpperAscii ch of
      #"A" => Vector.sub (okabe, 2) (* bluish green *)
    | #"C" => Vector.sub (okabe, 4) (* blue *)
    | #"G" => Vector.sub (okabe, 0) (* orange *)
    | #"T" => Vector.sub (okabe, 5) (* vermilion *)
    | #"U" => Vector.sub (okabe, 5)
    | #"-" => Color.fromRgb8 (190, 194, 202)
    | #"." => Color.fromRgb8 (190, 194, 202)
    | #"N" => Color.fromRgb8 (140, 146, 156)
    | _ => Vector.sub (okabe, 6)    (* reddish purple for IUPAC ambiguity *)

  val publication : t = {
    base = VizTheme.publication,
    nucleotideColor = pubNuc,
    proteinColor = makeProteinColor (false, false),
    qualColor = qualRamp qualStopsLight,
    exonFill = Color.fromRgb8 (86, 180, 233),
    cdsFill = Color.fromRgb8 (0, 114, 178),
    utrFill = Color.fromRgb8 (175, 218, 244),
    intronStroke = Color.fromRgb8 (95, 102, 114),
    plusStrandFill = Color.fromRgb8 (0, 114, 178),
    minusStrandFill = Color.fromRgb8 (213, 94, 0),
    mismatchFill = Color.fromRgb8 (204, 121, 167),
    indelStroke = Color.fromRgb8 (213, 94, 0),
    branchStroke = Color.fromRgb8 (36, 40, 48),
    cladePalette = Vector.fromList [
      Vector.sub (okabe, 0),
      Vector.sub (okabe, 1),
      Vector.sub (okabe, 2),
      Vector.sub (okabe, 4),
      Vector.sub (okabe, 5),
      Vector.sub (okabe, 6),
      Vector.sub (okabe, 3)
    ]
  }

  val darkPal = #palette VizTheme.dark

  fun darkNuc (ch : char) : Color.t =
    case toUpperAscii ch of
      #"A" => Color.fromRgb8 (46, 212, 158)
    | #"C" => Color.fromRgb8 (92, 174, 248)
    | #"G" => Color.fromRgb8 (246, 184, 52)
    | #"T" => Color.fromRgb8 (246, 114, 62)
    | #"U" => Color.fromRgb8 (246, 114, 62)
    | #"-" => Color.fromRgb8 (72, 80, 94)
    | #"." => Color.fromRgb8 (72, 80, 94)
    | #"N" => Color.fromRgb8 (150, 160, 176)
    | _ => Color.fromRgb8 (218, 146, 190)

  val dark : t = {
    base = VizTheme.dark,
    nucleotideColor = darkNuc,
    proteinColor = makeProteinColor (true, false),
    qualColor = qualRamp qualStopsDark,
    exonFill = Color.fromRgb8 (82, 162, 232),
    cdsFill = Color.fromRgb8 (106, 198, 248),
    utrFill = Color.fromRgb8 (46, 86, 128),
    intronStroke = Color.fromRgb8 (162, 172, 188),
    plusStrandFill = Color.fromRgb8 (82, 162, 232),
    minusStrandFill = Color.fromRgb8 (238, 118, 52),
    mismatchFill = Color.fromRgb8 (246, 234, 92),
    indelStroke = Color.fromRgb8 (238, 118, 52),
    branchStroke = Color.fromRgb8 (224, 230, 240),
    cladePalette = darkPal
  }

  val grayPalette : Color.t vector = Vector.fromList [
    Color.fromRgb8 (32, 32, 32),
    Color.fromRgb8 (72, 72, 72),
    Color.fromRgb8 (112, 112, 112),
    Color.fromRgb8 (148, 148, 148),
    Color.fromRgb8 (184, 184, 184),
    Color.fromRgb8 (52, 52, 52),
    Color.fromRgb8 (92, 92, 92),
    Color.fromRgb8 (132, 132, 132)
  ]

  val grayColormap : (real * Color.t) list = [
    (0.0, Color.fromRgb8 (240, 240, 240)),
    (0.5, Color.fromRgb8 (130, 130, 130)),
    (1.0, Color.fromRgb8 (20, 20, 20))
  ]

  val grayBase : VizTheme.t = {
    name = "grayscale",
    background = Color.white,
    surface = Color.white,
    foreground = Color.fromRgb8 (20, 20, 20),
    mutedForeground = Color.fromRgb8 (96, 96, 96),
    borderColor = Color.fromRgb8 (175, 175, 175),
    typeface = #typeface VizTheme.publication,
    titleSizePt = #titleSizePt VizTheme.publication,
    subtitleSizePt = #subtitleSizePt VizTheme.publication,
    labelSizePt = #labelSizePt VizTheme.publication,
    smallSizePt = #smallSizePt VizTheme.publication,
    palette = grayPalette,
    colormap = grayColormap,
    divergingColormap = grayColormap
  }

  fun grayNuc (ch : char) : Color.t =
    case toUpperAscii ch of
      #"A" => Color.fromRgb8 (45, 45, 45)
    | #"C" => Color.fromRgb8 (95, 95, 95)
    | #"G" => Color.fromRgb8 (145, 145, 145)
    | #"T" => Color.fromRgb8 (190, 190, 190)
    | #"U" => Color.fromRgb8 (190, 190, 190)
    | #"-" => Color.fromRgb8 (220, 220, 220)
    | #"." => Color.fromRgb8 (220, 220, 220)
    | _ => Color.fromRgb8 (165, 165, 165)

  val grayscale : t = {
    base = grayBase,
    nucleotideColor = grayNuc,
    proteinColor = makeProteinColor (false, true),
    qualColor = qualRamp qualStopsGray,
    exonFill = Color.fromRgb8 (150, 150, 150),
    cdsFill = Color.fromRgb8 (65, 65, 65),
    utrFill = Color.fromRgb8 (205, 205, 205),
    intronStroke = Color.fromRgb8 (90, 90, 90),
    plusStrandFill = Color.fromRgb8 (70, 70, 70),
    minusStrandFill = Color.fromRgb8 (150, 150, 150),
    mismatchFill = Color.fromRgb8 (25, 25, 25),
    indelStroke = Color.fromRgb8 (35, 35, 35),
    branchStroke = Color.fromRgb8 (25, 25, 25),
    cladePalette = grayPalette
  }

  fun withBase (b : VizTheme.t) (th : t) : t =
    let
      val branch =
        if Color.contrastRatio (#background b, #branchStroke th) < 3.0 then
          #foreground b
        else #branchStroke th
      val intron =
        if Color.contrastRatio (#surface b, #intronStroke th) < 2.5 then
          #mutedForeground b
        else #intronStroke th
    in
      {
        base = b,
        nucleotideColor = #nucleotideColor th,
        proteinColor = #proteinColor th,
        qualColor = #qualColor th,
        exonFill = #exonFill th,
        cdsFill = #cdsFill th,
        utrFill = #utrFill th,
        intronStroke = intron,
        plusStrandFill = #plusStrandFill th,
        minusStrandFill = #minusStrandFill th,
        mismatchFill = #mismatchFill th,
        indelStroke = #indelStroke th,
        branchStroke = branch,
        cladePalette = #cladePalette th
      }
    end
end
