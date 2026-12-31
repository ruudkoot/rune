# Optimization Problem File I/O and Protobuf Codecs

<!-- Area: Numerical computing and statistics -->

Strict I/O, Gzip compression, and binary Protobuf wire boundary for reading and
writing MPS, QPS, CPLEX LP/SOL, SDPA, compact binary `OptModel.t` snapshots,
and Google OR-Tools Protobuf messages (`MPModelProto`, `MPModelRequest`,
`MPSolutionResponse`, `GlopParameters`, `PrimalDualHybridGradientParams`, and
MathOpt `ModelProto`, `ModelUpdateProto`, `SolveResultProto`, and
`ComputeInfeasibleSubsystemResultProto`), enforcing bounded byte and dimension
limits.

## Modules

- **File & Gzip Codec Boundary:** `OptIo` (`OPT_IO`) provides bounded plain and
  Gzip readers, atomic writers (including `readMathOptModelProto`,
  `writeMathOptModelProto`, `readMathOptResultProto`, and
  `writeMathOptResultProto`), and extension-based `readAuto` dispatch over
  `FileIo`, `Gzip`, `OptCodec`, and `OptProto`.
- **OR-Tools Binary Protobuf Wire Codecs:** `OptProto` (`OPT_PROTO`) provides
  `OptLimits.t`-bounded `ProtoWire` encoders and decoders matching official
  Google OR-Tools v10.0 proto2 and proto3 field numbers and wire types for
  `MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
  `PrimalDualHybridGradientParams`, and MathOpt `ModelProto`,
  `ModelUpdateProto`, `SolveResultProto`, and
  `ComputeInfeasibleSubsystemResultProto`.
