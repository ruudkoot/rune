(* MSB-first 9..12-bit variable-width LZW codec (TIFF 6.0 Tag 5 and PDF LZWDecode),
   plus Unix `compress` `.Z`.

   Implements: LZW *)
structure Lzw :> LZW =
struct
  type options = {earlyChange : bool, maxOutput : int option}
  type decode_options = {earlyChange : bool, maxOutput : IntInf.int option}

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  val defaultOptions : options = {
    earlyChange = true,
    maxOutput = SOME Deflate.defaultMaxOutput
  }

  val defaultDecodeOptions : decode_options = {
    earlyChange = true,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)
  }

  val clearCode = 256
  val eoiCode = 257
  val firstCode = 258
  val maxTable = 4096

  val htSize = 8192

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun clampIntInf (n : IntInf.int) : int =
    if IntInf.< (n, 0) then 0
    else
      case Int.maxInt of
        SOME m => if IntInf.> (n, IntInf.fromInt m) then m else IntInf.toInt n
      | NONE => IntInf.toInt n

  (* ---- Streaming MSB-first LZW Deflater ---- *)

  type deflater = {
    delta : int,
    out : ByteBuf.t,
    bitBuf : Word.word ref,
    bitLen : int ref,
    htGen : int array,
    htKey : int array,
    htVal : int array,
    gen : int ref,
    nextCode : int ref,
    width : int ref,
    prefix : int ref,
    headerSent : bool ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater {earlyChange : bool} : deflater =
    {delta = if earlyChange then 1 else 0,
     out = ByteBuf.new 256,
     bitBuf = ref 0w0,
     bitLen = ref 0,
     htGen = Array.array (htSize, 0),
     htKey = Array.array (htSize, 0),
     htVal = Array.array (htSize, 0),
     gen = ref 1,
     nextCode = ref firstCode,
     width = ref 9,
     prefix = ref ~1,
     headerSent = ref false,
     totalIn = ref 0,
     totalOut = ref 0,
     finished = ref false}

  fun deflaterStats (d : deflater) : stats =
    {totalIn = !(#totalIn d),
     totalOut = !(#totalOut d),
     finished = !(#finished d)}

  fun defWriteCode (d : deflater, code : int, w : int) : unit =
    let
      val out = #out d
      val bitBuf = #bitBuf d
      val bitLen = #bitLen d
      fun emitB b =
        ByteBuf.pushByte (out, Word8.fromInt (Word.toInt (Word.andb (b, 0wxFF))))
      val acc = Word.orb (Word.<< (!bitBuf, Word.fromInt w), Word.fromInt code)
      val bl = !bitLen + w
    in
      if bl >= 16 then
        let
          val rem = bl - 16
          val b0 = Word.>> (acc, Word.fromInt (bl - 8))
          val b1 = Word.>> (acc, Word.fromInt rem)
          val mask = Word.- (Word.<< (0w1, Word.fromInt rem), 0w1)
        in
          emitB b0;
          emitB b1;
          bitBuf := Word.andb (acc, mask);
          bitLen := rem
        end
      else
        let
          val rem = bl - 8
          val b0 = Word.>> (acc, Word.fromInt rem)
          val mask = Word.- (Word.<< (0w1, Word.fromInt rem), 0w1)
        in
          emitB b0;
          bitBuf := Word.andb (acc, mask);
          bitLen := rem
        end
    end

  fun defMaybeBumpWidth (d : deflater, nc : int) : unit =
    let
      val w = #width d
      val delta = #delta d
    in
      if !w = 9 andalso nc = 513 - delta then w := 10
      else if !w = 10 andalso nc = 1025 - delta then w := 11
      else if !w = 11 andalso nc = 2049 - delta then w := 12
      else ()
    end

  fun deflateChunk (d : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished d) then
      fail ("LZW-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
        val stopOff = baseOff + sliceLen
        val () = ByteBuf.clear (#out d)
        val () =
          if not (!(#headerSent d)) then
            (#headerSent d := true; defWriteCode (d, clearCode, 9))
          else ()
        val htGen = #htGen d
        val htKey = #htKey d
        val htVal = #htVal d
        val gen = #gen d
        val nextCode = #nextCode d
        val width = #width d
        val prefix = #prefix d
        val delta = #delta d

        fun resetTable () =
          if !gen >= 1000000000 then
            (Array.modify (fn _ => 0) htGen; gen := 1)
          else
            gen := !gen + 1

        fun hashKey (p, c) =
          Word.toInt (Word.andb (Word.fromInt (p * 131 + c * 977), 0wx1FFF))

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

        fun loop i =
          if i >= stopOff then ()
          else
            let
              val c = Word8.toInt (Word8Vector.sub (srcVec, i))
              val p = !prefix
            in
              if p < 0 then
                (prefix := c; loop (i + 1))
              else
                case lookupOrSlot (p, c) of
                  (SOME code, _) =>
                    (prefix := code; loop (i + 1))
                | (NONE, slot) =>
                    let
                      val () = defWriteCode (d, p, !width)
                      val nc = !nextCode
                    in
                      if nc = maxTable - delta then
                        (defWriteCode (d, clearCode, !width);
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
                         defMaybeBumpWidth (d, nc + 1);
                         prefix := c;
                         loop (i + 1))
                    end
            end

        val () = loop baseOff
        val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt sliceLen)
        val vec = ByteBuf.toVector (#out d)
        val () = ByteBuf.clear (#out d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun finishDeflate (d : deflater) : Word8Vector.vector =
    if !(#finished d) then
      fail ("LZW-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val () = ByteBuf.clear (#out d)
        val () =
          if not (!(#headerSent d)) then
            (#headerSent d := true; defWriteCode (d, clearCode, 9))
          else ()
        val () =
          if !(#prefix d) >= 0 then
            (defWriteCode (d, !(#prefix d), !(#width d));
             defMaybeBumpWidth (d, !(#nextCode d) + 1))
          else ()
        val () = defWriteCode (d, eoiCode, !(#width d))
        val () =
          if !(#bitLen d) > 0 then
            let
              val b = Word.<< (!(#bitBuf d), Word.fromInt (8 - !(#bitLen d)))
            in
              ByteBuf.pushByte (#out d, Word8.fromInt (Word.toInt (Word.andb (b, 0wxFF))));
              #bitBuf d := 0w0;
              #bitLen d := 0
            end
          else ()
        val () = #finished d := true
        val vec = ByteBuf.toVector (#out d)
        val () = ByteBuf.clear (#out d)
        val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length vec))
      in
        vec
      end

  fun compress opts data =
    let
      val d = newDeflater opts
      val c1 = deflateChunk (d, Word8VectorSlice.full data)
      val c2 = finishDeflate d
    in
      if Word8Vector.length c1 = 0 then c2
      else Word8Vector.concat [c1, c2]
    end

  (* ---- Streaming MSB-first LZW Inflater ---- *)

  type inflater = {
    delta : int,
    maxOutput : IntInf.int option,
    prefixArr : int array,
    suffixArr : Word8Array.array,
    firstArr : Word8Array.array,
    lenArr : int array,
    outBuf : Word8Array.array,
    bitBuf : Word.word ref,
    bitLen : int ref,
    nextCode : int ref,
    width : int ref,
    prev : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref,
    failed : {code : string, message : string, byteOffset : int} option ref
  }

  val outBufCap = 4096

  fun newInflater ({earlyChange, maxOutput} : decode_options) : inflater =
    let
      val () =
        case maxOutput of
          SOME m =>
            if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative maxOutput limit", 0)
            else ()
        | NONE => ()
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
    in
      {delta = if earlyChange then 1 else 0,
       maxOutput = maxOutput,
       prefixArr = prefixArr,
       suffixArr = suffixArr,
       firstArr = firstArr,
       lenArr = lenArr,
       outBuf = Word8Array.array (outBufCap, 0w0),
       bitBuf = ref 0w0,
       bitLen = ref 0,
       nextCode = ref firstCode,
       width = ref 9,
       prev = ref ~1,
       totalIn = ref 0,
       totalOut = ref 0,
       finished = ref false,
       failed = ref NONE}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished = !(#finished inf)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, finished : bool} =
    case !(#failed inf) of
      SOME {code, message, byteOffset} => fail (code, message, byteOffset)
    | NONE =>
      if !(#finished inf) then
        {consumed = 0, finished = true}
      else
        let
          val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
          val stopOff = baseOff + sliceLen
          val inPos = ref baseOff
          val outPos = ref 0
          val chunkIn = ref 0
          val chunkOut = ref 0
          val outBuf = #outBuf inf
          val prefixArr = #prefixArr inf
          val suffixArr = #suffixArr inf
          val firstArr = #firstArr inf
          val lenArr = #lenArr inf
          val bitBuf = #bitBuf inf
          val bitLen = #bitLen inf
          val nextCode = #nextCode inf
          val width = #width inf
          val prev = #prev inf
          val totalIn = #totalIn inf
          val totalOut = #totalOut inf
          val maxOutput = #maxOutput inf
          val delta = #delta inf

          val bigCap = 536870912
          val bigCapInf = IntInf.fromInt bigCap
          val remFast = ref (
            case maxOutput of
              NONE => 0
            | SOME m =>
                let val r = IntInf.- (m, !totalOut)
                in
                  if IntInf.<= (r, 0) then 0
                  else if IntInf.> (r, bigCapInf) then bigCap
                  else IntInf.toInt r
                end)

          fun syncIn () =
            let val d = !chunkIn
            in if d <> 0 then (totalIn := IntInf.+ (!totalIn, IntInf.fromInt d); chunkIn := 0) else () end

          fun syncOut () =
            let val d = !chunkOut
            in if d <> 0 then (totalOut := IntInf.+ (!totalOut, IntInf.fromInt d); chunkOut := 0) else () end

          fun syncCounters () = (syncIn (); syncOut ())

          fun byteOffset () =
            (syncIn ();
             clampIntInf (IntInf.- (!totalIn, IntInf.fromInt (!bitLen div 8))))

          fun failInf (code, msg) =
            let
              val () = syncCounters ()
              val off = byteOffset ()
            in
              #failed inf := SOME {code = code, message = msg, byteOffset = off};
              fail (code, msg, off)
            end

          fun flushOut () =
            let val n = !outPos
            in
              if n > 0 then
                let
                  val () = syncCounters ()
                  val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (outBuf, 0, SOME n))
                in
                  outPos := 0;
                  emit (Word8VectorSlice.full vec)
                end
              else ()
            end

          fun checkOut need =
            case maxOutput of
              NONE => ()
            | SOME m =>
                if need <= !remFast then
                  remFast := !remFast - need
                else
                  let
                    val () = syncOut ()
                    val remInf = IntInf.- (m, !totalOut)
                    val needInf = IntInf.fromInt need
                  in
                    if IntInf.< (remInf, needInf) then
                      failInf ("OUTPUT-LIMIT", "LZW output exceeds maxOutput limit")
                    else
                      let val after = IntInf.- (remInf, needInf)
                      in remFast := (if IntInf.> (after, bigCapInf) then bigCap else IntInf.toInt after) end
                  end

          fun reserveOut need =
            let
              val () = checkOut need
              val () = if !outPos + need > outBufCap then flushOut () else ()
              val base = !outPos
            in
              outPos := base + need;
              chunkOut := !chunkOut + need;
              base
            end

          fun writeChain (base, k, cur) =
            if k < 0 then ()
            else
              (Word8Array.update (outBuf, base + k, Word8Array.sub (suffixArr, cur));
               writeChain (base, k - 1, Array.sub (prefixArr, cur)))

          fun maybeBumpWidth nc =
            if !width = 9 andalso nc = 512 - delta then width := 10
            else if !width = 10 andalso nc = 1024 - delta then width := 11
            else if !width = 11 andalso nc = 2048 - delta then width := 12
            else ()

          fun addEntry (p, fb) =
            let val nc = !nextCode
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

          fun readCodeOpt (w : int) : int option =
            let
              fun fill (pos, buf, bl, added) =
                if bl >= w then (pos, buf, bl, added, true)
                else if pos >= stopOff then (pos, buf, bl, added, false)
                else
                  let val b = Word.fromInt (Word8.toInt (Word8Vector.sub (srcVec, pos)))
                  in fill (pos + 1, Word.orb (Word.<< (buf, 0w8), b), bl + 8, added + 1) end
              val (pos', buf', bl', added, ok) = fill (!inPos, !bitBuf, !bitLen, 0)
              val () = inPos := pos'
              val () = if added > 0 then chunkIn := !chunkIn + added else ()
            in
              if not ok then
                (bitBuf := buf'; bitLen := bl'; NONE)
              else
                let
                  val rem = bl' - w
                  val code = Word.toInt (Word.>> (buf', Word.fromInt rem))
                  val mask = Word.- (Word.<< (0w1, Word.fromInt rem), 0w1)
                in
                  bitBuf := Word.andb (buf', mask);
                  bitLen := rem;
                  SOME code
                end
            end

          fun decodeLoop () =
            case readCodeOpt (!width) of
              NONE => ()
            | SOME code =>
                if code = eoiCode then
                  #finished inf := true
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
                        val base = reserveOut segLen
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
                        val base = reserveOut segLen
                        val fb = Word8Array.sub (firstArr, p)
                        val () = Word8Array.update (outBuf, base + pLen, fb)
                        val () = writeChain (base, pLen - 1, p)
                      in
                        addEntry (p, fb);
                        prev := code;
                        decodeLoop ()
                      end
                    else
                      failInf ("LZW-CODE", "invalid LZW code " ^ Int.toString code)
                  end

          val () = decodeLoop ()
          val () = flushOut ()
          val () = syncCounters ()
        in
          {consumed = !inPos - baseOff, finished = !(#finished inf)}
        end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s =
        if Word8VectorSlice.length s > 0 then
          chunks := Word8VectorSlice.vector s :: !chunks
        else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) : unit =
    case !(#failed inf) of
      SOME {code, message, byteOffset} => fail (code, message, byteOffset)
    | NONE => #finished inf := true

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val inf = newInflater opts
      val {out, ...} = inflateChunk (inf, Word8VectorSlice.full data)
      val () = finishInflate inf
    in
      out
    end

  fun decompress ({earlyChange, maxOutput} : options) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val lim =
        case maxOutput of
          NONE => NONE
        | SOME m => SOME (IntInf.fromInt m)
    in
      decompressWith {earlyChange = earlyChange, maxOutput = lim} data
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
          val maxOutIntOpt =
            case maxOutput of
              NONE => NONE
            | SOME m =>
                if IntInf.> (m, IntInf.fromInt Word8Array.maxLen) then NONE
                else SOME (IntInf.toInt m)
          val out =
            case maxOutIntOpt of
              SOME m => ByteBuf.newBounded {initial = initCap, maxBytes = m}
            | NONE => ByteBuf.new initCap

          fun allocSpan (need : int, off : int) : int =
            let
              val base = ByteBuf.length out
              val () =
                case maxOutIntOpt of
                  SOME m =>
                    if need > m - base then
                      fail ("OUTPUT-LIMIT", "unix compress output exceeds maxOutput limit", off)
                    else ()
                | NONE =>
                    (case maxOutput of
                       SOME m =>
                         if IntInf.> (IntInf.+ (IntInf.fromInt base, IntInf.fromInt need), m) then
                           fail ("OUTPUT-LIMIT", "unix compress output exceeds maxOutput limit", off)
                         else ()
                     | NONE => ())
            in
              (ByteBuf.pushZeros (out, need)
               handle ByteBuf.CapacityExceeded =>
                 fail ("OUTPUT-LIMIT", "unix compress output exceeds maxOutput limit", off));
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
