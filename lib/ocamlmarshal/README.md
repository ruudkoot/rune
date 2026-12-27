# OCaml's marshalled values

<!-- Area: Data structures, binary, and I/O -->

A reader of what OCaml's `Marshal` writes: the values in the caches, the
bytecode and the compiled interfaces of OCaml programs, and in the `.vo` files of
Rocq, for which it was made (`lib/language/rocq`).

The bytes say nothing of types, so the reader is given a description of the type
that is due, a *shape*, and holds every block to it as it goes: the tag, the
number of fields, and each field to a shape of its own. What is read is then
taken apart without a further test.

| Structure | Holds |
|---|---|
| `OCamlMarshal` | shapes, the reader, and what takes a value apart |

* **Read:** headers of 20 and of 32 bytes, integers up to OCaml's 63 bits,
  strings, blocks, floats and float arrays in either order of bytes, boxed
  integers, and shared objects, which stay shared.
* **Refused, with the place in the text:** closures, custom blocks other than the
  boxed integers, what OCaml 5.1 and later compress, a value that contains
  itself, and all that is not of its shape.
* **Any text may be given.** A length is not believed before the bytes are there.
  The reader has no depth of its own, so a list of a million elements is no
  matter; a client that takes it apart by recursion has to mind that.

Rune alone builds it.
