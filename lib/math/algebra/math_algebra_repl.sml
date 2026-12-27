(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Zn.ring`, `Zn.elem`, `FiniteField.field`, and `FiniteField.elt`.

   Implements: MATH_ALGEBRA_REPL *)
structure MathAlgebraRepl :> MATH_ALGEBRA_REPL =
struct
  type print_options = {
    varName : string,
    showModWrapper : bool
  }

  val defaultOptions : print_options = {
    varName = "a",
    showModWrapper = false
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  val formatFieldHandle : FiniteField.field =
    FiniteField.init (IntInf.fromInt 2, 1)

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun prettyZnRing (depth : int) () (r : Zn.ring) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.type")],
         [Compiler.PrettyString ("Z/" ^ intInfToAscii (Zn.modulus r) ^ "Z")])

  fun prettyZnElem (depth : int) () (x : Zn.elem) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val s = intInfToAscii (Zn.lift x)
        val txt = if #showModWrapper opts then "Mod(" ^ s ^ ")" else s
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString txt])
      end

  fun prettyFiniteField (depth : int) () (f : FiniteField.field) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val p = FiniteField.prime f
        val n = FiniteField.degree f
        val txt = "F_{" ^ intInfToAscii p ^ "^" ^ Int.toString n ^ "}"
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.type")],
           [Compiler.PrettyString txt])
      end

  fun prettyFiniteFieldElt (depth : int) () (x : FiniteField.elt) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val v = if String.size (#varName opts) = 0 then "a" else #varName opts
        val txt = FiniteField.toString (formatFieldHandle, v, x)
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString txt])
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyZnRing;
     Compiler.addPrettyPrinter prettyZnElem;
     Compiler.addPrettyPrinter prettyFiniteField;
     Compiler.addPrettyPrinter prettyFiniteFieldElt)

  val () = installPrinters ()
end
