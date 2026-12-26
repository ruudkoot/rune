(* Population genetics and GWAS statistical analytics over `BioVcf` / `BioBcf`
   genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg
   Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`,
   Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium
   (`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests.

   Area: Science and engineering *)
signature BIO_POPGEN =
sig
  (* ---- Shared Variant Data Model Types (re-exported by `BioVcf`) ---- *)

  (* VCF INFO/FORMAT field cardinality specification (`Number=`). *)
  datatype field_number =
      NumFixed of int  (* Fixed count (`0`, `1`, `2`, ...). *)
    | NumAllele        (* `A`: one value per alternate allele. *)
    | NumRefAllele     (* `R`: one value per allele including REF. *)
    | NumGenotype      (* `G`: one value per possible genotype. *)
    | NumUnknown       (* `.`: variable or unknown count. *)

  (* VCF INFO/FORMAT scalar value type (`Type=`). *)
  datatype field_type =
      TypeInteger  (* Integer value (`Type=Integer`). *)
    | TypeFloat    (* Floating-point value (`Type=Float`). *)
    | TypeFlag     (* Boolean presence flag (`Type=Flag`). *)
    | TypeCharacter(* Single character (`Type=Character`). *)
    | TypeString   (* Text string (`Type=String`). *)

  (* Structured `##INFO` or `##FORMAT` header metadata line. *)
  type field_meta = {
    id : string,
    number : field_number,
    fieldType : field_type,
    description : string,
    extra : (string * string) list
  }

  (* Structured `##FILTER` or `##ALT` header metadata line. *)
  type simple_meta = {
    id : string,
    description : string,
    extra : (string * string) list
  }

  (* Structured `##contig` header entry. *)
  type contig_meta = {
    id : string,
    length : Int64.int option,
    extra : (string * string) list
  }

  (* Complete parsed VCF/BCF header shared by `BioPopGen`, `BioPileup`, `BioVcf`, and `BioBcf`. *)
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

  (* Parsed VCF ALT allele classification. *)
  datatype alt_allele =
      AltBases of string        (* Concrete nucleotide replacement sequence. *)
    | AltSymbolic of string     (* Symbolic allele such as `<DEL>`, `<INS>`, `<DUP>`, `<CNV>`. *)
    | AltBreakend of string     (* Structural-variant breakend notation (`t[p[`, `]p]t`, etc.). *)
    | AltSpanningDel            (* Upstream spanning deletion `*`. *)
    | AltNonRef                 (* gVCF `<NON_REF>` / `<*>` reference block allele. *)

  (* Single allele call inside a sample genotype (`GT`). *)
  type gt_allele = {
    allele : int option, (* `SOME 0` for REF, `SOME k` for ALT k, `NONE` for missing `.`. *)
    phased : bool        (* `true` if preceded by `|` rather than `/`. *)
  }

  (* Parsed arbitrary-ploidy sample genotype (`GT`). *)
  type genotype = gt_allele list

  (* Typed value stored in an INFO or per-sample FORMAT field. *)
  datatype field_value =
      ValFlag                         (* Presence-only INFO flag. *)
    | ValInts of int option list      (* List of optional integers. *)
    | ValFloats of real option list   (* List of optional floating-point numbers. *)
    | ValChars of char option list    (* List of optional characters. *)
    | ValStrings of string option list(* List of optional strings. *)
    | ValGenotype of genotype         (* Parsed `GT` genotype call. *)

  (* Canonical VCF/BCF variant record shared by `BioPopGen`, `BioPileup`, `BioVcf`, and `BioBcf`. *)
  type variant_record = {
    chrom : string,
    pos : BioCoord.pos,              (* 0-based start position of `refAllele`. *)
    ids : string list,               (* Empty list corresponds to `.`. *)
    refAllele : string,
    altAlleles : alt_allele list,
    qual : real option,
    filters : string list,           (* Empty for `.`, `["PASS"]` for passing. *)
    info : (string * field_value) list,
    formatKeys : string list,
    samples : (string * field_value) list vector
  }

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
  val siteStats : variant_record -> site_stats

  (* `diversity {region, records}` computes segregating sites `S`, `pi`, Watterson's `theta_W`, and Tajima's `D` over `region`. *)
  val diversity : {region : BioCoord.region, records : variant_record list} -> diversity_stats

  (* `slidingWindowDiversity {windowSize, stepSize, chromSizes} records` runs a sliding-window scan of `pi`, `theta_W`, and Tajima's `D`. *)
  val slidingWindowDiversity : {
    windowSize : Int64.int,
    stepSize : Int64.int,
    chromSizes : BioInterval.genome_sizes
  } -> variant_record list -> diversity_stats list

  (* `fst {pop1Samples, pop2Samples} records` computes multi-locus Weir-Cockerham (1984) and Hudson (1992) `F_ST`. *)
  val fst : {pop1Samples : int list, pop2Samples : int list} -> variant_record list -> fst_result

  (* `linkageDisequilibrium (recA, recB)` computes `D`, `D'`, and `r^2` (using phased haplotypes or EM for unphased diploid genotypes). *)
  val linkageDisequilibrium : variant_record * variant_record -> ld_result option

  (* ---- Single-Marker GWAS & Genomic Control ---- *)

  (* `gwasQuantitative {phenotypes, minMaf} records` runs additive OLS regression (`y ~ dosage`) per biallelic variant. *)
  val gwasQuantitative : {
    phenotypes : real option vector,
    minMaf : real
  } -> variant_record list -> gwas_hit list

  (* `gwasCaseControl {cases, minMaf} records` runs the Cochran-Armitage additive trend test per biallelic variant. *)
  val gwasCaseControl : {
    cases : bool option vector,
    minMaf : real
  } -> variant_record list -> gwas_hit list

  (* `genomicInflationLambda pValues` computes the genomic control inflation factor `lambda_GC = median(chi2_1) / 0.4549364`. *)
  val genomicInflationLambda : real vector -> real
end
