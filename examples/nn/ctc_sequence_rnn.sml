(* Standalone Rune-only example:
   Trains a bidirectional LSTM sequence transducer with exact log-space
   NnLoss.ctc, greedy CTC decoding (collapse consecutive repeats + strip blanks),
   and NnOptim.chain [NnOptim.clipByGlobalNorm 1.0, NnOptim.adamW ...],
   asserting training loss convergence and exact sequence decoding. *)
structure CtcSequenceRnnExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure PT = ParamTree
  structure L = NnLayer
  structure C = NnContext
  structure Opt = NnOptim

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ctc_sequence_rnn failed: " ^ msg)

  fun fmt (digits : int) (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | "--out" :: _ :: rest => parseArgs rest
    | arg :: rest =>
        if String.isPrefix "--out=" arg then parseArgs rest
        else raise Fail ("unknown argument: " ^ arg)

  (* Greedy CTC decode for a single [T, C] log-probability matrix *)
  fun greedyCtcDecode (blank : int) (logProbs : T.f64) (seqLen : int) : int list =
    let
      val best = T.argmax {axis = SOME 1, keepdims = false} logProbs
      fun step (t, prevOpt, acc) =
        if t >= seqLen then List.rev acc
        else
          let
            val c = Int64.toInt (T.get (best, [t]))
          in
            if c = blank then step (t + 1, SOME c, acc)
            else if prevOpt = SOME c then step (t + 1, SOME c, acc)
            else step (t + 1, SOME c, c :: acc)
          end
    in
      step (0, NONE, [])
    end

  fun runExample () : unit =
    let
      val _ = print "=== Bidirectional LSTM Sequence Transducer with Log-Space CTC ===\n"
      val tSteps = 8
      val batchSize = 4
      val inDim = 4
      val hidDim = 8
      val numClasses = 4 (* 0 = blank, 1..3 = symbols *)

      (* Synthetic [T, B, inDim] sequence features encoding target sequences:
         b=0 -> [1, 2], b=1 -> [2, 3], b=2 -> [1, 3, 1], b=3 -> [3, 2] *)
      val targetsList = [[1, 2], [2, 3], [1, 3, 1], [3, 2]]
      val targetsVec = List.map Vector.fromList targetsList
      val inputLens = Vector.fromList [tSteps, tSteps, tSteps, tSteps]
      val targetLens = Vector.fromList (List.map List.length targetsList)

      fun symbolAt (b : int, t : int) : int =
        case b of
          0 => if t = 1 orelse t = 2 then 1 else if t = 5 orelse t = 6 then 2 else 0
        | 1 => if t = 1 orelse t = 2 then 2 else if t = 5 orelse t = 6 then 3 else 0
        | 2 => if t = 1 then 1 else if t = 3 orelse t = 4 then 3 else if t = 6 then 1 else 0
        | _ => if t = 1 orelse t = 2 then 3 else if t = 5 orelse t = 6 then 2 else 0

      val xSeq = T.tabulate D.f64 ([tSteps, batchSize, inDim], fn [t, b, d] =>
        let val sym = symbolAt (b, t)
        in if d = sym then 1.0 else 0.05 end
        | _ => 0.0)

      val model =
        L.sequential [
          NnRnn.lstm {
            inputSize = inDim, hiddenSize = hidDim, numLayers = 1,
            bias = true, bidirectional = true, dropout = 0.0, batchFirst = false
          },
          L.linear {inFeatures = 2 * hidDim, outFeatures = numClasses, bias = true}
        ]

      val g0 = Random.fromSeed 0wx777777
      val (params0, (), g1) = #init model D.f64 g0
      val ctx = C.train g1
      val optim = Opt.chain [
        Opt.clipByGlobalNorm 1.0,
        Opt.adamW {lr = 0.08, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 1.0e~4}
      ]
      val optSt0 = Opt.init optim params0

      fun lossFn (vt : real PT.var_tree) : A.f64 =
        let
          val (logits, (), _) = #apply model (vt, (), ctx, A.const xSeq)
          val logProbs = A.logSoftmax {axis = 2} logits
        in
          NnLoss.ctc {blank = 0, zeroInfinity = true, reduction = NnLoss.Mean}
            {logProbs = logProbs,
             targets = targetsVec,
             inputLengths = inputLens,
             targetLengths = targetLens}
        end

      fun trainLoop (step, p, optSt, firstLossOpt) =
        let
          val (lossT, grads) = PT.valueAndGradTree lossFn p
          val lVal = T.item lossT
          val firstL = case firstLossOpt of NONE => lVal | SOME x => x
        in
          if step >= 45 then (p, firstL, lVal)
          else
            let val (p', optSt') = Opt.step optim (grads, p, optSt)
            in trainLoop (step + 1, p', optSt', SOME firstL) end
        end

      val (trainedParams, loss0, lossEnd) = trainLoop (0, params0, optSt0, NONE)
      val evalCtx = C.eval (Random.fromSeed 0w2)
      val (finalLogitsVar, (), _) = #apply model (PT.constVarTree trainedParams, (), evalCtx, A.const xSeq)
      val finalLogProbs = A.primal (A.logSoftmax {axis = 2} finalLogitsVar)

      fun fmtSeq xs = "[" ^ String.concatWith "," (List.map Int.toString xs) ^ "]"
      val exactMatches =
        List.tabulate (batchSize, fn b =>
          let
            val seqLogP = T.slice (finalLogProbs, [T.All, T.Idx b, T.All])
            val decoded = greedyCtcDecode 0 seqLogP tSteps
            val target = List.nth (targetsList, b)
            val _ = print ("  sample " ^ Int.toString b ^ ": target=" ^ fmtSeq target
                           ^ " decoded=" ^ fmtSeq decoded ^ "\n")
          in
            decoded = target
          end)

      val _ = print ("  CTC loss: " ^ fmt 4 loss0 ^ " -> " ^ fmt 5 lossEnd ^ "\n")
    in
      need (lossEnd < loss0 * 0.15 andalso lossEnd < 0.25, "CTC training loss did not converge");
      need (List.all (fn ok => ok) exactMatches, "greedy CTC decoding did not match all targets")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: ctc_sequence_rnn [--out DIR] [-h|--help]\n"
    | Run => (runExample (); print "ctc_sequence_rnn OK!\n")
end
