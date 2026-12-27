# What Rocq's compiled files hold

The reader of `.vo` files (`lib/language/rocq`) is held to OCaml's own: two
programs print the same of a file, and the tests `rtt/rocq-*`
(`tests/runner/rttrocq.sml`; `docs/testing.md`, *rtt's tests*) compare their
texts byte for byte.

| File | Is |
|---|---|
| `vodump.ml` | an OCaml program over the libraries of Rocq's kernel, which reads a file with OCaml's `Marshal` |
| `vodump.sml` | a program over `language/rocq` |
| `small/*.v` | small sources that have one of each thing a `.vo` may declare |
| `small/*.vo` | what Rocq 9.3.1 makes of them |
| `small/expected.txt` | what `vodump.ml` prints of them, but for `Rules.vo` |

A line is for a library, a constant, a block of inductive types, one of its
types, a module or a proof, with its path and a hash of each of its parts. Under
a file's lines is how many terms of each constructor it has, each written out as
a tree.

`Rules.vo` has rewrite rules, which rtt declines. `This` requires `That`, and
`Machine` requires `Kernel`. The suites of `tests/lib/language/rocq` read all of
them.

## Making the files again

With another version of Rocq the files are made again, in this directory and
with nothing in it but the sources, since Rocq writes more than the `.vo`:

```
rocq c -q -boot -noinit -nois -Q small Small small/Kernel.v
```

and so on with `Machine.v`, `That.v`, `This.v`, and `Rules.v` with
`-allow-rewrite-rules` as well. `Kernel.v` and `Machine.v` load two plugins, for
which `OCAMLPATH` names the `lib` directory of the Rocq that compiles them. No
library of Rocq is used, so that the files hold nothing that is not here.

`expected.txt` is then what the test `rtt/rocq-corelib` compiles `vodump.ml` to,
run on `small/Kernel.vo small/Machine.vo small/That.vo small/This.vo` by these
names from the root of the repository. The order is that of `RttRocq.small`.
Look at the difference before it is committed: `language/rocq` has to print it
too.
