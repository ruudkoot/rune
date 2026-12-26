(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `IntMat.t` and `RatMat.t`.

   When `lib/math/linalg` is loaded in `rune-repl` via `--library math/linalg`
   or `:load math/linalg`, `MathLinalgRepl` automatically installs custom
   pretty-printers for exact integer and rational matrices. In batch programs
   compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_MAT` output; FLINT `fmpz_mat_print_pretty` /
   `fmpq_mat_print`; SageMath `Matrix` display. *)
signature MATH_LINALG_REPL =
sig
  (* Formatting options controlling REPL display of exact integer and rational matrices. *)
  type print_options = {
    maxRows : int,   (* Maximum rows displayed before ellipsis truncation (default `8`). *)
    maxCols : int,   (* Maximum columns displayed before ellipsis truncation (default `8`). *)
    lineWidth : int  (* Target line width before wrapping rows across lines (default `80`). *)
  }

  (* Default linear algebra REPL print options (`maxRows = 8`, `maxCols = 8`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL linear algebra print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyIntMat depth args m` formats `IntMat.t` for `Compiler.addPrettyPrinter`. *)
  val prettyIntMat : int -> unit -> IntMat.t -> Compiler.pretty

  (* `prettyRatMat depth args m` formats `RatMat.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRatMat : int -> unit -> RatMat.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/math/linalg`. *)
  val installPrinters : unit -> unit
end
