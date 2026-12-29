# PARI/GP 2.15.4 / 2.19.1: HGM functions mishandle `SWAP` duality when `0` is in `alpha`

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
bugs in `src/basemath/hgm.c` (lines 1171, 1520, 2189, 2214) and produce
identical wrong output.

## Summary

* **The trigger:** any hypergeometric motive `H = hgminit(A, B)` where
  `0` belongs to `alpha` (e.g. `hgminit([1, 1, 1, 1], [5])`), which causes
  `initab` (`src/basemath/hgm.c:218`) to swap `alpha` and `beta` internally
  and set the `SWAP = 1` flag so that parameter `t` represents `1/t` on the
  stored canonical motive.
* **What goes wrong:** four functions in `src/basemath/hgm.c` handle `SWAP`
  inconsistently:
  1. `hgmparams(H)` returns `M` instead of `1/M` (line 1520).
  2. `eulfactameinit(hgm, v)` negates `v = -v` (line 1171) even though its
     caller `hgmeulerfactor` already inverted `t = ginv(t)` (line 1118),
     inverting the sign of `v` twice and returning the wrong tame Euler
     factor (`1` instead of `-x + 1` for `hgmeulerfactor(h2, 2, 2)`).
  3. `hgmcoefs(H, t, n)` omits `if (hgm_get_SWAP(hgm)) t = ginv(t);`
     (line 2214), so it computes coefficients for `1/t` instead of `t` and
     directly contradicts `hgmcoef(H, t, n)` (`a_7 = 35` vs `-10`).
  4. `lfunhgm(H, t)` omits `SWAP` handling (line 2189), causing
     `lfunhgm(h2, 2)` to loop indefinitely in `lfunhgmwild` searching for
     wild factors with inconsistent Euler factors.
* **Required behaviour:** for dual motives `h1 = hgminit([5], [1,1,1,1])`
  and `h2 = hgminit([1,1,1,1], [5])`, `hgmparams(h2)[4]` must be
  `1 / hgmparams(h1)[4] = 1/3125`, and `hgmeulerfactor(h2, 2, p)`,
  `hgmcoef(h2, 2, n)`, `hgmcoefs(h2, 2, n)`, and `lfunhgm(h2, 2)` must
  agree with the corresponding calls on `(h1, 1/2)`.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
1. hgmparams (M should invert to 1/3125):
  hgmparams(h1) = [4, 3, [x^3 + x^2 + x + 1, 0], 3125]
  hgmparams(h2) = [4, 3, [x^3 + x^2 + x + 1, 0], 3125]  (expected M = 1/3125)
2. hgmeulerfactor at tame prime p = 2 (double sign flip in eulfactameinit):
  hgmeulerfactor(h1, 1/2, 2) = -x + 1
  hgmeulerfactor(h2, 2, 2)   = 1  (expected -x + 1)
3. hgmcoefs ignores SWAP (contradicts hgmcoef and dual h1):
  hgmcoefs(h1, 1/2, 10) = [1, 1, -5, 1, 0, -5, -10, 1, -20, 0]
  hgmcoefs(h2, 2, 10)   = [1, 1, -5, 1, 0, -5, 35, 1, -20, 0]  (expected a_7 = -10)
  hgmcoef(h2, 2, 7)     = -10
4. lfunhgm(h1, 1/2): cond = 5000, rootno = -1, feq = -133
   (Unpatched lfunhgm(h2, 2) hangs indefinitely in lfunhgmwild.)
```

## The cause

In `src/basemath/hgm.c`:

* `initab` (lines 214-219) swaps `a` and `b` and sets `SWAP = 1` whenever
  `0` appears in `a`, storing the canonical (`0 in beta`) motive with
  `MVALUE = E2exp(a) / E2exp(b)`.
* `hgmparams` (lines 1511-1523) returns `hgm_get_MVALUE(hgm)` directly
  without checking `hgm_get_SWAP(hgm)`.
* `hgmeulerfactor` (line 1118) already inverts `t` when `SWAP = 1` before
  calling `hgmeulerfactorlimit` -> `Jordantameexpo` -> `eulfactameinit`.
  Then `eulfactameinit` (line 1171) executes `if (hgm_get_SWAP(hgm)) v = -v;`
  a second time, selecting `gel(C, 1)` (`[5]`) instead of `gel(C, 2)`
  (`[1,1,1,1]`) for `v = Q_lval(1/2, 2) = -1`.
* `hgmcoefs` (lines 2208-2216) passes `t` to `_dirhgm_worker` without
  checking `hgm_get_SWAP(hgm)`.
* `lfunhgm` (lines 2185-2190) calls `lfunhgm_i` without handling `SWAP`.
  Note that `lfunhgm_i` stores `[hgm, t]` inside the `t_LFUN_HGM` object
  (line 2152) and `lfunhgmwild` writes `[t, PPOL]` back into it (line 2171),
  which `src/basemath/lfunutils.c` later passes to `hgmcoefs` (line 2812)
  and `hgmeulerfactor` (line 286). Therefore `lfunhgm` must invert `t` and
  clear `SWAP` on a shallow copy of `hgm` so internal and `lfunutils.c`
  callers do not invert `t` a second time.

## The fix

[fix.diff](fix.diff) makes four targeted changes in `src/basemath/hgm.c`:

1. Removes the duplicate `if (hgm_get_SWAP(hgm)) v = -v;` in `eulfactameinit`.
2. Inverts `M` in `hgmparams` when `hgm_get_SWAP(hgm)` is set.
3. Inverts `t` and clears `SWAP` on a shallow copy of `hgm` in `lfunhgm`.
4. Inverts `t` in `hgmcoefs` when `hgm_get_SWAP(hgm)` is set.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/hgm.c` and linked against `Olinux-x86_64/libpari.so`:

* `hgmparams(h2)` returned `[4, 3, [x^3 + x^2 + x + 1, 0], 1/3125]`;
* `hgmeulerfactor(h2, 2, 2)` returned `-x + 1`;
* `hgmcoefs(h2, 2, 10)` matched `hgmcoefs(h1, 1/2, 10)` (`a_7 = -10`);
* `lfunhgm(h2, 2)` returned immediately with `cond = 5000, rootno = -1,
  lfuncheckfeq = -133`, and `lfun(L2, 3) = 0.84425660823094343572589215684078364527`,
  matching `lfunhgm(h1, 1/2)` to all 38 decimal digits.

## How Rune met it

During the audit of Rune's hypergeometric motives library
([hgm.sml](../../../../../lib/math/lfun/hgm.sml)), testing swap-duality
invariants between `hgminit([5], [1,1,1,1])` at `t = 1/2` and
`hgminit([1,1,1,1], [5])` at `t = 2` against PARI/GP exposed all four
inconsistencies.
