(* Internal OpenType CFF 1.0 and CFF2 parser, Type 2 charstring interpreter
   (Adobe Tech Note #5177), and single-font CFF 1.0 compiler. *)
structure OtCff =
struct
  structure B = OtBin
  structure G = Geom2d

  fun mapErrCode c =
    case c of
      B.InvalidHeader => OpenType.InvalidHeader
    | B.InvalidTableDirectory => OpenType.InvalidTableDirectory
    | B.InvalidChecksum => OpenType.InvalidChecksum
    | B.MissingRequiredTable => OpenType.MissingRequiredTable
    | B.CorruptTable => OpenType.CorruptTable
    | B.UnsupportedFormat => OpenType.UnsupportedFormat
    | B.RecursionLimitExceeded => OpenType.RecursionLimitExceeded
    | B.TruncatedData => OpenType.TruncatedData

  fun fail (code, off, msg) =
    raise OpenType.OpenTypeError {code = code, offset = off, message = msg}

  fun wrapBin (f : unit -> 'a) : 'a =
    f ()
    handle B.BinError {code, offset, message} =>
      fail (mapErrCode code, offset, message)

  (* ---- 391 CFF Standard Strings (SIDs 0..390) ---- *)

  val cffStandardStrings : string vector = Vector.fromList [
    ".notdef", "space", "exclam", "quotedbl", "numbersign", "dollar", "percent", "ampersand",
    "quoteright", "parenleft", "parenright", "asterisk", "plus", "comma", "hyphen", "period",
    "slash", "zero", "one", "two", "three", "four", "five", "six",
    "seven", "eight", "nine", "colon", "semicolon", "less", "equal", "greater",
    "question", "at", "A", "B", "C", "D", "E", "F",
    "G", "H", "I", "J", "K", "L", "M", "N",
    "O", "P", "Q", "R", "S", "T", "U", "V",
    "W", "X", "Y", "Z", "bracketleft", "backslash", "bracketright", "asciicircum",
    "underscore", "quoteleft", "a", "b", "c", "d", "e", "f",
    "g", "h", "i", "j", "k", "l", "m", "n",
    "o", "p", "q", "r", "s", "t", "u", "v",
    "w", "x", "y", "z", "braceleft", "bar", "braceright", "asciitilde",
    "exclamdown", "cent", "sterling", "fraction", "yen", "florin", "section", "currency",
    "quotesingle", "quotedblleft", "guillemotleft", "guilsinglleft", "guilsinglright", "fi", "fl", "endash",
    "dagger", "daggerdbl", "periodcentered", "paragraph", "bullet", "quotesinglbase", "quotedblbase", "quotedblright",
    "guillemotright", "ellipsis", "perthousand", "questiondown", "grave", "acute", "circumflex", "tilde",
    "macron", "breve", "dotaccent", "dieresis", "ring", "cedilla", "hungarumlaut", "ogonek",
    "caron", "emdash", "AE", "ordfeminine", "Lslash", "Oslash", "OE", "ordmasculine",
    "ae", "dotlessi", "lslash", "oslash", "oe", "germandbls", "onesuperior", "logicalnot",
    "mu", "trademark", "Eth", "onehalf", "plusminus", "Thorn", "onequarter", "divide",
    "brokenbar", "degree", "thorn", "threequarters", "twosuperior", "registered", "minus", "eth",
    "multiply", "threesuperior", "copyright", "Aacute", "Acircumflex", "Adieresis", "Agrave", "Aring",
    "Atilde", "Ccedilla", "Eacute", "Ecircumflex", "Edieresis", "Egrave", "Iacute", "Icircumflex",
    "Idieresis", "Igrave", "Ntilde", "Oacute", "Ocircumflex", "Odieresis", "Ograve", "Otilde",
    "Scaron", "Uacute", "Ucircumflex", "Udieresis", "Ugrave", "Yacute", "Ydieresis", "Zcaron",
    "aacute", "acircumflex", "adieresis", "agrave", "aring", "atilde", "ccedilla", "eacute",
    "ecircumflex", "edieresis", "egrave", "iacute", "icircumflex", "idieresis", "igrave", "ntilde",
    "oacute", "ocircumflex", "odieresis", "ograve", "otilde", "scaron", "uacute", "ucircumflex",
    "udieresis", "ugrave", "yacute", "ydieresis", "zcaron", "exclamsmall", "Hungarumlautsmall", "dollaroldstyle",
    "dollarsuperior", "ampersandsmall", "Acutesmall", "parenleftsuperior", "parenrightsuperior", "twodotenleader", "onedotenleader", "zerooldstyle",
    "oneoldstyle", "twooldstyle", "threeoldstyle", "fouroldstyle", "fiveoldstyle", "sixoldstyle", "sevenoldstyle", "eightoldstyle",
    "nineoldstyle", "commasuperior", "threequartersemdash", "periodsuperior", "questionsmall", "asuperior", "bsuperior", "centsuperior",
    "dsuperior", "esuperior", "isuperior", "lsuperior", "msuperior", "nsuperior", "osuperior", "rsuperior",
    "ssuperior", "tsuperior", "ff", "ffi", "ffl", "parenleftinferior", "parenrightinferior", "Circumflexsmall",
    "hyphensuperior", "Gravesmall", "Asmall", "Bsmall", "Csmall", "Dsmall", "Esmall", "Fsmall",
    "Gsmall", "Hsmall", "Ismall", "Jsmall", "Ksmall", "Lsmall", "Msmall", "Nsmall",
    "Osmall", "Psmall", "Qsmall", "Rsmall", "Ssmall", "Tsmall", "Usmall", "Vsmall",
    "Wsmall", "Xsmall", "Ysmall", "Zsmall", "colonmonetary", "onefitted", "rupiah", "Tildesmall",
    "exclamdownsmall", "centoldstyle", "Lslashsmall", "Scaronsmall", "Zcaronsmall", "Dieresissmall", "Brevesmall", "Caronsmall",
    "Dotaccentsmall", "Macronsmall", "figuredash", "hypheninferior", "Ogoneksmall", "Ringsmall", "Cedillasmall", "questiondownsmall",
    "oneeighth", "threeeighths", "fiveeighths", "seveneighths", "onethird", "twothirds", "zerosuperior", "foursuperior",
    "fivesuperior", "sixsuperior", "sevensuperior", "eightsuperior", "ninesuperior", "zeroinferior", "oneinferior", "twoinferior",
    "threeinferior", "fourinferior", "fiveinferior", "sixinferior", "seveninferior", "eightinferior", "nineinferior", "centinferior",
    "dollarinferior", "periodinferior", "commainferior", "Agravesmall", "Aacutesmall", "Acircumflexsmall", "Atildesmall", "Adieresissmall",
    "Aringsmall", "AEsmall", "Ccedillasmall", "Egravesmall", "Eacutesmall", "Ecircumflexsmall", "Edieresissmall", "Igravesmall",
    "Iacutesmall", "Icircumflexsmall", "Idieresissmall", "Ethsmall", "Ntildesmall", "Ogravesmall", "Oacutesmall", "Ocircumflexsmall",
    "Otildesmall", "Odieresissmall", "OEsmall", "Oslashsmall", "Ugravesmall", "Uacutesmall", "Ucircumflexsmall", "Udieresissmall",
    "Yacutesmall", "Thornsmall", "Ydieresissmall", "001.000", "001.001", "001.002", "001.003", "Black",
    "Bold", "Book", "Light", "Medium", "Regular", "Roman", "Semibold"
  ]

  (* Adobe Standard Encoding for legacy Type 2 endchar 4-arg seac *)
  val stdEncoding : string vector = Vector.fromList [
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    "space", "exclam", "quotedbl", "numbersign", "dollar", "percent", "ampersand", "quoteright",
    "parenleft", "parenright", "asterisk", "plus", "comma", "hyphen", "period", "slash",
    "zero", "one", "two", "three", "four", "five", "six", "seven",
    "eight", "nine", "colon", "semicolon", "less", "equal", "greater", "question",
    "at", "A", "B", "C", "D", "E", "F", "G",
    "H", "I", "J", "K", "L", "M", "N", "O",
    "P", "Q", "R", "S", "T", "U", "V", "W",
    "X", "Y", "Z", "bracketleft", "backslash", "bracketright", "asciicircum", "underscore",
    "quoteleft", "a", "b", "c", "d", "e", "f", "g",
    "h", "i", "j", "k", "l", "m", "n", "o",
    "p", "q", "r", "s", "t", "u", "v", "w",
    "x", "y", "z", "braceleft", "bar", "braceright", "asciitilde", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", "exclamdown", "cent", "sterling", "fraction", "yen", "florin", "section",
    "currency", "quotesingle", "quotedblleft", "guillemotleft", "guilsinglleft", "guilsinglright", "fi", "fl",
    ".notdef", "endash", "dagger", "daggerdbl", "periodcentered", ".notdef", "paragraph", "bullet",
    "quotesinglbase", "quotedblbase", "quotedblright", "guillemotright", "ellipsis", "perthousand", ".notdef", "questiondown",
    ".notdef", "grave", "acute", "circumflex", "tilde", "macron", "breve", "dotaccent",
    "dieresis", ".notdef", "ring", "cedilla", ".notdef", "hungarumlaut", "ogonek", "caron",
    "emdash", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", "AE", ".notdef", "ordfeminine", ".notdef", ".notdef", ".notdef", ".notdef",
    "Lslash", "Oslash", "OE", "ordmasculine", ".notdef", ".notdef", ".notdef", ".notdef",
    ".notdef", "ae", ".notdef", ".notdef", ".notdef", "dotlessi", ".notdef", ".notdef",
    "lslash", "oslash", "oe", "germandbls", ".notdef", ".notdef", ".notdef", ".notdef"
  ]

  (* ---- Zero-copy CFF INDEX parser ---- *)

  fun readOffset (v : Word8Vector.vector, pos : int, offSize : int) : int =
    case offSize of
      1 => B.u8 (v, pos)
    | 2 => B.u16 (v, pos)
    | 3 => B.u24 (v, pos)
    | 4 => B.u32 (v, pos)
    | _ => fail (OpenType.CorruptTable, SOME pos, "invalid CFF offSize: " ^ Int.toString offSize)

  fun parseIndexRanges (v : Word8Vector.vector, off : int, isCff2 : bool) : (int * int) vector * int =
    let
      val vLen = Word8Vector.length v
      val (count, hdrAfterCount) =
        if isCff2 then (B.u32 (v, off), off + 4)
        else (B.u16 (v, off), off + 2)
    in
      if count = 0 then (Vector.fromList [], hdrAfterCount)
      else
        let
          val offSize = B.u8 (v, hdrAfterCount)
          val () = if offSize < 1 orelse offSize > 4 then
                     fail (OpenType.CorruptTable, SOME hdrAfterCount, "invalid CFF INDEX offSize")
                   else ()
          val offsStart = hdrAfterCount + 1
          val avail = vLen - offsStart
          val () =
            if avail < offSize orelse count > (avail div offSize) - 1 then
              fail (OpenType.TruncatedData, SOME offsStart, "truncated CFF INDEX offset array")
            else ()
          val dataBase = offsStart + (count + 1) * offSize - 1
          val offs = Vector.tabulate (count + 1, fn i => readOffset (v, offsStart + i * offSize, offSize))
          val items = Vector.tabulate (count, fn i =>
            let
              val s = Vector.sub (offs, i)
              val e = Vector.sub (offs, i + 1)
            in
              if e < s orelse s < 1 orelse s > vLen - dataBase orelse (e - s) > vLen - (dataBase + s) then
                fail (OpenType.CorruptTable, SOME offsStart, "invalid CFF INDEX offsets")
              else
                (dataBase + s, e - s)
            end)
          val lastOff = Vector.sub (offs, count)
          val nextOff =
            if lastOff < 1 orelse lastOff > vLen - dataBase then
              fail (OpenType.TruncatedData, SOME offsStart, "CFF INDEX extends past end of table")
            else dataBase + lastOff
        in
          (items, nextOff)
        end
    end

  (* ---- CFF DICT parser ---- *)

  datatype dict_val = DInt of int | DReal of real

  fun dictInt (DInt i) = i
    | dictInt (DReal r) =
        if not (Real.isFinite r) orelse r < ~1073741824.0 orelse r > 1073741823.0 then
          fail (OpenType.CorruptTable, NONE, "CFF DICT numeric operand out of integer range")
        else
          Real.round r

  fun dictReal (DInt i) = Real.fromInt i
    | dictReal (DReal r) = r

  fun parseDictReal (v : Word8Vector.vector, pos : int, endPos : int) : real * int =
    let
      fun nibStr n =
        if n <= 9 then Int.toString n
        else case n of
          10 => "."
        | 11 => "E"
        | 12 => "E~"
        | 14 => "~"
        | _ => ""
      fun loop (p, acc) =
        if p >= endPos then (String.concat (List.rev acc), p)
        else
          let
            val byte = B.u8 (v, p)
            val hi = byte div 16
            val lo = byte mod 16
          in
            if hi = 15 then (String.concat (List.rev acc), p + 1)
            else if lo = 15 then (String.concat (List.rev (nibStr hi :: acc)), p + 1)
            else loop (p + 1, nibStr lo :: nibStr hi :: acc)
          end
      val (s, nextP) = loop (pos, [])
      val r = case Real.fromString s of SOME x => x | NONE => 0.0
    in
      (r, nextP)
    end

  fun parseDictRange (v : Word8Vector.vector, startPos : int, len : int)
      : ((int * int) * dict_val list) list =
    let
      val () = B.checkRange (v, startPos, len)
      val endPos = startPos + len
      fun loop (pos, stack, acc) =
        if pos >= endPos then List.rev acc
        else
          let val b0 = B.u8 (v, pos)
          in
            if b0 >= 32 andalso b0 <= 246 then
              loop (pos + 1, DInt (b0 - 139) :: stack, acc)
            else if b0 >= 247 andalso b0 <= 250 then
              if pos + 2 > endPos then fail (OpenType.TruncatedData, SOME pos, "truncated CFF DICT operand")
              else
                let val b1 = B.u8 (v, pos + 1)
                in loop (pos + 2, DInt ((b0 - 247) * 256 + b1 + 108) :: stack, acc) end
            else if b0 >= 251 andalso b0 <= 254 then
              if pos + 2 > endPos then fail (OpenType.TruncatedData, SOME pos, "truncated CFF DICT operand")
              else
                let val b1 = B.u8 (v, pos + 1)
                in loop (pos + 2, DInt (~(b0 - 251) * 256 - b1 - 108) :: stack, acc) end
            else if b0 = 28 then
              if pos + 3 > endPos then fail (OpenType.TruncatedData, SOME pos, "truncated CFF DICT i16")
              else loop (pos + 3, DInt (B.i16 (v, pos + 1)) :: stack, acc)
            else if b0 = 29 then
              if pos + 5 > endPos then fail (OpenType.TruncatedData, SOME pos, "truncated CFF DICT i32")
              else
                let
                  val hi = B.i16 (v, pos + 1)
                  val lo = B.u16 (v, pos + 3)
                  val dv =
                    if hi >= ~16384 andalso hi <= 16383 then DInt (hi * 65536 + lo)
                    else DReal (Real.fromInt hi * 65536.0 + Real.fromInt lo)
                in
                  loop (pos + 5, dv :: stack, acc)
                end
            else if b0 = 30 then
              let val (r, np) = parseDictReal (v, pos + 1, endPos)
              in loop (np, DReal r :: stack, acc) end
            else if b0 = 12 then
              if pos + 2 > endPos then fail (OpenType.TruncatedData, SOME pos, "truncated CFF DICT escape op")
              else
                let val b1 = B.u8 (v, pos + 1)
                in loop (pos + 2, [], ((12, b1), List.rev stack) :: acc) end
            else if b0 <= 25 then
              loop (pos + 1, [], ((0, b0), List.rev stack) :: acc)
            else
              fail (OpenType.CorruptTable, SOME pos, "unexpected byte in CFF DICT: " ^ Int.toString b0)
          end
    in
      loop (startPos, [], [])
    end

  fun dictFind (entries : ((int * int) * dict_val list) list, opKey : int * int) : dict_val list option =
    case entries of
      [] => NONE
    | (k, vs) :: rest => if k = opKey then SOME vs else dictFind (rest, opKey)

  (* ---- Parsed CFF structure (zero-copy INDEX ranges) ---- *)

  type private_info = {
    defaultWidthX : real,
    nominalWidthX : real,
    localSubrs : (int * int) vector,
    defaultVsIndex : int
  }

  datatype fd_select =
      FdSingle of int
    | FdFmt0 of int vector
    | FdRanges of (int * int * int) vector (* first, endExcl, fd *)

  type cff_font = {
    bytes : Word8Vector.vector,
    isCff2 : bool,
    isCid : bool,
    globalSubrs : (int * int) vector,
    charStrings : (int * int) vector,
    stringRanges : (int * int) vector,
    charset : int vector, (* SID/CID for GID 0..n-1; GID 0 = 0 *)
    privates : private_info vector,
    fdSelect : fd_select,
    vstoreRegions : int vector (* region count per outer vsindex for CFF2 *)
  }

  fun parsePrivate (cff : Word8Vector.vector, privOff : int, privSize : int, isCff2 : bool) : private_info =
    if privSize <= 0 orelse privOff <= 0 then
      {defaultWidthX = 0.0, nominalWidthX = 0.0, localSubrs = Vector.fromList [], defaultVsIndex = 0}
    else
      let
        val entries = parseDictRange (cff, privOff, privSize)
        val defW = case dictFind (entries, (0, 20)) of SOME (x :: _) => dictReal x | _ => 0.0
        val nomW = case dictFind (entries, (0, 21)) of SOME (x :: _) => dictReal x | _ => 0.0
        val vsi = case dictFind (entries, (0, 22)) of SOME (x :: _) => dictInt x | _ => 0
        val subrs =
          case dictFind (entries, (0, 19)) of
            SOME (x :: _) =>
              let val rel = dictInt x
              in
                if rel > 0 andalso rel < Word8Vector.length cff - privOff then
                  #1 (parseIndexRanges (cff, privOff + rel, isCff2))
                else Vector.fromList []
              end
          | _ => Vector.fromList []
      in
        {defaultWidthX = defW, nominalWidthX = nomW, localSubrs = subrs, defaultVsIndex = vsi}
      end

  fun parseFdSelect (cff : Word8Vector.vector, off : int, nGlyphs : int) : fd_select =
    let
      val fmt = B.u8 (cff, off)
      val cffLen = Word8Vector.length cff
    in
      if fmt = 0 then
        (B.checkRange (cff, off + 1, nGlyphs);
         FdFmt0 (Vector.tabulate (nGlyphs, fn i => B.u8 (cff, off + 1 + i))))
      else if fmt = 3 then
        let
          val nRanges = B.u16 (cff, off + 1)
          val () = B.checkRange (cff, off + 3, nRanges * 3 + 2)
        in
          FdRanges (Vector.tabulate (nRanges, fn i =>
            let
              val p = off + 3 + i * 3
              val first = B.u16 (cff, p)
              val fd = B.u8 (cff, p + 2)
              val nextFirst = B.u16 (cff, p + 3)
            in
              (first, nextFirst, fd)
            end))
        end
      else if fmt = 4 then
        let
          val nRanges = B.u32 (cff, off + 1)
          val avail = cffLen - (off + 5)
          val () =
            if avail < 4 orelse nRanges > (avail - 4) div 6 then
              fail (OpenType.TruncatedData, SOME off, "truncated CFF FDSelect format 4")
            else ()
        in
          FdRanges (Vector.tabulate (nRanges, fn i =>
            let
              val p = off + 5 + i * 6
              val first = B.u32 (cff, p)
              val fd = B.u16 (cff, p + 4)
              val nextFirst = B.u32 (cff, p + 6)
            in
              (first, nextFirst, fd)
            end))
        end
      else
        fail (OpenType.UnsupportedFormat, SOME off, "unsupported CFF FDSelect format: " ^ Int.toString fmt)
    end

  fun lookupFd (sel : fd_select, gid : int) : int =
    case sel of
      FdSingle i => i
    | FdFmt0 v => if gid >= 0 andalso gid < Vector.length v then Vector.sub (v, gid) else 0
    | FdRanges ranges =>
        let
          val n = Vector.length ranges
          val i = BinarySearch.partitionPoint (fn m => #2 (Vector.sub (ranges, m)) <= gid) (0, n)
        in
          if i < n then
            let val (s, e, fd) = Vector.sub (ranges, i)
            in if gid >= s andalso gid < e then fd else 0 end
          else 0
        end

  fun parseCharset (cff : Word8Vector.vector, off : int, nGlyphs : int) : int vector =
    if nGlyphs <= 1 then Vector.fromList [0]
    else if off = 0 then
      (* Predefined ISOAdobe: SIDs 0..228 *)
      Vector.tabulate (nGlyphs, fn i => if i <= 228 then i else 0)
    else if off = 1 orelse off = 2 then
      (* Predefined Expert / ExpertSubset fallback *)
      Vector.tabulate (nGlyphs, fn i => if i = 0 then 0 else i)
    else
      let
        val fmt = B.u8 (cff, off)
        val arr = Array.array (nGlyphs, 0)
      in
        if fmt = 0 then
          let
            val () = B.checkRange (cff, off + 1, (nGlyphs - 1) * 2)
            fun fill i =
              if i >= nGlyphs then ()
              else (Array.update (arr, i, B.u16 (cff, off + 1 + (i - 1) * 2)); fill (i + 1))
          in
            fill 1; Array.vector arr
          end
        else if fmt = 1 orelse fmt = 2 then
          let
            val recSize = if fmt = 1 then 3 else 4
            fun fill (pos, gid) =
              if gid >= nGlyphs then ()
              else
                let
                  val first = B.u16 (cff, pos)
                  val nLeft = if fmt = 1 then B.u8 (cff, pos + 2) else B.u16 (cff, pos + 2)
                  fun fillRange k =
                    if k > nLeft orelse gid + k >= nGlyphs then ()
                    else (Array.update (arr, gid + k, first + k); fillRange (k + 1))
                in
                  fillRange 0;
                  fill (pos + recSize, gid + nLeft + 1)
                end
          in
            fill (off + 1, 1); Array.vector arr
          end
        else
          fail (OpenType.UnsupportedFormat, SOME off, "unsupported CFF charset format: " ^ Int.toString fmt)
      end

  fun parseVstoreRegions (cff : Word8Vector.vector, vstoreOff : int) : int vector =
    if vstoreOff <= 0 then Vector.fromList []
    else
      let
        (* CFF2 VariationStore starts with u16 length, then ItemVariationStore *)
        val cffLen = Word8Vector.length cff
        val ivsOff = vstoreOff + 2
        val () = B.checkRange (cff, ivsOff, 8)
        val dataCount = B.u16 (cff, ivsOff + 6)
        val () = B.checkRange (cff, ivsOff + 8, dataCount * 4)
      in
        Vector.tabulate (dataCount, fn i =>
          let val relOff = B.u32 (cff, ivsOff + 8 + i * 4)
          in
            if relOff = 0 then 0
            else if relOff > cffLen - ivsOff - 6 then
              fail (OpenType.TruncatedData, SOME ivsOff, "CFF2 VariationStore data offset out of bounds")
            else B.u16 (cff, ivsOff + relOff + 4) (* regionIndexCount *)
          end)
      end

  fun parseCff (cff : Word8Vector.vector, isCff2 : bool) : cff_font =
    wrapBin (fn () =>
      if isCff2 then
        let
          val () = B.checkRange (cff, 0, 5)
          val maj = B.u8 (cff, 0)
          val hdrSize = B.u8 (cff, 2)
          val topDictLen = B.u16 (cff, 3)
          val () = if maj <> 2 then fail (OpenType.InvalidHeader, SOME 0, "expected CFF2 major version 2") else ()
          val topDict = parseDictRange (cff, hdrSize, topDictLen)
          val (globalSubrs, _) = parseIndexRanges (cff, hdrSize + topDictLen, true)
          val csOff = case dictFind (topDict, (0, 17)) of
                        SOME (x :: _) => dictInt x
                      | _ => fail (OpenType.CorruptTable, NONE, "CFF2 missing CharStrings offset")
          val (charStrings, _) = parseIndexRanges (cff, csOff, true)
          val nGlyphs = Vector.length charStrings
          val vstoreRegions =
            case dictFind (topDict, (0, 24)) of
              SOME (x :: _) => parseVstoreRegions (cff, dictInt x)
            | _ => Vector.fromList []
          val (privates, fdSel) =
            case dictFind (topDict, (12, 36)) of
              SOME (x :: _) =>
                let
                  val (fdArr, _) = parseIndexRanges (cff, dictInt x, true)
                  val privs = Vector.map (fn (fdOff, fdLen) =>
                    let val fd = parseDictRange (cff, fdOff, fdLen)
                    in
                      case dictFind (fd, (0, 18)) of
                        SOME (sz :: off :: _) => parsePrivate (cff, dictInt off, dictInt sz, true)
                      | _ => parsePrivate (cff, 0, 0, true)
                    end) fdArr
                  val sel =
                    case dictFind (topDict, (12, 37)) of
                      SOME (y :: _) => parseFdSelect (cff, dictInt y, nGlyphs)
                    | _ => FdSingle 0
                in
                  (privs, sel)
                end
            | _ => (Vector.fromList [parsePrivate (cff, 0, 0, true)], FdSingle 0)
        in
          {
            bytes = cff,
            isCff2 = true,
            isCid = false,
            globalSubrs = globalSubrs,
            charStrings = charStrings,
            stringRanges = Vector.fromList [],
            charset = Vector.tabulate (nGlyphs, fn i => i),
            privates = privates,
            fdSelect = fdSel,
            vstoreRegions = vstoreRegions
          }
        end
      else
        let
          val () = B.checkRange (cff, 0, 4)
          val maj = B.u8 (cff, 0)
          val hdrSize = B.u8 (cff, 2)
          val () = if maj <> 1 then fail (OpenType.InvalidHeader, SOME 0, "expected CFF major version 1") else ()
          val (_, afterName) = parseIndexRanges (cff, hdrSize, false)
          val (topDictIdx, afterTop) = parseIndexRanges (cff, afterName, false)
          val () = if Vector.length topDictIdx = 0 then
                     fail (OpenType.CorruptTable, SOME afterName, "empty CFF Top DICT INDEX")
                   else ()
          val (strRanges, afterStr) = parseIndexRanges (cff, afterTop, false)
          val (globalSubrs, _) = parseIndexRanges (cff, afterStr, false)
          val (tdOff, tdLen) = Vector.sub (topDictIdx, 0)
          val topDict = parseDictRange (cff, tdOff, tdLen)
          val csOff = case dictFind (topDict, (0, 17)) of
                        SOME (x :: _) => dictInt x
                      | _ => fail (OpenType.CorruptTable, NONE, "CFF missing CharStrings offset")
          val (charStrings, _) = parseIndexRanges (cff, csOff, false)
          val nGlyphs = Vector.length charStrings
          val isCid = Option.isSome (dictFind (topDict, (12, 30)))
          val charsetOff = case dictFind (topDict, (0, 15)) of SOME (x :: _) => dictInt x | _ => 0
          val charset = parseCharset (cff, charsetOff, nGlyphs)
          val (privates, fdSel) =
            if isCid then
              case dictFind (topDict, (12, 36)) of
                SOME (x :: _) =>
                  let
                    val (fdArr, _) = parseIndexRanges (cff, dictInt x, false)
                    val privs = Vector.map (fn (fdOff, fdLen) =>
                      let val fd = parseDictRange (cff, fdOff, fdLen)
                      in
                        case dictFind (fd, (0, 18)) of
                          SOME (sz :: off :: _) => parsePrivate (cff, dictInt off, dictInt sz, false)
                        | _ => parsePrivate (cff, 0, 0, false)
                      end) fdArr
                    val sel =
                      case dictFind (topDict, (12, 37)) of
                        SOME (y :: _) => parseFdSelect (cff, dictInt y, nGlyphs)
                      | _ => FdSingle 0
                  in
                    (privs, sel)
                  end
              | _ => (Vector.fromList [parsePrivate (cff, 0, 0, false)], FdSingle 0)
            else
              let
                val priv =
                  case dictFind (topDict, (0, 18)) of
                    SOME (sz :: off :: _) => parsePrivate (cff, dictInt off, dictInt sz, false)
                  | _ => parsePrivate (cff, 0, 0, false)
              in
                (Vector.fromList [priv], FdSingle 0)
              end
        in
          {
            bytes = cff,
            isCff2 = false,
            isCid = isCid,
            globalSubrs = globalSubrs,
            charStrings = charStrings,
            stringRanges = strRanges,
            charset = charset,
            privates = privates,
            fdSelect = fdSel,
            vstoreRegions = Vector.fromList []
          }
        end)

  fun sidToString (font : cff_font, sid : int) : string option =
    if sid < 0 then NONE
    else if sid < Vector.length cffStandardStrings then SOME (Vector.sub (cffStandardStrings, sid))
    else
      let val idx = sid - 391
      in
        if idx < Vector.length (#stringRanges font) then
          let val (off, len) = Vector.sub (#stringRanges font, idx)
          in SOME (B.bytesToString (#bytes font, off, len)) end
        else NONE
      end

  fun glyphCount (font : cff_font) : int = Vector.length (#charStrings font)

  fun glyphName (font : cff_font, gid : int) : string option =
    if gid < 0 orelse gid >= glyphCount font then NONE
    else if gid = 0 then SOME ".notdef"
    else if #isCid font orelse #isCff2 font then SOME ("cid" ^ Int.toString (Vector.sub (#charset font, gid)))
    else sidToString (font, Vector.sub (#charset font, gid))

  fun findGidByName (font : cff_font, target : string) : int option =
    let
      val n = glyphCount font
      fun loop i =
        if i >= n then NONE
        else if glyphName (font, i) = SOME target then SOME i
        else loop (i + 1)
    in
      loop 0
    end

  (* ---- Type 2 Charstring Interpreter (Adobe Tech Note #5177) ---- *)

  val maxSubrDepth = 64
  val maxSeacDepth = 4
  val maxCharstringOps = 200000

  fun subrBias (n : int) : int =
    if n < 1240 then 107
    else if n < 33900 then 1131
    else 32768

  fun safeTrunc (r : real) : int =
    if not (Real.isFinite r) then
      fail (OpenType.CorruptTable, NONE, "non-finite numeric operand in Type 2 charstring")
    else if r < ~1073741824.0 orelse r > 1073741823.0 then
      fail (OpenType.CorruptTable, NONE, "integer operand out of range in Type 2 charstring")
    else
      Real.trunc r

  fun safeRound (r : real) : int =
    if not (Real.isFinite r) then
      fail (OpenType.CorruptTable, NONE, "non-finite numeric operand in Type 2 charstring")
    else if r < ~1073741824.0 orelse r > 1073741823.0 then
      fail (OpenType.CorruptTable, NONE, "integer operand out of range in Type 2 charstring")
    else
      Real.round r

  fun decodeGlyphRec (font : cff_font, gid : int, seacDepth : int) : G.segment list list =
    if seacDepth > maxSeacDepth then
      fail (OpenType.RecursionLimitExceeded, NONE,
            "CFF seac recursion exceeded limit of " ^ Int.toString maxSeacDepth)
    else
      let
        val csBytes = #bytes font
        val nGlyphs = Vector.length (#charStrings font)
        val () = if gid < 0 orelse gid >= nGlyphs then
                   fail (OpenType.CorruptTable, NONE, "CFF glyph ID out of range: " ^ Int.toString gid)
                 else ()
        val fdIdx = lookupFd (#fdSelect font, gid)
        val priv =
          if fdIdx >= 0 andalso fdIdx < Vector.length (#privates font) then
            Vector.sub (#privates font, fdIdx)
          else
            {defaultWidthX = 0.0, nominalWidthX = 0.0, localSubrs = Vector.fromList [], defaultVsIndex = 0}
        val globalSubrs = #globalSubrs font
        val localSubrs = #localSubrs priv
        val gBias = subrBias (Vector.length globalSubrs)
        val lBias = subrBias (Vector.length localSubrs)

        (* Interpreter mutable state *)
        val stack = Array.array (520, 0.0)
        val sp = ref 0
        val cx = ref 0.0
        val cy = ref 0.0
        val startPt : (real * real) option ref = ref NONE
        val curSegs : G.segment list ref = ref []
        val contours : G.segment list list ref = ref []
        val hasWidth = ref (#isCff2 font)
        val nStems = ref 0
        val curVsIndex = ref (#defaultVsIndex priv)
        val storage = Array.array (32, 0.0)
        val finished = ref false
        val opsExecuted = ref 0
        val seacPending : (real * real * int * int) option ref = ref NONE

        fun checkFinite (x : real) =
          if Real.isFinite x then ()
          else fail (OpenType.CorruptTable, NONE, "non-finite coordinate in Type 2 charstring")

        fun push (v : real) =
          if !sp >= 520 then
            fail (OpenType.CorruptTable, NONE, "Type 2 charstring stack overflow")
          else
            (Array.update (stack, !sp, v); sp := !sp + 1)

        fun pop () : real =
          if !sp <= 0 then 0.0
          else (sp := !sp - 1; Array.sub (stack, !sp))

        fun getArgs () : real list =
          let
            val n = !sp
            val res = List.tabulate (n, fn i => Array.sub (stack, i))
          in
            sp := 0;
            res
          end

        fun closePath () =
          case !startPt of
            NONE => ()
          | SOME (sx, sy) =>
              let
                val segs = !curSegs
                val segs2 =
                  if List.null segs then []
                  else if Real.abs (!cx - sx) > 1.0e~6 orelse Real.abs (!cy - sy) > 1.0e~6 then
                    G.SegLine (G.pt (!cx, !cy), G.pt (sx, sy)) :: segs
                  else segs
              in
                (case segs2 of [] => () | _ => contours := List.rev segs2 :: !contours);
                startPt := NONE;
                curSegs := []
              end

        fun moveTo (dx, dy) =
          let
            val nx = !cx + dx
            val ny = !cy + dy
            val () = (checkFinite nx; checkFinite ny)
          in
            closePath ();
            cx := nx;
            cy := ny;
            startPt := SOME (nx, ny)
          end

        fun lineTo (dx, dy) =
          let
            val p0 = G.pt (!cx, !cy)
            val nx = !cx + dx
            val ny = !cy + dy
            val () = (checkFinite nx; checkFinite ny)
            val () = (cx := nx; cy := ny)
            val p1 = G.pt (nx, ny)
          in
            if Real.abs dx > 1.0e~9 orelse Real.abs dy > 1.0e~9 then
              curSegs := G.SegLine (p0, p1) :: !curSegs
            else ()
          end

        fun curveTo (dx1, dy1, dx2, dy2, dx3, dy3) =
          let
            val x0 = !cx and y0 = !cy
            val x1 = x0 + dx1 and y1 = y0 + dy1
            val x2 = x1 + dx2 and y2 = y1 + dy2
            val x3 = x2 + dx3 and y3 = y2 + dy3
            val () = (checkFinite x1; checkFinite y1; checkFinite x2; checkFinite y2;
                      checkFinite x3; checkFinite y3)
          in
            cx := x3; cy := y3;
            curSegs := G.SegCubic (G.pt (x0, y0), G.pt (x1, y1), G.pt (x2, y2), G.pt (x3, y3)) :: !curSegs
          end

        fun consumeWidthIfOdd args =
          if !hasWidth then args
          else
            (hasWidth := true;
             if List.length args mod 2 = 1 then List.tl args else args)

        fun consumeWidthIfMore (args, expectedMin) =
          if !hasWidth then args
          else
            (hasWidth := true;
             if List.length args > expectedMin then List.tl args else args)

        fun doHvVh (args, startHoriz) =
          let
            fun lp (xs, horiz) =
              case xs of
                [a, b, c, d] =>
                  if horiz then curveTo (a, 0.0, b, c, 0.0, d)
                  else curveTo (0.0, a, b, c, d, 0.0)
              | [a, b, c, d, e] =>
                  if horiz then curveTo (a, 0.0, b, c, e, d)
                  else curveTo (0.0, a, b, c, d, e)
              | a :: b :: c :: d :: rest =>
                  (if horiz then curveTo (a, 0.0, b, c, 0.0, d)
                   else curveTo (0.0, a, b, c, d, 0.0);
                   lp (rest, not horiz))
              | _ => ()
          in
            lp (args, startHoriz)
          end

        fun exec ((csOff : int, csLen : int), depth : int) : unit =
          if depth > maxSubrDepth then
            fail (OpenType.RecursionLimitExceeded, NONE,
                  "CFF Type 2 charstring subroutine recursion exceeded limit of " ^ Int.toString maxSubrDepth)
          else
            let
              val csEnd = csOff + csLen
              fun loop pos =
                if !finished orelse pos >= csEnd then ()
                else if !opsExecuted >= maxCharstringOps then
                  fail (OpenType.RecursionLimitExceeded, SOME pos,
                        "CFF Type 2 charstring exceeded operation limit of " ^ Int.toString maxCharstringOps)
                else
                  let
                    val () = opsExecuted := !opsExecuted + 1
                    val b0 = B.u8 (csBytes, pos)
                  in
                    if b0 >= 32 andalso b0 <= 246 then
                      (push (Real.fromInt (b0 - 139)); loop (pos + 1))
                    else if b0 >= 247 andalso b0 <= 250 then
                      if pos + 2 > csEnd then fail (OpenType.TruncatedData, SOME pos, "truncated charstring operand")
                      else (push (Real.fromInt ((b0 - 247) * 256 + B.u8 (csBytes, pos + 1) + 108)); loop (pos + 2))
                    else if b0 >= 251 andalso b0 <= 254 then
                      if pos + 2 > csEnd then fail (OpenType.TruncatedData, SOME pos, "truncated charstring operand")
                      else (push (Real.fromInt (~(b0 - 251) * 256 - B.u8 (csBytes, pos + 1) - 108)); loop (pos + 2))
                    else if b0 = 28 then
                      if pos + 3 > csEnd then fail (OpenType.TruncatedData, SOME pos, "truncated charstring i16")
                      else (push (Real.fromInt (B.i16 (csBytes, pos + 1))); loop (pos + 3))
                    else if b0 = 255 then
                      if pos + 5 > csEnd then fail (OpenType.TruncatedData, SOME pos, "truncated charstring fixed")
                      else (push (B.fixed (csBytes, pos + 1)); loop (pos + 5))
                    else
                      case b0 of
                        1 => (* hstem *)
                          let val a = consumeWidthIfOdd (getArgs ())
                          in nStems := !nStems + (List.length a div 2); loop (pos + 1) end
                      | 3 => (* vstem *)
                          let val a = consumeWidthIfOdd (getArgs ())
                          in nStems := !nStems + (List.length a div 2); loop (pos + 1) end
                      | 18 => (* hstemhm *)
                          let val a = consumeWidthIfOdd (getArgs ())
                          in nStems := !nStems + (List.length a div 2); loop (pos + 1) end
                      | 23 => (* vstemhm *)
                          let val a = consumeWidthIfOdd (getArgs ())
                          in nStems := !nStems + (List.length a div 2); loop (pos + 1) end
                      | 19 => (* hintmask *)
                          let
                            val a = consumeWidthIfOdd (getArgs ())
                            val () = nStems := !nStems + (List.length a div 2)
                            val maskBytes = (!nStems + 7) div 8
                          in
                            if maskBytes > csEnd - (pos + 1) then
                              fail (OpenType.TruncatedData, SOME pos, "truncated CFF hintmask")
                            else
                              loop (pos + 1 + maskBytes)
                          end
                      | 20 => (* cntrmask *)
                          let
                            val a = consumeWidthIfOdd (getArgs ())
                            val () = nStems := !nStems + (List.length a div 2)
                            val maskBytes = (!nStems + 7) div 8
                          in
                            if maskBytes > csEnd - (pos + 1) then
                              fail (OpenType.TruncatedData, SOME pos, "truncated CFF cntrmask")
                            else
                              loop (pos + 1 + maskBytes)
                          end
                      | 21 => (* rmoveto *)
                          (case consumeWidthIfMore (getArgs (), 2) of
                             dx :: dy :: _ => moveTo (dx, dy)
                           | _ => ();
                           loop (pos + 1))
                      | 22 => (* hmoveto *)
                          (case consumeWidthIfMore (getArgs (), 1) of
                             dx :: _ => moveTo (dx, 0.0)
                           | _ => ();
                           loop (pos + 1))
                      | 4 => (* vmoveto *)
                          (case consumeWidthIfMore (getArgs (), 1) of
                             dy :: _ => moveTo (0.0, dy)
                           | _ => ();
                           loop (pos + 1))
                      | 5 => (* rlineto *)
                          let
                            fun lp (dx :: dy :: r) = (lineTo (dx, dy); lp r)
                              | lp _ = ()
                          in lp (getArgs ()); loop (pos + 1) end
                      | 6 => (* hlineto *)
                          let
                            fun lp ([], _) = ()
                              | lp (d :: r, horiz) =
                                  (if horiz then lineTo (d, 0.0) else lineTo (0.0, d);
                                   lp (r, not horiz))
                          in lp (getArgs (), true); loop (pos + 1) end
                      | 7 => (* vlineto *)
                          let
                            fun lp ([], _) = ()
                              | lp (d :: r, horiz) =
                                  (if horiz then lineTo (d, 0.0) else lineTo (0.0, d);
                                   lp (r, not horiz))
                          in lp (getArgs (), false); loop (pos + 1) end
                      | 8 => (* rrcurveto *)
                          let
                            fun lp (a :: b :: c :: d :: e :: f :: r) = (curveTo (a, b, c, d, e, f); lp r)
                              | lp _ = ()
                          in lp (getArgs ()); loop (pos + 1) end
                      | 27 => (* hhcurveto *)
                          let
                            val args = getArgs ()
                            val (initDy, rest0) =
                              if List.length args mod 4 = 1 then (List.hd args, List.tl args)
                              else (0.0, args)
                            fun lp (a :: b :: c :: d :: r, dy1) =
                                  (curveTo (a, dy1, b, c, d, 0.0); lp (r, 0.0))
                              | lp _ = ()
                          in lp (rest0, initDy); loop (pos + 1) end
                      | 26 => (* vvcurveto *)
                          let
                            val args = getArgs ()
                            val (initDx, rest0) =
                              if List.length args mod 4 = 1 then (List.hd args, List.tl args)
                              else (0.0, args)
                            fun lp (a :: b :: c :: d :: r, dx1) =
                                  (curveTo (dx1, a, b, c, 0.0, d); lp (r, 0.0))
                              | lp _ = ()
                          in lp (rest0, initDx); loop (pos + 1) end
                      | 31 => (* hvcurveto *)
                          (doHvVh (getArgs (), true); loop (pos + 1))
                      | 30 => (* vhcurveto *)
                          (doHvVh (getArgs (), false); loop (pos + 1))
                      | 24 => (* rcurveline *)
                          let
                            fun lp xs =
                              case xs of
                                [dx, dy] => lineTo (dx, dy)
                              | a :: b :: c :: d :: e :: f :: r => (curveTo (a, b, c, d, e, f); lp r)
                              | _ => ()
                          in lp (getArgs ()); loop (pos + 1) end
                      | 25 => (* rlinecurve *)
                          let
                            fun lp xs =
                              case xs of
                                [a, b, c, d, e, f] => curveTo (a, b, c, d, e, f)
                              | dx :: dy :: r => (lineTo (dx, dy); lp r)
                              | _ => ()
                          in lp (getArgs ()); loop (pos + 1) end
                      | 10 => (* callsubr *)
                          let
                            val idx = safeTrunc (pop ()) + lBias
                          in
                            if idx < 0 orelse idx >= Vector.length localSubrs then
                              fail (OpenType.CorruptTable, SOME pos, "CFF local subr index out of range")
                            else
                              (exec (Vector.sub (localSubrs, idx), depth + 1);
                               loop (pos + 1))
                          end
                      | 29 => (* callgsubr *)
                          let
                            val idx = safeTrunc (pop ()) + gBias
                          in
                            if idx < 0 orelse idx >= Vector.length globalSubrs then
                              fail (OpenType.CorruptTable, SOME pos, "CFF global subr index out of range")
                            else
                              (exec (Vector.sub (globalSubrs, idx), depth + 1);
                               loop (pos + 1))
                          end
                      | 11 => () (* return *)
                      | 14 => (* endchar *)
                          let
                            val raw = getArgs ()
                            val args =
                              if not (!hasWidth) andalso (List.length raw = 1 orelse List.length raw = 5) then
                                (hasWidth := true; List.tl raw)
                              else raw
                            val () =
                              case args of
                                [adx, ady, bchar, achar] =>
                                  (checkFinite adx; checkFinite ady;
                                   seacPending := SOME (adx, ady, safeRound bchar, safeRound achar))
                              | _ => ()
                          in
                            closePath ();
                            finished := true
                          end
                      | 15 => (* CFF2 vsindex *)
                          (curVsIndex := safeTrunc (pop ()); loop (pos + 1))
                      | 16 => (* CFF2 blend (default instance: drop N*K deltas, keep N bases) *)
                          let
                            val n = safeTrunc (pop ())
                            val k =
                              if !curVsIndex >= 0 andalso !curVsIndex < Vector.length (#vstoreRegions font) then
                                Vector.sub (#vstoreRegions font, !curVsIndex)
                              else 0
                            val () =
                              if n < 0 then
                                fail (OpenType.CorruptTable, SOME pos, "negative CFF2 blend operand count")
                              else if n = 0 orelse k <= 0 then ()
                              else if n > !sp div k then sp := 0
                              else sp := !sp - n * k
                          in
                            loop (pos + 1)
                          end
                      | 12 => (* 2-byte escape operator *)
                          if pos + 2 > csEnd then
                            fail (OpenType.TruncatedData, SOME pos, "truncated Type 2 escape operator")
                          else
                            let val b1 = B.u8 (csBytes, pos + 1)
                            in
                              (case b1 of
                                 34 => (* hflex *)
                                   (case getArgs () of
                                      dx1 :: dx2 :: dy2 :: dx3 :: dx4 :: dx5 :: dx6 :: _ =>
                                        (curveTo (dx1, 0.0, dx2, dy2, dx3, 0.0);
                                         curveTo (dx4, 0.0, dx5, ~dy2, dx6, 0.0))
                                    | _ => ())
                               | 35 => (* flex *)
                                   (case getArgs () of
                                      dx1 :: dy1 :: dx2 :: dy2 :: dx3 :: dy3 ::
                                      dx4 :: dy4 :: dx5 :: dy5 :: dx6 :: dy6 :: _ =>
                                        (curveTo (dx1, dy1, dx2, dy2, dx3, dy3);
                                         curveTo (dx4, dy4, dx5, dy5, dx6, dy6))
                                    | _ => ())
                               | 36 => (* hflex1 *)
                                   (case getArgs () of
                                      dx1 :: dy1 :: dx2 :: dy2 :: dx3 :: dx4 :: dx5 :: dy5 :: dx6 :: _ =>
                                        (curveTo (dx1, dy1, dx2, dy2, dx3, 0.0);
                                         curveTo (dx4, 0.0, dx5, dy5, dx6, ~(dy1 + dy2 + dy5)))
                                    | _ => ())
                               | 37 => (* flex1 *)
                                   (case getArgs () of
                                      dx1 :: dy1 :: dx2 :: dy2 :: dx3 :: dy3 ::
                                      dx4 :: dy4 :: dx5 :: dy5 :: d6 :: _ =>
                                        let
                                          val sx = dx1 + dx2 + dx3 + dx4 + dx5
                                          val sy = dy1 + dy2 + dy3 + dy4 + dy5
                                          val (dx6, dy6) =
                                            if Real.abs sx > Real.abs sy then (d6, ~sy) else (~sx, d6)
                                        in
                                          curveTo (dx1, dy1, dx2, dy2, dx3, dy3);
                                          curveTo (dx4, dy4, dx5, dy5, dx6, dy6)
                                        end
                                    | _ => ())
                               | 3 => (* and *)
                                   let val b = pop () and a = pop ()
                                   in push (if Real.!= (a, 0.0) andalso Real.!= (b, 0.0) then 1.0 else 0.0) end
                               | 4 => (* or *)
                                   let val b = pop () and a = pop ()
                                   in push (if Real.!= (a, 0.0) orelse Real.!= (b, 0.0) then 1.0 else 0.0) end
                               | 5 => (* not *)
                                   let val a = pop ()
                                   in push (if Real.== (a, 0.0) then 1.0 else 0.0) end
                               | 9 => push (Real.abs (pop ())) (* abs *)
                               | 10 => let val b = pop () and a = pop () in push (a + b) end (* add *)
                               | 11 => let val b = pop () and a = pop () in push (a - b) end (* sub *)
                               | 12 => let val b = pop () and a = pop () in push (if Real.== (b, 0.0) then 0.0 else a / b) end (* div *)
                               | 14 => push (~(pop ())) (* neg *)
                               | 15 => let val b = pop () and a = pop () in push (if Real.== (a, b) then 1.0 else 0.0) end (* eq *)
                               | 18 => ignore (pop ()) (* drop *)
                               | 20 => (* put *)
                                   let val i = safeTrunc (pop ()) and v = pop ()
                                   in if i >= 0 andalso i < 32 then Array.update (storage, i, v) else () end
                               | 21 => (* get *)
                                   let val i = safeTrunc (pop ())
                                   in push (if i >= 0 andalso i < 32 then Array.sub (storage, i) else 0.0) end
                               | 22 => (* ifelse *)
                                   let val v2 = pop () and v1 = pop () and s2 = pop () and s1 = pop ()
                                   in push (if v1 <= v2 then s1 else s2) end
                               | 23 => push 0.5 (* random *)
                               | 24 => let val b = pop () and a = pop () in push (a * b) end (* mul *)
                               | 26 => let val a = pop () in push (if a <= 0.0 then 0.0 else Math.sqrt a) end (* sqrt *)
                               | 27 => let val a = pop () in push a; push a end (* dup *)
                               | 28 => let val b = pop () and a = pop () in push b; push a end (* exch *)
                               | 29 => (* index *)
                                   let
                                     val i = safeTrunc (pop ())
                                     val idx = Int.max (0, Int.min (!sp - 1, !sp - 1 - i))
                                   in
                                     if !sp > 0 then push (Array.sub (stack, idx)) else push 0.0
                                   end
                               | 30 => (* roll *)
                                   let
                                     val j = safeTrunc (pop ())
                                     val n = safeTrunc (pop ())
                                   in
                                     if n > 1 andalso n <= !sp then
                                       let
                                         val base = !sp - n
                                         val tmp = Vector.tabulate (n, fn k => Array.sub (stack, base + k))
                                         val shift = ((j mod n) + n) mod n
                                         fun cp k =
                                           if k >= n then ()
                                           else (Array.update (stack, base + ((k + shift) mod n), Vector.sub (tmp, k));
                                                 cp (k + 1))
                                       in cp 0 end
                                     else ()
                                   end
                               | _ => ());
                              loop (pos + 2)
                            end
                      | _ => loop (pos + 1)
                  end
            in
              loop csOff
            end

        val () = exec (Vector.sub (#charStrings font, gid), 0)
        val () = closePath ()
        val ownContours = List.rev (!contours)
      in
        case !seacPending of
          NONE => ownContours
        | SOME (adx, ady, bCode, aCode) =>
            let
              fun decodeComp code =
                if code >= 0 andalso code < 256 then
                  case findGidByName (font, Vector.sub (stdEncoding, code)) of
                    SOME cGid => decodeGlyphRec (font, cGid, seacDepth + 1)
                  | NONE => []
                else []
              val bContours = decodeComp bCode
              val aContours =
                List.map (fn segs => List.map (fn s => G.transformSegment (G.translate (adx, ady), s)) segs)
                         (decodeComp aCode)
            in
              ownContours @ bContours @ aContours
            end
      end

  fun decodeGlyph (font : cff_font, gid : int) : G.segment list list =
    wrapBin (fn () => decodeGlyphRec (font, gid, 0))

  (* ---- Type 2 Charstring & CFF 1.0 Compiler (authoring & subsetting) ---- *)

  fun putDictInt (b : B.buf, n : int) : unit =
    if n >= ~107 andalso n <= 107 then
      B.putU8 (b, n + 139)
    else if n >= 108 andalso n <= 1131 then
      let val v = n - 108
      in B.putU8 (b, 247 + v div 256); B.putU8 (b, v mod 256) end
    else if n >= ~1131 andalso n <= ~108 then
      let val v = ~n - 108
      in B.putU8 (b, 251 + v div 256); B.putU8 (b, v mod 256) end
    else if n >= ~32768 andalso n <= 32767 then
      (B.putU8 (b, 28); B.putI16 (b, n))
    else
      (B.putU8 (b, 29); B.putU32 (b, n))

  fun putDictInt5 (b : B.buf, n : int) : unit =
    (B.putU8 (b, 29); B.putU32 (b, n))

  fun putDictReal (b : B.buf, r : real) : unit =
    let
      val s = Real.fmt (StringCvt.GEN (SOME 7)) r
      fun charToNib c =
        if c >= #"0" andalso c <= #"9" then [Char.ord c - Char.ord #"0"]
        else case c of
          #"." => [10]
        | #"~" => [14]
        | #"-" => [14]
        | #"e" => [11]
        | #"E" => [11]
        | _ => []
      fun toNibs [] = []
        | toNibs (#"E" :: #"~" :: rest) = 12 :: toNibs rest
        | toNibs (#"e" :: #"~" :: rest) = 12 :: toNibs rest
        | toNibs (#"E" :: #"-" :: rest) = 12 :: toNibs rest
        | toNibs (#"e" :: #"-" :: rest) = 12 :: toNibs rest
        | toNibs (#"E" :: #"+" :: rest) = 11 :: toNibs rest
        | toNibs (#"e" :: #"+" :: rest) = 11 :: toNibs rest
        | toNibs (c :: rest) = charToNib c @ toNibs rest
      val nibs = toNibs (String.explode s) @ [15]
      fun pack [] = ()
        | pack [hi] = B.putU8 (b, hi * 16 + 15)
        | pack (hi :: lo :: rest) = (B.putU8 (b, hi * 16 + lo); pack rest)
    in
      B.putU8 (b, 30);
      pack nibs
    end

  fun putCsNum (b : B.buf, r0 : real) : real =
    let
      val r =
        if not (Real.isFinite r0) then 0.0
        else if r0 < ~32768.0 then ~32768.0
        else if r0 > 32767.99998474121 then 32767.99998474121
        else r0
      val ri = Real.round r
      val fr = Real.fromInt ri
    in
      if Real.abs (r - fr) < 1.0e~4 andalso ri >= ~32768 andalso ri <= 32767 then
        (if ri >= ~107 andalso ri <= 107 then
           B.putU8 (b, ri + 139)
         else if ri >= 108 andalso ri <= 1131 then
           let val v = ri - 108
           in B.putU8 (b, 247 + v div 256); B.putU8 (b, v mod 256) end
         else if ri >= ~1131 andalso ri <= ~108 then
           let val v = ~ri - 108
           in B.putU8 (b, 251 + v div 256); B.putU8 (b, v mod 256) end
         else
           (B.putU8 (b, 28); B.putI16 (b, ri));
         fr)
      else
        let
          val fl = Real.floor r
          val frac = Real.round ((r - Real.fromInt fl) * 65536.0)
          val (hi0, lo) = if frac >= 65536 then (fl + 1, frac - 65536) else (fl, frac)
          val hi = if hi0 > 32767 then 32767 else if hi0 < ~32768 then ~32768 else hi0
        in
          B.putU8 (b, 255);
          B.putI16 (b, hi);
          B.putU16 (b, lo);
          Real.fromInt hi + Real.fromInt lo / 65536.0
        end
    end

  fun segStartPt seg =
    case seg of
      G.SegLine (p0, _) => p0
    | G.SegQuad (p0, _, _) => p0
    | G.SegCubic (p0, _, _, _) => p0
    | G.SegArc a => #from a

  fun encodeCharstring (advanceWidth : int, contours : G.segment list list) : Word8Vector.vector =
    let
      val b = B.newBuf 64
      val cx = ref 0.0
      val cy = ref 0.0
      val wroteWidth = ref false

      fun maybeWidth () =
        if !wroteWidth then ()
        else
          (wroteWidth := true;
           if advanceWidth <> 0 then ignore (putCsNum (b, Real.fromInt advanceWidth))
           else ())

      fun emitMove (p : G.point) =
        let
          val () = maybeWidth ()
          val dx = #x p - !cx
          val dy = #y p - !cy
          val edx = putCsNum (b, dx)
          val edy = putCsNum (b, dy)
        in
          B.putU8 (b, 21); (* rmoveto *)
          cx := !cx + edx;
          cy := !cy + edy
        end

      fun emitLine (p1 : G.point) =
        let
          val dx = #x p1 - !cx
          val dy = #y p1 - !cy
        in
          if Real.abs dx < 1.0e~6 andalso Real.abs dy < 1.0e~6 then ()
          else
            let
              val edx = putCsNum (b, dx)
              val edy = putCsNum (b, dy)
            in
              B.putU8 (b, 5); (* rlineto *)
              cx := !cx + edx;
              cy := !cy + edy
            end
        end

      fun emitCubic (p1 : G.point, p2 : G.point, p3 : G.point) =
        let
          val dx1 = putCsNum (b, #x p1 - !cx)
          val dy1 = putCsNum (b, #y p1 - !cy)
          val x1 = !cx + dx1 and y1 = !cy + dy1
          val dx2 = putCsNum (b, #x p2 - x1)
          val dy2 = putCsNum (b, #y p2 - y1)
          val x2 = x1 + dx2 and y2 = y1 + dy2
          val dx3 = putCsNum (b, #x p3 - x2)
          val dy3 = putCsNum (b, #y p3 - y2)
        in
          B.putU8 (b, 8); (* rrcurveto *)
          cx := x2 + dx3;
          cy := y2 + dy3
        end

      fun emitSeg seg =
        case seg of
          G.SegLine (_, p1) => emitLine p1
        | G.SegQuad (p0, p1, p2) =>
            let val (_, q1, q2, q3) = G.quadToCubic (p0, p1, p2)
            in emitCubic (q1, q2, q3) end
        | G.SegCubic (_, p1, p2, p3) => emitCubic (p1, p2, p3)
        | G.SegArc arc =>
            List.app (fn (_, c1, c2, c3) => emitCubic (c1, c2, c3)) (G.arcToCubics arc)

      fun emitContour [] = ()
        | emitContour (segs as (firstSeg :: _)) =
            (emitMove (segStartPt firstSeg);
             List.app emitSeg segs)

      val () = List.app emitContour contours
      val () = maybeWidth ()
      val () = B.putU8 (b, 14) (* endchar *)
    in
      B.toVector b
    end

  fun encodeIndex (items : Word8Vector.vector list) : Word8Vector.vector =
    let val count = List.length items
    in
      if count = 0 then Word8Vector.fromList [0w0, 0w0]
      else
        let
          val totalData = List.foldl (fn (v, acc) => acc + Word8Vector.length v) 0 items
          val maxOff = totalData + 1
          val offSize =
            if maxOff <= 0xFF then 1
            else if maxOff <= 0xFFFF then 2
            else if maxOff <= 0xFFFFFF then 3
            else 4
          val b = B.newBuf (3 + (count + 1) * offSize + totalData)
          fun putOff n =
            case offSize of
              1 => B.putU8 (b, n)
            | 2 => B.putU16 (b, n)
            | 3 => B.putU24 (b, n)
            | _ => B.putU32 (b, n)
          val () = (B.putU16 (b, count); B.putU8 (b, offSize))
          fun writeOffs ([], cur) = putOff cur
            | writeOffs (v :: r, cur) = (putOff cur; writeOffs (r, cur + Word8Vector.length v))
          val () = writeOffs (items, 1)
          val () = List.app (fn v => B.putBytes (b, v)) items
        in
          B.toVector b
        end
    end

  val stdSidMap : int StringMap.map =
    Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty cffStandardStrings

  fun findStdSid (name : string) : int option =
    StringMap.find (stdSidMap, name)

  fun sanitizePsName (s : string) : string =
    let
      val chars =
        List.filter (fn c =>
          let val k = Char.ord c
          in k >= 33 andalso k <= 126
             andalso c <> #"[" andalso c <> #"]" andalso c <> #"(" andalso c <> #")"
             andalso c <> #"{" andalso c <> #"}" andalso c <> #"<" andalso c <> #">"
             andalso c <> #"/" andalso c <> #"%" end) (String.explode s)
    in
      case chars of [] => "RuneFont" | _ => String.implode chars
    end

  type cff_glyph_in = {
    name : string,
    advanceWidth : int,
    contours : G.segment list list
  }

  fun encodeCff {psName : string, unitsPerEm : int,
                 fontBBox : int * int * int * int,
                 glyphs : cff_glyph_in list} : Word8Vector.vector =
    let
      val (xMin, yMin, xMax, yMax) = fontBBox
      val cleanName = sanitizePsName psName
      val nameIndex = encodeIndex [B.stringToBytes cleanName]

      (* Build custom String INDEX and SIDs for glyphs 1..n-1 in O(n log n) *)
      val customStrings : string list ref = ref []
      val customMap : int StringMap.map ref = ref StringMap.empty
      val customCount = ref 0
      fun internString (s : string) : int =
        case findStdSid s of
          SOME sid => sid
        | NONE =>
            (case StringMap.find (!customMap, s) of
               SOME sid => sid
             | NONE =>
                 let
                   val sid = 391 + !customCount
                   val () = customStrings := s :: !customStrings
                   val () = customMap := StringMap.insert (!customMap, s, sid)
                   val () = customCount := !customCount + 1
                 in
                   sid
                 end)

      val nonNotdef = case glyphs of [] => [] | _ :: rest => rest
      val sids = List.map (fn g => internString (#name g)) nonNotdef
      val strIndex = encodeIndex (List.map B.stringToBytes (List.rev (!customStrings)))
      val globalSubrsIndex = encodeIndex []

      (* Charset Format 0 (or predefined 0 if only .notdef) *)
      val charsetBytes =
        if List.null sids then Word8Vector.fromList []
        else
          let
            val cb = B.newBuf (1 + List.length sids * 2)
            val () = B.putU8 (cb, 0) (* Format 0 *)
            val () = List.app (fn sid => B.putU16 (cb, sid)) sids
          in
            B.toVector cb
          end

      (* CharStrings INDEX *)
      val csItems = List.map (fn g => encodeCharstring (#advanceWidth g, #contours g)) glyphs
      val csIndex = encodeIndex csItems

      (* Private DICT: defaultWidthX = 0, nominalWidthX = 0 *)
      val privBytes =
        let
          val pb = B.newBuf 8
        in
          putDictInt (pb, 0); B.putU8 (pb, 20);
          putDictInt (pb, 0); B.putU8 (pb, 21);
          B.toVector pb
        end
      val privSize = Word8Vector.length privBytes

      (* Build Top DICT with fixed 5-byte integer placeholders for offsets *)
      fun makeTopDict (csOff, charsetOff, privOff) =
        let
          val td = B.newBuf 64
          val () = (
            putDictInt (td, xMin);
            putDictInt (td, yMin);
            putDictInt (td, xMax);
            putDictInt (td, yMax);
            B.putU8 (td, 5) (* FontBBox *)
          )
          val () =
            if unitsPerEm <> 1000 then
              let val sc = 1.0 / Real.fromInt unitsPerEm
              in
                putDictReal (td, sc);
                putDictInt (td, 0);
                putDictInt (td, 0);
                putDictReal (td, sc);
                putDictInt (td, 0);
                putDictInt (td, 0);
                B.putU8 (td, 12); B.putU8 (td, 7) (* FontMatrix *)
              end
            else ()
          val () = (
            putDictInt5 (td, charsetOff); B.putU8 (td, 15);
            putDictInt5 (td, csOff);      B.putU8 (td, 17);
            putDictInt5 (td, privSize);
            putDictInt5 (td, privOff);    B.putU8 (td, 18)
          )
        in
          B.toVector td
        end

      val topDictIndexDummy = encodeIndex [makeTopDict (0, 0, 0)]
      val hdrLen = 4
      val baseAfterGlobals =
        hdrLen
        + Word8Vector.length nameIndex
        + Word8Vector.length topDictIndexDummy
        + Word8Vector.length strIndex
        + Word8Vector.length globalSubrsIndex
      val charsetOff = if List.null sids then 0 else baseAfterGlobals
      val csOff = baseAfterGlobals + Word8Vector.length charsetBytes
      val privOff = csOff + Word8Vector.length csIndex
      val topDictIndex = encodeIndex [makeTopDict (csOff, charsetOff, privOff)]
      val out = B.newBuf (privOff + privSize)
    in
      B.putU8 (out, 1); (* major = 1 *)
      B.putU8 (out, 0); (* minor = 0 *)
      B.putU8 (out, 4); (* hdrSize = 4 *)
      B.putU8 (out, 4); (* offSize = 4 *)
      B.putBytes (out, nameIndex);
      B.putBytes (out, topDictIndex);
      B.putBytes (out, strIndex);
      B.putBytes (out, globalSubrsIndex);
      B.putBytes (out, charsetBytes);
      B.putBytes (out, csIndex);
      B.putBytes (out, privBytes);
      B.toVector out
    end
end
