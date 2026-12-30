(* Ordinary and Brauer character tables of finite groups (`H100`): Dixon-
   Schneider ordinary characters over exact cyclotomic values, character ring
   operations, Brauer character tables, decomposition and Cartan matrices,
   `p`-blocks, Schur indices, and rational character tables.

   Represents character values canonically in cyclotomic fields `Q(zeta_m)`
   with zero `lib/math/nf` dependency and direct conversion into
   `AlgClosure.elt`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H100` (`Characters of Finite Groups`),
   `CharacterTable`, `InnerProduct`, `IsIrreducible`, `Decomposition`,
   `Symmetrization`, `Indicator`, `Induction`, `Restriction`,
   `PermutationCharacter`, `Kernel`, `Centre`, `Determinant`,
   `GaloisConjugate`, `BrauerCharacterTable`, `DecompositionMatrix`,
   `CartanMatrix`, `Blocks`, `SchurIndex`, `RationalCharacterTable`; GAP
   4.12.1 `CharacterTable`, `BrauerTable`. *)
signature CHAR_TABLE =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Exact cyclotomic number in `Q(zeta_conductor)` reduced modulo the `conductor`-th cyclotomic polynomial `Phi_conductor(x)`. *)
  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  (* Conjugacy class metadata carrying power maps for symmetrization and Frobenius-Schur indicators. *)
  type 'g class_info = {
    index : int,
    rep : 'g,
    elemOrder : IntInf.int,
    classSize : IntInf.int,
    centralizerOrder : IntInf.int,
    powerMap : (int * int) list
  }

  (* Complete ordinary character table of a finite group `G`. *)
  type 'g t

  (* Class function (ordinary or virtual character) on `'g t` with exact `cyc_val` class values. *)
  type char_elt

  (* Modular `p`-block partitioning ordinary and Brauer irreducibles. *)
  type p_block = {
    blockId : int,
    defect : int,
    ordinaryIndices : int list,
    brauerIndices : int list
  }

  (* Complete `p`-modular Brauer character table, decomposition matrix, Cartan matrix, and `p`-blocks. *)
  type 'g brauer_table = {
    prime : IntInf.int,
    pRegularClasses : int vector,
    irreducibles : char_elt vector,
    decompositionMatrix : IntMat.t,
    cartanMatrix : IntMat.t,
    blocks : p_block list
  }

  (* Rational Schur index `m_Q(chi)` together with local Hasse indices `m_p(chi)` and real index `m_R(chi)`. *)
  type schur_info = {
    index : int,
    localIndices : (IntInf.int * int) list,
    realIndex : int
  }

  (* Rational character table formed by summing Galois orbits of ordinary irreducibles weighted by Schur indices. *)
  type rational_char_table = {
    irreducibles : IntInf.int vector vector,
    schurIndices : int vector,
    galoisOrbitSizes : int vector
  }

  (* ---- Exact cyclotomic arithmetic ---- *)

  (* `cycZero` is the zero cyclotomic value `0`. *)
  val cycZero : cyc_val

  (* `cycOne` is the unit cyclotomic value `1`. *)
  val cycOne : cyc_val

  (* `cycFromRat r` embeds exact rational `r` into `Q(zeta_1)`. *)
  val cycFromRat : Rational.t -> cyc_val

  (* `cycRootOfUnity (m, k)` constructs the canonical `m`-th root of unity `zeta_m^k` (`m >= 1`).

     Raises: `MathError.Error` with `Domain` if `m < 1`. *)
  val cycRootOfUnity : int * int -> cyc_val

  (* `cycAdd (a, b)` computes `a + b` in a common minimal cyclotomic conductor. *)
  val cycAdd : cyc_val * cyc_val -> cyc_val

  (* `cycSub (a, b)` computes `a - b`. *)
  val cycSub : cyc_val * cyc_val -> cyc_val

  (* `cycNeg a` computes `-a`. *)
  val cycNeg : cyc_val -> cyc_val

  (* `cycMul (a, b)` computes `a * b`. *)
  val cycMul : cyc_val * cyc_val -> cyc_val

  (* `cycScale (r, a)` multiplies `a` by rational scalar `r`. *)
  val cycScale : Rational.t * cyc_val -> cyc_val

  (* `cycConj a` computes complex conjugation `zeta_m |-> zeta_m^-1`. *)
  val cycConj : cyc_val -> cyc_val

  (* `cycGalois (a, k)` applies Galois automorphism `zeta_m |-> zeta_m^k` for `gcd(k, conductor a) = 1`.

     Raises: `MathError.Error` with `Domain` if `gcd(k, conductor a) <> 1`. *)
  val cycGalois : cyc_val * int -> cyc_val

  (* `cycEqual (a, b)` tests exact equality `a = b` across possibly different conductors. *)
  val cycEqual : cyc_val * cyc_val -> bool

  (* `cycToRatOpt a` returns `SOME r` if `a` lies in `Q`, else `NONE`. *)
  val cycToRatOpt : cyc_val -> Rational.t option

  (* `cycToAlgClosure (ac, a)` embeds `a` into rational algebraic closure `ac` over `Q`. *)
  val cycToAlgClosure : Rational.t AlgClosure.closure * cyc_val -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt

  (* `cycToString a` formats `a` in canonical ASCII cyclotomic notation. *)
  val cycToString : cyc_val -> string

  (* ---- Dixon-Schneider ordinary character table construction ---- *)

  (* `dixonSchneider bdg (gCtx, gens)` computes the ordinary character table of finite `<gens>` via Dixon-Schneider.

     Raises: `MathError.Error` with `Budget` if group order exceeds `#maxGroupOrder bdg`.

     Equivalents: Magma V2.30 `CharacterTable`; GAP 4.12.1 `CharacterTable`. *)
  val dixonSchneider : budget -> 'g RingCtx.group_ctx * 'g list -> 'g t

  (* `fromPermGroupGens bdg gens` computes the ordinary character table of finite permutation group `<gens>`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromPermGroupGens : budget -> Perm.t list -> Perm.t t

  (* `fromClasses bdg (gCtx, classes, classMulMats)` runs Dixon-Schneider directly from precomputed classes and structure matrices.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val fromClasses : budget -> 'g RingCtx.group_ctx * 'g class_info vector * IntInf.int MatCtx.mat vector -> 'g t

  (* `groupOrder tbl` returns `|G|`. *)
  val groupOrder : 'g t -> IntInf.int

  (* `exponent tbl` returns the group exponent `exp(G)`. *)
  val exponent : 'g t -> IntInf.int

  (* `numClasses tbl` returns the number of conjugacy classes `k(G)`. *)
  val numClasses : 'g t -> int

  (* `classes tbl` returns the conjugacy class metadata vector of `tbl`. *)
  val classes : 'g t -> 'g class_info vector

  (* `irreducibles tbl` returns all irreducible ordinary characters `chi_0, ..., chi_{r-1}` sorted by degree. *)
  val irreducibles : 'g t -> char_elt vector

  (* `degrees tbl` returns the list of irreducible degrees with multiplicities `(deg, count)`.

     Equivalents: Magma V2.30 `CharacterDegrees`. *)
  val degrees : 'g t -> (int * int) list

  (* `classOf (tbl, g)` returns the 0-based conjugacy class index of group element `g`.

     Raises: `MathError.Error` with `Domain` if `g` does not belong to `tbl`. *)
  val classOf : 'g t * 'g -> int

  (* `verifyOrthogonality tbl` verifies row orthogonality, column orthogonality, and `sum chi_i(1)^2 = |G|`. *)
  val verifyOrthogonality : 'g t -> bool

  (* ---- Character ring operations ---- *)

  (* `trivialChar tbl` returns the principal trivial character `1_G`. *)
  val trivialChar : 'g t -> char_elt

  (* `regularChar tbl` returns the regular character `rho_G` (`|G|` on class `0`, `0` elsewhere). *)
  val regularChar : 'g t -> char_elt

  (* `fromValues (tbl, vals)` constructs a class function from `cyc_val` values aligned with `classes tbl`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length vals <> numClasses tbl`. *)
  val fromValues : 'g t * cyc_val vector -> char_elt

  (* `values chi` returns the `cyc_val` vector of class values of `chi`. *)
  val values : char_elt -> cyc_val vector

  (* `valueAtClass (chi, classIdx)` returns `chi(g_{classIdx})`.

     Raises: `MathError.Error` with `Domain` if `classIdx` is out of range. *)
  val valueAtClass : char_elt * int -> cyc_val

  (* `valueAtElt (tbl, chi, g)` evaluates `chi(g)` in `tbl`. *)
  val valueAtElt : 'g t * char_elt * 'g -> cyc_val

  (* `degree chi` returns the character degree `chi(1)` as a rational (integer for virtual characters). *)
  val degree : char_elt -> Rational.t

  (* `charAdd (a, b)` computes pointwise sum `a + b`. *)
  val charAdd : char_elt * char_elt -> char_elt

  (* `charSub (a, b)` computes pointwise difference `a - b`. *)
  val charSub : char_elt * char_elt -> char_elt

  (* `charNeg a` computes `-a`. *)
  val charNeg : char_elt -> char_elt

  (* `charScale (r, a)` scales `a` by rational scalar `r`. *)
  val charScale : Rational.t * char_elt -> char_elt

  (* `charConj a` returns the complex conjugate character `bar(a)`. *)
  val charConj : char_elt -> char_elt

  (* `charEqual (a, b)` tests exact equality of class functions `a` and `b`. *)
  val charEqual : char_elt * char_elt -> bool

  (* `innerProduct (tbl, a, b)` computes the exact Hermitian inner product `<a, b>_G`.

     Equivalents: Magma V2.30 `InnerProduct`. *)
  val innerProduct : 'g t * char_elt * char_elt -> cyc_val

  (* `norm (tbl, a)` computes `<a, a>_G` as a non-negative rational.

     Equivalents: Magma V2.30 `Norm`. *)
  val norm : 'g t * char_elt -> Rational.t

  (* `isVirtualCharacter (tbl, a)` returns `true` iff every irreducible inner product `<a, chi_i>` is an integer. *)
  val isVirtualCharacter : 'g t * char_elt -> bool

  (* `isCharacter (tbl, a)` returns `true` iff every `<a, chi_i>` is a non-negative integer and `a <> 0`.

     Equivalents: Magma V2.30 `IsCharacter`. *)
  val isCharacter : 'g t * char_elt -> bool

  (* `isIrreducible (tbl, a)` returns `true` iff `isCharacter (tbl, a)` and `norm (tbl, a) = 1`.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducible : 'g t * char_elt -> bool

  (* `isLinear (tbl, a)` returns `true` iff `isIrreducible (tbl, a)` and `degree a = 1`.

     Equivalents: Magma V2.30 `IsLinear`. *)
  val isLinear : 'g t * char_elt -> bool

  (* `decompose (tbl, a)` returns exact `(irredIdx, multiplicity)` pairs for virtual character `a`.

     Raises: `MathError.Error` with `Domain` if `a` is not a virtual character.

     Equivalents: Magma V2.30 `Decomposition`. *)
  val decompose : 'g t * char_elt -> (int * IntInf.int) list

  (* `tensorProduct (a, b)` returns the pointwise product `a * b`. *)
  val tensorProduct : char_elt * char_elt -> char_elt

  (* `symmetrization (tbl, a, partition)` computes the Schur-functor symmetrization of `a` by `partition`.

     Raises: `MathError.Error` with `Domain` if `partition` is not a valid weakly decreasing positive partition.

     Equivalents: Magma V2.30 `Symmetrization`. *)
  val symmetrization : 'g t * char_elt * int list -> char_elt

  (* `symmetricSquare (tbl, a)` returns `Sym^2(a)` (`(a(g)^2 + a(g^2)) / 2`). *)
  val symmetricSquare : 'g t * char_elt -> char_elt

  (* `alternatingSquare (tbl, a)` returns `Lambda^2(a)` (`(a(g)^2 - a(g^2)) / 2`). *)
  val alternatingSquare : 'g t * char_elt -> char_elt

  (* `frobeniusSchurIndicator (tbl, a)` returns `nu_2(a) = (1/|G|) * sum a(g^2)` in `{~1, 0, 1}` for irreducible `a`.

     Equivalents: Magma V2.30 `Indicator`. *)
  val frobeniusSchurIndicator : 'g t * char_elt -> int

  (* `kernel (tbl, a)` returns the sorted class indices where `a(g) = a(1)`.

     Equivalents: Magma V2.30 `Kernel`. *)
  val kernel : 'g t * char_elt -> int list

  (* `center (tbl, a)` returns the sorted class indices where `|a(g)| = a(1)` (scalar action).

     Equivalents: Magma V2.30 `Centre`. *)
  val center : 'g t * char_elt -> int list

  (* `determinant (tbl, a)` returns the linear determinant character `det(a)` of character `a`.

     Equivalents: Magma V2.30 `Determinant`. *)
  val determinant : 'g t * char_elt -> char_elt

  (* `galoisConjugate (tbl, a, k)` applies Galois automorphism `zeta_m |-> zeta_m^k` to all values of `a`.

     Raises: `MathError.Error` with `Domain` if `k` is not coprime to `exponent tbl`.

     Equivalents: Magma V2.30 `GaloisConjugate`. *)
  val galoisConjugate : 'g t * char_elt * int -> char_elt

  (* `galoisConjugates (tbl, a)` returns all distinct Galois conjugates of `a` over `Q`. *)
  val galoisConjugates : 'g t * char_elt -> char_elt list

  (* `permCharacter (tbl, fixedCount)` forms the permutation character `g |-> fixedCount g`.

     Equivalents: Magma V2.30 `PermutationCharacter`. *)
  val permCharacter : 'g t * ('g -> int) -> char_elt

  (* `induction (subTbl, grpTbl, embed, chi)` computes `Ind_H^G(chi)` along subgroup inclusion `embed : H -> G`.

     Equivalents: Magma V2.30 `Induction`. *)
  val induction : 'h t * 'g t * ('h -> 'g) * char_elt -> char_elt

  (* `restriction (grpTbl, subTbl, embed, chi)` computes `Res_H^G(chi)` along subgroup inclusion `embed : H -> G`.

     Equivalents: Magma V2.30 `Restriction`. *)
  val restriction : 'g t * 'h t * ('h -> 'g) * char_elt -> char_elt

  (* `inflation (quotTbl, grpTbl, proj, chi)` pulls back `chi` on `G/N` along quotient homomorphism `proj : G -> G/N`.

     Equivalents: Magma V2.30 `LiftCharacter`. *)
  val inflation : 'q t * 'g t * ('g -> 'q) * char_elt -> char_elt

  (* `tableToString tbl` renders `tbl` as a formatted ASCII table. *)
  val tableToString : 'g t -> string

  (* ---- Brauer characters, decomposition/Cartan matrices, p-blocks, Schur indices, and rational table ---- *)

  (* `brauerCharacterTable bdg (tbl, p, rng)` computes the `p`-modular Brauer table, decomposition matrix, Cartan matrix, and `p`-blocks.

     Uses MeatAxe over `F_{p^e}` on `p`-regular classes and Conway-compatible Brauer eigenvalue lifts.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Budget` if oversized.

     Equivalents: Magma V2.30 `BrauerCharacterTable`, `DecompositionMatrix`, `CartanMatrix`, `Blocks`. *)
  val brauerCharacterTable : budget -> 'g t * IntInf.int * Random.gen -> 'g brauer_table * Random.gen

  (* `schurIndex bdg (tbl, irredIdx)` computes the rational Schur index `m_Q(chi)` and local Hasse indices via Brauer-Witt reduction.

     Raises: `MathError.Error` with `Domain` if `irredIdx` is out of range.

     Equivalents: Magma V2.30 `SchurIndex`, `SchurIndices`. *)
  val schurIndex : budget -> 'g t * int -> schur_info

  (* `rationalCharacterTable bdg tbl` computes the irreducible rational character table of `tbl`.

     Equivalents: Magma V2.30 `RationalCharacterTable`. *)
  val rationalCharacterTable : budget -> 'g t -> rational_char_table
end
