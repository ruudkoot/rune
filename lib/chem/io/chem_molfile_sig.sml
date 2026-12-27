(* Small-molecule chemical file format parsers, writers, and constant-memory
   compressed SDF streaming: MDL Molfile V2000/V3000, SDF, Tripos MOL2,
   XYZ/Extended XYZ (with covalent bond perception), CML (`lib/xml`), and
   CommonChem JSON (`lib/json`).

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, `ByteSource`, `Xml`, `Json` *)
signature CHEM_MOLFILE =
sig
  (* ---- MDL Molfile V2000 and V3000 ---- *)

  (* `parseMol s` parses an MDL Molfile (V2000 or V3000) using `ChemLimits.defaults`.

     Auto-detects V2000 vs V3000 from the counts line, preserves 2D/3D conformers,
     stereo wedges/hashes, `M  CHG`, `M  ISO`, `M  RAD`, and V3000 enhanced stereo
     collections, and sanitizes the resulting molecule.

     Raises: `ChemError.Error` on syntax, format, valence, stereo, or limit errors.

     Example: `ChemMol.atomCount (parseMol (toMolV2000 ChemMol.empty)) = 0` *)
  val parseMol : string -> ChemMol.t

  (* `parseMolWith lim s` parses an MDL Molfile (V2000 or V3000) enforcing `lim` before allocating tables.

     Raises: `ChemError.Error` with `LimitExceeded` if atom, bond, or input limits are exceeded.

     Example: `ChemMol.atomCount (parseMolWith ChemLimits.strict (toMolV3000 ChemMol.empty)) = 0` *)
  val parseMolWith : ChemLimits.limits -> string -> ChemMol.t

  (* `toMolV2000 mol` formats `mol` as an MDL V2000 Molfile string.

     Raises: `ChemError.Error` with `Format` if `ChemMol.atomCount mol > 999` or `ChemMol.bondCount mol > 999`.

     Example: `String.isSubstring "V2000" (toMolV2000 ChemMol.empty)` *)
  val toMolV2000 : ChemMol.t -> string

  (* `toMolV3000 mol` formats `mol` as an MDL V3000 Molfile string including enhanced stereo collections.

     Example: `String.isSubstring "V3000" (toMolV3000 ChemMol.empty)` *)
  val toMolV3000 : ChemMol.t -> string

  (* ---- SDF and constant-memory streaming SdfStream ---- *)

  (* `parseSdf s` parses all molecule records in an SDF string using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed records or exceeded limits.

     Example: `List.null (parseSdf "")` *)
  val parseSdf : string -> ChemMol.t list

  (* `parseSdfWith lim s` parses all molecule records in an SDF string enforcing `lim`.

     Raises: `ChemError.Error` on malformed records or exceeded `lim`.

     Example: `List.length (parseSdfWith ChemLimits.strict (toSdf [ChemMol.empty])) = 1` *)
  val parseSdfWith : ChemLimits.limits -> string -> ChemMol.t list

  (* `toSdf mols` formats `mols` as an SDF string including `> <KEY>` property blocks and `$$$$` terminators.

     Example: `String.isSubstring "$$$$" (toSdf [ChemMol.empty])` *)
  val toSdf : ChemMol.t list -> string

  (* Constant-memory streaming SDF reader supporting transparent `.gz`, `.bz2`, `.xz`, and `.zst` decompression. *)
  structure SdfStream :
  sig
    (* Mutable handle for streaming SDF records one molecule at a time in O(1) memory per record. *)
    type stream

    (* `openFile lim path` opens an SDF file at `path` for streaming under resource bounds `lim`.

       Transparently decompresses `.gz`, `.bz2`, `.xz`, and `.zst` streams detected by magic bytes
       or filename extension while enforcing `maxDecompressedBytes`.

       Raises: `ChemError.Error` on I/O, compression, or limit errors. *)
    val openFile : ChemLimits.limits -> string -> stream

    (* `openSource lim src` opens a `ByteSource.source` as an SDF stream under resource bounds `lim`.

       Transparently detects gzip, bzip2, xz, and zstd magic bytes and enforces `maxDecompressedBytes`.

       Raises: `ChemError.Error` on compression or limit errors. *)
    val openSource : ChemLimits.limits -> ByteSource.source -> stream

    (* `next strm` parses and returns the next molecule up to `$$$$`, or `NONE` at clean EOF.

       Raises: `ChemError.Error` on malformed records, corrupt compressed streams, or exceeded limits.

       Example: `let val strm = SdfStream.openSource ChemLimits.defaults (ByteSource.fromBytes (Byte.stringToBytes "")) val r = SdfStream.next strm val () = SdfStream.close strm in not (Option.isSome r) end` *)
    val next : stream -> ChemMol.t option

    (* `close strm` closes `strm` and releases its underlying `ByteSource.source` (idempotent). *)
    val close : stream -> unit
  end

  (* ---- Tripos MOL2 ---- *)

  (* `parseMol2 s` parses a Tripos MOL2 molecule record using `ChemLimits.defaults`.

     Parses `@<TRIPOS>MOLECULE`, `@<TRIPOS>ATOM` Sybyl atom types, and `@<TRIPOS>BOND` orders (`1/2/3/ar/am/du/un/nc`).

     Raises: `ChemError.Error` on syntax, format, valence, or limit errors.

     Example: `ChemMol.atomCount (parseMol2 (toMol2 ChemMol.empty)) = 0` *)
  val parseMol2 : string -> ChemMol.t

  (* `parseMol2With lim s` parses a Tripos MOL2 molecule record enforcing `lim` before table allocation.

     Raises: `ChemError.Error` on syntax, format, or exceeded `lim`.

     Example: `ChemMol.bondCount (parseMol2With ChemLimits.strict (toMol2 ChemMol.empty)) = 0` *)
  val parseMol2With : ChemLimits.limits -> string -> ChemMol.t

  (* `toMol2 mol` formats `mol` as a Tripos MOL2 record with Sybyl atom types.

     Example: `String.isSubstring "@<TRIPOS>MOLECULE" (toMol2 ChemMol.empty)` *)
  val toMol2 : ChemMol.t -> string

  (* ---- XYZ and Extended XYZ ---- *)

  (* `parseXyz s` parses a standard XYZ or Extended XYZ (`Lattice="..." Properties=...`) coordinate record using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on syntax, element, coordinate, or limit errors.

     Example: `ChemMol.atomCount (parseXyz (toXyz ChemMol.empty)) = 0` *)
  val parseXyz : string -> ChemMol.t

  (* `parseXyzWith lim s` parses a standard XYZ or Extended XYZ record enforcing `lim`.

     Raises: `ChemError.Error` on syntax, format, or exceeded `lim`.

     Example: `ChemMol.atomCount (parseXyzWith ChemLimits.strict "1\nH\nH 0.0 0.0 0.0\n") = 1` *)
  val parseXyzWith : ChemLimits.limits -> string -> ChemMol.t

  (* `toXyz mol` formats `mol` as an XYZ (or Extended XYZ if `Lattice` property is present) string.

     Example: `String.isPrefix "0\n" (toXyz ChemMol.empty)` *)
  val toXyz : ChemMol.t -> string

  (* `perceiveBonds lim mol` infers covalent single bonds from 3D coordinates using `Geom3dSpatial` and covalent radii.

     Raises: `ChemError.Error` if `mol` has more than 1 atom and no conformer, or if `lim` is exceeded.

     Example: `ChemMol.bondCount (perceiveBonds ChemLimits.defaults ChemMol.empty) = 0` *)
  val perceiveBonds : ChemLimits.limits -> ChemMol.t -> ChemMol.t

  (* ---- Chemical Markup Language (CML) ---- *)

  (* `parseCml s` parses a Chemical Markup Language XML document using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on XML, CML structure, or limit errors.

     Example: `ChemMol.atomCount (parseCml (toCml ChemMol.empty)) = 0` *)
  val parseCml : string -> ChemMol.t

  (* `parseCmlWith lim s` parses a CML XML document enforcing `lim`.

     Raises: `ChemError.Error` on XML, CML structure, or exceeded `lim`.

     Example: `ChemMol.atomCount (parseCmlWith ChemLimits.strict "<molecule/>") = 0` *)
  val parseCmlWith : ChemLimits.limits -> string -> ChemMol.t

  (* `toCml mol` formats `mol` as a CML XML document via `lib/xml`.

     Example: `String.isSubstring "<molecule" (toCml ChemMol.empty)` *)
  val toCml : ChemMol.t -> string

  (* ---- CommonChem JSON ---- *)

  (* `parseCommonChemJson s` parses a CommonChem JSON document using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on JSON, schema, or limit errors.

     Example: `ChemMol.atomCount (parseCommonChemJson (toCommonChemJson ChemMol.empty)) = 0` *)
  val parseCommonChemJson : string -> ChemMol.t

  (* `parseCommonChemJsonWith lim s` parses a CommonChem JSON document enforcing `lim`.

     Raises: `ChemError.Error` on JSON, schema, or exceeded `lim`.

     Example: `ChemMol.bondCount (parseCommonChemJsonWith ChemLimits.strict (toCommonChemJson ChemMol.empty)) = 0` *)
  val parseCommonChemJsonWith : ChemLimits.limits -> string -> ChemMol.t

  (* `toCommonChemJson mol` formats `mol` in CommonChem JSON format via `lib/json`.

     Example: `String.isSubstring "\"commonchem\"" (toCommonChemJson ChemMol.empty)` *)
  val toCommonChemJson : ChemMol.t -> string
end
