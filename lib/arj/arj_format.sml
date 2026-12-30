(* ARJ wire-format types, main/local header codecs, extended header sub-blocks,
   DOS/Unix timestamp dispatch via `ArchiveTime`, and path hygiene via `ArchivePath`.

   Implements: ARJ_FORMAT *)
structure ArjFormat :> ARJ_FORMAT =
struct
  val headerId = 0xEA60
  val minFirstHeaderSize = 30
  val extendedMainFirstHeaderSize = 34
  val r9LocalFirstHeaderSize = 46
  val maxBasicHeaderSize = 2600

  datatype method =
      Store
    | CompressedMost
    | Compressed
    | CompressedFaster
    | CompressedFastest
    | NoDataNoCrc
    | NoData
    | UnknownMethod of int

  datatype file_type =
      Binary
    | Text
    | CommentHeader
    | Directory
    | VolumeLabel
    | ChapterLabel
    | UnixSpecial
    | OtherFileType of int

  datatype host_os =
      Dos
    | Primos
    | Unix
    | Amiga
    | MacOs
    | Os2
    | AppleGs
    | AtariSt
    | NeXt
    | Vms
    | Win95
    | Win32
    | OtherOs of int

  datatype encryption =
      NoEncryption
    | StandardGarble
    | Gost256
    | Gost256Long
    | Gost40
    | UnknownEncryption of int

  type main_flags = {
    raw : Word8.word,
    garbled : bool,
    oldSecured : bool,
    ansiCodepage : bool,
    volume : bool,
    arjProtect : bool,
    pathSym : bool,
    backup : bool,
    secured : bool,
    dualName : bool
  }

  type local_flags = {
    raw : Word8.word,
    garbled : bool,
    volume : bool,
    extFile : bool,
    pathSym : bool,
    backup : bool,
    dualName : bool
  }

  datatype ux_special =
      UxFifo
    | UxHardlink of string
    | UxSymlink of string
    | UxBlockDev of Word8Vector.vector
    | UxCharDev of Word8Vector.vector
    | UxUnknown of {id : int, data : Word8Vector.vector}

  datatype ext_header =
      ExtUnixSpecial of ux_special
    | ExtOwnerName of {user : string, group : string option}
    | ExtOwnerNumeric of {uid : Word32.word, gid : Word32.word}
    | ExtOs2Ea of {method : int, uncompressedSize : int, data : Word8Vector.vector}
    | ExtUnknown of {id : Word8.word, data : Word8Vector.vector}

  type main_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : main_flags,
    securityVer : int,
    reserved : Word8.word,
    rawCreatedTime : Word32.word,
    rawModifiedTime : Word32.word,
    createdDos : DateTime.plain option,
    createdUtc : DateTime.instant option,
    modifiedDos : DateTime.plain option,
    modifiedUtc : DateTime.instant option,
    archiveSize : IntInf.int,
    securityEnvelopePos : IntInf.int,
    filespecPos : int,
    securityEnvelopeLen : int,
    encryption : encryption,
    lastChapter : int,
    protectionFactor : int,
    flags2 : Word8.word,
    rawExtraData : Word8Vector.vector,
    archiveName : string,
    rawArchiveName : Word8Vector.vector,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  type local_header = {
    firstHeaderSize : int,
    archiverVer : int,
    minVerToExtract : int,
    hostOs : host_os,
    flags : local_flags,
    method : method,
    fileType : file_type,
    passwordModifier : Word8.word,
    rawMtime : Word32.word,
    mtimeDos : DateTime.plain option,
    mtimeUtc : DateTime.instant option,
    atimeDos : DateTime.plain option,
    atimeUtc : DateTime.instant option,
    ctimeDos : DateTime.plain option,
    ctimeUtc : DateTime.instant option,
    compressedSize : IntInf.int,
    uncompressedSize : IntInf.int,
    crc32 : Word32.word,
    filespecPos : int,
    fileMode : Word32.word,
    firstChapter : int,
    lastChapter : int,
    extFilePos : IntInf.int,
    origSizeFull : IntInf.int option,
    rawExtraData : Word8Vector.vector,
    name : string,
    rawName : Word8Vector.vector,
    altName : string option,
    comment : string,
    rawComment : Word8Vector.vector,
    headerCrc32 : Word32.word,
    extendedHeaders : ext_header list
  }

  fun methodToCode m =
    case m of
      Store => 0
    | CompressedMost => 1
    | Compressed => 2
    | CompressedFaster => 3
    | CompressedFastest => 4
    | NoDataNoCrc => 8
    | NoData => 9
    | UnknownMethod n => n

  fun methodFromCode c =
    case c of
      0 => Store
    | 1 => CompressedMost
    | 2 => Compressed
    | 3 => CompressedFaster
    | 4 => CompressedFastest
    | 8 => NoDataNoCrc
    | 9 => NoData
    | n => UnknownMethod n

  fun methodName m =
    case m of
      Store => "Store"
    | CompressedMost => "Method1"
    | Compressed => "Method2"
    | CompressedFaster => "Method3"
    | CompressedFastest => "Method4"
    | NoDataNoCrc => "HollowNoCrc"
    | NoData => "Hollow"
    | UnknownMethod n => "Method(" ^ Int.toString n ^ ")"

  fun fileTypeToCode ft =
    case ft of
      Binary => 0
    | Text => 1
    | CommentHeader => 2
    | Directory => 3
    | VolumeLabel => 4
    | ChapterLabel => 5
    | UnixSpecial => 6
    | OtherFileType n => n

  fun fileTypeFromCode c =
    case c of
      0 => Binary
    | 1 => Text
    | 2 => CommentHeader
    | 3 => Directory
    | 4 => VolumeLabel
    | 5 => ChapterLabel
    | 6 => UnixSpecial
    | n => OtherFileType n

  fun hostOsToCode os =
    case os of
      Dos => 0
    | Primos => 1
    | Unix => 2
    | Amiga => 3
    | MacOs => 4
    | Os2 => 5
    | AppleGs => 6
    | AtariSt => 7
    | NeXt => 8
    | Vms => 9
    | Win95 => 10
    | Win32 => 11
    | OtherOs n => n

  fun hostOsFromCode c =
    case c of
      0 => Dos
    | 1 => Primos
    | 2 => Unix
    | 3 => Amiga
    | 4 => MacOs
    | 5 => Os2
    | 6 => AppleGs
    | 7 => AtariSt
    | 8 => NeXt
    | 9 => Vms
    | 10 => Win95
    | 11 => Win32
    | n => OtherOs n

  fun hostOsName os =
    case os of
      Dos => "MS-DOS"
    | Primos => "PRIMOS"
    | Unix => "UNIX"
    | Amiga => "AMIGA"
    | MacOs => "MAC-OS"
    | Os2 => "OS/2"
    | AppleGs => "APPLE GS"
    | AtariSt => "ATARI ST"
    | NeXt => "NeXT"
    | Vms => "VAX/VMS"
    | Win95 => "WIN95"
    | Win32 => "WIN32"
    | OtherOs n => "OS(" ^ Int.toString n ^ ")"

  fun usesUnixTimestamps {hostOs, archiverVer} : bool =
    (hostOs = Unix orelse hostOs = NeXt) andalso archiverVer >= 11 andalso archiverVer <= 49

  fun encryptionToCode enc =
    case enc of
      NoEncryption => 0
    | StandardGarble => 1
    | Gost256 => 2
    | Gost256Long => 3
    | Gost40 => 4
    | UnknownEncryption n => n

  fun encryptionFromCode c =
    case c of
      0 => StandardGarble
    | 1 => StandardGarble
    | 2 => Gost256
    | 3 => Gost256Long
    | 4 => Gost40
    | n => UnknownEncryption n

  fun hasBit8 (w : Word8.word, mask : Word8.word) : bool =
    Word8.andb (w, mask) <> 0w0

  fun supportsAnsiPage (ver : int) : bool =
    (ver >= 9 andalso ver <= 49) orelse ver >= 100

  fun parseMainFlags {raw : Word8.word, archiverVer : int} : main_flags =
    let
      val bit2 = hasBit8 (raw, 0wx02)
      val ansiOk = supportsAnsiPage archiverVer
    in
      {raw = raw,
       garbled = hasBit8 (raw, 0wx01),
       oldSecured = bit2 andalso not ansiOk,
       ansiCodepage = bit2 andalso ansiOk,
       volume = hasBit8 (raw, 0wx04),
       arjProtect = hasBit8 (raw, 0wx08),
       pathSym = hasBit8 (raw, 0wx10),
       backup = hasBit8 (raw, 0wx20),
       secured = hasBit8 (raw, 0wx40),
       dualName = hasBit8 (raw, 0wx80)}
    end

  fun encodeMainFlagsByte (fl : main_flags) : Word8.word =
    let
      fun b (flag, mask) = if flag then mask else 0w0 : Word8.word
    in
      Word8.orb (b (#garbled fl, 0wx01),
      Word8.orb (b (#oldSecured fl orelse #ansiCodepage fl, 0wx02),
      Word8.orb (b (#volume fl, 0wx04),
      Word8.orb (b (#arjProtect fl, 0wx08),
      Word8.orb (b (#pathSym fl, 0wx10),
      Word8.orb (b (#backup fl, 0wx20),
      Word8.orb (b (#secured fl, 0wx40),
                 b (#dualName fl, 0wx80))))))))
    end

  fun parseLocalFlags (raw : Word8.word) : local_flags = {
    raw = raw,
    garbled = hasBit8 (raw, 0wx01),
    volume = hasBit8 (raw, 0wx04),
    extFile = hasBit8 (raw, 0wx08),
    pathSym = hasBit8 (raw, 0wx10),
    backup = hasBit8 (raw, 0wx20),
    dualName = hasBit8 (raw, 0wx80)
  }

  fun encodeLocalFlagsByte (fl : local_flags) : Word8.word =
    let
      fun b (flag, mask) = if flag then mask else 0w0 : Word8.word
    in
      Word8.orb (b (#garbled fl, 0wx01),
      Word8.orb (b (#volume fl, 0wx04),
      Word8.orb (b (#extFile fl, 0wx08),
      Word8.orb (b (#pathSym fl, 0wx10),
      Word8.orb (b (#backup fl, 0wx20),
                 b (#dualName fl, 0wx80))))))
    end

  (* ---- Extended Header Sub-Blocks ('U', 'O', 'o', 'E') ---- *)

  val uxSpecialId : Word8.word = 0wx55 (* 'U' *)
  val ownerNameId : Word8.word = 0wx4F (* 'O' *)
  val ownerNumId  : Word8.word = 0wx6F (* 'o' *)
  val os2EaId     : Word8.word = 0wx45 (* 'E' *)

  val maxU32 : IntInf.int = Word32.toLargeInt 0wxFFFFFFFF
  val zeroInf : IntInf.int = IntInf.fromInt 0

  fun checkU32 (label : string, v : IntInf.int) : Word32.word =
    if IntInf.< (v, zeroInf) orelse IntInf.> (v, maxU32) then
      raise Fail ("ArjFormat: " ^ label ^ " out of 32-bit unsigned range")
    else Word32.fromLargeInt v

  fun encodeUxBlock (uxId : int, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length payload
      val () =
        if n > 65535 then raise Fail "ArjFormat: UNIX special payload exceeds 65535 bytes"
        else ()
      val out = ByteBuf.new (n + 3)
      val idShifted = Word8.<< (Word8.fromInt uxId, 0w5)
      val () =
        if n < 31 then
          ByteBuf.pushByte (out, Word8.orb (idShifted, Word8.fromInt n))
        else
          (ByteBuf.pushByte (out, Word8.orb (idShifted, 0w31));
           ByteBuf.pushU16LE (out, n))
      val () = ByteBuf.pushBytes (out, payload)
    in
      ByteBuf.toVector out
    end

  fun encodeExtHeader (eh : ext_header) : Word8.word * Word8Vector.vector =
    case eh of
      ExtUnixSpecial ux =>
        (uxSpecialId,
         case ux of
           UxFifo => encodeUxBlock (0, Word8Vector.fromList [])
         | UxHardlink s => encodeUxBlock (1, Byte.stringToBytes s)
         | UxSymlink s => encodeUxBlock (2, Byte.stringToBytes s)
         | UxBlockDev v => encodeUxBlock (3, v)
         | UxCharDev v => encodeUxBlock (4, v)
         | UxUnknown {id, data} => encodeUxBlock (id, data))
    | ExtOwnerName {user, group} =>
        let
          val body =
            case group of
              NONE => user
            | SOME g => user ^ "\000" ^ g
          val n = Int.min (255, String.size body)
          val out = ByteBuf.new (n + 1)
        in
          ByteBuf.pushIntByte (out, n);
          ByteBuf.pushString (out, String.substring (body, 0, n));
          (ownerNameId, ByteBuf.toVector out)
        end
    | ExtOwnerNumeric {uid, gid} =>
        let val out = ByteBuf.new 9
        in
          ByteBuf.pushIntByte (out, 8);
          ByteBuf.pushU32LE (out, uid);
          ByteBuf.pushU32LE (out, gid);
          (ownerNumId, ByteBuf.toVector out)
        end
    | ExtOs2Ea {method, uncompressedSize, data} =>
        let val out = ByteBuf.new (3 + Word8Vector.length data)
        in
          ByteBuf.pushIntByte (out, method);
          ByteBuf.pushU16LE (out, uncompressedSize);
          ByteBuf.pushBytes (out, data);
          (os2EaId, ByteBuf.toVector out)
        end
    | ExtUnknown {id, data} => (id, data)

  fun decodeExtHeader (id : Word8.word, payload : Word8Vector.vector) : ext_header =
    let
      val n = Word8Vector.length payload
    in
      if id = uxSpecialId andalso n >= 1 then
        let
          val b0 = Word8Vector.sub (payload, 0)
          val uxId = Word8.toInt (Word8.>> (b0, 0w5))
          val sz0 = Word8.toInt (Word8.andb (b0, 0w31))
          val (dOff, dLen) =
            if sz0 = 31 then
              if n >= 3 then (3, Binary.getU16LE (payload, 1))
              else (n + 1, 0)
            else (1, sz0)
        in
          if dOff + dLen <= n then
            let val slice = Word8VectorSlice.slice (payload, dOff, SOME dLen)
            in
              ExtUnixSpecial
                (case uxId of
                   0 => UxFifo
                 | 1 => UxHardlink (Byte.unpackStringVec slice)
                 | 2 => UxSymlink (Byte.unpackStringVec slice)
                 | 3 => UxBlockDev (Word8VectorSlice.vector slice)
                 | 4 => UxCharDev (Word8VectorSlice.vector slice)
                 | k => UxUnknown {id = k, data = Word8VectorSlice.vector slice})
            end
          else ExtUnknown {id = id, data = payload}
        end
      else if id = ownerNameId andalso n >= 1 then
        let val ln = Word8.toInt (Word8Vector.sub (payload, 0))
        in
          if 1 + ln <= n then
            let
              val s = Byte.unpackStringVec (Word8VectorSlice.slice (payload, 1, SOME ln))
              fun findNul i =
                if i >= ln then NONE
                else if String.sub (s, i) = #"\000" then SOME i
                else findNul (i + 1)
            in
              case findNul 0 of
                NONE => ExtOwnerName {user = s, group = NONE}
              | SOME k =>
                  ExtOwnerName {
                    user = String.substring (s, 0, k),
                    group = SOME (String.substring (s, k + 1, ln - k - 1))
                  }
            end
          else ExtUnknown {id = id, data = payload}
        end
      else if id = ownerNumId andalso n >= 9 andalso Word8.toInt (Word8Vector.sub (payload, 0)) = 8 then
        ExtOwnerNumeric {
          uid = Binary.getU32LE (payload, 1),
          gid = Binary.getU32LE (payload, 5)
        }
      else if id = os2EaId andalso n >= 3 then
        ExtOs2Ea {
          method = Word8.toInt (Word8Vector.sub (payload, 0)),
          uncompressedSize = Binary.getU16LE (payload, 1),
          data = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 3, NONE))
        }
      else
        ExtUnknown {id = id, data = payload}
    end

  (* ---- Wire Serialization & Parsing ---- *)

  fun encodeText (enc : Encoding.scheme, s : string) : Word8Vector.vector =
    Encoding.encodeString (enc, s)
    handle Encoding.EncodingError _ => Byte.stringToBytes s

  fun decodeText (enc : Encoding.scheme, mode : Encoding.error_mode, v : Word8Vector.vector) : string =
    Encoding.decodeBytesWith (enc, mode, v)
    handle Encoding.EncodingError _ => Encoding.decodeBytesWith (enc, Encoding.Replace, v)

  fun pushExtHeaders (out : ByteBuf.t, exts : ext_header list) : unit =
    let
      fun emitOne eh =
        let
          val (id, payload) = encodeExtHeader eh
          val pLen = Word8Vector.length payload
          (* Chunk at 65000 bytes if ever larger than u16 *)
          fun emitChunk off =
            let
              val rem = pLen - off
              val take = Int.min (rem, 65000)
              val cont : Word8.word = if off + take < pLen then 0w1 else 0w0
              val blk = ByteBuf.new (take + 2)
              val () = ByteBuf.pushByte (blk, id)
              val () = ByteBuf.pushByte (blk, cont)
              val () = ByteBuf.pushSlice (blk, Word8VectorSlice.slice (payload, off, SOME take))
              val blkBytes = ByteBuf.toVector blk
              val crc = Crc32.compute blkBytes
            in
              ByteBuf.pushU16LE (out, Word8Vector.length blkBytes);
              ByteBuf.pushBytes (out, blkBytes);
              ByteBuf.pushU32LE (out, crc);
              if off + take < pLen then emitChunk (off + take) else ()
            end
        in
          emitChunk 0
        end
    in
      List.app emitOne exts;
      ByteBuf.pushU16LE (out, 0)
    end

  fun readCStr (v : Word8Vector.vector, off : int) : Word8Vector.vector * int =
    let
      val n = Word8Vector.length v
      fun scan i =
        if i >= n then (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME (n - off))), n)
        else if Word8Vector.sub (v, i) = 0w0 then
          (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME (i - off))), i + 1)
        else scan (i + 1)
    in
      if off >= n then (Word8Vector.fromList [], n) else scan off
    end

  fun decodeTimestamp (isUnix : bool, raw : Word32.word) : DateTime.plain option * DateTime.instant option =
    if raw = 0w0 then (NONE, NONE)
    else if isUnix then
      let val instOpt = ArchiveTime.unixU32ToInstant raw
      in (Option.map DateTime.instantToUtcPlain instOpt, instOpt) end
    else
      (ArchiveTime.decodeDosPacked32 raw, NONE)

  fun encodeMainHeader {header : main_header, encoding : Encoding.scheme} : Word8Vector.vector =
    let
      val nameBytes =
        if Word8Vector.length (#rawArchiveName header) > 0 then #rawArchiveName header
        else encodeText (encoding, #archiveName header)
      val commBytes =
        if Word8Vector.length (#rawComment header) > 0 then #rawComment header
        else encodeText (encoding, #comment header)
      val extra = #rawExtraData header
      val firstHdrSz =
        let val base = Int.max (minFirstHeaderSize, #firstHeaderSize header)
        in Int.max (base, if base >= extendedMainFirstHeaderSize then 34 + Word8Vector.length extra else 30 + Word8Vector.length extra) end
      val () =
        if firstHdrSz > 255 then
          raise Fail "ArjFormat: main header firstHeaderSize exceeds 255 bytes"
        else ()
      val basic = ByteBuf.new (firstHdrSz + Word8Vector.length nameBytes + Word8Vector.length commBytes + 4)
      val () = ByteBuf.pushIntByte (basic, firstHdrSz)
      val () = ByteBuf.pushIntByte (basic, #archiverVer header)
      val () = ByteBuf.pushIntByte (basic, #minVerToExtract header)
      val () = ByteBuf.pushIntByte (basic, hostOsToCode (#hostOs header))
      val () = ByteBuf.pushByte (basic, encodeMainFlagsByte (#flags header))
      val () = ByteBuf.pushIntByte (basic, #securityVer header)
      val () = ByteBuf.pushIntByte (basic, fileTypeToCode CommentHeader)
      val () = ByteBuf.pushByte (basic, #reserved header)
      val () = ByteBuf.pushU32LE (basic, #rawCreatedTime header)
      val () = ByteBuf.pushU32LE (basic, #rawModifiedTime header)
      val () = ByteBuf.pushU32LE (basic, checkU32 ("archiveSize", #archiveSize header))
      val () = ByteBuf.pushU32LE (basic, checkU32 ("securityEnvelopePos", #securityEnvelopePos header))
      val () = ByteBuf.pushU16LE (basic, #filespecPos header)
      val () = ByteBuf.pushU16LE (basic, #securityEnvelopeLen header)
      val () = ByteBuf.pushIntByte (basic, encryptionToCode (#encryption header))
      val () = ByteBuf.pushIntByte (basic, #lastChapter header)
      val () =
        if firstHdrSz >= extendedMainFirstHeaderSize then
          (ByteBuf.pushIntByte (basic, #protectionFactor header);
           ByteBuf.pushByte (basic, #flags2 header);
           ByteBuf.pushU16LE (basic, 0);
           ByteBuf.pushBytes (basic, extra))
        else
          ByteBuf.pushBytes (basic, extra)
      (* Pad if firstHdrSz exceeded written fixed+extra bytes *)
      val () =
        while ByteBuf.length basic < firstHdrSz do
          ByteBuf.pushIntByte (basic, 0)
      val () = ByteBuf.pushBytes (basic, nameBytes)
      val () = ByteBuf.pushIntByte (basic, 0)
      val () = ByteBuf.pushBytes (basic, commBytes)
      val () = ByteBuf.pushIntByte (basic, 0)
      val basicVec = ByteBuf.toVector basic
      val () =
        if Word8Vector.length basicVec > maxBasicHeaderSize then
          raise Fail "ArjFormat: encoded main basic header exceeds 2600 bytes"
        else ()
      val crc = Crc32.compute basicVec
      val out = ByteBuf.new (4 + Word8Vector.length basicVec + 8)
      val () = ByteBuf.pushU16LE (out, headerId)
      val () = ByteBuf.pushU16LE (out, Word8Vector.length basicVec)
      val () = ByteBuf.pushBytes (out, basicVec)
      val () = ByteBuf.pushU32LE (out, crc)
      val () = pushExtHeaders (out, #extendedHeaders header)
    in
      ByteBuf.toVector out
    end

  fun encodeLocalHeader {header : local_header, encoding : Encoding.scheme} : Word8Vector.vector =
    let
      val nameBytes =
        if Word8Vector.length (#rawName header) > 0 then #rawName header
        else encodeText (encoding, #name header)
      val commBytes =
        if Word8Vector.length (#rawComment header) > 0 then #rawComment header
        else encodeText (encoding, #comment header)
      val extra = #rawExtraData header
      val isUnix = usesUnixTimestamps {hostOs = #hostOs header, archiverVer = #archiverVer header}
      val hasAtimeCtime = Option.isSome (#atimeUtc header) orelse Option.isSome (#ctimeUtc header)
                          orelse Option.isSome (#atimeDos header) orelse Option.isSome (#ctimeDos header)
                          orelse Option.isSome (#origSizeFull header)
      val wantFirst =
        if #firstHeaderSize header >= r9LocalFirstHeaderSize orelse hasAtimeCtime then
          Int.max (r9LocalFirstHeaderSize, 46 + Word8Vector.length extra)
        else if #extFile (#flags header) orelse IntInf.> (#extFilePos header, 0) then
          Int.max (34, 34 + Word8Vector.length extra)
        else
          Int.max (minFirstHeaderSize, 30 + Word8Vector.length extra)
      val () =
        if wantFirst > 255 then
          raise Fail "ArjFormat: local header firstHeaderSize exceeds 255 bytes"
        else ()

      fun encodeOptTime (dosOpt, utcOpt) : Word32.word =
        if isUnix then
          case utcOpt of
            SOME inst => ArchiveTime.instantToUnixU32 inst
          | NONE =>
              (case dosOpt of
                 SOME p => ArchiveTime.instantToUnixU32 (DateTime.instantFromUtcPlain p)
               | NONE => 0w0)
        else
          case dosOpt of
            SOME p => ArchiveTime.encodeDosPacked32 p
          | NONE =>
              (case utcOpt of
                 SOME inst => ArchiveTime.encodeDosPacked32 (DateTime.instantToUtcPlain inst)
               | NONE => 0w0)

      val basic = ByteBuf.new (wantFirst + Word8Vector.length nameBytes + Word8Vector.length commBytes + 4)
      val () = ByteBuf.pushIntByte (basic, wantFirst)
      val () = ByteBuf.pushIntByte (basic, #archiverVer header)
      val () = ByteBuf.pushIntByte (basic, #minVerToExtract header)
      val () = ByteBuf.pushIntByte (basic, hostOsToCode (#hostOs header))
      val () = ByteBuf.pushByte (basic, encodeLocalFlagsByte (#flags header))
      val () = ByteBuf.pushIntByte (basic, methodToCode (#method header))
      val () = ByteBuf.pushIntByte (basic, fileTypeToCode (#fileType header))
      val () = ByteBuf.pushByte (basic, #passwordModifier header)
      val () = ByteBuf.pushU32LE (basic, #rawMtime header)
      val () = ByteBuf.pushU32LE (basic, checkU32 ("compressedSize", #compressedSize header))
      val () = ByteBuf.pushU32LE (basic, checkU32 ("uncompressedSize", #uncompressedSize header))
      val () = ByteBuf.pushU32LE (basic, #crc32 header)
      val () = ByteBuf.pushU16LE (basic, #filespecPos header)
      val () = ByteBuf.pushU16LE (basic, Word32.toInt (Word32.andb (#fileMode header, 0wxFFFF)))
      val () = ByteBuf.pushIntByte (basic, #firstChapter header)
      val () = ByteBuf.pushIntByte (basic, #lastChapter header)
      val () =
        if wantFirst >= r9LocalFirstHeaderSize then
          (ByteBuf.pushU32LE (basic, checkU32 ("extFilePos", #extFilePos header));
           ByteBuf.pushU32LE (basic, encodeOptTime (#atimeDos header, #atimeUtc header));
           ByteBuf.pushU32LE (basic, encodeOptTime (#ctimeDos header, #ctimeUtc header));
           ByteBuf.pushU32LE (basic, checkU32 ("origSizeFull", Option.getOpt (#origSizeFull header, zeroInf)));
           ByteBuf.pushBytes (basic, extra))
        else if wantFirst >= 34 andalso (#extFile (#flags header) orelse IntInf.> (#extFilePos header, zeroInf)) then
          (ByteBuf.pushU32LE (basic, checkU32 ("extFilePos", #extFilePos header));
           ByteBuf.pushBytes (basic, extra))
        else
          ByteBuf.pushBytes (basic, extra)
      val () =
        while ByteBuf.length basic < wantFirst do
          ByteBuf.pushIntByte (basic, 0)
      val () = ByteBuf.pushBytes (basic, nameBytes)
      val () = ByteBuf.pushIntByte (basic, 0)
      val () = ByteBuf.pushBytes (basic, commBytes)
      val () = ByteBuf.pushIntByte (basic, 0)
      val basicVec = ByteBuf.toVector basic
      val () =
        if Word8Vector.length basicVec > maxBasicHeaderSize then
          raise Fail "ArjFormat: encoded local basic header exceeds 2600 bytes"
        else ()
      val crc = Crc32.compute basicVec
      val out = ByteBuf.new (4 + Word8Vector.length basicVec + 8)
      val () = ByteBuf.pushU16LE (out, headerId)
      val () = ByteBuf.pushU16LE (out, Word8Vector.length basicVec)
      val () = ByteBuf.pushBytes (out, basicVec)
      val () = ByteBuf.pushU32LE (out, crc)
      val () = pushExtHeaders (out, #extendedHeaders header)
    in
      ByteBuf.toVector out
    end

  fun parseMainHeaderBasic {basicBytes, headerCrc32, extendedHeaders, encodingOverride, textErrorMode} : main_header =
    let
      val bLen = Word8Vector.length basicBytes
      val () =
        if bLen < minFirstHeaderSize + 2 orelse bLen > maxBasicHeaderSize then
          raise Fail "ArjFormat: main basic header length out of bounds"
        else ()
      val firstHdrSz = Word8.toInt (Word8Vector.sub (basicBytes, 0))
      val () =
        if firstHdrSz < minFirstHeaderSize orelse firstHdrSz > bLen - 2 then
          raise Fail "ArjFormat: main firstHeaderSize out of bounds"
        else ()
      val archVer = Word8.toInt (Word8Vector.sub (basicBytes, 1))
      val minVer = Word8.toInt (Word8Vector.sub (basicBytes, 2))
      val os = hostOsFromCode (Word8.toInt (Word8Vector.sub (basicBytes, 3)))
      val flagsRaw = Word8Vector.sub (basicBytes, 4)
      val flags = parseMainFlags {raw = flagsRaw, archiverVer = archVer}
      val secVer = Word8.toInt (Word8Vector.sub (basicBytes, 5))
      val reserved = Word8Vector.sub (basicBytes, 7)
      val rawCreated = Binary.getU32LE (basicBytes, 8)
      val rawMod = Binary.getU32LE (basicBytes, 12)
      val archSz = Word32.toLargeInt (Binary.getU32LE (basicBytes, 16))
      val secPos = Word32.toLargeInt (Binary.getU32LE (basicBytes, 20))
      val fspecPos = Binary.getU16LE (basicBytes, 24)
      val secLen = Binary.getU16LE (basicBytes, 26)
      val encByte = Word8.toInt (Word8Vector.sub (basicBytes, 28))
      val lastChap = Word8.toInt (Word8Vector.sub (basicBytes, 29))
      val hasEncField = (archVer >= 8 andalso archVer <= 49) orelse archVer >= 100
      val enc =
        if not (#garbled flags) then NoEncryption
        else if hasEncField then encryptionFromCode (encByte mod 16)
        else StandardGarble
      val (protFactor, flags2, rawExtra) =
        if firstHdrSz >= extendedMainFirstHeaderSize then
          (Word8.toInt (Word8Vector.sub (basicBytes, 30)),
           Word8Vector.sub (basicBytes, 31),
           Word8VectorSlice.vector (Word8VectorSlice.slice (basicBytes, 34, SOME (firstHdrSz - 34))))
        else
          (0, 0w0, Word8VectorSlice.vector (Word8VectorSlice.slice (basicBytes, 30, SOME (firstHdrSz - 30))))
      val isUnix = usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val (cDos, cUtc) = decodeTimestamp (isUnix, rawCreated)
      val (mDos, mUtc) =
        if archVer >= 6 andalso not (#oldSecured flags) then decodeTimestamp (isUnix, rawMod)
        else (NONE, NONE)
      val encScheme =
        case encodingOverride of
          SOME s => s
        | NONE => if #ansiCodepage flags then Encoding.Windows1252 else Encoding.Cp437
      val (rawName, nextOff) = readCStr (basicBytes, firstHdrSz)
      val (rawComm, _) = readCStr (basicBytes, nextOff)
      val name0 = decodeText (encScheme, textErrorMode, rawName)
      val name = if #pathSym flags then name0 else ArchivePath.normalizeSeparators name0
      val comm = decodeText (encScheme, textErrorMode, rawComm)
    in
      {firstHeaderSize = firstHdrSz,
       archiverVer = archVer,
       minVerToExtract = minVer,
       hostOs = os,
       flags = flags,
       securityVer = secVer,
       reserved = reserved,
       rawCreatedTime = rawCreated,
       rawModifiedTime = rawMod,
       createdDos = cDos,
       createdUtc = cUtc,
       modifiedDos = mDos,
       modifiedUtc = mUtc,
       archiveSize = archSz,
       securityEnvelopePos = secPos,
       filespecPos = fspecPos,
       securityEnvelopeLen = secLen,
       encryption = enc,
       lastChapter = if hasEncField then lastChap else 0,
       protectionFactor = protFactor,
       flags2 = flags2,
       rawExtraData = rawExtra,
       archiveName = name,
       rawArchiveName = rawName,
       comment = comm,
       rawComment = rawComm,
       headerCrc32 = headerCrc32,
       extendedHeaders = extendedHeaders}
    end

  fun parseLocalHeaderBasic {basicBytes, headerCrc32, extendedHeaders, mainAnsiCodepage,
                             mainDualName, encodingOverride, textErrorMode} : local_header =
    let
      val bLen = Word8Vector.length basicBytes
      val () =
        if bLen < minFirstHeaderSize + 2 orelse bLen > maxBasicHeaderSize then
          raise Fail "ArjFormat: local basic header length out of bounds"
        else ()
      val firstHdrSz = Word8.toInt (Word8Vector.sub (basicBytes, 0))
      val () =
        if firstHdrSz < minFirstHeaderSize orelse firstHdrSz > bLen - 2 then
          raise Fail "ArjFormat: local firstHeaderSize out of bounds"
        else ()
      val archVer = Word8.toInt (Word8Vector.sub (basicBytes, 1))
      val minVer = Word8.toInt (Word8Vector.sub (basicBytes, 2))
      val os = hostOsFromCode (Word8.toInt (Word8Vector.sub (basicBytes, 3)))
      val flags = parseLocalFlags (Word8Vector.sub (basicBytes, 4))
      val meth = methodFromCode (Word8.toInt (Word8Vector.sub (basicBytes, 5)))
      val ft = fileTypeFromCode (Word8.toInt (Word8Vector.sub (basicBytes, 6)))
      val pwMod = Word8Vector.sub (basicBytes, 7)
      val rawMtime = Binary.getU32LE (basicBytes, 8)
      val compSz = Word32.toLargeInt (Binary.getU32LE (basicBytes, 12))
      val origSz = Word32.toLargeInt (Binary.getU32LE (basicBytes, 16))
      val crc = Binary.getU32LE (basicBytes, 20)
      val fspecPos = Binary.getU16LE (basicBytes, 24)
      val fMode = Word32.fromInt (Binary.getU16LE (basicBytes, 26))
      val supportsChapters = (archVer >= 8 andalso archVer <= 49) orelse archVer >= 100
      val firstChap = if supportsChapters then Word8.toInt (Word8Vector.sub (basicBytes, 28)) else 0
      val lastChap = if supportsChapters then Word8.toInt (Word8Vector.sub (basicBytes, 29)) else 0
      val isUnix = usesUnixTimestamps {hostOs = os, archiverVer = archVer}
      val (mDos, mUtc) = decodeTimestamp (isUnix, rawMtime)

      val (extPos, aDos, aUtc, cDos, cUtc, origFull, rawExtra) =
        if firstHdrSz >= r9LocalFirstHeaderSize then
          let
            val ep = Word32.toLargeInt (Binary.getU32LE (basicBytes, 30))
            val (ad, au) = decodeTimestamp (isUnix, Binary.getU32LE (basicBytes, 34))
            val (cd, cu) = decodeTimestamp (isUnix, Binary.getU32LE (basicBytes, 38))
            val ofull = Binary.getU32LE (basicBytes, 42)
            val ofOpt = if ofull = 0w0 then NONE else SOME (Word32.toLargeInt ofull)
            val ex = Word8VectorSlice.vector (Word8VectorSlice.slice (basicBytes, 46, SOME (firstHdrSz - 46)))
          in
            (ep, ad, au, cd, cu, ofOpt, ex)
          end
        else if firstHdrSz >= 34 andalso #extFile flags then
          let
            val ep = Word32.toLargeInt (Binary.getU32LE (basicBytes, 30))
            val ex = Word8VectorSlice.vector (Word8VectorSlice.slice (basicBytes, 34, SOME (firstHdrSz - 34)))
          in
            (ep, NONE, NONE, NONE, NONE, NONE, ex)
          end
        else
          (IntInf.fromInt 0, NONE, NONE, NONE, NONE, NONE,
           Word8VectorSlice.vector (Word8VectorSlice.slice (basicBytes, 30, SOME (firstHdrSz - 30))))

      val encScheme =
        case encodingOverride of
          SOME s => s
        | NONE => if mainAnsiCodepage then Encoding.Windows1252 else Encoding.Cp437
      val (rawName0, nextOff) = readCStr (basicBytes, firstHdrSz)
      val (rawComm0, _) = readCStr (basicBytes, nextOff)
      val isDual = mainDualName orelse #dualName flags
      val (rawName, rawComm, altOpt) =
        if isDual andalso Word8Vector.length rawComm0 > 0 then
          let val shortName = decodeText (encScheme, textErrorMode, rawName0)
          in (rawComm0, Word8Vector.fromList [], SOME (ArchivePath.normalizeSeparators shortName)) end
        else
          (rawName0, rawComm0, NONE)
      val name0 = decodeText (encScheme, textErrorMode, rawName)
      val name = if #pathSym flags then name0 else ArchivePath.normalizeSeparators name0
      val comm = decodeText (encScheme, textErrorMode, rawComm)
    in
      {firstHeaderSize = firstHdrSz,
       archiverVer = archVer,
       minVerToExtract = minVer,
       hostOs = os,
       flags = flags,
       method = meth,
       fileType = ft,
       passwordModifier = pwMod,
       rawMtime = rawMtime,
       mtimeDos = mDos,
       mtimeUtc = mUtc,
       atimeDos = aDos,
       atimeUtc = aUtc,
       ctimeDos = cDos,
       ctimeUtc = cUtc,
       compressedSize = compSz,
       uncompressedSize = origSz,
       crc32 = crc,
       filespecPos = fspecPos,
       fileMode = fMode,
       firstChapter = firstChap,
       lastChapter = lastChap,
       extFilePos = extPos,
       origSizeFull = origFull,
       rawExtraData = rawExtra,
       name = name,
       rawName = rawName,
       altName = altOpt,
       comment = comm,
       rawComment = rawComm,
       headerCrc32 = headerCrc32,
       extendedHeaders = extendedHeaders}
    end

  val endOfArchiveMarker : Word8Vector.vector =
    Word8Vector.fromList [0wx60, 0wxEA, 0wx00, 0wx00]
end
