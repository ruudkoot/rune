(* Standalone Rune-only example: FontRaster bounded LRU glyph cache
   (createCache, rasterizeGlyph, cacheStats, eviction), HintNone vs
   HintAutoGrid stem/blue-zone snapping, analytical signed-trapezoid coverage
   conservation under subpixel shift, GrayscaleAA vs 5-tap Harmony FIR
   SubpixelLcdRgb vs Sdf {spreadPx} masks, and multi-size glyph atlas packing
   into Image.t -> verified PNG (Png.encode). *)
structure FontGlyphAtlasHintingExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("glyph_atlas_hinting failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasBytesPrefix (v : Word8Vector.vector, prefix : int list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, p :: pr) =
            i < Word8Vector.length v
            andalso Word8.toInt (Word8Vector.sub (v, i)) = p
            andalso lp (i + 1, pr)
    in
      lp (0, prefix)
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

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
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

  fun loadSpecimenFont () : OpenType.font * string =
    let
      val book0 = FontBook.default ()
      val book =
        case readAllBytes "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf" of
          SOME bytes =>
            (FontBook.addFontBytes (book0, bytes)
             handle OpenType.OpenTypeError _ => book0)
        | NONE => book0
      val f = FontBook.resolve (book, #prose FontBook.latinModernPair)
      val label = Option.getOpt (OpenType.postScriptName f, "RuneSans-Embedded")
    in
      (f, label)
    end

  fun grayCoverageSum (bm : FontRaster.glyph_bitmap) : real =
    let
      val d = #data bm
      val w = #width bm
      val h = #height bm
      val st = #stride bm
      fun row (y, acc) =
        if y >= h then acc
        else
          let
            fun col (x, c) =
              if x >= w then c
              else
                let val v = Word8.toInt (Word8Vector.sub (d, y * st + x))
                in col (x + 1, c + Real.fromInt v / 255.0) end
          in row (y + 1, col (0, acc)) end
    in
      row (0, 0.0)
    end

  fun lcdCoverageSum (bm : FontRaster.glyph_bitmap) : real =
    let
      val d = #data bm
      val w = #width bm
      val h = #height bm
      val st = #stride bm
      fun row (y, acc) =
        if y >= h then acc
        else
          let
            fun col (x, c) =
              if x >= w then c
              else
                let
                  val off = y * st + x * 3
                  val r = Word8.toInt (Word8Vector.sub (d, off))
                  val g = Word8.toInt (Word8Vector.sub (d, off + 1))
                  val b = Word8.toInt (Word8Vector.sub (d, off + 2))
                in
                  col (x + 1, c + Real.fromInt (r + g + b) / (3.0 * 255.0))
                end
          in row (y + 1, col (0, acc)) end
    in
      row (0, 0.0)
    end

  fun sdfMinMax (bm : FontRaster.glyph_bitmap) : int * int =
    let
      val d = #data bm
      val n = Word8Vector.length d
      fun lp (i, lo, hi) =
        if i >= n then (lo, hi)
        else
          let val v = Word8.toInt (Word8Vector.sub (d, i))
          in lp (i + 1, Int.min (lo, v), Int.max (hi, v)) end
    in
      lp (0, 255, 0)
    end

  fun topRowPeak (bm : FontRaster.glyph_bitmap) : int =
    let
      val d = #data bm
      val w = #width bm
      fun lp (x, mx) =
        if x >= w then mx
        else lp (x + 1, Int.max (mx, Word8.toInt (Word8Vector.sub (d, x))))
    in
      if #height bm <= 0 then 0 else lp (0, 0)
    end

  fun clampByte (v : int) : Word8.word =
    Word8.fromInt (if v < 0 then 0 else if v > 255 then 255 else v)

  fun blitGray (buf : Image.Buffer.buffer, dstX : int, dstY : int,
                bm : FontRaster.glyph_bitmap, ink : int * int * int) : unit =
    let
      val (ir, ig, ib) = ink
      val bw = Image.Buffer.width buf
      val bh = Image.Buffer.height buf
      val w = #width bm
      val h = #height bm
      val st = #stride bm
      val d = #data bm
      fun row y =
        if y >= h then ()
        else
          let
            val py = dstY + y
            fun col x =
              if x >= w then ()
              else
                let
                  val px = dstX + x
                  val () =
                    if px >= 0 andalso px < bw andalso py >= 0 andalso py < bh then
                      let
                        val a = Word8.toInt (Word8Vector.sub (d, y * st + x))
                        val inv = 255 - a
                        val r = (255 * inv + ir * a) div 255
                        val g = (255 * inv + ig * a) div 255
                        val b = (255 * inv + ib * a) div 255
                      in
                        Image.Buffer.setRgba8 (buf, px, py, (clampByte r, clampByte g, clampByte b, 0w255))
                      end
                    else ()
                in col (x + 1) end
          in col 0; row (y + 1) end
    in
      row 0
    end

  fun blitLcd (buf : Image.Buffer.buffer, dstX : int, dstY : int,
               bm : FontRaster.glyph_bitmap) : unit =
    let
      val bw = Image.Buffer.width buf
      val bh = Image.Buffer.height buf
      val w = #width bm
      val h = #height bm
      val st = #stride bm
      val d = #data bm
      fun row y =
        if y >= h then ()
        else
          let
            val py = dstY + y
            fun col x =
              if x >= w then ()
              else
                let
                  val px = dstX + x
                  val () =
                    if px >= 0 andalso px < bw andalso py >= 0 andalso py < bh then
                      let
                        val off = y * st + x * 3
                        val cr = Word8.toInt (Word8Vector.sub (d, off))
                        val cg = Word8.toInt (Word8Vector.sub (d, off + 1))
                        val cb = Word8.toInt (Word8Vector.sub (d, off + 2))
                      in
                        Image.Buffer.setRgba8 (buf, px, py,
                          (clampByte (255 - cr), clampByte (255 - cg), clampByte (255 - cb), 0w255))
                      end
                    else ()
                in col (x + 1) end
          in col 0; row (y + 1) end
    in
      row 0
    end

  fun blitSdf (buf : Image.Buffer.buffer, dstX : int, dstY : int,
               bm : FontRaster.glyph_bitmap) : unit =
    let
      val bw = Image.Buffer.width buf
      val bh = Image.Buffer.height buf
      val w = #width bm
      val h = #height bm
      val st = #stride bm
      val d = #data bm
      fun row y =
        if y >= h then ()
        else
          let
            val py = dstY + y
            fun col x =
              if x >= w then ()
              else
                let
                  val px = dstX + x
                  val () =
                    if px >= 0 andalso px < bw andalso py >= 0 andalso py < bh then
                      let
                        val v = Word8.toInt (Word8Vector.sub (d, y * st + x))
                        (* Interior (>= 128) warm amber, exterior (< 128) cool slate. *)
                        val (r, g, b) =
                          if v >= 128 then (v, 160 + (v - 128) div 2, 70)
                          else (40, 80 + v div 2, 130 + v)
                      in
                        Image.Buffer.setRgba8 (buf, px, py, (clampByte r, clampByte g, clampByte b, 0w255))
                      end
                    else ()
                in col (x + 1) end
          in col 0; row (y + 1) end
    in
      row 0
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (font, fontLabel) = loadSpecimenFont ()
      val chars = [#"A", #"g", #"H", #"m", #"O", #"8"]
      val gids =
        List.map (fn ch =>
          case OpenType.glyphId (font, Char.ord ch) of
            SOME g => g
          | NONE => raise Fail ("missing ASCII glyph " ^ String.str ch)) chars
      val sizes = [10.0, 14.0, 18.0, 24.0, 32.0, 42.0]

      (* 1. Bounded LRU glyph cache: cold pass, warm hit pass, and eviction check. *)
      val maxEntries = 128
      val maxBytes = 262144
      val cache = FontRaster.createCache {maxEntries = maxEntries, maxBytes = maxBytes}

      fun rasterAll (hintMode : FontRaster.hint_mode) : (FontRaster.glyph_bitmap list) list =
        List.map (fn sz =>
          List.map (fn g =>
            FontRaster.rasterizeGlyph cache {
              font = font, glyphId = g, sizePx = sz,
              subpixelX = 0.0, subpixelY = 0.0,
              hint = hintMode, kind = FontRaster.GrayscaleAA
            }) gids) sizes

      val rowsUnhinted = rasterAll FontRaster.HintNone
      val statsCold = FontRaster.cacheStats cache
      val () = need (#misses statsCold = List.length sizes * List.length gids
                     andalso #hits statsCold = 0
                     andalso #entries statsCold <= maxEntries
                     andalso #bytes statsCold <= maxBytes,
                     "cold LRU cache stats unexpected")

      (* Warm pass over the exact same (HintNone, sizes, gids) keys must achieve 100% hits. *)
      val _ = rasterAll FontRaster.HintNone
      val statsWarm = FontRaster.cacheStats cache
      val () = need (#hits statsWarm = List.length sizes * List.length gids
                     andalso #misses statsWarm = #misses statsCold,
                     "warm LRU cache pass did not hit every entry")

      (* Second mode pass: HintAutoGrid across all sizes and glyphs. *)
      val rowsHinted = rasterAll FontRaster.HintAutoGrid
      val statsAfterHint = FontRaster.cacheStats cache
      val () = need (#entries statsAfterHint <= maxEntries andalso #bytes statsAfterHint <= maxBytes,
                     "LRU cache exceeded configured limits")

      (* Small-capacity LRU eviction test. *)
      val tinyCache = FontRaster.createCache {maxEntries = 4, maxBytes = 4096}
      val () =
        List.app (fn sz =>
          ignore (FontRaster.rasterizeGlyph tinyCache {
            font = font, glyphId = List.hd gids, sizePx = sz,
            subpixelX = 0.0, subpixelY = 0.0,
            hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
          })) [10.0, 12.0, 14.0, 16.0, 18.0, 20.0, 22.0, 24.0]
      val tinyStats = FontRaster.cacheStats tinyCache
      val () = need (#entries tinyStats <= 4 andalso #bytes tinyStats <= 4096 andalso #misses tinyStats = 8,
                     "tiny LRU cache failed bounded eviction")

      (* 2. HintNone vs HintAutoGrid comparison at fractional 13.5 px on 'H'. *)
      val gidH = List.nth (gids, 2)
      val bmHNone = FontRaster.rasterizeGlyph cache {
        font = font, glyphId = gidH, sizePx = 13.5,
        subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmHAuto = FontRaster.rasterizeGlyph cache {
        font = font, glyphId = gidH, sizePx = 13.5,
        subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintAutoGrid, kind = FontRaster.GrayscaleAA
      }
      val covHNone = grayCoverageSum bmHNone
      val covHAuto = grayCoverageSum bmHAuto
      val topHNone = topRowPeak bmHNone
      val topHAuto = topRowPeak bmHAuto
      val () = need (covHNone > 10.0 andalso covHAuto > 10.0,
                     "HintNone/HintAutoGrid produced empty 'H' bitmap")

      (* 3. Analytical subpixel shift coverage conservation + GrayscaleAA vs SubpixelLcdRgb vs Sdf. *)
      val bmGray0 = FontRaster.rasterizeGlyph cache {
        font = font, glyphId = gidH, sizePx = 28.0,
        subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmGrayHalf = FontRaster.rasterizeGlyph cache {
        font = font, glyphId = gidH, sizePx = 28.0,
        subpixelX = 0.5, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val area0 = grayCoverageSum bmGray0
      val areaHalf = grayCoverageSum bmGrayHalf
      val areaShiftDiff = Real.abs (area0 - areaHalf)
      val () = need (area0 > 20.0 andalso areaShiftDiff < 0.5,
                     "analytical rasterizer failed subpixel coverage area conservation")

      val lcdBitmaps =
        List.map (fn g =>
          FontRaster.rasterizeGlyph cache {
            font = font, glyphId = g, sizePx = 28.0,
            subpixelX = 0.0, subpixelY = 0.0,
            hint = FontRaster.HintNone, kind = FontRaster.SubpixelLcdRgb
          }) gids
      val bmLcdH = List.nth (lcdBitmaps, 2)
      val lcdAreaH = lcdCoverageSum bmLcdH
      val () = need (#stride bmLcdH >= 3 * #width bmLcdH
                     andalso Real.abs (lcdAreaH - area0) / area0 < 0.08,
                     "5-tap FIR SubpixelLcdRgb energy conservation drifted")

      val sdfBitmaps =
        List.map (fn g =>
          FontRaster.rasterizeGlyph cache {
            font = font, glyphId = g, sizePx = 28.0,
            subpixelX = 0.0, subpixelY = 0.0,
            hint = FontRaster.HintNone, kind = FontRaster.Sdf {spreadPx = 4.0}
          }) gids
      val (sdfLo, sdfHi) = sdfMinMax (List.nth (sdfBitmaps, 2))
      val () = need (sdfLo < 120 andalso sdfHi > 136,
                     "SDF bitmap did not span exterior (<128) and interior (>128)")

      (* 4. Pack multi-size and multi-mode glyph atlas into Image.t -> PNG. *)
      val atlasW = 460
      val atlasH = 340
      val buf = Image.Buffer.create {
        width = atlasW, height = atlasH,
        layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated
      }
      val () = Image.Buffer.fill (buf, (0.98, 0.98, 0.99, 1.0))

      fun packRow (bms : FontRaster.glyph_bitmap list, startX : int, baseY : int,
                   stepX : int, blitFn : Image.Buffer.buffer * int * int * FontRaster.glyph_bitmap -> unit) : unit =
        let
          fun lp ([], _) = ()
            | lp (bm :: rest, x) =
                (blitFn (buf, x, baseY - #height bm, bm);
                 lp (rest, x + Int.max (stepX, #width bm + 8)))
        in
          lp (bms, startX)
        end

      (* Row 0: HintNone ramp for 'A' across sizes 10..42 px. *)
      val rampNoneA = List.map List.hd rowsUnhinted
      val () = packRow (rampNoneA, 16, 68, 34,
        fn (b, x, y, bm) => blitGray (b, x, y, bm, (18, 28, 45)))
      (* Row 1: HintAutoGrid ramp for 'A' across sizes 10..42 px. *)
      val rampAutoA = List.map List.hd rowsHinted
      val () = packRow (rampAutoA, 16, 134, 34,
        fn (b, x, y, bm) => blitGray (b, x, y, bm, (20, 82, 132)))
      (* Row 2: 28 px GrayscaleAA specimen across all 6 glyphs. *)
      val () = packRow (List.nth (rowsUnhinted, 4), 16, 200, 46,
        fn (b, x, y, bm) => blitGray (b, x, y, bm, (30, 30, 36)))
      (* Row 3: 28 px 5-tap FIR SubpixelLcdRgb across all 6 glyphs. *)
      val () = packRow (lcdBitmaps, 16, 260, 46, blitLcd)
      (* Row 4: 28 px Signed Distance Field (spreadPx = 4.0) across all 6 glyphs. *)
      val () = packRow (sdfBitmaps, 16, 326, 48, blitSdf)

      val atlasImg = Image.Buffer.snapshot buf
      val png1 = Png.encode atlasImg
      val png2 = Png.encode atlasImg
      val () = need (hasBytesPrefix (png1, [137, 80, 78, 71, 13, 10, 26, 10])
                     andalso bytesEqual (png1, png2),
                     "PNG encoding invalid or non-deterministic")
      val hdr = Png.inspectHeader png1
      val () = need (#width hdr = atlasW andalso #height hdr = atlasH,
                     "atlas PNG dimensions mismatch")
      val rtImg = Png.decode png1
      val () = need (bytesEqual (Image.toCompactBytes atlasImg, Image.toCompactBytes rtImg),
                     "atlas PNG lossless round-trip mismatch")

      val pngDiskSize =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "glyph_atlas_hinting.png")
            val () = writeBytes (p, png1)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz = Word8Vector.length png1, "atlas PNG output file size mismatch")
          in sz end)

      val finalStats = FontRaster.cacheStats cache
      val totalReq = #hits finalStats + #misses finalStats
      val hitPct = Real.fromInt (#hits finalStats * 100) / Real.fromInt (Int.max (1, totalReq))
    in
      print "Font Glyph Atlas and Auto-Hinting Example\n";
      print ("  face: " ^ fontLabel ^
             " glyphs=" ^ Int.toString (List.length gids) ^
             " sizes=" ^ Int.toString (List.length sizes) ^ "\n");
      print ("  lru-cache: entries=" ^ Int.toString (#entries finalStats) ^ "/" ^ Int.toString maxEntries ^
             " bytes=" ^ Int.toString (#bytes finalStats) ^ "/" ^ Int.toString maxBytes ^
             " hits=" ^ Int.toString (#hits finalStats) ^
             " misses=" ^ Int.toString (#misses finalStats) ^
             " hitRate=" ^ fmt2 hitPct ^ "%" ^
             " tinyEvictedEntries=" ^ Int.toString (#entries tinyStats) ^ "/4\n");
      print ("  hint-13.5px-H: HintNone=(area=" ^ fmt2 covHNone ^ ", topPeak=" ^ Int.toString topHNone ^ ")" ^
             " HintAutoGrid=(area=" ^ fmt2 covHAuto ^ ", topPeak=" ^ Int.toString topHAuto ^ ")\n");
      print ("  masks-28px-H: GrayscaleAA=" ^ fmt2 area0 ^ "px^2" ^
             "(+0.5pxShiftDiff=" ^ fmt2 areaShiftDiff ^ ")" ^
             " SubpixelLcdRgb=" ^ fmt2 lcdAreaH ^ "px^2" ^
             " Sdf=[" ^ Int.toString sdfLo ^ ".." ^ Int.toString sdfHi ^ "]\n");
      print ("  atlas-png: " ^ Int.toString atlasW ^ "x" ^ Int.toString atlasH ^
             " bytes=" ^ Int.toString pngDiskSize ^ " losslessRoundTrip=true\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (glyph_atlas_hinting.png)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: glyph_atlas_hinting [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FontGlyphAtlasHintingExample.main ()
