(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `'a Tensor.t`, `'a Tensor.Mut.t`, `DynTensor.t`, `TensorDtype.Float16.t`,
   and `TensorDtype.BFloat16.t`.

   Implements: TENSOR_REPL *)
structure TensorRepl :> TENSOR_REPL =
struct
  val replOptions : TensorPretty.print_options ref = ref TensorPretty.defaultOptions

  fun setPrintOptions (opts : TensorPretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : TensorPretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : TensorPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyTensor (depth : int) (showElem : 'a * int -> Compiler.pretty) (t : 'a Tensor.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let val opts = !replOptions
        in PrettyRepl.unitDocToPrettyWith (effWidth opts) (TensorPretty.doc opts t) end
    end

  fun prettyMut (depth : int) (showElem : 'a * int -> Compiler.pretty) (m : 'a Tensor.Mut.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !replOptions
          val shp = Tensor.Mut.shape m
          val dt = Tensor.Mut.dtype m
          val sz = Tensor.Mut.size m
          val edge = Int.max (1, Int.min (1024, #edgeItems opts))
          val shpStr = "[" ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"
          val summary =
            if sz = 0 then "[]"
            else if List.null shp then
              TensorDtype.formatElem dt (Tensor.Mut.get (m, []))
            else if sz <= #threshold opts andalso sz <= 2 * edge then
              let
                fun sampleCoords ([], revC) =
                      [TensorDtype.formatElem dt (Tensor.Mut.get (m, List.rev revC))]
                  | sampleCoords (d :: rest, revC) =
                      List.concat (List.tabulate (d, fn i => sampleCoords (rest, i :: revC)))
                val items = sampleCoords (shp, [])
              in
                "[" ^ String.concatWith ", " items ^ "]"
              end
            else
              let
                val firstStr = TensorDtype.formatElem dt (Tensor.Mut.get (m, List.map (fn _ => 0) shp))
                val lastStr = TensorDtype.formatElem dt (Tensor.Mut.get (m, List.map (fn d => d - 1) shp))
              in
                "[" ^ firstStr ^ ", ..., " ^ lastStr ^ "]"
              end
          val metaParts =
            (if #showShape opts then ["shape=" ^ shpStr] else []) @
            (if #showDtype opts then ["dtype=" ^ TensorDtype.name dt] else [])
          val text =
            "mut_tensor(" ^ summary ^
            (if List.null metaParts then ")" else ", " ^ String.concatWith ", " metaParts ^ ")")
        in
          Compiler.PrettyBlock (0, false, [], [PrettyRepl.textNode text])
        end
    end

  fun prettyDyn (depth : int) () (dyn : DynTensor.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (TensorPretty.docDyn opts dyn) end

  fun prettyFloat16 (depth : int) () (x : TensorDtype.Float16.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString (TensorDtype.Float16.toString x)])

  fun prettyBFloat16 (depth : int) () (x : TensorDtype.BFloat16.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      Compiler.PrettyBlock
        (0, false, [Compiler.ContextProperty ("role", "syn.number")],
         [Compiler.PrettyString (TensorDtype.BFloat16.toString x)])

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyTensor;
     Compiler.addPrettyPrinter prettyMut;
     Compiler.addPrettyPrinter prettyDyn;
     Compiler.addPrettyPrinter prettyFloat16;
     Compiler.addPrettyPrinter prettyBFloat16)

  val () = installPrinters ()
end
