(* Typed Magma V2.30 root system compatibility facade (`H106`: `MagmaRootSys`),
   dispatching directly to `RootSys`.

   Implements: MAGMA_ROOT_SYS where type root_sys = RootSys.t *)
structure MagmaRootSys :>
  MAGMA_ROOT_SYS
    where type root_sys = RootSys.t =
struct
  type budget = LieBudget.t
  type cyc_val = RootSys.cyc_val
  type root_sys = RootSys.t

  val DefaultBudget = LieBudget.default

  val RootSystem = RootSys.fromName
  val RootSystemFromCartanMatrix = RootSys.fromCartanMatrix

  fun RootSystemFromMatrices (bdg : budget) (simpleRoots : RatMat.t, simpleCoroots : RatMat.t) : root_sys =
    RootSys.fromRootsAndCoroots bdg {simpleRoots = simpleRoots, simpleCoroots = simpleCoroots}

  val Rank = RootSys.rank
  val Dimension = RootSys.dimension
  val NumPosRoots = RootSys.numPosRoots
  val CartanMatrix = RootSys.cartanMatrix
  val CoxeterMatrix = RootSys.coxeterMatrix
  val IsCrystallographic = RootSys.isCrystallographic
  val IsIrreducible = RootSys.isIrreducible
  val SimpleRoots = RootSys.simpleRoots
  val SimpleCoroots = RootSys.simpleCoroots
  val SimpleRootsCyc = RootSys.simpleRootsCyc
  val SimpleCorootsCyc = RootSys.simpleCorootsCyc
  val Roots = RootSys.roots
  val Coroots = RootSys.coroots
  val PositiveRoots = RootSys.positiveRoots
  val NegativeRoots = RootSys.negativeRoots
  val RootPosition = RootSys.rootPosition
  val RootHeight = RootSys.rootHeight

  fun HighestRoot (rs : root_sys) : int =
    case RootSys.highestRootIndex rs of
      SOME idx => idx
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaRootSys.HighestRoot",
          "highest root requires an irreducible crystallographic root system")

  val ExtraspecialPairs = RootSys.extraspecialPairs
  val LieConstant_N = RootSys.lieConstantN
  val CoxeterForm = RootSys.coxeterForm

  fun SimpleReflectionMatrices (rs : root_sys) : RatMat.t vector =
    Vector.tabulate (RootSys.rank rs, fn i => RootSys.simpleReflectionMatrix (rs, i + 1))

  val SimpleReflectionPermutations = RootSys.simpleReflectionPerms

  fun DominantWeight (rs : root_sys, w : Rational.t vector) : Rational.t vector * int vector =
    let
      val {dominant, word} = RootSys.dominantWeight (rs, w)
    in
      (dominant, word)
    end

  val WeightOrbit = RootSys.weylOrbit
  val Dual = RootSys.dual
  val DirectSum = RootSys.directSum
end
