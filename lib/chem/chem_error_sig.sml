(* Structured cheminformatics, perception, format, symmetry, and solver error
   categories with `SourcePos` diagnostics.

   Area: Science and engineering

   Equivalents: RDKit `MolSanitizeException` / `Chem` error diagnostics;
   OpenBabel `OBMessageHandler`.

   See also: `CHEM_LIMITS`, `SourcePos` *)
signature CHEM_ERROR =
sig
  (* Machine-distinguishable category of a chemistry library failure. *)
  datatype category =
      Syntax         (* Lexical or grammatical error in a line notation or file. *)
    | Valence        (* Invalid atomic number, valence, or charge specification. *)
    | Aromaticity    (* Failed aromaticity perception or Kekulization matching. *)
    | Stereo         (* Invalid or contradictory stereochemical specification. *)
    | Format         (* Malformed file structure, record length, or argument. *)
    | LimitExceeded  (* Input size, ring size, or search state exceeded `ChemLimits.limits`. *)
    | Convergence    (* Numerical optimizer or iterative solver failed to converge. *)
    | Symmetry       (* Invalid space-group symbol, symmetry operation, or unit cell. *)
    | Reaction       (* Unbalanced stoichiometry, bad atom map, or invalid reaction rule. *)
    | Unsupported    (* Valid chemical feature outside the supported profile boundary. *)

  (* Raised on chemistry parsing, perception, modeling, or limit errors. *)
  exception Error of category SourcePos.diagnostic

  (* `fail (cat, code, msg)` raises `Error` with `SourcePos.emptySpan` and no context.

     Raises: `Error` always. *)
  val fail : category * string * string -> 'a

  (* `failAt (cat, code, sp, msg)` raises `Error` attached to source span `sp`.

     Raises: `Error` always. *)
  val failAt : category * string * SourcePos.span * string -> 'a

  (* `toString diag` formats `diag` as a single diagnostic line via `SourcePos.formatDiagnostic`.

     Example: `String.isPrefix "1:1:" (toString {category = Syntax, code = "C001", message = "bad", span = SourcePos.emptySpan, context = NONE})` *)
  val toString : category SourcePos.diagnostic -> string

  (* `categoryToString cat` returns the canonical constructor name of `cat`.

     Example: `categoryToString Aromaticity = "Aromaticity"` *)
  val categoryToString : category -> string
end
