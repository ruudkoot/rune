(* Pretty-printing and structured summary tables for optimization models
   (`OptModel.t`), unified solutions, LP/NLP/MILP diagnostics, and KKT
   residuals via `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `SparsePretty`; `TensorPretty`; JuMP `solution_summary`.

   See also: `OPT_MODEL`, `OPT_REPL`, `PRETTY` *)
signature OPT_PRETTY =
sig
  (* Formatting options controlling numeric precision, variable truncation, and layout width. *)
  type print_options = {
    precision : int, (* Fractional or significant digits for numeric values (`>= 0`). *)
    maxVars : int,   (* Maximum decision vector entries shown before summarizing with `...`. *)
    lineWidth : int  (* Target document layout width in columns. *)
  }

  (* Default optimization pretty-printing options (`precision = 6`, `maxVars = 16`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `modelDoc opts m` renders a structured summary of immutable model `m` as a `Pretty` document. *)
  val modelDoc : print_options -> OptModel.t -> unit Pretty.doc

  (* `solutionDoc opts sol` renders a unified `OptModel.solution` summary table as a `Pretty` document. *)
  val solutionDoc : print_options -> OptModel.solution -> unit Pretty.doc

  (* `lpSolutionDoc opts sol` renders an `OptLp.solution` summary table as a `Pretty` document. *)
  val lpSolutionDoc : print_options -> OptLp.solution -> unit Pretty.doc

  (* `nlpSolutionDoc opts sol` renders an `OptNlp.solution` KKT diagnostic table as a `Pretty` document. *)
  val nlpSolutionDoc : print_options -> OptNlp.solution -> unit Pretty.doc

  (* `milpSolutionDoc opts sol` renders an `OptMilp.solution` bound/gap table as a `Pretty` document. *)
  val milpSolutionDoc : print_options -> OptMilp.solution -> unit Pretty.doc

  (* `modelToString m` renders `m` to a plain ASCII string using `defaultOptions`. *)
  val modelToString : OptModel.t -> string

  (* `modelToStringWith opts m` renders `m` to a plain ASCII string using `opts`. *)
  val modelToStringWith : print_options -> OptModel.t -> string

  (* `solutionToString sol` renders `sol` to a plain ASCII string using `defaultOptions`. *)
  val solutionToString : OptModel.solution -> string

  (* `solutionToStringWith opts sol` renders `sol` to a plain ASCII string using `opts`. *)
  val solutionToStringWith : print_options -> OptModel.solution -> string
end
