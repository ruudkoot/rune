(* `K`-additive codes over finite extension fields `F_{q^r}` (`K = F_q`), with
   trace-Euclidean, trace-Hermitian, and symplectic inner products, duals,
   self-orthogonality, exact weight enumerators, minimum Hamming weights, and
   nauty permutation automorphism groups (Magma V2.30 Chapter `H170`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H170`, `AdditiveCode`, `GeneratorMatrix`,
   `Dual`, `TraceDual`, `HermitianDual`, `SymplecticDual`,
   `IsSelfOrthogonal`, `IsSelfDual`, `WeightDistribution`,
   `WeightEnumerator`, `MinimumWeight`, `PermutationGroup`. *)
signature ADD_CODE =
sig
  (* ---- Types ---- *)

  (* Immutable `K`-additive code `C <= F^n` over extension `F / K` of `K`-dimension `k_K`. *)
  type t

  (* Codeword row vector of length `n` with entries in the extension field `F`. *)
  type codeword = FiniteField.elt vector

  (* Non-degenerate `K`-bilinear inner product on `F^n` defining additive duality. *)
  datatype inner_product =
      TraceEuclidean  (* `<u, v> = Tr_{F/K}(sum_j u_j * v_j)`. *)
    | TraceHermitian  (* `<u, v> = Tr_{F/K}(sum_j u_j * v_j^(q^(r/2)))` for even `[F : K] = r`. *)
    | Symplectic      (* Alternating form: CRSS `Tr(eta * sum u_j v_j^q)` when `r = 2`, else `Tr(sum (u_i v_{m+i} - u_{m+i} v_i))`. *)

  (* Sorted ascending `(weight, count)` distribution over `F^n` with `count > 0`. *)
  type weight_dist = (int * IntInf.int) list

  (* Exact minimum Hamming weight in `F^n` and a witnessing nonzero codeword. *)
  type min_weight_result = {
    distance : int,           (* Exact minimum Hamming weight (`0` for the zero additive code). *)
    witness : codeword option (* Nonzero codeword attaining `distance`, or `NONE` when `k_K = 0`. *)
  }

  (* Partial minimum-weight search summary returned when budget is exhausted. *)
  type min_weight_partial = {
    upperBound : int,              (* Best nonzero Hamming weight found before stopping. *)
    bestWitness : codeword option, (* Lowest-weight nonzero codeword seen so far. *)
    nodesVisited : int             (* Number of combinations checked before budget cutoff. *)
  }

  (* Coordinate permutation automorphism group summary via `GraphIso.canonicalNauty`. *)
  type aut_group = {
    generators : Perm.t list, (* Right-action generators on `1..n`. *)
    order : IntInf.int,       (* Exact automorphism group order. *)
    orbits : int list list    (* Disjoint coordinate orbits in `1..n`. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromGenerators {extField, baseField, length, gens}` builds the `baseField`-additive code in `extField^length` spanned by `gens`.

     Requires `baseField` to embed into `extField` (`prime baseField = prime extField` and `degree baseField | degree extField`).

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on invalid inputs.

     Equivalents: Magma V2.30 `AdditiveCode`. *)
  val fromGenerators : {
    extField : FiniteField.field,
    baseField : FiniteField.field,
    length : int,
    gens : codeword list
  } -> t

  (* `fromLinearCode (baseField, linCode)` views an `extField`-linear code as a `baseField`-additive code.

     Raises: `MathError.Error` with `Domain` if `baseField` does not embed into `LinCode.field linCode`. *)
  val fromLinearCode : FiniteField.field * LinCode.t -> t

  (* `extField c` returns the extension field `F = F_{q^r}`. *)
  val extField : t -> FiniteField.field

  (* `baseField c` returns the subfield `K = F_q`. *)
  val baseField : t -> FiniteField.field

  (* `extDegree c` returns the relative degree `r = [F : K]`. *)
  val extDegree : t -> int

  (* `length c` returns the block length `n` of `c` over `F`. *)
  val length : t -> int

  (* `kDimension c` returns the `K`-linear dimension `k_K` of `c` (`|C| = |K|^(k_K)`). *)
  val kDimension : t -> int

  (* `cardinality c` returns `|K|^(k_K)`. *)
  val cardinality : t -> IntInf.int

  (* `generatorMatrix c` returns the canonical `k_K`-by-`n` generator matrix over `F`. *)
  val generatorMatrix : t -> FiniteField.elt MatCtx.mat

  (* `baseMatrix c` returns the canonical RREF `k_K`-by-`(n * r)` matrix of `c` over `K`. *)
  val baseMatrix : t -> FiniteField.elt MatCtx.mat

  (* `equal (c1, c2)` tests whether `c1` and `c2` are identical additive codes over the same `F / K`. *)
  val equal : t * t -> bool

  (* `isSubcode (sub, sup)` returns `true` iff `sub` is contained in `sup`. *)
  val isSubcode : t * t -> bool

  (* `member (c, v)` tests whether `v in F^n` belongs to `c`. *)
  val member : t * codeword -> bool

  (* `hammingWeight v` returns the number of nonzero `F`-coordinates of `v`. *)
  val hammingWeight : codeword -> int

  (* ---- Inner products, duals, weights, and automorphisms ---- *)

  (* `innerProduct (c, ip, u, v)` evaluates the `K`-bilinear inner product `ip` of `u, v in F^n` returning an element of `K`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `ip` is undefined for `(r, n)` or lengths mismatch. *)
  val innerProduct : t * inner_product * codeword * codeword -> FiniteField.elt

  (* `dual (ip, c)` computes the exact orthogonal dual `C^perp` with respect to `ip`.

     Satisfies `|C| * |C^perp| = |F|^n` and `dual (ip, dual (ip, c)) = c`.

     Raises: `MathError.Error` with `Domain` if `ip` is not defined for `(extDegree c, length c)`.

     Equivalents: Magma V2.30 `Dual`, `TraceDual`, `HermitianDual`, `SymplecticDual`. *)
  val dual : inner_product * t -> t

  (* `isSelfOrthogonal (ip, c)` returns `true` iff `C <= dual (ip, c)`.

     Equivalents: Magma V2.30 `IsSelfOrthogonal`. *)
  val isSelfOrthogonal : inner_product * t -> bool

  (* `isSelfDual (ip, c)` returns `true` iff `C = dual (ip, c)`.

     Equivalents: Magma V2.30 `IsSelfDual`. *)
  val isSelfDual : inner_product * t -> bool

  (* `weightDistribution bdg c` computes the exact Hamming weight distribution over `F^n` (using MacWilliams via trace dual when smaller).

     Raises: `MathError.Error` with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `WeightDistribution`. *)
  val weightDistribution : CodeBudget.t -> t -> weight_dist

  (* `weightEnumerator bdg c` returns the univariate weight enumerator `sum A_w x^w` in `Z[x]`.

     Raises: `MathError.Error` with `Budget` if `min(|C|, |C^perp|)` exceeds `#maxCodewords bdg`.

     Equivalents: Magma V2.30 `WeightEnumerator`. *)
  val weightEnumerator : CodeBudget.t -> t -> IntPoly.t

  (* `minimumWeight bdg c` computes the exact minimum nonzero Hamming weight of `c` in `F^n`.

     Returns `MathError.Undetermined` cleanly if budget is exhausted before completion.

     Equivalents: Magma V2.30 `MinimumWeight`. *)
  val minimumWeight : CodeBudget.t -> t -> (min_weight_result, min_weight_partial) MathError.decision

  (* `automorphismGroup bdg c` computes the coordinate permutation automorphism group `Aut_perm(C) <= S_n` via `GraphIso.canonicalNauty`.

     Raises: `MathError.Error` with `Budget` if spanning codeword graph exceeds `bdg`.

     Equivalents: Magma V2.30 `PermutationGroup`. *)
  val automorphismGroup : CodeBudget.t -> t -> aut_group
end
