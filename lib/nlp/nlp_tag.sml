(* Sequence labeling for POS tagging and NER: BIO/BILOU/IOBES span codecs,
   Averaged Structured Perceptron, HMM, First-Order Linear-Chain CRF with
   self-contained L-BFGS + L2, and Aho-Corasick / PcreLite entity matchers
   (docs/plans/lib/nlp.md, M10).

   Implements: NLP_TAG *)
structure NlpTag :> NLP_TAG =
struct
  datatype scheme =
      BIO
    | BILOU
    | IOBES

  type entity_span = {
    label : string,
    startToken : int,
    endToken : int
  }

  type entity_match = {
    label : string,
    text : string,
    span : NlpSpan.byte_span
  }

  type gazetteer_options = {
    caseSensitive : bool,
    tokenBoundary : bool
  }

  type perceptron_model = {
    tags : string vector,
    bos : real vector,
    eos : real vector,
    trans : real vector,
    features : (int * real) vector StringMap.map
  }

  type hmm_model = {
    smoothing : real,
    tags : string vector,
    vocab : string vector,
    wordToId : int StringMap.map,
    logInit : real vector,
    logTrans : real vector,
    logUnk : real vector,
    logEmit : real IntMap.map vector
  }

  type crf_model = {
    tags : string vector,
    startW : real vector,
    endW : real vector,
    transW : real vector,
    features : real vector StringMap.map
  }

  type gazetteer = {
    caseSensitive : bool,
    tokenBoundary : bool,
    ac : NlpTrie.AhoCorasick.t,
    labels : string vector
  }

  val uposTags : string list = [
    "ADJ", "ADP", "ADV", "AUX", "CCONJ", "DET", "INTJ", "NOUN", "NUM",
    "PART", "PRON", "PROPN", "PUNCT", "SCONJ", "SYM", "VERB", "X"
  ]

  val ptbTags : string list = [
    "#", "$", "''", ",", "-LRB-", "-RRB-", ".", ":", "CC", "CD", "DT",
    "EX", "FW", "IN", "JJ", "JJR", "JJS", "LS", "MD", "NN", "NNS", "NNP",
    "NNPS", "PDT", "POS", "PRP", "PRP$", "RB", "RBR", "RBS", "RP", "SYM",
    "TO", "UH", "VB", "VBD", "VBG", "VBN", "VBP", "VBZ", "WDT", "WP",
    "WP$", "WRB", "``"
  ]

  (* ---- Entity span codecs (BIO / BILOU / IOBES) ---- *)

  fun splitChunkTag (tag : string) : (char * string) option =
    if tag = "O" orelse String.size tag < 3 then NONE
    else if String.sub (tag, 1) <> #"-" then NONE
    else SOME (String.sub (tag, 0), String.extract (tag, 2, NONE))

  fun decodeEntities (sch : scheme) (tags : string vector) : entity_span list =
    let
      val n = Vector.length tags
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
      fun flush (NONE, _, acc) = acc
        | flush (SOME (lbl, s), e, acc) =
            {label = lbl, startToken = s, endToken = e} :: acc
      fun step (i : int, active : (string * int) option, acc : entity_span list) =
        if i >= n then List.rev (flush (active, n, acc))
        else
          let
            val tag = Vector.sub (tags, i)
            val (active', acc') =
              case splitChunkTag tag of
                NONE => (NONE, flush (active, i, acc))
              | SOME (pfx, lbl) =>
                  (case sch of
                     BIO =>
                       (case pfx of
                          #"B" => (SOME (lbl, i), flush (active, i, acc))
                        | #"I" =>
                            (case active of
                               SOME (albl, s) =>
                                 if albl = lbl then (SOME (albl, s), acc)
                                 else (SOME (lbl, i), flush (active, i, acc))
                             | NONE => (SOME (lbl, i), acc))
                        | _ => (NONE, flush (active, i, acc)))
                   | BILOU =>
                       (case pfx of
                          #"U" =>
                            let val a1 = flush (active, i, acc)
                            in (NONE, {label = lbl, startToken = i, endToken = i + 1} :: a1) end
                        | #"B" => (SOME (lbl, i), flush (active, i, acc))
                        | #"I" =>
                            (case active of
                               SOME (albl, s) =>
                                 if albl = lbl then (SOME (albl, s), acc)
                                 else (SOME (lbl, i), flush (active, i, acc))
                             | NONE => (SOME (lbl, i), acc))
                        | #"L" =>
                            (case active of
                               SOME (albl, s) =>
                                 if albl = lbl then
                                   (NONE, {label = lbl, startToken = s, endToken = i + 1} :: acc)
                                 else
                                   let val a1 = flush (active, i, acc)
                                   in (NONE, {label = lbl, startToken = i, endToken = i + 1} :: a1) end
                             | NONE => (NONE, {label = lbl, startToken = i, endToken = i + 1} :: acc))
                        | _ => (NONE, flush (active, i, acc)))
                   | IOBES =>
                       (case pfx of
                          #"S" =>
                            let val a1 = flush (active, i, acc)
                            in (NONE, {label = lbl, startToken = i, endToken = i + 1} :: a1) end
                        | #"B" => (SOME (lbl, i), flush (active, i, acc))
                        | #"I" =>
                            (case active of
                               SOME (albl, s) =>
                                 if albl = lbl then (SOME (albl, s), acc)
                                 else (SOME (lbl, i), flush (active, i, acc))
                             | NONE => (SOME (lbl, i), acc))
                        | #"E" =>
                            (case active of
                               SOME (albl, s) =>
                                 if albl = lbl then
                                   (NONE, {label = lbl, startToken = s, endToken = i + 1} :: acc)
                                 else
                                   let val a1 = flush (active, i, acc)
                                   in (NONE, {label = lbl, startToken = i, endToken = i + 1} :: a1) end
                             | NONE => (NONE, {label = lbl, startToken = i, endToken = i + 1} :: acc))
                        | _ => (NONE, flush (active, i, acc))))
          in
            step (i + 1, active', acc')
          end
    in
      step (0, NONE, [])
    end

  fun encodeEntities (sch : scheme) (numTokens : int) (spans : entity_span list) : string vector =
    let
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, numTokens)
      val arr = Array.array (numTokens, "O")
      val occ = Array.array (numTokens, false)
      fun markSpan ({label, startToken, endToken} : entity_span) =
        let
          val () =
            if label = "" then
              NlpError.fail (NlpError.Format, "entity_span label must be non-empty")
            else if startToken < 0 orelse endToken <= startToken orelse endToken > numTokens then
              NlpError.fail (NlpError.Format,
                "invalid entity_span range [" ^ Int.toString startToken ^ ", "
                ^ Int.toString endToken ^ ") for " ^ Int.toString numTokens ^ " tokens")
            else ()
          fun checkFree i =
            if i >= endToken then ()
            else if Array.sub (occ, i) then
              NlpError.fail (NlpError.Format, "overlapping entity_span at token " ^ Int.toString i)
            else (Array.update (occ, i, true); checkFree (i + 1))
          val () = checkFree startToken
          val len = endToken - startToken
        in
          if len = 1 then
            let
              val tag =
                case sch of
                  BIO => "B-" ^ label
                | BILOU => "U-" ^ label
                | IOBES => "S-" ^ label
            in
              Array.update (arr, startToken, tag)
            end
          else
            let
              val endPrefix =
                case sch of
                  BIO => "I-"
                | BILOU => "L-"
                | IOBES => "E-"
              fun fillMid i =
                if i >= endToken - 1 then ()
                else (Array.update (arr, i, "I-" ^ label); fillMid (i + 1))
            in
              Array.update (arr, startToken, "B-" ^ label);
              fillMid (startToken + 1);
              Array.update (arr, endToken - 1, endPrefix ^ label)
            end
        end
    in
      List.app markSpan spans;
      Array.vector arr
    end

  (* ---- Shared feature extraction & Viterbi decoding ---- *)

  type token_info = {
    raw : string,
    lower : string,
    p1 : string option,
    p2 : string option,
    p3 : string option,
    s1 : string option,
    s2 : string option,
    s3 : string option,
    shape : string,
    shortShape : string,
    initCap : bool,
    allCap : bool,
    allLower : bool,
    hasDigit : bool,
    allDigit : bool,
    hasHyphen : bool,
    hasDot : bool,
    isPunct : bool
  }

  fun shapeCharOf (cp : int) : char =
    let
      val cat = CodePoint.category cp
      val maj = CodePoint.major cat
    in
      if cat = CodePoint.UppercaseLetter orelse cat = CodePoint.TitlecaseLetter then #"X"
      else if maj = CodePoint.Letter then #"x"
      else if maj = CodePoint.Number then #"d"
      else if cp >= 33 andalso cp < 127 then Char.chr cp
      else #"*"
    end

  fun analyzeToken (w : string) : token_info =
    let
      val lw = CaseFold.toLowerString w
      val nLw = String.size lw
      fun collectLw (i, acc) =
        if i >= nLw then Vector.fromList (List.rev acc)
        else
          let val (_, step) = Utf8.next (lw, i)
          in collectLw (i + step, (i, i + step) :: acc) end
      val lwBounds = collectLw (0, [])
      val numLw = Vector.length lwBounds
      fun pfx k =
        if numLw >= k then SOME (String.substring (lw, 0, #2 (Vector.sub (lwBounds, k - 1))))
        else NONE
      fun sfx k =
        if numLw >= k then
          let val startB = #1 (Vector.sub (lwBounds, numLw - k))
          in SOME (String.extract (lw, startB, NONE)) end
        else NONE

      val nW = String.size w
      val shBuf = CharBuf.new (if nW < 20 then nW else 20)
      val sshBuf = CharBuf.new (if nW < 20 then nW else 20)
      fun scanW (i, idx, prevSh, firstUp, hasLet, allUpper, allLo, hasDig, allDig, hasHy, hasDt, allPnc) =
        if i >= nW then
          (CharBuf.toString shBuf,
           CharBuf.toString sshBuf,
           firstUp,
           hasLet andalso allUpper,
           hasLet andalso allLo,
           hasDig,
           nW > 0 andalso allDig,
           hasHy,
           hasDt,
           nW > 0 andalso allPnc)
        else
          let
            val (cp, step) = Utf8.next (w, i)
            val cat = CodePoint.category cp
            val maj = CodePoint.major cat
            val isUp = cat = CodePoint.UppercaseLetter orelse cat = CodePoint.TitlecaseLetter
            val isLo = cat = CodePoint.LowercaseLetter
            val isLet = maj = CodePoint.Letter
            val isDig = maj = CodePoint.Number
            val isPnc = maj = CodePoint.Punctuation orelse maj = CodePoint.Symbol
            val sc = shapeCharOf cp
            val () = if idx < 20 then CharBuf.pushChar (shBuf, sc) else ()
            val () =
              case prevSh of
                NONE => CharBuf.pushChar (sshBuf, sc)
              | SOME p => if p <> sc andalso CharBuf.length sshBuf < 20 then CharBuf.pushChar (sshBuf, sc) else ()
          in
            scanW (
              i + step,
              idx + 1,
              SOME sc,
              if idx = 0 then isUp else firstUp,
              hasLet orelse isLet,
              allUpper andalso (if isLet then isUp else true),
              allLo andalso (if isLet then isLo else true),
              hasDig orelse isDig,
              allDig andalso isDig,
              hasHy orelse cp = 0x2D,
              hasDt orelse cp = 0x2E,
              allPnc andalso isPnc
            )
          end
      val (sh, ssh, initCap, allCap, allLower, hasDigit, allDigit, hasHyphen, hasDot, isPunct) =
        scanW (0, 0, NONE, false, false, true, true, false, true, false, false, true)
    in
      {
        raw = w,
        lower = lw,
        p1 = pfx 1,
        p2 = pfx 2,
        p3 = pfx 3,
        s1 = sfx 1,
        s2 = sfx 2,
        s3 = sfx 3,
        shape = sh,
        shortShape = ssh,
        initCap = initCap,
        allCap = allCap,
        allLower = allLower,
        hasDigit = hasDigit,
        allDigit = allDigit,
        hasHyphen = hasHyphen,
        hasDot = hasDot,
        isPunct = isPunct
      }
    end

  fun extractSentenceFeatures (words : string vector) : string list vector =
    let
      val n = Vector.length words
      val infos = Vector.tabulate (n, fn i => analyzeToken (Vector.sub (words, i)))
      fun addOpt (prefix, NONE, acc) = acc
        | addOpt (prefix, SOME s, acc) = (prefix ^ s) :: acc
      fun addFlag (name, true, acc) = name :: acc
        | addFlag (_, false, acc) = acc
      fun featsAt (i : int) : string list =
        let
          val cur = Vector.sub (infos, i)
          val acc = [
            "bias",
            "w0=" ^ #raw cur,
            "lw0=" ^ #lower cur,
            "sh0=" ^ #shape cur,
            "ssh0=" ^ #shortShape cur
          ]
          val acc = addOpt ("p1=", #p1 cur, acc)
          val acc = addOpt ("p2=", #p2 cur, acc)
          val acc = addOpt ("p3=", #p3 cur, acc)
          val acc = addOpt ("s1=", #s1 cur, acc)
          val acc = addOpt ("s2=", #s2 cur, acc)
          val acc = addOpt ("s3=", #s3 cur, acc)
          val acc = addFlag ("initCap", #initCap cur, acc)
          val acc = addFlag ("allCap", #allCap cur, acc)
          val acc = addFlag ("allLower", #allLower cur, acc)
          val acc = addFlag ("hasDigit", #hasDigit cur, acc)
          val acc = addFlag ("allDigit", #allDigit cur, acc)
          val acc = addFlag ("hasHyphen", #hasHyphen cur, acc)
          val acc = addFlag ("hasDot", #hasDot cur, acc)
          val acc = addFlag ("isPunct", #isPunct cur, acc)
          val acc = addFlag ("bos", i = 0, acc)
          val acc = addFlag ("eos", i = n - 1, acc)
          val acc =
            if i >= 1 then
              let val prev = Vector.sub (infos, i - 1)
              in
                ("w-1=" ^ #raw prev)
                :: ("lw-1=" ^ #lower prev)
                :: ("ssh-1=" ^ #shortShape prev)
                :: ("bg-1=" ^ #lower prev ^ "|" ^ #lower cur)
                :: acc
              end
            else
              "w-1=<BOS>" :: "lw-1=<BOS>" :: acc
          val acc =
            if i >= 2 then
              let val prev2 = Vector.sub (infos, i - 2)
              in ("w-2=" ^ #raw prev2) :: ("lw-2=" ^ #lower prev2) :: acc end
            else
              "w-2=<BOS>" :: acc
          val acc =
            if i + 1 < n then
              let val next = Vector.sub (infos, i + 1)
              in
                ("w+1=" ^ #raw next)
                :: ("lw+1=" ^ #lower next)
                :: ("ssh+1=" ^ #shortShape next)
                :: ("bg+1=" ^ #lower cur ^ "|" ^ #lower next)
                :: acc
              end
            else
              "w+1=<EOS>" :: "lw+1=<EOS>" :: acc
          val acc =
            if i + 2 < n then
              let val next2 = Vector.sub (infos, i + 2)
              in ("w+2=" ^ #raw next2) :: ("lw+2=" ^ #lower next2) :: acc end
            else
              "w+2=<EOS>" :: acc
        in
          acc
        end
    in
      Vector.tabulate (n, featsAt)
    end

  fun viterbiDecode
        (numTags : int,
         numTokens : int,
         startScore : int -> real,
         endScore : int -> real,
         transScore : int * int -> real,
         fillEmitScores : int * real array -> unit) : int vector =
    if numTokens = 0 then Vector.fromList []
    else
      let
        val dpPrev = Array.array (numTags, 0.0)
        val dpCur = Array.array (numTags, 0.0)
        val emit = Array.array (numTags, 0.0)
        val bp = Array.array (numTokens * numTags, 0)

        val () = fillEmitScores (0, emit)
        fun initLoop t =
          if t >= numTags then ()
          else (
            Array.update (dpPrev, t, startScore t + Array.sub (emit, t));
            initLoop (t + 1)
          )
        val () = initLoop 0

        fun stepToken i =
          if i >= numTokens then ()
          else
            let
              val () = fillEmitScores (i, emit)
              val bpRow = i * numTags
              fun forCur cur =
                if cur >= numTags then ()
                else
                  let
                    val firstScore = Array.sub (dpPrev, 0) + transScore (0, cur)
                    fun bestPrev (p, bestP, bestV) =
                      if p >= numTags then (bestP, bestV)
                      else
                        let val s = Array.sub (dpPrev, p) + transScore (p, cur)
                        in if s > bestV then bestPrev (p + 1, p, s) else bestPrev (p + 1, bestP, bestV) end
                    val (bpIdx, bestPre) = bestPrev (1, 0, firstScore)
                  in
                    Array.update (dpCur, cur, bestPre + Array.sub (emit, cur));
                    Array.update (bp, bpRow + cur, bpIdx);
                    forCur (cur + 1)
                  end
              val () = forCur 0
              fun copyBack t =
                if t >= numTags then ()
                else (Array.update (dpPrev, t, Array.sub (dpCur, t)); copyBack (t + 1))
              val () = copyBack 0
            in
              stepToken (i + 1)
            end
        val () = stepToken 1

        val lastBest0 = Array.sub (dpPrev, 0) + endScore 0
        fun findBestLast (t, bestT, bestS) =
          if t >= numTags then bestT
          else
            let val s = Array.sub (dpPrev, t) + endScore t
            in if s > bestS then findBestLast (t + 1, t, s) else findBestLast (t + 1, bestT, bestS) end
        val lastTag = findBestLast (1, 0, lastBest0)
        val path = Array.array (numTokens, 0)
        val () = Array.update (path, numTokens - 1, lastTag)
        fun backtrack (i, curTag) =
          if i <= 0 then ()
          else
            let val prevTag = Array.sub (bp, i * numTags + curTag)
            in
              Array.update (path, i - 1, prevTag);
              backtrack (i - 1, prevTag)
            end
        val () = backtrack (numTokens - 1, lastTag)
      in
        Array.vector path
      end

  (* ---- Shared corpus preparation & JSON helpers ---- *)

  val maxModelParams = 16777216

  fun checkParamProd (name : string, a : int, b : int) : unit =
    if a <= 0 orelse b <= 0 then ()
    else if a > maxModelParams div b then
      NlpError.fail (
        NlpError.LimitExceeded,
        name ^ " parameter table (" ^ Int.toString a ^ "x" ^ Int.toString b
        ^ ") exceeds cap " ^ Int.toString maxModelParams
      )
    else ()

  fun validateAndCollectTags (corpus : (string vector * string vector) list)
      : (string vector * string vector) vector * string vector * int StringMap.map =
    let
      val totalToks = ref 0
      fun checkPair ((ws, ts), (nonEmptyAcc, tagSet)) =
        let
          val nw = Vector.length ws
          val nt = Vector.length ts
          val () =
            if nw <> nt then
              NlpError.fail (NlpError.Format,
                "token/tag vector length mismatch: " ^ Int.toString nw ^ " vs " ^ Int.toString nt)
            else ()
          val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, nw)
          val () = totalToks := !totalToks + nw
          val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, !totalToks)
          val tagSet' = Vector.foldl (fn (t, s) =>
            if t = "" then NlpError.fail (NlpError.Format, "empty tag in training corpus")
            else StringSet.add (s, t)) tagSet ts
        in
          if nw = 0 then (nonEmptyAcc, tagSet')
          else ((ws, ts) :: nonEmptyAcc, tagSet')
        end
      val (revSents, tagSet) = List.foldl checkPair ([], StringSet.empty) corpus
      val () =
        if List.null revSents then
          NlpError.fail (NlpError.Format, "training corpus has no tokens")
        else ()
      val tags = Vector.fromList (StringSet.toList tagSet)
      val numTags = Vector.length tags
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, numTags)
      val tagToId =
        Vector.foldli (fn (i, t, m) => StringMap.insert (m, t, i)) StringMap.empty tags
    in
      (Vector.fromList (List.rev revSents), tags, tagToId)
    end

  fun realToJson (r : real) : Json.value =
    if not (Real.isFinite r) then Json.Number "0.0"
    else if Real.== (r, 0.0) then Json.Number "0.0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 15)) r
        val buf = CharBuf.new (String.size s + 2)
        val n = String.size s
        fun pushLoop i =
          if i >= n then ()
          else
            let val c = String.sub (s, i)
            in
              if c = #"~" then CharBuf.pushChar (buf, #"-")
              else if c = #"E" then CharBuf.pushChar (buf, #"e")
              else CharBuf.pushChar (buf, c);
              pushLoop (i + 1)
            end
        val () = pushLoop 0
        val res = CharBuf.toString buf
        val sz = String.size res
      in
        if sz > 0 andalso String.sub (res, sz - 1) = #"." then
          Json.Number (res ^ "0")
        else
          Json.Number res
      end

  fun parseJsonChecked (lim : NlpLimits.t) (s : string) : Json.value =
    let
      val () = NlpLimits.validate lim
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes lim, String.size s)
    in
      Json.parse s
      handle JsonPos.JsonError err =>
        NlpError.fail (NlpError.Format, "invalid JSON model: " ^ JsonPos.formatError err)
    end

  fun reqField (obj : Json.value, name : string) : Json.value =
    case Json.getField (name, obj) of
      SOME v => v
    | NONE => NlpError.fail (NlpError.Format, "missing JSON field: " ^ name)

  fun reqString (obj : Json.value, name : string) : string =
    case Json.toStringVal (reqField (obj, name)) of
      SOME s => s
    | NONE => NlpError.fail (NlpError.Format, "expected string for field: " ^ name)

  fun reqArray (obj : Json.value, name : string) : Json.value list =
    case Json.toArray (reqField (obj, name)) of
      SOME xs => xs
    | NONE => NlpError.fail (NlpError.Format, "expected array for field: " ^ name)

  fun reqRealVal (v : Json.value, ctx : string) : real =
    case Json.toReal v of
      SOME r =>
        if Real.isFinite r then r
        else NlpError.fail (NlpError.Model, "non-finite real in " ^ ctx)
    | NONE => NlpError.fail (NlpError.Format, "expected number in " ^ ctx)

  fun reqIntVal (v : Json.value, ctx : string) : int =
    case Json.toInt v of
      SOME k => k
    | NONE => NlpError.fail (NlpError.Format, "expected integer in " ^ ctx)

  fun reqTags (lim : NlpLimits.t, obj : Json.value) : string vector * int =
    let
      val items = reqArray (obj, "tags")
      val n = List.length items
      val () =
        if n < 1 then NlpError.fail (NlpError.Model, "model must contain at least one tag")
        else NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, n)
      val seen = StringTable.new n
      fun parseOne v =
        case Json.toStringVal v of
          SOME t =>
            if t = "" then NlpError.fail (NlpError.Model, "empty tag name in model")
            else if StringTable.member (seen, t) then
              NlpError.fail (NlpError.Model, "duplicate tag name in model: " ^ t)
            else (StringTable.insert (seen, t, 1); t)
        | NONE => NlpError.fail (NlpError.Format, "tag name must be a string")
      val vec = Vector.fromList (List.map parseOne items)
    in
      (vec, n)
    end

  fun reqRealVector (obj : Json.value, name : string, expectedLen : int) : real vector =
    let
      val items = reqArray (obj, name)
      val actual = List.length items
      val () =
        if actual <> expectedLen then
          NlpError.fail (NlpError.Model,
            "field '" ^ name ^ "' length mismatch: expected " ^ Int.toString expectedLen
            ^ ", got " ^ Int.toString actual)
        else ()
    in
      Vector.fromList (List.map (fn v => reqRealVal (v, name)) items)
    end

  (* ---- Averaged Structured Perceptron ---- *)

  type perc_cell = {
    tag : int,
    w : real ref,
    acc : real ref,
    last : int ref
  }

  fun trainPerceptron ({epochs, seed} : {epochs : int, seed : Word64.word})
                      (corpus : (string vector * string vector) list) : perceptron_model =
    let
      val () =
        if epochs < 1 then
          NlpError.fail (NlpError.Format, "trainPerceptron requires epochs >= 1")
        else ()
      val (sents, tags, tagToId) = validateAndCollectTags corpus
      val numSents = Vector.length sents
      val numTags = Vector.length tags
      val () = checkParamProd ("perceptron trans", numTags, numTags)

      val featTable : int StringTable.table = StringTable.new 256
      val featListRev : string list ref = ref []
      val numFeatsRef = ref 0
      fun internFeat (f : string) : int =
        case StringTable.find (featTable, f) of
          SOME id => id
        | NONE =>
            let
              val id = !numFeatsRef
              val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, id + 1)
            in
              numFeatsRef := id + 1;
              StringTable.insert (featTable, f, id);
              featListRev := f :: !featListRev;
              id
            end

      val encodedSents = Vector.map (fn (ws, ts) =>
        let
          val fVec = extractSentenceFeatures ws
          val featIds = Vector.map (fn fs => Vector.fromList (List.map internFeat fs)) fVec
          val goldIds = Vector.map (fn t => StringMap.lookup (tagToId, t)) ts
        in
          (featIds, goldIds)
        end) sents

      val numFeats = !numFeatsRef
      val featNames = Vector.fromList (List.rev (!featListRev))

      val bosW = Array.array (numTags, 0.0)
      val bosAcc = Array.array (numTags, 0.0)
      val bosLast = Array.array (numTags, 0)
      val eosW = Array.array (numTags, 0.0)
      val eosAcc = Array.array (numTags, 0.0)
      val eosLast = Array.array (numTags, 0)
      val transW = Array.array (numTags * numTags, 0.0)
      val transAcc = Array.array (numTags * numTags, 0.0)
      val transLast = Array.array (numTags * numTags, 0)
      val featCells : perc_cell list array = Array.array (numFeats, [])

      fun updArr (wArr, accArr, lastArr, idx, delta, step) =
        let
          val elapsed = step - Array.sub (lastArr, idx)
          val oldW = Array.sub (wArr, idx)
        in
          if elapsed > 0 then
            Array.update (accArr, idx, Array.sub (accArr, idx) + Real.fromInt elapsed * oldW)
          else ();
          Array.update (lastArr, idx, step);
          Array.update (wArr, idx, oldW + delta)
        end

      fun updFeat (fId, tagId, delta, step) =
        let
          val cells = Array.sub (featCells, fId)
          fun find [] =
                Array.update (featCells, fId,
                  {tag = tagId, w = ref delta, acc = ref 0.0, last = ref step} :: cells)
            | find ((c : perc_cell) :: rest) =
                if #tag c = tagId then
                  let
                    val elapsed = step - !(#last c)
                    val oldW = !(#w c)
                  in
                    if elapsed > 0 then
                      (#acc c) := !(#acc c) + Real.fromInt elapsed * oldW
                    else ();
                    (#last c) := step;
                    (#w c) := oldW + delta
                  end
                else find rest
        in
          find cells
        end

      fun fillEmitTrain (featIdsVec : int vector vector) (i : int, emit : real array) : unit =
        let
          fun zero t = if t >= numTags then () else (Array.update (emit, t, 0.0); zero (t + 1))
          val () = zero 0
          val fs = Vector.sub (featIdsVec, i)
          val k = Vector.length fs
          fun addCells [] = ()
            | addCells ((c : perc_cell) :: rest) =
                let val t = #tag c
                in
                  Array.update (emit, t, Array.sub (emit, t) + !(#w c));
                  addCells rest
                end
          fun loop j =
            if j >= k then ()
            else (addCells (Array.sub (featCells, Vector.sub (fs, j))); loop (j + 1))
        in
          loop 0
        end

      val order = Array.tabulate (numSents, fn i => i)
      val rngRef = ref (Random.fromSeed seed)
      val stepRef = ref 0

      fun shuffleOrder () =
        let
          fun down i =
            if i <= 0 then ()
            else
              let
                val (j, rng') = Random.int (0, i) (!rngRef)
                val () = rngRef := rng'
                val tmp = Array.sub (order, i)
              in
                Array.update (order, i, Array.sub (order, j));
                Array.update (order, j, tmp);
                down (i - 1)
              end
        in
          down (numSents - 1)
        end

      fun trainOneSent (sentIdx : int) =
        let
          val (featIdsVec, goldVec) = Vector.sub (encodedSents, sentIdx)
          val n = Vector.length goldVec
          val step = !stepRef
          val predVec =
            viterbiDecode (
              numTags,
              n,
              fn t => Array.sub (bosW, t),
              fn t => Array.sub (eosW, t),
              fn (p, c) => Array.sub (transW, p * numTags + c),
              fillEmitTrain featIdsVec
            )
          fun updTokens i =
            if i >= n then ()
            else
              let
                val g = Vector.sub (goldVec, i)
                val p = Vector.sub (predVec, i)
              in
                if g <> p then
                  let
                    val fs = Vector.sub (featIdsVec, i)
                    val k = Vector.length fs
                    fun loop j =
                      if j >= k then ()
                      else
                        let val fId = Vector.sub (fs, j)
                        in
                          updFeat (fId, g, 1.0, step);
                          updFeat (fId, p, ~1.0, step);
                          loop (j + 1)
                        end
                  in
                    loop 0
                  end
                else ();
                if i + 1 < n then
                  let
                    val gNext = Vector.sub (goldVec, i + 1)
                    val pNext = Vector.sub (predVec, i + 1)
                  in
                    if g <> p orelse gNext <> pNext then (
                      updArr (transW, transAcc, transLast, g * numTags + gNext, 1.0, step);
                      updArr (transW, transAcc, transLast, p * numTags + pNext, ~1.0, step)
                    ) else ()
                  end
                else ();
                updTokens (i + 1)
              end
          val g0 = Vector.sub (goldVec, 0)
          val p0 = Vector.sub (predVec, 0)
          val gEnd = Vector.sub (goldVec, n - 1)
          val pEnd = Vector.sub (predVec, n - 1)
        in
          if g0 <> p0 then (
            updArr (bosW, bosAcc, bosLast, g0, 1.0, step);
            updArr (bosW, bosAcc, bosLast, p0, ~1.0, step)
          ) else ();
          if gEnd <> pEnd then (
            updArr (eosW, eosAcc, eosLast, gEnd, 1.0, step);
            updArr (eosW, eosAcc, eosLast, pEnd, ~1.0, step)
          ) else ();
          updTokens 0;
          stepRef := step + 1
        end

      fun runEpochs e =
        if e >= epochs then ()
        else
          let
            val () = shuffleOrder ()
            fun loopS idx =
              if idx >= numSents then ()
              else (trainOneSent (Array.sub (order, idx)); loopS (idx + 1))
          in
            loopS 0;
            runEpochs (e + 1)
          end

      val () = runEpochs 0
      val totalSteps = !stepRef
      val invSteps = 1.0 / Real.fromInt totalSteps

      fun avgVec (wArr, accArr, lastArr, len) =
        Vector.tabulate (len, fn i =>
          let
            val elapsed = totalSteps - Array.sub (lastArr, i)
            val total = Array.sub (accArr, i) + Real.fromInt elapsed * Array.sub (wArr, i)
          in
            total * invSteps
          end)

      fun buildFeatMap (fId, m) =
        if fId >= numFeats then m
        else
          let
            val cells = Array.sub (featCells, fId)
            fun keepCell (c : perc_cell, acc) =
              let
                val elapsed = totalSteps - !(#last c)
                val avgW = (!(#acc c) + Real.fromInt elapsed * !(#w c)) * invSteps
              in
                if Real.abs avgW > 1e~12 then (#tag c, avgW) :: acc else acc
              end
            val pairs = List.foldl keepCell [] cells
          in
            if List.null pairs then buildFeatMap (fId + 1, m)
            else
              let
                val sorted = ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) pairs
              in
                buildFeatMap (fId + 1, StringMap.insert (m, Vector.sub (featNames, fId), Vector.fromList sorted))
              end
          end
    in
      {
        tags = tags,
        bos = avgVec (bosW, bosAcc, bosLast, numTags),
        eos = avgVec (eosW, eosAcc, eosLast, numTags),
        trans = avgVec (transW, transAcc, transLast, numTags * numTags),
        features = buildFeatMap (0, StringMap.empty)
      }
    end

  fun tagPerceptron (m : perceptron_model) (words : string vector) : string vector =
    let
      val n = Vector.length words
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val tags = #tags m
          val numTags = Vector.length tags
          val bos = #bos m
          val eos = #eos m
          val trans = #trans m
          val fmap = #features m
          val featVec = extractSentenceFeatures words
          fun fillEmit (i, emit) =
            let
              fun zero t = if t >= numTags then () else (Array.update (emit, t, 0.0); zero (t + 1))
              val () = zero 0
              fun addFeat f =
                case StringMap.find (fmap, f) of
                  NONE => ()
                | SOME weights =>
                    Vector.app (fn (t, w) =>
                      Array.update (emit, t, Array.sub (emit, t) + w)) weights
            in
              List.app addFeat (Vector.sub (featVec, i))
            end
          val path =
            viterbiDecode (
              numTags,
              n,
              fn t => Vector.sub (bos, t),
              fn t => Vector.sub (eos, t),
              fn (p, c) => Vector.sub (trans, p * numTags + c),
              fillEmit
            )
        in
          Vector.map (fn t => Vector.sub (tags, t)) path
        end
    end

  fun savePerceptronJson (m : perceptron_model) : string =
    let
      val tagsJson = Json.Array (Vector.foldr (fn (t, acc) => Json.String t :: acc) [] (#tags m))
      val bosJson = Json.Array (Vector.foldr (fn (w, acc) => realToJson w :: acc) [] (#bos m))
      val eosJson = Json.Array (Vector.foldr (fn (w, acc) => realToJson w :: acc) [] (#eos m))
      val transJson = Json.Array (Vector.foldr (fn (w, acc) => realToJson w :: acc) [] (#trans m))
      val featEntries =
        StringMap.foldri (fn (fname, wvec, acc) =>
          let
            val wJson = Json.Array (Vector.foldr (fn ((t, w), a) =>
              Json.Array [Json.int t, realToJson w] :: a) [] wvec)
          in
            Json.Object [("f", Json.String fname), ("w", wJson)] :: acc
          end) [] (#features m)
    in
      Json.encode (Json.Object [
        ("format", Json.String "rune-nlp-perceptron-v1"),
        ("tags", tagsJson),
        ("bos", bosJson),
        ("eos", eosJson),
        ("trans", transJson),
        ("features", Json.Array featEntries)
      ])
    end

  fun loadPerceptronJson (lim : NlpLimits.t) (s : string) : perceptron_model =
    let
      val root = parseJsonChecked lim s
      val fmt = reqString (root, "format")
      val () =
        if fmt <> "rune-nlp-perceptron-v1" then
          NlpError.fail (NlpError.Model, "unsupported perceptron format: " ^ fmt)
        else ()
      val (tags, numTags) = reqTags (lim, root)
      val () = checkParamProd ("perceptron trans", numTags, numTags)
      val bos = reqRealVector (root, "bos", numTags)
      val eos = reqRealVector (root, "eos", numTags)
      val trans = reqRealVector (root, "trans", numTags * numTags)
      val featItems = reqArray (root, "features")
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, List.length featItems)
      fun parseFeat (item, m) =
        let
          val fname = reqString (item, "f")
          val wPairs = reqArray (item, "w")
          val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, List.length wPairs)
          fun parsePair p =
            case Json.toArray p of
              SOME [tv, wv] =>
                let
                  val t = reqIntVal (tv, "perceptron tag index")
                  val w = reqRealVal (wv, "perceptron weight")
                in
                  if t < 0 orelse t >= numTags then
                    NlpError.fail (NlpError.Model, "perceptron tag index out of range: " ^ Int.toString t)
                  else (t, w)
                end
            | _ => NlpError.fail (NlpError.Format, "expected [tagIdx, weight] pair")
        in
          StringMap.insert (m, fname, Vector.fromList (List.map parsePair wPairs))
        end
      val fmap = List.foldl parseFeat StringMap.empty featItems
    in
      {
        tags = tags,
        bos = bos,
        eos = eos,
        trans = trans,
        features = fmap
      }
    end

  (* ---- First-Order Hidden Markov Model (Laplace Smoothing + Log-Space Viterbi) ---- *)

  fun trainHmm ({smoothing} : {smoothing : real})
               (corpus : (string vector * string vector) list) : hmm_model =
    let
      val () =
        if not (Real.isFinite smoothing) orelse smoothing <= 0.0 then
          NlpError.fail (NlpError.Format, "trainHmm requires finite smoothing > 0.0")
        else ()
      val (sents, tags, tagToId) = validateAndCollectTags corpus
      val numSents = Vector.length sents
      val numTags = Vector.length tags
      val () = checkParamProd ("HMM trans", numTags, numTags)

      val wordSet =
        Vector.foldl (fn ((ws, _), s) =>
          Vector.foldl (fn (w, s') => StringSet.add (s', w)) s ws) StringSet.empty sents
      val vocab = Vector.fromList (StringSet.toList wordSet)
      val numWords = Vector.length vocab
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, numWords)
      val wordToId =
        Vector.foldli (fn (i, w, m) => StringMap.insert (m, w, i)) StringMap.empty vocab

      val initCounts = Array.array (numTags, 0)
      val transCounts = Array.array (numTags * numTags, 0)
      val transOut = Array.array (numTags, 0)
      val tagCounts = Array.array (numTags, 0)
      val emitCounts = Array.array (numTags, IntMap.empty)

      fun incArr (arr, idx) = Array.update (arr, idx, Array.sub (arr, idx) + 1)
      fun countSent (ws, ts) =
        let
          val n = Vector.length ws
          val t0 = StringMap.lookup (tagToId, Vector.sub (ts, 0))
          val () = incArr (initCounts, t0)
          fun loop i =
            if i >= n then ()
            else
              let
                val t = StringMap.lookup (tagToId, Vector.sub (ts, i))
                val w = StringMap.lookup (wordToId, Vector.sub (ws, i))
                val () = incArr (tagCounts, t)
                val m = Array.sub (emitCounts, t)
                val () = Array.update (emitCounts, t, IntMap.insertWith (op +) (m, w, 1))
                val () =
                  if i + 1 < n then
                    let val tNext = StringMap.lookup (tagToId, Vector.sub (ts, i + 1))
                    in
                      incArr (transOut, t);
                      incArr (transCounts, t * numTags + tNext)
                    end
                  else ()
              in
                loop (i + 1)
              end
        in
          loop 0
        end
      val () = Vector.app countSent sents

      val denomInit = Real.fromInt numSents + smoothing * Real.fromInt numTags
      val logInit = Vector.tabulate (numTags, fn t =>
        Math.ln ((Real.fromInt (Array.sub (initCounts, t)) + smoothing) / denomInit))

      val logTrans = Vector.tabulate (numTags * numTags, fn idx =>
        let
          val prev = idx div numTags
          val denom = Real.fromInt (Array.sub (transOut, prev)) + smoothing * Real.fromInt numTags
        in
          Math.ln ((Real.fromInt (Array.sub (transCounts, idx)) + smoothing) / denom)
        end)

      val vocabPlusOne = Real.fromInt (numWords + 1)
      val logUnk = Vector.tabulate (numTags, fn t =>
        let val denom = Real.fromInt (Array.sub (tagCounts, t)) + smoothing * vocabPlusOne
        in Math.ln (smoothing / denom) end)

      val logEmit = Vector.tabulate (numTags, fn t =>
        let
          val denom = Real.fromInt (Array.sub (tagCounts, t)) + smoothing * vocabPlusOne
          val cntMap = Array.sub (emitCounts, t)
        in
          IntMap.map (fn cnt => Math.ln ((Real.fromInt cnt + smoothing) / denom)) cntMap
        end)
    in
      {
        smoothing = smoothing,
        tags = tags,
        vocab = vocab,
        wordToId = wordToId,
        logInit = logInit,
        logTrans = logTrans,
        logUnk = logUnk,
        logEmit = logEmit
      }
    end

  fun tagHmm (m : hmm_model) (words : string vector) : string vector =
    let
      val n = Vector.length words
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val tags = #tags m
          val numTags = Vector.length tags
          val wordToId = #wordToId m
          val logInit = #logInit m
          val logTrans = #logTrans m
          val logUnk = #logUnk m
          val logEmit = #logEmit m
          val wordIds = Vector.map (fn w => StringMap.find (wordToId, w)) words
          fun fillEmit (i, emit) =
            case Vector.sub (wordIds, i) of
              NONE =>
                let
                  fun copyUnk t =
                    if t >= numTags then ()
                    else (Array.update (emit, t, Vector.sub (logUnk, t)); copyUnk (t + 1))
                in
                  copyUnk 0
                end
            | SOME wId =>
                let
                  fun fillKnown t =
                    if t >= numTags then ()
                    else
                      let
                        val lp =
                          case IntMap.find (Vector.sub (logEmit, t), wId) of
                            SOME p => p
                          | NONE => Vector.sub (logUnk, t)
                      in
                        Array.update (emit, t, lp);
                        fillKnown (t + 1)
                      end
                in
                  fillKnown 0
                end
          val path =
            viterbiDecode (
              numTags,
              n,
              fn t => Vector.sub (logInit, t),
              fn _ => 0.0,
              fn (p, c) => Vector.sub (logTrans, p * numTags + c),
              fillEmit
            )
        in
          Vector.map (fn t => Vector.sub (tags, t)) path
        end
    end

  fun saveHmmJson (m : hmm_model) : string =
    let
      val tagsJson = Json.Array (Vector.foldr (fn (t, a) => Json.String t :: a) [] (#tags m))
      val vocabJson = Json.Array (Vector.foldr (fn (w, a) => Json.String w :: a) [] (#vocab m))
      val logInitJson = Json.Array (Vector.foldr (fn (r, a) => realToJson r :: a) [] (#logInit m))
      val logTransJson = Json.Array (Vector.foldr (fn (r, a) => realToJson r :: a) [] (#logTrans m))
      val logUnkJson = Json.Array (Vector.foldr (fn (r, a) => realToJson r :: a) [] (#logUnk m))
      val logEmitJson =
        Json.Array (Vector.foldr (fn (im, acc) =>
          let
            val row = IntMap.foldri (fn (wId, lp, a) =>
              Json.Array [Json.int wId, realToJson lp] :: a) [] im
          in
            Json.Array row :: acc
          end) [] (#logEmit m))
    in
      Json.encode (Json.Object [
        ("format", Json.String "rune-nlp-hmm-v1"),
        ("smoothing", realToJson (#smoothing m)),
        ("tags", tagsJson),
        ("vocab", vocabJson),
        ("logInit", logInitJson),
        ("logTrans", logTransJson),
        ("logUnk", logUnkJson),
        ("logEmit", logEmitJson)
      ])
    end

  fun loadHmmJson (lim : NlpLimits.t) (s : string) : hmm_model =
    let
      val root = parseJsonChecked lim s
      val fmt = reqString (root, "format")
      val () =
        if fmt <> "rune-nlp-hmm-v1" then
          NlpError.fail (NlpError.Model, "unsupported HMM format: " ^ fmt)
        else ()
      val smoothing = reqRealVal (reqField (root, "smoothing"), "hmm smoothing")
      val () =
        if smoothing <= 0.0 then
          NlpError.fail (NlpError.Model, "HMM smoothing must be positive")
        else ()
      val (tags, numTags) = reqTags (lim, root)
      val () = checkParamProd ("HMM trans", numTags, numTags)
      val vocabItems = reqArray (root, "vocab")
      val numWords = List.length vocabItems
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, numWords)
      val seenWords = StringTable.new (Int.max (1, numWords))
      val vocabList =
        List.map (fn v =>
          case Json.toStringVal v of
            SOME w =>
              if StringTable.member (seenWords, w) then
                NlpError.fail (NlpError.Model, "duplicate vocab entry in HMM model: " ^ w)
              else (StringTable.insert (seenWords, w, 1); w)
          | NONE => NlpError.fail (NlpError.Format, "HMM vocab entry must be string")) vocabItems
      val vocab = Vector.fromList vocabList
      val wordToId =
        Vector.foldli (fn (i, w, m) => StringMap.insert (m, w, i)) StringMap.empty vocab
      val logInit = reqRealVector (root, "logInit", numTags)
      val logTrans = reqRealVector (root, "logTrans", numTags * numTags)
      val logUnk = reqRealVector (root, "logUnk", numTags)
      val emitRows = reqArray (root, "logEmit")
      val () =
        if List.length emitRows <> numTags then
          NlpError.fail (NlpError.Model, "HMM logEmit length mismatch")
        else ()
      fun parseRow rowVal =
        case Json.toArray rowVal of
          NONE => NlpError.fail (NlpError.Format, "expected array for HMM logEmit row")
        | SOME pairs =>
            let
              val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, List.length pairs)
              fun addPair (p, im) =
                case Json.toArray p of
                  SOME [wv, pv] =>
                    let
                      val wId = reqIntVal (wv, "HMM word index")
                      val lp = reqRealVal (pv, "HMM logEmit")
                    in
                      if wId < 0 orelse wId >= numWords then
                        NlpError.fail (NlpError.Model, "HMM word index out of range")
                      else IntMap.insert (im, wId, lp)
                    end
                | _ => NlpError.fail (NlpError.Format, "expected [wordIdx, logProb] pair")
            in
              List.foldl addPair IntMap.empty pairs
            end
      val logEmit = Vector.fromList (List.map parseRow emitRows)
    in
      {
        smoothing = smoothing,
        tags = tags,
        vocab = vocab,
        wordToId = wordToId,
        logInit = logInit,
        logTrans = logTrans,
        logUnk = logUnk,
        logEmit = logEmit
      }
    end

  (* ---- First-Order Linear-Chain CRF (Log-Space Forward-Backward + Self-Contained L-BFGS + L2) ---- *)

  fun logSumExpArr (arr : real array, offset : int, len : int) : real =
    let
      fun findMax (i, m) =
        if i >= len then m
        else
          let val v = Array.sub (arr, offset + i)
          in findMax (i + 1, if v > m then v else m) end
      val m = findMax (1, Array.sub (arr, offset))
    in
      if not (Real.isFinite m) then m
      else
        let
          fun sumExp (i, acc) =
            if i >= len then acc
            else sumExp (i + 1, acc + Math.exp (Array.sub (arr, offset + i) - m))
        in
          m + Math.ln (sumExp (0, 0.0))
        end
    end

  fun dotArrays (a : real array, b : real array) : real =
    let
      val n = Array.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Array.sub (a, i) * Array.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun lbfgsOptimize
        (dim : int,
         maxIter : int,
         evalObjGrad : real array * real array -> real) : real array =
    let
      val mHist = 7
      val c1 = 1e~4
      val maxLineSteps = 30

      val x = Array.array (dim, 0.0)
      val g = Array.array (dim, 0.0)
      val xCand = Array.array (dim, 0.0)
      val gCand = Array.array (dim, 0.0)
      val q = Array.array (dim, 0.0)
      val d = Array.array (dim, 0.0)

      val sHist = Array.tabulate (mHist, fn _ => Array.array (0, 0.0))
      val yHist = Array.tabulate (mHist, fn _ => Array.array (0, 0.0))
      val rhoHist = Array.array (mHist, 0.0)
      val alphaHist = Array.array (mHist, 0.0)
      val histCount = ref 0
      val histHead = ref 0

      val fRef = ref (evalObjGrad (x, g))

      fun histSlot k =
        (!histHead - !histCount + k + mHist * 2) mod mHist

      fun pushHistory (sVec : real array, yVec : real array, rho : real) =
        let
          val slot = !histHead
        in
          Array.update (sHist, slot, sVec);
          Array.update (yHist, slot, yVec);
          Array.update (rhoHist, slot, rho);
          histHead := (slot + 1) mod mHist;
          if !histCount < mHist then histCount := !histCount + 1 else ()
        end

      fun computeDirection (iter : int, gnorm : real) : unit =
        let
          val cnt = !histCount
          fun copyG i =
            if i >= dim then ()
            else (Array.update (q, i, Array.sub (g, i)); copyG (i + 1))
          val () = copyG 0

          fun loopBack k =
            if k < 0 then ()
            else
              let
                val slot = histSlot k
                val sk = Array.sub (sHist, slot)
                val yk = Array.sub (yHist, slot)
                val ak = Array.sub (rhoHist, slot) * dotArrays (sk, q)
                fun subVec i =
                  if i >= dim then ()
                  else (Array.update (q, i, Array.sub (q, i) - ak * Array.sub (yk, i)); subVec (i + 1))
              in
                Array.update (alphaHist, k, ak);
                subVec 0;
                loopBack (k - 1)
              end
          val () = loopBack (cnt - 1)

          val gamma =
            if cnt > 0 then
              let
                val lastSlot = histSlot (cnt - 1)
                val sLast = Array.sub (sHist, lastSlot)
                val yLast = Array.sub (yHist, lastSlot)
                val yy = dotArrays (yLast, yLast)
                val sy = dotArrays (sLast, yLast)
              in
                if yy > 0.0 andalso sy > 0.0 then sy / yy else 1.0
              end
            else
              if gnorm > 1.0 then 1.0 / gnorm else 1.0

          fun scaleQ i =
            if i >= dim then ()
            else (Array.update (d, i, gamma * Array.sub (q, i)); scaleQ (i + 1))
          val () = scaleQ 0

          fun loopFwd k =
            if k >= cnt then ()
            else
              let
                val slot = histSlot k
                val sk = Array.sub (sHist, slot)
                val yk = Array.sub (yHist, slot)
                val beta = Array.sub (rhoHist, slot) * dotArrays (yk, d)
                val coeff = Array.sub (alphaHist, k) - beta
                fun addVec i =
                  if i >= dim then ()
                  else (Array.update (d, i, Array.sub (d, i) + coeff * Array.sub (sk, i)); addVec (i + 1))
              in
                addVec 0;
                loopFwd (k + 1)
              end
          val () = loopFwd 0

          fun negateD i =
            if i >= dim then ()
            else (Array.update (d, i, ~(Array.sub (d, i))); negateD (i + 1))
          val () = negateD 0
        in
          if dotArrays (d, g) >= 0.0 then
            let
              val scale = if gnorm > 1.0 then ~(1.0 / gnorm) else ~1.0
              fun resetSD i =
                if i >= dim then ()
                else (Array.update (d, i, scale * Array.sub (g, i)); resetSD (i + 1))
            in
              histCount := 0;
              resetSD 0
            end
          else ()
        end

      fun runIter iter =
        if iter >= maxIter then ()
        else
          let
            val gg = dotArrays (g, g)
            val gnorm = Math.sqrt gg
            val xx = dotArrays (x, x)
            val xnorm = Math.sqrt xx
            val tol = 1e~6 * (if xnorm > 1.0 then xnorm else 1.0)
          in
            if gnorm <= tol then ()
            else
              let
                val () = computeDirection (iter, gnorm)
                val dg = dotArrays (d, g)
                val f0 = !fRef
                fun lineSearch (lsStep, stepSize) =
                  if lsStep >= maxLineSteps then NONE
                  else
                    let
                      fun buildCand i =
                        if i >= dim then ()
                        else (Array.update (xCand, i, Array.sub (x, i) + stepSize * Array.sub (d, i));
                              buildCand (i + 1))
                      val () = buildCand 0
                      val fNew = evalObjGrad (xCand, gCand)
                    in
                      if Real.isFinite fNew andalso fNew <= f0 + c1 * stepSize * dg then
                        SOME fNew
                      else
                        lineSearch (lsStep + 1, stepSize * 0.5)
                    end
              in
                case lineSearch (0, 1.0) of
                  NONE => ()
                | SOME fNew =>
                    let
                      val sNew = Array.tabulate (dim, fn i => Array.sub (xCand, i) - Array.sub (x, i))
                      val yNew = Array.tabulate (dim, fn i => Array.sub (gCand, i) - Array.sub (g, i))
                      val sy = dotArrays (sNew, yNew)
                      val ss = dotArrays (sNew, sNew)
                      val yy = dotArrays (yNew, yNew)
                      val () =
                        if sy > 1e~12 * Math.sqrt (ss * yy) then
                          pushHistory (sNew, yNew, 1.0 / sy)
                        else ()
                      fun copyBack i =
                        if i >= dim then ()
                        else (
                          Array.update (x, i, Array.sub (xCand, i));
                          Array.update (g, i, Array.sub (gCand, i));
                          copyBack (i + 1)
                        )
                    in
                      copyBack 0;
                      fRef := fNew;
                      runIter (iter + 1)
                    end
              end
          end
    in
      runIter 0;
      x
    end

  fun trainCrf ({l2, maxIter} : {l2 : real, maxIter : int})
               (corpus : (string vector * string vector) list) : crf_model =
    let
      val () =
        if not (Real.isFinite l2) orelse l2 < 0.0 then
          NlpError.fail (NlpError.Format, "trainCrf requires finite l2 >= 0.0")
        else if maxIter < 1 then
          NlpError.fail (NlpError.Format, "trainCrf requires maxIter >= 1")
        else ()
      val (sents, tags, tagToId) = validateAndCollectTags corpus
      val numTags = Vector.length tags

      val featTable : int StringTable.table = StringTable.new 256
      val featListRev : string list ref = ref []
      val numFeatsRef = ref 0
      fun internFeat (f : string) : int =
        case StringTable.find (featTable, f) of
          SOME id => id
        | NONE =>
            let
              val id = !numFeatsRef
              val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, id + 1)
            in
              numFeatsRef := id + 1;
              StringTable.insert (featTable, f, id);
              featListRev := f :: !featListRev;
              id
            end

      val maxSentLen = ref 0
      val encodedSents = Vector.map (fn (ws, ts) =>
        let
          val n = Vector.length ws
          val () = if n > !maxSentLen then maxSentLen := n else ()
          val fVec = extractSentenceFeatures ws
          val featIds = Vector.map (fn fs => Vector.fromList (List.map internFeat fs)) fVec
          val goldIds = Vector.map (fn t => StringMap.lookup (tagToId, t)) ts
        in
          (featIds, goldIds)
        end) sents

      val numFeats = !numFeatsRef
      val featNames = Vector.fromList (List.rev (!featListRev))

      val () = checkParamProd ("CRF trans", numTags, numTags)
      val () = checkParamProd ("CRF emit", numFeats, numTags)
      val startOff = 0
      val endOff = numTags
      val transOff = 2 * numTags
      val emitOff = 2 * numTags + numTags * numTags
      val dim = emitOff + numFeats * numTags
      val () = NlpLimits.checkCap ("CRF params", maxModelParams, dim)

      val maxN = !maxSentLen
      val emitBuf = Array.array (maxN * numTags, 0.0)
      val alphaBuf = Array.array (maxN * numTags, 0.0)
      val betaBuf = Array.array (maxN * numTags, 0.0)
      val scratch = Array.array (numTags, 0.0)

      fun evalObjGrad (theta : real array, grad : real array) : real =
        let
          fun zeroGrad i =
            if i >= dim then ()
            else (Array.update (grad, i, 0.0); zeroGrad (i + 1))
          val () = zeroGrad 0
          val totalNll = ref 0.0

          fun processSent (featIdsVec : int vector vector, goldVec : int vector) =
            let
              val n = Vector.length goldVec

              (* 1. Emission scores *)
              fun fillEmit i =
                if i >= n then ()
                else
                  let
                    val row = i * numTags
                    val fs = Vector.sub (featIdsVec, i)
                    val nf = Vector.length fs
                    fun forTag t =
                      if t >= numTags then ()
                      else
                        let
                          fun sumF (j, acc) =
                            if j >= nf then acc
                            else
                              let val fId = Vector.sub (fs, j)
                              in sumF (j + 1, acc + Array.sub (theta, emitOff + fId * numTags + t)) end
                        in
                          Array.update (emitBuf, row + t, sumF (0, 0.0));
                          forTag (t + 1)
                        end
                  in
                    forTag 0;
                    fillEmit (i + 1)
                  end
              val () = fillEmit 0

              (* 2. Forward pass (alpha) *)
              fun initAlpha t =
                if t >= numTags then ()
                else (
                  Array.update (alphaBuf, t, Array.sub (theta, startOff + t) + Array.sub (emitBuf, t));
                  initAlpha (t + 1)
                )
              val () = initAlpha 0
              fun fwdStep i =
                if i >= n then ()
                else
                  let
                    val curRow = i * numTags
                    val prevRow = (i - 1) * numTags
                    fun forCur cur =
                      if cur >= numTags then ()
                      else
                        let
                          fun fillScr p =
                            if p >= numTags then ()
                            else (
                              Array.update (scratch, p,
                                Array.sub (alphaBuf, prevRow + p)
                                + Array.sub (theta, transOff + p * numTags + cur));
                              fillScr (p + 1)
                            )
                          val () = fillScr 0
                          val lse = logSumExpArr (scratch, 0, numTags)
                        in
                          Array.update (alphaBuf, curRow + cur, Array.sub (emitBuf, curRow + cur) + lse);
                          forCur (cur + 1)
                        end
                  in
                    forCur 0;
                    fwdStep (i + 1)
                  end
              val () = fwdStep 1

              val lastRow = (n - 1) * numTags
              fun fillZ t =
                if t >= numTags then ()
                else (
                  Array.update (scratch, t,
                    Array.sub (alphaBuf, lastRow + t) + Array.sub (theta, endOff + t));
                  fillZ (t + 1)
                )
              val () = fillZ 0
              val logZ = logSumExpArr (scratch, 0, numTags)

              (* 3. Backward pass (beta) *)
              fun initBeta t =
                if t >= numTags then ()
                else (
                  Array.update (betaBuf, lastRow + t, Array.sub (theta, endOff + t));
                  initBeta (t + 1)
                )
              val () = initBeta 0
              fun bwdStep i =
                if i < 0 then ()
                else
                  let
                    val curRow = i * numTags
                    val nextRow = (i + 1) * numTags
                    fun forPrev p =
                      if p >= numTags then ()
                      else
                        let
                          fun fillScr c =
                            if c >= numTags then ()
                            else (
                              Array.update (scratch, c,
                                Array.sub (theta, transOff + p * numTags + c)
                                + Array.sub (emitBuf, nextRow + c)
                                + Array.sub (betaBuf, nextRow + c));
                              fillScr (c + 1)
                            )
                          val () = fillScr 0
                        in
                          Array.update (betaBuf, curRow + p, logSumExpArr (scratch, 0, numTags));
                          forPrev (p + 1)
                        end
                  in
                    forPrev 0;
                    bwdStep (i - 1)
                  end
              val () = bwdStep (n - 2)

              (* 4. Gold score & NLL *)
              val g0 = Vector.sub (goldVec, 0)
              val gLast = Vector.sub (goldVec, n - 1)
              fun sumGold (i, acc) =
                if i >= n then acc
                else
                  let
                    val gi = Vector.sub (goldVec, i)
                    val emitS = Array.sub (emitBuf, i * numTags + gi)
                    val transS =
                      if i > 0 then
                        Array.sub (theta, transOff + Vector.sub (goldVec, i - 1) * numTags + gi)
                      else 0.0
                  in
                    sumGold (i + 1, acc + emitS + transS)
                  end
              val goldScore =
                Array.sub (theta, startOff + g0)
                + Array.sub (theta, endOff + gLast)
                + sumGold (0, 0.0)
              val () = totalNll := !totalNll + (logZ - goldScore)

              (* 5. Accumulate gradients (expected - empirical) *)
              fun accumNodes i =
                if i >= n then ()
                else
                  let
                    val row = i * numTags
                    val fs = Vector.sub (featIdsVec, i)
                    val nf = Vector.length fs
                    val gi = Vector.sub (goldVec, i)
                    fun forTag t =
                      if t >= numTags then ()
                      else
                        let
                          val p = Math.exp (Array.sub (alphaBuf, row + t)
                                            + Array.sub (betaBuf, row + t) - logZ)
                          val () =
                            if i = 0 then
                              Array.update (grad, startOff + t, Array.sub (grad, startOff + t) + p)
                            else ()
                          val () =
                            if i = n - 1 then
                              Array.update (grad, endOff + t, Array.sub (grad, endOff + t) + p)
                            else ()
                          fun addFeat j =
                            if j >= nf then ()
                            else
                              let val idx = emitOff + Vector.sub (fs, j) * numTags + t
                              in
                                Array.update (grad, idx, Array.sub (grad, idx) + p);
                                addFeat (j + 1)
                              end
                        in
                          addFeat 0;
                          forTag (t + 1)
                        end
                    fun subGoldFeat j =
                      if j >= nf then ()
                      else
                        let val idx = emitOff + Vector.sub (fs, j) * numTags + gi
                        in
                          Array.update (grad, idx, Array.sub (grad, idx) - 1.0);
                          subGoldFeat (j + 1)
                        end
                  in
                    forTag 0;
                    subGoldFeat 0;
                    accumNodes (i + 1)
                  end

              fun accumEdges i =
                if i >= n - 1 then ()
                else
                  let
                    val row = i * numTags
                    val nextRow = (i + 1) * numTags
                    val gp = Vector.sub (goldVec, i)
                    val gc = Vector.sub (goldVec, i + 1)
                    fun forPrev p =
                      if p >= numTags then ()
                      else
                        let
                          val ap = Array.sub (alphaBuf, row + p)
                          fun forCur c =
                            if c >= numTags then ()
                            else
                              let
                                val tIdx = transOff + p * numTags + c
                                val prob = Math.exp (
                                  ap + Array.sub (theta, tIdx)
                                  + Array.sub (emitBuf, nextRow + c)
                                  + Array.sub (betaBuf, nextRow + c) - logZ)
                              in
                                Array.update (grad, tIdx, Array.sub (grad, tIdx) + prob);
                                forCur (c + 1)
                              end
                        in
                          forCur 0;
                          forPrev (p + 1)
                        end
                    val goldTIdx = transOff + gp * numTags + gc
                  in
                    forPrev 0;
                    Array.update (grad, goldTIdx, Array.sub (grad, goldTIdx) - 1.0);
                    accumEdges (i + 1)
                  end
            in
              accumNodes 0;
              Array.update (grad, startOff + g0, Array.sub (grad, startOff + g0) - 1.0);
              Array.update (grad, endOff + gLast, Array.sub (grad, endOff + gLast) - 1.0);
              accumEdges 0
            end

          val () = Vector.app processSent encodedSents

          val regSum = ref 0.0
          val () =
            if l2 > 0.0 then
              let
                fun addL2 k =
                  if k >= dim then ()
                  else
                    let val w = Array.sub (theta, k)
                    in
                      regSum := !regSum + w * w;
                      Array.update (grad, k, Array.sub (grad, k) + l2 * w);
                      addL2 (k + 1)
                    end
              in
                addL2 0
              end
            else ()
        in
          !totalNll + 0.5 * l2 * !regSum
        end

      val optTheta = lbfgsOptimize (dim, maxIter, evalObjGrad)

      val startW = Vector.tabulate (numTags, fn t => Array.sub (optTheta, startOff + t))
      val endW = Vector.tabulate (numTags, fn t => Array.sub (optTheta, endOff + t))
      val transW = Vector.tabulate (numTags * numTags, fn i => Array.sub (optTheta, transOff + i))

      fun buildFeatMap (fId, m) =
        if fId >= numFeats then m
        else
          let
            val base = emitOff + fId * numTags
            val wVec = Vector.tabulate (numTags, fn t => Array.sub (optTheta, base + t))
            val hasNonZero = Vector.exists (fn w => Real.abs w > 1e~12) wVec
          in
            if hasNonZero then
              buildFeatMap (fId + 1, StringMap.insert (m, Vector.sub (featNames, fId), wVec))
            else
              buildFeatMap (fId + 1, m)
          end
    in
      {
        tags = tags,
        startW = startW,
        endW = endW,
        transW = transW,
        features = buildFeatMap (0, StringMap.empty)
      }
    end

  fun tagCrf (m : crf_model) (words : string vector) : string vector =
    let
      val n = Vector.length words
      val () = NlpLimits.checkCap ("tokens", #maxTokens NlpLimits.defaults, n)
    in
      if n = 0 then Vector.fromList []
      else
        let
          val tags = #tags m
          val numTags = Vector.length tags
          val startW = #startW m
          val endW = #endW m
          val transW = #transW m
          val fmap = #features m
          val featVec = extractSentenceFeatures words
          fun fillEmit (i, emit) =
            let
              fun zero t = if t >= numTags then () else (Array.update (emit, t, 0.0); zero (t + 1))
              val () = zero 0
              fun addFeat f =
                case StringMap.find (fmap, f) of
                  NONE => ()
                | SOME wVec =>
                    let
                      fun addT t =
                        if t >= numTags then ()
                        else (
                          Array.update (emit, t, Array.sub (emit, t) + Vector.sub (wVec, t));
                          addT (t + 1)
                        )
                    in
                      addT 0
                    end
            in
              List.app addFeat (Vector.sub (featVec, i))
            end
          val path =
            viterbiDecode (
              numTags,
              n,
              fn t => Vector.sub (startW, t),
              fn t => Vector.sub (endW, t),
              fn (p, c) => Vector.sub (transW, p * numTags + c),
              fillEmit
            )
        in
          Vector.map (fn t => Vector.sub (tags, t)) path
        end
    end

  fun saveCrfJson (m : crf_model) : string =
    let
      val tagsJson = Json.Array (Vector.foldr (fn (t, a) => Json.String t :: a) [] (#tags m))
      val startJson = Json.Array (Vector.foldr (fn (w, a) => realToJson w :: a) [] (#startW m))
      val endJson = Json.Array (Vector.foldr (fn (w, a) => realToJson w :: a) [] (#endW m))
      val transJson = Json.Array (Vector.foldr (fn (w, a) => realToJson w :: a) [] (#transW m))
      val featEntries =
        StringMap.foldri (fn (fname, wvec, acc) =>
          let
            val wJson = Json.Array (Vector.foldr (fn (w, a) => realToJson w :: a) [] wvec)
          in
            Json.Object [("f", Json.String fname), ("w", wJson)] :: acc
          end) [] (#features m)
    in
      Json.encode (Json.Object [
        ("format", Json.String "rune-nlp-crf-v1"),
        ("tags", tagsJson),
        ("start", startJson),
        ("end", endJson),
        ("trans", transJson),
        ("features", Json.Array featEntries)
      ])
    end

  fun loadCrfJson (lim : NlpLimits.t) (s : string) : crf_model =
    let
      val root = parseJsonChecked lim s
      val fmt = reqString (root, "format")
      val () =
        if fmt <> "rune-nlp-crf-v1" then
          NlpError.fail (NlpError.Model, "unsupported CRF format: " ^ fmt)
        else ()
      val (tags, numTags) = reqTags (lim, root)
      val () = checkParamProd ("CRF trans", numTags, numTags)
      val startW = reqRealVector (root, "start", numTags)
      val endW = reqRealVector (root, "end", numTags)
      val transW = reqRealVector (root, "trans", numTags * numTags)
      val featItems = reqArray (root, "features")
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize lim, List.length featItems)
      fun parseFeat (item, m) =
        let
          val fname = reqString (item, "f")
          val wVec = reqRealVector (item, "w", numTags)
        in
          StringMap.insert (m, fname, wVec)
        end
      val fmap = List.foldl parseFeat StringMap.empty featItems
    in
      {
        tags = tags,
        startW = startW,
        endW = endW,
        transW = transW,
        features = fmap
      }
    end

  (* ---- Gazetteer & Regex Entity Matchers ---- *)

  fun resolveLeftmostLongest
        (cands : {startByte : int, endByte : int, priority : int, label : string} list)
        (text : string) : entity_match list =
    let
      fun cmp (a : {startByte : int, endByte : int, priority : int, label : string},
               b : {startByte : int, endByte : int, priority : int, label : string}) =
        case Int.compare (#startByte a, #startByte b) of
          EQUAL =>
            (case Int.compare (#endByte b - #startByte b, #endByte a - #startByte a) of
               EQUAL => Int.compare (#priority a, #priority b)
             | ord => ord)
        | ord => ord
      val sorted = ListSort.sort cmp cands
      fun select ([], _, acc) = List.rev acc
        | select (c :: rest, lastEnd, acc) =
            if #startByte c >= lastEnd andalso #endByte c > #startByte c then
              let
                val sp = NlpSpan.byteSpan (#startByte c, #endByte c)
                val item = {
                  label = #label c,
                  text = NlpSpan.slice (text, sp),
                  span = sp
                }
              in
                select (rest, #endByte c, item :: acc)
              end
            else
              select (rest, lastEnd, acc)
    in
      select (sorted, 0, [])
    end

  fun foldWithByteMap (text : string) : string * int vector * int vector =
    let
      val n = String.size text
      val buf = CharBuf.new n
      val startAcc = ref []
      val endAcc = ref []
      fun pushMap (sOff, eOff, folded) =
        let
          val m = String.size folded
          fun loop j =
            if j >= m then ()
            else (
              startAcc := sOff :: !startAcc;
              endAcc := eOff :: !endAcc;
              loop (j + 1)
            )
        in
          CharBuf.pushString (buf, folded);
          loop 0
        end
      fun walk i =
        if i >= n then ()
        else
          let
            val (cp, w) = Utf8.next (text, i)
            val folded = Utf8.implode (CaseFold.foldCodePointFull cp)
          in
            pushMap (i, i + w, folded);
            walk (i + w)
          end
      val () = walk 0
    in
      (CharBuf.toString buf,
       Vector.fromList (List.rev (!startAcc)),
       Vector.fromList (List.rev (!endAcc)))
    end

  fun isBoundaryInVec (bounds : int vector) (off : int) : bool =
    case BinarySearch.find Int.compare (bounds, off) of
      SOME _ => true
    | NONE => false

  fun buildGazetteer ({caseSensitive, tokenBoundary} : gazetteer_options)
                     (entries : (string * string) list) : gazetteer =
    let
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, List.length entries)
      fun addEntry ((phrase, label), m) =
        if phrase = "" orelse label = "" then
          NlpError.fail (NlpError.Format, "gazetteer phrase and label must be non-empty")
        else
          let val key = if caseSensitive then phrase else CaseFold.foldString phrase
          in StringMap.insert (m, key, label) end
      val dedup = List.foldl addEntry StringMap.empty entries
      val pairs = StringMap.toList dedup
      val acPairs = List.map (fn (k, _) => k) pairs
      val ac = NlpTrie.AhoCorasick.build acPairs
      val labels = Vector.fromList (List.map (fn (_, lbl) => lbl) pairs)
    in
      {
        caseSensitive = caseSensitive,
        tokenBoundary = tokenBoundary,
        ac = ac,
        labels = labels
      }
    end

  fun matchGazetteer (gaz : gazetteer) (text : string) : entity_match list =
    let
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size text)
    in
      if String.size text = 0 orelse NlpTrie.AhoCorasick.patternCount (#ac gaz) = 0 then []
      else
        let
          val labels = #labels gaz
          val rawMatches =
            if #caseSensitive gaz then
              List.map (fn m => {
                startByte = #startByte m,
                endByte = #endByte m,
                priority = #patternId m,
                label = Vector.sub (labels, #patternId m)
              }) (NlpTrie.AhoCorasick.searchAll (#ac gaz, text))
            else
              let
                val (folded, startMap, endMap) = foldWithByteMap text
                val fLen = String.size folded
              in
                List.mapPartial (fn m =>
                  let
                    val fs = #startByte m
                    val fe = #endByte m
                  in
                    if fs >= 0 andalso fe > fs andalso fe <= fLen then
                      let
                        val startAligned =
                          fs = 0 orelse Vector.sub (startMap, fs) <> Vector.sub (startMap, fs - 1)
                        val endAligned =
                          fe = fLen orelse Vector.sub (endMap, fe - 1) <> Vector.sub (endMap, fe)
                      in
                        if startAligned andalso endAligned then
                          SOME {
                            startByte = Vector.sub (startMap, fs),
                            endByte = Vector.sub (endMap, fe - 1),
                            priority = #patternId m,
                            label = Vector.sub (labels, #patternId m)
                          }
                        else NONE
                      end
                    else NONE
                  end) (NlpTrie.AhoCorasick.searchAll (#ac gaz, folded))
              end
          val filtered =
            if #tokenBoundary gaz then
              let
                val bounds = Vector.fromList (WordBreak.boundaries text)
                val isB = isBoundaryInVec bounds
              in
                List.filter (fn m => isB (#startByte m) andalso isB (#endByte m)) rawMatches
              end
            else rawMatches
        in
          resolveLeftmostLongest filtered text
        end
    end

  fun regexMatcher (rules : (string * string) list) : string -> entity_match list =
    let
      val () = NlpLimits.checkCap ("vocabSize", #maxVocabSize NlpLimits.defaults, List.length rules)
      val compiled =
        List.map (fn (pattern, label) =>
          let
            val () =
              if label = "" then
                NlpError.fail (NlpError.Format, "regexMatcher label must be non-empty")
              else ()
            val re =
              Regex.compile {
                dialect = Regex.PcreLite,
                flags = Regex.defaultFlags,
                maxSteps = NONE
              } pattern
              handle Regex.RegexError {message, ...} =>
                NlpError.fail (NlpError.Regex, message)
          in
            (re, label)
          end) rules
    in
      fn text =>
        let
          val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size text)
          fun runRule ((re, label), (idx, acc)) =
            let
              val ms =
                Regex.findAll (re, text)
                handle Regex.RegexError {message, ...} =>
                  NlpError.fail (NlpError.Regex, message)
              fun addMatch (m : Regex.match_result, a) =
                let val {start, length} = #whole m
                in
                  if length > 0 then
                    {
                      startByte = start,
                      endByte = start + length,
                      priority = idx,
                      label = label
                    } :: a
                  else a
                end
            in
              (idx + 1, List.foldl addMatch acc ms)
            end
          val (_, cands) = List.foldl runRule (0, []) compiled
        in
          resolveLeftmostLongest cands text
        end
    end
end
