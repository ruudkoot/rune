# PARI/GP 2.15.4 / 2.19.1: `hgmcoef` bypasses `C_TAME0` (`Jordantameexpo`) and returns wrong values or crashes

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/hgm.c` (`hgmcoef`, line 1036) and produce identical
wrong output and errors.

## Summary

* **The trigger:** calling `hgmcoef(H, t, n)` when `n` is divisible by a
  tame prime `p` with `v_p(t) != 0` (`hgmclass(H, p, t) == C_TAME0`), for
  example `hgmcoef(hgminit([5], [1,1,1,1]), 1/2, 2)` or
  `hgmcoef(hgminit([3], [1,1]), 1/5, 5)`.
* **What goes wrong:** `hgmcoef` calls `frobpoltrunc` directly instead of
  `hgmeulerfactorlimit` (which dispatches `C_TAME0` to `Jordantameexpo`).
  Depending on `p` and `f`, this either returns wrong integers
  (`-1` and `-5` instead of `1` and `1` for `n = 2, 4` on `([5], [1,1,1,1])`
  at `t = 1/2`) or aborts with an internal inversion error
  (`impossible inverse in Fl_inv: Mod(5, 25)` on `([3], [1,1])` at
  `t = 1/5, n = 5`).
* **Required behaviour:** `hgmcoef(H, t, n)` must return the `n`-th
  Dirichlet coefficient matching `hgmcoefs(H, t, n)[n]` and the expansion
  of `1 / hgmeulerfactor(H, t, p)`.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
h1 = hgminit([5], [1,1,1,1]), t = 1/2, p = 2 (C_TAME0):
  hgmeulerfactor(h1, 1/2, 2) = -x + 1  (1/ef2 = 1 + x + x^2 + ...)
  hgmcoefs(h1, 1/2, 4)       = [1, 1, -5, 1]
  hgmcoef(h1, 1/2, 2)        = -1  (expected 1)
  hgmcoef(h1, 1/2, 4)        = -5  (expected 1)
hc = hgminit([3], [1,1]), t = 1/5, p = 5 (C_TAME0):
  hgmeulerfactor(hc, 1/5, 5) = -x + 1
  hgmcoefs(hc, 1/5, 5)[5]    = 1
  hgmcoef(hc, 1/5, 5) ERROR  = error("impossible inverse in Fl_inv: Mod(5, 25).")  (expected 1)
```

## The cause

`src/basemath/hgm.c`, `hgmcoef` (lines 1030-1039):

```c
  for (i = 1; i < lP; i++)
  {
    long e, p = itos(gel(P, i)), f = itos(gel(E, i)), c = hgmclass(hgm, p, t);
    GEN A;
    if (c == C_BAD) pari_err_IMPL("hgmcoef for bad primes");
    A = frobpoltrunc(hgm, t, c, p, f, &e);
    T = gmul(T, RgX_coeff(RgXn_inv(A, f+1), f));
  }
```

The comment above `frobpoltrunc` (line 963) explicitly notes that it only
handles good (`C_OK`), `C_TAME1`, and `C_FAKE` primes; `C_TAME0` primes are
handled by `Jordantameexpo` inside `hgmeulerfactorlimit` (lines 1098-1108),
which both `hgmeulerfactor` and `dirhgm_worker` (`hgmcoefs`) call. Because
`hgmcoef` bypasses `hgmeulerfactorlimit`, it feeds `t` with `v_p(t) != 0`
into `frobpoltrunc` -> `hgmtrace` -> `hgmHmodp2` (`Rg_to_Fl(1/5, 25)`),
which either evaluates a bogus trace or crashes in `Fl_inv` trying to invert
`p` modulo `p^2`.

## The fix

[fix.diff](fix.diff) forward-declares `hgmeulerfactorlimit` and replaces
the `frobpoltrunc` call in `hgmcoef` with
`hgmeulerfactorlimit(hgm, t, p, f, 0, &e)`.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/hgm.c` and linked against `Olinux-x86_64/libpari.so`. Running
`repro.gp` produced `hgmcoef(h1, 1/2, 2) = 1`, `hgmcoef(h1, 1/2, 4) = 1`,
and `hgmcoef(hc, 1/5, 5) = 1`, matching `hgmcoefs` and `hgmeulerfactor`.

## How Rune met it

During the audit of Rune's hypergeometric motives library
([hgm.sml](../../../../../lib/math/lfun/hgm.sml)), cross-checking single
coefficients (`hgmcoef`) against `hgmcoefs` and `hgmeulerfactor` at tame
primes `v_p(t) != 0` surfaced the discrepancy and `Fl_inv` crash in PARI/GP.
