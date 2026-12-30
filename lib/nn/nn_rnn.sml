(* Differentiable recurrent neural-network cells (`rnnCell`, `lstmCell`,
   `gruCell`) and multi-layer bidirectional sequence layers (`rnn`, `lstm`, `gru`).

   Implements: NN_RNN *)
structure NnRnn :> NN_RNN =
struct
  structure A = Autograd
  structure D = TensorDtype

  datatype rnn_nonlinearity = RnnTanh | RnnRelu

  fun checkFloat (opName : string, x : 'a A.var) : unit =
    if D.isFloat (D.id (A.dtype x)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (A.dtype x))

  fun checkSameDtype (opName : string, a : 'a A.var, b : 'b A.var) : unit =
    if D.id (A.dtype a) = D.id (A.dtype b) then ()
    else NnError.dtypeError (opName, "dtype mismatch")

  fun validateOptBias (opName : string, refVar : 'a A.var, expectedLen : int,
                       bOpt : 'a A.var option) : unit =
    case bOpt of
      NONE => ()
    | SOME b =>
        (checkSameDtype (opName, refVar, b);
         if A.shape b = [expectedLen] then ()
         else NnError.shapeError (opName,
                "bias must have shape [" ^ Int.toString expectedLen ^ "]"))

  fun addOptBias (v : 'a A.var, bOpt : 'a A.var option) : 'a A.var =
    case bOpt of
      NONE => v
    | SOME b => A.add (v, b)

  fun validateCell2D (opName : string, input : 'a A.var, hx : 'a A.var,
                      wIh : 'a A.var, wHh : 'a A.var,
                      bIh : 'a A.var option, bHh : 'a A.var option, gateMul : int)
    : bool * int * int * int =
    let
      val () = checkFloat (opName, input)
      val () = checkSameDtype (opName, input, hx)
      val () = checkSameDtype (opName, input, wIh)
      val () = checkSameDtype (opName, input, wHh)
      val inShp = A.shape input
      val hxShp = A.shape hx
      val (wasUnbatched, nBatch, inSize) =
        case inShp of
          [d] => (true, 1, d)
        | [n, d] => (false, n, d)
        | _ => NnError.shapeError (opName, "expected 1-D or 2-D input")
      val hSize =
        case hxShp of
          [h] =>
            if wasUnbatched then h
            else NnError.shapeError (opName, "hx rank must match input rank")
        | [n, h] =>
            if not wasUnbatched andalso n = nBatch then h
            else NnError.shapeError (opName, "hx batch size or rank mismatch")
        | _ => NnError.shapeError (opName, "expected 1-D or 2-D hx")
      val () =
        if A.shape wIh = [gateMul * hSize, inSize] then ()
        else NnError.shapeError (opName, "weightIh shape mismatch")
      val () =
        if A.shape wHh = [gateMul * hSize, hSize] then ()
        else NnError.shapeError (opName, "weightHh shape mismatch")
      val () = validateOptBias (opName, input, gateMul * hSize, bIh)
      val () = validateOptBias (opName, input, gateMul * hSize, bHh)
    in
      (wasUnbatched, nBatch, inSize, hSize)
    end

  fun rnnCell {nonlinearity : rnn_nonlinearity}
      {input, hx, weightIh, weightHh, biasIh, biasHh} : 'a A.var =
    let
      val opName = "NnRnn.rnnCell"
      val (wasUnbatched, nBatch, _, hSize) =
        validateCell2D (opName, input, hx, weightIh, weightHh, biasIh, biasHh, 1)
    in
      if nBatch = 0 then
        A.const (Tensor.zeros (A.dtype input) (if wasUnbatched then [hSize] else [0, hSize]))
      else
        let
          val x2 = if wasUnbatched then A.unsqueeze (input, 0) else input
          val h2 = if wasUnbatched then A.unsqueeze (hx, 0) else hx
          val preI = addOptBias (A.matmul (x2, A.transpose2d weightIh), biasIh)
          val preH = addOptBias (A.matmul (h2, A.transpose2d weightHh), biasHh)
          val pre = A.add (preI, preH)
          val out2 =
            case nonlinearity of
              RnnTanh => A.tanh pre
            | RnnRelu => A.relu pre
        in
          if wasUnbatched then A.squeeze (out2, SOME [0]) else out2
        end
    end

  fun lstmCell {input, hx, cx, weightIh, weightHh, biasIh, biasHh}
    : 'a A.var * 'a A.var =
    let
      val opName = "NnRnn.lstmCell"
      val (wasUnbatched, nBatch, _, hSize) =
        validateCell2D (opName, input, hx, weightIh, weightHh, biasIh, biasHh, 4)
      val () = checkSameDtype (opName, input, cx)
      val () =
        if A.shape cx = A.shape hx then ()
        else NnError.shapeError (opName, "cx shape must match hx shape")
    in
      if nBatch = 0 then
        let val z = A.const (Tensor.zeros (A.dtype input) (if wasUnbatched then [hSize] else [0, hSize]))
        in (z, z) end
      else
        let
          val x2 = if wasUnbatched then A.unsqueeze (input, 0) else input
          val h2 = if wasUnbatched then A.unsqueeze (hx, 0) else hx
          val c2 = if wasUnbatched then A.unsqueeze (cx, 0) else cx
          val gates =
            A.add (addOptBias (A.matmul (x2, A.transpose2d weightIh), biasIh),
                   addOptBias (A.matmul (h2, A.transpose2d weightHh), biasHh))
          val (iG, fG, gG, oG) =
            case A.chunk {axis = ~1, chunks = 4} gates of
              [i0, f0, g0, o0] => (i0, f0, g0, o0)
            | _ => NnError.shapeError (opName, "internal gate split mismatch")
          val i = A.sigmoid iG
          val f = A.sigmoid fG
          val g = A.tanh gG
          val outG = A.sigmoid oG
          val cy2 = A.add (A.mul (f, c2), A.mul (i, g))
          val hy2 = A.mul (outG, A.tanh cy2)
        in
          if wasUnbatched then (A.squeeze (hy2, SOME [0]), A.squeeze (cy2, SOME [0]))
          else (hy2, cy2)
        end
    end

  fun gruCell {input, hx, weightIh, weightHh, biasIh, biasHh} : 'a A.var =
    let
      val opName = "NnRnn.gruCell"
      val (wasUnbatched, nBatch, _, hSize) =
        validateCell2D (opName, input, hx, weightIh, weightHh, biasIh, biasHh, 3)
    in
      if nBatch = 0 then
        A.const (Tensor.zeros (A.dtype input) (if wasUnbatched then [hSize] else [0, hSize]))
      else
        let
          val x2 = if wasUnbatched then A.unsqueeze (input, 0) else input
          val h2 = if wasUnbatched then A.unsqueeze (hx, 0) else hx
          val gi = addOptBias (A.matmul (x2, A.transpose2d weightIh), biasIh)
          val gh = addOptBias (A.matmul (h2, A.transpose2d weightHh), biasHh)
          val (ri, zi, ni) =
            case A.chunk {axis = ~1, chunks = 3} gi of
              [a, b, c] => (a, b, c)
            | _ => NnError.shapeError (opName, "internal gi split mismatch")
          val (rh, zh, nh) =
            case A.chunk {axis = ~1, chunks = 3} gh of
              [a, b, c] => (a, b, c)
            | _ => NnError.shapeError (opName, "internal gh split mismatch")
          val r = A.sigmoid (A.add (ri, rh))
          val z = A.sigmoid (A.add (zi, zh))
          val n = A.tanh (A.add (ni, A.mul (r, nh)))
          val hy2 = A.add (n, A.mul (z, A.sub (h2, n)))
        in
          if wasUnbatched then A.squeeze (hy2, SOME [0]) else hy2
        end
    end

  (* ---- Shared Parameter Init & Sequence Drivers ---- *)

  fun validateRnnCfg (opName : string, inputSize : int, hiddenSize : int,
                      numLayers : int, dropout : real) : unit =
    if inputSize <= 0 orelse hiddenSize <= 0 orelse numLayers <= 0 then
      NnError.argError (opName, "inputSize, hiddenSize, and numLayers must be positive")
    else if not (Real.isFinite dropout) orelse dropout < 0.0 orelse dropout > 1.0 then
      NnError.argError (opName, "dropout must be in [0.0, 1.0]")
    else ()

  fun initRnnParams (gateMul : int, inputSize : int, hiddenSize : int,
                     numLayers : int, bias : bool, bidirectional : bool)
      (dt : 'a D.dtype) (g0 : Random.gen) : 'a ParamTree.t * unit * Random.gen =
    let
      val bound = 1.0 / Math.sqrt (Real.fromInt hiddenSize)
      val numDirs = if bidirectional then 2 else 1
      fun initDir (l, dirIdx, accTree, g) =
        let
          val suffix =
            "_l" ^ Int.toString l ^ (if dirIdx = 1 then "_reverse" else "")
          val inDim = if l = 0 then inputSize else hiddenSize * numDirs
          val (wIh, g1) = NnInit.uniform {low = ~bound, high = bound} dt
                            [gateMul * hiddenSize, inDim] g
          val (wHh, g2) = NnInit.uniform {low = ~bound, high = bound} dt
                            [gateMul * hiddenSize, hiddenSize] g1
          val t1 = ParamTree.insert (accTree, "weight_ih" ^ suffix, wIh)
          val t2 = ParamTree.insert (t1, "weight_hh" ^ suffix, wHh)
        in
          if bias then
            let
              val (bIh, g3) = NnInit.uniform {low = ~bound, high = bound} dt [gateMul * hiddenSize] g2
              val (bHh, g4) = NnInit.uniform {low = ~bound, high = bound} dt [gateMul * hiddenSize] g3
              val t3 = ParamTree.insert (t2, "bias_ih" ^ suffix, bIh)
              val t4 = ParamTree.insert (t3, "bias_hh" ^ suffix, bHh)
            in
              (t4, g4)
            end
          else (t2, g2)
        end
      fun loopLayer (l, accTree, g) =
        if l >= numLayers then (accTree, (), g)
        else
          let
            val (t1, g1) = initDir (l, 0, accTree, g)
            val (t2, g2) = if bidirectional then initDir (l, 1, t1, g1) else (t1, g1)
          in
            loopLayer (l + 1, t2, g2)
          end
    in
      loopLayer (0, ParamTree.empty, g0)
    end

  fun lookupDirParams (vt : 'a ParamTree.var_tree, l : int, dirIdx : int, bias : bool) =
    let
      val suffix = "_l" ^ Int.toString l ^ (if dirIdx = 1 then "_reverse" else "")
      val wIh = ParamTree.lookupVar (vt, "weight_ih" ^ suffix)
      val wHh = ParamTree.lookupVar (vt, "weight_hh" ^ suffix)
      val bIh = if bias then SOME (ParamTree.lookupVar (vt, "bias_ih" ^ suffix)) else NONE
      val bHh = if bias then SOME (ParamTree.lookupVar (vt, "bias_hh" ^ suffix)) else NONE
    in
      (wIh, wHh, bIh, bHh)
    end

  fun prepareSeqInput (opName : string, inputSize : int, batchFirst : bool, input : 'a A.var)
    : bool * int * int * 'a A.var list =
    let
      val inShp = A.shape input
      val (wasUnbatched, seqLen, nBatch, dIn, seq3) =
        case inShp of
          [t, d] => (true, t, 1, d, A.unsqueeze (input, 1))
        | [a, b, d] =>
            if batchFirst then (false, b, a, d, A.permute (input, [1, 0, 2]))
            else (false, a, b, d, input)
        | _ => NnError.shapeError (opName, "expected 2-D [T, D] or 3-D sequence input")
      val () =
        if dIn <> inputSize then
          NnError.shapeError (opName,
            "expected inputSize " ^ Int.toString inputSize ^ ", got " ^ Int.toString dIn)
        else ()
      val steps =
        if seqLen = 0 then []
        else
          List.map (fn s => A.squeeze (s, SOME [0]))
            (A.split {axis = 0, sizes = List.tabulate (seqLen, fn _ => 1)} seq3)
    in
      (wasUnbatched, seqLen, nBatch, steps)
    end

  fun resolveInitState (opName : string, dt : 'a D.dtype, numLayers : int, numDirs : int,
                        nBatch : int, hiddenSize : int, wasUnbatched : bool,
                        hOpt : 'a A.var option) : 'a A.var list =
    let
      val totalStates = numLayers * numDirs
      val h3 =
        case hOpt of
          NONE => A.const (Tensor.zeros dt [totalStates, nBatch, hiddenSize])
        | SOME h =>
            let
              val hBatched = if wasUnbatched andalso List.length (A.shape h) = 2 then A.unsqueeze (h, 1) else h
              val () =
                if A.shape hBatched = [totalStates, nBatch, hiddenSize] then ()
                else NnError.shapeError (opName, "initial hidden state shape mismatch")
            in
              hBatched
            end
    in
      List.map (fn s => A.squeeze (s, SOME [0]))
        (A.split {axis = 0, sizes = List.tabulate (totalStates, fn _ => 1)} h3)
    end

  fun runSequenceLayers
      {opName : string, inputSize : int, hiddenSize : int, numLayers : int,
       bias : bool, bidirectional : bool, dropout : real, batchFirst : bool,
       stepFn : {wIh : 'a A.var, wHh : 'a A.var, bIh : 'a A.var option, bHh : 'a A.var option}
                -> 'a A.var * ('a A.var * 'a A.var option)
                -> 'a A.var * ('a A.var * 'a A.var option)}
      {params : 'a ParamTree.var_tree,
       hx : 'a A.var option,
       cx : 'a A.var option,
       ctx : NnContext.t,
       input : 'a A.var}
    : 'a A.var * 'a A.var * 'a A.var option * NnContext.t =
    let
      val () = validateRnnCfg (opName, inputSize, hiddenSize, numLayers, dropout)
      val dt = A.dtype input
      val numDirs = if bidirectional then 2 else 1
      val (wasUnbatched, seqLen, nBatch, steps0) =
        prepareSeqInput (opName, inputSize, batchFirst, input)
      val hInits = resolveInitState (opName, dt, numLayers, numDirs, nBatch, hiddenSize, wasUnbatched, hx)
      val cInitsOpt =
        case cx of
          NONE => NONE
        | SOME c => SOME (resolveInitState (opName, dt, numLayers, numDirs, nBatch, hiddenSize, wasUnbatched, SOME c))

      fun runDir (l : int, dirIdx : int, curSteps : 'a A.var list, h0 : 'a A.var, c0Opt : 'a A.var option) =
        let
          val (wIh, wHh, bIh, bHh) = lookupDirParams (params, l, dirIdx, bias)
          val step = stepFn {wIh = wIh, wHh = wHh, bIh = bIh, bHh = bHh}
          val orderedSteps = if dirIdx = 1 then List.rev curSteps else curSteps
          fun foldSteps ([], st, accOut) = (List.rev accOut, st)
            | foldSteps (x :: xs, st, accOut) =
                let
                  val (y, st') = step (x, st)
                in
                  foldSteps (xs, st', y :: accOut)
                end
          val (outsOrdered, (hFinal, cFinalOpt)) = foldSteps (orderedSteps, (h0, c0Opt), [])
          val outs = if dirIdx = 1 then List.rev outsOrdered else outsOrdered
        in
          (outs, hFinal, cFinalOpt)
        end

      fun loopLayer (l, curSteps, curCtx, accH, accC) =
        if l >= numLayers then (curSteps, List.rev accH, List.rev accC, curCtx)
        else
          let
            val idxFwd = l * numDirs
            val h0Fwd = List.nth (hInits, idxFwd)
            val c0Fwd = Option.map (fn cs => List.nth (cs, idxFwd)) cInitsOpt
            val (outsFwd, hFwd, cFwdOpt) = runDir (l, 0, curSteps, h0Fwd, c0Fwd)
            val (layerSteps, accH1, accC1) =
              if bidirectional then
                let
                  val idxRev = idxFwd + 1
                  val h0Rev = List.nth (hInits, idxRev)
                  val c0Rev = Option.map (fn cs => List.nth (cs, idxRev)) cInitsOpt
                  val (outsRev, hRev, cRevOpt) = runDir (l, 1, curSteps, h0Rev, c0Rev)
                  val combined = ListPair.map (fn (a, b) => A.concat {axis = ~1} [a, b]) (outsFwd, outsRev)
                in
                  (combined, hRev :: hFwd :: accH,
                   (case (cFwdOpt, cRevOpt) of (SOME cf, SOME cr) => cr :: cf :: accC | _ => accC))
                end
              else
                (outsFwd, hFwd :: accH,
                 (case cFwdOpt of SOME cf => cf :: accC | NONE => accC))
            val (nextSteps, nextCtx) =
              if l < numLayers - 1 andalso dropout > 0.0 andalso seqLen > 0 then
                let
                  val stacked = A.stack {axis = 0} layerSteps
                  val (dropped, ctx') = NnLayer.dropoutFn dropout (curCtx, stacked)
                  val splitDropped =
                    List.map (fn s => A.squeeze (s, SOME [0]))
                      (A.split {axis = 0, sizes = List.tabulate (seqLen, fn _ => 1)} dropped)
                in
                  (splitDropped, ctx')
                end
              else (layerSteps, curCtx)
          in
            loopLayer (l + 1, nextSteps, nextCtx, accH1, accC1)
          end

      val (finalSteps, finalHs, finalCs, finalCtx) = loopLayer (0, steps0, ctx, [], [])
      val outSeq3 =
        if seqLen = 0 then A.const (Tensor.zeros dt [0, nBatch, hiddenSize * numDirs])
        else A.stack {axis = 0} finalSteps
      val outFinal =
        if wasUnbatched then A.squeeze (outSeq3, SOME [1])
        else if batchFirst then A.permute (outSeq3, [1, 0, 2])
        else outSeq3
      val hn3 = A.stack {axis = 0} finalHs
      val hnFinal = if wasUnbatched then A.squeeze (hn3, SOME [1]) else hn3
      val cnFinalOpt =
        if List.null finalCs then NONE
        else
          let val cn3 = A.stack {axis = 0} finalCs
          in SOME (if wasUnbatched then A.squeeze (cn3, SOME [1]) else cn3) end
    in
      (outFinal, hnFinal, cnFinalOpt, finalCtx)
    end

  fun rnnForward {inputSize, hiddenSize, numLayers, nonlinearity, bias, bidirectional,
                  dropout, batchFirst}
      {params, hx, ctx, input} =
    let
      fun stepFn {wIh, wHh, bIh, bHh} (x, (h, _)) =
        let
          val hy = rnnCell {nonlinearity = nonlinearity}
                           {input = x, hx = h, weightIh = wIh, weightHh = wHh,
                            biasIh = bIh, biasHh = bHh}
        in
          (hy, (hy, NONE))
        end
      val (out, hn, _, ctx') =
        runSequenceLayers {
          opName = "NnRnn.rnn", inputSize = inputSize, hiddenSize = hiddenSize,
          numLayers = numLayers, bias = bias, bidirectional = bidirectional,
          dropout = dropout, batchFirst = batchFirst, stepFn = stepFn
        } {params = params, hx = hx, cx = NONE, ctx = ctx, input = input}
    in
      (out, hn, ctx')
    end

  fun rnn (cfg as {inputSize, hiddenSize, numLayers, nonlinearity = _, bias,
                   bidirectional, dropout, batchFirst = _}) : ('a, unit) NnLayer.module =
    let
      val () = validateRnnCfg ("NnRnn.rnn", inputSize, hiddenSize, numLayers, dropout)
    in
      {
        init = initRnnParams (1, inputSize, hiddenSize, numLayers, bias, bidirectional),
        apply = (fn (vt, (), ctx, x) =>
          let val (y, _, ctx') = rnnForward cfg {params = vt, hx = NONE, ctx = ctx, input = x}
          in (y, (), ctx') end)
      }
    end

  fun lstmForward {inputSize, hiddenSize, numLayers, bias, bidirectional,
                   dropout, batchFirst}
      {params, hx = hcOpt, ctx, input} =
    let
      val opName = "NnRnn.lstm"
      val (hxOpt, cxOpt) =
        case hcOpt of
          NONE => (NONE, NONE)
        | SOME (h, c) => (SOME h, SOME c)
      val cInitOpt =
        case cxOpt of
          SOME _ => cxOpt
        | NONE =>
            let
              val dt = A.dtype input
              val inShp = A.shape input
              val numDirs = if bidirectional then 2 else 1
              val totalStates = numLayers * numDirs
            in
              case inShp of
                [_, _] => SOME (A.const (Tensor.zeros dt [totalStates, hiddenSize]))
              | [a, b, _] =>
                  let val nBatch = if batchFirst then a else b
                  in SOME (A.const (Tensor.zeros dt [totalStates, nBatch, hiddenSize])) end
              | _ => NONE
            end
      fun stepFn {wIh, wHh, bIh, bHh} (x, (h, cOpt)) =
        let
          val c = case cOpt of SOME c' => c' | NONE => A.const (Tensor.zerosLike (A.primal h))
          val (hy, cy) =
            lstmCell {input = x, hx = h, cx = c, weightIh = wIh, weightHh = wHh,
                      biasIh = bIh, biasHh = bHh}
        in
          (hy, (hy, SOME cy))
        end
      val (out, hn, cnOpt, ctx') =
        runSequenceLayers {
          opName = opName, inputSize = inputSize, hiddenSize = hiddenSize,
          numLayers = numLayers, bias = bias, bidirectional = bidirectional,
          dropout = dropout, batchFirst = batchFirst, stepFn = stepFn
        } {params = params, hx = hxOpt, cx = cInitOpt, ctx = ctx, input = input}
      val cn =
        case cnOpt of
          SOME c => c
        | NONE => A.const (Tensor.zerosLike (A.primal hn))
    in
      (out, (hn, cn), ctx')
    end

  fun lstm (cfg as {inputSize, hiddenSize, numLayers, bias,
                    bidirectional, dropout, batchFirst = _}) : ('a, unit) NnLayer.module =
    let
      val () = validateRnnCfg ("NnRnn.lstm", inputSize, hiddenSize, numLayers, dropout)
    in
      {
        init = initRnnParams (4, inputSize, hiddenSize, numLayers, bias, bidirectional),
        apply = (fn (vt, (), ctx, x) =>
          let val (y, _, ctx') = lstmForward cfg {params = vt, hx = NONE, ctx = ctx, input = x}
          in (y, (), ctx') end)
      }
    end

  fun gruForward {inputSize, hiddenSize, numLayers, bias, bidirectional,
                  dropout, batchFirst}
      {params, hx, ctx, input} =
    let
      fun stepFn {wIh, wHh, bIh, bHh} (x, (h, _)) =
        let
          val hy = gruCell {input = x, hx = h, weightIh = wIh, weightHh = wHh,
                            biasIh = bIh, biasHh = bHh}
        in
          (hy, (hy, NONE))
        end
      val (out, hn, _, ctx') =
        runSequenceLayers {
          opName = "NnRnn.gru", inputSize = inputSize, hiddenSize = hiddenSize,
          numLayers = numLayers, bias = bias, bidirectional = bidirectional,
          dropout = dropout, batchFirst = batchFirst, stepFn = stepFn
        } {params = params, hx = hx, cx = NONE, ctx = ctx, input = input}
    in
      (out, hn, ctx')
    end

  fun gru (cfg as {inputSize, hiddenSize, numLayers, bias,
                   bidirectional, dropout, batchFirst = _}) : ('a, unit) NnLayer.module =
    let
      val () = validateRnnCfg ("NnRnn.gru", inputSize, hiddenSize, numLayers, dropout)
    in
      {
        init = initRnnParams (3, inputSize, hiddenSize, numLayers, bias, bidirectional),
        apply = (fn (vt, (), ctx, x) =>
          let val (y, _, ctx') = gruForward cfg {params = vt, hx = NONE, ctx = ctx, input = x}
          in (y, (), ctx') end)
      }
    end
end
