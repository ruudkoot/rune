# PARI/GP 2.15.4 / 2.19.1: `mspadicL` and `mspadicseries` apply the wrong twist sign at `p = 2` and at supersingular primes

## Status: not reported

Nothing in this directory has been sent upstream. Both PARI/GP 2.15.4
(Ubuntu 24.04) and PARI/GP 2.19.1 (released 2026-11-14) contain the same
code in `src/basemath/modsym.c` (`mspadicseries`, lines 4164-4165, and
`mspadicL`, lines 4204-4205) and produce identical wrong output.

## Summary

* **The trigger:** evaluating a twisted `p`-adic L-function or series
  (`mspadicL`, `mspadicseries`, `ellpadicL`, `ellpadicbsd`) for a
  fundamental discriminant `D` with `kronecker(D, p) = -1` in any of three
  regimes:
  1. ordinary `p = 2` with `D == 5 (mod 8)` (e.g. `D = 5, -3, 13`);
  2. supersingular odd `p` (`p | a_p`) with `(D/p) = -1` (both `a_p = 0`
     and nonzero `a_p`, e.g. `15a1` at `p = 7, D = 5` and `37a1` at
     `p = 3, D = 5`);
  3. supersingular `p = 2` with `D == 5 (mod 8)` (e.g. `37a1` at
     `p = 2, D = 5`).
* **What goes wrong:** `mspadicL` and `mspadicseries` unconditionally negate
  the entire output (scalar or both components of a supersingular 2-vector)
  whenever `kross(oms_get_D(oms), p) < 0`. This gives:
  * the negated scalar value at ordinary `p = 2, D == 5 (mod 8)` (negative
    values on rank-0 curves);
  * the negated second coordinate at supersingular odd `p` (causing
    `ellpadicbsd(15a1, 7, 4, 5)` to return `[1/8, 3/8]` instead of `[1, 0]`,
    and corrupting `ellpadicbsd(E^D, p, n)` even without an explicit `D`
    argument because `ellpadicbsd` internally twists to `ellminimaltwistcond`);
  * the negated first coordinate at supersingular `p = 2, D == 5 (mod 8)`.
* **Required behaviour:** `ellpadicL(E, p, n, s, r, D)` must match
  `ellpadicL(E^D, p, n, s, r)` (up to the minimal-model period scale factor)
  and `ellpadicbsd` must return `[0, [Sha, 0]]` on rank-0 supersingular
  curves.

## Environment

* **PARI/GP:** 2.15.4 (`/usr/bin/gp`, amd64-linux) and 2.19.1 (built from
  source, `Olinux-x86_64/libpari.so`).
* **System:** Linux x86-64 (Ubuntu 24.04 on WSL2).

## Where it happens

Reproducer: [repro.gp](repro.gp).

```
$ gp -q -f -s 128000000 < repro.gp
=== Case 1: ordinary p = 2, D = 5 mod 8 (15a1, D = 5 and D = -3) ===
ellpadicL(15a1, 2, 10, 0, 0, 5) = 2^3 + 2^4 + 2^5 + 2^6 + 2^8 + 2^9 + O(2^10)
  divided by (1 - 1/a)^2        = 2 + 2^2 + 2^3 + 2^4 + 2^5 + 2^6 + 2^7 + O(2^8)  (expected +2)
ellpadicL(15a1, 2, 10, 0, 0,-3) = 2^2 + 2^3 + 2^4 + 2^5 + 2^7 + 2^8 + 2^9 + O(2^10)
  divided by (1 - 1/a)^2        = 1 + 2 + 2^2 + 2^3 + 2^4 + 2^5 + 2^6 + 2^7 + O(2^8)  (expected +1)
=== Case 2: supersingular odd p, kronecker(D, p) = -1 (15a1, p = 7, D = 5) ===
ellpadicL(15a1,   7, 4, 0, 0, 5) = [5*7^-1 + 1 + O(7^4), 4*7^-1 + O(7^4)]~
ellpadicL(15a1^5, 7, 4, 0, 0)    = [5*7^-1 + 1 + O(7^4), 3*7^-1 + 6 + 6*7 + 6*7^2 + 6*7^3 + O(7^4)]~
  coord ratios                   = [1 + O(7^5), 6 + 6*7 + 6*7^2 + 6*7^3 + 6*7^4 + O(7^5)]  (expected [1, 1])
ellpadicbsd(15a1, 7, 4, 5)       = [0, [1 + 6*7 + 6*7^3 + 6*7^5 + O(7^6), 3 + 4*7 + 2*7^2 + 4*7^3 + 2*7^4 + 4*7^5 + O(7^6)]]  (expected [0, [1 + O(7^6), O(7^6)]])
=== Case 3: supersingular odd p, a_p != 0 (37a1, p = 3, a_3 = -3, D = 5) ===
ellpadicL(37a1,   3, 4, 0, 0, 5) = [2*3^-1 + 2 + O(3^4), 3^-1 + 1 + O(3^4)]~
ellpadicL(37a1^5, 3, 4, 0, 0)    = [2*3^-1 + 2 + O(3^4), 2*3^-1 + 1 + 2*3 + 2*3^2 + 2*3^3 + O(3^4)]~
  coord ratios                   = [1 + O(3^5), 2 + 2*3 + 2*3^2 + 2*3^3 + 2*3^4 + O(3^5)]  (expected [1, 1])
ellpadicbsd(37a1, 3, 4, 5)       = [0, [1 + 3 + 2*3^2 + 2*3^3 + 2*3^4 + 2*3^5 + O(3^6), 1 + 3 + O(3^6)]]  (expected [0, [1 + O(3^6), O(3^6)]])
=== Case 4: supersingular p = 2, D = 5 mod 8 (37a1, p = 2, a_2 = -2, D = 5) ===
ellpadicL(37a1,   2, 6, 0, 0, 5) = [2 + 2^2 + 2^3 + 2^4 + 2^5 + O(2^6), 2 + 2^2 + 2^3 + 2^4 + O(2^5)]~
ellpadicL(37a1^5, 2, 6, 0, 0)    = [2 + O(2^6), 2 + 2^2 + 2^3 + 2^4 + O(2^5)]~
  coord ratios                   = [1 + 2 + 2^2 + 2^3 + 2^4 + O(2^5), 1 + O(2^4)]  (expected [1, 1])
ellpadicbsd(37a1, 2, 6, 5)       = [0, [1 + 2 + O(2^5), 2 + 2^2 + 2^3 + O(2^4)]]  (expected [0, [1 + O(2^5), O(2^4)]])
```

Note that in Case 1, `2 + 2^2 + ... + 2^7 + O(2^8) = -2 + O(2^8)` and
`1 + 2 + ... + 2^7 + O(2^8) = -1 + O(2^8)`. In Case 2, the returned vector
is `[1/8, 3/8] = (1 - F/7)^(-2) (1 + F/7)^2 [1, 0]~`.

## The cause

`src/basemath/modsym.c`:

* In `mstooms` (line 3853) and `mspadicmoments` (line 3916), for odd `p`
  integration is performed modulo `pp = p` and multiplied by `alpha = a^(-1)`.
  For `p = 2`, integration is performed modulo `pp = 4 = 2^2` and `mstooms`
  squares `alpha` (`if (p == 2) alpha = gsqr(alpha);`).
* Under quadratic twist by `chi_D`, the `U_p` eigenvalue scales by
  `chi_D(p)`, so `alpha` scales by `chi_D(p)` for odd `p`, whereas
  `alpha^2` scales by `chi_D(2)^2 = +1` for `p = 2`.
* In addition, for supersingular primes (`lg(z) == 3`), `mstooms`
  (lines 3855-3860) expresses the 2-component vector in the Dieudonne basis
  `(omega, -p phi(omega))`. Under twisting by `chi_D`, Frobenius transforms
  as `phi_{E^D} = chi_D(p) phi_E`, which multiplies the second coordinate
  (the `-p phi(omega)` component) by an additional factor of `chi_D(p)`.

Combining both factors when `kross(D, p) = -1`:

| Case | `p` odd | `p = 2` |
|---|---|---|
| Ordinary (scalar `z`) | negate `z` | do not negate `z` |
| Supersingular (2-vector `[z1, z2]`) | negate `z1` only | negate `z2` only |

Instead, `mspadicseries` (lines 4164-4165) and `mspadicL` (lines 4204-4205)
unconditionally negate the entire result:

```c
  if (lg(z) == 2) z = gel(z,1);
  if (kross(oms_get_D(oms), p) < 0) z = gneg(z);
  return gc_GEN(av, z);
```

## The fix

[fix.diff](fix.diff) applies the unified sign rule above in both
`mspadicseries` and `mspadicL`.

**How it was tested:** `fix.diff` was applied to a copy of PARI 2.19.1
`src/basemath/modsym.c` and linked against `Olinux-x86_64/libpari.so`.
Running `repro.gp` gave:

* Case 1: `ellpadicL(15a1, 2, 10, 0, 0, 5) / (1 - 1/a)^2 = 2 + O(2^8)` and
  `ellpadicL(15a1, 2, 10, 0, 0, -3) / (1 - 1/a)^2 = 1 + O(2^8)`.
* Case 2 (`15a1`, `p = 7, D = 5`): coordinate ratios `[1 + O(7^5), 1 + O(7^5)]`
  and `ellpadicbsd = [0, [1 + O(7^6), O(7^6)]]`.
* Case 3 (`37a1`, `p = 3, D = 5`): coordinate ratios `[1 + O(3^5), 1 + O(3^5)]`
  and `ellpadicbsd = [0, [1 + O(3^6), O(3^6)]]`.
* Case 4 (`37a1`, `p = 2, D = 5`): coordinate ratios `[1 + O(2^5), 1 + O(2^4)]`
  and `ellpadicbsd = [0, [1 + O(2^5), O(2^4)]]`.

## How Rune met it

During the audit of Rune's overconvergent modular symbols library
([mod_sym.sml](../../../../../lib/math/modform/mod_sym.sml)), testing
`p`-adic L-values and `p`-adic BSD invariants for `15a1` twisted by
`D = 5, -3, 13` at `p = 2` and `p = 7` uncovered the wrong sign at `p = 2`,
which then led to diagnosing the supersingular second-coordinate sign error.
