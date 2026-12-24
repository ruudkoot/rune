(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Dimension.t`, `Unit.t`, `Quantity.t`, `Quantity.point`,
   `ExactQuantity.t`, `UncertainQuantity.t`, and `QuantityVec.t`, activated
   upon `rune-repl --library units` or `:load units`.

   Implements: UNITS_REPL *)
structure UnitsRepl :> UNITS_REPL =
struct
  val ascii : bool ref = ref false
  val maxVecPreview : int ref = ref 8
  val sigDigits : int option ref = ref NONE

  fun currentCfg () : UnitFormat.fmt_config = {
    style = if !ascii then UnitFormat.StyleAscii else UnitFormat.StyleUnicode,
    sigDigits = !sigDigits,
    uncStyle = if !ascii then UnitFormat.UncPlusMinusAscii else UnitFormat.UncPlusMinus,
    uncDigits = 2,
    useSlash = true,
    showKind = false
  }

  fun prettyDim (d : Dimension.t) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatDimension (currentCfg ()) d)

  fun prettyUnit (u : Unit.t) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatUnit (currentCfg ()) u)

  fun prettyQty (q : Quantity.t) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatQuantity (currentCfg ()) q)

  fun prettyPoint (p : Quantity.point) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatPoint (currentCfg ()) p)

  fun prettyExact (q : ExactQuantity.t) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatExact (currentCfg ()) q)

  fun prettyUncertain (q : UncertainQuantity.t) : unit Pretty.doc =
    Pretty.text (UnitFormat.formatUncertain (currentCfg ()) q)

  fun prettyVec (v : QuantityVec.t) : unit Pretty.doc =
    let
      val n = QuantityVec.length v
      val lim = Int.max (1, !maxVecPreview)
      val showN = Int.min (n, lim)
      val raw = QuantityVec.toVector v
      val cfg = currentCfg ()
      fun fmtElem i =
        let
          val x = RealVector.sub (raw, i)
          val s =
            case !sigDigits of
              NONE => Real.toString x
            | SOME k => Real.fmt (StringCvt.GEN (SOME (Int.max (1, k)))) x
        in
          String.map (fn #"~" => #"-" | c => c) s
        end
      val elems = List.tabulate (showN, fmtElem)
      val body =
        if n > showN then String.concatWith ", " elems ^ ", ..."
        else String.concatWith ", " elems
      val uStr = UnitFormat.formatUnit cfg (QuantityVec.unit v)
    in
      Pretty.text ("[" ^ body ^ "] (" ^ Int.toString n ^ ") " ^ uStr)
    end

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun docToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val width = Int.max (40, !Compiler.lineLength)
      val pieces = Pretty.layout width doc
      fun spaces n =
        if n <= 0 then ""
        else CharVector.tabulate (n, fn _ => #" ")
      fun loop ([], acc) =
            Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            case p of
              Pretty.Text s => loop (ps, textNode s :: acc)
            | Pretty.Newline ind =>
                let
                  val acc' = Compiler.PrettyLineBreak :: acc
                  val acc'' =
                    if ind > 0 then Compiler.PrettyString (spaces ind) :: acc'
                    else acc'
                in
                  loop (ps, acc'')
                end
            | Pretty.Begin () => loop (ps, acc)
            | Pretty.End => loop (ps, acc)
    in
      loop (pieces, [])
    end

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun ppDim (d : int) () (x : Dimension.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyDim x)

  fun ppUnit (d : int) () (x : Unit.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyUnit x)

  fun ppQty (d : int) () (x : Quantity.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyQty x)

  fun ppPoint (d : int) () (x : Quantity.point) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyPoint x)

  fun ppExact (d : int) () (x : ExactQuantity.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyExact x)

  fun ppUncertain (d : int) () (x : UncertainQuantity.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyUncertain x)

  fun ppVec (d : int) () (x : QuantityVec.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyVec x)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter ppDim;
     Compiler.addPrettyPrinter ppUnit;
     Compiler.addPrettyPrinter ppQty;
     Compiler.addPrettyPrinter ppPoint;
     Compiler.addPrettyPrinter ppExact;
     Compiler.addPrettyPrinter ppUncertain;
     Compiler.addPrettyPrinter ppVec)

  val () = installPrinters ()
end
