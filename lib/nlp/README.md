# Natural Language Processing

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 natural language processing, lossless UTF-8 span indexing,
immutable document containers, compressed tries, multi-pattern matching, and
linear-time suffix arrays.

## Modules

- `NlpError`, `NlpLimits` -- structured diagnostics and adversarial resource bounds.
- `NlpSpan` -- lossless 0-based UTF-8 byte spans and O(log n) byte/char/UTF-16/line-column offset mapping.
- `NlpDoc` -- immutable document container for text, tokens, sentences, named entities, and metadata.
- `NlpTrie` -- compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and SA-IS suffix array.
