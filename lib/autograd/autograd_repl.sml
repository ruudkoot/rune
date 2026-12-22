(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `Dual.t`, `Dual.hyper`, `'a TensorDual.t`, and `'a Autograd.var`.

   Implements: AUTOGRAD_REPL *)
structure AutogradRepl :> AUTOGRAD_REPL =
struct
  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun fmtReal (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then (if r < 0.0 then "-inf" else "inf")
    else Real.fmt (StringCvt.GEN (SOME 6)) r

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

  fun effWidth (opts : TensorPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyDual (depth : int) () (d : Dual.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val text =
          "dual(primal=" ^ fmtReal (Dual.primal d)
          ^ ", tangent=" ^ fmtReal (Dual.tangent d) ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString text])
      end

  fun prettyHyper (depth : int) () (h : Dual.hyper) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val text =
          "hyper(primal=" ^ fmtReal (Dual.hyperPrimal h)
          ^ ", d1=" ^ fmtReal (Dual.hyperD1 h)
          ^ ", d2=" ^ fmtReal (Dual.hyperD2 h)
          ^ ", d12=" ^ fmtReal (Dual.hyperD12 h) ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString text])
      end

  fun prettyTensorDual (depth : int) (showElem : 'a * int -> Compiler.pretty)
                       (td : 'a TensorDual.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !TensorRepl.replOptions
          val pDoc = TensorPretty.doc opts (TensorDual.primal td)
          val tDoc = TensorPretty.doc opts (TensorDual.tangent td)
          val doc =
            Pretty.group
              (Pretty.concat
                 [Pretty.text "tensor_dual(",
                  Pretty.nest 2 (Pretty.concat [Pretty.text "primal=", pDoc, Pretty.text ",", Pretty.line,
                                                Pretty.text "tangent=", tDoc]),
                  Pretty.text ")"])
        in
          unitDocToPretty (effWidth opts) doc
        end
    end

  fun prettyVar (depth : int) (showElem : 'a * int -> Compiler.pretty)
                (v : 'a Autograd.var) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !TensorRepl.replOptions
          val p = Autograd.primal v
          val trackedStr = if Autograd.isTracked v then "tracked=true" else "tracked=false"
          val pDoc = TensorPretty.doc opts p
          val doc =
            Pretty.group
              (Pretty.concat
                 [Pretty.text ("var(" ^ trackedStr ^ ", "),
                  Pretty.nest 2 pDoc,
                  Pretty.text ")"])
        in
          unitDocToPretty (effWidth opts) doc
        end
    end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyDual;
     Compiler.addPrettyPrinter prettyHyper;
     Compiler.addPrettyPrinter prettyTensorDual;
     Compiler.addPrettyPrinter prettyVar)

  val () = installPrinters ()
end
