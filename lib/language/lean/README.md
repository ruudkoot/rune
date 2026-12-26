# Lean 4

<!-- Area: Compiler and languages -->

Lean 4 in Rune: the reader of `lean4export`'s files, the levels, the kernel and
the eraser. Of these the start of the reader is here, which tells an export
from another file; `docs/plans/language/rtt.md` has the plan, and `docs/rtt.md`
what works.

| Structure | Holds |
|---|---|
| `LeanExport` | which files are exports |

The version of Lean and the versions of the format are `Pins` of
`language/cic`, whose store holds the terms.

Rune alone builds it.
