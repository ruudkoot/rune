(* Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
   updating of binary DER/BER/CER files and multi-block RFC 7468 PEM bundles.

   Untouched TLV nodes and PEM framing segments retain their exact original
   bytes (`toBytes (parseDer b) = b` and `toPem (parsePem s) = s`). Updating a
   descendant recomputes only ancestor length octets along the modified spine
   and leaves untouched sibling raw bytes identical.

   Area: Data formats *)
signature ASN1_DOC =
sig
  (* Immutable lossless binary TLV or PEM bundle Concrete Syntax Tree. *)
  type doc

  (* Summary of byte preservation across surgical edits. *)
  type diff_stats = {
    originalBytes : int,
    emittedBytes : int,
    untouchedBytes : int,
    modifiedNodes : int,
    ancestorLengthsRecomputed : int
  }

  (* ---- Parsing ---- *)

  (* `parseDer bytes` parses strict DER into a lossless CST. *)
  val parseDer : Word8Vector.vector -> doc

  (* `parseBer bytes` parses general BER (preserving definite and indefinite lengths). *)
  val parseBer : Word8Vector.vector -> doc

  (* `parseBytesWith cfg bytes` parses binary DER/BER/CER under `cfg`. *)
  val parseBytesWith : Asn1Config.config -> Word8Vector.vector -> doc

  (* `parsePem text` parses a single or multi-block PEM bundle losslessly. *)
  val parsePem : string -> doc

  (* `parsePemWith cfg text` parses a PEM bundle under `cfg`. *)
  val parsePemWith : Asn1Config.config -> string -> doc

  (* `parseFile cfg path` parses a binary DER/BER/CER file into a lossless `doc`. *)
  val parseFile : Asn1Config.config -> string -> doc

  (* `parsePemFile cfg path` parses a PEM file into a lossless `doc`. *)
  val parsePemFile : Asn1Config.config -> string -> doc

  (* `fromTlv t` wraps a constructed `Asn1.tlv` as a fresh binary `doc`. *)
  val fromTlv : Asn1.tlv -> doc

  (* `fromPemBlocks blocks` wraps PEM blocks as a fresh PEM bundle `doc`. *)
  val fromPemBlocks : Asn1.pem_block list -> doc

  (* ---- Inspection and Lossless Emission ---- *)

  (* `isPem d` is `true` iff `d` is a PEM bundle document. *)
  val isPem : doc -> bool

  (* `toBytes d` emits the binary DER/BER/CER bytes (verbatim when unedited).

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `d` is a multi-block PEM bundle. *)
  val toBytes : doc -> Word8Vector.vector

  (* `toPem d` emits the lossless PEM bundle text (verbatim when unedited).

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `d` is not a PEM document. *)
  val toPem : doc -> string

  (* `toTlv d` projects the root `Asn1.tlv` of a binary or single-block PEM `doc`. *)
  val toTlv : doc -> Asn1.tlv

  (* `rawSlice (d, p)` returns the exact current raw encoded bytes of the TLV at `p`. *)
  val rawSlice : doc * Asn1Path.path -> Word8Vector.vector option

  (* `get (d, p)` retrieves the `Asn1.tlv` at concrete path `p`, or `NONE`. *)
  val get : doc * Asn1Path.path -> Asn1.tlv option

  (* `diffStats d` computes byte-preservation metrics relative to the parsed source. *)
  val diffStats : doc -> diff_stats

  (* ---- Surgical Minimal-Diff TLV and PEM Updates ---- *)

  (* `setTlv (d, p, t)` replaces the TLV at concrete path `p` with `t`, recomputing
     only ancestor length octets along `p` and leaving all other bytes untouched. *)
  val setTlv : doc * Asn1Path.path * Asn1.tlv -> doc

  (* `setValue (d, p, v)` replaces the TLV at `p` with DER-encoded `v`. *)
  val setValue : doc * Asn1Path.path * Asn1.value -> doc

  (* `modifyTlv (d, p, f)` transforms the TLV at `p` with `f`. *)
  val modifyTlv : doc * Asn1Path.path * (Asn1.tlv -> Asn1.tlv) -> doc

  (* `delete (d, p)` deletes the child TLV at `p` from its parent container. *)
  val delete : doc * Asn1Path.path -> doc

  (* `insertAt (d, parentPath, index, t)` inserts `t` into the constructed container
     at `parentPath` at 0-based `index`. *)
  val insertAt : doc * Asn1Path.path * int * Asn1.tlv -> doc

  (* `appendChild (d, parentPath, t)` appends `t` to the container at `parentPath`. *)
  val appendChild : doc * Asn1Path.path * Asn1.tlv -> doc

  (* `reencodeDerAt (d, p)` canonicalizes the subtree at `p` to strict DER while
     leaving all sibling bytes outside `p` untouched. *)
  val reencodeDerAt : doc * Asn1Path.path -> doc

  (* ---- Multi-Block PEM Bundle Updates ---- *)

  (* `pemBlockCount d` returns the number of PEM blocks in `d`. *)
  val pemBlockCount : doc -> int

  (* `getPemBlock (d, idx)` returns PEM block `idx` (0-based), or `NONE`. *)
  val getPemBlock : doc * int -> Asn1.pem_block option

  (* `setPemBlock (d, idx, blk)` replaces PEM block `idx` preserving surrounding text. *)
  val setPemBlock : doc * int * Asn1.pem_block -> doc

  (* `appendPemBlock (d, blk)` appends `blk` to the end of PEM bundle `d`. *)
  val appendPemBlock : doc * Asn1.pem_block -> doc

  (* `deletePemBlock (d, idx)` removes PEM block `idx` preserving surrounding blocks. *)
  val deletePemBlock : doc * int -> doc

  (* ---- Atomic File Persistence ---- *)

  (* `writeFile (path, d)` writes `d` (binary or PEM) atomically via temp, `fsync`, and `rename`. *)
  val writeFile : string * doc -> unit

  (* `updateFile (cfg, path, f)` parses binary `path`, applies `f`, and atomically commits. *)
  val updateFile : Asn1Config.config * string * (doc -> doc) -> diff_stats

  (* `updatePemFile (cfg, path, f)` parses PEM `path`, applies `f`, and atomically commits. *)
  val updatePemFile : Asn1Config.config * string * (doc -> doc) -> diff_stats
end
