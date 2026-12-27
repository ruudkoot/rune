# Chemistry and Molecular Modeling

<!-- Area: Science and engineering -->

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

## Modules

- `ChemError`, `ChemLimits` -- structured error categories with `SourcePos` diagnostics and validated pre-allocation/search resource bounds.
- `ChemElement` -- IUPAC elements Z=0..118, CIAAW/AME2020 isotopes, radii, electronegativities, CPK colors, Hill formulas, and isotopic envelopes.
- `ChemMol` -- immutable CSR molecular graph representation, `Builder`, conformers, enhanced stereo groups, hydrogen handling, and `lib/graph` bridges.
- `ChemPerceive` -- ring perception (SSSR and Vismara relevant cycles), pluggable aromaticity, Edmonds' Blossom Kekulization, sanitization, IUPAC 2013 CIP stereochemistry, and `nauty` canonical ranking.
- `ChemSmarts` -- Daylight SMARTS compiler (including recursive SMARTS), VF2 stereo-aware substructure matching, isomorphism, and state-bounded MCS.
- `ChemReaction` -- reaction templates, SMIRKS execution, atom-mapping checks, and exact `Rational.t` stoichiometric equation balancing via `RatMat`.
- `ChemStandardize` -- salt/largest-fragment stripping, uncharging, functional-group normalization, tautomer canonicalization, Murcko scaffolds, and BRICS/RECAP fragmentation.
- `ChemFingerprint`, `ChemDescriptor` -- Morgan/ECFP/FCFP, MACCS-166, Path/AtomPair/Torsion fingerprints, Butina/MaxMin, Crippen LogP/MR, Ertl TPSA, QED, PAINS, Gasteiger charges, and Shrake-Rupley SASA.
- `ChemCoord2d` -- pure-geometry 2D molecular coordinate layout, ring templates, overlap relaxation, and chiral wedge/hash assignment.
- `ChemGeom3d`, `ChemForceField` -- Z-matrix coordinates, Kabsch/symmetry RMSD, distance-based bond perception, ETKDG conformer generation, and full UFF + MMFF94 force fields with analytic gradients, L-BFGS minimization, and MD.
- `ChemCrystal` -- triclinic unit cells, 230 space groups, Niggli reduction, supercells, slabs, PBC neighbor lists, RDF, and powder XRD.
- `ChemQuantum` -- CODATA 2022 quantum constants (`PhysConst`), triclinic Gaussian Cube Marching Cubes via `MeshImplicit`, GTO evaluation, and Huckel MO.
