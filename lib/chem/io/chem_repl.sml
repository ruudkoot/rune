(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `ChemMol.t`, `ChemReaction.reaction`, `ChemBio.structure_bio`,
   `ChemCrystal.crystal`, and `ChemQuantumIo.qc_result`.

   Implements: CHEM_REPL *)
structure ChemRepl :> CHEM_REPL =
struct
  val maxAtoms : int ref = ref 24
  val ascii : bool ref = ref false
  val showFormula : bool ref = ref true
  val showProperties : bool ref = ref true

  fun fmtFixed (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5e~12 then 0.0
              else x
      val s = Real.fmt (StringCvt.FIX (SOME dec)) y
    in
      String.map (fn c => if c = #"~" then #"-" else c) s
    end

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun propLinesForMol (mol : ChemMol.t) : unit Pretty.doc list =
    if not (!showProperties) then []
    else
      let
        val kvPairs = ChemMol.props mol
        val kvLine =
          if List.null kvPairs then []
          else
            let
              val parts = List.map (fn (k, v) => k ^ "=" ^ v) kvPairs
            in
              [Pretty.text ("Props: " ^ String.concatWith ", " parts)]
            end
        val descLine =
          if ChemMol.atomCount mol = 0 orelse ChemMol.atomCount mol > 256 then []
          else
            let
              val {logP, ...} = ChemDescriptor.crippenLogPAndMR mol
              val tpsaVal = ChemDescriptor.tpsa {includeSandP = false} mol
              val sep = if !ascii then " | " else " \194\183 "
            in
              [Pretty.text (
                 "Descriptors: LogP=" ^ fmtFixed 2 logP
                 ^ sep ^ "TPSA=" ^ fmtFixed 2 tpsaVal)]
            end
            handle ChemError.Error _ => []
      in
        descLine @ kvLine
      end

  fun compactMolNoFormula (mol : ChemMol.t) : unit Pretty.doc =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val sep = if !ascii then " | " else " \194\183 "
      val t = ChemMol.title mol
      val titlePart = if t = "" then "" else " \"" ^ t ^ "\""
      val hdr =
        Pretty.text (
          "Mol" ^ titlePart ^ ": "
          ^ Int.toString n ^ " atoms"
          ^ sep ^ Int.toString m ^ " bonds"
          ^ sep ^ Int.toString (List.length (ChemMol.conformers mol)) ^ " confs")
      val smiOpt =
        if n > 0 andalso n <= 200 then
          SOME (ChemSmiles.toCanonicalSmiles mol) handle ChemError.Error _ => NONE
        else NONE
      val smiLine =
        case smiOpt of
          SOME sm => [Pretty.text ("SMILES: " ^ sm)]
        | NONE => []
    in
      Pretty.group (joinLines (hdr :: smiLine))
    end

  fun prettyMol (mol : ChemMol.t) : unit Pretty.doc =
    let
      val baseDoc =
        if !showFormula then
          ChemFormat.molToDoc {ascii = !ascii, maxAtoms = !maxAtoms} mol
        else
          compactMolNoFormula mol
      val extra = propLinesForMol mol
    in
      if List.null extra then baseDoc
      else Pretty.group (joinLines (baseDoc :: extra))
    end

  fun prettyReaction (rxn : ChemReaction.reaction) : unit Pretty.doc =
    ChemFormat.reactionToDoc {ascii = !ascii, maxAtoms = !maxAtoms} rxn

  fun prettyBio (st : ChemBio.structure_bio) : unit Pretty.doc =
    ChemFormat.bioToDoc {ascii = !ascii, maxChains = Int.max (1, !maxAtoms)} st

  fun prettyCrystal (cryst : ChemCrystal.crystal) : unit Pretty.doc =
    ChemFormat.crystalToDoc {ascii = !ascii, maxSites = !maxAtoms} cryst

  fun prettyQc (qc : ChemQuantumIo.qc_result) : unit Pretty.doc =
    ChemFormat.qcToDoc {ascii = !ascii} qc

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

  fun ppMol (d : int) () (m : ChemMol.t) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyMol m)

  fun ppReaction (d : int) () (r : ChemReaction.reaction) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyReaction r)

  fun ppBio (d : int) () (st : ChemBio.structure_bio) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyBio st)

  fun ppCrystal (d : int) () (cr : ChemCrystal.crystal) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyCrystal cr)

  fun ppQc (d : int) () (qc : ChemQuantumIo.qc_result) : Compiler.pretty =
    if d <= 0 then dots else docToPretty (prettyQc qc)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter ppMol;
     Compiler.addPrettyPrinter ppReaction;
     Compiler.addPrettyPrinter ppBio;
     Compiler.addPrettyPrinter ppCrystal;
     Compiler.addPrettyPrinter ppQc)

  val () = installPrinters ()
end
