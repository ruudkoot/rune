(* Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the
   Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x | H_z)` and
   additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in
   stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the
   quantum MacWilliams identity, exact quantum minimum distance, and BKQC
   bounds (Magma V2.30 Chapter `H171`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H171`, `QuantumCode`, `CSSCode`,
   `StabilizerMatrix`, `NormalizerCode`, `MinimumWeight`,
   `WeightDistribution`, `QuantumWeightEnumerator`, `IsPure`,
   `QuantumSingletonBound`, `BKQC`. *)
signature QUANTUM_CODE =
sig
  (* ---- Types ---- *)

  (* Immutable CRSS quantum stabilizer code `[[n, k, d]]_q` over `F_q`. *)
  type t

  (* Symplectic Pauli vector `(xPart, zPart)` in `F_q^n x F_q^n`. *)
  type pauli_vec = FiniteField.elt vector * FiniteField.elt vector

  (* Univariate polynomial over `FiniteField.elt` (ascending coefficients). *)
  type poly = FiniteField.elt PolyCtx.poly

  (* Sorted ascending symplectic `(weight, count)` distribution with `count > 0`. *)
  type weight_dist = (int * IntInf.int) list

  (* Pair `(aDist, bDist)` of stabilizer (`A`) and normalizer (`B`) symplectic weight distributions. *)
  type quantum_weight_dist = {
    aDist : weight_dist, (* Symplectic weight distribution `A(z)` of the stabilizer `C`. *)
    bDist : weight_dist  (* Symplectic weight distribution `B(z)` of the normalizer `C^perp_s`. *)
  }

  (* Exact quantum minimum distance `d` and optional logical operator witness in `C^perp_s \ C`. *)
  type min_dist_result = {
    distance : int,             (* Exact quantum minimum distance `d` (`>= 1` for `n >= 1`). *)
    isPure : bool,              (* `true` iff no nonzero stabilizer element has weight `< d`. *)
    witness : pauli_vec option  (* Logical operator attaining weight `d`, when recovered. *)
  }

  (* Partial minimum-distance bounds returned when budget is exhausted. *)
  type min_dist_partial = {
    lowerBound : int,                (* Proved lower bound on quantum minimum distance. *)
    upperBound : int,                (* Best upper bound found so far. *)
    bestWitness : pauli_vec option,  (* Lowest-weight logical operator found so far. *)
    nodesVisited : int               (* Search combinations visited before budget cutoff. *)
  }

  (* Best-known quantum code (BKQC) minimum-distance interval `[dMin, dMax]` for `[[n, k]]_q`. *)
  type bkqc_entry = {
    q : IntInf.int, (* Base field cardinality `q`. *)
    n : int,        (* Physical qudit count `n`. *)
    k : int,        (* Logical qudit count `k`. *)
    dMin : int,     (* Best known achievable minimum distance lower bound. *)
    dMax : int      (* Best known theoretical minimum distance upper bound. *)
  }

  (* ---- Construction and Pauli commutation ---- *)

  (* `isCommuting (f, hx, hz)` tests the exact symplectic Pauli commutation law `hx * hz^T - hz * hx^T = 0` over `f`.

     Raises: `MathError.Error` with `DimensionMismatch` if `hx` and `hz` have incompatible shapes. *)
  val isCommuting : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> bool

  (* `fromStabilizer (f, hx, hz)` constructs the stabilizer code defined by commuting `(hx | hz)` over `f`.

     Computes canonical RREF of `(hx | hz)` verifying `hx * hz^T - hz * hx^T = 0` and `rank <= n`.

     Raises: `MathError.Error` with `Domain` if rows do not commute, or `DimensionMismatch` on shape mismatch.

     Equivalents: Magma V2.30 `QuantumCode`. *)
  val fromStabilizer : FiniteField.field * FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat -> t

  (* `fromAdditiveCode addCode` converts a symplectic self-orthogonal `F_q`-additive code over `F_{q^2}` to a quantum stabilizer code.

     Raises: `MathError.Error` with `Domain` if `AddCode.extDegree addCode <> 2` or `addCode` is not symplectic self-orthogonal.

     Equivalents: Magma V2.30 `QuantumCode` (from additive `GF(q^2)` code). *)
  val fromAdditiveCode : AddCode.t -> t

  (* `toAdditiveCode qc` exposes `qc` as its exact symplectic self-orthogonal `F_q`-additive code over `F_{q^2}`. *)
  val toAdditiveCode : t -> AddCode.t

  (* `cssCode (c1, c2)` constructs the CSS quantum code `[[n, k1 - k2, d]]_q` from classical codes with `c2 <= c1`.

     Raises: `MathError.Error` with `RingMismatch`, `DimensionMismatch`, or `Domain` if `c2` is not a subcode of `c1`.

     Equivalents: Magma V2.30 `CSSCode`. *)
  val cssCode : LinCode.t * LinCode.t -> t

  (* `cssCodeFromDualOrthogonal c` constructs `cssCode (c, LinCode.dual c)` when `C^perp <= C`.

     Raises: `MathError.Error` with `Domain` if `LinCode.dual c` is not a subcode of `c`. *)
  val cssCodeFromDualOrthogonal : LinCode.t -> t

  (* ---- Built-in famous quantum codes ---- *)

  (* `fiveQubitCode ()` builds the perfect `[[5, 1, 3]]_2` Laflamme-Bennett stabilizer code. *)
  val fiveQubitCode : unit -> t

  (* `steaneCode ()` builds the `[[7, 1, 3]]_2` CSS Steane code from binary `[7, 4, 3]` Hamming. *)
  val steaneCode : unit -> t

  (* `shorCode ()` builds the degenerate `[[9, 1, 3]]_2` Shor CSS code. *)
  val shorCode : unit -> t

  (* `golayQuantumCode ()` builds the `[[23, 1, 7]]_2` CSS quantum Golay code from `G_23`. *)
  val golayQuantumCode : unit -> t

  (* `toricCode l` builds Kitaev's `[[2 * l^2, 2, l]]_2` periodic toric surface code (`l >= 2`).

     Raises: `MathError.Error` with `Domain` if `l < 2` or `Budget` if `2 * l^2` exceeds budget. *)
  val toricCode : int -> t

  (* `surfaceCode l` builds the planar `[[l^2 + (l - 1)^2, 1, l]]_2` surface code (`l >= 2`).

     Raises: `MathError.Error` with `Domain` if `l < 2` or `Budget` if oversized. *)
  val surfaceCode : int -> t

  (* `quasiCyclicQuantum spec` builds a generalized-bicycle CSS quantum code of length `2 * circulantSize` from `(polyA, polyB)`.

     Sets `H_x = [A | B]` and `H_z = [B^T | -A^T]` for circulants `A, B`, which always commute.

     Raises: `MathError.Error` with `Domain` if `circulantSize < 1` or `Budget` if oversized.

     Equivalents: Magma V2.30 `QuantumQuasiCyclicCode`. *)
  val quasiCyclicQuantum : {
    field : FiniteField.field,
    circulantSize : int,
    polyA : poly,
    polyB : poly
  } -> t

  (* ---- Inspection, stabilizer/normalizer, and symplectic weights ---- *)

  (* `field qc` returns the base finite field `F_q`. *)
  val field : t -> FiniteField.field

  (* `length qc` returns the number of physical qudits `n`. *)
  val length : t -> int

  (* `dimension qc` returns the number of logical encoded qudits `k = n - s`. *)
  val dimension : t -> int

  (* `stabilizerRank qc` returns the number of independent stabilizer generators `s = n - k`. *)
  val stabilizerRank : t -> int

  (* `stabilizerMatrix qc` returns `(hx, hz)` of shape `s`-by-`n` each.

     Equivalents: Magma V2.30 `StabilizerMatrix`. *)
  val stabilizerMatrix : t -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat

  (* `normalizerMatrix qc` returns `(nx, nz)` of shape `(n + k)`-by-`n` spanning the symplectic dual `C^perp_s`.

     Equivalents: Magma V2.30 `NormalizerCode`. *)
  val normalizerMatrix : t -> FiniteField.elt MatCtx.mat * FiniteField.elt MatCtx.mat

  (* `isCss qc` returns `true` iff every canonical stabilizer generator is purely X-type or purely Z-type. *)
  val isCss : t -> bool

  (* `symplecticWeight v` returns `|{j : x_j <> 0 orelse z_j <> 0}|`. *)
  val symplecticWeight : pauli_vec -> int

  (* `symplecticInner (f, u, v)` computes `u_x . v_z - u_z . v_x` in `f`. *)
  val symplecticInner : FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt

  (* `inStabilizer (qc, v)` tests whether Pauli vector `v` lies in the stabilizer `C`. *)
  val inStabilizer : t * pauli_vec -> bool

  (* `inNormalizer (qc, v)` tests whether Pauli vector `v` commutes with every stabilizer (`v in C^perp_s`). *)
  val inNormalizer : t * pauli_vec -> bool

  (* ---- Quantum MacWilliams, weight enumerators, minimum distance, and BKQC bounds ---- *)

  (* `quantumMacWilliams spec` transforms stabilizer symplectic weight distribution `A(z)` to normalizer `B(z)` with `Q = q^2`.

     Raises: `MathError.Error` with `Domain` if parameters are invalid or results are non-integral. *)
  val quantumMacWilliams : {
    q : IntInf.int,
    length : int,
    stabilizerCard : IntInf.int,
    aDist : weight_dist
  } -> weight_dist

  (* `weightDistributions bdg qc` computes exact `(A, B)` symplectic weight distributions of `qc`.

     Raises: `MathError.Error` with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `WeightDistribution`. *)
  val weightDistributions : CodeBudget.t -> t -> quantum_weight_dist

  (* `weightEnumerators bdg qc` returns `(A(z), B(z))` as exact `IntPoly.t` polynomials.

     Raises: `MathError.Error` with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `QuantumWeightEnumerator`. *)
  val weightEnumerators : CodeBudget.t -> t -> IntPoly.t * IntPoly.t

  (* `minimumDistance bdg qc` computes the exact quantum minimum distance `d = min {wt_s(v) : v in C^perp_s \ C}` (or stabilizer min weight if `k = 0`).

     Uses exact MacWilliams / CSS Zimmermann decomposition and returns `MathError.Undetermined` cleanly if budget is exhausted.

     Equivalents: Magma V2.30 `MinimumWeight`. *)
  val minimumDistance : CodeBudget.t -> t -> (min_dist_result, min_dist_partial) MathError.decision

  (* `quantumSingletonBound (n, k)` returns the Knill-Laflamme quantum Singleton upper bound `((n - k) div 2) + 1`.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k < 0` or `k > n`.

     Equivalents: Magma V2.30 `QuantumSingletonBound`. *)
  val quantumSingletonBound : int * int -> int

  (* `quantumHammingBound (q, n, k)` returns the pure quantum Hamming (sphere-packing) upper bound on `d`.

     Raises: `MathError.Error` with `Domain` on invalid parameters. *)
  val quantumHammingBound : IntInf.int * int * int -> int

  (* `bkqcBounds (q, n, k)` returns the built-in BKQC interval `[dMin, dMax]` for `[[n, k]]_q`.

     Raises: `MathError.Error` with `Domain` if `q < 2` or `n < 0` or `k < 0` or `k > n`.

     Equivalents: Magma V2.30 `BKQC`. *)
  val bkqcBounds : IntInf.int * int * int -> bkqc_entry
end
