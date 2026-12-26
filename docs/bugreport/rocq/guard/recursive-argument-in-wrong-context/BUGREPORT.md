# Rocq 9.3.0: the guard reads the type of a recursive argument in the wrong context, and a closed proof of `False` passes

## Status: known upstream and mended in 9.3.1; nothing to report

Two faults meet in this program. Others found and reported both before we met them:

| | Fault A | Fault B |
|---|---|---|
| Upstream | [#22759](https://github.com/rocq-prover/rocq/issues/22759), mended by [#22762](https://github.com/rocq-prover/rocq/pull/22762) (merged 2026-11-11) | [#22763](https://github.com/rocq-prover/rocq/pull/22763) (merged 2026-11-12) |
| Since, by Rocq's list | 9.3.0, with #22384 | 8.8 |
| Mended in, by Rocq's list | 9.2.1, 9.3.1, 9.4 | 9.2.1, 9.3.1, 9.4 |
| Found by, by Rocq's list | Axel Mierczuk, Spencer Michaels | Pierre-Marie Pédrot |

Nothing was sent to Rocq. Rocq's list of critical bugs in the tag V9.3.0 has neither fault; the one in V9.3.1 has both. 9.3.1
refuses this file (run 2026-12-26).

## Summary

* **The trigger:** a fixpoint whose recursive argument is not the first, with a type that computes on an earlier parameter,
  and a match applied to several arguments whose return type has a function type before the recursive argument's domain.
* **What goes wrong:** `rocq` accepts a fixpoint that does not end, and with it a proof of `False` closed under the global
  context. `rocqchk` accepts the compiled file, with no axioms and no unsafe fixpoints in its summary.
* **Required behaviour:** the fixpoint is refused, since its recursive call is not on a smaller argument.

## Where it happens

The Rocq Prover 9.3.0 on Linux x86-64 (Ubuntu 24.04 on WSL2):

```
$ rocq compile -q -bytecode-compiler no -R . T bug.v
Closed under the global context
$ rocqchk -silent -o -R . T T.bug
* Axioms: <none>
* Constants/Inductives relying on unsafe (co)fixpoints: <none>
$ echo $?
0
```

(The summary is cut to two of its lines.) Without `-bytecode-compiler no` the compile stops with an anomaly,
`File "kernel/genlambda.ml", line 644: Assertion failed`. That is no second bug. The bytecode compiler looks the same type up in the
right context, where it is stuck on `b`, and asserts that this cannot happen.

9.3.1, on the same machine, refuses the file, with the option and without it:

```
$ rocq compile -q -R . T bug.v
File "./bug.v", line 4, characters 31-300:
Error:
Recursive definition of F is ill-formed.
...
Recursive definition on "if b then Loop else T"
which should be a recursive inductive type.
...
$ echo $?
1
```

## The cause

**A.** The guard reduces the type of the recursive argument in the context of the block, without the parameters that come before
the argument. The index of the parameter `b` then points at the outer `u := true`, and `if b then Loop else T` is taken for `Loop`.

**B.** A match applied to several arguments restricts what is known of each by the domains of its return type. If a domain is a
function type, the variables of its own arguments stay in the context for the domains that follow. The index of `b0` then points
at `c := true` in the arity of `J`, and the argument keeps the size it had as a `Loop`.

Together, `n` counts as a `Loop`, all of whose constructors' arguments are smaller. It is a `T`, whose first constructor holds an
impredicative function that may return `n` itself. By Rocq's list, B alone contradicts propositional extensionality and gives no
closed proof of `False`.

## The fix

Upstream's: the type is reduced in the context with the earlier parameters (A), and the enlarged context serves the domain at
hand only (B).

## How Rune met it

While the guard was described in words for `rtt`, the checker of Lean and Rocq proofs (`docs/plans/language/rtt.md`, D10 and
M10), from the sources of 9.3.0. `rtt` follows the mended rules, refuses this file, and keeps it as a test.
