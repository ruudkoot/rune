# Natural Language Processing

<!-- Area: Machine learning and NLP -->

Pure Standard ML '97 natural language processing: UTF-8 spans, documents,
tries, segmentation, TF-IDF/BM25, tagging, parsing, CoNLL-U, and evaluation.

Subword tokenizers (`BpeTokenizer`, `Tokenizer`, `SentencePiece`, `Tiktoken`,
`TokenizerStream`) live in `lib/nlp/tokenizers`; morphological analysis and
spellchecking (`Stemmer`, `Lemmatizer`, `Hunspell`, `Spellcheck`) live in
`lib/nlp/morph`; speech DSP/TTS/ASR lives in `lib/nlp/speech`; drawing lives in
`lib/nlp/draw`; and relational bridges live in `lib/nlp/relation`.

## Modules

- `NlpError`, `NlpLimits` -- structured diagnostics and adversarial resource bounds.
- `NlpSpan` -- lossless 0-based UTF-8 byte spans and O(log n) byte/char/UTF-16/line-column offset mapping.
- `NlpDoc` -- immutable document container for text, tokens, sentences, named entities, and metadata.
- `NlpTrie` -- compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and linear-time SA-IS `SuffixArray` with Kasai LCP.
- `NlpSegment`, `NlpStats` -- UAX #29/Punkt segmentation, stopword lookup, TF-IDF, Okapi BM25/BM25+, n-grams, and collocations.
- `LangDetect`, `NlpSimilarity` -- 77-language script/n-gram identification and string similarity/phonetic metrics.
- `NlpTag`, `NlpParse` -- BIO/BILOU/IOBES codecs, Perceptron/HMM/Linear-Chain CRF tagging, PTB S-expressions, CKY/Earley, and dependency parsing.
- `NlpCorpus`, `NlpEval`, `NlpText` -- CoNLL-U v2/CoNLL-2003 BIO/PTB/JSONL/TSV/WordNet codecs, BLEU/ROUGE/WER/F1, summarization, Naive Bayes, TF-IDF Logistic Regression, and VADER sentiment.
- `NlpPipeline`, `NlpRepl` -- composable document pipelines and `Compiler.addPrettyPrinter` REPL hooks.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
