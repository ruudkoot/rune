# ONNX Codec and Graph Optimizer

<!-- Area: Machine learning and NLP -->

Pure Standard ML '97 ONNX protobuf wire codec, bomb-bounded model reader and
writer, static shape inference, algebraic graph optimization passes, ~140-op
inference runtime, and symbolic tracer/exporter.

## Modules

- `Onnx` (`ONNX`) -- bounded `.onnx` (IR v3-v10) decoding and encoding,
  streaming inspection, external tensor resolution, graph validation, and
  `DynTensor.t` conversion.
- `OnnxOpt` (`ONNX_OPT`) -- topological sorting, static shape and type inference,
  constant folding, dead-node and common-subexpression elimination, and
  inference operator fusion.
- `OnnxRuntime` (`ONNX_RUNTIME`) -- inference session supporting ~140 standard,
  quantized INT8, recurrent, attention, and control-flow operators across
  opsets 11-21 with pluggable `NnBackend` and custom-op dispatch.
- `OnnxExport` (`ONNX_EXPORT`) -- explicit ONNX graph builder DSL, symbolic
  proxy tracer (`trace` + `TraceOps`), and declarative `ParamTree` sequential
  exporter (`exportSequential`).

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
