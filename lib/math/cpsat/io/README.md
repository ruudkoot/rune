# CP-SAT, BOP, and FlatZinc File and Protobuf I/O

<!-- Area: Numerical computing and statistics -->

Strict file, Gzip, and Protobuf wire I/O boundary for CP-SAT models, solver
responses, BOP 0-1 linear Boolean problems, and FlatZinc 2.0 files matching the
official Google OR-Tools cp_model.proto and boolean_problem.proto schemas.

## Modules

- **Protobuf Wire Codecs:** `CpSatProto` (`CPSAT_PROTO`) provides bounded binary
  Protobuf encoders and decoders for CpModelProto, CpSolverResponse, and
  LinearBooleanProblem over `ProtoWire`, supporting all 23 CP-SAT constraint
  variants, negative literal references, objectives, strategies, hints,
  assumptions, symmetries, and BOP signed 1-based literals.
- **Bounded File and Gzip I/O:** `CpSatIo` (`CPSAT_IO`) provides bounded plain
  and `.gz` file readers and atomic writers for CpModelProto, CpSolverResponse,
  LinearBooleanProblem, and FlatZinc 2.0 source files, enforcing byte caps on
  both compressed and decompressed payloads.
