(* Core chemical reactions, SMIRKS-template reaction execution, and exact
   `Rational.t` stoichiometric equation balancing via `RatMat`.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_SMARTS`, `CHEM_LIMITS`, `Rational`, `RatMat` *)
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

  (* `fromTemplates cfg` constructs a `reaction` carrying optional SMARTS template strings alongside component molecules.

     Example: `title (fromTemplates {reactants = [], agents = [], products = [], reactantSmarts = NONE, agentSmarts = NONE, productSmarts = NONE, props = [], title = "t1"}) = "t1"` *)
  val fromTemplates : {
    reactants : ChemMol.t list,
    agents : ChemMol.t list,
    products : ChemMol.t list,
    reactantSmarts : string list option,
    agentSmarts : string list option,
    productSmarts : string list option,
    props : (string * string) list,
    title : string
  } -> reaction

  (* `templateSmarts rxn` returns the optional SMARTS template string lists stored on `rxn`.

     Example: `#reactantSmarts (templateSmarts (fromParts {reactants = [], agents = [], products = [], props = [], title = ""})) = NONE` *)
  val templateSmarts : reaction -> {
    reactantSmarts : string list option,
    agentSmarts : string list option,
    productSmarts : string list option
  }

  (* `templateMolFromSmarts lim s` parses a single reaction SMARTS component `s` into its skeleton `ChemMol.t`.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim`.

     Example: `ChemMol.atomCount (templateMolFromSmarts ChemLimits.defaults "[C:1](=[O:2])[OH]") = 3` *)
  val templateMolFromSmarts : ChemLimits.limits -> string -> ChemMol.t

  (* `reactants rxn` returns the reactant molecules or template representations of `rxn`.

     Example: `List.length (reactants (fromParts {reactants = [ChemMol.empty], agents = [], products = [], props = [], title = ""})) = 1` *)
  val reactants : reaction -> ChemMol.t list

  (* `agents rxn` returns the spectator/catalyst/solvent agent molecules of `rxn`.

     Example: `List.length (agents (fromParts {reactants = [], agents = [ChemMol.empty], products = [], props = [], title = ""})) = 1` *)
  val agents : reaction -> ChemMol.t list

  (* `products rxn` returns the product molecules or template representations of `rxn`.

     Example: `List.length (products (fromParts {reactants = [], agents = [], products = [ChemMol.empty], props = [], title = ""})) = 1` *)
  val products : reaction -> ChemMol.t list

  (* `props rxn` returns reaction-level key-value metadata properties (such as RDfile `$DTYPE`/`$DATUM` entries). *)
  val props : reaction -> (string * string) list

  (* `title rxn` returns the reaction title string (`""` if unset).

     Example: `title (fromParts {reactants = [], agents = [], products = [], props = [], title = "rxnA"}) = "rxnA"` *)
  val title : reaction -> string

  (* ---- SMIRKS reaction execution ---- *)

  (* `runReactants {limits, maxProducts} rxn mols` executes `rxn` against input reactant molecules `mols`.

     Matches each reactant template via `ChemSmarts.matches`, enumerates up to `maxProducts` Cartesian product
     combinations, transfers atom-mapped atoms and substituents, updates bonds/charges/isotopes/stereo, and
     sanitizes each product molecule.

     Raises: `ChemError.Error` with `Reaction` on empty templates, reactant count mismatches, or negative `maxProducts`,
     or with `LimitExceeded` / `Valence` / `Aromaticity` if limits or sanitization fail.

     Example: `let val rxn = fromTemplates {reactants = [templateMolFromSmarts ChemLimits.defaults "[C:1]=[O:2]"], agents = [], products = [templateMolFromSmarts ChemLimits.defaults "[C:1]-[O:2]"], reactantSmarts = SOME ["[C:1]=[O:2]"], agentSmarts = NONE, productSmarts = SOME ["[C:1]-[O:2]"], props = [], title = ""} val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val _ = ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in List.length (runReactants {limits = ChemLimits.defaults, maxProducts = 4} rxn [ChemMol.Builder.freeze b]) = 1 end` *)
  val runReactants : {limits : ChemLimits.limits, maxProducts : int}
                     -> reaction -> ChemMol.t list -> ChemMol.t list list

  (* ---- Exact rational stoichiometry and reaction mass analysis ---- *)

  (* `balanceEquation {reactants, products, reactantCharges, productCharges}` solves exact stoichiometric coefficients over `Rational.t` via `RatMat.ker`.

     Builds the `(E + 1) x (R + P)` element and charge conservation matrix, computes exact nullspace
     basis via `RatMat.ker`, and clears denominators via `RatMat.clearDenom` and `IntInf` GCD to coprime positive integers.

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

     Example: `let val mk = fn fs => let val b = ChemMol.Builder.new () val _ = List.app (fn z => ignore (ChemMol.Builder.addAtom (b, {atomicNum = z, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}))) fs in ChemMol.Builder.freeze b end val rxn = fromParts {reactants = [mk [6], mk [8]], agents = [], products = [mk [6, 8]], props = [], title = ""} in Real.abs (#atomEconomy (reactionMassSummary rxn) - 100.0) < 1.0e~6 end` *)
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
