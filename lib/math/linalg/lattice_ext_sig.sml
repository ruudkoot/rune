(* Extended lattice constructions, sublattices, duals, overlays, Voronoi cells,
   Conway-Sloane local Jordan decompositions and genus symbols, exact
   Smith-Minkowski-Siegel mass formula, and Kneser `p`-neighbor genus
   enumeration following Magma V2.30 Chapter `H31`.

   Follows Rune's global Magma/GAP row-basis convention: a lattice of rank `r`
   in `Q^d` has full-rank `r`-by-`d` basis matrix `B`, ambient symmetric
   positive-definite inner product `M`, and Gram matrix `G = B * M * B^T`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H31` (`StandardLattice`, `LatticeWithGram`,
   `RootLattice`, `LeechLattice`, `CoxeterToddLattice`, `BarnesWallLattice`,
   `Sublattice`, `EvenSublattice`, `Dual`, `DirectSum`, `TensorProduct`,
   `Index`, `Determinant`, `IsIntegral`, `IsEven`, `IsUnimodular`, `Level`,
   `VoronoiCell`, `JordanDecomposition`, `Genus`, `IsSameGenus`, `Mass`,
   `Neighbours`, `GenusRepresentatives`). *)
signature LATTICE_EXT =
sig
  (* ---- Types ---- *)

  (* Exact positive-definite rational lattice in row-basis convention (`G = B * M * B^T`). *)
  type t

  (* Irreducible root lattice family tag (`A_n`, `D_n`, `E_6`, `E_7`, `E_8`). *)
  datatype root_type =
      RootA of int     (* Root lattice `A_n` (`n >= 1`, det `n + 1`). *)
    | RootD of int     (* Root lattice `D_n` (`n >= 3`, det `4`). *)
    | RootE6           (* Exceptional root lattice `E_6` (rank `6`, det `3`). *)
    | RootE7           (* Exceptional root lattice `E_7` (rank `7`, det `2`). *)
    | RootE8           (* Exceptional even unimodular lattice `E_8` (rank `8`, det `1`). *)

  (* Exact Voronoi cell of a lattice in lattice basis coordinates. *)
  type voronoi_cell = {
    relevantVectors : IntInf.int vector list, (* Facet-defining relevant vectors `v` (`<x, v> <= <v, v>/2`). *)
    vertices : Rational.t vector list,        (* Exact rational Voronoi vertices in basis coordinates. *)
    coveringRadiusSq : Rational.t             (* Exact squared covering radius `max ||u||^2`. *)
  }

  (* Single `p^scale`-modular component of a `p`-adic Jordan decomposition. *)
  type jordan_block = {
    scale : int,               (* `p`-adic scale valuation `q` (`p^q * f_q`). *)
    dim : int,                 (* Rank `n_q >= 1` of the unimodular Jordan block `f_q`. *)
    sign : int,                (* Conway-Sloane sign in `{~1, 1}` (`(det/p)` for odd `p`, `(2/det)` for `p = 2`). *)
    isTypeII : bool,           (* `true` for even Type II `2`-adic blocks, `false` otherwise. *)
    detMod8 : int option,      (* `SOME (det(f_q) mod 8)` in `{1, 3, 5, 7}` at `p = 2`, else `NONE`. *)
    oddity : int option        (* `SOME (trace mod 8)` for Type I blocks at `p = 2`, else `NONE`. *)
  }

  (* Complete `p`-adic Jordan decomposition of an integral lattice at prime `p`. *)
  type local_jordan = {
    prime : IntInf.int,          (* Local prime `p`. *)
    blocks : jordan_block list   (* Jordan components sorted by strictly increasing `scale`. *)
  }

  (* Canonical Type I compartment in a `2`-adic Conway-Sloane genus symbol. *)
  type two_adic_compartment = {
    startScale : int,            (* Smallest scale in the compartment. *)
    endScale : int,              (* Largest scale in the compartment. *)
    oddity : int                 (* Canonical compartment oddity modulo `8`. *)
  }

  (* Canonical `2`-adic train after Conway-Sloane sign-walking normalization. *)
  type two_adic_train = {
    startScale : int,                          (* Leftmost occupied scale in the train. *)
    endScale : int,                            (* Rightmost occupied scale in the train. *)
    signProd : int,                            (* Invariant sign product in `{~1, 1}` across the train. *)
    compartments : two_adic_compartment list   (* Normalized Type I compartments inside the train. *)
  }

  (* Canonical global Conway-Sloane genus symbol of an integral positive-definite lattice. *)
  type genus_symbol = {
    rank : int,                            (* Lattice rank `n`. *)
    discriminant : IntInf.int,             (* Gram determinant `det(G)`. *)
    inertia : int * int,                   (* Sylvester inertia `(n, 0)`. *)
    isEven : bool,                         (* Whether the lattice is even integral. *)
    twoAdicBlocks : jordan_block list,     (* Raw `2`-adic Jordan decomposition blocks. *)
    twoAdicTrains : two_adic_train list,   (* Canonical sign-walked `2`-adic train invariants. *)
    oddSymbols : local_jordan list         (* Canonical `p`-adic Jordan invariants at all odd `p | det(G)`. *)
  }

  (* Budget parameters capping Kneser `p`-neighbor genus enumeration. *)
  type genus_opts = {
    maxReps : int,              (* Maximum distinct isometry classes to collect before stopping. *)
    maxSteps : int,             (* Maximum neighbor-construction steps across all primes. *)
    maxPrime : IntInf.int       (* Largest good prime `p` to try when exploring spinor genera. *)
  }

  (* Default Kneser genus-enumeration budget (`maxReps = 128`, `maxSteps = 4096`, `maxPrime = 31`). *)
  val defaultGenusOpts : genus_opts

  (* ---- Construction and inspection ---- *)

  (* `fromGram gram` constructs a lattice with basis `I_n` and positive-definite integer Gram matrix `gram`.

     Raises: `MathError.Error` with `Domain` if `gram` is not symmetric positive definite, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `LatticeWithGram`. *)
  val fromGram : IntMat.t -> t

  (* `fromRatGram gram` constructs a rational lattice with basis `I_n` and positive-definite rational Gram matrix `gram`.

     Raises: `MathError.Error` with `Domain` if `gram` is not symmetric positive definite, or `DimensionMismatch` if non-square.

     Equivalents: Magma V2.30 `LatticeWithGram`. *)
  val fromRatGram : RatMat.t -> t

  (* `fromBasis basis` constructs a Euclidean lattice in `Q^d` spanned by the linearly independent rows of `basis`.

     Raises: `MathError.Error` with `Singular` if `basis` does not have full row rank.

     Equivalents: Magma V2.30 `Lattice`. *)
  val fromBasis : RatMat.t -> t

  (* `fromBasisWithInner (basis, inner)` constructs a lattice with row basis `basis` and ambient positive-definite form `inner`.

     Raises: `MathError.Error` with `DimensionMismatch`, `Domain`, or `Singular` on invalid dimensions, form, or rank.

     Equivalents: Magma V2.30 `Lattice(B, M)`. *)
  val fromBasisWithInner : RatMat.t * RatMat.t -> t

  (* `rank l` returns the rank `r` of lattice `l`.

     Equivalents: Magma V2.30 `Rank`. *)
  val rank : t -> int

  (* `degree l` returns the ambient space dimension `d` of lattice `l`.

     Equivalents: Magma V2.30 `Degree`. *)
  val degree : t -> int

  (* `basisMatrix l` returns the `r`-by-`d` rational row-basis matrix `B` of `l`.

     Equivalents: Magma V2.30 `BasisMatrix`. *)
  val basisMatrix : t -> RatMat.t

  (* `innerProductMatrix l` returns the ambient `d`-by-`d` symmetric inner-product matrix `M` of `l`.

     Equivalents: Magma V2.30 `InnerProductMatrix`. *)
  val innerProductMatrix : t -> RatMat.t

  (* `gramMatrix l` returns the exact rational `r`-by-`r` Gram matrix `G = B * M * B^T` of `l`.

     Equivalents: Magma V2.30 `GramMatrix`. *)
  val gramMatrix : t -> RatMat.t

  (* `intGramMatrix l` returns the exact integer Gram matrix of integral lattice `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not integral. *)
  val intGramMatrix : t -> IntMat.t

  (* `discriminant l` returns the exact Gram determinant `det(G)` of `l`.

     Equivalents: Magma V2.30 `Determinant`. *)
  val discriminant : t -> Rational.t

  (* `isIntegral l` returns `true` iff every entry of `gramMatrix l` is an integer.

     Equivalents: Magma V2.30 `IsIntegral`. *)
  val isIntegral : t -> bool

  (* `isEven l` returns `true` iff `l` is integral and every diagonal entry of `gramMatrix l` is even.

     Equivalents: Magma V2.30 `IsEven`. *)
  val isEven : t -> bool

  (* `isUnimodular l` returns `true` iff `l` is integral with `discriminant l = 1`.

     Equivalents: Magma V2.30 `IsUnimodular`. *)
  val isUnimodular : t -> bool

  (* `level l` returns the smallest positive integer `N` such that `N * G^(-1)` is even integral.

     Raises: `MathError.Error` with `Domain` if `l` is not integral or has rank `0`.

     Equivalents: Magma V2.30 `Level`. *)
  val level : t -> IntInf.int

  (* `scale (c, l)` rescales the inner product and Gram matrix of `l` by positive rational `c > 0`.

     Raises: `MathError.Error` with `Domain` if `c <= 0`.

     Equivalents: Magma V2.30 `ScaledLattice`. *)
  val scale : Rational.t * t -> t

  (* `lllReduce l` returns an isometric basis representation of `l` with LLL-reduced Gram matrix.

     Equivalents: Magma V2.30 `LLL`. *)
  val lllReduce : t -> t

  (* ---- Standard, root, and exceptional lattices ---- *)

  (* `standardLattice n` returns the standard Euclidean integer lattice `Z^n` (`n >= 0`).

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `StandardLattice`. *)
  val standardLattice : int -> t

  (* `rootLattice rt` constructs the exact irreducible root lattice `A_n`, `D_n`, `E_6`, `E_7`, or `E_8`.

     Raises: `MathError.Error` with `Domain` if `RootA n` has `n < 1` or `RootD n` has `n < 3`.

     Equivalents: Magma V2.30 `Lattice("A", n)`, `Lattice("D", n)`, `Lattice("E", k)`. *)
  val rootLattice : root_type -> t

  (* `leechLattice ()` constructs the exact 24-dimensional even unimodular Leech lattice `Lambda_24` (det `1`, min norm `4`).

     Built algebraically from the extended binary Golay code `G_24` with zero roots.

     Equivalents: Magma V2.30 `Lattice("Lambda", 24)`. *)
  val leechLattice : unit -> t

  (* `coxeterToddK12 ()` constructs the exact 12-dimensional 3-modular Coxeter-Todd lattice `K_12` (det `729`, min norm `4`, kissing number `756`).

     Equivalents: Magma V2.30 `Lattice("Kappa", 12)`. *)
  val coxeterToddK12 : unit -> t

  (* `barnesWallBW16 ()` constructs the exact 16-dimensional 2-modular Barnes-Wall lattice `BW_16` (det `256`, min norm `4`, kissing number `4320`).

     Equivalents: Magma V2.30 `Lattice("Lambda", 16)`. *)
  val barnesWallBW16 : unit -> t

  (* ---- Sublattices, duals, overlays, direct sums, and tensor products ---- *)

  (* `sublattice (l, coords)` constructs the sublattice of `l` generated by rows of integer coordinate matrix `coords`.

     Raises: `MathError.Error` with `DimensionMismatch` if `IntMat.cols coords <> rank l`.

     Equivalents: Magma V2.30 `sub`. *)
  val sublattice : t * IntMat.t -> t

  (* `evenSublattice l` returns the maximal even sublattice `{v in l : <v, v> == 0 (mod 2)}` of integral lattice `l`.

     Raises: `MathError.Error` with `Domain` if `l` is not integral.

     Equivalents: Magma V2.30 `EvenSublattice`. *)
  val evenSublattice : t -> t

  (* `dualLattice l` returns the dual lattice `L^* = {x in L (x) Q : <x, v> in Z for all v in L}` with Gram `G^(-1)`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dualLattice : t -> t

  (* `overlayLattice (l, glueVecs)` constructs the overlattice `L + sum Z * g_i` from rational basis-coordinate vectors `glueVecs`.

     Raises: `MathError.Error` with `DimensionMismatch` if any vector length differs from `rank l`.

     Equivalents: Magma V2.30 `Lattice` overlattice construction. *)
  val overlayLattice : t * Rational.t vector list -> t

  (* `directSum (l1, l2)` forms the orthogonal direct sum `l1 (+) l2`.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : t * t -> t

  (* `directSumList ls` forms the orthogonal direct sum of all lattices in `ls`.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSumList : t list -> t

  (* `tensorProduct (l1, l2)` forms the Kronecker tensor product lattice `l1 (x) l2`.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : t * t -> t

  (* `index (superL, subL)` computes the positive integer index `[superL : subL]` when `subL <= superL` of equal rank.

     Raises: `MathError.Error` with `Domain` if ambient inner products differ or `subL` is not a sublattice of `superL`, or `DimensionMismatch` if ranks differ.

     Equivalents: Magma V2.30 `Index`. *)
  val index : t * t -> IntInf.int

  (* ---- Voronoi cell ---- *)

  (* `voronoiCell l` computes the exact relevant vectors, Voronoi vertices, and squared covering radius of `l`.

     Enumerates shortest coset representatives across the `2^n - 1` nonzero cosets of `L / 2L` and computes vertices via exact double description.

     Raises: `MathError.Error` with `Domain` if `rank l = 0` or `Budget` if rank or vertex count exceeds budget.

     Equivalents: Magma V2.30 `VoronoiCell`, `VoronoiRelevantVectors`, `CoveringRadius`. *)
  val voronoiCell : t -> voronoi_cell

  (* ---- Conway-Sloane local Jordan decomposition, genus, and Smith-Minkowski-Siegel mass ---- *)

  (* `localJordan (l, p)` computes the exact `p`-adic Jordan decomposition of integral lattice `l` at prime `p`.

     Raises: `MathError.Error` with `Domain` if `l` is not integral or `p` is not prime.

     Equivalents: Magma V2.30 `JordanDecomposition`. *)
  val localJordan : t * IntInf.int -> local_jordan

  (* `genusSymbol l` computes the canonical Conway-Sloane global genus symbol of integral lattice `l`.

     Normalizes `2`-adic trains and compartments via Conway-Sloane sign-walking so two integral lattices share a genus iff their symbols agree.

     Raises: `MathError.Error` with `Domain` if `l` is not integral.

     Equivalents: Magma V2.30 `Genus`, `GenusSymbol`. *)
  val genusSymbol : t -> genus_symbol

  (* `isSameGenus (l1, l2)` tests whether integral lattices `l1` and `l2` belong to the same global Conway-Sloane genus.

     Raises: `MathError.Error` with `Domain` if either lattice is not integral.

     Equivalents: Magma V2.30 `IsSameGenus`. *)
  val isSameGenus : t * t -> bool

  (* `mass l` computes the exact Smith-Minkowski-Siegel mass `sum_{[M] in gen(L)} 1 / |Aut(M)|` as an exact `Rational.t`.

     Uses Conway-Sloane's exact `p`-mass formula with exact Bernoulli numbers and Dirichlet `L`-values.

     Raises: `MathError.Error` with `Domain` if `rank l = 0` or `Budget` if Dirichlet conductor exceeds budget.

     Equivalents: Magma V2.30 `Mass`. *)
  val mass : t -> Rational.t

  (* ---- Kneser `p`-neighbor method and certified genus enumeration ---- *)

  (* `pNeighbours (l, p)` returns all non-isometric Kneser `p`-neighbor lattices of integral lattice `l` at good prime `p`.

     Requires odd prime `p` not dividing `det(G)` (or `p = 2` for an even lattice with odd `det(G)`).

     Raises: `MathError.Error` with `Domain` on invalid `l` or bad prime `p`, or `Budget` if projective space exceeds budget.

     Equivalents: Magma V2.30 `Neighbours`. *)
  val pNeighbours : t * IntInf.int -> t list

  (* `genusRepresentatives opts l` enumerates all isometry classes in the genus of `l` via Kneser `p`-neighbors certified by `mass l`.

     Returns `MathError.Decided reps` once `sum_{M in reps} 1 / |Aut(M)| = mass l`, or `MathError.Undetermined` if `opts` budget is reached first.

     Raises: `MathError.Error` with `Domain` if `l` is not integral or `rank l = 0`.

     Equivalents: Magma V2.30 `GenusRepresentatives`. *)
  val genusRepresentatives : genus_opts -> t -> (t list, t list) MathError.decision
end
