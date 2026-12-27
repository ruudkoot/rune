(* Standalone Rune-only example: Progressive MSA, Profile HMM, ML Phylogeny & Viz.
   Demonstrates:
     - Progressive Multiple Sequence Alignment (BioAlign.progressiveMsa)
     - Plan-7 Profile HMM construction, HMMER3 .hmm codec & scoring (BioHmm)
     - Neighbor-Joining seed tree, GTR+Gamma4+I ML inference with NNI/SPR,
       and nonparametric bootstrap support (BioPhyloInfer)
     - Outgroup rerooting, RF comparison, Newick/NEXUS/PhyloXML export, and
       ASCII cladogram rendering (BioPhylo, BioPhyloXml, BioPretty)
     - Rectangular & circular phylograms (BioVizPhylo) and MSA Shannon logo
       (BioVizPlot) rendered to validated SVG 2 *)
structure PhyloMsaMlAndVizExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("phylo_msa_ml_and_viz failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0E~4 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun fmt2 (x : real) : string =
    let
      val raw = Real.fmt (StringCvt.FIX (SOME 2)) x
    in
      CharVector.tabulate (String.size raw, fn i =>
        let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
    end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Five homologous DNA sequences with conserved core + clade divergence *)
        val taxaSeqs = [
          ("TaxonA",   BioSeq.fromString BioSeq.Dna "ATGCGATACGTTAGCCTAGGAATCGATCCATGCGTT"),
          ("TaxonB",   BioSeq.fromString BioSeq.Dna "ATGCGATACGTTAGCCCAGGAATCGATCCATGCGCT"),
          ("TaxonC",   BioSeq.fromString BioSeq.Dna "ATGCGCTACGTTAGCCTAGGGATCGATCAATGTGTT"),
          ("TaxonD",   BioSeq.fromString BioSeq.Dna "ATGCGCTGCGTTAGCCAGGGATCGATCGATGCGTT"),
          ("Outgroup", BioSeq.fromString BioSeq.Dna "ATGTAATGCGTTAGCTAGGGATCGAGGCATACAAT")
        ]
        val msa = BioAlign.progressiveMsa {
          matrix = BioAlign.ednafull,
          gaps = BioAlign.AffineGap {openCost = 6, extendCost = 1},
          refineIters = 2,
          limits = BioLimits.defaultLimits
        } taxaSeqs
        val () = need (BioMsa.rowCount msa = 5, "expected 5 aligned rows")
        val () = need (BioMsa.columnCount msa >= 35, "unexpected MSA column count")

        (* 2. Conserved Domain Plan-7 Profile HMM (BioHmm) *)
        val hmm = BioHmm.buildFromMsa {
          name = "conserved_dna_domain",
          maxGapFrac = 0.5,
          pseudocount = 0.5
        } msa
        val hmmText = BioHmm.formatHmmer3 hmm
        val hmmParsed = BioHmm.parseHmmer3 BioLimits.defaultLimits hmmText
        val () = need (List.length hmmParsed = 1, "expected 1 HMMER3 profile on roundtrip")
        val hmm2 = hd hmmParsed
        val queryWithDomain = BioSeq.fromString BioSeq.Dna
          "TTTTTTATGCGATACGTTAGCCTAGGAATCGATCCATGCGTTCCCCCC"
        val vit = BioHmm.viterbi BioHmm.LocalUniHit (hmm2, queryWithDomain)
        val fb = BioHmm.forwardBackward BioHmm.LocalUniHit (hmm2, queryWithDomain)
        val () = need (#logOddsBits vit > 0.0, "expected positive HMM Viterbi bit-score on homologous domain")
        val () = need (#logOddsBits vit <= #forwardLogOddsBits fb + 1.0E~5,
                       "Viterbi log-odds exceeded Forward log-odds")

        (* 3. NJ Seed Tree + GTR+Gamma4+I ML Inference + Bootstrap *)
        val dm = BioPhyloInfer.distanceMatrix BioPhyloInfer.K80 msa
        val njTree = BioPhyloInfer.neighborJoining dm
        val gtrModel = BioPhyloInfer.MlGtr {
          rates = {ac = 1.0, ag = 3.0, at = 1.0, cg = 1.0, ct = 3.0, gt = 1.0},
          freqs = (0.25, 0.25, 0.25, 0.25)
        }
        val gamma4I : BioPhyloInfer.rate_model = {
          gammaCategories = 4,
          alpha = 0.8,
          propInvariant = 0.1
        }
        val mlRes = BioPhyloInfer.inferMl {
          model = gtrModel,
          rates = gamma4I,
          search = BioPhyloInfer.SearchSpr,
          optimizeModel = true,
          startTree = SOME njTree,
          maxIters = 12,
          tol = 1.0E~4
        } msa
        val () = need (#logLikelihood mlRes < 0.0 andalso Real.isFinite (#aic mlRes) andalso Real.isFinite (#bic mlRes),
                       "invalid ML inference result")

        val bootRes = BioPhyloInfer.bootstrap {
          replicates = 50,
          seed = 0w20261221,
          infer = fn m =>
            BioPhyloInfer.neighborJoining (BioPhyloInfer.distanceMatrix BioPhyloInfer.Jc69 m)
        } (#tree mlRes, msa)
        val () = need (List.length (#replicateTrees bootRes) = 50, "expected 50 bootstrap replicates")

        val rootedTree = BioPhylo.rerootOutgroup (#annotatedTree bootRes, "Outgroup")
        val rf = BioPhylo.robinsonFoulds (njTree, rootedTree)
        val () = need (#rf rf >= 0 andalso #maxRf rf > 0, "invalid Robinson-Foulds distance")

        (* 4. Export Newick, NEXUS, PhyloXML & ASCII Cladogram *)
        val newickStr = BioPhylo.formatNewick {includeMeta = true, precision = 4} rootedTree
        val nexusStr = BioPhylo.formatNexus {
          taxa = Vector.fromList (BioPhylo.leafNames rootedTree),
          trees = [rootedTree],
          characters = SOME msa,
          distances = SOME dm
        }
        val pxRec = BioPhyloXml.fromTree rootedTree
        val phyloXmlStr = BioPhyloXml.format [pxRec]
        val pxRound = BioPhyloXml.parse BioLimits.defaultLimits phyloXmlStr
        val () = need (List.length pxRound = 1, "PhyloXML roundtrip failed")
        val cladogramStr = Pretty.render 72 (BioPretty.cladogramDoc {
          maxWidth = 68, showSupport = true, showLengths = true
        } rootedTree)
        val () = need (String.size cladogramStr > 0, "empty ASCII cladogram")

        (* 5. Render Rectangular & Circular Phylograms + MSA Shannon Sequence Logo *)
        val book = FontBook.default ()
        val rectCfg : BioVizPhylo.config = {
          layout = BioVizPhylo.Rectangular,
          useBranchLengths = true,
          widthPt = 480.0,
          heightPt = 300.0,
          title = SOME "GTR+Gamma4+I ML Phylogeny (Rectangular)",
          showTipLabels = true,
          showSupport = true,
          minSupportToShow = 0.0,
          showScaleBar = true,
          highlights = [],
          collapsedNodes = [],
          tipColors = [("Outgroup", Color.fromRgb8 (180, 60, 40))],
          theme = BioVizTheme.publication
        }
        val circCfg : BioVizPhylo.config = {
          layout = BioVizPhylo.Circular,
          useBranchLengths = true,
          widthPt = 380.0,
          heightPt = 380.0,
          title = SOME "GTR+Gamma4+I ML Phylogeny (Circular)",
          showTipLabels = true,
          showSupport = true,
          minSupportToShow = 0.0,
          showScaleBar = true,
          highlights = [],
          collapsedNodes = [],
          tipColors = [("Outgroup", Color.fromRgb8 (180, 60, 40))],
          theme = BioVizTheme.publication
        }
        val rectSvgDoc = SvgDraw.fromDraw (BioVizPhylo.toDraw (book, rectCfg, rootedTree))
        val circSvgDoc = SvgDraw.fromDraw (BioVizPhylo.toDraw (book, circCfg, rootedTree))
        val () = need (SvgValidate.isValid Svg.Svg2 rectSvgDoc, "rectangular phylogram SVG invalid")
        val () = need (SvgValidate.isValid Svg.Svg2 circSvgDoc, "circular phylogram SVG invalid")
        val rectSvg = Svg.toString rectSvgDoc
        val circSvg = Svg.toString circSvgDoc
        val () = need (String.isSubstring "<svg" rectSvg andalso String.isSubstring "<path" rectSvg
                       andalso String.isSubstring "<svg" circSvg andalso String.isSubstring "<path" circSvg
                       andalso String.size rectSvg > 1000 andalso String.size circSvg > 1000,
                       "phylogram SVGs missing expected vector paths")

        val logoScene = BioVizPlot.msaLogoToDraw (book, {
          title = SOME "Conserved Core MSA & Shannon Sequence Logo",
          startCol = 0,
          endCol = SOME 24,
          showLogo = true,
          showConservation = true,
          proteinPalette = BioVizTheme.ClustalX,
          widthPt = 480.0,
          theme = BioVizTheme.publication
        }, msa)
        val logoSvgDoc = SvgDraw.fromDraw logoScene
        val () = need (SvgValidate.isValid Svg.Svg2 logoSvgDoc, "MSA logo SVG invalid")
        val logoSvg = Svg.toString logoSvgDoc

        val () = writeText (OS.Path.concat (dir, "tree.nwk"), newickStr ^ "\n")
        val () = writeText (OS.Path.concat (dir, "tree.nex"), nexusStr)
        val () = writeText (OS.Path.concat (dir, "tree.phyloxml"), phyloXmlStr)
        val () = writeText (OS.Path.concat (dir, "phylogram_rect.svg"), rectSvg)
        val () = writeText (OS.Path.concat (dir, "phylogram_circ.svg"), circSvg)
        val () = writeText (OS.Path.concat (dir, "msa_logo.svg"), logoSvg)

        val () =
          print ("Phylogenetics, Progressive MSA, Profile HMM & Visualization Summary\n" ^
                 "  Progressive MSA: " ^ Int.toString (BioMsa.rowCount msa) ^ " taxa x " ^
                 Int.toString (BioMsa.columnCount msa) ^ " cols\n" ^
                 "  Plan-7 HMM: modelLen=" ^ Int.toString (BioHmm.modelLength hmm2) ^
                 ", Viterbi=" ^ fmt2 (#logOddsBits vit) ^ " bits, Forward=" ^
                 fmt2 (#forwardLogOddsBits fb) ^ " bits\n" ^
                 "  ML (GTR+Gamma4+I, SPR): logL=" ^ fmt2 (#logLikelihood mlRes) ^
                 ", AIC=" ^ fmt2 (#aic mlRes) ^ ", BIC=" ^ fmt2 (#bic mlRes) ^
                 ", RF(vs NJ)=" ^ Int.toString (#rf rf) ^ "/" ^ Int.toString (#maxRf rf) ^ "\n" ^
                 "  Exports: Newick=" ^ Int.toString (String.size newickStr) ^
                 " B, NEXUS=" ^ Int.toString (String.size nexusStr) ^
                 " B, PhyloXML=" ^ Int.toString (String.size phyloXmlStr) ^ " B\n" ^
                 "  Cladogram:\n" ^ cladogramStr ^ "\n" ^
                 "  SVGs validated: rect=" ^ Int.toString (String.size rectSvg) ^
                 " B, circ=" ^ Int.toString (String.size circSvg) ^
                 " B, msaLogo=" ^ Int.toString (String.size logoSvg) ^ " B\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (tree.nwk, tree.nex, tree.phyloxml, phylogram_rect.svg, phylogram_circ.svg, msa_logo.svg)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: phylo_msa_ml_and_viz [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PhyloMsaMlAndVizExample.main ()
