(* Multi-family pure Standard ML autoregressive LLM inference runtime loading
   GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2,
   Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE, built over
   `NnOps`, `NnAttention`, `NnBackend`, and `GgufQuant`.

   Implements: LLM_RUNTIME *)
structure LlmRuntime :> LLM_RUNTIME =
struct
  structure D = TensorDtype
  structure C = LlmConfig
  structure Q = GgufQuant

  type rope_tables = {
    invFreq : RealVector.vector,
    rotaryDim : int,
    layout : NnAttention.rope_layout,
    mscale : real
  }

  type model = {
    cfg : C.t,
    tok : NnTokenizer.t option,
    weights : Q.qtensor StringTable.table,
    ropeTables : rope_tables option
  }

  type gen_stats = {
    promptTokens : int,
    generatedTokens : int,
    totalTokens : int
  }

  fun r32 (x : real) : Real32.real = Real32.fromLarge IEEEReal.TO_NEAREST x

  (* ---- Path Validation & Safetensors Conversion Helpers ---- *)

  fun isSafeRelPath (p : string) : bool =
    if p = "" then false
    else if CharVector.exists (fn c => c = #"\000") p then false
    else if String.sub (p, 0) = #"/" orelse String.sub (p, 0) = #"\\" then false
    else if String.size p >= 2 andalso String.sub (p, 1) = #":" then false
    else
      let
        val segs = String.tokens (fn c => c = #"/" orelse c = #"\\") p
      in
        not (List.exists (fn s => s = "..") segs)
      end

  fun dynToQTensor (opName : string, dt : DynTensor.t) : Q.qtensor =
    let
      val shp = DynTensor.shape dt
    in
      case dt of
        DynTensor.F32 t => {qtype = Q.F32, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.F16 t => {qtype = Q.F16, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.BF16 t => {qtype = Q.BF16, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.F64 t => {qtype = Q.F64, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.I8 t => {qtype = Q.I8, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.I16 t => {qtype = Q.I16, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.I32 t => {qtype = Q.I32, shape = shp, bytes = Tensor.toCompactBytes t}
      | DynTensor.I64 t => {qtype = Q.I64, shape = shp, bytes = Tensor.toCompactBytes t}
      | _ => NnError.unsupportedError (opName,
               "unsupported Safetensors tensor dtype " ^ D.idName (DynTensor.dtypeId dt))
    end

  fun transpose2dQTensor (qt : Q.qtensor) : Q.qtensor =
    case (#qtype qt, #shape qt) of
      (Q.F32, [r, c]) =>
        let
          val t = Tensor.contiguous (Tensor.transpose2d (Q.dequantizeF32 qt))
        in
          {qtype = Q.F32, shape = [c, r], bytes = Tensor.toCompactBytes t}
        end
    | (Q.F16, [r, c]) =>
        let
          val t = Tensor.fromBytes D.f16 {shape = [r, c], order = Tensor.COrder, bytes = #bytes qt}
          val tt = Tensor.contiguous (Tensor.transpose2d t)
        in
          {qtype = Q.F16, shape = [c, r], bytes = Tensor.toCompactBytes tt}
        end
    | (Q.BF16, [r, c]) =>
        let
          val t = Tensor.fromBytes D.bf16 {shape = [r, c], order = Tensor.COrder, bytes = #bytes qt}
          val tt = Tensor.contiguous (Tensor.transpose2d t)
        in
          {qtype = Q.BF16, shape = [c, r], bytes = Tensor.toCompactBytes tt}
        end
    | (Q.F64, [r, c]) =>
        let
          val t = Tensor.contiguous (Tensor.transpose2d (Q.dequantizeF64 qt))
        in
          {qtype = Q.F64, shape = [c, r], bytes = Tensor.toCompactBytes t}
        end
    | _ => qt

  fun maybeTransposeGpt2Weight (cfg : C.t, name : string, qt : Q.qtensor) : Q.qtensor =
    if #arch cfg <> C.Gpt2 then qt
    else
      case #shape qt of
        [r, c] =>
          if String.isSuffix "c_attn.weight" name andalso r = #hiddenSize cfg andalso c <> #hiddenSize cfg then
            transpose2dQTensor qt
          else if String.isSuffix "c_fc.weight" name andalso r = #hiddenSize cfg andalso c = #intermediateSize cfg then
            transpose2dQTensor qt
          else if String.isSuffix "c_proj.weight" name andalso r = #intermediateSize cfg andalso c = #hiddenSize cfg then
            transpose2dQTensor qt
          else qt
      | _ => qt

  fun isStandardFullRope (cfg : C.t) : bool =
    (case #ropeScaling cfg of NnAttention.Standard => true | _ => false)
    andalso Real.== (#partialRotaryFactor cfg, 1.0)

  fun validateRuntimeConfig (opName : string, c : C.t) : unit =
    let
      val () =
        if #vocabSize c <= 0 then NnError.argError (opName, "vocabSize must be positive")
        else if #hiddenSize c <= 0 then NnError.argError (opName, "hiddenSize must be positive")
        else if #intermediateSize c <= 0 then NnError.argError (opName, "intermediateSize must be positive")
        else if #numLayers c <= 0 then NnError.argError (opName, "numLayers must be positive")
        else if #numHeads c <= 0 then NnError.argError (opName, "numHeads must be positive")
        else if #numKvHeads c <= 0 orelse #numHeads c mod #numKvHeads c <> 0 then
          NnError.argError (opName, "numHeads must be positive and divisible by numKvHeads")
        else if #headDim c <= 0 then NnError.argError (opName, "headDim must be positive")
        else if #maxPositionEmbeddings c <= 0 then
          NnError.argError (opName, "maxPositionEmbeddings must be positive")
        else if not (Real.isFinite (#rmsNormEps c)) orelse #rmsNormEps c <= 0.0 then
          NnError.argError (opName, "rmsNormEps must be finite and positive")
        else if not (Real.isFinite (#ropeTheta c))
                orelse (if #arch c = C.Gpt2 then #ropeTheta c <= 0.0 else #ropeTheta c <= 1.0) then
          NnError.argError (opName, "ropeTheta must be finite and > 1.0")
        else if not (Real.isFinite (#partialRotaryFactor c))
                orelse #partialRotaryFactor c <= 0.0 orelse #partialRotaryFactor c > 1.0 then
          NnError.argError (opName, "partialRotaryFactor must be in (0, 1]")
        else if not (Real.isFinite (#embedScale c)) orelse #embedScale c <= 0.0 then
          NnError.argError (opName, "embedScale must be finite and positive")
        else if not (Real.isFinite (#normOffset c)) then
          NnError.argError (opName, "normOffset must be finite")
        else ()
      val () =
        case #ropeScaling c of
          NnAttention.Standard => ()
        | NnAttention.LinearPI f =>
            if not (Real.isFinite f) orelse f <= 0.0 then
              NnError.argError (opName, "LinearPI factor must be finite and positive")
            else ()
        | NnAttention.NtkAware a =>
            if not (Real.isFinite a) orelse a <= 0.0 then
              NnError.argError (opName, "NtkAware alpha must be finite and positive")
            else ()
        | NnAttention.YaRN {factor, origMaxPos, betaFast, betaSlow, mscale} =>
            if not (Real.isFinite factor) orelse factor <= 0.0
               orelse origMaxPos <= 0
               orelse not (Real.isFinite betaFast) orelse betaFast <= 0.0
               orelse not (Real.isFinite betaSlow) orelse betaSlow <= 0.0
               orelse not (Real.isFinite mscale) orelse mscale <= 0.0 then
              NnError.argError (opName, "invalid YaRN scaling parameters")
            else ()
        | NnAttention.Llama3 {factor, lowFreqFactor, highFreqFactor, origMaxPos} =>
            if not (Real.isFinite factor) orelse factor <= 0.0
               orelse origMaxPos <= 0
               orelse not (Real.isFinite lowFreqFactor) orelse lowFreqFactor <= 0.0
               orelse not (Real.isFinite highFreqFactor) orelse highFreqFactor <= lowFreqFactor then
              NnError.argError (opName, "invalid Llama3 scaling parameters")
            else ()
      val () =
        case #slidingWindow c of
          NONE => ()
        | SOME w => if w <= 0 then NnError.argError (opName, "slidingWindow must be positive") else ()
      val () =
        case #slidingWindowEvery c of
          NONE => ()
        | SOME p => if p <= 0 then NnError.argError (opName, "slidingWindowEvery must be positive") else ()
      val () =
        case #attnLogitSoftcap c of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) orelse s <= 0.0 then
              NnError.argError (opName, "attnLogitSoftcap must be finite and positive")
            else ()
      val () =
        case #finalLogitSoftcap c of
          NONE => ()
        | SOME s =>
            if not (Real.isFinite s) orelse s <= 0.0 then
              NnError.argError (opName, "finalLogitSoftcap must be finite and positive")
            else ()
      val () =
        case #numExperts c of
          NONE => ()
        | SOME n => if n <= 0 then NnError.argError (opName, "numExperts must be positive") else ()
      val () =
        case (#numExpertsPerTok c, #numExperts c) of
          (NONE, _) => ()
        | (SOME k, NONE) => if k <= 0 then NnError.argError (opName, "numExpertsPerTok must be positive") else ()
        | (SOME k, SOME n) =>
            if k <= 0 orelse k > n then
              NnError.argError (opName, "numExpertsPerTok must be in [1, numExperts]")
            else ()
    in
      ()
    end

  fun buildRopeTablesOpt (cfg : C.t) : rope_tables option =
    if #arch cfg = C.Gpt2 orelse isStandardFullRope cfg orelse #headDim cfg < 2 then NONE
    else
      let
        val hd = #headDim cfg
        val maxEvenHd = (hd div 2) * 2
        val rotDim0 = Real.round (Real.fromInt hd * #partialRotaryFactor cfg)
        val rotDim = Int.min (maxEvenHd, Int.max (2, (rotDim0 div 2) * 2))
        val halfR = rotDim div 2
        val base = #ropeTheta cfg
        fun baseInvFreq (k, theta) =
          1.0 / Math.pow (theta, Real.fromInt (2 * k) / Real.fromInt rotDim)
        val (invFreq, mscale) =
          case #ropeScaling cfg of
            NnAttention.Standard =>
              (RealVector.tabulate (halfR, fn k => baseInvFreq (k, base)), 1.0)
          | NnAttention.LinearPI factor =>
              (RealVector.tabulate (halfR, fn k => baseInvFreq (k, base) / factor), 1.0)
          | NnAttention.NtkAware alpha =>
              let
                val scaledBase =
                  if rotDim > 2 then
                    base * Math.pow (alpha, Real.fromInt rotDim / Real.fromInt (rotDim - 2))
                  else base * alpha
              in
                (RealVector.tabulate (halfR, fn k => baseInvFreq (k, scaledBase)), 1.0)
              end
          | NnAttention.YaRN {factor, origMaxPos, betaFast, betaSlow, mscale} =>
              let
                val pi2 = 2.0 * Math.pi
                fun corrDim numRots =
                  Real.fromInt rotDim * Math.ln (Real.fromInt origMaxPos / (numRots * pi2))
                  / (2.0 * Math.ln base)
                val low = Real.max (0.0, Real.realFloor (corrDim betaFast))
                val high = Real.min (Real.fromInt (rotDim - 1), Real.realCeil (corrDim betaSlow))
                fun ramp k =
                  let val x = (Real.fromInt k - low) / Real.max (0.001, high - low)
                  in Real.min (1.0, Real.max (0.0, x)) end
                val vec =
                  RealVector.tabulate (halfR, fn k =>
                    let
                      val freq = baseInvFreq (k, base)
                      val r = 1.0 - ramp k
                    in
                      (freq / factor) * (1.0 - r) + freq * r
                    end)
              in
                (vec, mscale)
              end
          | NnAttention.Llama3 {factor, lowFreqFactor, highFreqFactor, origMaxPos} =>
              let
                val pi2 = 2.0 * Math.pi
                val lowWavelen = Real.fromInt origMaxPos / lowFreqFactor
                val highWavelen = Real.fromInt origMaxPos / highFreqFactor
                val vec =
                  RealVector.tabulate (halfR, fn k =>
                    let
                      val freq = baseInvFreq (k, base)
                      val wavelen = pi2 / freq
                    in
                      if wavelen < highWavelen then freq
                      else if wavelen > lowWavelen then freq / factor
                      else
                        let
                          val smooth =
                            (Real.fromInt origMaxPos / wavelen - lowFreqFactor)
                            / (highFreqFactor - lowFreqFactor)
                        in
                          (1.0 - smooth) * (freq / factor) + smooth * freq
                        end
                    end)
              in
                (vec, 1.0)
              end
      in
        SOME {
          invFreq = invFreq,
          rotaryDim = rotDim,
          layout = #ropeLayout cfg,
          mscale = mscale
        }
      end

  fun mkModel (opName : string, cfg : C.t, tokOpt : NnTokenizer.t option, tbl : Q.qtensor StringTable.table) : model =
    let
      val () = validateRuntimeConfig (opName, cfg)
    in
      {
        cfg = cfg,
        tok = tokOpt,
        weights = tbl,
        ropeTables = buildRopeTablesOpt cfg
      }
    end

  (* ---- Model Loaders ---- *)

  fun loadGguf (lim : NnLimits.limits) (path : string) : model =
    let
      val opName = "LlmRuntime.loadGguf"
      val src =
        ByteSource.fromFile path
        handle IO.Io e => NnError.ioError (opName, "cannot open '" ^ path ^ "': " ^ #name e)
      val hdr =
        Gguf.inspectSource lim src
        handle ex => (ByteSource.close src; raise ex)
      val cfg =
        C.fromGguf hdr
        handle ex => (ByteSource.close src; raise ex)
      val tokOpt =
        (if Option.isSome (Gguf.findMetadata hdr "tokenizer.ggml.model") then
           SOME (NnTokenizer.fromGguf lim hdr)
         else NONE)
        handle ex => (ByteSource.close src; raise ex)
      val tbl = StringTable.new (Int.max (16, List.length (#tensors hdr)))
      val () =
        (List.app (fn info =>
           let
             val qt = Gguf.decodeTensorQuant lim src hdr (#name info)
           in
             StringTable.insert (tbl, #name info, qt)
           end) (#tensors hdr))
        handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      mkModel (opName, cfg, tokOpt, tbl)
    end

  fun joinPath (dir : string, file : string) : string =
    if dir = "" orelse dir = "." then file
    else if String.sub (dir, String.size dir - 1) = #"/" then dir ^ file
    else dir ^ "/" ^ file

  fun fileExists (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ])
    handle OS.SysErr _ => false

  fun loadSafetensorsDir (lim : NnLimits.limits) (dir : string) : model =
    let
      val opName = "LlmRuntime.loadSafetensorsDir"
      val cfgPath = joinPath (dir, "config.json")
      val cfgText =
        FileIo.readTextBounded (IntInf.fromInt (#maxHeaderBytes lim), cfgPath)
        handle FileIo.FileTooLarge _ =>
                 NnError.limitError (opName, "config.json exceeds maxHeaderBytes")
             | IO.Io e =>
                 NnError.ioError (opName, "cannot read '" ^ cfgPath ^ "': " ^ #name e)
      val cfg = C.fromHfJson cfgText
      val tokPath = joinPath (dir, "tokenizer.json")
      val tokOpt =
        if fileExists tokPath then SOME (NnTokenizer.fromHfFile lim tokPath)
        else NONE

      val singlePath = joinPath (dir, "model.safetensors")
      val indexPath = joinPath (dir, "model.safetensors.index.json")
      val shardFiles =
        if fileExists singlePath then ["model.safetensors"]
        else if fileExists indexPath then
          let
            val idxText =
              FileIo.readTextBounded (IntInf.fromInt (#maxHeaderBytes lim), indexPath)
              handle FileIo.FileTooLarge _ =>
                       NnError.limitError (opName, "model.safetensors.index.json exceeds maxHeaderBytes")
                   | IO.Io e =>
                       NnError.ioError (opName, "cannot read index: " ^ #name e)
            val idxLim : JsonConfig.limits = {
              maxDepth = SOME (#maxMetadataDepth lim),
              maxStringBytes = SOME (#maxStringBytes lim),
              maxNumberBytes = SOME 128,
              maxArrayItems = SOME (#maxArrayLen lim),
              maxObjectMembers = SOME (#maxEntries lim),
              maxInputBytes = SOME (#maxHeaderBytes lim),
              maxPatchCopyNodes = SOME (#maxEntries lim)
            }
            val root =
              Json.parseWith (JsonConfig.withLimits idxLim JsonConfig.default) idxText
              handle JsonPos.JsonError err =>
                if #category err = JsonPos.Limit then
                  NnError.limitError (opName, "model.safetensors.index.json exceeded limits: " ^ #message err)
                else
                  NnError.formatError (opName, "malformed model.safetensors.index.json: " ^ #message err)
            val wmap =
              case Option.mapPartial Json.toObject (Json.getField ("weight_map", root)) of
                SOME ms => ms
              | NONE => NnError.formatError (opName, "index.json missing 'weight_map' object")
            val () =
              if List.length wmap > #maxEntries lim then
                NnError.limitError (opName, "index weight_map exceeds maxEntries")
              else ()
            val seen = StringTable.new 16
            val shardsAcc = ref []
            val () =
              List.app (fn (_, v) =>
                case Json.toStringVal v of
                  NONE => NnError.formatError (opName, "weight_map value must be a filename string")
                | SOME fname =>
                    if not (isSafeRelPath fname) then
                      NnError.formatError (opName, "unsafe shard path '" ^ fname ^ "' in index.json")
                    else if not (StringTable.member (seen, fname)) then
                      (StringTable.insert (seen, fname, ());
                       shardsAcc := fname :: !shardsAcc)
                    else ()) wmap
          in
            if null (!shardsAcc) then
              NnError.formatError (opName, "empty weight_map in index.json")
            else if List.length (!shardsAcc) > #maxEntries lim then
              NnError.limitError (opName, "shard count exceeds maxEntries")
            else List.rev (!shardsAcc)
          end
        else
          NnError.ioError (opName,
            "neither model.safetensors nor model.safetensors.index.json found in '" ^ dir ^ "'")

      val tbl = StringTable.new 64
      val tLim = NnLimits.toTensorLimits lim
      val totalEntries = ref 0
      val totalBytes = ref (IntInf.fromInt 0)
      val () =
        List.app (fn fname =>
          let
            val shardPath = joinPath (dir, fname)
            val {tensors, ...} =
              TensorSafetensors.readFile tLim shardPath
              handle TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
                       NnError.limitError (opName, message)
                   | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
                       NnError.unsupportedError (opName, message)
                   | TensorError.TensorError {message, ...} =>
                       NnError.formatError (opName, message)
                   | IO.Io e =>
                       NnError.ioError (opName, "cannot read '" ^ shardPath ^ "': " ^ #name e)
          in
            List.app (fn (name, dt) =>
              (totalEntries := !totalEntries + 1;
               if !totalEntries > #maxEntries lim then
                 NnError.limitError (opName, "total Safetensors entries exceed maxEntries")
               else
                 let
                   val qt = maybeTransposeGpt2Weight (cfg, name, dynToQTensor (opName, dt))
                   val nextBytes = IntInf.+ (!totalBytes, IntInf.fromInt (Word8Vector.length (#bytes qt)))
                 in
                   if IntInf.> (nextBytes, #maxTensorBytes lim) then
                     NnError.limitError (opName, "total Safetensors tensor bytes exceed maxTensorBytes")
                   else
                     (totalBytes := nextBytes;
                      StringTable.insert (tbl, name, qt))
                 end)) tensors
          end) shardFiles
    in
      mkModel (opName, cfg, tokOpt, tbl)
    end

  fun fromWeightMap (cfg : C.t) (tokOpt : NnTokenizer.t option) (ws : (string * Q.qtensor) list) : model =
    let
      val opName = "LlmRuntime.fromWeightMap"
      val tbl = StringTable.new (Int.max (16, List.length ws))
      val () =
        List.app (fn (name, qt) =>
          if StringTable.member (tbl, name) then
            NnError.argError (opName, "duplicate weight name '" ^ name ^ "'")
          else
            StringTable.insert (tbl, name, qt)) ws
    in
      mkModel (opName, cfg, tokOpt, tbl)
    end

  fun config (m : model) : C.t = #cfg m
  fun tokenizer (m : model) : NnTokenizer.t option = #tok m

  fun newKvCache (kvDt : LlmKvCache.kv_dtype) (maxSeq : int) (m : model) : LlmKvCache.t =
    let
      val c = #cfg m
    in
      LlmKvCache.create {
        numLayers = #numLayers c,
        numKvHeads = #numKvHeads c,
        headDim = #headDim c,
        maxSeqLen = maxSeq,
        kvDtype = kvDt
      }
    end

  (* ---- Weight Lookup & Kernel Dispatch over NnOps / GgufQuant ---- *)

  fun findWeight (m : model, names : string list) : Q.qtensor option =
    case names of
      [] => NONE
    | n :: rest =>
        (case StringTable.find (#weights m, n) of
           SOME w => SOME w
         | NONE => findWeight (m, rest))

  fun reqWeight (opName : string, m : model, names : string list) : Q.qtensor =
    case findWeight (m, names) of
      SOME w => w
    | NONE =>
        NnError.paramError (opName,
          "missing weight tensor (tried: " ^ String.concatWith ", " names ^ ")")

  fun findF32Tensor (m : model, names : string list) : Tensor.f32 option =
    Option.map Q.dequantizeF32 (findWeight (m, names))

  fun reqF32Tensor (opName : string, m : model, names : string list) : Tensor.f32 =
    Q.dequantizeF32 (reqWeight (opName, m, names))

  fun linearF32 (w : Q.qtensor, bOpt : Tensor.f32 option, x : Tensor.f32) : Tensor.f32 =
    case #qtype w of
      Q.F32 => NnOps.linear {weight = Q.dequantizeF32 w, bias = bOpt} x
    | _ =>
        let
          val y = Q.matMul (w, x)
        in
          case bOpt of
            NONE => y
          | SOME b => Tensor.add (y, b)
        end

  fun applyNorm (cfg : C.t, m : model, names : string list, biasNames : string list, x : Tensor.f32) : Tensor.f32 =
    let
      val opName = "LlmRuntime.applyNorm"
      val w = reqF32Tensor (opName, m, names)
    in
      case #arch cfg of
        C.Gpt2 =>
          let val bOpt = findF32Tensor (m, biasNames)
          in NnOps.layerNorm {eps = #rmsNormEps cfg, weight = SOME w, bias = bOpt} x end
      | C.GptNeoX =>
          let val bOpt = findF32Tensor (m, biasNames)
          in NnOps.layerNorm {eps = #rmsNormEps cfg, weight = SOME w, bias = bOpt} x end
      | _ =>
          let
            val effW =
              if Real.== (#normOffset cfg, 0.0) then w
              else Tensor.add (w, Tensor.fullLike (w, r32 (#normOffset cfg)))
          in
            NnOps.rmsNorm {eps = #rmsNormEps cfg, weight = SOME effW} x
          end
    end

  fun applyScaledRopeHeadFirst (rt : rope_tables, posOffset : int, seqLen : int, x : Tensor.f32) : Tensor.f32 =
    let
      val shp = Tensor.shape x
      val (nh, _, hd) =
        case shp of
          [h, s, d] => (h, s, d)
        | _ => NnError.shapeError ("LlmRuntime.applyRope", "expected [numHeads, seqLen, headDim]")
      val rotDim = #rotaryDim rt
      val halfR = rotDim div 2
      val invFreq = #invFreq rt
      val mscale = #mscale rt
      val xv = Tensor.toRealVector (Tensor.cast D.f64 x)
      val outArr = RealArray.tabulate (nh * seqLen * hd, fn i => RealVector.sub (xv, i))
      fun loop (h, t) =
        if h >= nh then ()
        else if t >= seqLen then loop (h + 1, 0)
        else
          let
            val pos = Real.fromInt (posOffset + t)
            val base = (h * seqLen + t) * hd
            fun rotPair k =
              if k >= halfR then ()
              else
                let
                  val theta = pos * RealVector.sub (invFreq, k)
                  val c = Math.cos theta * mscale
                  val s = Math.sin theta * mscale
                  val (i0, i1) =
                    case #layout rt of
                      NnAttention.Interleaved => (base + 2 * k, base + 2 * k + 1)
                    | NnAttention.SplitHalf => (base + k, base + k + halfR)
                  val x0 = RealArray.sub (outArr, i0)
                  val x1 = RealArray.sub (outArr, i1)
                in
                  RealArray.update (outArr, i0, x0 * c - x1 * s);
                  RealArray.update (outArr, i1, x0 * s + x1 * c);
                  rotPair (k + 1)
                end
          in
            rotPair 0;
            loop (h, t + 1)
          end
      val () = loop (0, 0)
    in
      Tensor.cast D.f32 (Tensor.fromRealVector (shp, RealArray.vector outArr))
    end

  fun applyRopeHeadFirst (cfg : C.t, m : model, posOffset : int, seqLen : int, x : Tensor.f32) : Tensor.f32 =
    if #arch cfg = C.Gpt2 then x
    else
      case #ropeTables m of
        NONE =>
          NnOps.rotaryEmbedding {
            theta = #ropeTheta cfg,
            positionOffset = posOffset,
            interleaved = (#ropeLayout cfg = NnAttention.Interleaved)
          } x
      | SOME rt => applyScaledRopeHeadFirst (rt, posOffset, seqLen, x)

  (* ---- Attention (QKV Split, RoPE, KV-Cache, NnOps.scaledDotProductAttention) ---- *)

  fun toHeadFirst (t : Tensor.f32, seqLen : int, numHeads : int, headDim : int) : Tensor.f32 =
    Tensor.contiguous
      (Tensor.permute (Tensor.reshape (t, [seqLen, numHeads, headDim]), [1, 0, 2]))

  fun splitQkvHeadFirst (cfg : C.t, m : model, layerIdx : int, normX : Tensor.f32, seqLen : int)
    : Tensor.f32 * Tensor.f32 * Tensor.f32 =
    let
      val opName = "LlmRuntime.splitQkv"
      val iStr = Int.toString layerIdx
      val nh = #numHeads cfg
      val nkv = #numKvHeads cfg
      val hd = #headDim cfg
      val qDim = nh * hd
      val kvDim = nkv * hd
      val qOpt = findWeight (m, [
        "blk." ^ iStr ^ ".attn_q.weight",
        "model.layers." ^ iStr ^ ".self_attn.q_proj.weight"
      ])
    in
      case qOpt of
        SOME qW =>
          let
            val kW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".attn_k.weight",
              "model.layers." ^ iStr ^ ".self_attn.k_proj.weight"
            ])
            val vW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".attn_v.weight",
              "model.layers." ^ iStr ^ ".self_attn.v_proj.weight"
            ])
            val qb = findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_q.bias",
              "model.layers." ^ iStr ^ ".self_attn.q_proj.bias"
            ])
            val kb = findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_k.bias",
              "model.layers." ^ iStr ^ ".self_attn.k_proj.bias"
            ])
            val vb = findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_v.bias",
              "model.layers." ^ iStr ^ ".self_attn.v_proj.bias"
            ])
          in
            (toHeadFirst (linearF32 (qW, qb, normX), seqLen, nh, hd),
             toHeadFirst (linearF32 (kW, kb, normX), seqLen, nkv, hd),
             toHeadFirst (linearF32 (vW, vb, normX), seqLen, nkv, hd))
          end
      | NONE =>
          let
            val neoxKey = "gpt_neox.layers." ^ iStr ^ ".attention.query_key_value.weight"
            val isHfNeox = Option.isSome (findWeight (m, [neoxKey]))
            val qkvW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".attn_qkv.weight",
              "model.layers." ^ iStr ^ ".self_attn.qkv_proj.weight",
              "transformer.h." ^ iStr ^ ".attn.c_attn.weight",
              neoxKey
            ])
            val qkvB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_qkv.bias",
              "model.layers." ^ iStr ^ ".self_attn.qkv_proj.bias",
              "transformer.h." ^ iStr ^ ".attn.c_attn.bias",
              "gpt_neox.layers." ^ iStr ^ ".attention.query_key_value.bias"
            ])
            val qkv = linearF32 (qkvW, qkvB, normX)
          in
            if isHfNeox andalso qDim = kvDim then
              let
                val qkv4 = Tensor.reshape (qkv, [seqLen, nh, 3, hd])
              in
                case Tensor.split {axis = 2, sizes = [1, 1, 1]} qkv4 of
                  [q4, k4, v4] =>
                    (toHeadFirst (q4, seqLen, nh, hd),
                     toHeadFirst (k4, seqLen, nkv, hd),
                     toHeadFirst (v4, seqLen, nkv, hd))
                | _ => NnError.shapeError (opName, "unexpected NeoX QKV split arity")
              end
            else
              case Tensor.split {axis = 1, sizes = [qDim, kvDim, kvDim]} qkv of
                [q2, k2, v2] =>
                  (toHeadFirst (q2, seqLen, nh, hd),
                   toHeadFirst (k2, seqLen, nkv, hd),
                   toHeadFirst (v2, seqLen, nkv, hd))
              | _ => NnError.shapeError (opName, "unexpected QKV split arity")
          end
    end

  fun buildAttnMask (seqLen : int, totalLen : int, posOffset : int,
                     causal : bool, winOpt : int option) : Tensor.f32 =
    let
      val negInf32 = Real32.negInf
      val zero32 = r32 0.0
    in
      Tensor.tabulate D.f32 ([1, seqLen, totalLen], fn [_, qi, kj] =>
        let
          val qPos = posOffset + qi
          val okC = (not causal) orelse (kj <= qPos)
          val okW =
            case winOpt of
              NONE => true
            | SOME w => kj >= qPos - w + 1
        in
          if okC andalso okW then zero32 else negInf32
        end
        | _ => zero32)
    end

  fun repeatKvHeads (t : Tensor.f32, nkv : int, groupSize : int, totalLen : int, hd : int) : Tensor.f32 =
    if groupSize = 1 then t
    else
      let
        val tExp = Tensor.unsqueeze (t, 1)
        val tBroad = Tensor.broadcastTo (tExp, [nkv, groupSize, totalLen, hd])
      in
        Tensor.reshape (tBroad, [nkv * groupSize, totalLen, hd])
      end

  fun runAttention (cfg : C.t, m : model, layerIdx : int, normX : Tensor.f32,
                    seqLen : int, posOffset : int, kv : LlmKvCache.t) : Tensor.f32 * LlmKvCache.t =
    let
      val opName = "LlmRuntime.runAttention"
      val iStr = Int.toString layerIdx
      val nh = #numHeads cfg
      val nkv = #numKvHeads cfg
      val hd = #headDim cfg
      val (qHF, kHF, vHF) = splitQkvHeadFirst (cfg, m, layerIdx, normX, seqLen)

      val qRot = applyRopeHeadFirst (cfg, m, posOffset, seqLen, qHF)
      val kRot = applyRopeHeadFirst (cfg, m, posOffset, seqLen, kHF)

      val kv' = LlmKvCache.append layerIdx (kRot, vHF) kv
      val (kAllT, vAllT) = LlmKvCache.getLayer layerIdx kv'
      val totalLen = posOffset + seqLen
      val () =
        case Tensor.shape kAllT of
          [_, kLen, _] =>
            if kLen <> totalLen then
              NnError.argError (opName,
                "inconsistent KV cache length at layer " ^ iStr
                ^ ": expected " ^ Int.toString totalLen ^ ", got " ^ Int.toString kLen)
            else ()
        | _ => NnError.shapeError (opName, "unexpected cached K shape")

      val winOpt =
        case #slidingWindowEvery cfg of
          NONE => #slidingWindow cfg
        | SOME period => if layerIdx mod period = 0 then #slidingWindow cfg else NONE

      val attnOutHF =
        case #attnLogitSoftcap cfg of
          NONE =>
            let
              val maskOpt =
                case winOpt of
                  NONE => NONE
                | SOME w =>
                    if posOffset + seqLen <= w then NONE
                    else SOME (buildAttnMask (seqLen, totalLen, posOffset, false, SOME w))
            in
              NnOps.scaledDotProductAttention {scale = NONE, mask = maskOpt, causal = true}
                (qRot, kAllT, vAllT)
            end
        | SOME cap =>
            let
              val groupSize = nh div nkv
              val kRep = repeatKvHeads (kAllT, nkv, groupSize, totalLen, hd)
              val vRep = repeatKvHeads (vAllT, nkv, groupSize, totalLen, hd)
              val scaleS = Tensor.scalar D.f32 (r32 (1.0 / Math.sqrt (Real.fromInt hd)))
              val rawScores = Tensor.mul (Blas.bmm (qRot, Tensor.permute (kRep, [0, 2, 1])), scaleS)
              val capS = Tensor.scalar D.f32 (r32 cap)
              val cappedScores = Tensor.mul (capS, Tensor.tanh (Tensor.div (rawScores, capS)))
              val mask = buildAttnMask (seqLen, totalLen, posOffset, true, winOpt)
              val probs = NnOps.softmax {axis = ~1} (Tensor.add (cappedScores, mask))
            in
              Blas.bmm (probs, vRep)
            end

      val attnCtx = Tensor.reshape (Tensor.permute (attnOutHF, [1, 0, 2]), [seqLen, nh * hd])
      val oW = reqWeight (opName, m, [
        "blk." ^ iStr ^ ".attn_output.weight",
        "model.layers." ^ iStr ^ ".self_attn.o_proj.weight",
        "transformer.h." ^ iStr ^ ".attn.c_proj.weight",
        "gpt_neox.layers." ^ iStr ^ ".attention.dense.weight"
      ])
      val oB = findF32Tensor (m, [
        "blk." ^ iStr ^ ".attn_output.bias",
        "model.layers." ^ iStr ^ ".self_attn.o_proj.bias",
        "transformer.h." ^ iStr ^ ".attn.c_proj.bias",
        "gpt_neox.layers." ^ iStr ^ ".attention.dense.bias"
      ])
    in
      (linearF32 (oW, oB, attnCtx), kv')
    end

  (* ---- MLP & Mixture-of-Experts over NnOps ---- *)

  fun runGatedMlpWithWeights (gateW : Q.qtensor, gateB : Tensor.f32 option,
                              upW : Q.qtensor, upB : Tensor.f32 option,
                              downW : Q.qtensor, downB : Tensor.f32 option,
                              useGelu : bool, x : Tensor.f32) : Tensor.f32 =
    let
      val g = linearF32 (gateW, gateB, x)
      val u = linearF32 (upW, upB, x)
      val act = if useGelu then NnOps.gelu {approximate = true} g else NnOps.silu g
      val h = Tensor.mul (act, u)
    in
      linearF32 (downW, downB, h)
    end

  fun runDenseMlp (cfg : C.t, m : model, layerIdx : int, x : Tensor.f32) : Tensor.f32 =
    let
      val opName = "LlmRuntime.runDenseMlp"
      val iStr = Int.toString layerIdx
    in
      case #arch cfg of
        C.Gpt2 =>
          let
            val fcW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_up.weight",
              "transformer.h." ^ iStr ^ ".mlp.c_fc.weight"
            ])
            val fcB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_up.bias",
              "transformer.h." ^ iStr ^ ".mlp.c_fc.bias"
            ])
            val projW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down.weight",
              "transformer.h." ^ iStr ^ ".mlp.c_proj.weight"
            ])
            val projB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "transformer.h." ^ iStr ^ ".mlp.c_proj.bias"
            ])
            val h1 = NnOps.gelu {approximate = true} (linearF32 (fcW, fcB, x))
          in
            linearF32 (projW, projB, h1)
          end
      | C.GptNeoX =>
          let
            val fcW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_up.weight",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_h_to_4h.weight"
            ])
            val fcB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_up.bias",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_h_to_4h.bias"
            ])
            val projW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down.weight",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_4h_to_h.weight"
            ])
            val projB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_4h_to_h.bias"
            ])
            val h1 = NnOps.gelu {approximate = true} (linearF32 (fcW, fcB, x))
          in
            linearF32 (projW, projB, h1)
          end
      | _ =>
          let
            val useGelu = (#arch cfg = C.Gemma orelse #arch cfg = C.Gemma2)
            val downW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down.weight",
              "model.layers." ^ iStr ^ ".mlp.down_proj.weight"
            ])
            val downB = findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "model.layers." ^ iStr ^ ".mlp.down_proj.bias"
            ])
            val gateWOpt = findWeight (m, [
              "blk." ^ iStr ^ ".ffn_gate.weight",
              "model.layers." ^ iStr ^ ".mlp.gate_proj.weight"
            ])
          in
            case gateWOpt of
              SOME gateW =>
                let
                  val upW = reqWeight (opName, m, [
                    "blk." ^ iStr ^ ".ffn_up.weight",
                    "model.layers." ^ iStr ^ ".mlp.up_proj.weight"
                  ])
                  val gateB = findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_gate.bias",
                    "model.layers." ^ iStr ^ ".mlp.gate_proj.bias"
                  ])
                  val upB = findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_up.bias",
                    "model.layers." ^ iStr ^ ".mlp.up_proj.bias"
                  ])
                in
                  runGatedMlpWithWeights (gateW, gateB, upW, upB, downW, downB, useGelu, x)
                end
            | NONE =>
                let
                  val gateUpW = reqWeight (opName, m, [
                    "blk." ^ iStr ^ ".ffn_up.weight",
                    "model.layers." ^ iStr ^ ".mlp.gate_up_proj.weight"
                  ])
                  val gateUpB = findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_up.bias",
                    "model.layers." ^ iStr ^ ".mlp.gate_up_proj.bias"
                  ])
                  val gu = linearF32 (gateUpW, gateUpB, x)
                  val inter = #intermediateSize cfg
                in
                  case Tensor.split {axis = 1, sizes = [inter, inter]} gu of
                    [g, u] =>
                      linearF32 (downW, downB, Tensor.mul (NnOps.silu g, u))
                  | _ => NnError.shapeError (opName, "unexpected gate_up_proj split arity")
                end
          end
    end

  fun sliceExpertFrom3d (opName : string, qt : Q.qtensor, expIdx : int, nExperts : int) : Q.qtensor =
    case #shape qt of
      [e, r, c] =>
        if e <> nExperts then NnError.shapeError (opName, "3-D expert count mismatch")
        else if expIdx < 0 orelse expIdx >= e then
          NnError.argError (opName, "expert index out of range")
        else
          let
            val rb = Q.rowBytes (#qtype qt) c
            val sliceBytesInf = IntInf.* (IntInf.fromInt r, IntInf.fromInt rb)
            val offInf = IntInf.* (IntInf.fromInt expIdx, sliceBytesInf)
            val totalLenInf = IntInf.fromInt (Word8Vector.length (#bytes qt))
            val () =
              if IntInf.< (sliceBytesInf, IntInf.fromInt 0)
                 orelse IntInf.> (IntInf.+ (offInf, sliceBytesInf), totalLenInf) then
                NnError.formatError (opName, "3-D stacked expert weight payload truncated")
              else ()
            val sliceBytes = IntInf.toInt sliceBytesInf
            val off = IntInf.toInt offInf
            val sl = Word8VectorSlice.vector (Word8VectorSlice.slice (#bytes qt, off, SOME sliceBytes))
          in
            {qtype = #qtype qt, shape = [r, c], bytes = sl}
          end
    | _ => NnError.shapeError (opName, "expected 3-D stacked expert tensor [nExperts, out, in]")

  fun runMoeMlp (cfg : C.t, m : model, layerIdx : int, x : Tensor.f32, seqLen : int) : Tensor.f32 =
    let
      val opName = "LlmRuntime.runMoeMlp"
      val iStr = Int.toString layerIdx
      val nExperts = Option.getOpt (#numExperts cfg, 1)
      val topK = Option.getOpt (#numExpertsPerTok cfg, 1)
      val hidden = #hiddenSize cfg
      val routerW = reqWeight (opName, m, [
        "blk." ^ iStr ^ ".ffn_gate_inp.weight",
        "model.layers." ^ iStr ^ ".block_sparse_moe.gate.weight",
        "model.layers." ^ iStr ^ ".mlp.gate.weight"
      ])
      val routerProbs = NnOps.softmax {axis = ~1} (linearF32 (routerW, NONE, x))
      val probsVec = Tensor.toRealVector (Tensor.cast D.f64 routerProbs)

      fun getExpertWeights e =
        let
          val eStr = Int.toString e
          val gW =
            case findWeight (m, [
              "blk." ^ iStr ^ ".ffn_gate." ^ eStr ^ ".weight",
              "model.layers." ^ iStr ^ ".block_sparse_moe.experts." ^ eStr ^ ".w1.weight",
              "model.layers." ^ iStr ^ ".mlp.experts." ^ eStr ^ ".gate_proj.weight"
            ]) of
              SOME w => w
            | NONE =>
                sliceExpertFrom3d (opName,
                  reqWeight (opName, m, ["blk." ^ iStr ^ ".ffn_gate_exps.weight"]), e, nExperts)
          val uW =
            case findWeight (m, [
              "blk." ^ iStr ^ ".ffn_up." ^ eStr ^ ".weight",
              "model.layers." ^ iStr ^ ".block_sparse_moe.experts." ^ eStr ^ ".w3.weight",
              "model.layers." ^ iStr ^ ".mlp.experts." ^ eStr ^ ".up_proj.weight"
            ]) of
              SOME w => w
            | NONE =>
                sliceExpertFrom3d (opName,
                  reqWeight (opName, m, ["blk." ^ iStr ^ ".ffn_up_exps.weight"]), e, nExperts)
          val dW =
            case findWeight (m, [
              "blk." ^ iStr ^ ".ffn_down." ^ eStr ^ ".weight",
              "model.layers." ^ iStr ^ ".block_sparse_moe.experts." ^ eStr ^ ".w2.weight",
              "model.layers." ^ iStr ^ ".mlp.experts." ^ eStr ^ ".down_proj.weight"
            ]) of
              SOME w => w
            | NONE =>
                sliceExpertFrom3d (opName,
                  reqWeight (opName, m, ["blk." ^ iStr ^ ".ffn_down_exps.weight"]), e, nExperts)
        in
          (gW, uW, dW)
        end

      fun cmpProbDesc ((e1 : int, a : real), (e2 : int, b : real)) : order =
        case (Real.isNan a, Real.isNan b) of
          (true, true) => Int.compare (e1, e2)
        | (true, false) => GREATER
        | (false, true) => LESS
        | (false, false) =>
            (case Real.compare (b, a) of
               EQUAL => Int.compare (e1, e2)
             | ord => ord)

      val tokRows =
        List.tabulate (seqLen, fn t =>
          let
            val rBase = t * nExperts
            val probsT = List.tabulate (nExperts, fn e => (e, RealVector.sub (probsVec, rBase + e)))
            val sorted = ListSort.sort cmpProbDesc probsT
            val chosen0 = List.take (sorted, Int.min (topK, nExperts))
            val chosen =
              if not (#normTopkProb cfg) then chosen0
              else
                let val s = List.foldl (fn ((_, w), a) => a + w) 0.0 chosen0
                in List.map (fn (e, w) => (e, if s > 0.0 then w / s else w)) chosen0 end
            val xTok = Tensor.unsqueeze (Tensor.slice (x, [Tensor.Idx t, Tensor.All]), 0)
            fun addExp ((e, weight), accT) =
              let
                val (gW, uW, dW) = getExpertWeights e
                val eOut = runGatedMlpWithWeights (gW, NONE, uW, NONE, dW, NONE, false, xTok)
                val scaled = Tensor.mul (eOut, Tensor.scalar D.f32 (r32 weight))
              in
                Tensor.add (accT, scaled)
              end
          in
            List.foldl addExp (Tensor.zeros D.f32 [1, hidden]) chosen
          end)
      val moeOut = Tensor.concat {axis = 0} tokRows
    in
      case findWeight (m, [
        "blk." ^ iStr ^ ".ffn_gate_shexp.weight",
        "model.layers." ^ iStr ^ ".mlp.shared_expert.gate_proj.weight"
      ]) of
        NONE => moeOut
      | SOME shGateW =>
          let
            val shUpW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_up_shexp.weight",
              "model.layers." ^ iStr ^ ".mlp.shared_expert.up_proj.weight"
            ])
            val shDownW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down_shexp.weight",
              "model.layers." ^ iStr ^ ".mlp.shared_expert.down_proj.weight"
            ])
            val shOut = runGatedMlpWithWeights (shGateW, NONE, shUpW, NONE, shDownW, NONE, false, x)
            val shScaled =
              case findWeight (m, [
                "blk." ^ iStr ^ ".ffn_gate_inp_shexp.weight",
                "model.layers." ^ iStr ^ ".mlp.shared_expert_gate.weight"
              ]) of
                NONE => shOut
              | SOME shGateInpW =>
                  let val gate = NnOps.sigmoid (linearF32 (shGateInpW, NONE, x))
                  in Tensor.mul (gate, shOut) end
          in
            Tensor.add (moeOut, shScaled)
          end
    end

  fun runMlp (cfg : C.t, m : model, layerIdx : int, x : Tensor.f32, seqLen : int) : Tensor.f32 =
    case #numExperts cfg of
      SOME n => if n > 1 then runMoeMlp (cfg, m, layerIdx, x, seqLen) else runDenseMlp (cfg, m, layerIdx, x)
    | NONE => runDenseMlp (cfg, m, layerIdx, x)

  (* ---- Token & Position Embedding ---- *)

  fun lookupRows (opName : string, qt : Q.qtensor, indices : int list,
                  vocabBound : int, hidden : int, errKind : string) : Tensor.f32 =
    let
      val (rowsAvail, colsAvail) =
        case #shape qt of
          [r, c] => (r, c)
        | _ => NnError.shapeError (opName, "expected 2-D embedding table [rows, hidden]")
      val () =
        if colsAvail <> hidden then
          NnError.shapeError (opName,
            "embedding hidden dim mismatch: expected " ^ Int.toString hidden
            ^ ", got " ^ Int.toString colsAvail)
        else ()
      val effectiveBound = Int.min (vocabBound, rowsAvail)
      val () =
        List.app (fn idx =>
          if idx < 0 orelse idx >= effectiveBound then
            if errKind = "limit" then
              NnError.limitError (opName, "position " ^ Int.toString idx ^ " exceeds maxPositionEmbeddings")
            else
              NnError.argError (opName,
                "token ID " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString effectiveBound ^ ")")
          else ()) indices
      val seqLen = List.length indices
    in
      case #qtype qt of
        Q.F32 =>
          let
            val idxT = Tensor.fromList D.i64 ([seqLen], List.map Int64.fromInt indices)
          in
            NnOps.embedding {paddingIdx = NONE} (Q.dequantizeF32 qt, idxT)
          end
      | _ =>
          let
            val rb = Q.rowBytes (#qtype qt) hidden
            val rows =
              List.map (fn idx =>
                Tensor.unsqueeze (Q.dequantizeRowF32 (#qtype qt) (#bytes qt, idx * rb, hidden), 0))
                indices
          in
            Tensor.concat {axis = 0} rows
          end
    end

  fun embedTokens (cfg : C.t, m : model, tokenIds : int list, posOffset : int) : Tensor.f32 =
    let
      val opName = "LlmRuntime.embedTokens"
      val embW = reqWeight (opName, m, [
        "token_embd.weight",
        "model.embed_tokens.weight",
        "transformer.wte.weight",
        "gpt_neox.embed_in.weight"
      ])
      val seqLen = List.length tokenIds
      val hidden = #hiddenSize cfg
      val emb0 = lookupRows (opName, embW, tokenIds, #vocabSize cfg, hidden, "arg")
      val emb =
        if Real.== (#embedScale cfg, 1.0) then emb0
        else Tensor.mul (emb0, Tensor.scalar D.f32 (r32 (#embedScale cfg)))
      val posOpt =
        if #arch cfg = C.Gpt2 then
          findWeight (m, ["position_embd.weight", "transformer.wpe.weight"])
        else NONE
    in
      case posOpt of
        NONE => emb
      | SOME pw =>
          let
            val posIds = List.tabulate (seqLen, fn t => posOffset + t)
            val posEmb = lookupRows (opName, pw, posIds, #maxPositionEmbeddings cfg, hidden, "limit")
          in
            Tensor.add (emb, posEmb)
          end
    end

  (* ---- Full Forward Pass ---- *)

  fun forward (m : model, kv : LlmKvCache.t, tokenIds : int list) : Tensor.f32 * LlmKvCache.t =
    let
      val opName = "LlmRuntime.forward"
      val cfg = #cfg m
      val seqLen = List.length tokenIds
      val () =
        if seqLen = 0 then NnError.argError (opName, "tokenIds must be non-empty")
        else if LlmKvCache.numLayers kv <> #numLayers cfg
                orelse LlmKvCache.numKvHeads kv <> #numKvHeads cfg
                orelse LlmKvCache.headDim kv <> #headDim cfg then
          NnError.shapeError (opName, "KV cache dimensions do not match model config")
        else ()
      val posOffset = LlmKvCache.seqLen kv
      val () =
        if seqLen > #maxPositionEmbeddings cfg - posOffset then
          NnError.limitError (opName,
            "context length " ^ IntInf.toString (IntInf.+ (IntInf.fromInt posOffset, IntInf.fromInt seqLen))
            ^ " exceeds maxPositionEmbeddings " ^ Int.toString (#maxPositionEmbeddings cfg))
        else if seqLen > LlmKvCache.maxSeqLen kv - posOffset then
          NnError.limitError (opName,
            "context length " ^ IntInf.toString (IntInf.+ (IntInf.fromInt posOffset, IntInf.fromInt seqLen))
            ^ " exceeds KV cache maxSeqLen " ^ Int.toString (LlmKvCache.maxSeqLen kv))
        else ()

      val x0 = embedTokens (cfg, m, tokenIds, posOffset)
      val nLayers = #numLayers cfg

      fun runLayers (l, h, kvCur) =
        if l >= nLayers then (h, kvCur)
        else
          let
            val lStr = Int.toString l
            val attnNorm =
              applyNorm (cfg, m,
                ["blk." ^ lStr ^ ".attn_norm.weight",
                 "model.layers." ^ lStr ^ ".input_layernorm.weight",
                 "transformer.h." ^ lStr ^ ".ln_1.weight",
                 "gpt_neox.layers." ^ lStr ^ ".input_layernorm.weight"],
                ["blk." ^ lStr ^ ".attn_norm.bias",
                 "model.layers." ^ lStr ^ ".input_layernorm.bias",
                 "transformer.h." ^ lStr ^ ".ln_1.bias",
                 "gpt_neox.layers." ^ lStr ^ ".input_layernorm.bias"],
                h)
            val (attnOut0, kvNext) = runAttention (cfg, m, l, attnNorm, seqLen, posOffset, kvCur)
          in
            if #parallelResidual cfg then
              let
                val ffnNorm =
                  applyNorm (cfg, m,
                    ["blk." ^ lStr ^ ".ffn_norm.weight",
                     "gpt_neox.layers." ^ lStr ^ ".post_attention_layernorm.weight"],
                    ["blk." ^ lStr ^ ".ffn_norm.bias",
                     "gpt_neox.layers." ^ lStr ^ ".post_attention_layernorm.bias"],
                    h)
                val mlpOut = runMlp (cfg, m, l, ffnNorm, seqLen)
                val hNext = Tensor.add (h, Tensor.add (attnOut0, mlpOut))
              in
                runLayers (l + 1, hNext, kvNext)
              end
            else if #hasPrePostNorm cfg then
              let
                val attnOut =
                  applyNorm (cfg, m,
                    ["blk." ^ lStr ^ ".post_attention_norm.weight",
                     "model.layers." ^ lStr ^ ".post_attention_layernorm.weight"],
                    [],
                    attnOut0)
                val h1 = Tensor.add (h, attnOut)
                val ffnNorm =
                  applyNorm (cfg, m,
                    ["blk." ^ lStr ^ ".ffn_norm.weight",
                     "model.layers." ^ lStr ^ ".pre_feedforward_layernorm.weight"],
                    [],
                    h1)
                val mlpOut0 = runMlp (cfg, m, l, ffnNorm, seqLen)
                val mlpOut =
                  applyNorm (cfg, m,
                    ["blk." ^ lStr ^ ".post_ffw_norm.weight",
                     "model.layers." ^ lStr ^ ".post_feedforward_layernorm.weight"],
                    [],
                    mlpOut0)
                val h2 = Tensor.add (h1, mlpOut)
              in
                runLayers (l + 1, h2, kvNext)
              end
            else
              let
                val h1 = Tensor.add (h, attnOut0)
                val ffnNorm =
                  applyNorm (cfg, m,
                    ["blk." ^ lStr ^ ".ffn_norm.weight",
                     "model.layers." ^ lStr ^ ".post_attention_layernorm.weight",
                     "transformer.h." ^ lStr ^ ".ln_2.weight"],
                    ["blk." ^ lStr ^ ".ffn_norm.bias",
                     "model.layers." ^ lStr ^ ".post_attention_layernorm.bias",
                     "transformer.h." ^ lStr ^ ".ln_2.bias"],
                    h1)
                val mlpOut = runMlp (cfg, m, l, ffnNorm, seqLen)
                val h2 = Tensor.add (h1, mlpOut)
              in
                runLayers (l + 1, h2, kvNext)
              end
          end

      val (hFinal, kvFinal) = runLayers (0, x0, kv)
      val hNorm =
        applyNorm (cfg, m,
          ["output_norm.weight",
           "model.norm.weight",
           "transformer.ln_f.weight",
           "gpt_neox.final_layer_norm.weight"],
          ["output_norm.bias",
           "model.norm.bias",
           "transformer.ln_f.bias",
           "gpt_neox.final_layer_norm.bias"],
          hFinal)

      val lastVec = Tensor.slice (hNorm, [Tensor.Idx (seqLen - 1), Tensor.All])
      val lmHeadW =
        case findWeight (m, ["output.weight", "lm_head.weight"]) of
          SOME w => w
        | NONE =>
            reqWeight (opName, m, [
              "token_embd.weight",
              "model.embed_tokens.weight",
              "transformer.wte.weight",
              "gpt_neox.embed_in.weight"
            ])
      val logits0 =
        case #qtype lmHeadW of
          Q.F32 => NnOps.linear {weight = Q.dequantizeF32 lmHeadW, bias = NONE} lastVec
        | _ => Q.matVec (lmHeadW, lastVec)
      val logits =
        case #finalLogitSoftcap cfg of
          NONE => logits0
        | SOME cap =>
            let val c = Tensor.scalar D.f32 (r32 cap)
            in Tensor.mul (c, Tensor.tanh (Tensor.div (logits0, c))) end
    in
      (logits, kvFinal)
    end

  (* ---- Autoregressive Token & Text Generation ---- *)

  fun generate {model = m : model,
                prompt : int list,
                maxTokens : int,
                stopTokens : int list,
                sampler : LlmSampler.config,
                kvDtype : LlmKvCache.kv_dtype,
                rng : Random.gen,
                onToken : (int -> bool) option} =
    let
      val opName = "LlmRuntime.generate"
      val () =
        if null prompt then NnError.argError (opName, "prompt must be non-empty")
        else if maxTokens < 0 then NnError.argError (opName, "maxTokens must be non-negative")
        else ()
      val cfg = #cfg m
      val promptLen = List.length prompt
      val maxPos = #maxPositionEmbeddings cfg
      val () =
        if promptLen > maxPos then
          NnError.limitError (opName,
            "prompt length " ^ Int.toString promptLen
            ^ " exceeds maxPositionEmbeddings " ^ Int.toString maxPos)
        else ()
      val cacheCap =
        if maxTokens >= maxPos - promptLen then maxPos else promptLen + maxTokens
      val kv0 = newKvCache kvDtype cacheCap m
      val stopSet = List.revAppend (#eosTokenIds cfg, stopTokens)
      fun isStop tid = List.exists (fn s => s = tid) stopSet
      val miroRef =
        case #mirostatV2 sampler of
          SOME {tau, ...} => SOME (ref (2.0 * tau))
        | NONE => NONE
      val needPenalties =
        #penaltyLastN sampler > 0
        andalso (not (Real.== (#repetitionPenalty sampler, 1.0))
                 orelse not (Real.== (#frequencyPenalty sampler, 0.0))
                 orelse not (Real.== (#presencePenalty sampler, 0.0)))
      val emptyHist = Vector.fromList []
      fun recentHistVec (histRev : int list) : int vector =
        if not needPenalties then emptyHist
        else
          let
            fun takeN ([], _, acc) = acc
              | takeN (_, 0, acc) = acc
              | takeN (x :: xs, k, acc) = takeN (xs, k - 1, x :: acc)
          in
            Vector.fromList (takeN (histRev, #penaltyLastN sampler, []))
          end
    in
      if maxTokens = 0 then
        {
          tokens = [],
          stats = {promptTokens = promptLen, generatedTokens = 0, totalTokens = promptLen},
          rng = rng
        }
      else
        let
          val (logits0, kv1) = forward (m, kv0, prompt)
          fun loop (step, logits, kvCur, histRev, genAcc, rngCur) =
            if step >= maxTokens then
              (List.rev genAcc, rngCur)
            else
              let
                val histVec = recentHistVec histRev
                val (nextTok, rngNext) =
                  LlmSampler.sample sampler {
                    logits = logits,
                    history = histVec,
                    mirostatState = miroRef,
                    grammarMask = NONE
                  } rngCur
                val keepGoing =
                  if isStop nextTok then false
                  else
                    case onToken of
                      NONE => true
                    | SOME cb => cb nextTok
                val genAcc' = if isStop nextTok then genAcc else nextTok :: genAcc
              in
                if (not keepGoing) orelse (step + 1 >= maxTokens)
                   orelse (LlmKvCache.seqLen kvCur >= #maxPositionEmbeddings cfg) then
                  (List.rev genAcc', rngNext)
                else
                  let
                    val (logitsNext, kvNext) = forward (m, kvCur, [nextTok])
                  in
                    loop (step + 1, logitsNext, kvNext, nextTok :: histRev, genAcc', rngNext)
                  end
              end
          val (genToks, rngFinal) = loop (0, logits0, kv1, List.rev prompt, [], rng)
          val nGen = List.length genToks
        in
          {
            tokens = genToks,
            stats = {promptTokens = promptLen, generatedTokens = nGen, totalTokens = promptLen + nGen},
            rng = rngFinal
          }
        end
    end

  fun generateText {model = m : model,
                    tokenizer = tokOptArg : NnTokenizer.t option,
                    prompt : string,
                    maxTokens : int,
                    sampler : LlmSampler.config,
                    kvDtype : LlmKvCache.kv_dtype,
                    rng : Random.gen,
                    onText : (string -> bool) option} =
    let
      val opName = "LlmRuntime.generateText"
      val tok =
        case tokOptArg of
          SOME t => t
        | NONE =>
            (case #tok m of
               SOME t => t
             | NONE => NnError.paramError (opName, "no tokenizer provided or embedded in model"))
      val promptIds0 =
        NnTokenizer.encode {addBos = NnTokenizer.addBosDefault tok, addEos = false} tok prompt
      val promptIds =
        if not (null promptIds0) then promptIds0
        else
          case NnTokenizer.bosId tok of
            SOME b => [b]
          | NONE => NnError.argError (opName, "empty prompt produced zero tokens and model has no BOS token")
      val eosStops =
        case NnTokenizer.eosId tok of
          SOME e => [e]
        | NONE => []
      val sdRef = ref (NnTokenizer.newStream {skipSpecial = true} tok)
      val outBuf = CharBuf.new 128
      val onTokCb =
        SOME (fn tid =>
          let
            val (piece, sdNext) = NnTokenizer.feedToken (!sdRef, tid)
            val () = sdRef := sdNext
            val () = CharBuf.pushString (outBuf, piece)
          in
            case onText of
              NONE => true
            | SOME cb => if piece = "" then true else cb piece
          end)
      val {tokens, stats, rng = rng'} =
        generate {
          model = m,
          prompt = promptIds,
          maxTokens = maxTokens,
          stopTokens = eosStops,
          sampler = sampler,
          kvDtype = kvDtype,
          rng = rng,
          onToken = onTokCb
        }
      val tail = NnTokenizer.flushStream (!sdRef)
      val () = CharBuf.pushString (outBuf, tail)
      val () =
        case (tail, onText) of
          ("", _) => ()
        | (_, NONE) => ()
        | (s, SOME cb) => ignore (cb s)
    in
      {
        text = CharBuf.toString outBuf,
        tokens = tokens,
        stats = stats,
        rng = rng'
      }
    end
end
