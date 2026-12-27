# Chemistry and Molecular Modeling

Pure Standard ML '97 cheminformatics, molecular modeling, crystallography, and
quantum chemistry core stack providing periodic-table and isotopic
calculations, immutable CSR molecular graphs, chemical perception
(SSSR/relevant rings, pluggable aromaticity, Edmonds' Blossom Kekulization, IUPAC
2013 CIP stereochemistry, and `nauty` canonical ranking), substructure/MCS
search, reactions and exact rational stoichiometry via `RatMat`, standardization,
fingerprints, descriptors, 2D layout, ETKDG 3D conformers, bond perception, UFF
and MMFF94 force fields, periodic crystal geometry, and quantum/MO/isosurface
algorithms over `MeshImplicit` and CODATA 2022 `PhysConst`.

File formats, line notations (SMILES/InChI), macromolecular I/O (PDB/mmCIF/DCD),
CIF/POSCAR/Cube/Molden/QC log parsers, unified format dispatch, and REPL
pretty-printing live in companion library `chem/io`; 2D/3D molecular depiction
lives in `chem/draw`.

\#\# Modules

- [`ChemError`](str/ChemError.md), [`ChemLimits`](str/ChemLimits.md) \-- structured error categories with `SourcePos` diagnostics and validated pre-allocation/search resource bounds.
- [`ChemElement`](str/ChemElement.md) \-- IUPAC elements Z=0..118, CIAAW/AME2020 isotopes, radii, electronegativities, CPK colors, Hill formulas, and isotopic envelopes.
- [`ChemMol`](str/ChemMol.md) \-- immutable CSR molecular graph representation, `Builder`, conformers, enhanced stereo groups, hydrogen handling, and `lib/graph` bridges.
- [`ChemPerceive`](str/ChemPerceive.md) \-- ring perception (SSSR and Vismara relevant cycles), pluggable aromaticity, Edmonds' Blossom Kekulization, sanitization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical ranking.
- [`ChemSmarts`](str/ChemSmarts.md) \-- Daylight SMARTS compiler (including recursive SMARTS), VF2 stereo-aware substructure matching, isomorphism, and state-bounded MCS.
- [`ChemReaction`](str/ChemReaction.md) \-- reaction templates, SMIRKS execution, atom-mapping checks, and exact `Rational.t` stoichiometric equation balancing via `RatMat`.
- [`ChemStandardize`](str/ChemStandardize.md) \-- salt/largest-fragment stripping, uncharging, functional-group normalization, tautomer canonicalization, Murcko scaffolds, and BRICS/RECAP fragmentation.
- [`ChemFingerprint`](str/ChemFingerprint.md), [`ChemDescriptor`](str/ChemDescriptor.md) \-- Morgan/ECFP/FCFP, MACCS-166, Path/AtomPair/Torsion fingerprints, Butina/MaxMin, Crippen LogP/MR, Ertl TPSA, QED, PAINS, Gasteiger charges, and Shrake-Rupley SASA.
- [`ChemCoord2d`](str/ChemCoord2d.md) \-- pure-geometry 2D molecular coordinate layout, ring templates, overlap relaxation, and chiral wedge/hash assignment.
- [`ChemGeom3d`](str/ChemGeom3d.md), [`ChemForceField`](str/ChemForceField.md) \-- Z-matrix coordinates, Kabsch/symmetry RMSD, distance-based bond perception, ETKDG conformer generation, and full UFF + MMFF94 force fields with analytic gradients, L-BFGS minimization, and MD.
- [`ChemCrystal`](str/ChemCrystal.md) \-- triclinic unit cells, 230 space groups, Niggli reduction, supercells, slabs, PBC neighbor lists, RDF, and powder XRD.
- [`ChemQuantum`](str/ChemQuantum.md) \-- CODATA 2022 quantum constants (`PhysConst`), triclinic Gaussian Cube Marching Cubes via `MeshImplicit`, GTO evaluation, and Huckel MO.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`CHEM_COORD2D`](sig/CHEM_COORD2D.md) | Pure-geometry 2D molecular coordinate layout, ring-template and spring placement, `E`/`Z` double-bond enforcement, overlap resolution, and tetrahedral wedge/hash assignment. |
| [`CHEM_CRYSTAL`](sig/CHEM_CRYSTAL.md) | Periodic crystal structures, exact rational symmetry operations, full 230 space groups, Niggli reduction, supercells, surface slabs, PBC neighbor lists, RDF, and powder XRD. |
| [`CHEM_DESCRIPTOR`](sig/CHEM_DESCRIPTOR.md) | Molecular physicochemical, drug-likeness, structural-alert, topological, electronic, and 3D shape/surface descriptors: molecular formula, exact/average mass, Wildman-Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk alerts, Wiener/Balaban/BertzCT/Zagreb/Kappa/Chi indices, Gasteiger-Marsili PEOE charges, principal moments of inertia (PMI/NPR), and Shrake-Rupley SASA. |
| [`CHEM_ELEMENT`](sig/CHEM_ELEMENT.md) | IUPAC periodic table (Z = 0..118), CIAAW/AME2020 isotope masses and natural abundances, radii, electronegativities, CPK colors, Hill formulas, and exact polynomial-convolution isotopic envelopes. |
| [`CHEM_ERROR`](sig/CHEM_ERROR.md) | Structured cheminformatics, perception, format, symmetry, and solver error categories with `SourcePos` diagnostics. |
| [`CHEM_FINGERPRINT`](sig/CHEM_FINGERPRINT.md) | Molecular fingerprints (`bit_vect`, `count_vect`), Morgan/ECFP/FCFP circular fingerprints with atom bit-info, MACCS 166 keys, RDKit path, atom-pair, and topological-torsion fingerprints, bitwise similarity metrics, Taylor-Butina clustering, and MaxMin diversity picking. |
| [`CHEM_FORCEFIELD`](sig/CHEM_FORCEFIELD.md) | Molecular mechanics force fields (UFF for Z = 1..103 and MMFF94 for 99 organic atom types) with exact analytic gradients, geometric restraints, L-BFGS minimization, and Velocity-Verlet molecular dynamics. |
| [`CHEM_GEOM3D`](sig/CHEM_GEOM3D.md) | 3D molecular geometry measurements, dihedral driving, Z-matrix conversion, Kabsch and symmetry-aware RMSD, and ETKDG-style distance-geometry conformer generation. |
| [`CHEM_LIMITS`](sig/CHEM_LIMITS.md) | Explicit pre-allocation, parser nesting, ring-perception, and search-state bounds enforced across `lib/chem` to prevent denial-of-service bombs. |
| [`CHEM_MOL`](sig/CHEM_MOL.md) | Immutable densely-indexed molecular graph ([`ChemMol.t`](sig/CHEM_MOL.md#type-t)), mutable/functional `Builder`, conformers, enhanced stereo groups, implicit/explicit hydrogen manipulation, and bidirectional `lib/graph` bridges. |
| [`CHEM_PERCEIVE`](sig/CHEM_PERCEIVE.md) | Chemical perception, sanitization, ring detection (SSSR and Vismara relevant cycles), pluggable aromaticity models, Edmonds' Blossom Kekulization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical atom ranking. |
| [`CHEM_QUANTUM`](sig/CHEM_QUANTUM.md) | Core quantum chemistry volumetric grid evaluation, triclinic-aware Marching Cubes isosurface extraction via `MeshImplicit`, Molden GTO/MO grid evaluation, CODATA 2022 atomic-unit constants via `PhysConst`, and Huckel molecular orbital solver. |
| [`CHEM_REACTION`](sig/CHEM_REACTION.md) | Core chemical reactions, SMIRKS-template reaction execution, and exact `Rational.t` stoichiometric equation balancing via `RatMat`. |
| [`CHEM_SMARTS`](sig/CHEM_SMARTS.md) | Daylight SMARTS substructure patterns, VF2 stereo-aware substructure matching, molecular graph isomorphism, and state-bounded Maximum Common Substructure. |
| [`CHEM_STANDARDIZE`](sig/CHEM_STANDARDIZE.md) | Molecular standardization, salt stripping, uncharging, functional-group normalization, metal disconnection, tautomer enumeration and canonicalization, Bemis-Murcko scaffolds, and BRICS/RECAP fragmentation. |

---

<sub>Generated by runedoc; do not edit.</sub>
