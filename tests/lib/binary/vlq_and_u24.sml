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
      val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
      val hugeVal = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w600), Option.valOf (IntInf.fromString "9876543210123456789"))
      val hugeBuf = ByteBuf.new 16
      val () = ByteBuf.pushByte (hugeBuf, 0wx77)
      val () = ByteBuf.pushVlqBE (hugeBuf, hugeVal)
      val hugeVec = ByteBuf.toVector hugeBuf
      val hugeLen = Word8Vector.length hugeVec - 1

      val capBuf = ByteBuf.newBounded {initial = 2, maxBytes = 2}
      val () = ByteBuf.pushByte (capBuf, 0wx55)
      val capAtomic =
        ((ByteBuf.pushVlqBE (capBuf, IntInf.fromInt 16384); false)
         handle ByteBuf.CapacityExceeded => true)
      val negDomain =
        ((ignore (Binary.vlqBELength (IntInf.fromInt ~1)); false) handle Domain => true)
        andalso ((ByteBuf.pushVlqBE (capBuf, IntInf.fromInt ~1); false) handle Domain => true)
      val longOverZero = Word8Vector.tabulate (2000, fn i => if i = 1999 then 0wx00 else 0wx80)
    in
      check ("All 12 SMF Appendix / base-128 VLQ KAT vectors encode and decode identically", allOk);
      check ("getVlqBE respects allowNonMinimal and maxBytes bounds",
             Binary.getVlqBE {maxBytes = 4, allowNonMinimal = false} (nonMinVec, 0) = NONE
             andalso Binary.getVlqBE {maxBytes = 4, allowNonMinimal = true} (nonMinVec, 0) = SOME (IntInf.fromInt 1, 2)
             andalso Binary.getVlqBE {maxBytes = 4, allowNonMinimal = true} (overVec, 0) = NONE
             andalso Binary.getVlqBE {maxBytes = 0, allowNonMinimal = true} (nonMinVec, 0) = NONE);
      check ("pushVlqBE atomic on CapacityExceeded, large divide-and-conquer & overflow-safe maxBytes",
             capAtomic
             andalso ByteBuf.length capBuf = 1
             andalso ByteBuf.toVector capBuf = Word8Vector.fromList [0wx55]
             andalso negDomain
             andalso Binary.vlqBELength hugeVal = hugeLen
             andalso Binary.getVlqBE {maxBytes = maxI, allowNonMinimal = false} (hugeVec, 1)
                     = SOME (hugeVal, Word8Vector.length hugeVec)
             andalso Binary.getVlqBE {maxBytes = 2000, allowNonMinimal = false} (longOverZero, 0) = NONE
             andalso Binary.getVlqBE {maxBytes = 2000, allowNonMinimal = true} (longOverZero, 0)
                     = SOME (IntInf.fromInt 0, 2000))
    end

  fun testU24AndFourcc () =
    let
      val b = ByteBuf.new 32
      val () = ByteBuf.pushString (b, "MThd")
      val () = ByteBuf.pushU24BE (b, 0x07A120) (* 500,000 us = 120 BPM *)
      val () = ByteBuf.pushU24LE (b, 0x123456)
      val () = ByteBuf.pushU24LE (b, ~8388608)
      val () = ByteBuf.pushU24BE (b, ~1)
      val () = ByteBuf.pushF32LE (b, 1.5)
      val () = ByteBuf.pushF64LE (b, ~2.25)
      val () = ByteBuf.pushZeros (b, 8)
      val () = ByteBuf.setU64LE (b, 28, Option.valOf (IntInf.fromString "5000000000"))
      val v = ByteBuf.toVector b
    in
      check ("FourCC, u24/i24, swap24, pushF32LE/F64LE, and setU64LE roundtrip",
             Binary.fourcc (v, 0) = "MThd"
             andalso Binary.getU24BE (v, 4) = 500000
             andalso Binary.getU24LE (v, 7) = 0x123456
             andalso Binary.getI24LE (v, 10) = ~8388608
             andalso Binary.getI24BE (v, 13) = ~1
             andalso Binary.swap24 (Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6]) = Word8Vector.fromList [0w3, 0w2, 0w1, 0w6, 0w5, 0w4]
             andalso Real.== (BinaryFloat.getF32LE (v, 16), 1.5)
             andalso Real.== (BinaryFloat.getF64LE (v, 20), ~2.25)
             andalso Binary.getU64LE (v, 28) = Option.valOf (IntInf.fromString "5000000000"))
    end

  val tests =
    Test.describe "binary/vlq_and_u24"
      [Test.it "vlq-be" testVlqBE,
       Test.it "u24-and-fourcc" testU24AndFourcc]
end

structure BinaryVlqU24Main = Main (struct val name = "binary/vlq_and_u24" val tests = BinaryVlqU24Tests.tests end)
val () = BinaryVlqU24Main.main ()
