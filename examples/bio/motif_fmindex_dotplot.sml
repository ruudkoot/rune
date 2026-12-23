(* Standalone Rune-only example: FM-Index, PWM Motif Scanning & Dotplot.
   Demonstrates:
     - Multi-contig genome construction & SA-IS / Kasai LCP / BWT verification
     - Sampled BioFmIndex backward search (fmCount, fmLocate) and approximate
       seed-and-extend search (fmSearchApprox) + multi-contig minimizer index
     - PWM construction and exact DP p-value threshold calibration + both-strand
       TF binding-site scanning (BioFmIndex.scanPwm)
     - Pairwise syntenic & inversion k-mer dotplot (BioVizPlot.dotplot) rendered
       to validated SVG 2 *)
structure MotifFmIndexDotplotExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("motif_fmindex_dotplot failed: " ^ msg)

  fun fmtSci (x : real) : string =
    let
      val raw = Real.fmt (StringCvt.SCI (SOME 2)) x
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
        (* 1. Multi-contig synthetic genome with planted TF motif ("CACGTGAA" & RC "TTCACGTG")
              and a shared 42-bp segment that is inverted in contigB *)
        val motifFwd = "CACGTGAA"
        val motifRev = "TTCACGTG"
        val sharedBlock =
          "CTGATCGATAGCTAGCTAGCATGCATGCTAGCTAGCATCGAT" (* 42 bp *)
        val sharedRc = BioSeq.toString (BioSeq.reverseComplement (BioSeq.fromString BioSeq.Dna sharedBlock))

        val contigAStr =
          "GGATCCGATCTA" ^ motifFwd ^ "TTAGCATCG" ^
          sharedBlock ^
          "AAACCCGGG" ^ motifRev ^ "TTTGGCCA"
        val contigBStr =
          "CCGGTTAAGCTA" ^ motifFwd ^ "CGATGCTAG" ^
          sharedRc ^
          "TTTCCCAAA" ^ motifFwd ^ "CCAAGGTT"

        val seqA = BioSeq.fromString BioSeq.Dna contigAStr
        val seqB = BioSeq.fromString BioSeq.Dna contigBStr

        (* 2. SA-IS Suffix Array, Kasai LCP & BWT Inversion Check *)
        val rawBytes = Byte.stringToBytes (contigAStr ^ "$")
        val sa = BioFmIndex.suffixArray rawBytes
        val lcp = BioFmIndex.lcpArray (rawBytes, sa)
        val bwtRes = BioFmIndex.bwt rawBytes
        val inv = BioFmIndex.invertBwt bwtRes
        val () = need (Vector.length sa = String.size contigAStr + 1, "SA length mismatch")
        val () = need (Vector.length lcp = Vector.length sa andalso Vector.sub (lcp, 0) = 0, "LCP mismatch")
        val () = need (inv = rawBytes, "BWT inversion mismatch")

        (* 3. Sampled FM-Index: Exact Backward Search + Approximate Seed-and-Extend *)
        val fmA = BioFmIndex.buildFmIndex {occSampleRate = 8, saSampleRate = 8} seqA
        val fmB = BioFmIndex.buildFmIndex {occSampleRate = 8, saSampleRate = 8} seqB
        val patExact = BioSeq.fromString BioSeq.Dna motifFwd
        val exactCntA = BioFmIndex.fmCount (fmA, patExact)
        val exactLocsA = BioFmIndex.fmLocate (fmA, patExact)
        val () = need (exactCntA = 1 andalso exactLocsA = [12],
                       "expected exact hit at offset 12 in contigA")

        (* 1-mismatch query against planted motif *)
        val patMut = BioSeq.fromString BioSeq.Dna "CACGTGAT"
        val approxHitsA = BioFmIndex.fmSearchApprox {maxEdits = 1, checkRevComp = true} (fmA, patMut)
        val () = need (List.exists (fn h => #pos h = 12 andalso #editDistance h <= 1) approxHitsA,
                       "expected approximate hit at offset 12 in contigA")
        val () = need (BioFmIndex.fmCount (fmB, patExact) = 2,
                       "expected 2 forward motif occurrences in contigB")

        (* Multi-contig minimizer anchor index *)
        val minIdx = BioFmIndex.buildMinimizerIndex {k = 9, w = 5, canonical = true}
          (Vector.fromList [seqA, seqB])
        val anchors = BioFmIndex.queryMinimizers (minIdx, BioSeq.fromString BioSeq.Dna sharedRc)
        val () = need (List.exists (fn a => #targetIdx a = 0 andalso not (#sameStrand a)) anchors
                       andalso List.exists (fn a => #targetIdx a = 1 andalso #sameStrand a) anchors,
                       "expected canonical minimizer anchors on both contigA (rev) and contigB (fwd)")

        (* 4. PWM TF Binding-Site Scanning with Exact DP P-value Thresholding *)
        val bg = [(#"A", 0.25), (#"C", 0.25), (#"G", 0.25), (#"T", 0.25)]
        fun colFor (b : char) =
          List.map (fn ch => (ch, if ch = b then 20.0 else 0.0)) [#"A", #"C", #"G", #"T"]
        val pwm = BioFmIndex.pwmFromCounts {
          alphabet = BioSeq.Dna,
          counts = Vector.fromList [
            colFor #"C", colFor #"A", colFor #"C", colFor #"G",
            colFor #"T", colFor #"G", colFor #"A", colFor #"A"
          ],
          background = bg,
          pseudocount = 0.05
        }
        val thresh = BioFmIndex.pwmThresholdForPValue (pwm, 0.001)
        val hitsA = BioFmIndex.scanPwm {pValueThreshold = 0.001, bothStrands = true} (pwm, seqA)
        val hitsB = BioFmIndex.scanPwm {pValueThreshold = 0.001, bothStrands = true} (pwm, seqB)
        val () = need (List.exists (fn h => #pos h = 12 andalso #strand h = BioCoord.Plus) hitsA,
                       "PWM scan missed forward motif on contigA")
        val () = need (List.exists (fn h => #strand h = BioCoord.Minus) hitsA,
                       "PWM scan missed reverse-strand motif on contigA")
        val () = need (List.length hitsB >= 2, "expected >= 2 PWM motif hits on contigB")

        (* 5. Pairwise Inversion Dotplot via BioVizPlot -> SVG 2 *)
        val book = FontBook.default ()
        val dp = BioVizPlot.dotplot ({
          title = SOME "Contig A vs Contig B (Inversion & Motif Synteny)",
          xLabel = "contigA (bp)",
          yLabel = "contigB (bp)",
          kmerSize = 7,
          checkRevComp = true,
          widthPt = 320.0,
          heightPt = 320.0,
          theme = BioVizTheme.publication
        }, seqA, seqB)
        val dpCompiled = Plot.compile book (Plot.single dp)
        val () = need (Vector.length (#panels2d dpCompiled) = 1
                       andalso Vector.length (#hits dpCompiled) > 0,
                       "expected dotplot panel and plotted k-mer hits")
        val dpScene = #scene dpCompiled
        val dpSvgDoc = SvgDraw.fromDraw dpScene
        val () = need (SvgValidate.isValid Svg.Svg2 dpSvgDoc, "dotplot SVG failed SvgValidate")
        val dpSvg = Svg.toString dpSvgDoc
        val () = need (String.isSubstring "<svg" dpSvg andalso String.isSubstring "<path" dpSvg
                       andalso String.size dpSvg > 1000,
                       "dotplot SVG missing expected vector paths")

        val () = writeText (OS.Path.concat (dir, "dotplot.svg"), dpSvg)

        val () =
          print ("FM-Index, PWM Motif Scanning & Inversion Dotplot Summary\n" ^
                 "  Multi-contig lengths: contigA=" ^ Int.toString (BioSeq.length seqA) ^
                 " bp, contigB=" ^ Int.toString (BioSeq.length seqB) ^ " bp\n" ^
                 "  FM-Index: exactCount(contigA)=" ^ Int.toString exactCntA ^
                 ", approxHits(d<=1)=" ^ Int.toString (List.length approxHitsA) ^
                 ", minimizerAnchors=" ^ Int.toString (List.length anchors) ^ "\n" ^
                 "  PWM DP threshold (p<=0.001)=" ^ fmtSci thresh ^
                 ", hitsA=" ^ Int.toString (List.length hitsA) ^
                 ", hitsB=" ^ Int.toString (List.length hitsB) ^ "\n" ^
                 "  Inversion dotplot SVG validated: " ^ Int.toString (String.size dpSvg) ^ " bytes\n")
        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (dotplot.svg)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: motif_fmindex_dotplot [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = MotifFmIndexDotplotExample.main ()
