# Rocq 9.3.1: the guard stops with an anomaly when the branches of a match hold different types at the same place

## Status: not reported

No report of it was found upstream on 2026-12-26. Rocq's master of 2026-12-24 (3e800caf0b) has the same assertion, and none of the
open pull requests about the guard that we read changes it. It lets nothing false through: the definition is refused.

## Summary

* **The trigger:** a match whose branches give two parts of the recursive argument, where the types of the two parts hold different
  inductive types at the same place: here `list T` in one and `list (option T)` in the other.
* **What goes wrong:** Rocq stops with an anomaly, `File "kernel/inductive.ml", line 708, characters 11-17: Assertion failed`.
* **Required behaviour:** the definition is accepted. Its call is on `z`, which is a smaller `T` in both branches; the place where
  the types differ is not used.

## Where it happens

The Rocq Prover 9.3.0 and 9.3.1 on Linux x86-64 (Ubuntu 24.04 on WSL2), with the same answer:

```
$ rocq compile -q bug.v
File "./bug.v", line 8, characters 2-225:
Error:
Anomaly
"File "kernel/inductive.ml", line 708, characters 11-17: Assertion failed."
Please report at http://rocq-prover.org/bugs/.
```

(Warnings about schemes are left out.) With `Unset Guard Checking` the file compiles, and the function computes in both branches.
With `list T` in both places the guard accepts it.

## The cause

For a part of the recursive argument, the guard keeps a tree that says which inductive type stands at each place, and so what counts
as smaller there. For a match it takes the common part of its branches' trees. `meet_recarg` in `kernel/inductive.ml` does this for one
place:

```
let meet_recarg r1 r2 = match r1, r2 with
| Mrec _, Mrec _ ->
  let () = assert (eq_recarg r1 r2) in
  r1
```

It takes for granted that two inductive types at one place are the same. In this program they are not: inside the lists one tree
has `T` and the other `option T`.

The assertion came with [#21666](https://github.com/rocq-prover/rocq/pull/21666), new in 9.3, which made the trees into automata.
Before it, `inter_recarg` gave `None` for two different types, and the place was marked as holding nothing recursive. So by its
source 9.2.0 has no anomaly here; it was not run.

## The fix

What 9.2.0 did: a place where the types differ holds nothing recursive, and nothing below it counts as smaller. In the automata that is
`Norec` for the place, and no transitions from it. `meet_recarg` alone cannot say the second, since `Rtree.Automaton.inter` makes the
transitions from those of the two sides. This was not tried.

## How Rune met it

While the guard was described in words for `rtt`, the checker of Lean and Rocq proofs (`docs/plans/language/rtt.md`, D10 and
M10), from Rocq's sources; the case written for the description gave the anomaly. `rtt` refuses the definition, as Rocq does, and
keeps it as a test.
