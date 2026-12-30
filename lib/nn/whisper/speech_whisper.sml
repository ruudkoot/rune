(* Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 (with K-quants) &
   legacy GGML binary reader via `Gguf`/`GgufQuant`, HuggingFace `.safetensors`
   loader, `LlmKvCache` greedy/beam decoding, `NnOps` forward kernels,
   `TokenizerStream` decoding, language detection, and canonical `asr_backend`.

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
    blankToken : int option,
    langIds : (string * int) list,
    specialSet : unit IntTable.table,
    timestampVals : real IntTable.table,
    isTimestamp : bool vector,
    tsValues : real vector,
    isSuppressedSpecial : bool vector,
    hasTimestamps : bool,
    tsIds : (int * real) list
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

  val maxInt31 : int =
    case Int.maxInt of
      SOME m => Int.min (m, 1073741823)
    | NONE => 1073741823

  fun clampInt31 (v : IntInf.int) : int =
    if IntInf.<= (v, IntInf.fromInt 0) then 0
    else if IntInf.> (v, IntInf.fromInt maxInt31) then maxInt31
    else IntInf.toInt v

  fun safeIntInfBound (label : string, cap : IntInf.int, v : IntInf.int) : int =
    if IntInf.< (v, IntInf.fromInt 0) then
      failModel (label ^ " must be non-negative")
    else if IntInf.> (v, cap) then
      failLimit (label ^ " exceeds limit (" ^ IntInf.toString v ^ " > " ^ IntInf.toString cap ^ ")")
    else if IntInf.> (v, IntInf.fromInt maxInt31) then
      failLimit (label ^ " exceeds 31-bit address limit (" ^ IntInf.toString v ^ ")")
    else
      IntInf.toInt v

  fun mapNnExn (f : unit -> 'a) : 'a =
    f ()
    handle NnError.Error {code = NnError.LimitExceeded, message, ...} => failLimit message
         | NnError.Error {code = NnError.UnsupportedOp, message, ...} => failQuant message
         | NnError.Error {message, ...} => failModel message

  fun toNnLimits (lim : SpeechLimits.t) : NnLimits.t =
    let
      val mbInt = clampInt31 (#maxModelBytes lim)
      val ent16 = clampInt31 (IntInf.* (IntInf.fromInt (#maxTensors lim), IntInf.fromInt 16))
      val maxEnt = Int.max (#maxTensors lim, Int.min (mbInt, Int.max (4096, ent16)))
      val maxArr = mbInt
    in
      {
        maxProtoDepth = 32,
        maxMetadataDepth = 16,
        maxNodes = #maxTensors lim,
        maxTensorBytes = #maxModelBytes lim,
        maxHeaderBytes = mbInt,
        maxStringBytes = mbInt,
        maxElements = #maxModelBytes lim,
        maxEntries = maxEnt,
        maxRank = 8,
        maxArrayLen = maxArr,
        maxTokens = Int.max (#maxDecodeTokens lim, 65536),
        maxMerges = 65536,
        maxKvSeqLen = 4096
      }
    end

  (* ---- Backend Registry (B37) ---- *)

  val pureBackend : asr_backend = {
    name = "pure-sml",
    transcribe = fn _ => fn _ => fn _ => NONE
  }

  val activeBackend : asr_backend ref = ref pureBackend

  fun currentBackend () : asr_backend = !activeBackend

  fun registerBackend (b : asr_backend) : unit =
    activeBackend := b

  fun withBackend (b : asr_backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
      res
    end

  fun tryBackends (m : model, opts : decode_options, audio : Audio.t) : SpeechTranscript.t option =
    #transcribe (!activeBackend) m opts audio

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

  val whisperLangSet : unit StringTable.table =
    let
      val tbl = StringTable.new 256
      val () = List.app (fn code => StringTable.insert (tbl, code, ())) whisperLangCodes
    in
      tbl
    end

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
      fun scan (i : int, dots : int, beforeDot : int, afterDot : int) : bool =
        if i >= n then
          dots = 1 andalso beforeDot >= 1 andalso afterDot >= 1
        else
          let val c = String.sub (inner, i)
          in
            if c = #"." then
              if dots = 0 then scan (i + 1, 1, beforeDot, afterDot)
              else false
            else if Char.isDigit c then
              if dots = 0 then scan (i + 1, dots, beforeDot + 1, afterDot)
              else scan (i + 1, dots, beforeDot, afterDot + 1)
            else false
          end
    in
      if n >= 3 andalso scan (0, 0, 0, 0) then
        case Real.fromString inner of
          SOME t =>
            if Real.isFinite t andalso t >= 0.0 andalso t <= 30.0001 then SOME t
            else NONE
        | NONE => NONE
      else NONE
    end

  fun isLangCode (s : string) : bool =
    StringTable.member (whisperLangSet, s)

  fun indexSpecialTokens (vocab : string vector) : int StringTable.table * special_ids =
    let
      val n = Vector.length vocab
      val tokCap = clampInt31 (IntInf.max (IntInf.fromInt 16, IntInf.* (IntInf.fromInt n, IntInf.fromInt 2)))
      val tokToId = StringTable.new tokCap
      val specialSet = IntTable.new 64
      val timestampVals = IntTable.new 64
      val isTsArr = Array.array (n, false)
      val tsValArr = Array.array (n, ~1.0)
      val isSuppArr = Array.array (n, false)
      val eotRef = ref (NONE : int option)
      val sotRef = ref (NONE : int option)
      val transRef = ref (NONE : int option)
      val translRef = ref (NONE : int option)
      val noSpRef = ref (NONE : int option)
      val noTsRef = ref (NONE : int option)
      val tsBegRef = ref (NONE : int option)
      val blankRef = ref (NONE : int option)
      val langAcc = ref ([] : (string * int) list)
      val tsIdsAcc = ref ([] : (int * real) list)

      fun setFirst (r : int option ref, i : int) : unit =
        case !r of
          NONE => r := SOME i
        | SOME _ => ()

      fun scan i =
        if i >= n then ()
        else
          let
            val tok = Vector.sub (vocab, i)
            val isFirstTok = not (StringTable.member (tokToId, tok))
            val () =
              if isFirstTok then
                StringTable.insert (tokToId, tok, i)
              else ()
            val () =
              if tok = " " orelse tok = "\196\160" then
                setFirst (blankRef, i)
              else ()
            val () =
              case parseWhisperSpecialContent tok of
                NONE => ()
              | SOME inner =>
                  (IntTable.insert (specialSet, i, ());
                   case inner of
                     "endoftext" =>
                       (case !eotRef of
                          NONE => eotRef := SOME i
                        | SOME _ => Array.update (isSuppArr, i, true))
                   | "startoftranscript" =>
                       (setFirst (sotRef, i); Array.update (isSuppArr, i, true))
                   | "transcribe" =>
                       (setFirst (transRef, i); Array.update (isSuppArr, i, true))
                   | "translate" =>
                       (setFirst (translRef, i); Array.update (isSuppArr, i, true))
                   | "nospeech" =>
                       (setFirst (noSpRef, i); Array.update (isSuppArr, i, true))
                   | "notimestamps" =>
                       (setFirst (noTsRef, i); Array.update (isSuppArr, i, true))
                   | _ =>
                       (case parseTimestampTag inner of
                          SOME ts =>
                            (IntTable.insert (timestampVals, i, ts);
                             Array.update (isTsArr, i, true);
                             Array.update (tsValArr, i, ts);
                             tsIdsAcc := (i, ts) :: !tsIdsAcc;
                             if not (Option.isSome (!tsBegRef)) andalso Real.abs ts < 1.0e~6 then
                               tsBegRef := SOME i
                             else ())
                        | NONE =>
                            (Array.update (isSuppArr, i, true);
                             if isFirstTok andalso isLangCode inner then
                               langAcc := (inner, i) :: !langAcc
                             else ())))
          in
            scan (i + 1)
          end
      val () = scan 0
      val tsIdsList = List.rev (!tsIdsAcc)
      val tsBegFinal =
        case !tsBegRef of
          SOME id => SOME id
        | NONE =>
            (case tsIdsList of
               (id, _) :: _ => SOME id
             | [] => NONE)
    in
      (tokToId, {
        eot = !eotRef,
        sot = !sotRef,
        transcribe = !transRef,
        translate = !translRef,
        noSpeech = !noSpRef,
        noTimestamps = !noTsRef,
        timestampBegin = tsBegFinal,
        blankToken = !blankRef,
        langIds = List.rev (!langAcc),
        specialSet = specialSet,
        timestampVals = timestampVals,
        isTimestamp = Array.vector isTsArr,
        tsValues = Array.vector tsValArr,
        isSuppressedSpecial = Array.vector isSuppArr,
        hasTimestamps = not (null tsIdsList),
        tsIds = tsIdsList
      })
    end

  (* ---- Positional Encoding & Weight Resolution ---- *)

  (* Whisper encoder sinusoidal positional embedding: [sin(p * w_i), cos(p * w_i)]
     with w_i = exp(-ln(10000) * i / (half - 1)). *)
  fun buildWhisperSinusoids (length : int, channels : int) : Real32.real Tensor.t =
    let
      val half = channels div 2
      val totalBytesInf = IntInf.* (IntInf.fromInt length, IntInf.* (IntInf.fromInt channels, IntInf.fromInt 4))
      val totalBytes =
        if IntInf.< (totalBytesInf, IntInf.fromInt 0) orelse IntInf.> (totalBytesInf, IntInf.fromInt maxInt31) then
          failModel "encoder positional embedding size exceeds addressable range"
        else IntInf.toInt totalBytesInf
      val out = Word8Array.array (totalBytes, 0w0)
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

  fun getOrZeroBias1d (tbl : Real32.real Tensor.t StringTable.table, names : string list, d : int) : Real32.real Tensor.t =
    case findTensorOpt (tbl, names) of
      NONE => Tensor.zeros TensorDtype.f32 [d]
    | SOME t =>
        let val shp = Tensor.shape t
        in
          if shp = [d] then Tensor.contiguous t
          else if shp = [d, 1] orelse shp = [1, d] then Tensor.reshape (Tensor.contiguous t, [d])
          else ensureShape (hd names, [d], t)
        end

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
        | NONE => buildWhisperSinusoids (nAudioCtx, dEnc)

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
        conv1Bias = getOrZeroBias1d (tbl, ["model.encoder.conv1.bias", "encoder.conv1.bias"], dEnc),
        conv2Weight = getOrZero (tbl, ["model.encoder.conv2.weight", "encoder.conv2.weight"], [dEnc, dEnc, 3]),
        conv2Bias = getOrZeroBias1d (tbl, ["model.encoder.conv2.bias", "encoder.conv2.bias"], dEnc),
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

  fun validateConfigBasic (cfg : config) : unit =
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

  fun validateConfig (cfg : config) : unit =
    let
      val () = validateConfigBasic cfg
      val maxIdxInf = IntInf.fromInt maxInt31
      fun checkIdx (lbl, v) =
        if IntInf.> (v, maxIdxInf) then
          failModel ("Whisper config " ^ lbl ^ " exceeds 31-bit address limit")
        else ()
      val iMels = IntInf.fromInt (#nMels cfg)
      val iACtx = IntInf.fromInt (#nAudioCtx cfg)
      val iASt = IntInf.fromInt (#nAudioState cfg)
      val iTCtx = IntInf.fromInt (#nTextCtx cfg)
      val iTSt = IntInf.fromInt (#nTextState cfg)
      val iVoc = IntInf.fromInt (#nVocab cfg)
      val i2 = IntInf.fromInt 2
      val i3 = IntInf.fromInt 3
      val i4 = IntInf.fromInt 4
    in
      checkIdx ("2 * nAudioCtx", IntInf.* (i2, iACtx));
      checkIdx ("4 * nAudioState", IntInf.* (i4, iASt));
      checkIdx ("4 * nTextState", IntInf.* (i4, iTSt));
      checkIdx ("nAudioCtx * nAudioState * 4", IntInf.* (iACtx, IntInf.* (iASt, i4)));
      checkIdx ("nAudioState * nMels * 3 * 4", IntInf.* (iASt, IntInf.* (iMels, IntInf.* (i3, i4))));
      checkIdx ("4 * nAudioState^2 * 4", IntInf.* (i4, IntInf.* (iASt, IntInf.* (iASt, i4))));
      checkIdx ("4 * nTextState^2 * 4", IntInf.* (i4, IntInf.* (iTSt, IntInf.* (iTSt, i4))));
      checkIdx ("nVocab * nTextState * 4", IntInf.* (iVoc, IntInf.* (iTSt, i4)));
      checkIdx ("nTextCtx * nTextState * 4", IntInf.* (iTCtx, IntInf.* (iTSt, i4)));
      checkIdx ("nTextState * nAudioState * 4", IntInf.* (iTSt, IntInf.* (iASt, i4)))
    end

  fun checkConfigMemCap (lim : SpeechLimits.t, cfg : config) : unit =
    let
      val () = validateConfigBasic cfg
      val cap = #maxModelBytes lim
      val () = SpeechLimits.checkCap ("encoderLayers", #maxTensors lim, #nAudioLayer cfg)
      val () = SpeechLimits.checkCap ("decoderLayers", #maxTensors lim, #nTextLayer cfg)
      val dEnc = IntInf.fromInt (#nAudioState cfg)
      val dDec = IntInf.fromInt (#nTextState cfg)
      val nMels = IntInf.fromInt (#nMels cfg)
      val nAudioCtx = IntInf.fromInt (#nAudioCtx cfg)
      val nTextCtx = IntInf.fromInt (#nTextCtx cfg)
      val nVocab = IntInf.fromInt (#nVocab cfg)
      val nEncL = IntInf.fromInt (#nAudioLayer cfg)
      val nDecL = IntInf.fromInt (#nTextLayer cfg)
      val i2 = IntInf.fromInt 2
      val i3 = IntInf.fromInt 3
      val i4 = IntInf.fromInt 4
      val i6 = IntInf.fromInt 6
      val i12 = IntInf.fromInt 12
      val i14 = IntInf.fromInt 14

      val conv1Elems = IntInf.+ (IntInf.* (dEnc, IntInf.* (nMels, i3)), dEnc)
      val conv2Elems = IntInf.+ (IntInf.* (dEnc, IntInf.* (dEnc, i3)), dEnc)
      val encPosElems = IntInf.* (nAudioCtx, dEnc)
      val encLayerElems = IntInf.+ (IntInf.* (i12, IntInf.* (dEnc, dEnc)), IntInf.* (i4, dEnc))
      val decTokElems = IntInf.* (nVocab, dDec)
      val decPosElems = IntInf.* (nTextCtx, dDec)
      val decLayerElems =
        IntInf.+ (
          IntInf.+ (IntInf.* (i14, IntInf.* (dDec, dDec)), IntInf.* (i2, IntInf.* (dDec, dEnc))),
          IntInf.* (i6, dDec))
      val lnExtraElems = IntInf.+ (IntInf.* (i2, dEnc), IntInf.* (i2, dDec))
      val totalElems =
        IntInf.+ (
          IntInf.+ (IntInf.+ (conv1Elems, conv2Elems), encPosElems),
          IntInf.+ (
            IntInf.+ (IntInf.* (nEncL, encLayerElems), lnExtraElems),
            IntInf.+ (IntInf.+ (decTokElems, decPosElems), IntInf.* (nDecL, decLayerElems))))
      val totalWeightBytes = IntInf.* (totalElems, i4)
      val kvCacheBytes = IntInf.* (IntInf.* (i2, nDecL), IntInf.* (IntInf.* (nTextCtx, dDec), i4))
    in
      if IntInf.> (totalWeightBytes, cap) then
        failLimit ("Whisper config resolved weights (" ^ IntInf.toString totalWeightBytes
                   ^ " bytes) exceed maxModelBytes (" ^ IntInf.toString cap ^ ")")
      else if IntInf.> (kvCacheBytes, cap) then
        failLimit ("Whisper config KV cache (" ^ IntInf.toString kvCacheBytes
                   ^ " bytes) exceed maxModelBytes (" ^ IntInf.toString cap ^ ")")
      else ()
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

  (* ---- Config Inference & Vocab Helpers ---- *)

  fun inferConfigFromShapes (hdrOpt : Gguf.header option,
                             tensorShapes : (string * int list) list,
                             vocabLen : int) : config =
    let
      fun findMetaInt (keys : string list, default : int) : int =
        case hdrOpt of
          NONE => default
        | SOME hdr =>
            let
              fun loop [] = default
                | loop (k :: ks) =
                    case Gguf.findMetadata hdr k of
                      NONE => loop ks
                    | SOME _ =>
                        (case Gguf.getIntInf hdr k of
                           SOME v =>
                             if IntInf.<= (v, IntInf.fromInt 0) then
                               failModel ("GGUF metadata " ^ k ^ " must be positive")
                             else if IntInf.> (v, IntInf.fromInt 1000000) then
                               failLimit ("GGUF metadata " ^ k ^ " exceeds limit")
                             else
                               IntInf.toInt v
                         | NONE => failModel ("GGUF metadata " ^ k ^ " must be an integer"))
            in
              loop keys
            end

      val shapeTbl = StringTable.new (Int.max (32, List.length tensorShapes * 2 + 16))
      val () = List.app (fn (tn, shp) =>
        if not (StringTable.member (shapeTbl, tn)) then
          StringTable.insert (shapeTbl, tn, shp)
        else ()) tensorShapes

      fun findTensorShape (names : string list) : int list option =
        case names of
          [] => NONE
        | n :: ns =>
            (case StringTable.find (shapeTbl, n) of
               SOME shp => SOME shp
             | NONE => findTensorShape ns)

      fun parseLeadingLayerIdx (s : string, start : int) : int option =
        let
          val len = String.size s
          fun scan (i, acc, digits) =
            if i >= len then NONE
            else
              let val c = String.sub (s, i)
              in
                if c = #"." then
                  if digits > 0 then SOME acc else NONE
                else if Char.isDigit c then
                  if digits >= 6 then NONE
                  else scan (i + 1, acc * 10 + (Char.ord c - Char.ord #"0"), digits + 1)
                else NONE
              end
        in
          scan (start, 0, 0)
        end

      fun countLayers (prefixes : string list) : int =
        let
          val seen = IntTable.new 32
          val () =
            List.app (fn (tn, _) =>
              List.app (fn p =>
                if String.isPrefix p tn then
                  case parseLeadingLayerIdx (tn, String.size p) of
                    SOME idx => IntTable.insert (seen, idx, ())
                  | NONE => ()
                else ()) prefixes) tensorShapes
          fun loop idx =
            if IntTable.member (seen, idx) then loop (idx + 1) else idx
        in
          loop 0
        end

      val hasWhisperMeta =
        case hdrOpt of
          NONE => false
        | SOME hdr => List.exists (fn (k, _) => String.isPrefix "whisper." k) (#metadata hdr)

      val hasWhisperHint =
        Option.isSome (findTensorShape [
          "model.encoder.conv1.weight", "encoder.conv1.weight",
          "model.decoder.embed_tokens.weight", "decoder.token_embedding.weight", "decoder.embed_tokens.weight"
        ])
        orelse hasWhisperMeta

      val (inferredVocab, inferredDecStateOpt) =
        case findTensorShape ["model.decoder.embed_tokens.weight", "decoder.token_embedding.weight", "decoder.embed_tokens.weight"] of
          SOME [v, d] => (v, SOME d)
        | _ => (if vocabLen > 0 then vocabLen else if hasWhisperHint then 51865 else 4, NONE)

      val (inferredState, inferredMels) =
        case findTensorShape ["model.encoder.conv1.weight", "encoder.conv1.weight"] of
          SOME [d, m, _] => (d, m)
        | _ =>
            (case inferredDecStateOpt of
               SOME d => (d, 80)
             | NONE => if hasWhisperHint then (384, 80) else (4, 80))

      val inferredDecState = Option.getOpt (inferredDecStateOpt, inferredState)

      val inferredAudioCtx =
        case findTensorShape [
               "model.encoder.embed_positions.weight",
               "encoder.positional_embedding",
               "encoder.embed_positions.weight"
             ] of
          SOME [ctx, _] => ctx
        | _ => if hasWhisperHint then 1500 else 2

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

  fun fitVocabVec (vocabList : string list, nVocab : int) : string vector =
    if null vocabList then defaultVocabVec nVocab
    else
      let val vl = List.length vocabList
      in
        if vl = nVocab then Vector.fromList vocabList
        else if vl < nVocab then
          let val baseVec = Vector.fromList vocabList
          in
            Vector.tabulate (nVocab, fn i =>
              if i < vl then Vector.sub (baseVec, i)
              else "<extra" ^ Int.toString i ^ ">")
          end
        else
          Vector.fromList (List.take (vocabList, nVocab))
      end

  fun shapeElemsInf (dims : int list) : IntInf.int =
    List.foldl (fn (d, acc) =>
      if d < 0 then failModel "tensor has negative dimension"
      else IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) dims

  (* ---- GGUF v2/v3 (via Gguf + GgufQuant) & Legacy GGML Reader ---- *)

  fun loadGgufFromSource (lim : SpeechLimits.t, src : ByteSource.source) : model =
    let
      val nnLim = toNnLimits lim
      val hdr = mapNnExn (fn () => Gguf.inspectSource nnLim src)
      val () = SpeechLimits.checkCap ("tensors", #maxTensors lim, List.length (#tensors hdr))
      val _ =
        List.foldl (fn (info : Gguf.tensor_info, accBytes) =>
          let
            val elems = shapeElemsInf (#dims info)
            val f32Bytes = IntInf.* (elems, IntInf.fromInt 4)
            val next = IntInf.+ (accBytes, f32Bytes)
            val () = SpeechLimits.checkCapInf ("totalTensorF32Bytes", #maxModelBytes lim, next)
          in
            next
          end) (IntInf.fromInt 0) (#tensors hdr)
      val tensorShapes =
        List.map (fn (info : Gguf.tensor_info) =>
          (#name info, if null (#dims info) then [1] else #dims info)) (#tensors hdr)
      val vocabList = Option.getOpt (Gguf.getStringArray hdr "tokenizer.ggml.tokens", [])
      val cfg = inferConfigFromShapes (SOME hdr, tensorShapes, List.length vocabList)
      val () = checkConfigMemCap (lim, cfg)
      val loadedTensors =
        List.map (fn (info : Gguf.tensor_info) =>
          let
            val t = mapNnExn (fn () => Gguf.decodeTensorF32 nnLim src hdr (#name info))
            val tSized = if null (#dims info) then Tensor.reshape (t, [1]) else t
          in
            (#name info, tSized)
          end) (#tensors hdr)
      val vocab = fitVocabVec (vocabList, #nVocab cfg)
    in
      buildModelFromParts (cfg, vocab, NONE, loadedTensors)
    end

  fun parseLegacyGgml (lim : SpeechLimits.t, bytes : Word8Vector.vector,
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
      val () = ensureAvail (p10, 4, "ftype")
      val p11 = p10 + 4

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

      (* Mel filters section *)
      val (nMelFilt, p12) = readI32 (p11, "filters.n_mel")
      val (nFftFilt, p13) = readI32 (p12, "filters.n_fft")
      val filtBytesInf = IntInf.* (IntInf.fromInt nMelFilt, IntInf.* (IntInf.fromInt nFftFilt, IntInf.fromInt 4))
      val filtBytes = safeIntInfBound ("GGML mel filters bytes", #maxModelBytes lim, filtBytesInf)
      val () = ensureAvail (p13, filtBytes, "mel filters data")
      val p14 = p13 + filtBytes

      (* Vocab section *)
      val (nVocabToks, p15) = readI32 (p14, "vocab token count")
      val () = SpeechLimits.checkCapInf ("ggmlVocabTokens", #maxModelBytes lim, IntInf.fromInt nVocabToks)
      val () =
        if IntInf.> (IntInf.* (IntInf.fromInt nVocabToks, IntInf.fromInt 4), IntInf.fromInt (totalLen - p15)) then
          failModel "truncated GGML payload while reading vocab tokens"
        else ()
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

      val maxBytesInf = #maxModelBytes lim
      val totalLenInf = IntInf.fromInt totalLen
      fun readTensors (count, p, accF32Bytes, acc) =
        if p >= totalLen then List.rev acc
        else
          let
            val () = SpeechLimits.checkCap ("tensors", #maxTensors lim, count + 1)
            val (nDims, pa) = readI32 (p, "tensor n_dims")
            val () = if nDims < 1 orelse nDims > 4 then failModel "GGML tensor n_dims out of range (1..4)" else ()
            val (nameLen, pb) = readI32 (pa, "tensor name_len")
            val () = if nameLen <= 0 orelse nameLen > 4096 then failModel "GGML tensor name_len invalid" else ()
            val (ftype, pc) = readI32 (pb, "tensor ftype")
            val qtype = mapNnExn (fn () => GgufQuant.idToType ftype)
            val blockSz = GgufQuant.blockSize qtype
            val typeSz = GgufQuant.blockBytes qtype

            fun readDims (d, pd, revDims, prodInf) =
              if d >= nDims then (revDims, pd, prodInf)
              else
                let
                  val (dimVal, pd') = readI32 (pd, "tensor dim")
                  val () = if dimVal <= 0 then failModel "GGML tensor dim must be > 0" else ()
                  val prod' = IntInf.* (prodInf, IntInf.fromInt dimVal)
                  val () =
                    if IntInf.> (prod', maxBytesInf) then
                      failLimit "GGML tensor element count exceeds maxModelBytes"
                    else ()
                in
                  readDims (d + 1, pd', dimVal :: revDims, prod')
                end
            val (cOrderShape, pd, prodInf) = readDims (0, pc, [], IntInf.fromInt 1)
            val f32BytesInf = IntInf.* (prodInf, IntInf.fromInt 4)
            val nextF32Bytes = IntInf.+ (accF32Bytes, f32BytesInf)
            val () = SpeechLimits.checkCapInf ("totalTensorF32Bytes", maxBytesInf, nextF32Bytes)
            val () = ensureAvail (pd, nameLen, "tensor name")
            val tName = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, pd, SOME nameLen)))
            val pe = pd + nameLen
            val dataOffInf =
              if alignData then
                IntInf.* (IntInf.div (IntInf.+ (IntInf.fromInt pe, IntInf.fromInt 31), IntInf.fromInt 32), IntInf.fromInt 32)
              else IntInf.fromInt pe
            val () =
              if IntInf.> (dataOffInf, totalLenInf) then
                failModel ("truncated GGML payload while aligning tensor '" ^ tName ^ "'")
              else ()
            val dataOff = IntInf.toInt dataOffInf
            val numElems = safeIntInfBound ("GGML tensor element count", maxBytesInf, prodInf)
            val () =
              if IntInf.mod (prodInf, IntInf.fromInt blockSz) <> IntInf.fromInt 0 then
                failQuant ("GGML tensor '" ^ tName ^ "' element count not divisible by block size")
              else ()
            val nBlocks = IntInf.div (prodInf, IntInf.fromInt blockSz)
            val byteSize = safeIntInfBound ("tensor byte size", maxBytesInf, IntInf.* (nBlocks, IntInf.fromInt typeSz))
            val () = ensureAvail (dataOff, byteSize, "tensor '" ^ tName ^ "' data")
            val sliceBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, dataOff, SOME byteSize))
            val flatTensor = mapNnExn (fn () =>
              GgufQuant.dequantizeF32 {qtype = qtype, shape = [numElems], bytes = sliceBytes})
            val t =
              if cOrderShape = [numElems] then flatTensor
              else Tensor.reshape (flatTensor, cOrderShape)
          in
            readTensors (count + 1, dataOff + byteSize, nextF32Bytes, (tName, t) :: acc)
          end

      val loadedTensors = readTensors (0, posTensors, IntInf.fromInt 0, [])
      val tokVec = fitVocabVec (tokList, nVocab)
    in
      buildModelFromParts (cfg, tokVec, NONE, loadedTensors)
    end

  fun loadGgufWithLimits (lim : SpeechLimits.t) (bytes : Word8Vector.vector) : model =
    let
      val () = SpeechLimits.validate lim
      val totalLen = Word8Vector.length bytes
      val () = SpeechLimits.checkCapInf ("modelBytes", #maxModelBytes lim, IntInf.fromInt totalLen)
      val () = if totalLen < 4 then failModel "model file shorter than 4-byte magic" else ()
      val magic = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 0, SOME 4)))
    in
      if magic = "GGUF" then
        let
          val src = ByteSource.fromBytes bytes
          val m = loadGgufFromSource (lim, src) handle ex => (ByteSource.close src; raise ex)
          val () = ByteSource.close src
        in
          m
        end
      else if magic = "lmgg" orelse magic = "ggml" then
        parseLegacyGgml (lim, bytes, false, false)
      else if magic = "fmgg" orelse magic = "ggmf" then
        parseLegacyGgml (lim, bytes, true, false)
      else if magic = "tjgg" orelse magic = "ggjt" then
        parseLegacyGgml (lim, bytes, true, true)
      else
        failModel ("unrecognized GGUF/GGML magic header: '" ^ magic ^ "'")
    end

  fun loadGgufBytes bytes = loadGgufWithLimits SpeechLimits.default bytes

  fun readBoundedBytes (lim : SpeechLimits.t, label : string, path : string) : Word8Vector.vector =
    let
      val () = SpeechLimits.validate lim
    in
      FileIo.readBytesBounded (#maxModelBytes lim, path)
      handle FileIo.FileTooLarge _ =>
               failLimit (label ^ " file exceeds maxModelBytes: " ^ path)
           | IO.Io {name, ...} =>
               failModel ("failed to read " ^ label ^ " file: " ^ name)
           | OS.SysErr (msg, _) =>
               failModel ("failed to read " ^ label ^ " file: " ^ msg)
    end

  fun readBoundedText (lim : SpeechLimits.t, label : string, path : string) : string =
    let
      val () = SpeechLimits.validate lim
    in
      FileIo.readTextBounded (#maxModelBytes lim, path)
      handle FileIo.FileTooLarge _ =>
               failLimit (label ^ " file exceeds maxModelBytes: " ^ path)
           | IO.Io {name, ...} =>
               failModel ("failed to read " ^ label ^ " file: " ^ name)
           | OS.SysErr (msg, _) =>
               failModel ("failed to read " ^ label ^ " file: " ^ msg)
    end

  fun loadGgufFileWithLimits (lim : SpeechLimits.t) (path : string) : model =
    let
      val () = SpeechLimits.validate lim
      val src =
        ByteSource.fromFile path
        handle IO.Io {name, ...} => failModel ("failed to read GGUF file: " ^ name)
             | OS.SysErr (msg, _) => failModel ("failed to read GGUF file: " ^ msg)
      val fileSize = ByteSource.size src
      val maxBytesInf = #maxModelBytes lim
      val () =
        if IntInf.> (fileSize, maxBytesInf) then
          (ByteSource.close src;
           failLimit ("GGUF file exceeds maxModelBytes: " ^ path))
        else if IntInf.< (fileSize, IntInf.fromInt 4) then
          (ByteSource.close src;
           failModel "model file shorter than 4-byte magic")
        else ()
      val magicBytes =
        ByteSource.readExact (src, IntInf.fromInt 0, 4)
        handle IO.Io {name, ...} => (ByteSource.close src; failModel ("failed to read GGUF header: " ^ name))
             | OS.SysErr (msg, _) => (ByteSource.close src; failModel ("failed to read GGUF header: " ^ msg))
             | ex => (ByteSource.close src; raise ex)
      val magic = Byte.bytesToString magicBytes
    in
      if magic = "GGUF" then
        let
          val m = loadGgufFromSource (lim, src) handle ex => (ByteSource.close src; raise ex)
          val () = ByteSource.close src
        in
          m
        end
      else
        let
          val () = ByteSource.close src
        in
          loadGgufWithLimits lim (readBoundedBytes (lim, "GGML", path))
        end
    end

  fun loadGgufFile path = loadGgufFileWithLimits SpeechLimits.default path

  (* ---- HuggingFace .safetensors Loader ---- *)

  fun loadSafetensorsWithLimits (lim : SpeechLimits.t)
      ({weightsBytes, configJson, tokenizerJson} :
        {weightsBytes : Word8Vector.vector, configJson : string, tokenizerJson : string}) : model =
    let
      val () = SpeechLimits.validate lim
      val () = SpeechLimits.checkCapInf ("weightsBytes", #maxModelBytes lim, IntInf.fromInt (Word8Vector.length weightsBytes))
      val () = SpeechLimits.checkCapInf ("configJsonBytes", #maxModelBytes lim, IntInf.fromInt (String.size configJson))
      val () = SpeechLimits.checkCapInf ("tokenizerJsonBytes", #maxModelBytes lim, IntInf.fromInt (String.size tokenizerJson))
      val mbInt = clampInt31 (#maxModelBytes lim)

      val cfgVal =
        Json.parse configJson
        handle JsonPos.JsonError {message, ...} =>
          failModel ("invalid config.json: " ^ message)
      val () =
        case cfgVal of
          Json.Object _ => ()
        | _ => failModel "invalid config.json: expected top-level JSON object"

      fun cfgInt (keys : string list, default : int) : int =
        case keys of
          [] => default
        | k :: ks =>
            (case Json.getField (k, cfgVal) of
               NONE => cfgInt (ks, default)
             | SOME Json.Null => cfgInt (ks, default)
             | SOME jv =>
                 (case Json.toIntInf jv of
                    SOME v =>
                      if IntInf.<= (v, IntInf.fromInt 0) then
                        failModel ("config.json " ^ k ^ " must be > 0")
                      else if IntInf.> (v, IntInf.fromInt maxInt31) then
                        failLimit ("config.json " ^ k ^ " exceeds limit")
                      else
                        IntInf.toInt v
                  | NONE => failModel ("config.json " ^ k ^ " must be an integer")))

      val nLim : NlpLimits.t = {
        maxInputBytes = mbInt,
        maxTokens = #maxDecodeTokens lim,
        maxVocabSize = Int.min (mbInt, Int.max (65536, mbInt div 4)),
        maxMerges = Int.min (mbInt, Int.max (65536, mbInt div 4)),
        maxAffixRules = 1024,
        maxCompoundDepth = 8,
        maxSuggestions = 16,
        maxChartLen = 128,
        maxBeamWidth = #maxBeamWidth lim,
        maxDecompressedBytes = mbInt
      }

      val tok =
        Tokenizer.fromJsonString nLim tokenizerJson
        handle NlpError.Error {category = NlpError.LimitExceeded, message, ...} =>
                 failLimit ("tokenizer.json: " ^ message)
             | NlpError.Error {message, ...} =>
                 failModel ("tokenizer.json: " ^ message)

      val tLim : TensorLimits.t = {
        maxRank = 8,
        maxElements = #maxModelBytes lim,
        maxBytes = #maxModelBytes lim,
        maxHeaderBytes = Int.min (16777216, mbInt),
        maxEntries = #maxTensors lim,
        maxEinsumOperands = 16,
        maxLapackIter = 100
      }

      val decoded =
        TensorSafetensors.decode tLim weightsBytes
        handle TensorError.Error {code = TensorError.LimitExceeded, message} =>
                 failLimit ("safetensors: " ^ message)
             | TensorError.Error {code = TensorError.UnsupportedDtype, message} =>
                 failQuant ("safetensors: " ^ message)
             | TensorError.Error {message, ...} =>
                 failModel ("safetensors: " ^ message)

      val () = SpeechLimits.checkCap ("tensors", #maxTensors lim, List.length (#tensors decoded))
      val _ =
        List.foldl (fn ((_, dyn), accBytes) =>
          let
            val elems = shapeElemsInf (DynTensor.shape dyn)
            val next = IntInf.+ (accBytes, IntInf.* (elems, IntInf.fromInt 4))
            val () = SpeechLimits.checkCapInf ("totalTensorF32Bytes", #maxModelBytes lim, next)
          in
            next
          end) (IntInf.fromInt 0) (#tensors decoded)

      val tensorShapes = List.map (fn (name, dyn) => (name, DynTensor.shape dyn)) (#tensors decoded)
      val tokVocabSz = Tokenizer.vocabSize tok
      val baseCfg = inferConfigFromShapes (NONE, tensorShapes, tokVocabSz)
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

      val vocab =
        Vector.tabulate (#nVocab cfg, fn i =>
          case Tokenizer.idToToken (tok, i) of
            SOME s => s
          | NONE => "<extra" ^ Int.toString i ^ ">")
    in
      buildModelFromParts (cfg, vocab, SOME tok, f32Tensors)
    end

  fun loadSafetensorsBytes args = loadSafetensorsWithLimits SpeechLimits.default args

  fun loadSafetensors {weightsPath, configJsonPath, tokenizerJsonPath} =
    let
      val lim = SpeechLimits.default
    in
      loadSafetensorsWithLimits lim {
        weightsBytes = readBoundedBytes (lim, "safetensors weights", weightsPath),
        configJson = readBoundedText (lim, "config.json", configJsonPath),
        tokenizerJson = readBoundedText (lim, "tokenizer.json", tokenizerJsonPath)
      }
    end

  (* ---- Whisper Transformer Tensor Operations (delegated to NnOps + NnBackend) ---- *)

  val silenceMel32 = Real32.fromLarge IEEEReal.TO_NEAREST ~1.5

  fun geluF32 (x : Real32.real Tensor.t) : Real32.real Tensor.t =
    mapNnExn (fn () => NnOps.gelu {approximate = false} x)

  fun layerNormF32 (x : Real32.real Tensor.t, ln : ln_weights) : Real32.real Tensor.t =
    mapNnExn (fn () =>
      NnOps.layerNorm {eps = 1.0e~5, weight = SOME (#weight ln), bias = SOME (#bias ln)} x)

  fun linearF32 (x : Real32.real Tensor.t, lw : linear_weights) : Real32.real Tensor.t =
    mapNnExn (fn () => NnOps.linear {weight = #weight lw, bias = #bias lw} x)

  fun conv1dF32 (x : Real32.real Tensor.t, w : Real32.real Tensor.t, b : Real32.real Tensor.t,
                 stride : int, pad : int) : Real32.real Tensor.t =
    mapNnExn (fn () =>
      NnOps.conv1d {stride = stride, padding = pad, dilation = 1, groups = 1} (x, w, SOME b))

  fun splitHeads (x : Real32.real Tensor.t, seqLen : int, nHead : int, dHead : int) : Real32.real Tensor.t =
    if seqLen = 1 then
      Tensor.reshape (Tensor.contiguous x, [nHead, 1, dHead])
    else
      Tensor.contiguous (Tensor.permute (Tensor.reshape (Tensor.contiguous x, [seqLen, nHead, dHead]), [1, 0, 2]))

  fun mergeHeads (x : Real32.real Tensor.t, seqLen : int, nHead : int, dHead : int) : Real32.real Tensor.t =
    if seqLen = 1 then
      Tensor.reshape (Tensor.contiguous x, [1, nHead * dHead])
    else
      Tensor.reshape (Tensor.contiguous (Tensor.permute (x, [1, 0, 2])), [seqLen, nHead * dHead])

  fun mhaForward (qHeads : Real32.real Tensor.t, kHeads : Real32.real Tensor.t, vHeads : Real32.real Tensor.t,
                  sq : int, _ : int, nHead : int, dHead : int,
                  isCausal : bool) : Real32.real Tensor.t =
    let
      val ctx =
        mapNnExn (fn () =>
          NnOps.scaledDotProductAttention {scale = NONE, mask = NONE, causal = isCausal}
            (qHeads, kHeads, vHeads))
    in
      mergeHeads (ctx, sq, nHead, dHead)
    end

  fun gatherRowsF32 (emb : Real32.real Tensor.t, indices : int list) : Real32.real Tensor.t =
    let
      val s = List.length indices
      val idxT = Tensor.fromList TensorDtype.i64 ([s], List.map Int64.fromInt indices)
    in
      NnOps.embedding {paddingIdx = NONE} (emb, idxT)
      handle NnError.Error {message, ...} => failDecode message
    end

  (* ---- Whisper Encoder ---- *)

  fun runEncoderOnMel (m : model, mel : Real32.real Tensor.t) : Real32.real Tensor.t =
    let
      val cfg = #config m
      val w = #weights m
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
          Tensor.padConstant {widths = [(0, 0), (0, targetMelFrames - melFrames)], value = silenceMel32} mel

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
            val ctx = mhaForward (q, k, v, nAudioCtx, nAudioCtx, nHead, dHead, false)
            val x1 = Tensor.add (x, linearF32 (ctx, #out attnW))
            val mlpW = #mlp layer
            val h2 = layerNormF32 (x1, #ln mlpW)
            val m1 = geluF32 (linearF32 (h2, #fc1 mlpW))
            val m2 = linearF32 (m1, #fc2 mlpW)
          in
            runLayers (i + 1, Tensor.add (x1, m2))
          end

      val xEnc = runLayers (0, x0)
    in
      layerNormF32 (xEnc, #encLnPost w)
    end

  fun encodeAudioWithLimits (lim : SpeechLimits.t) (m : model) (audio : Audio.t) : Real32.real Tensor.t =
    let
      val mel = SpeechFeature.whisperLogMelWithLimits lim {nMels = #nMels (#config m)} audio
    in
      runEncoderOnMel (m, mel)
    end

  fun encodeAudio (m : model) (audio : Audio.t) : Real32.real Tensor.t =
    encodeAudioWithLimits SpeechLimits.default m audio

  (* ---- Whisper KV-Cached Decoder (via LlmKvCache) ---- *)

  type cross_kv = {
    kHeads : Real32.real Tensor.t,
    vHeads : Real32.real Tensor.t
  }

  fun emptyKvCache (m : model) : LlmKvCache.t =
    let
      val cfg = #config m
      val dHead = #nTextState cfg div #nTextHead cfg
    in
      mapNnExn (fn () =>
        LlmKvCache.create {
          numLayers = #nTextLayer cfg,
          numKvHeads = #nTextHead cfg,
          headDim = dHead,
          maxSeqLen = #nTextCtx cfg,
          kvDtype = LlmKvCache.KvF32
        })
    end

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

  fun decoderStep (m : model, crossKv : cross_kv vector, kv : LlmKvCache.t, tokens : int list)
      : RealVector.vector * LlmKvCache.t =
    let
      val cfg = #config m
      val w = #weights m
      val s = List.length tokens
      val () = if s <= 0 then failDecode "decoderStep requires at least 1 token" else ()
      val offset = LlmKvCache.seqLen kv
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

      fun runLayer (i, x, kvCur) =
        if i >= nLayers then (x, kvCur)
        else
          let
            val layer = Vector.sub (#decLayers w, i)
            val sa = #selfAttn layer
            val h1 = layerNormF32 (x, #ln sa)
            val qSelf = splitHeads (linearF32 (h1, #q sa), s, nHead, dHead)
            val kNew = splitHeads (linearF32 (h1, #k sa), s, nHead, dHead)
            val vNew = splitHeads (linearF32 (h1, #v sa), s, nHead, dHead)

            val kvNext = mapNnExn (fn () => LlmKvCache.append i (kNew, vNew) kvCur)
            val (kTot, vTot) = mapNnExn (fn () => LlmKvCache.getLayer i kvNext)

            val selfCtx = mhaForward (qSelf, kTot, vTot, s, totalLen, nHead, dHead, s > 1)
            val x1 = Tensor.add (x, linearF32 (selfCtx, #out sa))

            val ca = #crossAttn layer
            val ckv = Vector.sub (crossKv, i)
            val h2 = layerNormF32 (x1, #ln ca)
            val qCross = splitHeads (linearF32 (h2, #q ca), s, nHead, dHead)
            val crossCtx = mhaForward (qCross, #kHeads ckv, #vHeads ckv, s, nAudioCtx, nHead, dHead, false)
            val x2 = Tensor.add (x1, linearF32 (crossCtx, #out ca))

            val mlp = #mlp layer
            val h3 = layerNormF32 (x2, #ln mlp)
            val m1 = geluF32 (linearF32 (h3, #fc1 mlp))
            val m2 = linearF32 (m1, #fc2 mlp)
          in
            runLayer (i + 1, Tensor.add (x2, m2), kvNext)
          end

      val (xOut, kv') = runLayer (0, x0, kv)
      val xLast =
        if s = 1 then xOut
        else Tensor.contiguous (Tensor.slice (xOut, [
          Tensor.Range {start = SOME (s - 1), stop = SOME s, step = NONE},
          Tensor.All
        ]))
      val xNorm = layerNormF32 (xLast, #decLn w)
      val logits2d = linearF32 (xNorm, {weight = #projOut w, bias = NONE})
      val logitsBytes = Tensor.toCompactBytes logits2d
      val nVocab = #nVocab cfg
      val logitsVec = RealVector.tabulate (nVocab, fn i => BinaryFloat.getF32LE (logitsBytes, i * 4))
    in
      (logitsVec, kv')
    end

  (* ---- Language Detection & Greedy/Beam Decoding ---- *)

  fun compareRealDesc (a : real, b : real) : order =
    case (Real.isNan a, Real.isNan b) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) =>
        if a > b then LESS
        else if a < b then GREATER
        else EQUAL

  datatype logit_scan =
      ScanEmpty
    | ScanPosInf of {firstIdx : int, count : int}
    | ScanFinite of {bestIdx : int, maxVal : real}

  fun scanLogits (logits : RealVector.vector) : logit_scan =
    let
      val n = RealVector.length logits
      fun loop (i : int, bestIdx : int, maxVal : real, infIdx : int, infCnt : int) : logit_scan =
        if i >= n then
          if infCnt > 0 then ScanPosInf {firstIdx = infIdx, count = infCnt}
          else if bestIdx >= 0 then ScanFinite {bestIdx = bestIdx, maxVal = maxVal}
          else ScanEmpty
        else
          let val v = RealVector.sub (logits, i)
          in
            if Real.isNan v orelse Real.== (v, Real.negInf) then
              loop (i + 1, bestIdx, maxVal, infIdx, infCnt)
            else if Real.== (v, Real.posInf) then
              loop (i + 1, bestIdx, maxVal, if infCnt = 0 then i else infIdx, infCnt + 1)
            else if infCnt = 0 andalso (bestIdx < 0 orelse v > maxVal) then
              loop (i + 1, i, v, infIdx, infCnt)
            else
              loop (i + 1, bestIdx, maxVal, infIdx, infCnt)
          end
    in
      loop (0, ~1, Real.negInf, ~1, 0)
    end

  fun scaleDiff (v : real, maxVal : real, temperature : real) : real =
    let val diff = v - maxVal
    in
      if temperature <= 0.0 then diff
      else if Real.== (diff, 0.0) then 0.0
      else diff / temperature
    end

  fun logSoftmaxVecOpt (logits : RealVector.vector, temperature : real) : RealVector.vector option =
    let
      val n = RealVector.length logits
    in
      case scanLogits logits of
        ScanEmpty => NONE
      | ScanPosInf {count, ...} =>
          let
            val lpInf = ~(Math.ln (Real.fromInt count))
          in
            SOME (RealVector.tabulate (n, fn i =>
              if Real.== (RealVector.sub (logits, i), Real.posInf) then lpInf
              else Real.negInf))
          end
      | ScanFinite {maxVal, ...} =>
          let
            fun sumExp (i : int, acc : real) : real =
              if i >= n then acc
              else
                let val v = RealVector.sub (logits, i)
                in
                  if Real.isNan v orelse Real.== (v, Real.negInf) then
                    sumExp (i + 1, acc)
                  else
                    let val sc = scaleDiff (v, maxVal, temperature)
                    in
                      if Real.== (sc, Real.negInf) then sumExp (i + 1, acc)
                      else sumExp (i + 1, acc + Math.exp sc)
                    end
                end
            val logZ = Math.ln (sumExp (0, 0.0))
          in
            SOME (RealVector.tabulate (n, fn i =>
              let val v = RealVector.sub (logits, i)
              in
                if Real.isNan v orelse Real.== (v, Real.negInf) then Real.negInf
                else
                  let val sc = scaleDiff (v, maxVal, temperature)
                  in if Real.== (sc, Real.negInf) then Real.negInf else sc - logZ end
              end))
          end
    end

  fun argmaxWithProbOpt (logits : RealVector.vector, temperature : real) : (int * real * real) option =
    let
      val n = RealVector.length logits
    in
      case scanLogits logits of
        ScanEmpty => NONE
      | ScanPosInf {firstIdx, count} =>
          let
            val prob = 1.0 / Real.fromInt count
            val lp = ~(Math.ln (Real.fromInt count))
          in
            SOME (firstIdx, lp, prob)
          end
      | ScanFinite {bestIdx, maxVal} =>
          let
            fun sumExp (i : int, acc : real) : real =
              if i >= n then acc
              else
                let val v = RealVector.sub (logits, i)
                in
                  if Real.isNan v orelse Real.== (v, Real.negInf) then
                    sumExp (i + 1, acc)
                  else
                    let val sc = scaleDiff (v, maxVal, temperature)
                    in
                      if Real.== (sc, Real.negInf) then sumExp (i + 1, acc)
                      else sumExp (i + 1, acc + Math.exp sc)
                    end
                end
            val logProb = ~(Math.ln (sumExp (0, 0.0)))
          in
            SOME (bestIdx, logProb, Math.exp logProb)
          end
    end

  fun topKIndices (vec : RealVector.vector, k : int) : (int * real) list =
    if k <= 0 then []
    else
      let
        val n = RealVector.length vec
        fun insertDesc (idx : int, v : real, xs : (int * real) list) : (int * real) list =
          case xs of
            [] => [(idx, v)]
          | (p as (j, w)) :: rest =>
              if v > w orelse (Real.== (v, w) andalso idx < j) then
                (idx, v) :: xs
              else
                p :: insertDesc (idx, v, rest)
        fun dropLast [] = []
          | dropLast [_] = []
          | dropLast (x :: xs) = x :: dropLast xs
        fun lastVal ([], fallback) = fallback
          | lastVal ([(_, w)], _) = w
          | lastVal (_ :: rest, fallback) = lastVal (rest, fallback)
        fun scan (i : int, top : (int * real) list, count : int, minTop : real) : (int * real) list =
          if i >= n then top
          else
            let val v = RealVector.sub (vec, i)
            in
              if not (Real.isFinite v) then
                scan (i + 1, top, count, minTop)
              else if count < k then
                let
                  val top' = insertDesc (i, v, top)
                  val count' = count + 1
                  val minTop' = if count' = k then lastVal (top', v) else minTop
                in
                  scan (i + 1, top', count', minTop')
                end
              else if v > minTop then
                let
                  val top' = dropLast (insertDesc (i, v, top))
                  val minTop' = lastVal (top', v)
                in
                  scan (i + 1, top', count, minTop')
                end
              else
                scan (i + 1, top, count, minTop)
            end
      in
        scan (0, [], 0, Real.negInf)
      end

  fun detectLanguageWithState (m : model, crossKv : cross_kv vector)
      : {
          language : string,
          probability : real,
          topK : (string * real) list,
          langId : int option,
          sotLogits : RealVector.vector,
          sotKv : LlmKvCache.t
        } =
    let
      val sp = #specials m
      val sotId =
        case #sot sp of
          SOME id => id
        | NONE => failDecode "model vocabulary missing <|startoftranscript|> token"
      val (logits, sotKv) = decoderStep (m, crossKv, emptyKvCache m, [sotId])
      val langIds = #langIds sp
    in
      if null langIds then
        {language = "en", probability = 1.0, topK = [("en", 1.0)], langId = NONE,
         sotLogits = logits, sotKv = sotKv}
      else
        let
          val rawScores = List.map (fn (code, id) => (code, id, RealVector.sub (logits, id))) langIds
          fun scanLang ([], mx, infCnt, hasValid) = (mx, infCnt, hasValid)
            | scanLang ((_, _, s) :: rest, mx, infCnt, hasValid) =
                if Real.isNan s orelse Real.== (s, Real.negInf) then
                  scanLang (rest, mx, infCnt, hasValid)
                else if Real.== (s, Real.posInf) then
                  scanLang (rest, Real.posInf, infCnt + 1, true)
                else
                  scanLang (rest, if not hasValid orelse s > mx then s else mx, infCnt, true)
          val (mx, infCnt, hasValid) = scanLang (rawScores, Real.negInf, 0, false)
          val () =
            if not hasValid then
              failDecode "language detection logits are all non-finite"
            else ()
          val probs =
            if infCnt > 0 then
              let val pInf = 1.0 / Real.fromInt infCnt
              in
                List.map (fn (code, id, s) =>
                  (code, id, if Real.== (s, Real.posInf) then pInf else 0.0)) rawScores
              end
            else
              let
                val exps = List.map (fn (code, id, s) =>
                  let
                    val e =
                      if Real.isNan s orelse Real.== (s, Real.negInf) then 0.0
                      else Math.exp (s - mx)
                  in (code, id, e) end) rawScores
                val denom = List.foldl (fn ((_, _, e), acc) => acc + e) 0.0 exps
              in
                List.map (fn (code, id, e) => (code, id, if denom > 0.0 then e / denom else 0.0)) exps
              end
          val sorted =
            ListSort.sort (fn ((_, id1, p1), (_, id2, p2)) =>
              case compareRealDesc (p1, p2) of
                EQUAL => Int.compare (id1, id2)
              | ord => ord) probs
          val (bestCode, bestId, bestProb) =
            case sorted of
              x :: _ => x
            | [] => failDecode "no language tokens available"
          val topK = List.map (fn (c, _, p) => (c, p)) (if List.length sorted > 5 then List.take (sorted, 5) else sorted)
        in
          {language = bestCode, probability = bestProb, topK = topK, langId = SOME bestId,
           sotLogits = logits, sotKv = sotKv}
        end
    end

  fun detectLanguageWithLimits (lim : SpeechLimits.t) (m : model) (audio : Audio.t)
      : {language : string, probability : real, topK : (string * real) list} =
    let
      val encOut = encodeAudioWithLimits lim m audio
      val crossKv = precomputeCrossKv (m, encOut)
      val {language, probability, topK, ...} = detectLanguageWithState (m, crossKv)
    in
      {language = language, probability = probability, topK = topK}
    end

  fun detectLanguage (m : model) (audio : Audio.t) =
    detectLanguageWithLimits SpeechLimits.default m audio

  fun decodeTextIds (m : model, ids : int list) : string =
    if null ids then ""
    else
      let
        val spSet = #specialSet (#specials m)
        val nonSpecialIds = List.filter (fn id => not (IntTable.member (spSet, id))) ids
      in
        if null nonSpecialIds then ""
        else
          case #tokenizer m of
            SOME tok =>
              let
                val knownIds =
                  List.filter (fn id => Option.isSome (Tokenizer.idToToken (tok, id))) nonSpecialIds
              in
                if null knownIds then ""
                else
                  (let
                     val st0 = TokenizerStream.newStream {skipSpecialTokens = true} tok
                     val (s1, st1) = TokenizerStream.feedTokens (st0, knownIds)
                     val (s2, _) = TokenizerStream.flushStream st1
                   in
                     s1 ^ s2
                   end
                   handle NlpError.Error {message, ...} =>
                     failDecode ("tokenizer decode failed: " ^ message))
              end
          | NONE =>
              let
                val pieces =
                  List.mapPartial (fn id =>
                    if id >= 0 andalso id < Vector.length (#vocab m) then
                      SOME (Vector.sub (#vocab m, id))
                    else NONE) nonSpecialIds
              in
                BpeTokenizer.byteLevelDecode (String.concat pieces)
              end
      end

  fun buildSegmentsFromTokens (m : model, ids : int list, probs : real list,
                               durationSec : real, offsetSec : real, startSegId : int)
      : SpeechTranscript.segment list * int =
    let
      val sp = #specials m
      val tsTable = #timestampVals sp
      val spSet = #specialSet sp
      val paired = ListPair.zip (ids, probs)
      val safeDur = if Real.isFinite durationSec andalso durationSec >= 0.0 then durationSec else 0.0
      val safeOff = if Real.isFinite offsetSec andalso offsetSec >= 0.0 then offsetSec else 0.0

      fun meanConf [] = NONE
        | meanConf ps =
            let
              val s = List.foldl op + 0.0 ps
              val avg = s / Real.fromInt (List.length ps)
            in
              if Real.isFinite avg then SOME (Real.max (0.0, Real.min (1.0, avg)))
              else NONE
            end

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
          if text = "" then ([], startSegId)
          else ([{
            id = startSegId,
            startSec = safeOff,
            endSec = safeOff + safeDur,
            text = text,
            speaker = NONE,
            confidence = meanConf textProbs,
            words = []
          }], startSegId + 1)
        end
      else
        let
          fun walk ([], curStartOpt, lastTs, curIdsRev, curProbsRev, segId, acc) =
                if null curIdsRev then (List.rev acc, segId)
                else
                  let
                    val txt = decodeTextIds (m, List.rev curIdsRev)
                    val t0 = Option.getOpt (curStartOpt, lastTs)
                    val t1 = Real.max (t0, safeDur)
                  in
                    if txt = "" then (List.rev acc, segId)
                    else
                      (List.rev ({
                        id = segId,
                        startSec = safeOff + t0,
                        endSec = safeOff + t1,
                        text = txt,
                        speaker = NONE,
                        confidence = meanConf curProbsRev,
                        words = []
                      } :: acc), segId + 1)
                  end
            | walk ((id, p) :: rest, curStartOpt, lastTs, curIdsRev, curProbsRev, segId, acc) =
                case IntTable.find (tsTable, id) of
                  SOME ts =>
                    let val nextLastTs = Real.max (lastTs, ts)
                    in
                      if null curIdsRev then
                        walk (rest, SOME ts, nextLastTs, [], [], segId, acc)
                      else
                        let
                          val txt = decodeTextIds (m, List.rev curIdsRev)
                          val t0 = Option.getOpt (curStartOpt, lastTs)
                          val t1 = Real.max (t0, ts)
                        in
                          if txt = "" then
                            walk (rest, SOME ts, nextLastTs, [], [], segId, acc)
                          else
                            let
                              val seg : SpeechTranscript.segment = {
                                id = segId,
                                startSec = safeOff + t0,
                                endSec = safeOff + t1,
                                text = txt,
                                speaker = NONE,
                                confidence = meanConf curProbsRev,
                                words = []
                              }
                            in
                              walk (rest, NONE, Real.max (nextLastTs, t1), [], [], segId + 1, seg :: acc)
                            end
                        end
                    end
                | NONE =>
                    if IntTable.member (spSet, id) then
                      walk (rest, curStartOpt, lastTs, curIdsRev, curProbsRev, segId, acc)
                    else
                      walk (rest, curStartOpt, lastTs, id :: curIdsRev, p :: curProbsRev, segId, acc)
        in
          walk (paired, NONE, 0.0, [], [], startSegId, [])
        end
    end

  type beam_state = {
    score : real,
    stepCount : int,
    tokensRev : int list,
    probsRev : real list,
    kv : LlmKvCache.t,
    nextLogits : RealVector.vector,
    finished : bool
  }

  fun beamNormScore (b : beam_state) : real =
    #score b / Real.fromInt (Int.max (1, #stepCount b))

  fun compareBeams (a : beam_state, b : beam_state) : order =
    case compareRealDesc (beamNormScore a, beamNormScore b) of
      EQUAL =>
        (case compareRealDesc (#score a, #score b) of
           EQUAL =>
             (case (#finished a, #finished b) of
                (true, false) => LESS
              | (false, true) => GREATER
              | _ => EQUAL)
         | ord => ord)
    | ord => ord

  fun validateDecodeOptions (lim : SpeechLimits.t, opts : decode_options) : unit =
    (SpeechLimits.validate lim;
     if #beamWidth opts <= 0 then failDecode "beamWidth must be >= 1"
     else SpeechLimits.checkCap ("beamWidth", #maxBeamWidth lim, #beamWidth opts);
     if #maxDecodeTokens opts <= 0 then failDecode "maxDecodeTokens must be >= 1"
     else SpeechLimits.checkCap ("decodeTokens", #maxDecodeTokens lim, #maxDecodeTokens opts);
     if not (Real.isFinite (#temperature opts)) orelse #temperature opts < 0.0 then
       failDecode "temperature must be finite and >= 0.0"
     else ())

  fun decodeWindow (m : model, opts : decode_options, crossKv : cross_kv vector,
                    langTokOpt : int option,
                    sotStateOpt : (RealVector.vector * LlmKvCache.t) option)
      : int list * real list =
    let
      val sp = #specials m
      val cfg = #config m
      val isTsVec = #isTimestamp sp
      val tsValVec = #tsValues sp
      val isSuppVec = #isSuppressedSpecial sp
      val hasTsVocab = #hasTimestamps sp
      val tsIdList = #tsIds sp
      val eotOpt = #eot sp
      val blankOpt = #blankToken sp

      fun isEot (tid : int) : bool =
        case eotOpt of
          SOME e => tid = e
        | NONE => false

      fun isTs (tid : int) : bool =
        tid >= 0 andalso tid < Vector.length isTsVec andalso Vector.sub (isTsVec, tid)

      fun findLastTs (revToks : int list) : real option =
        case revToks of
          [] => NONE
        | t :: rest =>
            if isTs t then SOME (Vector.sub (tsValVec, t))
            else findLastTs rest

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
      val effPrompt =
        if null prompt then [Option.getOpt (#sot sp, 0)]
        else prompt
      val effPromptLen = List.length effPrompt
      val () =
        if effPromptLen > #nTextCtx cfg then
          failDecode ("decoder prompt length " ^ Int.toString effPromptLen
                      ^ " exceeds nTextCtx " ^ Int.toString (#nTextCtx cfg))
        else ()
      val maxSteps = Int.min (#maxDecodeTokens opts, #nTextCtx cfg - effPromptLen + 1)

      val (initLogits, initKv) =
        case (sotStateOpt, #sot sp, effPrompt) of
          (SOME (sotLogits, sotKv), SOME sotId, p0 :: restP) =>
            if p0 = sotId then
              if null restP then (sotLogits, sotKv)
              else decoderStep (m, crossKv, sotKv, restP)
            else decoderStep (m, crossKv, emptyKvCache m, effPrompt)
        | _ => decoderStep (m, crossKv, emptyKvCache m, effPrompt)

      val beamW = #beamWidth opts
      val temp = #temperature opts

      fun hasAnyValidRaw (logits : RealVector.vector) : bool =
        let
          val n = RealVector.length logits
          fun loop i =
            if i >= n then false
            else
              let val v = RealVector.sub (logits, i)
              in
                if not (Real.isNan v) andalso not (Real.== (v, Real.negInf)) then true
                else loop (i + 1)
              end
        in
          loop 0
        end

      fun applyDecodeRules (rawLogits : RealVector.vector, tokRev : int list) : RealVector.vector =
        let
          val () =
            if hasAnyValidRaw rawLogits then ()
            else failDecode "decoder produced all non-finite logits"
          val n = RealVector.length rawLogits
          val arr = RealArray.tabulate (n, fn i =>
            if Vector.sub (isSuppVec, i) then Real.negInf
            else
              let val v = RealVector.sub (rawLogits, i)
              in if Real.isNan v then Real.negInf else v end)

          fun suppressAllTs () =
            List.app (fn (tid, _) => RealArray.update (arr, tid, Real.negInf)) tsIdList

          fun suppressNonTsExceptEot () =
            let
              fun loop i =
                if i >= n then ()
                else
                  (if not (Vector.sub (isTsVec, i)) andalso not (isEot i) then
                     RealArray.update (arr, i, Real.negInf)
                   else ();
                   loop (i + 1))
            in
              loop 0
            end

          fun suppressAllNonTs () =
            let
              fun loop i =
                if i >= n then ()
                else
                  (if not (Vector.sub (isTsVec, i)) then
                     RealArray.update (arr, i, Real.negInf)
                   else ();
                   loop (i + 1))
            in
              loop 0
            end

          fun suppressBlankIfSafe () =
            case blankOpt of
              NONE => ()
            | SOME bId =>
                if bId >= 0 andalso bId < n then
                  let
                    fun hasOther i =
                      if i >= n then false
                      else if i <> bId andalso not (Real.== (RealArray.sub (arr, i), Real.negInf)) then true
                      else hasOther (i + 1)
                  in
                    if hasOther 0 then RealArray.update (arr, bId, Real.negInf) else ()
                  end
                else ()
        in
          if not (#timestamps opts) orelse not hasTsVocab then
            (if hasTsVocab then suppressAllTs () else ();
             if null tokRev then suppressBlankIfSafe () else ();
             RealArray.vector arr)
          else
            (case tokRev of
               [] =>
                 suppressNonTsExceptEot ()
             | t1 :: rest =>
                 let
                   val lastWasTs = isTs t1
                   val penultWasTs =
                     case rest of
                       [] => true
                     | t2 :: _ => isTs t2
                   val lastTsOpt = findLastTs tokRev
                 in
                   if lastWasTs then
                     if penultWasTs then
                       suppressAllTs ()
                     else
                       (suppressNonTsExceptEot ();
                        case lastTsOpt of
                          NONE => ()
                        | SOME lastTs =>
                            List.app (fn (tid, ts) =>
                              if ts < lastTs - 1.0e~6 then RealArray.update (arr, tid, Real.negInf)
                              else ()) tsIdList)
                   else
                     let
                       val () =
                         case lastTsOpt of
                           NONE => ()
                         | SOME lastTs =>
                             let
                               val hasGreater =
                                 List.exists (fn (_, ts) => ts > lastTs + 1.0e~6) tsIdList
                             in
                               List.app (fn (tid, ts) =>
                                 if hasGreater then
                                   if ts <= lastTs + 1.0e~6 then RealArray.update (arr, tid, Real.negInf)
                                   else ()
                                 else
                                   if ts < lastTs - 1.0e~6 then RealArray.update (arr, tid, Real.negInf)
                                   else ()) tsIdList
                             end
                       fun scanTs ([], mx, hasInf) = (mx, hasInf)
                         | scanTs ((tid, _) :: xs, mx, hasInf) =
                             let val v = RealArray.sub (arr, tid)
                             in
                               if Real.== (v, Real.negInf) then scanTs (xs, mx, hasInf)
                               else if Real.== (v, Real.posInf) then scanTs (xs, Real.posInf, true)
                               else scanTs (xs, if v > mx then v else mx, hasInf)
                             end
                       val (tsMax, tsHasInf) = scanTs (tsIdList, Real.negInf, false)
                       fun scanNonTs (i, mx, hasInf) =
                         if i >= n then (mx, hasInf)
                         else if Vector.sub (isTsVec, i) then scanNonTs (i + 1, mx, hasInf)
                         else
                           let val v = RealArray.sub (arr, i)
                           in
                             if Real.== (v, Real.negInf) then scanNonTs (i + 1, mx, hasInf)
                             else if Real.== (v, Real.posInf) then scanNonTs (i + 1, Real.posInf, true)
                             else scanNonTs (i + 1, if v > mx then v else mx, hasInf)
                           end
                       val (nonTsMax, nonTsHasInf) = scanNonTs (0, Real.negInf, false)
                       val forceTs =
                         if tsHasInf then not nonTsHasInf
                         else if nonTsHasInf orelse Real.== (tsMax, Real.negInf) orelse Real.== (nonTsMax, Real.negInf) then
                           false
                         else
                           let
                             fun sumTsExp ([], acc) = acc
                               | sumTsExp ((tid, _) :: xs, acc) =
                                   let val v = RealArray.sub (arr, tid)
                                   in
                                     if Real.== (v, Real.negInf) then sumTsExp (xs, acc)
                                     else sumTsExp (xs, acc + Math.exp (v - tsMax))
                                   end
                             val tsLse = tsMax + Math.ln (sumTsExp (tsIdList, 0.0))
                           in
                             tsLse > nonTsMax
                           end
                     in
                       if forceTs then suppressAllNonTs () else ()
                     end
                 end;
             RealArray.vector arr)
        end

      fun runGreedy (step, kv, logits, tokRev, probRev) =
        if step >= maxSteps then (List.rev tokRev, List.rev probRev)
        else
          let
            val filtered = applyDecodeRules (logits, tokRev)
          in
            case argmaxWithProbOpt (filtered, temp) of
              NONE => (List.rev tokRev, List.rev probRev)
            | SOME (nextId, _, prob) =>
                if isEot nextId then (List.rev tokRev, List.rev probRev)
                else if step + 1 >= maxSteps then
                  (List.rev (nextId :: tokRev), List.rev (prob :: probRev))
                else
                  let val (logits', kv') = decoderStep (m, crossKv, kv, [nextId])
                  in runGreedy (step + 1, kv', logits', nextId :: tokRev, prob :: probRev) end
          end

      fun runBeam (step : int, beams : beam_state list) : int list * real list =
        if null beams then ([], [])
        else if step >= maxSteps orelse List.all (fn b => #finished b) beams then
          let
            val finishedBeams = List.filter (fn b => #finished b) beams
            val pool = if null finishedBeams then beams else finishedBeams
            val sortedPool = ListSort.sort compareBeams pool
          in
            case sortedPool of
              best :: _ => (List.rev (#tokensRev best), List.rev (#probsRev best))
            | [] => ([], [])
          end
        else
          let
            val candidates =
              List.concat (List.map (fn (b : beam_state) =>
                if #finished b then [b]
                else
                  let
                    val filtered = applyDecodeRules (#nextLogits b, #tokensRev b)
                  in
                    case logSoftmaxVecOpt (filtered, temp) of
                      NONE => [{
                        score = #score b,
                        stepCount = #stepCount b,
                        tokensRev = #tokensRev b,
                        probsRev = #probsRev b,
                        kv = #kv b,
                        nextLogits = #nextLogits b,
                        finished = true
                      }]
                    | SOME logProbs =>
                        let val topCands = topKIndices (logProbs, beamW)
                        in
                          if null topCands then [{
                            score = #score b,
                            stepCount = #stepCount b,
                            tokensRev = #tokensRev b,
                            probsRev = #probsRev b,
                            kv = #kv b,
                            nextLogits = #nextLogits b,
                            finished = true
                          }]
                          else
                            List.map (fn (tid, lp) =>
                              let val hitEot = isEot tid
                              in
                                {
                                  score = #score b + lp,
                                  stepCount = #stepCount b + 1,
                                  tokensRev = if hitEot then #tokensRev b else tid :: #tokensRev b,
                                  probsRev = if hitEot then #probsRev b else Math.exp lp :: #probsRev b,
                                  kv = #kv b,
                                  nextLogits = #nextLogits b,
                                  finished = hitEot
                                }
                              end) topCands
                        end
                  end) beams)
            val sorted = ListSort.sort compareBeams candidates
            val kept = if List.length sorted <= beamW then sorted else List.take (sorted, beamW)
            val allDone = List.all (fn b => #finished b) kept
            val stepped =
              if step + 1 >= maxSteps orelse allDone then kept
              else
                List.map (fn (b : beam_state) =>
                  if #finished b then b
                  else
                    case #tokensRev b of
                      [] => b
                    | lastTok :: _ =>
                        let
                          val (logits', kv') = decoderStep (m, crossKv, #kv b, [lastTok])
                        in
                          {
                            score = #score b,
                            stepCount = #stepCount b,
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
    in
      if maxSteps <= 0 then ([], [])
      else if beamW = 1 then runGreedy (0, initKv, initLogits, [], [])
      else
        runBeam (0, [{
          score = 0.0,
          stepCount = 0,
          tokensRev = [],
          probsRev = [],
          kv = initKv,
          nextLogits = initLogits,
          finished = false
        }])
    end

  fun transcribePure (lim : SpeechLimits.t, m : model, opts : decode_options, audio : Audio.t)
      : SpeechTranscript.t =
    let
      val () = validateDecodeOptions (lim, opts)
      val sr = Audio.sampleRate audio
      val totalFrames = Audio.frameCount audio
      val () = SpeechLimits.checkCap ("sampleRate", #maxSampleRate lim, sr)
      val () = SpeechLimits.checkCap ("audioFrames", #maxAudioFrames lim, totalFrames)
      val sp = #specials m
      val durSec = Audio.durationSeconds audio
      val framesPerChunkInf = IntInf.* (IntInf.fromInt 30, IntInf.fromInt sr)

      fun resolveLang (crossKv : cross_kv vector)
          : string option * int option * (RealVector.vector * LlmKvCache.t) option =
        case #language opts of
          SOME lang =>
            let val key = "<|" ^ lang ^ "|>"
            in
              case StringTable.find (#tokToId m, key) of
                SOME tid => (SOME lang, SOME tid, NONE)
              | NONE =>
                  if null (#langIds sp) then (SOME lang, NONE, NONE)
                  else failDecode ("unknown Whisper language token: " ^ key)
            end
        | NONE =>
            if null (#langIds sp) then (NONE, NONE, NONE)
            else
              let val det = detectLanguageWithState (m, crossKv)
              in (SOME (#language det), #langId det, SOME (#sotLogits det, #sotKv det)) end
    in
      if IntInf.<= (IntInf.fromInt totalFrames, framesPerChunkInf) then
        let
          val encOut = encodeAudioWithLimits lim m audio
          val crossKv = precomputeCrossKv (m, encOut)
          val (resolvedLangOpt, langTokOpt, sotStateOpt) = resolveLang crossKv
          val (genIds, genProbs) = decodeWindow (m, opts, crossKv, langTokOpt, sotStateOpt)
          val (segs, _) = buildSegmentsFromTokens (m, genIds, genProbs, durSec, 0.0, 0)
        in
          SpeechTranscript.fromSegmentsWithDuration {
            language = resolvedLangOpt,
            durationSec = durSec,
            segments = segs
          }
        end
      else
        let
          val framesPerChunk = IntInf.toInt framesPerChunkInf
          fun loopChunks (startFrame : int, langResolvedOpt : (string option * int option) option,
                          nextSegId : int, accSegsRev : SpeechTranscript.segment list)
              : string option * SpeechTranscript.segment list =
            if startFrame >= totalFrames then
              let val langOut = case langResolvedOpt of SOME (l, _) => l | NONE => NONE
              in (langOut, List.rev accSegsRev) end
            else
              let
                val len = Int.min (framesPerChunk, totalFrames - startFrame)
                val chunkAudio = Audio.sliceFrames (audio, {start = startFrame, length = len})
                val chunkOffSec = Audio.frameToTime (sr, startFrame)
                val chunkDurSec = Audio.durationSeconds chunkAudio
                val encOut = encodeAudioWithLimits lim m chunkAudio
                val crossKv = precomputeCrossKv (m, encOut)
                val (resolvedLangOpt, langTokOpt, sotStateOpt) =
                  case langResolvedOpt of
                    SOME (lOpt, tOpt) => (lOpt, tOpt, NONE)
                  | NONE => resolveLang crossKv
                val (genIds, genProbs) = decodeWindow (m, opts, crossKv, langTokOpt, sotStateOpt)
                val (segs, nextSegId') =
                  buildSegmentsFromTokens (m, genIds, genProbs, chunkDurSec, chunkOffSec, nextSegId)
              in
                loopChunks (startFrame + len, SOME (resolvedLangOpt, langTokOpt),
                            nextSegId', List.revAppend (segs, accSegsRev))
              end
          val (finalLang, allSegs) = loopChunks (0, NONE, 0, [])
        in
          SpeechTranscript.fromSegmentsWithDuration {
            language = finalLang,
            durationSec = durSec,
            segments = allSegs
          }
        end
    end

  fun transcribeWithLimits (lim : SpeechLimits.t) (m : model) (opts : decode_options) (audio : Audio.t)
      : SpeechTranscript.t =
    let
      val () = validateDecodeOptions (lim, opts)
    in
      case tryBackends (m, opts, audio) of
        SOME tr => tr
      | NONE => transcribePure (lim, m, opts, audio)
    end

  fun transcribe (m : model) (opts : decode_options) (audio : Audio.t) : SpeechTranscript.t =
    transcribeWithLimits SpeechLimits.default m opts audio
end
