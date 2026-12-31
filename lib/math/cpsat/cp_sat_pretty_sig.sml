(* Pretty-printing and structured summary tables for CP-SAT models and responses.

   Formats immutable `CpModel.t` handles and `CpSolver.response` records via
   `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `OptPretty`; OR-Tools `CpModelStats` / `CpSolverResponseStats`.

   See also: `CP_MODEL`, `CP_SOLVER`, `CPSAT_REPL` *)
signature CPSAT_PRETTY =
sig
  (* Formatting options controlling numeric precision, variable truncation, and layout width. *)
  type print_options = {
    precision : int, (* Fractional or significant digits for numeric values (`>= 0`). *)
    maxVars : int,   (* Maximum solution entries shown before summarizing with `...`. *)
    lineWidth : int  (* Target document layout width in columns. *)
  }

  (* Default CP-SAT pretty-printing options (`precision = 6`, `maxVars = 16`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `modelDoc opts m` renders a structured summary of immutable model `m` as a `Pretty` document. *)
  val modelDoc : print_options -> CpModel.t -> unit Pretty.doc

  (* `responseDoc opts resp` renders a `CpSolver.response` summary table as a `Pretty` document. *)
  val responseDoc : print_options -> CpSolver.response -> unit Pretty.doc

  (* `modelToString m` renders `m` to a plain ASCII string using `defaultOptions`. *)
  val modelToString : CpModel.t -> string

  (* `modelToStringWith opts m` renders `m` to a plain ASCII string using `opts`. *)
  val modelToStringWith : print_options -> CpModel.t -> string

  (* `responseToString resp` renders `resp` to a plain ASCII string using `defaultOptions`. *)
  val responseToString : CpSolver.response -> string

  (* `responseToStringWith opts resp` renders `resp` to a plain ASCII string using `opts`. *)
  val responseToStringWith : print_options -> CpSolver.response -> string
end
