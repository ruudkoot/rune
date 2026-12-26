(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core
   `lib/bio` opaque types.

   Implements: BIO_REPL *)
structure BioRepl :> BIO_REPL =
struct
  type print_options = {
    ascii : bool,
    maxSeqPreview : int,
    maxItems : int
  }

  val defaultOptions : print_options = {
    ascii = false,
    maxSeqPreview = 32,
    maxItems = 12
  }

  val replOptions : print_options ref = ref defaultOptions

  fun setPrintOptions (opts : print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : print_options = !replOptions

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = DisplayWidth.columns s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun block (roleOpt : string option, items : Compiler.pretty list) : Compiler.pretty =
    let
      val ctx =
        case roleOpt of
          NONE => []
        | SOME r => [Compiler.ContextProperty ("role", r)]
    in
      Compiler.PrettyBlock (0, false, ctx, items)
    end

  fun leaf (roleOpt : string option, s : string) : Compiler.pretty =
    block (roleOpt, [textNode s])

  val dots : Compiler.pretty =
    leaf (SOME "repl.ui", "...")

  fun sepStr (opts : print_options) : string =
    if #ascii opts then " | " else " \194\183 "

  fun fmtFixed (dec : int, x : real) : string =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-Inf" else "Inf"
    else
      let
        val y = if Real.abs x < 0.5e~12 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME dec)) y
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun alphaName (a : BioSeq.alphabet) : string =
    case a of
      BioSeq.Dna => "DNA"
    | BioSeq.Rna => "RNA"
    | BioSeq.Protein => "Protein"
    | BioSeq.Custom => "Custom"

  fun prettyPos (depth : int) () (p : BioCoord.pos) : Compiler.pretty =
    if depth <= 0 then dots
    else
      leaf (NONE, "Pos(0-based=" ^ Int64.toString (BioCoord.posToZero p)
                  ^ ", 1-based=" ^ Int64.toString (BioCoord.posToOne p) ^ ")")

  fun prettySpan (depth : int) () (sp : BioCoord.span) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val {start, stop} = BioCoord.toZeroHalfOpen sp
        val len = BioCoord.spanLength sp
      in
        leaf (NONE, "Span[" ^ Int64.toString start ^ ", " ^ Int64.toString stop
                    ^ ") (" ^ Int64.toString len ^ " bp)")
      end

  fun prettyRegion (depth : int) () (r : BioCoord.region) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val regStr = BioCoord.formatRegion r
        val len = BioCoord.regionLength r
      in
        leaf (NONE, "Region(" ^ regStr ^ sepStr opts ^ Int64.toString len ^ " bp)")
      end

  fun prettySeq (depth : int) () (s : BioSeq.seq) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val len = BioSeq.length s
        val cap = Int.max (4, #maxSeqPreview opts)
        val preview =
          if len = 0 then "\"\""
          else if len <= cap then BioSeq.toString s
          else BioSeq.toString (BioSeq.slice (s, 0, cap)) ^ "..."
        val parts = [
          alphaName (BioSeq.alphabetOf s),
          Int.toString len ^ " bp",
          preview
        ]
      in
        leaf (NONE, "Seq(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettyDna2Bit (depth : int) () (d : BioSeq.dna2bit) : Compiler.pretty =
    if depth <= 0 then dots
    else
      leaf (NONE, "Dna2Bit(" ^ Int.toString (BioSeq.dna2BitLength d) ^ " bp)")

  fun prettyQual (depth : int) () (q : BioSeq.qual) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val n = BioSeq.qualLength q
        val parts =
          if n = 0 then ["len=0"]
          else ["len=" ^ Int.toString n, "meanQ=" ^ fmtFixed (1, BioSeq.meanQual q)]
      in
        leaf (NONE, "Qual(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettyGeneticCode (depth : int) () (gc : BioSeq.genetic_code) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val {id, name} = BioSeq.geneticCodeInfo gc
      in
        leaf (NONE, "GeneticCode(" ^ Int.toString id ^ ": " ^ name ^ ")")
      end

  fun prettyIntervalIndex (depth : int) (showElem : 'a * int -> Compiler.pretty)
                          (idx : 'a BioInterval.index) : Compiler.pretty =
    let val _ = showElem
    in
      if depth <= 0 then dots
      else
        let
          val opts = !replOptions
          val sz = BioInterval.size idx
          val chrs = BioInterval.chroms idx
          val cap = Int.max (1, #maxItems opts)
          val nChr = List.length chrs
          val chrPreview =
            if nChr = 0 then "none"
            else if nChr <= cap then String.concatWith ", " chrs
            else String.concatWith ", " (List.take (chrs, cap)) ^ ", ..."
          val parts = [
            Int.toString sz ^ " intervals",
            Int.toString nChr ^ " chroms (" ^ chrPreview ^ ")"
          ]
        in
          leaf (NONE, "IntervalIndex(" ^ String.concatWith (sepStr opts) parts ^ ")")
        end
    end

  fun prettyMsa (depth : int) () (m : BioMsa.msa) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val parts = [
          alphaName (BioMsa.alphabetOf m),
          Int.toString (BioMsa.rowCount m) ^ " seqs",
          Int.toString (BioMsa.columnCount m) ^ " cols"
        ]
      in
        leaf (NONE, "MSA(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettySubstMatrix (depth : int) () (_ : BioAlign.subst_matrix) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<BioAlign.subst_matrix>")

  fun prettyFmIndex (depth : int) () (idx : BioFmIndex.fm_index) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (NONE, "FmIndex(len=" ^ Int.toString (BioFmIndex.fmLength idx) ^ ")")

  fun prettyMinimizerIndex (depth : int) () (_ : BioFmIndex.minimizer_index) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<BioFmIndex.minimizer_index>")

  fun prettyPwm (depth : int) () (p : BioFmIndex.pwm) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (NONE, "PWM(len=" ^ Int.toString (BioFmIndex.pwmLength p) ^ ")")

  fun prettyHmmProfile (depth : int) () (p : BioHmm.profile) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val nm = BioHmm.nameOf p
        val parts = [
          if nm = "" then "<unnamed>" else "\"" ^ nm ^ "\"",
          alphaName (BioHmm.alphabetOf p),
          "M=" ^ Int.toString (BioHmm.modelLength p)
        ]
      in
        leaf (NONE, "HmmProfile(" ^ String.concatWith (sepStr opts) parts ^ ")")
      end

  fun prettyPhyloLca (depth : int) () (_ : BioPhylo.lca_index) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<BioPhylo.lca_index>")

  fun countLeaves (BioPhylo.Node {children = [], ...}) : int = 1
    | countLeaves (BioPhylo.Node {children, ...}) : int =
        List.foldl (fn (ch, acc) => acc + countLeaves ch) 0 children

  fun prettyPhyloNode (depth : int) () (nd as BioPhylo.Node {id, name, branchLength, children, ...}) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val opts = !replOptions
        val headPart =
          case name of
            SOME nm => if nm = "" then "id=" ^ Int.toString id else "\"" ^ nm ^ "\""
          | NONE => "id=" ^ Int.toString id
        val shapePart =
          case children of
            [] => ["leaf"]
          | _ => [Int.toString (List.length children) ^ " children",
                  Int.toString (countLeaves nd) ^ " tips"]
        val lenPart =
          case branchLength of
            SOME bl => ["len=" ^ fmtFixed (3, bl)]
          | NONE => []
      in
        leaf (NONE, "PhyloNode(" ^ String.concatWith (sepStr opts) (headPart :: (shapePart @ lenPart)) ^ ")")
      end

  fun prettyPileupEngine (depth : int) () (_ : BioPileup.engine) : Compiler.pretty =
    if depth <= 0 then dots
    else leaf (SOME "syn.type", "<BioPileup.engine>")

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyPos;
     Compiler.addPrettyPrinter prettySpan;
     Compiler.addPrettyPrinter prettyRegion;
     Compiler.addPrettyPrinter prettySeq;
     Compiler.addPrettyPrinter prettyDna2Bit;
     Compiler.addPrettyPrinter prettyQual;
     Compiler.addPrettyPrinter prettyGeneticCode;
     Compiler.addPrettyPrinter prettyIntervalIndex;
     Compiler.addPrettyPrinter prettyMsa;
     Compiler.addPrettyPrinter prettySubstMatrix;
     Compiler.addPrettyPrinter prettyFmIndex;
     Compiler.addPrettyPrinter prettyMinimizerIndex;
     Compiler.addPrettyPrinter prettyPwm;
     Compiler.addPrettyPrinter prettyHmmProfile;
     Compiler.addPrettyPrinter prettyPhyloLca;
     Compiler.addPrettyPrinter prettyPhyloNode;
     Compiler.addPrettyPrinter prettyPileupEngine)

  val () = installPrinters ()
end
