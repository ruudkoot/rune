\\ Reproducer for PARI/GP HGM p = 2 Teichmuller bugs in hgmH, get_teich, Jordantame
\\ Run with: gp -q -f < repro.gp

\\ 1. hgmH bug (t == 3 mod 4 gives Zp_teichmuller(t, 2) = -1 instead of +1)
h8c = hgminit([5, 5], [1, 1, 1, 1, 1, 1, 1, 1]);
print("1. hgmH at p = 2 (N = 5 == 1 mod 4; t = 3 vs t = 5 both == 1 mod 2):");
print("  hgmeulerfactor(h8c, 5, 2) = ", hgmeulerfactor(h8c, 5, 2));
print("  hgmeulerfactor(h8c, 3, 2) = ", hgmeulerfactor(h8c, 3, 2));
print("  hgmcoefs(h8c, 3, 16)[8]   = ", hgmcoefs(h8c, 3, 16)[8], "  (expected 515)");

\\ 2. get_teich bug (N0 == 3 mod 4 gets negated Q-th root at p = 2)
h6 = hgminit([7], [1, 1, 1, 1, 1, 1]);
print("2. get_teich at p = 2 (N = 7 == 3 mod 4; even at t = 5 == 1 mod 4):");
P6 = hgmeulerfactor(h6, 5, 2);
print("  hgmeulerfactor(h6, 5, 2)  = ", P6);
r6 = polroots(P6);
print("  log_2(|1/root|)           = ", vector(#r6, i, round(1000 * log(abs(1/r6[i])) / log(2)) / 1000.0));

h8 = hgminit([15], [1, 1, 1, 1, 1, 1, 1, 1]);
print("  hgmeulerfactor(h8, 5, 2)  = ", hgmeulerfactor(h8, 5, 2));

\\ 3. Jordantame bug (t0 == 3 mod 4 gives teich(t0 + O(2^dfp)) = -1 instead of +1)
hc = hgminit([3], [1, 1]);
print("3. Jordantame at p = 2 (t = 24 = 2^3*3 vs t = 40 = 2^3*5):");
print("  hgmeulerfactor(hc, 24, 2) = ", hgmeulerfactor(hc, 24, 2), "  (expected 2*x^2 + 1)");
print("  hgmeulerfactor(hc, 40, 2) = ", hgmeulerfactor(hc, 40, 2));
