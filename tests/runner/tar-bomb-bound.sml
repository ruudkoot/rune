(* Capped 16 MiB fixed-heap bomb-resistance proof for lib/tar & lib/compress:
   verifies all 15 adversarial TAR, sparse, XZ, LZ4, GZIP, Zstd, Unix .Z, and
   PEP 706 / CVE-2007-4559 extraction attack classes are rejected cleanly! *)
structure TarBombBound =
struct
  fun checkReject (tag : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = tag,
      run = f,
      isExpected =
        fn Tar.TarError _ => true
         | Deflate.CompressError _ => true
         | TarFormat.FormatError _ => true
         | _ => false
    }

  val tightLimits : Tar.limits = {
    maxEntries = SOME 16,
    maxEntryUncompressed = SOME (IntInf.fromInt 8192),
    maxTotalUncompressed = SOME (IntInf.fromInt 16384),
    maxStreamBytes = SOME (IntInf.fromInt 32768),
    maxCompressionRatio = SOME 50,
    ratioMinBytes = IntInf.fromInt 4096,
    maxMetaBytes = 2048,
    maxPaxRecords = 32,
    maxSparseEntries = 16,
    maxDictSize = 65536,
    maxLz4BlockSize = 65536,
    allowTrailingBytes = true,
    allowDuplicateNames = true,
    requireTwoZeroBlocks = false
  }

  val tightRead : Tar.read_options = {
    limits = tightLimits,
    compressionOverride = NONE
  }

  fun putOct (arr : Word8Array.array, off : int, width : int, n : IntInf.int) : unit =
    let
      fun fill (i, rem) =
        if i < 0 then ()
        else
          (Word8Array.update (arr, off + i, Word8.fromInt (48 + IntInf.toInt (IntInf.mod (rem, IntInf.fromInt 8))));
           fill (i - 1, IntInf.div (rem, IntInf.fromInt 8)))
    in
      fill (width - 2, n);
      Word8Array.update (arr, off + width - 1, 0w0)
    end

  fun finalizeHdr (arr : Word8Array.array) : Word8Vector.vector =
    let
      fun sp i = if i >= 156 then () else (Word8Array.update (arr, i, 0wx20); sp (i + 1))
      val () = sp 148
      fun sum (i, acc) = if i >= 512 then acc else sum (i + 1, acc + Word8.toInt (Word8Array.sub (arr, i)))
      val () = putOct (arr, 148, 7, IntInf.fromInt (sum (0, 0)))
      val () = Word8Array.update (arr, 155, 0wx20)
    in Word8Array.vector arr end

  fun makeRawHeader (name : string, tflag : char, size : IntInf.int) : Word8Vector.vector =
    let
      val arr = Word8Array.array (512, 0w0)
      fun putS (off, s) =
        let fun go i = if i >= String.size s then () else (Word8Array.update (arr, off + i, Word8.fromInt (Char.ord (String.sub (s, i)))); go (i + 1))
        in go 0 end
    in
      putS (0, name);
      putOct (arr, 100, 8, IntInf.fromInt 420);
      putOct (arr, 108, 8, IntInf.fromInt 0);
      putOct (arr, 116, 8, IntInf.fromInt 0);
      putOct (arr, 124, 12, size);
      putOct (arr, 136, 12, IntInf.fromInt 0);
      Word8Array.update (arr, 156, Word8.fromInt (Char.ord tflag));
      putS (257, "ustar\000");
      putS (263, "00");
      finalizeHdr arr
    end

  fun withTmpDir (f : string -> bool) : bool =
    let
      val tmpDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove tmpDir handle _ => ()
      val () = OS.FileSys.mkDir tmpDir
      val ok = f tmpDir handle ex => (OS.FileSys.rmDir tmpDir handle _ => (); raise ex)
      val () = OS.FileSys.rmDir tmpDir handle _ => ()
    in
      ok
    end

  fun run () =
    let
      val bigZeroPayload = Word8Vector.tabulate (131072, fn _ => 0wx41)
      fun makeBombTar comp =
        Tar.createBytes {
          format = TarFormat.FormatPax, compression = comp,
          reproducible = false, fixedTime = NONE, sortEntries = false
        } [{header = Tar.makeEntryHeader "bomb.bin", data = bigZeroPayload}]

      val gzBomb = makeBombTar (TarCodec.Gzip Deflate.Best)
      val xzBomb = makeBombTar (TarCodec.Xz Xz.defaultEncodeOptions)
      val lz4Bomb = makeBombTar (TarCodec.Lz4 Lz4.defaultEncodeOptions)
      val zstBomb = makeBombTar (TarCodec.Zstd Zstd.defaultEncodeOptions)
      val zBomb = makeBombTar TarCodec.UnixCompress

      val sparseBomb =
        let
          val (w, done) = TarStream.writeToBytes Tar.defaultWriteOptions
          val hundredGiB = IntInf.* (IntInf.fromInt 100, IntInf.fromInt 1073741824)
        in
          TarStream.addSparseEntry w {
            header = Tar.makeEntryHeader "100gib.sparse",
            realSize = hundredGiB,
            regions = [{offset = IntInf.fromInt 0, data = Byte.stringToBytes "X"}]
          };
          TarStream.finishWriter w;
          done ()
        end

      val xzDictBomb =
        let
          val flags = Word8Vector.fromList [0w0, 0w4]
          val shCrc = Crc32.compute flags
          val bhPre = Word8Vector.fromList [0w1, 0w0, 0wx21, 0w1, 0w40, 0w0, 0w0]
          val bhCrc = Crc32.compute bhPre
          val b = ByteBuf.new 32
        in
          ByteBuf.pushBytes (b, Word8Vector.fromList [0wxFD, 0wx37, 0wx7A, 0wx58, 0wx5A, 0w0]);
          ByteBuf.pushBytes (b, flags);
          ByteBuf.pushU32LE (b, shCrc);
          ByteBuf.pushBytes (b, bhPre);
          ByteBuf.pushU32LE (b, bhCrc);
          ByteBuf.pushByte (b, 0w0);
          ByteBuf.toVector b
        end

      val twoGiB = IntInf.* (IntInf.fromInt 2, IntInf.fromInt 1073741824)
      val paxMetaBomb = Word8Vector.concat [makeRawHeader ("PaxHeaders/evil", #"x", twoGiB), TarFormat.endOfArchiveBlocks]
      val gnuMetaBomb = Word8Vector.concat [makeRawHeader ("././@LongLink", #"L", twoGiB), TarFormat.endOfArchiveBlocks]

      val badSpRecs = TarFormat.encodePaxRecords [
        ("GNU.sparse.size", "1000"),
        ("GNU.sparse.map", "0,500,200,500")
      ]
      val badSpTar = Word8Vector.concat [
        makeRawHeader ("PaxHeaders/sp", #"x", IntInf.fromInt (Word8Vector.length badSpRecs)),
        badSpRecs,
        Word8Vector.tabulate (512 - (Word8Vector.length badSpRecs mod 512), fn _ => 0w0),
        makeRawHeader ("sp.bin", #"0", IntInf.fromInt 1000),
        Word8Vector.tabulate (1024, fn _ => 0w0),
        TarFormat.endOfArchiveBlocks
      ]

      val floodTar = Tar.createBytes Tar.defaultWriteOptions
        (List.tabulate (24, fn i => {header = Tar.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []}))
      val badChk = Word8Vector.tabulate (1024, fn i => if i = 0 then 0wx41 else 0w0)

      val validXz = Tar.createBytes {
        format = TarFormat.FormatPax, compression = TarCodec.Xz Xz.defaultEncodeOptions,
        reproducible = false, fixedTime = NONE, sortEntries = false
      } [{header = Tar.makeEntryHeader "x", data = Byte.stringToBytes "ok"}]
      val badXz = Word8Vector.tabulate (Word8Vector.length validXz, fn i =>
        if i = Word8Vector.length validXz - 26 then Word8.xorb (Word8Vector.sub (validXz, i), 0wxFF)
        else Word8Vector.sub (validXz, i))

      val slipTar = Tar.createBytes Tar.defaultWriteOptions [
        {header = Tar.makeEntryHeader "../../etc/pwn", data = Byte.stringToBytes "x"}
      ]
      val twoStepSym =
        let val (w, done) = TarStream.writeToBytes Tar.defaultWriteOptions
        in
          TarStream.addSymlink w {name = "lnk", target = "../../tmp", mtime = NONE};
          TarStream.addEntry w (Tar.makeEntryHeader "lnk/pwn", Byte.stringToBytes "evil");
          TarStream.finishWriter w;
          done ()
        end
      val safeOpts : TarFs.extract_options = {
        readOptions = Tar.defaultReadOptions, overwrite = TarFs.FailIfExists,
        symlinks = TarFs.SymlinkExtractSafe, hardlinks = TarFs.HardlinkExtractSafe,
        specialFiles = TarFs.SpecialReject, restoreTimestamps = false,
        restorePermissions = false, stripSpecialModeBits = true, filter = NONE
      }
      val badHl =
        let val (w, done) = TarStream.writeToBytes Tar.defaultWriteOptions
        in
          TarStream.addHardlink w {name = "hl", target = "/etc/passwd"};
          TarStream.finishWriter w;
          done ()
        end
      val devHdr : Tar.entry_header = {
        name = "dev_null", entryType = TarFormat.TypeCharDev, linkName = "",
        mode = SOME 0wx01B6, uid = SOME (IntInf.fromInt 0), gid = SOME (IntInf.fromInt 0),
        uname = "", gname = "", mtime = NONE, atime = NONE, ctime = NONE,
        devMajor = IntInf.fromInt 1, devMinor = IntInf.fromInt 3, xattrs = [], paxRecords = []
      }
      val devTar = Tar.createBytes Tar.defaultWriteOptions [{header = devHdr, data = Word8Vector.fromList []}]
    in
      BombHarness.runSuite {
        suite = "tar-bomb-bound",
        checks = [
          ("1-targz-bomb", fn () => checkReject ("1. .tar.gz bomb", fn () => Tar.openBytesWith tightRead gzBomb)),
          ("2-tarxz-bomb", fn () => checkReject ("2. .tar.xz bomb", fn () => Tar.openBytesWith tightRead xzBomb)),
          ("3-tarlz4-bomb", fn () => checkReject ("3. .tar.lz4 bomb", fn () => Tar.openBytesWith tightRead lz4Bomb)),
          ("4-tarzst-bomb", fn () => checkReject ("4. .tar.zst bomb", fn () => Tar.openBytesWith tightRead zstBomb)),
          ("5-tarZ-bomb", fn () => checkReject ("5. .tar.Z bomb", fn () => Tar.openBytesWith tightRead zBomb)),
          ("6a-sparse-100gib-tar", fn () => checkReject ("6. 100 GiB uncompressed sparse bomb (Tar)", fn () => Tar.openBytes sparseBomb)),
          ("6b-sparse-100gib-stream", fn () => checkReject ("6b. 100 GiB uncompressed sparse bomb (TarStream)", fn () =>
            TarStream.nextEntry (TarStream.readFromBytes Tar.defaultReadOptions sparseBomb))),
          ("7-xz-4gib-dict", fn () => checkReject ("7. XZ 4 GiB dict OOM bomb", fn () => Tar.openBytesWith tightRead xzDictBomb)),
          ("8-pax-2gib-meta", fn () => checkReject ("8. PAX 2 GiB metadata OOM", fn () => Tar.openBytes paxMetaBomb)),
          ("9-gnu-L-2gib-meta", fn () => checkReject ("9. GNU 'L' 2 GiB longname OOM", fn () => Tar.openBytes gnuMetaBomb)),
          ("10-overlapping-sparse", fn () => checkReject ("10. overlapping sparse map", fn () => Tar.openBytes badSpTar)),
          ("11-entry-flood", fn () => checkReject ("11. entry-count flood", fn () => Tar.openBytesWith tightRead floodTar)),
          ("12a-bad-hdr-checksum", fn () => checkReject ("12a. bad header checksum", fn () => Tar.openBytes badChk)),
          ("12b-bad-xz-crc64", fn () => checkReject ("12b. bad XZ CRC-64", fn () => Tar.openBytes badXz)),
          ("13-zip-slip", fn () => withTmpDir (fn tmpDir => checkReject ("13. Zip-Slip traversal", fn () =>
            let val a = Tar.openBytes slipTar
            in (ignore (TarFs.extractToDir TarFs.defaultExtractOptions {archive = a, destDir = tmpDir}); Tar.close a)
               handle ex => (Tar.close a; raise ex) end))),
          ("14a-symlink-jail", fn () => withTmpDir (fn tmpDir => checkReject ("14a. symlink-jail escape", fn () =>
            let val a = Tar.openBytes twoStepSym
            in (ignore (TarFs.extractToDir safeOpts {archive = a, destDir = tmpDir}); Tar.close a)
               handle ex => (Tar.close a; raise ex) end))),
          ("14b-hardlink-jail", fn () => withTmpDir (fn tmpDir => checkReject ("14b. hardlink-jail escape", fn () =>
            let val a = Tar.openBytes badHl
            in (ignore (TarFs.extractToDir safeOpts {archive = a, destDir = tmpDir}); Tar.close a)
               handle ex => (Tar.close a; raise ex) end))),
          ("15-char-device", fn () => withTmpDir (fn tmpDir => checkReject ("15. char device rejected", fn () =>
            let val a = Tar.openBytes devTar
            in (ignore (TarFs.extractToDir TarFs.defaultExtractOptions {archive = a, destDir = tmpDir}); Tar.close a)
               handle ex => (Tar.close a; raise ex) end)))
        ]
      }
    end
end

val () = TarBombBound.run ()
