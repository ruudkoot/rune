(* Pure-SML CRAM v3.1 FQZComp (`method=7`, version 5) context-modeled quality
   score compressor and decompressor.

   Enforces `maxOut` before allocating output buffers. Internal to `BioCram`. *)
structure CramFqzComp =
struct
  val gflagMultiParam : int = 1
  val gflagHaveStab : int = 2
  val gflagDoRev : int = 4

  val pflagDoDedup : int = 2
  val pflagFixedLen : int = 4
  val pflagDoSel : int = 8
  val pflagHaveQmap : int = 16
  val pflagHavePtab : int = 32
  val pflagHaveDtab : int = 64
  val pflagHaveQtab : int = 128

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

  fun byteAt (v, p) =
    if p < 0 orelse p >= Word8Vector.length v then
      failCodec ("CRAM-FQZ-TRUNC", "truncated FQZComp stream")
    else
      Word8.toInt (Word8Vector.sub (v, p))

  (* FQZComp uses SIMPLE_MODEL with maxTot = 65519 (0xFFEF) and adjacent swap. *)
  type fqz_model = {
    n : int,
    syms : int array,
    freqs : int array,
    tot : int ref
  }

  fun newFqzModel nSym : fqz_model =
    {
      n = nSym,
      syms = Array.tabulate (nSym, fn i => i),
      freqs = Array.array (nSym, 1),
      tot = ref nSym
    }

  fun fqzModelUpdate (m : fqz_model, idx : int) : unit =
    let
      val n = #n m
      val freqs = #freqs m
      val syms = #syms m
      val () = Array.update (freqs, idx, Array.sub (freqs, idx) + 16)
      val newTot = !(#tot m) + 16
      val () =
        if newTot > 65519 then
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

  fun fqzDecodeSym (m : fqz_model, rc : CramArith.rc_dec) : int =
    let
      val target = CramArith.rcGetFreq (rc, !(#tot m))
      val freqs = #freqs m
      val n = #n m
      fun search (i, cum) =
        if i >= n then
          failCodec ("CRAM-FQZ-SYM", "FQZComp symbol frequency overflow")
        else
          let val f = Array.sub (freqs, i)
          in
            if cum + f > target then (i, cum, f)
            else search (i + 1, cum + f)
          end
      val (idx, cum, freq) = search (0, 0)
      val sym = Array.sub (#syms m, idx)
    in
      CramArith.rcDecode (rc, cum, freq);
      fqzModelUpdate (m, idx);
      sym
    end

  fun fqzEncodeSym (m : fqz_model, rc : CramArith.rc_enc, sym : int) : unit =
    let
      val freqs = #freqs m
      val syms = #syms m
      val n = #n m
      fun find (i, cum) =
        if i >= n then
          failCodec ("CRAM-FQZ-ENC", "FQZComp symbol out of range")
        else if Array.sub (syms, i) = sym then
          (i, cum, Array.sub (freqs, i))
        else
          find (i + 1, cum + Array.sub (freqs, i))
      val (idx, cum, freq) = find (0, 0)
    in
      CramArith.rcEncode (rc, cum, freq, !(#tot m));
      fqzModelUpdate (m, idx)
    end

  fun readArray (v : Word8Vector.vector, startPos : int, n : int) : int array * int =
    let
      val arr = Array.array (n, 0)
      fun fill (idx, count, value) =
        let
          val () =
            if count > 0 andalso value > 255 then
              failCodec ("CRAM-FQZ-TAB", "FQZComp table value out of range")
            else ()
          fun loop (k, i) =
            if k >= count orelse i >= n then i
            else (Array.update (arr, i, value); loop (k + 1, i + 1))
        in
          loop (0, idx)
        end
      fun loop (p, idx, value, lastRun) =
        if idx >= n then (arr, p)
        else
          let val c = byteAt (v, p)
          in
            if c <> lastRun then
              let
                val idx' = fill (idx, c, value)
                val nextVal = if c <> 255 then value + 1 else value
              in
                loop (p + 1, idx', nextVal, c)
              end
            else
              let
                val cnt = byteAt (v, p + 1)
                fun rep (r, i, va) =
                  if r > cnt orelse i >= n then (i, va)
                  else
                    let
                      val i' = fill (i, c, va)
                      val nextVa = if c <> 255 then va + 1 else va
                    in
                      rep (r + 1, i', nextVa)
                    end
                val (idx', value') = rep (0, idx, value)
              in
                loop (p + 2, idx', value', ~1)
              end
          end
    in
      loop (startPos, 0, 0, ~1)
    end

  fun writeArray (buf : ByteBuf.t, runs : int list) : unit =
    let
      fun loop ([], _) = ()
        | loop (r :: rs, lastOpt) =
            case lastOpt of
                SOME last =>
                  if r = last then
                    let
                      fun countMore (xs, cnt) =
                        case xs of
                            (h :: t) =>
                              if h = r andalso cnt < 255 then countMore (t, cnt + 1)
                              else (cnt, xs)
                          | [] => (cnt, [])
                      val (cnt, rem) = countMore (rs, 0)
                    in
                      ByteBuf.pushByte (buf, Word8.fromInt r);
                      ByteBuf.pushByte (buf, Word8.fromInt cnt);
                      loop (rem, NONE)
                    end
                  else
                    (ByteBuf.pushByte (buf, Word8.fromInt r);
                     loop (rs, SOME r))
              | NONE =>
                  (ByteBuf.pushByte (buf, Word8.fromInt r);
                   loop (rs, SOME r))
    in
      loop (runs, NONE)
    end

  type fqz_param = {
    context : int,
    pflags : int,
    maxSym : int,
    qbits : int,
    qshift : int,
    qloc : int,
    sloc : int,
    ploc : int,
    dloc : int,
    qmask : int,
    qmap : int array,
    qtab : int array,
    ptab : int array,
    dtab : int array
  }

  fun readParam (v : Word8Vector.vector, pos : int) : fqz_param * int =
    let
      val cLo = byteAt (v, pos)
      val cHi = byteAt (v, pos + 1)
      val context = cLo + 256 * cHi
      val pflags = byteAt (v, pos + 2)
      val maxSym = byteAt (v, pos + 3)
      val qbs = byteAt (v, pos + 4)
      val qbits = qbs div 16
      val qshift = qbs mod 16
      val qs = byteAt (v, pos + 5)
      val qloc = qs div 16
      val sloc = qs mod 16
      val pd = byteAt (v, pos + 6)
      val ploc = pd div 16
      val dloc = pd mod 16
      val qmask = Word.toInt (Word.<< (0w1, Word.fromInt qbits)) - 1
      val p0 = pos + 7
      val qmap = Array.tabulate (256, fn i => i)
      val p1 =
        if hasFlag (pflags, pflagHaveQmap) then
          let
            fun copyQ i =
              if i >= maxSym then ()
              else (Array.update (qmap, i, byteAt (v, p0 + i)); copyQ (i + 1))
          in
            copyQ 0;
            p0 + maxSym
          end
        else p0
      val (qtab, p2) =
        if hasFlag (pflags, pflagHaveQtab) andalso qbits > 0 then
          readArray (v, p1, 256)
        else
          (Array.tabulate (256, fn i => i), p1)
      val (ptab, p3) =
        if hasFlag (pflags, pflagHavePtab) then
          readArray (v, p2, 1024)
        else
          (Array.array (1024, 0), p2)
      val (dtab, p4) =
        if hasFlag (pflags, pflagHaveDtab) then
          readArray (v, p3, 256)
        else
          (Array.array (256, 0), p3)
    in
      ({
        context = context,
        pflags = pflags,
        maxSym = maxSym,
        qbits = qbits,
        qshift = qshift,
        qloc = qloc,
        sloc = sloc,
        ploc = ploc,
        dloc = dloc,
        qmask = qmask,
        qmap = qmap,
        qtab = qtab,
        ptab = ptab,
        dtab = dtab
      }, p4)
    end

  fun decode (maxOut : int) (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val (usz, p0) = CramVarint.readU7Capped maxOut (v, 0)
      val vers = byteAt (v, p0)
      val () =
        if vers <> 5 then
          failCodec ("CRAM-FQZ-VERS", "unsupported FQZComp version")
        else ()
      val gflags = byteAt (v, p0 + 1)
      val (nParam, p1) =
        if hasFlag (gflags, gflagMultiParam) then
          let val np = byteAt (v, p0 + 2)
          in
            if np <= 0 then failCodec ("CRAM-FQZ-PARAM", "invalid FQZComp parameter count")
            else (np, p0 + 3)
          end
        else (1, p0 + 2)
      val (numSel, stab, p2) =
        if hasFlag (gflags, gflagHaveStab) then
          let
            val ms = byteAt (v, p1)
            val (st, p') = readArray (v, p1 + 1, 256)
          in
            (ms + 1, st, p')
          end
        else
          let
            val ns = if nParam > 1 then nParam else 0
            val st = Array.tabulate (256, fn i => i)
          in
            (ns, st, p1)
          end
      fun readParams (i, p, acc) =
        if i >= nParam then (Vector.fromList (List.rev acc), p)
        else
          let val (pm, p') = readParam (v, p)
          in readParams (i + 1, p', pm :: acc)
          end
      val (params, pRc) = readParams (0, p2, [])
      val () =
        if nParam <= 0 then failCodec ("CRAM-FQZ-PARAM", "no FQZComp parameters") else ()
      val out = Word8Array.array (usz, Word8.fromInt 0)
    in
      if usz = 0 then Word8Array.vector out
      else
        let
          val rc = CramArith.rcNewDec (v, pRc, Word8Vector.length v)
          val mLen = Array.tabulate (4, fn _ => newFqzModel 256)
          val mRev = newFqzModel 2
          val mDup = newFqzModel 2
          val mSel = if numSel > 0 then SOME (newFqzModel numSel) else NONE
          val qualModels : fqz_model option array = Array.array (65536, NONE)
          fun getQualModel (ctx, nSym) =
            case Array.sub (qualModels, ctx) of
                SOME m => m
              | NONE =>
                  let val m = newFqzModel nSym
                  in Array.update (qualModels, ctx, SOME m); m
                  end
          fun decodeU32Le () =
            let
              val b0 = Word32.fromInt (fqzDecodeSym (Array.sub (mLen, 0), rc))
              val b1 = Word32.fromInt (fqzDecodeSym (Array.sub (mLen, 1), rc))
              val b2 = Word32.fromInt (fqzDecodeSym (Array.sub (mLen, 2), rc))
              val b3 = Word32.fromInt (fqzDecodeSym (Array.sub (mLen, 3), rc))
              val w =
                Word32.orb (b0,
                  Word32.orb (Word32.<< (b1, 0w8),
                    Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24))))
            in
              Word32.toInt w
              handle Overflow => failCodec ("CRAM-FQZ-LEN", "FQZComp record length exceeds output size")
            end
          val p0Param = Vector.sub (params, 0)
          val doSel = hasFlag (#pflags p0Param, pflagDoSel)
          val doRev = hasFlag (gflags, gflagDoRev)
          val firstLens = Array.array (nParam, ~1)
          val lastStartRef = ref 0
          val lastLenRef = ref 0
          val maxRecs = IntInf.+ (IntInf.* (IntInf.fromInt usz, IntInf.fromInt 2), IntInf.fromInt 16)
          fun decodeRec (outPos, recIdx) =
            if outPos >= usz then ()
            else if IntInf.> (IntInf.fromInt recIdx, maxRecs) then
              failCodec ("CRAM-FQZ-LEN", "excessive zero-length records in FQZComp")
            else
              let
                val sel =
                  if doSel then
                    case mSel of
                        SOME ms => fqzDecodeSym (ms, rc)
                      | NONE => 0
                  else 0
                val pIdx = Array.sub (stab, sel mod 256)
                val () =
                  if pIdx < 0 orelse pIdx >= nParam then
                    failCodec ("CRAM-FQZ-SEL", "FQZComp selector index out of range")
                  else ()
                val pm = Vector.sub (params, pIdx)
                val pmFixed = hasFlag (#pflags pm, pflagFixedLen)
                val prevFixedLen = Array.sub (firstLens, pIdx)
                val rlen =
                  if prevFixedLen < 0 orelse not pmFixed then
                    let val rl = decodeU32Le ()
                    in if prevFixedLen < 0 then Array.update (firstLens, pIdx, rl) else (); rl
                    end
                  else prevFixedLen
                val () =
                  if rlen < 0 orelse rlen > usz - outPos then
                    failCodec ("CRAM-FQZ-LEN", "FQZComp record length exceeds output size")
                  else if pmFixed andalso rlen = 0 then
                    failCodec ("CRAM-FQZ-LEN", "zero fixed record length in FQZComp")
                  else ()
                val rev = if doRev then fqzDecodeSym (mRev, rc) <> 0 else false
                val isDup =
                  if hasFlag (#pflags pm, pflagDoDedup) then fqzDecodeSym (mDup, rc) <> 0
                  else false
              in
                if isDup then
                  let
                    val ls = !lastStartRef
                    val ll = !lastLenRef
                    val () =
                      if recIdx = 0 orelse rlen <> ll then
                        failCodec ("CRAM-FQZ-DUP", "invalid FQZComp duplicate record")
                      else ()
                    fun copyDup j =
                      if j >= rlen then ()
                      else
                        (Word8Array.update (out, outPos + j, Word8Array.sub (out, ls + j));
                         copyDup (j + 1))
                  in
                    copyDup 0;
                    lastStartRef := outPos;
                    lastLenRef := rlen;
                    decodeRec (outPos + rlen, recIdx + 1)
                  end
                else
                  let
                    val nSym = #maxSym pm + 1
                    val qtab = #qtab pm
                    val ptab = #ptab pm
                    val dtab = #dtab pm
                    val qmap = #qmap pm
                    val haveQmap = hasFlag (#pflags pm, pflagHaveQmap)
                    val qmask = #qmask pm
                    val qshift = Word.fromInt (#qshift pm)
                    val qloc = Word.fromInt (#qloc pm)
                    val ploc = Word.fromInt (#ploc pm)
                    val dloc = Word.fromInt (#dloc pm)
                    val selTerm =
                      Word.toInt (Word.<< (Word.fromInt sel, Word.fromInt (#sloc pm)))
                    val baseCtx = #context pm
                    fun baseLoop (j, qCtx : Word32.word, delta, posRem, prevQ, ctx) =
                      if j >= rlen then ()
                      else
                        let
                          val m = getQualModel (ctx, nSym)
                          val q = fqzDecodeSym (m, rc)
                          val mappedQ =
                            if haveQmap then Array.sub (qmap, q mod 256)
                            else q
                          val destIdx = if rev then outPos + rlen - 1 - j else outPos + j
                          val () = Word8Array.update (out, destIdx, Word8.fromInt mappedQ)
                          val qCtx' =
                            Word32.+ (
                              Word32.<< (qCtx, qshift),
                              Word32.fromInt (Array.sub (qtab, q mod 256)))
                          val qTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.andb (qCtx', Word32.fromInt qmask), qloc),
                              0wxffff : Word32.word))
                          val pTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.fromInt (Array.sub (ptab, Int.min (posRem, 1023))), ploc),
                              0wxffff : Word32.word))
                          val dTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.fromInt (Array.sub (dtab, Int.min (delta, 255))), dloc),
                              0wxffff : Word32.word))
                          val ctx' = (baseCtx + qTerm + pTerm + dTerm + selTerm) mod 65536
                          val delta' = if q <> prevQ then delta + 1 else delta
                        in
                          baseLoop (j + 1, qCtx', delta', posRem - 1, q, ctx')
                        end
                  in
                    baseLoop (0, 0w0 : Word32.word, 0, rlen, 0, baseCtx mod 65536);
                    lastStartRef := outPos;
                    lastLenRef := rlen;
                    decodeRec (outPos + rlen, recIdx + 1)
                  end
              end
        in
          decodeRec (0, 0);
          Word8Array.vector out
        end
    end

  (* Encode quality bytes with FQZComp v5 (`lengths` specifies record lengths). *)
  fun encode ({lengths : int vector, revFlags : bool vector} :
              {lengths : int vector, revFlags : bool vector})
             (quals : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length quals
      val nRec = Vector.length lengths
      fun findMax (i, mx) =
        if i >= n then mx
        else
          let val q = Word8.toInt (Word8Vector.sub (quals, i))
          in findMax (i + 1, if q > mx then q else mx)
          end
      val maxSym = if n = 0 then 0 else Int.min (255, findMax (0, 0))
      val nSym = maxSym + 1
      val fixedLen =
        if nRec <= 1 then false
        else
          let
            val l0 = Vector.sub (lengths, 0)
            fun allEq i =
              if i >= nRec then true
              else if Vector.sub (lengths, i) = l0 then allEq (i + 1)
              else false
          in
            allEq 1
          end
      val hasRev =
        let
          fun check i =
            if i >= Vector.length revFlags then false
            else if Vector.sub (revFlags, i) then true
            else check (i + 1)
        in
          check 0
        end
      val gflags = if hasRev then gflagDoRev else 0
      val pflags = pflagDoDedup + pflagHavePtab + pflagHaveDtab + (if fixedLen then pflagFixedLen else 0)
      val qbits = 6
      val qshift = 6
      val qloc = 0
      val sloc = 9
      val ploc = 12
      val dloc = 14
      val qmask = 63
      (* ptab: 1024 entries: [0]*8, [1]*24, [2]*40, [3]*952 -> runs [8, 24, 40, 255, 255, 255, 187] *)
      val ptabRuns = [8, 24, 40, 255, 255, 255, 187]
      val ptab = Array.tabulate (1024, fn i =>
        if i < 8 then 0 else if i < 32 then 1 else if i < 72 then 2 else 3)
      (* dtab: 256 entries: [0]*8, [1]*24, [2]*40, [3]*184 -> runs [8, 24, 40, 184] *)
      val dtabRuns = [8, 24, 40, 184]
      val dtab = Array.tabulate (256, fn i =>
        if i < 8 then 0 else if i < 32 then 1 else if i < 72 then 2 else 3)
      val out = ByteBuf.new (64 + n)
      val () = CramVarint.writeU7 (out, n)
      val () = ByteBuf.pushByte (out, Word8.fromInt 5)
      val () = ByteBuf.pushByte (out, Word8.fromInt gflags)
      val () = ByteBuf.pushByte (out, Word8.fromInt 0)
      val () = ByteBuf.pushByte (out, Word8.fromInt 0)
      val () = ByteBuf.pushByte (out, Word8.fromInt pflags)
      val () = ByteBuf.pushByte (out, Word8.fromInt maxSym)
      val () = ByteBuf.pushByte (out, Word8.fromInt (qbits * 16 + qshift))
      val () = ByteBuf.pushByte (out, Word8.fromInt (qloc * 16 + sloc))
      val () = ByteBuf.pushByte (out, Word8.fromInt (ploc * 16 + dloc))
      val () = writeArray (out, ptabRuns)
      val () = writeArray (out, dtabRuns)
    in
      if n = 0 then ByteBuf.toVector out
      else
        let
          val rc = CramArith.rcNewEnc (64 + n)
          val mLen = Array.tabulate (4, fn _ => newFqzModel 256)
          val mRev = newFqzModel 2
          val mDup = newFqzModel 2
          val qualModels : fqz_model option array = Array.array (65536, NONE)
          fun getQualModel ctx =
            case Array.sub (qualModels, ctx) of
                SOME m => m
              | NONE =>
                  let val m = newFqzModel nSym
                  in Array.update (qualModels, ctx, SOME m); m
                  end
          fun encodeU32Le x =
            (fqzEncodeSym (Array.sub (mLen, 0), rc, x mod 256);
             fqzEncodeSym (Array.sub (mLen, 1), rc, (x div 256) mod 256);
             fqzEncodeSym (Array.sub (mLen, 2), rc, (x div 65536) mod 256);
             fqzEncodeSym (Array.sub (mLen, 3), rc, (x div 16777216) mod 256))
          fun isDupRec (off1, len1, off2, len2) =
            if len1 <> len2 then false
            else
              let
                fun eq i =
                  if i >= len1 then true
                  else if Word8Vector.sub (quals, off1 + i) = Word8Vector.sub (quals, off2 + i) then
                    eq (i + 1)
                  else false
              in
                eq 0
              end
          fun encRecs (recIdx, off, prevOff, prevLen) =
            if recIdx >= nRec then ()
            else
              let
                val rlen = Vector.sub (lengths, recIdx)
                val () = if recIdx = 0 orelse not fixedLen then encodeU32Le rlen else ()
                val rev = if hasRev andalso recIdx < Vector.length revFlags then Vector.sub (revFlags, recIdx) else false
                val () = if hasRev then fqzEncodeSym (mRev, rc, if rev then 1 else 0) else ()
                val dup = recIdx > 0 andalso isDupRec (prevOff, prevLen, off, rlen)
                val () = fqzEncodeSym (mDup, rc, if dup then 1 else 0)
              in
                if dup then
                  encRecs (recIdx + 1, off + rlen, off, rlen)
                else
                  let
                    fun baseLoop (j, qCtx : Word32.word, delta, posRem, prevQ, ctx) =
                      if j >= rlen then ()
                      else
                        let
                          val srcIdx = if rev then off + rlen - 1 - j else off + j
                          val q = Word8.toInt (Word8Vector.sub (quals, srcIdx))
                          val m = getQualModel ctx
                          val () = fqzEncodeSym (m, rc, q)
                          val qCtx' =
                            Word32.+ (
                              Word32.<< (qCtx, Word.fromInt qshift),
                              Word32.fromInt q)
                          val qTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.andb (qCtx', Word32.fromInt qmask), Word.fromInt qloc),
                              0wxffff : Word32.word))
                          val pTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.fromInt (Array.sub (ptab, Int.min (posRem, 1023))), Word.fromInt ploc),
                              0wxffff : Word32.word))
                          val dTerm =
                            Word32.toInt (Word32.andb (
                              Word32.<< (Word32.fromInt (Array.sub (dtab, Int.min (delta, 255))), Word.fromInt dloc),
                              0wxffff : Word32.word))
                          val ctx' = (qTerm + pTerm + dTerm) mod 65536
                          val delta' = if q <> prevQ then delta + 1 else delta
                        in
                          baseLoop (j + 1, qCtx', delta', posRem - 1, q, ctx')
                        end
                  in
                    baseLoop (0, 0w0 : Word32.word, 0, rlen, 0, 0);
                    encRecs (recIdx + 1, off + rlen, off, rlen)
                  end
              end
        in
          encRecs (0, 0, 0, 0);
          ByteBuf.pushBytes (out, CramArith.rcFinish rc);
          ByteBuf.toVector out
        end
    end
end
