\\ Reproducer for PARI/GP mspadicL / mspadicseries twist sign bugs
\\ at p = 2 (D == 5 mod 8) and at supersingular primes (kronecker(D, p) == -1).
\\ Run with: gp -q -f -s 128000000 < repro.gp

e15 = ellinit([1, 1, 1, -10, -10]);
e15_5 = ellminimalmodel(elltwist(e15, 5));
e37a = ellinit([0, 0, 1, -1, 0]);
e37a_5 = ellminimalmodel(elltwist(e37a, 5));

print("=== Case 1: ordinary p = 2, D = 5 mod 8 (15a1, D = 5 and D = -3) ===");
a = (1 + sqrt(-7 + O(2^12))) / 2;
if(valuation(a, 2) > 0, a = 1 - a);
L2_D5 = ellpadicL(e15, 2, 10, 0, 0, 5);
print("ellpadicL(15a1, 2, 10, 0, 0, 5) = ", L2_D5);
print("  divided by (1 - 1/a)^2        = ", L2_D5 / (1 - 1/a)^2, "  (expected +2)");
L2_Dm3 = ellpadicL(e15, 2, 10, 0, 0, -3);
print("ellpadicL(15a1, 2, 10, 0, 0,-3) = ", L2_Dm3);
print("  divided by (1 - 1/a)^2        = ", L2_Dm3 / (1 - 1/a)^2, "  (expected +1)");

print("=== Case 2: supersingular odd p, kronecker(D, p) = -1 (15a1, p = 7, D = 5) ===");
L7_tw = ellpadicL(e15, 7, 4, 0, 0, 5);
L7_dir = ellpadicL(e15_5, 7, 4, 0, 0);
print("ellpadicL(15a1,   7, 4, 0, 0, 5) = ", L7_tw);
print("ellpadicL(15a1^5, 7, 4, 0, 0)    = ", L7_dir);
print("  coord ratios                   = ", [L7_tw[1]/L7_dir[1], L7_tw[2]/L7_dir[2]], "  (expected [1, 1])");
print("ellpadicbsd(15a1, 7, 4, 5)       = ", ellpadicbsd(e15, 7, 4, 5), "  (expected [0, [1 + O(7^6), O(7^6)]])");

print("=== Case 3: supersingular odd p, a_p != 0 (37a1, p = 3, a_3 = -3, D = 5) ===");
L3_tw = ellpadicL(e37a, 3, 4, 0, 0, 5);
L3_dir = ellpadicL(e37a_5, 3, 4, 0, 0);
print("ellpadicL(37a1,   3, 4, 0, 0, 5) = ", L3_tw);
print("ellpadicL(37a1^5, 3, 4, 0, 0)    = ", L3_dir);
print("  coord ratios                   = ", [L3_tw[1]/L3_dir[1], L3_tw[2]/L3_dir[2]], "  (expected [1, 1])");
print("ellpadicbsd(37a1, 3, 4, 5)       = ", ellpadicbsd(e37a, 3, 4, 5), "  (expected [0, [1 + O(3^6), O(3^6)]])");

print("=== Case 4: supersingular p = 2, D = 5 mod 8 (37a1, p = 2, a_2 = -2, D = 5) ===");
L2s_tw = ellpadicL(e37a, 2, 6, 0, 0, 5);
L2s_dir = ellpadicL(e37a_5, 2, 6, 0, 0);
print("ellpadicL(37a1,   2, 6, 0, 0, 5) = ", L2s_tw);
print("ellpadicL(37a1^5, 2, 6, 0, 0)    = ", L2s_dir);
print("  coord ratios                   = ", [L2s_tw[1]/L2s_dir[1], L2s_tw[2]/L2s_dir[2]], "  (expected [1, 1])");
print("ellpadicbsd(37a1, 2, 6, 5)       = ", ellpadicbsd(e37a, 2, 6, 5), "  (expected [0, [1 + O(2^5), O(2^4)]])");
