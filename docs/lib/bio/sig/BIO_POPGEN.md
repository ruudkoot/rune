# signature BIO_POPGEN

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_POPGEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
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

Population genetics and GWAS statistical analytics over `BioVcf` / `BioBcf`
genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg
Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`,
Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium
(`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests.

## Contents

[Shared Variant Data Model Types (re-exported by \`BioVcf\`)](#shared-variant-data-model-types-re-exported-by-biovcf) &middot;
[Types](#types) &middot;
[Site, Diversity, Differentiation &amp; LD](#site-diversity-differentiation--ld) &middot;
[Single-Marker GWAS &amp; Genomic Control](#single-marker-gwas--genomic-control)

## Interface

<pre>
signature BIO_POPGEN =
sig
  datatype <a href="#type-field_number">field_number</a> =
      <a href="#con-numfixed">NumFixed</a> of int
    | <a href="#con-numallele">NumAllele</a>
    | <a href="#con-numrefallele">NumRefAllele</a>
    | <a href="#con-numgenotype">NumGenotype</a>
    | <a href="#con-numunknown">NumUnknown</a>
  datatype <a href="#type-field_type">field_type</a> =
      <a href="#con-typeinteger">TypeInteger</a>
    | <a href="#con-typefloat">TypeFloat</a>
    | <a href="#con-typeflag">TypeFlag</a>
    | <a href="#con-typecharacter">TypeCharacter</a>
    | <a href="#con-typestring">TypeString</a>
  type <a href="#type-field_meta">field_meta</a> = {
    <a href="#fld-field_meta.id">id</a> : string,
    <a href="#fld-field_meta.number">number</a> : field_number,
    <a href="#fld-field_meta.fieldtype">fieldType</a> : field_type,
    <a href="#fld-field_meta.description">description</a> : string,
    <a href="#fld-field_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-simple_meta">simple_meta</a> = {
    <a href="#fld-simple_meta.id">id</a> : string,
    <a href="#fld-simple_meta.description">description</a> : string,
    <a href="#fld-simple_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-contig_meta">contig_meta</a> = {
    <a href="#fld-contig_meta.id">id</a> : string,
    <a href="#fld-contig_meta.length">length</a> : Int64.int option,
    <a href="#fld-contig_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-vcf_header">vcf_header</a> = {
    <a href="#fld-vcf_header.fileformat">fileFormat</a> : string,
    <a href="#fld-vcf_header.contigs">contigs</a> : contig_meta vector,
    <a href="#fld-vcf_header.filters">filters</a> : simple_meta list,
    <a href="#fld-vcf_header.infos">infos</a> : field_meta list,
    <a href="#fld-vcf_header.formats">formats</a> : field_meta list,
    <a href="#fld-vcf_header.alts">alts</a> : simple_meta list,
    <a href="#fld-vcf_header.othermeta">otherMeta</a> : (string * string) list,
    <a href="#fld-vcf_header.samples">samples</a> : string vector
  }
  datatype <a href="#type-alt_allele">alt_allele</a> =
      <a href="#con-altbases">AltBases</a> of string
    | <a href="#con-altsymbolic">AltSymbolic</a> of string
    | <a href="#con-altbreakend">AltBreakend</a> of string
    | <a href="#con-altspanningdel">AltSpanningDel</a>
    | <a href="#con-altnonref">AltNonRef</a>
  type <a href="#type-gt_allele">gt_allele</a> = {
    <a href="#fld-gt_allele.allele">allele</a> : int option,
    <a href="#fld-gt_allele.phased">phased</a> : bool
  }
  type <a href="#type-genotype">genotype</a> = gt_allele list
  datatype <a href="#type-field_value">field_value</a> =
      <a href="#con-valflag">ValFlag</a>
    | <a href="#con-valints">ValInts</a> of int option list
    | <a href="#con-valfloats">ValFloats</a> of real option list
    | <a href="#con-valchars">ValChars</a> of char option list
    | <a href="#con-valstrings">ValStrings</a> of string option list
    | <a href="#con-valgenotype">ValGenotype</a> of genotype
  type <a href="#type-variant_record">variant_record</a> = {
    <a href="#fld-variant_record.chrom">chrom</a> : string,
    <a href="#fld-variant_record.pos">pos</a> : BioCoord.pos,
    <a href="#fld-variant_record.ids">ids</a> : string list,
    <a href="#fld-variant_record.refallele">refAllele</a> : string,
    <a href="#fld-variant_record.altalleles">altAlleles</a> : alt_allele list,
    <a href="#fld-variant_record.qual">qual</a> : real option,
    <a href="#fld-variant_record.filters">filters</a> : string list,
    <a href="#fld-variant_record.info">info</a> : (string * field_value) list,
    <a href="#fld-variant_record.formatkeys">formatKeys</a> : string list,
    <a href="#fld-variant_record.samples">samples</a> : (string * field_value) list vector
  }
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
  val <a href="#val-sitestats">siteStats</a> : variant_record -&gt; site_stats
  val <a href="#val-diversity">diversity</a> : {<a href="#fld-diversity.region">region</a> : BioCoord.region, <a href="#fld-diversity.records">records</a> : variant_record list} -&gt; diversity_stats
  val <a href="#val-slidingwindowdiversity">slidingWindowDiversity</a> : {
    <a href="#fld-slidingwindowdiversity.windowsize">windowSize</a> : Int64.int,
    <a href="#fld-slidingwindowdiversity.stepsize">stepSize</a> : Int64.int,
    <a href="#fld-slidingwindowdiversity.chromsizes">chromSizes</a> : BioInterval.genome_sizes
  } -&gt; variant_record list -&gt; diversity_stats list
  val <a href="#val-fst">fst</a> : {<a href="#fld-fst.pop1samples">pop1Samples</a> : int list, <a href="#fld-fst.pop2samples">pop2Samples</a> : int list} -&gt; variant_record list -&gt; fst_result
  val <a href="#val-linkagedisequilibrium">linkageDisequilibrium</a> : variant_record * variant_record -&gt; ld_result option
  val <a href="#val-gwasquantitative">gwasQuantitative</a> : {
    <a href="#fld-gwasquantitative.phenotypes">phenotypes</a> : real option vector,
    <a href="#fld-gwasquantitative.minmaf">minMaf</a> : real
  } -&gt; variant_record list -&gt; gwas_hit list
  val <a href="#val-gwascasecontrol">gwasCaseControl</a> : {
    <a href="#fld-gwascasecontrol.cases">cases</a> : bool option vector,
    <a href="#fld-gwascasecontrol.minmaf">minMaf</a> : real
  } -&gt; variant_record list -&gt; gwas_hit list
  val <a href="#val-genomicinflationlambda">genomicInflationLambda</a> : real vector -&gt; real
end
</pre>

## Shared Variant Data Model Types (re-exported by \`BioVcf\`)

### <a name="type-field_number"></a>`field_number`

```sml
datatype field_number =
    NumFixed of int
  | NumAllele
  | NumRefAllele
  | NumGenotype
  | NumUnknown
```

VCF INFO/FORMAT field cardinality specification (`Number=`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numfixed"></a>`NumFixed` | `int` | Fixed count (`0`, `1`, `2`, ...). |
| <a name="con-numallele"></a>`NumAllele` |  | `A`: one value per alternate allele. |
| <a name="con-numrefallele"></a>`NumRefAllele` |  | `R`: one value per allele including REF. |
| <a name="con-numgenotype"></a>`NumGenotype` |  | `G`: one value per possible genotype. |
| <a name="con-numunknown"></a>`NumUnknown` |  | `.`: variable or unknown count. |

### <a name="type-field_type"></a>`field_type`

```sml
datatype field_type =
    TypeInteger
  | TypeFloat
  | TypeFlag
  | TypeCharacter
  | TypeString
```

VCF INFO/FORMAT scalar value type (`Type=`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typeinteger"></a>`TypeInteger` |  | Integer value (`Type=Integer`). |
| <a name="con-typefloat"></a>`TypeFloat` |  | Floating-point value (`Type=Float`). |
| <a name="con-typeflag"></a>`TypeFlag` |  | Boolean presence flag (`Type=Flag`). |
| <a name="con-typecharacter"></a>`TypeCharacter` |  | Single character (`Type=Character`). |
| <a name="con-typestring"></a>`TypeString` |  | Text string (`Type=String`). |

### <a name="type-field_meta"></a>`field_meta`

```sml
type field_meta = {
  id : string,
  number : field_number,
  fieldType : field_type,
  description : string,
  extra : (string * string) list
}
```

Structured `##INFO` or `##FORMAT` header metadata line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_meta.id"></a>`id` | `string` |  |
| <a name="fld-field_meta.number"></a>`number` | `field_number` |  |
| <a name="fld-field_meta.fieldtype"></a>`fieldType` | `field_type` |  |
| <a name="fld-field_meta.description"></a>`description` | `string` |  |
| <a name="fld-field_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-simple_meta"></a>`simple_meta`

```sml
type simple_meta = {
  id : string,
  description : string,
  extra : (string * string) list
}
```

Structured `##FILTER` or `##ALT` header metadata line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_meta.id"></a>`id` | `string` |  |
| <a name="fld-simple_meta.description"></a>`description` | `string` |  |
| <a name="fld-simple_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-contig_meta"></a>`contig_meta`

```sml
type contig_meta = {
  id : string,
  length : Int64.int option,
  extra : (string * string) list
}
```

Structured `##contig` header entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contig_meta.id"></a>`id` | `string` |  |
| <a name="fld-contig_meta.length"></a>`length` | `Int64.int option` |  |
| <a name="fld-contig_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-vcf_header"></a>`vcf_header`

```sml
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
```

Complete parsed VCF/BCF header shared by [`BioPopGen`](../str/BioPopGen.md), [`BioPileup`](../str/BioPileup.md), `BioVcf`, and `BioBcf`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vcf_header.fileformat"></a>`fileFormat` | `string` |  |
| <a name="fld-vcf_header.contigs"></a>`contigs` | `contig_meta vector` |  |
| <a name="fld-vcf_header.filters"></a>`filters` | `simple_meta list` |  |
| <a name="fld-vcf_header.infos"></a>`infos` | `field_meta list` |  |
| <a name="fld-vcf_header.formats"></a>`formats` | `field_meta list` |  |
| <a name="fld-vcf_header.alts"></a>`alts` | `simple_meta list` |  |
| <a name="fld-vcf_header.othermeta"></a>`otherMeta` | `(string * string) list` |  |
| <a name="fld-vcf_header.samples"></a>`samples` | `string vector` |  |

### <a name="type-alt_allele"></a>`alt_allele`

```sml
datatype alt_allele =
    AltBases of string
  | AltSymbolic of string
  | AltBreakend of string
  | AltSpanningDel
  | AltNonRef
```

Parsed VCF ALT allele classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-altbases"></a>`AltBases` | `string` | Concrete nucleotide replacement sequence. |
| <a name="con-altsymbolic"></a>`AltSymbolic` | `string` | Symbolic allele such as `<DEL>`, `<INS>`, `<DUP>`, `<CNV>`. |
| <a name="con-altbreakend"></a>`AltBreakend` | `string` | Structural-variant breakend notation (`t[p[`, `]p]t`, etc.). |
| <a name="con-altspanningdel"></a>`AltSpanningDel` |  | Upstream spanning deletion `*`. |
| <a name="con-altnonref"></a>`AltNonRef` |  | gVCF `<NON_REF>` / `<*>` reference block allele. |

### <a name="type-gt_allele"></a>`gt_allele`

```sml
type gt_allele = {
  allele : int option,
  phased : bool
}
```

Single allele call inside a sample genotype (`GT`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gt_allele.allele"></a>`allele` | `int option` | `SOME 0` for REF, `SOME k` for ALT k, `NONE` for missing `.`. |
| <a name="fld-gt_allele.phased"></a>`phased` | `bool` | `true` if preceded by `\|` rather than `/`. |

### <a name="type-genotype"></a>`genotype`

```sml
type genotype = gt_allele list
```

Parsed arbitrary-ploidy sample genotype (`GT`).

### <a name="type-field_value"></a>`field_value`

```sml
datatype field_value =
    ValFlag
  | ValInts of int option list
  | ValFloats of real option list
  | ValChars of char option list
  | ValStrings of string option list
  | ValGenotype of genotype
```

Typed value stored in an INFO or per-sample FORMAT field.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valflag"></a>`ValFlag` |  | Presence-only INFO flag. |
| <a name="con-valints"></a>`ValInts` | `int option list` | List of optional integers. |
| <a name="con-valfloats"></a>`ValFloats` | `real option list` | List of optional floating-point numbers. |
| <a name="con-valchars"></a>`ValChars` | `char option list` | List of optional characters. |
| <a name="con-valstrings"></a>`ValStrings` | `string option list` | List of optional strings. |
| <a name="con-valgenotype"></a>`ValGenotype` | `genotype` | Parsed `GT` genotype call. |

### <a name="type-variant_record"></a>`variant_record`

```sml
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
```

Canonical VCF/BCF variant record shared by [`BioPopGen`](../str/BioPopGen.md), [`BioPileup`](../str/BioPileup.md), `BioVcf`, and `BioBcf`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-variant_record.chrom"></a>`chrom` | `string` |  |
| <a name="fld-variant_record.pos"></a>`pos` | `BioCoord.pos` | 0-based start position of `refAllele`. |
| <a name="fld-variant_record.ids"></a>`ids` | `string list` | Empty list corresponds to `.`. |
| <a name="fld-variant_record.refallele"></a>`refAllele` | `string` |  |
| <a name="fld-variant_record.altalleles"></a>`altAlleles` | `alt_allele list` |  |
| <a name="fld-variant_record.qual"></a>`qual` | `real option` |  |
| <a name="fld-variant_record.filters"></a>`filters` | `string list` | Empty for `.`, `["PASS"]` for passing. |
| <a name="fld-variant_record.info"></a>`info` | `(string * field_value) list` |  |
| <a name="fld-variant_record.formatkeys"></a>`formatKeys` | `string list` |  |
| <a name="fld-variant_record.samples"></a>`samples` | `(string * field_value) list vector` |  |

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
val siteStats : variant_record -> site_stats
```

`siteStats item` computes allele counts, frequencies, MAF, observed/expected heterozygosity, and exact HWE p-value for `item`.

### <a name="val-diversity"></a>`diversity`

```sml
val diversity : {region : BioCoord.region, records : variant_record list} -> diversity_stats
```

`diversity {region, records}` computes segregating sites `S`, `pi`, Watterson's `theta_W`, and Tajima's `D` over `region`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diversity.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-diversity.records"></a>`records` | `variant_record list` |  |

### <a name="val-slidingwindowdiversity"></a>`slidingWindowDiversity`

```sml
val slidingWindowDiversity : {
  windowSize : Int64.int,
  stepSize : Int64.int,
  chromSizes : BioInterval.genome_sizes
} -> variant_record list -> diversity_stats list
```

`slidingWindowDiversity {windowSize, stepSize, chromSizes} records` runs a sliding-window scan of `pi`, `theta_W`, and Tajima's `D`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slidingwindowdiversity.windowsize"></a>`windowSize` | `Int64.int` |  |
| <a name="fld-slidingwindowdiversity.stepsize"></a>`stepSize` | `Int64.int` |  |
| <a name="fld-slidingwindowdiversity.chromsizes"></a>`chromSizes` | `BioInterval.genome_sizes` |  |

### <a name="val-fst"></a>`fst`

```sml
val fst : {pop1Samples : int list, pop2Samples : int list} -> variant_record list -> fst_result
```

`fst {pop1Samples, pop2Samples} records` computes multi-locus Weir-Cockerham (1984) and Hudson (1992) `F_ST`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fst.pop1samples"></a>`pop1Samples` | `int list` |  |
| <a name="fld-fst.pop2samples"></a>`pop2Samples` | `int list` |  |

### <a name="val-linkagedisequilibrium"></a>`linkageDisequilibrium`

```sml
val linkageDisequilibrium : variant_record * variant_record -> ld_result option
```

`linkageDisequilibrium (recA, recB)` computes `D`, `D'`, and `r^2` (using phased haplotypes or EM for unphased diploid genotypes).

## Single-Marker GWAS &amp; Genomic Control

### <a name="val-gwasquantitative"></a>`gwasQuantitative`

```sml
val gwasQuantitative : {
  phenotypes : real option vector,
  minMaf : real
} -> variant_record list -> gwas_hit list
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
} -> variant_record list -> gwas_hit list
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
