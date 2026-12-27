(* REPL display options and automatic `Compiler.addPrettyPrinter` hook for
   `Rational.t`.

   Implements: RATIONAL_REPL *)
structure RationalRepl :> RATIONAL_REPL =
struct
  type print_options = {
    maxDigits : int,
    showUnitDen : bool
  }

  val defaultOptions : print_options = {
    maxDigits = 0,
    showUnitDen = false
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun formatRational (opts : print_options) (r : Rational.t) : string =
    let
      val base =
        if #showUnitDen opts andalso Rational.isInt r then
          Rational.toString r ^ "/1"
        else
          Rational.toString r
      val cap = #maxDigits opts
    in
      if cap > 0 andalso String.size base > cap then
        let
          val keep = Int.max (4, Int.quot (cap - 3, 2))
          val n = String.size base
        in
          if 2 * keep + 3 >= n then base
          else
            String.substring (base, 0, keep)
            ^ "..."
            ^ String.substring (base, n - keep, keep)
        end
      else
        base
    end

  fun prettyRational (depth : int) () (r : Rational.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val text = formatRational (!replOptions) r
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString text])
      end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyRational

  val () = installPrinters ()
end
