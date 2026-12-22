(* Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO,
   Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_PARSE`, `NLP_LIMITS`, `NLP_ERROR` *)
signature NLP_CORPUS =
sig
  (* Universal Dependencies CoNLL-U v2 token identifier. *)
  datatype conllu_id =
      WordId of int             (* Regular 1-based word index (`1`, `2`, ...). *)
    | MultiwordId of int * int  (* Multiword surface span (`lo-hi`, e.g. `1-2`). *)
    | EmptyId of int * int      (* Enhanced empty node index (`major.minor`, e.g. `1.1`). *)

  (* Single 10-column CoNLL-U v2 line record. *)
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

  (* Single CoNLL-U v2 sentence block with comments and ordered token records. *)
  type conllu_sentence = {
    comments : string list,
    sentId : string option,
    text : string option,
    tokens : conllu_token vector
  }

  (* Single 4-column CoNLL-2003 BIO token record. *)
  type conll2003_token = {
    form : string,
    pos : string,
    chunk : string,
    ner : string
  }

  (* Princeton WordNet part-of-speech category. *)
  datatype wn_pos =
      WnNoun (* Noun (`n`). *)
    | WnVerb (* Verb (`v`). *)
    | WnAdj  (* Adjective or satellite adjective (`a` / `s`). *)
    | WnAdv  (* Adverb (`r`). *)

  (* Directed semantic pointer inside a WordNet synset. *)
  type wn_pointer = {
    symbol : string,
    targetOffset : int,
    targetPos : wn_pos
  }

  (* WordNet synset entry loaded from `data.{noun,verb,adj,adv}`. *)
  type wn_synset = {
    offset : int,
    pos : wn_pos,
    words : string list,
    pointers : wn_pointer list,
    gloss : string
  }

  (* Loaded WordNet lexical database. *)
  type wordnet

  (* `conlluIdToString id` formats a CoNLL-U v2 identifier (`1`, `1-2`, or `1.1`).

     Example: `NlpCorpus.conlluIdToString (NlpCorpus.MultiwordId (1, 2)) = "1-2"` *)
  val conlluIdToString : conllu_id -> string

  (* `streamConlluLines limits nextLine onSentence` streams CoNLL-U v2 sentences
     in O(1) memory from pull source `nextLine`.

     Raises: `NlpError.Error` with `Format` on invalid CoNLL-U lines and
     `LimitExceeded` when per-line or per-sentence `limits` are exceeded. *)
  val streamConlluLines :
    NlpLimits.t -> (unit -> string option) -> (conllu_sentence -> unit) -> unit

  (* `streamConlluFile limits path onSentence` streams CoNLL-U v2 sentences from
     `path` in O(1) heap using bounded line reads.

     Raises: `NlpError.Error` on I/O, format, or resource-limit violations. *)
  val streamConlluFile :
    NlpLimits.t -> string -> (conllu_sentence -> unit) -> unit

  (* `parseConlluString limits text` parses all CoNLL-U v2 sentences from `text`.

     Raises: `NlpError.Error` with `Format` on malformed lines or `LimitExceeded`
     when `limits` are exceeded.

     Example: `length (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n\n") = 1` *)
  val parseConlluString : NlpLimits.t -> string -> conllu_sentence list

  (* `toConlluString sentences` formats `sentences` in canonical CoNLL-U v2 format.

     Example: `String.isSubstring "1\tdog" (NlpCorpus.toConlluString (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n"))` *)
  val toConlluString : conllu_sentence list -> string

  (* `conlluToDoc sent` converts a CoNLL-U v2 sentence into an annotated `NlpDoc.t`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` if spans or limits fail.

     Example: `Vector.length (NlpDoc.tokens (NlpCorpus.conlluToDoc (hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n")))) = 1` *)
  val conlluToDoc : conllu_sentence -> NlpDoc.t

  (* `docToConllu doc` converts each sentence in `doc` into a `conllu_sentence`.

     Example: `length (NlpCorpus.docToConllu (NlpCorpus.conlluToDoc (hd (NlpCorpus.parseConlluString NlpLimits.defaults "1\thi\thi\tINTJ\t_\t_\t0\troot\t_\t_\n")))) = 1` *)
  val docToConllu : NlpDoc.t -> conllu_sentence list

  (* `streamConll2003Lines limits nextLine onSentence` streams CoNLL-2003 BIO
     sentences in O(1) memory from pull source `nextLine`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` on invalid input. *)
  val streamConll2003Lines :
    NlpLimits.t -> (unit -> string option) -> (conll2003_token vector -> unit) -> unit

  (* `streamConll2003File limits path onSentence` streams CoNLL-2003 BIO sentences
     from `path` in O(1) heap.

     Raises: `NlpError.Error` on I/O, format, or resource-limit violations. *)
  val streamConll2003File :
    NlpLimits.t -> string -> (conll2003_token vector -> unit) -> unit

  (* `parseConll2003String limits text` parses all CoNLL-2003 BIO sentences in `text`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` on invalid input.

     Example: `length (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n\n") = 1` *)
  val parseConll2003String : NlpLimits.t -> string -> conll2003_token vector list

  (* `toConll2003String sentences` formats CoNLL-2003 BIO sentences as text.

     Example: `NlpCorpus.toConll2003String (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n") = "EU NNP B-NP B-ORG\n\n"` *)
  val toConll2003String : conll2003_token vector list -> string

  (* `conll2003ToDoc sent` converts a CoNLL-2003 token vector into an `NlpDoc.t`
     with decoded named entities.

     Example: `Vector.length (NlpDoc.entities (NlpCorpus.conll2003ToDoc (hd (NlpCorpus.parseConll2003String NlpLimits.defaults "EU NNP B-NP B-ORG\n")))) = 1` *)
  val conll2003ToDoc : conll2003_token vector -> NlpDoc.t

  (* `parsePtbCorpus limits text` parses all Penn Treebank S-expressions in `text`
     using `NlpParse.treeFromSexpr`.

     Raises: `NlpError.Error` with `Syntax` or `LimitExceeded` on invalid or
     excessively nested trees.

     Example: `length (NlpCorpus.parsePtbCorpus NlpLimits.defaults "(S (NN dogs)) (S (NN cats))") = 2` *)
  val parsePtbCorpus : NlpLimits.t -> string -> NlpParse.tree list

  (* `streamPtbFile limits path onTree` streams Penn Treebank S-expressions from
     `path` in O(1) memory, invoking `onTree` for each complete tree.

     Raises: `NlpError.Error` on I/O, syntax, or resource-limit violations. *)
  val streamPtbFile : NlpLimits.t -> string -> (NlpParse.tree -> unit) -> unit

  (* `streamJsonlLines limits nextLine onValue` streams newline-delimited JSON
     values from `nextLine` in O(1) memory.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` on invalid lines. *)
  val streamJsonlLines :
    NlpLimits.t -> (unit -> string option) -> (Json.value -> unit) -> unit

  (* `streamJsonlFile limits path onValue` streams newline-delimited JSON values
     from `path` in O(1) memory.

     Raises: `NlpError.Error` on I/O, format, or resource-limit violations. *)
  val streamJsonlFile : NlpLimits.t -> string -> (Json.value -> unit) -> unit

  (* `streamTsvLines limits {hasHeader} nextLine onRow` streams tab-separated
     rows from `nextLine` in O(1) memory, skipping the first row when `hasHeader` is `true`.

     Raises: `NlpError.Error` with `LimitExceeded` if a line exceeds `limits`. *)
  val streamTsvLines :
    NlpLimits.t -> {hasHeader : bool} -> (unit -> string option) -> (string list -> unit) -> unit

  (* `streamTsvFile limits {hasHeader} path onRow` streams tab-separated rows
     from `path` in O(1) memory, skipping the header line when `hasHeader` is `true`.

     Raises: `NlpError.Error` on I/O or resource-limit violations. *)
  val streamTsvFile :
    NlpLimits.t -> {hasHeader : bool} -> string -> (string list -> unit) -> unit

  (* `loadWordNetDir limits dir` loads Princeton WordNet `data.*`, `index.*`,
     and `*.exc` files from directory `dir` under `limits`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` if `dir` lacks
     WordNet files or exceeds `limits`. *)
  val loadWordNetDir : NlpLimits.t -> string -> wordnet

  (* `loadWordNetStrings limits files` loads a WordNet database from in-memory
     `index.*`, `data.*`, and `*.exc` strings under `limits`.

     Raises: `NlpError.Error` with `Format` or `LimitExceeded` on malformed input.

     Example: `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in length (NlpCorpus.wordnetLookup wn (NlpCorpus.WnNoun, "dog")) = 1 end` *)
  val loadWordNetStrings :
    NlpLimits.t -> {
      nounIndex : string, nounData : string, nounExc : string,
      verbIndex : string, verbData : string, verbExc : string,
      adjIndex : string, adjData : string, adjExc : string,
      advIndex : string, advData : string, advExc : string
    } -> wordnet

  (* `wordnetLookup wn (pos, word)` returns the synsets matching `(pos, word)` in `wn`.

     Example: `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in #offset (hd (NlpCorpus.wordnetLookup wn (NlpCorpus.WnNoun, "dog"))) = 1 end` *)
  val wordnetLookup : wordnet -> wn_pos * string -> wn_synset list

  (* `wordnetExceptions wn (pos, form)` returns irregular base lemmas for `form`
     from `*.exc` under `pos`. *)
  val wordnetExceptions : wordnet -> wn_pos * string -> string list

  (* `hypernyms wn synset` returns all direct hypernym and instance-hypernym
     synsets of `synset` in `wn`. *)
  val hypernyms : wordnet -> wn_synset -> wn_synset list

  (* `hyponyms wn synset` returns all direct hyponym and instance-hyponym
     synsets of `synset` in `wn`. *)
  val hyponyms : wordnet -> wn_synset -> wn_synset list

  (* `toMorphyLookup wn` adapts `wn` into a `{lookup : string * string -> bool}`
     dictionary predicate compatible with `Lemmatizer` wrappers.

     Example: `let val wn = NlpCorpus.loadWordNetStrings NlpLimits.strict {nounIndex = "dog n 1 0 1 0 00000001\n", nounData = "00000001 05 n 01 dog 0 000 | a canine\n", nounExc = "", verbIndex = "", verbData = "", verbExc = "", adjIndex = "", adjData = "", adjExc = "", advIndex = "", advData = "", advExc = ""} in #lookup (NlpCorpus.toMorphyLookup wn) ("n", "dog") end` *)
  val toMorphyLookup : wordnet -> {lookup : string * string -> bool}
end
