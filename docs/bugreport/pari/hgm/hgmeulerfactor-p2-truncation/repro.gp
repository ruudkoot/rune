\\ Reproducer for PARI/GP hgmeulerfactor degree truncation at p = 2
\\ Run with: gp -q -f < repro.gp

\\ Degree 12, weight 11 (odd), N = 13 == 1 mod 4, t = 5 == 1 mod 4
\\ (chosen so the separate p = 2 Teichmuller bug does not trigger).
\\ At p = 2 (C_TAME1, odd weight), the Euler factor has degree DEG - 1 = 11
\\ and leading term +/- 2^(11*5 + 5) * x^11 = +/- 2^60 * x^11.
h12 = hgminit([13], [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]);
P = hgmeulerfactor(h12, 5, 2);
print("hgminit([13], [1^12]), t = 5, p = 2:");
print("  poldegree(P) = ", poldegree(P), "  (expected 11)");
print("  P = ", P);

\\ Same truncation for [5, 5, 5], [1^12] (also N = 5 == 1 mod 4):
h12b = hgminit([5, 5, 5], [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]);
P2 = hgmeulerfactor(h12b, 5, 2);
print("hgminit([5, 5, 5], [1^12]), t = 5, p = 2:");
print("  poldegree(P2) = ", poldegree(P2), "  (expected 11)");
print("  P2 = ", P2);
