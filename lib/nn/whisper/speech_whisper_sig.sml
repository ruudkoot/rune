(* Pure-SML Whisper Encoder-Decoder Transformer, GGUF v2/v3 (with K-quants) &
   legacy GGML binary reader, HuggingFace `.safetensors` loader, `LlmKvCache`
   greedy/beam decoding, `NnOps` forward kernels, `TokenizerStream` decoding,
   language detection, and canonical `asr_backend` hooks.

   Area: Machine learning, NLP, and vision

   Equivalents: OpenAI `whisper`; `whisper.cpp`; HuggingFace
   `WhisperForConditionalGeneration`.

   See also: `SPEECH_ERROR`, `SPEECH_FEATURE`, `SPEECH_TRANSCRIPT`, `GGUF`,
   `GGUF_QUANT`, `LLM_KV_CACHE`, `NN_OPS`, `TOKENIZER`, `TOKENIZER_STREAM` *)
signature SPEECH_WHISPER =
sig
  (* Whisper inference task mode controlling prompt conditioning tokens. *)
  datatype task =
      Transcribe (* Transcribe speech in the source language. *)
    | Translate  (* Translate non-English speech into English text. *)

  (* Whisper encoder-decoder architectural hyperparameters. *)
  type config = {
    nMels : int,       (* Number of log-Mel frequency bins (`80` or `128`). *)
    nAudioCtx : int,   (* Maximum encoder context frames (`1500` for 30s clips). *)
    nAudioState : int, (* Encoder hidden dimension (`d_model`). *)
    nAudioHead : int,  (* Number of encoder self-attention heads. *)
    nAudioLayer : int, (* Number of encoder Transformer blocks. *)
    nTextCtx : int,    (* Maximum decoder context length (`448` standard). *)
    nTextState : int,  (* Decoder hidden dimension (`d_model`). *)
    nTextHead : int,   (* Number of decoder self/cross-attention heads. *)
    nTextLayer : int,  (* Number of decoder Transformer blocks. *)
    nVocab : int       (* Vocabulary size including Whisper special tokens. *)
  }

  (* Options controlling Whisper decoding, language, beam search, and timestamps. *)
  type decode_options = {
    language : string option, (* ISO-639-1 language code (`SOME "en"`), or `NONE` to auto-detect. *)
    task : task,              (* Decoding task (`Transcribe` or `Translate`). *)
    beamWidth : int,          (* Beam search width (`1` = greedy, `> 1` = beam search). *)
    temperature : real,       (* Logit temperature (`0.0` = greedy argmax, `> 0.0` = scaled log-probs). *)
    maxDecodeTokens : int,    (* Maximum generated tokens per 30s window. *)
    timestamps : bool         (* When `true`, emit timestamp tokens into timed transcript segments. *)
  }

  (* Loaded Whisper model weights, architecture config, and vocabulary/tokenizer. *)
  type model

  (* Pluggable external or native ASR backend overriding `transcribe`. *)
  type asr_backend = {
    name : string,
    transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t option
  }

  (* Default decoding options (`language = NONE`, `Transcribe`, greedy `beamWidth = 1`, `timestamps = true`).

     Example: `#beamWidth SpeechWhisper.defaultOptions = 1 andalso #timestamps SpeechWhisper.defaultOptions` *)
  val defaultOptions : decode_options

  (* `modelConfig m` returns the architectural hyperparameter record of `m`.

     Example: `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in #nMels (SpeechWhisper.modelConfig (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []})) = 80 end` *)
  val modelConfig : model -> config

  (* `modelVocabSize m` returns the vocabulary size of `m`.

     Example: `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in SpeechWhisper.modelVocabSize (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}) = 4 end` *)
  val modelVocabSize : model -> int

  (* `tensorNames m` returns the sorted list of tensor names stored in `m`.

     Example: `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in not (null (SpeechWhisper.tensorNames (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}))) end` *)
  val tensorNames : model -> string list

  (* `getTensor (m, name)` returns `SOME tensor` if tensor `name` is present in `m`, or `NONE`.

     Example: `let val cfg = {nMels = 80, nAudioCtx = 4, nAudioState = 8, nAudioHead = 2, nAudioLayer = 1, nTextCtx = 8, nTextState = 8, nTextHead = 2, nTextLayer = 1, nVocab = 4} in Option.isSome (SpeechWhisper.getTensor (SpeechWhisper.buildSyntheticModel {config = cfg, vocab = Vector.fromList ["<|endoftext|>", "<|startoftranscript|>", "<|transcribe|>", "hi"], weights = []}, "decoder.embed_tokens.weight")) end` *)
  val getTensor : model * string -> Real32.real Tensor.t option

  (* `buildSyntheticModel {config, vocab, weights}` constructs a deterministic Whisper model for testing.

     Missing weight tensors are initialized cleanly to zero/identity defaults.

     Raises: `SpeechError.Error` with `ModelFormat` if `config` or `vocab` dimensions are invalid. *)
  val buildSyntheticModel : {
    config : config,
    vocab : string vector,
    weights : (string * Real32.real Tensor.t) list
  } -> model

  (* `loadGgufBytes bytes` parses a GGUF v2/v3 or legacy GGML payload under `SpeechError.defaults`.

     Dequantizes `F32`, `F16`, `BF16`, legacy quants (`Q4_0`, `Q4_1`, `Q5_0`, `Q5_1`, `Q8_0`, `Q8_1`),
     and K-quants (`Q2_K`..`Q8_K`, including `Q4_K`, `Q5_K`, `Q6_K`) via `Gguf` and `GgufQuant`.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on invalid data. *)
  val loadGgufBytes : Word8Vector.vector -> model

  (* `loadGgufWithLimits lim bytes` parses GGUF v2/v3 or legacy GGML bytes enforcing `lim` pre-allocation.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on bomb/bad inputs. *)
  val loadGgufWithLimits : SpeechError.limits -> Word8Vector.vector -> model

  (* `loadGgufFile path` reads and parses a GGUF v2/v3 or legacy GGML model file from `path`.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure. *)
  val loadGgufFile : string -> model

  (* `loadGgufFileWithLimits lim path` reads and parses a GGUF/GGML file from `path` enforcing `lim`.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure. *)
  val loadGgufFileWithLimits : SpeechError.limits -> string -> model

  (* `loadSafetensors {weightsPath, configJsonPath, tokenizerJsonPath}` loads a HuggingFace Whisper model.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure. *)
  val loadSafetensors : {
    weightsPath : string,
    configJsonPath : string,
    tokenizerJsonPath : string
  } -> model

  (* `loadSafetensorsBytes {weightsBytes, configJson, tokenizerJson}` loads a HuggingFace model from memory.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure. *)
  val loadSafetensorsBytes : {
    weightsBytes : Word8Vector.vector,
    configJson : string,
    tokenizerJson : string
  } -> model

  (* `loadSafetensorsWithLimits lim {weightsBytes, configJson, tokenizerJson}` loads with resource caps `lim`.

     Raises: `SpeechError.Error` with `ModelFormat`, `Quantization`, or `LimitExceeded` on failure. *)
  val loadSafetensorsWithLimits : SpeechError.limits -> {
    weightsBytes : Word8Vector.vector,
    configJson : string,
    tokenizerJson : string
  } -> model

  (* `encodeAudio m audio` computes log-Mel features and runs the Whisper encoder to `[nAudioCtx, nAudioState]`.

     Raises: `SpeechError.Error` on invalid audio or exceeded limits. *)
  val encodeAudio : model -> Audio.t -> Real32.real Tensor.t

  (* `detectLanguage m audio` predicts the spoken language distribution from the SOT decoder step.

     Raises: `SpeechError.Error` on audio, limit, or missing language-token errors. *)
  val detectLanguage : model -> Audio.t -> {
    language : string,
    probability : real,
    topK : (string * real) list
  }

  (* `detectLanguageWithLimits lim m audio` predicts spoken language enforcing `lim`.

     Raises: `SpeechError.Error` on audio, limit, or missing language-token errors. *)
  val detectLanguageWithLimits : SpeechError.limits -> model -> Audio.t -> {
    language : string,
    probability : real,
    topK : (string * real) list
  }

  (* `transcribe m opts audio` runs the active `asr_backend` hook or pure-SML Whisper decoding.

     Raises: `SpeechError.Error` on invalid options, audio, limits, or backend errors. *)
  val transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t

  (* `transcribeWithLimits lim m opts audio` runs `transcribe` enforcing resource caps `lim`.

     Raises: `SpeechError.Error` on invalid options, audio, limits, or backend errors. *)
  val transcribeWithLimits : SpeechError.limits -> model -> decode_options -> Audio.t -> SpeechTranscript.t

  (* Built-in pure-SML Whisper ASR backend whose `transcribe` hook declines (`NONE`). *)
  val pureBackend : asr_backend

  (* `currentBackend ()` returns the currently active Whisper ASR backend.

     Example: `#name (SpeechWhisper.currentBackend ()) = "pure-sml"` *)
  val currentBackend : unit -> asr_backend

  (* `registerBackend backend` sets the global active Whisper ASR backend to `backend`. *)
  val registerBackend : asr_backend -> unit

  (* `withBackend backend f` runs `f ()` with `backend` active, restoring the prior backend on return or raise.

     Example: `SpeechWhisper.withBackend {name = "noop", transcribe = fn _ => fn _ => fn _ => NONE} (fn () => true)` *)
  val withBackend : asr_backend -> (unit -> 'a) -> 'a
end
