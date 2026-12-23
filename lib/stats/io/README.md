# Statistical model persistence and Bayesian interchange

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML '97 model persistence and external Bayesian interchange codecs
for `lib/stats` built over `lib/json`, `lib/tensor/io`, `lib/io`, and
`lib/binary`.

Provides `StatsPersist` for bomb-bounded versioned `.rstat` model containers
combining canonical JSON metadata with `.safetensors` tensor payloads across
regression, GLM, GAM, mixed-effects, survival, time-series, and `InferenceData`
artifacts; `StatsStanCsv` for constant-memory line-by-line streaming CmdStan
CSV draws reading and writing into unboxed `RealArray.array` column buffers;
and `StatsArvizJson` for ArviZ-compatible `InferenceData` JSON and `.npz`
archive interchange under strict pre-allocation `StatsError.limits`.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
