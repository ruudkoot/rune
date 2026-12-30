(* libraries: test/unit compress calendar archive *)
(* Unit tests for TarStream (1-byte chunk pull), TarEditor (incl. O(delta) appendToFile), and TarFs (PEP 706 security). *)
structure TarStreamEditorFsTests =
struct
  val check = Expect.that

  fun mkTempDir _ =
    let
      val d = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove d handle _ => ()
      val () = OS.FileSys.mkDir d
    in d end

  fun rmRf path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let
          val ds = OS.FileSys.openDir path
          fun loop () =
            case OS.FileSys.readDir ds of
              NONE => OS.FileSys.closeDir ds
            | SOME nm => (rmRf (OS.Path.concat (path, nm)); loop ())
        in
          loop ();
          OS.FileSys.rmDir path handle _ => ()
        end
      else (OS.FileSys.remove path handle _ => ())
    end

  fun writeFile (p, s) =
    let val o1 = BinIO.openOut p
    in BinIO.output (o1, Byte.stringToBytes s); BinIO.closeOut o1 end

  fun readFile p =
    let val i1 = BinIO.openIn p
        val v = BinIO.inputAll i1
        val () = BinIO.closeIn i1
    in Byte.bytesToString v end

  val tests =
    Test.describe "tar/stream_editor_fs" [
      Test.it "streaming-writer-and-1byte-pull-reader" (fn () =>
        let
          val codecs = [
            TarCodec.Uncompressed,
            TarCodec.Gzip Deflate.Default,
            TarCodec.Xz Xz.defaultEncodeOptions,
            TarCodec.Lz4 Lz4.defaultEncodeOptions,
            TarCodec.Zstd Zstd.defaultEncodeOptions
          ]
        in
          List.app (fn c =>
            let
              val opts : Tar.write_options = {
                format = TarFormat.FormatPax, compression = c,
                reproducible = false, fixedTime = NONE, sortEntries = false
              }
              val (w, done) = TarStream.writeToBytes opts
              val () = TarStream.addDirectory w "sub"
              val ew = TarStream.beginEntry w (Tar.makeEntryHeader "sub/stream.txt", IntInf.fromInt 11)
              val () = TarStream.writeChunk (ew, Word8VectorSlice.full (Byte.stringToBytes "hello "))
              val () = TarStream.writeChunk (ew, Word8VectorSlice.full (Byte.stringToBytes "world"))
              val () = TarStream.endEntry ew
              val () = TarStream.addSymlink w {name = "sub/ln", target = "stream.txt", mtime = NONE}
              val () = TarStream.addHardlink w {name = "sub/hl", target = "sub/stream.txt"}
              val () = TarStream.finishWriter w
              val bytes = done ()

              (* Pull 1 byte at a time (or 17 bytes for slower codecs) *)
              val step = case c of TarCodec.Uncompressed => 1 | TarCodec.Gzip _ => 1 | _ => 19
              val pos = ref 0
              val n = Word8Vector.length bytes
              val r = TarStream.newReader Tar.defaultReadOptions (fn () =>
                if !pos >= n then Word8Vector.fromList []
                else
                  let val tk = Int.min (step, n - !pos)
                      val v = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, !pos, SOME tk))
                  in pos := !pos + tk; v end)
              val e0 = Option.valOf (TarStream.nextEntry r)
              val () = check ("dir", #name (TarStream.entryInfo e0) = "sub/")
              val e1 = Option.valOf (TarStream.nextEntry r)
              val () = check ("file body", Byte.bytesToString (TarStream.readAll e1) = "hello world")
              val e2 = Option.valOf (TarStream.nextEntry r)
              val () = check ("sym", #linkName (TarStream.entryInfo e2) = "stream.txt")
              val e3 = Option.valOf (TarStream.nextEntry r)
              val () = check ("hl", #linkName (TarStream.entryInfo e3) = "sub/stream.txt")
              val sum = TarStream.finishReader r
            in
              check ("entriesRead 4", #entriesRead sum = 4)
            end) codecs
        end),

      Test.it "editor-surgical-edits-and-o-delta-append" (fn () =>
        let
          val dir = mkTempDir "ed"
          val tarPath = OS.Path.concat (dir, "work.tar")
          val a0 = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "dir/a.txt", data = Byte.stringToBytes "alpha"},
            {header = Tar.makeEntryHeader "dir/b.txt", data = Byte.stringToBytes "beta"},
            {header = Tar.makeEntryHeader "dir/c.txt", data = Byte.stringToBytes "gamma"}
          ]
          val ed = TarEditor.openBytes a0
          val () = TarEditor.rename ed {from = "dir/a.txt", to = "dir/a_renamed.txt"}
          val () = TarEditor.replaceBytes ed ("dir/b.txt", Byte.stringToBytes "BETA2")
          val () = check ("remove c", TarEditor.remove ed "dir/c.txt")
          val () = TarEditor.addBytes ed (Tar.makeEntryHeader "dir/d.txt", Byte.stringToBytes "delta")
          val patch = {
            mode = SOME 0wx01ED, uid = NONE, gid = NONE, uname = SOME "builder", gname = NONE,
            mtime = NONE, atime = NONE, ctime = NONE,
            xattrs = SOME [("user.ok", Byte.stringToBytes "yes")], paxRecords = NONE
          }
          val () = TarEditor.setMetadata ed ("dir/a_renamed.txt", patch)
          val pl = TarEditor.plan ed
          val () = check ("plan rawCopied 1", #rawCopied pl = 1)
          val () = check ("plan written 2", #written pl = 2)
          val () = check ("plan removed 1", #removed pl = 1)
          val () = TarEditor.commitAtomic Tar.defaultWriteOptions ed tarPath
          val () = TarEditor.close ed

          (* O(delta) appendToFile directly over trailing zero EOA blocks! *)
          val () = TarEditor.appendToFile Tar.defaultWriteOptions tarPath [
            {header = Tar.makeEntryHeader "dir/appended.txt", data = Byte.stringToBytes "appended-in-place"}
          ]
          val () = Tar.withArchive tarPath (fn a =>
            let
              val eA = Option.valOf (Tar.find (a, "dir/a_renamed.txt"))
              val eB = Option.valOf (Tar.find (a, "dir/b.txt"))
              val eD = Option.valOf (Tar.find (a, "dir/d.txt"))
              val eE = Option.valOf (Tar.find (a, "dir/appended.txt"))
            in
              check ("count 4", Tar.entryCount a = 4);
              check ("a content", Tar.readEntryText (a, eA) = "alpha");
              check ("a mode", #mode eA = 0wx01ED);
              check ("a xattr", #xattrs eA = [("user.ok", Byte.stringToBytes "yes")]);
              check ("b replaced", Tar.readEntryText (a, eB) = "BETA2");
              check ("c gone", Tar.find (a, "dir/c.txt") = NONE);
              check ("d added", Tar.readEntryText (a, eD) = "delta");
              check ("e appended", Tar.readEntryText (a, eE) = "appended-in-place")
            end)
          val () = rmRf dir
        in () end),

      Test.it "fs-pack-hardlinks-extract-and-pep706-security" (fn () =>
        let
          val dir = mkTempDir "fs"
          val srcDir = OS.Path.concat (dir, "src")
          val outTar = OS.Path.concat (dir, "bundle.tar.xz")
          val dstDir = OS.Path.concat (dir, "dst")
          val () = OS.FileSys.mkDir srcDir
          val () = OS.FileSys.mkDir (OS.Path.concat (srcDir, "sub"))
          val () = OS.FileSys.mkDir (OS.Path.concat (srcDir, "emptydir"))
          val () = writeFile (OS.Path.concat (srcDir, "a.txt"), "shared inode payload")
          val () = Posix.FileSys.link {
            old = OS.Path.concat (srcDir, "a.txt"),
            new = OS.Path.concat (srcDir, "b_hardlink.txt")
          }
          val () = Posix.FileSys.symlink {
            old = "../a.txt",
            new = OS.Path.concat (OS.Path.concat (srcDir, "sub"), "rel_sym")
          }

          val packOpts : TarFs.pack_options = {
            writeOptions = {
              format = TarFormat.FormatPax,
              compression = TarCodec.Xz Xz.defaultEncodeOptions,
              reproducible = false, fixedTime = NONE, sortEntries = true
            },
            symlinks = TarFs.PackStoreLink,
            includeEmptyDirs = true,
            detectHardlinks = true,
            filter = NONE
          }
          val () = TarFs.packDir packOpts {sourceDir = srcDir, outPath = outTar}

          (* Verify hardlink was detected as TypeHardlink *)
          val () = Tar.withArchive outTar (fn a =>
            let val hl = Option.valOf (Tar.find (a, "b_hardlink.txt"))
            in
              check ("hardlink detected", #entryType hl = TarFormat.TypeHardlink);
              check ("hardlink target", #linkName hl = "a.txt")
            end)

          (* Safe extraction with Safe symlink & Safe hardlink policies *)
          val safeOpts : TarFs.extract_options = {
            readOptions = Tar.defaultReadOptions,
            overwrite = TarFs.FailIfExists,
            symlinks = TarFs.SymlinkExtractSafe,
            hardlinks = TarFs.HardlinkExtractSafe,
            specialFiles = TarFs.SpecialReject,
            restoreTimestamps = true,
            restorePermissions = true,
            stripSpecialModeBits = true,
            filter = NONE
          }
          val rep = TarFs.extractFileToDir safeOpts {path = outTar, destDir = dstDir}
          val () = check ("filesExtracted 1", #filesExtracted rep = 1)
          val () = check ("hardlinksCreated 1", #hardlinksCreated rep = 1)
          val () = check ("symlinksCreated 1", #symlinksCreated rep = 1)
          val () = check ("a extracted", readFile (OS.Path.concat (dstDir, "a.txt")) = "shared inode payload")
          val () = check ("b hardlink works", readFile (OS.Path.concat (dstDir, "b_hardlink.txt")) = "shared inode payload")
          val () = check ("empty dir exists", OS.FileSys.isDir (OS.Path.concat (dstDir, "emptydir")))

          (* Verify defaultExtractOptions rejects symlinks, hardlinks, Zip-Slip, and devices! *)
          fun expectBlocked (tag, bytes, opts) =
            let
              val td = mkTempDir ("blk_" ^ tag)
              val a = Tar.openBytes bytes
              val blocked =
                (ignore (TarFs.extractToDir opts {archive = a, destDir = td}); false)
                handle Tar.TarError _ => true
              val () = Tar.close a
              val () = rmRf td
            in check ("blocked " ^ tag, blocked) end

          val slipTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "../escape.txt", data = Byte.stringToBytes "evil"}
          ]
          val () = expectBlocked ("zipslip", slipTar, TarFs.defaultExtractOptions)

          val badSymTar =
            let val (w, done) = TarStream.writeToBytes Tar.defaultWriteOptions
            in
              TarStream.addSymlink w {name = "out", target = "../../etc/passwd", mtime = NONE};
              TarStream.finishWriter w;
              done ()
            end
          val () = expectBlocked ("symlink-default", badSymTar, TarFs.defaultExtractOptions)
          val () = expectBlocked ("symlink-escape", badSymTar, safeOpts)

          val badHlTar =
            let val (w, done) = TarStream.writeToBytes Tar.defaultWriteOptions
            in
              TarStream.addHardlink w {name = "hl", target = "../../etc/passwd"};
              TarStream.finishWriter w;
              done ()
            end
          val () = expectBlocked ("hardlink-escape", badHlTar, safeOpts)

          val devHdr : Tar.entry_header = {
            name = "null_dev", entryType = TarFormat.TypeCharDev, linkName = "",
            mode = SOME 0wx01B6, uid = SOME (IntInf.fromInt 0), gid = SOME (IntInf.fromInt 0),
            uname = "", gname = "", mtime = NONE, atime = NONE, ctime = NONE,
            devMajor = IntInf.fromInt 1, devMinor = IntInf.fromInt 3, xattrs = [], paxRecords = []
          }
          val devTar = Tar.createBytes Tar.defaultWriteOptions [{header = devHdr, data = Word8Vector.fromList []}]
          val () = expectBlocked ("chardev", devTar, TarFs.defaultExtractOptions)

          (* Benign "." and "./" root dir entries must extract cleanly! *)
          val dotDirHdr : Tar.entry_header = {
            name = "./", entryType = TarFormat.TypeDirectory, linkName = "",
            mode = SOME 0wx01ED, uid = SOME (IntInf.fromInt 0), gid = SOME (IntInf.fromInt 0),
            uname = "", gname = "", mtime = NONE, atime = NONE, ctime = NONE,
            devMajor = IntInf.fromInt 0, devMinor = IntInf.fromInt 0, xattrs = [], paxRecords = []
          }
          val dotTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = dotDirHdr, data = Word8Vector.fromList []},
            {header = Tar.makeEntryHeader "./ok.txt", data = Byte.stringToBytes "root-dot-ok"}
          ]
          val dotDst = mkTempDir "dot"
          val aDot = Tar.openBytes dotTar
          val _ = TarFs.extractToDir TarFs.defaultExtractOptions {archive = aDot, destDir = dotDst}
          val () = Tar.close aDot
          val () = check ("root dot ok", readFile (OS.Path.concat (dotDst, "ok.txt")) = "root-dot-ok")
          val () = rmRf dotDst
          val () = rmRf dir
        in () end),

      Test.it "fs-packfollow-readonly-dir-extract-quotas-and-editor-update" (fn () =>
        let
          val dir = mkTempDir "tar_reg"
          val srcDir = OS.Path.concat (dir, "src")
          val () = OS.FileSys.mkDir srcDir
          val targetPayload = String.concat (List.tabulate (50, fn _ => "0123456789"))
          val () = writeFile (OS.Path.concat (srcDir, "real.txt"), targetPayload)
          val () = Posix.FileSys.symlink {
            old = "real.txt",
            new = OS.Path.concat (srcDir, "followed_link.txt")
          }
          val outTar = OS.Path.concat (dir, "follow.tar")
          (* Bug T9 regression: PackFollow must stat target file (500 bytes), not lstat symlink (8 bytes)! *)
          val () = TarFs.packDir {
            writeOptions = Tar.defaultWriteOptions,
            symlinks = TarFs.PackFollow,
            includeEmptyDirs = true,
            detectHardlinks = false,
            filter = NONE
          } {sourceDir = srcDir, outPath = outTar}
          val followOk = Tar.withArchive outTar (fn a =>
            Tar.readEntryText (a, Option.valOf (Tar.find (a, "followed_link.txt"))) = targetPayload)
          val () = check ("PackFollow packs symlink target cleanly without SizeMismatch", followOk)

          (* packPaths with PackSkip skips symlinks *)
          val skipTar = OS.Path.concat (dir, "skip.tar")
          val () = TarFs.packPaths {
            writeOptions = Tar.defaultWriteOptions,
            symlinks = TarFs.PackSkip,
            includeEmptyDirs = true,
            detectHardlinks = false,
            filter = NONE
          } {items = [("real.txt", OS.Path.concat (srcDir, "real.txt")),
                      ("followed_link.txt", OS.Path.concat (srcDir, "followed_link.txt"))],
             outPath = skipTar}
          val skipOk = Tar.withArchive skipTar (fn a =>
            Tar.entryCount a = 1 andalso Option.isSome (Tar.find (a, "real.txt")))
          val () = check ("packPaths PackSkip skips symlinks", skipOk)

          (* Deferred directory permissions: read-only dir 0o555 followed by child file must succeed! *)
          val roDirHdr : Tar.entry_header = {
            name = "ro/", entryType = TarFormat.TypeDirectory, linkName = "",
            mode = SOME 0wx016D (* 0o555 *), uid = SOME (IntInf.fromInt 0), gid = SOME (IntInf.fromInt 0),
            uname = "", gname = "", mtime = SOME (DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)),
            atime = NONE, ctime = NONE, devMajor = IntInf.fromInt 0, devMinor = IntInf.fromInt 0,
            xattrs = [], paxRecords = []
          }
          val roTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = roDirHdr, data = Word8Vector.fromList []},
            {header = Tar.makeEntryHeader "ro/inside.txt", data = Byte.stringToBytes "inside-readonly-dir"}
          ]
          val roDst = OS.Path.concat (dir, "ro_dst")
          val aRo = Tar.openBytes roTar
          val _ = TarFs.extractToDir TarFs.defaultExtractOptions {archive = aRo, destDir = roDst}
          val () = Tar.close aRo
          val roChild = readFile (OS.Path.concat (OS.Path.concat (roDst, "ro"), "inside.txt"))
          val () = ArchiveFs.applyUnixMode {path = OS.Path.concat (roDst, "ro"), mode = 0wx01ED, stripSpecial = true}
          val () = check ("read-only dir extracts child file cleanly via deferred chmod", roChild = "inside-readonly-dir")

          (* TarFs enforces readOptions quotas even when archive/reader was opened with lenientLimits *)
          val bigTar = Tar.createBytes Tar.defaultWriteOptions [
            {header = Tar.makeEntryHeader "big.bin", data = Word8Vector.tabulate (4096, fn _ => 0wx42)}
          ]
          val aLenient = Tar.openBytesWith {limits = Tar.lenientLimits, compressionOverride = NONE} bigTar
          val tightExtOpts : TarFs.extract_options = {
            readOptions = {
              limits = {
                maxEntries = SOME 16, maxEntryUncompressed = SOME (IntInf.fromInt 1024),
                maxTotalUncompressed = SOME (IntInf.fromInt 1024), maxStreamBytes = SOME (IntInf.fromInt 65536),
                maxCompressionRatio = SOME 100, ratioMinBytes = IntInf.fromInt 4096,
                maxMetaBytes = 65536, maxPaxRecords = 64, maxSparseEntries = 64,
                maxDictSize = 65536, maxLz4BlockSize = 65536,
                allowTrailingBytes = true, allowDuplicateNames = true, requireTwoZeroBlocks = false
              },
              compressionOverride = NONE
            },
            overwrite = TarFs.FailIfExists, symlinks = TarFs.SymlinkReject,
            hardlinks = TarFs.HardlinkReject, specialFiles = TarFs.SpecialReject,
            restoreTimestamps = false, restorePermissions = false,
            stripSpecialModeBits = true, filter = NONE
          }
          val qDst = OS.Path.concat (dir, "q_dst")
          val quotaBlocked =
            (ignore (TarFs.extractToDir tightExtOpts {archive = aLenient, destDir = qDst}); false)
            handle Tar.TarError {kind = Tar.OutputLimitExceeded, ...} => true
          val () = Tar.close aLenient
          val () = check ("TarFs.extractToDir enforces maxEntryUncompressed on lenient archive", quotaBlocked)

          (* TarEditor.freshenBytes sees prior replaceBytes changes *)
          val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700001000, 0)
          val baseH : Tar.entry_header = {
            name = "x.txt", entryType = TarFormat.TypeRegular, linkName = "",
            mode = SOME 0wx01A4, uid = SOME (IntInf.fromInt 0), gid = SOME (IntInf.fromInt 0),
            uname = "", gname = "", mtime = SOME t1, atime = NONE, ctime = NONE,
            devMajor = IntInf.fromInt 0, devMinor = IntInf.fromInt 0, xattrs = [], paxRecords = []
          }
          val edT = TarEditor.openBytes (Tar.createBytes Tar.defaultWriteOptions [
            {header = baseH, data = Byte.stringToBytes "123"}
          ])
          val () = TarEditor.replaceBytes edT ("x.txt", Byte.stringToBytes "12345")
          val freshSameAfterRep = TarEditor.freshenBytes edT (baseH, Byte.stringToBytes "abcde")
          val () = TarEditor.close edT
          val () = check ("TarEditor.freshenBytes checks replaced slot size, not stale original", not freshSameAfterRep)
          val () = rmRf dir
        in () end)
    ]
end

structure TarStreamEditorFsMain =
  Main (struct val name = "tar/stream_editor_fs" val tests = TarStreamEditorFsTests.tests end)
val () = TarStreamEditorFsMain.main ()
