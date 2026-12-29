(* Pure-SML CRAM v3.1 adaptive arithmetic range coder (`method=6`: order-0/1,
   in-line RLE `0x40`, PACK `0x80`, STRIPE `0x08`, NOSZ `0x10`, CAT `0x20`)
   encoder and decoder.

   Enforces `maxOut` before allocating output buffers. Internal to `BioCram`. *)
structure CramArith =
struct
  val flagOrder : int = 1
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
      failCodec ("CRAM-ARITH-TRUNC", "truncated CRAM 3.1 arithmetic stream")
    else
      Word8.toInt (Word8Vector.sub (v, p))

  (* 32-bit carryless RangeCoder matching htscodecs arith_dynamic. *)
  val rcTop : Word32.word = 0wx01000000
  val rcInitRange : Word32.word = 0wxffffffff

  type rc_dec = {
    buf : Word8Vector.vector,
    endPos : int,
    pos : int ref,
    range : Word32.word ref,
    code : Word32.word ref
  }

  fun rcNewDec (v : Word8Vector.vector, startPos : int, endPos : int) : rc_dec =
    let
      val () =
        if startPos < 0 orelse startPos >= endPos orelse startPos >= Word8Vector.length v then
          failCodec ("CRAM-ARITH-TRUNC", "truncated arithmetic range coder stream")
        else ()
      fun nextB p =
        if p < endPos andalso p < Word8Vector.length v then
          Word32.fromInt (Word8.toInt (Word8Vector.sub (v, p)))
        else
          0w0
      (* Skip 1 dummy byte at startPos, then load 4 BE bytes. *)
      val p0 = startPos + 1
      val c0 =
        Word32.orb (
          Word32.<< (nextB p0, 0w24),
          Word32.orb (
            Word32.<< (nextB (p0 + 1), 0w16),
            Word32.orb (Word32.<< (nextB (p0 + 2), 0w8), nextB (p0 + 3))))
    in
      {
        buf = v,
        endPos = endPos,
        pos = ref (p0 + 4),
        range = ref rcInitRange,
        code = ref c0
      }
    end

  fun rcGetFreq (rc : rc_dec, tot : int) : int =
    let
      val r = Word32.div (!(#range rc), Word32.fromInt tot)
      val () = #range rc := r
    in
      if r = 0w0 then
        failCodec ("CRAM-ARITH-RANGE", "arithmetic coder range underflow")
      else
        let val q = Word32.div (!(#code rc), r)
        in
          if Word32.>= (q, Word32.fromInt tot) then
            failCodec ("CRAM-ARITH-SYM", "arithmetic symbol frequency overflow")
          else
            Word32.toInt q
        end
    end

  fun rcDecode (rc : rc_dec, cum : int, freq : int) : unit =
    let
      val r = !(#range rc)
      val c = !(#code rc)
      val () = #code rc := Word32.- (c, Word32.* (Word32.fromInt cum, r))
      val r1 = Word32.* (r, Word32.fromInt freq)
      fun renorm (rw, cw) =
        if Word32.< (rw, rcTop) then
          let
            val p = !(#pos rc)
            val nb =
              if p < #endPos rc andalso p < Word8Vector.length (#buf rc) then
                Word32.fromInt (Word8.toInt (Word8Vector.sub (#buf rc, p)))
              else
                0w0
            val () = #pos rc := p + 1
          in
            renorm (Word32.<< (rw, 0w8), Word32.orb (Word32.<< (cw, 0w8), nb))
          end
        else
          (#range rc := rw; #code rc := cw)
    in
      renorm (r1, !(#code rc))
    end

  type rc_enc = {
    out : ByteBuf.t,
    low : Word64.word ref,
    range : Word32.word ref,
    ffNum : int ref,
    cache : int ref
  }

  fun rcNewEnc capHint : rc_enc =
    {
      out = ByteBuf.new capHint,
      low = ref (0w0 : Word64.word),
      range = ref rcInitRange,
      ffNum = ref 0,
      cache = ref 0
    }

  fun rcShiftLow (rc : rc_enc) : unit =
    let
      val l = !(#low rc)
      val carry = Word64.>> (l, 0w32)
      val top24 = Word64.toInt (Word64.andb (Word64.>> (l, 0w24), 0wxff : Word64.word))
    in
      if top24 < 255 orelse carry <> (0w0 : Word64.word) then
        let
          val cBit = if carry <> (0w0 : Word64.word) then 1 else 0
          val () = ByteBuf.pushByte (#out rc, Word8.fromInt ((!(#cache rc) + cBit) mod 256))
          val fill = Word8.fromInt (if cBit = 1 then 0 else 255)
          fun emitFF n =
            if n <= 0 then ()
            else (ByteBuf.pushByte (#out rc, fill); emitFF (n - 1))
        in
          emitFF (!(#ffNum rc));
          #cache rc := top24;
          #ffNum rc := 0
        end
      else
        #ffNum rc := !(#ffNum rc) + 1;
      #low rc := Word64.<< (Word64.andb (l, 0wxffffff : Word64.word), 0w8)
    end

  fun rcEncode (rc : rc_enc, cum : int, freq : int, tot : int) : unit =
    let
      val r = Word32.div (!(#range rc), Word32.fromInt tot)
      val () = #low rc := Word64.+ (!(#low rc), Word64.* (Word64.fromInt cum, Word64.fromLargeInt (Word32.toLargeInt r)))
      val r1 = Word32.* (r, Word32.fromInt freq)
      fun renorm rw =
        if Word32.< (rw, rcTop) then
          (rcShiftLow rc; renorm (Word32.<< (rw, 0w8)))
        else
          #range rc := rw
    in
      renorm r1
    end

  fun rcFinish (rc : rc_enc) : Word8Vector.vector =
    (rcShiftLow rc;
     rcShiftLow rc;
     rcShiftLow rc;
     rcShiftLow rc;
     rcShiftLow rc;
     ByteBuf.toVector (#out rc))

  (* SIMPLE_MODEL with single-adjacent swap (`arith_dynamic`, maxTot = 65536, step = 16). *)
  type model = {
    n : int,
    syms : int array,
    freqs : int array,
    tot : int ref
  }

  fun newModel nSym : model =
    {
      n = nSym,
      syms = Array.tabulate (nSym, fn i => i),
      freqs = Array.array (nSym, 1),
      tot = ref nSym
    }

  fun modelUpdate (m : model, idx : int) : unit =
    let
      val n = #n m
      val freqs = #freqs m
      val syms = #syms m
      val () = Array.update (freqs, idx, Array.sub (freqs, idx) + 16)
      val newTot = !(#tot m) + 16
      val () =
        if newTot > 65536 then
          let
            fun rescale (k, sumT) =
              if k >= n then sumT
              else
                let
                  val f = Array.sub (freqs, k)
                  val f' = f - (f div 2)
                  val f'' = if f' = 0 then 1 else f'
                in
                  Array.update (freqs, k, f'');
                  rescale (k + 1, sumT + f'')
                end
          in
            #tot m := rescale (0, 0)
          end
        else
          #tot m := newTot
    in
      if idx > 0 andalso Array.sub (freqs, idx) > Array.sub (freqs, idx - 1) then
        let
          val fi = Array.sub (freqs, idx)
          val si = Array.sub (syms, idx)
        in
          Array.update (freqs, idx, Array.sub (freqs, idx - 1));
          Array.update (freqs, idx - 1, fi);
          Array.update (syms, idx, Array.sub (syms, idx - 1));
          Array.update (syms, idx - 1, si)
        end
      else ()
    end

  fun modelDecode (m : model, rc : rc_dec) : int =
    let
      val target = rcGetFreq (rc, !(#tot m))
      val freqs = #freqs m
      val n = #n m
      fun search (i, cum) =
        if i >= n then
          failCodec ("CRAM-ARITH-SYM", "arithmetic symbol frequency overflow")
        else
          let val f = Array.sub (freqs, i)
          in
            if cum + f > target then (i, cum, f)
            else search (i + 1, cum + f)
          end
      val (idx, cum, freq) = search (0, 0)
      val sym = Array.sub (#syms m, idx)
    in
      rcDecode (rc, cum, freq);
      modelUpdate (m, idx);
      sym
    end

  fun modelEncode (m : model, rc : rc_enc, sym : int) : unit =
    let
      val freqs = #freqs m
      val syms = #syms m
      val n = #n m
      fun find (i, cum) =
        if i >= n then
          failCodec ("CRAM-ARITH-ENC", "symbol out of model range")
        else if Array.sub (syms, i) = sym then
          (i, cum, Array.sub (freqs, i))
        else
          find (i + 1, cum + Array.sub (freqs, i))
      val (idx, cum, freq) = find (0, 0)
    in
      rcEncode (rc, cum, freq, !(#tot m));
      modelUpdate (m, idx)
    end

  fun decodeCore (v, pos, endPos, targetLen, order, isRle) =
    if targetLen = 0 then Word8Vector.fromList []
    else
      let
        val mSymRaw = byteAt (v, pos, endPos)
        val mSym = if mSymRaw = 0 then 256 else mSymRaw
        val rc = rcNewDec (v, pos + 1, endPos)
        val litModels =
          if order then Array.tabulate (mSym, fn _ => newModel mSym)
          else Array.fromList [newModel mSym]
        val rm0 = Array.tabulate (256, fn _ => newModel 4)
        val rm1 = newModel 4
        val rm2 = newModel 4
        val out = Word8Array.array (targetLen, Word8.fromInt 0)
        fun emitRun (s, w, count, outPos) =
          if count <= 0 orelse outPos >= targetLen then outPos
          else (Word8Array.update (out, outPos, w); emitRun (s, w, count - 1, outPos + 1))
        fun loop (outPos, last) =
          if outPos >= targetLen then ()
          else
            let
              val m = Array.sub (litModels, if order then last else 0)
              val s = modelDecode (m, rc)
              val w = Word8.fromInt s
              val () = Word8Array.update (out, outPos, w)
              val p1 = outPos + 1
            in
              if isRle andalso p1 < targetLen then
                let
                  val remMax = targetLen - p1
                  val part0 = modelDecode (Array.sub (rm0, s), rc)
                  val r =
                    if part0 < 3 then part0
                    else
                      let val part1 = modelDecode (rm1, rc)
                      in
                        if part1 < 3 then part0 + part1
                        else
                          let
                            fun restLoop acc =
                              if acc > remMax then
                                failCodec ("CRAM-ARITH-RLELEN", "arithmetic RLE run exceeds target length")
                              else
                                let val pk = modelDecode (rm2, rc)
                                in if pk < 3 then acc + pk else restLoop (acc + pk)
                                end
                          in
                            restLoop (part0 + part1)
                          end
                      end
                  val () =
                    if r > remMax then
                      failCodec ("CRAM-ARITH-RLELEN", "arithmetic RLE run exceeds target length")
                    else ()
                  val p2 = emitRun (s, w, r, p1)
                in
                  loop (p2, s)
                end
              else
                loop (p1, s)
            end
      in
        loop (0, 0);
        Word8Array.vector out
      end

  val maxStripeDepth : int = 8

  fun decodeSlice (maxOut : int) (depth : int) (expectedOpt : int option) (v : Word8Vector.vector) (startPos : int) (endPos : int) : Word8Vector.vector =
    let
      val () =
        if depth > maxStripeDepth then
          failCodec ("CRAM-ARITH-DEPTH", "arithmetic stripe nesting depth exceeds limit")
        else ()
      val flags = byteAt (v, startPos, endPos)
      val order = hasFlag (flags, flagOrder)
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
                  failLimit ("CRAM-ARITH-LIMIT", "arithmetic expected size exceeds limit")
                else (n, startPos + 1)
            | NONE => failCodec ("CRAM-ARITH-NOSZ", "arithmetic NOSZ flag without outer size")
        else
          CramVarint.readU7CappedBounded maxOut (v, startPos + 1, endPos)
    in
      if isStripe then
        let
          val nStripes = byteAt (v, p1, endPos)
          val () =
            if nStripes <= 0 then
              failCodec ("CRAM-ARITH-STRIPE", "invalid arithmetic stripe count")
            else ()
          fun readClens (i, p, acc) =
            if i >= nStripes then (List.rev acc, p)
            else
              let val (cl, p') = CramVarint.readU7Bounded (v, p, endPos)
              in
                if cl < 0 then failCodec ("CRAM-ARITH-STRIPE", "negative stripe length")
                else readClens (i + 1, p', cl :: acc)
              end
          val (clens, p2) = readClens (0, p1 + 1, [])
          fun decStripes (_, [], _, acc) = Vector.fromList (List.rev acc)
            | decStripes (k, cl :: cls, p, acc) =
                if cl > endPos - p then
                  failCodec ("CRAM-ARITH-TRUNC", "truncated arithmetic stripe payload")
                else
                  let
                    val expSub = (outSz + nStripes - 1 - k) div nStripes
                    val sub = decodeSlice maxOut (depth + 1) (SOME expSub) v p (p + cl)
                  in
                    decStripes (k + 1, cls, p + cl, sub :: acc)
                  end
          val subs = decStripes (0, clens, p2, [])
          val out = Word8Array.array (outSz, Word8.fromInt 0)
          fun unstripe i =
            if i >= outSz then ()
            else
              let
                val s = Vector.sub (subs, i mod nStripes)
                val idx = i div nStripes
              in
                if idx >= Word8Vector.length s then
                  failCodec ("CRAM-ARITH-STRIPE", "stripe decoded shorter than expected")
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
              failCodec ("CRAM-ARITH-PACK", "invalid arithmetic PACK symbol count")
            else ()
          val nSym = nSymRaw
          val () =
            if nSym > endPos - (p1 + 1) then
              failCodec ("CRAM-ARITH-TRUNC", "truncated arithmetic PACK symbol table")
            else ()
          val symMap = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1 + 1, SOME nSym))
          val (packLen, p2) = CramVarint.readU7CappedBounded maxOut (v, p1 + 1 + nSym, endPos)
          val packedVec =
            if isCat then
              if packLen > endPos - p2 then
                failCodec ("CRAM-ARITH-TRUNC", "truncated arithmetic PACK+CAT payload")
              else
                Word8VectorSlice.vector (Word8VectorSlice.slice (v, p2, SOME packLen))
            else
              decodeCore (v, p2, endPos, packLen, order, isRle)
        in
          CramRans16.unpackBytes (packedVec, symMap, outSz)
        end
      else if isCat then
        if outSz > endPos - p1 then
          failCodec ("CRAM-ARITH-TRUNC", "truncated arithmetic CAT payload")
        else
          Word8VectorSlice.vector (Word8VectorSlice.slice (v, p1, SOME outSz))
      else
        decodeCore (v, p1, endPos, outSz, order, isRle)
    end

  fun decodeWithExpected (maxOut : int) (expectedOpt : int option) (v : Word8Vector.vector) : Word8Vector.vector =
    decodeSlice maxOut 0 expectedOpt v 0 (Word8Vector.length v)

  fun decode (maxOut : int) (v : Word8Vector.vector) : Word8Vector.vector =
    decodeSlice maxOut 0 NONE v 0 (Word8Vector.length v)

  fun encodeCore (v : Word8Vector.vector, order : bool, isRle : bool) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      fun findMax (i, mx) =
        if i >= n then mx
        else
          let val s = Word8.toInt (Word8Vector.sub (v, i))
          in findMax (i + 1, if s > mx then s else mx)
          end
      val maxSym = if n = 0 then 0 else findMax (0, 0) + 1
      val rc = rcNewEnc (64 + n)
      val litModels =
        if order then Array.tabulate (maxSym, fn _ => newModel maxSym)
        else Array.fromList [newModel maxSym]
      val rm0 = Array.tabulate (256, fn _ => newModel 4)
      val rm1 = newModel 4
      val rm2 = newModel 4
      fun emitRun (s, run) =
        let
          val p0 = if run >= 3 then 3 else run
          val () = modelEncode (Array.sub (rm0, s), rc, p0)
        in
          if p0 = 3 then
            let
              val rem1 = run - 3
              val p1 = if rem1 >= 3 then 3 else rem1
              val () = modelEncode (rm1, rc, p1)
              fun loopR r =
                let val pk = if r >= 3 then 3 else r
                in
                  modelEncode (rm2, rc, pk);
                  if pk = 3 then loopR (r - 3) else ()
                end
            in
              if p1 = 3 then loopR (rem1 - 3) else ()
            end
          else ()
        end
      fun loop (i, last) =
        if i >= n then ()
        else
          let
            val s = Word8.toInt (Word8Vector.sub (v, i))
            val m = Array.sub (litModels, if order then last else 0)
            val () = modelEncode (m, rc, s)
          in
            if isRle then
              let
                fun countRun (j, cnt) =
                  if j >= n then cnt
                  else if Word8.toInt (Word8Vector.sub (v, j)) = s then countRun (j + 1, cnt + 1)
                  else cnt
                val run = countRun (i + 1, 0)
              in
                emitRun (s, run);
                loop (i + 1 + run, s)
              end
            else
              loop (i + 1, s)
          end
      val () = loop (0, 0)
      val payload = rcFinish rc
      val out = ByteBuf.new (2 + Word8Vector.length payload)
    in
      ByteBuf.pushByte (out, Word8.fromInt (if maxSym = 256 then 0 else maxSym));
      ByteBuf.pushBytes (out, payload);
      ByteBuf.toVector out
    end

  fun encode ({order : int, rle : bool, pack : bool} : {order : int, rle : bool, pack : bool})
             (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val catBuf = ByteBuf.new (4 + n)
      val () = ByteBuf.pushByte (catBuf, Word8.fromInt flagCat)
      val () = CramVarint.writeU7 (catBuf, n)
      val () = ByteBuf.pushBytes (catBuf, v)
      val best = ref (ByteBuf.toVector catBuf)
      fun consider cand =
        if Word8Vector.length cand < Word8Vector.length (!best) then best := cand else ()
      val ordFlag = if order <> 0 then flagOrder else 0
      val () =
        if n > 0 then
          let
            val cO = encodeCore (v, order <> 0, false)
            val b1 = ByteBuf.new (8 + Word8Vector.length cO)
            val () = ByteBuf.pushByte (b1, Word8.fromInt ordFlag)
            val () = CramVarint.writeU7 (b1, n)
            val () = ByteBuf.pushBytes (b1, cO)
            val () = consider (ByteBuf.toVector b1)
          in
            if rle then
              let
                val cR = encodeCore (v, order <> 0, true)
                val b2 = ByteBuf.new (8 + Word8Vector.length cR)
              in
                ByteBuf.pushByte (b2, Word8.fromInt (ordFlag + flagRle));
                CramVarint.writeU7 (b2, n);
                ByteBuf.pushBytes (b2, cR);
                consider (ByteBuf.toVector b2)
              end
            else ()
          end
        else ()
      val () =
        if pack then
          case CramRans16.tryPack v of
              NONE => ()
            | SOME (symMap, packed) =>
                let
                  val nSym = Word8Vector.length symMap
                  val packLen = Word8Vector.length packed
                  val cP = encodeCore (packed, order <> 0, rle)
                  val fl = flagPack + ordFlag + (if rle then flagRle else 0)
                  val b = ByteBuf.new (16 + Word8Vector.length cP)
                in
                  ByteBuf.pushByte (b, Word8.fromInt fl);
                  CramVarint.writeU7 (b, n);
                  ByteBuf.pushByte (b, Word8.fromInt (if nSym = 256 then 0 else nSym));
                  ByteBuf.pushBytes (b, symMap);
                  CramVarint.writeU7 (b, packLen);
                  ByteBuf.pushBytes (b, cP);
                  consider (ByteBuf.toVector b)
                end
        else ()
    in
      !best
    end
end
