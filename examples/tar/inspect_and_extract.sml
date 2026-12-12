(* Example: Create, inspect, validate, and safely stream-extract a PAX .tar.xz
   archive with UTF-8 paths, nanosecond timestamps, xattrs, and safe symlinks. *)
structure TarInspectAndExtractExample =
struct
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

  fun main () =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpDir = "/tmp/opencode/rune_tar_ex1_" ^ pid
      val outDir = OS.Path.concat (tmpDir, "out")
      val arcPath = OS.Path.concat (tmpDir, "release.tar.xz")
      val () = OS.FileSys.mkDir tmpDir

      val ts = DateTime.instantFromEpochSeconds (IntInf.fromInt 1720000000, 123456789)
      val h1 : Tar.entry_header = {
        name = "docs/caf\195\169.txt",
        entryType = TarFormat.TypeRegular,
        linkName = "",
        mode = SOME 0wx01A4,
        uid = SOME (IntInf.fromInt 1000),
        gid = SOME (IntInf.fromInt 1000),
        uname = "alice",
        gname = "staff",
        mtime = SOME ts,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [("user.author", Byte.stringToBytes "rune")],
        paxRecords = [("RUNE.version", "1")]
      }
      val h2 : Tar.entry_header = {
        name = "docs/latest.txt",
        entryType = TarFormat.TypeSymlink,
        linkName = "caf\195\169.txt",
        mode = SOME 0wx01FF,
        uid = SOME (IntInf.fromInt 1000),
        gid = SOME (IntInf.fromInt 1000),
        uname = "alice",
        gname = "staff",
        mtime = SOME ts,
        atime = NONE,
        ctime = NONE,
        devMajor = IntInf.fromInt 0,
        devMinor = IntInf.fromInt 0,
        xattrs = [],
        paxRecords = []
      }
      val wOpts : Tar.write_options = {
        format = TarFormat.FormatPax,
        compression = TarCodec.Xz Xz.defaultEncodeOptions,
        reproducible = false,
        fixedTime = NONE,
        sortEntries = true
      }
      val () = Tar.createFile wOpts arcPath [
        {header = h1, data = Byte.stringToBytes "Hello from PAX .tar.xz!\n"},
        {header = h2, data = Word8Vector.fromList []}
      ]

      val () = Tar.withArchive arcPath (fn a =>
        let
          val rep = Tar.validate a
          val () = if #valid rep then () else raise Fail "archive validation failed"
          val listing = Tar.formatListing a
        in
          print (listing ^ "\n")
        end)

      val extOpts : TarFs.extract_options = {
        readOptions = Tar.defaultReadOptions,
        overwrite = TarFs.FailIfExists,
        symlinks = TarFs.SymlinkExtractSafe,
        hardlinks = TarFs.HardlinkReject,
        specialFiles = TarFs.SpecialReject,
        restoreTimestamps = true,
        restorePermissions = true,
        stripSpecialModeBits = true,
        filter = NONE
      }
      val extRep = TarFs.extractFileToDir extOpts {path = arcPath, destDir = outDir}
      val () =
        if #filesExtracted extRep = 1 andalso #symlinksCreated extRep = 1 then ()
        else raise Fail "unexpected extraction counts"
      val () = rmRf tmpDir
    in
      print "OK tar/inspect_and_extract\n"
    end
end

val () = TarInspectAndExtractExample.main ()
