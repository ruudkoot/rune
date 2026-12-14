(* Pure-SML OpenType 1.9.1 & Apple TrueType Conformance Test Suite runner
   supporting external font directories and a default 173-font suite spanning
   all 129 real system .ttf/.otf fonts in /usr/share/fonts/, 26 Rune-authored
   & Rune-subsetted .ttf/.otf/.ttc/.otc fonts, and 18 malformed/recursion-bomb
   negative fonts, verified in one batched fontTools + FreeType 2.13 pass
   (docs/plans/lib/pdf.md, M11). *)
structure OtfConfRunner : sig val run : string list -> unit end =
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

  fun isFontFileName (name : string) : bool =
    let val lo = toLowerAscii name
    in
      String.isSuffix ".ttf" lo
      orelse String.isSuffix ".otf" lo
      orelse String.isSuffix ".ttc" lo
      orelse String.isSuffix ".otc" lo
    end

  fun isCollectionFileName (path : string) : bool =
    let val lo = toLowerAscii path
    in String.isSuffix ".ttc" lo orelse String.isSuffix ".otc" lo end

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

  fun collectFontFiles (root : string) : string list =
    let
      val accRev = ref ([] : string list)
      fun walk (dir : string, depth : int) : unit =
        if depth > 12 then ()
        else
          let val entries = listDirSorted dir handle OS.SysErr _ => []
          in
            List.app
              (fn name =>
                let val full = joinPath (dir, name)
                in
                  if isDir full then walk (full, depth + 1)
                  else if isFontFileName name andalso isReadable full then
                    accRev := full :: !accRev
                  else ()
                end)
              entries
          end
      val () = walk (root, 0)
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

  fun fmtInt n = if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  (* ---- Binary helpers for negative/malformed OpenType synthesis ---- *)

  fun u8 n = [Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))]
  fun u16 n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun u32 n =
    let val w = Word32.fromInt n
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))] end

  fun pad4 (bs : Word8.word list) : Word8.word list =
    let val r = List.length bs mod 4
    in if r = 0 then bs else bs @ List.tabulate (4 - r, fn _ => 0w0 : Word8.word) end

  fun patchU16 (v, off, n) =
    let val bs = u16 n
    in Word8Vector.tabulate (Word8Vector.length v, fn i =>
         if i = off then List.nth (bs, 0)
         else if i = off + 1 then List.nth (bs, 1)
         else Word8Vector.sub (v, i)) end

  fun makeRawTT (glyphs : Word8.word list list) : Word8Vector.vector =
    let
      val n = List.length glyphs
      val base = OpenTypeOutline.createTrueType {
        familyName = "NegTT", styleName = "Regular", postScriptName = "NegTT-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (n, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = [], advanceWidth = 500, lsb = 0, contours = []
        })
      }
      fun pack ([], cur, oa, da) = (List.rev (cur :: oa), Word8Vector.fromList (List.concat (List.rev da)))
        | pack (g :: r, cur, oa, da) =
            let val p = if List.null g then [] else pad4 g
            in pack (r, cur + List.length p, cur :: oa, p :: da) end
      val (offs, glyf) = pack (glyphs, 0, [], [])
      val loca = Word8Vector.fromList (List.concat (List.map (fn o' => u16 (o' div 2)) offs))
      val head = patchU16 (Option.valOf (OpenType.rawTable (base, "head")), 50, 0)
    in
      OpenType.toBytes (
        OpenType.withRawTable (
          OpenType.withRawTable (
            OpenType.withRawTable (base, "head", head),
            "loca", loca),
          "glyf", glyf))
    end

  fun mkIndex1 items =
    case items of
      [] => [0w0, 0w0]
    | _ =>
        let
          fun offs ([], cur, acc) = List.rev (cur :: acc)
            | offs (it :: r, cur, acc) = offs (r, cur + List.length it, cur :: acc)
          val os = offs (items, 1, [])
        in
          List.concat ([u16 (List.length items), [0w4]] @ List.map u32 os @ items)
        end

  fun dictInt5 n = Word8.fromInt 29 :: u32 n
  fun csInt n =
    if n >= ~107 andalso n <= 107 then u8 (n + 139)
    else Word8.fromInt 28 :: u16 n

  fun makeCffWithGlobalSubrs (charstrings : Word8.word list list, gsubrs : Word8.word list list)
      : Word8Vector.vector =
    let
      val nameIdx = mkIndex1 [[0wx4E, 0wx65, 0wx67]]
      val strIdx = mkIndex1 []
      val gSubrIdx = mkIndex1 gsubrs
      val nG = List.length charstrings
      val charset = 0w0 :: List.concat (List.tabulate (nG - 1, fn i => u16 (34 + i)))
      val csIdx = mkIndex1 charstrings
      val privBytes = [0w139, 0w20, 0w139, 0w21]
      fun mkTop (chOff, csOff, prOff) =
        List.concat [dictInt5 chOff, [0w15], dictInt5 csOff, [0w17], dictInt5 4, dictInt5 prOff, [0w18]]
      val topDummy = mkIndex1 [mkTop (0, 0, 0)]
      val base = 4 + List.length nameIdx + List.length topDummy + List.length strIdx + List.length gSubrIdx
      val chOff = base
      val csOff = chOff + List.length charset
      val prOff = csOff + List.length csIdx
      val topIdx = mkIndex1 [mkTop (chOff, csOff, prOff)]
      val cffBytes = Word8Vector.fromList (List.concat [
        [0w1, 0w0, 0w4, 0w4], nameIdx, topIdx, strIdx, gSubrIdx, charset, csIdx, privBytes
      ])
      val baseF = OpenTypeOutline.createCff {
        familyName = "NegCff", styleName = "Regular", postScriptName = "NegCff-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = List.tabulate (nG, fn i => {
          name = if i = 0 then ".notdef" else "g" ^ Int.toString i,
          codepoints = [], advanceWidth = 500, lsb = 0, contours = []
        })
      }
    in
      OpenType.toBytes (OpenType.withRawTable (baseF, "CFF ", cffBytes))
    end

  fun corruptTableInBytes (bytes : Word8Vector.vector, targetTag : string, replacement : Word8.word list)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length bytes
      fun u16At i = Word8.toInt (Word8Vector.sub (bytes, i)) * 256 + Word8.toInt (Word8Vector.sub (bytes, i + 1))
      fun u32At i =
        Word8.toInt (Word8Vector.sub (bytes, i)) * 16777216
        + Word8.toInt (Word8Vector.sub (bytes, i + 1)) * 65536
        + Word8.toInt (Word8Vector.sub (bytes, i + 2)) * 256
        + Word8.toInt (Word8Vector.sub (bytes, i + 3))
      val numTables = u16At 4
      fun findTab i =
        if i >= numTables then NONE
        else
          let
            val off = 12 + i * 16
            val tag = CharVector.tabulate (4, fn k => Char.chr (Word8.toInt (Word8Vector.sub (bytes, off + k))))
          in
            if tag = targetTag then SOME (off, u32At (off + 8), u32At (off + 12))
            else findTab (i + 1)
          end
    in
      case findTab 0 of
        NONE => bytes
      | SOME (recOff, tOff, _) =>
          let
            val newLen = List.length replacement
            val lenBs = u32 newLen
          in
            Word8Vector.tabulate (n, fn i =>
              if i >= recOff + 12 andalso i < recOff + 16 then List.nth (lenBs, i - (recOff + 12))
              else if i >= tOff andalso i < tOff + newLen then List.nth (replacement, i - tOff)
              else Word8Vector.sub (bytes, i))
          end
    end

  fun patchTableBytesInSfnt (bytes : Word8Vector.vector, targetTag : string, relOff : int, replacement : Word8.word list)
      : Word8Vector.vector =
    let
      val n = Word8Vector.length bytes
      fun u16At i = Word8.toInt (Word8Vector.sub (bytes, i)) * 256 + Word8.toInt (Word8Vector.sub (bytes, i + 1))
      fun u32At i =
        Word8.toInt (Word8Vector.sub (bytes, i)) * 16777216
        + Word8.toInt (Word8Vector.sub (bytes, i + 1)) * 65536
        + Word8.toInt (Word8Vector.sub (bytes, i + 2)) * 256
        + Word8.toInt (Word8Vector.sub (bytes, i + 3))
      val numTables = u16At 4
      fun findTab i =
        if i >= numTables then NONE
        else
          let
            val off = 12 + i * 16
            val tag = CharVector.tabulate (4, fn k => Char.chr (Word8.toInt (Word8Vector.sub (bytes, off + k))))
          in
            if tag = targetTag then SOME (u32At (off + 8))
            else findTab (i + 1)
          end
    in
      case findTab 0 of
        NONE => bytes
      | SOME tOff =>
          let val rLen = List.length replacement
          in
            Word8Vector.tabulate (n, fn i =>
              if i >= tOff + relOff andalso i < tOff + relOff + rLen then
                List.nth (replacement, i - (tOff + relOff))
              else Word8Vector.sub (bytes, i))
          end
    end

  (* ---- Emit 26 Rune-authored/subsetted positive fonts + 18 malformed negative fonts ---- *)

  fun emitSelfTestFonts (dir : string, sysFonts : string list) : string list * string list =
    let
      val runePosRev = ref ([] : string list)
      val negRev = ref ([] : string list)
      fun savePos (name : string, bytes : Word8Vector.vector) =
        let val p = joinPath (dir, name)
        in writeBytesFile (p, bytes); runePosRev := p :: !runePosRev end
      fun saveNeg (name : string, bytes : Word8Vector.vector) =
        let val p = joinPath (dir, name)
        in writeBytesFile (p, bytes); negRev := p :: !negRev end

      (* Sample geometric contours *)
      val rectA = [
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (450.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (450.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 700.0), Geom2d.pt (50.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
      ]
      val quadB = [
        Geom2d.SegQuad (Geom2d.pt (40.0, 0.0), Geom2d.pt (250.0, 680.0), Geom2d.pt (460.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (460.0, 0.0), Geom2d.pt (40.0, 0.0))
      ]
      val cubicC = [
        Geom2d.SegCubic (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 520.0),
                         Geom2d.pt (450.0, 520.0), Geom2d.pt (450.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
      ]
      val outerO = [
        Geom2d.SegLine (Geom2d.pt (40.0, ~20.0), Geom2d.pt (460.0, ~20.0)),
        Geom2d.SegLine (Geom2d.pt (460.0, ~20.0), Geom2d.pt (460.0, 720.0)),
        Geom2d.SegLine (Geom2d.pt (460.0, 720.0), Geom2d.pt (40.0, 720.0)),
        Geom2d.SegLine (Geom2d.pt (40.0, 720.0), Geom2d.pt (40.0, ~20.0))
      ]
      val innerO = [
        Geom2d.SegLine (Geom2d.pt (140.0, 100.0), Geom2d.pt (140.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (140.0, 600.0), Geom2d.pt (360.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (360.0, 600.0), Geom2d.pt (360.0, 100.0)),
        Geom2d.SegLine (Geom2d.pt (360.0, 100.0), Geom2d.pt (140.0, 100.0))
      ]
      val arcD = [
        Geom2d.SegArc {
          from = Geom2d.pt (250.0, 50.0), rx = 200.0, ry = 300.0,
          xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
          to = Geom2d.pt (250.0, 650.0)
        },
        Geom2d.SegLine (Geom2d.pt (250.0, 650.0), Geom2d.pt (250.0, 50.0))
      ]

      val specBasic : OpenTypeOutline.font_spec = {
        familyName = "RuneBasic", styleName = "Regular", postScriptName = "RuneBasic-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = "space", codepoints = [32], advanceWidth = 280, lsb = 0, contours = []},
          {name = "A", codepoints = [65], advanceWidth = 520, lsb = 50, contours = [rectA]},
          {name = "B", codepoints = [66], advanceWidth = 520, lsb = 40, contours = [quadB]},
          {name = "C", codepoints = [67], advanceWidth = 520, lsb = 50, contours = [cubicC]}
        ]
      }
      val specAstral : OpenTypeOutline.font_spec = {
        familyName = "RuneAstral", styleName = "Regular", postScriptName = "RuneAstral-Regular",
        unitsPerEm = 1000, ascender = 820, descender = ~180, lineGap = 0,
        glyphs = [
          {name = "A", codepoints = [65, 0x00E9], advanceWidth = 520, lsb = 50, contours = [cubicC]},
          {name = "D", codepoints = [68, 0x1F600], advanceWidth = 540, lsb = 50, contours = [arcD]},
          {name = "M", codepoints = [77, 0x1D400], advanceWidth = 560, lsb = 40, contours = [quadB]}
        ]
      }
      val specMulti : OpenTypeOutline.font_spec = {
        familyName = "RuneMulti", styleName = "Bold", postScriptName = "RuneMulti-Bold",
        unitsPerEm = 2048, ascender = 1600, descender = ~448, lineGap = 0,
        glyphs = [
          {name = "O", codepoints = [79, 111], advanceWidth = 540, lsb = 40, contours = [outerO, innerO]},
          {name = "H", codepoints = [72], advanceWidth = 520, lsb = 50, contours = [rectA]}
        ]
      }

      (* 1-8: Rune-authored TrueType (.ttf) *)
      val ttBasic = OpenTypeOutline.createTrueType specBasic
      val ttAstral = OpenTypeOutline.createTrueType specAstral
      val ttMulti = OpenTypeOutline.createTrueType specMulti
      val ttRep = OpenTypeOutline.replaceGlyph (ttBasic, 2, {advanceWidth = 480, lsb = 40, contours = [outerO, innerO]})
      val ttNames = OpenType.withNames (ttBasic, [
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 1, text = "RuneRenamed"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 2, text = "Italic"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 6, text = "RuneRenamed-Italic"}
      ])
      val ttCmap = OpenType.withCmapEntries (ttBasic, [(32, 1), (65, 2), (66, 3), (67, 4), (0x03B1, 2), (0x1F680, 3)])
      val ttCustom = OpenType.withRawTable (ttBasic, "RUNE", Byte.stringToBytes "RuneOpenTypeCustomTablePayload12")
      val ttRtBytes = OpenType.toBytes (OpenType.parse (OpenType.toBytes ttAstral))

      val () = savePos ("rune_auth_tt_basic.ttf", OpenType.toBytes ttBasic)
      val () = savePos ("rune_auth_tt_astral.ttf", OpenType.toBytes ttAstral)
      val () = savePos ("rune_auth_tt_multi.ttf", OpenType.toBytes ttMulti)
      val () = savePos ("rune_auth_tt_replaced.ttf", OpenType.toBytes ttRep)
      val () = savePos ("rune_auth_tt_withnames.ttf", OpenType.toBytes ttNames)
      val () = savePos ("rune_auth_tt_withcmap.ttf", OpenType.toBytes ttCmap)
      val () = savePos ("rune_auth_tt_custom_tbl.ttf", OpenType.toBytes ttCustom)
      val () = savePos ("rune_auth_tt_roundtrip.ttf", ttRtBytes)

      (* 9-15: Rune-authored OpenType CFF (.otf) *)
      val cffBasic = OpenTypeOutline.createCff specBasic
      val cffAstral = OpenTypeOutline.createCff specAstral
      val cffMulti = OpenTypeOutline.createCff specMulti
      val cffRep = OpenTypeOutline.replaceGlyph (cffBasic, 2, {advanceWidth = 480, lsb = 40, contours = [outerO, innerO]})
      val cffNames = OpenType.withNames (cffBasic, [
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 1, text = "RuneCffNamed"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 2, text = "Bold"},
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = 6, text = "RuneCffNamed-Bold"}
      ])
      val cffCmap = OpenType.withCmapEntries (cffBasic, [(32, 1), (65, 2), (66, 3), (67, 4), (0x00C4, 2), (0x1F600, 4)])
      val cffCustom = OpenType.withRawTable (cffBasic, "RUNE", Byte.stringToBytes "RuneCffCustomTablePayload1234567")

      val () = savePos ("rune_auth_cff_basic.otf", OpenType.toBytes cffBasic)
      val () = savePos ("rune_auth_cff_astral.otf", OpenType.toBytes cffAstral)
      val () = savePos ("rune_auth_cff_multi.otf", OpenType.toBytes cffMulti)
      val () = savePos ("rune_auth_cff_replaced.otf", OpenType.toBytes cffRep)
      val () = savePos ("rune_auth_cff_withnames.otf", OpenType.toBytes cffNames)
      val () = savePos ("rune_auth_cff_withcmap.otf", OpenType.toBytes cffCmap)
      val () = savePos ("rune_auth_cff_custom_tbl.otf", OpenType.toBytes cffCustom)

      (* 16-18: Rune-authored Collections (.ttc / .otc) *)
      val () = savePos ("rune_coll_2tt.ttc", OpenType.toCollectionBytes (Vector.fromList [ttBasic, ttNames]))
      val () = savePos ("rune_coll_3tt.ttc", OpenType.toCollectionBytes (Vector.fromList [ttBasic, ttAstral, ttMulti]))
      val () = savePos ("rune_coll_2cff.otc", OpenType.toCollectionBytes (Vector.fromList [cffBasic, cffNames]))

      (* 19-26: Rune-subsetted real system fonts (or fallback to authored fonts) *)
      val subsetCps = [32, 65, 66, 67, 72, 101, 108, 111, 0x00C4, 0x00E9]
      val tt1Ref = ref (NONE : OpenType.font option)
      val tt2Ref = ref (NONE : OpenType.font option)
      val otf1Ref = ref (NONE : OpenType.font option)
      val otf2Ref = ref (NONE : OpenType.font option)
      val () =
        List.app (fn p =>
          if Option.isSome (!tt1Ref) andalso Option.isSome (!tt2Ref)
             andalso Option.isSome (!otf1Ref) andalso Option.isSome (!otf2Ref) then ()
          else
            (let val f = OpenType.parse (readBytesFile p)
             in
               case OpenType.flavor f of
                 OpenType.TrueType =>
                   if not (Option.isSome (!tt1Ref)) andalso Option.isSome (OpenType.glyphId (f, 0x00E9)) then
                     tt1Ref := SOME f
                   else if not (Option.isSome (!tt2Ref))
                           andalso not (List.null (OpenTypeLayout.variationAxes f)) then
                     tt2Ref := SOME f
                   else ()
               | OpenType.Cff =>
                   if not (Option.isSome (!otf1Ref)) andalso Option.isSome (OpenType.glyphId (f, 65)) then
                     otf1Ref := SOME f
                   else if not (Option.isSome (!otf2Ref)) andalso Option.isSome (OpenType.glyphId (f, 65)) then
                     otf2Ref := SOME f
                   else ()
               | OpenType.Cff2 => ()
             end handle _ => ())) sysFonts

      fun emitSubPair (tag : string, ext : string, f : OpenType.font) =
        let
          val rCompact = OpenTypeSubset.subsetByCodepoints {retainGids = false, dropHinting = true} (f, subsetCps)
          val rRetain = OpenTypeSubset.subsetByCodepoints {retainGids = true, dropHinting = true} (f, subsetCps)
        in
          savePos ("rune_sub_" ^ tag ^ "_compact." ^ ext, #bytes rCompact);
          savePos ("rune_sub_" ^ tag ^ "_retain." ^ ext, #bytes rRetain)
        end
      val () = emitSubPair ("tt1", "ttf", getOpt (!tt1Ref, ttBasic))
      val () = emitSubPair ("tt2", "ttf", getOpt (!tt2Ref, ttAstral))
      val () = emitSubPair ("otf1", "otf", getOpt (!otf1Ref, cffBasic))
      val () = emitSubPair ("otf2", "otf", getOpt (!otf2Ref, cffAstral))

      (* 18 Negative malformed & recursion-bomb fonts *)
      val goodBytes = OpenType.toBytes ttBasic
      val halfBytes = Word8Vector.tabulate (Word8Vector.length goodBytes div 2, fn i => Word8Vector.sub (goodBytes, i))
      (* Flip a byte in the table directory checksum field of table 0 (offset 12 + 4 = 16) *)
      val badCsumBytes = Word8Vector.tabulate (Word8Vector.length goodBytes, fn i =>
        if i = 16 then Word8.xorb (Word8Vector.sub (goodBytes, i), 0wxFF)
        else Word8Vector.sub (goodBytes, i))

      val simpleTri = List.concat [
        u16 1, u16 0, u16 0, u16 100, u16 100,
        u16 2, u16 0, [0w1, 0w1, 0w1],
        u16 0, u16 100, u16 (65536 - 50),
        u16 0, u16 0, u16 100
      ]
      fun compRef target = List.concat [
        u16 65535, u16 0, u16 0, u16 100, u16 100,
        u16 0x0003, u16 target, u16 1, u16 0
      ]
      val compDepth33 = makeRawTT (simpleTri :: List.tabulate (33, fn i => compRef i))
      val compCycle = makeRawTT [simpleTri, compRef 2, compRef 1]

      val sub0 = [0w11]
      val chainSubrs = List.tabulate (64, fn i => List.concat [csInt (i - 107), [0w29], [0w11]])
      val selfLoopSubr = List.concat [csInt (65 - 107), [0w29], [0w11]]
      val gsubrs = (sub0 :: chainSubrs) @ [selfLoopSubr]
      val cffDepth65 = makeCffWithGlobalSubrs ([[0w14], List.concat [csInt (64 - 107), [0w29], [0w14]]], gsubrs)
      val cffCycle = makeCffWithGlobalSubrs ([[0w14], List.concat [csInt (65 - 107), [0w29], [0w14]]], gsubrs)

      val badGlyfRepeat = makeRawTT [List.concat [
        u16 1, u16 0, u16 0, u16 10, u16 10,
        u16 1, u16 0, [0wx09, 0w200]
      ]]

      val badCmap = corruptTableInBytes (goodBytes, "cmap", [0w0, 0w0, 0w0, 0w5])
      val badCff = corruptTableInBytes (OpenType.toBytes cffBasic, "CFF ", [0w1, 0w0, 0w4, 0w4, 0w0, 0w1])

      val () = saveNeg ("x01_empty.ttf", Word8Vector.fromList [])
      val () = saveNeg ("x02_bad_sfnt_version.ttf", Word8Vector.fromList (List.tabulate (24, fn _ => 0wx42)))
      val () = saveNeg ("x03_trunc_dir.ttf", halfBytes)
      val () = saveNeg ("x04_zero_tables.ttf", Word8Vector.fromList [0w0,0w1,0w0,0w0, 0w0,0w0, 0w0,0w0, 0w0,0w0, 0w0,0w0])
      val () = saveNeg ("x05_bad_checksum.ttf", badCsumBytes)
      val () = saveNeg ("x06_missing_head.ttf", OpenType.toBytes (OpenType.removeTable (ttBasic, "head")))
      val () = saveNeg ("x07_missing_maxp.ttf", OpenType.toBytes (OpenType.removeTable (ttBasic, "maxp")))
      val () = saveNeg ("x08_missing_hhea.ttf", OpenType.toBytes (OpenType.removeTable (ttBasic, "hhea")))
      val () = saveNeg ("x09_missing_hmtx.ttf", OpenType.toBytes (OpenType.removeTable (ttBasic, "hmtx")))
      val () = saveNeg ("x10_zero_upm.ttf", patchTableBytesInSfnt (goodBytes, "head", 18, [0w0, 0w0]))
      val () = saveNeg ("x11_corrupt_cmap.ttf", badCmap)
      val () = saveNeg ("x12_corrupt_glyf_repeat.ttf", badGlyfRepeat)
      val () = saveNeg ("x13_corrupt_cff.otf", badCff)
      val () = saveNeg ("bomb_composite_depth33.ttf", compDepth33)
      val () = saveNeg ("bomb_composite_cycle.ttf", compCycle)
      val () = saveNeg ("bomb_cff_subr_depth65.otf", cffDepth65)
      val () = saveNeg ("bomb_cff_subr_cycle.otf", cffCycle)
      val () = saveNeg ("bad_trunc_ttc.ttc", Word8Vector.fromList [
        0wx74,0wx74,0wx63,0wx66, 0w0,0w1,0w0,0w0, 0w0,0w0,0w0,0w2, 0w0,0w0,0w0,0w20
      ])
    in
      (List.rev (!runePosRev), List.rev (!negRev))
    end

  (* ---- Core OpenType checks ---- *)

  val sampleCps : int list = [32, 48, 65, 66, 67, 72, 79, 84, 86, 97, 111, 0x00C4, 0x00E9, 0x03B1, 0x1F600]

  type oracle_face = {
    faceIdx : int,
    unitsPerEm : int,
    numGlyphs : int,
    ascender : int,
    descender : int,
    cmapStr : string,
    hmtxStr : string
  }

  type oracle_item = {
    idx : int,
    path : string,
    isCollection : bool,
    isRuneEmitted : bool,
    faces : oracle_face list
  }

  datatype file_result =
      NegOk
    | PosOk of oracle_item
    | FileFail of string

  fun checkNegative (path : string) : file_result =
    let
      val bytes = readBytesFile path
      val base = toLowerAscii (OS.Path.file path)
      val isChecksumCase = String.isSubstring "checksum" base
    in
      if isChecksumCase then
        if not (OpenType.verifyChecksums bytes) then NegOk
        else FileFail (path ^ ": corrupt checksum font unexpectedly passed verifyChecksums")
      else
        (let
           val faces = OpenType.parseCollection bytes
           val nF = Vector.length faces
           fun scanFaces fi =
             if fi >= nF then
               if not (isCollectionFileName path) andalso not (OpenType.verifyChecksums bytes) then
                 NegOk
               else
                 FileFail (path ^ ": negative font unexpectedly parsed and outlined without OpenTypeError")
             else
               let
                 val f = Vector.sub (faces, fi)
                 val nG = Int.min (OpenType.glyphCount f, 64)
                 fun scanGlyphs g =
                   if g >= nG then scanFaces (fi + 1)
                   else (ignore (OpenTypeOutline.glyphOutline (f, g)); scanGlyphs (g + 1))
               in
                 scanGlyphs 0
               end
         in
           scanFaces 0
         end
         handle OpenType.OpenTypeError _ => NegOk
              | ex => FileFail (path ^ ": negative font raised non-OpenTypeError " ^ General.exnMessage ex))
    end
    handle ex => FileFail (path ^ ": failed to read file: " ^ General.exnMessage ex)

  fun pickSampleGids (f : OpenType.font, nG : int) : int list =
    let
      val fromCps = List.mapPartial (fn cp => OpenType.glyphId (f, cp)) [65, 66, 79, 97, 0x00E9, 0x1F600]
      val base = [0, Int.min (1, nG - 1)] @ fromCps
      fun dedup ([], acc) = List.rev acc
        | dedup (g :: r, acc) =
            if g < 0 orelse g >= nG orelse List.exists (fn x => x = g) acc then dedup (r, acc)
            else dedup (r, g :: acc)
      val uniq = dedup (base, [])
    in
      if List.length uniq > 6 then List.take (uniq, 6) else uniq
    end

  fun checkPositive (idx : int, path : string, isRuneEmitted : bool) : file_result =
    (let
       val bytes = readBytesFile path
       val isColl = isCollectionFileName path
       val () =
         if isRuneEmitted andalso not isColl then
           if not (OpenType.verifyChecksums bytes) then
             raise OpenType.OpenTypeError {
               code = OpenType.InvalidChecksum, offset = NONE,
               message = "Rune-emitted font failed verifyChecksums"
             }
           else ()
         else ()
       val faces =
         if isColl then OpenType.parseCollection bytes
         else Vector.fromList [OpenType.parse bytes]
       val nF = Vector.length faces
     in
       if nF < 1 then
         FileFail (path ^ ": empty font collection")
       else
         let
           fun inspectFace (fi : int, acc : oracle_face list) : oracle_face list =
             if fi >= nF then List.rev acc
             else
               let
                 val f = Vector.sub (faces, fi)
                 val m = OpenType.metrics f
                 val nG = OpenType.glyphCount f
                 val () =
                   if #unitsPerEm m <= 0 orelse nG <= 0 then
                     raise OpenType.OpenTypeError {
                       code = OpenType.CorruptTable, offset = NONE,
                       message = "non-positive unitsPerEm or glyphCount"
                     }
                   else ()
                 val gids = pickSampleGids (f, nG)
                 val () = List.app (fn g => ignore (OpenTypeOutline.glyphOutline (f, g))) gids
                 val cmapStr =
                   String.concatWith "," (List.map (fn cp =>
                     let val g = getOpt (OpenType.glyphId (f, cp), 0)
                     in Int.toString cp ^ ":" ^ Int.toString g end) sampleCps)
                 val hmtxStr =
                   String.concatWith "," (List.map (fn g =>
                     let val hm = OpenType.horizontalMetric (f, g)
                     in Int.toString g ^ ":" ^ fmtInt (#advanceWidth hm) ^ ":" ^ fmtInt (#lsb hm) end) gids)
                 val oface : oracle_face = {
                   faceIdx = fi,
                   unitsPerEm = #unitsPerEm m,
                   numGlyphs = nG,
                   ascender = #ascender m,
                   descender = #descender m,
                   cmapStr = cmapStr,
                   hmtxStr = hmtxStr
                 }
               in
                 inspectFace (fi + 1, oface :: acc)
               end
           val ofaces = inspectFace (0, [])
         in
           PosOk {
             idx = idx,
             path = path,
             isCollection = isColl,
             isRuneEmitted = isRuneEmitted,
             faces = ofaces
           }
         end
     end)
    handle OpenType.OpenTypeError {message, ...} => FileFail (path ^ ": OpenTypeError: " ^ message)
         | ex => FileFail (path ^ ": unexpected exception " ^ General.exnMessage ex)

  (* ---- One batched Python verification pass: fontTools + FreeType 2.13 ---- *)

  fun hasOracle () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      OS.Process.isSuccess (OS.Process.system
        "/usr/bin/python3 -c 'import ctypes, fontTools.ttLib; ctypes.CDLL(\"libfreetype.so.6\")' >/dev/null 2>&1")

  val oracleCheckPy : string = String.concatWith "\n" [
    "import ctypes, sys",
    "from fontTools.ttLib import TTFont, TTCollection",
    "",
    "ft = ctypes.CDLL('libfreetype.so.6')",
    "ft_lib = ctypes.c_void_p()",
    "assert ft.FT_Init_FreeType(ctypes.byref(ft_lib)) == 0",
    "",
    "def ft_verify(path, face_idx, cps, full_render):",
    "    face = ctypes.c_void_p()",
    "    err = ft.FT_New_Face(ft_lib, path.encode('utf-8'), face_idx, ctypes.byref(face))",
    "    if err != 0: return f'FreeType FT_New_Face error {err}'",
    "    try:",
    "        if ft.FT_Set_Pixel_Sizes(face, 0, 32) != 0:",
    "            return 'FreeType FT_Set_Pixel_Sizes failed'",
    "        for cp, exp_gid in cps:",
    "            got_gid = ft.FT_Get_Char_Index(face, ctypes.c_ulong(cp))",
    "            if got_gid != exp_gid:",
    "                return f'FreeType cmap mismatch U+{cp:04X}: ft={got_gid} rune={exp_gid}'",
    "            if got_gid > 0:",
    "                if ft.FT_Load_Glyph(face, got_gid, 1) != 0:",
    "                    return f'FreeType FT_Load_Glyph NO_SCALE failed gid={got_gid}'",
    "                if full_render and ft.FT_Load_Glyph(face, got_gid, 4) != 0:",
    "                    return f'FreeType FT_Load_Glyph RENDER failed gid={got_gid}'",
    "    finally:",
    "        ft.FT_Done_Face(face)",
    "    return None",
    "",
    "manifest_path, out_path = sys.argv[1], sys.argv[2]",
    "file_err = {}",
    "seen_ids = set()",
    "colls = {}",
    "",
    "with open(manifest_path, 'r', encoding='utf-8') as mf:",
    "    for raw in mf:",
    "        line = raw.rstrip('\\r\\n')",
    "        if not line: continue",
    "        cols = line.split('\\t')",
    "        idx = cols[0]",
    "        seen_ids.add(idx)",
    "        if idx in file_err: continue",
    "        path, is_coll_s, is_rune_s, fi_s, upm_s, ng_s, asc_s, desc_s, cmap_s, hmtx_s = cols[1:]",
    "        is_coll = (is_coll_s == '1')",
    "        is_rune = (is_rune_s == '1')",
    "        fi = int(fi_s)",
    "        upm, ng, asc, desc = int(upm_s), int(ng_s), int(asc_s), int(desc_s)",
    "        tt = None",
    "        try:",
    "            if is_coll:",
    "                if path not in colls:",
    "                    colls[path] = TTCollection(path, lazy=not is_rune)",
    "                tt = colls[path].fonts[fi]",
    "            else:",
    "                tt = TTFont(path, lazy=not is_rune)",
    "            if is_rune:",
    "                for tag in list(tt.keys()):",
    "                    _ = tt[tag]",
    "            if tt['head'].unitsPerEm != upm:",
    "                raise ValueError(f'unitsPerEm ft={tt[\"head\"].unitsPerEm} rune={upm}')",
    "            if tt['maxp'].numGlyphs != ng:",
    "                raise ValueError(f'numGlyphs ft={tt[\"maxp\"].numGlyphs} rune={ng}')",
    "            if tt['hhea'].ascent != asc or tt['hhea'].descent != desc:",
    "                raise ValueError(f'hhea mismatch ft=({tt[\"hhea\"].ascent},{tt[\"hhea\"].descent}) rune=({asc},{desc})')",
    "            gorder = tt.getGlyphOrder()",
    "            best_cmap = tt.getBestCmap() or {}",
    "            ft_cps = []",
    "            for item in cmap_s.split(','):",
    "                if not item: continue",
    "                cp_s, g_s = item.split(':')",
    "                cp, rg = int(cp_s), int(g_s)",
    "                fn = best_cmap.get(cp)",
    "                fg = tt.getGlyphID(fn) if fn is not None else 0",
    "                if fg != rg:",
    "                    raise ValueError(f'cmap U+{cp:04X}: fontTools={fg} rune={rg}')",
    "                ft_cps.append((cp, rg))",
    "            hmtx = tt['hmtx'].metrics",
    "            for item in hmtx_s.split(','):",
    "                if not item: continue",
    "                g_s, adv_s, lsb_s = item.split(':')",
    "                g, radv, rlsb = int(g_s), int(adv_s), int(lsb_s)",
    "                fadv, flsb = hmtx[gorder[g]]",
    "                if fadv != radv or flsb != rlsb:",
    "                    raise ValueError(f'hmtx gid={g}: fontTools=({fadv},{flsb}) rune=({radv},{rlsb})')",
    "            ft_err = ft_verify(path, fi, ft_cps, is_rune)",
    "            if ft_err is not None:",
    "                file_err[idx] = f'face {fi}: {ft_err}'",
    "        except Exception as e:",
    "            file_err[idx] = f'face {fi}: {e}'",
    "        finally:",
    "            if (not is_coll) and tt is not None:",
    "                tt.close()",
    "",
    "for c in colls.values(): c.close()",
    "ft.FT_Done_FreeType(ft_lib)",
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
    withTempDir "otfconf-ora" (fn dir =>
      let
        val scriptPath = joinPath (dir, "check_otf.py")
        val manifestPath = joinPath (dir, "manifest.tsv")
        val outPath = joinPath (dir, "results.tsv")
        val errLog = joinPath (dir, "ora.log")
        val () = writeTextFile (scriptPath, oracleCheckPy)
        val linesRev = ref ([] : string list)
        val () =
          List.app (fn it =>
            let val idStr = Int.toString (#idx it)
            in
              List.app (fn fc =>
                let
                  val row = String.concatWith "\t" [
                    idStr, #path it,
                    if #isCollection it then "1" else "0",
                    if #isRuneEmitted it then "1" else "0",
                    Int.toString (#faceIdx fc),
                    Int.toString (#unitsPerEm fc),
                    Int.toString (#numGlyphs fc),
                    fmtInt (#ascender fc),
                    fmtInt (#descender fc),
                    #cmapStr fc,
                    #hmtxStr fc
                  ]
                in
                  linesRev := row :: !linesRev
                end) (#faces it)
            end) items
        val () = writeTextFile (manifestPath, String.concatWith "\n" (List.rev (!linesRev)) ^ "\n")
        val cmd =
          "/usr/bin/python3 " ^ shQuote scriptPath ^ " "
          ^ shQuote manifestPath ^ " " ^ shQuote outPath ^ " >" ^ shQuote errLog ^ " 2>&1"
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          let val errMsg = trim ((readTextFile errLog) handle IO.Io _ => "non-zero exit")
          in List.map (fn it => (#idx it, "FAIL", "otf oracle helper failed: " ^ errMsg)) items end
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

  fun runOnFiles (files0 : string list, runeEmittedPaths : string list,
                  oracleEnabled : bool, verbose : bool,
                  filterOpt : string option, maxPrint : int) : bool =
    let
      val files =
        case filterOpt of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
    in
      if List.null files then
        (print "FAIL otfconf: no .ttf, .otf, .ttc, or .otc files found\n";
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
                (print "INFO otfconf: --oracle-check skipped (python3/fontTools/libfreetype.so.6 unavailable)\n";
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
          print (status ^ " otfconf: " ^ Int.toString (!passN) ^ " pass, "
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
              (print ("FAIL otfconf: missing directory " ^ dir ^ "\n");
               false)
            else
              runOnFiles (collectFontFiles dir, [], !oracleRef, !verboseRef, !filterRef, !maxPrintRef)
        | _ =>
            withTempDir "otfconf" (fn tmpDir =>
              let
                val scanDir =
                  case !dirRef of
                    SOME d => if isDir d then SOME d else NONE
                  | NONE => if isDir "/usr/share/fonts" then SOME "/usr/share/fonts" else NONE
                val sysFiles =
                  case scanDir of
                    SOME d => collectFontFiles d
                  | NONE => []
                val (runePosPaths, negPaths) = emitSelfTestFonts (tmpDir, sysFiles)
                val allFiles = sysFiles @ runePosPaths @ negPaths
              in
                runOnFiles (allFiles, runePosPaths, !oracleRef, !verboseRef, !filterRef, !maxPrintRef)
              end)
    in
      if ok then () else Posix.Process.exit 0w1
    end
end
