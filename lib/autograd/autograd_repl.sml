(* REPL display formatters and automatic `Compiler.addPrettyPrinter` hooks for
   `Dual.t`, `Dual.hyper`, `'a TensorDual.t`, and `'a Autograd.var`.

   Implements: AUTOGRAD_REPL *)
structure AutogradRepl :> AUTOGRAD_REPL =
struct
  type print_options = {
    precision : int,
    lineWidth : int,
    tensorOptions : TensorPretty.print_options option
  }

  val defaultOptions : print_options = {
    precision = 6,
    lineWidth = 80,
    tensorOptions = NONE
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun fmtReal (prec : int) (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then (if r < 0.0 then "-inf" else "inf")
    else
      let val p = Int.max (1, Int.min (17, prec))
      in Real.fmt (StringCvt.GEN (SOME p)) r end

  fun resolveTensorOpts (opts : print_options) : TensorPretty.print_options =
    case #tensorOptions opts of
      SOME tOpts => tOpts
    | NONE => !TensorRepl.replOptions

  fun effWidth (opts : print_options, tOpts : TensorPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, Int.min (#lineWidth tOpts, !Compiler.lineLength)))

  fun prettyDual (depth : int) () (d : Dual.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val p = #precision (!replOptions)
        val text =
          "dual(primal=" ^ fmtReal p (Dual.primal d)
          ^ ", tangent=" ^ fmtReal p (Dual.tangent d) ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode text])
      end

  fun prettyHyper (depth : int) () (h : Dual.hyper) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val p = #precision (!replOptions)
        val text =
          "hyper(primal=" ^ fmtReal p (Dual.hyperPrimal h)
          ^ ", d1=" ^ fmtReal p (Dual.hyperD1 h)
          ^ ", d2=" ^ fmtReal p (Dual.hyperD2 h)
          ^ ", d12=" ^ fmtReal p (Dual.hyperD12 h) ^ ")"
      in
        Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode text])
      end

  fun prettyTensorDual (depth : int) (showElem : 'a * int -> Compiler.pretty)
                       (td : 'a TensorDual.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !replOptions
          val tOpts = resolveTensorOpts opts
          val pDoc = TensorPretty.doc tOpts (TensorDual.primal td)
          val tDoc = TensorPretty.doc tOpts (TensorDual.tangent td)
          val doc =
            Pretty.group
              (Pretty.concat
                 [Pretty.text "tensor_dual(",
                  Pretty.nest 2 (Pretty.concat [Pretty.text "primal=", pDoc, Pretty.text ",", Pretty.line,
                                                Pretty.text "tangent=", tDoc]),
                  Pretty.text ")"])
        in
          PrettyRepl.unitDocToPrettyWith (effWidth (opts, tOpts)) doc
        end
    end

  fun prettyVar (depth : int) (showElem : 'a * int -> Compiler.pretty)
                (v : 'a Autograd.var) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !replOptions
          val tOpts = resolveTensorOpts opts
          val p = Autograd.primal v
          val trackedStr = if Autograd.isTracked v then "tracked=true" else "tracked=false"
          val pDoc = TensorPretty.doc tOpts p
          val doc =
            Pretty.group
              (Pretty.concat
                 [Pretty.text ("var(" ^ trackedStr ^ ", "),
                  Pretty.nest 2 pDoc,
                  Pretty.text ")"])
        in
          PrettyRepl.unitDocToPrettyWith (effWidth (opts, tOpts)) doc
        end
    end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyDual;
     Compiler.addPrettyPrinter prettyHyper;
     Compiler.addPrettyPrinter prettyTensorDual;
     Compiler.addPrettyPrinter prettyVar)

  val () = installPrinters ()
end
