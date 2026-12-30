(* LHA / LHarc / LArc / PMarc wire-format types, Header Levels 0-3 codecs,
   15 structured extended headers, Shift_JIS-safe path decoding, and Unix
   symlinks (docs/plans/lib/lha.md, M4).

   Implements: LHA_FORMAT *)
structure LhaFormat :> LHA_FORMAT =
struct
  datatype header_level = Level0 | Level1 | Level2 | Level3

  datatype method =
      Lh0 | Lh1 | Lh2 | Lh3 | Lh4 | Lh5 | Lh6 | Lh7 | Lhx | Lk7
    | Lhd | Lzs | Lz4 | Lz5 | Pm0 | Pm2
    | UnknownMethod of string

  datatype host_os =
      Generic | MsDos | Os2 | Os9 | Os68k | Os386 | Human68k | Unix
    | Cpm | Flex | MacOs | Runser | Java | Windows95 | WindowsNt
    | Amiga | Atari | Lhark
    | OtherOs of Word8.word

  datatype entry_kind = File | Directory | Symlink of string

  datatype ext_header =
      ExtCommonCrc of {crc16 : Word32.word, extra : Word8Vector.vector}
    | ExtFilename of Word8Vector.vector
    | ExtDirectory of Word8Vector.vector
    | ExtMultiDisc of Word8Vector.vector
    | ExtComment of Word8Vector.vector
    | ExtDosAttrs of Word32.word
    | ExtWindowsTimestamps of {ctime : DateTime.instant, mtime : DateTime.instant, atime : DateTime.instant}
    | ExtFileSizes64 of {compressedSize : IntInf.int, uncompressedSize : IntInf.int}
    | ExtCodepage of int
    | ExtUnixPerms of Word32.word
    | ExtUnixUidGid of {uid : int, gid : int}
    | ExtUnixGroup of string
    | ExtUnixUser of string
    | ExtUnixMtime of DateTime.instant
    | ExtOs9Perms of Word32.word
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  type header = {
    level : header_level,
    method : method,
    hostOs : host_os,
    kind : entry_kind,
    name : string,
    rawFilename : Word8Vector.vector,
    rawDirectory : Word8Vector.vector,
    comment : string,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc16 : Word32.word,
    commonCrc16 : Word32.word option,
    dosAttrs : Word8.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeUtc : DateTime.instant option,
    ctimeUtc : DateTime.instant option,
    unixMode : Word32.word option,
    uid : int option,
    gid : int option,
    userName : string option,
    groupName : string option,
    codepage : int option,
    extendedHeaders : ext_header list
  }

  fun methodToTag m =
    case m of
      Lh0 => "-lh0-" | Lh1 => "-lh1-" | Lh2 => "-lh2-" | Lh3 => "-lh3-"
    | Lh4 => "-lh4-" | Lh5 => "-lh5-" | Lh6 => "-lh6-" | Lh7 => "-lh7-"
    | Lhx => "-lhx-" | Lk7 => "-lk7-" | Lhd => "-lhd-" | Lzs => "-lzs-"
    | Lz4 => "-lz4-" | Lz5 => "-lz5-" | Pm0 => "-pm0-" | Pm2 => "-pm2-"
    | UnknownMethod s => if String.size s = 5 then s else "-???-"

  fun methodFromTag s =
    case s of
      "-lh0-" => Lh0 | "-lh1-" => Lh1 | "-lh2-" => Lh2 | "-lh3-" => Lh3
    | "-lh4-" => Lh4 | "-lh5-" => Lh5 | "-lh6-" => Lh6 | "-lh7-" => Lh7
    | "-lhx-" => Lhx | "-lk7-" => Lk7 | "-lhd-" => Lhd | "-lzs-" => Lzs
    | "-lz4-" => Lz4 | "-lz5-" => Lz5 | "-pm0-" => Pm0 | "-pm2-" => Pm2
    | other => UnknownMethod other

  fun isKnownMethodTag s =
    String.size s = 5 andalso String.sub (s, 0) = #"-" andalso String.sub (s, 4) = #"-"
    andalso (case methodFromTag s of UnknownMethod _ => false | _ => true)

  fun levelToInt Level0 = 0 | levelToInt Level1 = 1 | levelToInt Level2 = 2 | levelToInt Level3 = 3
  fun levelFromInt 0 = SOME Level0 | levelFromInt 1 = SOME Level1 | levelFromInt 2 = SOME Level2 | levelFromInt 3 = SOME Level3 | levelFromInt _ = NONE

  fun hostOsToByte os =
    case os of
      Generic => 0w0
    | MsDos => Word8.fromInt (Char.ord #"M")
    | Os2 => Word8.fromInt (Char.ord #"2")
    | Os9 => Word8.fromInt (Char.ord #"9")
    | Os68k => Word8.fromInt (Char.ord #"K")
    | Os386 => Word8.fromInt (Char.ord #"3")
    | Human68k => Word8.fromInt (Char.ord #"H")
    | Unix => Word8.fromInt (Char.ord #"U")
    | Cpm => Word8.fromInt (Char.ord #"C")
    | Flex => Word8.fromInt (Char.ord #"F")
    | MacOs => Word8.fromInt (Char.ord #"m")
    | Runser => Word8.fromInt (Char.ord #"R")
    | Java => Word8.fromInt (Char.ord #"J")
    | Windows95 => Word8.fromInt (Char.ord #"w")
    | WindowsNt => Word8.fromInt (Char.ord #"W")
    | Amiga => Word8.fromInt (Char.ord #"a")
    | Atari => Word8.fromInt (Char.ord #"A")
    | Lhark => 0wx20
    | OtherOs b => b

  fun hostOsFromByte b =
    case Word8.toInt b of
      0 => Generic
    | 0x4D => MsDos | 0x32 => Os2 | 0x39 => Os9 | 0x4B => Os68k | 0x33 => Os386
    | 0x48 => Human68k | 0x55 => Unix | 0x43 => Cpm | 0x46 => Flex | 0x6D => MacOs
    | 0x52 => Runser | 0x4A => Java | 0x77 => Windows95 | 0x57 => WindowsNt
    | 0x61 => Amiga | 0x41 => Atari | 0x20 => Lhark
    | _ => OtherOs b

  fun hostOsName os =
    case os of
      Generic => "Generic" | MsDos => "MS-DOS" | Os2 => "OS/2" | Os9 => "OS-9"
    | Os68k => "OS-9/68k" | Os386 => "OS-386" | Human68k => "Human68k" | Unix => "UNIX"
    | Cpm => "CP/M" | Flex => "FLEX" | MacOs => "Mac OS" | Runser => "Runser"
    | Java => "Java" | Windows95 => "Win95" | WindowsNt => "WinNT" | Amiga => "Amiga"
    | Atari => "Atari" | Lhark => "LHARK" | OtherOs b => "OS(0x" ^ Hex.encodeString (String.str (Char.chr (Word8.toInt b))) ^ ")"

  fun codepageToEncoding cp =
    case cp of
      932 => SOME Encoding.ShiftJis
    | 65001 => SOME Encoding.Utf8
    | 437 => SOME Encoding.Cp437
    | 1252 => SOME Encoding.Windows1252
    | 28591 => SOME Encoding.Iso8859_1
    | 10000 => SOME Encoding.MacRoman
    | _ => NONE

  val endOfArchiveByte : Word8Vector.vector = Word8Vector.fromList [0w0]

  (* ---- Helpers ---- *)

  fun sumBytes (v : Word8Vector.vector, off : int, len : int) : int =
    let
      fun lp (i, acc) =
        if i >= len then acc mod 256
        else lp (i + 1, acc + Word8.toInt (Word8Vector.sub (v, off + i)))
    in lp (0, 0) end

  fun hasNonAscii (v : Word8Vector.vector) : bool =
    let val n = Word8Vector.length v
        fun lp i = if i >= n then false else if Word8.toInt (Word8Vector.sub (v, i)) >= 128 then true else lp (i + 1)
    in lp 0 end

  fun pickScheme (overrideOpt, cpOpt, defaultEnc, sample : Word8Vector.vector) : Encoding.scheme =
    case overrideOpt of
      SOME s => s
    | NONE =>
        (case Option.mapPartial codepageToEncoding cpOpt of
           SOME s => s
         | NONE =>
             if hasNonAscii sample andalso Utf8.isValid (Byte.bytesToString sample) then Encoding.Utf8
             else defaultEnc)

  fun decodeBytesSafe (enc : Encoding.scheme, mode : Encoding.error_mode, v : Word8Vector.vector) : string =
    Encoding.decodeBytesWith (enc, mode, v)
    handle Encoding.EncodingError _ => Encoding.decodeBytesWith (enc, Encoding.Replace, v)

  fun encodeBytesSafe (enc : Encoding.scheme, s : string) : Word8Vector.vector =
    Encoding.encodeString (enc, s)
    handle Encoding.EncodingError _ => Byte.stringToBytes s

  fun os9ToUnixPerms (p : Word32.word) : Word32.word =
    let
      fun bit (m, v) = if Word32.andb (p, m) <> 0w0 then v else 0w0 : Word32.word
    in
      Word32.orb (bit (0wx80, 0wx4000),
      Word32.orb (bit (0wx01, 0wx0100),
      Word32.orb (bit (0wx02, 0wx0080),
      Word32.orb (bit (0wx04, 0wx0040),
      Word32.orb (bit (0wx08, 0wx0024),
      Word32.orb (bit (0wx10, 0wx0012),
                  bit (0wx20, 0wx0009)))))))
    end

  (* Decode 0xFF-separated directory bytes segment-by-segment so Shift_JIS 0x5C is never corrupted.
     Preserve a leading 0xFF as a leading "/" so absolute paths are never silently stripped. *)
  fun decodeExtDir (enc, mode, rawDir : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length rawDir
      val isAbs = n > 0 andalso Word8Vector.sub (rawDir, 0) = 0wxFF
      fun split (i, start, acc) =
        if i >= n then
          let val acc' = if i > start then Word8VectorSlice.vector (Word8VectorSlice.slice (rawDir, start, SOME (i - start))) :: acc else acc
          in List.rev acc' end
        else if Word8Vector.sub (rawDir, i) = 0wxFF then
          let val seg = Word8VectorSlice.vector (Word8VectorSlice.slice (rawDir, start, SOME (i - start)))
          in split (i + 1, i + 1, if Word8Vector.length seg > 0 then seg :: acc else acc) end
        else split (i + 1, start, acc)
      val segs = List.map (fn seg => decodeBytesSafe (enc, mode, seg)) (split (0, 0, []))
    in
      case (isAbs, segs) of
        (false, []) => ""
      | (true, []) => "/"
      | (false, _) => String.concatWith "/" segs ^ "/"
      | (true, _) => "/" ^ String.concatWith "/" segs ^ "/"
    end

  fun splitOnPipe (s : string) : (string * string) option =
    let
      val n = String.size s
      fun find i =
        if i >= n then NONE
        else if String.sub (s, i) = #"|" then
          SOME (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
        else find (i + 1)
    in find 0 end

  fun isUpperAscii s =
    let val n = String.size s
        fun lp i = if i >= n then true else if Char.isLower (String.sub (s, i)) then false else lp (i + 1)
    in lp 0 end

  (* Check whether string has no ASCII lowercase letters (matching lhasa fix_msdos_allcaps) *)
  fun foldDosCaseIfAllCaps (os : host_os, s : string) : string =
    let
      val applicable =
        case os of
          Generic => true | MsDos => true | Atari => true | Lhark => true | Os2 => true | _ => false
    in
      if applicable andalso isUpperAscii s then Ascii.toLower s else s
    end

  (* ---- Parsing Complete Raw Headers (Levels 0, 1, 2, 3) ---- *)

  fun parseRawHeader {rawBytes : Word8Vector.vector, defaultEncoding : Encoding.scheme,
                      encodingOverride : Encoding.scheme option, textErrorMode : Encoding.error_mode,
                      normalizeDosCase : bool} : header =
    let
      val total = Word8Vector.length rawBytes
      val () = if total < 22 then raise Fail "LHA header shorter than 22 bytes" else ()
      val levelByte = Word8.toInt (Word8Vector.sub (rawBytes, 20))
      val level =
        case levelFromInt levelByte of
          SOME l => l
        | NONE => raise Fail ("unsupported LHA header level " ^ Int.toString levelByte)
      val methTag = Byte.unpackStringVec (Word8VectorSlice.slice (rawBytes, 2, SOME 5))
      val meth0 = methodFromTag methTag
      val comp32 = Word32.toLargeInt (Binary.getU32LE (rawBytes, 7))
      val orig32 = Word32.toLargeInt (Binary.getU32LE (rawBytes, 11))
      val rawTime = Binary.getU32LE (rawBytes, 15)
      val dosAttrs0 = Word8Vector.sub (rawBytes, 19)

      (* Mutable fields filled by base + extended headers *)
      val compSizeR = ref comp32
      val origSizeR = ref orig32
      val size64R = ref (NONE : (IntInf.int * IntInf.int) option)
      val crc16R = ref (0w0 : Word32.word)
      val commonCrcR = ref (NONE : Word32.word option)
      val commonCrcOffR = ref (NONE : int option)
      val hostOsR = ref Generic
      val rawFileR = ref (Word8Vector.fromList [])
      val rawDirR = ref (Word8Vector.fromList [])
      val rawCommentR = ref (Word8Vector.fromList [])
      val dosAttrsR = ref dosAttrs0
      val mtimeDosR = ref (NONE : DateTime.plain option)
      val mtimeUtcR = ref (NONE : DateTime.instant option)
      val atimeUtcR = ref (NONE : DateTime.instant option)
      val ctimeUtcR = ref (NONE : DateTime.instant option)
      val unixModeR = ref (NONE : Word32.word option)
      val uidR = ref (NONE : int option)
      val gidR = ref (NONE : int option)
      val userNameR = ref (NONE : string option)
      val groupNameR = ref (NONE : string option)
      val cpR = ref (NONE : int option)
      val extsRev = ref ([] : ext_header list)

      fun decodeExtList (startOff : int, lenFieldSize : int, subtractFromComp : bool) : unit =
        let
          fun rdLenInf off : IntInf.int =
            if lenFieldSize = 4 then Word32.toLargeInt (Binary.getU32LE (rawBytes, off))
            else IntInf.fromInt (Binary.getU16LE (rawBytes, off))
          fun loop off =
            if off > total - lenFieldSize then
              raise Fail "unterminated LHA extended header chain"
            else
              let val extLenInf = rdLenInf off
              in
                if extLenInf = IntInf.fromInt 0 then ()
                else if IntInf.< (extLenInf, IntInf.fromInt (lenFieldSize + 1)) orelse
                        IntInf.> (extLenInf, IntInf.fromInt (total - off - lenFieldSize)) then
                  raise Fail "corrupt or truncated LHA extended header"
                else
                  let
                    val extLen = IntInf.toInt extLenInf
                    val () =
                      if subtractFromComp then
                        if IntInf.< (!compSizeR, extLenInf) then
                          raise Fail "LHA Level 1 extended header exceeds skip_size"
                        else compSizeR := IntInf.- (!compSizeR, extLenInf)
                      else ()
                    val hdrStart = off + lenFieldSize
                    val typ = Word8Vector.sub (rawBytes, hdrStart)
                    val dOff = hdrStart + 1
                    val dLen = extLen - lenFieldSize - 1
                    val data = Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, dOff, SOME dLen))
                    val eh =
                      case Word8.toInt typ of
                        0x00 =>
                          if Option.isSome (!commonCrcR) then
                            raise Fail "duplicate LHA common header (0x00) CRC-16"
                          else if dLen >= 2 then
                            let val c = Word32.fromInt (Binary.getU16LE (rawBytes, dOff))
                                val extra = Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, dOff + 2, SOME (dLen - 2)))
                            in
                              commonCrcR := SOME c;
                              commonCrcOffR := SOME dOff;
                              ExtCommonCrc {crc16 = c, extra = extra}
                            end
                          else ExtUnknown {id = typ, data = data}
                      | 0x01 => (rawFileR := data; ExtFilename data)
                      | 0x02 => (rawDirR := data; ExtDirectory data)
                      | 0x39 => ExtMultiDisc data
                      | 0x3F => (rawCommentR := data; ExtComment data)
                      | 0x40 =>
                          if dLen >= 2 then
                            let val a = Word32.fromInt (Binary.getU16LE (rawBytes, dOff))
                            in dosAttrsR := Word8.fromInt (Word32.toInt (Word32.andb (a, 0wxFF))); ExtDosAttrs a end
                          else ExtUnknown {id = typ, data = data}
                      | 0x41 =>
                          if dLen >= 24 then
                            let
                              val ct = ArchiveTime.ntfsTicksToInstant (Binary.getU64LE (rawBytes, dOff))
                              val mt = ArchiveTime.ntfsTicksToInstant (Binary.getU64LE (rawBytes, dOff + 8))
                              val at = ArchiveTime.ntfsTicksToInstant (Binary.getU64LE (rawBytes, dOff + 16))
                            in
                              ctimeUtcR := SOME ct; mtimeUtcR := SOME mt; atimeUtcR := SOME at;
                              ExtWindowsTimestamps {ctime = ct, mtime = mt, atime = at}
                            end
                          else ExtUnknown {id = typ, data = data}
                      | 0x42 =>
                          if dLen >= 16 then
                            let
                              val c64 = Binary.getU64LE (rawBytes, dOff)
                              val u64 = Binary.getU64LE (rawBytes, dOff + 8)
                            in
                              size64R := SOME (c64, u64);
                              ExtFileSizes64 {compressedSize = c64, uncompressedSize = u64}
                            end
                          else ExtUnknown {id = typ, data = data}
                      | 0x46 =>
                          if dLen >= 4 then
                            (case Binary.u32ToInt (Binary.getU32LE (rawBytes, dOff)) of
                               SOME cp => (cpR := SOME cp; ExtCodepage cp)
                             | NONE => ExtUnknown {id = typ, data = data})
                          else if dLen >= 2 then
                            let val cp = Binary.getU16LE (rawBytes, dOff)
                            in cpR := SOME cp; ExtCodepage cp end
                          else ExtUnknown {id = typ, data = data}
                      | 0x50 =>
                          if dLen >= 2 then
                            let val pm = Word32.fromInt (Binary.getU16LE (rawBytes, dOff))
                            in unixModeR := SOME pm; ExtUnixPerms pm end
                          else ExtUnknown {id = typ, data = data}
                      | 0x51 =>
                          if dLen >= 4 then
                            let val g = Binary.getU16LE (rawBytes, dOff)
                                val u = Binary.getU16LE (rawBytes, dOff + 2)
                            in gidR := SOME g; uidR := SOME u; ExtUnixUidGid {uid = u, gid = g} end
                          else ExtUnknown {id = typ, data = data}
                      | 0x52 =>
                          let val g = decodeBytesSafe (Encoding.Utf8, Encoding.Replace, data)
                          in groupNameR := SOME g; ExtUnixGroup g end
                      | 0x53 =>
                          let val u = decodeBytesSafe (Encoding.Utf8, Encoding.Replace, data)
                          in userNameR := SOME u; ExtUnixUser u end
                      | 0x54 =>
                          if dLen >= 4 then
                            let val u32 = Binary.getU32LE (rawBytes, dOff)
                            in
                              case ArchiveTime.unixU32ToInstant u32 of
                                SOME t => (mtimeUtcR := SOME t; ExtUnixMtime t)
                              | NONE => ExtUnknown {id = typ, data = data}
                            end
                          else ExtUnknown {id = typ, data = data}
                      | 0xCC =>
                          if dLen >= 12 then
                            let val os9p = Word32.fromInt (Binary.getU16LE (rawBytes, dOff + 7))
                            in unixModeR := SOME (os9ToUnixPerms os9p); ExtOs9Perms os9p end
                          else ExtUnknown {id = typ, data = data}
                      | _ => ExtUnknown {id = typ, data = data}
                  in
                    extsRev := eh :: !extsRev;
                    loop (off + extLen)
                  end
              end
        in
          loop startOff
        end

      val level0RawPath = ref (NONE : Word8Vector.vector option)

      val () =
        case level of
          Level0 =>
            let
              val hLen = Word8.toInt (Word8Vector.sub (rawBytes, 0))
              val hSum = Word8.toInt (Word8Vector.sub (rawBytes, 1))
              val () = if hLen < 22 orelse hLen + 2 > total then raise Fail "invalid LHA Level 0 header length" else ()
              val () = if sumBytes (rawBytes, 2, hLen) <> hSum then raise Fail "LHA Level 0 header checksum mismatch" else ()
              val pathLen = Word8.toInt (Word8Vector.sub (rawBytes, 21))
              val () = if 22 + pathLen > hLen then raise Fail "LHA Level 0 path exceeds header length" else ()
              val pathRaw = Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, 22, SOME pathLen))
              (* Split optional NUL-terminated comment embedded in Level-0 path *)
              fun findNul i =
                if i >= pathLen then NONE
                else if Word8Vector.sub (pathRaw, i) = 0w0 then SOME i
                else findNul (i + 1)
              val () =
                case findNul 0 of
                  NONE => level0RawPath := SOME pathRaw
                | SOME k =>
                    (level0RawPath := SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (pathRaw, 0, SOME k)));
                     rawCommentR := Word8VectorSlice.vector (Word8VectorSlice.slice (pathRaw, k + 1, SOME (pathLen - k - 1))))
              val () = crc16R := Word32.fromInt (Binary.getU16LE (rawBytes, 22 + pathLen))
              val () = mtimeDosR := ArchiveTime.decodeDosPacked32 rawTime
              (* Optional Level-0 Unix or OS-9 extended area *)
              val extOff = 24 + pathLen
              val extLen = hLen + 2 - extOff
              val () =
                if extLen > 0 andalso String.isPrefix "-pm" methTag then
                  rawCommentR := Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, extOff, SOME extLen))
                else if extLen > 0 then
                  let val tag0 = Word8Vector.sub (rawBytes, extOff)
                  in
                    if (tag0 = 0wx55 orelse tag0 = 0wx4B) andalso extLen >= 12 andalso Word8Vector.sub (rawBytes, extOff + 1) = 0w0 then
                      (hostOsR := hostOsFromByte tag0;
                       mtimeUtcR := ArchiveTime.unixU32ToInstant (Binary.getU32LE (rawBytes, extOff + 2));
                       let val tail = extOff + extLen
                           val pm = Word32.fromInt (Binary.getU16LE (rawBytes, tail - 6))
                           val u = Binary.getU16LE (rawBytes, tail - 4)
                           val g = Binary.getU16LE (rawBytes, tail - 2)
                       in
                         unixModeR := SOME (if tag0 = 0wx4B then os9ToUnixPerms pm else pm);
                         uidR := SOME u; gidR := SOME g
                       end)
                    else if tag0 = 0wx39 andalso extLen >= 22 andalso Word8Vector.sub (rawBytes, extOff + 9) = 0wxCC then
                      (hostOsR := Os9;
                       unixModeR := SOME (os9ToUnixPerms (Word32.fromInt (Binary.getU16LE (rawBytes, extOff + 1)))))
                    else ()
                  end
                else ()
            in () end
        | Level1 =>
            let
              val hLen = Word8.toInt (Word8Vector.sub (rawBytes, 0))
              val hSum = Word8.toInt (Word8Vector.sub (rawBytes, 1))
              val () = if hLen < 25 orelse hLen + 2 > total then raise Fail "invalid LHA Level 1 header length" else ()
              val () = if sumBytes (rawBytes, 2, hLen) <> hSum then raise Fail "LHA Level 1 header checksum mismatch" else ()
              val nameLen = Word8.toInt (Word8Vector.sub (rawBytes, 21))
              val () = if 25 + nameLen > hLen then raise Fail "LHA Level 1 filename exceeds header length" else ()
              val () = rawFileR := Word8VectorSlice.vector (Word8VectorSlice.slice (rawBytes, 22, SOME nameLen))
              val () = crc16R := Word32.fromInt (Binary.getU16LE (rawBytes, 22 + nameLen))
              val () = hostOsR := hostOsFromByte (Word8Vector.sub (rawBytes, 24 + nameLen))
              val () = mtimeDosR := ArchiveTime.decodeDosPacked32 rawTime
            in
              decodeExtList (hLen, 2, true)
            end
        | Level2 =>
            let
              val () = if total < 26 then raise Fail "LHA Level 2 header shorter than 26 bytes" else ()
              val () = crc16R := Word32.fromInt (Binary.getU16LE (rawBytes, 21))
              val () = hostOsR := hostOsFromByte (Word8Vector.sub (rawBytes, 23))
              val () = mtimeUtcR := ArchiveTime.unixU32ToInstant rawTime
            in
              decodeExtList (24, 2, false)
            end
        | Level3 =>
            let
              val () = if total < 32 then raise Fail "LHA Level 3 header shorter than 32 bytes" else ()
              val wordSz = Binary.getU16LE (rawBytes, 0)
              val () = if wordSz <> 4 then raise Fail "unsupported LHA Level 3 word size" else ()
              val () = crc16R := Word32.fromInt (Binary.getU16LE (rawBytes, 21))
              val () = hostOsR := hostOsFromByte (Word8Vector.sub (rawBytes, 23))
              val () = mtimeUtcR := ArchiveTime.unixU32ToInstant rawTime
            in
              decodeExtList (28, 4, false)
            end

      (* Apply 0x42 64-bit sizes after Level 1 skip_size subtraction *)
      val () =
        case !size64R of
          SOME (c64, u64) => (compSizeR := c64; origSizeR := u64)
        | NONE => ()

      (* Verify 0x00 common header full-header CRC-16 with those 2 CRC bytes zeroed *)
      val () =
        case (!commonCrcR, !commonCrcOffR) of
          (SOME wantCrc, SOME crcOff) =>
            let
              val tmp = Word8Array.tabulate (total, fn i =>
                if i = crcOff orelse i = crcOff + 1 then 0w0 else Word8Vector.sub (rawBytes, i))
              val gotCrc = Crc16Ibm.updateArraySlice (Crc16Ibm.init, Word8ArraySlice.full tmp)
            in
              if gotCrc <> wantCrc then raise Fail "LHA common header (0x00) CRC-16 mismatch" else ()
            end
        | _ => ()

      (* Detect LHARK -lh7- quirk -> -lk7- *)
      val finalMeth0 =
        if level = Level1 andalso !hostOsR = Lhark andalso meth0 = Lh7 then Lk7 else meth0

      val sampleRaw =
        case !level0RawPath of
          SOME v => v
        | NONE => Word8Vector.concat [!rawDirR, !rawFileR]
      val enc = pickScheme (encodingOverride, !cpR, defaultEncoding, sampleRaw)

      val isSym0 =
        (finalMeth0 = Lhd) andalso
        (case !unixModeR of SOME m => Word32.andb (m, 0wxF000) = 0wxA000 | NONE => false)

      val fullPath0 =
        case !level0RawPath of
          SOME v =>
            let val s = decodeBytesSafe (enc, textErrorMode, v)
            in
              if isSym0 then
                case splitOnPipe s of
                  SOME (lnk, tgt) => ArchivePath.normalizeSeparators lnk ^ "|" ^ tgt
                | NONE => ArchivePath.normalizeSeparators s
              else ArchivePath.normalizeSeparators s
            end
        | NONE =>
            let
              val dirStr = if Word8Vector.length (!rawDirR) = 0 then "" else decodeExtDir (enc, textErrorMode, !rawDirR)
              val fnStr0 = decodeBytesSafe (enc, textErrorMode, !rawFileR)
              val fnStr =
                if isSym0 then
                  case splitOnPipe fnStr0 of
                    SOME (lnk, tgt) =>
                      (if dirStr <> "" then String.map (fn #"/" => #"_" | c => c) lnk else ArchivePath.normalizeSeparators lnk) ^ "|" ^ tgt
                  | NONE => fnStr0
                else if dirStr <> "" then String.map (fn #"/" => #"_" | c => c) fnStr0
                else ArchivePath.normalizeSeparators fnStr0
            in
              dirStr ^ fnStr
            end

      val fullPath1 = if normalizeDosCase then foldDosCaseIfAllCaps (!hostOsR, fullPath0) else fullPath0
      val commStr = decodeBytesSafe (enc, textErrorMode, !rawCommentR)

      (* Amiga -lh0- empty directory quirk *)
      val finalMeth =
        if !hostOsR = Amiga andalso finalMeth0 = Lh0 andalso !origSizeR = IntInf.fromInt 0
           andalso Word8Vector.length (!rawFileR) = 0 andalso Word8Vector.length (!rawDirR) > 0 then Lhd
        else finalMeth0

      val (finalKind, finalName) =
        case finalMeth of
          Lhd =>
            let
              val isSym =
                case !unixModeR of
                  SOME m => Word32.andb (m, 0wxF000) = 0wxA000
                | NONE => false
            in
              if isSym then
                case splitOnPipe fullPath1 of
                  SOME (lnk, tgt) => (Symlink tgt, lnk)
                | NONE => (Directory, fullPath1)
              else (Directory, fullPath1)
            end
        | _ =>
            if String.isSuffix "/" fullPath1 andalso !origSizeR = IntInf.fromInt 0 then (Directory, fullPath1)
            else (File, fullPath1)
    in
      {level = level,
       method = finalMeth,
       hostOs = !hostOsR,
       kind = finalKind,
       name = finalName,
       rawFilename = case !level0RawPath of SOME v => v | NONE => !rawFileR,
       rawDirectory = !rawDirR,
       comment = commStr,
       compressedSize = !compSizeR,
       uncompressedSize = !origSizeR,
       crc16 = !crc16R,
       commonCrc16 = !commonCrcR,
       dosAttrs = !dosAttrsR,
       mtimeDos = !mtimeDosR,
       mtimeUtc = !mtimeUtcR,
       atimeUtc = !atimeUtcR,
       ctimeUtc = !ctimeUtcR,
       unixMode = !unixModeR,
       uid = !uidR,
       gid = !gidR,
       userName = !userNameR,
       groupName = !groupNameR,
       codepage = !cpR,
       extendedHeaders = List.rev (!extsRev)}
    end

  (* ---- Wire Encoding (Levels 0, 1, 2, 3) ---- *)

  val maxU32Inf : IntInf.int = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  fun splitDirAndLeaf (name : string) : string * string =
    let
      val norm = ArchivePath.normalizeSeparators name
      val n = String.size norm
      val trimmed = if n > 0 andalso String.sub (norm, n - 1) = #"/" then String.substring (norm, 0, n - 1) else norm
      val pos = ArchivePath.filespecPosition trimmed
    in
      if pos = 0 then ("", trimmed)
      else (String.substring (trimmed, 0, pos), String.substring (trimmed, pos, String.size trimmed - pos))
    end

  fun encodeDir0xFF (enc : Encoding.scheme, dirStr : string) : Word8Vector.vector =
    let
      val segs = ArchivePath.splitSegments dirStr
      val buf = ByteBuf.new (String.size dirStr + 2)
      val () = List.app (fn s => (ByteBuf.pushBytes (buf, encodeBytesSafe (enc, s)); ByteBuf.pushIntByte (buf, 0xFF))) segs
    in ByteBuf.toVector buf end

  fun encodeHeader {header : header, encoding : Encoding.scheme} : Word8Vector.vector =
    if IntInf.< (#compressedSize header, 0) orelse IntInf.< (#uncompressedSize header, 0) then
      raise Fail "LHA header size cannot be negative"
    else
    let
      val level = #level header
      val methTag = methodToTag (#method header)
      val fullLogicalName =
        case #kind header of
          Symlink tgt => #name header ^ "|" ^ tgt
        | Directory =>
            let val nm = ArchivePath.normalizeSeparators (#name header)
            in if nm <> "" andalso not (String.isSuffix "/" nm) then nm ^ "/" else nm end
        | File => ArchivePath.normalizeSeparators (#name header)

      val rawDosTime =
        case #mtimeDos header of
          SOME p => ArchiveTime.encodeDosPacked32 p
        | NONE =>
            (case #mtimeUtc header of
               SOME inst => ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain inst)
             | NONE => ArchiveTime.encodeDosPacked32 ArchiveTime.dosEpoch)

      val rawUnixTime =
        case #mtimeUtc header of
          SOME inst => ArchiveTime.instantToUnixU32 inst
        | NONE =>
            (case #mtimeDos header of
               SOME p => ArchiveTime.instantToUnixU32 (DateTime.instantFromUtcPlain p)
             | NONE => ArchiveTime.instantToUnixU32 (DateTime.instantFromUtcPlain ArchiveTime.dosEpoch))

      val hasExplicit64 =
        List.exists (fn ExtFileSizes64 _ => true | _ => false) (#extendedHeaders header)
      val need64 = hasExplicit64 orelse IntInf.>= (#compressedSize header, maxU32Inf) orelse IntInf.>= (#uncompressedSize header, maxU32Inf)
      val c32 = if IntInf.>= (#compressedSize header, maxU32Inf) then 0wxFFFFFFFF else Word32.fromLargeInt (#compressedSize header)
      val u32 = if IntInf.>= (#uncompressedSize header, maxU32Inf) then 0wxFFFFFFFF else Word32.fromLargeInt (#uncompressedSize header)

      (* Build structured extended headers list for Levels 1/2/3 *)
      fun buildExtBlocks (forceExtFilename : bool) : (Word8.word * Word8Vector.vector) list =
        let
          val blks = ref ([] : (Word8.word * Word8Vector.vector) list)
          fun push (id, payload) = blks := (Word8.fromInt id, payload) :: !blks
          (* 0x00 common CRC-16 placeholder (always first!) *)
          val () = push (0x00, Word8Vector.fromList [0w0, 0w0])
          val (dirPart, leafPart) =
            case #kind header of
              Directory => (fullLogicalName, "")
            | Symlink _ =>
                (* Keep entire link|target cleanly split so dir is before last '/' of link *)
                let
                  val (d, l) = splitDirAndLeaf (#name header)
                  val tgt = case #kind header of Symlink t => t | _ => ""
                in (d, l ^ "|" ^ tgt) end
            | File => splitDirAndLeaf fullLogicalName
          val () =
            if (level <> Level1 orelse forceExtFilename) andalso leafPart <> "" then
              push (0x01, encodeBytesSafe (encoding, leafPart))
            else ()
          val () =
            if dirPart <> "" then
              push (0x02, encodeDir0xFF (encoding, dirPart))
            else ()
          val () =
            if #comment header <> "" then
              push (0x3F, encodeBytesSafe (encoding, #comment header))
            else ()
          val () =
            case (#ctimeUtc header, #mtimeUtc header, #atimeUtc header) of
              (SOME ct, SOME mt, SOME at) =>
                let val b = ByteBuf.new 24
                in
                  ByteBuf.pushU64LE (b, ArchiveTime.instantToNtfsTicks ct);
                  ByteBuf.pushU64LE (b, ArchiveTime.instantToNtfsTicks mt);
                  ByteBuf.pushU64LE (b, ArchiveTime.instantToNtfsTicks at);
                  push (0x41, ByteBuf.toVector b)
                end
            | _ => ()
          val () =
            if need64 then
              let val b = ByteBuf.new 16
              in
                ByteBuf.pushU64LE (b, #compressedSize header);
                ByteBuf.pushU64LE (b, #uncompressedSize header);
                push (0x42, ByteBuf.toVector b)
              end
            else ()
          val () =
            case #codepage header of
              SOME cp =>
                let val b = ByteBuf.new 4
                in ByteBuf.pushU32LE (b, Word32.fromInt cp); push (0x46, ByteBuf.toVector b) end
            | NONE => ()
          val () =
            case #unixMode header of
              SOME m =>
                let val b = ByteBuf.new 2
                in ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (m, 0wxFFFF))); push (0x50, ByteBuf.toVector b) end
            | NONE => ()
          val () =
            case (#uid header, #gid header) of
              (SOME u, SOME g) =>
                let val b = ByteBuf.new 4
                in ByteBuf.pushU16LE (b, g); ByteBuf.pushU16LE (b, u); push (0x51, ByteBuf.toVector b) end
            | _ => ()
          val () =
            case #groupName header of
              SOME g => if g <> "" then push (0x52, encodeBytesSafe (encoding, g)) else ()
            | NONE => ()
          val () =
            case #userName header of
              SOME u => if u <> "" then push (0x53, encodeBytesSafe (encoding, u)) else ()
            | NONE => ()
          val () =
            if level = Level1 then
              case #mtimeUtc header of
                SOME t =>
                  let val b = ByteBuf.new 4
                  in ByteBuf.pushU32LE (b, ArchiveTime.instantToUnixU32 t); push (0x54, ByteBuf.toVector b) end
              | NONE => ()
            else ()
          (* Preserve explicit DOS attributes (0x40) and opaque unknown extended headers *)
          val explicitDosAttr =
            List.find (fn ExtDosAttrs _ => true | _ => false) (#extendedHeaders header)
          val () =
            case explicitDosAttr of
              SOME (ExtDosAttrs a) =>
                let val b = ByteBuf.new 2
                in ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (a, 0wxFFFF))); push (0x40, ByteBuf.toVector b) end
            | _ =>
                if #dosAttrs header <> 0wx20 andalso #dosAttrs header <> 0w0 then
                  let val b = ByteBuf.new 2
                  in ByteBuf.pushU16LE (b, Word8.toInt (#dosAttrs header)); push (0x40, ByteBuf.toVector b) end
                else ()
          val () = List.app (fn eh =>
            case eh of
              ExtUnknown {id, data} => push (Word8.toInt id, data)
            | ExtMultiDisc d => push (0x39, d)
            | _ => ()) (#extendedHeaders header)
        in
          List.rev (!blks)
        end

      fun serializeExtChain (blks : (Word8.word * Word8Vector.vector) list, lenSize : int) : Word8Vector.vector =
        let
          val b = ByteBuf.new 64
          fun pushLen v =
            if lenSize = 4 then ByteBuf.pushU32LE (b, Word32.fromInt v)
            else if v > 65535 then raise Fail "LHA extended header exceeds 65535 bytes (use Level 3)"
            else ByteBuf.pushU16LE (b, v)
          val () =
            List.app (fn (id, data) =>
              (pushLen (1 + Word8Vector.length data + lenSize);
               ByteBuf.pushByte (b, id);
               ByteBuf.pushBytes (b, data))) blks
          val () = pushLen 0
        in
          ByteBuf.toVector b
        end

      fun patchCommonCrc (v : Word8Vector.vector, crcOff : int) : Word8Vector.vector =
        let
          val crc = Crc16Ibm.compute v
          val arr = Word8Array.tabulate (Word8Vector.length v, fn i => Word8Vector.sub (v, i))
          val () = Word8Array.update (arr, crcOff, Word8.fromInt (Word32.toInt (Word32.andb (crc, 0wxFF))))
          val () = Word8Array.update (arr, crcOff + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w8), 0wxFF))))
        in
          Word8Array.vector arr
        end
    in
      case level of
        Level0 =>
          let
            val wirePath =
              if #hostOs header = Unix then fullLogicalName
              else String.map (fn #"/" => #"\\" | c => c) fullLogicalName
            val pathBytes = encodeBytesSafe (encoding, wirePath)
            val pLen = Word8Vector.length pathBytes
            val hasUnixExt = (#hostOs header = Unix) andalso Option.isSome (#unixMode header)
            val hLen = 22 + pLen + (if hasUnixExt then 12 else 0)
            val () = if hLen > 255 then raise Fail "LHA Level 0 header exceeds 255 bytes" else ()
            val b = ByteBuf.new (hLen + 2)
            val () = ByteBuf.pushIntByte (b, hLen)
            val () = ByteBuf.pushIntByte (b, 0) (* checksum placeholder *)
            val () = ByteBuf.pushString (b, methTag)
            val () = ByteBuf.pushU32LE (b, c32)
            val () = ByteBuf.pushU32LE (b, u32)
            val () = ByteBuf.pushU32LE (b, rawDosTime)
            val () = ByteBuf.pushByte (b, #dosAttrs header)
            val () = ByteBuf.pushIntByte (b, 0)
            val () = ByteBuf.pushIntByte (b, pLen)
            val () = ByteBuf.pushBytes (b, pathBytes)
            val () = ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (#crc16 header, 0wxFFFF)))
            val () =
              if hasUnixExt then
                (ByteBuf.pushIntByte (b, Char.ord #"U");
                 ByteBuf.pushIntByte (b, 0);
                 ByteBuf.pushU32LE (b, rawUnixTime);
                 ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (Option.getOpt (#unixMode header, 0wx81A4), 0wxFFFF)));
                 ByteBuf.pushU16LE (b, Option.getOpt (#uid header, 0));
                 ByteBuf.pushU16LE (b, Option.getOpt (#gid header, 0)))
              else ()
            val raw = ByteBuf.toVector b
            val csum = sumBytes (raw, 2, hLen)
            val arr = Word8Array.tabulate (Word8Vector.length raw, fn i => Word8Vector.sub (raw, i))
            val () = Word8Array.update (arr, 1, Word8.fromInt csum)
          in Word8Array.vector arr end
      | Level1 =>
          let
            val (_, leaf) =
              case #kind header of
                Directory => ("", "")
              | Symlink tgt => let val (_, l) = splitDirAndLeaf (#name header) in ("", l ^ "|" ^ tgt) end
              | File => splitDirAndLeaf fullLogicalName
            val leafBytes0 = encodeBytesSafe (encoding, leaf)
            val overflowBase = Word8Vector.length leafBytes0 > 220
            val leafBytes = if overflowBase then Word8Vector.fromList [] else leafBytes0
            val nLen = Word8Vector.length leafBytes
            val blks = buildExtBlocks overflowBase
            val extChain = serializeExtChain (blks, 2)
            (* extChain starts with 2-byte firstExtLen, followed by (extBytes - 2) bytes *)
            val extTailLen = Word8Vector.length extChain - 2
            val skipSz = IntInf.+ (#compressedSize header, IntInf.fromInt extTailLen)
            val () =
              if IntInf.< (#compressedSize header, 0) orelse IntInf.< (#uncompressedSize header, 0) then
                raise Fail "LHA header size cannot be negative"
              else if IntInf.> (skipSz, maxU32Inf) then
                raise Fail "LHA Level 1 skip_size exceeds 32-bit range (use Level 2 or 3)"
              else ()
            val hLen = 25 + nLen
            val b = ByteBuf.new (hLen + 2 + extTailLen)
            val () = ByteBuf.pushIntByte (b, hLen)
            val () = ByteBuf.pushIntByte (b, 0) (* sum placeholder *)
            val () = ByteBuf.pushString (b, methTag)
            val () = ByteBuf.pushU32LE (b, Word32.fromLargeInt skipSz)
            val () = ByteBuf.pushU32LE (b, u32)
            val () = ByteBuf.pushU32LE (b, rawDosTime)
            val () = ByteBuf.pushIntByte (b, 0x20)
            val () = ByteBuf.pushIntByte (b, 1)
            val () = ByteBuf.pushIntByte (b, nLen)
            val () = ByteBuf.pushBytes (b, leafBytes)
            val () = ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (#crc16 header, 0wxFFFF)))
            val () = ByteBuf.pushByte (b, hostOsToByte (#hostOs header))
            val () = ByteBuf.pushBytes (b, extChain)
            val raw0 = ByteBuf.toVector b
            val csum = sumBytes (raw0, 2, hLen)
            val arr = Word8Array.tabulate (Word8Vector.length raw0, fn i => Word8Vector.sub (raw0, i))
            val () = Word8Array.update (arr, 1, Word8.fromInt csum)
            (* 0x00 common CRC-16 sits at hLen + 2 + 1 = hLen + 3 *)
          in patchCommonCrc (Word8Array.vector arr, hLen + 3) end
      | Level2 =>
          let
            val blks = buildExtBlocks false
            val extChain = serializeExtChain (blks, 2)
            val totalSz0 = 24 + Word8Vector.length extChain
            val pad = (totalSz0 mod 256 = 0)
            val totalSz = if pad then totalSz0 + 1 else totalSz0
            val () =
              if totalSz > 65535 then
                raise Fail "LHA Level 2 header exceeds 65535 bytes (use Level 3)"
              else ()
            val b = ByteBuf.new totalSz
            val () = ByteBuf.pushU16LE (b, totalSz)
            val () = ByteBuf.pushString (b, methTag)
            val () = ByteBuf.pushU32LE (b, c32)
            val () = ByteBuf.pushU32LE (b, u32)
            val () = ByteBuf.pushU32LE (b, rawUnixTime)
            val () = ByteBuf.pushIntByte (b, 0x20)
            val () = ByteBuf.pushIntByte (b, 2)
            val () = ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (#crc16 header, 0wxFFFF)))
            val () = ByteBuf.pushByte (b, hostOsToByte (#hostOs header))
            val () = ByteBuf.pushBytes (b, extChain)
            val () = if pad then ByteBuf.pushIntByte (b, 0) else ()
            (* 0x00 common CRC-16 sits at 24 + 2 + 1 = 27 *)
          in patchCommonCrc (ByteBuf.toVector b, 27) end
      | Level3 =>
          let
            val blks = buildExtBlocks false
            val extChain = serializeExtChain (blks, 4)
            val totalSz = 28 + Word8Vector.length extChain
            val b = ByteBuf.new totalSz
            val () = ByteBuf.pushU16LE (b, 4)
            val () = ByteBuf.pushString (b, methTag)
            val () = ByteBuf.pushU32LE (b, c32)
            val () = ByteBuf.pushU32LE (b, u32)
            val () = ByteBuf.pushU32LE (b, rawUnixTime)
            val () = ByteBuf.pushIntByte (b, 0x20)
            val () = ByteBuf.pushIntByte (b, 3)
            val () = ByteBuf.pushU16LE (b, Word32.toInt (Word32.andb (#crc16 header, 0wxFFFF)))
            val () = ByteBuf.pushByte (b, hostOsToByte (#hostOs header))
            val () = ByteBuf.pushU32LE (b, Word32.fromInt totalSz)
            val () = ByteBuf.pushBytes (b, extChain)
            (* 0x00 common CRC-16 sits at 28 + 4 + 1 = 33 *)
          in patchCommonCrc (ByteBuf.toVector b, 33) end
    end
end
