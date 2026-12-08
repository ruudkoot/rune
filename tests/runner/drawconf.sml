(* Pure-SML 2D/3D Vector Graphics, Software Rasterizer, SvgDraw, and PdfDraw
   Conformance Runner (docs/plans/lib/plot.md, M15). Cross-checks lib/draw,
   SvgDraw (lib/svg), and PdfDraw (lib/pdf) against installed engines:
     1. libcairo.so.2   -- filled cubic Beziers, NonZero/EvenOdd winding,
                           caps/joins/dashes, linear/radial gradients, alpha, clips
     2. librsvg-2.so.2  -- SvgDraw.rasterize & SvgDraw.fromDraw -> toDraw parity
     3. mutool + gs + pdftotext + PdfValidate -- PdfDraw %PDF-2.0 clean parse,
                           0 warnings/errors, pixel MAE parity vs DrawRaster
     4. Draw3d          -- BspExactVector vs rasterizeZBuffer parity on cyclic &
                           penetrating 3D meshes, frustum clipping, SVG/PDF export *)
structure DrawConf : sig val run : string list -> unit end =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath

  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun writeBytesFile (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readBytesFile (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun fmtFix (digits : int) (r : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c)
      (Real.fmt (StringCvt.FIX (SOME digits)) r)

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun hasPyCdlls (libs : string list) : bool =
    isExec "/usr/bin/python3" andalso
    let
      val code = "import ctypes; " ^ String.concatWith "; " (List.map (fn l => "ctypes.CDLL('" ^ l ^ "')") libs)
    in
      OS.Process.isSuccess (OS.Process.system ("/usr/bin/python3 -c " ^ shQuote code ^ " >/dev/null 2>&1"))
    end

  fun runCmdCapture (cmd : string, outFile : string) : bool * string =
    let
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ shQuote outFile ^ " 2>&1"))
      val out = (readTextFile outFile) handle IO.Io _ => ""
    in (ok, out) end

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun starPts (cx : real, cy : real, r : real) : G2.point list =
    List.tabulate (5, fn i =>
      let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
      in G2.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)

  fun starContours (cx : real, cy : real, r : real) : G2.segment list list =
    P.polygon (Vector.fromList (starPts (cx, cy, r)))

  fun imageMaeRgb (img1 : Image.t, img2 : Image.t) : real =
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
                  val (r1, g1, b1, _) = Image.getRgba8 (img1, x, y)
                  val (r2, g2, b2, _) = Image.getRgba8 (img2, x, y)
                  val d = Real.fromInt (Int.abs (Word8.toInt r1 - Word8.toInt r2)
                                        + Int.abs (Word8.toInt g1 - Word8.toInt g2)
                                        + Int.abs (Word8.toInt b1 - Word8.toInt b2))
                in loopX (x + 1, a + d) end
          in loopY (y + 1, loopX (0, acc)) end
    in
      loopY (0, 0.0) / Real.fromInt (Int.max (1, w * h * 3))
    end

  (* Parse binary P6 PPM emitted by mutool draw -F ppm *)
  fun parsePpmP6 (bytes : Word8Vector.vector) : (int * int * Word8Vector.vector * int) option =
    let
      val n = Word8Vector.length bytes
      fun byteAt i = Word8.toInt (Word8Vector.sub (bytes, i))
      fun isSp b = b = 32 orelse b = 9 orelse b = 10 orelse b = 13
      fun skipWs i =
        if i >= n then i
        else if isSp (byteAt i) then skipWs (i + 1)
        else if byteAt i = 35 then
          let fun skipLine j = if j >= n orelse byteAt j = 10 then j + 1 else skipLine (j + 1)
          in skipWs (skipLine (i + 1)) end
        else i
      fun readTok i =
        let
          val s = skipWs i
          fun endTok j = if j >= n orelse isSp (byteAt j) orelse byteAt j = 35 then j else endTok (j + 1)
          val e = endTok s
        in (Byte.unpackStringVec (Word8VectorSlice.slice (bytes, s, SOME (e - s))), e) end
      val (magic, p1) = readTok 0
      val (ws, p2) = readTok p1
      val (hs, p3) = readTok p2
      val (ms, p4) = readTok p3
      val dataOff = if p4 < n andalso isSp (byteAt p4) then p4 + 1 else p4
    in
      if magic <> "P6" then NONE
      else
        case (Int.fromString ws, Int.fromString hs, Int.fromString ms) of
          (SOME w, SOME h, SOME 255) =>
            if w > 0 andalso h > 0 andalso dataOff + w * h * 3 <= n then SOME (w, h, bytes, dataOff)
            else NONE
        | _ => NONE
    end

  fun maeImageVsPpm (img : Image.t, ppmBytes : Word8Vector.vector) : real option =
    case parsePpmP6 ppmBytes of
      NONE => NONE
    | SOME (pw, ph, buf, off) =>
        if pw <> Image.width img orelse ph <> Image.height img then NONE
        else
          let
            fun loopY (y, acc) =
              if y >= ph then acc
              else
                let
                  fun loopX (x, a) =
                    if x >= pw then a
                    else
                      let
                        val (r1, g1, b1, _) = Image.getRgba8 (img, x, y)
                        val k = off + (y * pw + x) * 3
                        val r2 = Word8.toInt (Word8Vector.sub (buf, k))
                        val g2 = Word8.toInt (Word8Vector.sub (buf, k + 1))
                        val b2 = Word8.toInt (Word8Vector.sub (buf, k + 2))
                        val d = Real.fromInt (Int.abs (Word8.toInt r1 - r2)
                                              + Int.abs (Word8.toInt g1 - g2)
                                              + Int.abs (Word8.toInt b1 - b2))
                      in loopX (x + 1, a + d) end
                in loopY (y + 1, loopX (0, acc)) end
          in SOME (loopY (0, 0.0) / Real.fromInt (pw * ph * 3)) end

  (* ---- Result accumulator ---- *)

  type ctx = {
    oracleEnabled : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantSection (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME f => String.isSubstring f name

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS drawconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ section ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL drawconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, section : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP drawconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  (* ---- Section 1: Pure-SML Core 2D, Dirty-Rect, Cache, & Bomb Guards ---- *)

  fun runCoreAndSecurity (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "core")) andalso not (wantSection (c, "security")) then ()
    else
      let
        val () =
          if not (wantSection (c, "core")) then ()
          else
            let
              (* Dirty-rect clipRectPx exact parity vs full-frame crop + rasterizeWithCache *)
              val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "Clip")
              val sc : Draw.scene = {
                widthPt = 80.0, heightPt = 80.0, background = SOME Color.white,
                root = Draw.Group [
                  Draw.Tagged {
                    id = 11, role = "card",
                    child = Draw.Fill {
                      contours = P.roundedRect ({minX = 6.0, minY = 6.0, maxX = 74.0, maxY = 74.0}, 8.0, 8.0),
                      rule = Draw.NonZero,
                      paint = Draw.LinearGradient {
                        p0 = G2.pt (6.0, 6.0), p1 = G2.pt (74.0, 74.0),
                        space = ColorPalette.InterpOklab,
                        stops = [{offset = 0.0, color = Color.fromRgb8 (40, 110, 220)},
                                 {offset = 1.0, color = Color.fromRgb8 (240, 170, 30)}]
                      }
                    }
                  },
                  Draw.Blend (Draw.Multiply, Draw.Fill {
                    contours = P.circle (G2.pt (40.0, 40.0), 22.0),
                    rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (210, 60, 80))
                  }),
                  Draw.GlyphRun {origin = G2.pt (18.0, 44.0), glyphs = glyphs, paint = Draw.Solid Color.black}
                ]
              }
              val full = DrawRaster.rasterize (book, opts72) sc
              val subRect = {x = 16, y = 20, width = 36, height = 32}
              val optsSub : DrawRaster.options = {
                dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
                lcdText = false, clipRectPx = SOME subRect, limits = DrawRaster.defaultLimits
              }
              val sub = DrawRaster.rasterize (book, optsSub) sc
              val dirtyExact =
                Image.width sub = 36 andalso Image.height sub = 32 andalso
                List.all (fn dy =>
                  List.all (fn dx =>
                    Image.getRgba8 (sub, dx, dy) = Image.getRgba8 (full, 16 + dx, 20 + dy))
                    (List.tabulate (36, fn i => i)))
                  (List.tabulate (32, fn i => i))
              val cache = FontRaster.createCache {maxEntries = 64, maxBytes = 262144}
              val c1 = DrawRaster.rasterizeWithCache (cache, book, opts72) sc
              val c2 = DrawRaster.rasterizeWithCache (cache, book, opts72) sc
              val hitOk = Draw.hitTest (sc, G2.pt (20.0, 20.0), 0.5) = [11]
              val cacheOk =
                Image.toCompactBytes c1 = Image.toCompactBytes full
                andalso Image.toCompactBytes c2 = Image.toCompactBytes full
                andalso #hits (FontRaster.cacheStats cache) > 0
            in
              recordBool (c, "core/dirty-rect-cache-hittest", dirtyExact andalso cacheOk andalso hitOk,
                "clipRectPx pixel-exact crop parity, rasterizeWithCache hits="
                ^ Int.toString (#hits (FontRaster.cacheStats cache)) ^ ", Draw.hitTest Tagged ok")
            end

        val () =
          if not (wantSection (c, "security")) then ()
          else
            let
              fun raisesRasterLimit f =
                (ignore (f ()); false)
                handle DrawRaster.RasterLimitError _ => true
              val limOk =
                raisesRasterLimit (fn () =>
                  DrawRaster.rasterize (book, opts72) {
                    widthPt = 20000.0, heightPt = 20000.0, background = NONE, root = Draw.Empty
                  })
              fun raisesUseLimit f =
                (ignore (f ()); false)
                handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
              val selfCycle = Svg.parse
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\"><g id=\"a\"><use href=\"#a\"/></g></svg>"
              fun mkLvl 0 = SvgBuild.g [SvgBuild.id "l0"] [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
                | mkLvl k =
                    let val prev = "#l" ^ Int.toString (k - 1)
                    in SvgBuild.g [SvgBuild.id ("l" ^ Int.toString k)] [
                         SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                         SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
                       ] end
              val dagBomb = SvgBuild.doc {width = 50.0, height = 50.0} [
                SvgBuild.defs (List.tabulate (26, mkLvl)),
                SvgBuild.use [] {href = "#l25", x = 0.0, y = 0.0}
              ]
              val svgBombOk =
                raisesUseLimit (fn () => SvgDraw.toDraw book selfCycle)
                andalso raisesUseLimit (fn () => SvgDraw.toDraw book dagBomb)
              fun raisesPdfErr f =
                (ignore (f ()); false)
                handle PdfCos.PdfError _ => true
              val pdfGuardOk =
                raisesPdfErr (fn () =>
                  PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {
                    widthPt = 0.0, heightPt = 10.0, background = NONE, root = Draw.Empty
                  })
                andalso raisesPdfErr (fn () =>
                  PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {
                    widthPt = 0.0 / 0.0, heightPt = 10.0, background = NONE, root = Draw.Empty
                  })
            in
              recordBool (c, "security/limits-and-bombs", limOk andalso svgBombOk andalso pdfGuardOk,
                "DrawRaster pixel cap, SVG <use> cycle & 2^25 DAG bomb rejected, PdfDraw invalid dims guarded")
            end
      in () end

  (* ---- Oracle 1: libcairo.so.2 (2D curves, winding, strokes, gradients, alpha, clips) ---- *)

  fun runCairoOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "cairo")) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, "cairo", "skipped (--no-oracle)")
    else if not (hasPyCdlls ["libcairo.so.2"]) then
      recordSkip (c, "cairo", "libcairo.so.2 unavailable")
    else
      withTempDir "drawconf-cairo" (fn dir =>
        let
          val bezContours =
            P.build (
              P.closePath (
                P.cubicTo (G2.pt (10.0, 85.0), G2.pt (10.0, 25.0), G2.pt (60.0, 12.0)) (
                  P.cubicTo (G2.pt (110.0, 25.0), G2.pt (110.0, 85.0), G2.pt (60.0, 108.0)) (
                    P.moveTo (G2.pt (60.0, 12.0)) P.empty))))
          val img1 = DrawRaster.rasterize (book, opts72) {
            widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
            root = Draw.Fill {contours = bezContours, rule = Draw.NonZero,
                              paint = Draw.Solid (Color.fromRgb8 (25, 70, 180))}
          }
          val () = writeBytesFile (joinPath (dir, "c1_bezier.rgba"), Image.toCompactBytes img1)

          val starC = starContours (60.0, 60.0, 48.0)
          val img2nz = DrawRaster.rasterize (book, opts72) {
            widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
            root = Draw.Fill {contours = starC, rule = Draw.NonZero,
                              paint = Draw.Solid (Color.fromRgb8 (200, 30, 50))}
          }
          val img2eo = DrawRaster.rasterize (book, opts72) {
            widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
            root = Draw.Fill {contours = starC, rule = Draw.EvenOdd,
                              paint = Draw.Solid (Color.fromRgb8 (200, 30, 50))}
          }
          val () = writeBytesFile (joinPath (dir, "c2_star_nz.rgba"), Image.toCompactBytes img2nz)
          val () = writeBytesFile (joinPath (dir, "c2_star_eo.rgba"), Image.toCompactBytes img2eo)

          val zig1 = P.polyline (Vector.fromList [G2.pt (15.0, 25.0), G2.pt (45.0, 12.0), G2.pt (75.0, 25.0)])
          val zig2 = P.polyline (Vector.fromList [G2.pt (15.0, 55.0), G2.pt (45.0, 42.0), G2.pt (75.0, 55.0)])
          val zig3 = P.polyline (Vector.fromList [G2.pt (15.0, 85.0), G2.pt (45.0, 72.0), G2.pt (75.0, 85.0)])
          val dashCurve = [[G2.SegCubic (G2.pt (15.0, 110.0), G2.pt (45.0, 92.0), G2.pt (85.0, 128.0), G2.pt (115.0, 108.0))]]
          val acuteMiter = P.polyline (Vector.fromList [G2.pt (90.0, 20.0), G2.pt (115.0, 35.0), G2.pt (90.0, 42.0)])
          val img3 = DrawRaster.rasterize (book, opts72) {
            widthPt = 130.0, heightPt = 130.0, background = SOME Color.white,
            root = Draw.Group [
              Draw.Stroke {contours = zig1,
                           style = {widthPt = 7.0, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                           paint = Draw.Solid (Color.fromRgb8 (20, 20, 20))},
              Draw.Stroke {contours = zig2,
                           style = {widthPt = 7.0, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
                           paint = Draw.Solid (Color.fromRgb8 (10, 110, 50))},
              Draw.Stroke {contours = zig3,
                           style = {widthPt = 7.0, cap = P.CapSquare, join = P.JoinBevel, dash = [], dashOffset = 0.0},
                           paint = Draw.Solid (Color.fromRgb8 (140, 40, 10))},
              Draw.Stroke {contours = acuteMiter,
                           style = {widthPt = 6.0, cap = P.CapButt, join = P.JoinMiter 2.0, dash = [], dashOffset = 0.0},
                           paint = Draw.Solid (Color.fromRgb8 (60, 20, 150))},
              Draw.Stroke {contours = dashCurve,
                           style = {widthPt = 5.0, cap = P.CapButt, join = P.JoinRound, dash = [12.0, 6.0], dashOffset = 3.0},
                           paint = Draw.Solid (Color.fromRgb8 (0, 80, 160))}
            ]
          }
          val () = writeBytesFile (joinPath (dir, "c3_strokes.rgba"), Image.toCompactBytes img3)

          val img4 = DrawRaster.rasterize (book, opts72) {
            widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
            root = Draw.Group [
              Draw.Fill {
                contours = P.rect {minX = 5.0, minY = 5.0, maxX = 115.0, maxY = 55.0},
                rule = Draw.NonZero,
                paint = Draw.LinearGradient {
                  p0 = G2.pt (5.0, 30.0), p1 = G2.pt (115.0, 30.0),
                  space = ColorPalette.InterpSrgb,
                  stops = [{offset = 0.0, color = Color.fromRgb8 (220, 30, 30)},
                           {offset = 0.5, color = Color.fromRgb8 (40, 190, 60)},
                           {offset = 1.0, color = Color.fromRgb8 (30, 60, 230)}]
                }
              },
              Draw.Fill {
                contours = P.rect {minX = 5.0, minY = 62.0, maxX = 115.0, maxY = 115.0},
                rule = Draw.NonZero,
                paint = Draw.RadialGradient {
                  center = G2.pt (60.0, 88.0), focal = G2.pt (48.0, 84.0), radius = 42.0,
                  space = ColorPalette.InterpSrgb,
                  stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 60)},
                           {offset = 1.0, color = Color.fromRgb8 (40, 20, 140)}]
                }
              }
            ]
          }
          val () = writeBytesFile (joinPath (dir, "c4_gradients.rgba"), Image.toCompactBytes img4)

          val img5 = DrawRaster.rasterize (book, opts72) {
            widthPt = 100.0, heightPt = 100.0, background = NONE,
            root = Draw.Group [
              Draw.Fill {contours = P.rect {minX = 15.0, minY = 15.0, maxX = 75.0, maxY = 75.0},
                         rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgba8 (20, 80, 220, 0.8))},
              Draw.Fill {contours = P.circle (G2.pt (58.0, 58.0), 30.0),
                         rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgba8 (230, 40, 30, 0.5))}
            ]
          }
          val () = writeBytesFile (joinPath (dir, "c5_alpha.rgba"), Image.toCompactBytes img5)

          val img6 = DrawRaster.rasterize (book, opts72) {
            widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
            root = Draw.Clip {
              contours = P.circle (G2.pt (50.0, 50.0), 38.0),
              rule = Draw.NonZero,
              child = Draw.Group [
                Draw.Fill {contours = P.rect {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 50.0},
                           rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (30, 140, 200))},
                Draw.Fill {contours = P.rect {minX = 0.0, minY = 50.0, maxX = 100.0, maxY = 100.0},
                           rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (220, 130, 20))},
                Draw.Stroke {
                  contours = P.polyline (Vector.fromList [G2.pt (0.0, 0.0), G2.pt (100.0, 100.0)]),
                  style = {widthPt = 10.0, cap = P.CapButt, join = P.JoinBevel, dash = [], dashOffset = 0.0},
                  paint = Draw.Solid (Color.fromRgb8 (20, 20, 20))
                }
              ]
            }
          }
          val () = writeBytesFile (joinPath (dir, "c6_clip.rgba"), Image.toCompactBytes img6)

          val pyScript = String.concatWith "\n" [
            "import ctypes, math, os, sys",
            "d = sys.argv[1]",
            "cairo = ctypes.CDLL('libcairo.so.2')",
            "c_void_p, c_int, c_double = ctypes.c_void_p, ctypes.c_int, ctypes.c_double",
            "cairo.cairo_image_surface_create.argtypes = [c_int, c_int, c_int]",
            "cairo.cairo_image_surface_create.restype = c_void_p",
            "cairo.cairo_create.argtypes = [c_void_p]; cairo.cairo_create.restype = c_void_p",
            "cairo.cairo_surface_flush.argtypes = [c_void_p]",
            "cairo.cairo_image_surface_get_data.argtypes = [c_void_p]; cairo.cairo_image_surface_get_data.restype = c_void_p",
            "cairo.cairo_image_surface_get_stride.argtypes = [c_void_p]; cairo.cairo_image_surface_get_stride.restype = c_int",
            "cairo.cairo_set_source_rgba.argtypes = [c_void_p, c_double, c_double, c_double, c_double]",
            "cairo.cairo_paint.argtypes = [c_void_p]",
            "cairo.cairo_move_to.argtypes = [c_void_p, c_double, c_double]",
            "cairo.cairo_line_to.argtypes = [c_void_p, c_double, c_double]",
            "cairo.cairo_curve_to.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double, c_double]",
            "cairo.cairo_close_path.argtypes = [c_void_p]",
            "cairo.cairo_rectangle.argtypes = [c_void_p, c_double, c_double, c_double, c_double]",
            "cairo.cairo_arc.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double]",
            "cairo.cairo_set_fill_rule.argtypes = [c_void_p, c_int]",
            "cairo.cairo_fill.argtypes = [c_void_p]",
            "cairo.cairo_stroke.argtypes = [c_void_p]",
            "cairo.cairo_clip.argtypes = [c_void_p]",
            "cairo.cairo_set_line_width.argtypes = [c_void_p, c_double]",
            "cairo.cairo_set_line_cap.argtypes = [c_void_p, c_int]",
            "cairo.cairo_set_line_join.argtypes = [c_void_p, c_int]",
            "cairo.cairo_set_miter_limit.argtypes = [c_void_p, c_double]",
            "cairo.cairo_set_dash.argtypes = [c_void_p, ctypes.POINTER(c_double), c_int, c_double]",
            "cairo.cairo_pattern_create_linear.argtypes = [c_double, c_double, c_double, c_double]",
            "cairo.cairo_pattern_create_linear.restype = c_void_p",
            "cairo.cairo_pattern_create_radial.argtypes = [c_double, c_double, c_double, c_double, c_double, c_double]",
            "cairo.cairo_pattern_create_radial.restype = c_void_p",
            "cairo.cairo_pattern_add_color_stop_rgba.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double]",
            "cairo.cairo_set_source.argtypes = [c_void_p, c_void_p]",
            "cairo.cairo_pattern_destroy.argtypes = [c_void_p]",
            "cairo.cairo_destroy.argtypes = [c_void_p]",
            "cairo.cairo_surface_destroy.argtypes = [c_void_p]",
            "def new_ctx(w, h, white_bg=True):",
            "    surf = cairo.cairo_image_surface_create(0, w, h)",
            "    cr = cairo.cairo_create(surf)",
            "    if white_bg:",
            "        cairo.cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 1.0)",
            "        cairo.cairo_paint(cr)",
            "    return surf, cr",
            "def to_rgba_bytes(surf, w, h):",
            "    cairo.cairo_surface_flush(surf)",
            "    ptr = cairo.cairo_image_surface_get_data(surf)",
            "    stride = cairo.cairo_image_surface_get_stride(surf)",
            "    raw = ctypes.string_at(ptr, stride * h)",
            "    out = bytearray(w * h * 4)",
            "    for y in range(h):",
            "        row = y * stride",
            "        for x in range(w):",
            "            b, g, r, a = raw[row+x*4], raw[row+x*4+1], raw[row+x*4+2], raw[row+x*4+3]",
            "            if a == 0: ur, ug, ub = 0, 0, 0",
            "            elif a == 255: ur, ug, ub = r, g, b",
            "            else:",
            "                ur = min(255, int(round(r * 255.0 / a)))",
            "                ug = min(255, int(round(g * 255.0 / a)))",
            "                ub = min(255, int(round(b * 255.0 / a)))",
            "            k = (y * w + x) * 4",
            "            out[k], out[k+1], out[k+2], out[k+3] = ur, ug, ub, a",
            "    return bytes(out)",
            "def metrics(rune_path, cairo_bytes, alpha_only=False):",
            "    rb = open(rune_path, 'rb').read()",
            "    assert len(rb) == len(cairo_bytes)",
            "    n = len(rb) // 4",
            "    s_abs = 0.0; s_sq = 0.0; cnt = 0",
            "    for i in range(n):",
            "        k = i * 4",
            "        if alpha_only:",
            "            diff = abs(rb[k+3] - cairo_bytes[k+3])",
            "            s_abs += diff; s_sq += diff * diff; cnt += 1",
            "        else:",
            "            for c in range(4):",
            "                diff = abs(rb[k+c] - cairo_bytes[k+c])",
            "                s_abs += diff; s_sq += diff * diff; cnt += 1",
            "    return s_abs / cnt, math.sqrt(s_sq / cnt)",
            "results = []",
            "s, cr = new_ctx(120, 120, True)",
            "cairo.cairo_move_to(cr, 60.0, 12.0)",
            "cairo.cairo_curve_to(cr, 110.0, 25.0, 110.0, 85.0, 60.0, 108.0)",
            "cairo.cairo_curve_to(cr, 10.0, 85.0, 10.0, 25.0, 60.0, 12.0)",
            "cairo.cairo_close_path(cr)",
            "cairo.cairo_set_source_rgba(cr, 25/255.0, 70/255.0, 180/255.0, 1.0)",
            "cairo.cairo_fill(cr)",
            "c1 = to_rgba_bytes(s, 120, 120)",
            "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "mae, rmse = metrics(os.path.join(d, 'c1_bezier.rgba'), c1)",
            "results.append(f'c1_bezier\\t{mae:.4f}\\t{rmse:.4f}\\t1')",
            "pts = [(60.0 + 48.0 * math.cos(-math.pi * 0.5 + ((i * 2) % 5) * (2.0 * math.pi / 5.0)),",
            "        60.0 + 48.0 * math.sin(-math.pi * 0.5 + ((i * 2) % 5) * (2.0 * math.pi / 5.0))) for i in range(5)]",
            "for name, rule in [('c2_star_nz', 0), ('c2_star_eo', 1)]:",
            "    s, cr = new_ctx(120, 120, True)",
            "    cairo.cairo_move_to(cr, pts[0][0], pts[0][1])",
            "    for px, py in pts[1:]: cairo.cairo_line_to(cr, px, py)",
            "    cairo.cairo_close_path(cr)",
            "    cairo.cairo_set_fill_rule(cr, rule)",
            "    cairo.cairo_set_source_rgba(cr, 200/255.0, 30/255.0, 50/255.0, 1.0)",
            "    cairo.cairo_fill(cr)",
            "    cb = to_rgba_bytes(s, 120, 120)",
            "    cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "    mae, rmse = metrics(os.path.join(d, name + '.rgba'), cb)",
            "    rb = open(os.path.join(d, name + '.rgba'), 'rb').read()",
            "    def filled(buf, x, y):",
            "        k = (y * 120 + x) * 4; return buf[k] > 180 and buf[k+1] < 80",
            "    parity = 1 if (filled(rb, 60, 60) == filled(cb, 60, 60) and filled(rb, 60, 22) == filled(cb, 60, 22)) else 0",
            "    results.append(f'{name}\\t{mae:.4f}\\t{rmse:.4f}\\t{parity}')",
            "s, cr = new_ctx(130, 130, True)",
            "for pts_z, cap, join, ml, col in [",
            "    ([(15,25),(45,12),(75,25)], 0, 0, 4.0, (20,20,20)),",
            "    ([(15,55),(45,42),(75,55)], 1, 1, 4.0, (10,110,50)),",
            "    ([(15,85),(45,72),(75,85)], 2, 2, 4.0, (140,40,10)),",
            "    ([(90,20),(115,35),(90,42)], 0, 0, 2.0, (60,20,150)),",
            "]:",
            "    cairo.cairo_set_dash(cr, None, 0, 0.0)",
            "    cairo.cairo_set_line_width(cr, 6.0 if ml == 2.0 else 7.0)",
            "    cairo.cairo_set_line_cap(cr, cap); cairo.cairo_set_line_join(cr, join); cairo.cairo_set_miter_limit(cr, ml)",
            "    cairo.cairo_set_source_rgba(cr, col[0]/255.0, col[1]/255.0, col[2]/255.0, 1.0)",
            "    cairo.cairo_move_to(cr, pts_z[0][0], pts_z[0][1])",
            "    for x, y in pts_z[1:]: cairo.cairo_line_to(cr, x, y)",
            "    cairo.cairo_stroke(cr)",
            "dashes = (c_double * 2)(12.0, 6.0)",
            "cairo.cairo_set_dash(cr, dashes, 2, 3.0); cairo.cairo_set_line_width(cr, 5.0)",
            "cairo.cairo_set_line_cap(cr, 0); cairo.cairo_set_line_join(cr, 1)",
            "cairo.cairo_set_source_rgba(cr, 0.0, 80/255.0, 160/255.0, 1.0)",
            "cairo.cairo_move_to(cr, 15.0, 110.0); cairo.cairo_curve_to(cr, 45.0, 92.0, 85.0, 128.0, 115.0, 108.0)",
            "cairo.cairo_stroke(cr)",
            "c3 = to_rgba_bytes(s, 130, 130)",
            "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "mae, rmse = metrics(os.path.join(d, 'c3_strokes.rgba'), c3)",
            "results.append(f'c3_strokes\\t{mae:.4f}\\t{rmse:.4f}\\t1')",
            "s, cr = new_ctx(120, 120, True)",
            "p_lin = cairo.cairo_pattern_create_linear(5.0, 30.0, 115.0, 30.0)",
            "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 0.0, 220/255.0, 30/255.0, 30/255.0, 1.0)",
            "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 0.5, 40/255.0, 190/255.0, 60/255.0, 1.0)",
            "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 1.0, 30/255.0, 60/255.0, 230/255.0, 1.0)",
            "cairo.cairo_set_source(cr, p_lin); cairo.cairo_rectangle(cr, 5.0, 5.0, 110.0, 50.0); cairo.cairo_fill(cr)",
            "cairo.cairo_pattern_destroy(p_lin)",
            "p_rad = cairo.cairo_pattern_create_radial(48.0, 84.0, 0.0, 60.0, 88.0, 42.0)",
            "cairo.cairo_pattern_add_color_stop_rgba(p_rad, 0.0, 1.0, 240/255.0, 60/255.0, 1.0)",
            "cairo.cairo_pattern_add_color_stop_rgba(p_rad, 1.0, 40/255.0, 20/255.0, 140/255.0, 1.0)",
            "cairo.cairo_set_source(cr, p_rad); cairo.cairo_rectangle(cr, 5.0, 62.0, 110.0, 53.0); cairo.cairo_fill(cr)",
            "cairo.cairo_pattern_destroy(p_rad)",
            "c4 = to_rgba_bytes(s, 120, 120)",
            "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "mae, rmse = metrics(os.path.join(d, 'c4_gradients.rgba'), c4)",
            "results.append(f'c4_gradients\\t{mae:.4f}\\t{rmse:.4f}\\t1')",
            "s, cr = new_ctx(100, 100, False)",
            "cairo.cairo_set_source_rgba(cr, 20/255.0, 80/255.0, 220/255.0, 0.8)",
            "cairo.cairo_rectangle(cr, 15.0, 15.0, 60.0, 60.0); cairo.cairo_fill(cr)",
            "cairo.cairo_set_source_rgba(cr, 230/255.0, 40/255.0, 30/255.0, 0.5)",
            "cairo.cairo_arc(cr, 58.0, 58.0, 30.0, 0.0, 2.0 * math.pi); cairo.cairo_fill(cr)",
            "c5 = to_rgba_bytes(s, 100, 100)",
            "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "mae, rmse = metrics(os.path.join(d, 'c5_alpha.rgba'), c5, alpha_only=True)",
            "results.append(f'c5_alpha\\t{mae:.4f}\\t{rmse:.4f}\\t1')",
            "s, cr = new_ctx(100, 100, True)",
            "cairo.cairo_arc(cr, 50.0, 50.0, 38.0, 0.0, 2.0 * math.pi); cairo.cairo_clip(cr)",
            "cairo.cairo_set_source_rgba(cr, 30/255.0, 140/255.0, 200/255.0, 1.0); cairo.cairo_rectangle(cr, 0.0, 0.0, 100.0, 50.0); cairo.cairo_fill(cr)",
            "cairo.cairo_set_source_rgba(cr, 220/255.0, 130/255.0, 20/255.0, 1.0); cairo.cairo_rectangle(cr, 0.0, 50.0, 100.0, 50.0); cairo.cairo_fill(cr)",
            "cairo.cairo_set_source_rgba(cr, 20/255.0, 20/255.0, 20/255.0, 1.0); cairo.cairo_set_line_width(cr, 10.0); cairo.cairo_set_line_cap(cr, 0)",
            "cairo.cairo_move_to(cr, 0.0, 0.0); cairo.cairo_line_to(cr, 100.0, 100.0); cairo.cairo_stroke(cr)",
            "c6 = to_rgba_bytes(s, 100, 100)",
            "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)",
            "mae, rmse = metrics(os.path.join(d, 'c6_clip.rgba'), c6)",
            "results.append(f'c6_clip\\t{mae:.4f}\\t{rmse:.4f}\\t1')",
            "open(os.path.join(d, 'report.txt'), 'w').write('\\n'.join(results) + '\\n')",
            ""
          ]
          val pyPath = joinPath (dir, "run_cairo.py")
          val outPath = joinPath (dir, "report.txt")
          val () = writeTextFile (pyPath, pyScript)
          val rc = OS.Process.system ("/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dir ^ " >/dev/null 2>&1")
          val lines =
            if OS.Process.isSuccess rc andalso isReadable outPath then
              List.filter (fn s => String.size (trim s) > 0) (String.fields (fn ch => ch = #"\n") (readTextFile outPath))
            else []
          val thresholds = [
            ("c1_bezier", 2.5, 16.0),
            ("c2_star_nz", 2.5, 16.0),
            ("c2_star_eo", 2.5, 16.0),
            ("c3_strokes", 4.0, 22.0),
            ("c4_gradients", 2.0, 12.0),
            ("c5_alpha", 2.0, 12.0),
            ("c6_clip", 3.0, 18.0)
          ]
          fun findRow key =
            List.foldl (fn (ln, acc) =>
              case acc of SOME _ => acc | NONE =>
                (case String.fields (fn ch => ch = #"\t") ln of
                   [k, ms, rs, ps] =>
                     if k = key then
                       (case (parseReal ms, parseReal rs, Int.fromString (trim ps)) of
                          (SOME m, SOME r, SOME p) => SOME (m, r, p)
                        | _ => NONE)
                     else NONE
                 | _ => NONE)) NONE lines
        in
          List.app (fn (k, maxMae, maxRmse) =>
            case findRow k of
              NONE => recordFail (c, "cairo/" ^ k, "libcairo.so.2 oracle produced no metric")
            | SOME (mae, rmse, parity) =>
                recordBool (c, "cairo/" ^ k, mae <= maxMae andalso rmse <= maxRmse andalso parity = 1,
                  "MAE=" ^ fmtFix 2 mae ^ "/255 (<= " ^ fmtFix 1 maxMae ^ "), RMSE="
                  ^ fmtFix 2 rmse ^ "/255 (<= " ^ fmtFix 1 maxRmse ^ "), parity=" ^ Int.toString parity))
            thresholds
        end)

  (* ---- Oracle 2: librsvg-2.so.2 (SvgDraw.rasterize & SvgDraw round-trip parity) ---- *)

  fun runLibrsvgOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "librsvg")) andalso not (wantSection (c, "svg")) then ()
    else
      let
        (* Bidirectional Draw -> SvgDraw.fromDraw -> Svg -> SvgDraw.toDraw round-trip *)
        val mathBox = FontMath.typeset (book, {
          typeface = FontBook.latinModernPair, sizePt = 14.0, style = FontMath.DisplayStyle
        }) "\\frac{x^2+1}{2}"
        val rtOrig : Draw.scene = {
          widthPt = 140.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Tagged {
              id = 101, role = "grad-card",
              child = Draw.Fill {
                contours = P.roundedRect ({minX = 8.0, minY = 8.0, maxX = 68.0, maxY = 52.0}, 6.0, 6.0),
                rule = Draw.NonZero,
                paint = Draw.LinearGradient {
                  p0 = G2.pt (8.0, 8.0), p1 = G2.pt (68.0, 52.0),
                  space = ColorPalette.InterpSrgb,
                  stops = [{offset = 0.0, color = Color.fromRgb8 (30, 100, 220)},
                           {offset = 1.0, color = Color.fromRgb8 (240, 180, 30)}]
                }
              }
            },
            Draw.Tagged {
              id = 202, role = "eo-star",
              child = Draw.FillAndStroke {
                contours = starContours (104.0, 32.0, 20.0),
                rule = Draw.EvenOdd,
                fill = Draw.RadialGradient {
                  center = G2.pt (104.0, 32.0), focal = G2.pt (98.0, 28.0), radius = 20.0,
                  space = ColorPalette.InterpSrgb,
                  stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 120)},
                           {offset = 1.0, color = Color.fromRgb8 (200, 40, 40)}]
                },
                style = {widthPt = 2.0, cap = P.CapRound, join = P.JoinRound, dash = [5.0, 3.0], dashOffset = 1.0},
                stroke = Draw.Solid (Color.fromRgb8 (20, 20, 20))
              }
            },
            Draw.Clip {
              contours = P.rect {minX = 8.0, minY = 62.0, maxX = 52.0, maxY = 108.0},
              rule = Draw.NonZero,
              child = Draw.Opacity (0.7, Draw.Fill {
                contours = P.circle (G2.pt (30.0, 85.0), 26.0),
                rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (20, 150, 80))
              })
            },
            Draw.Math {origin = G2.pt (64.0, 92.0), mathBox = mathBox, paint = Draw.Solid (Color.fromRgb8 (15, 23, 42))}
          ]
        }
        val svgFromDraw = SvgDraw.fromDraw rtOrig
        val svgValid = SvgValidate.isValid Svg.Svg2 svgFromDraw
        val reparsedSvg = Svg.parse (Svg.toString svgFromDraw)
        val rtBack = SvgDraw.toDraw book reparsedSvg
        val rtMae = imageMaeRgb (DrawRaster.rasterize (book, opts72) rtOrig, SvgDraw.rasterize (book, opts72) reparsedSvg)
        val rtHitOk =
          Draw.hitTest (rtBack, G2.pt (30.0, 28.0), 0.5) = [101]
          andalso Draw.hitTest (rtBack, G2.pt (104.0, 18.0), 0.5) = [202]
          andalso List.null (Draw.hitTest (rtBack, G2.pt (104.0, 32.0), 0.0))
        val () = recordBool (c, "svg/roundtrip-fromDraw-toDraw",
          svgValid andalso rtHitOk andalso rtMae < 6.0,
          "SvgValidate=ok, Tagged hitTest preserved, pixel MAE=" ^ fmtFix 2 rtMae ^ "/255 (< 6.0)")
      in
        if not (#oracleEnabled c) then
          recordSkip (c, "librsvg", "skipped (--no-oracle)")
        else if not (hasPyCdlls ["librsvg-2.so.2", "libcairo.so.2", "libgobject-2.0.so.0"]) then
          recordSkip (c, "librsvg", "librsvg-2.so.2 / libcairo.so.2 unavailable")
        else
          withTempDir "drawconf-rsvg" (fn dir =>
            let
              val c1 = Svg.parse (String.concat [
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
                "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
                "<rect x=\"12\" y=\"14\" width=\"50\" height=\"36\" rx=\"8\" ry=\"8\" fill=\"#2563eb\"/>",
                "<circle cx=\"86\" cy=\"36\" r=\"22\" fill=\"#dc2626\"/>",
                "<ellipse cx=\"42\" cy=\"88\" rx=\"28\" ry=\"16\" fill=\"#16a34a\"/>",
                "<polygon points=\"78,70 110,82 92,110\" fill=\"#9333ea\"/>",
                "</svg>"
              ])
              val c2 = Svg.parse (String.concat [
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
                "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
                "<path d=\"M 15 65 C 30 15 80 15 95 65 S 110 110 60 105 Z\" fill=\"#0f766e\"/>",
                "<path d=\"M 15 20 L 105 20\" fill=\"none\" stroke=\"#111827\" stroke-width=\"4\" stroke-linecap=\"round\" stroke-dasharray=\"12 6\"/>",
                "<path d=\"M 20 90 A 20 14 0 0 1 60 90 L 60 110 L 20 110 Z\" fill=\"#d97706\"/>",
                "</svg>"
              ])
              val c3 = Svg.parse (String.concat [
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
                "<defs>",
                "<linearGradient id=\"lg\" x1=\"0%\" y1=\"0%\" x2=\"100%\" y2=\"100%\">",
                "<stop offset=\"0%\" stop-color=\"#1d4ed8\"/>",
                "<stop offset=\"50%\" stop-color=\"#10b981\"/>",
                "<stop offset=\"100%\" stop-color=\"#f59e0b\"/>",
                "</linearGradient>",
                "<radialGradient id=\"rg\" cx=\"50%\" cy=\"50%\" r=\"50%\" fx=\"35%\" fy=\"35%\">",
                "<stop offset=\"0%\" stop-color=\"#fef08a\"/>",
                "<stop offset=\"100%\" stop-color=\"#991b1b\"/>",
                "</radialGradient>",
                "</defs>",
                "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
                "<rect x=\"10\" y=\"10\" width=\"100\" height=\"44\" fill=\"url(#lg)\"/>",
                "<circle cx=\"60\" cy=\"88\" r=\"26\" fill=\"url(#rg)\"/>",
                "</svg>"
              ])
              val c4 = Svg.parse (String.concat [
                "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
                "<defs>",
                "<clipPath id=\"cp\"><rect x=\"20\" y=\"20\" width=\"80\" height=\"80\"/></clipPath>",
                "<rect id=\"tile\" x=\"0\" y=\"0\" width=\"30\" height=\"30\" fill=\"#0284c7\"/>",
                "</defs>",
                "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
                "<g clip-path=\"url(#cp)\">",
                "<circle cx=\"45\" cy=\"45\" r=\"38\" fill=\"#ef4444\"/>",
                "<g transform=\"translate(45 45) rotate(25)\" opacity=\"0.65\">",
                "<use href=\"#tile\" x=\"0\" y=\"0\"/>",
                "</g></g></svg>"
              ])
              val cases = [
                ("shapes", c1, 120, 120, 4.0),
                ("paths-arcs-dash", c2, 120, 120, 5.0),
                ("gradients", c3, 120, 120, 6.0),
                ("clip-use-opacity", c4, 120, 120, 8.0),
                ("fromDraw-roundtrip-math", reparsedSvg, 140, 120, 8.0)
              ]
              val manifestLines =
                List.map (fn (name, doc, w, h, _) =>
                  let
                    val svgP = joinPath (dir, name ^ ".svg")
                    val rgbaP = joinPath (dir, name ^ ".rgba")
                    val img = SvgDraw.rasterize (book, opts72) doc
                  in
                    writeTextFile (svgP, Svg.toString doc);
                    writeBytesFile (rgbaP, Image.toCompactBytes img);
                    String.concatWith "\t" [name, svgP, rgbaP, Int.toString w, Int.toString h]
                  end) cases
              val pyCode = String.concatWith "\n" [
                "import ctypes, sys",
                "class RsvgRectangle(ctypes.Structure):",
                "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double), ('width', ctypes.c_double), ('height', ctypes.c_double)]",
                "rsvg = ctypes.CDLL('librsvg-2.so.2')",
                "cairo = ctypes.CDLL('libcairo.so.2')",
                "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
                "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
                "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
                "rsvg.rsvg_handle_set_dpi.argtypes = [ctypes.c_void_p, ctypes.c_double]",
                "rsvg.rsvg_handle_render_document.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(RsvgRectangle), ctypes.POINTER(ctypes.c_void_p)]",
                "rsvg.rsvg_handle_render_document.restype = ctypes.c_int",
                "cairo.cairo_image_surface_create.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]",
                "cairo.cairo_image_surface_create.restype = ctypes.c_void_p",
                "cairo.cairo_create.argtypes = [ctypes.c_void_p]; cairo.cairo_create.restype = ctypes.c_void_p",
                "cairo.cairo_surface_flush.argtypes = [ctypes.c_void_p]",
                "cairo.cairo_image_surface_get_data.argtypes = [ctypes.c_void_p]; cairo.cairo_image_surface_get_data.restype = ctypes.c_void_p",
                "cairo.cairo_image_surface_get_stride.argtypes = [ctypes.c_void_p]; cairo.cairo_image_surface_get_stride.restype = ctypes.c_int",
                "cairo.cairo_destroy.argtypes = [ctypes.c_void_p]; cairo.cairo_surface_destroy.argtypes = [ctypes.c_void_p]",
                "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
                "def render_svg(path, w, h):",
                "  data = open(path, 'rb').read()",
                "  err = ctypes.c_void_p()",
                "  hnd = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
                "  if not hnd: return None",
                "  rsvg.rsvg_handle_set_dpi(hnd, 96.0)",
                "  surf = cairo.cairo_image_surface_create(0, w, h)",
                "  cr = cairo.cairo_create(surf)",
                "  vp = RsvgRectangle(0.0, 0.0, float(w), float(h))",
                "  ok = rsvg.rsvg_handle_render_document(hnd, cr, ctypes.byref(vp), ctypes.byref(err))",
                "  cairo.cairo_surface_flush(surf)",
                "  ptr = cairo.cairo_image_surface_get_data(surf)",
                "  stride = cairo.cairo_image_surface_get_stride(surf)",
                "  buf = ctypes.string_at(ptr, stride * h) if ok else None",
                "  cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(surf); gobj.g_object_unref(hnd)",
                "  return buf, stride",
                "out = []",
                "for raw in open(sys.argv[1], 'r', encoding='utf-8'):",
                "  line = raw.strip()",
                "  if not line: continue",
                "  name, svg_p, rgba_p, ws, hs = line.split('\\t')",
                "  w, h = int(ws), int(hs)",
                "  res = render_svg(svg_p, w, h)",
                "  if res is None or res[0] is None:",
                "    out.append(name + '\\tERR\\t999.0'); continue",
                "  cbuf, stride = res",
                "  rbuf = open(rgba_p, 'rb').read()",
                "  total = 0.0",
                "  for y in range(h):",
                "    rc = y * stride; rr_off = y * w * 4",
                "    for x in range(w):",
                "      ic = rc + x * 4; ir = rr_off + x * 4",
                "      cb, cg, cr_v, ca = cbuf[ic], cbuf[ic+1], cbuf[ic+2], cbuf[ic+3]",
                "      if 0 < ca < 255:",
                "        cr_v = min(255, int(round(cr_v * 255.0 / ca)))",
                "        cg = min(255, int(round(cg * 255.0 / ca)))",
                "        cb = min(255, int(round(cb * 255.0 / ca)))",
                "      total += abs(rbuf[ir] - cr_v) + abs(rbuf[ir+1] - cg) + abs(rbuf[ir+2] - cb) + abs(rbuf[ir+3] - ca)",
                "  mae = total / (w * h * 4.0)",
                "  out.append(f'{name}\\tOK\\t{mae:.4f}')",
                "open(sys.argv[2], 'w', encoding='utf-8').write('\\n'.join(out) + '\\n')",
                ""
              ]
              val pyPath = joinPath (dir, "diff_rsvg.py")
              val manPath = joinPath (dir, "manifest.tsv")
              val outPath = joinPath (dir, "results.tsv")
              val () = writeTextFile (pyPath, pyCode)
              val () = writeTextFile (manPath, String.concatWith "\n" manifestLines ^ "\n")
              val rc = OS.Process.system (
                "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote manPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1")
              val resLines =
                if OS.Process.isSuccess rc andalso isReadable outPath then
                  List.filter (fn s => String.size (trim s) > 0) (String.fields (fn ch => ch = #"\n") (readTextFile outPath))
                else []
            in
              if List.length resLines <> List.length cases then
                recordFail (c, "librsvg", "librsvg-2 differential helper failed")
              else
                ListPair.app (fn ((name, _, _, _, maxMae), line) =>
                  case String.fields (fn ch => ch = #"\t") line of
                    [rn, "OK", maeStr] =>
                      (case parseReal maeStr of
                         SOME mae =>
                           recordBool (c, "librsvg/" ^ name, rn = name andalso mae < maxMae,
                             "MAE=" ^ fmtFix 2 mae ^ "/255 (< " ^ fmtFix 1 maxMae ^ ")")
                       | NONE => recordFail (c, "librsvg/" ^ name, "unparseable MAE: " ^ line))
                  | _ => recordFail (c, "librsvg/" ^ name, "unexpected result: " ^ line))
                  (cases, resLines)
            end)
      end

  (* ---- Oracle 3: MuPDF (mutool) + Ghostscript 10.02 + pdftotext + PdfValidate ---- *)

  fun runPdfOracle (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "pdf")) andalso not (wantSection (c, "mupdf")) andalso not (wantSection (c, "gs")) then ()
    else
      let
        val rgbaImg = Image.fromBytes {
          width = 8, height = 8, layout = Image.Rgba8,
          colorSpace = Image.SRgb, alpha = Image.Unassociated,
          bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
            let val p = i div 4; val x = p mod 8; val y = p div 8; val ch = i mod 4
                val odd = ((x div 2) + (y div 2)) mod 2 = 0
            in
              case ch of
                0 => if odd then 0w230 else 0w30
              | 1 => if odd then 0w70 else 0w180
              | 2 => if odd then 0w40 else 0w230
              | _ => if x < 4 then 0w255 else 0w160
            end)
        }
        val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "Rune PDF 2.0")
        val para = FontLayout.layoutMixedMath {
          book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
          maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
          wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
        } "Value $x^2 + 1$"
        val mathBox = FontMath.typeset (book, {
          typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.DisplayStyle
        }) "\\frac{a+b}{2}"
        val richScene : Draw.scene = {
          widthPt = 200.0, heightPt = 160.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Fill {
              contours = P.roundedRect ({minX = 6.0, minY = 6.0, maxX = 194.0, maxY = 154.0}, 8.0, 8.0),
              rule = Draw.NonZero,
              paint = Draw.LinearGradient {
                p0 = G2.pt (6.0, 6.0), p1 = G2.pt (194.0, 154.0),
                space = ColorPalette.InterpOklab,
                stops = [{offset = 0.0, color = Color.fromRgb8 (242, 246, 255)},
                         {offset = 1.0, color = Color.fromRgb8 (225, 238, 250)}]
              }
            },
            Draw.Fill {
              contours = starContours (112.0, 36.0, 24.0),
              rule = Draw.EvenOdd,
              paint = Draw.RadialGradient {
                center = G2.pt (112.0, 36.0), focal = G2.pt (106.0, 32.0), radius = 24.0,
                space = ColorPalette.InterpSrgb,
                stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 100)},
                         {offset = 1.0, color = Color.fromRgb8 (190, 30, 40)}]
              }
            },
            Draw.Clip {
              contours = P.rect {minX = 148.0, minY = 14.0, maxX = 186.0, maxY = 58.0},
              rule = Draw.NonZero,
              child = Draw.Group [
                Draw.Opacity (0.55, Draw.Fill {
                  contours = P.circle (G2.pt (162.0, 32.0), 18.0),
                  rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (220, 40, 40))
                }),
                Draw.Blend (Draw.Multiply, Draw.Fill {
                  contours = P.circle (G2.pt (174.0, 42.0), 18.0),
                  rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (40, 120, 220))
                })
              ]
            },
            Draw.Raster {image = rgbaImg, dest = {minX = 14.0, minY = 72.0, maxX = 54.0, maxY = 112.0}, bilinear = false},
            Draw.GlyphRun {origin = G2.pt (66.0, 96.0), glyphs = glyphs, paint = Draw.Solid Color.black},
            Draw.Paragraph {origin = G2.pt (66.0, 104.0), paragraph = para, paint = Draw.Solid (Color.fromRgb8 (15, 35, 110))},
            Draw.Math {origin = G2.pt (66.0, 144.0), mathBox = mathBox, paint = Draw.Solid Color.black}
          ]
        }
        val opts20 : PdfDraw.options = {
          version = Pdf.Pdf2_0, title = SOME "DrawConf PDF 2.0", author = SOME "Rune", embedOutlineFallback = false
        }
        val optsOut : PdfDraw.options = {
          version = Pdf.Pdf2_0, title = SOME "DrawConf Outlines", author = NONE, embedOutlineFallback = true
        }
        val doc20 = PdfDraw.fromDraw (book, opts20) richScene
        val diags20 = PdfValidate.validate PdfValidate.ProfilePdf2_0 doc20
        val bytes20a = PdfDraw.fromDrawBytes (book, opts20) richScene
        val bytes20b = PdfDraw.fromDrawBytes (book, opts20) richScene
        val hdr20 = Byte.unpackStringVec (Word8VectorSlice.slice (bytes20a, 0, SOME 8))
        val docOut = PdfDraw.fromDraw (book, optsOut) richScene
        val diagsOut = PdfValidate.validate PdfValidate.ProfilePdf2_0 docOut
        val valOk =
          List.null diags20 andalso List.null diagsOut
          andalso hdr20 = "%PDF-2.0" andalso bytes20a = bytes20b
        val () = recordBool (c, "pdf/validate-pdf20", valOk,
          "%PDF-2.0 deterministic (" ^ Int.toString (Word8Vector.length bytes20a)
          ^ " bytes), PdfValidate=0 errors/warnings (embedded & outline)")
      in
        if not (#oracleEnabled c) then
          recordSkip (c, "pdf/mupdf-gs", "skipped (--no-oracle)")
        else if not (isExec "/usr/bin/mutool" andalso isExec "/usr/bin/gs" andalso isExec "/usr/bin/pdftotext") then
          recordSkip (c, "pdf/mupdf-gs", "mutool / gs / pdftotext unavailable")
        else
          withTempDir "drawconf-pdf" (fn dir =>
            let
              val p20 = joinPath (dir, "rich_20.pdf")
              val pOut = joinPath (dir, "rich_out.pdf")
              val () = writeBytesFile (p20, bytes20a)
              val () = writeBytesFile (pOut, PdfDraw.fromDrawBytes (book, optsOut) richScene)

              val (mi1, miOut1) = runCmdCapture ("/usr/bin/mutool info " ^ shQuote p20, joinPath (dir, "mi1.txt"))
              val (mc1, _) = runCmdCapture ("/usr/bin/mutool clean -gggg " ^ shQuote p20 ^ " " ^ shQuote (joinPath (dir, "c1.pdf")), joinPath (dir, "mc1.txt"))
              val (gs1, gsOut1) = runCmdCapture ("/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ shQuote p20, joinPath (dir, "gs1.txt"))
              val (gs2, gsOut2) = runCmdCapture ("/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ shQuote pOut, joinPath (dir, "gs2.txt"))
              val (ptOk, ptOut) = runCmdCapture ("/usr/bin/pdftotext " ^ shQuote p20 ^ " -", joinPath (dir, "pt.txt"))
              val parseCleanOk =
                mi1 andalso not (String.isSubstring "error:" miOut1)
                andalso mc1
                andalso gs1 andalso not (String.isSubstring "Error:" gsOut1) andalso not (String.isSubstring "Warning:" gsOut1)
                andalso gs2 andalso not (String.isSubstring "Error:" gsOut2) andalso not (String.isSubstring "Warning:" gsOut2)
                andalso ptOk andalso String.isSubstring "Rune PDF 2.0" ptOut
              val () = recordBool (c, "pdf/mupdf-gs-pdftotext", parseCleanOk,
                "mutool info/clean, Ghostscript 0 errors/warnings, pdftotext extracted 'Rune PDF 2.0'")

              val s1 : Draw.scene = {
                widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
                root = Draw.Group [
                  Draw.Fill {contours = P.roundedRect ({minX = 10.0, minY = 10.0, maxX = 62.0, maxY = 50.0}, 8.0, 8.0),
                             rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (35, 95, 210))},
                  Draw.Fill {contours = starContours (90.0, 36.0, 22.0),
                             rule = Draw.EvenOdd, paint = Draw.Solid (Color.fromRgb8 (200, 35, 50))},
                  Draw.Stroke {contours = P.polyline (Vector.fromList [G2.pt (12.0, 78.0), G2.pt (58.0, 108.0), G2.pt (108.0, 78.0)]),
                               style = {widthPt = 5.0, cap = P.CapRound, join = P.JoinRound, dash = [12.0, 6.0], dashOffset = 0.0},
                               paint = Draw.Solid (Color.fromRgb8 (15, 130, 65))}
                ]
              }
              val s2 : Draw.scene = {
                widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
                root = Draw.Group [
                  Draw.Fill {
                    contours = P.rect {minX = 10.0, minY = 10.0, maxX = 110.0, maxY = 52.0},
                    rule = Draw.NonZero,
                    paint = Draw.LinearGradient {
                      p0 = G2.pt (10.0, 31.0), p1 = G2.pt (110.0, 31.0),
                      space = ColorPalette.InterpOklab,
                      stops = [{offset = 0.0, color = Color.fromRgb8 (20, 70, 230)},
                               {offset = 1.0, color = Color.fromRgb8 (245, 210, 20)}]
                    }
                  },
                  Draw.Fill {
                    contours = P.circle (G2.pt (60.0, 88.0), 26.0),
                    rule = Draw.NonZero,
                    paint = Draw.RadialGradient {
                      center = G2.pt (60.0, 88.0), focal = G2.pt (52.0, 82.0), radius = 26.0,
                      space = ColorPalette.InterpSrgb,
                      stops = [{offset = 0.0, color = Color.fromRgb8 (255, 245, 130)},
                               {offset = 1.0, color = Color.fromRgb8 (160, 25, 35)}]
                    }
                  }
                ]
              }
              val s3 : Draw.scene = {
                widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
                root = Draw.Group [
                  Draw.Clip {
                    contours = P.rect {minX = 12.0, minY = 12.0, maxX = 64.0, maxY = 64.0},
                    rule = Draw.NonZero,
                    child = Draw.Fill {contours = P.circle (G2.pt (38.0, 38.0), 34.0),
                                       rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (20, 140, 210))}
                  },
                  Draw.Opacity (0.5, Draw.Fill {
                    contours = P.rect {minX = 72.0, minY = 16.0, maxX = 108.0, maxY = 56.0},
                    rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (200, 30, 30))
                  }),
                  Draw.Raster {image = rgbaImg, dest = {minX = 20.0, minY = 76.0, maxX = 100.0, maxY = 108.0}, bilinear = false}
                ]
              }
              val s4 : Draw.scene = {
                widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
                root = Draw.Group [
                  Draw.GlyphRun {
                    origin = G2.pt (14.0, 40.0),
                    glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 16.0, "ABC 123"),
                    paint = Draw.Solid Color.black
                  },
                  Draw.Math {
                    origin = G2.pt (18.0, 90.0),
                    mathBox = FontMath.typeset (book, {
                      typeface = FontBook.latinModernPair, sizePt = 16.0, style = FontMath.DisplayStyle
                    }) "\\frac{x^2+1}{2}",
                    paint = Draw.Solid (Color.fromRgb8 (15, 25, 70))
                  }
                ]
              }

              fun checkPixelParity (label : string, sc : Draw.scene, maxMae : real) : unit =
                let
                  val pPath = joinPath (dir, label ^ ".pdf")
                  val ppmPath = joinPath (dir, label ^ ".ppm")
                  val () = writeBytesFile (pPath, PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc)
                  val (okDraw, drawLog) = runCmdCapture (
                    "/usr/bin/mutool draw -q -r 72 -F ppm -o " ^ shQuote ppmPath ^ " " ^ shQuote pPath,
                    joinPath (dir, "md_" ^ label ^ ".log"))
                  val refImg = DrawRaster.rasterize (book, opts72) sc
                in
                  if not okDraw then
                    recordFail (c, "pdf/mae-" ^ label, "mutool draw failed: " ^ trim drawLog)
                  else
                    case maeImageVsPpm (refImg, readBytesFile ppmPath) of
                      NONE => recordFail (c, "pdf/mae-" ^ label, "PPM parse/size mismatch")
                    | SOME mae =>
                        recordBool (c, "pdf/mae-" ^ label, mae < maxMae,
                          "MuPDF vs DrawRaster MAE=" ^ fmtFix 2 mae ^ "/255 (< " ^ fmtFix 1 maxMae ^ ")")
                end

              val () = checkPixelParity ("vectors-stars-dash", s1, 5.0)
              val () = checkPixelParity ("gradients-oklab-radial", s2, 6.0)
              val () = checkPixelParity ("clip-opacity-raster", s3, 12.0)
              val () = checkPixelParity ("text-math-embedded", s4, 8.0)
            in () end)
      end

  (* ---- Section 4: 3D Draw3d (BspExactVector vs rasterizeZBuffer parity + SVG/PDF export) ---- *)

  fun dominantChannel (img : Image.t, x : int, y : int) : string =
    let
      val (r, g, b, _) = Image.getRgba8 (img, x, y)
      val ri = Word8.toInt r; val gi = Word8.toInt g; val bi = Word8.toInt b
    in
      if ri > gi + 60 andalso ri > bi + 60 then "R"
      else if gi > ri + 60 andalso gi > bi + 60 then "G"
      else if bi > ri + 60 andalso bi > gi + 60 then "B"
      else "OTHER"
    end

  fun runDraw3dChecks (c : ctx, book : FontBook.t) : unit =
    if not (wantSection (c, "draw3d")) andalso not (wantSection (c, "3d")) then ()
    else
      let
        (* 1. Cyclic 3-triangle Penrose/Escher overlap *)
        val orthoCam : G3.camera = {
          eye = G3.pt3 (0.0, 0.0, 5.0), target = G3.origin3, up = G3.unitY,
          projection = G3.Orthographic {left = ~1.5, right = 1.5, bottom = ~1.5, top = 1.5, near = 0.5, far = 20.0}
        }
        val scCyc : Draw3d.scene3d = {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          camera = orthoCam, lightDir = G3.unitZ, ambient = 1.0,
          root = Draw3d.Group3d [
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~1.0, 0.9, 0.6), G3.pt3 (0.2, 0.7, 0.4), G3.pt3 (~0.1, ~1.0, ~0.6)],
              fill = Color.fromRgb8 (240, 30, 30), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            },
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (1.1, 0.2, 0.6), G3.pt3 (0.4, ~0.6, 0.4), G3.pt3 (~0.9, 0.8, ~0.6)],
              fill = Color.fromRgb8 (30, 210, 40), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            },
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~0.3, ~1.0, 0.6), G3.pt3 (~0.7, ~0.4, 0.4), G3.pt3 (1.0, 0.0, ~0.6)],
              fill = Color.fromRgb8 (30, 70, 240), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            }
          ]
        }
        val bspCycScene = Draw3d.projectTo2d Draw3d.defaultHsr scCyc
        val bspCycImg = DrawRaster.rasterize (book, opts72) bspCycScene
        val zbufCycImg = Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 2}) scCyc
        val vp = G3.viewProjMatrix orthoCam
        val vport : G2.box = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 120.0}
        fun pxOf (x, y) =
          case G3.projectPoint (vp, vport) (G3.pt3 (x, y, 0.0)) of
            SOME (q, _) => (Real.round (#x q), Real.round (#y q))
          | NONE => (60, 60)
        val (rgX, rgY) = pxOf (~0.40, 0.55)
        val (gbX, gbY) = pxOf (0.55, ~0.10)
        val (brX, brY) = pxOf (~0.15, ~0.55)
        val cycMae = imageMaeRgb (bspCycImg, zbufCycImg)
        val cycOk =
          dominantChannel (bspCycImg, rgX, rgY) = "R"
          andalso dominantChannel (bspCycImg, gbX, gbY) = "G"
          andalso dominantChannel (bspCycImg, brX, brY) = "B"
          andalso dominantChannel (zbufCycImg, rgX, rgY) = "R"
          andalso dominantChannel (zbufCycImg, gbX, gbY) = "G"
          andalso dominantChannel (zbufCycImg, brX, brY) = "B"
          andalso cycMae < 10.0
        val () = recordBool (c, "draw3d/cyclic-overlap-bsp-vs-zbuf", cycOk,
          "R>G, G>B, B>R identical in BspExactVector & rasterizeZBuffer (MAE=" ^ fmtFix 2 cycMae ^ "/255)")

        (* 2. Penetrating X-quads + piercing 3D line *)
        val perspCam : G3.camera = {
          eye = G3.pt3 (0.0, 0.0, 5.0), target = G3.origin3, up = G3.unitY,
          projection = G3.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}
        }
        val scPen : Draw3d.scene3d = {
          widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
          camera = perspCam, lightDir = G3.unitZ, ambient = 1.0,
          root = Draw3d.Group3d [
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~1.0, ~0.8, 0.8), G3.pt3 (1.0, ~0.8, ~0.8),
                                          G3.pt3 (1.0, 0.8, ~0.8), G3.pt3 (~1.0, 0.8, 0.8)],
              fill = Color.fromRgb8 (230, 40, 40), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            },
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~1.0, ~0.8, ~0.8), G3.pt3 (1.0, ~0.8, 0.8),
                                          G3.pt3 (1.0, 0.8, 0.8), G3.pt3 (~1.0, 0.8, ~0.8)],
              fill = Color.fromRgb8 (30, 80, 235), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            }
          ]
        }
        val bspPenScene = Draw3d.projectTo2d Draw3d.defaultHsr scPen
        val bspPenImg = DrawRaster.rasterize (book, opts72) bspPenScene
        val zbufPenImg = Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 2}) scPen
        val penMae = imageMaeRgb (bspPenImg, zbufPenImg)
        val scPierce : Draw3d.scene3d = {
          widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
          camera = perspCam, lightDir = G3.unitZ, ambient = 1.0,
          root = Draw3d.Group3d [
            Draw3d.Polygon3d {
              vertices = Vector.fromList [G3.pt3 (~1.0, ~1.0, 0.0), G3.pt3 (1.0, ~1.0, 0.0),
                                          G3.pt3 (1.0, 1.0, 0.0), G3.pt3 (~1.0, 1.0, 0.0)],
              fill = Color.fromRgb8 (230, 40, 40), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
            },
            Draw3d.Polyline3d {
              points = Vector.fromList [G3.pt3 (~0.6, 0.0, 1.0), G3.pt3 (0.6, 0.0, ~1.0)],
              color = Color.fromRgb8 (20, 220, 40), widthPt = 8.0, dash = []
            }
          ]
        }
        val pBspImg = DrawRaster.rasterize (book, opts72) (Draw3d.projectTo2d Draw3d.defaultHsr scPierce)
        val penOk =
          dominantChannel (bspPenImg, 35, 50) = "R" andalso dominantChannel (bspPenImg, 65, 50) = "B"
          andalso dominantChannel (zbufPenImg, 35, 50) = "R" andalso dominantChannel (zbufPenImg, 65, 50) = "B"
          andalso dominantChannel (pBspImg, 35, 50) = "G" andalso dominantChannel (pBspImg, 65, 50) = "R"
          andalso penMae < 10.0
        val () = recordBool (c, "draw3d/penetrating-quads-and-pierce", penOk,
          "penetrating X-quads (MAE=" ^ fmtFix 2 penMae ^ "/255) & piercing 3D line split cleanly")

        (* 3. Near-plane frustum clipping + BSP SVG/PDF export validation *)
        val nearCam : G3.camera = {
          eye = G3.pt3 (0.0, 0.0, 4.0), target = G3.origin3, up = G3.unitY,
          projection = G3.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 20.0}
        }
        val dClip = Draw3d.projectTo2d Draw3d.defaultHsr {
          widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
          camera = nearCam, lightDir = G3.unitZ, ambient = 0.3,
          root = Draw3d.Polygon3d {
            vertices = Vector.fromList [G3.pt3 (0.0, 0.0, 6.0), G3.pt3 (~1.0, ~1.0, 0.0), G3.pt3 (1.0, ~1.0, 0.0)],
            fill = Color.fromRgb8 (40, 120, 220), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
          }
        }
        val clipOk =
          case Draw.bounds (#root dClip) of
            G2.Box b => #minX b >= ~0.5 andalso #maxX b <= 100.5 andalso #minY b >= ~0.5 andalso #maxY b <= 100.5
          | G2.EmptyBox => false
        val svg3dOk = SvgValidate.isValid Svg.Svg2 (SvgDraw.fromDraw bspCycScene)
        val pdf3dOk = PdfValidate.isValid PdfValidate.ProfilePdf2_0 (PdfDraw.fromDraw (book, PdfDraw.defaultOptions) bspCycScene)
        val () = recordBool (c, "draw3d/frustum-clip-and-vector-export", clipOk andalso svg3dOk andalso pdf3dOk,
          "near-plane wc<=0 clip bounded in [0,100]^2; BSP 3D->SVG & 3D->PDF 2.0 valid")
      in () end

  fun run (args : string list) : unit =
    let
      val oracleRef = ref true
      val verboseRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val helpRef = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external drawconf [--oracle-check|--no-oracle] [--filter SUBSTR] [-v|--verbose]\n"
      else
        let
          val c : ctx = {
            oracleEnabled = !oracleRef,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref []
          }
          val book = FontBook.default ()
          val () = runCoreAndSecurity (c, book)
          val () = runCairoOracle (c, book)
          val () = runLibrsvgOracle (c, book)
          val () = runPdfOracle (c, book)
          val () = runDraw3dChecks (c, book)

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val status = if failN = 0 then "PASS" else "FAIL"
        in
          print ("SUMMARY drawconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " drawconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if failN = 0 then () else Posix.Process.exit 0w1
        end
    end
end
