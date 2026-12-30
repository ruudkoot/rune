(* Typed Magma V2.30 reflection group compatibility facade (`H109`:
   `MagmaGrpRfl`), dispatching directly to `ReflectionGroup` and `RootSys`.

   Implements: MAGMA_GRP_RFL where type grp = ReflectionGroup.t *)
structure MagmaGrpRfl :>
  MAGMA_GRP_RFL
    where type grp = ReflectionGroup.t =
struct
  type budget = LieBudget.t
  type cyc_val = ReflectionGroup.cyc_val
  type grp = ReflectionGroup.t
  type pseudo_reflection = ReflectionGroup.pseudo_reflection

  val DefaultBudget = LieBudget.default

  val ShephardTodd = ReflectionGroup.shephardToddExceptional

  fun ShephardToddImprimitive (bdg : budget) (m : int, p : int, n : int) : grp =
    ReflectionGroup.shephardToddImprimitive bdg {m = m, p = p, n = n}

  fun ReflectionGroup (bdg : budget) (name : string) : grp =
    ReflectionGroup.fromRootSystem bdg (RootSys.fromName bdg name)

  fun ComplexReflectionGroup (bdg : budget)
        (roots : cyc_val MatCtx.mat, coroots : cyc_val MatCtx.mat, orders : int vector) : grp =
    ReflectionGroup.fromRootCorootMatrices bdg {roots = roots, coroots = coroots, orders = orders}

  val Rank = ReflectionGroup.rank
  val Dimension = ReflectionGroup.dimension
  val Order = ReflectionGroup.order
  val IsRealReflectionGroup = ReflectionGroup.isReal
  val IsCrystallographic = ReflectionGroup.isCrystallographic
  val IsIrreducible = ReflectionGroup.isIrreducible
  val IsWellGenerated = ReflectionGroup.isWellGenerated
  val BasicDegrees = ReflectionGroup.fundamentalDegrees
  val BasicCodegrees = ReflectionGroup.fundamentalCodegrees
  val Roots = ReflectionGroup.roots
  val Coroots = ReflectionGroup.coroots
  val Generators = ReflectionGroup.generators
  val Reflections = ReflectionGroup.pseudoReflections
  val ReflectionSubgroup = ReflectionGroup.reflectionSubgroup
  val SteinbergPoincarePolynomial = ReflectionGroup.steinbergPoincarePoly
end
