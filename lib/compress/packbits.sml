(* TIFF 6.0 PackBits and PDF RunLengthDecode run-length codec.

   Implements: PACK_BITS *)
structure PackBits :> PACK_BITS =
struct
  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun compressCore (appendEod, data) =
    let
      val n = Word8Vector.length data
      val initCap = Int.max (16, n + (n div 128) + 2)
      val out = ByteBuf.new initCap

      fun runLengthAt i =
        let
          val b = Word8Vector.sub (data, i)
          val lim = Int.min (n, i + 128)
          fun go j =
            if j < lim andalso Word8Vector.sub (data, j) = b then go (j + 1)
            else j - i
        in
          go (i + 1)
        end

      fun hasRun3 i =
        i + 2 < n andalso
        let val b = Word8Vector.sub (data, i)
        in Word8Vector.sub (data, i + 1) = b andalso Word8Vector.sub (data, i + 2) = b end

      fun hasRun2 i =
        i + 1 < n andalso Word8Vector.sub (data, i) = Word8Vector.sub (data, i + 1)

      fun encode i =
        if i >= n then ()
        else
          let
            val r = runLengthAt i
          in
            if r >= 3 orelse (r = 2 andalso (i + 2 = n orelse hasRun2 (i + 2))) then
              (ByteBuf.pushIntByte (out, 257 - r);
               ByteBuf.pushByte (out, Word8Vector.sub (data, i));
               encode (i + r))
            else
              let
                val lim = Int.min (n, i + 128)
                fun scanLit j =
                  if j >= lim then j
                  else if j > i andalso hasRun3 j then j
                  else scanLit (j + 1)
                val stop = scanLit (i + 1)
                val litLen = stop - i
              in
                ByteBuf.pushIntByte (out, litLen - 1);
                ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, i, SOME litLen));
                encode stop
              end
          end

      val () = encode 0
      val () = if appendEod then ByteBuf.pushByte (out, 0wx80) else ()
    in
      ByteBuf.toVector out
    end

  fun compress data = compressCore (false, data)

  fun compressPdfRunLength data = compressCore (true, data)

  fun decompressWith {eodOn128, maxOutput} data =
    let
      val () =
        case maxOutput of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()

      val n = Word8Vector.length data
      val initCap =
        let
          val guess = Int.max (16, Int.min (65536, n * 2))
        in
          case maxOutput of
            SOME m => Int.min (guess, m)
          | NONE => guess
        end
      val out =
        case maxOutput of
          SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
        | NONE => ByteBuf.new initCap

      fun decode i =
        if i >= n then ()
        else
          let
            val b = Word8.toInt (Word8Vector.sub (data, i))
          in
            if b <= 127 then
              let
                val litLen = b + 1
              in
                if i + 1 + litLen > n then
                  fail ("TRUNCATED", "truncated PackBits literal run", i)
                else
                  (ByteBuf.pushSlice (out, Word8VectorSlice.slice (data, i + 1, SOME litLen))
                   handle ByteBuf.CapacityExceeded =>
                     fail ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit", i);
                   decode (i + 1 + litLen))
              end
            else if b = 128 then
              if eodOn128 then ()
              else decode (i + 1)
            else
              let
                val runLen = 257 - b
              in
                if i + 1 >= n then
                  fail ("TRUNCATED", "truncated PackBits repeat run", i)
                else
                  let
                    val v = Word8Vector.sub (data, i + 1)
                  in
                    (ByteBuf.reserve (out, runLen);
                     ByteBuf.pushByte (out, v);
                     if runLen > 1 then ByteBuf.copySelf (out, 1, runLen - 1) else ())
                    handle ByteBuf.CapacityExceeded =>
                      fail ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit", i);
                    decode (i + 2)
                  end
              end
          end

      val () = decode 0
    in
      ByteBuf.toVector out
    end

  fun decompress data =
    decompressWith {eodOn128 = false, maxOutput = SOME Deflate.defaultMaxOutput} data

  fun decompressPdfRunLength data =
    decompressWith {eodOn128 = true, maxOutput = SOME Deflate.defaultMaxOutput} data
end
