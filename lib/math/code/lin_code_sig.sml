(* Linear `[n, k]` error-correcting codes over arbitrary finite fields
   `FiniteField.field` following Magma V2.30 Chapter `H165` row-vector
   conventions (`G * H^T = 0`).

   Provides canonical standard forms, duals, puncture/shorten/extend/Plotkin
   constructions, classical algebraic families (Hamming, Simplex, Golay,
   cyclic, constacyclic, BCH, Reed-Solomon, GRS, Reed-Muller, Quadratic
   Residue, classical Goppa), Brouwer-Zimmermann minimum weight, exact weight
   enumerators with MacWilliams transform, coset leaders and covering radius,
   syndrome and Berlekamp-Massey/Forney decoding, nauty automorphism groups
   and monomial equivalence, classical bounds, and pure BKLC table lookup.

   Area: Mathematics

   Equivalents: Magma V2.30 `H165`, `LinearCode`, `StandardForm`, `Dual`,
   `PunctureCode`, `ShortenCode`, `ExtendCode`, `PlotkinSum`, `DirectSum`,
   `Hull`, `HammingCode`, `SimplexCode`, `GolayCode`, `CyclicCode`,
   `ConstaCyclicCode`, `BCHCode`, `ReedSolomonCode`, `ReedMullerCode`,
   `QRCode`, `GoppaCode`, `MinimumWeight`, `WeightDistribution`,
   `WeightEnumerator`, `MacWilliamsTransform`, `CosetLeaders`,
   `CoveringRadius`, `Decode`, `AutomorphismGroup`, `PermutationGroup`,
   `IsEquivalent`, `BKLC`. *)
signature LIN_CODE =
sig
  (* ---- Types ---- *)

  (* Immutable linear `[n, k]` code over a `FiniteField.field`, stored in canonical RREF. *)
  type t

  (* Row-vector codeword of length `n` over `FiniteField.elt`. *)
  type codeword = FiniteField.elt vector

  (* Univariate polynomial over `FiniteField.elt` (ascending coefficients). *)
  type poly = FiniteField.elt PolyCtx.poly

  (* Sorted ascending list of `(weight, count)` pairs with `count > 0`. *)
  type weight_dist = (int * IntInf.int) list

  (* Exact minimum Hamming distance and a witnessing nonzero codeword (`NONE` for zero code). *)
  type min_weight_result = {
    distance : int,           (* Exact minimum weight (`0` for a zero-dimensional code). *)
    witness : codeword option (* Nonzero codeword attaining `distance`, or `NONE` when `k = 0`. *)
  }

  (* Partial Brouwer-Zimmermann bounds returned when node budget is exhausted. *)
  type min_weight_partial = {
    lowerBound : int,             (* Proved lower bound on minimum distance. *)
    upperBound : int,             (* Best upper bound found so far. *)
    bestWitness : codeword option, (* Lowest-weight nonzero codeword found so far. *)
    nodesVisited : int            (* Number of row combinations evaluated before stopping. *)
  }

  (* Automorphism group summary via `GraphIso.canonicalNauty` using right-action `Perm.t` generators. *)
  type aut_group = {
    generators : Perm.t list, (* Right-action generators on `1..n` (or `1..n*(q-1)` for monomial). *)
    order : IntInf.int,       (* Exact automorphism group order. *)
    orbits : int list list    (* Disjoint orbits of the generator action. *)
  }

  (* Systematic standard-form presentation `[I_k | A]` under column permutation `perm`. *)
  type standard_form = {
    code : t,                             (* Equivalent code in systematic standard form. *)
    perm : Perm.t,                        (* 1-based right-action column permutation `c -> code`. *)
    generator : FiniteField.elt MatCtx.mat, (* Systematic `k`-by-`n` generator matrix `[I_k | A]`. *)
    parityCheck : FiniteField.elt MatCtx.mat (* Systematic `(n-k)`-by-`n` parity-check `[-A^T | I]`. *)
  }

  (* Best-known linear code (BKLC) minimum-distance interval `[dMin, dMax]` for `[n, k]_q`. *)
  type bklc_entry = {
    q : IntInf.int, (* Field cardinality `q`. *)
    n : int,        (* Code length `n`. *)
    k : int,        (* Code dimension `k`. *)
    dMin : int,     (* Best known achievable minimum distance lower bound. *)
    dMax : int      (* Best known theoretical minimum distance upper bound. *)
  }

  (* Pure lookup hook supplying external BKLC entries for `(q, n, k)` without I/O. *)
  type bklc_hook = IntInf.int * int * int -> bklc_entry option

  (* ---- Core construction and inspection ---- *)

  (* `fromGeneratorMatrix (f, g)` builds the linear code over `f` spanned by rows of `g`.

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or `Budget` if oversized.

     Equivalents: Magma V2.30 `LinearCode`. *)
  val fromGeneratorMatrix : FiniteField.field * FiniteField.elt MatCtx.mat -> t

  (* `fromParityCheckMatrix (f, h)` builds `{c : c * h^T = 0}` over finite field `f`.

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or `Budget` if oversized.

     Equivalents: Magma V2.30 `LinearCode` (from parity check). *)
  val fromParityCheckMatrix : FiniteField.field * FiniteField.elt MatCtx.mat -> t

  (* `zeroCode (f, n)` constructs the `[n, 0]` zero code over `f`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val zeroCode : FiniteField.field * int -> t

  (* `universeCode (f, n)` constructs the `[n, n, 1]` ambient code `F_q^n`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val universeCode : FiniteField.field * int -> t

  (* `repetitionCode (f, n)` constructs the `[n, 1, n]` repetition code over `f` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `RepetitionCode`. *)
  val repetitionCode : FiniteField.field * int -> t

  (* `evenWeightCode (f, n)` constructs the `[n, n - 1, 2]` zero-sum code over `f` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `ZeroSumCode`. *)
  val evenWeightCode : FiniteField.field * int -> t

  (* `field c` returns the underlying `FiniteField.field` of `c`. *)
  val field : t -> FiniteField.field

  (* `length c` returns the block length `n` of `c`.

     Equivalents: Magma V2.30 `Length`. *)
  val length : t -> int

  (* `dimension c` returns the `F_q`-dimension `k` of `c`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val dimension : t -> int

  (* `redundancy c` returns `n - k`. *)
  val redundancy : t -> int

  (* `cardinality c` returns the exact codeword count `q^k`.

     Equivalents: Magma V2.30 `#`. *)
  val cardinality : t -> IntInf.int

  (* `rate c` returns the exact information rate `k / n` (`0` if `n = 0`).

     Equivalents: Magma V2.30 `InformationRate`. *)
  val rate : t -> Rational.t

  (* `generatorMatrix c` returns the canonical RREF `k`-by-`n` generator matrix `G`.

     Equivalents: Magma V2.30 `GeneratorMatrix`. *)
  val generatorMatrix : t -> FiniteField.elt MatCtx.mat

  (* `parityCheckMatrix c` returns the canonical RREF `(n-k)`-by-`n` parity-check matrix `H` with `G * H^T = 0`.

     Equivalents: Magma V2.30 `ParityCheckMatrix`. *)
  val parityCheckMatrix : t -> FiniteField.elt MatCtx.mat

  (* `pivots c` returns the strictly increasing pivot column indices of `generatorMatrix c`. *)
  val pivots : t -> int vector

  (* `standardForm c` permutes columns of `c` into systematic `[I_k | A]` form.

     Equivalents: Magma V2.30 `StandardForm`. *)
  val standardForm : t -> standard_form

  (* `equal (c1, c2)` tests whether `c1` and `c2` are identical codes over the same field. *)
  val equal : t * t -> bool

  (* `isSubcode (sub, sup)` returns `true` iff every codeword of `sub` belongs to `sup`.

     Equivalents: Magma V2.30 `subset`. *)
  val isSubcode : t * t -> bool

  (* `member (c, v)` tests whether row vector `v` is a codeword of `c` (`v * H^T = 0`).

     Equivalents: Magma V2.30 `in`. *)
  val member : t * codeword -> bool

  (* `encode (c, msg)` maps an information vector `msg` of length `k` to `msg * G`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length msg <> dimension c`. *)
  val encode : t * codeword -> codeword

  (* `syndrome (c, v)` computes the syndrome vector `v * H^T` of length `n - k`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length v <> length c`.

     Equivalents: Magma V2.30 `Syndrome`. *)
  val syndrome : t * codeword -> codeword

  (* `hammingWeight v` returns the number of nonzero coordinates of `v`.

     Equivalents: Magma V2.30 `Weight`. *)
  val hammingWeight : codeword -> int

  (* `hammingDistance (u, v)` returns the Hamming distance between `u` and `v`.

     Raises: `MathError.Error` with `DimensionMismatch` if lengths differ.

     Equivalents: Magma V2.30 `Distance`. *)
  val hammingDistance : codeword * codeword -> int

  (* `applyPerm (p, v)` applies 1-based right-action permutation `p` to coordinates of `v`.

     Satisfies `(applyPerm (p, v))[i^p - 1] = v[i - 1]` so `applyPerm (q, applyPerm (p, v)) = applyPerm (Perm.compose (p, q), v)`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Perm.degree p <> Vector.length v`. *)
  val applyPerm : Perm.t * codeword -> codeword

  (* `permuteCode (p, c)` returns the coordinate-permuted code `{applyPerm (p, v) : v in c}`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Perm.degree p <> length c`. *)
  val permuteCode : Perm.t * t -> t

  (* ---- Duals and structural constructions ---- *)

  (* `dual c` returns the orthogonal dual code `C^perp = {v : v * G^T = 0}`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : t -> t

  (* `isSelfOrthogonal c` returns `true` iff `C <= C^perp` (`G * G^T = 0`).

     Equivalents: Magma V2.30 `IsSelfOrthogonal`. *)
  val isSelfOrthogonal : t -> bool

  (* `isSelfDual c` returns `true` iff `C = C^perp`.

     Equivalents: Magma V2.30 `IsSelfDual`. *)
  val isSelfDual : t -> bool

  (* `puncture (c, coords)` deletes 0-based coordinate positions `coords` from every codeword of `c`.

     Raises: `MathError.Error` with `Domain` if any coordinate index is out of `0 .. n - 1`.

     Equivalents: Magma V2.30 `PunctureCode`. *)
  val puncture : t * int list -> t

  (* `shorten (c, coords)` restricts `c` to codewords zero on 0-based `coords` and deletes those positions.

     Raises: `MathError.Error` with `Domain` if any coordinate index is out of `0 .. n - 1`.

     Equivalents: Magma V2.30 `ShortenCode`. *)
  val shorten : t * int list -> t

  (* `extend c` appends an overall parity-check coordinate `-sum c_i` to every codeword of `c`.

     Equivalents: Magma V2.30 `ExtendCode`. *)
  val extend : t -> t

  (* `plotkin (c1, c2)` forms the Plotkin `(u | u + v)` construction of length `2n` from same-length codes over the same field.

     Raises: `MathError.Error` with `RingMismatch` or `DimensionMismatch` if fields or lengths differ.

     Equivalents: Magma V2.30 `PlotkinSum`. *)
  val plotkin : t * t -> t

  (* `directSum (c1, c2)` forms the direct sum `[n1 + n2, k1 + k2]` over a common field.

     Raises: `MathError.Error` with `RingMismatch` if fields differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : t * t -> t

  (* `sum (c1, c2)` computes the linear sum `c1 + c2` of two same-length codes over a common field.

     Raises: `MathError.Error` with `RingMismatch` or `DimensionMismatch` if incompatible. *)
  val sum : t * t -> t

  (* `intersect (c1, c2)` computes the intersection `c1 cap c2` of two same-length codes over a common field.

     Raises: `MathError.Error` with `RingMismatch` or `DimensionMismatch` if incompatible.

     Equivalents: Magma V2.30 `meet`. *)
  val intersect : t * t -> t

  (* `hull c` returns the hull `C cap C^perp` of `c`.

     Equivalents: Magma V2.30 `Hull`. *)
  val hull : t -> t

  (* `subcode (c, gens)` builds the subcode of `c` spanned by codewords `gens`.

     Raises: `MathError.Error` with `Domain` if any vector in `gens` does not belong to `c`.

     Equivalents: Magma V2.30 `sub`. *)
  val subcode : t * codeword list -> t

  (* ---- Algebraic code families ---- *)

  (* `hammingCode (f, r)` constructs the `[(q^r - 1)/(q - 1), n - r, 3]` Hamming code over `f` (`r >= 2`).

     Raises: `MathError.Error` with `Domain` if `r < 2` or `Budget` if length exceeds budget.

     Equivalents: Magma V2.30 `HammingCode`. *)
  val hammingCode : FiniteField.field * int -> t

  (* `simplexCode (f, r)` constructs the `[(q^r - 1)/(q - 1), r, q^(r-1)]` simplex code (dual of Hamming).

     Raises: `MathError.Error` with `Domain` if `r < 2` or `Budget` if length exceeds budget.

     Equivalents: Magma V2.30 `SimplexCode`. *)
  val simplexCode : FiniteField.field * int -> t

  (* `binaryGolay23 ()` constructs the perfect `[23, 12, 7]` binary cyclic Golay code `G_23`.

     Equivalents: Magma V2.30 `GolayCode(GF(2), false)`. *)
  val binaryGolay23 : unit -> t

  (* `binaryGolay24 ()` constructs the self-dual doubly-even `[24, 12, 8]` extended binary Golay code `G_24`.

     Equivalents: Magma V2.30 `GolayCode(GF(2), true)`. *)
  val binaryGolay24 : unit -> t

  (* `ternaryGolay11 ()` constructs the perfect `[11, 6, 5]` ternary cyclic Golay code `G_11`.

     Equivalents: Magma V2.30 `GolayCode(GF(3), false)`. *)
  val ternaryGolay11 : unit -> t

  (* `ternaryGolay12 ()` constructs the self-dual `[12, 6, 6]` extended ternary Golay code `G_12`.

     Equivalents: Magma V2.30 `GolayCode(GF(3), true)`. *)
  val ternaryGolay12 : unit -> t

  (* `cyclicCode (f, n, genPoly)` constructs the cyclic code of length `n` over `f` generated by `gcd(genPoly, x^n - 1)`.

     Raises: `MathError.Error` with `Domain` if `n < 1`.

     Equivalents: Magma V2.30 `CyclicCode`. *)
  val cyclicCode : FiniteField.field * int * poly -> t

  (* `constacyclicCode (f, n, lambda, genPoly)` constructs the `lambda`-constacyclic code of length `n` over `f`.

     Raises: `MathError.Error` with `Domain` if `n < 1` or `lambda = 0`.

     Equivalents: Magma V2.30 `ConstaCyclicCode`. *)
  val constacyclicCode : FiniteField.field * int * FiniteField.elt * poly -> t

  (* `bchCode {field, length, delta, b}` builds the BCH code of length `n`, designed distance `delta`, and offset `b`.

     Requires `gcd(length, order field) = 1`, `1 <= delta <= length`, and `b >= 0`.

     Raises: `MathError.Error` with `Domain` on invalid parameters or `Budget` if oversized.

     Equivalents: Magma V2.30 `BCHCode`. *)
  val bchCode : {field : FiniteField.field, length : int, delta : int, b : int} -> t

  (* `reedSolomonCode (f, d)` constructs the narrow-sense `[q - 1, q - d, d]` Reed-Solomon code over `f`.

     Raises: `MathError.Error` with `Domain` if `q < 3` or `d < 1` or `d > q - 1`.

     Equivalents: Magma V2.30 `ReedSolomonCode`, `RSCode`. *)
  val reedSolomonCode : FiniteField.field * int -> t

  (* `generalizedReedSolomon (f, spec)` builds the `[n, k, n - k + 1]` GRS code `GRS_k(evalPoints, multipliers)` over `f`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if evaluation points are not distinct or multipliers vanish.

     Equivalents: Magma V2.30 `GRSCode`. *)
  val generalizedReedSolomon :
      FiniteField.field * {evalPoints : FiniteField.elt vector, multipliers : FiniteField.elt vector, dimension : int} -> t

  (* `reedMullerCode (r, m)` constructs the binary Reed-Muller code `RM(r, m)` of length `2^m` (`0 <= r <= m`).

     Raises: `MathError.Error` with `Domain` if `m < 0` or `r < 0` or `r > m`, or `Budget` if oversized.

     Equivalents: Magma V2.30 `ReedMullerCode`. *)
  val reedMullerCode : int * int -> t

  (* `quadraticResidueCode (f, p)` builds the `[p, (p + 1)/2]` cyclic quadratic residue code of odd prime length `p`.

     Requires `p` to be an odd prime such that `order f` is a quadratic residue modulo `p`.

     Raises: `MathError.Error` with `NotPrime` or `Domain` on invalid parameters.

     Equivalents: Magma V2.30 `QRCode`. *)
  val quadraticResidueCode : FiniteField.field * int -> t

  (* `classicalGoppaCode spec` constructs the subfield-subcode Goppa code `Gamma(support, goppaPoly)` over `baseField`.

     Requires `support` points in `extField` to be distinct and non-roots of `goppaPoly`.

     Raises: `MathError.Error` with `Domain` if `baseField` does not embed into `extField` or support/polynomial is invalid.

     Equivalents: Magma V2.30 `GoppaCode`. *)
  val classicalGoppaCode : {
    baseField : FiniteField.field,
    extField : FiniteField.field,
    goppaPoly : poly,
    support : FiniteField.elt vector
  } -> t

  (* ---- Minimum weight, weight distribution, MacWilliams, and coset leaders ---- *)

  (* `minimumWeight bdg c` computes the exact minimum Hamming weight via Brouwer-Zimmermann with lower-bound pruning.

     Returns `MathError.Undetermined` cleanly with proved `(lowerBound, upperBound)` if `#maxMinWeightNodes bdg` is reached.

     Equivalents: Magma V2.30 `MinimumWeight`, `MinimumDistance`. *)
  val minimumWeight : CodeBudget.t -> t -> (min_weight_result, min_weight_partial) MathError.decision

  (* `weightDistribution bdg c` computes the exact weight distribution `[(w, A_w)]` (using MacWilliams via dual when `k > n - k`).

     Raises: `MathError.Error` with `Budget` if `min(q^k, q^(n-k))` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `WeightDistribution`. *)
  val weightDistribution : CodeBudget.t -> t -> weight_dist

  (* `weightEnumerator bdg c` returns the univariate weight enumerator polynomial `sum A_w x^w` in `Z[x]`.

     Raises: `MathError.Error` with `Budget` if `min(q^k, q^(n-k))` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `WeightEnumerator`. *)
  val weightEnumerator : CodeBudget.t -> t -> IntPoly.t

  (* `macWilliams spec` computes the exact dual weight distribution via the Krawtchouk MacWilliams identity.

     Raises: `MathError.Error` with `Domain` if parameters are invalid or transformed counts are not exact integers.

     Equivalents: Magma V2.30 `MacWilliamsTransform`. *)
  val macWilliams : {q : IntInf.int, length : int, card : IntInf.int, weightDist : weight_dist} -> weight_dist

  (* `cosetLeaders bdg c` enumerates one minimum-weight coset leader `(syndrome, leader)` per coset of `c`.

     Raises: `MathError.Error` with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `CosetLeaders`. *)
  val cosetLeaders : CodeBudget.t -> t -> (codeword * codeword) list

  (* `coveringRadius bdg c` computes the exact covering radius (maximum weight among all coset leaders of `c`).

     Raises: `MathError.Error` with `Budget` if `q^(n - k)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `CoveringRadius`. *)
  val coveringRadius : CodeBudget.t -> t -> int

  (* ---- Decoding ---- *)

  (* `syndromeDecode bdg (c, r)` decodes received word `r` to a nearest codeword via minimum-weight coset leader lookup.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length r <> length c` or `Budget` if syndrome space exceeds `bdg`.

     Equivalents: Magma V2.30 `Decode`, `SyndromeDecoding`. *)
  val syndromeDecode : CodeBudget.t -> t * codeword -> codeword option

  (* `decodeBchRs spec r` decodes up to `t` errors in a BCH or Reed-Solomon code via Berlekamp-Massey, Chien search, and Forney's formula.

     Requires `alpha` to be a primitive `n`-th root of unity in `extField` and `alpha^b, ..., alpha^(b + 2t - 1)` to be code zeros.

     Raises: `MathError.Error` with `DimensionMismatch` or `Domain` on mismatched field or vector length.

     Equivalents: Magma V2.30 `Decode` (BCH/RS algebraic decoder). *)
  val decodeBchRs : {
    code : t,
    extField : FiniteField.field,
    alpha : FiniteField.elt,
    b : int,
    t : int
  } -> codeword -> codeword option

  (* ---- Automorphism groups and monomial equivalence ---- *)

  (* `automorphismGroup bdg c` computes the monomial automorphism group of `c` via `GraphIso.canonicalNauty`.

     For binary codes (`q = 2`), generators act on `1..n`; for `q > 2`, generators act faithfully on `1..n*(q-1)` coordinate-scalar pairs.

     Raises: `MathError.Error` with `Budget` if spanning codeword graph exceeds `bdg`.

     Equivalents: Magma V2.30 `AutomorphismGroup`, `MonomialGroup`. *)
  val automorphismGroup : CodeBudget.t -> t -> aut_group

  (* `permutationGroup bdg c` computes the pure coordinate permutation automorphism subgroup of `c` acting on `1..n`.

     Raises: `MathError.Error` with `Budget` if spanning codeword graph exceeds `bdg`.

     Equivalents: Magma V2.30 `PermutationGroup`. *)
  val permutationGroup : CodeBudget.t -> t -> aut_group

  (* `isMonomiallyEquivalent bdg (c1, c2)` tests whether `c1` and `c2` are monomially equivalent over their common field.

     Raises: `MathError.Error` with `Budget` if spanning codeword graphs exceed `bdg`.

     Equivalents: Magma V2.30 `IsEquivalent`. *)
  val isMonomiallyEquivalent : CodeBudget.t -> t * t -> bool

  (* ---- Classical bounds and BKLC table ---- *)

  (* `singletonBound (n, k)` returns the Singleton upper bound `n - k + 1` (`0` for `k = 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0` or `k < 0` or `k > n`.

     Equivalents: Magma V2.30 `SingletonBound`. *)
  val singletonBound : int * int -> int

  (* `hammingBound (q, n, k)` returns the sphere-packing (Hamming) upper bound on minimum distance for `[n, k]_q`.

     Raises: `MathError.Error` with `Domain` on invalid parameters. *)
  val hammingBound : IntInf.int * int * int -> int

  (* `plotkinBound (q, n, k)` returns the linear Plotkin upper bound on minimum distance for `[n, k]_q`.

     Raises: `MathError.Error` with `Domain` on invalid parameters. *)
  val plotkinBound : IntInf.int * int * int -> int

  (* `griesmerBound (q, k, d)` returns the Griesmer lower bound `sum_{i=0}^{k-1} ceil(d / q^i)` on length `n`.

     Raises: `MathError.Error` with `Domain` if `q < 2` or `k < 0` or `d < 0`.

     Equivalents: Magma V2.30 `GriesmerBound`. *)
  val griesmerBound : IntInf.int * int * int -> int

  (* `gilbertVarshamovBound (q, n, k)` returns the Varshamov existence lower bound on optimal distance for linear `[n, k]_q`.

     Raises: `MathError.Error` with `Domain` on invalid parameters.

     Equivalents: Magma V2.30 `GilbertVarshamovLinearBound`. *)
  val gilbertVarshamovBound : IntInf.int * int * int -> int

  (* `bklcBounds hookOpt (q, n, k)` queries optional pure `hookOpt`, then the compact built-in BKLC table, falling back to exact classical bounds.

     Raises: `MathError.Error` with `Domain` if `q < 2` or `n < 0` or `k < 0` or `k > n`.

     Equivalents: Magma V2.30 `BKLCLowerBound`, `BKLCUpperBound`, `BKLC`. *)
  val bklcBounds : bklc_hook option -> IntInf.int * int * int -> bklc_entry
end
