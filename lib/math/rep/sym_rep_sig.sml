(* Representations of symmetric and alternating groups (`H101`): partitions,
   standard Young tableaux, Young's natural, seminormal, and orthogonal forms
   for Specht modules `S^lambda`, Murnaghan-Nakayama characters, branching,
   and splitting of self-conjugate partitions to `A_n`.

   Follows Rune's right-action permutation convention (`i^(p * q) = (i^p)^q`)
   so adjacent transpositions `s_i = (i, i+1)` satisfy `eval(p * q) = eval(p) * eval(q)`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H101` (`Representations of Symmetric Groups`),
   `SymmetricCharacter`, `SymmetricRepresentation`, `AlternatingCharacter`,
   `AlternatingRepresentation`, `HookLength`, `StandardTableaux`,
   `YoungSubgroup`; GAP 4.12.1 `CharTableSymmetric`; SymPy `SymmetricGroup`. *)
signature SYM_REP =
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

  (* Integer partition `lambda = [lambda_1, ..., lambda_k]` with `lambda_1 >= ... >= lambda_k > 0`. *)
  type partition = int list

  (* Standard Young tableau of shape `lambda` filled with `1..n` strictly increasing across rows and down columns. *)
  type tableau = int list list

  (* Basis realization of a Specht module `S^lambda`. *)
  datatype young_form =
      NaturalForm      (* Young's integral natural form over `Z` (reducible to arbitrary characteristic). *)
    | SeminormalForm   (* Young's rational seminormal form over `Q` with sparse 1x1 and 2x2 blocks. *)
    | OrthogonalForm   (* Young's orthogonal form over `AlgClosure` with symmetric orthogonal generators. *)

  (* Realization of Specht module `S^lambda` of `S_n` over scalar type `'k`. *)
  type 'k specht_rep = {
    n : int,
    partition : partition,
    form : young_form,
    dim : int,
    tableaux : tableau vector,
    adjacentTranspositions : 'k MatCtx.mat vector,
    evalPerm : Perm.t -> 'k MatCtx.mat
  }

  (* Exact value `ratPart + sqrtPart * sqrt(radicand)` for split alternating-group characters. *)
  type quad_val = {
    radicand : IntInf.int,
    ratPart : Rational.t,
    sqrtPart : Rational.t
  }

  (* Restriction of `S^lambda` to `A_n`, splitting into two non-isomorphic reps when `lambda = lambda'`. *)
  type alt_rep_result = {
    n : int,
    partition : partition,
    isSplit : bool,
    closure : Rational.t AlgClosure.closure,
    reps : {dim : int, evalPerm : Perm.t -> Rational.t AlgClosure.elt MatCtx.mat} list
  }

  (* ---- Partitions and standard Young tableaux ---- *)

  (* `isPartition lambda` returns `true` iff `lambda` is weakly decreasing with strictly positive parts. *)
  val isPartition : partition -> bool

  (* `partitionWeight lambda` returns `n = sum lambda`. *)
  val partitionWeight : partition -> int

  (* `conjugatePartition lambda` returns the transpose partition `lambda'`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not a valid partition. *)
  val conjugatePartition : partition -> partition

  (* `isSelfConjugate lambda` returns `true` iff `lambda = conjugatePartition lambda`. *)
  val isSelfConjugate : partition -> bool

  (* `partitions n` enumerates all partitions of `n >= 0` in reverse lexicographic order.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val partitions : int -> partition list

  (* `hookLengths lambda` returns the hook-length diagram `h(i, j)` of shape `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid. *)
  val hookLengths : partition -> int list list

  (* `hookLengthDimension lambda` computes the exact Specht dimension `f^lambda = n! / prod h(i, j)`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid.

     Equivalents: Magma V2.30 `SymmetricCharacterDegree`. *)
  val hookLengthDimension : partition -> IntInf.int

  (* `standardTableaux bdg lambda` enumerates all standard Young tableaux of shape `lambda` in last-letter order.

     Raises: `MathError.Error` with `Domain` or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

     Equivalents: Magma V2.30 `StandardTableaux`. *)
  val standardTableaux : budget -> partition -> tableau vector

  (* `axialDistance (tab, a, b)` returns content difference `c(b) - c(a)` in standard tableau `tab`.

     Raises: `MathError.Error` with `Domain` if `a` or `b` is missing from `tab`. *)
  val axialDistance : tableau * int * int -> int

  (* ---- Murnaghan-Nakayama characters, branching, Littlewood-Richardson, and Kronecker ---- *)

  (* `murnaghanNakayama (lambda, mu)` evaluates irreducible character `chi^lambda(mu)` via Murnaghan-Nakayama recursion.

     Raises: `MathError.Error` with `Domain` if `lambda` or `mu` is invalid or their weights differ.

     Equivalents: Magma V2.30 `SymmetricCharacter`. *)
  val murnaghanNakayama : partition * partition -> IntInf.int

  (* `characterOfPerm (lambda, p)` evaluates `chi^lambda(p)` on permutation `p in S_n`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `Perm.degree p <> partitionWeight lambda`. *)
  val characterOfPerm : partition * Perm.t -> IntInf.int

  (* `symmetricCharacterTable bdg n` builds the complete integer character table of `S_n`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `n < 0` or partition count exceeds budget. *)
  val symmetricCharacterTable : budget -> int -> {partitions : partition vector, table : IntMat.t}

  (* `branchingDown lambda` returns all partitions of `n - 1` appearing in `Res^{S_n}_{S_{n-1}} S^lambda`. *)
  val branchingDown : partition -> partition list

  (* `branchingUp lambda` returns all partitions of `n + 1` appearing in `Ind^{S_n}_{S_{n+1}} S^lambda`. *)
  val branchingUp : partition -> partition list

  (* `littlewoodRichardson bdg (lambda, mu, nu)` computes the exact Littlewood-Richardson coefficient `c^nu_{lambda, mu}`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val littlewoodRichardson : budget -> partition * partition * partition -> IntInf.int

  (* `kroneckerCoeff bdg (lambda, mu, nu)` computes the exact Kronecker tensor multiplicity `<chi^lambda * chi^mu, chi^nu>`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val kroneckerCoeff : budget -> partition * partition * partition -> IntInf.int

  (* ---- Young's natural, seminormal, and orthogonal forms for Specht modules ---- *)

  (* `youngNatural bdg lambda` constructs Young's integral natural representation of `S^lambda` over `Z`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

     Equivalents: Magma V2.30 `SymmetricRepresentation` (natural form). *)
  val youngNatural : budget -> partition -> IntInf.int specht_rep

  (* `youngSeminormal bdg lambda` constructs Young's rational seminormal representation of `S^lambda` over `Q`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `lambda` is invalid or `f^lambda > #maxAlgDim bdg`.

     Equivalents: Magma V2.30 `SymmetricRepresentation` (seminormal form). *)
  val youngSeminormal : budget -> partition -> Rational.t specht_rep

  (* `youngOrthogonal bdg (ac, lambda)` constructs Young's orthogonal representation of `S^lambda` over `AlgClosure`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `SymmetricRepresentation` (orthogonal form). *)
  val youngOrthogonal :
      budget -> Rational.t AlgClosure.closure * partition
      -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep

  (* `spechtOverField bdg (ctx, lambda)` reduces Young's integral natural form over arbitrary field `ctx` (including char `p`).

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val spechtOverField : budget -> 'k RingCtx.field_ctx * partition -> 'k specht_rep

  (* `verifySymmetricRelations rCtx rep` checks Coxeter relations `s_i^2 = 1`, `(s_i * s_{i+1})^3 = 1`, `[s_i, s_j] = 1`. *)
  val verifySymmetricRelations : 'k RingCtx.ring_ctx -> 'k specht_rep -> bool

  (* ---- Alternating group splitting ---- *)

  (* `altCharacterSplit (lambda, p)` evaluates the restriction of `chi^lambda` to even permutation `p in A_n`.

     Splits into distinct `plusVal` and `minusVal` in `Q(sqrt(radicand))` when `lambda` is self-conjugate and `p` lies in a split class.

     Raises: `MathError.Error` with `Domain` if `p` is odd or degrees mismatch.

     Equivalents: Magma V2.30 `AlternatingCharacter`. *)
  val altCharacterSplit : partition * Perm.t -> {isSplit : bool, plusVal : quad_val, minusVal : quad_val}

  (* `altRepresentation bdg (ac, lambda)` restricts `S^lambda` to `A_n`, splitting self-conjugate partitions into two irreducibles over `AlgClosure`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `AlternatingRepresentation`. *)
  val altRepresentation : budget -> Rational.t AlgClosure.closure * partition -> alt_rep_result
end
