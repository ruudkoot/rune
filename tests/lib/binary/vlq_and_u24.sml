(* libraries: test/unit binary *)
(* Unit tests for M1 Binary/ByteBuf additions: big-endian base-128 VLQ,
   24-bit LE/BE readers & writers, and FourCC (docs/plans/lib/midi.md, M1). *)
structure BinaryVlqU24Tests =
struct
  val check = Expect.that

  fun testVlqBE () =
    let
      val vectors = [
        (0,          [0wx00]),
        (0x40,       [0wx40]),
        (0x7F,       [0wx7F]),
        (0x80,       [0wx81, 0wx00]),
        (0x2000,     [0wxC0, 0wx00]),
        (0x3FFF,     [0wxFF, 0wx7F]),
        (0x4000,     [0wx81, 0wx80, 0wx00]),
        (0x100000,   [0wxC0, 0wx80, 0wx00]),
        (0x1FFFFF,   [0wxFF, 0wxFF, 0wx7F]),
        (0x200000,   [0wx81, 0wx80, 0wx80, 0wx00]),
        (0x08000000, [0wxC0, 0wx80, 0wx80, 0wx00]),
        (0x0FFFFFFF, [0wxFF, 0wxFF, 0wxFF, 0wx7F])
      ]
      val allOk = List.all (fn (n, expBytes) =>
        let
          val b = ByteBuf.new 8
          val () = ByteBuf.pushVlqBE (b, IntInf.fromInt n)
          val vec = ByteBuf.toVector b
          val expVec = Word8Vector.fromList expBytes
          val dec = Binary.getVlqBE {maxBytes = 4, allowNonMinimal = false} (vec, 0)
        in
          vec = expVec
          andalso Binary.vlqBELength (IntInf.fromInt n) = length expBytes
          andalso dec = SOME (IntInf.fromInt n, length expBytes)
        end) vectors
      val nonMinVec = Word8Vector.fromList [0wx80, 0wx01]
      val overVec = Word8Vector.fromList [0wx81, 0wx80, 0wx80, 0wx80, 0wx00]
    in
      check ("All 12 SMF Appendix / base-128 VLQ KAT vectors encode and decode identically", allOk);
      check ("getVlqBE respects allowNonMinimal and maxBytes bounds",
             Binary.getVlqBE {maxBytes = 4, allowNonMinimal = false} (nonMinVec, 0) = NONE
             andalso Binary.getVlqBE {maxBytes = 4, allowNonMinimal = true} (nonMinVec, 0) = SOME (IntInf.fromInt 1, 2)
             andalso Binary.getVlqBE {maxBytes = 4, allowNonMinimal = true} (overVec, 0) = NONE)
    end

  fun testU24AndFourcc () =
    let
      val b = ByteBuf.new 16
      val () = ByteBuf.pushString (b, "MThd")
      val () = ByteBuf.pushU24BE (b, 0x07A120) (* 500,000 us = 120 BPM *)
      val () = ByteBuf.pushU24LE (b, 0x123456)
      val v = ByteBuf.toVector b
    in
      check ("FourCC, getU24BE, and getU24LE roundtrip",
             Binary.fourcc (v, 0) = "MThd"
             andalso Binary.getU24BE (v, 4) = 500000
             andalso Binary.getU24LE (v, 7) = 0x123456)
    end

  val tests =
    Test.describe "binary/vlq_and_u24"
      [Test.it "vlq-be" testVlqBE,
       Test.it "u24-and-fourcc" testU24AndFourcc]
end

structure BinaryVlqU24Main = Main (struct val name = "binary/vlq_and_u24" val tests = BinaryVlqU24Tests.tests end)
val () = BinaryVlqU24Main.main ()
