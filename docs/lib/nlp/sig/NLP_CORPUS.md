# signature NLP_CORPUS

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_CORPUS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_corpus\_sig.sml](../../../../lib/nlp/nlp_corpus_sig.sml) |

## Synopsis

```sml
signature NLP_CORPUS
structure NlpCorpus :> NLP_CORPUS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpCorpus`](../str/NlpCorpus.md) | Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO, Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases (docs/plans/lib/nlp.md, M12). | [lib/nlp/nlp\_corpus.sml](../../../../lib/nlp/nlp_corpus.sml) |

Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO,
Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases.

## Interface

<pre>
signature NLP_CORPUS =
sig
  datatype <a href="#type-conllu_id">conllu_id</a> =
      <a href="#con-wordid">WordId</a> of int
    | <a href="#con-multiwordid">MultiwordId</a> of int * int
    | <a href="#con-emptyid">EmptyId</a> of int * int
  type <a href="#type-conllu_token">conllu_token</a> = {
    <a href="#fld-conllu_token.id">id</a> : conllu_id,
    <a href="#fld-conllu_token.form">form</a> : string,
    <a href="#fld-conllu_token.lemma">lemma</a> : string option,
    <a href="#fld-conllu_token.upos">upos</a> : string option,
    <a href="#fld-conllu_token.xpos">xpos</a> : string option,
    <a href="#fld-conllu_token.feats">feats</a> : (string * string) list,
    <a href="#fld-conllu_token.head">head</a> : int option,
    <a href="#fld-conllu_token.deprel">deprel</a> : string option,
    <a href="#fld-conllu_token.deps">deps</a> : (string * string) list,
    <a href="#fld-conllu_token.misc">misc</a> : (string * string) list
  }
  type <a href="#type-conllu_sentence">conllu_sentence</a> = {
    <a href="#fld-conllu_sentence.comments">comments</a> : string list,
    <a href="#fld-conllu_sentence.sentid">sentId</a> : string option,
    <a href="#fld-conllu_sentence.text">text</a> : string option,
    <a href="#fld-conllu_sentence.tokens">tokens</a> : conllu_token vector
  }
  type <a href="#type-conll2003_token">conll2003_token</a> = {
    <a href="#fld-conll2003_token.form">form</a> : string,
    <a href="#fld-conll2003_token.pos">pos</a> : string,
    <a href="#fld-conll2003_token.chunk">chunk</a> : string,
    <a href="#fld-conll2003_token.ner">ner</a> : string
  }
  datatype <a href="#type-wn_pos">wn_pos</a> =
      <a href="#con-wnnoun">WnNoun</a>
    | <a href="#con-wnverb">WnVerb</a>
    | <a href="#con-wnadj">WnAdj</a>
    | <a href="#con-wnadv">WnAdv</a>
  type <a href="#type-wn_pointer">wn_pointer</a> = {
    <a href="#fld-wn_pointer.symbol">symbol</a> : string,
    <a href="#fld-wn_pointer.targetoffset">targetOffset</a> : int,
    <a href="#fld-wn_pointer.targetpos">targetPos</a> : wn_pos
  }
  type <a href="#type-wn_synset">wn_synset</a> = {
    <a href="#fld-wn_synset.offset">offset</a> : int,
    <a href="#fld-wn_synset.pos">pos</a> : wn_pos,
    <a href="#fld-wn_synset.words">words</a> : string list,
    <a href="#fld-wn_synset.pointers">pointers</a> : wn_pointer list,
    <a href="#fld-wn_synset.gloss">gloss</a> : string
  }
  type <a href="#type-wordnet">wordnet</a>
  val <a href="#val-conlluidtostring">conlluIdToString</a> : conllu_id -&gt; string
  val <a href="#val-streamconllulines">streamConlluLines</a> :
    NlpLimits.t -&gt; (unit -&gt; string option) -&gt; (conllu_sentence -&gt; unit) -&gt; unit
  val <a href="#val-streamconllufile">streamConlluFile</a> :
    NlpLimits.t -&gt; string -&gt; (conllu_sentence -&gt; unit) -&gt; unit
  val <a href="#val-parseconllustring">parseConlluString</a> : NlpLimits.t -&gt; string -&gt; conllu_sentence list
  val <a href="#val-toconllustring">toConlluString</a> : conllu_sentence list -&gt; string
  val <a href="#val-conllutodoc">conlluToDoc</a> : conllu_sentence -&gt; NlpDoc.t
  val <a href="#val-doctoconllu">docToConllu</a> : NlpDoc.t -&gt; conllu_sentence list
  val <a href="#val-streamconll2003lines">streamConll2003Lines</a> :
    NlpLimits.t -&gt; (unit -&gt; string option) -&gt; (conll2003_token vector -&gt; unit) -&gt; unit
  val <a href="#val-streamconll2003file">streamConll2003File</a> :
    NlpLimits.t -&gt; string -&gt; (conll2003_token vector -&gt; unit) -&gt; unit
  val <a href="#val-parseconll2003string">parseConll2003String</a> : NlpLimits.t -&gt; string -&gt; conll2003_token vector list
  val <a href="#val-toconll2003string">toConll2003String</a> : conll2003_token vector list -&gt; string
  val <a href="#val-conll2003todoc">conll2003ToDoc</a> : conll2003_token vector -&gt; NlpDoc.t
  val <a href="#val-parseptbcorpus">parsePtbCorpus</a> : NlpLimits.t -&gt; string -&gt; NlpParse.tree list
  val <a href="#val-streamptbfile">streamPtbFile</a> : NlpLimits.t -&gt; string -&gt; (NlpParse.tree -&gt; unit) -&gt; unit
  val <a href="#val-streamjsonllines">streamJsonlLines</a> :
    NlpLimits.t -&gt; (unit -&gt; string option) -&gt; (Json.value -&gt; unit) -&gt; unit
  val <a href="#val-streamjsonlfile">streamJsonlFile</a> : NlpLimits.t -&gt; string -&gt; (Json.value -&gt; unit) -&gt; unit
  val <a href="#val-streamtsvlines">streamTsvLines</a> :
    NlpLimits.t -&gt; {<a href="#fld-streamtsvlines.hasheader">hasHeader</a> : bool} -&gt; (unit -&gt; string option) -&gt; (string list -&gt; unit) -&gt; unit
  val <a href="#val-streamtsvfile">streamTsvFile</a> :
    NlpLimits.t -&gt; {<a href="#fld-streamtsvfile.hasheader">hasHeader</a> : bool} -&gt; string -&gt; (string list -&gt; unit) -&gt; unit
  val <a href="#val-loadwordnetdir">loadWordNetDir</a> : NlpLimits.t -&gt; string -&gt; wordnet
  val <a href="#val-loadwordnetstrings">loadWordNetStrings</a> :
    NlpLimits.t -&gt; {
      <a href="#fld-loadwordnetstrings.nounindex">nounIndex</a> : string, <a href="#fld-loadwordnetstrings.noundata">nounData</a> : string, <a href="#fld-loadwordnetstrings.nounexc">nounExc</a> : string,
      <a href="#fld-loadwordnetstrings.verbindex">verbIndex</a> : string, <a href="#fld-loadwordnetstrings.verbdata">verbData</a> : string, <a href="#fld-loadwordnetstrings.verbexc">verbExc</a> : string,
      <a href="#fld-loadwordnetstrings.adjindex">adjIndex</a> : string, <a href="#fld-loadwordnetstrings.adjdata">adjData</a> : string, <a href="#fld-loadwordnetstrings.adjexc">adjExc</a> : string,
      <a href="#fld-loadwordnetstrings.advindex">advIndex</a> : string, <a href="#fld-loadwordnetstrings.advdata">advData</a> : string, <a href="#fld-loadwordnetstrings.advexc">advExc</a> : string
    } -&gt; wordnet
  val <a href="#val-wordnetlookup">wordnetLookup</a> : wordnet -&gt; wn_pos * string -&gt; wn_synset list
  val <a href="#val-wordnetexceptions">wordnetExceptions</a> : wordnet -&gt; wn_pos * string -&gt; string list
  val <a href="#val-hypernyms">hypernyms</a> : wordnet -&gt; wn_synset -&gt; wn_synset list
  val <a href="#val-hyponyms">hyponyms</a> : wordnet -&gt; wn_synset -&gt; wn_synset list
  val <a href="#val-tomorphylookup">toMorphyLookup</a> : wordnet -&gt; {<a href="#fld-tomorphylookup.lookup">lookup</a> : string * string -&gt; bool}
end
</pre>

### <a name="type-conllu_id"></a>`conllu_id`

```sml
datatype conllu_id =
    WordId of int
  | MultiwordId of int * int
  | EmptyId of int * int
```

Universal Dependencies CoNLL-U v2 token identifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wordid"></a>`WordId` | `int` | Regular 1-based word index (`1`, `2`, ...). |
| <a name="con-multiwordid"></a>`MultiwordId` | `int * int` | Multiword surface span (`lo-hi`, e.g. `1-2`). |
| <a name="con-emptyid"></a>`EmptyId` | `int * int` | Enhanced empty node index (`major.minor`, e.g. `1.1`). |

### <a name="type-conllu_token"></a>`conllu_token`

```sml
type conllu_token = {
  id : conllu_id,
  form : string,
  lemma : string option,
  upos : string option,
  xpos : string option,
  feats : (string * string) list,
  head : int option,
  deprel : string option,
  deps : (string * string) list,
  misc : (string * string) list
}
```

Single 10-column CoNLL-U v2 line record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conllu_token.id"></a>`id` | `conllu_id` |  |
| <a name="fld-conllu_token.form"></a>`form` | `string` |  |
| <a name="fld-conllu_token.lemma"></a>`lemma` | `string option` |  |
| <a name="fld-conllu_token.upos"></a>`upos` | `string option` |  |
| <a name="fld-conllu_token.xpos"></a>`xpos` | `string option` |  |
| <a name="fld-conllu_token.feats"></a>`feats` | `(string * string) list` |  |
| <a name="fld-conllu_token.head"></a>`head` | `int option` |  |
| <a name="fld-conllu_token.deprel"></a>`deprel` | `string option` |  |
| <a name="fld-conllu_token.deps"></a>`deps` | `(string * string) list` |  |
| <a name="fld-conllu_token.misc"></a>`misc` | `(string * string) list` |  |

### <a name="type-conllu_sentence"></a>`conllu_sentence`

```sml
type conllu_sentence = {
  comments : string list,
  sentId : string option,
  text : string option,
  tokens : conllu_token vector
}
```

Single CoNLL-U v2 sentence block with comments and ordered token records.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conllu_sentence.comments"></a>`comments` | `string list` |  |
| <a name="fld-conllu_sentence.sentid"></a>`sentId` | `string option` |  |
| <a name="fld-conllu_sentence.text"></a>`text` | `string option` |  |
| <a name="fld-conllu_sentence.tokens"></a>`tokens` | `conllu_token vector` |  |

### <a name="type-conll2003_token"></a>`conll2003_token`

```sml
type conll2003_token = {
  form : string,
  pos : string,
  chunk : string,
  ner : string
}
```

Single 4-column CoNLL-2003 BIO token record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conll2003_token.form"></a>`form` | `string` |  |
| <a name="fld-conll2003_token.pos"></a>`pos` | `string` |  |
| <a name="fld-conll2003_token.chunk"></a>`chunk` | `string` |  |
| <a name="fld-conll2003_token.ner"></a>`ner` | `string` |  |

### <a name="type-wn_pos"></a>`wn_pos`

```sml
datatype wn_pos =
    WnNoun
  | WnVerb
  | WnAdj
  | WnAdv
```

Princeton WordNet part-of-speech category.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wnnoun"></a>`WnNoun` |  | Noun (`n`). |
| <a name="con-wnverb"></a>`WnVerb` |  | Verb (`v`). |
| <a name="con-wnadj"></a>`WnAdj` |  | Adjective or satellite adjective (`a` / `s`). |
| <a name="con-wnadv"></a>`WnAdv` |  | Adverb (`r`). |

### <a name="type-wn_pointer"></a>`wn_pointer`

```sml
type wn_pointer = {
  symbol : string,
  targetOffset : int,
  targetPos : wn_pos
}
```

Directed semantic pointer inside a WordNet synset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wn_pointer.symbol"></a>`symbol` | `string` |  |
| <a name="fld-wn_pointer.targetoffset"></a>`targetOffset` | `int` |  |
| <a name="fld-wn_pointer.targetpos"></a>`targetPos` | `wn_pos` |  |

### <a name="type-wn_synset"></a>`wn_synset`

```sml
type wn_synset = {
  offset : int,
  pos : wn_pos,
  words : string list,
  pointers : wn_pointer list,
  gloss : string
}
```

WordNet synset entry loaded from `data.{noun,verb,adj,adv}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wn_synset.offset"></a>`offset` | `int` |  |
| <a name="fld-wn_synset.pos"></a>`pos` | `wn_pos` |  |
| <a name="fld-wn_synset.words"></a>`words` | `string list` |  |
| <a name="fld-wn_synset.pointers"></a>`pointers` | `wn_pointer list` |  |
| <a name="fld-wn_synset.gloss"></a>`gloss` | `string` |  |

### <a name="type-wordnet"></a>`wordnet`

```sml
type wordnet
```

Loaded WordNet lexical database.

### <a name="val-conlluidtostring"></a>`conlluIdToString`

```sml
val conlluIdToString : conllu_id -> string
```

`conlluIdToString id` formats a CoNLL-U v2 identifier (`1`, `1-2`, or `1.1`).

**Example** `NlpCorpus.conlluIdToString (NlpCorpus.MultiwordId (1, 2)) = "1-2"`

### <a name="val-streamconllulines"></a>`streamConlluLines`

```sml
val streamConlluLines :
  NlpLimits.t -> (unit -> string option) -> (conllu_sentence -> unit) -> unit
```

`streamConlluLines limits nextLine onSentence` streams CoNLL-U v2 sentences
in O(1) memory from pull source `nextLine`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` on invalid CoNLL-U lines and
`LimitExceeded` when per-line or per-sentence `limits` are exceeded.

### <a name="val-streamconllufile"></a>`streamConlluFile`

```sml
val streamConlluFile :
  NlpLimits.t -> string -> (conllu_sentence -> unit) -> unit
```

`streamConlluFile limits path onSentence` streams CoNLL-U v2 sentences from
`path` in O(1) heap using bounded line reads.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O, format, or resource-limit violations.

### <a name="val-parseconllustring"></a>`parseConlluString`

```sml
val parseConlluString : NlpLimits.t -> string -> conllu_sentence list
```

`parseConlluString limits text` parses all CoNLL-U v2 sentences from `text`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` on malformed lines or `LimitExceeded`
when `limits` are exceeded.

**Example** `length (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n\n") = 1`

### <a name="val-toconllustring"></a>`toConlluString`

```sml
val toConlluString : conllu_sentence list -> string
```

`toConlluString sentences` formats `sentences` in canonical CoNLL-U v2 format.

**Example** `String.isSubstring "1\tdog" (NlpCorpus.toConlluString (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n"))`

### <a name="val-conllutodoc"></a>`conlluToDoc`

```sml
val conlluToDoc : conllu_sentence -> NlpDoc.t
```

`conlluToDoc sent` converts a CoNLL-U v2 sentence into an annotated [`NlpDoc.t`](../sig/NLP_DOC.md#type-t).

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` if spans or limits fail.

**Example** `Vector.length (NlpDoc.tokens (NlpCorpus.conlluToDoc (hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n")))) = 1`

### <a name="val-doctoconllu"></a>`docToConllu`

```sml
val docToConllu : NlpDoc.t -> conllu_sentence list
```

`docToConllu doc` converts each sentence in `doc` into a [`conllu_sentence`](#type-conllu_sentence).

**Example** `length (NlpCorpus.docToConllu (NlpCorpus.conlluToDoc (hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n")))) = 1`

### <a name="val-streamconll2003lines"></a>`streamConll2003Lines`

```sml
val streamConll2003Lines :
  NlpLimits.t -> (unit -> string option) -> (conll2003_token vector -> unit) -> unit
```

`streamConll2003Lines limits nextLine onSentence` streams CoNLL-2003 BIO
sentences in O(1) memory from pull source `nextLine`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` on invalid input.

### <a name="val-streamconll2003file"></a>`streamConll2003File`

```sml
val streamConll2003File :
  NlpLimits.t -> string -> (conll2003_token vector -> unit) -> unit
```

`streamConll2003File limits path onSentence` streams CoNLL-2003 BIO sentences
from `path` in O(1) heap.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O, format, or resource-limit violations.

### <a name="val-parseconll2003string"></a>`parseConll2003String`

```sml
val parseConll2003String : NlpLimits.t -> string -> conll2003_token vector list
```

`parseConll2003String limits text` parses all CoNLL-2003 BIO sentences in `text`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` on invalid input.

**Example** `length (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n\n") = 1`

### <a name="val-toconll2003string"></a>`toConll2003String`

```sml
val toConll2003String : conll2003_token vector list -> string
```

`toConll2003String sentences` formats CoNLL-2003 BIO sentences as text.

**Example** `NlpCorpus.toConll2003String (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n") = "EU NNP B-NP B-ORG\n\n"`

### <a name="val-conll2003todoc"></a>`conll2003ToDoc`

```sml
val conll2003ToDoc : conll2003_token vector -> NlpDoc.t
```

`conll2003ToDoc sent` converts a CoNLL-2003 token vector into an [`NlpDoc.t`](../sig/NLP_DOC.md#type-t)
with decoded named entities.

**Example** `Vector.length (NlpDoc.entities (NlpCorpus.conll2003ToDoc (hd (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n")))) = 1`

### <a name="val-parseptbcorpus"></a>`parsePtbCorpus`

```sml
val parsePtbCorpus : NlpLimits.t -> string -> NlpParse.tree list
```

`parsePtbCorpus limits text` parses all Penn Treebank S-expressions in `text`
using [`NlpParse.treeFromSexpr`](../sig/NLP_PARSE.md#val-treefromsexpr).

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Syntax` or `LimitExceeded` on invalid or
excessively nested trees.

**Example** `length (NlpCorpus.parsePtbCorpus NlpLimits.defaults "(S (NN dogs)) (S (NN cats))") = 2`

### <a name="val-streamptbfile"></a>`streamPtbFile`

```sml
val streamPtbFile : NlpLimits.t -> string -> (NlpParse.tree -> unit) -> unit
```

`streamPtbFile limits path onTree` streams Penn Treebank S-expressions from
`path` in O(1) memory, invoking `onTree` for each complete tree.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O, syntax, or resource-limit violations.

### <a name="val-streamjsonllines"></a>`streamJsonlLines`

```sml
val streamJsonlLines :
  NlpLimits.t -> (unit -> string option) -> (Json.value -> unit) -> unit
```

`streamJsonlLines limits nextLine onValue` streams newline-delimited JSON
values from `nextLine` in O(1) memory.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` on invalid lines.

### <a name="val-streamjsonlfile"></a>`streamJsonlFile`

```sml
val streamJsonlFile : NlpLimits.t -> string -> (Json.value -> unit) -> unit
```

`streamJsonlFile limits path onValue` streams newline-delimited JSON values
from `path` in O(1) memory.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O, format, or resource-limit violations.

### <a name="val-streamtsvlines"></a>`streamTsvLines`

```sml
val streamTsvLines :
  NlpLimits.t -> {hasHeader : bool} -> (unit -> string option) -> (string list -> unit) -> unit
```

`streamTsvLines limits {hasHeader} nextLine onRow` streams tab-separated
rows from `nextLine` in O(1) memory, skipping the first row when `hasHeader` is `true`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if a line exceeds `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamtsvlines.hasheader"></a>`hasHeader` | `bool` |  |

### <a name="val-streamtsvfile"></a>`streamTsvFile`

```sml
val streamTsvFile :
  NlpLimits.t -> {hasHeader : bool} -> string -> (string list -> unit) -> unit
```

`streamTsvFile limits {hasHeader} path onRow` streams tab-separated rows
from `path` in O(1) memory, skipping the header line when `hasHeader` is `true`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) on I/O or resource-limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamtsvfile.hasheader"></a>`hasHeader` | `bool` |  |

### <a name="val-loadwordnetdir"></a>`loadWordNetDir`

```sml
val loadWordNetDir : NlpLimits.t -> string -> wordnet
```

`loadWordNetDir limits dir` loads Princeton WordNet data.\*, index.\*,
and \*.exc files from directory `dir` under `limits`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` if `dir` lacks
WordNet files or exceeds `limits`.

### <a name="val-loadwordnetstrings"></a>`loadWordNetStrings`

```sml
val loadWordNetStrings :
  NlpLimits.t -> {
    nounIndex : string, nounData : string, nounExc : string,
    verbIndex : string, verbData : string, verbExc : string,
    adjIndex : string, adjData : string, adjExc : string,
    advIndex : string, advData : string, advExc : string
  } -> wordnet
```

`loadWordNetStrings limits files` loads a WordNet database from in-memory
index.\*, data.\*, and \*.exc strings under `limits`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `LimitExceeded` on malformed input.

**Example** `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in length (NlpCorpus.wordnetLookup wn (NlpCorpus.WnNoun, "dog")) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadwordnetstrings.nounindex"></a>`nounIndex` | `string` |  |
| <a name="fld-loadwordnetstrings.noundata"></a>`nounData` | `string` |  |
| <a name="fld-loadwordnetstrings.nounexc"></a>`nounExc` | `string` |  |
| <a name="fld-loadwordnetstrings.verbindex"></a>`verbIndex` | `string` |  |
| <a name="fld-loadwordnetstrings.verbdata"></a>`verbData` | `string` |  |
| <a name="fld-loadwordnetstrings.verbexc"></a>`verbExc` | `string` |  |
| <a name="fld-loadwordnetstrings.adjindex"></a>`adjIndex` | `string` |  |
| <a name="fld-loadwordnetstrings.adjdata"></a>`adjData` | `string` |  |
| <a name="fld-loadwordnetstrings.adjexc"></a>`adjExc` | `string` |  |
| <a name="fld-loadwordnetstrings.advindex"></a>`advIndex` | `string` |  |
| <a name="fld-loadwordnetstrings.advdata"></a>`advData` | `string` |  |
| <a name="fld-loadwordnetstrings.advexc"></a>`advExc` | `string` |  |

### <a name="val-wordnetlookup"></a>`wordnetLookup`

```sml
val wordnetLookup : wordnet -> wn_pos * string -> wn_synset list
```

`wordnetLookup wn (pos, word)` returns the synsets matching `(pos, word)` in `wn`.

**Example** `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in #offset (hd (NlpCorpus.wordnetLookup wn (NlpCorpus.WnNoun, "dog"))) = 1 end`

### <a name="val-wordnetexceptions"></a>`wordnetExceptions`

```sml
val wordnetExceptions : wordnet -> wn_pos * string -> string list
```

`wordnetExceptions wn (pos, form)` returns irregular base lemmas for `form`
from `*.exc` under `pos`.

### <a name="val-hypernyms"></a>`hypernyms`

```sml
val hypernyms : wordnet -> wn_synset -> wn_synset list
```

`hypernyms wn synset` returns all direct hypernym and instance-hypernym
synsets of `synset` in `wn`.

### <a name="val-hyponyms"></a>`hyponyms`

```sml
val hyponyms : wordnet -> wn_synset -> wn_synset list
```

`hyponyms wn synset` returns all direct hyponym and instance-hyponym
synsets of `synset` in `wn`.

### <a name="val-tomorphylookup"></a>`toMorphyLookup`

```sml
val toMorphyLookup : wordnet -> {lookup : string * string -> bool}
```

`toMorphyLookup wn` adapts `wn` into a `{lookup : string * string -> bool}`
dictionary predicate compatible with [`Lemmatizer`](../str/Lemmatizer.md) wrappers.

**Example** `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in #lookup (NlpCorpus.toMorphyLookup wn) ("n", "dog") end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tomorphylookup.lookup"></a>`lookup` | `string * string -> bool` |  |

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_PARSE`](../sig/NLP_PARSE.md), [`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_corpus\_sig.sml; do not edit.</sub>
