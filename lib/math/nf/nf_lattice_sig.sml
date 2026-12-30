(* Quadratic and Hermitian lattices over maximal orders `O_K` of algebraic
   number fields following Markus Kirschmer's algorithms and Magma V2.30
   Chapter `H32`.

   Uses Rune's global Magma/GAP row-vector convention: a full-rank `O_K`-lattice
   `L = sum_{i=0}^{n-1} a_i * v_i` inside a non-degenerate `n`-dimensional
   quadratic or Hermitian `K`-space `(V, Phi)` is represented by a Dedekind
   pseudobasis `[(a_0, v_0), ..., (a_{n-1}, v_{n-1})]` together with the
   ambient Gram matrix `Phi` (`Phi = sigma(Phi)^T`, pairing
   `Phi(u, v) = u * Phi * sigma(v)^T`). Provides exact ideal invariants
   (Steinitz, volume, scale, norm, dual), real-ball definiteness certification,
   exact `Z`-trace lattices, Fincke-Pohst short vectors, `O_K`-linear
   automorphism groups and isometry testing via Plesken-Souvignier with
   auxiliary endomorphism forms, local `pr`-adic Jordan decompositions and
   global genera, exact Kirschmer-Shimura-Siegel masses, and mass-certified
   Kneser `pr`-neighbor genus enumeration.

   Area: Mathematics

   Equivalents: Magma V2.30 `H32` (`NumberFieldLattice`, `QuadraticSpace`,
   `HermitianSpace`, `PseudoBasis`, `GramMatrix`, `Volume`, `Scale`, `Norm`,
   `Dual`, `IsDefinite`, `TraceLattice`, `ShortVectors`, `AutomorphismGroup`,
   `IsIsometric`, `JordanDecomposition`, `Genus`, `IsSameGenus`, `Mass`,
   `Neighbours`, `GenusRepresentatives`). *)
signature NF_LATTICE =
sig
  (* ---- Types ---- *)

  (* Ambient sesquilinear form kind: symmetric bilinear (`Quadratic`) or involution-Hermitian (`Hermitian`). *)
  datatype form_kind =
      Quadratic   (* Symmetric bilinear form `Phi = Phi^T` over `K` (`sigma = id`). *)
    | Hermitian   (* Hermitian form `Phi = sigma(Phi)^T` with respect to an order-2 field involution `sigma`. *)

  (* Local splitting behavior of a finite prime ideal `pr` in a Hermitian extension `E / F` (or `QuadraticPrime` for quadratic lattices). *)
  datatype prime_split =
      QuadraticPrime   (* Finite prime ideal of the base field of a quadratic lattice. *)
    | Split            (* Prime ideal `pr` of `E` with `sigma(pr) <> pr` (split over `F`). *)
    | Inert            (* Prime ideal `pr` of `E` with `sigma(pr) = pr` and nontrivial residue Frobenius. *)
    | Ramified         (* Prime ideal `pr` of `E` with `sigma(pr) = pr` and trivial residue action. *)

  (* Full-rank `O_K`-lattice inside a non-degenerate quadratic or Hermitian `K`-space. *)
  type t

  (* Alias for `t` matching Magma's `LatNF` / `nf_lattice` terminology. *)
  type nf_lattice = t

  (* Single `pr^scale`-modular component of a local `pr`-adic Jordan decomposition. *)
  type local_jordan_block = {
    scale : int,            (* Local `pr`-adic scale valuation `s` (`pr^s`-modular). *)
    dim : int,              (* Rank `n_s >= 1` of this Jordan component. *)
    sign : int,             (* Local determinant character in `{~1, 1}` (`1` where trivial or unramified). *)
    normVal : int,          (* Local `pr`-adic norm ideal valuation `v_pr(n(L_s))`. *)
    weightVal : int option, (* `SOME v_pr(w(L_s))` for dyadic quadratic blocks, `NONE` otherwise. *)
    isEven : bool           (* `true` for even / subnormal blocks (`n(L_s) subsetneq s(L_s)` at dyadic primes or odd-scale Hermitian). *)
  }

  (* Complete local Jordan invariant descriptor at a single prime ideal `pr`. *)
  type local_jordan = {
    prime : Nf.prime_ideal,           (* Finite prime ideal `pr` of `O_K`. *)
    split : prime_split,              (* Splitting type of `pr`. *)
    blocks : local_jordan_block list  (* Jordan blocks sorted by strictly increasing `scale`. *)
  }

  (* Global genus descriptor collecting form invariants and local Jordan symbols at all bad and dyadic primes. *)
  type genus_symbol = {
    kind : form_kind,                  (* Form kind (`Quadratic` or `Hermitian`). *)
    rank : int,                        (* Lattice rank `n`. *)
    volumeIdeal : Ideal.t,             (* Exact volume (discriminant) fractional ideal `v(L)`. *)
    scaleIdeal : Ideal.t,              (* Exact scale fractional ideal `s(L)`. *)
    normIdeal : Ideal.t,               (* Exact norm fractional ideal `n(L)`. *)
    isDefinite : bool,                 (* Whether the lattice is totally positive definite. *)
    localSymbols : local_jordan list   (* Local Jordan data at all primes dividing `2 * disc * v(L)`. *)
  }

  (* Finite `O_K`-linear automorphism group `Aut_{O_K}(L)` acting on rows by right multiplication (`U * Phi * U^* = Phi`). *)
  type auto_group = {
    order : IntInf.int,                     (* Exact finite order `|Aut_{O_K}(L)|`. *)
    generators : Nf.elt vector vector list  (* Generating `n`-by-`n` matrices `U in GL_n(K)` preserving `L` and `Phi`. *)
  }

  (* Explicit resource budget capping Kneser `pr`-neighbor genus enumeration. *)
  type neighbor_opts = {
    maxClasses : int,     (* Maximum distinct isometry classes to collect before returning `Undetermined`. *)
    maxNeighbors : int,   (* Maximum candidate `pr`-neighbors to construct across all primes. *)
    math : MathBudget.t   (* Underlying arithmetic and iteration resource budget. *)
  }

  (* Default Kneser genus-enumeration budget (`maxClasses = 64`, `maxNeighbors = 2048`, `math = MathBudget.default`). *)
  val defaultNeighborOpts : neighbor_opts

  (* ---- Construction and pseudobasis operations ---- *)

  (* `quadraticLattice {nf, gram, pseudoBasis}` constructs a quadratic `O_K`-lattice over `nf`.

     Defaults to the free lattice `O_K^n` when `pseudoBasis = NONE`; validates that `gram` is symmetric and non-degenerate.

     Raises: `MathError.Error` with `DimensionMismatch` on non-square `gram` or mismatched vector lengths, `Domain` if `gram` is asymmetric or a coefficient ideal is zero, or `Singular` if `gram` or `pseudoBasis` is degenerate.

     Equivalents: Magma V2.30 `NumberFieldLattice`, `QuadraticSpace`. *)
  val quadraticLattice : {
    nf : Nf.t,
    gram : Nf.elt vector vector,
    pseudoBasis : (Ideal.t * Nf.elt vector) list option
  } -> t

  (* `hermitianLattice {nf, involution, gram, pseudoBasis}` constructs a Hermitian `O_K`-lattice over `nf`.

     Validates that `involution` is a nontrivial order-2 automorphism of `O_K` and `gram = sigma(gram)^T` is non-degenerate; defaults to free `O_K^n` when `pseudoBasis = NONE`.

     Raises: `MathError.Error` with `Domain` if `involution` is not a nontrivial field involution or `gram` is not Hermitian, `DimensionMismatch` on ragged dimensions, or `Singular` if `gram` or `pseudoBasis` is degenerate.

     Equivalents: Magma V2.30 `NumberFieldLattice`, `HermitianSpace`. *)
  val hermitianLattice : {
    nf : Nf.t,
    involution : Nf.elt -> Nf.elt,
    gram : Nf.elt vector vector,
    pseudoBasis : (Ideal.t * Nf.elt vector) list option
  } -> t

  (* `freeQuadraticLattice (nf, gram)` constructs the free quadratic lattice `O_K^n` with symmetric non-degenerate Gram matrix `gram`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` on invalid `gram`.

     Equivalents: Magma V2.30 `NumberFieldLattice`. *)
  val freeQuadraticLattice : Nf.t * Nf.elt vector vector -> t

  (* `freeHermitianLattice (nf, involution, gram)` constructs the free Hermitian lattice `O_K^n` with involution `involution` and Gram `gram`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` on invalid `involution` or `gram`.

     Equivalents: Magma V2.30 `NumberFieldLattice`. *)
  val freeHermitianLattice : Nf.t * (Nf.elt -> Nf.elt) * Nf.elt vector vector -> t

  (* `rank l` returns the `O_K`-rank `n` of lattice `l`.

     Equivalents: Magma V2.30 `Rank`. *)
  val rank : t -> int

  (* `baseField l` returns the underlying number field `K` of lattice `l`.

     Equivalents: Magma V2.30 `BaseRing`. *)
  val baseField : t -> Nf.t

  (* `formKind l` returns `Quadratic` or `Hermitian`. *)
  val formKind : t -> form_kind

  (* `gramMatrix l` returns the ambient `n`-by-`n` Gram matrix `Phi` of lattice `l`.

     Equivalents: Magma V2.30 `InnerProductMatrix`, `GramMatrix`. *)
  val gramMatrix : t -> Nf.elt vector vector

  (* `pseudoBasis l` returns the Dedekind pseudobasis `[(a_0, v_0), ..., (a_{n-1}, v_{n-1})]` of lattice `l`.

     Equivalents: Magma V2.30 `PseudoBasis`. *)
  val pseudoBasis : t -> (Ideal.t * Nf.elt vector) list

  (* `steinitzClass l` returns a fractional ideal representing the Steinitz class `prod a_i` of lattice `l`.

     Equivalents: Magma V2.30 `SteinitzClass`. *)
  val steinitzClass : t -> Ideal.t

  (* `isFree l` returns `true` iff `l` is a free `O_K`-module (equivalently `steinitzClass l` is principal or `rank l = 0`).

     Equivalents: Magma V2.30 `IsFree`. *)
  val isFree : t -> bool

  (* `volumeIdeal l` computes the exact volume (discriminant) fractional ideal `det(B * Phi * sigma(B)^T) * prod (a_i * sigma(a_i))` of `l`.

     Equivalents: Magma V2.30 `Volume`. *)
  val volumeIdeal : t -> Ideal.t

  (* `scaleIdeal l` computes the exact scale fractional ideal `s(l) = <Phi(x, y) : x, y in l>` of `l`.

     Equivalents: Magma V2.30 `Scale`. *)
  val scaleIdeal : t -> Ideal.t

  (* `normIdeal l` computes the exact norm fractional ideal `n(l) = <Phi(x, x) : x in l>` of `l`.

     Equivalents: Magma V2.30 `Norm`. *)
  val normIdeal : t -> Ideal.t

  (* `isIntegral l` returns `true` iff `scaleIdeal l` is contained in `O_K`.

     Equivalents: Magma V2.30 `IsIntegral`. *)
  val isIntegral : t -> bool

  (* `isModular l` returns `true` iff `l` is `s(l)`-modular (`volumeIdeal l = scaleIdeal(l)^n` or `rank l = 0`).

     Equivalents: Magma V2.30 `IsModular`. *)
  val isModular : t -> bool

  (* `isUnimodular l` returns `true` iff `l` is integral with `volumeIdeal l = O_K`.

     Equivalents: Magma V2.30 `IsUnimodular`. *)
  val isUnimodular : t -> bool

  (* `dualLattice l` computes the exact dual lattice `l^# = {x in V : Phi(x, l) <= O_K}`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dualLattice : t -> t

  (* `directSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2` over a common base field and form kind.

     Raises: `MathError.Error` with `RingMismatch` if base fields, form kinds, or involutions differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : t * t -> t

  (* `scale (l, alpha)` rescales the ambient Gram matrix `Phi |-> alpha * Phi` by nonzero `alpha` (fixed by `sigma` for Hermitian lattices).

     Raises: `MathError.Error` with `Domain` if `alpha = 0` or `sigma(alpha) <> alpha`.

     Equivalents: Magma V2.30 `Rescale`. *)
  val scale : t * Nf.elt -> t

  (* `rescaleIdeal (l, a)` replaces lattice `l` by `a * l` (multiplying every coefficient ideal by nonzero fractional ideal `a`).

     Raises: `MathError.Error` with `Domain` if `a` is the zero ideal.

     Equivalents: Magma V2.30 `a * L`. *)
  val rescaleIdeal : t * Ideal.t -> t

  (* ---- Definiteness, trace lattice, short vectors, automorphisms, and isometry ---- *)

  (* `isDefinite l` certifies via `RealBall` Sylvester minors whether `l` is totally positive definite.

     Requires totally real `K` for quadratic lattices or a CM field `E` with complex-conjugation involution for Hermitian lattices.

     Equivalents: Magma V2.30 `IsDefinite`. *)
  val isDefinite : t -> bool

  (* `traceLattice l` builds the exact rational `Z`-lattice of rank `n * [K : Q]` with Gram matrix `Tr_{K/Q}(Phi(u_i, u_j))` on a `Z`-basis of `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not totally positive definite.

     Equivalents: Magma V2.30 `TraceLattice`. *)
  val traceLattice : t -> LatticeExt.t

  (* `shortVectors {lattice, bound, maxVecs}` enumerates nonzero half-space vectors in `lattice` of trace norm `<= bound`.

     Uses exact Fincke-Pohst enumeration on `traceLattice lattice`.

     Raises: `MathError.Error` with `Domain` if `lattice` is not definite or `bound < 0`.

     Equivalents: Magma V2.30 `ShortVectors`. *)
  val shortVectors : {
    lattice : t,
    bound : Rational.t,
    maxVecs : int option
  } -> (Nf.elt vector * Rational.t) list

  (* `automorphismGroup l` computes the exact finite `O_K`-linear automorphism group `Aut_{O_K}(l)`.

     Uses `Lattice.qfAuto` on the trace lattice augmented with auxiliary `O_K`-basis multiplication forms.

     Raises: `MathError.Error` with `Domain` if `l` is not totally positive definite.

     Equivalents: Magma V2.30 `AutomorphismGroup`. *)
  val automorphismGroup : t -> auto_group

  (* `automorphismOrder l` returns the exact finite order `|Aut_{O_K}(l)|` of definite lattice `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not totally positive definite.

     Equivalents: Magma V2.30 `AutomorphismGroup` order. *)
  val automorphismOrder : t -> IntInf.int

  (* `isIsometric (l1, l2)` tests whether definite lattices `l1` and `l2` are `O_K`-isometric.

     Returns `SOME U` (`U in GL_n(K)` mapping `l1` onto `l2` on the right with `U * Phi_2 * sigma(U)^T = Phi_1`) or `NONE`.

     Raises: `MathError.Error` with `Domain` if either lattice is not totally positive definite.

     Equivalents: Magma V2.30 `IsIsometric`. *)
  val isIsometric : t * t -> Nf.elt vector vector option

  (* ---- Local Jordan decompositions, genus, and exact mass ---- *)

  (* `localJordan (l, pr)` computes the local `pr`-adic Jordan decomposition of lattice `l` at prime ideal `pr`.

     Includes dyadic scale, norm, and weight invariants for quadratic lattices and split/inert/ramified blocks for Hermitian lattices.

     Raises: `MathError.Error` with `NotPrime` or `Domain` if `pr` is invalid for `baseField l`.

     Equivalents: Magma V2.30 `JordanDecomposition`. *)
  val localJordan : t * Nf.prime_ideal -> local_jordan_block list

  (* `genus l` computes the global genus descriptor of `l` across all bad and dyadic primes.

     Equivalents: Magma V2.30 `Genus`. *)
  val genus : t -> genus_symbol

  (* `isSameGenus (l1, l2)` tests whether lattices `l1` and `l2` belong to the same global genus.

     Checks form kind, base field, archimedean signature, and exact local isometry at every finite prime including dyadic primes.

     Equivalents: Magma V2.30 `IsSameGenus`. *)
  val isSameGenus : t * t -> bool

  (* `mass l` computes the exact Kirschmer-Shimura-Siegel mass `sum_{[M] in gen(l)} 1 / |Aut_{O_K}(M)|`.

     Supports definite quadratic lattices over totally real fields and definite Hermitian lattices over imaginary quadratic fields.

     Raises: `MathError.Error` with `Domain` if `l` is not definite or `rank l = 0`, `Unsupported` for unsupported base-field / L-value regimes, or `Budget` if an evaluation budget is exceeded.

     Equivalents: Magma V2.30 `Mass`. *)
  val mass : t -> Rational.t

  (* ---- Kneser `pr`-neighbors and mass-certified genus enumeration ---- *)

  (* `pNeighbours (l, pr)` returns all distinct non-isometric Kneser `pr`-neighbors of `l` at good prime `pr`.

     Requires `pr` not dividing `2 * v(l)` for quadratic or inert Hermitian lattices, and `pr` not dividing `v(l)` for split Hermitian lattices.

     Raises: `MathError.Error` with `Domain` if `l` is not integral, `rank l < 2`, or `pr` is not a good neighbor prime, or `Budget` if the projective isotropic space exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `Neighbours`. *)
  val pNeighbours : t * Nf.prime_ideal -> t list

  (* `genusRepresentatives opts l` enumerates all isometry classes in `gen(l)` via Kneser `pr`-neighbors certified by `mass l`.

     Returns `MathError.Decided reps` once `sum 1 / |Aut(L_i)| = mass l`, or `MathError.Undetermined {reason, partial}` if `opts` budget is reached first.

     Raises: `MathError.Error` with `Domain` if `l` is not definite integral or `rank l = 0`.

     Equivalents: Magma V2.30 `GenusRepresentatives`. *)
  val genusRepresentatives : neighbor_opts -> t -> (t list, t list) MathError.decision
end
