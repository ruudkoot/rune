(* Typed Magma V2.30 mod-`p` Galois representation facade (`H102`),
   dispatching directly to `ModPGalRep`.

   Implements: MAGMA_MODP_GAL_REP where type kisin_ring = ModPGalRep.kisin_ring and type kisin_series = ModPGalRep.kisin_series and type bk_module = ModPGalRep.bk_module and type phi_module = ModPGalRep.phi_module and type wach_module = ModPGalRep.wach_module and type fl_module = ModPGalRep.fl_module and type modp_rep = ModPGalRep.modp_gal_rep *)
structure MagmaModPGalRep :>
  MAGMA_MODP_GAL_REP
    where type kisin_ring = ModPGalRep.kisin_ring
    and type kisin_series = ModPGalRep.kisin_series
    and type bk_module = ModPGalRep.bk_module
    and type phi_module = ModPGalRep.phi_module
    and type wach_module = ModPGalRep.wach_module
    and type fl_module = ModPGalRep.fl_module
    and type modp_rep = ModPGalRep.modp_gal_rep =
struct
  type budget = NcalgBudget.t
  type kisin_ring = ModPGalRep.kisin_ring
  type kisin_series = ModPGalRep.kisin_series
  type bk_module = ModPGalRep.bk_module
  type phi_module = ModPGalRep.phi_module
  type wach_module = ModPGalRep.wach_module
  type fl_module = ModPGalRep.fl_module
  type modp_rep = ModPGalRep.modp_gal_rep
  type crystalline_spec = ModPGalRep.crystalline_spec

  val KisinRing = ModPGalRep.makeKisinRing
  val KisinModule = ModPGalRep.makeBkModule
  val PhiModuleFromKisin = ModPGalRep.bkToEtalePhiModule
  val NewtonSlopes = ModPGalRep.phiNewtonSlopes
  val WachModule = ModPGalRep.makeWachModule
  val FontaineLaffailleModule = ModPGalRep.makeFontaineLaffaille
  val TameInertiaWeights = ModPGalRep.flTameInertiaWeights

  fun ReductionModP (bdg : budget) (spec : crystalline_spec) : modp_rep =
    case #lInvariantOpt spec of
      NONE => ModPGalRep.reduceCrystallineModP bdg spec
    | SOME _ => ModPGalRep.reduceSemistableModP bdg spec

  val IsIrreducible = ModPGalRep.repIsIrreducible
  val RepTameWeights = ModPGalRep.repTameWeights
end
