(* Macromolecular structural biology hierarchy, bounded streaming PDB and
   PDBx/mmCIF I/O, CHARMM/NAMD DCD binary trajectories, FASTA extraction,
   Ramachandran torsions, DSSP secondary structure, per-residue SASA,
   C-alpha superposition, and ligand extraction.

   Area: Science and engineering

   See also: `CHEM_CIF`, `CHEM_MOL`, `CHEM_MOLFILE`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, `Geom3d`, `Geom3dSpatial` *)
signature CHEM_BIO =
sig
  (* ---- Macromolecular hierarchy types ---- *)

  (* DSSP secondary structure classification assigned per residue. *)
  datatype sec_struct =
      Coil        (* Loop, irregular, or unassigned conformation. *)
    | HelixAlpha  (* Right-handed alpha-helix (4-turn hydrogen-bonding pattern). *)
    | Helix310    (* 3_10-helix (3-turn hydrogen-bonding pattern). *)
    | HelixPi     (* Pi-helix (5-turn hydrogen-bonding pattern). *)
    | StrandBeta  (* Extended beta-strand in a parallel or antiparallel beta-sheet. *)
    | Turn        (* Isolated hydrogen-bonded 3-, 4-, or 5-turn. *)
    | Bend        (* Non-hydrogen-bonded backbone bend exceeding 70 degrees. *)

  (* Single macromolecular atom record from PDB or mmCIF coordinates. *)
  type bio_atom = {
    serial : int,
    name : string,
    altLoc : string,
    atomicNum : int,
    element : string,
    pos : Geom3d.point3,
    occupancy : real,
    bFactor : real,
    charge : string,
    isHet : bool
  }

  (* Residue or heterogen group belonging to a macromolecular chain. *)
  type residue = {
    name : string,
    seqId : int,
    iCode : string,
    isHet : bool,
    secStruct : sec_struct,
    atoms : bio_atom vector
  }

  (* Single macromolecular polymer or heterogen chain. *)
  type chain = {
    id : string,
    residues : residue vector
  }

  (* Coordinate model (ensemble member or single crystal structure). *)
  type model = {
    id : int,
    chains : chain vector
  }

  (* Top-level macromolecular structure with crystal metadata and CONECT links. *)
  type structure_bio = {
    id : string,
    title : string,
    models : model vector,
    spaceGroup : string option,
    unitCell : {a : real, b : real, c : real, alpha : real, beta : real, gamma : real} option,
    conect : (int * int) list
  }

  (* Binary CHARMM/NAMD DCD trajectory coordinates and optional unit cells. *)
  type dcd_trajectory = {
    nAtoms : int,
    frames : Geom3d.point3 vector vector,
    unitCells : (real * real * real * real * real * real) option vector,
    deltaT : real
  }

  (* ---- Legacy PDB and PDBx/mmCIF I/O ---- *)

  (* `parsePdb s` parses a legacy PDB coordinate string using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed records or exceeded resource limits.

     Example: `Vector.length (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n")) = 1` *)
  val parsePdb : string -> structure_bio

  (* `parsePdbWith lim s` parses a legacy PDB string enforcing resource limits `lim`.

     Raises: `ChemError.Error` on malformed records or exceeded `lim`.

     Example: `Vector.length (#models (parsePdbWith ChemLimits.strict "END\n")) = 0` *)
  val parsePdbWith : ChemLimits.limits -> string -> structure_bio

  (* `parsePdbStream lim src` streams a PDB from `ByteSource.source` with transparent decompression.

     Supports `.gz`, `.bz2`, `.xz`, and `.zst` via `PullBuf` and enforces `maxAtoms`,
     `maxInputBytes`, and `maxDecompressedBytes` without loading the entire file into one string.

     Raises: `ChemError.Error` on malformed records, corrupt compressed streams, or exceeded `lim`.

     Example: `Vector.length (#models (parsePdbStream ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes "END\n")))) = 0` *)
  val parsePdbStream : ChemLimits.limits -> ByteSource.source -> structure_bio

  (* `parsePdbFile lim path` streams a PDB file at `path` with transparent decompression under `lim`.

     Raises: `ChemError.Error` on I/O, compression, format, or exceeded `lim`. *)
  val parsePdbFile : ChemLimits.limits -> string -> structure_bio

  (* `toPdb st` formats `st` in standard fixed-column PDB format with HEADER, CRYST1, ATOM/HETATM, TER, CONECT, and END.

     Example: `String.isSubstring "END" (toPdb {id = "1ABC", title = "DEMO", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []})` *)
  val toPdb : structure_bio -> string

  (* `parseMmcif s` parses a PDBx/mmCIF document via `ChemCif` using `ChemLimits.defaults`.

     Reads `_atom_site.*`, `_struct_conf`, `_struct_sheet_range`, `_cell`, `_symmetry`,
     `_struct.title`, and `_entry.id`.

     Raises: `ChemError.Error` on CIF syntax, missing coordinate fields, or exceeded limits.

     Example: `Vector.length (#models (parseMmcif "data_demo\n_entry.id DEMO\nloop_\n_atom_site.group_PDB\n_atom_site.id\n_atom_site.type_symbol\n_atom_site.label_atom_id\n_atom_site.label_comp_id\n_atom_site.label_asym_id\n_atom_site.label_seq_id\n_atom_site.Cartn_x\n_atom_site.Cartn_y\n_atom_site.Cartn_z\nATOM 1 C CA ALA A 1 0.0 0.0 0.0\n")) = 1` *)
  val parseMmcif : string -> structure_bio

  (* `parseMmcifWith lim s` parses a PDBx/mmCIF document enforcing resource limits `lim`.

     Raises: `ChemError.Error` on CIF syntax, malformed coordinates, or exceeded `lim`.

     Example: `#id (parseMmcifWith ChemLimits.strict "data_demo\n_entry.id DEMO\n") = "DEMO"` *)
  val parseMmcifWith : ChemLimits.limits -> string -> structure_bio

  (* `toMmcif st` serializes `st` as a valid PDBx/mmCIF string via `ChemCif.toString`.

     Example: `String.isSubstring "data_" (toMmcif {id = "1ABC", title = "", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []})` *)
  val toMmcif : structure_bio -> string

  (* ---- CHARMM / NAMD DCD Binary Trajectories ---- *)

  (* `readDcd lim bytes` decodes a little- or big-endian CHARMM/NAMD DCD binary trajectory.

     Validates `nAtoms <= #maxAtoms lim`, `nAtoms * nSets <= #maxAtoms lim * #maxConformers lim`,
     and byte sizes against `#maxInputBytes lim` before allocating trajectory frame vectors.

     Raises: `ChemError.Error` with `LimitExceeded` or `Format` on bomb headers or malformed records.

     Example: `let val tr : dcd_trajectory = {nAtoms = 1, frames = Vector.fromList [Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0)]], unitCells = Vector.fromList [NONE], deltaT = 0.002} val tr2 = readDcd ChemLimits.defaults (writeDcd tr) in #nAtoms tr2 = 1 andalso Vector.length (#frames tr2) = 1 end` *)
  val readDcd : ChemLimits.limits -> Word8Vector.vector -> dcd_trajectory

  (* `writeDcd traj` encodes `traj` as a little-endian CHARMM-compatible DCD binary vector.

     Raises: `ChemError.Error` with `Format` if frame atom counts or `unitCells` length mismatch `traj`. *)
  val writeDcd : dcd_trajectory -> Word8Vector.vector

  (* ---- Structural Biology Analyses ---- *)

  (* `fasta st` extracts `(chainId, sequence)` 1-letter amino acid and nucleotide FASTA strings from model 0.

     Example: `fasta (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00 10.00           C\nEND\n") = [("A", "AG")]` *)
  val fasta : structure_bio -> (string * string) list

  (* `ramachandran m` computes backbone phi, psi, and omega torsion angles in degrees via `Geom3d.dihedral3`.

     Example: `List.length (ramachandran (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0))) = 1` *)
  val ramachandran : model -> {
    chainId : string,
    seqId : int,
    resName : string,
    phiDeg : real option,
    psiDeg : real option,
    omegaDeg : real option
  } list

  (* `assignSecondaryStructure m` assigns DSSP secondary structure labels via Kabsch-Sander H-bond energies.

     Uses `Geom3dSpatial` to accelerate backbone donor-acceptor hydrogen bond pairing (`E < ~0.5` kcal/mol).

     Example: `Vector.length (#chains (assignSecondaryStructure (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0)))) = 1` *)
  val assignSecondaryStructure : model -> model

  (* `residueSasa {probeRadius, nSpherePoints} m` computes Shrake-Rupley per-residue SASA via `Geom3dSpatial`.

     Raises: `ChemError.Error` with `Format` if `probeRadius < 0.0`, non-finite, or `nSpherePoints < 1`.

     Example: `let val res = residueSasa {probeRadius = 1.4, nSpherePoints = 92} (Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nEND\n"), 0)) in case res of [r] => #sasa r > 100.0 | _ => false end` *)
  val residueSasa : {probeRadius : real, nSpherePoints : int} -> model -> {
    chainId : string,
    seqId : int,
    resName : string,
    sasa : real
  } list

  (* `superposeCa {mobile, target}` aligns matched C-alpha atoms onto `target` via `Geom3d.kabschAlign`.

     Raises: `ChemError.Error` with `Format` if non-empty models share no matched C-alpha atoms.

     Example: `let val m = Vector.sub (#models (parsePdb "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 10.00           C\nATOM      2  CA  GLY A   2       3.800   0.000   0.000  1.00 10.00           C\nATOM      3  CA  SER A   3       7.600   1.000   0.000  1.00 10.00           C\nEND\n"), 0) in #rmsd (superposeCa {mobile = m, target = m}) < 1.0e~9 end` *)
  val superposeCa : {mobile : model, target : model} -> {
    rmsd : real,
    aligned : model,
    rotation : Geom3d.mat4,
    translation : Geom3d.vec3
  }

  (* `extractLigand {chainId, seqId, resName} st` extracts the selected residue as a sanitized `ChemMol.t`.

     Uses PDB `CONECT` records when present and/or `ChemMolFile.perceiveBonds`, then runs `ChemPerceive.sanitize`.

     Raises: `ChemError.Error` if the residue is not found, bond perception fails, or sanitization fails.

     Example: `ChemMol.atomCount (extractLigand {chainId = "A", seqId = 10, resName = SOME "LIG"} (parsePdb "HETATM    1  C1  LIG A  10       0.000   0.000   0.000  1.00  0.00           C\nEND\n")) = 1` *)
  val extractLigand : {chainId : string, seqId : int, resName : string option} -> structure_bio -> ChemMol.t
end
