(* libraries: test/unit checksum *)
(* Checksums: IEEE 802.3 CRC-32 (RFC 1952) and Adler-32 (RFC 1950) vectors,
   NMAX chunking boundaries, and incremental slice equivalence. *)
structure CompressChecksumsTests =
struct
  val check = Expect.that
  val eqW32 = Expect.eq (fn w => "0wx" ^ Word32.toString w)

  fun repeatByte (n, b : Word8.word) =
    Word8Vector.tabulate (n, fn _ => b)

  fun naiveAdler32 v =
    let
      val n = Word8Vector.length v
      fun go (i, s1, s2) =
        if i >= n then
          Word32.orb (Word32.<< (Word32.fromInt s2, 0w16), Word32.fromInt s1)
        else
          let
            val s1' = (s1 + Word8.toInt (Word8Vector.sub (v, i))) mod 65521
            val s2' = (s2 + s1') mod 65521
          in
            go (i + 1, s1', s2')
          end
    in
      go (0, 1, 0)
    end

  fun testCrc32Vectors () =
    (eqW32 ("empty", 0wx00000000, fn () => Crc32.computeString "");
     eqW32 ("123456789", 0wxCBF43926, fn () => Crc32.computeString "123456789");
     eqW32 ("a", 0wxE8B7BE43, fn () => Crc32.computeString "a");
     eqW32 ("abc", 0wx352441C2, fn () => Crc32.computeString "abc");
     eqW32 ("fox", 0wx414FA339, fn () =>
       Crc32.computeString "The quick brown fox jumps over the lazy dog");
     eqW32 ("Wikipedia", 0wxADAAC02E, fn () => Crc32.computeString "Wikipedia");
     eqW32 ("all-256-bytes", 0wx29058C73, fn () =>
       Crc32.compute (Word8Vector.tabulate (256, Word8.fromInt)));
     eqW32 ("ff-5552", 0wx726528C1, fn () => Crc32.compute (repeatByte (5552, 0wxFF)));
     eqW32 ("ff-12000", 0wx36738F, fn () => Crc32.compute (repeatByte (12000, 0wxFF))))

  fun testCrc32Incremental () =
    let
      val data = Byte.stringToBytes "123456789"
      val byByte =
        Crc32.finish (Word8Vector.foldl (fn (b, c) => Crc32.updateByte (c, b)) Crc32.init data)
      val byChunks =
        let
          val c1 = Crc32.update (Crc32.init, Byte.stringToBytes "1234")
          val c2 = Crc32.update (c1, Byte.stringToBytes "")
          val c3 = Crc32.update (c2, Byte.stringToBytes "56789")
        in
          Crc32.finish c3
        end
      val padded = Byte.stringToBytes "XX123456789YY"
      val bySlice =
        let
          val s1 = Word8VectorSlice.slice (padded, 2, SOME 5)
          val s2 = Word8VectorSlice.slice (padded, 7, SOME 4)
        in
          Crc32.finish (Crc32.updateSlice (Crc32.updateSlice (Crc32.init, s1), s2))
        end
    in
      eqW32 ("updateByte matches compute", 0wxCBF43926, fn () => byByte);
      eqW32 ("chunked update matches compute", 0wxCBF43926, fn () => byChunks);
      eqW32 ("updateSlice with non-zero base", 0wxCBF43926, fn () => bySlice)
    end

  fun testAdler32Vectors () =
    (eqW32 ("empty", 0wx00000001, fn () => Adler32.computeString "");
     eqW32 ("Wikipedia", 0wx11E60398, fn () => Adler32.computeString "Wikipedia");
     eqW32 ("a", 0wx00620062, fn () => Adler32.computeString "a");
     eqW32 ("abc", 0wx024D0127, fn () => Adler32.computeString "abc");
     eqW32 ("123456789", 0wx091E01DE, fn () => Adler32.computeString "123456789");
     eqW32 ("fox", 0wx5BDC0FDA, fn () =>
       Adler32.computeString "The quick brown fox jumps over the lazy dog");
     eqW32 ("all-256-bytes", 0wxADF67F81, fn () =>
       Adler32.compute (Word8Vector.tabulate (256, Word8.fromInt))))

  fun testAdler32NmaxAndSlices () =
    let
      val v5551 = repeatByte (5551, 0wxFF)
      val v5552 = repeatByte (5552, 0wxFF)
      val v5553 = repeatByte (5553, 0wxFF)
      val v11104 = repeatByte (11104, 0wxFF)
      val v12000 = repeatByte (12000, 0wxFF)
      val padded = Byte.stringToBytes "___Wikipedia___"
      val sliced =
        Adler32.updateSlice (
          Adler32.updateSlice (Adler32.init, Word8VectorSlice.slice (padded, 3, SOME 4)),
          Word8VectorSlice.slice (padded, 7, SOME 5))
    in
      eqW32 ("ff-5551 matches naive", naiveAdler32 v5551, fn () => Adler32.compute v5551);
      eqW32 ("ff-5552 vector", 0wxF18F9B8C, fn () => Adler32.compute v5552);
      eqW32 ("ff-5553 vector", 0wx8E299C8B, fn () => Adler32.compute v5553);
      eqW32 ("ff-11104 matches naive", naiveAdler32 v11104, fn () => Adler32.compute v11104);
      eqW32 ("ff-12000 vector", 0wx09B1B3D3, fn () => Adler32.compute v12000);
      eqW32 ("sliced Wikipedia", 0wx11E60398, fn () => sliced);
      check ("empty slice keeps state",
        Adler32.updateSlice (0wx11E60398, Word8VectorSlice.slice (padded, 3, SOME 0)) = 0wx11E60398)
    end

  val tests =
    Test.describe "compress/checksums"
      [Test.it "crc32-vectors" testCrc32Vectors,
       Test.it "crc32-incremental" testCrc32Incremental,
       Test.it "adler32-vectors" testAdler32Vectors,
       Test.it "adler32-nmax-and-slices" testAdler32NmaxAndSlices]
end

structure CompressChecksumsMain =
  Main (struct val name = "compress/checksums" val tests = CompressChecksumsTests.tests end)
val () = CompressChecksumsMain.main ()
