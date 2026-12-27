# Rocq

<!-- Area: Compiler and languages -->

Rocq in Rune: the reader of `.vo` files, the universe graph, the kernel and the
eraser. Of these the reader is here; `docs/plans/language/rtt.md` has the plan,
and `docs/rtt.md` what works.

| Structure | Holds |
|---|---|
| `RocqVo` | a compiled library from its bytes: its declarations, and each proof when it is asked for |
| `RocqLibraries` | libraries by their logical names, each after those that it requires |
| `RocqDecl` | what a library declares: constants, inductive types, modules, functors, universes and flags, as types of Standard ML |
| `RocqNames` | the names, universes, sorts and annotations that terms have as numbers |

The terms are in the store of `language/cic`, whose `Pins` names the one version
of Rocq that is read: a `.vo` is of the version that wrote it.

**How a file is read.** The segments' digests are worked out and compared. Each
value is then read by `ocamlmarshal` against a table of shapes
(`rocq_shapes.sml`), in which every type that Rocq's own checker knows of a
`.vo` is written down, so that no block is taken for something that it is not. What
is shared in the file is made once in the store.

**What is not here.** Rewrite rules are declined. Two parts of a file are for
Rocq's tactics and notations, have no type that is written down anywhere, and
are read over; code for Rocq's virtual machine is checked and dropped.

**How it is held to Rocq.** `tests/rtt/rocq` has a program in OCaml that reads a
file with OCaml's `Marshal` and Rocq's types; the tests compare all that it finds
with what is read here (`docs/testing.md`, *rtt's tests*).

Rune alone builds it.
