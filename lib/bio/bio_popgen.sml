(* Population genetics and GWAS statistical analytics over BioVcf / BioBcf
   genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg
   Equilibrium (HWE) test, nucleotide diversity (pi), Watterson's theta_W,
   Tajima's D, Weir-Cockerham and Hudson F_ST, linkage disequilibrium
   (r^2, D'), sliding-window scans, and single-marker GWAS association tests. *)

(* Implements: BIO_POPGEN *)
structure BioPopGen :> BIO_POPGEN =
struct
  (* ---- Shared Variant Data Model Types ---- *)

  datatype field_number =
      NumFixed of int
    | NumAllele
    | NumRefAllele
    | NumGenotype
    | NumUnknown

  datatype field_type =
      TypeInteger
    | TypeFloat
    | TypeFlag
    | TypeCharacter
    | TypeString

  type field_meta = {
    id : string,
    number : field_number,
    fieldType : field_type,
    description : string,
    extra : (string * string) list
  }

  type simple_meta = {
    id : string,
    description : string,
    extra : (string * string) list
  }

  type contig_meta = {
    id : string,
    length : Int64.int option,
    extra : (string * string) list
  }

  type vcf_header = {
    fileFormat : string,
    contigs : contig_meta vector,
    filters : simple_meta list,
    infos : field_meta list,
    formats : field_meta list,
    alts : simple_meta list,
    otherMeta : (string * string) list,
    samples : string vector
  }

  datatype alt_allele =
      AltBases of string
    | AltSymbolic of string
    | AltBreakend of string
    | AltSpanningDel
    | AltNonRef

  type gt_allele = {
    allele : int option,
    phased : bool
  }

  type genotype = gt_allele list

  datatype field_value =
      ValFlag
    | ValInts of int option list
    | ValFloats of real option list
    | ValChars of char option list
    | ValStrings of string option list
    | ValGenotype of genotype

  type variant_record = {
    chrom : string,
    pos : BioCoord.pos,
    ids : string list,
    refAllele : string,
    altAlleles : alt_allele list,
    qual : real option,
    filters : string list,
    info : (string * field_value) list,
    formatKeys : string list,
    samples : (string * field_value) list vector
  }

  (* ---- Types ---- *)

  type site_stats = {
    chrom : string,
    pos : BioCoord.pos,
    calledChromosomes : int,
    calledSamples : int,
    alleleCounts : int vector,
    alleleFreqs : real vector,
    maf : real,
    observedHet : real,
    expectedHet : real,
    hwePValue : real option
  }

  type diversity_stats = {
    region : BioCoord.region,
    segregatingSites : int,
    sampleChromosomes : int,
    pi : real,
    piPerSite : real,
    wattersonTheta : real,
    tajimasD : real option
  }

  type fst_result = {
    weirCockerham : real,
    hudson : real,
    sitesUsed : int
  }

  type ld_result = {
    d : real,
    dPrime : real,
    rSquared : real,
    nGametes : int
  }

  type gwas_hit = {
    chrom : string,
    pos : BioCoord.pos,
    id : string option,
    beta : real,
    se : real,
    stat : real,
    pValue : real,
    negLog10P : real,
    maf : real,
    nSamples : int
  }

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | StatsError.Error {code = StatsError.InvalidDistribution, message} =>
        failBio (BioError.InvalidArgument, "DIST_DOMAIN_ERROR", message)
    | StatsError.Error {message, ...} =>
        failBio (BioError.InvalidArgument, "STATS_ERROR", message)
    | Overflow => failBio (BioError.Coordinate, "NUMERIC_OVERFLOW", "integer overflow in popgen calculation")
    | Subscript => failBio (BioError.Format, "POPGEN_BOUNDS", "index out of bounds in popgen calculation")
    | Size => failBio (BioError.LimitExceeded, "SIZE_LIMIT", "allocation size exceeded in popgen")
    | _ => failBio (BioError.InvalidArgument, "POPGEN_ERROR", exnMessage exn)

  val ln10 : real = Math.ln 10.0

  (* ---- Exact Hardy-Weinberg Equilibrium (Wigginton, Cutler & Abecasis 2005) ---- *)

  fun hweExact {homRef : int, het : int, homAlt : int} : real =
    let
      val () =
        if homRef < 0 orelse het < 0 orelse homAlt < 0 then
          failBio (BioError.InvalidArgument, "NEGATIVE_GENOTYPE_COUNT",
                   "HWE genotype counts must be non-negative")
        else ()
      val nTotal = homRef + het + homAlt
    in
      if nTotal = 0 then 1.0
      else
        let
          val nHomRare = Int.min (homRef, homAlt)
          val rareCopies = 2 * nHomRare + het
        in
          if rareCopies = 0 then 1.0
          else
            let
              val twoNInf = IntInf.fromInt 2 * IntInf.fromInt nTotal
              val rareInf = IntInf.fromInt rareCopies
              val midRaw = IntInf.toInt (IntInf.div (rareInf * (twoNInf - rareInf), twoNInf))
              val mid =
                if (rareCopies mod 2) <> (midRaw mod 2) then midRaw + 1
                else midRaw
              val midHomr = (rareCopies - mid) div 2
              val midHomc = nTotal - mid - midHomr
              fun stepDownProb (k : int, homr : int, homc : int, p : real) : real =
                let
                  val kf = Real.fromInt k
                  val hr = Real.fromInt (homr + 1)
                  val hc = Real.fromInt (homc + 1)
                in
                  p * kf * (kf - 1.0) / (4.0 * hr * hc)
                end
              fun stepUpProb (k : int, homr : int, homc : int, p : real) : real =
                let
                  val kf = Real.fromInt k
                  val hr = Real.fromInt homr
                  val hc = Real.fromInt homc
                in
                  p * 4.0 * hr * hc / ((kf + 2.0) * (kf + 1.0))
                end
              fun findPObs () : real =
                if het = mid then 1.0
                else if het < mid then
                  let
                    fun goDown (k : int, homr : int, homc : int, p : real) : real =
                      if k <= het orelse p <= 0.0 then p
                      else goDown (k - 2, homr + 1, homc + 1, stepDownProb (k, homr, homc, p))
                  in
                    goDown (mid, midHomr, midHomc, 1.0)
                  end
                else
                  let
                    fun goUp (k : int, homr : int, homc : int, p : real) : real =
                      if k >= het orelse p <= 0.0 then p
                      else goUp (k + 2, homr - 1, homc - 1, stepUpProb (k, homr, homc, p))
                  in
                    goUp (mid, midHomr, midHomc, 1.0)
                  end
              val pObs = findPObs ()
              val thresh = pObs * (1.0 + 1.0e~12)
              fun sumDown (k : int, homr : int, homc : int, p : real,
                           tot : real, tail : real) : real * real =
                if k <= 1 orelse p <= 0.0 then (tot, tail)
                else
                  let
                    val p' = stepDownProb (k, homr, homc, p)
                    val k' = k - 2
                  in
                    if p' <= 0.0 then (tot, tail)
                    else
                      let
                        val tot' = tot + p'
                        val tail' = if k' = het orelse p' <= thresh then tail + p' else tail
                      in
                        sumDown (k', homr + 1, homc + 1, p', tot', tail')
                      end
                  end
              fun sumUp (k : int, homr : int, homc : int, p : real,
                         tot : real, tail : real) : real * real =
                if k > rareCopies - 2 orelse p <= 0.0 then (tot, tail)
                else
                  let
                    val p' = stepUpProb (k, homr, homc, p)
                    val k' = k + 2
                  in
                    if p' <= 0.0 then (tot, tail)
                    else
                      let
                        val tot' = tot + p'
                        val tail' = if k' = het orelse p' <= thresh then tail + p' else tail
                      in
                        sumUp (k', homr - 1, homc - 1, p', tot', tail')
                      end
                  end
              val initTail = if mid = het orelse 1.0 <= thresh then 1.0 else 0.0
              val (tot1, tail1) = sumDown (mid, midHomr, midHomc, 1.0, 1.0, initTail)
              val (tot2, tail2) = sumUp (mid, midHomr, midHomc, 1.0, tot1, tail1)
              val pVal = if tot2 <= 0.0 then 1.0 else tail2 / tot2
            in
              Real.max (0.0, Real.min (1.0, pVal))
            end
        end
    end
    handle exn => wrapExn exn

  (* ---- Genotype Extraction Helpers ---- *)

  fun findAssoc ([] : (string * field_value) list, _ : string) : field_value option = NONE
    | findAssoc ((k, v) :: rest, key) = if k = key then SOME v else findAssoc (rest, key)

  fun findSampleFormat (item : variant_record, sampleIdx : int, key : string) : field_value option =
    if sampleIdx < 0 orelse sampleIdx >= Vector.length (#samples item) then NONE
    else findAssoc (Vector.sub (#samples item, sampleIdx), key)

  fun getGt (item : variant_record, sampleIdx : int) : genotype option =
    case findSampleFormat (item, sampleIdx, "GT") of
      SOME (ValGenotype gt) => SOME gt
    | _ => NONE

  fun getDiploidBiallelic (item : variant_record, sampleIdx : int) : (int * int * bool) option =
    case getGt (item, sampleIdx) of
      SOME [a1, a2] =>
        (case (#allele a1, #allele a2) of
           (SOME x, SOME y) =>
             if (x = 0 orelse x = 1) andalso (y = 0 orelse y = 1) then
               SOME (x, y, #phased a2)
             else NONE
         | _ => NONE)
    | _ => NONE

  (* ---- Site Statistics ---- *)

  fun siteStats (item : variant_record) : site_stats =
    let
      val nAlleles = 1 + List.length (#altAlleles item)
      val counts = Array.array (nAlleles, 0)
      val nSamples = Vector.length (#samples item)
      val calledChroms = ref 0
      val calledSamps = ref 0
      val diploidCalled = ref 0
      val hetObs = ref 0
      val homRefCnt = ref 0
      val hetBiallelicCnt = ref 0
      val homAltCnt = ref 0
      val allDiploid = ref true
      fun procSample i =
        if i >= nSamples then ()
        else
          (case getGt (item, i) of
             NONE => ()
           | SOME gt =>
               let
                 val ploidy = List.length gt
                 val sampleAllCalled = ref (ploidy > 0)
                 val () =
                   List.app (fn g =>
                     case #allele g of
                       NONE => sampleAllCalled := false
                     | SOME a =>
                         if a >= 0 andalso a < nAlleles then
                           (Array.update (counts, a, Array.sub (counts, a) + 1);
                            calledChroms := !calledChroms + 1)
                         else sampleAllCalled := false) gt
               in
                 if !sampleAllCalled then calledSamps := !calledSamps + 1 else ();
                 if ploidy <> 2 andalso ploidy > 0 then allDiploid := false else ();
                 case gt of
                   [a1, a2] =>
                     (case (#allele a1, #allele a2) of
                        (SOME x, SOME y) =>
                          if x >= 0 andalso x < nAlleles andalso y >= 0 andalso y < nAlleles then
                            (diploidCalled := !diploidCalled + 1;
                             if x <> y then hetObs := !hetObs + 1 else ();
                             if nAlleles = 2 then
                               if x = 0 andalso y = 0 then homRefCnt := !homRefCnt + 1
                               else if x = 1 andalso y = 1 then homAltCnt := !homAltCnt + 1
                               else hetBiallelicCnt := !hetBiallelicCnt + 1
                             else ())
                          else ()
                      | _ => ())
                 | _ => ()
               end;
           procSample (i + 1))
      val () = procSample 0
      val countVec = Vector.tabulate (nAlleles, fn k => Array.sub (counts, k))
      val cc = !calledChroms
      val freqVec =
        if cc = 0 then Vector.tabulate (nAlleles, fn _ => 0.0)
        else
          let val denom = Real.fromInt cc
          in Vector.tabulate (nAlleles, fn k => Real.fromInt (Vector.sub (countVec, k)) / denom) end
      val maf =
        if nAlleles <= 1 orelse cc = 0 then 0.0
        else if nAlleles = 2 then Real.min (Vector.sub (freqVec, 0), Vector.sub (freqVec, 1))
        else
          let
            val sorted = VectorSort.sort (fn (a, b) => Real.compare (b, a)) freqVec
          in
            Vector.sub (sorted, 1)
          end
      val obsHet =
        if !diploidCalled = 0 then 0.0
        else Real.fromInt (!hetObs) / Real.fromInt (!diploidCalled)
      val expHet =
        if cc = 0 then 0.0
        else
          let
            val sumSq = Vector.foldl (fn (f, acc) => acc + f * f) 0.0 freqVec
          in
            Real.max (0.0, 1.0 - sumSq)
          end
      val hweP =
        if nAlleles = 2 andalso !allDiploid andalso
           (!homRefCnt + !hetBiallelicCnt + !homAltCnt) > 0
        then SOME (hweExact {
          homRef = !homRefCnt,
          het = !hetBiallelicCnt,
          homAlt = !homAltCnt
        })
        else NONE
    in
      {
        chrom = #chrom item,
        pos = #pos item,
        calledChromosomes = cc,
        calledSamples = !calledSamps,
        alleleCounts = countVec,
        alleleFreqs = freqVec,
        maf = maf,
        observedHet = obsHet,
        expectedHet = expHet,
        hwePValue = hweP
      }
    end
    handle exn => wrapExn exn

  (* ---- Nucleotide Diversity (pi), Watterson's theta_W, Tajima's D ---- *)

  type site_div_info = {
    pos0 : Int64.int,
    calledChroms : int,
    segregating : bool,
    piSite : real
  }

  fun computeSiteDivInfo (item : variant_record) : site_div_info =
    let
      val nAlleles = 1 + List.length (#altAlleles item)
      val counts = Array.array (nAlleles, 0)
      val nSamples = Vector.length (#samples item)
      val cc = ref 0
      fun scan i =
        if i >= nSamples then ()
        else
          (case getGt (item, i) of
             NONE => ()
           | SOME gt =>
               List.app (fn g =>
                 case #allele g of
                   SOME a =>
                     if a >= 0 andalso a < nAlleles then
                       (Array.update (counts, a, Array.sub (counts, a) + 1);
                        cc := !cc + 1)
                     else ()
                 | NONE => ()) gt;
           scan (i + 1))
      val () = scan 0
      val n = !cc
      fun countNonZeroAndSumSq (k : int, nz : int, sq : real) : int * real =
        if k >= nAlleles then (nz, sq)
        else
          let val c = Array.sub (counts, k)
          in
            if c > 0 then
              let val cf = Real.fromInt c
              in countNonZeroAndSumSq (k + 1, nz + 1, sq + cf * cf) end
            else countNonZeroAndSumSq (k + 1, nz, sq)
          end
      val (nonZeroAlleles, sumSq) = countNonZeroAndSumSq (0, 0, 0.0)
      val seg = nonZeroAlleles >= 2
      val piSite =
        if n < 2 orelse not seg then 0.0
        else
          let val nf = Real.fromInt n
          in Real.max (0.0, (nf * nf - sumSq) / (nf * (nf - 1.0))) end
    in
      {
        pos0 = BioCoord.posToZero (#pos item),
        calledChroms = n,
        segregating = seg,
        piSite = piSite
      }
    end

  fun tajimaConstants (n : int) : real * real * real * real =
    let
      fun sumHarm (i : int, a1 : real, a2 : real) : real * real =
        if i >= n then (a1, a2)
        else
          let val fi = Real.fromInt i
          in sumHarm (i + 1, a1 + 1.0 / fi, a2 + 1.0 / (fi * fi)) end
      val (a1, a2) = sumHarm (1, 0.0, 0.0)
      val nf = Real.fromInt n
      val b1 = (nf + 1.0) / (3.0 * (nf - 1.0))
      val b2 = 2.0 * (nf * nf + nf + 3.0) / (9.0 * nf * (nf - 1.0))
      val c1 = b1 - 1.0 / a1
      val c2 = b2 - (nf + 2.0) / (a1 * nf) + a2 / (a1 * a1)
      val e1 = c1 / a1
      val e2 = c2 / (a1 * a1 + a2)
    in
      (a1, a2, e1, e2)
    end

  fun summarizeWindowDiv (reg : BioCoord.region, infos : site_div_info list) : diversity_stats =
    let
      val winLen = BioCoord.regionLength reg
      val segCount = ref 0
      val piSum = ref 0.0
      val segChromSum = ref 0
      val maxChromAny = ref 0
      val () =
        List.app (fn info =>
          (if #calledChroms info > !maxChromAny then maxChromAny := #calledChroms info else ();
           if #segregating info then
             (segCount := !segCount + 1;
              piSum := !piSum + #piSite info;
              segChromSum := !segChromSum + #calledChroms info)
           else ())) infos
      val s = !segCount
      val nChr =
        if s > 0 then Real.round (Real.fromInt (!segChromSum) / Real.fromInt s)
        else !maxChromAny
      val piVal = !piSum
      val piPerSite =
        if Int64.<= (winLen, Int64.fromInt 0) then 0.0
        else piVal / Real.fromLargeInt (Int64.toLarge winLen)
      val (thetaW, tajD) =
        if nChr < 2 then (0.0, NONE)
        else
          let
            val (a1, _, e1, e2) = tajimaConstants nChr
            val sf = Real.fromInt s
            val tw = sf / a1
            val dOpt =
              if s < 1 orelse nChr < 4 then NONE
              else
                let
                  val var = e1 * sf + e2 * sf * (sf - 1.0)
                in
                  if var <= 0.0 then NONE
                  else SOME ((piVal - tw) / Math.sqrt var)
                end
          in
            (tw, dOpt)
          end
    in
      {
        region = reg,
        segregatingSites = s,
        sampleChromosomes = nChr,
        pi = piVal,
        piPerSite = piPerSite,
        wattersonTheta = thetaW,
        tajimasD = tajD
      }
    end

  fun diversity {region : BioCoord.region, records : variant_record list} : diversity_stats =
    let
      val chrom = BioCoord.regionChrom region
      val {start = regStart, stop = regStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan region)
      val inReg =
        List.filter (fn item =>
          #chrom item = chrom andalso
          let val p0 = BioCoord.posToZero (#pos item)
          in Int64.>= (p0, regStart) andalso Int64.< (p0, regStop) end) records
      val infos = List.map computeSiteDivInfo inReg
    in
      summarizeWindowDiv (region, infos)
    end
    handle exn => wrapExn exn

  fun slidingWindowDiversity {windowSize : Int64.int, stepSize : Int64.int, chromSizes : BioInterval.genome_sizes}
                             (records : variant_record list) : diversity_stats list =
    let
      val windows = BioInterval.tile {windowSize = windowSize, stepSize = stepSize} chromSizes
      val byChromLists =
        List.foldl (fn (item, m) =>
          let
            val c = #chrom item
            val info = computeSiteDivInfo item
            val prev = case StringMap.find (m, c) of SOME xs => xs | NONE => []
          in
            StringMap.insert (m, c, info :: prev)
          end) StringMap.empty records
      val byChromSorted =
        StringMap.map (fn xs =>
          VectorSort.sort (fn (a, b) => Int64.compare (#pos0 a, #pos0 b)) (Vector.fromList xs))
          byChromLists
      fun lowerBoundIdx (vec : site_div_info vector, target : Int64.int) : int =
        let
          fun bs (lo : int, hi : int) : int =
            if lo >= hi then lo
            else
              let
                val mid = lo + (hi - lo) div 2
                val p = #pos0 (Vector.sub (vec, mid))
              in
                if Int64.< (p, target) then bs (mid + 1, hi)
                else bs (lo, mid)
              end
        in
          bs (0, Vector.length vec)
        end
      fun evalWindow (reg : BioCoord.region) : diversity_stats =
        let
          val chrom = BioCoord.regionChrom reg
          val {start = wStart, stop = wStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
        in
          case StringMap.find (byChromSorted, chrom) of
            NONE => summarizeWindowDiv (reg, [])
          | SOME vec =>
              let
                val lo = lowerBoundIdx (vec, wStart)
                val hi = lowerBoundIdx (vec, wStop)
                fun collect (i : int, acc : site_div_info list) : site_div_info list =
                  if i >= hi then List.rev acc
                  else collect (i + 1, Vector.sub (vec, i) :: acc)
              in
                summarizeWindowDiv (reg, collect (lo, []))
              end
        end
    in
      List.map evalWindow windows
    end
    handle exn => wrapExn exn

  (* ---- Weir-Cockerham (1984) and Hudson (1992) F_ST ---- *)

  fun fst {pop1Samples : int list, pop2Samples : int list} (records : variant_record list) : fst_result =
    let
      val () =
        if null pop1Samples orelse null pop2Samples then
          failBio (BioError.InvalidArgument, "EMPTY_POPULATION",
                   "pop1Samples and pop2Samples must both be non-empty")
        else ()
      val () =
        if List.exists (fn i => i < 0) pop1Samples orelse
           List.exists (fn i => i < 0) pop2Samples
        then
          failBio (BioError.InvalidArgument, "NEGATIVE_SAMPLE_INDEX",
                   "sample indices must be >= 0")
        else ()
      val p1Vec = Vector.fromList pop1Samples
      val p2Vec = Vector.fromList pop2Samples
      val wcNum = ref 0.0
      val wcDen = ref 0.0
      val hudNum = ref 0.0
      val hudDen = ref 0.0
      val sites = ref 0
      fun countPop (item : variant_record, idxs : int vector) : int * int * int =
        let
          val n = Vector.length idxs
          val nTotalSamples = Vector.length (#samples item)
          fun loop (k : int, nCalled : int, altCnt : int, hetCnt : int) =
            if k >= n then (nCalled, altCnt, hetCnt)
            else
              let
                val sIdx = Vector.sub (idxs, k)
                val () =
                  if sIdx >= nTotalSamples then
                    failBio (BioError.InvalidArgument, "SAMPLE_INDEX_OUT_OF_RANGE",
                             "sample index " ^ Int.toString sIdx ^ " exceeds VCF sample count " ^
                             Int.toString nTotalSamples)
                  else ()
              in
                case getDiploidBiallelic (item, sIdx) of
                  NONE => loop (k + 1, nCalled, altCnt, hetCnt)
                | SOME (a, b, _) =>
                    loop (k + 1, nCalled + 1, altCnt + a + b,
                          if a <> b then hetCnt + 1 else hetCnt)
              end
        in
          loop (0, 0, 0, 0)
        end
      fun procSite (item : variant_record) : unit =
        if List.length (#altAlleles item) <> 1 then ()
        else
          let
            val (n1, alt1, het1) = countPop (item, p1Vec)
            val (n2, alt2, het2) = countPop (item, p2Vec)
          in
            if n1 < 1 orelse n2 < 1 then ()
            else
              let
                val totalAlt = alt1 + alt2
                val totalChr = 2 * (n1 + n2)
              in
                if totalAlt = 0 orelse totalAlt = totalChr then ()
                else
                  let
                    val fn1 = Real.fromInt n1
                    val fn2 = Real.fromInt n2
                    val m1 = 2.0 * fn1
                    val m2 = 2.0 * fn2
                    val p1 = Real.fromInt alt1 / m1
                    val p2 = Real.fromInt alt2 / m2
                    val h1 = Real.fromInt het1 / fn1
                    val h2 = Real.fromInt het2 / fn2
                    val hn = (p1 - p2) * (p1 - p2) -
                             (p1 * (1.0 - p1)) / (m1 - 1.0) -
                             (p2 * (1.0 - p2)) / (m2 - 1.0)
                    val hd = p1 * (1.0 - p2) + p2 * (1.0 - p1)
                  in
                    sites := !sites + 1;
                    hudNum := !hudNum + hn;
                    hudDen := !hudDen + hd;
                    if n1 + n2 >= 3 then
                      let
                        val nSum = fn1 + fn2
                        val nBar = 0.5 * nSum
                        val nc = (2.0 * fn1 * fn2) / nSum
                        val pBar = (fn1 * p1 + fn2 * p2) / nSum
                        val s2 = (fn1 * (p1 - pBar) * (p1 - pBar) +
                                  fn2 * (p2 - pBar) * (p2 - pBar)) / nBar
                        val hBar = (fn1 * h1 + fn2 * h2) / nSum
                        val inner = pBar * (1.0 - pBar) - 0.5 * s2
                        val aVal = (nBar / nc) * (s2 - (inner - 0.25 * hBar) / (nBar - 1.0))
                        val bVal = (nBar / (nBar - 1.0)) *
                                   (inner - ((2.0 * nBar - 1.0) / (4.0 * nBar)) * hBar)
                        val cVal = 0.5 * hBar
                      in
                        wcNum := !wcNum + aVal;
                        wcDen := !wcDen + aVal + bVal + cVal
                      end
                    else ()
                  end
              end
          end
      val () = List.app procSite records
      val wc = if Real.== (!wcDen, 0.0) then 0.0 else !wcNum / !wcDen
      val hud = if Real.== (!hudDen, 0.0) then 0.0 else !hudNum / !hudDen
    in
      {
        weirCockerham = wc,
        hudson = hud,
        sitesUsed = !sites
      }
    end
    handle exn => wrapExn exn

  (* ---- Linkage Disequilibrium (Phased & Unphased EM) ---- *)

  fun ldFromHaplotypeFreqs (p00 : real, p01 : real, p10 : real, p11 : real, nGam : int) : ld_result option =
    let
      val pA = p10 + p11
      val pB = p01 + p11
      val denom = pA * (1.0 - pA) * pB * (1.0 - pB)
    in
      if denom <= 1.0e~15 then NONE
      else
        let
          val d = p00 * p11 - p01 * p10
          val dMax =
            if d >= 0.0 then Real.min (pA * (1.0 - pB), (1.0 - pA) * pB)
            else Real.min (pA * pB, (1.0 - pA) * (1.0 - pB))
          val dPrime =
            if dMax <= 0.0 then 0.0
            else Real.min (1.0, Real.abs d / dMax)
          val r2 = Real.min (1.0, Real.max (0.0, (d * d) / denom))
        in
          SOME {
            d = d,
            dPrime = dPrime,
            rSquared = r2,
            nGametes = nGam
          }
        end
    end

  fun linkageDisequilibrium (recA : variant_record, recB : variant_record) : ld_result option =
    let
      val nA = Vector.length (#samples recA)
      val nB = Vector.length (#samples recB)
      val () =
        if nA <> nB then
          failBio (BioError.InvalidArgument, "SAMPLE_COUNT_MISMATCH",
                   "linkageDisequilibrium records have different sample counts")
        else ()
    in
      if List.length (#altAlleles recA) <> 1 orelse List.length (#altAlleles recB) <> 1 then NONE
      else if nA = 0 then NONE
      else
        let
          val allPhased = ref true
          val nGam = ref 0
          val n00 = ref 0
          val n01 = ref 0
          val n10 = ref 0
          val n11 = ref 0
          val mat = Array.array (9, 0) (* m_{u,v} for u,v in 0,1,2 -> u*3 + v *)
          val nDiploid = ref 0
          fun readAlleleOpt (item : variant_record, i : int) =
            case getGt (item, i) of
              SOME [a] =>
                (case #allele a of
                   SOME x => if x = 0 orelse x = 1 then SOME (1, x, 0, true) else NONE
                 | NONE => NONE)
            | SOME [a1, a2] =>
                (case (#allele a1, #allele a2) of
                   (SOME x, SOME y) =>
                     if (x = 0 orelse x = 1) andalso (y = 0 orelse y = 1) then
                       SOME (2, x, y, #phased a2)
                     else NONE
                 | _ => NONE)
            | _ => NONE
          fun scan i =
            if i >= nA then ()
            else
              (case (readAlleleOpt (recA, i), readAlleleOpt (recB, i)) of
                 (SOME (p1, a1, a2, phA), SOME (p2, b1, b2, phB)) =>
                   if p1 <> p2 then allPhased := false
                   else if p1 = 1 then
                     (nGam := !nGam + 1;
                      if a1 = 0 andalso b1 = 0 then n00 := !n00 + 1
                      else if a1 = 0 andalso b1 = 1 then n01 := !n01 + 1
                      else if a1 = 1 andalso b1 = 0 then n10 := !n10 + 1
                      else n11 := !n11 + 1)
                   else
                     (nDiploid := !nDiploid + 1;
                      let
                        val u = a1 + a2
                        val v = b1 + b2
                        val idx = u * 3 + v
                      in
                        Array.update (mat, idx, Array.sub (mat, idx) + 1)
                      end;
                      if phA andalso phB then
                        (nGam := !nGam + 2;
                         (if a1 = 0 andalso b1 = 0 then n00 := !n00 + 1
                          else if a1 = 0 andalso b1 = 1 then n01 := !n01 + 1
                          else if a1 = 1 andalso b1 = 0 then n10 := !n10 + 1
                          else n11 := !n11 + 1);
                         (if a2 = 0 andalso b2 = 0 then n00 := !n00 + 1
                          else if a2 = 0 andalso b2 = 1 then n01 := !n01 + 1
                          else if a2 = 1 andalso b2 = 0 then n10 := !n10 + 1
                          else n11 := !n11 + 1))
                      else allPhased := false)
               | _ => ();
               scan (i + 1))
          val () = scan 0
        in
          if !allPhased then
            if !nGam = 0 then NONE
            else
              let
                val denom = Real.fromInt (!nGam)
              in
                ldFromHaplotypeFreqs (
                  Real.fromInt (!n00) / denom,
                  Real.fromInt (!n01) / denom,
                  Real.fromInt (!n10) / denom,
                  Real.fromInt (!n11) / denom,
                  !nGam
                )
              end
          else if !nDiploid = 0 then NONE
          else
            let
              val nInd = !nDiploid
              val twoN = 2.0 * Real.fromInt nInd
              val m00 = Array.sub (mat, 0)
              val m01 = Array.sub (mat, 1)
              val m02 = Array.sub (mat, 2)
              val m10 = Array.sub (mat, 3)
              val m11 = Array.sub (mat, 4)
              val m12 = Array.sub (mat, 5)
              val m20 = Array.sub (mat, 6)
              val m21 = Array.sub (mat, 7)
              val m22 = Array.sub (mat, 8)
              val c00 = Real.fromInt (2 * m00 + m01 + m10)
              val c01 = Real.fromInt (2 * m02 + m01 + m12)
              val c10 = Real.fromInt (2 * m20 + m21 + m10)
              val c11 = Real.fromInt (2 * m22 + m21 + m12)
              val fm11 = Real.fromInt m11
              val pAInit = (c10 + c11 + fm11) / twoN
              val pBInit = (c01 + c11 + fm11) / twoN
            in
              if pAInit <= 0.0 orelse pAInit >= 1.0 orelse pBInit <= 0.0 orelse pBInit >= 1.0 then
                NONE
              else if m11 = 0 then
                ldFromHaplotypeFreqs (c00 / twoN, c01 / twoN, c10 / twoN, c11 / twoN, 2 * nInd)
              else
                let
                  fun logLik (p00 : real, p01 : real, p10 : real, p11 : real) : real =
                    let
                      val eps = 1.0e~300
                      fun term (cnt : int, prob : real) =
                        if cnt = 0 then 0.0
                        else Real.fromInt cnt * Math.ln (Real.max (eps, prob))
                    in
                      term (m00, p00 * p00) +
                      term (m01, 2.0 * p00 * p01) +
                      term (m02, p01 * p01) +
                      term (m10, 2.0 * p00 * p10) +
                      term (m11, 2.0 * (p00 * p11 + p01 * p10)) +
                      term (m12, 2.0 * p01 * p11) +
                      term (m20, p10 * p10) +
                      term (m21, 2.0 * p10 * p11) +
                      term (m22, p11 * p11)
                    end
                  fun runEm (theta0 : real) : real * real * real * real * real =
                    let
                      fun mStep theta =
                        ((c00 + theta * fm11) / twoN,
                         (c01 + (1.0 - theta) * fm11) / twoN,
                         (c10 + (1.0 - theta) * fm11) / twoN,
                         (c11 + theta * fm11) / twoN)
                      fun loop (iter : int, p00, p01, p10, p11) =
                        if iter >= 2000 then (p00, p01, p10, p11)
                        else
                          let
                            val coup = p00 * p11
                            val repu = p01 * p10
                            val denom = coup + repu
                            val theta = if denom <= 0.0 then 0.5 else coup / denom
                            val (p00', p01', p10', p11') = mStep theta
                            val diff = Real.max (
                              Real.max (Real.abs (p00' - p00), Real.abs (p01' - p01)),
                              Real.max (Real.abs (p10' - p10), Real.abs (p11' - p11))
                            )
                          in
                            if diff < 1.0e~12 then (p00', p01', p10', p11')
                            else loop (iter + 1, p00', p01', p10', p11')
                          end
                      val (p00, p01, p10, p11) =
                        if theta0 < 0.0 then
                          loop (0, (1.0 - pAInit) * (1.0 - pBInit), (1.0 - pAInit) * pBInit,
                                   pAInit * (1.0 - pBInit), pAInit * pBInit)
                        else
                          let val (q00, q01, q10, q11) = mStep theta0
                          in loop (0, q00, q01, q10, q11) end
                    in
                      (logLik (p00, p01, p10, p11), p00, p01, p10, p11)
                    end
                  val rEq = runEm ~1.0
                  val rCoup = runEm 0.99
                  val rRepu = runEm 0.01
                  val best =
                    let
                      val b1 = if #1 rCoup > #1 rEq then rCoup else rEq
                    in
                      if #1 rRepu > #1 b1 then rRepu else b1
                    end
                in
                  ldFromHaplotypeFreqs (#2 best, #3 best, #4 best, #5 best, 2 * nInd)
                end
            end
        end
    end
    handle exn => wrapExn exn

  (* ---- Single-Marker GWAS & Genomic Control ---- *)

  fun safeNegLog10P (p : real, chi2Opt : real option) : real =
    if p > 0.0 then Real.max (0.0, ~ (Math.ln p) / ln10)
    else
      case chi2Opt of
        SOME x =>
          if x > 0.0 then
            let val lnP = ~0.5 * x - 0.5 * Math.ln (Math.pi * x / 2.0)
            in Real.max (0.0, ~lnP / ln10) end
          else 320.0
      | NONE => 320.0

  fun gwasQuantitative {phenotypes : real option vector, minMaf : real}
                       (records : variant_record list) : gwas_hit list =
    let
      val () =
        if not (Real.isFinite minMaf) orelse minMaf < 0.0 orelse minMaf > 0.5 then
          failBio (BioError.InvalidArgument, "INVALID_MIN_MAF",
                   "minMaf must be finite and in [0.0, 0.5]")
        else ()
      val nPheno = Vector.length phenotypes
      val () =
        Vector.app (fn pOpt =>
          case pOpt of
            NONE => ()
          | SOME y =>
              if not (Real.isFinite y) then
                failBio (BioError.InvalidArgument, "NONFINITE_PHENOTYPE",
                         "quantitative phenotypes must be finite")
              else ()) phenotypes
      fun testRecord (item : variant_record, acc : gwas_hit list) : gwas_hit list =
        let
          val nSamp = Vector.length (#samples item)
          val () =
            if nSamp <> nPheno then
              failBio (BioError.InvalidArgument, "SAMPLE_COUNT_MISMATCH",
                       "VCF record sample count (" ^ Int.toString nSamp ^
                       ") does not match phenotypes length (" ^ Int.toString nPheno ^ ")")
            else ()
        in
          if List.length (#altAlleles item) <> 1 then acc
          else
            let
              val xsAcc = ref ([] : real list)
              val ysAcc = ref ([] : real list)
              val altSum = ref 0
              val nUsed = ref 0
              fun collect i =
                if i >= nSamp then ()
                else
                  (case Vector.sub (phenotypes, i) of
                     NONE => ()
                   | SOME y =>
                       (case getDiploidBiallelic (item, i) of
                          NONE => ()
                        | SOME (a, b, _) =>
                            let val dos = a + b in
                              xsAcc := Real.fromInt dos :: !xsAcc;
                              ysAcc := y :: !ysAcc;
                              altSum := !altSum + dos;
                              nUsed := !nUsed + 1
                            end);
                   collect (i + 1))
              val () = collect 0
              val n = !nUsed
            in
              if n < 3 then acc
              else
                let
                  val af = Real.fromInt (!altSum) / (2.0 * Real.fromInt n)
                  val maf = Real.min (af, 1.0 - af)
                in
                  if maf < minMaf orelse maf <= 0.0 then acc
                  else
                    let
                      val xsVec = Vector.fromList (List.rev (!xsAcc))
                      val ysVec = Vector.fromList (List.rev (!ysAcc))
                      val xSum = Vector.foldl op+ 0.0 xsVec
                      val xMean = xSum / Real.fromInt n
                      val sxx = Vector.foldl (fn (x, s) => s + (x - xMean) * (x - xMean)) 0.0 xsVec
                    in
                      if sxx <= 1.0e~15 then acc
                      else
                        let
                          val fit = Stats.ols (xsVec, ysVec)
                          val pVal = #slopePValue fit
                          val idOpt = case #ids item of [] => NONE | x :: _ => SOME x
                          val hit : gwas_hit = {
                            chrom = #chrom item,
                            pos = #pos item,
                            id = idOpt,
                            beta = #slope fit,
                            se = #slopeSe fit,
                            stat = #slopeTStat fit,
                            pValue = pVal,
                            negLog10P = safeNegLog10P (pVal, NONE),
                            maf = maf,
                            nSamples = n
                          }
                        in
                          hit :: acc
                        end
                    end
                end
            end
        end
    in
      List.rev (List.foldl testRecord [] records)
    end
    handle exn => wrapExn exn

  fun gwasCaseControl {cases : bool option vector, minMaf : real}
                      (records : variant_record list) : gwas_hit list =
    let
      val () =
        if not (Real.isFinite minMaf) orelse minMaf < 0.0 orelse minMaf > 0.5 then
          failBio (BioError.InvalidArgument, "INVALID_MIN_MAF",
                   "minMaf must be finite and in [0.0, 0.5]")
        else ()
      val nCasesVec = Vector.length cases
      val chi1 = Dist.ChiSquare {df = 1.0}
      fun testRecord (item : variant_record, acc : gwas_hit list) : gwas_hit list =
        let
          val nSamp = Vector.length (#samples item)
          val () =
            if nSamp <> nCasesVec then
              failBio (BioError.InvalidArgument, "SAMPLE_COUNT_MISMATCH",
                       "VCF record sample count (" ^ Int.toString nSamp ^
                       ") does not match cases vector length (" ^ Int.toString nCasesVec ^ ")")
            else ()
        in
          if List.length (#altAlleles item) <> 1 then acc
          else
            let
              val r0 = ref 0
              val r1 = ref 0
              val r2 = ref 0
              val s0 = ref 0
              val s1 = ref 0
              val s2 = ref 0
              fun collect i =
                if i >= nSamp then ()
                else
                  (case Vector.sub (cases, i) of
                     NONE => ()
                   | SOME isCase =>
                       (case getDiploidBiallelic (item, i) of
                          NONE => ()
                        | SOME (a, b, _) =>
                            let val dos = a + b in
                              if isCase then
                                if dos = 0 then r0 := !r0 + 1
                                else if dos = 1 then r1 := !r1 + 1
                                else r2 := !r2 + 1
                              else
                                if dos = 0 then s0 := !s0 + 1
                                else if dos = 1 then s1 := !s1 + 1
                                else s2 := !s2 + 1
                            end);
                   collect (i + 1))
              val () = collect 0
              val rTot = !r0 + !r1 + !r2
              val sTot = !s0 + !s1 + !s2
              val nTot = rTot + sTot
            in
              if rTot < 1 orelse sTot < 1 orelse nTot < 3 then acc
              else
                let
                  val n1 = !r1 + !s1
                  val n2 = !r2 + !s2
                  val fnTot = Real.fromInt nTot
                  val frTot = Real.fromInt rTot
                  val fsTot = Real.fromInt sTot
                  val sumN = Real.fromInt (n1 + 2 * n2)
                  val sumR = Real.fromInt (!r1 + 2 * !r2)
                  val sumN2 = Real.fromInt (n1 + 4 * n2)
                  val af = sumN / (2.0 * fnTot)
                  val maf = Real.min (af, 1.0 - af)
                in
                  if maf < minMaf orelse maf <= 0.0 then acc
                  else
                    let
                      val denomInner = fnTot * sumN2 - sumN * sumN
                    in
                      if denomInner <= 1.0e~15 then acc
                      else
                        let
                          val numDiff = fnTot * sumR - frTot * sumN
                          val chi2 = (fnTot * numDiff * numDiff) / (frTot * fsTot * denomInner)
                          val pVal = Dist.sf chi1 chi2
                          val aRef = Real.fromInt (2 * !r0 + !r1)
                          val aAlt = Real.fromInt (!r1 + 2 * !r2)
                          val uRef = Real.fromInt (2 * !s0 + !s1)
                          val uAlt = Real.fromInt (!s1 + 2 * !s2)
                          val (cAR, cAA, cUR, cUA) =
                            if aRef <= 0.0 orelse aAlt <= 0.0 orelse uRef <= 0.0 orelse uAlt <= 0.0 then
                              (aRef + 0.5, aAlt + 0.5, uRef + 0.5, uAlt + 0.5)
                            else
                              (aRef, aAlt, uRef, uAlt)
                          val beta = Math.ln ((cAA * cUR) / (cAR * cUA))
                          val se = Math.sqrt (1.0 / cAA + 1.0 / cAR + 1.0 / cUA + 1.0 / cUR)
                          val idOpt = case #ids item of [] => NONE | x :: _ => SOME x
                          val hit : gwas_hit = {
                            chrom = #chrom item,
                            pos = #pos item,
                            id = idOpt,
                            beta = beta,
                            se = se,
                            stat = chi2,
                            pValue = pVal,
                            negLog10P = safeNegLog10P (pVal, SOME chi2),
                            maf = maf,
                            nSamples = nTot
                          }
                        in
                          hit :: acc
                        end
                    end
                end
            end
        end
    in
      List.rev (List.foldl testRecord [] records)
    end
    handle exn => wrapExn exn

  (* ---- Genomic Control Inflation Factor (lambda_GC) ---- *)

  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun pValueToChi2 (p : real) : real =
    if p >= 1.0 then 0.0
    else if p <= 0.0 then 1500.0
    else if p >= 1.0e~300 then
      let val z = Dist.quantile stdNormal (0.5 * p) in
        z * z
      end
    else
      let
        val x0 = ~2.0 * Math.ln p
        val x1 = x0 - Math.ln (Math.pi * x0 * 0.5)
      in
        Real.max (0.0, x1)
      end

  fun genomicInflationLambda (pValues : real vector) : real =
    let
      val n = Vector.length pValues
      val () =
        if n = 0 then
          failBio (BioError.InvalidArgument, "EMPTY_PVALUES",
                   "genomicInflationLambda requires a non-empty vector of p-values")
        else ()
      val () =
        Vector.app (fn p =>
          if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
            failBio (BioError.InvalidArgument, "INVALID_PVALUE",
                     "p-values must be finite and in [0.0, 1.0]")
          else ()) pValues
      val sortedP = VectorSort.sort Real.compare pValues
      val medChi2 =
        if n mod 2 = 1 then
          pValueToChi2 (Vector.sub (sortedP, n div 2))
        else
          let
            val p1 = Vector.sub (sortedP, n div 2 - 1)
            val p2 = Vector.sub (sortedP, n div 2)
          in
            0.5 * (pValueToChi2 p1 + pValueToChi2 p2)
          end
      val expectedMed = Dist.quantile (Dist.ChiSquare {df = 1.0}) 0.5
    in
      medChi2 / expectedMed
    end
    handle exn => wrapExn exn
end
