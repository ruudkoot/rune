(* dBase III/IV/V (`.dbf`) tabular reader, writer, and O(1)-memory row streamer
   with `.cpg` and LDID character encoding support via `lib/encoding`.

   Implements: DBF *)
structure Dbf :> DBF =
struct
  structure E = GisError
  structure L = GisLimits

  datatype field_type =
      CharField
    | NumericField
    | FloatField
    | LogicalField
    | DateField
    | MemoField

  type field_desc = {
    name : string,
    fieldType : field_type,
    length : int,
    decimals : int
  }

  datatype value =
      DbfNull
    | DbfString of string
    | DbfInt of IntInf.int
    | DbfFloat of real
    | DbfBool of bool
    | DbfDate of {year : int, month : int, day : int}
    | DbfMemo of string

  type header = {
    version : int,
    lastUpdate : {year : int, month : int, day : int},
    recordCount : int,
    headerBytes : int,
    recordBytes : int,
    ldid : Word8.word,
    encoding : Encoding.scheme,
    fields : field_desc vector
  }

  type row = {
    deleted : bool,
    values : value vector
  }

  type table = {
    header : header,
    rows : row vector
  }

  type read_options = {
    limits : L.limits,
    cpg : string option,
    defaultEncoding : Encoding.scheme,
    includeDeleted : bool,
    memo : ByteSource.source option
  }

  type write_options = {
    encoding : Encoding.scheme,
    version : int,
    lastUpdate : {year : int, month : int, day : int} option,
    memoSink : ByteSink.sink option
  }

  val defaultReadOptions : read_options = {
    limits = L.defaults,
    cpg = NONE,
    defaultEncoding = Encoding.Windows1252,
    includeDeleted = false,
    memo = NONE
  }

  val defaultWriteOptions : write_options = {
    encoding = Encoding.Utf8,
    version = 0x03,
    lastUpdate = NONE,
    memoSink = NONE
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  (* ---- Codepage / LDID mapping ---- *)

  fun normCp s =
    let
      fun keep c =
        if Ascii.isAlphaNum c then SOME (Ascii.toLowerChar c)
        else NONE
    in
      String.implode (List.mapPartial keep (String.explode s))
    end

  fun parseCodepage (raw : string) : Encoding.scheme option =
    let
      val trimmed = Ascii.trim raw
    in
      if String.size trimmed = 0 then NONE
      else
        case normCp trimmed of
          "utf8" => SOME Encoding.Utf8
        | "65001" => SOME Encoding.Utf8
        | "cp65001" => SOME Encoding.Utf8
        | "ansi" => SOME Encoding.Windows1252
        | "1252" => SOME Encoding.Windows1252
        | "cp1252" => SOME Encoding.Windows1252
        | "windows1252" => SOME Encoding.Windows1252
        | "1250" => SOME Encoding.Windows1250
        | "cp1250" => SOME Encoding.Windows1250
        | "1251" => SOME Encoding.Windows1251
        | "cp1251" => SOME Encoding.Windows1251
        | "1253" => SOME Encoding.Windows1253
        | "cp1253" => SOME Encoding.Windows1253
        | "1254" => SOME Encoding.Windows1254
        | "cp1254" => SOME Encoding.Windows1254
        | "1255" => SOME Encoding.Windows1255
        | "cp1255" => SOME Encoding.Windows1255
        | "1256" => SOME Encoding.Windows1256
        | "cp1256" => SOME Encoding.Windows1256
        | "1257" => SOME Encoding.Windows1257
        | "cp1257" => SOME Encoding.Windows1257
        | "1258" => SOME Encoding.Windows1258
        | "cp1258" => SOME Encoding.Windows1258
        | "latin1" => SOME Encoding.Iso8859_1
        | "iso88591" => SOME Encoding.Iso8859_1
        | "88591" => SOME Encoding.Iso8859_1
        | "28591" => SOME Encoding.Iso8859_1
        | "iso88592" => SOME Encoding.Iso8859_2
        | "88592" => SOME Encoding.Iso8859_2
        | "iso88593" => SOME Encoding.Iso8859_3
        | "iso88594" => SOME Encoding.Iso8859_4
        | "iso88595" => SOME Encoding.Iso8859_5
        | "iso88596" => SOME Encoding.Iso8859_6
        | "iso88597" => SOME Encoding.Iso8859_7
        | "iso88598" => SOME Encoding.Iso8859_8
        | "iso885910" => SOME Encoding.Iso8859_10
        | "iso885913" => SOME Encoding.Iso8859_13
        | "iso885914" => SOME Encoding.Iso8859_14
        | "iso885915" => SOME Encoding.Iso8859_15
        | "885915" => SOME Encoding.Iso8859_15
        | "iso885916" => SOME Encoding.Iso8859_16
        | "sjis" => SOME Encoding.ShiftJis
        | "shiftjis" => SOME Encoding.ShiftJis
        | "cp932" => SOME Encoding.ShiftJis
        | "932" => SOME Encoding.ShiftJis
        | "gbk" => SOME Encoding.Gbk
        | "cp936" => SOME Encoding.Gbk
        | "936" => SOME Encoding.Gbk
        | "gb2312" => SOME Encoding.Gbk
        | "gb18030" => SOME Encoding.Gb18030
        | "big5" => SOME Encoding.Big5
        | "950" => SOME Encoding.Big5
        | "cp437" => SOME Encoding.Cp437
        | "437" => SOME Encoding.Cp437
        | "oem" => SOME Encoding.Cp437
        | "ibm866" => SOME Encoding.Ibm866
        | "cp866" => SOME Encoding.Ibm866
        | "866" => SOME Encoding.Ibm866
        | "koi8r" => SOME Encoding.Koi8R
        | "koi8u" => SOME Encoding.Koi8U
        | "macroman" => SOME Encoding.MacRoman
        | "ascii" => SOME Encoding.Ascii
        | _ =>
            (case Encoding.fromName trimmed of
               SOME s => SOME s
             | NONE => Encoding.fromWhatwgLabel trimmed)
    end

  fun codepageName enc = Encoding.name enc

  fun schemeFromLdid (w : Word8.word) : Encoding.scheme option =
    case Word8.toInt w of
      0x01 => SOME Encoding.Cp437
    | 0x03 => SOME Encoding.Windows1252
    | 0x04 => SOME Encoding.MacRoman
    | 0x13 => SOME Encoding.ShiftJis
    | 0x1D => SOME Encoding.Ibm866
    | 0x26 => SOME Encoding.Ibm866
    | 0x4D => SOME Encoding.Gbk
    | 0x4E => SOME Encoding.Gbk
    | 0x57 => SOME Encoding.Windows1252
    | 0x58 => SOME Encoding.Windows1252
    | 0x59 => SOME Encoding.Windows1252
    | 0x65 => SOME Encoding.Ibm866
    | 0x66 => SOME Encoding.Ibm866
    | 0xC8 => SOME Encoding.Windows1250
    | 0xC9 => SOME Encoding.Windows1251
    | 0xCA => SOME Encoding.Windows1254
    | 0xCB => SOME Encoding.Windows1253
    | 0xCC => SOME Encoding.Windows1257
    | _ => NONE

  fun schemeToLdid (enc : Encoding.scheme) : Word8.word =
    case enc of
      Encoding.Cp437 => 0wx01
    | Encoding.Windows1252 => 0wx03
    | Encoding.MacRoman => 0wx04
    | Encoding.ShiftJis => 0wx13
    | Encoding.Ibm866 => 0wx26
    | Encoding.Gbk => 0wx4D
    | Encoding.Windows1250 => 0wxC8
    | Encoding.Windows1251 => 0wxC9
    | Encoding.Windows1254 => 0wxCA
    | Encoding.Windows1253 => 0wxCB
    | Encoding.Windows1257 => 0wxCC
    | _ => 0wx00

  (* ---- Field validation and helpers ---- *)

  fun makeField (name, fieldType, length, decimals) : field_desc =
    let
      val _ =
        if String.size name = 0 orelse String.size name > 11 then
          failFmtDet ("DBF field name must be 1..11 bytes", name)
        else ()
      val (len', dec') =
        case fieldType of
          CharField =>
            if length < 1 orelse length > 254 then
              failFmtDet ("DBF CharField length must be in 1..254", Int.toString length)
            else (length, 0)
        | NumericField =>
            if length < 1 orelse length > 254 orelse decimals < 0 orelse decimals >= length then
              failFmt ("DBF NumericField length/decimals invalid")
            else (length, decimals)
        | FloatField =>
            if length < 1 orelse length > 254 orelse decimals < 0 orelse decimals >= length then
              failFmt ("DBF FloatField length/decimals invalid")
            else (length, decimals)
        | LogicalField => (1, 0)
        | DateField => (8, 0)
        | MemoField => (10, 0)
    in
      {name = name, fieldType = fieldType, length = len', decimals = dec'}
    end

  fun rowToAssoc (fields : field_desc vector, r : row) : (string * value) list =
    let
      val nf = Vector.length fields
      val nv = Vector.length (#values r)
      val n = Int.min (nf, nv)
    in
      List.tabulate (n, fn i => (#name (Vector.sub (fields, i)), Vector.sub (#values r, i)))
    end

  fun pad2 n =
    if n < 10 then "0" ^ Int.toString n else Int.toString n

  fun pad4 n =
    if n < 10 then "000" ^ Int.toString n
    else if n < 100 then "00" ^ Int.toString n
    else if n < 1000 then "0" ^ Int.toString n
    else Int.toString n

  fun valueToJson (v : value) : Json.value =
    case v of
      DbfNull => Json.Null
    | DbfString s => Json.String s
    | DbfInt n => Json.intInf n
    | DbfFloat x =>
        if Real.isFinite x then
          let
            val s = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) x)
          in
            Json.Number (if s = "-0" orelse s = "-0.0" then "0" else s)
          end
        else Json.Null
    | DbfBool b => Json.Bool b
    | DbfDate {year, month, day} =>
        Json.String (pad4 year ^ "-" ^ pad2 month ^ "-" ^ pad2 day)
    | DbfMemo s => Json.String s

  fun equalValue (a : value, b : value) : bool =
    case (a, b) of
      (DbfNull, DbfNull) => true
    | (DbfString x, DbfString y) => x = y
    | (DbfInt x, DbfInt y) => x = y
    | (DbfFloat x, DbfFloat y) => Real.== (x, y)
    | (DbfBool x, DbfBool y) => x = y
    | (DbfDate x, DbfDate y) => x = y
    | (DbfMemo x, DbfMemo y) => x = y
    | _ => false

  (* ---- Memo (.dbt) reader ---- *)

  fun readDbtMemo (enc : Encoding.scheme, memoSrc : ByteSource.source, blockIdx : int) : string option =
    if blockIdx <= 0 then NONE
    else
      let
        val msize = ByteSource.size memoSrc
        val blockSize =
          if msize >= IntInf.fromInt 22 then
            let
              val hdr = ByteSource.readExact (memoSrc, IntInf.fromInt 0, 22)
              val bs = Binary.getU16LE (hdr, 20)
            in
              if bs >= 32 andalso bs <= 65536 andalso bs mod 32 = 0 then bs
              else 512
            end
          else 512
        val startOff = IntInf.fromInt blockIdx * IntInf.fromInt blockSize
      in
        if startOff >= msize then NONE
        else
          let
            val rem = IntInf.toInt (IntInf.min (msize - startOff, IntInf.fromInt 65536))
            val chunk = ByteSource.readAt (memoSrc, startOff, rem)
            val clen = Word8Vector.length chunk
          in
            if clen >= 8
               andalso Word8Vector.sub (chunk, 0) = 0wxFF
               andalso Word8Vector.sub (chunk, 1) = 0wxFF
               andalso Word8Vector.sub (chunk, 2) = 0wx08
               andalso Word8Vector.sub (chunk, 3) = 0wx00
            then
              let
                val totalLen = Word32.toInt (Binary.getU32LE (chunk, 4)) handle Overflow => 8
                val payLen = Int.max (0, Int.min (clen - 8, totalLen - 8))
                val raw = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 8, SOME payLen))
              in
                SOME (Encoding.decodeBytesWith (enc, Encoding.Replace, raw))
              end
            else
              let
                fun findEof i =
                  if i >= clen then clen
                  else if Word8Vector.sub (chunk, i) = 0wx1A orelse Word8Vector.sub (chunk, i) = 0wx00 then i
                  else findEof (i + 1)
                val endI = findEof 0
                val raw = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME endI))
              in
                SOME (Encoding.decodeBytesWith (enc, Encoding.Replace, raw))
              end
          end
      end

  (* ---- Field decoding ---- *)

  fun trimNullAndRightSpace (buf : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    let
      fun findNul i =
        if i >= off + len then off + len
        else if Word8Vector.sub (buf, i) = 0wx00 then i
        else findNul (i + 1)
      val stop = findNul off
      fun trimR i =
        if i <= off then off
        else if Word8Vector.sub (buf, i - 1) = 0wx20 then trimR (i - 1)
        else i
      val endI = trimR stop
    in
      Word8VectorSlice.vector (Word8VectorSlice.slice (buf, off, SOME (endI - off)))
    end

  fun sliceAscii (buf : Word8Vector.vector, off : int, len : int) : string =
    Ascii.trim (Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (buf, off, SOME len))))

  fun isAllChars (s : string, ch : char) : bool =
    let val n = String.size s in
      n = 0 orelse
      let fun loop i = i >= n orelse (String.sub (s, i) = ch andalso loop (i + 1))
      in loop 0 end
    end

  fun isAllDigits (s : string, i : int, stop : int) : bool =
    i < stop andalso
    let
      fun loop k = k >= stop orelse (Char.isDigit (String.sub (s, k)) andalso loop (k + 1))
    in
      loop i
    end

  fun parseDbfIntInf (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
        in
          if not (isAllDigits (s, start, n)) then NONE
          else
            let
              val digits = String.extract (s, start, NONE)
              val s1 = if neg then "~" ^ digits else digits
            in
              IntInf.fromString s1
            end
        end
    end

  fun parseDbfReal (s : string) : real option =
    let
      val n = String.size s
      fun dig i = i < n andalso Char.isDigit (String.sub (s, i))
      fun skipDig i = if dig i then skipDig (i + 1) else i
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val iIntEnd = skipDig i0
          val hasInt = iIntEnd > i0
          val (hasDot, iFracStart, iFracEnd) =
            if iIntEnd < n andalso String.sub (s, iIntEnd) = #"." then
              (true, iIntEnd + 1, skipDig (iIntEnd + 1))
            else
              (false, iIntEnd, iIntEnd)
          val hasFrac = iFracEnd > iFracStart
        in
          if not hasInt andalso not hasFrac then NONE
          else
            let
              val intPart = if hasInt then String.substring (s, i0, iIntEnd - i0) else "0"
              val fracPart =
                if hasDot then
                  "." ^ (if hasFrac then String.substring (s, iFracStart, iFracEnd - iFracStart) else "0")
                else ""
              val expOpt =
                if iFracEnd = n then SOME ""
                else if String.sub (s, iFracEnd) = #"e" orelse String.sub (s, iFracEnd) = #"E" then
                  let
                    val (eNeg, eStart) =
                      if iFracEnd + 1 < n andalso String.sub (s, iFracEnd + 1) = #"-" then (true, iFracEnd + 2)
                      else if iFracEnd + 1 < n andalso String.sub (s, iFracEnd + 1) = #"+" then (false, iFracEnd + 2)
                      else (false, iFracEnd + 1)
                    val eEnd = skipDig eStart
                  in
                    if eEnd > eStart andalso eEnd = n then
                      SOME ("e" ^ (if eNeg then "~" else "") ^ String.substring (s, eStart, eEnd - eStart))
                    else NONE
                  end
                else NONE
            in
              case expOpt of
                NONE => NONE
              | SOME expPart =>
                  let val norm = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart in
                    case Real.scan Substring.getc (Substring.full norm) of
                      SOME (r, rest) =>
                        if Substring.isEmpty rest andalso Real.isFinite r then SOME r
                        else NONE
                    | NONE => NONE
                  end
            end
        end
    end

  fun parseDbfPosInt (s : string) : int option =
    if isAllDigits (s, 0, String.size s) then
      (Int.fromString s handle Overflow => NONE)
    else NONE

  fun decodeField (enc : Encoding.scheme, memoOpt : ByteSource.source option,
                   buf : Word8Vector.vector, off : int, fd : field_desc) : value =
    let
      val len = #length fd
    in
      case #fieldType fd of
        CharField =>
          let
            val bytes = trimNullAndRightSpace (buf, off, len)
            val txt = Encoding.decodeBytesWith (enc, Encoding.Replace, bytes)
          in
            DbfString txt
          end
      | NumericField =>
          let val s = sliceAscii (buf, off, len) in
            if String.size s = 0 orelse isAllChars (s, #"*") then DbfNull
            else if #decimals fd = 0 andalso not (Char.contains s #".")
                    andalso not (Char.contains s #"e") andalso not (Char.contains s #"E")
            then
              (case parseDbfIntInf s of
                 SOME n => DbfInt n
               | NONE =>
                   (case parseDbfReal s of
                      SOME r => DbfFloat r
                    | NONE => DbfNull))
            else
              (case parseDbfReal s of
                 SOME r => DbfFloat r
               | NONE => DbfNull)
          end
      | FloatField =>
          let val s = sliceAscii (buf, off, len) in
            if String.size s = 0 orelse isAllChars (s, #"*") then DbfNull
            else
              case parseDbfReal s of
                SOME r => DbfFloat r
              | NONE => DbfNull
          end
      | LogicalField =>
          let val b = Word8Vector.sub (buf, off) in
            if b = 0wx54 orelse b = 0wx74 orelse b = 0wx59 orelse b = 0wx79 then DbfBool true
            else if b = 0wx46 orelse b = 0wx66 orelse b = 0wx4E orelse b = 0wx6E then DbfBool false
            else DbfNull
          end
      | DateField =>
          let val s = sliceAscii (buf, off, len) in
            if String.size s <> 8 orelse s = "00000000" orelse not (isAllDigits (s, 0, 8)) then DbfNull
            else
              case (Int.fromString (String.substring (s, 0, 4)),
                    Int.fromString (String.substring (s, 4, 2)),
                    Int.fromString (String.substring (s, 6, 2))) of
                (SOME y, SOME m, SOME d) =>
                  if m >= 1 andalso m <= 12 andalso d >= 1 andalso d <= 31 then
                    DbfDate {year = y, month = m, day = d}
                  else DbfNull
              | _ => DbfNull
          end
      | MemoField =>
          let val s = sliceAscii (buf, off, len) in
            if String.size s = 0 then DbfNull
            else
              case parseDbfPosInt s of
                NONE => DbfMemo s
              | SOME 0 => DbfNull
              | SOME blk =>
                  (case memoOpt of
                     NONE => DbfMemo s
                   | SOME msrc =>
                       (case readDbtMemo (enc, msrc, blk) of
                          SOME txt => DbfMemo txt
                        | NONE => DbfNull))
          end
    end

  fun decodeRecordBuf (hdr : header, memoOpt : ByteSource.source option, buf : Word8Vector.vector) : row =
    let
      val flag = Word8Vector.sub (buf, 0)
      val deleted = flag = 0wx2A
      val fields = #fields hdr
      val nf = Vector.length fields
      val enc = #encoding hdr
      val vals = Array.array (nf, DbfNull)
      fun step (i, off) =
        if i >= nf then ()
        else
          let
            val fd = Vector.sub (fields, i)
            val v = decodeField (enc, memoOpt, buf, off, fd)
          in
            Array.update (vals, i, v);
            step (i + 1, off + #length fd)
          end
      val () = step (0, 1)
    in
      {deleted = deleted, values = Array.vector vals}
    end

  (* ---- Header parser with strict pre-allocation checks ---- *)

  fun fieldTypeFromByte (w : Word8.word) : field_type =
    case Char.chr (Word8.toInt w) of
      #"C" => CharField
    | #"N" => NumericField
    | #"F" => FloatField
    | #"L" => LogicalField
    | #"D" => DateField
    | #"M" => MemoField
    | other => failFmtDet ("unsupported DBF field type", String.str other)

  fun parseHeaderFromSource (opts : read_options, src : ByteSource.source) : header =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val totalSize = ByteSource.size src
      val _ =
        if totalSize < IntInf.fromInt 33 then
          failFmt "DBF input truncated before 32-byte header"
        else ()
      val hdr32 = ByteSource.readExact (src, IntInf.fromInt 0, 32)
      val version = Word8.toInt (Word8Vector.sub (hdr32, 0))
      val yy = Word8.toInt (Word8Vector.sub (hdr32, 1))
      val mm = Word8.toInt (Word8Vector.sub (hdr32, 2))
      val dd = Word8.toInt (Word8Vector.sub (hdr32, 3))
      val recCount32 = Binary.getU32LE (hdr32, 4)
      val recCountInf = Word32.toLargeInt recCount32
      val headerBytes = Binary.getU16LE (hdr32, 8)
      val recordBytes = Binary.getU16LE (hdr32, 10)
      val ldid = Word8Vector.sub (hdr32, 29)
      val _ =
        if headerBytes < 33 then
          failFmtDet ("invalid DBF header length", Int.toString headerBytes)
        else if IntInf.fromInt headerBytes > totalSize then
          failFmt "DBF header length exceeds input size"
        else if IntInf.fromInt headerBytes > #maxInputBytes lim then
          failLim "DBF header length exceeds GisLimits.maxInputBytes"
        else if recordBytes < 1 then
          failFmtDet ("invalid DBF record length", Int.toString recordBytes)
        else if IntInf.fromInt recordBytes > #maxInputBytes lim then
          failLim "DBF record length exceeds GisLimits.maxInputBytes"
        else ()
      val expectedDataBytes = recCountInf * IntInf.fromInt recordBytes
      val _ =
        if IntInf.fromInt headerBytes + expectedDataBytes > totalSize then
          failFmt "DBF recordCount * recordBytes exceeds remaining bytes"
        else ()
      val recCount =
        case Binary.u32ToInt recCount32 of
          SOME n => n
        | NONE => failLim "DBF record count exceeds 31-bit int"
      val descRegionLen = headerBytes - 32
      val maxDesc = descRegionLen div 32
      val _ = L.checkParts (lim, maxDesc)
      val descBytes = ByteSource.readExact (src, IntInf.fromInt 32, descRegionLen)
      fun readFields (idx, acc, sumLen) =
        if idx >= maxDesc then (List.rev acc, sumLen)
        else
          let
            val base = idx * 32
            val firstByte = Word8Vector.sub (descBytes, base)
          in
            if firstByte = 0wx0D then (List.rev acc, sumLen)
            else
              let
                fun findNul j =
                  if j >= 11 then 11
                  else if Word8Vector.sub (descBytes, base + j) = 0wx00 then j
                  else findNul (j + 1)
                val nLen = findNul 0
                val fname = Byte.bytesToString (Word8VectorSlice.vector
                  (Word8VectorSlice.slice (descBytes, base, SOME nLen)))
                val ftype = fieldTypeFromByte (Word8Vector.sub (descBytes, base + 11))
                val flen = Word8.toInt (Word8Vector.sub (descBytes, base + 16))
                val fdec = Word8.toInt (Word8Vector.sub (descBytes, base + 17))
                val _ =
                  if flen < 1 then failFmtDet ("DBF field length must be >= 1", fname)
                  else ()
                val fd : field_desc = {name = fname, fieldType = ftype, length = flen, decimals = fdec}
              in
                readFields (idx + 1, fd :: acc, sumLen + flen)
              end
          end
      val (fieldList, sumFieldLen) = readFields (0, [], 0)
      val _ =
        if 1 + sumFieldLen > recordBytes then
          failFmt "DBF field widths exceed recordBytes"
        else ()
      val enc =
        case #cpg opts of
          SOME cpgStr =>
            (case parseCodepage cpgStr of
               SOME s => s
             | NONE => failFmtDet ("unsupported .cpg codepage", cpgStr))
        | NONE =>
            (case schemeFromLdid ldid of
               SOME s => s
             | NONE => #defaultEncoding opts)
    in
      {
        version = version,
        lastUpdate = {year = 1900 + yy, month = mm, day = dd},
        recordCount = recCount,
        headerBytes = headerBytes,
        recordBytes = recordBytes,
        ldid = ldid,
        encoding = enc,
        fields = Vector.fromList fieldList
      }
    end
    handle IO.Io _ => failFmt "I/O error reading DBF source"

  (* ---- Streaming reader ---- *)

  datatype reader = Reader of {
    hdr : header,
    src : ByteSource.source,
    includeDeleted : bool,
    memo : ByteSource.source option,
    cursor : int ref,
    closed : bool ref
  }

  fun openReader opts src =
    let
      val hdr = parseHeaderFromSource (opts, src)
    in
      Reader {
        hdr = hdr,
        src = src,
        includeDeleted = #includeDeleted opts,
        memo = #memo opts,
        cursor = ref 0,
        closed = ref false
      }
    end

  fun readerHeader (Reader {hdr, ...}) = hdr

  fun closeReader (Reader {closed, ...}) = closed := true

  fun readRowAt (Reader {hdr, src, memo, closed, ...}, idx : int) : row =
    if !closed then failFmt "DBF reader is closed"
    else if idx < 0 orelse idx >= #recordCount hdr then
      failFmtDet ("DBF record index out of range", Int.toString idx)
    else
      let
        val off = IntInf.fromInt (#headerBytes hdr)
                  + IntInf.fromInt idx * IntInf.fromInt (#recordBytes hdr)
        val recBuf = ByteSource.readExact (src, off, #recordBytes hdr)
      in
        decodeRecordBuf (hdr, memo, recBuf)
      end
      handle IO.Io _ => failFmt "I/O error reading DBF record"

  fun nextRow (Reader {hdr, src, includeDeleted, memo, cursor, closed}) : row option =
    if !closed then failFmt "DBF reader is closed"
    else
      let
        val nRecs = #recordCount hdr
        val rBytes = #recordBytes hdr
        val hBytes = #headerBytes hdr
        fun loop () =
          if !cursor >= nRecs then NONE
          else
            let
              val idx = !cursor
              val _ = cursor := idx + 1
              val off = IntInf.fromInt hBytes + IntInf.fromInt idx * IntInf.fromInt rBytes
              val recBuf = ByteSource.readExact (src, off, rBytes)
            in
              if Word8Vector.sub (recBuf, 0) = 0wx1A then
                (cursor := nRecs; NONE)
              else
                let val r = decodeRecordBuf (hdr, memo, recBuf) in
                  if #deleted r andalso not includeDeleted then loop ()
                  else SOME r
                end
            end
      in
        loop ()
      end
      handle IO.Io _ => failFmt "I/O error reading DBF record"

  fun foldRows opts src f init =
    let
      val r = openReader opts src
      fun loop acc =
        case nextRow r of
          NONE => (closeReader r; acc)
        | SOME row => loop (f (row, acc))
    in
      loop init
      handle ex => (closeReader r; raise ex)
    end

  fun readSource opts src =
    let
      val lim = #limits opts
      val r = openReader opts src
      val hdr = readerHeader r
      val totalBytes = IntInf.* (IntInf.fromInt (#recordCount hdr), IntInf.fromInt (#recordBytes hdr))
      val _ = L.checkInputBytes (lim, IntInf.+ (IntInf.fromInt (#headerBytes hdr), totalBytes))
      val _ = L.checkCoords (lim, #recordCount hdr)
      fun collect acc =
        case nextRow r of
          NONE => (closeReader r; Vector.fromList (List.rev acc))
        | SOME row => collect (row :: acc)
      val rows = collect [] handle ex => (closeReader r; raise ex)
    in
      {header = hdr, rows = rows}
    end

  fun decodeWith opts bytes =
    let
      val _ = L.validate (#limits opts)
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (Word8Vector.length bytes))
    in
      readSource opts (ByteSource.fromBytes bytes)
    end

  fun decode bytes = decodeWith defaultReadOptions bytes

  (* ---- Encoding and streaming writer ---- *)

  fun fieldTypeChar ft =
    case ft of
      CharField => #"C"
    | NumericField => #"N"
    | FloatField => #"F"
    | LogicalField => #"L"
    | DateField => #"D"
    | MemoField => #"M"

  fun utf8SafePrefix (bytes : Word8Vector.vector, maxLen : int) : Word8Vector.vector =
    if Word8Vector.length bytes <= maxLen then bytes
    else
      let
        (* Walk from maxLen down past UTF-8 continuation bytes 10xxxxxx *)
        fun isCont b = Word8.andb (b, 0wxC0) = 0wx80
        fun findLead i =
          if i <= 0 then 0
          else if isCont (Word8Vector.sub (bytes, i)) then findLead (i - 1)
          else i
        val cut =
          if isCont (Word8Vector.sub (bytes, maxLen)) then findLead maxLen
          else maxLen
      in
        Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME cut))
      end

  fun encodeStringField (enc : Encoding.scheme, s : string, width : int) : Word8Vector.vector =
    let
      val raw =
        Encoding.encodeStringWith (enc, Encoding.EncodeHtmlNumeric, s)
        handle Encoding.EncodingError {message, ...} =>
          failFmtDet ("failed to encode DBF string", message)
      val clipped =
        if Word8Vector.length raw <= width then raw
        else if enc = Encoding.Utf8 then utf8SafePrefix (raw, width)
        else Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME width))
      val cLen = Word8Vector.length clipped
      val arr = Word8Array.array (width, 0wx20)
      val _ = Word8Array.copyVec {src = clipped, dst = arr, di = 0}
      val _ = cLen
    in
      Word8Array.vector arr
    end

  fun rightAlignAscii (s : string, width : int) : Word8Vector.vector =
    let
      val n = String.size s
      val arr = Word8Array.array (width, 0wx20)
      val _ =
        if n <= width then
          let
            val start = width - n
            fun put i =
              if i >= n then ()
              else (Word8Array.update (arr, start + i, Word8.fromInt (Char.ord (String.sub (s, i))));
                    put (i + 1))
          in
            put 0
          end
        else
          let
            fun put i =
              if i >= width then ()
              else (Word8Array.update (arr, i, Word8.fromInt (Char.ord (String.sub (s, i))));
                    put (i + 1))
          in
            put 0
          end
    in
      Word8Array.vector arr
    end

  fun fmtRealDbf (x : real, width : int, dec : int) : string =
    if not (Real.isFinite x) then ""
    else
      let
        val raw =
          if dec > 0 then Real.fmt (StringCvt.FIX (SOME dec)) x
          else Real.fmt (StringCvt.GEN (SOME (Int.max (1, width - 2)))) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun writeDbtBlock (ms : ByteSink.sink, enc : Encoding.scheme, nextBlock : int ref, txt : string) : int =
    let
      val blk = !nextBlock
      val raw =
        Encoding.encodeStringWith (enc, Encoding.EncodeHtmlNumeric, txt)
        handle Encoding.EncodingError {message, ...} =>
          failFmtDet ("failed to encode DBF memo", message)
      val total = Word8Vector.length raw + 2
      val blocksUsed = (total + 511) div 512
      val paddedLen = blocksUsed * 512
      val arr = Word8Array.array (paddedLen, 0wx00)
      val _ = Word8Array.copyVec {src = raw, dst = arr, di = 0}
      val _ = Word8Array.update (arr, Word8Vector.length raw, 0wx1A)
      val _ = Word8Array.update (arr, Word8Vector.length raw + 1, 0wx1A)
    in
      ByteSink.writeBytes (ms, Word8Array.vector arr);
      nextBlock := blk + blocksUsed;
      blk
    end

  fun encodeFieldBytes (enc : Encoding.scheme, memoSinkOpt : ByteSink.sink option,
                        nextBlock : int ref, fd : field_desc, v : value) : Word8Vector.vector =
    let
      val w = #length fd
      val dec = #decimals fd
    in
      case (#fieldType fd, v) of
        (CharField, DbfNull) => Word8Vector.tabulate (w, fn _ => 0wx20)
      | (CharField, DbfString s) => encodeStringField (enc, s, w)
      | (CharField, DbfInt n) => encodeStringField (enc, String.map (fn #"~" => #"-" | c => c) (IntInf.toString n), w)
      | (CharField, DbfFloat x) => encodeStringField (enc, fmtRealDbf (x, w, dec), w)
      | (CharField, DbfBool b) => encodeStringField (enc, if b then "T" else "F", w)
      | (CharField, DbfDate {year, month, day}) =>
          encodeStringField (enc, pad4 year ^ pad2 month ^ pad2 day, w)
      | (CharField, DbfMemo s) => encodeStringField (enc, s, w)
      | (NumericField, DbfNull) => Word8Vector.tabulate (w, fn _ => 0wx20)
      | (NumericField, DbfInt n) =>
          rightAlignAscii (String.map (fn #"~" => #"-" | c => c) (IntInf.toString n), w)
      | (NumericField, DbfFloat x) => rightAlignAscii (fmtRealDbf (x, w, dec), w)
      | (FloatField, DbfNull) => Word8Vector.tabulate (w, fn _ => 0wx20)
      | (FloatField, DbfInt n) =>
          rightAlignAscii (String.map (fn #"~" => #"-" | c => c) (IntInf.toString n), w)
      | (FloatField, DbfFloat x) => rightAlignAscii (fmtRealDbf (x, w, dec), w)
      | (LogicalField, DbfNull) => Byte.stringToBytes "?"
      | (LogicalField, DbfBool b) => Byte.stringToBytes (if b then "T" else "F")
      | (DateField, DbfNull) => Word8Vector.tabulate (8, fn _ => 0wx20)
      | (DateField, DbfDate {year, month, day}) =>
          if year < 0 orelse year > 9999 orelse month < 1 orelse month > 12 orelse day < 1 orelse day > 31 then
            failFmtDet ("invalid DBF date value", pad4 year ^ "-" ^ pad2 month ^ "-" ^ pad2 day)
          else
            Byte.stringToBytes (pad4 year ^ pad2 month ^ pad2 day)
      | (MemoField, DbfNull) => Word8Vector.tabulate (10, fn _ => 0wx20)
      | (MemoField, DbfMemo s) =>
          (case memoSinkOpt of
             NONE => rightAlignAscii (s, 10)
           | SOME ms =>
               let val blk = writeDbtBlock (ms, enc, nextBlock, s) in
                 rightAlignAscii (Int.toString blk, 10)
               end)
      | (MemoField, DbfString s) =>
          (case memoSinkOpt of
             NONE => Word8Vector.tabulate (10, fn _ => 0wx20)
           | SOME ms =>
               let val blk = writeDbtBlock (ms, enc, nextBlock, s) in
                 rightAlignAscii (Int.toString blk, 10)
               end)
      | _ => failFmtDet ("DBF value incompatible with field", #name fd)
    end

  datatype writer = Writer of {
    opts : write_options,
    sink : ByteSink.sink,
    fields : field_desc vector,
    recordBytes : int,
    count : int ref,
    nextMemoBlock : int ref,
    closed : bool ref
  }

  fun validateWriteField (fd : field_desc) : unit =
    let
      val checked = makeField (#name fd, #fieldType fd, #length fd, #decimals fd)
    in
      if #length checked <> #length fd orelse #decimals checked <> #decimals fd then
        failFmtDet ("invalid DBF field descriptor dimensions", #name fd)
      else ()
    end

  fun openWriter (opts : write_options) (sink : ByteSink.sink) (fields : field_desc vector) : writer =
    let
      val nf = Vector.length fields
      val _ =
        if nf = 0 then failFmt "DBF schema must have at least one field"
        else ()
      val _ = Vector.app validateWriteField fields
      val recBytes = Vector.foldl (fn (f, acc) => acc + #length f) 1 fields
      val hdrBytes = 32 + nf * 32 + 1
      val _ =
        if hdrBytes > 65535 then
          failFmtDet ("DBF header exceeds 65535 bytes", Int.toString hdrBytes)
        else if recBytes > 65535 then
          failFmtDet ("DBF record length exceeds 65535 bytes", Int.toString recBytes)
        else ()
      val {year, month, day} =
        Option.getOpt (#lastUpdate opts, {year = 2026, month = 1, day = 1})
      val yy = Int.max (0, Int.min (255, year - 1900))
      val hdrBuf = ByteBuf.new hdrBytes
      val hasMemo = Vector.exists (fn f => #fieldType f = MemoField) fields andalso isSome (#memoSink opts)
      val verByte = if hasMemo andalso #version opts = 0x03 then 0x83 else #version opts
      val ldid = schemeToLdid (#encoding opts)
      val _ = (
        ByteBuf.pushIntByte (hdrBuf, verByte);
        ByteBuf.pushIntByte (hdrBuf, yy);
        ByteBuf.pushIntByte (hdrBuf, month);
        ByteBuf.pushIntByte (hdrBuf, day);
        ByteBuf.pushU32LE (hdrBuf, 0w0);
        ByteBuf.pushU16LE (hdrBuf, hdrBytes);
        ByteBuf.pushU16LE (hdrBuf, recBytes);
        ByteBuf.pushZeros (hdrBuf, 17);
        ByteBuf.pushByte (hdrBuf, ldid);
        ByteBuf.pushZeros (hdrBuf, 2)
      )
      val _ = Vector.app (fn fd =>
        let
          val nb = Byte.stringToBytes (#name fd)
          val nArr = Word8Array.array (11, 0wx00)
          val copyLen = Int.min (11, Word8Vector.length nb)
          val _ = Word8Array.copyVec {
            src = Word8VectorSlice.vector (Word8VectorSlice.slice (nb, 0, SOME copyLen)),
            dst = nArr, di = 0
          }
        in
          ByteBuf.pushBytes (hdrBuf, Word8Array.vector nArr);
          ByteBuf.pushIntByte (hdrBuf, Char.ord (fieldTypeChar (#fieldType fd)));
          ByteBuf.pushZeros (hdrBuf, 4);
          ByteBuf.pushIntByte (hdrBuf, #length fd);
          ByteBuf.pushIntByte (hdrBuf, #decimals fd);
          ByteBuf.pushZeros (hdrBuf, 14)
        end) fields
      val _ = ByteBuf.pushByte (hdrBuf, 0wx0D)
      val _ = ByteSink.writeBytes (sink, ByteBuf.toVector hdrBuf)
      val _ =
        case #memoSink opts of
          SOME ms =>
            let val blk0 = Word8Array.array (512, 0wx00) in
              Binary.setU32LE (blk0, 0, 0w1);
              ByteSink.writeBytes (ms, Word8Array.vector blk0)
            end
        | NONE => ()
    in
      Writer {
        opts = opts,
        sink = sink,
        fields = fields,
        recordBytes = recBytes,
        count = ref 0,
        nextMemoBlock = ref 1,
        closed = ref false
      }
    end

  fun writeRow (Writer {opts, sink, fields, recordBytes, count, nextMemoBlock, closed}, r : row) =
    if !closed then failFmt "DBF writer is closed"
    else if Vector.length (#values r) <> Vector.length fields then
      failFmt "DBF row value count does not match schema field count"
    else
      let
        val buf = ByteBuf.new recordBytes
        val flag = if #deleted r then 0wx2A else 0wx20
        val _ = ByteBuf.pushByte (buf, flag)
        val _ = Vector.appi (fn (i, fd) =>
          let
            val v = Vector.sub (#values r, i)
            val fb = encodeFieldBytes (#encoding opts, #memoSink opts, nextMemoBlock, fd, v)
          in
            ByteBuf.pushBytes (buf, fb)
          end) fields
      in
        ByteSink.writeBytes (sink, ByteBuf.toVector buf);
        count := !count + 1
      end

  fun closeWriter (Writer {opts, sink, count, nextMemoBlock, closed, ...}) =
    if !closed then ()
    else
      let
        val _ = ByteSink.writeBytes (sink, Word8Vector.fromList [0wx1A])
        val _ =
          if ByteSink.isSeekable sink then
            let
              val cArr = Word8Array.array (4, 0wx00)
              val _ = Binary.setU32LE (cArr, 0, Word32.fromInt (!count))
            in
              ByteSink.patchAt (sink, IntInf.fromInt 4, Word8VectorSlice.full (Word8Array.vector cArr))
            end
          else ()
        val _ =
          case #memoSink opts of
            SOME ms =>
              (if ByteSink.isSeekable ms then
                 let
                   val mArr = Word8Array.array (4, 0wx00)
                   val _ = Binary.setU32LE (mArr, 0, Word32.fromInt (!nextMemoBlock))
                 in
                   ByteSink.patchAt (ms, IntInf.fromInt 0, Word8VectorSlice.full (Word8Array.vector mArr))
                 end
               else ();
               ByteSink.flush ms)
          | NONE => ()
      in
        ByteSink.flush sink;
        closed := true
      end

  fun writeToSink opts sink (fields, rows) =
    let
      val w = openWriter opts sink fields
      val _ = List.app (fn r => writeRow (w, r)) rows
    in
      closeWriter w
    end

  fun encodeWith opts (fields, rows) =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val _ = writeToSink opts sink (fields, rows)
    in
      finish ()
    end

  fun encode (fields, rows) = encodeWith defaultWriteOptions (fields, rows)
end
