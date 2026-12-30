# PARI/GP 2.15.4 / 2.19.1: `mspadic_unit_eigenvalue` returns the non-unit root at `p = 2` when `a_2 == 1 (mod 4)`

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/modsym.c` (`mspadic_unit_eigenvalue`, line 3760)
and produce identical wrong output.

## Summary

* **The trigger:** computing the 2-adic L-function or 2-adic BSD invariant
  (`mstooms`, `mspadicL`, `mspadicseries`, `ellpadicL`, `ellpadicbsd`) for
  an elliptic curve or modular form with good ordinary reduction at `p = 2`
  and `a_2 == 1 (mod 4)` (for elliptic curves over Q, where `|a_2| <= 2`,
  every good ordinary curve with `a_2 = +1`, such as `45a1` and `75b1`).
* **What goes wrong:** `mspadic_unit_eigenvalue` returns the non-unit root
  `alpha_bar` in `2 Z_2` (valuation `1`) instead of the 2-adic unit root
  `alpha` in `Z_2^*` (valuation `0`). As a result, `ellpadicL(E, 2, n, 0, 0)`
  returns `O(2^(n-2))` (identically zero) even on rank-0 curves with
  `L(E, 1) != 0`, and `ellpadicbsd(E, 2, n)` divides by
  `(1 - 1/alpha_bar)^2` instead of `(1 - 1/alpha)^2`, returning a
  non-rational 2-adic value with wrong valuation.
* **Required behaviour:** `mspadic_unit_eigenvalue(ap, k, 2, n)` must return
  the unique 2-adic unit root of `X^2 - ap*X + 2^(k-1) = 0`, matching the
  interpolation formula `L_2(E, 1) = (1 - 1/alpha)^2 * L(E, 1) / omega_1`
  and giving `[0, 1 + O(2^...)]` in `ellpadicbsd` for rank-0 curves with
  `Sha = 1`.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
15a1 (a_2 = -1, control):
  ellpadicL(15a1, 2, 10, 0, 0) = 2^2 + 2^5 + 2^6 + 2^7 + 2^8 + O(2^10)
  ellpadicbsd(15a1, 2, 8)      = [0, 1 + O(2^6)]
45a1 (a_2 = +1, rank 0, Sha = 1):
  L(45a1, 1) / ellbsd(45a1)    = 1.0000000000000000000000000000000000000
  ellpadicL(45a1, 2, 10, 0, 0) = O(2^8)  (expected 2^2 + 2^6 + O(2^10))
  ellpadicbsd(45a1, 2, 8)      = [0, 2^4 + 2^5 + 2^6 + 2^7 + 2^8 + O(2^10)]  (expected [0, 1 + O(2^6)])
75b1 (a_2 = +1, rank 0, Sha = 1):
  L(75b1, 1) / ellbsd(75b1)    = 0.99999999999999999999999999999999999999
  ellpadicL(75b1, 2, 10, 0, 0) = O(2^8)  (expected 2^3 + 2^7 + O(2^10))
  ellpadicbsd(75b1, 2, 8)      = [0, 2^4 + 2^5 + 2^6 + 2^7 + 2^8 + O(2^9)]  (expected [0, 1 + O(2^5)])
```

Direct calls to `mspadic_unit_eigenvalue(stoi(ap), 2, gen_2, 10)` in
`libpari` 2.19.1:

| `ap` | `ap mod 4` | `mod4(ap)` | `Zp_sqrt(D)` | `mod4(sqrtD)` | Unpatched `valp(a)` | Patched `valp(a)` |
|---|---:|---:|---:|---:|---:|---:|
| `-3` | `1` | `3` | `1` | `1` | `1` (WRONG) | `0` |
| `-1` | `3` | `1` | `-843` | `3` | `0` | `0` |
| `+1` | `1` | `1` | `-843` | `3` | `1` (WRONG) | `0` |
| `+3` | `3` | `3` | `1` | `1` | `0` | `0` |

## The cause

`src/basemath/modsym.c`, `mspadic_unit_eigenvalue` (lines 3753-3766):

```c
/* p coprime to ap, return unit root of x^2 - ap*x + p^(k-1), accuracy p^n */
GEN
mspadic_unit_eigenvalue(GEN ap, long k, GEN p, long n)
{
  GEN sqrtD, D = subii(sqri(ap), shifti(powiu(p,k-1),2));
  if (absequaliu(p,2))
  {
    n++; sqrtD = Zp_sqrt(D, p, n);
    if (mod4(sqrtD) != mod4(ap)) sqrtD = negi(sqrtD);
  }
  else
    sqrtD = Zp_sqrtlift(D, ap, p, n);
  /* sqrtD = ap (mod p) */
  return gmul2n(gadd(ap, cvtop(sqrtD,p,n)), -1);
}
```

For `(ap + sqrtD) / 2` to be odd (a 2-adic unit), we need
`ap + sqrtD == 2 (mod 4)`, i.e. `sqrtD == ap (mod 4)` as signed integers.
In PARI (`src/kernel/none/level1.h`, lines 716-741), however, `mod4(x)` is
`mod2BIL(x) & 3 = |x| & 3`, which ignores the sign of `x`, whereas
`Mod4(x) = umodi2n(x, 2)` computes the true residue `x mod 4` in `{0, 1, 2, 3}`.

For `ap = 1` and `k = 2`, `D = -7`, and `Zp_sqrt(-7, 2, 11)` returns the
negative integer `-843`, which already satisfies `-843 == 1 (mod 4)`.
Because `mod4(-843) = 843 & 3 = 3 != 1 = mod4(1)`, the code negates `sqrtD`
to `+843 == 3 (mod 4)`, so `(1 + 843) / 2 = 422` is even (the non-unit root
of valuation 1). For `ap = -3`, `mod4(-3) = 3` instead of `1`, causing the
same sign error.

## The fix

[fix.diff](fix.diff) replaces `mod4` with `Mod4` on line 3760 of
`src/basemath/modsym.c`.

**How it was tested:** `fix.diff` (along with the companion `mspadicL`
twist-sign fix) was applied to a copy of PARI 2.19.1 `src/basemath/modsym.c`
and linked against `Olinux-x86_64/libpari.so`:

* `mspadic_unit_eigenvalue(ap, 2, 2, 10)` returned a 2-adic unit
  (`valp(a) = 0`) for all odd `ap` in `[-5, 5]`;
* `repro.gp` produced `ellpadicL(45a1, 2, 10, 0, 0) = 2^2 + 2^6 + O(2^10)`,
  `ellpadicbsd(45a1, 2, 8) = [0, 1 + O(2^6)]`,
  `ellpadicL(75b1, 2, 10, 0, 0) = 2^3 + 2^7 + O(2^10)`, and
  `ellpadicbsd(75b1, 2, 8) = [0, 1 + O(2^5)]`.

## How Rune met it

During the audit of Rune's overconvergent modular symbols library
([mod_sym.sml](../../../../../lib/math/modform/mod_sym.sml)), cross-checking
2-adic L-functions and 2-adic BSD invariants on quadratic twists of `15a1`
(`45a1 = 15a1^-3` and `75b1 = 15a1^5`) against PARI/GP surfaced both this
`mod4`/`Mod4` bug and the `p = 2` twist-sign bug in `mspadicL`.
