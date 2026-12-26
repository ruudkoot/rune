# NLP Morphology and Spellchecking

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 morphological stemming, lemmatization, Hunspell `.aff`/`.dic`
morphological spellchecking, and edit-distance spellchecking over `lib/nlp`.

This library is Rune-only, extracted from `lib/nlp` so downstream packages can
use core NLP utilities without pulling Snowball and Hunspell tables.

## Modules

- `Stemmer` -- 30 Snowball stemmers plus Porter1, Lancaster, and Lovins algorithms.
- `Lemmatizer` -- rule-based and dictionary-aware English/UPOS lemmatization and WordNet Morphy.
- `Hunspell` -- bounded `.aff`/`.dic` morphological spellchecker, stemmer, analyzer, and generator.
- `Spellcheck` -- SymSpell and BK-tree spellcheckers with `NlpDoc` diagnostics.
