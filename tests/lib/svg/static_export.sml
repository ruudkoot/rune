(* libraries: test/unit color geom2d image font opentype draw svg/draw *)
(* M4 tests for SvgDraw.fromDrawWith / staticExportOptions:
   - Backward compatibility of SvgDraw.fromDraw = fromDrawWith defaultExportOptions
   - Tag stripping (includeTags = false) and requireBackground = true error handling
   - Glyph <defs>/<use> deduplication across GlyphRun, Paragraph, and Math (#prims)
     (>= 2 occurrences -> <defs><path id="gN"/> + <use xlink:href="#gN"/>; 1-use inline)
   - OpenType.postScriptName NONE fallback without glyph ID collisions
   - CTM + <use x y> interaction inside transformed groups (raster MAE <= 1.0/255)
   - Draw.Raster data:image/png;base64,... retention through pruneUnusedDefs + sanitize
   - SvgValidate.validate Svg.Svg1_1 = 0 diagnostics and byte-identical determinism *)
structure SvgStaticExportTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  val opts96 : DrawRaster.options = {
    dpi = 96.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  val staticWriteCfg : Svg.write_config = {
    profile = Svg.Svg1_1,
    precision = 2,
    writeXmlDecl = false,
    pretty = false,
    prettyWidth = 80,
    compactPaths = true,
    gzipLevel = #gzipLevel Svg.defaultWriteConfig
  }

  fun imageMaeRgba (img1 : Image.t, img2 : Image.t) : real =
    let
      val w = Image.width img1
      val h = Image.height img1
      fun loopY (y, acc) =
        if y >= h then acc
        else
          let
            fun loopX (x, a) =
              if x >= w then a
              else
                let
                  val (r1, g1, b1, a1) = Image.getRgba8 (img1, x, y)
                  val (r2, g2, b2, a2) = Image.getRgba8 (img2, x, y)
                  val d =
                    Real.fromInt (Int.abs (Word8.toInt r1 - Word8.toInt r2)
                                  + Int.abs (Word8.toInt g1 - Word8.toInt g2)
                                  + Int.abs (Word8.toInt b1 - Word8.toInt b2)
                                  + Int.abs (Word8.toInt a1 - Word8.toInt a2))
                in
                  loopX (x + 1, a + d)
                end
          in
            loopY (y + 1, loopX (0, acc))
          end
    in
      loopY (0, 0.0) / Real.fromInt (Int.max (1, w * h * 4))
    end

  fun countUsesAndDefs (doc : Svg.document) : int * int =
    let
      val uses = ref 0
      val glyphDefs = ref 0
      fun walkDef (Svg.Shape {shape = Svg.Path _, common, ...}) =
            (case #id common of
               SOME idStr =>
                 if String.isPrefix "g" idStr then glyphDefs := !glyphDefs + 1 else ()
             | NONE => ())
        | walkDef _ = ()
      fun walk n =
        case n of
          Svg.Defs {children, ...} => List.app walkDef children
        | Svg.Use _ => uses := !uses + 1
        | Svg.Group {children, ...} => List.app walk children
        | Svg.SvgEl {children, ...} => List.app walk children
        | Svg.Switch {children, ...} => List.app walk children
        | Svg.Anchor {children, ...} => List.app walk children
        | _ => ()
    in
      List.app walk (#children (#root doc));
      (!uses, !glyphDefs)
    end

  fun testDefaultsAndRequireBackground () =
    let
      val scNoBg : Draw.scene = {
        widthPt = 40.0,
        heightPt = 30.0,
        background = NONE,
        root = Draw.Tagged {
          id = 7, role = "box",
          child = Draw.Fill {
            contours = P.rect {minX = 4.0, minY = 4.0, maxX = 24.0, maxY = 20.0},
            rule = Draw.NonZero,
            paint = Draw.Solid Color.black
          }
        }
      }
      val scBg : Draw.scene = {
        widthPt = 40.0,
        heightPt = 30.0,
        background = SOME Color.white,
        root = #root scNoBg
      }
      val s1 = Svg.toString (SvgDraw.fromDraw scBg)
      val s2 = Svg.toString (SvgDraw.fromDrawWith SvgDraw.defaultExportOptions scBg)
      val raisedMissingBg =
        (ignore (SvgDraw.fromDrawWith {includeTags = false, dedupGlyphs = true, requireBackground = true} scNoBg); false)
        handle Svg.SvgError {code = "SVG-MISSING-BACKGROUND", ...} => true
      val staticDoc = SvgDraw.fromDrawWith SvgDraw.staticExportOptions scBg
      val staticXml = Svg.write staticWriteCfg staticDoc
      val diags = SvgValidate.validate Svg.Svg1_1 staticDoc
    in
      check ("fromDraw matches fromDrawWith defaultExportOptions", s1 = s2);
      check ("requireBackground=true rejects background=NONE", raisedMissingBg);
      check ("includeTags=false strips tag-*, data-rune-tag-id, and role",
             not (String.isSubstring "tag-7" staticXml)
             andalso not (String.isSubstring "data-rune-tag-id" staticXml)
             andalso not (String.isSubstring "role=" staticXml));
      check ("data-rune-background passes SvgValidate Svg1_1 with 0 diagnostics",
             String.isSubstring "data-rune-background=\"true\"" staticXml
             andalso List.null diags)
    end

  fun testGlyphDedupAcrossRunParagraphMathAndTransform () =
    let
      val book = FontBook.default ()
      (* 'A' appears multiple times across GlyphRun, Paragraph, and Math;
         'Z' appears only once across the entire scene -> kept inline. *)
      val run1 = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 10.0, "AAZ")
      val para1 = FontLayout.layoutMixedMath {
        book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
        maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "A $x^2$"
      val math1 = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 10.0, style = FontMath.DisplayStyle
      }) "\\frac{A + x}{A + 2}"
      val sc : Draw.scene = {
        widthPt = 200.0,
        heightPt = 140.0,
        background = SOME Color.white,
        root = Draw.Group [
          Draw.Tagged {
            id = 1, role = "label",
            child = Draw.GlyphRun {origin = G.pt (12.0, 24.0), glyphs = run1, paint = Draw.Solid Color.black}
          },
          Draw.Paragraph {origin = G.pt (12.0, 52.0), paragraph = para1, paint = Draw.Solid (Color.fromRgb8 (20, 40, 120))},
          Draw.Transform (G.mul (G.translate (110.0, 88.0), G.rotateDeg 20.0),
            Draw.Math {origin = G.pt (0.0, 0.0), mathBox = math1, paint = Draw.Solid Color.black})
        ]
      }

      val rawDoc = SvgDraw.fromDraw sc
      val staticDoc0 = SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc
      val staticDoc = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig (SvgEdit.pruneUnusedDefs staticDoc0)
      val diags = SvgValidate.validate Svg.Svg1_1 staticDoc
      val xml1 = Svg.write staticWriteCfg staticDoc
      val xml2 = Svg.write staticWriteCfg (SvgEdit.sanitize SvgEdit.defaultSanitizeConfig (SvgEdit.pruneUnusedDefs (SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc)))
      val reparsed = Svg.parse xml1

      val (useCount, defCount) = countUsesAndDefs reparsed
      val imgRaw = SvgDraw.rasterize (book, opts96) rawDoc
      val imgStatic = SvgDraw.rasterize (book, opts96) reparsed
      val mae = imageMaeRgba (imgRaw, imgStatic)
    in
      check ("dedup produces <defs><path id=\"gN\"> and <use xlink:href=\"#gN\"> (defs="
             ^ Int.toString defCount ^ ", uses=" ^ Int.toString useCount ^ ")",
             defCount >= 2 andalso useCount >= 4 andalso useCount > defCount);
      check ("Svg1_1 serialization emits xlink:href and version=\"1.1\"",
             String.isSubstring "xlink:href=\"#g0\"" xml1
             andalso String.isSubstring "version=\"1.1\"" xml1);
      check ("SvgValidate Svg1_1 produces 0 diagnostics", List.null diags);
      check ("repeated static export is byte-for-byte identical", xml1 = xml2);
      check ("96 DPI raster MAE <= 1.0 / 255 (actual=" ^ Real.toString mae ^ ")",
             mae <= 1.0)
    end

  fun testAnonFontFallbackAndRasterRetention () =
    let
      val book = FontBook.default ()
      val baseFont = FontBook.resolve (book, FontBook.defaultQuery)
      val anon1 = OpenType.withNames (baseFont, [])
      (* Create a second anonymous font with different head.unitsPerEm so outlines differ at same sizePt *)
      val anon2 =
        case OpenType.rawTable (anon1, "head") of
          NONE => OpenType.withNames (baseFont, [{platformId = 3, encodingId = 1, languageId = 1033, nameId = 1, text = "Alt"}])
        | SOME headBytes =>
            let
              val upm = #unitsPerEm (OpenType.metrics anon1)
              val upm2 = upm * 2
              val head2 = Word8Vector.tabulate (Word8Vector.length headBytes, fn i =>
                if i = 18 then Word8.fromInt ((upm2 div 256) mod 256)
                else if i = 19 then Word8.fromInt (upm2 mod 256)
                else Word8Vector.sub (headBytes, i))
            in
              OpenType.withRawTable (anon1, "head", head2)
            end

      val gidA = Option.getOpt (OpenType.glyphId (anon1, Char.ord #"A"), 1)
      fun mkGlyph (f, x, y) : FontShape.shaped_glyph = {
        glyphId = gidA,
        codepoint = SOME (Char.ord #"A"),
        cluster = 0,
        xAdvancePt = 8.0,
        yAdvancePt = 0.0,
        xOffsetPt = 0.0,
        yOffsetPt = 0.0,
        font = f,
        sizePt = 14.0
      }

      val rasterTile = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
          let val px = i div 4; val ch = i mod 4; val x = px mod 8; val y = px div 8
          in
            case ch of
              0 => Word8.fromInt (30 * x)
            | 1 => Word8.fromInt (30 * y)
            | 2 => 0w180
            | _ => 0w255
          end)
      }

      val sc : Draw.scene = {
        widthPt = 120.0,
        heightPt = 60.0,
        background = SOME Color.white,
        root = Draw.Group [
          Draw.Raster {image = rasterTile, dest = {minX = 4.0, minY = 4.0, maxX = 36.0, maxY = 36.0}, bilinear = false},
          Draw.GlyphRun {
            origin = G.pt (44.0, 24.0),
            glyphs = [mkGlyph (anon1, 0.0, 0.0), mkGlyph (anon1, 0.0, 0.0)],
            paint = Draw.Solid Color.black
          },
          Draw.GlyphRun {
            origin = G.pt (44.0, 48.0),
            glyphs = [mkGlyph (anon2, 0.0, 0.0), mkGlyph (anon2, 0.0, 0.0)],
            paint = Draw.Solid Color.black
          }
        ]
      }

      val rawDoc = SvgDraw.fromDraw sc
      val staticDoc = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig (SvgEdit.pruneUnusedDefs (SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc))
      val xml = Svg.write staticWriteCfg staticDoc
      val reparsed = Svg.parse xml
      val (_, defCount) = countUsesAndDefs reparsed
      val mae = imageMaeRgba (SvgDraw.rasterize (book, opts96) rawDoc, SvgDraw.rasterize (book, opts96) reparsed)
    in
      check ("postScriptName=NONE fallback distinguishes anon1 and anon2 into 2 glyph defs",
             not (Option.isSome (OpenType.postScriptName anon1))
             andalso not (Option.isSome (OpenType.postScriptName anon2))
             andalso defCount = 2);
      check ("Draw.Raster data:image/png;base64, retained after sanitize",
             String.isSubstring "data:image/png;base64," xml);
      check ("SvgValidate Svg1_1 passes with 0 diagnostics",
             List.null (SvgValidate.validate Svg.Svg1_1 staticDoc));
      check ("anon fonts + raster MAE <= 1.0 / 255 (actual=" ^ Real.toString mae ^ ")",
             mae <= 1.0)
    end

  fun testPolygonMeshEdgeCancellationAndPathMerge () =
    let
      val book = FontBook.default ()
      fun tri (a, b, c) = [G.SegLine (a, b), G.SegLine (b, c), G.SegLine (c, a)]
      (* 2x2 quad grid triangulated as 8 CCW triangles sharing internal edges *)
      fun cellTris (x0, y0, x1, y1) =
        let
          val a = G.pt (x0, y0)
          val b = G.pt (x1, y0)
          val c = G.pt (x1, y1)
          val d = G.pt (x0, y1)
        in
          [tri (a, b, c), tri (a, c, d)]
        end
      val meshContours =
        cellTris (10.0, 10.0, 40.0, 40.0)
        @ cellTris (40.0, 10.0, 70.0, 40.0)
        @ cellTris (10.0, 40.0, 40.0, 70.0)
        @ cellTris (40.0, 40.0, 70.0, 70.0)

      val strokeStyle : P.stroke_style = {
        widthPt = 1.5,
        cap = P.CapRound,
        join = P.JoinRound,
        dash = [],
        dashOffset = 0.0
      }
      val gridColor = Color.fromRgb8 (40, 80, 120)
      val fillColor = Color.fromRgb8 (60, 150, 210)
      val sc : Draw.scene = {
        widthPt = 90.0,
        heightPt = 90.0,
        background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {contours = meshContours, rule = Draw.NonZero, paint = Draw.Solid fillColor},
          Draw.Fill {
            contours = P.rect {minX = 72.0, minY = 10.0, maxX = 82.0, maxY = 24.0},
            rule = Draw.NonZero,
            paint = Draw.Solid fillColor
          },
          Draw.Group [
            Draw.Stroke {contours = [[G.SegLine (G.pt (10.0, 80.0), G.pt (40.0, 80.0))]], style = strokeStyle, paint = Draw.Solid gridColor},
            Draw.Stroke {contours = [[G.SegLine (G.pt (50.0, 80.0), G.pt (80.0, 80.0))]], style = strokeStyle, paint = Draw.Solid gridColor}
          ]
        ]
      }

      val rawDoc = SvgDraw.fromDraw sc
      val rawXml = Svg.toString rawDoc
      val staticDoc = SvgEdit.sanitize SvgEdit.defaultSanitizeConfig (SvgEdit.pruneUnusedDefs (SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc))
      val staticXml = Svg.write staticWriteCfg staticDoc
      val reparsed = Svg.parse staticXml
      val mae = imageMaeRgba (SvgDraw.rasterize (book, opts96) rawDoc, SvgDraw.rasterize (book, opts96) reparsed)
      fun countPaths (n, acc) =
        case n of
          Svg.Shape {shape = Svg.Path _, children, ...} => List.foldl countPaths (acc + 1) children
        | Svg.Group {children, ...} => List.foldl countPaths acc children
        | Svg.SvgEl {children, ...} => List.foldl countPaths acc children
        | _ => acc
      val staticPaths = List.foldl countPaths 0 (#children (#root reparsed))
    in
      check ("mesh edge cancellation + path merge shrinks SVG (" ^ Int.toString (String.size staticXml) ^ " < " ^ Int.toString (String.size rawXml) ^ ")",
             String.size staticXml * 2 < String.size rawXml);
      check ("adjacent fills and strokes merge across Draw.Group into <= 3 body paths (actual=" ^ Int.toString staticPaths ^ ")",
             staticPaths <= 3);
      check ("SvgValidate Svg1_1 passes with 0 diagnostics",
             List.null (SvgValidate.validate Svg.Svg1_1 staticDoc));
      check ("polygon mesh + merge MAE <= 1.0 / 255 (actual=" ^ Real.toString mae ^ ")",
             mae <= 1.0)
    end

  val tests =
    Test.describe "svg/static_export"
      [Test.it "defaults-and-require-background" testDefaultsAndRequireBackground,
       Test.it "glyph-dedup-across-run-paragraph-math-transform" testGlyphDedupAcrossRunParagraphMathAndTransform,
       Test.it "anon-font-fallback-and-raster-retention" testAnonFontFallbackAndRasterRetention,
       Test.it "polygon-mesh-edge-cancellation-and-path-merge" testPolygonMeshEdgeCancellationAndPathMerge]
end

structure SvgStaticExportTestsMain =
  Main (struct val name = "svg/static_export" val tests = SvgStaticExportTests.tests end)
val () = SvgStaticExportTestsMain.main ()
