(* libraries: test/unit collections unicode regex json nlp *)
(* Unit tests for NlpTag: BIO/BILOU/IOBES codecs, Averaged Structured Perceptron,
   HMM, Linear-Chain CRF (L-BFGS + L2), Gazetteer, and PcreLite entity matcher (M10). *)
structure NlpTagTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure E = NlpError
  structure L = NlpLimits
  structure S = NlpSpan
  structure T = NlpTag

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun accuracy (preds : string vector list, golds : string vector list) : real =
    let
      fun step ([], [], ok, tot) =
            if tot = 0 then 1.0 else Real.fromInt ok / Real.fromInt tot
        | step (p :: ps, g :: gs, ok, tot) =
            let
              val n = Vector.length g
              fun cnt (i, c) =
                if i >= n then c
                else cnt (i + 1, if Vector.sub (p, i) = Vector.sub (g, i) then c + 1 else c)
            in
              step (ps, gs, ok + cnt (0, 0), tot + n)
            end
        | step _ = 0.0
    in
      step (preds, golds, 0, 0)
    end

  fun testTagsets () =
    let
      fun allUnique xs =
        let val s = List.foldl (fn (x, st) => StringSet.add (st, x)) StringSet.empty xs
        in StringSet.size s = List.length xs end
    in
      check ("uposTags has 17 unique tags",
        List.length T.uposTags = 17
        andalso allUnique T.uposTags
        andalso List.exists (fn t => t = "NOUN") T.uposTags
        andalso List.exists (fn t => t = "VERB") T.uposTags
        andalso List.exists (fn t => t = "PROPN") T.uposTags
        andalso List.exists (fn t => t = "PUNCT") T.uposTags);
      check ("ptbTags has 45 unique tags",
        List.length T.ptbTags = 45
        andalso allUnique T.ptbTags
        andalso List.exists (fn t => t = "NNP") T.ptbTags
        andalso List.exists (fn t => t = "VBZ") T.ptbTags
        andalso List.exists (fn t => t = "-LRB-") T.ptbTags
        andalso List.exists (fn t => t = "``") T.ptbTags)
    end

  fun testEntityCodecs () =
    let
      val spans : T.entity_span list = [
        {label = "PER", startToken = 0, endToken = 2},
        {label = "PER", startToken = 2, endToken = 3},
        {label = "LOC", startToken = 4, endToken = 7}
      ]
      val bio = T.encodeEntities T.BIO 8 spans
      val bilou = T.encodeEntities T.BILOU 8 spans
      val iobes = T.encodeEntities T.IOBES 8 spans

      val malformedBio = Vector.fromList ["I-ORG", "I-ORG", "B-PER", "I-LOC", "O", "B-MISC"]
      val malformedBilou = Vector.fromList ["L-ORG", "I-PER", "L-PER", "B-LOC"]
    in
      check ("BIO encoding matches expected tags",
        bio = Vector.fromList ["B-PER", "I-PER", "B-PER", "O", "B-LOC", "I-LOC", "I-LOC", "O"]);
      check ("BILOU encoding matches expected tags",
        bilou = Vector.fromList ["B-PER", "L-PER", "U-PER", "O", "B-LOC", "I-LOC", "L-LOC", "O"]);
      check ("IOBES encoding matches expected tags",
        iobes = Vector.fromList ["B-PER", "E-PER", "S-PER", "O", "B-LOC", "I-LOC", "E-LOC", "O"]);
      check ("BIO/BILOU/IOBES decode round-trip exactly",
        T.decodeEntities T.BIO bio = spans
        andalso T.decodeEntities T.BILOU bilou = spans
        andalso T.decodeEntities T.IOBES iobes = spans);
      check ("empty token sequence round-trips",
        T.encodeEntities T.BIO 0 [] = Vector.fromList []
        andalso T.decodeEntities T.IOBES (Vector.fromList []) = []);
      check ("malformed BIO sequence recovers cleanly",
        T.decodeEntities T.BIO malformedBio = [
          {label = "ORG", startToken = 0, endToken = 2},
          {label = "PER", startToken = 2, endToken = 3},
          {label = "LOC", startToken = 3, endToken = 4},
          {label = "MISC", startToken = 5, endToken = 6}
        ]);
      check ("malformed BILOU sequence recovers cleanly",
        T.decodeEntities T.BILOU malformedBilou = [
          {label = "ORG", startToken = 0, endToken = 1},
          {label = "PER", startToken = 1, endToken = 3},
          {label = "LOC", startToken = 3, endToken = 4}
        ]);
      raises ("encodeEntities rejects empty label", isErr E.Format, fn () =>
        T.encodeEntities T.BIO 3 [{label = "", startToken = 0, endToken = 1}]);
      raises ("encodeEntities rejects out of bounds span", isErr E.Format, fn () =>
        T.encodeEntities T.BIO 3 [{label = "PER", startToken = 1, endToken = 4}]);
      raises ("encodeEntities rejects empty/reversed span", isErr E.Format, fn () =>
        T.encodeEntities T.BIO 3 [{label = "PER", startToken = 2, endToken = 2}]);
      raises ("encodeEntities rejects overlapping spans", isErr E.Format, fn () =>
        T.encodeEntities T.BIO 4 [
          {label = "PER", startToken = 0, endToken = 2},
          {label = "LOC", startToken = 1, endToken = 3}
        ]);
      raises ("encodeEntities enforces maxTokens limit", isErr E.LimitExceeded, fn () =>
        T.encodeEntities T.BIO (#maxTokens L.defaults + 1) [])
    end

  val posTrain : (string vector * string vector) list =
    List.map (fn (ws, ts) => (Vector.fromList ws, Vector.fromList ts)) [
      (["The", "big", "dog", "barks", "loudly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["A", "small", "cat", "sleeps", "quietly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["The", "red", "fox", "jumps", "quickly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["A", "tall", "boy", "walks", "slowly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["The", "fast", "car", "stopped", "suddenly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["Alice", "visited", "Paris", "with", "2", "friends", "."], ["PROPN", "VERB", "PROPN", "ADP", "NUM", "NOUN", "PUNCT"]),
      (["Bob", "traveled", "to", "Berlin", "in", "2024", "."], ["PROPN", "VERB", "ADP", "PROPN", "ADP", "NUM", "PUNCT"]),
      (["Carol", "bought", "3", "books", "in", "London", "."], ["PROPN", "VERB", "NUM", "NOUN", "ADP", "PROPN", "PUNCT"]),
      (["David", "saw", "5", "birds", "near", "Rome", "."], ["PROPN", "VERB", "NUM", "NOUN", "ADP", "PROPN", "PUNCT"]),
      (["The", "students", "are", "reading", "new", "books", "."], ["DET", "NOUN", "AUX", "VERB", "ADJ", "NOUN", "PUNCT"]),
      (["A", "teacher", "was", "writing", "long", "notes", "."], ["DET", "NOUN", "AUX", "VERB", "ADJ", "NOUN", "PUNCT"]),
      (["The", "engineers", "built", "10", "bridges", "."], ["DET", "NOUN", "VERB", "NUM", "NOUN", "PUNCT"]),
      (["Mary", "plays", "tennis", "with", "John", "."], ["PROPN", "VERB", "NOUN", "ADP", "PROPN", "PUNCT"]),
      (["Peter", "likes", "music", "in", "Vienna", "."], ["PROPN", "VERB", "NOUN", "ADP", "PROPN", "PUNCT"]),
      (["The", "old", "house", "stands", "near", "Madrid", "."], ["DET", "ADJ", "NOUN", "VERB", "ADP", "PROPN", "PUNCT"]),
      (["A", "young", "girl", "painted", "4", "pictures", "."], ["DET", "ADJ", "NOUN", "VERB", "NUM", "NOUN", "PUNCT"])
    ]

  val posEval : (string vector * string vector) list =
    List.map (fn (ws, ts) => (Vector.fromList ws, Vector.fromList ts)) [
      (["The", "brown", "bear", "chases", "swiftly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["A", "clever", "girl", "studied", "calmly", "."], ["DET", "ADJ", "NOUN", "VERB", "ADV", "PUNCT"]),
      (["Elena", "drove", "to", "Prague", "with", "7", "bags", "."], ["PROPN", "VERB", "ADP", "PROPN", "ADP", "NUM", "NOUN", "PUNCT"]),
      (["The", "workers", "are", "building", "tall", "towers", "."], ["DET", "NOUN", "AUX", "VERB", "ADJ", "NOUN", "PUNCT"])
    ]

  val nerTrain : (string vector * string vector) list =
    List.map (fn (ws, ts) => (Vector.fromList ws, Vector.fromList ts)) [
      (["Alice", "Smith", "works", "at", "Acme", "Corp", "in", "New", "York", "."],
       ["B-PER", "I-PER", "O", "O", "B-ORG", "I-ORG", "O", "B-LOC", "I-LOC", "O"]),
      (["Bob", "Jones", "joined", "Beta", "Labs", "in", "San", "Francisco", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "I-LOC", "O"]),
      (["Carol", "White", "visited", "Gamma", "Inc", "in", "Los", "Angeles", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "I-LOC", "O"]),
      (["David", "Brown", "founded", "Delta", "Systems", "in", "Boston", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Emma", "Green", "works", "at", "Omega", "Corp", "in", "Paris", "."],
       ["B-PER", "I-PER", "O", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Frank", "Miller", "joined", "Sigma", "Labs", "in", "London", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Grace", "Lee", "visited", "Apex", "Inc", "in", "Berlin", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Henry", "Clark", "founded", "Nova", "Systems", "in", "Tokyo", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["In", "New", "York", "Alice", "Smith", "met", "Bob", "Jones", "."],
       ["O", "B-LOC", "I-LOC", "B-PER", "I-PER", "O", "B-PER", "I-PER", "O"]),
      (["In", "San", "Francisco", "Carol", "White", "met", "Emma", "Green", "."],
       ["O", "B-LOC", "I-LOC", "B-PER", "I-PER", "O", "B-PER", "I-PER", "O"]),
      (["Yesterday", "David", "Brown", "visited", "Acme", "Corp", "in", "Boston", "."],
       ["O", "B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Today", "Frank", "Miller", "met", "Grace", "Lee", "in", "London", "."],
       ["O", "B-PER", "I-PER", "O", "B-PER", "I-PER", "O", "B-LOC", "O"]),
      (["Mark", "Wilson", "leads", "Theta", "Corp", "in", "Paris", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"]),
      (["Sarah", "Davis", "joined", "Kappa", "Labs", "in", "Tokyo", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"])
    ]

  val nerEval : (string vector * string vector) list =
    List.map (fn (ws, ts) => (Vector.fromList ws, Vector.fromList ts)) [
      (["Ivan", "Taylor", "works", "at", "Zeta", "Corp", "in", "New", "York", "."],
       ["B-PER", "I-PER", "O", "O", "B-ORG", "I-ORG", "O", "B-LOC", "I-LOC", "O"]),
      (["Julia", "Adams", "joined", "Orion", "Labs", "in", "Madrid", "."],
       ["B-PER", "I-PER", "O", "B-ORG", "I-ORG", "O", "B-LOC", "O"])
    ]

  fun testModelsOnPosAndNer () =
    let
      val pPos = T.trainPerceptron {epochs = 12, seed = 0w17} posTrain
      val hPos = T.trainHmm {smoothing = 0.05} posTrain
      val cPos = T.trainCrf {l2 = 0.1, maxIter = 40} posTrain

      val posTrainGolds = List.map #2 posTrain
      val posEvalGolds = List.map #2 posEval

      val pPosTrainAcc = accuracy (List.map (fn (w, _) => T.tagPerceptron pPos w) posTrain, posTrainGolds)
      val pPosEvalAcc = accuracy (List.map (fn (w, _) => T.tagPerceptron pPos w) posEval, posEvalGolds)
      val hPosTrainAcc = accuracy (List.map (fn (w, _) => T.tagHmm hPos w) posTrain, posTrainGolds)
      val hPosEvalAcc = accuracy (List.map (fn (w, _) => T.tagHmm hPos w) posEval, posEvalGolds)
      val cPosTrainAcc = accuracy (List.map (fn (w, _) => T.tagCrf cPos w) posTrain, posTrainGolds)
      val cPosEvalAcc = accuracy (List.map (fn (w, _) => T.tagCrf cPos w) posEval, posEvalGolds)

      val pNer = T.trainPerceptron {epochs = 15, seed = 0w99} nerTrain
      val hNer = T.trainHmm {smoothing = 0.05} nerTrain
      val cNer = T.trainCrf {l2 = 0.1, maxIter = 40} nerTrain

      val nerTrainGolds = List.map #2 nerTrain
      val nerEvalGolds = List.map #2 nerEval

      val pNerEvalAcc = accuracy (List.map (fn (w, _) => T.tagPerceptron pNer w) nerEval, nerEvalGolds)
      val hNerEvalAcc = accuracy (List.map (fn (w, _) => T.tagHmm hNer w) nerEval, nerEvalGolds)
      val cNerEvalAcc = accuracy (List.map (fn (w, _) => T.tagCrf cNer w) nerEval, nerEvalGolds)

      val nerTest0 = #1 (List.nth (nerEval, 0))
      val nerSpansCrf = T.decodeEntities T.BIO (T.tagCrf cNer nerTest0)
      val nerSpansPerc = T.decodeEntities T.BIO (T.tagPerceptron pNer nerTest0)
      val expectedSpans0 : T.entity_span list = [
        {label = "PER", startToken = 0, endToken = 2},
        {label = "ORG", startToken = 4, endToken = 6},
        {label = "LOC", startToken = 7, endToken = 9}
      ]
    in
      check ("Perceptron POS train >= 0.98 and eval >= 0.85",
        pPosTrainAcc >= 0.98 andalso pPosEvalAcc >= 0.85);
      check ("HMM POS train >= 0.98 and eval >= 0.80",
        hPosTrainAcc >= 0.98 andalso hPosEvalAcc >= 0.80);
      check ("CRF POS train >= 0.98 and eval >= 0.90",
        cPosTrainAcc >= 0.98 andalso cPosEvalAcc >= 0.90);
      check ("Perceptron NER eval >= 0.90",
        pNerEvalAcc >= 0.90 andalso nerSpansPerc = expectedSpans0);
      check ("HMM NER eval >= 0.75",
        hNerEvalAcc >= 0.75);
      check ("CRF NER eval >= 0.95 and exact entity spans",
        cNerEvalAcc >= 0.95 andalso nerSpansCrf = expectedSpans0);
      check ("empty input vector returns empty tag vector",
        T.tagPerceptron pPos (Vector.fromList []) = Vector.fromList []
        andalso T.tagHmm hPos (Vector.fromList []) = Vector.fromList []
        andalso T.tagCrf cPos (Vector.fromList []) = Vector.fromList []);
      check ("training accuracy on NER training set is 100% for Perceptron and CRF",
        accuracy (List.map (fn (w, _) => T.tagPerceptron pNer w) nerTrain, nerTrainGolds) >= 0.99
        andalso accuracy (List.map (fn (w, _) => T.tagCrf cNer w) nerTrain, nerTrainGolds) >= 0.99)
    end

  fun testCrfLbfgsObjectiveAndL2 () =
    let
      (* Verify that L-BFGS monotonically reduces the CRF + L2 objective across
         maxIter = 1, 3, 15, and that larger L2 shrinks parameter norms. *)
      fun crfModelNormSq (jsonStr : string) : real =
        let
          val obj = Json.parse jsonStr
          fun sumArr name =
            case Json.getField (name, obj) of
              SOME (Json.Array xs) =>
                List.foldl (fn (v, a) =>
                  case Json.toReal v of SOME r => a + r * r | NONE => a) 0.0 xs
            | _ => 0.0
          val featSum =
            case Json.getField ("features", obj) of
              SOME (Json.Array fs) =>
                List.foldl (fn (fObj, a) =>
                  case Json.getField ("w", fObj) of
                    SOME (Json.Array ws) =>
                      List.foldl (fn (v, a2) =>
                        case Json.toReal v of SOME r => a2 + r * r | NONE => a2) a ws
                  | _ => a) 0.0 fs
            | _ => 0.0
        in
          sumArr "start" + sumArr "end" + sumArr "trans" + featSum
        end

      (* Compute exact negative log-likelihood + L2/2 * ||w||^2 on a toy corpus
         using the serialized CRF weights to confirm objective decrease. *)
      val toyCorpus : (string vector * string vector) list = [
        (Vector.fromList ["a", "b"], Vector.fromList ["X", "Y"]),
        (Vector.fromList ["c", "b"], Vector.fromList ["X", "Y"]),
        (Vector.fromList ["b", "a"], Vector.fromList ["Y", "X"])
      ]
      val l2 = 0.05

      fun logSumExpList xs =
        let
          val m = List.foldl Real.max (hd xs) (tl xs)
          val s = List.foldl (fn (x, a) => a + Math.exp (x - m)) 0.0 xs
        in
          m + Math.ln s
        end

      fun evalToyObj (crfJson : string) : real =
        let
          val obj = Json.parse crfJson
          fun getReals name =
            case Json.getField (name, obj) of
              SOME (Json.Array xs) =>
                Vector.fromList (List.map (fn v => valOf (Json.toReal v)) xs)
            | _ => Vector.fromList []
          val tags =
            case Json.getField ("tags", obj) of
              SOME (Json.Array xs) => Vector.fromList (List.map (fn v => valOf (Json.toStringVal v)) xs)
            | _ => Vector.fromList []
          val numT = Vector.length tags
          val startW = getReals "start"
          val endW = getReals "end"
          val transW = getReals "trans"
          val featMap =
            case Json.getField ("features", obj) of
              SOME (Json.Array fs) =>
                List.foldl (fn (fObj, m) =>
                  let
                    val fname = valOf (Json.toStringVal (valOf (Json.getField ("f", fObj))))
                    val ws =
                      case Json.getField ("w", fObj) of
                        SOME (Json.Array vs) => Vector.fromList (List.map (fn v => valOf (Json.toReal v)) vs)
                      | _ => Vector.fromList []
                  in
                    StringMap.insert (m, fname, ws)
                  end) StringMap.empty fs
            | _ => StringMap.empty

          fun tagIdx t =
            let
              fun go i = if Vector.sub (tags, i) = t then i else go (i + 1)
            in go 0 end

          (* Exact partition function Z by brute-force enumeration over all T^n sequences *)
          fun sentNll (ws, ts) =
            let
              val n = Vector.length ws
              fun shapeChar cp =
                let val cat = CodePoint.category cp; val maj = CodePoint.major cat
                in if cat = CodePoint.UppercaseLetter orelse cat = CodePoint.TitlecaseLetter then #"X"
                   else if maj = CodePoint.Letter then #"x"
                   else if maj = CodePoint.Number then #"d"
                   else #"*"
                end
              fun wAt i = Vector.sub (ws, i)
              fun emitAt (i, t) =
                let
                  val w = wAt i
                  val lw = CaseFold.toLowerString w
                  val prev = if i > 0 then CaseFold.toLowerString (wAt (i - 1)) else "<BOS>"
                  val next = if i + 1 < n then CaseFold.toLowerString (wAt (i + 1)) else "<EOS>"
                  val cands = [
                    "bias", "w0=" ^ w, "lw0=" ^ lw,
                    "sh0=" ^ String.implode (List.map (fn c => shapeChar (Char.ord c)) (String.explode w)),
                    "ssh0=x",
                    "p1=" ^ String.substring (lw, 0, 1),
                    "s1=" ^ String.substring (lw, String.size lw - 1, 1),
                    "allLower",
                    if i = 0 then "bos" else "w-1=" ^ wAt (i - 1),
                    if i = n - 1 then "eos" else "w+1=" ^ wAt (i + 1),
                    if i > 0 then "lw-1=" ^ prev else "lw-1=<BOS>",
                    if i + 1 < n then "lw+1=" ^ next else "lw+1=<EOS>",
                    if i > 0 then "bg-1=" ^ prev ^ "|" ^ lw else "",
                    if i + 1 < n then "bg+1=" ^ lw ^ "|" ^ next else "",
                    if i > 0 then "ssh-1=x" else "",
                    if i + 1 < n then "ssh+1=x" else "",
                    if i >= 2 then "w-2=" ^ wAt (i - 2) else "w-2=<BOS>",
                    if i >= 2 then "lw-2=" ^ CaseFold.toLowerString (wAt (i - 2)) else "",
                    if i + 2 < n then "w+2=" ^ wAt (i + 2) else "w+2=<EOS>",
                    if i + 2 < n then "lw+2=" ^ CaseFold.toLowerString (wAt (i + 2)) else ""
                  ]
                in
                  List.foldl (fn (f, acc) =>
                    case StringMap.find (featMap, f) of
                      NONE => acc
                    | SOME v => acc + Vector.sub (v, t)) 0.0 cands
                end
              fun seqScore seq =
                let
                  val s0 = Vector.sub (startW, List.nth (seq, 0))
                  val sE = Vector.sub (endW, List.nth (seq, n - 1))
                  fun loop (i, acc) =
                    if i >= n then acc
                    else
                      let
                        val ti = List.nth (seq, i)
                        val tr = if i > 0 then Vector.sub (transW, List.nth (seq, i - 1) * numT + ti) else 0.0
                      in
                        loop (i + 1, acc + emitAt (i, ti) + tr)
                      end
                in
                  s0 + sE + loop (0, 0.0)
                end
              fun allSeqs 0 = [[]]
                | allSeqs k =
                    List.concat (List.tabulate (numT, fn t =>
                      List.map (fn rest => t :: rest) (allSeqs (k - 1))))
              val logZ = logSumExpList (List.map seqScore (allSeqs n))
              val goldSeq = List.tabulate (n, fn i => tagIdx (Vector.sub (ts, i)))
            in
              logZ - seqScore goldSeq
            end
          val totalNll = List.foldl (fn (p, a) => a + sentNll p) 0.0 toyCorpus
        in
          totalNll + 0.5 * l2 * crfModelNormSq crfJson
        end

      val obj0 = 3.0 * (2.0 * Math.ln 2.0)
      val m1 = T.trainCrf {l2 = l2, maxIter = 1} toyCorpus
      val m3 = T.trainCrf {l2 = l2, maxIter = 3} toyCorpus
      val m20 = T.trainCrf {l2 = l2, maxIter = 20} toyCorpus
      val o1 = evalToyObj (T.saveCrfJson m1)
      val o3 = evalToyObj (T.saveCrfJson m3)
      val o20 = evalToyObj (T.saveCrfJson m20)

      val mWeakReg = T.trainCrf {l2 = 0.001, maxIter = 25} toyCorpus
      val mStrongReg = T.trainCrf {l2 = 10.0, maxIter = 25} toyCorpus
      val mZeroReg = T.trainCrf {l2 = 0.0, maxIter = 15} toyCorpus
      val normWeak = crfModelNormSq (T.saveCrfJson mWeakReg)
      val normStrong = crfModelNormSq (T.saveCrfJson mStrongReg)
    in
      check ("L-BFGS monotonically decreases exact CRF + L2 objective",
        o1 < obj0 andalso o3 < o1 andalso o20 <= o3 + 1e~9);
      check ("L2 regularization shrinks model parameter norm",
        normStrong < normWeak);
      check ("converged CRF fits toyCorpus 100%",
        Real.== (accuracy (List.map (fn (w, _) => T.tagCrf m20 w) toyCorpus, List.map #2 toyCorpus), 1.0)
        andalso Real.== (accuracy (List.map (fn (w, _) => T.tagCrf mZeroReg w) toyCorpus, List.map #2 toyCorpus), 1.0))
    end

  fun testJsonRoundTripAndValidation () =
    let
      val pModel = T.trainPerceptron {epochs = 8, seed = 0w5} posTrain
      val pJson1 = T.savePerceptronJson pModel
      val pLoaded = T.loadPerceptronJson L.defaults pJson1
      val pJson2 = T.savePerceptronJson pLoaded

      val hModel = T.trainHmm {smoothing = 0.25} posTrain
      val hJson1 = T.saveHmmJson hModel
      val hLoaded = T.loadHmmJson L.defaults hJson1
      val hJson2 = T.saveHmmJson hLoaded

      val cModel = T.trainCrf {l2 = 0.2, maxIter = 20} posTrain
      val cJson1 = T.saveCrfJson cModel
      val cLoaded = T.loadCrfJson L.defaults cJson1
      val cJson2 = T.saveCrfJson cLoaded

      val probe = #1 (List.nth (posEval, 0))
      val tinyBytesLim : L.t = {
        maxInputBytes = 16,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = #maxVocabSize L.strict,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = #maxChartLen L.strict,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
      val tinyVocabLim : L.t = {
        maxInputBytes = #maxInputBytes L.defaults,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = 2,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = #maxChartLen L.strict,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
    in
      check ("Perceptron JSON round-trip is deterministic and preserves predictions",
        pJson1 = pJson2 andalso T.tagPerceptron pModel probe = T.tagPerceptron pLoaded probe);
      check ("HMM JSON round-trip is deterministic and preserves predictions",
        hJson1 = hJson2 andalso T.tagHmm hModel probe = T.tagHmm hLoaded probe);
      check ("CRF JSON round-trip is deterministic and preserves predictions",
        cJson1 = cJson2 andalso T.tagCrf cModel probe = T.tagCrf cLoaded probe);
      raises ("loadPerceptronJson enforces maxInputBytes", isErr E.LimitExceeded, fn () =>
        T.loadPerceptronJson tinyBytesLim pJson1);
      raises ("loadHmmJson enforces maxInputBytes", isErr E.LimitExceeded, fn () =>
        T.loadHmmJson tinyBytesLim hJson1);
      raises ("loadCrfJson enforces maxInputBytes", isErr E.LimitExceeded, fn () =>
        T.loadCrfJson tinyBytesLim cJson1);
      raises ("loadPerceptronJson enforces maxVocabSize", isErr E.LimitExceeded, fn () =>
        T.loadPerceptronJson tinyVocabLim pJson1);
      raises ("loadHmmJson enforces maxVocabSize", isErr E.LimitExceeded, fn () =>
        T.loadHmmJson tinyVocabLim hJson1);
      raises ("loadCrfJson enforces maxVocabSize", isErr E.LimitExceeded, fn () =>
        T.loadCrfJson tinyVocabLim cJson1);
      raises ("loadCrfJson rejects wrong format version", isErr E.Model, fn () =>
        T.loadCrfJson L.defaults pJson1);
      raises ("loadPerceptronJson rejects out-of-range tag index", isErr E.Model, fn () =>
        T.loadPerceptronJson L.defaults
          "{\"format\":\"rune-nlp-perceptron-v1\",\"tags\":[\"A\"],\"bos\":[0],\"eos\":[0],\"trans\":[0],\"features\":[{\"f\":\"bias\",\"w\":[[9,1.0]]}]}");
      raises ("loadHmmJson rejects negative smoothing", isErr E.Model, fn () =>
        T.loadHmmJson L.defaults
          "{\"format\":\"rune-nlp-hmm-v1\",\"smoothing\":-1.0,\"tags\":[\"A\"],\"vocab\":[],\"logInit\":[0],\"logTrans\":[0],\"logUnk\":[0],\"logEmit\":[[]]}");
      raises ("loadCrfJson rejects duplicate tags", isErr E.Model, fn () =>
        T.loadCrfJson L.defaults
          "{\"format\":\"rune-nlp-crf-v1\",\"tags\":[\"A\",\"A\"],\"start\":[0,0],\"end\":[0,0],\"trans\":[0,0,0,0],\"features\":[]}");
      raises ("loadCrfJson rejects trans length mismatch", isErr E.Model, fn () =>
        T.loadCrfJson L.defaults
          "{\"format\":\"rune-nlp-crf-v1\",\"tags\":[\"A\",\"B\"],\"start\":[0,0],\"end\":[0,0],\"trans\":[0],\"features\":[]}");
      raises ("loadHmmJson rejects duplicate vocab entries", isErr E.Model, fn () =>
        T.loadHmmJson L.defaults
          "{\"format\":\"rune-nlp-hmm-v1\",\"smoothing\":1.0,\"tags\":[\"A\"],\"vocab\":[\"x\",\"x\"],\"logInit\":[0],\"logTrans\":[0],\"logUnk\":[0],\"logEmit\":[[]]}");
      raises ("loadHmmJson rejects malformed JSON", isErr E.Format, fn () =>
        T.loadHmmJson L.defaults "{bad");
      raises ("trainPerceptron rejects epochs < 1", isErr E.Format, fn () =>
        T.trainPerceptron {epochs = 0, seed = 0w1} posTrain);
      raises ("trainHmm rejects smoothing <= 0", isErr E.Format, fn () =>
        T.trainHmm {smoothing = 0.0} posTrain);
      raises ("trainCrf rejects negative l2", isErr E.Format, fn () =>
        T.trainCrf {l2 = ~0.1, maxIter = 5} posTrain);
      raises ("trainCrf rejects maxIter < 1", isErr E.Format, fn () =>
        T.trainCrf {l2 = 0.1, maxIter = 0} posTrain);
      raises ("trainPerceptron rejects mismatched token/tag vector length", isErr E.Format, fn () =>
        T.trainPerceptron {epochs = 1, seed = 0w1} [(Vector.fromList ["a", "b"], Vector.fromList ["X"])]);
      raises ("trainHmm rejects empty corpus", isErr E.Format, fn () =>
        T.trainHmm {smoothing = 1.0} [])
    end

  fun testGazetteerAndRegex () =
    let
      val gazCI = T.buildGazetteer {caseSensitive = false, tokenBoundary = true} [
        ("New", "LOC_PART"),
        ("New York", "LOC"),
        ("York City", "LOC_CITY"),
        ("Caf\195\169", "PLACE"),
        ("k", "UNIT")
      ]
      val gazCS = T.buildGazetteer {caseSensitive = true, tokenBoundary = true} [
        ("New York", "LOC"),
        ("Apple", "ORG")
      ]
      val gazSub = T.buildGazetteer {caseSensitive = false, tokenBoundary = false} [
        ("york", "LOC")
      ]

      val text1 = "In new york city and New Yorkshire, visit CAF\195\137 \226\132\170."
      val m1 = T.matchGazetteer gazCI text1
      val mCS = T.matchGazetteer gazCS "Apple in new york vs New York."
      val mSub = T.matchGazetteer gazSub "New Yorkshire"

      val matcher = T.regexMatcher [
        ("\\b[\\w.+-]+@[\\w-]+\\.[\\w.-]+\\b", "EMAIL"),
        ("\\b\\d{4}-\\d{2}-\\d{2}\\b", "DATE"),
        ("(?i:\\$[0-9]+(?:\\.[0-9]{2})?)", "MONEY")
      ]
      val rxText = "Contact alice@example.com on 2026-12-22 for $42.50."
      val rxMatches = matcher rxText
      val gazEmpty = T.buildGazetteer {caseSensitive = true, tokenBoundary = true} []
      val rxEmpty = T.regexMatcher [] "anything"
    in
      check ("empty gazetteer and empty regex rules match nothing",
        T.matchGazetteer gazEmpty "anything" = [] andalso rxEmpty = []);
      check ("case-insensitive boundary-aware gazetteer resolves leftmost-longest and UTF-8 offsets",
        List.length m1 = 4
        andalso #label (List.nth (m1, 0)) = "LOC"
        andalso #text (List.nth (m1, 0)) = "new york"
        andalso S.slice (text1, #span (List.nth (m1, 0))) = "new york"
        andalso #label (List.nth (m1, 1)) = "LOC_PART"
        andalso #text (List.nth (m1, 1)) = "New"
        andalso #label (List.nth (m1, 2)) = "PLACE"
        andalso #text (List.nth (m1, 2)) = "CAF\195\137"
        andalso #label (List.nth (m1, 3)) = "UNIT"
        andalso #text (List.nth (m1, 3)) = "\226\132\170");
      check ("case-sensitive gazetteer skips lowercase match",
        List.length mCS = 2
        andalso #text (List.nth (mCS, 0)) = "Apple"
        andalso #text (List.nth (mCS, 1)) = "New York");
      check ("substring gazetteer matches inside word when tokenBoundary=false",
        List.length mSub = 1 andalso #text (hd mSub) = "York");
      check ("case-insensitive gazetteer handles Greek final sigma and German sharp-s cleanly",
        let
          val gazFold = T.buildGazetteer {caseSensitive = false, tokenBoundary = false} [
            ("\206\191\207\130", "GR"),
            ("Fu\195\159", "DE"),
            ("s", "S")
          ]
          val mGreek = T.matchGazetteer gazFold "\206\159\206\163"
          val mSharp1 = T.matchGazetteer gazFold "FUSS"
          val gazSingleS = T.buildGazetteer {caseSensitive = false, tokenBoundary = false} [("s", "S")]
          val mPartial = T.matchGazetteer gazSingleS "Fu\195\159"
        in
          List.length mGreek = 1 andalso #label (hd mGreek) = "GR"
          andalso List.length mSharp1 = 1 andalso #label (hd mSharp1) = "DE"
          andalso List.null mPartial
        end);
      check ("empty text returns no gazetteer matches",
        T.matchGazetteer gazCI "" = []);
      check ("regexMatcher PcreLite extracts EMAIL, DATE, MONEY with exact spans",
        List.length rxMatches = 3
        andalso #label (List.nth (rxMatches, 0)) = "EMAIL"
        andalso #text (List.nth (rxMatches, 0)) = "alice@example.com"
        andalso #label (List.nth (rxMatches, 1)) = "DATE"
        andalso #text (List.nth (rxMatches, 1)) = "2026-12-22"
        andalso #label (List.nth (rxMatches, 2)) = "MONEY"
        andalso #text (List.nth (rxMatches, 2)) = "$42.50"
        andalso List.all (fn m => S.slice (rxText, #span m) = #text m) rxMatches);
      raises ("buildGazetteer rejects empty phrase", isErr E.Format, fn () =>
        T.buildGazetteer {caseSensitive = true, tokenBoundary = true} [("", "LOC")]);
      raises ("regexMatcher rejects empty label", isErr E.Format, fn () =>
        ignore (T.regexMatcher [("\\d+", "")] "123"));
      raises ("regexMatcher rejects invalid PcreLite pattern", isErr E.Regex, fn () =>
        ignore (T.regexMatcher [("(?<=a+)b", "BAD")]))
    end

  fun testSigExamples () =
    let
      val e1 = List.length T.uposTags = 17 andalso List.exists (fn t => t = "NOUN") T.uposTags
      val e2 = List.length T.ptbTags = 45 andalso List.exists (fn t => t = "NNP") T.ptbTags
      val e3 = T.decodeEntities T.BIO (Vector.fromList ["B-PER", "I-PER", "O"]) = [{label = "PER", startToken = 0, endToken = 2}]
      val e4 = T.encodeEntities T.BILOU 2 [{label = "LOC", startToken = 0, endToken = 1}] = Vector.fromList ["U-LOC", "O"]
      val e5 =
        let val m = T.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["cat"], Vector.fromList ["NOUN"])]
        in Vector.sub (T.tagPerceptron m (Vector.fromList ["cat"]), 0) = "NOUN" end
      val e6 =
        let val m = T.trainHmm {smoothing = 1.0} [(Vector.fromList ["the", "dog"], Vector.fromList ["DET", "NOUN"])]
        in Vector.sub (T.tagHmm m (Vector.fromList ["the", "dog"]), 1) = "NOUN" end
      val e7 =
        let val m = T.trainCrf {l2 = 0.1, maxIter = 15} [(Vector.fromList ["go"], Vector.fromList ["VERB"])]
        in Vector.sub (T.tagCrf m (Vector.fromList ["go"]), 0) = "VERB" end
      val e8 =
        let val g = T.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("New York", "LOC")]
        in List.length (T.matchGazetteer g "In new york today") = 1 end
      val e9 = List.length (T.regexMatcher [("\\d{4}", "YEAR")] "Born 1999.") = 1
    in
      check ("all signature Example claims hold",
        e1 andalso e2 andalso e3 andalso e4 andalso e5 andalso e6 andalso e7 andalso e8 andalso e9)
    end

  val tests =
    Test.describe "nlp/tag"
      [Test.it "tagsets" testTagsets,
       Test.it "entity-codecs" testEntityCodecs,
       Test.it "pos-and-ner-models" testModelsOnPosAndNer,
       Test.it "crf-lbfgs-objective-and-l2" testCrfLbfgsObjectiveAndL2,
       Test.it "json-roundtrip-and-validation" testJsonRoundTripAndValidation,
       Test.it "gazetteer-and-regex" testGazetteerAndRegex,
       Test.it "signature-examples" testSigExamples]
end

structure NlpTagMain = Main (struct val name = "nlp/tag" val tests = NlpTagTests.tests end)
val () = NlpTagMain.main ()
