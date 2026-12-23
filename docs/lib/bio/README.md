# Bioinformatics

Pure Standard ML '97 bioinformatics, genomics, alignment, and phylogenetics
core library. Provides type-safe 64-bit genomic coordinates ([`BioCoord`](str/BioCoord.md)),
IUPAC biological sequences with 2-bit/4-bit packing, Phred qualities, 33 NCBI
genetic code tables, ntHash/minimizers/syncmers ([`BioSeq`](str/BioSeq.md)), BGZF and HTSlib
indexing, FASTA/FASTQ/BED/GFF3/GTF/GenBank/BigWig/SAM/BAM/CRAM/VCF/BCF/PAF/GFA
codecs, pairwise and progressive alignment, FM-index, Profile HMMs, pileup,
population genetics/GWAS, and phylogenetic inference.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`BIO_ALIGN`](sig/BIO_ALIGN.md) | Pairwise and progressive multiple sequence alignment engine: Myers bit-parallel Levenshtein edit distance (`edlib`), Needleman-Wunsch, Smith-Waterman, semi-global/overlap, linear/affine Gotoh/2-piece dual-affine gaps, Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment (WFA), standard substitution matrices (BLOSUM/PAM/EDNAFULL/HOXD70), Karlin-Altschul statistics, and progressive MSA. |
| [`BIO_BAM`](sig/BIO_BAM.md) | Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi` random-access query engine, on-the-fly index builder, and `flagstat` / `idxstats` QC summaries over [`BioBgzf`](str/BioBgzf.md) and [`BioSam`](str/BioSam.md). |
| [`BIO_BCF`](sig/BIO_BCF.md) | Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access query engine, and on-the-fly `.csi` builder over [`BioBgzf`](str/BioBgzf.md) and [`BioVcf`](str/BioVcf.md). |
| [`BIO_BED`](sig/BIO_BED.md) | Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and broadPeak streaming and Tabix/CSI-indexed reader/writer over 0-based half-open [`BioCoord.region`](sig/BIO_COORD.md#type-region) intervals. |
| [`BIO_BGZF`](sig/BIO_BGZF.md) | Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access codec, 64-bit virtual file offsets, `.gzi` index I/O, and transparent plain / GZIP / BGZF auto-detecting byte streams. |
| [`BIO_BIGWIG`](sig/BIO_BIGWIG.md) | Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`) reader and writer supporting little- and big-endian files, B+-tree chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom levels, and ZLIB-compressed data blocks over `ByteSource` / `ByteSink`. |
| [`BIO_COORD`](sig/BIO_COORD.md) | Type-safe 64-bit genomic positions, spans, strands, and regions. |
| [`BIO_CRAM`](sig/BIO_CRAM.md) | Pure-SML GA4GH CRAM v3.0 and v3.1 reader, writer, and `.crai` indexed random-access query engine over [`BioSam.record`](sig/BIO_SAM.md#type-record). |
| [`BIO_ERROR`](sig/BIO_ERROR.md) | Structured bioinformatics error diagnostics and strict/lenient parsing modes shared across all `lib/bio` codecs, indexes, and analysis engines. |
| [`BIO_FASTA`](sig/BIO_FASTA.md) | Pure-SML FASTA streaming and indexed random-access reader/writer supporting plain, GZIP, and BGZF inputs, `.fai` \+ `.gzi` O(1) region fetching, and GA4GH Refget / SAM `@SQ M5` MD5 sequence digests. |
| [`BIO_FASTQ`](sig/BIO_FASTQ.md) | Pure-SML FASTQ streaming reader/writer (plain, GZIP, and BGZF), synchronized paired-end I/O, quality-encoding detection, FastQC-style summary statistics, and read quality/adapter trimming. |
| [`BIO_FM_INDEX`](sig/BIO_FM_INDEX.md) | Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP array, Burrows-Wheeler Transform (BWT), sampled FM-index with backward search and seed-and-extend approximate search, minimizer hash indexes, and Position Weight Matrix (PWM / PSSM) motif scanning with exact DP p-values. |
| [`BIO_GENBANK`](sig/BIO_GENBANK.md) | Pure-SML GenBank (`.gb`/`.gbk`) and EMBL (`.embl`) flat-file reader/writer supporting the full INSDC Feature Table location grammar (`complement`, `join`, `order`, fuzzy `<`/`>` endpoints, between-base `^` sites, and remote accessions), qualifiers, bibliographic references, and GFF3/coordinate bridges. |
| [`BIO_GFA`](sig/BIO_GFA.md) | Pure-SML Graphical Fragment Assembly (GFA 1.0, GFA 1.1 pangenome walks, and GFA 2.0) reader, writer, validator, and path-sequence reconstructor. |
| [`BIO_GFF`](sig/BIO_GFF.md) | Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed reader/writer, cycle-safe `ID`/`Parent` gene-transcript-exon-CDS hierarchy assembler, and spliced transcript / CDS sequence extractor over [`BioFasta`](str/BioFasta.md). |
| [`BIO_HMM`](sig/BIO_HMM.md) | HMMER3 Plan-7 Profile Hidden Markov Models: construction from [`BioMsa.msa`](sig/BIO_MSA.md#type-msa), HMMER3 `.hmm` text parser/writer, Viterbi, Forward, Backward, posterior state decoding, log-odds bit-scores, and Baum-Welch parameter estimation. |
| [`BIO_INDEX`](sig/BIO_INDEX.md) | Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning math: `.fai` (FASTA index), `.bai` (BAM index), `.csi` (Coordinate-Sorted Index supporting \>512 Mbp chromosomes), `.tbi` (Tabix generic BGZF index), and `.crai` (CRAM index). |
| [`BIO_INTERVAL`](sig/BIO_INTERVAL.md) | High-performance genomic interval indexing (Nested Containment Lists / Augmented Interval Lists) and `bedtools` / Bioconductor `GenomicRanges` interval set algebra over type-safe 64-bit [`BioCoord.region`](sig/BIO_COORD.md#type-region) intervals. |
| [`BIO_LIMITS`](sig/BIO_LIMITS.md) | Pre-allocation and streaming resource caps guarding every `lib/bio` parser, decompressor, alignment matrix, and tree reader against adversarial inputs. |
| [`BIO_MSA`](sig/BIO_MSA.md) | Multiple Sequence Alignment (MSA) data model, interchange codecs (Aligned FASTA, PHYLIP sequential &amp; interleaved, Stockholm Pfam/HMMER, Clustal), gap trimming, consensus calling, Shannon entropy / information content, and pairwise identity matrices. |
| [`BIO_PAF`](sig/BIO_PAF.md) | Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer, SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long difference-string parser and generator. |
| [`BIO_PHYLO`](sig/BIO_PHYLO.md) | Phylogenetic tree data model, Newick (including NHX and BEAST/FigTree extended comments) and NEXUS (`TAXA`, `TREES`, `CHARACTERS`, `DATA`, `DISTANCES`) codecs, and exact tree algebra: rooting, midpoint rooting, O(1) Euler-tour LCA, patristic distances, splits, Robinson-Foulds distance, pruning, ladderization, and consensus trees. |
| [`BIO_PHYLO_INFER`](sig/BIO_PHYLO_INFER.md) | Evolutionary substitution models and phylogenetic tree inference: pairwise evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson, JTT, WAG), UPGMA, Neighbor-Joining (NJ), BioNJ, Fitch &amp; Sankoff Maximum Parsimony, Felsenstein pruning Maximum Likelihood (JC69, K80, F81, HKY85, GTR + Yang discrete Gamma + Invariant sites + NNI/SPR topology search), and Felsenstein nonparametric bootstrap support mapping. |
| [`BIO_PHYLO_XML`](sig/BIO_PHYLO_XML.md) | Demand-loaded PhyloXML 1.10 codec over `lib/xml`, translating bidirectionally between `Xml.document` and [`BioPhylo.tree`](sig/BIO_PHYLO.md#type-tree) while preserving taxonomy, molecular sequences, branch colors, confidence values, and gene-duplication / speciation events. |
| [`BIO_PILEUP`](sig/BIO_PILEUP.md) | Streaming alignment pileup engine over coordinate-sorted [`BioSam`](str/BioSam.md), [`BioBam`](str/BioBam.md), and [`BioCram`](str/BioCram.md) streams: per-locus base/quality/strand/indel columns, depth histograms, consensus calling, and diploid Phred-scaled genotype likelihoods (`GL`/`PL`) bridging directly to [`BioVcf`](str/BioVcf.md). |
| [`BIO_POPGEN`](sig/BIO_POPGEN.md) | Population genetics and GWAS statistical analytics over [`BioVcf`](str/BioVcf.md) / [`BioBcf`](str/BioBcf.md) genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`, Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium (`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests. |
| [`BIO_PRETTY`](sig/BIO_PRETTY.md) | Demand-loaded human-readable `lib/pretty` layout and structured `lib/json` export formatters for `lib/bio` sequences, alignments, MSAs, SAM/BAM `flagstat`/`idxstats`, VCF/GFF/BED summaries, ASCII cladograms, and population-genetics reports. |
| [`BIO_SAM`](sig/BIO_SAM.md) | Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed auxiliary tags, and streaming SAM text reader/writer. |
| [`BIO_SEQ`](sig/BIO_SEQ.md) | Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, compact 2-bit DNA and 4-bit BAM encodings, Phred quality vectors, all 33 NCBI genetic code tables, ORF finding, and k-mer / ntHash / minimizer / syncmer extraction. |
| [`BIO_VCF`](sig/BIO_VCF.md) | Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model, streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries, variant classification, and Tan et al. (2015) parsimonious left-normalization. |

---

<sub>Generated by runedoc; do not edit.</sub>
