# election-sequential provenance

Source collection: Rune (no upstream)

Written for Rune's concurrent runtime
([concurrent-runtime.md](../../../docs/plans/concurrent-runtime/concurrent-runtime.md),
M22, by the rules of D60) on 2026-12-27: the form without fibers of an election
in a ring. The algorithm is of E. Chang and R. Roberts, *An improved algorithm for
decentralized extrema-finding in circular configurations of processes*,
Communications of the ACM 22 (1979), 281-283, written from its description. No
code of others is used.

The expected results are what this form printed, and what a program in another
language, written apart from it, gave for the same arguments. Inputs and profiles
are recorded in [the suite README](../README.md#election-sequential).
