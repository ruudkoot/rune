# Natural Language Processing

Pure Standard ML '97 natural language processing, lossless UTF-8 span indexing,
immutable document containers, compressed tries, multi-pattern matching, and
linear-time suffix arrays.

\#\# Modules

- [`NlpError`](str/NlpError.md), [`NlpLimits`](str/NlpLimits.md) \-- structured diagnostics and adversarial resource bounds.
- [`NlpSpan`](str/NlpSpan.md) \-- lossless 0-based UTF-8 byte spans and O(log n) byte/char/UTF-16/line-column offset mapping.
- [`NlpDoc`](str/NlpDoc.md) \-- immutable document container for text, tokens, sentences, named entities, and metadata.
- [`NlpTrie`](str/NlpTrie.md) \-- compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and SA-IS suffix array.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Machine learning, NLP, and vision

| Signature |  |
| --- | --- |
| [`BPE_TOKENIZER`](sig/BPE_TOKENIZER.md) | Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT legacy loaders, and pure-SML corpus trainers. |
| [`HUNSPELL`](sig/HUNSPELL.md) | Pure Standard ML '97 Hunspell `.aff`/`.dic` morphological spellchecker, compound validator, stemmer, analyzer, and ranked suggester. |
| [`LANG_DETECT`](sig/LANG_DETECT.md) | Multi-script and character n-gram language identification over Unicode scripts and demand-loaded profiles for 77 languages. |
| [`LEMMATIZER`](sig/LEMMATIZER.md) | Dictionary-aware and rule-based lemmatization over UPOS tags and documents. |
| [`NLP_CORPUS`](sig/NLP_CORPUS.md) | Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO, Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases. |
| [`NLP_DOC`](sig/NLP_DOC.md) | Immutable document container for text, tokens, sentences, entities, and metadata. |
| [`NLP_ERROR`](sig/NLP_ERROR.md) | Structured error categories and diagnostics for `lib/nlp`. |
| [`NLP_EVAL`](sig/NLP_EVAL.md) | Evaluation metrics for machine translation, summarization, speech recognition, sequence labeling, dependency parsing, and language modeling. |
| [`NLP_LIMITS`](sig/NLP_LIMITS.md) | Pre-allocation and search resource bounds for `lib/nlp`. |
| [`NLP_PARSE`](sig/NLP_PARSE.md) | Constituency (PCFG CKY &amp; Earley) and transition-based dependency parsing (Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O. |
| [`NLP_PIPELINE`](sig/NLP_PIPELINE.md) | Composable functional NLP pipelines over [`NlpDoc.t`](sig/NLP_DOC.md#type-t) integrating segmentation, language detection, lemmatization, POS/NER tagging, and dependency parsing. |
| [`NLP_REPL`](sig/NLP_REPL.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`NlpDoc.t`](sig/NLP_DOC.md#type-t), [`Tokenizer.encoding`](sig/TOKENIZER.md#type-encoding), and [`NlpParse.tree`](sig/NLP_PARSE.md#type-tree), plus Wadler-Lindig formatters for [`NlpEval.classification_report`](sig/NLP_EVAL.md#type-classification_report), activated upon `rune-repl --library nlp` or `:load nlp`. |
| [`NLP_SEGMENT`](sig/NLP_SEGMENT.md) | Unicode word/sentence tokenization, unsupervised Punkt sentence boundary detection, and multi-language stopword lookup. |
| [`NLP_SIMILARITY`](sig/NLP_SIMILARITY.md) | String distance metrics, edit alignment, n-gram similarity, and phonetic encodings for `lib/nlp`. |
| [`NLP_SPAN`](sig/NLP_SPAN.md) | Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping. |
| [`NLP_STATS`](sig/NLP_STATS.md) | N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+, and statistical collocation metrics. |
| [`NLP_TAG`](sig/NLP_TAG.md) | Sequence labeling for POS tagging and NER: BIO/BILOU/IOBES span codecs, Averaged Structured Perceptron, HMM, First-Order Linear-Chain CRF with L-BFGS + L2 regularization, and Aho-Corasick / PcreLite entity matchers. |
| [`NLP_TEXT`](sig/NLP_TEXT.md) | Keyword extraction (RAKE, TextRank), extractive summarization (TextRank, LexRank), Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment analysis. |
| [`NLP_TRIE`](sig/NLP_TRIE.md) | Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and linear-time SA-IS suffix array with Kasai LCP. |
| [`SENTENCE_PIECE`](sig/SENTENCE_PIECE.md) | Pure-SML SentencePiece `.model` protobuf codec, Unigram Viterbi &amp; subword regularization sampler, and SA-IS seeded Unigram EM trainer. |
| [`SPELLCHECK`](sig/SPELLCHECK.md) | Unified spellchecking over SymSpell, BK-tree, Hunspell dictionaries, and [`NlpDoc.t`](sig/NLP_DOC.md#type-t) documents. |
| [`STEMMER`](sig/STEMMER.md) | Multi-language Snowball 2.2/3.0 stemmers plus Porter1, Lancaster, and Lovins English stemmers. |
| [`TIKTOKEN`](sig/TIKTOKEN.md) | OpenAI `.tiktoken` Base64 rank-file codec, preset regex splitters, and O(n log n) priority-queue byte-level BPE tokenizer. |
| [`TOKENIZER`](sig/TOKENIZER.md) | Full HuggingFace tokenizer.json pipeline codec, normalizers, pre-tokenizers, models, post-processors, decoders, offset alignment, truncation, and padding. |

---

<sub>Generated by runedoc; do not edit.</sub>
