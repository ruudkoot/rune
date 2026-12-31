# Optimization Problem File I/O and Protobuf Codecs

<!-- Area: Numerical computing and statistics -->

Strict I/O, Gzip compression, and binary Protobuf wire boundary
(`lib/math/opt/io`) for reading and writing MPS, QPS, CPLEX `.lp`/`.sol`,
SDPA, compact binary `OptModel.t` snapshots, and Google OR-Tools Protobuf
messages (`MPModelProto`, `MPModelRequest`, `MPSolutionResponse`,
`GlopParameters`, and `PrimalDualHybridGradientParams`), enforcing bounded
byte and dimension limits.

## Modules

- **File & Gzip Codec Boundary:** `OptIo` (`OPT_IO`) provides bounded plain and
  `.gz` readers, atomic writers, and extension-based `readAuto` dispatch (`.mps`,
  `.qps`, `.lp`, `.pb`, `.dat-s`, `.sdpa`, `.ropt`, optional `.gz`) over
  `FileIo`, `Gzip`, `OptCodec`, and `OptProto`.
- **OR-Tools Binary Protobuf Wire Codecs:** `OptProto` (`OPT_PROTO`) provides
  `OptLimits.t`-bounded `ProtoWire` encoders and decoders matching official
  Google OR-Tools v10.0 `.proto` field numbers and wire types for
  `MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`, and
  `PrimalDualHybridGradientParams`.
