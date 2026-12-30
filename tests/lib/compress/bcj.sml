(* libraries: test/unit *)
(* Unit tests for lib/compress Bcj (11 single-stream filters + 4-stream BCJ2). *)
structure CompressBcjTests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in Word8Vector.tabulate (n, fn i =>
      Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1)))) end

  fun expectErr (want, f) =
    (ignore (f ()); false)
    handle Deflate.CompressError {code, ...} => code = want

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
        expectErr ("OUTPUT-LIMIT", fn () =>
          Bcj.decodeBcj2 {streams = streams, outSize = IntInf.fromInt 100, maxOutput = SOME (IntInf.fromInt 10)})
      val negCapRej =
        expectErr ("INVALID-LIMIT", fn () =>
          Bcj.decodeBcj2 {streams = streams, outSize = IntInf.fromInt 0, maxOutput = SOME (IntInf.fromInt ~1)})
      (* Trailing 0xE8 / 0xE9 / 0F 84 boundary lengths *)
      val edgePayloads = [
        fromHex "",
        fromHex "e8",
        fromHex "90e8",
        fromHex "0f84",
        fromHex "e801",
        fromHex "e80102",
        fromHex "e8010203",
        fromHex "e801020304",
        fromHex "e801020304e8",
        fromHex "0f8410000000e9ffffffffe80102e8"
      ]
      val edgesOk =
        List.all (fn p =>
          let
            val st = Bcj.encodeBcj2 p
            val d = Bcj.decodeBcj2 {streams = st, outSize = IntInf.fromInt (Word8Vector.length p), maxOutput = SOME (IntInf.fromInt 1024)}
          in d = p end) edgePayloads
      (* Non-zero range coder state at end rejected *)
      val badRc =
        expectErr ("BCJ2-STREAM", fn () =>
          Bcj.decodeBcj2 {
            streams = {main = Byte.stringToBytes "ABCD", call = Word8Vector.fromList [],
                       jump = Word8Vector.fromList [], range = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w1]},
            outSize = IntInf.fromInt 4,
            maxOutput = SOME (IntInf.fromInt 16)
          })
    in
      check ("BCJ2 call & jump streams non-empty",
             Word8Vector.length (#call streams) > 0 andalso Word8Vector.length (#jump streams) > 0);
      check ("BCJ2 4-stream roundtrip", dec = raw);
      check ("BCJ2 maxOutput guard", capRej);
      check ("BCJ2 negative maxOutput raises INVALID-LIMIT", negCapRej);
      check ("BCJ2 trailing E8/E9/Jcc edge boundaries roundtrip", edgesOk);
      check ("BCJ2 non-zero trailing rcCode rejected", badRc)
    end

  fun testLiblzmaVectorsAndStreaming () =
    let
      val x86In = fromHex "e810000000e8e800000000e9f0ffffff"
      val x86Ref = fromHex "e811000000e8ee00000000e9fcffffff"
      val armIn = fromHex "040000ebfcffffeb0000a0e1"
      val armRef = fromHex "060400ebff0300eb0000a0e1"
      val armtIn = fromHex "00f010f8fff7feff00bf"
      val armtRef = fromHex "01f012f801f002f800bf"
      val arm64In = fromHex "04000094050000900400009405000090"
      val arm64Ref = fromHex "04040094050000b006040094050000b0"
      val ppcIn = fromHex "480001014bfffffd"
      val ppcRef = fromHex "4800110148001001"
      val sparcIn = fromHex "400010007ffff000"
      val sparcRef = fromHex "400014007ffff401"
      val st = Bcj.newEncoder (Bcj.X86, 0w0)
      val _ = Bcj.finish st
    in
      check ("X86 liblzma wraparound vector encode", Bcj.encode (Bcj.X86, 0wxFFFFFFFC) x86In = x86Ref);
      check ("X86 liblzma wraparound vector decode", Bcj.decode (Bcj.X86, 0wxFFFFFFFC) x86Ref = x86In);
      check ("X86 1B streaming matches liblzma", streamFilter (Bcj.newEncoder, Bcj.X86, 0wxFFFFFFFC, x86In, 1) = x86Ref);
      check ("ARM liblzma vector", Bcj.encode (Bcj.Arm, 0wx1000) armIn = armRef andalso Bcj.decode (Bcj.Arm, 0wx1000) armRef = armIn);
      check ("ARMThumb liblzma vector", Bcj.encode (Bcj.ArmThumb, 0wx1000) armtIn = armtRef andalso Bcj.decode (Bcj.ArmThumb, 0wx1000) armtRef = armtIn);
      check ("ARM64 liblzma vector", Bcj.encode (Bcj.Arm64, 0wx1000) arm64In = arm64Ref andalso Bcj.decode (Bcj.Arm64, 0wx1000) arm64Ref = arm64In);
      check ("PowerPC liblzma vector", Bcj.encode (Bcj.PowerPc, 0wx1000) ppcIn = ppcRef andalso Bcj.decode (Bcj.PowerPc, 0wx1000) ppcRef = ppcIn);
      check ("SPARC liblzma vector", Bcj.encode (Bcj.Sparc, 0wx1000) sparcIn = sparcRef andalso Bcj.decode (Bcj.Sparc, 0wx1000) sparcRef = sparcIn);
      check ("processChunk after finish raises BCJ-FINISHED",
        expectErr ("BCJ-FINISHED", fn () => Bcj.processChunk (st, Word8VectorSlice.full x86In)))
    end

  val tests =
    Test.describe "compress/bcj" [
      Test.it "all-11-single-filters-and-streaming" testAllSingleFilters,
      Test.it "bcj2-4stream-roundtrip-and-guard" testBcj2,
      Test.it "liblzma-vectors-and-streaming" testLiblzmaVectorsAndStreaming
    ]
end

structure CompressBcjMain = Main (struct val name = "compress/bcj" val tests = CompressBcjTests.tests end)
val () = CompressBcjMain.main ()
