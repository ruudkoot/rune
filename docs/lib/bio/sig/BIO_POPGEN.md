# signature BIO_POPGEN

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_POPGEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_popgen\_sig.sml](../../../../lib/bio/bio_popgen_sig.sml) |

## Synopsis

```sml
signature BIO_POPGEN
structure BioPopGen :> BIO_POPGEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPopGen`](../str/BioPopGen.md) |  | [lib/bio/bio\_popgen.sml](../../../../lib/bio/bio_popgen.sml) |

Population genetics and GWAS statistical analytics over [`BioVcf`](../str/BioVcf.md) / [`BioBcf`](../str/BioBcf.md)
genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg
Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`,
Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium
(`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests.

## Contents

[Types](#types) &middot;
[Site, Diversity, Differentiation &amp; LD](#site-diversity-differentiation--ld) &middot;
[Single-Marker GWAS &amp; Genomic Control](#single-marker-gwas--genomic-control)

## Interface

<pre>
signature BIO_POPGEN =
sig
  type <a href="#type-site_stats">site_stats</a> = {
    <a href="#fld-site_stats.chrom">chrom</a> : string,
    <a href="#fld-site_stats.pos">pos</a> : BioCoord.pos,
    <a href="#fld-site_stats.calledchromosomes">calledChromosomes</a> : int,
    <a href="#fld-site_stats.calledsamples">calledSamples</a> : int,
    <a href="#fld-site_stats.allelecounts">alleleCounts</a> : int vector,
    <a href="#fld-site_stats.allelefreqs">alleleFreqs</a> : real vector,
    <a href="#fld-site_stats.maf">maf</a> : real,
    <a href="#fld-site_stats.observedhet">observedHet</a> : real,
    <a href="#fld-site_stats.expectedhet">expectedHet</a> : real,
    <a href="#fld-site_stats.hwepvalue">hwePValue</a> : real option
  }
  type <a href="#type-diversity_stats">diversity_stats</a> = {
    <a href="#fld-diversity_stats.region">region</a> : BioCoord.region,
    <a href="#fld-diversity_stats.segregatingsites">segregatingSites</a> : int,
    <a href="#fld-diversity_stats.samplechromosomes">sampleChromosomes</a> : int,
    <a href="#fld-diversity_stats.pi">pi</a> : real,
    <a href="#fld-diversity_stats.pipersite">piPerSite</a> : real,
    <a href="#fld-diversity_stats.wattersontheta">wattersonTheta</a> : real,
    <a href="#fld-diversity_stats.tajimasd">tajimasD</a> : real option
  }
  type <a href="#type-fst_result">fst_result</a> = {
    <a href="#fld-fst_result.weircockerham">weirCockerham</a> : real,
    <a href="#fld-fst_result.hudson">hudson</a> : real,
    <a href="#fld-fst_result.sitesused">sitesUsed</a> : int
  }
  type <a href="#type-ld_result">ld_result</a> = {
    <a href="#fld-ld_result.d">d</a> : real,
    <a href="#fld-ld_result.dprime">dPrime</a> : real,
    <a href="#fld-ld_result.rsquared">rSquared</a> : real,
    <a href="#fld-ld_result.ngametes">nGametes</a> : int
  }
  type <a href="#type-gwas_hit">gwas_hit</a> = {
    <a href="#fld-gwas_hit.chrom">chrom</a> : string,
    <a href="#fld-gwas_hit.pos">pos</a> : BioCoord.pos,
    <a href="#fld-gwas_hit.id">id</a> : string option,
    <a href="#fld-gwas_hit.beta">beta</a> : real,
    <a href="#fld-gwas_hit.se">se</a> : real,
    <a href="#fld-gwas_hit.stat">stat</a> : real,
    <a href="#fld-gwas_hit.pvalue">pValue</a> : real,
    <a href="#fld-gwas_hit.neglog10p">negLog10P</a> : real,
    <a href="#fld-gwas_hit.maf">maf</a> : real,
    <a href="#fld-gwas_hit.nsamples">nSamples</a> : int
  }
  val <a href="#val-hweexact">hweExact</a> : {<a href="#fld-hweexact.homref">homRef</a> : int, <a href="#fld-hweexact.het">het</a> : int, <a href="#fld-hweexact.homalt">homAlt</a> : int} -&gt; real
  val <a href="#val-sitestats">siteStats</a> : BioVcf.record -&gt; site_stats
  val <a href="#val-diversity">diversity</a> : {<a href="#fld-diversity.region">region</a> : BioCoord.region, <a href="#fld-diversity.records">records</a> : BioVcf.record list} -&gt; diversity_stats
  val <a href="#val-slidingwindowdiversity">slidingWindowDiversity</a> : {
    <a href="#fld-slidingwindowdiversity.windowsize">windowSize</a> : Int64.int,
    <a href="#fld-slidingwindowdiversity.stepsize">stepSize</a> : Int64.int,
    <a href="#fld-slidingwindowdiversity.chromsizes">chromSizes</a> : BioInterval.genome_sizes
  } -&gt; BioVcf.record list -&gt; diversity_stats list
  val <a href="#val-fst">fst</a> : {<a href="#fld-fst.pop1samples">pop1Samples</a> : int list, <a href="#fld-fst.pop2samples">pop2Samples</a> : int list} -&gt; BioVcf.record list -&gt; fst_result
  val <a href="#val-linkagedisequilibrium">linkageDisequilibrium</a> : BioVcf.record * BioVcf.record -&gt; ld_result option
  val <a href="#val-gwasquantitative">gwasQuantitative</a> : {
    <a href="#fld-gwasquantitative.phenotypes">phenotypes</a> : real option vector,
    <a href="#fld-gwasquantitative.minmaf">minMaf</a> : real
  } -&gt; BioVcf.record list -&gt; gwas_hit list
  val <a href="#val-gwascasecontrol">gwasCaseControl</a> : {
    <a href="#fld-gwascasecontrol.cases">cases</a> : bool option vector,
    <a href="#fld-gwascasecontrol.minmaf">minMaf</a> : real
  } -&gt; BioVcf.record list -&gt; gwas_hit list
  val <a href="#val-genomicinflationlambda">genomicInflationLambda</a> : real vector -&gt; real
end
</pre>

## Types

### <a name="type-site_stats"></a>`site_stats`

```sml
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
```

Per-site biallelic/multiallelic allele-frequency and heterozygosity summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-site_stats.chrom"></a>`chrom` | `string` |  |
| <a name="fld-site_stats.pos"></a>`pos` | `BioCoord.pos` |  |
| <a name="fld-site_stats.calledchromosomes"></a>`calledChromosomes` | `int` |  |
| <a name="fld-site_stats.calledsamples"></a>`calledSamples` | `int` |  |
| <a name="fld-site_stats.allelecounts"></a>`alleleCounts` | `int vector` |  |
| <a name="fld-site_stats.allelefreqs"></a>`alleleFreqs` | `real vector` |  |
| <a name="fld-site_stats.maf"></a>`maf` | `real` |  |
| <a name="fld-site_stats.observedhet"></a>`observedHet` | `real` |  |
| <a name="fld-site_stats.expectedhet"></a>`expectedHet` | `real` |  |
| <a name="fld-site_stats.hwepvalue"></a>`hwePValue` | `real option` | Exact Wigginton-Abecasis p-value for diploid biallelic sites. |

### <a name="type-diversity_stats"></a>`diversity_stats`

```sml
type diversity_stats = {
  region : BioCoord.region,
  segregatingSites : int,
  sampleChromosomes : int,
  pi : real,
  piPerSite : real,
  wattersonTheta : real,
  tajimasD : real option
}
```

Window-level neutrality and diversity statistics (`pi`, Watterson's `theta`, Tajima's `D`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diversity_stats.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-diversity_stats.segregatingsites"></a>`segregatingSites` | `int` |  |
| <a name="fld-diversity_stats.samplechromosomes"></a>`sampleChromosomes` | `int` |  |
| <a name="fld-diversity_stats.pi"></a>`pi` | `real` | Mean pairwise nucleotide differences per window. |
| <a name="fld-diversity_stats.pipersite"></a>`piPerSite` | `real` |  |
| <a name="fld-diversity_stats.wattersontheta"></a>`wattersonTheta` | `real` |  |
| <a name="fld-diversity_stats.tajimasd"></a>`tajimasD` | `real option` |  |

### <a name="type-fst_result"></a>`fst_result`

```sml
type fst_result = {
  weirCockerham : real,
  hudson : real,
  sitesUsed : int
}
```

Pairwise population differentiation statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fst_result.weircockerham"></a>`weirCockerham` | `real` |  |
| <a name="fld-fst_result.hudson"></a>`hudson` | `real` |  |
| <a name="fld-fst_result.sitesused"></a>`sitesUsed` | `int` |  |

### <a name="type-ld_result"></a>`ld_result`

```sml
type ld_result = {
  d : real,
  dPrime : real,
  rSquared : real,
  nGametes : int
}
```

Pairwise linkage disequilibrium summary between two biallelic loci.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ld_result.d"></a>`d` | `real` |  |
| <a name="fld-ld_result.dprime"></a>`dPrime` | `real` |  |
| <a name="fld-ld_result.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-ld_result.ngametes"></a>`nGametes` | `int` |  |

### <a name="type-gwas_hit"></a>`gwas_hit`

```sml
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
```

Single-marker GWAS association result (feeds directly into `BioVizPlot` Manhattan/Volcano/QQ plots).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gwas_hit.chrom"></a>`chrom` | `string` |  |
| <a name="fld-gwas_hit.pos"></a>`pos` | `BioCoord.pos` |  |
| <a name="fld-gwas_hit.id"></a>`id` | `string option` |  |
| <a name="fld-gwas_hit.beta"></a>`beta` | `real` | Effect size (OLS slope or log-odds ratio). |
| <a name="fld-gwas_hit.se"></a>`se` | `real` |  |
| <a name="fld-gwas_hit.stat"></a>`stat` | `real` | t-statistic or chi-square / Wald z-statistic. |
| <a name="fld-gwas_hit.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-gwas_hit.neglog10p"></a>`negLog10P` | `real` |  |
| <a name="fld-gwas_hit.maf"></a>`maf` | `real` |  |
| <a name="fld-gwas_hit.nsamples"></a>`nSamples` | `int` |  |

## Site, Diversity, Differentiation &amp; LD

### <a name="val-hweexact"></a>`hweExact`

```sml
val hweExact : {homRef : int, het : int, homAlt : int} -> real
```

`hweExact {homRef, het, homAlt}` computes the exact two-sided Wigginton-Abecasis (2005) Hardy-Weinberg p-value.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if any count is negative.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hweexact.homref"></a>`homRef` | `int` |  |
| <a name="fld-hweexact.het"></a>`het` | `int` |  |
| <a name="fld-hweexact.homalt"></a>`homAlt` | `int` |  |

### <a name="val-sitestats"></a>`siteStats`

```sml
val siteStats : BioVcf.record -> site_stats
```

`siteStats item` computes allele counts, frequencies, MAF, observed/expected heterozygosity, and exact HWE p-value for `item`.

### <a name="val-diversity"></a>`diversity`

```sml
val diversity : {region : BioCoord.region, records : BioVcf.record list} -> diversity_stats
```

`diversity {region, records}` computes segregating sites `S`, `pi`, Watterson's `theta_W`, and Tajima's `D` over `region`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diversity.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-diversity.records"></a>`records` | `BioVcf.record list` |  |

### <a name="val-slidingwindowdiversity"></a>`slidingWindowDiversity`

```sml
val slidingWindowDiversity : {
  windowSize : Int64.int,
  stepSize : Int64.int,
  chromSizes : BioInterval.genome_sizes
} -> BioVcf.record list -> diversity_stats list
```

`slidingWindowDiversity {windowSize, stepSize, chromSizes} records` runs a sliding-window scan of `pi`, `theta_W`, and Tajima's `D`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slidingwindowdiversity.windowsize"></a>`windowSize` | `Int64.int` |  |
| <a name="fld-slidingwindowdiversity.stepsize"></a>`stepSize` | `Int64.int` |  |
| <a name="fld-slidingwindowdiversity.chromsizes"></a>`chromSizes` | `BioInterval.genome_sizes` |  |

### <a name="val-fst"></a>`fst`

```sml
val fst : {pop1Samples : int list, pop2Samples : int list} -> BioVcf.record list -> fst_result
```

`fst {pop1Samples, pop2Samples} records` computes multi-locus Weir-Cockerham (1984) and Hudson (1992) `F_ST`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fst.pop1samples"></a>`pop1Samples` | `int list` |  |
| <a name="fld-fst.pop2samples"></a>`pop2Samples` | `int list` |  |

### <a name="val-linkagedisequilibrium"></a>`linkageDisequilibrium`

```sml
val linkageDisequilibrium : BioVcf.record * BioVcf.record -> ld_result option
```

`linkageDisequilibrium (recA, recB)` computes `D`, `D'`, and `r^2` (using phased haplotypes or EM for unphased diploid genotypes).

## Single-Marker GWAS &amp; Genomic Control

### <a name="val-gwasquantitative"></a>`gwasQuantitative`

```sml
val gwasQuantitative : {
  phenotypes : real option vector,
  minMaf : real
} -> BioVcf.record list -> gwas_hit list
```

`gwasQuantitative {phenotypes, minMaf} records` runs additive OLS regression (`y ~ dosage`) per biallelic variant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gwasquantitative.phenotypes"></a>`phenotypes` | `real option vector` |  |
| <a name="fld-gwasquantitative.minmaf"></a>`minMaf` | `real` |  |

### <a name="val-gwascasecontrol"></a>`gwasCaseControl`

```sml
val gwasCaseControl : {
  cases : bool option vector,
  minMaf : real
} -> BioVcf.record list -> gwas_hit list
```

`gwasCaseControl {cases, minMaf} records` runs the Cochran-Armitage additive trend test per biallelic variant.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gwascasecontrol.cases"></a>`cases` | `bool option vector` |  |
| <a name="fld-gwascasecontrol.minmaf"></a>`minMaf` | `real` |  |

### <a name="val-genomicinflationlambda"></a>`genomicInflationLambda`

```sml
val genomicInflationLambda : real vector -> real
```

`genomicInflationLambda pValues` computes the genomic control inflation factor `lambda_GC = median(chi2_1) / 0.4549364`.

---

<sub>Generated by runedoc from lib/bio/bio\_popgen\_sig.sml; do not edit.</sub>
