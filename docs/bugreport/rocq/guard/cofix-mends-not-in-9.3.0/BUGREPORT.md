# Rocq 9.3.0 accepts two proofs of `False` by `cofix` that its list of critical bugs calls mended in 9.3

## Status: the faults are known upstream and mended in 9.3.1; the list's "fixed in V9.3" is not reported

The faults are [#22386](https://github.com/rocq-prover/rocq/issues/22386), mended by #22388 (merged 2026-08-27), and
[#22389](https://github.com/rocq-prover/rocq/issues/22389), mended by #22392 (merged 2026-08-26). The programs here are those of
the two issues, found by Daniel Selsam by Rocq's list.

What we did not find said upstream (searched 2026-12-26) is that **9.3.0 has neither mend**. `dev/doc/critical-bugs.md` says "fixed in:
V9.2.1, V9.3" for both, and "impacted released versions: all releases until V9.2.0 included", in the tags V9.3.0 and V9.3.1. The
changes from V9.3.0 to V9.3.1 have the backports of both. So the list should say V9.3.1, and count 9.3.0 among the releases with
the faults. Nothing was sent to Rocq.

## Summary

* **The trigger:** #22386, a `cofix` whose type is a local definition; #22389, a `cofix` with two functions inside another.
* **What goes wrong:** 9.3.0 accepts both, and with each a proof of `False` closed under the global context. `rocqchk` 9.3.0 accepts
  the compiled files, with no axioms and no unsafe fixpoints in its summary.
* **Required behaviour:** both are refused, as the list says of 9.3.

## Where it happens

The Rocq Prover 9.3.0 on Linux x86-64 (Ubuntu 24.04 on WSL2):

```
$ rocq compile -q -R . T bug-22386.v
Closed under the global context
$ rocq compile -q -R . T bug-22389.v
Closed under the global context
```

(A warning about schemes is left out.) `rocqchk -silent -o -R . T` ends with status 0 on each.

## The fix

Upstream's, in 9.3.1. For the list: V9.3.1 in place of V9.3 in the two entries.

## How Rune met it

While the guard was described in words for `rtt`, the checker of Lean and Rocq proofs (`docs/plans/language/rtt.md`, D10 and
M10), from the sources of 9.3.0. `rtt` refuses both files and keeps them as tests.
