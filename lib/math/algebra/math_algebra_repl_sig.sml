(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Zn.ring`, `Zn.elem`, `FiniteField.field`, and `FiniteField.elt`.

   When `lib/math/algebra` is loaded in `rune-repl` via `--library math/algebra`
   or `:load math/algebra`, `MathAlgebraRepl` automatically installs custom
   pretty-printers for modular integer rings and finite fields. In batch programs
   compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `t_INTMOD` / `t_FFELT` output; SageMath `IntegerMod`
   and `FiniteField` display. *)
signature MATH_ALGEBRA_REPL =
sig
  (* Formatting options controlling REPL display of `Zn` and `FiniteField` values. *)
  type print_options = {
    varName : string,     (* Generator variable name for `FiniteField.elt` polynomials (default `"a"`). *)
    showModWrapper : bool (* When `true`, format `Zn.elem` as `Mod(k)` instead of bare `k`. *)
  }

  (* Default algebra REPL print options (`varName = "a"`, `showModWrapper = false`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL algebra print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyZnRing depth args r` formats `Zn.ring` for `Compiler.addPrettyPrinter`. *)
  val prettyZnRing : int -> unit -> Zn.ring -> Compiler.pretty

  (* `prettyZnElem depth args x` formats `Zn.elem` for `Compiler.addPrettyPrinter`. *)
  val prettyZnElem : int -> unit -> Zn.elem -> Compiler.pretty

  (* `prettyFiniteField depth args f` formats `FiniteField.field` for `Compiler.addPrettyPrinter`. *)
  val prettyFiniteField : int -> unit -> FiniteField.field -> Compiler.pretty

  (* `prettyFiniteFieldElt depth args x` formats `FiniteField.elt` for `Compiler.addPrettyPrinter`. *)
  val prettyFiniteFieldElt : int -> unit -> FiniteField.elt -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/math/algebra`. *)
  val installPrinters : unit -> unit
end
