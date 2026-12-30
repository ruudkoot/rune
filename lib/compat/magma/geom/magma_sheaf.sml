(* Typed Magma V2.30 coherent sheaf facade (`H123`: `ShfCoh`), dispatching
   directly to `Sheaf`.

   Implements: MAGMA_SHEAF where type 'a sch = 'a Scheme.scheme and type 'a mod_mpol = 'a PModule.pmodule and type 'a shf_coh = 'a Sheaf.sheaf *)
structure MagmaSheaf :>
  MAGMA_SHEAF
    where type 'a sch = 'a Scheme.scheme
    and type 'a mod_mpol = 'a PModule.pmodule
    and type 'a shf_coh = 'a Sheaf.sheaf =
struct
  type budget = SchemeBudget.t
  type 'a sch = 'a Scheme.scheme
  type 'a mod_mpol = 'a PModule.pmodule
  type 'a shf_coh = 'a Sheaf.sheaf
  type coh_table = Sheaf.cohomology_table

  fun Sheaf (m : 'a mod_mpol, x : 'a sch) : 'a shf_coh = Sheaf.create (x, m)
  val StructureSheaf = Sheaf.twistingSheaf
  fun CanonicalSheaf (bdg : budget, x : 'a sch) = Sheaf.canonicalSheaf bdg x
  val Twist = Sheaf.serreTwist
  fun SaturateSheaf (bdg : budget, f : 'a shf_coh) = Sheaf.saturateSheaf bdg f
  fun GlobalSections (bdg : budget, f : 'a shf_coh, n : int) = Sheaf.globalSections bdg (f, n)
  fun CohomologyDimension (bdg : budget, f : 'a shf_coh, i : int, n : int) =
    Sheaf.cohomologyDim bdg (f, i, n)
  fun CohomologyTable (bdg : budget, f : 'a shf_coh, minTwist : int, maxTwist : int) =
    Sheaf.cohomologyTable bdg (f, {minTwist = minTwist, maxTwist = maxTwist})
  fun EulerCharacteristic (bdg : budget, f : 'a shf_coh, n : int) =
    Sheaf.eulerCharacteristic bdg (f, n)
  fun SheafHom (bdg : budget, f : 'a shf_coh, g : 'a shf_coh) = Sheaf.sheafHom bdg (f, g)
  fun DivisorToSheaf (bdg : budget, x : 'a sch, comps : ('a sch * int) list) =
    Sheaf.divisorToSheaf bdg (x, comps)
  fun IsLocallyFree (bdg : budget, f : 'a shf_coh) = Sheaf.isLocallyFree bdg f
  fun IsArithmeticallyCohenMacaulay (bdg : budget, f : 'a shf_coh) =
    Sheaf.isArithmeticallyCohenMacaulay bdg f
end
