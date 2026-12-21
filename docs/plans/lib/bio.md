# Roadmap: Pure Standard ML '97 Bioinformatics, Genomics, Alignment, and Phylogenetics (`lib/bio`, `lib/bio/viz`, `lib/bio/graph`, `lib/bio/rel`)

Outlined by `CAP-A080` in `docs/plans/lib/missing1.md` (*Bioinformatics, Genomics
(FASTA/SAM/BAM/VCF) & Phylogenetics*), this roadmap specifies Rune's complete,
single-implementation pure Standard ML '97 bioinformatics and genomics ecosystem
in a new **`Area: Science and engineering`** library group — delivering four strictly acyclic,
`RuneOnly`, zero-FFI, zero-`_prim` demand-loaded libraries with **zero edits**
to Rune's compiler-required libraries (`lib/basis`, `lib/collections`,
`lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`), `*.plan` build
plans, or [libhosts.sml](../../../tests/runner/libhosts.sml):

1. **`lib/bio` (`30` sealed demand-loaded modules — graphics-free, graph-free, DB-free core):**
   - **Foundations & Coordinate Safety (`BioError`, `BioLimits`, `BioCoord`, `BioSeq`):**
     Structured `BioError` diagnostics (`Strict`/`Lenient`), explicit DoS caps
     (`BioLimits`), **type-safe `Int64.int` 0-based half-open `[start, stop)`
     coordinates (`BioCoord`)** supporting >1 Gbp chromosomes (e.g., axolotl,
     lungfish) even on 31-bit `int` hosts with mandatory explicit boundary
     conversion (`fromZeroHalfOpen`/`fromOneClosed`), and unboxed byte-backed
     IUPAC DNA/RNA/Protein sequences (`BioSeq`) with 2-bit DNA & 4-bit BAM
     nibble packing, Phred+33/Phred+64/Solexa qualities, all **33 NCBI genetic
     code tables**, 6-frame ORF discovery, canonical `Word64` k-mers, rolling
     **ntHash**, **minimizers**, and **open syncmers**.
   - **BGZF & Complete HTS/Genomic Indexing (`BioBgzf`, `BioIndex`):**
     Pure-SML SAMv1 Blocked GNU Zip Format (`BioBgzf`) over `lib/compress` and
     `lib/io` with 64-bit virtual file offsets `(coffset << 16) | uoffset`,
     `.gzi` binary-search random access, transparent plain/GZIP/BGZF
     auto-detecting streams, and shared UCSC/HTSlib hierarchical binning index
     codecs and chunk-merging query engines (`.fai`, `.bai`, `.csi`, `.tbi`,
     `.crai`).
   - **Complete Pure-SML HTS & Annotation Format Stack (`BioFasta`, `BioFastq`, `BioInterval`, `BioBed`, `BioGff`, `BioBigWig`, `BioGenBank`, `BioSam`, `BioBam`, `BioCram`, `BioVcf`, `BioBcf`, `BioPaf`, `BioGfa`):**
     - $O(1)$-memory streaming & `.fai`/`.gzi`-indexed FASTA (with GA4GH Refget /
       SAM `@SQ M5` MD5 digests) and FASTQ (synchronized paired-end, Mott
       quality trimming, FastQC summaries).
     - Nested Containment List / AIList spatial index & full `bedtools` /
       Bioconductor `GenomicRanges` set algebra (`BioInterval`) paired with
       BED3–12 / bedGraph / narrowPeak / broadPeak (`BioBed`), GFF3 / GTF with
       cycle-safe `ID`/`Parent` gene-transcript-exon-CDS assembly & spliced CDS
       extraction (`BioGff`), GenBank / EMBL with full INSDC Feature Table
       location grammar (`BioGenBank`), and pure-SML UCSC binary indexed
       **BigWig / BigBed** (`BioBigWig`: LE/BE `bbi` headers, B+-tree
       chromosome dictionary, R-tree 2D index, multi-resolution zoom levels,
       and `Zlib` data blocks).
     - Unified `BioSam.header` / `BioSam.record` alignment model powering
       streaming SAM (`BioSam`), pure-SML BAM with long-CIGAR `CG:B,I`,
       `.bai`/`.csi` queries & builders, `flagstat`/`idxstats` (`BioBam`), AND
       full pure-SML **GA4GH CRAM v3.0 and v3.1** read & write with `.crai`
       indexing (`BioCram`: ITF8/LTF8, rANS 4x8 order-0/1, rANS Nx16
       order-0/1/RLE/bit-pack/stripe, adaptive arithmetic coder, FQZComp,
       name tokenizer `tok3`, `Gzip`/`Bzip2`/`Lzma`, external & embedded
       reference MD5 verification).
     - Unified `BioVcf.header` / `BioVcf.record` variant model powering
       streaming VCF 4.2/4.3/4.5 with arbitrary-ploidy phased genotypes, Tabix
       queries, and Tan et al. (2015) parsimonious left-normalization
       (`BioVcf`), plus pure-SML binary **BCF 2.2** with `.csi` indexing
       (`BioBcf`), minimap2 **PAF** with `cs` short/long difference strings
       (`BioPaf`), and **GFA 1.0 / 1.1 / 2.0** assembly & pangenome graphs
       (`BioGfa`).
   - **Sequence Alignment, Indexing, Profile HMMs, Pileup & Population Genetics (`BioMsa`, `BioAlign`, `BioFmIndex`, `BioHmm`, `BioPileup`, `BioPopGen`):**
     - MSA interchange codecs (Aligned FASTA, PHYLIP sequential/interleaved,
       Stockholm Pfam/HMMER, Clustal) with Shannon entropy / information bits
       (`BioMsa`).
     - Pairwise & progressive alignment (`BioAlign`): $O(mn/w)$ **Myers
       bit-parallel Levenshtein edit distance** (`edlib` Global/Infix/Prefix
       with CIGAR), Needleman–Wunsch, Smith–Waterman, semi-global & overlap
       with linear, Gotoh affine, and KSW2 2-piece dual-affine gaps,
       **Hirschberg** linear-space traceback, banded / X-drop, **Wavefront
       Alignment (WFA)**, standard scoring matrices (BLOSUM45–90, PAM30–250,
       EDNAFULL, HOXD70), Karlin–Altschul E-value / bit-score statistics, and
       progressive MSA with iterative refinement.
     - Linear-time **SA-IS suffix array**, Kasai LCP, BWT / LF-mapping,
       sampled **FM-index** (exact backward search + approximate seed-and-extend),
       minimizer anchor index, and **PWM / PSSM** motif scanning with exact DP
       p-values (`BioFmIndex`); **HMMER3 Plan-7 Profile HMMs** (`.hmm` codec,
       Viterbi, Forward, Backward, posterior decoding, Baum–Welch; `BioHmm`).
     - $O(\text{maxDepth})$ streaming **pileup** with diploid Phred `PL`/`GL`
       consensus/variant calling (`BioPileup`), and **population genetics /
       GWAS** analytics (`BioPopGen`: exact Wigginton–Abecasis HWE, $\pi$,
       Watterson's $\theta_W$, Tajima's $D$, Weir–Cockerham & Hudson $F_{ST}$,
       LD $r^2$/$D'$, sliding-window scans, quantitative & Cochran–Armitage
       GWAS, genomic inflation $\lambda_{GC}$).
   - **Phylogenetics, Evolutionary Models & Formatting (`BioPhylo`, `BioPhyloXml`, `BioPhyloInfer`, `BioPretty`):**
     - Newick (including NHX `[&&NHX:...]` and BEAST/FigTree `[&...]` metadata),
       NEXUS (`TAXA`, `TREES` + `TRANSLATE`, `CHARACTERS`/`DATA`, `DISTANCES`),
       demand-loaded **PhyloXML 1.10** over `lib/xml` (`BioPhyloXml`), tree
       algebra (outgroup/midpoint rooting, $O(1)$ Euler-tour LCA, patristic
       matrices, splits, unweighted & weighted Robinson–Foulds distance,
       pruning, ladderization, strict/majority-rule/extended consensus trees).
     - Evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson,
       JTT, WAG), **UPGMA**, **Neighbor-Joining**, **BioNJ**, **Fitch & Sankoff
       Maximum Parsimony**, **Felsenstein pruning Maximum Likelihood**
       (JC69, K80, F81, HKY85, GTR + Yang discrete $\Gamma_k + I$ + NNI/SPR
       topology search), and nonparametric bootstrap support (`BioPhyloInfer`).
     - Demand-loaded `Pretty.doc` and `Json.value` inspection formatters
       (`BioPretty`: BLAST-style alignments, MSA blocks, `flagstat`/`idxstats`,
       FastQC, ASCII cladograms, diversity tables).
2. **`lib/bio/viz` (`4` sealed demand-loaded modules — `Area: Science and engineering`):**
   Colorblind-safe publication palettes (`BioVizTheme`), rectangular/slanted/
   circular/fan phylograms (`BioVizPhylo`), multi-track genome browser with
   ruler, GFF3 gene models, BED, BigWig/pileup coverage, BAM read stacks, and
   VCF lollipops (`BioVizTrack`), plus k-mer dotplots, MSA Shannon sequence
   logos, and GWAS Manhattan / Volcano / Q-Q plots (`BioVizPlot`) over
   `lib/draw`, `lib/svg`, `lib/viz`, and `lib/plot`.
3. **`lib/bio/graph` (`2` sealed demand-loaded modules — `Area: Science and engineering`):**
   Bidirectional `BioGfa` bidirected sequence/pangenome graph bridge to
   `lib/graph` (`Graph.t` / `GraphCsr.t`) with superbubble detection, tip
   pruning, and shortest walks (`BioGraphGfa`), plus a compacted canonical
   **de Bruijn graph** assembler emitting `Graph.t`, `BioGfa.graph`, and
   `BioFasta.record` contigs (`BioGraphDebruijn`).
4. **`lib/bio/rel` (`1` sealed demand-loaded module — `Area: Science and engineering`):**
   Zero-glue bidirectional columnar DataFrame bridges (`BioRel`) converting
   BED, bedGraph, GFF3/GTF, VCF/BCF, exploded genotypes, SAM/BAM/CRAM, PAF,
   pileup, diversity windows, and GWAS hits into unboxed `lib/relation` `Rel.t`
   tables with typed `Int64` genomic coordinate witnesses for relational joins,
   grouping/rollup, and SQLite pushdown.

Written on 2026-12-20 in the `bio_roadmap_plan` worktree. All eleven
architectural decisions (`D1`–`D11`) were resolved through a branch-by-branch
`/grill-me` design review, and **all 37 verbatim SML '97 signatures below were
materialized and verified live against `RUNE_LINT=2 bin/rune --basis-check`
(`bio`: `OK` 671 files; `bio/viz`: `OK` 815 files; `bio/graph`: `OK` 726 files;
`bio/rel`: `OK` 791 files) and `bin/runedoc --library` (`0` errors, `0`
warnings, `110` generated documentation files: `69` + `17` + `13` + `11`)**.

What it rests on:

- **Existing sealed Rune libraries (untouched):**
  [lib/binary/library.build](../../../lib/binary/library.build),
  [lib/collections/library.build](../../../lib/collections/library.build),
  [lib/unicode/library.build](../../../lib/unicode/library.build),
  [lib/checksum/library.build](../../../lib/checksum/library.build),
  [lib/digest/library.build](../../../lib/digest/library.build),
  [lib/compress/library.build](../../../lib/compress/library.build) (`Deflate`,
  `DeflateStream`, `Zlib`, `Gzip`, `Bzip2`, `Lzma`),
  [lib/io/library.build](../../../lib/io/library.build) (`ByteSource`,
  `ByteSink`, `FileIo`, `PullBuf`),
  [lib/math/library.build](../../../lib/math/library.build) (`LinAlg`, `Special`,
  `Optimize`, `Dist`, `Stats`),
  [lib/random/library.build](../../../lib/random/library.build),
  [lib/pretty/library.build](../../../lib/pretty/library.build),
  [lib/json/library.build](../../../lib/json/library.build),
  [lib/xml/library.build](../../../lib/xml/library.build),
  [lib/draw/library.build](../../../lib/draw/library.build),
  [lib/svg/library.build](../../../lib/svg/library.build),
  [lib/viz/library.build](../../../lib/viz/library.build),
  [lib/plot/library.build](../../../lib/plot/library.build),
  [lib/graph/library.build](../../../lib/graph/library.build), and
  [lib/relation/library.build](../../../lib/relation/library.build).
- **Specifications & literature:**
  GA4GH / HTSlib SAMv1 (`SAM`, `BAM`, `BGZF`, `BAI`), CSIv1 (`CSI`), Tabix
  (`TBI`), GA4GH CRAM v3.0 & CRAM v3.1 (including rANS 4x8, rANS Nx16,
  FQZComp, tok3, arithmetic coder, `CRAI`), VCF v4.2 / v4.3 / v4.5 & BCF v2.2;
  Sequence Ontology GFF3 v1.26 & GTF2.2; UCSC BED / bedGraph / ENCODE
  narrowPeak & broadPeak; Kent et al. (Bioinformatics 2010, *BigWig and BigBed:
  enabling browsing of large distributed datasets*); INSDC Feature Table
  Definition v11.3 (GenBank / EMBL); Li (minimap2 PAF & `cs` tags); GFA 1.0,
  1.1 & 2.0 specifications; Pfam/HMMER3 Stockholm & Plan-7 `.hmm` format;
  Needleman & Wunsch (1970); Smith & Waterman (1981); Gotoh (1982); Hirschberg
  (1975); Myers (JACM 1999, *A fast bit-vector algorithm for approximate string
  matching*); Marco-Sola et al. (Bioinformatics 2021, *Wavefront Alignment*);
  Karlin & Altschul (PNAS 1990); Nong, Zhang & Chan (DCC 2009, *SA-IS*);
  Ferragina & Manzini (FOCS 2000, *FM-Index*); Mohamadi et al. (Bioinformatics
  2016, *ntHash*); Roberts et al. (2004, *Minimizers*); Edgar (PeerJ 2021,
  *Syncmers*); Alekseyenko & Lee (Bioinformatics 2007, *NCList*); Feng et al.
  (Bioinformatics 2019, *AIList*); Tan, Abecasis & Kang (Bioinformatics 2015,
  *Unified representation of genetic variants*); Wigginton, Cutler & Abecasis
  (AJHG 2005, *Exact test of Hardy-Weinberg equilibrium*); Tajima (1989);
  Weir & Cockerham (1984); Hudson, Slatkin & Maddison (1992); Felsenstein
  (JME 1981, *Evolutionary trees from DNA sequences: a maximum likelihood
  approach*); Saitou & Nei (1987, *Neighbor-Joining*); Gascuel (1997, *BioNJ*);
  Yang (JME 1994, *Maximum likelihood phylogenetic estimation from DNA
  sequences with variable rates over sites*); Han & Zmasek (BMC Bioinformatics
  2009, *PhyloXML*).
- **Reference oracles (`bin/rune-external bioconf`):**
  Always-available offline spec KATs (`--no-oracle`) + live host Python 3
  (`numpy 1.26.4`, `scipy 1.11.4`, `zlib`/`gzip`), plus auto-detected (and
  `--require-oracles`-enforced) Ubuntu apt reference engines: `samtools`,
  `bcftools`, `tabix`/`bgzip` (`htslib`), `bedtools`, `python3-biopython`,
  `python3-pysam`, `python3-edlib`, `pyBigWig`/`bedGraphToBigWig`, and
  `iqtree2`/`fasttree`.

---

## Status & Milestone DAG (`M0`–`M20`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | This roadmap ([bio.md](bio.md)): `D1`–`D11`, cross-library reuse audit, detailed format/codec/algorithm/security/`bioconf` specs, `M0`–`M20` DAG, and all 37 compiler- and `runedoc`-verified SML '97 signatures | `docs/plans/lib/missing1.md` (`CAP-A080`) | done 2026-12-20 |
| **M1** | **`lib/bio` Skeleton & Core Foundations (`BioError`, `BioLimits`, `BioCoord`, `BioSeq`):** `lib/bio/{library.build,README.md}`, all 30 sealed signature headers, 64-bit 0-based half-open `BioCoord` with explicit boundary conversions, and `BioSeq` (DNA/RNA/Protein IUPAC, 2-bit DNA, 4-bit BAM nibbles, Phred+33/64/Solexa, all 33 NCBI genetic codes, 6-frame ORFs, `Word64` k-mers, rolling ntHash, minimizers, open syncmers) | M0 | planned |
| **M2** | **BGZF & Genomic Index Codecs (`BioBgzf`, `BioIndex`):** SAMv1 BGZF streaming/random-access reader & writer over `lib/compress` + `lib/io`, 64-bit virtual offsets, `.gzi` index, plain/GZIP/BGZF `auto_reader`, UCSC/HTSlib hierarchical binning math (`reg2bin`/`reg2bins`/`mergeChunks`), and `.fai`/`.bai`/`.csi`/`.tbi`/`.crai` codecs | M1 | planned |
| **M3** | **FASTA & FASTQ (`BioFasta`, `BioFastq`):** $O(1)$-memory streaming plain/GZIP/BGZF FASTA & FASTQ readers/writers, `.fai` + `.gzi` $O(1)$ subsequence `fetch`, Refget/SAM `M5` MD5 digests, synchronized paired-end reader, Phred encoding auto-detection, Mott trimming, and streaming FastQC statistics | M2 | planned |
| **M4** | **Genomic Interval Engine & BED (`BioInterval`, `BioBed`):** Per-chromosome NCList/AIList spatial index, full `bedtools`/`GenomicRanges` set algebra (`sort`, `merge`, `cluster`, `intersect`, `subtract`, `complement`, `closest`, `window`, `coverage`, `jaccard`, `flank`, `slop`, `shift`, `tile`), and BED3–12 / bedGraph / narrowPeak / broadPeak streaming + BED12 expansion + Tabix queries | M1, M2 | planned |
| **M5** | **GFF3/GTF & GenBank/EMBL (`BioGff`, `BioGenBank`):** GFF3 & GTF streaming/Tabix codecs, cycle-checked `ID`/`Parent` gene-transcript-exon-CDS assembler, spliced transcript & phase-aware CDS sequence extraction over `BioFasta.indexed`, plus GenBank/EMBL flat files with full recursive INSDC Feature Table location grammar and GFF3 projection | M3, M4 | planned |
| **M6** | **UCSC BigWig & BigBed (`BioBigWig`):** Pure-SML LE/BE `bbi` header, B+-tree chromosome dictionary, R-tree 2D spatial index, multi-resolution zoom-level summarizer, ZLIB block reader/writer, `queryWig`, `queryWigBins`, `queryBigBed`, `writeBigWig`, and `writeBigBed` | M4 | planned |
| **M7** | **SAM & BAM (`BioSam`, `BioBam`):** Unified SAMv1 header/flags/CIGAR/aux-tags/record model, streaming SAM text reader/writer, pure-SML BAM over `BioBgzf`, long-CIGAR `CG:B,I` support (>65,535 ops), `.bai`/`.csi` region queries and on-the-fly index builders, `computeFlagstat`, and `idxstats` | M2, M3 | planned |
| **M8** | **Pure-SML CRAM v3.0 & v3.1 (`BioCram`):** Container/compression-header/slice/block framing, ITF8/LTF8, external & embedded reference MD5 verification, internal pure-SML entropy codecs (`cram_rans4x8`, `cram_rans16`, `cram_arith`, `cram_fqzcomp`, `cram_tok3`) alongside `lib/compress` (`Gzip`/`Bzip2`/`Lzma`), streaming read & write, and `.crai` indexed queries & builder | M3, M7 | planned |
| **M9** | **VCF 4.2–4.5 & BCF 2.2 (`BioVcf`, `BioBcf`):** Unified VCF/BCF header & record model, typed INFO/FORMAT values, arbitrary-ploidy phased genotypes, variant classification, Tan et al. (2015) parsimonious left-normalization against `BioFasta.indexed`, Tabix `.tbi` queries, and pure-SML BCF 2.2 typed binary vectors + `IDX` tables + `.csi` queries & builder | M2, M3 | planned |
| **M10** | **PAF & GFA 1.0/1.1/2.0 (`BioPaf`, `BioGfa`):** Minimap2 PAF streaming reader/writer with `cs` short/long difference-string codec and `cg` CIGAR projection, plus GFA 1.0, GFA 1.1 (`W` haplotype walks), and GFA 2.0 (`E`/`G`) parser/writer, referential validator, and path/walk sequence reconstructor | M7 | planned |
| **M11** | **MSA Codecs & Pairwise/Progressive Alignment (`BioMsa`, `BioAlign`):** Aligned FASTA, PHYLIP (sequential/interleaved), Stockholm, Clustal codecs, Shannon entropy & information bits; Myers bit-parallel edit distance (`edlib`), NW/SW/semi-global/overlap (linear, affine Gotoh, KSW2 dual-affine), Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment (WFA), BLOSUM45–90 / PAM30–250 / EDNAFULL / HOXD70, Karlin–Altschul E-values, and progressive MSA | M1, M7 | planned |
| **M12** | **Full-Text/K-mer Indexing & Profile HMMs (`BioFmIndex`, `BioHmm`):** Linear-time SA-IS suffix array, Kasai LCP, BWT/LF-mapping, sampled FM-index exact & approximate search, minimizer anchor index, PWM/PSSM scanning with exact DP p-value thresholds; HMMER3 Plan-7 profile HMMs (`.hmm` codec, Viterbi, Forward, Backward, posterior decoding, Baum–Welch) | M11 | planned |
| **M13** | **Streaming Pileup & Population Genetics / GWAS (`BioPileup`, `BioPopGen`):** $O(\text{maxDepth})$ multi-format pileup cursor over `BioSam`/`BioBam`/`BioCram`, depth histograms, diploid Phred `PL`/`GL` calling -> `BioVcf`; exact Wigginton–Abecasis HWE, $\pi$, Watterson's $\theta_W$, Tajima's $D$, Weir–Cockerham & Hudson $F_{ST}$, LD ($r^2$, $D'$), sliding windows, quantitative OLS & Cochran–Armitage GWAS, and $\lambda_{GC}$ | M7, M9 | planned |
| **M14** | **Phylogenetics (`BioPhylo`, `BioPhyloXml`, `BioPhyloInfer`):** Newick (NHX/BEAST), NEXUS, demand-loaded PhyloXML 1.10 (`lib/xml`); rerooting/midpoint, $O(1)$ Euler-tour LCA, patristic matrices, splits, RF/wRF, consensus; distances (`p`/JC69/K80/F81/F84/TN93/LogDet/Poisson/JTT/WAG), UPGMA/NJ/BioNJ, Fitch/Sankoff parsimony, Felsenstein pruning ML (JC69/K80/F81/HKY85/GTR + discrete $\Gamma_k + I$ + NNI/SPR + AIC/BIC), and nonparametric bootstrap | M11 | planned |
| **M15** | **Formatting & Visualization (`BioPretty`, `lib/bio/viz`):** Demand-loaded `Pretty.doc` & `Json.value` formatters (`BioPretty`), plus `lib/bio/viz` (`BioVizTheme`, `BioVizPhylo`, `BioVizTrack`, `BioVizPlot`) over `lib/draw`, `lib/svg`, `lib/viz`, and `lib/plot` | M5, M6, M13, M14 | planned |
| **M16** | **Graph & Relational Sub-Libraries (`lib/bio/graph`, `lib/bio/rel`):** `BioGraphGfa` (bidirected GFA <-> `Graph.t`/`GraphCsr.t`, superbubbles, tip pruning, shortest walks), `BioGraphDebruijn` (compacted canonical de Bruijn graph -> `Graph`/`BioGfa`/`BioFasta`), and `BioRel` (zero-glue columnar `Rel.t` bridges for BED/GFF/VCF/genotypes/SAM/PAF/pileup/popgen/GWAS) | M10, M13 | planned |
| **M17** | **Unit & QuickCheck Property Suites (`tests/lib/bio/*`):** Exhaustive unit and `lib/test/property` QuickCheck suites covering all 37 modules (SAM=BAM=CRAM 3.0=CRAM 3.1, VCF=BCF, BigWig=bedGraph, Myers=NW/SemiGlobal, Hirschberg=Gotoh, WFA=Gotoh, BWT inversion, FM-index=naive, NCList=brute-force `bedtools` laws, HWE sum-to-1, Felsenstein pruning invariance, and `viz`/`graph`/`rel` roundtrips) | M8, M12, M15, M16 | planned |
| **M18** | **Multi-Engine Conformance Runner (`bin/rune-external bioconf`):** `tests/runner/bioconf.sml` wired into `external-main.sml` & `Makefile`: Tier 1 offline KATs & adversarial corpus (`--no-oracle`), Tier 2 always-live Python `numpy`/`scipy`/`zlib`, Tier 3 live bidirectional interop against `samtools`, `bcftools`, `bgzip`/`tabix`, `bedtools`, `biopython`/`pysam`/`edlib`, `pyBigWig`/`bedGraphToBigWig`, and `iqtree2`/`fasttree` (`--require-oracles`) | M17 | planned |
| **M19** | **Benchmarks & 16 MiB Fixed-Heap Bomb Proof (`tests/lib/bio/bench.sml`, `lib/bio/@bomb-bound`):** Deterministic `-O2 --count` benchmark suite covering BGZF/BAM/CRAM throughput, Myers/WFA/FM-index speed, NCList queries, and Felsenstein ML; plus `tests/runner/bio-bomb-bound.sml` proving 12 adversarial bomb classes rejected and >1,000,000 streamed FASTQ/BAM/VCF records processed inside a strict 16 MiB fixed heap | M17 | planned |
| **M20** | **Six Standalone `RuneOnly` Examples (`examples/bio/`), `runedoc` Docs, Wiring & Sign-Off:** 6 end-to-end `examples/bio/` apps, `docs/lib/{bio,bio-viz,bio-graph,bio-rel}` + `Area: Science and engineering` in `docs/lib/README.md`, `Makefile`/`AGENTS.md`/`tests/runner/*` wiring, `make docs && make check-docs`, full `bin/rune-test`, `lib/bio/@bomb-bound`, and `bin/rune-external bioconf` | M18, M19 | planned |

```mermaid
flowchart TD
  M0["M0: Verified Roadmap & 37 Sigs"]
  M1["M1: BioError, BioLimits, BioCoord, BioSeq"]
  M2["M2: BioBgzf & BioIndex (.fai/.bai/.csi/.tbi/.crai)"]
  M3["M3: BioFasta & BioFastq"]
  M4["M4: BioInterval & BioBed"]
  M5["M5: BioGff & BioGenBank"]
  M6["M6: BioBigWig (BigWig/BigBed)"]
  M7["M7: BioSam & BioBam"]
  M8["M8: BioCram (CRAM 3.0 & 3.1)"]
  M9["M9: BioVcf & BioBcf"]
  M10["M10: BioPaf & BioGfa"]
  M11["M11: BioMsa & BioAlign"]
  M12["M12: BioFmIndex & BioHmm"]
  M13["M13: BioPileup & BioPopGen"]
  M14["M14: BioPhylo, BioPhyloXml, BioPhyloInfer"]
  M15["M15: BioPretty & lib/bio/viz"]
  M16["M16: lib/bio/graph & lib/bio/rel"]
  M17["M17: Unit & QuickCheck Suites"]
  M18["M18: bin/rune-external bioconf"]
  M19["M19: -O2 --count Bench & 16 MiB @bomb-bound"]
  M20["M20: 6 Examples, runedoc Docs & Sign-Off"]

  M0 --> M1 --> M2
  M2 --> M3
  M1 --> M4
  M2 --> M4
  M3 --> M5
  M4 --> M5
  M4 --> M6
  M2 --> M7
  M3 --> M7
  M3 --> M8
  M7 --> M8
  M2 --> M9
  M3 --> M9
  M7 --> M10
  M1 --> M11
  M7 --> M11
  M11 --> M12
  M7 --> M13
  M9 --> M13
  M11 --> M14
  M5 --> M15
  M6 --> M15
  M13 --> M15
  M14 --> M15
  M10 --> M16
  M13 --> M16
  M8 --> M17
  M12 --> M17
  M15 --> M17
  M16 --> M17
  M17 --> M18
  M17 --> M19
  M18 --> M20
  M19 --> M20
```

Parallelism in the DAG:
- After `M2` (`BioBgzf` + `BioIndex`), four workstreams fan out immediately: **`M3` (`BioFasta`/`BioFastq`)**, **`M4` (`BioInterval`/`BioBed`)**, **`M7` (`BioSam`/`BioBam`)**, and **`M9` (`BioVcf`/`BioBcf`)**.
- Once `M7` seals `BioSam`, five independent streams run concurrently: **`M8` (`BioCram`)**, **`M10` (`BioPaf`/`BioGfa`)**, **`M11` (`BioMsa`/`BioAlign`)**, **`M13` (`BioPileup`/`BioPopGen`)**, and **`M5`/`M6` (`BioGff`/`BioGenBank`/`BioBigWig`)**.
- After `M11`, **`M12` (`BioFmIndex`/`BioHmm`)** and **`M14` (`BioPhylo`/`BioPhyloXml`/`BioPhyloInfer`)** execute in parallel.
- After `M17`, **`M18` (`bioconf`)** and **`M19` (`bench` + 16 MiB `@bomb-bound`)** proceed in parallel before final sign-off `M20`.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D11`)

```mermaid
flowchart BT
  coredeps["lib/binary, collections, unicode, checksum, digest, compress, io, math, random, pretty, json, xml (untouched)"]
  vizdeps["lib/color, geom2d, font, image, draw, svg, viz, plot (untouched)"]
  graphdeps["lib/graph (untouched)"]
  reldeps["lib/relation (untouched)"]

  bio["lib/bio (30 sealed demand-loaded modules, Area: Science and engineering, RuneOnly)"]
  bioviz["lib/bio/viz (BioVizTheme, BioVizPhylo, BioVizTrack, BioVizPlot)"]
  biograph["lib/bio/graph (BioGraphGfa, BioGraphDebruijn)"]
  biorel["lib/bio/rel (BioRel)"]
  ex["examples/bio (6 standalone RuneOnly applications)"]

  coredeps --> bio
  bio --> bioviz
  vizdeps --> bioviz
  bio --> biograph
  graphdeps --> biograph
  bio --> biorel
  reldeps --> biorel
  bioviz --> ex
  biograph --> ex
  biorel --> ex
```

| ID | Topic | Decision | Rejected Alternative |
|---|---|---|---|
| **D1** | Pure SML '97 vs. Hybrid FFI | **100% Pure SML '97 core** across all codecs, binary indexes, alignment algorithms, and phylogenetic inference — zero C FFI runtime dependencies and zero `_prim`, matching Rust `noodles`/`rust-bio` and every other Rune data/engine library (`sqlite`, `http`, `pdf`, `flac`, `binfmt`, `cube`). C/Python tools (`samtools`, `bcftools`, `bedtools`, `edlib`, `biopython`, `iqtree2`) act solely as differential conformance oracles in `bin/rune-external bioconf`. | Mandatory `libhts`/`libedlib`/`libseqan3` C/C++ FFI inside `lib/bio` (breaks pure-SML portability and sandboxed builds; `libseqan3` is header-only C++20 with no C ABI; Myers `edlib` is ~150 LOC of pure SML). |
| **D2** | Layered Packaging & `Area: Science and engineering` | Introduce **`Area: Science and engineering`** (`RuneOnly` per the 2026-12-20 policy) with a graphics-free, graph-free, DB-free **`lib/bio`** core (`30` demand-loaded modules) plus three focused sub-libraries: **`lib/bio/viz`** (4 modules), **`lib/bio/graph`** (2 modules), and **`lib/bio/rel`** (1 module). Zero edits to compiler-required libs (`collections`, `binary`, `unicode`, `digest`, `basis`). | Monolithic library forcing `lib/draw`, `lib/plot`, `lib/graph` (`simplex`+`fd`), and `lib/relation` (`sqlite`+`calendar`) onto every FASTA/BAM caller, or modifying compiler-required `lib/collections`. |
| **D3** | Full Pure-SML HTS & CRAM 3.0 + 3.1 Stack | Implement the complete HTS stack in pure SML: **BGZF** (`.gzi`), **FASTA/FASTQ** (`.fai`), **SAM + BAM** (`.bai`/`.csi`), **VCF 4.2–4.5 + BCF 2.2** (`.tbi`/`.csi`), AND full **CRAM 3.0 + 3.1** read & write (`.crai`, including rANS 4x8, rANS Nx16, adaptive arithmetic, FQZComp, `tok3`, plus `lib/compress` gzip/bzip2/lzma). | Deferring CRAM or restricting to CRAM 3.0 read-only (leaves an incomplete HTS stack incompatible with modern GA4GH CRAM 3.1 archives). |
| **D4** | Maximal Genomic & Interchange Format Coverage | Include **GFF3/GTF** (with gene/transcript hierarchy), **BED3–12 + bedGraph + narrowPeak/broadPeak**, **PAF** (minimap2 `cs`), **GFA 1.0/1.1/2.0**, **MSA formats** (Aligned FASTA, PHYLIP sequential/interleaved, Stockholm, Clustal), **GenBank/EMBL** (full INSDC Feature Table location grammar), AND pure-SML **UCSC BigWig/BigBed** (`bbi` B+-tree + R-tree + zoom levels). | Restricting only to GFF3/BED (forces external Python/UCSC scripts for signal tracks, assembly graphs, MSA interchange, and NCBI flat files). |
| **D5** | Full Bioinformatics Algorithm Suite | Include Myers bit-parallel (`edlib`), NW/SW/semi-global/overlap (linear, Gotoh affine, KSW2 dual-affine, Hirschberg linear-space, banded/X-drop, Wavefront Alignment WFA), BLOSUM/PAM/EDNAFULL/HOXD70 + Karlin–Altschul E-values, SA-IS/LCP/BWT/FM-index + minimizers/syncmers/ntHash, PWM motif scanning (exact DP p-values), progressive MSA, HMMER3 Plan-7 Profile HMMs (Viterbi/Forward-Backward/Baum–Welch), streaming pileup + diploid `PL`/`GL` calling, Tan et al. variant left-normalization, and population genetics/GWAS (exact HWE, $\pi$, $\theta_W$, Tajima's $D$, $F_{ST}$, LD, GWAS). | Shipping only basic NW/SW without Myers, WFA, FM-index, HMMs, pileup, or popgen. |
| **D6** | Type-Safe 64-Bit 0-Based Half-Open Coordinates | Represent every genomic position and interval internally as an abstract validated **`Int64.int` 0-based half-open `[start, stop)`** (`BioCoord.pos`, `BioCoord.span`, `BioCoord.region`) — safe for >1 Gbp chromosomes on 31-bit `int` hosts and natural for 0-length insertion points `[p, p)` — with mandatory explicit convention naming (`fromZeroHalfOpen` / `fromOneClosed`, `toZeroHalfOpen` / `toOneClosed`) at every parser/writer boundary. | Raw `int` records mixing 0-based and 1-based conventions across modules (classic source of silent off-by-one bugs and 31-bit overflow on large eukaryotic chromosomes). |
| **D7** | Full Phylogenetics Formats, Algebra & Inference | Include Newick (NHX/BEAST comments), NEXUS (`TAXA`/`TREES`/`CHARACTERS`/`DISTANCES`), demand-loaded **PhyloXML 1.10** (`lib/xml`), full tree algebra (reroot, midpoint, $O(1)$ Euler-tour LCA, patristic matrices, splits, RF/wRF, consensus), evolutionary distances (`p`/JC69/K80/F81/F84/TN93/LogDet/Poisson/JTT/WAG), UPGMA/NJ/BioNJ, Fitch/Sankoff parsimony, AND **Felsenstein pruning Maximum Likelihood** (JC69/K80/F81/HKY85/GTR + Yang discrete $\Gamma_k + I$ + NNI/SPR + bootstrap). | Tree I/O only without distance/parsimony/ML inference. |
| **D8** | Consistent `Bio*` Module Namespace | Prefix all 37 exported structures cleanly with `Bio*` (`BioError`, `BioLimits`, `BioCoord`, `BioSeq`, ..., `BioPretty`; `BioViz*`; `BioGraph*`; `BioRel`) under `annotate "demand"`, preventing any SML flat-namespace collisions (`Sequence`, `Index`, `Align`) across Rune's 131+ libraries and ensuring programs only compile modules they reference. | Unprefixed global names (`Sequence`, `Vcf`, `Phylo`) colliding with Basis/future libraries. |
| **D9** | Visualization, Graph & DataFrame Sub-Libraries | Build full **`lib/bio/viz`** (phylograms, multi-track genome browser, dotplots, MSA + Shannon logos, Manhattan/Volcano/QQ plots), **`lib/bio/graph`** (`BioGfa`/de Bruijn <-> `lib/graph`), and **`lib/bio/rel`** (genomic records <-> `lib/relation` `Rel.t`), keeping core `lib/bio` free of graphics, `lib/graph`, and `lib/relation`. | Putting visualization or `Rel.t`/`Graph.t` bridges inside core `lib/bio` or omitting them entirely. |
| **D10** | Four-Tier Verification & Conformance Bar | Require (1) unit + QuickCheck suites + `-O2 --count` benchmarks, (2) 16 MiB fixed-heap `lib/bio/@bomb-bound` (12 adversarial bombs + >1,000,000 streamed FASTQ/BAM/VCF records), (3) 3-tier `bin/rune-external bioconf` (offline KATs + always-live Python `numpy`/`scipy`/`zlib` + auto-detected / `--require-oracles`-enforced `samtools`, `bcftools`, `tabix`/`bgzip`, `bedtools`, `biopython`/`pysam`/`edlib`, `pyBigWig`/`bedGraphToBigWig`, `iqtree2`/`fasttree`), and (4) 6 standalone `RuneOnly` examples in `examples/bio/`. | Unit tests alone without external differential oracles or fixed-heap streaming bomb proofs. |
| **D11** | Compiler- and `runedoc`-Verified Signatures in M0 | Materialize and live-verify all 37 verbatim SML '97 signatures against `RUNE_LINT=2 bin/rune --basis-check` and `bin/runedoc` (`0` errors, `0` warnings) directly during M0 so M1–M16 implement a locked, type-checked API contract with zero signature churn. | Informal prose API sketches deferred to M1. |

---

## Cross-Library Audit & Reuse Matrix (`0` Upstream Edits)

Every dependency of `lib/bio` and its three sub-libraries is consumed strictly
as-is, with zero edits to existing libraries or compiler `.plan` files:

| Existing Library | Consumed By | Reused Capabilities | Why Untouched |
|---|---|---|---|
| `lib/binary` | `lib/bio` | `Binary` (LE/BE 16/32/64 ints), `BinaryFloat` (IEEE-754 F32/F64 for BAM/BCF/BigWig), `ByteBuf`, `ByteReader`, `BitReader`/`BitWriter` (CRAM bit-streams), `Hex` | Already 6-host portable & compiler-required (`rune.plan`). |
| `lib/collections` | `lib/bio`, `viz`, `graph`, `rel` | `OrdMapFn`, `OrdSetFn`, `StringMap`, `IntMap`, `HashTableFn`, `DynArray`, `CharBuf`, `Queue`, `PriorityQueue`, `ArraySort`, `VectorSort`, `BinarySearch`, `LruCacheFn` | Already 6-host portable & compiler-required (`rune.plan`). |
| `lib/unicode` | `lib/bio` | `Ascii` (fast case/whitespace), `Utf8` (GFF3/VCF/Newick/GenBank UTF-8 metadata) | Compiler-required (`rune.plan`). |
| `lib/checksum` | `lib/bio` | `Crc32` (IEEE 802.3 CRC-32 for BGZF block trailers & CRAM slice/container CRC-32), `XxHash64` | Already provides exact IEEE CRC-32 required by RFC 1952 & CRAM 3.0/3.1. |
| `lib/digest` | `lib/bio` | `Md5` (SAM `@SQ M5` / GA4GH Refget & CRAM slice reference MD5 verification) | Already provides streaming `Md5`. |
| `lib/compress` | `lib/bio` | `Deflate` / `DeflateStream` (BGZF raw DEFLATE blocks), `Gzip` (plain `.gz` & CRAM method 1), `Zlib` (BigWig/BigBed compressed data blocks), `Bzip2` (CRAM method 2), `Lzma` (CRAM method 3) | Already covers every standard compression codec needed by BGZF, BigWig, and CRAM 3.0/3.1! |
| `lib/io` | `lib/bio` | `ByteSource` (64-bit random-access seeking for BGZF, `.fai`, BigWig, CRAM), `ByteSink` (seekable backpatching for BigWig/CRAM/BAM headers), `PullBuf`, `FileIo` | Already provides 64-bit random-access sources/sinks and atomic file I/O. |
| `lib/math` | `lib/bio` | `LinAlg` (`mat`, Jacobi eigensolver for reversible GTR $P(t) = e^{Qt}$), `Special` (`lgamma`/`gamma` for exact HWE/Gamma rates), `Dist` ($\chi^2$, normal, Gamma quantiles for GWAS & Yang $\Gamma_k$), `Optimize` (1D Brent / Nelder–Mead for ML branch & parameter optimization), `Stats` | Demand-loaded only by `BioMsa`/`BioAlign`/`BioPopGen`/`BioPhyloInfer`. |
| `lib/random` | `lib/bio` | `Random.gen` (SplitMix64 deterministic PRNG for phylogenetic bootstrap & parsimony restarts) | Demand-loaded only by `BioPhyloInfer`. |
| `lib/pretty`, `lib/json`, `lib/xml` | `lib/bio` | `Pretty.doc` + `Json.value` (`BioPretty`); `Xml.document` (`BioPhyloXml`) | Demand-loaded ONLY when a caller mentions `BioPretty` or `BioPhyloXml`. |
| `lib/color`, `geom2d`, `font`, `image`, `draw`, `svg`, `viz`, `plot` | `lib/bio/viz` | Vector scene graph, SVG 2 output, publication themes, multi-panel `VizFigure`, `Plot.plot2d` | Isolated strictly in `lib/bio/viz`. |
| `lib/graph` | `lib/bio/graph` | `Graph.t`, `GraphCsr.t`, components, shortest paths | Isolated strictly in `lib/bio/graph`. |
| `lib/relation` | `lib/bio/rel` | `Rel.t`, `RelCol` (`Int64`, `Real`, `String` unboxed columns), SQLite pushdown | Isolated strictly in `lib/bio/rel`. |

---

## Detailed Technical Specifications

### 1. Coordinate & Strand Safety Matrix (`BioCoord`)

Every `lib/bio` data structure stores genomic positions internally as validated
`Int64.int` 0-based half-open `[start, stop)` (`0 <= start <= stop`). Boundary
parsers and writers translate explicitly using `BioCoord.fromZeroHalfOpen`,
`BioCoord.fromOneClosed`, `BioCoord.toZeroHalfOpen`, and `BioCoord.toOneClosed`:

| Format | External File Convention | Internal `lib/bio` Representation | Zero-Length Insertion Representation |
|---|---|---|---|
| **BED / bedGraph / narrowPeak / broadPeak** | 0-based half-open `[chromStart, chromEnd)` | Direct `fromZeroHalfOpen` | `[p, p)` (`chromStart = chromEnd = p`) |
| **BAM / BigWig / BigBed / PAF** | 0-based half-open (`pos`, `pos + refLen`) | Direct `fromZeroHalfOpen` | `[p, p)` |
| **SAM / CRAM** | 1-based inclusive `POS` (`0` = unmapped) | `posFromOne pos` (`NONE` when `0`), span `[pos - 1, pos - 1 + cigarRefLength)` | `[pos - 1, pos - 1)` when `cigarRefLength = 0` |
| **VCF / BCF** | VCF: 1-based `POS`; BCF: 0-based `pos` | `posFromOne` (VCF) / `posFromZero` (BCF); span `[p, p + |REF|)` or `[p, END)` | Symbolic / BND single-base or `[p, p)` |
| **GFF3 / GTF** | 1-based closed `[start, end]` | `fromOneClosed {start, stop}` | `start = end` -> 1 bp `[start - 1, start)` |
| **GenBank / EMBL (INSDC)** | 1-based closed `a..b` or `a^b` | `fromOneClosed` for `a..b`; `pointZero a` for `a^(a+1)` | `betweenBases = true` |
| **Region strings (`"chr1:100-200"`)** | 1-based closed (HTSlib convention) | `fromOneClosed {start = 100, stop = 200}` -> `[99, 200)` | `"chr1:100-100"` -> `[99, 100)` |

### 2. BGZF Virtual Offsets & Hierarchical Binning (`BioBgzf`, `BioIndex`)

- **BGZF Framing:** Each BGZF block uses `Gzip` header bytes (`1F 8B 08 04 ...`),
  6-byte `FEXTRA` subfield `42 43 02 00 <BSIZE_LO> <BSIZE_HI>` where
  `BSIZE = totalBlockBytes - 1 <= 65535`, raw DEFLATE payload via
  `Deflate.compress` / `Deflate.decompressSlice`, IEEE CRC-32 via `Crc32`, and
  4-byte `ISIZE <= 65536`. Writers always append the canonical 28-byte EOF
  marker (`1F 8B 08 04 00 00 00 00 00 FF 06 00 42 43 02 00 1B 00 03 00 00 00 00 00 00 00 00 00`).
  Blocks whose DEFLATE output exceeds `65536 - 26` bytes automatically split
  the input payload in half before emission so every emitted block strictly
  obeys the 64 KiB compressed block limit!
- **64-Bit Virtual Offsets (`voffset`):** Packed as
  `Word64.orb (Word64.<< (coffset, 0w16), uoffset)` with strict validation
  `0 <= coffset < 2^48` and `0 <= uoffset < 65536`. `seekVoffset` jumps
  directly via `ByteSource.readExact` at `coffset`, inflates a single <=64 KiB
  block, and positions the intra-block cursor at `uoffset` in $O(1)$ time and
  $O(1)$ memory.
- **Hierarchical Binning (`BAI`, `TBI`, `CSI`):**
  - `BAI` and `TBI` are exact specializations of `CSI` with `minShift = 14`,
    `depth = 5` (supporting chromosomes up to $2^{29} = 536,870,912$ bp,
    `37,449` genomic bins + pseudo-bin `37,450`).
  - `CSI` generalizes to arbitrary `(minShift, depth)` (default `14, 5`, or
    `14, 6` up to $4.29$ Gbp, or `14, 7` up to $34.3$ Gbp!), matching `BioCoord`
    `Int64.int` coordinates seamlessly.
  - `mergeChunks` sorts candidate chunks by `start`, drops chunks ending before
    the minimum linear offset (`loffset`), and merges adjacent/overlapping
    chunks (including chunks sharing the same BGZF `coffset`) to minimize seeks.

### 3. Pure-SML CRAM v3.0 & v3.1 Internal Codec Architecture (`BioCram`)

To keep `BioCram`'s public signature crisp while cleanly isolating complex
entropy codecs, `lib/bio` places six unexported internal files inside
`annotate "demand"` immediately ahead of `bio_cram.sml`:

| Internal Module | Responsibility |
|---|---|
| `cram_varint.sml` | CRAM ITF8 (1–5 byte variable-length signed 32-bit) and LTF8 (1–9 byte variable-length signed 64-bit) codecs, plus block CRC-32 verification via `Crc32`. |
| `cram_rans4x8.sml` | Pure-SML 4-way interleaved 32-bit rANS (`4x8`, `L = 2^23`, 12-bit precision `TF_SHIFT = 12`) order-0 and order-1 encoder & decoder (CRAM 3.0 method 4). |
| `cram_rans16.sml` | Pure-SML CRAM 3.1 `rANS Nx16` (4-way and 32-way interleaved, order-0/1, `RLE`, `PACK` 1/2/4-bit alphabet packing, `STRIPE` N-way byte striping, and `CAT` uncompressed passthrough; CRAM 3.1 method 5). |
| `cram_arith.sml` | Pure-SML CRAM 3.1 binary/multi-symbol adaptive arithmetic range coder (order-0/1, RLE, pack, stripe, ext; CRAM 3.1 method 6). |
| `cram_fqzcomp.sml` | Pure-SML CRAM 3.1 FQZComp context-modeled quality-score compressor/decompressor (CRAM 3.1 method 7). |
| `cram_tok3.sml` | Pure-SML CRAM 3.1 read-name tokenizer (`tok3`: prefix/delimiter/numeric-delta/match token streams over rANS/arith; CRAM 3.1 method 8). |

Container/slice codecs handle every CRAM 3.0/3.1 Data Series (`BF`, `CF`, `RI`,
`RL`, `AP`, `RG`, `RN`, `MF`, `NS`, `NP`, `TS`, `NF`, `FN`, `FC`, `FP`, `BS`,
`IN`, `SC`, `DL`, `BA`, `BB`, `QS`, `QQ`, `MQ`, `TL`, `TD`, `TM`, `TV`, plus
auxiliary tag blocks), external encoding codecs (`HUFFMAN`, `BETA`, `SUBEXP`,
`GOLOMB`, `GOLOMB_RICE`, `GAMMA`, `BYTE_ARRAY_LEN`, `BYTE_ARRAY_STOP`,
`EXTERNAL`), single-ref/multi-ref/unmapped slices, reference MD5 checks against
`BioFasta.indexed` or embedded reference blocks, and `.crai` emission.

### 4. UCSC BigWig & BigBed (`BioBigWig`) Binary Architecture

- Supports both little-endian (`0x888FFC26` / `0x8789F2EB`) and big-endian BBI
  v4 files via `Binary.getU32LE`/`getU32BE` and `BinaryFloat`.
- **B+-Tree (`chromTreeOffset`):** Decodes arbitrary-depth B+-trees mapping
  fixed-width NUL-padded chromosome names to `(chromId, chromSize)` without
  loading the entire tree into RAM on large assemblies.
- **R-Tree (`fullIndexOffset` & zoom `indexOffset`):** Performs recursive
  bounding-box pruning `(startChromIx, startBase) .. (endChromIx, endBase)`
  and inflates only intersecting `Zlib`-compressed data blocks (`fixedStep`,
  `variableStep`, `bedGraph` for BigWig; null-terminated BED rows for BigBed),
  enforcing `#maxBigWigZoomLevels` and `#maxRecordBytes`.
- **Writer (`writeBigWig` / `writeBigBed`):** Emits valid v4 BBI headers,
  pre-computes multi-resolution zoom reductions (default powers of 4 starting at
  40 bp up to chromosome scale), writes ZLIB-compressed leaf blocks, builds
  balanced B+-tree and R-tree indexes, computes `totalSummary`, and backpatches
  header offsets via `ByteSink.patchAt`.

### 5. Alignment, Indexing & Profile HMM Algorithmic Guarantees (`BioAlign`, `BioFmIndex`, `BioHmm`)

- **Myers Bit-Parallel Edit Distance (`BioAlign.myersEditDistance`):**
  Implements Myers (1999) 64-bit word-parallel `VP`/`VN`/`HP`/`HN`/`D0`
  recurrence in multi-word blocks (`Word64Array` for queries of arbitrary length
  > 64 bp) for `MyersGlobal`, `MyersInfix`, and `MyersPrefix`, with Ukkonen
  banded early cutoff (`maxDistance`) and full optimal CIGAR reconstruction
  matching `edlib` bit-for-bit on edit distance.
- **DP Alignment Family (`BioAlign.align`):**
  - `ExactDp`: Needleman–Wunsch, Smith–Waterman, SemiGlobal, Overlap under
    linear, Gotoh 3-matrix affine, and KSW2 5-matrix 2-piece dual-affine gaps,
    always checking `m * n <= #maxAlignmentCells` before allocation.
  - `Hirschberg`: $O(\min(m, n))$-space divide-and-conquer optimal traceback
    for long sequences exceeding `#maxAlignmentCells` under linear/affine gaps.
  - `Wavefront`: Marco-Sola et al. (2021) affine-gap Wavefront Alignment (WFA)
    extending exact matches along diagonals in $O(n \cdot s)$ time and
    $O(s^2)$ memory where $s$ is the optimal gap-affine penalty score.
  - `KarlinAltschul`: Solves $\sum_{a,b} p_a p_b e^{\lambda s_{a,b}} = 1$ via
    bracketed Newton–Raphson and computes $K$, $S' = (\lambda S - \ln K)/\ln 2$,
    and $E = m n 2^{-S'}$ (with precomputed exact NCBI lookup tables for
    BLOSUM62/80/45 and PAM30/70/250).
- **Full-Text & Motif Indexing (`BioFmIndex`):**
  - Linear-time $O(n)$ SA-IS suffix sorting (cleanly independent of `bzip2`'s
    block-specific BWT so `lib/bio` never touches `lib/compress` internals),
    Kasai $O(n)$ LCP construction, sampled FM-index checkpoints (`occSampleRate`
    default `64`, `saSampleRate` default `32`) for compact memory and
    $O(|P|)$ backward search, plus pigeonhole k-split exact seeds verified by
    Myers edit distance (`fmSearchApprox`).
  - Exact PWM score-distribution DP discretizes log-odds scores to compute
    certified p-value cutoffs (`pwmThresholdForPValue`) matching `MEME`/`MOODS`.
- **Plan-7 Profile HMMs (`BioHmm`):**
  - All Forward/Backward/Viterbi/Baum–Welch DP transitions operate in log-space
    with numerically stable `logSumExp`, enforcing HMMER3 Plan-7 topology (no
    `D -> I` or `I -> D` transitions; `N -> B -> M_k -> E -> C` and multi-hit
    `E -> J -> B` loops), and exact HMMER3/f `.hmm` roundtrip parsing/formatting.

### 6. Population Genetics & Phylogenetics Numerical Guarantees (`BioPopGen`, `BioPhyloInfer`)

- **Exact Hardy–Weinberg Equilibrium (`BioPopGen.hweExact`):**
  Implements Wigginton, Cutler & Abecasis (2005) exact mid-point recurrence
  from the mode heterozygote count downward and upward in normalized ratios
  (avoiding factorial overflow even at $N > 10^6$ samples!), summing exact
  tail probabilities `<= P(n_AB)` and clamping to `[0.0, 1.0]`.
- **Felsenstein Pruning Maximum Likelihood (`BioPhyloInfer`):**
  - **Reversible Rate Matrix Exponentiation:** Every supported model (`JC69`,
    `K80`, `F81`, `HKY85`, `GTR`) has an analytical closed-form $P(t)$
    (`JC69`/`K80`/`F81`/`HKY85`) or exact symmetric similarity reduction
    $S = \Pi^{1/2} Q \Pi^{-1/2}$ diagonalized once via `LinAlg`'s symmetric
    Jacobi eigensolver (`GTR`), yielding $P(t) = \Pi^{-1/2} U e^{\Lambda t} U^T
    \Pi^{1/2}$ with exact machine-precision reversibility and zero matrix
    exponentiation drift!
  - **Yang (1994) Discrete $\Gamma_k + I$:** Computes $k$ equal-probability
    Gamma rate categories via `Dist`/`Special` regularized incomplete gamma
    quantiles normalized to mean `1.0`, combined with invariant site fraction
    $p_{\text{inv}}$.
  - **Underflow Prevention:** Per-node, per-site scaling factors track
    $\log \text{scale}_v$ at every internal post-order step so deep trees with
    thousands of taxa never underflow IEEE-754 `real`.
  - **Topology & Branch Optimization:** Uses 1D Brent optimization (`Optimize`)
    on branch lengths and model parameters ($\kappa$, $\alpha$, $p_{\text{inv}}$,
    GTR rates) interleaved with deterministic NNI / SPR hill-climbing,
    reporting exact log-likelihood, $\text{AIC} = 2k - 2\ell$, and
    $\text{BIC} = k \ln n - 2\ell$.

### 7. Security, DoS Limits & 16 MiB Fixed-Heap Bomb Proof (`lib/bio/@bomb-bound`)

`tests/runner/bio-bomb-bound.sml` runs inside a strict **16 MiB fixed VM heap**
(`--heap-size 16777216`) and must verify BOTH:
1. **12 Adversarial Bomb Classes Rejected Safely (`BioError` with `LimitExceeded`/`Format`/`Codec`/`Checksum`, zero OOM/crash):**
   1. BGZF decompression bomb (tiny compressed block chain inflating past `maxBgzfDecompressedBytes`).
   2. Standard GZIP bomb wrapped as FASTQ/VCF/GFF3 (`auto_reader` enforcing cumulative cap).
   3. Malformed BAM header declaring `n_ref = 2^30` or `l_text = 2^30` before allocation.
   4. BAM/SAM record declaring `n_cigar_op` / `l_seq` mismatch or oversized `B:` auxiliary array exceeding `maxRecordBytes`.
   5. CRAM slice declaring `num_records = 10^9` or malicious rANS/tok3/FQZComp decompression bomb inflating past `maxRecordBytes`.
   6. Corrupt `.bai`/`.csi`/`.tbi` declaring `n_bin = 10^8` exceeding `maxIndexBins`.
   7. Cyclic GFF3 `Parent` graph (`A -> B -> A`) and 10,000-deep nested GFF3 chain exceeding `maxTreeDepth`.
   8. Deeply nested Newick bomb (`((((...))))` depth 20,000) and recursive NEXUS comment bomb exceeding `maxTreeDepth`.
   9. BigWig/BigBed bomb declaring `zoomLevels = 65535` or ZLIB block inflating past `maxRecordBytes` / cyclic R-tree offset pointer.
   10. Oversized single-line FASTA/FASTQ/VCF line exceeding `maxLineBytes`.
   11. Dense pairwise alignment request with `m * n > maxAlignmentCells` rejected before matrix allocation.
   12. Truncated or CRC-corrupted BGZF/BAM/BCF/CRAM payloads rejected deterministically with `Checksum` or `Format`.
2. **$O(1)$-Memory Fixed-Heap Streaming Proofs (>1,000,000 Records in 16 MiB Heap):**
   - Stream **1,000,000 FASTQ reads** through `BioFastq.openReader` -> `BioFastq.summarizeReader` (and BGZF roundtrip) without exceeding 16 MiB heap.
   - Stream **1,000,000 BAM records** through `BioBam.openWriter` -> `BioBam.openReader` -> `BioBam.computeFlagstat` -> `BioPileup` without exceeding 16 MiB heap.
   - Stream **1,000,000 VCF/BCF records** through `BioBcf.openWriter` -> `BioBcf.openReader` -> `BioPopGen` without exceeding 16 MiB heap.

---

## Multi-Engine Conformance Runner (`bin/rune-external bioconf`)

`tests/runner/bioconf.sml` (wired into `tests/runner/external-main.sml` and
`Makefile`) validates `lib/bio` across three tiers and ten test groups:

- **CLI flags:**
  - `--no-oracle`: Runs Tier 1 offline KATs & adversarial bomb corpus only (always green with zero external tools).
  - Default mode: Runs Tier 1 + Tier 2 (live Python `numpy`/`scipy`/`zlib`) + every auto-detected Tier 3 tool, reporting `SKIP` for uninstalled optional tools.
  - `--require-oracles`: Fails if any Tier 3 reference oracle (`samtools`, `bcftools`, `bgzip`/`tabix`, `bedtools`, `python3-biopython`, `python3-pysam`, `python3-edlib`, `pyBigWig`/`bedGraphToBigWig`, `iqtree2`/`fasttree`) is missing.
  - `--bio-corpus DIR`: Runs extra read/roundtrip validation over user-supplied real genomic files in `DIR`.

| Group | Verified Surface | Tier 1 (Offline KATs) | Tier 2 (Python `numpy`/`scipy`/`zlib`) | Tier 3 (Live External Bio Oracles) |
|---|---|---|---|---|
| **G1: Sequences & Translation** | `BioSeq` (IUPAC, 2-bit/4-bit, 33 NCBI tables, ORFs, Phred, ntHash/minimizers) | All 33 NCBI tables + Refget MD5 KATs | Reference Python translation & Phred math | `python3-biopython` (`Bio.Seq`, `Bio.Data.CodonTable`) |
| **G2: BGZF, FASTA, FASTQ & `.fai`/`.gzi`** | `BioBgzf`, `BioFasta`, `BioFastq`, `BioIndex` | SAMv1 BGZF EOF & `.fai`/`.gzi` KATs | `gzip`/`zlib` multi-member BGZF byte check | `bgzip`, `samtools faidx`, `python3-pysam` (`FastaFile`/`FastxFile`) |
| **G3: SAM & BAM + `.bai`/`.csi`** | `BioSam`, `BioBam`, `BioIndex` | SAMv1 spec examples, long CIGAR `CG:B,I`, all aux tags | Binary layout assertions | Bidirectional `samtools view -b`, `samtools index`, `flagstat`, `idxstats`, `pysam.AlignmentFile` |
| **G4: CRAM 3.0 & CRAM 3.1 + `.crai`** | `BioCram`, `BioIndex` | Embedded rANS 4x8 / Nx16 / arith / FQZComp / tok3 vectors | CRC-32 & MD5 checks | Bidirectional `samtools view -C -O cram,version=3.0` and `version=3.1` + `samtools index` (`htslib`) |
| **G5: VCF 4.2–4.5 & BCF 2.2 + `.tbi`/`.csi`** | `BioVcf`, `BioBcf`, `BioIndex` | VCF 4.5 spec + Tan et al. left-norm KATs | — | Bidirectional `bcftools view -Ob`, `bcftools norm`, `bcftools index`, `tabix` |
| **G6: Intervals, BED, GFF3/GTF & GenBank** | `BioCoord`, `BioInterval`, `BioBed`, `BioGff`, `BioGenBank` | INSDC location AST + cyclic GFF3 KATs | Brute-force Python interval oracle | `bedtools` (`merge`, `intersect`, `subtract`, `complement`, `closest`, `window`, `coverage`, `jaccard`, `flank`, `slop`), `biopython` (`SeqIO` GenBank/EMBL) |
| **G7: BigWig & BigBed** | `BioBigWig` | BBI v4 LE/BE & zoom-level KATs | `zlib` block check | Bidirectional `pyBigWig` / UCSC `bedGraphToBigWig` + `bigWigToBedGraph` + `bedToBigBed` |
| **G8: Alignment, FM-Index, MSA & HMM** | `BioAlign`, `BioFmIndex`, `BioMsa`, `BioHmm` | BLOSUM/PAM/Karlin–Altschul/SA-IS/BWT/Plan-7 KATs | Python exact DP & `scipy` log-sum-exp checks | `python3-edlib` (exact edit distance + CIGAR across NW/HW/SHW), `biopython` (`AlignIO` Stockholm/Clustal/PHYLIP) |
| **G9: Pileup & Population Genetics / GWAS** | `BioPileup`, `BioPopGen` | Wigginton–Abecasis HWE & Tajima's $D$ KATs | `scipy.stats` OLS, Cochran–Armitage $\chi^2$, $\lambda_{GC}$, exact HWE | `samtools mpileup` depth/base cross-check |
| **G10: Phylogenetics & ML Inference** | `BioPhylo`, `BioPhyloXml`, `BioPhyloInfer` | Newick/NHX/BEAST/NEXUS/PhyloXML/JC69/K80/GTR KATs | `scipy.linalg.expm` exact GTR $P(t)$ & Felsenstein likelihood oracle | `biopython` (`Bio.Phylo` Newick/NEXUS/PhyloXML) & `iqtree2` / `fasttree` log-likelihood & RF agreement |

*(Ubuntu apt installation command for full Tier 3 local runs: `sudo apt-get install samtools bcftools tabix bedtools python3-biopython python3-pysam python3-edlib iqtree fasttree`.)*

---

## Standalone `RuneOnly` Examples (`examples/bio/`, `M20`)

Six complete, self-contained example projects wired into
[exampleprojects.sml](../../../tests/runner/exampleprojects.sml):

1. **`examples/bio/hts_sam_bam_cram_pipeline.build`** — Stream a synthetic
   FASTA reference + paired-end FASTQ reads, align with `BioAlign` (Myers +
   WFA), write coordinate-sorted BAM (`.bai`) AND CRAM 3.1 (`.crai`), run
   `BioBam.computeFlagstat` / `BioBam.idxstats`, run `BioPileup` diploid
   calling to emit normalized `BioVcf`/`BioBcf` (`.csi`), and verify exact
   record identity across SAM, BAM, and CRAM 3.1.
2. **`examples/bio/genome_intervals_and_bigwig.build`** — Parse GFF3 gene
   models, BED peaks, and GenBank features; extract spliced CDS proteins via
   `BioGff.extractCdsSeq` + `BioSeq.translate`; run `BioInterval`
   (`intersect`/`subtract`/`jaccard`/`coverage`); write and zoom-query a
   binary UCSC BigWig file (`BioBigWig`); and render a multi-track genome
   browser figure to SVG 2 & PNG via `lib/bio/viz` (`BioVizTrack`).
3. **`examples/bio/pangenome_gfa_and_debruijn.build`** — Assemble simulated
   reads into a compacted canonical de Bruijn graph (`lib/bio/graph`
   `BioGraphDebruijn`), emit GFA 1.0/1.1 (`BioGfa`), detect superbubbles and
   shortest walks over `lib/graph` (`BioGraphGfa`), and verify reconstructed
   contigs against the ground-truth sequence via `BioFmIndex`.
4. **`examples/bio/popgen_gwas_relational.build`** — Load a multi-sample VCF/BCF
   cohort, compute exact HWE, sliding-window $\pi$ / Tajima's $D$, pairwise
   $F_{ST}$, and GWAS hits (`BioPopGen`), join variants with GFF3 genes in
   `lib/relation` (`lib/bio/rel` `BioRel`), and render publication-grade
   Manhattan, Volcano, and Q-Q ($\lambda_{GC}$) plots via `lib/bio/viz`
   (`BioVizPlot`).
5. **`examples/bio/phylo_msa_ml_and_viz.build`** — Align homologous sequences
   with `BioAlign.progressiveMsa` (and score a conserved domain with a Plan-7
   `BioHmm`), build a Neighbor-Joining seed tree, infer a GTR+$\Gamma_4$+I
   Maximum Likelihood phylogeny with NNI/SPR and 100 bootstrap replicates
   (`BioPhyloInfer`), export Newick/NEXUS/PhyloXML (`BioPhylo`/`BioPhyloXml`),
   and render rectangular + circular bootstrap phylograms and an MSA Shannon
   sequence logo via `lib/bio/viz` (`BioVizPhylo`, `BioVizPlot`).
6. **`examples/bio/motif_fmindex_dotplot.build`** — Build a sampled `BioFmIndex`
   over a multi-contig genome, perform exact backward search and approximate
   seed-and-extend search, scan transcription-factor binding sites with exact
   DP p-value calibration (`BioFmIndex.scanPwm`), and plot a pairwise inversion
   dotplot via `lib/bio/viz` (`BioVizPlot.dotplot`).

---

## Repository Wiring Checklist (`M20`)

- **`Makefile`:** Add `DOCS_BIO`, `DOCS_BIO_VIZ`, `DOCS_BIO_GRAPH`,
  `DOCS_BIO_REL`, register all four in `docs` / `check-docs` and the
  `--overview` `--library-page` list under `Area: Science and engineering`, and add
  `test-bio` / `bioconf` convenience targets.
- **`AGENTS.md`:** Append `lib/bio`, `lib/bio/viz`, `lib/bio/graph`,
  `lib/bio/rel`, and `examples/bio/` to the `RuneOnly` library list citing
  `docs/plans/lib/bio.md` (`D2`).
- **`tests/runner/`:**
  - `components.tsv`: register `bio`, `bio/viz`, `bio/graph`, `bio/rel`
    components with their dependency edges.
  - `tools.sml`: register `tests/lib/bio/*`, `lib/bio/@bomb-bound`, and
    `examples/bio/*`.
  - `exampleprojects.sml`: register all 6 `RuneOnly` examples in
    `examples/bio/`.
  - `external-main.sml`: wire `bin/rune-external bioconf` -> `BioConf.run`.
- **Documentation (`make docs && make check-docs`):**
  Generate and commit `docs/lib/{bio,bio-viz,bio-graph,bio-rel}/`, refreshed
  `docs/lib/README.md` (with `## Science and engineering`), `docs/lib/depends.md`, and
  `docs/lib/index/*.md`.
- **Untouched invariants:** `lib/basis/`, `lib/collections/`, `lib/binary/`,
  `lib/unicode/`, `lib/digest/`, `lib/compress/`, `lib/io/`, `lib/math/`,
  `lib/graph/`, `lib/relation/`, `lib/compiler/`, `*.plan`, and
  `tests/runner/libhosts.sml` remain 100% untouched.

---

## Library Structure & Verified Verbatim SML '97 Signatures (`37` Public Signatures)

All four `library.build` headers and all 37 verbatim `*_sig.sml` files below
passed `RUNE_LINT=2 bin/rune --basis-check` and `bin/runedoc --library` with
**0 errors and 0 warnings** (`110` generated pages).

### Part 1: `lib/bio` (`30` Sealed Demand-Loaded Core Modules)

#### `lib/bio/library.build`

```sml
(* Pure Standard ML '97 bioinformatics, genomics, alignment, and phylogenetics
   library (docs/plans/lib/bio.md). Rune-only (AGENTS.md). *)
requires binary collections unicode checksum digest compress io math random pretty json xml end
exports (signature BIO_ERROR, structure BioError,
         signature BIO_LIMITS, structure BioLimits,
         signature BIO_COORD, structure BioCoord,
         signature BIO_SEQ, structure BioSeq,
         signature BIO_BGZF, structure BioBgzf,
         signature BIO_INDEX, structure BioIndex,
         signature BIO_FASTA, structure BioFasta,
         signature BIO_FASTQ, structure BioFastq,
         signature BIO_INTERVAL, structure BioInterval,
         signature BIO_BED, structure BioBed,
         signature BIO_GFF, structure BioGff,
         signature BIO_BIGWIG, structure BioBigWig,
         signature BIO_GENBANK, structure BioGenBank,
         signature BIO_SAM, structure BioSam,
         signature BIO_BAM, structure BioBam,
         signature BIO_CRAM, structure BioCram,
         signature BIO_VCF, structure BioVcf,
         signature BIO_BCF, structure BioBcf,
         signature BIO_PAF, structure BioPaf,
         signature BIO_GFA, structure BioGfa,
         signature BIO_MSA, structure BioMsa,
         signature BIO_ALIGN, structure BioAlign,
         signature BIO_FM_INDEX, structure BioFmIndex,
         signature BIO_HMM, structure BioHmm,
         signature BIO_PILEUP, structure BioPileup,
         signature BIO_POPGEN, structure BioPopGen,
         signature BIO_PHYLO, structure BioPhylo,
         signature BIO_PHYLO_XML, structure BioPhyloXml,
         signature BIO_PHYLO_INFER, structure BioPhyloInfer,
         signature BIO_PRETTY, structure BioPretty)
annotate "demand" in
  bio_error_sig.sml       bio_error.sml
  bio_limits_sig.sml      bio_limits.sml
  bio_coord_sig.sml       bio_coord.sml
  bio_seq_sig.sml         bio_seq.sml
  bio_bgzf_sig.sml        bio_bgzf.sml
  bio_index_sig.sml       bio_index.sml
  bio_fasta_sig.sml       bio_fasta.sml
  bio_fastq_sig.sml       bio_fastq.sml
  bio_interval_sig.sml    bio_interval.sml
  bio_bed_sig.sml         bio_bed.sml
  bio_gff_sig.sml         bio_gff.sml
  bio_bigwig_sig.sml      bio_bigwig.sml
  bio_genbank_sig.sml     bio_genbank.sml
  bio_sam_sig.sml         bio_sam.sml
  bio_bam_sig.sml         bio_bam.sml
  bio_cram_sig.sml        bio_cram.sml
  bio_vcf_sig.sml         bio_vcf.sml
  bio_bcf_sig.sml         bio_bcf.sml
  bio_paf_sig.sml         bio_paf.sml
  bio_gfa_sig.sml         bio_gfa.sml
  bio_msa_sig.sml         bio_msa.sml
  bio_align_sig.sml       bio_align.sml
  bio_fm_index_sig.sml    bio_fm_index.sml
  bio_hmm_sig.sml         bio_hmm.sml
  bio_pileup_sig.sml      bio_pileup.sml
  bio_popgen_sig.sml      bio_popgen.sml
  bio_phylo_sig.sml       bio_phylo.sml
  bio_phylo_xml_sig.sml   bio_phylo_xml.sml
  bio_phylo_infer_sig.sml bio_phylo_infer.sml
  bio_pretty_sig.sml      bio_pretty.sml
end
```

#### `BIO_ERROR` (`lib/bio/bio_error_sig.sml`)

```sml
(* Structured bioinformatics error diagnostics and strict/lenient parsing modes
   shared across all `lib/bio` codecs, indexes, and analysis engines.

   Area: Science and engineering *)
signature BIO_ERROR =
sig
  (* ---- Types & Exceptions ---- *)

  (* Structured failure category identifying why a bioinformatics operation failed. *)
  datatype kind =
      Io                (* Underlying file or stream I/O failure. *)
    | Format            (* Malformed syntax, truncated record, or header violation. *)
    | Codec             (* Compression, BGZF, rANS, FQZComp, or binary encoding failure. *)
    | Checksum          (* CRC-32, MD5, or sequence digest mismatch. *)
    | Coordinate        (* Invalid genomic coordinate, negative span, or out-of-bounds offset. *)
    | LimitExceeded     (* Pre-allocation or streaming DoS resource cap exceeded. *)
    | Alphabet          (* Invalid nucleotide, amino acid, IUPAC, or Phred quality symbol. *)
    | Index             (* Corrupt or incompatible `.fai`, `.gzi`, `.bai`, `.csi`, `.tbi`, or `.crai` index. *)
    | ReferenceMismatch (* External or embedded reference sequence missing or MD5-mismatched. *)
    | InvalidArgument   (* Domain error in caller-supplied parameters or matrices. *)
    | Unsupported       (* Unsupported format version or optional feature. *)

  (* Diagnostic payload attached to `BioError`. *)
  type info = {
    kind : kind,
    code : string,
    message : string,
    source : string option,
    line : int option,
    offset : IntInf.int option
  }

  (* Strictness policy for text and binary parsers. *)
  datatype parse_mode =
      Strict   (* Enforce specification invariants and reject ambiguous or malformed records. *)
    | Lenient  (* Tolerate benign real-world tool quirks while still enforcing `BioLimits.limits`. *)

  (* Single structured exception raised across all `lib/bio` modules. *)
  exception BioError of info

  (* ---- Constructors & Formatting ---- *)

  (* `make {kind, code, message, source, line, offset}` constructs an error `info` record. *)
  val make : {
    kind : kind,
    code : string,
    message : string,
    source : string option,
    line : int option,
    offset : IntInf.int option
  } -> info

  (* `fail info` raises `BioError info`.

     Raises: `BioError` always with `info`. *)
  val fail : info -> 'a

  (* `kindName k` returns the canonical uppercase ASCII name of `k`. *)
  val kindName : kind -> string

  (* `format info` formats `info` into a single-line human-readable diagnostic string. *)
  val format : info -> string
end
```

#### `BIO_LIMITS` (`lib/bio/bio_limits_sig.sml`)

```sml
(* Pre-allocation and streaming resource caps guarding every `lib/bio` parser,
   decompressor, alignment matrix, and tree reader against adversarial inputs.

   Area: Science and engineering *)
signature BIO_LIMITS =
sig
  (* ---- Types ---- *)

  (* Resource-cap configuration checked before allocations and during streaming. *)
  type limits = {
    maxSequenceBytes : IntInf.int option,          (* Maximum single sequence length in bytes. *)
    maxRecordBytes : IntInf.int option,            (* Maximum uncompressed size of one record. *)
    maxLineBytes : int option,                     (* Maximum single text line length in bytes. *)
    maxHeaderBytes : IntInf.int option,            (* Maximum total header size in bytes. *)
    maxBgzfDecompressedBytes : IntInf.int option,  (* Cumulative BGZF/GZIP decompressed cap across a stream. *)
    maxCramSliceRecords : int option,              (* Maximum records per CRAM slice. *)
    maxIndexBins : int option,                     (* Maximum bins or chunks decoded from an index file. *)
    maxTreeDepth : int option,                     (* Maximum nesting depth for Newick, NEXUS, PhyloXML, or GFF3 hierarchies. *)
    maxAlignmentCells : IntInf.int option,         (* Maximum DP cell budget `m * n` for dense pairwise alignment. *)
    maxBigWigZoomLevels : int option,              (* Maximum zoom levels permitted in a BigWig/BigBed header. *)
    maxAuxTags : int option                        (* Maximum auxiliary tags per SAM/BAM/CRAM/PAF/GFA record. *)
  }

  (* ---- Presets & Validation ---- *)

  (* Balanced default limits suitable for production genomics workloads while stopping bomb payloads. *)
  val defaultLimits : limits

  (* Tighter limits intended for untrusted network or user-submitted inputs. *)
  val strictLimits : limits

  (* Uncapped limits (`NONE` everywhere) for trusted local corpora where callers accept full allocation. *)
  val unlimited : limits

  (* `validate lim` verifies that every configured cap in `lim` is strictly positive.

     Raises: `BioError.BioError` with `InvalidArgument` if any limit is zero or negative. *)
  val validate : limits -> unit
end
```

#### `BIO_COORD` (`lib/bio/bio_coord_sig.sml`)

```sml
(* Type-safe 64-bit genomic positions, spans, strands, and regions.

   Internally every coordinate is validated `Int64.int` 0-based half-open
   `[start, stop)` (supporting chromosomes larger than 2^30 bp even on 31-bit
   `int` hosts and zero-length insertion points `[p, p)`). Construction and
   extraction always require explicit naming of the coordinate convention
   (`ZeroHalfOpen` vs `OneClosed`) to prevent off-by-one format mismatches.

   Area: Science and engineering *)
signature BIO_COORD =
sig
  (* ---- Types ---- *)

  (* Genomic strand orientation. *)
  datatype strand =
      Plus       (* Forward / Watson `+` strand. *)
    | Minus      (* Reverse / Crick `-` strand. *)
    | Unstranded (* Strand unknown or inapplicable (`.`). *)

  (* Validated non-negative 0-based `Int64.int` coordinate. *)
  eqtype pos

  (* Validated 0-based half-open interval `[start, stop)` with `0 <= start <= stop`. *)
  eqtype span

  (* Named genomic region pairing contig/chromosome `chrom`, `span`, and `strand`. *)
  eqtype region

  (* ---- Position Conversions ---- *)

  (* `posFromZero p` wraps 0-based coordinate `p >= 0`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 0`. *)
  val posFromZero : Int64.int -> pos

  (* `posFromOne p` converts 1-based coordinate `p >= 1` to internal 0-based `p - 1`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 1`. *)
  val posFromOne : Int64.int -> pos

  (* `posToZero p` returns the 0-based `Int64.int` value of `p`. *)
  val posToZero : pos -> Int64.int

  (* `posToOne p` returns the 1-based `Int64.int` value `posToZero p + 1`. *)
  val posToOne : pos -> Int64.int

  (* ---- Span Constructors & Accessors ---- *)

  (* `fromZeroHalfOpen {start, stop}` builds a validated `[start, stop)` span.

     Raises: `BioError.BioError` with `Coordinate` if `start < 0` or `stop < start`. *)
  val fromZeroHalfOpen : {start : Int64.int, stop : Int64.int} -> span

  (* `fromOneClosed {start, stop}` converts 1-based closed `[start, stop]` into `[start - 1, stop)`.

     Raises: `BioError.BioError` with `Coordinate` if `start < 1` or `stop < start`. *)
  val fromOneClosed : {start : Int64.int, stop : Int64.int} -> span

  (* `pointZero p` creates a zero-length insertion span `[p, p)` at 0-based offset `p`.

     Raises: `BioError.BioError` with `Coordinate` if `p < 0`. *)
  val pointZero : Int64.int -> span

  (* `toZeroHalfOpen s` returns `{start, stop}` in 0-based half-open coordinates. *)
  val toZeroHalfOpen : span -> {start : Int64.int, stop : Int64.int}

  (* `toOneClosed s` returns `SOME {start, stop}` in 1-based closed coordinates, or `NONE` if `s` has zero length. *)
  val toOneClosed : span -> {start : Int64.int, stop : Int64.int} option

  (* `spanLength s` returns `stop - start >= 0`. *)
  val spanLength : span -> Int64.int

  (* `isEmptySpan s` is `true` iff `spanLength s = 0`. *)
  val isEmptySpan : span -> bool

  (* `spanOverlaps (a, b)` is `true` iff `a` and `b` share at least one base (or coincide for zero-length points). *)
  val spanOverlaps : span * span -> bool

  (* `spanContains (outer, inner)` is `true` iff `outer` encloses `inner`. *)
  val spanContains : span * span -> bool

  (* `spanDistance (a, b)` returns `0` when overlapping/adjacent or the positive gap bases between `a` and `b`. *)
  val spanDistance : span * span -> Int64.int

  (* `spanIntersect (a, b)` returns the intersection span when `a` and `b` overlap, or `NONE`. *)
  val spanIntersect : span * span -> span option

  (* `compareSpan (a, b)` compares `a` and `b` lexicographically by `(start, stop)`. *)
  val compareSpan : span * span -> order

  (* ---- Regions & Text Formatting ---- *)

  (* `makeRegion {chrom, span, strand}` constructs a validated genomic region.

     Raises: `BioError.BioError` with `Coordinate` if `chrom` is empty. *)
  val makeRegion : {chrom : string, span : span, strand : strand} -> region

  (* `regionChrom r` returns the chromosome or contig name of `r`. *)
  val regionChrom : region -> string

  (* `regionSpan r` returns the `span` of `r`. *)
  val regionSpan : region -> span

  (* `regionStrand r` returns the `strand` of `r`. *)
  val regionStrand : region -> strand

  (* `regionLength r` returns `spanLength (regionSpan r)`. *)
  val regionLength : region -> Int64.int

  (* `regionOverlaps {strandAware} (a, b)` checks whether `a` and `b` overlap on the same contig (and strand if `strandAware`). *)
  val regionOverlaps : {strandAware : bool} -> region * region -> bool

  (* `compareRegion (a, b)` orders regions by `(chrom, span, strand)`. *)
  val compareRegion : region * region -> order

  (* `parseRegion s` parses HTSlib 1-based closed region strings (`"chr1"`, `"chr1:100-200"`, `"chr1:100"`, `"chr1:100-200:+"`).

     Raises: `BioError.BioError` with `Coordinate` on malformed region syntax. *)
  val parseRegion : string -> {chrom : string, span : span option, strand : strand}

  (* `formatRegion r` formats `r` as a 1-based closed HTSlib region string (`"chr1:100-200"`). *)
  val formatRegion : region -> string

  (* `strandToChar s` maps `Plus` to #"+" , `Minus` to #"-", and `Unstranded` to #".". *)
  val strandToChar : strand -> char

  (* `strandFromChar c` parses #"+", #"-", or #"." into a `strand`.

     Raises: `BioError.BioError` with `Coordinate` on any other character. *)
  val strandFromChar : char -> strand
end
```

#### `BIO_SEQ` (`lib/bio/bio_seq_sig.sml`)

```sml
(* Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, compact
   2-bit DNA and 4-bit BAM encodings, Phred quality vectors, all 33 NCBI
   genetic code tables, ORF finding, and k-mer / ntHash / minimizer / syncmer
   extraction.

   Area: Science and engineering *)
signature BIO_SEQ =
sig
  (* ---- Types ---- *)

  (* Biological sequence alphabet classification. *)
  datatype alphabet =
      Dna      (* IUPAC DNA alphabet (`A,C,G,T,R,Y,S,W,K,M,B,D,H,V,N,-,.`). *)
    | Rna      (* IUPAC RNA alphabet (`A,C,G,U,R,Y,S,W,K,M,B,D,H,V,N,-,.`). *)
    | Protein  (* Extended IUPAC protein alphabet (`20` standard + `B,Z,J,U,O,X,*,-,.`). *)
    | Custom   (* Unconstrained printable ASCII symbol sequence. *)

  (* Quality score ASCII offset convention. *)
  datatype qual_encoding =
      Phred33  (* Sanger / Illumina 1.8+ `Q + 33` (`!`..`~`). *)
    | Phred64  (* Legacy Illumina 1.3-1.7 `Q + 64` (`@`..`~`). *)
    | Solexa64 (* Legacy Solexa log-odds quality encoding (`;`..`~`). *)

  (* An immutable unboxed byte-backed biological sequence tagged with its alphabet. *)
  type seq

  (* Compact 2-bit packed unambiguous DNA sequence (`A=0, C=1, G=2, T=3`, 4 bases/byte). *)
  type dna2bit

  (* Immutable Phred quality vector storing raw numeric quality scores `0..93`. *)
  type qual

  (* NCBI genetic code translation table descriptor (`id` in `1..33`, e.g., `1` Standard, `2` Vertebrate Mitochondrial, `11` Bacterial). *)
  type genetic_code

  (* Open reading frame discovered by `findOrfs`. *)
  type orf = {
    frame : int,             (* Reading frame: `+1, +2, +3, ~1, ~2, ~3`. *)
    span : BioCoord.span,    (* 0-based half-open nucleotide span on the forward reference strand. *)
    strand : BioCoord.strand,
    protein : seq,           (* Translated amino-acid sequence. *)
    hasStop : bool           (* `true` if terminated by an in-frame stop codon. *)
  }

  (* Canonical or strand-specific k-mer extracted with its 0-based start position. *)
  type kmer_hit = {
    pos : int,               (* 0-based start offset in the source sequence. *)
    hash : Word64.word,      (* 64-bit hash (2-bit code or ntHash value). *)
    code : Word64.word,      (* Packed 2-bit k-mer value (for `k <= 32`). *)
    isReverse : bool         (* `true` if the canonical representative came from the reverse complement. *)
  }

  (* Base/residue composition summary of a sequence. *)
  type composition = {
    length : int,
    counts : (char * int) list,
    gcContent : real,
    nFraction : real,
    cpgObservedExpected : real
  }

  (* ---- Sequence Construction & Conversion ---- *)

  (* `fromString alpha s` validates and constructs an uppercase canonical `seq` under `alpha`.

     Raises: `BioError.BioError` with `Alphabet` if `s` contains symbols outside `alpha`. *)
  val fromString : alphabet -> string -> seq

  (* `fromBytes alpha bv` validates and constructs a `seq` directly from raw ASCII bytes `bv`.

     Raises: `BioError.BioError` with `Alphabet` on invalid symbols. *)
  val fromBytes : alphabet -> Word8Vector.vector -> seq

  (* `fromStringLenient alpha s` strips ASCII whitespace and normalizes case before validating under `alpha`.

     Raises: `BioError.BioError` with `Alphabet` on non-whitespace symbols outside `alpha`. *)
  val fromStringLenient : alphabet -> string -> seq

  (* `alphabetOf s` returns the `alphabet` tag of `s`. *)
  val alphabetOf : seq -> alphabet

  (* `length s` returns the number of symbols in `s` in O(1) time. *)
  val length : seq -> int

  (* `sub (s, i)` returns the symbol at 0-based index `i`.

     Raises: `Subscript` if `i < 0` or `i >= length s`. *)
  val sub : seq * int -> char

  (* `slice (s, start, len)` returns the O(1)-copied subsequence of length `len` starting at `start`.

     Raises: `Subscript` if out of bounds. *)
  val slice : seq * int * int -> seq

  (* `concat (alpha, seqs)` concatenates `seqs`, verifying alphabet compatibility with `alpha`.

     Raises: `BioError.BioError` with `Alphabet` if any sequence alphabet differs from `alpha`. *)
  val concat : alphabet * seq list -> seq

  (* `toString s` returns the ASCII string representation of `s`. *)
  val toString : seq -> string

  (* `toBytes s` returns the backing `Word8Vector.vector` of `s`. *)
  val toBytes : seq -> Word8Vector.vector

  (* ---- IUPAC, Complement, Transcription & Translation ---- *)

  (* `iupacMatches (a, b)` is `true` iff IUPAC nucleotide codes `a` and `b` share at least one concrete base. *)
  val iupacMatches : char * char -> bool

  (* `complement s` returns the IUPAC-aware base-wise complement of DNA or RNA sequence `s`.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna` or `Rna`. *)
  val complement : seq -> seq

  (* `reverseComplement s` returns the IUPAC-aware reverse complement of DNA or RNA sequence `s`.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna` or `Rna`. *)
  val reverseComplement : seq -> seq

  (* `transcribe s` converts DNA (`T` -> `U`) into an `Rna` sequence.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna`. *)
  val transcribe : seq -> seq

  (* `backTranscribe s` converts RNA (`U` -> `T`) into a `Dna` sequence.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Rna`. *)
  val backTranscribe : seq -> seq

  (* `geneticCode id` returns the NCBI genetic code table with numeric identifier `id`.

     Raises: `BioError.BioError` with `InvalidArgument` if `id` is not a defined NCBI table. *)
  val geneticCode : int -> genetic_code

  (* `standardCode` is NCBI genetic code table `1` (The Standard Code). *)
  val standardCode : genetic_code

  (* `geneticCodeInfo gc` returns `{id, name}` for `gc`. *)
  val geneticCodeInfo : genetic_code -> {id : int, name : string}

  (* `translate {code, toStop, cds} s` translates DNA or RNA `s` into a `Protein` sequence.

     Raises: `BioError.BioError` with `Alphabet` or `Format` if `cds = true` and start/stop/frame checks fail. *)
  val translate : {code : genetic_code, toStop : bool, cds : bool} -> seq -> seq

  (* `findOrfs {code, minAminoAcids, bothStrands, requireStart} s` discovers open reading frames across 3 or 6 frames. *)
  val findOrfs : {
    code : genetic_code,
    minAminoAcids : int,
    bothStrands : bool,
    requireStart : bool
  } -> seq -> orf list

  (* `composition s` computes per-symbol frequencies, GC fraction, N fraction, and CpG O/E ratio. *)
  val composition : seq -> composition

  (* ---- Compact 2-Bit DNA & 4-Bit BAM Packing ---- *)

  (* `packDna2Bit s` packs unambiguous `A/C/G/T` DNA into 2 bits per base.

     Raises: `BioError.BioError` with `Alphabet` if `s` contains non-ACGT symbols. *)
  val packDna2Bit : seq -> dna2bit

  (* `unpackDna2Bit d` unpacks `d` back into a `Dna` sequence. *)
  val unpackDna2Bit : dna2bit -> seq

  (* `dna2BitLength d` returns the base count of `d`. *)
  val dna2BitLength : dna2bit -> int

  (* `packBam4Bit s` encodes a DNA sequence into SAMv1 4-bit big-endian nibbles (`=ACMGRSVTWYHKDBN`). *)
  val packBam4Bit : seq -> Word8Vector.vector

  (* `unpackBam4Bit (bytes, baseCount)` decodes `baseCount` SAMv1 4-bit nibbles into a `Dna` sequence.

     Raises: `BioError.BioError` with `Format` if `bytes` has fewer than `(baseCount + 1) div 2` bytes. *)
  val unpackBam4Bit : Word8Vector.vector * int -> seq

  (* ---- Phred Quality Scores ---- *)

  (* `qualFromString enc s` decodes ASCII quality string `s` under `enc`.

     Raises: `BioError.BioError` with `Alphabet` if any byte lies outside the valid range for `enc`. *)
  val qualFromString : qual_encoding -> string -> qual

  (* `qualFromPhred v` wraps raw numeric Phred scores `0..93`.

     Raises: `BioError.BioError` with `Alphabet` if any score exceeds `93`. *)
  val qualFromPhred : Word8Vector.vector -> qual

  (* `qualToString enc q` formats `q` into an ASCII quality string under `enc`. *)
  val qualToString : qual_encoding -> qual -> string

  (* `qualToPhred q` returns the raw numeric Phred byte vector of `q`. *)
  val qualToPhred : qual -> Word8Vector.vector

  (* `qualLength q` returns the number of quality scores in `q`. *)
  val qualLength : qual -> int

  (* `phredToErrorProb q` returns `10^(-q / 10)` for Phred score `q`. *)
  val phredToErrorProb : int -> real

  (* `errorProbToPhred p` converts error probability `p in (0, 1]` to a clamped Phred score `0..93`. *)
  val errorProbToPhred : real -> int

  (* `meanQual q` computes the Phred-scale mean quality (averaging in error-probability space). *)
  val meanQual : qual -> real

  (* `expectedErrors q` returns the sum of per-base error probabilities across `q`. *)
  val expectedErrors : qual -> real

  (* `trimMott {cutoff} q` computes the Mott quality-trimming `[start, stop)` interval used by `bwa`/`cutadapt`. *)
  val trimMott : {cutoff : int} -> qual -> int * int

  (* ---- K-mers, ntHash, Minimizers & Syncmers ---- *)

  (* `kmers {k, canonical} s` extracts valid ACGT `k`-mers (`1 <= k <= 32`), skipping spans containing `N`/ambiguous bases.

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1` or `k > 32`. *)
  val kmers : {k : int, canonical : bool} -> seq -> kmer_hit vector

  (* `ntHash {k, canonical} s` computes rolling 64-bit cyclic-polynomial ntHash values for all valid `k`-mers (`k >= 1`).

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1`. *)
  val ntHash : {k : int, canonical : bool} -> seq -> kmer_hit vector

  (* `minimizers {k, w, canonical} s` extracts `(w, k)`-minimizers in O(n) via a monotonic deque over ntHash.

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1` or `w < 1`. *)
  val minimizers : {k : int, w : int, canonical : bool} -> seq -> kmer_hit vector

  (* `openSyncmers {k, s, t, canonical} seq` extracts open `(k, s, t)`-syncmers (`1 <= s < k`, `0 <= t <= k - s`).

     Raises: `BioError.BioError` with `InvalidArgument` if parameters violate bounds. *)
  val openSyncmers : {k : int, s : int, t : int, canonical : bool} -> seq -> kmer_hit vector
end
```

#### `BIO_BGZF` (`lib/bio/bio_bgzf_sig.sml`)

```sml
(* Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access
   codec, 64-bit virtual file offsets, `.gzi` index I/O, and transparent
   plain / GZIP / BGZF auto-detecting byte streams.

   Every BGZF block is an RFC 1952 GZIP member carrying the 6-byte `BC` extra
   subfield (`BSIZE = block_size - 1`) with uncompressed payload <= 65,536 bytes
   and compressed block size <= 65,536 bytes, terminated by the canonical 28-byte
   empty BGZF EOF marker.

   Area: Science and engineering *)
signature BIO_BGZF =
sig
  (* ---- Types ---- *)

  (* 64-bit BGZF virtual file offset: `(coffset << 16) | uoffset`. *)
  eqtype voffset

  (* Detected compression container format for auto-detecting readers. *)
  datatype stream_kind =
      Plain (* Uncompressed raw bytes. *)
    | Gzip  (* Standard RFC 1952 GZIP stream without BGZF `BC` subfield. *)
    | Bgzf  (* SAMv1 BGZF blocked GZIP stream supporting virtual-offset seeking. *)

  (* Single block mapping entry in a `.gzi` BGZF index. *)
  type gzi_entry = {
    compressedOffset : IntInf.int,
    uncompressedOffset : IntInf.int
  }

  (* Parsed `.gzi` BGZF random-access index. *)
  type gzi_index = {
    entries : gzi_entry vector
  }

  (* Mutable O(1)-memory BGZF reader supporting sequential reads and `seekVoffset`. *)
  type reader

  (* Mutable O(1)-memory BGZF writer tracking exact virtual offsets per write. *)
  type writer

  (* Mutable O(1)-memory transparent reader over plain, standard GZIP, or BGZF input. *)
  type auto_reader

  (* ---- Constants & Virtual Offsets ---- *)

  (* Maximum uncompressed bytes per BGZF block (`65536`). *)
  val maxBlockPayload : int

  (* Canonical 28-byte empty BGZF EOF marker block. *)
  val eofMarker : Word8Vector.vector

  (* `makeVoffset {coffset, uoffset}` packs compressed block offset `coffset` and intra-block offset `uoffset in 0..65535`.

     Raises: `BioError.BioError` with `Coordinate` if `coffset < 0`, `coffset >= 2^48`, or `uoffset` is out of range. *)
  val makeVoffset : {coffset : IntInf.int, uoffset : int} -> voffset

  (* `voffsetFromWord64 w` wraps raw 64-bit BGZF virtual offset `w`. *)
  val voffsetFromWord64 : Word64.word -> voffset

  (* `voffsetToWord64 v` returns the raw 64-bit encoding of `v`. *)
  val voffsetToWord64 : voffset -> Word64.word

  (* `voffsetCoffset v` extracts the 48-bit compressed block byte offset of `v`. *)
  val voffsetCoffset : voffset -> IntInf.int

  (* `voffsetUoffset v` extracts the 16-bit uncompressed intra-block byte offset of `v`. *)
  val voffsetUoffset : voffset -> int

  (* `compareVoffset (a, b)` compares virtual offsets in stream order. *)
  val compareVoffset : voffset * voffset -> order

  (* ---- Detection & One-Shot Helpers ---- *)

  (* `sniffKind prefix` inspects the leading header bytes to classify `Plain`, `Gzip`, or `Bgzf`. *)
  val sniffKind : Word8Vector.vector -> stream_kind

  (* `compress level data` compresses `data` into valid BGZF blocks terminated by `eofMarker`. *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress lim data` inflates all BGZF blocks in `data`, checking every CRC-32 and `maxBgzfDecompressedBytes`.

     Raises: `BioError.BioError` with `Codec`, `Checksum`, or `LimitExceeded`. *)
  val decompress : BioLimits.limits -> Word8Vector.vector -> Word8Vector.vector

  (* ---- Streaming & Random-Access BGZF Reader ---- *)

  (* `openReader lim src` opens a BGZF reader over seekable `ByteSource.source` `src` under caps `lim`.

     Raises: `BioError.BioError` if `src` does not begin with a valid BGZF block. *)
  val openReader : BioLimits.limits -> ByteSource.source -> reader

  (* `readBytes (r, n)` reads up to `n` uncompressed bytes from `r` (empty vector on EOF).

     Raises: `BioError.BioError` on corrupt blocks, CRC mismatch, or decompressed byte cap. *)
  val readBytes : reader * int -> Word8Vector.vector

  (* `readExact (r, n)` reads exactly `n` uncompressed bytes from `r`.

     Raises: `BioError.BioError` with `Format` if EOF occurs before `n` bytes are read. *)
  val readExact : reader * int -> Word8Vector.vector

  (* `readLine r` reads the next LF or CRLF terminated line (stripping line endings), or `NONE` at EOF.

     Raises: `BioError.BioError` with `LimitExceeded` if the line exceeds `#maxLineBytes`. *)
  val readLine : reader -> string option

  (* `currentVoffset r` returns the current BGZF virtual offset of `r`. *)
  val currentVoffset : reader -> voffset

  (* `seekVoffset (r, vo)` jumps `r` in O(1) directly to virtual offset `vo`.

     Raises: `BioError.BioError` with `Codec` or `Coordinate` if `vo` does not land on a valid BGZF block. *)
  val seekVoffset : reader * voffset -> unit

  (* `hasEofMarker r` checks in O(1) whether the underlying source ends with the 28-byte `eofMarker`. *)
  val hasEofMarker : reader -> bool

  (* `closeReader r` releases buffers and closes the underlying source (idempotent). *)
  val closeReader : reader -> unit

  (* ---- Streaming BGZF Writer ---- *)

  (* `openWriter {level, buildGzi} sink` opens a streaming BGZF writer writing to `sink`. *)
  val openWriter : {level : Deflate.level, buildGzi : bool} -> ByteSink.sink -> writer

  (* `writeBytes (w, bv)` appends uncompressed bytes `bv`, flushing BGZF blocks as needed. *)
  val writeBytes : writer * Word8Vector.vector -> unit

  (* `writeSlice (w, sl)` appends uncompressed slice `sl`. *)
  val writeSlice : writer * Word8VectorSlice.slice -> unit

  (* `writeString (w, s)` appends raw bytes of `s`. *)
  val writeString : writer * string -> unit

  (* `flushBlock w` forces the current buffered payload out as a complete BGZF block. *)
  val flushBlock : writer -> unit

  (* `writerVoffset w` returns the virtual offset where the next written byte will reside. *)
  val writerVoffset : writer -> voffset

  (* `finishWriter w` flushes any pending payload, emits `eofMarker`, closes `w`, and returns the built `.gzi` index when `buildGzi = true`. *)
  val finishWriter : writer -> gzi_index option

  (* ---- .gzi Index Codecs & Lookup ---- *)

  (* `decodeGzi bytes` parses a binary `.gzi` BGZF index.

     Raises: `BioError.BioError` with `Index` on malformed or non-monotonic entries. *)
  val decodeGzi : Word8Vector.vector -> gzi_index

  (* `encodeGzi idx` encodes `idx` to binary `.gzi` format. *)
  val encodeGzi : gzi_index -> Word8Vector.vector

  (* `buildGzi lim src` scans BGZF headers in `src` in O(1) memory to build a `.gzi` index. *)
  val buildGzi : BioLimits.limits -> ByteSource.source -> gzi_index

  (* `uncompressedToVoffset (idx, uoff)` maps an uncompressed 64-bit byte offset to its exact BGZF `voffset` via binary search.

     Raises: `BioError.BioError` with `Coordinate` if `uoff < 0`. *)
  val uncompressedToVoffset : gzi_index * IntInf.int -> voffset

  (* ---- Transparent Plain / GZIP / BGZF Auto-Detecting Reader ---- *)

  (* `openAutoReader lim src` detects `Plain`, `Gzip`, or `Bgzf` and returns a unified streaming reader. *)
  val openAutoReader : BioLimits.limits -> ByteSource.source -> auto_reader

  (* `autoKind r` returns the detected `stream_kind` of `r`. *)
  val autoKind : auto_reader -> stream_kind

  (* `autoReadBytes (r, n)` reads up to `n` uncompressed bytes from `r`. *)
  val autoReadBytes : auto_reader * int -> Word8Vector.vector

  (* `autoReadLine r` reads the next stripped text line from `r`, or `NONE` at EOF. *)
  val autoReadLine : auto_reader -> string option

  (* `autoClose r` closes `r` and its underlying `ByteSource.source`. *)
  val autoClose : auto_reader -> unit
end
```

#### `BIO_INDEX` (`lib/bio/bio_index_sig.sml`)

```sml
(* Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning
   math: `.fai` (FASTA index), `.bai` (BAM index), `.csi` (Coordinate-Sorted
   Index supporting >512 Mbp chromosomes), `.tbi` (Tabix generic BGZF index),
   and `.crai` (CRAM index).

   Area: Science and engineering *)
signature BIO_INDEX =
sig
  (* ---- Types ---- *)

  (* Single sequence entry in a `.fai` FASTA index. *)
  type fai_entry = {
    name : string,
    length : Int64.int,
    offset : IntInf.int,
    lineBases : int,
    lineBytes : int
  }

  (* Parsed `.fai` FASTA index. *)
  type fai = {
    entries : fai_entry vector
  }

  (* Contiguous BGZF virtual-offset chunk `[start, stop)`. *)
  type chunk = {
    start : BioBgzf.voffset,
    stop : BioBgzf.voffset
  }

  (* Single UCSC/HTSlib hierarchical bin with its sorted BGZF chunks. *)
  type bin = {
    binId : Word32.word,
    loffset : BioBgzf.voffset option, (* Set in CSI; `NONE` in BAI/TBI. *)
    chunks : chunk vector
  }

  (* Per-reference metadata stored in the pseudo-bin (`37450` in BAI/TBI or `(1 << (3 * depth + 3)) / 7` in CSI). *)
  type ref_meta = {
    unmappedBegin : BioBgzf.voffset,
    unmappedEnd : BioBgzf.voffset,
    mappedCount : Word64.word,
    unmappedCount : Word64.word
  }

  (* Per-reference index entry in a BAI, CSI, or TBI index. *)
  type ref_index = {
    bins : bin vector,
    linearOffsets : BioBgzf.voffset vector, (* Populated in BAI/TBI; empty in CSI. *)
    meta : ref_meta option
  }

  (* Tabix preset format flags stored in `.tbi` headers. *)
  datatype tbi_format =
      TbiGeneric  (* Generic tab-delimited format (`0`). *)
    | TbiSam      (* SAM format (`1`). *)
    | TbiVcf      (* VCF format (`2`). *)

  (* Parsed `.bai` BAM index. *)
  type bai = {
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Parsed `.csi` Coordinate-Sorted Index with arbitrary `minShift` and `depth`. *)
  type csi = {
    minShift : int,
    depth : int,
    aux : Word8Vector.vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Parsed `.tbi` Tabix index for BGZF-compressed BED, GFF3/GTF, SAM, and VCF files. *)
  type tbi = {
    format : tbi_format,
    zeroBasedHalfOpen : bool,
    seqCol : int,
    begCol : int,
    endCol : int,
    metaChar : char,
    skipLines : int,
    names : string vector,
    refs : ref_index vector,
    noCoordUnmapped : Word64.word option
  }

  (* Single slice entry in a `.crai` CRAM index. *)
  type crai_entry = {
    refId : int,              (* `-1` for unmapped slices, `-2` for multi-ref slices. *)
    alignStart : Int64.int,   (* 1-based alignment start (`0` when unmapped). *)
    alignSpan : Int64.int,    (* Alignment span (`0` when unmapped). *)
    containerOffset : IntInf.int,
    sliceOffset : IntInf.int,
    sliceLength : IntInf.int
  }

  (* Parsed `.crai` CRAM index. *)
  type crai = {
    entries : crai_entry vector
  }

  (* ---- Hierarchical Binning Math ---- *)

  (* `reg2bin {minShift, depth} span` returns the smallest CSI/BAI bin enclosing 0-based half-open `span`. *)
  val reg2bin : {minShift : int, depth : int} -> BioCoord.span -> Word32.word

  (* `reg2bins {minShift, depth} span` returns all CSI/BAI bin IDs overlapping `span`. *)
  val reg2bins : {minShift : int, depth : int} -> BioCoord.span -> Word32.word list

  (* `mergeChunks chunks` sorts and merges overlapping or adjacent BGZF chunks for minimal seeks. *)
  val mergeChunks : chunk list -> chunk list

  (* ---- .fai Codecs ---- *)

  (* `parseFai text` parses a tab-separated `.fai` FASTA index.

     Raises: `BioError.BioError` with `Index` on malformed lines. *)
  val parseFai : string -> fai

  (* `formatFai idx` formats `idx` as a canonical `.fai` file. *)
  val formatFai : fai -> string

  (* `findFai (idx, name)` looks up contig `name` in `idx`. *)
  val findFai : fai * string -> fai_entry option

  (* ---- .bai Codecs & Queries ---- *)

  (* `decodeBai lim bytes` decodes a binary `.bai` file (`BAI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeBai : BioLimits.limits -> Word8Vector.vector -> bai

  (* `encodeBai idx` serializes `idx` to binary `.bai` format. *)
  val encodeBai : bai -> Word8Vector.vector

  (* `queryBai (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`. *)
  val queryBai : bai * int * BioCoord.span -> chunk list

  (* ---- .csi Codecs & Queries ---- *)

  (* `decodeCsi lim bytes` decodes a BGZF-compressed binary `.csi` file (`CSI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeCsi : BioLimits.limits -> Word8Vector.vector -> csi

  (* `encodeCsi idx` serializes `idx` to BGZF-compressed `.csi` format. *)
  val encodeCsi : csi -> Word8Vector.vector

  (* `queryCsi (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`. *)
  val queryCsi : csi * int * BioCoord.span -> chunk list

  (* ---- .tbi Codecs & Queries ---- *)

  (* `decodeTbi lim bytes` decodes a BGZF-compressed `.tbi` Tabix index (`TBI\1`).

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeTbi : BioLimits.limits -> Word8Vector.vector -> tbi

  (* `encodeTbi idx` serializes `idx` to BGZF-compressed `.tbi` format. *)
  val encodeTbi : tbi -> Word8Vector.vector

  (* `queryTbi (idx, chrom, span)` returns merged BGZF chunks overlapping `(chrom, span)`. *)
  val queryTbi : tbi * string * BioCoord.span -> chunk list

  (* ---- .crai Codecs & Queries ---- *)

  (* `decodeCrai lim bytes` decodes a GZIP-compressed or plain `.crai` CRAM index.

     Raises: `BioError.BioError` with `Index` or `LimitExceeded`. *)
  val decodeCrai : BioLimits.limits -> Word8Vector.vector -> crai

  (* `encodeCrai idx` serializes `idx` to GZIP-compressed `.crai` format. *)
  val encodeCrai : crai -> Word8Vector.vector

  (* `queryCrai (idx, refId, span)` returns all CRAM slices overlapping `(refId, span)`. *)
  val queryCrai : crai * int * BioCoord.span -> crai_entry list
end
```

#### `BIO_FASTA` (`lib/bio/bio_fasta_sig.sml`)

```sml
(* Pure-SML FASTA streaming and indexed random-access reader/writer supporting
   plain, GZIP, and BGZF inputs, `.fai` + `.gzi` O(1) region fetching, and
   GA4GH Refget / SAM `@SQ M5` MD5 sequence digests.

   Area: Science and engineering *)
signature BIO_FASTA =
sig
  (* ---- Types ---- *)

  (* A single FASTA record pairing identifier, optional description, and sequence. *)
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq
  }

  (* Configuration for FASTA reading. *)
  type read_config = {
    alphabet : BioSeq.alphabet,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for FASTA writing. *)
  type write_config = {
    lineWidth : int option  (* `SOME 60` or `SOME 80` wraps sequence lines; `NONE` writes one line per record. *)
  }

  (* Mutable O(1)-memory streaming FASTA reader over plain, GZIP, or BGZF input. *)
  type reader

  (* Mutable O(1)-memory streaming FASTA writer. *)
  type writer

  (* Random-access indexed FASTA handle backed by `.fai` (and optional `.gzi` for BGZF FASTA). *)
  type indexed

  (* ---- Default Configs ---- *)

  (* Default DNA strict FASTA read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default FASTA write config wrapping lines at 60 bases. *)
  val defaultWriteConfig : write_config

  (* ---- Whole-Buffer & Streaming I/O ---- *)

  (* `parse cfg text` parses all FASTA records in `text` under `cfg`.

     Raises: `BioError.BioError` on malformed headers, invalid alphabet symbols, or exceeded limits. *)
  val parse : read_config -> string -> record list

  (* `format cfg recs` formats `recs` as a FASTA string under `cfg`. *)
  val format : write_config -> record list -> string

  (* `openReader cfg src` opens a streaming FASTA reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads and returns the next FASTA record, or `NONE` at EOF.

     Raises: `BioError.BioError` on format, alphabet, or limit errors. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter cfg sink` opens a streaming FASTA writer to `sink`. *)
  val openWriter : write_config -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one FASTA record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Indexed O(1) Random Access & Refget MD5 ---- *)

  (* `buildIndex lim src` scans plain or BGZF FASTA `src` in O(1) memory to produce its `.fai` (and `.gzi` if BGZF).

     Raises: `BioError.BioError` if sequence line widths are inconsistent (required by `.fai`). *)
  val buildIndex : BioLimits.limits -> ByteSource.source -> {
    fai : BioIndex.fai,
    gzi : BioBgzf.gzi_index option
  }

  (* `openIndexed cfg {source, fai, gzi}` opens an O(1) random-access FASTA reader.

     Raises: `BioError.BioError` if `source` is BGZF without `gzi` or if `source` is non-BGZF GZIP. *)
  val openIndexed : read_config -> {
    source : ByteSource.source,
    fai : BioIndex.fai,
    gzi : BioBgzf.gzi_index option
  } -> indexed

  (* `indexOf idx` returns the `.fai` table of `idx`. *)
  val indexOf : indexed -> BioIndex.fai

  (* `fetch (idx, region)` fetches the exact subsequence for `region`, reverse-complementing when `strand = Minus`.

     Raises: `BioError.BioError` with `Coordinate` or `Index` if the contig is missing or span exceeds contig length. *)
  val fetch : indexed * BioCoord.region -> BioSeq.seq

  (* `closeIndexed idx` releases handles associated with `idx`. *)
  val closeIndexed : indexed -> unit

  (* `seqMd5 s` computes the lowercase 32-hex SAM `@SQ M5` / GA4GH Refget MD5 digest (uppercase ASCII, whitespace stripped). *)
  val seqMd5 : BioSeq.seq -> string
end
```

#### `BIO_FASTQ` (`lib/bio/bio_fastq_sig.sml`)

```sml
(* Pure-SML FASTQ streaming reader/writer (plain, GZIP, and BGZF), synchronized
   paired-end I/O, quality-encoding detection, FastQC-style summary statistics,
   and read quality/adapter trimming.

   Area: Science and engineering *)
signature BIO_FASTQ =
sig
  (* ---- Types ---- *)

  (* A single FASTQ sequencing read pairing identifier, description, sequence, and qualities. *)
  type record = {
    id : string,
    description : string option,
    seq : BioSeq.seq,
    qual : BioSeq.qual
  }

  (* Configuration for FASTQ reading. *)
  type read_config = {
    alphabet : BioSeq.alphabet,
    qualEncoding : BioSeq.qual_encoding,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Per-cycle quality summary matching FastQC boxplots. *)
  type cycle_stats = {
    cycle : int,
    count : IntInf.int,
    mean : real,
    q10 : int,
    q25 : int,
    median : int,
    q75 : int,
    q90 : int
  }

  (* Aggregate read-set quality control summary computed in streaming memory. *)
  type qc_summary = {
    readCount : IntInf.int,
    totalBases : IntInf.int,
    minLength : int,
    maxLength : int,
    meanLength : real,
    gcFraction : real,
    q20Fraction : real,
    q30Fraction : real,
    perCycle : cycle_stats vector
  }

  (* Mutable O(1)-memory streaming FASTQ reader. *)
  type reader

  (* Mutable O(1)-memory streaming FASTQ writer. *)
  type writer

  (* Mutable O(1)-memory synchronized paired-end `(R1, R2)` FASTQ reader. *)
  type paired_reader

  (* ---- Default Configs & Detection ---- *)

  (* Default DNA Phred+33 strict FASTQ read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `detectQualEncoding recs` infers `Phred33`, `Phred64`, or `Solexa64` from raw quality byte ranges. *)
  val detectQualEncoding : string list -> BioSeq.qual_encoding option

  (* ---- Whole-Buffer & Streaming I/O ---- *)

  (* `parse cfg text` parses all FASTQ records in `text` under `cfg`.

     Raises: `BioError.BioError` on malformed 4-line records, sequence/quality length mismatches, or exceeded limits. *)
  val parse : read_config -> string -> record list

  (* `format enc recs` formats `recs` as FASTQ text under quality encoding `enc`. *)
  val format : BioSeq.qual_encoding -> record list -> string

  (* `openReader cfg src` opens a streaming FASTQ reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads the next FASTQ record, or `NONE` at EOF.

     Raises: `BioError.BioError` on syntax, alphabet, length-mismatch, or limit errors. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter enc sink` opens a streaming FASTQ writer encoding qualities under `enc`. *)
  val openWriter : BioSeq.qual_encoding -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one FASTQ record to `w`, verifying `seq` and `qual` lengths match.

     Raises: `BioError.BioError` with `Format` if `BioSeq.length (#seq item) <> BioSeq.qualLength (#qual item)`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Paired-End I/O, Trimming & QC ---- *)

  (* `openPairedReader cfg (src1, src2)` opens synchronized R1/R2 readers verifying matching read names (ignoring `/1` and `/2` suffixes). *)
  val openPairedReader : read_config -> ByteSource.source * ByteSource.source -> paired_reader

  (* `nextPair pr` reads the next synchronized `(r1, r2)` pair, or `NONE` if both streams hit EOF together.

     Raises: `BioError.BioError` with `Format` if one stream ends early or read IDs disagree. *)
  val nextPair : paired_reader -> (record * record) option

  (* `closePairedReader pr` closes both underlying readers. *)
  val closePairedReader : paired_reader -> unit

  (* `trimQuality {cutoff, minLength} item` applies Mott quality trimming and returns `NONE` if shorter than `minLength`. *)
  val trimQuality : {cutoff : int, minLength : int} -> record -> record option

  (* `summarizeReader r` streams all remaining reads from `r` in bounded memory and computes `qc_summary`. *)
  val summarizeReader : reader -> qc_summary
end
```

#### `BIO_INTERVAL` (`lib/bio/bio_interval_sig.sml`)

```sml
(* High-performance genomic interval indexing (Nested Containment Lists /
   Augmented Interval Lists) and `bedtools` / Bioconductor `GenomicRanges`
   interval set algebra over type-safe 64-bit `BioCoord.region` intervals.

   Area: Science and engineering *)
signature BIO_INTERVAL =
sig
  (* ---- Types ---- *)

  (* A genomic region paired with an arbitrary payload `'a`. *)
  type 'a entry = {
    region : BioCoord.region,
    data : 'a
  }

  (* Immutable per-chromosome Nested Containment List / AIList spatial index for O(log n + k) overlap queries. *)
  type 'a index

  (* Reference genome chromosome lengths dictionary used by `complement`, `flank`, `slop`, and `tile`. *)
  type genome_sizes = (string * Int64.int) list

  (* Summary statistics produced by `jaccard`. *)
  type jaccard_stats = {
    intersectionBases : IntInf.int,
    unionBases : IntInf.int,
    jaccard : real,
    nIntersections : int
  }

  (* Per-interval coverage summary produced by `coverage`. *)
  type 'a coverage_entry = {
    region : BioCoord.region,
    data : 'a,
    overlapCount : int,
    coveredBases : Int64.int,
    length : Int64.int,
    fraction : real
  }

  (* Nearest-neighbor result produced by `closest`. *)
  type ('a, 'b) closest_hit = {
    query : 'a entry,
    target : 'b entry,
    distance : Int64.int (* `0` for overlapping/adjacent intervals; signed when requested. *)
  }

  (* ---- Spatial Indexing ---- *)

  (* `empty` is an empty interval index. *)
  val empty : 'a index

  (* `build entries` builds a per-chromosome NCList/AIList index from `entries`. *)
  val build : 'a entry list -> 'a index

  (* `size idx` returns the total number of indexed intervals. *)
  val size : 'a index -> int

  (* `chroms idx` returns the sorted list of chromosome names present in `idx`. *)
  val chroms : 'a index -> string list

  (* `query {strandAware} (idx, reg)` returns all entries in `idx` overlapping `reg` in coordinate order. *)
  val query : {strandAware : bool} -> 'a index * BioCoord.region -> 'a entry list

  (* `countOverlaps {strandAware} (idx, reg)` counts overlaps with `reg` without allocating a result list. *)
  val countOverlaps : {strandAware : bool} -> 'a index * BioCoord.region -> int

  (* `nearest {strandAware} (idx, reg)` returns the closest entry on the same chromosome and its gap distance, or `NONE`. *)
  val nearest : {strandAware : bool} -> 'a index * BioCoord.region -> ('a entry * Int64.int) option

  (* ---- bedtools / GenomicRanges Set Algebra ---- *)

  (* `sort entries` sorts `entries` deterministically by `BioCoord.compareRegion`. *)
  val sort : 'a entry list -> 'a entry list

  (* `merge {maxDistance, strandAware} regs` merges overlapping or within-`maxDistance` intervals.

     Raises: `BioError.BioError` with `InvalidArgument` if `maxDistance < 0`. *)
  val merge : {maxDistance : Int64.int, strandAware : bool} -> BioCoord.region list -> BioCoord.region list

  (* `cluster {maxDistance, strandAware} entries` assigns 1-based cluster IDs to entries within `maxDistance`. *)
  val cluster : {maxDistance : Int64.int, strandAware : bool} -> 'a entry list -> (int * 'a entry) list

  (* `intersect {strandAware, minOverlapFracA, minOverlapFracB} (a, b)` computes all overlapping region intersections. *)
  val intersect : {
    strandAware : bool,
    minOverlapFracA : real option,
    minOverlapFracB : real option
  } -> 'a entry list * 'b entry list -> {
    overlap : BioCoord.region,
    left : 'a entry,
    right : 'b entry
  } list

  (* `subtract {strandAware} (a, b)` removes every base covered by `b` from each interval of `a`. *)
  val subtract : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> BioCoord.region list

  (* `complement (sizes, regs)` returns all intervals in `sizes` not covered by `regs`. *)
  val complement : genome_sizes * BioCoord.region list -> BioCoord.region list

  (* `closest {strandAware, ignoreOverlaps} (a, b)` finds the closest `b` interval(s) for each `a`. *)
  val closest : {strandAware : bool, ignoreOverlaps : bool} -> 'a entry list * 'b entry list -> ('a, 'b) closest_hit list

  (* `window {upstream, downstream, strandAware} (a, b)` returns all `(a, b)` pairs within `(upstream, downstream)` bp. *)
  val window : {
    upstream : Int64.int,
    downstream : Int64.int,
    strandAware : bool
  } -> 'a entry list * 'b entry list -> ('a entry * 'b entry) list

  (* `coverage {strandAware} (a, b)` computes per-interval overlap counts and base-level coverage depth of `a` by `b`. *)
  val coverage : {strandAware : bool} -> 'a entry list * 'b entry list -> 'a coverage_entry list

  (* `jaccard {strandAware} (a, b)` computes exact nucleotide Jaccard similarity between two interval sets. *)
  val jaccard : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> jaccard_stats

  (* `flank {sizes, left, right, strandAware} regs` computes upstream/downstream flanking regions clamped to chromosome bounds. *)
  val flank : {
    sizes : genome_sizes,
    left : Int64.int,
    right : Int64.int,
    strandAware : bool
  } -> BioCoord.region list -> BioCoord.region list

  (* `slop {sizes, left, right, strandAware} regs` expands intervals by `(left, right)` bp clamped to `sizes`. *)
  val slop : {
    sizes : genome_sizes,
    left : Int64.int,
    right : Int64.int,
    strandAware : bool
  } -> BioCoord.region list -> BioCoord.region list

  (* `shift {sizes, delta} regs` shifts intervals by signed `delta` bp clamped to `sizes`. *)
  val shift : {sizes : genome_sizes, delta : Int64.int} -> BioCoord.region list -> BioCoord.region list

  (* `tile {windowSize, stepSize} sizes` partitions chromosomes into fixed or sliding genomic windows.

     Raises: `BioError.BioError` with `InvalidArgument` if `windowSize <= 0` or `stepSize <= 0`. *)
  val tile : {windowSize : Int64.int, stepSize : Int64.int} -> genome_sizes -> BioCoord.region list
end
```

#### `BIO_BED` (`lib/bio/bio_bed_sig.sml`)

```sml
(* Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and
   broadPeak streaming and Tabix/CSI-indexed reader/writer over 0-based
   half-open `BioCoord.region` intervals.

   Area: Science and engineering *)
signature BIO_BED =
sig
  (* ---- Types ---- *)

  (* 8-bit RGB display color stored in BED9+ `itemRgb`. *)
  type rgb = {r : int, g : int, b : int}

  (* Single sub-exon block within a BED12 record (`start` is 0-based relative to record start). *)
  type block = {
    relStart : Int64.int,
    size : Int64.int
  }

  (* General BED3 through BED12 record with optional extra columns. *)
  type record = {
    region : BioCoord.region,
    name : string option,
    score : real option,
    thickSpan : BioCoord.span option,
    itemRgb : rgb option,
    blocks : block list option,
    extraFields : string list
  }

  (* Quantitative bedGraph interval record. *)
  type bedgraph_record = {
    region : BioCoord.region,
    value : real
  }

  (* ENCODE narrowPeak (BED6+4) ChIP-seq / ATAC-seq peak record. *)
  type narrow_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real,
    peakOffset : Int64.int option (* 0-based offset of summit from `start`, or `NONE` for `-1`. *)
  }

  (* ENCODE broadPeak (BED6+3) record. *)
  type broad_peak = {
    region : BioCoord.region,
    name : string,
    score : int,
    signalValue : real,
    pValue : real,
    qValue : real
  }

  (* Configuration for BED parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming BED reader (supports plain, GZIP, and BGZF). *)
  type reader

  (* Mutable O(1)-memory streaming BED writer. *)
  type writer

  (* ---- Default Config ---- *)

  (* Strict default BED read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* ---- BED3-12 I/O ---- *)

  (* `parse cfg text` parses BED3-12 records from `text`, skipping `track`/`browser`/`#` headers.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> record list

  (* `format recs` serializes `recs` as tab-delimited BED lines. *)
  val format : record list -> string

  (* `openReader cfg src` opens a streaming BED reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` returns the next BED record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* `openWriter sink` opens a streaming BED writer to `sink`. *)
  val openWriter : ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one BED record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- bedGraph, narrowPeak & broadPeak ---- *)

  (* `parseBedGraph cfg text` parses bedGraph signal intervals from `text`. *)
  val parseBedGraph : read_config -> string -> bedgraph_record list

  (* `formatBedGraph recs` formats `recs` as 4-column tab-delimited bedGraph text. *)
  val formatBedGraph : bedgraph_record list -> string

  (* `parseNarrowPeak cfg text` parses ENCODE narrowPeak records from `text`. *)
  val parseNarrowPeak : read_config -> string -> narrow_peak list

  (* `formatNarrowPeak recs` formats `recs` as 10-column narrowPeak text. *)
  val formatNarrowPeak : narrow_peak list -> string

  (* `parseBroadPeak cfg text` parses ENCODE broadPeak records from `text`. *)
  val parseBroadPeak : read_config -> string -> broad_peak list

  (* `formatBroadPeak recs` formats `recs` as 9-column broadPeak text. *)
  val formatBroadPeak : broad_peak list -> string

  (* ---- BED12 Expansion, Tabix Query & BioInterval Bridge ---- *)

  (* `expandBlocks item` expands a BED12 record's `blocks` into absolute genomic exon regions (or `[#region item]` if no blocks). *)
  val expandBlocks : record -> BioCoord.region list

  (* `toEntries recs` lifts BED records into `BioInterval.entry` values for interval algebra. *)
  val toEntries : record list -> record BioInterval.entry list

  (* `queryTabix cfg {source, index, region}` performs an indexed BGZF+Tabix region query on a BED file. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
```

#### `BIO_GFF` (`lib/bio/bio_gff_sig.sml`)

```sml
(* Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed
   reader/writer, cycle-safe `ID`/`Parent` gene-transcript-exon-CDS hierarchy
   assembler, and spliced transcript / CDS sequence extractor over `BioFasta`.

   All 1-based closed GFF3/GTF start/end coordinates are converted into
   validated 0-based half-open `BioCoord.region` values on parse and converted
   back on write.

   Area: Science and engineering *)
signature BIO_GFF =
sig
  (* ---- Types ---- *)

  (* Supported annotation dialects. *)
  datatype dialect =
      Gff3  (* GFF3 (`key=val;key2=v1,v2` with RFC 3986 percent-encoding). *)
    | Gtf   (* GTF / GFF2 (`key "val";` with `gene_id` / `transcript_id`). *)

  (* Single GFF3 or GTF annotation feature record. *)
  type record = {
    region : BioCoord.region,
    source : string,
    featureType : string,
    score : real option,
    phase : int option,            (* CDS reading-frame phase `0`, `1`, or `2`. *)
    attributes : (string * string list) list
  }

  (* GFF3 directive line (`##gff-version`, `##sequence-region`, `###`, etc.). *)
  datatype directive =
      GffVersion of string
    | SequenceRegion of {chrom : string, span : BioCoord.span}
    | SyncMarker
    | OtherDirective of string * string

  (* Assembled transcript model grouping ordered exons, CDS segments, and UTRs. *)
  type transcript = {
    id : string,
    parentGeneId : string option,
    feature : record,
    exons : record list,
    cds : record list,
    utr5 : record list,
    utr3 : record list
  }

  (* Assembled gene locus grouping child transcripts and unattached features. *)
  type gene_model = {
    id : string,
    name : string option,
    feature : record,
    transcripts : transcript list
  }

  (* Configuration for GFF3/GTF parsing. *)
  type read_config = {
    dialect : dialect,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming GFF3/GTF reader. *)
  type reader

  (* Mutable O(1)-memory streaming GFF3/GTF writer. *)
  type writer

  (* ---- Default Config & Attribute Helpers ---- *)

  (* Strict GFF3 default read config with `BioLimits.defaultLimits`. *)
  val defaultGff3Config : read_config

  (* Strict GTF default read config with `BioLimits.defaultLimits`. *)
  val defaultGtfConfig : read_config

  (* `attrFirst (item, key)` returns the first attribute value for `key`, if present. *)
  val attrFirst : record * string -> string option

  (* `attrValues (item, key)` returns all comma/repeated attribute values for `key`. *)
  val attrValues : record * string -> string list

  (* ---- Parsing, Formatting & Streaming ---- *)

  (* `parse cfg text` parses directives and feature records from `text`, stopping before any `##FASTA` trailer.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> {directives : directive list, records : record list}

  (* `format d {directives, records}` formats directives and records in dialect `d`. *)
  val format : dialect -> {directives : directive list, records : record list} -> string

  (* `openReader cfg src` opens a streaming GFF3/GTF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` reads the next annotation feature record, or `NONE` at EOF or `##FASTA`. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter d sink` opens a streaming GFF3/GTF writer in dialect `d`. *)
  val openWriter : dialect -> ByteSink.sink -> writer

  (* `writeRecord (w, item)` writes one feature record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- Gene Hierarchy, Sequence Extraction & Tabix ---- *)

  (* `buildGeneModels lim recs` resolves `ID`/`Parent` (GFF3) or `gene_id`/`transcript_id` (GTF) links into cycle-checked gene models.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded` on cyclic `Parent` links or excessive hierarchy depth. *)
  val buildGeneModels : BioLimits.limits -> record list -> gene_model list

  (* `extractTranscriptSeq (fasta, tx)` fetches and splices all exons of `tx` in transcript 5'-to-3' orientation. *)
  val extractTranscriptSeq : BioFasta.indexed * transcript -> BioSeq.seq

  (* `extractCdsSeq (fasta, tx)` fetches and splices CDS segments of `tx`, applying initial phase and reverse-complementing on `-` strand. *)
  val extractCdsSeq : BioFasta.indexed * transcript -> BioSeq.seq

  (* `toEntries recs` lifts GFF/GTF records into `BioInterval.entry` values. *)
  val toEntries : record list -> record BioInterval.entry list

  (* `queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed GFF3/GTF file for records overlapping `region`. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
```

#### `BIO_BIGWIG` (`lib/bio/bio_bigwig_sig.sml`)

```sml
(* Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`)
   reader and writer supporting little- and big-endian files, B+-tree
   chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom
   levels, and ZLIB-compressed data blocks over `ByteSource` / `ByteSink`.

   Area: Science and engineering *)
signature BIO_BIGWIG =
sig
  (* ---- Types ---- *)

  (* BBI file kind identified by magic number (`0x888FFC26` BigWig, `0x8789F2EB` BigBed). *)
  datatype file_kind =
      BigWig
    | BigBed

  (* Chromosome entry stored in the BBI B+-tree dictionary. *)
  type chrom_info = {
    name : string,
    id : int,
    size : Int64.int
  }

  (* Precomputed multi-resolution zoom-level descriptor. *)
  type zoom_level = {
    reductionLevel : int,
    dataOffset : IntInf.int,
    indexOffset : IntInf.int
  }

  (* Aggregate summary statistics for a genomic window or zoom bin. *)
  type summary = {
    region : BioCoord.region,
    validCount : Int64.int,
    minVal : real,
    maxVal : real,
    sumData : real,
    sumSquares : real,
    mean : real
  }

  (* Parsed BBI header metadata. *)
  type header = {
    kind : file_kind,
    version : int,
    chroms : chrom_info vector,
    zoomLevels : zoom_level vector,
    definedFieldCount : int,    (* BigBed BED column count (`3..12`); `0` for BigWig. *)
    fieldCount : int,           (* BigBed total field count including extra columns. *)
    autoSql : string option,    (* Optional AutoSQL schema text stored in BigBed. *)
    totalSummary : {
      basesCovered : Int64.int,
      minVal : real,
      maxVal : real,
      sumData : real,
      sumSquares : real
    }
  }

  (* One quantitative signal interval decoded from a BigWig file. *)
  type wig_interval = {
    region : BioCoord.region,
    value : real
  }

  (* One interval record decoded from a BigBed file. *)
  type bigbed_record = {
    region : BioCoord.region,
    rest : string               (* Tab-separated columns 4..N. *)
  }

  (* Configuration for writing BigWig or BigBed files. *)
  type write_config = {
    chromSizes : BioInterval.genome_sizes,
    blockSize : int,            (* Items per R-tree leaf block (default `256`). *)
    itemsPerSlot : int,         (* Items per data block (default `1024`). *)
    zoomLevels : int list,      (* Reduction factors; empty computes automatic powers of 4. *)
    compress : bool,
    autoSql : string option
  }

  (* Random-access BigWig / BigBed reader handle over a seekable `ByteSource.source`. *)
  type reader

  (* ---- Default Config & Reader API ---- *)

  (* `defaultWriteConfig chromSizes` returns default BigWig/BigBed write settings for `chromSizes`. *)
  val defaultWriteConfig : BioInterval.genome_sizes -> write_config

  (* `openReader lim src` reads and validates the BBI header, B+-tree, and R-tree root from `src`.

     Raises: `BioError.BioError` with `Format`, `Codec`, or `LimitExceeded`. *)
  val openReader : BioLimits.limits -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed BBI header metadata of `r`. *)
  val headerOf : reader -> header

  (* `queryWig (r, region)` returns all BigWig signal intervals overlapping `region`.

     Raises: `BioError.BioError` with `Format` if `r` is a BigBed file. *)
  val queryWig : reader * BioCoord.region -> wig_interval list

  (* `queryWigBins {region, bins} r` summarizes BigWig signal over `region` into `bins` equal-width bins using zoom levels when available.

     Raises: `BioError.BioError` with `InvalidArgument` if `bins <= 0`. *)
  val queryWigBins : {region : BioCoord.region, bins : int} -> reader -> summary vector

  (* `queryBigBed (r, region)` returns all BigBed records overlapping `region`.

     Raises: `BioError.BioError` with `Format` if `r` is a BigWig file. *)
  val queryBigBed : reader * BioCoord.region -> bigbed_record list

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* ---- Writers ---- *)

  (* `writeBigWig cfg (intervals, sink)` writes a valid indexed BigWig file (with B+-tree, R-tree, and zoom levels) to seekable `sink`.

     Raises: `BioError.BioError` on unsorted/overlapping intervals or unknown chromosomes. *)
  val writeBigWig : write_config -> wig_interval list * ByteSink.sink -> unit

  (* `writeBigBed cfg {definedFieldCount, fieldCount, records, sink}` writes a valid indexed BigBed file to seekable `sink`. *)
  val writeBigBed : write_config -> {
    definedFieldCount : int,
    fieldCount : int,
    records : bigbed_record list,
    sink : ByteSink.sink
  } -> unit
end
```

#### `BIO_GENBANK` (`lib/bio/bio_genbank_sig.sml`)

```sml
(* Pure-SML GenBank (`.gb`/`.gbk`) and EMBL (`.embl`) flat-file reader/writer
   supporting the full INSDC Feature Table location grammar (`complement`,
   `join`, `order`, fuzzy `<`/`>` endpoints, between-base `^` sites, and remote
   accessions), qualifiers, bibliographic references, and GFF3/coordinate bridges.

   Area: Science and engineering *)
signature BIO_GENBANK =
sig
  (* ---- Types ---- *)

  (* Flat-file dialect. *)
  datatype format =
      GenBank
    | Embl

  (* Molecular topology declared on the LOCUS / ID line. *)
  datatype topology =
      Linear
    | Circular

  (* INSDC endpoint with optional fuzzy/partial `<` or `>` marker (stored 0-based internally). *)
  datatype endpoint =
      Exact of Int64.int
    | Before of Int64.int
    | After of Int64.int

  (* Full recursive INSDC Feature Table location AST. *)
  datatype location =
      Span of {
        accession : string option,
        start : endpoint,
        stop : endpoint,
        betweenBases : bool      (* `true` for INSDC `p^q` insertion-site syntax. *)
      }
    | Complement of location
    | Join of location list
    | Order of location list

  (* Single INSDC feature entry (`gene`, `CDS`, `mRNA`, `tRNA`, `misc_feature`, etc.). *)
  type feature = {
    key : string,
    location : location,
    qualifiers : (string * string option) list
  }

  (* Bibliographic reference block (`REFERENCE` / `RN`..`RL`). *)
  type reference = {
    number : int,
    span : string option,
    authors : string option,
    title : string option,
    journal : string option,
    pubmed : string option
  }

  (* Complete GenBank or EMBL annotated sequence record. *)
  type record = {
    locus : string,
    moleculeType : string,
    topology : topology,
    division : string,
    date : string option,
    definition : string,
    accession : string,
    version : string option,
    keywords : string list,
    organism : string option,
    taxonomy : string list,
    references : reference list,
    comments : string list,
    features : feature list,
    seq : BioSeq.seq
  }

  (* Configuration for GenBank / EMBL parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* ---- Default Config & Location Grammar ---- *)

  (* Strict default read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `parseLocation s` parses an INSDC location expression (`"complement(join(1..100,200..300))"`).

     Raises: `BioError.BioError` with `Format` or `Coordinate` on malformed syntax. *)
  val parseLocation : string -> location

  (* `formatLocation loc` serializes `loc` into canonical 1-based INSDC Feature Table location syntax. *)
  val formatLocation : location -> string

  (* `locationSpans loc` flattens local intervals of `loc` into ordered `(BioCoord.span * BioCoord.strand)` parts. *)
  val locationSpans : location -> (BioCoord.span * BioCoord.strand) list

  (* `extractFeatureSeq (entry, feat)` extracts and splices the sequence of `feat` from `entry`, reverse-complementing `Complement` parts. *)
  val extractFeatureSeq : record * feature -> BioSeq.seq

  (* ---- Parsing, Formatting & GFF3 Conversion ---- *)

  (* `parse cfg fmt text` parses all GenBank or EMBL records separated by `//` in `text`.

     Raises: `BioError.BioError` on malformed headers, locations, sequences, or exceeded limits. *)
  val parse : read_config -> format -> string -> record list

  (* `formatRecords fmt recs` serializes `recs` in canonical GenBank or EMBL flat-file format. *)
  val formatRecords : format -> record list -> string

  (* `toGff3 entry` projects all features of `entry` into `BioGff.record` entries on contig `#accession entry`. *)
  val toGff3 : record -> BioGff.record list
end
```

#### `BIO_SAM` (`lib/bio/bio_sam_sig.sml`)

```sml
(* Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed
   auxiliary tags, and streaming SAM text reader/writer.

   `BioSam.header` and `BioSam.record` are the single canonical alignment types
   shared across `BioSam`, `BioBam`, `BioCram`, and `BioPileup`. All reference
   coordinates are stored internally as validated 0-based `BioCoord.pos` /
   `BioCoord.region` values and converted at the 1-based SAM text boundary.

   Area: Science and engineering *)
signature BIO_SAM =
sig
  (* ---- Header Types ---- *)

  (* SAM `@HD SO` sort order tag. *)
  datatype sort_order =
      SortUnknown
    | SortUnsorted
    | SortQueryname
    | SortCoordinate

  (* SAM `@SQ` reference sequence dictionary entry. *)
  type ref_seq = {
    name : string,
    length : Int64.int,
    md5 : string option,
    uri : string option,
    extra : (string * string) list
  }

  (* SAM `@RG` read group entry. *)
  type read_group = {
    id : string,
    tags : (string * string) list
  }

  (* SAM `@PG` program entry. *)
  type program = {
    id : string,
    tags : (string * string) list
  }

  (* Parsed SAM/BAM/CRAM header shared across all alignment codecs. *)
  type header = {
    version : string,
    sortOrder : sort_order,
    groupOrder : string option,
    refSeqs : ref_seq vector,
    readGroups : read_group list,
    programs : program list,
    comments : string list
  }

  (* ---- CIGAR, Flags & Auxiliary Tags ---- *)

  (* SAMv1 CIGAR operation (`MIDNSHP=X`). *)
  datatype cigar_op =
      Match of int    (* `M`: alignment match (sequence match or mismatch). *)
    | Ins of int      (* `I`: insertion to the reference. *)
    | Del of int      (* `D`: deletion from the reference. *)
    | RefSkip of int  (* `N`: skipped region from the reference (intron). *)
    | SoftClip of int (* `S`: soft clipping (clipped bases present in `seq`). *)
    | HardClip of int (* `H`: hard clipping (clipped bases absent from `seq`). *)
    | Pad of int      (* `P`: silent deletion from padded reference. *)
    | SeqMatch of int (* `=`: exact sequence match. *)
    | SeqDiff of int  (* `X`: sequence mismatch. *)

  (* Typed SAMv1 auxiliary tag array (`B:<type>,...`). *)
  datatype aux_array =
      ArrI8 of int vector
    | ArrU8 of Word8Vector.vector
    | ArrI16 of int vector
    | ArrU16 of int vector
    | ArrI32 of Int32.int vector
    | ArrU32 of Word32.word vector
    | ArrF32 of real vector

  (* Typed SAMv1 optional auxiliary tag payload (`A`/`i`/`f`/`Z`/`H`/`B`). *)
  datatype aux_value =
      AuxChar of char
    | AuxInt of Int64.int
    | AuxFloat of real
    | AuxString of string
    | AuxHex of Word8Vector.vector
    | AuxArray of aux_array

  (* Single optional auxiliary tag `(twoCharTag, value)`. *)
  type aux_tag = string * aux_value

  (* Canonical HTS alignment record shared by `BioSam`, `BioBam`, and `BioCram`. *)
  type record = {
    qname : string,
    flag : Word16.word,
    refId : int option,            (* 0-based index into `#refSeqs header`, or `NONE` if unmapped. *)
    pos : BioCoord.pos option,     (* 0-based leftmost mapping position on reference, or `NONE`. *)
    mapq : int option,             (* Mapping quality `0..254`, or `NONE` for unavailable (`255`). *)
    cigar : cigar_op list,
    mateRefId : int option,
    matePos : BioCoord.pos option,
    tlen : Int64.int,
    seq : BioSeq.seq option,       (* `NONE` for SAM `*`. *)
    qual : BioSeq.qual option,     (* `NONE` for SAM `*`. *)
    aux : aux_tag list
  }

  (* Configuration for SAM text parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming SAM text reader. *)
  type reader

  (* Mutable O(1)-memory streaming SAM text writer. *)
  type writer

  (* ---- Flag Bit Constants & Predicates ---- *)

  (* SAM flag `0x1`: template having multiple segments in sequencing. *)
  val flagPaired : Word16.word

  (* SAM flag `0x2`: each segment properly aligned according to the aligner. *)
  val flagProperPair : Word16.word

  (* SAM flag `0x4`: segment unmapped. *)
  val flagUnmapped : Word16.word

  (* SAM flag `0x8`: next segment in the template unmapped. *)
  val flagMateUnmapped : Word16.word

  (* SAM flag `0x10`: sequence being reverse complemented. *)
  val flagReverse : Word16.word

  (* SAM flag `0x20`: sequence of the next segment in the template being reverse complemented. *)
  val flagMateReverse : Word16.word

  (* SAM flag `0x40`: the first segment in the template. *)
  val flagRead1 : Word16.word

  (* SAM flag `0x80`: the last segment in the template. *)
  val flagRead2 : Word16.word

  (* SAM flag `0x100`: secondary alignment. *)
  val flagSecondary : Word16.word

  (* SAM flag `0x200`: not passing filters, such as platform/vendor quality controls. *)
  val flagQcFail : Word16.word

  (* SAM flag `0x400`: PCR or optical duplicate. *)
  val flagDuplicate : Word16.word

  (* SAM flag `0x800`: supplementary alignment. *)
  val flagSupplementary : Word16.word

  (* `hasFlag (flags, bit)` is `true` iff all bits of `bit` are set in `flags`. *)
  val hasFlag : Word16.word * Word16.word -> bool

  (* `isMapped item` is `true` iff `flagUnmapped` is clear and `refId` and `pos` are set. *)
  val isMapped : record -> bool

  (* `isReverse item` is `true` iff `flagReverse` is set. *)
  val isReverse : record -> bool

  (* ---- CIGAR & Alignment Geometry ---- *)

  (* `parseCigar s` parses a SAM CIGAR string (returning `[]` for `"*"`).

     Raises: `BioError.BioError` with `Format` on invalid operators or non-positive lengths. *)
  val parseCigar : string -> cigar_op list

  (* `formatCigar ops` formats `ops` as a SAM CIGAR string (or `"*"` if empty). *)
  val formatCigar : cigar_op list -> string

  (* `cigarRefLength ops` returns the total reference bases consumed (`M`, `D`, `N`, `=`, `X`). *)
  val cigarRefLength : cigar_op list -> Int64.int

  (* `cigarQueryLength ops` returns the total query sequence bases consumed (`M`, `I`, `S`, `=`, `X`). *)
  val cigarQueryLength : cigar_op list -> int

  (* `recordRegion (hdr, item)` computes the mapped reference `BioCoord.region` of `item`, or `NONE` if unmapped. *)
  val recordRegion : header * record -> BioCoord.region option

  (* `findAux (item, tag)` looks up 2-character auxiliary tag `tag` in `item`. *)
  val findAux : record * string -> aux_value option

  (* ---- Header & SAM Streaming I/O ---- *)

  (* Strict default SAM read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `emptyHeader` is a minimal valid SAMv1.6 header with zero reference sequences. *)
  val emptyHeader : header

  (* `findRefId (hdr, name)` resolves contig `name` to its 0-based `refId` in `hdr`. *)
  val findRefId : header * string -> int option

  (* `parseHeader cfg text` parses SAM `@` header lines from `text`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseHeader : read_config -> string -> header

  (* `formatHeader hdr` serializes `hdr` into canonical `@HD`/`@SQ`/`@RG`/`@PG`/`@CO` lines. *)
  val formatHeader : header -> string

  (* `openReader cfg src` opens a streaming SAM reader over plain, GZIP, or BGZF `src` and parses its header. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed SAM header of `r`. *)
  val headerOf : reader -> header

  (* `nextRecord r` reads the next SAM alignment record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter (hdr, sink)` writes `hdr` and opens a streaming SAM writer to `sink`. *)
  val openWriter : header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams one alignment record as a SAM line to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit
end
```

#### `BIO_BAM` (`lib/bio/bio_bam_sig.sml`)

```sml
(* Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi`
   random-access query engine, on-the-fly index builder, and `flagstat` /
   `idxstats` QC summaries over `BioBgzf` and `BioSam`.

   Area: Science and engineering *)
signature BIO_BAM =
sig
  (* ---- Types ---- *)

  (* Configuration for BAM reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Index kind built on the fly during streaming BAM writing. *)
  datatype write_index =
      WriteIndexNone
    | WriteIndexBai
    | WriteIndexCsi of {minShift : int, depth : int}

  (* Configuration for BAM writing. *)
  type write_config = {
    level : Deflate.level,
    index : write_index
  }

  (* Built index returned by `finishWriter` when requested. *)
  datatype built_index =
      BuiltNone
    | BuiltBai of BioIndex.bai
    | BuiltCsi of BioIndex.csi

  (* Random-access index handle accepted by `queryRegion`. *)
  datatype index_handle =
      BaiIndex of BioIndex.bai
    | CsiIndex of BioIndex.csi

  (* `samtools flagstat`-compatible alignment flag breakdown. *)
  type flagstat = {
    total : IntInf.int,
    primary : IntInf.int,
    secondary : IntInf.int,
    supplementary : IntInf.int,
    duplicates : IntInf.int,
    mapped : IntInf.int,
    paired : IntInf.int,
    read1 : IntInf.int,
    read2 : IntInf.int,
    properlyPaired : IntInf.int,
    withItselfAndMateMapped : IntInf.int,
    singletons : IntInf.int,
    mateDiffChr : IntInf.int,
    qcFailed : IntInf.int
  }

  (* `samtools idxstats`-compatible per-reference mapped/unmapped count row. *)
  type idxstats_row = {
    refName : string,
    refLength : Int64.int,
    mapped : Word64.word,
    unmapped : Word64.word
  }

  (* Mutable O(1)-memory streaming and seekable BAM reader. *)
  type reader

  (* Mutable O(1)-memory streaming BAM writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* Strict default BAM read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default BAM write config (`Deflate.Default`, `WriteIndexNone`). *)
  val defaultWriteConfig : write_config

  (* ---- Streaming & Random-Access BAM Reading ---- *)

  (* `openReader cfg src` validates BAM magic (`BAM\1`), parses the SAM header and binary reference dictionary, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Checksum`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `BioSam.header` of `r`. *)
  val headerOf : reader -> BioSam.header

  (* `nextRecord r` decodes the next BAM record in O(1) memory, or `NONE` at EOF.

     Raises: `BioError.BioError` on malformed CIGAR, auxiliary tags, or exceeded caps. *)
  val nextRecord : reader -> BioSam.record option

  (* `currentVoffset r` returns the BGZF virtual offset of the next BAM record to be read. *)
  val currentVoffset : reader -> BioBgzf.voffset

  (* `queryRegion (r, idx, reg)` seeks through merged BGZF chunks from `idx` and returns all records overlapping `reg`.

     Raises: `BioError.BioError` with `Index` or `Coordinate` if the contig is absent from the BAM header. *)
  val queryRegion : reader * index_handle * BioCoord.region -> BioSam.record list

  (* `closeReader r` closes `r` and its underlying `BioBgzf.reader`. *)
  val closeReader : reader -> unit

  (* ---- Streaming BAM Writing & Index Building ---- *)

  (* `openWriter cfg (hdr, sink)` writes the BAM header and reference table to `sink` via BGZF. *)
  val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` encodes and streams `item` (including long CIGAR `CG:B,I` support for >65,535 ops). *)
  val writeRecord : writer * BioSam.record -> unit

  (* `finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns any requested `.bai` or `.csi` index. *)
  val finishWriter : writer -> built_index

  (* `buildBai cfg src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.bai` index. *)
  val buildBai : read_config -> ByteSource.source -> BioIndex.bai

  (* `buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.csi` index. *)
  val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi

  (* ---- QC & Index Summaries ---- *)

  (* `computeFlagstat r` streams all remaining records of `r` in O(1) memory to compute `flagstat`. *)
  val computeFlagstat : reader -> flagstat

  (* `idxstats (hdr, idx)` computes O(1) `samtools idxstats` counts directly from BAI or CSI pseudo-bin metadata. *)
  val idxstats : BioSam.header * index_handle -> idxstats_row list
end
```

#### `BIO_CRAM` (`lib/bio/bio_cram_sig.sml`)

```sml
(* Pure-SML GA4GH CRAM v3.0 and v3.1 reader, writer, and `.crai` indexed
   random-access query engine over `BioSam.record`.

   Implements CRAM container/compression-header/slice/block framing, ITF8 and
   LTF8 varints, reference-based differential feature coding with MD5 checks
   (supporting external `BioFasta.indexed` and embedded reference slices), and
   every CRAM 3.0 + 3.1 block entropy codec: raw, GZIP, BZip2, LZMA (via
   `lib/compress`), rANS 4x8 (order-0/1), rANS Nx16 (order-0/1, RLE, bit-pack,
   stripe), adaptive arithmetic coder, FQZComp quality codec, and name
   tokenizer (`tok3`).

   Area: Science and engineering *)
signature BIO_CRAM =
sig
  (* ---- Types ---- *)

  (* Supported CRAM format versions. *)
  datatype version =
      Cram3_0  (* CRAM v3.0 (raw, gzip, bzip2, lzma, rANS 4x8). *)
    | Cram3_1  (* CRAM v3.1 (adds rANS Nx16, adaptive arithmetic, FQZComp, tok3). *)

  (* Reference-sequence resolution strategy for decoding or encoding CRAM slices. *)
  datatype ref_source =
      NoReference                       (* Reference-free / unmapped or embedded-ref slices only. *)
    | IndexedFasta of BioFasta.indexed  (* Indexed FASTA reference checked against slice MD5. *)
    | RefResolver of (string * string option -> BioSeq.seq option) (* Custom `(refName, md5)` callback. *)

  (* CRAM compression profile controlling which block codecs the writer uses. *)
  datatype profile =
      ProfileFast    (* rANS 4x8 / raw for low CPU overhead. *)
    | ProfileNormal  (* Balanced CRAM 3.0/3.1 codecs (rANS + gzip + tok3/fqzcomp in 3.1). *)
    | ProfileSmall   (* Maximum compression enabling bzip2 / lzma / rANS Nx16 / FQZComp / arithmetic. *)

  (* Configuration for CRAM reading. *)
  type read_config = {
    reference : ref_source,
    verifySliceMd5 : bool,
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for CRAM writing. *)
  type write_config = {
    version : version,
    profile : profile,
    reference : ref_source,
    embedReference : bool,
    recordsPerSlice : int,
    slicesPerContainer : int,
    buildCrai : bool
  }

  (* Mutable O(1)-container-memory streaming and seekable CRAM reader. *)
  type reader

  (* Mutable streaming CRAM writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* `defaultReadConfig refSrc` returns strict CRAM read settings with MD5 verification enabled. *)
  val defaultReadConfig : ref_source -> read_config

  (* `defaultWriteConfig refSrc` returns CRAM 3.0 `ProfileNormal` write settings (`10000` records/slice). *)
  val defaultWriteConfig : ref_source -> write_config

  (* ---- Streaming & Indexed Reading ---- *)

  (* `openReader cfg src` validates the 26-byte CRAM file definition, parses the SAM header container, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Unsupported`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `versionOf r` returns the CRAM version (`Cram3_0` or `Cram3_1`) read from the file definition. *)
  val versionOf : reader -> version

  (* `headerOf r` returns the parsed `BioSam.header` of `r`. *)
  val headerOf : reader -> BioSam.header

  (* `nextRecord r` decodes the next alignment record across containers and slices, or `NONE` at EOF.

     Raises: `BioError.BioError` with `Codec`, `Checksum`, `ReferenceMismatch`, or `LimitExceeded`. *)
  val nextRecord : reader -> BioSam.record option

  (* `queryRegion (r, crai, reg)` seeks only to slices intersecting `reg` via `crai` and returns overlapping records. *)
  val queryRegion : reader * BioIndex.crai * BioCoord.region -> BioSam.record list

  (* `closeReader r` closes `r` and its underlying `ByteSource.source`. *)
  val closeReader : reader -> unit

  (* ---- Streaming Writing & Indexing ---- *)

  (* `openWriter cfg (hdr, sink)` writes the CRAM file definition and SAM header container to `sink`. *)
  val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` buffers `item` into the active slice, flushing containers automatically. *)
  val writeRecord : writer * BioSam.record -> unit

  (* `finishWriter w` flushes remaining records, emits the CRAM EOF container, closes `w`, and returns `.crai` if `buildCrai = true`. *)
  val finishWriter : writer -> BioIndex.crai option

  (* `buildCrai lim src` scans CRAM container and slice headers without decoding payloads to produce a `.crai` index. *)
  val buildCrai : BioLimits.limits -> ByteSource.source -> BioIndex.crai
end
```

#### `BIO_VCF` (`lib/bio/bio_vcf_sig.sml`)

```sml
(* Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model,
   streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries,
   variant classification, and Tan et al. (2015) parsimonious left-normalization.

   `BioVcf.header` and `BioVcf.record` are shared verbatim by `BioBcf` and
   `BioPopGen`. Genomic `pos` is stored internally as 0-based `BioCoord.pos`
   and converted at the 1-based VCF text boundary.

   Area: Science and engineering *)
signature BIO_VCF =
sig
  (* ---- Header Types ---- *)

  (* VCF INFO/FORMAT field cardinality specification (`Number=`). *)
  datatype field_number =
      NumFixed of int  (* Fixed count (`0`, `1`, `2`, ...). *)
    | NumAllele        (* `A`: one value per alternate allele. *)
    | NumRefAllele     (* `R`: one value per allele including REF. *)
    | NumGenotype      (* `G`: one value per possible genotype. *)
    | NumUnknown       (* `.`: variable or unknown count. *)

  (* VCF INFO/FORMAT scalar value type (`Type=`). *)
  datatype field_type =
      TypeInteger
    | TypeFloat
    | TypeFlag
    | TypeCharacter
    | TypeString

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

  (* Complete parsed VCF/BCF header shared by `BioVcf` and `BioBcf`. *)
  type header = {
    fileFormat : string,
    contigs : contig_meta vector,
    filters : simple_meta list,
    infos : field_meta list,
    formats : field_meta list,
    alts : simple_meta list,
    otherMeta : (string * string) list,
    samples : string vector
  }

  (* ---- Variant, Allele, Genotype & Typed INFO/FORMAT Values ---- *)

  (* Parsed VCF ALT allele classification. *)
  datatype alt_allele =
      AltBases of string        (* Concrete nucleotide replacement sequence. *)
    | AltSymbolic of string     (* Symbolic allele such as `<DEL>`, `<INS>`, `<DUP>`, `<CNV>`. *)
    | AltBreakend of string     (* Structural-variant breakend notation (`t[p[`, `]p]t`, etc.). *)
    | AltSpanningDel            (* Upstream spanning deletion `*`. *)
    | AltNonRef                 (* gVCF `<NON_REF>` / `<*>` reference block allele. *)

  (* Coarse variant class derived from `(refAllele, altAlleles)`. *)
  datatype variant_kind =
      KindRef
    | KindSnv
    | KindMnv
    | KindIndel
    | KindSymbolic
    | KindBreakend
    | KindMixed

  (* Single allele call inside a sample genotype (`GT`). *)
  type gt_allele = {
    allele : int option, (* `SOME 0` for REF, `SOME k` for ALT k, `NONE` for missing `.`. *)
    phased : bool        (* `true` if preceded by `|` rather than `/`. *)
  }

  (* Parsed arbitrary-ploidy sample genotype (`GT`). *)
  type genotype = gt_allele list

  (* Typed value stored in an INFO or per-sample FORMAT field. *)
  datatype field_value =
      ValFlag
    | ValInts of int option list
    | ValFloats of real option list
    | ValChars of char option list
    | ValStrings of string option list
    | ValGenotype of genotype

  (* Canonical VCF/BCF variant record shared by `BioVcf`, `BioBcf`, and `BioPopGen`. *)
  type record = {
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

  (* Configuration for VCF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming VCF reader (plain, GZIP, or BGZF). *)
  type reader

  (* Mutable O(1)-memory streaming VCF writer. *)
  type writer

  (* ---- Default Config & Record Helpers ---- *)

  (* Strict default VCF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `recordRegion item` returns the 0-based half-open `BioCoord.region` spanned by `item` (honoring `INFO/END` for symbolic variants). *)
  val recordRegion : record -> BioCoord.region

  (* `classify item` returns the `variant_kind` of `item`. *)
  val classify : record -> variant_kind

  (* `parseGenotype s` parses a VCF `GT` field (`"0/1"`, `"1|0"`, `"./."`, `"1"`).

     Raises: `BioError.BioError` with `Format` on malformed genotype syntax. *)
  val parseGenotype : string -> genotype

  (* `formatGenotype gt` formats `gt` back into VCF `GT` notation. *)
  val formatGenotype : genotype -> string

  (* `findInfo (item, key)` returns the typed INFO value for `key`, if present. *)
  val findInfo : record * string -> field_value option

  (* `findSampleFormat (item, sampleIdx, key)` returns the typed FORMAT value for `sampleIdx` and `key`. *)
  val findSampleFormat : record * int * string -> field_value option

  (* `normalize (fasta, item)` applies Tan et al. (2015) parsimonious left-alignment normalization against `fasta`.

     Raises: `BioError.BioError` with `ReferenceMismatch` if `refAllele` disagrees with `fasta`. *)
  val normalize : BioFasta.indexed * record -> record

  (* ---- Streaming I/O & Tabix / CSI Queries ---- *)

  (* `parseHeader cfg text` parses VCF `##` meta lines and `#CHROM` header line. *)
  val parseHeader : read_config -> string -> header

  (* `formatHeader hdr` formats `hdr` as canonical VCF header lines. *)
  val formatHeader : header -> string

  (* `openReader cfg src` opens a streaming VCF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `header` of `r`. *)
  val headerOf : reader -> header

  (* `nextRecord r` decodes the next VCF record in O(1) memory, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter (hdr, sink)` writes `hdr` and opens a streaming VCF writer to `sink`. *)
  val openWriter : header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` streams `item` as a tab-delimited VCF line to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* `queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed VCF for records overlapping `region`. *)
  val queryTabix : read_config -> {
    source : ByteSource.source,
    index : BioIndex.tbi,
    region : BioCoord.region
  } -> record list
end
```

#### `BIO_BCF` (`lib/bio/bio_bcf_sig.sml`)

```sml
(* Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access
   query engine, and on-the-fly `.csi` builder over `BioBgzf` and `BioVcf`.

   Supports BCF typed binary vectors (Int8, Int16, Int32, Float32, Char),
   missing and end-of-vector sentinels, header `IDX` dictionary lookup, and
   bit-packed phased/unphased genotype (`GT`) vectors.

   Area: Science and engineering *)
signature BIO_BCF =
sig
  (* ---- Types ---- *)

  (* Configuration for BCF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Configuration for BCF writing. *)
  type write_config = {
    level : Deflate.level,
    buildCsi : {minShift : int, depth : int} option
  }

  (* Mutable O(1)-memory streaming and seekable BCF 2.2 reader. *)
  type reader

  (* Mutable O(1)-memory streaming BCF 2.2 writer. *)
  type writer

  (* ---- Default Configs ---- *)

  (* Strict default BCF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* Default BCF write config (`Deflate.Default`, no index). *)
  val defaultWriteConfig : write_config

  (* ---- Streaming & Indexed BCF Reading ---- *)

  (* `openReader cfg src` validates BCF magic (`BCF\2\2`), decodes the header and `IDX` tables, and opens `r`.

     Raises: `BioError.BioError` with `Format`, `Codec`, `Checksum`, or `LimitExceeded`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `headerOf r` returns the parsed `BioVcf.header` of `r`. *)
  val headerOf : reader -> BioVcf.header

  (* `nextRecord r` decodes the next BCF variant record into `BioVcf.record`, or `NONE` at EOF. *)
  val nextRecord : reader -> BioVcf.record option

  (* `currentVoffset r` returns the BGZF virtual offset of the next BCF record. *)
  val currentVoffset : reader -> BioBgzf.voffset

  (* `queryRegion (r, csi, reg)` seeks via `csi` and returns all BCF records overlapping `reg`. *)
  val queryRegion : reader * BioIndex.csi * BioCoord.region -> BioVcf.record list

  (* `closeReader r` closes `r` and its underlying `BioBgzf.reader`. *)
  val closeReader : reader -> unit

  (* ---- Streaming Writing & Indexing ---- *)

  (* `openWriter cfg (hdr, sink)` writes the BCF 2.2 header and opens a streaming BGZF BCF writer. *)
  val openWriter : write_config -> BioVcf.header * ByteSink.sink -> writer

  (* `writeRecord (w, item)` encodes `item` into compact binary BCF 2.2 layout and streams it to `w`. *)
  val writeRecord : writer * BioVcf.record -> unit

  (* `finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns the built `.csi` index if requested. *)
  val finishWriter : writer -> BioIndex.csi option

  (* `buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BCF in O(1) memory to build a `.csi` index. *)
  val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi
end
```

#### `BIO_PAF` (`lib/bio/bio_paf_sig.sml`)

```sml
(* Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer,
   SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long
   difference-string parser and generator.

   Area: Science and engineering *)
signature BIO_PAF =
sig
  (* ---- Types ---- *)

  (* Single operation inside a minimap2 `cs` difference string. *)
  datatype cs_op =
      CsMatchLen of int           (* `:N`: `N` identical bases (short `cs`). *)
    | CsMatchSeq of string        (* `=ACGT`: exact matching sequence (long `cs`). *)
    | CsSub of char * char        (* `*ra`: substitution from reference `r` to query `a`. *)
    | CsIns of string             (* `+acgt`: insertion in query. *)
    | CsDel of string             (* `-acgt`: deletion from reference. *)
    | CsIntron of {
        donor : string,           (* 2-bp donor splice motif. *)
        length : int,             (* Intron length. *)
        acceptor : string         (* 2-bp acceptor splice motif. *)
      }                           (* `~gt123ag`: spliced intron. *)

  (* Single PAF alignment record (12 mandatory columns + optional typed tags). *)
  type record = {
    queryName : string,
    queryLength : Int64.int,
    querySpan : BioCoord.span,    (* 0-based half-open `[qstart, qend)`. *)
    strand : BioCoord.strand,     (* `Plus` or `Minus` relative strand. *)
    targetName : string,
    targetLength : Int64.int,
    targetSpan : BioCoord.span,   (* 0-based half-open `[tstart, tend)`. *)
    residueMatches : Int64.int,
    alignBlockLen : Int64.int,
    mapq : int,                   (* `0..255` (`255` = missing). *)
    tags : BioSam.aux_tag list
  }

  (* Configuration for PAF reading. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* Mutable O(1)-memory streaming PAF reader. *)
  type reader

  (* Mutable O(1)-memory streaming PAF writer. *)
  type writer

  (* ---- Default Config & Parsing ---- *)

  (* Strict default PAF read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `parse cfg text` parses all PAF records from `text`.

     Raises: `BioError.BioError` with `Format`, `Coordinate`, or `LimitExceeded`. *)
  val parse : read_config -> string -> record list

  (* `format recs` formats `recs` as tab-delimited PAF lines. *)
  val format : record list -> string

  (* `openReader cfg src` opens a streaming PAF reader over plain, GZIP, or BGZF `src`. *)
  val openReader : read_config -> ByteSource.source -> reader

  (* `nextRecord r` returns the next PAF record, or `NONE` at EOF. *)
  val nextRecord : reader -> record option

  (* `closeReader r` closes `r` and its underlying source. *)
  val closeReader : reader -> unit

  (* `openWriter sink` opens a streaming PAF writer to `sink`. *)
  val openWriter : ByteSink.sink -> writer

  (* `writeRecord (w, item)` writes one PAF record to `w`. *)
  val writeRecord : writer * record -> unit

  (* `closeWriter w` flushes and closes `w`. *)
  val closeWriter : writer -> unit

  (* ---- cs String, CIGAR & Region Helpers ---- *)

  (* `parseCs s` parses a minimap2 short or long `cs` difference string into `cs_op list`.

     Raises: `BioError.BioError` with `Format` on malformed `cs` syntax. *)
  val parseCs : string -> cs_op list

  (* `formatCs ops` formats `ops` as a minimap2 `cs` string. *)
  val formatCs : cs_op list -> string

  (* `cigarOf item` parses the `cg:Z` CIGAR tag of `item` if present. *)
  val cigarOf : record -> BioSam.cigar_op list option

  (* `targetRegion item` returns the target `BioCoord.region` of `item`. *)
  val targetRegion : record -> BioCoord.region

  (* `queryRegion item` returns the query `BioCoord.region` of `item`. *)
  val queryRegion : record -> BioCoord.region

  (* `blastIdentity item` computes `residueMatches / alignBlockLen` (or `0.0` if `alignBlockLen = 0`). *)
  val blastIdentity : record -> real
end
```

#### `BIO_GFA` (`lib/bio/bio_gfa_sig.sml`)

```sml
(* Pure-SML Graphical Fragment Assembly (GFA 1.0, GFA 1.1 pangenome walks,
   and GFA 2.0) reader, writer, validator, and path-sequence reconstructor.

   Bridges cleanly to `lib/graph` via `lib/bio/graph` (`BioGraphGfa`) while
   keeping core `lib/bio` free of `lib/graph`.

   Area: Science and engineering *)
signature BIO_GFA =
sig
  (* ---- Types ---- *)

  (* GFA specification version. *)
  datatype version =
      Gfa1_0
    | Gfa1_1
    | Gfa2_0

  (* Segment orientation (`+` forward or `-` reverse complement). *)
  datatype orient =
      Fwd
    | Rev

  (* Oriented segment reference `(segmentName, orient)`. *)
  type oriented_seg = string * orient

  (* GFA segment (`S`) line. *)
  type segment = {
    name : string,
    length : Int64.int option,     (* Explicit length in GFA2 or `LN:i` tag in GFA1. *)
    seq : BioSeq.seq option,       (* `NONE` when sequence is `*`. *)
    tags : BioSam.aux_tag list
  }

  (* GFA1 link (`L`) line between two oriented segments. *)
  type link = {
    fromSeg : string,
    fromOrient : orient,
    toSeg : string,
    toOrient : orient,
    overlap : BioSam.cigar_op list,
    tags : BioSam.aux_tag list
  }

  (* GFA1 containment (`C`) line. *)
  type containment = {
    container : string,
    containerOrient : orient,
    contained : string,
    containedOrient : orient,
    pos : Int64.int,               (* 0-based start offset in container. *)
    overlap : BioSam.cigar_op list,
    tags : BioSam.aux_tag list
  }

  (* GFA1 path (`P`) line traversing oriented segments with overlaps. *)
  type path = {
    name : string,
    segments : oriented_seg list,
    overlaps : BioSam.cigar_op list list
  }

  (* GFA 1.1 pangenome haplotype walk (`W`) line. *)
  type walk = {
    sampleId : string,
    hapIndex : int,
    seqId : string,
    seqStart : Int64.int option,
    seqEnd : Int64.int option,
    steps : oriented_seg list
  }

  (* GFA 2.0 edge (`E`) line with explicit begin/end coordinates and alignment. *)
  type gfa2_edge = {
    id : string option,
    sid1 : oriented_seg,
    sid2 : oriented_seg,
    beg1 : Int64.int,
    end1 : Int64.int,
    beg2 : Int64.int,
    end2 : Int64.int,
    alignment : string,
    tags : BioSam.aux_tag list
  }

  (* GFA 2.0 gap (`G`) line between oriented segments. *)
  type gfa2_gap = {
    id : string option,
    sid1 : oriented_seg,
    sid2 : oriented_seg,
    distance : Int64.int,
    variance : Int64.int option,
    tags : BioSam.aux_tag list
  }

  (* Complete parsed GFA 1.0 / 1.1 / 2.0 assembly or pangenome graph. *)
  type graph = {
    version : version,
    headerTags : BioSam.aux_tag list,
    segments : segment vector,
    links : link vector,
    containments : containment vector,
    paths : path vector,
    walks : walk vector,
    edges2 : gfa2_edge vector,
    gaps2 : gfa2_gap vector,
    comments : string list
  }

  (* Configuration for GFA parsing. *)
  type read_config = {
    mode : BioError.parse_mode,
    limits : BioLimits.limits
  }

  (* ---- Default Config, Parsing & Validation ---- *)

  (* Strict default GFA read config with `BioLimits.defaultLimits`. *)
  val defaultReadConfig : read_config

  (* `parse cfg text` parses a GFA 1.0, 1.1, or 2.0 document from `text`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parse : read_config -> string -> graph

  (* `format g` serializes `g` in its declared GFA version syntax. *)
  val format : graph -> string

  (* `validate g` verifies referential integrity (all link/path/walk endpoints exist and overlap lengths are valid).

     Raises: `BioError.BioError` with `Format` on dangling segment references or impossible overlaps. *)
  val validate : graph -> unit

  (* `findSegment (g, name)` looks up segment `name` in `g`. *)
  val findSegment : graph * string -> segment option

  (* `reconstructPath (g, p)` reconstructs the stitched sequence along GFA1 path `p` honoring orientations and CIGAR overlaps.

     Raises: `BioError.BioError` with `Format` if any segment sequence is missing (`*`) or references an unknown segment. *)
  val reconstructPath : graph * path -> BioSeq.seq

  (* `reconstructWalk (g, w)` reconstructs the stitched sequence along GFA 1.1 walk `w`. *)
  val reconstructWalk : graph * walk -> BioSeq.seq
end
```

#### `BIO_MSA` (`lib/bio/bio_msa_sig.sml`)

```sml
(* Multiple Sequence Alignment (MSA) data model, interchange codecs (Aligned
   FASTA, PHYLIP sequential & interleaved, Stockholm Pfam/HMMER, Clustal),
   gap trimming, consensus calling, Shannon entropy / information content, and
   pairwise identity matrices.

   Area: Science and engineering *)
signature BIO_MSA =
sig
  (* ---- Types ---- *)

  (* Supported MSA serialization formats. *)
  datatype format =
      AlignedFasta
    | PhylipSequential
    | PhylipInterleaved
    | Stockholm
    | Clustal

  (* One aligned row in an MSA. *)
  type row = {
    id : string,
    description : string option,
    aligned : BioSeq.seq  (* Includes gap characters `-` or `.`. *)
  }

  (* Stockholm per-file (`#=GF`), per-column (`#=GC`), per-sequence (`#=GS`), and per-residue (`#=GR`) annotations. *)
  type stockholm_meta = {
    gf : (string * string) list,
    gc : (string * string) list,
    gs : (string * string * string) list,
    gr : (string * string * string) list
  }

  (* Validated equal-width Multiple Sequence Alignment. *)
  type msa

  (* Per-column conservation statistics (used by `BioVizPlot` sequence logos). *)
  type column_profile = {
    columnIndex : int,
    counts : (char * int) list,
    gapFraction : real,
    shannonEntropyBits : real,
    informationBits : real, (* `log2(|A|) - H(col)` adjusted for small-sample correction. *)
    consensusChar : char
  }

  (* ---- Construction & Accessors ---- *)

  (* `fromRows {alphabet, rows, meta}` validates equal row widths and builds an `msa`.

     Raises: `BioError.BioError` with `Format` or `Alphabet` if rows are empty, have unequal widths, or violate `alphabet`. *)
  val fromRows : {
    alphabet : BioSeq.alphabet,
    rows : row list,
    meta : stockholm_meta option
  } -> msa

  (* `alphabetOf m` returns the sequence alphabet of `m`. *)
  val alphabetOf : msa -> BioSeq.alphabet

  (* `rowCount m` returns the number of aligned sequences in `m`. *)
  val rowCount : msa -> int

  (* `columnCount m` returns the alignment width (number of columns) of `m`. *)
  val columnCount : msa -> int

  (* `rows m` returns all aligned rows of `m`. *)
  val rows : msa -> row vector

  (* `stockholmMeta m` returns optional Stockholm annotation metadata carried by `m`. *)
  val stockholmMeta : msa -> stockholm_meta option

  (* `column (m, colIdx)` returns the vector of characters across all sequences at column `colIdx`.

     Raises: `Subscript` if `colIdx` is out of bounds. *)
  val column : msa * int -> char vector

  (* `sliceColumns (m, start, len)` extracts a contiguous sub-alignment of width `len`. *)
  val sliceColumns : msa * int * int -> msa

  (* `stripGapColumns {maxGapFraction} m` removes columns whose gap fraction strictly exceeds `maxGapFraction`. *)
  val stripGapColumns : {maxGapFraction : real} -> msa -> msa

  (* ---- Statistics & Consensus ---- *)

  (* `columnProfiles m` computes per-column symbol counts, entropy, information bits, and consensus character. *)
  val columnProfiles : msa -> column_profile vector

  (* `consensus {gapThreshold} m` builds the majority-rule consensus sequence of `m`. *)
  val consensus : {gapThreshold : real} -> msa -> BioSeq.seq

  (* `pairwiseIdentityMatrix m` computes the symmetric `N x N` fraction-identity matrix ignoring double-gap columns. *)
  val pairwiseIdentityMatrix : msa -> LinAlg.mat

  (* ---- Interchange Codecs ---- *)

  (* `parse {format, alphabet, limits} text` parses an MSA in `format` from `text`.

     Raises: `BioError.BioError` with `Format`, `Alphabet`, or `LimitExceeded`. *)
  val parse : {
    format : format,
    alphabet : BioSeq.alphabet,
    limits : BioLimits.limits
  } -> string -> msa

  (* `formatMsa fmt m` serializes `m` into Aligned FASTA, PHYLIP, Stockholm, or Clustal format. *)
  val formatMsa : format -> msa -> string
end
```

#### `BIO_ALIGN` (`lib/bio/bio_align_sig.sml`)

```sml
(* Pairwise and progressive multiple sequence alignment engine: Myers
   bit-parallel Levenshtein edit distance (`edlib`), Needleman-Wunsch,
   Smith-Waterman, semi-global/overlap, linear/affine Gotoh/2-piece dual-affine
   gaps, Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment
   (WFA), standard substitution matrices (BLOSUM/PAM/EDNAFULL/HOXD70),
   Karlin-Altschul statistics, and progressive MSA.

   Area: Science and engineering *)
signature BIO_ALIGN =
sig
  (* ---- Types ---- *)

  (* Substitution scoring matrix over ASCII sequence symbols. *)
  type subst_matrix

  (* Alignment locality mode. *)
  datatype align_mode =
      Global      (* Needleman-Wunsch end-to-end alignment. *)
    | Local       (* Smith-Waterman highest-scoring local substring alignment. *)
    | SemiGlobal  (* Free end gaps on target (query fits inside target, infix/glocal). *)
    | Overlap     (* Free leading/trailing end gaps for suffix-prefix overlap. *)

  (* Gap penalty model (`gapCost(k)` for gap of length `k >= 1`). *)
  datatype gap_model =
      LinearGap of int (* Penalty `k * ext` (`ext > 0`). *)
    | AffineGap of {openCost : int, extendCost : int} (* Gotoh penalty `openCost + k * extendCost`. *)
    | DualAffineGap of {
        open1 : int, extend1 : int,
        open2 : int, extend2 : int
      } (* KSW2-style 2-piece concave gap penalty `min(o1 + k*e1, o2 + k*e2)`. *)

  (* Algorithmic backend / acceleration strategy for DP alignment. *)
  datatype strategy =
      ExactDp                        (* Standard exact DP with full traceback. *)
    | Hirschberg                     (* Linear-space `O(min(m, n))` exact global/affine traceback. *)
    | Banded of {bandwidth : int}    (* Diagonal band `|i - j| <= bandwidth`. *)
    | XDrop of {drop : int}          (* Early termination when score drops `drop` below peak. *)
    | Wavefront                      (* Wavefront Alignment (WFA) in `O(n * s)` for affine gaps. *)

  (* Myers bit-parallel edit-distance locality mode (matching `edlib`). *)
  datatype myers_mode =
      MyersGlobal  (* `NW`: global Levenshtein distance. *)
    | MyersInfix   (* `HW`: semi-global query-in-target search. *)
    | MyersPrefix  (* `SHW`: prefix of target matching full query. *)

  (* Complete pairwise alignment configuration. *)
  type align_config = {
    mode : align_mode,
    matrix : subst_matrix,
    gaps : gap_model,
    strategy : strategy,
    limits : BioLimits.limits
  }

  (* Pairwise alignment result with SAMv1 CIGAR and aligned coordinates. *)
  type alignment = {
    score : int,
    queryStart : int,
    queryStop : int,
    targetStart : int,
    targetStop : int,
    cigar : BioSam.cigar_op list,
    matches : int,
    mismatches : int,
    gaps : int
  }

  (* Myers bit-parallel edit-distance hit. *)
  type myers_result = {
    editDistance : int,
    targetStart : int,
    targetStop : int,
    cigar : BioSam.cigar_op list option
  }

  (* Karlin-Altschul local alignment significance parameters and scores. *)
  type karlin_altschul = {
    lambda : real,
    k : real,
    bitScore : real,
    eValue : real
  }

  (* ---- Substitution Matrices ---- *)

  (* `dnaSimple {match, mismatch}` builds a simple DNA match/mismatch substitution matrix. *)
  val dnaSimple : {match : int, mismatch : int} -> subst_matrix

  (* Standard NCBI EDNAFULL IUPAC nucleotide substitution matrix. *)
  val ednafull : subst_matrix

  (* Standard HOXD70 mammalian genomic DNA substitution matrix. *)
  val hoxd70 : subst_matrix

  (* Standard Henikoff BLOSUM45 protein substitution matrix. *)
  val blosum45 : subst_matrix

  (* Standard Henikoff BLOSUM50 protein substitution matrix. *)
  val blosum50 : subst_matrix

  (* Standard Henikoff BLOSUM62 protein substitution matrix. *)
  val blosum62 : subst_matrix

  (* Standard Henikoff BLOSUM80 protein substitution matrix. *)
  val blosum80 : subst_matrix

  (* Standard Henikoff BLOSUM90 protein substitution matrix. *)
  val blosum90 : subst_matrix

  (* Standard Dayhoff PAM30 protein substitution matrix. *)
  val pam30 : subst_matrix

  (* Standard Dayhoff PAM70 protein substitution matrix. *)
  val pam70 : subst_matrix

  (* Standard Dayhoff PAM120 protein substitution matrix. *)
  val pam120 : subst_matrix

  (* Standard Dayhoff PAM250 protein substitution matrix. *)
  val pam250 : subst_matrix

  (* `customMatrix {alphabet, scores, defaultScore}` builds a custom substitution matrix. *)
  val customMatrix : {
    alphabet : BioSeq.alphabet,
    scores : (char * char * int) list,
    defaultScore : int
  } -> subst_matrix

  (* `substScore (m, a, b)` returns the substitution score between symbols `a` and `b`. *)
  val substScore : subst_matrix * char * char -> int

  (* ---- Pairwise Alignment & Myers Bit-Parallel ---- *)

  (* `align cfg (query, target)` computes an optimal alignment of `query` against `target` under `cfg`.

     Raises: `BioError.BioError` with `LimitExceeded` if `m * n > #maxAlignmentCells` for dense DP, or `InvalidArgument` on incompatible strategy/model. *)
  val align : align_config -> BioSeq.seq * BioSeq.seq -> alignment

  (* `myersEditDistance {mode, maxDistance, findCigar} (query, target)` runs O(mn / w) Myers bit-parallel Levenshtein distance.

     Returns `NONE` if `maxDistance` is set and the edit distance exceeds it. *)
  val myersEditDistance : {
    mode : myers_mode,
    maxDistance : int option,
    findCigar : bool
  } -> BioSeq.seq * BioSeq.seq -> myers_result option

  (* `renderPairwise (query, target, aln)` materializes gapped aligned query, midline, and target strings from `aln`. *)
  val renderPairwise : BioSeq.seq * BioSeq.seq * alignment -> {
    alignedQuery : string,
    midline : string,
    alignedTarget : string
  }

  (* `karlinAltschul {matrix, rawScore, queryLen, dbLen}` computes Karlin-Altschul `lambda`, `K`, bit-score, and E-value. *)
  val karlinAltschul : {
    matrix : subst_matrix,
    rawScore : int,
    queryLen : IntInf.int,
    dbLen : IntInf.int
  } -> karlin_altschul

  (* ---- Progressive Multiple Sequence Alignment ---- *)

  (* `progressiveMsa {matrix, gaps, refineIters, limits} seqs` aligns `seqs` via k-mer/pairwise guide tree and iterative profile refinement.

     Raises: `BioError.BioError` with `InvalidArgument` if fewer than 2 sequences are provided. *)
  val progressiveMsa : {
    matrix : subst_matrix,
    gaps : gap_model,
    refineIters : int,
    limits : BioLimits.limits
  } -> (string * BioSeq.seq) list -> BioMsa.msa
end
```

#### `BIO_FM_INDEX` (`lib/bio/bio_fm_index_sig.sml`)

```sml
(* Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP
   array, Burrows-Wheeler Transform (BWT), sampled FM-index with backward
   search and seed-and-extend approximate search, minimizer hash indexes, and
   Position Weight Matrix (PWM / PSSM) motif scanning with exact DP p-values.

   Area: Science and engineering *)
signature BIO_FM_INDEX =
sig
  (* ---- Types ---- *)

  (* Immutable compressed FM-index over a text or concatenated reference genome. *)
  type fm_index

  (* Immutable minimizer / syncmer seed index mapping 64-bit hashes to `(seqIdx, pos, isRev)` anchors. *)
  type minimizer_index

  (* Seed-and-extend match returned by approximate search or minimizer chaining. *)
  type search_hit = {
    pos : int,
    length : int,
    editDistance : int,
    isReverse : bool
  }

  (* Position Weight Matrix / Position-Specific Scoring Matrix for DNA or protein motif scanning. *)
  type pwm

  (* Single PWM motif hit exceeding a score or p-value threshold. *)
  type motif_hit = {
    pos : int,
    strand : BioCoord.strand,
    score : real,
    pValue : real
  }

  (* ---- SA-IS Suffix Array, LCP & BWT ---- *)

  (* `suffixArray s` computes the exact 0-based suffix array of `s` in O(n) time via SA-IS. *)
  val suffixArray : Word8Vector.vector -> int vector

  (* `lcpArray (s, sa)` computes the Longest Common Prefix array from `(s, sa)` in O(n) time via Kasai's algorithm. *)
  val lcpArray : Word8Vector.vector * int vector -> int vector

  (* `bwt s` computes the Burrows-Wheeler Transform and primary index of `s`. *)
  val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}

  (* `invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping. *)
  val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector

  (* ---- FM-Index ---- *)

  (* `buildFmIndex {occSampleRate, saSampleRate} seq` constructs a sampled FM-index over `seq`.

     Raises: `BioError.BioError` with `InvalidArgument` if sample rates are `<= 0`. *)
  val buildFmIndex : {occSampleRate : int, saSampleRate : int} -> BioSeq.seq -> fm_index

  (* `fmLength idx` returns the indexed sequence length. *)
  val fmLength : fm_index -> int

  (* `fmCount (idx, pattern)` counts exact occurrences of `pattern` in O(|pattern|) via backward search. *)
  val fmCount : fm_index * BioSeq.seq -> int

  (* `fmLocate (idx, pattern)` locates all 0-based start offsets of `pattern` in `idx`. *)
  val fmLocate : fm_index * BioSeq.seq -> int list

  (* `fmSearchApprox {maxEdits, checkRevComp} (idx, pattern)` finds all approximate occurrences within `maxEdits` using pigeonhole seeds + Myers verification. *)
  val fmSearchApprox : {
    maxEdits : int,
    checkRevComp : bool
  } -> fm_index * BioSeq.seq -> search_hit list

  (* ---- Minimizer Index ---- *)

  (* `buildMinimizerIndex {k, w, canonical} seqs` indexes `(w, k)`-minimizers across `seqs`. *)
  val buildMinimizerIndex : {k : int, w : int, canonical : bool} -> BioSeq.seq vector -> minimizer_index

  (* `queryMinimizers (idx, query)` returns `(targetIdx, targetPos, queryPos, sameStrand)` seed anchors for `query`. *)
  val queryMinimizers : minimizer_index * BioSeq.seq -> {
    targetIdx : int,
    targetPos : int,
    queryPos : int,
    sameStrand : bool
  } list

  (* ---- PWM / PSSM Motif Scanning ---- *)

  (* `pwmFromCounts {alphabet, counts, background, pseudocount}` builds a log-odds PWM from position count columns.

     Raises: `BioError.BioError` with `InvalidArgument` if `counts` is empty or invalid. *)
  val pwmFromCounts : {
    alphabet : BioSeq.alphabet,
    counts : (char * real) list vector,
    background : (char * real) list,
    pseudocount : real
  } -> pwm

  (* `pwmFromMsa {background, pseudocount} m` constructs a log-odds PWM directly from `m`. *)
  val pwmFromMsa : {background : (char * real) list, pseudocount : real} -> BioMsa.msa -> pwm

  (* `pwmLength p` returns the motif width in residues. *)
  val pwmLength : pwm -> int

  (* `pwmThresholdForPValue (p, alpha)` computes the exact score threshold achieving background p-value `<= alpha` via score-distribution DP. *)
  val pwmThresholdForPValue : pwm * real -> real

  (* `scanPwm {pValueThreshold, bothStrands} (p, seq)` scans `seq` and returns all motif hits meeting `pValueThreshold`. *)
  val scanPwm : {pValueThreshold : real, bothStrands : bool} -> pwm * BioSeq.seq -> motif_hit list
end
```

#### `BIO_HMM` (`lib/bio/bio_hmm_sig.sml`)

```sml
(* HMMER3 Plan-7 Profile Hidden Markov Models: construction from `BioMsa.msa`,
   HMMER3 `.hmm` text parser/writer, Viterbi, Forward, Backward, posterior
   state decoding, log-odds bit-scores, and Baum-Welch parameter estimation.

   Area: Science and engineering *)
signature BIO_HMM =
sig
  (* ---- Types ---- *)

  (* Immutable HMMER3 Plan-7 profile HMM with Match (`M`), Insert (`I`), and Delete (`D`) nodes. *)
  type profile

  (* Single state along a Viterbi or posterior-decoded path. *)
  datatype state =
      StateMatch of int   (* 1-based profile node `k` emitting a sequence residue. *)
    | StateInsert of int  (* 1-based profile node `k` emitting an inserted residue. *)
    | StateDelete of int  (* 1-based profile node `k` silent deletion. *)
    | StateFlankN         (* N-terminal unaligned flanking state. *)
    | StateFlankC         (* C-terminal unaligned flanking state. *)
    | StateFlankJ         (* Multi-hit joining state between domains. *)

  (* Alignment mode for Plan-7 scoring. *)
  datatype score_mode =
      LocalUniHit    (* Local single-domain alignment (HMMER3 default). *)
    | LocalMultiHit  (* Local multi-domain alignment allowing `J` loops. *)
    | GlocalUniHit   (* Full-model glocal single-domain alignment. *)

  (* Viterbi decoding result with bit-score and aligned path. *)
  type viterbi_result = {
    logOddsBits : real,
    path : state vector,
    seqStart : int,
    seqStop : int,
    modelStart : int,
    modelStop : int
  }

  (* Forward-Backward posterior decoding summary. *)
  type forward_backward_result = {
    forwardLogOddsBits : real,
    posteriorMatchProbs : real vector (* Per-sequence-position posterior probability of being in any `Match` state. *)
  }

  (* ---- Construction & HMMER3 .hmm Codec ---- *)

  (* `buildFromMsa {name, maxGapFrac, pseudocount} m` constructs a Plan-7 profile HMM from `m`.

     Raises: `BioError.BioError` with `InvalidArgument` if no match columns survive `maxGapFrac`. *)
  val buildFromMsa : {
    name : string,
    maxGapFrac : real,
    pseudocount : real
  } -> BioMsa.msa -> profile

  (* `nameOf p` returns the profile name of `p`. *)
  val nameOf : profile -> string

  (* `alphabetOf p` returns the sequence alphabet (`Dna`, `Rna`, or `Protein`) of `p`. *)
  val alphabetOf : profile -> BioSeq.alphabet

  (* `modelLength p` returns the number of match nodes `M` in `p`. *)
  val modelLength : profile -> int

  (* `parseHmmer3 lim text` parses one or more HMMER3/f `.hmm` profiles from `text`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseHmmer3 : BioLimits.limits -> string -> profile list

  (* `formatHmmer3 p` serializes `p` into valid HMMER3/f `.hmm` text format. *)
  val formatHmmer3 : profile -> string

  (* ---- Scoring, Decoding & Baum-Welch ---- *)

  (* `viterbi mode (p, seq)` finds the optimal Plan-7 state path and log-odds bit-score of `seq` against `p`. *)
  val viterbi : score_mode -> profile * BioSeq.seq -> viterbi_result

  (* `forward mode (p, seq)` computes the full Forward log-odds bit-score summing over all valid paths in log-space. *)
  val forward : score_mode -> profile * BioSeq.seq -> real

  (* `forwardBackward mode (p, seq)` computes the Forward log-odds score and per-position posterior match probabilities. *)
  val forwardBackward : score_mode -> profile * BioSeq.seq -> forward_backward_result

  (* `baumWelch {mode, maxIters, tol} (p, seqs)` refines emission and transition probabilities of `p` via EM on `seqs`. *)
  val baumWelch : {
    mode : score_mode,
    maxIters : int,
    tol : real
  } -> profile * BioSeq.seq list -> {profile : profile, logLikelihood : real, iterations : int}
end
```

#### `BIO_PILEUP` (`lib/bio/bio_pileup_sig.sml`)

```sml
(* Streaming alignment pileup engine over coordinate-sorted `BioSam`, `BioBam`,
   and `BioCram` streams: per-locus base/quality/strand/indel columns, depth
   histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
   (`GL`/`PL`) bridging directly to `BioVcf`.

   Area: Science and engineering *)
signature BIO_PILEUP =
sig
  (* ---- Types ---- *)

  (* One aligned read observation at a genomic locus. *)
  type base_call = {
    base : char option,          (* `NONE` if spanned by a reference deletion (`*`). *)
    qual : int,                  (* Phred base quality (`0..93`). *)
    mapq : int,                  (* Read mapping quality (`0..254`). *)
    strand : BioCoord.strand,
    isReadStart : bool,
    isReadEnd : bool,
    indelAfter : string option   (* `SOME "+AC"` for insertion or `SOME "-TT"` for deletion immediately after this base. *)
  }

  (* Complete pileup column at a single reference locus. *)
  type column = {
    refId : int,
    chrom : string,
    pos : BioCoord.pos,
    refBase : char option,
    depth : int,
    calls : base_call vector
  }

  (* Filtering and cap configuration for streaming pileup. *)
  type config = {
    minMapq : int,
    minBaseQual : int,
    excludeFlags : Word16.word,  (* Default: unmapped | secondary | qcFail | duplicate. *)
    maxDepth : int,              (* Cap active reads buffered per locus to keep memory O(maxDepth). *)
    skipZeroDepth : bool,
    reference : BioFasta.indexed option
  }

  (* Per-base diploid genotype likelihoods and consensus call at one pileup locus. *)
  type locus_call = {
    chrom : string,
    pos : BioCoord.pos,
    refBase : char,
    altBases : char list,
    depth : int,
    consensusBase : char,
    phredLikelihoods : int list, (* Phred-scaled `PL` normalized so minimum is `0`. *)
    qualPhred : real
  }

  (* Depth and breadth-of-coverage summary across a target region or genome. *)
  type depth_summary = {
    region : BioCoord.region,
    coveredBases : Int64.int,
    totalBases : Int64.int,
    meanDepth : real,
    medianDepth : real,
    maxDepth : int,
    fractionAtLeast : (int * real) list (* E.g., `[(1, 0.99), (10, 0.95), (30, 0.80)]`. *)
  }

  (* Mutable O(maxDepth)-memory streaming pileup cursor over any coordinate-sorted record stream. *)
  type engine

  (* ---- Default Config & Streaming Pileup ---- *)

  (* Default pileup config (`minMapq = 0`, `minBaseQual = 13`, `maxDepth = 8000`, `skipZeroDepth = true`). *)
  val defaultConfig : config

  (* `openEngine cfg {header, nextRecord}` creates a streaming pileup cursor over any coordinate-sorted alignment source. *)
  val openEngine : config -> {
    header : BioSam.header,
    nextRecord : unit -> BioSam.record option
  } -> engine

  (* `nextColumn eng` advances and returns the next pileup `column`, or `NONE` at EOF.

     Raises: `BioError.BioError` with `Format` if input records are not coordinate-sorted. *)
  val nextColumn : engine -> column option

  (* `callLocus {priorHet} col` computes exact diploid error-model genotype likelihoods (`PL`) and consensus call for `col`. *)
  val callLocus : {priorHet : real} -> column -> locus_call

  (* `locusCallToVcf (hdr, sampleName, call)` converts a non-reference `locus_call` into a `BioVcf.record`. *)
  val locusCallToVcf : BioVcf.header * string * locus_call -> BioVcf.record

  (* `summarizeDepth {thresholds} (eng, region)` streams `eng` over `region` in bounded memory to compute `depth_summary`. *)
  val summarizeDepth : {thresholds : int list} -> engine * BioCoord.region -> depth_summary
end
```

#### `BIO_POPGEN` (`lib/bio/bio_popgen_sig.sml`)

```sml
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
```

#### `BIO_PHYLO` (`lib/bio/bio_phylo_sig.sml`)

```sml
(* Phylogenetic tree data model, Newick (including NHX and BEAST/FigTree
   extended comments) and NEXUS (`TAXA`, `TREES`, `CHARACTERS`, `DATA`,
   `DISTANCES`) codecs, and exact tree algebra: rooting, midpoint rooting,
   O(1) Euler-tour LCA, patristic distances, splits, Robinson-Foulds distance,
   pruning, ladderization, and consensus trees.

   Area: Science and engineering *)
signature BIO_PHYLO =
sig
  (* ---- Types ---- *)

  (* Key-value metadata parsed from NHX (`[&&NHX:k=v]`) or BEAST (`[&k=v,...]`) node comments. *)
  type node_meta = (string * string) list

  (* Immutable phylogenetic tree node with optional label, branch length, support value, and metadata. *)
  datatype node = Node of {
    id : int,
    name : string option,
    branchLength : real option,
    support : real option,
    meta : node_meta,
    children : node list
  }

  (* Named phylogenetic tree distinguishing rooted vs unrooted interpretation. *)
  type tree = {
    name : string option,
    rooted : bool,
    root : node
  }

  (* Parsed NEXUS file containing taxa, trees, optional alignment matrix, and optional distance matrix. *)
  type nexus_doc = {
    taxa : string vector,
    trees : tree list,
    characters : BioMsa.msa option,
    distances : {labels : string vector, matrix : LinAlg.mat} option
  }

  (* Bipartition / clade split over a canonical leaf ordering. *)
  type split = {
    taxa : string vector,
    sideA : bool vector,
    branchLength : real option
  }

  (* Robinson-Foulds and branch-score tree comparison metrics. *)
  type rf_distance = {
    rf : int,              (* Unweighted symmetric difference of non-trivial splits. *)
    maxRf : int,           (* Maximum possible RF for the shared leaf set. *)
    normalizedRf : real,   (* `rf / maxRf` in `[0.0, 1.0]`. *)
    weightedRf : real      (* Sum of absolute branch-length differences across all splits. *)
  }

  (* Consensus tree rule across a bootstrap or posterior tree collection. *)
  datatype consensus_rule =
      StrictConsensus        (* Splits present in 100% of trees. *)
    | MajorityRule           (* Splits present in `> 50%` of trees. *)
    | ExtendedMajorityRule   (* Greedy compatible splits down to any frequency. *)
    | ThresholdConsensus of real (* Splits with frequency `>= p` in `(0.5, 1.0]`. *)

  (* Precomputed O(1) lowest-common-ancestor lookup index for a tree. *)
  type lca_index

  (* ---- Newick & NEXUS Codecs ---- *)

  (* `parseNewick lim text` parses a single Newick tree (supporting quoted names, branch lengths, support labels, NHX, and BEAST comments).

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseNewick : BioLimits.limits -> string -> tree

  (* `parseNewickMany lim text` parses one or more semicolon-terminated Newick trees from `text`. *)
  val parseNewickMany : BioLimits.limits -> string -> tree list

  (* `formatNewick {includeMeta, precision} t` serializes `t` into canonical Newick syntax. *)
  val formatNewick : {includeMeta : bool, precision : int} -> tree -> string

  (* `parseNexus lim text` parses a `#NEXUS` file (`TAXA`, `TREES` + `TRANSLATE`, `CHARACTERS`/`DATA`, `DISTANCES`).

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val parseNexus : BioLimits.limits -> string -> nexus_doc

  (* `formatNexus doc` serializes `doc` into valid `#NEXUS` format. *)
  val formatNexus : nexus_doc -> string

  (* ---- Tree Queries, Rooting & Manipulation ---- *)

  (* `leafNames t` returns all tip/leaf labels in left-to-right pre-order. *)
  val leafNames : tree -> string list

  (* `nodeCount t` returns total nodes (internal + leaves) in `t`. *)
  val nodeCount : tree -> int

  (* `totalBranchLength t` returns the sum of all branch lengths in `t`. *)
  val totalBranchLength : tree -> real

  (* `buildLca t` preprocesses `t` for O(1) lowest-common-ancestor queries. *)
  val buildLca : tree -> lca_index

  (* `lca (idx, leafA, leafB)` returns the node ID of the lowest common ancestor of `leafA` and `leafB`.

     Raises: `BioError.BioError` with `InvalidArgument` if either leaf is absent. *)
  val lca : lca_index * string * string -> int

  (* `patristicDistance (t, leafA, leafB)` computes the branch-length path distance between `leafA` and `leafB`. *)
  val patristicDistance : tree * string * string -> real

  (* `patristicMatrix t` computes the full symmetric pairwise patristic distance matrix over `leafNames t`. *)
  val patristicMatrix : tree -> {labels : string vector, matrix : LinAlg.mat}

  (* `rerootOutgroup (t, outgroupLeaf)` reroots `t` on the branch leading to `outgroupLeaf`. *)
  val rerootOutgroup : tree * string -> tree

  (* `rerootMidpoint t` reroots `t` at the midpoint of its longest tip-to-tip path. *)
  val rerootMidpoint : tree -> tree

  (* `pruneLeaves (t, keepLeaves)` induces the minimal subtree connecting `keepLeaves`, suppressing degree-2 nodes and summing collapsed branch lengths. *)
  val pruneLeaves : tree * string list -> tree

  (* `extractClade (t, nodeId)` extracts the rooted subtree descending from `nodeId`. *)
  val extractClade : tree * int -> tree

  (* `ladderize {ascending} t` reorders sibling subtrees by descending or ascending clade leaf count. *)
  val ladderize : {ascending : bool} -> tree -> tree

  (* ---- Splits, Robinson-Foulds & Consensus ---- *)

  (* `splits t` extracts all canonical bipartitions (unrooted) or clades (rooted) of `t`. *)
  val splits : tree -> split list

  (* `robinsonFoulds (t1, t2)` computes unweighted, normalized, and weighted Robinson-Foulds distance between trees over identical leaf sets.

     Raises: `BioError.BioError` with `InvalidArgument` if leaf sets differ. *)
  val robinsonFoulds : tree * tree -> rf_distance

  (* `consensus rule trees` computes the strict, majority-rule, extended majority-rule, or threshold consensus tree with split support values.

     Raises: `BioError.BioError` with `InvalidArgument` if `trees` is empty or leaf sets differ. *)
  val consensus : consensus_rule -> tree list -> tree
end
```

#### `BIO_PHYLO_XML` (`lib/bio/bio_phylo_xml_sig.sml`)

```sml
(* Demand-loaded PhyloXML 1.10 codec over `lib/xml`, translating bidirectionally
   between `Xml.document` and `BioPhylo.tree` while preserving taxonomy,
   molecular sequences, branch colors, confidence values, and gene-duplication /
   speciation events.

   Area: Science and engineering *)
signature BIO_PHYLO_XML =
sig
  (* ---- Types ---- *)

  (* Parsed PhyloXML confidence element (`<confidence type="bootstrap">98</confidence>`). *)
  type confidence = {
    kind : string,
    value : real
  }

  (* Parsed PhyloXML taxonomy annotation. *)
  type taxonomy = {
    id : string option,
    code : string option,
    scientificName : string option,
    commonName : string option,
    rank : string option
  }

  (* Parsed PhyloXML evolutionary event counts on an internal clade. *)
  type events = {
    duplications : int option,
    speciations : int option,
    losses : int option,
    eventType : string option
  }

  (* Rich PhyloXML clade record paired with its converted `BioPhylo.tree`. *)
  type phylo_record = {
    name : string option,
    description : string option,
    tree : BioPhylo.tree,
    taxonomies : (int * taxonomy) list,
    confidences : (int * confidence list) list,
    events : (int * events) list,
    branchColors : (int * {r : int, g : int, b : int}) list
  }

  (* ---- Codecs ---- *)

  (* `fromXml lim doc` extracts all `<phylogeny>` trees and annotations from PhyloXML `doc`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val fromXml : BioLimits.limits -> Xml.document -> phylo_record list

  (* `parse lim xmlText` parses UTF-8 PhyloXML 1.10 text into `phylo_record list`. *)
  val parse : BioLimits.limits -> string -> phylo_record list

  (* `toXml recs` serializes `recs` into a valid PhyloXML 1.10 `Xml.document`. *)
  val toXml : phylo_record list -> Xml.document

  (* `format recs` serializes `recs` as formatted PhyloXML 1.10 text. *)
  val format : phylo_record list -> string

  (* `fromTree t` wraps a plain `BioPhylo.tree` into a `phylo_record` ready for PhyloXML export. *)
  val fromTree : BioPhylo.tree -> phylo_record
end
```

#### `BIO_PHYLO_INFER` (`lib/bio/bio_phylo_infer_sig.sml`)

```sml
(* Evolutionary substitution models and phylogenetic tree inference: pairwise
   evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson,
   JTT, WAG), UPGMA, Neighbor-Joining (NJ), BioNJ, Fitch & Sankoff Maximum
   Parsimony, Felsenstein pruning Maximum Likelihood (JC69, K80, F81, HKY85,
   GTR + Yang discrete Gamma + Invariant sites + NNI/SPR topology search),
   and Felsenstein nonparametric bootstrap support mapping.

   Area: Science and engineering *)
signature BIO_PHYLO_INFER =
sig
  (* ---- Types ---- *)

  (* Pairwise evolutionary distance estimator model. *)
  datatype dist_model =
      PDistance    (* Uncorrected fraction of differing sites. *)
    | Jc69         (* Jukes-Cantor (1969) equal-rate nucleotide correction. *)
    | K80          (* Kimura 2-parameter (1980) transition/transversion correction. *)
    | F81          (* Felsenstein (1981) unequal base frequencies. *)
    | F84          (* Felsenstein (1984) Ts/Tv + unequal base frequencies. *)
    | Tn93         (* Tamura-Nei (1993) separate purine/pyrimidine transitions. *)
    | LogDet       (* Lake / Lockhart LogDet non-stationary distance. *)
    | Poisson      (* Protein Poisson correction `-ln(1 - p)`. *)
    | Jtt          (* Protein Jones-Taylor-Thornton ML pairwise distance. *)
    | Wag          (* Protein Whelan-Goldman ML pairwise distance. *)

  (* Continuous-time Markov substitution model for Felsenstein ML likelihood. *)
  datatype ml_model =
      MlJc69
    | MlK80 of {kappa : real}
    | MlF81 of {freqs : real * real * real * real}
    | MlHky85 of {kappa : real, freqs : real * real * real * real}
    | MlGtr of {
        rates : {ac : real, ag : real, at : real, cg : real, ct : real, gt : real},
        freqs : real * real * real * real
      }

  (* Among-site rate heterogeneity model (Yang 1994 discrete Gamma + invariant sites). *)
  type rate_model = {
    gammaCategories : int, (* `1` disables Gamma; typically `4` discrete median/mean categories. *)
    alpha : real,          (* Gamma shape parameter `alpha > 0`. *)
    propInvariant : real   (* Proportion of invariant sites `pInv in [0, 1)`. *)
  }

  (* Topology search heuristic for Maximum Likelihood inference. *)
  datatype search_mode =
      FixedTopology  (* Optimize branch lengths and model parameters on the starting tree only. *)
    | SearchNni      (* Nearest-Neighbor Interchange hill-climbing. *)
    | SearchSpr      (* Subtree Pruning and Regrafting + NNI hill-climbing. *)

  (* Named symmetric distance matrix used by UPGMA, NJ, and BioNJ. *)
  type dist_matrix = {
    labels : string vector,
    matrix : LinAlg.mat
  }

  (* Maximum Likelihood evaluation / inference result. *)
  type ml_result = {
    tree : BioPhylo.tree,
    logLikelihood : real,
    aic : real,
    bic : real,
    model : ml_model,
    rates : rate_model,
    nniMoves : int,
    sprMoves : int
  }

  (* ---- Distance Matrices & Distance-Based Reconstruction ---- *)

  (* `distanceMatrix model m` computes the pairwise evolutionary distance matrix of alignment `m` under `model`.

     Raises: `BioError.BioError` with `InvalidArgument` if `model` is incompatible with `BioMsa.alphabetOf m`. *)
  val distanceMatrix : dist_model -> BioMsa.msa -> dist_matrix

  (* `upgma dm` reconstructs an ultrametric rooted tree from `dm` via UPGMA. *)
  val upgma : dist_matrix -> BioPhylo.tree

  (* `neighborJoining dm` reconstructs an additive unrooted tree from `dm` via Saitou-Nei Neighbor-Joining. *)
  val neighborJoining : dist_matrix -> BioPhylo.tree

  (* `bioNj dm` reconstructs an unrooted tree from `dm` via Gascuel (1997) variance-weighted BioNJ. *)
  val bioNj : dist_matrix -> BioPhylo.tree

  (* ---- Maximum Parsimony ---- *)

  (* `parsimonyScoreFitch (t, m)` computes the exact Fitch (1971) unweighted parsimony score of `t` on `m`. *)
  val parsimonyScoreFitch : BioPhylo.tree * BioMsa.msa -> int

  (* `parsimonyScoreSankoff {stepCost} (t, m)` computes the exact weighted Sankoff (1975) parsimony score of `t` on `m`. *)
  val parsimonyScoreSankoff : {stepCost : char * char -> int} -> BioPhylo.tree * BioMsa.msa -> int

  (* `inferParsimony {seed, restarts} m` searches for a minimum-parsimony tree via stepwise addition + SPR/NNI. *)
  val inferParsimony : {seed : Word64.word, restarts : int} -> BioMsa.msa -> {
    tree : BioPhylo.tree,
    score : int
  }

  (* ---- Felsenstein Pruning Maximum Likelihood & Bootstrap ---- *)

  (* `uniformRates` is single-rate homogeneity (`gammaCategories = 1`, `alpha = 1.0`, `propInvariant = 0.0`). *)
  val uniformRates : rate_model

  (* `logLikelihood {model, rates} (t, m)` evaluates the exact Felsenstein pruning log-likelihood of `(t, m)` with log-space underflow scaling. *)
  val logLikelihood : {model : ml_model, rates : rate_model} -> BioPhylo.tree * BioMsa.msa -> real

  (* `inferMl {model, rates, search, optimizeModel, startTree, maxIters, tol} m` infers the Maximum Likelihood tree, branch lengths, and AIC/BIC. *)
  val inferMl : {
    model : ml_model,
    rates : rate_model,
    search : search_mode,
    optimizeModel : bool,
    startTree : BioPhylo.tree option,
    maxIters : int,
    tol : real
  } -> BioMsa.msa -> ml_result

  (* `bootstrap {replicates, seed, infer} (refTree, m)` computes nonparametric column-bootstrap support on `refTree`.

     Draws `replicates` resampled alignments deterministically via `Random.gen`,
     runs `infer` on each replicate, and maps 0..100 split support onto `refTree`. *)
  val bootstrap : {
    replicates : int,
    seed : Word64.word,
    infer : BioMsa.msa -> BioPhylo.tree
  } -> BioPhylo.tree * BioMsa.msa -> {
    annotatedTree : BioPhylo.tree,
    replicateTrees : BioPhylo.tree list
  }
end
```

#### `BIO_PRETTY` (`lib/bio/bio_pretty_sig.sml`)

```sml
(* Demand-loaded human-readable `lib/pretty` layout and structured `lib/json`
   export formatters for `lib/bio` sequences, alignments, MSAs, SAM/BAM
   `flagstat`/`idxstats`, VCF/GFF/BED summaries, ASCII cladograms, and
   population-genetics reports.

   Area: Science and engineering *)
signature BIO_PRETTY =
sig
  (* ---- Types ---- *)

  (* Semantic syntax roles attached to `Pretty.doc` output for terminal/HTML styling. *)
  datatype role =
      HeaderRole
    | IdRole
    | BaseARole
    | BaseCRole
    | BaseGRole
    | BaseTRole
    | AmbigRole
    | GapRole
    | MatchRole
    | MismatchRole
    | CoordRole
    | MetricRole
    | BranchRole

  (* ---- Pretty.doc Formatters ---- *)

  (* `alignmentDoc {lineWidth, queryName, targetName} (q, t, aln)` formats a BLAST-style wrapped pairwise alignment with coordinates and midline. *)
  val alignmentDoc : {
    lineWidth : int,
    queryName : string,
    targetName : string
  } -> BioSeq.seq * BioSeq.seq * BioAlign.alignment -> role Pretty.doc

  (* `msaDoc {blockWidth} m` formats `m` as interleaved Clustal-style blocks with consensus line. *)
  val msaDoc : {blockWidth : int} -> BioMsa.msa -> role Pretty.doc

  (* `flagstatDoc fs` formats `fs` in `samtools flagstat` tabular layout. *)
  val flagstatDoc : BioBam.flagstat -> role Pretty.doc

  (* `idxstatsDoc rows` formats `rows` in `samtools idxstats` tabular layout. *)
  val idxstatsDoc : BioBam.idxstats_row list -> role Pretty.doc

  (* `fastqQcDoc qc` formats a FASTQ QC summary report. *)
  val fastqQcDoc : BioFastq.qc_summary -> role Pretty.doc

  (* `cladogramDoc {maxWidth, showSupport, showLengths} t` renders `t` as a clean ASCII rectangular cladogram/phylogram. *)
  val cladogramDoc : {
    maxWidth : int,
    showSupport : bool,
    showLengths : bool
  } -> BioPhylo.tree -> role Pretty.doc

  (* `diversityDoc stats` formats a population-genetics diversity and Tajima's D summary table. *)
  val diversityDoc : BioPopGen.diversity_stats list -> role Pretty.doc

  (* ---- JSON Export Bridges ---- *)

  (* `flagstatToJson fs` encodes `fs` as a structured `Json.value`. *)
  val flagstatToJson : BioBam.flagstat -> Json.value

  (* `fastqQcToJson qc` encodes `qc` as a structured `Json.value`. *)
  val fastqQcToJson : BioFastq.qc_summary -> Json.value

  (* `vcfRecordToJson item` encodes a VCF/BCF variant record as a `Json.value`. *)
  val vcfRecordToJson : BioVcf.record -> Json.value

  (* `phyloToJson t` encodes a phylogenetic tree (nodes, branch lengths, support, metadata) as a `Json.value`. *)
  val phyloToJson : BioPhylo.tree -> Json.value

  (* `gwasHitToJson hit` encodes a GWAS association hit as a `Json.value`. *)
  val gwasHitToJson : BioPopGen.gwas_hit -> Json.value
end
```

### Part 2: `lib/bio/viz` (`4` Sealed Demand-Loaded Visualization Modules)

#### `lib/bio/viz/library.build`

```sml
(* Pure Standard ML '97 bioinformatics visualizations over lib/draw, lib/svg,
   lib/viz, lib/plot, and lib/bio (docs/plans/lib/bio.md). Rune-only (AGENTS.md). *)
requires collections color geom2d font image draw svg viz plot bio end
exports (signature BIO_VIZ_THEME, structure BioVizTheme,
         signature BIO_VIZ_PHYLO, structure BioVizPhylo,
         signature BIO_VIZ_TRACK, structure BioVizTrack,
         signature BIO_VIZ_PLOT, structure BioVizPlot)
annotate "demand" in
  bio_viz_theme_sig.sml   bio_viz_theme.sml
  bio_viz_phylo_sig.sml   bio_viz_phylo.sml
  bio_viz_track_sig.sml   bio_viz_track.sml
  bio_viz_plot_sig.sml    bio_viz_plot.sml
end
```

#### `BIO_VIZ_THEME` (`lib/bio/viz/bio_viz_theme_sig.sml`)

```sml
(* Colorblind-safe bioinformatics color palettes and publication visual themes
   for nucleotides, amino acids (ClustalX / RasMol / hydrophobicity), Phred
   quality ramps, gene features, variant classes, and phylogenetic clades over
   `lib/color` and `lib/viz`.

   Area: Science and engineering *)
signature BIO_VIZ_THEME =
sig
  (* ---- Types ---- *)

  (* Standard amino-acid coloring schemes. *)
  datatype protein_palette =
      ClustalX
    | RasMol
    | Hydrophobicity
    | Zappo

  (* Complete bioinformatics visualization theme extending `VizTheme.t`. *)
  type theme = {
    base : VizTheme.t,
    nucleotideColor : char -> Color.t,
    proteinColor : protein_palette -> char -> Color.t,
    qualColor : int -> Color.t,
    exonFill : Color.t,
    cdsFill : Color.t,
    utrFill : Color.t,
    intronStroke : Color.t,
    plusStrandFill : Color.t,
    minusStrandFill : Color.t,
    mismatchFill : Color.t,
    indelStroke : Color.t,
    branchStroke : Color.t,
    cladePalette : Color.t vector
  }

  (* ---- Presets ---- *)

  (* Clean light publication theme with Okabe-Ito colorblind-safe nucleotide and clade colors. *)
  val publication : theme

  (* High-contrast dark-background theme for screens and slide decks. *)
  val dark : theme

  (* Grayscale print-safe theme using luminance and stroke-pattern distinctions. *)
  val grayscale : theme
end
```

#### `BIO_VIZ_PHYLO` (`lib/bio/viz/bio_viz_phylo_sig.sml`)

```sml
(* Pure-SML phylogenetic tree rendering (rectangular, slanted, and radial /
   circular phylograms and cladograms) with branch-length scale bars, bootstrap
   support badges, clade highlights, and tip annotation strips over `lib/draw`,
   `lib/svg`, and `lib/viz`.

   Area: Science and engineering *)
signature BIO_VIZ_PHYLO =
sig
  (* ---- Types ---- *)

  (* Tree geometric layout style. *)
  datatype layout =
      Rectangular  (* Orthogonal rectangular phylogram / cladogram. *)
    | Slanted      (* Diagonal / slanted cladogram branches. *)
    | Circular     (* Radial circular tree spanning `[0, 360)` degrees. *)
    | Fan of {startDeg : real, sweepDeg : real} (* Partial circular fan tree. *)

  (* Colored background highlight spanning all descendants of a clade root node. *)
  type clade_highlight = {
    nodeId : int,
    label : string option,
    fill : Color.t
  }

  (* Configuration for phylogenetic tree rendering. *)
  type config = {
    layout : layout,
    useBranchLengths : bool,
    widthPt : real,
    heightPt : real,
    title : string option,
    showTipLabels : bool,
    showSupport : bool,
    minSupportToShow : real,
    showScaleBar : bool,
    highlights : clade_highlight list,
    collapsedNodes : (int * string) list,
    tipColors : (string * Color.t) list,
    theme : BioVizTheme.theme
  }

  (* ---- Default Config & Renderers ---- *)

  (* Default rectangular phylogram configuration (`480 x 360 pt`, `BioVizTheme.publication`). *)
  val defaultConfig : config

  (* `toDraw (book, cfg, t)` renders phylogenetic tree `t` into a `Draw.scene` using font book `book`. *)
  val toDraw : FontBook.t * config * BioPhylo.tree -> Draw.scene

  (* `toPanel (cfg, t)` lifts phylogenetic tree `t` into a composable `VizFigure.panel`. *)
  val toPanel : config * BioPhylo.tree -> VizFigure.panel

  (* `toSvg (book, cfg, t)` renders `t` directly into a typed `Svg.document`. *)
  val toSvg : FontBook.t * config * BioPhylo.tree -> Svg.document
end
```

#### `BIO_VIZ_TRACK` (`lib/bio/viz/bio_viz_track_sig.sml`)

```sml
(* Multi-track genome browser figure renderer: genomic coordinate axis ruler,
   GFF3/GTF gene/exon/CDS/UTR transcript models with strand arrows, BED
   intervals, BigWig/bedGraph/pileup coverage histograms, stacked BAM read
   alignments with mismatch/indel markers, and VCF variant lollipops.

   Area: Science and engineering *)
signature BIO_VIZ_TRACK =
sig
  (* ---- Types ---- *)

  (* Single horizontal track aligned to a shared genomic window `BioCoord.region`. *)
  datatype track =
      RulerTrack of {label : string}
    | GeneTrack of {label : string, models : BioGff.gene_model list, heightPt : real}
    | BedTrack of {label : string, records : BioBed.record list, heightPt : real}
    | SignalTrack of {
        label : string,
        intervals : BioBigWig.wig_interval list,
        yRange : (real * real) option,
        fill : Color.t option,
        heightPt : real
      }
    | PileupTrack of {
        label : string,
        columns : BioPileup.column list,
        heightPt : real
      }
    | AlignmentTrack of {
        label : string,
        header : BioSam.header,
        records : BioSam.record list,
        reference : BioSeq.seq option,
        maxRows : int,
        heightPt : real
      }
    | VariantTrack of {
        label : string,
        records : BioVcf.record list,
        heightPt : real
      }

  (* Multi-track genome browser layout configuration. *)
  type config = {
    window : BioCoord.region,
    widthPt : real,
    title : string option,
    trackGapPt : real,
    theme : BioVizTheme.theme
  }

  (* ---- Default Config & Renderers ---- *)

  (* `defaultConfig window` returns a default 640 pt wide multi-track browser config for `window`. *)
  val defaultConfig : BioCoord.region -> config

  (* `toDraw (book, cfg, tracks)` renders stacked aligned genome tracks into a `Draw.scene`. *)
  val toDraw : FontBook.t * config * track list -> Draw.scene

  (* `toPanel (cfg, tracks)` lifts the multi-track genome view into a composable `VizFigure.panel`. *)
  val toPanel : config * track list -> VizFigure.panel

  (* `toSvg (book, cfg, tracks)` renders the multi-track genome view directly into an `Svg.document`. *)
  val toSvg : FontBook.t * config * track list -> Svg.document
end
```

#### `BIO_VIZ_PLOT` (`lib/bio/viz/bio_viz_plot_sig.sml`)

```sml
(* Bioinformatics data visualizations over `lib/plot` and `lib/draw`:
   self/pairwise sequence dotplots, MSA alignment tracks with Shannon
   information sequence logos, Manhattan GWAS plots, differential-expression /
   effect-size Volcano plots, and GWAS Q-Q plots with genomic inflation
   `lambda_GC`.

   Area: Science and engineering *)
signature BIO_VIZ_PLOT =
sig
  (* ---- Types ---- *)

  (* Configuration for a pairwise or self k-mer / alignment dotplot. *)
  type dotplot_config = {
    title : string option,
    xLabel : string,
    yLabel : string,
    kmerSize : int,
    checkRevComp : bool,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  }

  (* Configuration for an MSA alignment track and Shannon sequence logo figure. *)
  type msa_logo_config = {
    title : string option,
    startCol : int,
    endCol : int option,
    showLogo : bool,
    showConservation : bool,
    proteinPalette : BioVizTheme.protein_palette,
    widthPt : real,
    theme : BioVizTheme.theme
  }

  (* Configuration for a chromosome-colored GWAS Manhattan plot. *)
  type manhattan_config = {
    title : string option,
    genomeWideP : real,       (* Typically `5.0e~8`. *)
    suggestiveP : real,       (* Typically `1.0e~5`. *)
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  }

  (* Point input for a Volcano plot (`log2FoldChange` vs `pValue`). *)
  type volcano_point = {
    label : string option,
    log2Fc : real,
    pValue : real
  }

  (* Configuration for a Volcano plot. *)
  type volcano_config = {
    title : string option,
    fcThreshold : real,
    pThreshold : real,
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  }

  (* ---- Plot & Scene Builders ---- *)

  (* `dotplot (cfg, seqX, seqY)` builds a `Plot.plot2d` pairwise/self k-mer dotplot highlighting forward and reverse-complement diagonals. *)
  val dotplot : dotplot_config * BioSeq.seq * BioSeq.seq -> Plot.plot2d

  (* `msaLogoToDraw (book, cfg, m)` renders an MSA block with optional Shannon information-bits sequence logo into a `Draw.scene`. *)
  val msaLogoToDraw : FontBook.t * msa_logo_config * BioMsa.msa -> Draw.scene

  (* `msaLogoToPanel (cfg, m)` lifts the MSA + sequence logo figure into a `VizFigure.panel`. *)
  val msaLogoToPanel : msa_logo_config * BioMsa.msa -> VizFigure.panel

  (* `manhattanPlot (cfg, hits)` builds a `Plot.plot2d` GWAS Manhattan plot with alternating chromosome colors and significance thresholds. *)
  val manhattanPlot : manhattan_config * BioPopGen.gwas_hit list -> Plot.plot2d

  (* `volcanoPlot (cfg, pts)` builds a `Plot.plot2d` Volcano plot highlighting significantly up- and down-regulated points. *)
  val volcanoPlot : volcano_config * volcano_point list -> Plot.plot2d

  (* `gwasQqPlot {title, widthPt, heightPt, theme} pValues` builds a `Plot.plot2d` observed-vs-expected `-log10(p)` Q-Q plot annotated with `lambda_GC`. *)
  val gwasQqPlot : {
    title : string option,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.theme
  } -> real vector -> Plot.plot2d
end
```

### Part 3: `lib/bio/graph` (`2` Sealed Demand-Loaded Assembly-Graph Modules)

#### `lib/bio/graph/library.build`

```sml
(* Bidirectional assembly/pangenome graph bridge between lib/bio and lib/graph
   (docs/plans/lib/bio.md). Rune-only (AGENTS.md). *)
requires collections graph bio end
exports (signature BIO_GRAPH_GFA, structure BioGraphGfa,
         signature BIO_GRAPH_DEBRUIJN, structure BioGraphDebruijn)
annotate "demand" in
  bio_graph_gfa_sig.sml      bio_graph_gfa.sml
  bio_graph_debruijn_sig.sml bio_graph_debruijn.sml
end
```

#### `BIO_GRAPH_GFA` (`lib/bio/graph/bio_graph_gfa_sig.sml`)

```sml
(* Bidirectional bridge between GFA 1.0/1.1/2.0 sequence/pangenome graphs
   (`BioGfa.graph`) and Rune's general graph library (`lib/graph` `Graph.t` and
   `GraphCsr.t`), plus bidirected bubble/superbubble detection, tip pruning,
   and shortest-walk queries.

   Area: Science and engineering *)
signature BIO_GRAPH_GFA =
sig
  (* ---- Types ---- *)

  (* Double-stranded vertex `(segmentName, orient)` in a bidirected sequence graph. *)
  type vertex_label = {
    segmentName : string,
    orient : BioGfa.orient,
    length : Int64.int
  }

  (* Directed overlap edge label carrying CIGAR overlap length. *)
  type edge_label = {
    overlap : BioSam.cigar_op list,
    overlapLen : Int64.int
  }

  (* Detected ultrabubble / superbubble bounded by entrance and exit oriented vertices. *)
  type superbubble = {
    source : BioGfa.oriented_seg,
    sink : BioGfa.oriented_seg,
    interior : BioGfa.oriented_seg list
  }

  (* ---- Conversions & Graph Algorithms ---- *)

  (* `toDirectedGraph g` converts bidirected `BioGfa.graph` `g` into a double-stranded directed `(vertex_label, edge_label) Graph.t`. *)
  val toDirectedGraph : BioGfa.graph -> (vertex_label, edge_label) Graph.t

  (* `toCsr g` converts `g` into a compact `GraphCsr.t` weighted by segment lengths for fast traversal and flow queries. *)
  val toCsr : BioGfa.graph -> {csr : GraphCsr.t, vertices : vertex_label vector}

  (* `fromDirectedGraph {version, seqs} gr` projects a directed assembly graph back into a valid `BioGfa.graph`. *)
  val fromDirectedGraph : {
    version : BioGfa.version,
    seqs : (string * BioSeq.seq) list
  } -> (vertex_label, edge_label) Graph.t -> BioGfa.graph

  (* `connectedComponents g` partitions segments of `g` into weakly connected subgraphs via `lib/graph`. *)
  val connectedComponents : BioGfa.graph -> string list list

  (* `findSuperbubbles g` detects all acyclic superbubbles / snarls in `g` in linear time. *)
  val findSuperbubbles : BioGfa.graph -> superbubble list

  (* `pruneTips {maxTipLength} g` removes dead-end tips shorter than `maxTipLength` bp and returns the cleaned GFA graph. *)
  val pruneTips : {maxTipLength : Int64.int} -> BioGfa.graph -> BioGfa.graph

  (* `shortestWalk (g, startSeg, endSeg)` finds the minimum-base-length oriented walk between `startSeg` and `endSeg`. *)
  val shortestWalk : BioGfa.graph * BioGfa.oriented_seg * BioGfa.oriented_seg -> BioGfa.oriented_seg list option
end
```

#### `BIO_GRAPH_DEBRUIJN` (`lib/bio/graph/bio_graph_debruijn_sig.sml`)

```sml
(* Compacted canonical de Bruijn sequence assembly graph builder over `BioSeq`
   and `lib/graph`: k-mer abundance filtering, maximal non-branching unitig
   compaction, dead-end tip & simple bubble popping, `Graph.t` export, and
   direct `BioGfa.graph` and `BioFasta.record` contig emission.

   Area: Science and engineering *)
signature BIO_GRAPH_DEBRUIJN =
sig
  (* ---- Types ---- *)

  (* Configuration for de Bruijn graph construction and cleaning. *)
  type build_config = {
    k : int,                    (* Odd k-mer size in `3..31`. *)
    minKmerCount : int,         (* Discard low-abundance error k-mers below this count. *)
    pruneTipsLen : int option,  (* Optional dead-end unitig tip removal threshold in bp. *)
    popBubbles : bool,          (* Collapse simple low-coverage parallel sequencing-error bubbles. *)
    limits : BioLimits.limits
  }

  (* Compacted unitig node with k-mer sequence and mean k-mer coverage depth. *)
  type unitig = {
    id : int,
    seq : BioSeq.seq,
    meanDepth : real
  }

  (* Immutable compacted canonical de Bruijn assembly graph. *)
  type dbg

  (* ---- Construction & Export ---- *)

  (* `defaultConfig k` returns default de Bruijn build settings for odd `k` (`minKmerCount = 2`, tip pruning and bubble popping enabled). *)
  val defaultConfig : int -> build_config

  (* `build cfg seqs` builds and compacts a canonical de Bruijn graph from `seqs`.

     Raises: `BioError.BioError` with `InvalidArgument` if `k` is even or outside `3..31`, or `LimitExceeded`. *)
  val build : build_config -> BioSeq.seq list -> dbg

  (* `kOf g` returns the k-mer length `k` of `g`. *)
  val kOf : dbg -> int

  (* `unitigs g` returns all compacted maximal unitigs in `g`. *)
  val unitigs : dbg -> unitig vector

  (* `toGraph g` exports `g` as a directed `(unitig, {overlapLen : int}) Graph.t` for `lib/graph` analysis. *)
  val toGraph : dbg -> (unitig, {overlapLen : int}) Graph.t

  (* `toGfa g` exports `g` as a valid GFA 1.0 `BioGfa.graph` with `(k - 1)M` link overlaps and `KC:i` coverage tags. *)
  val toGfa : dbg -> BioGfa.graph

  (* `toFasta g` exports all unitigs of `g` as `BioFasta.record` contigs. *)
  val toFasta : dbg -> BioFasta.record list
end
```

### Part 4: `lib/bio/rel` (`1` Sealed Demand-Loaded Relational DataFrame Module)

#### `lib/bio/rel/library.build`

```sml
(* Bidirectional columnar DataFrame bridges between lib/bio and lib/relation
   (docs/plans/lib/bio.md). Rune-only (AGENTS.md). *)
requires collections relation bio end
exports (signature BIO_REL, structure BioRel)
annotate "demand" in
  bio_rel_sig.sml bio_rel.sml
end
```

#### `BIO_REL` (`lib/bio/rel/bio_rel_sig.sml`)

```sml
(* Bidirectional columnar DataFrame bridges between `lib/bio` genomic formats
   and Rune's `lib/relation` (`Rel.t`), exposing unboxed `Int64` genomic
   coordinates, typed `RelCol` schemas, relational joins, grouping/rollup,
   and SQLite pushdown over VCF/BCF, GFF3/GTF, BED, SAM/BAM/CRAM, PAF,
   pileup, and population-genetics datasets.

   Area: Science and engineering *)
signature BIO_REL =
sig
  (* ---- Shared Typed Column Witnesses ---- *)

  (* Contig or chromosome name column witness (`"chrom"`). *)
  val colChrom : string RelCol.col

  (* 0-based inclusive start coordinate column witness (`"start"`). *)
  val colStart : Int64.int RelCol.col

  (* 0-based exclusive stop coordinate column witness (`"stop"`). *)
  val colStop : Int64.int RelCol.col

  (* Genomic strand column witness (`"strand"`, values `"+"`, `"-"`, or `"."`). *)
  val colStrand : string RelCol.col

  (* 0-based variant or locus position column witness (`"pos"`). *)
  val colPos : Int64.int RelCol.col

  (* Reference allele column witness (`"ref"`). *)
  val colRef : string RelCol.col

  (* Alternate allele column witness (`"alt"`). *)
  val colAlt : string RelCol.col

  (* Quality score column witness (`"qual"`). *)
  val colQual : real RelCol.col

  (* Feature or record name column witness (`"name"`). *)
  val colName : string RelCol.col

  (* Numeric feature score column witness (`"score"`). *)
  val colScore : real RelCol.col

  (* ---- Format -> Rel.t Conversions ---- *)

  (* `bedToRel recs` converts BED3-12 records into a columnar `Rel.t` (`chrom, start, stop, strand, name, score`). *)
  val bedToRel : BioBed.record list -> Rel.t

  (* `bedGraphToRel recs` converts bedGraph intervals into a `Rel.t` (`chrom, start, stop, value`). *)
  val bedGraphToRel : BioBed.bedgraph_record list -> Rel.t

  (* `gffToRel recs` converts GFF3/GTF records into a `Rel.t` (`chrom, start, stop, strand, source, feature_type, score, phase, id, parent`). *)
  val gffToRel : BioGff.record list -> Rel.t

  (* `vcfToRel recs` converts VCF/BCF variant sites into a `Rel.t` (`chrom, pos, id, ref, alt, qual, filter, kind`). *)
  val vcfToRel : BioVcf.record list -> Rel.t

  (* `vcfGenotypesToRel (hdr, recs)` explodes per-sample VCF genotypes into a tidy long-form `Rel.t` (`chrom, pos, sample, gt, dosage`). *)
  val vcfGenotypesToRel : BioVcf.header * BioVcf.record list -> Rel.t

  (* `samToRel (hdr, recs)` converts SAM/BAM/CRAM alignment records into a `Rel.t` (`qname, flag, chrom, start, stop, strand, mapq, cigar, tlen`). *)
  val samToRel : BioSam.header * BioSam.record list -> Rel.t

  (* `pafToRel recs` converts minimap2 PAF alignments into a `Rel.t` (`query, qstart, qstop, strand, target, tstart, tstop, matches, block_len, mapq, identity`). *)
  val pafToRel : BioPaf.record list -> Rel.t

  (* `pileupToRel cols` converts pileup columns into a `Rel.t` (`chrom, pos, ref_base, depth`). *)
  val pileupToRel : BioPileup.column list -> Rel.t

  (* `popGenDiversityToRel stats` converts sliding-window diversity stats into a `Rel.t` (`chrom, start, stop, sites, pi, pi_per_site, watterson_theta, tajimas_d`). *)
  val popGenDiversityToRel : BioPopGen.diversity_stats list -> Rel.t

  (* `gwasHitsToRel hits` converts GWAS association hits into a `Rel.t` (`chrom, pos, id, beta, se, stat, p_value, neg_log10_p, maf, n_samples`). *)
  val gwasHitsToRel : BioPopGen.gwas_hit list -> Rel.t

  (* ---- Rel.t -> Format Projections ---- *)

  (* `relToBed rel` extracts BED records from a relation containing at least `chrom`, `start`, and `stop` columns.

     Raises: `BioError.BioError` with `Format` or `Coordinate` on missing columns or invalid intervals. *)
  val relToBed : Rel.t -> BioBed.record list

  (* `relToIntervals rel` projects a relation containing `chrom`, `start`, `stop` (and optional `strand`) into `BioCoord.region list`. *)
  val relToIntervals : Rel.t -> BioCoord.region list
end
```

