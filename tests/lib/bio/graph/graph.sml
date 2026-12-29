(* libraries: test/unit graph bio bio/io bio/graph *)
(* Unit tests for lib/bio/graph: BioGraphGfa and BioGraphDebruijn. *)
structure BioGraphTests =
struct
  val check = Expect.that

  fun i64 s =
    case Int64.fromString s of
      SOME v => v
    | NONE => raise Fail ("bad int64: " ^ s)

  fun isBioErrorKind (expected : BioError.kind) (e : exn) : bool =
    case e of
      BioError.BioError info => #kind info = expected
    | _ => false

  (* ---- 1. BioGraphGfa ---- *)
  fun testBioGraphGfa () =
    let
      (* Diamond / superbubble s1 -> {s2, s3} -> s4, plus a short dead-end tip s1 -> tip,
         and a disconnected component s5 *)
      val gfaText =
        "H\tVN:Z:1.0\n" ^
        "S\ts1\tAAACCC\n" ^
        "S\ts2\tCCCTTT\n" ^
        "S\ts3\tCCCGGG\n" ^
        "S\ts4\tTTTAAA\n" ^
        "S\ttip\tAA\n" ^
        "S\ts5\tGGGGGGGG\n" ^
        "L\ts1\t+\ts2\t+\t3M\n" ^
        "L\ts1\t+\ts3\t+\t3M\n" ^
        "L\ts2\t+\ts4\t+\t3M\n" ^
        "L\ts3\t+\ts4\t+\t3M\n" ^
        "L\ts1\t+\ttip\t+\t1M\n"
      val g = BioGfa.parse BioGfa.defaultReadConfig gfaText
      val dg = BioGraphGfa.toDirectedGraph g
      val {csr, vertices} = BioGraphGfa.toCsr g
      val seqs = List.map (fn (s : BioGfa.segment) => (#name s, valOf (#seq s)))
        (Vector.foldr (op ::) [] (#segments g))
      val gBack = BioGraphGfa.fromDirectedGraph {version = BioGfa.Gfa1_0, seqs = seqs} dg
      val comps = BioGraphGfa.connectedComponents g
      val bubblesRaw = BioGraphGfa.findSuperbubbles g
      val pruned = BioGraphGfa.pruneTips {maxTipLength = i64 "4"} g
      val bubblesPruned = BioGraphGfa.findSuperbubbles pruned
      val walkOpt = BioGraphGfa.shortestWalk (g, ("s1", BioGfa.Fwd), ("s4", BioGfa.Fwd))
      val noWalk = BioGraphGfa.shortestWalk (g, ("s1", BioGfa.Fwd), ("s5", BioGfa.Fwd))
    in
      check ("BioGraphGfa toDirectedGraph, toCsr, fromDirectedGraph",
             Graph.nodeCount dg = 12
             andalso GraphCsr.nodeCount csr = 12
             andalso Vector.length vertices = 12
             andalso Vector.length (#segments gBack) = 6);
      check ("BioGraphGfa connectedComponents, findSuperbubbles, pruneTips, shortestWalk",
             List.length comps = 2
             andalso List.null bubblesRaw
             andalso List.exists (fn b =>
               #source b = ("s1", BioGfa.Fwd) andalso #sink b = ("s4", BioGfa.Fwd)) bubblesPruned
             andalso not (Option.isSome (BioGfa.findSegment (pruned, "tip")))
             andalso Option.isSome (BioGfa.findSegment (pruned, "s5"))
             andalso (case walkOpt of
                        SOME w => hd w = ("s1", BioGfa.Fwd) andalso List.last w = ("s4", BioGfa.Fwd)
                      | NONE => false)
             andalso not (Option.isSome noWalk));

      (* Audit regressions for BioGraphGfa *)
      let
        (* 1. Cyclic superbubble s1 -> {s2, s3} -> s4 -> s1 MUST NOT be reported as acyclic *)
        val cyclicGfaText =
          "H\tVN:Z:1.0\n" ^
          "S\ts1\tAAACCC\n" ^
          "S\ts2\tCCCTTT\n" ^
          "S\ts3\tCCCGGG\n" ^
          "S\ts4\tTTTAAA\n" ^
          "L\ts1\t+\ts2\t+\t3M\n" ^
          "L\ts1\t+\ts3\t+\t3M\n" ^
          "L\ts2\t+\ts4\t+\t3M\n" ^
          "L\ts3\t+\ts4\t+\t3M\n" ^
          "L\ts4\t+\ts1\t+\t3M\n"
        val cyclicG = BioGfa.parse BioGfa.defaultReadConfig cyclicGfaText
        val cyclicBubbles = BioGraphGfa.findSuperbubbles cyclicG

        (* 2. Asymmetric CIGAR overlap (1M3I1M: refLen=2, qryLen=5) picks shorter net path *)
        val asymGfaText =
          "H\tVN:Z:1.0\n" ^
          "S\ts1\tAAAAAAAA\n" ^
          "S\ts2\tCCCCCCCC\n" ^
          "S\ts3\tGGGGGGGG\n" ^
          "S\ts4\tTTTTTTTT\n" ^
          (* Path via s2: s1->s2 has qryLen=5 (net 8-5=3), s2->s4 has 2M (net 6) => total 9 *)
          (* Path via s3: s1->s3 has 3M (net 5), s3->s4 has 3M (net 5) => total 10 *)
          (* With swapped ref/qry bug, s1->s2 used refLen=2 (net 6), total 12 > 10 and chose s3! *)
          "L\ts1\t+\ts2\t+\t1M3I1M\n" ^
          "L\ts2\t+\ts4\t+\t2M\n" ^
          "L\ts1\t+\ts3\t+\t3M\n" ^
          "L\ts3\t+\ts4\t+\t3M\n"
        val asymG = BioGfa.parse BioGfa.defaultReadConfig asymGfaText
        val asymWalk = BioGraphGfa.shortestWalk (asymG, ("s1", BioGfa.Fwd), ("s4", BioGfa.Fwd))

        (* 3. GFA 2.0 tip pruning over edges2 *)
        val gfa2Text =
          "H\tVN:Z:2.0\n" ^
          "S\ts1\t6\tAAACCC\n" ^
          "S\ts2\t6\tCCCTTT\n" ^
          "S\ttip\t2\tAA\n" ^
          "E\te1\ts1+\ts2+\t3\t6$\t0\t3\t3M\n" ^
          "E\te2\ts1+\ttip+\t5\t6$\t0\t1\t1M\n"
        val g2 = BioGfa.parse BioGfa.defaultReadConfig gfa2Text
        val g2Pruned = BioGraphGfa.pruneTips {maxTipLength = i64 "4"} g2

        (* 4. fromDirectedGraph rejects negative length and conflicting strand lengths *)
        val negLenGr = Graph.fromEdges GraphCsr.Directed {
          nodes = [{segmentName = "a", orient = BioGfa.Fwd, length = i64 "-5"}],
          edges = []
        }
        val conflictGr = Graph.fromEdges GraphCsr.Directed {
          nodes = [
            {segmentName = "a", orient = BioGfa.Fwd, length = i64 "10"},
            {segmentName = "a", orient = BioGfa.Rev, length = i64 "20"}
          ],
          edges = []
        }
      in
        check ("findSuperbubbles rejects cyclic s -> {a,b} -> t -> s bubble",
               List.null cyclicBubbles);
        check ("shortestWalk uses target query overlap on asymmetric CIGAR",
               asymWalk = SOME [("s1", BioGfa.Fwd), ("s2", BioGfa.Fwd), ("s4", BioGfa.Fwd)]);
        check ("pruneTips removes dead-end tips in GFA 2.0 edges2 graphs",
               Option.isSome (BioGfa.findSegment (g2Pruned, "s1"))
               andalso Option.isSome (BioGfa.findSegment (g2Pruned, "s2"))
               andalso not (Option.isSome (BioGfa.findSegment (g2Pruned, "tip"))));
        Expect.raises ("fromDirectedGraph rejects negative vertex length",
          isBioErrorKind BioError.Coordinate,
          fn () => BioGraphGfa.fromDirectedGraph {version = BioGfa.Gfa1_0, seqs = []} negLenGr);
        Expect.raises ("fromDirectedGraph rejects conflicting strand lengths",
          isBioErrorKind BioError.Format,
          fn () => BioGraphGfa.fromDirectedGraph {version = BioGfa.Gfa1_0, seqs = []} conflictGr)
      end
    end
    handle BioError.BioError info => Expect.fail ("BioGraphGfa unexpected BioError: " ^ BioError.format info)

  (* ---- 2. BioGraphDebruijn ---- *)
  fun testBioGraphDebruijn () =
    let
      (* Synthetic 24-bp genome with 4x clean reads + 1 single-base sequencing error read (bubble) *)
      val genome =  "ACTGACTGTCAGGTCAGCATCGAT"
      val errRead = "ACTGACTGTCAGATCAgCATCGAT"
      val reads = [
        BioSeq.fromString BioSeq.Dna genome,
        BioSeq.fromString BioSeq.Dna genome,
        BioSeq.fromString BioSeq.Dna errRead
      ]
      val cfgNoPop : BioGraphDebruijn.build_config = {
        k = 7,
        minKmerCount = 1,
        pruneTipsLen = SOME 10,
        popBubbles = false,
        limits = BioLimits.defaultLimits
      }
      val cfgPop = BioGraphDebruijn.defaultConfig 7
      val cfgPop1 : BioGraphDebruijn.build_config = {
        k = 7,
        minKmerCount = 1,
        pruneTipsLen = NONE,
        popBubbles = true,
        limits = BioLimits.defaultLimits
      }
      val dbgRaw = BioGraphDebruijn.build cfgNoPop reads
      val dbgPop = BioGraphDebruijn.build cfgPop1 reads
      val dbgClean = BioGraphDebruijn.build cfgPop reads
      val gr = BioGraphDebruijn.toGraph dbgClean
      val gfa = BioGraphDebruijn.toGfa dbgClean
      val () = BioGfa.validate gfa
      val contigs = BioGraphDebruijn.toFasta dbgClean
      (* 5' incoming tip pruning test case: minKmerCount = 1, popBubbles = false *)
      val tip5Read = "TTT" ^ String.substring (genome, 8, 12)
      val tip5Reads = [
        BioSeq.fromString BioSeq.Dna genome,
        BioSeq.fromString BioSeq.Dna tip5Read
      ]
      val cfgNoPrune : BioGraphDebruijn.build_config = {
        k = 7,
        minKmerCount = 1,
        pruneTipsLen = NONE,
        popBubbles = false,
        limits = BioLimits.defaultLimits
      }
      val cfgPrune5Tip : BioGraphDebruijn.build_config = {
        k = 7,
        minKmerCount = 1,
        pruneTipsLen = SOME 10,
        popBubbles = false,
        limits = BioLimits.defaultLimits
      }
      val dbgWith5Tip = BioGraphDebruijn.build cfgNoPrune tip5Reads
      val dbgPruned5Tip = BioGraphDebruijn.build cfgPrune5Tip tip5Reads
    in
      check ("BioGraphDebruijn odd-k assembly, bubble popping, toGraph, toGfa, toFasta",
             BioGraphDebruijn.kOf dbgClean = 7
             andalso Vector.length (BioGraphDebruijn.unitigs dbgRaw) >= Vector.length (BioGraphDebruijn.unitigs dbgPop)
             andalso Vector.length (BioGraphDebruijn.unitigs dbgClean) = 1
             andalso BioSeq.length (#seq (hd contigs)) = 24
             andalso Graph.nodeCount gr = 1
             andalso Vector.length (#segments gfa) = 1);
      check ("BioGraphDebruijn 5' incoming tip pruning (minKmerCount=1, popBubbles=false)",
             Vector.length (BioGraphDebruijn.unitigs dbgWith5Tip) >= 3
             andalso Vector.length (BioGraphDebruijn.unitigs dbgPruned5Tip) = 1
             andalso BioSeq.length (#seq (Vector.sub (BioGraphDebruijn.unitigs dbgPruned5Tip, 0))) = 24);
      Expect.raises ("BioGraphDebruijn.build rejects even k",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioGraphDebruijn.build (BioGraphDebruijn.defaultConfig 6) reads);
      Expect.raises ("BioGraphDebruijn.build rejects k out of range",
        isBioErrorKind BioError.InvalidArgument,
        fn () => BioGraphDebruijn.build (BioGraphDebruijn.defaultConfig 33) reads);

      (* Audit regressions: empty input, hairpin/palindrome compaction, cumulative maxSequenceBytes *)
      let
        val emptyDbg = BioGraphDebruijn.build cfgNoPrune []
        val emptyGr = BioGraphDebruijn.toGraph emptyDbg
        val emptyGfa = BioGraphDebruijn.toGfa emptyDbg
        val emptyFasta = BioGraphDebruijn.toFasta emptyDbg
        val hairpinDbg = BioGraphDebruijn.build {
          k = 3, minKmerCount = 1, pruneTipsLen = NONE, popBubbles = false,
          limits = BioLimits.defaultLimits
        } [BioSeq.fromString BioSeq.Dna "AACGTT"]
        val hairpinGfa = BioGraphDebruijn.toGfa hairpinDbg
        val () = BioGfa.validate hairpinGfa
        val tightLim : BioLimits.limits = {
          maxSequenceBytes = SOME (IntInf.fromInt 30),
          maxRecordBytes = #maxRecordBytes BioLimits.defaultLimits,
          maxLineBytes = #maxLineBytes BioLimits.defaultLimits,
          maxHeaderBytes = #maxHeaderBytes BioLimits.defaultLimits,
          maxBgzfDecompressedBytes = #maxBgzfDecompressedBytes BioLimits.defaultLimits,
          maxCramSliceRecords = #maxCramSliceRecords BioLimits.defaultLimits,
          maxIndexBins = #maxIndexBins BioLimits.defaultLimits,
          maxTreeDepth = #maxTreeDepth BioLimits.defaultLimits,
          maxAlignmentCells = #maxAlignmentCells BioLimits.defaultLimits,
          maxBigWigZoomLevels = #maxBigWigZoomLevels BioLimits.defaultLimits,
          maxAuxTags = #maxAuxTags BioLimits.defaultLimits
        }
        val tightCfg : BioGraphDebruijn.build_config = {
          k = 5, minKmerCount = 1, pruneTipsLen = NONE, popBubbles = false,
          limits = tightLim
        }
        val s20 = BioSeq.fromString BioSeq.Dna "ACGTACGTACGTACGTACGT"
      in
        check ("BioGraphDebruijn handles empty input cleanly across toGraph/toGfa/toFasta",
               Vector.length (BioGraphDebruijn.unitigs emptyDbg) = 0
               andalso Graph.nodeCount emptyGr = 0
               andalso Vector.length (#segments emptyGfa) = 0
               andalso List.null emptyFasta);
        check ("BioGraphDebruijn compacts palindromic hairpin cleanly with valid GFA",
               Vector.length (BioGraphDebruijn.unitigs hairpinDbg) = 1
               andalso Vector.length (#links hairpinGfa) = 1);
        Expect.raises ("BioGraphDebruijn.build enforces cumulative maxSequenceBytes across reads",
          isBioErrorKind BioError.LimitExceeded,
          fn () => BioGraphDebruijn.build tightCfg [s20, s20])
      end
    end

  val tests =
    Test.describe "bio/graph"
      [Test.it "BioGraphGfa" testBioGraphGfa,
       Test.it "BioGraphDebruijn" testBioGraphDebruijn]
end

structure BioGraphMain = Main (struct val name = "bio/graph" val tests = BioGraphTests.tests end)
val () = BioGraphMain.main ()
