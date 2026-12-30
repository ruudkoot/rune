(* Typed Magma V2.30 finitely presented algebra compatibility facade
   (`H91`: `AlgFP`), dispatching directly to `FpAlg`.

   Implements: MAGMA_ALG_FP where type 'k free_alg = 'k FpAlg.free_alg and type 'k nc_poly = 'k FpAlg.nc_poly and type 'k fp_alg = 'k FpAlg.fp_alg and type 'k pbw_alg = 'k FpAlg.pbw_alg and type 'k ext_alg = 'k FpAlg.exterior_alg *)
structure MagmaAlgFP :>
  MAGMA_ALG_FP
    where type 'k free_alg = 'k FpAlg.free_alg
    and type 'k nc_poly = 'k FpAlg.nc_poly
    and type 'k fp_alg = 'k FpAlg.fp_alg
    and type 'k pbw_alg = 'k FpAlg.pbw_alg
    and type 'k ext_alg = 'k FpAlg.exterior_alg =
struct
  type budget = NcalgBudget.t
  type 'k free_alg = 'k FpAlg.free_alg
  type 'k nc_poly = 'k FpAlg.nc_poly
  type 'k fp_alg = 'k FpAlg.fp_alg
  type 'k pbw_alg = 'k FpAlg.pbw_alg
  type 'k ext_alg = 'k FpAlg.exterior_alg
  type 'k gb_partial = 'k FpAlg.gb_partial
  type hilbert_series = FpAlg.hilbert_series

  fun FreeAlgebra (ctx : 'k RingCtx.field_ctx, vars : string vector) : 'k free_alg =
    FpAlg.freeAlgebra (ctx, vars, FpAlg.DegLex)

  val Generator = FpAlg.var

  fun GroebnerBasis (bdg : budget) (fa : 'k free_alg, gens : 'k nc_poly list)
        : ('k nc_poly list, 'k gb_partial) MathError.decision =
    case FpAlg.groebnerBasis bdg (fa, gens) of
      MathError.Decided res => MathError.Decided (#basis res)
    | MathError.Undetermined u => MathError.Undetermined u

  fun GroebnerBasisDegree (bdg : budget) (fa : 'k free_alg, gens : 'k nc_poly list, deg : int)
        : 'k nc_poly list =
    #basis (FpAlg.groebnerBasisToDegree bdg (fa, gens, deg))

  val NormalForm = FpAlg.normalForm
  val QuotientAlgebra = FpAlg.fpAlgebra
  val IsFiniteDimensional = FpAlg.isFiniteDimensional
  val HilbertSeries = FpAlg.hilbertSeries
  val MonomialBasis = FpAlg.monomialBasis

  fun MultiplicationTables (bdg : budget) (a : 'k fp_alg) : 'k MatCtx.mat vector option =
    Option.map #mulTables (FpAlg.toFiniteQuotient bdg a)

  val WeylAlgebra = FpAlg.weylAlgebra
  val PBWNormalForm = FpAlg.pbwNormalize
  val ExteriorAlgebra = FpAlg.exteriorAlgebra
  val ExteriorWedge = FpAlg.exteriorWedge
end
