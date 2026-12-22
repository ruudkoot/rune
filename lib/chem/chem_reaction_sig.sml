(* Chemical reactions, Reaction SMILES/SMIRKS parsing and execution, MDL RXN
   V2000/V3000 and RDfile codecs, and exact `Rational.t` stoichiometric
   equation balancing.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_SMILES`, `CHEM_SMARTS`, `CHEM_MOLFILE`, `Rational` *)
signature CHEM_REACTION =
sig
  (* ---- Types ---- *)

  (* Chemical reaction containing reactant, agent, and product templates/molecules, metadata properties, and title. *)
  type reaction

  (* ---- Construction and accessors ---- *)

  (* `fromParts {reactants, agents, products, props, title}` constructs a `reaction` from component lists and metadata.

     Example: `title (fromParts {reactants = [], agents = [], products = [], props = [], title = "rxn1"}) = "rxn1"` *)
  val fromParts : {
    reactants : ChemMol.t list,
    agents : ChemMol.t list,
    products : ChemMol.t list,
    props : (string * string) list,
    title : string
  } -> reaction

  (* `reactants rxn` returns the reactant molecules or template representations of `rxn`.

     Example: `List.length (reactants (parseSmirks "CC.O>>CCO")) = 2` *)
  val reactants : reaction -> ChemMol.t list

  (* `agents rxn` returns the spectator/catalyst/solvent agent molecules of `rxn`.

     Example: `List.length (agents (parseSmirks "CC=O>[NaBH4]>CCO")) = 1` *)
  val agents : reaction -> ChemMol.t list

  (* `products rxn` returns the product molecules or template representations of `rxn`.

     Example: `List.length (products (parseSmirks "C.O>>CO")) = 1` *)
  val products : reaction -> ChemMol.t list

  (* `props rxn` returns reaction-level key-value metadata properties (such as RDfile `$DTYPE`/`$DATUM` entries). *)
  val props : reaction -> (string * string) list

  (* `title rxn` returns the reaction title string (`""` if unset).

     Example: `title (parseSmirks "C>O>CO rxnA") = "rxnA"` *)
  val title : reaction -> string

  (* ---- Reaction SMILES and SMIRKS ---- *)

  (* `parseSmirks s` parses a Reaction SMILES or SMIRKS string `reactants > agents > products` using `ChemLimits.defaults`.

     Supports `.`-separated components, atom maps `[:n]`, SMARTS primitives, and optional `|...|` CXSMILES suffixes.

     Raises: `ChemError.Error` on syntax, reaction-arrow, or limit errors.

     Example: `List.length (reactants (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]")) = 2` *)
  val parseSmirks : string -> reaction

  (* `parseSmirksWith lim s` parses a Reaction SMILES or SMIRKS string enforcing resource limits `lim`.

     Raises: `ChemError.Error` on syntax, reaction-arrow, or exceeded `lim`.

     Example: `List.length (products (parseSmirksWith ChemLimits.strict "C.O>>CO")) = 1` *)
  val parseSmirksWith : ChemLimits.limits -> string -> reaction

  (* `toSmirks rxn` formats `rxn` as a Reaction SMILES/SMIRKS string `reactants>agents>products`.

     Example: `String.isSubstring ">>" (toSmirks (parseSmirks "C.O>>CO"))` *)
  val toSmirks : reaction -> string

  (* ---- MDL RXN V2000, RXN V3000, and RDfile ---- *)

  (* `parseRxn s` parses an MDL RXN V2000 or V3000 reaction block using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed headers, counts, CTAB blocks, or exceeded limits.

     Example: `List.length (reactants (parseRxn (toRxnV2000 (parseSmirks "CC.O>>CCO")))) = 2` *)
  val parseRxn : string -> reaction

  (* `parseRxnWith lim s` parses an MDL RXN V2000 or V3000 reaction block enforcing limits `lim`.

     Raises: `ChemError.Error` on malformed records or exceeded `lim`.

     Example: `List.length (products (parseRxnWith ChemLimits.strict (toRxnV3000 (parseSmirks "C>O>CO")))) = 1` *)
  val parseRxnWith : ChemLimits.limits -> string -> reaction

  (* `toRxnV2000 rxn` formats `rxn` as an MDL RXN V2000 string delegating molecules to `ChemMolFile.toMolV2000`.

     Raises: `ChemError.Error` with `Format` if any molecule exceeds 999 atoms or 999 bonds.

     Example: `String.isPrefix "$RXN\n" (toRxnV2000 (parseSmirks "C>>C"))` *)
  val toRxnV2000 : reaction -> string

  (* `toRxnV3000 rxn` formats `rxn` as an MDL RXN V3000 string delegating CTABs to `ChemMolFile.toMolV3000`.

     Example: `String.isPrefix "$RXN V3000\n" (toRxnV3000 (parseSmirks "C>>C"))` *)
  val toRxnV3000 : reaction -> string

  (* `parseRdfile s` parses all reactions and `$DTYPE`/`$DATUM` properties from an MDL RDfile using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on malformed RDfile headers, reaction blocks, or exceeded limits.

     Example: `List.length (parseRdfile (toRdfile [parseSmirks "C.O>>CO"])) = 1` *)
  val parseRdfile : string -> reaction list

  (* `parseRdfileWith lim s` parses all reactions from an MDL RDfile enforcing limits `lim`.

     Raises: `ChemError.Error` on malformed RDfile records or exceeded `lim`.

     Example: `List.null (parseRdfileWith ChemLimits.strict "$RDFILE 1\n$DATM 2026-12-21\n")` *)
  val parseRdfileWith : ChemLimits.limits -> string -> reaction list

  (* `toRdfile rxns` formats a list of reactions and their `props` as an MDL RDfile string.

     Example: `String.isPrefix "$RDFILE 1\n" (toRdfile [])` *)
  val toRdfile : reaction list -> string

  (* ---- SMIRKS reaction execution ---- *)

  (* `runReactants {limits, maxProducts} rxn mols` executes `rxn` against input reactant molecules `mols`.

     Matches each reactant template via `ChemSmarts.matches`, enumerates up to `maxProducts` Cartesian product
     combinations, transfers atom-mapped atoms and substituents, updates bonds/charges/isotopes/stereo, and
     sanitizes each product molecule.

     Raises: `ChemError.Error` with `Reaction` on empty templates, reactant count mismatches, or negative `maxProducts`,
     or with `LimitExceeded` / `Valence` / `Aromaticity` if limits or sanitization fail.

     Example: `List.length (runReactants {limits = ChemLimits.defaults, maxProducts = 16} (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]") [ChemSmiles.parse "CC(=O)O", ChemSmiles.parse "CN"]) = 1` *)
  val runReactants : {limits : ChemLimits.limits, maxProducts : int}
                     -> reaction -> ChemMol.t list -> ChemMol.t list list

  (* ---- Exact rational stoichiometry and reaction mass analysis ---- *)

  (* `balanceEquation {reactants, products, reactantCharges, productCharges}` solves exact stoichiometric coefficients over `Rational.t`.

     Builds the `(E + 1) x (R + P)` element and charge conservation matrix, computes exact RREF and nullspace
     basis, and clears denominators via `IntInf` LCM/GCD to coprime positive integers.

     Raises: `ChemError.Error` with `Reaction` on empty sides, length mismatches, impossible equations, or `nullity <> 1`.

     Example: `balanceEquation {reactants = [[(1, 2)], [(8, 2)]], products = [[(1, 2), (8, 1)]], reactantCharges = [0, 0], productCharges = [0]} = {reactantCoeffs = [IntInf.fromInt 2, IntInf.fromInt 1], productCoeffs = [IntInf.fromInt 2]}` *)
  val balanceEquation : {
    reactants : ChemElement.formula_counts list,
    products : ChemElement.formula_counts list,
    reactantCharges : int list,
    productCharges : int list
  } -> {
    reactantCoeffs : IntInf.int list,
    productCoeffs : IntInf.int list
  }

  (* `reactionMassSummary rxn` computes aggregate reactant and product formulas, monoisotopic exact masses (Da), and percentage atom economy.

     Example: `Real.abs (#atomEconomy (reactionMassSummary (parseSmirks "C=C.O>>CCO")) - 100.0) < 1.0e~6` *)
  val reactionMassSummary : reaction -> {
    reactantFormula : ChemElement.formula_counts,
    productFormula : ChemElement.formula_counts,
    reactantExactMass : real,
    productExactMass : real,
    atomEconomy : real
  }

  (* `limitingReagent {stoichCoeffs, molesAvailable}` determines the 0-based limiting reactant index and exact maximum reaction extent over `Rational.t`.

     Raises: `ChemError.Error` with `Reaction` on empty lists, mismatched lengths, non-positive coefficients, or negative available moles.

     Example: `limitingReagent {stoichCoeffs = [IntInf.fromInt 2, IntInf.fromInt 1], molesAvailable = [Rational.fromInt 3, Rational.fromInt 2]} = {limitingIndex = 0, reactionExtent = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)}` *)
  val limitingReagent : {
    stoichCoeffs : IntInf.int list,
    molesAvailable : Rational.t list
  } -> {
    limitingIndex : int,
    reactionExtent : Rational.t
  }
end
