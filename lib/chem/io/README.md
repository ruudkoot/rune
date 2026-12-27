# Chemistry File I/O, Line Notations, and REPL Printers

<!-- Area: Science and engineering -->

Line notations, streaming chemical file codecs, macromolecular structure I/O,
crystallographic and quantum chemistry parsers, unified format dispatch with
transparent compression, and Wadler-Lindig REPL pretty-printers layered over
core `lib/chem`.

## Modules

- `ChemSmiles`, `ChemInchi` -- OpenSMILES/CXSMILES, canonical isomeric SMILES, SELFIES, InChI layer parser, SHA-256 `InChIKey`, and organic-subset Standard InChI writer.
- `ChemMolFile` -- MDL V2000/V3000, O(1)-memory streaming `SdfStream`, Tripos MOL2, XYZ/extXYZ, CML, and CommonChem JSON.
- `ChemReactionIo` -- Reaction SMILES/SMIRKS, MDL RXN V2000/V3000, and RDfile parsing and serialization.
- `ChemCif`, `ChemBio` -- shared STAR/CIF 1.1+2.0 codec, PDB/mmCIF macromolecular hierarchy, DCD trajectories, FASTA, Ramachandran, DSSP secondary structure, SASA, and ligand extraction.
- `ChemCrystalIo` -- crystallographic CIF, VASP POSCAR/CONTCAR, and Extended XYZ parsers and writers over `ChemCrystal`.
- `ChemQuantumIo` -- Gaussian Cube, Molden GTO, and `cclib`-style QC output log (ORCA/Gaussian/Psi4) parsers and writers over `ChemQuantum`.
- `ChemFormat`, `ChemRepl` -- unified auto-detecting format dispatcher with transparent `.gz`/`.bz2`/`.xz`/`.zst` decompression, `Pretty` formatters, and REPL pretty-printers.
