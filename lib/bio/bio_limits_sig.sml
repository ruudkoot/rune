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
