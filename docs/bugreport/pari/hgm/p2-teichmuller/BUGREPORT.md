# PARI/GP 2.15.4 / 2.19.1: HGM `p = 2` Teichmuller lift errors in `hgmH`, `get_teich`, and `Jordantame` produce non-integer Euler factors and wrong Weil roots

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/hgm.c` (`get_teich` line 644, `hgmH` line 820, and
`Jordantame` line 1156) and produce identical wrong output.

## Summary

* **The trigger:** computing Euler factors or Dirichlet coefficients at
  `p = 2` (`hgmeulerfactor`, `hgmcoef`, `hgmcoefs`, `lfunhgm`) for a
  hypergeometric motive with `2` not dividing `BAD`, in any of three cases:
  1. `C_TAME1` (`t` odd) with `t == 3 (mod 4)` (e.g. `t = 3` vs `t = 5`);
  2. `C_TAME1` with any cyclotomic parameter `N` in `VPOLGA` whose odd part
     satisfies `N0 == 3 (mod 4)` (e.g. `N = 3, 7, 11, 15`), even when
     `t == 1 (mod 4)`;
  3. `C_TAME0` (`v_2(t) != 0`, `m > 1` dividing `v_2(t)`) with the odd part
     `t0` of `t` satisfying `t0 == 3 (mod 4)` (e.g. `t = 24 = 2^3 * 3` vs
     `t = 40 = 2^3 * 5` on `hgminit([3], [1,1])`).
* **What goes wrong:**
  * In cases 1 and 2, the 2-adic Frobenius traces violate Deligne's Weil
    bounds, Euler factors at `t = 3` and `t = 5` disagree despite having
    the same reduction `1 mod 2`, and `RgXn_expint` emits **non-integer
    rational coefficients** with denominator `3` in both `hgmeulerfactor`
    and `hgmcoefs` (e.g. `a_8 = 31753/3` on `([5,5], [1^8])` at `t = 3`, and
    `106688/3*x^4 - 9544/3*x^3` on `([15], [1^8])` at `t = 5`).
  * In case 3, `hgmeulerfactor(hgminit([3], [1,1]), 24, 2)` returns `1`
    instead of `2*x^2 + 1`.
* **Required behaviour:** Euler factors at `p = 2` must be integer Weil
  polynomials whose roots have the expected motivic weights, and for odd
  weight `WT` must depend only on `t mod 2` (or `v_2(t)` in `Jordantame`).

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f < repro.gp
1. hgmH at p = 2 (N = 5 == 1 mod 4; t = 3 vs t = 5 both == 1 mod 2):
  hgmeulerfactor(h8c, 5, 2) = -16777216*x^7 + 917504*x^6 - 14336*x^5 + 12864*x^4 - 344*x^3 + 86*x^2 + x + 1
  hgmeulerfactor(h8c, 3, 2) = -16777216*x^7 + 917504*x^6 - 1325056*x^5 + 464576/3*x^4 - 23560/3*x^3 + 1366*x^2 + x + 1
  hgmcoefs(h8c, 3, 16)[8]   = 31753/3  (expected 515)
2. get_teich at p = 2 (N = 7 == 3 mod 4; even at t = 5 == 1 mod 4):
  hgmeulerfactor(h6, 5, 2)  = -4096*x^5 + 384*x^4 - 520*x^3 + 150*x^2 + x + 1
  log_2(|1/root|)           = [2.0000000000000000000000000000000000000, 3.6620000000000000000000000000000000000, 3.6620000000000000000000000000000000000, 1.3380000000000000000000000000000000000, 1.3380000000000000000000000000000000000]
  hgmeulerfactor(h8, 5, 2)  = -16777216*x^7 + 917504*x^6 - 14336*x^5 + 106688/3*x^4 - 9544/3*x^3 + 86*x^2 + x + 1
3. Jordantame at p = 2 (t = 24 = 2^3*3 vs t = 40 = 2^3*5):
  hgmeulerfactor(hc, 24, 2) = 1  (expected 2*x^2 + 1)
  hgmeulerfactor(hc, 40, 2) = 2*x^2 + 1
```

## The cause

In PARI, `teich(x + O(2^d))` and `Zp_teichmuller(x, 2, d, 2^d)` implement the
2-adic Teichmuller character `(Z/4Z)^* -> {+1, -1}`, returning `-1` whenever
`x == 3 (mod 4)`. In the Gross-Koblitz / Beukers-Cohen-Mellit trace formula
over `F_{p^f}`, however, the multiplicative Teichmuller lift of `F_p^*` takes
values in the `(p - 1)`-th roots of unity, which for `p = 2` is `{+1}` only
(every odd integer reduces to `1` in `F_2^*`).

Three sites in `src/basemath/hgm.c` overlook this at `p = 2` (note that
`hgmU` at line 1261 already guards `t = p == 2? gen_1: ...`):

1. `hgmH` (line 820):
   ```c
   z = Rg_to_Fp(t, q);
   z = Zp_teichmuller(z, utoipos(p), dfp, q);
   ```
   When `p = 2` and `t == 3 (mod 4)`, `z = -1`, so `hgmH` evaluates
   `C(-1) / (1 - 2^f)` modulo `2^dfp`. Unlike `C(1)`, `C(-1)` is not
   divisible by `1 - 2^f`, producing bogus centered residues (such as
   `-2731 == -1/3 (mod 2^13)`) that break `t_3 == t_1^3 (mod 3)` and cause
   `RgXn_expint` to emit fractions with denominator `3`.

2. `get_teich` (line 644):
   ```c
   gel(v,N) = Qp_sqrtn(gdivsg(N0, teich(gaddsg(N0,ZP))), Q, NULL);
   ```
   Here `Q = (p^f - 1) / (p - 1) = 2^f - 1` is odd. For `p = 2` and
   `N0 == 3 (mod 4)`, `teich(N0 + O(2^dfp)) = -1`, so `Qp_sqrtn` computes
   the `Q`-th root of `-N0` instead of `+N0`. Since `Q` is odd, the true
   `Q`-th root of `+N0` in `Z_2^*` is `-Qp_sqrtn(-N0, Q)` (`gneg(r)`). The
   missing sign corrupts `gapnpow` whenever `N0 == 3 (mod 4)`.

3. `Jordantame` (line 1156):
   ```c
   T = teich(gadd(t0, ZP)); P = pol_1(0);
   ```
   When `p = 2` and `t0 == 3 (mod 4)`, `T = -1 + O(2^dfp)` instead of
   `1 + O(2^dfp)`, flipping the signs of odd powers `T^(V[j])` and causing
   `RgXn_sqrtnu` to collapse `2*x^2 + 1` to `1`.

## The fix

[fix.diff](fix.diff) fixes all three sites in `src/basemath/hgm.c`:

1. In `get_teich`, negates `r` when `p == 2 && (N0 & 3) == 3`.
2. In `hgmH`, sets `z = gen_1` when `p == 2`.
3. In `Jordantame`, sets `T = gaddgs(ZP, 1)` (`1 + O(2^dfp)`, preserving
   the `t_PADIC` type required by `centerlift(RgXn_sqrtnu(...))`) when
   `p == 2`.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/hgm.c` and linked against `Olinux-x86_64/libpari.so`:

* `hgmeulerfactor(h8c, 3, 2)` matched `hgmeulerfactor(h8c, 5, 2)` identically
  with all integer coefficients and `hgmcoefs(h8c, 3, 16)[8] = 515`;
* `hgmeulerfactor(h6, 5, 2)` returned
  `-4096*x^5 + 384*x^4 - 8*x^3 + 22*x^2 + x + 1` with exact Weil root
  weights `[2.0, 2.5, 2.5, 2.5, 2.5]`;
* `hgmeulerfactor(h8, 5, 2)` returned the integer Weil polynomial
  `-16777216*x^7 + 917504*x^6 - 14336*x^5 + 8256*x^4 + 232*x^3 + 86*x^2 + x + 1`
  with exact Weil root weights `[3.0, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5]`;
* `hgmeulerfactor(hc, 24, 2)` returned `2*x^2 + 1`, and `lfunhgm(hc, 24)`
  passed `lfuncheckfeq` with `-73` (`cond = 5589, rootno = -1`).

## How Rune met it

During the audit of Rune's hypergeometric motives library
([hgm.sml](../../../../../lib/math/lfun/hgm.sml)), cross-checking high-degree
Euler factors at `p = 2` (starting with `hgminit([15], [1,1,1,1,1,1,1,1])`
at `t = 3`) against PARI/GP produced non-integer rational coefficients
(`354496/3`, `-9800/3`), tracing directly to the `p = 2` Teichmuller lift in
`hgmH`, `get_teich`, and `Jordantame`.
