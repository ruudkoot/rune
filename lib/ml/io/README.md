# Machine learning persistence and interchange

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 model persistence and external interchange codecs for
`lib/ml` built over `lib/json`, `lib/xml`, `lib/tensor/io`, `lib/io`, and
`lib/binary`.

Provides `MlPersist` for versioned `.rml` model containers combining canonical
JSON metadata with `.safetensors` binary tensor payloads under strict
pre-allocation `MlError.limits`; `MlXgboostJson` for official XGBoost JSON
tree-ensemble import and export; `MlLibsvm` for constant-memory streaming LIBSVM
sparse datasets and `svm-train` `.model` codecs; and `MlPmml` for DMG PMML 4.4
XML export over `lib/xml`.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
