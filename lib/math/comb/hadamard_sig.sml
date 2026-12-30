(* Hadamard matrices over `{-1, +1}`: validation, Sylvester, Paley I/II, and
   Williamson constructions, normalization, 4-profiles, McKay graph-reduction
   canonical form, signed-permutation equivalence, and automorphism groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `IsHadamard`, `HadamardNormalize`,
   `HadamardCanonicalForm`, `IsHadamardEquivalent`, `HadamardAutomorphismGroup`,
   `HadamardInvariant`, `HadamardColumnDesign`, `HadamardRowDesign`. *)
signature HADAMARD =
sig
  (* ---- Types ---- *)

  (* Immutable validated `n`-by-`n` Hadamard matrix with entries in `{-1, +1}` and `H * H^T = n * I`. *)
  eqtype t

  (* Signed-permutation automorphism group summary from McKay graph reduction and `GraphIso.canonicalNauty`. *)
  type aut_group = {
    generators : Perm.t list,  (* Right-action generators on the `2n` signed row/column vertices. *)
    order : IntInf.int,        (* Exact automorphism group order `|Aut(H)|`. *)
    orbits : int list list     (* Disjoint orbits of the signed-permutation action. *)
  }

  (* Sorted histogram `(val, count)` of 4-tuple column inner products (`4-profile`). *)
  type profile4 = (int * int) list

  (* Signed row and column monomial equivalence witness `(P_r, S_r, P_c, S_c)`. *)
  type equiv_transform = {
    rowPerm : Perm.t,       (* 1-based permutation of rows. *)
    rowSigns : int vector,  (* Per-row sign flips in `{-1, +1}`. *)
    colPerm : Perm.t,       (* 1-based permutation of columns. *)
    colSigns : int vector   (* Per-column sign flips in `{-1, +1}`. *)
  }

  (* ---- Validation and conversions ---- *)

  (* `isHadamard m` tests whether `m` is square with entries in `{-1, +1}` satisfying `m * m^T = n * I`.

     Equivalents: Magma V2.30 `IsHadamard`. *)
  val isHadamard : IntMat.t -> bool

  (* `fromIntMat m` validates and wraps an `IntMat.t` as a Hadamard matrix.

     Raises: `MathError.Error` with `Domain` if `m` is not a Hadamard matrix. *)
  val fromIntMat : IntMat.t -> t

  (* `toIntMat h` extracts the underlying `n`-by-`n` integer matrix over `{-1, +1}`. *)
  val toIntMat : t -> IntMat.t

  (* `order h` returns the dimension `n` of `h`. *)
  val order : t -> int

  (* ---- Classical constructions ---- *)

  (* `sylvester k` builds the `2^k`-by-`2^k` Sylvester-Walsh Hadamard matrix (`k >= 0`).

     Raises: `MathError.Error` with `Domain` if `k < 0`, or `Budget` if `2^k` exceeds `MathBudget.default`. *)
  val sylvester : int -> t

  (* `paley1 q` builds the `(q + 1)`-by-`(q + 1)` Paley Type I Hadamard matrix for odd prime power `q = 3 (mod 4)`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power with `q mod 4 = 3`, or `Budget` if `q + 1` exceeds budget. *)
  val paley1 : IntInf.int -> t

  (* `paley2 q` builds the `2(q + 1)`-by-`2(q + 1)` Paley Type II Hadamard matrix for odd prime power `q = 1 (mod 4)`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power with `q mod 4 = 1`, or `Budget` if `2(q + 1)` exceeds budget. *)
  val paley2 : IntInf.int -> t

  (* `williamson (a, b, c, d)` builds a `4m`-by-`4m` Hadamard matrix from four symmetric commuting `{-1, +1}` Williamson matrices.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if inputs do not satisfy the Williamson identities. *)
  val williamson : IntMat.t * IntMat.t * IntMat.t * IntMat.t -> t

  (* `kronecker (h1, h2)` returns the Kronecker tensor product Hadamard matrix `h1 (x) h2`. *)
  val kronecker : t * t -> t

  (* `transpose h` returns the transposed Hadamard matrix `h^T`. *)
  val transpose : t -> t

  (* ---- Normalization, invariants, equivalence, and automorphisms ---- *)

  (* `normalize h` multiplies rows and columns by `+-1` so the first row and first column are all `+1`.

     Equivalents: Magma V2.30 `HadamardNormalize`. *)
  val normalize : t -> t

  (* `isNormalized h` returns `true` iff every entry in the first row and first column of `h` equals `+1`. *)
  val isNormalized : t -> bool

  (* `profile4 h` computes the 4-profile invariant of `h` (multiplicity table of `|sum_j h_{i1,j} h_{i2,j} h_{i3,j} h_{i4,j}|`).

     Equivalents: Magma V2.30 `HadamardInvariant`. *)
  val profile4 : t -> profile4

  (* `canonicalForm h` computes the McKay graph-reduction canonical representative of `h`'s Hadamard equivalence class.

     Equivalents: Magma V2.30 `HadamardCanonicalForm`. *)
  val canonicalForm : t -> t

  (* `isEquivalent (h1, h2)` tests whether `h1` and `h2` are equivalent under row/column permutations and sign flips.

     Equivalents: Magma V2.30 `IsHadamardEquivalent`. *)
  val isEquivalent : t * t -> bool

  (* `equivalenceTransform (h1, h2)` finds signed row/column permutations transforming `h1` into `h2`, or `NONE`.

     Equivalents: Magma V2.30 `IsHadamardEquivalent`. *)
  val equivalenceTransform : t * t -> equiv_transform option

  (* `automorphismGroup h` computes the Hadamard automorphism group via McKay's `4n`-vertex graph and `GraphIso.canonicalNauty`.

     Equivalents: Magma V2.30 `HadamardAutomorphismGroup`. *)
  val automorphismGroup : t -> aut_group

  (* `toDesignIncidence h` extracts the `(n - 1)`-by-`(n - 1)` 0-1 incidence matrix of the normalized Hadamard `2`-design (`n >= 4`).

     Raises: `MathError.Error` with `Domain` if `order h < 4`.

     Equivalents: Magma V2.30 `HadamardRowDesign`. *)
  val toDesignIncidence : t -> IntMat.t
end
