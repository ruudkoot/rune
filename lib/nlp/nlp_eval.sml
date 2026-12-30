(* Evaluation metrics for machine translation, summarization, speech recognition,
   sequence labeling, dependency parsing, and language modeling
   (docs/plans/lib/nlp.md, M12).

   Implements: NLP_EVAL *)
structure NlpEval :> NLP_EVAL =
struct
  datatype bleu_smoothing =
      None
    | Floor of real
    | AddK of real
    | Exp

  type bleu_options = {
    maxOrder : int,
    smoothing : bleu_smoothing,
    effectiveOrder : bool
  }

  type bleu_result = {
    score : real,
    precisions : real list,
    brevityPenalty : real,
    hypLen : int,
    refLen : int
  }

  type chrf_options = {
    charOrder : int,
    wordOrder : int,
    beta : real,
    whitespace : bool
  }

  datatype rouge_kind =
      Rouge1
    | Rouge2
    | RougeL

  type prf = {
    precision : real,
    recall : real,
    f1 : real
  }

  type edit_counts = {
    substitutions : int,
    insertions : int,
    deletions : int,
    hits : int,
    refLen : int
  }

  type error_rate_result = {
    rate : real,
    counts : edit_counts,
    alignment : NlpSimilarity.edit_op list
  }

  type class_metrics = {
    label : string,
    precision : real,
    recall : real,
    f1 : real,
    support : int
  }

  type classification_report = {
    accuracy : real,
    macroF1 : real,
    microF1 : real,
    weightedF1 : real,
    kappa : real,
    labels : string vector,
    confusion : int vector vector,
    perClass : class_metrics list
  }

  type dep_score = {
    uas : real,
    las : real,
    totalTokens : int,
    unlabeledCorrect : int,
    labeledCorrect : int
  }

  (* ---- Shared n-gram and F1 helpers ---- *)

  fun prfFromCounts (matched : int, hypTotal : int, refTotal : int) : prf =
    let
      val p = if hypTotal <= 0 then 0.0 else Real.fromInt matched / Real.fromInt hypTotal
      val r = if refTotal <= 0 then 0.0 else Real.fromInt matched / Real.fromInt refTotal
      val f1 = if p + r <= 0.0 then 0.0 else (2.0 * p * r) / (p + r)
    in
      {precision = p, recall = r, f1 = f1}
    end

  fun encodeNgramKey (toks : string vector, start : int, order : int) : string =
    let
      val buf = CharBuf.new (order * 8)
      fun loop i =
        if i >= order then ()
        else
          let val s = Vector.sub (toks, start + i)
          in
            CharBuf.pushString (buf, Int.toString (String.size s));
            CharBuf.pushChar (buf, #":");
            CharBuf.pushString (buf, s);
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun countNgrams (toks : string vector, order : int) : int StringMap.map =
    let
      val n = Vector.length toks
      fun loop (i, m) =
        if i + order > n then m
        else
          let val k = encodeNgramKey (toks, i, order)
          in loop (i + 1, StringMap.insertWith (fn (a, b) => a + b) (m, k, 1)) end
    in
      if order < 1 orelse n < order then StringMap.empty
      else loop (0, StringMap.empty)
    end

  fun countIntNgrams (syms : int vector, order : int) : int StringMap.map =
    let
      val n = Vector.length syms
      fun keyAt i =
        let
          val buf = CharBuf.new (order * 4)
          fun go j =
            if j >= order then ()
            else (
              if j > 0 then CharBuf.pushChar (buf, #"\000") else ();
              CharBuf.pushString (buf, Int.toString (Vector.sub (syms, i + j)));
              go (j + 1)
            )
        in
          go 0;
          CharBuf.toString buf
        end
      fun loop (i, m) =
        if i + order > n then m
        else loop (i + 1, StringMap.insertWith (fn (a, b) => a + b) (m, keyAt i, 1))
    in
      if order < 1 orelse n < order then StringMap.empty
      else loop (0, StringMap.empty)
    end

  (* ---- BLEU (SacreBLEU standard) ---- *)

  val defaultBleuOptions : bleu_options = {
    maxOrder = 4,
    smoothing = Exp,
    effectiveOrder = false
  }

  fun validateBleuOpts (opts : bleu_options) : unit =
    (if #maxOrder opts < 1 then
       NlpError.fail (NlpError.Format, "BLEU maxOrder must be >= 1")
     else ();
     case #smoothing opts of
       None => ()
     | Exp => ()
     | Floor eps =>
         if not (Real.isFinite eps) orelse eps < 0.0 then
           NlpError.fail (NlpError.Format, "BLEU Floor smoothing parameter must be >= 0.0")
         else ()
     | AddK k =>
         if not (Real.isFinite k) orelse k < 0.0 then
           NlpError.fail (NlpError.Format, "BLEU AddK smoothing parameter must be >= 0.0")
         else ())

  fun closestRefLen (hypLen : int, refs : string list list) : int =
    case refs of
      [] => NlpError.fail (NlpError.Format, "BLEU requires at least one reference per sentence")
    | r0 :: rs =>
        let
          val len0 = List.length r0
          fun best (r, (bestLen, bestDiff)) =
            let
              val l = List.length r
              val d = Int.abs (l - hypLen)
            in
              if d < bestDiff orelse (d = bestDiff andalso l < bestLen) then (l, d)
              else (bestLen, bestDiff)
            end
        in
          #1 (List.foldl best (len0, Int.abs (len0 - hypLen)) rs)
        end

  fun corpusBleu (opts : bleu_options) (pairs : (string list * string list list) list) : bleu_result =
    let
      val () = validateBleuOpts opts
      val maxOrder = #maxOrder opts
      val matchesArr = Array.array (maxOrder, 0)
      val totalsArr = Array.array (maxOrder, 0)
      val hypLenRef = ref 0
      val refLenRef = ref 0

      fun processSent (hyp : string list, refs : string list list) =
        let
          val hypVec = Vector.fromList hyp
          val hLen = Vector.length hypVec
          val rLen = closestRefLen (hLen, refs)
          val refVecs = List.map Vector.fromList refs
        in
          hypLenRef := !hypLenRef + hLen;
          refLenRef := !refLenRef + rLen;
          let
            fun orderLoop ordIdx =
              if ordIdx >= maxOrder then ()
              else
                let
                  val order = ordIdx + 1
                  val tot = Int.max (0, hLen - order + 1)
                in
                  Array.update (totalsArr, ordIdx, Array.sub (totalsArr, ordIdx) + tot);
                  if tot > 0 then
                    let
                      val hypCounts = countNgrams (hypVec, order)
                      val maxRefCounts =
                        List.foldl (fn (rv, acc) =>
                          let val rc = countNgrams (rv, order)
                          in
                            StringMap.foldli (fn (k, v, m) =>
                              case StringMap.find (m, k) of
                                NONE => StringMap.insert (m, k, v)
                              | SOME prev => StringMap.insert (m, k, Int.max (prev, v))) acc rc
                          end) StringMap.empty refVecs
                      val clipped =
                        StringMap.foldli (fn (k, hv, sum) =>
                          case StringMap.find (maxRefCounts, k) of
                            NONE => sum
                          | SOME rv => sum + Int.min (hv, rv)) 0 hypCounts
                    in
                      Array.update (matchesArr, ordIdx, Array.sub (matchesArr, ordIdx) + clipped)
                    end
                  else ();
                  orderLoop (ordIdx + 1)
                end
          in
            orderLoop 0
          end
        end

      val () = List.app processSent pairs
      val hypLen = !hypLenRef
      val refLen = !refLenRef
      val bp =
        if hypLen = 0 then 0.0
        else if hypLen >= refLen then 1.0
        else Math.exp (1.0 - Real.fromInt refLen / Real.fromInt hypLen)

      val expSmoothFactor = ref 1.0
      fun computePrec ordIdx =
        let
          val m = Array.sub (matchesArr, ordIdx)
          val t = Array.sub (totalsArr, ordIdx)
        in
          if t <= 0 then 0.0
          else
            case #smoothing opts of
              None => Real.fromInt m / Real.fromInt t
            | Floor eps =>
                if m = 0 then Real.min (1.0, eps / Real.fromInt t)
                else Real.fromInt m / Real.fromInt t
            | AddK k =>
                if ordIdx = 0 then Real.fromInt m / Real.fromInt t
                else (Real.fromInt m + k) / (Real.fromInt t + k)
            | Exp =>
                if m = 0 then (
                  expSmoothFactor := !expSmoothFactor * 2.0;
                  1.0 / (!expSmoothFactor * Real.fromInt t)
                ) else
                  Real.fromInt m / Real.fromInt t
        end

      val precs = List.tabulate (maxOrder, computePrec)
      val precsVec = Vector.fromList precs
      val activePrecs =
        if #effectiveOrder opts then
          List.mapPartial (fn ordIdx =>
            if Array.sub (totalsArr, ordIdx) > 0 then SOME (Vector.sub (precsVec, ordIdx))
            else NONE)
            (List.tabulate (maxOrder, fn i => i))
        else
          precs

      val score =
        if List.null activePrecs orelse hypLen = 0 then 0.0
        else if List.exists (fn p => p <= 0.0) activePrecs then 0.0
        else
          let
            val logSum = List.foldl (fn (p, acc) => acc + Math.ln p) 0.0 activePrecs
            val nEff = Real.fromInt (List.length activePrecs)
          in
            bp * Math.exp (logSum / nEff)
          end
    in
      {
        score = score,
        precisions = precs,
        brevityPenalty = bp,
        hypLen = hypLen,
        refLen = refLen
      }
    end

  fun sentenceBleu (opts : bleu_options) ({hyp, refs} : {hyp : string list, refs : string list list}) : bleu_result =
    let
      val eff =
        case #smoothing opts of
          None => #effectiveOrder opts
        | _ => true
      val opts' : bleu_options = {
        maxOrder = #maxOrder opts,
        smoothing = #smoothing opts,
        effectiveOrder = eff
      }
    in
      corpusBleu opts' [(hyp, refs)]
    end

  (* ---- chrF / chrF++ ---- *)

  val defaultChrfOptions : chrf_options = {
    charOrder = 6,
    wordOrder = 0,
    beta = 2.0,
    whitespace = false
  }

  val defaultChrfPlusPlusOptions : chrf_options = {
    charOrder = 6,
    wordOrder = 2,
    beta = 2.0,
    whitespace = false
  }

  fun extractChars (whitespace : bool, s : string) : int vector =
    let
      val cps = Utf8.explode s
      val filtered =
        if whitespace then cps
        else List.filter (fn cp => not (CodePoint.isWhiteSpace cp)) cps
    in
      Vector.fromList filtered
    end

  fun extractWords (s : string) : string vector =
    let
      val toks = NlpSegment.wordBreakTokens s
    in
      Vector.map (fn (t : NlpDoc.token) => #form t) toks
    end

  fun mapOverlap (m1 : int StringMap.map, m2 : int StringMap.map) : int * int * int =
    let
      val matched =
        StringMap.foldli (fn (k, c1, acc) =>
          case StringMap.find (m2, k) of
            NONE => acc
          | SOME c2 => acc + Int.min (c1, c2)) 0 m1
      val tot1 = StringMap.foldl (fn (c, acc) => acc + c) 0 m1
      val tot2 = StringMap.foldl (fn (c, acc) => acc + c) 0 m2
    in
      (matched, tot1, tot2)
    end

  fun fBeta (beta : real, p : real, r : real) : real =
    let val b2 = beta * beta
    in
      if b2 * p + r <= 0.0 then 0.0
      else ((1.0 + b2) * p * r) / (b2 * p + r)
    end

  fun chrf (opts : chrf_options) (pairs : (string * string list) list) : real =
    let
      val charOrd = #charOrder opts
      val wordOrd = #wordOrder opts
      val beta = #beta opts
      val ws = #whitespace opts
      val _ =
        if charOrd < 1 then
          NlpError.fail (NlpError.Format, "chrF charOrder must be >= 1")
        else if wordOrd < 0 then
          NlpError.fail (NlpError.Format, "chrF wordOrder must be >= 0")
        else if not (Real.isFinite beta) orelse beta <= 0.0 then
          NlpError.fail (NlpError.Format, "chrF beta must be > 0.0")
        else ()
      val totalOrders = charOrd + wordOrd
      val matchArr = Array.array (totalOrders, 0)
      val hypArr = Array.array (totalOrders, 0)
      val refArr = Array.array (totalOrders, 0)

      fun evalRef (hypCharMaps, hypWordMaps, refStr : string) =
        let
          val refChars = extractChars (ws, refStr)
          val refWords = if wordOrd > 0 then extractWords refStr else Vector.fromList []
          val cStats =
            List.tabulate (charOrd, fn i =>
              mapOverlap (Vector.sub (hypCharMaps, i), countIntNgrams (refChars, i + 1)))
          val wStats =
            List.tabulate (wordOrd, fn i =>
              mapOverlap (Vector.sub (hypWordMaps, i), countNgrams (refWords, i + 1)))
          val allStats = cStats @ wStats
          val (pSum, rSum, nOrd) =
            List.foldl (fn ((m, h, r), (ps, rs, k)) =>
              let
                val p = if h <= 0 then 0.0 else Real.fromInt m / Real.fromInt h
                val recVal = if r <= 0 then 0.0 else Real.fromInt m / Real.fromInt r
              in
                (ps + p, rs + recVal, k + 1)
              end) (0.0, 0.0, 0) allStats
          val avgP = pSum / Real.fromInt nOrd
          val avgR = rSum / Real.fromInt nOrd
        in
          (fBeta (beta, avgP, avgR), Vector.fromList allStats)
        end

      fun processPair (hypStr : string, refs : string list) =
        case refs of
          [] => NlpError.fail (NlpError.Format, "chrF requires at least one reference per sentence")
        | _ =>
            let
              val hypChars = extractChars (ws, hypStr)
              val hypWords = if wordOrd > 0 then extractWords hypStr else Vector.fromList []
              val hypCharMaps = Vector.tabulate (charOrd, fn i => countIntNgrams (hypChars, i + 1))
              val hypWordMaps = Vector.tabulate (wordOrd, fn i => countNgrams (hypWords, i + 1))
              val scored = List.map (fn r => evalRef (hypCharMaps, hypWordMaps, r)) refs
              val (_, bestStats) =
                List.foldl (fn ((sc, st), (bsc, bst)) => if sc > bsc then (sc, st) else (bsc, bst))
                  (hd scored) (tl scored)
              fun addIdx i =
                if i >= totalOrders then ()
                else
                  let val (m, h, r) = Vector.sub (bestStats, i)
                  in
                    Array.update (matchArr, i, Array.sub (matchArr, i) + m);
                    Array.update (hypArr, i, Array.sub (hypArr, i) + h);
                    Array.update (refArr, i, Array.sub (refArr, i) + r);
                    addIdx (i + 1)
                  end
            in
              addIdx 0
            end

      val () = List.app processPair pairs
    in
      if List.null pairs then 0.0
      else
        let
          fun accum (i, pSum, rSum) =
            if i >= totalOrders then (pSum, rSum)
            else
              let
                val m = Array.sub (matchArr, i)
                val h = Array.sub (hypArr, i)
                val r = Array.sub (refArr, i)
                val p = if h <= 0 then 0.0 else Real.fromInt m / Real.fromInt h
                val recVal = if r <= 0 then 0.0 else Real.fromInt m / Real.fromInt r
              in
                accum (i + 1, pSum + p, rSum + recVal)
              end
          val (pSum, rSum) = accum (0, 0.0, 0.0)
          val nOrd = Real.fromInt totalOrders
        in
          fBeta (beta, pSum / nOrd, rSum / nOrd)
        end
    end

  (* ---- ROUGE-1 / ROUGE-2 / ROUGE-L ---- *)

  fun lcsVecLength (a : string vector, b : string vector) : int =
    let
      val m = Vector.length a
      val n = Vector.length b
    in
      if m = 0 orelse n = 0 then 0
      else
        let
          val prev = Array.array (n + 1, 0)
          val curr = Array.array (n + 1, 0)
          fun row i =
            if i > m then Array.sub (prev, n)
            else
              let
                val ai = Vector.sub (a, i - 1)
                fun col j =
                  if j > n then ()
                  else
                    let
                      val v =
                        if ai = Vector.sub (b, j - 1) then
                          Array.sub (prev, j - 1) + 1
                        else
                          Int.max (Array.sub (prev, j), Array.sub (curr, j - 1))
                    in
                      Array.update (curr, j, v);
                      col (j + 1)
                    end
              in
                Array.update (curr, 0, 0);
                col 1;
                Array.copy {src = curr, dst = prev, di = 0};
                row (i + 1)
              end
        in
          row 1
        end
    end

  fun rouge (kind : rouge_kind) ({hyp, refs} : {hyp : string list, refs : string list list}) : prf =
    case refs of
      [] => NlpError.fail (NlpError.Format, "ROUGE requires at least one reference")
    | _ =>
        let
          val hypVec = Vector.fromList hyp
          fun scoreAgainst (refToks : string list) : prf =
            let val refVec = Vector.fromList refToks
            in
              case kind of
                Rouge1 =>
                  let val (m, h, r) = mapOverlap (countNgrams (hypVec, 1), countNgrams (refVec, 1))
                  in prfFromCounts (m, h, r) end
              | Rouge2 =>
                  let val (m, h, r) = mapOverlap (countNgrams (hypVec, 2), countNgrams (refVec, 2))
                  in prfFromCounts (m, h, r) end
              | RougeL =>
                  let
                    val l = lcsVecLength (hypVec, refVec)
                  in
                    prfFromCounts (l, Vector.length hypVec, Vector.length refVec)
                  end
            end
          val scored = List.map scoreAgainst refs
        in
          List.foldl (fn (cur, best) =>
            if #f1 cur > #f1 best then cur else best) (hd scored) (tl scored)
        end

  fun rougeCorpus (kind : rouge_kind) (pairs : (string list * string list list) list) : prf =
    if List.null pairs then {precision = 0.0, recall = 0.0, f1 = 0.0}
    else
      let
        val (pSum, rSum, fSum, cnt) =
          List.foldl (fn ((h, rs), (ps, rsAcc, fs, k)) =>
            let val s = rouge kind {hyp = h, refs = rs}
            in (ps + #precision s, rsAcc + #recall s, fs + #f1 s, k + 1) end)
            (0.0, 0.0, 0.0, 0) pairs
        val denom = Real.fromInt cnt
      in
        {precision = pSum / denom, recall = rSum / denom, f1 = fSum / denom}
      end

  (* ---- WER & CER ---- *)

  val maxEditDpCells = 524288

  fun editRateVec (refVec : string vector, hypVec : string vector) : error_rate_result =
    let
      val m = Vector.length refVec
      val n = Vector.length hypVec
      val cols = n + 1
      val () =
        if m + 1 > maxEditDpCells div cols then
          NlpError.fail (
            NlpError.LimitExceeded,
            "WER/CER alignment DP matrix (" ^ Int.toString (m + 1) ^ "x" ^ Int.toString cols
            ^ ") exceeds cell cap " ^ Int.toString maxEditDpCells
          )
        else ()
      val dp = Array.array ((m + 1) * cols, 0)
      (* op codes: 0 = Match, 1 = Substitute, 2 = Delete, 3 = Insert *)
      val bt = Array.array ((m + 1) * cols, 0)
      fun idx (i, j) = i * cols + j
      fun initRow j =
        if j > n then ()
        else (
          Array.update (dp, idx (0, j), j);
          Array.update (bt, idx (0, j), 3);
          initRow (j + 1)
        )
      fun initCol i =
        if i > m then ()
        else (
          Array.update (dp, idx (i, 0), i);
          Array.update (bt, idx (i, 0), 2);
          initCol (i + 1)
        )
      fun fill i =
        if i > m then ()
        else
          let
            val ri = Vector.sub (refVec, i - 1)
            fun col j =
              if j > n then ()
              else
                let
                  val hj = Vector.sub (hypVec, j - 1)
                  val isEq = (ri = hj)
                  val subCost = Array.sub (dp, idx (i - 1, j - 1)) + (if isEq then 0 else 1)
                  val delCost = Array.sub (dp, idx (i - 1, j)) + 1
                  val insCost = Array.sub (dp, idx (i, j - 1)) + 1
                  val (bestCost, bestOp) =
                    if subCost <= delCost andalso subCost <= insCost then
                      (subCost, if isEq then 0 else 1)
                    else if delCost <= insCost then
                      (delCost, 2)
                    else
                      (insCost, 3)
                in
                  Array.update (dp, idx (i, j), bestCost);
                  Array.update (bt, idx (i, j), bestOp);
                  col (j + 1)
                end
          in
            col 1;
            fill (i + 1)
          end

      val () = initRow 0
      val () = initCol 0
      val () = fill 1

      fun trace (i, j, subs, ins, dels, hits, ops) =
        if i = 0 andalso j = 0 then
          let
            val counts : edit_counts = {
              substitutions = subs,
              insertions = ins,
              deletions = dels,
              hits = hits,
              refLen = m
            }
            val errs = subs + ins + dels
            val rate =
              if m = 0 then (if n = 0 then 0.0 else 1.0)
              else Real.fromInt errs / Real.fromInt m
          in
            {rate = rate, counts = counts, alignment = ops}
          end
        else if i = 0 then
          trace (0, j - 1, subs, ins + 1, dels, hits,
            NlpSimilarity.Insert (Vector.sub (hypVec, j - 1)) :: ops)
        else if j = 0 then
          trace (i - 1, 0, subs, ins, dels + 1, hits,
            NlpSimilarity.Delete (Vector.sub (refVec, i - 1)) :: ops)
        else
          case Array.sub (bt, idx (i, j)) of
            0 =>
              trace (i - 1, j - 1, subs, ins, dels, hits + 1,
                NlpSimilarity.Match (Vector.sub (refVec, i - 1)) :: ops)
          | 1 =>
              trace (i - 1, j - 1, subs + 1, ins, dels, hits,
                NlpSimilarity.Substitute (Vector.sub (refVec, i - 1), Vector.sub (hypVec, j - 1)) :: ops)
          | 2 =>
              trace (i - 1, j, subs, ins, dels + 1, hits,
                NlpSimilarity.Delete (Vector.sub (refVec, i - 1)) :: ops)
          | _ =>
              trace (i, j - 1, subs, ins + 1, dels, hits,
                NlpSimilarity.Insert (Vector.sub (hypVec, j - 1)) :: ops)
    in
      trace (m, n, 0, 0, 0, 0, [])
    end

  fun editCountsLinear (refVec : string vector, hypVec : string vector) : edit_counts =
    let
      val m = Vector.length refVec
      val n = Vector.length hypVec
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, m)
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
      val prev = Array.tabulate (n + 1, fn j => (j, 0, j, 0, 0))
      val curr = Array.array (n + 1, (0, 0, 0, 0, 0))
      fun fill i =
        if i > m then
          let val (_, s, ins, d, h) = Array.sub (prev, n)
          in {substitutions = s, insertions = ins, deletions = d, hits = h, refLen = m} end
        else
          let
            val ri = Vector.sub (refVec, i - 1)
            val () = Array.update (curr, 0, (i, 0, 0, i, 0))
            fun col j =
              if j > n then ()
              else
                let
                  val hj = Vector.sub (hypVec, j - 1)
                  val isEq = (ri = hj)
                  val (pc, ps, pi, pd, ph) = Array.sub (prev, j - 1)
                  val subCost = pc + (if isEq then 0 else 1)
                  val (dc, ds, di, dd, dh) = Array.sub (prev, j)
                  val delCost = dc + 1
                  val (ic, is_, ii, id_, ih) = Array.sub (curr, j - 1)
                  val insCost = ic + 1
                  val best =
                    if subCost <= delCost andalso subCost <= insCost then
                      if isEq then (subCost, ps, pi, pd, ph + 1)
                      else (subCost, ps + 1, pi, pd, ph)
                    else if delCost <= insCost then
                      (delCost, ds, di, dd + 1, dh)
                    else
                      (insCost, is_, ii + 1, id_, ih)
                in
                  Array.update (curr, j, best);
                  col (j + 1)
                end
          in
            col 1;
            Array.copy {src = curr, dst = prev, di = 0};
            fill (i + 1)
          end
    in
      fill 1
    end

  fun wer ({ref = r, hyp = h} : {ref : string list, hyp : string list}) : error_rate_result =
    editRateVec (Vector.fromList r, Vector.fromList h)

  fun werCorpus (pairs : (string list * string list) list) : {rate : real, counts : edit_counts} =
    let
      val (s, i, d, h, n) =
        List.foldl (fn ((refToks, hypToks), (sa, ia, da, ha, na)) =>
          let val c = editCountsLinear (Vector.fromList refToks, Vector.fromList hypToks)
          in
            (sa + #substitutions c, ia + #insertions c, da + #deletions c,
             ha + #hits c, na + #refLen c)
          end) (0, 0, 0, 0, 0) pairs
      val rate =
        if n = 0 then (if i = 0 then 0.0 else 1.0)
        else Real.fromInt (s + i + d) / Real.fromInt n
    in
      {
        rate = rate,
        counts = {substitutions = s, insertions = i, deletions = d, hits = h, refLen = n}
      }
    end

  fun utf8CharStrings (s : string) : string vector =
    Vector.fromList (List.map Utf8.encode (Utf8.explode s))

  fun cer ({ref = r, hyp = h} : {ref : string, hyp : string}) : error_rate_result =
    editRateVec (utf8CharStrings r, utf8CharStrings h)

  (* ---- Classification Metrics ---- *)

  fun classificationMetrics ({gold, pred} : {gold : string list, pred : string list}) : classification_report =
    let
      val nGold = List.length gold
      val nPred = List.length pred
      val _ =
        if nGold = 0 then
          NlpError.fail (NlpError.Format, "classificationMetrics requires non-empty label lists")
        else if nGold <> nPred then
          NlpError.fail (
            NlpError.Format,
            "classificationMetrics gold length (" ^ Int.toString nGold
            ^ ") differs from pred length (" ^ Int.toString nPred ^ ")"
          )
        else ()

      val labelSet =
        List.foldl (fn (lbl, s) => StringSet.add (s, lbl))
          (List.foldl (fn (lbl, s) => StringSet.add (s, lbl)) StringSet.empty gold)
          pred
      val labels = Vector.fromList (StringSet.toList labelSet)
      val numLabels = Vector.length labels
      val () =
        if numLabels > 4096 then
          NlpError.fail (
            NlpError.LimitExceeded,
            "classificationMetrics label count (" ^ Int.toString numLabels ^ ") exceeds confusion matrix cap 4096"
          )
        else ()
      val labelIdx =
        Vector.foldli (fn (i, lbl, m) => StringMap.insert (m, lbl, i)) StringMap.empty labels

      val cm = Array.array (numLabels * numLabels, 0)
      fun addPairs ([], []) = ()
        | addPairs (g :: gs, p :: ps) =
            let
              val gi = StringMap.lookup (labelIdx, g)
              val pi = StringMap.lookup (labelIdx, p)
              val k = gi * numLabels + pi
            in
              Array.update (cm, k, Array.sub (cm, k) + 1);
              addPairs (gs, ps)
            end
        | addPairs _ = ()
      val () = addPairs (gold, pred)

      val confusion =
        Vector.tabulate (numLabels, fn r =>
          Vector.tabulate (numLabels, fn c => Array.sub (cm, r * numLabels + c)))

      val rowSums =
        Vector.tabulate (numLabels, fn r =>
          let val row = Vector.sub (confusion, r)
          in Vector.foldl (op +) 0 row end)
      val colSums =
        Vector.tabulate (numLabels, fn c =>
          let
            fun sumR (r, acc) =
              if r >= numLabels then acc
              else sumR (r + 1, acc + Vector.sub (Vector.sub (confusion, r), c))
          in
            sumR (0, 0)
          end)

      val totalCorrect =
        let
          fun diag (i, acc) =
            if i >= numLabels then acc
            else diag (i + 1, acc + Vector.sub (Vector.sub (confusion, i), i))
        in
          diag (0, 0)
        end

      val perClass =
        List.tabulate (numLabels, fn c =>
          let
            val tp = Vector.sub (Vector.sub (confusion, c), c)
            val support = Vector.sub (rowSums, c)
            val predCount = Vector.sub (colSums, c)
            val {precision, recall, f1} = prfFromCounts (tp, predCount, support)
          in
            {
              label = Vector.sub (labels, c),
              precision = precision,
              recall = recall,
              f1 = f1,
              support = support
            }
          end)

      val nReal = Real.fromInt nGold
      val accuracy = Real.fromInt totalCorrect / nReal
      val macroF1 =
        (List.foldl (fn (cmItem : class_metrics, acc) => acc + #f1 cmItem) 0.0 perClass)
        / Real.fromInt numLabels
      val weightedF1 =
        (List.foldl (fn (cmItem : class_metrics, acc) =>
          acc + Real.fromInt (#support cmItem) * #f1 cmItem) 0.0 perClass) / nReal

      val pe =
        let
          fun sumRC (i, acc) =
            if i >= numLabels then acc
            else
              let
                val rs = Real.fromInt (Vector.sub (rowSums, i))
                val cs = Real.fromInt (Vector.sub (colSums, i))
              in
                sumRC (i + 1, acc + rs * cs)
              end
        in
          sumRC (0, 0.0) / (nReal * nReal)
        end
      val kappa =
        if Real.abs (1.0 - pe) < 1e~12 then 1.0
        else (accuracy - pe) / (1.0 - pe)
    in
      {
        accuracy = accuracy,
        macroF1 = macroF1,
        microF1 = accuracy,
        weightedF1 = weightedF1,
        kappa = kappa,
        labels = labels,
        confusion = confusion,
        perClass = perClass
      }
    end

  (* ---- Span F1 ---- *)

  structure SpanSet = OrdSetFn (
    struct
      type ord_key = string * int * int
      fun compare ((l1, s1, e1), (l2, s2, e2)) =
        case String.compare (l1, l2) of
          EQUAL =>
            (case Int.compare (s1, s2) of
               EQUAL => Int.compare (e1, e2)
             | ord => ord)
        | ord => ord
    end)

  fun spanTuple (sp : NlpTag.entity_span) : string * int * int =
    (#label sp, #startToken sp, #endToken sp)

  fun spanF1 ({gold, pred} : {gold : NlpTag.entity_span list list, pred : NlpTag.entity_span list list}) : prf =
    let
      val _ =
        if List.length gold <> List.length pred then
          NlpError.fail (
            NlpError.Format,
            "spanF1 gold sentence count differs from pred sentence count"
          )
        else ()
      fun step ([], [], tp, gTot, pTot) = prfFromCounts (tp, pTot, gTot)
        | step (gList :: gs, pList :: ps, tp, gTot, pTot) =
            let
              val gSet = List.foldl (fn (sp, s) => SpanSet.add (s, spanTuple sp)) SpanSet.empty gList
              val pSet = List.foldl (fn (sp, s) => SpanSet.add (s, spanTuple sp)) SpanSet.empty pList
              val inter =
                SpanSet.foldl (fn (k, c) => if SpanSet.member (gSet, k) then c + 1 else c) 0 pSet
            in
              step (gs, ps, tp + inter, gTot + SpanSet.size gSet, pTot + SpanSet.size pSet)
            end
        | step _ = prfFromCounts (0, 0, 0)
    in
      step (gold, pred, 0, 0, 0)
    end

  fun docSpanF1 ({gold, pred} : {gold : NlpDoc.t list, pred : NlpDoc.t list}) : prf =
    let
      fun docToSpans (d : NlpDoc.t) : NlpTag.entity_span list =
        Vector.foldr (fn (e : NlpDoc.entity, acc) =>
          {label = #label e, startToken = #startToken e, endToken = #endToken e} :: acc)
          [] (NlpDoc.entities d)
    in
      spanF1 {gold = List.map docToSpans gold, pred = List.map docToSpans pred}
    end

  (* ---- UAS / LAS ---- *)

  fun uasLas ({gold, pred} : {gold : NlpDoc.t list, pred : NlpDoc.t list}) : dep_score =
    let
      val _ =
        if List.length gold <> List.length pred then
          NlpError.fail (NlpError.Format, "uasLas gold and pred document counts differ")
        else ()
      fun loop ([], [], tot, uasOk, lasOk) =
            let
              val uas = if tot = 0 then 0.0 else Real.fromInt uasOk / Real.fromInt tot
              val las = if tot = 0 then 0.0 else Real.fromInt lasOk / Real.fromInt tot
            in
              {uas = uas, las = las, totalTokens = tot,
               unlabeledCorrect = uasOk, labeledCorrect = lasOk}
            end
        | loop (gd :: gds, pd :: pds, tot, uasOk, lasOk) =
            let
              val gToks = NlpDoc.tokens gd
              val pToks = NlpDoc.tokens pd
              val n = Vector.length gToks
              val _ =
                if n <> Vector.length pToks then
                  NlpError.fail (NlpError.Format, "uasLas token count mismatch within document")
                else ()
              fun tokLoop (i, tAcc, uAcc, lAcc) =
                if i >= n then (tAcc, uAcc, lAcc)
                else
                  let
                    val gt = Vector.sub (gToks, i)
                    val pt = Vector.sub (pToks, i)
                  in
                    case #head gt of
                      NONE => tokLoop (i + 1, tAcc, uAcc, lAcc)
                    | SOME gh =>
                        let
                          val uHit = (#head pt = SOME gh)
                          val lHit = uHit andalso (#deprel gt = #deprel pt)
                        in
                          tokLoop (
                            i + 1,
                            tAcc + 1,
                            uAcc + (if uHit then 1 else 0),
                            lAcc + (if lHit then 1 else 0)
                          )
                        end
                  end
              val (t', u', l') = tokLoop (0, tot, uasOk, lasOk)
            in
              loop (gds, pds, t', u', l')
            end
        | loop _ = {uas = 0.0, las = 0.0, totalTokens = 0, unlabeledCorrect = 0, labeledCorrect = 0}
    in
      loop (gold, pred, 0, 0, 0)
    end

  fun uasLasConllu
      ({gold, pred} : {gold : NlpCorpus.conllu_sentence list, pred : NlpCorpus.conllu_sentence list})
      : dep_score =
    let
      val _ =
        if List.length gold <> List.length pred then
          NlpError.fail (NlpError.Format, "uasLasConllu gold and pred sentence counts differ")
        else ()
      fun wordTokens (s : NlpCorpus.conllu_sentence) : NlpCorpus.conllu_token vector =
        Vector.fromList (Vector.foldr (fn (t : NlpCorpus.conllu_token, acc) =>
          case #id t of
            NlpCorpus.WordId _ => t :: acc
          | _ => acc) [] (#tokens s))
      fun loop ([], [], tot, uasOk, lasOk) =
            let
              val uas = if tot = 0 then 0.0 else Real.fromInt uasOk / Real.fromInt tot
              val las = if tot = 0 then 0.0 else Real.fromInt lasOk / Real.fromInt tot
            in
              {uas = uas, las = las, totalTokens = tot,
               unlabeledCorrect = uasOk, labeledCorrect = lasOk}
            end
        | loop (gs :: gss, ps :: pss, tot, uasOk, lasOk) =
            let
              val gToks = wordTokens gs
              val pToks = wordTokens ps
              val n = Vector.length gToks
              val _ =
                if n <> Vector.length pToks then
                  NlpError.fail (NlpError.Format, "uasLasConllu word token count mismatch within sentence")
                else ()
              fun tokLoop (i, tAcc, uAcc, lAcc) =
                if i >= n then (tAcc, uAcc, lAcc)
                else
                  let
                    val gt = Vector.sub (gToks, i)
                    val pt = Vector.sub (pToks, i)
                  in
                    case #head gt of
                      NONE => tokLoop (i + 1, tAcc, uAcc, lAcc)
                    | SOME gh =>
                        let
                          val uHit = (#head pt = SOME gh)
                          val lHit = uHit andalso (#deprel gt = #deprel pt)
                        in
                          tokLoop (
                            i + 1,
                            tAcc + 1,
                            uAcc + (if uHit then 1 else 0),
                            lAcc + (if lHit then 1 else 0)
                          )
                        end
                  end
              val (t', u', l') = tokLoop (0, tot, uasOk, lasOk)
            in
              loop (gss, pss, t', u', l')
            end
        | loop _ = {uas = 0.0, las = 0.0, totalTokens = 0, unlabeledCorrect = 0, labeledCorrect = 0}
    in
      loop (gold, pred, 0, 0, 0)
    end

  (* ---- Perplexity ---- *)

  fun perplexity (probs : real list) : real =
    if List.null probs then
      NlpError.fail (NlpError.Format, "perplexity requires a non-empty probability list")
    else
      let
        val (logSum, count) =
          List.foldl (fn (p, (acc, k)) =>
            if not (Real.isFinite p) orelse p <= 0.0 orelse p > 1.0 then
              NlpError.fail (
                NlpError.Format,
                "perplexity probability must be in (0.0, 1.0]"
              )
            else
              (acc + Math.ln p, k + 1)) (0.0, 0) probs
      in
        Math.exp (~logSum / Real.fromInt count)
      end

  fun perplexityFromLogProbs (logProbs : real list) : real =
    if List.null logProbs then
      NlpError.fail (NlpError.Format, "perplexityFromLogProbs requires a non-empty list")
    else
      let
        val (logSum, count) =
          List.foldl (fn (lp, (acc, k)) =>
            if not (Real.isFinite lp) orelse lp > 0.0 then
              NlpError.fail (
                NlpError.Format,
                "perplexityFromLogProbs log probability must be <= 0.0 and finite"
              )
            else
              (acc + lp, k + 1)) (0.0, 0) logProbs
      in
        Math.exp (~logSum / Real.fromInt count)
      end
end
