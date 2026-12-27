# election-fibers provenance

Source collection: Rune (no upstream)

Written for Rune's concurrent runtime
([concurrent-runtime.md](../../../docs/plans/concurrent-runtime/concurrent-runtime.md),
M22, by the rules of D60) on 2026-12-27: an election in a ring of actors, as
[the program of examples/concurrent](../../concurrent/ring.sml) shows it, over
the mailboxes of the suite. The algorithm is that of [the form without
fibers](../election-sequential/PROVENANCE.md). No code of others is used.

The expected results are those of that form. Inputs and profiles are recorded in
[the suite README](../README.md#election-fibers).
