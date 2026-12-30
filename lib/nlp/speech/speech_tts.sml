(* Pure-SML Klatt (1980) cascade/parallel formant TTS, TD-PSOLA diphone
   concatenative synthesis, SSML rendering, and pluggable TTS backend registry.

   Implements: SPEECH_TTS *)
structure SpeechTts :> SPEECH_TTS =
struct
  type voice_params = {
    sampleRate : int,
    basePitchHz : real,
    speakingRate : real,
    pitchRange : real,
    breathiness : real,
    roughness : real
  }

  type tts_backend = {
    name : string,
    synthesize : voice_params -> string -> Audio.t option
  }

  type diphone_unit = {
    leftIpa : string,
    rightIpa : string,
    audio : Audio.t,
    epochFrames : int vector,
    boundaryFrame : int
  }

  type diphone_bank = {
    units : diphone_unit StringMap.map ref,
    refSampleRate : int,
    refPitchHz : real
  }

  val twoPi = 2.0 * Math.pi

  val defaultVoice : voice_params = {
    sampleRate = 16000,
    basePitchHz = 125.0,
    speakingRate = 1.0,
    pitchRange = 1.0,
    breathiness = 0.04,
    roughness = 0.02
  }

  fun failAudio msg = SpeechError.fail (SpeechError.AudioFormat, msg)

  fun checkFiniteRange (name : string, x : real, lo : real, hi : real) : unit =
    if not (Real.isFinite x) orelse x < lo orelse x > hi then
      failAudio (name ^ " must be finite and lie in [" ^ Real.toString lo ^ ", " ^ Real.toString hi ^ "]")
    else ()

  fun validateVoice (v : voice_params) : unit =
    let
      val sr = #sampleRate v
      val () =
        if sr < 8000 then failAudio ("sampleRate must be >= 8000, got " ^ Int.toString sr)
        else SpeechLimits.checkCap ("sampleRate", #maxSampleRate SpeechLimits.default, sr)
    in
      checkFiniteRange ("basePitchHz", #basePitchHz v, 40.0, 500.0);
      checkFiniteRange ("speakingRate", #speakingRate v, 0.1, 10.0);
      checkFiniteRange ("pitchRange", #pitchRange v, 0.0, 5.0);
      checkFiniteRange ("breathiness", #breathiness v, 0.0, 1.0);
      checkFiniteRange ("roughness", #roughness v, 0.0, 1.0)
    end

  (* ---- Backend Registry ---- *)

  val pureBackend : tts_backend = {
    name = "pure-sml",
    synthesize = fn _ => fn _ => NONE
  }

  val activeBackend : tts_backend ref = ref pureBackend

  fun currentBackend () : tts_backend = !activeBackend

  fun registerBackend (b : tts_backend) : unit =
    activeBackend := b

  fun withBackend (b : tts_backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
      res
    end

  fun tryBackends (v : voice_params, text : string) : Audio.t option =
    #synthesize (!activeBackend) v text

  (* ---- Klatt Target Lookup ---- *)

  fun once (build : unit -> 'a) : unit -> 'a =
    let
      val cell = ref NONE
    in
      fn () =>
        case !cell of
          SOME v => v
        | NONE => let val v = build () in cell := SOME v; v end
    end

  val klattTargetMap : SpeechKlattData.target StringMap.map =
    List.foldl (fn (t, m) => StringMap.insert (m, #ipa t, t))
      StringMap.empty (SpeechKlattData.loadTargets ())

  val fallbackTarget : SpeechKlattData.target =
    valOf (StringMap.find (klattTargetMap, "\201\153"))

  val silenceTarget : SpeechKlattData.target =
    valOf (StringMap.find (klattTargetMap, "_"))

  fun targetForPhoneme (p : SpeechPhoneme.phoneme) : SpeechKlattData.target =
    case StringMap.find (klattTargetMap, #ipa p) of
      SOME t => t
    | NONE =>
        if #manner (#features p) = SpeechPhoneme.Silence then silenceTarget
        else fallbackTarget

  (* ---- Deterministic SplitMix64 Noise ---- *)

  fun nextNoise (seed : Word64.word) : Word64.word * real =
    let
      val s = seed + 0wx9E3779B97F4A7C15
      val z0 = Word64.xorb (s, Word64.>> (s, 0w30)) * 0wxBF58476D1CE4E5B9
      val z1 = Word64.xorb (z0, Word64.>> (z0, 0w27)) * 0wx94D049BB133111EB
      val z = Word64.xorb (z1, Word64.>> (z1, 0w31))
      val u = Real.fromLargeInt (Word64.toLargeInt (Word64.>> (z, 0w11))) / 9007199254740992.0
    in
      (s, 2.0 * u - 1.0)
    end

  (* ---- Klatt Second-Order Resonator & Antiresonator ---- *)

  type res_state = {
    mutableA : real ref,
    mutableB : real ref,
    mutableC : real ref,
    y1 : real ref,
    y2 : real ref
  }

  fun newResState () : res_state =
    {
      mutableA = ref 1.0,
      mutableB = ref 0.0,
      mutableC = ref 0.0,
      y1 = ref 0.0,
      y2 = ref 0.0
    }

  fun setResonator (r : res_state, srR : real, freq : real, bw : real) : unit =
    let
      val fSafe = Real.max (40.0, Real.min (srR * 0.46, freq))
      val bwSafe = Real.max (20.0, Real.min (srR * 0.25, bw))
      val rExp = Math.exp (~Math.pi * bwSafe / srR)
      val c = ~(rExp * rExp)
      val b = 2.0 * rExp * Math.cos (twoPi * fSafe / srR)
      val a = 1.0 - b - c
    in
      #mutableA r := a;
      #mutableB r := b;
      #mutableC r := c
    end

  fun setAntiresonator (r : res_state, srR : real, freq : real, bw : real) : unit =
    let
      val fSafe = Real.max (40.0, Real.min (srR * 0.46, freq))
      val bwSafe = Real.max (20.0, Real.min (srR * 0.25, bw))
      val rExp = Math.exp (~Math.pi * bwSafe / srR)
      val c = ~(rExp * rExp)
      val b = 2.0 * rExp * Math.cos (twoPi * fSafe / srR)
      val denom = 1.0 - b - c
      val a' = if Real.abs denom > 1.0e~9 then 1.0 / denom else 1.0
    in
      #mutableA r := a';
      #mutableB r := ~b * a';
      #mutableC r := ~c * a'
    end

  fun tickResonator (r : res_state, x : real) : real =
    let
      val y = !(#mutableA r) * x + !(#mutableB r) * !(#y1 r) + !(#mutableC r) * !(#y2 r)
    in
      #y2 r := !(#y1 r);
      #y1 r := y;
      y
    end

  fun tickAntiresonator (r : res_state, x : real) : real =
    let
      val x1 = !(#y1 r)
      val x2 = !(#y2 r)
      val y = !(#mutableA r) * x + !(#mutableB r) * x1 + !(#mutableC r) * x2
    in
      #y2 r := x1;
      #y1 r := x;
      y
    end

  fun dbToLin (db : real) : real =
    if db <= ~60.0 then 0.0
    else Math.pow (10.0, (db - 60.0) / 20.0)

  (* ---- Control Frame Trajectory & Klatt Synthesis ---- *)

  type ctrl_frame = {
    f0 : real,
    av : real,
    af : real,
    ah : real,
    f1 : real, b1 : real,
    f2 : real, b2 : real,
    f3 : real, b3 : real,
    f4 : real, b4 : real,
    f5 : real, b5 : real,
    fnp : real, bnp : real,
    fnz : real, bnz : real,
    a1 : real, a2 : real, a3 : real, a4 : real, a5 : real, a6 : real, ab : real,
    gainScale : real
  }

  fun lerp (a : real, b : real, t : real) : real = a + (b - a) * t
  fun cosBlend (t : real) : real = 0.5 * (1.0 - Math.cos (Math.pi * t))

  fun blendFrames (a : ctrl_frame, b : ctrl_frame, t : real) : ctrl_frame =
    let val w = cosBlend t
    in
      {
        f0 = lerp (#f0 a, #f0 b, w),
        av = lerp (#av a, #av b, w),
        af = lerp (#af a, #af b, w),
        ah = lerp (#ah a, #ah b, w),
        f1 = lerp (#f1 a, #f1 b, w), b1 = lerp (#b1 a, #b1 b, w),
        f2 = lerp (#f2 a, #f2 b, w), b2 = lerp (#b2 a, #b2 b, w),
        f3 = lerp (#f3 a, #f3 b, w), b3 = lerp (#b3 a, #b3 b, w),
        f4 = lerp (#f4 a, #f4 b, w), b4 = lerp (#b4 a, #b4 b, w),
        f5 = lerp (#f5 a, #f5 b, w), b5 = lerp (#b5 a, #b5 b, w),
        fnp = lerp (#fnp a, #fnp b, w), bnp = lerp (#bnp a, #bnp b, w),
        fnz = lerp (#fnz a, #fnz b, w), bnz = lerp (#bnz a, #bnz b, w),
        a1 = lerp (#a1 a, #a1 b, w), a2 = lerp (#a2 a, #a2 b, w),
        a3 = lerp (#a3 a, #a3 b, w), a4 = lerp (#a4 a, #a4 b, w),
        a5 = lerp (#a5 a, #a5 b, w), a6 = lerp (#a6 a, #a6 b, w),
        ab = lerp (#ab a, #ab b, w),
        gainScale = lerp (#gainScale a, #gainScale b, w)
      }
    end

  type synth_item = {
    phoneme : SpeechPhoneme.phoneme,
    rateMul : real,
    pitchSemitones : real,
    pitchHzOverride : real option,
    volumeDb : real
  }

  fun itemsToFrames (v : voice_params, items : synth_item list) : ctrl_frame vector =
    let
      val nItems = List.length items
      val itemVec = Vector.fromList items
      val frameMs = 5.0
      val totalDurRef = ref 0.0
      val sr = #sampleRate v
      val frameLen = Int.max (1, (sr * 5) div 1000)
      val itemFrames =
        Vector.tabulate (nItems, fn idx =>
          let
            val it = Vector.sub (itemVec, idx)
            val tgt = targetForPhoneme (#phoneme it)
            val stressDurMul =
              case #stress (#phoneme it) of
                SpeechPhoneme.Primary => 1.12
              | SpeechPhoneme.Secondary => 1.05
              | SpeechPhoneme.Unstressed => 1.0
            val rawRateMul = if Real.isFinite (#rateMul it) then #rateMul it else 1.0
            val rate = Real.max (0.1, #speakingRate v * rawRateMul)
            val durMs = (#durMs tgt * stressDurMul) / rate
            val nF = Int.max (2, Real.round (durMs / frameMs))
          in
            totalDurRef := !totalDurRef + Real.fromInt nF;
            nF
          end)

      val totalFramesInf = Vector.foldl (fn (nf, acc) => IntInf.+ (acc, IntInf.fromInt nf)) (IntInf.fromInt 0) itemFrames
      val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default),
        IntInf.* (totalFramesInf, IntInf.fromInt frameLen))
      val totalFrames = IntInf.toInt totalFramesInf
      val framesArr = Array.array (Int.max (1, totalFrames), {
        f0 = #basePitchHz v, av = 0.0, af = 0.0, ah = 0.0,
        f1 = 500.0, b1 = 100.0, f2 = 1500.0, b2 = 120.0, f3 = 2500.0, b3 = 160.0,
        f4 = 3500.0, b4 = 220.0, f5 = 4500.0, b5 = 350.0,
        fnp = 270.0, bnp = 100.0, fnz = 270.0, bnz = 100.0,
        a1 = 0.0, a2 = 0.0, a3 = 0.0, a4 = 0.0, a5 = 0.0, a6 = 0.0, ab = 0.0,
        gainScale = 1.0
      })

      fun buildItem (idx, offset) =
        if idx >= nItems then ()
        else
          let
            val it = Vector.sub (itemVec, idx)
            val ph = #phoneme it
            val tgt = targetForPhoneme ph
            val nF = Vector.sub (itemFrames, idx)
            val baseF0 =
              case #pitchHzOverride it of
                SOME hz => if Real.isFinite hz then Real.max (40.0, Real.min (500.0, hz)) else #basePitchHz v
              | NONE => #basePitchHz v
            val pitchSemiSafe =
              if Real.isFinite (#pitchSemitones it) then Real.max (~48.0, Real.min (48.0, #pitchSemitones it))
              else 0.0
            val semiMul = Math.pow (2.0, pitchSemiSafe / 12.0)
            val stressBoost =
              case #stress ph of
                SpeechPhoneme.Primary => 0.16 * #pitchRange v
              | SpeechPhoneme.Secondary => 0.08 * #pitchRange v
              | SpeechPhoneme.Unstressed => 0.0
            val volDbSafe =
              if Real.isFinite (#volumeDb it) then Real.max (~96.0, Real.min (40.0, #volumeDb it))
              else 0.0
            val volLin = Math.pow (10.0, volDbSafe / 20.0)
            val isStop = #manner (#features ph) = SpeechPhoneme.Stop
                         orelse #manner (#features ph) = SpeechPhoneme.Affricate

            fun fillFrame k =
              if k >= nF then ()
              else
                let
                  val gIdx = offset + k
                  val uttPos =
                    if totalFrames <= 1 then 0.0
                    else Real.fromInt gIdx / Real.fromInt (totalFrames - 1)
                  val declMul = 1.0 + (0.08 - 0.20 * uttPos) * #pitchRange v
                  val localFrac = if nF <= 1 then 0.5 else Real.fromInt k / Real.fromInt (nF - 1)
                  val f0Val = Real.max (45.0, Real.min (480.0,
                    baseF0 * semiMul * declMul * (1.0 + stressBoost * Math.sin (Math.pi * localFrac))))
                  val (f1, f2, f3) =
                    case #glideTo tgt of
                      NONE => (#f1 tgt, #f2 tgt, #f3 tgt)
                    | SOME (g1, g2, g3) =>
                        let
                          val tG = Real.max (0.0, Real.min (1.0, (localFrac - 0.25) / 0.60))
                          val wG = cosBlend tG
                        in
                          (lerp (#f1 tgt, g1, wG), lerp (#f2 tgt, g2, wG), lerp (#f3 tgt, g3, wG))
                        end
                  (* For stops, first 60% is closure, last 40% is burst/aspiration. *)
                  val (avUse, afUse, ahUse) =
                    if isStop then
                      if localFrac < 0.62 then (#av tgt, 0.0, 0.0)
                      else (#av tgt * 0.5, #af tgt, #ah tgt)
                    else
                      (#av tgt, #af tgt, #ah tgt)
                  val frame : ctrl_frame = {
                    f0 = f0Val,
                    av = avUse,
                    af = afUse,
                    ah = ahUse,
                    f1 = f1, b1 = #b1 tgt,
                    f2 = f2, b2 = #b2 tgt,
                    f3 = f3, b3 = #b3 tgt,
                    f4 = #f4 tgt, b4 = #b4 tgt,
                    f5 = #f5 tgt, b5 = #b5 tgt,
                    fnp = #fnp tgt, bnp = #bnp tgt,
                    fnz = #fnz tgt, bnz = #bnz tgt,
                    a1 = #a1 tgt, a2 = #a2 tgt, a3 = #a3 tgt,
                    a4 = #a4 tgt, a5 = #a5 tgt, a6 = #a6 tgt, ab = #ab tgt,
                    gainScale = volLin
                  }
                in
                  Array.update (framesArr, gIdx, frame);
                  fillFrame (k + 1)
                end
          in
            fillFrame 0;
            buildItem (idx + 1, offset + nF)
          end
      val () = buildItem (0, 0)

      (* Smooth coarticulation across item boundaries (2-frame half-window = 10 ms)
         while preserving vowel steady-state centers cleanly. *)
      val rawVec = Array.vector framesArr
      fun smoothBoundaries (idx, offset) =
        if idx >= nItems - 1 then ()
        else
          let
            val nF1 = Vector.sub (itemFrames, idx)
            val nF2 = Vector.sub (itemFrames, idx + 1)
            val boundary = offset + nF1
            val it1 = Vector.sub (itemVec, idx)
            val it2 = Vector.sub (itemVec, idx + 1)
            val hasSil =
              #manner (#features (#phoneme it1)) = SpeechPhoneme.Silence
              orelse #manner (#features (#phoneme it2)) = SpeechPhoneme.Silence
            val hw = if hasSil then 1 else Int.min (2, Int.min (nF1 div 3, nF2 div 3))
            fun blendAt d =
              if d > hw then ()
              else
                let
                  val iL = boundary - 1 - (hw - d)
                  val iR = boundary + (hw - d)
                  val t = Real.fromInt d / Real.fromInt (2 * hw + 1)
                in
                  if iL >= 0 andalso iL < totalFrames andalso iR >= 0 andalso iR < totalFrames then
                    let
                      val fL = Vector.sub (rawVec, iL)
                      val fR = Vector.sub (rawVec, iR)
                    in
                      Array.update (framesArr, iL, blendFrames (fL, fR, 0.5 * t));
                      Array.update (framesArr, iR, blendFrames (fR, fL, 0.5 * t))
                    end
                  else ();
                  blendAt (d + 1)
                end
          in
            if hw >= 1 then blendAt 1 else ();
            smoothBoundaries (idx + 1, boundary)
          end
      val () = smoothBoundaries (0, 0)
    in
      Array.vector framesArr
    end

  fun renderKlatt (v : voice_params, frames : ctrl_frame vector) : Audio.t * int vector =
    let
      val sr = #sampleRate v
      val srR = Real.fromInt sr
      val frameLen = Int.max (1, (sr * 5) div 1000)
      val nFrames = Vector.length frames
      val totalSamplesInf = IntInf.* (IntInf.fromInt nFrames, IntInf.fromInt frameLen)
      val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default), totalSamplesInf)
      val totalSamples = IntInf.toInt totalSamplesInf

      val outArr = RealArray.array (totalSamples, 0.0)
      val epochsRev = ref ([] : int list)

      val rNz = newResState ()
      val rNp = newResState ()
      val r6 = newResState ()
      val r5 = newResState ()
      val r4 = newResState ()
      val r3 = newResState ()
      val r2 = newResState ()
      val r1 = newResState ()

      val p6 = newResState ()
      val p5 = newResState ()
      val p4 = newResState ()
      val p3 = newResState ()
      val p2 = newResState ()
      val p1 = newResState ()

      val phase = ref 0.0
      val rng : Word64.word ref = ref (0wx517CC1B727220A95 : Word64.word)
      val oq = 0.60
      val tp = 0.42

      fun rosenbergDeriv (ph : real) : real =
        if ph < tp then
          let val u = ph / tp
          in (6.0 / tp) * u * (1.0 - u) end
        else if ph < oq then
          let val q = (ph - tp) / (oq - tp)
          in ~(Math.pi / (2.0 * (oq - tp))) * Math.sin (Math.pi * q) end
        else 0.0

      fun runFrame t =
        if t >= nFrames then ()
        else
          let
            val cf = Vector.sub (frames, t)
            val f6 = 5400.0
            val b6 = 500.0
            val () = setAntiresonator (rNz, srR, #fnz cf, #bnz cf)
            val () = setResonator (rNp, srR, #fnp cf, #bnp cf)
            val () = setResonator (r6, srR, f6, b6)
            val () = setResonator (r5, srR, #f5 cf, #b5 cf)
            val () = setResonator (r4, srR, #f4 cf, #b4 cf)
            val () = setResonator (r3, srR, #f3 cf, #b3 cf)
            val () = setResonator (r2, srR, #f2 cf, #b2 cf)
            val () = setResonator (r1, srR, #f1 cf, #b1 cf)

            val () = setResonator (p6, srR, f6, b6)
            val () = setResonator (p5, srR, #f5 cf, #b5 cf)
            val () = setResonator (p4, srR, #f4 cf, #b4 cf)
            val () = setResonator (p3, srR, #f3 cf, #b3 cf)
            val () = setResonator (p2, srR, #f2 cf, #b2 cf)
            val () = setResonator (p1, srR, #f1 cf, #b1 cf)

            val avAmp = dbToLin (#av cf)
            val afAmp = dbToLin (#af cf)
            val ahAmp = dbToLin (#ah cf)
            val breathAmp = avAmp * #breathiness v * 0.35 + ahAmp
            val a1Lin = dbToLin (#a1 cf)
            val a2Lin = dbToLin (#a2 cf)
            val a3Lin = dbToLin (#a3 cf)
            val a4Lin = dbToLin (#a4 cf)
            val a5Lin = dbToLin (#a5 cf)
            val a6Lin = dbToLin (#a6 cf)
            val abLin = dbToLin (#ab cf)
            val gScale = #gainScale cf

            val baseOff = t * frameLen
            fun runSample i =
              if i >= frameLen then ()
              else
                let
                  val sIdx = baseOff + i
                  val (r1', n1) = nextNoise (!rng)
                  val (r2', n2) = nextNoise r1'
                  val () = rng := r2'
                  val jitter = 1.0 + #roughness v * 0.03 * n1
                  val dPhi = (#f0 cf * jitter) / srR
                  val oldPh = !phase
                  val newPh = oldPh + dPhi
                  val wrappedPh = if newPh >= 1.0 then newPh - 1.0 else newPh
                  val () = phase := wrappedPh
                  val () =
                    if oldPh < 0.52 andalso wrappedPh >= 0.52 andalso avAmp > 0.01 then
                      epochsRev := sIdx :: !epochsRev
                    else ()

                  val glottal = avAmp * (rosenbergDeriv wrappedPh) * (1.0 + #roughness v * 0.08 * n2)
                  val asp = breathAmp * n2
                  val cascIn = glottal + asp

                  val c0 = tickAntiresonator (rNz, cascIn)
                  val c1 = tickResonator (rNp, c0)
                  val c2 = if srR * 0.45 > f6 then tickResonator (r6, c1) else c1
                  val c3 = if srR * 0.45 > #f5 cf then tickResonator (r5, c2) else c2
                  val c4 = if srR * 0.45 > #f4 cf then tickResonator (r4, c3) else c3
                  val c5 = tickResonator (r3, c4)
                  val c6 = tickResonator (r2, c5)
                  val cascOut = tickResonator (r1, c6)

                  val fricSrc = afAmp * n1 * 0.45
                  val parOut =
                    if afAmp <= 0.001 then 0.0
                    else
                      a1Lin * tickResonator (p1, fricSrc)
                      - a2Lin * tickResonator (p2, fricSrc)
                      + a3Lin * tickResonator (p3, fricSrc)
                      - a4Lin * tickResonator (p4, fricSrc)
                      + a5Lin * tickResonator (p5, fricSrc)
                      - a6Lin * tickResonator (p6, fricSrc)
                      + abLin * fricSrc
                in
                  RealArray.update (outArr, sIdx, (cascOut + parOut) * gScale);
                  runSample (i + 1)
                end
          in
            runSample 0;
            runFrame (t + 1)
          end
      val () = runFrame 0

      (* Soft peak normalization to avoid clipping while keeping natural dynamics. *)
      val peak = ref 0.0
      fun findPeak i =
        if i >= totalSamples then ()
        else
          let val a = Real.abs (RealArray.sub (outArr, i))
          in if a > !peak then peak := a else (); findPeak (i + 1) end
      val () = findPeak 0
      val normScale =
        if !peak > 1.0e~9 then Real.min (0.85 / !peak, 0.45) else 1.0
      val audio =
        Audio.tabulate {
          frames = totalSamples,
          sampleRate = sr,
          format = Audio.F32,
          layout = Audio.Mono,
          packing = Audio.Interleaved
        } (fn (i, _) =>
          let
            val x = RealArray.sub (outArr, i) * normScale
          in
            Real.max (~0.99, Real.min (0.99, x))
          end)
    in
      (audio, Vector.fromList (List.rev (!epochsRev)))
    end

  fun makeItems (ps : SpeechPhoneme.phoneme list, rateMul : real, pitchSemi : real,
                 pitchHz : real option, volDb : real) : synth_item list =
    List.map (fn p => {
      phoneme = p,
      rateMul = rateMul,
      pitchSemitones = pitchSemi,
      pitchHzOverride = pitchHz,
      volumeDb = volDb
    }) ps

  fun synthesizeKlattPhonemes (v : voice_params) (ps : SpeechPhoneme.phoneme list) : Audio.t =
    let
      val () = validateVoice v
      val sil = valOf (SpeechPhoneme.lookupIpa "_")
      val items =
        if null ps then makeItems ([sil], 1.0, 0.0, NONE, 0.0)
        else makeItems (ps, 1.0, 0.0, NONE, 0.0)
      val frames = itemsToFrames (v, items)
      val (audio, _) = renderKlatt (v, frames)
    in
      audio
    end

  (* ---- TD-PSOLA Diphone Concatenative Synthesizer ---- *)

  fun diphoneKey (l : string, r : string) : string = l ^ "|" ^ r

  fun buildSyntheticDiphone (sr : int, refPitch : real, lPh : SpeechPhoneme.phoneme, rPh : SpeechPhoneme.phoneme) : diphone_unit =
    let
      val v : voice_params = {
        sampleRate = sr,
        basePitchHz = refPitch,
        speakingRate = 1.0,
        pitchRange = 0.0, (* flat reference F0 for clean PSOLA epoch spacing *)
        breathiness = 0.03,
        roughness = 0.0
      }
      val items = makeItems ([lPh, rPh], 1.0, 0.0, NONE, 0.0)
      val frames = itemsToFrames (v, items)
      val (audio, epochs) = renderKlatt (v, frames)
      val boundary = Audio.frameCount audio div 2
    in
      {
        leftIpa = #ipa lPh,
        rightIpa = #ipa rPh,
        audio = audio,
        epochFrames = epochs,
        boundaryFrame = boundary
      }
    end

  val defaultDiphoneBank : unit -> diphone_bank =
    once (fn () =>
      {
        units = ref StringMap.empty,
        refSampleRate = 16000,
        refPitchHz = 125.0
      })

  fun makeDiphoneBank (units : diphone_unit list) : diphone_bank =
    let
      val m =
        List.foldl (fn (u, acc) =>
          StringMap.insert (acc, diphoneKey (#leftIpa u, #rightIpa u), u))
          StringMap.empty units
    in
      {
        units = ref m,
        refSampleRate = 16000,
        refPitchHz = 125.0
      }
    end

  fun getOrSynthDiphone (bank : diphone_bank, sr : int, lPh : SpeechPhoneme.phoneme, rPh : SpeechPhoneme.phoneme) : diphone_unit =
    let
      val key = diphoneKey (#ipa lPh, #ipa rPh)
    in
      case StringMap.find (!(#units bank), key) of
        SOME u =>
          if Audio.sampleRate (#audio u) = sr then u
          else if Audio.frameCount (#audio u) = 0 then
            let
              val emptyA = Audio.silence {
                frames = 0, sampleRate = sr, format = Audio.F32,
                layout = Audio.Mono, packing = Audio.Interleaved
              }
            in
              {leftIpa = #leftIpa u, rightIpa = #rightIpa u, audio = emptyA,
               epochFrames = Vector.fromList [], boundaryFrame = 0}
            end
          else
            let
              val oldSr = Audio.sampleRate (#audio u)
              val resamp = AudioResample.resample {targetRate = sr, quality = AudioResample.Linear} (#audio u)
              val scale = Real.fromInt sr / Real.fromInt oldSr
              val epochs' = Vector.map (fn e => Real.round (Real.fromInt e * scale)) (#epochFrames u)
              val b' = Real.round (Real.fromInt (#boundaryFrame u) * scale)
            in
              {leftIpa = #leftIpa u, rightIpa = #rightIpa u, audio = resamp, epochFrames = epochs', boundaryFrame = b'}
            end
      | NONE =>
          let
            val u = buildSyntheticDiphone (sr, #refPitchHz bank, lPh, rPh)
          in
            (#units bank) := StringMap.insert (!(#units bank), key, u);
            u
          end
    end

  fun psolaResynthUnit (u : diphone_unit, targetPitchHz : real, speakingRate : real, sr : int) : RealVector.vector =
    let
      val inAudio = #audio u
      val inN = Audio.frameCount inAudio
      val inSamples = RealVector.tabulate (inN, fn i => Audio.getSampleF64 (inAudio, i, 0))
      val outN = Int.max (16, Real.round (Real.fromInt inN / speakingRate))
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames SpeechLimits.default, outN)
      val outArr = RealArray.array (outN, 0.0)
      val weightArr = RealArray.array (outN, 0.0)
      val epochs = #epochFrames u
      val nEp = Vector.length epochs
      val srR = Real.fromInt sr
      val t0Syn = srR / targetPitchHz
    in
      if nEp >= 2 then
        let
          fun nearestEpoch (targetAna : real) : int =
            let
              val tInt = Real.round targetAna
              fun scan (k, bestIdx, bestDist) =
                if k >= nEp then bestIdx
                else
                  let val d = Int.abs (Vector.sub (epochs, k) - tInt)
                  in if d < bestDist then scan (k + 1, k, d) else scan (k + 1, bestIdx, bestDist) end
            in
              scan (0, 0, inN + 1000000)
            end

          fun synthLoop tSyn =
            if tSyn >= Real.fromInt outN then ()
            else
              let
                val tAna = tSyn * speakingRate
                val k = nearestEpoch tAna
                val ek = Vector.sub (epochs, k)
                val localP =
                  if k > 0 andalso k + 1 < nEp then
                    (Vector.sub (epochs, k + 1) - Vector.sub (epochs, k - 1)) div 2
                  else if k + 1 < nEp then
                    Vector.sub (epochs, k + 1) - ek
                  else
                    ek - Vector.sub (epochs, k - 1)
                val distToEpoch = Real.abs (tAna - Real.fromInt ek)
                val halfW = Int.max (16, Int.min (sr div 25, localP))
                val winLen = 2 * halfW + 1
                val winLenR = Real.fromInt (winLen - 1)
                val centerSyn = Real.round tSyn

                fun addGrain d =
                  if d > halfW then ()
                  else
                    let
                      val anaIdx = ek + d
                      val synIdx = centerSyn + d
                    in
                      if anaIdx >= 0 andalso anaIdx < inN andalso synIdx >= 0 andalso synIdx < outN then
                        let
                          val wPos = Real.fromInt (d + halfW) / winLenR
                          val w = 0.5 * (1.0 - Math.cos (twoPi * wPos))
                          val s = RealVector.sub (inSamples, anaIdx)
                        in
                          RealArray.update (outArr, synIdx, RealArray.sub (outArr, synIdx) + s * w);
                          RealArray.update (weightArr, synIdx, RealArray.sub (weightArr, synIdx) + w)
                        end
                      else ();
                      addGrain (d + 1)
                    end
              in
                if distToEpoch <= Real.fromInt halfW * 1.35 then
                  addGrain (~halfW)
                else
                  (* Unvoiced/silence region outside epoch span: copy local unvoiced window. *)
                  let
                    val tAnaInt = Real.round tAna
                    fun addUnv d =
                      if d > halfW then ()
                      else
                        let
                          val aIdx = tAnaInt + d
                          val sIdx = centerSyn + d
                        in
                          if aIdx >= 0 andalso aIdx < inN andalso sIdx >= 0 andalso sIdx < outN then
                            let
                              val wPos = Real.fromInt (d + halfW) / winLenR
                              val w = 0.5 * (1.0 - Math.cos (twoPi * wPos))
                              val s = RealVector.sub (inSamples, aIdx)
                            in
                              RealArray.update (outArr, sIdx, RealArray.sub (outArr, sIdx) + s * w);
                              RealArray.update (weightArr, sIdx, RealArray.sub (weightArr, sIdx) + w)
                            end
                          else ();
                          addUnv (d + 1)
                        end
                  in
                    addUnv (~halfW)
                  end;
                synthLoop (tSyn + t0Syn)
              end
          val () = synthLoop (t0Syn * 0.5)
          fun norm i =
            if i >= outN then ()
            else
              let val w = RealArray.sub (weightArr, i)
              in
                if w > 1.0e~4 then RealArray.update (outArr, i, RealArray.sub (outArr, i) / w)
                else ();
                norm (i + 1)
              end
          val () = norm 0
        in
          RealArray.vector outArr
        end
      else
        (* Unvoiced diphone: time-scale smoothly via Hann OLA frames. *)
        let
          val hopSyn = Int.max (8, (sr * 5) div 1000)
          val halfW = hopSyn
          val winLen = 2 * halfW + 1
          val winLenR = Real.fromInt (winLen - 1)
          fun unvLoop tSyn =
            if tSyn >= outN then ()
            else
              let
                val tAna = Real.round (Real.fromInt tSyn * speakingRate)
                fun addGrain d =
                  if d > halfW then ()
                  else
                    let
                      val aIdx = tAna + d
                      val sIdx = tSyn + d
                    in
                      if aIdx >= 0 andalso aIdx < inN andalso sIdx >= 0 andalso sIdx < outN then
                        let
                          val w = 0.5 * (1.0 - Math.cos (twoPi * Real.fromInt (d + halfW) / winLenR))
                        in
                          RealArray.update (outArr, sIdx, RealArray.sub (outArr, sIdx) + RealVector.sub (inSamples, aIdx) * w);
                          RealArray.update (weightArr, sIdx, RealArray.sub (weightArr, sIdx) + w)
                        end
                      else ();
                      addGrain (d + 1)
                    end
              in
                addGrain (~halfW);
                unvLoop (tSyn + hopSyn)
              end
          val () = unvLoop halfW
          fun norm i =
            if i >= outN then ()
            else
              let val w = RealArray.sub (weightArr, i)
              in
                if w > 1.0e~4 then RealArray.update (outArr, i, RealArray.sub (outArr, i) / w)
                else ();
                norm (i + 1)
              end
          val () = norm 0
        in
          RealArray.vector outArr
        end
    end

  fun synthesizePsolaDiphones (bank : diphone_bank) (v : voice_params) (ps : SpeechPhoneme.phoneme list) : Audio.t =
    let
      val () = validateVoice v
      val sr = #sampleRate v
      val sil = valOf (SpeechPhoneme.lookupIpa "_")
      val seq =
        if null ps then [sil, sil]
        else [sil] @ ps @ [sil]

      fun pairs (xs : SpeechPhoneme.phoneme list) =
        case xs of
          a :: b :: rest => (a, b) :: pairs (b :: rest)
        | _ => []
      val diphonePairs = pairs seq
      val nPairs = List.length diphonePairs

      fun listMapi f xs =
        let
          fun go (_, [], acc) = List.rev acc
            | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
        in
          go (0, xs, [])
        end

      val renderedChunks =
        listMapi (fn (idx, (lPh, rPh)) =>
          let
            val u = getOrSynthDiphone (bank, sr, lPh, rPh)
            val uttPos = if nPairs <= 1 then 0.0 else Real.fromInt idx / Real.fromInt (nPairs - 1)
            val decl = 1.0 + (0.07 - 0.16 * uttPos) * #pitchRange v
            val stressBoost =
              case (#stress lPh, #stress rPh) of
                (SpeechPhoneme.Primary, _) => 1.10
              | (_, SpeechPhoneme.Primary) => 1.12
              | (SpeechPhoneme.Secondary, _) => 1.05
              | (_, SpeechPhoneme.Secondary) => 1.05
              | _ => 1.0
            val targetF0 = Real.max (45.0, Real.min (480.0, #basePitchHz v * decl * stressBoost))
          in
            psolaResynthUnit (u, targetF0, #speakingRate v, sr)
          end) diphonePairs

      (* Crossfade adjacent diphone chunks over a short 8 ms overlap. *)
      val fadeN = Int.max (1, (sr * 8) div 1000)
      val totalLenInf =
        let
          fun calc ([], offsetInf, _) = offsetInf
            | calc (c :: rest, offsetInf, isFirst) =
                let
                  val cnInf = IntInf.fromInt (RealVector.length c)
                  val ovInf =
                    if isFirst then IntInf.fromInt 0
                    else IntInf.min (IntInf.fromInt fadeN, IntInf.min (offsetInf, cnInf))
                in
                  calc (rest, IntInf.+ (IntInf.- (offsetInf, ovInf), cnInf), false)
                end
        in
          calc (renderedChunks, IntInf.fromInt 0, true)
        end
      val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default), totalLenInf)
      val totalLen = IntInf.toInt totalLenInf
      val outArr = RealArray.array (Int.max (1, totalLen), 0.0)

      fun concatChunks (chunks : RealVector.vector list, offset : int, isFirst : bool) =
        case chunks of
          [] => ()
        | c :: rest =>
            let
              val cn = RealVector.length c
              val ov = if isFirst then 0 else Int.min (fadeN, Int.min (offset, cn))
              val startWrite = offset - ov
              fun copy i =
                if i >= cn then ()
                else
                  let
                    val dst = startWrite + i
                    val s = RealVector.sub (c, i)
                  in
                    if i < ov then
                      let
                        val alpha = Real.fromInt i / Real.fromInt ov
                        val prev = RealArray.sub (outArr, dst)
                      in
                        RealArray.update (outArr, dst, prev * (1.0 - alpha) + s * alpha)
                      end
                    else
                      RealArray.update (outArr, dst, s);
                    copy (i + 1)
                  end
            in
              copy 0;
              concatChunks (rest, startWrite + cn, false)
            end
      val () = concatChunks (renderedChunks, 0, true)
    in
      Audio.tabulate {
        frames = Int.max (1, totalLen),
        sampleRate = sr,
        format = Audio.F32,
        layout = Audio.Mono,
        packing = Audio.Interleaved
      } (fn (i, _) =>
        Real.max (~0.99, Real.min (0.99, RealArray.sub (outArr, i))))
    end

  (* ---- High-Level Text & SSML Entry Points ---- *)

  fun synthesizeText (v : voice_params) (text : string) : Audio.t =
    let
      val () = validateVoice v
    in
      case tryBackends (v, text) of
        SOME a => a
      | NONE =>
          let
            val lex = SpeechG2p.defaultLexicon ()
            val ps = SpeechG2p.textToPhonemes lex text
          in
            synthesizeKlattPhonemes v ps
          end
    end

  fun synthesizeSsml (v : voice_params) (doc : SpeechSsml.document) : Audio.t =
    let
      val () = validateVoice v
      val segs = SpeechSsml.flatten doc
      val lex = SpeechG2p.defaultLexicon ()
      val sil = valOf (SpeechPhoneme.lookupIpa "_")

      fun isFemaleVoice (voiceOpt : SpeechSsml.voice_attrs option) : bool =
        case Option.mapPartial #gender voiceOpt of
          SOME g => String.map Char.toLower g = "female"
        | NONE => false

      fun segToItems (seg : SpeechSsml.segment) : synth_item list =
        case seg of
          SpeechSsml.PauseSegment {durationMs} =>
            if durationMs <= 0 then []
            else
              let
                val estSamplesInf = IntInf.div (IntInf.* (IntInf.fromInt durationMs, IntInf.fromInt (#sampleRate v)), IntInf.fromInt 1000)
                val () = SpeechLimits.checkCapInf ("audioFrames", IntInf.fromInt (#maxAudioFrames SpeechLimits.default), estSamplesInf)
                val count = Int.max (1, (durationMs + 70) div 140)
                val baseDur = 140.0 * Real.fromInt count
                val rateAdj = (baseDur / Real.fromInt durationMs) / #speakingRate v
              in
                List.tabulate (count, fn _ => {
                  phoneme = sil,
                  rateMul = rateAdj,
                  pitchSemitones = 0.0,
                  pitchHzOverride = NONE,
                  volumeDb = ~96.0
                })
              end
        | SpeechSsml.PhonemeSegment {phonemes, prosody} =>
            let
              val pitchAdj =
                if isFemaleVoice (#voice prosody) then #pitchSemitones prosody + 7.0
                else #pitchSemitones prosody
            in
              makeItems (phonemes, #rate prosody, pitchAdj, #pitchHz prosody, #volumeDb prosody)
            end
        | SpeechSsml.TextSegment {text, prosody} =>
            let
              val ps = SpeechG2p.textToPhonemes lex text
              val pitchAdj =
                if isFemaleVoice (#voice prosody) then #pitchSemitones prosody + 7.0
                else #pitchSemitones prosody
            in
              makeItems (ps, #rate prosody, pitchAdj, #pitchHz prosody, #volumeDb prosody)
            end

      val allItems = List.concat (List.map segToItems segs)
      val items = if null allItems then makeItems ([sil], 1.0, 0.0, NONE, 0.0) else allItems
      val frames = itemsToFrames (v, items)
      val (audio, _) = renderKlatt (v, frames)
    in
      audio
    end
end
