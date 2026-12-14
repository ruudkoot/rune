(* Standalone Rune-only example: Native 2D vector scene DAG (Draw + DrawPath)
   combining cubic Bezier curves, Kurbo strokeToFill dashed parallel Bezier
   expansion, perceptual Oklab linear and radial gradients, Clip, Mask,
   Opacity, Multiply Blend, interactive Tagged nodes verified by Draw.hitTest,
   and seamless mixed LaTeX prose+math typography; demonstrating Alternative A1
   across DrawRaster (rasterize, rasterizeWithCache, clipRectPx dirty-rect
   exact equivalence) -> Png.encode, bidirectional SvgDraw (fromDraw ->
   Svg.toString -> Svg.parse -> toDraw + rasterize + SvgValidate), and vector
   %PDF-2.0 export via PdfDraw.fromDrawBytes + PdfValidate ProfilePdf2_0. *)
structure DrawVector2dSvgPdfExample =
struct
  structure G = Geom2d
  structure P = DrawPath

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("vector_2d_svg_pdf failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun bytesEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun lp i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else lp (i + 1)
    in
      n = Word8Vector.length b andalso lp 0
    end

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun starContours (cx : real, cy : real, r : real) : G.segment list list =
    let
      val pts = Vector.tabulate (5, fn i =>
        let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
        in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)
    in
      P.polygon pts
    end

  fun verifyClipRectMatch (fullImg : Image.t, dirtyImg : Image.t, clip : DrawRaster.rect_px) : bool =
    let
      val cropped = Image.crop (fullImg, clip)
    in
      Image.width dirtyImg = #width clip
      andalso Image.height dirtyImg = #height clip
      andalso bytesEqual (Image.toCompactBytes cropped, Image.toCompactBytes dirtyImg)
    end

  fun buildScene (book : FontBook.t) : Draw.scene * int =
    let
      val w = 360.0
      val h = 240.0

      (* Smooth cubic Bezier wave expanded directly via Kurbo strokeToFill. *)
      val bezWave =
        P.build (
          P.cubicTo (G.pt (175.0, 148.0), G.pt (225.0, 42.0), G.pt (280.0, 96.0)) (
            P.cubicTo (G.pt (78.0, 40.0), G.pt (118.0, 148.0), G.pt (150.0, 96.0)) (
              P.moveTo (G.pt (28.0, 96.0)) P.empty)))
      val dashedStyle : P.stroke_style = {
        widthPt = 4.0,
        cap = P.CapRound,
        join = P.JoinRound,
        dash = [10.0, 5.0],
        dashOffset = 0.0
      }
      val kurboFillContours = P.strokeToFill dashedStyle bezWave
      val () = need (List.length kurboFillContours >= 4,
                     "Kurbo strokeToFill produced too few dashed contours")

      (* Mixed prose + inline LaTeX math paragraph + display equation. *)
      val para = FontLayout.layoutMixedMath {
        book = book,
        typeface = FontBook.latinModernPair,
        sizePt = 10.5,
        maxWidthPt = SOME 320.0,
        lineHeightFactor = 1.3,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.KnuthPlassOptimal,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } "Kurbo parallel Bezier $B(t) = (1-t)^3 P_0 + 3(1-t)^2 t P_1 + 3(1-t) t^2 P_2 + t^3 P_3$"

      val mathEq = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair,
        sizePt = 11.5,
        style = FontMath.DisplayStyle
      }) "L = \\int_0^1 \\sqrt{x'(t)^2 + y'(t)^2}\\,\\mathrm{d}t"

      val cardNode =
        Draw.Tagged {
          id = 101,
          role = "backdrop-card",
          child = Draw.FillAndStroke {
            contours = P.roundedRect ({minX = 12.0, minY = 12.0, maxX = w - 12.0, maxY = h - 12.0}, 12.0, 12.0),
            rule = Draw.NonZero,
            fill = Draw.LinearGradient {
              p0 = G.pt (12.0, 12.0),
              p1 = G.pt (w - 12.0, h - 12.0),
              space = ColorPalette.InterpOklab,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (245, 248, 255)},
                {offset = 0.5, color = Color.fromRgb8 (236, 244, 252)},
                {offset = 1.0, color = Color.fromRgb8 (224, 236, 248)}
              ]
            },
            style = {widthPt = 1.5, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid (Color.fromRgb8 (148, 163, 184))
          }
        }

      (* Radial Oklab orb tagged for hit-testing. *)
      val orbNode =
        Draw.Tagged {
          id = 202,
          role = "oklab-orb",
          child = Draw.Fill {
            contours = P.circle (G.pt (78.0, 96.0), 34.0),
            rule = Draw.NonZero,
            paint = Draw.RadialGradient {
              center = G.pt (78.0, 96.0),
              focal = G.pt (68.0, 86.0),
              radius = 34.0,
              space = ColorPalette.InterpOklab,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (255, 232, 130)},
                {offset = 0.55, color = Vector.sub (ColorPalette.okabeIto, 0)},
                {offset = 1.0, color = Vector.sub (ColorPalette.okabeIto, 5)}
              ]
            }
          }
        }

      (* Kurbo expanded dashed Bezier ribbon + solid centerline stroke. *)
      val kurboWaveNode =
        Draw.Tagged {
          id = 303,
          role = "kurbo-wave",
          child = Draw.Group [
            Draw.Fill {
              contours = kurboFillContours,
              rule = Draw.NonZero,
              paint = Draw.LinearGradient {
                p0 = G.pt (28.0, 50.0),
                p1 = G.pt (280.0, 140.0),
                space = ColorPalette.InterpOklab,
                stops = [
                  {offset = 0.0, color = Vector.sub (ColorPalette.okabeIto, 4)},
                  {offset = 1.0, color = Vector.sub (ColorPalette.okabeIto, 2)}
                ]
              }
            },
            Draw.Stroke {
              contours = bezWave,
              style = {widthPt = 1.0, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
              paint = Draw.Solid (Color.fromRgba8 (15, 23, 42, 0.55))
            }
          ]
        }

      (* Clipped + Multiply-blended + isolated-Opacity star badge. *)
      val clippedBadge =
        Draw.Clip {
          contours = P.circle (G.pt (308.0, 88.0), 32.0),
          rule = Draw.NonZero,
          child = Draw.Group [
            Draw.Fill {
              contours = P.rect {minX = 274.0, minY = 54.0, maxX = 342.0, maxY = 122.0},
              rule = Draw.NonZero,
              paint = Draw.Solid (Color.fromRgb8 (219, 234, 254))
            },
            Draw.Opacity (0.78, Draw.Fill {
              contours = starContours (308.0, 88.0, 26.0),
              rule = Draw.EvenOdd,
              paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 6))
            }),
            Draw.Blend (Draw.Multiply, Draw.Fill {
              contours = P.circle (G.pt (318.0, 96.0), 18.0),
              rule = Draw.NonZero,
              paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 1))
            })
          ]
        }

      (* Alpha-masked accent bar below the wave. *)
      val maskedBand =
        Draw.Mask {
          mode = Draw.MaskAlpha,
          mask = Draw.Fill {
            contours = P.roundedRect ({minX = 24.0, minY = 152.0, maxX = 336.0, maxY = 166.0}, 5.0, 5.0),
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (24.0, 159.0),
              p1 = G.pt (336.0, 159.0),
              space = ColorPalette.InterpLinearRgb,
              stops = [
                {offset = 0.0, color = Color.fromRgba8 (255, 255, 255, 0.95)},
                {offset = 1.0, color = Color.fromRgba8 (255, 255, 255, 0.15)}
              ]
            }
          },
          child = Draw.Fill {
            contours = P.rect {minX = 24.0, minY = 152.0, maxX = 336.0, maxY = 166.0},
            rule = Draw.NonZero,
            paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 4))
          }
        }

      val scene : Draw.scene = {
        widthPt = w,
        heightPt = h,
        background = SOME Color.white,
        root = Draw.Group [
          cardNode,
          orbNode,
          kurboWaveNode,
          clippedBadge,
          maskedBand,
          Draw.Paragraph {
            origin = G.pt (24.0, 18.0),
            paragraph = para,
            paint = Draw.Solid (Color.fromRgb8 (15, 23, 42))
          },
          Draw.Math {
            origin = G.pt (28.0, 204.0),
            mathBox = mathEq,
            paint = Draw.Solid (Color.fromRgb8 (15, 65, 115))
          }
        ]
      }
    in
      (scene, List.length kurboFillContours)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()
      val (scene, kurboCount) = buildScene book

      (* 1. Analytical bounds and geometric Draw.hitTest verification. *)
      val bb = Draw.bounds (#root scene)
      val () =
        case bb of
          G.EmptyBox => need (false, "expected non-empty scene bounds")
        | G.Box b =>
            need (#minX b <= 13.0 andalso #maxX b >= 347.0
                  andalso #minY b <= 13.0 andalso #maxY b >= 227.0,
                  "scene bounds outside expected card extent")

      val hitsOrb = Draw.hitTest (scene, G.pt (78.0, 96.0), 1.0)
      val hitsCardOnly = Draw.hitTest (scene, G.pt (220.0, 195.0), 1.0)
      val hitsOutside = Draw.hitTest (scene, G.pt (3.0, 3.0), 0.5)
      val () = need (hitsOrb = [202, 101], "expected orb (202) above card (101)")
      val () = need (hitsCardOnly = [101], "expected card-only hit [101]")
      val () = need (List.null hitsOutside, "expected no hit outside card")

      (* 2. Native DrawRaster: full raster, persistent-cache raster, and dirty-rect equivalence. *)
      val optsFull : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val imgFull = DrawRaster.rasterize (book, optsFull) scene
      val glyphCache = FontRaster.createCache {maxEntries = 256, maxBytes = 1048576}
      val imgCached1 = DrawRaster.rasterizeWithCache (glyphCache, book, optsFull) scene
      val stats1 = FontRaster.cacheStats glyphCache
      val imgCached2 = DrawRaster.rasterizeWithCache (glyphCache, book, optsFull) scene
      val stats2 = FontRaster.cacheStats glyphCache
      val () = need (bytesEqual (Image.toCompactBytes imgFull, Image.toCompactBytes imgCached1)
                     andalso bytesEqual (Image.toCompactBytes imgFull, Image.toCompactBytes imgCached2),
                     "rasterizeWithCache pixels differ from rasterize")
      val () = need (#hits stats2 > #hits stats1,
                     "second rasterizeWithCache frame did not reuse glyph cache")

      val dirtyClip : DrawRaster.rect_px = {x = 40, y = 48, width = 120, height = 96}
      val optsDirty : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = SOME dirtyClip,
        limits = DrawRaster.defaultLimits
      }
      val imgDirty = DrawRaster.rasterize (book, optsDirty) scene
      val dirtyOk = verifyClipRectMatch (imgFull, imgDirty, dirtyClip)
      val () = need (dirtyOk, "clipRectPx dirty-rect sub-rectangle pixels differ from full raster")

      val pngBytes = Png.encode imgFull
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = 360 andalso #height pngHdr = 240,
                     "PNG header dimensions mismatch")
      val pngDecoded = Png.decode pngBytes
      val () = need (bytesEqual (Image.toCompactBytes imgFull, Image.toCompactBytes pngDecoded),
                     "PNG decode round-trip mismatch")

      (* 3. Alternative A1: Vector SVG 2 round-trip via SvgDraw + SvgValidate. *)
      val svgDoc = SvgDraw.fromDraw scene
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "exported SVG 2 failed SvgValidate")
      val svgText = Svg.toString svgDoc
      val svgParsed = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 svgParsed, "reparsed SVG 2 invalid")
      val rtScene = SvgDraw.toDraw book svgParsed
      val () = need (Real.abs (#widthPt rtScene - #widthPt scene) < 1.0e~6
                     andalso Real.abs (#heightPt rtScene - #heightPt scene) < 1.0e~6,
                     "SvgDraw round-trip dimensions mismatch")
      val svgRaster = SvgDraw.rasterize (book, optsFull) svgParsed
      val () = need (Image.width svgRaster = 360 andalso Image.height svgRaster = 240,
                     "SvgDraw.rasterize dimensions mismatch")

      (* 4. Alternative A1: Vector %PDF-2.0 export via PdfDraw + PdfValidate ProfilePdf2_0. *)
      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune 2D Vector Showcase",
        author = SOME "Rune Draw Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) scene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0 andalso Pdf.pageCount pdfDoc = 1,
                     "parsed PDF version or page count mismatch")
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (List.null pdfDiags andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc,
                     "PdfValidate ProfilePdf2_0 reported diagnostics")

      (* Write PNG, SVG, and PDF to --out DIR (or a temporary directory cleaned up on exit). *)
      val (pngSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "vector_2d.png")
            val pSvg = OS.Path.concat (dir, "vector_2d.svg")
            val pPdf = OS.Path.concat (dir, "vector_2d.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes,
                           "output artifact size mismatch")
          in
            (s1, s2, s3)
          end)
    in
      print "Draw 2D Vector Scene, Rasterizer, SVG 2, and PDF 2.0 Example\n";
      print ("  scene: " ^ fmt2 (#widthPt scene) ^ "x" ^ fmt2 (#heightPt scene) ^
             "pt kurboDashedContours=" ^ Int.toString kurboCount ^
             " hitTest=(orb=[202,101], card=[101], outside=[])\n");
      print ("  raster-png: " ^ Int.toString (Image.width imgFull) ^ "x" ^
             Int.toString (Image.height imgFull) ^
             " cacheHits=" ^ Int.toString (#hits stats2) ^
             " dirtyRectExact=" ^ Bool.toString dirtyOk ^
             " pngBytes=" ^ Int.toString pngSz ^ "\n");
      print ("  svg2-roundtrip: diagnostics=" ^ Int.toString (List.length svgDiags) ^
             " svgBytes=" ^ Int.toString svgSz ^
             " raster=" ^ Int.toString (Image.width svgRaster) ^ "x" ^
             Int.toString (Image.height svgRaster) ^ "\n");
      print ("  pdf2-export: header=%PDF-2.0 pages=" ^ Int.toString (Pdf.pageCount pdfDoc) ^
             " diagnostics=" ^ Int.toString (List.length pdfDiags) ^
             " pdfBytes=" ^ Int.toString pdfSz ^ "\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (vector_2d.png, vector_2d.svg, vector_2d.pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: vector_2d_svg_pdf [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = DrawVector2dSvgPdfExample.main ()
