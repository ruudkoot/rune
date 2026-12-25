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

     Example: `molecularFormula (ChemSmiles.parse "CCO") = "C2H6O"` *)
  val molecularFormula : ChemMol.t -> string

  (* `exactMass mol` returns the monoisotopic neutral exact molecular mass (Da) including isotopes and hydrogens.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `Real.abs (exactMass (ChemSmiles.parse "O") - 18.010564684) < 1.0e~4` *)
  val exactMass : ChemMol.t -> real

  (* `molWt mol` returns the standard IUPAC average molecular weight (g/mol) including hydrogens.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `Real.abs (molWt (ChemSmiles.parse "CCO") - 46.069) < 0.05` *)
  val molWt : ChemMol.t -> real

  (* `heavyAtomCount mol` returns the number of atoms with atomic number greater than `1`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `heavyAtomCount (ChemSmiles.parse "CCO") = 3` *)
  val heavyAtomCount : ChemMol.t -> int

  (* `formalCharge mol` returns the sum of atomic formal charges across all atoms of `mol`.

     Example: `formalCharge (ChemSmiles.parse "CC(=O)[O-]") = ~1` *)
  val formalCharge : ChemMol.t -> int

  (* `fractionCsp3 mol` returns the fraction of carbon atoms with `Sp3` hybridization (`0.0` if no carbons).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (fractionCsp3 (ChemSmiles.parse "CC(=O)O") - 0.5) < 1.0e~12` *)
  val fractionCsp3 : ChemMol.t -> real

  (* ---- Physicochemical and drug-likeness descriptors ---- *)

  (* `crippenLogPAndMR mol` computes Wildman-Crippen (1999) 68-class atom-contribution `logP` and molar refractivity `mr`.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `#logP (crippenLogPAndMR (ChemSmiles.parse "c1ccccc1")) > 1.0` *)
  val crippenLogPAndMR : ChemMol.t -> {logP : real, mr : real}

  (* `tpsa {includeSandP} mol` computes Ertl (2000) topological polar surface area over N, O, and optionally S and P.

     Auto-sanitizes `Unsanitized` molecules.

     Raises: `ChemError.Error` if sanitization fails.

     Example: `Real.abs (tpsa {includeSandP = false} (ChemSmiles.parse "CCO") - 20.23) < 0.05` *)
  val tpsa : {includeSandP : bool} -> ChemMol.t -> real

  (* `hbd mol` returns the number of hydrogen-bond donor centers (`N`, `O`, `S` with attached hydrogens).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `hbd (ChemSmiles.parse "CCO") = 1` *)
  val hbd : ChemMol.t -> int

  (* `hba mol` returns the number of hydrogen-bond acceptor centers.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `hba (ChemSmiles.parse "CCO") = 1` *)
  val hba : ChemMol.t -> int

  (* `rotatableBonds mol` returns the count of rotatable single non-ring bonds between non-terminal heavy atoms.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `rotatableBonds (ChemSmiles.parse "CCCC") = 1` *)
  val rotatableBonds : ChemMol.t -> int

  (* `aromaticRings mol` returns the number of aromatic SSSR rings in `mol`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `aromaticRings (ChemSmiles.parse "c1ccc2ccccc2c1") = 2` *)
  val aromaticRings : ChemMol.t -> int

  (* `lipinskiViolations mol` returns the count (`0..4`) of Lipinski Rule-of-5 violations (`MW > 500`, `LogP > 5`, `HBD > 5`, `HBA > 10`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `lipinskiViolations (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O") = 0` *)
  val lipinskiViolations : ChemMol.t -> int

  (* `veberPass mol` tests Veber oral bioavailability (`rotatableBonds <= 10` and `tpsa {includeSandP = false} <= 140.0`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `veberPass (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")` *)
  val veberPass : ChemMol.t -> bool

  (* `ghosePass mol` tests the Ghose drug-like filter (`160 <= MW <= 480`, `~0.4 <= LogP <= 5.6`, `40 <= MR <= 130`, `20 <= atoms <= 70`).

     Auto-sanitizes `Unsanitized` molecules.

     Example: `ghosePass (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")` *)
  val ghosePass : ChemMol.t -> bool

  (* `qed mol` computes Bickerton et al. (2012) Quantitative Estimate of Drug-likeness in `[0.0, 1.0]`.

     Auto-sanitizes `Unsanitized` molecules; returns `0.0` for `ChemMol.empty`.

     Example: `let val q = qed (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O") in q > 0.4 andalso q < 0.9 end` *)
  val qed : ChemMol.t -> real

  (* ---- Structural alert filters ---- *)

  (* `painsAlerts mol` returns sorted matched Baell-Holloway (2010) PAINS structural alert names.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `not (List.null (painsAlerts (ChemSmiles.parse "O=C1C=CC(=O)C=C1")))` *)
  val painsAlerts : ChemMol.t -> string list

  (* `brenkAlerts mol` returns sorted matched Brenk (2008) unwanted structural alert names.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `not (List.null (brenkAlerts (ChemSmiles.parse "CC=O")))` *)
  val brenkAlerts : ChemMol.t -> string list

  (* ---- Topological graph indices ---- *)

  (* `wienerIndex mol` returns the exact sum of unweighted shortest-path distances over unordered heavy-atom pairs.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `wienerIndex (ChemSmiles.parse "CCCC") = IntInf.fromInt 10` *)
  val wienerIndex : ChemMol.t -> IntInf.int

  (* `balabanJ mol` returns the Balaban (1982) distance-connectivity index `J` over the heavy-atom graph.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (balabanJ (ChemSmiles.parse "c1ccccc1") - 3.0) < 0.01` *)
  val balabanJ : ChemMol.t -> real

  (* `bertzCT mol` returns the Bertz (1981) information-theoretic molecular complexity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (bertzCT (ChemSmiles.parse "CCO") - 2.754888) < 0.01` *)
  val bertzCT : ChemMol.t -> real

  (* `zagrebM1 mol` returns the first Zagreb index `sum_v deg(v)^2` over the heavy-atom graph.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `zagrebM1 (ChemSmiles.parse "CCCC") = 10` *)
  val zagrebM1 : ChemMol.t -> int

  (* `zagrebM2 mol` returns the second Zagreb index `sum_(u,v) deg(u) * deg(v)` over heavy-atom bonds.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `zagrebM2 (ChemSmiles.parse "CCCC") = 8` *)
  val zagrebM2 : ChemMol.t -> int

  (* `kappa1 mol` returns the Hall-Kier first-order shape index `kappa1`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (kappa1 (ChemSmiles.parse "CCO") - 2.96) < 0.01` *)
  val kappa1 : ChemMol.t -> real

  (* `kappa2 mol` returns the Hall-Kier second-order shape index `kappa2`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (kappa2 (ChemSmiles.parse "CCO") - 1.96) < 0.01` *)
  val kappa2 : ChemMol.t -> real

  (* `kappa3 mol` returns the Hall-Kier third-order shape index `kappa3`.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (kappa3 (ChemSmiles.parse "CCO") - 1.96) < 0.01` *)
  val kappa3 : ChemMol.t -> real

  (* `chi0v mol` returns the Kier-Hall 0th-order valence molecular connectivity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (chi0v (ChemSmiles.parse "CCO") - 2.15432) < 0.01` *)
  val chi0v : ChemMol.t -> real

  (* `chi1v mol` returns the Kier-Hall 1st-order valence molecular connectivity index.

     Auto-sanitizes `Unsanitized` molecules.

     Example: `Real.abs (chi1v (ChemSmiles.parse "CCO") - 1.023335) < 0.01` *)
  val chi1v : ChemMol.t -> real

  (* ---- Electronic and 3D shape/surface descriptors ---- *)

  (* `gasteigerCharges {nIter} mol` computes Marsili-Gasteiger PEOE partial atomic charges after `nIter` iterations.

     Auto-sanitizes `Unsanitized` molecules and returns one charge per atom in `mol`.

     Raises: `ChemError.Error` with `Format` if `nIter < 0`.

     Example: `Vector.sub (gasteigerCharges {nIter = 12} (ChemSmiles.parse "CCO"), 2) < ~0.3` *)
  val gasteigerCharges : {nIter : int} -> ChemMol.t -> real vector

  (* `pmi mol confId` computes principal moments of inertia (`pmi1 <= pmi2 <= pmi3`) and normalized ratios (`npr1`, `npr2`) via `Geom3d.symEigen3x3`.

     Raises: `ChemError.Error` with `Format` if conformer `confId` is missing or coordinate length mismatches.

     Example: `let val m = ChemMol.withConformer (ChemSmiles.parse "O", {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in Real.== (#pmi1 (pmi m 0), 0.0) end` *)
  val pmi : ChemMol.t -> int -> {
    pmi1 : real,
    pmi2 : real,
    pmi3 : real,
    npr1 : real,
    npr2 : real
  }

  (* `sasa {probeRadius, nSpherePoints} mol confId` computes Shrake-Rupley solvent-accessible surface area using golden-spiral quadrature and `Geom3dSpatial`.

     Raises: `ChemError.Error` with `Format` if `probeRadius < 0`, `nSpherePoints < 1`, or conformer `confId` is missing.

     Example: `let val m = ChemMol.withConformer (ChemSmiles.parse "C", {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in #total (sasa {probeRadius = 1.4, nSpherePoints = 92} m 0) > 100.0 end` *)
  val sasa : {probeRadius : real, nSpherePoints : int} -> ChemMol.t -> int -> {
    total : real,
    perAtom : real vector
  }
end
