(* Classical ASR decoders and language models: Sakoe-Chiba banded DTW, ARPA
   n-gram backoff LM, HMM-GMM Viterbi and token-passing beam search, and CTC
   greedy and prefix beam search with LM shallow fusion.

   Area: Machine learning, NLP, and vision

   Equivalents: Kaldi HMM-GMM decoders; KenLM / SRILM ARPA backoff LMs;
   `torchaudio` / `flashlight` CTC beam search.

   See also: `SPEECH_ERROR`, `SPEECH_LIMITS`, `SPEECH_FEATURE`, `SPEECH_TRANSCRIPT` *)
signature SPEECH_ASR =
sig
  (* ---- Sakoe-Chiba Banded DTW ---- *)

  (* Configuration for Sakoe-Chiba banded Dynamic Time Warping. *)
  type dtw_options = {
    bandWidth : int option (* Half-width of Sakoe-Chiba diagonal band (`NONE` = unbounded). *)
  }

  (* Full DTW alignment result with total cost, length-normalized distance, and warping path. *)
  type dtw_alignment = {
    distance : real,           (* Cumulative frame-pair Euclidean distance along the optimal path. *)
    normalizedDistance : real, (* `distance / Real.fromInt (T1 + T2)`. *)
    path : (int * int) list    (* Optimal `(i, j)` frame alignment path from `(0, 0)` to `(T1 - 1, T2 - 1)`. *)
  }

  (* Isolated-word DTW classification result with best label and ranked candidates. *)
  type dtw_result = {
    label : string,               (* Best-matching template label (minimum normalized distance). *)
    distance : real,              (* Normalized distance to the best template. *)
    scores : (string * real) list (* All `(label, normalizedDistance)` scores sorted ascending. *)
  }

  (* Default DTW options with no band constraint (`bandWidth = NONE`).

     Example: `#bandWidth SpeechAsr.defaultDtwOptions = NONE` *)
  val defaultDtwOptions : dtw_options

  (* `dtwDistance opts (a, b)` computes Sakoe-Chiba DTW distance between `[D, T1]` and `[D, T2]` matrices.

     Raises: `SpeechError.Error` with `AudioFormat` or `LimitExceeded` on invalid shapes, band, or caps.

     Example: `SpeechAsr.dtwDistance SpeechAsr.defaultDtwOptions (Tensor.zeros TensorDtype.f64 [2, 3], Tensor.zeros TensorDtype.f64 [2, 4]) < 1e~9` *)
  val dtwDistance : dtw_options -> real Tensor.t * real Tensor.t -> real

  (* `dtwAlign opts (a, b)` computes optimal Sakoe-Chiba DTW distance and `(i, j)` warping path.

     Raises: `SpeechError.Error` with `AudioFormat` or `LimitExceeded` on invalid shapes, band, or caps.

     Example: `List.length (#path (SpeechAsr.dtwAlign {bandWidth = SOME 1} (Tensor.ones TensorDtype.f64 [2, 3], Tensor.ones TensorDtype.f64 [2, 3]))) = 3` *)
  val dtwAlign : dtw_options -> real Tensor.t * real Tensor.t -> dtw_alignment

  (* `recognizeDtw opts templates query` classifies `[D, T]` `query` against `(label, template)` pairs.

     Raises: `SpeechError.Error` with `ModelFormat`, `AudioFormat`, or `LimitExceeded` on invalid inputs.

     Example: `#label (SpeechAsr.recognizeDtw SpeechAsr.defaultDtwOptions [("zero", Tensor.zeros TensorDtype.f64 [2, 3]), ("one", Tensor.ones TensorDtype.f64 [2, 3])] (Tensor.ones TensorDtype.f64 [2, 4])) = "one"` *)
  val recognizeDtw : dtw_options -> (string * real Tensor.t) list -> real Tensor.t -> dtw_result

  (* ---- ARPA Backoff N-Gram Language Model ---- *)

  (* Loaded ARPA n-gram backoff language model storing base-10 log probabilities and backoff weights. *)
  type arpa_lm

  (* `loadArpaString text` parses an ARPA `.arpa` language model under `SpeechLimits.default`.

     Raises: `SpeechError.Error` with `ModelFormat` or `LimitExceeded` on invalid ARPA or exceeded caps.

     Example: `SpeechAsr.arpaOrder (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") = 1` *)
  val loadArpaString : string -> arpa_lm

  (* `loadArpaStringWithLimits lim text` parses an ARPA `.arpa` model enforcing resource limits `lim`.

     Raises: `SpeechError.Error` with `ModelFormat` or `LimitExceeded` on invalid ARPA or exceeded caps.

     Example: `SpeechAsr.arpaHasWord (SpeechAsr.loadArpaStringWithLimits SpeechLimits.strict "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") "hello"` *)
  val loadArpaStringWithLimits : SpeechLimits.t -> string -> arpa_lm

  (* `loadArpaFile path` reads and parses an ARPA `.arpa` language model from `path`.

     Raises: `SpeechError.Error` with `ModelFormat` or `LimitExceeded` on I/O, limit, or syntax failure. *)
  val loadArpaFile : string -> arpa_lm

  (* `loadArpaFileWithLimits lim path` reads and parses an ARPA `.arpa` model enforcing `lim`.

     Raises: `SpeechError.Error` with `ModelFormat` or `LimitExceeded` on I/O, limit, or syntax failure. *)
  val loadArpaFileWithLimits : SpeechLimits.t -> string -> arpa_lm

  (* `arpaOrder lm` returns the maximum n-gram order `N` of `lm`.

     Example: `SpeechAsr.arpaOrder (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\nngram 2=1\n\n\\1-grams:\n-1.0\ta\t-0.2\n\n\\2-grams:\n-0.3\ta a\n\n\\end\\\n") = 2` *)
  val arpaOrder : arpa_lm -> int

  (* `arpaCounts lm` returns the `[N1, N2, ..., NK]` n-gram counts declared by `lm`.

     Example: `SpeechAsr.arpaCounts (SpeechAsr.loadArpaString "\\data\\\nngram 1=2\n\n\\1-grams:\n-0.5\ta\n-0.5\tb\n\n\\end\\\n") = [2]` *)
  val arpaCounts : arpa_lm -> int list

  (* `arpaHasWord lm w` checks whether unigram `w` appears in `lm`.

     Example: `not (SpeechAsr.arpaHasWord (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") "missing")` *)
  val arpaHasWord : arpa_lm -> string -> bool

  (* `scoreArpaNgram lm words` returns `log10 P(w_n | w_1 ... w_{n-1})` with ARPA Katz backoff.

     Raises: `SpeechError.Error` with `Decode` if `words` is empty.

     Example: `Real.abs (SpeechAsr.scoreArpaNgram (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-0.5\thello\n\n\\end\\\n") ["hello"] - ~0.5) < 1e~9` *)
  val scoreArpaNgram : arpa_lm -> string list -> real

  (* `scoreArpaSentence lm {addBos, addEos} words` returns total `log10` sentence probability.

     Example: `Real.abs (SpeechAsr.scoreArpaSentence (SpeechAsr.loadArpaString "\\data\\\nngram 1=2\n\n\\1-grams:\n-0.5\ta\n-0.5\tb\n\n\\end\\\n") {addBos = false, addEos = false} ["a", "b"] - ~1.0) < 1e~9` *)
  val scoreArpaSentence : arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real

  (* `arpaPerplexity lm {addBos, addEos} words` returns base-10 perplexity `10^(-score / N)`.

     Raises: `SpeechError.Error` with `Decode` if zero words are scored.

     Example: `Real.abs (SpeechAsr.arpaPerplexity (SpeechAsr.loadArpaString "\\data\\\nngram 1=1\n\n\\1-grams:\n-1.0\ta\n\n\\end\\\n") {addBos = false, addEos = false} ["a"] - 10.0) < 1e~6` *)
  val arpaPerplexity : arpa_lm -> {addBos : bool, addEos : bool} -> string list -> real

  (* ---- HMM-GMM Acoustic Model & Viterbi / Token-Passing Beam Decoder ---- *)

  (* Diagonal-covariance Gaussian Mixture Model emitting natural-log acoustic likelihoods. *)
  type gmm

  (* Single-word or subword-unit HMM with GMM state emissions and log transition parameters. *)
  type word_hmm = {
    label : string,               (* Word or phone unit label. *)
    states : gmm vector,          (* Ordered state emission GMMs of length `S >= 1`. *)
    initLogProbs : real vector,   (* Natural-log initial state probabilities of length `S`. *)
    transLogProbs : real Tensor.t, (* `[S, S]` natural-log state transition matrix. *)
    exitLogProbs : real vector    (* Natural-log word-exit probabilities of length `S`. *)
  }

  (* Isolated-word HMM Viterbi recognition result and per-word log-likelihoods. *)
  type hmm_decode_result = {
    label : string,               (* Winning word label. *)
    logLikelihood : real,         (* Best Viterbi natural-log likelihood. *)
    statePath : int vector,       (* Winning per-frame HMM state indices. *)
    scores : (string * real) list (* All `(label, logLikelihood)` scores sorted descending. *)
  }

  (* Word-level time alignment `[startFrame, endFrame)` produced by HMM decoding. *)
  type hmm_word_alignment = {
    word : string,   (* Aligned word label. *)
    startFrame : int, (* Inclusive start frame index. *)
    endFrame : int    (* Exclusive end frame index. *)
  }

  (* Configuration for continuous token-passing HMM beam decoding with optional ARPA LM. *)
  type hmm_beam_options = {
    beamWidth : int,            (* Maximum active tokens retained per frame. *)
    beamThreshold : real,       (* Relative log-likelihood pruning margin (`> 0.0`). *)
    lm : arpa_lm option,        (* Optional ARPA n-gram language model for word transitions. *)
    lmWeight : real,            (* Acoustic-to-LM scaling factor applied to `ln` LM scores. *)
    wordInsertionPenalty : real (* Additive natural-log penalty per entered word. *)
  }

  (* Continuous token-passing HMM beam recognition result with word frame boundaries. *)
  type hmm_beam_result = {
    words : string list,
    logLikelihood : real,
    alignments : hmm_word_alignment list
  }

  (* `makeGmm {weights, means, vars}` builds a diagonal-covariance GMM over `[M, D]` means and variances.

     Raises: `SpeechError.Error` with `ModelFormat` on shape mismatch or non-positive weights or variances.

     Example: `SpeechAsr.gmmComponents (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 2], vars = Tensor.ones TensorDtype.f64 [1, 2]}) = 1` *)
  val makeGmm : {weights : real vector, means : real Tensor.t, vars : real Tensor.t} -> gmm

  (* `gmmDim g` returns the acoustic feature dimension `D` expected by `g`.

     Example: `SpeechAsr.gmmDim (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 4], vars = Tensor.ones TensorDtype.f64 [1, 4]}) = 4` *)
  val gmmDim : gmm -> int

  (* `gmmComponents g` returns the number of Gaussian mixture components `M` in `g`.

     Example: `SpeechAsr.gmmComponents (SpeechAsr.makeGmm {weights = Vector.fromList [0.5, 0.5], means = Tensor.zeros TensorDtype.f64 [2, 3], vars = Tensor.ones TensorDtype.f64 [2, 3]}) = 2` *)
  val gmmComponents : gmm -> int

  (* `scoreGmm g x` computes natural-log emission likelihood `ln p(x | g)` for a length-`D` vector `x`.

     Raises: `SpeechError.Error` with `AudioFormat` if `Vector.length x <> gmmDim g`.

     Example: `SpeechAsr.scoreGmm (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 1], vars = Tensor.ones TensorDtype.f64 [1, 1]}) (Vector.fromList [0.0]) > ~1.0` *)
  val scoreGmm : gmm -> real vector -> real

  (* `scoreGmmFrames g feats` computes natural-log likelihoods across `[D, T]` feature frames.

     Raises: `SpeechError.Error` with `AudioFormat` if `feats` is not `[gmmDim g, T]`.

     Example: `Vector.length (SpeechAsr.scoreGmmFrames (SpeechAsr.makeGmm {weights = Vector.fromList [1.0], means = Tensor.zeros TensorDtype.f64 [1, 2], vars = Tensor.ones TensorDtype.f64 [1, 2]}) (Tensor.zeros TensorDtype.f64 [2, 5])) = 5` *)
  val scoreGmmFrames : gmm -> real Tensor.t -> real vector

  (* Default continuous HMM beam decoder configuration (`beamWidth = 16`, `beamThreshold = 50.0`).

     Example: `#beamWidth SpeechAsr.defaultHmmBeamOptions = 16` *)
  val defaultHmmBeamOptions : hmm_beam_options

  (* `hmmDecode units feats` runs isolated-word Viterbi decoding over `[D, T]` `feats` and picks the top unit.

     Raises: `SpeechError.Error` with `ModelFormat`, `AudioFormat`, or `LimitExceeded` on invalid inputs. *)
  val hmmDecode : word_hmm list -> real Tensor.t -> hmm_decode_result

  (* `hmmForcedAlign seq feats` runs Viterbi forced alignment across ordered `seq` over `[D, T]` `feats`.

     Raises: `SpeechError.Error` with `ModelFormat`, `AudioFormat`, or `Decode` on invalid or unreachable inputs. *)
  val hmmForcedAlign : word_hmm list -> real Tensor.t -> {
    logLikelihood : real,
    alignments : hmm_word_alignment list,
    statePath : (string * int) vector
  }

  (* `hmmBeamDecode opts lexicon feats` runs continuous token-passing beam decoding under `SpeechLimits.default`.

     Raises: `SpeechError.Error` with `ModelFormat`, `AudioFormat`, `Decode`, or `LimitExceeded`. *)
  val hmmBeamDecode : hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result

  (* `hmmBeamDecodeWithLimits lim opts lexicon feats` runs token-passing beam decoding enforcing `lim`.

     Raises: `SpeechError.Error` with `ModelFormat`, `AudioFormat`, `Decode`, or `LimitExceeded`. *)
  val hmmBeamDecodeWithLimits : SpeechLimits.t -> hmm_beam_options -> word_hmm list -> real Tensor.t -> hmm_beam_result

  (* ---- CTC Greedy & Prefix Beam Search Decoder ---- *)

  (* Aligned emitted CTC token span `[startFrame, endFrame)`. *)
  type ctc_token_span = {
    token : string,
    tokenId : int,
    startFrame : int,
    endFrame : int
  }

  (* Decoded CTC hypothesis with collapsed tokens, joined text, score, and frame spans. *)
  type ctc_result = {
    tokens : string list,
    tokenIds : int list,
    text : string,
    score : real,
    spans : ctc_token_span list
  }

  (* Configuration for CTC prefix beam search with optional ARPA LM shallow fusion. *)
  type ctc_beam_options = {
    blankId : int,                (* Index of CTC blank token in `vocab`. *)
    beamWidth : int,              (* Beam width `>= 1` capped by `maxBeamWidth`. *)
    isLogits : bool,              (* When `true`, applies `logSoftmax` along axis 1 before decoding. *)
    lm : arpa_lm option,          (* Optional ARPA LM for shallow fusion. *)
    lmWeight : real,              (* LM weight `alpha` multiplying natural-log LM probabilities. *)
    wordInsertionBonus : real,    (* Additive bonus `beta` per completed word. *)
    wordDelimiter : string option (* Word boundary token (e.g. `SOME " "` for char CTC, `NONE` for word CTC). *)
  }

  (* Default CTC prefix beam search options (`blankId = 0`, `beamWidth = 8`, `isLogits = false`).

     Example: `#beamWidth SpeechAsr.defaultCtcBeamOptions = 8` *)
  val defaultCtcBeamOptions : ctc_beam_options

  (* `ctcGreedy cfg vocab scores` runs greedy CTC best-path decoding over `[T, V]` `scores`.

     Raises: `SpeechError.Error` with `Decode`, `AudioFormat`, or `LimitExceeded`.

     Example: `#tokens (SpeechAsr.ctcGreedy {blankId = 0, isLogits = false} (Vector.fromList ["-", "a", "b"]) (Tensor.fromList TensorDtype.f64 ([3, 3], [~5.0, ~0.1, ~5.0, ~0.1, ~5.0, ~5.0, ~5.0, ~5.0, ~0.1]))) = ["a", "b"]` *)
  val ctcGreedy : {blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result

  (* `ctcGreedyWithLimits lim cfg vocab scores` runs greedy CTC decoding enforcing `lim`.

     Raises: `SpeechError.Error` with `Decode`, `AudioFormat`, or `LimitExceeded`. *)
  val ctcGreedyWithLimits : SpeechLimits.t -> {blankId : int, isLogits : bool} -> string vector -> real Tensor.t -> ctc_result

  (* `ctcPrefixBeam opts vocab scores` runs CTC prefix beam search over `[T, V]` `scores`.

     Raises: `SpeechError.Error` with `Decode`, `AudioFormat`, or `LimitExceeded`.

     Example: `#tokens (#best (SpeechAsr.ctcPrefixBeam SpeechAsr.defaultCtcBeamOptions (Vector.fromList ["-", "a", "b"]) (Tensor.fromList TensorDtype.f64 ([3, 3], [~5.0, ~0.1, ~5.0, ~0.1, ~5.0, ~5.0, ~5.0, ~5.0, ~0.1])))) = ["a", "b"]` *)
  val ctcPrefixBeam : ctc_beam_options -> string vector -> real Tensor.t -> {
    best : ctc_result,
    nbest : ctc_result list
  }

  (* `ctcPrefixBeamWithLimits lim opts vocab scores` runs CTC prefix beam search enforcing `lim`.

     Raises: `SpeechError.Error` with `Decode`, `AudioFormat`, or `LimitExceeded`. *)
  val ctcPrefixBeamWithLimits : SpeechLimits.t -> ctc_beam_options -> string vector -> real Tensor.t -> {
    best : ctc_result,
    nbest : ctc_result list
  }

  (* `ctcToTranscript cfg res` converts a CTC decoding result into a timed `SpeechTranscript.t`.

     Raises: `SpeechError.Error` with `Decode` if `frameShiftSec <= 0.0`.

     Example: `SpeechTranscript.fullText (SpeechAsr.ctcToTranscript {frameShiftSec = 0.02, language = SOME "en"} {tokens = ["hi"], tokenIds = [1], text = "hi", score = ~0.1, spans = [{token = "hi", tokenId = 1, startFrame = 0, endFrame = 5}]}) = "hi"` *)
  val ctcToTranscript : {frameShiftSec : real, language : string option} -> ctc_result -> SpeechTranscript.t

  (* `hmmToTranscript cfg res` converts an HMM beam decoding result into a timed `SpeechTranscript.t`.

     Raises: `SpeechError.Error` with `Decode` if `frameShiftSec <= 0.0`.

     Example: `SpeechTranscript.fullText (SpeechAsr.hmmToTranscript {frameShiftSec = 0.01, language = NONE} {words = ["one"], logLikelihood = ~1.0, alignments = [{word = "one", startFrame = 0, endFrame = 10}]}) = "one"` *)
  val hmmToTranscript : {frameShiftSec : real, language : string option} -> hmm_beam_result -> SpeechTranscript.t
end
