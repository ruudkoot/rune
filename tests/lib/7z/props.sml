(* libraries: test/unit random binary compress *)
(* Seeded randomized property tests for Lzma2, Bcj, Ppmd, SevenZip/Stream,
   and SevenZipEditor reference-model & raw-folder preservation. *)
structure SevenZipPropsTests =
struct
  val check = Expect.that

  fun drawBytes (g, maxLen) =
    let
      val (n, g) = Random.int (0, maxLen) g
      val (mode, g) = Random.int (0, 3) g
      fun mk (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | mk (k, g, acc) =
            let
              val (b, g) =
                if mode = 0 then Random.int (65, 70) g
                else if mode = 1 then Random.int (0, 255) g
                else if mode = 2 then (65 + (k mod 4), g)
                else (0, g)
            in mk (k - 1, g, Word8.fromInt b :: acc) end
    in mk (n, g, []) end

  fun testCodecsProp () =
    let
      val lz2Opts : Lzma2.encode_options = {props = {lc = 3, lp = 0, pb = 2, dictSize = 16384}, level = Deflate.Fast}
      val ppmdP : Ppmd.params = {order = 4, memSize = 65536}
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (v, g) = drawBytes (g, 700)
              val {data = c2, dictProp} = Lzma2.compress lz2Opts v
              val ok2 = Lzma2.decompress dictProp c2 = v
              val cp = Ppmd.compress7z ppmdP v
              val okP = Ppmd.decompress7z (ppmdP, IntInf.fromInt (Word8Vector.length v)) cp = v
              val okBcj = Bcj.decode (Bcj.X86, 0w0) (Bcj.encode (Bcj.X86, 0w0) v) = v
            in ok2 andalso okP andalso okBcj andalso trial (t - 1, g) end
    in
      check ("Lzma2 + Ppmd + Bcj 24 randomized trials", trial (24, Random.fromSeed 0w20261214))
    end

  fun testArchiveStreamAndEditorProp () =
    let
      val opts : SevenZip.write_options = {
        method = SevenZip.WriteLzma2 ({lc = 3, lp = 0, pb = 2, dictSize = 16384}, Deflate.Fast),
        filter = SevenZip.NoFilter, solid = SevenZip.NonSolid,
        compressHeaders = true, password = NONE, encryptHeaders = false,
        kdfCyclesPower = 10, prefix = Word8Vector.fromList [],
        reproducible = false, fixedTime = NONE, sortEntries = false,
        deterministicCryptoSeed = NONE
      }
      fun readRawF (a, fi) =
        let val b = ByteBuf.new 64
            val () = SevenZip.streamRawFolder (a, fi, fn sl => ByteBuf.pushSlice (b, sl))
        in ByteBuf.toVector b end
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (vKeep, g) = drawBytes (g, 400)
              val (vRepl, g) = drawBytes (g, 300)
              val (vAdd, g) = drawBytes (g, 300)
              val keepData = if Word8Vector.length vKeep = 0 then Byte.stringToBytes "K" else vKeep
              val a0B = SevenZip.createBytes opts [
                {header = SevenZip.makeEntryHeader "keep.bin", data = keepData},
                {header = SevenZip.makeEntryHeader "drop.bin", data = Byte.stringToBytes "drop"},
                {header = SevenZip.makeEntryHeader "edit.bin", data = Byte.stringToBytes "old"}
              ]
              val a0 = SevenZip.openBytes a0B
              val rawKeep0 = readRawF (a0, 0)
              val ed = SevenZipEditor.openBytes a0B
              val () = ignore (SevenZipEditor.remove ed "drop.bin")
              val () = SevenZipEditor.replaceBytes ed ("edit.bin", vRepl)
              val () = SevenZipEditor.addBytes ed (SevenZip.makeEntryHeader "new.bin", vAdd)
              val a1B = SevenZipEditor.commitToBytes opts ed
              val a1 = SevenZip.openBytes a1B
              val ok =
                SevenZip.entryCount a1 = 3 andalso
                SevenZip.find (a1, "drop.bin") = NONE andalso
                readRawF (a1, 0) = rawKeep0 andalso
                SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "keep.bin"))) = keepData andalso
                SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "edit.bin"))) = vRepl andalso
                SevenZip.readEntry (a1, Option.valOf (SevenZip.find (a1, "new.bin"))) = vAdd
            in ok andalso trial (t - 1, g) end
    in
      check ("SevenZipEditor reference model + raw folder preservation (20 trials)",
             trial (20, Random.fromSeed 0w77665544))
    end

  val tests =
    Test.describe "7z/props" [
      Test.it "codecs-lzma2-ppmd-bcj-prop" testCodecsProp,
      Test.it "archive-stream-editor-prop" testArchiveStreamAndEditorProp
    ]
end

structure SevenZipPropsMain = Main (struct val name = "7z/props" val tests = SevenZipPropsTests.tests end)
val () = SevenZipPropsMain.main ()
