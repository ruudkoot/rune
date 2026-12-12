(* 16 MiB fixed-heap adversarial bomb & security proof for lib/7z, Lzma2,
   Bcj/BCJ2, and Ppmd (docs/plans/lib/7zip.md, M11; wired as 7z/@bomb-bound). *)
structure SevenZipBombBound =
struct
  val passed = ref 0
  val failed = ref ([] : string list)

  fun expectReject (label : string, f : unit -> 'a) : unit =
    let
      val rejected =
        (ignore (f ()); false)
        handle SevenZip.SevenZipError _ => true
             | SevenZipCrypto.CryptoError _ => true
             | Deflate.CompressError _ => true
             | ArchiveAes.AesError _ => true
             | Fail _ => true
    in
      if rejected then passed := !passed + 1
      else failed := (label ^ ": unexpectedly succeeded") :: !failed
    end

  fun mkZeroRun (n : int) : Word8Vector.vector = Word8Vector.tabulate (n, fn _ => 0w0)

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

  fun run () =
    let
      val zeros64k = mkZeroRun 65536
      val tinyCap : SevenZip.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 4096),
          maxFolderUncompressed = SOME (IntInf.fromInt 4096),
          maxTotalUncompressed = SOME (IntInf.fromInt 8192),
          maxCompressionRatio = SOME 10,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 8192,
          maxHeaderChainDepth = 4,
          maxCodersPerFolder = 16,
          maxDictSize = 65536,
          maxPpmdMemBytes = 65536,
          maxKdfCyclesPower = 18,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true
        },
        password = NONE
      }
      fun mkMethodBomb m =
        let
          val opts : SevenZip.write_options = {
            method = m, filter = SevenZip.NoFilter, solid = SevenZip.Solid,
            compressHeaders = false, password = NONE, encryptHeaders = false,
            kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
            reproducible = false, fixedTime = NONE, sortEntries = false,
            deterministicCryptoSeed = NONE
          }
        in SevenZip.createBytes opts [{header = SevenZip.makeEntryHeader "bomb.bin", data = zeros64k}] end

      (* 1. High-ratio LZMA2 zero-run decompression bomb *)
      val lz2Bomb = mkMethodBomb (SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 16384}, Deflate.Fast))
      val () = expectReject ("1. LZMA2 decompression bomb", fn () =>
        let val a = SevenZip.openBytesWith tinyCap lz2Bomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)

      (* 2. High-ratio LZMA1 zero-run decompression bomb *)
      val lz1Bomb = mkMethodBomb (SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 16384}, Deflate.Fast))
      val () = expectReject ("2. LZMA1 decompression bomb", fn () =>
        let val a = SevenZip.openBytesWith tinyCap lz1Bomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)

      (* 3. High-ratio PPMd7 decompression bomb *)
      val ppmdBomb = mkMethodBomb (SevenZip.WritePpmd {order = 4, memSize = 65536})
      val () = expectReject ("3. PPMd7 decompression bomb", fn () =>
        let val a = SevenZip.openBytesWith tinyCap ppmdBomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)

      (* 4. Crafted 4 GiB LZMA2 dictionary-size OOM bomb (dictProp = 40) *)
      val () = expectReject ("4. LZMA2 4 GiB dictProp OOM bomb", fn () =>
        Lzma2.newInflater {dictProp = 0w40, maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 65536})

      (* 5. Crafted 2 GiB PPMd7 memSize OOM bomb *)
      val () = expectReject ("5. PPMd7 2 GiB memSize OOM bomb", fn () =>
        Ppmd.new7zInflater {
          params = {order = 6, memSize = 1073741824},
          expectedSize = IntInf.fromInt 16,
          maxOutput = SOME (IntInf.fromInt 1024),
          maxMemBytes = SOME 65536
        })

      (* 6. Crafted 7zAES numCyclesPower=62 CPU-exhaustion DoS bomb *)
      val () = expectReject ("6. 7zAES numCyclesPower=62 KDF CPU DoS bomb", fn () =>
        SevenZipCrypto.deriveKey {
          password = "x",
          props = {numCyclesPower = 62, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn _ => 0w0)},
          maxCyclesPower = 24
        })

      (* 7. Crafted recursive/nested EncodedHeader depth > maxHeaderChainDepth *)
      val () =
        let
          fun wrapEnc (payload : Word8Vector.vector, depth : int) : Word8Vector.vector =
            let
              val f : SevenZipFormat.folder = {
                coders = [{method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 1, properties = Word8Vector.fromList []}],
                bindPairs = [], packedStreamIndices = [0],
                unpackSizes = [IntInf.fromInt (Word8Vector.length payload)],
                unpackCrc = SOME (Crc32.compute payload)
              }
              val eh = SevenZipFormat.encodeNextHeader (SevenZipFormat.EncodedHeader {
                packPos = IntInf.fromInt 0,
                packSizes = [IntInf.fromInt (Word8Vector.length payload)],
                packCrcs = [], folders = [f], numUnpackStreamsPerFolder = [1],
                subStreamSizes = [IntInf.fromInt (Word8Vector.length payload)],
                subStreamCrcs = [SOME (Crc32.compute payload)]
              })
            in
              if depth <= 1 then
                let val sigH = SevenZipFormat.encodeSignatureHeader {
                      nextHeaderOffset = IntInf.fromInt (Word8Vector.length payload),
                      nextHeaderSize = IntInf.fromInt (Word8Vector.length eh),
                      nextHeaderCrc = Crc32.compute eh
                    }
                in Word8Vector.concat [sigH, payload, eh] end
              else wrapEnc (eh, depth - 1)
            end
          val deepArchive = wrapEnc (SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
            archiveProperties = [], additionalStreams = NONE, mainStreams = NONE, files = [], unknownFileProperties = []
          }), 6)
        in expectReject ("7. nested EncodedHeader depth bomb", fn () => SevenZip.openBytesWith tinyCap deepArchive) end

      (* 8. Crafted EncodedHeader 1 GiB unpacked-size OOM bomb *)
      val () =
        let
          val f : SevenZipFormat.folder = {
            coders = [{method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 1, properties = Word8Vector.fromList []}],
            bindPairs = [], packedStreamIndices = [0],
            unpackSizes = [IntInf.fromInt 1073741824], unpackCrc = NONE
          }
          val eh = SevenZipFormat.encodeNextHeader (SevenZipFormat.EncodedHeader {
            packPos = IntInf.fromInt 0, packSizes = [IntInf.fromInt 4], packCrcs = [],
            folders = [f], numUnpackStreamsPerFolder = [1],
            subStreamSizes = [IntInf.fromInt 1073741824], subStreamCrcs = [NONE]
          })
          val sigH = SevenZipFormat.encodeSignatureHeader {
            nextHeaderOffset = IntInf.fromInt 4, nextHeaderSize = IntInf.fromInt (Word8Vector.length eh),
            nextHeaderCrc = Crc32.compute eh
          }
          val oomHdr = Word8Vector.concat [sigH, Byte.stringToBytes "ABCD", eh]
        in expectReject ("8. EncodedHeader 1 GiB unpack OOM bomb", fn () => SevenZip.openBytes oomHdr) end

      (* 9. Crafted Folder Coder DAG cycle *)
      val () = expectReject ("9. Folder Coder DAG cycle", fn () =>
        SevenZipFormat.validateFolderDag {
          folder = {
            coders = [
              {method = SevenZipFormat.Copy, numInStreams = 2, numOutStreams = 1, properties = Word8Vector.fromList []},
              {method = SevenZipFormat.Copy, numInStreams = 1, numOutStreams = 2, properties = Word8Vector.fromList []}
            ],
            bindPairs = [{inIndex = 0, outIndex = 1}, {inIndex = 2, outIndex = 0}],
            packedStreamIndices = [1],
            unpackSizes = [IntInf.fromInt 10, IntInf.fromInt 10, IntInf.fromInt 10],
            unpackCrc = NONE
          },
          maxCoders = 16
        })

      (* 10. Crafted BCJ2 4-stream output-limit bomb *)
      val () = expectReject ("10. BCJ2 4-stream output-limit bomb", fn () =>
        Bcj.decodeBcj2 {
          streams = {main = Byte.stringToBytes "ABCD", call = Word8Vector.fromList [],
                     jump = Word8Vector.fromList [], range = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]},
          outSize = IntInf.fromInt 1000000,
          maxOutput = SOME (IntInf.fromInt 1024)
        })

      (* 11. Entry-count metadata flood (> maxEntries = 100) *)
      val floodSpecs = List.tabulate (120, fn i => {header = SevenZip.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []})
      val flood7z = SevenZip.createBytes SevenZip.defaultWriteOptions floodSpecs
      val () = expectReject ("11. entry-count metadata flood", fn () => SevenZip.openBytesWith tinyCap flood7z)

      (* 12. Solid-block amplification bomb (exceeds maxFolderUncompressed = 4096) *)
      val solidSpecs = List.tabulate (4, fn i => {header = SevenZip.makeEntryHeader ("s" ^ Int.toString i), data = mkZeroRun 2048})
      val solidBomb = SevenZip.createBytes SevenZip.defaultWriteOptions solidSpecs
      val () = expectReject ("12. solid-block amplification bomb", fn () =>
        let val a = SevenZip.openBytesWith tinyCap solidBomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)

      (* 13. Fake 37 7A BC AF 27 1C SFX scan DoS past maxScanBytes + CRC corruption *)
      val decoyBuf = ByteBuf.new 5000
      val () = let fun lp i = if i >= 600 then () else (ByteBuf.pushBytes (decoyBuf, SevenZipFormat.signatureMagic); ByteBuf.pushString (decoyBuf, "XX"); lp (i + 1)) in lp 0 end
      val ok7z = SevenZip.createBytes SevenZip.defaultWriteOptions [{header = SevenZip.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val () = expectReject ("13a. SFX decoy scan past maxScanBytes", fn () =>
        SevenZip.openBytesWith tinyCap (Word8Vector.concat [ByteBuf.toVector decoyBuf, ok7z]))
      val badCrc7z = Word8Vector.tabulate (Word8Vector.length ok7z, fn i =>
        if i = Word8Vector.length ok7z - 2 then Word8.xorb (Word8Vector.sub (ok7z, i), 0wxFF) else Word8Vector.sub (ok7z, i))
      val () = expectReject ("13b. corrupted NextHeader CRC-32", fn () => SevenZip.openBytes badCrc7z)

      (* 14. Zip-Slip traversal blocked *)
      val tmpDir = "/tmp/opencode/rune_7z_bomb_jail"
      val () = rmTree tmpDir
      val evilPath = SevenZip.createBytes SevenZip.defaultWriteOptions [
        {header = SevenZip.makeEntryHeader "../../evil.txt", data = Byte.stringToBytes "pwn"}
      ]
      val () = expectReject ("14. Zip-Slip traversal blocked", fn () =>
        SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes evilPath, destDir = tmpDir})

      (* 15. Two-entry POSIX S_IFLNK symlink-jail escape + AntiReject *)
      val (wSym, doneSym) = SevenZipStream.writeToBytes SevenZip.defaultWriteOptions
      val () = SevenZipStream.addSymlink wSym {name = "esc", target = "../../tmp", mtime = NONE}
      val () = SevenZipStream.addEntry wSym (SevenZip.makeEntryHeader "esc/pwn.txt", Byte.stringToBytes "pwn")
      val () = SevenZipStream.finishWriter wSym
      val () = expectReject ("15. two-entry POSIX symlink-jail escape", fn () =>
        SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes (doneSym ()), destDir = tmpDir})
      val () = rmTree tmpDir
    in
      case !failed of
        [] => print ("PASS 7z-bomb-bound (" ^ Int.toString (!passed) ^ " adversarial vectors rejected in 16 MiB heap)\n")
      | errs => (List.app (fn e => print ("FAIL " ^ e ^ "\n")) (List.rev errs); OS.Process.exit OS.Process.failure)
    end
end

val () = SevenZipBombBound.run ()
