# Bioinformatics

Pure Standard ML '97 bioinformatics, genomics, alignment, and phylogenetics
core library. Provides type-safe 64-bit genomic coordinates ([`BioCoord`](str/BioCoord.md)),
IUPAC biological sequences with 2-bit/4-bit packing, Phred qualities, 33 NCBI
genetic code tables, ntHash/minimizers/syncmers ([`BioSeq`](str/BioSeq.md)), NCList interval
indexing ([`BioInterval`](str/BioInterval.md)), multiple sequence alignment ([`BioMsa`](str/BioMsa.md)), pairwise and
progressive alignment ([`BioAlign`](str/BioAlign.md)), FM-index and motif scanning ([`BioFmIndex`](str/BioFmIndex.md)),
Profile HMMs ([`BioHmm`](str/BioHmm.md)), streaming pileup ([`BioPileup`](str/BioPileup.md)), population genetics
and GWAS ([`BioPopGen`](str/BioPopGen.md)), and phylogenetic trees and ML/parsimony inference
([`BioPhylo`](str/BioPhylo.md), [`BioPhyloInfer`](str/BioPhyloInfer.md)). File format codecs live in `lib/bio/io`.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`BIO_ALIGN`](sig/BIO_ALIGN.md) | Pairwise and progressive multiple sequence alignment engine: Myers bit-parallel Levenshtein edit distance (`edlib`), Needleman-Wunsch, Smith-Waterman, semi-global/overlap, linear/affine Gotoh/2-piece dual-affine gaps, Hirschberg linear-space traceback, banded/X-drop, Wavefront Alignment (WFA), standard substitution matrices (BLOSUM/PAM/EDNAFULL/HOXD70), Karlin-Altschul statistics, and progressive MSA. |
| [`BIO_COORD`](sig/BIO_COORD.md) | Type-safe 64-bit genomic positions, spans, strands, and regions. |
| [`BIO_ERROR`](sig/BIO_ERROR.md) | Structured bioinformatics error diagnostics and strict/lenient parsing modes shared across all `lib/bio` codecs, indexes, and analysis engines. |
| [`BIO_FM_INDEX`](sig/BIO_FM_INDEX.md) | Full-text and k-mer sequence indexing: O(n) SA-IS suffix array, Kasai LCP array, Burrows-Wheeler Transform (BWT), sampled FM-index with backward search and seed-and-extend approximate search, minimizer hash indexes, and Position Weight Matrix (PWM / PSSM) motif scanning with exact DP p-values. |
| [`BIO_HMM`](sig/BIO_HMM.md) | HMMER3 Plan-7 Profile Hidden Markov Models: construction from [`BioMsa.msa`](sig/BIO_MSA.md#type-msa), HMMER3 `.hmm` text parser/writer, Viterbi, Forward, Backward, posterior state decoding, log-odds bit-scores, and Baum-Welch parameter estimation. |
| [`BIO_INTERVAL`](sig/BIO_INTERVAL.md) | High-performance genomic interval indexing (Nested Containment Lists / Augmented Interval Lists) and `bedtools` / Bioconductor `GenomicRanges` interval set algebra over type-safe 64-bit [`BioCoord.region`](sig/BIO_COORD.md#type-region) intervals. |
| [`BIO_LIMITS`](sig/BIO_LIMITS.md) | Pre-allocation and streaming resource caps guarding every `lib/bio` parser, decompressor, alignment matrix, and tree reader against adversarial inputs. |
| [`BIO_MSA`](sig/BIO_MSA.md) | Multiple Sequence Alignment (MSA) data model, interchange codecs (Aligned FASTA, PHYLIP sequential &amp; interleaved, Stockholm Pfam/HMMER, Clustal), gap trimming, consensus calling, Shannon entropy / information content, and pairwise identity matrices. |
| [`BIO_PHYLO`](sig/BIO_PHYLO.md) | Phylogenetic tree data model, Newick (including NHX and BEAST/FigTree extended comments) and NEXUS (`TAXA`, `TREES`, `CHARACTERS`, `DATA`, `DISTANCES`) codecs, and exact tree algebra: rooting, midpoint rooting, O(1) Euler-tour LCA, patristic distances, splits, Robinson-Foulds distance, pruning, ladderization, and consensus trees. |
| [`BIO_PHYLO_INFER`](sig/BIO_PHYLO_INFER.md) | Evolutionary substitution models and phylogenetic tree inference: pairwise evolutionary distances (`p`, JC69, K80, F81, F84, TN93, LogDet, Poisson, JTT, WAG), UPGMA, Neighbor-Joining (NJ), BioNJ, Fitch &amp; Sankoff Maximum Parsimony, Felsenstein pruning Maximum Likelihood (JC69, K80, F81, HKY85, GTR + Yang discrete Gamma + Invariant sites + NNI/SPR topology search), and Felsenstein nonparametric bootstrap support mapping. |
| [`BIO_PILEUP`](sig/BIO_PILEUP.md) | Streaming alignment pileup engine over coordinate-sorted `BioSam`, `BioBam`, and `BioCram` streams: per-locus base/quality/strand/indel columns, depth histograms, consensus calling, and diploid Phred-scaled genotype likelihoods (`GL`/`PL`) bridging directly to `BioVcf`. |
| [`BIO_POPGEN`](sig/BIO_POPGEN.md) | Population genetics and GWAS statistical analytics over `BioVcf` / `BioBcf` genotypes: allele frequencies, exact Wigginton-Abecasis Hardy-Weinberg Equilibrium (HWE) test, nucleotide diversity (`pi`), Watterson's `theta_W`, Tajima's `D`, Weir-Cockerham and Hudson `F_ST`, linkage disequilibrium (`r^2`, `D'`), sliding-window scans, and single-marker GWAS association tests. |
| [`BIO_REPL`](sig/BIO_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core `lib/bio` opaque types (`BioCoord.{pos, span, region}`, `BioSeq.{seq, dna2bit, qual, genetic_code}`, [`BioInterval.index`](sig/BIO_INTERVAL.md#type-index), [`BioMsa.msa`](sig/BIO_MSA.md#type-msa), [`BioAlign.subst_matrix`](sig/BIO_ALIGN.md#type-subst_matrix), `BioFmIndex.{fm_index, minimizer_index, pwm}`, [`BioHmm.profile`](sig/BIO_HMM.md#type-profile), `BioPhylo.{lca_index, node}`, and [`BioPileup.engine`](sig/BIO_PILEUP.md#type-engine)). |
| [`BIO_SEQ`](sig/BIO_SEQ.md) | Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, compact 2-bit DNA and 4-bit BAM encodings, Phred quality vectors, all 33 NCBI genetic code tables, ORF finding, and k-mer / ntHash / minimizer / syncmer extraction. |

---

<sub>Generated by runedoc; do not edit.</sub>
