# Rocq

<!-- Area: Compiler and languages -->

Rocq in Rune: the reader of `.vo` files, the universe graph, the kernel and the
eraser. Of these the start of the reader is here, the header of a `.vo`;
`docs/plans/language/rtt.md` has the plan, and `docs/rtt.md` what works.

| Structure | Holds |
|---|---|
| `RocqVo` | which files are compiled libraries of Rocq, and of which version |

The version of Rocq that is read is in `Pins` of `language/cic`, whose store
holds the terms.

Rune alone builds it.
