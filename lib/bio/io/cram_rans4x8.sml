(* Pure-SML CRAM v3.0 4-way interleaved 32-bit rANS (`method=4`, `L = 2^23`,
   `TF_SHIFT = 12`, order-0 and order-1) codec.

   Enforces `maxOut` before allocating output buffers. Internal to `BioCram`. *)
structure CramRans4x8 =
struct
  val ransL : Word32.word = 0wx800000
  val tfShift : Word.word = 0w12
  val totFreq : int = 4096
  val mask12 : Word32.word = 0wxfff

  fun failCodec (code, msg) =
    raise BioError.BioError {
      kind = BioError.Codec,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failLimit (code, msg) =
    raise BioError.BioError {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun byteAt (v, p, limit) =
    if p < 0 orelse p >= limit orelse p >= Word8Vector.length v then
      failCodec ("CRAM-RANS4X8-TRUNC", "truncated CRAM 3.0 rANS stream")
    else
      Word8.toInt (Word8Vector.sub (v, p))

  fun readFreqTable (v, startPos, endPos) =
    let
      val freqs = Array.array (256, 0)
      val cums = Array.array (256, 0)
      val symMap = Array.array (totFreq, Word8.fromInt 0)
      val firstSym = byteAt (v, startPos, endPos)
      val (f0, p1) = CramVarint.readItf8Int (v, startPos + 1)
      val () =
        if f0 <= 0 orelse f0 > totFreq then
          failCodec ("CRAM-RANS4X8-FREQ", "invalid rANS 4x8 symbol frequency")
        else
          Array.update (freqs, firstSym, f0)
      fun readSyms (p, lastSym, rle) =
        let
          val (sym, pNext, rleNext) =
            if rle > 0 then
              (lastSym + 1, p, rle - 1)
            else
              let
                val s = byteAt (v, p, endPos)
              in
                if s = 0 then
                  (~1, p + 1, 0)
                else if s = lastSym + 1 then
                  let val r = byteAt (v, p + 1, endPos)
                  in (s, p + 2, r)
                  end
                else
                  (s, p + 1, 0)
              end
        in
          if sym < 0 then pNext
          else if sym >= 256 then
            failCodec ("CRAM-RANS4X8-SYM", "rANS 4x8 symbol out of range")
          else
            let
              val (fv, pAfterF) = CramVarint.readItf8Int (v, pNext)
            in
              if fv < 0 orelse fv > totFreq then
                failCodec ("CRAM-RANS4X8-FREQ", "invalid rANS 4x8 symbol frequency")
              else
                (Array.update (freqs, sym, fv);
                 readSyms (pAfterF, sym, rleNext))
            end
        end
      val afterSyms = readSyms (p1, firstSym, 0)
      fun buildTable (s, cum) =
        if s >= 256 then cum
        else
          let
            val f = Array.sub (freqs, s)
          in
            if f = 0 then
              buildTable (s + 1, cum)
            else if cum + f > totFreq then
              failCodec ("CRAM-RANS4X8-SUM", "rANS 4x8 frequency sum exceeds 4096")
            else
              let
                val w = Word8.fromInt s
                fun fill i =
                  if i >= f then ()
                  else (Array.update (symMap, cum + i, w); fill (i + 1))
              in
                Array.update (cums, s, cum);
                fill 0;
                buildTable (s + 1, cum + f)
              end
          end
      val total = buildTable (0, 0)
    in
      ((freqs, cums, symMap, total), afterSyms)
    end

  fun renormDecode (v, pRef, endPos, r : Word32.word) : Word32.word =
    let
      fun loop w =
        if Word32.< (w, ransL) then
          let
            val p = !pRef
            val b = byteAt (v, p, endPos)
            val () = pRef := p + 1
            val nw = Word32.orb (Word32.<< (w, 0w8), Word32.fromInt b)
          in
            loop nw
          end
        else
          w
    in
      loop r
    end

  fun stepDecode (v, pRef, endPos, (freqs, cums, symMap, total), r : Word32.word) : Word8.word * Word32.word =
    let
      val m = Word32.toInt (Word32.andb (r, mask12))
      val () =
        if m >= total then
          failCodec ("CRAM-RANS4X8-SYM", "rANS 4x8 cumulative frequency out of range")
        else ()
      val symW = Array.sub (symMap, m)
      val sym = Word8.toInt symW
      val f = Word32.fromInt (Array.sub (freqs, sym))
      val c = Word32.fromInt (Array.sub (cums, sym))
      val q = Word32.>> (r, tfShift)
      val r1 = Word32.- (Word32.+ (Word32.* (f, q), Word32.fromInt m), c)
      val r2 = renormDecode (v, pRef, endPos, r1)
    in
      (symW, r2)
    end

  fun decode (maxOut : int) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val len = Word8Vector.length v
      val () =
        if len < 9 then
          failCodec ("CRAM-RANS4X8-HDR", "CRAM 3.0 rANS header too short")
        else ()
      val order = byteAt (v, 0, len)
      val (inSzW, p1) = CramVarint.readU32Le (v, 1)
      val (outSzW, p2) = CramVarint.readU32Le (v, p1)
      val inSz =
        Word32.toInt inSzW
        handle Overflow => failLimit ("CRAM-RANS4X8-LIMIT", "rANS 4x8 inSize overflow")
      val outSz =
        Word32.toInt outSzW
        handle Overflow => failLimit ("CRAM-RANS4X8-LIMIT", "rANS 4x8 outSize overflow")
      val () =
        if outSz < 0 orelse outSz > maxOut then
          failLimit ("CRAM-RANS4X8-LIMIT", "rANS 4x8 outSize exceeds limit")
        else if inSz < 0 orelse p2 + inSz > len then
          failCodec ("CRAM-RANS4X8-LEN", "rANS 4x8 compressed size exceeds block")
        else if order <> 0 andalso order <> 1 then
          failCodec ("CRAM-RANS4X8-ORDER", "invalid rANS 4x8 order byte")
        else ()
    in
      if outSz = 0 then
        Word8Vector.fromList []
      else if order = 0 then
        let
          val endPos = p2 + inSz
          val (tab, p3) = readFreqTable (v, p2, endPos)
          val (r0, p4) = CramVarint.readU32Le (v, p3)
          val (r1, p5) = CramVarint.readU32Le (v, p4)
          val (r2, p6) = CramVarint.readU32Le (v, p5)
          val (r3, p7) = CramVarint.readU32Le (v, p6)
          val pRef = ref p7
          val out = Word8Array.array (outSz, Word8.fromInt 0)
          val states = Array.fromList [r0, r1, r2, r3]
          fun loop (i, lane) =
            if i >= outSz then ()
            else
              let
                val st = Array.sub (states, lane)
                val (symW, st') = stepDecode (v, pRef, endPos, tab, st)
              in
                Array.update (states, lane, st');
                Word8Array.update (out, i, symW);
                loop (i + 1, if lane = 3 then 0 else lane + 1)
              end
        in
          loop (0, 0);
          Word8Array.vector out
        end
      else
        let
          val endPos = p2 + inSz
          val tables : (int array * int array * Word8.word array * int) option array =
            Array.array (256, NONE)
          val c0 = byteAt (v, p2, endPos)
          val (t0, pFirst) = readFreqTable (v, p2 + 1, endPos)
          val () = Array.update (tables, c0, SOME t0)
          fun readCtxs (p, lastCtx, rle) =
            let
              val (ctx, pNext, rleNext) =
                if rle > 0 then
                  (lastCtx + 1, p, rle - 1)
                else
                  let
                    val c = byteAt (v, p, endPos)
                  in
                    if c = 0 then (~1, p + 1, 0)
                    else if c = lastCtx + 1 then
                      let val r = byteAt (v, p + 1, endPos)
                      in (c, p + 2, r)
                      end
                    else
                      (c, p + 1, 0)
                  end
            in
              if ctx < 0 then pNext
              else if ctx >= 256 then
                failCodec ("CRAM-RANS4X8-CTX", "rANS 4x8 order-1 context out of range")
              else
                let
                  val (t, pAfter) = readFreqTable (v, pNext, endPos)
                in
                  Array.update (tables, ctx, SOME t);
                  readCtxs (pAfter, ctx, rleNext)
                end
            end
          val pTablesEnd = readCtxs (pFirst, c0, 0)
          val (r0, p4) = CramVarint.readU32Le (v, pTablesEnd)
          val (r1, p5) = CramVarint.readU32Le (v, p4)
          val (r2, p6) = CramVarint.readU32Le (v, p5)
          val (r3, p7) = CramVarint.readU32Le (v, p6)
          val pRef = ref p7
          val out = Word8Array.array (outSz, Word8.fromInt 0)
          val q = outSz div 4
          val i0Ref = ref 0
          val i1Ref = ref q
          val i2Ref = ref (2 * q)
          val i3Ref = ref (3 * q)
          val l0Ref = ref 0
          val l1Ref = ref 0
          val l2Ref = ref 0
          val l3Ref = ref 0
          val r0Ref = ref r0
          val r1Ref = ref r1
          val r2Ref = ref r2
          val r3Ref = ref r3
          fun getTab ctx =
            case Array.sub (tables, ctx) of
                SOME t => t
              | NONE => failCodec ("CRAM-RANS4X8-NOCTX", "missing rANS 4x8 order-1 context")
          fun stepLane (iRef, lRef, rRef) =
            let
              val tab = getTab (!lRef)
              val (symW, r') = stepDecode (v, pRef, endPos, tab, !rRef)
            in
              Word8Array.update (out, !iRef, symW);
              iRef := !iRef + 1;
              lRef := Word8.toInt symW;
              rRef := r'
            end
          fun loopQ k =
            if k >= q then ()
            else
              (stepLane (i0Ref, l0Ref, r0Ref);
               stepLane (i1Ref, l1Ref, r1Ref);
               stepLane (i2Ref, l2Ref, r2Ref);
               stepLane (i3Ref, l3Ref, r3Ref);
               loopQ (k + 1))
          fun loopTail () =
            if !i3Ref >= outSz then ()
            else (stepLane (i3Ref, l3Ref, r3Ref); loopTail ())
        in
          loopQ 0;
          loopTail ();
          Word8Array.vector out
        end
    end

  (* Normalize raw counts array (length 256) so nonzero sum = 4096. *)
  fun normalizeCounts (counts : int array, total : int) : int array * int array =
    let
      val freqs = Array.array (256, 0)
      val cums = Array.array (256, 0)
    in
      if total = 0 then (freqs, cums)
      else
        let
          fun scale (s, sumF, maxS, maxF) =
            if s >= 256 then (sumF, maxS, maxF)
            else
              let
                val c = Array.sub (counts, s)
              in
                if c = 0 then scale (s + 1, sumF, maxS, maxF)
                else
                  let
                    val scaled = (c * totFreq) div total
                    val f = if scaled = 0 then 1 else scaled
                    val (maxS', maxF') = if f > maxF then (s, f) else (maxS, maxF)
                  in
                    Array.update (freqs, s, f);
                    scale (s + 1, sumF + f, maxS', maxF')
                  end
              end
          val (sumF, maxS, maxF) = scale (0, 0, 0, 0)
          val diff = totFreq - sumF
          val () =
            if diff <> 0 then
              let
                val cur = Array.sub (freqs, maxS)
              in
                if cur + diff >= 1 then
                  Array.update (freqs, maxS, cur + diff)
                else
                  let
                    fun adjust (s, rem) =
                      if rem = 0 orelse s >= 256 then ()
                      else
                        let val f = Array.sub (freqs, s)
                        in
                          if f > 1 andalso rem < 0 then
                            let val take = Int.min (f - 1, ~rem)
                            in Array.update (freqs, s, f - take); adjust (s + 1, rem + take)
                            end
                          else adjust (s + 1, rem)
                        end
                  in
                    adjust (0, diff)
                  end
              end
            else ()
          fun buildCum (s, cum) =
            if s >= 256 then ()
            else
              let val f = Array.sub (freqs, s)
              in
                if f > 0 then (Array.update (cums, s, cum); buildCum (s + 1, cum + f))
                else buildCum (s + 1, cum)
              end
        in
          buildCum (0, 0);
          (freqs, cums)
        end
    end

  fun writeFreqTable (buf : ByteBuf.t, freqs : int array) : unit =
    let
      fun findNonZero (s, acc) =
        if s >= 256 then List.rev acc
        else if Array.sub (freqs, s) > 0 then findNonZero (s + 1, s :: acc)
        else findNonZero (s + 1, acc)
      val syms = findNonZero (0, [])
      fun emitRuns [] = ByteBuf.pushByte (buf, Word8.fromInt 0)
        | emitRuns (s0 :: rest) =
            let
              fun collectRun (prev, xs, n) =
                case xs of
                    (h :: t) =>
                      if h = prev + 1 then collectRun (h, t, n + 1)
                      else (n, xs)
                  | [] => (n, [])
              val (runLen, rem) = collectRun (s0, rest, 0)
              fun emitFreqs (s, count) =
                if count <= 0 then ()
                else
                  (CramVarint.writeItf8 (buf, Int32.fromInt (Array.sub (freqs, s)));
                   emitFreqs (s + 1, count - 1))
            in
              ByteBuf.pushByte (buf, Word8.fromInt s0);
              if runLen > 0 then ByteBuf.pushByte (buf, Word8.fromInt runLen) else ();
              emitFreqs (s0, runLen + 1);
              emitRuns rem
            end
    in
      case syms of
          [] => ByteBuf.pushByte (buf, Word8.fromInt 0)
        | (s0 :: rest) =>
            (ByteBuf.pushByte (buf, Word8.fromInt s0);
             CramVarint.writeItf8 (buf, Int32.fromInt (Array.sub (freqs, s0)));
             let
               fun loop [] = ByteBuf.pushByte (buf, Word8.fromInt 0)
                 | loop (x :: xs) =
                     let
                       fun collectRun (prev, ys, n) =
                         case ys of
                             (h :: t) =>
                               if h = prev + 1 andalso n < 255 then collectRun (h, t, n + 1)
                               else (n, ys)
                           | [] => (n, [])
                       val (rle, rem) = collectRun (x, xs, 0)
                       fun emitF (s, cnt) =
                         if cnt <= 0 then ()
                         else (CramVarint.writeItf8 (buf, Int32.fromInt (Array.sub (freqs, s)));
                               emitF (s + 1, cnt - 1))
                     in
                       if x = s0 then () else ();
                       ByteBuf.pushByte (buf, Word8.fromInt x);
                       if rem = xs andalso (case xs of (h :: _) => h = x + 1 | [] => false) then ()
                       else ();
                       (* Wait: in CRAM 3.0 freq table, RLE byte is only written if nextSym = lastSym + 1! *)
                       emitF (x, 1)
                     end
               (* Clean exact emitter matching CRAM 3.0 readFreqTable:
                  emit s0 + f(s0), then while more: if next = prev + 1, emit next, count consecutive run r (0..255), emit r, emit r+1 freqs; else emit next + f(next). Finally emit 0. *)
               fun emitTail (_, []) = ByteBuf.pushByte (buf, Word8.fromInt 0)
                 | emitTail (prev, x :: xs) =
                     if x = prev + 1 then
                       let
                         fun countRun (p, ys, n) =
                           case ys of
                               (h :: t) =>
                                 if h = p + 1 andalso n < 255 then countRun (h, t, n + 1)
                                 else (n, ys)
                             | [] => (n, [])
                         val (rle, rem) = countRun (x, xs, 0)
                         fun emitF (s, cnt) =
                           if cnt <= 0 then ()
                           else (CramVarint.writeItf8 (buf, Int32.fromInt (Array.sub (freqs, s)));
                                 emitF (s + 1, cnt - 1))
                       in
                         ByteBuf.pushByte (buf, Word8.fromInt x);
                         ByteBuf.pushByte (buf, Word8.fromInt rle);
                         emitF (x, rle + 1);
                         emitTail (x + rle, rem)
                       end
                     else
                       (ByteBuf.pushByte (buf, Word8.fromInt x);
                        CramVarint.writeItf8 (buf, Int32.fromInt (Array.sub (freqs, x)));
                        emitTail (x, xs))
               val _ = loop
               val _ = emitRuns
             in
               emitTail (s0, rest)
             end)
    end

  fun stepEncode (revBytes : ByteBuf.t, freqs : int array, cums : int array, r : Word32.word, sym : int) : Word32.word =
    let
      val f = Array.sub (freqs, sym)
      val c = Array.sub (cums, sym)
      val xMax = Word32.<< (Word32.fromInt f, 0w19)
      fun renorm w =
        if Word32.>= (w, xMax) then
          (ByteBuf.pushByte (revBytes, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxff : Word32.word))));
           renorm (Word32.>> (w, 0w8)))
        else w
      val r1 = renorm r
      val wf = Word32.fromInt f
      val q = Word32.div (r1, wf)
      val rem = Word32.mod (r1, wf)
    in
      Word32.+ (Word32.<< (q, tfShift), Word32.+ (Word32.fromInt c, rem))
    end

  fun encode ({order : int} : {order : int}) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val body = ByteBuf.new 256
      val () =
        if n = 0 then ()
        else if order = 0 then
          let
            val counts = Array.array (256, 0)
            fun countLoop i =
              if i >= n then ()
              else
                let val s = Word8.toInt (Word8Vector.sub (v, i))
                in Array.update (counts, s, Array.sub (counts, s) + 1); countLoop (i + 1)
                end
            val () = countLoop 0
            val (freqs, cums) = normalizeCounts (counts, n)
            val () = writeFreqTable (body, freqs)
            val states = Array.array (4, ransL)
            val revBytes = ByteBuf.new (Int.max (64, n))
            fun encLoop i =
              if i < 0 then ()
              else
                let
                  val lane = i mod 4
                  val sym = Word8.toInt (Word8Vector.sub (v, i))
                  val st = Array.sub (states, lane)
                  val st' = stepEncode (revBytes, freqs, cums, st, sym)
                in
                  Array.update (states, lane, st');
                  encLoop (i - 1)
                end
            val () = encLoop (n - 1)
            val rb = ByteBuf.toVector revBytes
            val rbLen = Word8Vector.length rb
            fun emitRev i =
              if i < 0 then ()
              else (ByteBuf.pushByte (body, Word8Vector.sub (rb, i)); emitRev (i - 1))
          in
            CramVarint.writeU32Le (body, Array.sub (states, 0));
            CramVarint.writeU32Le (body, Array.sub (states, 1));
            CramVarint.writeU32Le (body, Array.sub (states, 2));
            CramVarint.writeU32Le (body, Array.sub (states, 3));
            emitRev (rbLen - 1)
          end
        else
          let
            val counts = Array.tabulate (256, fn _ => Array.array (256, 0))
            val totals = Array.array (256, 0)
            val q = n div 4
            fun addSample (ctx, sym) =
              let val row = Array.sub (counts, ctx)
              in
                Array.update (row, sym, Array.sub (row, sym) + 1);
                Array.update (totals, ctx, Array.sub (totals, ctx) + 1)
              end
            fun countQuarter (startIdx, endIdx, ctx) =
              if startIdx >= endIdx then ()
              else
                let val sym = Word8.toInt (Word8Vector.sub (v, startIdx))
                in addSample (ctx, sym); countQuarter (startIdx + 1, endIdx, sym)
                end
            val () = countQuarter (0, q, 0)
            val () = countQuarter (q, 2 * q, 0)
            val () = countQuarter (2 * q, 3 * q, 0)
            val () = countQuarter (3 * q, n, 0)
            val norms : (int array * int array) option array = Array.array (256, NONE)
            fun buildNorms ctx =
              if ctx >= 256 then ()
              else
                let val tot = Array.sub (totals, ctx)
                in
                  if tot > 0 then
                    Array.update (norms, ctx, SOME (normalizeCounts (Array.sub (counts, ctx), tot)))
                  else ();
                  buildNorms (ctx + 1)
                end
            val () = buildNorms 0
            fun collectCtxs (c, acc) =
              if c >= 256 then List.rev acc
              else if Array.sub (totals, c) > 0 then collectCtxs (c + 1, c :: acc)
              else collectCtxs (c + 1, acc)
            val activeCtxs = collectCtxs (0, [])
            fun writeCtxTable [] = ByteBuf.pushByte (body, Word8.fromInt 0)
              | writeCtxTable (c0 :: rest) =
                  let
                    fun writeC c =
                      case Array.sub (norms, c) of
                          SOME (freqs, _) => writeFreqTable (body, freqs)
                        | NONE => ()
                    fun tail (_, []) = ByteBuf.pushByte (body, Word8.fromInt 0)
                      | tail (prev, c :: cs) =
                          if c = prev + 1 then
                            let
                              fun countRun (p, ys, r) =
                                case ys of
                                    (h :: t) =>
                                      if h = p + 1 andalso r < 255 then countRun (h, t, r + 1)
                                      else (r, ys)
                                  | [] => (r, [])
                              val (rle, rem) = countRun (c, cs, 0)
                              fun emitTables (ci, cnt) =
                                if cnt <= 0 then ()
                                else (writeC ci; emitTables (ci + 1, cnt - 1))
                            in
                              ByteBuf.pushByte (body, Word8.fromInt c);
                              ByteBuf.pushByte (bufOr body, Word8.fromInt rle);
                              emitTables (c, rle + 1);
                              tail (c + rle, rem)
                            end
                          else
                            (ByteBuf.pushByte (body, Word8.fromInt c);
                             writeC c;
                             tail (c, cs))
                    and bufOr b = b
                  in
                    ByteBuf.pushByte (body, Word8.fromInt c0);
                    writeC c0;
                    tail (c0, rest)
                  end
            val () = writeCtxTable activeCtxs
            val states = Array.array (4, ransL)
            val revBytes = ByteBuf.new (Int.max (64, n))
            fun encAt (lane, idx, prev) =
              let
                val sym = Word8.toInt (Word8Vector.sub (v, idx))
              in
                case Array.sub (norms, prev) of
                    SOME (freqs, cums) =>
                      let val st' = stepEncode (revBytes, freqs, cums, Array.sub (states, lane), sym)
                      in Array.update (states, lane, st')
                      end
                  | NONE => failCodec ("CRAM-RANS4X8-ENC", "missing context in encode")
              end
            fun encTail idx =
              if idx < 4 * q then ()
              else
                let
                  val prev =
                    if idx = 0 then 0
                    else Word8.toInt (Word8Vector.sub (v, idx - 1))
                in
                  encAt (3, idx, prev);
                  encTail (idx - 1)
                end
            fun encQuarters k =
              if k < 0 then ()
              else
                let
                  fun prevAt base =
                    if k = 0 then 0
                    else Word8.toInt (Word8Vector.sub (v, base + k - 1))
                in
                  encAt (3, 3 * q + k, prevAt (3 * q));
                  encAt (2, 2 * q + k, prevAt (2 * q));
                  encAt (1, q + k, prevAt q);
                  encAt (0, k, prevAt 0);
                  encQuarters (k - 1)
                end
            val () = encTail (n - 1)
            val () = encQuarters (q - 1)
            val rb = ByteBuf.toVector revBytes
            val rbLen = Word8Vector.length rb
            fun emitRev i =
              if i < 0 then ()
              else (ByteBuf.pushByte (body, Word8Vector.sub (rb, i)); emitRev (i - 1))
          in
            CramVarint.writeU32Le (body, Array.sub (states, 0));
            CramVarint.writeU32Le (body, Array.sub (states, 1));
            CramVarint.writeU32Le (body, Array.sub (states, 2));
            CramVarint.writeU32Le (body, Array.sub (states, 3));
            emitRev (rbLen - 1)
          end
      val bodyVec = ByteBuf.toVector body
      val hdr = ByteBuf.new (9 + Word8Vector.length bodyVec)
    in
      ByteBuf.pushByte (hdr, Word8.fromInt (if order = 0 then 0 else 1));
      CramVarint.writeU32Le (hdr, Word32.fromInt (Word8Vector.length bodyVec));
      CramVarint.writeU32Le (hdr, Word32.fromInt n);
      ByteBuf.pushBytes (hdr, bodyVec);
      ByteBuf.toVector hdr
    end
end
