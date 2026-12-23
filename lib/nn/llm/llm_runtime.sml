(* Multi-family pure Standard ML autoregressive LLM inference runtime loading
   GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2,
   Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE.

   Implements: LLM_RUNTIME *)
structure LlmRuntime :> LLM_RUNTIME =
struct
  structure D = TensorDtype
  structure C = LlmConfig
  structure Q = GgufQuant

  type model = {
    cfg : C.t,
    tok : NnTokenizer.t option,
    weights : Q.qtensor StringTable.table
  }

  type gen_stats = {
    promptTokens : int,
    generatedTokens : int,
    totalTokens : int
  }

  (* ---- Path Validation & Safetensors Conversion Helpers ---- *)

  fun isSafeRelPath (p : string) : bool =
    if p = "" then false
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

  fun isSuffix (suf : string, s : string) : bool =
    String.isSuffix suf s

  fun maybeTransposeGpt2Weight (cfg : C.t, name : string, qt : Q.qtensor) : Q.qtensor =
    if #arch cfg <> C.Gpt2 then qt
    else
      case #shape qt of
        [r, c] =>
          if isSuffix ("c_attn.weight", name) andalso r = #hiddenSize cfg andalso c <> #hiddenSize cfg then
            transpose2dQTensor qt
          else if isSuffix ("c_fc.weight", name) andalso r = #hiddenSize cfg andalso c = #intermediateSize cfg then
            transpose2dQTensor qt
          else if isSuffix ("c_proj.weight", name) andalso r = #intermediateSize cfg andalso c = #hiddenSize cfg then
            transpose2dQTensor qt
          else qt
      | _ => qt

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
      {cfg = cfg, tok = tokOpt, weights = tbl}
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
      val cfg = C.fromHfFile cfgPath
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
            val root =
              Json.parse idxText
              handle JsonPos.JsonError err =>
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
                 let val qt = maybeTransposeGpt2Weight (cfg, name, dynToQTensor (opName, dt))
                 in StringTable.insert (tbl, name, qt) end)) tensors
          end) shardFiles
    in
      {cfg = cfg, tok = tokOpt, weights = tbl}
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
      {cfg = cfg, tok = tokOpt, weights = tbl}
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

  (* ---- Weight Lookup Helpers ---- *)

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

  fun f32TensorToRealArr (t : Tensor.f32) : RealArray.array =
    let
      val bytes = Tensor.toCompactBytes t
      val n = Tensor.size t
    in
      RealArray.tabulate (n, fn i => BinaryFloat.getF32LE (bytes, i * 4))
    end

  fun f32TensorToRealVec (t : Tensor.f32) : RealVector.vector =
    RealArray.vector (f32TensorToRealArr t)

  fun realArrToF32Tensor (shp : int list, arr : RealArray.array) : Tensor.f32 =
    let
      val n = RealArray.length arr
      val bytes = Word8Array.array (n * 4, 0w0)
      fun loop i =
        if i >= n then ()
        else (BinaryFloat.setF32LE (bytes, i * 4, RealArray.sub (arr, i)); loop (i + 1))
      val () = loop 0
    in
      Tensor.fromBytes D.f32 {shape = shp, order = Tensor.COrder, bytes = Word8Array.vector bytes}
    end

  (* ---- Low-Level Ops (Norms, Linear, RoPE, Attention, Activations, MoE) ---- *)

  fun addBiasInPlace (arr : RealArray.array, seqLen : int, dim : int, bOpt : RealVector.vector option) : unit =
    case bOpt of
      NONE => ()
    | SOME b =>
        let
          fun loopT t =
            if t >= seqLen then ()
            else
              let
                val base = t * dim
                fun loopI i =
                  if i >= dim then ()
                  else
                    (RealArray.update (arr, base + i, RealArray.sub (arr, base + i) + RealVector.sub (b, i));
                     loopI (i + 1))
              in
                loopI 0;
                loopT (t + 1)
              end
        in
          loopT 0
        end

  fun linearF32 (w : Q.qtensor, bOpt : RealVector.vector option, x : Tensor.f32) : Tensor.f32 =
    let
      val y = Q.matMul (w, x)
    in
      case bOpt of
        NONE => y
      | SOME b =>
          let
            val shp = Tensor.shape y
            val (seqLen, outDim) =
              case shp of
                [r] => (1, r)
              | [s, r] => (s, r)
              | _ => (Tensor.size y div List.last shp, List.last shp)
            val arr = f32TensorToRealArr y
          in
            addBiasInPlace (arr, seqLen, outDim, SOME b);
            realArrToF32Tensor (shp, arr)
          end
    end

  fun applyRmsNorm (x : Tensor.f32, w : RealVector.vector, eps : real, offset : real) : Tensor.f32 =
    let
      val (seqLen, d) =
        case Tensor.shape x of
          [s, h] => (s, h)
        | [h] => (1, h)
        | shp => NnError.shapeError ("LlmRuntime.rmsNorm",
                   "expected 2-D [seqLen, hidden], got rank " ^ Int.toString (List.length shp))
      val xBytes = Tensor.toCompactBytes x
      val out = RealArray.array (seqLen * d, 0.0)
      val invD = 1.0 / Real.fromInt d
      fun loopT t =
        if t >= seqLen then ()
        else
          let
            val base = t * d
            fun sumSq (i, acc) =
              if i >= d then acc
              else
                let val v = BinaryFloat.getF32LE (xBytes, (base + i) * 4)
                in sumSq (i + 1, acc + v * v) end
            val rms = 1.0 / Math.sqrt (sumSq (0, 0.0) * invD + eps)
            fun writeI i =
              if i >= d then ()
              else
                let
                  val v = BinaryFloat.getF32LE (xBytes, (base + i) * 4)
                  val g = offset + RealVector.sub (w, i)
                in
                  RealArray.update (out, base + i, v * rms * g);
                  writeI (i + 1)
                end
          in
            writeI 0;
            loopT (t + 1)
          end
      val () = loopT 0
    in
      realArrToF32Tensor (Tensor.shape x, out)
    end

  fun applyLayerNorm (x : Tensor.f32, w : RealVector.vector, bOpt : RealVector.vector option, eps : real) : Tensor.f32 =
    let
      val (seqLen, d) =
        case Tensor.shape x of
          [s, h] => (s, h)
        | [h] => (1, h)
        | shp => NnError.shapeError ("LlmRuntime.layerNorm",
                   "expected 2-D [seqLen, hidden], got rank " ^ Int.toString (List.length shp))
      val xBytes = Tensor.toCompactBytes x
      val out = RealArray.array (seqLen * d, 0.0)
      val invD = 1.0 / Real.fromInt d
      fun loopT t =
        if t >= seqLen then ()
        else
          let
            val base = t * d
            fun sumX (i, acc) =
              if i >= d then acc
              else sumX (i + 1, acc + BinaryFloat.getF32LE (xBytes, (base + i) * 4))
            val mean = sumX (0, 0.0) * invD
            fun sumVar (i, acc) =
              if i >= d then acc
              else
                let val df = BinaryFloat.getF32LE (xBytes, (base + i) * 4) - mean
                in sumVar (i + 1, acc + df * df) end
            val invStd = 1.0 / Math.sqrt (sumVar (0, 0.0) * invD + eps)
            fun writeI i =
              if i >= d then ()
              else
                let
                  val v = (BinaryFloat.getF32LE (xBytes, (base + i) * 4) - mean) * invStd
                  val bVal = case bOpt of SOME b => RealVector.sub (b, i) | NONE => 0.0
                in
                  RealArray.update (out, base + i, v * RealVector.sub (w, i) + bVal);
                  writeI (i + 1)
                end
          in
            writeI 0;
            loopT (t + 1)
          end
      val () = loopT 0
    in
      realArrToF32Tensor (Tensor.shape x, out)
    end

  fun applyNorm (cfg : C.t, m : model, names : string list, biasNames : string list, x : Tensor.f32) : Tensor.f32 =
    let
      val opName = "LlmRuntime.applyNorm"
      val w = f32TensorToRealVec (reqF32Tensor (opName, m, names))
    in
      case #arch cfg of
        C.Gpt2 =>
          let val bOpt = Option.map f32TensorToRealVec (findF32Tensor (m, biasNames))
          in applyLayerNorm (x, w, bOpt, #rmsNormEps cfg) end
      | C.GptNeoX =>
          let val bOpt = Option.map f32TensorToRealVec (findF32Tensor (m, biasNames))
          in applyLayerNorm (x, w, bOpt, #rmsNormEps cfg) end
      | _ => applyRmsNorm (x, w, #rmsNormEps cfg, #normOffset cfg)
    end

  fun addResidual (a : Tensor.f32, b : Tensor.f32) : Tensor.f32 =
    let
      val n = Tensor.size a
      val aBytes = Tensor.toCompactBytes a
      val bBytes = Tensor.toCompactBytes b
      val out = Word8Array.array (n * 4, 0w0)
      fun loop i =
        if i >= n then ()
        else
          let
            val va = BinaryFloat.getF32LE (aBytes, i * 4)
            val vb = BinaryFloat.getF32LE (bBytes, i * 4)
          in
            BinaryFloat.setF32LE (out, i * 4, va + vb);
            loop (i + 1)
          end
      val () = loop 0
    in
      Tensor.fromBytes D.f32 {shape = Tensor.shape a, order = Tensor.COrder, bytes = Word8Array.vector out}
    end

  (* ---- RoPE Frequency & Rotation ---- *)

  fun computeRopeInvFreq (headDim : int, rotaryDim : int, base : real, scaling : NnAttention.rope_scaling)
    : RealVector.vector * real =
    let
      val halfR = rotaryDim div 2
      fun baseInvFreq k =
        1.0 / Math.pow (base, Real.fromInt (2 * k) / Real.fromInt rotaryDim)
    in
      case scaling of
        NnAttention.Standard =>
          (RealVector.tabulate (halfR, baseInvFreq), 1.0)
      | NnAttention.LinearPI factor =>
          (RealVector.tabulate (halfR, fn k => baseInvFreq k / factor), 1.0)
      | NnAttention.NtkAware alpha =>
          let
            val scaledBase = base * Math.pow (alpha, Real.fromInt rotaryDim / Real.fromInt (rotaryDim - 2))
          in
            (RealVector.tabulate (halfR, fn k =>
               1.0 / Math.pow (scaledBase, Real.fromInt (2 * k) / Real.fromInt rotaryDim)), 1.0)
          end
      | NnAttention.YaRN {factor, origMaxPos, betaFast, betaSlow, mscale} =>
          let
            val pi2 = 2.0 * Math.pi
            fun findCorrectionDim numRots =
              Real.fromInt rotaryDim * Math.ln (Real.fromInt origMaxPos / (numRots * pi2))
              / (2.0 * Math.ln base)
            val low = Real.fromInt (Real.floor (findCorrectionDim betaFast))
            val high = Real.fromInt (Real.ceil (findCorrectionDim betaSlow))
            fun ramp k =
              let val x = (Real.fromInt k - low) / Real.max (0.001, high - low)
              in Real.min (1.0, Real.max (0.0, x)) end
            val vec =
              RealVector.tabulate (halfR, fn k =>
                let
                  val freq = baseInvFreq k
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
                  val freq = baseInvFreq k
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
    end

  fun applyRopeFlat (xBytes : Word8Vector.vector, seqLen : int, numHeads : int, headDim : int,
                     rotaryDim : int, posOffset : int, layout : NnAttention.rope_layout,
                     invFreq : RealVector.vector, mscale : real) : RealArray.array =
    let
      val halfR = rotaryDim div 2
      val out = RealArray.tabulate (seqLen * numHeads * headDim, fn i => BinaryFloat.getF32LE (xBytes, i * 4))
      fun loopT t =
        if t >= seqLen then ()
        else
          let
            val pos = Real.fromInt (posOffset + t)
            fun loopH h =
              if h >= numHeads then ()
              else
                let
                  val base = (t * numHeads + h) * headDim
                  fun loopK k =
                    if k >= halfR then ()
                    else
                      let
                        val theta = pos * RealVector.sub (invFreq, k)
                        val c = Math.cos theta * mscale
                        val s = Math.sin theta * mscale
                        val (i0, i1) =
                          case layout of
                            NnAttention.Interleaved => (base + 2 * k, base + 2 * k + 1)
                          | NnAttention.SplitHalf => (base + k, base + k + halfR)
                        val x0 = RealArray.sub (out, i0)
                        val x1 = RealArray.sub (out, i1)
                      in
                        RealArray.update (out, i0, x0 * c - x1 * s);
                        RealArray.update (out, i1, x0 * s + x1 * c);
                        loopK (k + 1)
                      end
                in
                  loopK 0;
                  loopH (h + 1)
                end
          in
            loopH 0;
            loopT (t + 1)
          end
      val () = loopT 0
    in
      out
    end

  (* ---- Activations ---- *)

  fun siluReal (x : real) : real =
    if x >= 0.0 then x / (1.0 + Math.exp (~x))
    else let val e = Math.exp x in (x * e) / (1.0 + e) end

  fun geluTanhReal (x : real) : real =
    let
      val k = 0.7978845608028654 (* sqrt(2 / pi) *)
      val inner = k * (x + 0.044715 * x * x * x)
    in
      0.5 * x * (1.0 + Math.tanh inner)
    end

  (* ---- Layer Attention & MLP / MoE ---- *)

  fun splitQkv (cfg : C.t, m : model, layerIdx : int, normX : Tensor.f32, seqLen : int)
    : Word8Vector.vector * Word8Vector.vector * Word8Vector.vector =
    let
      val opName = "LlmRuntime.splitQkv"
      val iStr = Int.toString layerIdx
      val qDim = #numHeads cfg * #headDim cfg
      val kvDim = #numKvHeads cfg * #headDim cfg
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
            val qb = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_q.bias",
              "model.layers." ^ iStr ^ ".self_attn.q_proj.bias"
            ]))
            val kb = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_k.bias",
              "model.layers." ^ iStr ^ ".self_attn.k_proj.bias"
            ]))
            val vb = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_v.bias",
              "model.layers." ^ iStr ^ ".self_attn.v_proj.bias"
            ]))
          in
            (Tensor.toCompactBytes (linearF32 (qW, qb, normX)),
             Tensor.toCompactBytes (linearF32 (kW, kb, normX)),
             Tensor.toCompactBytes (linearF32 (vW, vb, normX)))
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
            val qkvB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".attn_qkv.bias",
              "model.layers." ^ iStr ^ ".self_attn.qkv_proj.bias",
              "transformer.h." ^ iStr ^ ".attn.c_attn.bias",
              "gpt_neox.layers." ^ iStr ^ ".attention.query_key_value.bias"
            ]))
            val qkv = linearF32 (qkvW, qkvB, normX)
            val totBytes = Tensor.toCompactBytes qkv
            val totalDim = qDim + 2 * kvDim
          in
            if isHfNeox andalso qDim = kvDim then
              let
                val nh = #numHeads cfg
                val hd = #headDim cfg
                val qArr = Word8Array.array (seqLen * qDim * 4, 0w0)
                val kArr = Word8Array.array (seqLen * kvDim * 4, 0w0)
                val vArr = Word8Array.array (seqLen * kvDim * 4, 0w0)
                fun copySeg (srcElem, dstArr, dstElem, count) =
                  let
                    val sB = srcElem * 4
                    val dB = dstElem * 4
                    val lenB = count * 4
                    fun loop i =
                      if i >= lenB then ()
                      else (Word8Array.update (dstArr, dB + i, Word8Vector.sub (totBytes, sB + i));
                            loop (i + 1))
                  in
                    loop 0
                  end
                fun loopT t =
                  if t >= seqLen then ()
                  else
                    let
                      fun loopH h =
                        if h >= nh then ()
                        else
                          let
                            val srcBase = t * totalDim + h * 3 * hd
                            val dstBase = (t * nh + h) * hd
                          in
                            copySeg (srcBase, qArr, dstBase, hd);
                            copySeg (srcBase + hd, kArr, dstBase, hd);
                            copySeg (srcBase + 2 * hd, vArr, dstBase, hd);
                            loopH (h + 1)
                          end
                    in
                      loopH 0; loopT (t + 1)
                    end
                val () = loopT 0
              in
                (Word8Array.vector qArr, Word8Array.vector kArr, Word8Array.vector vArr)
              end
            else
              let
                val qArr = Word8Array.array (seqLen * qDim * 4, 0w0)
                val kArr = Word8Array.array (seqLen * kvDim * 4, 0w0)
                val vArr = Word8Array.array (seqLen * kvDim * 4, 0w0)
                fun copySlice (srcElem, dstArr, dstElem, count) =
                  let
                    val sB = srcElem * 4
                    val dB = dstElem * 4
                    val lenB = count * 4
                    fun loop i =
                      if i >= lenB then ()
                      else (Word8Array.update (dstArr, dB + i, Word8Vector.sub (totBytes, sB + i));
                            loop (i + 1))
                  in
                    loop 0
                  end
                fun loopT t =
                  if t >= seqLen then ()
                  else
                    let
                      val sBase = t * totalDim
                    in
                      copySlice (sBase, qArr, t * qDim, qDim);
                      copySlice (sBase + qDim, kArr, t * kvDim, kvDim);
                      copySlice (sBase + qDim + kvDim, vArr, t * kvDim, kvDim);
                      loopT (t + 1)
                    end
                val () = loopT 0
              in
                (Word8Array.vector qArr, Word8Array.vector kArr, Word8Array.vector vArr)
              end
          end
    end

  fun realArrSeqToHeadFirstTensor (arr : RealArray.array, seqLen : int, numHeads : int, headDim : int) : Tensor.f32 =
    let
      val bytes = Word8Array.array (seqLen * numHeads * headDim * 4, 0w0)
      fun loopH h =
        if h >= numHeads then ()
        else
          let
            fun loopT t =
              if t >= seqLen then ()
              else
                let
                  val srcBase = (t * numHeads + h) * headDim
                  val dstBase = (h * seqLen + t) * headDim
                  fun loopD d =
                    if d >= headDim then ()
                    else
                      (BinaryFloat.setF32LE (bytes, (dstBase + d) * 4, RealArray.sub (arr, srcBase + d));
                       loopD (d + 1))
                in
                  loopD 0;
                  loopT (t + 1)
                end
          in
            loopT 0;
            loopH (h + 1)
          end
      val () = loopH 0
    in
      Tensor.fromBytes D.f32 {shape = [numHeads, seqLen, headDim], order = Tensor.COrder, bytes = Word8Array.vector bytes}
    end

  fun bytesSeqToHeadFirstTensor (src : Word8Vector.vector, seqLen : int, numHeads : int, headDim : int) : Tensor.f32 =
    let
      val bytes = Word8Array.array (seqLen * numHeads * headDim * 4, 0w0)
      val elemBytes = headDim * 4
      fun loopH h =
        if h >= numHeads then ()
        else
          let
            fun loopT t =
              if t >= seqLen then ()
              else
                let
                  val sB = (t * numHeads + h) * elemBytes
                  val dB = (h * seqLen + t) * elemBytes
                  fun loopI i =
                    if i >= elemBytes then ()
                    else (Word8Array.update (bytes, dB + i, Word8Vector.sub (src, sB + i));
                          loopI (i + 1))
                in
                  loopI 0;
                  loopT (t + 1)
                end
          in
            loopT 0;
            loopH (h + 1)
          end
      val () = loopH 0
    in
      Tensor.fromBytes D.f32 {shape = [numHeads, seqLen, headDim], order = Tensor.COrder, bytes = Word8Array.vector bytes}
    end

  fun runAttention (cfg : C.t, m : model, layerIdx : int, normX : Tensor.f32,
                    seqLen : int, posOffset : int, kv : LlmKvCache.t) : Tensor.f32 * LlmKvCache.t =
    let
      val opName = "LlmRuntime.runAttention"
      val iStr = Int.toString layerIdx
      val nh = #numHeads cfg
      val nkv = #numKvHeads cfg
      val hd = #headDim cfg
      val (qBytes, kBytes, vBytes) = splitQkv (cfg, m, layerIdx, normX, seqLen)

      val (qRotArr, kTensor) =
        if #arch cfg = C.Gpt2 then
          (RealArray.tabulate (seqLen * nh * hd, fn i => BinaryFloat.getF32LE (qBytes, i * 4)),
           bytesSeqToHeadFirstTensor (kBytes, seqLen, nkv, hd))
        else
          let
            val rotDim0 = Real.round (Real.fromInt hd * #partialRotaryFactor cfg)
            val rotDim = Int.max (2, (rotDim0 div 2) * 2)
            val (invFreq, mscale) = computeRopeInvFreq (hd, rotDim, #ropeTheta cfg, #ropeScaling cfg)
            val qArr = applyRopeFlat (qBytes, seqLen, nh, hd, rotDim, posOffset, #ropeLayout cfg, invFreq, mscale)
            val kArr = applyRopeFlat (kBytes, seqLen, nkv, hd, rotDim, posOffset, #ropeLayout cfg, invFreq, mscale)
          in
            (qArr, realArrSeqToHeadFirstTensor (kArr, seqLen, nkv, hd))
          end

      val vTensor = bytesSeqToHeadFirstTensor (vBytes, seqLen, nkv, hd)
      val kv' = LlmKvCache.append layerIdx (kTensor, vTensor) kv
      val (kAllT, vAllT) = LlmKvCache.getLayer layerIdx kv'
      val totalLen = posOffset + seqLen
      val kAllBytes = Tensor.toCompactBytes kAllT
      val vAllBytes = Tensor.toCompactBytes vAllT

      val winOpt =
        case #slidingWindowEvery cfg of
          NONE => #slidingWindow cfg
        | SOME period => if layerIdx mod period = 0 then #slidingWindow cfg else NONE

      val scale = 1.0 / Math.sqrt (Real.fromInt hd)
      val groupSize = nh div nkv
      val outArr = RealArray.array (seqLen * nh * hd, 0.0)
      val scoreArr = RealArray.array (totalLen, 0.0)

      fun loopT t =
        if t >= seqLen then ()
        else
          let
            val qPos = posOffset + t
            val kMin =
              case winOpt of
                NONE => 0
              | SOME w => Int.max (0, qPos - w + 1)
            val kMax = qPos
            fun loopH hq =
              if hq >= nh then ()
              else
                let
                  val hkv = hq div groupSize
                  val qBase = (t * nh + hq) * hd
                  val kvHeadBase = hkv * totalLen * hd
                  fun computeScores (s, mx) =
                    if s > kMax then mx
                    else
                      let
                        val kBase = kvHeadBase + s * hd
                        fun dotD (d, acc) =
                          if d >= hd then acc
                          else dotD (d + 1,
                                 acc + RealArray.sub (qRotArr, qBase + d)
                                       * BinaryFloat.getF32LE (kAllBytes, (kBase + d) * 4))
                        val rawSc = dotD (0, 0.0) * scale
                        val sc =
                          case #attnLogitSoftcap cfg of
                            NONE => rawSc
                          | SOME cap => cap * Math.tanh (rawSc / cap)
                      in
                        RealArray.update (scoreArr, s, sc);
                        computeScores (s + 1, if s = kMin then sc else Real.max (mx, sc))
                      end
                  val maxSc = computeScores (kMin, Real.negInf)
                  fun expAndSum (s, acc) =
                    if s > kMax then acc
                    else
                      let val e = Math.exp (RealArray.sub (scoreArr, s) - maxSc)
                      in RealArray.update (scoreArr, s, e); expAndSum (s + 1, acc + e) end
                  val sumE = expAndSum (kMin, 0.0)
                  val invSum = if sumE > 0.0 then 1.0 / sumE else 0.0
                  val outBase = (t * nh + hq) * hd
                  fun accumV s =
                    if s > kMax then ()
                    else
                      let
                        val p = RealArray.sub (scoreArr, s) * invSum
                        val vBase = kvHeadBase + s * hd
                        fun addD d =
                          if d >= hd then ()
                          else
                            (RealArray.update (outArr, outBase + d,
                               RealArray.sub (outArr, outBase + d)
                               + p * BinaryFloat.getF32LE (vAllBytes, (vBase + d) * 4));
                             addD (d + 1))
                      in
                        addD 0;
                        accumV (s + 1)
                      end
                in
                  accumV kMin;
                  loopH (hq + 1)
                end
          in
            loopH 0;
            loopT (t + 1)
          end
      val () = loopT 0

      val attnCtx = realArrToF32Tensor ([seqLen, nh * hd], outArr)
      val oW = reqWeight (opName, m, [
        "blk." ^ iStr ^ ".attn_output.weight",
        "model.layers." ^ iStr ^ ".self_attn.o_proj.weight",
        "transformer.h." ^ iStr ^ ".attn.c_proj.weight",
        "gpt_neox.layers." ^ iStr ^ ".attention.dense.weight"
      ])
      val oB = Option.map f32TensorToRealVec (findF32Tensor (m, [
        "blk." ^ iStr ^ ".attn_output.bias",
        "model.layers." ^ iStr ^ ".self_attn.o_proj.bias",
        "transformer.h." ^ iStr ^ ".attn.c_proj.bias",
        "gpt_neox.layers." ^ iStr ^ ".attention.dense.bias"
      ]))
    in
      (linearF32 (oW, oB, attnCtx), kv')
    end

  fun runGatedMlpWithWeights (gateW : Q.qtensor, gateB : RealVector.vector option,
                              upW : Q.qtensor, upB : RealVector.vector option,
                              downW : Q.qtensor, downB : RealVector.vector option,
                              useGelu : bool, x : Tensor.f32) : Tensor.f32 =
    let
      val g = linearF32 (gateW, gateB, x)
      val u = linearF32 (upW, upB, x)
      val n = Tensor.size g
      val gBytes = Tensor.toCompactBytes g
      val uBytes = Tensor.toCompactBytes u
      val hBytes = Word8Array.array (n * 4, 0w0)
      fun loop i =
        if i >= n then ()
        else
          let
            val gv = BinaryFloat.getF32LE (gBytes, i * 4)
            val uv = BinaryFloat.getF32LE (uBytes, i * 4)
            val act = if useGelu then geluTanhReal gv else siluReal gv
          in
            BinaryFloat.setF32LE (hBytes, i * 4, act * uv);
            loop (i + 1)
          end
      val () = loop 0
      val h = Tensor.fromBytes D.f32 {shape = Tensor.shape g, order = Tensor.COrder, bytes = Word8Array.vector hBytes}
    in
      linearF32 (downW, downB, h)
    end

  fun runDenseMlp (cfg : C.t, m : model, layerIdx : int, x : Tensor.f32, seqLen : int) : Tensor.f32 =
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
            val fcB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_up.bias",
              "transformer.h." ^ iStr ^ ".mlp.c_fc.bias"
            ]))
            val projW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down.weight",
              "transformer.h." ^ iStr ^ ".mlp.c_proj.weight"
            ])
            val projB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "transformer.h." ^ iStr ^ ".mlp.c_proj.bias"
            ]))
            val h0 = linearF32 (fcW, fcB, x)
            val n = Tensor.size h0
            val hBytes = Tensor.toCompactBytes h0
            val actBytes = Word8Array.array (n * 4, 0w0)
            fun loop i =
              if i >= n then ()
              else (BinaryFloat.setF32LE (actBytes, i * 4, geluTanhReal (BinaryFloat.getF32LE (hBytes, i * 4)));
                    loop (i + 1))
            val () = loop 0
            val h1 = Tensor.fromBytes D.f32 {shape = Tensor.shape h0, order = Tensor.COrder,
                                            bytes = Word8Array.vector actBytes}
          in
            linearF32 (projW, projB, h1)
          end
      | C.GptNeoX =>
          let
            val fcW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_up.weight",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_h_to_4h.weight"
            ])
            val fcB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_up.bias",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_h_to_4h.bias"
            ]))
            val projW = reqWeight (opName, m, [
              "blk." ^ iStr ^ ".ffn_down.weight",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_4h_to_h.weight"
            ])
            val projB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "gpt_neox.layers." ^ iStr ^ ".mlp.dense_4h_to_h.bias"
            ]))
            val h0 = linearF32 (fcW, fcB, x)
            val n = Tensor.size h0
            val hBytes = Tensor.toCompactBytes h0
            val actBytes = Word8Array.array (n * 4, 0w0)
            fun loop i =
              if i >= n then ()
              else (BinaryFloat.setF32LE (actBytes, i * 4, geluTanhReal (BinaryFloat.getF32LE (hBytes, i * 4)));
                    loop (i + 1))
            val () = loop 0
            val h1 = Tensor.fromBytes D.f32 {shape = Tensor.shape h0, order = Tensor.COrder,
                                            bytes = Word8Array.vector actBytes}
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
            val downB = Option.map f32TensorToRealVec (findF32Tensor (m, [
              "blk." ^ iStr ^ ".ffn_down.bias",
              "model.layers." ^ iStr ^ ".mlp.down_proj.bias"
            ]))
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
                  val gateB = Option.map f32TensorToRealVec (findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_gate.bias",
                    "model.layers." ^ iStr ^ ".mlp.gate_proj.bias"
                  ]))
                  val upB = Option.map f32TensorToRealVec (findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_up.bias",
                    "model.layers." ^ iStr ^ ".mlp.up_proj.bias"
                  ]))
                in
                  runGatedMlpWithWeights (gateW, gateB, upW, upB, downW, downB, useGelu, x)
                end
            | NONE =>
                (* Fused gate_up_proj (Phi-3) *)
                let
                  val gateUpW = reqWeight (opName, m, [
                    "blk." ^ iStr ^ ".ffn_up.weight",
                    "model.layers." ^ iStr ^ ".mlp.gate_up_proj.weight"
                  ])
                  val gateUpB = Option.map f32TensorToRealVec (findF32Tensor (m, [
                    "blk." ^ iStr ^ ".ffn_up.bias",
                    "model.layers." ^ iStr ^ ".mlp.gate_up_proj.bias"
                  ]))
                  val gu = linearF32 (gateUpW, gateUpB, x)
                  val inter = #intermediateSize cfg
                  val guBytes = Tensor.toCompactBytes gu
                  val hBytes = Word8Array.array (seqLen * inter * 4, 0w0)
                  fun loopT t =
                    if t >= seqLen then ()
                    else
                      let
                        val srcBase = t * 2 * inter
                        val dstBase = t * inter
                        fun loopI i =
                          if i >= inter then ()
                          else
                            let
                              val gv = BinaryFloat.getF32LE (guBytes, (srcBase + i) * 4)
                              val uv = BinaryFloat.getF32LE (guBytes, (srcBase + inter + i) * 4)
                            in
                              BinaryFloat.setF32LE (hBytes, (dstBase + i) * 4, siluReal gv * uv);
                              loopI (i + 1)
                            end
                      in
                        loopI 0; loopT (t + 1)
                      end
                  val () = loopT 0
                  val h = Tensor.fromBytes D.f32 {shape = [seqLen, inter], order = Tensor.COrder,
                                                  bytes = Word8Array.vector hBytes}
                in
                  linearF32 (downW, downB, h)
                end
          end
    end

  fun sliceExpertFrom3d (opName : string, qt : Q.qtensor, expIdx : int, nExperts : int) : Q.qtensor =
    case #shape qt of
      [e, r, c] =>
        if e <> nExperts then NnError.shapeError (opName, "3-D expert count mismatch")
        else
          let
            val sliceBytes = r * Q.rowBytes (#qtype qt) c
            val off = expIdx * sliceBytes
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
      val routerLogits = linearF32 (routerW, NONE, x)
      val rBytes = Tensor.toCompactBytes routerLogits
      val xBytes = Tensor.toCompactBytes x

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

      val outArr = RealArray.array (seqLen * hidden, 0.0)
      fun loopT t =
        if t >= seqLen then ()
        else
          let
            val rBase = t * nExperts
            val logitsT = List.tabulate (nExperts, fn e => (e, BinaryFloat.getF32LE (rBytes, (rBase + e) * 4)))
            val maxL = List.foldl (fn ((_, l), mx) => Real.max (l, mx)) Real.negInf logitsT
            val exps = List.map (fn (e, l) => (e, Math.exp (l - maxL))) logitsT
            val sumE = List.foldl (fn ((_, v), a) => a + v) 0.0 exps
            val probsAll = List.map (fn (e, v) => (e, v / sumE)) exps
            val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (b, a)) probsAll
            val chosen0 = List.take (sorted, Int.min (topK, nExperts))
            val chosen =
              if not (#normTopkProb cfg) then chosen0
              else
                let val s = List.foldl (fn ((_, w), a) => a + w) 0.0 chosen0
                in List.map (fn (e, w) => (e, if s > 0.0 then w / s else w)) chosen0 end

            val xTokBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (xBytes, t * hidden * 4, SOME (hidden * 4)))
            val xTok = Tensor.fromBytes D.f32 {shape = [1, hidden], order = Tensor.COrder, bytes = xTokBytes}
            val outBase = t * hidden
          in
            List.app (fn (e, weight) =>
              let
                val (gW, uW, dW) = getExpertWeights e
                val eOut = runGatedMlpWithWeights (gW, NONE, uW, NONE, dW, NONE, false, xTok)
                val eBytes = Tensor.toCompactBytes eOut
                fun addI i =
                  if i >= hidden then ()
                  else
                    (RealArray.update (outArr, outBase + i,
                       RealArray.sub (outArr, outBase + i) + weight * BinaryFloat.getF32LE (eBytes, i * 4));
                     addI (i + 1))
              in
                addI 0
              end) chosen;
            loopT (t + 1)
          end
      val () = loopT 0
      val moeOut = realArrToF32Tensor ([seqLen, hidden], outArr)
    in
      (* Optional shared expert (Qwen-MoE) *)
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
                  let
                    val sg = linearF32 (shGateInpW, NONE, x)
                    val sgBytes = Tensor.toCompactBytes sg
                    val shBytes = Tensor.toCompactBytes shOut
                    val scArr = Word8Array.array (seqLen * hidden * 4, 0w0)
                    fun loopT t =
                      if t >= seqLen then ()
                      else
                        let
                          val gv = BinaryFloat.getF32LE (sgBytes, t * 4)
                          val gate = 1.0 / (1.0 + Math.exp (~gv))
                          val base = t * hidden
                          fun loopI i =
                            if i >= hidden then ()
                            else
                              (BinaryFloat.setF32LE (scArr, (base + i) * 4,
                                 gate * BinaryFloat.getF32LE (shBytes, (base + i) * 4));
                               loopI (i + 1))
                        in
                          loopI 0; loopT (t + 1)
                        end
                    val () = loopT 0
                  in
                    Tensor.fromBytes D.f32 {shape = [seqLen, hidden], order = Tensor.COrder,
                                            bytes = Word8Array.vector scArr}
                  end
          in
            addResidual (moeOut, shScaled)
          end
    end

  fun runMlp (cfg : C.t, m : model, layerIdx : int, x : Tensor.f32, seqLen : int) : Tensor.f32 =
    case #numExperts cfg of
      SOME n => if n > 1 then runMoeMlp (cfg, m, layerIdx, x, seqLen) else runDenseMlp (cfg, m, layerIdx, x, seqLen)
    | NONE => runDenseMlp (cfg, m, layerIdx, x, seqLen)

  (* ---- Full Forward Pass ---- *)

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
      val vocab = #vocabSize cfg
      val rb = Q.rowBytes (#qtype embW) hidden
      val out = RealArray.array (seqLen * hidden, 0.0)
      val scale = #embedScale cfg
      val posOpt =
        if #arch cfg = C.Gpt2 then
          findWeight (m, ["position_embd.weight", "transformer.wpe.weight"])
        else NONE

      fun fillTok ([], _) = ()
        | fillTok (tid :: rest, t) =
            let
              val () =
                if tid < 0 orelse tid >= vocab then
                  NnError.argError (opName,
                    "token ID " ^ Int.toString tid ^ " out of bounds [0, " ^ Int.toString vocab ^ ")")
                else ()
              val rowT = Q.dequantizeRowF32 (#qtype embW) (#bytes embW, tid * rb, hidden)
              val rowBytes = Tensor.toCompactBytes rowT
              val base = t * hidden
              val posRowOpt =
                case posOpt of
                  NONE => NONE
                | SOME pw =>
                    let
                      val pos = posOffset + t
                      val pMax = #maxPositionEmbeddings cfg
                    in
                      if pos < 0 orelse pos >= pMax then
                        NnError.limitError (opName, "position " ^ Int.toString pos ^ " exceeds maxPositionEmbeddings")
                      else
                        let val prb = Q.rowBytes (#qtype pw) hidden
                        in SOME (Tensor.toCompactBytes (Q.dequantizeRowF32 (#qtype pw) (#bytes pw, pos * prb, hidden))) end
                    end
              fun loopD d =
                if d >= hidden then ()
                else
                  let
                    val ev = BinaryFloat.getF32LE (rowBytes, d * 4) * scale
                    val pv =
                      case posRowOpt of
                        NONE => 0.0
                      | SOME pb => BinaryFloat.getF32LE (pb, d * 4)
                  in
                    RealArray.update (out, base + d, ev + pv);
                    loopD (d + 1)
                  end
            in
              loopD 0;
              fillTok (rest, t + 1)
            end
      val () = fillTok (tokenIds, 0)
    in
      realArrToF32Tensor ([seqLen, hidden], out)
    end

  fun forward (m : model, kv : LlmKvCache.t, tokenIds : int list) : Tensor.f32 * LlmKvCache.t =
    let
      val opName = "LlmRuntime.forward"
      val cfg = #cfg m
      val seqLen = List.length tokenIds
      val () =
        if seqLen = 0 then NnError.argError (opName, "tokenIds must be non-empty")
        else ()
      val posOffset = LlmKvCache.seqLen kv
      val () =
        if posOffset + seqLen > #maxPositionEmbeddings cfg then
          NnError.limitError (opName,
            "context length " ^ Int.toString (posOffset + seqLen)
            ^ " exceeds maxPositionEmbeddings " ^ Int.toString (#maxPositionEmbeddings cfg))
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
                val hNext = addResidual (h, addResidual (attnOut0, mlpOut))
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
                val h1 = addResidual (h, attnOut)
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
                val h2 = addResidual (h1, mlpOut)
              in
                runLayers (l + 1, h2, kvNext)
              end
            else
              let
                val h1 = addResidual (h, attnOut0)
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
                val h2 = addResidual (h1, mlpOut)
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

      (* Extract last token state [hiddenSize] *)
      val hidden = #hiddenSize cfg
      val hBytes = Tensor.toCompactBytes hNorm
      val lastSlice =
        Word8VectorSlice.vector
          (Word8VectorSlice.slice (hBytes, (seqLen - 1) * hidden * 4, SOME (hidden * 4)))
      val lastVec = Tensor.fromBytes D.f32 {shape = [hidden], order = Tensor.COrder, bytes = lastSlice}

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
      val logits0 = Q.matVec (lmHeadW, lastVec)
      val logits =
        case #finalLogitSoftcap cfg of
          NONE => logits0
        | SOME cap =>
            let
              val n = Tensor.size logits0
              val lb = Tensor.toCompactBytes logits0
              val out = Word8Array.array (n * 4, 0w0)
              fun loop i =
                if i >= n then ()
                else
                  let val v = BinaryFloat.getF32LE (lb, i * 4)
                  in BinaryFloat.setF32LE (out, i * 4, cap * Math.tanh (v / cap)); loop (i + 1) end
              val () = loop 0
            in
              Tensor.fromBytes D.f32 {shape = [n], order = Tensor.COrder, bytes = Word8Array.vector out}
            end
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
      val cacheCap = Int.min (#maxPositionEmbeddings cfg, promptLen + maxTokens)
      val kv0 = newKvCache kvDtype cacheCap m
      val stopSet = List.revAppend (#eosTokenIds cfg, stopTokens)
      fun isStop tid = List.exists (fn s => s = tid) stopSet
      val miroRef =
        case #mirostatV2 sampler of
          SOME {tau, ...} => SOME (ref (2.0 * tau))
        | NONE => NONE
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
                val histVec = Vector.fromList (List.rev histRev)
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
