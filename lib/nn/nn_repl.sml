(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `NnError.info`, `'a ParamTree.t`, `NnContext.t`, and `NnQuant.qparams`.

   Implements: NN_REPL *)
structure NnRepl :> NN_REPL =
struct
  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun unitDocToPretty (width : int) (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout width doc
      fun spaces n = if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")
      fun loop ([], acc) = Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            (case p of
               Pretty.Text s => loop (ps, Compiler.PrettyString s :: acc)
             | Pretty.Newline ind =>
                 let
                   val acc' = Compiler.PrettyLineBreak :: acc
                   val acc'' =
                     if ind > 0 then Compiler.PrettyString (spaces ind) :: acc'
                     else acc'
                 in
                   loop (ps, acc'')
                 end
             | Pretty.Begin _ => loop (ps, acc)
             | Pretty.End => loop (ps, acc))
    in
      loop (pieces, [])
    end

  fun effWidth () : int =
    Int.max (20, Int.min (#lineWidth (!TensorRepl.replOptions), !Compiler.lineLength))

  fun prettyError (depth : int) () (info : NnError.info) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString ("nn_error(" ^ NnError.format info ^ ")")])

  fun prettyParamTree (depth : int) (showElem : 'a * int -> Compiler.pretty)
      (tree : 'a ParamTree.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else unitDocToPretty (effWidth ()) (NnLayer.summary tree)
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
        val scStr =
          case NnContext.scaler ctx of
            NONE => "none"
          | SOME s => Real.fmt (StringCvt.GEN (SOME 5)) (#scale s)
        val txt = "nn_context(mode=" ^ modeStr ^ ", amp=" ^ ampStr ^ ", scale=" ^ scStr ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString txt])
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
        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString txt])
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyError;
     Compiler.addPrettyPrinter prettyParamTree;
     Compiler.addPrettyPrinter prettyContext;
     Compiler.addPrettyPrinter prettyQParams)

  val () = installPrinters ()
end
