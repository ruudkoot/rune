(* libraries: test/unit checksum *)
(* Unit tests for Crc64Xz (ECMA-182 CRC-64-XZ). *)
structure CompressCrc64Tests =
struct
  val check = Expect.that

  val tests =
    Test.describe "compress/crc64" [
      Test.it "check-123456789" (fn () =>
        (check ("123456789 = 0x995DC9BBDF1939FA", Crc64Xz.computeString "123456789" = 0wx995DC9BBDF1939FA);
         check ("empty = 0", Crc64Xz.compute (Byte.stringToBytes "") = 0wx0000000000000000))),

      Test.it "incremental-slice-and-array-slice" (fn () =>
        let
          val msg = Byte.stringToBytes "The quick brown fox jumps over the lazy dog 0123456789"
          val whole = Crc64Xz.compute msg
          val byByte =
            Crc64Xz.finish
              (Word8Vector.foldl (fn (b, c) => Crc64Xz.updateByte (c, b)) Crc64Xz.init msg)
          val s1 = Word8VectorSlice.slice (msg, 0, SOME 13)
          val s2 = Word8VectorSlice.slice (msg, 13, NONE)
          val bySlice = Crc64Xz.finish (Crc64Xz.updateSlice (Crc64Xz.updateSlice (Crc64Xz.init, s1), s2))
          val arr = Word8Array.tabulate (Word8Vector.length msg, fn i => Word8Vector.sub (msg, i))
          val byArr = Crc64Xz.finish (Crc64Xz.updateArraySlice (Crc64Xz.init, Word8ArraySlice.full arr))
        in
          check ("byByte", byByte = whole);
          check ("bySlice", bySlice = whole);
          check ("byArr", byArr = whole);
          check ("computeSlice", Crc64Xz.computeSlice (Word8VectorSlice.full msg) = whole)
        end)
    ]
end

structure CompressCrc64Main = Main (struct val name = "compress/crc64" val tests = CompressCrc64Tests.tests end)
val () = CompressCrc64Main.main ()
