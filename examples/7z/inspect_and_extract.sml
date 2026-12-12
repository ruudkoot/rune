(* Example: open an encrypted-header solid 7z archive containing UTF-16LE
   Unicode filenames and POSIX symlinks, print a `7z l` listing, validate it,
   and extract in a single pass via SevenZipFs. *)
structure InspectAndExtract7z =
struct
  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun main () =
    let
      val jpName = Utf8.implode [0x65E5, 0x672C, 0x8A9E, 0x2E, 0x74, 0x78, 0x74]
      val wOpts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 65536}, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = SevenZip.Solid,
        compressHeaders = true, password = SOME "rune-7z-pass", encryptHeaders = true,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = SOME 0w42
      }
      val (w, finish) = SevenZipStream.writeToBytes wOpts
      val () = SevenZipStream.addDirectory w "docs"
      val () = SevenZipStream.addEntry w (SevenZip.makeEntryHeader ("docs/" ^ jpName), Byte.stringToBytes "UTF-16LE + 7zAES!\n")
      val () = SevenZipStream.addSymlink w {name = "docs/latest.txt", target = jpName, mtime = NONE}
      val () = SevenZipStream.finishWriter w
      val bytes = finish ()

      val rOpts : SevenZip.read_options = {limits = SevenZip.defaultLimits, password = SOME "rune-7z-pass"}
      val arch = SevenZip.openBytesWith rOpts bytes
      val () = print (SevenZip.formatListing arch ^ "\n")
      val rep = SevenZip.validate arch
      val () = if #valid rep andalso SevenZip.headerEncrypted arch then () else raise Fail "archive invalid"
      val outDir = "/tmp/opencode/rune_ex_7z_inspect"
      val () = rmTree outDir
      val extOpts : SevenZipFs.extract_options = {
        readOptions = rOpts, overwrite = SevenZipFs.Overwrite,
        symlinks = SevenZipFs.SymlinkExtractSafe, antiItems = SevenZipFs.AntiIgnore,
        restoreTimestamps = true, restorePermissions = true,
        stripSpecialModeBits = true, filter = NONE
      }
      val exRep = SevenZipFs.extractToDir extOpts {archive = arch, destDir = outDir}
      val () = rmTree outDir
    in
      if #filesExtracted exRep = 1 andalso #symlinksCreated exRep = 1 then
        print "inspect_and_extract: OK\n"
      else raise Fail "unexpected extraction report"
    end
end

val () = InspectAndExtract7z.main ()
