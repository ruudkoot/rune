(* libraries: test/unit *)
(* Unit tests for lib/compress Bcj (11 single-stream filters + 4-stream BCJ2). *)
structure CompressBcjTests =
struct
  val check = Expect.that

  fun mkSynthBin () : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt [
      (* x86 CALL/JMP + 0F 84 JZ *)
      0xE8, 0x10, 0x00, 0x00, 0x00, 0x90, 0xE9, 0xF0, 0xFF, 0xFF, 0xFF,
      0x0F, 0x84, 0x20, 0x00, 0x00, 0x00, 0xC3, 0xE8, 0x01, 0x02, 0x00, 0x00, 0x90,
      (* ARM BL + ARM64 BL/ADRP + PPC + SPARC + Thumb + RISC-V JAL/AUIPC + IA64 *)
      0x04, 0x00, 0x00, 0xEB, 0x08, 0x00, 0x00, 0x94, 0x01, 0x00, 0x00, 0x90,
      0x48, 0x00, 0x01, 0x01, 0x40, 0x00, 0x10, 0x00, 0x00, 0xF0, 0x10, 0xF8,
      0xEF, 0x00, 0x80, 0x00, 0x97, 0x02, 0x00, 0x00, 0x13, 0x82, 0x42, 0x00,
      0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xA0, 0x00, 0x00, 0x00, 0x00,
      0xAA, 0xBB, 0xCC, 0xDD, 0x11, 0x22, 0x33
    ])

  fun streamFilter (mk : Bcj.filter * Word32.word -> Bcj.state, f, off, data, step) =
    let
      val st = mk (f, off)
      val n = Word8Vector.length data
      val acc = ref ([] : Word8Vector.vector list)
      fun lp i =
        if i >= n then ()
        else
          let val take = Int.min (step, n - i)
              val out = Bcj.processChunk (st, Word8VectorSlice.slice (data, i, SOME take))
          in if Word8Vector.length out > 0 then acc := out :: !acc else (); lp (i + take) end
      val () = lp 0
      val tail = Bcj.finish st
      val () = if Word8Vector.length tail > 0 then acc := tail :: !acc else ()
    in Word8Vector.concat (List.rev (!acc)) end

  fun testAllSingleFilters () =
    let
      val raw = Word8Vector.concat [mkSynthBin (), mkSynthBin (), mkSynthBin ()]
      val filters = [
        Bcj.X86, Bcj.Arm, Bcj.ArmThumb, Bcj.Arm64, Bcj.PowerPc,
        Bcj.Sparc, Bcj.Ia64, Bcj.RiscV, Bcj.Delta 1, Bcj.Delta 4, Bcj.Delta 256,
        Bcj.Swap2, Bcj.Swap4
      ]
      fun checkOne f =
        let
          val enc = Bcj.encode (f, 0wx1000) raw
          val dec = Bcj.decode (f, 0wx1000) enc
          val encS = streamFilter (Bcj.newEncoder, f, 0wx1000, raw, 7)
          val decS = streamFilter (Bcj.newDecoder, f, 0wx1000, encS, 5)
        in
          check ("whole invertibility", dec = raw);
          check ("streaming 7B/5B invertibility", decS = raw);
          check ("streaming matches whole encode", encS = enc)
        end
    in
      List.app checkOne filters
    end

  fun testBcj2 () =
    let
      val raw = Word8Vector.concat [mkSynthBin (), mkSynthBin (), mkSynthBin ()]
      val streams = Bcj.encodeBcj2 raw
      val dec = Bcj.decodeBcj2 {
        streams = streams,
        outSize = IntInf.fromInt (Word8Vector.length raw),
        maxOutput = SOME (IntInf.fromInt 65536)
      }
      val capRej =
        (ignore (Bcj.decodeBcj2 {streams = streams, outSize = IntInf.fromInt 100, maxOutput = SOME (IntInf.fromInt 10)}); false)
        handle Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true
    in
      check ("BCJ2 call & jump streams non-empty",
             Word8Vector.length (#call streams) > 0 andalso Word8Vector.length (#jump streams) > 0);
      check ("BCJ2 4-stream roundtrip", dec = raw);
      check ("BCJ2 maxOutput guard", capRej)
    end

  val tests =
    Test.describe "compress/bcj" [
      Test.it "all-11-single-filters-and-streaming" testAllSingleFilters,
      Test.it "bcj2-4stream-roundtrip-and-guard" testBcj2
    ]
end

structure CompressBcjMain = Main (struct val name = "compress/bcj" val tests = CompressBcjTests.tests end)
val () = CompressBcjMain.main ()
