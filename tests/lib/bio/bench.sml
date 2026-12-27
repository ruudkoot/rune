(* libraries: test/unit compress io bio bio/io *)
(* Deterministic benchmark suite and fast smoke check for lib/bio (M19).
   Default (no --bench): runs fast (<2s) smoke checks under Test/Main.
   With --bench: runs production-scale deterministic workloads, prints
   Runtime.stats () summaries, and outputs PASS bio-bench: ... *)
structure BioBench =
struct
  val check = Expect.that

  fun elapsedMicros (t0 : Time.time, t1 : Time.time) : real =
    Real.fromLargeInt (Time.toMicroseconds (Time.- (t1, t0)))

  fun fmtReal (dec : int, x : real) : string =
    if not (Real.isFinite x) then "0.0"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME dec)) (~x)
    else Real.fmt (StringCvt.FIX (SOME dec)) x

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun measureWithStats (f : unit -> 'a) : 'a * real * {instrs : int, allocMiB : real, liveMiB : real} =
    let
      val s0 = Runtime.stats ()
      val t0 = Time.now ()
      val r = f ()
      val t1 = Time.now ()
      val s1 = Runtime.stats ()
      val ms0 = elapsedMicros (t0, t1) / 1000.0
      val ms = if ms0 < 0.001 then 0.001 else ms0
      val instrs = #instructions s1 - #instructions s0
      val allocMiB = Real.fromInt (#bytes s1 - #bytes s0) / 1048576.0
      val liveMiB = Real.fromInt (#live s1) / 1048576.0
    in
      (r, ms, {instrs = instrs, allocMiB = allocMiB, liveMiB = liveMiB})
    end

  fun reportStatLine (name : string, ms : real,
                      st : {instrs : int, allocMiB : real, liveMiB : real}) : unit =
    print ("  " ^ padRight (44, name) ^
           padLeft (9, fmtReal (2, ms)) ^ " ms  " ^
           padLeft (12, Int.toString (#instrs st)) ^ " instrs  " ^
           padLeft (7, fmtReal (2, #allocMiB st)) ^ " MiB alloc  " ^
           padLeft (6, fmtReal (2, #liveMiB st)) ^ " MiB live\n")

  fun makePseudoRandomBytes (n : int, seed : Word32.word) : Word8Vector.vector =
    let
      val st = ref seed
      val mul : Word32.word = 0w1664525
      val add : Word32.word = 0w1013904223
    in
      Word8Vector.tabulate (n, fn _ =>
        let
          val s = Word32.+ (Word32.* (!st, mul), add)
          val () = st := s
        in
          Word8.fromLarge (Word32.toLarge (Word32.>> (s, 0w24)))
        end)
    end

  fun makeDnaStr (len : int, seed : Word32.word) : string =
    let
      val st = ref seed
      val mul : Word32.word = 0w1664525
      val add : Word32.word = 0w1013904223
      val bases = "ACGT"
    in
      CharVector.tabulate (len, fn _ =>
        let
          val s = Word32.+ (Word32.* (!st, mul), add)
          val () = st := s
          val idx = Word32.toInt (Word32.andb (Word32.>> (s, 0w16), 0w3))
        in
          String.sub (bases, idx)
        end)
    end

  fun makeDnaSeq (len : int, seed : Word32.word) : BioSeq.seq =
    BioSeq.fromString BioSeq.Dna (makeDnaStr (len, seed))

  fun mutateDnaStr (s : string, seed : Word32.word, mutRatePct : int) : string =
    let
      val st = ref seed
      val mul : Word32.word = 0w1664525
      val add : Word32.word = 0w1013904223
      val bases = "ACGT"
    in
      CharVector.tabulate (String.size s, fn i =>
        let
          val cur = String.sub (s, i)
          val s1 = Word32.+ (Word32.* (!st, mul), add)
          val () = st := s1
          val r = Word32.toInt (Word32.andb (Word32.>> (s1, 0w16), 0w127))
        in
          if r < mutRatePct then
            let
              val shift = (Word32.toInt (Word32.andb (Word32.>> (s1, 0w24), 0w3)) mod 3) + 1
              val baseIdx =
                case cur of
                  #"A" => 0 | #"C" => 1 | #"G" => 2 | _ => 3
            in
              String.sub (bases, (baseIdx + shift) mod 4)
            end
          else cur
        end)
    end

  (* ---- W1: BGZF compress + decompress + .gzi seek throughput ---- *)

  fun runW1Bgzf (nBytes : int, nSeeks : int, verbose : bool) : unit =
    let
      (* Mix compressible runs and pseudo-random bytes to produce multi-block BGZF *)
      val raw =
        Word8Vector.tabulate (nBytes, fn i =>
          if i mod 4 < 2 then Word8.fromInt (65 + (i mod 4))
          else Word8.fromInt (Word8.toInt (Word8Vector.sub (makePseudoRandomBytes (64, 0w17), i mod 64))))
      val () = Runtime.collect ()

      val ((bgzfBytes, gzi), msComp, stComp) =
        measureWithStats (fn () =>
          let
            val (sink, getBytes) = ByteSink.toBytes ()
            val w = BioBgzf.openWriter {level = Deflate.Fast, buildGzi = true} sink
            val chunk = 32768
            fun loop off =
              if off >= nBytes then ()
              else
                let
                  val len = Int.min (chunk, nBytes - off)
                  val sl = Word8VectorSlice.slice (raw, off, SOME len)
                in
                  BioBgzf.writeSlice (w, sl);
                  loop (off + len)
                end
            val () = loop 0
            val gziOpt = BioBgzf.finishWriter w
            val idx = case gziOpt of SOME g => g | NONE => raise Fail "W1: expected gzi"
          in
            (getBytes (), idx)
          end)

      val (decomp, msDecomp, stDecomp) =
        measureWithStats (fn () => BioBgzf.decompress BioLimits.defaultLimits bgzfBytes)
      val () =
        if Word8Vector.length decomp = nBytes then ()
        else raise Fail "W1: decompressed length mismatch"

      val maxOff = Int.max (1, nBytes - 16)
      val (seekBytesRead, msSeek, stSeek) =
        measureWithStats (fn () =>
          let
            val r = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes bgzfBytes)
            fun loop (i, acc) =
              if i >= nSeeks then (BioBgzf.closeReader r; acc)
              else
                let
                  val uoff = IntInf.fromInt ((i * 7919) mod maxOff)
                  val vo = BioBgzf.uncompressedToVoffset (gzi, uoff)
                  val () = BioBgzf.seekVoffset (r, vo)
                  val bv = BioBgzf.readExact (r, 16)
                in
                  loop (i + 1, acc + Word8Vector.length bv)
                end
          in
            loop (0, 0)
          end)
      val () =
        if seekBytesRead = nSeeks * 16 then ()
        else raise Fail "W1: seek bytes mismatch"
    in
      if verbose then
        (reportStatLine ("W1 bgzf compress+gzi (" ^ Int.toString nBytes ^ " B)", msComp, stComp);
         reportStatLine ("W1 bgzf decompress (" ^ Int.toString nBytes ^ " B)", msDecomp, stDecomp);
         reportStatLine ("W1 bgzf gzi seek (" ^ Int.toString nSeeks ^ " seeks)", msSeek, stSeek))
      else ()
    end

  (* ---- W2: BAM write + read + flagstat throughput ---- *)

  fun mkBamSetup (refLen : int) : BioSam.header * BioSam.record vector =
    let
      val hdr : BioSam.header = {
        version = "1.6",
        sortOrder = BioSam.SortCoordinate,
        groupOrder = NONE,
        refSeqs = Vector.fromList [
          {name = "chr1", length = Int64.fromInt refLen, md5 = NONE, uri = NONE, extra = []}
        ],
        readGroups = [{id = "rg1", tags = [("SM", "bench")]}],
        programs = [{id = "bench", tags = [("PN", "bio-bench")]}],
        comments = []
      }
      val readLen = 50
      val qstr = BioSeq.qualFromString BioSeq.Phred33 (CharVector.tabulate (readLen, fn _ => #"I"))
      val cigar = [BioSam.Match readLen]
      val templates =
        Vector.tabulate (16, fn i =>
          let
            val seq = makeDnaSeq (readLen, Word32.fromInt (100 + i))
            val pos0 = BioCoord.posFromZero (Int64.fromInt (i * 50))
            val flag =
              if i mod 2 = 0 then
                Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagProperPair, BioSam.flagRead1))
              else
                Word16.orb (BioSam.flagPaired, Word16.orb (BioSam.flagProperPair,
                  Word16.orb (BioSam.flagReverse, BioSam.flagRead2)))
          in
            {qname = "r_" ^ Int.toString i,
             flag = flag,
             refId = SOME 0,
             pos = SOME pos0,
             mapq = SOME 60,
             cigar = cigar,
             mateRefId = SOME 0,
             matePos = SOME pos0,
             tlen = Int64.fromInt 150,
             seq = SOME seq,
             qual = SOME qstr,
             aux = [("NM", BioSam.AuxInt (Int64.fromInt 0)), ("RG", BioSam.AuxString "rg1")]}
          end)
    in
      (hdr, templates)
    end

  fun runW2Bam (nRecs : int, verbose : bool) : unit =
    let
      val (hdr, templates) = mkBamSetup 1000000
      val nTmpl = Vector.length templates
      val () = Runtime.collect ()

      val (bamBytes, msWrite, stWrite) =
        measureWithStats (fn () =>
          let
            val (sink, getBytes) = ByteSink.toBytes ()
            val w = BioBam.openWriter {level = Deflate.Fast, index = BioBam.WriteIndexNone} (hdr, sink)
            fun loop i =
              if i >= nRecs then ()
              else (BioBam.writeRecord (w, Vector.sub (templates, i mod nTmpl)); loop (i + 1))
            val () = loop 0
            val _ = BioBam.finishWriter w
          in
            getBytes ()
          end)

      val (fs, msRead, stRead) =
        measureWithStats (fn () =>
          let
            val r = BioBam.openReader BioBam.defaultReadConfig (ByteSource.fromBytes bamBytes)
            val s = BioBam.computeFlagstat r
            val () = BioBam.closeReader r
          in
            s
          end)
      val () =
        if #total fs = IntInf.fromInt nRecs andalso #mapped fs = IntInf.fromInt nRecs then ()
        else raise Fail "W2: BAM flagstat count mismatch"
    in
      if verbose then
        (reportStatLine ("W2 bam write (" ^ Int.toString nRecs ^ " recs)", msWrite, stWrite);
         reportStatLine ("W2 bam read+flagstat (" ^ Int.toString nRecs ^ " recs)", msRead, stRead))
      else ()
    end

  (* ---- W3: CRAM 3.0 & CRAM 3.1 (ProfileNormal) write + read throughput ---- *)

  fun runW3Cram (nRecs : int, verbose : bool) : unit =
    let
      val refLen = 2000
      val refStr = makeDnaStr (refLen, 0w777)
      val refSeq = BioSeq.fromString BioSeq.Dna refStr
      val faText = ">chr1\n" ^ refStr ^ "\n"
      val faBytes = Byte.stringToBytes faText
      val faIdx = BioFasta.buildIndex BioLimits.defaultLimits (ByteSource.fromBytes faBytes)
      val fasta = BioFasta.openIndexed BioFasta.defaultReadConfig {
        source = ByteSource.fromBytes faBytes,
        fai = #fai faIdx,
        gzi = #gzi faIdx
      }
      val md5 = BioFasta.seqMd5 refSeq
      val hdr : BioSam.header = {
        version = "1.6",
        sortOrder = BioSam.SortCoordinate,
        groupOrder = NONE,
        refSeqs = Vector.fromList [
          {name = "chr1", length = Int64.fromInt refLen, md5 = SOME md5, uri = NONE, extra = []}
        ],
        readGroups = [{id = "rg1", tags = [("SM", "bench")]}],
        programs = [{id = "bench", tags = [("PN", "bio-bench")]}],
        comments = []
      }
      val readLen = 50
      val qstr = BioSeq.qualFromString BioSeq.Phred33 (CharVector.tabulate (readLen, fn _ => #"I"))
      val templates =
        Vector.tabulate (32, fn i =>
          let
            val p0 = (i * 40) mod (refLen - readLen)
            val subRef = String.substring (refStr, p0, readLen)
            val readSeq = BioSeq.fromString BioSeq.Dna (mutateDnaStr (subRef, Word32.fromInt (500 + i), 3))
          in
            {qname = "cram_r_" ^ Int.toString i,
             flag = 0w0,
             refId = SOME 0,
             pos = SOME (BioCoord.posFromZero (Int64.fromInt p0)),
             mapq = SOME 60,
             cigar = [BioSam.Match readLen],
             mateRefId = NONE,
             matePos = NONE,
             tlen = Int64.fromInt 0,
             seq = SOME readSeq,
             qual = SOME qstr,
             aux = [("RG", BioSam.AuxString "rg1")]}
          end)
      val nTmpl = Vector.length templates
      val refSrc = BioCram.IndexedFasta fasta
      val rCfg = BioCram.defaultReadConfig refSrc

      fun runVersion (ver : BioCram.version, tag : string) : unit =
        let
          val wCfg : BioCram.write_config = {
            version = ver,
            profile = BioCram.ProfileNormal,
            reference = refSrc,
            embedReference = false,
            recordsPerSlice = 2000,
            slicesPerContainer = 1,
            buildCrai = false
          }
          val () = Runtime.collect ()
          val (cramBytes, msW, stW) =
            measureWithStats (fn () =>
              let
                val (sink, getBytes) = ByteSink.toBytes ()
                val w = BioCram.openWriter wCfg (hdr, sink)
                fun loop i =
                  if i >= nRecs then ()
                  else (BioCram.writeRecord (w, Vector.sub (templates, i mod nTmpl)); loop (i + 1))
                val () = loop 0
                val _ = BioCram.finishWriter w
              in
                getBytes ()
              end)
          val (cnt, msR, stR) =
            measureWithStats (fn () =>
              let
                val r = BioCram.openReader rCfg (ByteSource.fromBytes cramBytes)
                fun loop acc =
                  case BioCram.nextRecord r of
                    NONE => (BioCram.closeReader r; acc)
                  | SOME _ => loop (acc + 1)
              in
                loop 0
              end)
          val () =
            if cnt = nRecs then ()
            else raise Fail ("W3 " ^ tag ^ ": decoded record count mismatch")
        in
          if verbose then
            (reportStatLine ("W3 " ^ tag ^ " write (" ^ Int.toString nRecs ^ " recs)", msW, stW);
             reportStatLine ("W3 " ^ tag ^ " read (" ^ Int.toString nRecs ^ " recs)", msR, stR))
          else ()
        end
    in
      runVersion (BioCram.Cram3_0, "cram3.0");
      runVersion (BioCram.Cram3_1, "cram3.1");
      BioFasta.closeIndexed fasta
    end

  (* ---- W4: Myers bit-parallel edit distance + Wavefront (WFA) alignment ---- *)

  fun runW4Align (len : int, nPairs : int, verbose : bool) : unit =
    let
      val pairs =
        Vector.tabulate (nPairs, fn i =>
          let
            val s1 = makeDnaStr (len, Word32.fromInt (1000 + i))
            val s2 = mutateDnaStr (s1, Word32.fromInt (2000 + i), 8)
          in
            (BioSeq.fromString BioSeq.Dna s1, BioSeq.fromString BioSeq.Dna s2)
          end)
      val wfaCfg : BioAlign.align_config = {
        mode = BioAlign.Global,
        matrix = BioAlign.dnaSimple {match = 0, mismatch = ~2},
        gaps = BioAlign.AffineGap {openCost = 4, extendCost = 1},
        strategy = BioAlign.Wavefront,
        limits = BioLimits.defaultLimits
      }
      val () = Runtime.collect ()

      val (myersSum, msMyers, stMyers) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nPairs then acc
              else
                let
                  val (q, t) = Vector.sub (pairs, i)
                  val res = BioAlign.myersEditDistance {
                    mode = BioAlign.MyersGlobal,
                    maxDistance = NONE,
                    findCigar = true
                  } (q, t)
                in
                  case res of
                    SOME r => loop (i + 1, acc + #editDistance r)
                  | NONE => raise Fail "W4: myers returned NONE"
                end
          in
            loop (0, 0)
          end)

      val (wfaSum, msWfa, stWfa) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nPairs then acc
              else
                let
                  val (q, t) = Vector.sub (pairs, i)
                  val aln = BioAlign.align wfaCfg (q, t)
                in
                  loop (i + 1, acc + #score aln)
                end
          in
            loop (0, 0)
          end)
      val () =
        if myersSum >= 0 andalso wfaSum <= 0 then ()
        else raise Fail "W4: unexpected score sum"
    in
      if verbose then
        (reportStatLine ("W4 myersEditDistance (" ^ Int.toString nPairs ^ "x" ^ Int.toString len ^ "bp)", msMyers, stMyers);
         reportStatLine ("W4 Wavefront affine (" ^ Int.toString nPairs ^ "x" ^ Int.toString len ^ "bp)", msWfa, stWfa))
      else ()
    end

  (* ---- W5: SA-IS suffix array + FM-index fmCount/fmLocate throughput ---- *)

  fun runW5FmIndex (refLen : int, nQueries : int, verbose : bool) : unit =
    let
      val refStr = makeDnaStr (refLen, 0w4242)
      val refSeq = BioSeq.fromString BioSeq.Dna refStr
      val refBytes = BioSeq.toBytes refSeq
      val patLen = 15
      val maxStart = Int.max (1, refLen - patLen)
      val patterns =
        Vector.tabulate (nQueries, fn i =>
          let val p = (i * 193) mod maxStart
          in BioSeq.fromString BioSeq.Dna (String.substring (refStr, p, patLen)) end)
      val () = Runtime.collect ()

      val (sa, msSa, stSa) =
        measureWithStats (fn () => BioFmIndex.suffixArray refBytes)
      val () =
        if Vector.length sa = refLen then ()
        else raise Fail "W5: SA-IS length mismatch"

      val (fm, msBuild, stBuild) =
        measureWithStats (fn () =>
          BioFmIndex.buildFmIndex {occSampleRate = 64, saSampleRate = 32} refSeq)

      val (totalHits, msQuery, stQuery) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nQueries then acc
              else
                let
                  val pat = Vector.sub (patterns, i)
                  val c = BioFmIndex.fmCount (fm, pat)
                  val locs = BioFmIndex.fmLocate (fm, pat)
                in
                  if c <> List.length locs orelse c < 1 then
                    raise Fail "W5: fmCount/fmLocate mismatch"
                  else
                    loop (i + 1, acc + c)
                end
          in
            loop (0, 0)
          end)
      val () =
        if totalHits >= nQueries then ()
        else raise Fail "W5: expected >= 1 hit per pattern"
    in
      if verbose then
        (reportStatLine ("W5 SA-IS suffixArray (" ^ Int.toString refLen ^ " bp)", msSa, stSa);
         reportStatLine ("W5 buildFmIndex (" ^ Int.toString refLen ^ " bp)", msBuild, stBuild);
         reportStatLine ("W5 fmCount+fmLocate (" ^ Int.toString nQueries ^ " queries)", msQuery, stQuery))
      else ()
    end

  (* ---- W6: BioInterval NCList build + query throughput ---- *)

  fun runW6Interval (nIntervals : int, nQueries : int, verbose : bool) : unit =
    let
      val chroms = Vector.fromList ["chr1", "chr2", "chr3", "chr4", "chr5",
                                    "chr6", "chr7", "chr8", "chr9", "chr10"]
      val entries : int BioInterval.entry list =
        List.tabulate (nIntervals, fn i =>
          let
            val ch = Vector.sub (chroms, i mod 10)
            val s = Int64.fromInt ((i * 37) mod 5000000)
            val e = Int64.+ (s, Int64.fromInt (50 + (i mod 300)))
            val reg = BioCoord.makeRegion {
              chrom = ch,
              span = BioCoord.fromZeroHalfOpen {start = s, stop = e},
              strand = BioCoord.Unstranded
            }
          in
            {region = reg, data = i}
          end)
      val queries =
        Vector.tabulate (nQueries, fn i =>
          let
            val ch = Vector.sub (chroms, i mod 10)
            val s = Int64.fromInt ((i * 499) mod 4990000)
            val e = Int64.+ (s, Int64.fromInt 2000)
          in
            BioCoord.makeRegion {
              chrom = ch,
              span = BioCoord.fromZeroHalfOpen {start = s, stop = e},
              strand = BioCoord.Unstranded
            }
          end)
      val () = Runtime.collect ()

      val (idx, msBuild, stBuild) =
        measureWithStats (fn () => BioInterval.build entries)
      val () =
        if BioInterval.size idx = nIntervals then ()
        else raise Fail "W6: index size mismatch"

      val (hitSum, msQuery, stQuery) =
        measureWithStats (fn () =>
          let
            fun loop (i, acc) =
              if i >= nQueries then acc
              else
                let val hits = BioInterval.query {strandAware = false} (idx, Vector.sub (queries, i))
                in loop (i + 1, acc + List.length hits) end
          in
            loop (0, 0)
          end)
      val () =
        if hitSum >= 0 then ()
        else raise Fail "W6: invalid hit sum"
    in
      if verbose then
        (reportStatLine ("W6 BioInterval.build (" ^ Int.toString nIntervals ^ ")", msBuild, stBuild);
         reportStatLine ("W6 BioInterval.query (" ^ Int.toString nQueries ^ ")", msQuery, stQuery))
      else ()
    end

  (* ---- W7: BioPhyloInfer Felsenstein GTR+Gamma4+I logLikelihood + inferMl (SearchNni) ---- *)

  fun runW7Phylo (nTaxa : int, seqLen : int, maxIters : int, verbose : bool) : unit =
    let
      val baseStr = makeDnaStr (seqLen, 0w9001)
      val rows : BioMsa.row list =
        List.tabulate (nTaxa, fn i =>
          let
            val s = mutateDnaStr (baseStr, Word32.fromInt (9100 + i * 37), 5 + (i mod 6) * 2)
          in
            {id = "T" ^ Int.toString i,
             description = NONE,
             aligned = BioSeq.fromString BioSeq.Dna s}
          end)
      val msa = BioMsa.fromRows {alphabet = BioSeq.Dna, rows = rows, meta = NONE}
      val dm = BioPhyloInfer.distanceMatrix BioPhyloInfer.Jc69 msa
      val startTree = BioPhyloInfer.neighborJoining dm
      val model = BioPhyloInfer.MlGtr {
        rates = {ac = 1.0, ag = 2.5, at = 0.8, cg = 0.9, ct = 3.0, gt = 1.0},
        freqs = (0.25, 0.25, 0.25, 0.25)
      }
      val rates : BioPhyloInfer.rate_model = {
        gammaCategories = 4,
        alpha = 0.8,
        propInvariant = 0.1
      }
      val () = Runtime.collect ()

      val (ll0, msLl, stLl) =
        measureWithStats (fn () =>
          BioPhyloInfer.logLikelihood {model = model, rates = rates} (startTree, msa))
      val () =
        if Real.isFinite ll0 andalso ll0 < 0.0 then ()
        else raise Fail "W7: non-finite logLikelihood"

      val (mlRes, msMl, stMl) =
        measureWithStats (fn () =>
          BioPhyloInfer.inferMl {
            model = model,
            rates = rates,
            search = BioPhyloInfer.SearchNni,
            optimizeModel = false,
            startTree = SOME startTree,
            maxIters = maxIters,
            tol = 1.0E~3
          } msa)
      val () =
        if Real.isFinite (#logLikelihood mlRes) andalso #logLikelihood mlRes >= ll0 - 1.0E~6 then ()
        else raise Fail "W7: inferMl logLikelihood regressed"
    in
      if verbose then
        (reportStatLine ("W7 GTR+G4+I logLikelihood (" ^ Int.toString nTaxa ^ "x" ^ Int.toString seqLen ^ ")", msLl, stLl);
         reportStatLine ("W7 GTR+G4+I inferMl NNI (" ^ Int.toString nTaxa ^ "x" ^ Int.toString seqLen ^ ")", msMl, stMl))
      else ()
    end

  fun runBench () : unit =
    let
      val sStart = Runtime.stats ()
      val tStart = Time.now ()
      val () = (
        print "lib/bio deterministic -O2 benchmarks:\n";
        runW1Bgzf (1500000, 500, true);
        runW2Bam (25000, true);
        runW3Cram (5000, true);
        runW4Align (600, 150, true);
        runW5FmIndex (100000, 500, true);
        runW6Interval (50000, 10000, true);
        runW7Phylo (8, 400, 8, true)
      )
      val tEnd = Time.now ()
      val sEnd = Runtime.stats ()
      val totalMs = elapsedMicros (tStart, tEnd) / 1000.0
      val totalInstrs = #instructions sEnd - #instructions sStart
      val totalBytes = #bytes sEnd - #bytes sStart
      val totalObjs = #objects sEnd - #objects sStart
    in
      print ("PASS bio-bench: total=" ^ fmtReal (2, totalMs) ^ " ms, " ^
             Int.toString totalInstrs ^ " instructions, " ^
             Int.toString totalBytes ^ " bytes (" ^
             fmtReal (2, Real.fromInt totalBytes / 1048576.0) ^ " MiB), " ^
             Int.toString totalObjs ^ " objects, " ^
             Int.toString (#collections sEnd - #collections sStart) ^ " collections\n")
    end

  val smokeTests =
    Test.describe "bio/bench-smoke"
      [Test.it "W1-bgzf-smoke" (fn () => (runW1Bgzf (16000, 20, false); check ("ok", true))),
       Test.it "W2-bam-smoke" (fn () => (runW2Bam (100, false); check ("ok", true))),
       Test.it "W3-cram-smoke" (fn () => (runW3Cram (50, false); check ("ok", true))),
       Test.it "W4-align-smoke" (fn () => (runW4Align (120, 10, false); check ("ok", true))),
       Test.it "W5-fmindex-smoke" (fn () => (runW5FmIndex (1000, 20, false); check ("ok", true))),
       Test.it "W6-interval-smoke" (fn () => (runW6Interval (200, 50, false); check ("ok", true))),
       Test.it "W7-phylo-smoke" (fn () => (runW7Phylo (5, 60, 2, false); check ("ok", true)))]
end

structure BioBenchMain = Main (struct val name = "bio/bench" val tests = BioBench.smokeTests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    BioBench.runBench ()
  else
    BioBenchMain.main ()
