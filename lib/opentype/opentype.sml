(* OpenType 1.9.1 and Apple TrueType sfnt / TTC container implementation. *)

(* Implements: OPENTYPE *)
structure OpenType :> OPENTYPE =
struct
  structure B = OtBin

  datatype flavor = TrueType | Cff | Cff2

  type metrics = {
    unitsPerEm : int,
    ascender : int,
    descender : int,
    lineGap : int,
    xMin : int,
    yMin : int,
    xMax : int,
    yMax : int,
    numGlyphs : int,
    macStyle : int,
    italicAngle : real,
    capHeight : int option,
    xHeight : int option,
    weightClass : int option
  }

  type hmetric = {advanceWidth : int, lsb : int}
  type vmetric = {advanceHeight : int, tsb : int}

  type name_record = {
    platformId : int,
    encodingId : int,
    languageId : int,
    nameId : int,
    text : string
  }

  type permissions = {
    fsType : int,
    embeddable : bool,
    subsettable : bool,
    bitmapOnly : bool
  }

  datatype error_code =
      InvalidHeader
    | InvalidTableDirectory
    | InvalidChecksum
    | MissingRequiredTable
    | CorruptTable
    | UnsupportedFormat
    | RecursionLimitExceeded
    | TruncatedData

  exception OpenTypeError of {code : error_code, offset : int option, message : string}

  fun mapErrCode c =
    case c of
      B.InvalidHeader => InvalidHeader
    | B.InvalidTableDirectory => InvalidTableDirectory
    | B.InvalidChecksum => InvalidChecksum
    | B.MissingRequiredTable => MissingRequiredTable
    | B.CorruptTable => CorruptTable
    | B.UnsupportedFormat => UnsupportedFormat
    | B.RecursionLimitExceeded => RecursionLimitExceeded
    | B.TruncatedData => TruncatedData

  fun raiseErr (code, off, msg) =
    raise OpenTypeError {code = code, offset = off, message = msg}

  fun wrapBin (f : unit -> 'a) : 'a =
    f ()
    handle B.BinError {code, offset, message} =>
      raise OpenTypeError {code = mapErrCode code, offset = offset, message = message}

  (* ---- 258 Standard Macintosh post glyph names ---- *)

  val macStandardNames : string vector = Vector.fromList [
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

  datatype post_names =
      PostNone
    | PostV1
    | PostV2 of {indices : int vector, custom : string vector}
    | PostV25 of int vector

  type font = {
    sfntVersion : Word32.word,
    flavor : flavor,
    tables : (string * Word8Vector.vector) list,
    metrics : metrics,
    hmtx : hmetric vector,
    vmtx : vmetric vector option,
    cmap : OtCmap.parsed_cmap,
    postNames : post_names,
    names : name_record list,
    perms : permissions
  }

  (* ---- Table list helpers ---- *)

  fun findTable (tables : (string * Word8Vector.vector) list, tag : string) : Word8Vector.vector option =
    case tables of
      [] => NONE
    | (t, d) :: rest => if t = tag then SOME d else findTable (rest, tag)

  fun setTable (tables : (string * Word8Vector.vector) list, tag : string, data : Word8Vector.vector) =
    let
      fun ins [] = [(tag, data)]
        | ins ((t, d) :: rest) =
            case String.compare (tag, t) of
              LESS => (tag, data) :: (t, d) :: rest
            | EQUAL => (tag, data) :: rest
            | GREATER => (t, d) :: ins rest
    in
      ins tables
    end

  fun delTable (tables : (string * Word8Vector.vector) list, tag : string) =
    List.filter (fn (t, _) => t <> tag) tables

  (* ---- Individual table parsers ---- *)

  fun parseHead (v : Word8Vector.vector) =
    let
      val () = if Word8Vector.length v < 54 then
                 B.fail (B.TruncatedData, SOME 0, "head table shorter than 54 bytes")
               else ()
      val upm = B.u16 (v, 18)
      val () = if upm <= 0 then B.fail (B.CorruptTable, SOME 18, "head.unitsPerEm must be > 0") else ()
      val xMin = B.i16 (v, 36)
      val yMin = B.i16 (v, 38)
      val xMax = B.i16 (v, 40)
      val yMax = B.i16 (v, 42)
      val macStyle = B.u16 (v, 44)
    in
      {unitsPerEm = upm, xMin = xMin, yMin = yMin, xMax = xMax, yMax = yMax, macStyle = macStyle}
    end

  fun parseHhea (v : Word8Vector.vector) =
    let
      val () = if Word8Vector.length v < 36 then
                 B.fail (B.TruncatedData, SOME 0, "hhea table shorter than 36 bytes")
               else ()
      val asc = B.i16 (v, 4)
      val desc = B.i16 (v, 6)
      val gap = B.i16 (v, 8)
      val numHMetrics = B.u16 (v, 34)
    in
      {ascender = asc, descender = desc, lineGap = gap, numHMetrics = numHMetrics}
    end

  fun parseMaxp (v : Word8Vector.vector) =
    let
      val () = if Word8Vector.length v < 6 then
                 B.fail (B.TruncatedData, SOME 0, "maxp table shorter than 6 bytes")
               else ()
      val numGlyphs = B.u16 (v, 4)
      val () = if numGlyphs <= 0 then
                 B.fail (B.CorruptTable, SOME 4, "maxp.numGlyphs must be > 0")
               else ()
    in
      numGlyphs
    end

  fun parseHmtx (strict : bool, v : Word8Vector.vector, numGlyphs : int, numHMetrics : int) : hmetric vector =
    let
      val len = Word8Vector.length v
      val () =
        if strict then
          if numHMetrics <= 0 then
            B.fail (B.CorruptTable, SOME 0, "hhea.numberOfHMetrics must be > 0")
          else
            let
              val effH = Int.min (numHMetrics, numGlyphs)
              val need = effH * 4 + (numGlyphs - effH) * 2
            in
              if len < need then
                B.fail (B.TruncatedData, SOME len, "hmtx table truncated")
              else ()
            end
        else ()
      val effH = Int.max (0, Int.min (numHMetrics, Int.min (numGlyphs, len div 4)))
      val lastAdv =
        if effH > 0 then B.u16 (v, (effH - 1) * 4)
        else 0
      val tailBase = effH * 4
    in
      Vector.tabulate (numGlyphs, fn gid =>
        if gid < effH then
          {advanceWidth = B.u16 (v, gid * 4), lsb = B.i16 (v, gid * 4 + 2)}
        else
          let val lsbOff = tailBase + (gid - effH) * 2
          in
            if lsbOff + 2 <= len then
              {advanceWidth = lastAdv, lsb = B.i16 (v, lsbOff)}
            else
              {advanceWidth = lastAdv, lsb = 0}
          end)
    end

  fun parseVmtx (vheaOpt : Word8Vector.vector option, vmtxOpt : Word8Vector.vector option,
                 numGlyphs : int) : vmetric vector option =
    case (vheaOpt, vmtxOpt) of
      (SOME vhea, SOME vmtx) =>
        if Word8Vector.length vhea < 36 then NONE
        else
          let
            val numV = B.u16 (vhea, 34)
            val len = Word8Vector.length vmtx
            val effV = Int.max (0, Int.min (numV, Int.min (numGlyphs, len div 4)))
          in
            if effV = 0 then NONE
            else
              let
                val lastAdv = B.u16 (vmtx, (effV - 1) * 4)
                val tailBase = effV * 4
              in
                SOME (Vector.tabulate (numGlyphs, fn gid =>
                  if gid < effV then
                    {advanceHeight = B.u16 (vmtx, gid * 4), tsb = B.i16 (vmtx, gid * 4 + 2)}
                  else
                    let val tsbOff = tailBase + (gid - effV) * 2
                    in
                      if tsbOff + 2 <= len then
                        {advanceHeight = lastAdv, tsb = B.i16 (vmtx, tsbOff)}
                      else
                        {advanceHeight = lastAdv, tsb = 0}
                    end))
              end
          end
    | _ => NONE

  fun parseOs2 (os2Opt : Word8Vector.vector option) =
    let
      val defaultPerms : permissions = {
        fsType = 0, embeddable = true, subsettable = true, bitmapOnly = false
      }
    in
      case os2Opt of
        NONE => {weightClass = NONE, xHeight = NONE, capHeight = NONE, perms = defaultPerms}
      | SOME v =>
          let val len = Word8Vector.length v
          in
            if len < 10 then
              {weightClass = NONE, xHeight = NONE, capHeight = NONE, perms = defaultPerms}
            else
              let
                val ver = B.u16 (v, 0)
                val wc = B.u16 (v, 4)
                val fsType = B.u16 (v, 8)
                val w = Word.fromInt fsType
                (* OpenType OS/2 fsType: bit 1 (0x0002) is Restricted License; bits 2/3 override *)
                val restricted = Word.andb (w, 0wx0002) <> 0w0 andalso Word.andb (w, 0wx000C) = 0w0
                val perms : permissions = {
                  fsType = fsType,
                  embeddable = not restricted,
                  subsettable = Word.andb (w, 0wx0100) = 0w0,
                  bitmapOnly = Word.andb (w, 0wx0200) <> 0w0
                }
                val (xh, ch) =
                  if ver >= 2 andalso len >= 90 then
                    (SOME (B.i16 (v, 86)), SOME (B.i16 (v, 88)))
                  else (NONE, NONE)
              in
                {weightClass = SOME wc, xHeight = xh, capHeight = ch, perms = perms}
              end
          end
    end

  fun parsePost (postOpt : Word8Vector.vector option) : {italicAngle : real, names : post_names} =
    case postOpt of
      NONE => {italicAngle = 0.0, names = PostNone}
    | SOME v =>
        let val len = Word8Vector.length v
        in
          if len < 32 then {italicAngle = 0.0, names = PostNone}
          else
            let
              val ver = B.u32w (v, 0)
              val italic = B.fixed (v, 4)
              val names =
                if ver = 0wx00010000 then PostV1
                else if ver = 0wx00020000 then
                  if len < 34 then PostNone
                  else
                    let
                      val n = B.u16 (v, 32)
                      val idxEnd = 34 + n * 2
                    in
                      if idxEnd > len then PostNone
                      else
                        let
                          val indices = Vector.tabulate (n, fn i => B.u16 (v, 34 + i * 2))
                          fun readPascal (pos, acc) =
                            if pos >= len then Vector.fromList (List.rev acc)
                            else
                              let val slen = B.u8 (v, pos)
                              in
                                if pos + 1 + slen > len then Vector.fromList (List.rev acc)
                                else
                                  readPascal (pos + 1 + slen,
                                              B.bytesToString (v, pos + 1, slen) :: acc)
                              end
                          val custom = readPascal (idxEnd, [])
                        in
                          PostV2 {indices = indices, custom = custom}
                        end
                    end
                else if ver = 0wx00025000 then
                  if len < 34 then PostNone
                  else
                    let val n = B.u16 (v, 32)
                    in
                      if 34 + n > len then PostNone
                      else PostV25 (Vector.tabulate (n, fn i => B.i8 (v, 34 + i)))
                    end
                else PostNone
            in
              {italicAngle = italic, names = names}
            end
        end

  fun parseNameTable (nameOpt : Word8Vector.vector option) : name_record list =
    case nameOpt of
      NONE => []
    | SOME v =>
        let val len = Word8Vector.length v
        in
          if len < 6 then []
          else
            let
              val count = B.u16 (v, 2)
              val storageOff = B.u16 (v, 4)
              fun loop (i, acc) =
                if i >= count then List.rev acc
                else
                  let val rOff = 6 + i * 12
                  in
                    if rOff + 12 > len then List.rev acc
                    else
                      let
                        val plat = B.u16 (v, rOff)
                        val enc = B.u16 (v, rOff + 2)
                        val lang = B.u16 (v, rOff + 4)
                        val nid = B.u16 (v, rOff + 6)
                        val slen = B.u16 (v, rOff + 8)
                        val soff = B.u16 (v, rOff + 10)
                        val absOff = storageOff + soff
                      in
                        if absOff < 0 orelse absOff + slen > len then
                          loop (i + 1, acc)
                        else
                          let
                            val txt =
                              if plat = 0 orelse plat = 3 then
                                B.decodeUtf16BE (v, absOff, slen)
                              else if plat = 1 andalso enc = 0 then
                                B.decodeMacRoman (v, absOff, slen)
                              else
                                B.bytesToString (v, absOff, slen)
                            val recd : name_record = {
                              platformId = plat,
                              encodingId = enc,
                              languageId = lang,
                              nameId = nid,
                              text = txt
                            }
                          in
                            loop (i + 1, recd :: acc)
                          end
                      end
                  end
            in
              loop (0, [])
            end
        end

  fun determineFlavor (sfntVer : Word32.word, tables : (string * Word8Vector.vector) list) : flavor =
    if sfntVer = B.sfntOtto then
      (case (findTable (tables, "CFF "), findTable (tables, "CFF2")) of
         (NONE, SOME _) => Cff2
       | _ => Cff)
    else if sfntVer = B.sfntTrueType orelse sfntVer = B.sfntAppleTrue then
      TrueType
    else
      B.fail (B.InvalidHeader, SOME 0, "unrecognized sfntVersion")

  fun buildFont (strict : bool, sfntVer : Word32.word,
                 tables : (string * Word8Vector.vector) list,
                 fallbackMetrics : metrics option) : font =
    let
      val flv = determineFlavor (sfntVer, tables)
      val headInfo =
        case findTable (tables, "head") of
          SOME v => parseHead v
        | NONE =>
            if strict then B.fail (B.MissingRequiredTable, NONE, "missing required table: head")
            else
              (case fallbackMetrics of
                 SOME m => {unitsPerEm = #unitsPerEm m, xMin = #xMin m, yMin = #yMin m,
                            xMax = #xMax m, yMax = #yMax m, macStyle = #macStyle m}
               | NONE => {unitsPerEm = 1000, xMin = 0, yMin = 0, xMax = 0, yMax = 0, macStyle = 0})
      val hheaInfo =
        case findTable (tables, "hhea") of
          SOME v => parseHhea v
        | NONE =>
            if strict then B.fail (B.MissingRequiredTable, NONE, "missing required table: hhea")
            else
              (case fallbackMetrics of
                 SOME m => {ascender = #ascender m, descender = #descender m,
                            lineGap = #lineGap m, numHMetrics = #numGlyphs m}
               | NONE => {ascender = 800, descender = ~200, lineGap = 0, numHMetrics = 1})
      val numGlyphs =
        case findTable (tables, "maxp") of
          SOME v => parseMaxp v
        | NONE =>
            if strict then B.fail (B.MissingRequiredTable, NONE, "missing required table: maxp")
            else (case fallbackMetrics of SOME m => #numGlyphs m | NONE => 1)
      val hmtx =
        case findTable (tables, "hmtx") of
          SOME v => parseHmtx (strict, v, numGlyphs, #numHMetrics hheaInfo)
        | NONE =>
            if strict then B.fail (B.MissingRequiredTable, NONE, "missing required table: hmtx")
            else Vector.tabulate (numGlyphs, fn _ => {advanceWidth = 0, lsb = 0})
      val vmtx = parseVmtx (findTable (tables, "vhea"), findTable (tables, "vmtx"), numGlyphs)
      val os2 = parseOs2 (findTable (tables, "OS/2"))
      val post = parsePost (findTable (tables, "post"))
      val cmap =
        case findTable (tables, "cmap") of
          NONE => OtCmap.empty
        | SOME v =>
            if strict then OtCmap.parse v
            else (OtCmap.parse v handle B.BinError _ => OtCmap.empty)
      val nameRecs = parseNameTable (findTable (tables, "name"))
      val m : metrics = {
        unitsPerEm = #unitsPerEm headInfo,
        ascender = #ascender hheaInfo,
        descender = #descender hheaInfo,
        lineGap = #lineGap hheaInfo,
        xMin = #xMin headInfo,
        yMin = #yMin headInfo,
        xMax = #xMax headInfo,
        yMax = #yMax headInfo,
        numGlyphs = numGlyphs,
        macStyle = #macStyle headInfo,
        italicAngle = #italicAngle post,
        capHeight = #capHeight os2,
        xHeight = #xHeight os2,
        weightClass = #weightClass os2
      }
    in
      {
        sfntVersion = sfntVer,
        flavor = flv,
        tables = tables,
        metrics = m,
        hmtx = hmtx,
        vmtx = vmtx,
        cmap = cmap,
        postNames = #names post,
        names = nameRecs,
        perms = #perms os2
      }
    end

  (* ---- sfnt & TTC parsing ---- *)

  val maxTtcFaces = 1024

  fun makeSliceCache (bytes : Word8Vector.vector) : int * int -> Word8Vector.vector =
    let
      val fileLen = Word8Vector.length bytes
      val maxCopied =
        let val cap = 268435456 (* 256 MiB hard safety cap *)
        in if fileLen >= cap div 4 then cap else Int.max (65536, fileLen * 4) end
      val cache : (int * Word8Vector.vector) list IntMap.map ref = ref IntMap.empty
      val copied = ref 0
    in
      fn (tOff, tLen) =>
        let
          val () = B.checkRange (bytes, tOff, tLen)
          val bucket = case IntMap.find (!cache, tOff) of SOME bs => bs | NONE => []
        in
          case List.find (fn (l, _) => l = tLen) bucket of
            SOME (_, v) => v
          | NONE =>
              if tLen > maxCopied - !copied then
                B.fail (B.InvalidTableDirectory, SOME tOff,
                        "overlapping sfnt/TTC table payloads exceed memory amplification limit")
              else
                let
                  val v = B.slice (bytes, tOff, tLen)
                  val () = copied := !copied + tLen
                  val () = cache := IntMap.insert (!cache, tOff, (tLen, v) :: bucket)
                in
                  v
                end
        end
    end

  fun parseSfntAtWith (bytes : Word8Vector.vector, dirOff : int,
                       getSlice : int * int -> Word8Vector.vector) : font =
    let
      val () = B.checkRange (bytes, dirOff, 12)
      val sfntVer = B.u32w (bytes, dirOff)
      val () =
        if sfntVer = B.sfntTrueType orelse sfntVer = B.sfntAppleTrue orelse sfntVer = B.sfntOtto then ()
        else B.fail (B.InvalidHeader, SOME dirOff, "invalid sfntVersion magic")
      val numTables = B.u16 (bytes, dirOff + 4)
      val () =
        if numTables <= 0 then
          B.fail (B.InvalidTableDirectory, SOME (dirOff + 4), "sfnt numTables must be > 0")
        else
          B.checkRange (bytes, dirOff + 12, numTables * 16)
      fun readRecs (i, acc) =
        if i >= numTables then acc
        else
          let
            val rOff = dirOff + 12 + i * 16
            val t = B.tag (bytes, rOff)
            val tOff = B.u32 (bytes, rOff + 8)
            val tLen = B.u32 (bytes, rOff + 12)
            val payload = getSlice (tOff, tLen)
          in
            readRecs (i + 1, setTable (acc, t, payload))
          end
      val tables = readRecs (0, [])
    in
      buildFont (true, sfntVer, tables, NONE)
    end

  fun parse (bytes : Word8Vector.vector) : font =
    wrapBin (fn () => parseSfntAtWith (bytes, 0, makeSliceCache bytes))

  fun parseCollection (bytes : Word8Vector.vector) : font vector =
    wrapBin (fn () =>
      let
        val len = Word8Vector.length bytes
        val () = B.checkRange (bytes, 0, 4)
        val magic = B.u32w (bytes, 0)
        val getSlice = makeSliceCache bytes
      in
        if magic = B.sfntTtcf then
          let
            val () = B.checkRange (bytes, 0, 12)
            val maj = B.u16 (bytes, 4)
            val () =
              if maj = 1 orelse maj = 2 then ()
              else B.fail (B.UnsupportedFormat, SOME 4, "unsupported TTC major version")
            val numFonts = B.u32 (bytes, 8)
            val () =
              if numFonts <= 0 then
                B.fail (B.InvalidHeader, SOME 8, "TTC numFonts must be > 0")
              else if numFonts > maxTtcFaces then
                B.fail (B.InvalidHeader, SOME 8,
                        "TTC numFonts exceeds safety limit of " ^ Int.toString maxTtcFaces)
              else if numFonts > (len - 12) div 4 then
                B.fail (B.TruncatedData, SOME 12, "TTC offset table truncated")
              else ()
            val seenOffs : IntSet.set ref = ref IntSet.empty
            val faceOffs =
              Vector.tabulate (numFonts, fn i =>
                let
                  val off = B.u32 (bytes, 12 + i * 4)
                  val () =
                    if IntSet.member (!seenOffs, off) then
                      B.fail (B.InvalidHeader, SOME (12 + i * 4), "duplicate TTC face offset")
                    else
                      seenOffs := IntSet.add (!seenOffs, off)
                in
                  off
                end)
          in
            Vector.map (fn off => parseSfntAtWith (bytes, off, getSlice)) faceOffs
          end
        else
          Vector.fromList [parseSfntAtWith (bytes, 0, getSlice)]
      end)

  (* ---- sfnt & TTC serialization ---- *)

  fun zeroHeadAdjustment (v : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length v < 12 then v
    else
      Word8Vector.tabulate (Word8Vector.length v, fn i =>
        if i >= 8 andalso i < 12 then 0w0 else Word8Vector.sub (v, i))

  fun pad4Len (n : int) : int =
    let val r = n mod 4
    in if r = 0 then n else n + (4 - r) end

  fun toBytes (f : font) : Word8Vector.vector =
    wrapBin (fn () =>
      let
        val sorted = B.sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) (#tables f)
        val numTables = List.length sorted
        val {searchRange, entrySelector, rangeShift} = B.searchParams numTables
        val prepared =
          List.map (fn (t, d) =>
            let
              val payload = if t = "head" then zeroHeadAdjustment d else d
              val csum = B.calcChecksumVec payload
            in
              (t, payload, csum, Word8Vector.length payload)
            end) sorted
        val headerSize = 12 + numTables * 16
        val totalPayloadSize = List.foldl (fn ((_, _, _, l), acc) => acc + pad4Len l) 0 prepared
        val b = B.newBuf (headerSize + totalPayloadSize)
        val () = (
          B.putU32w (b, #sfntVersion f);
          B.putU16 (b, numTables);
          B.putU16 (b, searchRange);
          B.putU16 (b, entrySelector);
          B.putU16 (b, rangeShift)
        )
        (* Write directory records and find head offset *)
        fun writeDir ([], _, headOffOpt) = headOffOpt
          | writeDir ((t, _, csum, origLen) :: rest, curOff, headOffOpt) =
              let
                val () = (
                  B.putTag (b, t);
                  B.putU32w (b, csum);
                  B.putU32 (b, curOff);
                  B.putU32 (b, origLen)
                )
                val nextHead = if t = "head" andalso origLen >= 12 then SOME curOff else headOffOpt
              in
                writeDir (rest, curOff + pad4Len origLen, nextHead)
              end
        val headOffOpt = writeDir (prepared, headerSize, NONE)
        val () =
          List.app (fn (_, payload, _, _) => (B.putBytes (b, payload); B.pad4 b)) prepared
        val () =
          case headOffOpt of
            NONE => ()
          | SOME hOff =>
              let
                val raw = B.toVector b
                val wholeSum = B.calcChecksumVec raw
                val adj = Word32.- (B.headMagic, wholeSum)
              in
                B.setU32w (b, hOff + 8, adj)
              end
      in
        B.toVector b
      end)

  fun toCollectionBytes (fonts : font vector) : Word8Vector.vector =
    wrapBin (fn () =>
      let
        val nFonts = Vector.length fonts
        val () = if nFonts <= 0 then
                   B.fail (B.InvalidHeader, NONE, "toCollectionBytes requires at least one font")
                 else ()
        (* Prepare each face's sorted table list *)
        val faces = Vector.tabulate (nFonts, fn i =>
          let
            val f = Vector.sub (fonts, i)
            val sorted = B.sortBy (fn ((a, _), (b, _)) => String.compare (a, b)) (#tables f)
            val prepped =
              List.map (fn (t, d) =>
                let
                  val p = if t = "head" then zeroHeadAdjustment d else d
                in
                  (t, p, B.calcChecksumVec p, Word8Vector.length p)
                end) sorted
          in
            (#sfntVersion f, prepped)
          end)
        (* Compute directory offsets for each face *)
        val ttcHeaderSize = 12 + nFonts * 4
        fun computeDirOffs (i, curOff, acc) =
          if i >= nFonts then (List.rev acc, curOff)
          else
            let
              val (_, prepped) = Vector.sub (faces, i)
              val dirSize = 12 + List.length prepped * 16
            in
              computeDirOffs (i + 1, curOff + dirSize, curOff :: acc)
            end
        val (dirOffList, payloadBase) = computeDirOffs (0, ttcHeaderSize, [])
        (* Deduplicate identical (tag, payload) across faces *)
        val pool : (string * Word8Vector.vector * int) list ref = ref []
        val nextPayOff = ref payloadBase
        fun internPayload (t : string, p : Word8Vector.vector) : int =
          let
            fun find [] = NONE
              | find ((t', p', off) :: rest) =
                  if t' = t andalso p' = p then SOME off else find rest
          in
            case find (!pool) of
              SOME off => off
            | NONE =>
                let
                  val off = !nextPayOff
                  val () = nextPayOff := off + pad4Len (Word8Vector.length p)
                  val () = pool := (t, p, off) :: !pool
                in
                  off
                end
          end
        (* Assign payload offsets for every face's tables *)
        val faceDirs = Vector.tabulate (nFonts, fn i =>
          let
            val (ver, prepped) = Vector.sub (faces, i)
            val entries = List.map (fn (t, p, csum, origLen) =>
              (t, csum, internPayload (t, p), origLen)) prepped
          in
            (ver, entries)
          end)
        val b = B.newBuf (!nextPayOff)
        val () = (
          B.putU32w (b, B.sfntTtcf);
          B.putU16 (b, 1); (* majorVersion = 1 *)
          B.putU16 (b, 0); (* minorVersion = 0 *)
          B.putU32 (b, nFonts);
          List.app (fn off => B.putU32 (b, off)) dirOffList
        )
        val () =
          Vector.app (fn (ver, entries) =>
            let
              val nt = List.length entries
              val {searchRange, entrySelector, rangeShift} = B.searchParams nt
            in
              B.putU32w (b, ver);
              B.putU16 (b, nt);
              B.putU16 (b, searchRange);
              B.putU16 (b, entrySelector);
              B.putU16 (b, rangeShift);
              List.app (fn (t, csum, off, origLen) => (
                B.putTag (b, t);
                B.putU32w (b, csum);
                B.putU32 (b, off);
                B.putU32 (b, origLen)
              )) entries
            end) faceDirs
        val () =
          List.app (fn (_, p, _) => (B.putBytes (b, p); B.pad4 b)) (List.rev (!pool))
      in
        B.toVector b
      end)

  (* ---- Checksum verifier ---- *)

  fun verifyChecksums (bytes : Word8Vector.vector) : bool =
    let
      val len = Word8Vector.length bytes
    in
      if len < 12 then false
      else
        let
          val ver = B.u32w (bytes, 0)
        in
          if ver <> B.sfntTrueType andalso ver <> B.sfntAppleTrue andalso ver <> B.sfntOtto then
            false
          else
            let
              val numTables = B.u16 (bytes, 4)
            in
              if numTables <= 0 orelse 12 + numTables * 16 > len then false
              else
                let
                  fun checkRec i =
                    if i >= numTables then true
                    else
                      let
                        val rOff = 12 + i * 16
                        val t = B.tag (bytes, rOff)
                        val storedSum = B.u32w (bytes, rOff + 4)
                        val tOff = B.u32 (bytes, rOff + 8)
                        val tLen = B.u32 (bytes, rOff + 12)
                      in
                        if tOff < 0 orelse tLen < 0 orelse tOff > len orelse tLen > len - tOff then
                          false
                        else
                          let
                            val rawSum = B.calcChecksum (bytes, tOff, tLen)
                            val calcSum =
                              if t = "head" andalso tLen >= 12 then
                                Word32.- (rawSum, B.u32w (bytes, tOff + 8))
                              else rawSum
                          in
                            if calcSum <> storedSum then false
                            else checkRec (i + 1)
                          end
                      end
                in
                  checkRec 0 andalso B.calcChecksumVec bytes = B.headMagic
                end
            end
        end
    end
    handle B.BinError _ => false

  (* ---- Inspection queries ---- *)

  fun flavor (f : font) = #flavor f
  fun metrics (f : font) = #metrics f
  fun glyphCount (f : font) = #numGlyphs (#metrics f)

  fun glyphId (f : font, cp : int) = OtCmap.lookup (#cmap f, cp)
  fun glyphIdVariation (f : font, cp : int, vs : int) = OtCmap.lookupVariation (#cmap f, cp, vs)
  fun cmapEntries (f : font) = OtCmap.entries (#cmap f)

  fun horizontalMetric (f : font, gid : int) : hmetric =
    let val v = #hmtx f
    in
      if gid < 0 orelse gid >= Vector.length v then
        raiseErr (CorruptTable, NONE, "glyph ID out of range: " ^ Int.toString gid)
      else
        Vector.sub (v, gid)
    end

  fun verticalMetric (f : font, gid : int) : vmetric option =
    case #vmtx f of
      NONE => NONE
    | SOME v =>
        if gid < 0 orelse gid >= Vector.length v then NONE
        else SOME (Vector.sub (v, gid))

  fun glyphName (f : font, gid : int) : string option =
    if gid < 0 orelse gid >= glyphCount f then NONE
    else
      case #postNames f of
        PostNone => NONE
      | PostV1 =>
          if gid < Vector.length macStandardNames then SOME (Vector.sub (macStandardNames, gid))
          else NONE
      | PostV2 {indices, custom} =>
          if gid >= Vector.length indices then NONE
          else
            let val idx = Vector.sub (indices, gid)
            in
              if idx < 258 then SOME (Vector.sub (macStandardNames, idx))
              else
                let val ci = idx - 258
                in
                  if ci >= 0 andalso ci < Vector.length custom then SOME (Vector.sub (custom, ci))
                  else NONE
                end
            end
      | PostV25 offsets =>
          if gid >= Vector.length offsets then NONE
          else
            let val idx = gid + Vector.sub (offsets, gid)
            in
              if idx >= 0 andalso idx < 258 then SOME (Vector.sub (macStandardNames, idx))
              else NONE
            end

  fun names (f : font) = #names f

  fun pickName (recs : name_record list, targetId : int) : string option =
    let
      fun score (r : name_record) =
        if #nameId r <> targetId then 0
        else if #platformId r = 3 andalso (#encodingId r = 1 orelse #encodingId r = 10)
                andalso #languageId r = 0x0409 then 100
        else if #platformId r = 3 andalso (#encodingId r = 1 orelse #encodingId r = 10) then 80
        else if #platformId r = 0 then 70
        else if #platformId r = 1 andalso #encodingId r = 0 andalso #languageId r = 0 then 60
        else if #platformId r = 1 andalso #encodingId r = 0 then 40
        else 10
      fun loop ([], _, best) = best
        | loop (r :: rest, bestSc, best) =
            let val sc = score r
            in
              if sc > bestSc then loop (rest, sc, SOME (#text r))
              else loop (rest, bestSc, best)
            end
    in
      loop (recs, 0, NONE)
    end

  fun familyName f = pickName (#names f, 1)
  fun styleName f = pickName (#names f, 2)
  fun postScriptName f = pickName (#names f, 6)
  fun embeddingPermissions f = #perms f

  (* ---- Table-preserving access & modification ---- *)

  fun tableTags (f : font) = List.map #1 (#tables f)
  fun rawTable (f : font, tag : string) = findTable (#tables f, tag)

  fun withRawTable (f : font, tag : string, data : Word8Vector.vector) : font =
    wrapBin (fn () =>
      if String.size tag <> 4 then
        B.fail (B.InvalidTableDirectory, NONE, "table tag must be 4 bytes: " ^ tag)
      else
        let
          val newTables = setTable (#tables f, tag, data)
          val ver =
            if tag = "CFF " orelse tag = "CFF2" then B.sfntOtto
            else #sfntVersion f
        in
          buildFont (false, ver, newTables, SOME (#metrics f))
        end)

  fun removeTable (f : font, tag : string) : font =
    wrapBin (fn () =>
      let val newTables = delTable (#tables f, tag)
      in buildFont (false, #sfntVersion f, newTables, SOME (#metrics f)) end)

  fun encodeNameTable (recs : name_record list) : Word8Vector.vector =
    let
      fun cmpRec (a : name_record, b : name_record) =
        case Int.compare (#platformId a, #platformId b) of
          EQUAL =>
            (case Int.compare (#encodingId a, #encodingId b) of
               EQUAL =>
                 (case Int.compare (#languageId a, #languageId b) of
                    EQUAL => Int.compare (#nameId a, #nameId b)
                  | ord => ord)
             | ord => ord)
        | ord => ord
      val sorted = B.sortBy cmpRec recs
      val count = List.length sorted
      val storageOff = 6 + count * 12
      val () =
        if count > 65535 orelse storageOff > 65535 then
          B.fail (B.CorruptTable, NONE, "name table record count exceeds 16-bit format 0 limit")
        else ()
      val strPool = B.newBuf 128
      val encoded =
        List.map (fn r =>
          let
            val bytes =
              if #platformId r = 0 orelse #platformId r = 3 then B.encodeUtf16BE (#text r)
              else if #platformId r = 1 andalso #encodingId r = 0 then B.encodeMacRoman (#text r)
              else B.stringToBytes (#text r)
            val off = B.bufLen strPool
            val slen = Word8Vector.length bytes
            val () =
              if slen > 65535 orelse off > 65535 then
                B.fail (B.CorruptTable, NONE, "name table string pool exceeds 16-bit offset limit")
              else ()
            val () = B.putBytes (strPool, bytes)
          in
            (r, slen, off)
          end) sorted
      val strBytes = B.toVector strPool
      val b = B.newBuf (storageOff + Word8Vector.length strBytes)
    in
      B.putU16 (b, 0); (* format 0 *)
      B.putU16 (b, count);
      B.putU16 (b, storageOff);
      List.app (fn (r, slen, soff) => (
        B.putU16 (b, #platformId r);
        B.putU16 (b, #encodingId r);
        B.putU16 (b, #languageId r);
        B.putU16 (b, #nameId r);
        B.putU16 (b, slen);
        B.putU16 (b, soff)
      )) encoded;
      B.putBytes (b, strBytes);
      B.toVector b
    end

  fun withNames (f : font, recs : name_record list) : font =
    wrapBin (fn () => withRawTable (f, "name", encodeNameTable recs))

  fun withCmapEntries (f : font, entries : (int * int) list) : font =
    wrapBin (fn () => withRawTable (f, "cmap", OtCmap.encode entries))
end
