(* Pure Standard ML '97 InChI layer parser, bit-exact SHA-256 `InChIKey`
   computation, and organic-subset Standard InChI writer.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_SMILES`, `Sha256` *)
signature CHEM_INCHI =
sig
  (* `parse s` parses a Standard (`InChI=1S/...`) or Non-Standard (`InChI=1/...`) string into a sanitized `ChemMol.t`.

     Supports main layers (`/c`, `/h`, `/q`, `/p`), stereo (`/b`, `/t`, `/m`, `/s`), isotopic (`/i`), and disconnected components.

     Raises: `ChemError.Error` on syntax, valence, stereo, or limit errors.

     Example: `ChemMol.atomCount (parse "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3") = 3` *)
  val parse : string -> ChemMol.t

  (* `inchiToKey s` computes the 27-character IUPAC `InChIKey` hash for an InChI string `s`.

     Uses FIPS 180-4 SHA-256 (`Sha256`) and IUPAC base-26 triplet encoding.

     Raises: `ChemError.Error` with `Syntax` if `s` lacks a valid `InChI=1S/` or `InChI=1/` prefix.

     Example: `inchiToKey "InChI=1S/C2H6O/c1-2-3/h3H,2H2,1H3" = "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"` *)
  val inchiToKey : string -> string

  (* `toInchi mol` generates an organic-subset Standard InChI string, its `InChIKey`, and any boundary warnings.

     Emits warnings when mobile-H tautomerism or organometallic disconnection falls outside the pure-SML organic subset.

     Example: `#inchiKey (toInchi (ChemSmiles.parse "CCO")) = "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"` *)
  val toInchi : ChemMol.t -> {inchi : string, inchiKey : string, warnings : string list}

  (* `toInchiKey mol` returns the 27-character `InChIKey` computed for `mol`.

     Example: `toInchiKey (ChemSmiles.parse "CCO") = "LFQSCWFLJHTTHZ-UHFFFAOYSA-N"` *)
  val toInchiKey : ChemMol.t -> string
end
