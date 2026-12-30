(* Internal bit-accurate ITU-T G.711 (u-Law & A-Law), IMA/DVI ADPCM, and
   Microsoft ADPCM audio codecs for lib/wav (docs/plans/lib/audio.md, M6). *)
structure WavCodecs =
struct
  fun clamp (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  (* ---- ITU-T G.711 u-Law (Table 2a) ---- *)

  val ulawDecodeTable : int vector =
    Vector.tabulate (256, fn u0 =>
      let
        val u = Word.toInt (Word.xorb (Word.fromInt u0, 0wxFF))
        val sign = u div 128
        val exp = (u div 16) mod 8
        val mant = u mod 16
        val mag = Word.toInt (Word.<< (Word.fromInt (mant * 8 + 0x84), Word.fromInt exp)) - 0x84
      in if sign <> 0 then ~mag else mag end)

  fun decodeUlawByte (b : Word8.word) : int =
    Vector.sub (ulawDecodeTable, Word8.toInt b)

  fun encodeUlawSample (pcm : int) : Word8.word =
    let
      val (sign, mag0) = if pcm < 0 then (0x80, ~pcm) else (0x00, pcm)
      val mag = Int.min (32635, mag0) + 0x84
      val exp =
        if mag >= 0x4000 then 7
        else if mag >= 0x2000 then 6
        else if mag >= 0x1000 then 5
        else if mag >= 0x0800 then 4
        else if mag >= 0x0400 then 3
        else if mag >= 0x0200 then 2
        else if mag >= 0x0100 then 1
        else 0
      val mant = Word.toInt (Word.andb (Word.>> (Word.fromInt mag, Word.fromInt (exp + 3)), 0wx0F))
      val raw = sign + exp * 16 + mant
    in Word8.fromInt (Word.toInt (Word.xorb (Word.fromInt raw, 0wxFF))) end

  (* ---- ITU-T G.711 A-Law (Table 1a) ---- *)

  val alawDecodeTable : int vector =
    Vector.tabulate (256, fn a0 =>
      let
        val a = Word.toInt (Word.xorb (Word.fromInt a0, 0wx55))
        val pos = a >= 128
        val exp = (a div 16) mod 8
        val mant = a mod 16
        val mag =
          if exp = 0 then mant * 16 + 8
          else Word.toInt (Word.<< (Word.fromInt (mant * 16 + 0x108), Word.fromInt (exp - 1)))
      in if pos then mag else ~mag end)

  fun decodeAlawByte (b : Word8.word) : int =
    Vector.sub (alawDecodeTable, Word8.toInt b)

  fun encodeAlawSample (pcm : int) : Word8.word =
    let
      val (sign, mag0) = if pcm >= 0 then (0x80, pcm) else (0x00, ~pcm - 1)
      val mag = Int.min (32767, Int.max (0, mag0))
      val (exp, mant) =
        if mag >= 0x4000 then (7, (mag div 1024) mod 16)
        else if mag >= 0x2000 then (6, (mag div 512) mod 16)
        else if mag >= 0x1000 then (5, (mag div 256) mod 16)
        else if mag >= 0x0800 then (4, (mag div 128) mod 16)
        else if mag >= 0x0400 then (3, (mag div 64) mod 16)
        else if mag >= 0x0200 then (2, (mag div 32) mod 16)
        else if mag >= 0x0100 then (1, (mag div 16) mod 16)
        else (0, (mag div 16) mod 16)
      val raw = sign + exp * 16 + mant
    in Word8.fromInt (Word.toInt (Word.xorb (Word.fromInt raw, 0wx55))) end

  (* ---- IMA / DVI ADPCM (Format Tag 0x0011, mono & multi-channel) ---- *)

  val imaStepTable : int vector = Vector.fromList [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31,
    34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
    157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
    724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024,
    3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767
  ]

  val imaIndexTable : int vector = Vector.fromList [
    ~1, ~1, ~1, ~1, 2, 4, 6, 8,
    ~1, ~1, ~1, ~1, 2, 4, 6, 8
  ]

  fun imaStepNibble (pred : int, idx : int, code : int) : int * int =
    let
      val step = Vector.sub (imaStepTable, idx)
      val d0 = step div 8
      val d1 = if (code div 4) mod 2 = 1 then d0 + step else d0
      val d2 = if (code div 2) mod 2 = 1 then d1 + step div 2 else d1
      val diff = if code mod 2 = 1 then d2 + step div 4 else d2
      val pred' = clamp (~32768, 32767, if code >= 8 then pred - diff else pred + diff)
      val idx' = clamp (0, 88, idx + Vector.sub (imaIndexTable, code))
    in (pred', idx') end

  fun imaEncodeNibble (pred : int, idx : int, target : int) : int * int * int =
    let
      val step = Vector.sub (imaStepTable, idx)
      val diff0 = target - pred
      val (signBit, diff1) = if diff0 < 0 then (8, ~diff0) else (0, diff0)
      val (b2, diff2) = if diff1 >= step then (4, diff1 - step) else (0, diff1)
      val half = step div 2
      val (b1, diff3) = if diff2 >= half then (2, diff2 - half) else (0, diff2)
      val quarter = step div 4
      val b0 = if diff3 >= quarter then 1 else 0
      val code = signBit + b2 + b1 + b0
      val (pred', idx') = imaStepNibble (pred, idx, code)
    in (code, pred', idx') end

  fun decodeImaAdpcm {channels : int, blockAlign : int, samplesPerBlock : int, maxFrames : int option, data : Word8Vector.vector, dataOff : int, dataLen : int} : Word8Vector.vector * int =
    if channels < 1 orelse blockAlign < 4 * channels orelse dataLen <= 0 then
      (Word8Vector.fromList [], 0)
    else
    let
      val maxSpb = 1 + ((blockAlign - 4 * channels) div (4 * channels)) * 8
      val spb = if samplesPerBlock > 0 then Int.min (samplesPerBlock, maxSpb) else maxSpb
      val fullBlocks = dataLen div blockAlign
      val tailBytes = dataLen mod blockAlign
      val tailFrames =
        if tailBytes >= 4 * channels then
          let val remWords = (tailBytes - 4 * channels) div (4 * channels)
          in Int.min (spb, 1 + remWords * 8) end
        else 0
      val rawFramesInf = IntInf.+ (IntInf.* (IntInf.fromInt fullBlocks, IntInf.fromInt spb), IntInf.fromInt tailFrames)
      val totalFramesInf =
        case maxFrames of
          SOME m => IntInf.min (IntInf.fromInt (Int.max (0, m)), rawFramesInf)
        | NONE => rawFramesInf
      val totalFrames = IntInf.toInt totalFramesInf
    in
      if totalFrames <= 0 then (Word8Vector.fromList [], 0)
      else
      let
      val out = Word8Array.array (totalFrames * channels * 2, 0w0)
      val preds = Array.array (channels, 0)
      val idxs = Array.array (channels, 0)

      fun putS16 (fr, c, s) =
        if fr < totalFrames then Binary.setU16LE (out, (fr * channels + c) * 2, s) else ()

      fun decodeBlock (_, bOff, bBytes, outStart) =
        if bBytes < 4 * channels orelse outStart >= totalFrames then ()
        else
          let
            fun initCh c =
              if c >= channels then ()
              else
                let
                  val p = Binary.getI16LE (data, bOff + c * 4)
                  val ix = clamp (0, 88, Word8.toInt (Word8Vector.sub (data, bOff + c * 4 + 2)))
                in
                  Array.update (preds, c, p);
                  Array.update (idxs, c, ix);
                  putS16 (outStart, c, p);
                  initCh (c + 1)
                end
            val () = initCh 0
            val groups = Int.min ((spb - 1) div 8, (bBytes - 4 * channels) div (4 * channels))
            fun lpGroup (g, frBase) =
              if g >= groups orelse frBase >= totalFrames then ()
              else
                let
                  val gOff = bOff + 4 * channels + g * 4 * channels
                  fun lpCh c =
                    if c >= channels then ()
                    else
                      let
                        val cOff = gOff + c * 4
                        fun lpByte (bi, p, ix) =
                          if bi >= 4 then (Array.update (preds, c, p); Array.update (idxs, c, ix))
                          else
                            let
                              val b = Word8.toInt (Word8Vector.sub (data, cOff + bi))
                              val lo = b mod 16
                              val hi = b div 16
                              val (p1, ix1) = imaStepNibble (p, ix, lo)
                              val (p2, ix2) = imaStepNibble (p1, ix1, hi)
                              val () = putS16 (frBase + bi * 2, c, p1)
                              val () = putS16 (frBase + bi * 2 + 1, c, p2)
                            in lpByte (bi + 1, p2, ix2) end
                      in lpByte (0, Array.sub (preds, c), Array.sub (idxs, c)); lpCh (c + 1) end
                in lpCh 0; lpGroup (g + 1, frBase + 8) end
          in lpGroup (0, outStart + 1) end

      fun lpBlocks b =
        if b >= fullBlocks then
          if tailFrames > 0 then decodeBlock (b, dataOff + b * blockAlign, tailBytes, b * spb) else ()
        else (decodeBlock (b, dataOff + b * blockAlign, blockAlign, b * spb); lpBlocks (b + 1))
      val () = lpBlocks 0
      in (Word8Array.vector out, totalFrames) end
    end

  fun encodeImaAdpcm {channels : int, blockAlign : int, audio : Audio.t} : Word8Vector.vector * int =
    let
      val groups = (blockAlign - 4 * channels) div (4 * channels)
      val spb = 1 + groups * 8
      val slackBytes = blockAlign - (4 * channels + groups * 4 * channels)
      val frames = Audio.frameCount audio
      val numBlocks = if frames = 0 then 0 else (frames + spb - 1) div spb
      val out = ByteBuf.new (numBlocks * blockAlign)
      val idxs = Array.array (channels, 0)
      fun sampleAt (fr, c) = if fr < frames then Audio.getSampleS16 (audio, fr, c) else 0

      fun bestStepIdx (diff : int) : int =
        let
          val ad = Int.abs diff
          fun find i = if i >= 88 orelse Vector.sub (imaStepTable, i) >= ad then i else find (i + 1)
        in find 0 end

      fun encBlock b =
        if b >= numBlocks then ()
        else
          let
            val f0 = b * spb
            val preds = Array.tabulate (channels, fn c => sampleAt (f0, c))
            val () =
              if b = 0 then
                let fun lp c = if c >= channels then () else (Array.update (idxs, c, bestStepIdx (sampleAt (f0 + 1, c) - sampleAt (f0, c))); lp (c + 1))
                in lp 0 end
              else ()
            fun pushHdr c =
              if c >= channels then ()
              else (
                ByteBuf.pushU16LE (out, Array.sub (preds, c));
                ByteBuf.pushIntByte (out, Array.sub (idxs, c));
                ByteBuf.pushByte (out, 0w0);
                pushHdr (c + 1)
              )
            val () = pushHdr 0
            fun lpGroup g =
              if g >= groups then ()
              else
                let
                  val frBase = f0 + 1 + g * 8
                  fun lpCh c =
                    if c >= channels then ()
                    else
                      let
                        fun lpByte (bi, p, ix) =
                          if bi >= 4 then (Array.update (preds, c, p); Array.update (idxs, c, ix))
                          else
                            let
                              val (lo, p1, ix1) = imaEncodeNibble (p, ix, sampleAt (frBase + bi * 2, c))
                              val (hi, p2, ix2) = imaEncodeNibble (p1, ix1, sampleAt (frBase + bi * 2 + 1, c))
                              val () = ByteBuf.pushIntByte (out, lo + hi * 16)
                            in lpByte (bi + 1, p2, ix2) end
                      in lpByte (0, Array.sub (preds, c), Array.sub (idxs, c)); lpCh (c + 1) end
                in lpCh 0; lpGroup (g + 1) end
            val () = lpGroup 0
            val () = if slackBytes > 0 then ByteBuf.pushZeros (out, slackBytes) else ()
          in encBlock (b + 1) end
      val () = encBlock 0
    in (ByteBuf.toVector out, spb) end

  (* ---- Microsoft ADPCM (Format Tag 0x0002, mono & stereo) ---- *)

  val msDefaultCoeffs : (int * int) vector = Vector.fromList [
    (256, 0), (512, ~256), (0, 0), (192, 64), (240, 0), (460, ~208), (392, ~232)
  ]

  val msAdaptTable : int vector = Vector.fromList [
    230, 230, 230, 230, 307, 409, 512, 614,
    768, 614, 512, 409, 307, 230, 230, 230
  ]

  fun decodeMsAdpcm {channels : int, blockAlign : int, samplesPerBlock : int, coeffs : (int * int) vector, maxFrames : int option, data : Word8Vector.vector, dataOff : int, dataLen : int} : Word8Vector.vector * int =
    if channels < 1 orelse blockAlign < 7 * channels orelse dataLen <= 0 then
      (Word8Vector.fromList [], 0)
    else
    let
      val cVec = if Vector.length coeffs > 0 then coeffs else msDefaultCoeffs
      val nCoeffs = Vector.length cVec
      val hdrBytes = 7 * channels
      val maxSpb = ((blockAlign - hdrBytes) * 2) div channels + 2
      val spb = if samplesPerBlock >= 2 then Int.min (samplesPerBlock, maxSpb) else maxSpb
      val fullBlocks = dataLen div blockAlign
      val tailBytes = dataLen mod blockAlign
      val tailFrames =
        if tailBytes >= hdrBytes then Int.min (spb, 2 + ((tailBytes - hdrBytes) * 2) div channels)
        else 0
      val rawFramesInf = IntInf.+ (IntInf.* (IntInf.fromInt fullBlocks, IntInf.fromInt spb), IntInf.fromInt tailFrames)
      val totalFramesInf =
        case maxFrames of
          SOME m => IntInf.min (IntInf.fromInt (Int.max (0, m)), rawFramesInf)
        | NONE => rawFramesInf
      val totalFrames = IntInf.toInt totalFramesInf
    in
      if totalFrames <= 0 then (Word8Vector.fromList [], 0)
      else
      let
      val out = Word8Array.array (totalFrames * channels * 2, 0w0)

      fun putS16 (fr, c, s) =
        if fr < totalFrames then Binary.setU16LE (out, (fr * channels + c) * 2, s) else ()

      fun decodeBlock (bOff, bBytes, outStart) =
        if bBytes < hdrBytes orelse outStart >= totalFrames then ()
        else
          let
            val c1 = Array.array (channels, 256)
            val c2 = Array.array (channels, 0)
            val delta = Array.array (channels, 16)
            val s1 = Array.array (channels, 0)
            val s2 = Array.array (channels, 0)
            fun initPred c =
              if c >= channels then ()
              else
                let
                  val pIdx = clamp (0, nCoeffs - 1, Word8.toInt (Word8Vector.sub (data, bOff + c)))
                  val (a1, a2) = Vector.sub (cVec, pIdx)
                in Array.update (c1, c, a1); Array.update (c2, c, a2); initPred (c + 1) end
            val () = initPred 0
            fun initFields c =
              if c >= channels then ()
              else (
                Array.update (delta, c, Binary.getI16LE (data, bOff + channels + c * 2));
                Array.update (s1, c, Binary.getI16LE (data, bOff + channels * 3 + c * 2));
                Array.update (s2, c, Binary.getI16LE (data, bOff + channels * 5 + c * 2));
                putS16 (outStart, c, Array.sub (s2, c));
                putS16 (outStart + 1, c, Array.sub (s1, c));
                initFields (c + 1)
              )
            val () = initFields 0

            fun stepCh (c : int, nib : int) : int =
              let
                val nibS = if nib >= 8 then nib - 16 else nib
                val p = (Array.sub (s1, c) * Array.sub (c1, c) + Array.sub (s2, c) * Array.sub (c2, c)) div 256
                val d = Array.sub (delta, c)
                val samp = clamp (~32768, 32767, p + nibS * d)
                val d' = Int.max (16, (Vector.sub (msAdaptTable, nib) * d) div 256)
              in
                Array.update (s2, c, Array.sub (s1, c));
                Array.update (s1, c, samp);
                Array.update (delta, c, d');
                samp
              end

            val nibBytes = bBytes - hdrBytes
            val totalNibbles = Int.min ((spb - 2) * channels, nibBytes * 2)
            fun lpNibs (ni, fr, ch) =
              if ni >= totalNibbles orelse fr >= totalFrames then ()
              else
                let
                  val byteVal = Word8.toInt (Word8Vector.sub (data, bOff + hdrBytes + ni div 2))
                  val nib = if ni mod 2 = 0 then byteVal div 16 else byteVal mod 16
                  val samp = stepCh (ch, nib)
                  val () = putS16 (fr, ch, samp)
                  val ch' = ch + 1
                in
                  if ch' >= channels then lpNibs (ni + 1, fr + 1, 0)
                  else lpNibs (ni + 1, fr, ch')
                end
          in lpNibs (0, outStart + 2, 0) end

      fun lpBlocks b =
        if b >= fullBlocks then
          if tailFrames > 0 then decodeBlock (dataOff + b * blockAlign, tailBytes, b * spb) else ()
        else (decodeBlock (dataOff + b * blockAlign, blockAlign, b * spb); lpBlocks (b + 1))
      val () = lpBlocks 0
      in (Word8Array.vector out, totalFrames) end
    end

  fun encodeMsAdpcm {channels : int, blockAlign : int, audio : Audio.t} : Word8Vector.vector * int =
    let
      val hdrBytes = 7 * channels
      val spb = ((blockAlign - hdrBytes) * 2) div channels + 2
      val frames = Audio.frameCount audio
      val numBlocks = if frames = 0 then 0 else (frames + spb - 1) div spb
      val out = ByteBuf.new (numBlocks * blockAlign)
      fun sampleAt (fr, c) = if fr < frames then Audio.getSampleS16 (audio, fr, c) else 0

      fun encBlock b =
        if b >= numBlocks then ()
        else
          let
            val f0 = b * spb
            val s2 = Array.tabulate (channels, fn c => sampleAt (f0, c))
            val s1 = Array.tabulate (channels, fn c => sampleAt (f0 + 1, c))
            (* Choose best predictor per channel minimizing 1-step error *)
            val predIdx = Array.tabulate (channels, fn c =>
              let
                val ref2 = sampleAt (f0 + 2, c)
                fun best (k, bi, be) =
                  if k >= 7 then bi
                  else
                    let
                      val (a1, a2) = Vector.sub (msDefaultCoeffs, k)
                      val pr = (Array.sub (s1, c) * a1 + Array.sub (s2, c) * a2) div 256
                      val err = Int.abs (ref2 - pr)
                    in if err < be then best (k + 1, k, err) else best (k + 1, bi, be) end
              in best (0, 0, 100000000) end)
            val delta = Array.tabulate (channels, fn c =>
              let
                val (a1, a2) = Vector.sub (msDefaultCoeffs, Array.sub (predIdx, c))
                val pr = (Array.sub (s1, c) * a1 + Array.sub (s2, c) * a2) div 256
                val e = Int.abs (sampleAt (f0 + 2, c) - pr)
              in Int.max (16, Int.min (2048, e div 4)) end)

            val () = let fun lp c = if c >= channels then () else (ByteBuf.pushIntByte (out, Array.sub (predIdx, c)); lp (c + 1)) in lp 0 end
            val () = let fun lp c = if c >= channels then () else (ByteBuf.pushU16LE (out, Array.sub (delta, c)); lp (c + 1)) in lp 0 end
            val () = let fun lp c = if c >= channels then () else (ByteBuf.pushU16LE (out, Array.sub (s1, c)); lp (c + 1)) in lp 0 end
            val () = let fun lp c = if c >= channels then () else (ByteBuf.pushU16LE (out, Array.sub (s2, c)); lp (c + 1)) in lp 0 end

            fun encOne (c : int, target : int) : int =
              let
                val (a1, a2) = Vector.sub (msDefaultCoeffs, Array.sub (predIdx, c))
                val p = (Array.sub (s1, c) * a1 + Array.sub (s2, c) * a2) div 256
                val d = Array.sub (delta, c)
                val diff = target - p
                val q = if diff >= 0 then (diff + d div 2) div d else ~((~diff + d div 2) div d)
                val qClamped = clamp (~8, 7, q)
                val nib = if qClamped < 0 then qClamped + 16 else qClamped
                val samp = clamp (~32768, 32767, p + qClamped * d)
                val d' = Int.max (16, (Vector.sub (msAdaptTable, nib) * d) div 256)
              in
                Array.update (s2, c, Array.sub (s1, c));
                Array.update (s1, c, samp);
                Array.update (delta, c, d');
                nib
              end

            val nibBytes = blockAlign - hdrBytes
            val totalNibs = nibBytes * 2
            val hiNib = ref (~1)
            fun lpNibs (ni, fr, c) =
              if ni >= totalNibs then ()
              else
                let
                  val nib = encOne (c, sampleAt (fr, c))
                  val () =
                    if !hiNib < 0 then hiNib := nib
                    else (ByteBuf.pushIntByte (out, !hiNib * 16 + nib); hiNib := ~1)
                  val c' = c + 1
                in
                  if c' >= channels then lpNibs (ni + 1, fr + 1, 0)
                  else lpNibs (ni + 1, fr, c')
                end
            val () = lpNibs (0, f0 + 2, 0)
          in encBlock (b + 1) end
      val () = encBlock 0
    in (ByteBuf.toVector out, spb) end
end
