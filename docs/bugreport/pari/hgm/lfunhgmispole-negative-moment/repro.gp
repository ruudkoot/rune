\\ Reproducer for PARI/GP lfunhgmispole false positive on negative moments
\\ Run with: gp -q -f < repro.gp

\\ For h = hgminit([2], [1]), the motive at t is the quadratic Dirichlet character
\\ attached to D = quaddisc(1 - 1/t).
\\ For t = 1/2788, 1 - 1/t = -2787 (a fundamental discriminant, conductor 2787),
\\ so L(h, t, s) = L(kronecker(-2787, .), s), which is entire (no pole at s = 1).
h = hgminit([2], [1]);
t = 1 / 2788;
c = hgmcoefs(h, t, 20);
k = vector(20, n, kronecker(-2787, n));
print("hgmcoefs matches kronecker(-2787, n) for n = 1..20: ", c == k);

P = primes(40);
avg = sum(i = 2, 40, kronecker(-2787, P[i])) / 39.0;
print("Mean of a_p over first 39 odd primes: ", avg, "  (|mean| >= 0.5, negative!)");

L = lfunhgm(h, t);
print("lfunhgm(h, 1/2788):");
print("  conductor    = ", L[5], "  (expected 2787)");
print("  root number  = ", L[6]);
print("  pole data    = ", if(#L >= 7, L[7], "none"), "  (expected none)");
print("  lfuncheckfeq = ", lfuncheckfeq(L), "  (expected < -100)");
