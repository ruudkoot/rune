(* Pure Standard ML self-contained LLM tokenizer supporting Byte-Level BPE,
   SentencePiece BPE, SentencePiece Unigram Viterbi, and WordPiece, loaded from
   GGUF metadata or HuggingFace tokenizer.json.

   External equivalents: HuggingFace `tokenizers`, `sentencepiece`, `tiktoken`,
   llama.cpp `llama_vocab`.

   Area: Machine learning, NLP, and vision *)
signature NN_TOKENIZER =
sig
  (* Immutable compiled tokenizer containing vocabulary, merges/scores, and normalization rules. *)
  type t

  (* Tokenization algorithm family. *)
  datatype model_kind =
      ByteBpe   (* GPT-2 / Llama-3 / Qwen2 / Phi-3 byte-level BPE. *)
    | SpmBpe    (* SentencePiece BPE with metaspace and byte fallback. *)
    | Unigram   (* SentencePiece Unigram with exact Viterbi dynamic programming. *)
    | WordPiece (* BERT greedy longest-prefix subword tokenizer. *)

  (* Built-in chat conversation prompt formatting template. *)
  datatype chat_template =
      ChatML  (* `<|im_start|>role\ncontent<|im_end|>` template (Qwen2/Yi). *)
    | Llama3  (* `<|begin_of_text|><|start_header_id|>role<|end_header_id|>` template. *)
    | Llama2  (* `[INST] <<SYS>>...<</SYS>> ... [/INST]` template. *)
    | Gemma   (* `<start_of_turn>role\ncontent<end_of_turn>` template. *)
    | Mistral (* `[INST] ... [/INST]` template. *)
    | Plain   (* Simple `role: content` line-oriented template. *)

  (* Single conversation turn passed to `applyChatTemplate`. *)
  type chat_message = {
    role : string,   (* Speaker role such as `"system"`, `"user"`, or `"assistant"`. *)
    content : string (* Message text content. *)
  }

  (* Stateful incremental UTF-8-safe streaming decoder. *)
  type stream_decoder

  (* ---- Loaders ---- *)

  (* `fromGguf lim hdr` builds a tokenizer from GGUF tokenizer.ggml.* metadata under `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `MissingParameter`, or `UnsupportedOp`. *)
  val fromGguf : NnLimits.limits -> Gguf.header -> t

  (* `fromHfJson lim jsonText` builds a tokenizer from HuggingFace tokenizer.json text under `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, or `UnsupportedOp`. *)
  val fromHfJson : NnLimits.limits -> string -> t

  (* `fromHfFile lim path` reads and parses HuggingFace tokenizer.json at `path` under `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`. *)
  val fromHfFile : NnLimits.limits -> string -> t

  (* ---- Inspection & Vocabulary Queries ---- *)

  (* `modelKind tok` returns the tokenization algorithm used by `tok`. *)
  val modelKind : t -> model_kind

  (* `vocabSize tok` returns the number of entries in `tok`'s vocabulary. *)
  val vocabSize : t -> int

  (* `bosId tok` returns the beginning-of-sequence token ID if defined. *)
  val bosId : t -> int option

  (* `eosId tok` returns the end-of-sequence token ID if defined. *)
  val eosId : t -> int option

  (* `padId tok` returns the padding token ID if defined. *)
  val padId : t -> int option

  (* `unkId tok` returns the unknown token ID if defined. *)
  val unkId : t -> int option

  (* `addBosDefault tok` returns `true` iff metadata requests prepending BOS by default. *)
  val addBosDefault : t -> bool

  (* `addEosDefault tok` returns `true` iff metadata requests appending EOS by default. *)
  val addEosDefault : t -> bool

  (* `chatTemplate tok` returns the raw template string from model metadata, if present. *)
  val chatTemplate : t -> string option

  (* `idToToken tok id` returns the vocabulary string for token `id`, or `NONE` if out of range. *)
  val idToToken : t -> int -> string option

  (* `tokenToId tok s` looks up token ID for vocabulary string `s`, or `NONE` if absent. *)
  val tokenToId : t -> string -> int option

  (* `isSpecialToken tok id` returns `true` iff `id` is a special/control token. *)
  val isSpecialToken : t -> int -> bool

  (* ---- Encoding & Decoding ---- *)

  (* `encode opts tok text` tokenizes `text` into token IDs, respecting special tokens and `addBos`/`addEos`.

     Raises: `NnError` with `InvalidArgument` or `FormatError` on invalid input state. *)
  val encode : {addBos : bool, addEos : bool} -> t -> string -> int list

  (* `decode opts tok ids` converts token IDs `ids` back to UTF-8 text, optionally omitting special tokens. *)
  val decode : {skipSpecial : bool} -> t -> int list -> string

  (* ---- Incremental UTF-8-Safe Streaming Decode ---- *)

  (* `newStream opts tok` initializes a streaming decoder buffering incomplete UTF-8 sequences. *)
  val newStream : {skipSpecial : bool} -> t -> stream_decoder

  (* `feedToken (sd, id)` feeds token `id` into `sd`, returning complete UTF-8 text and updated state. *)
  val feedToken : stream_decoder * int -> string * stream_decoder

  (* `flushStream sd` flushes any trailing incomplete UTF-8 bytes as U+FFFD replacement text. *)
  val flushStream : stream_decoder -> string

  (* ---- Chat Templates ---- *)

  (* `applyChatTemplate tmpl msgs` formats conversation turns `msgs` using `tmpl`. *)
  val applyChatTemplate : chat_template -> chat_message list -> string
end
