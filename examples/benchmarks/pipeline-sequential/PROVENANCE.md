# pipeline-sequential provenance

Source collection: Rune (no upstream)

Written for Rune's concurrent runtime
([concurrent-runtime.md](../../../docs/plans/concurrent-runtime/concurrent-runtime.md),
D60) on 2026-12-25: the form without fibers of the program `pipeline` that the
roadmap's experiment E6 wrote to count what fibers share. No code of others is
used.

The expected results are what that program printed with its fibers on a
prototype of the runtime, before this form was written; the checksum was taken again there
modulo a prime below 2^24, so that it fits a 31-bit int. Inputs and profiles are recorded in [the suite
README](../README.md#pipeline-sequential).
