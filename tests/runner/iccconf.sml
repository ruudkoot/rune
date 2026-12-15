(* Pure-SML ICC.1:2022-05 (v4.4) and ICC v2.4 Conformance Test Suite runner
   scanning /usr/share/color/icc (or any external DIR) plus the 5 canonical
   Rune v4.4 profiles and 14 malformed/overlapping-tag/bad-signature/bad-version
   negative buffers, with batched Little CMS 2.14 (liblcms2.so.2) differential
   verification across 125..192 patches per profile and MD5 Profile ID parity
   (docs/plans/lib/image.md, M9). *)
structure IccConfRunner : sig val run : string list -> unit end =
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

  fun isIccFileName (name : string) : bool =
    let val low = toLowerAscii name
    in String.isSuffix ".icc" low orelse String.isSuffix ".icm" low end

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

  fun collectIccFiles (root : string) : string list =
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
                else if isIccFileName name then accRev := full :: !accRev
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

  fun fmtReal (x : real) : string =
    let val s = Real.fmt (StringCvt.FIX (SOME 9)) x
    in String.translate (fn #"~" => "-" | c => str c) s end

  fun csvReals (xs : real list) : string =
    String.concatWith "," (List.map fmtReal xs)

  fun vecToList (v : real vector) : real list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun hexOf (v : Word8Vector.vector) : string =
    let
      val digits = "0123456789abcdef"
      val n = Word8Vector.length v
    in
      CharVector.tabulate (n * 2, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (v, i div 2))
          val nib = if i mod 2 = 0 then b div 16 else b mod 16
        in
          String.sub (digits, nib)
        end)
    end

  fun intentToInt Icc.Perceptual = 0
    | intentToInt Icc.RelativeColorimetric = 1
    | intentToInt Icc.Saturation = 2
    | intentToInt Icc.AbsoluteColorimetric = 3

  fun spaceTag Icc.Gray = SOME "GRAY"
    | spaceTag Icc.Rgb = SOME "RGB"
    | spaceTag Icc.Cmyk = SOME "CMYK"
    | spaceTag Icc.Xyz = SOME "XYZ"
    | spaceTag Icc.Lab = SOME "Lab"
    | spaceTag (Icc.OtherSpace _) = NONE

  (* ---- Patch grids (125..192 patches per profile) ---- *)

  fun rgbGrid125 () : real vector list =
    let val vals = [0.0, 0.25, 0.5, 0.75, 1.0]
    in
      List.concat (List.map (fn r =>
        List.concat (List.map (fn g =>
          List.map (fn b => Vector.fromList [r, g, b]) vals) vals)) vals)
    end

  fun grayGrid129 () : real vector list =
    List.tabulate (129, fn i => Vector.fromList [Real.fromInt i / 128.0])

  fun cmykGrid192 () : real vector list =
    let
      val cvals = [0.0, 0.25, 0.5, 1.0]
      val mvals = [0.0, 0.25, 0.75, 1.0]
      val yvals = [0.0, 0.5, 0.75, 1.0]
      val ks = [0.0, 0.2, 0.8]
    in
      List.concat (List.map (fn c =>
        List.concat (List.map (fn m =>
          List.concat (List.map (fn y =>
            List.map (fn k => Vector.fromList [c, m, y, k]) ks) yvals)) mvals)) cvals)
    end

  fun labGrid175 () : real vector list =
    let
      val ls = [0.0, 20.0, 40.0, 50.0, 70.0, 90.0, 100.0]
      val abs = [~60.0, ~25.0, 0.0, 25.0, 60.0]
    in
      List.concat (List.map (fn l =>
        List.concat (List.map (fn a =>
          List.map (fn b => Vector.fromList [l, a, b]) abs) abs)) ls)
    end

  fun xyzGrid125 () : real vector list =
    let val vs = [0.05, 0.25, 0.50, 0.75, 0.90]
    in
      List.concat (List.map (fn x =>
        List.concat (List.map (fn y =>
          List.map (fn z => Vector.fromList [x, y, z]) vs) vs)) vs)
    end

  (* ---- Synthetic negative ICC buffers & canonical Rune v4.4 profiles ---- *)

  fun w8 (n : int) = Word8.fromInt (n mod 256)
  fun be32 (n : int) =
    Word8Vector.fromList [w8 (n div 16777216), w8 (n div 65536), w8 (n div 256), w8 n]
  fun enc4 (s : string) =
    Word8Vector.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun zeros n = Word8Vector.tabulate (n, fn _ => 0w0)

  fun patchBytes (v : Word8Vector.vector, off : int, repl : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val m = Word8Vector.length repl
    in
      Word8Vector.tabulate (n, fn i =>
        if i >= off andalso i < off + m then Word8Vector.sub (repl, i - off)
        else Word8Vector.sub (v, i))
    end

  fun makeRawProfile (major : int, devCls : string, dataSp : string, pcsSp : string,
                      entries : (string * int * int) list, tailBytes : Word8Vector.vector)
      : Word8Vector.vector =
    let
      val tagCount = List.length entries
      val totalSz = 132 + 12 * tagCount + Word8Vector.length tailBytes
      val hdr = Word8Vector.concat [
        be32 totalSz, zeros 4,
        Word8Vector.fromList [w8 major, 0w0, 0w0, 0w0],
        enc4 devCls, enc4 dataSp, enc4 pcsSp,
        zeros 12, enc4 "acsp", zeros 24, be32 0,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D,
        zeros 48
      ]
      val tbl = Word8Vector.concat (
        be32 tagCount ::
        List.map (fn (s, off, sz) => Word8Vector.concat [enc4 s, be32 off, be32 sz]) entries)
    in
      Word8Vector.concat [hdr, tbl, tailBytes]
    end

  fun emitCanonicalAndNegativeProfiles (dir : string) : string list * string list =
    let
      val canonicals = [
        ("rune_v4_srgb.icc", Icc.srgbProfile ()),
        ("rune_v4_linear_srgb.icc", Icc.linearSrgbProfile ()),
        ("rune_v4_display_p3.icc", Icc.displayP3Profile ()),
        ("rune_v4_adobe_rgb_1998.icc", Icc.adobeRgb1998Profile ()),
        ("rune_v4_sgray.icc", Icc.sgrayProfile ())
      ]
      val canonPaths =
        List.map (fn (nm, prof) =>
          let val p = joinPath (dir, nm)
          in writeBytesFile (p, Icc.toBytes prof); p end) canonicals

      val validSrgb = Icc.toBytes (Icc.srgbProfile ())
      val payload20 = Word8Vector.concat [enc4 "XYZ ", zeros 16]
      val payload32 = Word8Vector.concat [enc4 "XYZ ", zeros 28]
      val negBuffers : (string * Word8Vector.vector) list = [
        ("x01_empty.icc", zeros 0),
        ("x02_short_header.icc", zeros 131),
        ("x03_size_mismatch.icc", patchBytes (validSrgb, 0, be32 (Word8Vector.length validSrgb + 4))),
        ("x04_bad_signature.icc", patchBytes (validSrgb, 36, enc4 "NOPE")),
        ("x05_bad_version_1.icc", patchBytes (validSrgb, 8, Word8Vector.fromList [0w1])),
        ("x06_bad_version_3.icc", patchBytes (validSrgb, 8, Word8Vector.fromList [0w3])),
        ("x07_bad_version_5.icc", patchBytes (validSrgb, 8, Word8Vector.fromList [0w5])),
        ("x08_bad_device_class.icc", patchBytes (validSrgb, 12, enc4 "xxxx")),
        ("x09_bad_pcs.icc", patchBytes (validSrgb, 20, enc4 "RGB ")),
        ("x10_bad_intent.icc", patchBytes (validSrgb, 64, be32 9)),
        ("x11_tag_count_overflow.icc", patchBytes (validSrgb, 128, be32 999999)),
        ("x12_tag_past_eof.icc", makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 144, 40)], payload20)),
        ("x13_v4_unaligned_tag.icc", makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 146, 20)], zeros 24)),
        ("x14_overlapping_tags.icc", makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 156, 20), ("bkpt", 164, 20)], payload32)),
        ("x15_duplicate_tag.icc", makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 156, 20), ("wtpt", 156, 20)], payload20)),
        ("x16_tag_size_lt4.icc", makeRawProfile (4, "mntr", "RGB ", "XYZ ", [("wtpt", 144, 2)], payload20))
      ]
      val negPaths =
        List.map (fn (nm, bs) =>
          let val p = joinPath (dir, nm)
          in writeBytesFile (p, bs); p end) negBuffers
    in
      (canonPaths, negPaths)
    end

  (* ---- Core ICC checks & query generation ---- *)

  datatype file_result =
      NegOk
    | PosOk of int * string * string list
    | FileFail of string

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
    in
      case Icc.validate bytes of
        Icc.Valid _ =>
          FileFail (path ^ ": negative ICC unexpectedly validated as Valid")
      | Icc.Invalid _ =>
          let
            val parseRaised =
              (ignore (Icc.parse bytes); false)
              handle Icc.IccError _ => true
          in
            if parseRaised then NegOk
            else FileFail (path ^ ": negative ICC rejected by validate but accepted by parse")
          end
    end
    handle ex => FileFail (path ^ ": negative ICC raised unexpected exception " ^ General.exnMessage ex)

  fun chooseIntent (_ : Icc.profile) : Icc.rendering_intent =
    Icc.RelativeColorimetric

  fun checkPositive (idx : int, path : string, isCanonical : bool, emitQueries : bool) : file_result =
    (let
       val bytes = readBytesFile path
     in
       case Icc.validate bytes of
         Icc.Invalid {message, ...} =>
           FileFail (path ^ ": Icc.validate failed: " ^ message)
       | Icc.Valid p =>
           let
             val ver = Icc.version p
             val cls = Icc.deviceClass p
             val dsp = Icc.dataSpace p
             val pcs = Icc.pcs p
             val pidStored = Icc.profileId p
             val pidCalc = Icc.computedProfileId p
           in
             if #major ver <> 2 andalso #major ver <> 4 then
               FileFail (path ^ ": unexpected major version " ^ Int.toString (#major ver))
             else if Word8Vector.length (Icc.toBytes p) <> Word8Vector.length bytes then
               FileFail (path ^ ": toBytes length mismatch")
             else if Word8Vector.length pidStored <> 16 orelse Word8Vector.length pidCalc <> 16 then
               FileFail (path ^ ": profileId/computedProfileId length <> 16")
             else if isCanonical andalso not (vecEqual (pidStored, pidCalc)) then
               FileFail (path ^ ": canonical v4.4 profileId <> computedProfileId")
             else
               let
                 val idStr = Int.toString idx
                 val linesRev = ref ([] : string list)
                 fun emit s = linesRev := s :: !linesRev
                 val () =
                   if emitQueries then
                     emit ("MD5\t" ^ idStr ^ "\t" ^ path ^ "\t" ^ hexOf pidCalc)
                   else ()

                 val () =
                   case cls of
                     Icc.Abstract =>
                       let
                         val xf = Icc.createDeviceLinkTransform p
                         val patches = labGrid175 ()
                       in
                         List.app (fn v =>
                           let val outV = Icc.applyTransform xf v
                           in
                             if emitQueries then
                               emit ("ABST\t" ^ idStr ^ "\t" ^ path ^ "\t"
                                     ^ csvReals (vecToList v) ^ "\t"
                                     ^ csvReals (vecToList outV))
                             else ()
                           end) patches
                       end
                   | Icc.DeviceLink =>
                       let
                         val xf = Icc.createDeviceLinkTransform p
                         val patchesOpt =
                           case dsp of
                             Icc.Rgb => SOME (rgbGrid125 ())
                           | Icc.Gray => SOME (grayGrid129 ())
                           | Icc.Cmyk => SOME (cmykGrid192 ())
                           | Icc.Lab => SOME (labGrid175 ())
                           | Icc.Xyz => SOME (xyzGrid125 ())
                           | Icc.OtherSpace _ => NONE
                       in
                         case (patchesOpt, spaceTag dsp, spaceTag pcs) of
                           (SOME patches, SOME srcSp, SOME dstSp) =>
                             List.app (fn v =>
                               let val outV = Icc.applyTransform xf v
                               in
                                 if emitQueries then
                                   emit ("LINK\t" ^ idStr ^ "\t" ^ path ^ "\t"
                                         ^ srcSp ^ "\t" ^ dstSp ^ "\t"
                                         ^ csvReals (vecToList v) ^ "\t"
                                         ^ csvReals (vecToList outV))
                                 else ()
                               end) patches
                         | _ => ()
                       end
                   | Icc.NamedColor => ()
                   | _ =>
                       let
                         val intent = chooseIntent p
                         val intStr = Int.toString (intentToInt intent)
                         val gridOpt =
                           case dsp of
                             Icc.Rgb => SOME ("RGB", rgbGrid125 ())
                           | Icc.Gray => SOME ("GRAY", grayGrid129 ())
                           | Icc.Cmyk => SOME ("CMYK", cmykGrid192 ())
                           | Icc.Lab => SOME ("Lab", labGrid175 ())
                           | Icc.Xyz => SOME ("XYZ", xyzGrid125 ())
                           | Icc.OtherSpace _ => NONE
                       in
                         case gridOpt of
                           NONE => ()
                         | SOME (spStr, patches) =>
                             let
                               val fwd = Icc.toPcsXyz (p, intent)
                               val is4dCmyk = (dsp = Icc.Cmyk)
                               val tolTag = if is4dCmyk then "CMYK4D" else "STD"
                             in
                               List.app (fn v =>
                                 let val {x, y, z} = fwd v
                                 in
                                   if not (Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z) then
                                     raise Icc.IccError {code = Icc.UnsupportedTag, offset = NONE,
                                                         message = "non-finite PCS XYZ output"}
                                   else if emitQueries then
                                     emit ("FWD\t" ^ idStr ^ "\t" ^ path ^ "\t" ^ spStr ^ "\t"
                                           ^ intStr ^ "\t" ^ tolTag ^ "\t"
                                           ^ csvReals (vecToList v) ^ "\t"
                                           ^ csvReals [x, y, z])
                                   else ()
                                 end) patches
                             end
                       end
               in
                 PosOk (idx, path, List.rev (!linesRev))
               end
           end
     end)
    handle Icc.IccError {message, ...} => FileFail (path ^ ": IccError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- Batched Little CMS 2.14 (liblcms2.so.2) differential oracle ---- *)

  fun hasOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      OS.Process.isSuccess (OS.Process.system
        "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"liblcms2.so.2\")' >/dev/null 2>&1")

  val lcmsOraclePy : string = String.concatWith "\n" [
    "import ctypes, hashlib, math, sys",
    "",
    "lcms = ctypes.CDLL('liblcms2.so.2')",
    "def make_fmt(flt, cs, ch, b):",
    "    return (flt << 22) | (cs << 16) | (ch << 3) | b",
    "FMT = {",
    "    'GRAY': make_fmt(1, 3, 1, 0),",
    "    'RGB':  make_fmt(1, 4, 3, 0),",
    "    'CMYK': make_fmt(1, 6, 4, 0),",
    "    'XYZ':  make_fmt(1, 9, 3, 0),",
    "    'Lab':  make_fmt(1, 10, 3, 0),",
    "}",
    "lcms.cmsOpenProfileFromFile.argtypes = [ctypes.c_char_p, ctypes.c_char_p]",
    "lcms.cmsOpenProfileFromFile.restype = ctypes.c_void_p",
    "lcms.cmsCreateXYZProfile.restype = ctypes.c_void_p",
    "lcms.cmsSetProfileVersion.argtypes = [ctypes.c_void_p, ctypes.c_double]",
    "lcms.cmsGetProfileVersion.argtypes = [ctypes.c_void_p]",
    "lcms.cmsGetProfileVersion.restype = ctypes.c_double",
    "lcms.cmsCreateLab4Profile.argtypes = [ctypes.c_void_p]",
    "lcms.cmsCreateLab4Profile.restype = ctypes.c_void_p",
    "lcms.cmsCreateTransform.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32]",
    "lcms.cmsCreateTransform.restype = ctypes.c_void_p",
    "lcms.cmsCreateMultiprofileTransform.argtypes = [ctypes.POINTER(ctypes.c_void_p), ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32]",
    "lcms.cmsCreateMultiprofileTransform.restype = ctypes.c_void_p",
    "lcms.cmsDoTransform.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32]",
    "lcms.cmsCloseProfile.argtypes = [ctypes.c_void_p]",
    "lcms.cmsDeleteTransform.argtypes = [ctypes.c_void_p]",
    "",
    "FLAGS = 0x0100  # cmsFLAGS_NOOPTIMIZE",
    "D50_X, D50_Y, D50_Z = 63190.0 / 65536.0, 1.0, 54061.0 / 65536.0",
    "def xyz_to_lab(x, y, z):",
    "    eps = 216.0 / 24389.0",
    "    kap = 24389.0 / 27.0",
    "    def f(t):",
    "        return t**(1.0/3.0) if t > eps else (kap * t + 16.0) / 116.0",
    "    fx, fy, fz = f(max(0.0, x) / D50_X), f(max(0.0, y) / D50_Y), f(max(0.0, z) / D50_Z)",
    "    return (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))",
    "",
    "def ciede2000(lab1, lab2):",
    "    L1, a1, b1 = lab1",
    "    L2, a2, b2 = lab2",
    "    C1 = math.hypot(a1, b1)",
    "    C2 = math.hypot(a2, b2)",
    "    Cb = 0.5 * (C1 + C2)",
    "    Cb7 = Cb ** 7",
    "    G = 0.5 * (1.0 - math.sqrt(Cb7 / (Cb7 + 25.0**7)))",
    "    a1p, a2p = (1.0 + G) * a1, (1.0 + G) * a2",
    "    C1p, C2p = math.hypot(a1p, b1), math.hypot(a2p, b2)",
    "    def hp(a, b):",
    "        if abs(a) < 1e-12 and abs(b) < 1e-12: return 0.0",
    "        d = math.degrees(math.atan2(b, a))",
    "        return d + 360.0 if d < 0.0 else d",
    "    h1p, h2p = hp(a1p, b1), hp(a2p, b2)",
    "    dLp = L2 - L1",
    "    dCp = C2p - C1p",
    "    if C1p * C2p == 0.0:",
    "        dhp = 0.0",
    "    else:",
    "        dh = h2p - h1p",
    "        if abs(dh) <= 180.0: dhp = dh",
    "        elif dh > 180.0: dhp = dh - 360.0",
    "        else: dhp = dh + 360.0",
    "    dHp = 2.0 * math.sqrt(C1p * C2p) * math.sin(math.radians(0.5 * dhp))",
    "    Lbp = 0.5 * (L1 + L2)",
    "    Cbp = 0.5 * (C1p + C2p)",
    "    if C1p * C2p == 0.0:",
    "        hbp = h1p + h2p",
    "    elif abs(h1p - h2p) <= 180.0:",
    "        hbp = 0.5 * (h1p + h2p)",
    "    elif h1p + h2p < 360.0:",
    "        hbp = 0.5 * (h1p + h2p + 360.0)",
    "    else:",
    "        hbp = 0.5 * (h1p + h2p - 360.0)",
    "    T = (1.0 - 0.17 * math.cos(math.radians(hbp - 30.0))",
    "         + 0.24 * math.cos(math.radians(2.0 * hbp))",
    "         + 0.32 * math.cos(math.radians(3.0 * hbp + 6.0))",
    "         - 0.20 * math.cos(math.radians(4.0 * hbp - 63.0)))",
    "    dth = 30.0 * math.exp(-(((hbp - 275.0) / 25.0) ** 2))",
    "    Cbp7 = Cbp ** 7",
    "    RC = 2.0 * math.sqrt(Cbp7 / (Cbp7 + 25.0**7))",
    "    SL = 1.0 + (0.015 * ((Lbp - 50.0) ** 2)) / math.sqrt(20.0 + ((Lbp - 50.0) ** 2))",
    "    SC = 1.0 + 0.045 * Cbp",
    "    SH = 1.0 + 0.015 * Cbp * T",
    "    RT = -math.sin(math.radians(2.0 * dth)) * RC",
    "    tL, tC, tH = dLp / SL, dCp / SC, dHp / SH",
    "    return math.sqrt(max(0.0, tL*tL + tC*tC + tH*tH + RT * tC * tH))",
    "",
    "xyz_prof_v4 = lcms.cmsCreateXYZProfile()",
    "xyz_prof_v2 = lcms.cmsCreateXYZProfile()",
    "lcms.cmsSetProfileVersion(xyz_prof_v2, 2.1)",
    "lab_prof = lcms.cmsCreateLab4Profile(None)",
    "profs = {}",
    "xforms = {}",
    "def get_prof(path):",
    "    if path not in profs:",
    "        p = lcms.cmsOpenProfileFromFile(path.encode(), b'r')",
    "        if not p: raise RuntimeError(f'lcms failed to open {path}')",
    "        profs[path] = p",
    "    return profs[path]",
    "def xyz_for(p):",
    "    return xyz_prof_v2 if lcms.cmsGetProfileVersion(p) < 4.0 else xyz_prof_v4",
    "",
    "profile_err = {}",
    "profile_max_de = {}",
    "seen_ids = set()",
    "",
    "with open(sys.argv[1], 'r', encoding='utf-8') as f:",
    "    for raw in f:",
    "        line = raw.rstrip('\\r\\n')",
    "        if not line: continue",
    "        parts = line.split('\\t')",
    "        kind = parts[0]",
    "        idx = parts[1]",
    "        seen_ids.add(idx)",
    "        if idx in profile_err: continue",
    "        try:",
    "            if kind == 'MD5':",
    "                path, rune_hex = parts[2], parts[3]",
    "                b = bytearray(open(path, 'rb').read())",
    "                b[44:48] = b'\\x00'*4",
    "                b[64:68] = b'\\x00'*4",
    "                b[84:100] = b'\\x00'*16",
    "                py_hex = hashlib.md5(bytes(b)).hexdigest()",
    "                if py_hex != rune_hex:",
    "                    profile_err[idx] = f'MD5 mismatch rune={rune_hex} py={py_hex}'",
    "            elif kind == 'FWD':",
    "                path, sp, intent_s, tol_tag, inp_s, out_s = parts[2:]",
    "                intent = int(intent_s)",
    "                inp = [float(x) for x in inp_s.split(',')]",
    "                rune_xyz = [float(x) for x in out_s.split(',')]",
    "                lcms_in = [x * 100.0 for x in inp] if sp == 'CMYK' else inp",
    "                xk = ('FWD', path, sp, intent)",
    "                if xk not in xforms:",
    "                    pp = get_prof(path)",
    "                    xforms[xk] = lcms.cmsCreateTransform(pp, FMT[sp], xyz_for(pp), FMT['XYZ'], intent, FLAGS)",
    "                t = xforms[xk]",
    "                if not t: raise RuntimeError(f'lcms transform failed for {path}')",
    "                arr_in = (ctypes.c_double * len(lcms_in))(*lcms_in)",
    "                arr_out = (ctypes.c_double * 3)()",
    "                lcms.cmsDoTransform(t, arr_in, arr_out, 1)",
    "                de = ciede2000(xyz_to_lab(*rune_xyz), xyz_to_lab(arr_out[0], arr_out[1], arr_out[2]))",
    "                profile_max_de[idx] = max(profile_max_de.get(idx, 0.0), de)",
    "                tol = 0.25 if tol_tag == 'CMYK4D' else 0.05",
    "                if de > tol:",
    "                    profile_err[idx] = f'FWD dE00={de:.4f} > {tol} on inp={inp} rune={rune_xyz} lcms={[round(arr_out[i],6) for i in range(3)]}'",
    "            elif kind == 'ABST':",
    "                path, inp_s, out_s = parts[2:]",
    "                inp = [float(x) for x in inp_s.split(',')]",
    "                rune_lab = [float(x) for x in out_s.split(',')]",
    "                xk = ('ABST', path)",
    "                if xk not in xforms:",
    "                    arr_p = (ctypes.c_void_p * 3)(lab_prof, get_prof(path), lab_prof)",
    "                    xforms[xk] = lcms.cmsCreateMultiprofileTransform(arr_p, 3, FMT['Lab'], FMT['Lab'], 0, FLAGS)",
    "                t = xforms[xk]",
    "                if not t: raise RuntimeError(f'lcms abstract transform failed for {path}')",
    "                arr_in = (ctypes.c_double * 3)(*inp)",
    "                arr_out = (ctypes.c_double * 3)()",
    "                lcms.cmsDoTransform(t, arr_in, arr_out, 1)",
    "                de = ciede2000(rune_lab, [arr_out[0], arr_out[1], arr_out[2]])",
    "                profile_max_de[idx] = max(profile_max_de.get(idx, 0.0), de)",
    "                if de > 0.05:",
    "                    profile_err[idx] = f'ABST dE00={de:.4f} > 0.05 on inp={inp}'",
    "            elif kind == 'LINK':",
    "                path, src_sp, dst_sp, inp_s, out_s = parts[2:]",
    "                inp = [float(x) for x in inp_s.split(',')]",
    "                rune_out = [float(x) for x in out_s.split(',')]",
    "                lcms_in = [x * 100.0 for x in inp] if src_sp == 'CMYK' else inp",
    "                xk = ('LINK', path, src_sp, dst_sp)",
    "                if xk not in xforms:",
    "                    xforms[xk] = lcms.cmsCreateTransform(get_prof(path), FMT[src_sp], None, FMT[dst_sp], 0, FLAGS)",
    "                t = xforms[xk]",
    "                if not t: raise RuntimeError(f'lcms devicelink transform failed for {path}')",
    "                arr_in = (ctypes.c_double * len(lcms_in))(*lcms_in)",
    "                arr_out = (ctypes.c_double * len(rune_out))()",
    "                lcms.cmsDoTransform(t, arr_in, arr_out, 1)",
    "                lcms_out = [arr_out[i] / 100.0 if dst_sp == 'CMYK' else arr_out[i] for i in range(len(rune_out))]",
    "                err_v = max(abs(a - b) for a, b in zip(rune_out, lcms_out))",
    "                tol = 0.03 if src_sp == 'CMYK' else 0.005",
    "                if err_v > tol:",
    "                    profile_err[idx] = f'LINK diff={err_v:.5f} > {tol}'",
    "        except Exception as e:",
    "            profile_err[idx] = str(e).replace('\\t', ' ').replace('\\n', ' ')",
    "",
    "for t in xforms.values(): lcms.cmsDeleteTransform(t)",
    "for p in profs.values(): lcms.cmsCloseProfile(p)",
    "lcms.cmsCloseProfile(xyz_prof_v4)",
    "lcms.cmsCloseProfile(xyz_prof_v2)",
    "lcms.cmsCloseProfile(lab_prof)",
    "",
    "out_lines = []",
    "for idx in sorted(seen_ids, key=lambda s: int(s)):",
    "    if idx in profile_err:",
    "        out_lines.append(f'{idx}\\tFAIL\\t{profile_err[idx]}')",
    "    else:",
    "        mx = profile_max_de.get(idx, 0.0)",
    "        out_lines.append(f'{idx}\\tPASS\\tmax_dE00={mx:.5f}')",
    "with open(sys.argv[2], 'w', encoding='utf-8') as of:",
    "    of.write('\\n'.join(out_lines) + ('\\n' if out_lines else ''))",
    ""
  ]

  fun runOracleChecks (queries : string list, posEntries : (int * string) list)
      : (int * string * string) list =
    withTempDir "iccconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_icc.py")
        val queriesPath = joinPath (dir, "queries.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val () = writeTextFile (scriptPath, lcmsOraclePy)
        val () = writeTextFile (queriesPath, String.concatWith "\n" queries ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote queriesPath ^ " " ^ shQuote outPath ^ " >/dev/null 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          List.map (fn (idx, _) => (idx, "FAIL", "lcms2 oracle helper exited non-zero")) posEntries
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

  fun runOnFiles (files0 : string list, canonicalPaths : string list,
                  oracleEnabled : bool, filterOpt : string option, maxPrint : int) : bool =
    let
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print "FAIL iccconf: no .icc or .icm files found\n";
         false)
      else
        let
          fun isCanonical p = List.exists (fn q => q = p) canonicalPaths
          val useOracle = oracleEnabled andalso hasOracle ()
          val () =
            if oracleEnabled andalso not useOracle then
              print "INFO iccconf: --oracle-check skipped (python3/liblcms2.so.2 unavailable)\n"
            else ()

          val passN = ref 0
          val failN = ref 0
          val skipN = ref 0
          val failuresRev = ref ([] : string list)
          val posEntriesRev = ref ([] : (int * string) list)
          val queryChunksRev = ref ([] : string list list)

          fun loop ([], _) = ()
            | loop (p :: rest, idx) =
                let
                  val res =
                    if isNegativeFile p then checkNegative p
                    else checkPositive (idx, p, isCanonical p, useOracle)
                in
                  case res of
                    NegOk => passN := !passN + 1
                  | PosOk (i, path, qs) =>
                      if useOracle andalso not (List.null qs) then (
                        posEntriesRev := (i, path) :: !posEntriesRev;
                        queryChunksRev := qs :: !queryChunksRev
                      ) else
                        passN := !passN + 1
                  | FileFail msg =>
                      (failN := !failN + 1; failuresRev := msg :: !failuresRev);
                  loop (rest, idx + 1)
                end

          val () = loop (files, 0)
          val posEntries = List.rev (!posEntriesRev)
          val allQueries = List.concat (List.rev (!queryChunksRev))

          val () =
            if useOracle andalso not (List.null posEntries) then
              let
                val oraResults = runOracleChecks (allQueries, posEntries)
                val byIdx = Array.array (List.length files, NONE : (string * string) option)
                val () =
                  List.app (fn (i, v, d) =>
                    if i >= 0 andalso i < Array.length byIdx then
                      Array.update (byIdx, i, SOME (v, d))
                    else ()) oraResults
              in
                List.app (fn (idx, path) =>
                  case Array.sub (byIdx, idx) of
                    SOME ("PASS", _) => passN := !passN + 1
                  | SOME ("SKIP", _) => skipN := !skipN + 1
                  | SOME ("FAIL", detail) =>
                      (failN := !failN + 1;
                       failuresRev := (path ^ ": lcms2 oracle mismatch (" ^ detail ^ ")") :: !failuresRev)
                  | _ =>
                      (failN := !failN + 1;
                       failuresRev := (path ^ ": missing lcms2 oracle result") :: !failuresRev))
                  posEntries
              end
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
          print (status ^ " iccconf: " ^ Int.toString (!passN) ^ " pass, "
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
              (print ("FAIL iccconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnFiles (collectIccFiles dir, [], !oracleRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "iccconf" (fn tmpDir =>
              let
                val scanDir =
                  case !dirRef of
                    SOME d => if isDir d then SOME d else NONE
                  | NONE => if isDir "/usr/share/color/icc" then SOME "/usr/share/color/icc" else NONE
                val sysFiles =
                  case scanDir of
                    SOME d => collectIccFiles d
                  | NONE => []
                val (canonPaths, negPaths) = emitCanonicalAndNegativeProfiles tmpDir
                val allFiles = sysFiles @ canonPaths @ negPaths
              in
                runOnFiles (allFiles, canonPaths, !oracleRef, !filterRef, !maxPrintRef)
              end)
    in
      if ok then () else OS.Process.exit OS.Process.failure
    end
end
