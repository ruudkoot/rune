(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for core `lib/units` types.

   Covers `Dimension.t`, `Unit.t`, `Quantity.t`, `Quantity.point`,
   `ExactQuantity.t`, `UncertainQuantity.t`, and `QuantityVec.t`, activated
   upon `rune-repl --library units` or `:load units`.

   Area: Science and engineering

   Equivalents: `Pint` / `Astropy Units` / Julia `Unitful.jl` REPL display. *)
signature UNITS_REPL =
sig
  (* Display options controlling ASCII vs UTF-8 output, vector preview count, and significant digits. *)
  type print_options = {
    ascii : bool,
    maxVecPreview : int,
    sigDigits : int option
  }

  (* Default print options (`ascii = false`, `maxVecPreview = 8`, `sigDigits = NONE`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL units print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and legacy refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the synchronized active print options. *)
  val getPrintOptions : unit -> print_options

  (* When `true`, render 7-bit ASCII unit formatting instead of UTF-8 symbols (default `false`). *)
  val ascii : bool ref

  (* Maximum vector elements previewed in REPL output for `QuantityVec.t` (default `8`). *)
  val maxVecPreview : int ref

  (* Optional significant digits for REPL quantity display (`NONE` uses round-trip formatting). *)
  val sigDigits : int option ref

  (* `prettyDim d` formats `d` as a `unit Pretty.doc` using `!ascii`. *)
  val prettyDim : Dimension.t -> unit Pretty.doc

  (* `prettyUnit u` formats `u` as a `unit Pretty.doc` using `!ascii`. *)
  val prettyUnit : Unit.t -> unit Pretty.doc

  (* `prettyQty q` formats `q` as a `unit Pretty.doc` using `!ascii` and `!sigDigits`. *)
  val prettyQty : Quantity.t -> unit Pretty.doc

  (* `prettyPoint p` formats affine point `p` as a `unit Pretty.doc`. *)
  val prettyPoint : Quantity.point -> unit Pretty.doc

  (* `prettyExact q` formats exact rational quantity `q` as a `unit Pretty.doc`. *)
  val prettyExact : ExactQuantity.t -> unit Pretty.doc

  (* `prettyUncertain q` formats uncertain quantity `q` as a `unit Pretty.doc`. *)
  val prettyUncertain : UncertainQuantity.t -> unit Pretty.doc

  (* `prettyVec v` formats `QuantityVec.t` summary and preview as a `unit Pretty.doc`. *)
  val prettyVec : QuantityVec.t -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for core `lib/units` types; zero-cost no-op outside the REPL. *)
  val installPrinters : unit -> unit
end
