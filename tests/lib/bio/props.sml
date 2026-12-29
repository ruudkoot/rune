(* libraries: test/unit test/property random collections compress io bio bio/io *)
(* QuickCheck property suites for lib/bio. *)
structure BioPropsTests =
struct
  fun approxTol tol (a : real, b : real) : bool =
    Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun i64Of (n : int) : Int64.int = Int64.fromInt n

  (* Generators *)
  val genAcgtChar : char Gen.gen =
    Gen.elements (Vector.fromList [#"A", #"C", #"G", #"T"])

  val genIupacChar : char Gen.gen =
    Gen.elements (Vector.fromList
      [#"A", #"C", #"G", #"T", #"R", #"Y", #"S", #"W", #"K", #"M", #"B", #"D", #"H", #"V", #"N"])

  fun genDnaString (minLen : int, maxLen : int) : string Gen.gen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (minLen, maxLen)) genAcgtChar)

  fun genIupacString (minLen : int, maxLen : int) : string Gen.gen =
    Gen.map String.implode (Gen.listOf (Gen.intRange (minLen, maxLen)) genIupacChar)

  val genChrom : string Gen.gen =
    Gen.elements (Vector.fromList ["chr1", "chr2", "chr3"])

  val genStrand : BioCoord.strand Gen.gen =
    Gen.elements (Vector.fromList [BioCoord.Plus, BioCoord.Minus, BioCoord.Unstranded])

  val genSpan : BioCoord.span Gen.gen =
    Gen.map (fn (a, len) =>
      BioCoord.fromZeroHalfOpen {start = i64Of a, stop = i64Of (a + len)})
      (Gen.pair (Gen.intRange (0, 200), Gen.intRange (1, 60)))

  val genRegion : BioCoord.region Gen.gen =
    Gen.map (fn (c, (sp, st)) => BioCoord.makeRegion {chrom = c, span = sp, strand = st})
      (Gen.pair (genChrom, Gen.pair (genSpan, genStrand)))

  (* 1. BioCoord roundtrip & span algebra *)
  fun propCoordRoundtripAndAlgebra () =
    Prop.forAllGen
      (Gen.pair (genSpan, genSpan), fn _ => "span-pair")
      (fn (a, b) =>
        let
          val ocA = BioCoord.toOneClosed a
          val roundOk =
            case ocA of
              NONE => false
            | SOME oc => BioCoord.fromOneClosed oc = a
          val symOverlap =
            BioCoord.spanOverlaps (a, b) = BioCoord.spanOverlaps (b, a)
          val commIntersect =
            BioCoord.spanIntersect (a, b) = BioCoord.spanIntersect (b, a)
          val overlapConsistent =
            BioCoord.spanOverlaps (a, b) = Option.isSome (BioCoord.spanIntersect (a, b))
        in
          Prop.holds (roundOk andalso symOverlap andalso commIntersect andalso overlapConsistent)
        end)

  (* 2. BioSeq involutions *)
  fun propSeqInvolutions () =
    let
      val genQualBytes =
        Gen.map Word8Vector.fromList
          (Gen.listOf (Gen.intRange (0, 30)) (Gen.map Word8.fromInt (Gen.intRange (0, 93))))
    in
      Prop.forAllGen
        (Gen.triple (genIupacString (0, 40), genDnaString (0, 40), genQualBytes),
         fn (s1, s2, _) => "iupac=" ^ s1 ^ ", acgt=" ^ s2)
        (fn (iupacStr, acgtStr, qBytes) =>
          let
            val sIupac = BioSeq.fromString BioSeq.Dna iupacStr
            val rc2 = BioSeq.reverseComplement (BioSeq.reverseComplement sIupac)
            val rcOk = BioSeq.toString rc2 = BioSeq.toString sIupac

            val sAcgt = BioSeq.fromString BioSeq.Dna acgtStr
            val p2 = BioSeq.unpackDna2Bit (BioSeq.packDna2Bit sAcgt)
            val ok2Bit = BioSeq.toString p2 = BioSeq.toString sAcgt

            val p4 = BioSeq.unpackBam4Bit (BioSeq.packBam4Bit sIupac, BioSeq.length sIupac)
            val ok4Bit = BioSeq.toString p4 = BioSeq.toString sIupac

            val q = BioSeq.qualFromPhred qBytes
            val okQual = BioSeq.qualToPhred q = qBytes
          in
            Prop.holds (rcOk andalso ok2Bit andalso ok4Bit andalso okQual)
          end)
    end

  (* 3. BioInterval NCList query = brute-force, jaccard in [0, 1], merge idempotence *)
  fun propIntervalLaws () =
    let
      val genRegs = Gen.listOf (Gen.intRange (0, 20)) genRegion
    in
      Prop.forAllGen
        (Gen.triple (genRegs, genRegs, genRegion),
         fn (rs1, rs2, q) =>
           "n1=" ^ Int.toString (List.length rs1) ^ ", n2=" ^ Int.toString (List.length rs2))
        (fn (rs1, rs2, qReg) =>
          let
            val entries = List.map (fn r => {region = r, data = ()}) rs1
            val idx = BioInterval.build entries
            val indexedHits = List.map #region (BioInterval.query {strandAware = false} (idx, qReg))
            val bruteHits =
              List.map #region
                (BioInterval.sort
                   (List.filter (fn e => BioCoord.regionOverlaps {strandAware = false} (#region e, qReg)) entries))
            val queryOk = indexedHits = bruteHits

            val j = #jaccard (BioInterval.jaccard {strandAware = false} (rs1, rs2))
            val jStrand1 = BioInterval.jaccard {strandAware = true} (rs1, rs2)
            val jStrand2 = BioInterval.jaccard {strandAware = true} (rs2, rs1)
            val jStrandSelf = BioInterval.jaccard {strandAware = true} (rs1, rs1)
            val jacOk =
              j >= 0.0 andalso j <= 1.0 + 1.0E~12
              andalso #intersectionBases jStrand1 = #intersectionBases jStrand2
              andalso #unionBases jStrand1 = #unionBases jStrand2
              andalso #intersectionBases jStrandSelf = #unionBases jStrandSelf

            val m1 = BioInterval.merge {maxDistance = i64Of 0, strandAware = false} rs1
            val m2 = BioInterval.merge {maxDistance = i64Of 0, strandAware = false} m1
            val mergeIdem = m1 = m2
          in
            Prop.holds (queryOk andalso jacOk andalso mergeIdem)
          end)
    end

  (* 4. BioAlign Myers = ExactDp Levenshtein, Hirschberg = ExactDp, Wavefront = ExactDp, plus CIGAR score+length verification *)
  fun evalCigarScore {matrix : BioAlign.subst_matrix, gaps : BioAlign.gap_model,
                      query : BioSeq.seq, target : BioSeq.seq,
                      cigar : BioSam.cigar_op list} : int option =
    let
      val m = BioSeq.length query
      val n = BioSeq.length target
      fun gapPenalty (len : int) : int =
        case gaps of
          BioAlign.LinearGap ext => len * ext
        | BioAlign.AffineGap {openCost, extendCost} => openCost + len * extendCost
        | BioAlign.DualAffineGap {open1, extend1, open2, extend2} =>
            Int.min (open1 + len * extend1, open2 + len * extend2)
      fun walk ([], qi, ti, score) =
            if qi = m andalso ti = n then SOME score else NONE
        | walk (opVal :: rest, qi, ti, score) =
            case opVal of
              BioSam.Match k => walkMatch (k, rest, qi, ti, score)
            | BioSam.SeqMatch k => walkMatch (k, rest, qi, ti, score)
            | BioSam.SeqDiff k => walkMatch (k, rest, qi, ti, score)
            | BioSam.Ins k =>
                if k <= 0 orelse qi + k > m then NONE
                else walk (rest, qi + k, ti, score - gapPenalty k)
            | BioSam.Del k =>
                if k <= 0 orelse ti + k > n then NONE
                else walk (rest, qi, ti + k, score - gapPenalty k)
            | _ => NONE
      and walkMatch (0, rest, qi, ti, score) = walk (rest, qi, ti, score)
        | walkMatch (k, rest, qi, ti, score) =
            if k < 0 orelse qi >= m orelse ti >= n then NONE
            else
              let val sc = BioAlign.substScore (matrix, BioSeq.sub (query, qi), BioSeq.sub (target, ti)) in
                walkMatch (k - 1, rest, qi + 1, ti + 1, score + sc)
              end
    in
      walk (cigar, 0, 0, 0)
    end

  fun propAlignLaws () =
    let
      val editMat = BioAlign.dnaSimple {match = 0, mismatch = ~1}
      val linGap = BioAlign.LinearGap 1
      val gotohGap = BioAlign.AffineGap {openCost = 2, extendCost = 1}
    in
      Prop.forAllGen
        (Gen.pair (genDnaString (1, 18), genDnaString (1, 22)),
         fn (q, t) => q ^ " vs " ^ t)
        (fn (qStr, tStr) =>
          let
            val q = BioSeq.fromString BioSeq.Dna qStr
            val t = BioSeq.fromString BioSeq.Dna tStr
            val dpLin = BioAlign.align {
              mode = BioAlign.Global, matrix = editMat,
              gaps = linGap, strategy = BioAlign.ExactDp,
              limits = BioLimits.defaultLimits
            } (q, t)
            val hirLin = BioAlign.align {
              mode = BioAlign.Global, matrix = editMat,
              gaps = linGap, strategy = BioAlign.Hirschberg,
              limits = BioLimits.defaultLimits
            } (q, t)
            val myers = valOf (BioAlign.myersEditDistance {
              mode = BioAlign.MyersGlobal, maxDistance = NONE, findCigar = false
            } (q, t))

            val dpGotoh = BioAlign.align {
              mode = BioAlign.Global, matrix = editMat,
              gaps = gotohGap, strategy = BioAlign.ExactDp,
              limits = BioLimits.defaultLimits
            } (q, t)
            val hirGotoh = BioAlign.align {
              mode = BioAlign.Global, matrix = editMat,
              gaps = gotohGap, strategy = BioAlign.Hirschberg,
              limits = BioLimits.defaultLimits
            } (q, t)
            val wfaGotoh = BioAlign.align {
              mode = BioAlign.Global, matrix = editMat,
              gaps = gotohGap, strategy = BioAlign.Wavefront,
              limits = BioLimits.defaultLimits
            } (q, t)
            val hoxGap = BioAlign.AffineGap {openCost = 400, extendCost = 30}
            val dpHox = BioAlign.align {
              mode = BioAlign.Global, matrix = BioAlign.hoxd70,
              gaps = hoxGap, strategy = BioAlign.ExactDp,
              limits = BioLimits.defaultLimits
            } (q, t)
            val wfaHox = BioAlign.align {
              mode = BioAlign.Global, matrix = BioAlign.hoxd70,
              gaps = hoxGap, strategy = BioAlign.Wavefront,
              limits = BioLimits.defaultLimits
            } (q, t)
          in
            Prop.holds
              (#editDistance myers = ~(#score dpLin)
               andalso #score hirLin = #score dpLin
               andalso evalCigarScore {matrix = editMat, gaps = linGap, query = q, target = t, cigar = #cigar dpLin} = SOME (#score dpLin)
               andalso evalCigarScore {matrix = editMat, gaps = linGap, query = q, target = t, cigar = #cigar hirLin} = SOME (#score hirLin)
               andalso #score hirGotoh = #score dpGotoh
               andalso #score wfaGotoh = #score dpGotoh
               andalso #score wfaHox = #score dpHox
               andalso evalCigarScore {matrix = editMat, gaps = gotohGap, query = q, target = t, cigar = #cigar dpGotoh} = SOME (#score dpGotoh)
               andalso evalCigarScore {matrix = editMat, gaps = gotohGap, query = q, target = t, cigar = #cigar hirGotoh} = SOME (#score hirGotoh)
               andalso evalCigarScore {matrix = editMat, gaps = gotohGap, query = q, target = t, cigar = #cigar wfaGotoh} = SOME (#score wfaGotoh)
               andalso evalCigarScore {matrix = BioAlign.hoxd70, gaps = hoxGap, query = q, target = t, cigar = #cigar wfaHox} = SOME (#score wfaHox))
          end)
    end

  (* 5. BioFmIndex BWT inversion & fmLocate = naive substring search *)
  fun propFmIndexLaws () =
    Prop.forAllGen
      (Gen.pair (genDnaString (1, 35), genDnaString (1, 6)),
       fn (txt, pat) => "txt=" ^ txt ^ ", pat=" ^ pat)
      (fn (txtStr, patStr) =>
        let
          val txtBytes = Byte.stringToBytes txtStr
          val bwtRes = BioFmIndex.bwt txtBytes
          val invOk = BioFmIndex.invertBwt bwtRes = txtBytes

          val seq = BioSeq.fromString BioSeq.Dna txtStr
          val pat = BioSeq.fromString BioSeq.Dna patStr
          val fm = BioFmIndex.buildFmIndex {occSampleRate = 4, saSampleRate = 4} seq
          val fmLocs = BioFmIndex.fmLocate (fm, pat)

          val n = String.size txtStr
          val m = String.size patStr
          fun naiveFind (i, acc) =
            if i + m > n then List.rev acc
            else if String.substring (txtStr, i, m) = patStr then naiveFind (i + 1, i :: acc)
            else naiveFind (i + 1, acc)
          val naiveLocs = naiveFind (0, [])

          fun sortInts xs =
            let
              val arr = Array.fromList xs
              val () = if Array.length arr > 1 then ArraySort.sort Int.compare arr else ()
            in
              Array.foldr (op ::) [] arr
            end
        in
          Prop.holds (invOk andalso sortInts fmLocs = naiveLocs)
        end)

  (* 6. BioPopGen hweExact in [0, 1] and mode = 1.0 (sum-to-1 invariant) *)
  fun propHweExactLaws () =
    Prop.forAllGen
      (Gen.triple (Gen.intRange (0, 10), Gen.intRange (0, 10), Gen.intRange (0, 10)),
       fn (aa, ab, bb) =>
         Int.toString aa ^ "," ^ Int.toString ab ^ "," ^ Int.toString bb)
      (fn (aa, ab, bb) =>
        let
          val p = BioPopGen.hweExact {homRef = aa, het = ab, homAlt = bb}
          val boundsOk = p >= 0.0 andalso p <= 1.0 + 1.0E~12
          val n = aa + ab + bb
          val nA = 2 * aa + ab
          val nMinor = Int.min (nA, 2 * n - nA)
          (* Over all valid het counts for fixed (n, nMinor), the mode attains sum-to-1 -> p = 1.0 *)
          val maxP =
            if n = 0 then 1.0
            else
              let
                fun loop (het, best) =
                  if het > nMinor then best
                  else
                    let
                      val homMin = (nMinor - het) div 2
                      val homMaj = n - homMin - het
                      val pK = BioPopGen.hweExact {homRef = homMaj, het = het, homAlt = homMin}
                    in
                      loop (het + 2, Real.max (best, pK))
                    end
                val startHet = nMinor mod 2
              in
                loop (startHet, 0.0)
              end
          val sumTo1Ok = approxTol 1.0E~6 (maxP, 1.0)
        in
          Prop.holds (boundsOk andalso sumTo1Ok)
        end)

  (* 7. BioPhylo rerootOutgroup / rerootMidpoint preserve RF=0 & totalBranchLength *)
  fun propPhyloRerootLaws () =
    let
      val genLen = Gen.map (fn k => Real.fromInt k / 10.0) (Gen.intRange (1, 20))
      fun genLengths () =
        Gen.pair (genLen, Gen.pair (genLen, Gen.pair (genLen, Gen.pair (genLen, Gen.pair (genLen, genLen)))))
      val genOutgroup = Gen.elements (Vector.fromList ["A", "B", "C", "D"])
    in
      Prop.forAllGen
        (Gen.pair (genLengths (), genOutgroup), fn _ => "tree-reroot")
        (fn ((l1, (l2, (l3, (l4, (l5, l6))))), outg) =>
          let
            val nwk =
              "((A:" ^ Real.toString l1 ^ ",B:" ^ Real.toString l2 ^ "):" ^ Real.toString l3 ^
              ",(C:" ^ Real.toString l4 ^ ",D:" ^ Real.toString l5 ^ "):" ^ Real.toString l6 ^ ");"
            val t = BioPhylo.parseNewick BioLimits.defaultLimits nwk
            val tOut = BioPhylo.rerootOutgroup (t, outg)
            val tMid = BioPhylo.rerootMidpoint t
            val rfOut = #rf (BioPhylo.robinsonFoulds (t, tOut))
            val rfMid = #rf (BioPhylo.robinsonFoulds (t, tMid))
            val len0 = BioPhylo.totalBranchLength t
            val lenOut = BioPhylo.totalBranchLength tOut
            val lenMid = BioPhylo.totalBranchLength tMid
          in
            Prop.holds
              (rfOut = 0 andalso rfMid = 0
               andalso approxTol 1.0E~6 (len0, lenOut)
               andalso approxTol 1.0E~6 (len0, lenMid))
          end)
    end

  (* 8. BioBgzf roundtrip + seekVoffset across random multi-block payloads *)
  fun propBgzfRoundtripAndSeek () =
    let
      val genChunk =
        Gen.map (fn (seed, sz) =>
          let
            val st = ref (Word32.fromInt (seed + 1))
          in
            Word8Vector.tabulate (sz, fn _ =>
              let
                val s = Word32.+ (Word32.* (!st, 0w1664525), 0w1013904223)
                val () = st := s
              in
                Word8.fromLarge (Word32.toLarge (Word32.>> (s, 0w24)))
              end)
          end)
          (Gen.pair (Gen.intRange (0, 10000), Gen.intRange (100, 30000)))
    in
      Prop.forAllGen
        (Gen.triple (genChunk, genChunk, genChunk),
         fn (c1, c2, c3) =>
           "sizes=" ^ Int.toString (Word8Vector.length c1) ^ "," ^
           Int.toString (Word8Vector.length c2) ^ "," ^
           Int.toString (Word8Vector.length c3))
        (fn (c1, c2, c3) =>
          let
            val (sink, getBytes) = ByteSink.toBytes ()
            val w = BioBgzf.openWriter {level = Deflate.Fast, buildGzi = false} sink
            val () = BioBgzf.writeBytes (w, c1)
            val () = BioBgzf.flushBlock w
            val vo2 = BioBgzf.writerVoffset w
            val () = BioBgzf.writeBytes (w, c2)
            val () = BioBgzf.flushBlock w
            val vo3 = BioBgzf.writerVoffset w
            val () = BioBgzf.writeBytes (w, c3)
            val _ = BioBgzf.finishWriter w
            val bgBytes = getBytes ()

            val allExpected = Word8Vector.concat [c1, c2, c3]
            val decomp = BioBgzf.decompress BioLimits.defaultLimits bgBytes

            val r = BioBgzf.openReader BioLimits.defaultLimits (ByteSource.fromBytes bgBytes)
            val () = BioBgzf.seekVoffset (r, vo2)
            val got2 = BioBgzf.readExact (r, Word8Vector.length c2)
            val () = BioBgzf.seekVoffset (r, vo3)
            val got3 = BioBgzf.readExact (r, Word8Vector.length c3)
            val () = BioBgzf.closeReader r
          in
            Prop.holds (decomp = allExpected andalso got2 = c2 andalso got3 = c3)
          end)
    end

  val tests =
    Test.describe "bio/props"
      [Test.property "BioCoord-roundtrip-and-span-algebra" propCoordRoundtripAndAlgebra,
       Test.property "BioSeq-involutions-and-packings" propSeqInvolutions,
       Test.property "BioInterval-NCList-and-set-algebra" propIntervalLaws,
       Test.property "BioAlign-myers-hirschberg-wavefront-match-ExactDp" propAlignLaws,
       Test.property "BioFmIndex-bwt-invert-and-fmLocate-vs-naive" propFmIndexLaws,
       Test.property "BioPopGen-hweExact-bounds-and-sum-to-1" propHweExactLaws,
       Test.property "BioPhylo-reroot-preserves-rf0-and-length" propPhyloRerootLaws,
       Test.property "BioBgzf-multi-block-roundtrip-and-seekVoffset" propBgzfRoundtripAndSeek]
end

structure BioPropsMain = Main (struct val name = "bio/props" val tests = BioPropsTests.tests end)
val () = BioPropsMain.main ()
