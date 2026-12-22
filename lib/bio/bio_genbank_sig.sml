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
