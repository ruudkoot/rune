(* Standalone Rune-only example: Pangenome GFA & De Bruijn Graph Assembly.
   Demonstrates:
     - Simulating high-coverage reads with sequencing-error bubbles and tips
     - Compacted canonical de Bruijn graph assembly (BioGraphDebruijn)
     - Exporting Graph.t, GFA 1.0 (BioGfa), and FASTA contigs
     - Pangenome GFA 1.0 / 1.1 graph parsing, validation, haplotype walk
       reconstruction, superbubble detection, tip pruning, and shortest walks
       via BioGraphGfa & lib/graph
     - Contig and haplotype verification against ground truth via BioFmIndex *)
structure PangenomeGfaAndDebruijnExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("pangenome_gfa_and_debruijn failed: " ^ msg)

  fun i64 (n : int) : Int64.int = Int64.fromInt n

  fun mutateBase (s : string, idx : int, ch : char) : string =
    CharVector.tabulate (String.size s, fn i => if i = idx then ch else String.sub (s, i))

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
        (* 1. Ground-truth 84-bp unique DNA genome *)
        val truthStr =
          "ACTGACCTGAAGCCTAGATCAGTTCGGATCAAGCTAGCTTAGGCCATTGCAATGCCGTAACGTAGGCTAGTTCAGGACTATAGC"
        val truthSeq = BioSeq.fromString BioSeq.Dna truthStr
        val truthLen = String.size truthStr
        val () = need (truthLen = 84, "unexpected ground-truth length")

        (* Simulate sliding 32-bp reads at stride 4 (duplicated for 2x coverage) + 1 bubble error read *)
        fun sliceReads (pos, acc) =
          if pos + 32 > truthLen then List.rev acc
          else
            let
              val subStr = String.substring (truthStr, pos, 32)
              val r = BioSeq.fromString BioSeq.Dna subStr
            in
              sliceReads (pos + 4, r :: r :: acc)
            end
        val cleanReads = sliceReads (0, [])
        val errRead = BioSeq.fromString BioSeq.Dna
          (mutateBase (String.substring (truthStr, 24, 32), 16, #"G"))
        val allReads = errRead :: cleanReads

        (* 2. Compacted Canonical De Bruijn Assembly (k = 13) *)
        val dbgCfg = BioGraphDebruijn.defaultConfig 13
        val dbg = BioGraphDebruijn.build dbgCfg allReads
        val unitigs = BioGraphDebruijn.unitigs dbg
        val () = need (BioGraphDebruijn.kOf dbg = 13, "kOf mismatch")
        val () = need (Vector.length unitigs = 1,
                       "expected single compacted unitig, got " ^ Int.toString (Vector.length unitigs))

        val dbgGraph = BioGraphDebruijn.toGraph dbg
        val dbgGfa = BioGraphDebruijn.toGfa dbg
        val () = BioGfa.validate dbgGfa
        val dbgGfaText = BioGfa.format dbgGfa
        val contigs = BioGraphDebruijn.toFasta dbg
        val () = need (List.length contigs = 1, "expected 1 FASTA contig")
        val assembledSeq = #seq (hd contigs)
        val () = need (BioSeq.length assembledSeq = truthLen,
                       "assembled contig length mismatch: " ^ Int.toString (BioSeq.length assembledSeq))

        (* 3. Verify assembled contig against ground truth via BioFmIndex *)
        val fm = BioFmIndex.buildFmIndex {occSampleRate = 8, saSampleRate = 8} truthSeq
        val exactCount = BioFmIndex.fmCount (fm, assembledSeq)
        val revCount = BioFmIndex.fmCount (fm, BioSeq.reverseComplement assembledSeq)
        val () = need (exactCount = 1 orelse revCount = 1,
                       "assembled unitig does not match ground truth in forward or reverse orientation")

        (* 4. Pangenome GFA 1.0 Graph with Heterozygous Bubble + Dead-End Tip *)
        val seg1 = String.substring (truthStr, 0, 28)
        val segRef = String.substring (truthStr, 20, 24)  (* overlaps seg1 by 8 bp *)
        val altBase = if String.sub (segRef, 12) = #"A" then #"C" else #"A"
        val segAlt = mutateBase (segRef, 12, altBase)
        val seg4 = String.substring (truthStr, 36, 48)    (* overlaps segRef/segAlt by 8 bp *)
        val tipSeq = String.substring (truthStr, 20, 11)  (* short 11-bp tip overlapping seg1 by 8 bp *)

        val panGfaText =
          "H\tVN:Z:1.0\n" ^
          "S\ts1\t" ^ seg1 ^ "\n" ^
          "S\ts_ref\t" ^ segRef ^ "\n" ^
          "S\ts_alt\t" ^ segAlt ^ "\n" ^
          "S\ts4\t" ^ seg4 ^ "\n" ^
          "S\ts_tip\t" ^ tipSeq ^ "\n" ^
          "L\ts1\t+\ts_ref\t+\t8M\n" ^
          "L\ts1\t+\ts_alt\t+\t8M\n" ^
          "L\ts_ref\t+\ts4\t+\t8M\n" ^
          "L\ts_alt\t+\ts4\t+\t8M\n" ^
          "L\ts1\t+\ts_tip\t+\t8M\n" ^
          "P\thap_ref\ts1+,s_ref+,s4+\t8M,8M\n" ^
          "P\thap_alt\ts1+,s_alt+,s4+\t8M,8M\n"

        val panGfa = BioGfa.parse BioGfa.defaultReadConfig panGfaText
        val () = BioGfa.validate panGfa
        val hapRefSeq = BioGfa.reconstructPath (panGfa, Vector.sub (#paths panGfa, 0))
        val hapAltSeq = BioGfa.reconstructPath (panGfa, Vector.sub (#paths panGfa, 1))
        val () = need (BioSeq.toString hapRefSeq = truthStr,
                       "reconstructed reference haplotype path mismatch")
        val () = need (BioFmIndex.fmCount (fm, hapRefSeq) = 1,
                       "BioFmIndex exact search failed on hap_ref")
        val approxAltHits = BioFmIndex.fmSearchApprox {maxEdits = 1, checkRevComp = false} (fm, hapAltSeq)
        val () = need (List.exists (fn h => #pos h = 0 andalso #editDistance h = 1) approxAltHits,
                       "BioFmIndex approximate search failed to match hap_alt at edit distance 1")

        (* 5. BioGraphGfa: Bidirected Graph Bridge, Tip Pruning, Superbubbles & Shortest Walk *)
        val directed = BioGraphGfa.toDirectedGraph panGfa
        val {csr, vertices} = BioGraphGfa.toCsr panGfa
        val comps = BioGraphGfa.connectedComponents panGfa
        val pruned = BioGraphGfa.pruneTips {maxTipLength = i64 15} panGfa
        val () = need (not (Option.isSome (BioGfa.findSegment (pruned, "s_tip"))),
                       "expected s_tip to be pruned")
        val bubbles = BioGraphGfa.findSuperbubbles pruned
        val () = need (List.exists (fn b =>
                         #source b = ("s1", BioGfa.Fwd) andalso #sink b = ("s4", BioGfa.Fwd)
                         andalso List.length (#interior b) = 2) bubbles,
                       "expected superbubble between s1+ and s4+ with 2 interior alleles")
        val walkOpt = BioGraphGfa.shortestWalk (pruned, ("s1", BioGfa.Fwd), ("s4", BioGfa.Fwd))
        val walkLen =
          case walkOpt of
            SOME w => (need (hd w = ("s1", BioGfa.Fwd) andalso List.last w = ("s4", BioGfa.Fwd),
                             "unexpected walk endpoints");
                       List.length w)
          | NONE => raise Fail "expected shortest walk from s1+ to s4+"

        val gfaOutPath = OS.Path.concat (dir, "assembled.gfa")
        val () = writeText (gfaOutPath, dbgGfaText)
        val fastaOutPath = OS.Path.concat (dir, "contigs.fa")
        val () = writeText (fastaOutPath, BioFasta.format BioFasta.defaultWriteConfig contigs)

        val () =
          print ("Pangenome GFA & De Bruijn Assembly Summary\n" ^
                 "  Reads assembled (k=" ^ Int.toString (BioGraphDebruijn.kOf dbg) ^ "): " ^
                 Int.toString (List.length allReads) ^ " reads -> " ^
                 Int.toString (Vector.length unitigs) ^ " unitig (" ^
                 Int.toString (BioSeq.length assembledSeq) ^ " bp, meanDepth=" ^
                 Real.fmt (StringCvt.FIX (SOME 1)) (#meanDepth (Vector.sub (unitigs, 0))) ^ ")\n" ^
                 "  De Bruijn Graph.t: nodes=" ^ Int.toString (Graph.nodeCount dbgGraph) ^
                 ", GFA bytes=" ^ Int.toString (String.size dbgGfaText) ^ "\n" ^
                 "  Pangenome GFA: directedNodes=" ^ Int.toString (Graph.nodeCount directed) ^
                 ", CSR nodes=" ^ Int.toString (GraphCsr.nodeCount csr) ^
                 " (vertices=" ^ Int.toString (Vector.length vertices) ^
                 "), components=" ^ Int.toString (List.length comps) ^ "\n" ^
                 "  Tip pruning + superbubbles: detected " ^ Int.toString (List.length bubbles) ^
                 " superbubble(s), shortest walk=" ^ Int.toString walkLen ^ " segments\n" ^
                 "  BioFmIndex verification: hap_ref exactCount=" ^ Int.toString (BioFmIndex.fmCount (fm, hapRefSeq)) ^
                 ", hap_alt approxHits(d<=1)=" ^ Int.toString (List.length approxAltHits) ^ "\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (assembled.gfa, contigs.fa)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: pangenome_gfa_and_debruijn [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PangenomeGfaAndDebruijnExample.main ()
