(* Daylight SMARTS substructure patterns, VF2 stereo-aware substructure matching,
   molecular graph isomorphism, and state-bounded Maximum Common Substructure.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, `GraphIso`, `GraphStruct` *)
signature CHEM_SMARTS =
sig
  (* Compiled SMARTS substructure pattern with prebuilt query graph. *)
  type pattern

  (* Atom compatibility mode for Maximum Common Substructure (`findMcs`). *)
  datatype mcs_atom_compare =
      McsAtomExact     (* Require matching atomic number, formal charge, isotope, and aromaticity. *)
    | McsAtomAny       (* Match any pair of atoms regardless of element. *)
    | McsAtomElements  (* Require matching atomic number while ignoring aromaticity and charge. *)

  (* Bond compatibility mode for Maximum Common Substructure (`findMcs`). *)
  datatype mcs_bond_compare =
      McsBondOrderExact    (* Require exact bond order and aromaticity match. *)
    | McsBondAny           (* Match any bond pair regardless of order. *)
    | McsBondOrderRelaxed  (* Allow `Aromatic` bonds to match `Single` or `Double` bonds. *)

  (* Configuration record controlling `findMcs` atom/bond matching, ring rules, and state caps. *)
  type mcs_options = {
    atomCompare : mcs_atom_compare,  (* Atom equivalence rule. *)
    bondCompare : mcs_bond_compare,  (* Bond equivalence rule. *)
    ringMatchesRingOnly : bool,      (* Restrict ring atoms/bonds to match ring atoms/bonds only. *)
    completeRingsOnly : bool,        (* Require matched ring bonds to lie inside closed matched rings. *)
    limits : ChemLimits.limits       (* Resource and search-state caps enforcing `maxMcsStates`. *)
  }

  (* `compile s` compiles a Daylight SMARTS pattern string `s` using `ChemLimits.defaults`.

     Raises: `ChemError.Error` on syntax errors, invalid elements, or exceeded limits.

     Example: `toString (compile "[#6]~[#8]") = "[#6]~[#8]"` *)
  val compile : string -> pattern

  (* `compileWith lim s` compiles a Daylight SMARTS pattern string `s` enforcing limits `lim`.

     Raises: `ChemError.Error` on syntax errors or exceeded `lim` (including `maxRecursiveSmartsDepth`).

     Example: `toString (compileWith ChemLimits.strict "c1ccccc1") = "c1ccccc1"` *)
  val compileWith : ChemLimits.limits -> string -> pattern

  (* `toString pat` returns the SMARTS string representation of `pat`.

     Example: `toString (compile "C=O") = "C=O"` *)
  val toString : pattern -> string

  (* `matches (pat, mol)` returns all unique-embedding target atom index lists matching `pat` in `mol`.

     Auto-sanitizes `Unsanitized` targets and enforces `maxMatchStates`.

     Raises: `ChemError.Error` on limit errors or invalid sanitization of `mol`.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in length (matches (compile "C-C", ChemMol.Builder.freeze b)) = 1 end` *)
  val matches : pattern * ChemMol.t -> ChemMol.atom_id list list

  (* `hasMatch (pat, mol)` is `true` iff `pat` matches at least once in `mol`.

     Auto-sanitizes `Unsanitized` targets and enforces `maxMatchStates`.

     Raises: `ChemError.Error` on limit errors or invalid sanitization of `mol`.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) val m = ChemMol.Builder.freeze b in hasMatch (compile "[CX4;H3]", m) andalso not (hasMatch (compile "c1ccccc1", m)) end` *)
  val hasMatch : pattern * ChemMol.t -> bool

  (* `isIsomorphic {includeStereo} (m1, m2)` tests whether `m1` and `m2` are isomorphic molecular graphs.

     Auto-sanitizes `Unsanitized` inputs and checks tetrahedral and double-bond stereochemistry when `includeStereo` is `true`.

     Raises: `ChemError.Error` on limit errors or invalid sanitization.

     Example: `isIsomorphic {includeStereo = true} (ChemMol.empty, ChemMol.empty)` *)
  val isIsomorphic : {includeStereo : bool} -> ChemMol.t * ChemMol.t -> bool

  (* `findMcs opts mols` finds a maximum common connected subgraph across `mols`.

     Uses state-bounded branch-and-bound respecting `maxMcsStates`, setting `canceled` if truncated.

     Raises: `ChemError.Error` on limit errors or invalid sanitization of any molecule in `mols`.

     Example: `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) val m = ChemMol.Builder.freeze b in #numAtoms (findMcs {atomCompare = McsAtomElements, bondCompare = McsBondOrderExact, ringMatchesRingOnly = false, completeRingsOnly = false, limits = ChemLimits.defaults} [m, m]) = 2 end` *)
  val findMcs : mcs_options -> ChemMol.t list -> {
    numAtoms : int,
    numBonds : int,
    smarts : string,
    canceled : bool
  }
end
