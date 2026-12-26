# Terms of Lean and Rocq

<!-- Area: Compiler and languages -->

What the kernels of Lean and Rocq in Rune share: the store of terms, names, the
memory of a kernel, the verdicts of a check with its limits and its report, and
the versions that are read. `cic` is for the calculus of inductive
constructions, which both theories extend.

It holds syntax and no theory. Each kernel (`language/lean`, `language/rocq`)
has levels, values, inference and conversion of its own, since the two differ
in many small places and a switch at each would be a place for both to be wrong
(`docs/plans/language/rtt.md`, D5). The erasers and `rtt compile` walk the same
terms.

| Structure | Holds |
|---|---|
| `TermStore` | the store of terms that everything uses: a term is a number, and its node is asked for its kind and its parts |
| `PackedStore` | what `TermStore` is: a word a node, with how much it holds and what that takes |
| `PlainStore` | the same written over a datatype, to be read and to be compared with |
| `PackedStoreFn` | the packed store with a hash of one's own, for its tests |
| `TermKind` | the kinds of node |
| `TermTextFn` | terms as text, for tests and for finding faults |
| `Names` | hierarchical names, each with a number |
| `KernelMemory` | what a kernel has worked out and may forget: its tables, under one bound, and the identities in their keys |
| `Verdict` | accepted, rejected, declined, out of resources, and their exit codes |
| `CheckLimits` | what a check may take of the heap, the stack and time before it says that it ran out |
| `CheckReport` | what a check says beside its verdict |
| `Pins` | the versions of Lean and Rocq |

**Making and reading a term.** The identity function at the universe `u`, with
0 for binders of which nothing is recorded:

```sml
val s = TermStore.new {shared = true}
val u = TermStore.sort (s, 0)
val x = TermStore.var (s, 0)
val id = TermStore.lam (s, 0, u, TermStore.lam (s, 0, x, x))

fun lambdas t =
  let val n = TermStore.node (s, t)
  in case TermStore.kind n of
       TermKind.Lam => 1 + lambdas (TermStore.body (s, n))
     | _ => 0
  end
```

`lambdas id` is 2.

**Where a theory's own things live.** The store keeps a number for a name, a
sort, a level, an instance or a binder's annotation, and the theory keeps the
table: `Names` for names, `InternTableFn` of `collections` for the rest. Number
0 is best given to the commonest, the empty instance among them.

**Sharing.** `new {shared = false}` gives each new term the next number, so
that a reader can hold a file's numbers to its own; `new {shared = true}` gives
equal terms one number, which is what a kernel wants of the terms it makes.

**Running out.** Each bound of the library ends a check with the verdict *out
of resources*, and none with a wrong answer or with a status of the VM's own:
the store raises `Full` when it can hold no more, `KernelMemory` raises
`Verdict.Stop` when an identity would not fit its half of a key, and the limits
that `CheckLimits.start` sets raise it from wherever the check is. `CheckLimits.reason`
says of an exception which verdict it is.

Rune alone builds it.
