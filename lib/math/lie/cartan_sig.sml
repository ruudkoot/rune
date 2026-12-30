(* Coxeter systems, Cartan matrices, Coxeter matrices, Coxeter graphs, and
   Dynkin diagrams (`H105`).

   Parses and canonicalizes finite crystallographic (`A_n..G_2`),
   non-crystallographic (`H_3`, `H_4`, `I_2(m)`), affine (`A_n~..G_2~`),
   twisted, non-reduced (`BC_n`), and direct-sum Cartan names, and computes
   fundamental/highest roots, Coxeter numbers, exponents, and diagram
   automorphisms.

   Area: Mathematics

   Equivalents: Magma V2.30 `H105` (`Coxeter Systems`), `CartanName`,
   `CartanMatrix`, `CoxeterMatrix`, `CoxeterGraph`, `DynkinDiagram`,
   `IsCartanMatrix`, `IsCoxeterMatrix`, `IsCrystallographic`, `IsFinite`,
   `IsAffine`, `IsIrreducible`, `IsSimplyLaced`, `CoxeterNumber`,
   `DualCoxeterNumber`, `Exponents`, `FundamentalDegrees`, `HighestRoot`;
   GAP 4.12.1 `CartanMatrix`; SymPy `CartanType`. *)
signature CARTAN =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Irreducible Cartan and Coxeter classification families. *)
  datatype family =
      A   (* Type `A_n` (`n >= 1`). *)
    | B   (* Type `B_n` (`n >= 2`). *)
    | C   (* Type `C_n` (`n >= 2`). *)
    | D   (* Type `D_n` (`n >= 3`). *)
    | E   (* Exceptional types `E_6`, `E_7`, `E_8`. *)
    | F   (* Exceptional type `F_4`. *)
    | G   (* Exceptional type `G_2`. *)
    | H   (* Non-crystallographic types `H_3`, `H_4`. *)
    | I   (* Dihedral Coxeter family `I_2(m)` (`m >= 3`). *)
    | BC  (* Non-reduced root system family `BC_n` (`n >= 1`). *)
    | T   (* Toral/trivial rank-`n` component with empty root set. *)

  (* Finiteness and indefiniteness classification of a Coxeter/Cartan system. *)
  datatype kind =
      Finite      (* Positive-definite finite Coxeter or Cartan type. *)
    | Affine      (* Positive-semidefinite affine Coxeter or Kac-Moody type. *)
    | Indefinite  (* Hyperbolic or general indefinite Coxeter or Kac-Moody type. *)

  (* Single irreducible Cartan/Coxeter component descriptor. *)
  type component = {
    family : family,           (* Classification family (`A..T`). *)
    rank : int,                (* Semisimple rank (excluding the affine node `0` when `isAffine = true`). *)
    twist : int,               (* Diagram-automorphism twist order (`1` for untwisted, `2` or `3` for twisted). *)
    isAffine : bool,           (* `true` for affine types `A_n~..G_2~` and twisted affines. *)
    dihedralOrder : int option (* `SOME m` for dihedral type `I_2(m)`, otherwise `NONE`. *)
  }

  (* Direct-sum Cartan name represented as an ordered list of irreducible components. *)
  type cartan_name = component list

  (* Undirected labelled edge of a Coxeter graph (`1 <= src < dst <= rank`). *)
  type coxeter_edge = {
    src : int,     (* 1-based source vertex index. *)
    dst : int,     (* 1-based target vertex index. *)
    weight : int   (* Coxeter bond label `m_{ij} >= 3`, or `0` denoting infinity. *)
  }

  (* Undirected Coxeter graph on `1..rank`. *)
  type coxeter_graph = {
    rank : int,
    edges : coxeter_edge list
  }

  (* Directed bond edge of a Dynkin diagram (`src -> dst` points toward the shorter root when `multiplicity > 1`). *)
  type dynkin_edge = {
    src : int,          (* 1-based source vertex index (longer root when directed). *)
    dst : int,          (* 1-based target vertex index (shorter root when directed). *)
    multiplicity : int  (* Bond multiplicity (`1`, `2`, `3`, or `4`). *)
  }

  (* Dynkin diagram of a crystallographic Cartan system on `1..rank`. *)
  type dynkin_diagram = {
    rank : int,
    edges : dynkin_edge list
  }

  (* Immutable validated Coxeter/Cartan system descriptor. *)
  type t

  (* ---- Parsing, formatting, and construction ---- *)

  (* `parseName text` parses a Cartan name such as `"A3"`, `"E8"`, `"B2 C3"`, `"A2~"`, `"2A3"`, `"H4"`, `"I2(5)"`, or `"BC2"`.

     Raises: `MathError.Error` with `Domain` if `text` is syntactically invalid or names an impossible rank.

     Equivalents: Magma V2.30 `CartanName`. *)
  val parseName : string -> cartan_name

  (* `formatName name` formats `name` in canonical ASCII Magma Cartan notation. *)
  val formatName : cartan_name -> string

  (* `canonicalizeName name` normalizes low-rank equivalences (`B1 = A1`, `C1 = A1`, `C2 = B2`, `D3 = A3`) and orders components. *)
  val canonicalizeName : cartan_name -> cartan_name

  (* `fromName name` constructs a validated Coxeter/Cartan system from `name`.

     Raises: `MathError.Error` with `Domain` if any component specification is invalid. *)
  val fromName : cartan_name -> t

  (* `fromNameString text` parses `text` and builds the corresponding Coxeter/Cartan system.

     Raises: `MathError.Error` with `Domain` if `text` is not a valid Cartan name. *)
  val fromNameString : string -> t

  (* `fromCartanMatrix mat` validates generalized Cartan matrix `mat` and constructs its system.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `mat` is not a valid Cartan matrix.

     Equivalents: Magma V2.30 `CartanMatrix`. *)
  val fromCartanMatrix : IntMat.t -> t

  (* `fromCoxeterMatrix mat` validates symmetric Coxeter matrix `mat` (`0` encodes infinity) and constructs its system.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `mat` is not a valid Coxeter matrix.

     Equivalents: Magma V2.30 `CoxeterMatrix`. *)
  val fromCoxeterMatrix : IntMat.t -> t

  (* `fromCoxeterGraph g` validates and constructs a Coxeter system from Coxeter graph `g`.

     Raises: `MathError.Error` with `Domain` if vertex indices or edge weights are invalid.

     Equivalents: Magma V2.30 `CoxeterGraph`. *)
  val fromCoxeterGraph : coxeter_graph -> t

  (* `fromDynkinDiagram d` validates and constructs a crystallographic Cartan system from Dynkin diagram `d`.

     Raises: `MathError.Error` with `Domain` if vertex indices or bond multiplicities are invalid.

     Equivalents: Magma V2.30 `DynkinDiagram`. *)
  val fromDynkinDiagram : dynkin_diagram -> t

  (* `directSum (c1, c2)` forms the orthogonal direct sum of systems `c1` and `c2`. *)
  val directSum : t * t -> t

  (* `irreducibleComponents c` splits `c` into its connected irreducible summands. *)
  val irreducibleComponents : t -> t list

  (* `dual c` returns the dual system obtained by transposing the Cartan matrix (swapping `B_n` and `C_n`). *)
  val dual : t -> t

  (* ---- Matrices, diagrams, and structural validation ---- *)

  (* `rank c` returns the number of simple generators/nodes of `c`. *)
  val rank : t -> int

  (* `name c` returns the canonical `cartan_name` of `c` (empty list for unclassified indefinite matrices). *)
  val name : t -> cartan_name

  (* `cartanMatrixOpt c` returns `SOME C` if `c` is crystallographic, or `NONE` for non-crystallographic types. *)
  val cartanMatrixOpt : t -> IntMat.t option

  (* `cartanMatrix c` returns the generalized Cartan matrix `C` with `C_{ij} = <alpha_i, alpha_j^v>`.

     Raises: `MathError.Error` with `Domain` if `c` is non-crystallographic.

     Equivalents: Magma V2.30 `CartanMatrix`. *)
  val cartanMatrix : t -> IntMat.t

  (* `symmetrizerOpt c` returns positive integer diagonal entries `D` such that `D * C` is symmetric, if symmetrizable. *)
  val symmetrizerOpt : t -> IntInf.int vector option

  (* `coxeterMatrix c` returns the symmetric Coxeter matrix `M` (`M_{ii} = 1`, `M_{ij} = 0` for infinity).

     Equivalents: Magma V2.30 `CoxeterMatrix`. *)
  val coxeterMatrix : t -> IntMat.t

  (* `coxeterGraph c` extracts the Coxeter graph of `c`.

     Equivalents: Magma V2.30 `CoxeterGraph`. *)
  val coxeterGraph : t -> coxeter_graph

  (* `dynkinDiagramOpt c` returns `SOME d` for crystallographic `c`, or `NONE` if non-crystallographic.

     Equivalents: Magma V2.30 `DynkinDiagram`. *)
  val dynkinDiagramOpt : t -> dynkin_diagram option

  (* `cartanToCoxeterMatrix mat` converts generalized Cartan matrix `mat` to its Coxeter matrix.

     Raises: `MathError.Error` with `Domain` if `mat` is not a valid Cartan matrix. *)
  val cartanToCoxeterMatrix : IntMat.t -> IntMat.t

  (* `isCartanMatrix mat` returns `true` iff `mat` is a square generalized Cartan matrix.

     Equivalents: Magma V2.30 `IsCartanMatrix`. *)
  val isCartanMatrix : IntMat.t -> bool

  (* `isCoxeterMatrix mat` returns `true` iff `mat` is a valid symmetric Coxeter matrix (`0` denotes infinity).

     Equivalents: Magma V2.30 `IsCoxeterMatrix`. *)
  val isCoxeterMatrix : IntMat.t -> bool

  (* ---- Classification predicates and invariants ---- *)

  (* `kindOf c` classifies `c` as `Finite`, `Affine`, or `Indefinite`. *)
  val kindOf : t -> kind

  (* `isFinite c` returns `true` iff every irreducible component of `c` is finite.

     Equivalents: Magma V2.30 `IsFinite`. *)
  val isFinite : t -> bool

  (* `isAffine c` returns `true` iff `c` is non-empty and every component is affine.

     Equivalents: Magma V2.30 `IsAffine`. *)
  val isAffine : t -> bool

  (* `isCrystallographic c` returns `true` iff every off-diagonal Coxeter entry lies in `{2, 3, 4, 6, 0}`.

     Equivalents: Magma V2.30 `IsCrystallographic`. *)
  val isCrystallographic : t -> bool

  (* `isSimplyLaced c` returns `true` iff all off-diagonal Coxeter entries lie in `{2, 3}`.

     Equivalents: Magma V2.30 `IsSimplyLaced`. *)
  val isSimplyLaced : t -> bool

  (* `isIrreducible c` returns `true` iff the Coxeter graph of `c` is connected and non-empty.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducible : t -> bool

  (* `isReduced c` returns `true` iff `c` contains no non-reduced `BC_n` component. *)
  val isReduced : t -> bool

  (* `coxeterNumberOpt c` returns `SOME h` for irreducible finite `c`, or `NONE` otherwise.

     Equivalents: Magma V2.30 `CoxeterNumber`. *)
  val coxeterNumberOpt : t -> int option

  (* `dualCoxeterNumberOpt c` returns `SOME h^v` for irreducible finite crystallographic `c`, else `NONE`.

     Equivalents: Magma V2.30 `DualCoxeterNumber`. *)
  val dualCoxeterNumberOpt : t -> int option

  (* `exponentsOpt c` returns sorted Coxeter exponents `[e_1, ..., e_r]` for finite `c`, else `NONE`.

     Equivalents: Magma V2.30 `Exponents`. *)
  val exponentsOpt : t -> int list option

  (* `fundamentalDegrees c` returns fundamental invariant degrees `[e_1 + 1, ..., e_r + 1]` for finite `c`.

     Raises: `MathError.Error` with `Domain` if `c` is not finite.

     Equivalents: Magma V2.30 `FundamentalDegrees`. *)
  val fundamentalDegrees : t -> int list

  (* `fundamentalRoots c` returns the simple root coordinate basis vectors `[e_1, ..., e_r]` in `Z^r`. *)
  val fundamentalRoots : t -> IntInf.int vector vector

  (* `highestRootOpt c` returns simple-root coordinates of the highest root `theta` for irreducible finite crystallographic `c`.

     Equivalents: Magma V2.30 `HighestRoot`. *)
  val highestRootOpt : t -> IntInf.int vector option

  (* `highestShortRootOpt c` returns simple-root coordinates of the highest short root for irreducible finite crystallographic `c`.

     Equivalents: Magma V2.30 `HighestShortRoot`. *)
  val highestShortRootOpt : t -> IntInf.int vector option

  (* `weylOrderOpt c` returns the exact finite Coxeter group order `prod (e_i + 1)` when finite, else `NONE`. *)
  val weylOrderOpt : t -> IntInf.int option

  (* `numPositiveRootsOpt c` returns the number of positive roots `sum e_i` when finite, else `NONE`. *)
  val numPositiveRootsOpt : t -> int option

  (* `diagramAutomorphisms c` returns all permutations of `{1, ..., rank c}` preserving the Cartan/Coxeter structure. *)
  val diagramAutomorphisms : t -> Perm.t list
end
