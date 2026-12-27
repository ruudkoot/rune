(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `NnError.info`, `'a ParamTree.t`, `NnContext.t`, and `NnQuant.qparams`.

   Implements: NN_REPL *)
structure NnRepl :> NN_REPL =
struct
  type print_options = {
    precision : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    precision = 5,
    lineWidth = 80
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth () : int =
    Int.max (20, Int.min (#lineWidth (!replOptions), !Compiler.lineLength))

  fun prettyError (depth : int) () (info : NnError.info) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode ("nn_error(" ^ NnError.format info ^ ")")])

  fun prettyParamTree (depth : int) (showElem : 'a * int -> Compiler.pretty)
      (tree : 'a ParamTree.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else PrettyRepl.unitDocToPrettyWith (effWidth ()) (NnLayer.summary tree)
    end

  fun prettyContext (depth : int) () (ctx : NnContext.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val modeStr = case NnContext.mode ctx of NnContext.Train => "Train" | NnContext.Eval => "Eval"
        val ampStr =
          case NnContext.ampDtype ctx of
            NONE => "none"
          | SOME NnContext.AmpF16 => "F16"
          | SOME NnContext.AmpBF16 => "BF16"
        val prec = Int.max (1, Int.min (17, #precision (!replOptions)))
        val scStr =
          case NnContext.scaler ctx of
            NONE => "none"
          | SOME s => Real.fmt (StringCvt.GEN (SOME prec)) (#scale s)
        val txt = "nn_context(mode=" ^ modeStr ^ ", amp=" ^ ampStr ^ ", scale=" ^ scStr ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode txt])
      end

  fun prettyQParams (depth : int) () (qp : NnQuant.qparams) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val qdtStr =
          case #qdtype qp of
            NnQuant.QInt8 => "QInt8"
          | NnQuant.QUInt8 => "QUInt8"
          | NnQuant.QInt4 => "QInt4"
        val schStr =
          case #scheme qp of
            NnQuant.PerTensor => "PerTensor"
          | NnQuant.PerChannel ax => "PerChannel(" ^ Int.toString ax ^ ")"
          | NnQuant.PerGroup {axis, groupSize} =>
              "PerGroup(" ^ Int.toString axis ^ "," ^ Int.toString groupSize ^ ")"
        val symStr = if #symmetric qp then "sym" else "asym"
        val txt = "qparams(" ^ qdtStr ^ ", " ^ symStr ^ ", " ^ schStr ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode txt])
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyError;
     Compiler.addPrettyPrinter prettyParamTree;
     Compiler.addPrettyPrinter prettyContext;
     Compiler.addPrettyPrinter prettyQParams)

  val () = installPrinters ()
end
