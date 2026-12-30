(* Typed Magma V2.30 Coxeter system compatibility facade (`H105`: `MagmaCartan`),
   wrapping `CARTAN` for Cartan names, matrices, Coxeter graphs, Dynkin diagrams,
   exponents, Coxeter numbers, and highest roots.

   Area: Mathematics

   Equivalents: Magma V2.30 `H105` (`Coxeter Systems`), `CartanName`,
   `CartanMatrix`, `CoxeterMatrix`, `CoxeterGraph`, `DynkinDiagram`,
   `IsCartanMatrix`, `IsCoxeterMatrix`, `IsCrystallographic`, `IsFinite`,
   `IsAffine`, `IsIrreducible`, `IsSimplyLaced`, `CoxeterNumber`,
   `DualCoxeterNumber`, `Exponents`, `FundamentalDegrees`, `HighestRoot`,
   `CoxeterGroupOrder`. *)
signature MAGMA_CARTAN =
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

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Coxeter graph descriptor matching `CARTAN.coxeter_graph`. *)
  type coxeter_graph = {
    rank : int,
    edges : {src : int, dst : int, weight : int} list
  }

  (* Dynkin diagram descriptor matching `CARTAN.dynkin_diagram`. *)
  type dynkin_diagram = {
    rank : int,
    edges : {src : int, dst : int, multiplicity : int} list
  }

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction, matrices, diagrams, and classification ---- *)

  (* `CartanSystem name` parses Cartan name `name` and builds its `CARTAN.t` descriptor.

     Raises: `MathError.Error` with `Domain` if `name` is invalid. *)
  val CartanSystem : string -> cartan

  (* `CartanName c` formats the canonical Cartan name string of `c`.

     Equivalents: Magma V2.30 `CartanName`. *)
  val CartanName : cartan -> string

  (* `ParseCartanName text` parses `text` into a canonical `CARTAN.cartan_name`.

     Raises: `MathError.Error` with `Domain` on malformed names. *)
  val ParseCartanName : string -> cartan_name

  (* `CartanMatrix name` returns the generalized Cartan matrix for Cartan name `name`.

     Raises: `MathError.Error` with `Domain` if `name` is invalid or non-crystallographic.

     Equivalents: Magma V2.30 `CartanMatrix`. *)
  val CartanMatrix : string -> IntMat.t

  (* `CartanMatrixOf c` returns the Cartan matrix of crystallographic `c`.

     Raises: `MathError.Error` with `Domain` if `c` is non-crystallographic. *)
  val CartanMatrixOf : cartan -> IntMat.t

  (* `CoxeterMatrix name` returns the symmetric Coxeter matrix for `name` (`0` encodes infinity).

     Raises: `MathError.Error` with `Domain` if `name` is invalid.

     Equivalents: Magma V2.30 `CoxeterMatrix`. *)
  val CoxeterMatrix : string -> IntMat.t

  (* `CoxeterMatrixOf c` returns the symmetric Coxeter matrix of `c`. *)
  val CoxeterMatrixOf : cartan -> IntMat.t

  (* `CoxeterGraph c` returns the undirected Coxeter graph of `c`.

     Equivalents: Magma V2.30 `CoxeterGraph`. *)
  val CoxeterGraph : cartan -> coxeter_graph

  (* `DynkinDiagram c` returns the directed Dynkin diagram of crystallographic `c`.

     Raises: `MathError.Error` with `Domain` if `c` is non-crystallographic.

     Equivalents: Magma V2.30 `DynkinDiagram`. *)
  val DynkinDiagram : cartan -> dynkin_diagram

  (* `FromCartanMatrix mat` constructs a system from generalized Cartan matrix `mat`.

     Raises: `MathError.Error` with `Domain` if `mat` is not a valid Cartan matrix. *)
  val FromCartanMatrix : IntMat.t -> cartan

  (* `FromCoxeterMatrix mat` constructs a system from Coxeter matrix `mat`.

     Raises: `MathError.Error` with `Domain` if `mat` is not a valid Coxeter matrix. *)
  val FromCoxeterMatrix : IntMat.t -> cartan

  (* `IsCartanMatrix mat` tests whether `mat` is a valid generalized Cartan matrix. *)
  val IsCartanMatrix : IntMat.t -> bool

  (* `IsCoxeterMatrix mat` tests whether `mat` is a valid symmetric Coxeter matrix. *)
  val IsCoxeterMatrix : IntMat.t -> bool

  (* `IsCrystallographic c` tests whether `c` is crystallographic. *)
  val IsCrystallographic : cartan -> bool

  (* `IsFinite c` tests whether `c` is finite. *)
  val IsFinite : cartan -> bool

  (* `IsAffine c` tests whether `c` is affine. *)
  val IsAffine : cartan -> bool

  (* `IsIrreducible c` tests whether `c` is irreducible. *)
  val IsIrreducible : cartan -> bool

  (* `IsSimplyLaced c` tests whether `c` is simply laced. *)
  val IsSimplyLaced : cartan -> bool

  (* `Rank c` returns the rank of `c`. *)
  val Rank : cartan -> int

  (* `CoxeterNumber c` returns the Coxeter number `h` of irreducible finite `c`.

     Raises: `MathError.Error` with `Domain` if `c` is reducible or infinite. *)
  val CoxeterNumber : cartan -> int

  (* `DualCoxeterNumber c` returns the dual Coxeter number `h^v` of irreducible finite crystallographic `c`.

     Raises: `MathError.Error` with `Domain` if undefined. *)
  val DualCoxeterNumber : cartan -> int

  (* `Exponents c` returns the sorted Coxeter exponents of finite `c`.

     Raises: `MathError.Error` with `Domain` if `c` is infinite. *)
  val Exponents : cartan -> int list

  (* `FundamentalDegrees c` returns fundamental invariant degrees `[e_1 + 1, ..., e_r + 1]` of finite `c`.

     Raises: `MathError.Error` with `Domain` if `c` is infinite. *)
  val FundamentalDegrees : cartan -> int list

  (* `HighestRoot c` returns simple-root coordinates of the highest root of irreducible finite crystallographic `c`.

     Raises: `MathError.Error` with `Domain` if undefined. *)
  val HighestRoot : cartan -> IntInf.int vector

  (* `HighestShortRoot c` returns simple-root coordinates of the highest short root of irreducible finite crystallographic `c`.

     Raises: `MathError.Error` with `Domain` if undefined. *)
  val HighestShortRoot : cartan -> IntInf.int vector

  (* `CoxeterGroupOrder c` returns `|W|` for finite `c`.

     Raises: `MathError.Error` with `Domain` if `c` is infinite. *)
  val CoxeterGroupOrder : cartan -> IntInf.int

  (* `DirectSum (c1, c2)` forms the orthogonal direct sum of `c1` and `c2`. *)
  val DirectSum : cartan * cartan -> cartan

  (* `Dual c` returns the dual system of `c`. *)
  val Dual : cartan -> cartan
end
