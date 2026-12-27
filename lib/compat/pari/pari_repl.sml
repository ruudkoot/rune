(* REPL display options and automatic `Compiler.addPrettyPrinter` hook for
   `PariGen.t`.

   Implements: PARI_REPL *)
structure PariRepl :> PARI_REPL =
struct
  type print_options = {
    bitPrec : int,
    seriesPrec : int,
    maxChars : int
  }

  val defaultOptions : print_options = {
    bitPrec = 128,
    seriesPrec = 16,
    maxChars = 512
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun clampInt (lo : int, hi : int, v : int) : int =
    if v < lo then lo else if v > hi then hi else v

  fun buildCtx (opts : print_options) : PariGen.ctx =
    let
      val bits = clampInt (1, BigFloat.maxPrecBits, #bitPrec opts)
      val sp = clampInt (1, 100000, #seriesPrec opts)
    in
      PariGen.withSeriesPrec (PariGen.withBitPrec (PariGen.defaultCtx, bits), sp)
    end

  fun summarize (maxC : int, s : string) : string =
    if maxC > 0 andalso String.size s > maxC then
      let
        val keep = Int.max (16, maxC - 3)
      in
        if keep >= String.size s then s
        else String.substring (s, 0, keep) ^ "..."
      end
    else
      s

  fun prettyPariGen (depth : int) () (g : PariGen.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val ctx = buildCtx opts
        val text = summarize (#maxChars opts, PariGen.formatGen (ctx, g))
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyString text])
      end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyPariGen

  val () = installPrinters ()
end
