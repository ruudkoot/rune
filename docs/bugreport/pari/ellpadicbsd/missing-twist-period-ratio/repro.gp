\\ Reproducer for PARI/GP ellpadicbsd missing twist period scale factor u
\\ Run with: gp -q -f < repro.gp

e11 = ellinit([0, -1, 1, -10, -20]);
e11_8 = ellminimalmodel(elltwist(e11, 8));
P = ellheegner(e11_8);
reg = ellpadicregulator(e11_8, 5, 5, [P]);
b11_8 = ellpadicbsd(e11, 5, 5, 8);
print("11a1^8 (rank 1, Sha = 1, u = 2):");
print("  ellpadicbsd(11a1, 5, 5, 8)   = ", b11_8);
print("  ellpadicbsd(11a1^8, 5, 5)    = ", ellpadicbsd(e11_8, 5, 5));
print("  ellpadicregulator(11a1^8, P) = ", reg);
print("  bsd / reg                    = ", b11_8[2] / reg, "  (expected 1)");

e11_56 = ellminimalmodel(elltwist(e11, 56));
print("11a1^56 (rank 0, Sha = 1, u = 2):");
print("  analytic Sha                 = ", ellL1(e11_56, 0) / ellbsd(e11_56));
print("  ellpadicbsd(11a1, 5, 5, 56)  = ", ellpadicbsd(e11, 5, 5, 56), "  (expected [0, 1 + O(5^2)])");
print("  ellpadicbsd(11a1^56, 5, 5)   = ", ellpadicbsd(e11_56, 5, 5), "  (expected [0, 1 + O(5^2)])");

e37b = ellinit([0, 1, 1, -23, -50]);
e37b_m8 = ellminimalmodel(elltwist(e37b, -8));
print("37b1^-8 (rank 0, Sha = 1, u = 2):");
print("  analytic Sha                 = ", ellL1(e37b_m8, 0) / ellbsd(e37b_m8));
print("  ellpadicbsd(37b1, 3, 5, -8)  = ", ellpadicbsd(e37b, 3, 5, -8), "  (expected [0, 1 + O(3^3)])");

e32 = ellinit([0, 0, 0, 4, 0]);
e32_8 = ellminimalmodel(elltwist(e32, 8));
print("32a1^8 (rank 0, Sha = 1, u = 4):");
print("  analytic Sha                 = ", ellL1(e32_8, 0) / ellbsd(e32_8));
print("  ellpadicbsd(32a1, 5, 4, 8)   = ", ellpadicbsd(e32, 5, 4, 8), "  (expected [0, 1 + O(5^5)])");

e48 = ellinit([0, 1, 0, -4, -4]);
e48_13 = ellminimalmodel(elltwist(e48, 13));
print("48a1^13 (rank 0, Sha = 4, u = 2):");
print("  analytic Sha                 = ", ellL1(e48_13, 0) / ellbsd(e48_13));
print("  ellpadicbsd(48a1, 5, 4, 13)  = ", ellpadicbsd(e48, 5, 4, 13), "  (expected [0, 4 + O(5^5)])");
