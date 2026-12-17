(* libraries: test/unit *)
(* Unit tests for Crc64 (ECMA-182 CRC-64-XZ). *)
structure CompressCrc64Tests =
struct
  val check = Expect.that

  val tests =
    Test.describe "compress/crc64" [
      Test.it "check-123456789" (fn () =>
        (check ("123456789 = 0x995DC9BBDF1939FA", Crc64.xzComputeString "123456789" = 0wx995DC9BBDF1939FA);
         check ("empty = 0", Crc64.xzCompute (Byte.stringToBytes "") = 0wx0000000000000000))),

      Test.it "incremental-slice-and-array-slice" (fn () =>
        let
          val msg = Byte.stringToBytes "The quick brown fox jumps over the lazy dog 0123456789"
          val whole = Crc64.xzCompute msg
          val byByte =
            Crc64.xzFinalize
              (Word8Vector.foldl (fn (b, c) => Crc64.xzUpdateByte (c, b)) Crc64.xzInit msg)
          val s1 = Word8VectorSlice.slice (msg, 0, SOME 13)
          val s2 = Word8VectorSlice.slice (msg, 13, NONE)
          val bySlice = Crc64.xzFinalize (Crc64.xzUpdateSlice (Crc64.xzUpdateSlice (Crc64.xzInit, s1), s2))
          val arr = Word8Array.tabulate (Word8Vector.length msg, fn i => Word8Vector.sub (msg, i))
          val byArr = Crc64.xzFinalize (Crc64.xzUpdateArraySlice (Crc64.xzInit, Word8ArraySlice.full arr))
        in
          check ("byByte", byByte = whole);
          check ("bySlice", bySlice = whole);
          check ("byArr", byArr = whole);
          check ("computeSlice", Crc64.xzComputeSlice (Word8VectorSlice.full msg) = whole)
        end)
    ]
end

structure CompressCrc64Main = Main (struct val name = "compress/crc64" val tests = CompressCrc64Tests.tests end)
val () = CompressCrc64Main.main ()
