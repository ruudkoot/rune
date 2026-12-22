(* Chemical perception, sanitization, ring detection (SSSR and Vismara relevant
   cycles), pluggable aromaticity models, Edmonds' Blossom Kekulization, IUPAC
   2013 CIP stereochemistry, and `nauty` canonical atom ranking.

   Area: Science and engineering

   See also: `CHEM_MOL`, `CHEM_LIMITS`, `GraphStruct`, `GraphMatch`, `GraphIso` *)
signature CHEM_PERCEIVE =
sig
  (* Configuration record controlling molecular sanitization and perception. *)
  type sanitize_options = {
    aromaticity : ChemMol.aromaticity_model, (* Aromaticity model applied to ring systems. *)
    assignCip : bool,                        (* Whether to perceive and assign IUPAC 2013 CIP labels. *)
    kekulizeCheck : bool,                    (* Whether to verify Kekulizability of aromatic systems via Blossom matching. *)
    limits : ChemLimits.limits               (* Resource caps enforced during ring and perception passes. *)
  }

  (* Default sanitization options (`AromaticityRdkit`, `assignCip = true`, `kekulizeCheck = true`, `ChemLimits.defaults`).

     Example: `#aromaticity defaultOptions = ChemMol.AromaticityRdkit andalso #assignCip defaultOptions` *)
  val defaultOptions : sanitize_options

  (* `sanitize opts mol` perceives rings, aromaticity, Kekulizability, valences, implicit hydrogens, hybridization, conjugation, and optional CIP stereochemistry.

     Transitions `sanitizeState` from `Unsanitized` to `Sanitized (#aromaticity opts)`.

     Raises: `ChemError.Error` on valence violations, unkekulizable aromatic systems, or exceeded limits.

     Example: `ChemMol.sanitizeState (sanitize defaultOptions ChemMol.empty) = ChemMol.Sanitized ChemMol.AromaticityRdkit` *)
  val sanitize : sanitize_options -> ChemMol.t -> ChemMol.t

  (* `perceiveRings lim mol` computes SSSR (`GraphStruct.minimumCycleBasis`) and Vismara relevant cycles (`GraphStruct.relevantCycles`).

     Raises: `ChemError.Error` with `LimitExceeded` if atom, bond, or cycle counts exceed `lim`.

     Example: `List.null (#sssr (perceiveRings ChemLimits.defaults ChemMol.empty))` *)
  val perceiveRings : ChemLimits.limits -> ChemMol.t -> ChemMol.ring_info

  (* `setAromaticity model mol` perceives aromatic rings and fused Hueckel systems under `model`.

     Populates `ringInfo` if absent and sets `aromatic` flags and `Aromatic` bond orders on qualifying cycles. *)
  val setAromaticity : ChemMol.aromaticity_model -> ChemMol.t -> ChemMol.t

  (* `kekulize {clearAromaticFlags} mol` converts `Aromatic` bonds into alternating `Double` and `Single` bonds via `GraphMatch.blossomCardinality`.

     When `clearAromaticFlags` is `true`, clears `aromatic` flags on atoms and bonds while preserving `conjugated`.

     Raises: `ChemError.Error` with `Aromaticity` if no valid Kekule matching exists.

     Example: `ChemMol.atomCount (kekulize {clearAromaticFlags = true} ChemMol.empty) = 0` *)
  val kekulize : {clearAromaticFlags : bool} -> ChemMol.t -> ChemMol.t

  (* `assignStereochemistry mol` perceives 2D/3D local parities and assigns full IUPAC 2013 CIP descriptors (`R`, `S`, `r`, `s`, `E`, `Z`).

     Evaluates Sequence Rules 1a, 1b, 2, 3, 4a, 4b, 4c, and 5 over a rooted hierarchical digraph with phantom duplicate atoms.

     Example: `ChemMol.atomCount (assignStereochemistry ChemMol.empty) = 0` *)
  val assignStereochemistry : ChemMol.t -> ChemMol.t

  (* `canonicalRanks {breakTies, includeStereo} mol` computes permutation-invariant canonical atom ranks using `GraphIso.canonicalNauty`.

     When `breakTies` is `true`, returns a bijection `0 .. atomCount mol - 1`; when `false`, symmetry-equivalent atoms in the same automorphism orbit share identical ranks.

     Example: `Vector.length (canonicalRanks {breakTies = true, includeStereo = true} ChemMol.empty) = 0` *)
  val canonicalRanks : {breakTies : bool, includeStereo : bool} -> ChemMol.t -> int vector
end
