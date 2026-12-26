# Natural Language Processing

<!-- Area: Machine learning, NLP, and vision -->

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
- `NlpTrie` -- compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and `SuffixArray` wrapper.
- `NlpSegment`, `NlpStats` -- UAX #29/Punkt segmentation, TF-IDF, BM25, n-grams, and collocations.
- `LangDetect`, `NlpSimilarity` -- 70+ language identification and string similarity metrics.
- `NlpTag`, `NlpParse` -- Perceptron/HMM/CRF tagging, PTB S-expressions, CKY/Earley, and dependency parsing.
- `NlpCorpus`, `NlpEval`, `NlpText` -- CoNLL-U/WordNet codecs, BLEU/ROUGE/WER/F1, summarization, and Naive Bayes.
- `NlpPipeline`, `NlpRepl` -- composable document pipelines and REPL pretty-printers.
