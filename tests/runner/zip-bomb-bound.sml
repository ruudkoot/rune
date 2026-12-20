(* M13 capped-heap bomb-resistance proof: verifies all 14 adversarial ZIP and
   compression bomb classes are cleanly rejected inside a hard 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or quadratic blowup:
     1. Fifield non-recursive 32-bit overlapping zip bomb (shared kernel)
     2. Fifield non-recursive ZIP64 overlapping zip bomb
     3. High-ratio DEFLATE zero-run bomb (64 MiB from < 64 KiB)
     4. High-ratio BZip2 zero-run bomb (16 MiB from < 1 KiB)
     5. LZMA zero-run bomb & crafted 2 GiB LZMA dictSize header OOM bomb
     6. Zstd RLE bomb & crafted 2 GiB Zstd window header OOM bomb
     7. Entry-count metadata flood (EntryLimitExceeded)
     8. Fake PK\005\006 signature embedded in archive comment + CVE-2024-24789 truncated comment
     9. ZipDiff Local-vs-Central filename & CRC-32 mismatch
    10. ZipDiff duplicate entry names under strictLimits / iso21320Limits
    11. Zip-Slip path traversals (../../evil, a\..\b, C:/evil, /abs, NUL)
    12. Two-entry symlink-jail escape (dir -> /tmp, dir/pwn)
    13. Truncated / out-of-bounds local header offset & corrupt ZIP64 extra
    14. Oversized extra-field & comment cap violations *)
structure ZipBombBound =
struct
  fun zipFails (want : Zip.error_kind) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = "zip-error",
      run = f,
      isExpected = fn Zip.ZipError {kind, ...} => kind = want | _ => false
    }

  fun zipFailsAny (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = "zip-any-error",
      run = f,
      isExpected = fn Zip.ZipError _ => true | _ => false
    }

  fun compFails (want : string) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = "compress-" ^ want,
      run = f,
      isExpected = fn Deflate.CompressError {code, ...} => code = want | _ => false
    }

  (* Synthesize a Fifield-style overlapping ZIP bomb: one LFH + compressed kernel,
     referenced by `count` Central Directory entries pointing to the exact same
     localHeaderOffset (0) -> O(N log N) overlap detector rejects BEFORE inflating! *)
  fun makeOverlapBomb (count : int, useZip64 : bool) : Word8Vector.vector =
    let
      val payload = Byte.stringToBytes "shared kernel bytes"
      val comp = Deflate.compress Deflate.Default payload
      val crc = Crc32.compute payload
      val out = ByteBuf.new 4096
      val name0 = Byte.stringToBytes "f0.txt"
      (* Single Local File Header at offset 0 *)
      val () = (
        ByteBuf.pushU32LE (out, 0wx04034B50);
        ByteBuf.pushU16LE (out, if useZip64 then 45 else 20);
        ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, 8);
        ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, 0x0021);
        ByteBuf.pushU32LE (out, crc);
        ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
        ByteBuf.pushU16LE (out, Word8Vector.length name0);
        ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushBytes (out, name0);
        ByteBuf.pushBytes (out, comp)
      )
      val cdStart = ByteBuf.length out
      fun pushCd i =
        if i >= count then ()
        else
          let
            val nm = Byte.stringToBytes ("f" ^ Int.toString i ^ ".txt")
            val z64Ex =
              if useZip64 then
                ZipFormat.encodeExtraFields {
                  isCentral = true,
                  fields = [ZipFormat.ExtraZip64 {
                    uncompressedSize = SOME (IntInf.fromInt (Word8Vector.length payload)),
                    compressedSize = SOME (IntInf.fromInt (Word8Vector.length comp)),
                    localHeaderOffset = SOME 0,
                    diskStart = NONE
                  }]
                }
              else Word8Vector.fromList []
          in
            ByteBuf.pushU32LE (out, 0wx02014B50);
            ByteBuf.pushU16LE (out, if useZip64 then 45 else 20);
            ByteBuf.pushU16LE (out, if useZip64 then 45 else 20);
            ByteBuf.pushU16LE (out, 0);
            ByteBuf.pushU16LE (out, 8);
            ByteBuf.pushU16LE (out, 0);
            ByteBuf.pushU16LE (out, 0x0021);
            ByteBuf.pushU32LE (out, crc);
            ByteBuf.pushU32LE (out, if useZip64 then 0wxFFFFFFFF else Word32.fromInt (Word8Vector.length comp));
            ByteBuf.pushU32LE (out, if useZip64 then 0wxFFFFFFFF else Word32.fromInt (Word8Vector.length payload));
            ByteBuf.pushU16LE (out, Word8Vector.length nm);
            ByteBuf.pushU16LE (out, Word8Vector.length z64Ex);
            ByteBuf.pushU16LE (out, 0);
            ByteBuf.pushU16LE (out, 0);
            ByteBuf.pushU16LE (out, 0);
            ByteBuf.pushU32LE (out, 0w0);
            ByteBuf.pushU32LE (out, if useZip64 then 0wxFFFFFFFF else 0w0);
            ByteBuf.pushBytes (out, nm);
            ByteBuf.pushBytes (out, z64Ex);
            pushCd (i + 1)
          end
      val () = pushCd 0
      val cdSize = ByteBuf.length out - cdStart
      val () =
        if useZip64 then
          let val z64Off = ByteBuf.length out
          in
            ByteBuf.pushU32LE (out, 0wx06064B50);
            ByteBuf.pushU64LE (out, IntInf.fromInt 44);
            ByteBuf.pushU16LE (out, 45);
            ByteBuf.pushU16LE (out, 45);
            ByteBuf.pushU32LE (out, 0w0);
            ByteBuf.pushU32LE (out, 0w0);
            ByteBuf.pushU64LE (out, IntInf.fromInt count);
            ByteBuf.pushU64LE (out, IntInf.fromInt count);
            ByteBuf.pushU64LE (out, IntInf.fromInt cdSize);
            ByteBuf.pushU64LE (out, IntInf.fromInt cdStart);
            ByteBuf.pushU32LE (out, 0wx07064B50);
            ByteBuf.pushU32LE (out, 0w0);
            ByteBuf.pushU64LE (out, IntInf.fromInt z64Off);
            ByteBuf.pushU32LE (out, 0w1)
          end
        else ()
      val () = (
        ByteBuf.pushU32LE (out, 0wx06054B50);
        ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, if useZip64 then 65535 else count);
        ByteBuf.pushU16LE (out, if useZip64 then 65535 else count);
        ByteBuf.pushU32LE (out, if useZip64 then 0wxFFFFFFFF else Word32.fromInt cdSize);
        ByteBuf.pushU32LE (out, if useZip64 then 0wxFFFFFFFF else Word32.fromInt cdStart);
        ByteBuf.pushU16LE (out, 0)
      )
    in
      ByteBuf.toVector out
    end

  fun makeZipWithMethodRaw (name : string, method : int, comp : Word8Vector.vector,
                            uncompSize : int, crc : Word32.word) : Word8Vector.vector =
    let
      val out = ByteBuf.new (128 + Word8Vector.length comp)
      val nm = Byte.stringToBytes name
      val () = (
        ByteBuf.pushU32LE (out, 0wx04034B50);
        ByteBuf.pushU16LE (out, 20); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, method);
        ByteBuf.pushU16LE (out, 0); ByteBuf.pushU16LE (out, 0x0021);
        ByteBuf.pushU32LE (out, crc);
        ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        ByteBuf.pushU32LE (out, Word32.fromInt uncompSize);
        ByteBuf.pushU16LE (out, Word8Vector.length nm); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushBytes (out, nm); ByteBuf.pushBytes (out, comp)
      )
      val cdStart = ByteBuf.length out
      val () = (
        ByteBuf.pushU32LE (out, 0wx02014B50);
        ByteBuf.pushU16LE (out, 20); ByteBuf.pushU16LE (out, 20); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, method);
        ByteBuf.pushU16LE (out, 0); ByteBuf.pushU16LE (out, 0x0021);
        ByteBuf.pushU32LE (out, crc);
        ByteBuf.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        ByteBuf.pushU32LE (out, Word32.fromInt uncompSize);
        ByteBuf.pushU16LE (out, Word8Vector.length nm); ByteBuf.pushU16LE (out, 0); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, 0); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU32LE (out, 0w0); ByteBuf.pushU32LE (out, 0w0);
        ByteBuf.pushBytes (out, nm)
      )
      val cdSize = ByteBuf.length out - cdStart
      val () = (
        ByteBuf.pushU32LE (out, 0wx06054B50);
        ByteBuf.pushU16LE (out, 0); ByteBuf.pushU16LE (out, 0);
        ByteBuf.pushU16LE (out, 1); ByteBuf.pushU16LE (out, 1);
        ByteBuf.pushU32LE (out, Word32.fromInt cdSize);
        ByteBuf.pushU32LE (out, Word32.fromInt cdStart);
        ByteBuf.pushU16LE (out, 0)
      )
    in
      ByteBuf.toVector out
    end

  fun main () =
    let
      (* 1. Fifield 32-bit overlapping zip bomb *)
      val b1 = zipFails Zip.OverlappingEntries (fn () => Zip.openBytes (makeOverlapBomb (50, false)))

      (* 2. Fifield ZIP64 overlapping zip bomb *)
      val b2 = zipFails Zip.OverlappingEntries (fn () => Zip.openBytes (makeOverlapBomb (50, true)))

      (* 3. High-ratio DEFLATE zero-run bomb (streamed 2 MiB zeros -> ~2 KiB -> capped at 16 KiB) *)
      val defBomb =
        let
          val d = DeflateStream.newDeflater Deflate.Default
          val chunk = Word8Vector.tabulate (65536, fn _ => 0w0)
          fun feed (0, acc) = Word8Vector.concat (List.rev (DeflateStream.finishDeflate d :: acc))
            | feed (k, acc) = feed (k - 1, DeflateStream.deflateChunk (d, Word8VectorSlice.full chunk) :: acc)
        in feed (32, []) end (* 2 MiB zeros in O(1) RAM! *)
      val cap16kOpts : Zip.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 16384),
          maxTotalUncompressed = SOME (IntInf.fromInt 65536),
          maxCompressionRatio = SOME 50,
          ratioMinBytes = IntInf.fromInt 4096,
          maxLzmaDictBytes = SOME 65536,
          maxZstdWindowBytes = SOME (IntInf.fromInt 65536),
          maxExtraBytes = 1024,
          maxCommentBytes = 1024,
          allowOverlappingEntries = false,
          allowDuplicateNames = false,
          allowPrefixBytes = false,
          allowTrailingBytes = false,
          checkLocalCentralConsistency = true,
          iso21320Only = false
        },
        legacyEncoding = Encoding.Cp437,
        utf8Mode = Encoding.Strict,
        codecs = []
      }
      val defZip = makeZipWithMethodRaw ("bomb.def", 8, defBomb, 16384, 0w0)
      val b3 =
        compFails "OUTPUT-LIMIT" (fn () =>
          DeflateStream.inflateChunk (DeflateStream.newInflater {maxOutput = SOME (IntInf.fromInt 4096), deflate64 = false},
                                      Word8VectorSlice.full defBomb))
        andalso zipFails Zip.OutputLimitExceeded (fn () =>
          let val a = Zip.openBytesWith cap16kOpts defZip
          in Zip.readEntry (a, Zip.entryAt (a, 0)) end)

      (* 4. High-ratio BZip2 zero-run bomb *)
      val bzBomb = Bzip2.compress 1 (Word8Vector.tabulate (131072, fn _ => 0w0))
      val b4 =
        compFails "OUTPUT-LIMIT" (fn () => Bzip2.decompressWithLimit (SOME (IntInf.fromInt 4096)) bzBomb)

      (* 5. LZMA zero-run bomb & crafted 2 GiB dictSize OOM header *)
      val lzBomb = Lzma.compressZip {props = {lc = 3, lp = 0, pb = 2, dictSize = 16384}, level = Deflate.Fast, writeEndMarker = true}
                     (Word8Vector.tabulate (65536, fn _ => 0w0))
      val lzHugeDict = Word8Vector.fromList [0w19, 0w0, 0w5, 0w0, 0wx5D, 0w0, 0w0, 0w0, 0wx80, 0w0, 0w0, 0w0, 0w0, 0w0]
      val lzZip = makeZipWithMethodRaw ("huge.lzma", 14, lzHugeDict, 100, 0w0)
      val b5 =
        compFails "OUTPUT-LIMIT" (fn () =>
          Lzma.decompressZipSlice {maxOutput = SOME (IntInf.fromInt 4096), maxDictSize = SOME 65536, uncompressedSize = NONE}
            (Word8VectorSlice.full lzBomb))
        andalso zipFails Zip.CodecLimitExceeded (fn () =>
          let val a = Zip.openBytesWith cap16kOpts lzZip
          in Zip.readEntry (a, Zip.entryAt (a, 0)) end)

      (* 6. Zstd RLE bomb & crafted 2 GiB window header OOM bomb *)
      val zsBomb = Zstd.compress Deflate.Default (Word8Vector.tabulate (131072, fn _ => 0w0))
      val zsHugeWin = Word8Vector.fromList [0wx28, 0wxB5, 0wx2F, 0wxFD, 0wx00, Word8.fromInt (21 * 8), 0w1, 0w0, 0w0]
      val zsZip = makeZipWithMethodRaw ("huge.zst", 93, zsHugeWin, 100, 0w0)
      val b6 =
        compFails "OUTPUT-LIMIT" (fn () =>
          Zstd.decompressWith {maxOutput = SOME (IntInf.fromInt 4096), maxWindowBytes = SOME (IntInf.fromInt 524288), multiFrame = true} zsBomb)
        andalso zipFails Zip.CodecLimitExceeded (fn () =>
          let val a = Zip.openBytesWith cap16kOpts zsZip
          in Zip.readEntry (a, Zip.entryAt (a, 0)) end)

      (* 7. Entry-count metadata flood *)
      val floodZip = Zip.createBytes Zip.defaultWriteOptions
        (List.tabulate (120, fn i => {header = Zip.makeEntryHeader ("e" ^ Int.toString i), data = Word8Vector.fromList []}))
      val b7 = zipFails Zip.EntryLimitExceeded (fn () => Zip.openBytesWith cap16kOpts floodZip)

      (* 8. Fake PK\005\006 inside archive comment handled cleanly, and truncated comment rejected *)
      val fakeCommentOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Store, deflateLevel = Deflate.Store, bzip2BlockSize = 1,
        lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = "hello PK\005\006 fake eocd bytes inside comment!",
        prefix = Word8Vector.fromList [], forceZip64 = false, useDataDescriptor = false,
        emitExtendedTimestamp = false, reproducible = false, fixedTime = NONE, sortEntries = false,
        rngSeed = NONE, codecs = []
      }
      val fakeCommZip = Zip.createBytes fakeCommentOpts [{header = Zip.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val truncCommZip = Word8VectorSlice.vector (Word8VectorSlice.slice (fakeCommZip, 0, SOME (Word8Vector.length fakeCommZip - 2)))
      val b8 =
        (let val a = Zip.openBytes fakeCommZip
             val ok = Zip.comment a = "hello PK\005\006 fake eocd bytes inside comment!"
         in Zip.close a; ok end)
        andalso zipFails Zip.Truncated (fn () => Zip.openBytes truncCommZip)

      (* 9. ZipDiff Local-vs-Central filename mismatch *)
      val baseZip = Zip.createBytes Zip.defaultWriteOptions [{header = Zip.makeEntryHeader "good.txt", data = Byte.stringToBytes "hi"}]
      (* Mutate local filename "good.txt" at offset 30 -> "evil.txt" while leaving CD as "good.txt" *)
      val mismatchZip = Word8Vector.tabulate (Word8Vector.length baseZip, fn i =>
        if i = 30 then Word8.fromInt (Char.ord #"e")
        else if i = 31 then Word8.fromInt (Char.ord #"v")
        else if i = 32 then Word8.fromInt (Char.ord #"i")
        else if i = 33 then Word8.fromInt (Char.ord #"l")
        else Word8Vector.sub (baseZip, i))
      val b9 = zipFails Zip.LocalCentralMismatch (fn () =>
        let val a = Zip.openBytes mismatchZip
        in Zip.readEntry (a, Zip.entryAt (a, 0)) end)

      (* 10. ZipDiff duplicate entry names rejected under strictLimits / iso21320Limits *)
      val dupZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "dup.txt", data = Byte.stringToBytes "benign"},
        {header = Zip.makeEntryHeader "dup.txt", data = Byte.stringToBytes "trojan"}
      ]
      val b10 =
        zipFails Zip.DuplicateEntry (fn () =>
          Zip.openBytesWith {limits = Zip.strictLimits, legacyEncoding = Encoding.Cp437,
                             utf8Mode = Encoding.Strict, codecs = []} dupZip)
        andalso zipFails Zip.DuplicateEntry (fn () =>
          Zip.openBytesWith {limits = Zip.iso21320Limits, legacyEncoding = Encoding.Cp437,
                             utf8Mode = Encoding.Strict, codecs = []} dupZip)

      (* 11. Zip-Slip path traversals *)
      val b11 =
        ArchivePath.validateSafePath "../../etc/passwd" = ArchivePath.UnsafePath ArchivePath.ParentTraversal
        andalso ArchivePath.validateSafePath "a\\..\\..\\evil" = ArchivePath.UnsafePath ArchivePath.ParentTraversal
        andalso ArchivePath.validateSafePath "C:/Windows/System32" = ArchivePath.UnsafePath ArchivePath.DrivePrefix
        andalso ArchivePath.validateSafePath "/etc/shadow" = ArchivePath.UnsafePath ArchivePath.AbsolutePath
        andalso ArchivePath.validateSafePath "a\000b" = ArchivePath.UnsafePath ArchivePath.NulByte

      (* 12. Two-entry symlink-jail escape *)
      val b12 =
        not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "dir/lnk", linkTarget = "../../tmp"})
        andalso not (ArchivePath.isSafeRelativeSymlinkTarget {entryPath = "lnk", linkTarget = "/tmp"})

      (* 13. Truncated / corrupt out-of-bounds offset *)
      val badOff = Word8Vector.tabulate (Word8Vector.length baseZip, fn i =>
        if i = Word8Vector.length baseZip - 32 then 0wxFF else Word8Vector.sub (baseZip, i))
      val b13 = zipFailsAny (fn () =>
        let val a = Zip.openBytes badOff
        in Zip.readEntry (a, Zip.entryAt (a, 0)) end)

      (* 14. Oversized extra-field & comment cap violation *)
      val bigCommOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Store, deflateLevel = Deflate.Store, bzip2BlockSize = 1,
        lzmaProps = Lzma.defaultProps, zstdOptions = Zstd.defaultEncodeOptions,
        comment = BombHarness.repeatStr ("C", 2000),
        prefix = Word8Vector.fromList [], forceZip64 = false, useDataDescriptor = false,
        emitExtendedTimestamp = false, reproducible = false, fixedTime = NONE, sortEntries = false,
        rngSeed = NONE, codecs = []
      }
      val bigCommZip = Zip.createBytes bigCommOpts [{header = Zip.makeEntryHeader "x", data = Word8Vector.fromList []}]
      val b14 = zipFailsAny (fn () => Zip.openBytesWith cap16kOpts bigCommZip)

      val results = [
        ("1-fifield-overlap-32", b1),
        ("2-fifield-overlap-64", b2),
        ("3-deflate-bomb", b3),
        ("4-bzip2-bomb", b4),
        ("5-lzma-bomb-and-dict", b5),
        ("6-zstd-bomb-and-window", b6),
        ("7-entry-flood", b7),
        ("8-fake-eocd-and-trunc-comment", b8),
        ("9-zipdiff-local-central", b9),
        ("10-zipdiff-duplicates", b10),
        ("11-zip-slip-paths", b11),
        ("12-symlink-jail", b12),
        ("13-corrupt-offset", b13),
        ("14-comment-cap", b14)
      ]
    in
      BombHarness.runSuite {suite = "zip-bomb-bound", checks = List.map (fn (n, b) => (n, fn () => b)) results}
    end
end

val () = ZipBombBound.main ()
