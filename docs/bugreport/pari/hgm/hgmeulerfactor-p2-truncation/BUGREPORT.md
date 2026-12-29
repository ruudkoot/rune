# PARI/GP 2.15.4 / 2.19.1: `hgmeulerfactor` truncates high-degree Euler factors at `p = 2`

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/hgm.c` (`hgmeulerfactor`, line 1119) and produce
identical truncated polynomials.

## Summary

* **The trigger:** calling `hgmeulerfactor(H, t, 2)` for a hypergeometric
  motive of degree `d >= 10` (with `2` not dividing `BAD` and `t` odd,
  i.e. `C_TAME1`, where `Efuneq` is called with degree `d - 2`).
* **What goes wrong:** `hgmeulerfactor` sets the truncation bound to
  `B = (long)(DEG * log(p)) + 1`. Because `log(2) ~ 0.693 < 1`, for
  `DEG >= 10` we have `B < DEG - 2`, so `Efuneq` silently drops the top
  term(s) of the Euler factor before multiplying by the tame linear factor
  `T`. For `DEG = 12` (odd weight, true Euler factor degree `11`),
  `hgmeulerfactor` returns a polynomial of degree `10` with a wrong leading
  coefficient.
* **Required behaviour:** `hgmeulerfactor(H, t, p)` must return the full
  local Euler factor polynomial without truncation.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp). Both motives use `N == 1 (mod 4)` and
`t = 5 == 1 (mod 4)` so the separate `p = 2` Teichmuller bug does not
trigger; every returned coefficient is an integer, isolating the truncation.

```
$ gp -q -f < repro.gp
hgminit([13], [1^12]), t = 5, p = 2:
  poldegree(P) = 10  (expected 11)
  P = -17451448556060672*x^10 + 102804337197056*x^9 + 6894496251904*x^8 + 95927926784*x^7 + 7324532736*x^6 - 21814272*x^5 + 4649152*x^4 - 24088*x^3 + 1366*x^2 + x + 1
hgminit([5, 5, 5], [1^12]), t = 5, p = 2:
  poldegree(P2) = 10  (expected 11)
  P2 = -17451448556060672*x^10 + 102804337197056*x^9 + 503584915456*x^8 - 305315971072*x^7 + 2798092288*x^6 - 64863232*x^5 + 50368*x^4 - 71704*x^3 + 1366*x^2 + x + 1
```

## The cause

`src/basemath/hgm.c`, `hgmeulerfactor` (lines 1111-1122):

```c
GEN
hgmeulerfactor(GEN hgm, GEN t, long p, GEN* pE)
{
  pari_sp av = avma;
  long e, B;
  GEN P;
  if (!checkhgm(hgm)) pari_err_TYPE("hgmeulerfactor", hgm);
  if (!is_rational_t(typ(t))) pari_err_TYPE("hgmeulerfactor",t);
  if (hgm_get_SWAP(hgm)) t = ginv(t);
  B = (long)(hgm_get_DEG(hgm) * log(p)) + 1;
  P = gc_GEN(av, hgmeulerfactorlimit(hgm, t, p, B, 1, &e));
  if (pE) *pE = stoi(e);
  return P;
}
```

The third numeric parameter `d` of `hgmeulerfactorlimit` (passed on to
`frobpoltrunc` and `Efuneq`) is the maximum polynomial degree `B` to retain
(in `dirhgm_worker`, line 2202, it is `ulogint(X, p)`, the largest exponent
`k` with `p^k <= X`). Multiplying `DEG` by `log(p)` has no mathematical
meaning here: for `p >= 3`, `log(p) > 1.098 > 1` accidentally keeps
`B >= DEG`, hiding the bug, whereas for `p = 2`, `log(2) ~ 0.693 < 1`
makes `B < DEG` for every `DEG >= 4` and makes `B < DEG - 2` (truncating
`Efuneq` in the `C_TAME1` branch at line 986) for every `DEG >= 10`.
For `DEG = 12, p = 2`, `B = (long)(12 * 0.693147) + 1 = 9 < 10 = DEG - 2`,
so `Efuneq` sets `j = d - B = 1`, dropping the `x^10` term of the degree-10
factor before multiplying by `T = 1 - 32*x`.

## The fix

[fix.diff](fix.diff) sets `B = hgm_get_DEG(hgm);` on line 1119 of
`src/basemath/hgm.c`.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/hgm.c` and linked against `Olinux-x86_64/libpari.so`. Running
`repro.gp` produced degree-11 polynomials for both motives, with exact
leading term `2^60 * x^11 = 1152921504606846976*x^11`:

```
hgminit([13], [1^12]), t = 5, p = 2:
  poldegree(P) = 11  (expected 11)
  P = 1152921504606846976*x^11 + 18577348462903296*x^10 + 102804337197056*x^9 + 6894496251904*x^8 + 95927926784*x^7 + 7324532736*x^6 - 21814272*x^5 + 4649152*x^4 - 24088*x^3 + 1366*x^2 + x + 1
```

## How Rune met it

During the audit of Rune's hypergeometric motives library
([hgm.sml](../../../../../lib/math/lfun/hgm.sml)), inspecting
`src/basemath/hgm.c` while checking `hgmeulerfactor` at `p = 2` flagged the
`DEG * log(p)` bound on line 1119, which truncates `C_TAME1` Euler factors
starting at degree 10.
