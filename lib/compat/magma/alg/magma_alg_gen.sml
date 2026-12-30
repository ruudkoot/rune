(* Typed Magma V2.30 general algebra compatibility facade (`H88`: `AlgGen`),
   dispatching directly to `GenAlg` and `NcalgBudget`.

   Implements: MAGMA_ALG_GEN where type 'k alg = 'k GenAlg.t and type 'k ideal = 'k GenAlg.ideal *)
structure MagmaAlgGen :>
  MAGMA_ALG_GEN
    where type 'k alg = 'k GenAlg.t
    and type 'k ideal = 'k GenAlg.ideal =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k GenAlg.t
  type 'k ideal = 'k GenAlg.ideal

  val DefaultBudget : budget = NcalgBudget.default

  val Algebra = GenAlg.fromBasisProducts
  val Dimension = GenAlg.dim
  val Basis = GenAlg.basis
  val IsAssociative = GenAlg.isAssociative
  val IsCommutative = GenAlg.isCommutative

  fun IsUnitary (a : 'k alg) : bool * 'k vector option =
    case GenAlg.oneOpt a of
      SOME u => (true, SOME u)
    | NONE => (false, NONE)

  val IsLie = GenAlg.isLie
  val IsJordan = GenAlg.isJordan

  fun RepresentationMatrix (a : 'k alg, x : 'k vector, side : string) : 'k MatCtx.mat =
    if side = "Left" then GenAlg.leftMulMatrix (a, x)
    else if side = "Right" then GenAlg.rightMulMatrix (a, x)
    else
      MathError.raiseError
        (MathError.Domain, "MagmaAlgGen.RepresentationMatrix",
         "side must be \"Left\" or \"Right\", got \"" ^ side ^ "\"")

  fun Subalgebra (bdg : budget) (a : 'k alg, gens : 'k vector list)
        : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {subalg, inclusion, ...} = GenAlg.subalgebra bdg (a, gens)
    in
      (subalg, inclusion)
    end

  fun Ideal (bdg : budget) (a : 'k alg, gens : 'k vector list) : 'k ideal =
    GenAlg.ideal bdg (a, GenAlg.TwoSidedIdeal, gens)

  fun LeftIdeal (bdg : budget) (a : 'k alg, gens : 'k vector list) : 'k ideal =
    GenAlg.ideal bdg (a, GenAlg.LeftIdeal, gens)

  fun RightIdeal (bdg : budget) (a : 'k alg, gens : 'k vector list) : 'k ideal =
    GenAlg.ideal bdg (a, GenAlg.RightIdeal, gens)

  fun Quotient (a : 'k alg, id : 'k ideal)
        : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {quot, projection, ...} = GenAlg.quotient (a, id)
    in
      (quot, projection)
    end

  fun Centre (a : 'k alg) : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {subalg, inclusion, ...} = GenAlg.center a
    in
      (subalg, inclusion)
    end

  val Centroid = GenAlg.centroid
  val DerivationAlgebra = GenAlg.derivations
  val LeftNucleus = GenAlg.leftNucleus
  val MidNucleus = GenAlg.midNucleus
  val RightNucleus = GenAlg.rightNucleus
  val Annihilator = GenAlg.annihilator
  val DirectSum = GenAlg.directSum
  val TensorProduct = GenAlg.tensorProduct
end
