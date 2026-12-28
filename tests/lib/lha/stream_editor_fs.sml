(* libraries: test/unit binary io archive encoding *)
(* Unit tests for LhaStream (seek-backpatch + pipe buffering + 1-byte pull),
   LhaEditor (raw copy, convertHeaderLevel, unknown-method preservation,
   commitAtomic, O(delta) appendToFile), and LhaFs (pack/extract + Zip-Slip +
   symlink-jail isolation). *)
structure LhaStreamEditorFsTests =
struct
  val check = Expect.that

  fun mkRepeat (s, n) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))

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

  fun testStreamSeekablePipeAnd1BytePull () =
    let
      val p1 = mkRepeat ("Streamed LHA -lh5- payload 1234567890!\n", 60)
      val p2 = mkRepeat ("Classic -lh1- streaming check! ", 50)
      (* 1. Seekable streaming writer *)
      val (wSeek, doneSeek) = LhaStream.writeToBytes Lha.defaultWriteOptions
      val () = LhaStream.addDirectory wSeek "sub/"
      val () = LhaStream.addSymlink wSeek {name = "sub/lnk", target = "../a.txt", mtime = NONE}
      val ew = LhaStream.beginEntry wSeek (Lha.makeEntryHeader "a.txt")
      val () = LhaStream.writeChunk (ew, Word8VectorSlice.slice (p1, 0, SOME 500))
      val () = LhaStream.writeChunk (ew, Word8VectorSlice.slice (p1, 500, NONE))
      val () = LhaStream.endEntry ew
      val hLh1 = let val h = Lha.makeEntryHeader "b.txt" in {
        name = #name h, kind = #kind h, method = SOME LhaFormat.Lh1, level = #level h,
        mtime = #mtime h, atime = #atime h, ctime = #ctime h, dosTime = #dosTime h,
        unixMode = #unixMode h, dosAttrs = #dosAttrs h, uid = #uid h, gid = #gid h,
        userName = #userName h, groupName = #groupName h, comment = "c", extraHeaders = []
      } end
      val () = LhaStream.addEntry wSeek (hLh1, p2)
      val () = LhaStream.finishWriter wSeek
      val bytesSeek = doneSeek ()

      (* 2. Non-seekable pipe sink *)
      val pipeBuf = ByteBuf.new 512
      val pipeSink = ByteSink.toWriter {
        write = fn sl => ByteBuf.pushSlice (pipeBuf, sl),
        seekAndWrite = NONE,
        flush = fn () => (),
        close = fn () => ()
      }
      val wPipe = LhaStream.newWriter Lha.defaultWriteOptions pipeSink
      val ewP = LhaStream.beginEntry wPipe (Lha.makeEntryHeader "a.txt")
      val () = LhaStream.writeChunk (ewP, Word8VectorSlice.full p1)
      val () = LhaStream.endEntry ewP
      val () = LhaStream.finishWriter wPipe
      val bytesPipe = ByteBuf.toVector pipeBuf

      (* 3. 1-byte-chunk pull reader over bytesSeek *)
      val pos = ref 0
      val totalN = Word8Vector.length bytesSeek
      val r = LhaStream.newReader Lha.defaultReadOptions (fn () =>
        if !pos >= totalN then Word8Vector.fromList []
        else let val b = Word8Vector.fromList [Word8Vector.sub (bytesSeek, !pos)] in pos := !pos + 1; b end)
      val got = ref ([] : (string * Word8Vector.vector) list)
      fun drain () =
        case LhaStream.nextEntry r of
          NONE => ()
        | SOME se =>
            let val info = LhaStream.entryInfo se
                val data = LhaStream.readAll se
            in got := (#name info, data) :: !got; drain () end
      val () = drain ()
      val sum = LhaStream.finishReader r
      val aPipe = Lha.openBytes bytesPipe
    in
      check ("seekable stream count", #entriesRead sum = 4);
      check ("1-byte pull recovered exact payloads",
             List.rev (!got) = [
               ("sub/", Word8Vector.fromList []),
               ("sub/lnk", Word8Vector.fromList []),
               ("a.txt", p1),
               ("b.txt", p2)
             ]);
      check ("pipe stream matches p1", Lha.readEntry (aPipe, Lha.entryAt (aPipe, 0)) = p1)
    end

  fun testEditorSurgicalConvertAndAppend () =
    let
      val pA = mkRepeat ("alpha-data-for-raw-preservation ", 40)
      val pB = mkRepeat ("beta-data-will-be-renamed ", 30)
      val pC = Byte.stringToBytes "gamma-removed"
      val optsL0 : Lha.write_options = {
        headerLevel = LhaFormat.Level0, defaultMethod = LhaFormat.Lh5, fallbackToStore = false,
        hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 1024 * 1024
      }
      val origBytes = Lha.createBytes optsL0 [
        {header = Lha.makeEntryHeader "dir/a.txt", data = pA},
        {header = Lha.makeEntryHeader "dir/b.txt", data = pB},
        {header = Lha.makeEntryHeader "dir/c.txt", data = pC}
      ]
      val a0 = Lha.openBytes origBytes
      val rawA0 = Lha.readRawCompressed (a0, Lha.entryAt (a0, 0))
      val rawB0 = Lha.readRawCompressed (a0, Lha.entryAt (a0, 1))

      val ed = LhaEditor.openBytes origBytes
      val () = ignore (LhaEditor.remove ed "dir/c.txt")
      val () = LhaEditor.rename ed {from = "dir/b.txt", to = "dir/b_renamed.txt"}
      val () = LhaEditor.convertHeaderLevel ed LhaFormat.Level2
      val () = LhaEditor.addBytes ed (Lha.makeEntryHeader "d.txt", Byte.stringToBytes "delta")
      val pl = LhaEditor.plan ed
      val edited = LhaEditor.commitToBytes Lha.defaultWriteOptions ed
      val () = LhaEditor.close ed

      val a1 = Lha.openBytes edited
      val eA1 = Option.valOf (Lha.find (a1, "dir/a.txt"))
      val eB1 = Option.valOf (Lha.find (a1, "dir/b_renamed.txt"))
      val eD1 = Option.valOf (Lha.find (a1, "d.txt"))

      (* Test O(delta) appendToFile on disk *)
      val tmpPath = OS.FileSys.tmpName ()
      val () = Lha.createFile Lha.defaultWriteOptions tmpPath [
        {header = Lha.makeEntryHeader "one.txt", data = Byte.stringToBytes "1111"}
      ]
      val () = LhaEditor.appendToFile Lha.defaultWriteOptions tmpPath [
        {header = Lha.makeEntryHeader "two.txt", data = Byte.stringToBytes "2222"}
      ]
      val aApp = Lha.openFile tmpPath
      val appOk = Lha.entryCount aApp = 2 andalso
                  Lha.readEntryText (aApp, Lha.entryAt (aApp, 0)) = "1111" andalso
                  Lha.readEntryText (aApp, Lha.entryAt (aApp, 1)) = "2222"
      val () = Lha.close aApp
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in
      check ("plan counts (2 rawCopied, 1 written, 1 removed)",
             #rawCopied pl = 2 andalso #written pl = 1 andalso #removed pl = 1);
      check ("a.txt upgraded Level0 -> Level2", #level eA1 = LhaFormat.Level2);
      check ("a.txt raw compressed bytes IDENTICAL (zero recompression)",
             Lha.readRawCompressed (a1, eA1) = rawA0);
      check ("b_renamed.txt raw compressed bytes IDENTICAL",
             Lha.readRawCompressed (a1, eB1) = rawB0);
      check ("d.txt added", Lha.readEntryText (a1, eD1) = "delta");
      check ("c.txt removed", Lha.find (a1, "dir/c.txt") = NONE);
      check ("O(delta) appendToFile works cleanly", appOk)
    end

  fun testFsPackExtractAndSecurity () =
    let
      val base = OS.FileSys.tmpName ()
      val srcDir = base ^ "/src"
      val outDir = base ^ "/out"
      val lzhPath = base ^ "/pkg.lzh"
      val () = rmTree base
      val () = OS.FileSys.mkDir base
      val () = OS.FileSys.mkDir srcDir
      val () = OS.FileSys.mkDir (srcDir ^ "/sub")
      val () = OS.FileSys.mkDir (srcDir ^ "/empty_dir")
      fun writeTxt (p, s) = let val o1 = BinIO.openOut p in BinIO.output (o1, Byte.stringToBytes s); BinIO.closeOut o1 end
      fun readTxt p = let val i1 = BinIO.openIn p val v = BinIO.inputAll i1 in BinIO.closeIn i1; Byte.bytesToString v end
      val () = writeTxt (srcDir ^ "/root.txt", "root hello")
      val () = writeTxt (srcDir ^ "/sub/nested.txt", "nested hello")
      val () = LhaFs.packDir LhaFs.defaultPackOptions {sourceDir = srcDir, outLhaPath = lzhPath}
      val rep = LhaFs.extractFileToDir LhaFs.defaultExtractOptions {lhaPath = lzhPath, destDir = outDir}
      val rootContent = readTxt (outDir ^ "/root.txt")
      val nestedContent = readTxt (outDir ^ "/sub/nested.txt")
      val emptyDirExists = OS.FileSys.isDir (outDir ^ "/empty_dir")

      (* Zip-Slip traversal must raise UnsafePath *)
      val evilZipSlip = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "../../escape.txt", data = Byte.stringToBytes "pwn"}
      ]
      val zipSlipBlocked =
        (ignore (LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes evilZipSlip, destDir = base ^ "/jail"}); false)
        handle Lha.LhaError {kind = Lha.UnsafePath _, ...} => true

      (* Symlink rejected by default policy *)
      val (wSym, doneSym) = LhaStream.writeToBytes Lha.defaultWriteOptions
      val () = LhaStream.addSymlink wSym {name = "lnk", target = "../../etc/passwd", mtime = NONE}
      val () = LhaStream.finishWriter wSym
      val symBlocked =
        (ignore (LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes (doneSym ()), destDir = base ^ "/jail2"}); false)
        handle Lha.LhaError {kind = Lha.UnsafePath _, ...} => true
      val () = rmTree base
    in
      check ("packDir + extractFileToDir files", #filesExtracted rep = 2);
      check ("root.txt extracted", rootContent = "root hello");
      check ("sub/nested.txt extracted", nestedContent = "nested hello");
      check ("empty_dir preserved", emptyDirExists);
      check ("Zip-Slip blocked", zipSlipBlocked);
      check ("symlink escape blocked", symBlocked)
    end

  fun testWriteToOutstream () =
    let
      val tmp = OS.FileSys.tmpName ()
      val outs = BinIO.openOut tmp
      val w = LhaStream.writeToOutstream Lha.defaultWriteOptions outs
      val () = LhaStream.addEntry w (Lha.makeEntryHeader "out.txt", Byte.stringToBytes "lha-writeToOutstream")
      val () = LhaStream.finishWriter w
      val () = BinIO.closeOut outs
      val a = Lha.openFile tmp
      val got = Lha.readEntry (a, Option.valOf (Lha.find (a, "out.txt")))
      val () = (Lha.close a; OS.FileSys.remove tmp handle _ => ())
    in
      check ("LhaStream.writeToOutstream roundtrip", got = Byte.stringToBytes "lha-writeToOutstream")
    end

  fun testStreamSfxDecoyEditorMetaAndFsFixes () =
    let
      (* 1. LhaStream skips SFX stub with decoy "-lh5-" bytes *)
      val decoy = Byte.stringToBytes "MZstub-lh5-decoy-invalid-header-padding-0123456789"
      val sfxOpts : Lha.write_options = {
        headerLevel = LhaFormat.Level2, defaultMethod = LhaFormat.Lh5, fallbackToStore = false,
        hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
        emitWindowsTimestamps = false, emit64BitSizes = false, prefix = decoy,
        reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 1024 * 1024
      }
      val payload = mkRepeat ("SFX decoy streaming verification line 0123456789!\n", 40)
      val sfxBytes = Lha.createBytes sfxOpts [{header = Lha.makeEntryHeader "real.txt", data = payload}]
      val rSfx = LhaStream.readFromBytes Lha.defaultReadOptions sfxBytes
      val seSfx = Option.valOf (LhaStream.nextEntry rSfx)
      (* Also exercise 1-byte readChunk loop over multi-KiB payload *)
      val acc1 = ByteBuf.new 2048
      fun drain1 () =
        let val c = LhaStream.readChunk (seSfx, 1)
        in if Word8Vector.length c = 0 then () else (ByteBuf.pushBytes (acc1, c); drain1 ()) end
      val () = drain1 ()
      val _ = LhaStream.finishReader rSfx

      (* 2. LhaEditor: setMetadata (atime/ctime/comment) preserved on raw copy AND across replaceBytes *)
      val tM = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000000)
      val tA = Option.valOf (ArchiveTime.unixU32ToInstant 0w1700000200)
      val tC = Option.valOf (ArchiveTime.unixU32ToInstant 0w1699999800)
      val a0B = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "raw_meta.txt", data = mkRepeat ("raw-copy-timestamps ", 20)},
        {header = Lha.makeEntryHeader "repl_meta.txt", data = Byte.stringToBytes "old"}
      ]
      val a0 = Lha.openBytes a0B
      val rawBefore = Lha.readRawCompressed (a0, Lha.entryAt (a0, 0))
      val ed = LhaEditor.openBytes a0B
      val () = LhaEditor.setMetadata ed ("raw_meta.txt", {
        mtime = SOME tM, atime = SOME tA, ctime = SOME tC,
        unixMode = NONE, comment = SOME "patched-raw", level = NONE, extraHeaders = NONE, method = NONE
      })
      val () = LhaEditor.setMetadata ed ("repl_meta.txt", {
        mtime = SOME tM, atime = NONE, ctime = NONE,
        unixMode = SOME 0wx81ED, comment = SOME "keep-after-replace", level = NONE, extraHeaders = NONE, method = NONE
      })
      val () = LhaEditor.replaceBytes ed ("repl_meta.txt", Byte.stringToBytes "new-content")
      val a1B = LhaEditor.commitToBytes Lha.defaultWriteOptions ed
      val () = LhaEditor.close ed
      val a1 = Lha.openBytes a1B
      val eRaw = Option.valOf (Lha.find (a1, "raw_meta.txt"))
      val eRepl = Option.valOf (Lha.find (a1, "repl_meta.txt"))

      (* 3. LhaFs.extractToDir enforces stricter extract_options maxEntryUncompressed on already-opened archive *)
      val base = OS.FileSys.tmpName ()
      val () = rmTree base
      val () = OS.FileSys.mkDir base
      val d0 = Lha.defaultLimits
      val capOpts : LhaFs.extract_options = {
        readOptions = {
          limits = {
            maxEntries = #maxEntries d0, maxEntryUncompressed = SOME (IntInf.fromInt 4),
            maxTotalUncompressed = #maxTotalUncompressed d0, maxCompressionRatio = #maxCompressionRatio d0,
            ratioMinBytes = #ratioMinBytes d0, maxHeaderBytes = #maxHeaderBytes d0,
            maxExtendedHeaders = #maxExtendedHeaders d0, maxScanBytes = #maxScanBytes d0,
            allowPrefixBytes = #allowPrefixBytes d0, allowTrailingBytes = #allowTrailingBytes d0,
            allowDuplicateNames = #allowDuplicateNames d0
          },
          defaultEncoding = Encoding.Utf8, encodingOverride = NONE,
          textErrorMode = Encoding.Strict, normalizeDosCase = false
        },
        overwrite = LhaFs.Overwrite, symlinks = LhaFs.SymlinkReject,
        restoreTimestamps = false, restorePermissions = false, stripSpecialModeBits = true, filter = NONE
      }
      val fsCapBlocked =
        (ignore (LhaFs.extractToDir capOpts {archive = a1, destDir = base ^ "/out"}); false)
        handle Lha.LhaError {kind = Lha.OutputLimitExceeded, ...} => true
      val () = rmTree base
    in
      check ("LhaStream skips SFX decoy -lh5- and 1-byte readChunk recovers payload",
             #name (LhaStream.entryInfo seSfx) = "real.txt" andalso ByteBuf.toVector acc1 = payload);
      check ("LhaEditor raw-copy preserves compressed bytes and patches atime/ctime",
             Lha.readRawCompressed (a1, eRaw) = rawBefore andalso
             #atimeUtc eRaw = SOME tA andalso #ctimeUtc eRaw = SOME tC andalso #comment eRaw = "patched-raw");
      check ("LhaEditor replaceBytes preserves queued setMetadata comment/mode",
             #comment eRepl = "keep-after-replace" andalso #unixMode eRepl = SOME 0wx81ED andalso
             Lha.readEntryText (a1, eRepl) = "new-content");
      check ("LhaFs extractToDir enforces extract_options maxEntryUncompressed", fsCapBlocked)
    end

  val tests =
    Test.describe "lha/stream_editor_fs" [
      Test.it "stream-seekable-pipe-and-1byte-pull" testStreamSeekablePipeAnd1BytePull,
      Test.it "write-to-outstream" testWriteToOutstream,
      Test.it "editor-surgical-convert-and-append" testEditorSurgicalConvertAndAppend,
      Test.it "fs-pack-extract-and-security" testFsPackExtractAndSecurity,
      Test.it "stream-sfx-decoy-editor-meta-and-fs-fixes" testStreamSfxDecoyEditorMetaAndFsFixes
    ]
end

structure LhaStreamEditorFsMain =
  Main (struct val name = "lha/stream_editor_fs" val tests = LhaStreamEditorFsTests.tests end)
val () = LhaStreamEditorFsMain.main ()
