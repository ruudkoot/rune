(* OpenAI `.tiktoken` Base64 rank-file codec, preset regex splitters, and
   O(n log n) priority-queue byte-level BPE tokenizer.

   Area: Machine learning, NLP, and vision

   See also: `BPE_TOKENIZER`, `TOKENIZER`, `NLP_LIMITS`, `NLP_ERROR` *)
signature TIKTOKEN =
sig
  (* Compiled Tiktoken byte-level BPE encoding with optional special tokens. *)
  type t

  (* Built-in LLM regex pre-tokenization and special-token presets. *)
  datatype preset =
      R50kBase   (* GPT-2 / GPT-3 `r50k_base` encoding. *)
    | P50kBase   (* Codex `p50k_base` encoding. *)
    | P50kEdit   (* Edit-mode `p50k_edit` encoding with FIM tokens. *)
    | Cl100kBase (* GPT-4 / GPT-3.5 `cl100k_base` encoding. *)
    | O200kBase  (* GPT-4o `o200k_base` encoding. *)
    | Llama3     (* Meta Llama-3 encoding regex and special tokens. *)
    | Qwen2      (* Alibaba Qwen-2 encoding regex and single-digit splitting. *)

  (* `presetPattern p` returns the `Regex.PcreLite` pre-tokenization pattern for `p`.

     Example: `String.isPrefix "'" (Tiktoken.presetPattern Tiktoken.R50kBase)` *)
  val presetPattern : preset -> string

  (* `presetSpecialTokens p` returns the canonical `(token, id)` special tokens for `p`.

     Example: `Tiktoken.presetSpecialTokens Tiktoken.R50kBase = [("<|endoftext|>", 50256)]` *)
  val presetSpecialTokens : preset -> (string * int) list

  (* `fromRankString opts rankStr` parses a `.tiktoken` Base64 rank table under `opts`.

     Raises: `NlpError.Error` with `LimitExceeded`, `Format`, `Regex`, or `Vocab` on invalid inputs.

     Example: `let val tk = Tiktoken.fromRankString {limits = NlpLimits.strict, pattern = Tiktoken.presetPattern Tiktoken.R50kBase, specialTokens = [("<|endoftext|>", 10)]} "YQ== 0\nYg== 1\nYWI= 2\n" in Vector.sub (Tiktoken.encode tk "ab<|endoftext|>", 0) = 2 end` *)
  val fromRankString : {
    limits : NlpLimits.t,
    pattern : string,
    specialTokens : (string * int) list
  } -> string -> t

  (* `fromPresetFile {limits, preset, path}` reads a `.tiktoken` rank file using `preset`'s pattern and specials.

     Raises: `NlpError.Error` on I/O limits, malformed lines, or vocabulary errors. *)
  val fromPresetFile : {
    limits : NlpLimits.t,
    preset : preset,
    path : string
  } -> t

  (* `toRankString tk` formats `tk`'s BPE rank table in canonical `.tiktoken` Base64 format. *)
  val toRankString : t -> string

  (* `vocabSize tk` returns the total number of BPE ranks plus special tokens in `tk`. *)
  val vocabSize : t -> int

  (* `encode tk text` encodes `text` into token IDs while recognizing configured special tokens.

     Raises: `NlpError.Error` on limit, regex, or unknown-byte errors. *)
  val encode : t -> string -> int vector

  (* `encodeOrdinary tk text` encodes `text` ignoring special tokens (treating them as ordinary text).

     Raises: `NlpError.Error` on limit, regex, or unknown-byte errors. *)
  val encodeOrdinary : t -> string -> int vector

  (* `encodeWithOffsets tk text` encodes `text` into `(id, byteSpan)` pairs relative to `text`.

     Raises: `NlpError.Error` on limit, regex, or unknown-byte errors. *)
  val encodeWithOffsets : t -> string -> (int * NlpSpan.byte_span) vector

  (* `decode tk ids` decodes `ids` into a UTF-8 string (replacing invalid UTF-8 bytes with U+FFFD).

     Raises: `NlpError.Error` with `Vocab` or `LimitExceeded` on unknown IDs or token limits. *)
  val decode : t -> int vector -> string

  (* `decodeBytes tk ids` decodes `ids` into raw concatenated bytes.

     Raises: `NlpError.Error` with `Vocab` or `LimitExceeded` on unknown IDs or token limits. *)
  val decodeBytes : t -> int vector -> Word8Vector.vector
end
