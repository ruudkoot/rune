# PARI/GP 2.15.4 / 2.19.1: `ellpadicbsd` omits the minimal-model period scale factor `u` on quadratic twists

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/ellpadic.c` (`ellpadicbsd`, lines 923-969) and
produce identical wrong output.

## Summary

* **The trigger:** calling `ellpadicbsd(E, p, n, D)` for a quadratic twist
  `E^D` whose global minimal model has scale factor `u > 1` relative to
  `elltwist(E_0, D_1)` (where `E_0` is the minimal twist of `E` and
  `D_1 = coredisc(D * D_0)`). This also triggers when calling
  `ellpadicbsd(E_D, p, n)` with **no** `D` argument on any curve `E_D` that
  is not its own minimal twist (e.g. `11a1^8`, `11a1^56`, `37b1^-8`,
  `32a1^8`, `48a1^13`), because `ellpadicbsd` internally replaces `E_D` by
  its minimal twist `E_0` and sets `D = ellminimaltwistcond(E_D)`.
* **What goes wrong:** the leading coefficient returned by `ellpadicbsd` is
  multiplied by an extraneous factor of `u` (commonly `2` or `4`).
* **Required behaviour:** `ellpadicbsd(E, p, n, D)` must return
  `[r, Sha(E^D) * Reg_p(E^D)]` matching the `p`-adic BSD conjecture for the
  global minimal model of `E^D`.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
11a1^8 (rank 1, Sha = 1, u = 2):
  ellpadicbsd(11a1, 5, 5, 8)   = [1, 3*5^2 + O(5^4)]
  ellpadicbsd(11a1^8, 5, 5)    = [1, 3*5^2 + O(5^4)]
  ellpadicregulator(11a1^8, P) = 4*5^2 + 2*5^3 + 3*5^5 + 3*5^6 + O(5^7)
  bsd / reg                    = 2 + O(5^2)  (expected 1)
11a1^56 (rank 0, Sha = 1, u = 2):
  analytic Sha                 = 1.0000000000000000000000000000000000000
  ellpadicbsd(11a1, 5, 5, 56)  = [0, 2 + O(5^2)]  (expected [0, 1 + O(5^2)])
  ellpadicbsd(11a1^56, 5, 5)   = [0, 2 + O(5^2)]  (expected [0, 1 + O(5^2)])
37b1^-8 (rank 0, Sha = 1, u = 2):
  analytic Sha                 = 1.0000000000000000000000000000000000000
  ellpadicbsd(37b1, 3, 5, -8)  = [0, 2 + O(3^3)]  (expected [0, 1 + O(3^3)])
32a1^8 (rank 0, Sha = 1, u = 4):
  analytic Sha                 = 0.99999999999999999999999999999999999999
  ellpadicbsd(32a1, 5, 4, 8)   = [0, 4 + O(5^5)]  (expected [0, 1 + O(5^5)])
48a1^13 (rank 0, Sha = 4, u = 2):
  analytic Sha                 = 4.0000000000000000000000000000000000000
  ellpadicbsd(48a1, 5, 4, 13)  = [0, 3 + 5 + O(5^5)]  (expected [0, 4 + O(5^5)])
```

| Curve (`E^D`) | `p` | Rank | Analytic `Sha` | Scale `u` | Unpatched `ellpadicbsd` | Patched `ellpadicbsd` |
|---|---:|---:|---:|---:|---|---|
| `11a1^8` | `5` | `1` | `1` | `2` | `2 * Reg_5` | `1 * Reg_5` |
| `11a1^56` | `5` | `0` | `1` | `2` | `2 + O(5^2)` | `1 + O(5^2)` |
| `37b1^-8` | `3` | `0` | `1` | `2` | `2 + O(3^3)` | `1 + O(3^3)` |
| `32a1^8` | `5` | `0` | `1` | `4` | `4 + O(5^5)` | `1 + O(5^5)` |
| `48a1^13` | `5` | `0` | `4` | `2` | `8 + O(5^5)` | `4 + O(5^5)` |

## The cause

`src/basemath/ellpadic.c`, `ellpadicbsd` (lines 923-969):

```c
  D0 = ellminimaltwistcond(E); if (isint1(D0)) D0 = NULL;
  if (D0) { E = elltwist(E, D0); D = D? coredisc(mulii(D, D0)): D0; }
  W = ellpadicL_symbol(E, p, gen_0, D);
  ED = D? elltwist(E, D): E;
  ED = ellanal_globalred_all(ED, NULL, &ND, &tam);
...
  C = mulii(tam, mpfact(r));
  if (D) C = gmul(C, get_Euler(ED, D));
  C = gdiv(sqru(torsion_order(ED)), C);
```

Inside `ellpadicL_symbol`, `msfromell(E, sign)` normalizes the modular symbol
by `ellQtwist_bsdperiod(E_min, sgn(D))` (`src/basemath/modsym.c:3177`,
`src/basemath/elliptic.c:4302`), where `E_min` is the global minimal model
of `E`.

For any minimal model `E_min` and fundamental discriminant `D != 1`, the
naive twist `E_tw = elltwist(E_min, D)` has real period
`omega_1(E_tw) = |ellQtwist_bsdperiod(E_min, sgn(D))| / sqrt(|D|)` and the
same number of real components `c_infty(E_tw) = c_infty(E_min)` for both
signs of `D` and both signs of `disc(E_min)`. Reducing `E_tw` to its global
minimal model `ED = ellminimalmodel(E_tw, &v)` applies a coordinate change
`[u, r, s, t]` that multiplies the Neron differential and real period by `u`:

```
omega_1(ED) = u * |ellQtwist_bsdperiod(E_min, sgn(D))| / sqrt(|D|).
```

Therefore `ellpadicL(E, p, n, 0, r, D)` interpolates
`u * L(E, chi_D, 1) / omega_1(ED)` rather than `L(E, chi_D, 1) / omega_1(ED)`.
Because `ellpadicbsd` discards the change-of-model factor `u` (passing `NULL`
to `ellanal_globalred_all` and not minimizing `E` before twisting), the
returned BSD value is too large by a factor of `u`. When `4 | D`, `elltwist`
scales `disc` by `D^6` (`2^12` or `2^18`), so `u` is routinely `2` or `4`.

## The fix

[fix.diff](fix.diff) minimizes `E` after applying `D0`, computes
`ED = ellminimalmodel(elltwist(E, D), &v)` when `D != NULL` to obtain the
exact scale factor `u = gel(v, 1)`, and includes `u` in the denominator `C`
(`C = gmul(C, gmul(get_Euler(ED, D), u))`).

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/ellpadic.c` and linked against `Olinux-x86_64/libpari.so`.
Every curve in `repro.gp` (including both `ellpadicbsd(E, p, n, D)` and
`ellpadicbsd(E^D, p, n)` on rank-0 and rank-1 twists with `u = 2` and
`u = 4`) returned the exact expected `Sha` or `Reg_p`.

## How Rune met it

During the audit of Rune's overconvergent modular symbols library
([mod_sym.sml](../../../../../lib/math/modform/mod_sym.sml)), cross-checking
`ellpadicbsd` on `11a1^8`, `11a1^56`, and `37b1^-8` against analytic `Sha`
and `ellpadicregulator` showed a consistent factor-of-2 discrepancy in
PARI/GP.
