(* Shallow vendor-isolated Google OR-Tools v10.0 FlatZinc 2.0 facade.

   Delegates FlatZinc 2.0 string and file parsing, mznlib predicate flattening,
   CP-SAT solving, AST solution verification, and MiniZinc formatting 100% to
   `FlatZinc` and `CpSatIo`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/flatzinc` (`ParseFlatzincString`,
   `ParseFlatzincFile`, `SolveFzWithCpModelProto`, `CheckSolution`).

   See also: `FLATZINC`, `CPSAT_IO`, `CP_SOLVER` *)
signature ORTOOLS_FLATZINC =
sig
  (* Parsed FlatZinc 2.0 AST model aliasing `FlatZinc.model`. *)
  type model = FlatZinc.model

  (* FlatZinc solve result aliasing `FlatZinc.solution`. *)
  type solution = FlatZinc.solution

  (* Assigned scalar or set value replicated from `FlatZinc.sol_val`. *)
  datatype sol_val = datatype FlatZinc.sol_val

  (* CP-SAT solver configuration options aliasing `CpSolver.options`. *)
  type options = CpSolver.options

  (* Default solver options (`CpSolver.defaultOptions`). *)
  val defaultOptions : options

  (* `parse lim text` parses FlatZinc 2.0 source string `text` enforcing `lim`.

     Raises: `CpSatError.Error` (`CodecError` or `LimitExceeded`) on syntax errors or exceeded limits. *)
  val parse : CpSatLimits.t -> string -> model

  (* `parseFile lim path` reads and parses a plain or `.gz` FlatZinc 2.0 file capped by `lim`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on syntax, gzip, or resource limit failures. *)
  val parseFile : CpSatLimits.t -> string -> model

  (* `solve opts model` flattens and solves `model` under `opts` via `FlatZinc.solve`.

     Raises: `CpSatError.Error` on flattening, option, or limit failures. *)
  val solve : options -> model -> solution

  (* `solveString opts text` parses and solves FlatZinc 2.0 string `text` under `opts`.

     Raises: `CpSatError.Error` on parse, flattening, option, or limit failures. *)
  val solveString : options -> string -> solution

  (* `solveFile opts path` reads, parses, and solves a plain or `.gz` FlatZinc 2.0 file under `opts`.

     Raises: `IO.Io` on file read errors.

     Raises: `CpSatError.Error` on parse, gzip, flattening, option, or limit failures. *)
  val solveFile : options -> string -> solution

  (* `checkSolution (model, values)` independently verifies `values` against `model`'s AST. *)
  val checkSolution : model * (string * sol_val) list -> string option

  (* `formatSolution (model, sol)` formats `sol` in standard MiniZinc output syntax. *)
  val formatSolution : model * solution -> string
end
