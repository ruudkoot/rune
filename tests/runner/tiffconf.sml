(* Pure-SML TIFF 6.0 & 64-bit BigTIFF Conformance Test Suite runner
   supporting external directories (libtiff-pics / custom TIFF corpora)
   and a self-contained ~117-file positive + negative TIFF 6.0 & BigTIFF
   corpus with batched LibTIFF 4.5.1 / Pillow 10.2.0 / ImageMagick Q16
   differential verification (docs/plans/lib/pdf.md, M11). *)
structure TiffConfRunner : sig val run : string list -> unit end =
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

  fun isTiffFileName (name : string) : bool =
    let val lo = toLowerAscii name
    in String.isSuffix ".tif" lo orelse String.isSuffix ".tiff" lo end

  fun isNegativeFile (path : string) : bool =
    let
      val base = toLowerAscii (OS.Path.file path)
    in
      String.isPrefix "x" base
      orelse String.isPrefix "bad" base
      orelse String.isPrefix "corrupt" base
      orelse String.isPrefix "invalid" base
      orelse String.isPrefix "bomb" base
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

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

  fun collectTiffFiles (root : string) : string list =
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
                else if isTiffFileName name then accRev := full :: !accRev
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

  fun bytesOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun u16le n = [Word8.fromInt (n mod 256), Word8.fromInt ((n div 256) mod 256)]
  fun u32le n = [
    Word8.fromInt (n mod 256),
    Word8.fromInt ((n div 256) mod 256),
    Word8.fromInt ((n div 65536) mod 256),
    Word8.fromInt ((n div 16777216) mod 256)
  ]

  fun compToCode Tiff.Uncompressed = 1
    | compToCode Tiff.Ccitt1D = 2
    | compToCode Tiff.CcittGroup3 = 3
    | compToCode Tiff.CcittGroup4 = 4
    | compToCode Tiff.Lzw = 5
    | compToCode Tiff.Jpeg = 7
    | compToCode Tiff.Deflate = 8
    | compToCode Tiff.PackBits = 32773

  fun layoutTag (lay : Image.pixel_layout) : string =
    case lay of
      Image.Gray8 => "Gray8"
    | Image.Gray16 => "Gray16"
    | Image.GrayAlpha8 => "GrayAlpha8"
    | Image.GrayAlpha16 => "GrayAlpha16"
    | Image.Rgb8 => "Rgb8"
    | Image.Rgb16 => "Rgb16"
    | Image.Rgba8 => "Rgba8"
    | Image.Rgba16 => "Rgba16"
    | Image.Bgra8 => "Bgra8"
    | Image.Cmyk8 => "Cmyk8"
    | Image.Cmyk16 => "Cmyk16"
    | Image.Indexed8 _ => "Indexed8"
    | Image.Float32x4 => "Float32x4"
    | Image.Float64x4 => "Float64x4"

  fun alphaTag Image.Opaque = "Opaque"
    | alphaTag Image.Unassociated = "Unassociated"
    | alphaTag Image.Premultiplied = "Premultiplied"

  (* ---- Self-test corpus generator: external LibTIFF + Pillow + ImageMagick ---- *)

  val selfTestGenPy : string = String.concatWith "\n" [
    "import ctypes, os, struct, subprocess, sys",
    "from PIL import Image",
    "d = sys.argv[1]",
    "",
    "libtiff = ctypes.CDLL('libtiff.so.6')",
    "libtiff.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]",
    "libtiff.TIFFOpen.restype = ctypes.c_void_p",
    "libtiff.TIFFClose.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFWriteEncodedStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]",
    "libtiff.TIFFWriteEncodedStrip.restype = ctypes.c_ssize_t",
    "libtiff.TIFFWriteEncodedTile.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]",
    "libtiff.TIFFWriteEncodedTile.restype = ctypes.c_ssize_t",
    "def set_u(t, tag, v): libtiff.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(tag), ctypes.c_uint32(v))",
    "def set_u16_arr(t, tag, vals):",
    "    arr = (ctypes.c_uint16 * len(vals))(*vals)",
    "    libtiff.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(tag), ctypes.c_uint16(len(vals)), arr)",
    "",
    "def write_strip(name, mode, w, h, bps, spp, photo, comp, pred, planar, data_list, sf=1, extra=None, fo=1, rps=None):",
    "    path = os.path.join(d, name + '.tif')",
    "    t = libtiff.TIFFOpen(path.encode(), mode.encode())",
    "    assert t, f'TIFFOpen failed for {name}'",
    "    set_u(t, 256, w); set_u(t, 257, h); set_u(t, 258, bps); set_u(t, 277, spp)",
    "    set_u(t, 262, photo); set_u(t, 259, comp); set_u(t, 284, planar)",
    "    if sf != 1: set_u(t, 339, sf)",
    "    if pred != 1: set_u(t, 317, pred)",
    "    if fo != 1: set_u(t, 266, fo)",
    "    if extra is not None: set_u16_arr(t, 338, extra)",
    "    set_u(t, 278, rps if rps is not None else h)",
    "    for i, ch in enumerate(data_list):",
    "        cb = ctypes.create_string_buffer(ch, len(ch))",
    "        rc = libtiff.TIFFWriteEncodedStrip(t, i, cb, len(ch))",
    "        assert rc >= 0, f'TIFFWriteEncodedStrip failed on {name} strip {i}'",
    "    libtiff.TIFFClose(t)",
    "",
    "def write_tiles_chunky(name, mode, w, h, tw, th, bps, spp, photo, comp, pred, raw_pixels, sf=1, extra=None):",
    "    path = os.path.join(d, name + '.tif')",
    "    t = libtiff.TIFFOpen(path.encode(), mode.encode())",
    "    assert t, f'TIFFOpen failed for {name}'",
    "    set_u(t, 256, w); set_u(t, 257, h); set_u(t, 258, bps); set_u(t, 277, spp)",
    "    set_u(t, 262, photo); set_u(t, 259, comp); set_u(t, 284, 1)",
    "    set_u(t, 322, tw); set_u(t, 323, th)",
    "    if sf != 1: set_u(t, 339, sf)",
    "    if pred != 1: set_u(t, 317, pred)",
    "    if extra is not None: set_u16_arr(t, 338, extra)",
    "    bpp = (bps // 8) * spp",
    "    nx = (w + tw - 1) // tw",
    "    ny = (h + th - 1) // th",
    "    tidx = 0",
    "    for ty in range(ny):",
    "        for tx in range(nx):",
    "            tb = bytearray(tw * th * bpp)",
    "            for dy in range(th):",
    "                y = ty * th + dy",
    "                if y >= h: continue",
    "                for dx in range(tw):",
    "                    x = tx * tw + dx",
    "                    if x >= w: continue",
    "                    src = (y * w + x) * bpp",
    "                    dst = (dy * tw + dx) * bpp",
    "                    tb[dst:dst+bpp] = raw_pixels[src:src+bpp]",
    "            cb = ctypes.create_string_buffer(bytes(tb), len(tb))",
    "            assert libtiff.TIFFWriteEncodedTile(t, tidx, cb, len(tb)) >= 0",
    "            tidx += 1",
    "    libtiff.TIFFClose(t)",
    "",
    "# 1. Sub-byte 1-bit, 2-bit, 4-bit, 8-bit signed, 32-bit uint (8 files)",
    "b1 = bytes([0xAA, 0x55, 0xF0, 0x0F, 0xCC, 0x33, 0x81, 0x7E])",
    "write_strip('ext_lt_gray1_w0_ii', 'wl', 16, 4, 1, 1, 0, 1, 1, 1, [b1])",
    "write_strip('ext_lt_gray1_b0_mm', 'wb', 16, 4, 1, 1, 1, 1, 1, 1, [b1])",
    "b2 = bytes([0x1B, 0xE4, 0x6C, 0x93, 0x27, 0xD8])",
    "write_strip('ext_lt_gray2_w0_ii', 'wl', 8, 3, 2, 1, 0, 1, 1, 1, [b2])",
    "write_strip('ext_lt_gray2_b0_mm', 'wb', 8, 3, 2, 1, 1, 1, 1, 1, [b2])",
    "b4 = bytes([0x0F, 0x3C, 0x5A, 0x96] * 3)",
    "write_strip('ext_lt_gray4_w0_ii', 'wl', 8, 3, 4, 1, 0, 1, 1, 1, [b4])",
    "write_strip('ext_lt_gray4_b0_mm', 'wb', 8, 3, 4, 1, 1, 8, 1, 1, [b4])",
    "s8 = bytes([0x80, 0xC0, 0xFF, 0x00, 0x01, 0x40, 0x7F, 0x99] * 2)",
    "write_strip('ext_lt_gray8_s8_ii', 'wl', 8, 2, 8, 1, 1, 1, 1, 1, [s8], sf=2)",
    "u32 = b''.join(struct.pack('<I', ((i * 0x13579BDF) & 0xFFFF0000)) for i in range(12))",
    "write_strip('ext_lt_gray32_u32_ii', 'wl', 4, 3, 32, 1, 1, 1, 1, 1, [u32], sf=1)",
    "",
    "# 2. 16-bit RGB Pred2 Classic & BigTIFF II/MM (4 files)",
    "w16, h16 = 13, 7",
    "raw16 = b''.join(struct.pack('<H', (i * 1031 + 57) % 65536) for i in range(w16 * h16 * 3))",
    "write_strip('ext_lt_rgb16_p2_ii', 'wl', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])",
    "write_strip('ext_lt_rgb16_p2_mm', 'wb', w16, h16, 16, 3, 2, 5, 2, 1, [raw16])",
    "write_strip('ext_lt_big_rgb16_ii', 'w8l', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])",
    "write_strip('ext_lt_big_rgb16_mm', 'w8b', w16, h16, 16, 3, 2, 8, 2, 1, [raw16])",
    "",
    "# 3. Planar strips & odd-boundary tiles (Classic & BigTIFF, RGB & CMYK) (5 files)",
    "wp, hp = 21, 17",
    "p_r = bytes([(x * 9 + y * 5) % 256 for y in range(hp) for x in range(wp)])",
    "p_g = bytes([(x * 3 + y * 11 + 40) % 256 for y in range(hp) for x in range(wp)])",
    "p_b = bytes([(x * 13 + y * 7 + 90) % 256 for y in range(hp) for x in range(wp)])",
    "p_k = bytes([(x * 5 + y * 17 + 20) % 256 for y in range(hp) for x in range(wp)])",
    "write_strip('ext_lt_planar_strip_ii', 'wl', wp, hp, 8, 3, 2, 8, 2, 2, [p_r, p_g, p_b])",
    "write_strip('ext_lt_planar_strip_lzw_mm', 'wb', wp, hp, 8, 3, 2, 5, 2, 2, [p_r, p_g, p_b])",
    "write_strip('ext_lt_cmyk8_planar_ii', 'wl', wp, hp, 8, 4, 5, 8, 1, 2, [p_r, p_g, p_b, p_k])",
    "for nm, md in [('ext_lt_planar_tile_ii', 'wl'), ('ext_lt_big_planar_tile_mm', 'w8b')]:",
    "    t = libtiff.TIFFOpen(os.path.join(d, nm + '.tif').encode(), md.encode())",
    "    set_u(t, 256, wp); set_u(t, 257, hp); set_u(t, 258, 8); set_u(t, 277, 3)",
    "    set_u(t, 262, 2); set_u(t, 259, 8); set_u(t, 284, 2); set_u(t, 322, 16); set_u(t, 323, 16)",
    "    tidx = 0",
    "    for plane in [p_r, p_g, p_b]:",
    "        for ty in range(2):",
    "            for tx in range(2):",
    "                tb = bytearray(16 * 16)",
    "                for dy in range(16):",
    "                    for dx in range(16):",
    "                        x, y = tx * 16 + dx, ty * 16 + dy",
    "                        if x < wp and y < hp: tb[dy * 16 + dx] = plane[y * wp + x]",
    "                cb = ctypes.create_string_buffer(bytes(tb), len(tb))",
    "                assert libtiff.TIFFWriteEncodedTile(t, tidx, cb, len(tb)) >= 0",
    "                tidx += 1",
    "    libtiff.TIFFClose(t)",
    "",
    "# 4. Odd-boundary chunky tiles (2 files)",
    "raw_odd_rgb = bytes([(i * 23 + 7) % 256 for i in range(19 * 17 * 3)])",
    "write_tiles_chunky('ext_lt_tile_odd_rgb8_ii', 'wl', 19, 17, 16, 16, 8, 3, 2, 5, 2, raw_odd_rgb)",
    "raw_odd_rgba = bytes([(i * 31 + 11) % 256 for i in range(17 * 19 * 4)])",
    "write_tiles_chunky('ext_lt_tile_odd_rgba8_mm', 'wb', 17, 19, 16, 16, 8, 4, 2, 8, 2, raw_odd_rgba, extra=[2])",
    "",
    "# 5. Float32 & Float64 PredNone & Pred3 (4 files)",
    "wf, hf = 9, 5",
    "f32_le = b''.join(struct.pack('<f', (i * 17 - 40) * 0.0625) for i in range(wf * hf))",
    "f64_le = b''.join(struct.pack('<d', (i * 13 - 20) * 0.03125) for i in range(wf * hf))",
    "write_strip('ext_lt_f32_none_ii', 'wl', wf, hf, 32, 1, 1, 8, 1, 1, [f32_le], sf=3)",
    "write_strip('ext_lt_f32_none_mm', 'wb', wf, hf, 32, 1, 1, 8, 1, 1, [f32_le], sf=3)",
    "write_strip('ext_lt_f32_p3_ii', 'wl', wf, hf, 32, 1, 1, 8, 3, 1, [f32_le], sf=3)",
    "write_strip('ext_lt_f64_p3_ii', 'wl', wf, hf, 64, 1, 1, 8, 3, 1, [f64_le], sf=3)",
    "",
    "# 6. Associated vs Unassociated alpha (2 files)",
    "raw_rgba = bytes([(i * 29 + 7) % 256 for i in range(7 * 5 * 4)])",
    "write_strip('ext_lt_rgba_assoc_ii', 'wl', 7, 5, 8, 4, 2, 8, 1, 1, [raw_rgba], extra=[1])",
    "write_strip('ext_lt_rgba_unassoc_mm', 'wb', 7, 5, 8, 4, 2, 8, 1, 1, [raw_rgba], extra=[2])",
    "",
    "# 7. FillOrder=2 CCITT G3 & G4 (2 files)",
    "write_strip('ext_lt_g4_fo2_ii', 'wl', 16, 4, 1, 1, 0, 4, 1, 1, [b1], fo=2)",
    "write_strip('ext_lt_g3_fo2_mm', 'wb', 16, 4, 1, 1, 0, 3, 1, 1, [b1], fo=2)",
    "",
    "# 8. CIELab (8), ICCLab (9), and YCbCr (6) (3 files)",
    "lab_signed = bytes([255, 0xF6, 0x14, 128, 0x00, 0x00, 0, 0x80, 0x7F, 200, 0x10, 0xEC])",
    "write_strip('ext_lt_cielab8_ii', 'wl', 4, 1, 8, 3, 8, 1, 1, 1, [lab_signed])",
    "lab_icc = bytes([255, 118, 148, 128, 128, 128, 0, 0, 255, 200, 144, 108])",
    "write_strip('ext_lt_icclab8_ii', 'wl', 4, 1, 8, 3, 9, 1, 1, 1, [lab_icc])",
    "t = libtiff.TIFFOpen(os.path.join(d, 'ext_lt_ycbcr_420_ii.tif').encode(), b'wl')",
    "set_u(t, 256, 4); set_u(t, 257, 2); set_u(t, 258, 8); set_u(t, 277, 3)",
    "set_u(t, 262, 6); set_u(t, 259, 1); set_u(t, 284, 1); set_u(t, 278, 2)",
    "libtiff.TIFFSetField(ctypes.c_void_p(t), ctypes.c_uint32(530), ctypes.c_uint16(2), ctypes.c_uint16(2))",
    "set_u(t, 531, 1)",
    "ycc = bytes([128, 255, 0, 64, 128, 128, 200, 100, 50, 180, 128, 128])",
    "cb = ctypes.create_string_buffer(ycc, len(ycc))",
    "assert libtiff.TIFFWriteEncodedStrip(t, 0, cb, len(ycc)) >= 0",
    "libtiff.TIFFClose(t)",
    "",
    "# 9. Pillow corpus: CCITT 1D/G3/G4, Palette, CMYK, RGB Deflate, JPEG-in-TIFF, Multi-page (10 files)",
    "im_bi = Image.new('1', (23, 9), 0)",
    "for y in range(9):",
    "    for x in range(23):",
    "        if (x + y * 2) % 3 == 0: im_bi.putpixel((x, y), 1)",
    "for tag, comp in [('ext_pil_ccitt1d', 'tiff_ccitt'), ('ext_pil_g3', 'group3'), ('ext_pil_g4', 'group4')]:",
    "    im_bi.save(os.path.join(d, tag + '.tif'), compression=comp)",
    "im_pal = Image.new('P', (11, 7))",
    "im_pal.putpalette([((i * 19 + 5) % 256) for i in range(768)])",
    "im_pal.putdata([(x * 5 + y * 7) % 256 for y in range(7) for x in range(11)])",
    "im_pal.save(os.path.join(d, 'ext_pil_pal_lzw.tif'), compression='tiff_lzw')",
    "im_cmyk = Image.new('CMYK', (9, 7))",
    "im_cmyk.putdata([((x*20)%256, (y*30)%256, ((x+y)*15)%256, 40) for y in range(7) for x in range(9)])",
    "im_cmyk.save(os.path.join(d, 'ext_pil_cmyk_packbits.tif'), compression='packbits')",
    "im_rgb = Image.new('RGB', (15, 11))",
    "im_rgb.putdata([((x*17)%256, (y*23)%256, ((x+y)*13)%256) for y in range(11) for x in range(15)])",
    "im_rgb.save(os.path.join(d, 'ext_pil_rgb_deflate.tif'), compression='tiff_adobe_deflate')",
    "im_jl = Image.new('L', (16, 16))",
    "im_jl.putdata([((x*14 + y*2) % 256) for y in range(16) for x in range(16)])",
    "im_jl.save(os.path.join(d, 'ext_pil_jpeg_l.tif'), compression='jpeg')",
    "im_jrgb = Image.new('RGB', (16, 16))",
    "im_jrgb.putdata([((x*15)%256, (y*15)%256, 120) for y in range(16) for x in range(16)])",
    "im_jrgb.save(os.path.join(d, 'ext_pil_jpeg_rgb.tif'), compression='jpeg')",
    "im_jcmyk = Image.new('CMYK', (16, 16), (30, 60, 90, 20))",
    "im_jcmyk.save(os.path.join(d, 'ext_pil_jpeg_cmyk.tif'), compression='jpeg')",
    "mp0 = Image.new('L', (8, 6), 77)",
    "mp1 = Image.new('RGB', (10, 5), (12, 34, 56))",
    "mp2 = Image.new('RGBA', (6, 4), (90, 80, 70, 200))",
    "mp0.save(os.path.join(d, 'ext_pil_mp_3p.tif'), save_all=True, append_images=[mp1, mp2], compression='tiff_adobe_deflate')",
    "",
    "# 10. ImageMagick Q16 external corpus (3 files)",
    "if os.access('/usr/bin/convert', os.X_OK):",
    "    im_raw16 = b''.join(struct.pack('<H', (i * 977 + 19) % 65536) for i in range(19 * 13 * 3))",
    "    r1 = subprocess.run(['/usr/bin/convert', '-size', '19x13', '-depth', '16', '-endian', 'LSB', 'rgb:-',",
    "                         '-endian', 'MSB', '-compress', 'Zip', '-define', 'tiff:tile-geometry=16x16',",
    "                         os.path.join(d, 'ext_im_tile16_mm.tif')], input=im_raw16, capture_output=True)",
    "    assert r1.returncode == 0, r1.stderr",
    "    im_raw8 = bytes([(i * 29 + 3) % 256 for i in range(17 * 11 * 3)])",
    "    r2 = subprocess.run(['/usr/bin/convert', '-size', '17x11', '-depth', '8', 'rgb:-',",
    "                         '-endian', 'LSB', '-compress', 'LZW',",
    "                         os.path.join(d, 'ext_im_lzw_rgb8_ii.tif')], input=im_raw8, capture_output=True)",
    "    assert r2.returncode == 0, r2.stderr",
    "    im_g4_in = bytes([0 if ((x + y * 3) % 4 == 0) else 255 for y in range(12) for x in range(24)])",
    "    r3 = subprocess.run(['/usr/bin/convert', '-size', '24x12', '-depth', '8', 'gray:-',",
    "                         '-monochrome', '-endian', 'MSB', '-compress', 'Group4',",
    "                         os.path.join(d, 'ext_im_g4_mm.tif')], input=im_g4_in, capture_output=True)",
    "    assert r3.returncode == 0, r3.stderr",
    ""
  ]

  (* ---- Self-test corpus generator: Rune-emitted positives + 24 negatives ---- *)

  fun makePatternImg (w, h, lay, cs, am, seed) =
    let
      val bpp = Image.bytesPerPixel lay
      val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
        Word8.fromInt ((i * 37 + seed * 19 + (i div 13) * 11) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = cs, alpha = am, bytes = bytes
      }
    end

  fun mkOpts (bo, big, comp, pred, st) : Tiff.encode_options = {
    byteOrder = bo, bigTiff = big, compression = comp, predictor = pred,
    storage = st, jpegQuality = 95, dpi = NONE, orientation = NONE,
    exif = NONE, icc = NONE, extraTags = []
  }

  fun buildSingleStripNeg (comp : int, stripData : Word8Vector.vector, extraBps : int) : Word8Vector.vector =
    let
      val sLen = Word8Vector.length stripData
      val stripOff = 8 + 2 + 8 * 12 + 4
      val hdr = bytesOf ([
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        8, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, extraBps mod 256, extraBps div 256, 0, 0,
        0x03,0x01, 3,0, 1,0,0,0, comp mod 256, comp div 256, 0, 0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, stripOff,0,0,0,
        0x16,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x17,0x01, 4,0, 1,0,0,0, sLen mod 256, sLen div 256, 0, 0,
        0, 0, 0, 0
      ])
    in
      Word8Vector.concat [hdr, stripData]
    end

  fun buildPageBomb (numPages : int) : Word8Vector.vector =
    let
      (* Chain numPages minimal IFDs (16 bytes each: 0 entries + nextIfd) *)
      val hdr = Word8Vector.fromList ([0wx49, 0wx49] @ u16le 42 @ u32le 8)
      val ifds = List.tabulate (numPages, fn i =>
        let
          val nextOff = if i + 1 < numPages then 8 + (i + 1) * 6 else 0
        in
          Word8Vector.fromList (u16le 0 @ u32le nextOff)
        end)
    in
      Word8Vector.concat (hdr :: ifds)
    end

  fun emitRuneAndNegativeCorpus (dir : string) : unit =
    let
      fun save (name : string, v : Word8Vector.vector) =
        writeBytesFile (joinPath (dir, name ^ ".tif"), v)

      val imgGray8 = makePatternImg (17, 13, Image.Gray8, Image.SGray, Image.Opaque, 1)
      val imgGray16 = makePatternImg (15, 11, Image.Gray16, Image.SGray, Image.Opaque, 2)
      val imgRgb8 = makePatternImg (19, 13, Image.Rgb8, Image.SRgb, Image.Opaque, 3)
      val imgRgb16 = makePatternImg (19, 13, Image.Rgb16, Image.SRgb, Image.Opaque, 4)
      val imgRgba8 = makePatternImg (15, 11, Image.Rgba8, Image.SRgb, Image.Unassociated, 5)
      val imgRgba8Pm = makePatternImg (13, 9, Image.Rgba8, Image.SRgb, Image.Premultiplied, 6)
      val imgRgba16 = makePatternImg (13, 9, Image.Rgba16, Image.SRgb, Image.Unassociated, 7)
      val imgRgba16Pm = makePatternImg (11, 7, Image.Rgba16, Image.SRgb, Image.Premultiplied, 17)
      val imgGrayA8 = makePatternImg (11, 9, Image.GrayAlpha8, Image.SGray, Image.Unassociated, 18)
      val imgGrayA8Pm = makePatternImg (11, 9, Image.GrayAlpha8, Image.SGray, Image.Premultiplied, 19)
      val imgCmyk8 = makePatternImg (11, 9, Image.Cmyk8, Image.DeviceCmyk, Image.Opaque, 8)
      val imgCmyk16 = makePatternImg (9, 7, Image.Cmyk16, Image.DeviceCmyk, Image.Opaque, 9)

      val pal = Word8Vector.tabulate (256 * 4, fn i =>
        if i mod 4 = 3 then 0w255
        else Word8.fromInt ((i * 23 + 17) mod 256))
      val imgIdx = Image.fromBytes {
        width = 13, height = 9, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (13 * 9, fn i => Word8.fromInt ((i * 11 + 3) mod 256))
      }

      val imgBi = Image.fromBytes {
        width = 25, height = 13, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (25 * 13, fn i =>
          if ((i mod 25) + (i div 25) * 3) mod 5 < 2 then 0w0 else 0w255)
      }

      val imgF32Gray = Image.tabulate {
        width = 13, height = 7, layout = Image.Float32x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let val g = Real.fromInt (x * 7 + y * 13) * 0.03125 - 1.5
        in (g, g, g, 1.0) end)
      val imgF32Rgb = Image.tabulate {
        width = 11, height = 7, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x * 0.125, Real.fromInt y * 0.25 - 0.5, 2.5, 1.0))
      val imgF64Gray = Image.tabulate {
        width = 7, height = 5, layout = Image.Float64x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let val g = Real.fromInt (x + y * 7) * 0.1234567890123 - 2.0
        in (g, g, g, 1.0) end)

      val imgJpegRgb = Image.tabulate {
        width = 16, height = 16, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 15.0, Real.fromInt y / 15.0, 0.35, 1.0))
      val imgJpegGray = Image.tabulate {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let val g = Real.fromInt (x + y) / 30.0 in (g, g, g, 1.0) end)

      (* A. Rune-emitted positive TIFF & BigTIFF corpus (50 files) *)
      val () = save ("r_gray8_uncomp_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 5)) imgGray8)
      val () = save ("r_gray8_uncomp_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 4)) imgGray8)
      val () = save ("r_gray8_packbits_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.PackBits, Tiff.PredNone, Tiff.Strips 4)) imgGray8)
      val () = save ("r_gray8_packbits_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.PackBits, Tiff.PredNone, Tiff.Strips 5)) imgGray8)
      val () = save ("r_gray8_lzw_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5)) imgGray8)
      val () = save ("r_gray8_deflate_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 6)) imgGray8)

      val () = save ("r_rgb8_uncomp_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 5)) imgRgb8)
      val () = save ("r_rgb8_packbits_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.PackBits, Tiff.PredNone, Tiff.Strips 3)) imgRgb8)
      val () = save ("r_rgb8_lzw_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5)) imgRgb8)
      val () = save ("r_rgb8_deflate_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 7)) imgRgb8)
      val () = save ("r_rgb8_tile_lzw_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb8)
      val () = save ("r_rgb8_tile_deflate_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb8)
      val () = save ("r_rgb8_tile_32x16_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Tiles {tileWidth = 32, tileHeight = 16})) imgRgb8)

      val () = save ("r_rgba8_unassoc_deflate_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 6)) imgRgba8)
      val () = save ("r_rgba8_unassoc_lzw_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5)) imgRgba8)
      val () = save ("r_rgba8_premul_lzw_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5)) imgRgba8Pm)
      val () = save ("r_rgba8_premul_deflate_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 4)) imgRgba8Pm)
      val () = save ("r_graya8_unassoc_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 5)) imgGrayA8)
      val () = save ("r_graya8_premul_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Lzw, Tiff.PredNone, Tiff.Strips 5)) imgGrayA8Pm)

      val () = save ("r_idx_uncomp_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 9)) imgIdx)
      val () = save ("r_idx_deflate_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 9)) imgIdx)
      val () = save ("r_idx_lzw_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Lzw, Tiff.PredNone, Tiff.Strips 5)) imgIdx)

      val () = save ("r_cmyk8_lzw_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredNone, Tiff.Strips 5)) imgCmyk8)
      val () = save ("r_cmyk8_deflate_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 5)) imgCmyk8)
      val () = save ("r_cmyk8_packbits_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.PackBits, Tiff.PredNone, Tiff.Strips 4)) imgCmyk8)

      val () = save ("r_gray16_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 5)) imgGray16)
      val () = save ("r_gray16_lzw_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Strips 5)) imgGray16)
      val () = save ("r_rgb16_tile_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb16)
      val () = save ("r_rgb16_tile_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb16)
      val () = save ("r_rgba16_unassoc_p2_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 5)) imgRgba16)
      val () = save ("r_rgba16_premul_p2_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Strips 4)) imgRgba16Pm)
      val () = save ("r_cmyk16_deflate_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 7)) imgCmyk16)

      val () = save ("r_f32g_none_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Uncompressed, Tiff.PredNone, Tiff.Strips 7)) imgF32Gray)
      val () = save ("r_f32g_none_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredNone, Tiff.Strips 7)) imgF32Gray)
      val () = save ("r_f32g_p3_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7)) imgF32Gray)
      val () = save ("r_f32g_p3_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7)) imgF32Gray)
      val () = save ("r_f32rgb_p3_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 4)) imgF32Rgb)
      val () = save ("r_f64g_p3_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 5)) imgF64Gray)
      val () = save ("r_f64g_p3_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 5)) imgF64Gray)

      val () = save ("r_ccitt1d_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Ccitt1D, Tiff.PredNone, Tiff.Strips 13)) imgBi)
      val () = save ("r_ccittg3_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.CcittGroup3, Tiff.PredNone, Tiff.Strips 13)) imgBi)
      val () = save ("r_ccittg4_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.CcittGroup4, Tiff.PredNone, Tiff.Strips 13)) imgBi)
      val () = save ("r_ccittg4_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.CcittGroup4, Tiff.PredNone, Tiff.Strips 13)) imgBi)

      val () = save ("r_jpeg_rgb_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, false, Tiff.Jpeg, Tiff.PredNone, Tiff.Strips 8)) imgJpegRgb)
      val () = save ("r_jpeg_gray_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, false, Tiff.Jpeg, Tiff.PredNone, Tiff.Strips 8)) imgJpegGray)

      val () = save ("r_big_rgb8_tile_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, true, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb8)
      val () = save ("r_big_rgb16_tile_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, true, Tiff.Deflate, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16})) imgRgb16)
      val () = save ("r_big_f32g_p3_mm", Tiff.encodeWith (mkOpts (Tiff.BigEndian, true, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7)) imgF32Gray)
      val () = save ("r_big_f64g_p3_ii", Tiff.encodeWith (mkOpts (Tiff.LittleEndian, true, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 5)) imgF64Gray)

      (* ICC + Exif + Multi-page Classic & BigTIFF *)
      val exMeta = Exif.set (
        Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneTiffConf"}),
        {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 22:45:00"})
      val metaOpts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredHorizontal,
        storage = Tiff.Strips 13, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 1,
        exif = SOME exMeta, icc = SOME (Icc.displayP3Profile ()), extraTags = []
      }
      val () = save ("r_meta_icc_exif_ii", Tiff.encodeWith metaOpts imgRgb8)

      val mpP0 : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
        storage = Tiff.Strips 13, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 1,
        exif = NONE, icc = NONE, extraTags = []
      }
      val mpP1 : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 85,
        dpi = SOME {x = 600.0, y = 600.0}, orientation = SOME 6,
        exif = SOME exMeta, icc = SOME (Icc.adobeRgb1998Profile ()), extraTags = []
      }
      val mpP2 : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.PackBits, predictor = Tiff.PredNone,
        storage = Tiff.Strips 9, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val () = save ("r_multipage_3p_ii", Tiff.encodeDocument [(mpP0, imgBi), (mpP1, imgRgb8), (mpP2, imgCmyk8)])
      val () = save ("r_multipage_big_2p_mm",
        Tiff.encodeDocument [
          (mkOpts (Tiff.BigEndian, true, Tiff.Deflate, Tiff.PredFloatingPoint, Tiff.Strips 7), imgF32Gray),
          (mkOpts (Tiff.BigEndian, true, Tiff.Lzw, Tiff.PredHorizontal, Tiff.Tiles {tileWidth = 16, tileHeight = 16}), imgRgb16)
        ])

      (* B. 24 Negative malformed & bomb TIFF cases (must raise Tiff.TiffError) *)
      val () = save ("x01_empty", bytesOf [])
      val () = save ("x02_trunc_hdr", bytesOf [0x49, 0x49, 42, 0, 8, 0, 0])
      val () = save ("x03_bad_endian", bytesOf [0x58, 0x58, 42, 0, 8, 0, 0, 0])
      val () = save ("x04_bad_magic", bytesOf [0x49, 0x49, 44, 0, 8, 0, 0, 0])
      val () = save ("x05_zero_ifd", bytesOf [0x49, 0x49, 42, 0, 0, 0, 0, 0])
      val () = save ("x06_oob_ifd", bytesOf [0x49, 0x49, 42, 0, 0x00, 0x00, 0x10, 0x00])
      val () = save ("x07_cyclic_ifd_self", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ])
      val () = save ("x08_cyclic_ifd_2cycle", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 14, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ])
      val () = save ("x09_cyclic_bigtiff", bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        16, 0, 0, 0, 0, 0, 0, 0
      ])
      val () = save ("x10_cyclic_exif_subifd", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        6, 0,
        0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, 86,0,0,0,
        0x69,0x87, 4,0, 1,0,0,0, 8,0,0,0,
        0, 0, 0, 0,
        0x42
      ])
      val () = save ("x11_old_jpeg6", buildSingleStripNeg (6, bytesOf [0xFF, 0xD8, 0xFF, 0xD9], 8))
      val () = save ("x12_missing_photo", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        2, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0, 0, 0, 0
      ])
      val () = save ("x13_missing_colormap", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 3,0,0,0,
        0, 0, 0, 0
      ])
      val () = save ("x14_unsup_comp99", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x03,0x01, 3,0, 1,0,0,0, 99,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0, 0, 0, 0
      ])
      val () = save ("x15_unsup_bps24", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 24,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0, 0, 0, 0
      ])
      val () = save ("x16_corrupt_deflate", buildSingleStripNeg (8, bytesOf [0x78, 0x9C, 0xFF, 0xFF], 8))
      val () = save ("x17_corrupt_lzw", buildSingleStripNeg (5, bytesOf [0x80, 0x7F, 0xFF, 0xFF], 8))
      val () = save ("x18_corrupt_packbits", buildSingleStripNeg (32773, bytesOf [0x05, 0x41], 8))
      val () = save ("x19_corrupt_ccitt", buildSingleStripNeg (4, bytesOf [0x00, 0x00, 0x00, 0x00], 1))
      val () = save ("bomb_dims", bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 0x00,0x00,0x01,0x00,
        0x01,0x01, 4,0, 1,0,0,0, 0x00,0x00,0x01,0x00,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0, 0, 0, 0
      ])
      val () = save ("bomb_pages", buildPageBomb 1030)
      val zlibBomb = Zlib.compress Deflate.Best (Word8Vector.tabulate (2000, fn _ => 0w65))
      val () = save ("bomb_zlib_strip", buildSingleStripNeg (8, zlibBomb, 8))
      val () = save ("bad_bigtiff_offsize", bytesOf [
        0x49, 0x49, 43, 0, 4, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0
      ])
      val () = save ("bad_bigtiff_u64_count", bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0, 0, 0, 0, 0, 0, 0, 0
      ])
    in
      ()
    end

  fun generateSelfTestCorpus (dir : string) : unit =
    let
      val () = emitRuneAndNegativeCorpus dir
      val () =
        if isExec "/usr/bin/python3" then
          let
            val genPy = joinPath (dir, ".gen_tiffsuite.py")
            val errLog = joinPath (dir, ".gen_tiffsuite.log")
            val () = writeTextFile (genPy, selfTestGenPy)
            val cmd = "/usr/bin/python3 " ^ shQuote genPy ^ " " ^ shQuote dir ^ " >" ^ shQuote errLog ^ " 2>&1"
            val st = OS.Process.system cmd
            val errOut = (readTextFile errLog) handle IO.Io _ => ""
            val () = (OS.FileSys.remove genPy handle OS.SysErr _ => ())
            val () = (OS.FileSys.remove errLog handle OS.SysErr _ => ())
          in
            if OS.Process.isSuccess st then ()
            else
              (print ("FAIL tiffconf: self-test corpus generator failed: " ^ errOut ^ "\n");
               Posix.Process.exit 0w1)
          end
        else ()
    in
      ()
    end

  (* ---- Core TIFF checks ---- *)

  type oracle_page = {
    pageIdx : int,
    width : int,
    height : int,
    photometric : int,
    compCode : int,
    bps : int,
    spp : int,
    sampleFormat : int,
    planar : bool,
    tiled : bool,
    orient : int,
    layout : string,
    alpha : string,
    rawBytes : Word8Vector.vector,
    rgbBytesOpt : Word8Vector.vector option
  }

  type oracle_item = {
    idx : int,
    path : string,
    bigTiff : bool,
    pages : oracle_page list
  }

  datatype file_result =
      NegOk
    | PosOk of oracle_item
    | FileFail of string

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
    in
      (ignore (Tiff.decodeDocument bytes);
       FileFail (path ^ ": negative TIFF unexpectedly decoded without TiffError"))
      handle Tiff.TiffError _ => NegOk
           | ex => FileFail (path ^ ": negative TIFF raised non-TiffError " ^ General.exnMessage ex)
    end
    handle ex => FileFail (path ^ ": failed to read file: " ^ General.exnMessage ex)

  fun canLosslessRoundTrip (info : Tiff.page_info, img : Image.t) : bool =
    #compression info <> Tiff.Jpeg
    andalso (case Image.layout img of
               Image.Float32x4 => true
             | Image.Float64x4 => true
             | Image.Indexed8 _ => true
             | _ => true)

  datatype pages_res =
      PagesOk of oracle_page list
    | PagesErr of string

  fun checkPositive (idx : int, path : string) : file_result =
    (let
       val bytes = readBytesFile path
       val hdrs = Tiff.inspectHeaders bytes
       val doc = Tiff.decodeDocument bytes
       val pages = #pages doc
       val nH = Vector.length hdrs
       val nP = Vector.length pages
     in
       if nH <> nP orelse nP < 1 then
         FileFail (path ^ ": inspectHeaders page count disagrees with decodeDocument")
       else
         let
           fun checkPage (pIdx : int, acc : oracle_page list) : pages_res =
             if pIdx >= nP then PagesOk (List.rev acc)
             else
               let
                 val h = Vector.sub (hdrs, pIdx)
                 val pg = Vector.sub (pages, pIdx)
                 val info = #info pg
                 val img = #image pg
               in
                 if #width h <> #width info orelse #height h <> #height info
                    orelse #photometric h <> #photometric info
                    orelse #compression h <> #compression info
                    orelse #samplesPerPixel h <> #samplesPerPixel info
                    orelse #planar h <> #planar info
                    orelse #tiled h <> #tiled info then
                   PagesErr (path ^ " page " ^ Int.toString pIdx ^ ": inspectHeaders disagrees with decodeDocument")
                 else if Image.width img <> #width info orelse Image.height img <> #height info then
                   PagesErr (path ^ " page " ^ Int.toString pIdx ^ ": decoded dimensions disagree with IFD")
                 else
                   let
                     val rtErrOpt =
                       if not (canLosslessRoundTrip (info, img)) then
                         let
                           val rtBytes = Tiff.encodeWith Tiff.defaultEncodeOptions img
                           val rtImg = Tiff.decode rtBytes
                         in
                           if Image.width rtImg <> Image.width img orelse Image.height rtImg <> Image.height img then
                             SOME (path ^ " page " ^ Int.toString pIdx ^ ": round-trip dimensions mismatch")
                           else NONE
                         end
                       else
                         let
                           val rtBytes = Tiff.encodeWith Tiff.defaultEncodeOptions img
                           val rtImg = Tiff.decode rtBytes
                         in
                           if Image.width rtImg <> Image.width img orelse Image.height rtImg <> Image.height img then
                             SOME (path ^ " page " ^ Int.toString pIdx ^ ": round-trip dimensions mismatch")
                           else if not (vecEqual (Image.toCompactBytes img, Image.toCompactBytes rtImg)) then
                             SOME (path ^ " page " ^ Int.toString pIdx ^ ": round-trip toCompactBytes mismatch")
                           else NONE
                         end
                   in
                     case rtErrOpt of
                       SOME msg => PagesErr msg
                     | NONE =>
                         let
                           val bps0 = if Vector.length (#bitsPerSample info) > 0
                                      then Vector.sub (#bitsPerSample info, 0) else 8
                           val rgbOpt =
                             case Image.layout img of
                               Image.Indexed8 _ =>
                                 SOME (Image.toCompactBytes
                                   (ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} img))
                             | _ => NONE
                           val opage : oracle_page = {
                             pageIdx = pIdx,
                             width = #width info,
                             height = #height info,
                             photometric = #photometric info,
                             compCode = compToCode (#compression info),
                             bps = bps0,
                             spp = #samplesPerPixel info,
                             sampleFormat = #sampleFormat info,
                             planar = #planar info,
                             tiled = #tiled info,
                             orient = getOpt (#orientation info, 1),
                             layout = layoutTag (Image.layout img),
                             alpha = alphaTag (Image.alphaMode img),
                             rawBytes = Image.toCompactBytes img,
                             rgbBytesOpt = rgbOpt
                           }
                         in
                           checkPage (pIdx + 1, opage :: acc)
                         end
                   end
               end
         in
           case checkPage (0, []) of
             PagesErr msg => FileFail msg
           | PagesOk opages =>
               PosOk {idx = idx, path = path, bigTiff = #bigTiff doc, pages = opages}
         end
     end)
    handle Tiff.TiffError {message, ...} => FileFail (path ^ ": TiffError: " ^ message)
         | Image.ImageError {message, ...} => FileFail (path ^ ": ImageError: " ^ message)
         | Icc.IccError {message, ...} => FileFail (path ^ ": IccError: " ^ message)
         | Exif.ExifError {message, ...} => FileFail (path ^ ": ExifError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- Batched differential oracle: LibTIFF 4.5.1 + Pillow 10.2.0 + ImageMagick Q16 ---- *)

  fun hasOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      OS.Process.isSuccess (OS.Process.system
        "/usr/bin/python3 -c 'import ctypes, PIL.Image; ctypes.CDLL(\"libtiff.so.6\")' >/dev/null 2>&1")

  val oracleCheckPy : string = String.concatWith "\n" [
    "import ctypes, os, struct, subprocess, sys",
    "from PIL import Image",
    "",
    "libtiff = ctypes.CDLL('libtiff.so.6')",
    "libtiff.TIFFOpen.argtypes = [ctypes.c_char_p, ctypes.c_char_p]",
    "libtiff.TIFFOpen.restype = ctypes.c_void_p",
    "libtiff.TIFFClose.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFSetDirectory.argtypes = [ctypes.c_void_p, ctypes.c_uint16]",
    "libtiff.TIFFSetDirectory.restype = ctypes.c_int",
    "libtiff.TIFFNumberOfStrips.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFNumberOfStrips.restype = ctypes.c_uint32",
    "libtiff.TIFFStripSize.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFStripSize.restype = ctypes.c_ssize_t",
    "libtiff.TIFFReadEncodedStrip.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]",
    "libtiff.TIFFReadEncodedStrip.restype = ctypes.c_ssize_t",
    "libtiff.TIFFNumberOfTiles.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFNumberOfTiles.restype = ctypes.c_uint32",
    "libtiff.TIFFTileSize.argtypes = [ctypes.c_void_p]",
    "libtiff.TIFFTileSize.restype = ctypes.c_ssize_t",
    "libtiff.TIFFReadEncodedTile.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_ssize_t]",
    "libtiff.TIFFReadEncodedTile.restype = ctypes.c_ssize_t",
    "libtiff.TIFFReadRGBAImageOriented.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_int, ctypes.c_int]",
    "libtiff.TIFFReadRGBAImageOriented.restype = ctypes.c_int",
    "def get_u32(t, tag, default=0):",
    "    v = ctypes.c_uint32(default)",
    "    if libtiff.TIFFGetField(ctypes.c_void_p(t), ctypes.c_uint32(tag), ctypes.byref(v)) == 1:",
    "        return v.value",
    "    return default",
    "",
    "HAS_CONVERT = os.access('/usr/bin/convert', os.X_OK)",
    "",
    "def unpack_subbyte_rows(buf, w, h, bps, spp):",
    "    row_bytes = (w * spp * bps + 7) // 8",
    "    mask = (1 << bps) - 1",
    "    scale = 255 // mask",
    "    out = bytearray(w * h * spp)",
    "    oi = 0",
    "    for y in range(h):",
    "        base = y * row_bytes",
    "        bitpos = 0",
    "        for _ in range(w * spp):",
    "            b = buf[base + (bitpos >> 3)]",
    "            sh = 8 - bps - (bitpos & 7)",
    "            val = (b >> sh) & mask",
    "            out[oi] = val * scale",
    "            oi += 1",
    "            bitpos += bps",
    "    return bytes(out)",
    "",
    "def read_libtiff_raw(t, w, h, bps, spp, planar, tiled):",
    "    if not tiled:",
    "        ns = libtiff.TIFFNumberOfStrips(t)",
    "        ss = libtiff.TIFFStripSize(t)",
    "        if not planar:",
    "            out = bytearray()",
    "            for s in range(ns):",
    "                buf = ctypes.create_string_buffer(ss)",
    "                n = libtiff.TIFFReadEncodedStrip(t, s, buf, ss)",
    "                assert n > 0, f'TIFFReadEncodedStrip failed strip {s}'",
    "                out.extend(buf.raw[:n])",
    "            return bytes(out)",
    "        else:",
    "            per = ns // spp",
    "            planes = []",
    "            for c in range(spp):",
    "                pl = bytearray()",
    "                for s in range(per):",
    "                    buf = ctypes.create_string_buffer(ss)",
    "                    n = libtiff.TIFFReadEncodedStrip(t, c * per + s, buf, ss)",
    "                    assert n > 0, f'TIFFReadEncodedStrip planar failed c={c} s={s}'",
    "                    pl.extend(buf.raw[:n])",
    "                planes.append(bytes(pl))",
    "            if bps < 8:",
    "                unpacked = [unpack_subbyte_rows(pl, w, h, bps, 1) for pl in planes]",
    "                out = bytearray(w * h * spp)",
    "                for i in range(w * h):",
    "                    for c in range(spp):",
    "                        out[i * spp + c] = unpacked[c][i]",
    "                return bytes(out)",
    "            bpc = bps // 8",
    "            out = bytearray(w * h * spp * bpc)",
    "            for i in range(w * h):",
    "                for c in range(spp):",
    "                    src = i * bpc",
    "                    dst = (i * spp + c) * bpc",
    "                    out[dst:dst+bpc] = planes[c][src:src+bpc]",
    "            return bytes(out)",
    "    else:",
    "        tw = get_u32(t, 322)",
    "        th = get_u32(t, 323)",
    "        ts = libtiff.TIFFTileSize(t)",
    "        nx = (w + tw - 1) // tw",
    "        ny = (h + th - 1) // th",
    "        bpc = bps // 8",
    "        if not planar:",
    "            bpp = bpc * spp",
    "            out = bytearray(w * h * bpp)",
    "            tidx = 0",
    "            for ty in range(ny):",
    "                for tx in range(nx):",
    "                    buf = ctypes.create_string_buffer(ts)",
    "                    n = libtiff.TIFFReadEncodedTile(t, tidx, buf, ts)",
    "                    assert n > 0, f'TIFFReadEncodedTile failed tile {tidx}'",
    "                    raw = buf.raw[:n]",
    "                    for dy in range(th):",
    "                        y = ty * th + dy",
    "                        if y >= h: break",
    "                        for dx in range(tw):",
    "                            x = tx * tw + dx",
    "                            if x >= w: break",
    "                            src = (dy * tw + dx) * bpp",
    "                            dst = (y * w + x) * bpp",
    "                            out[dst:dst+bpp] = raw[src:src+bpp]",
    "                    tidx += 1",
    "            return bytes(out)",
    "        else:",
    "            out = bytearray(w * h * spp * bpc)",
    "            tidx = 0",
    "            for c in range(spp):",
    "                for ty in range(ny):",
    "                    for tx in range(nx):",
    "                        buf = ctypes.create_string_buffer(ts)",
    "                        n = libtiff.TIFFReadEncodedTile(t, tidx, buf, ts)",
    "                        assert n > 0, f'TIFFReadEncodedTile planar failed tile {tidx}'",
    "                        raw = buf.raw[:n]",
    "                        for dy in range(th):",
    "                            y = ty * th + dy",
    "                            if y >= h: break",
    "                            for dx in range(tw):",
    "                                x = tx * tw + dx",
    "                                if x >= w: break",
    "                                src = (dy * tw + dx) * bpc",
    "                                dst = ((y * w + x) * spp + c) * bpc",
    "                                out[dst:dst+bpc] = raw[src:src+bpc]",
    "                        tidx += 1",
    "            return bytes(out)",
    "",
    "def to_rune_canonical(raw, w, h, photo, bps, spp, sf, planar):",
    "    if bps < 8:",
    "        if not planar:",
    "            raw = unpack_subbyte_rows(raw, w, h, bps, spp)",
    "        if photo == 0:",
    "            out = bytearray(raw)",
    "            for i in range(w * h):",
    "                out[i * spp] = 255 - out[i * spp]",
    "            return bytes(out)",
    "        return raw",
    "    if sf == 3 and bps == 32:",
    "        vals = struct.unpack(f'<{w*h*spp}f', raw[:w*h*spp*4])",
    "        out = bytearray(w * h * 16)",
    "        for i in range(w * h):",
    "            base = i * spp",
    "            if spp == 1:",
    "                g = vals[base]",
    "                struct.pack_into('<ffff', out, i * 16, g, g, g, 1.0)",
    "            elif spp == 2:",
    "                g, a = vals[base], vals[base+1]",
    "                struct.pack_into('<ffff', out, i * 16, g, g, g, a)",
    "            elif spp == 3:",
    "                struct.pack_into('<ffff', out, i * 16, vals[base], vals[base+1], vals[base+2], 1.0)",
    "            else:",
    "                struct.pack_into('<ffff', out, i * 16, vals[base], vals[base+1], vals[base+2], vals[base+3])",
    "        return bytes(out)",
    "    if sf == 3 and bps == 64:",
    "        vals = struct.unpack(f'<{w*h*spp}d', raw[:w*h*spp*8])",
    "        out = bytearray(w * h * 32)",
    "        for i in range(w * h):",
    "            base = i * spp",
    "            if spp == 1:",
    "                g = vals[base]",
    "                struct.pack_into('<dddd', out, i * 32, g, g, g, 1.0)",
    "            elif spp == 2:",
    "                g, a = vals[base], vals[base+1]",
    "                struct.pack_into('<dddd', out, i * 32, g, g, g, a)",
    "            elif spp == 3:",
    "                struct.pack_into('<dddd', out, i * 32, vals[base], vals[base+1], vals[base+2], 1.0)",
    "            else:",
    "                struct.pack_into('<dddd', out, i * 32, vals[base], vals[base+1], vals[base+2], vals[base+3])",
    "        return bytes(out)",
    "    if bps == 8 and (photo == 8 or photo == 9):",
    "        out = bytearray(w * h * 16)",
    "        for i in range(w * h):",
    "            L = raw[i * spp] * (100.0 / 255.0)",
    "            a_raw = raw[i * spp + 1]",
    "            b_raw = raw[i * spp + 2]",
    "            if photo == 8:",
    "                a = a_raw - 256 if a_raw >= 128 else a_raw",
    "                b = b_raw - 256 if b_raw >= 128 else b_raw",
    "            else:",
    "                a = a_raw - 128",
    "                b = b_raw - 128",
    "            struct.pack_into('<ffff', out, i * 16, L, float(a), float(b), 1.0)",
    "        return bytes(out)",
    "    if bps == 8:",
    "        out = bytearray(raw[:w*h*spp])",
    "        if sf == 2:",
    "            for i in range(len(out)): out[i] ^= 0x80",
    "        if photo == 0:",
    "            for i in range(w * h): out[i * spp] = 255 - out[i * spp]",
    "        return bytes(out)",
    "    if bps == 16:",
    "        raw = raw[:w*h*spp*2]",
    "        if photo == 0:",
    "            vals = list(struct.unpack(f'<{w*h*spp}H', raw))",
    "            for i in range(w * h): vals[i * spp] = 65535 - vals[i * spp]",
    "            return struct.pack(f'<{w*h*spp}H', *vals)",
    "        return raw",
    "    if bps == 32 and sf == 1:",
    "        vals = struct.unpack(f'<{w*h*spp}I', raw[:w*h*spp*4])",
    "        return struct.pack(f'<{w*h*spp}H', *[v >> 16 for v in vals])",
    "    return raw",
    "",
    "def check_page(path, big_tiff, pIdx, w, h, photo, comp, bps, spp, sf, planar, tiled, orient, layout, alpha, rune_raw, rune_rgb, check_im):",
    "    # 1. Tech Note #2 JPEG-in-TIFF: verify via Pillow (libtiff + libjpeg-turbo) within +/-1",
    "    if comp == 7:",
    "        im = Image.open(path)",
    "        if pIdx > 0: im.seek(pIdx)",
    "        im.load()",
    "        got = im.tobytes()",
    "        if len(got) != len(rune_raw):",
    "            return f'JPEG length mismatch ({len(got)} vs {len(rune_raw)})'",
    "        md = max((abs(a - b) for a, b in zip(got, rune_raw)), default=0)",
    "        if md > 1:",
    "            return f'JPEG max diff {md} > 1'",
    "        return None",
    "    # 2. YCbCr (Photometric=6): verify via LibTIFF TIFFReadRGBAImageOriented",
    "    if photo == 6:",
    "        t = libtiff.TIFFOpen(path.encode(), b'r')",
    "        if not t: return 'TIFFOpen failed'",
    "        try:",
    "            if pIdx > 0 and libtiff.TIFFSetDirectory(t, pIdx) == 0:",
    "                return f'TIFFSetDirectory {pIdx} failed'",
    "            abgr = (ctypes.c_uint32 * (w * h))()",
    "            rc = libtiff.TIFFReadRGBAImageOriented(t, w, h, abgr, 1, 0)",
    "            if rc == 0: return 'TIFFReadRGBAImageOriented failed'",
    "            rgb = bytearray(w * h * 3)",
    "            for i, v in enumerate(abgr):",
    "                rgb[i*3] = v & 0xFF",
    "                rgb[i*3+1] = (v >> 8) & 0xFF",
    "                rgb[i*3+2] = (v >> 16) & 0xFF",
    "            md = max((abs(a - b) for a, b in zip(rgb, rune_raw)), default=0)",
    "            if md > 1: return f'YCbCr max diff {md} > 1'",
    "            return None",
    "        finally:",
    "            libtiff.TIFFClose(t)",
    "    # 3. Direct LibTIFF 4.5.1 strip/tile decode -> 0-bit exact parity!",
    "    t = libtiff.TIFFOpen(path.encode(), b'r')",
    "    if not t: return 'TIFFOpen failed'",
    "    try:",
    "        if pIdx > 0 and libtiff.TIFFSetDirectory(t, pIdx) == 0:",
    "            return f'TIFFSetDirectory {pIdx} failed'",
    "        lt_raw = read_libtiff_raw(t, w, h, bps, spp, planar, tiled)",
    "    finally:",
    "        libtiff.TIFFClose(t)",
    "    exp = to_rune_canonical(lt_raw, w, h, photo, bps, spp, sf, planar)",
    "    if exp != rune_raw:",
    "        return f'LibTIFF 0-bit mismatch (len {len(exp)} vs {len(rune_raw)})'",
    "    # 4. Pillow 10.2.0 cross-check on Classic TIFF 8-bit/bilevel/palette/CMYK pages",
    "    if (not big_tiff) and bps in (1, 8) and sf == 1 and photo in (0, 1, 2, 3, 5) and alpha != 'Premultiplied' and not (bps == 8 and photo == 0 and spp == 2):",
    "        im = Image.open(path)",
    "        if pIdx > 0: im.seek(pIdx)",
    "        im.load()",
    "        if orient == 6:",
    "            im = im.transpose(Image.ROTATE_90)",
    "        if photo == 3 and rune_rgb is not None:",
    "            if im.convert('RGB').tobytes() != rune_rgb:",
    "                return 'Pillow Palette RGB mismatch'",
    "        elif bps == 1:",
    "            if im.convert('L').tobytes() != rune_raw:",
    "                return 'Pillow 1-bit bilevel mismatch'",
    "        elif photo in (1, 2, 5) and im.mode in ('L', 'LA', 'RGB', 'RGBA', 'CMYK'):",
    "            if im.tobytes() != rune_raw:",
    "                return f'Pillow {im.mode} mismatch'",
    "    # 5. ImageMagick Q16 cross-check on selected 16-bit & BigTIFF pages",
    "    if check_im and HAS_CONVERT and bps in (8, 16) and sf == 1 and pIdx == 0:",
    "        fmt_map = {'Gray8': 'gray', 'Rgb8': 'rgb', 'Rgba8': 'rgba', 'Cmyk8': 'cmyk',",
    "                   'Gray16': 'gray', 'Rgb16': 'rgb', 'Rgba16': 'rgba', 'Cmyk16': 'cmyk'}",
    "        fmt = fmt_map.get(layout)",
    "        if fmt and alpha != 'Premultiplied':",
    "            r = subprocess.run(['/usr/bin/convert', path, '-depth', str(bps), '-endian', 'LSB', fmt + ':-'], capture_output=True)",
    "            if r.returncode != 0:",
    "                return f'ImageMagick convert failed: {r.stderr.decode(errors=\"ignore\")}'",
    "            if r.stdout != rune_raw:",
    "                return f'ImageMagick Q16 0-bit mismatch ({len(r.stdout)} vs {len(rune_raw)})'",
    "    return None",
    "",
    "manifest_path, out_path = sys.argv[1], sys.argv[2]",
    "file_err = {}",
    "seen_ids = set()",
    "im_checked = 0",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "    for line in mf:",
    "        line = line.rstrip('\\r\\n')",
    "        if not line: continue",
    "        cols = line.split('\\t')",
    "        idx = cols[0]",
    "        seen_ids.add(idx)",
    "        if idx in file_err: continue",
    "        path, big_s, pIdx_s, w_s, h_s, photo_s, comp_s, bps_s, spp_s, sf_s, pl_s, ti_s, ori_s, lay, alp, raw_p, rgb_p = cols[1:]",
    "        big_tiff = (big_s == '1')",
    "        check_im = False",
    "        if (int(bps_s) == 16 or big_tiff) and int(sf_s) == 1 and int(pIdx_s) == 0 and im_checked < 12 and alp != 'Premultiplied':",
    "            check_im = True",
    "            im_checked += 1",
    "        try:",
    "            rune_raw = open(raw_p, 'rb').read()",
    "            rune_rgb = open(rgb_p, 'rb').read() if rgb_p != '-' else None",
    "            err = check_page(path, big_tiff, int(pIdx_s), int(w_s), int(h_s), int(photo_s), int(comp_s),",
    "                             int(bps_s), int(spp_s), int(sf_s), pl_s == '1', ti_s == '1',",
    "                             int(ori_s), lay, alp, rune_raw, rune_rgb, check_im)",
    "            if err is not None:",
    "                file_err[idx] = f'page {pIdx_s}: {err}'",
    "        except Exception as e:",
    "            file_err[idx] = f'page {pIdx_s}: exception {e}'",
    "",
    "out_lines = []",
    "for idx in sorted(seen_ids, key=lambda s: int(s)):",
    "    if idx in file_err:",
    "        out_lines.append(idx + '\\tFAIL\\t' + file_err[idx].replace('\\t', ' ').replace('\\n', ' '))",
    "    else:",
    "        out_lines.append(idx + '\\tPASS\\tok')",
    "with open(out_path, 'w', encoding='utf-8') as of:",
    "    of.write('\\n'.join(out_lines) + ('\\n' if out_lines else ''))",
    ""
  ]

  fun runOracleChecks (items : oracle_item list) : (int * string * string) list =
    withTempDir "tiffconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_tiff.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val errLog = joinPath (dir, "ora.log")
        val () = writeTextFile (scriptPath, oracleCheckPy)
        val linesRev = ref ([] : string list)
        val () =
          List.app (fn it =>
            let val idStr = Int.toString (#idx it)
            in
              List.app (fn pg =>
                let
                  val pStr = Int.toString (#pageIdx pg)
                  val rawPath = joinPath (dir, "px_" ^ idStr ^ "_" ^ pStr ^ ".raw")
                  val () = writeBytesFile (rawPath, #rawBytes pg)
                  val rgbPath =
                    case #rgbBytesOpt pg of
                      NONE => "-"
                    | SOME v =>
                        let val p = joinPath (dir, "rgb_" ^ idStr ^ "_" ^ pStr ^ ".raw")
                        in writeBytesFile (p, v); p end
                  val row = String.concatWith "\t" [
                    idStr, #path it,
                    if #bigTiff it then "1" else "0",
                    pStr,
                    Int.toString (#width pg), Int.toString (#height pg),
                    Int.toString (#photometric pg), Int.toString (#compCode pg),
                    Int.toString (#bps pg), Int.toString (#spp pg),
                    Int.toString (#sampleFormat pg),
                    if #planar pg then "1" else "0",
                    if #tiled pg then "1" else "0",
                    Int.toString (#orient pg),
                    #layout pg, #alpha pg, rawPath, rgbPath
                  ]
                in
                  linesRev := row :: !linesRev
                end) (#pages it)
            end) items
        val () = writeTextFile (manifestPath, String.concatWith "\n" (List.rev (!linesRev)) ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >" ^ shQuote errLog ^ " 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          let val errMsg = trim ((readTextFile errLog) handle IO.Io _ => "non-zero exit")
          in List.map (fn it => (#idx it, "FAIL", "tiff oracle helper failed: " ^ errMsg)) items end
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

  fun runOnDir (dir : string, oracleEnabled : bool, verbose : bool,
                filterOpt : string option, maxPrint : int) : bool =
    let
      val files0 = collectTiffFiles dir
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print ("FAIL tiffconf: no .tif or .tiff files found in " ^ dir ^ "\n");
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
                    else checkPositive (idx, p)
                in
                  case res of
                    NegOk =>
                      (if verbose then print ("  PASS [neg] " ^ OS.Path.file p ^ "\n") else ();
                       passN := !passN + 1)
                  | PosOk item =>
                      if oracleEnabled then
                        posForOracleRev := item :: !posForOracleRev
                      else
                        (if verbose then print ("  PASS [pos] " ^ OS.Path.file p ^ "\n") else ();
                         passN := !passN + 1)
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
                      SOME ("PASS", _) =>
                        (if verbose then print ("  PASS [oracle] " ^ OS.Path.file (#path item) ^ "\n") else ();
                         passN := !passN + 1)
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
                (print "INFO tiffconf: --oracle-check skipped (python3/libtiff.so.6/PIL unavailable)\n";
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
          print (status ^ " tiffconf: " ^ Int.toString (!passN) ^ " pass, "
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
      val verboseRef = ref false
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      fun parse [] = ()
        | parse ("--self-test" :: rest) = (selfTestRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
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
              (print ("FAIL tiffconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnDir (dir, !oracleRef, !verboseRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "tiffconf" (fn dir =>
              (generateSelfTestCorpus dir;
               runOnDir (dir, !oracleRef, !verboseRef, !filterRef, !maxPrintRef)))
    in
      if ok then () else Posix.Process.exit 0w1
    end
end
