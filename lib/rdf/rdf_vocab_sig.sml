(* Standard W3C Semantic Web, XML Schema, OWL 2, SHACL, W3C Test Manifest,
   EARL, XMP, and ODF RDF namespace prefixes and IRI constants.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH` *)
signature RDF_VOCAB =
sig
  (* ---- Namespace URIs ---- *)

  (* RDF syntax namespace (`http://www.w3.org/1999/02/22-rdf-syntax-ns#`). *)
  val nsRdf : string
  (* RDF Schema namespace (`http://www.w3.org/2000/01/rdf-schema#`). *)
  val nsRdfs : string
  (* XML Schema Datatypes namespace (`http://www.w3.org/2001/XMLSchema#`). *)
  val nsXsd : string
  (* OWL 2 namespace (`http://www.w3.org/2002/07/owl#`). *)
  val nsOwl : string
  (* SHACL namespace (`http://www.w3.org/ns/shacl#`). *)
  val nsSh : string
  (* Dublin Core Elements 1.1 namespace (`http://purl.org/dc/elements/1.1/`). *)
  val nsDc : string
  (* Dublin Core Terms namespace (`http://purl.org/dc/terms/`). *)
  val nsDcterms : string
  (* FOAF namespace (`http://xmlns.com/foaf/0.1/`). *)
  val nsFoaf : string
  (* SKOS namespace (`http://www.w3.org/2004/02/skos/core#`). *)
  val nsSkos : string
  (* Schema.org namespace (`https://schema.org/`). *)
  val nsSchema : string
  (* W3C PROV-O namespace (`http://www.w3.org/ns/prov#`). *)
  val nsProv : string
  (* W3C EARL 1.0 namespace (`http://www.w3.org/ns/earl#`). *)
  val nsEarl : string
  (* W3C Test Manifest namespace (`http://www.w3.org/2001/sw/DataAccess/tests/test-manifest#`). *)
  val nsMf : string
  (* W3C RDF Test vocabulary (`http://www.w3.org/ns/rdftest#`). *)
  val nsRdft : string
  (* W3C SPARQL Query Test vocabulary (`http://www.w3.org/2001/sw/DataAccess/tests/test-query#`). *)
  val nsQt : string
  (* W3C SPARQL Update Test vocabulary (`http://www.w3.org/2009/sparql/tests/test-update#`). *)
  val nsUt : string
  (* W3C SHACL Test vocabulary (`http://www.w3.org/ns/shacl-test#`). *)
  val nsSht : string
  (* W3C RDFC-1.0 Test vocabulary (`https://w3c.github.io/rdf-canon/tests/vocab#`). *)
  val nsRdfc : string
  (* W3C ITS 2.0 namespace (`http://www.w3.org/2005/11/its`) for RDF 1.2 `its:dir`. *)
  val nsIts : string
  (* W3C i18n namespace (`https://www.w3.org/ns/i18n#`) for JSON-LD `rdfDirection: i18n-datatypeIri`. *)
  val nsI18n : string
  (* Adobe XMP meta wrapper namespace (`adobe:ns:meta/`). *)
  val nsXmpMeta : string
  (* Adobe XMP Basic namespace (`http://ns.adobe.com/xap/1.0/`). *)
  val nsXmp : string
  (* Adobe PDF XMP namespace (`http://ns.adobe.com/pdf/1.3/`). *)
  val nsPdf : string
  (* PDF/A Identification XMP namespace (`http://www.aiim.org/pdfa/ns/id/`). *)
  val nsPdfaid : string
  (* ODF Package RDF namespace (`http://docs.oasis-open.org/ns/office/1.2/meta/pkg#`). *)
  val nsPkg : string
  (* ODF Metadata RDF namespace (`http://docs.oasis-open.org/ns/office/1.2/meta/odf#`). *)
  val nsOdf : string
  (* XHTML RDFa namespace (`http://www.w3.org/1999/xhtml`). *)
  val nsXhtml : string

  (* ---- Namespace Combinators ---- *)

  (* `rdf name` returns `nsRdf ^ name`. *)
  val rdf : string -> string
  (* `rdfs name` returns `nsRdfs ^ name`. *)
  val rdfs : string -> string
  (* `xsd name` returns `nsXsd ^ name`. *)
  val xsd : string -> string
  (* `owl name` returns `nsOwl ^ name`. *)
  val owl : string -> string
  (* `sh name` returns `nsSh ^ name`. *)
  val sh : string -> string

  (* ---- Core RDF 1.1 & 1.2 IRIs ---- *)

  (* `rdf:type`. *)
  val rdfType : string
  (* `rdf:Property`. *)
  val rdfProperty : string
  (* `rdf:Statement`. *)
  val rdfStatement : string
  (* `rdf:subject`. *)
  val rdfSubject : string
  (* `rdf:predicate`. *)
  val rdfPredicate : string
  (* `rdf:object`. *)
  val rdfObject : string
  (* `rdf:List`. *)
  val rdfList : string
  (* `rdf:first`. *)
  val rdfFirst : string
  (* `rdf:rest`. *)
  val rdfRest : string
  (* `rdf:nil`. *)
  val rdfNil : string
  (* `rdf:Seq`. *)
  val rdfSeq : string
  (* `rdf:Bag`. *)
  val rdfBag : string
  (* `rdf:Alt`. *)
  val rdfAlt : string
  (* `rdf:value`. *)
  val rdfValue : string
  (* `rdf:langString`. *)
  val rdfLangString : string
  (* `rdf:dirLangString` (RDF 1.2). *)
  val rdfDirLangString : string
  (* `rdf:XMLLiteral`. *)
  val rdfXmlLiteral : string
  (* `rdf:HTML`. *)
  val rdfHtml : string
  (* `rdf:JSON` (JSON-LD 1.1). *)
  val rdfJson : string
  (* `rdf:CompoundLiteral` (JSON-LD 1.1). *)
  val rdfCompoundLiteral : string
  (* `rdf:language` (JSON-LD 1.1). *)
  val rdfLanguage : string
  (* `rdf:direction` (JSON-LD 1.1). *)
  val rdfDirection : string
  (* `rdf:reifies` (RDF 1.2). *)
  val rdfReifies : string
  (* `rdf:Proposition` (RDF 1.2). *)
  val rdfProposition : string
  (* `rdfMember n` returns `rdf:_n` for positive container index `n`.

     Example: `RdfVocab.rdfMember 1 = "http://www.w3.org/1999/02/22-rdf-syntax-ns#_1"` *)
  val rdfMember : int -> string

  (* ---- Core RDFS IRIs ---- *)

  (* `rdfs:Resource`. *)
  val rdfsResource : string
  (* `rdfs:Class`. *)
  val rdfsClass : string
  (* `rdfs:Literal`. *)
  val rdfsLiteral : string
  (* `rdfs:Datatype`. *)
  val rdfsDatatype : string
  (* `rdfs:subClassOf`. *)
  val rdfsSubClassOf : string
  (* `rdfs:subPropertyOf`. *)
  val rdfsSubPropertyOf : string
  (* `rdfs:domain`. *)
  val rdfsDomain : string
  (* `rdfs:range`. *)
  val rdfsRange : string
  (* `rdfs:label`. *)
  val rdfsLabel : string
  (* `rdfs:comment`. *)
  val rdfsComment : string
  (* `rdfs:Container`. *)
  val rdfsContainer : string
  (* `rdfs:ContainerMembershipProperty`. *)
  val rdfsContainerMembershipProperty : string
  (* `rdfs:member`. *)
  val rdfsMember : string

  (* ---- Core XSD Datatype IRIs ---- *)

  (* `xsd:string`. *)
  val xsdString : string
  (* `xsd:boolean`. *)
  val xsdBoolean : string
  (* `xsd:integer`. *)
  val xsdInteger : string
  (* `xsd:decimal`. *)
  val xsdDecimal : string
  (* `xsd:float`. *)
  val xsdFloat : string
  (* `xsd:double`. *)
  val xsdDouble : string
  (* `xsd:dateTime`. *)
  val xsdDateTime : string
  (* `xsd:dateTimeStamp`. *)
  val xsdDateTimeStamp : string
  (* `xsd:date`. *)
  val xsdDate : string
  (* `xsd:time`. *)
  val xsdTime : string
  (* `xsd:duration`. *)
  val xsdDuration : string
  (* `xsd:hexBinary`. *)
  val xsdHexBinary : string
  (* `xsd:base64Binary`. *)
  val xsdBase64Binary : string
  (* `xsd:anyURI`. *)
  val xsdAnyUri : string

  (* ---- Core OWL 2 IRIs ---- *)

  (* `owl:Thing`. *)
  val owlThing : string
  (* `owl:Nothing`. *)
  val owlNothing : string
  (* `owl:Class`. *)
  val owlClass : string
  (* `owl:sameAs`. *)
  val owlSameAs : string
  (* `owl:differentFrom`. *)
  val owlDifferentFrom : string
  (* `owl:equivalentClass`. *)
  val owlEquivalentClass : string
  (* `owl:equivalentProperty`. *)
  val owlEquivalentProperty : string
  (* `owl:disjointWith`. *)
  val owlDisjointWith : string
  (* `owl:inverseOf`. *)
  val owlInverseOf : string
  (* `owl:TransitiveProperty`. *)
  val owlTransitiveProperty : string
  (* `owl:SymmetricProperty`. *)
  val owlSymmetricProperty : string
  (* `owl:AsymmetricProperty`. *)
  val owlAsymmetricProperty : string
  (* `owl:FunctionalProperty`. *)
  val owlFunctionalProperty : string
  (* `owl:InverseFunctionalProperty`. *)
  val owlInverseFunctionalProperty : string
  (* `owl:IrreflexiveProperty`. *)
  val owlIrreflexiveProperty : string
  (* `owl:propertyChainAxiom`. *)
  val owlPropertyChainAxiom : string
  (* `owl:propertyDisjointWith`. *)
  val owlPropertyDisjointWith : string
  (* `owl:intersectionOf`. *)
  val owlIntersectionOf : string
  (* `owl:unionOf`. *)
  val owlUnionOf : string
  (* `owl:onProperty`. *)
  val owlOnProperty : string
  (* `owl:someValuesFrom`. *)
  val owlSomeValuesFrom : string
  (* `owl:allValuesFrom`. *)
  val owlAllValuesFrom : string
  (* `owl:hasValue`. *)
  val owlHasValue : string
  (* `owl:maxCardinality`. *)
  val owlMaxCardinality : string
  (* `owl:maxQualifiedCardinality`. *)
  val owlMaxQualifiedCardinality : string
  (* `owl:onClass`. *)
  val owlOnClass : string
  (* `owl:hasKey`. *)
  val owlHasKey : string
  (* `owl:AllDifferent`. *)
  val owlAllDifferent : string
  (* `owl:distinctMembers`. *)
  val owlDistinctMembers : string
  (* `owl:AllDisjointClasses`. *)
  val owlAllDisjointClasses : string
  (* `owl:members`. *)
  val owlMembers : string

  (* Default standard prefix map `(prefix, namespaceUri)` for compact serialization. *)
  val standardPrefixes : (string * string) list
end
