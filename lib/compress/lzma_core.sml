(* Internal shared LZMA1 range coder, probability state, sliding dictionary,
   and match finder used by both `Lzma` and `Lzma2` in `lib/compress`
   (docs/plans/lib/7zip.md, M2). Not exported in library.build. *)
structure LzmaCore =
struct
  type props = {
    lc : int,
    lp : int,
    pb : int,
    dictSize : int
  }

  val kTopValue : Word32.word = 0wx01000000
  val kProbInit = 1024
  val kReqInputMax = 28
  val kFastLimitCap = 1073741823

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun pow2 n = Word.toInt (Word.<< (0w1, Word.fromInt n))

  fun stateAfterLit s =
    if s < 4 then 0
    else if s < 10 then s - 3
    else s - 6

  fun stateAfterMatch s = if s < 7 then 7 else 10
  fun stateAfterRep s = if s < 7 then 8 else 11
  fun stateAfterShortRep s = if s < 7 then 9 else 11
  fun lenToPosState len = Int.min (len - 2, 3)

  fun encodePropsByte {lc, lp, pb} : Word8.word =
    if lc < 0 orelse lc > 8 orelse lp < 0 orelse lp > 4 orelse pb < 0 orelse pb > 4 then
      fail ("LZMA-PARAM", "LZMA lc/lp/pb out of range", 0)
    else
      Word8.fromInt ((pb * 5 + lp) * 9 + lc)

  fun decodePropsByte (b : Word8.word) : {lc : int, lp : int, pb : int} =
    let val d = Word8.toInt b
    in
      if d >= 225 then
        fail ("LZMA-HEADER", "invalid LZMA properties byte (>= 225)", 0)
      else
        let
          val lc = d mod 9
          val rem = d div 9
          val lp = rem mod 5
          val pb = rem div 5
        in {lc = lc, lp = lp, pb = pb} end
    end

  fun checkDictCap (rawDictW : Word32.word, maxDictOpt : int option, errOff : int) : int =
    let
      val maxDictInf =
        case maxDictOpt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 268435456
      val rawInf = Word32.toLargeInt rawDictW
    in
      if IntInf.> (rawInf, maxDictInf) then
        fail ("LZMA-DICT-LIMIT", "LZMA dictionary size exceeds maxDictSize limit", errOff)
      else
        let val d = IntInf.toInt rawInf
        in if d < 4096 then 4096 else d end
    end

  fun checkDictCapInf (rawInf : IntInf.int, maxDictOpt : int option, errOff : int) : int =
    let
      val () =
        if IntInf.< (rawInf, 0) then
          fail ("LZMA-PARAM", "negative LZMA dictionary size", errOff)
        else ()
      val maxDictInf =
        case maxDictOpt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.fromInt 268435456
    in
      if IntInf.> (rawInf, maxDictInf) then
        fail ("LZMA-DICT-LIMIT", "LZMA dictionary size exceeds maxDictSize limit", errOff)
      else
        let val d = IntInf.toInt rawInf
        in if d < 4096 then 4096 else d end
    end

  fun validateEncodeProps ({lc, lp, pb, dictSize} : props) : int =
    let val _ = encodePropsByte {lc = lc, lp = lp, pb = pb}
    in
      if dictSize < 4096 orelse dictSize > 67108864 then
        fail ("LZMA-PARAM", "LZMA dictSize must be between 4096 and 67108864", 0)
      else dictSize
    end

  (* ===================================================================== *)
  (* Persistent LZMA1 Decoder State (shared by Lzma and Lzma2)             *)
  (* ===================================================================== *)

  type len_probs = {
    choice : int array,
    low : int array,
    mid : int array,
    high : int array
  }

  type dec_state = {
    dict : Word8Array.array ref,
    dictSize : int,
    dictPos : int ref,
    dictFilled : int ref,
    posLo : int ref,
    lc : int ref,
    lp : int ref,
    pb : int ref,
    st : int ref,
    rep0 : int ref,
    rep1 : int ref,
    rep2 : int ref,
    rep3 : int ref,
    isMatch : int array,
    isRep : int array,
    isRepG0 : int array,
    isRepG1 : int array,
    isRepG2 : int array,
    isRep0Long : int array,
    posSlot : int array,
    specPos : int array,
    alignProbs : int array,
    lenProbs : len_probs,
    repLenProbs : len_probs,
    litProbs : int array ref
  }

  fun fillInit (a : int array) =
    let val n = Array.length a
        fun lp i = if i >= n then () else (Array.update (a, i, kProbInit); lp (i + 1))
    in lp 0 end

  fun mkLenProbs () : len_probs = {
    choice = Array.array (2, kProbInit),
    low = Array.array (128, kProbInit),
    mid = Array.array (128, kProbInit),
    high = Array.array (256, kProbInit)
  }

  fun resetLenProbs (lp : len_probs) =
    (fillInit (#choice lp); fillInit (#low lp); fillInit (#mid lp); fillInit (#high lp))

  fun newDecState (dictSize : int) : dec_state = {
    dict = ref (Word8Array.array (0, 0w0)),
    dictSize = dictSize,
    dictPos = ref 0,
    dictFilled = ref 0,
    posLo = ref 0,
    lc = ref 3,
    lp = ref 0,
    pb = ref 2,
    st = ref 0,
    rep0 = ref 0,
    rep1 = ref 0,
    rep2 = ref 0,
    rep3 = ref 0,
    isMatch = Array.array (192, kProbInit),
    isRep = Array.array (12, kProbInit),
    isRepG0 = Array.array (12, kProbInit),
    isRepG1 = Array.array (12, kProbInit),
    isRepG2 = Array.array (12, kProbInit),
    isRep0Long = Array.array (192, kProbInit),
    posSlot = Array.array (256, kProbInit),
    specPos = Array.array (115, kProbInit),
    alignProbs = Array.array (16, kProbInit),
    lenProbs = mkLenProbs (),
    repLenProbs = mkLenProbs (),
    litProbs = ref (Array.array (0x300 * 8, kProbInit))
  }

  fun ensureDictGrow (ds : dec_state, needEnd : int) : Word8Array.array =
    let
      val arr = !(#dict ds)
      val cap = Word8Array.length arr
      val dSize = #dictSize ds
    in
      if cap >= dSize orelse needEnd <= cap then arr
      else
        let
          val target = Int.min (dSize, needEnd)
          fun nextCap c = if c >= target then Int.min (dSize, c) else nextCap (c * 2)
          val startCap = if cap = 0 then Int.min (dSize, 4096) else cap * 2
          val newCap = nextCap startCap
          val newArr = Word8Array.array (newCap, 0w0)
          val () =
            if cap > 0 then
              Word8ArraySlice.copy {
                src = Word8ArraySlice.slice (arr, 0, SOME cap),
                dst = newArr,
                di = 0
              }
            else ()
        in
          #dict ds := newArr;
          newArr
        end
    end

  fun resetDict (ds : dec_state) : unit =
    (#dictPos ds := 0;
     #dictFilled ds := 0;
     #posLo ds := 0)

  fun resetState (ds : dec_state) : unit =
    (#st ds := 0;
     #rep0 ds := 0;
     #rep1 ds := 0;
     #rep2 ds := 0;
     #rep3 ds := 0;
     fillInit (#isMatch ds);
     fillInit (#isRep ds);
     fillInit (#isRepG0 ds);
     fillInit (#isRepG1 ds);
     fillInit (#isRepG2 ds);
     fillInit (#isRep0Long ds);
     fillInit (#posSlot ds);
     fillInit (#specPos ds);
     fillInit (#alignProbs ds);
     resetLenProbs (#lenProbs ds);
     resetLenProbs (#repLenProbs ds);
     fillInit (!(#litProbs ds)))

  fun setProps (ds : dec_state, {lc, lp, pb} : {lc : int, lp : int, pb : int}) : unit =
    let
      val () =
        if lc < 0 orelse lc > 8 orelse lp < 0 orelse lp > 4 orelse pb < 0 orelse pb > 4 then
          fail ("LZMA-PARAM", "LZMA lc/lp/pb out of range", 0)
        else ()
      val need = 0x300 * pow2 (lc + lp)
    in
      #lc ds := lc;
      #lp ds := lp;
      #pb ds := pb;
      if Array.length (!(#litProbs ds)) <> need then
        #litProbs ds := Array.array (need, kProbInit)
      else ()
    end

  fun advanceDictFilled (ds : dec_state, addN : int) : unit =
    let
      val dfR = #dictFilled ds
      val cur = !dfR
      val dSize = #dictSize ds
    in
      if cur < dSize then
        dfR := (if addN >= dSize - cur then dSize else cur + addN)
      else ()
    end

  fun feedUncompressed (ds : dec_state, srcVec : Word8Vector.vector, baseOff : int, len : int) : unit =
    if len <= 0 then ()
    else
      let
        val dictSize = #dictSize ds
        val dpR = #dictPos ds
        val dArr = ensureDictGrow (ds, !dpR + len)
        fun copyChunks (srcOff, rem) =
          if rem <= 0 then ()
          else
            let
              val dp = !dpR
              val take = Int.min (rem, dictSize - dp)
              val () =
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.slice (srcVec, srcOff, SOME take),
                  dst = dArr,
                  di = dp
                }
              val dp' = dp + take
            in
              dpR := (if dp' >= dictSize then 0 else dp');
              copyChunks (srcOff + take, rem - take)
            end
      in
        copyChunks (baseOff, len);
        advanceDictFilled (ds, len);
        #posLo ds := Word.toInt (Word.andb (Word.fromInt (!(#posLo ds) + len), 0w15))
      end

  (* Read-only dry-run of ONE LZMA1 symbol to check whether `src[p0 .. stop - 1]`
     contains enough bytes to decode one symbol without hitting EOF.
     Never mutates probability tables or dictionary state (valid because no
     probability entry is accessed twice within a single LZMA1 symbol). *)
  fun tryOneSymbolWith (ds : dec_state, getByte : int -> Word8.word,
                        p0 : int, stop : int,
                        range0 : Word32.word, code0 : Word32.word,
                        expectEopm : bool) : bool =
    let
      exception NeedMoreInput
      val pos = ref p0
      val range = ref range0
      val code = ref code0

      fun norm () =
        if Word32.< (!range, kTopValue) then
          if !pos >= stop then raise NeedMoreInput
          else
            let val b = Word32.fromInt (Word8.toInt (getByte (!pos)))
            in
              pos := !pos + 1;
              range := Word32.<< (!range, 0w8);
              code := Word32.orb (Word32.<< (!code, 0w8), b)
            end
        else ()

      fun decBit (probs : int array, idx : int) : int =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!range, 0w11), Word32.fromInt p)
        in
          if Word32.< (!code, bound) then (range := bound; norm (); 0)
          else (range := Word32.- (!range, bound); code := Word32.- (!code, bound); norm (); 1)
        end

      fun decTree (probs, base, numBits) =
        let fun go (0, m) = m - pow2 numBits
              | go (k, m) = go (k - 1, m * 2 + decBit (probs, base + m))
        in go (numBits, 1) end

      fun decRevTree (probs, base, numBits) =
        let fun go (0, _) = ()
              | go (k, m) = go (k - 1, m * 2 + decBit (probs, base + m))
        in go (numBits, 1) end

      fun decDirect n =
        let
          fun go 0 = ()
            | go k =
                let val r = Word32.>> (!range, 0w1)
                in
                  range := r;
                  if Word32.>= (!code, r) then code := Word32.- (!code, r) else ();
                  norm ();
                  go (k - 1)
                end
        in go n end

      fun decLen (lpRec : len_probs, posState : int) : int =
        if decBit (#choice lpRec, 0) = 0 then 2 + decTree (#low lpRec, posState * 8, 3)
        else if decBit (#choice lpRec, 1) = 0 then 10 + decTree (#mid lpRec, posState * 8, 3)
        else 18 + decTree (#high lpRec, 0, 8)

      val st = !(#st ds)
      val pbMask = Word.fromInt (pow2 (!(#pb ds)) - 1)
      val posState = Word.toInt (Word.andb (Word.fromInt (!(#posLo ds)), pbMask))
      val stPos = st * 16 + posState
      val filled = !(#dictFilled ds)
    in
      (if decBit (#isMatch ds, stPos) = 0 then
         if expectEopm then true
         else
           let
             val lc = !(#lc ds)
             val lpMask = Word.fromInt (pow2 (!(#lp ds)) - 1)
             val outLo = Word.toInt (Word.andb (Word.fromInt (!(#posLo ds)), lpMask))
             val dArr = !(#dict ds)
             val dp = !(#dictPos ds)
             val dSize = #dictSize ds
             fun getDict dist =
               let val idx = dp - dist - 1
               in Word8.toInt (Word8Array.sub (dArr, if idx < 0 then idx + dSize else idx)) end
             val prevB = if filled = 0 then 0 else getDict 0
             val litState =
               Word.toInt (Word.orb (Word.<< (Word.fromInt outLo, Word.fromInt lc),
                                     Word.>> (Word.fromInt prevB, Word.fromInt (8 - lc))))
             val base = litState * 0x300
             val litProbs = !(#litProbs ds)
             fun normalLoop sym =
               if sym >= 0x100 then ()
               else normalLoop (sym * 2 + decBit (litProbs, base + sym))
             fun matchLoop (sym, mb) =
               if sym >= 0x100 then ()
               else
                 let
                   val matchBit = (mb div 128) mod 2
                   val mb' = (mb * 2) mod 256
                   val bit = decBit (litProbs, base + (1 + matchBit) * 256 + sym)
                   val sym' = sym * 2 + bit
                 in
                   if bit <> matchBit then normalLoop sym'
                   else matchLoop (sym', mb')
                 end
           in
             if st < 7 then (normalLoop 1; true)
             else if !(#rep0 ds) >= filled then true
             else (matchLoop (1, getDict (!(#rep0 ds))); true)
           end
       else if decBit (#isRep ds, st) = 1 then
         if expectEopm then true
         else if decBit (#isRepG0 ds, st) = 0 then
           if decBit (#isRep0Long ds, stPos) = 0 then true
           else (ignore (decLen (#repLenProbs ds, posState)); true)
         else
           (if decBit (#isRepG1 ds, st) = 0 then ()
            else ignore (decBit (#isRepG2 ds, st));
            ignore (decLen (#repLenProbs ds, posState));
            true)
       else
         let
           val len = decLen (#lenProbs ds, posState)
           val ps = decTree (#posSlot ds, lenToPosState len * 64, 6)
         in
           if ps >= 4 then
             let val numBits = (ps div 2) - 1
             in
               if ps < 14 then
                 let val baseDist = Word.toInt (Word.<< (Word.fromInt (2 + (ps mod 2)), Word.fromInt numBits))
                 in decRevTree (#specPos ds, baseDist - ps, numBits) end
               else (decDirect (numBits - 4); decRevTree (#alignProbs ds, 0, 4))
             end
           else ();
           true
         end)
      handle NeedMoreInput => false
    end

  (* Decode one complete LZMA1 symbol (or optional EOPM marker when `expectEopm = true`)
     from `getByte` starting at `!posR` up to `stopOff`.
     Returns `true` if EOPM was decoded and stream is finished, `false` otherwise. *)
  fun decodeOneSymbol (ds : dec_state,
                       getByte : int -> Word8.word,
                       posR : int ref, stopOff : int, baseErrOff : int,
                       rangeR : Word32.word ref, codeR : Word32.word ref,
                       expectEopm : bool, requireExactEnd : bool,
                       onLit : Word8.word -> unit,
                       onMatch : int * int -> unit) : bool =
    let
      fun nextByte () : Word32.word =
        if !posR >= stopOff then
          fail ("TRUNCATED", "unexpected end of LZMA stream", !posR - baseErrOff)
        else
          let val b = Word32.fromInt (Word8.toInt (getByte (!posR)))
          in posR := !posR + 1; b end

      fun normalize () =
        if Word32.< (!rangeR, kTopValue) then
          (rangeR := Word32.<< (!rangeR, 0w8);
           codeR := Word32.orb (Word32.<< (!codeR, 0w8), nextByte ()))
        else ()

      fun decodeBit (probs : int array, idx : int) : int =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!rangeR, 0w11), Word32.fromInt p)
        in
          if Word32.< (!codeR, bound) then
            (rangeR := bound;
             Array.update (probs, idx, p + ((2048 - p) div 32));
             normalize ();
             0)
          else
            (rangeR := Word32.- (!rangeR, bound);
             codeR := Word32.- (!codeR, bound);
             Array.update (probs, idx, p - (p div 32));
             normalize ();
             1)
        end

      fun decodeBitTree (probs : int array, base : int, numBits : int) : int =
        let
          fun go (0, m) = m - pow2 numBits
            | go (k, m) = go (k - 1, m * 2 + decodeBit (probs, base + m))
        in go (numBits, 1) end

      fun decodeReverseBitTree (probs : int array, base : int, numBits : int) : int =
        let
          fun go (i, m, sym) =
            if i >= numBits then sym
            else
              let val b = decodeBit (probs, base + m)
                  val sym' = if b = 1 then sym + pow2 i else sym
              in go (i + 1, m * 2 + b, sym') end
        in go (0, 1, 0) end

      fun decodeDirectBits n : Word32.word =
        let
          fun go (0, acc) = acc
            | go (k, acc) =
                let
                  val r = Word32.>> (!rangeR, 0w1)
                  val () = rangeR := r
                  val bit =
                    if Word32.>= (!codeR, r) then (codeR := Word32.- (!codeR, r); 0w1 : Word32.word)
                    else 0w0
                  val () = normalize ()
                in go (k - 1, Word32.orb (Word32.<< (acc, 0w1), bit)) end
        in go (n, 0w0) end

      fun decodeLen (lpRec : len_probs, posState : int) : int =
        if decodeBit (#choice lpRec, 0) = 0 then
          2 + decodeBitTree (#low lpRec, posState * 8, 3)
        else if decodeBit (#choice lpRec, 1) = 0 then
          10 + decodeBitTree (#mid lpRec, posState * 8, 3)
        else
          18 + decodeBitTree (#high lpRec, 0, 8)

      val st = !(#st ds)
      val rep0 = !(#rep0 ds)
      val rep1 = !(#rep1 ds)
      val rep2 = !(#rep2 ds)
      val rep3 = !(#rep3 ds)
      val filled = !(#dictFilled ds)
      val pbMask = Word.fromInt (pow2 (!(#pb ds)) - 1)
      val posState = Word.toInt (Word.andb (Word.fromInt (!(#posLo ds)), pbMask))
      val stPos = st * 16 + posState
      val dSize = #dictSize ds

      fun getDictByte (dist : int) : Word8.word =
        let val dArr = !(#dict ds)
            val idx = !(#dictPos ds) - dist - 1
            val idx' = if idx < 0 then idx + dSize else idx
        in Word8Array.sub (dArr, idx') end

      fun checkDistValid (distW : Word32.word) : int =
        if Word32.>= (distW, Word32.fromInt filled) then
          fail ("LZMA-DIST", "LZMA match distance exceeds output/dictionary", !posR - baseErrOff)
        else Word32.toInt distW
    in
      if decodeBit (#isMatch ds, stPos) = 0 then
        if expectEopm then
          fail ("LZMA-SIZE", "LZMA stream has extra literal past declared uncompressedSize", !posR - baseErrOff)
        else
          let
            val lc = !(#lc ds)
            val lpMask = Word.fromInt (pow2 (!(#lp ds)) - 1)
            val outLo = Word.toInt (Word.andb (Word.fromInt (!(#posLo ds)), lpMask))
            val prevB = if filled = 0 then 0 else Word8.toInt (getDictByte 0)
            val litState =
              Word.toInt (Word.orb (Word.<< (Word.fromInt outLo, Word.fromInt lc),
                                    Word.>> (Word.fromInt prevB, Word.fromInt (8 - lc))))
            val base = litState * 0x300
            val litProbs = !(#litProbs ds)
            fun normalLoop sym =
              if sym >= 0x100 then Word8.fromInt (sym - 0x100)
              else normalLoop (sym * 2 + decodeBit (litProbs, base + sym))
            fun matchLoop (sym, mb) =
              if sym >= 0x100 then Word8.fromInt (sym - 0x100)
              else
                let
                  val matchBit = (mb div 128) mod 2
                  val mb' = (mb * 2) mod 256
                  val bit = decodeBit (litProbs, base + (1 + matchBit) * 256 + sym)
                  val sym' = sym * 2 + bit
                in
                  if bit <> matchBit then normalLoop sym'
                  else matchLoop (sym', mb')
                end
            val b =
              if st < 7 then normalLoop 1
              else
                let val _ = checkDistValid (Word32.fromInt rep0)
                in matchLoop (1, Word8.toInt (getDictByte rep0)) end
          in
            onLit b;
            #st ds := stateAfterLit st;
            false
          end
      else if decodeBit (#isRep ds, st) = 1 then
        if expectEopm then
          fail ("LZMA-SIZE", "LZMA stream has extra match past declared uncompressedSize", !posR - baseErrOff)
        else if decodeBit (#isRepG0 ds, st) = 0 then
          if decodeBit (#isRep0Long ds, stPos) = 0 then
            let val _ = checkDistValid (Word32.fromInt rep0)
            in
              onLit (getDictByte rep0);
              #st ds := stateAfterShortRep st;
              false
            end
          else
            let val len = decodeLen (#repLenProbs ds, posState)
                val _ = checkDistValid (Word32.fromInt rep0)
            in
              onMatch (rep0, len);
              #st ds := stateAfterRep st;
              false
            end
        else
          let
            val (r0, r1, r2, r3) =
              if decodeBit (#isRepG1 ds, st) = 0 then (rep1, rep0, rep2, rep3)
              else if decodeBit (#isRepG2 ds, st) = 0 then (rep2, rep0, rep1, rep3)
              else (rep3, rep0, rep1, rep2)
            val len = decodeLen (#repLenProbs ds, posState)
            val _ = checkDistValid (Word32.fromInt r0)
          in
            onMatch (r0, len);
            #st ds := stateAfterRep st;
            #rep0 ds := r0; #rep1 ds := r1; #rep2 ds := r2; #rep3 ds := r3;
            false
          end
      else
        let
          val len = decodeLen (#lenProbs ds, posState)
          val ps = decodeBitTree (#posSlot ds, lenToPosState len * 64, 6)
          val distW : Word32.word =
            if ps < 4 then Word32.fromInt ps
            else
              let
                val numBits = (ps div 2) - 1
                val baseDist = Word32.<< (Word32.fromInt (2 + (ps mod 2)), Word.fromInt numBits)
              in
                if ps < 14 then
                  Word32.+ (baseDist,
                    Word32.fromInt (decodeReverseBitTree (#specPos ds, Word32.toInt baseDist - ps, numBits)))
                else
                  let
                    val direct = decodeDirectBits (numBits - 4)
                    val align = Word32.fromInt (decodeReverseBitTree (#alignProbs ds, 0, 4))
                  in Word32.+ (baseDist, Word32.+ (Word32.<< (direct, 0w4), align)) end
              end
        in
          if distW = 0wxFFFFFFFF then
            if requireExactEnd then
              fail ("LZMA-STREAM", "unexpected EOPM marker inside LZMA2 chunk", !posR - baseErrOff)
            else if !codeR <> 0w0 then
              fail ("LZMA-STREAM", "non-zero LZMA range coder state after EOPM", !posR - baseErrOff)
            else true
          else if expectEopm then
            fail ("LZMA-SIZE", "LZMA stream has extra match past declared uncompressedSize", !posR - baseErrOff)
          else
            let val dist = checkDistValid distW
            in
              onMatch (dist, len);
              #st ds := stateAfterMatch st;
              #rep0 ds := dist; #rep1 ds := rep0; #rep2 ds := rep1; #rep3 ds := rep2;
              false
            end
        end
    end

  (* Decode one raw LZMA1 stream or LZMA2 LZMA-chunk into `ds`, returning decoded bytes
     and exact consumed input length.
     When `uncompOpt` is SOME u, validates exact `u` bytes (plus optional EOPM if `not requireExactEnd`).
     When `requireExactEnd` is true (LZMA2 chunks), forbids EOPM and asserts `code = 0` and exact `sliceLen` consumed. *)
  fun decodeChunkInto (ds : dec_state,
                       srcVec : Word8Vector.vector, baseOff : int, sliceLen : int,
                       uncompOpt : IntInf.int option,
                       maxOut : IntInf.int option,
                       totalProducedSoFar : IntInf.int,
                       requireExactEnd : bool)
      : {data : Word8Vector.vector, consumed : int} =
    let
      val () =
        if sliceLen < 5 then
          fail ("TRUNCATED", "truncated LZMA range coder header", baseOff)
        else ()
      val () =
        if Word8Vector.sub (srcVec, baseOff) <> 0w0 then
          fail ("LZMA-STREAM", "non-zero LZMA range coder lead byte", baseOff)
        else ()

      val stopOff = baseOff + sliceLen
      val pos = ref (baseOff + 5)
      val range = ref (0wxFFFFFFFF : Word32.word)
      val code = ref (Binary.getU32BE (srcVec, baseOff + 1))

      val dictSize = #dictSize ds
      val dictPos = #dictPos ds
      val dictFilled = #dictFilled ds
      val posLo = #posLo ds
      val chunkOut = ref (IntInf.fromInt 0)

      val maxRemFast = ref (
        case maxOut of
          NONE => ~1
        | SOME lim =>
            let val r = IntInf.- (lim, totalProducedSoFar)
            in if IntInf.<= (r, 0) then 0 else IntInf.toInt (IntInf.min (r, IntInf.fromInt kFastLimitCap)) end)

      val uncompRemFast = ref (
        case uncompOpt of
          NONE => ~1
        | SOME u =>
            if IntInf.<= (u, 0) then 0 else IntInf.toInt (IntInf.min (u, IntInf.fromInt kFastLimitCap)))

      val initCap =
        let
          val fromIn = Int.min (65536, Int.max (64, sliceLen * 8 + 64))
          val c1 =
            case uncompOpt of
              SOME u => Int.min (fromIn, IntInf.toInt (IntInf.min (u, IntInf.fromInt 65536)))
            | NONE => fromIn
        in Int.max (16, c1) end
      val out = ByteBuf.new initCap

      fun checkAndAdvanceOut (addN : int) =
        let
          val fm = !maxRemFast
          val () =
            if fm < 0 then ()
            else if addN <= fm then maxRemFast := fm - addN
            else
              case maxOut of
                NONE => ()
              | SOME lim =>
                  let val nextGlobal = IntInf.+ (IntInf.+ (totalProducedSoFar, !chunkOut), IntInf.fromInt addN)
                  in
                    if IntInf.> (nextGlobal, lim) then
                      fail ("OUTPUT-LIMIT", "LZMA decompressed output exceeds maxOutput limit", !pos - baseOff)
                    else
                      let val rem = IntInf.- (lim, nextGlobal)
                      in maxRemFast := IntInf.toInt (IntInf.min (rem, IntInf.fromInt kFastLimitCap)) end
                  end
          val fu = !uncompRemFast
          val () =
            if fu < 0 then ()
            else if addN <= fu then uncompRemFast := fu - addN
            else
              case uncompOpt of
                NONE => ()
              | SOME u =>
                  let val nextChunk = IntInf.+ (!chunkOut, IntInf.fromInt addN)
                  in
                    if IntInf.> (nextChunk, u) then
                      fail ("LZMA-SIZE", "LZMA match exceeds declared uncompressedSize", !pos - baseOff)
                    else
                      let val rem = IntInf.- (u, nextChunk)
                      in uncompRemFast := IntInf.toInt (IntInf.min (rem, IntInf.fromInt kFastLimitCap)) end
                  end
        in
          chunkOut := IntInf.+ (!chunkOut, IntInf.fromInt addN)
        end

      fun onLit (b : Word8.word) =
        let
          val () = checkAndAdvanceOut 1
          val dp = !dictPos
          val dArr = ensureDictGrow (ds, dp + 1)
          val dp' = dp + 1
        in
          Word8Array.update (dArr, dp, b);
          dictPos := (if dp' >= dictSize then 0 else dp');
          if !dictFilled < dictSize then dictFilled := !dictFilled + 1 else ();
          posLo := Word.toInt (Word.andb (Word.fromInt (!posLo + 1), 0w15));
          ByteBuf.pushByte (out, b)
        end

      fun onMatch (dist : int, len : int) =
        let
          val () = checkAndAdvanceOut len
          val dArr = ensureDictGrow (ds, !dictPos + len)
          fun go (0, dp) = dictPos := dp
            | go (k, dp) =
                let
                  val idx = dp - dist - 1
                  val b = Word8Array.sub (dArr, if idx < 0 then idx + dictSize else idx)
                  val dp' = dp + 1
                in
                  Word8Array.update (dArr, dp, b);
                  ByteBuf.pushByte (out, b);
                  go (k - 1, if dp' >= dictSize then 0 else dp')
                end
        in
          go (len, !dictPos);
          advanceDictFilled (ds, len);
          posLo := Word.toInt (Word.andb (Word.fromInt (!posLo + len), 0w15))
        end

      fun getVecByte idx = Word8Vector.sub (srcVec, idx)

      fun loop () =
        let
          val atTargetSize =
            case uncompOpt of
              NONE => false
            | SOME u =>
                if !uncompRemFast > 0 then false
                else IntInf.>= (!chunkOut, u)
        in
          if atTargetSize then
            if !code = 0w0 then ()
            else if requireExactEnd then
              fail ("LZMA-STREAM", "LZMA2 chunk did not terminate with zero range coder state", !pos - baseOff)
            else
              let val gotEopm = decodeOneSymbol (ds, getVecByte, pos, stopOff, baseOff, range, code, true, false, onLit, onMatch)
              in if gotEopm then () else fail ("LZMA-STREAM", "expected EOPM at end of LZMA stream", !pos - baseOff) end
          else
            let val gotEopm = decodeOneSymbol (ds, getVecByte, pos, stopOff, baseOff, range, code, false, requireExactEnd, onLit, onMatch)
            in if gotEopm then () else loop () end
        end

      val () = loop ()
      val () =
        case uncompOpt of
          SOME u =>
            if !chunkOut <> u then
              fail ("LZMA-SIZE", "LZMA decoded size disagrees with header", !pos - baseOff)
            else ()
        | NONE =>
            if !code <> 0w0 then
              fail ("LZMA-STREAM", "non-zero LZMA range coder state after EOPM", !pos - baseOff)
            else ()
      val () =
        if requireExactEnd then
          if !code <> 0w0 orelse !pos <> stopOff then
            fail ("LZMA-STREAM", "LZMA2 chunk did not terminate cleanly at exact packSize", !pos - baseOff)
          else ()
        else ()
    in
      {data = ByteBuf.toVector out, consumed = !pos - baseOff}
    end

  (* ===================================================================== *)
  (* Constant-Memory Incremental Streaming LZMA1 Decoder                   *)
  (* ===================================================================== *)

  type stream_dec = {
    ds : dec_state,
    uncompOpt : IntInf.int option,
    maxOut : IntInf.int option,
    rcInit : bool ref,
    range : Word32.word ref,
    code : Word32.word ref,
    produced : IntInf.int ref,
    finished : bool ref,
    inBuf : Word8Array.array,
    inLen : int ref,
    outBuf : Word8Array.array
  }

  val kStreamOutCap = 8192

  fun newStreamDec (ds : dec_state, uncompOpt : IntInf.int option, maxOut : IntInf.int option) : stream_dec = {
    ds = ds,
    uncompOpt = uncompOpt,
    maxOut = maxOut,
    rcInit = ref false,
    range = ref (0wxFFFFFFFF : Word32.word),
    code = ref (0w0 : Word32.word),
    produced = ref (IntInf.fromInt 0),
    finished = ref false,
    inBuf = Word8Array.array (64, 0w0),
    inLen = ref 0,
    outBuf = Word8Array.array (kStreamOutCap, 0w0)
  }

  fun streamDecFinished (sd : stream_dec) : bool = !(#finished sd)

  fun feedStreamDec (sd : stream_dec,
                     srcVec : Word8Vector.vector, baseOff : int, sliceLen : int,
                     emit : Word8VectorSlice.slice -> unit)
      : {consumed : int, emitted : IntInf.int, finished : bool} =
    if !(#finished sd) then {consumed = 0, emitted = IntInf.fromInt 0, finished = true}
    else
      let
        val ds = #ds sd
        val uncompOpt = #uncompOpt sd
        val maxOut = #maxOut sd
        val rangeR = #range sd
        val codeR = #code sd
        val prodR = #produced sd
        val finR = #finished sd
        val inBuf = #inBuf sd
        val inLenR = #inLen sd
        val outBuf = #outBuf sd
        val outPos = ref 0
        val emittedHere = ref (IntInf.fromInt 0)
        val stopOff = baseOff + sliceLen
        val srcPos = ref baseOff

        val dictSize = #dictSize ds
        val dictPos = #dictPos ds
        val dictFilled = #dictFilled ds
        val posLo = #posLo ds

        fun flushOut () =
          let val n = !outPos
          in
            if n > 0 then
              let val vec = Word8ArraySlice.vector (Word8ArraySlice.slice (outBuf, 0, SOME n))
              in outPos := 0; emit (Word8VectorSlice.full vec) end
            else ()
          end

        fun checkAndAdvanceOut (addN : int) =
          let
            val nextProd = IntInf.+ (!prodR, IntInf.fromInt addN)
            val () =
              case maxOut of
                NONE => ()
              | SOME lim =>
                  if IntInf.> (nextProd, lim) then
                    fail ("OUTPUT-LIMIT", "LZMA decompressed output exceeds maxOutput limit", !srcPos - baseOff)
                  else ()
            val () =
              case uncompOpt of
                NONE => ()
              | SOME u =>
                  if IntInf.> (nextProd, u) then
                    fail ("LZMA-SIZE", "LZMA match exceeds declared uncompressedSize", !srcPos - baseOff)
                  else ()
          in
            prodR := nextProd;
            emittedHere := IntInf.+ (!emittedHere, IntInf.fromInt addN)
          end

        fun pushOutByte b =
          let
            val () = if !outPos >= kStreamOutCap then flushOut () else ()
            val op0 = !outPos
          in
            Word8Array.update (outBuf, op0, b);
            outPos := op0 + 1
          end

        fun onLit (b : Word8.word) =
          let
            val () = checkAndAdvanceOut 1
            val dp = !dictPos
            val dArr = ensureDictGrow (ds, dp + 1)
            val dp' = dp + 1
          in
            Word8Array.update (dArr, dp, b);
            dictPos := (if dp' >= dictSize then 0 else dp');
            if !dictFilled < dictSize then dictFilled := !dictFilled + 1 else ();
            posLo := Word.toInt (Word.andb (Word.fromInt (!posLo + 1), 0w15));
            pushOutByte b
          end

        fun onMatch (dist : int, len : int) =
          let
            val () = checkAndAdvanceOut len
            val dArr = ensureDictGrow (ds, !dictPos + len)
            fun go (0, dp) = dictPos := dp
              | go (k, dp) =
                  let
                    val idx = dp - dist - 1
                    val b = Word8Array.sub (dArr, if idx < 0 then idx + dictSize else idx)
                    val dp' = dp + 1
                  in
                    Word8Array.update (dArr, dp, b);
                    pushOutByte b;
                    go (k - 1, if dp' >= dictSize then 0 else dp')
                  end
          in
            go (len, !dictPos);
            advanceDictFilled (ds, len);
            posLo := Word.toInt (Word.andb (Word.fromInt (!posLo + len), 0w15))
          end

        fun checkAtTarget () : bool =
          case uncompOpt of
            NONE => false
          | SOME u => IntInf.>= (!prodR, u)

        (* Step 1: initialize 5-byte range coder header *)
        val () =
          if not (!(#rcInit sd)) then
            let
              val cur = !inLenR
              val take = Int.min (5 - cur, stopOff - !srcPos)
              val () =
                if take > 0 then
                  (Word8ArraySlice.copyVec {
                     src = Word8VectorSlice.slice (srcVec, !srcPos, SOME take),
                     dst = inBuf,
                     di = cur
                   };
                   srcPos := !srcPos + take;
                   inLenR := cur + take)
                else ()
            in
              if !inLenR = 5 then
                (if Word8Array.sub (inBuf, 0) <> 0w0 then
                   fail ("LZMA-STREAM", "non-zero LZMA range coder lead byte", 0)
                 else ();
                 codeR := Binary.getU32BEArr (inBuf, 1);
                 rangeR := (0wxFFFFFFFF : Word32.word);
                 #rcInit sd := true;
                 inLenR := 0;
                 if checkAtTarget () andalso !codeR = 0w0 then finR := true else ())
              else ()
            end
          else ()

        fun getArrByte idx = Word8Array.sub (inBuf, idx)
        fun getVecByte idx = Word8Vector.sub (srcVec, idx)

        (* Step 2: decode symbols across inBuf and srcVec *)
        fun stepOne (getB, curPosR, endPos, errBase) : bool =
          if !finR then false
          else if checkAtTarget () then
            if !codeR = 0w0 then (finR := true; false)
            else
              let val gotEopm = decodeOneSymbol (ds, getB, curPosR, endPos, errBase, rangeR, codeR, true, false, onLit, onMatch)
              in
                if gotEopm then (finR := true; false)
                else fail ("LZMA-STREAM", "expected EOPM at end of LZMA stream", !curPosR - errBase)
              end
          else
            let val gotEopm = decodeOneSymbol (ds, getB, curPosR, endPos, errBase, rangeR, codeR, false, false, onLit, onMatch)
            in
              if gotEopm then
                (case uncompOpt of
                   SOME u =>
                     if !prodR <> u then
                       fail ("LZMA-SIZE", "LZMA decoded size disagrees with header", !curPosR - errBase)
                     else ()
                 | NONE => ();
                 finR := true;
                 false)
              else if checkAtTarget () andalso !codeR = 0w0 then (finR := true; false)
              else true
            end

        fun drainInBuf () =
          let
            val oldLen = !inLenR
            val pulled = Int.min (64 - oldLen, stopOff - !srcPos)
            val () =
              if pulled > 0 then
                (Word8ArraySlice.copyVec {
                   src = Word8VectorSlice.slice (srcVec, !srcPos, SOME pulled),
                   dst = inBuf,
                   di = oldLen
                 };
                 srcPos := !srcPos + pulled)
              else ()
            val bufLen = oldLen + pulled
            val cur = ref 0
            fun lp () =
              if !finR then ()
              else if !cur >= oldLen andalso !srcPos < stopOff then ()
              else
                let
                  val rem = bufLen - !cur
                  val expectEopm = checkAtTarget () andalso !codeR <> 0w0
                  val canRun =
                    if checkAtTarget () andalso !codeR = 0w0 then true
                    else if rem >= kReqInputMax then true
                    else tryOneSymbolWith (ds, getArrByte, !cur, bufLen, !rangeR, !codeR, expectEopm)
                in
                  if canRun then
                    (ignore (stepOne (getArrByte, cur, bufLen, 0)); lp ())
                  else ()
                end
            val () = lp ()
            val c = !cur
          in
            if !finR then
              let
                val usedFromPulled = Int.max (0, c - oldLen)
                val unusedFromPulled = pulled - usedFromPulled
              in
                srcPos := !srcPos - unusedFromPulled;
                inLenR := 0
              end
            else if c >= oldLen andalso !srcPos < stopOff then
              let val rem = bufLen - c
              in
                srcPos := !srcPos - rem;
                inLenR := 0
              end
            else
              let val rem = bufLen - c
              in
                if rem > 0 andalso c > 0 then
                  Word8ArraySlice.copy {
                    src = Word8ArraySlice.slice (inBuf, c, SOME rem),
                    dst = inBuf,
                    di = 0
                  }
                else ();
                inLenR := rem
              end
          end

        fun fastPath () =
          if !finR orelse stopOff - !srcPos < kReqInputMax then ()
          else (ignore (stepOne (getVecByte, srcPos, stopOff, baseOff)); fastPath ())

        val () =
          if !(#rcInit sd) andalso not (!finR) then
            (if !inLenR > 0 then drainInBuf () else ();
             if not (!finR) andalso !inLenR = 0 then
               (fastPath ();
                if not (!finR) then drainInBuf () else ())
             else ())
          else ()
        val () = flushOut ()
      in
        {consumed = !srcPos - baseOff, emitted = !emittedHere, finished = !finR}
      end

  fun finishStreamDec (sd : stream_dec) : unit =
    if !(#finished sd) then ()
    else fail ("TRUNCATED", "incomplete LZMA stream at EOF", 0)

  (* ===================================================================== *)
  (* LZMA1 Encoder (supports both full raw stream and sliding-history block)*)
  (* ===================================================================== *)

  fun getPosSlot (dist : int) : int =
    if dist < 4 then dist
    else
      let
        fun bitLen (0, acc) = acc
          | bitLen (x, acc) = bitLen (x div 2, acc + 1)
        val b = bitLen (dist, 0) - 1
        val top2 = Word.toInt (Word.andb (Word.>> (Word.fromInt dist, Word.fromInt (b - 1)), 0w1))
      in b * 2 + top2 end

  (* Encode bytes `input[startPos .. inputLen - 1]` with `input[0 .. startPos - 1]`
     available as sliding-window dictionary history (posState/outLo offset by `posBias`
     when `startPos` has shifted). *)
  fun encodeSpan {props : props, level : Deflate.level, writeEndMarker : bool,
                  input : Word8Vector.vector, startPos : int, posBias : IntInf.int} : Word8Vector.vector =
    let
      val {lc, lp, pb, dictSize} = props
      val dictSize = validateEncodeProps props
      val inputLen = Word8Vector.length input
      val blockLen = inputLen - startPos
      val out = ByteBuf.new (Int.max (64, blockLen div 2 + 64))

      val low = ref (0w0 : Word64.word)
      val range = ref (0wxFFFFFFFF : Word32.word)
      val cache = ref (0w0 : Word8.word)
      val cacheSize = ref 1

      fun shiftLow () =
        let
          val lo32 = Word64.andb (!low, 0wxFFFFFFFF)
          val hi = Word64.toInt (Word64.>> (!low, 0w32))
        in
          if Word64.< (lo32, 0wxFF000000) orelse hi <> 0 then
            let
              val firstByte = Word8.fromInt ((Word8.toInt (!cache) + hi) mod 256)
              val fillByte = if hi <> 0 then 0wx00 else 0wxFF
              fun emitFill 0 = ()
                | emitFill k = (ByteBuf.pushByte (out, fillByte); emitFill (k - 1))
            in
              ByteBuf.pushByte (out, firstByte);
              emitFill (!cacheSize - 1);
              cache := Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (lo32, 0w24), 0wxFF)));
              cacheSize := 1
            end
          else
            cacheSize := !cacheSize + 1;
          low := Word64.<< (Word64.andb (!low, 0wx00FFFFFF), 0w8)
        end

      fun encodeBit (probs : int array, idx : int, bit : int) =
        let
          val p = Array.sub (probs, idx)
          val bound = Word32.* (Word32.>> (!range, 0w11), Word32.fromInt p)
        in
          if bit = 0 then
            (range := bound;
             Array.update (probs, idx, p + ((2048 - p) div 32)))
          else
            (low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge bound));
             range := Word32.- (!range, bound);
             Array.update (probs, idx, p - (p div 32)));
          if Word32.< (!range, kTopValue) then
            (range := Word32.<< (!range, 0w8); shiftLow ())
          else ()
        end

      fun encodeBitTree (probs : int array, base : int, numBits : int, sym : int) =
        let
          fun go (0, _) = ()
            | go (k, m) =
                let val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt sym, Word.fromInt (k - 1)), 0w1))
                in encodeBit (probs, base + m, bit); go (k - 1, m * 2 + bit) end
        in go (numBits, 1) end

      fun encodeReverseBitTree (probs : int array, base : int, numBits : int, sym : int) =
        let
          fun go (0, _, _) = ()
            | go (k, m, s) =
                let val bit = s mod 2
                in encodeBit (probs, base + m, bit); go (k - 1, m * 2 + bit, s div 2) end
        in go (numBits, 1, sym) end

      fun encodeDirectBits (v : Word32.word, numBits : int) =
        let
          fun go i =
            if i < 0 then ()
            else
              let
                val r = Word32.>> (!range, 0w1)
                val () = range := r
                val bit = Word32.andb (Word32.>> (v, Word.fromInt i), 0w1)
              in
                if bit <> 0w0 then low := Word64.+ (!low, Word64.fromLarge (Word32.toLarge r)) else ();
                if Word32.< (!range, kTopValue) then (range := Word32.<< (!range, 0w8); shiftLow ()) else ();
                go (i - 1)
              end
        in go (numBits - 1) end

      val isMatch = Array.array (192, kProbInit)
      val isRep = Array.array (12, kProbInit)
      val isRepG0 = Array.array (12, kProbInit)
      val isRepG1 = Array.array (12, kProbInit)
      val isRepG2 = Array.array (12, kProbInit)
      val isRep0Long = Array.array (192, kProbInit)
      val posSlot = Array.array (256, kProbInit)
      val specPos = Array.array (115, kProbInit)
      val alignProbs = Array.array (16, kProbInit)
      val lenProbs = mkLenProbs ()
      val repLenProbs = mkLenProbs ()

      fun encodeLen (lpRec : len_probs, posState : int, len : int) =
        let val v = len - 2
        in
          if v < 8 then
            (encodeBit (#choice lpRec, 0, 0); encodeBitTree (#low lpRec, posState * 8, 3, v))
          else if v < 16 then
            (encodeBit (#choice lpRec, 0, 1); encodeBit (#choice lpRec, 1, 0);
             encodeBitTree (#mid lpRec, posState * 8, 3, v - 8))
          else
            (encodeBit (#choice lpRec, 0, 1); encodeBit (#choice lpRec, 1, 1);
             encodeBitTree (#high lpRec, 0, 8, v - 16))
        end

      val numLitStates = pow2 (lc + lp)
      val litProbs = Array.array (0x300 * numLitStates, kProbInit)
      val lpMod = pow2 lp
      val pbMod = pow2 pb
      val lpMaskW = Word.fromInt (lpMod - 1)
      val pbMaskW = Word.fromInt (pbMod - 1)
      val biasLp = IntInf.toInt (IntInf.rem (posBias, IntInf.fromInt lpMod))
      val biasPb = IntInf.toInt (IntInf.rem (posBias, IntInf.fromInt pbMod))

      fun encodeLiteral (p : int, st : int, rep0 : int) =
        let
          val b = Word8.toInt (Word8Vector.sub (input, p))
          val prevB = if p = 0 then 0 else Word8.toInt (Word8Vector.sub (input, p - 1))
          val outLo = Word.toInt (Word.andb (Word.fromInt (biasLp + p), lpMaskW))
          val litState =
            Word.toInt (Word.orb (Word.<< (Word.fromInt outLo, Word.fromInt lc),
                                  Word.>> (Word.fromInt prevB, Word.fromInt (8 - lc))))
          val base = litState * 0x300
          fun normalLoop (i, sym) =
            if i < 0 then ()
            else
              let val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt i), 0w1))
              in encodeBit (litProbs, base + sym, bit); normalLoop (i - 1, sym * 2 + bit) end
          fun matchLoop (i, sym, mb) =
            if i < 0 then ()
            else
              let
                val matchBit = (mb div 128) mod 2
                val mb' = (mb * 2) mod 256
                val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt i), 0w1))
              in
                encodeBit (litProbs, base + (1 + matchBit) * 256 + sym, bit);
                if bit <> matchBit then normalLoop (i - 1, sym * 2 + bit)
                else matchLoop (i - 1, sym * 2 + bit, mb')
              end
        in
          if st < 7 then normalLoop (7, 1)
          else matchLoop (7, 1, Word8.toInt (Word8Vector.sub (input, p - rep0 - 1)))
        end

      val (maxChain, goodLen) =
        case level of
          Deflate.Store => (0, 0)
        | Deflate.Fast => (8, 32)
        | Deflate.Default => (32, 128)
        | Deflate.Best => (128, 273)

      val useHash = maxChain > 0 andalso inputLen >= 3
      val hashSize = if useHash then 65536 else 0
      val prevCap =
        if not useHash then 0
        else
          let
            val capLim = Int.min (dictSize, Int.min (1048576, Int.max (4096, inputLen)))
            fun p2 k = if k >= capLim orelse k >= 1048576 then k else p2 (k * 2)
          in p2 4096 end
      val prevMaskW = Word.fromInt (if prevCap > 0 then prevCap - 1 else 0)
      val head = Array.array (hashSize, ~1)
      val prev = Array.array (prevCap, ~1)

      fun hash3 p =
        let
          val w0 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p)))
          val w1 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p + 1)))
          val w2 = Word.fromInt (Word8.toInt (Word8Vector.sub (input, p + 2)))
          val h = Word.xorb (Word.xorb (Word.<< (w0, 0w8), Word.<< (w1, 0w4)), w2)
        in Word.toInt (Word.andb (h, 0w65535)) end

      fun insertPos p =
        if not useHash orelse p + 2 >= inputLen then ()
        else
          let val h = hash3 p
              val slot = Word.toInt (Word.andb (Word.fromInt p, prevMaskW))
          in Array.update (prev, slot, Array.sub (head, h)); Array.update (head, h, p) end

      (* Pre-index any sliding history before startPos *)
      val () =
        if useHash andalso startPos > 0 then
          let
            val histBegin = Int.max (0, startPos - dictSize)
            fun pre i = if i >= startPos then () else (insertPos i; pre (i + 1))
          in pre histBegin end
        else ()

      fun measure (a, b, maxL) =
        let fun go k = if k >= maxL then maxL else if Word8Vector.sub (input, a + k) = Word8Vector.sub (input, b + k) then go (k + 1) else k
        in go 0 end

      fun findBestMatch p =
        if not useHash orelse p + 2 >= inputLen then (0, 0)
        else
          let
            val h = hash3 p
            val maxL = Int.min (273, inputLen - p)
            val b0 = Word8Vector.sub (input, p)
            val b1 = Word8Vector.sub (input, p + 1)
            val b2 = Word8Vector.sub (input, p + 2)
            fun walk (cand, steps, bl, bd) =
              if cand < 0 orelse steps >= maxChain orelse p - cand > dictSize then (bl, bd)
              else
                let
                  val nextCand = Array.sub (prev, Word.toInt (Word.andb (Word.fromInt cand, prevMaskW)))
                  val (bl', bd') =
                    if bl >= 3 andalso Word8Vector.sub (input, cand + bl) <> Word8Vector.sub (input, p + bl) then (bl, bd)
                    else if Word8Vector.sub (input, cand) = b0 andalso
                            Word8Vector.sub (input, cand + 1) = b1 andalso
                            Word8Vector.sub (input, cand + 2) = b2 then
                      let val ml = 3 + measure (cand + 3, p + 3, maxL - 3)
                      in if ml > bl then (ml, p - cand - 1) else (bl, bd) end
                    else (bl, bd)
                in
                  if bl' >= maxL orelse bl' >= goodLen orelse nextCand >= cand then (bl', bd')
                  else walk (nextCand, steps + 1, bl', bd')
                end
          in walk (Array.sub (head, h), 0, 0, 0) end

      fun insertSpan (p, n) =
        let fun go k = if k >= n then () else (insertPos (p + k); go (k + 1))
        in go 0 end

      fun encodeDist (dist : int, len : int) =
        let
          val ps = getPosSlot dist
          val () = encodeBitTree (posSlot, lenToPosState len * 64, 6, ps)
        in
          if ps >= 4 then
            let
              val numBits = (ps div 2) - 1
              val baseDist = Word.toInt (Word.<< (Word.fromInt (2 + (ps mod 2)), Word.fromInt numBits))
              val rem = dist - baseDist
            in
              if ps < 14 then encodeReverseBitTree (specPos, baseDist - ps, numBits, rem)
              else (encodeDirectBits (Word32.>> (Word32.fromInt rem, 0w4), numBits - 4);
                    encodeReverseBitTree (alignProbs, 0, 4, rem mod 16))
            end
          else ()
        end

      fun loop (p : int, st : int, rep0 : int, rep1 : int, rep2 : int, rep3 : int) : int =
        if p >= inputLen then st
        else
          let
            val posState = Word.toInt (Word.andb (Word.fromInt (biasPb + p), pbMaskW))
            val stPos = st * 16 + posState
            val maxL = Int.min (273, inputLen - p)
            fun repMatchLen r =
              if p <= r orelse r >= dictSize then 0
              else measure (p - r - 1, p, maxL)
            val rl0 = if maxChain = 0 then 0 else repMatchLen rep0
            val rl1 = if maxChain = 0 then 0 else repMatchLen rep1
            val rl2 = if maxChain = 0 then 0 else repMatchLen rep2
            val rl3 = if maxChain = 0 then 0 else repMatchLen rep3
            val (bestRepIdx, bestRepLen) =
              let
                val (i1, l1) = if rl1 > rl0 then (1, rl1) else (0, rl0)
                val (i2, l2) = if rl2 > l1 then (2, rl2) else (i1, l1)
              in if rl3 > l2 then (3, rl3) else (i2, l2) end
            val (ml, mdist) = findBestMatch p
            val () = insertPos p
          in
            if bestRepLen >= 2 andalso bestRepLen >= ml then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 1);
               if bestRepIdx = 0 then
                 (encodeBit (isRepG0, st, 0);
                  encodeBit (isRep0Long, stPos, 1);
                  encodeLen (repLenProbs, posState, bestRepLen);
                  insertSpan (p + 1, bestRepLen - 1);
                  loop (p + bestRepLen, stateAfterRep st, rep0, rep1, rep2, rep3))
               else
                 let
                   val () = encodeBit (isRepG0, st, 1)
                   val (r0, r1, r2, r3) =
                     if bestRepIdx = 1 then (encodeBit (isRepG1, st, 0); (rep1, rep0, rep2, rep3))
                     else if bestRepIdx = 2 then (encodeBit (isRepG1, st, 1); encodeBit (isRepG2, st, 0); (rep2, rep0, rep1, rep3))
                     else (encodeBit (isRepG1, st, 1); encodeBit (isRepG2, st, 1); (rep3, rep0, rep1, rep2))
                 in
                   encodeLen (repLenProbs, posState, bestRepLen);
                   insertSpan (p + 1, bestRepLen - 1);
                   loop (p + bestRepLen, stateAfterRep st, r0, r1, r2, r3)
                 end)
            else if ml >= 3 then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 0);
               encodeLen (lenProbs, posState, ml);
               encodeDist (mdist, ml);
               insertSpan (p + 1, ml - 1);
               loop (p + ml, stateAfterMatch st, mdist, rep0, rep1, rep2))
            else if rl0 >= 1 andalso p > rep0 andalso rep0 < dictSize then
              (encodeBit (isMatch, stPos, 1);
               encodeBit (isRep, st, 1);
               encodeBit (isRepG0, st, 0);
               encodeBit (isRep0Long, stPos, 0);
               loop (p + 1, stateAfterShortRep st, rep0, rep1, rep2, rep3))
            else
              (encodeBit (isMatch, stPos, 0);
               encodeLiteral (p, st, rep0);
               loop (p + 1, stateAfterLit st, rep0, rep1, rep2, rep3))
          end

      val finalSt = loop (startPos, 0, 0, 0, 0, 0)
      val () =
        if writeEndMarker then
          let
            val posState = Word.toInt (Word.andb (Word.fromInt (biasPb + inputLen), pbMaskW))
            val stPos = finalSt * 16 + posState
          in
            encodeBit (isMatch, stPos, 1);
            encodeBit (isRep, finalSt, 0);
            encodeLen (lenProbs, posState, 2);
            encodeBitTree (posSlot, 0, 6, 63);
            encodeDirectBits (0wx03FFFFFF, 26);
            encodeReverseBitTree (alignProbs, 0, 4, 15)
          end
        else ()
      val () = (shiftLow (); shiftLow (); shiftLow (); shiftLow (); shiftLow ())
    in
      ByteBuf.toVector out
    end
end
