(* MSB-first 9..12-bit variable-width LZW codec (TIFF 6.0 Tag 5 and PDF LZWDecode).

   Implements: LZW *)
structure Lzw :> LZW =
struct
  type options = {earlyChange : bool, maxOutput : int option}

  val defaultOptions : options = {
    earlyChange = true,
    maxOutput = SOME Deflate.defaultMaxOutput
  }

  val clearCode = 256
  val eoiCode = 257
  val firstCode = 258
  val maxTable = 4096

  val htSize = 8192

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun compress {earlyChange} data =
    let
      val delta = if earlyChange then 1 else 0
      val n = Word8Vector.length data
      val initCap = Int.max (16, n + 16)
      val out = ByteBuf.new initCap

      fun emitByte b = ByteBuf.pushByte (out, b)

      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun flushFullBytes () =
        if !bitCount >= 8 then
          let
            val shift = !bitCount - 8
            val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (!bitBuf, Word.fromInt shift), 0wxFF)))
          in
            emitByte b;
            bitCount := shift;
            if shift = 0 then bitBuf := 0w0
            else
              let val mask = Word32.- (Word32.<< (0w1, Word.fromInt shift), 0w1)
              in bitBuf := Word32.andb (!bitBuf, mask) end;
            flushFullBytes ()
          end
        else ()

      fun writeCode (code, w) =
        (bitBuf := Word32.orb (Word32.<< (!bitBuf, Word.fromInt w), Word32.fromInt code);
         bitCount := !bitCount + w;
         flushFullBytes ())

      fun finishBits () =
        if !bitCount > 0 then
          let
            val shift = 8 - !bitCount
            val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.<< (!bitBuf, Word.fromInt shift), 0wxFF)))
          in
            emitByte b;
            bitBuf := 0w0;
            bitCount := 0
          end
        else ()

      val htGen = Array.array (htSize, 0)
      val htKey = Array.array (htSize, 0)
      val htVal = Array.array (htSize, 0)
      val gen = ref 1

      fun resetTable () =
        if !gen >= 1000000000 then
          (Array.modify (fn _ => 0) htGen;
           gen := 1)
        else
          gen := !gen + 1

      fun hashKey (p, c) = (p * 131 + c * 977) mod htSize

      fun lookupOrSlot (p, c) =
        let
          val key = p * 256 + c
          val g = !gen
          fun probe idx =
            if Array.sub (htGen, idx) <> g then (NONE, idx)
            else if Array.sub (htKey, idx) = key then (SOME (Array.sub (htVal, idx)), idx)
            else
              let val next = idx + 1
              in probe (if next >= htSize then 0 else next) end
        in
          probe (hashKey (p, c))
        end

      val nextCode = ref firstCode
      val width = ref 9

      fun maybeBumpWidth nc =
        if !width = 9 andalso nc = 513 - delta then width := 10
        else if !width = 10 andalso nc = 1025 - delta then width := 11
        else if !width = 11 andalso nc = 2049 - delta then width := 12
        else ()

      val () = writeCode (clearCode, 9)
    in
      if n = 0 then
        (writeCode (eoiCode, 9);
         finishBits ();
         ByteBuf.toVector out)
      else
        let
          val prefix = ref (Word8.toInt (Word8Vector.sub (data, 0)))

          fun loop i =
            if i >= n then ()
            else
              let
                val c = Word8.toInt (Word8Vector.sub (data, i))
                val p = !prefix
              in
                case lookupOrSlot (p, c) of
                  (SOME code, _) =>
                    (prefix := code;
                     loop (i + 1))
                | (NONE, slot) =>
                    let
                      val () = writeCode (p, !width)
                      val nc = !nextCode
                    in
                      if nc = maxTable - delta then
                        (writeCode (clearCode, !width);
                         resetTable ();
                         nextCode := firstCode;
                         width := 9;
                         prefix := c;
                         loop (i + 1))
                      else
                        (Array.update (htGen, slot, !gen);
                         Array.update (htKey, slot, p * 256 + c);
                         Array.update (htVal, slot, nc);
                         nextCode := nc + 1;
                         maybeBumpWidth (nc + 1);
                         prefix := c;
                         loop (i + 1))
                    end
              end

          val () = loop 1
          val () = writeCode (!prefix, !width)
          (* Account for the decoder entry created upon receiving final prefix
             before reading EOI. *)
          val () = maybeBumpWidth (!nextCode + 1)
          val () = writeCode (eoiCode, !width)
          val () = finishBits ()
        in
          ByteBuf.toVector out
        end
    end

  fun decompress {earlyChange, maxOutput} data =
    let
      val () =
        case maxOutput of
          SOME m =>
            if m < 0 then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()

      val delta = if earlyChange then 1 else 0
      val inLen = Word8Vector.length data
      val pos = ref 0
      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun byteOffset () =
        let val off = !pos - (!bitCount div 8)
        in if off < 0 then 0 else off end

      fun fillBits w =
        if !bitCount >= w orelse !pos >= inLen then ()
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (data, !pos)))
          in
            bitBuf := Word32.orb (Word32.<< (!bitBuf, 0w8), b);
            bitCount := !bitCount + 8;
            pos := !pos + 1;
            fillBits w
          end

      fun readCodeOpt w =
        let
          val () = fillBits w
        in
          if !bitCount < w then NONE
          else
            let
              val shift = !bitCount - w
              val mask = Word32.- (Word32.<< (0w1, Word.fromInt w), 0w1)
              val code = Word32.toInt (Word32.andb (Word32.>> (!bitBuf, Word.fromInt shift), mask))
            in
              bitCount := shift;
              if shift = 0 then bitBuf := 0w0
              else
                let val remMask = Word32.- (Word32.<< (0w1, Word.fromInt shift), 0w1)
                in bitBuf := Word32.andb (!bitBuf, remMask) end;
              SOME code
            end
        end

      val initCap =
        let
          val guess = Int.max (16, Int.min (65536, inLen * 2))
        in
          case maxOutput of
            SOME m => Int.min (guess, m)
          | NONE => guess
        end
      val out =
        case maxOutput of
          SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
        | NONE => ByteBuf.new initCap

      fun allocSpan need =
        let
          val base = ByteBuf.length out
        in
          ByteBuf.pushZeros (out, need)
          handle ByteBuf.CapacityExceeded =>
            fail ("OUTPUT-LIMIT", "LZW output exceeds maxOutput limit", byteOffset ());
          base
        end

      val prefixArr = Array.array (maxTable, ~1)
      val suffixArr = Word8Array.array (maxTable, 0w0)
      val firstArr = Word8Array.array (maxTable, 0w0)
      val lenArr = Array.array (maxTable, 1)

      fun initBase i =
        if i >= 256 then ()
        else
          let val w = Word8.fromInt i
          in
            Array.update (prefixArr, i, ~1);
            Word8Array.update (suffixArr, i, w);
            Word8Array.update (firstArr, i, w);
            Array.update (lenArr, i, 1);
            initBase (i + 1)
          end
      val () = initBase 0

      fun writeChain (base, k, cur) =
        if k < 0 then ()
        else
          (ByteBuf.update (out, base + k, Word8Array.sub (suffixArr, cur));
           writeChain (base, k - 1, Array.sub (prefixArr, cur)))

      val nextCode = ref firstCode
      val width = ref 9
      val prev = ref ~1

      fun maybeBumpWidth nc =
        if !width = 9 andalso nc = 512 - delta then width := 10
        else if !width = 10 andalso nc = 1024 - delta then width := 11
        else if !width = 11 andalso nc = 2048 - delta then width := 12
        else ()

      fun addEntry (p, fb) =
        let
          val nc = !nextCode
        in
          if nc < maxTable then
            (Array.update (prefixArr, nc, p);
             Word8Array.update (suffixArr, nc, fb);
             Word8Array.update (firstArr, nc, Word8Array.sub (firstArr, p));
             Array.update (lenArr, nc, Array.sub (lenArr, p) + 1);
             nextCode := nc + 1;
             maybeBumpWidth (nc + 1))
          else ()
        end

      fun decodeLoop () =
        case readCodeOpt (!width) of
          NONE => ()
        | SOME code =>
            if code = eoiCode then ()
            else if code = clearCode then
              (nextCode := firstCode;
               width := 9;
               prev := ~1;
               decodeLoop ())
            else
              let
                val nc = !nextCode
                val p = !prev
              in
                if code < nc then
                  let
                    val segLen = Array.sub (lenArr, code)
                    val base = allocSpan segLen
                    val () = writeChain (base, segLen - 1, code)
                    val fb = Word8Array.sub (firstArr, code)
                  in
                    if p >= 0 then addEntry (p, fb) else ();
                    prev := code;
                    decodeLoop ()
                  end
                else if code = nc andalso p >= 0 andalso nc < maxTable then
                  let
                    val pLen = Array.sub (lenArr, p)
                    val segLen = pLen + 1
                    val base = allocSpan segLen
                    val fb = Word8Array.sub (firstArr, p)
                    val () = ByteBuf.update (out, base + pLen, fb)
                    val () = writeChain (base, pLen - 1, p)
                  in
                    addEntry (p, fb);
                    prev := code;
                    decodeLoop ()
                  end
                else
                  fail ("LZW-CODE", "invalid LZW code " ^ Int.toString code, byteOffset ())
              end

      val () = decodeLoop ()
    in
      ByteBuf.toVector out
    end

  (* ---- Unix `compress` `.Z` (`1F 9D` LSB-First 9..16-Bit LZW) ---- *)

  fun isUnixCompress (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 2 andalso
    Word8Vector.sub (v, 0) = 0wx1F andalso
    Word8Vector.sub (v, 1) = 0wx9D

  fun pow2 (n : int) : int =
    Word.toInt (Word.<< (0w1, Word.fromInt n))

  fun compressUnix {maxBits : int} (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () =
        if maxBits < 9 orelse maxBits > 16 then
          fail ("LZW-PARAM", "unix compress maxBits must be in 9..16", 0)
        else ()
      val n = Word8Vector.length data
      val out = ByteBuf.new (Int.max (16, n + 16))
      val () = ByteBuf.pushByte (out, 0wx1F)
      val () = ByteBuf.pushByte (out, 0wx9D)
      val () = ByteBuf.pushByte (out, Word8.fromInt (128 + maxBits))
    in
      if n = 0 then ByteBuf.toVector out
      else
        let
          val maxMaxCode = pow2 maxBits
          (* Keep free_ent <= 511 when maxBits = 9 for gzip/unlzw.c compatibility. *)
          val clearThreshold = if maxBits = 9 then 511 else maxMaxCode
          val unixClear = 256
          val unixFirst = 257
          val width = ref 9
          val maxCode = ref (pow2 9 - 1)
          val nextCode = ref unixFirst

          val groupBuf = Word8Array.array (16, 0w0)
          val groupBitPos = ref 0

          fun zeroGroup k =
            let
              fun z i = if i >= k then () else (Word8Array.update (groupBuf, i, 0w0); z (i + 1))
            in z 0 end

          fun flushBytes count =
            let
              fun emit i =
                if i >= count then ()
                else (ByteBuf.pushByte (out, Word8Array.sub (groupBuf, i)); emit (i + 1))
            in
              emit 0;
              zeroGroup count;
              groupBitPos := 0
            end

          fun putCodeBits (code : int, w : int) : unit =
            let
              val bp = !groupBitPos
              val byteIdx = bp div 8
              val bitOff = bp mod 8
              val cw = Word32.<< (Word32.fromInt code, Word.fromInt bitOff)
              val b0 = Word8.orb (Word8Array.sub (groupBuf, byteIdx),
                                  Word8.fromInt (Word32.toInt (Word32.andb (cw, 0wxFF))))
              val () = Word8Array.update (groupBuf, byteIdx, b0)
              val b1 = Word8.orb (Word8Array.sub (groupBuf, byteIdx + 1),
                                  Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (cw, 0w8), 0wxFF))))
              val () = Word8Array.update (groupBuf, byteIdx + 1, b1)
              val () =
                if bitOff + w > 16 then
                  let
                    val b2 = Word8.orb (Word8Array.sub (groupBuf, byteIdx + 2),
                                        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (cw, 0w16), 0wxFF))))
                  in Word8Array.update (groupBuf, byteIdx + 2, b2) end
                else ()
              val bp' = bp + w
            in
              groupBitPos := bp';
              if bp' = w * 8 then flushBytes w else ()
            end

          fun emitCode (code : int) : unit =
            let
              val w = !width
            in
              putCodeBits (code, w);
              if !nextCode > !maxCode andalso w < maxBits then
                (if !groupBitPos > 0 then flushBytes w else ();
                 width := w + 1;
                 maxCode := (if w + 1 = maxBits then maxMaxCode else pow2 (w + 1) - 1))
              else ()
            end

          val uHtSize = 131072
          val uHtMask = uHtSize - 1
          val uGen = Array.array (uHtSize, 0)
          val uKey = Array.array (uHtSize, 0)
          val uVal = Array.array (uHtSize, 0)
          val curGen = ref 1

          fun resetTable () =
            if !curGen >= 1000000000 then
              (Array.modify (fn _ => 0) uGen; curGen := 1)
            else
              curGen := !curGen + 1

          fun probe (key : int) : int option * int =
            let
              val g = !curGen
              val h = Word32.* (Word32.fromInt key, 0wx9E3779B1)
              val start = Word32.toInt (Word32.andb (Word32.>> (h, 0w15), Word32.fromInt uHtMask))
              fun go idx =
                if Array.sub (uGen, idx) <> g then (NONE, idx)
                else if Array.sub (uKey, idx) = key then (SOME (Array.sub (uVal, idx)), idx)
                else go (Word.toInt (Word.andb (Word.fromInt (idx + 1), Word.fromInt uHtMask)))
            in
              go start
            end

          val prefix = ref (Word8.toInt (Word8Vector.sub (data, 0)))

          fun loop i =
            if i >= n then ()
            else
              let
                val c = Word8.toInt (Word8Vector.sub (data, i))
                val p = !prefix
                val key = p * 256 + c
              in
                case probe key of
                  (SOME code, _) =>
                    (prefix := code; loop (i + 1))
                | (NONE, slot) =>
                    let
                      val () = emitCode p
                      val nc = !nextCode
                    in
                      if nc < clearThreshold then
                        (Array.update (uGen, slot, !curGen);
                         Array.update (uKey, slot, key);
                         Array.update (uVal, slot, nc);
                         nextCode := nc + 1;
                         prefix := c;
                         loop (i + 1))
                      else
                        (* Emit CLEAR code, flush current width-byte group, reset to 9 bits. *)
                        let val w = !width
                        in
                          putCodeBits (unixClear, w);
                          if !groupBitPos > 0 then flushBytes w else ();
                          resetTable ();
                          width := 9;
                          maxCode := pow2 9 - 1;
                          nextCode := unixFirst;
                          prefix := c;
                          loop (i + 1)
                        end
                    end
              end

          val () = loop 1
          val () = emitCode (!prefix)
          val remBits = !groupBitPos
          val () = if remBits > 0 then flushBytes ((remBits + 7) div 8) else ()
        in
          ByteBuf.toVector out
        end
    end

  fun decompressUnix {maxOutput : IntInf.int option} (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
      val inLen = Word8Vector.length data
      val () =
        if inLen < 3 then fail ("LZW-HEADER", "truncated unix compress header", 0)
        else if Word8Vector.sub (data, 0) <> 0wx1F orelse Word8Vector.sub (data, 1) <> 0wx9D then
          fail ("LZW-HEADER", "invalid unix compress magic", 0)
        else ()
      val flags = Word8.toInt (Word8Vector.sub (data, 2))
      val () =
        if (flags div 32) mod 4 <> 0 then
          fail ("LZW-HEADER", "reserved unix compress header bits set", 2)
        else ()
      val blockMode = flags >= 128
      val maxBits = flags mod 32
      val () =
        if maxBits < 9 orelse maxBits > 16 then
          fail ("LZW-HEADER", "invalid unix compress maxBits", 2)
        else ()
    in
      if inLen = 3 then Word8Vector.fromList []
      else
        let
          val maxMaxCode = pow2 maxBits
          val unixClear = 256
          val unixFirst = if blockMode then 257 else 256

          val initCap =
            let val guess = Int.max (16, Int.min (65536, inLen * 2))
            in
              case maxOutput of
                SOME m => if IntInf.< (m, IntInf.fromInt guess) then IntInf.toInt m else guess
              | NONE => guess
            end
          val out = ByteBuf.new initCap
          val totalOut = ref (IntInf.fromInt 0)

          fun allocSpan (need : int, off : int) : int =
            let
              val nextOut = IntInf.+ (!totalOut, IntInf.fromInt need)
              val () =
                case maxOutput of
                  SOME m =>
                    if IntInf.> (nextOut, m) then
                      fail ("OUTPUT-LIMIT", "unix compress output exceeds maxOutput limit", off)
                    else ()
                | NONE => ()
              val base = ByteBuf.length out
            in
              ByteBuf.pushZeros (out, need);
              totalOut := nextOut;
              base
            end

          val prefixArr = Array.array (maxMaxCode, ~1)
          val suffixArr = Word8Array.array (maxMaxCode, 0w0)
          val firstArr = Word8Array.array (maxMaxCode, 0w0)
          val lenArr = Array.array (maxMaxCode, 1)

          fun initBase i =
            if i >= 256 then ()
            else
              let val w = Word8.fromInt i
              in
                Array.update (prefixArr, i, ~1);
                Word8Array.update (suffixArr, i, w);
                Word8Array.update (firstArr, i, w);
                Array.update (lenArr, i, 1);
                initBase (i + 1)
              end
          val () = initBase 0

          fun writeChain (base, k, cur) =
            if k < 0 then ()
            else
              (ByteBuf.update (out, base + k, Word8Array.sub (suffixArr, cur));
               writeChain (base, k - 1, Array.sub (prefixArr, cur)))

          val width = ref 9
          val maxCode = ref (pow2 9 - 1)
          val nextCode = ref unixFirst
          val pos = ref 3
          val groupStart = ref 3
          val groupBytes = ref 0
          val groupBitOff = ref 0

          fun discardGroup () =
            (groupBytes := 0;
             groupBitOff := 0)

          fun readCodeOpt () : int option =
            let
              val () =
                if !nextCode > !maxCode andalso !width < maxBits then
                  (discardGroup ();
                   width := !width + 1;
                   maxCode := (if !width = maxBits then maxMaxCode else pow2 (!width) - 1))
                else ()
              val w = !width
              val () =
                if !groupBitOff >= !groupBytes * 8 orelse !groupBytes = 0 then
                  let
                    val avail = inLen - !pos
                    val take = Int.min (w, avail)
                  in
                    groupStart := !pos;
                    groupBytes := take;
                    groupBitOff := 0;
                    pos := !pos + take
                  end
                else ()
            in
              if !groupBitOff + w > !groupBytes * 8 then NONE
              else
                let
                  val bp = !groupBitOff
                  val gs = !groupStart
                  val byteIdx = gs + (bp div 8)
                  val bitOff = bp mod 8
                  fun byteAt k =
                    if k < gs + !groupBytes then Word32.fromInt (Word8.toInt (Word8Vector.sub (data, k)))
                    else 0w0
                  val raw =
                    Word32.orb (byteAt byteIdx,
                    Word32.orb (Word32.<< (byteAt (byteIdx + 1), 0w8),
                                Word32.<< (byteAt (byteIdx + 2), 0w16)))
                  val mask = Word32.- (Word32.<< (0w1, Word.fromInt w), 0w1)
                  val code = Word32.toInt (Word32.andb (Word32.>> (raw, Word.fromInt bitOff), mask))
                in
                  groupBitOff := bp + w;
                  SOME code
                end
            end

          val prev = ref ~1

          fun decodeLoop () =
            case readCodeOpt () of
              NONE => ()
            | SOME code =>
                if blockMode andalso code = unixClear then
                  (discardGroup ();
                   width := 9;
                   maxCode := pow2 9 - 1;
                   nextCode := unixFirst;
                   prev := ~1;
                   decodeLoop ())
                else
                  let
                    val nc = !nextCode
                    val p = !prev
                  in
                    if p < 0 then
                      if code >= 256 then
                        fail ("LZW-CODE", "first unix compress code must be literal", !pos)
                      else
                        let
                          val base = allocSpan (1, !pos)
                          val () = ByteBuf.update (out, base, Word8.fromInt code)
                        in
                          prev := code;
                          decodeLoop ()
                        end
                    else if code < nc then
                      let
                        val segLen = Array.sub (lenArr, code)
                        val base = allocSpan (segLen, !pos)
                        val () = writeChain (base, segLen - 1, code)
                        val fb = Word8Array.sub (firstArr, code)
                      in
                        if nc < maxMaxCode then
                          (Array.update (prefixArr, nc, p);
                           Word8Array.update (suffixArr, nc, fb);
                           Word8Array.update (firstArr, nc, Word8Array.sub (firstArr, p));
                           Array.update (lenArr, nc, Array.sub (lenArr, p) + 1);
                           nextCode := nc + 1)
                        else ();
                        prev := code;
                        decodeLoop ()
                      end
                    else if code = nc andalso nc < maxMaxCode then
                      let
                        val pLen = Array.sub (lenArr, p)
                        val segLen = pLen + 1
                        val base = allocSpan (segLen, !pos)
                        val fb = Word8Array.sub (firstArr, p)
                        val () = ByteBuf.update (out, base + pLen, fb)
                        val () = writeChain (base, pLen - 1, p)
                      in
                        Array.update (prefixArr, nc, p);
                        Word8Array.update (suffixArr, nc, fb);
                        Word8Array.update (firstArr, nc, Word8Array.sub (firstArr, p));
                        Array.update (lenArr, nc, pLen + 1);
                        nextCode := nc + 1;
                        prev := code;
                        decodeLoop ()
                      end
                    else
                      fail ("LZW-CODE", "invalid unix compress LZW code " ^ Int.toString code, !pos)
                  end

          val () = decodeLoop ()
        in
          ByteBuf.toVector out
        end
    end
end
