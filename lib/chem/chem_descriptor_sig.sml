(* Molecular physicochemical, drug-likeness, structural-alert, topological,
   electronic, and 3D shape/surface descriptors: molecular formula, exact/average
   mass, Wildman-Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk
   alerts, Wiener/Balaban/BertzCT/Zagreb/Kappa/Chi indices, Gasteiger-Marsili PEOE
   charges, principal moments of inertia (PMI/NPR), and Shrake-Rupley SASA.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_ELEMENT`, `CHEM_PERCEIVE`, `CHEM_SMARTS`, `Geom3d`, `Geom3dSpatial` *)
signature CHEM_DESCRIPTOR =
sig
  (* ---- Formula, mass, and composition ---- *)

  (* `molecularFormula mol` returns the canonical Hill system molecular formula including implicit and explicit hydrogens.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in molecularFormula (ChemMol.Builder.freeze b) = "H2O" end` *)
  val molecularFormula : ChemMol.t -> string

  (* `exactMass mol` returns the monoisotopic neutral exact molecular mass (Da) including isotopes and hydrogens.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in Real.abs (exactMass (ChemMol.Builder.freeze b) - 18.010564684) < 1.0e~4 end` *)
  val exactMass : ChemMol.t -> real

  (* `molWt mol` returns the standard IUPAC average molecular weight (g/mol) including hydrogens.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in Real.abs (molWt (ChemMol.Builder.freeze b) - 16.043) < 0.05 end` *)
  val molWt : ChemMol.t -> real

  (* `heavyAtomCount mol` returns the number of atoms with atomic number greater than `1`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in heavyAtomCount (ChemMol.Builder.freeze b) = 1 end` *)
  val heavyAtomCount : ChemMol.t -> int

  (* `formalCharge mol` returns the sum of atomic formal charges across all atoms of `mol`.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = ~1, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in formalCharge (ChemMol.Builder.freeze b) = ~1 end` *)
  val formalCharge : ChemMol.t -> int

  (* `fractionCsp3 mol` returns the fraction of carbon atoms with `Sp3` hybridization (`0.0` if no carbons).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in Real.abs (fractionCsp3 (ChemMol.Builder.freeze b) - 1.0) < 1.0e~12 end` *)
  val fractionCsp3 : ChemMol.t -> real

  (* ---- Physicochemical and drug-likeness descriptors ---- *)

  (* `crippenLogPAndMR mol` computes Wildman-Crippen (1999) 68-class atom-contribution `logP` and molar refractivity `mr`.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in #mr (crippenLogPAndMR (ChemMol.Builder.freeze b)) > 0.0 end` *)
  val crippenLogPAndMR : ChemMol.t -> {logP : real, mr : real}

  (* `tpsa {includeSandP} mol` computes Ertl (2000) topological polar surface area over N, O, and optionally S and P.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in tpsa {includeSandP = false} (ChemMol.Builder.freeze b) > 0.0 end` *)
  val tpsa : {includeSandP : bool} -> ChemMol.t -> real

  (* `hbd mol` returns the number of hydrogen-bond donor centers (`N`, `O`, `S` with attached hydrogens).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in hbd (ChemMol.Builder.freeze b) = 1 end` *)
  val hbd : ChemMol.t -> int

  (* `hba mol` returns the number of hydrogen-bond acceptor centers.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val o8 = {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, o8); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in hba (ChemMol.Builder.freeze b) = 1 end` *)
  val hba : ChemMol.t -> int

  (* `rotatableBonds mol` returns the count of rotatable single non-ring bonds between non-terminal heavy atoms.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in rotatableBonds (ChemMol.Builder.freeze b) = 1 end` *)
  val rotatableBonds : ChemMol.t -> int

  (* `aromaticRings mol` returns the number of aromatic SSSR rings in `mol`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `aromaticRings ChemMol.empty = 0` *)
  val aromaticRings : ChemMol.t -> int

  (* `lipinskiViolations mol` returns the count (`0..4`) of Lipinski Rule-of-5 violations (`MW > 500`, `LogP > 5`, `HBD > 5`, `HBA > 10`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `lipinskiViolations ChemMol.empty = 0` *)
  val lipinskiViolations : ChemMol.t -> int

  (* `veberPass mol` tests Veber oral bioavailability (`rotatableBonds <= 10` and `tpsa {includeSandP = false} <= 140.0`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `veberPass ChemMol.empty` *)
  val veberPass : ChemMol.t -> bool

  (* `ghosePass mol` tests the Ghose drug-like filter (`160 <= MW <= 480`, `~0.4 <= LogP <= 5.6`, `40 <= MR <= 130`, `20 <= atoms <= 70`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `not (ghosePass ChemMol.empty)` *)
  val ghosePass : ChemMol.t -> bool

  (* `qed mol` computes Bickerton et al. (2012) Quantitative Estimate of Drug-likeness in `[0.0, 1.0]`.

     Auto-sanitizes `Unsanitized` molecules; returns `0.0` for `ChemMol.empty`.

     Example: `Real.== (qed ChemMol.empty, 0.0)` *)
  val qed : ChemMol.t -> real

  (* ---- Structural alert filters ---- *)

  (* `painsAlerts mol` returns sorted matched Baell-Holloway (2010) PAINS structural alert names.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `List.null (painsAlerts ChemMol.empty)` *)
  val painsAlerts : ChemMol.t -> string list

  (* `brenkAlerts mol` returns sorted matched Brenk (2008) unwanted structural alert names.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `List.null (brenkAlerts ChemMol.empty)` *)
  val brenkAlerts : ChemMol.t -> string list

  (* ---- Topological graph indices ---- *)

  (* `wienerIndex mol` returns the exact sum of unweighted shortest-path distances over unordered heavy-atom pairs.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in wienerIndex (ChemMol.Builder.freeze b) = IntInf.fromInt 10 end` *)
  val wienerIndex : ChemMol.t -> IntInf.int

  (* `balabanJ mol` returns the Balaban (1982) distance-connectivity index `J` over the heavy-atom graph.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.== (balabanJ ChemMol.empty, 0.0)` *)
  val balabanJ : ChemMol.t -> real

  (* `bertzCT mol` returns the Bertz (1981) information-theoretic molecular complexity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in bertzCT (ChemMol.Builder.freeze b) >= 0.0 end` *)
  val bertzCT : ChemMol.t -> real

  (* `zagrebM1 mol` returns the first Zagreb index `sum_v deg(v)^2` over the heavy-atom graph.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in zagrebM1 (ChemMol.Builder.freeze b) = 10 end` *)
  val zagrebM1 : ChemMol.t -> int

  (* `zagrebM2 mol` returns the second Zagreb index `sum_(u,v) deg(u) * deg(v)` over heavy-atom bonds.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in zagrebM2 (ChemMol.Builder.freeze b) = 8 end` *)
  val zagrebM2 : ChemMol.t -> int

  (* `kappa1 mol` returns the Hall-Kier first-order shape index `kappa1`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in kappa1 (ChemMol.Builder.freeze b) > 0.0 end` *)
  val kappa1 : ChemMol.t -> real

  (* `kappa2 mol` returns the Hall-Kier second-order shape index `kappa2`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (3, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = (ChemMol.Builder.addBond (b, mkB (0, 1)); ChemMol.Builder.addBond (b, mkB (1, 2))) in kappa2 (ChemMol.Builder.freeze b) > 0.0 end` *)
  val kappa2 : ChemMol.t -> real

  (* `kappa3 mol` returns the Hall-Kier third-order shape index `kappa3`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = List.tabulate (4, fn _ => ChemMol.Builder.addAtom (b, c6)) val mkB = fn (u, v) => {src = u, dst = v, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE} val _ = List.app (fn p => ignore (ChemMol.Builder.addBond (b, mkB p))) [(0, 1), (1, 2), (2, 3)] in kappa3 (ChemMol.Builder.freeze b) > 0.0 end` *)
  val kappa3 : ChemMol.t -> real

  (* `chi0v mol` returns the Kier-Hall 0th-order valence molecular connectivity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) in chi0v (ChemMol.Builder.freeze b) >= 0.0 end` *)
  val chi0v : ChemMol.t -> real

  (* `chi1v mol` returns the Kier-Hall 1st-order valence molecular connectivity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in chi1v (ChemMol.Builder.freeze b) > 0.0 end` *)
  val chi1v : ChemMol.t -> real

  (* ---- Electronic and 3D shape/surface descriptors ---- *)

  (* `gasteigerCharges {nIter} mol` computes Marsili-Gasteiger PEOE partial atomic charges after `nIter` iterations.

     Auto-sanitizes `Unsanitized` molecules and returns one charge per atom in `mol`.

     Raises: `ChemError.Error` with `Format` if `nIter < 0`.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val o8 = {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, o8); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in Vector.sub (gasteigerCharges {nIter = 12} (ChemMol.Builder.freeze b), 1) < ~0.3 end` *)
  val gasteigerCharges : {nIter : int} -> ChemMol.t -> real vector

  (* `pmi mol confId` computes principal moments of inertia (`pmi1 <= pmi2 <= pmi3`) and normalized ratios (`npr1`, `npr2`) via `Geom3d.symEigen3x3`.

     Raises: `ChemError.Error` with `Format` if conformer `confId` is missing or coordinate length mismatches.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.withConformer (ChemMol.Builder.freeze b, {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in Real.== (#pmi1 (pmi m 0), 0.0) end` *)
  val pmi : ChemMol.t -> int -> {
    pmi1 : real,
    pmi2 : real,
    pmi3 : real,
    npr1 : real,
    npr2 : real
  }

  (* `sasa {probeRadius, nSpherePoints} mol confId` computes Shrake-Rupley solvent-accessible surface area using golden-spiral quadrature and `Geom3dSpatial`.

     Raises: `ChemError.Error` with `Format` if `probeRadius < 0`, `nSpherePoints < 1`, or conformer `confId` is missing.

     Example: `let val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val m = ChemMol.withConformer (ChemMol.Builder.freeze b, {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in #total (sasa {probeRadius = 1.4, nSpherePoints = 92} m 0) > 100.0 end` *)
  val sasa : {probeRadius : real, nSpherePoints : int} -> ChemMol.t -> int -> {
    total : real,
    perAtom : real vector
  }
end
