(* ODF Part 3 section 4 Metadata (meta.xml), settings.xml config helpers,
   and Part 2 section 3.6 manifest.rdf / RDFa metadata codecs.

   Area: Data formats *)
signature ODF_META =
sig
  (* Typed value of a `<meta:user-defined>` property. *)
  datatype user_value =
      UserString of string
    | UserFloat of real
    | UserDate of DateTime.instant
    | UserTime of DateTime.duration
    | UserBool of bool

  (* One user-defined custom metadata property. *)
  type user_defined = {name : string, value : user_value}

  (* `<meta:document-statistic>` counts. *)
  type statistics = {
    tableCount : int option,
    imageCount : int option,
    objectCount : int option,
    pageCount : int option,
    paragraphCount : int option,
    wordCount : int option,
    characterCount : int option,
    cellCount : int option
  }

  (* Parsed meta.xml document metadata. *)
  type metadata = {
    generator : string option,
    title : string option,
    description : string option,
    subject : string option,
    keywords : string list,
    initialCreator : string option,
    creator : string option,
    printedBy : string option,
    creationDate : DateTime.instant option,
    date : DateTime.instant option,
    printDate : DateTime.instant option,
    language : string option,
    editingCycles : int option,
    editingDuration : DateTime.duration option,
    templateHref : string option,
    statistics : statistics option,
    userDefined : user_defined list
  }

  (* Empty metadata record with all optional fields set to `NONE` / `[]`.

     Example: `not (isSome (#title emptyMeta)) andalso null (#keywords emptyMeta)` *)
  val emptyMeta : metadata

  (* `parseMeta doc` parses an ODF meta.xml document (or `<office:meta>` inside Flat ODF). *)
  val parseMeta : Xml.document -> metadata

  (* `parseMetaElement el` parses an `<office:meta>` element directly. *)
  val parseMetaElement : Xml.element -> metadata

  (* `writeMeta ver m` builds a canonical `<office:document-meta>` XML document for version `ver`. *)
  val writeMeta : OdfNs.odf_version -> metadata -> Xml.document

  (* `buildMetaElement m` builds an `<office:meta>` element for embedding inside meta.xml or Flat ODF. *)
  val buildMetaElement : metadata -> Xml.element

  (* One RDF metadata file entry in manifest.rdf. *)
  type rdf_part = {
    path : string,
    rdfType : string,
    about : string option
  }

  (* `parseManifestRdf doc` parses an ODF Part 2 manifest.rdf RDF/XML metadata manifest via `lib/rdf`. *)
  val parseManifestRdf : Xml.document -> rdf_part list

  (* `writeManifestRdf parts` builds a compliant ODF manifest.rdf RDF/XML document. *)
  val writeManifestRdf : rdf_part list -> Xml.document

  (* `parseRdfMetadata doc` parses an ODF RDF/XML metadata file into an `RdfGraph.graph`. *)
  val parseRdfMetadata : Xml.document -> RdfGraph.graph

  (* `writeRdfMetadata g` serializes an `RdfGraph.graph` as an ODF RDF/XML `Xml.document`. *)
  val writeRdfMetadata : RdfGraph.graph -> Xml.document

  (* `extractRdfa {baseIri} doc` extracts ODF 1.2/1.3/1.4 inline RDFa metadata (`xhtml:about`, `xhtml:property`, etc.) from `doc`. *)
  val extractRdfa : {baseIri : string} -> Xml.document -> RdfGraph.graph
end
