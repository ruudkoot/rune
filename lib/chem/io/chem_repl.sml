(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `ChemMol.t`, `ChemReaction.reaction`, `ChemBio.structure_bio`,
   `ChemCrystal.crystal`, and `ChemQuantumIo.qc_result`.

   Implements: CHEM_REPL *)
structure ChemRepl :> CHEM_REPL =
struct
  type print_options = {
    maxAtoms : int,
    ascii : bool,
    showFormula : bool,
    showProperties : bool
  }

  val defaultOptions : print_options = {
    maxAtoms = 24,
    ascii = false,
    showFormula = true,
    showProperties = true
  }

  val replOptions : print_options ref = ref defaultOptions
  val maxAtoms : int ref = ref (#maxAtoms defaultOptions)
  val ascii : bool ref = ref (#ascii defaultOptions)
  val showFormula : bool ref = ref (#showFormula defaultOptions)
  val showProperties : bool ref = ref (#showProperties defaultOptions)
  val shadowOpts : print_options ref = ref defaultOptions

  fun mergeField (refVal, recVal, oldVal) =
    if refVal <> oldVal then refVal
    else if recVal <> oldVal then recVal
    else oldVal

  fun syncOptions () : print_options =
    let
      val prev = !shadowOpts
      val cur = !replOptions
      val merged : print_options = {
        maxAtoms = mergeField (!maxAtoms, #maxAtoms cur, #maxAtoms prev),
        ascii = mergeField (!ascii, #ascii cur, #ascii prev),
        showFormula = mergeField (!showFormula, #showFormula cur, #showFormula prev),
        showProperties = mergeField (!showProperties, #showProperties cur, #showProperties prev)
      }
    in
      replOptions := merged;
      maxAtoms := #maxAtoms merged;
      ascii := #ascii merged;
      showFormula := #showFormula merged;
      showProperties := #showProperties merged;
      shadowOpts := merged;
      merged
    end

  fun setPrintOptions (opts : print_options) : unit =
    (replOptions := opts;
     maxAtoms := #maxAtoms opts;
     ascii := #ascii opts;
     showFormula := #showFormula opts;
     showProperties := #showProperties opts;
     shadowOpts := opts)

  fun getPrintOptions () : print_options = syncOptions ()

  fun fmtFixed (dec : int) (x : real) : string =
    let
      val y = if not (Real.isFinite x) then 0.0
              else if Real.abs x < 0.5 * Math.pow (10.0, Real.fromInt (~dec)) then 0.0
              else x
      val s = Real.fmt (StringCvt.FIX (SOME dec)) y
    in
      String.map (fn c => if c = #"~" then #"-" else c) s
    end

  fun sanitizeLine (s : string) : string =
    String.map (fn c =>
      let val k = Char.ord c
      in if k < 32 orelse k = 127 then #" " else c
      end) s

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun propLinesForMol (opts : print_options, mol : ChemMol.t) : unit Pretty.doc list =
    if not (#showProperties opts) then []
    else
      let
        val kvPairs = ChemMol.props mol
        val kvLine =
          if List.null kvPairs then []
          else
            let
              val parts = List.map (fn (k, v) => sanitizeLine k ^ "=" ^ sanitizeLine v) kvPairs
            in
              [Pretty.text ("Props: " ^ String.concatWith ", " parts)]
            end
        val descLine =
          if ChemMol.atomCount mol = 0 orelse ChemMol.atomCount mol > 256 then []
          else
            let
              val {logP, ...} = ChemDescriptor.crippenLogPAndMR mol
              val tpsaVal = ChemDescriptor.tpsa {includeSandP = false} mol
              val sep = if #ascii opts then " | " else " \194\183 "
            in
              [Pretty.text (
                 "Descriptors: LogP=" ^ fmtFixed 2 logP
                 ^ sep ^ "TPSA=" ^ fmtFixed 2 tpsaVal)]
            end
            handle ChemError.Error _ => []
      in
        descLine @ kvLine
      end

  fun compactMolNoFormula (opts : print_options, mol : ChemMol.t) : unit Pretty.doc =
    let
      val n = ChemMol.atomCount mol
      val m = ChemMol.bondCount mol
      val sep = if #ascii opts then " | " else " \194\183 "
      val t = sanitizeLine (ChemMol.title mol)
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
      val opts = syncOptions ()
      val baseDoc =
        if #showFormula opts then
          ChemFormat.molToDoc {ascii = #ascii opts, maxAtoms = #maxAtoms opts} mol
        else
          compactMolNoFormula (opts, mol)
      val extra = propLinesForMol (opts, mol)
    in
      if List.null extra then baseDoc
      else Pretty.group (joinLines (baseDoc :: extra))
    end

  fun prettyReaction (rxn : ChemReaction.reaction) : unit Pretty.doc =
    let val opts = syncOptions ()
    in ChemFormat.reactionToDoc {ascii = #ascii opts, maxAtoms = #maxAtoms opts} rxn end

  fun prettyBio (st : ChemBio.structure_bio) : unit Pretty.doc =
    let val opts = syncOptions ()
    in ChemFormat.bioToDoc {ascii = #ascii opts, maxChains = Int.max (1, #maxAtoms opts)} st end

  fun prettyCrystal (cryst : ChemCrystal.crystal) : unit Pretty.doc =
    let val opts = syncOptions ()
    in ChemFormat.crystalToDoc {ascii = #ascii opts, maxSites = #maxAtoms opts} cryst end

  fun prettyQc (qc : ChemQuantumIo.qc_result) : unit Pretty.doc =
    let val opts = syncOptions ()
    in ChemFormat.qcToDoc {ascii = #ascii opts} qc end

  fun docToPretty (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (Int.max (40, !Compiler.lineLength)) doc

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
