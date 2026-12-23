(* REPL display precision controls and `Compiler.addPrettyPrinter` hooks for
   `BigFloat.t`, `RealBall.t`, `ComplexBall.t`, `RealInf.t`, and `ComplexInf.t`.

   When `lib/math/realinf` is loaded in `rune-repl` via `--library math/realinf` or
   `:load math/realinf`, `RealInfRepl` automatically installs custom pretty-printers
   for all five numeric types. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Mathematics, time, and finance *)
signature REAL_INF_REPL =
sig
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
