# structure BioRel

[Bio Relation](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioRel**

|  |  |
| --- | --- |
| Signature | [`BIO_REL`](../sig/BIO_REL.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/bio/relation/bio\_rel.sml](../../../../lib/bio/relation/bio_rel.sml) |

## Synopsis

```sml
structure BioRel :> BIO_REL
```

## Members

What each means is on [`BIO_REL`](../sig/BIO_REL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`bedGraphToRel`](../sig/BIO_REL.md#val-bedgraphtorel) | `{region : BioCoord.region, value : real} list -> Rel.t` |
| val | [`bedToRel`](../sig/BIO_REL.md#val-bedtorel) | `{blocks : {relStart : Int64.int, size : Int64.int} list option, extraFields : string list, itemRgb : {b : int, g : int, r : int} option, name : string option, region : BioCoord.region, score : real option, thickSpan : BioCoord.span option} list -> Rel.t` |
| val | [`colAlt`](../sig/BIO_REL.md#val-colalt) | `string RelCol.col` |
| val | [`colChrom`](../sig/BIO_REL.md#val-colchrom) | `string RelCol.col` |
| val | [`colName`](../sig/BIO_REL.md#val-colname) | `string RelCol.col` |
| val | [`colPos`](../sig/BIO_REL.md#val-colpos) | `Int64.int RelCol.col` |
| val | [`colQual`](../sig/BIO_REL.md#val-colqual) | `real RelCol.col` |
| val | [`colRef`](../sig/BIO_REL.md#val-colref) | `string RelCol.col` |
| val | [`colScore`](../sig/BIO_REL.md#val-colscore) | `real RelCol.col` |
| val | [`colStart`](../sig/BIO_REL.md#val-colstart) | `Int64.int RelCol.col` |
| val | [`colStop`](../sig/BIO_REL.md#val-colstop) | `Int64.int RelCol.col` |
| val | [`colStrand`](../sig/BIO_REL.md#val-colstrand) | `string RelCol.col` |
| val | [`gffToRel`](../sig/BIO_REL.md#val-gfftorel) | `{attributes : (string * string list) list, featureType : string, phase : int option, region : BioCoord.region, score : real option, source : string} list -> Rel.t` |
| val | [`gwasHitsToRel`](../sig/BIO_REL.md#val-gwashitstorel) | `{beta : real, chrom : string, id : string option, maf : real, nSamples : int, negLog10P : real, pValue : real, pos : BioCoord.pos, se : real, stat : real} list -> Rel.t` |
| val | [`pafToRel`](../sig/BIO_REL.md#val-paftorel) | `{alignBlockLen : Int64.int, mapq : int, queryLength : Int64.int, queryName : string, querySpan : BioCoord.span, residueMatches : Int64.int, strand : BioCoord.strand, tags : (string * BioSam.aux_value) list, targetLength : Int64.int, targetName : string, targetSpan : BioCoord.span} list -> Rel.t` |
| val | [`pileupToRel`](../sig/BIO_REL.md#val-pileuptorel) | `{calls : {base : char option, indelAfter : string option, isReadEnd : bool, isReadStart : bool, mapq : int, qual : int, strand : BioCoord.strand} vector, chrom : string, depth : int, pos : BioCoord.pos, refBase : char option, refId : int} list -> Rel.t` |
| val | [`popGenDiversityToRel`](../sig/BIO_REL.md#val-popgendiversitytorel) | `{pi : real, piPerSite : real, region : BioCoord.region, sampleChromosomes : int, segregatingSites : int, tajimasD : real option, wattersonTheta : real} list -> Rel.t` |
| val | [`relToBed`](../sig/BIO_REL.md#val-reltobed) | `Rel.t -> {blocks : {relStart : Int64.int, size : Int64.int} list option, extraFields : string list, itemRgb : {b : int, g : int, r : int} option, name : string option, region : BioCoord.region, score : real option, thickSpan : BioCoord.span option} list` |
| val | [`relToIntervals`](../sig/BIO_REL.md#val-reltointervals) | `Rel.t -> BioCoord.region list` |
| val | [`samToRel`](../sig/BIO_REL.md#val-samtorel) | `{comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string} * {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} list -> Rel.t` |
| val | [`vcfGenotypesToRel`](../sig/BIO_REL.md#val-vcfgenotypestorel) | `{alts : {description : string, extra : (string * string) list, id : string} list, contigs : {extra : (string * string) list, id : string, length : Int64.int option} vector, fileFormat : string, filters : {description : string, extra : (string * string) list, id : string} list, formats : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, infos : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, otherMeta : (string * string) list, samples : string vector} * {altAlleles : BioVcf.alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * BioVcf.field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * BioVcf.field_value) list vector} list -> Rel.t` |
| val | [`vcfToRel`](../sig/BIO_REL.md#val-vcftorel) | `{altAlleles : BioVcf.alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * BioVcf.field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * BioVcf.field_value) list vector} list -> Rel.t` |

---

<sub>Generated by runedoc from lib/bio/relation/bio\_rel.sml; do not edit.</sub>
