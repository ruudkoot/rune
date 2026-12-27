# Bioinformatics I/O

<!-- Area: Science and engineering -->

Pure Standard ML '97 streaming file-format codecs, block compression, and
random-access genomic indexes built on `lib/bio`:

- **Compression & Indexes:** BGZF (`BioBgzf`), `.fai`/`.gzi`/`.bai`/`.csi`/`.crai`/Tabix (`BioIndex`).
- **Sequences & Annotations:** FASTA (`BioFasta`), FASTQ (`BioFastq`), BED/bedGraph (`BioBed`), GFF3/GTF (`BioGff`), BigWig/BigBed (`BioBigWig`), GenBank/EMBL (`BioGenBank`).
- **Alignments & Variants:** SAM (`BioSam`), BAM (`BioBam`), CRAM 3.0/3.1 with rANS/arith/fqzcomp/tok3 codecs (`BioCram`), VCF (`BioVcf`), BCF 2.2 (`BioBcf`), PAF (`BioPaf`), GFA 1.0/1.1/2.0 (`BioGfa`).
- **Phylogenetics & Pretty Printing:** PhyloXML (`BioPhyloXml`), terminal/JSON/tabular formatters (`BioPretty`).
