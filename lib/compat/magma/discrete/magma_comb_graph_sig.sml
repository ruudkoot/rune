(* Magma V2.30 typed compatibility facades for Enumerative Combinatorics
   (`H157`), Young Tableaux (`H158`), Symmetric Functions (`H159`), Incidence
   Structures and Designs (`H160`), Hadamard Matrices (`H161`), Graphs
   (`H162`), Multigraphs (`H163`), and Networks (`H164`).

   Wraps `Comb`, `Tableau`, `SymFn`, `Design`, `Hadamard`, `AlgGraph`, and
   `AlgNetwork` with exact Magma V2.30 intrinsic names.

   Area: Mathematics

   Equivalents: Magma V2.30 `H157` (`Enumerative Combinatorics`), `H158`
   (`Partitions, Words and Young Tableaux`), `H159` (`Symmetric Functions`),
   `H160` (`Incidence Structures and Designs`), `H161` (`Hadamard Matrices`),
   `H162` (`Graphs`), `H163` (`Multigraphs`), `H164` (`Networks`). *)

(* Magma V2.30 Enumerative Combinatorics compatibility facade (`H157`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H157` (`Factorial`, `Binomial`, `Multinomial`,
   `Fibonacci`, `StirlingFirst`, `StirlingSecond`, `Bell`, `Catalan`,
   `EulerianNumber`, `BernoulliNumber`, `EulerNumber`, `NumberOfPartitions`,
   `Partitions`, `RestrictedPartitions`, `ConjugatePartition`, `Dominates`,
   `Subsets`, `Permutations`, `NumberOfDerangements`, `Derangements`,
   `Compositions`). *)
signature MAGMA_ENUM_COMB =
sig
  (* Partition filter options (`Comb.part_opts`). *)
  type part_opts = Comb.part_opts

  (* Unconstrained partition options (`Comb.unconstrainedPart`). *)
  val UnconstrainedPartitions : part_opts

  (* `Factorial n` computes exact `n!`. *)
  val Factorial : int -> IntInf.int

  (* `Binomial (n, k)` computes exact binomial coefficient `C(n, k)`. *)
  val Binomial : IntInf.int * int -> IntInf.int

  (* `BinomialRow n` returns `[C(n, 0), ..., C(n, n)]`. *)
  val BinomialRow : int -> IntInf.int vector

  (* `Multinomial (n, ks)` computes exact `n! / (k_1! * ... * k_m!)`. *)
  val Multinomial : int * int list -> IntInf.int

  (* `Fibonacci n` computes exact `F_n`. *)
  val Fibonacci : int -> IntInf.int

  (* `StirlingFirst (n, k)` computes the signed Stirling number of the first kind `s(n, k)`. *)
  val StirlingFirst : int * int -> IntInf.int

  (* `StirlingFirstUnsigned (n, k)` computes the unsigned Stirling number of the first kind `c(n, k)`. *)
  val StirlingFirstUnsigned : int * int -> IntInf.int

  (* `StirlingSecond (n, k)` computes the Stirling number of the second kind `S(n, k)`. *)
  val StirlingSecond : int * int -> IntInf.int

  (* `Bell n` computes the `n`-th Bell number `B_n`. *)
  val Bell : int -> IntInf.int

  (* `Catalan n` computes the `n`-th Catalan number `C_n`. *)
  val Catalan : int -> IntInf.int

  (* `EulerianNumber (n, k)` computes the first-order Eulerian number `A(n, k)`. *)
  val EulerianNumber : int * int -> IntInf.int

  (* `HarmonicNumber (n, r)` computes the generalized harmonic number `H_n^(r)`. *)
  val HarmonicNumber : int * int -> Rational.t

  (* `BernoulliNumber n` computes the exact `n`-th Bernoulli number `B_n`. *)
  val BernoulliNumber : int -> Rational.t

  (* `BernoulliReal prec n` computes a certified `RealBall.t` enclosure of `B_n`. *)
  val BernoulliReal : int -> int -> RealBall.t

  (* `BernoulliVector n` computes `[B_0, B_2, ..., B_{2n}]`. *)
  val BernoulliVector : int -> Rational.t vector

  (* `EulerNumber n` computes the exact `n`-th Euler number `E_n`. *)
  val EulerNumber : int -> IntInf.int

  (* `EulerReal prec n` computes a certified `RealBall.t` enclosure of `E_n`. *)
  val EulerReal : int -> int -> RealBall.t

  (* `EulerVector n` computes `[E_0, E_2, ..., E_{2n}]`. *)
  val EulerVector : int -> IntInf.int vector

  (* `NumberOfPartitions n` computes the exact unrestricted partition count `p(n)`. *)
  val NumberOfPartitions : int -> IntInf.int

  (* `PartitionCount opts n` counts integer partitions of `n` matching `opts`. *)
  val PartitionCount : part_opts -> int -> IntInf.int

  (* `Partitions opts n` enumerates integer partitions of `n` matching `opts`. *)
  val Partitions : part_opts -> int -> int vector list

  (* `RestrictedPartitions (n, allowed)` enumerates partitions of `n` using only parts in `allowed`. *)
  val RestrictedPartitions : int * int list -> int list list

  (* `ConjugatePartition lambda` returns the conjugate partition `lambda'`. *)
  val ConjugatePartition : int list -> int list

  (* `Dominates (lambda, mu)` tests dominance order `lambda >=_D mu`. *)
  val Dominates : int list * int list -> bool

  (* `Subsets (xs, k)` returns all `k`-element subsets of `xs`. *)
  val Subsets : 'a list * int -> 'a list list

  (* `Permutations xs` returns all permutations of `xs`. *)
  val Permutations : 'a list -> 'a list list

  (* `NumberOfDerangements n` computes the exact subfactorial `!n`. *)
  val NumberOfDerangements : int -> IntInf.int

  (* `Derangements n` enumerates all derangements of `[1, ..., n]`. *)
  val Derangements : int -> int list list

  (* `Compositions (n, kOpt)` enumerates ordered positive compositions of `n`. *)
  val Compositions : int * int option -> int list list
end

(* Magma V2.30 Partitions, Words, and Young Tableaux compatibility facade (`H158`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H158` (`Tableau`, `SkewTableau`,
   `StandardTableaux`, `TableauxOfShape`, `IsStandard`, `IsSemistandard`,
   `IsSkew`, `Shape`, `InnerShape`, `Weight`, `RowWord`, `ColumnWord`,
   `HookLength`, `NumberOfStandardTableaux`, `RowInsert`, `RSKCorrespondence`,
   `InverseRSKCorrespondence`, `JeuDeTaquin`, `Rectify`, `Evacuation`,
   `IsKnuthEquivalent`, `PlacticProduct`). *)
signature MAGMA_TABLEAU =
sig
  (* Straight or skew Young tableau (`Tableau.t`, refined via `where type`). *)
  eqtype tableau

  (* Partition represented as weakly decreasing positive parts (`Tableau.partition`). *)
  type partition = Tableau.partition

  (* Word over positive integer letters (`Tableau.word`). *)
  type word = Tableau.word

  (* Empty straight Young tableau (`Tableau.empty`). *)
  val EmptyTableau : tableau

  (* `Tableau rows` builds a straight Young tableau from row lists `rows`. *)
  val Tableau : int list list -> tableau

  (* `SkewTableau spec` builds a skew Young tableau from `{inner, rows}`. *)
  val SkewTableau : {inner : partition, rows : int list list} -> tableau

  (* `Rows t` returns the rows of `t`. *)
  val Rows : tableau -> int list list

  (* `Shape t` returns the outer partition of `t`. *)
  val Shape : tableau -> partition

  (* `InnerShape t` returns the inner partition of `t`. *)
  val InnerShape : tableau -> partition

  (* `IsSkew t` tests whether `InnerShape t` is non-empty. *)
  val IsSkew : tableau -> bool

  (* `IsStraight t` tests whether `InnerShape t` is empty. *)
  val IsStraight : tableau -> bool

  (* `TableauSize t` returns the number of boxes in `t`. *)
  val TableauSize : tableau -> int

  (* `Entry (t, r, c)` returns `SOME v` at 0-based cell `(r, c)`, or `NONE`. *)
  val Entry : tableau * int * int -> int option

  (* `IsSemistandard t` tests whether `t` is semistandard. *)
  val IsSemistandard : tableau -> bool

  (* `IsStandard t` tests whether `t` is standard. *)
  val IsStandard : tableau -> bool

  (* `Content t` returns the content vector of `t`. *)
  val Content : tableau -> int list

  (* `Weight t` returns the weight (content) vector of `t`. *)
  val Weight : tableau -> int list

  (* `RowWord t` returns the row reading word of `t`. *)
  val RowWord : tableau -> word

  (* `ColumnWord t` returns the column reading word of `t`. *)
  val ColumnWord : tableau -> word

  (* `Conjugate t` returns the transposed tableau of `t`. *)
  val Conjugate : tableau -> tableau

  (* `ToString t` formats `t` as an ASCII diagram. *)
  val ToString : tableau -> string

  (* `HookLength (lambda, r, c)` returns the hook length at 0-based cell `(r, c)`. *)
  val HookLength : partition * int * int -> int

  (* `HookLengths lambda` returns the diagram of hook lengths of `lambda`. *)
  val HookLengths : partition -> int list list

  (* `NumberOfStandardTableaux lambda` computes `f^lambda` via the hook-length formula. *)
  val NumberOfStandardTableaux : partition -> IntInf.int

  (* `NumberOfTableauxOnAlphabet (lambda, k)` computes the SSYT count on alphabet `1..k`. *)
  val NumberOfTableauxOnAlphabet : partition * int -> IntInf.int

  (* `StandardTableaux lambda` enumerates all SYTs of shape `lambda`. *)
  val StandardTableaux : partition -> tableau list

  (* `TableauxOfShape (lambda, k)` enumerates all SSYTs of shape `lambda` on `1..k`. *)
  val TableauxOfShape : partition * int -> tableau list

  (* `RowInsert (t, x)` performs Schensted row insertion of `x` into `t`. *)
  val RowInsert : tableau * int -> tableau * (int * int)

  (* `RowExtract (t, corner)` performs reverse Schensted bumping from outer corner `corner`. *)
  val RowExtract : tableau * (int * int) -> tableau * int

  (* `RSKCorrespondence w` computes the RSK pair `(P, Q)` of word `w`. *)
  val RSKCorrespondence : word -> tableau * tableau

  (* `InverseRSKCorrespondence (p, q)` recovers the unique word whose RSK pair is `(p, q)`. *)
  val InverseRSKCorrespondence : tableau * tableau -> word

  (* `RSKBiword pairs` computes the generalized RSK pair `(P, Q)` for biword `pairs`. *)
  val RSKBiword : (int * int) list -> tableau * tableau

  (* `InverseRSKBiword (p, q)` recovers the sorted biword for generalized RSK pair `(p, q)`. *)
  val InverseRSKBiword : tableau * tableau -> (int * int) list

  (* `JeuDeTaquin (t, corner)` performs one inward Jeu de Taquin slide into inner corner `corner`. *)
  val JeuDeTaquin : tableau * (int * int) -> tableau

  (* `Rectify t` rectifies skew semistandard tableau `t` to its unique straight form. *)
  val Rectify : tableau -> tableau

  (* `Promotion t` applies one Bender-Knuth promotion step to `t`. *)
  val Promotion : tableau -> tableau

  (* `Evacuation t` computes Schutzenberger evacuation of `t`. *)
  val Evacuation : tableau -> tableau

  (* `DualEvacuation t` computes Schutzenberger dual evacuation of `t`. *)
  val DualEvacuation : tableau -> tableau

  (* `IsKnuthEquivalent (u, v)` tests plactic (Knuth) equivalence of words `u` and `v`. *)
  val IsKnuthEquivalent : word * word -> bool

  (* `PlacticProduct (t1, t2)` multiplies straight semistandard tableaux `t1` and `t2` in the plactic monoid. *)
  val PlacticProduct : tableau * tableau -> tableau
end

(* Magma V2.30 Symmetric Functions compatibility facade (`H159`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H159` (`Schur`, `Elementary`, `Homogeneous`,
   `PowerSum`, `Monomial`, `Omega`, `KostkaNumber`, `SymmetricCharacterValue`,
   `LittlewoodRichardsonTensor`, `SkewSchur`, `InnerProduct`, `Plethysm`,
   `FrobeniusImage`, `Polynomial`). *)
signature MAGMA_ALG_SYM =
sig
  (* Symmetric function handle (`'a SymFn.t`, refined via `where type`). *)
  type 'a symfn

  (* Partition index (`SymFn.partition`). *)
  type partition = SymFn.partition

  (* Classical symmetric function basis tag (`SymFn.basis`). *)
  type basis = SymFn.basis

  (* `Zero b` returns the zero symmetric function in basis `b`. *)
  val Zero : basis -> 'a symfn

  (* `One ctx b` returns `1` in basis `b` over commutative ring `ctx`. *)
  val One : 'a RingCtx.ring_ctx -> basis -> 'a symfn

  (* `Const ctx (b, c)` returns constant `c * 1` in basis `b`. *)
  val Const : 'a RingCtx.ring_ctx -> basis * 'a -> 'a symfn

  (* `BasisElement ctx (b, lambda)` returns the basis element indexed by `lambda` in basis `b`. *)
  val BasisElement : 'a RingCtx.ring_ctx -> basis * partition -> 'a symfn

  (* `SchurElement ctx lambda` returns the Schur basis element `s_lambda`. *)
  val SchurElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn

  (* `ElementaryElement ctx lambda` returns the elementary basis element `e_lambda`. *)
  val ElementaryElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn

  (* `HomogeneousElement ctx lambda` returns the complete homogeneous basis element `h_lambda`. *)
  val HomogeneousElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn

  (* `PowerSumElement ctx lambda` returns the power-sum basis element `p_lambda`. *)
  val PowerSumElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn

  (* `MonomialElement ctx lambda` returns the monomial basis element `m_lambda`. *)
  val MonomialElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn

  (* `FromTerms ctx (b, terms)` builds a symmetric function in basis `b` from `(partition, coeff)` pairs. *)
  val FromTerms : 'a RingCtx.ring_ctx -> basis * (partition * 'a) list -> 'a symfn

  (* `ToTerms f` returns canonical `(partition, coeff)` terms of `f`. *)
  val ToTerms : 'a symfn -> (partition * 'a) list

  (* `BasisOf f` returns the active basis of `f`. *)
  val BasisOf : 'a symfn -> basis

  (* `IsZero f` returns `true` iff `f = 0`. *)
  val IsZero : 'a symfn -> bool

  (* `Degree f` returns the maximum degree of nonzero terms in `f` (or `~1` if zero). *)
  val Degree : 'a symfn -> int

  (* `IsHomogeneous f` returns `true` iff `f` is homogeneous. *)
  val IsHomogeneous : 'a symfn -> bool

  (* `Coefficient ctx (f, lambda)` returns the coefficient of `lambda` in `f`. *)
  val Coefficient : 'a RingCtx.ring_ctx -> 'a symfn * partition -> 'a

  (* `Equal ctx (f, g)` tests mathematical equality of symmetric functions `f` and `g`. *)
  val Equal : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> bool

  (* `ToString ctx f` formats `f` in ASCII notation. *)
  val ToString : 'a RingCtx.ring_ctx -> 'a symfn -> string

  (* `Add ctx (f, g)` computes `f + g`. *)
  val Add : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn

  (* `Sub ctx (f, g)` computes `f - g`. *)
  val Sub : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn

  (* `Neg ctx f` computes `-f`. *)
  val Neg : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `Scale ctx (c, f)` computes `c * f`. *)
  val Scale : 'a RingCtx.ring_ctx -> 'a * 'a symfn -> 'a symfn

  (* `Mul ctx (f, g)` computes the symmetric-function product `f * g`. *)
  val Mul : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn

  (* `Pow ctx (f, n)` computes `f^n` (`n >= 0`). *)
  val Pow : 'a RingCtx.ring_ctx -> 'a symfn * int -> 'a symfn

  (* `Omega ctx f` applies the fundamental involution `omega` to `f`. *)
  val Omega : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `ToBasis ctx b f` converts `f` into basis `b`. *)
  val ToBasis : 'a RingCtx.ring_ctx -> basis -> 'a symfn -> 'a symfn

  (* `Schur ctx f` coerces `f` into the Schur basis. *)
  val Schur : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `Elementary ctx f` coerces `f` into the elementary basis. *)
  val Elementary : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `Homogeneous ctx f` coerces `f` into the complete homogeneous basis. *)
  val Homogeneous : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `PowerSum ctx f` coerces `f` into the power-sum basis. *)
  val PowerSum : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `Monomial ctx f` coerces `f` into the monomial basis. *)
  val Monomial : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn

  (* `KostkaNumber (lambda, mu)` computes the Kostka number `K_{lambda, mu}`. *)
  val KostkaNumber : partition * partition -> IntInf.int

  (* `SymmetricCharacterValue (lambda, mu)` computes `chi^lambda(mu)` via Murnaghan-Nakayama. *)
  val SymmetricCharacterValue : partition * partition -> IntInf.int

  (* `CentralizerOrder mu` computes `z_mu` for cycle type `mu`. *)
  val CentralizerOrder : partition -> IntInf.int

  (* `LittlewoodRichardsonTensor (lambda, mu, nu)` computes the LR coefficient `c^lambda_{mu, nu}`. *)
  val LittlewoodRichardsonTensor : partition * partition * partition -> IntInf.int

  (* `SkewSchur ctx (lambda, mu)` computes the skew Schur function `s_{lambda / mu}`. *)
  val SkewSchur : 'a RingCtx.ring_ctx -> partition * partition -> 'a symfn

  (* `InnerProduct ctx (f, g)` computes the Hall inner product `<f, g>`. *)
  val InnerProduct : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a

  (* `Plethysm ctx (f, g)` computes the plethysm `f[g]`. *)
  val Plethysm : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn

  (* `FrobeniusImage ctx (n, classFn)` computes the Frobenius characteristic of `classFn` on `S_n`. *)
  val FrobeniusImage : 'a RingCtx.ring_ctx -> int * (partition -> 'a) -> 'a symfn

  (* `Polynomial ctx (f, spec)` expands `f` into a multivariate polynomial over `spec`. *)
  val Polynomial : 'a RingCtx.ring_ctx -> 'a symfn * MPoly.ring_spec -> 'a MPoly.mpoly
end

(* Magma V2.30 Incidence Structures and Designs compatibility facade (`H160`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H160` (`IncidenceStructure`, `DifferenceSet`,
   `SteinerTripleSystem`, `WittDesign`, `ProjectivePlane`, `AffinePlane`,
   `NumberOfPoints`, `NumberOfBlocks`, `Blocks`, `IncidenceMatrix`, `IsDesign`,
   `IsBalanced`, `IsSymmetric`, `IsSteiner`, `Parameters`, `Dual`, `Complement`,
   `Contraction`, `Residual`, `BlockGraph`, `IncidenceGraph`, `ParallelClasses`,
   `Resolution`, `IsResolvable`, `AutomorphismGroup`, `IsIsomorphic`). *)
signature MAGMA_DESIGN =
sig
  (* Incidence structure / block design handle (`Design.t`, refined via `where type`). *)
  eqtype design

  (* `t-(v, k, lambda)` design parameter record (`Design.design_params`). *)
  type design_params = Design.design_params

  (* Automorphism group summary (`Design.aut_group`). *)
  type aut_group = Design.aut_group

  (* `IncidenceStructure (v, blocks)` builds an incidence structure on points `1..v`. *)
  val IncidenceStructure : int * int list list -> design

  (* `FromIncidenceMatrix m` builds an incidence structure from 0-1 incidence matrix `m`. *)
  val FromIncidenceMatrix : IntMat.t -> design

  (* `DifferenceSet spec` develops cyclic base blocks `{modulus, blocks}`. *)
  val DifferenceSet : {modulus : int, blocks : int list list} -> design

  (* `SteinerTripleSystem v` constructs a Steiner triple system `STS(v)`. *)
  val SteinerTripleSystem : int -> design

  (* `WittDesign n` constructs the classical Witt design on `n` points (`9..12`, `21..24`). *)
  val WittDesign : int -> design

  (* `ProjectivePlane q` constructs `PG(2, q)` as a `2-(q^2+q+1, q+1, 1)` design. *)
  val ProjectivePlane : int -> design

  (* `AffinePlane q` constructs `AG(2, q)` as a `2-(q^2, q, 1)` design. *)
  val AffinePlane : int -> design

  (* `NumberOfPoints d` returns `v`. *)
  val NumberOfPoints : design -> int

  (* `NumberOfBlocks d` returns `b`. *)
  val NumberOfBlocks : design -> int

  (* `Blocks d` returns all blocks of `d`. *)
  val Blocks : design -> int list list

  (* `BlockSizes d` returns block cardinalities of `d`. *)
  val BlockSizes : design -> int list

  (* `PointDegrees d` returns point replication numbers of `d`. *)
  val PointDegrees : design -> int list

  (* `IncidenceMatrix d` returns the `v`-by-`b` 0-1 incidence matrix of `d`. *)
  val IncidenceMatrix : design -> IntMat.t

  (* `IsSimple d` tests whether `d` has no repeated blocks. *)
  val IsSimple : design -> bool

  (* `IsUniform d` returns `SOME k` iff every block has size `k`, else `NONE`. *)
  val IsUniform : design -> int option

  (* `IsDesign (d, t)` checks whether `d` is a `t`-design. *)
  val IsDesign : design * int -> design_params option

  (* `IsBalanced d` checks whether `d` is a BIBD (`2`-design). *)
  val IsBalanced : design -> design_params option

  (* `IsSymmetric d` tests whether `d` is a symmetric `2`-design. *)
  val IsSymmetric : design -> bool

  (* `IsSteiner (d, t)` tests whether `d` is a `t`-Steiner system (`lambda = 1`). *)
  val IsSteiner : design * int -> bool

  (* `Parameters d` returns parameters at the maximum design strength `t`, or `NONE`. *)
  val Parameters : design -> design_params option

  (* `Dual d` returns the dual incidence structure of `d`. *)
  val Dual : design -> design

  (* `Complement d` returns the complementary incidence structure of `d`. *)
  val Complement : design -> design

  (* `Contraction (d, p)` returns the derived design of `d` at point `p`. *)
  val Contraction : design * int -> design

  (* `Residual (d, p)` returns the residual design of `d` at point `p`. *)
  val Residual : design * int -> design

  (* `Restriction (d, pts)` restricts `d` to subset `pts`. *)
  val Restriction : design * int list -> design

  (* `BlockGraph d` returns the block intersection graph of `d`. *)
  val BlockGraph : design -> GraphCsr.t

  (* `IncidenceGraph d` returns the bipartite Levi incidence graph of `d`. *)
  val IncidenceGraph : design -> GraphCsr.t

  (* `PointGraph d` returns the collinearity graph of `d`. *)
  val PointGraph : design -> GraphCsr.t

  (* `ParallelClasses d` enumerates all parallel classes of `d`. *)
  val ParallelClasses : design -> int list list list

  (* `Resolution d` finds one resolution of `d`, or `NONE`. *)
  val Resolution : design -> int list list list option

  (* `IsResolvable d` returns `true` iff `d` is resolvable. *)
  val IsResolvable : design -> bool

  (* `AutomorphismGroup d` computes `Aut(d)` via `GraphIso.canonicalNauty`. *)
  val AutomorphismGroup : design -> aut_group

  (* `IsIsomorphic (d1, d2)` returns `(true, SOME perm)` if `d1` and `d2` are isomorphic, else `(false, NONE)`. *)
  val IsIsomorphic : design * design -> bool * Perm.t option

  (* `CanonicalForm d` returns `(dCanon, perm)` for `d`. *)
  val CanonicalForm : design -> design * Perm.t
end

(* Magma V2.30 Hadamard Matrices compatibility facade (`H161`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H161` (`IsHadamard`, `HadamardMatrix`,
   `HadamardNormalize`, `HadamardInvariant`, `HadamardCanonicalForm`,
   `IsHadamardEquivalent`, `HadamardAutomorphismGroup`, `HadamardRowDesign`). *)
signature MAGMA_HADAMARD =
sig
  (* Validated Hadamard matrix (`Hadamard.t`, refined via `where type`). *)
  eqtype hadamard

  (* Hadamard automorphism group (`Hadamard.aut_group`). *)
  type aut_group = Hadamard.aut_group

  (* 4-profile invariant (`Hadamard.profile4`). *)
  type profile4 = Hadamard.profile4

  (* Signed monomial equivalence witness (`Hadamard.equiv_transform`). *)
  type equiv_transform = Hadamard.equiv_transform

  (* `IsHadamard m` checks whether `m` is a `{-1, +1}` Hadamard matrix. *)
  val IsHadamard : IntMat.t -> bool

  (* `HadamardMatrix m` validates and wraps `IntMat.t` as a Hadamard matrix. *)
  val HadamardMatrix : IntMat.t -> hadamard

  (* `ToIntMatrix h` extracts the underlying `IntMat.t` of `h`. *)
  val ToIntMatrix : hadamard -> IntMat.t

  (* `Order h` returns the dimension `n` of `h`. *)
  val Order : hadamard -> int

  (* `Sylvester k` constructs the `2^k`-by-`2^k` Sylvester Hadamard matrix. *)
  val Sylvester : int -> hadamard

  (* `PaleyI q` constructs the Paley Type I Hadamard matrix for `q == 3 (mod 4)`. *)
  val PaleyI : IntInf.int -> hadamard

  (* `PaleyII q` constructs the Paley Type II Hadamard matrix for `q == 1 (mod 4)`. *)
  val PaleyII : IntInf.int -> hadamard

  (* `Williamson (a, b, c, d)` constructs a `4m`-by-`4m` Williamson Hadamard matrix. *)
  val Williamson : IntMat.t * IntMat.t * IntMat.t * IntMat.t -> hadamard

  (* `KroneckerProduct (h1, h2)` returns `h1 (x) h2`. *)
  val KroneckerProduct : hadamard * hadamard -> hadamard

  (* `Transpose h` returns `h^T`. *)
  val Transpose : hadamard -> hadamard

  (* `HadamardNormalize h` normalizes first row and first column of `h` to `+1`. *)
  val HadamardNormalize : hadamard -> hadamard

  (* `IsNormalized h` tests whether first row and first column of `h` are all `+1`. *)
  val IsNormalized : hadamard -> bool

  (* `HadamardInvariant h` computes the 4-profile invariant of `h`. *)
  val HadamardInvariant : hadamard -> profile4

  (* `HadamardCanonicalForm h` computes the McKay canonical Hadamard representative of `h`. *)
  val HadamardCanonicalForm : hadamard -> hadamard

  (* `IsHadamardEquivalent (h1, h2)` tests Hadamard signed-permutation equivalence. *)
  val IsHadamardEquivalent : hadamard * hadamard -> bool

  (* `EquivalenceTransform (h1, h2)` returns a signed-permutation equivalence witness, or `NONE`. *)
  val EquivalenceTransform : hadamard * hadamard -> equiv_transform option

  (* `HadamardAutomorphismGroup h` computes `Aut(h)` via McKay graph reduction and nauty. *)
  val HadamardAutomorphismGroup : hadamard -> aut_group

  (* `HadamardRowDesign h` extracts the `(n - 1)`-by-`(n - 1)` Hadamard `2`-design incidence matrix. *)
  val HadamardRowDesign : hadamard -> IntMat.t
end

(* Magma V2.30 Graphs compatibility facade (`H162`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H162` (`Graph`, `Digraph`, `AdjacencyMatrix`,
   `CompleteGraph`, `PolygonGraph`, `PathGraph`, `CompleteBipartiteGraph`,
   `CayleyGraph`, `SchreierGraph`, `Order`, `NumberOfVertices`,
   `NumberOfEdges`, `Neighbours`, `Degree`, `IsRegular`, `IsStronglyRegular`,
   `IsDistanceRegular`, `IsBipartite`, `IsConnected`, `Girth`, `Diameter`,
   `CharacteristicPolynomial`, `Complement`, `LineGraph`, `CartesianProduct`,
   `AutomorphismGroup`, `IsIsomorphic`, `CanonicalGraph`, `ChromaticNumber`,
   `ChromaticPolynomial`, `TuttePolynomial`, `CliqueNumber`, `MaximumClique`,
   `IndependenceNumber`). *)
signature MAGMA_GRAPH =
sig
  (* Simple algebraic graph handle (`AlgGraph.t`, refined via `where type`). *)
  type graph

  (* Edge directionality (`AlgGraph.direction`). *)
  type direction = AlgGraph.direction

  (* 1-based vertex identifier (`AlgGraph.vertex`). *)
  type vertex = AlgGraph.vertex

  (* Automorphism group summary (`AlgGraph.aut_group`). *)
  type aut_group = AlgGraph.aut_group

  (* Strongly regular graph parameters (`AlgGraph.srg_params`). *)
  type srg_params = AlgGraph.srg_params

  (* `Graph (n, edges)` constructs a simple undirected graph on `1..n`. *)
  val Graph : int * (vertex * vertex) list -> graph

  (* `Digraph (n, edges)` constructs a simple directed graph on `1..n`. *)
  val Digraph : int * (vertex * vertex) list -> graph

  (* `GraphWithDirection dir (n, edges)` constructs a simple graph with explicit directionality `dir`. *)
  val GraphWithDirection : direction -> int * (vertex * vertex) list -> graph

  (* `FromCsr csr` wraps a `GraphCsr.t` as a 1-based algebraic graph. *)
  val FromCsr : GraphCsr.t -> graph

  (* `ToCsr g` exposes the underlying 0-based `GraphCsr.t` of `g`. *)
  val ToCsr : graph -> GraphCsr.t

  (* `FromAdjacencyMatrix m` builds a graph from 0-1 adjacency matrix `m`. *)
  val FromAdjacencyMatrix : IntMat.t -> graph

  (* `AdjacencyMatrix g` returns the `n`-by-`n` adjacency matrix of `g`. *)
  val AdjacencyMatrix : graph -> IntMat.t

  (* `LaplacianMatrix g` returns the Laplacian `D - A` of undirected `g`. *)
  val LaplacianMatrix : graph -> IntMat.t

  (* `IncidenceMatrix g` returns the vertex-edge incidence matrix of `g`. *)
  val IncidenceMatrix : graph -> IntMat.t

  (* `CompleteGraph n` constructs `K_n`. *)
  val CompleteGraph : int -> graph

  (* `PolygonGraph n` constructs the cycle graph `C_n` (`n >= 3`). *)
  val PolygonGraph : int -> graph

  (* `PathGraph n` constructs the path graph `P_n` (`n >= 1`). *)
  val PathGraph : int -> graph

  (* `CompleteBipartiteGraph (m, n)` constructs `K_{m, n}`. *)
  val CompleteBipartiteGraph : int * int -> graph

  (* `PetersenGraph ()` constructs the 10-vertex Petersen graph. *)
  val PetersenGraph : unit -> graph

  (* `CayleyGraph spec` constructs the Cayley graph of a permutation group. *)
  val CayleyGraph : {generators : Perm.t list, directed : bool} -> graph

  (* `SchreierGraph spec` constructs the Schreier orbital graph on `{1..degree}`. *)
  val SchreierGraph : {degree : int, generators : Perm.t list, directed : bool} -> graph

  (* `Order g` returns the vertex count `n`. *)
  val Order : graph -> int

  (* `NumberOfVertices g` returns the vertex count `n`. *)
  val NumberOfVertices : graph -> int

  (* `NumberOfEdges g` returns the edge count `m`. *)
  val NumberOfEdges : graph -> int

  (* `Direction g` returns the directionality mode of `g`. *)
  val Direction : graph -> direction

  (* `Neighbours (g, u)` returns sorted 1-based neighbors of vertex `u`. *)
  val Neighbours : graph * vertex -> vertex list

  (* `Degree (g, u)` returns the degree of vertex `u`. *)
  val Degree : graph * vertex -> int

  (* `DegreeSequence g` returns the sorted non-increasing degree sequence of `g`. *)
  val DegreeSequence : graph -> int list

  (* `IsRegular g` returns `SOME k` iff `g` is `k`-regular, else `NONE`. *)
  val IsRegular : graph -> int option

  (* `IsStronglyRegular g` returns `SOME params` iff `g` is strongly regular, else `NONE`. *)
  val IsStronglyRegular : graph -> srg_params option

  (* `IsDistanceRegular g` returns `SOME array` iff `g` is distance-regular, else `NONE`. *)
  val IsDistanceRegular : graph -> int list option

  (* `IsBipartite g` returns `SOME (partA, partB)` iff `g` is bipartite, else `NONE`. *)
  val IsBipartite : graph -> (vertex list * vertex list) option

  (* `IsConnected g` returns `true` iff `g` is connected. *)
  val IsConnected : graph -> bool

  (* `Girth g` returns `SOME len` for shortest cycle length, or `NONE` if acyclic. *)
  val Girth : graph -> int option

  (* `Diameter g` returns `SOME d` for connected `g`, or `NONE` if disconnected. *)
  val Diameter : graph -> int option

  (* `CharacteristicPolynomial g` returns `det(x * I - A)` in `Z[x]`. *)
  val CharacteristicPolynomial : graph -> IntPoly.t

  (* `Complement g` returns the complement graph of `g`. *)
  val Complement : graph -> graph

  (* `LineGraph g` returns the line graph `L(g)`. *)
  val LineGraph : graph -> graph

  (* `CartesianProduct (g1, g2)` returns `g1 [] g2`. *)
  val CartesianProduct : graph * graph -> graph

  (* `AutomorphismGroup g` computes `Aut(g)` via `GraphIso.canonicalNauty`. *)
  val AutomorphismGroup : graph -> aut_group

  (* `IsIsomorphic (g1, g2)` returns `(true, SOME perm)` if `g1` and `g2` are isomorphic, else `(false, NONE)`. *)
  val IsIsomorphic : graph * graph -> bool * Perm.t option

  (* `CanonicalGraph g` returns `(gCanon, perm)` via McKay canonical labeling. *)
  val CanonicalGraph : graph -> graph * Perm.t

  (* `ChromaticNumber lim g` computes exact chromatic number `chi(g)`. *)
  val ChromaticNumber : GraphLimits.limits -> graph -> int

  (* `ChromaticPolynomial g` computes exact chromatic polynomial `P(g, x)` in `Z[x]`. *)
  val ChromaticPolynomial : graph -> IntPoly.t

  (* `TuttePolynomial g` computes exact bivariate Tutte polynomial `T(g; x, y)`. *)
  val TuttePolynomial : graph -> IntInf.int MPoly.mpoly

  (* `CliqueNumber lim g` computes exact clique number `omega(g)`. *)
  val CliqueNumber : GraphLimits.limits -> graph -> int

  (* `MaximumClique lim g` returns a maximum clique of 1-based vertices. *)
  val MaximumClique : GraphLimits.limits -> graph -> vertex list

  (* `IndependenceNumber lim g` computes exact independence number `alpha(g)`. *)
  val IndependenceNumber : GraphLimits.limits -> graph -> int
end

(* Magma V2.30 Multigraphs compatibility facade (`H163`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H163` (`MultiGraph`, `MultiDigraph`,
   `NumberOfVertices`, `NumberOfEdges`, `EdgeMultiplicity`, `UnderlyingGraph`,
   `IsPlanar`, `IsTriconnected`). *)
signature MAGMA_MULTI_GRAPH =
sig
  (* Algebraic multigraph handle (`AlgGraph.multi`, refined via `where type`). *)
  type multi

  (* Edge directionality (`AlgGraph.direction`). *)
  type direction = AlgGraph.direction

  (* 1-based vertex identifier (`AlgGraph.vertex`). *)
  type vertex = AlgGraph.vertex

  (* `MultiGraph (n, edges)` constructs an undirected multigraph on `1..n`. *)
  val MultiGraph : int * (vertex * vertex) list -> multi

  (* `MultiDigraph (n, edges)` constructs a directed multidigraph on `1..n`. *)
  val MultiDigraph : int * (vertex * vertex) list -> multi

  (* `FromEdges dir (n, edges)` constructs a multigraph with explicit directionality `dir`. *)
  val FromEdges : direction -> int * (vertex * vertex) list -> multi

  (* `ToGraph mg` exposes the underlying polymorphic `Graph.t`. *)
  val ToGraph : multi -> (int, int) Graph.t

  (* `FromGraph g` wraps any `Graph.t` as an algebraic multigraph. *)
  val FromGraph : ('n, 'e) Graph.t -> multi

  (* `Order mg` returns the vertex count of `mg`. *)
  val Order : multi -> int

  (* `NumberOfVertices mg` returns the vertex count of `mg`. *)
  val NumberOfVertices : multi -> int

  (* `NumberOfEdges mg` returns the total edge count (including parallel edges and loops). *)
  val NumberOfEdges : multi -> int

  (* `EdgeMultiplicity (mg, u, v)` returns the multiplicity of edges between `u` and `v`. *)
  val EdgeMultiplicity : multi * vertex * vertex -> int

  (* `UnderlyingGraph mg` strips parallel edges and self-loops to produce a simple `AlgGraph.t`. *)
  val UnderlyingGraph : multi -> AlgGraph.t

  (* `IsPlanar mg` tests whether `mg` is planar. *)
  val IsPlanar : multi -> bool

  (* `IsTriconnected mg` tests whether the underlying simple graph of `mg` is 3-connected. *)
  val IsTriconnected : multi -> bool
end

(* Magma V2.30 Networks compatibility facade (`H164`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H164` (`Network`, `NumberOfVertices`,
   `NumberOfEdges`, `Capacity`, `MaximumFlow`, `MinimumCut`,
   `EdgeDisjointPaths`, `VertexDisjointPaths`, `EdgeConnectivity`,
   `VertexConnectivity`). *)
signature MAGMA_NETWORK =
sig
  (* Exact integer-capacity directed network (`AlgNetwork.t`, refined via `where type`). *)
  type network

  (* 1-based vertex identifier (`AlgNetwork.vertex`). *)
  type vertex = AlgNetwork.vertex

  (* 0-based arc identifier (`AlgNetwork.edge_id`). *)
  type edge_id = AlgNetwork.edge_id

  (* Directed edge specification with exact `IntInf.int` capacity (`AlgNetwork.edge_spec`). *)
  type edge_spec = AlgNetwork.edge_spec

  (* Exact maximum flow result (`AlgNetwork.flow_result`). *)
  type flow_result = AlgNetwork.flow_result

  (* Exact minimum s-t cut result (`AlgNetwork.cut_result`). *)
  type cut_result = AlgNetwork.cut_result

  (* `Network (n, edges)` constructs a directed exact-capacity network on `1..n`. *)
  val Network : int * edge_spec list -> network

  (* `NumberOfVertices net` returns the vertex count `n`. *)
  val NumberOfVertices : network -> int

  (* `NumberOfEdges net` returns the directed arc count. *)
  val NumberOfEdges : network -> int

  (* `EdgeInfo (net, e)` returns endpoints and capacity of arc `e`. *)
  val EdgeInfo : network * edge_id -> edge_spec

  (* `Capacity (net, e)` returns the exact `IntInf.int` capacity of arc `e`. *)
  val Capacity : network * edge_id -> IntInf.int

  (* `ToCsr net` projects the topology of `net` to an unweighted `GraphCsr.t`. *)
  val ToCsr : network -> GraphCsr.t

  (* `MaximumFlow (net, s, dst)` computes exact integer maximum flow from `s` to `dst`. *)
  val MaximumFlow : network * vertex * vertex -> flow_result

  (* `MinimumCut (net, s, dst)` computes an exact minimum-capacity s-t cut separating `s` and `dst`. *)
  val MinimumCut : network * vertex * vertex -> cut_result

  (* `EdgeDisjointPaths (net, s, dst)` finds a maximum collection of edge-disjoint directed paths. *)
  val EdgeDisjointPaths : network * vertex * vertex -> vertex list list

  (* `VertexDisjointPaths (net, s, dst)` finds a maximum collection of internally vertex-disjoint paths. *)
  val VertexDisjointPaths : network * vertex * vertex -> vertex list list

  (* `EdgeConnectivity net` computes exact global directed edge connectivity of `net`. *)
  val EdgeConnectivity : network -> IntInf.int

  (* `VertexConnectivity net` computes exact vertex connectivity of `net`. *)
  val VertexConnectivity : network -> int

  (* `IsFeasibleFlow (net, s, dst, flows)` checks capacity bounds and flow conservation. *)
  val IsFeasibleFlow : network * vertex * vertex * IntInf.int vector -> bool
end
