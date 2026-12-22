# signature NLP_PARSE

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_PARSE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_parse\_sig.sml](../../../../lib/nlp/nlp_parse_sig.sml) |

## Synopsis

```sml
signature NLP_PARSE
structure NlpParse :> NLP_PARSE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpParse`](../str/NlpParse.md) | Constituency (PCFG CKY &amp; Earley) and transition-based dependency parsing (Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O (docs/plans/lib/nlp.md, M11). | [lib/nlp/nlp\_parse.sml](../../../../lib/nlp/nlp_parse.sml) |

Constituency (PCFG CKY &amp; Earley) and transition-based dependency parsing
(Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O.

## Interface

<pre>
signature NLP_PARSE =
sig
  datatype <a href="#type-tree">tree</a> =
      <a href="#con-leaf">Leaf</a> of string * string
    | <a href="#con-node">Node</a> of string * tree list
  type <a href="#type-pcfg">pcfg</a>
  type <a href="#type-pcfg_rule">pcfg_rule</a> = {
    <a href="#fld-pcfg_rule.lhs">lhs</a> : string,
    <a href="#fld-pcfg_rule.rhs">rhs</a> : string list,
    <a href="#fld-pcfg_rule.prob">prob</a> : real
  }
  type <a href="#type-dep_model">dep_model</a>
  datatype <a href="#type-transition_system">transition_system</a> =
      <a href="#con-arcstandard">ArcStandard</a>
    | <a href="#con-arceager">ArcEager</a>
    | <a href="#con-archybrid">ArcHybrid</a>
    | <a href="#con-swap">Swap</a>
  val <a href="#val-treetosexpr">treeToSexpr</a> : tree -&gt; string
  val <a href="#val-treefromsexpr">treeFromSexpr</a> : NlpLimits.t -&gt; string -&gt; tree
  val <a href="#val-treeyield">treeYield</a> : tree -&gt; (string * string) vector
  val <a href="#val-inducepcfg">inducePcfg</a> : tree list -&gt; pcfg
  val <a href="#val-pcfgfromrules">pcfgFromRules</a> : {<a href="#fld-pcfgfromrules.start">start</a> : string, <a href="#fld-pcfgfromrules.rules">rules</a> : pcfg_rule list} -&gt; pcfg
  val <a href="#val-pcfgstart">pcfgStart</a> : pcfg -&gt; string
  val <a href="#val-pcfgrules">pcfgRules</a> : pcfg -&gt; pcfg_rule list
  val <a href="#val-parsecky">parseCky</a> : NlpLimits.t -&gt; pcfg -&gt; (string * string) vector -&gt; (tree * real) option
  val <a href="#val-parseearley">parseEarley</a> : NlpLimits.t -&gt; pcfg -&gt; (string * string) vector -&gt; (tree * real) option
  val <a href="#val-traindepparser">trainDepParser</a> : {<a href="#fld-traindepparser.system">system</a> : transition_system, <a href="#fld-traindepparser.epochs">epochs</a> : int, <a href="#fld-traindepparser.seed">seed</a> : Word64.word} -&gt; NlpDoc.t list -&gt; dep_model
  val <a href="#val-parsedep">parseDep</a> : dep_model -&gt; NlpDoc.t -&gt; NlpDoc.t
  val <a href="#val-depsystem">depSystem</a> : dep_model -&gt; transition_system
  val <a href="#val-savedepmodeljson">saveDepModelJson</a> : dep_model -&gt; string
  val <a href="#val-loaddepmodeljson">loadDepModelJson</a> : NlpLimits.t -&gt; string -&gt; dep_model
end
</pre>

### <a name="type-tree"></a>`tree`

```sml
datatype tree =
    Leaf of string * string
  | Node of string * tree list
```

Constituency parse tree with preterminal leaves `Leaf (posTag, word)` and interior nodes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leaf"></a>`Leaf` | `string * string` | Preterminal leaf `(posTag, word)`. |
| <a name="con-node"></a>`Node` | `string * tree list` | Nonterminal constituent `(label, children)`. |

### <a name="type-pcfg"></a>`pcfg`

```sml
type pcfg
```

Probabilistic context-free grammar for constituency parsing.

### <a name="type-pcfg_rule"></a>`pcfg_rule`

```sml
type pcfg_rule = {
  lhs : string,
  rhs : string list,
  prob : real
}
```

Single weighted context-free production rule `lhs -> rhs` with probability `prob`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pcfg_rule.lhs"></a>`lhs` | `string` |  |
| <a name="fld-pcfg_rule.rhs"></a>`rhs` | `string list` |  |
| <a name="fld-pcfg_rule.prob"></a>`prob` | `real` |  |

### <a name="type-dep_model"></a>`dep_model`

```sml
type dep_model
```

Trainable averaged-perceptron transition-based dependency parser.

### <a name="type-transition_system"></a>`transition_system`

```sml
datatype transition_system =
    ArcStandard
  | ArcEager
  | ArcHybrid
  | Swap
```

Transition system family for dependency parsing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arcstandard"></a>`ArcStandard` |  | Bottom-up projective shift-reduce system. |
| <a name="con-arceager"></a>`ArcEager` |  | Incremental projective system with eager attachment and reduce. |
| <a name="con-archybrid"></a>`ArcHybrid` |  | Hybrid projective system combining eager left-arc and standard right-arc. |
| <a name="con-swap"></a>`Swap` |  | Non-projective extension of [`ArcStandard`](#con-arcstandard) supporting crossing arcs. |

### <a name="val-treetosexpr"></a>`treeToSexpr`

```sml
val treeToSexpr : tree -> string
```

`treeToSexpr tree` formats `tree` as a Penn Treebank S-expression string.

**Example** `NlpParse.treeToSexpr (NlpParse.Node ("NP", [NlpParse.Leaf ("DT", "the"), NlpParse.Leaf ("NN", "dog")])) = "(NP (DT the) (NN dog))"`

### <a name="val-treefromsexpr"></a>`treeFromSexpr`

```sml
val treeFromSexpr : NlpLimits.t -> string -> tree
```

`treeFromSexpr limits sexpr` parses a Penn Treebank S-expression into a [`tree`](#type-tree),
enforcing `limits` on input bytes, token count, and nesting depth.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Syntax` on malformed S-expressions and `LimitExceeded`
when `limits` or nesting depth bounds are exceeded.

**Example** `NlpParse.treeFromSexpr NlpLimits.defaults "(NN dog)" = NlpParse.Leaf ("NN", "dog")`

### <a name="val-treeyield"></a>`treeYield`

```sml
val treeYield : tree -> (string * string) vector
```

`treeYield tree` extracts the left-to-right `(posTag, word)` preterminal yield of `tree`.

**Example** `NlpParse.treeYield (NlpParse.Node ("NP", [NlpParse.Leaf ("DT", "a"), NlpParse.Leaf ("NN", "cat")])) = Vector.fromList [("DT", "a"), ("NN", "cat")]`

### <a name="val-inducepcfg"></a>`inducePcfg`

```sml
val inducePcfg : tree list -> pcfg
```

`inducePcfg trees` induces an MLE probabilistic context-free grammar from `trees`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `trees` is empty.

**Example** `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (NP (NN cats)) (VP (VBP sleep)))" val g = NlpParse.inducePcfg [t] in Option.isSome (NlpParse.parseCky NlpLimits.defaults g (NlpParse.treeYield t)) end`

### <a name="val-pcfgfromrules"></a>`pcfgFromRules`

```sml
val pcfgFromRules : {start : string, rules : pcfg_rule list} -> pcfg
```

`pcfgFromRules {start, rules}` builds a [`pcfg`](#type-pcfg) from explicit weighted rules and `start` symbol.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `start` is empty, `rules` is empty, or
any rule has an empty `lhs` or probability outside `(0.0, 1.0]`.

**Example** `let val g = NlpParse.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NP", "VP"], prob = 1.0}]} in NlpParse.pcfgStart g = "S" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pcfgfromrules.start"></a>`start` | `string` |  |
| <a name="fld-pcfgfromrules.rules"></a>`rules` | `pcfg_rule list` |  |

### <a name="val-pcfgstart"></a>`pcfgStart`

```sml
val pcfgStart : pcfg -> string
```

`pcfgStart g` returns the primary start nonterminal of `g`.

**Example** `NlpParse.pcfgStart (NlpParse.pcfgFromRules {start = "ROOT", rules = [{lhs = "ROOT", rhs = ["NN"], prob = 1.0}]}) = "ROOT"`

### <a name="val-pcfgrules"></a>`pcfgRules`

```sml
val pcfgRules : pcfg -> pcfg_rule list
```

`pcfgRules g` returns the structural production rules of `g` in deterministic order.

**Example** `List.length (NlpParse.pcfgRules (NlpParse.pcfgFromRules {start = "S", rules = [{lhs = "S", rhs = ["NN"], prob = 1.0}]})) = 1`

### <a name="val-parsecky"></a>`parseCky`

```sml
val parseCky : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option
```

`parseCky limits g sent` parses `(posTag, word)` tokens via CNF CKY,
returning the highest-probability tree and its probability.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `Vector.length sent` exceeds `#maxChartLen limits`.

**Example** `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (NN dogs) (VBP bark))" val g = NlpParse.inducePcfg [t] in case NlpParse.parseCky NlpLimits.defaults g (NlpParse.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end`

### <a name="val-parseearley"></a>`parseEarley`

```sml
val parseEarley : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option
```

`parseEarley limits g sent` parses `(posTag, word)` tokens via Viterbi Earley,
returning the highest-probability tree and its probability.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `Vector.length sent` exceeds `#maxChartLen limits`.

**Example** `let val t = NlpParse.treeFromSexpr NlpLimits.defaults "(S (VP (VB run)))" val g = NlpParse.inducePcfg [t] in case NlpParse.parseEarley NlpLimits.defaults g (NlpParse.treeYield t) of SOME (p, prob) => p = t andalso prob > 0.99 | NONE => false end`

### <a name="val-traindepparser"></a>`trainDepParser`

```sml
val trainDepParser : {system : transition_system, epochs : int, seed : Word64.word} -> NlpDoc.t list -> dep_model
```

`trainDepParser opts docs` trains a transition-based dependency parser over `docs`
using an averaged structured perceptron.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `epochs < 1`, `docs` has no tokens,
or any sentence lacks a valid dependency tree, and `LimitExceeded` if limits are exceeded.

**Example** `let val tok = {id = 1, form = "run", span = {startByte = 0, endByte = 3}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "run", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 3}}]} val m = NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 3, seed = 0w1} [d] in #head (Vector.sub (NlpDoc.tokens (NlpParse.parseDep m d), 0)) = SOME 0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traindepparser.system"></a>`system` | `transition_system` |  |
| <a name="fld-traindepparser.epochs"></a>`epochs` | `int` |  |
| <a name="fld-traindepparser.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-parsedep"></a>`parseDep`

```sml
val parseDep : dep_model -> NlpDoc.t -> NlpDoc.t
```

`parseDep model doc` predicts dependency heads and relations for every sentence
in `doc`, returning a new document with updated token annotations.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `doc` token count exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-depsystem"></a>`depSystem`

```sml
val depSystem : dep_model -> transition_system
```

`depSystem model` returns the transition system used by `model`.

**Example** `let val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList []} val m = NlpParse.trainDepParser {system = NlpParse.Swap, epochs = 2, seed = 0w7} [d] in NlpParse.depSystem m = NlpParse.Swap end`

### <a name="val-savedepmodeljson"></a>`saveDepModelJson`

```sml
val saveDepModelJson : dep_model -> string
```

`saveDepModelJson model` serializes `model` deterministically as JSON text.

### <a name="val-loaddepmodeljson"></a>`loadDepModelJson`

```sml
val loadDepModelJson : NlpLimits.t -> string -> dep_model
```

`loadDepModelJson limits json` deserializes a [`dep_model`](#type-dep_model) from `json`,
enforcing `limits` on input bytes, vocabulary, and action counts.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `Model` on malformed JSON or
incompatible payload, and `LimitExceeded` if `limits` are exceeded.

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_TAG`](../sig/NLP_TAG.md), [`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_parse\_sig.sml; do not edit.</sub>
