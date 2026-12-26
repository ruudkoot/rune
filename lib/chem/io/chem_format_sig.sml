(* Unified chemical file format enumeration, magic/extension detection,
   transparent `.gz`/`.bz2`/`.xz`/`.zst` decompression, molecule dispatch,
   and Wadler-Lindig `Pretty.doc` structural formatters.

   Area: Science and engineering

   See also: `CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_MOL`, `CHEM_REACTION`, `CHEM_REACTION_IO`, `CHEM_BIO`, `CHEM_CRYSTAL`, `CHEM_CRYSTAL_IO`, `CHEM_QUANTUM`, `CHEM_QUANTUM_IO`, `Pretty` *)
signature CHEM_FORMAT =
sig
  (* Supported small-molecule, macromolecular, crystallographic, and quantum file formats. *)
  datatype format =
      Smiles          (* OpenSMILES line notation. *)
    | CxSmiles        (* ChemAxon Extended SMILES with `|...|` extensions. *)
    | Selfies         (* Self-Referencing Embedded Strings line notation. *)
    | Inchi           (* IUPAC International Chemical Identifier (`InChI=1S/` or `InChI=1/`). *)
    | MolV2000        (* MDL CTfile V2000 Molfile. *)
    | MolV3000        (* MDL CTfile V3000 Molfile. *)
    | Sdf             (* MDL Structure-Data File. *)
    | Mol2            (* Tripos SYBYL MOL2 format. *)
    | Xyz             (* Cartesian XYZ coordinate format. *)
    | ExtXyz          (* Extended XYZ format with `Lattice=` and `Properties=` headers. *)
    | Cml             (* Chemical Markup Language XML format. *)
    | CommonChemJson  (* CommonChem JSON molecular exchange format. *)
    | Pdb             (* Legacy fixed-column Protein Data Bank format. *)
    | Mmcif           (* Macromolecular Crystallographic Information File (PDBx/mmCIF). *)
    | Cif             (* Crystallographic Information File (CIF 1.1 / 2.0). *)
    | Poscar          (* VASP POSCAR / CONTCAR crystal structure format. *)
    | Cube            (* Gaussian Cube 3D volumetric grid format. *)
    | Molden          (* Molden molecular orbital and basis format. *)
    | OrcaLog         (* ORCA quantum chemistry output log. *)
    | GaussianLog     (* Gaussian quantum chemistry output log. *)
    | Psi4Log         (* Psi4 quantum chemistry output log. *)

  (* `formatName fmt` returns the canonical lowercase name string for `fmt`.

     Example: `formatName Smiles = "smiles" andalso formatName MolV3000 = "mol3000"` *)
  val formatName : format -> string

  (* `formatFromName s` parses a case-insensitive format name or extension alias.

     Example: `formatFromName "SMI" = SOME Smiles andalso formatFromName "unknown" = NONE` *)
  val formatFromName : string -> format option

  (* `detectFormat {filename, content}` infers the chemical format from content signatures and filename.

     Strips trailing `.gz`, `.bz2`, `.xz`, and `.zst` compression extensions before matching file extensions.

     Example: `detectFormat {filename = SOME "aspirin.sdf.gz", content = ""} = SOME Sdf` *)
  val detectFormat : {filename : string option, content : string} -> format option

  (* `decompressBytes lim bytes` decompresses `.gz`, `.bz2`, `.xz`, or `.zst` payloads detected by magic bytes.

     Enforces `#maxInputBytes lim` and `#maxDecompressedBytes lim` before and during inflation.

     Raises: `ChemError.Error` with `LimitExceeded` or `Format` on bomb limits or corrupt streams.

     Example: `decompressBytes ChemLimits.defaults (Gzip.compress Deflate.Default (Byte.stringToBytes "CCO")) = Byte.stringToBytes "CCO"` *)
  val decompressBytes : ChemLimits.limits -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressIfNeeded lim s` transparently decompresses `s` if it begins with compression magic bytes.

     Raises: `ChemError.Error` with `LimitExceeded` or `Format` on bomb limits or corrupt streams.

     Example: `decompressIfNeeded ChemLimits.defaults "CCO" = "CCO"` *)
  val decompressIfNeeded : ChemLimits.limits -> string -> string

  (* `readMol lim {filename, content}` detects the format, transparently decompresses if needed, and reads a `ChemMol.t`.

     Dispatches SMILES, CXSMILES, SELFIES, InChI, V2000/V3000, SDF, MOL2, XYZ, ExtXYZ, CML, CommonChem JSON, CIF, POSCAR, PDB, mmCIF, and QC files.

     Raises: `ChemError.Error` on unrecognized formats, parse errors, or exceeded limits `lim`.

     Example: `ChemMol.atomCount (readMol ChemLimits.defaults {filename = SOME "etoh.smi", content = "CCO"}) = 3` *)
  val readMol : ChemLimits.limits -> {filename : string option, content : string} -> ChemMol.t

  (* `readMolFile lim path` reads bytes from `path` under `lim`, decompresses if needed, and dispatches `readMol`.

     Raises: `ChemError.Error` on I/O errors, compression bombs, unrecognized formats, or parse errors. *)
  val readMolFile : ChemLimits.limits -> string -> ChemMol.t

  (* `writeMol fmt mol` serializes `mol` in format `fmt`.

     Raises: `ChemError.Error` with `Unsupported` for formats requiring volumetric/wavefunction data, or `Format` if format constraints are exceeded.

     Example: `writeMol Smiles (ChemSmiles.parse "OCC") = "CCO"` *)
  val writeMol : format -> ChemMol.t -> string

  (* `writeMolFile fmt path mol` serializes `mol` in format `fmt` and writes it atomically to `path`.

     Applies `.gz`, `.bz2`, `.xz`, or `.zst` compression automatically when `path` ends with that extension.

     Raises: `ChemError.Error` on unsupported write formats or I/O failures. *)
  val writeMolFile : format -> string -> ChemMol.t -> unit

  (* ---- Wadler-Lindig Pretty.doc formatters ---- *)

  (* `molToDoc {ascii, maxAtoms} mol` formats `mol` as a Wadler-Lindig `unit Pretty.doc`.

     Displays title, Hill formula, mass, counts, SMILES, and up to `maxAtoms` atom entries.

     Example: `String.isSubstring "C2H6O" (Pretty.render 80 (molToDoc {ascii = true, maxAtoms = 10} (ChemSmiles.parse "CCO")))` *)
  val molToDoc : {ascii : bool, maxAtoms : int} -> ChemMol.t -> unit Pretty.doc

  (* `reactionToDoc {ascii, maxAtoms} rxn` formats `rxn` as a Wadler-Lindig `unit Pretty.doc`.

     Example: `String.isSubstring "Reaction" (Pretty.render 80 (reactionToDoc {ascii = true, maxAtoms = 10} (ChemReactionIo.parseSmirks "C.O>>CO")))` *)
  val reactionToDoc : {ascii : bool, maxAtoms : int} -> ChemReaction.reaction -> unit Pretty.doc

  (* `bioToDoc {ascii, maxChains} st` formats macromolecular structure `st` as a Wadler-Lindig `unit Pretty.doc`.

     Example: `String.isSubstring "Structure" (Pretty.render 80 (bioToDoc {ascii = true, maxChains = 4} (ChemBio.parsePdb "HEADER    DEMO\nEND\n")))` *)
  val bioToDoc : {ascii : bool, maxChains : int} -> ChemBio.structure_bio -> unit Pretty.doc

  (* `crystalToDoc {ascii, maxSites} cryst` formats periodic crystal `cryst` as a Wadler-Lindig `unit Pretty.doc`.

     Example: `String.isSubstring "Crystal" (Pretty.render 80 (crystalToDoc {ascii = true, maxSites = 8} (ChemCrystalIo.parsePoscar "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n1\nDirect\n0 0 0\n")))` *)
  val crystalToDoc : {ascii : bool, maxSites : int} -> ChemCrystal.crystal -> unit Pretty.doc

  (* `qcToDoc {ascii} qc` formats quantum chemistry summary `qc` as a Wadler-Lindig `unit Pretty.doc`.

     Example: `String.isSubstring "ORCA" (Pretty.render 80 (qcToDoc {ascii = true} (ChemQuantumIo.parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.0\nORCA TERMINATED NORMALLY\n")))` *)
  val qcToDoc : {ascii : bool} -> ChemQuantumIo.qc_result -> unit Pretty.doc
end
