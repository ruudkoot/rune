(* libraries: test/unit *)
(* Unit tests for lib/compress Crc16 (CRC-16-IBM/ARC & CRC-16-CCITT). *)
structure CompressCrc16Tests =
struct
  val check = Expect.that

  fun testVectors () =
    let
      val v = Byte.stringToBytes "123456789"
      val arr = Word8Array.tabulate (Word8Vector.length v, fn i => Word8Vector.sub (v, i))
      val incIbm = Crc16.ibmUpdate (Crc16.ibmUpdate (Crc16.ibmInit, Byte.stringToBytes "1234"), Byte.stringToBytes "56789")
      val incCcitt = Crc16.ccittUpdateSlice (Crc16.ccittUpdateSlice (Crc16.ccittInit, Word8VectorSlice.slice (v, 0, SOME 4)), Word8VectorSlice.slice (v, 4, NONE))
    in
      check ("IBM empty = 0", Crc16.ibmCompute (Byte.stringToBytes "") = 0w0);
      check ("IBM 123456789 = 0xBB3D", Crc16.ibmCompute v = 0wxBB3D);
      check ("IBM string", Crc16.ibmComputeString "123456789" = 0wxBB3D);
      check ("IBM slice", Crc16.ibmComputeSlice (Word8VectorSlice.full v) = 0wxBB3D);
      check ("IBM array slice", Crc16.ibmUpdateArraySlice (Crc16.ibmInit, Word8ArraySlice.full arr) = 0wxBB3D);
      check ("IBM incremental", incIbm = 0wxBB3D);
      check ("CCITT empty = 0", Crc16.ccittCompute (Byte.stringToBytes "") = 0w0);
      check ("CCITT 123456789 = 0x31C3", Crc16.ccittCompute v = 0wx31C3);
      check ("CCITT array slice", Crc16.ccittUpdateArraySlice (Crc16.ccittInit, Word8ArraySlice.full arr) = 0wx31C3);
      check ("CCITT incremental", incCcitt = 0wx31C3);
      check ("CRC-8/FLAC 123456789 = 0xF4", Crc8.compute v = 0wxF4);
      check ("CRC-16/BUYPASS/FLAC 123456789 = 0xFEE8", Crc16.buypassCompute v = 0wxFEE8);
      check ("CRC-32/Ogg 123456789 = 0x89A1897F", Crc32.oggCompute v = 0wx89A1897F)
    end

  val tests =
    Test.describe "compress/crc16" [
      Test.it "vectors-and-incremental" testVectors
    ]
end

structure CompressCrc16Main =
  Main (struct val name = "compress/crc16" val tests = CompressCrc16Tests.tests end)
val () = CompressCrc16Main.main ()
