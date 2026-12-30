(* Typed Magma V2.30 Coxeter system compatibility facade (`H105`: `MagmaCartan`),
   dispatching directly to `Cartan`.

   Implements: MAGMA_CARTAN where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name *)
structure MagmaCartan :>
  MAGMA_CARTAN
    where type cartan = Cartan.t
    and type cartan_name = Cartan.cartan_name =
struct
  type budget = LieBudget.t
  type cartan = Cartan.t
  type cartan_name = Cartan.cartan_name
  type coxeter_graph = Cartan.coxeter_graph
  type dynkin_diagram = Cartan.dynkin_diagram

  val DefaultBudget = LieBudget.default

  val CartanSystem = Cartan.fromNameString

  fun CartanName (c : cartan) : string =
    Cartan.formatName (Cartan.name c)

  val ParseCartanName = Cartan.parseName

  fun CartanMatrix (name : string) : IntMat.t =
    Cartan.cartanMatrix (Cartan.fromNameString name)

  val CartanMatrixOf = Cartan.cartanMatrix

  fun CoxeterMatrix (name : string) : IntMat.t =
    Cartan.coxeterMatrix (Cartan.fromNameString name)

  val CoxeterMatrixOf = Cartan.coxeterMatrix
  val CoxeterGraph = Cartan.coxeterGraph

  fun DynkinDiagram (c : cartan) : dynkin_diagram =
    case Cartan.dynkinDiagramOpt c of
      SOME d => d
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.DynkinDiagram",
          "non-crystallographic system has no Dynkin diagram")

  val FromCartanMatrix = Cartan.fromCartanMatrix
  val FromCoxeterMatrix = Cartan.fromCoxeterMatrix
  val IsCartanMatrix = Cartan.isCartanMatrix
  val IsCoxeterMatrix = Cartan.isCoxeterMatrix
  val IsCrystallographic = Cartan.isCrystallographic
  val IsFinite = Cartan.isFinite
  val IsAffine = Cartan.isAffine
  val IsIrreducible = Cartan.isIrreducible
  val IsSimplyLaced = Cartan.isSimplyLaced
  val Rank = Cartan.rank

  fun CoxeterNumber (c : cartan) : int =
    case Cartan.coxeterNumberOpt c of
      SOME h => h
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.CoxeterNumber",
          "Coxeter number requires an irreducible finite system")

  fun DualCoxeterNumber (c : cartan) : int =
    case Cartan.dualCoxeterNumberOpt c of
      SOME h => h
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.DualCoxeterNumber",
          "dual Coxeter number requires an irreducible finite crystallographic system")

  fun Exponents (c : cartan) : int list =
    case Cartan.exponentsOpt c of
      SOME es => es
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.Exponents",
          "exponents require a finite system")

  val FundamentalDegrees = Cartan.fundamentalDegrees

  fun HighestRoot (c : cartan) : IntInf.int vector =
    case Cartan.highestRootOpt c of
      SOME r => r
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.HighestRoot",
          "highest root requires an irreducible finite crystallographic system")

  fun HighestShortRoot (c : cartan) : IntInf.int vector =
    case Cartan.highestShortRootOpt c of
      SOME r => r
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.HighestShortRoot",
          "highest short root requires an irreducible finite crystallographic system")

  fun CoxeterGroupOrder (c : cartan) : IntInf.int =
    case Cartan.weylOrderOpt c of
      SOME n => n
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaCartan.CoxeterGroupOrder",
          "Coxeter group order requires a finite system")

  val DirectSum = Cartan.directSum
  val Dual = Cartan.dual
end
