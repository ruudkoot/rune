# Chemistry and Molecular Modeling

<!-- Area: Science and engineering -->

Pure Standard ML '97 cheminformatics, molecular modeling, structural biology,
crystallography, and quantum-chemistry I/O stack providing periodic-table and
isotopic calculations, immutable CSR molecular graphs, chemical perception
(SSSR/relevant rings, pluggable aromaticity, Edmonds' Blossom Kekulization, IUPAC
2013 CIP stereochemistry, and `nauty` canonical ranking), line notations,
substructure/MCS search, streaming file codecs, reactions and exact rational
stoichiometry, standardization, fingerprints, descriptors, 2D layout, ETKDG 3D
conformers, UFF and MMFF94 force fields, STAR/CIF, PDB/mmCIF/DCD macromolecules,
periodic crystals, quantum chemistry, and REPL pretty-printing.

## Modules

- `ChemError`, `ChemLimits` -- structured error categories with `SourcePos` diagnostics and pre-allocation/search resource bounds.
- `ChemElement` -- IUPAC elements Z=0..118, CIAAW/AME2020 isotopes, radii, electronegativities, CPK colors, Hill formulas, and isotopic envelopes.
- `ChemMol` -- immutable CSR molecular graph representation, `Builder`, conformers, enhanced stereo groups, hydrogen handling, and `lib/graph` bridges.
- `ChemPerceive` -- ring perception (SSSR and Vismara relevant cycles), pluggable aromaticity, Edmonds' Blossom Kekulization, sanitization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical ranking.
- `ChemSmiles`, `ChemInchi` -- OpenSMILES/CXSMILES, canonical isomeric SMILES, SELFIES, InChI layer parser, SHA-256 `InChIKey`, and organic-subset Standard InChI writer.
- `ChemSmarts` -- Daylight SMARTS compiler (including recursive SMARTS), VF2 stereo-aware substructure matching, isomorphism, and state-bounded MCS.
- `ChemMolFile` -- MDL V2000/V3000, O(1)-memory streaming `SdfStream`, Tripos MOL2, XYZ/extXYZ with bond perception, CML, and CommonChem JSON.
- `ChemReaction` -- Reaction SMILES/SMIRKS, RXN V2000/V3000, RDfile, SMIRKS reaction execution, and exact `Rational.t` stoichiometric equation balancing.
- `ChemStandardize` -- salt/largest-fragment stripping, uncharging, functional-group normalization, tautomer canonicalization, Murcko scaffolds, and BRICS/RECAP fragmentation.
- `ChemFingerprint`, `ChemDescriptor` -- Morgan/ECFP/FCFP, MACCS-166, Path/AtomPair/Torsion fingerprints, Butina/MaxMin, Crippen LogP/MR, Ertl TPSA, QED, PAINS, Gasteiger charges, and Shrake-Rupley SASA.
- `ChemCoord2d` -- pure-geometry 2D molecular coordinate layout, ring templates, overlap relaxation, and chiral wedge/hash assignment.
- `ChemGeom3d`, `ChemForceField` -- Z-matrix coordinates, Kabsch/symmetry RMSD, ETKDG conformer generation, and full UFF + MMFF94 force fields with analytic gradients, L-BFGS minimization, and MD.
- `ChemCif`, `ChemBio` -- shared STAR/CIF 1.1+2.0 codec, PDB/mmCIF macromolecular hierarchy, DCD trajectories, FASTA, Ramachandran, DSSP secondary structure, SASA, and ligand extraction.
- `ChemCrystal` -- triclinic unit cells, crystallographic CIF with 230 space groups, POSCAR/CONTCAR, Niggli reduction, supercells, slabs, PBC neighbor lists, RDF, and powder XRD.
- `ChemQuantum` -- `cclib`-style QC logs (ORCA/Gaussian/Psi4), Gaussian Cube + Marching Cubes isosurfaces, Molden GTO evaluation, and Huckel MO.
- `ChemFormat`, `ChemRepl` -- unified auto-detecting format dispatcher with transparent decompression, `Pretty` formatters, and REPL pretty-printers.
