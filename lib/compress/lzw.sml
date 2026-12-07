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
         Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen))))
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
          Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen)))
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
      val outBuf = ref (Word8Array.array (initCap, 0w0))
      val outLen = ref 0

      fun reserve need =
        let
          val cur = !outLen
          val () =
            case maxOutput of
              SOME m =>
                if need > m - cur then
                  fail ("OUTPUT-LIMIT", "LZW output exceeds maxOutput limit", byteOffset ())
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

      fun writeChain (dst, base, k, cur) =
        if k < 0 then ()
        else
          (Word8Array.update (dst, base + k, Word8Array.sub (suffixArr, cur));
           writeChain (dst, base, k - 1, Array.sub (prefixArr, cur)))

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
                    val () = reserve segLen
                    val base = !outLen
                    val () = writeChain (!outBuf, base, segLen - 1, code)
                    val () = outLen := base + segLen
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
                    val () = reserve segLen
                    val base = !outLen
                    val fb = Word8Array.sub (firstArr, p)
                    val () = Word8Array.update (!outBuf, base + pLen, fb)
                    val () = writeChain (!outBuf, base, pLen - 1, p)
                    val () = outLen := base + segLen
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
      Word8ArraySlice.vector (Word8ArraySlice.slice (!outBuf, 0, SOME (!outLen)))
    end
end
