# signature CHEM_FORCEFIELD

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_FORCEFIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_forcefield\_sig.sml](../../../../lib/chem/chem_forcefield_sig.sml) |

## Synopsis

```sml
signature CHEM_FORCEFIELD
structure ChemForceField :> CHEM_FORCEFIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemForceField`](../str/ChemForceField.md) | Molecular mechanics force fields (UFF Z = 1..103 and MMFF94 99 organic types) with exact analytic gradients, restraints, L-BFGS minimization, and symplectic Velocity-Verlet molecular dynamics. | [lib/chem/chem\_forcefield.sml](../../../../lib/chem/chem_forcefield.sml) |

Molecular mechanics force fields (UFF for Z = 1..103 and MMFF94 for
99 organic atom types) with exact analytic gradients, geometric restraints,
L-BFGS minimization, and Velocity-Verlet molecular dynamics.

## Interface

<pre>
signature CHEM_FORCEFIELD =
sig
  datatype <a href="#type-ff_kind">ff_kind</a> =
      <a href="#con-uff">UFF</a>
    | <a href="#con-mmff94">MMFF94</a>
  datatype <a href="#type-restraint">restraint</a> =
      <a href="#con-distrestraint">DistRestraint</a> of {<a href="#fld-distrestraint.i">i</a> : int, <a href="#fld-distrestraint.j">j</a> : int, <a href="#fld-distrestraint.mindist">minDist</a> : real, <a href="#fld-distrestraint.maxdist">maxDist</a> : real, <a href="#fld-distrestraint.k">k</a> : real}
    | <a href="#con-anglerestraint">AngleRestraint</a> of {<a href="#fld-anglerestraint.i">i</a> : int, <a href="#fld-anglerestraint.j">j</a> : int, <a href="#fld-anglerestraint.kidx">kIdx</a> : int, <a href="#fld-anglerestraint.mindeg">minDeg</a> : real, <a href="#fld-anglerestraint.maxdeg">maxDeg</a> : real, <a href="#fld-anglerestraint.k">k</a> : real}
    | <a href="#con-torsionrestraint">TorsionRestraint</a> of {<a href="#fld-torsionrestraint.i">i</a> : int, <a href="#fld-torsionrestraint.j">j</a> : int, <a href="#fld-torsionrestraint.kidx">kIdx</a> : int, <a href="#fld-torsionrestraint.l">l</a> : int, <a href="#fld-torsionrestraint.mindeg">minDeg</a> : real, <a href="#fld-torsionrestraint.maxdeg">maxDeg</a> : real, <a href="#fld-torsionrestraint.k">k</a> : real}
    | <a href="#con-positionrestraint">PositionRestraint</a> of {<a href="#fld-positionrestraint.i">i</a> : int, <a href="#fld-positionrestraint.target">target</a> : Geom3d.point3, <a href="#fld-positionrestraint.k">k</a> : real}
  val <a href="#val-energyandgrad">energyAndGrad</a> : {
    <a href="#fld-energyandgrad.kind">kind</a> : ff_kind,
    <a href="#fld-energyandgrad.nonbondedcutoff">nonbondedCutoff</a> : real option,
    <a href="#fld-energyandgrad.restraints">restraints</a> : restraint list
  } -&gt; ChemMol.t -&gt; Geom3d.point3 vector -&gt; real * Geom3d.vec3 vector
  val <a href="#val-minimize">minimize</a> : {
    <a href="#fld-minimize.kind">kind</a> : ff_kind,
    <a href="#fld-minimize.maxiter">maxIter</a> : int,
    <a href="#fld-minimize.gradtol">gradTol</a> : real,
    <a href="#fld-minimize.nonbondedcutoff">nonbondedCutoff</a> : real option,
    <a href="#fld-minimize.restraints">restraints</a> : restraint list
  } -&gt; ChemMol.t -&gt; int -&gt; {
    mol : ChemMol.t,
    energy : real,
    converged : bool,
    iterations : int
  }
  val <a href="#val-velocityverlet">velocityVerlet</a> : {
    <a href="#fld-velocityverlet.kind">kind</a> : ff_kind,
    <a href="#fld-velocityverlet.dtfs">dtFs</a> : real,
    <a href="#fld-velocityverlet.steps">steps</a> : int,
    <a href="#fld-velocityverlet.temperaturek">temperatureK</a> : real,
    <a href="#fld-velocityverlet.seed">seed</a> : Word64.word
  } -&gt; ChemMol.t -&gt; int -&gt; ChemMol.t
end
</pre>

### <a name="type-ff_kind"></a>`ff_kind`

```sml
datatype ff_kind =
    UFF
  | MMFF94
```

Force-field parameter set selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uff"></a>`UFF` |  | Universal Force Field (Rappe et al. 1992, Z = 1..103). |
| <a name="con-mmff94"></a>`MMFF94` |  | Merck Molecular Force Field 94 (Halgren 1996, 99 organic types). |

### <a name="type-restraint"></a>`restraint`

```sml
datatype restraint =
    DistRestraint of {i : int, j : int, minDist : real, maxDist : real, k : real}
  | AngleRestraint of {i : int, j : int, kIdx : int, minDeg : real, maxDeg : real, k : real}
  | TorsionRestraint of {i : int, j : int, kIdx : int, l : int, minDeg : real, maxDeg : real, k : real}
  | PositionRestraint of {i : int, target : Geom3d.point3, k : real}
```

Flat-bottom harmonic geometric restraint applied during evaluation, minimization, or dynamics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-distrestraint"></a>`DistRestraint` | `{i : int, j : int, minDist : real, maxDist : real, k : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-distrestraint.i"></a>`i` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-distrestraint.j"></a>`j` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-distrestraint.mindist"></a>`minDist` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-distrestraint.maxdist"></a>`maxDist` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-distrestraint.k"></a>`k` | `real` |  |
| <a name="con-anglerestraint"></a>`AngleRestraint` | `{i : int, j : int, kIdx : int, minDeg : real, maxDeg : real, k : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.i"></a>`i` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.j"></a>`j` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.kidx"></a>`kIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.mindeg"></a>`minDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.maxdeg"></a>`maxDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anglerestraint.k"></a>`k` | `real` |  |
| <a name="con-torsionrestraint"></a>`TorsionRestraint` | `{i : int, j : int, kIdx : int, l : int, minDeg : real, maxDeg : real, k : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.i"></a>`i` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.j"></a>`j` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.kidx"></a>`kIdx` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.l"></a>`l` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.mindeg"></a>`minDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.maxdeg"></a>`maxDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-torsionrestraint.k"></a>`k` | `real` |  |
| <a name="con-positionrestraint"></a>`PositionRestraint` | `{i : int, target : Geom3d.point3, k : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-positionrestraint.i"></a>`i` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-positionrestraint.target"></a>`target` | `Geom3d.point3` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-positionrestraint.k"></a>`k` | `real` |  |

### <a name="val-energyandgrad"></a>`energyAndGrad`

```sml
val energyAndGrad : {
  kind : ff_kind,
  nonbondedCutoff : real option,
  restraints : restraint list
} -> ChemMol.t -> Geom3d.point3 vector -> real * Geom3d.vec3 vector
```

`energyAndGrad cfg mol coords` computes total potential energy (kcal/mol) and exact analytic gradient (kcal/(mol\*A)).

Operates on the explicit atoms present in `mol` ([`ChemMol.addHydrogens`](../sig/CHEM_MOL.md#val-addhydrogens) should be called beforehand for all-atom modeling)
and auto-sanitizes `Unsanitized` molecules. Uses [`Geom3dSpatial.queryPairsWithin`](../../geom3d/sig/GEOM3D_SPATIAL.md#val-querypairswithin) when `nonbondedCutoff = SOME r`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` on coordinate length mismatch, non-finite inputs, or invalid restraint indices.

**Example** `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b) val c = ChemGeom3d.embedConformer {seed = 0w1, enforceChirality = true, useTorsions = true} m val (e, g) = energyAndGrad {kind = UFF, nonbondedCutoff = NONE, restraints = []} m c in Real.isFinite e andalso Vector.length g = ChemMol.atomCount m end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-energyandgrad.kind"></a>`kind` | `ff_kind` |  |
| <a name="fld-energyandgrad.nonbondedcutoff"></a>`nonbondedCutoff` | `real option` |  |
| <a name="fld-energyandgrad.restraints"></a>`restraints` | `restraint list` |  |

### <a name="val-minimize"></a>`minimize`

```sml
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
```

`minimize cfg mol confId` minimizes conformer `confId` of `mol` via [`Optimize.lbfgs`](../../math/float/sig/OPTIMIZE.md#val-lbfgs) with exact analytic gradients.

Updates conformer `confId` in the returned molecule and reports final energy, convergence status, and iteration count.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `confId` is missing or options/restraints are invalid.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val m0 = ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w2, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b)) val res = minimize {kind = MMFF94, maxIter = 200, gradTol = 1.0e~4, nonbondedCutoff = NONE, restraints = []} m0 0 in #converged res end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimize.kind"></a>`kind` | `ff_kind` |  |
| <a name="fld-minimize.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-minimize.gradtol"></a>`gradTol` | `real` |  |
| <a name="fld-minimize.nonbondedcutoff"></a>`nonbondedCutoff` | `real option` |  |
| <a name="fld-minimize.restraints"></a>`restraints` | `restraint list` |  |

### <a name="val-velocityverlet"></a>`velocityVerlet`

```sml
val velocityVerlet : {
  kind : ff_kind,
  dtFs : real,
  steps : int,
  temperatureK : real,
  seed : Word64.word
} -> ChemMol.t -> int -> ChemMol.t
```

`velocityVerlet cfg mol confId` runs `steps` symplectic Velocity-Verlet molecular dynamics steps on conformer `confId`.

Initializes Maxwell-Boltzmann velocities at `temperatureK` via [`Random.gen`](../../random/sig/RANDOM.md#type-gen) when `temperatureK > 0.0` (or zero velocities
for pure NVE relaxation when `temperatureK <= 0.0`), and returns `mol` with updated conformer `confId`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `confId` is missing, `dtFs <= 0.0`, `steps < 0`, or parameters are non-finite.

**Example** `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m0 = ChemGeom3d.embedMultiple {numConfs = 1, seed = 0w3, pruneRmsd = NONE, limits = ChemLimits.defaults} (ChemMol.addHydrogens {explicitOnly = false, addCoords = true} (ChemMol.Builder.freeze b)) val m1 = velocityVerlet {kind = UFF, dtFs = 0.5, steps = 5, temperatureK = 300.0, seed = 0w7} m0 0 in List.length (ChemMol.conformers m1) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-velocityverlet.kind"></a>`kind` | `ff_kind` |  |
| <a name="fld-velocityverlet.dtfs"></a>`dtFs` | `real` |  |
| <a name="fld-velocityverlet.steps"></a>`steps` | `int` |  |
| <a name="fld-velocityverlet.temperaturek"></a>`temperatureK` | `real` |  |
| <a name="fld-velocityverlet.seed"></a>`seed` | `Word64.word` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_GEOM3D`](../sig/CHEM_GEOM3D.md), `Optimize`, `Geom3dSpatial`, `Random`

---

<sub>Generated by runedoc from lib/chem/chem\_forcefield\_sig.sml; do not edit.</sub>
