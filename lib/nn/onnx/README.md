# ONNX Codec and Graph Optimizer

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 ONNX protobuf wire codec, bomb-bounded model reader and
writer, static shape inference, and algebraic graph optimization passes.

Provides `Onnx` for bounded `.onnx` decoding, streaming inspection, external
tensor resolution, validation, and `DynTensor.t` conversion; and `OnnxOpt`
for topological sorting, shape and type inference, constant folding, dead-node
and common-subexpression elimination, and inference operator fusion.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
