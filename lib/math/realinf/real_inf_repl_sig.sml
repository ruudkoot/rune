(* REPL display precision controls, canonical `print_options`, and
   `Compiler.addPrettyPrinter` hooks for `BigFloat.t`, `RealBall.t`,
   `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t` backed by `PrettyRepl`.

   When `lib/math/realinf` is loaded in `rune-repl` via `--library math/realinf` or
   `:load math/realinf`, `RealInfRepl` automatically installs custom pretty-printers
   for all five numeric types. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: Arb `arb_printn` / `acb_printn`; SymPy `mpmath.mp.dps` REPL
   display; Python `decimal.getcontext().prec`. *)
signature REAL_INF_REPL =
sig
  (* Formatting options controlling REPL display precision, budget, style, and ASCII mode. *)
  type print_options = {
    digits : int,                (* Decimal digits shown (`[1, 100000]`, default `20`). *)
    maxBits : int,               (* Refinement bit budget (`[64, 1048576]`, default `1024`). *)
    style : RealInf.repl_style,  (* Active `RealInf.repl_style` (`StyleAuto` by default). *)
    ascii : bool                 (* When `true`, emit ASCII `+/-` instead of UTF-8 plus-minus (`false` by default). *)
  }

  (* Default realinf REPL print options (`digits = 20`, `maxBits = 1024`, `style = StyleAuto`, `ascii = false`). *)
  val defaultOptions : print_options

  (* Global mutable reference synchronized with `RealInf.repl*` display controls. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` clamps and applies `opts` to `replOptions` and `RealInf.repl*`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the active print options synchronized from `RealInf.repl*`. *)
  val getPrintOptions : unit -> print_options

  (* `setDigits d` sets `RealInf.replDigits` to `d` (clamped to `[1, 100000]`).

     Example: `(setDigits 25; getDigits () = 25)` *)
  val setDigits : int -> unit

  (* `getDigits ()` returns the current REPL decimal digit count `!RealInf.replDigits`. *)
  val getDigits : unit -> int

  (* `setMaxBits bits` sets `RealInf.replMaxBits` to `bits` (clamped to `[64, 1048576]`). *)
  val setMaxBits : int -> unit

  (* `getMaxBits ()` returns the current REPL refinement bit cap `!RealInf.replMaxBits`. *)
  val getMaxBits : unit -> int

  (* `setStyle style` sets `RealInf.replStyle` to `style`. *)
  val setStyle : RealInf.repl_style -> unit

  (* `getStyle ()` returns the current REPL display style `!RealInf.replStyle`. *)
  val getStyle : unit -> RealInf.repl_style

  (* `setAscii flag` sets `RealInf.replAscii` (`true` for ASCII `+/-`, `false` for UTF-8 plus-minus). *)
  val setAscii : bool -> unit

  (* `getAscii ()` returns `!RealInf.replAscii`. *)
  val getAscii : unit -> bool

  (* `prettyBigFloat depth args x` formats `BigFloat.t` for `Compiler.addPrettyPrinter`. *)
  val prettyBigFloat : int -> unit -> BigFloat.t -> Compiler.pretty

  (* `prettyRealBall depth args x` formats `RealBall.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRealBall : int -> unit -> RealBall.t -> Compiler.pretty

  (* `prettyComplexBall depth args z` formats `ComplexBall.t` for `Compiler.addPrettyPrinter`. *)
  val prettyComplexBall : int -> unit -> ComplexBall.t -> Compiler.pretty

  (* `prettyRealInf depth args x` formats `RealInf.t` for `Compiler.addPrettyPrinter`. *)
  val prettyRealInf : int -> unit -> RealInf.t -> Compiler.pretty

  (* `prettyComplexInf depth args z` formats `ComplexInf.t` for `Compiler.addPrettyPrinter`. *)
  val prettyComplexInf : int -> unit -> ComplexInf.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all five `Compiler.addPrettyPrinter` hooks in the active REPL session. *)
  val installPrinters : unit -> unit
end
