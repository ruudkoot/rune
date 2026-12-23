(* OpenSMILES, CXSMILES, canonical isomeric SMILES, and SELFIES line-notation
   parsers and writers with pre-allocation resource limits.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, `CHEM_INCHI` *)
signature CHEM_SMILES =
sig
  (* `parse s` parses an OpenSMILES string `s` using `ChemLimits.defaults` and sanitizes it.

     Raises: `ChemError.Error` on syntax, valence, aromaticity, stereo, or limit errors.

     Example: `ChemMol.atomCount (parse "c1ccccc1") = 6` *)
  val parse : string -> ChemMol.t

  (* `parseWith lim s` parses an OpenSMILES string `s` under limits `lim` and sanitizes it.

     Raises: `ChemError.Error` on syntax, valence, aromaticity, stereo, or exceeded `lim`.

     Example: `ChemMol.bondCount (parseWith ChemLimits.strict "CCO") = 2` *)
  val parseWith : ChemLimits.limits -> string -> ChemMol.t

  (* `parseUnsanitized lim s` parses an OpenSMILES string `s` under `lim` without running sanitization.

     Useful for SMARTS compilation, chemical standardization, and raw input inspection.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `ChemMol.sanitizeState (parseUnsanitized ChemLimits.defaults "CCO") = ChemMol.Unsanitized` *)
  val parseUnsanitized : ChemLimits.limits -> string -> ChemMol.t

  (* `parseCxSmiles s` parses an OpenSMILES string with optional `|...|` CXSMILES extensions and sanitizes it.

     Supports enhanced stereo groups (`a:`, `o1:`, `&1:`), coordinates `(...)`, radicals `^n`, and atom labels.

     Raises: `ChemError.Error` on syntax, valence, stereo, or limit errors.

     Example: `List.length (ChemMol.stereoGroups (parseCxSmiles "C[C@H](N)O |a:1|")) = 1` *)
  val parseCxSmiles : string -> ChemMol.t

  (* `toSmiles {isomeric, canonical, kekule} mol` formats `mol` as a SMILES string.

     Emits stereo annotations when `isomeric` is `true`, canonical atom order when `canonical` is `true`, and localized double bonds when `kekule` is `true`.

     Example: `toSmiles {isomeric = false, canonical = true, kekule = false} (parse "OCC") = "CCO"` *)
  val toSmiles : {isomeric : bool, canonical : bool, kekule : bool} -> ChemMol.t -> string

  (* `toCanonicalSmiles mol` emits the canonical isomeric SMILES string of `mol`.

     Example: `toCanonicalSmiles (parse "C(O)C") = toCanonicalSmiles (parse "CCO")` *)
  val toCanonicalSmiles : ChemMol.t -> string

  (* `toCxSmiles mol` emits canonical isomeric SMILES followed by `|...|` CXSMILES stereo groups when non-empty.

     Example: `toCxSmiles (parse "CCO") = "CCO"` *)
  val toCxSmiles : ChemMol.t -> string

  (* `toSelfies mol` encodes `mol` as a SELFIES string.

     Example: `String.size (toSelfies (parse "CCO")) > 0` *)
  val toSelfies : ChemMol.t -> string

  (* `fromSelfies s` decodes a SELFIES string `s` into a sanitized `ChemMol.t` enforcing valence rules.

     Raises: `ChemError.Error` on malformed SELFIES tokens or exceeded limits.

     Example: `ChemMol.atomCount (fromSelfies "[C][C][O]") = 3` *)
  val fromSelfies : string -> ChemMol.t
end
