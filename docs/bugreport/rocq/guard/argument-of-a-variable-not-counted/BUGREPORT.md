# Rocq 9.3.1: the guard overlooks an inner function that is the argument of a variable, and stops with an anomaly or refuses a good definition

## Status: not reported

No report of it was found upstream on 2026-12-26. Rocq's master of 2026-12-24 (3e800caf0b) has the same line, and none of the open
pull requests about the guard that we read changes it. It lets nothing false through: the two effects below are both refusals.

## Summary

* **The trigger:** a fixpoint `g` inside a fixpoint `f`, where the body of `g` has a variable applied to `g` itself (`h g`) or to a
  call of `g` (`v (g k m')`).
* **What goes wrong:** for `h g`, Rocq stops with `Anomaly "Uncaught exception Failure("List.skipn")."`. For `v (g k m')`, it
  refuses a definition that it accepts with a constructor in the place of `v`, and also with `v (S (g k m'))`.
* **Required behaviour:** no anomaly for the first (`bug_anomaly.v`), and the second (`bug_refused.v`) accepted like its two neighbours.

## Where it happens

The Rocq Prover 9.3.0 and 9.3.1 on Linux x86-64 (Ubuntu 24.04 on WSL2), with the same answers:

```
$ rocq compile -q bug_anomaly.v
File "./bug_anomaly.v", line 11, characters 2-272:
Error: Anomaly "Uncaught exception Failure("List.skipn")."
Please report at http://rocq-prover.org/bugs/.
$ rocq compile -q bug_refused.v
File "./bug_refused.v", line 29, characters 2-238:
Error:
Recursive definition of f is ill-formed.
...
Recursive call to f has not enough arguments.
```

In `bug_anomaly.v` the inner function alone is accepted (`alone`); only inside `f` does the anomaly come. With `Unset Guard
Checking` both files compile, and their functions compute.

By its source 9.2.0 has the line too; it was not run.

## The cause

To check an inner fixpoint, the guard counts the arguments that it passes on unchanged (`find_uniform_parameters` in
`kernel/inductive.ml`), and then takes that many arguments away from each of its calls (`drop_uniform_parameters`). The two do not go
through the terms alike. For the arguments of a variable, the count has

```
let fold accu c = fold_constr_with_binders succ aux k accu c in
let nuniformparams = List.fold_left fold nuniformparams l in
```

which looks at the parts of each argument `c`, and not at `c` itself.

* If `c` is `g`, it has no parts, and the mention is not seen. The count stays above 0. The second function does see it, and takes
  arguments from a `g` that has none: `List.skipn` fails.
* If `c` is `g k m'`, its parts are `g`, `k` and `m'`. The `g` is seen without its arguments, so the count becomes 0, although `k`
  is passed on unchanged. The guard then no longer knows that `k` is `f`, and refuses `f` as the argument of `g`.

The lines came with [#21798](https://github.com/rocq-prover/rocq/pull/21798), which mended a proof of `False` (#21797).

## The fix

Look at the argument itself:

```
let fold accu c = aux k accu c in
```

A bare `g` then gives the count 0, as it does everywhere else, and `g k m'` is counted as the call that it is. This was not tried.
A higher count can also make the guard refuse what it accepts today, where the call that matters is reduced away. By our reading of the
rules this term, accepted by 9.3.1, is one:

```
Definition t := fix f (n : nat) {struct n} : nat := (fun _ => 0)
  ((fix g (a b m : nat) {struct m} : nat := match m with 0 => f a | S m' => g a (g a b m') m' end) n 0 1).
```

## How Rune met it

While the guard was described in words for `rtt`, the checker of Lean and Rocq proofs (`docs/plans/language/rtt.md`, D10 and
M10), from Rocq's sources; the case written for the description gave the anomaly. `rtt` follows Rocq in both: it refuses the two
definitions, and keeps them as tests.
