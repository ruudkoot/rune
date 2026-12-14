# Simplex linear solver

<!-- Area: Logic and solvers -->

Incremental dual and primal Simplex linear constraint solver over ordered
fields, with exact rational (`RationalSimplex`) and floating-point
(`FloatSimplex`) instantiations.

The solver handles strict inequalities exactly via symbolic infinitesimals,
supports backtracking via `checkpoint` and `restore`, implements Bland's
anti-cycling pivot rule, tests constraint entailment and implied fixed values,
optimizes affine objectives (`inf`, `sup`, `minimize`, `maximize`), solves
mixed-integer problems by branch-and-bound (`bbInf`), and eliminates variables
via Gaussian substitution, Fourier-Motzkin elimination, and redundancy removal
(`project`).
