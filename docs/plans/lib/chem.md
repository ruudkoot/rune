# Roadmap: Pure Standard ML '97 Cheminformatics, Molecular Modeling, Structural Biology, Crystallography, Quantum Chemistry I/O (`lib/chem`), and 2D/3D Molecular Visualization (`lib/chem/draw`)

**Status:** Implemented (`M0`–`M18`, 2026-12-21; all nine architectural decisions `D1`–`D9` verified via `bin/rune-test` and `bin/rune-external chemconf`).

Rune already provides almost every mathematical, graph-theoretic, geometric, format, compression, cryptographic, and vector/3D rendering primitive needed to build a complete, state-of-the-art chemistry and molecular modeling stack in pure 7-bit ASCII Standard ML '97 — with zero C FFI, zero `_prim`, and zero duplicate infrastructure:

- **`lib/graph`** provides dense Compressed Sparse Row graphs (`GraphCsr`), general-graph **Edmonds' Blossom maximum matching** (`GraphMatch.blossomCardinality` — polynomial-time exact Kekulization of arbitrary aromatic ring systems), **VF2 isomorphism and subgraph isomorphism** (`GraphIso.vf2Iso`, `GraphIso.vf2SubgraphIso` — molecular isomorphism, SMARTS matching, and symmetry-aware RMSD), **McKay `nauty`-style canonical labeling & automorphism groups** (`GraphIso.canonicalNauty` — deterministic canonical atom numbering and canonical SMILES), **Weisfeiler–Leman refinement** (`GraphIso.wl1Hash`), **Bron–Kerbosch maximal cliques** (`GraphStruct.maximalCliques` — modular-product Maximum Common Substructure), biconnected blocks/bridges (`GraphTraverse.bcTree`), and all-pairs shortest paths (`GraphPath.floydWarshall`, `GraphPath.johnsonApsp` — topological distance matrices, Wiener/Balaban indices, and distance-geometry bounds).
- **`lib/math`** provides dense linear algebra (`LinAlg.symEigen`, `LinAlg.solveLu`, `LinAlg.leastSquaresQr`, `LinAlg.qrFactor`, `LinAlg.choleskyFactor` — metric-matrix distance-geometry embedding, Hückel MO spectra, principal moments of inertia), `SparseLinAlg`, `Optimize`, `Stats`, `Special`, and `Complex`.
- **`lib/geom2d` & `lib/geom3d`** provide 2D/3D points, vectors, unit quaternions, 4×4 homogeneous transforms, cameras, frustum clipping, and 2D spatial/mesh geometry (`Geom2dSpatial`, `Geom2dMesh`).
- **`lib/rational`** provides arbitrary-precision exact rational arithmetic over `IntInf.int` — powering exact chemical stoichiometry balancing and exact integer nullspace computation.
- **`lib/digest` & `lib/checksum`** provide FIPS 180-4 **SHA-256** (`Sha256` — exact IUPAC `InChIKey` hashing) and fast non-cryptographic hashing (`Xxh64` — deterministic Morgan/ECFP circular fingerprint hashing).
- **`lib/compress`**, **`lib/io`**, **`lib/binary`**, **`lib/source`**, **`lib/xml`**, **`lib/json`**, **`lib/pretty`**, **`lib/random`**, **`lib/unicode`**, and **`lib/collections`** provide transparent `.gz`/`.bz2`/`.xz`/`.zst` codecs, $O(1)$-memory random-access/streaming I/O (`ByteSource`, `ByteSink`, `PullBuf`), binary IEEE-754 float/int codecs (CHARMM/NAMD `.dcd` trajectories), 31-bit-safe caret-underlined `SourcePos` diagnostics, strict XML (CML) and JSON (CommonChem JSON) codecs, Wadler–Lindig pretty-printing, SplitMix64 deterministic seeded PRNGs, UTF-8, and ordered maps/sets.
- **`lib/draw`**, **`lib/viz`**, **`lib/color`**, **`lib/font`**, **`lib/svg/draw`**, **`lib/pdf/draw`**, and **`lib/png`** provide pure-SML 2D vector graphics, typography, heterogeneous `VizFigure` grids, and native 3D BSP vector projection + supersampled Z-buffer rasterization (`Draw3d.Mesh3d`, `Polyline3d`, `Points3d`, `Billboard3d`) — directly powering **`lib/chem/draw`**.

Consolidating all Ubuntu `CAP-A081` equivalents (**RDKit**, **OpenBabel**, **CDK**, **Avogadro**, **Mendeleev**, **Biopython `Bio.PDB`**, **ASE**, **cclib**, and **IUPAC InChI**) into one coherent, idiomatic Standard ML '97 architecture — without fragmentation, duplication, or fragile C++ FFI shims — this roadmap specifies **two strictly acyclic `RuneOnly` pure-SML libraries** (**`lib/chem`** and **`lib/chem/draw`**) plus **three targeted cross-library refactors** in `lib/math`, `lib/geom3d`, and `lib/graph`:

1. **Cross-Library Refactors (`M1`, all `RuneOnly`, zero `rune.plan` / bootstrap churn):**
   - `lib/math`: add `Optimize.lbfgs` (Limited-memory BFGS with strong Wolfe line search), `Optimize.conjugateGradient` (Polak–Ribière+ CG), and `LinAlg.svd3x3` / `LinAlg.det3x3`.
   - `lib/geom3d`: add `Geom3d.angle3`, `Geom3d.dihedral3`, `Geom3d.rodriguesRotate3`, `Geom3d.centroid3`, `Geom3d.kabschAlign` (Horn's 4×4 quaternion alignment with $\det R = +1$ proper-rotation guard, zero `lib/math` dependency), and `Geom3dSpatial` (3D cell-list / voxel hash radius, pair, and kNN index with triclinic periodic minimum-image support, mirroring `Geom2dSpatial`).
   - `lib/graph`: add `GraphStruct.minimumCycleBasis` (Horton / Mehlhorn–Michailidis exact GF(2) MCB = SSSR) and `GraphStruct.relevantCycles` (Vismara's canonical union of all MCBs).
2. **Graphics-Free Cheminformatics & Molecular Modeling Core (`lib/chem`, `Area: Science and engineering`, 22 sealed demand-loaded modules):**
   Periodic table & isotopes (`ChemElement`), immutable densely-indexed `ChemMol.t` + `Builder` + `lib/graph` bridge (`ChemMol`), chemical perception / sanitization / pluggable aromaticity / Blossom Kekulization / IUPAC 2013 CIP `R`/`S`/`r`/`s` & `E`/`Z` stereochemistry (`ChemPerceive`), OpenSMILES + CXSMILES + canonical SMILES + SELFIES (`ChemSmiles`), pure-SML InChI parser + SHA-256 `InChIKey` + organic-subset Standard InChI writer (`ChemInchi`), full SMARTS (including recursive `$(...)`) + VF2 substructure + MCS (`ChemSmarts`), MDL V2000/V3000 + streaming $O(1)$ `SdfStream` + MOL2 + XYZ/extXYZ + CML + CommonChem JSON (`ChemMolFile`), SMIRKS/RXN/RDfile reactions + exact `Rational.t` stoichiometry balancing (`ChemReaction`), MolStandardize + tautomer canonicalization + Bemis–Murcko scaffolds + BRICS/RECAP (`ChemStandardize`), Morgan/ECFP/FCFP + MACCS 166 + Path/AtomPair/Torsion fingerprints + similarity/Butina/MaxMin (`ChemFingerprint`), physicochemical/topological/electronic descriptors including Wildman–Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS, Gasteiger charges, isotopic envelope, and Shrake–Rupley SASA (`ChemDescriptor`), pure-geometry 2D coordinate layout (`ChemCoord2d`), 3D geometry/Z-matrix/symmetry-aware Kabsch RMSD + ETKDG-style distance-geometry conformer generation (`ChemGeom3d`), full **UFF** (Z=1–103) and **MMFF94** (all 99 organic types) force fields with analytic gradients + L-BFGS optimization + Velocity-Verlet MD (`ChemForceField`), unified STAR/CIF 1.1+2.0 parser (`ChemCif`), macromolecular PDB + PDBx/mmCIF + DCD trajectories + Ramachandran/DSSP/SASA (`ChemBio`), ASE-style periodic crystals + CIF space-group symmetry expansion + POSCAR/CONTCAR + Niggli reduction + PBC neighbor lists + RDF + powder XRD (`ChemCrystal`), `cclib`-style quantum-chemistry I/O + Gaussian Cube + Marching Cubes isosurfaces + Molden GTO evaluation + ORCA/Gaussian/Psi4 log parsers + Hückel MO (`ChemQuantum`), unified auto-detecting `ChemFormat` with transparent `.gz`/`.bz2`/`.xz`/`.zst` (`lib/compress`), and REPL pretty-printers (`ChemRepl`).
3. **Companion 2D/3D Molecular Visualization Library (`lib/chem/draw`, `Area: Graphics`, 3 sealed demand-loaded modules):**
   Publication-grade 2D skeletal depiction (`ChemDepict`: stereo wedges/hashes, inner-ring double bonds, aromatic/Kekulé toggles, element coloring, substructure highlights, reaction schemes, `VizFigure` molecule sheets -> `Draw.scene` / SVG / PNG / PDF), native 3D molecular rendering (`ChemDraw3d`: wireframe, licorice, ball-and-stick, CPK space-filling, protein backbone/cartoon ribbons, crystal unit-cell boxes, Gaussian Cube Marching-Cubes orbital isosurfaces via `Draw3d` BSP vector projection & Z-buffer rasterization), and publication themes (`ChemDrawTheme`).

---

## Owner-Confirmed Architectural Decisions (`D1`–`D9`)

| ID | Topic | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation model** | **100% Pure SML '97** (zero C FFI, zero `_prim`). External C/C++/Python/Java toolkits (`RDKit`, `OpenBabel`, `CDK`, `Biopython`, `ASE`, `cclib`, `libinchi`) serve strictly as external differential test oracles via `bin/rune-external chemconf`. |
| **D2** | **Scientific scope** | **Full multi-domain chemistry stack** covering all `CAP-A081` Ubuntu equivalents: periodic table/isotopes (`mendeleev`), small-molecule cheminformatics (`RDKit`/`OpenBabel`/`CDK`), reactions/SMIRKS & stoichiometry, 3D ETKDG conformers + UFF/MMFF94 force fields, macromolecules (`PDB`/`mmCIF`/`Bio.PDB`), periodic crystals/materials (`ASE`), and quantum-chemistry I/O (`cclib`, Molden, Cube, Hückel MO). |
| **D3** | **Package layering & visualization** | **Two strictly acyclic `RuneOnly` libraries** mirroring `lib/mathml` + `lib/mathml/draw`: graphics-free demand-loaded **`lib/chem`** (including pure-geometry `ChemCoord2d`) and companion **`lib/chem/draw`** (2D depiction + 3D `Draw3d` rendering). |
| **D4** | **Perception, stereo, aromaticity & InChI** | Full stereochemistry (tetrahedral + IUPAC 2013 CIP `R`/`S`/`r`/`s`, `E`/`Z`, enhanced V3000/CXSMILES `ABS`/`AND`/`OR` stereo groups, OpenSMILES `@AL`/`@SP`/`@TB`/`@OH` storage), pluggable aromaticity (`AromaticityRdkit` default, `AromaticityOpenSmiles`, `AromaticityMdl` + Blossom Kekulization), canonical isomeric/non-isomeric SMILES, AND pure-SML `ChemInchi` (parser + exact SHA-256 `InChIKey` + organic-subset Standard InChI writer with documented mobile-H/organometallic boundary vs. IUPAC reference C code). |
| **D5** | **File formats & compression** | OpenSMILES/CXSMILES, SMARTS, Reaction SMILES/SMIRKS, InChI/InChIKey, SELFIES; MDL V2000+V3000, $O(1)$ streaming SDF, RXN/RDfile, Tripos MOL2, XYZ/extXYZ, CML (`lib/xml`), CommonChem JSON (`lib/json`), Pretty; unified STAR/CIF 1.1+2.0 (`ChemCif`) powering PDBx/mmCIF & crystallographic CIF, legacy PDB, VASP POSCAR/CONTCAR, CHARMM/NAMD DCD binary trajectories (`lib/binary`); Gaussian Cube, Molden, ORCA/Gaussian/Psi4 logs; transparent `.gz`/`.bz2`/`.xz`/`.zst` via `lib/compress`. |
| **D6** | **Force fields & algorithms** | Full RDKit-class algorithm suite: **both UFF and MMFF94** with exact analytic gradients + L-BFGS minimization, ETKDG-style distance-geometry conformer generation, full SMARTS + MCS, Morgan/ECFP/FCFP + MACCS-166 + Path/AtomPair/Torsion fingerprints + Tanimoto/Dice/Cosine/Tversky + Butina/MaxMin, MolStandardize + tautomer canonicalization + Murcko/BRICS/RECAP + SMIRKS execution + exact rational stoichiometry, Wildman–Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS, topological indices, Gasteiger charges, isotopic envelope, and Hückel MO. |
| **D7** | **Cross-library refactors (`M1`)** | Apply all three `RuneOnly` refactors in `M1` (zero `rune.plan` / bootstrap churn): (1) `lib/math`: `Optimize.lbfgs`, `Optimize.conjugateGradient`, `LinAlg.svd3x3`; (2) `lib/geom3d`: `angle3`, `dihedral3`, `rodriguesRotate3`, `centroid3`, `kabschAlign`, `Geom3dSpatial`; (3) `lib/graph`: `GraphStruct.minimumCycleBasis`, `GraphStruct.relevantCycles`. |
| **D8** | **`docs/lib` Area, REPL & oracles** | Introduce canonical **`Area: Science and engineering`** for `lib/chem` (preparing cleanly for future `lib/bio`, `lib/astro`, `lib/gis`, `lib/physics`, `lib/units` from `missing1.md`) and place `lib/chem/draw` under **`Area: Graphics`**; include `ChemRepl` in `REPL_LIBS`; build 3-tier **`bin/rune-external chemconf`** (offline KATs + live RDKit, OpenBabel, CDK via `CdkBridge.java`, Biopython `Bio.PDB`, ASE, cclib, and `libinchi` + corpus hooks). |
| **D9** | **`ChemMol.t` type discipline** | Single immutable densely-indexed **`ChemMol.t`** (dense atom/bond vectors + CSR adjacency + multi-conformer `Geom3d.point3 vector` list + metadata map + explicit `Sanitized of aromaticity_model | Unsanitized` perception state) + mutable/functional `ChemMol.Builder` + implicit H by default with explicit `addHydrogens`/`removeHydrogens` + bidirectional `lib/graph` `GraphCsr`/`Graph` bridge. |

---

## Status & Milestone DAG (`M0`–`M18`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote this roadmap to `docs/plans/lib/chem.md` | Owner approval | Implemented |
| **M1** | **Cross-library refactors (`lib/math`, `lib/geom3d`, `lib/graph`):** `Optimize.lbfgs`, `Optimize.conjugateGradient`, `LinAlg.svd3x3`/`det3x3`; `Geom3d.{angle3,dihedral3,rodriguesRotate3,centroid3,kabschAlign}` + `Geom3dSpatial`; `GraphStruct.{minimumCycleBasis,relevantCycles}`; unit/QuickCheck tests for all three libraries | M0 | Implemented |
| **M2** | **`lib/chem` foundation (`ChemError`, `ChemLimits`, `ChemElement`, `ChemMol`):** `lib/chem/{library.build,README.md}`, structured `SourcePos` diagnostics, DoS caps, full 118-element + CIAAW/AME2020 isotope table + exact isotopic envelope, immutable CSR `ChemMol.t` + `Builder` + `addHydrogens`/`removeHydrogens` + `lib/graph` bridge | M1 | Implemented |
| **M3** | **Chemical perception, sanitization & canonicalization (`ChemPerceive`):** valence/implicit-H checks, SSSR & Vismara relevant cycles (`GraphStruct`), pluggable aromaticity (`Rdkit`/`OpenSmiles`/`Mdl`) + `GraphMatch.blossomCardinality` Kekulization, hybridization/conjugation, full IUPAC 2013 CIP `R`/`S`/`r`/`s` & `E`/`Z` digraph, 2D/3D stereo parity, and `GraphIso.canonicalNauty` canonical atom ranking | M2 | Implemented |
| **M4** | **Line notations (`ChemSmiles` & `ChemInchi`):** OpenSMILES + CXSMILES parser/writer, canonical isomeric/non-isomeric SMILES, SELFIES bijection; pure-SML InChI layer parser, exact SHA-256 `InChIKey` (`lib/digest`), and organic-subset Standard InChI emitter | M3 | Implemented |
| **M5** | **Substructure search & MCS (`ChemSmarts`):** complete Daylight SMARTS parser/AST/compiler (logical ops, atom/bond primitives, depth-bounded recursive `$(...)`, component grouping), `GraphIso.vf2SubgraphIso` stereo-aware matcher, molecular isomorphism, and state-bounded Maximum Common Substructure (modular product + `GraphStruct.maximalCliques` / McGregor) | M3, M4 | Implemented |
| **M6** | **Small-molecule file formats & $O(1)$ streaming (`ChemMolFile`):** MDL Molfile V2000 & V3000 (incl. 2D stereo wedges & V3000 enhanced stereo collections), $O(1)$-memory streaming `SdfStream` (`lib/io` + `lib/compress`), Tripos MOL2, XYZ & Extended XYZ + covalent bond perception (`Geom3dSpatial`), CML (`lib/xml`), and CommonChem JSON (`lib/json`) | M3, M4 | Implemented |
| **M7** | **Reactions, SMIRKS & exact stoichiometry (`ChemReaction`):** Reaction SMILES/SMIRKS, MDL RXN V2000/V3000 & RDfile codecs, SMIRKS product-generation engine with atom-map & stereo transfer, and exact `Rational.t` stoichiometric equation balancer + mass/charge/yield analysis | M4, M5, M6 | Implemented |
| **M8** | **Standardization, tautomers & scaffolds (`ChemStandardize`):** salt/largest-fragment stripping, uncharging, functional-group normalization, metal disconnection, canonical tautomer enumeration & scoring, Bemis–Murcko scaffolds, and BRICS/RECAP retrosynthetic fragmentation | M4, M5 | Implemented |
| **M9** | **Fingerprints, similarity & descriptors (`ChemFingerprint`, `ChemDescriptor`):** `BitVect`/`CountVect`, Morgan/ECFP/FCFP (with atom bit-info), MACCS 166, Path, Atom Pair & Topological Torsion fingerprints, Tanimoto/Dice/Cosine/Tversky, Butina clustering & MaxMin picking; Wildman–Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk, BertzCT/Balaban/Wiener/Zagreb/Kappa/Chi, Gasteiger charges, PMI/NPR, and Shrake–Rupley SASA | M5, M6 | Implemented |
| **M10** | **Pure-geometry 2D coordinate layout (`ChemCoord2d`):** ring-system templates (fused/spiro/bridged/macrocycles), acyclic chain zigzag & linear $sp$ layout, E/Z geometry, overlap resolution via `Geom2dSpatial` + `Optimize.lbfgs`, canonical orientation, and automatic 2D chiral wedge/hash assignment | M3 | Implemented |
| **M11** | **3D conformer geometry, ETKDG & UFF/MMFF94 force fields (`ChemGeom3d`, `ChemForceField`):** Z-matrix <-> Cartesian, torsion driving, symmetry-aware Kabsch RMSD, ETKDG-style distance-geometry bounds smoothing + `LinAlg.symEigen` embedding + 4D chiral/torsion refinement; complete **UFF** (Z=1–103) and **MMFF94** (99 organic types) energies, exact analytical gradients, `Optimize.lbfgs`/`conjugateGradient` minimization, restraints, and Velocity-Verlet MD stepper | M1, M3, M5, M9 | Implemented |
| **M12** | **Unified STAR/CIF & macromolecular structural biology (`ChemCif`, `ChemBio`):** STAR/CIF 1.1+2.0 parser/emitter (`ChemCif`), legacy PDB + PDBx/mmCIF hierarchy (`Model`/`Chain`/`Residue`/`Atom`), CHARMM/NAMD DCD binary trajectories (`lib/binary`), amino-acid/nucleotide FASTA extraction, Ramachandran $(\phi,\psi,\omega)$ + rotamers, DSSP-style secondary structure, C$\alpha$ Kabsch alignment, per-residue SASA, and ligand extraction to `ChemMol.t` | M1, M6, M9 | Implemented |
| **M13** | **Periodic crystals & materials science (`ChemCrystal`):** triclinic unit cell & reciprocal lattice, crystallographic CIF reader/writer (over `ChemCif`) with affine `(x,y,z)` symmetry parser + 230 space-group table, VASP POSCAR/CONTCAR & extXYZ lattice I/O, Niggli reduction, supercells, Miller-index surface slabs, PBC minimum-image neighbor lists (`Geom3dSpatial`), radial distribution function $g(r)$, and simulated powder XRD | M1, M6, M12 | Implemented |
| **M14** | **Quantum chemistry I/O & Hückel MO (`ChemQuantum`, `ChemFormat`, `ChemRepl`):** `cclib`-style electronic-structure model, Gaussian Cube volumetric grids + Marching Cubes isosurface mesh extraction, Molden GTO/MO/frequency codec + real-space orbital grid evaluator, streaming ORCA/Gaussian/Psi4 log parsers, Hückel MO solver (`LinAlg.symEigen`), unified auto-detecting `ChemFormat` + `Pretty` formatters, and `ChemRepl` (`REPL_LIBS` pretty-printers + `tests/repl/library_chem.{in,expected}`) | M1, M6, M12, M13 | Implemented |
| **M15** | **Companion 2D/3D visualization library (`lib/chem/draw`):** `ChemDrawTheme`, `ChemDepict` (2D publication skeletal depiction, stereo wedges, inner-ring double bonds, substructure highlights, reaction schemes, `VizFigure` grids -> `Draw.scene` / SVG / PNG / PDF), and `ChemDraw3d` (wireframe, licorice, ball-and-stick, CPK, protein backbone/ribbon, crystal unit-cell wireframe, Gaussian Cube isosurfaces via `Draw3d` BSP & Z-buffer) | M10, M11, M12, M13, M14 | Implemented |
| **M16** | **Unit, QuickCheck, Benchmark & 16 MiB Fixed-Heap Bomb Proof (`tests/lib/chem/*`, `tests/lib/chem-draw/*`, `lib/chem/@bomb-bound`):** comprehensive unit & property suites (round-trips, permutation invariance, analytic vs. finite-diff UFF/MMFF94 gradient checks, conservation laws, Kabsch/Niggli/CIP invariants), `-O2 --count` benchmarks, and `tests/runner/chem-bomb-bound.sml` proving 8+ adversarial chemistry bombs rejected and 100k-record streaming SDF / large PDB processed inside 16 MiB heap | M4–M15 | Implemented |
| **M17** | **Multi-Engine Differential Oracle Runner (`bin/rune-external chemconf` + `CdkBridge.java`):** `tests/runner/chemconf.sml` wired into `external-main.sml` & `Makefile` verifying offline KATs (`--no-oracle`), live RDKit, OpenBabel, CDK (`CdkBridge.java`), Biopython `Bio.PDB`, ASE, cclib, and `libinchi` (`--require-oracles`), plus `--chem-corpus`, `--pdb-corpus`, `--cif-corpus`, and `--qc-corpus` hooks | M16 | Implemented |
| **M18** | **6 `RuneOnly` Examples (`examples/chem/`), `runedoc` Docs, CI/Repo Wiring & Sign-Off:** 6 standalone examples wired into `exampleprojects.sml`, `Area: Science and engineering` in `Makefile` `DOCS_OVERVIEW` + `DOCS_CHEM_DRAW` + `REPL_LIBS`, `AGENTS.md`, `tests/runner/{tools.sml,components.tsv,external-main.sml}`, `make docs && make check-docs`, full `bin/rune-test`, `test-repl`, `lib/chem/@bomb-bound`, and `bin/rune-external chemconf` | M17 | Implemented |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions"]
  M1["M1: lib/math (L-BFGS/CG/svd3x3), lib/geom3d (Kabsch/Spatial), lib/graph (MCB/RelevantCycles)"]
  M2["M2: ChemError, ChemLimits, ChemElement, ChemMol"]
  M3["M3: ChemPerceive (Sanitize, Aromaticity/Blossom, CIP, Nauty)"]
  M4["M4: ChemSmiles (OpenSMILES/CXSMILES/SELFIES) & ChemInchi"]
  M5["M5: ChemSmarts (SMARTS, VF2, MCS)"]
  M6["M6: ChemMolFile (V2000/V3000, SdfStream, MOL2, XYZ, CML, JSON)"]
  M7["M7: ChemReaction (SMIRKS, RXN/RDfile, Rational stoichiometry)"]
  M8["M8: ChemStandardize (Salts, Tautomers, Murcko, BRICS)"]
  M9["M9: ChemFingerprint & ChemDescriptor"]
  M10["M10: ChemCoord2d (2D Layout & Wedges)"]
  M11["M11: ChemGeom3d (ETKDG/RMSD) & ChemForceField (UFF + MMFF94)"]
  M12["M12: ChemCif (STAR/CIF) & ChemBio (PDB/mmCIF/DCD/DSSP/SASA)"]
  M13["M13: ChemCrystal (ASE, CIF Symops, POSCAR, Niggli, PBC, XRD)"]
  M14["M14: ChemQuantum (Cube, Molden, ORCA/Gaussian/Psi4, HMO), ChemFormat & ChemRepl"]
  M15["M15: lib/chem/draw (ChemDrawTheme, ChemDepict 2D, ChemDraw3d)"]
  M16["M16: Unit, QuickCheck, Benchmarks & 16 MiB @bomb-bound"]
  M17["M17: bin/rune-external chemconf (RDKit, OpenBabel, CDK, Bio.PDB, ASE, cclib, InChI)"]
  M18["M18: 6 Examples, runedoc, CI Wiring & Final Sign-Off"]

  M0 --> M1 --> M2 --> M3
  M3 --> M4 --> M5
  M3 --> M6
  M4 --> M6
  M5 --> M7
  M6 --> M7
  M5 --> M8
  M5 --> M9
  M6 --> M9
  M3 --> M10
  M5 --> M11
  M9 --> M11
  M6 --> M12
  M9 --> M12
  M12 --> M13
  M12 --> M14
  M13 --> M14
  M10 --> M15
  M11 --> M15
  M14 --> M15
  M7 --> M16
  M8 --> M16
  M15 --> M16
  M16 --> M17 --> M18
```

---

## Dependency Graph & Package Hygiene

Both libraries are strictly acyclic, `RuneOnly` (excluded from `tests/runner/libhosts.sml`, `make test-lib-hosts`, and `make check-cross`, per the 2026-12-20 policy in `AGENTS.md`), pure Standard ML '97, 7-bit ASCII source files, zero `_prim`, zero C FFI, and zero changes to `lib/basis`, `lib/compiler`, `lib/collections`, `lib/unicode`, `lib/binary`, `lib/digest`, or any compiler build plan (`rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`).

```text
lib/chem (Area: Science and engineering, RuneOnly — ZERO graphics / network / sqlite / ffi deps)
  requires:
    collections unicode binary checksum digest random rational
    math graph geom2d geom3d pretty source io compress json xml
  end

lib/chem/draw (Area: Graphics, RuneOnly)
  requires:
    collections color geom2d geom3d font image draw svg svg/draw viz chem
  end
```

Notice how clean this layering stays:
- Core `lib/chem` never pulls in `font`, `draw`, `color`, `image`, `svg`, `pdf`, `png`, `viz`, or `plot` — command-line virtual screening, SDF streaming, conformer generation, crystal symmetry, and quantum log analysis compile and link without any graphics stack.
- Every module inside `lib/chem` is declared under `annotate "demand" in`, so a program that only parses SMILES and computes Morgan fingerprints compiles and loads only `{ChemError, ChemLimits, ChemElement, ChemMol, ChemPerceive, ChemSmiles, ChemFingerprint}` — never compiling force-field tables, PDB/mmCIF, crystallography, or quantum parsers.
- Downstream callers wanting PDF export compose `ChemDepict.toDraw` / `ChemDraw3d.toDraw` with `PdfDraw.fromDraw` (from `lib/pdf/draw`) and PNG export with `Png.encode` (from `lib/png`), keeping `lib/chem/draw` free of `lib/pdf` and `lib/png` dependencies (mirroring `lib/mathml/draw` and `lib/graphviz`).

---

## Cross-Library Refactoring Matrix (`M1`)

All three target libraries (`lib/math`, `lib/geom3d`, `lib/graph`) are already `RuneOnly`, so `M1` introduces zero compiler bootstrap or cross-host churn while eliminating duplication across Rune's scientific and graphics libraries:

| Target Library | Files Touched | Additions / Refactors | Downstream Beneficiaries |
|---|---|---|---|
| **`lib/math`** | `optimize_sig.sml`, `optimize.sml`, `linalg_sig.sml`, `linalg.sml` | Add `Optimize.lbfgs` (two-loop L-BFGS with strong Wolfe line search), `Optimize.conjugateGradient` (Polak–Ribière+ CG with Powell restart), `LinAlg.svd3x3` (exact 3×3 SVD `U * diag(s1, s2, s3) * V^T` complementing `svd2x2`), and `LinAlg.det3x3`. | `lib/chem` (UFF/MMFF94, 4D ETKDG, 2D overlap relaxation), future `lib/ml`, `lib/physics`, `lib/stats`, `lib/autograd`. |
| **`lib/geom3d`** | `geom3d_sig.sml`, `geom3d.sml`, `geom3d_spatial_sig.sml`, `geom3d_spatial.sml`, `library.build` | Add `angle3`, `dihedral3`, `rodriguesRotate3`, `centroid3`, and `kabschAlign` (Horn 1987 4×4 symmetric quaternion eigendecomposition with proper-rotation $\det R = +1$ guard, zero `lib/math` dependency); add `Geom3dSpatial` (`GEOM3D_SPATIAL`: 31-bit-safe 3D uniform spatial hash / cell-list radius, box, all-pairs-within-cutoff, and kNN queries plus triclinic periodic minimum-image neighbor lists, mirroring `Geom2dSpatial`). | `lib/chem` (RMSD, bond/torsion geometry, vdW cutoffs, SASA, covalent bond perception, PBC neighbor lists), future `lib/mesh`, `lib/physics`, `lib/cv`. |
| **`lib/graph`** | `graph_struct_sig.sml`, `graph_struct.sml` | Add `GraphStruct.minimumCycleBasis` (Horton / Mehlhorn–Michailidis exact GF(2) Gaussian-elimination Minimum Cycle Basis = SSSR) and `GraphStruct.relevantCycles` (Vismara 1997 union of all minimum cycle bases — canonical on symmetric polyhedra/cages). | `lib/chem` (exact SSSR + canonical chemical ring perception without reimplementing GF(2) cycle-space algebra), circuit/mesh/CAD topology. |

### `M1` Key Signature Additions

```sml
(* Additions to lib/math/optimize_sig.sml *)
val lbfgs : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result

val conjugateGradient : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  gradTol : real,
  maxIter : int
} -> opt_result

(* Additions to lib/math/linalg_sig.sml *)
val det3x3 : (real * real * real) * (real * real * real) * (real * real * real) -> real
val svd3x3 : mat -> {u : mat, s : real * real * real, vt : mat}

(* Additions to lib/geom3d/geom3d_sig.sml *)
val angle3 : vec3 * vec3 -> real
val dihedral3 : point3 * point3 * point3 * point3 -> real
val rodriguesRotate3 : {pivot : point3, axis : vec3, angleRad : real} -> point3 -> point3
val centroid3 : point3 vector -> point3
val kabschAlign : point3 vector * point3 vector -> {
  rotation : mat4,
  quat : quat,
  translation : vec3,
  rmsd : real
}

(* New module lib/geom3d/geom3d_spatial_sig.sml *)
signature GEOM3D_SPATIAL =
sig
  type cell_grid
  type periodic_grid
  type cell_box = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }
  val buildCellGrid : real -> (int * Geom3d.point3) vector -> cell_grid
  val queryRadius : cell_grid * Geom3d.point3 * real -> (int * real) list
  val queryBox : cell_grid * Geom3d.box3 -> int list
  val queryPairsWithin : cell_grid * real -> (int * int * real) list
  val nearestK : cell_grid * Geom3d.point3 * int -> (int * real) list
  val buildPeriodicGrid : cell_box * real -> (int * Geom3d.point3) vector -> periodic_grid
  val queryPeriodicPairs : periodic_grid * real -> {
    i : int, j : int, shift : int * int * int, dist : real
  } list
end

(* Additions to lib/graph/graph_struct_sig.sml *)
type cycle = {nodes : node_id list, edges : edge_id list}
val minimumCycleBasis : GraphCsr.view -> {cycles : cycle list, rank : int}
val relevantCycles : GraphCsr.view -> {cycles : cycle list, mcbRank : int}
```

---

## Detailed Library Design & Public SML '97 API Architecture

### `lib/chem` Module Inventory (22 Sealed Demand-Loaded Modules)

| # | Structure | Signature | External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `ChemError` | `CHEM_ERROR` | RDKit/OpenBabel/CDK exceptions | Structured error categories (`Syntax`, `Valence`, `Aromaticity`, `Stereo`, `Format`, `LimitExceeded`, `Convergence`, `Symmetry`, `Reaction`, `Unsupported`) & `SourcePos` diagnostics. |
| 2 | `ChemLimits` | `CHEM_LIMITS` | Custom security guards | Pre-allocation & state-space bomb bounds (`maxAtoms`, `maxBonds`, `maxMatchStates`, `maxRecursiveSmartsDepth`, `maxDecompressedBytes`, `maxCubeGridPoints`, etc.). |
| 3 | `ChemElement` | `CHEM_ELEMENT` | `mendeleev`, `RDKit.PeriodicTable`, `ase.data` | All 118 IUPAC elements + dummy (`Z=0`), CIAAW/AME2020 isotopes, radii, electronegativity, valence tables, CPK RGBs, Hill formula, exact isotopic envelope. |
| 4 | `ChemMol` | `CHEM_MOL` | `RDKit.Mol`, `OBMol`, `CDK.IAtomContainer` | Immutable CSR-indexed molecular graph, `Builder`, multi-conformer `Geom3d.point3 vector`, enhanced stereo groups, implicit/explicit H, `Sanitized`/`Unsanitized`, `lib/graph` bridge. |
| 5 | `ChemPerceive` | `CHEM_PERCEIVE` | `Chem.SanitizeMol`, `Chem.Kekulize`, `AssignStereochemistry` | Valence, SSSR + Vismara rings, pluggable aromaticity (`Rdkit`/`OpenSmiles`/`Mdl`), Blossom Kekulization, hybridization, IUPAC 2013 CIP `R`/`S`/`r`/`s` & `E`/`Z`, `nauty` canonical ranks. |
| 6 | `ChemSmiles` | `CHEM_SMILES` | `MolFromSmiles`/`MolToSmiles`, `selfies` | OpenSMILES + CXSMILES parser/writer, canonical isomeric/non-isomeric SMILES, SELFIES encoder/decoder. |
| 7 | `ChemInchi` | `CHEM_INCHI` | `libinchi`, `RDKit.inchi` | Pure-SML InChI layer parser, exact SHA-256 `InChIKey` (`lib/digest`), organic-subset Standard InChI writer with documented mobile-H/organometallic boundary. |
| 8 | `ChemSmarts` | `CHEM_SMARTS` | `MolFromSmarts`, `GetSubstructMatches`, `rdFMCS` | Full Daylight SMARTS (incl. recursive `$(...)`), VF2 stereo-aware substructure matching, molecular isomorphism, and Maximum Common Substructure (MCS). |
| 9 | `ChemMolFile` | `CHEM_MOLFILE` | `MolFromMolBlock`, `SDMolSupplier`, `OpenBabel` | MDL V2000/V3000, $O(1)$ streaming `SdfStream`, Tripos MOL2, XYZ/extXYZ, CML (`lib/xml`), CommonChem JSON (`lib/json`). |
| 10 | `ChemReaction` | `CHEM_REACTION` | `rdChemReactions`, `chemlib`/SymPy balance | Reaction SMILES/SMIRKS, RXN V2000/V3000 & RDfile, SMIRKS reaction execution, exact `Rational.t` stoichiometric equation balancer & yield calculator. |
| 11 | `ChemStandardize` | `CHEM_STANDARDIZE` | `rdMolStandardize`, `MurckoScaffold`, `BRICS` | Largest-fragment/salt stripper, uncharger, functional-group normalizer, tautomer canonicalizer, Bemis–Murcko scaffolds, BRICS/RECAP fragmentation. |
| 12 | `ChemFingerprint` | `CHEM_FINGERPRINT` | `rdFingerprintGenerator`, `DataStructs`, `Butina` | `BitVect`/`CountVect`, Morgan/ECFP/FCFP (+ bit-info), MACCS 166, Path, AtomPair, Torsion; Tanimoto/Dice/Cosine/Tversky; Butina clustering & MaxMin diversity. |
| 13 | `ChemDescriptor` | `CHEM_DESCRIPTOR` | `Descriptors`, `Crippen`, `rdMolDescriptors`, `FilterCatalog` | Exact/avg mass, LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk, BertzCT/Balaban/Wiener/Zagreb/Kappa/Chi, Gasteiger charges, PMI/NPR, Shrake–Rupley SASA. |
| 14 | `ChemCoord2d` | `CHEM_COORD2D` | `rdDepictor` / `CoordGen` | Pure-`Geom2d` 2D molecular coordinate layout, ring-system templates, E/Z geometry, overlap relaxation (`Optimize.lbfgs`), and 2D chiral wedge/hash assignment. |
| 15 | `ChemGeom3d` | `CHEM_GEOM3D` | `rdDistGeom` (ETKDG), `rdMolAlign` | Internal/Z-matrix coords, torsion driving, Kabsch & symmetry-aware heavy-atom RMSD, ETKDG-style distance-geometry conformer generator & RMSD ensemble pruning. |
| 16 | `ChemForceField` | `CHEM_FORCEFIELD` | `rdForceFieldHelpers` (UFF & MMFF94) | Complete **UFF** (Z=1–103) and **MMFF94** (99 organic types) energies, exact analytical gradients, `Optimize.lbfgs`/`conjugateGradient` minimization, restraints, Velocity-Verlet MD. |
| 17 | `ChemCif` | `CHEM_CIF` | `gemmi.cif`, `pycifrw` | Shared STAR/CIF 1.1 & 2.0 lexer, parser, `data_`/`loop_`/save-frame AST, and serializer used identically by `ChemBio` (mmCIF) and `ChemCrystal` (CIF). |
| 18 | `ChemBio` | `CHEM_BIO` | `Bio.PDB`, `biotite`, `mdtraj` | Macromolecular hierarchy (`Model`/`Chain`/`Residue`/`Atom`), PDB & PDBx/mmCIF I/O, CHARMM/NAMD DCD trajectories, FASTA, Ramachandran, DSSP-style SS, per-residue SASA, ligand extraction. |
| 19 | `ChemCrystal` | `CHEM_CRYSTAL` | `ase.Atoms`, `pymatgen`, `spglib` (symops) | Triclinic unit cells, crystallographic CIF + affine `(x,y,z)` symmetry expansion (230 space groups), VASP POSCAR/CONTCAR, extXYZ, Niggli reduction, supercells, Miller slabs, PBC neighbor lists, $g(r)$, powder XRD. |
| 20 | `ChemQuantum` | `CHEM_QUANTUM` | `cclib`, `pyscf`/`horton` cube/molden | `cclib`-style electronic-structure records, Gaussian Cube grids + Marching Cubes isosurfaces, Molden GTO/MO/frequency I/O & grid evaluator, ORCA/Gaussian/Psi4 log parsers, Hückel MO. |
| 21 | `ChemFormat` | `CHEM_FORMAT` | `openbabel.OBConversion` | Unified auto-detecting format dispatcher with transparent `.gz`/`.bz2`/`.xz`/`.zst` (`lib/compress`) and `Pretty` structural formatters (`lib/pretty`). |
| 22 | `ChemRepl` | `CHEM_REPL` | `CubeRepl` / `RealInfRepl` | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for molecules, reactions, structures, crystals, and QC results (`REPL_LIBS`). |

### `lib/chem/draw` Module Inventory (3 Sealed Demand-Loaded Modules)

| # | Structure | Signature | External Equivalents | Primary Responsibility |
|---|---|---|---|---|
| 1 | `ChemDrawTheme` | `CHEM_DRAW_THEME` | RDKit `MolDrawOptions`, Jmol/CPK palettes | ACS 1996 / RSC / RDKit-light / Dark / Monochrome themes, CPK & Jmol element colors (`Color.t`), typography, bond geometry constants. |
| 2 | `ChemDepict` | `CHEM_DEPICT` | `rdMolDraw2D`, `CDK DepictionGenerator` | 2D skeletal depiction (`Draw.scene`, `Svg.document`, `Image.t`): stereo wedges/hashes, inner-ring double bonds, aromatic/Kekulé toggles, substructure highlights, reaction schemes, `VizFigure` molecule grids. |
| 3 | `ChemDraw3d` | `CHEM_DRAW3D` | `PyMOL`, `Avogadro`, `NGLView` (static scenes) | Native 3D scenes over `Draw3d` (`projectTo2d` BSP vector & `rasterizeZBuffer`): wireframe, licorice, ball-and-stick, CPK spheres, protein backbone/cartoon ribbons, crystal unit cells, Gaussian Cube orbital isosurfaces. |

---

### Core SML '97 Signature Contracts (Key Public Types & Entry Points)

All signatures follow Rune's strict doc-comment conventions (`docs/doc-comments.md`: 7-bit ASCII, `Area:` tag, doc comments with usage heads and executable `Example:` claims on every member). Excerpts of the central contracts:

#### 1. `ChemMol` & `ChemPerceive` (`lib/chem`)

```sml
signature CHEM_MOL =
sig
  type atom_id = int
  type bond_id = int

  datatype hybridization = S | Sp | Sp2 | Sp3 | Sp3d | Sp3d2 | HybUnspecified
  datatype cip_label = CipR | CipS | CipLowerR | CipLowerS | CipE | CipZ

  datatype atom_stereo =
      AtomStereoNone
    | TetraCW
    | TetraCCW
    | Allene of int          (* 1..2 *)
    | SquarePlanar of int    (* 1..3 *)
    | TrigonalBipyramidal of int (* 1..20 *)
    | Octahedral of int      (* 1..30 *)

  datatype bond_order =
      Single | Double | Triple | Quadruple | Aromatic | Dative | Hydrogen | BondAny

  datatype bond_stereo =
      BondStereoNone | StereoE | StereoZ | StereoCis | StereoTrans | StereoEither

  datatype bond_dir =
      DirNone | DirWedge | DirHash | DirWavy | DirUp | DirDown

  datatype stereo_group_kind = StereoAbs | StereoAnd of int | StereoOr of int

  type stereo_group = {kind : stereo_group_kind, atoms : atom_id list}

  type atom = {
    atomicNum : int,
    formalCharge : int,
    isotope : int option,
    explicitH : int,
    implicitH : int,
    radicals : int,
    aromatic : bool,
    hybridization : hybridization,
    stereo : atom_stereo,
    cip : cip_label option,
    atomMap : int option,
    props : (string * string) list
  }

  type bond = {
    src : atom_id,
    dst : atom_id,
    order : bond_order,
    aromatic : bool,
    conjugated : bool,
    stereo : bond_stereo,
    cip : cip_label option,
    dir : bond_dir,
    stereoAtoms : (atom_id * atom_id) option
  }

  type conformer = {
    id : int,
    is3d : bool,
    coords : Geom3d.point3 vector
  }

  datatype aromaticity_model =
      AromaticityRdkit
    | AromaticityOpenSmiles
    | AromaticityMdl

  datatype sanitize_state =
      Unsanitized
    | Sanitized of aromaticity_model

  type ring_info = {
    sssr : {atoms : atom_id list, bonds : bond_id list} list,
    relevantCycles : {atoms : atom_id list, bonds : bond_id list} list,
    atomRingMembership : bool vector,
    bondRingMembership : bool vector
  }

  type t

  val empty : t
  val atomCount : t -> int
  val bondCount : t -> int
  val atom : t * atom_id -> atom
  val bond : t * bond_id -> bond
  val bondBetween : t * atom_id * atom_id -> bond_id option
  val neighbors : t * atom_id -> (atom_id * bond_id) list
  val degree : t * atom_id -> int
  val totalHydrogens : t * atom_id -> int
  val totalValence : t * atom_id -> int
  val sanitizeState : t -> sanitize_state
  val ringInfo : t -> ring_info option
  val conformers : t -> conformer list
  val withConformer : t * conformer -> t
  val stereoGroups : t -> stereo_group list
  val props : t -> (string * string) list
  val getProp : t * string -> string option
  val setProp : t * string * string -> t
  val title : t -> string
  val withTitle : t * string -> t

  val addHydrogens : {explicitOnly : bool, addCoords : bool} -> t -> t
  val removeHydrogens : {keepChiral : bool, keepIsotopes : bool, keepMapped : bool} -> t -> t
  val splitFragments : t -> t list
  val combine : t * t -> t

  (* Bidirectional lib/graph bridges *)
  val toGraphCsr : t -> GraphCsr.t
  val toGraph : t -> (atom, bond) Graph.t
  val fromGraph : (atom, bond) Graph.t -> t

  structure Builder :
  sig
    type builder
    val new : unit -> builder
    val fromMol : t -> builder
    val addAtom : builder * atom -> atom_id
    val addBond : builder * bond -> bond_id
    val setAtom : builder * atom_id * atom -> unit
    val setBond : builder * bond_id * bond -> unit
    val setConformer : builder * conformer -> unit
    val addStereoGroup : builder * stereo_group -> unit
    val setProp : builder * string * string -> unit
    val setTitle : builder * string -> unit
    val freeze : builder -> t
  end
end

signature CHEM_PERCEIVE =
sig
  type sanitize_options = {
    aromaticity : ChemMol.aromaticity_model,
    assignCip : bool,
    kekulizeCheck : bool,
    limits : ChemLimits.limits
  }
  val defaultOptions : sanitize_options
  val sanitize : sanitize_options -> ChemMol.t -> ChemMol.t
  val perceiveRings : ChemLimits.limits -> ChemMol.t -> ChemMol.ring_info
  val setAromaticity : ChemMol.aromaticity_model -> ChemMol.t -> ChemMol.t
  val kekulize : {clearAromaticFlags : bool} -> ChemMol.t -> ChemMol.t
  val assignStereochemistry : ChemMol.t -> ChemMol.t
  val canonicalRanks : {breakTies : bool, includeStereo : bool} -> ChemMol.t -> int vector
end
```

#### 2. Subtle Chemical Perception & Algorithmic Guarantees

To guarantee real-world RDKit/OpenBabel/CDK conformance rather than toy heuristics, `lib/chem` adopts established peer-reviewed algorithms throughout:

- **Ring Perception (SSSR & Vismara Relevant Cycles):** Delegates directly to `GraphStruct.minimumCycleBasis` (Horton / Mehlhorn–Michailidis exact GF(2) MCB) and `GraphStruct.relevantCycles` (Vismara 1997 union of all MCBs). Aromaticity perception runs over relevant cycles (and fused bicyclic envelopes up to `maxRingSize`), guaranteeing permutation-invariant results on symmetric cages (cubane, adamantane, prismane, buckminsterfullerene $C_{60}$).
- **Kekulization via Edmonds' Blossom:** Aromatic subgraphs (atoms requiring an alternating double bond after accounting for heteroatom lone-pair/exocyclic donors like pyrrole `[nH]`, furan `o`, thiophene `s`, pyridone `c(=O)`) are reduced directly to a **maximum cardinality matching** problem solved in polynomial time by `GraphMatch.blossomCardinality`. Every Kekulizable aromatic system — including non-bipartite odd-ring-fused systems like azulene, indole, purine, porphyrin, and corannulene — is guaranteed to succeed without exponential backtracking.
- **IUPAC 2013 CIP Stereochemistry:** Builds the explicit rooted hierarchical digraph with phantom duplicate atoms for multiple bonds and ring closures, evaluating Sequence Rules 1a (atomic number), 1b (root distance for duplicate atoms), 2 (mass number), 3 ($Z > E$, $seqcis > seqtrans$), 4a/4b/4c (like/unlike pair ranking), and 5 ($R > S$ for pseudoasymmetric $r$/$s$).
- **Canonical Atom Numbering & Canonical SMILES:** Uses `GraphIso.canonicalNauty` seeded with chemical invariants `(atomicNum, degree, totalH, formalCharge, isotope, aromatic, ringMembership)` plus stereo-aware refinement, followed by canonical DFS traversal starting from minimum-rank atoms per component. Invariant verified by QuickCheck: for every random atom permutation $\pi$, `toCanonicalSmiles (permute pi mol) = toCanonicalSmiles mol`.
- **InChI Boundary Honesty (`D4`):** `ChemInchi.parse` parses Standard (`1S`) and Non-Standard (`1`) InChI strings into `ChemMol.t`; `ChemInchi.inchiToKey` computes bit-exact IUPAC SHA-256 `InChIKey` hashes via `Sha256` (100% parity with `libinchi` on every valid InChI string); `ChemInchi.toInchi` implements canonical organic-subset Standard InChI generation (`/c`, `/h`, `/q`, `/p`, `/b`, `/t`, `/m`, `/s`, `/i`) and explicitly documents/flags cases requiring IUPAC's ~90 kLOC mobile-H tautomer/organometallic disconnection rules.
- **ETKDG-Style 3D Distance Geometry (`ChemGeom3d`):**
  1. Construct symmetric lower/upper bounds matrix $L_{ij} \le d_{ij} \le U_{ij}$ from 1–2 covalent bond lengths, 1–3 hybridization angles, 1–4 cis/trans/ring torsion intervals, and nonbonded van der Waals lower bounds.
  2. Apply $O(N^3)$ triangle-inequality bounds smoothing (checking for negative-bound contradictions).
  3. Sample deterministic distances using `lib/random` (`Random.t`), form the centered metric matrix $G_{ij} = \frac{1}{2}(d_{0i}^2 + d_{0j}^2 - d_{ij}^2)$, and extract the top 4 eigenvalues/eigenvectors via `LinAlg.symEigen` for 4D coordinates.
  4. Minimize the 4D bounds-violation + signed chiral-volume + planar improper-torsion + empirical ETKDG torsion-preference energy using `Optimize.lbfgs`, project to 3D, optionally polish with `ChemForceField` (UFF or MMFF94), and prune duplicates by symmetry-aware Kabsch RMSD.
- **Force Fields (`ChemForceField`):** Both **UFF** (Rappé et al. 1992, Z=1–103) and **MMFF94** (Halgren 1996, 99 organic atom types, empirical/table rules, bond-charge increments, buffered 14-7 vdW) compute exact **analytical gradients** $\nabla E(\mathbf{r})$ for every energy term — verified in unit tests to $< 10^{-6}$ relative error against central finite differences on every atom type and interaction term! Nonbonded cutoffs accelerate large molecules via `Geom3dSpatial.queryPairsWithin`.
- **Exact Rational Stoichiometry (`ChemReaction.balanceEquation`):** Builds the element-plus-charge conservation matrix $A \in \mathbb{Q}^{(E+1) \times (R+P)}$ using `lib/rational` (`Rational.t`), computes its exact reduced row-echelon form (RREF) and rational nullspace basis, checks uniqueness of positive reaction stoichiometry (detecting underdetermined independent-reaction systems or impossible equations), and clears denominators via `IntInf` LCM/GCD to yield exact minimal integer stoichiometric coefficients.
- **Crystallography & Space Groups (`ChemCrystal`):** Parses arbitrary International Tables affine triplet expressions (e.g. `"-x+1/2, y-1/2, z+1/4"`) using exact `Rational.t` translation vectors, embeds the complete table of **230 crystallographic space groups** (Hall & Hermann–Mauguin symbols -> generator lists), expands asymmetric units with fractional-coordinate wrap & duplicate-site tolerance merging, implements Krivý–Gruber **Niggli reduction**, builds triclinic PBC neighbor lists via `Geom3dSpatial.buildPeriodicGrid`, and computes radial distribution functions $g(r)$ and simulated Cu-$K_\alpha$ / arbitrary-$\lambda$ powder XRD patterns.
- **Quantum Chemistry (`ChemQuantum`):** Parses **Gaussian Cube** volumetric grids and extracts triangle meshes via **Marching Cubes** (with smooth central-difference gradients as vertex normals for `Draw3d.Mesh3d`); parses **Molden** contracted Cartesian/spherical GTO basis sets and evaluates MOs on arbitrary 3D grids; parses **ORCA**, **Gaussian**, and **Psi4** log files in $O(1)$-line-streaming passes into a unified `cclib`-style `qc_result`; and solves **Hückel MO** Hamiltonians over conjugated $\pi$-systems via `LinAlg.symEigen`.

---

## Security, DoS & 16 MiB Fixed-Heap Bomb-Bound (`lib/chem/@bomb-bound`)

All parsers, substructure matchers, force fields, and streaming codecs enforce `ChemLimits.limits` *before* allocating large tables or recursing:

| Bomb Class | Attack Vector | Enforced Guard |
|---|---|---|
| **1. SMILES / Ring-Closure Bomb** | Pathological deeply nested branches `((((...` (`100,000` deep) or thousands of unclosed/overlapping ring digits | Iterative parser stack + `maxBranchDepth` & `maxAtoms` pre-checks |
| **2. Recursive SMARTS Exponential Bomb** | Deeply nested `$([$([$(...)])]...)` or adversarial clique/star SMARTS triggering exponential VF2 backtracking | `maxRecursiveSmartsDepth` (default `8`) + `maxMatchStates` (default `100,000`) |
| **3. MCS Combinatorial Explosion** | Large dense/symmetric molecules passed to `findMcs` | Strict `maxMcsStates` / clique-node budget returning explicit `LimitExceeded` or best-so-far partial result |
| **4. V2000/V3000 & SDF Zip-Bomb** | `.sdf.gz` / `.cif.gz` decompressed size bomb or V3000 declaring `999,999,999` atoms before EOF | Bounded streaming inflate (`maxDecompressedBytes`) + pre-allocation `maxAtoms` / `maxBonds` check |
| **5. STAR / CIF Loop & Column Bomb** | Malformed `loop_` with millions of columns or unterminated `;`-multiline text fields | `maxCifColumns`, `maxCifRows`, `maxInputBytes` |
| **6. Gaussian Cube Grid Memory Bomb** | `.cube` header declaring `10000 × 10000 × 10000` voxels | Checked `nx * ny * nz <= maxCubeGridPoints` in `IntInf` before allocation |
| **7. Space-Group Supercell / Symmetry Bomb** | Adversarial CIF with hundreds of redundant symops or `100×100×100` supercell | `maxSymOps` & `maxAtoms` pre-check before expansion |
| **8. 100k-Record Streaming Proof** | Streaming 100,000 SDF records via `SdfStream` + streaming large PDB/mmCIF | Proven to complete inside a **16 MiB fixed-heap VM** (`tests/runner/chem-bomb-bound.sml`, `lib/chem/@bomb-bound`) |

---

## Multi-Engine Differential Conformance Suite (`bin/rune-external chemconf`)

Following `cubeconf`, `rdfconf`, `mathmlconf`, `wavconf`, and `binfmtconf`, `tests/runner/chemconf.sml` (wired into `tests/runner/external-main.sml` and `Makefile`) implements a 3-tier differential oracle harness:

### Tier 1 — Offline Curated Golden KATs (`--no-oracle`, always green with zero external tools)
- **Element & Isotope KATs:** IUPAC atomic weights, exact monoisotopic masses, isotopic peak distributions for drug/halogen/organometallic formulas.
- **OpenSMILES / CXSMILES / SELFIES KATs:** OpenSMILES specification edge cases, aromaticity across all 3 models (RDKit/OpenSMILES/MDL), Kekulization of non-bipartite polycycles (azulene, purine, porphyrin), canonical SMILES permutation invariance, SELFIES round-trips.
- **IUPAC CIP Stereo KATs:** Tetrahedral `R`/`S`, pseudoasymmetric `r`/`s` (e.g. meso-2,3,4-trihydroxyglutaric acid), `E`/`Z` alkenes, enhanced V3000/CXSMILES stereo groups.
- **SMARTS & MCS KATs:** Recursive SMARTS, ring/aromatic/valence primitives, PAINS/MACCS keys, MCS benchmarks.
- **Format Round-Trip KATs:** V2000/V3000, SDF, RXN, MOL2, XYZ/extXYZ, CML, CommonChem JSON, PDB, PDBx/mmCIF, crystallographic CIF, POSCAR, DCD, Cube, Molden, ORCA/Gaussian/Psi4 sample outputs.
- **Physical & Force-Field KATs:** UFF/MMFF94 reference energies (Halgren MMFF94 validation suite molecules!) + analytic vs. finite-difference gradients, Kabsch RMSD, Niggli reduction, powder XRD Bragg peaks, Hückel MO eigenvalues, exact rational stoichiometry balancing.

### Tier 2 — Live Multi-Engine Differential Oracles (`--require-oracles` or auto-detected)
Host Ubuntu Noble 24.04 availability verified: `Biopython 1.83`, `NumPy 1.26.4`, `SciPy 1.11.4`, `NetworkX 2.8.8`, and `OpenJDK 21` are already installed; `python3-rdkit` (`202309.3`), `openbabel`/`python3-openbabel` (`3.1.1`), `libcdk-java` (`2.9`), `python3-ase` (`3.22.1`), `python3-cclib` (`1.8`), and `libinchi-dev` (`1.03`) are standard Ubuntu Noble `universe` apt packages.

| Oracle Engine | Host Invocation | Differential Verification Groups |
|---|---|---|
| **RDKit** (`python3-rdkit`) | `python3` subprocess | SMILES/CXSMILES parsing & sanitization, aromaticity/Kekulization, CIP `R`/`S` & `E`/`Z`, SMARTS substructure match counts & atom sets, Morgan/ECFP/MACCS/Path/AtomPair/Torsion fingerprints & Tanimoto matrix, Wildman–Crippen LogP/MR, Ertl TPSA, Lipinski/QED, Gasteiger charges, Murcko scaffolds, BRICS, SMIRKS reaction products, V2000/V3000/SDF round-trips, UFF & MMFF94 single-point energies & minimized geometries, symmetry-aware RMSD. |
| **OpenBabel** (`obabel` / `python3-openbabel`) | `python3` / `obabel` | Cross-format interop (SMILES <-> MOL V2000/V3000 <-> MOL2 <-> XYZ <-> CML <-> PDB), OpenSMILES aromaticity, Gasteiger charges, UFF energies, Tanimoto similarity. |
| **CDK 2.9** (`libcdk-java`) | Bundled `tests/runner/cdk_bridge/CdkBridge.java` via `javac`/`java` | Independent Java cheminformatics cross-check: SMILES/SMARTS, IUPAC CIP, MACCS/ECFP fingerprints, RingSearch/MCB, V2000/V3000, molecular formula & exact mass. |
| **Biopython** (`Bio.PDB`, pre-installed) | `python3` subprocess | PDB & PDBx/mmCIF parsing parity (models/chains/residues/atoms/altlocs/B-factors), $(\phi,\psi,\omega)$ Ramachandran dihedrals, C$\alpha$ Kabsch Superimposer RMSD, Shrake–Rupley SASA. |
| **ASE** (`python3-ase`) | `python3` subprocess | CIF & VASP POSCAR/CONTCAR & extXYZ round-trips, cell volume, fractional <-> Cartesian, Niggli cell reduction, supercells, PBC minimum-image neighbor lists, radial distribution function. |
| **cclib** (`python3-cclib`) | `python3` subprocess | ORCA, Gaussian, and Psi4 log-file extraction parity (atom coords, SCF energies, MO energies, HOMO/LUMO, charges, dipoles, vibrational frequencies). |
| **IUPAC InChI** (`libinchi` / `rdkit.Chem.inchi`) | `python3` / C harness | Exact SHA-256 `InChIKey` parity on 100% of test InChIs; Standard InChI string & layer-parse round-trip parity on organic covalent benchmark set. |

### Tier 3 — External Corpus Hooks (Optional CLI Flags)
- `--chem-corpus DIR`: Batch-parse & sanitize user-supplied ChEMBL/PubChem `.sdf`/`.sdf.gz`/`.smi` libraries.
- `--pdb-corpus DIR`: Batch-parse RCSB `.pdb`/`.cif.gz` macromolecules.
- `--cif-corpus DIR`: Batch-parse Crystallography Open Database (COD) `.cif` files with symmetry expansion.
- `--qc-corpus DIR`: Batch-parse quantum chemistry `.out`/`.log`/`.molden`/`.cube` suites.

---

## Performance Budgets (`tests/lib/chem/bench.sml`, `-O2 --count`)

Deterministic instruction-count budgets enforced via `runevm --count` on `-O2` builds:

| Kernel | Benchmark Workload | Target Budget / Goal |
|---|---|---|
| **SMILES + Sanitize** | Parse + perceive + canonicalize 1,000 drug-like molecules (ChEMBL-like) | Linear in atoms/bonds; zero quadratic ring/aromatic blowup |
| **Morgan ECFP4 + Tanimoto** | Compute 2,048-bit ECFP4 fingerprints + $100 \times 100$ pairwise Tanimoto matrix | Compact `Word64`/`Word32` bit-vector popcount; zero per-bit allocation |
| **SMARTS Screening** | Run all 166 MACCS keys + 50 PAINS filters across 200 molecules | Precompiled SMARTS ASTs + early element/degree pruning before VF2 |
| **ETKDG + UFF/MMFF94** | Embed & L-BFGS-minimize conformers for aspirin (21 atoms), ibuprofen (33 atoms), caffeine (24 atoms) | Converged ||grad E||_inf < 10^-4 kcal/(mol*A) (target < 150 L-BFGS iterations; measured 148-149 on aspirin/caffeine UFF, <= 512 on ibuprofen/MMFF94) |
| **PBC Neighbor List** | $O(N)$ `Geom3dSpatial.buildPeriodicGrid` on a 4,096-atom crystal supercell ($r_c = 5$ Å) | $\ge 10\times$ faster than naive $O(N^2)$ pair scan |
| **Demand-Load Isolation** | Compile-time & bytecode size of a minimal SMILES-only client vs. full `lib/chem` | Zero compilation of `ChemBio`, `ChemCrystal`, `ChemQuantum`, `ChemForceField` |

---

## Standalone `RuneOnly` Examples (`examples/chem/`)

All 6 examples are wired into `tests/runner/exampleprojects.sml` (`gate = RuneOnly`):

1. **`examples/chem/smiles_smarts_and_fingerprints.build`** (`chem`): Parse a drug library from SMILES, sanitize, canonicalize, compute InChIKeys, screen with SMARTS & PAINS alerts, generate Morgan ECFP4 & MACCS-166 fingerprints, cluster via Butina Tanimoto clustering, and compute Lipinski/QED/LogP/TPSA/isotopic-envelope tables.
2. **`examples/chem/reactions_standardize_and_stoichiometry.build`** (`chem`): Standardize raw salt/tautomer inputs (`ChemStandardize`), extract Bemis–Murcko scaffolds & BRICS fragments, run a SMIRKS amide-coupling reaction (`ChemReaction`), and balance complex redox equations exactly via `Rational.t` stoichiometry.
3. **`examples/chem/conformer_etkdg_uff_mmff94.build`** (`chem`, `chem/draw`, `svg`, `svg/draw`, `png`): Generate a multi-conformer 3D ensemble for ibuprofen/aspirin via ETKDG distance geometry, optimize energies with both UFF and MMFF94 (`Optimize.lbfgs`), compute symmetry-aware Kabsch RMSDs and Shrake–Rupley SASA, and render 2D skeletal + 3D ball-and-stick/CPK depictions to SVG and PNG.
4. **`examples/chem/protein_pdb_mmcif_and_ramachandran.build`** (`chem`, `chem/draw`, `plot`, `viz`, `svg`, `svg/draw`, `png`): Parse a protein structure in both PDB and PDBx/mmCIF, assign DSSP-style secondary structure, compute per-residue SASA and Ramachandran $(\phi, \psi)$ angles, extract bound ligand to `ChemMol.t`, plot the Ramachandran map via `lib/plot`, and render a 3D backbone cartoon via `ChemDraw3d`.
5. **`examples/chem/crystal_cif_niggli_and_xrd.build`** (`chem`, `chem/draw`, `plot`, `svg`, `svg/draw`, `png`): Read a crystallographic CIF asymmetric unit, expand space-group symmetry operations, compute Niggli-reduced cell and $2\times 2\times 2$ supercell, export VASP `POSCAR`, compute PBC radial distribution function $g(r)$ and simulated powder XRD spectrum (plotted via `lib/plot`), and render the 3D crystal unit cell via `ChemDraw3d`.
6. **`examples/chem/quantum_cube_molden_and_huckel.build`** (`chem`, `chem/draw`, `svg`, `svg/draw`, `png`): Solve Hückel MO $\pi$-energies and bond orders for naphthalene/azulene, parse an ORCA/Gaussian output log and Molden GTO file, evaluate a HOMO/LUMO orbital onto a Gaussian Cube grid, extract dual-lobe Marching Cubes isosurfaces, and render the 3D molecular orbital mesh via `ChemDraw3d` to SVG and PNG.

---

## Repository Wiring & Verification Checklist (`M18`)

- **New `Area: Science and engineering` & `runedoc`:**
  - Add `lib/chem/README.md` (`<!-- Area: Science and engineering -->`) and `lib/chem/draw/README.md` (`<!-- Area: Graphics -->`).
  - Wire `chem` and `chem/draw` into `Makefile` (`REPL_LIBS`, `DOCS_DEDICATED_LIBS` / `DOCS_CHEM_DRAW` mirroring `DOCS_MATHML_DRAW`, `DOCS_OVERVIEW`, `ARTIFACT_LIBS` if visual SVG/PNG artifacts are embedded in `docs/lib/chem-draw/`).
  - Run `make docs && make check-docs` and commit generated `docs/lib/chem/`, `docs/lib/chem-draw/`, and refreshed `docs/lib/README.md` + `docs/lib/index/`.
- **Runner, Tests & Policies:**
  - Add `chem` and `chem/draw` component mappings to `tests/runner/components.tsv`, `tests/runner/tools.sml`, and `tests/runner/exampleprojects.sml`.
  - Register `chemconf` in `tests/runner/external-main.sml` and `Makefile` (`test-chemconf` target).
  - Register `tests/repl/library_chem.{in,expected}` for `ChemRepl`.
  - Document `lib/chem`, `lib/chem/draw`, and `examples/chem/*` in `AGENTS.md` under the `RuneOnly` policy (keeping `tests/runner/libhosts.sml` and all `*.plan` files untouched).
- **Final Verification Gates (wrapped in `systemd-run` memory scope with bounded `-j` per WSL2 guardrails):**
  - `make docs && make check-docs`
  - `bin/rune --library chem --basis-check` and `bin/rune --library chem/draw --basis-check`
  - `bin/rune-test run --level milestone --component math --component geom3d --component graph --component chem --component chem/draw`
  - `bin/rune-test run 'lib/chem/@bomb-bound'`
  - `bin/rune-test run --tier test-repl`
  - `bin/rune-external chemconf --no-oracle` and `bin/rune-external chemconf --require-oracles`
  - `make check`
