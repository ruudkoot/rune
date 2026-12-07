(* RFC 1950 ZLIB compression and decompression over Deflate and Adler32.

   Implements: ZLIB *)
structure Zlib : ZLIB =
struct
  type header = {
    windowBits : int,
    flevel : int,
    hasDict : bool
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun inspectHeader v =
    if Word8Vector.length v < 2 then NONE
    else
      let
        val cmf = Word8.toInt (Word8Vector.sub (v, 0))
        val flg = Word8.toInt (Word8Vector.sub (v, 1))
        val cm = cmf mod 16
        val cinfo = cmf div 16
        val fdict = (flg div 32) mod 2
        val flevel = (flg div 64) mod 4
      in
        if cm = 8 andalso cinfo <= 7 andalso (cmf * 256 + flg) mod 31 = 0 then
          SOME {windowBits = cinfo + 8, flevel = flevel, hasDict = (fdict = 1)}
        else
          NONE
      end

  fun compress level data =
    let
      val cmf = 120 (* 0x78: CM = 8, CINFO = 7 (32 KiB window) *)
      val flevel =
        case level of
          Deflate.Store => 0
        | Deflate.Fast => 1
        | Deflate.Default => 2
        | Deflate.Best => 3
      val flgBase = flevel * 64
      val rem = (cmf * 256 + flgBase) mod 31
      val fcheck = if rem = 0 then 0 else 31 - rem
      val flg = flgBase + fcheck

      val body = Deflate.compress level data
      val adler = Adler32.compute data
      val b0 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (adler, 0w24), 0wxFF)))
      val b1 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (adler, 0w16), 0wxFF)))
      val b2 = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (adler, 0w8), 0wxFF)))
      val b3 = Word8.fromInt (Word32.toInt (Word32.andb (adler, 0wxFF)))

      val hdr = Word8Vector.fromList [Word8.fromInt cmf, Word8.fromInt flg]
      val trl = Word8Vector.fromList [b0, b1, b2, b3]
    in
      Word8Vector.concat [hdr, body, trl]
    end

  fun readU32BE (v, off) =
    let
      val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
      val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
      val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2)))
      val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3)))
    in
      Word32.orb (
        Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
        Word32.orb (Word32.<< (b2, 0w8), b3))
    end

  fun decompressWithLimit maxOut v =
    let
      val n = Word8Vector.length v
      val () =
        if n < 2 then fail ("TRUNCATED", "truncated zlib header", 0)
        else ()
      val cmf = Word8.toInt (Word8Vector.sub (v, 0))
      val flg = Word8.toInt (Word8Vector.sub (v, 1))
      val cm = cmf mod 16
      val cinfo = cmf div 16
      val fdict = (flg div 32) mod 2
      val () =
        if cm <> 8 then fail ("ZLIB-HEADER", "unsupported zlib compression method", 0)
        else if cinfo > 7 then fail ("ZLIB-HEADER", "invalid zlib window size", 0)
        else if (cmf * 256 + flg) mod 31 <> 0 then
          fail ("ZLIB-HEADER", "invalid zlib header checksum", 1)
        else if fdict = 1 then
          fail ("ZLIB-FDICT", "preset zlib dictionary is not supported", 1)
        else ()
      val {data, consumed} =
        Deflate.decompressSlice maxOut (Word8VectorSlice.slice (v, 2, NONE))
        handle Deflate.CompressError {code, message, byteOffset} =>
          fail (code, message, byteOffset + 2)
      val trlPos = 2 + consumed
      val () =
        if trlPos + 4 > n then
          fail ("TRUNCATED", "truncated zlib Adler-32 trailer", trlPos)
        else ()
      val expected = readU32BE (v, trlPos)
      val actual = Adler32.compute data
      val () =
        if actual <> expected then
          fail ("ZLIB-CHECKSUM", "zlib Adler-32 checksum mismatch", trlPos)
        else ()
    in
      data
    end

  fun decompress v =
    decompressWithLimit (SOME Deflate.defaultMaxOutput) v
end
