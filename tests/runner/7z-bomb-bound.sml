(* 16 MiB fixed-heap adversarial bomb & security proof for lib/7z, Lzma2,
   Bcj/BCJ2, and Ppmd (docs/plans/lib/7zip.md, M11; wired as 7z/@bomb-bound). *)
structure SevenZipBombBound =
struct
  fun checkReject (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected =
        fn SevenZip.SevenZipError _ => true
         | SevenZipCrypto.CryptoError _ => true
         | Deflate.CompressError _ => true
         | CryptoError.CryptoError _ => true
         | Fail _ => true
         | _ => false
    }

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

      val lz2Bomb = mkMethodBomb (SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 16384}, Deflate.Fast))
      val lz1Bomb = mkMethodBomb (SevenZip.WriteLzma ({lc = 3, lp = 0, pb = 2, dictSize = 16384}, Deflate.Fast))
      val ppmdBomb = mkMethodBomb (SevenZip.WritePpmd {order = 4, memSize = 65536})

      val deepArchive =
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
        in
          wrapEnc (SevenZipFormat.encodeNextHeader (SevenZipFormat.PlainHeader {
            archiveProperties = [], additionalStreams = NONE, mainStreams = NONE, files = [], unknownFileProperties = []
          }), 6)
        end

      val oomHdr =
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
        in Word8Vector.concat [sigH, Byte.stringToBytes "ABCD", eh] end

      val floodSpecs = List.tabulate (120, fn i => {header = SevenZip.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []})
      val flood7z = SevenZip.createBytes SevenZip.defaultWriteOptions floodSpecs
      val solidSpecs = List.tabulate (4, fn i => {header = SevenZip.makeEntryHeader ("s" ^ Int.toString i), data = mkZeroRun 2048})
      val solidBomb = SevenZip.createBytes SevenZip.defaultWriteOptions solidSpecs

      val decoyBuf = ByteBuf.new 5000
      val () = let fun lp i = if i >= 600 then () else (ByteBuf.pushBytes (decoyBuf, SevenZipFormat.signatureMagic); ByteBuf.pushString (decoyBuf, "XX"); lp (i + 1)) in lp 0 end
      val ok7z = SevenZip.createBytes SevenZip.defaultWriteOptions [{header = SevenZip.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val badCrc7z = Word8Vector.tabulate (Word8Vector.length ok7z, fn i =>
        if i = Word8Vector.length ok7z - 2 then Word8.xorb (Word8Vector.sub (ok7z, i), 0wxFF) else Word8Vector.sub (ok7z, i))
      val evilPath = SevenZip.createBytes SevenZip.defaultWriteOptions [
        {header = SevenZip.makeEntryHeader "../../evil.txt", data = Byte.stringToBytes "pwn"}
      ]
      val (wSym, doneSym) = SevenZipStream.writeToBytes SevenZip.defaultWriteOptions
      val () = SevenZipStream.addSymlink wSym {name = "esc", target = "../../tmp", mtime = NONE}
      val () = SevenZipStream.addEntry wSym (SevenZip.makeEntryHeader "esc/pwn.txt", Byte.stringToBytes "pwn")
      val () = SevenZipStream.finishWriter wSym
      val sym7z = doneSym ()
    in
      BombHarness.runSuite {
        suite = "7z-bomb-bound",
        checks = [
          ("1-lzma2-bomb", fn () => checkReject ("1. LZMA2 decompression bomb", fn () =>
            let val a = SevenZip.openBytesWith tinyCap lz2Bomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)),
          ("2-lzma1-bomb", fn () => checkReject ("2. LZMA1 decompression bomb", fn () =>
            let val a = SevenZip.openBytesWith tinyCap lz1Bomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)),
          ("3-ppmd7-bomb", fn () => checkReject ("3. PPMd7 decompression bomb", fn () =>
            let val a = SevenZip.openBytesWith tinyCap ppmdBomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)),
          ("4-lzma2-4gib-dict", fn () => checkReject ("4. LZMA2 4 GiB dictProp OOM bomb", fn () =>
            Lzma2.newInflater {dictProp = 0w40, maxOutput = SOME (IntInf.fromInt 1024), maxDictSize = SOME 65536})),
          ("5-ppmd7-2gib-mem", fn () => checkReject ("5. PPMd7 2 GiB memSize OOM bomb", fn () =>
            Ppmd.new7zInflater {
              params = {order = 6, memSize = 1073741824},
              expectedSize = IntInf.fromInt 16,
              maxOutput = SOME (IntInf.fromInt 1024),
              maxMemBytes = SOME 65536
            })),
          ("6-7zaes-kdf-dos", fn () => checkReject ("6. 7zAES numCyclesPower=62 KDF CPU DoS bomb", fn () =>
            SevenZipCrypto.deriveKey {
              password = "x",
              props = {numCyclesPower = 62, salt = Word8Vector.fromList [], iv = Word8Vector.tabulate (16, fn _ => 0w0)},
              maxCyclesPower = 24
            })),
          ("7-nested-encoded-hdr", fn () => checkReject ("7. nested EncodedHeader depth bomb", fn () =>
            SevenZip.openBytesWith tinyCap deepArchive)),
          ("8-encoded-hdr-1gib", fn () => checkReject ("8. EncodedHeader 1 GiB unpack OOM bomb", fn () =>
            SevenZip.openBytes oomHdr)),
          ("9-folder-dag-cycle", fn () => checkReject ("9. Folder Coder DAG cycle", fn () =>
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
            })),
          ("10-bcj2-output-limit", fn () => checkReject ("10. BCJ2 4-stream output-limit bomb", fn () =>
            Bcj.decodeBcj2 {
              streams = {main = Byte.stringToBytes "ABCD", call = Word8Vector.fromList [],
                         jump = Word8Vector.fromList [], range = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]},
              outSize = IntInf.fromInt 1000000,
              maxOutput = SOME (IntInf.fromInt 1024)
            })),
          ("10b-bcj2-1gib-prealloc", fn () => checkReject ("10b. BCJ2 1 GiB outSize unbounded pre-alloc bomb (B5)", fn () =>
            Bcj.decodeBcj2 {
              streams = {main = Byte.stringToBytes "ABCD", call = Word8Vector.fromList [],
                         jump = Word8Vector.fromList [], range = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0]},
              outSize = IntInf.fromInt 1073741824,
              maxOutput = NONE
            })),
          ("11-entry-flood", fn () => checkReject ("11. entry-count metadata flood", fn () =>
            SevenZip.openBytesWith tinyCap flood7z)),
          ("12-solid-amplification", fn () => checkReject ("12. solid-block amplification bomb", fn () =>
            let val a = SevenZip.openBytesWith tinyCap solidBomb in SevenZip.readEntry (a, SevenZip.entryAt (a, 0)) end)),
          ("13a-sfx-decoy-scan", fn () => checkReject ("13a. SFX decoy scan past maxScanBytes", fn () =>
            SevenZip.openBytesWith tinyCap (Word8Vector.concat [ByteBuf.toVector decoyBuf, ok7z]))),
          ("13b-bad-next-hdr-crc", fn () => checkReject ("13b. corrupted NextHeader CRC-32", fn () =>
            SevenZip.openBytes badCrc7z)),
          ("14-zip-slip", fn () => withTmpDir (fn tmpDir => checkReject ("14. Zip-Slip traversal blocked", fn () =>
            SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes evilPath, destDir = tmpDir}))),
          ("15-posix-symlink-jail", fn () => withTmpDir (fn tmpDir => checkReject ("15. two-entry POSIX symlink-jail escape", fn () =>
            SevenZipFs.extractToDir SevenZipFs.defaultExtractOptions {archive = SevenZip.openBytes sym7z, destDir = tmpDir})))
        ]
      }
    end
end

val () = SevenZipBombBound.run ()
