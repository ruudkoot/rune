# Natural Language Processing

Pure Standard ML '97 natural language processing: UTF-8 spans, documents,
tries, segmentation, TF-IDF/BM25, tagging, parsing, CoNLL-U, and evaluation.

Subword tokenizers (`BpeTokenizer`, `Tokenizer`, `SentencePiece`, `Tiktoken`,
`TokenizerStream`) live in `lib/nlp/tokenizers`; morphological analysis and
spellchecking (`Stemmer`, `Lemmatizer`, `Hunspell`, `Spellcheck`) live in
`lib/nlp/morph`; speech DSP/TTS/ASR lives in `lib/nlp/speech`; drawing lives in
`lib/nlp/draw`; and relational bridges live in `lib/nlp/relation`.

\#\# Modules

- [`NlpError`](str/NlpError.md), [`NlpLimits`](str/NlpLimits.md) \-- structured diagnostics and adversarial resource bounds.
- [`NlpSpan`](str/NlpSpan.md) \-- lossless 0-based UTF-8 byte spans and O(log n) byte/char/UTF-16/line-column offset mapping.
- [`NlpDoc`](str/NlpDoc.md) \-- immutable document container for text, tokens, sentences, named entities, and metadata.
- [`NlpTrie`](str/NlpTrie.md) \-- compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and linear-time SA-IS `SuffixArray` with Kasai LCP.
- [`NlpSegment`](str/NlpSegment.md), [`NlpStats`](str/NlpStats.md) \-- UAX \#29/Punkt segmentation, stopword lookup, TF-IDF, Okapi BM25/BM25+, n-grams, and collocations.
- [`LangDetect`](str/LangDetect.md), [`NlpSimilarity`](str/NlpSimilarity.md) \-- 77-language script/n-gram identification and string similarity/phonetic metrics.
- [`NlpTag`](str/NlpTag.md), [`NlpParse`](str/NlpParse.md) \-- BIO/BILOU/IOBES codecs, Perceptron/HMM/Linear-Chain CRF tagging, PTB S-expressions, CKY/Earley, and dependency parsing.
- [`NlpCorpus`](str/NlpCorpus.md), [`NlpEval`](str/NlpEval.md), [`NlpText`](str/NlpText.md) \-- CoNLL-U v2/CoNLL-2003 BIO/PTB/JSONL/TSV/WordNet codecs, BLEU/ROUGE/WER/F1, summarization, Naive Bayes, TF-IDF Logistic Regression, and VADER sentiment.
- [`NlpPipeline`](str/NlpPipeline.md), [`NlpRepl`](str/NlpRepl.md) \-- composable document pipelines and `Compiler.addPrettyPrinter` REPL hooks.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Machine learning and NLP

| Signature |  |
| --- | --- |
| [`LANG_DETECT`](sig/LANG_DETECT.md) | Multi-script and character n-gram language identification over Unicode scripts and demand-loaded profiles for 77 languages. |
| [`NLP_CORPUS`](sig/NLP_CORPUS.md) | Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO, Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases. |
| [`NLP_DOC`](sig/NLP_DOC.md) | Immutable document container for text, tokens, sentences, entities, and metadata. |
| [`NLP_ERROR`](sig/NLP_ERROR.md) | Structured error categories and diagnostics for `lib/nlp`. |
| [`NLP_EVAL`](sig/NLP_EVAL.md) | Evaluation metrics for machine translation, summarization, speech recognition, sequence labeling, dependency parsing, and language modeling. |
| [`NLP_LIMITS`](sig/NLP_LIMITS.md) | Pre-allocation and search resource bounds for `lib/nlp`. |
| [`NLP_PARSE`](sig/NLP_PARSE.md) | Constituency (PCFG CKY &amp; Earley) and transition-based dependency parsing (Arc-Standard, Arc-Eager, Arc-Hybrid, and non-projective Swap) with PTB S-expr I/O. |
| [`NLP_PIPELINE`](sig/NLP_PIPELINE.md) | Composable functional NLP pipelines over [`NlpDoc.t`](sig/NLP_DOC.md#type-t) integrating segmentation, language detection, lemmatization, POS/NER tagging, and dependency parsing. |
| [`NLP_REPL`](sig/NLP_REPL.md) | Display-only REPL configuration and `Compiler.addPrettyPrinter` hooks for [`NlpDoc.t`](sig/NLP_DOC.md#type-t) and [`NlpParse.tree`](sig/NLP_PARSE.md#type-tree), plus Wadler-Lindig formatters for [`NlpEval.classification_report`](sig/NLP_EVAL.md#type-classification_report), activated upon `rune-repl --library nlp`. |
| [`NLP_SEGMENT`](sig/NLP_SEGMENT.md) | Unicode word/sentence tokenization, unsupervised Punkt sentence boundary detection, and multi-language stopword lookup. |
| [`NLP_SIMILARITY`](sig/NLP_SIMILARITY.md) | String distance metrics, edit alignment, n-gram similarity, and phonetic encodings for `lib/nlp`. |
| [`NLP_SPAN`](sig/NLP_SPAN.md) | Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping. |
| [`NLP_STATS`](sig/NLP_STATS.md) | N-grams, skip-grams, vocabulary builder, sparse CSR TF-IDF, Okapi BM25 / BM25+, and statistical collocation metrics. |
| [`NLP_TAG`](sig/NLP_TAG.md) | Sequence labeling for POS tagging and NER: BIO/BILOU/IOBES span codecs, Averaged Structured Perceptron, HMM, First-Order Linear-Chain CRF with L-BFGS + L2 regularization, and Aho-Corasick / PcreLite entity matchers. |
| [`NLP_TEXT`](sig/NLP_TEXT.md) | Keyword extraction (RAKE, TextRank), extractive summarization (TextRank, LexRank), Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment analysis. |
| [`NLP_TRIE`](sig/NLP_TRIE.md) | Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and linear-time SA-IS suffix array with Kasai LCP. |

---

<sub>Generated by runedoc; do not edit.</sub>
