# signature SPEECH_ASR

[Speech Processing, Synthesis, and Recognition](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SPEECH_ASR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/nlp/speech/speech\_asr\_sig.sml](../../../../lib/nlp/speech/speech_asr_sig.sml) |

## Synopsis

```sml
signature SPEECH_ASR
structure SpeechAsr :> SPEECH_ASR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpeechAsr`](../str/SpeechAsr.md) | Classical ASR decoders and language models: Sakoe-Chiba banded DTW, ARPA n-gram backoff LM, HMM-GMM Viterbi and token-passing beam search, and CTC greedy and prefix beam search with LM shallow fusion. | [lib/nlp/speech/speech\_asr.sml](../../../../lib/nlp/speech/speech_asr.sml) |

Classical ASR decoders and language models: Sakoe-Chiba banded DTW, ARPA
n-gram backoff LM, HMM-GMM Viterbi and token-passing beam search, and CTC
greedy and prefix beam search with LM shallow fusion.

**Equivalents** Kaldi HMM-GMM decoders; KenLM / SRILM ARPA backoff LMs;
`torchaudio` / `flashlight` CTC beam search.

## Contents

[Sakoe-Chiba Banded DTW](#sakoe-chiba-banded-dtw) &middot;
[ARPA Backoff N-Gram Language Model](#arpa-backoff-n-gram-language-model) &middot;
[HMM-GMM Acoustic Model &amp; Viterbi / Token-Passing Beam Decoder](#hmm-gmm-acoustic-model--viterbi--token-passing-beam-decoder) &middot;
[CTC Greedy &amp; Prefix Beam Search Decoder](#ctc-greedy--prefix-beam-search-decoder)

## Interface

<pre>
signature SPEECH_ASR =
sig
  type <a href="#type-dtw_options">dtw_options</a> = {
    <a href="#fld-dtw_options.bandwidth">bandWidth</a> : int option
  }
  type <a href="#type-dtw_alignment">dtw_alignment</a> = {
    <a href="#fld-dtw_alignment.distance">distance</a> : real,
    <a href="#fld-dtw_alignment.normalizeddistance">normalizedDistance</a> : real,
    <a href="#fld-dtw_alignment.path">path</a> : (int * int) list
  }
  type <a href="#type-dtw_result">dtw_result</a> = {
    <a href="#fld-dtw_result.label">label</a> : string,
    <a href="#fld-dtw_result.distance">distance</a> : real,
    <a href="#fld-dtw_result.scores">scores</a> : (string * real) list
  }
  val <a href="#val-defaultdtwoptions">defaultDtwOptions</a> : dtw_options
  val <a href="#val-dtwdistance">dtwDistance</a> : dtw_options -&gt; real Tensor.t * real Tensor.t -&gt; real
  val <a href="#val-dtwalign">dtwAlign</a> : dtw_options -&gt; real Tensor.t * real Tensor.t -&gt; dtw_alignment
  val <a href="#val-recognizedtw">recognizeDtw</a> : dtw_options -&gt; (string * real Tensor.t) list -&gt; real Tensor.t -&gt; dtw_result
  type <a href="#type-arpa_lm">arpa_lm</a>
  val <a href="#val-loadarpastring">loadArpaString</a> : string -&gt; arpa_lm
  val <a href="#val-loadarpastringwithlimits">loadArpaStringWithLimits</a> : SpeechLimits.t -&gt; string -&gt; arpa_lm
  val <a href="#val-loadarpafile">loadArpaFile</a> : string -&gt; arpa_lm
  val <a href="#val-loadarpafilewithlimits">loadArpaFileWithLimits</a> : SpeechLimits.t -&gt; string -&gt; arpa_lm
  val <a href="#val-arpaorder">arpaOrder</a> : arpa_lm -&gt; int
  val <a href="#val-arpacounts">arpaCounts</a> : arpa_lm -&gt; int list
  val <a href="#val-arpahasword">arpaHasWord</a> : arpa_lm -&gt; string -&gt; bool
  val <a href="#val-scorearpangram">scoreArpaNgram</a> : arpa_lm -&gt; string list -&gt; real
  val <a href="#val-scorearpasentence">scoreArpaSentence</a> : arpa_lm -&gt; {<a href="#fld-scorearpasentence.addbos">addBos</a> : bool, <a href="#fld-scorearpasentence.addeos">addEos</a> : bool} -&gt; string list -&gt; real
  val <a href="#val-arpaperplexity">arpaPerplexity</a> : arpa_lm -&gt; {<a href="#fld-arpaperplexity.addbos">addBos</a> : bool, <a href="#fld-arpaperplexity.addeos">addEos</a> : bool} -&gt; string list -&gt; real
  type <a href="#type-gmm">gmm</a>
  type <a href="#type-word_hmm">word_hmm</a> = {
    <a href="#fld-word_hmm.label">label</a> : string,
    <a href="#fld-word_hmm.states">states</a> : gmm vector,
    <a href="#fld-word_hmm.initlogprobs">initLogProbs</a> : real vector,
    <a href="#fld-word_hmm.translogprobs">transLogProbs</a> : real Tensor.t,
    <a href="#fld-word_hmm.exitlogprobs">exitLogProbs</a> : real vector
  }
  type <a href="#type-hmm_decode_result">hmm_decode_result</a> = {
    <a href="#fld-hmm_decode_result.label">label</a> : string,
    <a href="#fld-hmm_decode_result.loglikelihood">logLikelihood</a> : real,
    <a href="#fld-hmm_decode_result.statepath">statePath</a> : int vector,
    <a href="#fld-hmm_decode_result.scores">scores</a> : (string * real) list
  }
  type <a href="#type-hmm_word_alignment">hmm_word_alignment</a> = {
    <a href="#fld-hmm_word_alignment.word">word</a> : string,
    <a href="#fld-hmm_word_alignment.startframe">startFrame</a> : int,
    <a href="#fld-hmm_word_alignment.endframe">endFrame</a> : int
  }
  type <a href="#type-hmm_beam_options">hmm_beam_options</a> = {
    <a href="#fld-hmm_beam_options.beamwidth">beamWidth</a> : int,
    <a href="#fld-hmm_beam_options.beamthreshold">beamThreshold</a> : real,
    <a href="#fld-hmm_beam_options.lm">lm</a> : arpa_lm option,
    <a href="#fld-hmm_beam_options.lmweight">lmWeight</a> : real,
    <a href="#fld-hmm_beam_options.wordinsertionpenalty">wordInsertionPenalty</a> : real
  }
  type <a href="#type-hmm_beam_result">hmm_beam_result</a> = {
    <a href="#fld-hmm_beam_result.words">words</a> : string list,
    <a href="#fld-hmm_beam_result.loglikelihood">logLikelihood</a> : real,
    <a href="#fld-hmm_beam_result.alignments">alignments</a> : hmm_word_alignment list
  }
  val <a href="#val-makegmm">makeGmm</a> : {<a href="#fld-makegmm.weights">weights</a> : real vector, <a href="#fld-makegmm.means">means</a> : real Tensor.t, <a href="#fld-makegmm.vars">vars</a> : real Tensor.t} -&gt; gmm
  val <a href="#val-gmmdim">gmmDim</a> : gmm -&gt; int
  val <a href="#val-gmmcomponents">gmmComponents</a> : gmm -&gt; int
  val <a href="#val-scoregmm">scoreGmm</a> : gmm -&gt; real vector -&gt; real
  val <a href="#val-scoregmmframes">scoreGmmFrames</a> : gmm -&gt; real Tensor.t -&gt; real vector
  val <a href="#val-defaulthmmbeamoptions">defaultHmmBeamOptions</a> : hmm_beam_options
  val <a href="#val-hmmdecode">hmmDecode</a> : word_hmm list -&gt; real Tensor.t -&gt; hmm_decode_result
  val <a href="#val-hmmforcedalign">hmmForcedAlign</a> : word_hmm list -&gt; real Tensor.t -&gt; {
    <a href="#fld-hmmforcedalign.loglikelihood">logLikelihood</a> : real,
    <a href="#fld-hmmforcedalign.alignments">alignments</a> : hmm_word_alignment list,
    <a href="#fld-hmmforcedalign.statepath">statePath</a> : (string * int) vector
  }
  val <a href="#val-hmmbeamdecode">hmmBeamDecode</a> : hmm_beam_options -&gt; word_hmm list -&gt; real Tensor.t -&gt; hmm_beam_result
  val <a href="#val-hmmbeamdecodewithlimits">hmmBeamDecodeWithLimits</a> : SpeechLimits.t -&gt; hmm_beam_options -&gt; word_hmm list -&gt; real Tensor.t -&gt; hmm_beam_result
  type <a href="#type-ctc_token_span">ctc_token_span</a> = {
    <a href="#fld-ctc_token_span.token">token</a> : string,
    <a href="#fld-ctc_token_span.tokenid">tokenId</a> : int,
    <a href="#fld-ctc_token_span.startframe">startFrame</a> : int,
    <a href="#fld-ctc_token_span.endframe">endFrame</a> : int
  }
  type <a href="#type-ctc_result">ctc_result</a> = {
    <a href="#fld-ctc_result.tokens">tokens</a> : string list,
    <a href="#fld-ctc_result.tokenids">tokenIds</a> : int list,
    <a href="#fld-ctc_result.text">text</a> : string,
    <a href="#fld-ctc_result.score">score</a> : real,
    <a href="#fld-ctc_result.spans">spans</a> : ctc_token_span list
  }
  type <a href="#type-ctc_beam_options">ctc_beam_options</a> = {
    <a href="#fld-ctc_beam_options.blankid">blankId</a> : int,
    <a href="#fld-ctc_beam_options.beamwidth">beamWidth</a> : int,
    <a href="#fld-ctc_beam_options.islogits">isLogits</a> : bool,
    <a href="#fld-ctc_beam_options.lm">lm</a> : arpa_lm option,
    <a href="#fld-ctc_beam_options.lmweight">lmWeight</a> : real,
    <a href="#fld-ctc_beam_options.wordinsertionbonus">wordInsertionBonus</a> : real,
    <a href="#fld-ctc_beam_options.worddelimiter">wordDelimiter</a> : string option
  }
  val <a href="#val-defaultctcbeamoptions">defaultCtcBeamOptions</a> : ctc_beam_options
  val <a href="#val-ctcgreedy">ctcGreedy</a> : {<a href="#fld-ctcgreedy.blankid">blankId</a> : int, <a href="#fld-ctcgreedy.islogits">isLogits</a> : bool} -&gt; string vector -&gt; real Tensor.t -&gt; ctc_result
  val <a href="#val-ctcgreedywithlimits">ctcGreedyWithLimits</a> : SpeechLimits.t -&gt; {<a href="#fld-ctcgreedywithlimits.blankid">blankId</a> : int, <a href="#fld-ctcgreedywithlimits.islogits">isLogits</a> : bool} -&gt; string vector -&gt; real Tensor.t -&gt; ctc_result
  val <a href="#val-ctcprefixbeam">ctcPrefixBeam</a> : ctc_beam_options -&gt; string vector -&gt; real Tensor.t -&gt; {
    <a href="#fld-ctcprefixbeam.best">best</a> : ctc_result,
    <a href="#fld-ctcprefixbeam.nbest">nbest</a> : ctc_result list
  }
  val <a href="#val-ctcprefixbeamwithlimits">ctcPrefixBeamWithLimits</a> : SpeechLimits.t -&gt; ctc_beam_options -&gt; string vector -&gt; real Tensor.t -&gt; {
    <a href="#fld-ctcprefixbeamwithlimits.best">best</a> : ctc_result,
    <a href="#fld-ctcprefixbeamwithlimits.nbest">nbest</a> : ctc_result list
  }
  val <a href="#val-ctctotranscript">ctcToTranscript</a> : {<a href="#fld-ctctotranscript.frameshiftsec">frameShiftSec</a> : real, <a href="#fld-ctctotranscript.language">language</a> : string option} -&gt; ctc_result -&gt; SpeechTranscript.t
  val <a href="#val-hmmtotranscript">hmmToTranscript</a> : {<a href="#fld-hmmtotranscript.frameshiftsec">frameShiftSec</a> : real, <a href="#fld-hmmtotranscript.language">language</a> : string option} -&gt; hmm_beam_result -&gt; SpeechTranscript.t
end
</pre>

## Sakoe-Chiba Banded DTW

### <a name="type-dtw_options"></a>`dtw_options`

```sml
type dtw_options = {
  bandWidth : int option
}
```

Configuration for Sakoe-Chiba banded Dynamic Time Warping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dtw_options.bandwidth"></a>`bandWidth` | `int option` | Half-width of Sakoe-Chiba diagonal band (`NONE` \= unbounded). |

### <a name="type-dtw_alignment"></a>`dtw_alignment`

```sml
type dtw_alignment = {
  distance : real,
  normalizedDistance : real,
  path : (int * int) list
}
```

Full DTW alignment result with total cost, length-normalized distance, and warping path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dtw_alignment.distance"></a>`distance` | `real` | Cumulative frame-pair Euclidean distance along the optimal path. |
| <a name="fld-dtw_alignment.normalizeddistance"></a>`normalizedDistance` | `real` | `distance / Real.fromInt (T1 + T2)`. |
| <a name="fld-dtw_alignment.path"></a>`path` | `(int * int) list` | Optimal `(i, j)` frame alignment path from `(0, 0)` to `(T1 - 1, T2 - 1)`. |

### <a name="type-dtw_result"></a>`dtw_result`

```sml
type dtw_result = {
  label : string,
  distance : real,
  scores : (string * real) list
}
```

Isolated-word DTW classification result with best label and ranked candidates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dtw_result.label"></a>`label` | `string` | Best-matching template label (minimum normalized distance). |
| <a name="fld-dtw_result.distance"></a>`distance` | `real` | Normalized distance to the best template. |
| <a name="fld-dtw_result.scores"></a>`scores` | `(string * real) list` | All `(label, normalizedDistance)` scores sorted ascending. |

### <a name="val-defaultdtwoptions"></a>`defaultDtwOptions`

```sml
val defaultDtwOptions : dtw_options
```

Default DTW options with no band constraint (`bandWidth = NONE`).

**Example** `#bandWidth SpeechAsr.defaultDtwOptions = NONE`

### <a name="val-dtwdistance"></a>`dtwDistance`

```sml
val dtwDistance : dtw_options -> real Tensor.t * real Tensor.t -> real
```

`dtwDistance opts (a, b)` computes Sakoe-Chiba DTW distance between `[D, T1]` and `[D, T2]` matrices.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` or `LimitExceeded` on invalid shapes, band, or caps.

**Example** `SpeechAsr.dtwDistance SpeechAsr.defaultDtwOptions (Tensor.zeros TensorDtype.f64 [2, 3], Tensor.zeros TensorDtype.f64 [2, 4]) < 1e~9`

### <a name="val-dtwalign"></a>`dtwAlign`

```sml
val dtwAlign : dtw_options -> real Tensor.t * real Tensor.t -> dtw_alignment
```

`dtwAlign opts (a, b)` computes optimal Sakoe-Chiba DTW distance and `(i, j)` warping path.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` or `LimitExceeded` on invalid shapes, band, or caps.

**Example** `List.length (#path (SpeechAsr.dtwAlign {bandWidth = SOME 1} (Tensor.ones TensorDtype.f64 [2, 3], Tensor.ones TensorDtype.f64 [2, 3]))) = 3`

### <a name="val-recognizedtw"></a>`recognizeDtw`

```sml
val recognizeDtw : dtw_options -> (string * real Tensor.t) list -> real Tensor.t -> dtw_result
```

`recognizeDtw opts templates query` classifies `[D, T]` `query` against `(label, template)` pairs.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `AudioFormat`, or `LimitExceeded` on invalid inputs.

**Example** `#label (SpeechAsr.recognizeDtw SpeechAsr.defaultDtwOptions [("zero", Tensor.zeros TensorDtype.f64 [2, 3]), ("one", Tensor.ones TensorDtype.f64 [2, 3])] (Tensor.ones TensorDtype.f64 [2, 4])) = "one"`

## ARPA Backoff N-Gram Language Model

### <a name="type-arpa_lm"></a>`arpa_lm`

```sml
type arpa_lm
```

Loaded ARPA n-gram backoff language model storing base-10 log probabilities and backoff weights.

### <a name="val-loadarpastring"></a>`loadArpaString`

```sml
val loadArpaString : string -> arpa_lm
```

`loadArpaString text` parses an ARPA `.arpa` language model under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` or `LimitExceeded` on invalid ARPA or exceeded caps.

**Example** `SpeechAsr.arpaOrder (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") = 1`

### <a name="val-loadarpastringwithlimits"></a>`loadArpaStringWithLimits`

```sml
val loadArpaStringWithLimits : SpeechLimits.t -> string -> arpa_lm
```

`loadArpaStringWithLimits lim text` parses an ARPA `.arpa` model enforcing resource limits `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` or `LimitExceeded` on invalid ARPA or exceeded caps.

**Example** `SpeechAsr.arpaHasWord (SpeechAsr.loadArpaStringWithLimits SpeechLimits.strict "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") "hello"`

### <a name="val-loadarpafile"></a>`loadArpaFile`

```sml
val loadArpaFile : string -> arpa_lm
```

`loadArpaFile path` reads and parses an ARPA `.arpa` language model from `path`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` or `LimitExceeded` on I/O, limit, or syntax failure.

### <a name="val-loadarpafilewithlimits"></a>`loadArpaFileWithLimits`

```sml
val loadArpaFileWithLimits : SpeechLimits.t -> string -> arpa_lm
```

`loadArpaFileWithLimits lim path` reads and parses an ARPA `.arpa` model enforcing `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` or `LimitExceeded` on I/O, limit, or syntax failure.

### <a name="val-arpaorder"></a>`arpaOrder`

```sml
val arpaOrder : arpa_lm -> int
```

`arpaOrder lm` returns the maximum n-gram order `N` of `lm`.

**Example** `SpeechAsr.arpaOrder (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\nngram 2=1\n\n\\1-grams:\n-1.0\ta\t-0.2\n\n\\2-grams:\n-0.3\ta a\n\n\\end\\\n") = 2`

### <a name="val-arpacounts"></a>`arpaCounts`

```sml
val arpaCounts : arpa_lm -> int list
```

`arpaCounts lm` returns the `[N1, N2, ..., NK]` n-gram counts declared by `lm`.

**Example** `SpeechAsr.arpaCounts (SpeechAsr.loadArpaString "\\data\\\nngram 1=2\n\n\\1-grams:\n-0.5\ta\n-0.5\tb\n\n\\end\\\n") = [2]`

### <a name="val-arpahasword"></a>`arpaHasWord`

```sml
val arpaHasWord : arpa_lm -> string -> bool
```

`arpaHasWord lm w` checks whether unigram `w` appears in `lm`.

**Example** `not (SpeechAsr.arpaHasWord (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") "missing")`

### <a name="val-scorearpangram"></a>`scoreArpaNgram`

```sml
val scoreArpaNgram : arpa_lm -> string list -> real
```

`scoreArpaNgram lm words` returns `log10 P(w_n | w_1 ... w_{n-1})` with ARPA Katz backoff.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `words` is empty.

**Example** `Real.abs (SpeechAsr.scoreArpaNgram (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") ["hello"] - ~0.5) < 1e~9`

### <a name="val-scorearpasentence"></a>`scoreArpaSentence`

```sml
val scoreArpaSentence : arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real
```

`scoreArpaSentence lm {addBos, addEos} words` returns total `log10` sentence probability.

**Example** `Real.abs (SpeechAsr.scoreArpaSentence (SpeechAsr.loadArpaString "\\data\\\nngram 1=2\n\n\\1-grams:\n-0.5\ta\n-0.5\tb\n\n\\end\\\n") {addBos = false, addEos = false} ["a", "b"] - ~1.0) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scorearpasentence.addbos"></a>`addBos` | `bool` |  |
| <a name="fld-scorearpasentence.addeos"></a>`addEos` | `bool` |  |

### <a name="val-arpaperplexity"></a>`arpaPerplexity`

```sml
val arpaPerplexity : arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real
```

`arpaPerplexity lm {addBos, addEos} words` returns base-10 perplexity `10^(-score / N)`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if zero words are scored.

**Example** `Real.abs (SpeechAsr.arpaPerplexity (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-1.0\ta\n\n\\end\\\n") {addBos = false, addEos = false} ["a"] - 10.0) < 1e~6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arpaperplexity.addbos"></a>`addBos` | `bool` |  |
| <a name="fld-arpaperplexity.addeos"></a>`addEos` | `bool` |  |

## HMM-GMM Acoustic Model &amp; Viterbi / Token-Passing Beam Decoder

### <a name="type-gmm"></a>`gmm`

```sml
type gmm
```

Diagonal-covariance Gaussian Mixture Model emitting natural-log acoustic likelihoods.

### <a name="type-word_hmm"></a>`word_hmm`

```sml
type word_hmm = {
  label : string,
  states : gmm vector,
  initLogProbs : real vector,
  transLogProbs : real Tensor.t,
  exitLogProbs : real vector
}
```

Single-word or subword-unit HMM with GMM state emissions and log transition parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-word_hmm.label"></a>`label` | `string` | Word or phone unit label. |
| <a name="fld-word_hmm.states"></a>`states` | `gmm vector` | Ordered state emission GMMs of length `S >= 1`. |
| <a name="fld-word_hmm.initlogprobs"></a>`initLogProbs` | `real vector` | Natural-log initial state probabilities of length `S`. |
| <a name="fld-word_hmm.translogprobs"></a>`transLogProbs` | `real Tensor.t` | `[S, S]` natural-log state transition matrix. |
| <a name="fld-word_hmm.exitlogprobs"></a>`exitLogProbs` | `real vector` | Natural-log word-exit probabilities of length `S`. |

### <a name="type-hmm_decode_result"></a>`hmm_decode_result`

```sml
type hmm_decode_result = {
  label : string,
  logLikelihood : real,
  statePath : int vector,
  scores : (string * real) list
}
```

Isolated-word HMM Viterbi recognition result and per-word log-likelihoods.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmm_decode_result.label"></a>`label` | `string` | Winning word label. |
| <a name="fld-hmm_decode_result.loglikelihood"></a>`logLikelihood` | `real` | Best Viterbi natural-log likelihood. |
| <a name="fld-hmm_decode_result.statepath"></a>`statePath` | `int vector` | Winning per-frame HMM state indices. |
| <a name="fld-hmm_decode_result.scores"></a>`scores` | `(string * real) list` | All `(label, logLikelihood)` scores sorted descending. |

### <a name="type-hmm_word_alignment"></a>`hmm_word_alignment`

```sml
type hmm_word_alignment = {
  word : string,
  startFrame : int,
  endFrame : int
}
```

Word-level time alignment `[startFrame, endFrame)` produced by HMM decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmm_word_alignment.word"></a>`word` | `string` | Aligned word label. |
| <a name="fld-hmm_word_alignment.startframe"></a>`startFrame` | `int` | Inclusive start frame index. |
| <a name="fld-hmm_word_alignment.endframe"></a>`endFrame` | `int` | Exclusive end frame index. |

### <a name="type-hmm_beam_options"></a>`hmm_beam_options`

```sml
type hmm_beam_options = {
  beamWidth : int,
  beamThreshold : real,
  lm : arpa_lm option,
  lmWeight : real,
  wordInsertionPenalty : real
}
```

Configuration for continuous token-passing HMM beam decoding with optional ARPA LM.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmm_beam_options.beamwidth"></a>`beamWidth` | `int` | Maximum active tokens retained per frame. |
| <a name="fld-hmm_beam_options.beamthreshold"></a>`beamThreshold` | `real` | Relative log-likelihood pruning margin (`> 0.0`). |
| <a name="fld-hmm_beam_options.lm"></a>`lm` | `arpa_lm option` | Optional ARPA n-gram language model for word transitions. |
| <a name="fld-hmm_beam_options.lmweight"></a>`lmWeight` | `real` | Acoustic-to-LM scaling factor applied to `ln` LM scores. |
| <a name="fld-hmm_beam_options.wordinsertionpenalty"></a>`wordInsertionPenalty` | `real` | Additive natural-log penalty per entered word. |

### <a name="type-hmm_beam_result"></a>`hmm_beam_result`

```sml
type hmm_beam_result = {
  words : string list,
  logLikelihood : real,
  alignments : hmm_word_alignment list
}
```

Continuous token-passing HMM beam recognition result with word frame boundaries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmm_beam_result.words"></a>`words` | `string list` |  |
| <a name="fld-hmm_beam_result.loglikelihood"></a>`logLikelihood` | `real` |  |
| <a name="fld-hmm_beam_result.alignments"></a>`alignments` | `hmm_word_alignment list` |  |

### <a name="val-makegmm"></a>`makeGmm`

```sml
val makeGmm : {weights : real vector, means : real Tensor.t, vars : real Tensor.t} -> gmm
```

`makeGmm {weights, means, vars}` builds a diagonal-covariance GMM over `[M, D]` means and variances.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat` on shape mismatch or non-positive weights or variances.

**Example** `SpeechAsr.gmmComponents (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 2], vars = Tensor.ones TensorDtype.f64 [1, 2]}) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makegmm.weights"></a>`weights` | `real vector` |  |
| <a name="fld-makegmm.means"></a>`means` | `real Tensor.t` |  |
| <a name="fld-makegmm.vars"></a>`vars` | `real Tensor.t` |  |

### <a name="val-gmmdim"></a>`gmmDim`

```sml
val gmmDim : gmm -> int
```

`gmmDim g` returns the acoustic feature dimension `D` expected by `g`.

**Example** `SpeechAsr.gmmDim (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 4], vars = Tensor.ones TensorDtype.f64 [1, 4]}) = 4`

### <a name="val-gmmcomponents"></a>`gmmComponents`

```sml
val gmmComponents : gmm -> int
```

`gmmComponents g` returns the number of Gaussian mixture components `M` in `g`.

**Example** `SpeechAsr.gmmComponents (SpeechAsr.makeGmm {weights = Vector.fromList [0.5, 0.5], means = Tensor.zeros TensorDtype.f64 [2, 3], vars = Tensor.ones TensorDtype.f64 [2, 3]}) = 2`

### <a name="val-scoregmm"></a>`scoreGmm`

```sml
val scoreGmm : gmm -> real vector -> real
```

`scoreGmm g x` computes natural-log emission likelihood `ln p(x | g)` for a length-`D` vector `x`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` if `Vector.length x <> gmmDim g`.

**Example** `SpeechAsr.scoreGmm (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 1], vars = Tensor.ones TensorDtype.f64 [1, 1]}) (Vector.fromList [0.0]) > ~1.0`

### <a name="val-scoregmmframes"></a>`scoreGmmFrames`

```sml
val scoreGmmFrames : gmm -> real Tensor.t -> real vector
```

`scoreGmmFrames g feats` computes natural-log likelihoods across `[D, T]` feature frames.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `AudioFormat` if `feats` is not `[gmmDim g, T]`.

**Example** `Vector.length (SpeechAsr.scoreGmmFrames (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 2], vars = Tensor.ones TensorDtype.f64 [1, 2]}) (Tensor.zeros TensorDtype.f64 [2, 5])) = 5`

### <a name="val-defaulthmmbeamoptions"></a>`defaultHmmBeamOptions`

```sml
val defaultHmmBeamOptions : hmm_beam_options
```

Default continuous HMM beam decoder configuration (`beamWidth = 16`, `beamThreshold = 50.0`).

**Example** `#beamWidth SpeechAsr.defaultHmmBeamOptions = 16`

### <a name="val-hmmdecode"></a>`hmmDecode`

```sml
val hmmDecode : word_hmm list -> real Tensor.t -> hmm_decode_result
```

`hmmDecode units feats` runs isolated-word Viterbi decoding over `[D, T]` `feats` and picks the top unit.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `AudioFormat`, or `LimitExceeded` on invalid inputs.

### <a name="val-hmmforcedalign"></a>`hmmForcedAlign`

```sml
val hmmForcedAlign : word_hmm list -> real Tensor.t -> {
  logLikelihood : real,
  alignments : hmm_word_alignment list,
  statePath : (string * int) vector
}
```

`hmmForcedAlign seq feats` runs Viterbi forced alignment across ordered `seq` over `[D, T]` `feats`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `AudioFormat`, or `Decode` on invalid or unreachable inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmmforcedalign.loglikelihood"></a>`logLikelihood` | `real` |  |
| <a name="fld-hmmforcedalign.alignments"></a>`alignments` | `hmm_word_alignment list` |  |
| <a name="fld-hmmforcedalign.statepath"></a>`statePath` | `(string * int) vector` |  |

### <a name="val-hmmbeamdecode"></a>`hmmBeamDecode`

```sml
val hmmBeamDecode : hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result
```

`hmmBeamDecode opts lexicon feats` runs continuous token-passing beam decoding under [`SpeechLimits.default`](../sig/SPEECH_LIMITS.md#val-default).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `AudioFormat`, `Decode`, or `LimitExceeded`.

### <a name="val-hmmbeamdecodewithlimits"></a>`hmmBeamDecodeWithLimits`

```sml
val hmmBeamDecodeWithLimits : SpeechLimits.t -> hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result
```

`hmmBeamDecodeWithLimits lim opts lexicon feats` runs token-passing beam decoding enforcing `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `ModelFormat`, `AudioFormat`, `Decode`, or `LimitExceeded`.

## CTC Greedy &amp; Prefix Beam Search Decoder

### <a name="type-ctc_token_span"></a>`ctc_token_span`

```sml
type ctc_token_span = {
  token : string,
  tokenId : int,
  startFrame : int,
  endFrame : int
}
```

Aligned emitted CTC token span `[startFrame, endFrame)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctc_token_span.token"></a>`token` | `string` |  |
| <a name="fld-ctc_token_span.tokenid"></a>`tokenId` | `int` |  |
| <a name="fld-ctc_token_span.startframe"></a>`startFrame` | `int` |  |
| <a name="fld-ctc_token_span.endframe"></a>`endFrame` | `int` |  |

### <a name="type-ctc_result"></a>`ctc_result`

```sml
type ctc_result = {
  tokens : string list,
  tokenIds : int list,
  text : string,
  score : real,
  spans : ctc_token_span list
}
```

Decoded CTC hypothesis with collapsed tokens, joined text, score, and frame spans.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctc_result.tokens"></a>`tokens` | `string list` |  |
| <a name="fld-ctc_result.tokenids"></a>`tokenIds` | `int list` |  |
| <a name="fld-ctc_result.text"></a>`text` | `string` |  |
| <a name="fld-ctc_result.score"></a>`score` | `real` |  |
| <a name="fld-ctc_result.spans"></a>`spans` | `ctc_token_span list` |  |

### <a name="type-ctc_beam_options"></a>`ctc_beam_options`

```sml
type ctc_beam_options = {
  blankId : int,
  beamWidth : int,
  isLogits : bool,
  lm : arpa_lm option,
  lmWeight : real,
  wordInsertionBonus : real,
  wordDelimiter : string option
}
```

Configuration for CTC prefix beam search with optional ARPA LM shallow fusion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctc_beam_options.blankid"></a>`blankId` | `int` | Index of CTC blank token in `vocab`. |
| <a name="fld-ctc_beam_options.beamwidth"></a>`beamWidth` | `int` | Beam width `>= 1` capped by `maxBeamWidth`. |
| <a name="fld-ctc_beam_options.islogits"></a>`isLogits` | `bool` | When `true`, applies `logSoftmax` along axis 1 before decoding. |
| <a name="fld-ctc_beam_options.lm"></a>`lm` | `arpa_lm option` | Optional ARPA LM for shallow fusion. |
| <a name="fld-ctc_beam_options.lmweight"></a>`lmWeight` | `real` | LM weight `alpha` multiplying natural-log LM probabilities. |
| <a name="fld-ctc_beam_options.wordinsertionbonus"></a>`wordInsertionBonus` | `real` | Additive bonus `beta` per completed word. |
| <a name="fld-ctc_beam_options.worddelimiter"></a>`wordDelimiter` | `string option` | Word boundary token (e.g. `SOME " "` for char CTC, `NONE` for word CTC). |

### <a name="val-defaultctcbeamoptions"></a>`defaultCtcBeamOptions`

```sml
val defaultCtcBeamOptions : ctc_beam_options
```

Default CTC prefix beam search options (`blankId = 0`, `beamWidth = 8`, `isLogits = false`).

**Example** `#beamWidth SpeechAsr.defaultCtcBeamOptions = 8`

### <a name="val-ctcgreedy"></a>`ctcGreedy`

```sml
val ctcGreedy : {blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result
```

`ctcGreedy cfg vocab scores` runs greedy CTC best-path decoding over `[T, V]` `scores`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode`, `AudioFormat`, or `LimitExceeded`.

**Example** `#tokens (SpeechAsr.ctcGreedy {blankId = 0, isLogits = false} (Vector.fromList ["-", "a", "b"]) (Tensor.fromList TensorDtype.f64 ([3, 3], [~5.0, ~0.1, ~5.0, ~0.1, ~5.0, ~5.0, ~5.0, ~5.0, ~0.1]))) = ["a", "b"]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctcgreedy.blankid"></a>`blankId` | `int` |  |
| <a name="fld-ctcgreedy.islogits"></a>`isLogits` | `bool` |  |

### <a name="val-ctcgreedywithlimits"></a>`ctcGreedyWithLimits`

```sml
val ctcGreedyWithLimits : SpeechLimits.t -> {blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result
```

`ctcGreedyWithLimits lim cfg vocab scores` runs greedy CTC decoding enforcing `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode`, `AudioFormat`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctcgreedywithlimits.blankid"></a>`blankId` | `int` |  |
| <a name="fld-ctcgreedywithlimits.islogits"></a>`isLogits` | `bool` |  |

### <a name="val-ctcprefixbeam"></a>`ctcPrefixBeam`

```sml
val ctcPrefixBeam : ctc_beam_options -> string vector -> real Tensor.t -> {
  best : ctc_result,
  nbest : ctc_result list
}
```

`ctcPrefixBeam opts vocab scores` runs CTC prefix beam search over `[T, V]` `scores`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode`, `AudioFormat`, or `LimitExceeded`.

**Example** `#tokens (#best (SpeechAsr.ctcPrefixBeam SpeechAsr.defaultCtcBeamOptions (Vector.fromList ["-", "a", "b"]) (Tensor.fromList TensorDtype.f64 ([3, 3], [~5.0, ~0.1, ~5.0, ~0.1, ~5.0, ~5.0, ~5.0, ~5.0, ~0.1])))) = ["a", "b"]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctcprefixbeam.best"></a>`best` | `ctc_result` |  |
| <a name="fld-ctcprefixbeam.nbest"></a>`nbest` | `ctc_result list` |  |

### <a name="val-ctcprefixbeamwithlimits"></a>`ctcPrefixBeamWithLimits`

```sml
val ctcPrefixBeamWithLimits : SpeechLimits.t -> ctc_beam_options -> string vector -> real Tensor.t -> {
  best : ctc_result,
  nbest : ctc_result list
}
```

`ctcPrefixBeamWithLimits lim opts vocab scores` runs CTC prefix beam search enforcing `lim`.

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode`, `AudioFormat`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctcprefixbeamwithlimits.best"></a>`best` | `ctc_result` |  |
| <a name="fld-ctcprefixbeamwithlimits.nbest"></a>`nbest` | `ctc_result list` |  |

### <a name="val-ctctotranscript"></a>`ctcToTranscript`

```sml
val ctcToTranscript : {frameShiftSec : real, language : string option} -> ctc_result -> SpeechTranscript.t
```

`ctcToTranscript cfg res` converts a CTC decoding result into a timed [`SpeechTranscript.t`](../sig/SPEECH_TRANSCRIPT.md#type-t).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `frameShiftSec <= 0.0`.

**Example** `SpeechTranscript.fullText (SpeechAsr.ctcToTranscript {frameShiftSec = 0.02, language = SOME "en"} {tokens = ["hi"], tokenIds = [1], text = "hi", score = ~0.1, spans = [{token = "hi", tokenId = 1, startFrame = 0, endFrame = 5}]}) = "hi"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ctctotranscript.frameshiftsec"></a>`frameShiftSec` | `real` |  |
| <a name="fld-ctctotranscript.language"></a>`language` | `string option` |  |

### <a name="val-hmmtotranscript"></a>`hmmToTranscript`

```sml
val hmmToTranscript : {frameShiftSec : real, language : string option} -> hmm_beam_result -> SpeechTranscript.t
```

`hmmToTranscript cfg res` converts an HMM beam decoding result into a timed [`SpeechTranscript.t`](../sig/SPEECH_TRANSCRIPT.md#type-t).

**Raises** [`SpeechError.Error`](../sig/SPEECH_ERROR.md#exn-error) with `Decode` if `frameShiftSec <= 0.0`.

**Example** `SpeechTranscript.fullText (SpeechAsr.hmmToTranscript {frameShiftSec = 0.01, language = NONE} {words = ["one"], logLikelihood = ~1.0, alignments = [{word = "one", startFrame = 0, endFrame = 10}]}) = "one"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hmmtotranscript.frameshiftsec"></a>`frameShiftSec` | `real` |  |
| <a name="fld-hmmtotranscript.language"></a>`language` | `string option` |  |

## See also

[`SPEECH_ERROR`](../sig/SPEECH_ERROR.md), [`SPEECH_LIMITS`](../sig/SPEECH_LIMITS.md), [`SPEECH_FEATURE`](../sig/SPEECH_FEATURE.md), [`SPEECH_TRANSCRIPT`](../sig/SPEECH_TRANSCRIPT.md)

---

<sub>Generated by runedoc from lib/nlp/speech/speech\_asr\_sig.sml; do not edit.</sub>
