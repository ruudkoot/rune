(* Publication color, typography, and bond-geometry themes for 2D/3D chemistry.

   Implements: CHEM_DRAW_THEME *)
structure ChemDrawTheme :> CHEM_DRAW_THEME =
struct
  type t = {
    base : VizTheme.t,
    name : string,
    background : Color.t,
    foreground : Color.t,
    bondColor : Color.t,
    fontSizePt : real,
    bondWidthPt : real,
    doubleBondOffsetPt : real,
    wedgeWidthPt : real,
    paddingPt : real,
    colorByElement : bool,
    typeface : FontBook.typeface_pair
  }

  fun mkBase (viz : VizTheme.t, name : string, bg : Color.t, fg : Color.t, tf : FontBook.typeface_pair) : VizTheme.t = {
    name = name,
    background = bg,
    surface = bg,
    foreground = fg,
    mutedForeground = #mutedForeground viz,
    borderColor = #borderColor viz,
    typeface = tf,
    titleSizePt = #titleSizePt viz,
    subtitleSizePt = #subtitleSizePt viz,
    labelSizePt = #labelSizePt viz,
    smallSizePt = #smallSizePt viz,
    palette = #palette viz,
    colormap = #colormap viz,
    divergingColormap = #divergingColormap viz
  }

  val acs1996 : t = {
    base = mkBase (VizTheme.classic, "acs1996", Color.white, Color.black, FontBook.latinModernPair),
    name = "acs1996",
    background = Color.white,
    foreground = Color.black,
    bondColor = Color.black,
    fontSizePt = 10.0,
    bondWidthPt = 0.6,
    doubleBondOffsetPt = 2.4,
    wedgeWidthPt = 3.8,
    paddingPt = 14.0,
    colorByElement = false,
    typeface = FontBook.latinModernPair
  }

  val rsc : t = {
    base = mkBase (VizTheme.publication, "rsc", Color.white, Color.fromRgb8 (20, 22, 26), FontBook.latinModernPair),
    name = "rsc",
    background = Color.white,
    foreground = Color.fromRgb8 (20, 22, 26),
    bondColor = Color.fromRgb8 (20, 22, 26),
    fontSizePt = 9.5,
    bondWidthPt = 0.75,
    doubleBondOffsetPt = 2.6,
    wedgeWidthPt = 4.2,
    paddingPt = 14.0,
    colorByElement = true,
    typeface = FontBook.latinModernPair
  }

  val rdkitLight : t = {
    base = mkBase (VizTheme.publication, "rdkitLight", Color.white, Color.fromRgb8 (24, 24, 28), FontBook.latinModernPair),
    name = "rdkitLight",
    background = Color.white,
    foreground = Color.fromRgb8 (24, 24, 28),
    bondColor = Color.fromRgb8 (24, 24, 28),
    fontSizePt = 10.5,
    bondWidthPt = 1.15,
    doubleBondOffsetPt = 3.0,
    wedgeWidthPt = 4.6,
    paddingPt = 16.0,
    colorByElement = true,
    typeface = FontBook.latinModernPair
  }

  val dark : t = {
    base = mkBase (VizTheme.dark, "dark", Color.fromRgb8 (18, 22, 30), Color.fromRgb8 (234, 238, 244), FontBook.latinModernPair),
    name = "dark",
    background = Color.fromRgb8 (18, 22, 30),
    foreground = Color.fromRgb8 (234, 238, 244),
    bondColor = Color.fromRgb8 (216, 222, 232),
    fontSizePt = 10.5,
    bondWidthPt = 1.15,
    doubleBondOffsetPt = 3.0,
    wedgeWidthPt = 4.6,
    paddingPt = 16.0,
    colorByElement = true,
    typeface = FontBook.latinModernPair
  }

  val monochrome : t = {
    base = mkBase (VizTheme.tikz, "monochrome", Color.white, Color.black, FontBook.latinModernPair),
    name = "monochrome",
    background = Color.white,
    foreground = Color.black,
    bondColor = Color.black,
    fontSizePt = 10.0,
    bondWidthPt = 0.9,
    doubleBondOffsetPt = 2.6,
    wedgeWidthPt = 4.2,
    paddingPt = 14.0,
    colorByElement = false,
    typeface = FontBook.latinModernPair
  }

  fun brightenForDark (c : Color.t) : Color.t =
    let
      val hsl = Color.toHsl c
      val l' = Real.max (0.62, #l hsl)
      val s' = Real.min (0.95, #s hsl * 1.1)
    in
      Color.fromHsl {h = #h hsl, s = s', l = l', a = #a hsl}
    end

  fun darkenForLight (c : Color.t) : Color.t =
    let
      val hsl = Color.toHsl c
      val l' = Real.min (0.44, #l hsl)
      val s' = Real.min (0.95, #s hsl * 1.05)
    in
      Color.fromHsl {h = #h hsl, s = s', l = l', a = #a hsl}
    end

  fun elementColor (theme : t) (z : int) : Color.t =
    if not (#colorByElement theme) then #foreground theme
    else
      let
        val bgLum = Color.luminance (#background theme)
        val isDarkBg = bgLum < 0.2
      in
        if z = 6 then
          (* Carbon uses dark charcoal on light themes, light silver-gray on dark themes *)
          if isDarkBg then Color.fromRgb8 (190, 198, 210)
          else Color.fromRgb8 (36, 40, 48)
        else if z = 1 then
          if isDarkBg then Color.fromRgb8 (236, 240, 246)
          else Color.fromRgb8 (90, 96, 108)
        else
          let
            val zSafe = if z < 0 orelse z > ChemElement.maxAtomicNum then 0 else z
            val (r, g, b) = ChemElement.cpkColor zSafe
            val base = Color.fromRgb8 (Word8.toInt r, Word8.toInt g, Word8.toInt b)
          in
            if isDarkBg then
              if Color.contrastRatio (#background theme, base) >= 4.0 then base
              else brightenForDark base
            else
              if Color.contrastRatio (#background theme, base) >= 3.2 then base
              else darkenForLight base
          end
      end

  fun withBase (viz : VizTheme.t) (th : t) : t =
    let
      val bc =
        if Color.approxEqual 1.0e~3 (#bondColor th, #foreground th)
           orelse Color.contrastRatio (#background viz, #bondColor th) < 2.5
        then #foreground viz
        else #bondColor th
    in
      {
        base = viz,
        name = #name th,
        background = #background viz,
        foreground = #foreground viz,
        bondColor = bc,
        fontSizePt = #fontSizePt th,
        bondWidthPt = #bondWidthPt th,
        doubleBondOffsetPt = #doubleBondOffsetPt th,
        wedgeWidthPt = #wedgeWidthPt th,
        paddingPt = #paddingPt th,
        colorByElement = #colorByElement th,
        typeface = #typeface viz
      }
    end
end
