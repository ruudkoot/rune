(* REPL display options and automatic `Compiler.addPrettyPrinter` hook for
   `PariGen.t`.

   When `lib/compat/pari` is loaded in `rune-repl` via `--library compat/pari`
   or `:load compat/pari`, `PariRepl` automatically installs a custom
   pretty-printer formatting `PariGen.t` values via `PariGen.formatGen`. In
   batch programs compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `gp` interactive output (`GEN` formatter); SageMath
   `cypari2` `Gen.__repr__`. *)
signature PARI_REPL =
sig
  (* Formatting options controlling REPL display of dynamic PARI/GP values. *)
  type print_options = {
    bitPrec : int,     (* Bit precision used to format `t_REAL` and `t_COMPLEX` values (default `128`). *)
    seriesPrec : int,  (* Series precision recorded in the formatting context (default `16`). *)
    maxChars : int     (* Maximum total characters before summarizing huge outputs (`0` = unlimited, default `512`). *)
  }

  (* Default PARI REPL print options (`bitPrec = 128`, `seriesPrec = 16`, `maxChars = 512`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL PARI print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyPariGen depth args g` formats `PariGen.t` for `Compiler.addPrettyPrinter`. *)
  val prettyPariGen : int -> unit -> PariGen.t -> Compiler.pretty

  (* `installPrinters ()` re-installs the `Compiler.addPrettyPrinter` hook for `PariGen.t`. *)
  val installPrinters : unit -> unit
end
