(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Dimension.t`, `Unit.t`, `Quantity.t`, `Quantity.point`,
   `ExactQuantity.t`, `UncertainQuantity.t`, and `QuantityVec.t`, activated
   upon `rune-repl --library units` or `:load units`.

   Implements: UNITS_REPL *)
structure UnitsRepl :> UNITS_REPL =
struct
  type print_options = {
    ascii : bool,
    maxVecPreview : int,
    sigDigits : int option
  }

  val defaultOptions : print_options = {
    ascii = false,
    maxVecPreview = 8,
    sigDigits = NONE
  }

  val ascii : bool ref = ref (#ascii defaultOptions)
  val maxVecPreview : int ref = ref (#maxVecPreview defaultOptions)
  val sigDigits : int option ref = ref (#sigDigits defaultOptions)
  val replOptions : print_options ref = ref defaultOptions
  val lastReplOptions : print_options ref = ref defaultOptions

  fun syncOptions () : print_options =
    let
      val ro = !replOptions
    in
      if ro <> !lastReplOptions then
        (ascii := #ascii ro;
         maxVecPreview := #maxVecPreview ro;
         sigDigits := #sigDigits ro;
         lastReplOptions := ro;
         ro)
      else
        let
          val cur : print_options = {
            ascii = !ascii,
            maxVecPreview = !maxVecPreview,
            sigDigits = !sigDigits
          }
        in
          replOptions := cur;
          lastReplOptions := cur;
          cur
        end
    end

  fun setPrintOptions (opts : print_options) : unit =
    (ascii := #ascii opts;
     maxVecPreview := #maxVecPreview opts;
     sigDigits := #sigDigits opts;
     replOptions := opts;
     lastReplOptions := opts)

  fun getPrintOptions () : print_options = syncOptions ()

  fun cfgFrom (opts : print_options) : UnitFormat.fmt_config = {
    style = if #ascii opts then UnitFormat.StyleAscii else UnitFormat.StyleUnicode,
    sigDigits = #sigDigits opts,
    uncStyle = if #ascii opts then UnitFormat.UncPlusMinusAscii else UnitFormat.UncPlusMinus,
    uncDigits = 2,
    useSlash = true,
    showKind = false
  }

  fun currentCfg () : UnitFormat.fmt_config =
    cfgFrom (syncOptions ())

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
      val opts = syncOptions ()
      val n = QuantityVec.length v
      val lim = Int.max (1, #maxVecPreview opts)
      val showN = Int.min (n, lim)
      val raw = QuantityVec.toVector v
      val cfg = cfgFrom opts
      fun fmtElem i =
        let
          val x = RealVector.sub (raw, i)
          val s =
            case #sigDigits opts of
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

  fun docToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (Int.max (40, !Compiler.lineLength)) doc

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
