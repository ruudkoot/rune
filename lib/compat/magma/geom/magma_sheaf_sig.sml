(* Typed Magma V2.30 coherent sheaf facade (`H123`: `ShfCoh`), wrapping
   `SHEAF` saturation, twists, sections, `SheafHom`, and cohomology.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H123 (`ShfCoh`). *)
signature MAGMA_SHEAF =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Algebraic scheme handle (`SCHEME.scheme`, refined via `where type`). *)
  type 'a sch

  (* Graded polynomial module handle (`P_MODULE.pmodule`, refined via `where type`). *)
  type 'a mod_mpol

  (* Coherent sheaf handle (`SHEAF.sheaf`, refined via `where type`). *)
  type 'a shf_coh

  (* Cohomology dimension table matching `SHEAF.cohomology_table`. *)
  type coh_table = {
    minTwist : int,
    maxTwist : int,
    maxDegree : int,
    entries : int vector vector
  }

  (* ---- Construction and operations ---- *)

  (* `Sheaf (m, x)` constructs the coherent sheaf `m~` on projective scheme `x`.

     Equivalents: Magma V2.30 H123 `Sheaf`. *)
  val Sheaf : 'a mod_mpol * 'a sch -> 'a shf_coh

  (* `StructureSheaf (x, n)` constructs the twisted structure sheaf `O_x(n)`.

     Equivalents: Magma V2.30 H123 `StructureSheaf`. *)
  val StructureSheaf : 'a sch * int -> 'a shf_coh

  (* `CanonicalSheaf (bdg, x)` computes the canonical sheaf `omega_x` on `x`.

     Equivalents: Magma V2.30 H123 `CanonicalSheaf`. *)
  val CanonicalSheaf :
      budget * 'a sch -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision

  (* `Twist (f, n)` returns the Serre twist `f(n)`.

     Equivalents: Magma V2.30 H123 `Twist`. *)
  val Twist : 'a shf_coh * int -> 'a shf_coh

  (* `SaturateSheaf (bdg, f)` attaches the maximal defining module `Gamma_*(f)` to `f`.

     Equivalents: Magma V2.30 H123 `SaturateSheaf`. *)
  val SaturateSheaf :
      budget * 'a shf_coh -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision

  (* `GlobalSections (bdg, f, n)` returns a basis of `H^0(X, f(n))`.

     Equivalents: Magma V2.30 H123 `GlobalSectionSubmodule`. *)
  val GlobalSections :
      budget * 'a shf_coh * int
      -> ('a MPoly.mpoly vector list, 'a MPoly.mpoly vector list) MathError.decision

  (* `CohomologyDimension (bdg, f, i, n)` computes `h^i(X, f(n))`.

     Equivalents: Magma V2.30 H123 `CohomologyDimension`. *)
  val CohomologyDimension :
      budget * 'a shf_coh * int * int -> (int, 'a MPoly.mpoly vector list) MathError.decision

  (* `CohomologyTable (bdg, f, minTwist, maxTwist)` computes the table of `h^i(X, f(n))`.

     Equivalents: Magma V2.30 H123 `CohomologyDimension`. *)
  val CohomologyTable :
      budget * 'a shf_coh * int * int -> (coh_table, 'a MPoly.mpoly vector list) MathError.decision

  (* `EulerCharacteristic (bdg, f, n)` computes `chi(X, f(n))`.

     Equivalents: Magma V2.30 H123 `EulerCharacteristic`. *)
  val EulerCharacteristic :
      budget * 'a shf_coh * int -> (int, 'a MPoly.mpoly vector list) MathError.decision

  (* `SheafHom (bdg, f, g)` computes the internal Hom sheaf `Hom_{O_X}(f, g)`.

     Equivalents: Magma V2.30 H123 `SheafHoms`. *)
  val SheafHom :
      budget * 'a shf_coh * 'a shf_coh -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision

  (* `DivisorToSheaf (bdg, x, comps)` builds `O_x(D)` for Weil/Cartier divisor `D = sum m_i D_i`.

     Equivalents: Magma V2.30 H123 `Sheaf(D)`. *)
  val DivisorToSheaf :
      budget * 'a sch * ('a sch * int) list
      -> ('a shf_coh, 'a MPoly.mpoly vector list) MathError.decision

  (* `IsLocallyFree (bdg, f)` tests whether `f` is locally free, returning its rank if so.

     Equivalents: Magma V2.30 H123 `IsLocallyFree`. *)
  val IsLocallyFree :
      budget * 'a shf_coh -> (bool * int option, 'a MPoly.mpoly vector list) MathError.decision

  (* `IsArithmeticallyCohenMacaulay (bdg, f)` tests whether `f` is ACM.

     Equivalents: Magma V2.30 H123 `IsArithmeticallyCohenMacaulay`. *)
  val IsArithmeticallyCohenMacaulay :
      budget * 'a shf_coh -> (bool, 'a MPoly.mpoly vector list) MathError.decision
end
