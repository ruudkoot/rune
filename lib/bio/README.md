# Bioinformatics

<!-- Area: Science and engineering -->

Pure Standard ML '97 bioinformatics, genomics, alignment, and phylogenetics
core library. Provides type-safe 64-bit genomic coordinates (`BioCoord`),
IUPAC biological sequences with 2-bit/4-bit packing, Phred qualities, 33 NCBI
genetic code tables, ntHash/minimizers/syncmers (`BioSeq`), NCList interval
indexing (`BioInterval`), multiple sequence alignment (`BioMsa`), pairwise and
progressive alignment (`BioAlign`), FM-index and motif scanning (`BioFmIndex`),
Profile HMMs (`BioHmm`), streaming pileup (`BioPileup`), population genetics
and GWAS (`BioPopGen`), and phylogenetic trees and ML/parsimony inference
(`BioPhylo`, `BioPhyloInfer`). File format codecs live in `lib/bio/io`.
