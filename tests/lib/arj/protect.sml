(* libraries: test/unit binary checksum *)
(* ArjProtect: ARJ-PROTECT ("PSigx\0" trailer & standalone .xrj) creation,
   verification, 1-sector & 2-sector-per-stripe mathematical repair,
   damaged parity resilience, stripping, and OOM header guards. *)
structure ArjProtectTests =
struct
  val check = Expect.that

  fun mkPrng (n : int, seed0 : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed0
      fun next () =
        let val x = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
        in st := x; Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (x, 0w24))) end
    in Word8Vector.tabulate (n, fn _ => next ()) end

  fun corruptRanges (v : Word8Vector.vector, ranges : (int * int) list) : Word8Vector.vector =
    let
      val arr = Word8Array.tabulate (Word8Vector.length v, fn i => Word8Vector.sub (v, i))
      fun flip (off, len) =
        let fun lp i =
              if i >= len then ()
              else (Word8Array.update (arr, off + i, Word8.xorb (Word8Array.sub (arr, off + i), 0wxA5)); lp (i + 1))
        in lp 0 end
    in
      List.app flip ranges;
      Word8Array.vector arr
    end

  fun testAttachVerifyAndTwoSectorRepair () =
    let
      val payload = mkPrng (12000, 0wx13579BDF)
      val base = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "data.bin", data = payload}]
      val protected = ArjProtect.attachBytes {archiveBytes = base, factor = 2}
      val infOpt = ArjProtect.inspectBytes protected
      val () = check ("inspectBytes finds PSigx", Option.isSome infOpt)
      val inf = Option.valOf infOpt
      val baseLen = IntInf.toInt (#signatureOffset inf)
      val cleanPrefix = Word8VectorSlice.vector (Word8VectorSlice.slice (protected, 0, SOME baseLen))
      val () = check ("verifyBytes Intact",
        ArjProtect.verifyBytes ArjProtect.defaultLimits {archiveBytes = protected, externalXrj = NONE} = ArjProtect.Intact)

      (* Corrupt 1 sector in stripe 0 (sector 0 at byte 200) *)
      val dmg1 = corruptRanges (protected, [(200, 128)])
      val () =
        case ArjProtect.verifyBytes ArjProtect.defaultLimits {archiveBytes = dmg1, externalXrj = NONE} of
          ArjProtect.DamagedRecoverable {damagedSectors = 1} => check ("1 sector detected", true)
        | _ => check ("1 sector detected", false)
      val (rep1, r1) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = dmg1, externalXrj = NONE}
      val () = check ("1 sector repaired bit-for-bit",
        #repaired r1 andalso #sectorsRecovered r1 = 1 andalso
        Word8VectorSlice.vector (Word8VectorSlice.slice (rep1, 0, SOME baseLen)) = cleanPrefix)

      (* Corrupt 2 sectors in the SAME stripe (totalBlocks=2 -> stripe 0 has sectors at 0, 2048, 4096, 6144...) *)
      val dmg2 = corruptRanges (protected, [(100, 64), (4096 + 50, 90)])
      val (rep2, r2) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = dmg2, externalXrj = NONE}
      val () = check ("2 sectors in same stripe repaired bit-for-bit",
        #repaired r2 andalso #sectorsRecovered r2 = 2 andalso
        Word8VectorSlice.vector (Word8VectorSlice.slice (rep2, 0, SOME baseLen)) = cleanPrefix)
      val aRep = Arj.openBytes rep2
      val () = check ("repaired archive reads exact payload", Arj.readEntry (aRep, Arj.entryAt (aRep, 0)) = payload)
      val () = Arj.close aRep

      (* Corrupt 1 data sector AND damage parity stripe #1 (protpad), forcing recovery from rotated parity stripe #2! *)
      val dataOff = IntInf.toInt (#dataOffset inf)
      val tb = #totalBlocks inf
      val dmgParity = corruptRanges (protected, [(2048 + 30, 40), (dataOff + tb * 1024 + 50, 16)])
      val (repP, rP) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = dmgParity, externalXrj = NONE}
      val () = check ("repaired via rotated parity stripe when primary parity damaged",
        #repaired rP andalso Word8VectorSlice.vector (Word8VectorSlice.slice (repP, 0, SOME baseLen)) = cleanPrefix)

      (* Corrupt 3 sectors in the SAME stripe -> must fail cleanly as unrecoverable *)
      val dmg3 = corruptRanges (protected, [(100, 16), (2048 + 100, 16), (4096 + 100, 16)])
      val () = Expect.raises ("3 damaged sectors in one stripe rejected",
        fn ArjProtect.ProtectError _ => true | _ => false,
        fn () => ignore (ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = dmg3, externalXrj = NONE}))

      (* Standalone external .xrj & stripBytes *)
      val xrj = ArjProtect.createProtectionBytes {archiveBytes = base, factor = 1}
      val dmgBase = corruptRanges (base, [(500, 200), (2048 + 100, 150)])
      val (repExt, _) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = dmgBase, externalXrj = SOME xrj}
      val () = check ("external .xrj 2-sector repair exact", repExt = base)
      val stripped = ArjProtect.stripBytes protected
      val () = check ("stripBytes removes PSigx", not (Option.isSome (ArjProtect.inspectBytes stripped)))
      val aStrip = Arj.openBytes stripped
      val () = check ("stripped archive still valid", Arj.readEntry (aStrip, Arj.entryAt (aStrip, 0)) = payload)
      val () = Arj.close aStrip
    in
      ()
    end

  fun testLimitsAndFileRecovery () =
    let
      val payload = mkPrng (6000, 0wxCAFE1234)
      val base = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "f.bin", data = payload}]
      val prot = ArjProtect.attachBytes {archiveBytes = base, factor = 2}
      val tinyLim : ArjProtect.limits = {maxProtectionBlocks = 1, maxRecoverBytes = IntInf.fromInt 100000}
      val () = Expect.raises ("maxProtectionBlocks enforced",
        fn ArjProtect.ProtectError _ => true | _ => false,
        fn () => ignore (ArjProtect.recoverBytes tinyLim {archiveBytes = prot, externalXrj = NONE}))

      val inP = OS.FileSys.tmpName ()
      val outP = OS.FileSys.tmpName ()
      val dmg = corruptRanges (prot, [(128, 64)])
      val outs = BinIO.openOut inP
      val () = (BinIO.output (outs, dmg); BinIO.closeOut outs)
      val rep = ArjProtect.recoverFile ArjProtect.defaultLimits {archivePath = inP, externalXrjPath = NONE, outPath = outP}
      val () = check ("recoverFile repaired", #repaired rep andalso #sectorsRecovered rep = 1)
      val () = Arj.withArchive outP (fn a =>
        check ("recoverFile payload intact", Arj.readEntry (a, Arj.entryAt (a, 0)) = payload))
      val () = OS.FileSys.remove inP handle _ => ()
      val () = OS.FileSys.remove outP handle _ => ()

      (* Crafted ARJ-PROTECT with totalBlocks=1 but origSize=1_000_000 (> 494*1024) must raise ProtectError, not Subscript *)
      val badPad = Word8Array.array (4096, 0w0)
      val () = (Word8Array.update (badPad, 4, 0wx11); Word8Array.update (badPad, 5, 0wx11))
      val () = (Word8Array.update (badPad, 6, 0wx01); Word8Array.update (badPad, 7, 0wx00)) (* totalBlocks = 1 *)
      val () = (Word8Array.update (badPad, 8, 0wx00); Word8Array.update (badPad, 9, 0wx04)) (* sectorSize = 1024 *)
      (* origSize = 1000000 = 0x000F4240 *)
      val () = (Word8Array.update (badPad, 10, 0wx40); Word8Array.update (badPad, 11, 0wx42);
                Word8Array.update (badPad, 12, 0wx0F); Word8Array.update (badPad, 13, 0wx00))
      (* Uninverted CRC32 matching recovery.c *)
      val rawCrc = Crc32.updateArraySlice (Crc32.init, Word8ArraySlice.slice (badPad, 4, SOME 1020))
      val () = (Word8Array.update (badPad, 0, Word8.fromInt (Word32.toInt (Word32.andb (rawCrc, 0wxFF))));
                Word8Array.update (badPad, 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (rawCrc, 0w8), 0wxFF))));
                Word8Array.update (badPad, 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (rawCrc, 0w16), 0wxFF))));
                Word8Array.update (badPad, 3, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (rawCrc, 0w24), 0wxFF)))))
      val () = Expect.raises ("crafted totalBlocks*maxSections < origSize raises ProtectError instead of Subscript",
        fn ArjProtect.ProtectError _ => true | _ => false,
        fn () => ignore (ArjProtect.recoverBytes ArjProtect.defaultLimits {
          archiveBytes = base,
          externalXrj = SOME (Word8Array.vector badPad)
        }))
    in
      ()
    end

  val tests =
    Test.describe "arj/protect" [
      Test.it "attach-verify-1-and-2-sector-repair" testAttachVerifyAndTwoSectorRepair,
      Test.it "limits-and-file-recovery" testLimitsAndFileRecovery
    ]
end

structure ArjProtectMain =
  Main (struct val name = "arj/protect" val tests = ArjProtectTests.tests end)
val () = ArjProtectMain.main ()
