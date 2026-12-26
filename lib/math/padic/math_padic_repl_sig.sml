(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Padic.field` and `Padic.t`.

   When `lib/math/padic` is loaded in `rune-repl` via `--library math/padic` or
   `:load math/padic`, `MathPadicRepl` automatically installs custom
   pretty-printers for p-adic fields and elements. Because `Padic.t` values do
   not embed their prime `p`, `prime = NONE` displays valuation and relative
   precision (`O(p^v)` / `<padic p^v * (u + O(p^k))>`), while setting
   `prime = SOME p` formats full base-`p` digit expansions via `Padic.toString`.
   In batch programs compiled by `rune`, printer registration is a zero-cost
   no-op.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_PADIC` output; FLINT `padic_print`; SageMath
   `pAdicGenericElement` display. *)
signature MATH_PADIC_REPL =
sig
  (* Formatting options controlling REPL display of p-adic numbers. *)
  type print_options = {
    prime : IntInf.int option  (* Optional prime `p` enabling full `Padic.toString` expansion. *)
  }

  (* Default p-adic REPL print options (`prime = NONE`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL p-adic print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts` (validating `#prime opts` if `SOME p`).

     Raises: `MathError.Error` with `NotPrime` if `#prime opts` is `SOME p` for non-prime `p`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyPadicField depth args f` formats `Padic.field` for `Compiler.addPrettyPrinter`. *)
  val prettyPadicField : int -> unit -> Padic.field -> Compiler.pretty

  (* `prettyPadic depth args x` formats `Padic.t` for `Compiler.addPrettyPrinter`. *)
  val prettyPadic : int -> unit -> Padic.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/math/padic`. *)
  val installPrinters : unit -> unit
end
