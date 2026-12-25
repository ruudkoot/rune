# signature CHEM_DESCRIPTOR

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_DESCRIPTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_descriptor\_sig.sml](../../../../lib/chem/chem_descriptor_sig.sml) |

## Synopsis

```sml
signature CHEM_DESCRIPTOR
structure ChemDescriptor :> CHEM_DESCRIPTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemDescriptor`](../str/ChemDescriptor.md) | Molecular physicochemical, drug-likeness, structural-alert, topological, electronic, and 3D shape/surface descriptors. | [lib/chem/chem\_descriptor.sml](../../../../lib/chem/chem_descriptor.sml) |

Molecular physicochemical, drug-likeness, structural-alert, topological,
electronic, and 3D shape/surface descriptors: molecular formula, exact/average
mass, Wildman-Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk
alerts, Wiener/Balaban/BertzCT/Zagreb/Kappa/Chi indices, Gasteiger-Marsili PEOE
charges, principal moments of inertia (PMI/NPR), and Shrake-Rupley SASA.

## Contents

[Formula, mass, and composition](#formula-mass-and-composition) &middot;
[Physicochemical and drug-likeness descriptors](#physicochemical-and-drug-likeness-descriptors) &middot;
[Structural alert filters](#structural-alert-filters) &middot;
[Topological graph indices](#topological-graph-indices) &middot;
[Electronic and 3D shape/surface descriptors](#electronic-and-3d-shapesurface-descriptors)

## Interface

<pre>
signature CHEM_DESCRIPTOR =
sig
  val <a href="#val-molecularformula">molecularFormula</a> : ChemMol.t -&gt; string
  val <a href="#val-exactmass">exactMass</a> : ChemMol.t -&gt; real
  val <a href="#val-molwt">molWt</a> : ChemMol.t -&gt; real
  val <a href="#val-heavyatomcount">heavyAtomCount</a> : ChemMol.t -&gt; int
  val <a href="#val-formalcharge">formalCharge</a> : ChemMol.t -&gt; int
  val <a href="#val-fractioncsp3">fractionCsp3</a> : ChemMol.t -&gt; real
  val <a href="#val-crippenlogpandmr">crippenLogPAndMR</a> : ChemMol.t -&gt; {<a href="#fld-crippenlogpandmr.logp">logP</a> : real, <a href="#fld-crippenlogpandmr.mr">mr</a> : real}
  val <a href="#val-tpsa">tpsa</a> : {<a href="#fld-tpsa.includesandp">includeSandP</a> : bool} -&gt; ChemMol.t -&gt; real
  val <a href="#val-hbd">hbd</a> : ChemMol.t -&gt; int
  val <a href="#val-hba">hba</a> : ChemMol.t -&gt; int
  val <a href="#val-rotatablebonds">rotatableBonds</a> : ChemMol.t -&gt; int
  val <a href="#val-aromaticrings">aromaticRings</a> : ChemMol.t -&gt; int
  val <a href="#val-lipinskiviolations">lipinskiViolations</a> : ChemMol.t -&gt; int
  val <a href="#val-veberpass">veberPass</a> : ChemMol.t -&gt; bool
  val <a href="#val-ghosepass">ghosePass</a> : ChemMol.t -&gt; bool
  val <a href="#val-qed">qed</a> : ChemMol.t -&gt; real
  val <a href="#val-painsalerts">painsAlerts</a> : ChemMol.t -&gt; string list
  val <a href="#val-brenkalerts">brenkAlerts</a> : ChemMol.t -&gt; string list
  val <a href="#val-wienerindex">wienerIndex</a> : ChemMol.t -&gt; IntInf.int
  val <a href="#val-balabanj">balabanJ</a> : ChemMol.t -&gt; real
  val <a href="#val-bertzct">bertzCT</a> : ChemMol.t -&gt; real
  val <a href="#val-zagrebm1">zagrebM1</a> : ChemMol.t -&gt; int
  val <a href="#val-zagrebm2">zagrebM2</a> : ChemMol.t -&gt; int
  val <a href="#val-kappa1">kappa1</a> : ChemMol.t -&gt; real
  val <a href="#val-kappa2">kappa2</a> : ChemMol.t -&gt; real
  val <a href="#val-kappa3">kappa3</a> : ChemMol.t -&gt; real
  val <a href="#val-chi0v">chi0v</a> : ChemMol.t -&gt; real
  val <a href="#val-chi1v">chi1v</a> : ChemMol.t -&gt; real
  val <a href="#val-gasteigercharges">gasteigerCharges</a> : {<a href="#fld-gasteigercharges.niter">nIter</a> : int} -&gt; ChemMol.t -&gt; real vector
  val <a href="#val-pmi">pmi</a> : ChemMol.t -&gt; int -&gt; {
    <a href="#fld-pmi.pmi1">pmi1</a> : real,
    <a href="#fld-pmi.pmi2">pmi2</a> : real,
    <a href="#fld-pmi.pmi3">pmi3</a> : real,
    <a href="#fld-pmi.npr1">npr1</a> : real,
    <a href="#fld-pmi.npr2">npr2</a> : real
  }
  val <a href="#val-sasa">sasa</a> : {<a href="#fld-sasa.proberadius">probeRadius</a> : real, <a href="#fld-sasa.nspherepoints">nSpherePoints</a> : int} -&gt; ChemMol.t -&gt; int -&gt; {
    total : real,
    perAtom : real vector
  }
end
</pre>

## Formula, mass, and composition

### <a name="val-molecularformula"></a>`molecularFormula`

```sml
val molecularFormula : ChemMol.t -> string
```

`molecularFormula mol` returns the canonical Hill system molecular formula including implicit and explicit hydrogens.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization fails.

**Example** `molecularFormula (ChemSmiles.parse "CCO") = "C2H6O"`

### <a name="val-exactmass"></a>`exactMass`

```sml
val exactMass : ChemMol.t -> real
```

`exactMass mol` returns the monoisotopic neutral exact molecular mass (Da) including isotopes and hydrogens.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization fails.

**Example** `Real.abs (exactMass (ChemSmiles.parse "O") - 18.010564684) < 1.0e~4`

### <a name="val-molwt"></a>`molWt`

```sml
val molWt : ChemMol.t -> real
```

`molWt mol` returns the standard IUPAC average molecular weight (g/mol) including hydrogens.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization fails.

**Example** `Real.abs (molWt (ChemSmiles.parse "CCO") - 46.069) < 0.05`

### <a name="val-heavyatomcount"></a>`heavyAtomCount`

```sml
val heavyAtomCount : ChemMol.t -> int
```

`heavyAtomCount mol` returns the number of atoms with atomic number greater than `1`.

Auto-sanitizes `Unsanitized` molecules.

**Example** `heavyAtomCount (ChemSmiles.parse "CCO") = 3`

### <a name="val-formalcharge"></a>`formalCharge`

```sml
val formalCharge : ChemMol.t -> int
```

`formalCharge mol` returns the sum of atomic formal charges across all atoms of `mol`.

**Example** `formalCharge (ChemSmiles.parse "CC(=O)[O-]") = ~1`

### <a name="val-fractioncsp3"></a>`fractionCsp3`

```sml
val fractionCsp3 : ChemMol.t -> real
```

`fractionCsp3 mol` returns the fraction of carbon atoms with `Sp3` hybridization (`0.0` if no carbons).

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (fractionCsp3 (ChemSmiles.parse "CC(=O)O") - 0.5) < 1.0e~12`

## Physicochemical and drug-likeness descriptors

### <a name="val-crippenlogpandmr"></a>`crippenLogPAndMR`

```sml
val crippenLogPAndMR : ChemMol.t -> {logP : real, mr : real}
```

`crippenLogPAndMR mol` computes Wildman-Crippen (1999) 68-class atom-contribution `logP` and molar refractivity `mr`.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization fails.

**Example** `#logP (crippenLogPAndMR (ChemSmiles.parse "c1ccccc1")) > 1.0`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crippenlogpandmr.logp"></a>`logP` | `real` |  |
| <a name="fld-crippenlogpandmr.mr"></a>`mr` | `real` |  |

### <a name="val-tpsa"></a>`tpsa`

```sml
val tpsa : {includeSandP : bool} -> ChemMol.t -> real
```

`tpsa {includeSandP} mol` computes Ertl (2000) topological polar surface area over N, O, and optionally S and P.

Auto-sanitizes `Unsanitized` molecules.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if sanitization fails.

**Example** `Real.abs (tpsa {includeSandP = false} (ChemSmiles.parse "CCO") - 20.23) < 0.05`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tpsa.includesandp"></a>`includeSandP` | `bool` |  |

### <a name="val-hbd"></a>`hbd`

```sml
val hbd : ChemMol.t -> int
```

`hbd mol` returns the number of hydrogen-bond donor centers (`N`, `O`, `S` with attached hydrogens).

Auto-sanitizes `Unsanitized` molecules.

**Example** `hbd (ChemSmiles.parse "CCO") = 1`

### <a name="val-hba"></a>`hba`

```sml
val hba : ChemMol.t -> int
```

`hba mol` returns the number of hydrogen-bond acceptor centers.

Auto-sanitizes `Unsanitized` molecules.

**Example** `hba (ChemSmiles.parse "CCO") = 1`

### <a name="val-rotatablebonds"></a>`rotatableBonds`

```sml
val rotatableBonds : ChemMol.t -> int
```

`rotatableBonds mol` returns the count of rotatable single non-ring bonds between non-terminal heavy atoms.

Auto-sanitizes `Unsanitized` molecules.

**Example** `rotatableBonds (ChemSmiles.parse "CCCC") = 1`

### <a name="val-aromaticrings"></a>`aromaticRings`

```sml
val aromaticRings : ChemMol.t -> int
```

`aromaticRings mol` returns the number of aromatic SSSR rings in `mol`.

Auto-sanitizes `Unsanitized` molecules.

**Example** `aromaticRings (ChemSmiles.parse "c1ccc2ccccc2c1") = 2`

### <a name="val-lipinskiviolations"></a>`lipinskiViolations`

```sml
val lipinskiViolations : ChemMol.t -> int
```

`lipinskiViolations mol` returns the count (`0..4`) of Lipinski Rule-of-5 violations (`MW > 500`, `LogP > 5`, `HBD > 5`, `HBA > 10`).

Auto-sanitizes `Unsanitized` molecules.

**Example** `lipinskiViolations (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O") = 0`

### <a name="val-veberpass"></a>`veberPass`

```sml
val veberPass : ChemMol.t -> bool
```

`veberPass mol` tests Veber oral bioavailability (`rotatableBonds <= 10` and `tpsa {includeSandP = false} <= 140.0`).

Auto-sanitizes `Unsanitized` molecules.

**Example** `veberPass (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")`

### <a name="val-ghosepass"></a>`ghosePass`

```sml
val ghosePass : ChemMol.t -> bool
```

`ghosePass mol` tests the Ghose drug-like filter (`160 <= MW <= 480`, `~0.4 <= LogP <= 5.6`, `40 <= MR <= 130`, `20 <= atoms <= 70`).

Auto-sanitizes `Unsanitized` molecules.

**Example** `ghosePass (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")`

### <a name="val-qed"></a>`qed`

```sml
val qed : ChemMol.t -> real
```

`qed mol` computes Bickerton et al. (2012) Quantitative Estimate of Drug-likeness in `[0.0, 1.0]`.

Auto-sanitizes `Unsanitized` molecules; returns `0.0` for [`ChemMol.empty`](../sig/CHEM_MOL.md#val-empty).

**Example** `let val q = qed (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O") in q > 0.4 andalso q < 0.9 end`

## Structural alert filters

### <a name="val-painsalerts"></a>`painsAlerts`

```sml
val painsAlerts : ChemMol.t -> string list
```

`painsAlerts mol` returns sorted matched Baell-Holloway (2010) PAINS structural alert names.

Auto-sanitizes `Unsanitized` molecules.

**Example** `not (List.null (painsAlerts (ChemSmiles.parse "O=C1C=CC(=O)C=C1")))`

### <a name="val-brenkalerts"></a>`brenkAlerts`

```sml
val brenkAlerts : ChemMol.t -> string list
```

`brenkAlerts mol` returns sorted matched Brenk (2008) unwanted structural alert names.

Auto-sanitizes `Unsanitized` molecules.

**Example** `not (List.null (brenkAlerts (ChemSmiles.parse "CC=O")))`

## Topological graph indices

### <a name="val-wienerindex"></a>`wienerIndex`

```sml
val wienerIndex : ChemMol.t -> IntInf.int
```

`wienerIndex mol` returns the exact sum of unweighted shortest-path distances over unordered heavy-atom pairs.

Auto-sanitizes `Unsanitized` molecules.

**Example** `wienerIndex (ChemSmiles.parse "CCCC") = IntInf.fromInt 10`

### <a name="val-balabanj"></a>`balabanJ`

```sml
val balabanJ : ChemMol.t -> real
```

`balabanJ mol` returns the Balaban (1982) distance-connectivity index `J` over the heavy-atom graph.

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (balabanJ (ChemSmiles.parse "c1ccccc1") - 3.0) < 0.01`

### <a name="val-bertzct"></a>`bertzCT`

```sml
val bertzCT : ChemMol.t -> real
```

`bertzCT mol` returns the Bertz (1981) information-theoretic molecular complexity index.

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (bertzCT (ChemSmiles.parse "CCO") - 2.754888) < 0.01`

### <a name="val-zagrebm1"></a>`zagrebM1`

```sml
val zagrebM1 : ChemMol.t -> int
```

`zagrebM1 mol` returns the first Zagreb index `sum_v deg(v)^2` over the heavy-atom graph.

Auto-sanitizes `Unsanitized` molecules.

**Example** `zagrebM1 (ChemSmiles.parse "CCCC") = 10`

### <a name="val-zagrebm2"></a>`zagrebM2`

```sml
val zagrebM2 : ChemMol.t -> int
```

`zagrebM2 mol` returns the second Zagreb index `sum_(u,v) deg(u) * deg(v)` over heavy-atom bonds.

Auto-sanitizes `Unsanitized` molecules.

**Example** `zagrebM2 (ChemSmiles.parse "CCCC") = 8`

### <a name="val-kappa1"></a>`kappa1`

```sml
val kappa1 : ChemMol.t -> real
```

`kappa1 mol` returns the Hall-Kier first-order shape index [`kappa1`](#val-kappa1).

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (kappa1 (ChemSmiles.parse "CCO") - 2.96) < 0.01`

### <a name="val-kappa2"></a>`kappa2`

```sml
val kappa2 : ChemMol.t -> real
```

`kappa2 mol` returns the Hall-Kier second-order shape index [`kappa2`](#val-kappa2).

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (kappa2 (ChemSmiles.parse "CCO") - 1.96) < 0.01`

### <a name="val-kappa3"></a>`kappa3`

```sml
val kappa3 : ChemMol.t -> real
```

`kappa3 mol` returns the Hall-Kier third-order shape index [`kappa3`](#val-kappa3).

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (kappa3 (ChemSmiles.parse "CCO") - 1.96) < 0.01`

### <a name="val-chi0v"></a>`chi0v`

```sml
val chi0v : ChemMol.t -> real
```

`chi0v mol` returns the Kier-Hall 0th-order valence molecular connectivity index.

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (chi0v (ChemSmiles.parse "CCO") - 2.15432) < 0.01`

### <a name="val-chi1v"></a>`chi1v`

```sml
val chi1v : ChemMol.t -> real
```

`chi1v mol` returns the Kier-Hall 1st-order valence molecular connectivity index.

Auto-sanitizes `Unsanitized` molecules.

**Example** `Real.abs (chi1v (ChemSmiles.parse "CCO") - 1.023335) < 0.01`

## Electronic and 3D shape/surface descriptors

### <a name="val-gasteigercharges"></a>`gasteigerCharges`

```sml
val gasteigerCharges : {nIter : int} -> ChemMol.t -> real vector
```

`gasteigerCharges {nIter} mol` computes Marsili-Gasteiger PEOE partial atomic charges after `nIter` iterations.

Auto-sanitizes `Unsanitized` molecules and returns one charge per atom in `mol`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `nIter < 0`.

**Example** `Vector.sub (gasteigerCharges {nIter = 12} (ChemSmiles.parse "CCO"), 2) < ~0.3`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gasteigercharges.niter"></a>`nIter` | `int` |  |

### <a name="val-pmi"></a>`pmi`

```sml
val pmi : ChemMol.t -> int -> {
  pmi1 : real,
  pmi2 : real,
  pmi3 : real,
  npr1 : real,
  npr2 : real
}
```

`pmi mol confId` computes principal moments of inertia (`pmi1 <= pmi2 <= pmi3`) and normalized ratios (`npr1`, `npr2`) via [`Geom3d.symEigen3x3`](../../geom3d/sig/GEOM3D.md#val-symeigen3x3).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if conformer `confId` is missing or coordinate length mismatches.

**Example** `let val m = ChemMol.withConformer (ChemSmiles.parse "O", {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in Real.== (#pmi1 (pmi m 0), 0.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pmi.pmi1"></a>`pmi1` | `real` |  |
| <a name="fld-pmi.pmi2"></a>`pmi2` | `real` |  |
| <a name="fld-pmi.pmi3"></a>`pmi3` | `real` |  |
| <a name="fld-pmi.npr1"></a>`npr1` | `real` |  |
| <a name="fld-pmi.npr2"></a>`npr2` | `real` |  |

### <a name="val-sasa"></a>`sasa`

```sml
val sasa : {probeRadius : real, nSpherePoints : int} -> ChemMol.t -> int -> {
  total : real,
  perAtom : real vector
}
```

`sasa {probeRadius, nSpherePoints} mol confId` computes Shrake-Rupley solvent-accessible surface area using golden-spiral quadrature and [`Geom3dSpatial`](../../geom3d/str/Geom3dSpatial.md).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `probeRadius < 0`, `nSpherePoints < 1`, or conformer `confId` is missing.

**Example** `let val m = ChemMol.withConformer (ChemSmiles.parse "C", {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]}) in #total (sasa {probeRadius = 1.4, nSpherePoints = 92} m 0) > 100.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sasa.proberadius"></a>`probeRadius` | `real` |  |
| <a name="fld-sasa.nspherepoints"></a>`nSpherePoints` | `int` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_ELEMENT`](../sig/CHEM_ELEMENT.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md), `Geom3d`, `Geom3dSpatial`

---

<sub>Generated by runedoc from lib/chem/chem\_descriptor\_sig.sml; do not edit.</sub>
