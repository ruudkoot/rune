\\ Reproducer for PARI/GP HGM swap-duality inconsistencies when 0 is in alpha
\\ (hgmparams, hgmeulerfactor/eulfactameinit, hgmcoefs, lfunhgm).
\\ Run with: gp -q -f < repro.gp

h1 = hgminit([5], [1, 1, 1, 1]);
h2 = hgminit([1, 1, 1, 1], [5]); \\ same motive with alpha <-> beta and t <-> 1/t

print("1. hgmparams (M should invert to 1/3125):");
print("  hgmparams(h1) = ", hgmparams(h1));
print("  hgmparams(h2) = ", hgmparams(h2), "  (expected M = 1/3125)");

print("2. hgmeulerfactor at tame prime p = 2 (double sign flip in eulfactameinit):");
print("  hgmeulerfactor(h1, 1/2, 2) = ", hgmeulerfactor(h1, 1/2, 2));
print("  hgmeulerfactor(h2, 2, 2)   = ", hgmeulerfactor(h2, 2, 2), "  (expected -x + 1)");

print("3. hgmcoefs ignores SWAP (contradicts hgmcoef and dual h1):");
print("  hgmcoefs(h1, 1/2, 10) = ", hgmcoefs(h1, 1/2, 10));
print("  hgmcoefs(h2, 2, 10)   = ", hgmcoefs(h2, 2, 10), "  (expected a_7 = -10)");
print("  hgmcoef(h2, 2, 7)     = ", hgmcoef(h2, 2, 7));

\\ 4. lfunhgm(h2, 2) also ignores SWAP and loops indefinitely in lfunhgmwild
\\ trying conductors with inconsistent Euler factors; compare lfunhgm(h1, 1/2):
L1 = lfunhgm(h1, 1/2);
print("4. lfunhgm(h1, 1/2): cond = ", L1[5], ", rootno = ", L1[6], ", feq = ", lfuncheckfeq(L1));
print("   (Unpatched lfunhgm(h2, 2) hangs indefinitely in lfunhgmwild.)");
