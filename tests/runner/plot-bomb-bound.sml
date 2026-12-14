(* M17 capped-heap bomb-resistance proof: verifies all six font, SVG, raster,
   3D BSP/Z-buffer, mathematical/statistical plotting, and PDF vector export
   adversarial bomb classes are rejected cleanly (structured library errors or
   strictly bounded fallback) inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. GSUB/GPOS cyclic & 65536x expansion bomb, malformed MATH, BiDi depth > 125, LaTeX > 64
     2. SVG <use> 2^25 billion-laughs DAG, cyclic <use>, deep <use> chain, cyclic <clipPath>/<mask>
     3. Raster 100000x100000 gigapixel bomb, group/opacity depth > 64, tiny/degenerate dashes, glyph cache cap
     4. 3D BSP 40-quad split bomb (maxBspFragments cap), corrupt Mesh3d indices, gigapixel Z-buffer bomb
     5. Adaptive sin(1/x)/pole sampler, huge grid/bins/degree/facet caps, blowup ODE y'=y^2, non-positive Log10/NaN
     6. PDF vector export invalid dims, 100000x100000 vector page, degenerate/NaN transforms, huge glyph, 400-deep scene *)
structure PlotBombBound =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath

  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0
  val negInf : real = ~1.0 / 0.0

  (* ---- Small byte & string helpers ---- *)

  fun putU16 (x : int) : Word8.word list =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in
      [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
       Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))]
    end

  fun putU32 (x : int) : Word8.word list =
    let val u = Word32.fromInt x
    in
      [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
       Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))]
    end

  fun putTag (s : string) : Word8.word list =
    List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  fun cov1 (gids : int list) : Word8.word list =
    putU16 1 @ putU16 (List.length gids) @ List.concat (List.map putU16 gids)

  fun repeatStr (s : string, k : int) : string =
    String.concat (List.tabulate (k, fn _ => s))

  fun raisesRasterLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DrawRaster.RasterLimitError _ => true

  (* ---- Bomb 1: GSUB/GPOS expansion & cycle, malformed MATH, BiDi > 125, LaTeX > 64 ---- *)

  fun testBomb1FontGsubMathBidi () : bool =
    let
      (* 1a. BiDi deep explicit isolates/embeddings (> 125) and bracket stack (> 63) *)
      val rli = Utf8.encode 0x2067
      val pdi = Utf8.encode 0x2069
      val rle = Utf8.encode 0x202B
      val pdf = Utf8.encode 0x202C
      val deepIso = repeatStr (rli, 200) ^ "abc" ^ repeatStr (pdi, 200)
      val deepEmb = repeatStr (rle, 200) ^ "xyz" ^ repeatStr (pdf, 200)
      val deepBr = repeatStr ("(", 120) ^ "x" ^ repeatStr (")", 120)
      val b1 = FontBidi.itemize FontBidi.DirAuto deepIso
      val b2 = FontBidi.itemize FontBidi.DirAuto deepEmb
      val b3 = FontBidi.itemize FontBidi.DirAuto deepBr
      val maxLvl1 = List.foldl (fn (r : FontBidi.bidi_run, m) => Int.max (#level r, m)) 0 (#runs b1)
      val maxLvl2 = List.foldl (fn (r : FontBidi.bidi_run, m) => Int.max (#level r, m)) 0 (#runs b2)
      val bidiOk =
        maxLvl1 <= 127 andalso not (List.null (#runs b1))
        andalso maxLvl2 <= 127 andalso not (List.null (#runs b2))
        andalso not (List.null (#runs b3))

      (* 1b. LaTeX deep nesting bombs (> 64): braces, \frac, \left...\right *)
      fun raisesMathParse s =
        (ignore (FontMath.parseLatex s); false)
        handle FontMath.MathParseError _ => true
      val braceBomb = repeatStr ("{", 80) ^ "x" ^ repeatStr ("}", 80)
      val fracBomb = repeatStr ("\\frac{1}{", 70) ^ "x" ^ repeatStr ("}", 70)
      val leftBomb = repeatStr ("\\left(", 70) ^ "x" ^ repeatStr ("\\right)", 70)
      val mathDepthOk =
        raisesMathParse braceBomb
        andalso raisesMathParse fracBomb
        andalso raisesMathParse leftBomb

      (* 1c. Cyclic GSUB/GPOS Context lookups & 16^4 = 65536x MultipleSubst expansion bomb *)
      val baseFont = OpenTypeOutline.createTrueType {
        familyName = "BombFont", styleName = "Regular", postScriptName = "BombFont-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [{name = "a", codepoints = [97], advanceWidth = 500, lsb = 0, contours = []}]
      }
      val q : FontBook.query = {
        families = ["BombFont"], weight = 400, slant = FontBook.Upright,
        stretch = FontBook.NormalStretch, monospace = false
      }
      fun wrapSingleLk (feat, lkType, subBytes) =
        let
          val sl = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
                   @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
          val fl = putU16 1 @ putTag feat @ putU16 8 @ putU16 0 @ putU16 1 @ putU16 0
          val ll = putU16 1 @ putU16 4 @ putU16 lkType @ putU16 0 @ putU16 1 @ putU16 8 @ subBytes
          val slOff = 10
          val flOff = slOff + List.length sl
          val llOff = flOff + List.length fl
        in
          Word8Vector.fromList (putU32 0x00010000 @ putU16 slOff @ putU16 flOff @ putU16 llOff @ sl @ fl @ ll)
        end

      val cycSub = putU16 3 @ putU16 1 @ putU16 1 @ putU16 12 @ putU16 0 @ putU16 0 @ cov1 [1]
      val cycGsub = wrapSingleLk ("liga", 5, cycSub)
      val cycGpos = wrapSingleLk ("kern", 7, cycSub)
      val fCyc = OpenType.withRawTable (OpenType.withRawTable (baseFont, "GSUB", cycGsub), "GPOS", cycGpos)
      val bCyc = FontBook.addFont (FontBook.default (), fCyc)
      val gsCyc = FontShape.shapeRun (bCyc, q, FontShape.defaultOptions 12.0, "aaa")

      val multSub =
        putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [1]
        @ putU16 16 @ List.concat (List.tabulate (16, fn _ => putU16 1))
      val sl = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
               @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
      val fl = putU16 1 @ putTag "liga" @ putU16 8 @ putU16 0 @ putU16 4
               @ putU16 0 @ putU16 1 @ putU16 2 @ putU16 3
      val oneLk = putU16 2 @ putU16 0 @ putU16 1 @ putU16 8 @ multSub
      val lsz = List.length oneLk
      val ll =
        putU16 4 @ putU16 10 @ putU16 (10 + lsz) @ putU16 (10 + 2 * lsz) @ putU16 (10 + 3 * lsz)
        @ oneLk @ oneLk @ oneLk @ oneLk
      val expGsub = Word8Vector.fromList (
        putU32 0x00010000 @ putU16 10 @ putU16 (10 + List.length sl)
        @ putU16 (10 + List.length sl + List.length fl) @ sl @ fl @ ll)
      val fExp = OpenType.withRawTable (baseFont, "GSUB", expGsub)
      val bExp = FontBook.addFont (FontBook.default (), fExp)
      val gsExp = FontShape.shapeRun (bExp, q, FontShape.defaultOptions 12.0, "aaaaaaaaaa")

      (* 1d. Malformed/truncated GDEF/GSUB/GPOS/kern/MATH tables *)
      val junk = Word8Vector.fromList [0w0, 0w1, 0w255, 0w255, 0w255, 0w255, 0w128]
      val fJunk =
        OpenType.withRawTable (
          OpenType.withRawTable (
            OpenType.withRawTable (
              OpenType.withRawTable (
                OpenType.withRawTable (baseFont, "GDEF", junk),
                "GSUB", junk),
              "GPOS", junk),
            "kern", junk),
          "MATH", junk)
      val bJunk = FontBook.addFont (FontBook.default (), fJunk)
      val gsJunk = FontShape.shapeRun (bJunk, q, FontShape.defaultOptions 12.0, "aaa")
      val mJunk = FontMath.typeset (bJunk, {
        typeface = {prose = q, mathFamily = "BombFont", scaleMathToExHeight = true},
        sizePt = 12.0, style = FontMath.DisplayStyle
      }) "\\frac{a}{a}"

      val shapeOk =
        List.length gsCyc = 3
        andalso List.length gsExp <= 80
        andalso List.length gsJunk = 3
        andalso #widthPt mJunk >= 0.0
    in
      bidiOk andalso mathDepthOk andalso shapeOk
    end

  (* ---- Bomb 2: SVG <use> billion-laughs DAG & cyclic <use> / <clipPath> / <mask> ---- *)

  fun testBomb2SvgUseAndCycleBombs (book : FontBook.t) : bool =
    let
      fun raisesUseLimit (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
             | Svg.SvgError _ => false

      (* 2a. Direct self-cycle <use> *)
      val selfCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"60\" height=\"60\">",
        "<g id=\"a\"><use href=\"#a\"/></g>",
        "</svg>"
      ])

      (* 2b. Mutual cycle a -> b -> a *)
      val mutualCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"60\" height=\"60\">",
        "<defs>",
        "<g id=\"a\"><use href=\"#b\"/></g>",
        "<g id=\"b\"><use href=\"#a\"/></g>",
        "</defs>",
        "<use href=\"#a\"/>",
        "</svg>"
      ])

      (* 2c. 25-level binary <use> billion-laughs DAG bomb (2^25 = 33,554,432 virtual nodes) *)
      fun mkLevel 0 =
            SvgBuild.g [SvgBuild.id "lvl0"]
              [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
        | mkLevel k =
            let val prev = "#lvl" ^ Int.toString (k - 1)
            in
              SvgBuild.g [SvgBuild.id ("lvl" ^ Int.toString k)] [
                SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
              ]
            end
      val dagBomb =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.defs (List.tabulate (26, mkLevel)),
          SvgBuild.use [] {href = "#lvl25", x = 0.0, y = 0.0}
        ]

      (* 2d. 40-deep linear <use> chain exceeding maxUseDepth = 32 *)
      fun mkChain 0 =
            SvgBuild.g [SvgBuild.id "c0"]
              [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 2.0, height = 2.0}]
        | mkChain k =
            SvgBuild.g [SvgBuild.id ("c" ^ Int.toString k)]
              [SvgBuild.use [] {href = "#c" ^ Int.toString (k - 1), x = 0.0, y = 0.0}]
      val deepChain =
        SvgBuild.doc {width = 20.0, height = 20.0} [
          SvgBuild.defs (List.tabulate (41, mkChain)),
          SvgBuild.use [] {href = "#c40", x = 0.0, y = 0.0}
        ]

      (* 2e. Cyclic <clipPath> and cyclic <mask> *)
      val clipCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">",
        "<defs><clipPath id=\"cp\" clip-path=\"url(#cp)\"><rect width=\"20\" height=\"20\"/></clipPath></defs>",
        "<rect width=\"40\" height=\"40\" clip-path=\"url(#cp)\"/>",
        "</svg>"
      ])
      val maskCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">",
        "<defs><mask id=\"mk\"><rect width=\"20\" height=\"20\" fill=\"#fff\" mask=\"url(#mk)\"/></mask></defs>",
        "<rect width=\"40\" height=\"40\" mask=\"url(#mk)\"/>",
        "</svg>"
      ])
    in
      raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) selfCycle)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) mutualCycle)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 500}) dagBomb)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) dagBomb)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) deepChain)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) clipCycle)
      andalso raisesUseLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 2000}) maskCycle)
    end

  (* ---- Bomb 3: Raster canvas pixel-bomb, group depth > 64, tiny dashes, glyph cache ---- *)

  fun testBomb3RasterCanvasDepthDash (book : FontBook.t) : bool =
    let
      val baseOpts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      fun mkScene (w, h, root) : Draw.scene = {
        widthPt = w, heightPt = h, background = SOME Color.white, root = root
      }

      (* 3a. Gigapixel canvas 100000x100000 & 10000x10000 (> 64M) & giant DPI rejected pre-alloc *)
      val hugeReject =
        raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (100000.0, 100000.0, Draw.Empty)))
        andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (10000.0, 10000.0, Draw.Empty)))
        andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, {
          dpi = 1.0e8, tolerancePx = 0.05, hintText = FontRaster.HintNone,
          lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
        }) (mkScene (100.0, 100.0, Draw.Empty)))
        andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (nan, 10.0, Draw.Empty)))
        andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (posInf, 10.0, Draw.Empty)))

      (* 3b. Excessive group / opacity nesting depth (> default maxDepth = 64) *)
      val leaf = Draw.Fill {
        contours = P.rect {minX = 1.0, minY = 1.0, maxX = 8.0, maxY = 8.0},
        rule = Draw.NonZero, paint = Draw.Solid Color.black
      }
      fun nestGroup (0, n) = n | nestGroup (k, n) = Draw.Group [nestGroup (k - 1, n)]
      fun nestOpacity (0, n) = n | nestOpacity (k, n) = Draw.Opacity (0.98, nestOpacity (k - 1, n))
      val depthReject =
        raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (16.0, 16.0, nestGroup (100, leaf))))
        andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (16.0, 16.0, nestOpacity (80, leaf))))

      (* 3c. Degenerate zero-length, tiny [1e-12], NaN, and 5000-entry dash bombs *)
      val line = P.polyline (Vector.fromList [G2.pt (0.0, 10.0), G2.pt (1000.0, 10.0)])
      val hugePat = List.tabulate (5000, fn _ => 1.0)
      val badPats : (real list * real) list = [
        ([0.0], 0.0),
        ([0.0, 0.0], 0.0),
        ([1.0e~12], 0.0),
        ([1.0e~12, 1.0e~12], 0.0),
        ([nan, 2.0], 0.0),
        ([posInf, 2.0], 0.0),
        (hugePat, 0.0)
      ]
      val dashOk =
        List.all (fn (pat, off) =>
          let
            val st : P.stroke_style = {
              widthPt = 2.0, cap = P.CapRound, join = P.JoinMiter 4.0,
              dash = pat, dashOffset = off
            }
            val _ = P.dashContours (pat, off) line
            val cs = P.strokeToFill st line
          in
            List.length cs <= 20000
          end) badPats

      (* 3d. Huge glyph sizePx & huge SDF spreadPx clamped behind tight cache byte cap *)
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val gA = Option.valOf (OpenType.glyphId (f, 65))
      val tinyCache = FontRaster.createCache {maxEntries = 10, maxBytes = 512}
      val bmHuge = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = 1.0e8, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmSdf = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = 20.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.Sdf {spreadPx = 5000.0}
      }
      val cacheOk =
        #width bmHuge = 0
        andalso #width bmSdf <= 200
        andalso #bytes (FontRaster.cacheStats tinyCache) <= 512
    in
      hugeReject andalso depthReject andalso dashOk andalso cacheOk
    end

  (* ---- Bomb 4: 3D BSP split-bomb, corrupt Mesh3d, gigapixel Z-buffer bomb ---- *)

  fun testBomb4Draw3dBspAndZbuf (book : FontBook.t) : bool =
    let
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 6.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}
      }
      (* 4a. 40 mutually intersecting tilted quads -> BSP split bomb capped by maxBspFragments *)
      val quads = List.tabulate (40, fn i =>
        let
          val ang = Real.fromInt i * Math.pi / 40.0
          val c = Math.cos ang
          val s = Math.sin ang
          val z = Real.fromInt (i mod 5 - 2) * 0.1
        in
          Draw3d.Polygon3d {
            vertices = Vector.fromList [
              G3.pt3 (~c, ~1.0, z - s), G3.pt3 (c, ~1.0, z + s),
              G3.pt3 (c, 1.0, z + s), G3.pt3 (~c, 1.0, z - s)
            ],
            fill = Color.fromRgb8 (100, 150, 200), stroke = NONE,
            shading = Draw3d.FlatDirectional, opacity = 1.0
          }
        end)
      (* 4b. Corrupt Mesh3d with out-of-bounds indices & NaN/Inf vertices *)
      val badMesh = Draw3d.Mesh3d {
        vertices = Vector.fromList [
          G3.pt3 (nan, 0.0, 0.0), G3.pt3 (posInf, negInf, 0.0), G3.pt3 (1.0, 0.0, 0.0)
        ],
        normals = NONE,
        colors = Vector.fromList [],
        triangles = Vector.fromList [(0, 1, 2), (~1, 0, 1), (0, 999999, 2)],
        shading = Draw3d.FlatDirectional,
        opacity = 1.0
      }
      val sc : Draw3d.scene3d = {
        widthPt = 64.0, heightPt = 64.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3,
        root = Draw3d.Group3d (badMesh :: quads)
      }
      val p80 = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 80}) sc
      val p400 = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 400}) sc
      val zImg = Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 1}) sc

      (* 4c. Gigapixel Z-buffer dimensions rejected before allocation *)
      val hugeSc : Draw3d.scene3d = {
        widthPt = 50000.0, heightPt = 50000.0, background = NONE,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3, root = Draw3d.Empty3d
      }
      val zHugeReject =
        raisesRasterLimit (fn () => Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 2}) hugeSc)
    in
      Real.== (#widthPt p80, 64.0)
      andalso Real.== (#widthPt p400, 64.0)
      andalso Image.width zImg = 64 andalso Image.height zImg = 64
      andalso zHugeReject
    end

  (* ---- Bomb 5: Adaptive sampler, contour/grid/bins, blowup ODE, KDE, Log10/NaN, facets ---- *)

  fun testBomb5PlotSamplerOdeKdeFacet (book : FontBook.t) : bool =
    let
      (* 5a. Pathological oscillatory/singular closures: sin(1/x), 1/x, tan(x), raising/NaN *)
      val figSing = Plot.single (
        Plot.withSizePt (160.0, 120.0) (
          Plot.withXLim (~1.0, 1.0) (
            Plot.withYLim (~5.0, 5.0) (
              Plot.plot2d [
                Plot.fun2d (fn x => Math.sin (1.0 / x)),
                Plot.fun2d (fn x => 1.0 / x),
                Plot.fun2d Math.tan,
                Plot.fun2d (fn x => if x > 0.0 then raise Div else nan)
              ]))))
      val cfSing = Plot.compile book figSing

      (* 5b. Huge gridN / histogram bins / hexbin / poly degree / bad KDE rejected or capped *)
      val xs = Vector.tabulate (40, fn i => Real.fromInt i)
      val pts = Vector.tabulate (40, fn i => (Real.fromInt i, Real.fromInt i * 0.5))
      val figCapStat = Plot.single (Plot.withSizePt (140.0, 100.0) (Plot.plot2d [
        Plot.histogram {bins = Stats.FixedBins 500000, density = false} xs,
        Plot.hexbin {bins = 99999} pts,
        Plot.smoothPoly {degree = 200, showCi95 = false} pts
      ]))
      val figCapVec = Plot.single (Plot.withSizePt (140.0, 100.0) (Plot.plot2d [
        Plot.quiver2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), grid = (5000, 5000)}, fn (x, y) => (y, ~x)),
        Plot.odeDirectionField2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), grid = (5000, 5000)}, fn (x, y) => x - y),
        Plot.stream2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), density = 1000.0}, fn (x, y) => (~y, x)),
        Plot.kde2dContour {grid = (5000, 5000), levels = 5000, filled = false} (xs, Vector.map (fn x => x * 0.5 + 1.0) xs),
        Plot.contour2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), grid = (96, 96),
                         levels = 50000, filled = false, showLabels = false}, fn (x, y) => x * x + y * y)
      ]))
      val cfCapStat = Plot.compile book figCapStat
      val cfCapVec = Plot.compile book figCapVec
      val badKdeRejected =
        (ignore (Stats.kde1d {kernel = Stats.GaussianKernel, bandwidth = Stats.Silverman,
                              gridSize = 1, range = NONE} xs); false)
        handle Stats.StatsError _ => true
      val nanKdeRejected =
        (ignore (Stats.kde1d {kernel = Stats.GaussianKernel, bandwidth = Stats.Silverman,
                              gridSize = 32, range = NONE} (Vector.fromList [nan, posInf, 1.0])); false)
        handle Stats.StatsError _ => true

      (* 5c. Finite-time blowup ODE y' = y^2 with huge maxSteps=50M under both RK45 & Rosenbrock23 *)
      val blowDpOpts : Ode.options = {
        method = Ode.DormandPrince45, rtol = 1.0e~6, atol = 1.0e~9,
        minStep = 1.0e~10, maxStep = NONE, initialStep = NONE, maxSteps = 50000000
      }
      val blowRosOpts : Ode.options = {
        method = Ode.Rosenbrock23Stiff, rtol = 1.0e~5, atol = 1.0e~8,
        minStep = 1.0e~10, maxStep = NONE, initialStep = NONE, maxSteps = 50000000
      }
      val solDp = Ode.solveIvp blowDpOpts {
        rhs = fn (_, y) => let val v = Vector.sub (y, 0) in Vector.fromList [v * v] end,
        t0 = 0.0, t1 = 5.0, y0 = Vector.fromList [1.0]
      }
      val solRos = Ode.solveIvp blowRosOpts {
        rhs = fn (_, y) => let val v = Vector.sub (y, 0) in Vector.fromList [v * v] end,
        t0 = 0.0, t1 = 5.0, y0 = Vector.fromList [1.0]
      }
      val figOdeBlow = Plot.single (Plot.withSizePt (140.0, 100.0) (Plot.plot2d [
        Plot.odePhase2d ({
          xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
          initials = [(1.0, 1.0)], tSpan = (0.0, 5.0), odeOptions = blowDpOpts
        }, fn (x, y) => (x * x + 1.0, y * y + 1.0))
      ]))
      val cfOdeBlow = Plot.compile book figOdeBlow
      val odeOk =
        #status solDp <> Ode.Completed andalso #stepsTaken solDp <= 100000
        andalso #status solRos <> Ode.Completed andalso #stepsTaken solRos <= 100000
        andalso Vector.length (#panels2d cfOdeBlow) = 1

      (* 5d. Non-positive Log10 data & all-NaN/Inf series *)
      val figLogNan = Plot.single (
        Plot.withXScale PlotScale.Log10 (
          Plot.withYScale PlotScale.Log10 (
            Plot.plot2d [
              Plot.scatter (Vector.fromList [(~10.0, ~5.0), (0.0, 0.0), (nan, posInf)]),
              Plot.fun2d (fn x => ~x)
            ])))
      val cfLogNan = Plot.compile book figLogNan

      (* 5e. Excessive facet count (300 groups -> capped <= 64) & 500x500 grid *)
      val manyRows = Vector.tabulate (300, fn i => ("G" ^ Int.toString i, Real.fromInt i, Real.fromInt (i mod 7)))
      val facetBomb = PlotStat.facetWrap {by = #1, cols = 50, freeScales = true}
        (fn (_, sub) => Plot.plot2d (PlotStat.scatterBy {x = #2, y = #3, colorBy = NONE, sizeBy = NONE} sub))
        manyRows
      val cfFacet = Plot.compile book facetBomb
      val tinyFig = Plot.single (Plot.withSizePt (64.0, 48.0) (Plot.plot2d [Plot.fun2d Math.sin]))
      val cfHugeGrid = Plot.compile book (Plot.grid {rows = 500, cols = 500, gapPt = 4.0} [tinyFig, tinyFig])

      (* 5f. Gigapixel Plot.toImage rejected pre-allocation *)
      val hugePlotFig = Plot.single (Plot.withSizePt (100000.0, 100000.0) (Plot.plot2d [Plot.fun2d Math.sin]))
      val hugePlotReject =
        raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 72.0}) hugePlotFig)
    in
      Vector.length (#panels2d cfSing) = 1
      andalso Vector.length (#panels2d cfCapStat) = 1
      andalso Vector.length (#panels2d cfCapVec) = 1
      andalso badKdeRejected andalso nanKdeRejected
      andalso odeOk
      andalso Vector.length (#panels2d cfLogNan) = 1
      andalso Vector.length (#panels2d cfFacet) <= 64
      andalso Vector.length (#panels2d cfHugeGrid) = 2
      andalso hugePlotReject
    end

  (* ---- Bomb 6: PDF vector export invalid dims, huge canvas, degenerate matrix, deep scene ---- *)

  fun testBomb6PdfVectorExport (book : FontBook.t) : bool =
    let
      fun raisesPdfError (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle PdfCos.PdfError _ => true

      (* 6a. Non-positive, NaN, and Inf scene dimensions raise PdfCos.PdfError *)
      val badDimReject =
        raisesPdfError (fn () => PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions)
          {widthPt = 0.0, heightPt = 10.0, background = NONE, root = Draw.Empty})
        andalso raisesPdfError (fn () => PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions)
          {widthPt = ~5.0, heightPt = 10.0, background = NONE, root = Draw.Empty})
        andalso raisesPdfError (fn () => PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions)
          {widthPt = nan, heightPt = 10.0, background = NONE, root = Draw.Empty})
        andalso raisesPdfError (fn () => PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions)
          {widthPt = posInf, heightPt = 10.0, background = NONE, root = Draw.Empty})

      (* 6b. Oversized 100000x100000 vector page emits compact bounded PDF without gigapixel alloc *)
      val hugeVecBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) {
        widthPt = 100000.0, heightPt = 100000.0, background = SOME Color.white,
        root = Draw.Fill {
          contours = P.rect {minX = 10.0, minY = 10.0, maxX = 100.0, maxY = 100.0},
          rule = Draw.NonZero, paint = Draw.Solid Color.black
        }
      }
      val hugeVecOk =
        Word8Vector.length hugeVecBytes > 0
        andalso Word8Vector.length hugeVecBytes < 16384
        andalso Pdf.pageCount (Pdf.parse hugeVecBytes) = 1

      (* 6c. Degenerate/non-finite transforms, NaN segments, huge/NaN glyphs, and 400-deep scene *)
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val gA = Option.valOf (OpenType.glyphId (f, 65))
      fun mkGlyph sz : FontShape.shaped_glyph = {
        font = f, glyphId = gA, codepoint = SOME 65, cluster = 0,
        sizePt = sz, xAdvancePt = 10.0, yAdvancePt = 0.0, xOffsetPt = 0.0, yOffsetPt = 0.0
      }
      fun nestGroup (0, n) = n | nestGroup (k, n) = Draw.Group [nestGroup (k - 1, n)]
      fun nestTrans (0, n) = n
        | nestTrans (k, n) = Draw.Transform (G2.translate (0.1, 0.1), nestTrans (k - 1, n))
      val leaf = Draw.Fill {
        contours = P.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 20.0},
        rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (30, 60, 120))
      }
      val badMatNan : G2.matrix = {a = nan, b = posInf, c = negInf, d = 0.0, e = nan, f = posInf}
      val zeroMat : G2.matrix = {a = 0.0, b = 0.0, c = 0.0, d = 0.0, e = 0.0, f = 0.0}
      val advScene : Draw.scene = {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Transform (badMatNan, leaf),
          Draw.Transform (zeroMat, leaf),
          Draw.Fill {
            contours = [[G2.SegLine (G2.pt (nan, posInf), G2.pt (10.0, 10.0))]],
            rule = Draw.NonZero, paint = Draw.Solid Color.black
          },
          Draw.GlyphRun {
            origin = G2.pt (10.0, 40.0),
            glyphs = [mkGlyph 1.0e8, mkGlyph (~10.0), mkGlyph nan, mkGlyph 12.0],
            paint = Draw.Solid Color.black
          },
          Draw.Opacity (nan, leaf),
          nestGroup (400, leaf),
          nestTrans (320, leaf)
        ]
      }
      val advBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) advScene
      val advParsed = Pdf.parse advBytes
      val advOk =
        Pdf.pageCount advParsed = 1
        andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 advParsed
    in
      badDimReject andalso hugeVecOk andalso advOk
    end

  fun main () : unit =
    let
      val book = FontBook.default ()
      val b1 = testBomb1FontGsubMathBidi ()
      val b2 = testBomb2SvgUseAndCycleBombs book
      val b3 = testBomb3RasterCanvasDepthDash book
      val b4 = testBomb4Draw3dBspAndZbuf book
      val b5 = testBomb5PlotSamplerOdeKdeFacet book
      val b6 = testBomb6PdfVectorExport book
      val passed =
        (if b1 then 1 else 0)
        + (if b2 then 1 else 0)
        + (if b3 then 1 else 0)
        + (if b4 then 1 else 0)
        + (if b5 then 1 else 0)
        + (if b6 then 1 else 0)
    in
      if passed = 6 then
        print "PASS plot-bomb-bound: 6/6 bombs rejected cleanly under 16 MiB heap limit\n"
      else (
        print ("FAIL plot-bomb-bound: " ^ Int.toString passed ^ "/6 bombs rejected"
               ^ " (font-gsub-math-bidi=" ^ Bool.toString b1
               ^ " svg-use-cycles=" ^ Bool.toString b2
               ^ " raster-depth-dash=" ^ Bool.toString b3
               ^ " draw3d-bsp-zbuf=" ^ Bool.toString b4
               ^ " plot-sampler-ode-facet=" ^ Bool.toString b5
               ^ " pdf-vector-export=" ^ Bool.toString b6 ^ ")\n");
        OS.Process.exit OS.Process.failure
      )
    end
end

val () = PlotBombBound.main ()
