(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `'a SparseMat.t`, `DynSparse.t`, and `'a SparseTensor.t`.

   Implements: SPARSE_REPL *)
structure SparseRepl :> SPARSE_REPL =
struct
  val replOptions : SparsePretty.print_options ref = ref SparsePretty.defaultOptions

  fun setPrintOptions (opts : SparsePretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : SparsePretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : SparsePretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettySparseMat (depth : int) (showElem : 'a * int -> Compiler.pretty) (a : 'a SparseMat.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let val opts = !replOptions
        in PrettyRepl.unitDocToPrettyWith (effWidth opts) (SparsePretty.doc opts a) end
    end

  fun prettyDynSparse (depth : int) () (dyn : DynSparse.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (SparsePretty.docDyn opts dyn) end

  fun prettySparseTensor (depth : int) (showElem : 'a * int -> Compiler.pretty) (t : 'a SparseTensor.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let val opts = !replOptions
        in PrettyRepl.unitDocToPrettyWith (effWidth opts) (SparsePretty.docTensor opts t) end
    end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettySparseMat;
     Compiler.addPrettyPrinter prettyDynSparse;
     Compiler.addPrettyPrinter prettySparseTensor)

  val () = installPrinters ()
end
