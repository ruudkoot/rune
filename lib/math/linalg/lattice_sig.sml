(* Exact and real lattice reduction, integer relation detection, short and
   closest vector enumeration, duals, theta series, successive minima, and
   lattice automorphism/isomorphism groups following Rune's global Magma/GAP
   row-basis convention (`G = B * B^T`, transformation `T * B`, Gram action
   `T * G * T^T`, row vectors `v * G * v^T`).

   Area: Mathematics

   Equivalents: Magma `Lattice`, `LatticeWithGram`, `LLL`, `BKZ`, `Seysen`,
   `ShortestVectors`, `ShortVectors`, `ClosestVectors`, `SuccessiveMinima`,
   `ThetaSeries`, `Dual`, `AutomorphismGroup`, `IsIsometric`; PARI/GP `qflll`,
   `qflllgram`, `lindep`, `algdep`, `qfminim`, `qfcvp`, `qfrep`, `forqfvec`,
   `qfauto`, `qfautoexport`, `qfisominit`, `qfisom`, `qforbits`,
   `qfperfection`; FLINT `fmpz_lll.h`; SageMath `IntegerLattice`. *)
signature LATTICE =
sig
  (* ---- Types ---- *)

  (* Precomputed invariants for Plesken-Souvignier lattice isomorphism testing (`qfisominit`). *)
  type isom_data

  (* Result of Fincke-Pohst short-vector enumeration (`qfminim`). *)
  type minim_result = {
    count : IntInf.int,                 (* Total count of nonzero lattice vectors of norm `<= bound` (both `+/- v`). *)
    maxNorm : Rational.t,               (* Maximum norm among enumerated vectors. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` half-space row representatives `v`. *)
  }

  (* Result of closest vector problem (`qfcvp`). *)
  type cvp_result = {
    count : IntInf.int,                 (* Total count of closest lattice vectors within distance bound. *)
    maxDist : RealBall.t,               (* Maximum squared distance `(x - target) * gram * (x - target)^T`. *)
    vectors : IntInf.int vector list    (* Up to `maxVecs` closest row vectors `x`. *)
  }

  (* Result of lattice automorphism group computation (`qfauto`, left-acting `U * gram * U^T = gram`). *)
  type auto_group = {
    order : IntInf.int,                 (* Exact order of the finite automorphism group `Aut(gram)`. *)
    generators : IntMat.t list          (* Unimodular integer generating matrices `U` with `U * gram * U^T = gram`. *)
  }

  (* ---- LLL / L^2 / BKZ / Seysen reduction and integer relations ---- *)

  (* `lll {delta, removeDeps} basisRows` computes unimodular `T` reducing row-basis lattice `basisRows` (`T * basisRows`).

     Equivalents: Magma `LLL`; PARI/GP `qflll` (row form); FLINT `fmpz_lll`. *)
  val lll : {delta : Rational.t, removeDeps : bool} -> IntMat.t -> IntMat.t

  (* `lllGram {delta} gram` computes unimodular `T` reducing symmetric positive-semidefinite Gram matrix `gram` (`T * gram * T^T`).

     Equivalents: Magma `LLLGram`; PARI/GP `qflllgram` (row form). *)
  val lllGram : {delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `bkz {blockSize, delta} basisRows` computes unimodular `T` yielding a BKZ-reduced row basis `T * basisRows`.

     Raises: `MathError.Error` with `Domain` if `blockSize < 2`.

     Equivalents: Magma `BKZ`. *)
  val bkz : {blockSize : int, delta : Rational.t} -> IntMat.t -> IntMat.t

  (* `seysen basisRows` computes unimodular `T` reducing both row basis `basisRows` and its dual simultaneously (Seysen reduction).

     Equivalents: Magma `Seysen`. *)
  val seysen : IntMat.t -> IntMat.t

  (* `lllBall prec {delta} basisRows` computes unimodular LLL transformation `T` for a real ball row-basis matrix.

     Equivalents: Magma `LLL` on real lattices; PARI/GP `qflll`. *)
  val lllBall : int -> {delta : Rational.t} -> BallLinAlg.real_mat -> IntMat.t

  (* `linDep prec {bitDrop} xs` finds a small nonzero integer vector `m` with `sum m_i * x_i ~ 0` via LLL / PSLQ.

     Equivalents: Magma `LinearRelation`; PARI/GP `lindep`; mpmath `identify`. *)
  val linDep : int -> {bitDrop : int option} -> ComplexBall.t vector -> IntInf.int vector

  (* `algDep prec {degree, bitDrop} z` finds an irreducible integer polynomial of degree `<= degree` nearly vanishing at `z`.

     Equivalents: Magma `MinimalPolynomial` (numeric); PARI/GP `algdep`; SageMath `algdep`. *)
  val algDep : int -> {degree : int, bitDrop : int option} -> ComplexBall.t -> IntPoly.t

  (* ---- Fincke-Pohst short/closest vectors, dual, successive minima, and theta series ---- *)

  (* `qfMinim {gram, boundOpt, maxVecsOpt}` enumerates nonzero row `x in Z^n` with `x * gram * x^T <= bound` (minimal norm if `NONE`).

     Raises: `MathError.Error` with `Domain` if `gram` is not positive definite.

     Equivalents: Magma `ShortestVectors`, `ShortVectors`; PARI/GP `qfminim`. *)
  val qfMinim : {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} -> minim_result

  (* `qfCvp prec {gram, target, boundOpt, maxVecsOpt}` finds lattice row vectors `x in Z^n` closest to `target` under `gram`.

     Equivalents: Magma `ClosestVectors`; PARI/GP `qfcvp`. *)
  val qfCvp : int -> {gram : IntMat.t, target : RealBall.t vector, boundOpt : RealBall.t option, maxVecsOpt : int option} -> cvp_result

  (* `qfRep {gram, bound, oddOnly}` returns `[r_1, ..., r_bound]` counting half-representations `x * gram * x^T = 2*k` (or `k`).

     Equivalents: PARI/GP `qfrep`. *)
  val qfRep : {gram : IntMat.t, bound : int, oddOnly : bool} -> IntInf.int vector

  (* `thetaSeries {gram, prec}` returns the coefficients `[a_0, a_1, ..., a_prec]` of `sum_{v in L} q^{v * gram * v^T}` (`a_0 = 1`).

     Equivalents: Magma `ThetaSeries`. *)
  val thetaSeries : {gram : IntMat.t, prec : int} -> IntInf.int vector

  (* `successiveMinima gram` returns the successive minima `[lambda_1, ..., lambda_n]` paired with achieving lattice row vectors.

     Equivalents: Magma `SuccessiveMinima`. *)
  val successiveMinima : IntMat.t -> (IntInf.int * IntInf.int vector) list

  (* `dualGram gram` returns the rational Gram matrix `gram^-1` of the dual lattice `L^*`.

     Raises: `MathError.Error` with `Singular` if `gram` is singular.

     Equivalents: Magma `Dual`. *)
  val dualGram : IntMat.t -> RatMat.t

  (* `forQfVec (gram, bound)` lazily streams all nonzero half-space row vectors `x` with `x * gram * x^T <= bound`.

     Equivalents: PARI/GP `forqfvec`. *)
  val forQfVec : IntMat.t * IntInf.int -> IntInf.int vector MathIter.stream

  (* ---- Lattice automorphisms, isomorphisms, orbits, and perfection ---- *)

  (* `qfAuto (gram, extraGrams)` computes the finite automorphism group `Aut(gram)` (`U * gram * U^T = gram`) via Plesken-Souvignier backtracking.

     Equivalents: Magma `AutomorphismGroup` on lattices; PARI/GP `qfauto`. *)
  val qfAuto : IntMat.t * IntMat.t list -> auto_group

  (* `qfAutoExport (grp, format)` exports `grp` as a GAP (`"gap"`) or Magma (`"magma"`) group specification string.

     Equivalents: PARI/GP `qfautoexport`. *)
  val qfAutoExport : auto_group * string -> string

  (* `qfIsomInit (gram, maxNormOpt)` precomputes canonical fingerprints for isomorphism testing against `gram`.

     Equivalents: PARI/GP `qfisominit`. *)
  val qfIsomInit : IntMat.t * IntInf.int option -> isom_data

  (* `qfIsom (g1, g2)` returns `SOME T` (unimodular with `T * g1 * T^T = g2`) if `g1` and `g2` are isometric, else `NONE`.

     Equivalents: Magma `IsIsometric`; PARI/GP `qfisom`. *)
  val qfIsom : isom_data * IntMat.t -> IntMat.t option

  (* `qfOrbits (grp, vecs)` partitions row vectors `vecs` into disjoint orbits under the finite matrix group `grp` (`v |-> v * U`).

     Equivalents: PARI/GP `qforbits`. *)
  val qfOrbits : auto_group * IntInf.int vector list -> IntInf.int vector list list

  (* `qfPerfection gram` computes the perfection rank of positive-definite Gram matrix `gram`.

     Equivalents: PARI/GP `qfperfection`. *)
  val qfPerfection : IntMat.t -> int
end
