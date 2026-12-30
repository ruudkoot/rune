(* Composable pure-functional token sampling pipeline over deterministic
   `Random.gen`, including greedy, temperature, top-k, top-p, min-p,
   typical-p, Mirostat v2, penalties, logit bias, and grammar masking.

   Implements: LLM_SAMPLER *)
structure LlmSampler :> LLM_SAMPLER =
struct
  type config = {
    greedy : bool,
    temperature : real,
    topK : int,
    topP : real,
    minP : real,
    typicalP : real,
    mirostatV2 : {tau : real, eta : real} option,
    repetitionPenalty : real,
    frequencyPenalty : real,
    presencePenalty : real,
    penaltyLastN : int,
    logitBias : (int * real) list
  }

  val defaultConfig : config = {
    greedy = false,
    temperature = 0.8,
    topK = 40,
    topP = 0.95,
    minP = 0.05,
    typicalP = 1.0,
    mirostatV2 = NONE,
    repetitionPenalty = 1.0,
    frequencyPenalty = 0.0,
    presencePenalty = 0.0,
    penaltyLastN = 64,
    logitBias = []
  }

  val greedyConfig : config = {
    greedy = true,
    temperature = 0.0,
    topK = 1,
    topP = 1.0,
    minP = 0.0,
    typicalP = 1.0,
    mirostatV2 = NONE,
    repetitionPenalty = 1.0,
    frequencyPenalty = 0.0,
    presencePenalty = 0.0,
    penaltyLastN = 0,
    logitBias = []
  }

  fun validateConfig (opName : string, cfg : config) : unit =
    let
      val () =
        if not (Real.isFinite (#temperature cfg)) then
          NnError.argError (opName, "temperature must be finite")
        else if not (Real.isFinite (#topP cfg)) orelse #topP cfg <= 0.0 orelse #topP cfg > 1.0 then
          NnError.argError (opName, "topP must be in (0, 1]")
        else if not (Real.isFinite (#minP cfg)) orelse #minP cfg < 0.0 orelse #minP cfg > 1.0 then
          NnError.argError (opName, "minP must be in [0, 1]")
        else if not (Real.isFinite (#typicalP cfg)) orelse #typicalP cfg <= 0.0 orelse #typicalP cfg > 1.0 then
          NnError.argError (opName, "typicalP must be in (0, 1]")
        else if not (Real.isFinite (#repetitionPenalty cfg)) orelse #repetitionPenalty cfg <= 0.0 then
          NnError.argError (opName, "repetitionPenalty must be positive")
        else if not (Real.isFinite (#frequencyPenalty cfg)) then
          NnError.argError (opName, "frequencyPenalty must be finite")
        else if not (Real.isFinite (#presencePenalty cfg)) then
          NnError.argError (opName, "presencePenalty must be finite")
        else ()
    in
      case #mirostatV2 cfg of
        NONE => ()
      | SOME {tau, eta} =>
          if not (Real.isFinite tau) orelse tau < 0.0
             orelse not (Real.isFinite eta) orelse eta <= 0.0 then
            NnError.argError (opName, "mirostatV2 requires finite tau >= 0 and eta > 0")
          else ()
    end

  fun extractVocabSize (opName : string, logits : Tensor.f32) : int =
    case Tensor.shape logits of
      [v] => v
    | [1, v] => v
    | _ => NnError.shapeError (opName, "expected 1-D [vocabSize] or [1, vocabSize] logits")

  fun softmaxWithTemp (pairs : (int * real) list, temp : real) : (int * real) list =
    case pairs of
      [] => []
    | (_, l0) :: rest =>
        let
          val posInfs = List.filter (fn (_, l) => Real.== (l, Real.posInf)) pairs
        in
          case posInfs of
            _ :: _ =>
              let val u = 1.0 / Real.fromInt (List.length posInfs)
              in List.map (fn (id, _) => (id, u)) posInfs end
          | [] =>
              let
                val maxL = List.foldl (fn ((_, l), mx) => Real.max (l, mx)) l0 rest
                val exps = List.map (fn (id, l) => (id, Math.exp ((l - maxL) / temp))) pairs
                val sumE = List.foldl (fn ((_, e), acc) => acc + e) 0.0 exps
              in
                List.map (fn (id, e) => (id, e / sumE)) exps
              end
        end

  fun renormalize (ps : (int * real) list) : (int * real) list =
    let
      val sumP = List.foldl (fn ((_, p), acc) => acc + p) 0.0 ps
    in
      if sumP <= 0.0 then
        let val u = 1.0 / Real.fromInt (List.length ps)
        in List.map (fn (id, _) => (id, u)) ps end
      else
        List.map (fn (id, p) => (id, p / sumP)) ps
    end

  fun drawCategorical (ps : (int * real) list, rng : Random.gen) : int * Random.gen =
    let
      val (u, rng') = Random.real rng
      fun pick ([], lastId, _) = lastId
        | pick ((id, p) :: rest, _, acc) =
            let val acc' = acc + p
            in if u < acc' then id else pick (rest, id, acc') end
    in
      case ps of
        [] => (0, rng')
      | (firstId, _) :: _ => (pick (ps, firstId, 0.0), rng')
    end

  fun sample (cfg : config)
             {logits : Tensor.f32,
              history : int vector,
              mirostatState : real ref option,
              grammarMask : (int -> bool) option}
             (rng : Random.gen) : int * Random.gen =
    let
      val opName = "LlmSampler.sample"
      val () = validateConfig (opName, cfg)
      val vocabSize = extractVocabSize (opName, logits)
      val () =
        if vocabSize <= 0 then
          NnError.shapeError (opName, "empty logits vocabulary")
        else ()
      val rawBytes = Tensor.toCompactBytes logits
      val scores = Array.tabulate (vocabSize, fn i => BinaryFloat.getF32LE (rawBytes, i * 4))

      (* 1. Apply logit biases (including -inf token bans) *)
      val () =
        List.app (fn (tid, bias) =>
          if tid >= 0 andalso tid < vocabSize andalso not (Real.isNan bias) then
            if Real.== (bias, Real.negInf) then
              Array.update (scores, tid, Real.negInf)
            else if Real.isFinite bias then
              Array.update (scores, tid, Array.sub (scores, tid) + bias)
            else ()
          else ()) (#logitBias cfg)

      (* 2. Apply grammar mask *)
      val () =
        case grammarMask of
          NONE => ()
        | SOME maskFn =>
            let
              fun loop i =
                if i >= vocabSize then ()
                else
                  (if not (maskFn i) then Array.update (scores, i, Real.negInf) else ();
                   loop (i + 1))
            in
              loop 0
            end

      (* 3. Apply repetition, frequency, and presence penalties *)
      val hLen = Vector.length history
      val lastN = if #penaltyLastN cfg <= 0 then 0 else Int.min (hLen, #penaltyLastN cfg)
      val () =
        if lastN > 0 andalso (not (Real.== (#repetitionPenalty cfg, 1.0))
                              orelse not (Real.== (#frequencyPenalty cfg, 0.0))
                              orelse not (Real.== (#presencePenalty cfg, 0.0))) then
          let
            val counts =
              let
                fun countLoop (i, mp) =
                  if i >= hLen then mp
                  else
                    let val tid = Vector.sub (history, i)
                    in
                      if tid >= 0 andalso tid < vocabSize then
                        countLoop (i + 1, IntMap.insertWith (op +) (mp, tid, 1))
                      else countLoop (i + 1, mp)
                    end
              in
                countLoop (hLen - lastN, IntMap.empty)
              end
            val rep = #repetitionPenalty cfg
            val freq = #frequencyPenalty cfg
            val pres = #presencePenalty cfg
          in
            IntMap.appi (fn (tid, cnt) =>
              let
                val s0 = Array.sub (scores, tid)
              in
                if Real.isFinite s0 then
                  let
                    val s1 =
                      if Real.== (rep, 1.0) then s0
                      else if s0 > 0.0 then s0 / rep
                      else s0 * rep
                    val s2 = s1 - freq * Real.fromInt cnt - pres
                  in
                    Array.update (scores, tid, s2)
                  end
                else ()
              end) counts
          end
        else ()

      (* 4. Collect finite candidates and find argmax *)
      fun findArgmax (i, bestId, bestVal, anyFinite) =
        if i >= vocabSize then (bestId, bestVal, anyFinite)
        else
          let val v = Array.sub (scores, i)
          in
            if Real.isNan v orelse Real.== (v, Real.negInf) then findArgmax (i + 1, bestId, bestVal, anyFinite)
            else if (not anyFinite) orelse v > bestVal then findArgmax (i + 1, i, v, true)
            else findArgmax (i + 1, bestId, bestVal, anyFinite)
          end
      val (bestId, _, anyFinite) = findArgmax (0, 0, Real.negInf, false)
      val () =
        if not anyFinite then
          NnError.numericalError (opName, "all candidate token logits are -inf or NaN")
        else ()
    in
      if #greedy cfg orelse #temperature cfg <= 0.0 then
        (bestId, rng)
      else
        let
          val cands =
            let
              fun collect (i, acc) =
                if i < 0 then acc
                else
                  let val v = Array.sub (scores, i)
                  in
                    if Real.isNan v orelse Real.== (v, Real.negInf) then collect (i - 1, acc)
                    else collect (i - 1, (i, v) :: acc)
                  end
            in
              collect (vocabSize - 1, [])
            end
          fun cmpDesc ((id1, v1 : real), (id2, v2 : real)) =
            case Real.compare (v2, v1) of
              EQUAL => Int.compare (id1, id2)
            | c => c
          val sorted = ListSort.sort cmpDesc cands

          (* Top-K *)
          val afterTopK =
            if #topK cfg > 0 andalso #topK cfg < List.length sorted then
              List.take (sorted, #topK cfg)
            else sorted

          (* Temperature scaling + overflow-safe softmax *)
          val probs0 = softmaxWithTemp (afterTopK, #temperature cfg)

          (* Min-P filtering *)
          val probsMinP =
            if #minP cfg <= 0.0 then probs0
            else
              case probs0 of
                [] => []
              | (_, maxP) :: _ =>
                  let
                    val thresh = #minP cfg * maxP
                    val kept = List.filter (fn (_, p) => p >= thresh) probs0
                  in
                    case kept of [] => [hd probs0] | _ => renormalize kept
                  end

          (* Top-P (nucleus) filtering *)
          val probsTopP =
            if #topP cfg >= 1.0 then probsMinP
            else
              let
                val cutoff = #topP cfg
                fun takeNucleus ([], _, acc) = List.rev acc
                  | takeNucleus (x :: rest, cum, acc) =
                      let val cum' = cum + #2 x
                      in
                        if cum' >= cutoff then List.rev (x :: acc)
                        else takeNucleus (rest, cum', x :: acc)
                      end
              in
                case probsMinP of
                  [] => []
                | first :: rest =>
                    if #2 first >= cutoff then renormalize [first]
                    else renormalize (takeNucleus (rest, #2 first, [first]))
              end

          (* Typical-P filtering *)
          val probsTypical =
            if #typicalP cfg >= 1.0 orelse List.length probsTopP <= 1 then probsTopP
            else
              let
                val entropy =
                  List.foldl (fn ((_, p), h) =>
                    if p > 0.0 then h - p * Math.ln p else h) 0.0 probsTopP
                val withShift =
                  List.map (fn (id, p) =>
                    let val info = if p > 0.0 then ~(Math.ln p) else 1e30
                    in ((id, p), Real.abs (info - entropy)) end) probsTopP
                fun cmpShift (((id1, p1), d1), ((id2, p2), d2)) =
                  let
                    val c1 =
                      case (Real.isNan d1, Real.isNan d2) of
                        (true, true) => EQUAL
                      | (true, false) => GREATER
                      | (false, true) => LESS
                      | (false, false) => Real.compare (d1, d2)
                  in
                    case c1 of
                      EQUAL =>
                        (case Real.compare (p2, p1) of
                           EQUAL => Int.compare (id1, id2)
                         | c2 => c2)
                    | _ => c1
                  end
                val sortedTyp = ListSort.sort cmpShift withShift
                val cutoff = #typicalP cfg
                fun takeTyp ([], _, acc) = List.rev acc
                  | takeTyp ((pair, _) :: rest, cum, acc) =
                      let val cum' = cum + #2 pair
                      in
                        if cum' >= cutoff then List.rev (pair :: acc)
                        else takeTyp (rest, cum', pair :: acc)
                      end
              in
                case sortedTyp of
                  [] => probsTopP
                | (firstPair, _) :: rest =>
                    if #2 firstPair >= cutoff then renormalize [firstPair]
                    else renormalize (takeTyp (rest, #2 firstPair, [firstPair]))
              end
        in
          case #mirostatV2 cfg of
            NONE => drawCategorical (probsTypical, rng)
          | SOME {tau, eta} =>
              let
                val muRef = case mirostatState of SOME r => r | NONE => ref (2.0 * tau)
                val mu0 = !muRef
                val mu = if Real.isFinite mu0 then mu0 else 2.0 * tau
                val ln2 = Math.ln 2.0
                val filtered =
                  List.filter (fn (_, p) =>
                    p > 0.0 andalso (~(Math.ln p) / ln2) <= mu) probsTypical
                fun pickBestProb [] = []
                  | pickBestProb (first :: rest) =
                      let
                        val (bestId, _) =
                          List.foldl (fn ((id, p), (bId, bP)) =>
                            if p > bP orelse (Real.== (p, bP) andalso id < bId) then (id, p)
                            else (bId, bP)) first rest
                      in
                        [(bestId, 1.0)]
                      end
                val active =
                  case filtered of
                    [] => pickBestProb probsTypical
                  | _ => renormalize filtered
                val (chosen, rng') = drawCategorical (active, rng)
                val pChosen =
                  case List.find (fn (id, _) => id = chosen) active of
                    SOME (_, p) => if p > 0.0 then p else 1e~12
                  | NONE => 1e~12
                val surprise = ~(Math.ln pChosen) / ln2
                val () = muRef := (mu - eta * (surprise - tau))
              in
                (chosen, rng')
              end
        end
    end
end
