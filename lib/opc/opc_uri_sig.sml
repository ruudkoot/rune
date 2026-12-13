(* ISO/IEC 29500-2 section 9.2 OPC Part URI normalization, case-insensitive
   part-name equivalence, Pack URI resolution, prefix-shadowing validation,
   and Annex C interleaved piece-name handling.

   Area: Data formats *)
signature OPC_URI =
sig
  (* A validated, canonical OPC part name beginning with `"/"`
     (e.g. `"/word/document.xml"`). *)
  eqtype part_name

  (* Parsed Annex C interleaved piece descriptor. *)
  type piece_info = {
    part : part_name,
    index : int,
    isLast : bool
  }

  (* Raised on invalid OPC part name syntax or Pack URI resolution failure. *)
  exception InvalidPartName of string

  (* `parse s` validates and normalizes an OPC part name (`"/a/b.xml"` or
     ZIP entry name `"a/b.xml"`), percent-normalizing per ISO/IEC 29500-2 A.3.

     Example: `toString (parse "/word/document.xml") = "/word/document.xml"` *)
  val parse : string -> part_name

  (* `fromZipEntry s` converts a ZIP entry name (no leading `'/'`) to a `part_name`.

     Example: `toZipEntry (fromZipEntry "word/styles.xml") = "word/styles.xml"` *)
  val fromZipEntry : string -> part_name

  (* `toString p` returns the canonical leading-slash OPC part name `"/..."`. *)
  val toString : part_name -> string

  (* `toZipEntry p` returns the ZIP archive entry name without leading `'/'`. *)
  val toZipEntry : part_name -> string

  (* `canonicalKey p` returns the ASCII-lowercased comparison key per ISO/IEC 29500-2 A.3. *)
  val canonicalKey : part_name -> string

  (* `equal (a, b)` is case-insensitive ASCII OPC part-name equivalence.

     Example: `equal (parse "/Word/Document.XML", parse "/word/document.xml")` *)
  val equal : part_name * part_name -> bool

  (* `compare (a, b)` orders two part names deterministically by `canonicalKey`. *)
  val compare : part_name * part_name -> order

  (* `extension p` returns the lowercased file extension (without `'.'`), if any.

     Example: `extension (parse "/word/document.xml") = SOME "xml"` *)
  val extension : part_name -> string option

  (* `directory p` returns the parent directory prefix ending with `'/'`.

     Example: `directory (parse "/word/document.xml") = "/word/"` *)
  val directory : part_name -> string

  (* `relsPartFor p` returns the `.rels` part name associated with source part `p`.

     Example: `toString (relsPartFor (parse "/word/document.xml")) = "/word/_rels/document.xml.rels"` *)
  val relsPartFor : part_name -> part_name

  (* Package root relationships part (`"/_rels/.rels"`). *)
  val packageRelsPart : part_name

  (* Content Types part (`"/[Content_Types].xml"`). *)
  val contentTypesPart : part_name

  (* `isRelsPart p` is `true` iff `p` is `"/_rels/.rels"` or under a `"_rels/"` segment ending in `".rels"`.

     Example: `isRelsPart packageRelsPart andalso not (isRelsPart (parse "/word/document.xml"))` *)
  val isRelsPart : part_name -> bool

  (* `resolveTarget {sourcePart, target}` resolves internal relative/root-relative
     relationship target URI `target` against `sourcePart` (`NONE` for package root).

     Example: `toString (resolveTarget {sourcePart = SOME (parse "/word/document.xml"), target = "../docProps/core.xml"}) = "/docProps/core.xml"` *)
  val resolveTarget : {sourcePart : part_name option, target : string} -> part_name

  (* `relativeTarget {sourcePart, targetPart}` computes a clean relative URI from `sourcePart` to `targetPart`.

     Example: `relativeTarget {sourcePart = SOME (parse "/word/document.xml"), targetPart = parse "/word/styles.xml"} = "styles.xml"` *)
  val relativeTarget : {sourcePart : part_name option, targetPart : part_name} -> string

  (* `parsePiece zipEntry` recognizes ISO/IEC 29500-2 Annex C piece names (`[N].piece`, `[N].last.piece`).

     Example: `case parsePiece "word/document.xml/[0].piece" of SOME {index = 0, isLast = false, ...} => true | _ => false` *)
  val parsePiece : string -> piece_info option

  (* `formatPiece info` formats the ZIP entry name for piece `info`. *)
  val formatPiece : piece_info -> string

  (* `checkPrefixShadowing parts` returns any illegal `(prefixPart, shadowedPart)` pairs
     violating ISO/IEC 29500-2 section 9.2.1 (e.g. `"/a"` and `"/a/b"`). *)
  val checkPrefixShadowing : part_name list -> (part_name * part_name) list
end
