(* Pure Standard ML ARJ Methods 1-3 (delegating to shared internal `LzhHuff`)
   and Method 4 (`encode_f` / `decode_f` fast LZSS) codecs
   (docs/plans/lib/arj.md M1; refactored onto LzhHuff in docs/plans/lib/lha.md M2).

   Implements: ARJ_LZ *)
structure ArjLz :> ARJ_LZ =
struct
  datatype method =
      Method1
    | Method2
    | Method3
    | Method4

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    windowSize : int,
    strictDistances : bool,
    oldMethod4 : bool
  }

  val defaultWindowSize = 26624
  val extendedWindowSize = 32750
  val arjzWindowSize = 65536
  val threshold = 3
  val maxMatch = 256

  fun fail (code, msg) =
    raise Deflate.CompressError {byteOffset = 0, code = code, message = msg}

  fun defaultDecodeOptions (m : method, expectedSize : IntInf.int) : decode_options = {
    method = m,
    expectedSize = expectedSize,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    windowSize = defaultWindowSize,
    strictDistances = true,
    oldMethod4 = false
  }

  (* ---- Method 4 Streaming Decoder ---- *)

  datatype m4_state =
      M4ReadLenOnes of int
    | M4ReadLenOldZero
    | M4ReadLenExtra of int
    | M4ReadLit
    | M4ReadPtrOnes of {matchLen : int, ones : int}
    | M4ReadPtrOldZero of int
    | M4ReadPtrExtra of {matchLen : int, ones : int}
    | M4Done

  type m4_inflater = {
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    strictDistances : bool,
    oldFormat : bool,
    ring : Word8Array.array,
    ringPos : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    bits : Word32.word ref,
    nbits : int ref,
    finished : bool ref,
    state : m4_state ref
  }

  datatype inflater =
      InfHuff of LzhHuff.inflater
    | InfM4 of m4_inflater

  fun newInflater (opts : decode_options) : inflater =
    let
      val exp = #expectedSize opts
      val () = if IntInf.< (exp, 0) then fail ("INVALID-LIMIT", "negative ARJ expectedSize") else ()
      val () =
        case #maxOutput opts of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative ARJ maxOutput") else ()
        | NONE => ()
    in
      case #method opts of
        Method4 =>
          let val initDone = (exp = IntInf.fromInt 0)
          in
            InfM4 {
              expectedSize = exp,
              maxOutput = #maxOutput opts,
              strictDistances = #strictDistances opts,
              oldFormat = #oldMethod4 opts,
              ring = Word8Array.array (16384, 0w0),
              ringPos = ref 0,
              totalIn = ref (IntInf.fromInt 0),
              totalOut = ref (IntInf.fromInt 0),
              bits = ref 0w0,
              nbits = ref 0,
              finished = ref initDone,
              state = ref (if initDone then M4Done else M4ReadLenOnes 0)
            }
          end
      | _ =>
          let
            val w = #windowSize opts
            val () =
              if w < 16384 orelse w > 65536 then
                fail ("INVALID-LIMIT", "ARJ windowSize must be in 16384..65536")
              else ()
          in
            InfHuff (LzhHuff.newInflater {
              ringSize = w,
              maxDist = w,
              nc = 510,
              nt = 19,
              pbit = 5,
              np = 17,
              initialFill = 0w0,
              zeroBlockIs65536 = true,
              allowIncomplete = false,
              strictDistances = #strictDistances opts,
              lharkMode = false,
              expectedSize = exp,
              maxOutput = #maxOutput opts,
              errTableCode = "ARJ-BAD-TABLE",
              errDistCode = "ARJ-BAD-DISTANCE"
            })
          end
    end

  fun inflateM4Into (inf : m4_inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    let
      val inLen = Word8VectorSlice.length sl
      val inPos = ref 0
      val bitsR = #bits inf
      val nbitsR = #nbits inf
      val totalInR = #totalIn inf
      val totalOutR = #totalOut inf
      val ring = #ring inf
      val ringPosR = #ringPos inf
      val wSize = 16384
      val expSize = #expectedSize inf
      val maxOutOpt = #maxOutput inf
      val strictDist = #strictDistances inf
      val oldFormat = #oldFormat inf
      val finR = #finished inf
      val state = #state inf
      val outArr = Word8Array.array (8192, 0w0)
      val outLen = ref 0

      fun flushOut () =
        let val n = !outLen
        in
          if n > 0 then
            let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (outArr, 0, SOME n))
            in outLen := 0; emit (Word8VectorSlice.full v) end
          else ()
        end

      fun emitByte (b : Word8.word) =
        let
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt 1)
          val () = case maxOutOpt of SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "ARJ output exceeds maxOutput") else () | NONE => ()
          val () = if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "ARJ stream exceeds expectedSize") else ()
          val rp = !ringPosR
          val () = Word8Array.update (ring, rp, b)
          val () = ringPosR := (if rp + 1 >= wSize then 0 else rp + 1)
          val () = totalOutR := nextOut
          val op0 = !outLen
          val () = Word8Array.update (outArr, op0, b)
          val () = outLen := op0 + 1
        in if op0 + 1 >= 8192 then flushOut () else () end

      fun emitMatch (dist : int, len : int) =
        let
          val () = if dist < 1 orelse dist > wSize then fail ("ARJ-BAD-DISTANCE", "ARJ Method 4 distance out of range") else ()
          val () = if strictDist andalso IntInf.> (IntInf.fromInt dist, !totalOutR) then fail ("ARJ-BAD-DISTANCE", "ARJ Method 4 pre-start distance") else ()
          val nextOut = IntInf.+ (!totalOutR, IntInf.fromInt len)
          val () = case maxOutOpt of SOME m => if IntInf.> (nextOut, m) then fail ("OUTPUT-LIMIT", "ARJ output exceeds maxOutput") else () | NONE => ()
          val () = if IntInf.> (nextOut, expSize) then fail ("OUTPUT-LIMIT", "ARJ match exceeds expectedSize") else ()
          fun cp rem =
            if rem <= 0 then ()
            else
              let val src0 = !ringPosR - dist
                  val src = if src0 < 0 then src0 + wSize else src0
              in emitByte (Word8Array.sub (ring, src)); cp (rem - 1) end
        in cp len end

      fun fillBits () =
        while !nbitsR <= 24 andalso !inPos < inLen do
          let val b32 = Word32.fromLargeWord (Word8.toLargeWord (Word8VectorSlice.sub (sl, !inPos)))
          in
            inPos := !inPos + 1;
            totalInR := IntInf.+ (!totalInR, IntInf.fromInt 1);
            bitsR := Word32.orb (Word32.<< (!bitsR, 0w8), b32);
            nbitsR := !nbitsR + 8
          end

      fun takeBits k =
        (fillBits ();
         if !nbitsR < k then NONE
         else if k = 0 then SOME 0
         else
           let
             val nb = !nbitsR
             val v = Word32.toInt (Word32.andb (Word32.>> (!bitsR, Word.fromInt (nb - k)), LzhHuff.mask32 k))
             val nb' = nb - k
           in nbitsR := nb'; bitsR := Word32.andb (!bitsR, LzhHuff.mask32 nb'); SOME v end)

      fun loop () =
        if !finR then ()
        else if !totalOutR = expSize then (finR := true; state := M4Done)
        else
          let
            val progressed =
              case !state of
                M4Done => (finR := true; false)
              | M4ReadLenOnes ones =>
                  (case takeBits 1 of
                     NONE => false
                   | SOME b =>
                       if b = 0 then (state := (if ones = 0 then M4ReadLit else M4ReadLenExtra ones); true)
                       else
                         let val o' = ones + 1
                         in
                           state := (if o' >= 7 then (if oldFormat then M4ReadLenOldZero else M4ReadLenExtra 7) else M4ReadLenOnes o');
                           true
                         end)
              | M4ReadLenOldZero => (case takeBits 1 of NONE => false | SOME _ => (state := M4ReadLenExtra 7; true))
              | M4ReadLenExtra ones =>
                  (case takeBits ones of
                     NONE => false
                   | SOME ex =>
                       let val code = LzhHuff.pow2 ones - 1 + ex
                       in state := M4ReadPtrOnes {matchLen = code - 1 + threshold, ones = 0}; true end)
              | M4ReadLit =>
                  (case takeBits 8 of
                     NONE => false
                   | SOME b =>
                       (emitByte (Word8.fromInt b);
                        if !totalOutR = expSize then (finR := true; state := M4Done) else state := M4ReadLenOnes 0;
                        true))
              | M4ReadPtrOnes {matchLen, ones} =>
                  (case takeBits 1 of
                     NONE => false
                   | SOME b =>
                       if b = 0 then (state := M4ReadPtrExtra {matchLen = matchLen, ones = ones}; true)
                       else
                         let val o' = ones + 1
                         in
                           state := (if o' >= 4 then (if oldFormat then M4ReadPtrOldZero matchLen else M4ReadPtrExtra {matchLen = matchLen, ones = 4})
                                     else M4ReadPtrOnes {matchLen = matchLen, ones = o'});
                           true
                         end)
              | M4ReadPtrOldZero matchLen =>
                  (case takeBits 1 of NONE => false | SOME _ => (state := M4ReadPtrExtra {matchLen = matchLen, ones = 4}; true))
              | M4ReadPtrExtra {matchLen, ones} =>
                  (case takeBits (9 + ones) of
                     NONE => false
                   | SOME ex =>
                       let val off = LzhHuff.pow2 (9 + ones) - 512 + ex
                       in
                         emitMatch (off + 1, matchLen);
                         if !totalOutR = expSize then (finR := true; state := M4Done) else state := M4ReadLenOnes 0;
                         true
                       end)
          in if progressed then loop () else () end

      val () = if !finR then () else loop ()
      val () = flushOut ()
    in
      {consumed = !inPos, finished = !finR}
    end

  fun inflateInto (InfHuff h, sl, emit) = LzhHuff.inflateInto (h, sl, emit)
    | inflateInto (InfM4 m, sl, emit) = inflateM4Into (m, sl, emit)

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val buf = ByteBuf.new 256
      val {consumed, finished} = inflateInto (inf, sl, fn outSl => ByteBuf.pushSlice (buf, outSl))
    in {out = ByteBuf.toVector buf, consumed = consumed, finished = finished} end

  fun finishInflate (InfHuff h) = LzhHuff.finishInflate h
    | finishInflate (InfM4 m) =
        if !(#finished m) andalso !(#totalOut m) = #expectedSize m then ()
        else fail ("TRUNCATED", "truncated ARJ Method 4 stream")

  fun inflaterStats (InfHuff h) = LzhHuff.inflaterStats h
    | inflaterStats (InfM4 m) = {totalIn = !(#totalIn m), totalOut = !(#totalOut m), finished = !(#finished m)}

  fun decompressSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater opts
      val {out, consumed, ...} = inflateChunk (inf, sl)
      val () = finishInflate inf
    in {data = out, consumed = consumed} end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) =
    #data (decompressSlice opts (Word8VectorSlice.full data))

  fun decompress (m : method, expectedSize : IntInf.int) (data : Word8Vector.vector) =
    decompressWith (defaultDecodeOptions (m, expectedSize)) data

  (* ---- Method 4 Streaming Deflater ---- *)

  val hashSize = 16384
  val hashMask = 16383

  type m4_deflater = {
    buf : Word8Array.array,
    bufLen : int ref,
    pos : int ref,
    head : int array,
    prev : int array,
    bw : LzhHuff.bit_writer,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  datatype deflater =
      DefHuff of LzhHuff.deflater
    | DefM4 of m4_deflater

  fun newDeflater (m : method) : deflater =
    case m of
      Method1 => DefHuff (LzhHuff.newDeflater {maxDist = 26622, maxChain = 260, lazy = true, histSize = 32768, pbit = 5, np = 17, errFinishedCode = "ARJ-FINISHED"})
    | Method2 => DefHuff (LzhHuff.newDeflater {maxDist = 20480, maxChain = 72, lazy = true, histSize = 32768, pbit = 5, np = 17, errFinishedCode = "ARJ-FINISHED"})
    | Method3 => DefHuff (LzhHuff.newDeflater {maxDist = 8192, maxChain = 32, lazy = false, histSize = 32768, pbit = 5, np = 17, errFinishedCode = "ARJ-FINISHED"})
    | Method4 =>
        let val cap = 32768 + 32768 + maxMatch + 4
        in
          DefM4 {
            buf = Word8Array.array (cap, 0w0),
            bufLen = ref 0,
            pos = ref 0,
            head = Array.array (hashSize, ~1),
            prev = Array.array (cap, ~1),
            bw = LzhHuff.newBitWriter 4096,
            totalIn = ref (IntInf.fromInt 0),
            totalOut = ref (IntInf.fromInt 0),
            finished = ref false
          }
        end

  fun emitM4Len (bw, n0) =
    let
      fun lp (n, bx, cx) =
        if n >= bx then lp (n - bx, bx * 2, cx + 1)
        else
          (if cx <> 0 then LzhHuff.putBits (bw, cx, 0xFFFF) else ();
           LzhHuff.putBits (bw, if cx < 7 then cx + 1 else cx, n))
    in lp (n0, 1, 0) end

  fun emitM4Ptr (bw, n0) =
    let
      fun lp (n, bx, cx) =
        if n >= bx then lp (n - bx, bx * 2, cx + 1)
        else
          (if cx <> 9 then LzhHuff.putBits (bw, cx - 9, 0xFFFF) else ();
           LzhHuff.putBits (bw, if cx < 13 then cx + 1 else cx, n))
    in lp (n0, 512, 9) end

  fun slideM4 (def : m4_deflater) =
    let
      val pos = !(#pos def)
      val bufLen = !(#bufLen def)
      val shift = pos - 32768
    in
      if shift <= 0 then ()
      else
        let
          val keep = bufLen - shift
          val buf = #buf def
          val prev = #prev def
          val head = #head def
          val () =
            if keep > 0 then
              Word8ArraySlice.copy {
                src = Word8ArraySlice.slice (buf, shift, SOME keep),
                dst = buf,
                di = 0
              }
            else ()
          fun cpP i = if i >= keep then () else (let val v = Array.sub (prev, i + shift) - shift in Array.update (prev, i, if v < 0 then ~1 else v) end; cpP (i + 1))
          fun cpH i = if i >= hashSize then () else (let val v = Array.sub (head, i) - shift in Array.update (head, i, if v < 0 then ~1 else v) end; cpH (i + 1))
        in cpP 0; cpH 0; #pos def := pos - shift; #bufLen def := keep end
    end

  fun compressM4 (def : m4_deflater, flushing : bool) =
    let
      val buf = #buf def
      val prev = #prev def
      val head = #head def
      val bw = #bw def
      val bufLen = !(#bufLen def)
      val minLook = if flushing then 0 else maxMatch + 2
      fun insHash p =
        let
          val b0 = Word8.toInt (Word8Array.sub (buf, p))
          val b1 = Word8.toInt (Word8Array.sub (buf, p + 1))
          val b2 = Word8.toInt (Word8Array.sub (buf, p + 2))
          val h = Word.toInt (Word.andb (Word.xorb (Word.<< (Word.xorb (Word.<< (Word.fromInt b0, 0w5), Word.fromInt b1), 0w5), Word.fromInt b2), Word.fromInt hashMask))
          val old = Array.sub (head, h)
        in Array.update (head, h, p); Array.update (prev, p, old); old end
      fun findM (p, cand0) =
        let val maxL = Int.min (maxMatch, bufLen - p)
            val b0 = Word8Array.sub (buf, p)
            val b1 = Word8Array.sub (buf, p + 1)
            fun lp (cand, steps, bestL, bestOff) =
              if cand < 0 orelse steps <= 0 then (bestL, bestOff)
              else
                let val dist = p - cand
                in
                  if dist <= 0 orelse dist > 15800 then (bestL, bestOff)
                  else if Word8Array.sub (buf, cand + bestL) <> Word8Array.sub (buf, p + bestL)
                          orelse Word8Array.sub (buf, cand) <> b0
                          orelse Word8Array.sub (buf, cand + 1) <> b1 then
                    lp (Array.sub (prev, cand), steps - 1, bestL, bestOff)
                  else
                    let fun ml k = if k >= maxL then k else if Word8Array.sub (buf, cand + k) = Word8Array.sub (buf, p + k) then ml (k + 1) else k
                        val l = ml 2
                    in if l > bestL then (if l >= maxL then (l, dist - 1) else lp (Array.sub (prev, cand), steps - 1, l, dist - 1))
                       else lp (Array.sub (prev, cand), steps - 1, bestL, bestOff) end
                end
        in if maxL < threshold then (0, 0) else lp (cand0, 32, 0, 0) end
      fun step () =
        let val p = !(#pos def)
            val rem = bufLen - p
        in
          if rem <= minLook orelse rem <= 0 then ()
          else if rem < threshold then
            (LzhHuff.putBits (bw, 9, Word8.toInt (Word8Array.sub (buf, p))); #pos def := p + 1; step ())
          else
            let val c = insHash p
                val (len1, off1) = findM (p, c)
            in
              if len1 < threshold then
                (LzhHuff.putBits (bw, 9, Word8.toInt (Word8Array.sub (buf, p))); #pos def := p + 1; step ())
              else
                let
                  val () = emitM4Len (bw, len1 - 2)
                  val () = emitM4Ptr (bw, off1)
                  fun ins k = if k >= len1 then () else (if p + k + 2 < bufLen then ignore (insHash (p + k)) else (); ins (k + 1))
                in ins 1; #pos def := p + len1; step () end
            end
        end
    in
      step ();
      if not flushing andalso !(#pos def) >= 49152 then slideM4 def else ()
    end

  fun deflateChunk (DefHuff d, sl) = LzhHuff.deflateChunk (d, sl)
    | deflateChunk (DefM4 d, sl) =
        if !(#finished d) then fail ("ARJ-FINISHED", "deflateChunk called after finishDeflate")
        else
          let
            val n = Word8VectorSlice.length sl
            val buf = #buf d
            val cap = Word8Array.length buf
            val () = #totalIn d := IntInf.+ (!(#totalIn d), IntInf.fromInt n)
            fun feed off =
              if off >= n then ()
              else
                let
                  val () = if !(#bufLen d) >= cap - 1024 then slideM4 d else ()
                  val curLen = !(#bufLen d)
                  val take = Int.min (n - off, cap - curLen)
                  val () =
                    Word8ArraySlice.copyVec {
                      src = Word8VectorSlice.subslice (sl, off, SOME take),
                      dst = buf,
                      di = curLen
                    }
                in #bufLen d := curLen + take; compressM4 (d, false); feed (off + take) end
            val () = feed 0
            val out = LzhHuff.takeBitWriterBytes (#bw d)
            val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
          in out end

  fun finishDeflate (DefHuff d) = LzhHuff.finishDeflate d
    | finishDeflate (DefM4 d) =
        if !(#finished d) then fail ("ARJ-FINISHED", "finishDeflate called twice")
        else
          let
            val () = compressM4 (d, true)
            val () = LzhHuff.flushBitWriter (#bw d)
            val () = #finished d := true
            val out = LzhHuff.takeBitWriterBytes (#bw d)
            val () = #totalOut d := IntInf.+ (!(#totalOut d), IntInf.fromInt (Word8Vector.length out))
          in out end

  fun deflaterStats (DefHuff d) = LzhHuff.deflaterStats d
    | deflaterStats (DefM4 d) = {totalIn = !(#totalIn d), totalOut = !(#totalOut d), finished = !(#finished d)}

  fun compress (m : method) (data : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length data = 0 then Word8Vector.fromList []
    else
      let
        val d = newDeflater m
        val a = deflateChunk (d, Word8VectorSlice.full data)
        val b = finishDeflate d
      in
        if Word8Vector.length a = 0 then b
        else if Word8Vector.length b = 0 then a
        else Word8Vector.concat [a, b]
      end
end
