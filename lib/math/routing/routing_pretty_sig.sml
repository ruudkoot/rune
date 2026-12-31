(* Pretty-printing and structured summary tables for routing models,
   solutions, and independent checker reports via `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `OptPretty`; `SparsePretty`.

   See also: `ROUTING_MODEL`, `ROUTING_SOLVER`, `ROUTING_CHECKER`, `ROUTING_REPL` *)
signature ROUTING_PRETTY =
sig
  (* Formatting options controlling route truncation and target column width. *)
  type print_options = {
    maxRoutes : int, (* Maximum active vehicle routes displayed before summarizing with `...`. *)
    maxStops : int,  (* Maximum stops displayed per route before summarizing with `...`. *)
    lineWidth : int  (* Target document layout width in columns. *)
  }

  (* Default routing pretty-printing options (`maxRoutes = 12`, `maxStops = 24`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `modelDoc opts m` renders a structured summary of immutable `RoutingModel.t` `m`. *)
  val modelDoc : print_options -> RoutingModel.t -> unit Pretty.doc

  (* `solutionDoc opts (m, sol)` renders a structured summary table of `sol` for `m`. *)
  val solutionDoc : print_options -> RoutingModel.t * RoutingSolver.solution -> unit Pretty.doc

  (* `reportDoc opts rep` renders an independent `RoutingChecker.report` summary document. *)
  val reportDoc : print_options -> RoutingChecker.report -> unit Pretty.doc

  (* `modelToString m` renders `m` to a plain ASCII string using `defaultOptions`. *)
  val modelToString : RoutingModel.t -> string

  (* `modelToStringWith opts m` renders `m` to a plain ASCII string using `opts`. *)
  val modelToStringWith : print_options -> RoutingModel.t -> string

  (* `solutionToString (m, sol)` renders `sol` to a plain ASCII string using `defaultOptions`. *)
  val solutionToString : RoutingModel.t * RoutingSolver.solution -> string

  (* `solutionToStringWith opts (m, sol)` renders `sol` to a plain ASCII string using `opts`. *)
  val solutionToStringWith : print_options -> RoutingModel.t * RoutingSolver.solution -> string
end
