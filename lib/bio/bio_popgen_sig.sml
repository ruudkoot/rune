(* Population genetics and GWAS statistical analytics over `BioVcf` / `BioBcf`
   genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg
   Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`,
   Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium
   (`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests.

   Area: Science and engineering *)
signature BIO_POPGEN =
sig
  (* ---- Types ---- *)

  (* Per-site biallelic/multiallelic allele-frequency and heterozygosity summary. *)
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
    hwePValue : real option (* Exact Wigginton-Abecasis p-value for diploid biallelic sites. *)
  }

  (* Window-level neutrality and diversity statistics (`pi`, Watterson's `theta`, Tajima's `D`). *)
  type diversity_stats = {
    region : BioCoord.region,
    segregatingSites : int,
    sampleChromosomes : int,
    pi : real,          (* Mean pairwise nucleotide differences per window. *)
    piPerSite : real,
    wattersonTheta : real,
    tajimasD : real option
  }

  (* Pairwise population differentiation statistics. *)
  type fst_result = {
    weirCockerham : real,
    hudson : real,
    sitesUsed : int
  }

  (* Pairwise linkage disequilibrium summary between two biallelic loci. *)
  type ld_result = {
    d : real,
    dPrime : real,
    rSquared : real,
    nGametes : int
  }

  (* Single-marker GWAS association result (feeds directly into `BioVizPlot` Manhattan/Volcano/QQ plots). *)
  type gwas_hit = {
    chrom : string,
    pos : BioCoord.pos,
    id : string option,
    beta : real,        (* Effect size (OLS slope or log-odds ratio). *)
    se : real,
    stat : real,        (* t-statistic or chi-square / Wald z-statistic. *)
    pValue : real,
    negLog10P : real,
    maf : real,
    nSamples : int
  }

  (* ---- Site, Diversity, Differentiation & LD ---- *)

  (* `hweExact {homRef, het, homAlt}` computes the exact two-sided Wigginton-Abecasis (2005) Hardy-Weinberg p-value.

     Raises: `BioError.BioError` with `InvalidArgument` if any count is negative. *)
  val hweExact : {homRef : int, het : int, homAlt : int} -> real

  (* `siteStats item` computes allele counts, frequencies, MAF, observed/expected heterozygosity, and exact HWE p-value for `item`. *)
  val siteStats : BioVcf.record -> site_stats

  (* `diversity {region, records}` computes segregating sites `S`, `pi`, Watterson's `theta_W`, and Tajima's `D` over `region`. *)
  val diversity : {region : BioCoord.region, records : BioVcf.record list} -> diversity_stats

  (* `slidingWindowDiversity {windowSize, stepSize, chromSizes} records` runs a sliding-window scan of `pi`, `theta_W`, and Tajima's `D`. *)
  val slidingWindowDiversity : {
    windowSize : Int64.int,
    stepSize : Int64.int,
    chromSizes : BioInterval.genome_sizes
  } -> BioVcf.record list -> diversity_stats list

  (* `fst {pop1Samples, pop2Samples} records` computes multi-locus Weir-Cockerham (1984) and Hudson (1992) `F_ST`. *)
  val fst : {pop1Samples : int list, pop2Samples : int list} -> BioVcf.record list -> fst_result

  (* `linkageDisequilibrium (recA, recB)` computes `D`, `D'`, and `r^2` (using phased haplotypes or EM for unphased diploid genotypes). *)
  val linkageDisequilibrium : BioVcf.record * BioVcf.record -> ld_result option

  (* ---- Single-Marker GWAS & Genomic Control ---- *)

  (* `gwasQuantitative {phenotypes, minMaf} records` runs additive OLS regression (`y ~ dosage`) per biallelic variant. *)
  val gwasQuantitative : {
    phenotypes : real option vector,
    minMaf : real
  } -> BioVcf.record list -> gwas_hit list

  (* `gwasCaseControl {cases, minMaf} records` runs the Cochran-Armitage additive trend test per biallelic variant. *)
  val gwasCaseControl : {
    cases : bool option vector,
    minMaf : real
  } -> BioVcf.record list -> gwas_hit list

  (* `genomicInflationLambda pValues` computes the genomic control inflation factor `lambda_GC = median(chi2_1) / 0.4549364`. *)
  val genomicInflationLambda : real vector -> real
end
