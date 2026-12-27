(* Molecular mechanics force fields (UFF for Z = 1..103 and MMFF94 for
   99 organic atom types) with exact analytic gradients, geometric restraints,
   L-BFGS minimization, and Velocity-Verlet molecular dynamics.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_GEOM3D`, `Optimize`, `Geom3dSpatial`, `Random` *)
signature CHEM_FORCEFIELD =
sig
  (* Force-field parameter set selector. *)
  datatype ff_kind =
      UFF     (* Universal Force Field (Rappe et al. 1992, Z = 1..103). *)
    | MMFF94  (* Merck Molecular Force Field 94 (Halgren 1996, 99 organic types). *)

  (* Flat-bottom harmonic geometric restraint applied during evaluation, minimization, or dynamics. *)
  datatype restraint =
      DistRestraint of {i : int, j : int, minDist : real, maxDist : real, k : real}
    | AngleRestraint of {i : int, j : int, kIdx : int, minDeg : real, maxDeg : real, k : real}
    | TorsionRestraint of {i : int, j : int, kIdx : int, l : int, minDeg : real, maxDeg : real, k : real}
    | PositionRestraint of {i : int, target : Geom3d.point3, k : real}

  (* `energyAndGrad cfg mol coords` computes total potential energy (kcal/mol) and exact analytic gradient (kcal/(mol*A)).

     Operates on the explicit atoms present in `mol` (`ChemMol.addHydrogens` should be called beforehand for all-atom modeling)
     and auto-sanitizes `Unsanitized` molecules. Uses `Geom3dSpatial.queryPairsWithin` when `nonbondedCutoff = SOME r`.

     Raises: `ChemError.Error` with `Format` on coordinate length mismatch, non-finite inputs, or invalid restraint indices.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b) val c = ChemGeom3d.embedConformer {seed = 0w1, enforceChirality = true, useTorsions = true} m val (e, g) = energyAndGrad {kind = UFF, nonbondedCutoff = NONE, restraints = []} m c in Real.isFinite e andalso Vector.length g = ChemMol.atomCount m end` *)
  val energyAndGrad : {
    kind : ff_kind,
    nonbondedCutoff : real option,
    restraints : restraint list
  } -> ChemMol.t -> Geom3d.point3 vector -> real * Geom3d.vec3 vector

  (* `minimize cfg mol confId` minimizes conformer `confId` of `mol` via `Optimize.lbfgs` with exact analytic gradients.

     Updates conformer `confId` in the returned molecule and reports final energy, convergence status, and iteration count.

     Raises: `ChemError.Error` with `Format` if `confId` is missing or options/restraints are invalid.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val m0 = ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w2, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b)) val res = minimize {kind = MMFF94, maxIter = 200, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []} m0 0 in #converged res end` *)
  val minimize : {
    kind : ff_kind,
    maxIter : int,
    gradTol : real,
    nonbondedCutoff : real option,
    restraints : restraint list
  } -> ChemMol.t -> int -> {
    mol : ChemMol.t,
    energy : real,
    converged : bool,
    iterations : int
  }

  (* `velocityVerlet cfg mol confId` runs `steps` symplectic Velocity-Verlet molecular dynamics steps on conformer `confId`.

     Initializes Maxwell-Boltzmann velocities at `temperatureK` via `Random.gen` when `temperatureK > 0.0` (or zero velocities
     for pure NVE relaxation when `temperatureK <= 0.0`), and returns `mol` with updated conformer `confId`.

     Raises: `ChemError.Error` with `Format` if `confId` is missing, `dtFs <= 0.0`, `steps < 0`, or parameters are non-finite.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m0 = ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w3, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b)) val m1 = velocityVerlet {kind = UFF, dtFs = 0.5, steps = 5, temperatureK = 300.0, seed = 0w7} m0 0 in List.length (ChemMol.conformers m1) = 1 end` *)
  val velocityVerlet : {
    kind : ff_kind,
    dtFs : real,
    steps : int,
    temperatureK : real,
    seed : Word64.word
  } -> ChemMol.t -> int -> ChemMol.t
end
