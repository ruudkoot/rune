(* Constituency (PCFG CKY & Earley) and transition-based dependency parsing
   (Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_TAG`, `NLP_LIMITS`, `NLP_ERROR` *)
signature NLP_PARSE =
sig
  (* Constituency parse tree with preterminal leaves `Leaf (posTag, word)` and interior nodes. *)
  datatype tree =
      Leaf of string * string   (* Preterminal leaf `(posTag, word)`. *)
    | Node of string * tree list (* Nonterminal constituent `(label, children)`. *)

  (* Probabilistic context-free grammar for constituency parsing. *)
  type pcfg

  (* Single weighted context-free production rule `lhs -> rhs` with probability `prob`. *)
  type pcfg_rule = {
    lhs : string,
    rhs : string list,
    prob : real
  }

  (* Trainable averaged-perceptron transition-based dependency parser. *)
  type dep_model

  (* Transition system family for dependency parsing. *)
  datatype transition_system =
      ArcStandard (* Bottom-up projective shift-reduce system. *)
    | ArcEager    (* Incremental projective system with eager attachment and reduce. *)
    | ArcHybrid   (* Hybrid projective system combining eager left-arc and standard right-arc. *)
    | Swap        (* Non-projective extension of `ArcStandard` supporting crossing arcs. *)

  (* `treeToSexpr tree` formats `tree` as a Penn Treebank S-expression string.

     Example: `NlpParse.treeToSexpr (NlpParse.Node ("NP", [NlpParse.Leaf ("DT", "the"), NlpParse.Leaf ("NN", "dog")])) = "(NP (DT the) (NN dog))"` *)
  val treeToSexpr : tree -> string

  (* `treeFromSexpr limits sexpr` parses a Penn Treebank S-expression into a `tree`,
     enforcing `limits` on input bytes, token count, and nesting depth.

     Raises: `NlpError.Error` with `Syntax` on malformed S-expressions and `LimitExceeded`
     when `limits` or nesting depth bounds are exceeded.

     Example: `NlpParse.treeFromSexpr NlpLimits.defaults "(NN dog)" = NlpParse.Leaf ("NN", "dog")` *)
  val treeFromSexpr : NlpLimits.t -> string -> tree

  (* `treeYield tree` extracts the left-to-right `(posTag, word)` preterminal yield of `tree`.

     Example: `NlpParse.treeYield (NlpParse.Node ("NP", [NlpParse.Leaf ("DT", "a"), NlpParse.Leaf ("NN", "cat")])) = Vector.fromList [("DT", "a"), ("NN", "cat")]` *)
  val treeYield : tree -> (string * string) vector

  (* `inducePcfg trees` induces an MLE probabilistic context-free grammar from `trees`.

     Raises: `NlpError.Error` with `Format` if `trees` is empty.

     Example: `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (NP (NN cats)) (VP (VBP sleep)))" val g = NlpParse.inducePcfg [t] in Option.isSome (NlpParse.parseCky NlpLimits.defaults g (NlpParse.treeYield t)) end` *)
  val inducePcfg : tree list -> pcfg

  (* `pcfgFromRules {start, rules}` builds a `pcfg` from explicit weighted rules and `start` symbol.

     Raises: `NlpError.Error` with `Format` if `start` is empty, `rules` is empty, or
     any rule has an empty `lhs` or probability outside `(0.0, 1.0]`.

     Example: `let val g = NlpParse.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NP", "VP"], prob = 1.0}]} in NlpParse.pcfgStart g = "S" end` *)
  val pcfgFromRules : {start : string, rules : pcfg_rule list} -> pcfg

  (* `pcfgStart g` returns the primary start nonterminal of `g`.

     Example: `NlpParse.pcfgStart (NlpParse.pcfgFromRules {start = "ROOT", rules = [{lhs = "ROOT", rhs = ["NN"], prob = 1.0}]}) = "ROOT"` *)
  val pcfgStart : pcfg -> string

  (* `pcfgRules g` returns the structural production rules of `g` in deterministic order.

     Example: `List.length (NlpParse.pcfgRules (NlpParse.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NN"], prob = 1.0}]})) = 1` *)
  val pcfgRules : pcfg -> pcfg_rule list

  (* `parseCky limits g sent` parses `(posTag, word)` tokens via CNF CKY,
     returning the highest-probability tree and its probability.

     Raises: `NlpError.Error` with `LimitExceeded` if `Vector.length sent` exceeds `#maxChartLen limits`.

     Example: `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (NN dogs) (VBP bark))" val g = NlpParse.inducePcfg [t] in case NlpParse.parseCky NlpLimits.defaults g (NlpParse.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end` *)
  val parseCky : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option

  (* `parseEarley limits g sent` parses `(posTag, word)` tokens via Viterbi Earley,
     returning the highest-probability tree and its probability.

     Raises: `NlpError.Error` with `LimitExceeded` if `Vector.length sent` exceeds `#maxChartLen limits`.

     Example: `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (VP (VB run)))" val g = NlpParse.inducePcfg [t] in case NlpParse.parseEarley NlpLimits.defaults g (NlpParse.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end` *)
  val parseEarley : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option

  (* `trainDepParser opts docs` trains a transition-based dependency parser over `docs`
     using an averaged structured perceptron.

     Raises: `NlpError.Error` with `Format` if `epochs < 1`, `docs` has no tokens,
     or any sentence lacks a valid dependency tree, and `LimitExceeded` if limits are exceeded.

     Example: `let val tok = {id = 1, form = "run", span = {startByte = 0, endByte = 3}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "run", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 3}}]} val m = NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 3, seed = 0w1} [d] in #head (Vector.sub (NlpDoc.tokens (NlpParse.parseDep m d), 0)) = SOME 0 end` *)
  val trainDepParser : {system : transition_system, epochs : int, seed : Word64.word} -> NlpDoc.t list -> dep_model

  (* `parseDep model doc` predicts dependency heads and relations for every sentence
     in `doc`, returning a new document with updated token annotations.

     Raises: `NlpError.Error` with `LimitExceeded` if `doc` token count exceeds `NlpLimits.defaults`. *)
  val parseDep : dep_model -> NlpDoc.t -> NlpDoc.t

  (* `depSystem model` returns the transition system used by `model`.

     Example: `let val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList []} val m = NlpParse.trainDepParser {system = NlpParse.Swap, epochs = 2, seed = 0w7} [d] in NlpParse.depSystem m = NlpParse.Swap end` *)
  val depSystem : dep_model -> transition_system

  (* `saveDepModelJson model` serializes `model` deterministically as JSON text. *)
  val saveDepModelJson : dep_model -> string

  (* `loadDepModelJson limits json` deserializes a `dep_model` from `json`,
     enforcing `limits` on input bytes, vocabulary, and action counts.

     Raises: `NlpError.Error` with `Format` or `Model` on malformed JSON or
     incompatible payload, and `LimitExceeded` if `limits` are exceeded. *)
  val loadDepModelJson : NlpLimits.t -> string -> dep_model
end
