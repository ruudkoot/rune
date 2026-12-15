(* Pure-SML ITU-T T.81 / JFIF / Adobe JPEG Conformance Test Suite runner
   supporting external directories (IJG / libjpeg-turbo testimages / ITU-T T.83)
   and a self-contained ~105-file conformance corpus covering SOF0, SOF1 8/12-bit,
   SOF2 progressive, SOF3 lossless DPCM, odd dimensions, DNL, Exif orientations
   1..8, 187 KB 3-chunk ICC APP2, Adobe RGB/CMYK/YCCK, and negative error/bomb
   cases with batched libjpeg-turbo 2.1.5 / Pillow / ImageMagick Q16 differential
   checks (docs/plans/lib/image.md, M9). *)
structure JpegConfRunner : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun toLowerAscii (s : string) : string =
    String.map Char.toLower s

  fun isJpegFileName (name : string) : bool =
    let val low = toLowerAscii name
    in String.isSuffix ".jpg" low orelse String.isSuffix ".jpeg" low end

  fun isNegativeFile (path : string) : bool =
    let
      val base = toLowerAscii (OS.Path.file path)
    in
      String.isPrefix "x" base
      orelse String.isPrefix "bad" base
      orelse String.isPrefix "corrupt" base
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun mergeSort (xs : string list) : string list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if String.<= (x, y) then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r) end
    in
      sort xs
    end

  fun listDirSorted (dir : string) : string list =
    let
      val ds = OS.FileSys.openDir dir
      fun loop acc =
        case OS.FileSys.readDir ds of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." orelse String.isPrefix "." name then loop acc
            else loop (name :: acc)
      val entries = loop [] handle ex => (OS.FileSys.closeDir ds; raise ex)
      val () = OS.FileSys.closeDir ds
    in
      mergeSort entries
    end

  fun joinPath (dir : string, name : string) : string =
    if size dir > 0 andalso String.sub (dir, size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun collectJpegFiles (root : string) : string list =
    let
      val accRev = ref ([] : string list)
      fun walk (dir : string) : unit =
        let val entries = listDirSorted dir
        in
          List.app
            (fn name =>
              let val full = joinPath (dir, name)
              in
                if isDir full then walk full
                else if isJpegFileName name then accRev := full :: !accRev
                else ()
              end)
            entries
        end
      val () = walk root
    in
      mergeSort (!accRev)
    end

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
    in
      tryNext ()
    end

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

  fun vecEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
    in
      n = Word8Vector.length b andalso
      let
        fun loop i =
          if i >= n then true
          else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
          else loop (i + 1)
      in loop 0 end
    end

  fun u8 (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun seg (m : int, pay : int list) : int list =
    let val l = List.length pay + 2
    in [0xFF, m, l div 256, l mod 256] @ pay end

  fun toVec (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  (* ---- Synthetic SOF1 8/12-bit, SOF3 Lossless DPCM, DNL, and negative JPEG builders ---- *)

  val simpleDcBits : int list = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0]
  val simpleDcVals : int list = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]
  val simpleAcBits : int list = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  val simpleAcVals : int list = [0x00]

  fun intToBits (v : int, n : int) : int list =
    List.tabulate (n, fn i =>
      Word.toInt (Word.andb (Word.>> (Word.fromInt v, Word.fromInt (n - 1 - i)), 0w1)))

  fun packScanBits (bitList : int list) : int list =
    let
      val rem = List.length bitList mod 8
      val padded = if rem = 0 then bitList else bitList @ List.tabulate (8 - rem, fn _ => 1)
      fun go [] = []
        | go (b7 :: b6 :: b5 :: b4 :: b3 :: b2 :: b1 :: b0 :: rest) =
            let val byte = b7 * 128 + b6 * 64 + b5 * 32 + b4 * 16 + b3 * 8 + b2 * 4 + b1 * 2 + b0
            in if byte = 0xFF then 0xFF :: 0x00 :: go rest else byte :: go rest end
        | go _ = []
    in
      go padded
    end

  fun catAndMagBits (v : int) : int * int list =
    if v = 0 then (0, [])
    else
      let
        val a = if v < 0 then ~v else v
        fun bitLen (x, n) = if x = 0 then n else bitLen (x div 2, n + 1)
        val t = bitLen (a, 0)
        val encoded = if v > 0 then v else v + Word.toInt (Word.<< (0w1, Word.fromInt t)) - 1
      in
        (t, intToBits (encoded, t))
      end

  fun encodeSimpleDcBlock (dcDiff : int) : int list =
    let
      val (cat, mbits) = catAndMagBits dcDiff
      val symBits = List.tabulate (cat, fn _ => 1) @ [0]
    in
      symBits @ mbits @ [0]
    end

  val huffBits17 : int list = [0, 0, 0, 0, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  val huffVals17 : int list = List.tabulate (17, fn i => i)

  fun encodeSof3DiffBits (diffRaw : int) : int list =
    let
      val d0 = diffRaw mod 65536
      val d = if d0 >= 32768 then d0 - 65536 else d0
    in
      if d = 0 then intToBits (0, 5)
      else if d = ~32768 then intToBits (16, 5)
      else
        let
          val a = if d < 0 then ~d else d
          fun bitLen (x, n) = if x = 0 then n else bitLen (x div 2, n + 1)
          val ssss = bitLen (a, 0)
          val extra = if d > 0 then d else d + Word.toInt (Word.<< (0w1, Word.fromInt ssss)) - 1
        in
          intToBits (ssss, 5) @ intToBits (extra, ssss)
        end
    end

  fun sof3Predict (sel : int, ra : int, rb : int, rc : int) : int =
    case sel of
      1 => ra
    | 2 => rb
    | 3 => rc
    | 4 => ra + rb - rc
    | 5 => ra + Int.div (rb - rc, 2)
    | 6 => rb + Int.div (ra - rc, 2)
    | 7 => Int.div (ra + rb, 2)
    | _ => ra

  fun buildSof3 (w : int, h : int, precision : int, pt : int, predSel : int,
                 restartInterval : int, compIds : int list, adobeRgb : bool,
                 planes : int vector list) : Word8Vector.vector =
    let
      val nComp = List.length compIds
      val initPred = Word.toInt (Word.<< (0w1, Word.fromInt (precision - pt - 1)))
      val ptDiv = Word.toInt (Word.<< (0w1, Word.fromInt pt))
      val planesV = Vector.fromList (List.map (fn p => Vector.map (fn v => v div ptDiv) p) planes)
      val bytesOut : int list ref = ref []
      val curBits : int list ref = ref []
      val mcuCount = ref 0
      val rstIdx = ref 0
      val isFirst = ref true
      val rstStartY = ref 0

      fun flushInterval () = (
        bytesOut := !bytesOut @ packScanBits (!curBits);
        curBits := []
      )

      fun row y =
        if y >= h then ()
        else
          let
            fun col x =
              if x >= w then ()
              else (
                if restartInterval > 0 andalso !mcuCount > 0
                   andalso (!mcuCount mod restartInterval = 0) then (
                  flushInterval ();
                  bytesOut := !bytesOut @ [0xFF, 0xD0 + (!rstIdx mod 8)];
                  rstIdx := !rstIdx + 1;
                  isFirst := true
                ) else ();
                let
                  val firstNow = !isFirst
                  val () = if firstNow then (isFirst := false; rstStartY := y) else ()
                  fun comp c =
                    if c >= nComp then ()
                    else
                      let
                        val p = Vector.sub (planesV, c)
                        val px =
                          if firstNow then initPred
                          else if y = !rstStartY then Vector.sub (p, y * w + (x - 1))
                          else if x = 0 then Vector.sub (p, (y - 1) * w)
                          else
                            sof3Predict (predSel,
                              Vector.sub (p, y * w + (x - 1)),
                              Vector.sub (p, (y - 1) * w + x),
                              Vector.sub (p, (y - 1) * w + (x - 1)))
                        val diff = Vector.sub (p, y * w + x) - px
                      in
                        curBits := !curBits @ encodeSof3DiffBits diff;
                        comp (c + 1)
                      end
                in
                  comp 0;
                  mcuCount := !mcuCount + 1;
                  col (x + 1)
                end
              )
          in col 0; row (y + 1) end

      val () = row 0
      val () = flushInterval ()
      val sofComps = List.concat (List.map (fn cid => [cid, 0x11, 0]) compIds)
      val sosComps = List.concat (List.map (fn cid => [cid, 0x00]) compIds)
      val driSeg = if restartInterval > 0 then
                     seg (0xDD, [restartInterval div 256, restartInterval mod 256])
                   else []
      val adobeSeg =
        if adobeRgb then seg (0xEE, [0x41, 0x64, 0x6F, 0x62, 0x65, 0, 100, 0, 0, 0, 0, 0])
        else []
    in
      toVec (
        [0xFF, 0xD8]
        @ adobeSeg
        @ seg (0xC3, [precision, h div 256, h mod 256, w div 256, w mod 256, nComp] @ sofComps)
        @ driSeg
        @ seg (0xC4, [0x00] @ huffBits17 @ huffVals17)
        @ seg (0xDA, [nComp] @ sosComps @ [predSel, 0, pt])
        @ (!bytesOut)
        @ [0xFF, 0xD9]
      )
    end

  fun convertToDnl (bs : Word8Vector.vector, realHeight : int) : Word8Vector.vector =
    let
      val n = Word8Vector.length bs
      val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (bs, i))
      fun findSof i =
        if i + 8 >= n then ()
        else if u8 (bs, i) = 0xFF andalso u8 (bs, i + 1) = 0xC0 then (
          Word8Array.update (arr, i + 5, 0w0);
          Word8Array.update (arr, i + 6, 0w0)
        ) else if u8 (bs, i) = 0xFF andalso u8 (bs, i + 1) = 0xD8 then
          findSof (i + 2)
        else if u8 (bs, i) = 0xFF andalso i + 3 < n then
          let val segLen = u8 (bs, i + 2) * 256 + u8 (bs, i + 3)
          in findSof (i + 2 + segLen) end
        else findSof (i + 1)
      val () = findSof 0
      val prefix = Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME (n - 2)))
      val dnlAndEoi = Word8Vector.fromList [
        0wxFF, 0wxDC, 0w0, 0w4,
        Word8.fromInt (realHeight div 256), Word8.fromInt (realHeight mod 256),
        0wxFF, 0wxD9
      ]
    in
      Word8Vector.concat [prefix, dnlAndEoi]
    end

  (* ---- Synthetic test image targets ---- *)

  fun makePhotoTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
        val r = 0.5 + 0.42 * Math.sin (rx * 4.5 + ry * 2.0)
        val g = 0.12 + 0.76 * (0.6 * rx + 0.4 * ry)
        val b = 0.5 + 0.42 * Math.cos (ry * 5.0 - rx * 2.5)
      in (r, g, b, 1.0) end)

  fun makeGrayTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Gray8,
      colorSpace = Image.SGray, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
        val g = 0.5 + 0.44 * Math.sin (rx * 6.0 + ry * 3.5)
      in (g, g, g, 1.0) end)

  fun makeCmykTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Cmyk8,
      colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val fx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val fy = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
      in (0.85 * fx, 0.85 * fy, 0.85 * (1.0 - fx), 0.35 * fy) end)

  (* ---- Self-test corpus generator (~105 files: Pillow/IM/cjpeg + Rune + Synthetic + 24 x*.jpg) ---- *)

  val selfTestGenPy : string = String.concatWith "\n" [
    "import math, os, shutil, subprocess, sys",
    "try:",
    "    from PIL import Image",
    "    HAS_PIL = True",
    "except Exception:",
    "    HAS_PIL = False",
    "",
    "out_dir = sys.argv[1]",
    "if not HAS_PIL:",
    "    sys.exit(0)",
    "",
    "def make_rgb(w, h):",
    "    im = Image.new('RGB', (w, h))",
    "    px = im.load()",
    "    for y in range(h):",
    "        for x in range(w):",
    "            rx = x / max(1, w - 1)",
    "            ry = y / max(1, h - 1)",
    "            r = int(round(128 + 105 * math.sin(rx * 4.5 + ry * 2.0)))",
    "            g = int(round(30 + 195 * (0.6 * rx + 0.4 * ry)))",
    "            b = int(round(128 + 105 * math.cos(ry * 5.0 - rx * 2.5)))",
    "            px[x, y] = (max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))",
    "    return im",
    "",
    "def make_gray(w, h):",
    "    im = Image.new('L', (w, h))",
    "    px = im.load()",
    "    for y in range(h):",
    "        for x in range(w):",
    "            rx = x / max(1, w - 1)",
    "            ry = y / max(1, h - 1)",
    "            g = int(round(128 + 110 * math.sin(rx * 6.0 + ry * 3.5)))",
    "            px[x, y] = max(0, min(255, g))",
    "    return im",
    "",
    "rgb48 = make_rgb(48, 36)",
    "gray48 = make_gray(48, 36)",
    "",
    "# 1. SOF0 Baseline across 4:4:4, 4:2:2, 4:2:0, Grayscale x Q in {15, 50, 85, 98} = 16 files",
    "for q in (15, 50, 85, 98):",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof0_444_q{q}.jpg'), 'JPEG', quality=q, subsampling=0, progressive=False)",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof0_422_q{q}.jpg'), 'JPEG', quality=q, subsampling=1, progressive=False)",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof0_420_q{q}.jpg'), 'JPEG', quality=q, subsampling=2, progressive=False)",
    "    gray48.save(os.path.join(out_dir, f'ora_sof0_gray_q{q}.jpg'), 'JPEG', quality=q, progressive=False)",
    "",
    "# 2. SOF2 Progressive via Pillow/libjpeg-turbo (8 files)",
    "for q in (50, 90):",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof2_444_q{q}.jpg'), 'JPEG', quality=q, subsampling=0, progressive=True)",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof2_422_q{q}.jpg'), 'JPEG', quality=q, subsampling=1, progressive=True)",
    "    rgb48.save(os.path.join(out_dir, f'ora_sof2_420_q{q}.jpg'), 'JPEG', quality=q, subsampling=2, progressive=True)",
    "gray48.save(os.path.join(out_dir, 'ora_sof2_gray_q85.jpg'), 'JPEG', quality=85, progressive=True)",
    "make_rgb(17, 31).save(os.path.join(out_dir, 'ora_sof2_odd_17x31.jpg'), 'JPEG', quality=90, subsampling=2, progressive=True)",
    "",
    "# 3. Odd non-MCU dimensions (7 files)",
    "make_rgb(1, 1).save(os.path.join(out_dir, 'odd_1x1_420.jpg'), 'JPEG', quality=90, subsampling=2)",
    "make_rgb(3, 5).save(os.path.join(out_dir, 'odd_3x5_422.jpg'), 'JPEG', quality=90, subsampling=1)",
    "make_rgb(7, 13).save(os.path.join(out_dir, 'odd_7x13_420.jpg'), 'JPEG', quality=90, subsampling=2, progressive=True)",
    "make_rgb(33, 19).save(os.path.join(out_dir, 'odd_33x19_420.jpg'), 'JPEG', quality=90, subsampling=2)",
    "make_gray(1, 9).save(os.path.join(out_dir, 'odd_1x9_gray.jpg'), 'JPEG', quality=90)",
    "make_rgb(9, 1).save(os.path.join(out_dir, 'odd_9x1_444.jpg'), 'JPEG', quality=90, subsampling=0)",
    "make_rgb(17, 31).save(os.path.join(out_dir, 'odd_17x31_422.jpg'), 'JPEG', quality=90, subsampling=1)",
    "",
    "# 4. Exif APP1 Orientations 1..8 (8 files)",
    "asym = make_rgb(24, 16)",
    "for ori in range(1, 9):",
    "    ex = Image.Exif()",
    "    ex[274] = ori",
    "    asym.save(os.path.join(out_dir, f'exif_ori_{ori}.jpg'), 'JPEG', quality=95, subsampling=0, exif=ex.tobytes())",
    "",
    "# 5. DRI/RST, 4:4:0, Adobe direct RGB, Adobe inverted CMYK/YCCK + 187 KB 3-chunk ICC",
    "cmyk_icc_path = '/usr/share/color/icc/ghostscript/default_cmyk.icc'",
    "cmyk_icc = open(cmyk_icc_path, 'rb').read() if os.path.exists(cmyk_icc_path) else None",
    "cmyk = Image.new('CMYK', (32, 24))",
    "cpx = cmyk.load()",
    "for y in range(24):",
    "    for x in range(32):",
    "        cpx[x, y] = (int(x * 7), int(y * 10), 220 - int(x * 6), int(y * 4))",
    "kw_cmyk = {'quality': 92}",
    "if cmyk_icc: kw_cmyk['icc_profile'] = cmyk_icc",
    "cmyk.save(os.path.join(out_dir, 'ora_cmyk_icc.jpg'), 'JPEG', **kw_cmyk)",
    "",
    "CONVERT = '/usr/bin/convert' if os.access('/usr/bin/convert', os.X_OK) else None",
    "CJPEG = '/usr/bin/cjpeg' if os.access('/usr/bin/cjpeg', os.X_OK) else None",
    "src_png = os.path.join(out_dir, '.src48.png')",
    "rgb48.save(src_png)",
    "if CONVERT:",
    "    for rst in (1, 2, 4):",
    "        subprocess.run([CONVERT, src_png, '-quality', '90', '-define', f'jpeg:restart-interval={rst}', os.path.join(out_dir, f'ora_im_rst{rst}.jpg')], check=True)",
    "    subprocess.run([CONVERT, src_png, '-sampling-factor', '1x2,1x1,1x1', '-quality', '90', os.path.join(out_dir, 'ora_im_440.jpg')], check=True)",
    "    src_tif = os.path.join(out_dir, '.src_cmyk.tif')",
    "    cmyk.save(src_tif)",
    "    cmd = [CONVERT, src_tif, '-quality', '92']",
    "    if cmyk_icc: cmd += ['-profile', cmyk_icc_path]",
    "    cmd += [os.path.join(out_dir, 'ora_ycck_icc.jpg')]",
    "    subprocess.run(cmd, check=True)",
    "    os.remove(src_tif)",
    "if CJPEG:",
    "    src_ppm = os.path.join(out_dir, '.src48.ppm')",
    "    rgb48.save(src_ppm)",
    "    subprocess.run([CJPEG, '-rgb', '-quality', '95', '-outfile', os.path.join(out_dir, 'ora_adobe_rgb.jpg'), src_ppm], check=True)",
    "    os.remove(src_ppm)",
    "os.remove(src_png)",
    ""
  ]

  type ground_truth = {
    path : string,
    expectedRaw : Word8Vector.vector,
    checkFloatRef : bool,
    expectDnlHeight : int option
  }

  fun emitRuneAndSyntheticCorpus (dir : string) : ground_truth list * (string * Word8Vector.vector) list =
    let
      val gtRev = ref ([] : ground_truth list)
      val iccCheckRev = ref ([] : (string * Word8Vector.vector) list)
      fun save (name : string, bytes : Word8Vector.vector) : string =
        let val p = joinPath (dir, name ^ ".jpg")
        in writeBytesFile (p, bytes); p end

      val cmykIccPath = "/usr/share/color/icc/ghostscript/default_cmyk.icc"
      val cmykProfOpt =
        if isReadable cmykIccPath then SOME (Icc.parse (readBytesFile cmykIccPath))
        else NONE

      val photo48 = makePhotoTarget (48, 36)
      val gray48 = makeGrayTarget (48, 36)
      val cmyk32 = makeCmykTarget (32, 24)

      (* A. Rune SOF0 Baseline variants (4:4:0, optHuff off/on, DRI/RST, FloatRef, custom DQT) = 10 files *)
      val () = List.app (fn (nm, q) =>
        ignore (save (nm, Jpeg.encodeWith {
          quality = q, subsampling = Jpeg.Sub440, progressive = false,
          optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } photo48)))
        [("rune_sof0_440_q50", 50), ("rune_sof0_440_q85", 85), ("rune_sof0_440_q98", 98)]

      val () = ignore (save ("rune_sof0_420_noopt", Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } photo48))
      val () = ignore (save ("rune_sof0_444_opt", Jpeg.encodeWith {
        quality = 90, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } photo48))
      val () = ignore (save ("rune_sof0_rst2", Jpeg.encodeWith {
        quality = 90, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } photo48))
      val () = ignore (save ("rune_sof0_rst5", Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = false, restartInterval = 5, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } photo48))
      val () = ignore (save ("rune_sof0_floatref", Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FloatReference,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } photo48))
      val customQ = Vector.tabulate (64, fn i => Int.min (255, 6 + i div 2))
      val () = ignore (save ("rune_sof0_customq", Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Sub422, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = SOME {luma = customQ, chroma = customQ},
        metadata = Jpeg.defaultMetadata
      } photo48))
      val () = ignore (save ("rune_sof0_gray_rst", Jpeg.encodeWith {
        quality = 90, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 3, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } gray48))

      (* B. Rune SOF2 10-scan Progressive variants = 6 files *)
      val () = List.app (fn (nm, sub, rst, im) =>
        ignore (save (nm, Jpeg.encodeWith {
          quality = 90, subsampling = sub, progressive = true,
          optimizeHuffman = true, restartInterval = rst, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } im)))
        [("rune_sof2_444", Jpeg.Sub444, 0, photo48),
         ("rune_sof2_422", Jpeg.Sub422, 0, photo48),
         ("rune_sof2_420_rst", Jpeg.Sub420, 3, photo48),
         ("rune_sof2_440", Jpeg.Sub440, 0, photo48),
         ("rune_sof2_gray_rst", Jpeg.Grayscale, 2, gray48),
         ("rune_sof2_odd_17x31", Jpeg.Sub420, 2, makePhotoTarget (17, 31))]

      (* C. Rune Adobe inverted CMYK & YCCK + 187 KB 3-chunk default_cmyk.icc = 2 files *)
      val pYcck = save ("rune_ycck_icc", Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = {jfif = NONE, exif = NONE, icc = cmykProfOpt, adobe = NONE,
                    comments = ["Rune YCCK"], rawAppMarkers = []}
      } cmyk32)
      val pCmyk = save ("rune_cmyk_icc", Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = {jfif = NONE, exif = NONE, icc = cmykProfOpt,
                    adobe = SOME {version = 100, flags0 = 0, flags1 = 0, transform = 0},
                    comments = ["Rune CMYK"], rawAppMarkers = []}
      } cmyk32)
      val () =
        case cmykProfOpt of
          SOME prof =>
            let val rawIcc = Icc.toBytes prof
            in
              iccCheckRev := (pYcck, rawIcc) :: (pCmyk, rawIcc)
                             :: (joinPath (dir, "ora_cmyk_icc.jpg"), rawIcc)
                             :: (joinPath (dir, "ora_ycck_icc.jpg"), rawIcc)
                             :: !iccCheckRev
            end
        | NONE => ()

      (* D. SOF1 Extended Sequential: 2x 8-bit (4 Huffman tables) + 2x synthetic 12-bit (Gray16/Rgb16) = 4 files *)
      val q64 = List.tabulate (64, fn _ => 8)
      val scanY = packScanBits (encodeSimpleDcBlock 32 @ encodeSimpleDcBlock (~64))
      val scanC = packScanBits (encodeSimpleDcBlock 0 @ encodeSimpleDcBlock 0)
      val sof1_8_gray = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC1, [8, 0, 8, 0, 16, 1, 1, 0x11, 0])
        @ seg (0xC4, [0x02] @ simpleDcBits @ simpleDcVals @ [0x13] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [1, 1, 0x23, 0, 63, 0]) @ scanY
        @ [0xFF, 0xD9]
      )
      val () = ignore (save ("sof1_8bit_4tables_gray", sof1_8_gray))

      val sof1_8_rgb = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC1, [8, 0, 8, 0, 16, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x02] @ simpleDcBits @ simpleDcVals @ [0x13] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [1, 1, 0x23, 0, 63, 0]) @ scanY
        @ seg (0xDA, [1, 2, 0x23, 0, 63, 0]) @ scanC
        @ seg (0xDA, [1, 3, 0x23, 0, 63, 0]) @ scanC
        @ [0xFF, 0xD9]
      )
      val () = ignore (save ("sof1_8bit_noninterleaved_rgb", sof1_8_rgb))

      (* 12-bit Grayscale SOF1 -> Gray16: block 0 = 3048 -> 48779, block 1 = 548 -> 8770 *)
      val q64Be16 = List.concat (List.tabulate (64, fn _ => [0, 8]))
      val sof1_12_gray = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x10 :: q64Be16)
        @ seg (0xC1, [12, 0, 8, 0, 16, 1, 1, 0x11, 0])
        @ seg (0xC4, [0x00] @ simpleDcBits @ simpleDcVals @ [0x10] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0])
        @ packScanBits (encodeSimpleDcBlock 1000 @ encodeSimpleDcBlock (~2500))
        @ [0xFF, 0xD9]
      )
      val expGray12 = Word8Vector.tabulate (16 * 8 * 2, fn i =>
        let
          val pix = i div 2
          val x = pix mod 16
          val v16 = if x < 8 then 48779 else 8770
        in
          Word8.fromInt (if i mod 2 = 0 then v16 mod 256 else v16 div 256)
        end)
      val pSof1G12 = save ("sof1_12bit_gray", sof1_12_gray)
      val () = gtRev := {path = pSof1G12, expectedRaw = expGray12, checkFloatRef = true, expectDnlHeight = NONE} :: !gtRev

      (* 12-bit direct RGB SOF1 (Adobe APP14 transform=0) -> Rgb16: (4095, 2048, 0) -> (65535, 32776, 0) *)
      val sof1_12_rgb = toVec (
        [0xFF, 0xD8]
        @ seg (0xEE, [0x41, 0x64, 0x6F, 0x62, 0x65, 0, 100, 0, 0, 0, 0, 0])
        @ seg (0xDB, 0x10 :: q64Be16)
        @ seg (0xC1, [12, 0, 8, 0, 8, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x00] @ simpleDcBits @ simpleDcVals @ [0x10] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [3, 1, 0x00, 2, 0x00, 3, 0x00, 0, 63, 0])
        @ packScanBits (encodeSimpleDcBlock 2047 @ encodeSimpleDcBlock 0 @ encodeSimpleDcBlock (~2048))
        @ [0xFF, 0xD9]
      )
      val expRgb12 = Word8Vector.tabulate (8 * 8 * 6, fn i =>
        let
          val chByte = i mod 6
          val v16 = if chByte < 2 then 65535 else if chByte < 4 then 32776 else 0
        in
          Word8.fromInt (if chByte mod 2 = 0 then v16 mod 256 else v16 div 256)
        end)
      val pSof1R12 = save ("sof1_12bit_rgb_adobe", sof1_12_rgb)
      val () = gtRev := {path = pSof1R12, expectedRaw = expRgb12, checkFloatRef = true, expectDnlHeight = NONE} :: !gtRev

      (* E. SOF3 Lossless Spatial DPCM: predictors 1..7 (8-bit RGB), 12-bit Gray + RST,
            16-bit Gray SSSS=16, 8-bit Pt=2 + RST, 12-bit RGB = 11 files *)
      val lw = 11
      val lh = 9
      val rPlane = Vector.tabulate (lw * lh, fn i => (i * 37 + 19) mod 256)
      val gPlane = Vector.tabulate (lw * lh, fn i => (i * 73 + 211) mod 256)
      val bPlane = Vector.tabulate (lw * lh, fn i => ((i div lw) * 29 + (i mod lw) * 41) mod 256)
      val expSof3Rgb8 = Word8Vector.tabulate (lw * lh * 3, fn i =>
        let
          val pix = i div 3
          val ch = i mod 3
          val p = if ch = 0 then rPlane else if ch = 1 then gPlane else bPlane
        in Word8.fromInt (Vector.sub (p, pix)) end)
      val () = List.app (fn pred =>
        let
          val jpg = buildSof3 (lw, lh, 8, 0, pred, 0, [82, 71, 66], false, [rPlane, gPlane, bPlane])
          val p = save ("sof3_p" ^ Int.toString pred ^ "_rgb8", jpg)
        in
          gtRev := {path = p, expectedRaw = expSof3Rgb8, checkFloatRef = false, expectDnlHeight = NONE} :: !gtRev
        end) [1, 2, 3, 4, 5, 6, 7]

      val s12 = Vector.tabulate (7 * 5, fn i => (i * 119 + 7) mod 4096)
      val expSof3G12 = Word8Vector.tabulate (7 * 5 * 2, fn i =>
        let
          val v12 = Vector.sub (s12, i div 2)
          val v16 = v12 * 16 + (v12 div 256)
        in Word8.fromInt (if i mod 2 = 0 then v16 mod 256 else v16 div 256) end)
      val pSof3G12 = save ("sof3_p4_gray12_rst", buildSof3 (7, 5, 12, 0, 4, 5, [1], false, [s12]))
      val () = gtRev := {path = pSof3G12, expectedRaw = expSof3G12, checkFloatRef = false, expectDnlHeight = NONE} :: !gtRev

      val s16 = Vector.fromList [
            0, 32768,     0, 65535, 32767, 65535,
        32768,     0, 32768, 32767, 65535, 32767,
        10000, 42768, 12345, 54321, 21553, 60000,
        65535, 32767,     0, 32768, 65534, 32766
      ]
      val expSof3G16 = Word8Vector.tabulate (24 * 2, fn i =>
        let val v16 = Vector.sub (s16, i div 2)
        in Word8.fromInt (if i mod 2 = 0 then v16 mod 256 else v16 div 256) end)
      val pSof3G16 = save ("sof3_p1_gray16_ssss16", buildSof3 (6, 4, 16, 0, 1, 0, [1], false, [s16]))
      val () = gtRev := {path = pSof3G16, expectedRaw = expSof3G16, checkFloatRef = false, expectDnlHeight = NONE} :: !gtRev

      val sPt = Vector.tabulate (7 * 5, fn i => ((i * 13) mod 64) * 4)
      val expSof3Pt = Word8Vector.tabulate (7 * 5, fn i => Word8.fromInt (Vector.sub (sPt, i)))
      val pSof3Pt = save ("sof3_p7_gray8_pt2", buildSof3 (7, 5, 8, 2, 7, 4, [1], false, [sPt]))
      val () = gtRev := {path = pSof3Pt, expectedRaw = expSof3Pt, checkFloatRef = false, expectDnlHeight = NONE} :: !gtRev

      val r12 = Vector.tabulate (5 * 4, fn i => (i * 211 + 17) mod 4096)
      val g12 = Vector.tabulate (5 * 4, fn i => (i * 317 + 101) mod 4096)
      val b12 = Vector.tabulate (5 * 4, fn i => (i * 179 + 503) mod 4096)
      val expSof3Rgb12 = Word8Vector.tabulate (5 * 4 * 6, fn i =>
        let
          val pix = i div 6
          val rem = i mod 6
          val p = if rem < 2 then r12 else if rem < 4 then g12 else b12
          val v12 = Vector.sub (p, pix)
          val v16 = v12 * 16 + (v12 div 256)
        in Word8.fromInt (if rem mod 2 = 0 then v16 mod 256 else v16 div 256) end)
      val pSof3Rgb12 = save ("sof3_p5_rgb12", buildSof3 (5, 4, 12, 0, 5, 0, [1, 2, 3], true, [r12, g12, b12]))
      val () = gtRev := {path = pSof3Rgb12, expectedRaw = expSof3Rgb12, checkFloatRef = false, expectDnlHeight = NONE} :: !gtRev

      (* F. DNL height-0 streams = 2 files *)
      val dnlRgbNorm = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } (makePhotoTarget (19, 13))
      val pDnlRgb = save ("dnl_ycbcr_19x13_420", convertToDnl (dnlRgbNorm, 13))
      val () = gtRev := {
        path = pDnlRgb,
        expectedRaw = Image.toCompactBytes (Jpeg.decode dnlRgbNorm),
        checkFloatRef = false,
        expectDnlHeight = SOME 13
      } :: !gtRev

      val dnlGrayNorm = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } (makeGrayTarget (17, 11))
      val pDnlGray = save ("dnl_gray_17x11", convertToDnl (dnlGrayNorm, 11))
      val () = gtRev := {
        path = pDnlGray,
        expectedRaw = Image.toCompactBytes (Jpeg.decode dnlGrayNorm),
        checkFloatRef = false,
        expectDnlHeight = SOME 11
      } :: !gtRev

      (* G. 24 x*.jpg negative cases (must raise Jpeg.JpegError) *)
      val dcBits1 : int list = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val dcVals1 : int list = [0]
      val validRstJpg = Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = false, restartInterval = 1, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } (makeGrayTarget (16, 8))
      val badRstJpg =
        let
          val n = Word8Vector.length validRstJpg
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (validRstJpg, i))
          fun flip i =
            if i + 1 >= n then ()
            else if u8 (validRstJpg, i) = 0xFF andalso u8 (validRstJpg, i + 1) = 0xD0 then
              Word8Array.update (arr, i + 1, 0wxD5)
            else flip (i + 1)
          val () = flip 0
        in Word8Array.vector arr end
      val oneScan = seg (0xDA, [1, 1, 0x00, 0, 0, 0]) @ [0x7F]
      val scanBomb100 = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC2, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits1 @ dcVals1)
        @ List.concat (List.tabulate (100, fn _ => oneScan))
        @ [0xFF, 0xD9]
      )
      fun mkMarker m = toVec ([0xFF, 0xD8] @ seg (m, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
      val negCases : (string * Word8Vector.vector) list = [
        ("x01_empty", toVec []),
        ("x02_bad_soi", toVec [0x00, 0x01, 0x02, 0x03]),
        ("x03_no_sof", toVec [0xFF, 0xD8, 0xFF, 0xD9]),
        ("x04_bad_seg_len", toVec [0xFF, 0xD8, 0xFF, 0xFE, 0x00, 0x01]),
        ("x05_trunc_sof", toVec [0xFF, 0xD8, 0xFF, 0xC0, 0x00, 0x0B, 8, 0, 8]),
        ("x06_trunc_dht", toVec [0xFF, 0xD8, 0xFF, 0xC4, 0x00, 0x1F, 0x00, 1, 0]),
        ("x07_trunc_dqt", toVec [0xFF, 0xD8, 0xFF, 0xDB, 0x00, 0x43, 0x00, 8, 8]),
        ("x08_trunc_sos", Word8VectorSlice.vector (Word8VectorSlice.slice (validRstJpg, 0, SOME (Word8Vector.length validRstJpg - 4)))),
        ("x09_invalid_marker", toVec [0xFF, 0xD8, 0x12, 0x34, 0xFF, 0xD9]),
        ("x10_bad_dht_kraft", toVec ([0xFF, 0xD8] @ seg (0xC4, [0x00, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2]) @ [0xFF, 0xD9])),
        ("x11_bad_dht_class", toVec ([0xFF, 0xD8] @ seg (0xC4, [0x20] @ dcBits1 @ dcVals1) @ [0xFF, 0xD9])),
        ("x12_zero_dqt", toVec ([0xFF, 0xD8] @ seg (0xDB, 0x00 :: (0 :: List.tabulate (63, fn _ => 8))) @ [0xFF, 0xD9])),
        ("x13_dup_sof", toVec ([0xFF, 0xD8] @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])),
        ("x14_sos_before_sof", toVec ([0xFF, 0xD8] @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ [0xFF, 0xD9])),
        ("x15_bad_rst_seq", badRstJpg),
        ("x16_sof0_12bit", toVec ([0xFF, 0xD8] @ seg (0xC0, [12, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])),
        ("x17_5comp_sof", toVec ([0xFF, 0xD8] @ seg (0xC0, [8, 0, 8, 0, 8, 5, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0, 4, 0x11, 0, 5, 0x11, 0]) @ [0xFF, 0xD9])),
        ("x18_sof9_arith", mkMarker 0xC9),
        ("x19_sof10_arith", mkMarker 0xCA),
        ("x20_dac_arith", mkMarker 0xCC),
        ("x21_sof5_hier", mkMarker 0xC5),
        ("x22_dhp_hier", mkMarker 0xDE),
        ("x23_bomb_65535", toVec ([0xFF, 0xD8] @ seg (0xDB, 0x00 :: q64) @ seg (0xC0, [8, 0xFF, 0xFF, 0xFF, 0xFF, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0]) @ [0xFF, 0xD9])),
        ("x24_bomb_100scans", scanBomb100)
      ]
      val () = List.app (fn (nm, bs) => ignore (save (nm, bs))) negCases
    in
      (List.rev (!gtRev), List.rev (!iccCheckRev))
    end

  fun generateSelfTestCorpus (dir : string) : ground_truth list * (string * Word8Vector.vector) list =
    let
      val () =
        if isExec "/usr/bin/python3" then
          let
            val genPy = joinPath (dir, ".gen_jpegsuite.py")
            val () = writeTextFile (genPy, selfTestGenPy)
            val cmd = "/usr/bin/python3 " ^ shQuote genPy ^ " " ^ shQuote dir ^ " >/dev/null 2>&1"
            val st = OS.Process.system cmd
            val () = (OS.FileSys.remove genPy handle OS.SysErr _ => ())
          in
            if OS.Process.isSuccess st then ()
            else
              (print "FAIL jpegconf: self-test corpus generator exited non-zero\n";
               OS.Process.exit OS.Process.failure)
          end
        else ()
    in
      emitRuneAndSyntheticCorpus dir
    end

  (* ---- Core JPEG checks ---- *)

  type oracle_item = {
    idx : int,
    path : string,
    rawBytes : Word8Vector.vector,
    orientedRawOpt : Word8Vector.vector option
  }

  datatype file_result =
      NegOk
    | PosExactOk
    | PosForOracle of oracle_item
    | FileFail of string

  fun findGroundTruth (gts : ground_truth list, path : string) : ground_truth option =
    List.find (fn g => #path g = path) gts

  fun findExpectedIcc (checks : (string * Word8Vector.vector) list, path : string)
      : Word8Vector.vector option =
    case List.find (fn (p, _) => p = path) checks of
      SOME (_, raw) => SOME raw
    | NONE => NONE

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
    in
      (ignore (Jpeg.decodeDocument Jpeg.defaultDecodeOptions bytes);
       FileFail (path ^ ": negative JPEG unexpectedly decoded without JpegError"))
      handle Jpeg.JpegError _ => NegOk
           | ex => FileFail (path ^ ": negative JPEG raised non-JpegError " ^ General.exnMessage ex)
    end
    handle ex => FileFail (path ^ ": failed to read file: " ^ General.exnMessage ex)

  fun checkPositive (idx : int, path : string, gts : ground_truth list,
                     iccChecks : (string * Word8Vector.vector) list) : file_result =
    (let
       val bytes = readBytesFile path
       val hdr = Jpeg.inspectHeader bytes
       val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions bytes
       val info = #info doc
       val img = #image doc
       val isDnl = (#height hdr = 0)
     in
       if #width hdr <> #width info orelse #precision hdr <> #precision info
          orelse #components hdr <> #components info orelse #mode hdr <> #mode info then
         FileFail (path ^ ": inspectHeader disagrees with decodeDocument info")
       else if (not isDnl) andalso (#height hdr <> #height info) then
         FileFail (path ^ ": inspectHeader height disagrees with decodeDocument height")
       else if Image.width img <> #width info orelse Image.height img <> #height info then
         FileFail (path ^ ": decoded image dimensions disagree with info")
       else
         let
           val iccOk =
             case findExpectedIcc (iccChecks, path) of
               NONE => true
             | SOME expIcc =>
                 (case #icc (#metadata info) of
                    SOME p => vecEqual (Icc.toBytes p, expIcc)
                  | NONE => false)
         in
           if not iccOk then
             FileFail (path ^ ": multi-chunk APP2 ICC profile reassembly mismatch")
           else
             let
               (* Round-trip Jpeg.encodeWith -> Jpeg.decode *)
               val rtSub =
                 case #subsampling info of
                   SOME s => s
                 | NONE =>
                     if Image.layout img = Image.Gray8 orelse Image.layout img = Image.Gray16 then
                       Jpeg.Grayscale
                     else Jpeg.Sub444
               val rtOpts : Jpeg.encode_options = {
                 quality = 92,
                 subsampling = rtSub,
                 progressive = (#mode info = Jpeg.Progressive),
                 optimizeHuffman = true,
                 restartInterval = 0,
                 dct = Jpeg.FastIntLlm,
                 customQuantTables = NONE,
                 metadata = Jpeg.defaultMetadata
               }
               val rtBytes = Jpeg.encodeWith rtOpts img
               val rtDec = Jpeg.decode rtBytes
             in
               if Image.width rtDec <> Image.width img orelse Image.height rtDec <> Image.height img then
                 FileFail (path ^ ": round-trip encodeWith -> decode dimensions mismatch")
               else
                 let
                   val rawBytes = Image.toCompactBytes img
                   (* Check synthetic ground truth (12-bit SOF1, SOF3 lossless, DNL) *)
                   val oracleUnsupported =
                     #mode info = Jpeg.Lossless orelse #precision info <> 8 orelse isDnl
                 in
                   case findGroundTruth (gts, path) of
                     SOME gt =>
                       let
                         val dnlOk =
                           case #expectDnlHeight gt of
                             NONE => true
                           | SOME hExp => #height hdr = 0 andalso #height info = hExp
                         val floatOk =
                           if not (#checkFloatRef gt) then true
                           else
                             let
                               val dFlt = Jpeg.decodeWith {
                                 limits = Jpeg.defaultLimits,
                                 upsampling = Jpeg.FancyTriangle,
                                 dct = Jpeg.FloatReference,
                                 applyExifOrientation = false
                               } bytes
                             in
                               vecEqual (rawBytes, Image.toCompactBytes dFlt)
                             end
                       in
                         if not dnlOk then
                           FileFail (path ^ ": DNL height resolution mismatch")
                         else if not (vecEqual (rawBytes, #expectedRaw gt)) then
                           FileFail (path ^ ": exact ground-truth sample mismatch")
                         else if not floatOk then
                           FileFail (path ^ ": FastIntLlm vs FloatReference 12-bit mismatch")
                         else
                           PosExactOk
                       end
                   | NONE =>
                       if oracleUnsupported then
                         PosExactOk
                       else
                         let
                           (* libjpeg-turbo 2.1.5 jdsample.c falls back from fancy triangle
                              upsampling to box upsampling whenever downsampled_width <= 2
                              (image width <= 4 for 4:2:2/4:2:0 or height <= 4 for 4:2:0/4:4:0). *)
                           val useBoxForOracle =
                             (case #subsampling info of
                                SOME Jpeg.Sub422 => Image.width img <= 4
                              | SOME Jpeg.Sub420 => Image.width img <= 4 orelse Image.height img <= 4
                              | SOME Jpeg.Sub440 => Image.height img <= 4
                              | _ => false)
                           val cmpRawBytes =
                             if useBoxForOracle then
                               Image.toCompactBytes (Jpeg.decodeWith {
                                 limits = Jpeg.defaultLimits,
                                 upsampling = Jpeg.BoxNearest,
                                 dct = Jpeg.FastIntLlm,
                                 applyExifOrientation = false
                               } bytes)
                             else rawBytes
                           val oriRawOpt =
                             case #exif (#metadata info) of
                               SOME ex =>
                                 (case Exif.orientation ex of
                                    SOME ori =>
                                      if ori >= 2 andalso ori <= 8 then
                                        let
                                          val imOri = Jpeg.decodeWith {
                                            limits = Jpeg.defaultLimits,
                                            upsampling = if useBoxForOracle then Jpeg.BoxNearest else Jpeg.FancyTriangle,
                                            dct = Jpeg.FastIntLlm,
                                            applyExifOrientation = true
                                          } bytes
                                        in SOME (Image.toCompactBytes imOri) end
                                      else NONE
                                  | NONE => NONE)
                             | NONE => NONE
                         in
                           PosForOracle {
                             idx = idx,
                             path = path,
                             rawBytes = cmpRawBytes,
                             orientedRawOpt = oriRawOpt
                           }
                         end
                 end
             end
         end
     end)
    handle Jpeg.JpegError {message, ...} => FileFail (path ^ ": JpegError: " ^ message)
         | Image.ImageError {message, ...} => FileFail (path ^ ": ImageError: " ^ message)
         | Icc.IccError {message, ...} => FileFail (path ^ ": IccError: " ^ message)
         | Exif.ExifError {message, ...} => FileFail (path ^ ": ExifError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- Batched Python differential oracle (libjpeg-turbo 2.1.5 / Pillow / ImageMagick Q16) ---- *)

  fun hasOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      OS.Process.isSuccess (OS.Process.system "/usr/bin/python3 -c 'import PIL.Image' >/dev/null 2>&1")

  val oracleCheckPy : string = String.concatWith "\n" [
    "import math, os, subprocess, sys",
    "from PIL import Image, ImageOps",
    "",
    "def compare_buffers(a, b):",
    "    if len(a) != len(b):",
    "        return (None, None, f'byte length mismatch ({len(a)} vs {len(b)})')",
    "    if a == b:",
    "        return (float('inf'), 0, None)",
    "    n = len(a)",
    "    sum_sq = 0",
    "    max_d = 0",
    "    for x, y in zip(a, b):",
    "        d = abs(x - y)",
    "        if d > max_d: max_d = d",
    "        sum_sq += d * d",
    "    mse = sum_sq / n",
    "    psnr = 10.0 * math.log10((255.0 * 255.0) / mse) if mse > 0 else float('inf')",
    "    return (psnr, max_d, None)",
    "",
    "IDENTIFY = '/usr/bin/identify' if os.access('/usr/bin/identify', os.X_OK) else None",
    "manifest_path, out_path = sys.argv[1], sys.argv[2]",
    "results = []",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "    for raw in mf:",
    "        line = raw.rstrip('\\r\\n')",
    "        if not line: continue",
    "        idx, orig_p, raw_p, ori_p = line.split('\\t')",
    "        rune_raw = open(raw_p, 'rb').read()",
    "        err = None",
    "        try:",
    "            im = Image.open(orig_p)",
    "            im.load()",
    "            pil_raw = im.tobytes()",
    "            psnr, max_d, cerr = compare_buffers(rune_raw, pil_raw)",
    "            if cerr is not None:",
    "                err = cerr",
    "            elif psnr < 45.0 or max_d > 2:",
    "                err = f'ITU-T T.83 tolerance exceeded: PSNR={psnr:.2f}dB maxDiff={max_d}'",
    "            if err is None and ori_p != '-':",
    "                im_o = ImageOps.exif_transpose(Image.open(orig_p))",
    "                im_o.load()",
    "                rune_o = open(ori_p, 'rb').read()",
    "                psnr_o, max_do, cerr_o = compare_buffers(rune_o, im_o.tobytes())",
    "                if cerr_o is not None:",
    "                    err = 'exif_transpose ' + cerr_o",
    "                elif psnr_o < 45.0 or max_do > 2:",
    "                    err = f'exif_transpose tolerance exceeded: PSNR={psnr_o:.2f}dB maxDiff={max_do}'",
    "            if err is None and IDENTIFY and im.mode == 'CMYK':",
    "                r = subprocess.run([IDENTIFY, '-format', '%m %[colorspace]', orig_p], capture_output=True, text=True)",
    "                if r.returncode != 0 or 'JPEG' not in r.stdout:",
    "                    err = f'ImageMagick identify failed on CMYK JPEG: {r.stderr}'",
    "        except Exception as e:",
    "            err = f'Pillow/libjpeg-turbo decode error: {e}'",
    "        if err is None:",
    "            results.append(idx + '\\tPASS\\tok')",
    "        else:",
    "            results.append(idx + '\\tFAIL\\t' + err.replace('\\t', ' ').replace('\\n', ' '))",
    "",
    "with open(out_path, 'w', encoding='utf-8') as of:",
    "    of.write('\\n'.join(results) + ('\\n' if results else ''))",
    ""
  ]

  fun runOracleChecks (items : oracle_item list) : (int * string * string) list =
    withTempDir "jpegconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_jpeg.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val () = writeTextFile (scriptPath, oracleCheckPy)
        val manifestLines =
          List.map (fn it =>
            let
              val idStr = Int.toString (#idx it)
              val rawPath = joinPath (dir, "px_" ^ idStr ^ ".raw")
              val () = writeBytesFile (rawPath, #rawBytes it)
              val oriPath =
                case #orientedRawOpt it of
                  NONE => "-"
                | SOME ob =>
                    let val p = joinPath (dir, "ori_" ^ idStr ^ ".raw")
                    in writeBytesFile (p, ob); p end
            in
              String.concatWith "\t" [idStr, #path it, rawPath, oriPath]
            end) items
        val () = writeTextFile (manifestPath, String.concatWith "\n" manifestLines ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          List.map (fn it => (#idx it, "FAIL", "jpeg oracle helper exited non-zero")) items
        else
          let
            val raw = readTextFile outPath
            val lines =
              List.filter (fn l => size (trim l) > 0) (String.fields (fn c => c = #"\n") raw)
            fun parseLine l =
              case String.fields (fn c => c = #"\t") l of
                idxStr :: verdict :: detail :: _ =>
                  (case Int.fromString idxStr of
                     SOME idx => SOME (idx, verdict, detail)
                   | NONE => NONE)
              | _ => NONE
          in
            List.mapPartial parseLine lines
          end
      end)

  fun runOnDir (dir : string, gts : ground_truth list,
                iccChecks : (string * Word8Vector.vector) list,
                oracleEnabled : bool, filterOpt : string option, maxPrint : int) : bool =
    let
      val files0 = collectJpegFiles dir
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print ("FAIL jpegconf: no .jpg or .jpeg files found in " ^ dir ^ "\n");
         false)
      else
        let
          val passN = ref 0
          val failN = ref 0
          val skipN = ref 0
          val failuresRev = ref ([] : string list)
          val posForOracleRev = ref ([] : oracle_item list)

          fun loop ([], _) = ()
            | loop (p :: rest, idx) =
                let
                  val res =
                    if isNegativeFile p then checkNegative p
                    else checkPositive (idx, p, gts, iccChecks)
                in
                  case res of
                    NegOk => passN := !passN + 1
                  | PosExactOk => passN := !passN + 1
                  | PosForOracle item =>
                      if oracleEnabled then
                        posForOracleRev := item :: !posForOracleRev
                      else
                        passN := !passN + 1
                  | FileFail msg =>
                      (failN := !failN + 1; failuresRev := msg :: !failuresRev);
                  loop (rest, idx + 1)
                end

          val () = loop (files, 0)
          val posForOracle = List.rev (!posForOracleRev)

          val () =
            if oracleEnabled andalso not (List.null posForOracle) then
              if hasOracle () then
                let
                  val oraResults = runOracleChecks posForOracle
                  val byIdx = Array.array (List.length files, NONE : (string * string) option)
                  val () =
                    List.app (fn (i, v, d) =>
                      if i >= 0 andalso i < Array.length byIdx then
                        Array.update (byIdx, i, SOME (v, d))
                      else ()) oraResults
                in
                  List.app (fn item =>
                    case Array.sub (byIdx, #idx item) of
                      SOME ("PASS", _) => passN := !passN + 1
                    | SOME ("SKIP", _) => skipN := !skipN + 1
                    | SOME ("FAIL", detail) =>
                        (failN := !failN + 1;
                         failuresRev := (#path item ^ ": oracle mismatch (" ^ detail ^ ")") :: !failuresRev)
                    | _ =>
                        (failN := !failN + 1;
                         failuresRev := (#path item ^ ": missing oracle result") :: !failuresRev))
                    posForOracle
                end
              else
                (print "INFO jpegconf: --oracle-check skipped (python3/PIL unavailable)\n";
                 passN := !passN + List.length posForOracle)
            else ()

          val failures = List.rev (!failuresRev)
          val shown =
            if List.length failures > maxPrint then List.take (failures, maxPrint)
            else failures
          val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
          val () =
            if List.length failures > maxPrint then
              print ("  ... (" ^ Int.toString (List.length failures - maxPrint) ^ " more failures omitted)\n")
            else ()
          val total = List.length files
          val status = if !failN = 0 then "PASS" else "FAIL"
        in
          print (status ^ " jpegconf: " ^ Int.toString (!passN) ^ " pass, "
                 ^ Int.toString (!failN) ^ " fail, "
                 ^ Int.toString (!skipN) ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          !failN = 0
        end
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (NONE : string option)
      val selfTestRef = ref false
      val oracleRef = ref true
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      fun parse [] = ()
        | parse ("--self-test" :: rest) = (selfTestRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("--dir" :: d :: rest) = (dirRef := SOME d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := SOME d; parse rest)
      val () = parse args
      val ok =
        case (!selfTestRef, !dirRef) of
          (false, SOME dir) =>
            if not (isDir dir) then
              (print ("FAIL jpegconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnDir (dir, [], [], !oracleRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "jpegconf" (fn dir =>
              let val (gts, iccChecks) = generateSelfTestCorpus dir
              in runOnDir (dir, gts, iccChecks, !oracleRef, !filterRef, !maxPrintRef) end)
    in
      if ok then () else OS.Process.exit OS.Process.failure
    end
end
