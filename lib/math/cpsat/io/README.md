# CP-SAT File and Protobuf I/O

<!-- Area: Numerical computing and statistics -->

Strict file, Gzip, and Protobuf wire I/O boundary for CP-SAT models and solver
responses matching the official Google OR-Tools `cp_model.proto` schema.

## Modules

- **Protobuf Wire Codecs:** `CpSatProto` (`CPSAT_PROTO`) provides bounded binary
  Protobuf v3 encoders and decoders for CpModelProto and CpSolverResponse over
  ProtoWire, supporting all 23 constraint variants, negative literal references,
  objectives, strategies, hints, assumptions, and symmetries.
- **Bounded File & Gzip I/O:** `CpSatIo` (`CPSAT_IO`) provides bounded plain
  and `.gz` file readers and atomic writers enforcing byte caps on both
  compressed and decompressed payloads.
