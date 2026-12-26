(* REPL display options and automatic `Compiler.addPrettyPrinter` hook for
   `Rational.t`.

   When `lib/rational` is loaded in `rune-repl` via `--library rational` or
   `:load rational`, `RationalRepl` automatically installs a custom
   pretty-printer for exact rationals. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: Python `fractions.Fraction.__repr__`; SageMath `Rational`
   display; PARI/GP `t_FRAC` output. *)
signature RATIONAL_REPL =
sig
  (* Formatting options controlling REPL display of exact rational numbers. *)
  type print_options = {
    maxDigits : int,    (* Maximum total characters before summarizing huge fractions (`0` = unlimited). *)
    showUnitDen : bool  (* When `true`, format integers as `n/1` instead of `n`. *)
  }

  (* Default rational REPL print options (`maxDigits = 0`, `showUnitDen = false`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL rational print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyRational depth args r` formats `Rational.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRational : int -> unit -> Rational.t -> Compiler.pretty

  (* `installPrinters ()` re-installs the `Compiler.addPrettyPrinter` hook for `Rational.t`. *)
  val installPrinters : unit -> unit
end
