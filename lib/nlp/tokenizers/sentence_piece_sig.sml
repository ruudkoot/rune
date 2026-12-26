(* Pure-SML SentencePiece `.model` protobuf codec, Unigram Viterbi & subword
   regularization sampler, and SA-IS seeded Unigram EM trainer.

   Area: Machine learning, NLP, and vision

   See also: `TOKENIZER`, `NLP_TRIE`, `NLP_LIMITS`, `NLP_ERROR` *)
signature SENTENCE_PIECE =
sig
  (* Compiled SentencePiece model holding vocabulary, scores, and normalizer specs. *)
  type t

  (* Subword segmentation algorithm configured in SentencePiece `TrainerSpec`. *)
  datatype model_type =
      Unigram (* Unigram language model with Viterbi and EM training. *)
    | Bpe     (* Byte-Pair Encoding guided by piece merge scores. *)
    | Word    (* Whitespace-delimited whole-word lookup. *)
    | Char    (* Scalar character-level segmentation. *)

  (* `fromModelBytes limits bytes` decodes a serialized SentencePiece `.model` protobuf under `limits`.

     Raises: `NlpError.Error` with `Format`, `LimitExceeded`, or `Model` on malformed protobuf,
     overlong varints, cyclic `precompiled_charsmap`, or exceeded caps. *)
  val fromModelBytes : NlpLimits.t -> Word8Vector.vector -> t

  (* `fromModelFile limits path` reads and decodes a SentencePiece `.model` file under `limits`.

     Raises: `NlpError.Error` with `LimitExceeded` or `Format` on I/O limits or invalid data. *)
  val fromModelFile : NlpLimits.t -> string -> t

  (* `toModelBytes sp` serializes `sp` as a canonical SentencePiece `.model` protobuf payload. *)
  val toModelBytes : t -> Word8Vector.vector

  (* `modelType sp` returns the `model_type` declared by `sp`. *)
  val modelType : t -> model_type

  (* `vocabSize sp` returns the number of pieces in `sp`'s vocabulary. *)
  val vocabSize : t -> int

  (* `pieceToId (sp, piece)` returns `SOME id` if `piece` is in `sp`'s vocabulary, or `NONE`. *)
  val pieceToId : t * string -> int option

  (* `idToPiece (sp, id)` returns `SOME piece` if `id` is a valid piece index in `sp`, or `NONE`. *)
  val idToPiece : t * int -> string option

  (* `encodeIds sp text` normalizes and segments `text` into SentencePiece token IDs.

     Raises: `NlpError.Error` on limit, normalization, or missing `unk` errors. *)
  val encodeIds : t -> string -> int vector

  (* `encodePieces sp text` normalizes and segments `text` into SentencePiece piece strings.

     Raises: `NlpError.Error` on limit, normalization, or missing `unk` errors. *)
  val encodePieces : t -> string -> string vector

  (* `encodeSample sp {nbestSize, alpha, seed} text` samples a segmentation using SplitMix64 `seed`.

     When `nbestSize = 1`, returns the Viterbi 1-best path; when `nbestSize <= 0`, runs
     Forward-Filtering Backward-Sampling (FFBS) over the full lattice; when `nbestSize > 1`,
     samples from top `nbestSize` A* derivations with temperature `alpha`.

     Raises: `NlpError.Error` with `Format` if `alpha < 0.0` or NaN, or on encoding errors. *)
  val encodeSample :
    t -> {nbestSize : int, alpha : real, seed : Word64.word} -> string -> int vector

  (* `decodeIds sp ids` decodes `ids` back to UTF-8 text, handling byte-fallback `<0xXX>` tokens.

     Raises: `NlpError.Error` with `Vocab` if any ID in `ids` is out of bounds. *)
  val decodeIds : t -> int vector -> string

  (* `toTokenizer sp` converts `sp` into an equivalent HuggingFace-compatible `Tokenizer.t`.

     Raises: `NlpError.Error` if the resulting pipeline violates `Tokenizer` validation. *)
  val toTokenizer : t -> Tokenizer.t

  (* `trainUnigram opts corpus` trains a Unigram SentencePiece model via SA-IS seeding and EM pruning.

     Raises: `NlpError.Error` with `Format`, `Vocab`, or `LimitExceeded` on invalid options or caps.

     Example: `let val sp = SentencePiece.trainUnigram {vocabSize = 32, seedMultiplier = 4, shrinkingFactor = 0.75, numSubIterations = 2, characterCoverage = 1.0, unkToken = "<unk>", specialTokens = ["<s>", "</s>"]} ["hello world hello", "world hello there"] in SentencePiece.vocabSize sp <= 32 andalso SentencePiece.decodeIds sp (SentencePiece.encodeIds sp "hello world") = "hello world" end` *)
  val trainUnigram : {
    vocabSize : int,
    seedMultiplier : int,
    shrinkingFactor : real,
    numSubIterations : int,
    characterCoverage : real,
    unkToken : string,
    specialTokens : string list
  } -> string list -> t
end
