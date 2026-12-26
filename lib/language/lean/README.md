# Lean 4

<!-- Area: Compiler and languages -->

Lean 4 in Rune: the reader of `lean4export`'s files, the levels, the kernel and
the eraser. Of these the reader is here, with the levels as a file gives them;
`docs/plans/language/rtt.md` has the plan, and `docs/rtt.md` what works.

| Structure | Holds |
|---|---|
| `LeanLevel` | the levels of a file and the lists of them that constants are given, each by its number |
| `LeanDecl` | what a declaration of Lean is: an axiom, a definition, a theorem, an opaque constant, one of the constants of quotients, a block of inductive types |
| `LeanExport` | the reader of exports, which gives the declarations one at a time |

A program that reads a file and counts its theorems:

```sml
fun theorems chunks =
  let
    val file = LeanExport.read (LeanExport.tables (), chunks)
    fun count n =
      case LeanExport.next file of
        SOME (LeanDecl.Theorem _) => count (n + 1)
      | SOME _ => count n
      | NONE => n
  in
    count 0
  end
```

`chunks ()` gives the bytes of the file piece by piece. A file that is not what
its format says raises `Verdict.Stop`, with the line in the reason.

The version of Lean and the versions of the format are `Pins` of
`language/cic`, whose store holds the terms.

Rune alone builds it.
