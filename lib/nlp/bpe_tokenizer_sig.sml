(* Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT
   legacy loaders, and pure-SML corpus trainers.

   Area: Machine learning, NLP, and vision

   See also: `TOKENIZER`, `NLP_LIMITS`, `NLP_ERROR` *)
signature BPE_TOKENIZER =
sig
  (* Compiled Byte-Pair Encoding model with priority-queue merge ranking. *)
  type bpe_model

  (* Compiled WordPiece model with greedy longest-match subword segmentation. *)
  type wordpiece_model

  (* Encoded subword token with its 0-based UTF-8 byte span inside the input piece. *)
  type token_span = {
    id : int,
    token : string,
    startByte : int,
    endByte : int
  }

  (* Configuration record describing a BPE vocabulary, ordered merges, and flags. *)
  type bpe_config = {
    vocab : (string * int) list,
    merges : (string * string) list,
    unkToken : string option,
    continuingSubwordPrefix : string option,
    endOfWordSuffix : string option,
    fuseUnk : bool,
    byteFallback : bool,
    dropout : real option,
    ignoreMerges : bool
  }

  (* Configuration record describing a WordPiece vocabulary and segmentation options. *)
  type wordpiece_config = {
    vocab : (string * int) list,
    unkToken : string,
    continuingSubwordPrefix : string,
    maxInputCharsPerWord : int
  }

  (* ---- GPT-2 byte-level bijection ---- *)

  (* `bytesToUnicode ()` returns the 256-entry GPT-2 bijection mapping bytes `0..255` to UTF-8 strings.

     Example: `Vector.length (BpeTokenizer.bytesToUnicode ()) = 256` *)
  val bytesToUnicode : unit -> (int * string) vector

  (* `byteToUnicodeScalar b` maps raw byte `b` in `0..255` to its GPT-2 printable Unicode scalar.

     Raises: `NlpError.Error` with `Format` if `b < 0` or `b > 255`.

     Example: `BpeTokenizer.byteToUnicodeScalar 0x20 = 0x120 andalso BpeTokenizer.byteToUnicodeScalar 0x41 = 0x41` *)
  val byteToUnicodeScalar : int -> int

  (* `unicodeScalarToByte cp` returns `SOME b` if scalar `cp` is in the GPT-2 byte range, or `NONE`.

     Example: `BpeTokenizer.unicodeScalarToByte 0x120 = SOME 0x20 andalso BpeTokenizer.unicodeScalarToByte 0x20AC = NONE` *)
  val unicodeScalarToByte : int -> int option

  (* `byteLevelEncode s` encodes raw bytes of `s` using the GPT-2 byte-to-Unicode bijection.

     Example: `BpeTokenizer.byteLevelEncode " a" = "\196\160a"` *)
  val byteLevelEncode : string -> string

  (* `byteLevelDecode s` decodes a GPT-2 byte-level UTF-8 string back to raw bytes.

     Example: `BpeTokenizer.byteLevelDecode (BpeTokenizer.byteLevelEncode "hello world!") = "hello world!"` *)
  val byteLevelDecode : string -> string

  (* ---- BPE model construction, GPT-2 loader & inference ---- *)

  (* `newBpe limits cfg` compiles a BPE model from `cfg` while enforcing `limits`.

     Raises: `NlpError.Error` with `LimitExceeded` if vocab or merges exceed `limits`,
     or `Vocab` on duplicate/negative IDs or missing `unkToken`. *)
  val newBpe : NlpLimits.t -> bpe_config -> bpe_model

  (* `fromGpt2Strings limits {vocabJson, mergesTxt}` parses legacy GPT-2 `vocab.json` and `merges.txt`.

     Raises: `NlpError.Error` with `LimitExceeded`, `Format`, or `Vocab` on invalid inputs. *)
  val fromGpt2Strings : NlpLimits.t -> {vocabJson : string, mergesTxt : string} -> bpe_model

  (* `withBpeDropout (m, p)` returns a copy of `m` with BPE dropout probability set to `p`.

     Raises: `NlpError.Error` with `Format` if `p` is `SOME r` outside `[0.0, 1.0)`. *)
  val withBpeDropout : bpe_model * real option -> bpe_model

  (* `vocabSize m` returns the number of entries in `m`'s vocabulary. *)
  val vocabSize : bpe_model -> int

  (* `tokenToId (m, tok)` returns `SOME id` if `tok` exists in `m`, or `NONE`. *)
  val tokenToId : bpe_model * string -> int option

  (* `idToToken (m, id)` returns `SOME tok` if `id` exists in `m`, or `NONE`. *)
  val idToToken : bpe_model * int -> string option

  (* `bpeConfig m` returns the normalized configuration record of `m`. *)
  val bpeConfig : bpe_model -> bpe_config

  (* `encodeBpe m s` encodes pre-tokenized string `s` into BPE token IDs in O(n log n) time.

     Raises: `NlpError.Error` with `Vocab` if an unknown symbol lacks `unkToken`. *)
  val encodeBpe : bpe_model -> string -> int list

  (* `encodeBpeSample (m, seed) s` encodes `s` using `seed` for SplitMix64 BPE dropout.

     Raises: `NlpError.Error` with `Vocab` if an unknown symbol lacks `unkToken`. *)
  val encodeBpeSample : bpe_model * Word64.word -> string -> int list

  (* `encodeBpeWithOffsets m s` encodes `s` and returns token IDs, strings, and byte spans.

     Raises: `NlpError.Error` with `Vocab` if an unknown symbol lacks `unkToken`. *)
  val encodeBpeWithOffsets : bpe_model -> string -> token_span list

  (* `encodeBpeSampleWithOffsets (m, seed) s` encodes `s` with dropout `seed` and byte spans.

     Raises: `NlpError.Error` with `Vocab` if an unknown symbol lacks `unkToken`. *)
  val encodeBpeSampleWithOffsets : bpe_model * Word64.word -> string -> token_span list

  (* `decodeBpe m ids` concatenates the token strings for `ids` in `m`.

     Raises: `NlpError.Error` with `Vocab` if any ID in `ids` is not in `m`. *)
  val decodeBpe : bpe_model -> int list -> string

  (* ---- WordPiece model construction, BERT loader & inference ---- *)

  (* `newWordPiece limits cfg` compiles a WordPiece model from `cfg` while enforcing `limits`.

     Raises: `NlpError.Error` with `LimitExceeded` or `Vocab` on invalid vocab or `unkToken`. *)
  val newWordPiece : NlpLimits.t -> wordpiece_config -> wordpiece_model

  (* `fromBertVocabString limits vocabTxt` parses a newline-delimited BERT `vocab.txt` string.

     Raises: `NlpError.Error` with `LimitExceeded` or `Vocab` if `vocabTxt` exceeds `limits` or lacks `[UNK]`. *)
  val fromBertVocabString : NlpLimits.t -> string -> wordpiece_model

  (* `wordPieceVocabSize m` returns the number of entries in `m`'s vocabulary. *)
  val wordPieceVocabSize : wordpiece_model -> int

  (* `wordPieceTokenToId (m, tok)` returns `SOME id` if `tok` exists in `m`, or `NONE`. *)
  val wordPieceTokenToId : wordpiece_model * string -> int option

  (* `wordPieceIdToToken (m, id)` returns `SOME tok` if `id` exists in `m`, or `NONE`. *)
  val wordPieceIdToToken : wordpiece_model * int -> string option

  (* `wordPieceConfig m` returns the configuration record of `m`. *)
  val wordPieceConfig : wordpiece_model -> wordpiece_config

  (* `encodeWordPiece m word` encodes a single pre-tokenized word via greedy longest-match WordPiece.

     Example: `let val m = BpeTokenizer.fromBertVocabString NlpLimits.strict "[UNK]\nplay\n##ing\n" in BpeTokenizer.encodeWordPiece m "playing" = [1, 2] end` *)
  val encodeWordPiece : wordpiece_model -> string -> int list

  (* `encodeWordPieceWithOffsets m word` encodes `word` via WordPiece with local UTF-8 byte spans. *)
  val encodeWordPieceWithOffsets : wordpiece_model -> string -> token_span list

  (* `decodeWordPiece m ids` joins WordPiece token strings and strips `continuingSubwordPrefix`.

     Raises: `NlpError.Error` with `Vocab` if any ID in `ids` is not in `m`. *)
  val decodeWordPiece : wordpiece_model -> int list -> string

  (* ---- Pure-SML BPE & WordPiece corpus trainers ---- *)

  (* `trainBpe limits opts corpus` trains a BPE model on `corpus` using an inverted pair index.

     Raises: `NlpError.Error` with `LimitExceeded` or `Format` on invalid caps or training parameters. *)
  val trainBpe : NlpLimits.t -> {
    vocabSize : int,
    minFrequency : int,
    specialTokens : string list,
    continuingSubwordPrefix : string option,
    endOfWordSuffix : string option,
    byteLevel : bool,
    unkToken : string option
  } -> string list -> bpe_model

  (* `trainWordPiece limits opts corpus` trains a WordPiece model maximizing `freq(ab)/(freq(a)*freq(b))`.

     Raises: `NlpError.Error` with `LimitExceeded` or `Format` on invalid caps or training parameters. *)
  val trainWordPiece : NlpLimits.t -> {
    vocabSize : int,
    minFrequency : int,
    specialTokens : string list,
    continuingSubwordPrefix : string,
    unkToken : string,
    maxInputCharsPerWord : int
  } -> string list -> wordpiece_model
end
