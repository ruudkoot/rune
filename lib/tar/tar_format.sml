(* TAR wire-format codecs for V7, USTAR, OldGNU, GNU, PAX, and STAR.

   Implements: TAR_FORMAT *)
structure TarFormat :> TAR_FORMAT =
struct
  exception FormatError of {kind : string, message : string}

  fun fail (kind : string, msg : string) =
    raise FormatError {kind = kind, message = msg}

  val blockSize = 512

  datatype format =
      FormatV7
    | FormatUstar
    | FormatOldGnu
    | FormatGnu
    | FormatPax
    | FormatStar

  datatype entry_type =
      TypeRegular
    | TypeHardlink
    | TypeSymlink
    | TypeCharDev
    | TypeBlockDev
    | TypeDirectory
    | TypeFifo
    | TypeContiguous
    | TypeGnuSparse
    | TypeVolumeHeader
    | TypeOther of char

  type sparse_entry = {
    offset : IntInf.int,
    length : IntInf.int
  }

  type header = {
    format : format,
    entryType : entry_type,
    name : string,
    linkName : string,
    mode : Word32.word,
    uid : IntInf.int,
    gid : IntInf.int,
    uname : string,
    gname : string,
    size : IntInf.int,
    physicalSize : IntInf.int,
    mtime : DateTime.instant,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    devMajor : IntInf.int,
    devMinor : IntInf.int,
    sparseMap : sparse_entry list option,
    xattrs : (string * Word8Vector.vector) list,
    paxRecords : (string * string) list
  }

  datatype raw_block =
      ZeroBlock
    | PaxLocalBlock of {size : IntInf.int}
    | PaxGlobalBlock of {size : IntInf.int}
    | GnuLongNameBlock of {size : IntInf.int}
    | GnuLongLinkBlock of {size : IntInf.int}
    | EntryBlock of {
        header : header,
        oldGnuSparse : sparse_entry list,
        oldGnuSparseExtended : bool,
        oldGnuRealSize : IntInf.int option
      }

  fun isZeroBlock (v : Word8Vector.vector) : bool =
    if Word8Vector.length v <> 512 then false
    else
      let
        fun go i =
          if i >= 512 then true
          else if Word8Vector.sub (v, i) <> 0w0 then false
          else go (i + 1)
      in
        go 0
      end

  fun padToBlock (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, IntInf.fromInt 0) then IntInf.fromInt 0
    else IntInf.* (IntInf.div (IntInf.+ (n, IntInf.fromInt 511), IntInf.fromInt 512), IntInf.fromInt 512)

  fun formatName FormatV7 = "V7"
    | formatName FormatUstar = "USTAR"
    | formatName FormatOldGnu = "OldGNU"
    | formatName FormatGnu = "GNU"
    | formatName FormatPax = "PAX"
    | formatName FormatStar = "STAR"

  fun entryTypeChar TypeRegular = #"0"
    | entryTypeChar TypeHardlink = #"1"
    | entryTypeChar TypeSymlink = #"2"
    | entryTypeChar TypeCharDev = #"3"
    | entryTypeChar TypeBlockDev = #"4"
    | entryTypeChar TypeDirectory = #"5"
    | entryTypeChar TypeFifo = #"6"
    | entryTypeChar TypeContiguous = #"7"
    | entryTypeChar TypeGnuSparse = #"S"
    | entryTypeChar TypeVolumeHeader = #"V"
    | entryTypeChar (TypeOther c) = c

  fun hasPayloadData TypeRegular = true
    | hasPayloadData TypeContiguous = true
    | hasPayloadData TypeGnuSparse = true
    | hasPayloadData (TypeOther _) = true
    | hasPayloadData _ = false

  fun sliceStr (v : Word8Vector.vector, off : int, len : int) : string =
    Byte.unpackStringVec (Word8VectorSlice.slice (v, off, SOME len))

  fun cString (v : Word8Vector.vector, off : int, len : int) : string =
    let
      fun findEnd i =
        if i >= len then len
        else if Word8Vector.sub (v, off + i) = 0w0 then i
        else findEnd (i + 1)
      val n = findEnd 0
    in
      sliceStr (v, off, n)
    end

  (* ---- Numeric Codec (Octal + GNU Base-256) ---- *)

  fun parseNumeric (v : Word8Vector.vector, off : int, len : int, fieldName : string) : IntInf.int =
    let
      val b0 = Word8.toInt (Word8Vector.sub (v, off))
    in
      if b0 >= 128 then
        (* GNU base-256: bit 7 set; bit 6 = 0 positive, bit 6 = 1 negative 2's complement *)
        if b0 < 192 then
          let
            fun foldPos (i, acc) =
              if i >= len then acc
              else
                let val b = Word8.toInt (Word8Vector.sub (v, off + i))
                in foldPos (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), IntInf.fromInt b)) end
          in
            foldPos (1, IntInf.fromInt (b0 - 128))
          end
        else
          let
            fun foldNeg (i, acc) =
              if i >= len then acc
              else
                let val b = Word8.toInt (Word8Vector.sub (v, off + i))
                in foldNeg (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), IntInf.fromInt b)) end
          in
            foldNeg (1, IntInf.fromInt (b0 - 256))
          end
      else
        (* Standard ASCII octal: tolerate leading/trailing spaces and NULs *)
        let
          fun skipLead i =
            if i >= len then len
            else
              let val c = Word8.toInt (Word8Vector.sub (v, off + i))
              in if c = 32 orelse c = 0 then skipLead (i + 1) else i end
          val s0 = skipLead 0
          fun findEnd i =
            if i >= len then len
            else
              let val c = Word8.toInt (Word8Vector.sub (v, off + i))
              in if c = 0 orelse c = 32 then i else findEnd (i + 1) end
          val e0 = findEnd s0
          fun checkTrail i =
            if i >= len then ()
            else
              let val c = Word8.toInt (Word8Vector.sub (v, off + i))
              in
                if c = 0 orelse c = 32 then checkTrail (i + 1)
                else fail ("CorruptHeader", "invalid trailing bytes in TAR octal field " ^ fieldName)
              end
        in
          if s0 >= e0 then IntInf.fromInt 0
          else
            let
              val () = checkTrail e0
              fun foldOct (i, acc) =
                if i >= e0 then acc
                else
                  let val c = Word8.toInt (Word8Vector.sub (v, off + i))
                  in
                    if c >= 48 andalso c <= 55 then
                      foldOct (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 8), IntInf.fromInt (c - 48)))
                    else
                      fail ("CorruptHeader", "invalid octal digit in TAR field " ^ fieldName)
                  end
            in
              foldOct (s0, IntInf.fromInt 0)
            end
        end
    end

  fun parseOptionalNumeric (v : Word8Vector.vector, off : int, len : int, fieldName : string) : IntInf.int option =
    let
      fun allBlank i =
        if i >= len then true
        else
          let val c = Word8.toInt (Word8Vector.sub (v, off + i))
          in if c = 0 orelse c = 32 then allBlank (i + 1) else false end
    in
      if allBlank 0 then NONE
      else SOME (parseNumeric (v, off, len, fieldName))
    end

  fun parseNonNegNumeric (v : Word8Vector.vector, off : int, len : int, fieldName : string) : IntInf.int =
    let val n = parseNumeric (v, off, len, fieldName)
    in
      if IntInf.< (n, IntInf.fromInt 0) then
        fail ("CorruptHeader", "negative value in TAR field " ^ fieldName)
      else n
    end

  fun computeChecksums (blk : Word8Vector.vector) : IntInf.int * IntInf.int =
    let
      fun go (i, uSum, sSum) =
        if i >= 512 then (IntInf.fromInt uSum, IntInf.fromInt sSum)
        else
          let
            val b =
              if i >= 148 andalso i < 156 then 32
              else Word8.toInt (Word8Vector.sub (blk, i))
            val sb = if b >= 128 then b - 256 else b
          in
            go (i + 1, uSum + b, sSum + sb)
          end
    in
      go (0, 0, 0)
    end

  fun parseSparsePair (blk : Word8Vector.vector, off : int) : sparse_entry option =
    if Word8Vector.sub (blk, off) = 0w0 andalso Word8Vector.sub (blk, off + 12) = 0w0 then
      NONE
    else
      let
        val spOff = parseNonNegNumeric (blk, off, 12, "sparse.offset")
        val spLen = parseNonNegNumeric (blk, off + 12, 12, "sparse.numbytes")
      in
        if spOff = IntInf.fromInt 0 andalso spLen = IntInf.fromInt 0 then NONE
        else SOME {offset = spOff, length = spLen}
      end

  fun parseOldGnuSparseExt (blk : Word8Vector.vector) : {entries : sparse_entry list, extended : bool} =
    let
      val () =
        if Word8Vector.length blk <> 512 then
          fail ("CorruptSparse", "OldGNU sparse extension block must be 512 bytes")
        else ()
      fun collect (k, acc) =
        if k >= 21 then List.rev acc
        else
          case parseSparsePair (blk, k * 24) of
            NONE => collect (k + 1, acc)
          | SOME e => collect (k + 1, e :: acc)
      val ext = Word8Vector.sub (blk, 504) <> 0w0
    in
      {entries = collect (0, []), extended = ext}
    end

  fun instantOfSec (sec : IntInf.int) : DateTime.instant =
    DateTime.instantFromEpochSeconds (sec, 0)
    handle _ => DateTime.unixEpochInstant

  fun parseRawBlock (blk : Word8Vector.vector) : raw_block =
    let
      val () =
        if Word8Vector.length blk <> 512 then
          fail ("Truncated", "TAR header block is not 512 bytes")
        else ()
    in
      if isZeroBlock blk then ZeroBlock
      else
        let
          val storedChk = parseNumeric (blk, 148, 8, "chksum")
          val (uChk, sChk) = computeChecksums blk
          val () =
            if storedChk <> uChk andalso storedChk <> sChk then
              fail ("CorruptHeader", "TAR header checksum mismatch")
            else ()
          val magic = sliceStr (blk, 257, 6)
          val ver = sliceStr (blk, 263, 2)
          val starTrailer = sliceStr (blk, 508, 4)
          val rawType = Char.chr (Word8.toInt (Word8Vector.sub (blk, 156)))

          val fmt =
            if magic = "ustar\000" andalso ver = "00" then
              if starTrailer = "tar\000" then FormatStar else FormatUstar
            else if magic = "ustar " andalso ver = " \000" then
              if rawType = #"S" then FormatOldGnu else FormatGnu
            else if magic = "ustar\000" then FormatUstar
            else FormatV7

          val rawSize = parseNonNegNumeric (blk, 124, 12, "size")
        in
          case rawType of
            #"x" => PaxLocalBlock {size = rawSize}
          | #"X" => PaxLocalBlock {size = rawSize}
          | #"g" => PaxGlobalBlock {size = rawSize}
          | #"L" => GnuLongNameBlock {size = rawSize}
          | #"K" => GnuLongLinkBlock {size = rawSize}
          | _ =>
              let
                val baseName = cString (blk, 0, 100)
                val fullName =
                  case fmt of
                    FormatUstar =>
                      let val pref = cString (blk, 345, 155)
                      in if pref = "" then baseName else pref ^ "/" ^ baseName end
                  | FormatStar =>
                      let val pref = cString (blk, 345, 131)
                      in if pref = "" then baseName else pref ^ "/" ^ baseName end
                  | _ => baseName
                val entryType =
                  case rawType of
                    #"\000" =>
                      if fmt = FormatV7 andalso String.isSuffix "/" fullName then TypeDirectory
                      else TypeRegular
                  | #"0" => TypeRegular
                  | #"1" => TypeHardlink
                  | #"2" => TypeSymlink
                  | #"3" => TypeCharDev
                  | #"4" => TypeBlockDev
                  | #"5" => TypeDirectory
                  | #"6" => TypeFifo
                  | #"7" => TypeContiguous
                  | #"S" => TypeGnuSparse
                  | #"V" => TypeVolumeHeader
                  | c => TypeOther c
                val linkName = cString (blk, 157, 100)
                val modeVal = parseNumeric (blk, 100, 8, "mode")
                val modeW = Word32.fromLargeInt (IntInf.andb (modeVal, IntInf.fromInt 4095))
                val uid = parseNumeric (blk, 108, 8, "uid")
                val gid = parseNumeric (blk, 116, 8, "gid")
                val mtimeSec = parseNumeric (blk, 136, 12, "mtime")
                val (uname, gname, devMajor, devMinor) =
                  case fmt of
                    FormatV7 => ("", "", IntInf.fromInt 0, IntInf.fromInt 0)
                  | _ =>
                      (cString (blk, 265, 32),
                       cString (blk, 297, 32),
                       parseNumeric (blk, 329, 8, "devmajor"),
                       parseNumeric (blk, 337, 8, "devminor"))
                val (atimeOpt, ctimeOpt) =
                  case fmt of
                    FormatStar =>
                      (Option.map instantOfSec (parseOptionalNumeric (blk, 476, 12, "atime")),
                       Option.map instantOfSec (parseOptionalNumeric (blk, 488, 12, "ctime")))
                  | FormatOldGnu =>
                      (Option.map instantOfSec (parseOptionalNumeric (blk, 345, 12, "atime")),
                       Option.map instantOfSec (parseOptionalNumeric (blk, 357, 12, "ctime")))
                  | FormatGnu =>
                      (Option.map instantOfSec (parseOptionalNumeric (blk, 345, 12, "atime")),
                       Option.map instantOfSec (parseOptionalNumeric (blk, 357, 12, "ctime")))
                  | _ => (NONE, NONE)
                val (oldSp, oldExt, oldReal) =
                  if entryType = TypeGnuSparse then
                    let
                      fun collect4 (k, acc) =
                        if k >= 4 then List.rev acc
                        else
                          case parseSparsePair (blk, 386 + k * 24) of
                            NONE => collect4 (k + 1, acc)
                          | SOME e => collect4 (k + 1, e :: acc)
                      val ext = Word8Vector.sub (blk, 482) <> 0w0
                      val rsz = parseNonNegNumeric (blk, 483, 12, "realsize")
                    in
                      (collect4 (0, []), ext, SOME rsz)
                    end
                  else ([], false, NONE)
                val (logSize, physSize) =
                  if hasPayloadData entryType then
                    (case oldReal of SOME rs => (rs, rawSize) | NONE => (rawSize, rawSize))
                  else (IntInf.fromInt 0, IntInf.fromInt 0)
                val hdr : header = {
                  format = fmt,
                  entryType = entryType,
                  name = fullName,
                  linkName = linkName,
                  mode = modeW,
                  uid = uid,
                  gid = gid,
                  uname = uname,
                  gname = gname,
                  size = logSize,
                  physicalSize = physSize,
                  mtime = instantOfSec mtimeSec,
                  atime = atimeOpt,
                  ctime = ctimeOpt,
                  devMajor = devMajor,
                  devMinor = devMinor,
                  sparseMap = NONE,
                  xattrs = [],
                  paxRecords = []
                }
              in
                EntryBlock {
                  header = hdr,
                  oldGnuSparse = oldSp,
                  oldGnuSparseExtended = oldExt,
                  oldGnuRealSize = oldReal
                }
              end
        end
    end

  (* ---- PAX Extended Header Codec ---- *)

  fun parsePaxRecords {data : Word8Vector.vector, maxRecords : int} : (string * string) list =
    let
      val n = Word8Vector.length data
      fun parseAt (pos, count, acc) =
        if pos >= n then List.rev acc
        else if count >= maxRecords then
          fail ("HeaderLimitExceeded", "PAX record count exceeds maxPaxRecords")
        else
          let
            fun scanDigits (i, valAcc, any) =
              if i >= n then fail ("CorruptPax", "truncated PAX record length")
              else
                let val c = Word8.toInt (Word8Vector.sub (data, i))
                in
                  if c = 32 then
                    if not any then fail ("CorruptPax", "missing PAX record length")
                    else (valAcc, i + 1)
                  else if c >= 48 andalso c <= 57 then
                    let
                      val () = if not any andalso c = 48 then fail ("CorruptPax", "leading zero in PAX record length") else ()
                      val next = valAcc * 10 + (c - 48)
                      val () = if next > n - pos then fail ("CorruptPax", "PAX record length exceeds payload") else ()
                    in
                      scanDigits (i + 1, next, true)
                    end
                  else fail ("CorruptPax", "invalid character in PAX record length")
                end
            val (recLen, kvStart) = scanDigits (pos, 0, false)
            val recEnd = pos + recLen
            val () =
              if kvStart >= recEnd orelse recEnd > n then
                fail ("CorruptPax", "PAX record length out of bounds")
              else if Word8Vector.sub (data, recEnd - 1) <> 0wx0A then
                fail ("CorruptPax", "PAX record missing trailing newline")
              else ()
            fun findEq i =
              if i >= recEnd - 1 then fail ("CorruptPax", "PAX record missing '=' delimiter")
              else if Word8Vector.sub (data, i) = 0wx3D then i
              else findEq (i + 1)
            val eqPos = findEq kvStart
            val () = if eqPos = kvStart then fail ("CorruptPax", "empty PAX record key") else ()
            val k = sliceStr (data, kvStart, eqPos - kvStart)
            val v = sliceStr (data, eqPos + 1, (recEnd - 1) - (eqPos + 1))
          in
            parseAt (recEnd, count + 1, (k, v) :: acc)
          end
    in
      parseAt (0, 0, [])
    end

  fun encodeOnePaxRecord (k : string, v : string) : string =
    let
      val kLen = String.size k
      val () =
        if kLen = 0 then fail ("CorruptPax", "empty PAX record key")
        else
          let
            fun checkKey i =
              if i >= kLen then ()
              else
                let val c = String.sub (k, i)
                in
                  if c = #"=" orelse c = #"\n" orelse c = #"\000" then
                    fail ("CorruptPax", "illegal character in PAX record key: " ^ k)
                  else checkKey (i + 1)
                end
          in
            checkKey 0
          end
      val body = " " ^ k ^ "=" ^ v ^ "\n"
      val bodyLen = String.size body
      fun fixLen guess =
        let
          val s = Int.toString guess
          val total = String.size s + bodyLen
        in
          if total = guess then s ^ body else fixLen total
        end
    in
      fixLen (bodyLen + 1)
    end

  fun encodePaxRecords (recs : (string * string) list) : Word8Vector.vector =
    Byte.stringToBytes (String.concat (List.map encodeOnePaxRecord recs))

  (* ---- PAX Nanosecond Timestamps ---- *)

  fun parsePaxTimestamp (s : string) : DateTime.instant option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          fun findDot i =
            if i >= n then NONE
            else if String.sub (s, i) = #"." then SOME i
            else findDot (i + 1)
          fun parseUnsignedInt (a, b) =
            if a >= b then NONE
            else
              let
                fun go (i, acc) =
                  if i >= b then SOME acc
                  else
                    let val c = Char.ord (String.sub (s, i))
                    in
                      if c >= 48 andalso c <= 57 then
                        go (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (c - 48)))
                      else NONE
                    end
              in go (a, IntInf.fromInt 0) end
          fun parseNanos (a, b) =
            if a >= b then NONE
            else
              let
                fun go (i, digits, acc) =
                  if i >= b then
                    let
                      fun pad (d, v) = if d >= 9 then v else pad (d + 1, v * 10)
                    in SOME (pad (digits, acc)) end
                  else
                    let val c = Char.ord (String.sub (s, i))
                    in
                      if c >= 48 andalso c <= 57 then
                        if digits < 9 then go (i + 1, digits + 1, acc * 10 + (c - 48))
                        else go (i + 1, digits, acc)
                      else NONE
                    end
              in go (a, 0, 0) end
        in
          case findDot start of
            NONE =>
              (case parseUnsignedInt (start, n) of
                 NONE => NONE
               | SOME secAbs =>
                   let val sec = if neg then IntInf.~ secAbs else secAbs
                   in SOME (DateTime.instantFromEpochSeconds (sec, 0)) handle _ => NONE end)
          | SOME dot =>
              (case (parseUnsignedInt (start, dot), parseNanos (dot + 1, n)) of
                 (SOME secAbs, SOME ns) =>
                   let
                     val (sec, nanos) =
                       if not neg then (secAbs, ns)
                       else if ns = 0 then (IntInf.~ secAbs, 0)
                       else (IntInf.- (IntInf.~ secAbs, IntInf.fromInt 1), 1000000000 - ns)
                   in
                     SOME (DateTime.instantFromEpochSeconds (sec, nanos)) handle _ => NONE
                   end
               | _ => NONE)
        end
    end

  fun formatPaxTimestamp (inst : DateTime.instant) : string =
    let
      val (sec, ns) = DateTime.instantToEpochSeconds inst
      fun fmt9 k =
        let
          val s = Int.toString k
          val pad = String.implode (List.tabulate (9 - String.size s, fn _ => #"0")) ^ s
          fun trim i =
            if i > 0 andalso String.sub (pad, i) = #"0" then trim (i - 1)
            else String.substring (pad, 0, i + 1)
        in
          trim 8
        end
    in
      if ns = 0 then
        if IntInf.< (sec, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ sec)
        else IntInf.toString sec
      else if IntInf.>= (sec, IntInf.fromInt 0) then
        IntInf.toString sec ^ "." ^ fmt9 ns
      else
        let
          val negSec = IntInf.~ (IntInf.+ (sec, IntInf.fromInt 1))
          val negNs = 1000000000 - ns
        in
          "-" ^ IntInf.toString negSec ^ "." ^ fmt9 negNs
        end
    end

  (* ---- LIBARCHIVE.xattr URL-unescape + Base64 Helpers ---- *)

  fun hexVal c =
    let val o1 = Char.ord c
    in
      if o1 >= 48 andalso o1 <= 57 then SOME (o1 - 48)
      else if o1 >= 65 andalso o1 <= 70 then SOME (o1 - 55)
      else if o1 >= 97 andalso o1 <= 102 then SOME (o1 - 87)
      else NONE
    end

  fun urlDecode (s : string) : string =
    let
      val n = String.size s
      val out = ByteBuf.new n
      fun go i =
        if i >= n then ()
        else if String.sub (s, i) = #"%" andalso i + 2 < n then
          case (hexVal (String.sub (s, i + 1)), hexVal (String.sub (s, i + 2))) of
            (SOME hi, SOME lo) => (ByteBuf.pushIntByte (out, hi * 16 + lo); go (i + 3))
          | _ => (ByteBuf.pushByte (out, Word8.fromInt (Char.ord (String.sub (s, i)))); go (i + 1))
        else
          (ByteBuf.pushByte (out, Word8.fromInt (Char.ord (String.sub (s, i)))); go (i + 1))
    in
      go 0;
      Byte.bytesToString (ByteBuf.toVector out)
    end

  (* ---- Sparse Validation & PAX 1.0 Map Prefix Codec ---- *)

  fun validateSparseMap {
        entries : sparse_entry list,
        realSize : IntInf.int,
        physicalSize : IntInf.int,
        maxEntries : int
      } : unit =
    let
      val () =
        if IntInf.< (realSize, IntInf.fromInt 0) orelse IntInf.< (physicalSize, IntInf.fromInt 0) then
          fail ("CorruptSparse", "negative sparse file size")
        else ()
      fun go ([], _, count, sumLen) =
            if IntInf.> (sumLen, physicalSize) then
              fail ("CorruptSparse", "sparse map data length exceeds physical archive size")
            else if count > maxEntries then
              fail ("HeaderLimitExceeded", "sparse entry count exceeds maxSparseEntries")
            else ()
        | go ({offset, length} :: rest, prevEnd, count, sumLen) =
            if count + 1 > maxEntries then
              fail ("HeaderLimitExceeded", "sparse entry count exceeds maxSparseEntries")
            else if IntInf.< (offset, IntInf.fromInt 0) orelse IntInf.< (length, IntInf.fromInt 0) then
              fail ("CorruptSparse", "negative sparse offset or length")
            else if IntInf.< (offset, prevEnd) then
              fail ("CorruptSparse", "overlapping or non-monotonic sparse entries")
            else
              let val endPos = IntInf.+ (offset, length)
              in
                if IntInf.> (endPos, realSize) then
                  fail ("CorruptSparse", "sparse entry extends past logical file size")
                else
                  go (rest, endPos, count + 1, IntInf.+ (sumLen, length))
              end
    in
      go (entries, IntInf.fromInt 0, 0, IntInf.fromInt 0)
    end

  fun encodePaxSparse10Prefix (entries : sparse_entry list) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () = ByteBuf.pushString (buf, Int.toString (List.length entries) ^ "\n")
      val () =
        List.app (fn {offset, length} =>
          (ByteBuf.pushString (buf, IntInf.toString offset ^ "\n");
           ByteBuf.pushString (buf, IntInf.toString length ^ "\n"))) entries
      val rawLen = ByteBuf.length buf
      val padded = ((rawLen + 511) div 512) * 512
      val () = ByteBuf.pushZeros (buf, padded - rawLen)
    in
      ByteBuf.toVector buf
    end

  fun parseNonNegDec (s : string, what : string) : IntInf.int =
    let
      val n = String.size s
      val () = if n = 0 then fail ("CorruptSparse", "empty decimal integer in " ^ what) else ()
      fun go (i, acc) =
        if i >= n then acc
        else
          let val c = Char.ord (String.sub (s, i))
          in
            if c >= 48 andalso c <= 57 then
              go (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (c - 48)))
            else fail ("CorruptSparse", "invalid decimal integer in " ^ what)
          end
    in
      go (0, IntInf.fromInt 0)
    end

  fun parsePaxSparse10Prefix {data : Word8Vector.vector, maxEntries : int} : sparse_entry list * int =
    let
      val n = Word8Vector.length data
      fun readLine pos =
        let
          fun findNl i =
            if i >= n then fail ("CorruptSparse", "truncated PAX 1.0 sparse map")
            else if Word8Vector.sub (data, i) = 0wx0A then i
            else findNl (i + 1)
          val nl = findNl pos
        in
          (sliceStr (data, pos, nl - pos), nl + 1)
        end
      fun readNonComment pos =
        let val (line, next) = readLine pos
        in if String.isPrefix "#" line then readNonComment next else (line, next) end
      val (cntStr, p1) = readNonComment 0
      val cntInf = parseNonNegDec (cntStr, "PAX 1.0 sparse count")
      val () =
        if IntInf.> (cntInf, IntInf.fromInt maxEntries) then
          fail ("HeaderLimitExceeded", "PAX 1.0 sparse count exceeds maxSparseEntries")
        else ()
      val cnt = IntInf.toInt cntInf
      fun readPairs (k, pos, acc) =
        if k >= cnt then (List.rev acc, pos)
        else
          let
            val (offS, pA) = readLine pos
            val (lenS, pB) = readLine pA
            val e = {
              offset = parseNonNegDec (offS, "PAX 1.0 sparse offset"),
              length = parseNonNegDec (lenS, "PAX 1.0 sparse length")
            }
          in
            readPairs (k + 1, pB, e :: acc)
          end
      val (entries, rawEnd) = readPairs (0, p1, [])
      val paddedEnd = ((rawEnd + 511) div 512) * 512
      val () =
        if paddedEnd > n then fail ("CorruptSparse", "truncated PAX 1.0 sparse map padding")
        else ()
    in
      (entries, paddedEnd)
    end

  fun parseSignedDecOpt (s : string) : IntInf.int option =
    let val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            if String.sub (s, 0) = #"-" then (true, 1)
            else if String.sub (s, 0) = #"+" then (false, 1)
            else (false, 0)
          fun go (i, acc) =
            if i >= n then SOME (if neg then IntInf.~ acc else acc)
            else
              let val c = Char.ord (String.sub (s, i))
              in
                if c >= 48 andalso c <= 57 then
                  go (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (c - 48)))
                else NONE
              end
        in
          if start >= n then NONE else go (start, IntInf.fromInt 0)
        end
    end

  fun parsePaxSparse01Map (s : string, maxEntries : int) : sparse_entry list =
    if s = "" then []
    else
      let
        val fields = String.fields (fn c => c = #",") s
        fun pairUp ([], _, acc) = List.rev acc
          | pairUp ([_], _, _) = fail ("CorruptSparse", "odd number of entries in GNU.sparse.map")
          | pairUp (oS :: lS :: rest, cnt, acc) =
              if cnt + 1 > maxEntries then
                fail ("HeaderLimitExceeded", "GNU.sparse.map exceeds maxSparseEntries")
              else
                pairUp (rest, cnt + 1,
                        {offset = parseNonNegDec (oS, "GNU.sparse.map offset"),
                         length = parseNonNegDec (lS, "GNU.sparse.map length")} :: acc)
      in
        pairUp (fields, 0, [])
      end

  fun applyMetadata {
        base : header,
        globalPax : (string * string) list,
        localPax : (string * string) list,
        longName : string option,
        longLink : string option,
        oldGnuSparse : sparse_entry list,
        oldGnuRealSize : IntInf.int option,
        maxSparseEntries : int
      } : header * {isPaxSparse10 : bool} =
    let
      (* Merge globalPax + localPax; empty value clears an earlier override; preserve repeated GNU.sparse.offset/numbytes! *)
      val hasAnyPax = not (null globalPax) orelse not (null localPax)

      (* Extract repeated GNU.sparse.offset / GNU.sparse.numbytes pairs (PAX 0.0) in exact order. *)
      fun collectSparse00 (recs, offs, lens) =
        case recs of
          [] => (List.rev offs, List.rev lens)
        | ("GNU.sparse.offset", v) :: rest =>
            collectSparse00 (rest, parseNonNegDec (v, "GNU.sparse.offset") :: offs, lens)
        | ("GNU.sparse.numbytes", v) :: rest =>
            collectSparse00 (rest, offs, parseNonNegDec (v, "GNU.sparse.numbytes") :: lens)
        | _ :: rest => collectSparse00 (rest, offs, lens)

      val (sp00Offs, sp00Lens) = collectSparse00 (localPax, [], [])
      val sparse00List =
        if null sp00Offs andalso null sp00Lens then NONE
        else if List.length sp00Offs <> List.length sp00Lens then
          fail ("CorruptSparse", "mismatched GNU.sparse.offset / GNU.sparse.numbytes counts")
        else
          SOME (ListPair.map (fn (o1, l1) => {offset = o1, length = l1}) (sp00Offs, sp00Lens))

      val schilyPrefix = "SCHILY.xattr."
      val libarchPrefix = "LIBARCHIVE.xattr."
      fun preservesEmptyKey (k : string) : bool =
        k = "GNU.sparse.map" orelse
        String.isPrefix schilyPrefix k orelse
        String.isPrefix libarchPrefix k

      (* Build merged key->value map in O(R log R) using StringMap (later entries win;
         empty string clears standard POSIX/global keys while preserving empty xattrs
         and empty GNU.sparse.map). *)
      fun mergeRecs ([], seq, m) = (seq, m)
        | mergeRecs ((k, v) :: rest, seq, m) =
            if v = "" andalso not (preservesEmptyKey k) then
              mergeRecs (rest, seq, StringMap.remove (m, k))
            else
              mergeRecs (rest, seq + 1, StringMap.insert (m, k, (seq, v)))
      val (seq1, m1) = mergeRecs (globalPax, 0, StringMap.empty)
      val (_, mergedMap) = mergeRecs (localPax, seq1, m1)
      val merged =
        List.map (fn (k, (_, v)) => (k, v))
          (ListSort.sort (fn ((_, (s1, _)), (_, (s2, _))) => Int.compare (s1, s2))
            (StringMap.toList mergedMap))

      fun findKey k =
        case StringMap.find (mergedMap, k) of
          SOME (_, v) => SOME v
        | NONE => NONE

      val name0 = case longName of SOME s => s | NONE => #name base
      val link0 = case longLink of SOME s => s | NONE => #linkName base

      val name1 =
        case findKey "GNU.sparse.name" of
          SOME s => s
        | NONE => (case findKey "path" of SOME s => s | NONE => name0)
      val link1 =
        case findKey "linkpath" of
          SOME s => s
        | NONE => link0

      val uid1 =
        case findKey "uid" of
          NONE => #uid base
        | SOME s =>
            (case parseSignedDecOpt s of
               SOME v => v
             | NONE => fail ("CorruptPax", "invalid PAX uid"))
      val gid1 =
        case findKey "gid" of
          NONE => #gid base
        | SOME s =>
            (case parseSignedDecOpt s of
               SOME v => v
             | NONE => fail ("CorruptPax", "invalid PAX gid"))
      val uname1 = case findKey "uname" of SOME s => s | NONE => #uname base
      val gname1 = case findKey "gname" of SOME s => s | NONE => #gname base

      val mtime1 =
        case findKey "mtime" of
          NONE => #mtime base
        | SOME s =>
            (case parsePaxTimestamp s of
               SOME t => t
             | NONE => fail ("CorruptPax", "invalid PAX mtime"))
      val atime1 =
        case findKey "atime" of
          NONE => #atime base
        | SOME s =>
            (case parsePaxTimestamp s of
               SOME t => SOME t
             | NONE => fail ("CorruptPax", "invalid PAX atime"))
      val ctime1 =
        case findKey "ctime" of
          NONE => #ctime base
        | SOME s =>
            (case parsePaxTimestamp s of
               SOME t => SOME t
             | NONE => fail ("CorruptPax", "invalid PAX ctime"))

      val paxPhysSize =
        case findKey "size" of
          NONE => #physicalSize base
        | SOME s =>
            let val sz = parseNonNegDec (s, "PAX size")
            in if hasPayloadData (#entryType base) then sz else IntInf.fromInt 0 end

      val spMajor = findKey "GNU.sparse.major"
      val spMinor = findKey "GNU.sparse.minor"
      val isPax10 = spMajor = SOME "1" andalso spMinor = SOME "0"
      val () =
        case (spMajor, spMinor) of
          (NONE, NONE) => ()
        | (SOME "0", SOME "0") => ()
        | (SOME "0", SOME "1") => ()
        | (SOME "1", SOME "0") => ()
        | (SOME maj, minOpt) =>
            fail ("UnsupportedFeature",
                  "unsupported GNU sparse PAX version " ^ maj ^ "." ^ Option.getOpt (minOpt, "?"))
        | (NONE, SOME min) =>
            fail ("CorruptSparse", "GNU.sparse.minor=" ^ min ^ " without GNU.sparse.major")

      val (realSize1, sparseMap1) =
        if isPax10 then
          let
            val rs =
              case findKey "GNU.sparse.realsize" of
                SOME s => parseNonNegDec (s, "GNU.sparse.realsize")
              | NONE => fail ("CorruptSparse", "PAX 1.0 sparse entry missing GNU.sparse.realsize")
          in
            (rs, SOME [])
          end
        else
          case findKey "GNU.sparse.map" of
            SOME mapStr =>
              let
                val rs =
                  case findKey "GNU.sparse.size" of
                    SOME s => parseNonNegDec (s, "GNU.sparse.size")
                  | NONE => fail ("CorruptSparse", "PAX 0.1 sparse entry missing GNU.sparse.size")
                val sp = parsePaxSparse01Map (mapStr, maxSparseEntries)
                val () = validateSparseMap {
                  entries = sp, realSize = rs, physicalSize = paxPhysSize, maxEntries = maxSparseEntries
                }
              in
                (rs, SOME sp)
              end
          | NONE =>
              (case sparse00List of
                 SOME sp =>
                   let
                     val rs =
                       case findKey "GNU.sparse.size" of
                         SOME s => parseNonNegDec (s, "GNU.sparse.size")
                       | NONE => fail ("CorruptSparse", "PAX 0.0 sparse entry missing GNU.sparse.size")
                     val () = validateSparseMap {
                       entries = sp, realSize = rs, physicalSize = paxPhysSize, maxEntries = maxSparseEntries
                     }
                   in
                     (rs, SOME sp)
                   end
               | NONE =>
                   (case oldGnuRealSize of
                      SOME rs =>
                        let
                          val () = validateSparseMap {
                            entries = oldGnuSparse, realSize = rs, physicalSize = paxPhysSize,
                            maxEntries = maxSparseEntries
                          }
                        in
                          (rs, SOME oldGnuSparse)
                        end
                    | NONE => (paxPhysSize, NONE)))

      val xattrs =
        List.mapPartial (fn (k, v) =>
          if String.isPrefix schilyPrefix k then
            SOME (String.extract (k, String.size schilyPrefix, NONE), Byte.stringToBytes v)
          else if String.isPrefix libarchPrefix k then
            let
              val rawKey = urlDecode (String.extract (k, String.size libarchPrefix, NONE))
              val rawVal =
                case Base64.decodeWith Base64.standardLenient v of
                  SOME bv => bv
                | NONE => Byte.stringToBytes v
            in
              SOME (rawKey, rawVal)
            end
          else NONE) merged

      val stdKeys = [
        "path", "linkpath", "size", "uid", "gid", "uname", "gname",
        "mtime", "atime", "ctime",
        "GNU.sparse.major", "GNU.sparse.minor", "GNU.sparse.name",
        "GNU.sparse.realsize", "GNU.sparse.size", "GNU.sparse.map",
        "GNU.sparse.offset", "GNU.sparse.numbytes", "GNU.sparse.numblocks"
      ]
      val extraPax =
        List.filter (fn (k, _) =>
          not (List.exists (fn sk => sk = k) stdKeys) andalso
          not (String.isPrefix schilyPrefix k) andalso
          not (String.isPrefix libarchPrefix k)) merged

      val fmt1 =
        if hasAnyPax then FormatPax
        else if Option.isSome longName orelse Option.isSome longLink then FormatGnu
        else #format base

      val hdr1 : header = {
        format = fmt1,
        entryType = #entryType base,
        name = name1,
        linkName = link1,
        mode = #mode base,
        uid = uid1,
        gid = gid1,
        uname = uname1,
        gname = gname1,
        size = realSize1,
        physicalSize = paxPhysSize,
        mtime = mtime1,
        atime = atime1,
        ctime = ctime1,
        devMajor = #devMajor base,
        devMinor = #devMinor base,
        sparseMap = sparseMap1,
        xattrs = xattrs,
        paxRecords = extraPax
      }
    in
      (hdr1, {isPaxSparse10 = isPax10})
    end

  (* ---- Encoding 512-byte Header Blocks ---- *)

  val maxOctal7 : IntInf.int = IntInf.fromInt 2097151 (* 0o7777777 *)
  val maxOctal11 : IntInf.int = IntInf.<< (IntInf.fromInt 1, 0w33) - IntInf.fromInt 1 (* 8 GiB - 1 *)

  fun isPureAscii (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else
          let val c = Char.ord (String.sub (s, i))
          in if c > 0 andalso c < 128 then go (i + 1) else false end
    in
      go 0
    end

  fun putStr (arr : Word8Array.array, off : int, maxLen : int, s : string) : unit =
    let
      val n = Int.min (maxLen, String.size s)
      fun go i =
        if i >= n then ()
        else (Word8Array.update (arr, off + i, Word8.fromInt (Char.ord (String.sub (s, i)))); go (i + 1))
    in
      go 0
    end

  fun putOctal (arr : Word8Array.array, off : int, width : int, v : IntInf.int) : unit =
    let
      val digits = width - 1
      val clamped = if IntInf.< (v, IntInf.fromInt 0) then IntInf.fromInt 0 else v
      fun fill (i, rem) =
        if i < 0 then ()
        else
          let
            val d = IntInf.toInt (IntInf.mod (rem, IntInf.fromInt 8))
          in
            Word8Array.update (arr, off + i, Word8.fromInt (48 + d));
            fill (i - 1, IntInf.div (rem, IntInf.fromInt 8))
          end
    in
      fill (digits - 1, clamped);
      Word8Array.update (arr, off + digits, 0w0)
    end

  fun putGnuNumeric (arr : Word8Array.array, off : int, width : int, v : IntInf.int) : unit =
    let
      val maxOct = IntInf.- (IntInf.<< (IntInf.fromInt 1, Word.fromInt ((width - 1) * 3)), IntInf.fromInt 1)
      val limit256 = IntInf.<< (IntInf.fromInt 1, Word.fromInt (width * 8 - 2))
      val maxPos256 = IntInf.- (limit256, IntInf.fromInt 1)
      val minNeg256 = IntInf.~ limit256
    in
      if IntInf.>= (v, IntInf.fromInt 0) andalso IntInf.<= (v, maxOct) then
        putOctal (arr, off, width, v)
      else if IntInf.> (v, maxPos256) orelse IntInf.< (v, minNeg256) then
        fail ("UnsupportedFeature", "GNU base-256 integer out of range for field width")
      else if IntInf.>= (v, IntInf.fromInt 0) then
        (* Positive base-256 *)
        let
          fun fill (i, rem) =
            if i = 0 then
              let val top = IntInf.toInt (IntInf.mod (rem, IntInf.fromInt 64))
              in Word8Array.update (arr, off, Word8.fromInt (128 + top)) end
            else
              (Word8Array.update (arr, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (rem, IntInf.fromInt 256))));
               fill (i - 1, IntInf.div (rem, IntInf.fromInt 256)))
        in
          fill (width - 1, v)
        end
      else
        (* Negative 2's complement base-256 *)
        let
          val twoPow = IntInf.<< (IntInf.fromInt 1, Word.fromInt (width * 8))
          val enc = IntInf.+ (twoPow, v)
          fun fill (i, rem) =
            if i < 0 then ()
            else
              (Word8Array.update (arr, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (rem, IntInf.fromInt 256))));
               fill (i - 1, IntInf.div (rem, IntInf.fromInt 256)))
        in
          fill (width - 1, enc)
        end
    end

  fun finalizeBlockChecksum (arr : Word8Array.array) : Word8Vector.vector =
    let
      fun setSpaces i = if i >= 156 then () else (Word8Array.update (arr, i, 0wx20); setSpaces (i + 1))
      val () = setSpaces 148
      fun sum (i, acc) =
        if i >= 512 then acc
        else sum (i + 1, acc + Word8.toInt (Word8Array.sub (arr, i)))
      val chk = sum (0, 0)
      val () = putOctal (arr, 148, 7, IntInf.fromInt chk)
      val () = Word8Array.update (arr, 155, 0wx20)
    in
      Word8Array.vector arr
    end

  fun splitUstarPath (maxPrefix : int) (name : string) : (string * string) option =
    if String.size name <= 100 then SOME ("", name)
    else
      let
        val n = String.size name
        fun search i =
          if i <= 0 then NONE
          else if String.sub (name, i) = #"/" then
            let
              val prefLen = i
              val restLen = n - i - 1
            in
              if prefLen <= maxPrefix andalso restLen >= 1 andalso restLen <= 100 then
                SOME (String.substring (name, 0, prefLen), String.extract (name, i + 1, NONE))
              else search (i - 1)
            end
          else search (i - 1)
      in
        search (Int.min (maxPrefix, n - 2))
      end

  fun makeAuxBlock (tflag : char, name : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val arr = Word8Array.array (512, 0w0)
      val pLen = Word8Vector.length payload
      val () = putStr (arr, 0, 100, name)
      val () = putOctal (arr, 100, 8, IntInf.fromInt 420) (* 0o644 *)
      val () = putOctal (arr, 108, 8, IntInf.fromInt 0)
      val () = putOctal (arr, 116, 8, IntInf.fromInt 0)
      val () = putOctal (arr, 124, 12, IntInf.fromInt pLen)
      val () = putOctal (arr, 136, 12, IntInf.fromInt 0)
      val () = Word8Array.update (arr, 156, Word8.fromInt (Char.ord tflag))
      val () =
        if tflag = #"L" orelse tflag = #"K" then
          (putStr (arr, 257, 6, "ustar ");
           putStr (arr, 263, 2, " \000"))
        else
          (putStr (arr, 257, 6, "ustar\000");
           putStr (arr, 263, 2, "00"))
      val hdrVec = finalizeBlockChecksum arr
      val padded = ((pLen + 511) div 512) * 512
      val padVec = Word8Vector.tabulate (padded - pLen, fn _ => 0w0)
    in
      Word8Vector.concat [hdrVec, payload, padVec]
    end

  fun truncateAscii (maxLen : int) (s : string) : string =
    let
      val n = Int.min (maxLen, String.size s)
      fun okChar c =
        let val o1 = Char.ord c
        in if o1 >= 32 andalso o1 < 127 then c else #"_" end
    in
      String.implode (List.tabulate (n, fn i => okChar (String.sub (s, i))))
    end

  fun encodeHeaderBlocks {format : format, header : header} : Word8Vector.vector =
    let
      val (mSec, mNs) = DateTime.instantToEpochSeconds (#mtime header)
      val payloadSize = if hasPayloadData (#entryType header) then #physicalSize header else IntInf.fromInt 0
      val () =
        if IntInf.< (payloadSize, IntInf.fromInt 0) then
          fail ("CorruptHeader", "cannot encode negative TAR entry size")
        else ()
    in
      case format of
        FormatV7 =>
          let
            val () =
              if String.size (#name header) > 100 then
                fail ("UnsupportedFeature", "V7 TAR name exceeds 100 bytes")
              else if String.size (#linkName header) > 100 then
                fail ("UnsupportedFeature", "V7 TAR linkname exceeds 100 bytes")
              else if IntInf.> (payloadSize, maxOctal11) then
                fail ("UnsupportedFeature", "V7 TAR size exceeds 8 GiB")
              else if IntInf.< (#uid header, IntInf.fromInt 0) orelse IntInf.> (#uid header, maxOctal7) then
                fail ("UnsupportedFeature", "V7 TAR uid out of octal range")
              else if IntInf.< (#gid header, IntInf.fromInt 0) orelse IntInf.> (#gid header, maxOctal7) then
                fail ("UnsupportedFeature", "V7 TAR gid out of octal range")
              else if IntInf.< (mSec, IntInf.fromInt 0) orelse IntInf.> (mSec, maxOctal11) then
                fail ("UnsupportedFeature", "V7 TAR mtime out of octal range")
              else ()
            val arr = Word8Array.array (512, 0w0)
            val () = putStr (arr, 0, 100, #name header)
            val () = putOctal (arr, 100, 8, Word32.toLargeInt (Word32.andb (#mode header, 0wx0FFF)))
            val () = putOctal (arr, 108, 8, #uid header)
            val () = putOctal (arr, 116, 8, #gid header)
            val () = putOctal (arr, 124, 12, payloadSize)
            val () = putOctal (arr, 136, 12, mSec)
            val tf =
              case #entryType header of
                TypeRegular => #"\000"
              | t => entryTypeChar t
            val () = Word8Array.update (arr, 156, Word8.fromInt (Char.ord tf))
            val () = putStr (arr, 157, 100, #linkName header)
          in
            finalizeBlockChecksum arr
          end
      | FormatUstar =>
          let
            val (pref, baseN) =
              case splitUstarPath 155 (#name header) of
                SOME p => p
              | NONE => fail ("UnsupportedFeature", "USTAR path cannot be split into 155+100 bytes")
            val () =
              if String.size (#linkName header) > 100 then
                fail ("UnsupportedFeature", "USTAR linkname exceeds 100 bytes")
              else if IntInf.> (payloadSize, maxOctal11) then
                fail ("UnsupportedFeature", "USTAR size exceeds 8 GiB")
              else if IntInf.< (#uid header, IntInf.fromInt 0) orelse IntInf.> (#uid header, maxOctal7) then
                fail ("UnsupportedFeature", "USTAR uid out of octal range")
              else if IntInf.< (#gid header, IntInf.fromInt 0) orelse IntInf.> (#gid header, maxOctal7) then
                fail ("UnsupportedFeature", "USTAR gid out of octal range")
              else if IntInf.< (mSec, IntInf.fromInt 0) orelse IntInf.> (mSec, maxOctal11) then
                fail ("UnsupportedFeature", "USTAR mtime out of octal range")
              else if IntInf.< (#devMajor header, IntInf.fromInt 0) orelse IntInf.> (#devMajor header, maxOctal7) then
                fail ("UnsupportedFeature", "USTAR devmajor out of octal range")
              else if IntInf.< (#devMinor header, IntInf.fromInt 0) orelse IntInf.> (#devMinor header, maxOctal7) then
                fail ("UnsupportedFeature", "USTAR devminor out of octal range")
              else ()
            val arr = Word8Array.array (512, 0w0)
            val () = putStr (arr, 0, 100, baseN)
            val () = putOctal (arr, 100, 8, Word32.toLargeInt (Word32.andb (#mode header, 0wx0FFF)))
            val () = putOctal (arr, 108, 8, #uid header)
            val () = putOctal (arr, 116, 8, #gid header)
            val () = putOctal (arr, 124, 12, payloadSize)
            val () = putOctal (arr, 136, 12, mSec)
            val () = Word8Array.update (arr, 156, Word8.fromInt (Char.ord (entryTypeChar (#entryType header))))
            val () = putStr (arr, 157, 100, #linkName header)
            val () = putStr (arr, 257, 6, "ustar\000")
            val () = putStr (arr, 263, 2, "00")
            val () = putStr (arr, 265, 32, #uname header)
            val () = putStr (arr, 297, 32, #gname header)
            val () = putOctal (arr, 329, 8, #devMajor header)
            val () = putOctal (arr, 337, 8, #devMinor header)
            val () = putStr (arr, 345, 155, pref)
          in
            finalizeBlockChecksum arr
          end
      | FormatOldGnu => encodeHeaderBlocks {format = FormatGnu, header = header}
      | FormatGnu =>
          let
            val parts = ref ([] : Word8Vector.vector list)
            val () =
              if String.size (#name header) > 100 then
                let val p = Byte.stringToBytes (#name header ^ "\000")
                in parts := makeAuxBlock (#"L", "././@LongLink", p) :: !parts end
              else ()
            val () =
              if String.size (#linkName header) > 100 then
                let val p = Byte.stringToBytes (#linkName header ^ "\000")
                in parts := makeAuxBlock (#"K", "././@LongLink", p) :: !parts end
              else ()
            val arr = Word8Array.array (512, 0w0)
            val () = putStr (arr, 0, 100, #name header)
            val () = putGnuNumeric (arr, 100, 8, Word32.toLargeInt (Word32.andb (#mode header, 0wx0FFF)))
            val () = putGnuNumeric (arr, 108, 8, #uid header)
            val () = putGnuNumeric (arr, 116, 8, #gid header)
            val () = putGnuNumeric (arr, 124, 12, payloadSize)
            val () = putGnuNumeric (arr, 136, 12, mSec)
            val () = Word8Array.update (arr, 156, Word8.fromInt (Char.ord (entryTypeChar (#entryType header))))
            val () = putStr (arr, 157, 100, #linkName header)
            val () = putStr (arr, 257, 6, "ustar ")
            val () = putStr (arr, 263, 2, " \000")
            val () = putStr (arr, 265, 32, #uname header)
            val () = putStr (arr, 297, 32, #gname header)
            val () = putGnuNumeric (arr, 329, 8, #devMajor header)
            val () = putGnuNumeric (arr, 337, 8, #devMinor header)
            val baseBlk = finalizeBlockChecksum arr
          in
            Word8Vector.concat (List.rev (baseBlk :: !parts))
          end
      | FormatStar => encodeHeaderBlocks {format = FormatPax, header = header}
      | FormatPax =>
          let
            val pax = ref ([] : (string * string) list)
            fun addPax (k, v) = pax := (k, v) :: !pax
            val isSparse = Option.isSome (#sparseMap header)
            val ustarSplit =
              if isPureAscii (#name header) then splitUstarPath 155 (#name header) else NONE
            val (pref, baseN) =
              case ustarSplit of
                SOME (p, b) => (p, b)
              | NONE =>
                  (if not isSparse then addPax ("path", #name header) else ();
                   ("", truncateAscii 100 (#name header)))
            val () =
              if isSparse then
                (addPax ("GNU.sparse.major", "1");
                 addPax ("GNU.sparse.minor", "0");
                 addPax ("GNU.sparse.name", #name header);
                 addPax ("GNU.sparse.realsize", IntInf.toString (#size header)))
              else ()
            val baseLink =
              if String.size (#linkName header) <= 100 andalso isPureAscii (#linkName header) then
                #linkName header
              else
                (addPax ("linkpath", #linkName header);
                 truncateAscii 100 (#linkName header))
            val baseUname =
              if String.size (#uname header) <= 32 andalso isPureAscii (#uname header) then #uname header
              else (addPax ("uname", #uname header); truncateAscii 32 (#uname header))
            val baseGname =
              if String.size (#gname header) <= 32 andalso isPureAscii (#gname header) then #gname header
              else (addPax ("gname", #gname header); truncateAscii 32 (#gname header))
            val baseUid =
              if IntInf.>= (#uid header, IntInf.fromInt 0) andalso IntInf.<= (#uid header, maxOctal7) then
                #uid header
              else (addPax ("uid", IntInf.toString (#uid header)); IntInf.fromInt 0)
            val baseGid =
              if IntInf.>= (#gid header, IntInf.fromInt 0) andalso IntInf.<= (#gid header, maxOctal7) then
                #gid header
              else (addPax ("gid", IntInf.toString (#gid header)); IntInf.fromInt 0)
            val baseSize =
              if IntInf.<= (payloadSize, maxOctal11) then payloadSize
              else (addPax ("size", IntInf.toString payloadSize); IntInf.fromInt 0)
            val baseMtime =
              if mNs = 0 andalso IntInf.>= (mSec, IntInf.fromInt 0) andalso IntInf.<= (mSec, maxOctal11) then
                mSec
              else
                (addPax ("mtime", formatPaxTimestamp (#mtime header));
                 if IntInf.< (mSec, IntInf.fromInt 0) orelse IntInf.> (mSec, maxOctal11) then IntInf.fromInt 0
                 else mSec)
            val () =
              case #atime header of
                SOME t => addPax ("atime", formatPaxTimestamp t)
              | NONE => ()
            val () =
              case #ctime header of
                SOME t => addPax ("ctime", formatPaxTimestamp t)
              | NONE => ()
            val () =
              List.app (fn (xk, xv) => addPax ("SCHILY.xattr." ^ xk, Byte.bytesToString xv)) (#xattrs header)
            val () =
              List.app (fn (pk, pv) => addPax (pk, pv)) (#paxRecords header)

            val arr = Word8Array.array (512, 0w0)
            val () = putStr (arr, 0, 100, baseN)
            val () = putOctal (arr, 100, 8, Word32.toLargeInt (Word32.andb (#mode header, 0wx0FFF)))
            val () = putOctal (arr, 108, 8, baseUid)
            val () = putOctal (arr, 116, 8, baseGid)
            val () = putOctal (arr, 124, 12, baseSize)
            val () = putOctal (arr, 136, 12, baseMtime)
            val tf =
              if isSparse then #"0"
              else entryTypeChar (#entryType header)
            val () = Word8Array.update (arr, 156, Word8.fromInt (Char.ord tf))
            val () = putStr (arr, 157, 100, baseLink)
            val () = putStr (arr, 257, 6, "ustar\000")
            val () = putStr (arr, 263, 2, "00")
            val () =
              if IntInf.< (#devMajor header, IntInf.fromInt 0) orelse IntInf.> (#devMajor header, maxOctal7) then
                fail ("UnsupportedFeature", "PAX devmajor out of octal range")
              else if IntInf.< (#devMinor header, IntInf.fromInt 0) orelse IntInf.> (#devMinor header, maxOctal7) then
                fail ("UnsupportedFeature", "PAX devminor out of octal range")
              else ()
            val () = putStr (arr, 265, 32, baseUname)
            val () = putStr (arr, 297, 32, baseGname)
            val () = putOctal (arr, 329, 8, #devMajor header)
            val () = putOctal (arr, 337, 8, #devMinor header)
            val () = putStr (arr, 345, 155, pref)
            val baseBlk = finalizeBlockChecksum arr
          in
            case List.rev (!pax) of
              [] => baseBlk
            | recs =>
                let
                  val paxPayload = encodePaxRecords recs
                  val paxHdrName = truncateAscii 100 ("PaxHeaders.0/" ^ baseN)
                  val paxBlk = makeAuxBlock (#"x", paxHdrName, paxPayload)
                in
                  Word8Vector.concat [paxBlk, baseBlk]
                end
          end
    end

  val endOfArchiveBlocks : Word8Vector.vector = Word8Vector.tabulate (1024, fn _ => 0w0)

  fun isRootDotPath (s : string) : bool =
    let
      val norm = ArchivePath.normalizeSeparators s
    in
      if norm = "" then false
      else
        let
          val parts = String.fields (fn c => c = #"/") norm
          fun check ([], sawDot) = sawDot
            | check (seg :: rest, sawDot) =
                if seg = "." then check (rest, true)
                else if seg = "" then check (rest, sawDot)
                else false
        in
          not (String.isPrefix "/" norm) andalso check (parts, false)
        end
    end
end
