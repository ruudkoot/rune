(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `IntPoly.t` and `RatPoly.t`.

   When `lib/math/poly` is loaded in `rune-repl` via `--library math/poly` or
   `:load math/poly`, `MathPolyRepl` automatically installs custom
   pretty-printers for univariate integer and rational polynomials. In batch
   programs compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_POL` output; SymPy `Poly.__repr__`; SageMath
   univariate polynomial display. *)
signature MATH_POLY_REPL =
sig
  (* Formatting options controlling REPL display of univariate polynomials. *)
  type print_options = {
    varName : string,  (* Indeterminate variable name (default `"x"`). *)
    maxDegree : int    (* Maximum degree printed in full before summarizing (`0` = unlimited, default `64`). *)
  }

  (* Default polynomial REPL print options (`varName = "x"`, `maxDegree = 64`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL polynomial print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyIntPoly depth args p` formats `IntPoly.t` for `Compiler.addPrettyPrinter`. *)
  val prettyIntPoly : int -> unit -> IntPoly.t -> Compiler.pretty

  (* `prettyRatPoly depth args p` formats `RatPoly.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRatPoly : int -> unit -> RatPoly.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/math/poly`. *)
  val installPrinters : unit -> unit
end
