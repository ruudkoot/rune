(* libraries: test/unit test/property *)
(* QuickCheck property tests for lib/checksum:
   streaming/chunking/slice/array-slice parity across all CHECKSUM and
   SEEDED_HASH structures, and Crc32.combine associativity.
   100% 6-host SML '97 portable. *)
structure ChecksumProps =
struct
  val byteGen : Word8.word Gen.gen =
    Gen.map Word8.fromInt (Gen.intRange (0, 255))

  val bytesGen : Word8Vector.vector Gen.gen =
    Gen.map Word8Vector.fromList (Gen.listOf (Gen.intRange (0, 128)) byteGen)

  val chunkedGen : (Word8Vector.vector list) Gen.gen =
    Gen.listOf (Gen.intRange (0, 8)) (Gen.map Word8Vector.fromList (Gen.listOf (Gen.intRange (0, 48)) byteGen))

  val w32Gen : Word32.word Gen.gen =
    Gen.map (fn (hi, lo) =>
      Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo))
      (Gen.pair (Gen.intRange (0, 65535), Gen.intRange (0, 65535)))

  val w64Gen : Word64.word Gen.gen =
    Gen.map (fn (hi, lo) =>
      let
        val h = Word64.fromLarge (Word32.toLarge hi)
        val l = Word64.fromLarge (Word32.toLarge lo)
      in
        Word64.orb (Word64.<< (h, 0w32), l)
      end)
      (Gen.pair (w32Gen, w32Gen))

  fun showLen (v : Word8Vector.vector) : string =
    "len=" ^ Int.toString (Word8Vector.length v)

  fun padVec (v : Word8Vector.vector) : Word8VectorSlice.slice =
    let
      val n = Word8Vector.length v
      val full = Word8Vector.tabulate (n + 6, fn i =>
        if i < 3 orelse i >= n + 3 then 0wx5A else Word8Vector.sub (v, i - 3))
    in
      Word8VectorSlice.slice (full, 3, SOME n)
    end

  fun padArr (v : Word8Vector.vector) : Word8ArraySlice.slice =
    let
      val n = Word8Vector.length v
      val arr = Word8Array.tabulate (n + 6, fn i =>
        if i < 3 orelse i >= n + 3 then 0wxA5 else Word8Vector.sub (v, i - 3))
    in
      Word8ArraySlice.slice (arr, 3, SOME n)
    end

  fun propChecksumChunkParity () =
    Prop.forAllGen (chunkedGen, fn cs => "chunks=" ^ Int.toString (List.length cs))
      (fn chunks =>
        let
          val flat = Word8Vector.concat chunks
          val sl = padVec flat
          val asl = padArr flat
          val str = Byte.bytesToString flat

          fun checkMod (init, updateByte, updateSlice, update, updateArraySlice, finish, compute, computeSlice, computeString) =
            let
              val oneShot = compute flat
              val byStr = computeString str
              val bySlice = computeSlice sl
              val byChunks = finish (List.foldl (fn (c, st) => update (st, c)) init chunks)
              val bySlices = finish (List.foldl (fn (c, st) => updateSlice (st, padVec c)) init chunks)
              val byArr = finish (updateArraySlice (init, asl))
              val byBytes =
                let
                  val n = Word8Vector.length flat
                  fun loop (i, st) =
                    if i >= n then finish st
                    else loop (i + 1, updateByte (st, Word8Vector.sub (flat, i)))
                in loop (0, init) end
            in
              oneShot = byStr
              andalso oneShot = bySlice
              andalso oneShot = byChunks
              andalso oneShot = bySlices
              andalso oneShot = byArr
              andalso oneShot = byBytes
            end

          val ok8 = checkMod (Crc8.init, Crc8.updateByte, Crc8.updateSlice, Crc8.update, Crc8.updateArraySlice, Crc8.finish, Crc8.compute, Crc8.computeSlice, Crc8.computeString)
          val ok16i = checkMod (Crc16Ibm.init, Crc16Ibm.updateByte, Crc16Ibm.updateSlice, Crc16Ibm.update, Crc16Ibm.updateArraySlice, Crc16Ibm.finish, Crc16Ibm.compute, Crc16Ibm.computeSlice, Crc16Ibm.computeString)
          val ok16c = checkMod (Crc16Ccitt.init, Crc16Ccitt.updateByte, Crc16Ccitt.updateSlice, Crc16Ccitt.update, Crc16Ccitt.updateArraySlice, Crc16Ccitt.finish, Crc16Ccitt.compute, Crc16Ccitt.computeSlice, Crc16Ccitt.computeString)
          val ok16b = checkMod (Crc16Buypass.init, Crc16Buypass.updateByte, Crc16Buypass.updateSlice, Crc16Buypass.update, Crc16Buypass.updateArraySlice, Crc16Buypass.finish, Crc16Buypass.compute, Crc16Buypass.computeSlice, Crc16Buypass.computeString)
          val ok32 = checkMod (Crc32.init, Crc32.updateByte, Crc32.updateSlice, Crc32.update, Crc32.updateArraySlice, Crc32.finish, Crc32.compute, Crc32.computeSlice, Crc32.computeString)
          val ok32o = checkMod (Crc32Ogg.init, Crc32Ogg.updateByte, Crc32Ogg.updateSlice, Crc32Ogg.update, Crc32Ogg.updateArraySlice, Crc32Ogg.finish, Crc32Ogg.compute, Crc32Ogg.computeSlice, Crc32Ogg.computeString)
          val ok32b = checkMod (Crc32Bzip2.init, Crc32Bzip2.updateByte, Crc32Bzip2.updateSlice, Crc32Bzip2.update, Crc32Bzip2.updateArraySlice, Crc32Bzip2.finish, Crc32Bzip2.compute, Crc32Bzip2.computeSlice, Crc32Bzip2.computeString)
          val ok64 = checkMod (Crc64Xz.init, Crc64Xz.updateByte, Crc64Xz.updateSlice, Crc64Xz.update, Crc64Xz.updateArraySlice, Crc64Xz.finish, Crc64Xz.compute, Crc64Xz.computeSlice, Crc64Xz.computeString)
          val okAdl = checkMod (Adler32.init, Adler32.updateByte, Adler32.updateSlice, Adler32.update, Adler32.updateArraySlice, Adler32.finish, Adler32.compute, Adler32.computeSlice, Adler32.computeString)
          val okFnv32 = checkMod (Fnv1a32.init, Fnv1a32.updateByte, Fnv1a32.updateSlice, Fnv1a32.update, Fnv1a32.updateArraySlice, Fnv1a32.finish, Fnv1a32.compute, Fnv1a32.computeSlice, Fnv1a32.computeString)
          val okFnv64 = checkMod (Fnv1a64.init, Fnv1a64.updateByte, Fnv1a64.updateSlice, Fnv1a64.update, Fnv1a64.updateArraySlice, Fnv1a64.finish, Fnv1a64.compute, Fnv1a64.computeSlice, Fnv1a64.computeString)
        in
          Prop.holds (ok8 andalso ok16i andalso ok16c andalso ok16b
                      andalso ok32 andalso ok32o andalso ok32b andalso ok64 andalso okAdl
                      andalso okFnv32 andalso okFnv64)
        end)

  fun propCrc32CombineAssoc () =
    Prop.forAllGen (Gen.triple (bytesGen, bytesGen, bytesGen),
                    fn (a, b, c) => showLen a ^ "+" ^ showLen b ^ "+" ^ showLen c)
      (fn (a, b, c) =>
        let
          val ca = Crc32.compute a
          val cb = Crc32.compute b
          val cc = Crc32.compute c
          val lb = IntInf.fromInt (Word8Vector.length b)
          val lc = IntInf.fromInt (Word8Vector.length c)
          val left = Crc32.combine (Crc32.combine (ca, cb, lb), cc, lc)
          val right = Crc32.combine (ca, Crc32.combine (cb, cc, lc), IntInf.+ (lb, lc))
          val direct = Crc32.compute (Word8Vector.concat [a, b, c])
          val period = IntInf.fromLarge (Word32.toLargeInt 0wxFFFFFFFF)
          val periodic = Crc32.combine (ca, cb, IntInf.+ (lb, period))
        in
          Prop.holds (left = direct andalso right = direct andalso periodic = Crc32.combine (ca, cb, lb))
        end)

  fun propSeededHashChunkAndSnapshot () =
    Prop.forAllGen (Gen.triple (chunkedGen, w32Gen, w64Gen),
                    fn (cs, s32, _) => "chunks=" ^ Int.toString (List.length cs) ^ " seed=" ^ Word32.toString s32)
      (fn (chunks, s32, s64) =>
        let
          val flat = Word8Vector.concat chunks
          val sl = padVec flat
          val asl = padArr flat
          val str = Byte.bytesToString flat

          fun feedMixed (initFn, updByte, updSlice, updArr, seed) =
            let
              fun step (idx, c, st) =
                case idx mod 3 of
                  0 => Word8Vector.foldl (fn (b, s) => updByte (s, b)) st c
                | 1 => updSlice (st, padVec c)
                | _ =>
                    let
                      val a = padArr c
                      val st' = updArr (st, a)
                      val (backing, off, ln) = Word8ArraySlice.base a
                      val () = if ln > 0 then Word8Array.update (backing, off, 0wxFF) else ()
                    in
                      st'
                    end
              fun loop (_, [], st) = st
                | loop (i, c :: cs, st) = loop (i + 1, cs, step (i, c, st))
            in
              loop (0, chunks, initFn seed)
            end

          val st32 = List.foldl (fn (c, s) => Xxh32.update (s, c)) (Xxh32.init s32) chunks
          val st32Mix = feedMixed (Xxh32.init, Xxh32.updateByte, Xxh32.updateSlice, Xxh32.updateArraySlice, s32)
          val snap32a = Xxh32.finish st32
          val st32More = Xxh32.update (st32, Byte.stringToBytes "extra")
          val snap32b = Xxh32.finish st32
          val st32Arr = Xxh32.updateArraySlice (Xxh32.init s32, asl)
          val st32Byte = Word8Vector.foldl (fn (b, s) => Xxh32.updateByte (s, b)) (Xxh32.init s32) flat
          val h32 = Xxh32.hash (s32, flat)

          val st64 = List.foldl (fn (c, s) => Xxh64.update (s, c)) (Xxh64.init s64) chunks
          val st64Mix = feedMixed (Xxh64.init, Xxh64.updateByte, Xxh64.updateSlice, Xxh64.updateArraySlice, s64)
          val snap64a = Xxh64.finish st64
          val st64More = Xxh64.update (st64, Byte.stringToBytes "extra")
          val snap64b = Xxh64.finish st64
          val st64Arr = Xxh64.updateArraySlice (Xxh64.init s64, asl)
          val st64Byte = Word8Vector.foldl (fn (b, s) => Xxh64.updateByte (s, b)) (Xxh64.init s64) flat
          val h64 = Xxh64.hash (s64, flat)

          val stM = List.foldl (fn (c, s) => Murmur2.update (s, c)) (Murmur2.init s32) chunks
          val stMMix = feedMixed (Murmur2.init, Murmur2.updateByte, Murmur2.updateSlice, Murmur2.updateArraySlice, s32)
          val snapMa = Murmur2.finish stM
          val stMMore = Murmur2.update (stM, Byte.stringToBytes "extra")
          val snapMb = Murmur2.finish stM
          val stMArr = Murmur2.updateArraySlice (Murmur2.init s32, asl)
          val stMByte = Word8Vector.foldl (fn (b, s) => Murmur2.updateByte (s, b)) (Murmur2.init s32) flat
          val hM = Murmur2.hash (s32, flat)
        in
          Prop.holds (
            snap32a = h32 andalso snap32b = h32
            andalso Xxh32.finish st32Mix = h32
            andalso Xxh32.hashSlice (s32, sl) = h32
            andalso Xxh32.hashString (s32, str) = h32
            andalso Xxh32.finish st32Arr = h32
            andalso Xxh32.finish st32Byte = h32
            andalso Xxh32.finish st32More = Xxh32.hash (s32, Word8Vector.concat [flat, Byte.stringToBytes "extra"])
            andalso snap64a = h64 andalso snap64b = h64
            andalso Xxh64.finish st64Mix = h64
            andalso Xxh64.hashSlice (s64, sl) = h64
            andalso Xxh64.hashString (s64, str) = h64
            andalso Xxh64.finish st64Arr = h64
            andalso Xxh64.finish st64Byte = h64
            andalso Xxh64.finish st64More = Xxh64.hash (s64, Word8Vector.concat [flat, Byte.stringToBytes "extra"])
            andalso snapMa = hM andalso snapMb = hM
            andalso Murmur2.finish stMMix = hM
            andalso Murmur2.hashSlice (s32, sl) = hM
            andalso Murmur2.hashString (s32, str) = hM
            andalso Murmur2.finish stMArr = hM
            andalso Murmur2.finish stMByte = hM
            andalso Murmur2.finish stMMore = Murmur2.hash (s32, Word8Vector.concat [flat, Byte.stringToBytes "extra"])
          )
        end)

  val tests =
    Test.describe "checksum/props"
      [Test.property "checksum-chunk-and-slice-parity" propChecksumChunkParity,
       Test.property "crc32-combine-associative" propCrc32CombineAssoc,
       Test.property "seeded-hash-chunk-and-snapshot-immutability" propSeededHashChunkAndSnapshot]
end

structure ChecksumPropsMain = Main (struct val name = "checksum/props" val tests = ChecksumProps.tests end)
val () = ChecksumPropsMain.main ()
