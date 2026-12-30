(* Pure-SML CRAM v3.1 rANS Nx16 (`method=5`, 4-way and 32-way interleaved,
   order-0/1, RLE `0x40`, PACK `0x80`, STRIPE `0x08`, NOSZ `0x10`, CAT `0x20`)
   encoder and decoder.

   Enforces `maxOut` before allocating output buffers. Internal to `BioCram`. *)
structure CramRans16 =
struct
  val ransL : Word32.word = 0wx8000
  val flagOrder : int = 1
  val flagN32 : int = 4
  val flagStripe : int = 8
  val flagNosz : int = 16
  val flagCat : int = 32
  val flagRle : int = 64
  val flagPack : int = 128

  fun hasFlag (flags, f) = ((flags div f) mod 2) = 1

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
      failCodec ("CRAM-RANS16-TRUNC", "truncated CRAM 3.1 rANS Nx16 stream")
    else
      Word8.toInt (Word8Vector.sub (v, p))

  fun readSymList (v, startPos, endPos) =
    let
      val present = Array.array (256, false)
      val s0 = byteAt (v, startPos, endPos)
      val () = Array.update (present, s0, true)
      fun loop (p, lastSym, rle, acc) =
        let
          val (sym, pNext, rleNext) =
            if rle > 0 then
              (lastSym + 1, p, rle - 1)
            else
              let val s = byteAt (v, p, endPos)
              in
                if s = 0 then (~1, p + 1, 0)
                else if s = lastSym + 1 then
                  let val r = byteAt (v, p + 1, endPos)
                  in (s, p + 2, r)
                  end
                else (s, p + 1, 0)
              end
        in
          if sym < 0 then (List.rev acc, pNext)
          else if sym >= 256 then
            failCodec ("CRAM-RANS16-SYM", "rANS Nx16 symbol out of range")
          else if Array.sub (present, sym) then
            failCodec ("CRAM-RANS16-DUP", "duplicate symbol in rANS Nx16 symbol list")
          else
            (Array.update (present, sym, true);
             loop (pNext, sym, rleNext, sym :: acc))
        end
    in
      loop (startPos + 1, s0, 0, [s0])
    end

  fun renorm16 (v, pRef, endPos, r : Word32.word) : Word32.word =
    if Word32.< (r, ransL) then
      let
        val p = !pRef
        val lo = Word32.fromInt (byteAt (v, p, endPos))
        val hi = Word32.fromInt (byteAt (v, p + 1, endPos))
        val () = pRef := p + 2
        val w16 = Word32.orb (lo, Word32.<< (hi, 0w8))
      in
        Word32.orb (Word32.<< (r, 0w16), w16)
      end
    else r

  fun decodeCoreO0 (v, pos, endPos, outSz, nWays) =
    if outSz = 0 then (Word8Vector.fromList [], pos)
    else
      let
        val (syms, p1) = readSymList (v, pos, endPos)
        val rawFreqs = Array.array (256, 0)
        fun readF ([], p, sumF) = (p, sumF)
          | readF (s :: ss, p, sumF) =
              let val (fv, p') = CramVarint.readU7Bounded (v, p, endPos)
              in
                if fv < 0 orelse sumF + fv > 4096 then
                  failCodec ("CRAM-RANS16-FREQ", "invalid rANS Nx16 O0 frequency")
                else
                  (Array.update (rawFreqs, s, fv);
                   readF (ss, p', sumF + fv))
              end
        val (p2, rawSum) = readF (syms, p1, 0)
        val () =
          if rawSum <= 0 orelse 4096 mod rawSum <> 0 then
            failCodec ("CRAM-RANS16-SUM", "invalid rANS Nx16 O0 frequency sum")
          else ()
        val scale = 4096 div rawSum
        val freqs = Array.array (256, 0)
        val cums = Array.array (256, 0)
        val symMap = Array.array (4096, Word8.fromInt 0)
        fun buildTab (s, cum) =
          if s >= 256 then cum
          else
            let val f = Array.sub (rawFreqs, s) * scale
            in
              if f = 0 then buildTab (s + 1, cum)
              else
                let
                  val w = Word8.fromInt s
                  fun fill i =
                    if i >= f then ()
                    else (Array.update (symMap, cum + i, w); fill (i + 1))
                in
                  Array.update (freqs, s, f);
                  Array.update (cums, s, cum);
                  fill 0;
                  buildTab (s + 1, cum + f)
                end
            end
        val filled = buildTab (0, 0)
        val () =
          if filled <> 4096 then
            failCodec ("CRAM-RANS16-SUM", "rANS Nx16 O0 cumulative table incomplete")
          else ()
        val states = Array.array (nWays, ransL)
        fun readStates (i, p) =
          if i >= nWays then p
          else
            let val (st, p') = CramVarint.readU32LeBounded (v, p, endPos)
            in
              if Word32.< (st, ransL) then
                failCodec ("CRAM-RANS16-STATE", "invalid initial rANS Nx16 state")
              else
                (Array.update (states, i, st); readStates (i + 1, p'))
            end
        val p3 = readStates (0, p2)
        val pRef = ref p3
        val out = Word8Array.array (outSz, Word8.fromInt 0)
        val mask12 : Word32.word = 0wxfff
        fun loop (i, lane) =
          if i >= outSz then ()
          else
            let
              val r = Array.sub (states, lane)
              val m = Word32.toInt (Word32.andb (r, mask12))
              val symW = Array.sub (symMap, m)
              val sym = Word8.toInt symW
              val f = Word32.fromInt (Array.sub (freqs, sym))
              val c = Word32.fromInt (Array.sub (cums, sym))
              val q = Word32.>> (r, 0w12)
              val r1 = Word32.- (Word32.+ (Word32.* (f, q), Word32.fromInt m), c)
              val r2 = renorm16 (v, pRef, endPos, r1)
              val nextLane = let val nl = lane + 1 in if nl >= nWays then 0 else nl end
            in
              Array.update (states, lane, r2);
              Word8Array.update (out, i, symW);
              loop (i + 1, nextLane)
            end
      in
        loop (0, 0);
        (Word8Array.vector out, !pRef)
      end

  fun decodeCoreO1 (v, pos, endPos, outSz, nWays) =
    if outSz = 0 then (Word8Vector.fromList [], pos)
    else
      let
        val cByte = byteAt (v, pos, endPos)
        val shiftRaw = cByte div 16
        val shift = if shiftRaw = 0 then 12 else shiftRaw
        val () =
          if shift < 1 orelse shift > 12 then
            failCodec ("CRAM-RANS16-SHIFT", "invalid rANS Nx16 O1 shift")
          else ()
        val totFreq = Word.toInt (Word.<< (0w1, Word.fromInt shift))
        val tfMask = Word32.fromInt (totFreq - 1)
        val tfShift = Word.fromInt shift
        val (syms, p1) = readSymList (v, pos + 1, endPos)
        val symVec = Vector.fromList syms
        val nSyms = Vector.length symVec
        val tables : (int array * int array * Word8.word array) option array =
          Array.array (256, NONE)
        fun readCtxRows (ci, p) =
          if ci >= nSyms then p
          else
            let
              val ctx = Vector.sub (symVec, ci)
              val rawRow = Array.array (256, 0)
              fun readJ (ji, pj, rowSum) =
                if ji >= nSyms then (pj, rowSum)
                else
                  let val (fv, pj') = CramVarint.readU7Bounded (v, pj, endPos)
                  in
                    if fv < 0 orelse rowSum + fv > totFreq then
                      failCodec ("CRAM-RANS16-O1FREQ", "invalid rANS Nx16 O1 frequency")
                    else if fv = 0 then
                      let val zrun = byteAt (v, pj', endPos)
                      in readJ (ji + 1 + zrun, pj' + 1, rowSum)
                      end
                    else
                      (Array.update (rawRow, Vector.sub (symVec, ji), fv);
                       readJ (ji + 1, pj', rowSum + fv))
                  end
              val (pNext, rowSum) = readJ (0, p, 0)
              val () =
                if rowSum > 0 then
                  let
                    val () =
                      if totFreq mod rowSum <> 0 then
                        failCodec ("CRAM-RANS16-O1SUM", "invalid rANS Nx16 O1 row sum")
                      else ()
                    val scale = totFreq div rowSum
                    val freqs = Array.array (256, 0)
                    val cums = Array.array (256, 0)
                    val symMap = Array.array (totFreq, Word8.fromInt 0)
                    fun build (s, cum) =
                      if s >= 256 then cum
                      else
                        let val f = Array.sub (rawRow, s) * scale
                        in
                          if f = 0 then build (s + 1, cum)
                          else
                            let
                              val w = Word8.fromInt s
                              fun fill k =
                                if k >= f then ()
                                else (Array.update (symMap, cum + k, w); fill (k + 1))
                            in
                              Array.update (freqs, s, f);
                              Array.update (cums, s, cum);
                              fill 0;
                              build (s + 1, cum + f)
                            end
                        end
                    val filled = build (0, 0)
                  in
                    if filled <> totFreq then
                      failCodec ("CRAM-RANS16-O1SUM", "rANS Nx16 O1 cumulative table incomplete")
                    else
                      Array.update (tables, ctx, SOME (freqs, cums, symMap))
                  end
                else ()
            in
              readCtxRows (ci + 1, pNext)
            end
        val p2 = readCtxRows (0, p1)
        val states = Array.array (nWays, ransL)
        fun readStates (i, p) =
          if i >= nWays then p
          else
            let val (st, p') = CramVarint.readU32LeBounded (v, p, endPos)
            in
              if Word32.< (st, ransL) then
                failCodec ("CRAM-RANS16-STATE", "invalid initial rANS Nx16 state")
              else
                (Array.update (states, i, st); readStates (i + 1, p'))
            end
        val p3 = readStates (0, p2)
        val pRef = ref p3
        val out = Word8Array.array (outSz, Word8.fromInt 0)
        val q = outSz div nWays
        val idxs = Array.tabulate (nWays, fn l => l * q)
        val prevs = Array.array (nWays, 0)
        fun getTab ctx =
          case Array.sub (tables, ctx) of
              SOME t => t
            | NONE => failCodec ("CRAM-RANS16-NOCTX", "missing rANS Nx16 O1 context")
        fun stepLane lane =
          let
            val (freqs, cums, symMap) = getTab (Array.sub (prevs, lane))
            val r = Array.sub (states, lane)
            val m = Word32.toInt (Word32.andb (r, tfMask))
            val symW = Array.sub (symMap, m)
            val sym = Word8.toInt symW
            val f = Word32.fromInt (Array.sub (freqs, sym))
            val c = Word32.fromInt (Array.sub (cums, sym))
            val qq = Word32.>> (r, tfShift)
            val r1 = Word32.- (Word32.+ (Word32.* (f, qq), Word32.fromInt m), c)
            val r2 = renorm16 (v, pRef, endPos, r1)
            val idx = Array.sub (idxs, lane)
          in
            Word8Array.update (out, idx, symW);
            Array.update (idxs, lane, idx + 1);
            Array.update (prevs, lane, sym);
            Array.update (states, lane, r2)
          end
        fun loopQ k =
          if k >= q then ()
          else
            let
              fun lanes l =
                if l >= nWays then ()
                else (stepLane l; lanes (l + 1))
            in
              lanes 0;
              loopQ (k + 1)
            end
        val lastLane = nWays - 1
        fun loopTail () =
          if Array.sub (idxs, lastLane) >= outSz then ()
          else (stepLane lastLane; loopTail ())
      in
        loopQ 0;
        loopTail ();
        (Word8Array.vector out, !pRef)
      end

  fun decodeRleBody (v, pos, endPos, targetLen, order, nWays, isCat, maxOut) =
    if targetLen = 0 then (Word8Vector.fromList [], pos)
    else
      let
        val (metaInfo, p1) = CramVarint.readU7Bounded (v, pos, endPos)
        val metaUsz = metaInfo div 2
        val metaCat = (metaInfo mod 2) = 1
        val () =
          if metaUsz <= 0 orelse metaUsz > maxOut then
            failLimit ("CRAM-RANS16-RLE", "rANS Nx16 RLE meta size invalid or exceeds limit")
          else ()
        val (litsUsz, p2) = CramVarint.readU7CappedBounded maxOut (v, p1, endPos)
        val () =
          if litsUsz > targetLen then
            failCodec ("CRAM-RANS16-RLELEN", "rANS Nx16 RLE literals exceed target length")
          else ()
        val (metaVec, p3) =
          if metaCat then
            if metaUsz > endPos - p2 then
              failCodec ("CRAM-RANS16-TRUNC", "truncated RLE raw meta")
            else
              (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p2, SOME metaUsz)), p2 + metaUsz)
          else
            let
              val (compMetaLen, p2b) = CramVarint.readU7Bounded (v, p2, endPos)
              val () =
                if compMetaLen < 0 orelse compMetaLen > endPos - p2b then
                  failCodec ("CRAM-RANS16-TRUNC", "truncated RLE compressed meta")
                else ()
              val (mv, _) = decodeCoreO0 (v, p2b, p2b + compMetaLen, metaUsz, nWays)
            in
              (mv, p2b + compMetaLen)
            end
        val (litsVec, p4) =
          if isCat then
            if litsUsz > endPos - p3 then
              failCodec ("CRAM-RANS16-TRUNC", "truncated RLE raw lits")
            else
              (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p3, SOME litsUsz)), p3 + litsUsz)
          else if order then
            decodeCoreO1 (v, p3, endPos, litsUsz, nWays)
          else
            decodeCoreO0 (v, p3, endPos, litsUsz, nWays)
        val nRleSyms = Word8.toInt (Word8Vector.sub (metaVec, 0))
        val () =
          if 1 + nRleSyms > metaUsz then
            failCodec ("CRAM-RANS16-RLE", "invalid RLE symbol table length")
          else ()
        val isRleSym = Array.array (256, false)
        fun markRle i =
          if i >= nRleSyms then ()
          else
            (Array.update (isRleSym, Word8.toInt (Word8Vector.sub (metaVec, 1 + i)), true);
             markRle (i + 1))
        val () = markRle 0
        val out = Word8Array.array (targetLen, Word8.fromInt 0)
        val mpRef = ref (1 + nRleSyms)
        val outPosRef = ref 0
        fun expand i =
          if i >= litsUsz then ()
          else
            let
              val chW = Word8Vector.sub (litsVec, i)
              val ch = Word8.toInt chW
              val op0 = !outPosRef
              val () =
                if op0 >= targetLen then
                  failCodec ("CRAM-RANS16-RLELEN", "RLE expansion exceeds target length")
                else
                  (Word8Array.update (out, op0, chW);
                   outPosRef := op0 + 1)
            in
              if Array.sub (isRleSym, ch) then
                let
                  val (extra, mp') = CramVarint.readU7 (metaVec, !mpRef)
                  val () = mpRef := mp'
                  val op1 = !outPosRef
                  val () =
                    if extra < 0 orelse extra > targetLen - op1 then
                      failCodec ("CRAM-RANS16-RLELEN", "RLE run exceeds target length")
                    else ()
                  fun fillRun k =
                    if k >= extra then ()
                    else (Word8Array.update (out, op1 + k, chW); fillRun (k + 1))
                in
                  fillRun 0;
                  outPosRef := op1 + extra;
                  expand (i + 1)
                end
              else
                expand (i + 1)
            end
      in
        expand 0;
        if !outPosRef <> targetLen then
          failCodec ("CRAM-RANS16-RLELEN", "RLE output shorter than expected")
        else
          (Word8Array.vector out, p4)
      end

  fun unpackBytes (packed : Word8Vector.vector, symMap : Word8Vector.vector, outSz : int) : Word8Vector.vector =
    let
      val nSym = Word8Vector.length symMap
      val out = Word8Array.array (outSz, Word8.fromInt 0)
      val pLen = Word8Vector.length packed
    in
      if nSym = 1 then
        let
          val w = Word8Vector.sub (symMap, 0)
          fun fill i = if i >= outSz then () else (Word8Array.update (out, i, w); fill (i + 1))
        in
          fill 0;
          Word8Array.vector out
        end
      else if nSym = 2 then
        let
          fun loop i =
            if i >= outSz then ()
            else
              let
                val bIdx = i div 8
                val b =
                  if bIdx >= pLen then failCodec ("CRAM-RANS16-PACK", "truncated 1-bit packed payload")
                  else Word8.toInt (Word8Vector.sub (packed, bIdx))
                val idx = (Word.toInt (Word.>> (Word.fromInt b, Word.fromInt (i mod 8)))) mod 2
              in
                Word8Array.update (out, i, Word8Vector.sub (symMap, idx));
                loop (i + 1)
              end
        in
          loop 0;
          Word8Array.vector out
        end
      else if nSym <= 4 then
        let
          fun loop i =
            if i >= outSz then ()
            else
              let
                val bIdx = i div 4
                val b =
                  if bIdx >= pLen then failCodec ("CRAM-RANS16-PACK", "truncated 2-bit packed payload")
                  else Word8.toInt (Word8Vector.sub (packed, bIdx))
                val idx = (Word.toInt (Word.>> (Word.fromInt b, Word.fromInt (2 * (i mod 4))))) mod 4
                val () =
                  if idx >= nSym then failCodec ("CRAM-RANS16-PACK", "packed symbol index out of range")
                  else ()
              in
                Word8Array.update (out, i, Word8Vector.sub (symMap, idx));
                loop (i + 1)
              end
        in
          loop 0;
          Word8Array.vector out
        end
      else if nSym <= 16 then
        let
          fun loop i =
            if i >= outSz then ()
            else
              let
                val bIdx = i div 2
                val b =
                  if bIdx >= pLen then failCodec ("CRAM-RANS16-PACK", "truncated 4-bit packed payload")
                  else Word8.toInt (Word8Vector.sub (packed, bIdx))
                val idx = (Word.toInt (Word.>> (Word.fromInt b, Word.fromInt (4 * (i mod 2))))) mod 16
                val () =
                  if idx >= nSym then failCodec ("CRAM-RANS16-PACK", "packed symbol index out of range")
                  else ()
              in
                Word8Array.update (out, i, Word8Vector.sub (symMap, idx));
                loop (i + 1)
              end
        in
          loop 0;
          Word8Array.vector out
        end
      else
        failCodec ("CRAM-RANS16-PACK", "invalid rANS Nx16 PACK symbol count")
    end

  val maxStripeDepth : int = 8

  fun decodeSlice (maxOut : int) (depth : int) (expectedOpt : int option) (v : Word8Vector.vector) (startPos : int) (endPos : int) : Word8Vector.vector =
    let
      val () =
        if depth > maxStripeDepth then
          failCodec ("CRAM-RANS16-DEPTH", "rANS Nx16 stripe nesting depth exceeds limit")
        else ()
      val flags = byteAt (v, startPos, endPos)
      val order = hasFlag (flags, flagOrder)
      val nWays = if hasFlag (flags, flagN32) then 32 else 4
      val isStripe = hasFlag (flags, flagStripe)
      val isNosz = hasFlag (flags, flagNosz)
      val isCat = hasFlag (flags, flagCat)
      val isRle = hasFlag (flags, flagRle)
      val isPack = hasFlag (flags, flagPack)
      val (outSz, p1) =
        if isNosz then
          case expectedOpt of
              SOME n =>
                if n < 0 orelse n > maxOut then
                  failLimit ("CRAM-RANS16-LIMIT", "rANS Nx16 expected size exceeds limit")
                else (n, startPos + 1)
            | NONE => failCodec ("CRAM-RANS16-NOSZ", "rANS Nx16 NOSZ flag without outer size")
        else
          CramVarint.readU7CappedBounded maxOut (v, startPos + 1, endPos)
    in
      if isStripe then
        let
          val nStripes = byteAt (v, p1, endPos)
          val () =
            if nStripes <= 0 then
              failCodec ("CRAM-RANS16-STRIPE", "invalid rANS Nx16 stripe count")
            else ()
          fun readClens (i, p, acc) =
            if i >= nStripes then (List.rev acc, p)
            else
              let val (cl, p') = CramVarint.readU7Bounded (v, p, endPos)
              in
                if cl < 0 then failCodec ("CRAM-RANS16-STRIPE", "negative stripe length")
                else readClens (i + 1, p', cl :: acc)
              end
          val (clens, p2) = readClens (0, p1 + 1, [])
          fun decStripes (_, [], p, acc) = (Vector.fromList (List.rev acc), p)
            | decStripes (k, cl :: cls, p, acc) =
                if cl > endPos - p then
                  failCodec ("CRAM-RANS16-TRUNC", "truncated rANS Nx16 stripe payload")
                else
                  let
                    val expSub = (outSz + nStripes - 1 - k) div nStripes
                    val sub = decodeSlice maxOut (depth + 1) (SOME expSub) v p (p + cl)
                  in
                    decStripes (k + 1, cls, p + cl, sub :: acc)
                  end
          val (subs, _) = decStripes (0, clens, p2, [])
          val out = Word8Array.array (outSz, Word8.fromInt 0)
          fun unstripe i =
            if i >= outSz then ()
            else
              let
                val s = Vector.sub (subs, i mod nStripes)
                val idx = i div nStripes
              in
                if idx >= Word8Vector.length s then
                  failCodec ("CRAM-RANS16-STRIPE", "stripe decoded shorter than expected")
                else
                  (Word8Array.update (out, i, Word8Vector.sub (s, idx));
                   unstripe (i + 1))
              end
        in
          unstripe 0;
          Word8Array.vector out
        end
      else if isPack then
        let
          val nSymRaw = byteAt (v, p1, endPos)
          val () =
            if nSymRaw <= 0 orelse nSymRaw > 16 then
              failCodec ("CRAM-RANS16-PACK", "invalid rANS Nx16 PACK symbol count")
            else ()
          val nSym = nSymRaw
          val () =
            if nSym > endPos - (p1 + 1) then
              failCodec ("CRAM-RANS16-TRUNC", "truncated rANS Nx16 PACK symbol table")
            else ()
          val symMap = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1 + 1, SOME nSym))
          val (packLen, p2) = CramVarint.readU7CappedBounded maxOut (v, p1 + 1 + nSym, endPos)
          val (packedVec, _) =
            if isRle then
              decodeRleBody (v, p2, endPos, packLen, order, nWays, isCat, maxOut)
            else if isCat then
              if packLen > endPos - p2 then
                failCodec ("CRAM-RANS16-TRUNC", "truncated rANS Nx16 PACK+CAT payload")
              else
                (Word8VectorSlice.vector (Word8VectorSlice.slice (v, p2, SOME packLen)), p2 + packLen)
            else if order then
              decodeCoreO1 (v, p2, endPos, packLen, nWays)
            else
              decodeCoreO0 (v, p2, endPos, packLen, nWays)
        in
          unpackBytes (packedVec, symMap, outSz)
        end
      else if isRle then
        let val (res, _) = decodeRleBody (v, p1, endPos, outSz, order, nWays, isCat, maxOut)
        in res
        end
      else if isCat then
        if outSz > endPos - p1 then
          failCodec ("CRAM-RANS16-TRUNC", "truncated rANS Nx16 CAT payload")
        else
          Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1, SOME outSz))
      else if order then
        let val (res, _) = decodeCoreO1 (v, p1, endPos, outSz, nWays)
        in res
        end
      else
        let val (res, _) = decodeCoreO0 (v, p1, endPos, outSz, nWays)
        in res
        end
    end

  fun decodeWithExpected (maxOut : int) (expectedOpt : int option) (v : Word8Vector.vector) : Word8Vector.vector =
    decodeSlice maxOut 0 expectedOpt v 0 (Word8Vector.length v)

  fun decode (maxOut : int) (v : Word8Vector.vector) : Word8Vector.vector =
    decodeSlice maxOut 0 NONE v 0 (Word8Vector.length v)

  (* ---- Encoder ---- *)

  fun writeSymList (buf : ByteBuf.t, syms : int list) : unit =
    case syms of
        [] => ByteBuf.pushByte (buf, Word8.fromInt 0)
      | (s0 :: rest) =>
          let
            fun emitTail (_, []) = ByteBuf.pushByte (buf, Word8.fromInt 0)
              | emitTail (prev, x :: xs) =
                  if x = prev + 1 then
                    let
                      fun countRun (p, ys, r) =
                        case ys of
                            (h :: t) =>
                              if h = p + 1 andalso r < 255 then countRun (h, t, r + 1)
                              else (r, ys)
                          | [] => (r, [])
                      val (rle, rem) = countRun (x, xs, 0)
                    in
                      ByteBuf.pushByte (buf, Word8.fromInt x);
                      ByteBuf.pushByte (buf, Word8.fromInt rle);
                      emitTail (x + rle, rem)
                    end
                  else
                    (ByteBuf.pushByte (buf, Word8.fromInt x);
                     emitTail (x, xs))
          in
            ByteBuf.pushByte (buf, Word8.fromInt s0);
            emitTail (s0, rest)
          end

  fun stepEncode16 (revU16 : ByteBuf.t, freqs : int array, cums : int array, shift : int, r : Word32.word, sym : int) : Word32.word =
    let
      val f = Array.sub (freqs, sym)
      val c = Array.sub (cums, sym)
      val xMax = Word32.<< (Word32.fromInt f, Word.fromInt (31 - shift))
      fun renorm w =
        if Word32.>= (w, xMax) then
          (ByteBuf.pushByte (revU16, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxff : Word32.word))));
           ByteBuf.pushByte (revU16, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxff : Word32.word))));
           renorm (Word32.>> (w, 0w16)))
        else w
      val r1 = renorm r
      val wf = Word32.fromInt f
      val q = Word32.div (r1, wf)
      val rem = Word32.mod (r1, wf)
    in
      Word32.+ (Word32.<< (q, Word.fromInt shift), Word32.+ (Word32.fromInt c, rem))
    end

  fun emitRevU16 (buf : ByteBuf.t, revU16 : ByteBuf.t) : unit =
    let
      val rb = ByteBuf.toVector revU16
      val n = Word8Vector.length rb
      fun loop i =
        if i < 0 then ()
        else
          (ByteBuf.pushByte (buf, Word8Vector.sub (rb, i - 1));
           ByteBuf.pushByte (buf, Word8Vector.sub (rb, i));
           loop (i - 2))
    in
      loop (n - 1)
    end

  fun encodeCoreO0 (v : Word8Vector.vector, nWays : int) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val counts = Array.array (256, 0)
      fun countLoop i =
        if i >= n then ()
        else
          let val s = Word8.toInt (Word8Vector.sub (v, i))
          in Array.update (counts, s, Array.sub (counts, s) + 1); countLoop (i + 1)
          end
      val () = countLoop 0
      val (freqs, cums) = CramRans4x8.normalizeCounts (counts, n)
      fun collect (s, acc) =
        if s >= 256 then List.rev acc
        else if Array.sub (freqs, s) > 0 then collect (s + 1, s :: acc)
        else collect (s + 1, acc)
      val syms = collect (0, [])
      val body = ByteBuf.new (64 + n)
      val () = writeSymList (body, syms)
      val () = List.app (fn s => CramVarint.writeU7 (body, Array.sub (freqs, s))) syms
      val states = Array.array (nWays, ransL)
      val revU16 = ByteBuf.new (Int.max (64, n))
      fun encLoop i =
        if i < 0 then ()
        else
          let
            val lane = i mod nWays
            val sym = Word8.toInt (Word8Vector.sub (v, i))
            val st' = stepEncode16 (revU16, freqs, cums, 12, Array.sub (states, lane), sym)
          in
            Array.update (states, lane, st');
            encLoop (i - 1)
          end
      val () = encLoop (n - 1)
      fun emitStates l =
        if l >= nWays then ()
        else (CramVarint.writeU32Le (body, Array.sub (states, l)); emitStates (l + 1))
    in
      emitStates 0;
      emitRevU16 (body, revU16);
      ByteBuf.toVector body
    end

  fun tryPack (v : Word8Vector.vector) : (Word8Vector.vector * Word8Vector.vector) option =
    let
      val n = Word8Vector.length v
      val seen = Array.array (256, ~1)
      val symsRev = ref []
      val countRef = ref 0
      fun scan i =
        if i >= n then true
        else
          let val s = Word8.toInt (Word8Vector.sub (v, i))
          in
            if Array.sub (seen, s) < 0 then
              let val idx = !countRef
              in
                if idx >= 16 then false
                else (Array.update (seen, s, idx); symsRev := Word8.fromInt s :: !symsRev; countRef := idx + 1; scan (i + 1))
              end
            else scan (i + 1)
          end
    in
      if n < 8 orelse not (scan 0) then NONE
      else
        let
          val symMap = Word8Vector.fromList (List.rev (!symsRev))
          val nSym = !countRef
          val bits =
            if nSym = 1 then 0
            else if nSym = 2 then 1
            else if nSym <= 4 then 2
            else 4
        in
          if bits = 0 then
            SOME (symMap, Word8Vector.fromList [Word8.fromInt 0])
          else
            let
              val perByte = 8 div bits
              val packLen = (n + perByte - 1) div perByte
              val packed = Word8Array.array (packLen, Word8.fromInt 0)
              fun packLoop i =
                if i >= n then ()
                else
                  let
                    val bIdx = i div perByte
                    val sh = Word.fromInt (bits * (i mod perByte))
                    val idx = Array.sub (seen, Word8.toInt (Word8Vector.sub (v, i)))
                    val cur = Word8.toInt (Word8Array.sub (packed, bIdx))
                    val next = Word.toInt (Word.orb (Word.fromInt cur, Word.<< (Word.fromInt idx, sh)))
                  in
                    Word8Array.update (packed, bIdx, Word8.fromInt next);
                    packLoop (i + 1)
                  end
            in
              packLoop 0;
              SOME (symMap, Word8Array.vector packed)
            end
        end
    end

  fun encode ({order : int, n32 : bool, rle : bool, pack : bool} :
              {order : int, n32 : bool, rle : bool, pack : bool})
             (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val _ = order
      val _ = rle
      val nWays = if n32 andalso n >= 32 then 32 else 4
      val baseFlags = if nWays = 32 then flagN32 else 0
      fun makeCat payload =
        let val out = ByteBuf.new (4 + n)
        in
          ByteBuf.pushByte (out, Word8.fromInt flagCat);
          CramVarint.writeU7 (out, n);
          ByteBuf.pushBytes (out, payload);
          ByteBuf.toVector out
        end
      val catVec = makeCat v
      val best = ref catVec
      fun consider cand =
        if Word8Vector.length cand < Word8Vector.length (!best) then best := cand else ()
      val () =
        if n > 0 then
          let
            val core = encodeCoreO0 (v, nWays)
            val hdr = ByteBuf.new (8 + Word8Vector.length core)
            val () = ByteBuf.pushByte (hdr, Word8.fromInt baseFlags)
            val () = CramVarint.writeU7 (hdr, n)
            val () = ByteBuf.pushBytes (hdr, core)
          in
            consider (ByteBuf.toVector hdr)
          end
        else ()
      val () =
        if pack then
          case tryPack v of
              NONE => ()
            | SOME (symMap, packed) =>
                let
                  val nSym = Word8Vector.length symMap
                  val packLen = Word8Vector.length packed
                  val hdrCat = ByteBuf.new (16 + packLen)
                  val () = ByteBuf.pushByte (hdrCat, Word8.fromInt (flagPack + flagCat))
                  val () = CramVarint.writeU7 (hdrCat, n)
                  val () = ByteBuf.pushByte (hdrCat, Word8.fromInt (if nSym = 256 then 0 else nSym))
                  val () = ByteBuf.pushBytes (hdrCat, symMap)
                  val () = CramVarint.writeU7 (hdrCat, packLen)
                  val () = ByteBuf.pushBytes (hdrCat, packed)
                  val () = consider (ByteBuf.toVector hdrCat)
                  val core = encodeCoreO0 (packed, nWays)
                  val hdrComp = ByteBuf.new (16 + Word8Vector.length core)
                  val () = ByteBuf.pushByte (hdrComp, Word8.fromInt (flagPack + baseFlags))
                  val () = CramVarint.writeU7 (hdrComp, n)
                  val () = ByteBuf.pushByte (hdrComp, Word8.fromInt (if nSym = 256 then 0 else nSym))
                  val () = ByteBuf.pushBytes (hdrComp, symMap)
                  val () = CramVarint.writeU7 (hdrComp, packLen)
                  val () = ByteBuf.pushBytes (hdrComp, core)
                in
                  consider (ByteBuf.toVector hdrComp)
                end
        else ()
    in
      !best
    end
end
