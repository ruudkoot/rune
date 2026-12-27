(* Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`)
   context-modeling compression and bounded decompression
   (docs/plans/lib/7zip.md, M4).

   Implements: PPMD *)
structure Ppmd :> PPMD =
struct
  type params = {
    order : int,
    memSize : int
  }

  val defaultParams : params = {
    order = 6,
    memSize = 4194304
  }

  val defaultMaxMemBytes = 67108864

  type decode_options = {
    params : params,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    maxMemBytes : int option
  }

  fun fail (code, msg) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = 0}

  val minOrder = 2
  val maxOrderLimit = 64
  val minMemSize = 2048
  val maxMemSize = 2147483647
  val emptyStamp = 0xFFFF
  val unitSize = 12
  val numIndexes = 38
  val maxFreq = 124
  val kTopValue : Word32.word = 0wx01000000
  val binScale = 16384 (* 1 << 14 *)
  val periodBits = 7

  fun validateParams ({order, memSize} : params, maxMemOpt : int option) : unit =
    let
      val () =
        if order < minOrder orelse order > maxOrderLimit then
          fail ("PPMD-HEADER", "PPMd7 order must be between 2 and 64")
        else ()
      val () =
        if memSize < minMemSize then
          fail ("PPMD-HEADER", "PPMd7 memSize must be at least 2048 bytes")
        else ()
      val () =
        case maxMemOpt of
          SOME cap =>
            if cap < 0 then
              fail ("INVALID-LIMIT", "negative PPMd7 maxMemBytes cap")
            else if memSize > cap then
              fail ("PPMD-MEM-LIMIT", "PPMd7 memSize exceeds maxMemBytes cap")
            else ()
        | NONE => ()
      val () =
        if memSize > maxMemSize then
          fail ("PPMD-HEADER", "PPMd7 memSize exceeds maximum 2147483647 bytes")
        else ()
    in () end

  fun encodeProps5 (p : params) : Word8Vector.vector =
    let
      val () = validateParams (p, NONE)
      val b = ByteBuf.new 5
    in
      ByteBuf.pushIntByte (b, #order p);
      ByteBuf.pushU32LE (b, Word32.fromInt (#memSize p));
      ByteBuf.toVector b
    end

  fun decodeProps5 (v : Word8Vector.vector) : params =
    if Word8Vector.length v <> 5 then
      fail ("PPMD-HEADER", "PPMd7 property block must be 5 bytes")
    else
      let
        val order = Word8.toInt (Word8Vector.sub (v, 0))
        val rawMem = Word32.toLargeInt (Binary.getU32LE (v, 1))
        val () =
          if order < minOrder orelse order > maxOrderLimit then
            fail ("PPMD-HEADER", "PPMd7 order out of range (2..64)")
          else ()
        val maxAllowedInf =
          let val lim31 = IntInf.fromInt maxMemSize
          in
            case Int.maxInt of
              SOME m => IntInf.min (lim31, IntInf.fromInt m)
            | NONE => lim31
          end
        val memSize =
          if IntInf.< (rawMem, IntInf.fromInt minMemSize) then
            fail ("PPMD-HEADER", "PPMd7 memSize < 2048")
          else if IntInf.> (rawMem, maxAllowedInf) then
            fail ("PPMD-HEADER", "PPMd7 memSize exceeds maximum 2147483647 bytes")
          else IntInf.toInt rawMem
      in {order = order, memSize = memSize} end

  fun defaultDecodeOptions (p : params, expectedSize : IntInf.int) : decode_options = {
    params = p,
    expectedSize = expectedSize,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxMemBytes = SOME defaultMaxMemBytes
  }

  (* ---- Static Lookup Tables ---- *)

  val kInitBinEsc : int vector = Vector.fromList [
    0x3CDD, 0x1F3F, 0x59BF, 0x48F3, 0x64A1, 0x5ABC, 0x6632, 0x6051
  ]

  val kExpEscape : int vector = Vector.fromList [
    25, 14, 9, 7, 5, 5, 4, 4, 4, 3, 3, 3, 2, 2, 2, 2
  ]

  val (indx2Units, units2Indx) : int vector * int vector =
    let
      val i2u = Array.array (numIndexes, 0)
      val u2i = Array.array (128, 0)
      fun build (i, k) =
        if i >= numIndexes then ()
        else
          let
            val step = if i >= 12 then 4 else (i div 4) + 1
            fun rep (0, kk) = kk
              | rep (s, kk) = (Array.update (u2i, kk, i); rep (s - 1, kk + 1))
            val k' = rep (step, k)
          in Array.update (i2u, i, k'); build (i + 1, k') end
      val () = build (0, 0)
    in (Array.vector i2u, Array.vector u2i) end

  val ns2BSIndx : int vector =
    Vector.tabulate (256, fn i => if i = 0 then 0 else if i = 1 then 2 else if i < 11 then 4 else 6)

  val ns2Indx : int vector =
    let
      val a = Array.array (256, 0)
      val () = (Array.update (a, 0, 0); Array.update (a, 1, 1); Array.update (a, 2, 2))
      fun lp (i, m, k) =
        if i >= 256 then ()
        else
          (Array.update (a, i, m);
           if k - 1 = 0 then lp (i + 1, m + 1, m - 1) else lp (i + 1, m, k - 1))
      val () = lp (3, 3, 1)
    in Array.vector a end

  val hb2Flag : int vector =
    Vector.tabulate (256, fn i => if i < 0x40 then 0 else 8)

  (* ---- Arena-Backed PPMd7 Model State (12-byte units, 100% bounds-checked) ---- *)

  type model = {
    base : Word8Array.array,
    size : int,
    alignOffset : int,
    maxOrder : int,
    text : int ref,
    unitsStart : int ref,
    loUnit : int ref,
    hiUnit : int ref,
    glueCount : int ref,
    freeList : int array,
    minContext : int ref,
    maxContext : int ref,
    foundState : int ref,
    orderFall : int ref,
    initEsc : int ref,
    prevSuccess : int ref,
    hiBitsFlag : int ref,
    runLength : int ref,
    initRL : int ref,
    binSumm : int array,  (* 128 * 64 *)
    seeSumm : int array,  (* 25 * 16 + 1 (index 400 = dummy) *)
    seeShift : int array,
    seeCount : int array,
    charMask : int array, (* 256: ~1 = unmasked, 0 = masked *)
    psArr : int array,    (* 256 scratch *)
    succPs : int array,   (* 64 scratch for createSuccessors *)
    tmpState : Word8Array.array (* 6-byte scratch for rescale *)
  }

  val dummySeeIdx = 400

  fun getU8 (m : model, off : int) : int = Binary.getU8Arr (#base m, off)
  fun setU8 (m : model, off : int, v : int) : unit = Word8Array.update (#base m, off, Word8.fromInt (v mod 256))

  fun getU16 (m : model, off : int) : int = Binary.getU16LEArr (#base m, off)

  fun setU16 (m : model, off : int, v : int) : unit =
    Binary.setU16LE (#base m, off, v)

  fun getU32 (m : model, off : int) : int = Word32.toInt (Binary.getU32LEArr (#base m, off))

  fun setU32 (m : model, off : int, v : int) : unit =
    Binary.setU32LE (#base m, off, Word32.fromInt v)

  (* Context layout (12 bytes): +0 numStats(u16), +2 summFreq(u16), +4 stats(u32), +8 suffix(u32)
     OneState layout at ctx+2 (6 bytes): +0 symbol(u8), +1 freq(u8), +2 succLo(u16), +4 succHi(u16)
     Node layout (12 bytes): +0 stamp(u16), +2 nu(u16), +4 next(u32), +8 prev(u32) *)
  fun ctxNumStats (m, c) = getU16 (m, c)
  fun setCtxNumStats (m, c, v) = setU16 (m, c, v)
  fun ctxSummFreq (m, c) = getU16 (m, c + 2)
  fun setCtxSummFreq (m, c, v) = setU16 (m, c + 2, v)
  fun ctxStats (m, c) = getU32 (m, c + 4)
  fun setCtxStats (m, c, v) = setU32 (m, c + 4, v)
  fun ctxSuffix (m, c) = getU32 (m, c + 8)
  fun setCtxSuffix (m, c, v) = setU32 (m, c + 8, v)
  fun ctxOneState c = c + 2

  fun stSymbol (m, s) = getU8 (m, s)
  fun setStSymbol (m, s, v) = setU8 (m, s, v)
  fun stFreq (m, s) = getU8 (m, s + 1)
  fun setStFreq (m, s, v) = setU8 (m, s + 1, v)
  fun stSucc (m, s) = getU16 (m, s + 2) + getU16 (m, s + 4) * 65536
  fun setStSucc (m, s, v) = (setU16 (m, s + 2, v mod 65536); setU16 (m, s + 4, v div 65536))

  fun copyState (m, dst, src) =
    let val b = #base m
        fun lp i = if i >= 6 then () else (Word8Array.update (b, dst + i, Word8Array.sub (b, src + i)); lp (i + 1))
    in lp 0 end

  fun swapStates (m, a, b) =
    let val arr = #base m
        fun lp i =
          if i >= 6 then ()
          else
            let val va = Word8Array.sub (arr, a + i)
                val vb = Word8Array.sub (arr, b + i)
            in Word8Array.update (arr, a + i, vb); Word8Array.update (arr, b + i, va); lp (i + 1) end
    in lp 0 end

  fun copyUnits (m, dst, src, numUnits) =
    let val arr = #base m
        val n = numUnits * unitSize
        fun lp i = if i >= n then () else (Word8Array.update (arr, dst + i, Word8Array.sub (arr, src + i)); lp (i + 1))
    in lp 0 end

  fun i2u idx = Vector.sub (indx2Units, idx)
  fun u2i nu = Vector.sub (units2Indx, nu - 1)

  fun insertNode (m : model, node : int, idx : int) =
    (setU32 (m, node, Array.sub (#freeList m, idx));
     Array.update (#freeList m, idx, node))

  fun removeNode (m : model, idx : int) : int =
    let val node = Array.sub (#freeList m, idx)
    in Array.update (#freeList m, idx, getU32 (m, node)); node end

  fun splitBlock (m : model, ptr0 : int, oldIdx : int, newIdx : int) =
    let
      val nu = i2u oldIdx - i2u newIdx
      val ptr = ptr0 + i2u newIdx * unitSize
      val i0 = u2i nu
    in
      if i2u i0 <> nu then
        let val i1 = i0 - 1
            val k = i2u i1
        in
          insertNode (m, ptr + k * unitSize, nu - k - 1);
          insertNode (m, ptr, i1)
        end
      else insertNode (m, ptr, i0)
    end

  fun glueFreeBlocks (m : model) =
    let
      val head = #alignOffset m + #size m
      val nR = ref head
      val () = #glueCount m := 255
      fun buildLists i =
        if i >= numIndexes then ()
        else
          let
            val nu = i2u i
            fun walk next =
              if next = 0 then ()
              else
                let val nxt2 = getU32 (m, next)
                    val curN = !nR
                in
                  setU32 (m, next + 4, curN);     (* node->Next = n *)
                  setU32 (m, curN + 8, next);     (* NODE(n)->Prev = next *)
                  nR := next;
                  setU16 (m, next, emptyStamp);   (* node->Stamp = EMPTY_NODE *)
                  setU16 (m, next + 2, nu);       (* node->NU = nu *)
                  walk nxt2
                end
            val first = Array.sub (#freeList m, i)
          in
            Array.update (#freeList m, i, 0);
            walk first;
            buildLists (i + 1)
          end
      val () = buildLists 0
      val n0 = !nR
      val () =
        (setU16 (m, head, 0);
         setU32 (m, head + 4, n0);
         setU32 (m, n0 + 8, head);
         if !(#loUnit m) <> !(#hiUnit m) then setU16 (m, !(#loUnit m), 0) else ())

      fun glueLoop n =
        if n = head then ()
        else
          let
            fun merge nu =
              let
                val node2 = n + nu * unitSize
                val nu2 = nu + getU16 (m, node2 + 2)
              in
                if getU16 (m, node2) <> emptyStamp orelse nu2 >= 0x10000 then ()
                else
                  let val prev2 = getU32 (m, node2 + 8)
                      val next2 = getU32 (m, node2 + 4)
                  in
                    setU32 (m, prev2 + 4, next2);
                    setU32 (m, next2 + 8, prev2);
                    setU16 (m, n + 2, nu2);
                    merge nu2
                  end
              end
          in
            merge (getU16 (m, n + 2));
            glueLoop (getU32 (m, n + 4))
          end
      val () = glueLoop n0

      fun refill n =
        if n = head then ()
        else
          let
            val next = getU32 (m, n + 4)
            fun chunk (cur, nu) =
              if nu > 128 then
                (insertNode (m, cur, numIndexes - 1);
                 chunk (cur + 128 * unitSize, nu - 128))
              else
                let val i0 = u2i nu
                in
                  if i2u i0 <> nu then
                    let val i1 = i0 - 1
                        val k = i2u i1
                    in insertNode (m, cur + k * unitSize, nu - k - 1); insertNode (m, cur, i1) end
                  else insertNode (m, cur, i0)
                end
          in chunk (n, getU16 (m, n + 2)); refill next end
    in refill (getU32 (m, head + 4)) end

  fun allocUnitsRare (m : model, idx : int) : int =
    let
      val () = if !(#glueCount m) = 0 then glueFreeBlocks m else ()
    in
      if Array.sub (#freeList m, idx) <> 0 then removeNode (m, idx)
      else
        let
          fun find i =
            if i >= numIndexes then
              let val numBytes = i2u idx * unitSize
              in
                #glueCount m := !(#glueCount m) - 1;
                if !(#unitsStart m) - !(#text m) > numBytes then
                  (#unitsStart m := !(#unitsStart m) - numBytes; !(#unitsStart m))
                else 0
              end
            else if Array.sub (#freeList m, i) <> 0 then
              let val ret = removeNode (m, i)
              in splitBlock (m, ret, i, idx); ret end
            else find (i + 1)
        in find (idx + 1) end
    end

  fun allocUnits (m : model, idx : int) : int =
    if Array.sub (#freeList m, idx) <> 0 then removeNode (m, idx)
    else
      let val numBytes = i2u idx * unitSize
      in
        if numBytes <= !(#hiUnit m) - !(#loUnit m) then
          let val ret = !(#loUnit m)
          in #loUnit m := ret + numBytes; ret end
        else allocUnitsRare (m, idx)
      end

  fun shrinkUnits (m : model, oldPtr : int, oldNU : int, newNU : int) : int =
    let val i0 = u2i oldNU
        val i1 = u2i newNU
    in
      if i0 = i1 then oldPtr
      else if Array.sub (#freeList m, i1) <> 0 then
        let val ptr = removeNode (m, i1)
        in copyUnits (m, ptr, oldPtr, newNU); insertNode (m, oldPtr, i0); ptr end
      else (splitBlock (m, oldPtr, i0, i1); oldPtr)
    end

  fun restartModel (m : model) : unit =
    let
      fun clrFl i = if i >= numIndexes then () else (Array.update (#freeList m, i, 0); clrFl (i + 1))
      val () = clrFl 0
      val txt = #alignOffset m
      val hi = txt + #size m
      val uStart = hi - ((#size m div 8) div unitSize) * 7 * unitSize
      val () =
        (#text m := txt;
         #hiUnit m := hi;
         #loUnit m := uStart;
         #unitsStart m := uStart;
         #glueCount m := 0;
         #orderFall m := #maxOrder m;
         let val rl = ~(Int.min (#maxOrder m, 12)) - 1
         in #runLength m := rl; #initRL m := rl end;
         #prevSuccess m := 0)
      val ctx = hi - unitSize
      val () = #hiUnit m := ctx
      val () = (#minContext m := ctx; #maxContext m := ctx)
      val () = (setCtxSuffix (m, ctx, 0); setCtxNumStats (m, ctx, 256); setCtxSummFreq (m, ctx, 257))
      val fs = !(#loUnit m)
      val () = (#foundState m := fs; #loUnit m := fs + 128 * unitSize; setCtxStats (m, ctx, fs))
      fun init256 i =
        if i >= 256 then ()
        else
          let val s = fs + i * 6
          in setStSymbol (m, s, i); setStFreq (m, s, 1); setStSucc (m, s, 0); init256 (i + 1) end
      val () = init256 0
      fun initBin i =
        if i >= 128 then ()
        else
          let
            fun lpK k =
              if k >= 8 then ()
              else
                let val v = binScale - (Vector.sub (kInitBinEsc, k) div (i + 2))
                    fun lpM mm = if mm >= 64 then () else (Array.update (#binSumm m, i * 64 + k + mm, v); lpM (mm + 8))
                in lpM 0; lpK (k + 1) end
          in lpK 0; initBin (i + 1) end
      val () = initBin 0
      fun initSee i =
        if i >= 25 then ()
        else
          let
            fun lpK k =
              if k >= 16 then ()
              else
                let val idx = i * 16 + k
                    val sh = periodBits - 4
                in
                  Array.update (#seeShift m, idx, sh);
                  Array.update (#seeSumm m, idx, ((5 * i + 10) * 8) mod 65536);
                  Array.update (#seeCount m, idx, 4);
                  lpK (k + 1)
                end
          in lpK 0; initSee (i + 1) end
    in initSee 0 end

  fun newModel ({order, memSize} : params) : model =
    let
      val alignOff = 4 - (memSize mod 4)
      val m : model = {
        base = Word8Array.array (alignOff + memSize + unitSize, 0w0),
        size = memSize,
        alignOffset = alignOff,
        maxOrder = order,
        text = ref 0,
        unitsStart = ref 0,
        loUnit = ref 0,
        hiUnit = ref 0,
        glueCount = ref 0,
        freeList = Array.array (numIndexes, 0),
        minContext = ref 0,
        maxContext = ref 0,
        foundState = ref 0,
        orderFall = ref order,
        initEsc = ref 0,
        prevSuccess = ref 0,
        hiBitsFlag = ref 0,
        runLength = ref 0,
        initRL = ref 0,
        binSumm = Array.array (128 * 64, 0),
        seeSumm = Array.array (401, 0),
        seeShift = Array.array (401, periodBits),
        seeCount = Array.array (401, 64),
        charMask = Array.array (256, ~1),
        psArr = Array.array (256, 0),
        succPs = Array.array (maxOrderLimit, 0),
        tmpState = Word8Array.array (6, 0w0)
      }
      val () = restartModel m
      val () = (Array.update (#seeShift m, dummySeeIdx, periodBits);
                Array.update (#seeSumm m, dummySeeIdx, 0);
                Array.update (#seeCount m, dummySeeIdx, 64))
    in m end

  fun getBinSummIdx (m : model) : int =
    let
      val mc = !(#minContext m)
      val os = ctxOneState mc
      val hb = Vector.sub (hb2Flag, stSymbol (m, !(#foundState m)))
      val () = #hiBitsFlag m := hb
      val sufNs = ctxNumStats (m, ctxSuffix (m, mc))
      val rlBit = if !(#runLength m) < 0 then 32 else 0
      val row = stFreq (m, os) - 1
      val col = !(#prevSuccess m) + Vector.sub (ns2BSIndx, sufNs - 1) + hb +
                2 * Vector.sub (hb2Flag, stSymbol (m, os)) + rlBit
    in row * 64 + col end

  fun getMean (prob : int) : int = (prob + 32) div 128

  fun createSuccessors (m : model, skip : bool) : int =
    let
      val ps = #succPs m
      val numPs = ref 0
      val fs = !(#foundState m)
      val fsSym = stSymbol (m, fs)
      val upBranch = stSucc (m, fs)
      val () = if not skip then (Array.update (ps, 0, fs); numPs := 1) else ()

      fun walkUp c =
        let val suf = ctxSuffix (m, c)
        in
          if suf = 0 then (c, false)
          else
            let
              val s =
                if ctxNumStats (m, suf) <> 1 then
                  let fun find st = if stSymbol (m, st) = fsSym then st else find (st + 6)
                  in find (ctxStats (m, suf)) end
                else ctxOneState suf
              val succ = stSucc (m, s)
            in
              if succ <> upBranch then (succ, !numPs = 0)
              else (Array.update (ps, !numPs, s); numPs := !numPs + 1; walkUp suf)
            end
        end

      val (c0, earlyRet) = walkUp (!(#minContext m))
    in
      if earlyRet then c0
      else
        let
          val upSym = getU8 (m, upBranch)
          val upSucc = upBranch + 1
          val upFreq =
            if ctxNumStats (m, c0) = 1 then stFreq (m, ctxOneState c0)
            else
              let
                fun find st = if stSymbol (m, st) = upSym then st else find (st + 6)
                val s = find (ctxStats (m, c0))
                val cf = stFreq (m, s) - 1
                val s0 = ctxSummFreq (m, c0) - ctxNumStats (m, c0) - cf
              in
                if 2 * cf <= s0 then 1 + (if 5 * cf > s0 then 1 else 0)
                else 1 + ((2 * cf + 3 * s0 - 1) div (2 * s0))
              end
          fun buildChild c =
            if !numPs = 0 then c
            else
              let
                val c1 =
                  if !(#hiUnit m) <> !(#loUnit m) then (#hiUnit m := !(#hiUnit m) - unitSize; !(#hiUnit m))
                  else if Array.sub (#freeList m, 0) <> 0 then removeNode (m, 0)
                  else allocUnitsRare (m, 0)
              in
                if c1 = 0 then 0
                else
                  let
                    val () = setCtxNumStats (m, c1, 1)
                    val os = ctxOneState c1
                    val () = (setStSymbol (m, os, upSym); setStFreq (m, os, upFreq); setStSucc (m, os, upSucc))
                    val () = setCtxSuffix (m, c1, c)
                    val () = numPs := !numPs - 1
                    val () = setStSucc (m, Array.sub (ps, !numPs), c1)
                  in buildChild c1 end
              end
        in buildChild c0 end
    end

  fun updateModel (m : model) : unit =
    let
      val fs = !(#foundState m)
      val fSucc0 = stSucc (m, fs)
      val mc = !(#minContext m)
      val () =
        if stFreq (m, fs) < maxFreq div 4 andalso ctxSuffix (m, mc) <> 0 then
          let val c = ctxSuffix (m, mc)
          in
            if ctxNumStats (m, c) = 1 then
              let val s = ctxOneState c
                  val f = stFreq (m, s)
              in if f < 32 then setStFreq (m, s, f + 1) else () end
            else
              let
                val fsSym = stSymbol (m, fs)
                val s0 = ctxStats (m, c)
                val s =
                  if stSymbol (m, s0) = fsSym then s0
                  else
                    let fun find st = if stSymbol (m, st) = fsSym then st else find (st + 6)
                        val found = find (s0 + 6)
                    in
                      if stFreq (m, found) >= stFreq (m, found - 6) then
                        (swapStates (m, found, found - 6); found - 6)
                      else found
                    end
                val f = stFreq (m, s)
              in
                if f < maxFreq - 9 then
                  (setStFreq (m, s, f + 2); setCtxSummFreq (m, c, ctxSummFreq (m, c) + 2))
                else ()
              end
          end
        else ()
    in
      if !(#orderFall m) = 0 then
        let val cs = createSuccessors (m, true)
        in
          if cs = 0 then restartModel m
          else (#minContext m := cs; #maxContext m := cs; setStSucc (m, fs, cs))
        end
      else
        let
          val t0 = !(#text m)
          val () = setU8 (m, t0, stSymbol (m, fs))
          val t1 = t0 + 1
          val () = #text m := t1
        in
          if t1 >= !(#unitsStart m) then restartModel m
          else
            let
              val (ok, succ, fSucc) =
                if fSucc0 <> 0 then
                  let
                    val (ok1, fs1) =
                      if fSucc0 <= t1 then
                        let val cs = createSuccessors (m, false)
                        in if cs = 0 then (false, 0) else (true, cs) end
                      else (true, fSucc0)
                  in
                    if not ok1 then (false, 0, 0)
                    else
                      let val of1 = !(#orderFall m) - 1
                          val () = #orderFall m := of1
                      in
                        if of1 = 0 then
                          (if !(#maxContext m) <> !(#minContext m) then #text m := !(#text m) - 1 else ();
                           (true, fs1, fs1))
                        else (true, t1, fs1)
                      end
                  end
                else (setStSucc (m, fs, t1); (true, t1, mc))
            in
              if not ok then restartModel m
              else
                let
                  val ns = ctxNumStats (m, mc)
                  val s0 = ctxSummFreq (m, mc) - ns - (stFreq (m, fs) - 1)
                  val fsFreq = stFreq (m, fs)
                  val fsSym = stSymbol (m, fs)
                  fun walkMax c =
                    if c = mc then (#maxContext m := fSucc; #minContext m := fSucc)
                    else
                      let
                        val ns1 = ctxNumStats (m, c)
                        val allocOk =
                          if ns1 <> 1 then
                            let
                              val okExp =
                                if ns1 mod 2 = 0 then
                                  let val oldNU = ns1 div 2
                                      val i = u2i oldNU
                                  in
                                    if i <> u2i (oldNU + 1) then
                                      let val ptr = allocUnits (m, i + 1)
                                      in
                                        if ptr = 0 then false
                                        else
                                          let val oldPtr = ctxStats (m, c)
                                          in copyUnits (m, ptr, oldPtr, oldNU); insertNode (m, oldPtr, i); setCtxStats (m, c, ptr); true end
                                      end
                                    else true
                                  end
                                else true
                            in
                              if okExp then
                                let
                                  val sf0 = ctxSummFreq (m, c)
                                  val a1 = if 2 * ns1 < ns then 1 else 0
                                  val a2 = if 4 * ns1 <= ns andalso sf0 <= 8 * ns1 then 2 else 0
                                in setCtxSummFreq (m, c, sf0 + a1 + a2); true end
                              else false
                            end
                          else
                            let val sPtr = allocUnits (m, 0)
                            in
                              if sPtr = 0 then false
                              else
                                let
                                  val () = copyState (m, sPtr, ctxOneState c)
                                  val () = setCtxStats (m, c, sPtr)
                                  val f0 = stFreq (m, sPtr)
                                  val f1 = if f0 < maxFreq div 4 - 1 then f0 * 2 else maxFreq - 4
                                  val () = setStFreq (m, sPtr, f1)
                                  val () = setCtxSummFreq (m, c, f1 + !(#initEsc m) + (if ns > 3 then 1 else 0))
                                in true end
                            end
                      in
                        if not allocOk then restartModel m
                        else
                          let
                            val curSf = ctxSummFreq (m, c)
                            val cf0 = 2 * fsFreq * (curSf + 6)
                            val sf = s0 + curSf
                            val cf =
                              if cf0 < 6 * sf then
                                (setCtxSummFreq (m, c, curSf + 3);
                                 1 + (if cf0 > sf then 1 else 0) + (if cf0 >= 4 * sf then 1 else 0))
                              else
                                let val c2 = 4 + (if cf0 >= 9 * sf then 1 else 0) + (if cf0 >= 12 * sf then 1 else 0) + (if cf0 >= 15 * sf then 1 else 0)
                                in setCtxSummFreq (m, c, curSf + c2); c2 end
                            val sNew = ctxStats (m, c) + ns1 * 6
                          in
                            setStSucc (m, sNew, succ);
                            setStSymbol (m, sNew, fsSym);
                            setStFreq (m, sNew, cf);
                            setCtxNumStats (m, c, ns1 + 1);
                            walkMax (ctxSuffix (m, c))
                          end
                      end
                in walkMax (!(#maxContext m)) end
            end
        end
    end

  fun rescale (m : model) : unit =
    let
      val mc = !(#minContext m)
      val stats = ctxStats (m, mc)
      val fs = !(#foundState m)
      val tmpArr = #tmpState m
      val baseArr = #base m
      val () =
        let fun cp i = if i >= 6 then () else (Word8Array.update (tmpArr, i, Word8Array.sub (baseArr, fs + i)); cp (i + 1))
        in cp 0 end
      fun shiftDown s = if s = stats then () else (copyState (m, s, s - 6); shiftDown (s - 6))
      val () = shiftDown fs
      val () = let fun lp i = if i >= 6 then () else (Word8Array.update (baseArr, stats + i, Word8Array.sub (tmpArr, i)); lp (i + 1)) in lp 0 end
      val escFreq0 = ctxSummFreq (m, mc) - stFreq (m, stats)
      val f0 = stFreq (m, stats) + 4
      val adder = if !(#orderFall m) <> 0 then 1 else 0
      val f1 = (f0 + adder) div 2
      val () = setStFreq (m, stats, f1)
      val sumFreqR = ref f1
      val escFreqR = ref escFreq0
      val ns = ctxNumStats (m, mc)
      fun sortLoop (s, rem) =
        if rem = 0 then s
        else
          let
            val s' = s + 6
            val sf = stFreq (m, s')
            val () = escFreqR := !escFreqR - sf
            val sf' = (sf + adder) div 2
            val () = setStFreq (m, s', sf')
            val () = sumFreqR := !sumFreqR + sf'
            val () =
              if sf' > stFreq (m, s' - 6) then
                let
                  val () =
                    let fun cp i = if i >= 6 then () else (Word8Array.update (tmpArr, i, Word8Array.sub (baseArr, s' + i)); cp (i + 1))
                    in cp 0 end
                  fun ins cur =
                    if cur = stats orelse sf' <= stFreq (m, cur - 6) then
                      let fun lp i = if i >= 6 then () else (Word8Array.update (baseArr, cur + i, Word8Array.sub (tmpArr, i)); lp (i + 1)) in lp 0 end
                    else (copyState (m, cur, cur - 6); ins (cur - 6))
                in ins s' end
              else ()
          in sortLoop (s', rem - 1) end
      val lastS = sortLoop (stats, ns - 1)
    in
      if stFreq (m, lastS) = 0 then
        let
          fun countZeros (s, cnt) = if stFreq (m, s) = 0 then countZeros (s - 6, cnt + 1) else cnt
          val zCnt = countZeros (lastS, 0)
          val () = escFreqR := !escFreqR + zCnt
          val newNs = ns - zCnt
          val () = setCtxNumStats (m, mc, newNs)
        in
          if newNs = 1 then
            let
              val tSym = stSymbol (m, stats)
              val tSucc = stSucc (m, stats)
              fun halve (fr, ef) =
                let val fr' = fr - (fr div 2)
                    val ef' = ef div 2
                in if ef' > 1 then halve (fr', ef') else fr' end
              val finalF = halve (stFreq (m, stats), !escFreqR)
              val () = insertNode (m, stats, u2i ((ns + 1) div 2))
              val os = ctxOneState mc
            in
              setStSymbol (m, os, tSym);
              setStFreq (m, os, finalF);
              setStSucc (m, os, tSucc);
              #foundState m := os
            end
          else
            let
              val n0 = (ns + 1) div 2
              val n1 = (newNs + 1) div 2
              val () = if n0 <> n1 then setCtxStats (m, mc, shrinkUnits (m, stats, n0, n1)) else ()
              val ef = !escFreqR
            in
              setCtxSummFreq (m, mc, !sumFreqR + ef - (ef div 2));
              #foundState m := ctxStats (m, mc)
            end
        end
      else
        let val ef = !escFreqR
        in
          setCtxSummFreq (m, mc, !sumFreqR + ef - (ef div 2));
          #foundState m := stats
        end
    end

  fun makeEscFreq (m : model, numMasked : int) : int * int =
    let
      val mc = !(#minContext m)
      val ns = ctxNumStats (m, mc)
      val nonMasked = ns - numMasked
    in
      if ns <> 256 then
        let
          val sufNs = ctxNumStats (m, ctxSuffix (m, mc))
          val row = Vector.sub (ns2Indx, nonMasked - 1)
          val col =
            (if nonMasked < sufNs - ns then 1 else 0) +
            (if ctxSummFreq (m, mc) < 11 * ns then 2 else 0) +
            (if numMasked > nonMasked then 4 else 0) +
            !(#hiBitsFlag m)
          val seeIdx = row * 16 + col
          val summ = Array.sub (#seeSumm m, seeIdx)
          val sh = Array.sub (#seeShift m, seeIdx)
          val r = Word.toInt (Word.>> (Word.fromInt summ, Word.fromInt sh))
          val () = Array.update (#seeSumm m, seeIdx, (summ - r) mod 65536)
        in (seeIdx, r + (if r = 0 then 1 else 0)) end
      else (dummySeeIdx, 1)
    end

  fun seeUpdate (m : model, seeIdx : int) : unit =
    let val sh = Array.sub (#seeShift m, seeIdx)
    in
      if sh < periodBits then
        let val c = Array.sub (#seeCount m, seeIdx) - 1
        in
          if c = 0 then
            (Array.update (#seeSumm m, seeIdx, (Array.sub (#seeSumm m, seeIdx) * 2) mod 65536);
             Array.update (#seeCount m, seeIdx, Word.toInt (Word.<< (0w3, Word.fromInt sh)));
             Array.update (#seeShift m, seeIdx, sh + 1))
          else Array.update (#seeCount m, seeIdx, c)
        end
      else ()
    end

  fun nextContext (m : model) : unit =
    let val c = stSucc (m, !(#foundState m))
    in
      if !(#orderFall m) = 0 andalso c > !(#text m) then (#minContext m := c; #maxContext m := c)
      else updateModel m
    end

  fun update1 (m : model) =
    let
      val s = !(#foundState m)
      val mc = !(#minContext m)
      val f' = stFreq (m, s) + 4
      val () = setStFreq (m, s, f')
      val () = setCtxSummFreq (m, mc, ctxSummFreq (m, mc) + 4)
      val () =
        if f' > stFreq (m, s - 6) then
          (swapStates (m, s, s - 6);
           #foundState m := s - 6;
           if f' > maxFreq then rescale m else ())
        else ()
    in nextContext m end

  fun update1_0 (m : model) =
    let
      val s = !(#foundState m)
      val mc = !(#minContext m)
      val ps = if 2 * stFreq (m, s) > ctxSummFreq (m, mc) then 1 else 0
      val () = #prevSuccess m := ps
      val () = #runLength m := !(#runLength m) + ps
      val () = setCtxSummFreq (m, mc, ctxSummFreq (m, mc) + 4)
      val f' = stFreq (m, s) + 4
      val () = setStFreq (m, s, f')
      val () = if f' > maxFreq then rescale m else ()
    in nextContext m end

  fun updateBin (m : model) =
    let
      val s = !(#foundState m)
      val f = stFreq (m, s)
      val () = if f < 128 then setStFreq (m, s, f + 1) else ()
      val () = #prevSuccess m := 1
      val () = #runLength m := !(#runLength m) + 1
    in nextContext m end

  fun update2 (m : model) =
    let
      val s = !(#foundState m)
      val mc = !(#minContext m)
      val () = setCtxSummFreq (m, mc, ctxSummFreq (m, mc) + 4)
      val f' = stFreq (m, s) + 4
      val () = setStFreq (m, s, f')
      val () = if f' > maxFreq then rescale m else ()
      val () = #runLength m := !(#initRL m)
    in updateModel m end

  fun setAllCharMask (m : model) =
    let val cm = #charMask m
        fun lp i = if i >= 256 then () else (Array.update (cm, i, ~1); lp (i + 1))
    in lp 0 end

  (* ---- 7z PPMd7 Decoder ---- *)

  fun decodeBuffer (opts : decode_options, src : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateParams (#params opts, #maxMemBytes opts)
      val expSize = #expectedSize opts
      val () = if IntInf.< (expSize, 0) then fail ("INVALID-LIMIT", "negative PPMd7 expectedSize") else ()
      val () =
        case #maxOutput opts of
          SOME cap =>
            if IntInf.< (cap, 0) then fail ("INVALID-LIMIT", "negative PPMd7 maxOutput")
            else if IntInf.> (expSize, cap) then fail ("OUTPUT-LIMIT", "PPMd7 expectedSize exceeds maxOutput")
            else ()
        | NONE => ()
    in
      if expSize = IntInf.fromInt 0 then Word8Vector.fromList []
      else
        let
          val srcLen = Word8Vector.length src
          val () = if srcLen < 5 then fail ("TRUNCATED", "truncated PPMd7 range coder header") else ()
          val () = if Word8Vector.sub (src, 0) <> 0w0 then fail ("PPMD-STREAM", "non-zero PPMd7 lead byte") else ()
          val pos = ref 5
          val range = ref (0wxFFFFFFFF : Word32.word)
          val code = ref (Binary.getU32BE (src, 1))
          val () = if !code = 0wxFFFFFFFF then fail ("PPMD-STREAM", "invalid PPMd7 initial code") else ()

          fun readByte () : Word32.word =
            if !pos >= srcLen then
              fail ("TRUNCATED", "truncated PPMd7 range coder stream")
            else
              let val b = Word32.fromLargeWord (Word8.toLargeWord (Word8Vector.sub (src, !pos)))
              in pos := !pos + 1; b end

          fun normalize () =
            while Word32.< (!range, kTopValue) do
              (if !range = 0w0 then fail ("PPMD-STREAM", "PPMd7 zero range") else ();
               code := Word32.orb (Word32.<< (!code, 0w8), readByte ());
               range := Word32.<< (!range, 0w8))

          fun getThreshold (total : int) : int =
            let
              val () = if total <= 0 then fail ("PPMD-STREAM", "invalid PPMd7 frequency total") else ()
              val r = Word32.div (!range, Word32.fromInt total)
              val () = if r = 0w0 then fail ("PPMD-STREAM", "PPMd7 range underflow") else ()
              val q = Word32.div (!code, r)
              val () =
                if Word32.>= (q, Word32.fromInt total) then
                  fail ("PPMD-STREAM", "PPMd7 range count >= SummFreq")
                else ()
            in
              range := r;
              Word32.toInt q
            end

          fun rcDecode (start : int, sz : int) =
            if sz <= 0 then fail ("PPMD-STREAM", "invalid PPMd7 symbol frequency")
            else
              (code := Word32.- (!code, Word32.* (Word32.fromInt start, !range));
               range := Word32.* (!range, Word32.fromInt sz);
               normalize ())

          fun rcDecodeBit (size0 : int) : int =
            let val bound = Word32.* (Word32.>> (!range, 0w14), Word32.fromInt size0)
            in
              if Word32.< (!code, bound) then (range := bound; normalize (); 0)
              else (code := Word32.- (!code, bound); range := Word32.- (!range, bound); normalize (); 1)
            end

          val m = newModel (#params opts)

          fun decodeSymbol () : int =
            let
              val mc = !(#minContext m)
              val ns = ctxNumStats (m, mc)
              val directOpt =
                if ns <> 1 then
                  let
                    val s0 = ctxStats (m, mc)
                    val sf = ctxSummFreq (m, mc)
                    val count = getThreshold sf
                    val f0 = stFreq (m, s0)
                  in
                    if count < f0 then
                      (rcDecode (0, f0);
                       #foundState m := s0;
                       let val sym = stSymbol (m, s0) in update1_0 m; SOME sym end)
                    else
                      let
                        val () = #prevSuccess m := 0
                        fun scan (s, hiCnt, rem) =
                          if rem = 0 then (s, hiCnt, NONE)
                          else
                            let val s' = s + 6
                                val f = stFreq (m, s')
                                val hi' = hiCnt + f
                            in
                              if hi' > count then (s', hi', SOME (hi' - f, f))
                              else scan (s', hi', rem - 1)
                            end
                        val (lastS, hiCnt, hit) = scan (s0, f0, ns - 1)
                      in
                        case hit of
                          SOME (lo, f) =>
                            (rcDecode (lo, f);
                             #foundState m := lastS;
                             let val sym = stSymbol (m, lastS) in update1 m; SOME sym end)
                        | NONE =>
                            if count >= sf orelse hiCnt >= sf then
                              fail ("PPMD-STREAM", "PPMd7 range count >= SummFreq")
                            else
                              let
                                val () = #hiBitsFlag m := Vector.sub (hb2Flag, stSymbol (m, !(#foundState m)))
                                val () = rcDecode (hiCnt, sf - hiCnt)
                                val () = setAllCharMask m
                                fun maskLoop (s, rem) =
                                  (Array.update (#charMask m, stSymbol (m, s), 0);
                                   if rem > 0 then maskLoop (s - 6, rem - 1) else ())
                                val () = maskLoop (lastS, ns - 1)
                              in NONE end
                      end
                  end
                else
                  let
                    val bIdx = getBinSummIdx m
                    val prob = Array.sub (#binSumm m, bIdx)
                    val os = ctxOneState mc
                  in
                    if rcDecodeBit prob = 0 then
                      (Array.update (#binSumm m, bIdx, (prob + 128 - getMean prob) mod 65536);
                       #foundState m := os;
                       let val sym = stSymbol (m, os) in updateBin m; SOME sym end)
                    else
                      let val prob' = (prob - getMean prob) mod 65536
                      in
                        Array.update (#binSumm m, bIdx, prob');
                        #initEsc m := Vector.sub (kExpEscape, prob' div 1024);
                        setAllCharMask m;
                        Array.update (#charMask m, stSymbol (m, os), 0);
                        #prevSuccess m := 0;
                        NONE
                      end
                  end
            in
              case directOpt of
                SOME sym => sym
              | NONE =>
                  let
                    val cm = #charMask m
                    val ps = #psArr m
                    fun escLoop () =
                      let
                        val numMasked = ctxNumStats (m, !(#minContext m))
                        fun dropOrder () =
                          let
                            val () = #orderFall m := !(#orderFall m) + 1
                            val suf = ctxSuffix (m, !(#minContext m))
                          in
                            if suf = 0 then false
                            else (#minContext m := suf;
                                  if ctxNumStats (m, suf) = numMasked then dropOrder () else true)
                          end
                      in
                        if not (dropOrder ()) then ~1
                        else
                          let
                            val curMc = !(#minContext m)
                            val num = ctxNumStats (m, curMc) - numMasked
                            fun gather (s, i, hiCnt) =
                              if i = num then hiCnt
                              else
                                let val k = Array.sub (cm, stSymbol (m, s))
                                    val () = Array.update (ps, i, s)
                                in
                                  if k <> 0 then gather (s + 6, i + 1, hiCnt + stFreq (m, s))
                                  else gather (s + 6, i, hiCnt)
                                end
                            val hiCnt = gather (ctxStats (m, curMc), 0, 0)
                            val (seeIdx, escFreq) = makeEscFreq (m, numMasked)
                            val freqSum = escFreq + hiCnt
                            val count = getThreshold freqSum
                          in
                            if count < hiCnt then
                              let
                                fun findHit (idx, acc) =
                                  let val s = Array.sub (ps, idx)
                                      val f = stFreq (m, s)
                                      val acc' = acc + f
                                  in if acc' > count then (s, acc, f) else findHit (idx + 1, acc') end
                                val (s, lo, f) = findHit (0, 0)
                                val () = rcDecode (lo, f)
                                val () = seeUpdate (m, seeIdx)
                                val () = #foundState m := s
                                val sym = stSymbol (m, s)
                                val () = update2 m
                              in sym end
                            else if count >= freqSum then
                              fail ("PPMD-STREAM", "PPMd7 escape count >= freqSum")
                            else
                              (rcDecode (hiCnt, freqSum - hiCnt);
                               Array.update (#seeSumm m, seeIdx, (Array.sub (#seeSumm m, seeIdx) + freqSum) mod 65536);
                               let fun unm j = if j <= 0 then () else (Array.update (cm, stSymbol (m, Array.sub (ps, j - 1)), 0); unm (j - 1))
                               in unm num end;
                               escLoop ())
                          end
                      end
                  in escLoop () end
            end

          val () =
            if IntInf.> (expSize, IntInf.fromInt Word8Array.maxLen) then
              fail ("OUTPUT-LIMIT", "PPMd7 expectedSize exceeds Word8Array.maxLen")
            else ()
          val outN = IntInf.toInt expSize
          val initCap = Int.max (16, Int.min (outN, Int.min (65536, srcLen * 8 + 64)))
          val outBuf = ByteBuf.new initCap
          fun decodeAll i =
            if i >= outN then ()
            else
              let val sym = decodeSymbol ()
              in
                if sym < 0 then fail ("TRUNCATED", "premature PPMd7 EOF marker")
                else (ByteBuf.pushIntByte (outBuf, sym); decodeAll (i + 1))
              end
          val () = decodeAll 0
        in ByteBuf.toVector outBuf end
    end

  (* ---- 7z PPMd7 Streaming Encoder Core ---- *)

  type enc_core = {
    model : model,
    out : ByteBuf.t,
    low : Word64.word ref,
    range : Word32.word ref,
    cache : Word8.word ref,
    cacheSize : int ref
  }

  fun newEncCore (p : params, initOutCap : int) : enc_core = {
    model = newModel p,
    out = ByteBuf.new initOutCap,
    low = ref (0w0 : Word64.word),
    range = ref (0wxFFFFFFFF : Word32.word),
    cache = ref (0w0 : Word8.word),
    cacheSize = ref 1
  }

  fun encShiftLow (ec : enc_core) =
    let
      val low = #low ec
      val cache = #cache ec
      val cacheSize = #cacheSize ec
      val out = #out ec
      val lo32 = Word64.andb (!low, 0wxFFFFFFFF)
      val hi = Word64.toInt (Word64.>> (!low, 0w32))
    in
      if Word64.< (lo32, 0wxFF000000) orelse hi <> 0 then
        let
          val firstByte = Word8.fromInt ((Word8.toInt (!cache) + hi) mod 256)
          val fillByte = if hi <> 0 then 0wx00 else 0wxFF
          fun fill 0 = () | fill k = (ByteBuf.pushByte (out, fillByte); fill (k - 1))
        in
          ByteBuf.pushByte (out, firstByte);
          fill (!cacheSize - 1);
          cache := Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (lo32, 0w24), 0wxFF)));
          cacheSize := 1
        end
      else cacheSize := !cacheSize + 1;
      low := Word64.<< (Word64.andb (!low, 0wx00FFFFFF), 0w8)
    end

  fun encNormalize (ec : enc_core) =
    let val range = #range ec
    in
      while Word32.< (!range, kTopValue) do
        (range := Word32.<< (!range, 0w8); encShiftLow ec)
    end

  fun encSymbol (ec : enc_core, symbol : int) : unit =
    let
      val m = #model ec
      val low = #low ec
      val range = #range ec

      fun rcEncode (start : int, sz : int, total : int) =
        let val r = Word32.div (!range, Word32.fromInt total)
        in
          low := Word64.+ (!low, Word64.* (Word64.fromInt start, Word64.fromLarge (Word32.toLarge r)));
          range := Word32.* (r, Word32.fromInt sz);
          encNormalize ec
        end

      fun rcEncodeBit0 (size0 : int) =
        (range := Word32.* (Word32.>> (!range, 0w14), Word32.fromInt size0);
         encNormalize ec)

      fun rcEncodeBit1 (size0 : int) =
        let val bound = Word32.* (Word32.>> (!range, 0w14), Word32.fromInt size0)
        in
          low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge bound));
          range := Word32.- (!range, bound);
          encNormalize ec
        end

      val mc = !(#minContext m)
      val ns = ctxNumStats (m, mc)
      val done0 =
        if ns <> 1 then
          let
            val s0 = ctxStats (m, mc)
            val sf = ctxSummFreq (m, mc)
          in
            if stSymbol (m, s0) = symbol then
              (rcEncode (0, stFreq (m, s0), sf); #foundState m := s0; update1_0 m; true)
            else
              let
                val () = #prevSuccess m := 0
                fun scan (s, sum, rem) =
                  if rem = 0 then (s, sum, false)
                  else
                    let val s' = s + 6
                    in
                      if stSymbol (m, s') = symbol then
                        (rcEncode (sum, stFreq (m, s'), sf); #foundState m := s'; update1 m; (s', sum, true))
                      else scan (s', sum + stFreq (m, s'), rem - 1)
                    end
                val (lastS, sum, hit) = scan (s0, stFreq (m, s0), ns - 1)
              in
                if hit then true
                else
                  (#hiBitsFlag m := Vector.sub (hb2Flag, stSymbol (m, !(#foundState m)));
                   setAllCharMask m;
                   let fun maskLoop (s, rem) =
                         (Array.update (#charMask m, stSymbol (m, s), 0);
                          if rem > 0 then maskLoop (s - 6, rem - 1) else ())
                   in maskLoop (lastS, ns - 1) end;
                   rcEncode (sum, sf - sum, sf);
                   false)
              end
          end
        else
          let
            val bIdx = getBinSummIdx m
            val prob = Array.sub (#binSumm m, bIdx)
            val os = ctxOneState mc
          in
            if stSymbol (m, os) = symbol then
              (rcEncodeBit0 prob;
               Array.update (#binSumm m, bIdx, (prob + 128 - getMean prob) mod 65536);
               #foundState m := os;
               updateBin m;
               true)
            else
              let val prob' = (prob - getMean prob) mod 65536
              in
                rcEncodeBit1 prob;
                Array.update (#binSumm m, bIdx, prob');
                #initEsc m := Vector.sub (kExpEscape, prob' div 1024);
                setAllCharMask m;
                Array.update (#charMask m, stSymbol (m, os), 0);
                #prevSuccess m := 0;
                false
              end
          end
    in
      if done0 then ()
      else
        let
          val cm = #charMask m
          fun escLoop () =
            let
              val numMasked = ctxNumStats (m, !(#minContext m))
              fun dropOrder () =
                let
                  val () = #orderFall m := !(#orderFall m) + 1
                  val suf = ctxSuffix (m, !(#minContext m))
                in
                  if suf = 0 then false
                  else (#minContext m := suf;
                        if ctxNumStats (m, suf) = numMasked then dropOrder () else true)
                end
            in
              if not (dropOrder ()) then ()
              else
                let
                  val curMc = !(#minContext m)
                  val (seeIdx, escFreq) = makeEscFreq (m, numMasked)
                  val s0 = ctxStats (m, curMc)
                  val nsCur = ctxNumStats (m, curMc)
                  fun scan (s, sum, rem) =
                    if rem = 0 then
                      (rcEncode (sum, escFreq, sum + escFreq);
                       Array.update (#seeSumm m, seeIdx, (Array.sub (#seeSumm m, seeIdx) + sum + escFreq) mod 65536);
                       escLoop ())
                    else
                      let val cur = stSymbol (m, s)
                      in
                        if cur = symbol then
                          let
                            val lo = sum
                            fun finishSum (st, acc, r) =
                              if r = 0 then acc
                              else
                                let val k = Array.sub (cm, stSymbol (m, st))
                                    val acc' = if k <> 0 then acc + stFreq (m, st) else acc
                                in finishSum (st + 6, acc', r - 1) end
                            val tot = finishSum (s, sum, rem)
                          in
                            rcEncode (lo, stFreq (m, s), tot + escFreq);
                            seeUpdate (m, seeIdx);
                            #foundState m := s;
                            update2 m
                          end
                        else
                          let val k = Array.sub (cm, cur)
                              val sum' = if k <> 0 then sum + stFreq (m, s) else sum
                          in
                            Array.update (cm, cur, 0);
                            scan (s + 6, sum', rem - 1)
                          end
                      end
                in scan (s0, 0, nsCur) end
            end
        in escLoop () end
    end

  fun encFlush (ec : enc_core) : unit =
    (encShiftLow ec; encShiftLow ec; encShiftLow ec; encShiftLow ec; encShiftLow ec)

  fun compress7z (p : params) (data : Word8Vector.vector) : Word8Vector.vector =
    let
      val () = validateParams (p, NONE)
      val n = Word8Vector.length data
    in
      if n = 0 then Word8Vector.fromList []
      else
        let
          val ec = newEncCore (p, Int.max (64, n div 2 + 64))
          fun encAll i =
            if i >= n then ()
            else (encSymbol (ec, Word8.toInt (Word8Vector.sub (data, i))); encAll (i + 1))
          val () = encAll 0
          val () = encFlush ec
        in ByteBuf.toVector (#out ec) end
    end

  fun decompress7zWith (opts : decode_options) (data : Word8Vector.vector) : Word8Vector.vector =
    decodeBuffer (opts, data)

  val decompressWith = decompress7zWith

  fun decompress7z (p : params, expectedSize : IntInf.int) (data : Word8Vector.vector) : Word8Vector.vector =
    decompress7zWith (defaultDecodeOptions (p, expectedSize)) data

  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  datatype inf_stage = InfHdr | InfStepTop | InfStepEsc | InfDone

  type inflater = {
    opts : decode_options,
    stage : inf_stage ref,
    hdrBuf : Word8Array.array,
    hdrLen : int ref,
    model : model option ref,
    range : Word32.word ref,
    code : Word32.word ref,
    outBuf : Word8Array.array,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  val ppmdOutCap = 4096

  fun new7zInflater (opts : decode_options) : inflater =
    let
      val () = validateParams (#params opts, #maxMemBytes opts)
      val expSize = #expectedSize opts
      val () = if IntInf.< (expSize, 0) then fail ("INVALID-LIMIT", "negative PPMd7 expectedSize") else ()
      val () =
        case #maxOutput opts of
          SOME cap =>
            if IntInf.< (cap, 0) then fail ("INVALID-LIMIT", "negative PPMd7 maxOutput")
            else if IntInf.> (expSize, cap) then fail ("OUTPUT-LIMIT", "PPMd7 expectedSize exceeds maxOutput")
            else ()
        | NONE => ()
      val done0 = (expSize = IntInf.fromInt 0)
    in
      {opts = opts,
       stage = ref (if done0 then InfDone else InfHdr),
       hdrBuf = Word8Array.array (5, 0w0),
       hdrLen = ref 0,
       model = ref NONE,
       range = ref (0wxFFFFFFFF : Word32.word),
       code = ref (0w0 : Word32.word),
       outBuf = Word8Array.array (ppmdOutCap, 0w0),
       totalIn = ref 0,
       totalOut = ref 0,
       finished = ref done0}
    end

  fun inflaterStats (inf : inflater) : stats =
    {totalIn = !(#totalIn inf),
     totalOut = !(#totalOut inf),
     finished = !(#finished inf)}

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    if !(#finished inf) then {consumed = 0, finished = true}
    else
      let
        val (srcVec, baseOff, sliceLen) = Word8VectorSlice.base sl
        val stopOff = baseOff + sliceLen
        val pos = ref baseOff
        val outPos = ref 0
        val outBuf = #outBuf inf
        val range = #range inf
        val code = #code inf
        val expSize = #expectedSize (#opts inf)

        fun flushOut () =
          let val n = !outPos
          in
            if n > 0 then
              let val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (outBuf, 0, SOME n))
              in outPos := 0; emit (Word8VectorSlice.full vec) end
            else ()
          end

        fun emitSym (sym : int) =
          (if !outPos >= ppmdOutCap then flushOut () else ();
           Word8Array.update (outBuf, !outPos, Word8.fromInt sym);
           outPos := !outPos + 1;
           #totalOut inf := IntInf.+ (!(#totalOut inf), 1);
           if IntInf.>= (!(#totalOut inf), expSize) then
             (#stage inf := InfDone; #finished inf := true)
           else #stage inf := InfStepTop)

        fun stepNorm () : bool =
          if not (Word32.< (!range, kTopValue)) then true
          else if !range = 0w0 then fail ("PPMD-STREAM", "PPMd7 zero range")
          else if !pos >= stopOff then false
          else
            let val b = Word32.fromLargeWord (Word8.toLargeWord (Word8Vector.sub (srcVec, !pos)))
            in
              pos := !pos + 1;
              code := Word32.orb (Word32.<< (!code, 0w8), b);
              range := Word32.<< (!range, 0w8);
              stepNorm ()
            end

        fun getThreshold (total : int) : int =
          let
            val () = if total <= 0 then fail ("PPMD-STREAM", "invalid PPMd7 frequency total") else ()
            val r = Word32.div (!range, Word32.fromInt total)
            val () = if r = 0w0 then fail ("PPMD-STREAM", "PPMd7 range underflow") else ()
            val q = Word32.div (!code, r)
            val () =
              if Word32.>= (q, Word32.fromInt total) then
                fail ("PPMD-STREAM", "PPMd7 range count >= SummFreq")
              else ()
          in
            range := r;
            Word32.toInt q
          end

        fun rcDecodeNoNorm (start : int, sz : int) =
          if sz <= 0 then fail ("PPMD-STREAM", "invalid PPMd7 symbol frequency")
          else
            (code := Word32.- (!code, Word32.* (Word32.fromInt start, !range));
             range := Word32.* (!range, Word32.fromInt sz))

        fun rcDecodeBitNoNorm (size0 : int) : int =
          let val bound = Word32.* (Word32.>> (!range, 0w14), Word32.fromInt size0)
          in
            if Word32.< (!code, bound) then (range := bound; 0)
            else (code := Word32.- (!code, bound); range := Word32.- (!range, bound); 1)
          end

        fun runStep () =
          case !(#stage inf) of
            InfDone => ()
          | InfHdr =>
              if !pos >= stopOff then ()
              else
                let
                  val hl = !(#hdrLen inf)
                  val b = Word8Vector.sub (srcVec, !pos)
                in
                  pos := !pos + 1;
                  Word8Array.update (#hdrBuf inf, hl, b);
                  #hdrLen inf := hl + 1;
                  if hl + 1 = 5 then
                    (if Word8Array.sub (#hdrBuf inf, 0) <> 0w0 then
                       fail ("PPMD-STREAM", "non-zero PPMd7 lead byte")
                     else ();
                     code := Binary.getU32BEArr (#hdrBuf inf, 1);
                     if !code = 0wxFFFFFFFF then
                       fail ("PPMD-STREAM", "invalid PPMd7 initial code")
                     else ();
                     range := (0wxFFFFFFFF : Word32.word);
                     #model inf := SOME (newModel (#params (#opts inf)));
                     #stage inf := InfStepTop;
                     runStep ())
                  else runStep ()
                end
          | InfStepTop =>
              if IntInf.>= (!(#totalOut inf), expSize) then
                (#stage inf := InfDone; #finished inf := true)
              else if not (stepNorm ()) then ()
              else
                let
                  val m = Option.valOf (!(#model inf))
                  val mc = !(#minContext m)
                  val ns = ctxNumStats (m, mc)
                in
                  if ns <> 1 then
                    let
                      val s0 = ctxStats (m, mc)
                      val sf = ctxSummFreq (m, mc)
                      val count = getThreshold sf
                      val f0 = stFreq (m, s0)
                    in
                      if count < f0 then
                        (rcDecodeNoNorm (0, f0);
                         #foundState m := s0;
                         let val sym = stSymbol (m, s0) in update1_0 m; emitSym sym end;
                         runStep ())
                      else
                        let
                          val () = #prevSuccess m := 0
                          fun scan (s, hiCnt, rem) =
                            if rem = 0 then (s, hiCnt, NONE)
                            else
                              let val s' = s + 6
                                  val f = stFreq (m, s')
                                  val hi' = hiCnt + f
                              in
                                if hi' > count then (s', hi', SOME (hi' - f, f))
                                else scan (s', hi', rem - 1)
                              end
                          val (lastS, hiCnt, hit) = scan (s0, f0, ns - 1)
                        in
                          case hit of
                            SOME (lo, f) =>
                              (rcDecodeNoNorm (lo, f);
                               #foundState m := lastS;
                               let val sym = stSymbol (m, lastS) in update1 m; emitSym sym end;
                               runStep ())
                          | NONE =>
                              if count >= sf orelse hiCnt >= sf then
                                fail ("PPMD-STREAM", "PPMd7 range count >= SummFreq")
                              else
                                (#hiBitsFlag m := Vector.sub (hb2Flag, stSymbol (m, !(#foundState m)));
                                 rcDecodeNoNorm (hiCnt, sf - hiCnt);
                                 setAllCharMask m;
                                 let
                                   fun maskLoop (s, rem) =
                                     (Array.update (#charMask m, stSymbol (m, s), 0);
                                      if rem > 0 then maskLoop (s - 6, rem - 1) else ())
                                 in maskLoop (lastS, ns - 1) end;
                                 #stage inf := InfStepEsc;
                                 runStep ())
                        end
                    end
                  else
                    let
                      val bIdx = getBinSummIdx m
                      val prob = Array.sub (#binSumm m, bIdx)
                      val os = ctxOneState mc
                    in
                      if rcDecodeBitNoNorm prob = 0 then
                        (Array.update (#binSumm m, bIdx, (prob + 128 - getMean prob) mod 65536);
                         #foundState m := os;
                         let val sym = stSymbol (m, os) in updateBin m; emitSym sym end;
                         runStep ())
                      else
                        let val prob' = (prob - getMean prob) mod 65536
                        in
                          Array.update (#binSumm m, bIdx, prob');
                          #initEsc m := Vector.sub (kExpEscape, prob' div 1024);
                          setAllCharMask m;
                          Array.update (#charMask m, stSymbol (m, os), 0);
                          #prevSuccess m := 0;
                          #stage inf := InfStepEsc;
                          runStep ()
                        end
                    end
                end
          | InfStepEsc =>
              if not (stepNorm ()) then ()
              else
                let
                  val m = Option.valOf (!(#model inf))
                  val cm = #charMask m
                  val ps = #psArr m
                  val numMasked = ctxNumStats (m, !(#minContext m))
                  fun dropOrder () =
                    let
                      val () = #orderFall m := !(#orderFall m) + 1
                      val suf = ctxSuffix (m, !(#minContext m))
                    in
                      if suf = 0 then false
                      else (#minContext m := suf;
                            if ctxNumStats (m, suf) = numMasked then dropOrder () else true)
                    end
                in
                  if not (dropOrder ()) then
                    fail ("TRUNCATED", "premature PPMd7 EOF marker")
                  else
                    let
                      val curMc = !(#minContext m)
                      val num = ctxNumStats (m, curMc) - numMasked
                      fun gather (s, i, hiCnt) =
                        if i = num then hiCnt
                        else
                          let val k = Array.sub (cm, stSymbol (m, s))
                              val () = Array.update (ps, i, s)
                          in
                            if k <> 0 then gather (s + 6, i + 1, hiCnt + stFreq (m, s))
                            else gather (s + 6, i, hiCnt)
                          end
                      val hiCnt = gather (ctxStats (m, curMc), 0, 0)
                      val (seeIdx, escFreq) = makeEscFreq (m, numMasked)
                      val freqSum = escFreq + hiCnt
                      val count = getThreshold freqSum
                    in
                      if count < hiCnt then
                        let
                          fun findHit (idx, acc) =
                            let val s = Array.sub (ps, idx)
                                val f = stFreq (m, s)
                                val acc' = acc + f
                            in if acc' > count then (s, acc, f) else findHit (idx + 1, acc') end
                          val (s, lo, f) = findHit (0, 0)
                          val () = rcDecodeNoNorm (lo, f)
                          val () = seeUpdate (m, seeIdx)
                          val () = #foundState m := s
                          val sym = stSymbol (m, s)
                          val () = update2 m
                        in
                          emitSym sym;
                          runStep ()
                        end
                      else if count >= freqSum then
                        fail ("PPMD-STREAM", "PPMd7 escape count >= freqSum")
                      else
                        (rcDecodeNoNorm (hiCnt, freqSum - hiCnt);
                         Array.update (#seeSumm m, seeIdx, (Array.sub (#seeSumm m, seeIdx) + freqSum) mod 65536);
                         let fun unm j = if j <= 0 then () else (Array.update (cm, stSymbol (m, Array.sub (ps, j - 1)), 0); unm (j - 1))
                         in unm num end;
                         #stage inf := InfStepEsc;
                         runStep ())
                    end
                end

        val () = runStep ()
        val () = flushOut ()
        val consumed = !pos - baseOff
        val () = #totalIn inf := IntInf.+ (!(#totalIn inf), IntInf.fromInt consumed)
      in
        {consumed = consumed, finished = !(#finished inf)}
      end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val chunks = ref ([] : Word8Vector.vector list)
      fun emit s = if Word8VectorSlice.length s > 0 then chunks := Word8VectorSlice.vector s :: !chunks else ()
      val {consumed, finished} = inflateInto (inf, sl, emit)
      val out =
        case !chunks of
          [] => Word8Vector.fromList []
        | [only] => only
        | xs => Word8Vector.concat (List.rev xs)
    in
      {out = out, consumed = consumed, finished = finished}
    end

  fun finishInflate (inf : inflater) =
    if !(#finished inf) then ()
    else fail ("TRUNCATED", "incomplete PPMd7 stream at EOF")

  type deflater = {
    params : params,
    enc : enc_core option ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun new7zDeflater (p : params) : deflater =
    (validateParams (p, NONE);
     {params = p,
      enc = ref NONE,
      totalIn = ref (IntInf.fromInt 0),
      totalOut = ref (IntInf.fromInt 0),
      finished = ref false})

  fun deflaterStats (def : deflater) : stats =
    {totalIn = !(#totalIn def), totalOut = !(#totalOut def), finished = !(#finished def)}

  fun deflateChunk (def : deflater, sl : Word8VectorSlice.slice) =
    if !(#finished def) then fail ("PPMD-FINISHED", "deflateChunk called after finishDeflate")
    else
      let
        val (vec, start, len) = Word8VectorSlice.base sl
      in
        if len = 0 then Word8Vector.fromList []
        else
          let
            val ec =
              case !(#enc def) of
                SOME e => e
              | NONE =>
                  let val e = newEncCore (#params def, 1024)
                  in #enc def := SOME e; e end
            val stop = start + len
            fun lp i =
              if i >= stop then ()
              else (encSymbol (ec, Word8.toInt (Word8Vector.sub (vec, i))); lp (i + 1))
            val () = lp start
            val out = ByteBuf.toVector (#out ec)
            val () = ByteBuf.clear (#out ec)
          in
            #totalIn def := IntInf.+ (!(#totalIn def), IntInf.fromInt len);
            #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length out));
            out
          end
      end

  fun finishDeflate (def : deflater) =
    if !(#finished def) then fail ("PPMD-FINISHED", "finishDeflate called twice")
    else
      let
        val () = #finished def := true
      in
        case !(#enc def) of
          NONE => Word8Vector.fromList []
        | SOME ec =>
            let
              val () = encFlush ec
              val out = ByteBuf.toVector (#out ec)
              val () = ByteBuf.clear (#out ec)
              val () = #enc def := NONE
              val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length out))
            in
              out
            end
      end
end
