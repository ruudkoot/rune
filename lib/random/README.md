# Random numbers

<!-- Area: Mathematics -->

Pure immutable pseudo-random number generators (`Random`, `RandomEngine`) and
quasi-Monte Carlo low-discrepancy sequences (`Qmc`).

`Random` provides Vigna's SplitMix64 splittable counter-based generator.
`RandomEngine` extends it with seven pure immutable base engines
(`RandomEngine.SplitMix64`, `RandomEngine.Mt19937_64`, `RandomEngine.Mrg32k3a`,
273-stream `RandomEngine.WichmannHill`, `RandomEngine.NagBasic`,
`RandomEngine.Pcg64`, and `RandomEngine.Xoshiro256pp`) supporting deterministic
skip-ahead, leapfrog substreams, unboxed `RealVector.vector` bulk draws, and
portable ASCII serialization. `Qmc` provides `Qmc.Sobol` (Joe-Kuo direction
numbers), `Qmc.Halton`, `Qmc.Faure`, and `Qmc.Niederreiter` low-discrepancy
sequences with digital-shift and Owen/Matousek scrambling plus stratified
`Qmc.latinHypercube` sampling.
