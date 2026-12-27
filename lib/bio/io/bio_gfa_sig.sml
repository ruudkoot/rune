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
