(* Demand-loaded PhyloXML 1.10 codec over `lib/xml`, translating bidirectionally
   between `Xml.document` and `BioPhylo.tree` while preserving taxonomy,
   molecular sequences, branch colors, confidence values, and gene-duplication /
   speciation events.

   Area: Science and engineering *)
signature BIO_PHYLO_XML =
sig
  (* ---- Types ---- *)

  (* Parsed PhyloXML confidence element (`<confidence type="bootstrap">98</confidence>`). *)
  type confidence = {
    kind : string,
    value : real
  }

  (* Parsed PhyloXML taxonomy annotation. *)
  type taxonomy = {
    id : string option,
    code : string option,
    scientificName : string option,
    commonName : string option,
    rank : string option
  }

  (* Parsed PhyloXML evolutionary event counts on an internal clade. *)
  type events = {
    duplications : int option,
    speciations : int option,
    losses : int option,
    eventType : string option
  }

  (* Rich PhyloXML clade record paired with its converted `BioPhylo.tree`. *)
  type phylo_record = {
    name : string option,
    description : string option,
    tree : BioPhylo.tree,
    taxonomies : (int * taxonomy) list,
    confidences : (int * confidence list) list,
    events : (int * events) list,
    branchColors : (int * {r : int, g : int, b : int}) list
  }

  (* ---- Codecs ---- *)

  (* `fromXml lim doc` extracts all `<phylogeny>` trees and annotations from PhyloXML `doc`.

     Raises: `BioError.BioError` with `Format` or `LimitExceeded`. *)
  val fromXml : BioLimits.limits -> Xml.document -> phylo_record list

  (* `parse lim xmlText` parses UTF-8 PhyloXML 1.10 text into `phylo_record list`. *)
  val parse : BioLimits.limits -> string -> phylo_record list

  (* `toXml recs` serializes `recs` into a valid PhyloXML 1.10 `Xml.document`. *)
  val toXml : phylo_record list -> Xml.document

  (* `format recs` serializes `recs` as formatted PhyloXML 1.10 text. *)
  val format : phylo_record list -> string

  (* `fromTree t` wraps a plain `BioPhylo.tree` into a `phylo_record` ready for PhyloXML export. *)
  val fromTree : BioPhylo.tree -> phylo_record
end
