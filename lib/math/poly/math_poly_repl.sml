(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `IntPoly.t` and `RatPoly.t`.

   Implements: MATH_POLY_REPL *)
structure MathPolyRepl :> MATH_POLY_REPL =
struct
  type print_options = {
    varName : string,
    maxDegree : int
  }

  val defaultOptions : print_options = {
    varName = "x",
    maxDegree = 64
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effVar (opts : print_options) : string =
    if String.size (#varName opts) = 0 then "x" else #varName opts

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun formatIntPoly (opts : print_options) (p : IntPoly.t) : string =
    let
      val v = effVar opts
      val deg = IntPoly.degree p
      val cap = #maxDegree opts
    in
      if cap > 0 andalso deg > cap then
        "IntPoly(deg=" ^ Int.toString deg
        ^ ", var=" ^ v
        ^ ", lead=" ^ intInfToAscii (IntPoly.lead p)
        ^ ", const=" ^ intInfToAscii (IntPoly.coeff (p, 0)) ^ ")"
      else
        IntPoly.toString (v, p)
    end

  fun formatRatPoly (opts : print_options) (p : RatPoly.t) : string =
    let
      val v = effVar opts
      val deg = RatPoly.degree p
      val cap = #maxDegree opts
    in
      if cap > 0 andalso deg > cap then
        "RatPoly(deg=" ^ Int.toString deg
        ^ ", var=" ^ v
        ^ ", lead=" ^ Rational.toString (RatPoly.lead p)
        ^ ", const=" ^ Rational.toString (RatPoly.coeff (p, 0)) ^ ")"
      else
        RatPoly.toString (v, p)
    end

  fun prettyIntPoly (depth : int) () (p : IntPoly.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString (formatIntPoly (!replOptions) p)])

  fun prettyRatPoly (depth : int) () (p : RatPoly.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString (formatRatPoly (!replOptions) p)])

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyIntPoly;
     Compiler.addPrettyPrinter prettyRatPoly)

  val () = installPrinters ()
end
