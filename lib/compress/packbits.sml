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
      val outBuf = ref (Word8Array.array (initCap, 0w0))
      val outLen = ref 0

      fun reserve need =
        let
          val cur = !outLen
          val cap = Word8Array.length (!outBuf)
        in
          if cur + need > cap then
            let
              val newCap = Int.max (cur + need, Int.max (64, cap * 2))
              val newArr = Word8Array.array (newCap, 0w0)
            in
              Word8Array.copy {src = !outBuf, dst = newArr, di = 0};
              outBuf := newArr
            end
          else ()
        end

      fun emitByte b =
        (reserve 1;
         Word8Array.update (!outBuf, !outLen, b);
         outLen := !outLen + 1)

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
              (reserve 2;
               Word8Array.update (!outBuf, !outLen, Word8.fromInt (257 - r));
               Word8Array.update (!outBuf, !outLen + 1, Word8Vector.sub (data, i));
               outLen := !outLen + 2;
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
                reserve (1 + litLen);
                Word8Array.update (!outBuf, !outLen, Word8.fromInt (litLen - 1));
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.slice (data, i, SOME litLen),
                  dst = !outBuf,
                  di = !outLen + 1
                };
                outLen := !outLen + 1 + litLen;
                encode stop
              end
          end

      val () = encode 0
      val () = if appendEod then emitByte 0wx80 else ()
    in
      Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen)))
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
      val outBuf = ref (Word8Array.array (initCap, 0w0))
      val outLen = ref 0

      fun reserve (need, off) =
        let
          val cur = !outLen
          val () =
            case maxOutput of
              SOME m =>
                if need > m - cur then
                  fail ("OUTPUT-LIMIT", "PackBits output exceeds maxOutput limit", off)
                else ()
            | NONE => ()
          val cap = Word8Array.length (!outBuf)
        in
          if cur + need > cap then
            let
              val grown = Int.max (cur + need, Int.max (64, cap * 2))
              val newCap =
                case maxOutput of
                  SOME m => Int.min (grown, m)
                | NONE => grown
              val newArr = Word8Array.array (newCap, 0w0)
            in
              Word8Array.copy {src = !outBuf, dst = newArr, di = 0};
              outBuf := newArr
            end
          else ()
        end

      fun fillRun (dst, di, count, b) =
        let
          fun go k =
            if k >= count then ()
            else (Word8Array.update (dst, di + k, b); go (k + 1))
        in
          go 0
        end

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
                  (reserve (litLen, i);
                   Word8ArraySlice.copyVec {
                     src = Word8VectorSlice.slice (data, i + 1, SOME litLen),
                     dst = !outBuf,
                     di = !outLen
                   };
                   outLen := !outLen + litLen;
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
                    reserve (runLen, i);
                    fillRun (!outBuf, !outLen, runLen, v);
                    outLen := !outLen + runLen;
                    decode (i + 2)
                  end
              end
          end

      val () = decode 0
    in
      Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen)))
    end

  fun decompress data =
    decompressWith {eodOn128 = false, maxOutput = SOME Deflate.defaultMaxOutput} data

  fun decompressPdfRunLength data =
    decompressWith {eodOn128 = true, maxOutput = SOME Deflate.defaultMaxOutput} data
end
