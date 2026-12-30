# I/O

<!-- Area: Data structures, binary, and I/O -->

Portable file I/O, crash-atomic file replacement, 64-bit random-access byte
sources and sinks, and bounded incremental pull buffers.

`ByteSource` wraps immutable byte vectors, random-access files (via
`BinPrimIO`), custom readers, and multi-volume concatenated sources with
64-bit `IntInf.int` offsets. `ByteSink` provides unbounded and bounded
in-memory buffers, seekable file sinks, streaming `BinIO.outstream` wrappers,
custom writers, backpatching via `patchAt`, and fixed-memory range copying.
`FileIo` implements bounded file reads, exclusive-create sibling-temp atomic
file replacement, recursive directory helpers, and in-place random-access
patching. `PullBuf` provides an O(1)-amortized, 1-byte-chunk-invariant
incremental byte pull buffer with strict `maxBytes` caps.
