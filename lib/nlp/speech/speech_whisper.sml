(* Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 & legacy GGML
   binary reader (F32/F16/Q8_0/Q4_0/Q4_1), HuggingFace .safetensors loader,
   KV-cached greedy/beam decoding, language detection, and ASR_BACKEND hooks.

   Implements: SPEECH_WHISPER *)
structure SpeechWhisper :> SPEECH_WHISPER =
struct
  datatype task = Transcribe | Translate

  type config = {
    nMels : int,
    nAudioCtx : int,
    nAudioState : int,
    nAudioHead : int,
    nAudioLayer : int,
    nTextCtx : int,
    nTextState : int,
    nTextHead : int,
    nTextLayer : int,
    nVocab : int
  }

  type decode_options = {
    language : string option,
    task : task,
    beamWidth : int,
    temperature : real,
    maxDecodeTokens : int,
    timestamps : bool
  }

  type linear_weights = {
    weight : Real32.real Tensor.t,
    bias : Real32.real Tensor.t option
  }

  type ln_weights = {
    weight : Real32.real Tensor.t,
    bias : Real32.real Tensor.t
  }

  type attn_weights = {
    ln : ln_weights,
    q : linear_weights,
    k : linear_weights,
    v : linear_weights,
    out : linear_weights
  }

  type mlp_weights = {
    ln : ln_weights,
    fc1 : linear_weights,
    fc2 : linear_weights
  }

  type encoder_layer = {
    attn : attn_weights,
    mlp : mlp_weights
  }

  type decoder_layer = {
    selfAttn : attn_weights,
    crossAttn : attn_weights,
    mlp : mlp_weights
  }

  type resolved_weights = {
    conv1Weight : Real32.real Tensor.t,
    conv1Bias : Real32.real Tensor.t,
    conv2Weight : Real32.real Tensor.t,
    conv2Bias : Real32.real Tensor.t,
    encPosEmb : Real32.real Tensor.t,
    encLayers : encoder_layer vector,
    encLnPost : ln_weights,
    decTokEmb : Real32.real Tensor.t,
    decPosEmb : Real32.real Tensor.t,
    decLayers : decoder_layer vector,
    decLn : ln_weights,
    projOut : Real32.real Tensor.t
  }

  type special_ids = {
    eot : int option,
    sot : int option,
    transcribe : int option,
    translate : int option,
    noSpeech : int option,
    noTimestamps : int option,
    timestampBegin : int option,
    langIds : (string * int) list,
    specialSet : unit IntTable.table,
    timestampVals : real IntTable.table
  }

  type model = {
    config : config,
    vocab : string vector,
    tokToId : int StringTable.table,
    tokenizer : Tokenizer.t option,
    tensors : Real32.real Tensor.t StringTable.table,
    tensorNames : string list,
    weights : resolved_weights,
    specials : special_ids
  }

  type asr_backend = {
    name : string,
    transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t option
  }

  val defaultOptions : decode_options = {
    language = NONE,
    task = Transcribe,
    beamWidth = 1,
    temperature = 0.0,
    maxDecodeTokens = 224,
    timestamps = true
  }

  (* ---- Error & Numeric Helpers ---- *)

  fun failModel (msg : string) : 'a = SpeechError.fail (SpeechError.ModelFormat, msg)
  fun failQuant (msg : string) : 'a = SpeechError.fail (SpeechError.Quantization, msg)
  fun failDecode (msg : string) : 'a = SpeechError.fail (SpeechError.Decode, msg)
  fun failLimit (msg : string) : 'a = SpeechError.fail (SpeechError.LimitExceeded, msg)
  fun failAudio (msg : string) : 'a = SpeechError.fail (SpeechError.AudioFormat, msg)
  fun failBackend (msg : string) : 'a = SpeechError.fail (SpeechError.BackendError, msg)

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x
  fun r64 (x : Real32.real) : real = Real32.toLarge x

  fun f16BitsToReal (u16 : int) : real =
    TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits (Word16.fromInt u16))

  fun safeIntInfBound (label : string, cap : int, v : IntInf.int) : int =
    if IntInf.< (v, IntInf.fromInt 0) then
      failModel (label ^ " must be non-negative")
    else if IntInf.> (v, IntInf.fromInt cap) then
      failLimit (label ^ " exceeds limit (" ^ IntInf.toString v ^ " > " ^ Int.toString cap ^ ")")
    else
      IntInf.toInt v

  (* ---- Backend Registry ---- *)

  val backendsRef : asr_backend list ref = ref []

  fun registerBackend (b : asr_backend) : unit =
    let
      val filtered = List.filter (fn x => #name x <> #name b) (!backendsRef)
    in
      backendsRef := b :: filtered
    end

  fun withBackend (b : asr_backend) (f : unit -> 'a) : 'a =
    let
      val saved = !backendsRef
      val () = backendsRef := b :: saved
      val res = f () handle ex => (backendsRef := saved; raise ex)
    in
      backendsRef := saved;
      res
    end

  fun tryBackends (m : model, opts : decode_options, audio : Audio.t) : SpeechTranscript.t option =
    let
      fun loop [] = NONE
        | loop (b :: bs) =
            case #transcribe b m opts audio of
              SOME tr => SOME tr
            | NONE => loop bs
    in
      loop (!backendsRef)
    end

  (* ---- Whisper Special Tokens & Vocab Indexing ---- *)

  val whisperLangCodes : string list = [
    "en", "zh", "de", "es", "ru", "ko", "fr", "ja", "pt", "tr",
    "pl", "ca", "nl", "ar", "sv", "it", "id", "hi", "fi", "vi",
    "he", "uk", "el", "ms", "cs", "ro", "da", "hu", "ta", "no",
    "th", "ur", "hr", "bg", "lt", "la", "mi", "ml", "cy", "sk",
    "te", "fa", "lv", "bn", "sr", "az", "sl", "kn", "et", "mk",
    "br", "eu", "is", "hy", "ne", "mn", "bs", "kk", "sq", "sw",
    "gl", "mr", "pa", "si", "km", "sn", "yo", "so", "af", "oc",
    "ka", "be", "tg", "sd", "gu", "am", "yi", "lo", "uz", "fo",
    "ht", "ps", "tk", "nn", "mt", "sa", "lb", "my", "bo", "tl",
    "mg", "as", "tt", "haw", "ln", "ha", "ba", "jw", "su", "yue"
  ]

  fun parseWhisperSpecialContent (tok : string) : string option =
    let val n = String.size tok
    in
      if n >= 5 andalso String.isPrefix "<|" tok andalso String.isSuffix "|>" tok then
        SOME (String.substring (tok, 2, n - 4))
      else NONE
    end

  fun parseTimestampTag (inner : string) : real option =
    let
      val n = String.size inner
      fun isTsChar c = Char.isDigit c orelse c = #"."
      fun validChars i =
        if i >= n then true
        else isTsChar (String.sub (inner, i)) andalso validChars (i + 1)
    in
      if n >= 3 andalso CharVector.exists (fn c => c = #".") inner andalso validChars 0 then
        case Real.fromString inner of
          SOME t =>
            if Real.isFinite t andalso t >= 0.0 andalso t <= 30.0001 then SOME t
            else NONE
        | NONE => NONE
      else NONE
    end

  fun isLangCode (s : string) : bool =
    List.exists (fn code => code = s) whisperLangCodes

  fun indexSpecialTokens (vocab : string vector) : int StringTable.table * special_ids =
    let
      val n = Vector.length vocab
      val tokToId = StringTable.new (Int.max (16, n * 2))
      val specialSet = IntTable.new 64
      val timestampVals = IntTable.new 64
      val eotRef = ref NONE
      val sotRef = ref NONE
      val transRef = ref NONE
      val translRef = ref NONE
      val noSpRef = ref NONE
      val noTsRef = ref NONE
      val tsBegRef = ref NONE
      val langAcc = ref ([] : (string * int) list)

      fun scan i =
        if i >= n then ()
        else
          let
            val tok = Vector.sub (vocab, i)
            val () =
              if not (StringTable.member (tokToId, tok)) then
                StringTable.insert (tokToId, tok, i)
              else ()
            val () =
              case parseWhisperSpecialContent tok of
                NONE => ()
              | SOME inner =>
                  (IntTable.insert (specialSet, i, ());
                   case inner of
                     "endoftext" => eotRef := SOME i
                   | "startoftranscript" => sotRef := SOME i
                   | "transcribe" => transRef := SOME i
                   | "translate" => translRef := SOME i
                   | "nospeech" => noSpRef := SOME i
                   | "notimestamps" => noTsRef := SOME i
                   | _ =>
                       (case parseTimestampTag inner of
                          SOME ts =>
                            (IntTable.insert (timestampVals, i, ts);
                             if not (Option.isSome (!tsBegRef)) andalso Real.abs ts < 1.0e~6 then
                               tsBegRef := SOME i
                             else ())
                        | NONE =>
                            if isLangCode inner then
                              langAcc := (inner, i) :: !langAcc
                            else ()))
          in
            scan (i + 1)
          end
      val () = scan 0
    in
      (tokToId, {
        eot = !eotRef,
        sot = !sotRef,
        transcribe = !transRef,
        translate = !translRef,
        noSpeech = !noSpRef,
        noTimestamps = !noTsRef,
        timestampBegin = !tsBegRef,
        langIds = List.rev (!langAcc),
        specialSet = specialSet,
        timestampVals = timestampVals
      })
    end

  (* ---- Positional Encoding & Weight Resolution ---- *)

  fun buildSinusoidalPosEmb (length : int, channels : int) : Real32.real Tensor.t =
    let
      val half = channels div 2
      val out = Word8Array.array (length * channels * 4, 0w0)
      val logScale =
        if half <= 1 then 0.0
        else Math.ln 10000.0 / Real.fromInt (half - 1)
      val invTimescales =
        RealVector.tabulate (half, fn i =>
          if half <= 1 then 1.0
          else Math.exp (~logScale * Real.fromInt i))
      fun fillPos p =
        if p >= length then ()
        else
          let
            val pR = Real.fromInt p
            val rowOff = p * channels
            fun fillHalf i =
              if i >= half then ()
              else
                let
                  val angle = pR * RealVector.sub (invTimescales, i)
                in
                  BinaryFloat.setF32LE (out, (rowOff + i) * 4, Math.sin angle);
                  BinaryFloat.setF32LE (out, (rowOff + half + i) * 4, Math.cos angle);
                  fillHalf (i + 1)
                end
          in
            fillHalf 0;
            fillPos (p + 1)
          end
      val () = fillPos 0
    in
      Tensor.fromBytes TensorDtype.f32 {
        shape = [length, channels],
        order = Tensor.COrder,
        bytes = Word8Array.vector out
      }
    end

  fun findTensorOpt (tbl : Real32.real Tensor.t StringTable.table, names : string list) : Real32.real Tensor.t option =
    case names of
      [] => NONE
    | n :: rest =>
        (case StringTable.find (tbl, n) of
           SOME t => SOME t
         | NONE => findTensorOpt (tbl, rest))

  fun ensureShape (label : string, expected : int list, t : Real32.real Tensor.t) : Real32.real Tensor.t =
    let
      val shp = Tensor.shape t
    in
      if shp = expected then Tensor.contiguous t
      else
        failModel (
          "tensor '" ^ label ^ "' shape mismatch: expected ["
          ^ String.concatWith ", " (List.map Int.toString expected)
          ^ "], got ["
          ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"
        )
    end

  fun getOrZero (tbl : Real32.real Tensor.t StringTable.table, names : string list, shape : int list) : Real32.real Tensor.t =
    case findTensorOpt (tbl, names) of
      SOME t => ensureShape (hd names, shape, t)
    | NONE => Tensor.zeros TensorDtype.f32 shape

  fun getOrOnes (tbl : Real32.real Tensor.t StringTable.table, names : string list, shape : int list) : Real32.real Tensor.t =
    case findTensorOpt (tbl, names) of
      SOME t => ensureShape (hd names, shape, t)
    | NONE => Tensor.ones TensorDtype.f32 shape

  fun resolveLn (tbl, namesW, namesB, d) : ln_weights = {
    weight = getOrOnes (tbl, namesW, [d]),
    bias = getOrZero (tbl, namesB, [d])
  }

  fun resolveLinear (tbl, namesW, namesB, outD, inD) : linear_weights = {
    weight = getOrZero (tbl, namesW, [outD, inD]),
    bias =
      case findTensorOpt (tbl, namesB) of
        SOME b => SOME (ensureShape (hd namesB, [outD], b))
      | NONE => NONE
  }

  fun resolveAllWeights (cfg : config, tbl : Real32.real Tensor.t StringTable.table) : resolved_weights =
    let
      val dEnc = #nAudioState cfg
      val dDec = #nTextState cfg
      val nMels = #nMels cfg
      val nAudioCtx = #nAudioCtx cfg
      val nTextCtx = #nTextCtx cfg
      val nVocab = #nVocab cfg

      val encPosEmb =
        case findTensorOpt (tbl, [
               "model.encoder.embed_positions.weight",
               "encoder.positional_embedding",
               "encoder.embed_positions.weight"
             ]) of
          SOME t => ensureShape ("encoder.embed_positions.weight", [nAudioCtx, dEnc], t)
        | NONE => buildSinusoidalPosEmb (nAudioCtx, dEnc)

      val encLayers =
        Vector.tabulate (#nAudioLayer cfg, fn i =>
          let
            val si = Int.toString i
            val hfP = "model.encoder.layers." ^ si ^ "."
            val ggP = "encoder.blocks." ^ si ^ "."
          in
            {
              attn = {
                ln = resolveLn (tbl,
                  [hfP ^ "self_attn_layer_norm.weight", ggP ^ "attn_ln.weight"],
                  [hfP ^ "self_attn_layer_norm.bias", ggP ^ "attn_ln.bias"], dEnc),
                q = resolveLinear (tbl,
                  [hfP ^ "self_attn.q_proj.weight", ggP ^ "attn.query.weight"],
                  [hfP ^ "self_attn.q_proj.bias", ggP ^ "attn.query.bias"], dEnc, dEnc),
                k = resolveLinear (tbl,
                  [hfP ^ "self_attn.k_proj.weight", ggP ^ "attn.key.weight"],
                  [hfP ^ "self_attn.k_proj.bias", ggP ^ "attn.key.bias"], dEnc, dEnc),
                v = resolveLinear (tbl,
                  [hfP ^ "self_attn.v_proj.weight", ggP ^ "attn.value.weight"],
                  [hfP ^ "self_attn.v_proj.bias", ggP ^ "attn.value.bias"], dEnc, dEnc),
                out = resolveLinear (tbl,
                  [hfP ^ "self_attn.out_proj.weight", ggP ^ "attn.out.weight"],
                  [hfP ^ "self_attn.out_proj.bias", ggP ^ "attn.out.bias"], dEnc, dEnc)
              },
              mlp = {
                ln = resolveLn (tbl,
                  [hfP ^ "final_layer_norm.weight", ggP ^ "mlp_ln.weight"],
                  [hfP ^ "final_layer_norm.bias", ggP ^ "mlp_ln.bias"], dEnc),
                fc1 = resolveLinear (tbl,
                  [hfP ^ "fc1.weight", ggP ^ "mlp.0.weight"],
                  [hfP ^ "fc1.bias", ggP ^ "mlp.0.bias"], 4 * dEnc, dEnc),
                fc2 = resolveLinear (tbl,
                  [hfP ^ "fc2.weight", ggP ^ "mlp.2.weight"],
                  [hfP ^ "fc2.bias", ggP ^ "mlp.2.bias"], dEnc, 4 * dEnc)
              }
            }
          end)

      val decLayers =
        Vector.tabulate (#nTextLayer cfg, fn i =>
          let
            val si = Int.toString i
            val hfP = "model.decoder.layers." ^ si ^ "."
            val ggP = "decoder.blocks." ^ si ^ "."
          in
            {
              selfAttn = {
                ln = resolveLn (tbl,
                  [hfP ^ "self_attn_layer_norm.weight", ggP ^ "attn_ln.weight"],
                  [hfP ^ "self_attn_layer_norm.bias", ggP ^ "attn_ln.bias"], dDec),
                q = resolveLinear (tbl,
                  [hfP ^ "self_attn.q_proj.weight", ggP ^ "attn.query.weight"],
                  [hfP ^ "self_attn.q_proj.bias", ggP ^ "attn.query.bias"], dDec, dDec),
                k = resolveLinear (tbl,
                  [hfP ^ "self_attn.k_proj.weight", ggP ^ "attn.key.weight"],
                  [hfP ^ "self_attn.k_proj.bias", ggP ^ "attn.key.bias"], dDec, dDec),
                v = resolveLinear (tbl,
                  [hfP ^ "self_attn.v_proj.weight", ggP ^ "attn.value.weight"],
                  [hfP ^ "self_attn.v_proj.bias", ggP ^ "attn.value.bias"], dDec, dDec),
                out = resolveLinear (tbl,
                  [hfP ^ "self_attn.out_proj.weight", ggP ^ "attn.out.weight"],
                  [hfP ^ "self_attn.out_proj.bias", ggP ^ "attn.out.bias"], dDec, dDec)
              },
              crossAttn = {
                ln = resolveLn (tbl,
                  [hfP ^ "encoder_attn_layer_norm.weight", ggP ^ "cross_attn_ln.weight"],
                  [hfP ^ "encoder_attn_layer_norm.bias", ggP ^ "cross_attn_ln.bias"], dDec),
                q = resolveLinear (tbl,
                  [hfP ^ "encoder_attn.q_proj.weight", ggP ^ "cross_attn.query.weight"],
                  [hfP ^ "encoder_attn.q_proj.bias", ggP ^ "cross_attn.query.bias"], dDec, dDec),
                k = resolveLinear (tbl,
                  [hfP ^ "encoder_attn.k_proj.weight", ggP ^ "cross_attn.key.weight"],
                  [hfP ^ "encoder_attn.k_proj.bias", ggP ^ "cross_attn.key.bias"], dDec, dEnc),
                v = resolveLinear (tbl,
                  [hfP ^ "encoder_attn.v_proj.weight", ggP ^ "cross_attn.value.weight"],
                  [hfP ^ "encoder_attn.v_proj.bias", ggP ^ "cross_attn.value.bias"], dDec, dEnc),
                out = resolveLinear (tbl,
                  [hfP ^ "encoder_attn.out_proj.weight", ggP ^ "cross_attn.out.weight"],
                  [hfP ^ "encoder_attn.out_proj.bias", ggP ^ "cross_attn.out.bias"], dDec, dDec)
              },
              mlp = {
                ln = resolveLn (tbl,
                  [hfP ^ "final_layer_norm.weight", ggP ^ "mlp_ln.weight"],
                  [hfP ^ "final_layer_norm.bias", ggP ^ "mlp_ln.bias"], dDec),
                fc1 = resolveLinear (tbl,
                  [hfP ^ "fc1.weight", ggP ^ "mlp.0.weight"],
                  [hfP ^ "fc1.bias", ggP ^ "mlp.0.bias"], 4 * dDec, dDec),
                fc2 = resolveLinear (tbl,
                  [hfP ^ "fc2.weight", ggP ^ "mlp.2.weight"],
                  [hfP ^ "fc2.bias", ggP ^ "mlp.2.bias"], dDec, 4 * dDec)
              }
            }
          end)

      val decTokEmb =
        getOrZero (tbl, [
          "model.decoder.embed_tokens.weight",
          "decoder.embed_tokens.weight",
          "decoder.token_embedding.weight"
        ], [nVocab, dDec])

      val projOut =
        case findTensorOpt (tbl, ["proj_out.weight", "decoder.proj_out.weight", "model.decoder.proj_out.weight"]) of
          SOME t => ensureShape ("proj_out.weight", [nVocab, dDec], t)
        | NONE => decTokEmb
    in
      {
        conv1Weight = getOrZero (tbl, ["model.encoder.conv1.weight", "encoder.conv1.weight"], [dEnc, nMels, 3]),
        conv1Bias = getOrZero (tbl, ["model.encoder.conv1.bias", "encoder.conv1.bias"], [dEnc]),
        conv2Weight = getOrZero (tbl, ["model.encoder.conv2.weight", "encoder.conv2.weight"], [dEnc, dEnc, 3]),
        conv2Bias = getOrZero (tbl, ["model.encoder.conv2.bias", "encoder.conv2.bias"], [dEnc]),
        encPosEmb = encPosEmb,
        encLayers = encLayers,
        encLnPost = resolveLn (tbl,
          ["model.encoder.layer_norm.weight", "encoder.ln_post.weight"],
          ["model.encoder.layer_norm.bias", "encoder.ln_post.bias"], dEnc),
        decTokEmb = decTokEmb,
        decPosEmb = getOrZero (tbl, [
          "model.decoder.embed_positions.weight",
          "decoder.embed_positions.weight",
          "decoder.positional_embedding"
        ], [nTextCtx, dDec]),
        decLayers = decLayers,
        decLn = resolveLn (tbl,
          ["model.decoder.layer_norm.weight", "decoder.ln.weight"],
          ["model.decoder.layer_norm.bias", "decoder.ln.bias"], dDec),
        projOut = projOut
      }
    end

  fun validateConfig (cfg : config) : unit =
    let
      fun pos (lbl, v) = if v <= 0 then failModel ("Whisper config " ^ lbl ^ " must be > 0") else ()
    in
      pos ("nMels", #nMels cfg);
      pos ("nAudioCtx", #nAudioCtx cfg);
      pos ("nAudioState", #nAudioState cfg);
      pos ("nAudioHead", #nAudioHead cfg);
      pos ("nAudioLayer", #nAudioLayer cfg);
      pos ("nTextCtx", #nTextCtx cfg);
      pos ("nTextState", #nTextState cfg);
      pos ("nTextHead", #nTextHead cfg);
      pos ("nTextLayer", #nTextLayer cfg);
      pos ("nVocab", #nVocab cfg);
      if #nAudioState cfg mod #nAudioHead cfg <> 0 then
        failModel "nAudioState must be divisible by nAudioHead"
      else if #nTextState cfg mod #nTextHead cfg <> 0 then
        failModel "nTextState must be divisible by nTextHead"
      else ()
    end

  fun checkConfigMemCap (lim : SpeechError.limits, cfg : config) : unit =
    let
      val cap = IntInf.fromInt (#maxModelBytes lim)
      fun mulCheck (lbl, a, b) =
        let val p = IntInf.* (IntInf.fromInt a, IntInf.fromInt b)
        in
          if IntInf.> (p, cap) then
            failLimit ("Whisper config " ^ lbl ^ " exceeds maxModelBytes")
          else ()
        end
    in
      mulCheck ("nVocab * nTextState", #nVocab cfg, #nTextState cfg);
      mulCheck ("nAudioCtx * nAudioState", #nAudioCtx cfg, #nAudioState cfg);
      mulCheck ("nTextCtx * nTextState", #nTextCtx cfg, #nTextState cfg)
    end

  fun buildModelFromParts (cfg : config, vocab : string vector, tokOpt : Tokenizer.t option,
                           pairs : (string * Real32.real Tensor.t) list) : model =
    let
      val () = validateConfig cfg
      val () =
        if Vector.length vocab <> #nVocab cfg then
          failModel ("vocab length " ^ Int.toString (Vector.length vocab)
                     ^ " does not match nVocab " ^ Int.toString (#nVocab cfg))
        else ()
      val tbl = StringTable.new (Int.max (32, List.length pairs * 2 + 16))
      val () = List.app (fn (name, t) => StringTable.insert (tbl, name, Tensor.contiguous t)) pairs
      val weights = resolveAllWeights (cfg, tbl)
      (* Ensure canonical aliases exist for inspection via getTensor *)
      val () =
        if not (StringTable.member (tbl, "decoder.embed_tokens.weight")) then
          StringTable.insert (tbl, "decoder.embed_tokens.weight", #decTokEmb weights)
        else ()
      val allNames =
        let
          val rawNames =
            "decoder.embed_tokens.weight" :: List.map #1 pairs
          val sorted = ListSort.sort String.compare rawNames
          fun dedup [] = []
            | dedup [x] = [x]
            | dedup (x :: (y :: rest)) =
                if x = y then dedup (y :: rest) else x :: dedup (y :: rest)
        in
          dedup sorted
        end
      val (tokToId, specials) = indexSpecialTokens vocab
    in
      {
        config = cfg,
        vocab = vocab,
        tokToId = tokToId,
        tokenizer = tokOpt,
        tensors = tbl,
        tensorNames = allNames,
        weights = weights,
        specials = specials
      }
    end

  fun buildSyntheticModel {config, vocab, weights} : model =
    buildModelFromParts (config, vocab, NONE, weights)

  fun modelConfig (m : model) : config = #config m
  fun modelVocabSize (m : model) : int = Vector.length (#vocab m)

  fun tensorNames (m : model) : string list = #tensorNames m

  fun getTensor (m : model, name : string) : Real32.real Tensor.t option =
    StringTable.find (#tensors m, name)

  (* ---- GGUF v2/v3 & Legacy GGML Reader + Block Dequantization ---- *)

  fun ggmlBlockSpec (t : int) : int * int =
    case t of
      0 => (1, 4)   (* F32 *)
    | 1 => (1, 2)   (* F16 *)
    | 2 => (32, 18) (* Q4_0 *)
    | 3 => (32, 20) (* Q4_1 *)
    | 8 => (32, 34) (* Q8_0 *)
    | _ => failQuant ("unsupported GGML quantization type id: " ^ Int.toString t)

  fun dequantizeTensor (ggmlType : int, shape : int list, numElems : int,
                        bytes : Word8Vector.vector, baseOff : int) : Real32.real Tensor.t =
    case ggmlType of
      0 =>
        let
          val sl = Word8VectorSlice.slice (bytes, baseOff, SOME (numElems * 4))
        in
          Tensor.fromBytes TensorDtype.f32 {
            shape = shape,
            order = Tensor.COrder,
            bytes = Word8VectorSlice.vector sl
          }
        end
    | 1 =>
        let
          val out = Word8Array.array (numElems * 4, 0w0)
          fun loop i =
            if i >= numElems then ()
            else
              let
                val u16 = Binary.getU16LE (bytes, baseOff + i * 2)
                val x = f16BitsToReal u16
              in
                BinaryFloat.setF32LE (out, i * 4, x);
                loop (i + 1)
              end
        in
          loop 0;
          Tensor.fromBytes TensorDtype.f32 {
            shape = shape,
            order = Tensor.COrder,
            bytes = Word8Array.vector out
          }
        end
    | 8 =>
        let
          val () =
            if numElems mod 32 <> 0 then
              failQuant ("Q8_0 element count must be a multiple of 32, got " ^ Int.toString numElems)
            else ()
          val nBlocks = numElems div 32
          val out = Word8Array.array (numElems * 4, 0w0)
          fun loopB b =
            if b >= nBlocks then ()
            else
              let
                val boff = baseOff + b * 34
                val d = f16BitsToReal (Binary.getU16LE (bytes, boff))
                val outBase = b * 32
                fun loopJ j =
                  if j >= 32 then ()
                  else
                    let
                      val q = Binary.getI8 (bytes, boff + 2 + j)
                    in
                      BinaryFloat.setF32LE (out, (outBase + j) * 4, d * Real.fromInt q);
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopB (b + 1)
              end
        in
          loopB 0;
          Tensor.fromBytes TensorDtype.f32 {
            shape = shape,
            order = Tensor.COrder,
            bytes = Word8Array.vector out
          }
        end
    | 2 =>
        let
          val () =
            if numElems mod 32 <> 0 then
              failQuant ("Q4_0 element count must be a multiple of 32, got " ^ Int.toString numElems)
            else ()
          val nBlocks = numElems div 32
          val out = Word8Array.array (numElems * 4, 0w0)
          fun loopB b =
            if b >= nBlocks then ()
            else
              let
                val boff = baseOff + b * 18
                val d = f16BitsToReal (Binary.getU16LE (bytes, boff))
                val outBase = b * 32
                fun loopJ j =
                  if j >= 16 then ()
                  else
                    let
                      val v = Binary.getU8 (bytes, boff + 2 + j)
                      val q0 = (v mod 16) - 8
                      val q1 = (v div 16) - 8
                    in
                      BinaryFloat.setF32LE (out, (outBase + j) * 4, d * Real.fromInt q0);
                      BinaryFloat.setF32LE (out, (outBase + j + 16) * 4, d * Real.fromInt q1);
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopB (b + 1)
              end
        in
          loopB 0;
          Tensor.fromBytes TensorDtype.f32 {
            shape = shape,
            order = Tensor.COrder,
            bytes = Word8Array.vector out
          }
        end
    | 3 =>
        let
          val () =
            if numElems mod 32 <> 0 then
              failQuant ("Q4_1 element count must be a multiple of 32, got " ^ Int.toString numElems)
            else ()
          val nBlocks = numElems div 32
          val out = Word8Array.array (numElems * 4, 0w0)
          fun loopB b =
            if b >= nBlocks then ()
            else
              let
                val boff = baseOff + b * 20
                val d = f16BitsToReal (Binary.getU16LE (bytes, boff))
                val m = f16BitsToReal (Binary.getU16LE (bytes, boff + 2))
                val outBase = b * 32
                fun loopJ j =
                  if j >= 16 then ()
                  else
                    let
                      val v = Binary.getU8 (bytes, boff + 4 + j)
                      val q0 = v mod 16
                      val q1 = v div 16
                    in
                      BinaryFloat.setF32LE (out, (outBase + j) * 4, d * Real.fromInt q0 + m);
                      BinaryFloat.setF32LE (out, (outBase + j + 16) * 4, d * Real.fromInt q1 + m);
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopB (b + 1)
              end
        in
          loopB 0;
          Tensor.fromBytes TensorDtype.f32 {
            shape = shape,
            order = Tensor.COrder,
            bytes = Word8Array.vector out
          }
        end
    | _ => failQuant ("unsupported GGML quantization type id: " ^ Int.toString ggmlType)

  datatype gguf_val =
      GInt of IntInf.int
    | GFloat of real
    | GBool of bool
    | GStr of string
    | GArr of gguf_val list

  fun inferConfigFromMetaAndTensors (meta : (string * gguf_val) list,
                                     tensors : (string * Real32.real Tensor.t) list,
                                     vocabLen : int) : config =
    let
      fun findMetaInt (keys : string list, default : int) : int =
        case keys of
          [] => default
        | k :: ks =>
            (case List.find (fn (mk, _) => mk = k) meta of
               SOME (_, GInt v) =>
                 if IntInf.<= (v, IntInf.fromInt 0) then
                   failModel ("GGUF metadata " ^ k ^ " must be positive")
                 else if IntInf.> (v, IntInf.fromInt 1000000) then
                   failLimit ("GGUF metadata " ^ k ^ " exceeds limit")
                 else
                   IntInf.toInt v
             | _ => findMetaInt (ks, default))

      fun findTensorShape (names : string list) : int list option =
        case names of
          [] => NONE
        | n :: ns =>
            (case List.find (fn (tn, _) => tn = n) tensors of
               SOME (_, t) => SOME (Tensor.shape t)
             | NONE => findTensorShape ns)

      fun countLayers (prefixes : string list) : int =
        let
          fun loop idx =
            let
              val sIdx = Int.toString idx
              val found =
                List.exists (fn (tn, _) =>
                  List.exists (fn p => String.isPrefix (p ^ sIdx ^ ".") tn) prefixes) tensors
            in
              if found then loop (idx + 1) else idx
            end
        in
          loop 0
        end

      val hasWhisperHint =
        Option.isSome (findTensorShape [
          "model.encoder.conv1.weight", "encoder.conv1.weight",
          "model.decoder.embed_tokens.weight", "decoder.token_embedding.weight", "decoder.embed_tokens.weight"
        ])
        orelse List.exists (fn (k, _) => String.isPrefix "whisper." k) meta

      val (inferredState, inferredMels) =
        case findTensorShape ["model.encoder.conv1.weight", "encoder.conv1.weight"] of
          SOME [d, m, _] => (d, m)
        | _ => if hasWhisperHint then (384, 80) else (4, 80)

      val inferredAudioCtx =
        case findTensorShape ["model.encoder.embed_positions.weight", "encoder.positional_embedding"] of
          SOME [ctx, _] => ctx
        | _ => if hasWhisperHint then 1500 else 2

      val (inferredVocab, inferredDecState) =
        case findTensorShape ["model.decoder.embed_tokens.weight", "decoder.token_embedding.weight", "decoder.embed_tokens.weight"] of
          SOME [v, d] => (v, d)
        | _ => (if vocabLen > 0 then vocabLen else if hasWhisperHint then 51865 else 4, inferredState)

      val inferredTextCtx =
        case findTensorShape ["model.decoder.embed_positions.weight", "decoder.positional_embedding", "decoder.embed_positions.weight"] of
          SOME [ctx, _] => ctx
        | _ => if hasWhisperHint then 448 else 4

      val inferredEncLayers = Int.max (1, countLayers ["model.encoder.layers.", "encoder.blocks."])
      val inferredDecLayers = Int.max (1, countLayers ["model.decoder.layers.", "decoder.blocks."])

      val nMels = findMetaInt (["whisper.encoder.mel_count", "whisper.n_mels"], inferredMels)
      val nAudioCtx = findMetaInt (["whisper.encoder.context_length", "whisper.n_audio_ctx"], inferredAudioCtx)
      val nAudioState = findMetaInt (["whisper.encoder.embedding_length", "whisper.n_audio_state"], inferredState)
      val nAudioHead = findMetaInt (["whisper.encoder.attention.head_count", "whisper.n_audio_head"],
        if nAudioState >= 64 andalso nAudioState mod 64 = 0 then nAudioState div 64
        else if nAudioState mod 4 = 0 then 4
        else if nAudioState mod 2 = 0 then 2
        else 1)
      val nAudioLayer = findMetaInt (["whisper.encoder.block_count", "whisper.n_audio_layer"], inferredEncLayers)
      val nTextCtx = findMetaInt (["whisper.decoder.context_length", "whisper.n_text_ctx"], inferredTextCtx)
      val nTextState = findMetaInt (["whisper.decoder.embedding_length", "whisper.n_text_state"], inferredDecState)
      val nTextHead = findMetaInt (["whisper.decoder.attention.head_count", "whisper.n_text_head"],
        if nTextState >= 64 andalso nTextState mod 64 = 0 then nTextState div 64
        else if nTextState mod 4 = 0 then 4
        else if nTextState mod 2 = 0 then 2
        else 1)
      val nTextLayer = findMetaInt (["whisper.decoder.block_count", "whisper.n_text_layer"], inferredDecLayers)
      val nVocab = findMetaInt (["whisper.vocab_size", "whisper.n_vocab"], inferredVocab)
    in
      {
        nMels = nMels,
        nAudioCtx = nAudioCtx,
        nAudioState = nAudioState,
        nAudioHead = nAudioHead,
        nAudioLayer = nAudioLayer,
        nTextCtx = nTextCtx,
        nTextState = nTextState,
        nTextHead = nTextHead,
        nTextLayer = nTextLayer,
        nVocab = nVocab
      }
    end

  fun defaultVocabVec (n : int) : string vector =
    Vector.tabulate (n, fn i =>
      case i of
        0 => "<|endoftext|>"
      | 1 => "<|startoftranscript|>"
      | _ => "<tok" ^ Int.toString i ^ ">")

  fun parseGgufContainer (lim : SpeechError.limits, bytes : Word8Vector.vector) : model =
    let
      val totalLen = Word8Vector.length bytes
      val () = if totalLen < 24 then failModel "GGUF header shorter than 24 bytes" else ()
      val version = Binary.getU32LE (bytes, 4)
      val () =
        if version <> 0w2 andalso version <> 0w3 then
          failModel ("unsupported GGUF version (expected 2 or 3): " ^ Word32.toString version)
        else ()
      val tensorCountInf = Binary.getU64LE (bytes, 8)
      val tensorCount = safeIntInfBound ("GGUF tensor_count", #maxTensors lim, tensorCountInf)
      val kvCountInf = Binary.getU64LE (bytes, 16)
      val maxKvCap = Int.min (#maxModelBytes lim, Int.max (4096, #maxTensors lim * 16))
      val kvCount = safeIntInfBound ("GGUF metadata_kv_count", maxKvCap, kvCountInf)

      fun ensureAvail (pos : int, need : int, label : string) : unit =
        if need < 0 orelse pos < 0 orelse need > totalLen - pos then
          failModel ("truncated GGUF payload while reading " ^ label)
        else ()

      fun readGgufStr (pos : int, label : string) : string * int =
        let
          val () = ensureAvail (pos, 8, label ^ " length")
          val lenInf = Binary.getU64LE (bytes, pos)
          val strLen = safeIntInfBound ("GGUF string length", #maxModelBytes lim, lenInf)
          val pos1 = pos + 8
          val () = ensureAvail (pos1, strLen, label ^ " bytes")
          val s = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, pos1, SOME strLen)))
        in
          (s, pos1 + strLen)
        end

      fun readGgufVal (depth : int, vtype : Word32.word, pos : int) : gguf_val * int =
        let
          val () = SpeechError.checkCap ("ggufMetaDepth", 16, depth)
        in
          case Word32.toInt vtype of
            0 => (ensureAvail (pos, 1, "uint8"); (GInt (IntInf.fromInt (Binary.getU8 (bytes, pos))), pos + 1))
          | 1 => (ensureAvail (pos, 1, "int8"); (GInt (IntInf.fromInt (Binary.getI8 (bytes, pos))), pos + 1))
          | 2 => (ensureAvail (pos, 2, "uint16"); (GInt (IntInf.fromInt (Binary.getU16LE (bytes, pos))), pos + 2))
          | 3 => (ensureAvail (pos, 2, "int16"); (GInt (IntInf.fromInt (Binary.getI16LE (bytes, pos))), pos + 2))
          | 4 => (ensureAvail (pos, 4, "uint32");
                  (GInt (IntInf.fromLarge (Word32.toLargeInt (Binary.getU32LE (bytes, pos)))), pos + 4))
          | 5 => (ensureAvail (pos, 4, "int32");
                  (GInt (IntInf.fromLarge (Int32.toLarge (Binary.getI32LE (bytes, pos)))), pos + 4))
          | 6 => (ensureAvail (pos, 4, "float32"); (GFloat (BinaryFloat.getF32LE (bytes, pos)), pos + 4))
          | 7 => (ensureAvail (pos, 1, "bool"); (GBool (Binary.getU8 (bytes, pos) <> 0), pos + 1))
          | 8 => let val (s, p') = readGgufStr (pos, "metadata string") in (GStr s, p') end
          | 9 =>
              let
                val () = ensureAvail (pos, 12, "array header")
                val elemType = Binary.getU32LE (bytes, pos)
                val cntInf = Binary.getU64LE (bytes, pos + 4)
                val maxArrCap = Int.min (#maxModelBytes lim, Int.max (65536, totalLen - (pos + 12)))
                val cnt = safeIntInfBound ("GGUF metadata array count", maxArrCap, cntInf)
                val pos1 = pos + 12
                val () = if cnt > totalLen - pos1 then failModel "truncated GGUF metadata array" else ()
                fun readElems (i, p, acc) =
                  if i >= cnt then (GArr (List.rev acc), p)
                  else
                    let val (ev, p') = readGgufVal (depth + 1, elemType, p)
                    in readElems (i + 1, p', ev :: acc) end
              in
                readElems (0, pos1, [])
              end
          | 10 => (ensureAvail (pos, 8, "uint64"); (GInt (Binary.getU64LE (bytes, pos)), pos + 8))
          | 11 => (ensureAvail (pos, 8, "int64"); (GInt (Binary.getI64LE (bytes, pos)), pos + 8))
          | 12 => (ensureAvail (pos, 8, "float64"); (GFloat (BinaryFloat.getF64LE (bytes, pos)), pos + 8))
          | other => failModel ("unsupported GGUF metadata value type: " ^ Int.toString other)
        end

      fun readMeta (i, pos, acc) =
        if i >= kvCount then (List.rev acc, pos)
        else
          let
            val (k, p1) = readGgufStr (pos, "metadata key")
            val () = ensureAvail (p1, 4, "metadata value type")
            val vtype = Binary.getU32LE (bytes, p1)
            val (v, p2) = readGgufVal (1, vtype, p1 + 4)
          in
            readMeta (i + 1, p2, (k, v) :: acc)
          end

      val (meta, posAfterMeta) = readMeta (0, 24, [])

      type raw_tensor_info = {
        name : string,
        shape : int list,
        numElems : int,
        ggmlType : int,
        offset : IntInf.int,
        byteSize : IntInf.int
      }

      val maxElemsInf = IntInf.fromInt (#maxModelBytes lim)
      fun readTensorInfos (i, pos, acc) =
        if i >= tensorCount then (List.rev acc, pos)
        else
          let
            val (name, p1) = readGgufStr (pos, "tensor name")
            val () = ensureAvail (p1, 4, "tensor n_dims")
            val nDimsW = Binary.getU32LE (bytes, p1)
            val () =
              if Word32.> (nDimsW, 0w8) then
                failLimit ("GGUF tensor '" ^ name ^ "' n_dims exceeds 8")
              else ()
            val nDims = Word32.toInt nDimsW
            val p2 = p1 + 4
            val () = ensureAvail (p2, nDims * 8 + 12, "tensor dims and descriptor")
            fun readDims (dIdx, p, revDims, prodInf) =
              if dIdx >= nDims then (revDims, p, prodInf)
              else
                let
                  val dimInf = Binary.getU64LE (bytes, p)
                  val d = safeIntInfBound ("tensor dimension", #maxModelBytes lim, dimInf)
                  val prod' = IntInf.* (prodInf, dimInf)
                  val () =
                    if IntInf.> (prod', maxElemsInf) then
                      failLimit ("GGUF tensor '" ^ name ^ "' element count exceeds maxModelBytes")
                    else ()
                in
                  readDims (dIdx + 1, p + 8, d :: revDims, prod')
                end
            val (cOrderShape, p3, prodInf) = readDims (0, p2, [], IntInf.fromInt 1)
            val numElems = IntInf.toInt prodInf
            val ggmlType = Word32.toInt (Binary.getU32LE (bytes, p3))
            val offsetInf = Binary.getU64LE (bytes, p3 + 4)
            val (blockSz, typeSz) = ggmlBlockSpec ggmlType
            val () =
              if numElems mod blockSz <> 0 then
                failQuant ("GGUF tensor '" ^ name ^ "' element count not divisible by block size")
              else ()
            val nBlocks = IntInf.div (prodInf, IntInf.fromInt blockSz)
            val byteSizeInf = IntInf.* (nBlocks, IntInf.fromInt typeSz)
            val info : raw_tensor_info = {
              name = name,
              shape = if nDims = 0 then [1] else cOrderShape,
              numElems = numElems,
              ggmlType = ggmlType,
              offset = offsetInf,
              byteSize = byteSizeInf
            }
          in
            readTensorInfos (i + 1, p3 + 12, info :: acc)
          end

      val (infos, posAfterInfos) = readTensorInfos (0, posAfterMeta, [])

      val alignment =
        case List.find (fn (k, _) => k = "general.alignment") meta of
          SOME (_, GInt a) =>
            if IntInf.>= (a, IntInf.fromInt 1) andalso IntInf.<= (a, IntInf.fromInt 4096) then
              IntInf.toInt a
            else failModel "invalid general.alignment in GGUF"
        | _ => 32

      val dataBase =
        if tensorCount = 0 then posAfterInfos
        else ((posAfterInfos + alignment - 1) div alignment) * alignment
      val () =
        if dataBase > totalLen then failModel "truncated GGUF before tensor data section" else ()

      val totalLenInf = IntInf.fromInt totalLen
      val dataBaseInf = IntInf.fromInt dataBase
      val loadedTensors =
        List.map (fn (info : raw_tensor_info) =>
          let
            val absStartInf = IntInf.+ (dataBaseInf, #offset info)
            val absEndInf = IntInf.+ (absStartInf, #byteSize info)
            val () =
              if IntInf.< (#offset info, IntInf.fromInt 0) orelse IntInf.> (absEndInf, totalLenInf) then
                failModel ("GGUF tensor '" ^ #name info ^ "' data out of bounds")
              else ()
            val absStart = IntInf.toInt absStartInf
          in
            (#name info, dequantizeTensor (#ggmlType info, #shape info, #numElems info, bytes, absStart))
          end) infos

      val vocabList =
        case List.find (fn (k, _) => k = "tokenizer.ggml.tokens") meta of
          SOME (_, GArr xs) =>
            List.map (fn v =>
              case v of
                GStr s => s
              | _ => failModel "tokenizer.ggml.tokens entry must be string") xs
        | _ => []

      val cfg = inferConfigFromMetaAndTensors (meta, loadedTensors, List.length vocabList)
      val () = checkConfigMemCap (lim, cfg)
      val vocab =
        if null vocabList then defaultVocabVec (#nVocab cfg)
        else
          let
            val vl = List.length vocabList
          in
            if vl = #nVocab cfg then Vector.fromList vocabList
            else if vl < #nVocab cfg then
              let
                val baseVec = Vector.fromList vocabList
              in
                Vector.tabulate (#nVocab cfg, fn i =>
                  if i < vl then Vector.sub (baseVec, i)
                  else "<extra" ^ Int.toString i ^ ">")
              end
            else
              Vector.tabulate (#nVocab cfg, fn i => List.nth (vocabList, i))
          end
    in
      buildModelFromParts (cfg, vocab, NONE, loadedTensors)
    end

  fun parseLegacyGgml (lim : SpeechError.limits, bytes : Word8Vector.vector,
                       hasVersion : bool, alignData : bool) : model =
    let
      val totalLen = Word8Vector.length bytes
      fun ensureAvail (pos : int, need : int, label : string) : unit =
        if need < 0 orelse pos < 0 orelse need > totalLen - pos then
          failModel ("truncated GGML payload while reading " ^ label)
        else ()

      fun readI32 (pos : int, label : string) : int * int =
        let
          val () = ensureAvail (pos, 4, label)
          val v = Int32.toLarge (Binary.getI32LE (bytes, pos))
          val n = safeIntInfBound (label, #maxModelBytes lim, IntInf.fromLarge v)
        in
          (n, pos + 4)
        end

      val pos0 =
        if hasVersion then
          let
            val (ver, p1) = readI32 (4, "GGML version")
            val () = if ver < 1 orelse ver > 3 then failModel ("unsupported GGML version: " ^ Int.toString ver) else ()
          in p1 end
        else 4

      val () = ensureAvail (pos0, 44, "Whisper GGML hparams")
      val (nVocab, p1) = readI32 (pos0, "n_vocab")
      val (nAudioCtx, p2) = readI32 (p1, "n_audio_ctx")
      val (nAudioState, p3) = readI32 (p2, "n_audio_state")
      val (nAudioHead, p4) = readI32 (p3, "n_audio_head")
      val (nAudioLayer, p5) = readI32 (p4, "n_audio_layer")
      val (nTextCtx, p6) = readI32 (p5, "n_text_ctx")
      val (nTextState, p7) = readI32 (p6, "n_text_state")
      val (nTextHead, p8) = readI32 (p7, "n_text_head")
      val (nTextLayer, p9) = readI32 (p8, "n_text_layer")
      val (nMels, p10) = readI32 (p9, "n_mels")
      val (_, p11) = readI32 (p10, "ftype")

      (* Mel filters section *)
      val (nMelFilt, p12) = readI32 (p11, "filters.n_mel")
      val (nFftFilt, p13) = readI32 (p12, "filters.n_fft")
      val filtBytesInf = IntInf.* (IntInf.fromInt nMelFilt, IntInf.* (IntInf.fromInt nFftFilt, IntInf.fromInt 4))
      val filtBytes = safeIntInfBound ("GGML mel filters bytes", #maxModelBytes lim, filtBytesInf)
      val () = ensureAvail (p13, filtBytes, "mel filters data")
      val p14 = p13 + filtBytes

      (* Vocab section *)
      val (nVocabToks, p15) = readI32 (p14, "vocab token count")
      val () = SpeechError.checkCap ("ggmlVocabTokens", #maxModelBytes lim, nVocabToks)
      fun readToks (i, p, acc) =
        if i >= nVocabToks then (List.rev acc, p)
        else
          let
            val (tLen, p') = readI32 (p, "vocab token length")
            val () = ensureAvail (p', tLen, "vocab token bytes")
            val tok = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, p', SOME tLen)))
          in
            readToks (i + 1, p' + tLen, tok :: acc)
          end
      val (tokList, posTensors) = readToks (0, p15, [])

      val maxElemsInf = IntInf.fromInt (#maxModelBytes lim)
      fun readTensors (count, p, acc) =
        if p >= totalLen then List.rev acc
        else
          let
            val () = SpeechError.checkCap ("tensors", #maxTensors lim, count + 1)
            val (nDims, pa) = readI32 (p, "tensor n_dims")
            val () = if nDims < 1 orelse nDims > 4 then failModel "GGML tensor n_dims out of range (1..4)" else ()
            val (nameLen, pb) = readI32 (pa, "tensor name_len")
            val () = if nameLen <= 0 orelse nameLen > 4096 then failModel "GGML tensor name_len invalid" else ()
            val (ftype, pc) = readI32 (pb, "tensor ftype")
            val (blockSz, typeSz) = ggmlBlockSpec ftype

            fun readDims (d, pd, revDims, prodInf) =
              if d >= nDims then (revDims, pd, prodInf)
              else
                let
                  val (dimVal, pd') = readI32 (pd, "tensor dim")
                  val () = if dimVal <= 0 then failModel "GGML tensor dim must be > 0" else ()
                  val prod' = IntInf.* (prodInf, IntInf.fromInt dimVal)
                  val () =
                    if IntInf.> (prod', maxElemsInf) then
                      failLimit "GGML tensor element count exceeds maxModelBytes"
                    else ()
                in
                  readDims (d + 1, pd', dimVal :: revDims, prod')
                end
            val (cOrderShape, pd, prodInf) = readDims (0, pc, [], IntInf.fromInt 1)
            val () = ensureAvail (pd, nameLen, "tensor name")
            val tName = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, pd, SOME nameLen)))
            val pe = pd + nameLen
            val dataOff = if alignData then ((pe + 31) div 32) * 32 else pe
            val numElems = IntInf.toInt prodInf
            val () =
              if numElems mod blockSz <> 0 then
                failQuant ("GGML tensor '" ^ tName ^ "' element count not divisible by block size")
              else ()
            val nBlocks = IntInf.div (prodInf, IntInf.fromInt blockSz)
            val byteSize = safeIntInfBound ("tensor byte size", #maxModelBytes lim, IntInf.* (nBlocks, IntInf.fromInt typeSz))
            val () = ensureAvail (dataOff, byteSize, "tensor '" ^ tName ^ "' data")
            val t = dequantizeTensor (ftype, cOrderShape, numElems, bytes, dataOff)
          in
            readTensors (count + 1, dataOff + byteSize, (tName, t) :: acc)
          end

      val loadedTensors = readTensors (0, posTensors, [])
      val cfg : config = {
        nMels = nMels,
        nAudioCtx = nAudioCtx,
        nAudioState = nAudioState,
        nAudioHead = nAudioHead,
        nAudioLayer = nAudioLayer,
        nTextCtx = nTextCtx,
        nTextState = nTextState,
        nTextHead = nTextHead,
        nTextLayer = nTextLayer,
        nVocab = nVocab
      }
      val () = checkConfigMemCap (lim, cfg)
      val tokVec =
        if null tokList then defaultVocabVec nVocab
        else
          let val tl = List.length tokList
          in
            if tl = nVocab then Vector.fromList tokList
            else if tl < nVocab then
              let val baseVec = Vector.fromList tokList
              in
                Vector.tabulate (nVocab, fn i =>
                  if i < tl then Vector.sub (baseVec, i) else "<extra" ^ Int.toString i ^ ">")
              end
            else Vector.tabulate (nVocab, fn i => List.nth (tokList, i))
          end
    in
      buildModelFromParts (cfg, tokVec, NONE, loadedTensors)
    end

  fun loadGgufWithLimits (lim : SpeechError.limits) (bytes : Word8Vector.vector) : model =
    let
      val () = SpeechError.validateLimits lim
      val totalLen = Word8Vector.length bytes
      val () = SpeechError.checkCap ("modelBytes", #maxModelBytes lim, totalLen)
      val () = if totalLen < 4 then failModel "model file shorter than 4-byte magic" else ()
      val magic = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME 4)))
    in
      if magic = "GGUF" then
        parseGgufContainer (lim, bytes)
      else if magic = "lmgg" orelse magic = "ggml" then
        parseLegacyGgml (lim, bytes, false, false)
      else if magic = "fmgg" orelse magic = "ggmf" then
        parseLegacyGgml (lim, bytes, true, false)
      else if magic = "tjgg" orelse magic = "ggjt" then
        parseLegacyGgml (lim, bytes, true, true)
      else
        failModel ("unrecognized GGUF/GGML magic header: '" ^ magic ^ "'")
    end

  fun loadGgufBytes bytes = loadGgufWithLimits SpeechError.defaults bytes

  fun readBoundedBytes (lim : SpeechError.limits, label : string, path : string) : Word8Vector.vector =
    let
      val () = SpeechError.validateLimits lim
    in
      FileIo.readBytesBounded (IntInf.fromInt (#maxModelBytes lim), path)
      handle FileIo.FileTooLarge _ =>
               failLimit (label ^ " file exceeds maxModelBytes: " ^ path)
           | IO.Io {name, ...} =>
               failModel ("failed to read " ^ label ^ " file: " ^ name)
    end

  fun readBoundedText (lim : SpeechError.limits, label : string, path : string) : string =
    let
      val () = SpeechError.validateLimits lim
    in
      FileIo.readTextBounded (IntInf.fromInt (#maxModelBytes lim), path)
      handle FileIo.FileTooLarge _ =>
               failLimit (label ^ " file exceeds maxModelBytes: " ^ path)
           | IO.Io {name, ...} =>
               failModel ("failed to read " ^ label ^ " file: " ^ name)
    end

  fun loadGgufFileWithLimits (lim : SpeechError.limits) (path : string) : model =
    loadGgufWithLimits lim (readBoundedBytes (lim, "GGUF", path))

  fun loadGgufFile path = loadGgufFileWithLimits SpeechError.defaults path

  (* ---- HuggingFace .safetensors Loader ---- *)

  fun loadSafetensorsWithLimits (lim : SpeechError.limits)
      ({weightsBytes, configJson, tokenizerJson} :
        {weightsBytes : Word8Vector.vector, configJson : string, tokenizerJson : string}) : model =
    let
      val () = SpeechError.validateLimits lim
      val () = SpeechError.checkCap ("weightsBytes", #maxModelBytes lim, Word8Vector.length weightsBytes)
      val () = SpeechError.checkCap ("configJsonBytes", #maxModelBytes lim, String.size configJson)
      val () = SpeechError.checkCap ("tokenizerJsonBytes", #maxModelBytes lim, String.size tokenizerJson)

      val tLim : TensorError.limits = {
        maxRank = 8,
        maxElements = IntInf.fromInt (#maxModelBytes lim),
        maxBytes = IntInf.fromInt (#maxModelBytes lim),
        maxHeaderBytes = Int.min (16777216, #maxModelBytes lim),
        maxEntries = #maxTensors lim,
        maxEinsumOperands = 16,
        maxLapackIter = 100
      }

      val decoded =
        TensorSafetensors.decode tLim weightsBytes
        handle TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
                 failLimit ("safetensors: " ^ message)
             | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
                 failQuant ("safetensors: " ^ message)
             | TensorError.TensorError {message, ...} =>
                 failModel ("safetensors: " ^ message)

      val f32Tensors =
        List.map (fn (name, dyn) =>
          let
            val t =
              case dyn of
                DynTensor.F32 x => x
              | DynTensor.F16 x => Tensor.cast TensorDtype.f32 x
              | DynTensor.BF16 x => Tensor.cast TensorDtype.f32 x
              | DynTensor.F64 x => Tensor.cast TensorDtype.f32 x
              | _ => failQuant ("safetensors: unsupported weight dtype for '" ^ name ^ "'")
          in
            (name, t)
          end) (#tensors decoded)

      val cfgVal =
        Json.parse configJson
        handle JsonPos.JsonError {message, ...} =>
          failModel ("invalid config.json: " ^ message)

      fun cfgInt (keys : string list, default : int) : int =
        case keys of
          [] => default
        | k :: ks =>
            (case Option.mapPartial Json.toInt (Json.getField (k, cfgVal)) of
               SOME v => if v > 0 then v else failModel ("config.json " ^ k ^ " must be > 0")
             | NONE => cfgInt (ks, default))

      val nLim : NlpLimits.t = {
        maxInputBytes = #maxModelBytes lim,
        maxTokens = #maxDecodeTokens lim,
        maxVocabSize = Int.max (65536, #maxModelBytes lim div 4),
        maxMerges = Int.max (65536, #maxModelBytes lim div 4),
        maxAffixRules = 1024,
        maxCompoundDepth = 8,
        maxSuggestions = 16,
        maxChartLen = 128,
        maxBeamWidth = #maxBeamWidth lim,
        maxDecompressedBytes = #maxModelBytes lim
      }

      val tok =
        Tokenizer.fromJsonString nLim tokenizerJson
        handle NlpError.Error {category = NlpError.LimitExceeded, message, ...} =>
                 failLimit ("tokenizer.json: " ^ message)
             | NlpError.Error {message, ...} =>
                 failModel ("tokenizer.json: " ^ message)

      val tokVocabSz = Tokenizer.vocabSize tok
      val baseCfg = inferConfigFromMetaAndTensors ([], f32Tensors, tokVocabSz)
      val cfg : config = {
        nMels = cfgInt (["num_mel_bins", "n_mels"], #nMels baseCfg),
        nAudioCtx = cfgInt (["max_source_positions", "n_audio_ctx"], #nAudioCtx baseCfg),
        nAudioState = cfgInt (["d_model", "n_audio_state"], #nAudioState baseCfg),
        nAudioHead = cfgInt (["encoder_attention_heads", "n_audio_head"], #nAudioHead baseCfg),
        nAudioLayer = cfgInt (["encoder_layers", "n_audio_layer"], #nAudioLayer baseCfg),
        nTextCtx = cfgInt (["max_target_positions", "n_text_ctx"], #nTextCtx baseCfg),
        nTextState = cfgInt (["d_model", "n_text_state"], #nTextState baseCfg),
        nTextHead = cfgInt (["decoder_attention_heads", "n_text_head"], #nTextHead baseCfg),
        nTextLayer = cfgInt (["decoder_layers", "n_text_layer"], #nTextLayer baseCfg),
        nVocab = cfgInt (["vocab_size", "n_vocab"], if tokVocabSz > 0 then tokVocabSz else #nVocab baseCfg)
      }
      val () = checkConfigMemCap (lim, cfg)

      val vocab =
        Vector.tabulate (#nVocab cfg, fn i =>
          case Tokenizer.idToToken (tok, i) of
            SOME s => s
          | NONE => "<extra" ^ Int.toString i ^ ">")
    in
      buildModelFromParts (cfg, vocab, SOME tok, f32Tensors)
    end

  fun loadSafetensorsBytes args = loadSafetensorsWithLimits SpeechError.defaults args

  fun loadSafetensors {weightsPath, configJsonPath, tokenizerJsonPath} =
    let
      val lim = SpeechError.defaults
    in
      loadSafetensorsWithLimits lim {
        weightsBytes = readBoundedBytes (lim, "safetensors weights", weightsPath),
        configJson = readBoundedText (lim, "config.json", configJsonPath),
        tokenizerJson = readBoundedText (lim, "tokenizer.json", tokenizerJsonPath)
      }
    end

  (* ---- Whisper Transformer Tensor Operations (F32 + Blas.gemm) ---- *)

  val one32 = r32 1.0
  val zero32 = r32 0.0
  val invSqrt2 = 1.0 / Math.sqrt 2.0

  fun geluF32 (x : Real32.real Tensor.t) : Real32.real Tensor.t =
    let
      val xc = Tensor.contiguous x
      val raw = Tensor.toCompactBytes xc
      val n = Tensor.size xc
      val out = Word8Array.array (n * 4, 0w0)
      fun loop i =
        if i >= n then ()
        else
          let
            val v = BinaryFloat.getF32LE (raw, i * 4)
            val g = 0.5 * v * (1.0 + Special.erf (v * invSqrt2))
          in
            BinaryFloat.setF32LE (out, i * 4, g);
            loop (i + 1)
          end
    in
      loop 0;
      Tensor.fromBytes TensorDtype.f32 {
        shape = Tensor.shape xc,
        order = Tensor.COrder,
        bytes = Word8Array.vector out
      }
    end

  fun layerNormF32 (x : Real32.real Tensor.t, ln : ln_weights) : Real32.real Tensor.t =
    let
      val xc = Tensor.contiguous x
      val (rows, cols) =
        case Tensor.shape xc of
          [r, c] => (r, c)
        | _ => failModel "layerNormF32 expects 2-D tensor [rows, cols]"
      val xRaw = Tensor.toCompactBytes xc
      val wRaw = Tensor.toCompactBytes (#weight ln)
      val bRaw = Tensor.toCompactBytes (#bias ln)
      val out = Word8Array.array (rows * cols * 4, 0w0)
      val colsR = Real.fromInt cols
      val eps = 1.0e~5

      fun loopRow r =
        if r >= rows then ()
        else
          let
            val base = r * cols
            fun sumLoop (c, acc) =
              if c >= cols then acc
              else sumLoop (c + 1, acc + BinaryFloat.getF32LE (xRaw, (base + c) * 4))
            val mu = sumLoop (0, 0.0) / colsR
            fun varLoop (c, acc) =
              if c >= cols then acc
              else
                let val d = BinaryFloat.getF32LE (xRaw, (base + c) * 4) - mu
                in varLoop (c + 1, acc + d * d) end
            val variance = varLoop (0, 0.0) / colsR
            val invStd = 1.0 / Math.sqrt (variance + eps)
            fun normLoop c =
              if c >= cols then ()
              else
                let
                  val off = (base + c) * 4
                  val xv = BinaryFloat.getF32LE (xRaw, off)
                  val wv = BinaryFloat.getF32LE (wRaw, c * 4)
                  val bv = BinaryFloat.getF32LE (bRaw, c * 4)
                  val y = ((xv - mu) * invStd) * wv + bv
                in
                  BinaryFloat.setF32LE (out, off, y);
                  normLoop (c + 1)
                end
          in
            normLoop 0;
            loopRow (r + 1)
          end
    in
      loopRow 0;
      Tensor.fromBytes TensorDtype.f32 {
        shape = [rows, cols],
        order = Tensor.COrder,
        bytes = Word8Array.vector out
      }
    end

  fun addBias2d (mat : Real32.real Tensor.t, bias : Real32.real Tensor.t) : Real32.real Tensor.t =
    Tensor.add (mat, Tensor.unsqueeze (bias, 0))

  fun linearF32 (x : Real32.real Tensor.t, lw : linear_weights) : Real32.real Tensor.t =
    let
      val y = Blas.gemm {
        transA = Blas.NoTrans,
        transB = Blas.Trans,
        alpha = one32,
        a = x,
        b = #weight lw,
        beta = zero32,
        c = NONE
      }
    in
      case #bias lw of
        NONE => y
      | SOME b => addBias2d (y, b)
    end

  fun conv1dF32 (x : Real32.real Tensor.t, w : Real32.real Tensor.t, b : Real32.real Tensor.t,
                 stride : int, pad : int) : Real32.real Tensor.t =
    let
      val (inCh, tIn) =
        case Tensor.shape x of
          [c, t] => (c, t)
        | _ => failModel "conv1dF32 expects 2-D input [inCh, T]"
      val (outCh, wInCh, kSize) =
        case Tensor.shape w of
          [oc, ic, k] => (oc, ic, k)
        | _ => failModel "conv1dF32 expects 3-D weight [outCh, inCh, k]"
      val () =
        if wInCh <> inCh then failModel "conv1dF32 channel mismatch" else ()
      val padded =
        if pad > 0 then Tensor.padConstant {widths = [(0, 0), (pad, pad)], value = zero32} x
        else x
      val unfolded = Tensor.unfold {axis = 1, size = kSize, step = stride} padded
      val tOut = Tensor.dim (unfolded, 1)
      val col2d =
        Tensor.reshape (
          Tensor.contiguous (Tensor.permute (unfolded, [0, 2, 1])),
          [inCh * kSize, tOut]
        )
      val w2d = Tensor.reshape (Tensor.contiguous w, [outCh, inCh * kSize])
      val y = Blas.gemm {
        transA = Blas.NoTrans,
        transB = Blas.NoTrans,
        alpha = one32,
        a = w2d,
        b = col2d,
        beta = zero32,
        c = NONE
      }
    in
      Tensor.add (y, Tensor.unsqueeze (b, 1))
    end

  fun applyCausalMask (scores : Real32.real Tensor.t, sq : int, sk : int, offset : int) : Real32.real Tensor.t =
    if sq <= 1 then scores
    else
      let
        val sc = Tensor.contiguous scores
        val raw = Tensor.toCompactBytes sc
        val out = Word8Array.array (sq * sk * 4, 0w0)
        val () = Word8Array.copyVec {src = raw, dst = out, di = 0}
        fun loopI i =
          if i >= sq then ()
          else
            let
              val maxValidJ = offset + i
              val rowBase = i * sk
              fun loopJ j =
                if j >= sk then ()
                else (BinaryFloat.setF32LE (out, (rowBase + j) * 4, ~1.0e9); loopJ (j + 1))
            in
              if maxValidJ + 1 < sk then loopJ (Int.max (0, maxValidJ + 1)) else ();
              loopI (i + 1)
            end
      in
        loopI 0;
        Tensor.fromBytes TensorDtype.f32 {
          shape = [sq, sk],
          order = Tensor.COrder,
          bytes = Word8Array.vector out
        }
      end

  fun splitHeads (x : Real32.real Tensor.t, seqLen : int, nHead : int, dHead : int) : Real32.real Tensor.t =
    Tensor.contiguous (Tensor.permute (Tensor.reshape (Tensor.contiguous x, [seqLen, nHead, dHead]), [1, 0, 2]))

  fun mergeHeads (x : Real32.real Tensor.t, seqLen : int, nHead : int, dHead : int) : Real32.real Tensor.t =
    Tensor.reshape (Tensor.contiguous (Tensor.permute (x, [1, 0, 2])), [seqLen, nHead * dHead])

  fun mhaForward (qHeads : Real32.real Tensor.t, kHeads : Real32.real Tensor.t, vHeads : Real32.real Tensor.t,
                  sq : int, sk : int, nHead : int, dHead : int,
                  isCausal : bool, causalOffset : int) : Real32.real Tensor.t =
    let
      val scale32 = r32 (1.0 / Math.sqrt (Real.fromInt dHead))
      val headOutputs =
        List.tabulate (nHead, fn h =>
          let
            val qh = Tensor.contiguous (Tensor.slice (qHeads, [Tensor.Idx h, Tensor.All, Tensor.All]))
            val kh = Tensor.contiguous (Tensor.slice (kHeads, [Tensor.Idx h, Tensor.All, Tensor.All]))
            val vh = Tensor.contiguous (Tensor.slice (vHeads, [Tensor.Idx h, Tensor.All, Tensor.All]))
            val scores = Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.Trans,
              alpha = scale32,
              a = qh,
              b = kh,
              beta = zero32,
              c = NONE
            }
            val masked = if isCausal then applyCausalMask (scores, sq, sk, causalOffset) else scores
            val probs = Tensor.softmax {axis = 1} masked
          in
            Blas.gemm {
              transA = Blas.NoTrans,
              transB = Blas.NoTrans,
              alpha = one32,
              a = probs,
              b = vh,
              beta = zero32,
              c = NONE
            }
          end)
      val stacked = Tensor.stack {axis = 0} headOutputs
    in
      mergeHeads (stacked, sq, nHead, dHead)
    end

  fun gatherRowsF32 (emb : Real32.real Tensor.t, indices : int list) : Real32.real Tensor.t =
    let
      val (nVocab, dModel) =
        case Tensor.shape emb of
          [v, d] => (v, d)
        | _ => failModel "gatherRowsF32 expects 2-D embedding matrix"
      val s = List.length indices
      val raw = Tensor.toCompactBytes emb
      val rowBytes = dModel * 4
      val out = Word8Array.array (s * rowBytes, 0w0)
      fun copyRow (idxPos, []) = ()
        | copyRow (idxPos, tokId :: rest) =
            let
              val () =
                if tokId < 0 orelse tokId >= nVocab then
                  failDecode ("token id out of vocab bounds: " ^ Int.toString tokId)
                else ()
              val sl = Word8VectorSlice.slice (raw, tokId * rowBytes, SOME rowBytes)
            in
              Word8ArraySlice.copyVec {
                src = sl,
                dst = out,
                di = idxPos * rowBytes
              };
              copyRow (idxPos + 1, rest)
            end
    in
      copyRow (0, indices);
      Tensor.fromBytes TensorDtype.f32 {
        shape = [s, dModel],
        order = Tensor.COrder,
        bytes = Word8Array.vector out
      }
    end

  (* ---- Whisper Encoder ---- *)

  fun runEncoderOnMel (m : model, mel : Real32.real Tensor.t) : Real32.real Tensor.t =
    let
      val cfg = #config m
      val w = #weights m
      val nMels = #nMels cfg
      val nAudioCtx = #nAudioCtx cfg
      val dModel = #nAudioState cfg
      val nHead = #nAudioHead cfg
      val dHead = dModel div nHead
      val targetMelFrames = 2 * nAudioCtx
      val melFrames = Tensor.dim (mel, 1)
      val melFit =
        if melFrames = targetMelFrames then mel
        else if melFrames > targetMelFrames then
          Tensor.contiguous (Tensor.slice (mel, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME targetMelFrames, step = NONE}]))
        else
          Tensor.padConstant {widths = [(0, 0), (0, targetMelFrames - melFrames)], value = zero32} mel

      val c1 = geluF32 (conv1dF32 (melFit, #conv1Weight w, #conv1Bias w, 1, 1))
      val c2 = geluF32 (conv1dF32 (c1, #conv2Weight w, #conv2Bias w, 2, 1))
      val x0 = Tensor.add (Tensor.contiguous (Tensor.transpose2d c2), #encPosEmb w)

      fun runLayers (i, x) =
        if i >= Vector.length (#encLayers w) then x
        else
          let
            val layer = Vector.sub (#encLayers w, i)
            val attnW = #attn layer
            val h1 = layerNormF32 (x, #ln attnW)
            val q = splitHeads (linearF32 (h1, #q attnW), nAudioCtx, nHead, dHead)
            val k = splitHeads (linearF32 (h1, #k attnW), nAudioCtx, nHead, dHead)
            val v = splitHeads (linearF32 (h1, #v attnW), nAudioCtx, nHead, dHead)
            val ctx = mhaForward (q, k, v, nAudioCtx, nAudioCtx, nHead, dHead, false, 0)
            val x1 = Tensor.add (x, linearF32 (ctx, #out attnW))
            val mlpW = #mlp layer
            val h2 = layerNormF32 (x1, #ln mlpW)
            val m1 = geluF32 (linearF32 (h2, #fc1 mlpW))
            val m2 = linearF32 (m1, #fc2 mlpW)
          in
            runLayers (i + 1, Tensor.add (x1, m2))
          end

      val xEnc = runLayers (0, x0)
      val _ = nMels
    in
      layerNormF32 (xEnc, #encLnPost w)
    end

  fun encodeAudioWithLimits (lim : SpeechError.limits) (m : model) (audio : Audio.t) : Real32.real Tensor.t =
    let
      val mel = SpeechFeature.whisperLogMelWithLimits lim {nMels = #nMels (#config m)} audio
    in
      runEncoderOnMel (m, mel)
    end

  fun encodeAudio (m : model) (audio : Audio.t) : Real32.real Tensor.t =
    encodeAudioWithLimits SpeechError.defaults m audio

  (* ---- Whisper KV-Cached Decoder ---- *)

  type cross_kv = {
    kHeads : Real32.real Tensor.t,
    vHeads : Real32.real Tensor.t
  }

  type self_kv_layer = {
    kHeads : Real32.real Tensor.t option,
    vHeads : Real32.real Tensor.t option
  }

  type kv_cache = {
    seqLen : int,
    selfLayers : self_kv_layer vector
  }

  fun emptyKvCache (m : model) : kv_cache = {
    seqLen = 0,
    selfLayers = Vector.tabulate (#nTextLayer (#config m), fn _ => {kHeads = NONE, vHeads = NONE})
  }

  fun precomputeCrossKv (m : model, encOut : Real32.real Tensor.t) : cross_kv vector =
    let
      val cfg = #config m
      val w = #weights m
      val nAudioCtx = #nAudioCtx cfg
      val nHead = #nTextHead cfg
      val dHead = #nTextState cfg div nHead
    in
      Vector.map (fn (layer : decoder_layer) =>
        let
          val ca = #crossAttn layer
        in
          {
            kHeads = splitHeads (linearF32 (encOut, #k ca), nAudioCtx, nHead, dHead),
            vHeads = splitHeads (linearF32 (encOut, #v ca), nAudioCtx, nHead, dHead)
          }
        end) (#decLayers w)
    end

  fun decoderStep (m : model, crossKv : cross_kv vector, kv : kv_cache, tokens : int list)
      : RealVector.vector * kv_cache =
    let
      val cfg = #config m
      val w = #weights m
      val s = List.length tokens
      val () = if s <= 0 then failDecode "decoderStep requires at least 1 token" else ()
      val offset = #seqLen kv
      val totalLen = offset + s
      val () =
        if totalLen > #nTextCtx cfg then
          failDecode ("decoder sequence length " ^ Int.toString totalLen
                      ^ " exceeds nTextCtx " ^ Int.toString (#nTextCtx cfg))
        else ()

      val dModel = #nTextState cfg
      val nHead = #nTextHead cfg
      val dHead = dModel div nHead
      val nAudioCtx = #nAudioCtx cfg

      val tokEmb = gatherRowsF32 (#decTokEmb w, tokens)
      val posEmb =
        Tensor.contiguous (Tensor.slice (#decPosEmb w, [
          Tensor.Range {start = SOME offset, stop = SOME totalLen, step = NONE},
          Tensor.All
        ]))
      val x0 = Tensor.add (tokEmb, posEmb)

      val nLayers = Vector.length (#decLayers w)
      val updatedSelf = Array.array (nLayers, {kHeads = NONE, vHeads = NONE})

      fun runLayer (i, x) =
        if i >= nLayers then x
        else
          let
            val layer = Vector.sub (#decLayers w, i)
            val sa = #selfAttn layer
            val h1 = layerNormF32 (x, #ln sa)
            val qSelf = splitHeads (linearF32 (h1, #q sa), s, nHead, dHead)
            val kNew = splitHeads (linearF32 (h1, #k sa), s, nHead, dHead)
            val vNew = splitHeads (linearF32 (h1, #v sa), s, nHead, dHead)

            val prevLayer = Vector.sub (#selfLayers kv, i)
            val (kTot, vTot) =
              case (#kHeads prevLayer, #vHeads prevLayer) of
                (SOME kp, SOME vp) =>
                  (Tensor.concat {axis = 1} [kp, kNew], Tensor.concat {axis = 1} [vp, vNew])
              | _ => (kNew, vNew)
            val () = Array.update (updatedSelf, i, {kHeads = SOME kTot, vHeads = SOME vTot})

            val selfCtx = mhaForward (qSelf, kTot, vTot, s, totalLen, nHead, dHead, true, offset)
            val x1 = Tensor.add (x, linearF32 (selfCtx, #out sa))

            val ca = #crossAttn layer
            val ckv = Vector.sub (crossKv, i)
            val h2 = layerNormF32 (x1, #ln ca)
            val qCross = splitHeads (linearF32 (h2, #q ca), s, nHead, dHead)
            val crossCtx = mhaForward (qCross, #kHeads ckv, #vHeads ckv, s, nAudioCtx, nHead, dHead, false, 0)
            val x2 = Tensor.add (x1, linearF32 (crossCtx, #out ca))

            val mlp = #mlp layer
            val h3 = layerNormF32 (x2, #ln mlp)
            val m1 = geluF32 (linearF32 (h3, #fc1 mlp))
            val m2 = linearF32 (m1, #fc2 mlp)
          in
            runLayer (i + 1, Tensor.add (x2, m2))
          end

      val xOut = runLayer (0, x0)
      val xLast =
        if s = 1 then xOut
        else Tensor.contiguous (Tensor.slice (xOut, [
          Tensor.Range {start = SOME (s - 1), stop = SOME s, step = NONE},
          Tensor.All
        ]))
      val xNorm = layerNormF32 (xLast, #decLn w)
      val logits2d = Blas.gemm {
        transA = Blas.NoTrans,
        transB = Blas.Trans,
        alpha = one32,
        a = xNorm,
        b = #projOut w,
        beta = zero32,
        c = NONE
      }
      val logitsBytes = Tensor.toCompactBytes logits2d
      val nVocab = #nVocab cfg
      val logitsVec = RealVector.tabulate (nVocab, fn i => BinaryFloat.getF32LE (logitsBytes, i * 4))
      val kv' : kv_cache = {
        seqLen = totalLen,
        selfLayers = Array.vector updatedSelf
      }
    in
      (logitsVec, kv')
    end

  (* ---- Language Detection & Greedy/Beam Decoding ---- *)

  fun logSoftmaxVec (logits : RealVector.vector, temperature : real) : RealVector.vector =
    let
      val n = RealVector.length logits
      val invT = if temperature > 1.0e~6 then 1.0 / temperature else 1.0
      fun findMax (i, mx) =
        if i >= n then mx
        else findMax (i + 1, Real.max (mx, RealVector.sub (logits, i) * invT))
      val mx = findMax (1, RealVector.sub (logits, 0) * invT)
      fun sumExp (i, acc) =
        if i >= n then acc
        else sumExp (i + 1, acc + Math.exp (RealVector.sub (logits, i) * invT - mx))
      val lse = mx + Math.ln (sumExp (0, 0.0))
    in
      RealVector.tabulate (n, fn i => RealVector.sub (logits, i) * invT - lse)
    end

  fun argmaxWithProb (logits : RealVector.vector, temperature : real) : int * real * real =
    let
      val n = RealVector.length logits
      val invT = if temperature > 1.0e~6 then 1.0 / temperature else 1.0
      fun scanMax (i, bestId, bestVal) =
        if i >= n then (bestId, bestVal)
        else
          let val v = RealVector.sub (logits, i) * invT
          in if v > bestVal then scanMax (i + 1, i, v) else scanMax (i + 1, bestId, bestVal) end
      val (bestId, bestScaled) = scanMax (1, 0, RealVector.sub (logits, 0) * invT)
      fun sumExp (i, acc) =
        if i >= n then acc
        else sumExp (i + 1, acc + Math.exp (RealVector.sub (logits, i) * invT - bestScaled))
      val lse = bestScaled + Math.ln (sumExp (0, 0.0))
      val logProb = bestScaled - lse
    in
      (bestId, logProb, Math.exp logProb)
    end

  fun topKIndices (vec : RealVector.vector, k : int) : (int * real) list =
    let
      val n = RealVector.length vec
      val pairs = List.tabulate (n, fn i => (i, RealVector.sub (vec, i)))
      val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) pairs
    in
      if List.length sorted <= k then sorted else List.take (sorted, k)
    end

  fun detectLanguageFromCrossKv (m : model, crossKv : cross_kv vector)
      : {language : string, probability : real, topK : (string * real) list, langId : int option} =
    let
      val sp = #specials m
      val sotId =
        case #sot sp of
          SOME id => id
        | NONE => failDecode "model vocabulary missing <|startoftranscript|> token"
      val (logits, _) = decoderStep (m, crossKv, emptyKvCache m, [sotId])
      val langIds = #langIds sp
    in
      if null langIds then
        {language = "en", probability = 1.0, topK = [("en", 1.0)], langId = NONE}
      else
        let
          val rawScores = List.map (fn (code, id) => (code, id, RealVector.sub (logits, id))) langIds
          val mx = List.foldl (fn ((_, _, s), acc) => Real.max (acc, s)) ~1.0e30 rawScores
          val exps = List.map (fn (code, id, s) => (code, id, Math.exp (s - mx))) rawScores
          val denom = List.foldl (fn ((_, _, e), acc) => acc + e) 0.0 exps
          val probs = List.map (fn (code, id, e) => (code, id, if denom > 0.0 then e / denom else 0.0)) exps
          val sorted = ListSort.sort (fn ((_, _, p1), (_, _, p2)) => Real.compare (p2, p1)) probs
          val (bestCode, bestId, bestProb) = hd sorted
          val topK = List.map (fn (c, _, p) => (c, p)) (if List.length sorted > 5 then List.take (sorted, 5) else sorted)
        in
          {language = bestCode, probability = bestProb, topK = topK, langId = SOME bestId}
        end
    end

  fun detectLanguageWithLimits (lim : SpeechError.limits) (m : model) (audio : Audio.t)
      : {language : string, probability : real, topK : (string * real) list} =
    let
      val encOut = encodeAudioWithLimits lim m audio
      val crossKv = precomputeCrossKv (m, encOut)
      val {language, probability, topK, ...} = detectLanguageFromCrossKv (m, crossKv)
    in
      {language = language, probability = probability, topK = topK}
    end

  fun detectLanguage (m : model) (audio : Audio.t) =
    detectLanguageWithLimits SpeechError.defaults m audio

  fun decodeTextIds (m : model, ids : int list) : string =
    if null ids then ""
    else
      case #tokenizer m of
        SOME tok => Tokenizer.decode (tok, {skipSpecialTokens = true}) ids
      | NONE =>
          let
            val spSet = #specialSet (#specials m)
            val pieces =
              List.mapPartial (fn id =>
                if IntTable.member (spSet, id) then NONE
                else if id >= 0 andalso id < Vector.length (#vocab m) then
                  SOME (Vector.sub (#vocab m, id))
                else NONE) ids
          in
            BpeTokenizer.byteLevelDecode (String.concat pieces)
          end

  fun buildSegmentsFromTokens (m : model, ids : int list, probs : real list, durationSec : real)
      : SpeechTranscript.segment list =
    let
      val sp = #specials m
      val tsTable = #timestampVals sp
      val spSet = #specialSet sp
      val paired = ListPair.zip (ids, probs)

      fun meanConf [] = NONE
        | meanConf ps =
            let val s = List.foldl op + 0.0 ps
            in SOME (Real.max (0.0, Real.min (1.0, s / Real.fromInt (List.length ps)))) end

      val hasTs = List.exists (fn (id, _) => IntTable.member (tsTable, id)) paired
    in
      if not hasTs then
        let
          val textIds = List.mapPartial (fn (id, _) =>
            if IntTable.member (spSet, id) then NONE else SOME id) paired
          val text = decodeTextIds (m, textIds)
          val textProbs = List.mapPartial (fn (id, p) =>
            if IntTable.member (spSet, id) then NONE else SOME p) paired
        in
          if text = "" then []
          else [{
            id = 0,
            startSec = 0.0,
            endSec = Real.max (0.0, durationSec),
            text = text,
            speaker = NONE,
            confidence = meanConf textProbs,
            words = []
          }]
        end
      else
        let
          fun walk ([], curStartOpt, curIdsRev, curProbsRev, segId, acc) =
                if null curIdsRev then List.rev acc
                else
                  let
                    val txt = decodeTextIds (m, List.rev curIdsRev)
                    val t0 = Option.getOpt (curStartOpt, 0.0)
                    val t1 = Real.max (t0, durationSec)
                  in
                    if txt = "" then List.rev acc
                    else
                      List.rev ({
                        id = segId,
                        startSec = t0,
                        endSec = t1,
                        text = txt,
                        speaker = NONE,
                        confidence = meanConf curProbsRev,
                        words = []
                      } :: acc)
                  end
            | walk ((id, p) :: rest, curStartOpt, curIdsRev, curProbsRev, segId, acc) =
                case IntTable.find (tsTable, id) of
                  SOME ts =>
                    if null curIdsRev then
                      walk (rest, SOME ts, [], [], segId, acc)
                    else
                      let
                        val txt = decodeTextIds (m, List.rev curIdsRev)
                        val t0 = Option.getOpt (curStartOpt, 0.0)
                        val t1 = Real.max (t0, ts)
                      in
                        if txt = "" then
                          walk (rest, SOME ts, [], [], segId, acc)
                        else
                          let
                            val seg : SpeechTranscript.segment = {
                              id = segId,
                              startSec = t0,
                              endSec = t1,
                              text = txt,
                              speaker = NONE,
                              confidence = meanConf curProbsRev,
                              words = []
                            }
                          in
                            walk (rest, NONE, [], [], segId + 1, seg :: acc)
                          end
                      end
                | NONE =>
                    if IntTable.member (spSet, id) then
                      walk (rest, curStartOpt, curIdsRev, curProbsRev, segId, acc)
                    else
                      walk (rest, curStartOpt, id :: curIdsRev, p :: curProbsRev, segId, acc)
        in
          walk (paired, NONE, [], [], 0, [])
        end
    end

  type beam_state = {
    score : real,
    tokensRev : int list,
    probsRev : real list,
    kv : kv_cache,
    nextLogits : RealVector.vector,
    finished : bool
  }

  fun validateDecodeOptions (lim : SpeechError.limits, opts : decode_options) : unit =
    (SpeechError.validateLimits lim;
     if #beamWidth opts <= 0 then failDecode "beamWidth must be >= 1"
     else SpeechError.checkCap ("beamWidth", #maxBeamWidth lim, #beamWidth opts);
     if #maxDecodeTokens opts <= 0 then failDecode "maxDecodeTokens must be >= 1"
     else SpeechError.checkCap ("decodeTokens", #maxDecodeTokens lim, #maxDecodeTokens opts);
     if not (Real.isFinite (#temperature opts)) orelse #temperature opts < 0.0 then
       failDecode "temperature must be finite and >= 0.0"
     else ())

  fun transcribePure (lim : SpeechError.limits, m : model, opts : decode_options, audio : Audio.t)
      : SpeechTranscript.t =
    let
      val () = validateDecodeOptions (lim, opts)
      val encOut = encodeAudioWithLimits lim m audio
      val crossKv = precomputeCrossKv (m, encOut)
      val sp = #specials m
      val cfg = #config m
      val eotId = Option.getOpt (#eot sp, 0)

      val (resolvedLangOpt, langTokOpt) =
        case #language opts of
          SOME lang =>
            let val key = "<|" ^ lang ^ "|>"
            in
              case StringTable.find (#tokToId m, key) of
                SOME tid => (SOME lang, SOME tid)
              | NONE =>
                  if null (#langIds sp) then (SOME lang, NONE)
                  else failDecode ("unknown Whisper language token: " ^ key)
            end
        | NONE =>
            if null (#langIds sp) then (NONE, NONE)
            else
              let val det = detectLanguageFromCrossKv (m, crossKv)
              in (SOME (#language det), #langId det) end

      val taskTokOpt =
        case #task opts of
          Transcribe => #transcribe sp
        | Translate => #translate sp

      val promptRev = ref ([] : int list)
      val () = case #sot sp of SOME id => promptRev := id :: !promptRev | NONE => ()
      val () = case langTokOpt of SOME id => promptRev := id :: !promptRev | NONE => ()
      val () = case taskTokOpt of SOME id => promptRev := id :: !promptRev | NONE => ()
      val () =
        if not (#timestamps opts) then
          case #noTimestamps sp of SOME id => promptRev := id :: !promptRev | NONE => ()
        else ()
      val prompt = List.rev (!promptRev)
      val promptLen = List.length prompt
      val maxSteps = Int.min (#maxDecodeTokens opts, Int.max (0, #nTextCtx cfg - promptLen))
      val durSec = Audio.durationSeconds audio

      val (initLogits, initKv) =
        if promptLen > 0 then decoderStep (m, crossKv, emptyKvCache m, prompt)
        else
          let val startId = Option.getOpt (#sot sp, 0)
          in decoderStep (m, crossKv, emptyKvCache m, [startId]) end

      val beamW = #beamWidth opts
      val temp = #temperature opts
      val tsTable = #timestampVals sp

      fun maskTimestamps (logits : RealVector.vector) : RealVector.vector =
        if #timestamps opts then logits
        else
          RealVector.tabulate (RealVector.length logits, fn i =>
            if IntTable.member (tsTable, i) then ~1.0e9
            else RealVector.sub (logits, i))

      fun runGreedy (step, kv, logits, tokRev, probRev) =
        if step >= maxSteps then (List.rev tokRev, List.rev probRev)
        else
          let
            val maskedLogits = maskTimestamps logits
            val (nextId, _, prob) = argmaxWithProb (maskedLogits, temp)
          in
            if nextId = eotId then (List.rev tokRev, List.rev probRev)
            else if step + 1 >= maxSteps then
              (List.rev (nextId :: tokRev), List.rev (prob :: probRev))
            else
              let val (logits', kv') = decoderStep (m, crossKv, kv, [nextId])
              in runGreedy (step + 1, kv', logits', nextId :: tokRev, prob :: probRev) end
          end

      fun runBeam (step : int, beams : beam_state list) : int list * real list =
        if step >= maxSteps orelse List.all (fn b => #finished b) beams then
          let
            val finishedBeams = List.filter (fn b => #finished b) beams
            val pool = if null finishedBeams then beams else finishedBeams
            val best =
              List.foldl (fn (b, acc) => if #score b > #score acc then b else acc) (hd pool) (tl pool)
          in
            (List.rev (#tokensRev best), List.rev (#probsRev best))
          end
        else
          let
            val candidates =
              List.concat (List.map (fn (b : beam_state) =>
                if #finished b then [b]
                else
                  let
                    val logProbs = logSoftmaxVec (maskTimestamps (#nextLogits b), temp)
                    val topCands = topKIndices (logProbs, beamW)
                  in
                    List.map (fn (tid, lp) =>
                      {
                        score = #score b + lp,
                        tokensRev = if tid = eotId then #tokensRev b else tid :: #tokensRev b,
                        probsRev = if tid = eotId then #probsRev b else Math.exp lp :: #probsRev b,
                        kv = #kv b,
                        nextLogits = #nextLogits b,
                        finished = (tid = eotId)
                      }) topCands
                  end) beams)
            val sorted = ListSort.sort (fn (a, b) => Real.compare (#score b, #score a)) candidates
            val kept = if List.length sorted <= beamW then sorted else List.take (sorted, beamW)
            val stepped =
              if step + 1 >= maxSteps then kept
              else
                List.map (fn (b : beam_state) =>
                  if #finished b then b
                  else
                    let
                      val lastTok = hd (#tokensRev b)
                      val (logits', kv') = decoderStep (m, crossKv, #kv b, [lastTok])
                    in
                      {
                        score = #score b,
                        tokensRev = #tokensRev b,
                        probsRev = #probsRev b,
                        kv = kv',
                        nextLogits = logits',
                        finished = false
                      }
                    end) kept
          in
            runBeam (step + 1, stepped)
          end

      val (genIds, genProbs) =
        if beamW = 1 then runGreedy (0, initKv, initLogits, [], [])
        else
          runBeam (0, [{
            score = 0.0,
            tokensRev = [],
            probsRev = [],
            kv = initKv,
            nextLogits = initLogits,
            finished = false
          }])

      val segs = buildSegmentsFromTokens (m, genIds, genProbs, durSec)
    in
      SpeechTranscript.fromSegmentsWithDuration {
        language = resolvedLangOpt,
        durationSec = durSec,
        segments = segs
      }
    end

  fun transcribeWithLimits (lim : SpeechError.limits) (m : model) (opts : decode_options) (audio : Audio.t)
      : SpeechTranscript.t =
    let
      val () = validateDecodeOptions (lim, opts)
    in
      case tryBackends (m, opts, audio) of
        SOME tr => tr
      | NONE => transcribePure (lim, m, opts, audio)
    end

  fun transcribe (m : model) (opts : decode_options) (audio : Audio.t) : SpeechTranscript.t =
    transcribeWithLimits SpeechError.defaults m opts audio
end
