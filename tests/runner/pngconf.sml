(* Pure-SML W3C PNG Third Edition & PngSuite Conformance Test Suite runner
   supporting external directories (Willem van Schaik PngSuite, W3C WPT png/)
   and a self-contained ~195-file PngSuite + PNG-3/APNG conformance corpus
   with batched libpng 1.6.43 / Pillow / ImageMagick Q16 / pngfix differential
   verification (docs/plans/lib/image.md, M9). *)
structure PngConfRunner : sig val run : string list -> unit end =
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

  fun isPngFileName (name : string) : bool =
    String.isSuffix ".png" (toLowerAscii name)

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

  fun collectPngFiles (root : string) : string list =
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
                else if isPngFileName name then accRev := full :: !accRev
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

  (* Convert any decoded PNG Image.t to canonical raw RGBA8 (for 8-bit/indexed)
     or RGBA16-LE (for 16-bit) WITHOUT any color-space gamma conversion, matching
     libpng low-level raw sample expansion bit-for-bit. *)
  fun is16BitLayout (lay : Image.pixel_layout) : bool =
    case lay of
      Image.Gray16 => true
    | Image.GrayAlpha16 => true
    | Image.Rgb16 => true
    | Image.Rgba16 => true
    | _ => false

  fun imageToCanonicalRgba (img : Image.t) : bool * Word8Vector.vector =
    let
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
    in
      if is16BitLayout lay then
        let
          val src = Image.toCompactBytes img
          val nPix = w * h
          val out = Word8Array.array (nPix * 8, 0w0)
          fun putU16 (off, lo, hi) = (
            Word8Array.update (out, off, lo);
            Word8Array.update (out, off + 1, hi)
          )
          fun loop i =
            if i >= nPix then ()
            else
              let val dst = i * 8
              in
                case lay of
                  Image.Gray16 =>
                    let
                      val lo = Word8Vector.sub (src, i * 2)
                      val hi = Word8Vector.sub (src, i * 2 + 1)
                    in
                      putU16 (dst, lo, hi);
                      putU16 (dst + 2, lo, hi);
                      putU16 (dst + 4, lo, hi);
                      putU16 (dst + 6, 0wxFF, 0wxFF);
                      loop (i + 1)
                    end
                | Image.GrayAlpha16 =>
                    let
                      val glo = Word8Vector.sub (src, i * 4)
                      val ghi = Word8Vector.sub (src, i * 4 + 1)
                      val alo = Word8Vector.sub (src, i * 4 + 2)
                      val ahi = Word8Vector.sub (src, i * 4 + 3)
                    in
                      putU16 (dst, glo, ghi);
                      putU16 (dst + 2, glo, ghi);
                      putU16 (dst + 4, glo, ghi);
                      putU16 (dst + 6, alo, ahi);
                      loop (i + 1)
                    end
                | Image.Rgb16 =>
                    let val s = i * 6
                    in
                      putU16 (dst, Word8Vector.sub (src, s), Word8Vector.sub (src, s + 1));
                      putU16 (dst + 2, Word8Vector.sub (src, s + 2), Word8Vector.sub (src, s + 3));
                      putU16 (dst + 4, Word8Vector.sub (src, s + 4), Word8Vector.sub (src, s + 5));
                      putU16 (dst + 6, 0wxFF, 0wxFF);
                      loop (i + 1)
                    end
                | Image.Rgba16 =>
                    let val s = i * 8
                    in
                      putU16 (dst, Word8Vector.sub (src, s), Word8Vector.sub (src, s + 1));
                      putU16 (dst + 2, Word8Vector.sub (src, s + 2), Word8Vector.sub (src, s + 3));
                      putU16 (dst + 4, Word8Vector.sub (src, s + 4), Word8Vector.sub (src, s + 5));
                      putU16 (dst + 6, Word8Vector.sub (src, s + 6), Word8Vector.sub (src, s + 7));
                      loop (i + 1)
                    end
                | _ => loop (i + 1)
              end
          val () = loop 0
        in
          (true, Word8Array.vector out)
        end
      else
        let
          val out = Word8Array.array (w * h * 4, 0w0)
          fun yLoop y =
            if y >= h then ()
            else
              let
                fun xLoop x =
                  if x >= w then ()
                  else
                    let
                      val (r, g, b, a) = Image.getRgba8 (img, x, y)
                      val dst = (y * w + x) * 4
                    in
                      Word8Array.update (out, dst, r);
                      Word8Array.update (out, dst + 1, g);
                      Word8Array.update (out, dst + 2, b);
                      Word8Array.update (out, dst + 3, a);
                      xLoop (x + 1)
                    end
              in
                xLoop 0; yLoop (y + 1)
              end
          val () = yLoop 0
        in
          (false, Word8Array.vector out)
        end
    end

  (* ---- Self-test corpus generator (~195 PngSuite + W3C PNG-3 + APNG + x*.png files) ---- *)

  val selfTestGenPy : string = String.concatWith "\n" [
    "import os, struct, sys, zlib",
    "try:",
    "    from PIL import Image, PngImagePlugin",
    "    HAS_PIL = True",
    "except Exception:",
    "    HAS_PIL = False",
    "",
    "out_dir = sys.argv[1]",
    "PNG_SIG = b'\\x89PNG\\r\\n\\x1a\\n'",
    "",
    "def chunk(tag, data, bad_crc=False):",
    "    crc = zlib.crc32(tag + data) & 0xFFFFFFFF",
    "    if bad_crc: crc ^= 0x12345678",
    "    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', crc)",
    "",
    "def paeth(a, b, c):",
    "    p = a + b - c",
    "    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)",
    "    if pa <= pb and pa <= pc: return a",
    "    if pb <= pc: return b",
    "    return c",
    "",
    "def filter_rows(raw_rows, bpp, mode=0):",
    "    out = bytearray()",
    "    prev = None",
    "    for idx, row in enumerate(raw_rows):",
    "        f = (idx % 5) if mode == 99 else mode",
    "        out.append(f)",
    "        n = len(row)",
    "        if f == 0:",
    "            out.extend(row)",
    "        elif f == 1:",
    "            for i in range(n):",
    "                a = row[i - bpp] if i >= bpp else 0",
    "                out.append((row[i] - a) & 0xFF)",
    "        elif f == 2:",
    "            for i in range(n):",
    "                b = prev[i] if prev is not None else 0",
    "                out.append((row[i] - b) & 0xFF)",
    "        elif f == 3:",
    "            for i in range(n):",
    "                a = row[i - bpp] if i >= bpp else 0",
    "                b = prev[i] if prev is not None else 0",
    "                out.append((row[i] - ((a + b) >> 1)) & 0xFF)",
    "        elif f == 4:",
    "            for i in range(n):",
    "                a = row[i - bpp] if i >= bpp else 0",
    "                b = prev[i] if prev is not None else 0",
    "                c = prev[i - bpp] if (prev is not None and i >= bpp) else 0",
    "                out.append((row[i] - paeth(a, b, c)) & 0xFF)",
    "        prev = row",
    "    return bytes(out)",
    "",
    "def pack_subbyte_row(vals, bd):",
    "    per_byte = 8 // bd",
    "    mask = (1 << bd) - 1",
    "    out = bytearray()",
    "    acc = 0",
    "    cnt = 0",
    "    for v in vals:",
    "        acc = (acc << bd) | (v & mask)",
    "        cnt += 1",
    "        if cnt == per_byte:",
    "            out.append(acc)",
    "            acc = 0",
    "            cnt = 0",
    "    if cnt > 0:",
    "        acc <<= (per_byte - cnt) * bd",
    "        out.append(acc)",
    "    return bytes(out)",
    "",
    "def make_pixel_grid(w, h, ct, bd, seed=1, pal_count=None):",
    "    grid = []",
    "    maxv = (1 << bd) - 1",
    "    for y in range(h):",
    "        row = []",
    "        for x in range(w):",
    "            if ct == 0:",
    "                v = (x * 7 + y * 13 + seed * 5 + (x * y)) % (maxv + 1)",
    "                if bd == 16: v = (x * 1373 + y * 2531 + seed * 997) & 0xFFFF",
    "                row.append((v,))",
    "            elif ct == 2:",
    "                if bd == 8:",
    "                    row.append(((x * 19 + seed * 7) & 0xFF, (y * 23 + seed * 11) & 0xFF, ((x + y) * 17 + seed) & 0xFF))",
    "                else:",
    "                    row.append(((x * 1709 + seed * 101) & 0xFFFF, (y * 2111 + seed * 203) & 0xFFFF, ((x + y) * 1423 + seed) & 0xFFFF))",
    "            elif ct == 3:",
    "                n_pal = pal_count if pal_count is not None else min(256, 1 << bd)",
    "                row.append(((x * 5 + y * 3 + seed) % n_pal,))",
    "            elif ct == 4:",
    "                if bd == 8:",
    "                    row.append(((x * 21 + y * 9 + seed) & 0xFF, (255 - ((x * 17 + y * 29) & 0xFF))))",
    "                else:",
    "                    row.append(((x * 1993 + y * 977 + seed) & 0xFFFF, (65535 - ((x * 1213 + y * 2411) & 0xFFFF))))",
    "            elif ct == 6:",
    "                if bd == 8:",
    "                    row.append(((x * 29 + seed) & 0xFF, (y * 31 + seed * 3) & 0xFF, ((x * 3 + y * 7) * 11) & 0xFF, (255 - ((x * 13 + y * 17) & 0xFF))))",
    "                else:",
    "                    row.append(((x * 2311 + seed) & 0xFFFF, (y * 2713 + seed * 5) & 0xFFFF, ((x + y) * 1871) & 0xFFFF, (65535 - ((x * 1109 + y * 1553) & 0xFFFF))))",
    "        grid.append(row)",
    "    return grid",
    "",
    "def pack_grid_rows(grid, ct, bd):",
    "    rows = []",
    "    for row in grid:",
    "        if bd < 8:",
    "            rows.append(pack_subbyte_row([p[0] for p in row], bd))",
    "        elif bd == 8:",
    "            b = bytearray()",
    "            for p in row: b.extend(p)",
    "            rows.append(bytes(b))",
    "        else:",
    "            b = bytearray()",
    "            for p in row:",
    "                for c in p: b.extend(struct.pack('>H', c))",
    "            rows.append(bytes(b))",
    "    return rows",
    "",
    "ADAM7 = [(0,8,0,8),(4,8,0,8),(0,4,4,8),(2,4,0,4),(0,2,2,4),(1,2,0,2),(0,1,1,2)]",
    "",
    "def encode_image_data(grid, w, h, ct, bd, interlace=0, fmode=0, zlevel=6):",
    "    chans = {0:1, 2:3, 3:1, 4:2, 6:4}[ct]",
    "    bpp = max(1, (chans * bd) // 8)",
    "    if interlace == 0:",
    "        filtered = filter_rows(pack_grid_rows(grid, ct, bd), bpp, fmode)",
    "    else:",
    "        parts = []",
    "        for x0, dx, y0, dy in ADAM7:",
    "            sub = []",
    "            for y in range(y0, h, dy):",
    "                sub.append([grid[y][x] for x in range(x0, w, dx)])",
    "            if sub and sub[0]:",
    "                parts.append(filter_rows(pack_grid_rows(sub, ct, bd), bpp, fmode))",
    "        filtered = b''.join(parts)",
    "    return zlib.compress(filtered, zlevel)",
    "",
    "def make_palette(bd, count=None):",
    "    n = count if count is not None else min(256, 1 << bd)",
    "    pal = bytearray()",
    "    for i in range(n):",
    "        pal.extend([(i * 53 + 17) & 0xFF, (i * 97 + 41) & 0xFF, (i * 151 + 73) & 0xFF])",
    "    return bytes(pal)",
    "",
    "def write_png(name, w, h, ct, bd, interlace=0, fmode=0, zlevel=6, pre_plte=None, post_plte=None, idat_split=None, seed=1, grid=None, pal_count=None):",
    "    if grid is None: grid = make_pixel_grid(w, h, ct, bd, seed, pal_count)",
    "    parts = [PNG_SIG, chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, bd, ct, 0, 0, interlace))]",
    "    if pre_plte: parts.extend(pre_plte)",
    "    if ct == 3: parts.append(chunk(b'PLTE', make_palette(bd, pal_count)))",
    "    if post_plte: parts.extend(post_plte)",
    "    zdata = encode_image_data(grid, w, h, ct, bd, interlace, fmode, zlevel)",
    "    if idat_split is None:",
    "        parts.append(chunk(b'IDAT', zdata))",
    "    elif idat_split == 1:",
    "        for i in range(len(zdata)): parts.append(chunk(b'IDAT', zdata[i:i+1]))",
    "    else:",
    "        step = max(1, (len(zdata) + idat_split - 1) // idat_split)",
    "        for i in range(0, len(zdata), step): parts.append(chunk(b'IDAT', zdata[i:i+step]))",
    "    parts.append(chunk(b'IEND', b''))",
    "    open(os.path.join(out_dir, name + '.png'), 'wb').write(b''.join(parts))",
    "",
    "# 1. All 15 legal (colorType, bitDepth) x {sequential, Adam7} = 30 files",
    "LEGAL = [",
    "    (0,1,'0g01'),(0,2,'0g02'),(0,4,'0g04'),(0,8,'0g08'),(0,16,'0g16'),",
    "    (2,8,'2c08'),(2,16,'2c16'),",
    "    (3,1,'3p01'),(3,2,'3p02'),(3,4,'3p04'),(3,8,'3p08'),",
    "    (4,8,'4a08'),(4,16,'4a16'),",
    "    (6,8,'6a08'),(6,16,'6a16'),",
    "]",
    "for i, (ct, bd, suf) in enumerate(LEGAL):",
    "    write_png('basn' + suf, 16, 16, ct, bd, interlace=0, fmode=0, seed=i+1)",
    "    write_png('basi' + suf, 16, 16, ct, bd, interlace=1, fmode=0, seed=i+17)",
    "",
    "# 2. Odd dimensions 1x1..37x19 sequential & Adam7 (36 files)",
    "ODD_DIMS = [",
    "    (1,1,0,1,'0g01'), (1,2,0,2,'0g02'), (2,1,0,4,'0g04'), (2,2,3,1,'3p01'),",
    "    (3,3,3,2,'3p02'), (3,5,3,4,'3p04'), (4,4,0,8,'0g08'), (5,7,2,8,'2c08'),",
    "    (6,6,3,8,'3p08'), (7,13,4,8,'4a08'), (8,8,6,8,'6a08'), (9,9,0,16,'0g16'),",
    "    (11,7,2,16,'2c16'), (15,15,4,16,'4a16'), (17,13,6,16,'6a16'),",
    "    (23,19,2,8,'2c08'), (31,17,6,8,'6a08'), (37,19,0,4,'0g04'),",
    "]",
    "for idx, (w, h, ct, bd, suf) in enumerate(ODD_DIMS):",
    "    num = f'{idx+1:02d}'",
    "    write_png(f's{num}n{suf}', w, h, ct, bd, interlace=0, fmode=0, seed=idx+31)",
    "    write_png(f's{num}i{suf}', w, h, ct, bd, interlace=1, fmode=0, seed=idx+51)",
    "",
    "# 3. All 5 scanline filters 0..4 + mixed per-row filters (22 files)",
    "for f in range(5):",
    "    write_png(f'f0{f}n0g08', 17, 13, 0, 8, fmode=f, seed=10+f)",
    "    write_png(f'f0{f}n2c08', 17, 13, 2, 8, fmode=f, seed=20+f)",
    "    write_png(f'f0{f}n6a08', 15, 11, 6, 8, fmode=f, seed=30+f)",
    "    write_png(f'f0{f}n2c16', 13, 9, 2, 16, fmode=f, seed=40+f)",
    "write_png('f99n0g04', 19, 15, 0, 4, fmode=99, seed=71)",
    "write_png('f99n6a16', 13, 11, 6, 16, fmode=99, seed=73)",
    "",
    "# 4. Transparency tRNS (8 files)",
    "g8 = make_pixel_grid(12, 10, 0, 8, seed=1); g8[0][0] = (42,); g8[3][5] = (42,)",
    "write_png('tp0n0g08', 12, 10, 0, 8, post_plte=[chunk(b'tRNS', struct.pack('>H', 42))], grid=g8)",
    "g4 = make_pixel_grid(13, 7, 0, 4, seed=2); g4[0][1] = (5,); g4[4][6] = (5,)",
    "write_png('tp0n0g04', 13, 7, 0, 4, post_plte=[chunk(b'tRNS', struct.pack('>H', 5))], grid=g4)",
    "g16 = make_pixel_grid(9, 7, 0, 16, seed=3); g16[1][2] = (12345,); g16[5][4] = (12345,)",
    "write_png('tp0n0g16', 9, 7, 0, 16, post_plte=[chunk(b'tRNS', struct.pack('>H', 12345))], grid=g16)",
    "c8 = make_pixel_grid(12, 8, 2, 8, seed=4); c8[0][0] = (10,20,30); c8[2][3] = (10,20,30)",
    "write_png('tp0n2c08', 12, 8, 2, 8, post_plte=[chunk(b'tRNS', struct.pack('>HHH', 10, 20, 30))], grid=c8)",
    "c16 = make_pixel_grid(9, 7, 2, 16, seed=5); c16[1][1] = (1000,2000,3000)",
    "write_png('tp0n2c16', 9, 7, 2, 16, post_plte=[chunk(b'tRNS', struct.pack('>HHH', 1000, 2000, 3000))], grid=c16)",
    "write_png('tp1n3p08', 12, 10, 3, 8, post_plte=[chunk(b'tRNS', bytes([0, 64, 128, 192, 255]))], pal_count=16, seed=6)",
    "write_png('tp1n3p04', 11, 9, 3, 4, post_plte=[chunk(b'tRNS', bytes([0, 100, 200]))], seed=7)",
    "write_png('tp1i3p08', 13, 9, 3, 8, interlace=1, post_plte=[chunk(b'tRNS', bytes([0, 80, 160, 240]))], pal_count=16, seed=8)",
    "",
    "# 5. Background bKGD (8 files)",
    "write_png('bgbn4a08', 12, 10, 4, 8, post_plte=[chunk(b'bKGD', struct.pack('>H', 0))], seed=9)",
    "write_png('bggn4a16', 10, 8, 4, 16, post_plte=[chunk(b'bKGD', struct.pack('>H', 32768))], seed=10)",
    "write_png('bgwn6a08', 12, 10, 6, 8, post_plte=[chunk(b'bKGD', struct.pack('>HHH', 255, 255, 255))], seed=11)",
    "write_png('bgyn6a16', 10, 8, 6, 16, post_plte=[chunk(b'bKGD', struct.pack('>HHH', 65535, 65535, 0))], seed=12)",
    "write_png('bgai4a08', 11, 9, 4, 8, interlace=1, post_plte=[chunk(b'bKGD', struct.pack('>H', 128))], seed=13)",
    "write_png('bgai4a16', 11, 9, 4, 16, interlace=1, post_plte=[chunk(b'bKGD', struct.pack('>H', 40000))], seed=14)",
    "write_png('bgan6a08', 12, 10, 6, 8, post_plte=[chunk(b'bKGD', struct.pack('>HHH', 10, 20, 30))], seed=15)",
    "write_png('bg3p08', 12, 10, 3, 8, post_plte=[chunk(b'bKGD', bytes([2]))], pal_count=16, seed=16)",
    "",
    "# 6. gAMA, cHRM, sRGB, iCCP v2 (14 files)",
    "for nm, ct, bd, gam in [('g03n0g16',0,16,35000),('g04n2c08',2,8,45000),('g05n3p04',3,4,55000),('g07n2c08',2,8,70000),('g10n2c08',2,8,100000),('g25n0g16',0,16,250000)]:",
    "    write_png(nm, 10, 8, ct, bd, pre_plte=[chunk(b'gAMA', struct.pack('>I', gam))], seed=gam % 97)",
    "chrm_srgb = struct.pack('>IIIIIIII', 31270, 32900, 64000, 33000, 30000, 60000, 15000, 6000)",
    "write_png('ccwn2c08', 10, 8, 2, 8, pre_plte=[chunk(b'gAMA', struct.pack('>I', 45455)), chunk(b'cHRM', chrm_srgb)], seed=21)",
    "write_png('ccwn3p08', 10, 8, 3, 8, pre_plte=[chunk(b'gAMA', struct.pack('>I', 45455)), chunk(b'cHRM', chrm_srgb)], pal_count=16, seed=22)",
    "for intent, (nm, ct) in enumerate([('cs0n2c08',2),('cs1n2c08',2),('cs2n6a08',6),('cs3n0g08',0)]):",
    "    write_png(nm, 10, 8, ct, 8, pre_plte=[chunk(b'sRGB', bytes([intent]))], seed=23+intent)",
    "if os.path.exists('/usr/share/color/icc/sRGB.icc'):",
    "    icc_b = open('/usr/share/color/icc/sRGB.icc', 'rb').read()",
    "    write_png('iccp_v2_srgb', 10, 8, 2, 8, pre_plte=[chunk(b'iCCP', b'sRGB v2\\x00\\x00' + zlib.compress(icc_b))], seed=27)",
    "if os.path.exists('/usr/share/color/icc/Gray.icc'):",
    "    icc_g = open('/usr/share/color/icc/Gray.icc', 'rb').read()",
    "    write_png('iccp_v2_gray', 10, 8, 0, 8, pre_plte=[chunk(b'iCCP', b'Gray v2\\x00\\x00' + zlib.compress(icc_g))], seed=28)",
    "",
    "# 7. pHYs, sBIT, tIME, tEXt/zTXt/iTXt (13 files)",
    "write_png('cdfn2c08', 8, 8, 2, 8, post_plte=[chunk(b'pHYs', struct.pack('>IIB', 1, 4, 0))], seed=29)",
    "write_png('cdhn2c08', 8, 8, 2, 8, post_plte=[chunk(b'pHYs', struct.pack('>IIB', 4, 1, 0))], seed=30)",
    "write_png('cdsn2c08', 8, 8, 2, 8, post_plte=[chunk(b'pHYs', struct.pack('>IIB', 1, 1, 0))], seed=31)",
    "write_png('cdun2c08', 8, 8, 2, 8, post_plte=[chunk(b'pHYs', struct.pack('>IIB', 3780, 3780, 1))], seed=32)",
    "write_png('cs3n2c16', 8, 8, 2, 16, pre_plte=[chunk(b'sBIT', bytes([13, 13, 13]))], seed=33)",
    "write_png('cs5n2c08', 8, 8, 2, 8, pre_plte=[chunk(b'sBIT', bytes([5, 5, 5]))], seed=34)",
    "write_png('cs8n3p08', 8, 8, 3, 8, pre_plte=[chunk(b'sBIT', bytes([8, 8, 8]))], pal_count=16, seed=35)",
    "write_png('cm7n0g04', 8, 8, 0, 4, post_plte=[chunk(b'tIME', struct.pack('>HBBBBB', 1970, 1, 1, 0, 0, 0))], seed=36)",
    "write_png('cm9n0g04', 8, 8, 0, 4, post_plte=[chunk(b'tIME', struct.pack('>HBBBBB', 2026, 12, 7, 18, 30, 45))], seed=37)",
    "write_png('ct1n0g04', 8, 8, 0, 4, post_plte=[chunk(b'tEXt', b'Title\\x00PngSuite Text Test')], seed=38)",
    "write_png('ctzn0g04', 8, 8, 0, 4, post_plte=[chunk(b'zTXt', b'Description\\x00\\x00' + zlib.compress(b'Compressed zTXt payload for PngSuite'))], seed=39)",
    "write_png('cten0g04', 8, 8, 0, 4, post_plte=[chunk(b'iTXt', b'Comment\\x00\\x00\\x00en\\x00Comment\\x00Plain iTXt UTF-8')], seed=40)",
    "write_png('ctfn0g04', 8, 8, 0, 4, post_plte=[chunk(b'iTXt', b'Disclaimer\\x00\\x01\\x00en\\x00Disclaimer\\x00' + zlib.compress(b'Compressed iTXt UTF-8 payload'))], seed=41)",
    "",
    "# 8. Chunk ordering / IDAT splits & ZLIB compression levels (8 files)",
    "write_png('oi1n0g16', 10, 10, 0, 16, idat_split=None, seed=42)",
    "write_png('oi2n2c16', 10, 10, 2, 16, idat_split=2, seed=43)",
    "write_png('oi4n2c16', 10, 10, 2, 16, idat_split=4, seed=44)",
    "write_png('oi9n2c16', 6, 6, 2, 16, idat_split=1, seed=45)",
    "for zl in (0, 3, 6, 9):",
    "    write_png(f'z0{zl}n2c08', 14, 10, 2, 8, zlevel=zl, seed=46+zl)",
    "",
    "# 9. Pillow-generated PNGs & APNG (5 files)",
    "if HAS_PIL:",
    "    im_rgb = Image.new('RGB', (15, 11))",
    "    im_rgb.putdata([((x*17)%256, (y*23)%256, ((x+y)*13)%256) for y in range(11) for x in range(15)])",
    "    im_rgb.save(os.path.join(out_dir, 'pil_rgb8.png'))",
    "    im_rgba = Image.new('RGBA', (13, 9))",
    "    im_rgba.putdata([((x*19)%256, (y*29)%256, 120, 255 - ((x*20)%200)) for y in range(9) for x in range(13)])",
    "    im_rgba.save(os.path.join(out_dir, 'pil_rgba8.png'))",
    "    im_l = Image.new('L', (11, 7))",
    "    im_l.putdata([((x*23 + y*11) % 256) for y in range(7) for x in range(11)])",
    "    im_l.save(os.path.join(out_dir, 'pil_gray8.png'))",
    "    im_p = Image.new('P', (10, 8))",
    "    im_p.putpalette([10,20,30, 200,40,60, 30,210,80, 40,60,230] + [0,0,0]*252)",
    "    im_p.putdata([(x + y) % 4 for y in range(8) for x in range(10)])",
    "    im_p.save(os.path.join(out_dir, 'pil_idx_trns.png'), transparency=b'\\x00\\x80\\xff\\xff')",
    "    pf0 = Image.new('RGBA', (8, 6), (40, 90, 140, 255))",
    "    pf1 = pf0.copy()",
    "    for yy in range(1, 5):",
    "        for xx in range(2, 6): pf1.putpixel((xx, yy), (210, 30, 20, 255))",
    "    pf2 = pf0.copy()",
    "    for yy in range(2, 5):",
    "        for xx in range(3, 7): pf2.putpixel((xx, yy), (20, 200, 90, 180))",
    "    pf0.save(os.path.join(out_dir, 'apng_pillow_3f.png'), save_all=True, append_images=[pf1, pf2], duration=[60, 100, 140], loop=2)",
    "",
    "# 10. APNG DisposeOp (0,1,2) x BlendOp (0,1) matrix + static fallback = 7 files",
    "def rgba_z(w, h, r, g, b, a):",
    "    row = bytes([0]) + bytes([r, g, b, a]) * w",
    "    return zlib.compress(row * h)",
    "def fctl(seq, w, h, x, y, dn, dd, disp, blend):",
    "    return chunk(b'fcTL', struct.pack('>IIIIIHHBB', seq, w, h, x, y, dn, dd, disp, blend))",
    "def fdat(seq, data):",
    "    return chunk(b'fdAT', struct.pack('>I', seq) + data)",
    "for disp in (0, 1, 2):",
    "    for blend in (0, 1):",
    "        parts = [",
    "            PNG_SIG,",
    "            chunk(b'IHDR', struct.pack('>IIBBBBB', 6, 6, 8, 6, 0, 0, 0)),",
    "            chunk(b'acTL', struct.pack('>II', 3, 0)),",
    "            fctl(0, 6, 6, 0, 0, 1, 10, 0, 0),",
    "            chunk(b'IDAT', rgba_z(6, 6, 80, 100, 120, 255)),",
    "            fctl(1, 4, 4, 1, 1, 1, 10, disp, blend),",
    "            fdat(2, rgba_z(4, 4, 220, 40, 30, 140)),",
    "            fctl(3, 2, 2, 2, 2, 1, 10, 0, blend),",
    "            fdat(4, rgba_z(2, 2, 20, 210, 60, 190)),",
    "            chunk(b'IEND', b''),",
    "        ]",
    "        open(os.path.join(out_dir, f'apng_disp{disp}_blend{blend}.png'), 'wb').write(b''.join(parts))",
    "# defaultIsFirstFrame = false (IDAT static fallback)",
    "apng_fb = b''.join([",
    "    PNG_SIG,",
    "    chunk(b'IHDR', struct.pack('>IIBBBBB', 4, 4, 8, 6, 0, 0, 0)),",
    "    chunk(b'acTL', struct.pack('>II', 2, 1)),",
    "    chunk(b'IDAT', rgba_z(4, 4, 255, 255, 0, 255)),",
    "    fctl(0, 2, 2, 1, 1, 1, 20, 2, 0),",
    "    fdat(1, rgba_z(2, 2, 255, 0, 0, 255)),",
    "    fctl(2, 2, 2, 0, 0, 1, 20, 0, 1),",
    "    fdat(3, rgba_z(2, 2, 0, 0, 255, 128)),",
    "    chunk(b'IEND', b''),",
    "])",
    "open(os.path.join(out_dir, 'apng_static_fallback.png'), 'wb').write(apng_fb)",
    "",
    "# 11. 33 x*.png negative conformance cases (must raise Png.PngError)",
    "ihdr1 = chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 0, 0, 0, 0))",
    "idat1 = chunk(b'IDAT', zlib.compress(b'\\x00\\x42'))",
    "iend1 = chunk(b'IEND', b'')",
    "def write_neg(name, data):",
    "    open(os.path.join(out_dir, name + '.png'), 'wb').write(data)",
    "write_neg('x00n0g01', b'')",
    "write_neg('xs1n0g01', b'\\x00PNG\\r\\n\\x1a\\n' + ihdr1 + idat1 + iend1)",
    "write_neg('xs2n0g01', b'\\x89PNG\\n\\x1a\\n' + ihdr1 + idat1 + iend1)",
    "write_neg('xs4n0g01', b'\\x89PNG\\r\\n\\x1a\\r\\n' + ihdr1 + idat1 + iend1)",
    "write_neg('xs7n0g01', b'\\x89PNG')",
    "write_neg('xcrn0g04', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 0, 0, 0, 0), bad_crc=True) + idat1 + iend1)",
    "write_neg('xcsn0g01', PNG_SIG + ihdr1 + chunk(b'IDAT', zlib.compress(b'\\x00\\x42'), bad_crc=True) + iend1)",
    "write_neg('xcen0g08', PNG_SIG + ihdr1 + idat1 + chunk(b'IEND', b'', bad_crc=True))",
    "write_neg('xhdn0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 0, 1, 8, 0, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xhdn0g09', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 0, 8, 0, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xhdn0g10', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 0x80000001, 1, 8, 0, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xc1n0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 1, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xc9n2c08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 9, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xd0n2c08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 0, 2, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xd3n2c08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 3, 2, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xd9n3p16', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 16, 3, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xd2n2c04', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 4, 2, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xd4n4a04', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 4, 4, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xcmn0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 0, 1, 0, 0)) + idat1 + iend1)",
    "write_neg('xfmn0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 0, 0, 1, 0)) + idat1 + iend1)",
    "write_neg('ximn0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 0, 0, 0, 2)) + idat1 + iend1)",
    "write_neg('xplm3p08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 3, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xplo3p04', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 4, 3, 0, 0, 0)) + chunk(b'PLTE', bytes(60)) + idat1 + iend1)",
    "write_neg('xplg0g08', PNG_SIG + ihdr1 + chunk(b'PLTE', bytes(9)) + idat1 + iend1)",
    "write_neg('xplb3p08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 3, 0, 0, 0)) + chunk(b'PLTE', bytes(5)) + idat1 + iend1)",
    "write_neg('xfln0g08', PNG_SIG + ihdr1 + chunk(b'IDAT', zlib.compress(b'\\x05\\x42')) + iend1)",
    "write_neg('xdtn0g01', PNG_SIG + ihdr1 + iend1)",
    "write_neg('xtrn0g08', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 4, 4, 8, 0, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(b'\\x00\\x01\\x02')) + iend1)",
    "write_neg('xzlb0g08', PNG_SIG + ihdr1 + chunk(b'IDAT', b'\\x78\\x9c\\xff\\xff\\x00') + iend1)",
    "write_neg('xunk0g08', PNG_SIG + ihdr1 + chunk(b'AbCd', b'1234') + idat1 + iend1)",
    "write_neg('xord0g08', PNG_SIG + ihdr1 + idat1 + chunk(b'tEXt', b'K\\x00V') + idat1 + iend1)",
    "write_neg('xapn_seq', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 2, 2, 8, 6, 0, 0, 0)) + chunk(b'acTL', struct.pack('>II', 2, 0)) + fctl(0, 2, 2, 0, 0, 1, 10, 0, 0) + chunk(b'IDAT', rgba_z(2, 2, 1, 2, 3, 255)) + fctl(2, 2, 2, 0, 0, 1, 10, 0, 0) + fdat(3, rgba_z(2, 2, 4, 5, 6, 255)) + iend1)",
    "write_neg('xapn_oob', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 2, 2, 8, 6, 0, 0, 0)) + chunk(b'acTL', struct.pack('>II', 2, 0)) + fctl(0, 2, 2, 0, 0, 1, 10, 0, 0) + chunk(b'IDAT', rgba_z(2, 2, 1, 2, 3, 255)) + fctl(1, 2, 2, 1, 0, 1, 10, 0, 0) + fdat(2, rgba_z(2, 2, 4, 5, 6, 255)) + iend1)",
    "write_neg('xbmb_ihdr', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 65535, 65535, 8, 6, 0, 0, 0)) + idat1 + iend1)",
    "write_neg('xbmb_zlib', PNG_SIG + ihdr1 + chunk(b'IDAT', zlib.compress(bytes(65536), 9)) + iend1)",
    "write_neg('xtrn_rgba', PNG_SIG + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 6, 0, 0, 0)) + chunk(b'tRNS', b'\\x00\\x00') + chunk(b'IDAT', rgba_z(1, 1, 1, 2, 3, 255)) + iend1)",
    ""
  ]

  fun makePatternImg (w, h, lay, cs, am, seed) =
    let
      val bpp = Image.bytesPerPixel lay
      val bytes =
        case lay of
          Image.Indexed8 pal =>
            let val nPal = Word8Vector.length pal div 4
            in Word8Vector.tabulate (w * h, fn i => Word8.fromInt ((i * 7 + seed) mod nPal)) end
        | _ =>
            Word8Vector.tabulate (w * h * bpp, fn i =>
              Word8.fromInt ((i * 37 + seed * 19 + (i div 13) * 11) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = lay,
        colorSpace = cs, alpha = am, bytes = bytes
      }
    end

  fun emitRunePng3Corpus (dir : string) : string list =
    let
      val emitted = ref ([] : string list)
      fun save (name : string, bytes : Word8Vector.vector) =
        let val p = joinPath (dir, name ^ ".png")
        in writeBytesFile (p, bytes); emitted := p :: !emitted end

      val defOpts = Png.defaultEncodeOptions
      val a7Opts : Png.encode_options = {
        compression = Deflate.Default, filter = Png.Adaptive,
        interlace = true, metadata = Png.defaultMetadata
      }

      val imgP3 = makePatternImg (12, 9, Image.Rgb8, Image.DisplayP3, Image.Opaque, 101)
      val () = save ("png3_cicp_p3", Png.encodeWith defOpts imgP3)

      val imgPq = makePatternImg (9, 7, Image.Rgba16, Image.Rec2100Pq, Image.Unassociated, 102)
      val exLe = Exif.set (Exif.setDpi (Exif.setOrientation (Exif.empty, 6), {x = 300.0, y = 300.0}),
                           {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneCam"})
      val hdrMeta : Png.metadata = {
        cicp = SOME {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
        iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
        mdcv = SOME {rx = 0.68, ry = 0.32, gx = 0.265, gy = 0.69,
                     bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.3290,
                     maxLuminance = 1000.0, minLuminance = 0.005},
        clli = SOME {maxCll = 1000.0, maxFall = 400.0},
        exif = SOME exLe,
        phys = SOME {xPerUnit = 3780, yPerUnit = 3780, meterUnit = true},
        time = SOME {year = 2026, month = 12, day = 7, hour = 19, minute = 0, second = 0},
        sbit = SOME {channels = Vector.fromList [16, 16, 16, 16]},
        background = SOME (Png.BgRgb (100, 200, 300)),
        trnsKey = NONE,
        texts = [
          {keyword = "Title", text = "Rune PNG-3 HDR PQ", compressed = false,
           languageTag = NONE, translatedKeyword = NONE},
          {keyword = "Software", text = "Rune PNG-3 Codec compressed payload",
           compressed = true, languageTag = NONE, translatedKeyword = NONE},
          {keyword = "Comment", text = "UTF-8 iTXt metadata", compressed = false,
           languageTag = SOME "en", translatedKeyword = SOME "Comment"}
        ],
        rawChunks = []
      }
      val () = save ("png3_cicp_pq_hdr",
        Png.encodeWith {compression = Deflate.Default, filter = Png.Adaptive,
                        interlace = false, metadata = hdrMeta} imgPq)

      val imgHlg = makePatternImg (8, 6, Image.Rgb16, Image.Rec2100Hlg, Image.Opaque, 103)
      val hlgMeta : Png.metadata = {
        cicp = SOME {primaries = 9, transfer = 18, matrix = 0, fullRange = true},
        iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
        mdcv = SOME {rx = 0.708, ry = 0.292, gx = 0.170, gy = 0.797,
                     bx = 0.131, by = 0.046, wx = 0.3127, wy = 0.3290,
                     maxLuminance = 4000.0, minLuminance = 0.001},
        clli = SOME {maxCll = 2000.0, maxFall = 500.0},
        exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = save ("png3_cicp_hlg_hdr",
        Png.encodeWith {compression = Deflate.Default, filter = Png.FilterPaeth,
                        interlace = false, metadata = hlgMeta} imgHlg)

      val imgLin = makePatternImg (7, 5, Image.Rgb16, Image.LinearSRgb, Image.Opaque, 104)
      val () = save ("png3_cicp_lin_srgb", Png.encodeWith defOpts imgLin)

      val imgExifLe = makePatternImg (8, 6, Image.Rgb8, Image.SRgb, Image.Opaque, 105)
      val exifLeMeta : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = SOME Icc.Perceptual, chrm = NONE, gamma = NONE,
        mdcv = NONE, clli = NONE, exif = SOME exLe, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = save ("png3_exif_le",
        Png.encodeWith {compression = Deflate.Default, filter = Png.Adaptive,
                        interlace = false, metadata = exifLeMeta} imgExifLe)

      val exBe = Exif.parse (Exif.toBytes Exif.BigEndian
        (Exif.set (Exif.setOrientation (Exif.empty, 8),
                   {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 19:00:00"})))
      val exifBeMeta : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = SOME Icc.RelativeColorimetric, chrm = NONE, gamma = NONE,
        mdcv = NONE, clli = NONE, exif = SOME exBe, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = save ("png3_exif_be",
        Png.encodeWith {compression = Deflate.Default, filter = Png.FilterSub,
                        interlace = false, metadata = exifBeMeta} imgExifLe)

      val imgIccpP3 = makePatternImg (9, 7, Image.Rgb8,
        Image.IccProfile {profile = Icc.displayP3Profile (), intent = Icc.Perceptual},
        Image.Opaque, 106)
      val () = save ("png3_iccp_v4_p3", Png.encodeWith defOpts imgIccpP3)

      val imgIccpAdobe = makePatternImg (9, 7, Image.Rgb16, Image.AdobeRgb1998, Image.Opaque, 107)
      val () = save ("png3_iccp_v4_adobe", Png.encodeWith defOpts imgIccpAdobe)

      val imgIccpGray = makePatternImg (9, 7, Image.Gray16,
        Image.IccProfile {profile = Icc.sgrayProfile (), intent = Icc.RelativeColorimetric},
        Image.Opaque, 108)
      val () = save ("png3_iccp_v4_sgray", Png.encodeWith defOpts imgIccpGray)

      (* PNG-3 precedence: both cICP (DisplayP3) and iCCP (sRGB) -> cICP wins *)
      val precMeta : Png.metadata = {
        cicp = SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true},
        iccp = SOME {name = "sRGB", profile = Icc.srgbProfile ()},
        srgbIntent = NONE, chrm = NONE, gamma = NONE, mdcv = NONE, clli = NONE,
        exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = save ("png3_precedence_cicp_over_iccp",
        Png.encodeWith {compression = Deflate.Default, filter = Png.Adaptive,
                        interlace = false, metadata = precMeta} imgP3)

      val imgA7 = makePatternImg (17, 13, Image.Rgba16, Image.SRgb, Image.Unassociated, 109)
      val () = save ("png3_adam7_rgba16", Png.encodeWith a7Opts imgA7)

      val palAlpha = Word8Vector.fromList [
        0w10,0w20,0w30,0w0, 0w200,0w50,0w10,0w128,
        0w40,0w180,0w90,0w200, 0w250,0w240,0w230,0w255
      ]
      val imgIdxA = makePatternImg (13, 9, Image.Indexed8 palAlpha, Image.SRgb, Image.Unassociated, 110)
      val () = save ("png3_indexed_alpha", Png.encodeWith defOpts imgIdxA)

      val rawMeta : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = SOME Icc.Perceptual, chrm = NONE, gamma = NONE,
        mdcv = NONE, clli = NONE, exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [],
        rawChunks = [{tag = "tEST", data = Byte.stringToBytes "RuneAncillaryPayload"}]
      }
      val () = save ("png3_raw_ancillary",
        Png.encodeWith {compression = Deflate.Default, filter = Png.Adaptive,
                        interlace = false, metadata = rawMeta} imgExifLe)

      (* Rune-emitted APNGs (8-bit trimmed, 8-bit full, 16-bit DisplayP3) *)
      val af0 = Image.tabulate {
        width = 10, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
      val af1 = Image.tabulate {
        width = 10, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) =>
          if x >= 2 andalso x <= 6 andalso y >= 1 andalso y <= 5 then (1.0, 0.2, 0.1, 0.75)
          else (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
      val af2 = Image.tabulate {
        width = 10, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) =>
          if x >= 4 andalso x <= 8 andalso y >= 3 andalso y <= 6 then (0.1, 0.9, 0.3, 1.0)
          else (Real.fromInt x / 9.0, Real.fromInt y / 7.0, 0.25, 1.0))
      val apngFrames8 = Vector.fromList [
        {delayNum = 1, delayDen = 10, image = af0},
        {delayNum = 1, delayDen = 5, image = af1},
        {delayNum = 3, delayDen = 10, image = af2}
      ]
      val () = save ("apng_rune_trimmed",
        Png.encodeAnimation defOpts {numPlays = 2, trimSubRects = true, frames = apngFrames8})
      val () = save ("apng_rune_full",
        Png.encodeAnimation defOpts {numPlays = 0, trimSubRects = false, frames = apngFrames8})

      val bf0 = Image.tabulate {
        width = 6, height = 4, layout = Image.Rgba16,
        colorSpace = Image.DisplayP3, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x / 5.0, Real.fromInt y / 3.0, 0.4, 1.0))
      val bf1 = Image.tabulate {
        width = 6, height = 4, layout = Image.Rgba16,
        colorSpace = Image.DisplayP3, alpha = Image.Unassociated
      } (fn (x, y) =>
          if x >= 1 andalso x <= 4 andalso y >= 1 andalso y <= 2 then (0.9, 0.2, 0.8, 0.5)
          else (Real.fromInt x / 5.0, Real.fromInt y / 3.0, 0.4, 1.0))
      val () = save ("apng_rune_16bit",
        Png.encodeAnimation defOpts {
          numPlays = 3, trimSubRects = true,
          frames = Vector.fromList [
            {delayNum = 1, delayDen = 30, image = bf0},
            {delayNum = 2, delayDen = 30, image = bf1}
          ]
        })
    in
      List.rev (!emitted)
    end

  fun generateSelfTestCorpus (dir : string) : string list =
    let
      val () =
        if isExec "/usr/bin/python3" then
          let
            val genPy = joinPath (dir, ".gen_pngsuite.py")
            val () = writeTextFile (genPy, selfTestGenPy)
            val cmd = "/usr/bin/python3 " ^ shQuote genPy ^ " " ^ shQuote dir ^ " >/dev/null 2>&1"
            val st = OS.Process.system cmd
            val () = (OS.FileSys.remove genPy handle OS.SysErr _ => ())
          in
            if OS.Process.isSuccess st then ()
            else
              (print "FAIL pngconf: self-test corpus generator exited non-zero\n";
               OS.Process.exit OS.Process.failure)
          end
        else ()
      val runeEmitted = emitRunePng3Corpus dir
    in
      runeEmitted
    end

  (* ---- Core PNG checks (negative + positive round-trip) ---- *)

  type oracle_item = {
    idx : int,
    path : string,
    is16 : bool,
    width : int,
    height : int,
    rgbaBytes : Word8Vector.vector,
    rtBytes : Word8Vector.vector,
    checkPngfix : bool,
    apngFrames8 : Word8Vector.vector list option
  }

  datatype file_result =
      NegOk
    | PosOk of oracle_item
    | FileFail of string

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
    in
      (ignore (Png.decodeDocument bytes);
       FileFail (path ^ ": negative PNG unexpectedly decoded without PngError"))
      handle Png.PngError _ => NegOk
           | ex => FileFail (path ^ ": negative PNG raised non-PngError " ^ General.exnMessage ex)
    end
    handle ex => FileFail (path ^ ": failed to read file: " ^ General.exnMessage ex)

  fun checkPositive (idx : int, path : string, isRuneEmitted : bool) : file_result =
    (let
       val bytes = readBytesFile path
       val hdr = Png.inspectHeader bytes
       val doc = Png.decodeDocument bytes
       val h2 = #header doc
       val img = #image doc
     in
       if #width hdr <> #width h2 orelse #height hdr <> #height h2
          orelse #bitDepth hdr <> #bitDepth h2 orelse #colorType hdr <> #colorType h2
          orelse #interlaced hdr <> #interlaced h2 then
         FileFail (path ^ ": inspectHeader disagrees with decodeDocument header")
       else if Image.width img <> #width hdr orelse Image.height img <> #height hdr then
         FileFail (path ^ ": decoded image dimensions disagree with IHDR")
       else
         let
           val (apngErrOpt, apngFrames8Opt) =
             case #animation doc of
               NONE => (NONE, NONE)
             | SOME anim =>
                 let
                   val coal = Png.coalesceAnimation doc
                   val nRaw = Vector.length (#frames anim)
                   val nCoal = Vector.length coal
                 in
                   if nRaw <> nCoal orelse nCoal < 1 then
                     (SOME (path ^ ": coalesceAnimation frame count mismatch"), NONE)
                   else
                     let
                       val dimsOk =
                         Vector.all (fn f =>
                           Image.width (#image f) = #width hdr
                           andalso Image.height (#image f) = #height hdr) coal
                     in
                       if not dimsOk then
                         (SOME (path ^ ": coalesced APNG frame dimensions mismatch"), NONE)
                       else
                         let
                           val fBytes =
                             List.tabulate (nCoal, fn i =>
                               #2 (imageToCanonicalRgba (#image (Vector.sub (coal, i)))))
                         in
                           (NONE, SOME fBytes)
                         end
                     end
                 end
         in
           case apngErrOpt of
             SOME msg => FileFail msg
           | NONE =>
               let
                 val rtBytes = Png.encodeWith Png.defaultEncodeOptions img
                 val rtImg = Png.decode rtBytes
               in
                 if Image.width rtImg <> Image.width img orelse Image.height rtImg <> Image.height img then
                   FileFail (path ^ ": round-trip dimensions changed")
                 else if not (vecEqual (Image.toCompactBytes img, Image.toCompactBytes rtImg)) then
                   FileFail (path ^ ": round-trip toCompactBytes mismatch")
                 else if ImageConvert.maxChannelDiff (img, rtImg) <> 0 then
                   FileFail (path ^ ": round-trip maxChannelDiff <> 0")
                 else
                   let
                     val (is16, rgbaBytes) = imageToCanonicalRgba img
                   in
                     PosOk {
                       idx = idx,
                       path = path,
                       is16 = is16,
                       width = Image.width img,
                       height = Image.height img,
                       rgbaBytes = rgbaBytes,
                       rtBytes = rtBytes,
                       checkPngfix = isRuneEmitted,
                       apngFrames8 = apngFrames8Opt
                     }
                   end
               end
         end
     end)
    handle Png.PngError {message, ...} => FileFail (path ^ ": PngError: " ^ message)
         | Image.ImageError {message, ...} => FileFail (path ^ ": ImageError: " ^ message)
         | Icc.IccError {message, ...} => FileFail (path ^ ": IccError: " ^ message)
         | Exif.ExifError {message, ...} => FileFail (path ^ ": ExifError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- Batched Python differential oracle (libpng 1.6.43 + Pillow + ImageMagick Q16 + pngfix) ---- *)

  fun hasOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      let
        val cmd =
          "/usr/bin/python3 -c 'import ctypes; "
          ^ "ok = False\n"
          ^ "try:\n ctypes.CDLL(\"libpng16.so.16\"); ok = True\n"
          ^ "except Exception: pass\n"
          ^ "try:\n import PIL.Image; ok = True\n"
          ^ "except Exception: pass\n"
          ^ "raise SystemExit(0 if ok else 1)' >/dev/null 2>&1"
      in
        OS.Process.isSuccess (OS.Process.system cmd)
      end

  val oracleCheckPy : string = String.concatWith "\n" [
    "import ctypes, os, shutil, struct, subprocess, sys, zlib",
    "try:",
    "    from PIL import Image as PilImage",
    "    HAS_PIL = True",
    "except Exception:",
    "    HAS_PIL = False",
    "",
    "HAS_LIBPNG = False",
    "try:",
    "    libpng = ctypes.CDLL('libpng16.so.16')",
    "    libpng.png_get_libpng_ver.argtypes = [ctypes.c_void_p]",
    "    libpng.png_get_libpng_ver.restype = ctypes.c_char_p",
    "    WARN_FN = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_char_p)",
    "    READ_FN = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t)",
    "    libpng.png_create_read_struct.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_create_read_struct.restype = ctypes.c_void_p",
    "    libpng.png_create_info_struct.argtypes = [ctypes.c_void_p]",
    "    libpng.png_create_info_struct.restype = ctypes.c_void_p",
    "    libpng.png_destroy_read_struct.argtypes = [ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_void_p), ctypes.c_void_p]",
    "    libpng.png_set_read_fn.argtypes = [ctypes.c_void_p, ctypes.c_void_p, READ_FN]",
    "    libpng.png_set_benign_errors.argtypes = [ctypes.c_void_p, ctypes.c_int]",
    "    libpng.png_read_info.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_image_width.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_image_width.restype = ctypes.c_uint32",
    "    libpng.png_get_image_height.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_image_height.restype = ctypes.c_uint32",
    "    libpng.png_get_bit_depth.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_bit_depth.restype = ctypes.c_uint8",
    "    libpng.png_get_color_type.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_color_type.restype = ctypes.c_uint8",
    "    libpng.png_get_valid.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32]",
    "    libpng.png_get_valid.restype = ctypes.c_uint32",
    "    libpng.png_set_palette_to_rgb.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_expand_gray_1_2_4_to_8.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_tRNS_to_alpha.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_gray_to_rgb.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_filler.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_int]",
    "    libpng.png_set_swap.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_interlace_handling.argtypes = [ctypes.c_void_p]",
    "    libpng.png_set_interlace_handling.restype = ctypes.c_int",
    "    libpng.png_read_update_info.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_rowbytes.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    libpng.png_get_rowbytes.restype = ctypes.c_size_t",
    "    libpng.png_read_image.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]",
    "    libpng.png_read_end.argtypes = [ctypes.c_void_p, ctypes.c_void_p]",
    "    LIBPNG_VER = libpng.png_get_libpng_ver(None)",
    "    WARN_CB = WARN_FN(lambda p, m: None)",
    "    HAS_LIBPNG = True",
    "except Exception:",
    "    HAS_LIBPNG = False",
    "",
    "PNGFIX = '/usr/bin/pngfix' if os.access('/usr/bin/pngfix', os.X_OK) else None",
    "CONVERT = '/usr/bin/convert' if os.access('/usr/bin/convert', os.X_OK) else None",
    "",
    "def decode_libpng_bytes(data):",
    "    pos = [0]",
    "    def read_cb(png_ptr, out_ptr, length):",
    "        chunk = data[pos[0]:pos[0]+length]",
    "        pos[0] += length",
    "        ctypes.memmove(out_ptr, chunk, len(chunk))",
    "    rcb = READ_FN(read_cb)",
    "    pp = ctypes.c_void_p(libpng.png_create_read_struct(LIBPNG_VER, None, None, WARN_CB))",
    "    ip = ctypes.c_void_p(libpng.png_create_info_struct(pp))",
    "    libpng.png_set_benign_errors(pp, 1)",
    "    libpng.png_set_read_fn(pp, None, rcb)",
    "    libpng.png_read_info(pp, ip)",
    "    w = libpng.png_get_image_width(pp, ip)",
    "    h = libpng.png_get_image_height(pp, ip)",
    "    bd = libpng.png_get_bit_depth(pp, ip)",
    "    ct = libpng.png_get_color_type(pp, ip)",
    "    has_trns = libpng.png_get_valid(pp, ip, 0x0010) != 0",
    "    if ct == 3: libpng.png_set_palette_to_rgb(pp)",
    "    if ct == 0 and bd < 8: libpng.png_set_expand_gray_1_2_4_to_8(pp)",
    "    if has_trns: libpng.png_set_tRNS_to_alpha(pp)",
    "    if ct in (0, 4): libpng.png_set_gray_to_rgb(pp)",
    "    if ct in (0, 2, 3) and not has_trns: libpng.png_set_filler(pp, 0xFFFF, 1)",
    "    if bd == 16: libpng.png_set_swap(pp)",
    "    libpng.png_set_interlace_handling(pp)",
    "    libpng.png_read_update_info(pp, ip)",
    "    rb = libpng.png_get_rowbytes(pp, ip)",
    "    buf = ctypes.create_string_buffer(rb * h)",
    "    base = ctypes.addressof(buf)",
    "    rows = (ctypes.c_void_p * h)(*[base + y * rb for y in range(h)])",
    "    libpng.png_read_image(pp, rows)",
    "    libpng.png_read_end(pp, None)",
    "    libpng.png_destroy_read_struct(ctypes.byref(pp), ctypes.byref(ip), None)",
    "    return (w, h, bd == 16, buf.raw)",
    "",
    "def decode_libpng(path):",
    "    return decode_libpng_bytes(open(path, 'rb').read())",
    "",
    "def mk_png_chunk(tag, payload):",
    "    return struct.pack('>I', len(payload)) + tag + payload + struct.pack('>I', zlib.crc32(tag + payload) & 0xFFFFFFFF)",
    "",
    "def coalesce_apng_libpng(path):",
    "    raw = open(path, 'rb').read()",
    "    pos = 8",
    "    ihdr_data = None",
    "    shared_chunks = []",
    "    default_fctl = None",
    "    idat_parts = []",
    "    frames = []",
    "    cur_fctl = None",
    "    cur_fdats = []",
    "    seen_idat = False",
    "    while pos + 12 <= len(raw):",
    "        ln = struct.unpack('>I', raw[pos:pos+4])[0]",
    "        tag = raw[pos+4:pos+8]",
    "        pay = raw[pos+8:pos+8+ln]",
    "        pos += 12 + ln",
    "        if tag == b'IHDR':",
    "            ihdr_data = pay",
    "        elif tag in (b'PLTE', b'tRNS'):",
    "            shared_chunks.append(mk_png_chunk(tag, pay))",
    "        elif tag == b'fcTL':",
    "            fc = struct.unpack('>IIIIIHHBB', pay)",
    "            if not seen_idat:",
    "                default_fctl = fc",
    "            else:",
    "                if cur_fctl is not None:",
    "                    frames.append((cur_fctl, b''.join(cur_fdats)))",
    "                cur_fctl = fc",
    "                cur_fdats = []",
    "        elif tag == b'IDAT':",
    "            seen_idat = True",
    "            idat_parts.append(pay)",
    "        elif tag == b'fdAT':",
    "            cur_fdats.append(pay[4:])",
    "        elif tag == b'IEND':",
    "            break",
    "    if cur_fctl is not None:",
    "        frames.append((cur_fctl, b''.join(cur_fdats)))",
    "    if default_fctl is not None:",
    "        frames.insert(0, (default_fctl, b''.join(idat_parts)))",
    "    cw, ch, bd, ct, cm, fm, imeth = struct.unpack('>IIBBBBB', ihdr_data)",
    "    is16 = (bd == 16)",
    "    pb = 8 if is16 else 4",
    "    canvas = bytearray(cw * ch * pb)",
    "    out_frames = []",
    "    any_blend_over = False",
    "    for fi, (fc, zdata) in enumerate(frames):",
    "        seq, fw, fh, x0, y0, dn, dd, disp, blend = fc",
    "        if blend == 1: any_blend_over = True",
    "        sub_ihdr = struct.pack('>IIBBBBB', fw, fh, bd, ct, cm, fm, imeth)",
    "        sub_png = b'\\x89PNG\\r\\n\\x1a\\n' + mk_png_chunk(b'IHDR', sub_ihdr) + b''.join(shared_chunks) + mk_png_chunk(b'IDAT', zdata) + mk_png_chunk(b'IEND', b'')",
    "        _, _, _, sub_buf = decode_libpng_bytes(sub_png)",
    "        eff_disp = 1 if (fi == 0 and disp == 2) else disp",
    "        saved = bytes(canvas) if eff_disp == 2 else None",
    "        if not is16:",
    "            for y in range(fh):",
    "                for x in range(fw):",
    "                    si = (y * fw + x) * 4",
    "                    di = ((y0 + y) * cw + (x0 + x)) * 4",
    "                    sr, sg, sb, sa = sub_buf[si], sub_buf[si+1], sub_buf[si+2], sub_buf[si+3]",
    "                    if blend == 0:",
    "                        canvas[di:di+4] = bytes([sr, sg, sb, sa])",
    "                    else:",
    "                        if sa == 0: pass",
    "                        elif sa == 255 or canvas[di+3] == 0:",
    "                            canvas[di:di+4] = bytes([sr, sg, sb, sa])",
    "                        else:",
    "                            as_r = sa / 255.0",
    "                            ad_r = canvas[di+3] / 255.0",
    "                            w_dst = ad_r * (1.0 - as_r)",
    "                            ao = as_r + w_dst",
    "                            canvas[di] = max(0, min(255, int(round((sr * as_r + canvas[di] * w_dst) / ao))))",
    "                            canvas[di+1] = max(0, min(255, int(round((sg * as_r + canvas[di+1] * w_dst) / ao))))",
    "                            canvas[di+2] = max(0, min(255, int(round((sb * as_r + canvas[di+2] * w_dst) / ao))))",
    "                            canvas[di+3] = max(0, min(255, int(round(ao * 255.0))))",
    "        else:",
    "            for y in range(fh):",
    "                for x in range(fw):",
    "                    si = (y * fw + x) * 8",
    "                    di = ((y0 + y) * cw + (x0 + x)) * 8",
    "                    if blend == 0:",
    "                        canvas[di:di+8] = sub_buf[si:si+8]",
    "                    else:",
    "                        sr, sg, sb, sa = struct.unpack_from('<HHHH', sub_buf, si)",
    "                        dr, dg, db, da = struct.unpack_from('<HHHH', canvas, di)",
    "                        if sa == 0: pass",
    "                        elif sa == 65535 or da == 0:",
    "                            struct.pack_into('<HHHH', canvas, di, sr, sg, sb, sa)",
    "                        else:",
    "                            as_r = sa / 65535.0; ad_r = da / 65535.0",
    "                            w_dst = ad_r * (1.0 - as_r); ao = as_r + w_dst",
    "                            rr = max(0, min(65535, int(round((sr * as_r + dr * w_dst) / ao))))",
    "                            rg = max(0, min(65535, int(round((sg * as_r + dg * w_dst) / ao))))",
    "                            rb = max(0, min(65535, int(round((sb * as_r + db * w_dst) / ao))))",
    "                            ra = max(0, min(65535, int(round(ao * 65535.0))))",
    "                            struct.pack_into('<HHHH', canvas, di, rr, rg, rb, ra)",
    "        out_frames.append(bytes(canvas))",
    "        if eff_disp == 1:",
    "            zeros = bytes(fw * pb)",
    "            for y in range(fh):",
    "                di = ((y0 + y) * cw + x0) * pb",
    "                canvas[di:di + fw * pb] = zeros",
    "        elif eff_disp == 2:",
    "            canvas = bytearray(saved)",
    "    return (out_frames, default_fctl is not None, any_blend_over)",
    "",
    "manifest_path, out_path = sys.argv[1], sys.argv[2]",
    "results = []",
    "im16_checked = 0",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "    for raw in mf:",
    "        line = raw.rstrip('\\r\\n')",
    "        if not line: continue",
    "        parts = line.split('\\t')",
    "        idx, orig_p, is16_s, raw_p, rt_p, do_pngfix_s, apng_n_s, apng_pref = parts",
    "        is16 = (is16_s == '1')",
    "        do_pngfix = (do_pngfix_s == '1')",
    "        apng_n = int(apng_n_s)",
    "        rune_raw = open(raw_p, 'rb').read()",
    "        err = None",
    "        try:",
    "            # 1. Exact 0-bit check against libpng 1.6.43 (all 8-bit & 16-bit PNGs)",
    "            if HAS_LIBPNG:",
    "                lw, lh, l16, lbuf = decode_libpng(orig_p)",
    "                if l16 != is16:",
    "                    err = f'libpng16 bitDepth mismatch (libpng16={l16} rune16={is16})'",
    "                elif lbuf != rune_raw:",
    "                    err = f'libpng16 pixel mismatch (len {len(lbuf)} vs {len(rune_raw)})'",
    "            # 2. APNG full-frame verification (libpng16-backed PNG-3 11.3.7 ref + Pillow) & static Pillow check",
    "            if err is None and apng_n > 0:",
    "                if HAS_LIBPNG:",
    "                    ref_frames, def_is_first, any_over = coalesce_apng_libpng(orig_p)",
    "                    if len(ref_frames) != apng_n:",
    "                        err = f'APNG frame count mismatch (ref={len(ref_frames)} rune={apng_n})'",
    "                    else:",
    "                        for fi in range(apng_n):",
    "                            rune_f = open(f'{apng_pref}_{fi}.raw', 'rb').read()",
    "                            if ref_frames[fi] != rune_f:",
    "                                err = f'APNG PNG-3 ref frame {fi} pixel mismatch'",
    "                                break",
    "                    # Also cross-check Pillow directly on 8-bit BlendSource / defaultIsFirstFrame APNGs",
    "                    # (Pillow 10.2 uses paste() instead of Porter-Duff alpha_composite on BlendOver",
    "                    #  and retains static fallback IDAT on defaultIsFirstFrame=False).",
    "                    if err is None and HAS_PIL and (not is16) and def_is_first and (not any_over):",
    "                        im = PilImage.open(orig_p)",
    "                        if not getattr(im, 'is_animated', False) or im.n_frames != apng_n:",
    "                            err = f'Pillow APNG frame count mismatch (pil={getattr(im, \"n_frames\", 1)} rune={apng_n})'",
    "                        else:",
    "                            for fi in range(apng_n):",
    "                                im.seek(fi)",
    "                                if im.convert('RGBA').tobytes() != open(f'{apng_pref}_{fi}.raw', 'rb').read():",
    "                                    err = f'Pillow APNG frame {fi} pixel mismatch'",
    "                                    break",
    "            elif err is None and HAS_PIL and (not is16):",
    "                im = PilImage.open(orig_p)",
    "                if not getattr(im, 'is_animated', False):",
    "                    # Pillow 10.2 has a known bug ignoring tRNS on 1/2/4-bit grayscale;",
    "                    # libpng16 already checked those bit-for-bit above.",
    "                    if not (im.mode == 'L' and 'transparency' in im.info and HAS_LIBPNG):",
    "                        pil_b = im.convert('RGBA').tobytes()",
    "                        if pil_b != rune_raw:",
    "                            err = f'Pillow RGBA8 pixel mismatch'",
    "            # 3. ImageMagick Q16 16-bit exact check (sampled up to 16 files for speed)",
    "            if err is None and is16 and CONVERT and im16_checked < 16:",
    "                im16_checked += 1",
    "                r = subprocess.run([CONVERT, orig_p, '-depth', '16', '-endian', 'LSB', 'rgba:-'], capture_output=True)",
    "                if r.returncode != 0:",
    "                    err = f'ImageMagick Q16 failed: {r.stderr.decode(errors=\"replace\")}'",
    "                elif r.stdout != rune_raw:",
    "                    err = f'ImageMagick Q16 16-bit pixel mismatch (len {len(r.stdout)} vs {len(rune_raw)})'",
    "            # 4. /usr/bin/pngfix validation on Rune-emitted PNGs & APNGs + round-trip PNGs",
    "            if err is None and PNGFIX and do_pngfix:",
    "                for label, target in [('orig', orig_p), ('rt', rt_p)]:",
    "                    r = subprocess.run([PNGFIX, '--quiet', '--errors', '--warnings', target], capture_output=True, text=True)",
    "                    if r.returncode != 0 or r.stdout != '' or r.stderr != '':",
    "                        err = f'pngfix failed on {label}: rc={r.returncode} {r.stdout} {r.stderr}'",
    "                        break",
    "        except Exception as e:",
    "            err = f'oracle exception: {e}'",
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
    withTempDir "pngconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_png.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val () = writeTextFile (scriptPath, oracleCheckPy)
        val manifestLines =
          List.map (fn it =>
            let
              val idStr = Int.toString (#idx it)
              val rawPath = joinPath (dir, "px_" ^ idStr ^ ".raw")
              val rtPath = joinPath (dir, "rt_" ^ idStr ^ ".png")
              val () = writeBytesFile (rawPath, #rgbaBytes it)
              val () =
                if #checkPngfix it then writeBytesFile (rtPath, #rtBytes it)
                else ()
              val apngPref = joinPath (dir, "apng_" ^ idStr)
              val apngN =
                case #apngFrames8 it of
                  NONE => 0
                | SOME fs =>
                    let
                      fun writeF (_, []) = ()
                        | writeF (k, f :: rest) = (
                            writeBytesFile (apngPref ^ "_" ^ Int.toString k ^ ".raw", f);
                            writeF (k + 1, rest)
                          )
                      val () = writeF (0, fs)
                    in List.length fs end
            in
              String.concatWith "\t" [
                idStr,
                #path it,
                if #is16 it then "1" else "0",
                rawPath,
                rtPath,
                if #checkPngfix it then "1" else "0",
                Int.toString apngN,
                apngPref
              ]
            end) items
        val () = writeTextFile (manifestPath, String.concatWith "\n" manifestLines ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          List.map (fn it => (#idx it, "FAIL", "png oracle helper exited non-zero")) items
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

  fun runOnDir (dir : string, runeEmittedPaths : string list,
                oracleEnabled : bool, filterOpt : string option, maxPrint : int) : bool =
    let
      val files0 = collectPngFiles dir
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print ("FAIL pngconf: no .png files found in " ^ dir ^ "\n");
         false)
      else
        let
          fun isRuneEmitted p = List.exists (fn q => q = p) runeEmittedPaths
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
                    else checkPositive (idx, p, isRuneEmitted p)
                in
                  case res of
                    NegOk => passN := !passN + 1
                  | PosOk item =>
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
                (print "INFO pngconf: --oracle-check skipped (python3/libpng16/PIL unavailable)\n";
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
          print (status ^ " pngconf: " ^ Int.toString (!passN) ^ " pass, "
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
              (print ("FAIL pngconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnDir (dir, [], !oracleRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "pngconf" (fn dir =>
              let val runeEmitted = generateSelfTestCorpus dir
              in runOnDir (dir, runeEmitted, !oracleRef, !filterRef, !maxPrintRef) end)
    in
      if ok then () else OS.Process.exit OS.Process.failure
    end
end
