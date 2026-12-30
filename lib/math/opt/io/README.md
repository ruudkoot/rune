# Optimization Problem File I/O

<!-- Area: Numerical computing and statistics -->

Strict I/O and Gzip compression boundary (`lib/math/opt/io`) for reading and
writing MPS, QPS, SDPA, and binary `OptModel.t` snapshot files, enforcing
bounded compressed and decompressed byte limits and delegating all parsing and
serialization to `OptCodec`.

## Modules

- **File & Gzip Codec Boundary:** `OptIo` (`OPT_IO`) provides bounded plain and
  `.gz` readers, atomic writers, and extension-based `readAuto` dispatch over
  `FileIo`, `ByteSource`, `Gzip`, and `OptCodec`.
