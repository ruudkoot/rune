# Speech Processing, Synthesis, and Recognition

<!-- Area: Machine learning and NLP -->

Pure Standard ML '97 acoustic DSP (backed by `lib/fft`), Whisper log-Mel
spectrograms, MFCCs, YIN pitch tracking, Levinson-Durbin LPC, multi-feature
voice activity detection, phonetics/G2P/SSML, Klatt & TD-PSOLA TTS, classical
ASR (DTW, HMM-GMM, CTC + ARPA LM), and subtitles. (Whisper Transformer
inference lives in `lib/nn/whisper`.)

## Modules

- `SpeechError` (`SPEECH_ERROR`), `SpeechLimits` (`SPEECH_LIMITS`) -- structured speech error categories and adversarial resource bounds shared across `lib/nlp/speech` and `lib/nn/whisper`.
- `SpeechFeature` (`SPEECH_FEATURE`) -- DSP windows (`SpectralWindow`), STFT/ISTFT/Griffin-Lim (`Stft`), Whisper log-Mel, MFCC (`Dct`), YIN F0, and LPC.
- `SpeechVad` (`SPEECH_VAD`) -- energy, zero-crossing rate, Wiener spectral flatness, and adaptive noise-floor VAD.
- `SpeechPhoneme` (`SPEECH_PHONEME`) -- IPA/ARPAbet/X-SAMPA phoneme inventory, distinctive features, and syllabification.
- `SpeechG2p` (`SPEECH_G2P`) -- CMUdict lexicon, spoken text normalization, and NRL LTS grapheme-to-phoneme.
- `SpeechSsml` (`SPEECH_SSML`) -- W3C SSML 1.1 parser, normalizer, and prosody flattener.
- `SpeechTts` (`SPEECH_TTS`) -- Klatt (1980) formant synthesis, TD-PSOLA diphone synthesis, and `tts_backend` hooks.
- `SpeechTranscript` (`SPEECH_TRANSCRIPT`) -- SRT/WebVTT/JSON transcript codecs, word alignment, and WER/CER evaluation.
- `SpeechAsr` (`SPEECH_ASR`) -- Sakoe-Chiba DTW, ARPA backoff LM, HMM-GMM Viterbi/beam decoder, and CTC prefix beam search.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
