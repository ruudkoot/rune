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

  fun prettyTensor (depth : int) (showElem : 'a * int -> Compiler.pretty) (t : 'a Tensor.t) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let val opts = !replOptions
        in unitDocToPretty (effWidth opts) (TensorPretty.doc opts t) end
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
          val edge = Int.max (1, #edgeItems opts)
          val shpStr = "[" ^ String.concatWith ", " (List.map Int.toString shp) ^ "]"
          val summary =
            if sz = 0 then "[]"
            else if sz <= 2 * edge then
              let
                val rk = List.length shp
                fun sampleCoords (axis, revC) =
                  if axis = rk then [TensorDtype.formatElem dt (Tensor.Mut.get (m, List.rev revC))]
                  else
                    let val d = List.nth (shp, axis)
                    in List.concat (List.tabulate (Int.min (d, 2 * edge), fn i => sampleCoords (axis + 1, i :: revC))) end
                val items = sampleCoords (0, [])
              in
                "[" ^ String.concatWith ", " items ^ "]"
              end
            else
              let
                val rk = List.length shp
                fun firstCoords (axis, revC) =
                  if axis = rk then TensorDtype.formatElem dt (Tensor.Mut.get (m, List.rev revC))
                  else firstCoords (axis + 1, 0 :: revC)
                fun lastCoords (axis, revC) =
                  if axis = rk then TensorDtype.formatElem dt (Tensor.Mut.get (m, List.rev revC))
                  else lastCoords (axis + 1, (List.nth (shp, axis) - 1) :: revC)
              in
                "[" ^ firstCoords (0, []) ^ ", ..., " ^ lastCoords (0, []) ^ "]"
              end
          val metaParts =
            (if #showShape opts then ["shape=" ^ shpStr] else []) @
            (if #showDtype opts then ["dtype=" ^ TensorDtype.name dt] else [])
          val text =
            "mut_tensor(" ^ summary ^
            (if List.null metaParts then ")" else ", " ^ String.concatWith ", " metaParts ^ ")")
        in
          Compiler.PrettyBlock (0, false, [], [Compiler.PrettyString text])
        end
    end

  fun prettyDyn (depth : int) () (dyn : DynTensor.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (TensorPretty.docDyn opts dyn) end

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
