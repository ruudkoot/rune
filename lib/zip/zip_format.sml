(* PKWARE APPNOTE.TXT 6.3.10 wire-format types, structured extra fields,
   MS-DOS / Info-ZIP / NTFS `lib/calendar` timestamp codecs, POSIX/DOS file
   attributes, and Zip-Slip path hygiene.

   Implements: ZIP_FORMAT *)
structure ZipFormat :> ZIP_FORMAT =
struct
  datatype method =
      Store
    | Deflate
    | Deflate64
    | Bzip2
    | Lzma
    | Zstd
    | WinZipAes
    | UnknownMethod of int

  datatype host_os =
      Dos
    | Unix
    | Ntfs
    | Fat32
    | MacOsX
    | OtherOs of int

  datatype entry_kind =
      File
    | Directory
    | Symlink
    | OtherKind of Word32.word

  datatype aes_strength = Aes128 | Aes192 | Aes256

  datatype encryption =
      NoEncryption
    | TraditionalZipCrypto
    | WinZipAe1 of aes_strength
    | WinZipAe2 of aes_strength
    | StrongEncryption

  type flags = {
    raw : Word32.word,
    encrypted : bool,
    lzmaEosMarker : bool,
    dataDescriptor : bool,
    strongEncryption : bool,
    utf8 : bool,
    centralDirEncrypted : bool
  }

  datatype extra_field =
      ExtraZip64 of {
        uncompressedSize : IntInf.int option,
        compressedSize : IntInf.int option,
        localHeaderOffset : IntInf.int option,
        diskStart : Word32.word option
      }
    | ExtraNtfs of {
        mtime : DateTime.instant,
        atime : DateTime.instant,
        ctime : DateTime.instant
      }
    | ExtraExtendedTimestamp of {
        mtime : DateTime.instant option,
        atime : DateTime.instant option,
        ctime : DateTime.instant option
      }
    | ExtraUnixNew of {
        uid : IntInf.int,
        gid : IntInf.int
      }
    | ExtraUnicodePath of {
        nameCrc32 : Word32.word,
        unicodeName : string
      }
    | ExtraUnicodeComment of {
        commentCrc32 : Word32.word,
        unicodeComment : string
      }
    | ExtraWinZipAes of {
        aeVersion : int,
        strength : aes_strength,
        actualMethod : method
      }
    | ExtraJarMarker
    | ExtraUnknown of {
        id : int,
        data : Word8Vector.vector
      }

  datatype path_issue =
      EmptyPath
    | NulByte
    | AbsolutePath
    | DrivePrefix
    | ParentTraversal
    | ControlCharacter

  datatype path_check =
      SafePath of string
    | UnsafePath of path_issue

  fun methodToCode m =
    case m of
      Store => 0
    | Deflate => 8
    | Deflate64 => 9
    | Bzip2 => 12
    | Lzma => 14
    | Zstd => 93
    | WinZipAes => 99
    | UnknownMethod n => n

  fun methodFromCode c =
    case c of
      0 => Store
    | 8 => Deflate
    | 9 => Deflate64
    | 12 => Bzip2
    | 14 => Lzma
    | 20 => Zstd (* deprecated WinZip Zstd alias *)
    | 93 => Zstd
    | 99 => WinZipAes
    | n => UnknownMethod n

  fun methodName m =
    case m of
      Store => "Store"
    | Deflate => "Deflate"
    | Deflate64 => "Deflate64"
    | Bzip2 => "BZip2"
    | Lzma => "LZMA"
    | Zstd => "Zstd"
    | WinZipAes => "WinZip-AES"
    | UnknownMethod n => "Method(" ^ Int.toString n ^ ")"

  fun hostOsToCode os =
    case os of
      Dos => 0
    | Unix => 3
    | Ntfs => 10
    | Fat32 => 14
    | MacOsX => 19
    | OtherOs n => n

  fun hostOsFromCode c =
    case c of
      0 => Dos
    | 3 => Unix
    | 10 => Ntfs
    | 14 => Fat32
    | 19 => MacOsX
    | n => OtherOs n

  fun hasBit (w : Word32.word, bit : word) : bool =
    Word32.andb (Word32.>> (w, bit), 0w1) <> 0w0

  fun parseFlags (raw : int) : flags =
    let val w = Word32.andb (Word32.fromInt raw, 0wxFFFF)
    in
      {raw = w,
       encrypted = hasBit (w, 0w0),
       lzmaEosMarker = hasBit (w, 0w1),
       dataDescriptor = hasBit (w, 0w3),
       strongEncryption = hasBit (w, 0w6),
       utf8 = hasBit (w, 0w11),
       centralDirEncrypted = hasBit (w, 0w13)}
    end

  (* ---- Timestamps ---- *)

  val dosEpoch : DateTime.plain =
    DateTime.makePlain (CivilDate.fromYmd {year = 1980, month = 1, day = 1}, TimeOfDay.midnight)

  fun clamp (lo, hi, v) = if v < lo then lo else if v > hi then hi else v

  fun decodeDosDateTime {dosDate, dosTime} : DateTime.plain =
    let
      val wDate = Word.fromInt dosDate
      val wTime = Word.fromInt dosTime
      val year = 1980 + Word.toInt (Word.andb (Word.>> (wDate, 0w9), 0w127))
      val month = clamp (1, 12, Word.toInt (Word.andb (Word.>> (wDate, 0w5), 0w15)))
      val maxDay = CivilDate.daysInMonth (year, month)
      val day = clamp (1, maxDay, Word.toInt (Word.andb (wDate, 0w31)))
      val hour = clamp (0, 23, Word.toInt (Word.andb (Word.>> (wTime, 0w11), 0w31)))
      val minute = clamp (0, 59, Word.toInt (Word.andb (Word.>> (wTime, 0w5), 0w63)))
      val second = clamp (0, 58, 2 * Word.toInt (Word.andb (wTime, 0w31)))
      val d = CivilDate.fromYmd {year = year, month = month, day = day}
      val t = TimeOfDay.fromHms {hour = hour, minute = minute, second = second}
    in
      DateTime.makePlain (d, t)
    end

  fun encodeDosDateTime (p : DateTime.plain) : {dosDate : int, dosTime : int} =
    let
      val {year, month, day} = CivilDate.toYmd (DateTime.plainDate p)
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime p)
      val (y, mo, da, h, mi, s) =
        if year < 1980 then (1980, 1, 1, 0, 0, 0)
        else if year > 2107 then (2107, 12, 31, 23, 59, 58)
        else (year, month, day, hour, minute, second)
      val dosDate = (y - 1980) * 512 + mo * 32 + da
      val dosTime = h * 2048 + mi * 32 + (s div 2)
    in
      {dosDate = dosDate, dosTime = dosTime}
    end

  (* 11644473600 seconds between 1601-01-01T00:00:00Z and 1970-01-01T00:00:00Z *)
  val ntfsEpochDeltaTicks : IntInf.int =
    IntInf.* (IntInf.fromInt 11644473600, IntInf.fromInt 10000000)

  fun ntfsTicksToInstant (ticks : IntInf.int) : DateTime.instant =
    let
      val deltaTicks = IntInf.- (ticks, ntfsEpochDeltaTicks)
      val nanos = IntInf.* (deltaTicks, IntInf.fromInt 100)
    in
      DateTime.instantFromEpochNanos nanos
    end

  fun instantToNtfsTicks (inst : DateTime.instant) : IntInf.int =
    let
      val nanos = DateTime.instantToEpochNanos inst
      val ticks = IntInf.div (nanos, IntInf.fromInt 100)
    in
      IntInf.+ (ticks, ntfsEpochDeltaTicks)
    end

  (* ---- Extra Fields ---- *)

  fun readVarUIntLE (v : Word8Vector.vector, off : int, n : int) : IntInf.int =
    let
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val b = IntInf.fromInt (Word8.toInt (Word8Vector.sub (v, off + i)))
          in go (i - 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), b)) end
    in
      go (n - 1, IntInf.fromInt 0)
    end

  fun writeVarUIntLE (buf : ByteBuf.t, v : IntInf.int) : unit =
    if IntInf.<= (v, IntInf.fromInt 0) then
      (ByteBuf.pushIntByte (buf, 4); ByteBuf.pushU32LE (buf, 0w0))
    else
      let
        fun toBytes (x, acc) =
          if x = IntInf.fromInt 0 then List.rev acc
          else
            let val b = IntInf.toInt (IntInf.rem (x, IntInf.fromInt 256))
            in toBytes (IntInf.quot (x, IntInf.fromInt 256), b :: acc) end
        val bs = toBytes (v, [])
        val n = Int.max (4, List.length bs)
        val () = ByteBuf.pushIntByte (buf, n)
        val () = List.app (fn b => ByteBuf.pushIntByte (buf, b)) bs
        fun pad k = if k >= n then () else (ByteBuf.pushIntByte (buf, 0); pad (k + 1))
      in
        pad (List.length bs)
      end

  fun parseExtraFields {raw, isCentral, needUncomp64, needComp64, needOffset64, needDisk64} : extra_field list =
    let
      val total = Word8Vector.length raw

      fun parseZip64 (off, len) =
        let
          val stop = off + len
          val cur = ref off
          fun take64 needed =
            if needed andalso !cur + 8 <= stop then
              let val x = Binary.getU64LE (raw, !cur)
              in cur := !cur + 8; SOME x end
            else NONE
          val u = take64 needUncomp64
          val c = take64 needComp64
          val o' = take64 (isCentral andalso needOffset64)
          val d =
            if isCentral andalso needDisk64 andalso !cur + 4 <= stop then
              let val x = Binary.getU32LE (raw, !cur)
              in cur := !cur + 4; SOME x end
            else NONE
        in
          ExtraZip64 {uncompressedSize = u, compressedSize = c, localHeaderOffset = o', diskStart = d}
        end

      fun parseNtfs (off, len) =
        let
          val stop = off + len
          fun scan p =
            if p + 4 > stop then NONE
            else
              let
                val tag = Binary.getU16LE (raw, p)
                val sz = Binary.getU16LE (raw, p + 2)
                val dataP = p + 4
              in
                if dataP + sz > stop then NONE
                else if tag = 0x0001 andalso sz >= 24 then
                  SOME (ExtraNtfs {
                    mtime = ntfsTicksToInstant (Binary.getU64LE (raw, dataP)),
                    atime = ntfsTicksToInstant (Binary.getU64LE (raw, dataP + 8)),
                    ctime = ntfsTicksToInstant (Binary.getU64LE (raw, dataP + 16))
                  })
                else scan (dataP + sz)
              end
        in
          if len < 4 then NONE else scan (off + 4)
        end

      fun parseExtTime (off, len) =
        if len < 1 then NONE
        else
          let
            val flg = Word8.toInt (Word8Vector.sub (raw, off))
            val hasM = (flg mod 2) = 1
            val hasA = ((flg div 2) mod 2) = 1
            val hasC = ((flg div 4) mod 2) = 1
            val stop = off + len
            val cur = ref (off + 1)
            fun readSec flag =
              if flag andalso !cur + 4 <= stop then
                let
                  val s = IntInf.fromInt (Int32.toInt (Binary.getI32LE (raw, !cur)))
                  val () = cur := !cur + 4
                in
                  SOME (DateTime.instantFromEpochSeconds (s, 0))
                end
              else NONE
            val m = readSec hasM
            val a = if isCentral then NONE else readSec hasA
            val c = if isCentral then NONE else readSec hasC
          in
            SOME (ExtraExtendedTimestamp {mtime = m, atime = a, ctime = c})
          end

      fun parseUnixNew (off, len) =
        if len < 3 then NONE
        else
          let
            val ver = Word8.toInt (Word8Vector.sub (raw, off))
            val uidLen = Word8.toInt (Word8Vector.sub (raw, off + 1))
          in
            if ver <> 1 orelse off + 2 + uidLen + 1 > off + len then NONE
            else
              let
                val gidLen = Word8.toInt (Word8Vector.sub (raw, off + 2 + uidLen))
              in
                if off + 2 + uidLen + 1 + gidLen > off + len then NONE
                else
                  SOME (ExtraUnixNew {
                    uid = readVarUIntLE (raw, off + 2, uidLen),
                    gid = readVarUIntLE (raw, off + 3 + uidLen, gidLen)
                  })
              end
          end

      fun parseUnicode (off, len, isPath) =
        if len < 5 then NONE
        else
          let
            val ver = Word8.toInt (Word8Vector.sub (raw, off))
          in
            if ver <> 1 then NONE
            else
              let
                val crc = Binary.getU32LE (raw, off + 1)
                val txt = Byte.unpackStringVec (Word8VectorSlice.slice (raw, off + 5, SOME (len - 5)))
              in
                if isPath then SOME (ExtraUnicodePath {nameCrc32 = crc, unicodeName = txt})
                else SOME (ExtraUnicodeComment {commentCrc32 = crc, unicodeComment = txt})
              end
          end

      fun parseWinZipAes (off, len) =
        if len < 7 then NONE
        else
          let
            val ver = Binary.getU16LE (raw, off)
            val v0 = Word8Vector.sub (raw, off + 2)
            val v1 = Word8Vector.sub (raw, off + 3)
            val sByte = Word8.toInt (Word8Vector.sub (raw, off + 4))
            val meth = methodFromCode (Binary.getU16LE (raw, off + 5))
          in
            if (ver = 1 orelse ver = 2) andalso v0 = 0wx41 andalso v1 = 0wx45 then
              case sByte of
                1 => SOME (ExtraWinZipAes {aeVersion = ver, strength = Aes128, actualMethod = meth})
              | 2 => SOME (ExtraWinZipAes {aeVersion = ver, strength = Aes192, actualMethod = meth})
              | 3 => SOME (ExtraWinZipAes {aeVersion = ver, strength = Aes256, actualMethod = meth})
              | _ => NONE
            else NONE
          end

      fun loop (p, acc) =
        if p + 4 > total then List.rev acc
        else
          let
            val id = Binary.getU16LE (raw, p)
            val sz = Binary.getU16LE (raw, p + 2)
            val dOff = p + 4
          in
            if dOff + sz > total then List.rev acc
            else
              let
                fun fallback () =
                  ExtraUnknown {
                    id = id,
                    data = Word8VectorSlice.vector (Word8VectorSlice.slice (raw, dOff, SOME sz))
                  }
                val item =
                  case id of
                    0x0001 => parseZip64 (dOff, sz)
                  | 0x000A => (case parseNtfs (dOff, sz) of SOME x => x | NONE => fallback ())
                  | 0x5455 => (case parseExtTime (dOff, sz) of SOME x => x | NONE => fallback ())
                  | 0x7875 => (case parseUnixNew (dOff, sz) of SOME x => x | NONE => fallback ())
                  | 0x7075 => (case parseUnicode (dOff, sz, true) of SOME x => x | NONE => fallback ())
                  | 0x6375 => (case parseUnicode (dOff, sz, false) of SOME x => x | NONE => fallback ())
                  | 0x9901 => (case parseWinZipAes (dOff, sz) of SOME x => x | NONE => fallback ())
                  | 0xCAFE => if sz = 0 then ExtraJarMarker else fallback ()
                  | _ => fallback ()
              in
                loop (dOff + sz, item :: acc)
              end
          end
    in
      loop (0, [])
    end

  fun encodeExtraFields {isCentral, fields} : Word8Vector.vector =
    let
      val out = ByteBuf.new 64
      fun pushBlock (id : int, payload : Word8Vector.vector) =
        (ByteBuf.pushU16LE (out, id);
         ByteBuf.pushU16LE (out, Word8Vector.length payload);
         ByteBuf.pushBytes (out, payload))

      fun emitOne f =
        case f of
          ExtraZip64 {uncompressedSize, compressedSize, localHeaderOffset, diskStart} =>
            let
              val b = ByteBuf.new 32
              val () = case uncompressedSize of SOME x => ByteBuf.pushU64LE (b, x) | NONE => ()
              val () = case compressedSize of SOME x => ByteBuf.pushU64LE (b, x) | NONE => ()
              val () =
                if isCentral then
                  (case localHeaderOffset of SOME x => ByteBuf.pushU64LE (b, x) | NONE => ();
                   case diskStart of SOME x => ByteBuf.pushU32LE (b, x) | NONE => ())
                else ()
            in
              if ByteBuf.length b > 0 then pushBlock (0x0001, ByteBuf.toVector b) else ()
            end
        | ExtraNtfs {mtime, atime, ctime} =>
            let val b = ByteBuf.new 32
            in
              ByteBuf.pushU32LE (b, 0w0);
              ByteBuf.pushU16LE (b, 0x0001);
              ByteBuf.pushU16LE (b, 24);
              ByteBuf.pushU64LE (b, instantToNtfsTicks mtime);
              ByteBuf.pushU64LE (b, instantToNtfsTicks atime);
              ByteBuf.pushU64LE (b, instantToNtfsTicks ctime);
              pushBlock (0x000A, ByteBuf.toVector b)
            end
        | ExtraExtendedTimestamp {mtime, atime, ctime} =>
            let
              val b = ByteBuf.new 16
              val flg =
                (if Option.isSome mtime then 1 else 0) +
                (if Option.isSome atime then 2 else 0) +
                (if Option.isSome ctime then 4 else 0)
              fun pushInst inst =
                let val (secs, _) = DateTime.instantToEpochSeconds inst
                in ByteBuf.pushU32LE (b, Word32.fromLargeInt secs) end
            in
              if flg = 0 then ()
              else
                (ByteBuf.pushIntByte (b, flg);
                 (case mtime of SOME t => pushInst t | NONE => ());
                 if not isCentral then
                   ((case atime of SOME t => pushInst t | NONE => ());
                    (case ctime of SOME t => pushInst t | NONE => ()))
                 else ();
                 pushBlock (0x5455, ByteBuf.toVector b))
            end
        | ExtraUnixNew {uid, gid} =>
            let val b = ByteBuf.new 16
            in
              ByteBuf.pushIntByte (b, 1);
              writeVarUIntLE (b, uid);
              writeVarUIntLE (b, gid);
              pushBlock (0x7875, ByteBuf.toVector b)
            end
        | ExtraUnicodePath {nameCrc32, unicodeName} =>
            let val b = ByteBuf.new (5 + String.size unicodeName)
            in
              ByteBuf.pushIntByte (b, 1);
              ByteBuf.pushU32LE (b, nameCrc32);
              ByteBuf.pushString (b, unicodeName);
              pushBlock (0x7075, ByteBuf.toVector b)
            end
        | ExtraUnicodeComment {commentCrc32, unicodeComment} =>
            let val b = ByteBuf.new (5 + String.size unicodeComment)
            in
              ByteBuf.pushIntByte (b, 1);
              ByteBuf.pushU32LE (b, commentCrc32);
              ByteBuf.pushString (b, unicodeComment);
              pushBlock (0x6375, ByteBuf.toVector b)
            end
        | ExtraWinZipAes {aeVersion, strength, actualMethod} =>
            let
              val b = ByteBuf.new 7
              val sCode = case strength of Aes128 => 1 | Aes192 => 2 | Aes256 => 3
            in
              ByteBuf.pushU16LE (b, aeVersion);
              ByteBuf.pushByte (b, 0wx41);
              ByteBuf.pushByte (b, 0wx45);
              ByteBuf.pushIntByte (b, sCode);
              ByteBuf.pushU16LE (b, methodToCode actualMethod);
              pushBlock (0x9901, ByteBuf.toVector b)
            end
        | ExtraJarMarker =>
            pushBlock (0xCAFE, Word8Vector.fromList [])
        | ExtraUnknown {id, data} =>
            pushBlock (id, data)
    in
      List.app emitOne fields;
      ByteBuf.toVector out
    end

  (* ---- Permissions & Path Safety ---- *)

  val sIfmt : Word32.word = 0wxF000
  val sIfdir : Word32.word = 0wx4000
  val sIfreg : Word32.word = 0wx8000
  val sIflnk : Word32.word = 0wxA000

  fun unixMode {hostOs, externalAttrs} : Word32.word option =
    let
      val hi = Word32.>> (externalAttrs, 0w16)
    in
      case hostOs of
        Unix => if hi <> 0w0 then SOME hi else NONE
      | MacOsX => if hi <> 0w0 then SOME hi else NONE
      | _ =>
          let val ft = Word32.andb (hi, sIfmt)
          in
            if ft = sIfreg orelse ft = sIfdir orelse ft = sIflnk then SOME hi
            else NONE
          end
    end

  fun decodeEntryKind {name, hostOs, externalAttrs} : entry_kind =
    case unixMode {hostOs = hostOs, externalAttrs = externalAttrs} of
      SOME m =>
        let val ft = Word32.andb (m, sIfmt)
        in
          if ft = sIflnk then Symlink
          else if ft = sIfdir orelse String.isSuffix "/" name then Directory
          else if ft = sIfreg orelse ft = 0w0 then
            if String.isSuffix "/" name then Directory else File
          else OtherKind ft
        end
    | NONE =>
        if String.isSuffix "/" name orelse Word32.andb (externalAttrs, 0wx10) <> 0w0 then
          Directory
        else
          File

  val encodeKindBitsFn : (entry_kind -> Word32.word * Word32.word) ref =
    ref (fn kind =>
      case kind of
        File => (sIfreg, 0w0 : Word32.word)
      | Directory => (sIfdir, 0wx10 : Word32.word)
      | Symlink => (sIflnk, 0w0 : Word32.word)
      | OtherKind f => (Word32.andb (f, sIfmt), 0w0 : Word32.word))

  fun encodeUnixExternalAttrs {kind, perms} : Word32.word =
    let
      val p12 = Word32.andb (perms, 0wx0FFF)
      val (ft, dosBit) = (!encodeKindBitsFn) kind
    in
      Word32.orb (Word32.<< (Word32.orb (ft, p12), 0w16), dosBit)
    end

  fun validateSafePath (raw : string) : path_check =
    let
      val n = String.size raw
    in
      if n = 0 then UnsafePath EmptyPath
      else
        let
          (* Check NUL and control characters *)
          fun scanBad i =
            if i >= n then NONE
            else
              let val c = Char.ord (String.sub (raw, i))
              in
                if c = 0 then SOME NulByte
                else if c < 32 orelse c = 127 then SOME ControlCharacter
                else scanBad (i + 1)
              end
        in
          case scanBad 0 of
            SOME iss => UnsafePath iss
          | NONE =>
              let
                val norm = String.map (fn #"\\" => #"/" | c => c) raw
                val c0 = String.sub (norm, 0)
              in
                if c0 = #"/" then UnsafePath AbsolutePath
                else if n >= 2 andalso String.sub (norm, 1) = #":" andalso Ascii.isAlpha c0 then
                  UnsafePath DrivePrefix
                else
                  let
                    val isDir = String.isSuffix "/" norm
                    val parts = String.fields (fn c => c = #"/") norm
                    fun checkParts ([], acc) =
                          let val clean = List.rev acc
                          in
                            if null clean then UnsafePath EmptyPath
                            else
                              let val joined = String.concatWith "/" clean
                              in SafePath (if isDir then joined ^ "/" else joined) end
                          end
                      | checkParts (seg :: rest, acc) =
                          if seg = "" orelse seg = "." then checkParts (rest, acc)
                          else if seg = ".." then UnsafePath ParentTraversal
                          else checkParts (rest, seg :: acc)
                  in
                    checkParts (parts, [])
                  end
              end
        end
    end

  fun isSafeRelativeSymlinkTarget {entryPath, linkTarget} : bool =
    let
      val tn = String.size linkTarget
    in
      if tn = 0 then false
      else
        let
          fun hasBad i =
            if i >= tn then false
            else
              let val c = Char.ord (String.sub (linkTarget, i))
              in if c = 0 orelse c < 32 then true else hasBad (i + 1) end
        in
          if hasBad 0 then false
          else
            let
              val normT = String.map (fn #"\\" => #"/" | c => c) linkTarget
              val c0 = String.sub (normT, 0)
            in
              if c0 = #"/" then false
              else if tn >= 2 andalso String.sub (normT, 1) = #":" andalso Ascii.isAlpha c0 then false
              else
                case validateSafePath entryPath of
                  UnsafePath _ => false
                | SafePath cleanEntry =>
                    let
                      val eParts = List.filter (fn s => s <> "") (String.fields (fn c => c = #"/") cleanEntry)
                      (* Parent directory depth of entryPath *)
                      val baseStack =
                        case List.rev eParts of
                          [] => []
                        | _ :: parentRev => parentRev
                      val tParts = String.fields (fn c => c = #"/") normT
                      fun walk ([], _) = true
                        | walk (seg :: rest, stack) =
                            if seg = "" orelse seg = "." then walk (rest, stack)
                            else if seg = ".." then
                              (case stack of
                                 [] => false (* escaped archive root! *)
                               | _ :: up => walk (rest, up))
                            else walk (rest, seg :: stack)
                    in
                      walk (tParts, baseStack)
                    end
            end
        end
    end
end
