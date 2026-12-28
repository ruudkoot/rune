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

  fun sanitizePos (x : real, lo : real, hi : real, fallback : real) : real =
    if Real.isFinite x andalso x > 0.0 then Real.max (lo, Real.min (hi, x))
    else fallback

  fun sanitizeNonNeg (x : real, hi : real, fallback : real) : real =
    if Real.isFinite x andalso x >= 0.0 then Real.min (hi, x)
    else fallback

  fun adaptForContrast (bg : Color.t, isDarkBg : bool, c : Color.t) : Color.t =
    let
      val target = if isDarkBg then 4.0 else 3.2
    in
      if Color.contrastRatio (bg, c) >= target then c
      else
        let
          val hsl = Color.toHsl c
          val h = #h hsl
          val a = #a hsl
        in
          if isDarkBg then
            let
              val s' = Real.min (0.92, #s hsl)
              fun search (0, _, hi) = Color.fromHsl {h = h, s = s', l = hi, a = a}
                | search (k, lo, hi) =
                    let
                      val mid = 0.5 * (lo + hi)
                      val cand = Color.fromHsl {h = h, s = s', l = mid, a = a}
                    in
                      if Color.contrastRatio (bg, cand) >= target then
                        search (k - 1, lo, mid)
                      else
                        search (k - 1, mid, hi)
                    end
            in
              search (12, #l hsl, 1.0)
            end
          else
            let
              val s' = Real.min (0.95, #s hsl * 1.05)
              fun search (0, lo, _) = Color.fromHsl {h = h, s = s', l = lo, a = a}
                | search (k, lo, hi) =
                    let
                      val mid = 0.5 * (lo + hi)
                      val cand = Color.fromHsl {h = h, s = s', l = mid, a = a}
                    in
                      if Color.contrastRatio (bg, cand) >= target then
                        search (k - 1, mid, hi)
                      else
                        search (k - 1, lo, mid)
                    end
            in
              search (12, 0.0, #l hsl)
            end
        end
    end

  fun elementColor (theme : t) (z : int) : Color.t =
    if not (#colorByElement theme) then #foreground theme
    else
      let
        val bg = #background theme
        val bgLum = Color.luminance bg
        val isDarkBg = bgLum < 0.18
        val raw =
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
            in
              Color.fromRgb8 (Word8.toInt r, Word8.toInt g, Word8.toInt b)
            end
      in
        adaptForContrast (bg, isDarkBg, raw)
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
        fontSizePt = sanitizePos (#fontSizePt th, 4.0, 144.0, 10.0),
        bondWidthPt = sanitizePos (#bondWidthPt th, 0.1, 20.0, 1.0),
        doubleBondOffsetPt = sanitizePos (#doubleBondOffsetPt th, 0.5, 40.0, 2.6),
        wedgeWidthPt = sanitizePos (#wedgeWidthPt th, 0.5, 40.0, 4.2),
        paddingPt = sanitizeNonNeg (#paddingPt th, 500.0, 14.0),
        colorByElement = #colorByElement th,
        typeface = #typeface viz
      }
    end
end
