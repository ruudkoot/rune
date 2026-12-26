# Box

<!-- Area: Compiler and languages -->

Box, the typed erased language between the provers and Rune's compiler: what is
left of a definition of Lean or Rocq when its proofs and its types are gone,
with the types of what computes kept. The language, its lint, its text form and
its evaluator are still to be made; `docs/plans/language/rtt.md` has the plan,
and `docs/rtt.md` what works. Here is the start of the reader of Peregrine's
files, which tells such a file from others.

| Structure | Holds |
|---|---|
| `PeregrineAst` | which files are Peregrine's `.ast` |

`rtt check` names no unit of this library, and a test holds it to that
(`docs/rtt.md`, *Checking stands alone*).

Rune alone builds it.
