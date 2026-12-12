(* libraries: test/unit compress calendar archive *)
(* Unit tests for TarStream (1-byte chunk pull), TarEditor (incl. O(delta) appendToFile), and TarFs (PEP 706 security). *)
structure TarStreamEditorFsTests =
struct
  val check = Expect.that

  val tmpSeq = ref 0
  fun mkTempDir tag =
    let
      val seq = !tmpSeq
      val () = tmpSeq := seq + 1
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val d = "/tmp/opencode/rune_tar_test_" ^ tag ^ "_" ^ pid ^ "_" ^ Int.toString seq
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
        in () end)
    ]
end

structure TarStreamEditorFsMain =
  Main (struct val name = "tar/stream_editor_fs" val tests = TarStreamEditorFsTests.tests end)
val () = TarStreamEditorFsMain.main ()
