# Bioinformatics I/O

Pure Standard ML '97 streaming file-format codecs, block compression, and
random-access genomic indexes built on `lib/bio`:

- \*\*Compression &amp; Indexes:\*\* BGZF ([`BioBgzf`](str/BioBgzf.md)), `.fai`/`.gzi`/`.bai`/`.csi`/`.crai`/Tabix ([`BioIndex`](str/BioIndex.md)).
- \*\*Sequences &amp; Annotations:\*\* FASTA ([`BioFasta`](str/BioFasta.md)), FASTQ ([`BioFastq`](str/BioFastq.md)), BED/bedGraph ([`BioBed`](str/BioBed.md)), GFF3/GTF ([`BioGff`](str/BioGff.md)), BigWig/BigBed ([`BioBigWig`](str/BioBigWig.md)), GenBank/EMBL ([`BioGenBank`](str/BioGenBank.md)).
- \*\*Alignments &amp; Variants:\*\* SAM ([`BioSam`](str/BioSam.md)), BAM ([`BioBam`](str/BioBam.md)), CRAM 3.0/3.1 with rANS/arith/fqzcomp/tok3 codecs ([`BioCram`](str/BioCram.md)), VCF ([`BioVcf`](str/BioVcf.md)), BCF 2.2 ([`BioBcf`](str/BioBcf.md)), PAF ([`BioPaf`](str/BioPaf.md)), GFA 1.0/1.1/2.0 ([`BioGfa`](str/BioGfa.md)).
- \*\*Phylogenetics &amp; Pretty Printing:\*\* PhyloXML ([`BioPhyloXml`](str/BioPhyloXml.md)), terminal/JSON/tabular formatters ([`BioPretty`](str/BioPretty.md)).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Science and engineering

| Signature |  |
| --- | --- |
| [`BIO_BAM`](sig/BIO_BAM.md) | Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi` random-access query engine, on-the-fly index builder, and `flagstat` / `idxstats` QC summaries over [`BioBgzf`](str/BioBgzf.md) and [`BioSam`](str/BioSam.md). |
| [`BIO_BCF`](sig/BIO_BCF.md) | Pure-SML Binary Call Format (BCF 2.2) reader, writer, `.csi` random-access query engine, and on-the-fly `.csi` builder over [`BioBgzf`](str/BioBgzf.md) and [`BioVcf`](str/BioVcf.md). |
| [`BIO_BED`](sig/BIO_BED.md) | Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and broadPeak streaming and Tabix/CSI-indexed reader/writer over 0-based half-open `BioCoord.region` intervals. |
| [`BIO_BGZF`](sig/BIO_BGZF.md) | Pure-SML SAMv1 Blocked GNU Zip Format (BGZF) streaming and random-access codec, 64-bit virtual file offsets, `.gzi` index I/O, and transparent plain / GZIP / BGZF auto-detecting byte streams. |
| [`BIO_BIGWIG`](sig/BIO_BIGWIG.md) | Pure-SML UCSC Binary Indexed (`bbi`) BigWig (`.bw`) and BigBed (`.bb`) reader and writer supporting little- and big-endian files, B+-tree chromosome dictionaries, R-tree 2D spatial indexes, multi-resolution zoom levels, and ZLIB-compressed data blocks over `ByteSource` / `ByteSink`. |
| [`BIO_CRAM`](sig/BIO_CRAM.md) | Pure-SML GA4GH CRAM v3.0 and v3.1 reader, writer, and `.crai` indexed random-access query engine over [`BioSam.record`](sig/BIO_SAM.md#type-record). |
| [`BIO_FASTA`](sig/BIO_FASTA.md) | Pure-SML FASTA streaming and indexed random-access reader/writer supporting plain, GZIP, and BGZF inputs, `.fai` \+ `.gzi` O(1) region fetching, and GA4GH Refget / SAM `@SQ M5` MD5 sequence digests. |
| [`BIO_FASTQ`](sig/BIO_FASTQ.md) | Pure-SML FASTQ streaming reader/writer (plain, GZIP, and BGZF), synchronized paired-end I/O, quality-encoding detection, FastQC-style summary statistics, and read quality/adapter trimming. |
| [`BIO_GENBANK`](sig/BIO_GENBANK.md) | Pure-SML GenBank (`.gb`/`.gbk`) and EMBL (`.embl`) flat-file reader/writer supporting the full INSDC Feature Table location grammar (`complement`, `join`, `order`, fuzzy `<`/`>` endpoints, between-base `^` sites, and remote accessions), qualifiers, bibliographic references, and GFF3/coordinate bridges. |
| [`BIO_GFA`](sig/BIO_GFA.md) | Pure-SML Graphical Fragment Assembly (GFA 1.0, GFA 1.1 pangenome walks, and GFA 2.0) reader, writer, validator, and path-sequence reconstructor. |
| [`BIO_GFF`](sig/BIO_GFF.md) | Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed reader/writer, cycle-safe `ID`/`Parent` gene-transcript-exon-CDS hierarchy assembler, and spliced transcript / CDS sequence extractor over [`BioFasta`](str/BioFasta.md). |
| [`BIO_INDEX`](sig/BIO_INDEX.md) | Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning math: `.fai` (FASTA index), `.bai` (BAM index), `.csi` (Coordinate-Sorted Index supporting \>512 Mbp chromosomes), `.tbi` (Tabix generic BGZF index), and `.crai` (CRAM index). |
| [`BIO_PAF`](sig/BIO_PAF.md) | Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer, SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long difference-string parser and generator. |
| [`BIO_PHYLO_XML`](sig/BIO_PHYLO_XML.md) | Demand-loaded PhyloXML 1.10 codec over `lib/xml`, translating bidirectionally between `Xml.document` and `BioPhylo.tree` while preserving taxonomy, molecular sequences, branch colors, confidence values, and gene-duplication / speciation events. |
| [`BIO_PRETTY`](sig/BIO_PRETTY.md) | Demand-loaded human-readable `lib/pretty` layout and structured `lib/json` export formatters for `lib/bio` sequences, alignments, MSAs, SAM/BAM `flagstat`/`idxstats`, VCF/GFF/BED summaries, ASCII cladograms, and population-genetics reports. |
| [`BIO_SAM`](sig/BIO_SAM.md) | Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed auxiliary tags, and streaming SAM text reader/writer. |
| [`BIO_VCF`](sig/BIO_VCF.md) | Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model, streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries, variant classification, and Tan et al. (2015) parsimonious left-normalization. |

---

<sub>Generated by runedoc; do not edit.</sub>
