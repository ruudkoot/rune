# structure SpeechAsr

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **SpeechAsr**

|  |  |
| --- | --- |
| Signature | [`SPEECH_ASR`](../sig/SPEECH_ASR.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_asr.sml](../../../../lib/nlp/speech/speech_asr.sml) |

## Synopsis

```sml
structure SpeechAsr :> SPEECH_ASR
```

Classical ASR decoders and language models: Sakoe-Chiba banded DTW, ARPA
n-gram backoff LM, HMM-GMM Viterbi and token-passing beam search, and CTC
greedy and prefix beam search with LM shallow fusion.

## Members

What each means is on [`SPEECH_ASR`](../sig/SPEECH_ASR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`arpa_lm`](../sig/SPEECH_ASR.md#type-arpa_lm) | *a type of its own* |
| type | [`ctc_beam_options`](../sig/SPEECH_ASR.md#type-ctc_beam_options) | `{beamWidth : int, blankId : int, isLogits : bool, lm : arpa_lm option, lmWeight : real, wordDelimiter : string option, wordInsertionBonus : real}` |
| type | [`ctc_result`](../sig/SPEECH_ASR.md#type-ctc_result) | `{score : real, spans : ctc_token_span list, text : string, tokenIds : int list, tokens : string list}` |
| type | [`ctc_token_span`](../sig/SPEECH_ASR.md#type-ctc_token_span) | `{endFrame : int, startFrame : int, token : string, tokenId : int}` |
| type | [`dtw_alignment`](../sig/SPEECH_ASR.md#type-dtw_alignment) | `{distance : real, normalizedDistance : real, path : (int * int) list}` |
| type | [`dtw_options`](../sig/SPEECH_ASR.md#type-dtw_options) | `{bandWidth : int option}` |
| type | [`dtw_result`](../sig/SPEECH_ASR.md#type-dtw_result) | `{distance : real, label : string, scores : (string * real) list}` |
| type | [`gmm`](../sig/SPEECH_ASR.md#type-gmm) | *a type of its own* |
| type | [`hmm_beam_options`](../sig/SPEECH_ASR.md#type-hmm_beam_options) | `{beamThreshold : real, beamWidth : int, lm : arpa_lm option, lmWeight : real, wordInsertionPenalty : real}` |
| type | [`hmm_beam_result`](../sig/SPEECH_ASR.md#type-hmm_beam_result) | `{alignments : hmm_word_alignment list, logLikelihood : real, words : string list}` |
| type | [`hmm_decode_result`](../sig/SPEECH_ASR.md#type-hmm_decode_result) | `{label : string, logLikelihood : real, scores : (string * real) list, statePath : int vector}` |
| type | [`hmm_word_alignment`](../sig/SPEECH_ASR.md#type-hmm_word_alignment) | `{endFrame : int, startFrame : int, word : string}` |
| type | [`word_hmm`](../sig/SPEECH_ASR.md#type-word_hmm) | `{exitLogProbs : real vector, initLogProbs : real vector, label : string, states : gmm vector, transLogProbs : real Tensor.t}` |
| val | [`arpaCounts`](../sig/SPEECH_ASR.md#val-arpacounts) | `arpa_lm -> int list` |
| val | [`arpaHasWord`](../sig/SPEECH_ASR.md#val-arpahasword) | `arpa_lm -> string -> bool` |
| val | [`arpaOrder`](../sig/SPEECH_ASR.md#val-arpaorder) | `arpa_lm -> int` |
| val | [`arpaPerplexity`](../sig/SPEECH_ASR.md#val-arpaperplexity) | `arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real` |
| val | [`ctcGreedy`](../sig/SPEECH_ASR.md#val-ctcgreedy) | `{blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result` |
| val | [`ctcGreedyWithLimits`](../sig/SPEECH_ASR.md#val-ctcgreedywithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> {blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result` |
| val | [`ctcPrefixBeam`](../sig/SPEECH_ASR.md#val-ctcprefixbeam) | `ctc_beam_options -> string vector -> real Tensor.t -> {best : ctc_result, nbest : ctc_result list}` |
| val | [`ctcPrefixBeamWithLimits`](../sig/SPEECH_ASR.md#val-ctcprefixbeamwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> ctc_beam_options -> string vector -> real Tensor.t -> {best : ctc_result, nbest : ctc_result list}` |
| val | [`ctcToTranscript`](../sig/SPEECH_ASR.md#val-ctctotranscript) | `{frameShiftSec : real, language : string option} -> ctc_result -> SpeechTranscript.t` |
| val | [`defaultCtcBeamOptions`](../sig/SPEECH_ASR.md#val-defaultctcbeamoptions) | `ctc_beam_options` |
| val | [`defaultDtwOptions`](../sig/SPEECH_ASR.md#val-defaultdtwoptions) | `dtw_options` |
| val | [`defaultHmmBeamOptions`](../sig/SPEECH_ASR.md#val-defaulthmmbeamoptions) | `hmm_beam_options` |
| val | [`dtwAlign`](../sig/SPEECH_ASR.md#val-dtwalign) | `dtw_options -> real Tensor.t * real Tensor.t -> dtw_alignment` |
| val | [`dtwDistance`](../sig/SPEECH_ASR.md#val-dtwdistance) | `dtw_options -> real Tensor.t * real Tensor.t -> real` |
| val | [`gmmComponents`](../sig/SPEECH_ASR.md#val-gmmcomponents) | `gmm -> int` |
| val | [`gmmDim`](../sig/SPEECH_ASR.md#val-gmmdim) | `gmm -> int` |
| val | [`hmmBeamDecode`](../sig/SPEECH_ASR.md#val-hmmbeamdecode) | `hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result` |
| val | [`hmmBeamDecodeWithLimits`](../sig/SPEECH_ASR.md#val-hmmbeamdecodewithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result` |
| val | [`hmmDecode`](../sig/SPEECH_ASR.md#val-hmmdecode) | `word_hmm list -> real Tensor.t -> hmm_decode_result` |
| val | [`hmmForcedAlign`](../sig/SPEECH_ASR.md#val-hmmforcedalign) | `word_hmm list -> real Tensor.t -> {alignments : hmm_word_alignment list, logLikelihood : real, statePath : (string * int) vector}` |
| val | [`hmmToTranscript`](../sig/SPEECH_ASR.md#val-hmmtotranscript) | `{frameShiftSec : real, language : string option} -> hmm_beam_result -> SpeechTranscript.t` |
| val | [`loadArpaFile`](../sig/SPEECH_ASR.md#val-loadarpafile) | `string -> arpa_lm` |
| val | [`loadArpaFileWithLimits`](../sig/SPEECH_ASR.md#val-loadarpafilewithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> arpa_lm` |
| val | [`loadArpaString`](../sig/SPEECH_ASR.md#val-loadarpastring) | `string -> arpa_lm` |
| val | [`loadArpaStringWithLimits`](../sig/SPEECH_ASR.md#val-loadarpastringwithlimits) | `{maxAudioFrames : int, maxBeamWidth : int, maxDecodeTokens : int, maxFftSize : int, maxModelBytes : IntInf.int, maxSampleRate : int, maxSsmlDepth : int, maxTensors : int} -> string -> arpa_lm` |
| val | [`makeGmm`](../sig/SPEECH_ASR.md#val-makegmm) | `{means : real Tensor.t, vars : real Tensor.t, weights : real vector} -> gmm` |
| val | [`recognizeDtw`](../sig/SPEECH_ASR.md#val-recognizedtw) | `dtw_options -> (string * real Tensor.t) list -> real Tensor.t -> dtw_result` |
| val | [`scoreArpaNgram`](../sig/SPEECH_ASR.md#val-scorearpangram) | `arpa_lm -> string list -> real` |
| val | [`scoreArpaSentence`](../sig/SPEECH_ASR.md#val-scorearpasentence) | `arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real` |
| val | [`scoreGmm`](../sig/SPEECH_ASR.md#val-scoregmm) | `gmm -> real vector -> real` |
| val | [`scoreGmmFrames`](../sig/SPEECH_ASR.md#val-scoregmmframes) | `gmm -> real Tensor.t -> real vector` |

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_asr.sml; do not edit.</sub>
