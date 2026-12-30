(* Vector glyph outline extraction and TrueType / CFF font authoring. *)

(* Implements: OPENTYPE_OUTLINE *)
structure OpenTypeOutline :> OPENTYPE_OUTLINE =
struct
  structure B = OtBin
  structure G = Geom2d

  type glyph_outline = {
    glyphId : int,
    advanceWidth : int,
    lsb : int,
    bbox : G.bbox,
    contours : G.segment list list
  }

  type glyph_spec = {
    name : string,
    codepoints : int list,
    advanceWidth : int,
    lsb : int,
    contours : G.segment list list
  }

  type font_spec = {
    familyName : string,
    styleName : string,
    postScriptName : string,
    unitsPerEm : int,
    ascender : int,
    descender : int,
    lineGap : int,
    glyphs : glyph_spec list
  }

  fun fail (code, off, msg) =
    raise OpenType.OpenTypeError {code = code, offset = off, message = msg}

  fun wrapBin (f : unit -> 'a) : 'a =
    f ()
    handle B.BinError {code, offset, message} =>
      fail (OtGlyf.mapErrCode code, offset, message)

  (* ---- Outline extraction ---- *)

  fun glyphOutline (font : OpenType.font, gid : int) : glyph_outline =
    let
      val numGlyphs = OpenType.glyphCount font
      val () = if gid < 0 orelse gid >= numGlyphs then
                 fail (OpenType.CorruptTable, NONE, "glyph ID out of range: " ^ Int.toString gid)
               else ()
      val hm = OpenType.horizontalMetric (font, gid)
      val contours =
        case OpenType.flavor font of
          OpenType.TrueType =>
            (case (OpenType.rawTable (font, "head"),
                   OpenType.rawTable (font, "loca"),
                   OpenType.rawTable (font, "glyf")) of
               (SOME head, SOME loca, SOME glyf) =>
                 let val locaOffs = OtGlyf.parseLoca (head, loca, numGlyphs)
                 in OtGlyf.decodeGlyph (glyf, locaOffs, numGlyphs, gid) end
             | _ => fail (OpenType.MissingRequiredTable, NONE, "missing head/loca/glyf table for TrueType outline"))
        | OpenType.Cff =>
            (case OpenType.rawTable (font, "CFF ") of
               SOME cffBytes =>
                 let val cf = OtCff.parseCff (cffBytes, false)
                 in OtCff.decodeGlyph (cf, gid) end
             | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing CFF  table"))
        | OpenType.Cff2 =>
            (case OpenType.rawTable (font, "CFF2") of
               SOME cffBytes =>
                 let val cf = OtCff.parseCff (cffBytes, true)
                 in OtCff.decodeGlyph (cf, gid) end
             | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing CFF2 table"))
      val bbox = OtGlyf.computeBBox contours
    in
      {
        glyphId = gid,
        advanceWidth = #advanceWidth hm,
        lsb = #lsb hm,
        bbox = bbox,
        contours = contours
      }
    end

  (* ---- Shared authoring table builders ---- *)

  (* 258 Standard Mac names for post v2.0 encoding *)
  val macNames258 : string vector = Vector.fromList [
    ".notdef", ".null", "nonmarkingreturn", "space", "exclam", "quotedbl", "numbersign", "dollar",
    "percent", "ampersand", "quotesingle", "parenleft", "parenright", "asterisk", "plus", "comma",
    "hyphen", "period", "slash", "zero", "one", "two", "three", "four",
    "five", "six", "seven", "eight", "nine", "colon", "semicolon", "less",
    "equal", "greater", "question", "at", "A", "B", "C", "D",
    "E", "F", "G", "H", "I", "J", "K", "L",
    "M", "N", "O", "P", "Q", "R", "S", "T",
    "U", "V", "W", "X", "Y", "Z", "bracketleft", "backslash",
    "bracketright", "asciicircum", "underscore", "grave", "a", "b", "c", "d",
    "e", "f", "g", "h", "i", "j", "k", "l",
    "m", "n", "o", "p", "q", "r", "s", "t",
    "u", "v", "w", "x", "y", "z", "braceleft", "bar",
    "braceright", "asciitilde", "Adieresis", "Aring", "Ccedilla", "Eacute", "Ntilde", "Odieresis",
    "Udieresis", "aacute", "agrave", "acircumflex", "adieresis", "atilde", "aring", "ccedilla",
    "eacute", "egrave", "ecircumflex", "edieresis", "iacute", "igrave", "icircumflex", "idieresis",
    "ntilde", "oacute", "ograve", "ocircumflex", "odieresis", "otilde", "uacute", "ugrave",
    "ucircumflex", "udieresis", "dagger", "degree", "cent", "sterling", "section", "bullet",
    "paragraph", "germandbls", "registered", "copyright", "trademark", "acute", "dieresis", "notequal",
    "AE", "Oslash", "infinity", "plusminus", "lessequal", "greaterequal", "yen", "mu",
    "partialdiff", "summation", "product", "pi", "integral", "ordfeminine", "ordmasculine", "Omega",
    "ae", "oslash", "questiondown", "exclamdown", "logicalnot", "radical", "florin", "approxequal",
    "Delta", "guillemotleft", "guillemotright", "ellipsis", "nonbreakingspace", "Agrave", "Atilde", "Otilde",
    "OE", "oe", "endash", "emdash", "quotedblleft", "quotedblright", "quoteleft", "quoteright",
    "divide", "lozenge", "ydieresis", "Ydieresis", "fraction", "currency", "guilsinglleft", "guilsinglright",
    "fi", "fl", "daggerdbl", "periodcentered", "quotesinglbase", "quotedblbase", "perthousand", "Acircumflex",
    "Ecircumflex", "Aacute", "Edieresis", "Egrave", "Iacute", "Icircumflex", "Idieresis", "Igrave",
    "Oacute", "Ocircumflex", "apple", "Ograve", "Uacute", "Ucircumflex", "Ugrave", "dotlessi",
    "circumflex", "tilde", "macron", "breve", "dotaccent", "ring", "cedilla", "hungarumlaut",
    "ogonek", "caron", "Lslash", "lslash", "Scaron", "scaron", "Zcaron", "zcaron",
    "brokenbar", "Eth", "eth", "Yacute", "yacute", "Thorn", "thorn", "minus",
    "multiply", "onesuperior", "twosuperior", "threesuperior", "onehalf", "onequarter", "threequarters", "franc",
    "Gbreve", "gbreve", "Idotaccent", "Scedilla", "scedilla", "Cacute", "cacute", "Ccaron",
    "ccaron", "dcroat"
  ]

  val macIdxMap : int StringMap.map =
    Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty macNames258

  fun findMacIdx (name : string) : int option =
    StringMap.find (macIdxMap, name)

  fun defaultNotdef (upm : int) : glyph_spec =
    let
      val w = Real.fromInt upm * 0.5
      val h = Real.fromInt upm * 0.7
      val m = Real.fromInt upm * 0.05
      val outer = [
        G.SegLine (G.pt (m, 0.0), G.pt (w - m, 0.0)),
        G.SegLine (G.pt (w - m, 0.0), G.pt (w - m, h)),
        G.SegLine (G.pt (w - m, h), G.pt (m, h)),
        G.SegLine (G.pt (m, h), G.pt (m, 0.0))
      ]
    in
      {
        name = ".notdef",
        codepoints = [],
        advanceWidth = Int.max (1, upm div 2),
        lsb = Real.round m,
        contours = [outer]
      }
    end

  fun ensureNotdef (upm : int, glyphs : glyph_spec list) : glyph_spec list =
    case glyphs of
      [] => [defaultNotdef upm]
    | g :: _ => if #name g = ".notdef" then glyphs else defaultNotdef upm :: glyphs

  fun buildHeadTable {unitsPerEm : int, xMin : int, yMin : int, xMax : int, yMax : int,
                      indexToLocFormat : int} : Word8Vector.vector =
    let val b = B.newBuf 54
    in
      B.putU16 (b, 1); (* majorVersion *)
      B.putU16 (b, 0); (* minorVersion *)
      B.putFixed (b, 1.0); (* fontRevision *)
      B.putU32w (b, 0w0); (* checkSumAdjustment placeholder *)
      B.putU32w (b, 0wx5F0F3CF5); (* magicNumber *)
      B.putU16 (b, 0x000B); (* flags *)
      B.putU16 (b, unitsPerEm);
      B.putZeros (b, 16); (* created + modified LONGDATETIME *)
      B.putI16 (b, xMin);
      B.putI16 (b, yMin);
      B.putI16 (b, xMax);
      B.putI16 (b, yMax);
      B.putU16 (b, 0); (* macStyle *)
      B.putU16 (b, 8); (* lowestRecPPEM *)
      B.putI16 (b, 2); (* fontDirectionHint *)
      B.putI16 (b, indexToLocFormat);
      B.putI16 (b, 0); (* glyphDataFormat *)
      B.toVector b
    end

  fun buildHheaTable {ascender : int, descender : int, lineGap : int,
                      advanceWidthMax : int, minLsb : int, minRsb : int,
                      xMaxExtent : int, numHMetrics : int} : Word8Vector.vector =
    let val b = B.newBuf 36
    in
      B.putU16 (b, 1); (* majorVersion *)
      B.putU16 (b, 0); (* minorVersion *)
      B.putI16 (b, ascender);
      B.putI16 (b, descender);
      B.putI16 (b, lineGap);
      B.putU16 (b, advanceWidthMax);
      B.putI16 (b, minLsb);
      B.putI16 (b, minRsb);
      B.putI16 (b, xMaxExtent);
      B.putI16 (b, 1); (* caretSlopeRise *)
      B.putI16 (b, 0); (* caretSlopeRun *)
      B.putI16 (b, 0); (* caretOffset *)
      B.putZeros (b, 8); (* 4 reserved i16 *)
      B.putI16 (b, 0); (* metricDataFormat *)
      B.putU16 (b, numHMetrics);
      B.toVector b
    end

  fun buildHmtxTable (metricsList : {advanceWidth : int, lsb : int} list) : Word8Vector.vector =
    let val b = B.newBuf (List.length metricsList * 4)
    in
      List.app (fn {advanceWidth, lsb} => (
        B.putU16 (b, Int.max (0, advanceWidth));
        B.putI16 (b, lsb)
      )) metricsList;
      B.toVector b
    end

  fun buildMaxpV1 {numGlyphs : int, maxPoints : int, maxContours : int} : Word8Vector.vector =
    let val b = B.newBuf 32
    in
      B.putU32w (b, 0wx00010000);
      B.putU16 (b, numGlyphs);
      B.putU16 (b, maxPoints);
      B.putU16 (b, maxContours);
      B.putU16 (b, 0); (* maxCompositePoints *)
      B.putU16 (b, 0); (* maxCompositeContours *)
      B.putU16 (b, 2); (* maxZones *)
      B.putU16 (b, 0); (* maxTwilightPoints *)
      B.putU16 (b, 0); (* maxStorage *)
      B.putU16 (b, 0); (* maxFunctionDefs *)
      B.putU16 (b, 0); (* maxInstructionDefs *)
      B.putU16 (b, 0); (* maxStackElements *)
      B.putU16 (b, 0); (* maxSizeOfInstructions *)
      B.putU16 (b, 0); (* maxComponentElements *)
      B.putU16 (b, 0); (* maxComponentDepth *)
      B.toVector b
    end

  fun buildMaxpV05 (numGlyphs : int) : Word8Vector.vector =
    let val b = B.newBuf 6
    in
      B.putU32w (b, 0wx00005000);
      B.putU16 (b, numGlyphs);
      B.toVector b
    end

  fun buildOs2Table {unitsPerEm : int, ascender : int, descender : int, lineGap : int,
                     yMin : int, yMax : int, avgWidth : int,
                     firstChar : int, lastChar : int} : Word8Vector.vector =
    let
      val b = B.newBuf 96
      val subSize = unitsPerEm * 65 div 100
      val winAsc = Int.max (0, Int.max (ascender, yMax))
      val winDesc = Int.max (0, Int.max (~descender, ~yMin))
      val xHeight = Int.max (0, ascender div 2)
      val capHeight = Int.max (0, (ascender * 7) div 10)
    in
      B.putU16 (b, 4); (* version 4 *)
      B.putI16 (b, avgWidth);
      B.putU16 (b, 400); (* usWeightClass Regular *)
      B.putU16 (b, 5);   (* usWidthClass Medium *)
      B.putU16 (b, 0);   (* fsType Installable *)
      B.putI16 (b, subSize); B.putI16 (b, subSize);
      B.putI16 (b, 0); B.putI16 (b, unitsPerEm div 10);
      B.putI16 (b, subSize); B.putI16 (b, subSize);
      B.putI16 (b, 0); B.putI16 (b, unitsPerEm * 45 div 100);
      B.putI16 (b, Int.max (1, unitsPerEm div 20));
      B.putI16 (b, ascender div 3);
      B.putI16 (b, 0); (* sFamilyClass *)
      B.putZeros (b, 10); (* panose *)
      B.putU32 (b, 1); B.putU32 (b, 0); B.putU32 (b, 0); B.putU32 (b, 0); (* ulUnicodeRange *)
      B.putTag (b, "RUNE");
      B.putU16 (b, 0x0040); (* fsSelection: REGULAR *)
      B.putU16 (b, firstChar);
      B.putU16 (b, lastChar);
      B.putI16 (b, ascender);
      B.putI16 (b, descender);
      B.putI16 (b, lineGap);
      B.putU16 (b, winAsc);
      B.putU16 (b, winDesc);
      B.putU32 (b, 1); B.putU32 (b, 0); (* ulCodePageRange *)
      B.putI16 (b, xHeight);
      B.putI16 (b, capHeight);
      B.putU16 (b, 0); (* usDefaultChar *)
      B.putU16 (b, 32); (* usBreakChar *)
      B.putU16 (b, 0); (* usMaxContext *)
      B.toVector b
    end

  fun buildPostV2 (glyphNames : string list) : Word8Vector.vector =
    let
      val customNames : string list ref = ref []
      val customMap : int StringMap.map ref = ref StringMap.empty
      val customCount = ref 0
      fun intern name =
        case findMacIdx name of
          SOME idx => idx
        | NONE =>
            (case StringMap.find (!customMap, name) of
               SOME idx => idx
             | NONE =>
                 let
                   val idx = 258 + !customCount
                   val () = customNames := name :: !customNames
                   val () = customMap := StringMap.insert (!customMap, name, idx)
                   val () = customCount := !customCount + 1
                 in
                   idx
                 end)
      val indices = List.map intern glyphNames
      val b = B.newBuf (34 + List.length indices * 2 + 64)
    in
      B.putU32w (b, 0wx00020000); (* version 2.0 *)
      B.putFixed (b, 0.0); (* italicAngle *)
      B.putI16 (b, ~100); (* underlinePosition *)
      B.putI16 (b, 50);   (* underlineThickness *)
      B.putU32 (b, 0);    (* isFixedPitch *)
      B.putZeros (b, 16); (* min/maxMemType42/1 *)
      B.putU16 (b, List.length indices);
      List.app (fn idx => B.putU16 (b, idx)) indices;
      List.app (fn s =>
        let
          val sl = Int.min (255, String.size s)
        in
          B.putU8 (b, sl);
          B.putBytes (b, B.stringToBytes (String.substring (s, 0, sl)))
        end) (List.rev (!customNames));
      B.toVector b
    end

  fun buildPostV3 () : Word8Vector.vector =
    let val b = B.newBuf 32
    in
      B.putU32w (b, 0wx00030000); (* version 3.0 *)
      B.putFixed (b, 0.0);
      B.putI16 (b, ~100);
      B.putI16 (b, 50);
      B.putU32 (b, 0);
      B.putZeros (b, 16);
      B.toVector b
    end

  fun buildStandardNameRecords (spec : font_spec) : OpenType.name_record list =
    let
      val fam = #familyName spec
      val sty = #styleName spec
      val ps = OtCff.sanitizePsName (#postScriptName spec)
      val full = if sty = "" orelse sty = "Regular" then fam else fam ^ " " ^ sty
      val uniq = "Rune:" ^ ps ^ ":1.0"
      val ver = "Version 1.000"
      val pairs = [(1, fam), (2, sty), (3, uniq), (4, full), (5, ver), (6, ps)]
      val win = List.map (fn (nid, txt) =>
        {platformId = 3, encodingId = 1, languageId = 0x0409, nameId = nid, text = txt}) pairs
      val mac = List.map (fn (nid, txt) =>
        {platformId = 1, encodingId = 0, languageId = 0, nameId = nid, text = txt}) pairs
    in
      mac @ win
    end

  fun packSfnt (sfntVer : Word32.word, tables : (string * Word8Vector.vector) list) : OpenType.font =
    let
      val sorted = B.sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) tables
      val numTables = List.length sorted
      val {searchRange, entrySelector, rangeShift} = B.searchParams numTables
      val headerSize = 12 + numTables * 16
      val b = B.newBuf 2048
      fun pad4Len n = let val r = n mod 4 in if r = 0 then n else n + (4 - r) end
      val () = (
        B.putU32w (b, sfntVer);
        B.putU16 (b, numTables);
        B.putU16 (b, searchRange);
        B.putU16 (b, entrySelector);
        B.putU16 (b, rangeShift)
      )
      fun writeDir ([], _) = ()
        | writeDir ((t, d) :: rest, curOff) =
            let val origLen = Word8Vector.length d
            in
              B.putTag (b, t);
              B.putU32w (b, B.calcChecksumVec d);
              B.putU32 (b, curOff);
              B.putU32 (b, origLen);
              writeDir (rest, curOff + pad4Len origLen)
            end
      val () = writeDir (sorted, headerSize)
      val () = List.app (fn (_, d) => (B.putBytes (b, d); B.pad4 b)) sorted
      val raw = B.toVector b
      (* Re-serialize via OpenType.parse + toBytes + parse so head.checkSumAdjustment is exact *)
      val f0 = OpenType.parse raw
    in
      OpenType.parse (OpenType.toBytes f0)
    end

  fun collectCmapFromSpecs (glyphs : glyph_spec list) : (int * int) list * int * int =
    let
      fun loop ([], _, acc) = acc
        | loop (g :: rest, gid, acc) =
            if gid = 0 then loop (rest, gid + 1, acc)
            else
              let val next = List.foldl (fn (cp, a) => (cp, gid) :: a) acc (#codepoints g)
              in loop (rest, gid + 1, next) end
      val pairs = loop (glyphs, 0, [])
      val bmpCps = List.map #1 (List.filter (fn (cp, _) => cp >= 0 andalso cp <= 0xFFFF) pairs)
      val (firstChar, lastChar) =
        case bmpCps of
          [] => (0, 0)
        | c0 :: cs =>
            List.foldl (fn (c, (lo, hi)) => (Int.min (c, lo), Int.max (c, hi))) (c0, c0) cs
    in
      (pairs, firstChar, lastChar)
    end

  fun computeHheaStats (glyphs : glyph_spec list, bboxes : (int * int * int * int) option list) =
    let
      fun loop ([], _, advMax, minLsb, minRsb, maxExt, sumW, cntW, bbAcc) =
            let
              val avgW = if cntW > 0 then sumW div cntW else 500
              val (xMin, yMin, xMax, yMax) =
                case bbAcc of
                  NONE => (0, 0, 0, 0)
                | SOME b => b
            in
              {
                advanceWidthMax = advMax,
                minLsb = if minLsb = 32767 then 0 else minLsb,
                minRsb = if minRsb = 32767 then 0 else minRsb,
                xMaxExtent = maxExt,
                avgWidth = avgW,
                xMin = xMin, yMin = yMin, xMax = xMax, yMax = yMax
              }
            end
        | loop (g :: gs, bbOpt :: bbs, advMax, minLsb, minRsb, maxExt, sumW, cntW, bbAcc) =
            let
              val aw = Int.max (0, #advanceWidth g)
              val lsb = #lsb g
              val (nMinLsb, nMinRsb, nMaxExt, nBb) =
                case bbOpt of
                  NONE => (minLsb, minRsb, maxExt, bbAcc)
                | SOME (x0, y0, x1, y1) =>
                    let
                      val rsb = aw - (lsb + (x1 - x0))
                      val ext = lsb + (x1 - x0)
                      val merged =
                        case bbAcc of
                          NONE => SOME (x0, y0, x1, y1)
                        | SOME (ax0, ay0, ax1, ay1) =>
                            SOME (Int.min (x0, ax0), Int.min (y0, ay0),
                                  Int.max (x1, ax1), Int.max (y1, ay1))
                    in
                      (Int.min (lsb, minLsb), Int.min (rsb, minRsb), Int.max (ext, maxExt), merged)
                    end
              val (nSum, nCnt) = if aw > 0 then (sumW + aw, cntW + 1) else (sumW, cntW)
            in
              loop (gs, bbs, Int.max (aw, advMax), nMinLsb, nMinRsb, nMaxExt, nSum, nCnt, nBb)
            end
        | loop _ =
            {advanceWidthMax = 0, minLsb = 0, minRsb = 0, xMaxExtent = 0,
             avgWidth = 500, xMin = 0, yMin = 0, xMax = 0, yMax = 0}
    in
      loop (glyphs, bboxes, 0, 32767, 32767, 0, 0, 0, NONE)
    end

  (* ---- createTrueType ---- *)

  fun createTrueType (spec : font_spec) : OpenType.font =
    let
      val upm = if #unitsPerEm spec <= 0 then 1000 else #unitsPerEm spec
      val glyphs = ensureNotdef (upm, #glyphs spec)
      val numGlyphs = List.length glyphs
      val encoded = List.map (fn g => OtGlyf.encodeSimpleGlyph (#contours g)) glyphs
      val maxPts = List.foldl (fn (e, m) => Int.max (#numPoints e, m)) 0 encoded
      val maxCtrs = List.foldl (fn (e, m) => Int.max (#numContours e, m)) 0 encoded
      val {glyf, loca, indexToLocFormat} = OtGlyf.buildGlyfAndLoca (List.map #bytes encoded)
      val bboxes = List.map #bbox encoded
      val stats = computeHheaStats (glyphs, bboxes)
      val (cmapPairs, firstChar, lastChar) = collectCmapFromSpecs glyphs
      val headBytes = buildHeadTable {
        unitsPerEm = upm,
        xMin = #xMin stats, yMin = #yMin stats, xMax = #xMax stats, yMax = #yMax stats,
        indexToLocFormat = indexToLocFormat
      }
      val hheaBytes = buildHheaTable {
        ascender = #ascender spec, descender = #descender spec, lineGap = #lineGap spec,
        advanceWidthMax = #advanceWidthMax stats,
        minLsb = #minLsb stats, minRsb = #minRsb stats,
        xMaxExtent = #xMaxExtent stats,
        numHMetrics = numGlyphs
      }
      val hmtxBytes = buildHmtxTable (List.map (fn g => {advanceWidth = #advanceWidth g, lsb = #lsb g}) glyphs)
      val maxpBytes = buildMaxpV1 {numGlyphs = numGlyphs, maxPoints = maxPts, maxContours = maxCtrs}
      val os2Bytes = buildOs2Table {
        unitsPerEm = upm, ascender = #ascender spec, descender = #descender spec,
        lineGap = #lineGap spec, yMin = #yMin stats, yMax = #yMax stats,
        avgWidth = #avgWidth stats, firstChar = firstChar, lastChar = lastChar
      }
      val postBytes = buildPostV2 (List.map #name glyphs)
      val cmapBytes = OtCmap.encode cmapPairs
      val f0 = packSfnt (B.sfntTrueType, [
        ("OS/2", os2Bytes),
        ("cmap", cmapBytes),
        ("glyf", glyf),
        ("head", headBytes),
        ("hhea", hheaBytes),
        ("hmtx", hmtxBytes),
        ("loca", loca),
        ("maxp", maxpBytes),
        ("post", postBytes)
      ])
      val f1 = OpenType.withNames (f0, buildStandardNameRecords spec)
    in
      OpenType.parse (OpenType.toBytes f1)
    end

  (* ---- createCff ---- *)

  fun bboxOfContoursInt (contours : G.segment list list) : (int * int * int * int) option =
    case OtGlyf.computeBBox contours of
      G.EmptyBox => NONE
    | G.Box b => SOME (Real.floor (#minX b), Real.floor (#minY b),
                       Real.ceil (#maxX b), Real.ceil (#maxY b))

  fun ensureUniqueGlyphNames (glyphs : glyph_spec list) : glyph_spec list =
    let
      fun dedup ([], _, _, acc) = List.rev acc
        | dedup (g :: rest, gid, used, acc) =
            if gid = 0 then
              dedup (rest, 1, StringSet.add (used, ".notdef"), g :: acc)
            else
              let
                val base = if #name g = "" orelse #name g = ".notdef" then "g" ^ Int.toString gid
                           else #name g
                fun pick cand k =
                  if not (StringSet.member (used, cand)) then cand
                  else pick (base ^ "_" ^ Int.toString k) (k + 1)
                val nm = pick base 1
                val g' = {
                  name = nm, codepoints = #codepoints g,
                  advanceWidth = #advanceWidth g, lsb = #lsb g, contours = #contours g
                }
              in
                dedup (rest, gid + 1, StringSet.add (used, nm), g' :: acc)
              end
    in
      dedup (glyphs, 0, StringSet.empty, [])
    end

  fun createCff (spec : font_spec) : OpenType.font =
    let
      val upm = if #unitsPerEm spec <= 0 then 1000 else #unitsPerEm spec
      val glyphs = ensureUniqueGlyphNames (ensureNotdef (upm, #glyphs spec))
      val numGlyphs = List.length glyphs
      val bboxes = List.map (fn g => bboxOfContoursInt (#contours g)) glyphs
      val stats = computeHheaStats (glyphs, bboxes)
      val (cmapPairs, firstChar, lastChar) = collectCmapFromSpecs glyphs
      val cffBytes = OtCff.encodeCff {
        psName = #postScriptName spec,
        unitsPerEm = upm,
        fontBBox = (#xMin stats, #yMin stats, #xMax stats, #yMax stats),
        glyphs = List.map (fn g => {
          name = #name g, advanceWidth = #advanceWidth g, contours = #contours g
        }) glyphs
      }
      val headBytes = buildHeadTable {
        unitsPerEm = upm,
        xMin = #xMin stats, yMin = #yMin stats, xMax = #xMax stats, yMax = #yMax stats,
        indexToLocFormat = 0
      }
      val hheaBytes = buildHheaTable {
        ascender = #ascender spec, descender = #descender spec, lineGap = #lineGap spec,
        advanceWidthMax = #advanceWidthMax stats,
        minLsb = #minLsb stats, minRsb = #minRsb stats,
        xMaxExtent = #xMaxExtent stats,
        numHMetrics = numGlyphs
      }
      val hmtxBytes = buildHmtxTable (List.map (fn g => {advanceWidth = #advanceWidth g, lsb = #lsb g}) glyphs)
      val maxpBytes = buildMaxpV05 numGlyphs
      val os2Bytes = buildOs2Table {
        unitsPerEm = upm, ascender = #ascender spec, descender = #descender spec,
        lineGap = #lineGap spec, yMin = #yMin stats, yMax = #yMax stats,
        avgWidth = #avgWidth stats, firstChar = firstChar, lastChar = lastChar
      }
      val postBytes = buildPostV3 ()
      val cmapBytes = OtCmap.encode cmapPairs
      val f0 = packSfnt (B.sfntOtto, [
        ("CFF ", cffBytes),
        ("OS/2", os2Bytes),
        ("cmap", cmapBytes),
        ("head", headBytes),
        ("hhea", hheaBytes),
        ("hmtx", hmtxBytes),
        ("maxp", maxpBytes),
        ("post", postBytes)
      ])
      val f1 = OpenType.withNames (f0, buildStandardNameRecords spec)
    in
      OpenType.parse (OpenType.toBytes f1)
    end

  (* ---- replaceGlyph ---- *)

  fun patchU16 (v : Word8Vector.vector, off : int, n : int) : Word8Vector.vector =
    let
      val w = Word.andb (Word.fromInt n, 0wxFFFF)
      val hi = Word8.fromInt (Word.toInt (Word.>> (w, 0w8)))
      val lo = Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))
    in
      Word8Vector.tabulate (Word8Vector.length v, fn i =>
        if i = off then hi else if i = off + 1 then lo else Word8Vector.sub (v, i))
    end

  fun replaceGlyph (font : OpenType.font, gid : int,
                    {advanceWidth, lsb, contours} : {
                      advanceWidth : int, lsb : int, contours : G.segment list list
                    }) : OpenType.font =
    wrapBin (fn () =>
    let
      val numGlyphs = OpenType.glyphCount font
      val () = if gid < 0 orelse gid >= numGlyphs then
                 fail (OpenType.CorruptTable, NONE, "glyph ID out of range: " ^ Int.toString gid)
               else ()
      val newHmetrics =
        List.tabulate (numGlyphs, fn i =>
          if i = gid then {advanceWidth = advanceWidth, lsb = lsb}
          else OpenType.horizontalMetric (font, i))
      val newHmtx = buildHmtxTable newHmetrics
      val newHhea =
        case OpenType.rawTable (font, "hhea") of
          SOME h => patchU16 (h, 34, numGlyphs)
        | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing hhea table")
    in
      case OpenType.flavor font of
        OpenType.TrueType =>
          (case (OpenType.rawTable (font, "head"),
                 OpenType.rawTable (font, "loca"),
                 OpenType.rawTable (font, "glyf"),
                 OpenType.rawTable (font, "maxp")) of
             (SOME head, SOME loca, SOME glyf, SOME maxp) =>
               let
                 val locaOffs = OtGlyf.parseLoca (head, loca, numGlyphs)
                 val encNew = OtGlyf.encodeSimpleGlyph contours
                 val records =
                   List.tabulate (numGlyphs, fn i =>
                     if i = gid then #bytes encNew
                     else
                       let
                         val s = Vector.sub (locaOffs, i)
                         val e = Vector.sub (locaOffs, i + 1)
                       in
                         B.slice (glyf, s, e - s)
                       end)
                 val {glyf = newGlyf, loca = newLoca, indexToLocFormat} =
                   OtGlyf.buildGlyfAndLoca records
                 val newHead = patchU16 (head, 50, indexToLocFormat)
                 val newMaxp =
                   if Word8Vector.length maxp >= 10 then
                     let
                       val curMaxPts = B.u16 (maxp, 6)
                       val curMaxCtrs = B.u16 (maxp, 8)
                       val m1 = patchU16 (maxp, 6, Int.max (curMaxPts, #numPoints encNew))
                     in
                       patchU16 (m1, 8, Int.max (curMaxCtrs, #numContours encNew))
                     end
                   else maxp
                 val f1 = OpenType.withRawTable (font, "head", newHead)
                 val f2 = OpenType.withRawTable (f1, "hhea", newHhea)
                 val f3 = OpenType.withRawTable (f2, "hmtx", newHmtx)
                 val f4 = OpenType.withRawTable (f3, "maxp", newMaxp)
                 val f5 = OpenType.withRawTable (f4, "loca", newLoca)
                 val f6 = OpenType.withRawTable (f5, "glyf", newGlyf)
               in
                 OpenType.parse (OpenType.toBytes f6)
               end
           | _ => fail (OpenType.MissingRequiredTable, NONE, "missing TrueType outline tables"))
      | flv =>
          let
            val isCff2 = (flv = OpenType.Cff2)
            val cffBytes =
              case OpenType.rawTable (font, if isCff2 then "CFF2" else "CFF ") of
                SOME b => b
              | NONE => fail (OpenType.MissingRequiredTable, NONE, "missing CFF table")
            val cf = OtCff.parseCff (cffBytes, isCff2)
            val m = OpenType.metrics font
            val psName = case OpenType.postScriptName font of SOME s => s | NONE => "RuneFont"
            val usedNames : StringSet.set ref = ref (StringSet.singleton ".notdef")
            fun uniqueName (i, cand) =
              if i = 0 then ".notdef"
              else
                let
                  val base = if cand = "" orelse cand = ".notdef" then "g" ^ Int.toString i else cand
                  fun pick s k =
                    if not (StringSet.member (!usedNames, s)) then
                      (usedNames := StringSet.add (!usedNames, s); s)
                    else pick (base ^ "_" ^ Int.toString k) (k + 1)
                in pick base 1 end
            val glyphsIn =
              List.tabulate (numGlyphs, fn i =>
                let
                  val nm = uniqueName (i, case OtCff.glyphName (cf, i) of SOME s => s | NONE => "g" ^ Int.toString i)
                  val aw = if i = gid then advanceWidth else #advanceWidth (OpenType.horizontalMetric (font, i))
                  val ctrs = if i = gid then contours else OtCff.decodeGlyph (cf, i)
                in
                  {name = nm, advanceWidth = aw, contours = ctrs}
                end)
            val newCff = OtCff.encodeCff {
              psName = psName,
              unitsPerEm = #unitsPerEm m,
              fontBBox = (#xMin m, #yMin m, #xMax m, #yMax m),
              glyphs = glyphsIn
            }
            val f0 = if isCff2 then OpenType.removeTable (font, "CFF2") else font
            val f1 = OpenType.withRawTable (f0, "hhea", newHhea)
            val f2 = OpenType.withRawTable (f1, "hmtx", newHmtx)
            val f3 = OpenType.withRawTable (f2, "CFF ", newCff)
          in
            OpenType.parse (OpenType.toBytes f3)
          end
    end)
end
