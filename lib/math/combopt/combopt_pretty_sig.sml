(* Pretty-printing and structured summary tables for combinatorial OR models and solutions.

   Formats knapsack, set cover, bin packing, scheduling, and QAP results as
   `Pretty.doc` layouts and ASCII strings via `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `OptPretty`; `RoutingPretty`; `CpSatPretty`.

   See also: `KNAPSACK`, `SET_COVER`, `BIN_PACK`, `SCHEDULE`, `QAP`, `COMBOPT_REPL` *)
signature COMBOPT_PRETTY =
sig
  (* Formatting options controlling item/row truncation and target layout width. *)
  type print_options = {
    maxItems : int, (* Maximum selected items, subsets, or bins shown before summarizing. *)
    maxRows : int,  (* Maximum tasks, jobs, or rows displayed before summarizing. *)
    lineWidth : int (* Target document layout width in columns. *)
  }

  (* Default formatting options (`maxItems = 16`, `maxRows = 16`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `knapsackSolutionDoc opts sol` renders a `Knapsack.solution` summary document. *)
  val knapsackSolutionDoc : print_options -> Knapsack.solution -> unit Pretty.doc

  (* `setCoverModelDoc opts m` renders a structural summary of `SetCover.model` `m`. *)
  val setCoverModelDoc : print_options -> SetCover.model -> unit Pretty.doc

  (* `setCoverSolutionDoc opts sol` renders a `SetCover.solution` summary document. *)
  val setCoverSolutionDoc : print_options -> SetCover.solution -> unit Pretty.doc

  (* `vbpSolutionDoc opts sol` renders a `BinPack.vbp_solution` summary document. *)
  val vbpSolutionDoc : print_options -> BinPack.vbp_solution -> unit Pretty.doc

  (* `pack2dSolutionDoc opts sol` renders a `BinPack.pack2d_solution` summary document. *)
  val pack2dSolutionDoc : print_options -> BinPack.pack2d_solution -> unit Pretty.doc

  (* `jsspSolutionDoc opts sol` renders a `Schedule.jssp_solution` summary document. *)
  val jsspSolutionDoc : print_options -> Schedule.jssp_solution -> unit Pretty.doc

  (* `rcpspSolutionDoc opts sol` renders a `Schedule.rcpsp_solution` summary document. *)
  val rcpspSolutionDoc : print_options -> Schedule.rcpsp_solution -> unit Pretty.doc

  (* `courseSolutionDoc opts sol` renders a `Schedule.course_solution` summary document. *)
  val courseSolutionDoc : print_options -> Schedule.course_solution -> unit Pretty.doc

  (* `qapSolutionDoc opts sol` renders a `Qap.solution` summary document. *)
  val qapSolutionDoc : print_options -> Qap.solution -> unit Pretty.doc

  (* `setCoverModelToString m` renders `m` to an ASCII string using `defaultOptions`. *)
  val setCoverModelToString : SetCover.model -> string

  (* `setCoverModelToStringWith opts m` renders `m` to an ASCII string using `opts`. *)
  val setCoverModelToStringWith : print_options -> SetCover.model -> string

  (* `knapsackSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val knapsackSolutionToString : Knapsack.solution -> string

  (* `setCoverSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val setCoverSolutionToString : SetCover.solution -> string

  (* `vbpSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val vbpSolutionToString : BinPack.vbp_solution -> string

  (* `jsspSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val jsspSolutionToString : Schedule.jssp_solution -> string

  (* `rcpspSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val rcpspSolutionToString : Schedule.rcpsp_solution -> string

  (* `qapSolutionToString sol` renders `sol` to an ASCII string using `defaultOptions`. *)
  val qapSolutionToString : Qap.solution -> string
end
