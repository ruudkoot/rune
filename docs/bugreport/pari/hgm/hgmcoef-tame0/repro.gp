\\ Reproducer for PARI/GP hgmcoef bypassing C_TAME0 (Jordantameexpo)
\\ Run with: gp -q -f < repro.gp

h1 = hgminit([5], [1, 1, 1, 1]);
ef2 = hgmeulerfactor(h1, 1/2, 2);
print("h1 = hgminit([5], [1,1,1,1]), t = 1/2, p = 2 (C_TAME0):");
print("  hgmeulerfactor(h1, 1/2, 2) = ", ef2, "  (1/ef2 = 1 + x + x^2 + ...)");
print("  hgmcoefs(h1, 1/2, 4)       = ", hgmcoefs(h1, 1/2, 4));
print("  hgmcoef(h1, 1/2, 2)        = ", hgmcoef(h1, 1/2, 2), "  (expected 1)");
print("  hgmcoef(h1, 1/2, 4)        = ", hgmcoef(h1, 1/2, 4), "  (expected 1)");

hc = hgminit([3], [1, 1]);
print("hc = hgminit([3], [1,1]), t = 1/5, p = 5 (C_TAME0):");
print("  hgmeulerfactor(hc, 1/5, 5) = ", hgmeulerfactor(hc, 1/5, 5));
print("  hgmcoefs(hc, 1/5, 5)[5]    = ", hgmcoefs(hc, 1/5, 5)[5]);
iferr(print("  hgmcoef(hc, 1/5, 5)        = ", hgmcoef(hc, 1/5, 5)), E, print("  hgmcoef(hc, 1/5, 5) ERROR  = ", E, "  (expected 1)"));
