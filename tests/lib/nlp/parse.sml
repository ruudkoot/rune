(* libraries: test/unit collections unicode json nlp *)
(* Unit tests for NlpParse: PTB S-expressions, deep-nesting bomb rejection,
   PCFG induction, CKY vs Earley agreement on non-CNF/ambiguous grammars,
   maxChartLen bomb rejection, ArcStandard/ArcEager/ArcHybrid/Swap dependency
   parsing including non-projective crossing arcs, and JSON model round-trip (M11). *)
structure NlpParseTests =
struct
  val check = Expect.that
  val raises = Expect.raises

  structure E = NlpError
  structure L = NlpLimits
  structure P = NlpParse

  fun isErr cat (E.Error {category = c, ...}) = c = cat
    | isErr _ _ = false

  fun approxEq (a : real, b : real) : bool =
    Real.abs (a - b) <= 1e~9 * (1.0 + Real.abs a + Real.abs b)

  fun repeatStr (k : int, s : string) : string =
    let
      val buf = CharBuf.new (k * String.size s)
      fun loop i = if i >= k then () else (CharBuf.pushString (buf, s); loop (i + 1))
    in
      loop 0;
      CharBuf.toString buf
    end

  fun makeDoc (words : (string * string * int * string) list) : NlpDoc.t =
    let
      val buf = CharBuf.new 64
      fun build ([], _, acc) = List.rev acc
        | build ((w, upos, head, deprel) :: rest, idx, acc) =
            let
              val () = if idx > 1 then CharBuf.pushChar (buf, #" ") else ()
              val startB = CharBuf.length buf
              val () = CharBuf.pushString (buf, w)
              val endB = CharBuf.length buf
              val tok : NlpDoc.token = {
                id = idx,
                form = w,
                span = NlpSpan.byteSpan (startB, endB),
                lemma = NONE,
                upos = SOME upos,
                xpos = NONE,
                feats = [],
                head = SOME head,
                deprel = SOME deprel,
                spaceAfter = not (List.null rest)
              }
            in
              build (rest, idx + 1, tok :: acc)
            end
      val toks = Vector.fromList (build (words, 1, []))
      val txt = CharBuf.toString buf
      val sent : NlpDoc.sentence = {
        startToken = 0,
        endToken = Vector.length toks,
        span = NlpSpan.byteSpan (0, String.size txt)
      }
    in
      NlpDoc.fromTokens {
        text = txt,
        tokens = toks,
        sentences = if Vector.length toks = 0 then Vector.fromList [] else Vector.fromList [sent]
      }
    end

  fun stripHeads (doc : NlpDoc.t) : NlpDoc.t =
    let
      val toks' = Vector.map (fn (t : NlpDoc.token) => {
        id = #id t,
        form = #form t,
        span = #span t,
        lemma = #lemma t,
        upos = #upos t,
        xpos = #xpos t,
        feats = #feats t,
        head = NONE,
        deprel = NONE,
        spaceAfter = #spaceAfter t
      }) (NlpDoc.tokens doc)
    in
      NlpDoc.withTokens toks' doc
    end

  fun evalUasLas (preds : NlpDoc.t list, golds : NlpDoc.t list) : real * real =
    let
      fun step ([], [], uOk, lOk, tot) =
            if tot = 0 then (1.0, 1.0)
            else (Real.fromInt uOk / Real.fromInt tot, Real.fromInt lOk / Real.fromInt tot)
        | step (pd :: ps, gd :: gs, uOk, lOk, tot) =
            let
              val pts = NlpDoc.tokens pd
              val gts = NlpDoc.tokens gd
              val n = Vector.length gts
              fun cnt (i, u, l) =
                if i >= n then (u, l)
                else
                  let
                    val pt = Vector.sub (pts, i)
                    val gt = Vector.sub (gts, i)
                    val hMatch = (#head pt = #head gt)
                    val rMatch = hMatch andalso (#deprel pt = #deprel gt)
                  in
                    cnt (i + 1, if hMatch then u + 1 else u, if rMatch then l + 1 else l)
                  end
              val (du, dl) = cnt (0, 0, 0)
            in
              step (ps, gs, uOk + du, lOk + dl, tot + n)
            end
        | step _ = (0.0, 0.0)
    in
      step (preds, golds, 0, 0, 0)
    end

  fun isValidDepTree (toks : NlpDoc.token vector) : bool =
    let
      val n = Vector.length toks
      fun checkNode i =
        if i >= n then true
        else
          case (#head (Vector.sub (toks, i)), #deprel (Vector.sub (toks, i))) of
            (SOME h, SOME r) =>
              if h < 0 orelse h > n orelse h = i + 1 orelse r = "" then false
              else
                let
                  fun reachesRoot (cur, steps) =
                    if cur = 0 then true
                    else if steps > n then false
                    else
                      case #head (Vector.sub (toks, cur - 1)) of
                        SOME nh => reachesRoot (nh, steps + 1)
                      | NONE => false
                in
                  reachesRoot (h, 0) andalso checkNode (i + 1)
                end
          | _ => false
    in
      checkNode 0
    end

  fun hasCrossingArcs (toks : NlpDoc.token vector) : bool =
    let
      val n = Vector.length toks
      fun arcBounds i =
        let
          val dep = i + 1
          val h = valOf (#head (Vector.sub (toks, i)))
        in
          if h = 0 then NONE
          else if h < dep then SOME (h, dep)
          else SOME (dep, h)
        end
      fun crosses ((a, b), (c, d)) =
        (a < c andalso c < b andalso b < d)
        orelse (c < a andalso a < d andalso d < b)
      fun checkPair (i, j) =
        if i >= n then false
        else if j >= n then checkPair (i + 1, i + 2)
        else
          case (arcBounds i, arcBounds j) of
            (SOME ab, SOME cd) => crosses (ab, cd) orelse checkPair (i, j + 1)
          | _ => checkPair (i, j + 1)
    in
      checkPair (0, 1)
    end

  fun testSexprRoundTripAndBombs () =
    let
      val s1 = "(S (NP (DT the) (JJ big) (NN dog)) (VP (VBD chased) (NP (DT a) (NN cat))) (. .))"
      val t1 = P.treeFromSexpr L.defaults s1
      val s1Out = P.treeToSexpr t1

      val tSpecial = P.Node ("NP", [
        P.Leaf ("NN", "two words"),
        P.Leaf ("SYM", "(paren)"),
        P.Leaf ("SYM", "a\"b\\c")
      ])
      val tSpecialRt = P.treeFromSexpr L.defaults (P.treeToSexpr tSpecial)

      val ptbAnon = P.treeFromSexpr L.defaults "( (S (NP (NNP Alice)) (VP (VBZ runs))) )"

      val deepBomb5000 = repeatStr (5000, "(S ") ^ "(NN x)" ^ repeatStr (5000, ")")
      val deepParens100k = repeatStr (100000, "(") ^ "x" ^ repeatStr (100000, ")")
      val wideBomb = "(S " ^ repeatStr (40, "(NN x) ") ^ ")"
      val smallTokLim : L.t = {
        maxInputBytes = #maxInputBytes L.defaults,
        maxTokens = 20,
        maxVocabSize = #maxVocabSize L.defaults,
        maxMerges = #maxMerges L.defaults,
        maxAffixRules = #maxAffixRules L.defaults,
        maxCompoundDepth = #maxCompoundDepth L.defaults,
        maxSuggestions = #maxSuggestions L.defaults,
        maxChartLen = #maxChartLen L.defaults,
        maxBeamWidth = #maxBeamWidth L.defaults,
        maxDecompressedBytes = #maxDecompressedBytes L.defaults
      }
      val smallByteLim : L.t = {
        maxInputBytes = 8,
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
    in
      check ("PTB S-expr round-trips losslessly",
        s1Out = s1 andalso P.treeFromSexpr L.defaults s1Out = t1);
      check ("treeYield extracts exact POS/word vector",
        P.treeYield t1 = Vector.fromList [
          ("DT", "the"), ("JJ", "big"), ("NN", "dog"),
          ("VBD", "chased"), ("DT", "a"), ("NN", "cat"), (".", ".")
        ]);
      check ("quoted atoms with spaces, parens, quotes, backslashes round-trip",
        tSpecialRt = tSpecial);
      check ("PTB anonymous outer wrapper parses cleanly as ROOT",
        case ptbAnon of
          P.Node ("ROOT", [P.Node ("S", _)]) => true
        | _ => false);
      raises ("deep S-expr nesting bomb rejected under defaults", isErr E.LimitExceeded, fn () =>
        ignore (P.treeFromSexpr L.defaults deepBomb5000));
      raises ("deep raw parens 100k bomb rejected under strict", isErr E.LimitExceeded, fn () =>
        ignore (P.treeFromSexpr L.strict deepParens100k));
      raises ("deep raw parens 100k bomb rejected under defaults", isErr E.LimitExceeded, fn () =>
        ignore (P.treeFromSexpr L.defaults deepParens100k));
      raises ("wide S-expr rejected by maxTokens", isErr E.LimitExceeded, fn () =>
        ignore (P.treeFromSexpr smallTokLim wideBomb));
      raises ("oversized S-expr rejected by maxInputBytes", isErr E.LimitExceeded, fn () =>
        ignore (P.treeFromSexpr smallByteLim s1));
      raises ("empty S-expr string raises Syntax", isErr E.Syntax, fn () =>
        ignore (P.treeFromSexpr L.defaults "   "));
      raises ("empty parens () raises Syntax", isErr E.Syntax, fn () =>
        ignore (P.treeFromSexpr L.defaults "()"));
      raises ("unclosed ( raises Syntax", isErr E.Syntax, fn () =>
        ignore (P.treeFromSexpr L.defaults "(S (NN dog)"));
      raises ("trailing junk raises Syntax", isErr E.Syntax, fn () =>
        ignore (P.treeFromSexpr L.defaults "(NN dog) (NN cat)"));
      raises ("mixed bare atom after child raises Syntax", isErr E.Syntax, fn () =>
        ignore (P.treeFromSexpr L.defaults "(S (NN dog) bark)"))
    end

  fun testPcfgCkyVsEarley () =
    let
      (* Ambiguous + non-CNF treebank: ternary VP, unary S -> VP, PP attachment *)
      val tA = P.treeFromSexpr L.defaults
        "(S (NP (PRP I)) (VP (VBD saw) (NP (DT the) (NN man)) (PP (IN with) (NP (DT a) (NN telescope)))))"
      val tB = P.treeFromSexpr L.defaults
        "(S (NP (PRP I)) (VP (VBD saw) (NP (DT the) (NN cat)) (PP (IN with) (NP (DT a) (NN camera)))))"
      val tC = P.treeFromSexpr L.defaults
        "(S (NP (PRP I)) (VP (VBD saw) (NP (NP (DT the) (NN bird)) (PP (IN with) (NP (DT a) (NN wing))))))"
      val tD = P.treeFromSexpr L.defaults
        "(S (VP (VB run)))"

      val gInduced = P.inducePcfg [tA, tB, tC, tD]
      val sent1 = P.treeYield tA
      val cky1 = P.parseCky L.defaults gInduced sent1
      val ear1 = P.parseEarley L.defaults gInduced sent1

      (* Unseen word with known POS tag *)
      val sentUnseen = Vector.fromList [
        ("PRP", "I"), ("VBD", "saw"), ("DT", "the"), ("NN", "hound"),
        ("IN", "with"), ("DT", "a"), ("NN", "lens")
      ]
      val ckyUnseen = P.parseCky L.defaults gInduced sentUnseen
      val earUnseen = P.parseEarley L.defaults gInduced sentUnseen

      (* Unary chain sentence *)
      val sentUnary = P.treeYield tD
      val ckyUnary = P.parseCky L.defaults gInduced sentUnary
      val earUnary = P.parseEarley L.defaults gInduced sentUnary

      (* Untagged sentence disambiguated via lexical probabilities *)
      val sentUntagged = Vector.fromList [("", "I"), ("", "saw"), ("", "the"), ("", "man"), ("", "with"), ("", "a"), ("", "telescope")]
      val ckyUntagged = P.parseCky L.defaults gInduced sentUntagged
      val earUntagged = P.parseEarley L.defaults gInduced sentUntagged

      (* Explicit non-CNF grammar with left recursion, unary chains, ternary rules, and epsilon *)
      val gNonCnf = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = ["NP", "VP"], prob = 0.8},
          {lhs = "S", rhs = ["VP"], prob = 0.2},
          {lhs = "NP", rhs = ["DT", "NN"], prob = 0.6},
          {lhs = "NP", rhs = ["NP", "PP"], prob = 0.4},
          {lhs = "VP", rhs = ["VBD", "NP", "PP"], prob = 0.5},
          {lhs = "VP", rhs = ["VBD", "NP", "OPT"], prob = 0.3},
          {lhs = "VP", rhs = ["VBD"], prob = 0.2},
          {lhs = "PP", rhs = ["IN", "NP"], prob = 1.0},
          {lhs = "OPT", rhs = [], prob = 0.7},
          {lhs = "OPT", rhs = ["RB"], prob = 0.3}
        ]
      }
      val sentAmbig = Vector.fromList [
        ("DT", "the"), ("NN", "girl"), ("VBD", "saw"),
        ("DT", "the"), ("NN", "boy"), ("IN", "with"),
        ("DT", "a"), ("NN", "scope")
      ]
      val ckyAmbig = P.parseCky L.defaults gNonCnf sentAmbig
      val earAmbig = P.parseEarley L.defaults gNonCnf sentAmbig

      (* Compare VP attachment vs NP attachment probabilities:
         VP -> VBD NP PP: 0.8 * 0.6 * (0.5 * 0.6 * (1.0 * 0.6)) = 0.0864
         VP -> VBD NP OPT(eps) with NP -> NP PP: 0.8 * 0.6 * (0.3 * (0.4 * 0.6 * 1.0 * 0.6) * 0.7) = 0.0145152
         So VP-attachment MUST win with prob = 0.0864! *)
      val expectedAmbigProb = 0.8 * 0.6 * 0.5 * 0.6 * 1.0 * 0.6

      val sentEpsTest = Vector.fromList [("DT", "the"), ("NN", "girl"), ("VBD", "saw"), ("DT", "the"), ("NN", "boy")]
      val ckyEps = P.parseCky L.defaults gNonCnf sentEpsTest
      val earEps = P.parseEarley L.defaults gNonCnf sentEpsTest

      (* Challenger regression: epsilon + unary rules on RHS of nullable binary/ternary rules *)
      val gEpsUnary = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = ["A", "B"], prob = 1.0},
          {lhs = "A", rhs = [], prob = 0.4},
          {lhs = "A", rhs = ["XA"], prob = 0.6},
          {lhs = "B", rhs = [], prob = 0.5},
          {lhs = "B", rhs = ["XB"], prob = 0.5}
        ]
      }
      val sEpsU1 = Vector.fromList [("XA", "a")]
      val sEpsU2 = Vector.fromList [("XB", "b")]
      val sEpsU3 = Vector.fromList [("XA", "a"), ("XB", "b")]
      val sEpsU0 = Vector.fromList []

      val gEpsChain = P.pcfgFromRules {
        start = "TOP",
        rules = [
          {lhs = "TOP", rhs = ["S", "D"], prob = 1.0},
          {lhs = "S", rhs = ["A", "B", "C"], prob = 1.0},
          {lhs = "A", rhs = [], prob = 0.5},
          {lhs = "B", rhs = ["U"], prob = 0.8},
          {lhs = "U", rhs = ["XB"], prob = 0.5},
          {lhs = "C", rhs = [], prob = 0.25},
          {lhs = "D", rhs = [], prob = 0.5}
        ]
      }
      val gEpsSand = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = ["E1", "X", "E2", "Y", "E3"], prob = 1.0},
          {lhs = "E1", rhs = [], prob = 0.5},
          {lhs = "E2", rhs = [], prob = 0.5},
          {lhs = "E3", rhs = [], prob = 0.5}
        ]
      }
      val gManyNull = P.pcfgFromRules {
        start = "S",
        rules = [
          {lhs = "S", rhs = List.tabulate (20, fn _ => "A"), prob = 1.0},
          {lhs = "A", rhs = [], prob = 0.5},
          {lhs = "A", rhs = ["X"], prob = 0.5}
        ]
      }
      val sManyNull1 = Vector.fromList [("X", "x")]
      val sManyNull2 = Vector.fromList [("X", "x"), ("X", "y")]
      val expProb20 = Math.pow (0.5, 20.0)
      fun ckyEarleyAgree (g, sent) =
        case (P.parseCky L.defaults g sent, P.parseEarley L.defaults g sent) of
          (SOME (ct, cp), SOME (et, ep)) => ct = et andalso approxEq (cp, ep) andalso cp > 0.0
        | _ => false

      val sentBad = Vector.fromList [("DT", "the"), ("DT", "a")]
      val tinyChartLim : L.t = {
        maxInputBytes = #maxInputBytes L.strict,
        maxTokens = #maxTokens L.strict,
        maxVocabSize = #maxVocabSize L.strict,
        maxMerges = #maxMerges L.strict,
        maxAffixRules = #maxAffixRules L.strict,
        maxCompoundDepth = #maxCompoundDepth L.strict,
        maxSuggestions = #maxSuggestions L.strict,
        maxChartLen = 4,
        maxBeamWidth = #maxBeamWidth L.strict,
        maxDecompressedBytes = #maxDecompressedBytes L.strict
      }
      val longSent257 = Vector.tabulate (257, fn _ => ("NN", "x"))
    in
      check ("CKY and Earley agree on induced ambiguous non-CNF treebank",
        case (cky1, ear1) of
          (SOME (ct, cp), SOME (et, ep)) => ct = et andalso approxEq (cp, ep) andalso cp > 0.0
        | _ => false);
      check ("CKY and Earley agree on unseen words with known POS tags",
        case (ckyUnseen, earUnseen) of
          (SOME (ct, cp), SOME (et, ep)) => ct = et andalso approxEq (cp, ep) andalso cp > 0.0
        | _ => false);
      check ("CKY and Earley agree on unary chain S -> VP -> VB",
        case (ckyUnary, earUnary) of
          (SOME (ct, cp), SOME (et, ep)) => ct = tD andalso et = tD andalso approxEq (cp, ep)
        | _ => false);
      check ("CKY and Earley agree on untagged lexical input",
        case (ckyUntagged, earUntagged) of
          (SOME (ct, cp), SOME (et, ep)) => ct = et andalso approxEq (cp, ep)
        | _ => false);
      check ("CKY and Earley agree on non-CNF ambiguous grammar and exact Viterbi prob",
        case (ckyAmbig, earAmbig) of
          (SOME (ct, cp), SOME (et, ep)) =>
            ct = et andalso approxEq (cp, expectedAmbigProb) andalso approxEq (ep, expectedAmbigProb)
        | _ => false);
      check ("CKY and Earley agree on epsilon-rule derivation",
        case (ckyEps, earEps) of
          (SOME (ct, cp), SOME (et, ep)) => ct = et andalso approxEq (cp, ep)
        | _ => false);
      check ("CKY and Earley agree on epsilon + unary-rule PCFG (Challenger repro)",
        ckyEarleyAgree (gEpsUnary, sEpsU1)
        andalso ckyEarleyAgree (gEpsUnary, sEpsU2)
        andalso ckyEarleyAgree (gEpsUnary, sEpsU3)
        andalso ckyEarleyAgree (gEpsUnary, sEpsU0)
        andalso (case P.parseCky L.defaults gEpsUnary sEpsU1 of
                   SOME (_, p) => approxEq (p, 0.3)
                 | NONE => false));
      check ("CKY and Earley agree on chained unary + multi-nullable ternary grammar",
        ckyEarleyAgree (gEpsChain, Vector.fromList [("XB", "b")])
        andalso (case P.parseCky L.defaults gEpsChain (Vector.fromList [("XB", "b")]) of
                   SOME (t, p) =>
                     approxEq (p, 0.8 * 0.5 * 0.5 * 0.25 * 0.5)
                     andalso P.treeToSexpr t = "(TOP (S (A) (B (U (XB b))) (C)) (D))"
                 | NONE => false));
      check ("CKY and Earley preserve child order with interleaved omitted nullables",
        ckyEarleyAgree (gEpsSand, Vector.fromList [("X", "x"), ("Y", "y")])
        andalso (case P.parseCky L.defaults gEpsSand (Vector.fromList [("X", "x"), ("Y", "y")]) of
                   SOME (t, p) =>
                     approxEq (p, 0.125)
                     andalso P.treeToSexpr t = "(S (E1) (X x) (E2) (Y y) (E3))"
                 | NONE => false));
      check ("CKY handles 20-nullable-RHS rule in polynomial time and agrees with Earley",
        (case (P.parseCky L.defaults gManyNull sManyNull1, P.parseEarley L.defaults gManyNull sManyNull1) of
           (SOME (ct, cp), SOME (_, ep)) =>
             Real.abs (cp - expProb20) <= 1e~12
             andalso Real.abs (ep - expProb20) <= 1e~12
             andalso P.treeYield ct = sManyNull1
             andalso (case ct of P.Node ("S", cs) => List.length cs = 20 | _ => false)
         | _ => false)
        andalso
        (case (P.parseCky L.defaults gManyNull sManyNull2, P.parseEarley L.defaults gManyNull sManyNull2) of
           (SOME (ct, cp), SOME (_, ep)) =>
             Real.abs (cp - expProb20) <= 1e~12
             andalso Real.abs (ep - expProb20) <= 1e~12
             andalso P.treeYield ct = sManyNull2
             andalso (case ct of P.Node ("S", cs) => List.length cs = 20 | _ => false)
         | _ => false));
      check ("ungrammatical sentence returns NONE in CKY and Earley",
        not (Option.isSome (P.parseCky L.defaults gNonCnf sentBad))
        andalso not (Option.isSome (P.parseEarley L.defaults gNonCnf sentBad)));
      check ("empty sentence without epsilon start returns NONE",
        not (Option.isSome (P.parseCky L.defaults gNonCnf (Vector.fromList [])))
        andalso not (Option.isSome (P.parseEarley L.defaults gNonCnf (Vector.fromList []))));
      raises ("parseCky enforces maxChartLen bomb cap", isErr E.LimitExceeded, fn () =>
        ignore (P.parseCky tinyChartLim gNonCnf sentAmbig));
      raises ("parseEarley enforces maxChartLen bomb cap", isErr E.LimitExceeded, fn () =>
        ignore (P.parseEarley tinyChartLim gNonCnf sentAmbig));
      raises ("parseCky rejects 257-token sentence under defaults", isErr E.LimitExceeded, fn () =>
        ignore (P.parseCky L.defaults gNonCnf longSent257));
      raises ("parseEarley rejects 257-token sentence under defaults", isErr E.LimitExceeded, fn () =>
        ignore (P.parseEarley L.defaults gNonCnf longSent257));
      raises ("inducePcfg rejects empty tree list", isErr E.Format, fn () =>
        ignore (P.inducePcfg []));
      raises ("pcfgFromRules rejects out-of-range prob", isErr E.Format, fn () =>
        ignore (P.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["A"], prob = 1.5}]}))
    end

  fun testDependencyParsingAllSystems () =
    let
      (* Projective UD training corpus *)
      val projTrain : NlpDoc.t list = [
        makeDoc [("The", "DET", 2, "det"), ("dog", "NOUN", 3, "nsubj"), ("chased", "VERB", 0, "root"),
                 ("a", "DET", 5, "det"), ("cat", "NOUN", 3, "obj"), (".", "PUNCT", 3, "punct")],
        makeDoc [("A", "DET", 3, "det"), ("big", "ADJ", 3, "amod"), ("bear", "NOUN", 4, "nsubj"),
                 ("saw", "VERB", 0, "root"), ("the", "DET", 6, "det"), ("fox", "NOUN", 4, "obj"), (".", "PUNCT", 4, "punct")],
        makeDoc [("The", "DET", 3, "det"), ("small", "ADJ", 3, "amod"), ("bird", "NOUN", 4, "nsubj"),
                 ("found", "VERB", 0, "root"), ("two", "NUM", 6, "nummod"), ("seeds", "NOUN", 4, "obj"), (".", "PUNCT", 4, "punct")],
        makeDoc [("Alice", "PROPN", 2, "nsubj"), ("visited", "VERB", 0, "root"), ("Paris", "PROPN", 2, "obj"),
                 ("in", "ADP", 5, "case"), ("summer", "NOUN", 2, "obl"), (".", "PUNCT", 2, "punct")],
        makeDoc [("Bob", "PROPN", 2, "nsubj"), ("met", "VERB", 0, "root"), ("Carol", "PROPN", 2, "obj"),
                 ("near", "ADP", 5, "case"), ("London", "PROPN", 2, "obl"), (".", "PUNCT", 2, "punct")],
        makeDoc [("The", "DET", 2, "det"), ("girl", "NOUN", 3, "nsubj"), ("read", "VERB", 0, "root"),
                 ("old", "ADJ", 5, "amod"), ("books", "NOUN", 3, "obj"), ("in", "ADP", 7, "case"),
                 ("Berlin", "PROPN", 3, "obl"), (".", "PUNCT", 3, "punct")],
        makeDoc [("A", "DET", 2, "det"), ("boy", "NOUN", 3, "nsubj"), ("painted", "VERB", 0, "root"),
                 ("red", "ADJ", 5, "amod"), ("houses", "NOUN", 3, "obj"), ("near", "ADP", 7, "case"),
                 ("Rome", "PROPN", 3, "obl"), (".", "PUNCT", 3, "punct")],
        makeDoc [("Mary", "PROPN", 2, "nsubj"), ("likes", "VERB", 0, "root"), ("tea", "NOUN", 2, "obj"), (".", "PUNCT", 2, "punct")],
        makeDoc [("Peter", "PROPN", 2, "nsubj"), ("drinks", "VERB", 0, "root"), ("coffee", "NOUN", 2, "obj"), (".", "PUNCT", 2, "punct")],
        makeDoc [("The", "DET", 2, "det"), ("chef", "NOUN", 3, "nsubj"), ("cooked", "VERB", 0, "root"),
                 ("fresh", "ADJ", 5, "amod"), ("pasta", "NOUN", 3, "obj"), (".", "PUNCT", 3, "punct")]
      ]
      val projEval : NlpDoc.t list = [
        makeDoc [("The", "DET", 3, "det"), ("fast", "ADJ", 3, "amod"), ("wolf", "NOUN", 4, "nsubj"),
                 ("chased", "VERB", 0, "root"), ("a", "DET", 6, "det"), ("deer", "NOUN", 4, "obj"), (".", "PUNCT", 4, "punct")],
        makeDoc [("Elena", "PROPN", 2, "nsubj"), ("visited", "VERB", 0, "root"), ("Vienna", "PROPN", 2, "obj"),
                 ("in", "ADP", 5, "case"), ("winter", "NOUN", 2, "obl"), (".", "PUNCT", 2, "punct")]
      ]

      fun checkSystem (sys : P.transition_system) : bool =
        let
          val model = P.trainDepParser {system = sys, epochs = 15, seed = 0w42} projTrain
          val trainPreds = List.map (fn d => P.parseDep model (stripHeads d)) projTrain
          val evalPreds = List.map (fn d => P.parseDep model (stripHeads d)) projEval
          val (trUas, trLas) = evalUasLas (trainPreds, projTrain)
          val (evUas, evLas) = evalUasLas (evalPreds, projEval)
          val allTreesValid =
            List.all (fn d => isValidDepTree (NlpDoc.tokens d)) (trainPreds @ evalPreds)
        in
          P.depSystem model = sys
          andalso allTreesValid
          andalso trUas >= 0.98 andalso trLas >= 0.98
          andalso evUas >= 0.85 andalso evLas >= 0.85
        end

      (* Non-projective crossing-arc corpus:
         "A man arrived yesterday who smiled ."
         tokens: 1:A(det->2), 2:man(nsubj->3), 3:arrived(root->0), 4:yesterday(advmod->3),
                 5:who(nsubj->6), 6:smiled(acl:relcl->2), 7:.(punct->3)
         Arcs (2, 6) and (3, 4) / (0, 3) cross! Specifically 3 -> 4 and 2 -> 6 wait:
         (2, 6) spans 2..6; 3 -> 4 is inside 2..6, whereas 0 -> 3 crosses 2..6!
         Even clearer crossing pair: (1, 3) and (2, 4):
         1:man(nsubj->3), 2:yesterday(advmod->4), 3:arrived(root->0), 4:from(obl->1) -> (1,4) contains 2, wait:
         1->3 and 4->2: 1:who(nsubj->3), 2:books(obj->4), 3:read(root->0), 4:many(det->2) ->
         arc (3->1) and arc (4->2) CROSS: 1 < 2 < 3 < 4! *)
      val nonProjTrain : NlpDoc.t list = [
        makeDoc [("man", "NOUN", 2, "nsubj"), ("arrived", "VERB", 0, "root"),
                 ("yesterday", "ADV", 2, "advmod"), ("who", "PRON", 5, "nsubj"),
                 ("smiled", "VERB", 1, "acl"), (".", "PUNCT", 2, "punct")],
        makeDoc [("girl", "NOUN", 2, "nsubj"), ("left", "VERB", 0, "root"),
                 ("today", "ADV", 2, "advmod"), ("who", "PRON", 5, "nsubj"),
                 ("laughed", "VERB", 1, "acl"), (".", "PUNCT", 2, "punct")],
        makeDoc [("dog", "NOUN", 2, "nsubj"), ("ran", "VERB", 0, "root"),
                 ("away", "ADV", 2, "advmod"), ("which", "PRON", 5, "nsubj"),
                 ("barked", "VERB", 1, "acl"), (".", "PUNCT", 2, "punct")],
        makeDoc [("What", "PRON", 4, "obj"), ("did", "AUX", 4, "aux"),
                 ("Mary", "PROPN", 4, "nsubj"), ("buy", "VERB", 0, "root"),
                 ("yesterday", "ADV", 4, "advmod"), ("?", "PUNCT", 4, "punct")],
        makeDoc [("Which", "DET", 4, "det"), ("did", "AUX", 3, "aux"),
                 ("saw", "VERB", 0, "root"), ("books", "NOUN", 3, "obj"), ("?", "PUNCT", 3, "punct")]
      ]
      val nonProjEval = makeDoc [
        ("Which", "DET", 4, "det"), ("will", "AUX", 3, "aux"),
        ("find", "VERB", 0, "root"), ("papers", "NOUN", 3, "obj"), ("?", "PUNCT", 3, "punct")
      ]
      val swapModel = P.trainDepParser {system = P.Swap, epochs = 20, seed = 0w99} nonProjTrain
      val swapPreds = List.map (fn d => P.parseDep swapModel (stripHeads d)) nonProjTrain
      val (npUas, npLas) = evalUasLas (swapPreds, nonProjTrain)
      val crossPred0 = NlpDoc.tokens (List.nth (swapPreds, 4))
      val swapEvalPred = P.parseDep swapModel (stripHeads nonProjEval)
      val (npEvUas, npEvLas) = evalUasLas ([swapEvalPred], [nonProjEval])
      val crossEvalToks = NlpDoc.tokens swapEvalPred

      (* Multi-sentence NlpDoc.t test *)
      val multiDoc =
        let
          val txt = "Alice visited Paris . Bob met Carol ."
          fun mkTok (id, w, upos, sb, eb) : NlpDoc.token = {
            id = id, form = w, span = NlpSpan.byteSpan (sb, eb),
            lemma = NONE, upos = SOME upos, xpos = NONE, feats = [],
            head = NONE, deprel = NONE, spaceAfter = true
          }
          val toks = Vector.fromList [
            mkTok (1, "Alice", "PROPN", 0, 5),
            mkTok (2, "visited", "VERB", 6, 13),
            mkTok (3, "Paris", "PROPN", 14, 19),
            mkTok (4, ".", "PUNCT", 20, 21),
            mkTok (1, "Bob", "PROPN", 22, 25),
            mkTok (2, "met", "VERB", 26, 29),
            mkTok (3, "Carol", "PROPN", 30, 35),
            mkTok (4, ".", "PUNCT", 36, 37)
          ]
          val sents = Vector.fromList [
            {startToken = 0, endToken = 4, span = NlpSpan.byteSpan (0, 21)},
            {startToken = 4, endToken = 8, span = NlpSpan.byteSpan (22, 37)}
          ]
        in
          NlpDoc.fromTokens {text = txt, tokens = toks, sentences = sents}
        end
      val stdModel = P.trainDepParser {system = P.ArcStandard, epochs = 15, seed = 0w42} projTrain
      val parsedMulti = P.parseDep stdModel multiDoc
      val mToks = NlpDoc.tokens parsedMulti

      val badMissingHead = stripHeads (hd projTrain)
      val badCycle = makeDoc [("a", "NOUN", 2, "dep"), ("b", "NOUN", 1, "dep")]
    in
      check ("ArcStandard trains and generalizes on projective UD corpus", checkSystem P.ArcStandard);
      check ("ArcEager (dynamic oracle) trains and generalizes on projective UD corpus", checkSystem P.ArcEager);
      check ("ArcHybrid (dynamic oracle) trains and generalizes on projective UD corpus", checkSystem P.ArcHybrid);
      check ("Swap trains and generalizes on projective UD corpus", checkSystem P.Swap);
      check ("Swap learns and recovers non-projective crossing arcs accurately",
        npUas >= 0.99 andalso npLas >= 0.99
        andalso npEvUas >= 0.99 andalso npEvLas >= 0.99
        andalso hasCrossingArcs crossPred0
        andalso hasCrossingArcs crossEvalToks
        andalso isValidDepTree crossPred0
        andalso isValidDepTree crossEvalToks);
      check ("parseDep parses multi-sentence NlpDoc.t preserving sentence boundaries",
        #head (Vector.sub (mToks, 1)) = SOME 0
        andalso #head (Vector.sub (mToks, 0)) = SOME 2
        andalso #head (Vector.sub (mToks, 5)) = SOME 0
        andalso #head (Vector.sub (mToks, 4)) = SOME 2);
      check ("parseDep handles empty NlpDoc.t cleanly",
        Vector.length (NlpDoc.tokens (P.parseDep stdModel (NlpDoc.empty ""))) = 0);
      raises ("trainDepParser rejects epochs < 1", isErr E.Format, fn () =>
        ignore (P.trainDepParser {system = P.ArcStandard, epochs = 0, seed = 0w1} projTrain));
      raises ("trainDepParser rejects empty corpus", isErr E.Format, fn () =>
        ignore (P.trainDepParser {system = P.ArcStandard, epochs = 1, seed = 0w1} []));
      raises ("trainDepParser rejects missing gold head", isErr E.Format, fn () =>
        ignore (P.trainDepParser {system = P.ArcStandard, epochs = 1, seed = 0w1} [badMissingHead]));
      raises ("trainDepParser rejects cyclic gold dependency tree", isErr E.Format, fn () =>
        ignore (P.trainDepParser {system = P.ArcStandard, epochs = 1, seed = 0w1} [badCycle]))
    end

  fun testDepJsonRoundTrip () =
    let
      val trainDocs = [
        makeDoc [("The", "DET", 2, "det"), ("dog", "NOUN", 3, "nsubj"), ("barks", "VERB", 0, "root")],
        makeDoc [("A", "DET", 2, "det"), ("cat", "NOUN", 3, "nsubj"), ("sleeps", "VERB", 0, "root")],
        makeDoc [("Which", "DET", 4, "det"), ("did", "AUX", 3, "aux"),
                 ("saw", "VERB", 0, "root"), ("books", "NOUN", 3, "obj")]
      ]
      val probe = stripHeads (hd trainDocs)
      fun roundTripOk sys =
        let
          val m = P.trainDepParser {system = sys, epochs = 8, seed = 0w11} trainDocs
          val j1 = P.saveDepModelJson m
          val m2 = P.loadDepModelJson L.defaults j1
          val j2 = P.saveDepModelJson m2
          val p1 = P.parseDep m probe
          val p2 = P.parseDep m2 probe
        in
          j1 = j2
          andalso P.depSystem m2 = sys
          andalso NlpDoc.tokens p1 = NlpDoc.tokens p2
        end

      val swapJson = P.saveDepModelJson (P.trainDepParser {system = P.Swap, epochs = 4, seed = 0w1} trainDocs)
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
      check ("ArcStandard JSON round-trip preserves predictions and exact JSON", roundTripOk P.ArcStandard);
      check ("ArcEager JSON round-trip preserves predictions and exact JSON", roundTripOk P.ArcEager);
      check ("ArcHybrid JSON round-trip preserves predictions and exact JSON", roundTripOk P.ArcHybrid);
      check ("Swap JSON round-trip preserves predictions and exact JSON", roundTripOk P.Swap);
      raises ("loadDepModelJson enforces maxInputBytes", isErr E.LimitExceeded, fn () =>
        ignore (P.loadDepModelJson tinyBytesLim swapJson));
      raises ("loadDepModelJson enforces maxVocabSize", isErr E.LimitExceeded, fn () =>
        ignore (P.loadDepModelJson tinyVocabLim swapJson));
      raises ("loadDepModelJson rejects malformed JSON", isErr E.Format, fn () =>
        ignore (P.loadDepModelJson L.defaults "{bad"));
      raises ("loadDepModelJson rejects unknown format", isErr E.Model, fn () =>
        ignore (P.loadDepModelJson L.defaults
          "{\"format\":\"bad\",\"system\":\"Swap\",\"actions\":[{\"op\":\"Shift\"}],\"features\":[]}"));
      raises ("loadDepModelJson rejects unknown system", isErr E.Model, fn () =>
        ignore (P.loadDepModelJson L.defaults
          "{\"format\":\"rune-nlp-dep-v1\",\"system\":\"Bogus\",\"actions\":[{\"op\":\"Shift\"}],\"features\":[]}"));
      raises ("loadDepModelJson rejects out-of-range action id", isErr E.Model, fn () =>
        ignore (P.loadDepModelJson L.defaults
          "{\"format\":\"rune-nlp-dep-v1\",\"system\":\"Swap\",\"actions\":[{\"op\":\"Shift\"}],\"features\":[{\"f\":\"bias\",\"w\":[[9,1.0]]}]}"))
    end

  fun testSigExamples () =
    let
      val e1 = P.treeToSexpr (P.Node ("NP", [P.Leaf ("DT", "the"), P.Leaf ("NN", "dog")])) = "(NP (DT the) (NN dog))"
      val e2 = P.treeFromSexpr L.defaults "(NN dog)" = P.Leaf ("NN", "dog")
      val e3 = P.treeYield (P.Node ("NP", [P.Leaf ("DT", "a"), P.Leaf ("NN", "cat")])) = Vector.fromList [("DT", "a"), ("NN", "cat")]
      val e4 =
        let val t = P.treeFromSexpr L.defaults "(S (NP (NN cats)) (VP (VBP sleep)))"
            val g = P.inducePcfg [t]
        in Option.isSome (P.parseCky L.defaults g (P.treeYield t)) end
      val e5 =
        let val g = P.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NP", "VP"], prob = 1.0}]}
        in P.pcfgStart g = "S" end
      val e6 = P.pcfgStart (P.pcfgFromRules {start = "ROOT", rules = [{lhs = "ROOT", rhs = ["NN"], prob = 1.0}]}) = "ROOT"
      val e7 = List.length (P.pcfgRules (P.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NN"], prob = 1.0}]})) = 1
      val e8 =
        let val t = P.treeFromSexpr L.defaults "(S (NN dogs) (VBP bark))"
            val g = P.inducePcfg [t]
        in case P.parseCky L.defaults g (P.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end
      val e9 =
        let val t = P.treeFromSexpr L.defaults "(S (VP (VB run)))"
            val g = P.inducePcfg [t]
        in case P.parseEarley L.defaults g (P.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end
      val e10 =
        let
          val tok = {id = 1, form = "run", span = {startByte = 0, endByte = 3}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false}
          val d = NlpDoc.fromTokens {text = "run", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 3}}]}
          val m = P.trainDepParser {system = P.ArcStandard, epochs = 3, seed = 0w1} [d]
        in #head (Vector.sub (NlpDoc.tokens (P.parseDep m d), 0)) = SOME 0 end
      val e11 =
        let
          val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false}
          val d = NlpDoc.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList []}
          val m = P.trainDepParser {system = P.Swap, epochs = 2, seed = 0w7} [d]
        in P.depSystem m = P.Swap end
    in
      check ("all signature Example claims hold",
        e1 andalso e2 andalso e3 andalso e4 andalso e5 andalso e6
        andalso e7 andalso e8 andalso e9 andalso e10 andalso e11)
    end

  val tests =
    Test.describe "nlp/parse"
      [Test.it "sexpr-roundtrip-and-bombs" testSexprRoundTripAndBombs,
       Test.it "pcfg-cky-vs-earley" testPcfgCkyVsEarley,
       Test.it "dependency-parsing-all-systems" testDependencyParsingAllSystems,
       Test.it "dep-json-roundtrip" testDepJsonRoundTrip,
       Test.it "signature-examples" testSigExamples]
end

structure NlpParseMain = Main (struct val name = "nlp/parse" val tests = NlpParseTests.tests end)
val () = NlpParseMain.main ()
