(* Composable functional NLP pipelines over `NlpDoc.t` (docs/plans/lib/nlp.md, M12).

   Implements: NLP_PIPELINE *)
structure NlpPipeline :> NLP_PIPELINE =
struct
  datatype pos_tagger =
      PosPerceptron of NlpTag.perceptron_model
    | PosHmm of NlpTag.hmm_model
    | PosCrf of NlpTag.crf_model
    | PosCustom of string vector -> string vector

  datatype ner_tagger =
      NerPerceptron of NlpTag.scheme * NlpTag.perceptron_model
    | NerHmm of NlpTag.scheme * NlpTag.hmm_model
    | NerCrf of NlpTag.scheme * NlpTag.crf_model
    | NerGazetteer of NlpTag.gazetteer
    | NerRegex of (string * string) list

  datatype t = Pipeline of (string * (NlpDoc.t -> NlpDoc.t)) list

  val empty : t = Pipeline []

  fun withStage (name : string, f : NlpDoc.t -> NlpDoc.t) (Pipeline stagesRev) : t =
    Pipeline ((name, f) :: stagesRev)

  fun segmentStage (punktOpt : NlpSegment.punkt_model option) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val seg = NlpSegment.segmentDoc punktOpt (NlpDoc.text doc)
      val seg1 =
        case NlpDoc.language doc of
          SOME lang => NlpDoc.withLanguage lang seg
        | NONE => seg
    in
      List.foldl (fn (kv, d) => NlpDoc.withProp kv d) seg1 (NlpDoc.props doc)
    end

  fun withSegmenter (punktOpt : NlpSegment.punkt_model option) (p : t) : t =
    withStage ("segment", segmentStage punktOpt) p

  fun langDetectStage (det : LangDetect.detector) (doc : NlpDoc.t) : NlpDoc.t =
    case LangDetect.detect det (NlpDoc.text doc) of
      SOME pred => NlpDoc.withLanguage (#iso639_1 pred) doc
    | NONE => doc

  fun withLangDetect (det : LangDetect.detector) (p : t) : t =
    withStage ("langDetect", langDetectStage det) p

  fun lemmatizeWith (lemmaFn : string option -> string -> string) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks = NlpDoc.tokens doc
      val updated = Vector.map (fn tok : NlpDoc.token => {
        id = #id tok,
        form = #form tok,
        span = #span tok,
        lemma = SOME (lemmaFn (#upos tok) (#form tok)),
        upos = #upos tok,
        xpos = #xpos tok,
        feats = #feats tok,
        head = #head tok,
        deprel = #deprel tok,
        spaceAfter = #spaceAfter tok
      }) toks
    in
      NlpDoc.withTokens updated doc
    end

  fun withLemmatizer (lemmaFn : string option -> string -> string) (p : t) : t =
    withStage ("lemmatizer", lemmatizeWith lemmaFn) p

  fun sentenceRanges (doc : NlpDoc.t) : (int * int) list =
    let
      val toks = NlpDoc.tokens doc
      val n = Vector.length toks
      val sents = NlpDoc.sentences doc
      val ns = Vector.length sents
    in
      if n = 0 then []
      else if ns = 0 then [(0, n)]
      else List.tabulate (ns, fn i =>
        let val s = Vector.sub (sents, i)
        in (#startToken s, #endToken s) end)
    end

  fun posTagWith (tagFn : string vector -> string vector) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks = NlpDoc.tokens doc
      val n = Vector.length toks
    in
      if n = 0 then doc
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (toks, i))
          fun tagSlice (lo, hi) =
            if hi <= lo then ()
            else
              let
                val len = hi - lo
                val forms = Vector.tabulate (len, fn k => #form (Vector.sub (toks, lo + k)))
                val tags = tagFn forms
                val _ =
                  if Vector.length tags <> len then
                    NlpError.fail (
                      NlpError.Format,
                      "POS tagger returned " ^ Int.toString (Vector.length tags)
                      ^ " tags for " ^ Int.toString len ^ " tokens"
                    )
                  else ()
                fun update k =
                  if k >= len then ()
                  else
                    let val tok = Array.sub (arr, lo + k)
                    in
                      Array.update (arr, lo + k, {
                        id = #id tok,
                        form = #form tok,
                        span = #span tok,
                        lemma = #lemma tok,
                        upos = SOME (Vector.sub (tags, k)),
                        xpos = #xpos tok,
                        feats = #feats tok,
                        head = #head tok,
                        deprel = #deprel tok,
                        spaceAfter = #spaceAfter tok
                      });
                      update (k + 1)
                    end
              in
                update 0
              end
        in
          List.app tagSlice (sentenceRanges doc);
          NlpDoc.withTokens (Array.vector arr) doc
        end
    end

  fun withPosTagger (tagger : pos_tagger) (p : t) : t =
    let
      val (name, tagFn) =
        case tagger of
          PosPerceptron m => ("pos:perceptron", NlpTag.tagPerceptron m)
        | PosHmm m => ("pos:hmm", NlpTag.tagHmm m)
        | PosCrf m => ("pos:crf", NlpTag.tagCrf m)
        | PosCustom f => ("pos:custom", f)
    in
      withStage (name, posTagWith tagFn) p
    end

  fun nerSequenceWith (sch : NlpTag.scheme, tagFn : string vector -> string vector) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks = NlpDoc.tokens doc
      val n = Vector.length toks
    in
      if n = 0 then NlpDoc.withEntities (Vector.fromList []) doc
      else
        let
          fun collectSent ((lo, hi), acc) =
            if hi <= lo then acc
            else
              let
                val len = hi - lo
                val forms = Vector.tabulate (len, fn k => #form (Vector.sub (toks, lo + k)))
                val tags = tagFn forms
                val _ =
                  if Vector.length tags <> len then
                    NlpError.fail (
                      NlpError.Format,
                      "NER tagger returned " ^ Int.toString (Vector.length tags)
                      ^ " tags for " ^ Int.toString len ^ " tokens"
                    )
                  else ()
                val spans = NlpTag.decodeEntities sch tags
                fun addSpan (sp : NlpTag.entity_span, a) =
                  let
                    val absStart = lo + #startToken sp
                    val absEnd = lo + #endToken sp
                  in
                    if absStart < lo orelse absEnd <= absStart orelse absEnd > hi then a
                    else
                      let
                        val loB = #startByte (#span (Vector.sub (toks, absStart)))
                        val hiB = #endByte (#span (Vector.sub (toks, absEnd - 1)))
                        val ent : NlpDoc.entity = {
                          label = #label sp,
                          startToken = absStart,
                          endToken = absEnd,
                          span = NlpSpan.byteSpan (loB, Int.max (loB, hiB)),
                          score = 1.0
                        }
                      in
                        ent :: a
                      end
                  end
              in
                List.foldl addSpan acc spans
              end
          val ents = List.rev (List.foldl collectSent [] (sentenceRanges doc))
        in
          NlpDoc.withEntities (Vector.fromList ents) doc
        end
    end

  fun alignMatchToTokens (toks : NlpDoc.token vector) (m : NlpTag.entity_match) : NlpDoc.entity =
    let
      val n = Vector.length toks
      val sp = #span m
      val mLo = #startByte sp
      val mHi = #endByte sp
      fun findFirst i =
        if i >= n then NONE
        else
          let val tsp = #span (Vector.sub (toks, i))
          in
            if #endByte tsp > mLo andalso #startByte tsp < mHi then SOME i
            else if #startByte tsp >= mHi then NONE
            else findFirst (i + 1)
          end
      fun findEnd i =
        if i >= n then i
        else
          let val tsp = #span (Vector.sub (toks, i))
          in
            if #startByte tsp < mHi andalso #endByte tsp > mLo then findEnd (i + 1)
            else i
          end
      fun findInsert i =
        if i >= n then n
        else if #startByte (#span (Vector.sub (toks, i))) >= mHi then i
        else findInsert (i + 1)
      val (startTok, endTok) =
        case findFirst 0 of
          SOME lo => (lo, findEnd (lo + 1))
        | NONE => let val k = findInsert 0 in (k, k) end
    in
      {
        label = #label m,
        startToken = startTok,
        endToken = endTok,
        span = sp,
        score = 1.0
      }
    end

  fun tokensSortedBySpan (toks : NlpDoc.token vector) : bool =
    let
      val n = Vector.length toks
      fun check (i, prevS, prevE) =
        if i >= n then true
        else
          let val sp = #span (Vector.sub (toks, i))
          in
            if #startByte sp < prevS orelse #endByte sp < prevE then false
            else check (i + 1, #startByte sp, #endByte sp)
          end
    in
      check (0, 0, 0)
    end

  fun alignMatchToTokensSorted (toks : NlpDoc.token vector) (m : NlpTag.entity_match) : NlpDoc.entity =
    let
      val n = Vector.length toks
      val sp = #span m
      val mLo = #startByte sp
      val mHi = #endByte sp
      val i0 = BinarySearch.partitionPoint
        (fn i => #endByte (#span (Vector.sub (toks, i))) <= mLo) (0, n)
      fun findEnd i =
        if i >= n then i
        else
          let val tsp = #span (Vector.sub (toks, i))
          in
            if #startByte tsp < mHi andalso #endByte tsp > mLo then findEnd (i + 1)
            else i
          end
      val (startTok, endTok) =
        if i0 < n andalso #startByte (#span (Vector.sub (toks, i0))) < mHi then
          (i0, findEnd (i0 + 1))
        else
          let
            val k = BinarySearch.partitionPoint
              (fn i => #startByte (#span (Vector.sub (toks, i))) < mHi) (0, n)
          in
            (k, k)
          end
    in
      {
        label = #label m,
        startToken = startTok,
        endToken = endTok,
        span = sp,
        score = 1.0
      }
    end

  fun nerMatchWith (matchFn : string -> NlpTag.entity_match list) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks = NlpDoc.tokens doc
      val matches = matchFn (NlpDoc.text doc)
      val alignFn =
        if tokensSortedBySpan toks then alignMatchToTokensSorted toks
        else alignMatchToTokens toks
      val ents = List.map alignFn matches
    in
      NlpDoc.withEntities (Vector.fromList ents) doc
    end

  fun withNerTagger (tagger : ner_tagger) (p : t) : t =
    case tagger of
      NerPerceptron (sch, m) =>
        withStage ("ner:perceptron", nerSequenceWith (sch, NlpTag.tagPerceptron m)) p
    | NerHmm (sch, m) =>
        withStage ("ner:hmm", nerSequenceWith (sch, NlpTag.tagHmm m)) p
    | NerCrf (sch, m) =>
        withStage ("ner:crf", nerSequenceWith (sch, NlpTag.tagCrf m)) p
    | NerGazetteer gaz =>
        withStage ("ner:gazetteer", nerMatchWith (NlpTag.matchGazetteer gaz)) p
    | NerRegex rules =>
        let val matcher = NlpTag.regexMatcher rules
        in withStage ("ner:regex", nerMatchWith matcher) p end

  fun withDepParser (model : NlpParse.dep_model) (p : t) : t =
    withStage ("depParser", NlpParse.parseDep model) p

  fun stageNames (Pipeline stagesRev) : string list =
    List.rev (List.map #1 stagesRev)

  fun runDoc (Pipeline stagesRev) (doc : NlpDoc.t) : NlpDoc.t =
    let
      val () = NlpLimits.checkCap ("inputBytes", #maxInputBytes NlpLimits.defaults, String.size (NlpDoc.text doc))
    in
      List.foldr (fn ((_, f), d) => f d) doc stagesRev
    end

  fun run (p : t) (text : string) : NlpDoc.t =
    runDoc p (NlpDoc.empty text)

  fun runBatch (p : t) (texts : string list) : NlpDoc.t list =
    List.map (run p) texts
end
