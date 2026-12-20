(* 16 MiB fixed-heap adversarial bomb & security proof for lib/lha and Lzh
   (docs/plans/lib/lha.md, M10; wired as lha/@bomb-bound). *)
structure LhaBombBound =
struct
  fun checkReject (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected =
        fn Lha.LhaError _ => true
         | Deflate.CompressError _ => true
         | Fail _ => true
         | _ => false
    }

  fun mkZeroRun (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn _ => 0w0)

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n =>
              (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else ();
               lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun withTmpDir (f : string -> bool) : bool =
    let
      val tmpDir = OS.FileSys.tmpName ()
      val () = rmTree tmpDir
      val ok = f tmpDir handle ex => (rmTree tmpDir handle _ => (); raise ex)
      val () = rmTree tmpDir handle _ => ()
    in
      ok
    end

  fun run () =
    let
      val zeros64k = mkZeroRun 65536
      val tinyCap : Lha.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 4096),
          maxTotalUncompressed = SOME (IntInf.fromInt 8192),
          maxCompressionRatio = SOME 10,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 4096,
          maxExtendedHeaders = 64,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true
        },
        defaultEncoding = Encoding.ShiftJis,
        encodingOverride = NONE,
        textErrorMode = Encoding.Strict,
        normalizeDosCase = false
      }
      fun mkMethodBomb m =
        let
          val opts : Lha.write_options = {
            headerLevel = LhaFormat.Level2, defaultMethod = m, fallbackToStore = false,
            hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
            emitWindowsTimestamps = false, emit64BitSizes = false,
            prefix = Word8Vector.fromList [], reproducible = false, fixedTime = NONE,
            sortEntries = false, maxStreamBufferBytes = 1024 * 1024
          }
        in Lha.createBytes opts [{header = Lha.makeEntryHeader "bomb.bin", data = zeros64k}] end

      val lh5Bomb = mkMethodBomb LhaFormat.Lh5
      val lh7Bomb = mkMethodBomb LhaFormat.Lh7
      val lh1Bomb = mkMethodBomb LhaFormat.Lh1
      val lz5Bomb = mkMethodBomb LhaFormat.Lz5
      val badTree = Word8Vector.fromList [0wx00, 0wx01, 0wx19, 0wx24, 0wx00, 0wx00]
      val evilPm2 = Byte.stringToBytes (Option.valOf (Hex.decodeString
        "17ee2d706d322d1300000000100000000000002000014100007c00000000000000000000000000000000000000"))

      val oomLvl3 =
        let val b = ByteBuf.new 40
        in
          ByteBuf.pushU16LE (b, 4);
          ByteBuf.pushString (b, "-lh0-");
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushIntByte (b, 0x20);
          ByteBuf.pushIntByte (b, 3);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushIntByte (b, Char.ord #"U");
          ByteBuf.pushU32LE (b, 0wx80000000);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end

      val l1Underflow =
        let
          val b = ByteBuf.new 40
          val () = ByteBuf.pushIntByte (b, 26)
          val () = ByteBuf.pushIntByte (b, 0)
          val () = ByteBuf.pushString (b, "-lh0-")
          val () = ByteBuf.pushU32LE (b, 0w2)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushIntByte (b, 0x20)
          val () = ByteBuf.pushIntByte (b, 1)
          val () = ByteBuf.pushIntByte (b, 1)
          val () = ByteBuf.pushString (b, "a")
          val () = ByteBuf.pushU16LE (b, 0)
          val () = ByteBuf.pushIntByte (b, Char.ord #"U")
          val () = ByteBuf.pushU16LE (b, 10)
          val () = ByteBuf.pushString (b, "0123456789")
          val v = ByteBuf.toVector b
          val sum =
            let fun lp (i, acc) = if i >= 26 then acc mod 256 else lp (i + 1, acc + Word8.toInt (Word8Vector.sub (v, 2 + i)))
            in lp (0, 0) end
          val arr = Word8Array.tabulate (Word8Vector.length v, fn i => if i = 1 then Word8.fromInt sum else Word8Vector.sub (v, i))
        in Word8Array.vector arr end

      val manyExts = List.tabulate (70, fn i => LhaFormat.ExtUnknown {id = 0wx7A, data = Byte.stringToBytes (Int.toString i)})
      val extFlood = Lha.createBytes Lha.defaultWriteOptions [
        {header = {name = "ext.bin", kind = LhaFormat.File, method = SOME LhaFormat.Lh0, level = SOME LhaFormat.Level2,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, unixMode = NONE, dosAttrs = NONE,
                   uid = NONE, gid = NONE, userName = NONE, groupName = NONE, comment = "", extraHeaders = manyExts},
         data = Word8Vector.fromList []}
      ]

      val manySpecs = List.tabulate (120, fn i => {header = Lha.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []})
      val floodLha = Lha.createBytes Lha.defaultWriteOptions manySpecs

      val decoyBuf = ByteBuf.new 5000
      val () = let fun lp i = if i >= 600 then () else (ByteBuf.pushString (decoyBuf, "XX-lh5-!"); lp (i + 1)) in lp 0 end
      val okLha = Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val truncLha = Word8VectorSlice.vector (Word8VectorSlice.slice (okLha, 0, SOME (Word8Vector.length okLha - 4)))
      val badPayCrc = Word8Vector.tabulate (Word8Vector.length okLha, fn i =>
        if i = Word8Vector.length okLha - 2 then Word8.xorb (Word8Vector.sub (okLha, i), 0wxFF) else Word8Vector.sub (okLha, i))
      val evilPath = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "../../evil.txt", data = Byte.stringToBytes "pwn"}
      ]
      val (wSym, doneSym) = LhaStream.writeToBytes Lha.defaultWriteOptions
      val () = LhaStream.addSymlink wSym {name = "esc", target = "../../tmp", mtime = NONE}
      val () = LhaStream.addEntry wSym (Lha.makeEntryHeader "esc/pwn.txt", Byte.stringToBytes "pwn")
      val () = LhaStream.finishWriter wSym
      val symLha = doneSym ()
    in
      BombHarness.runSuite {
        suite = "lha-bomb-bound",
        checks = [
          ("1-lh5-bomb", fn () => checkReject ("1. -lh5- decompression bomb", fn () =>
            let val a = Lha.openBytesWith tinyCap lh5Bomb in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("2-lh7-bomb", fn () => checkReject ("2. -lh7- decompression bomb", fn () =>
            let val a = Lha.openBytesWith tinyCap lh7Bomb in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("3-lh1-bomb", fn () => checkReject ("3. -lh1- decompression bomb", fn () =>
            let val a = Lha.openBytesWith tinyCap lh1Bomb in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("4-lz5-bomb", fn () => checkReject ("4. -lz5- decompression bomb", fn () =>
            let val a = Lha.openBytesWith tinyCap lz5Bomb in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("5-oversubscribed-lzhhuff", fn () => checkReject ("5. oversubscribed LzhHuff table", fn () =>
            Lzh.decompress (Lzh.Lh5, IntInf.fromInt 16) badTree)),
          ("6-pm2-num-codes", fn () => checkReject ("6. -pm2- GHSA-j2m3-h278-rrg9 num_codes>29", fn () =>
            let val a = Lha.openBytes evilPm2 in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("7-level3-2gib-hdr", fn () => checkReject ("7. Level 3 2 GiB OOM header bomb", fn () => Lha.openBytes oomLvl3)),
          ("8-level1-underflow", fn () => checkReject ("8. Level 1 ext_len > skip_size underflow", fn () => Lha.openBytes l1Underflow)),
          ("9-ext-hdr-flood", fn () => checkReject ("9. extended-header chain flood (> 64)", fn () => Lha.openBytes extFlood)),
          ("10-entry-flood", fn () => checkReject ("10. entry-count metadata flood", fn () => Lha.openBytesWith tinyCap floodLha)),
          ("11-sfx-scan-dos", fn () => checkReject ("11. fake -lh5- SFX scan DoS past maxScanBytes", fn () =>
            Lha.openBytesWith tinyCap (Word8Vector.concat [ByteBuf.toVector decoyBuf, okLha]))),
          ("12a-trunc-payload", fn () => checkReject ("12a. truncated LHA payload", fn () => Lha.openBytes truncLha)),
          ("12b-bad-payload-crc", fn () => checkReject ("12b. corrupted payload CRC-16", fn () =>
            let val a = Lha.openBytes badPayCrc in Lha.readEntry (a, Lha.entryAt (a, 0)) end)),
          ("13-zip-slip", fn () => withTmpDir (fn tmpDir => checkReject ("13. Zip-Slip traversal blocked", fn () =>
            LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes evilPath, destDir = tmpDir}))),
          ("14-lhd-symlink-jail", fn () => withTmpDir (fn tmpDir => checkReject ("14. two-entry -lhd- S_IFLNK symlink-jail escape", fn () =>
            LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes symLha, destDir = tmpDir})))
        ]
      }
    end
end

val () = LhaBombBound.run ()
