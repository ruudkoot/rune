\\ Reproducer for PARI/GP mspadic_unit_eigenvalue bug at p = 2
\\ Run with: gp -q -f < repro.gp

\\ 45a1 = 15a1^-3 (N = 45, rank 0, Sha = 1, a_2 = +1)
e45 = ellinit([1, -1, 0, -90, 175]);
\\ 75b1 = 15a1^5 (N = 75, rank 0, Sha = 1, a_2 = +1)
e75 = ellinit([1, 0, 1, -251, -727]);
\\ 15a1 (N = 15, rank 0, a_2 = -1; control case)
e15 = ellinit([1, 1, 1, -10, -10]);

print("15a1 (a_2 = -1, control):");
print("  ellpadicL(15a1, 2, 10, 0, 0) = ", ellpadicL(e15, 2, 10, 0, 0));
print("  ellpadicbsd(15a1, 2, 8)      = ", ellpadicbsd(e15, 2, 8));

print("45a1 (a_2 = +1, rank 0, Sha = 1):");
print("  L(45a1, 1) / ellbsd(45a1)    = ", ellL1(e45, 0) / ellbsd(e45));
print("  ellpadicL(45a1, 2, 10, 0, 0) = ", ellpadicL(e45, 2, 10, 0, 0), "  (expected 2^2 + 2^6 + O(2^10))");
print("  ellpadicbsd(45a1, 2, 8)      = ", ellpadicbsd(e45, 2, 8), "  (expected [0, 1 + O(2^6)])");

print("75b1 (a_2 = +1, rank 0, Sha = 1):");
print("  L(75b1, 1) / ellbsd(75b1)    = ", ellL1(e75, 0) / ellbsd(e75));
print("  ellpadicL(75b1, 2, 10, 0, 0) = ", ellpadicL(e75, 2, 10, 0, 0), "  (expected 2^3 + 2^7 + O(2^10))");
print("  ellpadicbsd(75b1, 2, 8)      = ", ellpadicbsd(e75, 2, 8), "  (expected [0, 1 + O(2^5)])");
