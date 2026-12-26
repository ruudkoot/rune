# Rocq 9.3.0: the guard reduces the bodies of an inner fixpoint in the wrong context, and a closed proof of `False` passes

## Status: known upstream and mended in 9.3.1; nothing to report

[#22645](https://github.com/rocq-prover/rocq/pull/22645) (merged 2026-10-30) mends it. By Rocq's list of critical bugs it came with
#22384 in 9.3.0, was found by Sami Jawhar, and is mended in 9.2.1, 9.3.1 and 9.4. The list in the tag V9.3.0 does not have it.
9.3.1 refuses this file (run 2026-12-26). Nothing was sent to Rocq.

## Summary

* **The trigger:** a fixpoint inside a fixpoint whose body begins with a local definition from outside, where the variable before
  that definition stands for something harmless.
* **What goes wrong:** `rocq` accepts a fixpoint that does not end, and with it a proof of `False` closed under the global
  context. `rocqchk` accepts the compiled file, with no axioms and no unsafe fixpoints in its summary.
* **Required behaviour:** the outer fixpoint is refused: its call `F a` is on an argument that grows back to `n`.

## Where it happens

The Rocq Prover 9.3.0 on Linux x86-64 (Ubuntu 24.04 on WSL2):

```
$ rocq compile -q -R . T bug.v
Closed under the global context
$ rocqchk -silent -o -R . T T.bug
* Axioms: <none>
* Constants/Inductives relying on unsafe (co)fixpoints: <none>
$ echo $?
0
```

(The summary is cut to two of its lines, and a warning about a missing `Proof` is left out.) 9.3.1, on the same machine, refuses it:

```
$ rocq compile -q -R . T bug.v
File "./bug.v", line 7, characters 79-87:
Error:
Recursive definition of F is ill-formed.
...
Recursive call to F has principal argument equal to 
...
$ echo $?
1
```

## The cause

To find which arguments an inner fixpoint passes on unchanged, the guard reduces its bodies until their abstractions show. It does
so in the context outside the inner block, although the bodies stand inside it. The body of `h` begins with the outer definition
`X`. One variable is missing from the context, so `Y` is unfolded instead. `Y` has no call of `h`, so `a` counts as passed on
unchanged. The real body calls `h (S a) m'`. The walk then takes `a` to be `p` for ever and accepts `F a`.

## The fix

Upstream's: the inner bodies are reduced in the context that has the functions of the inner block.

## How Rune met it

While the guard was described in words for `rtt`, the checker of Lean and Rocq proofs (`docs/plans/language/rtt.md`, D10 and
M10), from the sources of 9.3.0. `rtt` follows the mended rule, refuses this file, and keeps it as a test.
