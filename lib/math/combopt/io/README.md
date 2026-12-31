# Combinatorial OR File and Protobuf I/O

<!-- Area: Numerical computing and statistics -->

Strict file, Gzip, and Protobuf wire boundary (`lib/math/combopt/io`) for combinatorial OR benchmarks and Google OR-Tools v10.0 binary messages.

## Modules

- **Protobuf Codecs (`CombOptProto` / `COMBOPT_PROTO`):** Bounded `ProtoWire` encoders and decoders matching exact OR-Tools v10.0 field numbers for `SetCoverProto`, `CapacityConstraintProto`, `SetCoverSolutionResponse`, `VectorBinPackingProblem`, `VectorBinPackingSolution`, `MultipleDimensionsBinPackingProblem`, `JsspInputProblem`, `RcpspProblem`, and `CourseSchedulingModel`.
- **Bounded File & Gzip I/O (`CombOptIo` / `COMBOPT_IO`):** Plain and `.gz`-compressed readers and atomic writers for Beasley OR-Library, Rail, VBP, 2D-BP, JSSP, FJSSP, PSPLIB, Patterson, ProGenMax, QAPLIB, and `.pb` Protobuf files enforcing `#maxBytes` on both compressed and decompressed streams.
