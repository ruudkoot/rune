# PARI/GP 2.15.4 / 2.19.1: `lfunhgmispole` treats negative moments `M <= -1/2` as a pole of `L(H, t, s)`

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/hgm.c` (`lfunhgmispole`, line 2139) and produce
identical wrong output.

## Summary

* **The trigger:** calling `lfunhgm(H, t)` on an even-weight (`WT` even,
  `k = WT + 1` odd) hypergeometric motive whose normalized first moment
  `M = mean(a_p / p^(WT/2))` over the first 40 primes (excluding `p | t`
  and `BAD`) is negative with `M <= -1/2` (for example `hgminit([2], [1])`
  at `t = 1/2788`, which is the primitive quadratic Dirichlet character
  `kronecker(-2787, .)`).
* **What goes wrong:** `lfunhgmispole` checks `gexpo(M) > -2` (i.e.
  `|M| >= 1/2`) without checking `gsigne(M) > 0`. It therefore falsely
  reports a pole at `s = (k + 1) / 2`. For degree-1 motives, `lfunhgm_i`
  then immediately replaces the entire L-function with Riemann zeta
  (`conductor = 1`, `pole = 1`), failing `lfuncheckfeq`.
* **Required behaviour:** a pole at `s = (k + 1) / 2` corresponds to a
  positive mean (`M ~ +1`), never a negative mean (`M <= -1/2`). For
  `lfunhgm(hgminit([2], [1]), 1/2788)`, PARI must return the L-function of
  `kronecker(-2787, .)` with conductor `2787`, no pole, and a satisfied
  functional equation.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
hgmcoefs matches kronecker(-2787, n) for n = 1..20: 1
Mean of a_p over first 39 odd primes: -0.51282051282051282051282051282051282051  (|mean| >= 0.5, negative!)
lfunhgm(h, 1/2788):
  conductor    = 1  (expected 2787)
  root number  = 1
  pole data    = 1  (expected none)
  lfuncheckfeq = -1  (expected < -100)
```

## The cause

`src/basemath/hgm.c`, `lfunhgmispole` (lines 2132-2140):

```c
/* Heuristic guess: is there a pole ? */
static long
lfunhgmispole(GEN H, GEN t, long nb)
{
  pari_sp av = avma;
  GEN M;
  if (!nb) nb = 40;
  M = hgmmoments(H, t, gen_1, nb);
  return gc_bool(av, gexpo(M) > -2);
}
```

In PARI, `gexpo(M)` returns `floor(log_2(|M|))`, ignoring the sign of `M`.
Thus `gexpo(M) > -2` tests `|M| >= 1/2` rather than `M >= 1/2`. For
`D = -2787` (`t = 1/2788`, since `1 - 1/t = -2787`), 29 of the first 39 odd
primes satisfy `kronecker(-2787, p) = -1`, giving `M = -20/39 ~ -0.5128`,
whose binary exponent is `-1 > -2`. `lfunhgm_i` (lines 2154-2164) then sees
`pole == 1` and `degree == 1` and unconditionally short-circuits to
`zeta(s)` (`conductor = 1`, `pole = 1`).

## The fix

[fix.diff](fix.diff) checks `gsigne(M) > 0 && gexpo(M) > -2` on line 2139
of `src/basemath/hgm.c`.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/hgm.c` and linked against `Olinux-x86_64/libpari.so`. Running
`repro.gp` produced:

```
lfunhgm(h, 1/2788):
  conductor    = 2787  (expected 2787)
  root number  = 1
  pole data    = none  (expected none)
  lfuncheckfeq = -130  (expected < -100)
```

## How Rune met it

During the audit of Rune's hypergeometric motives library
([hgm.sml](../../../../../lib/math/lfun/hgm.sml)), reviewing the pole-detection
heuristic in `src/basemath/hgm.c` flagged the unsigned `gexpo(M) > -2` check
in `lfunhgmispole`, which was then reproduced directly on `D = -2787`.
