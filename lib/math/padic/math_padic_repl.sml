(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Padic.field` and `Padic.t`.

   Implements: MATH_PADIC_REPL *)
structure MathPadicRepl :> MATH_PADIC_REPL =
struct
  type print_options = {
    prime : IntInf.int option
  }

  val defaultOptions : print_options = {
    prime = NONE
  }

  val replOptions : print_options ref = ref defaultOptions

  val cachedField : (IntInf.int * Padic.field) option ref = ref NONE

  fun getFieldOpt (pOpt : IntInf.int option) : Padic.field option =
    case pOpt of
      NONE => NONE
    | SOME p =>
        (case !cachedField of
           SOME (p0, f0) =>
             if IntInf.compare (p, p0) = EQUAL then SOME f0
             else
               let val f = Padic.makeField p
               in cachedField := SOME (p, f); SOME f end
         | NONE =>
             let val f = Padic.makeField p
             in cachedField := SOME (p, f); SOME f end)

  fun setPrintOptions (opts : print_options) : unit =
    (ignore (getFieldOpt (#prime opts));
     replOptions := opts)

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun formatSummary (x : Padic.t) : string =
    if Padic.isZero x then
      "O(p^" ^ intToAscii (Padic.valuation x) ^ ")"
    else
      let
        val v = Padic.valuation x
        val k = Padic.relPrec x
      in
        if v = 0 then
          "<padic O(p^" ^ intToAscii k ^ ")>"
        else
          "<padic p^" ^ intToAscii v ^ " * (u + O(p^" ^ intToAscii k ^ "))>"
      end

  fun prettyPadicField (depth : int) () (f : Padic.field) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.type")],
         [Compiler.PrettyString ("Q_" ^ intInfToAscii (Padic.prime f))])

  fun prettyPadic (depth : int) () (x : Padic.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val text =
          (case getFieldOpt (#prime opts) of
             SOME f => Padic.toString (f, x)
           | NONE => formatSummary x)
          handle MathError.Error _ => formatSummary x
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString text])
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyPadicField;
     Compiler.addPrettyPrinter prettyPadic)

  val () = installPrinters ()
end
