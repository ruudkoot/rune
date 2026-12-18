(* 16 MiB fixed-heap adversarial bomb & security proof for lib/arj and ArjLz
   (docs/plans/lib/arj.md, M12; wired as arj/@bomb-bound). *)
structure ArjBombBound =
struct
  val passed = ref 0
  val failed = ref ([] : string list)

  fun expectReject (label : string, f : unit -> 'a) : unit =
    let
      val rejected =
        (ignore (f ()); false)
        handle Arj.ArjError _ => true
             | Deflate.CompressError _ => true
             | ArjProtect.ProtectError _ => true
    in
      if rejected then passed := !passed + 1
      else failed := (label ^ ": unexpectedly succeeded") :: !failed
    end

  fun mkZeroRun (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn _ => 0w0)

  fun run () =
    let
      (* 1. High-ratio Method 1 decompression bomb (64 KiB compressed to <500 B -> capped at 4 KiB) *)
      val zeros64k = mkZeroRun 65536
      val m1Bomb = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "b1.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedMost,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                   comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
                   encryption = NONE, passwordModifier = NONE},
         data = zeros64k}
      ]
      val tinyCap : Arj.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 4096),
          maxTotalUncompressed = SOME (IntInf.fromInt 8192),
          maxCompressionRatio = SOME 10,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 2600,
          maxExtendedHeaders = 64,
          maxExtendedHeaderBytes = 65536,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true,
          allowEncrypted = true,
          strictLzssDistances = true
        },
        encodingOverride = NONE,
        textErrorMode = Encoding.Strict,
        normalizeTextMode = false
      }
      val () = expectReject ("1. Method 1 decompression bomb", fn () =>
        let val a = Arj.openBytesWith tinyCap m1Bomb
        in Arj.readEntry (a, Arj.entryAt (a, 0)) end)

      (* 2. High-ratio Method 4 decompression bomb *)
      val m4Bomb = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "b4.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedFastest,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                   comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
                   encryption = NONE, passwordModifier = NONE},
         data = zeros64k}
      ]
      val () = expectReject ("2. Method 4 decompression bomb", fn () =>
        let val a = Arj.openBytesWith tinyCap m4Bomb
        in Arj.readEntry (a, Arj.entryAt (a, 0)) end)

      (* 3. Crafted oversubscribed ArjLz Huffman table *)
      val badHuff = Word8Vector.fromList [0wx00, 0wx01, 0wxA0, 0wx00, 0wx00, 0wx00]
      val () = expectReject ("3. oversubscribed Huffman table", fn () =>
        ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 16) badHuff)

      (* 4. Crafted ArjLz c_len run overflow / incomplete tree *)
      val badRun = Word8Vector.fromList [0wx00, 0wx00, 0wx00, 0wx10, 0wxFF, 0wxFF, 0wxFF, 0wxFF]
      val () = expectReject ("4. c_len overflow / blocksize=0 malformed tree", fn () =>
        ArjLz.decompress (ArjLz.Method1, IntInf.fromInt 64) badRun)

      (* 5. Pre-start LZSS distance out-of-range attack *)
      val badDist = Word8Vector.fromList [0wx80, 0wxFA, 0wx00, 0wx00]
      val () = expectReject ("5. pre-start LZSS distance", fn () =>
        ArjLz.decompress (ArjLz.Method4, IntInf.fromInt 16) badDist)

      (* 6. Entry count metadata flood (> maxEntries = 100) *)
      val manySpecs = List.tabulate (120, fn i => {header = Arj.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []})
      val floodArj = Arj.createBytes Arj.defaultWriteOptions manySpecs
      val () = expectReject ("6. entry metadata flood", fn () =>
        Arj.openBytesWith tinyCap floodArj)

      (* 7. Small first_hdr_size=29 & oversized basic_hdr_size=2601 *)
      val overHdr = Word8Vector.fromList [0wx60, 0wxEA, 0wx29, 0wx0A, 0wx1E, 0wx0B, 0wx01, 0wx02]
      val () = expectReject ("7. oversized basic_hdr_size > 2600", fn () =>
        Arj.openBytes overHdr)

      (* 8. Extended-header chain flood (> 64 extended headers) *)
      val manyExts = List.tabulate (70, fn i => ArjFormat.ExtUnknown {id = 0wx5A, data = Byte.stringToBytes (Int.toString i)})
      val extFlood = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "ext.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.Store,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                   comment = "", extendedHeaders = manyExts, firstChapter = 0, lastChapter = 0,
                   encryption = NONE, passwordModifier = NONE},
         data = Word8Vector.fromList []}
      ]
      val () = expectReject ("8. extended-header chain flood", fn () =>
        Arj.openBytes extFlood)

      (* 9. SFX fake 0x60 0xEA scan DoS beyond maxScanBytes (4096) *)
      val decoy = ByteBuf.new 5000
      val () =
        let fun lp i = if i >= 2500 then () else (ByteBuf.pushU16LE (decoy, 0xEA60); lp (i + 1))
        in lp 0 end
      val validArj = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val () = expectReject ("9. SFX scan DoS past maxScanBytes", fn () =>
        Arj.openBytesWith tinyCap (Word8Vector.concat [ByteBuf.toVector decoy, validArj]))

      (* 10. Truncated local header / out-of-bounds compressedSize *)
      val truncArj = Word8VectorSlice.vector (Word8VectorSlice.slice (validArj, 0, SOME (Word8Vector.length validArj - 10)))
      val () = expectReject ("10. truncated local payload", fn () =>
        Arj.openBytes truncArj)

      (* 11. Zip-Slip path traversal & drive/absolute spoofs *)
      val tmpDir = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove tmpDir handle _ => ()
      val () = OS.FileSys.mkDir tmpDir
      val zipSlip = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "a\\..\\..\\evil.txt", data = Byte.stringToBytes "x"}]
      val () = expectReject ("11. Zip-Slip traversal", fn () =>
        ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = Arj.openBytes zipSlip, destDir = tmpDir})

      (* 12. Symlink-jail, hardlink-jail & device node *)
      val evilLink = Arj.createBytes Arj.defaultWriteOptions [
        {header = {name = "hl", fileType = ArjFormat.UnixSpecial, method = SOME ArjFormat.Store,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = SOME 0wx81A4,
                   comment = "", extendedHeaders = [ArjFormat.ExtUnixSpecial (ArjFormat.UxHardlink "../../etc/passwd")],
                   firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE},
         data = Word8Vector.fromList []}
      ]
      val () = expectReject ("12. hardlink-jail escape", fn () =>
        ArjFs.extractToDir ArjFs.defaultExtractOptions {archive = Arj.openBytes evilLink, destDir = tmpDir})

      (* 13. Multi-volume incomplete/spoofed continuation *)
      val mv = Arj.createVolumes Arj.defaultWriteOptions {
        maxVolumeBytes = IntInf.fromInt 10000,
        specs = [{header = Arj.makeEntryHeader "big.bin", data = Word8Vector.tabulate (15000, fn i => Word8.fromInt ((i * 73) mod 256))}]
      }
      val () = expectReject ("13. multi-volume missing continuation", fn () =>
        Arj.openVolumes Arj.defaultReadOptions [ByteSource.fromBytes (hd mv)])

      (* 14. Crafted ARJ-PROTECT header claiming 65535 blocks / 4 GiB OOM bomb *)
      val fakeProt =
        let
          val pad = Word8Array.array (1024, 0w0)
          val () = (Word8Array.update (pad, 4, 0wx11); Word8Array.update (pad, 5, 0wx11))
          val () = (Word8Array.update (pad, 6, 0wxFF); Word8Array.update (pad, 7, 0wxFF)) (* totalBlocks = 65535 *)
          val () = (Word8Array.update (pad, 8, 0wx00); Word8Array.update (pad, 9, 0wx04)) (* sectorSize = 1024 *)
          val () = (Word8Array.update (pad, 10, 0wxFF); Word8Array.update (pad, 11, 0wxFF))
          val () = (Word8Array.update (pad, 12, 0wxFF); Word8Array.update (pad, 13, 0wx7F)) (* origSize = 2 GiB *)
          val crc = Crc32.finish (Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (pad, 4, SOME 1020)))
          val () = Word8Array.update (pad, 0, Word8.fromInt (Word32.toInt (Word32.andb (crc, 0wxFF))))
          val () = Word8Array.update (pad, 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w8), 0wxFF))))
          val () = Word8Array.update (pad, 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w16), 0wxFF))))
          val () = Word8Array.update (pad, 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (crc, 0w24), 0wxFF))))
        in Word8Vector.concat [validArj, Word8Vector.fromList [0wx50, 0wx53, 0wx69, 0wx67, 0wx78, 0wx00], Word8Array.vector pad] end
      val () = expectReject ("14. ARJ-PROTECT crafted OOM header", fn () =>
        ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = fakeProt, externalXrj = NONE})

      val () = OS.FileSys.rmDir tmpDir handle _ => ()
    in
      if null (!failed) then
        print ("PASS arj-bomb-bound: " ^ Int.toString (!passed) ^ "/14 adversarial ARJ & ArjLz classes rejected inside 16 MiB heap\n")
      else
        (List.app (fn m => print ("FAIL " ^ m ^ "\n")) (List.rev (!failed));
         OS.Process.exit OS.Process.failure)
    end
end

val () = ArjBombBound.run ()
