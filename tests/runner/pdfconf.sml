(* Pure-SML PDF 1.7, PDF 2.0 (ISO 32000-2:2020), and PDF/A-4 Conformance Test
   Suite runner supporting external PDF directories and a self-contained
   100-file (80 positive + 20 negative) corpus verified in one batched pass
   across MuPDF mutool, Poppler (pdfinfo, pdftotext), and Ghostscript 10.02
   (docs/plans/lib/pdf.md, M11). *)
structure PdfConfRunner : sig val run : string list -> unit end =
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

  fun isPdfFileName (name : string) : bool =
    String.isSuffix ".pdf" (toLowerAscii name)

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

  fun collectPdfFiles (root : string) : string list =
    let
      val accRev = ref ([] : string list)
      fun walk (dir : string) : unit =
        let val entries = listDirSorted dir handle OS.SysErr _ => []
        in
          List.app
            (fn name =>
              let val full = joinPath (dir, name)
              in
                if isDir full then walk full
                else if isPdfFileName name andalso isReadable full then
                  accRev := full :: !accRev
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

  fun isBytePrefix (pref : Word8Vector.vector, full : Word8Vector.vector) : bool =
    let
      val np = Word8Vector.length pref
      val nf = Word8Vector.length full
    in
      np <= nf andalso
      let
        fun loop i =
          if i >= np then true
          else if Word8Vector.sub (pref, i) <> Word8Vector.sub (full, i) then false
          else loop (i + 1)
      in loop 0 end
    end

  (* ---- Helpers for building self-test PDF corpus ---- *)

  fun pad10 n =
    let val s = Int.toString n
    in CharVector.tabulate (10 - String.size s, fn _ => #"0") ^ s end

  fun buildClassicRawPdf (objs : (int * string) list, rootNum : int, extraTrailer : string)
      : Word8Vector.vector =
    let
      val hdr = "%PDF-1.7\n"
      fun buildBody ([], off, chunks, offs) = (off, String.concat (List.rev chunks), List.rev offs)
        | buildBody ((num, body) :: rest, off, chunks, offs) =
            let val s = Int.toString num ^ " 0 obj\n" ^ body ^ "\nendobj\n"
            in buildBody (rest, off + String.size s, s :: chunks, (num, off) :: offs) end
      val (xrefOff, bodyStr, offs) = buildBody (objs, String.size hdr, [], [])
      val maxNum = List.foldl (fn ((n, _), m) => Int.max (n, m)) 0 objs
      val xrefLines =
        "xref\n0 " ^ Int.toString (maxNum + 1) ^ "\n0000000000 65535 f \n"
        ^ String.concat (List.tabulate (maxNum, fn i =>
            case List.find (fn (n, _) => n = i + 1) offs of
              SOME (_, o') => pad10 o' ^ " 00000 n \n"
            | NONE => "0000000000 65535 f \n"))
      val trailer =
        "trailer\n<< /Size " ^ Int.toString (maxNum + 1)
        ^ (if rootNum > 0 then " /Root " ^ Int.toString rootNum ^ " 0 R" else "")
        ^ extraTrailer ^ " >>\n"
        ^ "startxref\n" ^ Int.toString xrefOff ^ "\n%%EOF\n"
    in
      Byte.stringToBytes (hdr ^ bodyStr ^ xrefLines ^ trailer)
    end

  fun makeSimpleTextDoc (f : PdfFont.standard14, txt : string) : Pdf.document =
    let
      val d0 = Pdf.empty ()
      val (d1, fn1) = Pdf.addFont (d0, "F1", PdfFont.standard14Font f)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
    in
      Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fn1, 12.0),
        PdfContent.MoveText (72.0, 740.0),
        PdfContent.ShowText (Byte.stringToBytes txt),
        PdfContent.EndText
      ])
    end

  fun makeFilteredContentPdf (txt : string, filterObj : PdfCos.obj, parmsOpt : PdfCos.obj option,
                              rawEncoded : Word8Vector.vector) : Word8Vector.vector =
    let
      val d0 = makeSimpleTextDoc (PdfFont.Helvetica, txt)
      val st0 = Pdf.store d0
      val pRef = PdfPage.pageRef (Pdf.getPage (d0, 0))
      val baseDict = [
        ("Filter", filterObj),
        ("Length", PdfCos.Int (Word8Vector.length rawEncoded))
      ]
      val sDict =
        case parmsOpt of
          NONE => baseDict
        | SOME dp => ("DecodeParms", dp) :: baseDict
      val (st1, cRef) = PdfCos.alloc (st0, PdfCos.Stream {dict = sDict, rawData = rawEncoded})
      val pDict = case PdfCos.lookup (st1, pRef) of SOME (PdfCos.Dict d) => d | _ => []
      val st2 = PdfCos.update (st1, pRef, PdfCos.Dict (PdfCos.dictSet (pDict, "Contents", PdfCos.Ref cRef)))
    in
      Pdf.writeWith {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = false,
        deterministicId = true
      } (Pdf.withStore st2 d0)
    end

  fun addPageResource (doc : Pdf.document, pageIdx : int, category : string,
                       resName : string, resObj : PdfCos.obj) : Pdf.document =
    let
      val st0 = Pdf.store doc
      val pRef = PdfPage.pageRef (Pdf.getPage (doc, pageIdx))
      val pDict = case PdfCos.lookup (st0, pRef) of SOME (PdfCos.Dict d) => d | _ => []
      val (resRefOpt, resDict) =
        case PdfCos.dictGet (pDict, "Resources") of
          SOME (PdfCos.Ref r) =>
            (SOME r, case PdfCos.lookup (st0, r) of SOME (PdfCos.Dict d) => d | _ => [])
        | SOME (PdfCos.Dict d) => (NONE, d)
        | _ => (NONE, [])
      val catDict =
        case PdfCos.dictGet (resDict, category) of
          SOME ob => (case PdfCos.resolve (st0, ob) of PdfCos.Dict d => d | _ => [])
        | NONE => []
      val catDict' = PdfCos.dictSet (catDict, resName, resObj)
      val resDict' = PdfCos.dictSet (resDict, category, PdfCos.Dict catDict')
      val st1 =
        case resRefOpt of
          SOME r => PdfCos.update (st0, r, PdfCos.Dict resDict')
        | NONE => PdfCos.update (st0, pRef, PdfCos.Dict (PdfCos.dictSet (pDict, "Resources", PdfCos.Dict resDict')))
    in
      Pdf.withStore st1 doc
    end

  fun makeFilteredImagePdf (labelTxt : string, imgDict : (string * PdfCos.obj) list,
                            imgData : Word8Vector.vector) : Word8Vector.vector =
    let
      val d0 = makeSimpleTextDoc (PdfFont.Helvetica, labelTxt)
      val st0 = Pdf.store d0
      val (st1, imRef) = PdfCos.alloc (st0, PdfCos.Stream {
        dict = PdfCos.dictSet (imgDict, "Length", PdfCos.Int (Word8Vector.length imgData)),
        rawData = imgData
      })
      val d1 = Pdf.withStore st1 d0
      val d2 = addPageResource (d1, 0, "XObject", "ImF", PdfCos.Ref imRef)
      val d3 = Pdf.updatePage (d2, 0, PdfPage.appendOps [
        PdfContent.Save,
        PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 560.0), Geom2d.scale (96.0, 96.0))),
        PdfContent.PaintXObject "ImF",
        PdfContent.Restore
      ])
    in
      Pdf.writeWith {
        version = Pdf.Pdf1_7,
        xref = Pdf.ClassicXref,
        compressStreams = false,
        deterministicId = true
      } d3
    end

  type corpus_expect = {
    path : string,
    expectedTexts : string list,
    checkPdfA4 : bool,
    checkPdf17 : bool,
    prefixBytesOpt : Word8Vector.vector option
  }

  fun firstReadable (paths : string list) : string option =
    List.find isReadable paths

  fun loadOrSynthTtf (paths : string list, fam : string) : OpenType.font =
    case firstReadable paths of
      SOME p => OpenType.parse (readBytesFile p)
    | NONE =>
        let
          val sq = [[
            Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (450.0, 0.0)),
            Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (450.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (450.0, 700.0), Geom2d.pt (50.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
          ]]
        in
          OpenTypeOutline.createTrueType {
            familyName = fam, styleName = "Regular", postScriptName = fam ^ "-Regular",
            unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
            glyphs = List.tabulate (95, fn i => {
              name = "g" ^ Int.toString (32 + i),
              codepoints = [32 + i],
              advanceWidth = 500, lsb = 50,
              contours = if i = 0 then [] else sq
            })
          }
        end

  fun loadOrSynthOtf (paths : string list, fam : string) : OpenType.font =
    case firstReadable paths of
      SOME p => OpenType.parse (readBytesFile p)
    | NONE =>
        let
          val sq = [[
            Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (450.0, 0.0)),
            Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (450.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (450.0, 700.0), Geom2d.pt (50.0, 700.0)),
            Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
          ]]
        in
          OpenTypeOutline.createCff {
            familyName = fam, styleName = "Regular", postScriptName = fam ^ "-Regular",
            unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
            glyphs = List.tabulate (95, fn i => {
              name = "g" ^ Int.toString (32 + i),
              codepoints = [32 + i],
              advanceWidth = 500, lsb = 50,
              contours = if i = 0 then [] else sq
            })
          }
        end

  fun generateSelfTestCorpus (dir : string) : corpus_expect list =
    let
      val expRev = ref ([] : corpus_expect list)
      fun savePos (name : string, bytes : Word8Vector.vector, texts : string list,
                   chkA4 : bool, chk17 : bool, prefOpt : Word8Vector.vector option) =
        let val p = joinPath (dir, name ^ ".pdf")
        in
          writeBytesFile (p, bytes);
          expRev := {
            path = p, expectedTexts = texts, checkPdfA4 = chkA4,
            checkPdf17 = chk17, prefixBytesOpt = prefOpt
          } :: !expRev;
          p
        end
      fun saveSimple (name : string, bytes : Word8Vector.vector, texts : string list) =
        ignore (savePos (name, bytes, texts, false, false, NONE))
      fun saveNeg (name : string, bytes : Word8Vector.vector) =
        writeBytesFile (joinPath (dir, name ^ ".pdf"), bytes)

      val opts17Classic : Pdf.write_options = {
        version = Pdf.Pdf1_7, xref = Pdf.ClassicXref,
        compressStreams = true, deterministicId = true
      }
      val opts17Uncomp : Pdf.write_options = {
        version = Pdf.Pdf1_7, xref = Pdf.ClassicXref,
        compressStreams = false, deterministicId = true
      }
      val opts20Xref : Pdf.write_options = {
        version = Pdf.Pdf2_0, xref = Pdf.XrefStream {useObjectStreams = false},
        compressStreams = true, deterministicId = true
      }
      val opts20ObjStm : Pdf.write_options = {
        version = Pdf.Pdf2_0, xref = Pdf.XrefStream {useObjectStreams = true},
        compressStreams = true, deterministicId = true
      }
      val opts17ObjStm : Pdf.write_options = {
        version = Pdf.Pdf1_7, xref = Pdf.XrefStream {useObjectStreams = true},
        compressStreams = true, deterministicId = true
      }

      (* Load real system .ttf & .otf fonts *)
      val ttSans = loadOrSynthTtf ([
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"
      ], "RuneSans")
      val ttSerif = loadOrSynthTtf ([
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"
      ], "RuneSerif")
      val ttMono = loadOrSynthTtf ([
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"
      ], "RuneMono")
      val otfSans = loadOrSynthOtf ([
        "/usr/share/fonts/opentype/urw-base35/NimbusSans-Regular.otf",
        "/usr/share/fonts/opentype/urw-base35/URWGothic-Book.otf"
      ], "RuneOtfSans")
      val otfSerif = loadOrSynthOtf ([
        "/usr/share/fonts/opentype/urw-base35/NimbusRoman-Regular.otf",
        "/usr/share/fonts/opentype/urw-base35/C059-Roman.otf"
      ], "RuneOtfSerif")

      (* Synthetic astral-capable TrueType & CFF fonts for UTF-16BE surrogate pair tests *)
      val sq = [[
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (550.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (550.0, 0.0), Geom2d.pt (550.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (550.0, 700.0), Geom2d.pt (50.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
      ]]
      val astralSpec : OpenTypeOutline.font_spec = {
        familyName = "RuneAstral", styleName = "Regular", postScriptName = "RuneAstral-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 100,
        glyphs = [
          {name = "space", codepoints = [32], advanceWidth = 300, lsb = 0, contours = []},
          {name = "A", codepoints = [65], advanceWidth = 600, lsb = 50, contours = sq},
          {name = "B", codepoints = [66], advanceWidth = 600, lsb = 50, contours = sq},
          {name = "u1F600", codepoints = [0x1F600], advanceWidth = 800, lsb = 50, contours = sq},
          {name = "u1D400", codepoints = [0x1D400], advanceWidth = 700, lsb = 50, contours = sq},
          {name = "u1F680", codepoints = [0x1F680], advanceWidth = 800, lsb = 50, contours = sq}
        ]
      }
      val astralTT = OpenTypeOutline.createTrueType astralSpec
      val astralCff = OpenTypeOutline.createCff astralSpec

      (* Common test images *)
      val rgb8Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 29 + 13) mod 256))
      }
      val rgba8Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
          case i mod 4 of 0 => 0w210 | 1 => 0w70 | 2 => 0w40 | _ => Word8.fromInt (100 + ((i div 4) * 2) mod 150))
      }
      val rgba16Img = Image.fromBytes {
        width = 6, height = 6, layout = Image.Rgba16,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (6 * 6 * 8, fn i => Word8.fromInt ((i * 37 + 19) mod 256))
      }
      val premulImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
          case i mod 4 of 0 => 0w60 | 1 => 0w80 | 2 => 0w30 | _ => 0w160)
      }
      val p3Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 17 + 5) mod 256))
      }
      val adobeImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.AdobeRgb1998, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 23 + 9) mod 256))
      }
      val linImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 31 + 7) mod 256))
      }
      val pal = Word8Vector.fromList [
        0w240,0w30,0w30,0w255, 0w30,0w200,0w50,0w255,
        0w30,0w60,0w230,0w255, 0w230,0w220,0w40,0w255
      ]
      val idxImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn i => Word8.fromInt ((i + i div 8) mod 4))
      }
      val gray8Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn i => Word8.fromInt ((i * 4) mod 256))
      }
      val gray16Img = Image.fromBytes {
        width = 6, height = 6, layout = Image.Gray16,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (72, fn i => Word8.fromInt ((i * 19) mod 256))
      }
      val pngRgbaBytes = Png.encode rgba8Img
      val pngRgbaDec = Png.decode pngRgbaBytes
      val jpgRgb = Jpeg.encode (Image.fromBytes {
        width = 16, height = 16, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16 * 16 * 3, fn i => Word8.fromInt ((i * 7 + 11) mod 256))
      })
      val jpgCmyk = Jpeg.encode (Image.fromBytes {
        width = 16, height = 16, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16 * 16 * 4, fn i => if i mod 4 = 0 then 0w180 else 0w25)
      })
      val biGray = Image.fromBytes {
        width = 16, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (128, fn i => if (i div 16 + i mod 16) mod 2 = 0 then 0w255 else 0w0)
      }
      val tiffG4Bytes = Tiff.encodeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
        storage = Tiff.Strips 8, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      } biGray

      (* ==== 1. Container / XRef / ObjStm / Incremental Updates (12 files: p01..p12) ==== *)
      val docBase = makeSimpleTextDoc (PdfFont.Helvetica, "Rune Classic XRef 1.7")
      val () = saveSimple ("p01_pdf17_classic_uncomp", Pdf.writeWith opts17Uncomp docBase, ["Rune Classic XRef 1.7"])
      val p02Bytes = Pdf.writeWith opts17Classic docBase
      val () = saveSimple ("p02_pdf17_classic_comp", p02Bytes, ["Rune Classic XRef 1.7"])
      val p03Bytes = Pdf.writeWith opts20Xref (makeSimpleTextDoc (PdfFont.Helvetica, "Rune PDF 2.0 XRefStream"))
      val () = saveSimple ("p03_pdf20_xref_stream", p03Bytes, ["Rune PDF 2.0 XRefStream"])
      val p04Bytes = Pdf.writeWith opts20ObjStm (makeSimpleTextDoc (PdfFont.Helvetica, "Rune PDF 2.0 ObjStm"))
      val () = saveSimple ("p04_pdf20_objstm_small", p04Bytes, ["Rune PDF 2.0 ObjStm"])

      (* p05: >120 indirect objects spanning >=2 /ObjStm chunks *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Multi ObjStm Chunks")
          fun addExtra (i, st) =
            if i >= 125 then st
            else
              let val (st', _) = PdfCos.alloc (st, PdfCos.Dict [("Idx", PdfCos.Int i), ("Tag", PdfCos.Name ("N" ^ Int.toString i))])
              in addExtra (i + 1, st') end
          val dBig = Pdf.withStore (addExtra (0, Pdf.store d0)) d0
        in
          saveSimple ("p05_pdf20_objstm_multi", Pdf.writeWith opts20ObjStm dBig, ["Multi ObjStm Chunks"])
        end

      val () = saveSimple ("p06_pdf17_objstm",
        Pdf.writeWith opts17ObjStm (makeSimpleTextDoc (PdfFont.TimesRoman, "PDF 1.7 ObjStm")),
        ["PDF 1.7 ObjStm"])

      (* p07..p10: 1-rev & 2-rev writeIncremental with EXACT byte-prefix checks! *)
      val inc1ClassicMod =
        let
          val d = Pdf.parse p02Bytes
          val (d', f2) = Pdf.addFont (d, "F2", PdfFont.standard14Font PdfFont.CourierBold)
        in
          PdfEdit.stampPage {
            doc = d', pageIndex = 0, layer = PdfEdit.Overlay,
            ops = [
              PdfContent.BeginText, PdfContent.SetFont (f2, 12.0),
              PdfContent.MoveText (72.0, 700.0),
              PdfContent.ShowText (Byte.stringToBytes "REV1-CLASSIC"),
              PdfContent.EndText
            ]
          }
        end
      val inc1ClassicBytes = Pdf.writeIncremental {original = p02Bytes, modified = inc1ClassicMod}
      val () = ignore (savePos ("p07_inc_1rev_classic", inc1ClassicBytes,
        ["Rune Classic XRef 1.7", "REV1-CLASSIC"], false, false, SOME p02Bytes))

      val inc2ClassicMod =
        let
          val d = Pdf.parse inc1ClassicBytes
          val (d', pNew) = Pdf.addBlankPage (d, PdfPage.letter)
          val (d'', f3) = Pdf.addFont (d', "F3", PdfFont.standard14Font PdfFont.HelveticaBold)
        in
          Pdf.updatePage (d'', pNew, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f3, 14.0),
            PdfContent.MoveText (72.0, 720.0),
            PdfContent.ShowText (Byte.stringToBytes "REV2-CLASSIC-PAGE2"),
            PdfContent.EndText
          ])
        end
      val inc2ClassicBytes = Pdf.writeIncremental {original = inc1ClassicBytes, modified = inc2ClassicMod}
      val () = ignore (savePos ("p08_inc_2rev_classic", inc2ClassicBytes,
        ["Rune Classic XRef 1.7", "REV1-CLASSIC", "REV2-CLASSIC-PAGE2"], false, false, SOME inc1ClassicBytes))

      val inc1XrefMod = PdfEdit.rotatePages (Pdf.parse p03Bytes, [0], 90)
      val inc1XrefBytes = Pdf.writeIncremental {original = p03Bytes, modified = inc1XrefMod}
      val () = ignore (savePos ("p09_inc_1rev_xrefstm", inc1XrefBytes,
        ["Rune PDF 2.0 XRefStream"], false, false, SOME p03Bytes))

      val inc1ObjMod =
        let
          val d = Pdf.parse p04Bytes
          val (d', pNew) = Pdf.addBlankPage (d, PdfPage.a4)
          val (d'', fn2) = Pdf.addFont (d', "FInc", PdfFont.standard14Font PdfFont.Courier)
        in
          Pdf.updatePage (d'', pNew, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (fn2, 12.0),
            PdfContent.MoveText (72.0, 720.0),
            PdfContent.ShowText (Byte.stringToBytes "OBJSTM-REV1"),
            PdfContent.EndText
          ])
        end
      val inc1ObjBytes = Pdf.writeIncremental {original = p04Bytes, modified = inc1ObjMod}
      val inc2ObjMod = PdfEdit.rotatePages (Pdf.parse inc1ObjBytes, [1], 180)
      val inc2ObjBytes = Pdf.writeIncremental {original = inc1ObjBytes, modified = inc2ObjMod}
      val () = ignore (savePos ("p10_inc_2rev_objstm", inc2ObjBytes,
        ["Rune PDF 2.0 ObjStm", "OBJSTM-REV1"], false, false, SOME inc1ObjBytes))

      (* p11: Inherited /Pages tree + multi-stream /Contents *)
      val () =
        let
          val st0 = PdfCos.emptyStore
          val (st1, catRef) = PdfCos.alloc (st0, PdfCos.Null)
          val (st2, rootPagesRef) = PdfCos.alloc (st1, PdfCos.Null)
          val (st3, midPagesRef) = PdfCos.alloc (st2, PdfCos.Null)
          val (st4, fRef) = PdfFont.embedIntoStore (st3, PdfFont.standard14Font PdfFont.Helvetica)
          val c1 = Byte.stringToBytes "BT /F1 12 Tf 72 720 Td (InheritedPartOne) Tj"
          val c2 = Byte.stringToBytes " 0 -18 Td (InheritedPartTwo) Tj ET"
          val (st5, c1Ref) = PdfCos.alloc (st4, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length c1))], rawData = c1})
          val (st6, c2Ref) = PdfCos.alloc (st5, PdfCos.Stream {dict = [("Length", PdfCos.Int (Word8Vector.length c2))], rawData = c2})
          val (st7, pageRef) = PdfCos.alloc (st6, PdfCos.Dict [
            ("Type", PdfCos.Name "Page"),
            ("Parent", PdfCos.Ref midPagesRef),
            ("Contents", PdfCos.Array (Vector.fromList [PdfCos.Ref c1Ref, PdfCos.Ref c2Ref]))
          ])
          val st8 = PdfCos.update (st7, midPagesRef, PdfCos.Dict [
            ("Type", PdfCos.Name "Pages"),
            ("Parent", PdfCos.Ref rootPagesRef),
            ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref pageRef])),
            ("Count", PdfCos.Int 1),
            ("MediaBox", PdfCos.Array (Vector.fromList [PdfCos.Int 0, PdfCos.Int 0, PdfCos.Int 500, PdfCos.Int 750])),
            ("Rotate", PdfCos.Int 90),
            ("Resources", PdfCos.Dict [("Font", PdfCos.Dict [("F1", PdfCos.Ref fRef)])])
          ])
          val st9 = PdfCos.update (st8, rootPagesRef, PdfCos.Dict [
            ("Type", PdfCos.Name "Pages"),
            ("Kids", PdfCos.Array (Vector.fromList [PdfCos.Ref midPagesRef])),
            ("Count", PdfCos.Int 1)
          ])
          val st10 = PdfCos.update (st9, catRef, PdfCos.Dict [
            ("Type", PdfCos.Name "Catalog"),
            ("Pages", PdfCos.Ref rootPagesRef)
          ])
          val d = Pdf.withStore st10 (Pdf.empty ())
        in
          saveSimple ("p11_inherited_pages_tree", Pdf.writeWith opts17Classic d, ["InheritedPartOne", "InheritedPartTwo"])
        end

      (* p12: Page boxes (A4, A3, Letter, Legal), CropBox, Rotations 0/90/180/270 *)
      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val (d2, p1) = Pdf.addBlankPage (d1, PdfPage.a3)
          val (d3, p2) = Pdf.addBlankPage (d2, PdfPage.letter)
          val (d4, p3) = Pdf.addBlankPage (d3, PdfPage.legal)
          fun putTxt (d, idx, rot, cropOpt, t) =
            Pdf.updatePage (d, idx, fn pg =>
              PdfPage.withCropBox cropOpt (PdfPage.withRotation rot (PdfPage.withContents [
                PdfContent.BeginText, PdfContent.SetFont (f1, 12.0),
                PdfContent.MoveText (50.0, 700.0),
                PdfContent.ShowText (Byte.stringToBytes t), PdfContent.EndText
              ] pg)))
          val d5 = putTxt (d4, p0, 0, SOME {llx = 10.0, lly = 10.0, urx = 580.0, ury = 830.0}, "BoxA4Rot0")
          val d6 = putTxt (d5, p1, 90, NONE, "BoxA3Rot90")
          val d7 = putTxt (d6, p2, 180, NONE, "BoxLetterRot180")
          val d8 = putTxt (d7, p3, 270, NONE, "BoxLegalRot270")
        in
          saveSimple ("p12_page_boxes_rotations", Pdf.write d8,
            ["BoxA4Rot0", "BoxA3Rot90", "BoxLetterRot180", "BoxLegalRot270"])
        end

      (* ==== 2. All 7 Stream Filters + Predictors 2 & 10..15 + Chains (16 files: p13..p28) ==== *)
      fun contentBytesFor txt =
        PdfContent.serialize [
          PdfContent.BeginText, PdfContent.SetFont ("F1", 12.0),
          PdfContent.MoveText (72.0, 740.0),
          PdfContent.ShowText (Byte.stringToBytes txt),
          PdfContent.EndText
        ]
      val () = saveSimple ("p13_filter_flate_plain",
        makeFilteredContentPdf ("Filter Flate Plain", PdfCos.Name "FlateDecode", NONE,
          PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} (contentBytesFor "Filter Flate Plain")),
        ["Filter Flate Plain"])

      val rgbRaw8x8 = Image.toCompactBytes rgb8Img
      val predSpecs = [
        ("p14_filter_flate_pred2", 2, Predictor.TiffHorizontal),
        ("p15_filter_flate_pred10", 10, Predictor.PngNone),
        ("p16_filter_flate_pred11", 11, Predictor.PngSub),
        ("p17_filter_flate_pred12", 12, Predictor.PngUp),
        ("p18_filter_flate_pred13", 13, Predictor.PngAverage),
        ("p19_filter_flate_pred14", 14, Predictor.PngPaeth),
        ("p20_filter_flate_pred15", 15, Predictor.PngOptimum)
      ]
      val () = List.app (fn (nm, pCode, pKind) =>
        let
          val enc = PdfFilter.flateEncode {
            level = Deflate.Default,
            predictor = SOME {kind = pKind, columns = 8, colors = 3, bitsPerComponent = 8}
          } rgbRaw8x8
          val d = [
            ("Type", PdfCos.Name "XObject"),
            ("Subtype", PdfCos.Name "Image"),
            ("Width", PdfCos.Int 8),
            ("Height", PdfCos.Int 8),
            ("ColorSpace", PdfCos.Name "DeviceRGB"),
            ("BitsPerComponent", PdfCos.Int 8),
            ("Filter", PdfCos.Name "FlateDecode"),
            ("DecodeParms", PdfCos.Dict [
              ("Predictor", PdfCos.Int pCode),
              ("Columns", PdfCos.Int 8),
              ("Colors", PdfCos.Int 3),
              ("BitsPerComponent", PdfCos.Int 8)
            ])
          ]
          val lbl = "Filter Flate Predictor " ^ Int.toString pCode
        in
          saveSimple (nm, makeFilteredImagePdf (lbl, d, enc), [lbl])
        end) predSpecs

      val () = saveSimple ("p21_filter_lzw_ec1",
        makeFilteredContentPdf ("Filter LZW EarlyChange 1", PdfCos.Name "LZWDecode",
          SOME (PdfCos.Dict [("EarlyChange", PdfCos.Int 1)]),
          Lzw.compress {earlyChange = true} (contentBytesFor "Filter LZW EarlyChange 1")),
        ["Filter LZW EarlyChange 1"])

      val () = saveSimple ("p22_filter_lzw_ec0",
        makeFilteredContentPdf ("Filter LZW EarlyChange 0", PdfCos.Name "LZWDecode",
          SOME (PdfCos.Dict [("EarlyChange", PdfCos.Int 0)]),
          Lzw.compress {earlyChange = false} (contentBytesFor "Filter LZW EarlyChange 0")),
        ["Filter LZW EarlyChange 0"])

      val () = saveSimple ("p23_filter_asciihex",
        makeFilteredContentPdf ("Filter ASCIIHex", PdfCos.Name "ASCIIHexDecode", NONE,
          PdfFilter.asciiHexEncode (contentBytesFor "Filter ASCIIHex")),
        ["Filter ASCIIHex"])

      val () = saveSimple ("p24_filter_ascii85",
        makeFilteredContentPdf ("Filter ASCII85", PdfCos.Name "ASCII85Decode", NONE,
          PdfFilter.ascii85Encode (contentBytesFor "Filter ASCII85")),
        ["Filter ASCII85"])

      val () = saveSimple ("p25_filter_runlength",
        makeFilteredContentPdf ("Filter RunLength", PdfCos.Name "RunLengthDecode", NONE,
          PackBits.compressPdfRunLength (contentBytesFor "Filter RunLength")),
        ["Filter RunLength"])

      (* p26: CCITTFaxDecode Group 3 1D (K=0) *)
      val () =
        let
          val bits16x8 = Word8Vector.fromList [
            0wxAA, 0wx55, 0wx55, 0wxAA, 0wxF0, 0wx0F, 0wx0F, 0wxF0,
            0wxCC, 0wx33, 0wx33, 0wxCC, 0wx81, 0wx7E, 0wx7E, 0wx81
          ]
          val g3Params : Ccitt.params = {
            mode = Ccitt.Group3_1D, columns = 16, rows = SOME 8,
            blackIs1 = false, endOfLine = false, encodedByteAlign = false,
            endOfBlock = true, lsbFirst = false, maxOutput = SOME 65536
          }
          val g3Enc = Ccitt.encode g3Params bits16x8
          val d = [
            ("Type", PdfCos.Name "XObject"),
            ("Subtype", PdfCos.Name "Image"),
            ("Width", PdfCos.Int 16),
            ("Height", PdfCos.Int 8),
            ("ColorSpace", PdfCos.Name "DeviceGray"),
            ("BitsPerComponent", PdfCos.Int 1),
            ("Filter", PdfCos.Name "CCITTFaxDecode"),
            ("DecodeParms", PdfCos.Dict [
              ("K", PdfCos.Int 0),
              ("Columns", PdfCos.Int 16),
              ("Rows", PdfCos.Int 8),
              ("EndOfLine", PdfCos.Bool false),
              ("EncodedByteAlign", PdfCos.Bool false),
              ("EndOfBlock", PdfCos.Bool true),
              ("BlackIs1", PdfCos.Bool false)
            ])
          ]
        in
          saveSimple ("p26_filter_ccitt_g3", makeFilteredImagePdf ("Filter CCITT G3", d, g3Enc), ["Filter CCITT G3"])
        end

      (* p27: CCITTFaxDecode Group 4 (K=-1 via addTiffG4) *)
      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imG4) = Pdf.addTiffG4 (d0, "ImG4", tiffG4Bytes)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0),
            PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Filter CCITT G4"), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 560.0), Geom2d.scale (96.0, 48.0))),
            PdfContent.PaintXObject imG4, PdfContent.Restore
          ])
        in
          saveSimple ("p27_filter_ccitt_g4", Pdf.write d3, ["Filter CCITT G4"])
        end

      (* p28: DCTDecode + chained [/ASCII85Decode /FlateDecode] content stream *)
      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imJ) = Pdf.addJpeg (d0, "ImJ", jpgRgb)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val opsBytes = PdfContent.serialize [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0),
            PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Filter DCT Plus Chain"), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 560.0), Geom2d.scale (96.0, 96.0))),
            PdfContent.PaintXObject imJ, PdfContent.Restore
          ]
          val fl = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} opsBytes
          val a85fl = PdfFilter.ascii85Encode fl
          val st0 = Pdf.store d2
          val (st1, cRef) = PdfCos.alloc (st0, PdfCos.Stream {
            dict = [
              ("Filter", PdfCos.Array (Vector.fromList [PdfCos.Name "ASCII85Decode", PdfCos.Name "FlateDecode"])),
              ("Length", PdfCos.Int (Word8Vector.length a85fl))
            ],
            rawData = a85fl
          })
          val pRef = PdfPage.pageRef (Pdf.getPage (d2, p0))
          val pDict = case PdfCos.lookup (st1, pRef) of SOME (PdfCos.Dict d) => d | _ => []
          val st2 = PdfCos.update (st1, pRef, PdfCos.Dict (PdfCos.dictSet (pDict, "Contents", PdfCos.Ref cRef)))
        in
          saveSimple ("p28_filter_dct_chain", Pdf.writeWith opts17Uncomp (Pdf.withStore st2 d2), ["Filter DCT Plus Chain"])
        end

      (* ==== 3. Fonts: Standard 14 + Real System TTF/OTF Unicode + Astral Surrogates (16 files: p29..p44) ==== *)
      fun makeFontFamilyPdf (name : string, f1, f2, f3, f4, tag : string) =
        let
          val (d0, n1) = Pdf.addFont (Pdf.empty (), "FA", PdfFont.standard14Font f1)
          val (d1, n2) = Pdf.addFont (d0, "FB", PdfFont.standard14Font f2)
          val (d2, n3) = Pdf.addFont (d1, "FC", PdfFont.standard14Font f3)
          val (d3, n4) = Pdf.addFont (d2, "FD", PdfFont.standard14Font f4)
          val (d4, p0) = Pdf.addBlankPage (d3, PdfPage.a4)
          val s1 = tag ^ " Regular"
          val s2 = tag ^ " Bold"
          val s3 = tag ^ " Italic"
          val s4 = tag ^ " BoldItalic"
          val d5 = Pdf.updatePage (d4, p0, PdfPage.withContents [
            PdfContent.BeginText,
            PdfContent.SetFont (n1, 12.0), PdfContent.MoveText (72.0, 740.0), PdfContent.ShowText (Byte.stringToBytes s1),
            PdfContent.SetFont (n2, 12.0), PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (Byte.stringToBytes s2),
            PdfContent.SetFont (n3, 12.0), PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (Byte.stringToBytes s3),
            PdfContent.SetFont (n4, 12.0), PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (Byte.stringToBytes s4),
            PdfContent.EndText
          ])
        in
          saveSimple (name, Pdf.writeWith opts17Classic d5, [s1, s2, s3, s4])
        end

      val () = makeFontFamilyPdf ("p29_std14_helvetica", PdfFont.Helvetica, PdfFont.HelveticaBold, PdfFont.HelveticaOblique, PdfFont.HelveticaBoldOblique, "Helvetica")
      val () = makeFontFamilyPdf ("p30_std14_times", PdfFont.TimesRoman, PdfFont.TimesBold, PdfFont.TimesItalic, PdfFont.TimesBoldItalic, "Times")
      val () = makeFontFamilyPdf ("p31_std14_courier", PdfFont.Courier, PdfFont.CourierBold, PdfFont.CourierOblique, PdfFont.CourierBoldOblique, "Courier")

      val () =
        let
          val (d0, fH) = Pdf.addFont (Pdf.empty (), "FH", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, fS) = Pdf.addFont (d0, "FS", PdfFont.standard14Font PdfFont.Symbol)
          val (d2, fZ) = Pdf.addFont (d1, "FZ", PdfFont.standard14Font PdfFont.ZapfDingbats)
          val (d3, p0) = Pdf.addBlankPage (d2, PdfPage.a4)
          val d4 = Pdf.updatePage (d3, p0, PdfPage.withContents [
            PdfContent.BeginText,
            PdfContent.SetFont (fH, 12.0), PdfContent.MoveText (72.0, 740.0), PdfContent.ShowText (Byte.stringToBytes "Std14 Symbol Dingbats"),
            PdfContent.SetFont (fS, 12.0), PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (Byte.stringToBytes "abg"),
            PdfContent.SetFont (fZ, 12.0), PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (Byte.stringToBytes "123"),
            PdfContent.EndText
          ])
        in
          saveSimple ("p32_std14_symbol_dingbats", Pdf.writeWith opts17Classic d4, ["Std14 Symbol Dingbats"])
        end

      fun makeOtFontPdf (name : string, otFont : OpenType.font, line : string, useKern : bool, opts : Pdf.write_options) =
        let
          val fh = PdfFont.fromOpenType otFont
          val (d0, fn1) = Pdf.addFont (Pdf.empty (), "FOT", fh)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val showOp =
            if useKern then PdfContent.ShowTextAdjusted (PdfFont.encodeKerningUtf8 (fh, line))
            else PdfContent.ShowText (PdfFont.encodeUtf8 (fh, line))
          val d2 = Pdf.updatePage (d1, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (fn1, 14.0),
            PdfContent.MoveText (60.0, 740.0), showOp, PdfContent.EndText
          ])
        in
          saveSimple (name, Pdf.writeWith opts d2, [line])
        end

      val lineLatin = "Caf" ^ Utf8.implode [0x00E9] ^ " na" ^ Utf8.implode [0x00EF] ^ "ve "
                      ^ Utf8.implode [0x00FC, 0x00F1, 0x00E7, 0x0020, 0x20AC]
      val lineGreekCyr = Utf8.implode [
        0x03B1, 0x03B2, 0x03B3, 0x03A9, 0x0020,
        0x041F, 0x0440, 0x0438, 0x0432, 0x0435, 0x0442
      ]
      val lineKern = "AVATAR To Wave LY"
      val lineCffLat = "CFF " ^ Utf8.implode [0x00E9, 0x00F6, 0x2014] ^ " Subset"
      val lineAstralTT = "A" ^ Utf8.implode [0x1F600, 0x1D400, 0x1F680] ^ "B"
      val lineAstralCff = "B" ^ Utf8.implode [0x1F600, 0x1F680] ^ "A"

      val () = makeOtFontPdf ("p33_ttf_unicode_latin", ttSans, lineLatin, false, opts20Xref)
      val () = makeOtFontPdf ("p34_ttf_unicode_greek_cyr", ttSans, lineGreekCyr, false, opts20ObjStm)
      val () = makeOtFontPdf ("p35_ttf_kerning_tj", ttSans, lineKern, true, opts20Xref)
      val () = makeOtFontPdf ("p36_ttf_serif_bold", ttSerif, "Serif Bold " ^ Utf8.implode [0x00E9, 0x00F6], false, opts20Xref)
      val () = makeOtFontPdf ("p37_ttf_mono", ttMono, "Monospace 0123456789", false, opts17Classic)
      val () = makeOtFontPdf ("p38_otf_cff_latin", otfSans, lineCffLat, false, opts20ObjStm)
      val () = makeOtFontPdf ("p39_otf_cff_serif", otfSerif, "Nimbus Roman " ^ Utf8.implode [0x00E9], false, opts20Xref)
      val () = makeOtFontPdf ("p40_otf_cff_kerning", otfSans, "AV To We", true, opts20Xref)
      val () = makeOtFontPdf ("p41_astral_ttf_surrogates", astralTT, lineAstralTT, false, opts20ObjStm)
      val () = makeOtFontPdf ("p42_astral_cff_surrogates", astralCff, lineAstralCff, false, opts20Xref)

      (* p43: Mixed TTF + CFF + Standard 14 multi-page *)
      val () =
        let
          val fh1 = PdfFont.fromOpenType ttSans
          val fh2 = PdfFont.fromOpenType otfSans
          val (d0, fn1) = Pdf.addFont (Pdf.empty (), "FTT", fh1)
          val (d1, fn2) = Pdf.addFont (d0, "FCFF", fh2)
          val (d2, fn3) = Pdf.addFont (d1, "FS14", PdfFont.standard14Font PdfFont.Helvetica)
          val (d3, p0) = Pdf.addBlankPage (d2, PdfPage.a4)
          val (d4, p1) = Pdf.addBlankPage (d3, PdfPage.a4)
          val d5 = Pdf.updatePage (d4, p0, PdfPage.withContents [
            PdfContent.BeginText,
            PdfContent.SetFont (fn1, 13.0), PdfContent.MoveText (60.0, 740.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fh1, lineLatin)),
            PdfContent.SetFont (fn3, 12.0), PdfContent.MoveText (0.0, ~24.0),
            PdfContent.ShowText (Byte.stringToBytes "Mixed Page One"),
            PdfContent.EndText
          ])
          val d6 = Pdf.updatePage (d5, p1, PdfPage.withContents [
            PdfContent.BeginText,
            PdfContent.SetFont (fn2, 13.0), PdfContent.MoveText (60.0, 740.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fh2, lineCffLat)),
            PdfContent.EndText
          ])
        in
          saveSimple ("p43_mixed_ttf_cff_multi", Pdf.writeWith opts20ObjStm d6, [lineLatin, "Mixed Page One", lineCffLat])
        end

      (* p44: >110 distinct Unicode characters exercising multi-chunk (>100) ToUnicode beginbfchar *)
      val () =
        let
          val row1 = Utf8.implode (List.tabulate (40, fn i => 33 + i))
          val row2 = Utf8.implode (List.tabulate (40, fn i => 73 + i))
          val row3 = Utf8.implode (List.tabulate (40, fn i => 0x00C0 + i))
          val fh = PdfFont.fromOpenType ttSans
          val (d0, fn1) = Pdf.addFont (Pdf.empty (), "FM", fh)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val d2 = Pdf.updatePage (d1, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (fn1, 10.0),
            PdfContent.MoveText (40.0, 760.0), PdfContent.ShowText (PdfFont.encodeUtf8 (fh, row1)),
            PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (PdfFont.encodeUtf8 (fh, row2)),
            PdfContent.MoveText (0.0, ~20.0), PdfContent.ShowText (PdfFont.encodeUtf8 (fh, row3)),
            PdfContent.EndText
          ])
        in
          saveSimple ("p44_tounicode_many_glyphs", Pdf.writeWith opts20Xref d2, [row1, row2, row3])
        end

      (* ==== 4. Color-Managed Images: PNG /SMask, /ICCBased, JPEG RGB/CMYK, TIFF G4 (10 files: p45..p54) ==== *)
      fun makeSingleImgPdf (name : string, label : string, img : Image.t, opts : Pdf.write_options) =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imN) = Pdf.addImage (d0, "Im", img)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (60.0, 760.0),
            PdfContent.ShowText (Byte.stringToBytes label), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (60.0, 560.0), Geom2d.scale (120.0, 120.0))),
            PdfContent.PaintXObject imN, PdfContent.Restore
          ])
        in
          saveSimple (name, Pdf.writeWith opts d3, [label])
        end

      val () = makeSingleImgPdf ("p45_img_png_rgba_smask", "PNG RGBA8 SMask", pngRgbaDec, opts20Xref)
      val () = makeSingleImgPdf ("p46_img_rgba16_smask", "RGBA16 SMask", rgba16Img, opts20Xref)
      val () = makeSingleImgPdf ("p47_img_premul_smask", "Premultiplied Alpha SMask", premulImg, opts20Xref)
      val () = makeSingleImgPdf ("p48_img_icc_displayp3", "DisplayP3 ICCBased", p3Img, opts20ObjStm)
      val () = makeSingleImgPdf ("p49_img_icc_adobergb", "AdobeRGB ICCBased", adobeImg, opts20Xref)
      val () = makeSingleImgPdf ("p50_img_icc_linear_srgb", "LinearSRgb ICCBased", linImg, opts20Xref)
      val () = makeSingleImgPdf ("p51_img_indexed8", "Indexed8 Palette", idxImg, opts17Classic)

      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imJ) = Pdf.addJpeg (d0, "ImJ", jpgRgb)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (60.0, 760.0),
            PdfContent.ShowText (Byte.stringToBytes "RGB JPEG DCTDecode"), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (60.0, 560.0), Geom2d.scale (120.0, 120.0))),
            PdfContent.PaintXObject imJ, PdfContent.Restore
          ])
        in
          saveSimple ("p52_img_jpeg_rgb", Pdf.writeWith opts20Xref d3, ["RGB JPEG DCTDecode"])
        end

      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imC) = Pdf.addJpeg (d0, "ImC", jpgCmyk)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (60.0, 760.0),
            PdfContent.ShowText (Byte.stringToBytes "Adobe CMYK JPEG Decode"), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (60.0, 560.0), Geom2d.scale (120.0, 120.0))),
            PdfContent.PaintXObject imC, PdfContent.Restore
          ])
        in
          saveSimple ("p53_img_jpeg_adobe_cmyk", Pdf.writeWith opts17Classic d3, ["Adobe CMYK JPEG Decode"])
        end

      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, imG4) = Pdf.addTiffG4 (d0, "ImG4", tiffG4Bytes)
          val (d2, imG8) = Pdf.addImage (d1, "ImG8", gray8Img)
          val (d3, imG16) = Pdf.addImage (d2, "ImG16", gray16Img)
          val (d4, p0) = Pdf.addBlankPage (d3, PdfPage.a4)
          val d5 = Pdf.updatePage (d4, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (60.0, 760.0),
            PdfContent.ShowText (Byte.stringToBytes "TIFF G4 Gray8 Gray16"), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (60.0, 620.0), Geom2d.scale (80.0, 40.0))),
            PdfContent.PaintXObject imG4, PdfContent.Restore,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (160.0, 620.0), Geom2d.scale (80.0, 80.0))),
            PdfContent.PaintXObject imG8, PdfContent.Restore,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (260.0, 620.0), Geom2d.scale (80.0, 80.0))),
            PdfContent.PaintXObject imG16, PdfContent.Restore
          ])
        in
          saveSimple ("p54_img_tiff_g4_and_gray", Pdf.write d5, ["TIFF G4 Gray8 Gray16"])
        end

      (* ==== 5. Graphics: Geom2d curves/arcs, gradients, ExtGState, clipping, inline image (8 files: p55..p62) ==== *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Geom2d Curves")
          val segs = [
            Geom2d.SegLine (Geom2d.pt (72.0, 500.0), Geom2d.pt (200.0, 500.0)),
            Geom2d.SegQuad (Geom2d.pt (200.0, 500.0), Geom2d.pt (260.0, 620.0), Geom2d.pt (320.0, 500.0)),
            Geom2d.SegCubic (Geom2d.pt (320.0, 500.0), Geom2d.pt (360.0, 420.0),
                             Geom2d.pt (420.0, 580.0), Geom2d.pt (460.0, 500.0))
          ]
          val d1 = Pdf.updatePage (d0, 0, PdfPage.appendOps (
            [PdfContent.Save, PdfContent.SetLineWidth 2.0, PdfContent.SetStrokeRgb (0.1, 0.3, 0.8)]
            @ PdfContent.fromGeom2dSegments segs
            @ [PdfContent.Stroke, PdfContent.Restore]
          ))
        in
          saveSimple ("p55_geom2d_curves", Pdf.write d1, ["Geom2d Curves"])
        end

      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Geom2d Arcs")
          val segs = [
            Geom2d.SegArc {
              from = Geom2d.pt (100.0, 500.0), rx = 80.0, ry = 50.0,
              xAxisRotationDeg = 15.0, largeArc = true, sweep = true,
              to = Geom2d.pt (240.0, 540.0)
            },
            Geom2d.SegLine (Geom2d.pt (240.0, 540.0), Geom2d.pt (100.0, 500.0))
          ]
          val d1 = Pdf.updatePage (d0, 0, PdfPage.appendOps (
            [PdfContent.Save, PdfContent.SetFillRgb (0.85, 0.92, 0.98), PdfContent.SetStrokeRgb (0.1, 0.2, 0.5)]
            @ PdfContent.fromGeom2dSegments segs
            @ [PdfContent.CloseFillStroke, PdfContent.Restore]
          ))
        in
          saveSimple ("p56_geom2d_arcs", Pdf.write d1, ["Geom2d Arcs"])
        end

      (* p57: Axial gradient (/ShadingType 2) *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Axial Gradient")
          val fnObj = PdfCos.Dict [
            ("FunctionType", PdfCos.Int 2),
            ("Domain", PdfCos.Array (Vector.fromList [PdfCos.Real 0.0, PdfCos.Real 1.0])),
            ("C0", PdfCos.Array (Vector.fromList [PdfCos.Real 0.1, PdfCos.Real 0.2, PdfCos.Real 0.8])),
            ("C1", PdfCos.Array (Vector.fromList [PdfCos.Real 0.9, PdfCos.Real 0.4, PdfCos.Real 0.1])),
            ("N", PdfCos.Real 1.0)
          ]
          val shObj = PdfCos.Dict [
            ("ShadingType", PdfCos.Int 2),
            ("ColorSpace", PdfCos.Name "DeviceRGB"),
            ("Coords", PdfCos.Array (Vector.fromList [PdfCos.Real 72.0, PdfCos.Real 500.0, PdfCos.Real 372.0, PdfCos.Real 500.0])),
            ("Function", fnObj),
            ("Extend", PdfCos.Array (Vector.fromList [PdfCos.Bool true, PdfCos.Bool true]))
          ]
          val d1 = addPageResource (d0, 0, "Shading", "ShAx", shObj)
          val d2 = Pdf.updatePage (d1, 0, PdfPage.appendOps [
            PdfContent.Save, PdfContent.Rect (72.0, 460.0, 300.0, 80.0),
            PdfContent.Clip, PdfContent.EndPath, PdfContent.PaintShading "ShAx", PdfContent.Restore
          ])
        in
          saveSimple ("p57_axial_gradient", Pdf.write d2, ["Axial Gradient"])
        end

      (* p58: Radial gradient (/ShadingType 3) *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Radial Gradient")
          val fnObj = PdfCos.Dict [
            ("FunctionType", PdfCos.Int 2),
            ("Domain", PdfCos.Array (Vector.fromList [PdfCos.Real 0.0, PdfCos.Real 1.0])),
            ("C0", PdfCos.Array (Vector.fromList [PdfCos.Real 1.0, PdfCos.Real 0.9, PdfCos.Real 0.2])),
            ("C1", PdfCos.Array (Vector.fromList [PdfCos.Real 0.1, PdfCos.Real 0.5, PdfCos.Real 0.3])),
            ("N", PdfCos.Real 1.0)
          ]
          val shObj = PdfCos.Dict [
            ("ShadingType", PdfCos.Int 3),
            ("ColorSpace", PdfCos.Name "DeviceRGB"),
            ("Coords", PdfCos.Array (Vector.fromList [
              PdfCos.Real 200.0, PdfCos.Real 500.0, PdfCos.Real 10.0,
              PdfCos.Real 200.0, PdfCos.Real 500.0, PdfCos.Real 90.0
            ])),
            ("Function", fnObj),
            ("Extend", PdfCos.Array (Vector.fromList [PdfCos.Bool true, PdfCos.Bool true]))
          ]
          val d1 = addPageResource (d0, 0, "Shading", "ShRad", shObj)
          val d2 = Pdf.updatePage (d1, 0, PdfPage.appendOps [
            PdfContent.Save, PdfContent.Rect (100.0, 400.0, 200.0, 200.0),
            PdfContent.Clip, PdfContent.EndPath, PdfContent.PaintShading "ShRad", PdfContent.Restore
          ])
        in
          saveSimple ("p58_radial_gradient", Pdf.write d2, ["Radial Gradient"])
        end

      (* p59: Clipping, dashes, line caps/joins, even-odd fill *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Clipping And Dashes")
          val d1 = Pdf.updatePage (d0, 0, PdfPage.appendOps [
            PdfContent.Save,
            PdfContent.SetLineWidth 3.0, PdfContent.SetLineCap 1, PdfContent.SetLineJoin 1,
            PdfContent.SetMiterLimit 4.0, PdfContent.SetDash ([6.0, 3.0], 1.5),
            PdfContent.SetStrokeRgb (0.7, 0.1, 0.2), PdfContent.SetFillRgb (0.9, 0.8, 0.2),
            PdfContent.Rect (72.0, 500.0, 120.0, 80.0), PdfContent.Rect (100.0, 520.0, 60.0, 40.0),
            PdfContent.FillEvenOdd,
            PdfContent.MoveTo (72.0, 470.0), PdfContent.LineTo (300.0, 470.0), PdfContent.Stroke,
            PdfContent.Restore
          ])
        in
          saveSimple ("p59_clipping_dashes", Pdf.write d1, ["Clipping And Dashes"])
        end

      (* p60: ExtGState alpha & blend mode *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "ExtGState Alpha")
          val gsObj = PdfCos.Dict [
            ("Type", PdfCos.Name "ExtGState"),
            ("ca", PdfCos.Real 0.5),
            ("CA", PdfCos.Real 0.8),
            ("BM", PdfCos.Name "Multiply")
          ]
          val d1 = addPageResource (d0, 0, "ExtGState", "GS1", gsObj)
          val d2 = Pdf.updatePage (d1, 0, PdfPage.appendOps [
            PdfContent.Save, PdfContent.SetExtGState "GS1",
            PdfContent.SetFillRgb (0.2, 0.6, 0.9), PdfContent.Rect (72.0, 500.0, 100.0, 100.0), PdfContent.Fill,
            PdfContent.SetFillRgb (0.9, 0.3, 0.2), PdfContent.Rect (122.0, 530.0, 100.0, 100.0), PdfContent.Fill,
            PdfContent.Restore
          ])
        in
          saveSimple ("p60_extgstate_alpha", Pdf.write d2, ["ExtGState Alpha"])
        end

      (* p61: CMYK, Gray, and Color.t operators *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "CMYK Gray Color")
          val d1 = Pdf.updatePage (d0, 0, PdfPage.appendOps [
            PdfContent.Save,
            PdfContent.SetFillCmyk (0.8, 0.2, 0.0, 0.1), PdfContent.SetStrokeGray 0.2,
            PdfContent.Rect (72.0, 500.0, 80.0, 60.0), PdfContent.FillStroke,
            PdfContent.setFillColor (Color.fromRgb8 (25, 50, 230)),
            PdfContent.setStrokeColor (Color.fromRgb8 (220, 30, 30)),
            PdfContent.Rect (170.0, 500.0, 80.0, 60.0), PdfContent.FillStroke,
            PdfContent.Restore
          ])
        in
          saveSimple ("p61_cmyk_gray_color", Pdf.write d1, ["CMYK Gray Color"])
        end

      (* p62: Inline image BI .. ID .. EI + Marked content *)
      val () =
        let
          val d0 = makeSimpleTextDoc (PdfFont.Helvetica, "Inline Image Marked")
          val px2x2 = Word8Vector.fromList [0w255,0w0,0w0, 0w0,0w255,0w0, 0w0,0w0,0w255, 0w255,0w255,0w0]
          val d1 = Pdf.updatePage (d0, 0, PdfPage.appendOps [
            PdfContent.BeginMarked "Artifact",
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 520.0), Geom2d.scale (64.0, 64.0))),
            PdfContent.InlineImage {
              dict = [
                ("W", PdfCos.Int 2), ("H", PdfCos.Int 2),
                ("CS", PdfCos.Name "RGB"), ("BPC", PdfCos.Int 8)
              ],
              data = px2x2
            },
            PdfContent.Restore,
            PdfContent.EndMarked
          ])
        in
          saveSimple ("p62_inline_image_marked", Pdf.write d1, ["Inline Image Marked"])
        end

      (* ==== 6. Navigation, XMP, Tagged PDF, PDF/A-4 & PdfValidate (8 files: p63..p70) ==== *)
      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val (d2, p1) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 14.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Outline Chapter 1"), PdfContent.EndText
          ])
          val d4 = Pdf.updatePage (d3, p1, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 14.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Outline Chapter 2"), PdfContent.EndText
          ])
          val d5 = Pdf.withOutlines [
            Pdf.OutlineItem {
              title = "Chapter 1", targetPage = 0, targetY = SOME 800.0, openByDefault = true,
              children = [
                Pdf.OutlineItem {title = "Section 1.1", targetPage = 0, targetY = SOME 740.0, openByDefault = true, children = []}
              ]
            },
            Pdf.OutlineItem {title = "Chapter 2", targetPage = 1, targetY = SOME 800.0, openByDefault = false, children = []}
          ] d4
        in
          saveSimple ("p63_outlines_nested", Pdf.write d5, ["Outline Chapter 1", "Outline Chapter 2"])
        end

      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val (d2, p1) = Pdf.addBlankPage (d1, PdfPage.a4)
          val d3 = Pdf.updatePage (d2, p0, fn pg =>
            PdfPage.withAnnotations [
              PdfPage.LinkUri {rect = {llx = 72.0, lly = 730.0, urx = 240.0, ury = 755.0}, uri = "https://example.org/rune"},
              PdfPage.LinkPage {rect = {llx = 72.0, lly = 700.0, urx = 240.0, ury = 720.0}, targetPage = 1, targetY = SOME 750.0}
            ] (PdfPage.withContents [
              PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (72.0, 740.0),
              PdfContent.ShowText (Byte.stringToBytes "Link Source Page"), PdfContent.EndText
            ] pg))
          val d4 = Pdf.updatePage (d3, p1, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Link Target Page"), PdfContent.EndText
          ])
        in
          saveSimple ("p64_link_annotations", Pdf.write d4, ["Link Source Page", "Link Target Page"])
        end

      val fullXmp : Pdf.xmp_info = {
        title = SOME ("Rune XMP Metadata " ^ Utf8.implode [0x2014] ^ " UTF-8"),
        authors = ["Alice", "Bob"],
        subject = SOME "PDF 2.0 Conformance",
        keywords = ["pdf", "xmp", "rune"],
        creatorTool = SOME "Rune PDF",
        producer = SOME "Rune 1.0",
        createDate = SOME "2026-12-07T10:00:00Z",
        modifyDate = SOME "2026-12-07T11:00:00Z",
        pdfaPart = NONE
      }
      val () = saveSimple ("p65_xmp_metadata",
        Pdf.write (Pdf.withXmpMetadata fullXmp (makeSimpleTextDoc (PdfFont.Helvetica, "XMP Metadata Stream"))),
        ["XMP Metadata Stream"])

      val () =
        let
          val (d0, f1) = Pdf.addFont (Pdf.empty (), "F1", PdfFont.standard14Font PdfFont.Helvetica)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val d2 = Pdf.updatePage (d1, p0, PdfPage.withContents [
            PdfContent.BeginMarkedProps ("H1", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
            PdfContent.BeginText, PdfContent.SetFont (f1, 16.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (Byte.stringToBytes "Tagged Heading"), PdfContent.EndText,
            PdfContent.EndMarked,
            PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 1)]),
            PdfContent.BeginText, PdfContent.SetFont (f1, 12.0), PdfContent.MoveText (72.0, 710.0),
            PdfContent.ShowText (Byte.stringToBytes "Tagged Paragraph"), PdfContent.EndText,
            PdfContent.EndMarked
          ])
          val d3 = Pdf.withStructTree (Pdf.StructElem {
            role = "Document", lang = SOME "en", altText = NONE, pageIndex = NONE, mcid = NONE,
            children = [
              Pdf.StructElem {role = "H1", lang = NONE, altText = NONE, pageIndex = SOME 0, mcid = SOME 0, children = []},
              Pdf.StructElem {role = "P", lang = NONE, altText = NONE, pageIndex = SOME 0, mcid = SOME 1, children = []}
            ]
          }) d2
        in
          saveSimple ("p66_tagged_struct_tree", Pdf.write d3, ["Tagged Heading", "Tagged Paragraph"])
        end

      val pdfa4Xmp : Pdf.xmp_info = {
        title = SOME "Rune PDF/A-4 Conformance",
        authors = ["Rune"],
        subject = SOME "ISO 19005-4",
        keywords = ["pdfa4"],
        creatorTool = SOME "Rune",
        producer = SOME "Rune PDF",
        createDate = SOME "2026-12-07T00:00:00Z",
        modifyDate = SOME "2026-12-07T00:00:00Z",
        pdfaPart = SOME (4, "")
      }
      val srgbIntent : Pdf.output_intent = {
        subtype = "GTS_PDFA1",
        outputConditionIdentifier = "sRGB",
        info = "sRGB IEC61966-2-1",
        registryName = SOME "http://www.color.org",
        destOutputProfile = Icc.srgbProfile ()
      }

      (* p67: PDF/A-4 valid with embedded TrueType font *)
      val () =
        let
          val fh = PdfFont.fromOpenType ttSans
          val (d0, fn1) = Pdf.addFont (Pdf.empty (), "FTT", fh)
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val txt = "PDFA4 TrueType " ^ Utf8.implode [0x00E9]
          val d2 = Pdf.updatePage (d1, p0, PdfPage.withContents [
            PdfContent.SetFillRgb (0.1, 0.1, 0.1),
            PdfContent.BeginText, PdfContent.SetFont (fn1, 14.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fh, txt)), PdfContent.EndText
          ])
          val d3 = Pdf.withOutputIntents [srgbIntent] (Pdf.withXmpMetadata pdfa4Xmp d2)
        in
          ignore (savePos ("p67_pdfa4_srgb_ttf", Pdf.writeWith opts20ObjStm d3, [txt], true, false, NONE))
        end

      (* p68: PDF/A-4 valid with embedded CFF font + DisplayP3 ICCBased image *)
      val () =
        let
          val fh = PdfFont.fromOpenType otfSans
          val (d0, fn1) = Pdf.addFont (Pdf.empty (), "FCFF", fh)
          val (d1, imP3) = Pdf.addImage (d0, "ImP3", p3Img)
          val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
          val txt = "PDFA4 CFF DisplayP3"
          val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
            PdfContent.BeginText, PdfContent.SetFont (fn1, 14.0), PdfContent.MoveText (72.0, 740.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fh, txt)), PdfContent.EndText,
            PdfContent.Save,
            PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 560.0), Geom2d.scale (96.0, 96.0))),
            PdfContent.PaintXObject imP3, PdfContent.Restore
          ])
          val d4 = Pdf.withOutputIntents [srgbIntent] (Pdf.withXmpMetadata pdfa4Xmp d3)
        in
          ignore (savePos ("p68_pdfa4_p3_cff", Pdf.writeWith opts20Xref d4, [txt], true, false, NONE))
        end

      (* p69: Multi-page Tagged PDF/A-4 with outlines, links, RGBA SMask, JPEG, TIFF G4 *)
      val () =
        let
          val fhT = PdfFont.fromOpenType ttSans
          val fhC = PdfFont.fromOpenType otfSans
          val (d0, fnT) = Pdf.addFont (Pdf.empty (), "FTT", fhT)
          val (d1, fnC) = Pdf.addFont (d0, "FCFF", fhC)
          val (d2, imA) = Pdf.addImage (d1, "ImA", rgba8Img)
          val (d3, imJ) = Pdf.addJpeg (d2, "ImJ", jpgRgb)
          val (d4, imG) = Pdf.addTiffG4 (d3, "ImG", tiffG4Bytes)
          val (d5, p0) = Pdf.addBlankPage (d4, PdfPage.a4)
          val (d6, p1) = Pdf.addBlankPage (d5, PdfPage.a4)
          val d7 = Pdf.updatePage (d6, p0, fn pg =>
            PdfPage.withAnnotations [
              PdfPage.LinkUri {rect = {llx = 60.0, lly = 730.0, urx = 260.0, ury = 755.0}, uri = "https://example.org/pdfa4"}
            ] (PdfPage.withContents [
              PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
              PdfContent.BeginText, PdfContent.SetFont (fnT, 14.0), PdfContent.MoveText (60.0, 740.0),
              PdfContent.ShowText (PdfFont.encodeUtf8 (fhT, lineLatin)), PdfContent.EndText,
              PdfContent.EndMarked,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (60.0, 560.0), Geom2d.scale (80.0, 80.0))),
              PdfContent.PaintXObject imA, PdfContent.Restore,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (160.0, 560.0), Geom2d.scale (80.0, 80.0))),
              PdfContent.PaintXObject imJ, PdfContent.Restore,
              PdfContent.Save,
              PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (260.0, 560.0), Geom2d.scale (80.0, 40.0))),
              PdfContent.PaintXObject imG, PdfContent.Restore
            ] pg))
          val d8 = Pdf.updatePage (d7, p1, PdfPage.withContents [
            PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
            PdfContent.BeginText, PdfContent.SetFont (fnC, 14.0), PdfContent.MoveText (60.0, 740.0),
            PdfContent.ShowText (PdfFont.encodeUtf8 (fhC, lineCffLat)), PdfContent.EndText,
            PdfContent.EndMarked
          ])
          val d9 = Pdf.withStructTree (Pdf.StructElem {
            role = "Document", lang = SOME "en", altText = NONE, pageIndex = NONE, mcid = NONE,
            children = [
              Pdf.StructElem {role = "P", lang = NONE, altText = NONE, pageIndex = SOME 0, mcid = SOME 0, children = []},
              Pdf.StructElem {role = "P", lang = NONE, altText = NONE, pageIndex = SOME 1, mcid = SOME 0, children = []}
            ]
          }) (Pdf.withOutlines [
            Pdf.OutlineItem {title = "P1", targetPage = 0, targetY = SOME 800.0, openByDefault = true, children = []},
            Pdf.OutlineItem {title = "P2", targetPage = 1, targetY = SOME 800.0, openByDefault = true, children = []}
          ] (Pdf.withOutputIntents [srgbIntent] (Pdf.withXmpMetadata pdfa4Xmp d8)))
        in
          ignore (savePos ("p69_pdfa4_tagged_full", Pdf.writeWith opts20ObjStm d9,
            [lineLatin, lineCffLat], true, false, NONE))
        end

      val () = ignore (savePos ("p70_pdf17_valid_profile",
        Pdf.writeWith opts17Classic (makeSimpleTextDoc (PdfFont.TimesRoman, "Valid PDF 1.7")),
        ["Valid PDF 1.7"], false, true, NONE))

      (* ==== 7. PdfEdit Structural Modification (7 files: p71..p77) ==== *)
      val docA = makeSimpleTextDoc (PdfFont.Helvetica, "DocAlpha")
      val docB = makeSimpleTextDoc (PdfFont.TimesRoman, "DocBeta")
      val docC = makeSimpleTextDoc (PdfFont.Courier, "DocGamma")
      val merged3 = PdfEdit.merge [docA, docB, docC]
      val () = saveSimple ("p71_edit_merge_3docs", Pdf.write merged3, ["DocAlpha", "DocBeta", "DocGamma"])
      val () = saveSimple ("p72_edit_extract_pages", Pdf.write (PdfEdit.extractPages (merged3, [2, 0])), ["DocGamma", "DocAlpha"])
      val () = saveSimple ("p73_edit_reorder_pages", Pdf.write (PdfEdit.reorderPages (merged3, [2, 0, 1])), ["DocGamma", "DocAlpha", "DocBeta"])
      val () = saveSimple ("p74_edit_rotate_pages", Pdf.write (PdfEdit.rotatePages (merged3, [0, 2], 90)), ["DocAlpha", "DocBeta", "DocGamma"])

      val () =
        let
          val (d0, fSt) = Pdf.addFont (docA, "FSt", PdfFont.standard14Font PdfFont.HelveticaBold)
          val d1 = PdfEdit.stampPage {
            doc = d0, pageIndex = 0, layer = PdfEdit.Underlay,
            ops = [PdfContent.SetFillRgb (0.95, 0.95, 0.85), PdfContent.Rect (60.0, 720.0, 200.0, 40.0), PdfContent.Fill]
          }
          val d2 = PdfEdit.stampPage {
            doc = d1, pageIndex = 0, layer = PdfEdit.Overlay,
            ops = [
              PdfContent.BeginText, PdfContent.SetFont (fSt, 16.0), PdfContent.MoveText (72.0, 680.0),
              PdfContent.ShowText (Byte.stringToBytes "STAMPED-OVERLAY"), PdfContent.EndText
            ]
          }
        in
          saveSimple ("p75_edit_stamp_page", Pdf.write d2, ["DocAlpha", "STAMPED-OVERLAY"])
        end

      val () =
        let
          val wmDoc = makeSimpleTextDoc (PdfFont.HelveticaBold, "WATERMARK-FORM")
          val (withForm, formRef) = PdfEdit.pageToFormXObject (docA, wmDoc, 0)
          val stamped = PdfEdit.stampFormXObject {
            doc = withForm, pageIndex = 0, layer = PdfEdit.Overlay,
            formRef = formRef,
            transform = Geom2d.mul (Geom2d.translate (40.0, ~120.0), Geom2d.scale (0.8, 0.8))
          }
        in
          saveSimple ("p76_edit_stamp_form_xobj", Pdf.write stamped, ["DocAlpha", "WATERMARK-FORM"])
        end

      val () =
        let
          val st0 = Pdf.store docA
          val (st1, _) = PdfCos.alloc (st0, PdfCos.Dict [("Orphan1", PdfCos.Int 111)])
          val (st2, _) = PdfCos.alloc (st1, PdfCos.Dict [("Orphan2", PdfCos.Int 222)])
          val gced = PdfEdit.gcUnreachable (Pdf.withStore st2 docA)
        in
          saveSimple ("p77_edit_gc_unreachable", Pdf.write gced, ["DocAlpha"])
        end

      (* ==== 8. External Generators (Ghostscript / MuPDF / Poppler) -> Rune parse & re-export (3 files: p78..p80) ==== *)
      val () =
        if isExec "/usr/bin/gs" andalso isExec "/usr/bin/mutool" andalso isExec "/usr/bin/pdftocairo" then
          let
            val psPath = joinPath (dir, ".gen_ext.ps")
            val gsRawPath = joinPath (dir, ".ext_gs_raw.pdf")
            val muRawPath = joinPath (dir, ".ext_mu_raw.pdf")
            val popRawPath = joinPath (dir, ".ext_pop_raw.pdf")
            val () = writeTextFile (psPath,
              "%!PS-Adobe-3.0\n"
              ^ "/Helvetica findfont 14 scalefont setfont\n"
              ^ "72 720 moveto (Ghostscript Ext Page One) show\n"
              ^ "showpage\n"
              ^ "/Helvetica findfont 14 scalefont setfont\n"
              ^ "72 720 moveto (Ghostscript Ext Page Two) show\n"
              ^ "showpage\n")
            val s1 = OS.Process.system ("/usr/bin/gs -q -dBATCH -dNOPAUSE -sDEVICE=pdfwrite -sOutputFile="
                                        ^ shQuote gsRawPath ^ " " ^ shQuote psPath ^ " >/dev/null 2>&1")
            val s2 = OS.Process.system ("/usr/bin/mutool clean -gggg -z "
                                        ^ shQuote gsRawPath ^ " " ^ shQuote muRawPath ^ " >/dev/null 2>&1")
            val s3 = OS.Process.system ("/usr/bin/pdftocairo -pdf "
                                        ^ shQuote gsRawPath ^ " " ^ shQuote popRawPath ^ " >/dev/null 2>&1")
          in
            if OS.Process.isSuccess s1 andalso OS.Process.isSuccess s2 andalso OS.Process.isSuccess s3 then
              let
                val gsBytes = readBytesFile gsRawPath
                val gsDoc = Pdf.parse gsBytes
                val (gsF, fSt) = Pdf.addFont (gsDoc, "FInc", PdfFont.standard14Font PdfFont.CourierBold)
                val gsMod = PdfEdit.stampPage {
                  doc = gsF, pageIndex = 0, layer = PdfEdit.Overlay,
                  ops = [
                    PdfContent.BeginText, PdfContent.SetFont (fSt, 12.0),
                    PdfContent.MoveText (72.0, 680.0),
                    PdfContent.ShowText (Byte.stringToBytes "RUNE-GS-INC"),
                    PdfContent.EndText
                  ]
                }
                val gsIncBytes = Pdf.writeIncremental {original = gsBytes, modified = gsMod}
                val () = ignore (savePos ("p78_ext_gs_inc", gsIncBytes,
                  ["Ghostscript Ext Page One", "RUNE-GS-INC", "Ghostscript Ext Page Two"],
                  false, false, SOME gsBytes))

                val muDoc = Pdf.parse (readBytesFile muRawPath)
                val () = saveSimple ("p79_ext_mupdf_reexport", Pdf.writeWith opts20ObjStm muDoc,
                  ["Ghostscript Ext Page One", "Ghostscript Ext Page Two"])

                val popDoc = Pdf.parse (readBytesFile popRawPath)
                val () = saveSimple ("p80_ext_poppler_reexport", Pdf.writeWith opts20Xref popDoc,
                  ["Ghostscript Ext Page One", "Ghostscript Ext Page Two"])
              in
                ()
              end
            else
              (saveSimple ("p78_ext_fallback_1", Pdf.write docA, ["DocAlpha"]);
               saveSimple ("p79_ext_fallback_2", Pdf.write docB, ["DocBeta"]);
               saveSimple ("p80_ext_fallback_3", Pdf.write docC, ["DocGamma"]));
            (OS.FileSys.remove psPath handle OS.SysErr _ => ());
            (OS.FileSys.remove gsRawPath handle OS.SysErr _ => ());
            (OS.FileSys.remove muRawPath handle OS.SysErr _ => ());
            (OS.FileSys.remove popRawPath handle OS.SysErr _ => ())
          end
        else
          (saveSimple ("p78_ext_fallback_1", Pdf.write docA, ["DocAlpha"]);
           saveSimple ("p79_ext_fallback_2", Pdf.write docB, ["DocBeta"]);
           saveSimple ("p80_ext_fallback_3", Pdf.write docC, ["DocGamma"]))

      (* ==== 9. 20 Negative Malformed / Encrypted / Cyclic / Bomb PDF Cases ==== *)
      val () = saveNeg ("x01_empty", Word8Vector.fromList [])
      val () = saveNeg ("x02_missing_header", Byte.stringToBytes "NOT-A-PDF-FILE\n1 0 obj\n<<>>\nendobj\n%%EOF\n")
      val () = saveNeg ("x03_missing_startxref", Byte.stringToBytes "%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n")
      val () = saveNeg ("x04_corrupt_xref_table", Byte.stringToBytes (
        "%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\nxref\n0 2\nGARBAGE LINE HERE\ntrailer\n<< /Size 2 /Root 1 0 R >>\nstartxref\n45\n%%EOF\n"))
      val () = saveNeg ("x05_oob_startxref", Byte.stringToBytes (
        "%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\nstartxref\n999999\n%%EOF\n"))

      (* x06: Cyclic /Prev chain pointing to its own xref offset *)
      val () =
        let
          val hdr = "%PDF-1.7\n"
          val o1 = "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"
          val o2 = "2 0 obj\n<< /Type /Pages /Kids [] /Count 0 >>\nendobj\n"
          val xOff = String.size hdr + String.size o1 + String.size o2
          val body =
            hdr ^ o1 ^ o2
            ^ "xref\n0 3\n0000000000 65535 f \n"
            ^ pad10 (String.size hdr) ^ " 00000 n \n"
            ^ pad10 (String.size hdr + String.size o1) ^ " 00000 n \n"
            ^ "trailer\n<< /Size 3 /Root 1 0 R /Prev " ^ Int.toString xOff ^ " >>\n"
            ^ "startxref\n" ^ Int.toString xOff ^ "\n%%EOF\n"
        in
          saveNeg ("x06_cyclic_prev", Byte.stringToBytes body)
        end

      val () = saveNeg ("x07_cyclic_pages_2node", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, "<< /Type /Pages /Kids [2 0 R] /Count 1 >>")
      ], 1, ""))
      val () = saveNeg ("x08_cyclic_pages_self", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [2 0 R] /Count 1 >>")
      ], 1, ""))
      val () = saveNeg ("x09_encrypted_trailer", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [] /Count 0 >>")
      ], 1, " /Encrypt << /Filter /Standard /V 4 >>"))
      val () = saveNeg ("x10_encrypted_crypt_filter", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, "<< /Filter /Crypt /DecodeParms << /Name /StdCF >> /Length 6 >>\nstream\nsecret\nendstream")
      ], 1, ""))
      val () = saveNeg ("x11_corrupt_objstm", Byte.stringToBytes (
        "%PDF-1.7\n1 0 obj\n<< /Type /ObjStm /N 1 /First 5 /Filter /FlateDecode /Length 4 >>\nstream\nxxxx\nendstream\nendobj\n"
        ^ "2 0 obj\n<< /Type /XRef /Size 3 /W [1 2 1] /Root 1 0 R /Length 12 >>\nstream\n"
        ^ "\000\000\000\000\001\000\009\000\002\000\001\000"
        ^ "\nendstream\nendobj\nstartxref\n111\n%%EOF\n"))
      val () = saveNeg ("x12_corrupt_xref_stream", Byte.stringToBytes (
        "%PDF-2.0\n1 0 obj\n<< /Type /XRef /Size 2 /W [1 2 1] /Filter /FlateDecode /Length 4 >>\nstream\nzzzz\nendstream\nendobj\nstartxref\n9\n%%EOF\n"))
      val () = saveNeg ("x13_missing_root", buildClassicRawPdf ([
        (1, "<< /Type /Pages /Kids [] /Count 0 >>")
      ], 0, ""))
      val () = saveNeg ("x14_truncated_stream", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, "<< /Length 99999 >>\nstream\nshort")
      ], 1, ""))
      val () = saveNeg ("x15_malformed_dict", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R")
      ], 1, ""))
      val () = saveNeg ("x16_malformed_array", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R /Count 1 >>")
      ], 1, ""))
      val () = saveNeg ("x17_corrupt_flate_stream", buildClassicRawPdf ([
        (1, "<< /Type /Catalog /Pages 2 0 R >>"),
        (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
        (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
        (4, "<< /Filter /FlateDecode /Length 4 >>\nstream\n\120\156\255\255\nendstream")
      ], 1, ""))

      (* bomb_flate_output: 256 KiB of zeros compressed to ~300 bytes *)
      val () =
        let
          val zeros = Word8Vector.tabulate (256 * 1024, fn _ => 0w0)
          val enc = PdfFilter.flateEncode {level = Deflate.Best, predictor = NONE} zeros
          val d0 = Pdf.empty ()
          val (d1, p0) = Pdf.addBlankPage (d0, PdfPage.a4)
          val st0 = Pdf.store d1
          val (st1, bRef) = PdfCos.alloc (st0, PdfCos.Stream {
            dict = [("Filter", PdfCos.Name "FlateDecode"), ("Length", PdfCos.Int (Word8Vector.length enc))],
            rawData = enc
          })
          val pRef = PdfPage.pageRef (Pdf.getPage (d1, p0))
          val pDict = case PdfCos.lookup (st1, pRef) of SOME (PdfCos.Dict d) => d | _ => []
          val st2 = PdfCos.update (st1, pRef, PdfCos.Dict (PdfCos.dictSet (pDict, "Contents", PdfCos.Ref bRef)))
        in
          saveNeg ("bomb_flate_output", Pdf.writeWith {
            version = Pdf.Pdf2_0, xref = Pdf.XrefStream {useObjectStreams = false},
            compressStreams = false, deterministicId = false
          } (Pdf.withStore st2 d1))
        end

      (* bomb_filter_depth: 12 chained /FlateDecode filters (> maxFilterDepth 8) *)
      val () =
        let
          val flNames = String.concat (List.tabulate (12, fn _ => "/FlateDecode "))
        in
          saveNeg ("bomb_filter_depth", buildClassicRawPdf ([
            (1, "<< /Type /Catalog /Pages 2 0 R >>"),
            (2, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
            (3, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>"),
            (4, "<< /Filter [" ^ flNames ^ "] /Length 0 >>\nstream\n\nendstream")
          ], 1, ""))
        end

      (* bomb_cos_nesting: 150-deep nested COS array (> 128) *)
      val () =
        let
          val deep = CharVector.tabulate (150, fn _ => #"[") ^ "1" ^ CharVector.tabulate (150, fn _ => #"]")
        in
          saveNeg ("bomb_cos_nesting", buildClassicRawPdf ([
            (1, "<< /Type /Catalog /Pages 2 0 R /Extra " ^ deep ^ " >>"),
            (2, "<< /Type /Pages /Kids [] /Count 0 >>")
          ], 1, ""))
        end
    in
      List.rev (!expRev)
    end

  (* ---- Core PDF checks ---- *)

  type oracle_item = {
    idx : int,
    path : string,
    pageCount : int,
    expectedTexts : string list
  }

  datatype file_result =
      NegOk
    | PosOk of oracle_item
    | FileFail of string

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
      val base = toLowerAscii (OS.Path.file path)
      val lim : Pdf.limits =
        if String.isPrefix "bomb_flate" base then
          {maxObjects = 200000, maxPages = 10000, maxStreamBytes = 65536, maxFilterDepth = 8, maxRefDepth = 64}
        else Pdf.defaultLimits
      val fLim : PdfFilter.limits = {
        maxOutputBytes = #maxStreamBytes lim,
        maxChainDepth = #maxFilterDepth lim
      }
    in
      (let
         val doc = Pdf.parseWithLimits lim bytes
         val nP = Pdf.pageCount doc
         val st = Pdf.store doc
         fun scanPages i =
           if i >= nP then ()
           else
             let val pg = Pdf.getPage (doc, i)
             in
               ignore (PdfPage.parseContents pg);
               ignore (Pdf.extractPageText (doc, i));
               scanPages (i + 1)
             end
         val () = scanPages 0
         val () =
           List.app (fn r =>
             case PdfCos.lookup (st, r) of
               SOME (PdfCos.Stream {dict, rawData}) =>
                 ignore (PdfFilter.decodeStream fLim (st, dict, rawData))
             | _ => ()) (PdfCos.objectRefs st)
       in
         FileFail (path ^ ": negative PDF unexpectedly parsed and decoded without PdfError")
       end
       handle PdfCos.PdfError _ => NegOk
            | ex => FileFail (path ^ ": negative PDF raised non-PdfError " ^ General.exnMessage ex))
    end
    handle ex => FileFail (path ^ ": failed to read file: " ^ General.exnMessage ex)

  fun findExpect (exps : corpus_expect list, path : string) : corpus_expect option =
    List.find (fn e => #path e = path) exps

  fun checkPositive (idx : int, path : string, expOpt : corpus_expect option) : file_result =
    (let
       val bytes = readBytesFile path
       val prefErrOpt =
         case expOpt of
           SOME {prefixBytesOpt = SOME pref, ...} =>
             if isBytePrefix (pref, bytes) then NONE
             else SOME (path ^ ": writeIncremental did not preserve exact original byte prefix")
         | _ => NONE
     in
       case prefErrOpt of
         SOME msg => FileFail msg
       | NONE =>
           let
             val doc = Pdf.parse bytes
             val nP = Pdf.pageCount doc
           in
             if nP < 1 then
               FileFail (path ^ ": parsed PDF has 0 pages")
             else
               let
                 (* Parse all page content streams, extract all page texts, and decode Image XObjects *)
                 val pageTexts = List.tabulate (nP, fn i =>
                   let val pg = Pdf.getPage (doc, i)
                   in
                     ignore (PdfPage.parseContents pg);
                     Pdf.extractPageText (doc, i)
                   end)
                 val allExtracted = String.concatWith "\n" pageTexts
                 val st = Pdf.store doc
                 val () =
                   List.app (fn r =>
                     case PdfCos.lookup (st, r) of
                       SOME (PdfCos.Stream {dict, ...}) =>
                         (case (PdfCos.dictGet (dict, "Type"), PdfCos.dictGet (dict, "Subtype")) of
                            (_, SOME (PdfCos.Name "Image")) => ignore (PdfImage.extractImage (st, r))
                          | _ => ())
                     | _ => ()) (PdfCos.objectRefs st)

                 val textErrOpt =
                   case expOpt of
                     NONE => NONE
                   | SOME exp =>
                       let
                         fun chk [] = NONE
                           | chk (t :: rest) =
                               if String.isSubstring t allExtracted then chk rest
                               else SOME (path ^ ": Rune extractPageText missing '" ^ t ^ "'")
                       in chk (#expectedTexts exp) end

                 val valErrOpt =
                   case expOpt of
                     SOME {checkPdfA4 = true, ...} =>
                       if PdfValidate.isValid PdfValidate.ProfilePdfA4 doc then NONE
                       else SOME (path ^ ": failed PdfValidate.isValid ProfilePdfA4")
                   | SOME {checkPdf17 = true, ...} =>
                       if PdfValidate.isValid PdfValidate.ProfilePdf1_7 doc then NONE
                       else SOME (path ^ ": failed PdfValidate.isValid ProfilePdf1_7")
                   | _ => NONE

                 (* Round-trip write -> parse preserves page count *)
                 val rtErrOpt =
                   let
                     val rtDoc = Pdf.parse (Pdf.write doc)
                   in
                     if Pdf.pageCount rtDoc <> nP then
                       SOME (path ^ ": round-trip page count mismatch")
                     else NONE
                   end
               in
                 case (textErrOpt, valErrOpt, rtErrOpt) of
                   (SOME m, _, _) => FileFail m
                 | (_, SOME m, _) => FileFail m
                 | (_, _, SOME m) => FileFail m
                 | (NONE, NONE, NONE) =>
                     let
                       val expTexts =
                         case expOpt of
                           SOME e => #expectedTexts e
                         | NONE => []
                     in
                       PosOk {idx = idx, path = path, pageCount = nP, expectedTexts = expTexts}
                     end
               end
           end
     end)
    handle PdfCos.PdfError {message, ...} => FileFail (path ^ ": PdfError: " ^ message)
         | OpenType.OpenTypeError {message, ...} => FileFail (path ^ ": OpenTypeError: " ^ message)
         | Image.ImageError {message, ...} => FileFail (path ^ ": ImageError: " ^ message)
         | Tiff.TiffError {message, ...} => FileFail (path ^ ": TiffError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- One batched verification pass: MuPDF mutool + Poppler (pdfinfo, pdftotext) + Ghostscript 10.02 ---- *)

  fun hasOracle () : bool =
    isExec "/usr/bin/python3"
    andalso isExec "/usr/bin/mutool"
    andalso isExec "/usr/bin/pdfinfo"
    andalso isExec "/usr/bin/pdftotext"
    andalso isExec "/usr/bin/gs"

  val oracleCheckPy : string = String.concatWith "\n" [
    "import concurrent.futures, os, re, subprocess, sys",
    "",
    "def check_one(item):",
    "    idx, path, pages_exp, txt_file = item",
    "    # 1. MuPDF mutool info",
    "    r_mu = subprocess.run(['/usr/bin/mutool', 'info', path], capture_output=True, text=True)",
    "    if r_mu.returncode != 0:",
    "        return (idx, 'FAIL', f'mutool info rc={r_mu.returncode}: {r_mu.stderr.strip()}')",
    "    if 'error:' in r_mu.stderr.lower():",
    "        return (idx, 'FAIL', f'mutool info stderr error: {r_mu.stderr.strip()}')",
    "    # 2. Poppler pdfinfo",
    "    r_pi = subprocess.run(['/usr/bin/pdfinfo', path], capture_output=True, text=True)",
    "    if r_pi.returncode != 0:",
    "        return (idx, 'FAIL', f'pdfinfo rc={r_pi.returncode}: {r_pi.stderr.strip()}')",
    "    m = re.search(r'^Pages:\\s*(\\d+)', r_pi.stdout, re.MULTILINE)",
    "    if not m or int(m.group(1)) != pages_exp:",
    "        got_p = m.group(1) if m else 'NONE'",
    "        return (idx, 'FAIL', f'pdfinfo page count={got_p} expected={pages_exp}')",
    "    # 3. Poppler pdftotext + exact Unicode text parity",
    "    r_pt = subprocess.run(['/usr/bin/pdftotext', path, '-'], capture_output=True)",
    "    if r_pt.returncode != 0:",
    "        return (idx, 'FAIL', f'pdftotext rc={r_pt.returncode}')",
    "    pt_text = r_pt.stdout.decode('utf-8', errors='replace')",
    "    if txt_file != '-':",
    "        exp_lines = [ln for ln in open(txt_file, 'r', encoding='utf-8').read().splitlines() if ln]",
    "        for exp in exp_lines:",
    "            if exp not in pt_text:",
    "                return (idx, 'FAIL', f'pdftotext missing expected Unicode text {exp!r}')",
    "    # 4. Ghostscript 10.02 syntax/interpreter check",
    "    r_gs = subprocess.run(['/usr/bin/gs', '-q', '-dNODISPLAY', '-dBATCH', '-dNOPAUSE', path], capture_output=True, text=True)",
    "    gs_all = r_gs.stdout + r_gs.stderr",
    "    if r_gs.returncode != 0 or 'Error:' in gs_all:",
    "        return (idx, 'FAIL', f'gs rc={r_gs.returncode}: {gs_all.strip()[:200]}')",
    "    return (idx, 'PASS', 'ok')",
    "",
    "manifest_path, out_path = sys.argv[1], sys.argv[2]",
    "tasks = []",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "    for raw in mf:",
    "        line = raw.rstrip('\\r\\n')",
    "        if not line: continue",
    "        idx, path, pages_s, txt_file = line.split('\\t')",
    "        tasks.append((int(idx), path, int(pages_s), txt_file))",
    "",
    "workers = min(8, max(1, os.cpu_count() or 4))",
    "with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:",
    "    results = list(ex.map(check_one, tasks))",
    "results.sort(key=lambda r: r[0])",
    "",
    "out_lines = [f'{i}\\t{v}\\t{d.replace(chr(9), \" \").replace(chr(10), \" \")}' for i, v, d in results]",
    "with open(out_path, 'w', encoding='utf-8') as of:",
    "    of.write('\\n'.join(out_lines) + ('\\n' if out_lines else ''))",
    ""
  ]

  fun runOracleChecks (items : oracle_item list) : (int * string * string) list =
    withTempDir "pdfconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_pdf.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val errLog = joinPath (dir, "ora.log")
        val () = writeTextFile (scriptPath, oracleCheckPy)
        val lines =
          List.map (fn it =>
            let
              val idStr = Int.toString (#idx it)
              val txtPath =
                if List.null (#expectedTexts it) then "-"
                else
                  let val p = joinPath (dir, "exp_" ^ idStr ^ ".txt")
                  in writeTextFile (p, String.concatWith "\n" (#expectedTexts it) ^ "\n"); p end
            in
              String.concatWith "\t" [idStr, #path it, Int.toString (#pageCount it), txtPath]
            end) items
        val () = writeTextFile (manifestPath, String.concatWith "\n" lines ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >" ^ shQuote errLog ^ " 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          let val errMsg = trim ((readTextFile errLog) handle IO.Io _ => "non-zero exit")
          in List.map (fn it => (#idx it, "FAIL", "pdf oracle helper failed: " ^ errMsg)) items end
        else
          let
            val raw = readTextFile outPath
            val rlines =
              List.filter (fn l => size (trim l) > 0) (String.fields (fn c => c = #"\n") raw)
            fun parseLine l =
              case String.fields (fn c => c = #"\t") l of
                idxStr :: verdict :: detail :: _ =>
                  (case Int.fromString idxStr of
                     SOME idx => SOME (idx, verdict, detail)
                   | NONE => NONE)
              | _ => NONE
          in
            List.mapPartial parseLine rlines
          end
      end)

  fun runOnDir (dir : string, expects : corpus_expect list,
                oracleEnabled : bool, verbose : bool,
                filterOpt : string option, maxPrint : int) : bool =
    let
      val files0 = collectPdfFiles dir
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print ("FAIL pdfconf: no .pdf files found in " ^ dir ^ "\n");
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
                    else checkPositive (idx, p, findExpect (expects, p))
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
                (print "INFO pdfconf: --oracle-check skipped (mutool/pdfinfo/pdftotext/gs unavailable)\n";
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
          print (status ^ " pdfconf: " ^ Int.toString (!passN) ^ " pass, "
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
              (print ("FAIL pdfconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnDir (dir, [], !oracleRef, !verboseRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "pdfconf" (fn dir =>
              let val expects = generateSelfTestCorpus dir
              in runOnDir (dir, expects, !oracleRef, !verboseRef, !filterRef, !maxPrintRef) end)
    in
      if ok then () else Posix.Process.exit 0w1
    end
end
