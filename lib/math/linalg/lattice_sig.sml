(* Exact and real lattice reduction, integer relation detection, short and
   closest vector enumeration, and lattice automorphism/isomorphism groups.

   Covers LLL / L^2 (`lll`, `lllGram`, `lllBall`), `linDep` / `algDep`,
   Fincke-Pohst enumeration (`qfMinim`, `qfCvp`, `qfRep`, `forQfVec`),
   Plesken-Souvignier backtracking (`qfAuto`, `qfIsomInit`, `qfIsom`,
   `qfOrbits`), and Voronoi perfection rank (`qfPerfection`).

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `qflll`, `qflllgram`, `lindep`, `algdep`, `qfminim`,
   `qfcvp`, `qfrep`, `forqfvec`, `qfauto`, `qfautoexport`, `qfisominit`,
   `qfisom`, `qforbits`, `qfperfection`; FLINT `fmpz_lll.h`; SageMath
   `IntegerLattice`. *)
signature LATTICE =
sig
  (* ---- Types ---- *)

  (* Precomputed invariants for Plesken-Souvignier lattice isomorphism testing (`qfisominit`). *)
  type isom_data

  (* Result of Fincke-Pohst short-vector enumeration (`qfminim`). *)
  type minim_result = {
    count : IntInf.int,                 (* Total count of nonzero lattice vectors of norm `<= bound` (both `+/- v`). *)
    maxNorm : Rational.t,               (* Maximum norm among enumerated vectors. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` half-space representatives `v`. *)
  }

  (* Result of closest vector problem (`qfcvp`). *)
  type cvp_result = {
    count : IntInf.int,                 (* Total count of closest lattice vectors within distance bound. *)
    maxDist : RealBall.t,               (* Maximum squared distance `(x - target)^T * gram * (x - target)`. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` closest lattice vectors `x`. *)
  }

  (* Result of lattice automorphism group computation (`qfauto`). *)
  type auto_group = {
    order : IntInf.int,                 (* Exact order of the finite automorphism group `Aut(gram)`. *)
    generators : IntMat.t list          (* Unimodular integer generating matrices of `Aut(gram)`. *)
  }

  (* ---- LLL / L^2 reduction and integer relations ---- *)

  (* `lll {delta, removeDeps} basisCols` computes the unimodular LLL / L^2 transformation matrix `U` reducing column lattice `basisCols`.

     Equivalents: PARI/GP `qflll`; FLINT `fmpz_lll`. *)
  val lll : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t

  (* `lllGram {delta} gram` computes unimodular `U` reducing symmetric positive-semidefinite Gram matrix `gram` (`U^T * gram * U`).

     Equivalents: PARI/GP `qflllgram`. *)
  val lllGram : {delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `lllBall {prec, delta} basisCols` computes unimodular LLL transformation `U` for a real ball basis matrix.

     Equivalents: PARI/GP `qflll` on real matrices. *)
  val lllBall : {prec : int, delta : Rational.t} -> BallLinAlg.real_mat -> IntMat.t

  (* `linDep {prec, bitDrop} xs` finds a small nonzero integer vector `m` with `sum m_i * x_i ~ 0` via LLL / PSLQ.

     Equivalents: PARI/GP `lindep`; mpmath `identify`. *)
  val linDep : {prec : int, bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector

  (* `algDep {prec, degree, bitDrop} z` finds an irreducible integer polynomial of degree `<= degree` nearly vanishing at `z`.

     Equivalents: PARI/GP `algdep`; SageMath `algdep`. *)
  val algDep : {prec : int, degree : int, bitDrop : int option} -> ComplexBall.t -> IntPoly.t

  (* ---- Fincke-Pohst short/closest vectors and representation counts ---- *)

  (* `qfMinim {gram, boundOpt, maxVecsOpt}` enumerates nonzero `x in Z^n` with `x^T * gram * x <= bound` (minimal norm if `NONE`).

     Raises: `MathError.Error` with `Domain` if `gram` is not positive definite.

     Equivalents: PARI/GP `qfminim`. *)
  val qfMinim : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result

  (* `qfCvp prec {gram, target, boundOpt, maxVecsOpt}` finds lattice vectors `x in Z^n` closest to `target` under quadratic form `gram`.

     Equivalents: PARI/GP `qfcvp`. *)
  val qfCvp : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result

  (* `qfRep {gram, bound, oddOnly}` returns `[r_1, ..., r_bound]` counting half-representations `x^T * gram * x = 2*k` (or `k`).

     Equivalents: PARI/GP `qfrep`. *)
  val qfRep : {gram : IntMat.t, bound : int, oddOnly : bool} -> IntInf.int vector

  (* `forQfVec (gram, bound)` lazily streams all nonzero half-space lattice vectors `x` with `x^T * gram * x <= bound`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forQfVec : IntMat.t * IntInf.int -> IntInf.int vector MathIter.stream

  (* ---- Lattice automorphisms, isomorphisms, orbits, and perfection ---- *)

  (* `qfAuto (gram, extraGrams)` computes the finite automorphism group `Aut(gram)` via Plesken-Souvignier backtracking.

     Equivalents: PARI/GP `qfauto`. *)
  val qfAuto : IntMat.t * IntMat.t list -> auto_group

  (* `qfAutoExport (grp, format)` exports `grp` as a GAP (`"gap"`) or Magma (`"magma"`) group specification string.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfAutoExport : auto_group * string -> string

  (* `qfIsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for isomorphism testing against `gram`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfIsomInit : IntMat.t * IntInf.int option -> isom_data

  (* `qfIsom (g1, g2)` returns `SOME U` (unimodular with `U^T * g1 * U = g2`) if `g1` and `g2` are isometric, else `NONE`.

     Equivalents: PARI/GP `qfisom`. *)
  val qfIsom : isom_data * IntMat.t -> IntMat.t option

  (* `qfOrbits (grp, vecs)` partitions `vecs` into disjoint orbits under the finite matrix group `grp`.

     Equivalents: PARI/GP `qforbits`. *)
  val qfOrbits : auto_group * IntInf.int vector list -> IntInf.int vector list list

  (* `qfPerfection gram` computes the perfection rank of positive-definite Gram matrix `gram`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfPerfection : IntMat.t -> int
end
