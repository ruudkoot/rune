# Chemistry and Molecular Modeling

Pure Standard ML '97 cheminformatics, molecular modeling, structural biology,
crystallography, and quantum-chemistry I/O stack providing periodic-table and
isotopic calculations, immutable CSR molecular graphs, chemical perception
(SSSR/relevant rings, pluggable aromaticity, Edmonds' Blossom Kekulization, IUPAC
2013 CIP stereochemistry, and `nauty` canonical ranking), line notations,
substructure/MCS search, streaming file codecs, reactions and exact rational
stoichiometry, standardization, fingerprints, descriptors, 2D layout, ETKDG 3D
conformers, UFF and MMFF94 force fields, STAR/CIF, PDB/mmCIF/DCD macromolecules,
periodic crystals, quantum chemistry, and REPL pretty-printing.

\#\# Modules

- [`ChemError`](str/ChemError.md), [`ChemLimits`](str/ChemLimits.md) \-- structured error categories with `SourcePos` diagnostics and pre-allocation/search resource bounds.
- [`ChemElement`](str/ChemElement.md) \-- IUPAC elements Z=0..118, CIAAW/AME2020 isotopes, radii, electronegativities, CPK colors, Hill formulas, and isotopic envelopes.
- [`ChemMol`](str/ChemMol.md) \-- immutable CSR molecular graph representation, `Builder`, conformers, enhanced stereo groups, hydrogen handling, and `lib/graph` bridges.
- [`ChemPerceive`](str/ChemPerceive.md) \-- ring perception (SSSR and Vismara relevant cycles), pluggable aromaticity, Edmonds' Blossom Kekulization, sanitization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical ranking.
- [`ChemSmiles`](str/ChemSmiles.md), [`ChemInchi`](str/ChemInchi.md) \-- OpenSMILES/CXSMILES, canonical isomeric SMILES, SELFIES, InChI layer parser, SHA-256 `InChIKey`, and organic-subset Standard InChI writer.
- [`ChemSmarts`](str/ChemSmarts.md) \-- Daylight SMARTS compiler (including recursive SMARTS), VF2 stereo-aware substructure matching, isomorphism, and state-bounded MCS.
- [`ChemMolFile`](str/ChemMolFile.md) \-- MDL V2000/V3000, O(1)-memory streaming `SdfStream`, Tripos MOL2, XYZ/extXYZ with bond perception, CML, and CommonChem JSON.
- [`ChemReaction`](str/ChemReaction.md) \-- Reaction SMILES/SMIRKS, RXN V2000/V3000, RDfile, SMIRKS reaction execution, and exact `Rational.t` stoichiometric equation balancing.
- [`ChemStandardize`](str/ChemStandardize.md) \-- salt/largest-fragment stripping, uncharging, functional-group normalization, tautomer canonicalization, Murcko scaffolds, and BRICS/RECAP fragmentation.
- [`ChemFingerprint`](str/ChemFingerprint.md), [`ChemDescriptor`](str/ChemDescriptor.md) \-- Morgan/ECFP/FCFP, MACCS-166, Path/AtomPair/Torsion fingerprints, Butina/MaxMin, Crippen LogP/MR, Ertl TPSA, QED, PAINS, Gasteiger charges, and Shrake-Rupley SASA.
- [`ChemCoord2d`](str/ChemCoord2d.md) \-- pure-geometry 2D molecular coordinate layout, ring templates, overlap relaxation, and chiral wedge/hash assignment.
- [`ChemGeom3d`](str/ChemGeom3d.md), [`ChemForceField`](str/ChemForceField.md) \-- Z-matrix coordinates, Kabsch/symmetry RMSD, ETKDG conformer generation, and full UFF + MMFF94 force fields with analytic gradients, L-BFGS minimization, and MD.
- [`ChemCif`](str/ChemCif.md), [`ChemBio`](str/ChemBio.md) \-- shared STAR/CIF 1.1+2.0 codec, PDB/mmCIF macromolecular hierarchy, DCD trajectories, FASTA, Ramachandran, DSSP secondary structure, SASA, and ligand extraction.
- [`ChemCrystal`](str/ChemCrystal.md) \-- triclinic unit cells, crystallographic CIF with 230 space groups, POSCAR/CONTCAR, Niggli reduction, supercells, slabs, PBC neighbor lists, RDF, and powder XRD.
- [`ChemQuantum`](str/ChemQuantum.md) \-- `cclib`\-style QC logs (ORCA/Gaussian/Psi4), Gaussian Cube + Marching Cubes isosurfaces, Molden GTO evaluation, and Huckel MO.
- [`ChemFormat`](str/ChemFormat.md), [`ChemRepl`](str/ChemRepl.md) \-- unified auto-detecting format dispatcher with transparent decompression, `Pretty` formatters, and REPL pretty-printers.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`CHEM_BIO`](sig/CHEM_BIO.md) | Macromolecular structural biology hierarchy, bounded streaming PDB and PDBx/mmCIF I/O, CHARMM/NAMD DCD binary trajectories, FASTA extraction, Ramachandran torsions, DSSP secondary structure, per-residue SASA, C-alpha superposition, and ligand extraction. |
| [`CHEM_CIF`](sig/CHEM_CIF.md) | Unified STAR / CIF 1.1 and CIF 2.0 parser, AST, emitter, and typed lookup helpers with pre-allocation resource limits. |
| [`CHEM_COORD2D`](sig/CHEM_COORD2D.md) | Pure-geometry 2D molecular coordinate layout, ring-template and spring placement, `E`/`Z` double-bond enforcement, overlap resolution, and tetrahedral wedge/hash assignment. |
| [`CHEM_CRYSTAL`](sig/CHEM_CRYSTAL.md) | Periodic crystal structures, exact rational symmetry operations, full 230 space groups, CIF/POSCAR/extXYZ codecs, Niggli reduction, supercells, surface slabs, PBC neighbor lists, RDF, and powder XRD. |
| [`CHEM_DESCRIPTOR`](sig/CHEM_DESCRIPTOR.md) | Molecular physicochemical, drug-likeness, structural-alert, topological, electronic, and 3D shape/surface descriptors: molecular formula, exact/average mass, Wildman-Crippen LogP/MR, Ertl TPSA, Lipinski/Veber/Ghose/QED, PAINS/Brenk alerts, Wiener/Balaban/BertzCT/Zagreb/Kappa/Chi indices, Gasteiger-Marsili PEOE charges, principal moments of inertia (PMI/NPR), and Shrake-Rupley SASA. |
| [`CHEM_ELEMENT`](sig/CHEM_ELEMENT.md) | IUPAC periodic table (Z = 0..118), CIAAW/AME2020 isotope masses and natural abundances, radii, electronegativities, CPK colors, Hill formulas, and exact polynomial-convolution isotopic envelopes. |
| [`CHEM_ERROR`](sig/CHEM_ERROR.md) | Structured cheminformatics, perception, format, symmetry, and solver error categories with `SourcePos` diagnostics. |
| [`CHEM_FINGERPRINT`](sig/CHEM_FINGERPRINT.md) | Molecular fingerprints (`bit_vect`, `count_vect`), Morgan/ECFP/FCFP circular fingerprints with atom bit-info, MACCS 166 keys, RDKit path, atom-pair, and topological-torsion fingerprints, bitwise similarity metrics, Taylor-Butina clustering, and MaxMin diversity picking. |
| [`CHEM_FORCEFIELD`](sig/CHEM_FORCEFIELD.md) | Molecular mechanics force fields (UFF for Z = 1..103 and MMFF94 for 99 organic atom types) with exact analytic gradients, geometric restraints, L-BFGS minimization, and Velocity-Verlet molecular dynamics. |
| [`CHEM_FORMAT`](sig/CHEM_FORMAT.md) | Unified chemical file format enumeration, magic/extension detection, transparent `.gz`/`.bz2`/`.xz`/`.zst` decompression, molecule dispatch, and Wadler-Lindig `Pretty.doc` structural formatters. |
| [`CHEM_GEOM3D`](sig/CHEM_GEOM3D.md) | 3D molecular geometry measurements, dihedral driving, Z-matrix conversion, Kabsch and symmetry-aware RMSD, and ETKDG-style distance-geometry conformer generation. |
| [`CHEM_INCHI`](sig/CHEM_INCHI.md) | Pure Standard ML '97 InChI layer parser, bit-exact SHA-256 `InChIKey` computation, and organic-subset Standard InChI writer. |
| [`CHEM_LIMITS`](sig/CHEM_LIMITS.md) | Explicit pre-allocation, parser nesting, ring-perception, and search-state bounds enforced across `lib/chem` to prevent denial-of-service bombs. |
| [`CHEM_MOL`](sig/CHEM_MOL.md) | Immutable densely-indexed molecular graph ([`ChemMol.t`](sig/CHEM_MOL.md#type-t)), mutable/functional `Builder`, conformers, enhanced stereo groups, implicit/explicit hydrogen manipulation, and bidirectional `lib/graph` bridges. |
| [`CHEM_MOLFILE`](sig/CHEM_MOLFILE.md) | Small-molecule chemical file format parsers, writers, and constant-memory compressed SDF streaming: MDL Molfile V2000/V3000, SDF, Tripos MOL2, XYZ/Extended XYZ (with covalent bond perception), CML (`lib/xml`), and CommonChem JSON (`lib/json`). |
| [`CHEM_PERCEIVE`](sig/CHEM_PERCEIVE.md) | Chemical perception, sanitization, ring detection (SSSR and Vismara relevant cycles), pluggable aromaticity models, Edmonds' Blossom Kekulization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical atom ranking. |
| [`CHEM_QUANTUM`](sig/CHEM_QUANTUM.md) | Quantum chemistry I/O, Gaussian Cube volumetric grids and Marching Cubes isosurfaces, Molden GTO evaluation, ORCA/Gaussian/Psi4 log parsers, and Huckel molecular orbital solver. |
| [`CHEM_REACTION`](sig/CHEM_REACTION.md) | Chemical reactions, Reaction SMILES/SMIRKS parsing and execution, MDL RXN V2000/V3000 and RDfile codecs, and exact `Rational.t` stoichiometric equation balancing. |
| [`CHEM_REPL`](sig/CHEM_REPL.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`ChemMol.t`](sig/CHEM_MOL.md#type-t), [`ChemReaction.reaction`](sig/CHEM_REACTION.md#type-reaction), [`ChemBio.structure_bio`](sig/CHEM_BIO.md#type-structure_bio), [`ChemCrystal.crystal`](sig/CHEM_CRYSTAL.md#type-crystal), and [`ChemQuantum.qc_result`](sig/CHEM_QUANTUM.md#type-qc_result) activated upon `rune-repl --library chem` or `:load chem`. |
| [`CHEM_SMARTS`](sig/CHEM_SMARTS.md) | Daylight SMARTS substructure patterns, VF2 stereo-aware substructure matching, molecular graph isomorphism, and state-bounded Maximum Common Substructure. |
| [`CHEM_SMILES`](sig/CHEM_SMILES.md) | OpenSMILES, CXSMILES, canonical isomeric SMILES, and SELFIES line-notation parsers and writers with pre-allocation resource limits. |
| [`CHEM_STANDARDIZE`](sig/CHEM_STANDARDIZE.md) | Molecular standardization, salt stripping, uncharging, functional-group normalization, metal disconnection, tautomer enumeration and canonicalization, Bemis-Murcko scaffolds, and BRICS/RECAP fragmentation. |

---

<sub>Generated by runedoc; do not edit.</sub>
