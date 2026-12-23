# Roadmap: Pure Standard ML '97 Natural Language Processing, LLM Tokenizers, Morphological Spellchecking, Speech (DSP/TTS/ASR/Whisper), Visualization & DataFrame Bridges (`lib/nlp`, `lib/nlp/speech`, `lib/nlp/viz`, `lib/nlp/rel`)

**Status:** Planned (`M0`–`M21`, 2026-12-22; promoted from `CAP-A057` of
`docs/plans/lib/missing1.md` and resolving `CAP-B018` NFKC/NFKD + UAX #29
Word/Sentence breaks and `CAP-B042` PCRE-lite regex gaps after a 10-branch
`/grill-me` design review confirming `D1`–`D10`).

Rune already ships almost every low-level text, binary, numeric, tensor, audio,
markup, graphics, and relational foundation required to build a complete,
production-grade Natural Language Processing and Speech stack in 100% pure
7-bit ASCII Standard ML '97 — with **zero C FFI**, **zero `_prim`**, and
**zero duplicated infrastructure**:

- **`lib/unicode`** provides strict UTF-8, UAX #29 extended grapheme clusters,
  UAX #15 NFC/NFD normalization, full Unicode 18.0.0 general categories
  (`CodePoint`), full/special case folding (`CaseFold`), UAX #24 scripts and
  blocks (`Script`), UAX #14 line breaking, UAX #9 BiDi, and RFC 5646 BCP 47
  language tags (`Bcp47`). In **`M1`**, this roadmap extends `lib/unicode`
  cleanly (keeping it 100% MLton/Poly/ML/Rune host-portable) with **UAX #15
  NFKC/NFKD** and **UAX #29 Word & Sentence segmentation**.
- **`lib/regex`** provides linear-time Thompson/Pike NFA and step-bounded
  memoized backtracking VM matching over Unicode general categories and blocks.
  In **`M2`**, this roadmap adds a portable **`PcreLite`** dialect supporting
  lookahead/lookbehind, possessive quantifiers, inline flag groups, word
  boundaries, and named captures — directly executing OpenAI `tiktoken`
  (`cl100k_base`, `o200k_base`, `r50k_base`), Llama-3, and HuggingFace
  `tokenizer.json` regex pre-tokenizers without ReDoS risk.
- **`lib/collections`**, **`lib/binary`**, **`lib/checksum`**, **`lib/encoding`**,
  **`lib/json`**, **`lib/xml`**, **`lib/pretty`**, **`lib/source`**, **`lib/io`**,
  **`lib/compress`**, and **`lib/random`** provide ordered/hash maps and sets,
  `Leb128`/`BinaryFloat`/`Base64`, fast hashing (`Xxh64`), legacy codepage
  decoders (needed for ISO-8859/Windows/KOI8 Hunspell `.aff`/`.dic` files),
  strict JSON (`tokenizer.json`, JSONL), strict XML (W3C SSML 1.1), Wadler–Lindig
  pretty-printing, caret-underlined `SourcePos` diagnostics, $O(1)$-memory
  streaming `ByteSource`/`ByteSink`/`PullBuf`, transparent `.gz`/`.bz2`/`.xz`/`.zst`
  decompression, and deterministic SplitMix64 PRNGs.
- **`lib/audio`** (plus caller-composed `lib/wav` and `lib/flac`), **`lib/math`**,
  **`lib/tensor`**, and **`lib/tensor/io`** provide unboxed strided audio clips
  with polyphase Kaiser-windowed sinc resampling (`AudioResample`), numerical
  optimization and linear algebra, unboxed strided N-dimensional tensors
  (`F64`/`F32`/`F16`/`BF16`/`I8`) with cache-blocked pure-SML `Blas.gemm`,
  `Tensor.softmax`, `Tensor.unfold`/`im2col`, and HuggingFace `.safetensors`
  reading (`TensorSafetensors`) — directly powering pure-SML speech DSP,
  Whisper-exact log-Mel spectrograms, and Whisper encoder-decoder transformer
  inference in **`lib/nlp/speech`**.
- **`lib/draw`**, **`lib/viz`**, **`lib/plot`**, **`lib/font`**, **`lib/color`**,
  **`lib/svg`**, and **`lib/relation`** provide vector graphics, multi-panel
  `VizFigure` layouts, deterministic `runedoc` SVG galleries, and columnar
  `Rel.t` DataFrames — directly powering **`lib/nlp/viz`** and
  **`lib/nlp/rel`**.

Consolidating all Ubuntu `CAP-A057` equivalents (**Rust `tokenizers` /
`esaxx-rs`**, **OpenAI `tiktoken`**, **Google `SentencePiece`**, **Snowball
`libstemmer`**, **`whatlanggo` / `lingua`**, **Hunspell `libhunspell`**,
**Morfologik**, **Python `NLTK` / `spaCy`**, **Apache OpenNLP**, **OpenAI
Whisper / `whisper.cpp`**, **CMU PocketSphinx**, and **eSpeak-NG**) into one
coherent, strictly acyclic Standard ML '97 architecture, this roadmap specifies
**two host-portable lower-layer refactors (`lib/unicode` and `lib/regex`)**
plus **four `RuneOnly`, 100% pure-SML '97 libraries** under a new canonical
**`Area: Machine learning, NLP, and vision`**:

1. **Host-Portable Lower-Layer Refactors (`M1`–`M2`, 100% MLton / Poly/ML / Rune portable):**
   - **`lib/unicode` (`M1`):** Extend `Normalize` with UAX #15 **NFKC & NFKD**
     (`nfkd`, `nfkc`, `nfkdList`, `nfkcList`, `quickCheckNFKC`, `isNFKC`,
     `isNFKCList`, verified against all 5 columns of Unicode 18.0.0
     `NormalizationTest.txt`), and add UAX #29 **`WordBreak`** (`WORD_BREAK`)
     and **`SentenceBreak`** (`SENTENCE_BREAK`) generated from Unicode 18.0.0
     UCD via `bin/rune-generate unicode`, updating `*.plan` via `make plans` and
     verified via `make check-hosts HOSTS='mlton polyml'`.
   - **`lib/regex` (`M2`):** Add a **`PcreLite`** dialect supporting positive
     and negative lookahead (`(?=...)`, `(?!...)`), fixed-width lookbehind
     (`(?<=...)`, `(?<!...)`), possessive quantifiers (`*+`, `++`, `?+`,
     `{m,n}+`), atomic groups (`(?>...)`), inline flag scopes (`(?i:...)`,
     `(?m:...)`, `(?s:...)`), word boundaries (`\b`, `\B`), hex/Unicode escapes
     (`\xNN`, `\uNNNN`, `\u{...}`), and named capture groups (`(?<name>...)`),
     executing on the linear-time NFA when lookaround/backref-free and on the
     step-bounded memoized VM otherwise (zero `rune.plan` churn, 6-host
     portable in `libhosts.sml`).
2. **Zero-Audio, Zero-Tensor, Zero-Graphics Core NLP Library (`lib/nlp`, 24 sealed demand-loaded modules):**
   - Foundations, lossless byte/char/UTF-16/line-col offset alignment,
     canonical immutable `NlpDoc.t`, Double-Array Trie, Aho-Corasick automaton,
     and linear-time SA-IS Suffix Array (`NlpError`, `NlpLimits`, `NlpSpan`,
     `NlpDoc`, `NlpTrie`).
   - Punkt unsupervised sentence segmentation, UAX #29 tokenizers, ~30-language
     stopwords, n-grams/skip-grams, TF-IDF, BM25/BM25+, and collocation metrics
     (`NlpSegment`, `NlpStats`).
   - Complete LLM & subword tokenizer suite: full HuggingFace `tokenizer.json`
     pipeline (all Normalizers/PreTokenizers/BPE/WordPiece/Unigram/WordLevel/
     PostProcessors/Decoders + offset maps + truncation/padding + BPE/WordPiece
     trainers), native pure-SML SentencePiece `.model` protobuf reader/writer +
     Viterbi/subword-regularization + Unigram EM trainer, OpenAI `.tiktoken`
     (`r50k`/`p50k`/`cl100k`/`o200k`/Llama-3/Qwen-2), and legacy GPT-2
     `vocab.json`+`merges.txt` / BERT `vocab.txt` (`Tokenizer`, `BpeTokenizer`,
     `SentencePiece`, `Tiktoken`).
   - All **27+ official Snowball 2.2/3.0 multi-language stemmers** + Porter1 +
     Lancaster + Lovins + rule/irregular/WordNet/Hunspell lemmatization
     (`Stemmer`, `Lemmatizer`).
   - ~70-language multi-script + trigram/quadgram language identifier with
     short-text confidence & custom profile training (`LangDetect`).
   - String similarity & phonetics (Levenshtein, OSA, Damerau-Levenshtein,
     Jaro-Winkler, Soundex, NYSIIS, Double Metaphone), **complete pure-SML
     Hunspell `.aff`/`.dic` morphological spellchecker & analyzer**, and
     SymSpell / BK-tree spellchecking (`NlpSimilarity`, `Hunspell`,
     `Spellcheck`).
   - Full classical NLP pipeline (`spaCy`/`NLTK`/`OpenNLP`): trainable Averaged
     Structured Perceptron, HMM Viterbi, and first-order Linear-Chain CRF POS
     & NER taggers + gazetteer/rule entity matcher (`NlpTag`); weighted CKY &
     Earley PCFG constituency parsers and arc-eager/arc-standard/swap
     transition dependency parsers (`NlpParse`); RAKE, TextRank, LexRank
     summarization/keywords, Naive Bayes & TF-IDF logistic text classification,
     and VADER-style sentiment analysis (`NlpText`); streaming CoNLL-U,
     CoNLL-2003 BIO, Penn Treebank S-expr, JSONL/TSV, and WordNet dict codecs
     (`NlpCorpus`); BLEU/chrF/ROUGE/WER/CER/F1/Kappa/UAS-LAS/Perplexity
     evaluation (`NlpEval`); composable pipelines (`NlpPipeline`); and REPL
     pretty-printers (`NlpRepl`).
3. **Pure-SML Speech, Acoustic DSP, G2P/SSML, Formant/Diphone TTS & Whisper/Classical ASR (`lib/nlp/speech`, 10 sealed demand-loaded modules):**
   - Self-contained radix-2/Bluestein FFT/RFFT/STFT/ISTFT + Griffin-Lim,
     **Whisper-exact 80-bin & 128-bin Slaney log-Mel spectrograms**, HTK/Slaney
     MFCC + $\Delta$/$\Delta\Delta$ + CMVN, YIN F0 pitch tracking, Levinson-Durbin
     LPC/formants, and multi-feature VAD (`SpeechError`, `SpeechFeature`,
     `SpeechVad`).
   - IPA/ARPAbet/X-SAMPA phoneme inventory & converters, syllabification,
     CMUdict reader, NRL/Elovitz English LTS rules + ~500 irregular exceptions,
     spoken text normalizer, and W3C SSML 1.1 parser over `lib/xml`
     (`SpeechPhoneme`, `SpeechG2p`, `SpeechSsml`).
   - Pure-SML **Klatt (1980) cascade/parallel formant TTS** and **TD-PSOLA
     diphone concatenative TTS** synthesizing `Audio.t` clips + pluggable
     `TTS_BACKEND` hooks (`SpeechTts`).
   - Classical ASR (**DTW**, **ARPA n-gram LM**, **HMM-GMM Viterbi/beam**,
     **CTC greedy & prefix beam + LM shallow fusion**), **pure-SML Whisper
     encoder-decoder transformer inference** over `lib/tensor` loading
     HuggingFace `.safetensors` (`TensorSafetensors`) and **GGUF v2/v3 / GGML**
     (`F32`/`F16`/`Q8_0`/`Q4_0`/`Q4_1`) weights + pluggable `ASR_BACKEND` hooks,
     and SRT/WebVTT subtitle codecs (`SpeechAsr`, `SpeechWhisper`,
     `SpeechTranscript`).
4. **Publication Linguistic & Speech Visualization (`lib/nlp/viz`, 4 sealed demand-loaded modules, `ARTIFACT_LIBS`):**
   - `NlpVizTheme`, `NlpVizParse` (`displaCy`-style curved dependency parse
     arcs, constituency parse trees), `NlpVizText` (color-coded NER/POS/subword
     token highlight strips, BPE merge trees, confusion matrices), and
     `NlpVizSpeech` (multi-tier speech figure: waveform, log-Mel spectrogram,
     F0 pitch contour, VAD spans, word/phoneme alignment tiers) -> `Draw.scene`
     / `Svg.document` / `Image.t` / `VizFigure` panels, with deterministic
     `runedoc` SVG `Figure:` galleries.
5. **Relational DataFrame Bridge (`lib/nlp/rel`, 1 sealed demand-loaded module):**
   - `NlpRel` bidirectional columnar bridges between `lib/nlp` / `lib/nlp/speech`
     artifacts (documents, tokens, CoNLL-U trees, NER spans, n-grams, TF-IDF/BM25
     tables, LangDetect outputs, Hunspell diagnostics, timed speech segments)
     and `lib/relation` (`Rel.t`) DataFrames.

### Explicit Non-Goals (with Clean Future Handoffs)

- **Native C/C++ FFI bindings** (`libhunspell`, `libwhisper`, `libespeak-ng`,
  `libpocketsphinx`, `libonnx`) are out of scope (`D1`). Pluggable
  `TTS_BACKEND` and `ASR_BACKEND` hook registries in `lib/nlp/speech` ensure a
  future `lib/nlp/ffi` adapter drops in with zero API churn.
- **General-purpose FFT (`lib/fft`, `CAP-A049`), standalone inverted/HNSW
  search engine (`lib/search`, `CAP-A043`), general autograd/deep-learning
  training (`lib/autograd`, `lib/nn`, `CAP-A052`/`CAP-A056`), and general
  CLDR/UCA i18n (`lib/i18n`, `CAP-A099`)** remain separate Part A roadmaps;
  `lib/nlp` cleanly feeds `lib/search` and `lib/nn`, and `lib/nlp/speech`'s
  internal FFT/STFT will hand off cleanly once `lib/fft` lands.
- **Standalone CLI binary (`bin/rnlp`)** is omitted (`D10`); 7 standalone
  `RuneOnly` examples under `examples/nlp/` cover end-to-end CLI workflows.
- **Bundled multi-megabyte dictionaries or neural weights** are never committed
  to git (`D7`); external Hunspell `.aff`/`.dic`, HuggingFace `tokenizer.json`,
  `.tiktoken`, SentencePiece `.model`, CMUdict, WordNet, CoNLL-U corpora, ARPA
  LMs, and Whisper `.safetensors`/GGUF weights load from `ByteSource`/files at
  runtime.
- **Cross-host compilation of `lib/nlp*`** is out of scope (`RuneOnly`, per
  `AGENTS.md` 2026-12-20 policy), whereas **all `lib/unicode` and `lib/regex`
  additions (`M1`–`M2`) remain 100% MLton/Poly/ML/Rune host-portable**.

---

## Critical Review of `missing1.md` (`CAP-A057`) & Codebase Audit

Auditing `CAP-A057` (`lib/nlp`), `CAP-B018` (`lib/unicode`), and `CAP-B042`
(`lib/regex`) against the live Rune repository (`2026-12-22`) surfaced six
concrete engineering realities resolved by this roadmap:

1. **Pure SML '97 over C FFI (`D1`):** `missing1.md` sketched Hybrid FFI for
   `libhunspell`, `libwhisper`, and `libespeak-ng`. However, Rune's recent
   domain stacks (`lib/tensor`, `lib/audio`, `lib/chem`, `lib/bio`,
   `lib/astro`, `lib/gis`, `lib/sqlite`) all proved that 100% pure-SML
   implementations yield superior portability, deterministic testing, zero
   native memory unsafety, and clean CI behavior — while `libwhisper-dev` and
   `libespeak-ng-dev` are not installed by default on Linux workstations or CI.
   Meanwhile `lib/tensor` (`F16`/`F32`/`I8`, cache-blocked `Blas.gemm`,
   `softmax`, `unfold`/`im2col`) and `lib/tensor/io` (`TensorSafetensors`)
   **already exist** in Rune today, enabling 100% pure-SML Hunspell, Klatt
   formant/PSOLA TTS, classical ASR, and pure-SML Whisper transformer inference
   paired with pluggable `ASR_BACKEND`/`TTS_BACKEND` hooks.
2. **Dependency-cone isolation (`D2`):** `missing1.md` listed `audio` and
   `ffi/runtime` in `lib/nlp`'s `requires`. Putting `audio`, `math`, and
   `tensor` into core `lib/nlp` would force downstream text consumers
   (`lib/search`, `lib/nn`, CLI text tools) to compile the entire audio/tensor
   stack just to run BPE tokenization or Snowball stemming. Splitting out
   `lib/nlp/speech`, `lib/nlp/viz`, and `lib/nlp/rel` keeps core `lib/nlp`
   completely free of `audio`, `math`, `tensor`, `draw`, `viz`, and `relation`.
3. **Fixing real Unicode & Regex gaps at the proper layer (`D4`):** Inspection
   of [normalize_sig.sml](../../../lib/unicode/normalize_sig.sml),
   [grapheme_sig.sml](../../../lib/unicode/grapheme_sig.sml),
   [unicode-normal.sml](../../../tools/generate/unicode-normal.sml), and
   [regex_sig.sml](../../../lib/regex/regex_sig.sml) confirmed:
   - `lib/unicode/Normalize` currently implements only `NFC`/`NFD`, yet
     `tools/generate/unicode-normal.sml` *already* computes `NFKC`/`NFKD` in
     its reference model and `tests/lib/unicode/{UnicodeData.txt,NormalizationTest.txt}`
     are already in tree! Adding NFKC/NFKD plus UAX #29 `WordBreak` and
     `SentenceBreak` directly to `lib/unicode` eliminates UCD duplication
     across `lib/nlp`, `lib/xquery`, and future `lib/i18n`/`lib/search`.
   - `lib/regex` currently implements `Xsd1_1`, `XPath3_1`, `IRegexp`, and
     `IRegexpSearch`, and lacks negative lookahead `(?!\S)`, possessive
     quantifiers `++`, inline flag scopes `(?i:...)`, and `\b` required by
     OpenAI `cl100k_base`/`o200k_base`/`r50k_base`, Llama-3, and HuggingFace
     `Split` pre-tokenizers. Because `RegexVm` already has a step-bounded
     memoized backtracking VM alongside its linear-time Thompson/Pike NFA,
     adding a portable `PcreLite` dialect directly to `lib/regex` cleanly
     serves `lib/nlp` and every future Rune library.
4. **No reverse dependency on `lib/xquery` or `lib/sqlite`:** Both
   `lib/xquery/xquery_fulltext.sml` (internal English Porter2) and
   `lib/sqlite/sqlite_fts5.sml` (`unicode61`/`porter`) have small embedded
   helpers. Keeping `lib/nlp` strictly additive avoids coupling XML/SQLite
   users to `lib/nlp` while providing the canonical multi-language Snowball
   (27+ languages) and tokenizer suite for all new libraries.
5. **Namespace collision audit (2026-12-22):** Verified all proposed structures
   and signatures across all **2,338** existing exports in `lib/**/library.build`
   — **0 collisions** across the 2 new `lib/unicode` modules (`WordBreak`,
   `SentenceBreak`) and all 39 new `lib/nlp*` modules.
6. **Host oracle probe (2026-12-22):** Verified live on this workstation:
   - **Installed and ready as live C/Python oracles:** `libstemmer0d` (`2.2.0`,
     `/usr/lib/x86_64-linux-gnu/libstemmer.so.0d`), `libhunspell-1.7-0`
     (`1.7.2`, `/usr/lib/x86_64-linux-gnu/libhunspell-1.7.so.0`),
     `hunspell-en-us` (`/usr/share/hunspell/en_US.{aff,dic}`), and `python3`
     with `unicodedata`, `numpy`, `scipy`, and `sklearn`.
   - **Not installed by default (auto-detected when present):** `tokenizers`,
     `tiktoken`, `sentencepiece`, `nltk`, `spacy`, `espeak-ng`, `whisper-cli`.
     Therefore `bin/rune-external nlpconf` ships complete offline normative
     KAT corpora (`--no-oracle`), runs always-on live differential checks
     against `libstemmer0d`, `libhunspell-1.7-0`, and `python3`
     (`numpy`/`scipy`/`sklearn`/`unicodedata`), and auto-detects optional
     ecosystem tools whenever installed.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D10`)

| ID | Branch | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation model** | **100% Pure SML '97** across `lib/nlp` and all companion sub-libraries (zero C FFI, zero `_prim`): implement Hunspell `.aff`/`.dic` and speech DSP/G2P/formant-TTS/ASR/Whisper engines natively in SML, expose pluggable backend hooks (`TTS_BACKEND`, `ASR_BACKEND`) for future FFI accelerators, and use C/Python libraries strictly as differential test oracles. |
| **D2** | **Package layering** | **Four strictly acyclic `RuneOnly` libraries:** lightweight zero-audio/zero-tensor/zero-graphics core **`lib/nlp`** + **`lib/nlp/speech`** (over `lib/audio`, `lib/math`, `lib/tensor`, `lib/tensor/io`) + **`lib/nlp/viz`** (dependency arcs, constituency trees, NER/token highlight strips, Mel-spectrogram/alignment plots over `lib/draw`, `lib/viz`, `lib/plot`) + **`lib/nlp/rel`** (CoNLL-U/token/TF-IDF/NER/transcript DataFrame bridge to `lib/relation`). |
| **D3** | **Subword & LLM tokenizers** | **Full LLM tokenizer parity:** complete HuggingFace `tokenizer.json` pipeline (all Normalizers, PreTokenizers, BPE/WordPiece/Unigram/WordLevel Models, PostProcessors, Decoders, exact byte/char offset alignment, truncation/padding/overflow), native pure-SML Google SentencePiece `.model` protobuf reader/writer + Viterbi/subword-regularization, OpenAI `.tiktoken` (`r50k`/`p50k`/`cl100k`/`o200k`/Llama-3/Qwen-2) + legacy GPT-2 `vocab.json`/`merges.txt` + BERT `vocab.txt`, AND pure-SML **BPE, WordPiece, and Unigram-EM corpus trainers**. |
| **D4** | **Cross-library refactors** | **Refactor lower layers broadly (100% host-portable):** (1) add UAX #15 **NFKC & NFKD** to `lib/unicode/Normalize` and add UAX #29 **`WordBreak`** + **`SentenceBreak`** to `lib/unicode` (regenerating Unicode 18.0.0 tables via `bin/rune-generate unicode`, updating `*.plan` via `make plans`, and verifying MLton/Poly/ML bootstrap); (2) add a portable **`PcreLite`** dialect to `lib/regex` (lookahead/lookbehind, possessive quantifiers, atomic groups, inline `(?i:...)`, `\b`/`\B`, `\x`/`\u`, named captures). Keep `lib/collections` and `lib/math` untouched (Double-Array Trie / Aho-Corasick / SA-IS live in `lib/nlp`; STFT/Mel live in `lib/nlp/speech`). |
| **D5** | **Classical NLP breadth** | **Full classical + modern NLP stack (`NLTK`/`spaCy`/`OpenNLP`/`Hunspell`/`Snowball` parity):** all ~27+ official Snowball stemmers + Porter1/Lancaster/Lovins + lemmatization, 70+ language n-gram/script `LangDetect`, complete pure-SML Hunspell `.aff`/`.dic` + SymSpell/BK-tree/phonetics/similarity, Punkt sentence splitter + ~30-language stopwords + TF-IDF/BM25/collocations, Double-Array Trie/Aho-Corasick/SA-IS, trainable Averaged Perceptron/HMM/CRF POS & NER taggers + gazetteer, CKY/Earley PCFG & arc-eager/arc-standard/swap transition dependency parsers, RAKE/TextRank/LexRank/Naive-Bayes/logistic/VADER analytics, streaming CoNLL-U/CoNLL-2003/PTB/JSONL/WordNet corpus codecs, and BLEU/chrF/ROUGE/WER/CER/F1/Kappa/UAS-LAS/Perplexity metrics. |
| **D6** | **Speech (`lib/nlp/speech`) depth** | **Full pure-SML Speech stack:** self-contained FFT/RFFT/STFT/Griffin-Lim, Whisper-exact 80/128-bin Slaney log-Mel spectrograms, MFCC + $\Delta$/$\Delta\Delta$ + CMVN, YIN F0 pitch, LPC/formants, multi-feature VAD; IPA/ARPAbet/X-SAMPA + CMUdict + NRL/Elovitz rule G2P + spoken text normalization + W3C SSML 1.1; pure-SML **Klatt (1980) cascade/parallel formant TTS** + **TD-PSOLA diphone TTS**; classical **DTW / ARPA-LM / HMM-GMM / CTC prefix-beam ASR**; **pure-SML Whisper encoder-decoder transformer inference** over `lib/tensor` loading `.safetensors` and GGUF/GGML weights; SRT/WebVTT subtitle codecs; and pluggable `ASR_BACKEND` / `TTS_BACKEND` hooks. |
| **D7** | **Embedded linguistic data** | **Compact demand-loaded built-in tables (~200–350 KiB total, 100% 7-bit ASCII):** ~70-language trigram/script LangDetect profiles, ~30-language stopwords, Klatt IPA acoustic formant targets, NRL/Elovitz English G2P rules + ~500 irregular pronunciations, ~200 irregular English lemmas, and compact baseline sentiment lexicon — while large resources (Hunspell `.aff`/`.dic`, HuggingFace/tiktoken/SentencePiece vocabs, CMUdict, WordNet, CoNLL-U, ARPA LMs, Whisper weights) load at runtime. |
| **D8** | **Core document & span model** | **Dual ergonomics:** canonical immutable **`NlpDoc.t`** (holding raw UTF-8 text, dense token/sentence/NER/constituency/dependency annotations, lossless 0-based UTF-8 byte spans + $O(\log n)$ `NlpSpan.OffsetMap` converting byte $\leftrightarrow$ scalar $\leftrightarrow$ UTF-16 $\leftrightarrow$ `(line, col)`) with composable `NlpPipeline` stages, while every standalone module also exposes direct `string` / `Audio.t` entry points. |
| **D9** | **Area, naming, REPL & galleries** | Introduce canonical **`Area: Machine learning, NLP, and vision`** for all four libraries (preparing for `lib/ml`, `lib/nn`, `lib/cv`, `lib/ocr`); combine clean `Nlp*`/`Speech*` prefixes with iconic domain structures (`Tokenizer`, `BpeTokenizer`, `SentencePiece`, `Tiktoken`, `Stemmer`, `Lemmatizer`, `LangDetect`, `Hunspell`, `Spellcheck`, `SpeechTts`, `SpeechWhisper`); register `NlpRepl` in `REPL_LIBS` and `lib/nlp/viz` in `ARTIFACT_LIBS` for deterministic `runedoc` SVG `Figure:` galleries. |
| **D10** | **Oracles, portability, bombs & examples** | 3-tier **`bin/rune-external nlpconf`** (offline normative KATs + always-on live `libstemmer0d`, `libhunspell-1.7-0` + `hunspell-en-us`, `python3` `unicodedata`/`numpy`/`scipy`/`sklearn` + auto-detected optional `tokenizers`/`tiktoken`/`sentencepiece`/`espeak-ng`/`whisper-cli` + corpus hooks), 16 MiB fixed-heap **`lib/nlp/@bomb-bound`** proof, **7 `RuneOnly` examples** under `examples/nlp/` (no standalone `bin/rnlp` CLI), with `lib/unicode` + `lib/regex` additions 100% MLton/Poly/ML host-portable and `lib/nlp*` `RuneOnly`. |

---

## Status & Milestone DAG (`M0`–`M21`)

| Milestone | Phase | Scope | Depends on | State |
|---|---|---|---|---|
| **M0** | Plan | Promote owner-approved roadmap (`docs/plans/lib/nlp.md`, `D1`–`D10`) | Owner approval | Planned |
| **M1** | A | **Lower-layer refactor 1 (`lib/unicode`, host-portable):** add UAX #15 NFKC/NFKD (`Normalize`) + UAX #29 `WordBreak` & `SentenceBreak` (`tools/generate/unicode*`, Unicode 18.0.0 UCD `WordBreakProperty.txt`/`SentenceBreakProperty.txt`/`*Test.txt`), `make plans`, `libhosts.sml`, MLton + Poly/ML bootstrap check | M0 | Planned |
| **M2** | A | **Lower-layer refactor 2 (`lib/regex`, 6-host-portable):** add `PcreLite` dialect (`(?=...)`, `(?!...)`, fixed-width `(?<=...)`/`(?<!...)`, possessive `*+`/`++`/`?+`/`{m,n}+`, atomic `(?>...)`, inline flags `(?i:...)`/`(?m:...)`/`(?s:...)`, `\b`/`\B`, `\x`/`\u`, named captures `(?<name>...)`), ReDoS step-budget tests, `tiktoken`/Llama-3 regex verification, `libhosts.sml` | M1 | Planned |
| **M3** | B | **`lib/nlp` Foundation (`NlpError`, `NlpLimits`, `NlpSpan`, `NlpDoc`, `NlpTrie`):** `lib/nlp/{library.build,README.md}`, structured `SourcePos` errors, pre-allocation DoS caps, $O(\log n)$ UTF-8/scalar/UTF-16/line-col `OffsetMap`, immutable `NlpDoc.t`, Double-Array Trie (`DaTrie`), Aho-Corasick multi-pattern automaton, and linear-time SA-IS Suffix Array + LCP (`esaxx`-style) | M1 | Planned |
| **M4** | B | **Segmentation, Stopwords & Corpus Statistics (`NlpSegment`, `NlpStats`):** Punkt unsupervised sentence boundary detector over `WordBreak`/`SentenceBreak`, rule/whitespace/Unicode tokenizers, ~30-language demand-loaded stopwords, n-grams/skip-grams, TF-IDF vectorizers, BM25/BM25+, and PMI/NPMI/t-score/log-likelihood/$\chi^2$ collocations | M1, M3 | Planned |
| **M5** | B | **Subword Tokenizers Part 1 (`Tokenizer`, `BpeTokenizer`):** full HuggingFace `tokenizer.json` codec & pipeline (all Normalizers incl. NFKC/NFKD/`BertNormalizer`/`Precompiled`, all PreTokenizers incl. `ByteLevel`/`Metaspace`/`Split`/`Bert`, BPE/WordPiece/WordLevel, PostProcessors, Decoders, exact offset alignment, truncation/padding/overflow), legacy GPT-2 `vocab.json`+`merges.txt` & BERT `vocab.txt`, plus pure-SML **BPE & WordPiece corpus trainers** | M1, M2, M3 | Planned |
| **M6** | B | **Subword Tokenizers Part 2 (`SentencePiece`, `Tiktoken`):** lean pure-SML protobuf wire codec (`Leb128`/`BinaryFloat`) for SentencePiece `.model` (`ModelProto` read/write + Precompiled charmap), Unigram Viterbi lattice DP + N-best subword regularization + **Unigram EM Trainer** (seeded via `NlpTrie.SuffixArray`), and OpenAI `.tiktoken` loader + `r50k`/`p50k`/`cl100k`/`o200k`/Llama-3/Qwen-2 presets | M2, M3, M5 | Planned |
| **M7** | B | **Multi-Language Stemming & Lemmatization (`Stemmer`, `Lemmatizer`):** all **27+ official Snowball 2.2/3.0 stemmers** (exact `libstemmer0d` parity across Arabic, Armenian, Basque, Catalan, Danish, Dutch, English Porter2, Esperanto, Estonian, Finnish, French, German, Greek, Hindi, Hungarian, Indonesian, Irish, Italian, Lithuanian, Nepali, Norwegian, Portuguese, Romanian, Russian, Serbian, Spanish, Swedish, Tamil, Turkish, Yiddish) + Porter1, Lancaster, Lovins; rule/irregular English lemmatizer + WordNet/Morphy & Hunspell lemmatizer adapters | M1, M3 | Planned |
| **M8** | B | **Language Identification (`LangDetect`):** multi-script `Script` gating + demand-loaded ~70-language character trigram/quadgram & short-word profile table (`nlp_lang_data.sml`), Naive Bayes & rank-order scoring, short-text confidence calibration, mixed-language span segmentation, and custom profile trainer | M1, M3, M4 | Planned |
| **M9** | B | **Similarity, Phonetics, Pure-SML Hunspell & Spellchecking (`NlpSimilarity`, `Hunspell`, `Spellcheck`):** Levenshtein, OSA, Damerau-Levenshtein, Hamming, Jaro/Jaro-Winkler, LCS, cosine/Jaccard/Dice, Soundex, NYSIIS, Double Metaphone; **complete pure-SML Hunspell `.aff`/`.dic` engine** (`lib/encoding` charsets, `PFX`/`SFX`/cross-product/double-affix, `CIRCUMFIX`/`NEEDAFFIX`/`FORBIDDENWORD`/`KEEPCASE`, full compound flags/rules, `ICONV`/`OCONV`/`BREAK`/`IGNORE`/`REP`/`MAP`/`PHONE`, morphological analysis/generation, ranked suggestions); plus **SymSpell** & **BK-tree** | M1, M3 | Planned |
| **M10** | B | **Sequence Labeling — POS Tagging & NER (`NlpTag`):** UPOS-17 & PTB tagsets, BIO/BILOU/IOBES span codecs, trainable **Averaged Structured Perceptron**, **HMM Viterbi/Forward-Backward**, and **First-Order Linear-Chain CRF** (self-contained L-BFGS + L2 regularization, zero `lib/math` dep), gazetteer/rule entity matcher (`AhoCorasick` + `PcreLite`), and deterministic JSON/binary model serialization | M2, M3, M4 | Planned |
| **M11** | B | **Syntactic Parsing — Constituency & Dependency (`NlpParse`):** weighted **CKY** (with CNF binarization/debinarization) & **Earley** PCFG constituency parsers + MLE grammar induction; **arc-eager**, **arc-standard**, and **non-projective Swap** transition-based dependency parsers with averaged-perceptron static/dynamic oracle training | M3, M10 | Planned |
| **M12** | B | **Analytics, Corpus Codecs, Metrics, Pipeline & REPL (`NlpText`, `NlpCorpus`, `NlpEval`, `NlpPipeline`, `NlpRepl`):** RAKE, TextRank, LexRank (self-contained PageRank), Multinomial/Complement Naive Bayes & TF-IDF logistic classifiers, VADER-style sentiment analyzer; $O(1)$ streaming CoNLL-U v2, CoNLL-2003 BIO, PTB S-expr, JSONL/TSV, and WordNet dict codecs; BLEU (SacreBLEU), chrF/chrF++, ROUGE-1/2/L, WER/CER, P/R/F1, confusion matrix, Cohen's $\kappa$, UAS/LAS, Perplexity; composable `NlpPipeline`; and `NlpRepl` (`REPL_LIBS` + `tests/repl/library_nlp.{in,expected}`) | M4, M7, M8, M9, M10, M11 | Planned |
| **M13** | C | **`lib/nlp/speech` Part 1 — Acoustic DSP, Whisper Log-Mel, MFCC, Pitch, LPC & VAD (`SpeechError`, `SpeechFeature`, `SpeechVad`):** self-contained radix-2/Bluestein FFT/RFFT/STFT/ISTFT + Griffin-Lim over `lib/audio` & `lib/tensor`, Whisper-exact 80/128-bin Slaney log-Mel spectrograms, HTK/Slaney MFCC + $\Delta$/$\Delta\Delta$ + CMVN, YIN F0 pitch, Levinson-Durbin LPC/formants, and multi-feature VAD | M3 | Planned |
| **M14** | C | **`lib/nlp/speech` Part 2 — Phonetics, G2P, SSML 1.1 & Formant/Diphone TTS (`SpeechPhoneme`, `SpeechG2p`, `SpeechSsml`, `SpeechTts`):** IPA/ARPAbet/X-SAMPA inventory & converters, syllabification, CMUdict reader, NRL/Elovitz English LTS rules + ~500 irregular exceptions, spoken text normalizer, W3C SSML 1.1 parser over `lib/xml`, **Klatt (1980) cascade/parallel formant TTS**, **TD-PSOLA diphone TTS** -> `Audio.t`, and pluggable `TTS_BACKEND` registry | M3, M4, M13 | Planned |
| **M15** | C | **`lib/nlp/speech` Part 3 — Classical ASR & Subtitles (`SpeechAsr`, `SpeechTranscript`):** Sakoe-Chiba DTW recognizer, ARPA n-gram backoff LM (`.arpa`) reader & scorer, HMM-GMM Viterbi & token-passing beam decoder, CTC greedy & prefix beam search decoder with ARPA LM shallow fusion, SRT & WebVTT (`.vtt`) codecs, and forced alignment / WER-CER integration | M3, M12, M13 | Planned |
| **M16** | C | **`lib/nlp/speech` Part 4 — Pure-SML Whisper Inference & GGUF/Safetensors (`SpeechWhisper`):** pure-SML **GGUF v2/v3 & legacy GGML** reader (`F32`/`F16`/`Q8_0`/`Q4_0`/`Q4_1` dequantization) + `.safetensors` loader via `TensorSafetensors`; full pure-SML **Whisper Encoder-Decoder Transformer** over `lib/tensor` (`Blas.gemm`, Conv1D, GELU, LayerNorm, KV-cached multi-head self/cross attention, greedy/beam decoding, timestamp tokens, language detection) + pluggable `ASR_BACKEND` registry | M5, M13, M15 | Planned |
| **M17** | D | **Visualization (`lib/nlp/viz`) & Relational Bridge (`lib/nlp/rel`):** `NlpVizTheme`, `NlpVizParse` (`displaCy` dependency arcs, constituency trees), `NlpVizText` (NER/POS/subword highlights, BPE merge trees, confusion matrices), `NlpVizSpeech` (waveform + log-Mel + F0 + VAD + word/phoneme alignment tiers -> `Draw.scene`/`Svg`/`Image`/`VizFigure`); plus `NlpRel` bidirectional `Rel.t` bridges for tokens, CoNLL-U, NER, TF-IDF/BM25, LangDetect, Hunspell, and transcripts | M12, M15, M16 | Planned |
| **M18** | E | **Unit, QuickCheck, Benchmarks & 16 MiB Fixed-Heap Bomb Proof:** suites under `tests/lib/{unicode,regex,nlp,nlp-speech,nlp-viz,nlp-rel}/`, QuickCheck algebraic/round-trip/offset/Parseval invariants, `-O2 --count` benchmarks, and `tests/runner/nlp-bomb-bound.sml` (`lib/nlp/@bomb-bound`: 10+ adversarial bombs rejected + 100k-sentence CoNLL-U streaming inside 16 MiB heap) | M1–M17 | Planned |
| **M19** | E | **3-Tier Differential Conformance Runner (`bin/rune-external nlpconf`):** `tests/runner/nlpconf.sml` wired into `external-main.sml` & `Makefile` verifying offline normative KATs (`--no-oracle`), always-on live oracles (`libstemmer0d`, `libhunspell-1.7-0` + `hunspell-en-us`, `python3` `unicodedata`/`numpy`/`scipy`/`sklearn`), auto-detected optional tools (`tokenizers`/`tiktoken`/`sentencepiece`/`espeak-ng`/`whisper-cli`), and corpus hooks | M18 | Planned |
| **M20** | E | **7 Standalone `RuneOnly` Examples (`examples/nlp/`):** LLM tokenizers, multilingual stem/lang/Hunspell, spaCy/CoNLL-U/Rel pipeline, text-mining summarizer, SSML/Klatt TTS to WAV, speech DSP/ASR/Whisper + SRT/VTT, and `lib/nlp/viz` multi-panel gallery — wired into `ExampleProjects` | M17, M18 | Planned |
| **M21** | E | **`runedoc` SVG Galleries (`ARTIFACT_LIBS` += `nlp/viz`), Full Repo Wiring & Final Sign-Off:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,docchecks,libhosts,exampleprojects,external-main}.sml`, `quick.txt`, `make plans`, `make docs && make check-docs`, `bin/rune-test`, `make check-hosts HOSTS='mlton polyml'`, `lib/nlp/@bomb-bound`, and `bin/rune-external nlpconf` | M19, M20 | Planned |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D10"]
  M1["M1: lib/unicode (NFKC/NFKD, UAX #29 WordBreak & SentenceBreak, make plans)"]
  M2["M2: lib/regex (PcreLite dialect: lookaround, possessive, inline flags, word boundaries)"]
  M3["M3: lib/nlp core (NlpError, NlpLimits, NlpSpan, NlpDoc, NlpTrie/AhoCorasick/SA-IS)"]
  M4["M4: NlpSegment (Punkt, stopwords) & NlpStats (TF-IDF, BM25, collocations)"]
  M5["M5: Tokenizer & BpeTokenizer (HF tokenizer.json + BPE/WordPiece trainers)"]
  M6["M6: SentencePiece (.model protobuf, Viterbi, Unigram EM) & Tiktoken"]
  M7["M7: Stemmer (27+ Snowball + Porter/Lancaster/Lovins) & Lemmatizer"]
  M8["M8: LangDetect (70+ languages, script gating, n-gram profiles)"]
  M9["M9: NlpSimilarity, Hunspell (.aff/.dic pure SML), Spellcheck (SymSpell/BK-tree)"]
  M10["M10: NlpTag (Averaged Perceptron, HMM, CRF POS & NER + Gazetteer)"]
  M11["M11: NlpParse (CKY/Earley PCFG + Arc-Eager/Standard/Swap Dependency)"]
  M12["M12: NlpText, NlpCorpus, NlpEval, NlpPipeline & NlpRepl"]
  M13["M13: lib/nlp/speech DSP (FFT/STFT/Griffin-Lim, Whisper Log-Mel, MFCC, YIN, LPC, VAD)"]
  M14["M14: lib/nlp/speech G2P/SSML/TTS (IPA, CMUdict, NRL G2P, SSML 1.1, Klatt & PSOLA TTS)"]
  M15["M15: lib/nlp/speech Classical ASR (DTW, ARPA LM, HMM-GMM, CTC Beam) & SRT/VTT"]
  M16["M16: lib/nlp/speech Whisper (GGUF/Safetensors + Encoder-Decoder Transformer + Hooks)"]
  M17["M17: lib/nlp/viz (displaCy/NER/Speech figures) & lib/nlp/rel (Rel.t bridges)"]
  M18["M18: Unit, QuickCheck, Benchmarks & 16 MiB @bomb-bound"]
  M19["M19: bin/rune-external nlpconf (Offline KATs + libstemmer + libhunspell + Python/Optional)"]
  M20["M20: 7 Standalone RuneOnly Examples (examples/nlp/)"]
  M21["M21: runedoc ARTIFACT_LIBS Galleries, Repo Wiring, Cross-Host & Final Sign-Off"]

  M0 --> M1 --> M2
  M1 --> M3
  M3 --> M4
  M2 --> M5
  M3 --> M5 --> M6
  M2 --> M6
  M3 --> M7
  M4 --> M8
  M3 --> M9
  M2 --> M10
  M4 --> M10 --> M11
  M7 --> M12
  M8 --> M12
  M9 --> M12
  M11 --> M12
  M3 --> M13 --> M14
  M4 --> M14
  M12 --> M15
  M13 --> M15 --> M16
  M5 --> M16
  M12 --> M17
  M15 --> M17
  M16 --> M17
  M6 --> M18
  M14 --> M18
  M17 --> M18 --> M19 --> M21
  M18 --> M20 --> M21
```

---

## Dependency Graph & Package Hygiene

Every library is strictly acyclic, pure Standard ML '97, 7-bit ASCII source
files, zero `_prim`, and zero C FFI. The portability boundary is exact:
- **Host-portable (`MLton`, `Poly/ML`, `Rune`):** `lib/unicode` (`M1`, in
  `rune.build` and `libhosts.sml`) and `lib/regex` (`M2`, in `libhosts.sml`).
- **`RuneOnly` (excluded from `libhosts.sml`, `make test-lib-hosts`, and
  `make check-cross`):** `lib/nlp`, `lib/nlp/speech`, `lib/nlp/viz`,
  `lib/nlp/rel`, and `examples/nlp/*`.

```text
lib/nlp  (Area: Machine learning, NLP, and vision; RuneOnly — ZERO audio / tensor / math / graphics / relation / ffi deps)
  requires:
    collections unicode encoding binary checksum random
    regex json pretty source io compress
  end

lib/nlp/speech  (Area: Machine learning, NLP, and vision; RuneOnly — ZERO graphics / relation / ffi deps)
  requires:
    collections unicode binary random pretty source io xml
    audio math tensor tensor/io nlp
  end

lib/nlp/viz  (Area: Machine learning, NLP, and vision; RuneOnly; ARTIFACT_LIBS)
  requires:
    collections unicode color geom2d font image draw svg viz plot
    audio nlp nlp/speech
  end

lib/nlp/rel  (Area: Machine learning, NLP, and vision; RuneOnly)
  requires:
    collections unicode relation nlp nlp/speech
  end
```

```mermaid
flowchart TD
  unicode["lib/unicode (+M1: NFKC/NFKD, WordBreak, SentenceBreak) [Host-Portable]"]
  regex["lib/regex (+M2: PcreLite) [Host-Portable]"]
  base["lib/collections, binary, checksum, encoding, random, json, pretty, source, io, compress"]

  nlp["lib/nlp (24 demand-loaded modules, Pure SML, RuneOnly)"]
  audio["lib/audio, lib/math, lib/tensor, lib/tensor/io, lib/xml"]
  speech["lib/nlp/speech (10 demand-loaded modules, Pure SML, RuneOnly)"]
  draw["lib/draw, lib/viz, lib/plot, lib/font, lib/color, lib/svg, lib/image"]
  viz["lib/nlp/viz (4 demand-loaded modules, ARTIFACT_LIBS, RuneOnly)"]
  rel_lib["lib/relation"]
  rel["lib/nlp/rel (1 demand-loaded module, RuneOnly)"]

  future_search["Future: lib/search (CAP-A043)"]
  future_nn["Future: lib/nn (CAP-A056), lib/ml (CAP-A055)"]
  future_ffi["Future: lib/nlp/ffi (libwhisper/libespeak-ng via ASR/TTS hooks)"]

  unicode --> regex
  unicode & regex & base --> nlp
  nlp & audio --> speech
  nlp & speech & draw --> viz
  nlp & speech & rel_lib --> rel
  nlp -.-> future_search
  nlp -.-> future_nn
  speech -.-> future_ffi
```

Notice the strict demand-loading hygiene:
- Because every module inside `lib/nlp`, `lib/nlp/speech`, `lib/nlp/viz`, and
  `lib/nlp/rel` sits under `annotate "demand" in`, a downstream program calling
  only `Tiktoken.encode` or `Stemmer.stem` never compiles or links `Hunspell`,
  `NlpParse`, `NlpLangData`, `SpeechWhisper`, or any graphics code.
- Callers wanting WAV/FLAC file I/O compose `lib/nlp/speech` (`Audio.t`) cleanly
  with existing `lib/wav` and `lib/flac`; callers wanting PDF/PNG rendering
  compose `lib/nlp/viz` (`Draw.scene` / `Image.t`) with existing `lib/pdf/draw`
  and `lib/png`, avoiding unnecessary coupling in `library.build`.

---

## Lower-Layer Cross-Library Refactors (`M1` & `M2`)

### `M1`: `lib/unicode` Additions (Host-Portable, Unicode 18.0.0)

**Files touched:**
- `tools/generate/data/unicode-config.json`: add Unicode 18.0.0 SHA-256 entries
  for `ucd/auxiliary/WordBreakProperty.txt`, `ucd/auxiliary/WordBreakTest.txt`,
  `ucd/auxiliary/SentenceBreakProperty.txt`, and
  `ucd/auxiliary/SentenceBreakTest.txt`, plus `WB` and `SB` property value
  tables.
- `tools/generate/unicode-normal.sml` & `tools/generate/unicode.sml`: emit
  compatibility decomposition tables (`compatDecomposition`, `nfkcQuickCheck`)
  into `lib/unicode/normalize_data.sml`, and emit compact range tables
  `lib/unicode/word_break_data.sml` and `lib/unicode/sentence_break_data.sml`.
- `lib/unicode/normalize_sig.sml` & `lib/unicode/normalize.sml`: add `nfkd`,
  `nfkc`, `nfkdList`, `nfkcList`, `quickCheckNFKC`, `quickCheckNFKCList`,
  `isNFKC`, `isNFKCList` (zero breaking changes to existing NFC/NFD APIs; ASCII
  fast-path costs zero table load).
- `lib/unicode/word_break_sig.sml`, `lib/unicode/word_break.sml`,
  `lib/unicode/sentence_break_sig.sml`, `lib/unicode/sentence_break.sml`, and
  `lib/unicode/library.build`: export `signature WORD_BREAK`,
  `structure WordBreak`, `signature SENTENCE_BREAK`, `structure SentenceBreak`.
- `tests/lib/unicode/`: add `word_break.sml`, `sentence_break.sml`, extend
  `normalize.sml` & `normalize_props.sml` to check all 5 columns of
  `NormalizationTest.txt` (NFC, NFD, NFKC, NFKD) and full UCD 18.0.0
  `WordBreakTest.txt` and `SentenceBreakTest.txt`; register in
  `tests/runner/libhosts.sml`.
- Run `make plans` and commit updated `rune.plan`, `runeopt.plan`,
  `runeisa.plan`, `runeffi.plan`, and `runedoc.plan`; verify
  `make check-hosts HOSTS='mlton polyml'`.

```sml
(* Additions to lib/unicode/normalize_sig.sml *)
val nfkd : string -> string
val nfkc : string -> string
val nfkdList : int list -> int list
val nfkcList : int list -> int list
val quickCheckNFKC : string -> answer
val quickCheckNFKCList : int list -> answer
val isNFKC : string -> bool
val isNFKCList : int list -> bool

(* New lib/unicode/word_break_sig.sml (Area: Text and terminals) *)
signature WORD_BREAK =
sig
  val version : string
  datatype property =
      Other | CR | LF | Newline | Extend | ZWJ | Regional_Indicator
    | Format | Katakana | Hebrew_Letter | ALetter | Single_Quote
    | Double_Quote | MidNumLet | MidLetter | MidNum | Numeric
    | ExtendNumLet | WSegSpace
  val property : int -> property
  val next : string * int -> int
  val boundaries : string -> int list
  val segments : string -> string list
  val words : string -> (int * int * string) list
end

(* New lib/unicode/sentence_break_sig.sml (Area: Text and terminals) *)
signature SENTENCE_BREAK =
sig
  val version : string
  datatype property =
      Other | CR | LF | Extend | Sep | Format | Sp | Lower | Upper
    | OLetter | Numeric | ATerm | SContinue | STerm | Close
  val property : int -> property
  val next : string * int -> int
  val boundaries : string -> int list
  val sentences : string -> (int * int * string) list
end
```

### `M2`: `lib/regex` Additions (`PcreLite`, 6-Host-Portable)

**Files touched:** `lib/regex/{regex_sig.sml,regex_ast.sml,regex_class.sml,regex_vm.sml,regex.sml}`
and `tests/lib/regex/{suite.sml,props.sml}`. Zero `rune.plan` churn (`lib/regex`
is not in `rune.build`, and stays 100% 6-host-portable in `libhosts.sml`).

- Add `PcreLite` constructor to `Regex.dialect`:
  - Unanchored by default; supports `^`/`$`, `\A`/`\z`/`\Z`, Unicode word
    boundaries `\b`/`\B` (letter, number, or `_`).
  - Character classes & escapes: Unicode `\p{L}`/`\p{Lu}`..`\p{Cn}`/`\P{...}`
    (already supported), `\d`/`\D`, `\s`/`\S`, `\w`/`\W`, `\r`/`\n`/`\t`/`\v`/`\f`,
    `\xNN`, `\uNNNN`, `\u{H...}`.
  - Quantifiers: greedy (`*`, `+`, `?`, `{m,n}`), reluctant (`*?`, `+?`, `??`,
    `{m,n}?`), **possessive (`*+`, `++`, `?+`, `{m,n}+`)**, and **atomic
    groups `(?>...)`**.
  - **Inline flag groups:** `(?i:...)`, `(?m:...)`, `(?s:...)`, `(?x:...)`,
    `(?-i:...)` (scoping case-insensitivity inside sub-expressions, as required
    by OpenAI `cl100k_base` `(?i:'s|'t|'re|'ve|'m|'ll|'d)`).
  - **Assertions:** positive/negative lookahead `(?=...)`, `(?!...)`, and
    fixed-width positive/negative lookbehind `(?<=...)`, `(?<!...)` (rejecting
    variable-width lookbehind with a clear `PCRE-REGEX` compile error).
  - **Named captures:** `(?<name>...)` and `(?P<name>...)`, exposed via
    `val groupNames : regex -> (string * int) list`.
- **Execution safety:** Backreference-free, lookaround-free, possessive-free
  `PcreLite` patterns run on the existing $O(nm)$ ReDoS-immune Thompson/Pike
  NFA; patterns containing lookarounds, atomic/possessive constructs, or
  backreferences execute on the existing memoized step-bounded VM (`maxSteps`
  default `1,000,000`), raising `RegexError {code = "PCRE-STEPS", ...}` on
  budget exhaustion.

```sml
(* Additions to lib/regex/regex_sig.sml *)
datatype dialect =
    Xsd1_1 | XPath3_1 | IRegexp | IRegexpSearch | PcreLite

val groupNames : regex -> (string * int) list
val findFrom : regex * string * int -> match_result option
```

---

## Detailed Library Design & Public SML '97 Architecture

### 1. `lib/nlp` Module Inventory (24 Sealed Demand-Loaded Modules)

| # | Structure | Signature | Consolidated External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `NlpError` | `NLP_ERROR` | HF/spaCy/Hunspell errors | Structured diagnostic categories (`Syntax`, `Utf8`, `Format`, `Vocab`, `Regex`, `Affix`, `Model`, `LimitExceeded`, `Convergence`, `Unsupported`) + `SourcePos.t option`. |
| 2 | `NlpLimits` | `NLP_LIMITS` | Security/DoS bounds | Pre-allocation & search caps (`maxInputBytes`, `maxTokens`, `maxVocabSize`, `maxMerges`, `maxAffixRules`, `maxCompoundDepth`, `maxSuggestions`, `maxChartLen`, `maxBeamWidth`, `maxDecompressedBytes`). |
| 3 | `NlpSpan` | `NLP_SPAN` | HF offsets / spaCy spans | Lossless 0-based UTF-8 byte spans `{startByte, endByte}` + $O(\log n)$ `OffsetMap` converting byte $\leftrightarrow$ Unicode scalar $\leftrightarrow$ UTF-16 code unit $\leftrightarrow$ `SourcePos` `(line, col)`. |
| 4 | `NlpDoc` | `NLP_DOC` | `spaCy.Doc`, `NLTK` trees | Canonical immutable document container: raw UTF-8 text, dense token vector (`form`, `span`, `lemma`, `upos`, `xpos`, `feats`, `head`, `deprel`, `spaceAfter`), sentences, NER spans, constituency trees, language tag, metadata. |
| 5 | `NlpTrie` | `NLP_TRIE` | `esaxx-rs`, `daachorse`, `cedar`, `aho-corasick` | Compressed **Double-Array Trie** (`DaTrie`, exact/prefix/common-prefix search, binary serialize), **Aho-Corasick** multi-pattern automaton (leftmost-longest & overlapping), and linear-time **SA-IS Suffix Array** + Kasai LCP (`SuffixArray`). |
| 6 | `NlpSegment` | `NLP_SEGMENT` | `NLTK.punkt`, `r-cran-tokenizers`, `stopwords` | UAX #29 word/sentence wrappers, **Punkt** unsupervised abbreviation/collocation sentence boundary detector (with trainable parameters + built-in English defaults), rule/regex tokenizers, ~30-language stopwords. |
| 7 | `NlpStats` | `NLP_STATS` | `scikit-learn` `TfidfVectorizer`, `NLTK.collocations`, `rank_bm25` | Word & character n-grams/skip-grams, vocabulary builder (`minDf`/`maxDf`/`maxFeatures`), sparse CSR TF-IDF (`sublinearTf`, `smoothIdf`, L1/L2), Okapi BM25 / BM25+, collocation scoring (PMI, NPMI, t-score, $G^2$ log-likelihood, $\chi^2$). |
| 8 | `Tokenizer` | `TOKENIZER` | Rust/HF `tokenizers` | Complete HuggingFace `tokenizer.json` pipeline codec & execution engine: all Normalizers (`NFC`/`NFD`/`NFKC`/`NFKD`/`Lowercase`/`Strip`/`StripAccents`/`Replace`/`Bert`/`Precompiled`/`ByteLevel`/`Prepend`/`Sequence`), PreTokenizers (`ByteLevel`/`Metaspace`/`Whitespace`/`Punctuation`/`Digits`/`Bert`/`Split`/`UnicodeScripts`/`Sequence`), Models (`BPE`/`WordPiece`/`Unigram`/`WordLevel`), PostProcessors (`Template`/`Bert`/`Roberta`/`ByteLevel`), Decoders (`ByteLevel`/`BPE`/`WordPiece`/`Metaspace`/`ByteFallback`/`CTC`/`Fuse`/`Strip`/`Replace`), offset maps, truncation, padding, overflow. |
| 9 | `BpeTokenizer` | `BPE_TOKENIZER` | `tokenizers::models::{bpe,wordpiece}`, GPT-2/BERT | Direct BPE (priority-queue merge engine, byte-level bijection, byte fallback, dropout), WordPiece (greedy longest-match `##`), legacy GPT-2 `vocab.json`+`merges.txt` & BERT `vocab.txt` loaders, and pure-SML **BPE & WordPiece corpus trainers**. |
| 10 | `SentencePiece` | `SENTENCE_PIECE` | Google `sentencepiece` (`.model`) | Lean pure-SML protobuf wire codec (`Leb128`/`BinaryFloat`) reading & writing `ModelProto` (`Unigram`/`BPE`/`Char`/`Word`), Precompiled double-array normalizer charmap, **Unigram Viterbi lattice DP**, N-best / $\alpha$-temperature subword regularization sampling, and **Unigram EM Trainer** (seeded via `NlpTrie.SuffixArray`). |
| 11 | `Tiktoken` | `TIKTOKEN` | OpenAI `tiktoken` | OpenAI `.tiktoken` base64 rank-file reader/writer, special-token handling, byte-level BPE encoder/decoder with built-in `PcreLite` split presets for `r50k_base`, `p50k_base`, `p50k_edit`, `cl100k_base`, `o200k_base`, Llama-3, and Qwen-2. |
| 12 | `Stemmer` | `STEMMER` | `libstemmer0d`, `r-cran-snowballc`, `go-porterstemmer` | Exact pure-SML **Snowball 2.2/3.0** stemmers for all **27+ official languages** (Arabic, Armenian, Basque, Catalan, Danish, Dutch, English Porter2, Esperanto, Estonian, Finnish, French, German, Greek, Hindi, Hungarian, Indonesian, Irish, Italian, Lithuanian, Nepali, Norwegian, Portuguese, Romanian, Russian, Serbian, Spanish, Swedish, Tamil, Turkish, Yiddish) plus Porter1, Lancaster, and Lovins. |
| 13 | `Lemmatizer` | `LEMMATIZER` | `NLTK.WordNetLemmatizer`, `spaCy.Lemmatizer` | Rule + ~200-entry irregular English lemmatizer (POS-aware), WordNet Morphy suffix-detachment lemmatizer (over `NlpCorpus.WordNet`), and Hunspell morphological stem/lemma adapter. |
| 14 | `LangDetect` | `LANG_DETECT` | `whatlanggo`, `lingua`, `cld2` | Unicode `Script` gating + demand-loaded ~70-language trigram/quadgram/short-word profiles (`nlp_lang_data.sml`), Naive Bayes + rank-order scoring, calibrated confidence, short-text handling, mixed-language chunking, and user profile training. |
| 15 | `NlpSimilarity` | `NLP_SIMILARITY` | `rapidfuzz`, `jellyfish`, `textdistance` | Levenshtein, OSA, true Damerau-Levenshtein (with full edit ops/alignment), Hamming, Jaro & Jaro-Winkler, LCS, cosine/Jaccard/Sorensen-Dice n-gram similarity, Soundex, NYSIIS, Metaphone, and Double Metaphone. |
| 16 | `Hunspell` | `HUNSPELL` | `libhunspell`, `python3-hunspell`, `r-cran-hunspell`, `morfologik` | **Complete pure-SML Hunspell `.aff`/`.dic` engine**: `SET` (`lib/encoding`), `FLAG` (`ascii`/`long`/`num`/`UTF-8`), `PFX`/`SFX` + cross-product + double affix, `CIRCUMFIX`/`NEEDAFFIX`/`FORBIDDENWORD`/`KEEPCASE`/`ONLYINCOMPOUND`, full compound word validation (`COMPOUNDFLAG`/`BEGIN`/`MIDDLE`/`END`/`COMPOUNDRULE`/`MIN`/`CHECKCOMPOUND*`), `ICONV`/`OCONV`/`BREAK`/`IGNORE`, `TRY`/`KEY`/`REP`/`MAP`/`PHONE`/`NOSUGGEST` ranked suggestions, and `stem`/`analyze`/`generate` morphological APIs. |
| 17 | `Spellcheck` | `SPELLCHECK` | `SymSpell`, `BK-tree`, `pyenchant` | Unified spellchecking facade composing `Hunspell`, **SymSpell** ($O(1)$ symmetric-delete lookup with frequency ranking), **BK-tree** edit-distance index, custom user dictionaries, and document-level span spellchecking. |
| 18 | `NlpTag` | `NLP_TAG` | `spaCy` tagger/NER, `OpenNLP` MaxEnt/Perceptron, `CRFsuite` | UPOS-17 & PTB tagsets, BIO/BILOU/IOBES codecs, trainable **Averaged Structured Perceptron**, **HMM** (Viterbi/Forward-Backward), and **First-Order Linear-Chain CRF** (self-contained L-BFGS + L2), gazetteer/regex entity matcher (`AhoCorasick` + `PcreLite`), and deterministic JSON/binary model I/O. |
| 19 | `NlpParse` | `NLP_PARSE` | `NLTK` CKY/Earley, `spaCy`/`MaltParser` transition parser | Weighted **CKY** (with CNF binarization/debinarization) & **Earley** PCFG constituency parsers + treebank grammar induction; **arc-eager**, **arc-standard**, and **Swap** non-projective transition dependency parsers with averaged-perceptron static/dynamic oracle training. |
| 20 | `NlpText` | `NLP_TEXT` | `RAKE`, `TextRank`, `LexRank`, `VADER`, `sklearn.NaiveBayes` | Keyword extraction & extractive summarization (**RAKE**, **TextRank**, **LexRank** via self-contained PageRank), Multinomial/Complement Naive Bayes & TF-IDF L2-logistic text classifiers, and **VADER-style** lexicon + booster/negation/punctuation sentiment analysis. |
| 21 | `NlpCorpus` | `NLP_CORPUS` | `conllu`, `PTB`, `WordNet` | $O(1)$-memory streaming **CoNLL-U v2** (Universal Dependencies incl. multiword tokens `1-2` & empty nodes `1.1`), **CoNLL-2003 BIO**, **Penn Treebank S-expr**, **JSONL/TSV**, and **WordNet** (`data.*`/`index.*`/`*.exc`) synset/hypernym/hyponym readers. |
| 22 | `NlpEval` | `NLP_EVAL` | `sacrebleu`, `rouge-score`, `jiwer`, `seqeval` | Normative BLEU (SacreBLEU smoothing), chrF/chrF++, ROUGE-1/2/L, WER/CER with edit alignment, token/span/macro/micro P/R/F1, confusion matrix, Cohen's $\kappa$, UAS/LAS, and perplexity. |
| 23 | `NlpPipeline` | `NLP_PIPELINE` | `spaCy.Language` pipe | Composable pure functional `NlpDoc.t` pipeline builder chaining segmentation, language detection, lemmatization, POS/NER tagging, and dependency parsing. |
| 24 | `NlpRepl` | `NLP_REPL` | `ChemRepl` / `TensorRepl` | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for `NlpDoc`, tokenizations, parses, and evaluation reports (`REPL_LIBS`). |

All 24 `lib/nlp` structures/signatures, 10 `lib/nlp/speech` structures/signatures,
4 `lib/nlp/viz` structures/signatures, 1 `lib/nlp/rel` structure/signature, and
2 new `lib/unicode` structures/signatures (**41 modules / 82 symbols total**)
were verified collision-free against all 2,338 existing Rune exports.

### 2. `lib/nlp/speech` Module Inventory (10 Sealed Demand-Loaded Modules)

| # | Structure | Signature | External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `SpeechError` | `SPEECH_ERROR` | Audio/ASR/TTS errors | Structured speech errors (`AudioFormat`, `ModelFormat`, `Quantization`, `SsmlSyntax`, `Phoneme`, `Decode`, `LimitExceeded`, `BackendError`) + speech bomb limits. |
| 2 | `SpeechFeature` | `SPEECH_FEATURE` | `librosa`, `torchaudio`, `whisper.audio`, `kaldi` | Radix-2/Bluestein FFT/RFFT, STFT/ISTFT + Griffin-Lim phase reconstruction, Hann/Hamming/Blackman/POV windows, **Whisper-exact 80/128-bin Slaney log-Mel spectrograms**, HTK/Slaney Mel filterbanks, MFCC + lifter + $\Delta$/$\Delta\Delta$ + CMVN, YIN & autocorrelation F0 pitch, Levinson-Durbin LPC & formant estimation over `Audio.t` & `Tensor.t`. |
| 3 | `SpeechVad` | `SPEECH_VAD` | `webrtcvad`, `silero-vad` (classical) | Energy, zero-crossing rate, spectral flatness, and adaptive noise-floor Voice Activity Detection with onset/hangover hysteresis returning timestamped speech segments & frame masks. |
| 4 | `SpeechPhoneme` | `SPEECH_PHONEME` | `epitran`, `panphon`, `espeak` phoneme tables | Full IPA, ARPAbet, and X-SAMPA phoneme inventories, articulatory distinctive feature vectors, lossless bidirectional IPA $\leftrightarrow$ ARPAbet $\leftrightarrow$ X-SAMPA conversion, Maximal-Onset syllabification, and lexical stress markers. |
| 5 | `SpeechG2p` | `SPEECH_G2P` | `cmudict`, `g2p_en`, `espeak-ng` LTS | CMU Pronouncing Dictionary (`cmudict`) reader, embedded NRL/Elovitz English letter-to-sound rules + ~500 irregular exceptions, multilingual rule G2P framework, and spoken-form text normalization (cardinals, ordinals, years, times, currency, decimals, abbreviations). |
| 6 | `SpeechSsml` | `SPEECH_SSML` | W3C SSML 1.1 | Strict/lenient W3C SSML 1.1 parser & AST over `lib/xml` (`<speak>`, `<p>`, `<s>`, `<break>`, `<prosody rate/pitch/volume>`, `<emphasis>`, `<say-as>`, `<phoneme alphabet="ipa|x-sampa">`, `<sub>`, `<voice>`). |
| 7 | `SpeechTts` | `SPEECH_TTS` | `eSpeak-NG`, Klatt 1980, MBROLA/PSOLA | Pure-SML **Klatt (1980) cascade/parallel formant synthesizer** (LF/Rosenberg glottal pulse, aspiration, frication, 5–6 formant resonators, nasal pole/zero, coarticulation trajectories, F0 declination & duration prosody -> `Audio.t`), **TD-PSOLA diphone concatenative synthesizer**, text/SSML/IPA entry points, and pluggable **`TTS_BACKEND`** registry. |
| 8 | `SpeechAsr` | `SPEECH_ASR` | `PocketSphinx`, `Kaldi`, `KenLM`, `pyctcdecode` | Sakoe-Chiba banded **DTW** isolated-word recognizer, **ARPA n-gram backoff language model** (`.arpa`) reader & scorer, **HMM-GMM** acoustic model Viterbi & token-passing beam decoder, and **CTC greedy & prefix beam search decoder** with ARPA LM shallow fusion. |
| 9 | `SpeechWhisper` | `SPEECH_WHISPER` | OpenAI `whisper`, `whisper.cpp` (GGUF) | Pure-SML **GGUF v2/v3 & legacy GGML** binary reader (`F32`/`F16`/`Q8_0`/`Q4_0`/`Q4_1` dequantization) + `.safetensors` loader (`TensorSafetensors`); complete pure-SML **Whisper Encoder-Decoder Transformer** over `lib/tensor` (Conv1D, GELU, LayerNorm, KV-cached multi-head self/cross attention, greedy/beam decoding, timestamp tokens, language detection); plus pluggable **`ASR_BACKEND`** registry (`registerBackend`/`withBackend`). |
| 10 | `SpeechTranscript` | `SPEECH_TRANSCRIPT` | `srt`, `webvtt`, `whisper` JSON | Timed transcript model (segments, word timestamps, speaker labels, confidence), **SubRip (`.srt`)** and **WebVTT (`.vtt`)** readers & writers, JSON export, forced-alignment helpers, and WER/CER evaluation via `NlpEval`. |

### 3. `lib/nlp/viz` Module Inventory (4 Sealed Demand-Loaded Modules, `ARTIFACT_LIBS`)

| # | Structure | Signature | External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `NlpVizTheme` | `NLP_VIZ_THEME` | `displaCy` themes, Praat styles | Publication Light/Dark/Monochrome/Colorblind-safe palettes for UPOS tags, NER entity types, BPE merges, and spectrogram colormaps (`ColorPalette`). |
| 2 | `NlpVizParse` | `NLP_VIZ_PARSE` | `spaCy displaCy` (`style="dep"`), `NLTK.Tree` | Curved labeled dependency parse arc diagrams (`NlpDoc.t` / CoNLL-U) with UPOS/morph badges, and hierarchical constituency parse trees -> `Draw.scene` / `Svg.document` / `Image.t` / `VizFigure.panel`. |
| 3 | `NlpVizText` | `NLP_VIZ_TEXT` | `spaCy displaCy` (`style="ent"`), `tiktokenizer` | Color-coded multi-line NER entity span highlights, subword token boundary strips (showing BPE/WordPiece/Unigram token colors & IDs), BPE merge dendrograms, and classification confusion matrix heatmaps. |
| 4 | `NlpVizSpeech` | `NLP_VIZ_SPEECH` | `Praat` TextGrid, `librosa.display` | Synchronized multi-tier speech figures: audio waveform, dB log-Mel / STFT spectrogram heatmap, overlaid YIN F0 pitch contour, shaded VAD regions, and Praat-style word & IPA phoneme time-aligned annotation tiers. |

### 4. `lib/nlp/rel` Module Inventory (1 Sealed Demand-Loaded Module)

| # | Structure | Signature | External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `NlpRel` | `NLP_REL` | `tidytext`, `spacy` -> DataFrame, `polars` NLP | Bidirectional columnar `Rel.t` bridges (`lib/relation`): `tokensToRel`/`relToDoc`, `conlluToRel`/`relToConllu`, `entitiesToRel`, `tfidfToRel`, `ngramsToRel`, `langDetectToRel`, `hunspellToRel`, and `transcriptToRel` with typed `RelCol` witnesses for relational joins, grouping, and SQLite export. |

---

## Core SML '97 Signature Contracts (Excerpts)

All 39 `lib/nlp*` signatures (and the `lib/unicode`/`lib/regex` additions) follow
`docs/doc-comments.md` (100% 7-bit ASCII, `Area: Machine learning, NLP, and vision`,
doc comments with usage heads and executable `Example:` claims on every member).

### 1. `NlpSpan` & `NlpDoc` (`lib/nlp`)

```sml
signature NLP_SPAN =
sig
  type byte_span = {startByte : int, endByte : int}
  type char_span = {startChar : int, endChar : int}
  type offset_map

  val buildOffsetMap : string -> offset_map
  val slice : string * byte_span -> string
  val byteToChar : offset_map * int -> int
  val charToByte : offset_map * int -> int
  val byteToUtf16 : offset_map * int -> int
  val byteToLineCol : offset_map * int -> {line : int, col : int}
  val byteSpanToCharSpan : offset_map * byte_span -> char_span
end

signature NLP_DOC =
sig
  type token = {
    id : int,
    form : string,
    span : NlpSpan.byte_span,
    lemma : string option,
    upos : string option,
    xpos : string option,
    feats : (string * string) list,
    head : int option,        (* 0 = ROOT, 1..N = 1-based sentence token id *)
    deprel : string option,
    spaceAfter : bool
  }

  type entity = {
    label : string,
    startToken : int,         (* inclusive token index *)
    endToken : int,           (* exclusive token index *)
    span : NlpSpan.byte_span,
    score : real
  }

  type sentence = {
    startToken : int,
    endToken : int,
    span : NlpSpan.byte_span
  }

  type t

  val empty : string -> t
  val fromTokens : {text : string, tokens : token vector, sentences : sentence vector} -> t
  val text : t -> string
  val tokens : t -> token vector
  val sentences : t -> sentence vector
  val entities : t -> entity vector
  val language : t -> string option
  val withTokens : token vector -> t -> t
  val withEntities : entity vector -> t -> t
  val withLanguage : string -> t -> t
  val sentenceTokens : t * int -> token vector
end
```

### 2. `Tokenizer`, `BpeTokenizer`, `SentencePiece` & `Tiktoken` (`lib/nlp`)

```sml
signature TOKENIZER =
sig
  type t

  datatype truncation_strategy = LongestFirst | OnlyFirst | OnlySecond
  datatype pad_direction = PadRight | PadLeft

  type encoding = {
    ids : int vector,
    tokens : string vector,
    typeIds : int vector,
    attentionMask : int vector,
    specialTokensMask : int vector,
    offsets : NlpSpan.byte_span vector,
    wordIds : int option vector,
    overflowing : encoding list
  }

  type encode_options = {
    addSpecialTokens : bool,
    truncation : {maxLength : int, stride : int, strategy : truncation_strategy} option,
    padding : {length : int option, padToMultipleOf : int option,
               direction : pad_direction, padId : int, padToken : string} option
  }

  val defaultEncodeOptions : encode_options
  val fromJsonString : NlpLimits.t -> string -> t
  val fromJsonFile : NlpLimits.t -> string -> t
  val toJsonString : t -> string
  val vocabSize : t -> int
  val tokenToId : t * string -> int option
  val idToToken : t * int -> string option
  val encode : t * encode_options -> string -> encoding
  val encodePair : t * encode_options -> string * string -> encoding
  val encodeBatch : t * encode_options -> string list -> encoding list
  val decode : t * {skipSpecialTokens : bool} -> int vector -> string
end

signature SENTENCE_PIECE =
sig
  type t
  datatype model_type = Unigram | Bpe | Word | Char

  val fromModelBytes : NlpLimits.t -> Word8Vector.vector -> t
  val fromModelFile : NlpLimits.t -> string -> t
  val toModelBytes : t -> Word8Vector.vector
  val modelType : t -> model_type
  val vocabSize : t -> int
  val encodeIds : t -> string -> int vector
  val encodePieces : t -> string -> string vector
  val encodeSample : t -> {nbestSize : int, alpha : real, seed : Word64.word} -> string -> int vector
  val decodeIds : t -> int vector -> string
  val toTokenizer : t -> Tokenizer.t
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

signature TIKTOKEN =
sig
  type t
  datatype preset = R50kBase | P50kBase | P50kEdit | Cl100kBase | O200kBase | Llama3 | Qwen2

  val presetPattern : preset -> string
  val fromRankString : {limits : NlpLimits.t, pattern : string, specialTokens : (string * int) list} -> string -> t
  val fromPresetFile : {limits : NlpLimits.t, preset : preset, path : string} -> t
  val encode : t -> string -> int vector
  val encodeOrdinary : t -> string -> int vector
  val encodeWithOffsets : t -> string -> (int * NlpSpan.byte_span) vector
  val decode : t -> int vector -> string
  val decodeBytes : t -> int vector -> Word8Vector.vector
end
```

### 3. `Stemmer`, `LangDetect`, `Hunspell` & `Spellcheck` (`lib/nlp`)

```sml
signature STEMMER =
sig
  datatype language =
      Arabic | Armenian | Basque | Catalan | Danish | Dutch
    | English | Esperanto | Estonian | Finnish | French | German
    | Greek | Hindi | Hungarian | Indonesian | Irish | Italian
    | Lithuanian | Nepali | Norwegian | Portuguese | Romanian
    | Russian | Serbian | Spanish | Swedish | Tamil | Turkish | Yiddish
    | Porter1 | Lancaster | Lovins

  val fromBcp47 : string -> language option
  val allLanguages : language list
  val stem : language -> string -> string
  val stemWords : language -> string list -> string list
end

signature LANG_DETECT =
sig
  type prediction = {
    iso639_1 : string,
    iso639_3 : string,
    script : string,
    confidence : real,
    reliable : bool
  }
  type detector

  val defaultDetector : detector
  val withAllowList : string list -> detector -> detector
  val detect : detector -> string -> prediction option
  val detectTopK : detector -> int -> string -> prediction list
  val detectSegments : detector -> {windowChars : int} -> string -> (NlpSpan.byte_span * prediction) list
  val trainProfile : {iso639_1 : string, iso639_3 : string, script : string} -> string list -> detector -> detector
end

signature HUNSPELL =
sig
  type dict
  type morph_analysis = {
    stem : string,
    prefixes : string list,
    suffixes : string list,
    fields : (string * string) list
  }

  val loadStrings : {limits : NlpLimits.t, aff : string, dic : string} -> dict
  val loadFiles : {limits : NlpLimits.t, affPath : string, dicPath : string} -> dict
  val addWord : dict * string -> dict
  val addWordWithAffix : dict * string * string -> dict
  val check : dict -> string -> bool
  val suggest : dict -> {maxSuggestions : int} -> string -> string list
  val stem : dict -> string -> string list
  val analyze : dict -> string -> morph_analysis list
  val generate : dict -> string * string -> string list
end
```

### 4. `NlpTag`, `NlpParse`, `NlpCorpus` & `NlpEval` (`lib/nlp`)

```sml
signature NLP_TAG =
sig
  datatype scheme = BIO | BILOU | IOBES
  type perceptron_model
  type hmm_model
  type crf_model

  val trainPerceptron : {epochs : int, seed : Word64.word} -> (string vector * string vector) list -> perceptron_model
  val tagPerceptron : perceptron_model -> string vector -> string vector
  val trainHmm : {smoothing : real} -> (string vector * string vector) list -> hmm_model
  val tagHmm : hmm_model -> string vector -> string vector
  val trainCrf : {l2 : real, maxIter : int} -> (string vector * string vector) list -> crf_model
  val tagCrf : crf_model -> string vector -> string vector
  val decodeEntities : scheme -> string vector -> {label : string, startToken : int, endToken : int} list
  val encodeEntities : scheme -> int -> {label : string, startToken : int, endToken : int} list -> string vector
  val savePerceptronJson : perceptron_model -> string
  val loadPerceptronJson : NlpLimits.t -> string -> perceptron_model
  val saveCrfJson : crf_model -> string
  val loadCrfJson : NlpLimits.t -> string -> crf_model
end

signature NLP_PARSE =
sig
  datatype tree = Leaf of string * string | Node of string * tree list
  type pcfg
  type dep_model
  datatype transition_system = ArcStandard | ArcEager | ArcHybrid | Swap

  val inducePcfg : tree list -> pcfg
  val parseCky : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option
  val parseEarley : NlpLimits.t -> pcfg -> (string * string) vector -> (tree * real) option
  val trainDepParser : {system : transition_system, epochs : int, seed : Word64.word} -> NlpDoc.t list -> dep_model
  val parseDep : dep_model -> NlpDoc.t -> NlpDoc.t
  val treeToSexpr : tree -> string
  val treeFromSexpr : NlpLimits.t -> string -> tree
end
```

### 5. `SpeechFeature`, `SpeechTts`, `SpeechAsr` & `SpeechWhisper` (`lib/nlp/speech`)

```sml
signature SPEECH_FEATURE =
sig
  datatype window_kind = Hann | Hamming | Blackman | Povey | Rect
  datatype mel_scale = Slaney | Htk

  val fft : TensorDtype.complex128 Tensor.t -> TensorDtype.complex128 Tensor.t
  val ifft : TensorDtype.complex128 Tensor.t -> TensorDtype.complex128 Tensor.t
  val rfft : real Tensor.t -> TensorDtype.complex128 Tensor.t
  val irfft : int -> TensorDtype.complex128 Tensor.t -> real Tensor.t
  val stft : {nFft : int, hopLength : int, winLength : int, window : window_kind, center : bool}
             -> Audio.t -> TensorDtype.complex128 Tensor.t
  val istft : {hopLength : int, winLength : int, window : window_kind, sampleRate : int, center : bool}
              -> TensorDtype.complex128 Tensor.t -> Audio.t
  val griffinLim : {nIter : int, hopLength : int, winLength : int, window : window_kind,
                    sampleRate : int, seed : Word64.word} -> real Tensor.t -> Audio.t
  val whisperLogMel : {nMels : int} -> Audio.t -> Real32.real Tensor.t
  val mfcc : {nMels : int, nMfcc : int, nFft : int, hopLength : int, scale : mel_scale,
              lifter : real, deltas : bool, cmvn : bool} -> Audio.t -> real Tensor.t
  val pitchYin : {frameLength : int, hopLength : int, fmin : real, fmax : real, threshold : real}
                 -> Audio.t -> {f0Hz : real vector, voiced : bool vector}
  val lpc : {order : int} -> real vector -> {coeffs : real vector, gain : real}
end

signature SPEECH_TTS =
sig
  type voice_params = {
    sampleRate : int,
    basePitchHz : real,
    speakingRate : real,      (* 1.0 = normal *)
    pitchRange : real,
    breathiness : real,
    roughness : real
  }

  type tts_backend = {
    name : string,
    synthesize : voice_params -> string -> Audio.t option
  }

  val defaultVoice : voice_params
  val synthesizeKlattPhonemes : voice_params -> SpeechPhoneme.phoneme list -> Audio.t
  val synthesizeText : voice_params -> string -> Audio.t
  val synthesizeSsml : voice_params -> SpeechSsml.document -> Audio.t
  val registerBackend : tts_backend -> unit
  val withBackend : tts_backend -> (unit -> 'a) -> 'a
end

signature SPEECH_WHISPER =
sig
  type model
  type decode_options = {
    language : string option,
    task : string,            (* "transcribe" | "translate" *)
    beamSize : int,
    temperature : real,
    timestamps : bool,
    maxTokens : int
  }

  type asr_backend = {
    name : string,
    transcribe : decode_options -> Audio.t -> SpeechTranscript.t option
  }

  val defaultOptions : decode_options
  val loadGgufFile : SpeechError.limits -> string -> model
  val loadSafetensors : {limits : SpeechError.limits, configJson : string,
                         tokenizerJson : string, weightsPath : string} -> model
  val detectLanguage : model -> Audio.t -> (string * real) list
  val transcribe : model -> decode_options -> Audio.t -> SpeechTranscript.t
  val registerBackend : asr_backend -> unit
  val withBackend : asr_backend -> (unit -> 'a) -> 'a
end
```

---

## Algorithmic, Linguistic & Acoustic Deep-Dives

### 1. HuggingFace `tokenizer.json`, SentencePiece & `tiktoken` Parity
- **Offset Alignment Composition:** Every normalizer tracks an affine/piecewise
  byte-offset map `normOffset -> origByteSpan` (mirroring Rust `tokenizers`'
  `NormalizedString`), so `NFKC`, `Lowercase` (including multi-byte expansions
  like `İ` $\to$ `i\u0307` or `ß` $\to$ `ss`), `StripAccents`, and `Precompiled`
  double-array charmap rewrites preserve exact original UTF-8 byte spans on
  every emitted subword token.
- **Fast BPE Encoding & Training:** Inference maintains a doubly-linked word
  symbol list + binary min-heap (`PriorityQueue`) keyed by `(mergeRank, pos)`
  for $O(n \log n)$ encoding even on pathological long unbroken strings
  (preventing $O(n^2)$ blowup). BPE training indexes pair counts with inverted
  word-occurrence lists and heap updates so training on multi-megabyte corpora
  stays fast and memory-bounded.
- **SentencePiece `.model` Wire Format:** Implemented via a lean ~250-line
  pure-SML protobuf wire decoder/encoder over `lib/binary` `Leb128` +
  `BinaryFloat` (matching `lib/gis/io`'s `GisProtoWire` pattern), decoding
  `ModelProto` (`pieces`, `trainer_spec`, `normalizer_spec` incl. `precompiled_charsmap`
  double-array trie + UTF-8 replacement pool, `denormalizer_spec`). Unigram
  decoding runs Viterbi DP in log-probability space over `NlpTrie.DaTrie`
  prefix matches; subword regularization runs Forward-Filtering Backward-Sampling
  (FFBS, Kudo 2018) with deterministic SplitMix64 seeding.

### 2. Multi-Language Snowball Stemmers (`Stemmer`)
- Every Snowball algorithm follows the normative Snowball 2.2/3.0 specification
  (`R1`/`R2`/`RV` region definitions, UTF-8 scalar-indexed suffix trie
  dispatch, exact irregular/invariant exception lists) so outputs match
  `libstemmer0d` **100% identically** across all ~27+ languages on official
  Snowball vocabulary test lists.
- Code points are decoded once into an `int vector` of Unicode scalar values
  so multi-byte UTF-8 letters (Cyrillic, Greek, Arabic, Devanagari, Tamil,
  Armenian, accented Latin) are indexed in $O(1)$ without byte-offset bugs.

### 3. Pure-SML Hunspell `.aff`/`.dic` Engine (`Hunspell`)
- Supports all four Hunspell flag encodings (`FLAG` default 1-byte, `long`
  2-char, `num` comma-separated integers, `UTF-8` Unicode scalar flags) and
  arbitrary `.aff`/`.dic` character sets (`SET ISO8859-1`, `UTF-8`, `KOI8-R`,
  `MICROSOFT-CP1251`, etc.) via `lib/encoding`.
- Handles full affix combinatorics: `PFX`/`SFX` with character-class
  conditions, strip/append strings, `crossProduct` (`Y`/`N`), continuation
  flags (double-prefix/double-suffix stripping), `CIRCUMFIX`, `NEEDAFFIX`,
  `FORBIDDENWORD`, `KEEPCASE`, `ONLYINCOMPOUND`, `NOSUGGEST`, `ICONV`/`OCONV`,
  `BREAK`, and `IGNORE`.
- Compound word recognition supports both flag-based (`COMPOUNDFLAG`,
  `COMPOUNDBEGIN`/`MIDDLE`/`END`, `COMPOUNDMIN`, `COMPOUNDWORDMAX`,
  `CHECKCOMPOUNDDUP`, `CHECKCOMPOUNDREP`, `CHECKCOMPOUNDCASE`,
  `CHECKCOMPOUNDTRIPLE`, `SIMPLIFIEDTRIPLE`) and regex-like `COMPOUNDRULE`
  matching with strict `maxCompoundDepth` recursion bounds.
- Suggestion ranking mirrors Hunspell's multi-stage pipeline: `REP` table
  substitutions, `MAP` diacritic/related-char permutations, keyboard-adjacency
  (`KEY`) & `TRY` single-edit moves (insert/delete/swap/replace/split),
  n-gram similarity scoring, and `PHONE` phonetic rules.

### 4. Classical Sequence Labeling & Parsing (`NlpTag`, `NlpParse`)
- **Averaged Structured Perceptron** uses sparse hashed feature templates
  (word, lower, prefix/suffix 1–3, word shape, neighbor context, previous tag)
  with lazy cumulative-weight averaging for fast deterministic training and
  microsecond inference.
- **First-Order Linear-Chain CRF** computes exact log-space forward/backward
  marginals ($\alpha$, $\beta$, $\log Z$) with log-sum-exp numerical stability
  and optimizes the L2-regularized negative log-likelihood via a lean
  self-contained 2-loop L-BFGS routine (so `lib/nlp` stays completely free of
  `lib/math` and `lib/tensor`).
- **Parsing:** Weighted CKY performs lossless Chomsky Normal Form (CNF)
  binarization/debinarization with unary-chain closure; Earley supports
  arbitrary context-free rules directly; transition dependency parsing supports
  `ArcStandard`, `ArcEager`, `ArcHybrid`, and `Swap` (for non-projective
  Universal Dependencies) with exact `maxChartLen` bomb caps.

### 5. Whisper-Exact Acoustic Features, Pure-SML Whisper & Klatt Formant TTS (`lib/nlp/speech`)
- **Whisper Log-Mel Exact Parity:** Resamples arbitrary `Audio.t` to 16 kHz
  mono `F32` via `AudioConvert` + `AudioResample`, pads/trims to 30 s
  (480,000 samples) or chunked sliding windows, computes Hann-windowed 400-point
  STFT with hop 160 (`center = true`, reflect padding, dropping the final
  frame to yield exact shape `[nMels, 3000]`), multiplies by the Slaney-normalized
  80-bin or 128-bin Mel filterbank (`0..8000 Hz`), applies
  $\log_{10}(\max(E, 10^{-10}))$, clamps to $\max(L) - 8.0$, and normalizes
  $(L + 4.0) / 4.0$ — matching OpenAI Whisper and `whisper.cpp` to $< 10^{-5}$.
- **Pure-SML Whisper Transformer (`SpeechWhisper`):**
  - Reads HuggingFace `.safetensors` via `TensorSafetensors` AND native
    **GGUF v2/v3 / legacy GGML** binary files (`F32`, `F16`, `Q8_0`, `Q4_0`,
    `Q4_1` block dequantization into `Real32.real Tensor.t`).
  - Runs the full encoder (`Conv1D(nMels->dModel, k=3, pad=1)` + GELU +
    `Conv1D(dModel->dModel, k=3, stride=2, pad=1)` + GELU + sinusoidal
    positional encoding + $L_{\text{enc}}$ pre-LN Transformer blocks via
    `Blas.gemm` + `Tensor.softmax`) and KV-cached autoregressive decoder
    (token + learned positional embeddings + $L_{\text{dec}}$ masked
    self-attention + encoder cross-attention blocks + tied vocab projection),
    parsing Whisper special tokens (`<|startoftranscript|>`, `<|lang|>`,
    `<|transcribe|>`, `<|notimestamps|>`, `<|0.00|>`..`<|30.00|>`,
    `<|endoftext|>`) via `BpeTokenizer`.
- **Klatt (1980) Cascade/Parallel Formant TTS (`SpeechTts`):**
  - Maps IPA phoneme sequences (with stress, punctuation prosody, and SSML
    `<prosody>`/`<break>` overrides) to smooth coarticulated 5 ms parameter
    tracks (`F0`, `AV`, `AF`, `AH`, `F1..F5`, `B1..B5`, `FNP`/`FNZ`, `A1..A6`,
    `AB`).
  - Synthesizes each frame via a band-limited Rosenberg/LF glottal source +
    deterministic SplitMix64 aspiration/frication noise passing through
    second-order IIR cascade/parallel formant resonators and lip-radiation
    differentiator into `Audio.Buffer` (`Audio.t`).

---

## Embedded Data Budget & 16 MiB Fixed-Heap Bomb Matrix

### Embedded Demand-Loaded Tables (`D7`, 100% 7-bit ASCII)

| Module / Internal File | Content | Estimated Size | Loaded When |
|---|---|---:|---|
| `nlp_lang_data.sml` | ~70-language top-300 trigram/quadgram + short-word + script profiles | ~150–190 KiB | Only when `LangDetect` is called |
| `nlp_stopwords_data.sml` | ~30-language curated stop-word lists | ~25–35 KiB | Only when `NlpSegment.stopwords` is called |
| `nlp_lemma_data.sml` | ~200 irregular English verb/noun/adj lemmas + baseline sentiment lexicon (~600 entries) | ~20–30 KiB | Only when `Lemmatizer` / `NlpText.sentiment` is called |
| `speech_klatt_data.sml` | Klatt formant targets & durations for ~55 IPA phonemes | ~8–12 KiB | Only when `SpeechTts` is called |
| `speech_g2p_data.sml` | NRL/Elovitz ~330 English LTS rules + ~500 irregular English pronunciations | ~30–40 KiB | Only when `SpeechG2p` is called |
| **Total Embedded Data** | **Strictly demand-loaded across 5 internal files** | **~235–310 KiB** | **Zero cost unless imported & invoked** |

### 16 MiB Fixed-Heap Bomb Proof (`lib/nlp/@bomb-bound`)

`tests/runner/nlp-bomb-bound.sml` runs under
`--heap-size 16777216 --heap-limit 16777216` proving both:
1. **10+ Adversarial Bombs Rejected Pre-Allocation (`NlpError.LimitExceeded` / `SpeechError.LimitExceeded`):**
   - `tokenizer.json` declaring 100M merges or giant nested `Sequence` normalizers.
   - SentencePiece `.model` protobuf with malicious `varint` length prefixes or cyclic double-array trie pointers in `precompiled_charsmap`.
   - `PcreLite` catastrophic backtracking regex bomb (`(a+)+b` / nested lookahead) caught cleanly by `maxSteps`.
   - Hunspell `.aff` with exponential recursive compound loops (`COMPOUNDFLAG` cycle) or `PFX 999999999` header bomb.
   - Hunspell `.dic` / `.gz` compressed decompression bomb (`maxDecompressedBytes`).
   - Deeply nested Penn Treebank S-expression (`((((...` 100k depth) and giant-sentence CKY chart bomb (`maxChartLen`).
   - Malicious CoNLL-U token with 500k head/feature entries.
   - W3C SSML XML billion-laughs / deep nesting bomb.
   - GGUF v3 header claiming $10^9$ tensors or $10^{12}$-element tensor dimensions (`maxModelBytes`).
   - Oversized audio/STFT frame request bomb (`maxAudioFrames`).
2. **Bounded-Memory Streaming Proof:**
   - Stream-parse, tokenize, stem, and evaluate **100,000 CoNLL-U sentences**
     and a **50 MB synthetic text stream** in $O(1)$ peak memory inside the
     16 MiB fixed heap.

---

## Multi-Engine External Conformance (`bin/rune-external nlpconf`) & Parity Matrix

### 3-Tier Differential Verification (`M19`)

| Tier | Mode | Oracles & Test Corpora |
|---|---|---|
| **Tier 1 (Offline Normative KATs)** | `--no-oracle` (always runs, CI-safe) | Unicode 18.0.0 `NormalizationTest.txt` (all 5 columns), `WordBreakTest.txt`, `SentenceBreakTest.txt`; `PcreLite` + `cl100k_base`/`o200k_base`/Llama-3 golden vectors; HuggingFace `tokenizer.json` (GPT-2 BPE, BERT WordPiece, T5 Unigram + Precompiled), SentencePiece `.model`, and `.tiktoken` golden KATs; official Snowball golden vocabularies (all 27+ languages); Hunspell affix/compound/circumfix/REP/MAP/PHONE KATs; 70-language LangDetect corpus; CoNLL-U / PTB / SacreBLEU / ROUGE / WER / CER vectors; Whisper 80/128-bin log-Mel golden values + synthetic mini-Whisper forward/decode check; Klatt vowel F1/F2/F3 formant spectral verification; SRT/WebVTT round-trip. |
| **Tier 2 (Always-On Host Live Oracles)** | Default & `--require-oracles` | (1) **`libstemmer0d` (`2.2.0`)** via tiny Python `ctypes` bridge comparing all 27+ Snowball stemmers word-for-word on thousands of multilingual words; (2) **`libhunspell-1.7-0` (`1.7.2`)** + `/usr/share/hunspell/en_US.{aff,dic}` comparing `check`, `stem`, `analyze`, and top suggestions on thousands of real English words & misspellings; (3) **`python3`** (`unicodedata` NFKC/NFKD, `numpy`/`scipy` FFT/STFT/Whisper log-Mel/MFCC/LPC, `sklearn` TF-IDF/Naive Bayes/F1/confusion matrix). |
| **Tier 3 (Auto-Detected Optional & External Corpora)** | Auto-detected or `--hunspell-dir`, `--hf-tokenizers-dir`, `--ud-corpus-dir`, `--whisper-model`, `--cmudict` | Live differential checks against installed Python `tokenizers`, `tiktoken`, `sentencepiece`, `nltk`, `spacy`, `espeak-ng`, and `whisper-cli`, plus real external Universal Dependencies treebanks, HuggingFace `tokenizer.json` files (GPT-2, BERT, Llama-3, Qwen-2, T5), full CMUdict, and real `whisper-tiny.safetensors`/`.gguf` models. |

### Ubuntu `CAP-A057` Ecosystem Parity Matrix

| External Package / Standard | Rune Module(s) | Verification Oracle |
|---|---|---|
| Rust `tokenizers` / HuggingFace `tokenizer.json` | `Tokenizer`, `BpeTokenizer` | Offline HF KATs + optional live Python `tokenizers` |
| OpenAI `tiktoken` (`cl100k_base`, `o200k_base`, `r50k_base`) | `Tiktoken`, `Regex` (`PcreLite`) | Offline `tiktoken` KATs + optional live `tiktoken` |
| Google `SentencePiece` (`.model` Unigram/BPE) | `SentencePiece` | Offline `.model` KATs + optional live `sentencepiece` |
| Rust `esaxx-rs` / `daachorse` / `aho-corasick` | `NlpTrie` (`DaTrie`, `AhoCorasick`, `SuffixArray`) | QuickCheck + linear-time SA-IS/LCP invariants |
| `libstemmer0d` / `r-cran-snowballc` / `go-porterstemmer` / `ruby-fast-stemmer` / `liblingua-stem-snowball-perl` | `Stemmer` (27+ Snowball + Porter1/Lancaster/Lovins) | Always-on live `libstemmer0d 2.2.0` |
| `golang-github-abadojack-whatlanggo-dev` / `lingua` | `LangDetect` (70+ languages) | Offline multilingual corpus + script/accuracy gates |
| `libhunspell-dev` / `python3-hunspell` / `r-cran-hunspell` / `libmorfologik-stemming2-java` | `Hunspell`, `Spellcheck` | Always-on live `libhunspell-1.7-0` + `en_US.{aff,dic}` |
| `Python nltk` / `spacy` / `libapache-opennlp-java` / `r-cran-tokenizers` / `r-cran-nlp` | `NlpDoc`, `NlpSegment`, `NlpStats`, `NlpTag`, `NlpParse`, `NlpText`, `NlpCorpus`, `NlpEval`, `NlpPipeline` | Offline UD/PTB/SacreBLEU/ROUGE KATs + live `sklearn` + optional `nltk`/`spacy` |
| `libwhisper-dev` / `python3-whisper` / `libpocketsphinx-dev` | `SpeechFeature`, `SpeechVad`, `SpeechAsr`, `SpeechWhisper`, `SpeechTranscript` | Live `numpy`/`scipy` Whisper log-Mel/MFCC + synthetic mini-Whisper KAT + optional live `whisper-cli` |
| `libespeak-ng-dev` / `python3-espeak` / `ruby-espeak` | `SpeechPhoneme`, `SpeechG2p`, `SpeechSsml`, `SpeechTts` | Klatt formant spectral peaks + CMUdict/SSML KATs + optional live `espeak-ng` |
| `spaCy displaCy` / `Praat` / `tidytext` | `lib/nlp/viz`, `lib/nlp/rel` | Deterministic SVG `Figure:` galleries + `Rel.t` round-trips |

---

## Standalone `RuneOnly` Examples (`examples/nlp/`, `M20`)

1. `examples/nlp/llm_tokenizers.build` — Load/build HuggingFace `tokenizer.json`
   (BPE, WordPiece, Unigram), train a BPE + Unigram SentencePiece `.model`,
   encode multilingual text with `Tiktoken` (`cl100k_base` / `o200k_base`
   patterns), and verify exact byte/char/UTF-16 offset round-trips.
2. `examples/nlp/multilingual_stem_lang_spell.build` — Detect languages across
   15+ scripts/languages, stem with Snowball, analyze morphology and rank
   spelling corrections with pure-SML `Hunspell` + `SymSpell` + `DoubleMetaphone`.
3. `examples/nlp/spacy_pipeline_conllu.build` — Train & execute Averaged
   Perceptron/CRF POS + NER + arc-eager dependency parsing, stream CoNLL-U v2,
   score UAS/LAS/span-F1/BLEU/ROUGE, and export to `lib/relation` (`NlpRel`).
4. `examples/nlp/text_mining_summarizer.build` — Build TF-IDF & BM25 document
   rankings, extract PMI collocations, match domain gazetteers via
   `AhoCorasick`, extract keywords & summaries via RAKE/TextRank/LexRank, and
   score sentiment with VADER-style rules.
5. `examples/nlp/speech_tts_ssml_wav.build` — Parse W3C SSML 1.1, convert text
   to IPA via `SpeechG2p`, synthesize intelligible speech via pure-SML Klatt
   formant TTS (`SpeechTts`) into `Audio.t`, and write a `.wav` via `lib/wav`.
6. `examples/nlp/speech_features_asr_whisper.build` — Compute Whisper 80-bin
   log-Mel spectrograms, MFCCs, YIN F0 pitch, and VAD segments from `Audio.t`,
   run DTW/HMM/CTC decoding plus pure-SML Whisper inference on a compact
   fixture (or user `--whisper-model`), and emit `.srt` & `.vtt` subtitles.
7. `examples/nlp/nlp_viz_gallery.build` — Compose a multi-panel `VizFigure`
   combining a `displaCy`-style dependency parse arc diagram, NER/subword token
   highlight strip, BPE merge tree, and synchronized speech waveform +
   log-Mel spectrogram + F0 + phoneme alignment tier, exporting SVG and PNG.

---

## Repository Wiring & Verification Checklist (`M21`)

- **Build plans & host portability (`M1`–`M2`):**
  - Run `bin/rune-generate unicode` and `make plans`, committing updated
    `rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`.
  - Register new `unicode.word-break` and `unicode.sentence-break` tests in
    [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml) (leave
    `lib/nlp*` out as `RuneOnly`).
  - Verify `make check-hosts HOSTS='mlton polyml'` (one host at a time under
    `systemd-run` memory scope).
- **Documentation & galleries (`M21`):**
  - Add `nlp`, `nlp/speech`, `nlp/viz`, `nlp/rel` to `REPL_LIBS` in
    [Makefile](../../../Makefile).
  - Add `nlp/viz` to `ARTIFACT_LIBS` in [Makefile](../../../Makefile) and add
    `Area: Machine learning, NLP, and vision` to `DOCS_OVERVIEW` ordering.
  - Run `make docs && make check-docs` and commit generated `docs/lib/nlp*`
    (including deterministic `docs/lib/nlp-viz/` SVG `Figure:` artifacts).
- **Runner, examples, external oracles & rules (`M18`–`M21`):**
  - Wire `nlp`, `nlp/speech`, `nlp/viz`, `nlp/rel` into
    [tests/runner/components.tsv](../../../tests/runner/components.tsv),
    [tests/runner/tools.sml](../../../tests/runner/tools.sml),
    [tests/runner/docchecks.sml](../../../tests/runner/docchecks.sml),
    `tests/runner/quick.txt`,
    [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
    [tests/runner/external-main.sml](../../../tests/runner/external-main.sml)
    (`nlpconf`), and [AGENTS.md](../../../AGENTS.md) (`RuneOnly` list).
  - Verify `bin/rune-test run --level milestone --changed -j 6`,
    `bin/rune-test run 'lib/nlp/@bomb-bound' -j 2`,
    `bin/rune-test run 'test-repl' -j 4`,
    `bin/rune-external nlpconf --require-oracles`, and a 7-bit ASCII / zero-`_prim`
    audit across all new files.
