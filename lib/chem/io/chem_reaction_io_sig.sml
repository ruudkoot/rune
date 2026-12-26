(* Chemical reaction I/O codecs: Reaction SMILES/SMIRKS and MDL RXN V2000/V3000
   and RDfile parsers and writers.

   Area: Science and engineering

   See also: `CHEM_REACTION`, `CHEM_SMILES`, `CHEM_MOLFILE`, `CHEM_SMARTS`, `CHEM_LIMITS` *)
signature CHEM_REACTION_IO =
sig
  (* ---- Reaction SMILES and SMIRKS ---- *)

  (* `parseSmirks s` parses a Reaction SMILES or SMIRKS string `reactants > agents > products` using `ChemLimits.defaults`.

     Supports `.`-separated components, atom maps `[:n]`, SMARTS primitives, and optional `|...|` CXSMILES suffixes.

     Raises: `ChemError.Error` on syntax, reaction-arrow, or limit errors.

     Example: `List.length (ChemReaction.reactants (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]")) = 2` *)
  val parseSmirks : string -> ChemReaction.reaction

  (* `parseSmirksWith lim s` parses a Reaction SMILES or SMIRKS string enforcing resource limits `lim`.

     Raises: `ChemError.Error` on syntax, reaction-arrow, or exceeded `lim`.

     Example: `List.length (ChemReaction.products (parseSmirksWith ChemLimits.strict "C.O>>CO")) = 1` *)
  val parseSmirksWith : ChemLimits.limits -> string -> ChemReaction.reaction

  (* `toSmirks rxn` formats `rxn` as a Reaction SMILES/SMIRKS string `reactants>agents>products`.

     Example: `String.isSubstring ">>" (toSmirks (parseSmirks "C.O>>CO"))` *)
  val toSmirks : ChemReaction.reaction -> string

  (* ---- MDL RXN V2000, RXN V3000, and RDfile ---- *)

  (* `parseRxn s` parses an MDL RXN V2000 or V3000 reaction block using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed headers, counts, CTAB blocks, or exceeded limits.

     Example: `List.length (ChemReaction.reactants (parseRxn (toRxnV2000 (parseSmirks "CC.O>>CCO")))) = 2` *)
  val parseRxn : string -> ChemReaction.reaction

  (* `parseRxnWith lim s` parses an MDL RXN V2000 or V3000 reaction block enforcing limits `lim`.

     Raises: `ChemError.Error` on malformed records or exceeded `lim`.

     Example: `List.length (ChemReaction.products (parseRxnWith ChemLimits.strict (toRxnV3000 (parseSmirks "C>O>CO")))) = 1` *)
  val parseRxnWith : ChemLimits.limits -> string -> ChemReaction.reaction

  (* `toRxnV2000 rxn` formats `rxn` as an MDL RXN V2000 string delegating molecules to `ChemMolFile.toMolV2000`.

     Raises: `ChemError.Error` with `Format` if any molecule exceeds 999 atoms or 999 bonds.

     Example: `String.isPrefix "$RXN\n" (toRxnV2000 (parseSmirks "C>>C"))` *)
  val toRxnV2000 : ChemReaction.reaction -> string

  (* `toRxnV3000 rxn` formats `rxn` as an MDL RXN V3000 string delegating CTABs to `ChemMolFile.toMolV3000`.

     Example: `String.isPrefix "$RXN V3000\n" (toRxnV3000 (parseSmirks "C>>C"))` *)
  val toRxnV3000 : ChemReaction.reaction -> string

  (* `parseRdfile s` parses all reactions and `$DTYPE`/`$DATUM` properties from an MDL RDfile using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed RDfile headers, reaction blocks, or exceeded limits.

     Example: `List.length (parseRdfile (toRdfile [parseSmirks "C.O>>CO"])) = 1` *)
  val parseRdfile : string -> ChemReaction.reaction list

  (* `parseRdfileWith lim s` parses all reactions from an MDL RDfile enforcing limits `lim`.

     Raises: `ChemError.Error` on malformed RDfile records or exceeded `lim`.

     Example: `List.null (parseRdfileWith ChemLimits.strict "$RDFILE 1\n$DATM 2026-12-21\n")` *)
  val parseRdfileWith : ChemLimits.limits -> string -> ChemReaction.reaction list

  (* `toRdfile rxns` formats a list of reactions and their `props` as an MDL RDfile string.

     Example: `String.isPrefix "$RDFILE 1\n" (toRdfile [])` *)
  val toRdfile : ChemReaction.reaction list -> string
end
