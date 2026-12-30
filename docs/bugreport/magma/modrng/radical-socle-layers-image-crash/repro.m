/* Reproducer for Magma V2.30-1 crash in RadicalLayers and SocleLayers
   (package/Module/ModRng/modblock.m lines 16 and 70). */
SetColumns(0);

print "=== 1. ModAlgBas: P_1 of F_2[C_2] ===";
B := BasicAlgebra(CyclicGroup(GrpPC, 2), GF(2));
P := ProjectiveModule(B, 1);
try
  L, M := RadicalLayers(P);
  print "RadicalLayers(P):", L;
catch e
  print "RadicalLayers(P) CRASH:\n", e;
end try;
try
  L, M := SocleLayers(P);
  print "SocleLayers(P):", L;
catch e
  print "SocleLayers(P) CRASH:\n", e;
end try;

print "=== 2. ModGrp: F_2[C_2] permutation module ===";
MG := PermutationModule(CyclicGroup(2), GF(2));
try
  L, M := RadicalLayers(MG);
  print "RadicalLayers(MG):", L;
catch e
  print "RadicalLayers(MG) CRASH:\n", e;
end try;
try
  L, M := SocleLayers(MG);
  print "SocleLayers(MG):", L;
catch e
  print "SocleLayers(MG) CRASH:\n", e;
end try;

print "=== 3. ModRng: 2x2 Jordan block over GF(2) ===";
A := MatrixAlgebra<GF(2), 2 | [1, 1, 0, 1]>;
MA := RModule(A);
try
  L, M := RadicalLayers(MA);
  print "RadicalLayers(MA):", L;
catch e
  print "RadicalLayers(MA) CRASH:\n", e;
end try;
try
  L, M := SocleLayers(MA);
  print "SocleLayers(MA):", L;
catch e
  print "SocleLayers(MA) CRASH:\n", e;
end try;

print "=== 4. Simple module (SocleLayers still crashes) ===";
S := SimpleModule(B, 1);
print "RadicalLayers(S):", RadicalLayers(S);
try
  L, M := SocleLayers(S);
  print "SocleLayers(S):", L;
catch e
  print "SocleLayers(S) CRASH:\n", e;
end try;

print "=== 5. Direct demonstration of f(x) vs Image(f, x) ===";
S1, f := Socle(MA);
v := Basis(S1)[1];
print "f(v) succeeds:", f(v);
try
  print "Image(f, v):", Image(f, v);
catch e
  print "Image(f, v) fails:\n", e;
end try;
