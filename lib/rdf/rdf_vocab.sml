(* Standard W3C Semantic Web, XSD, OWL 2, SHACL, W3C Test Manifest, XMP, and
   ODF RDF namespace prefixes and IRI constants (docs/plans/lib/rdf.md, M2).

   Implements: RDF_VOCAB *)
structure RdfVocab :> RDF_VOCAB =
struct
  val nsRdf     = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  val nsRdfs    = "http://www.w3.org/2000/01/rdf-schema#"
  val nsXsd     = "http://www.w3.org/2001/XMLSchema#"
  val nsOwl     = "http://www.w3.org/2002/07/owl#"
  val nsSh      = "http://www.w3.org/ns/shacl#"
  val nsDc      = "http://purl.org/dc/elements/1.1/"
  val nsDcterms = "http://purl.org/dc/terms/"
  val nsFoaf    = "http://xmlns.com/foaf/0.1/"
  val nsSkos    = "http://www.w3.org/2004/02/skos/core#"
  val nsSchema  = "https://schema.org/"
  val nsProv    = "http://www.w3.org/ns/prov#"
  val nsEarl    = "http://www.w3.org/ns/earl#"
  val nsMf      = "http://www.w3.org/2001/sw/DataAccess/tests/test-manifest#"
  val nsRdft    = "http://www.w3.org/ns/rdftest#"
  val nsQt      = "http://www.w3.org/2001/sw/DataAccess/tests/test-query#"
  val nsUt      = "http://www.w3.org/2009/sparql/tests/test-update#"
  val nsSht     = "http://www.w3.org/ns/shacl-test#"
  val nsRdfc    = "https://w3c.github.io/rdf-canon/tests/vocab#"
  val nsIts     = "http://www.w3.org/2005/11/its"
  val nsI18n    = "https://www.w3.org/ns/i18n#"
  val nsXmpMeta = "adobe:ns:meta/"
  val nsXmp     = "http://ns.adobe.com/xap/1.0/"
  val nsPdf     = "http://ns.adobe.com/pdf/1.3/"
  val nsPdfaid  = "http://www.aiim.org/pdfa/ns/id/"
  val nsPkg     = "http://docs.oasis-open.org/ns/office/1.2/meta/pkg#"
  val nsOdf     = "http://docs.oasis-open.org/ns/office/1.2/meta/odf#"
  val nsXhtml   = "http://www.w3.org/1999/xhtml"

  fun rdf s  = nsRdf ^ s
  fun rdfs s = nsRdfs ^ s
  fun xsd s  = nsXsd ^ s
  fun owl s  = nsOwl ^ s
  fun sh s   = nsSh ^ s

  val rdfType            = rdf "type"
  val rdfProperty        = rdf "Property"
  val rdfStatement       = rdf "Statement"
  val rdfSubject         = rdf "subject"
  val rdfPredicate       = rdf "predicate"
  val rdfObject          = rdf "object"
  val rdfList            = rdf "List"
  val rdfFirst           = rdf "first"
  val rdfRest            = rdf "rest"
  val rdfNil             = rdf "nil"
  val rdfSeq             = rdf "Seq"
  val rdfBag             = rdf "Bag"
  val rdfAlt             = rdf "Alt"
  val rdfValue           = rdf "value"
  val rdfLangString      = rdf "langString"
  val rdfDirLangString   = rdf "dirLangString"
  val rdfXmlLiteral      = rdf "XMLLiteral"
  val rdfHtml            = rdf "HTML"
  val rdfJson            = rdf "JSON"
  val rdfCompoundLiteral = rdf "CompoundLiteral"
  val rdfLanguage        = rdf "language"
  val rdfDirection       = rdf "direction"
  val rdfReifies         = rdf "reifies"
  val rdfProposition     = rdf "Proposition"
  fun rdfMember n        = rdf ("_" ^ Int.toString n)

  val rdfsResource                    = rdfs "Resource"
  val rdfsClass                       = rdfs "Class"
  val rdfsLiteral                     = rdfs "Literal"
  val rdfsDatatype                    = rdfs "Datatype"
  val rdfsSubClassOf                  = rdfs "subClassOf"
  val rdfsSubPropertyOf               = rdfs "subPropertyOf"
  val rdfsDomain                      = rdfs "domain"
  val rdfsRange                       = rdfs "range"
  val rdfsLabel                       = rdfs "label"
  val rdfsComment                     = rdfs "comment"
  val rdfsContainer                   = rdfs "Container"
  val rdfsContainerMembershipProperty = rdfs "ContainerMembershipProperty"
  val rdfsMember                      = rdfs "member"

  val xsdString        = xsd "string"
  val xsdBoolean       = xsd "boolean"
  val xsdInteger       = xsd "integer"
  val xsdDecimal       = xsd "decimal"
  val xsdFloat         = xsd "float"
  val xsdDouble        = xsd "double"
  val xsdDateTime      = xsd "dateTime"
  val xsdDateTimeStamp = xsd "dateTimeStamp"
  val xsdDate          = xsd "date"
  val xsdTime          = xsd "time"
  val xsdDuration      = xsd "duration"
  val xsdHexBinary     = xsd "hexBinary"
  val xsdBase64Binary  = xsd "base64Binary"
  val xsdAnyUri        = xsd "anyURI"

  val owlThing                   = owl "Thing"
  val owlNothing                 = owl "Nothing"
  val owlClass                   = owl "Class"
  val owlSameAs                  = owl "sameAs"
  val owlDifferentFrom           = owl "differentFrom"
  val owlEquivalentClass         = owl "equivalentClass"
  val owlEquivalentProperty      = owl "equivalentProperty"
  val owlDisjointWith            = owl "disjointWith"
  val owlInverseOf               = owl "inverseOf"
  val owlTransitiveProperty      = owl "TransitiveProperty"
  val owlSymmetricProperty       = owl "SymmetricProperty"
  val owlAsymmetricProperty      = owl "AsymmetricProperty"
  val owlFunctionalProperty      = owl "FunctionalProperty"
  val owlInverseFunctionalProperty = owl "InverseFunctionalProperty"
  val owlIrreflexiveProperty     = owl "IrreflexiveProperty"
  val owlPropertyChainAxiom      = owl "propertyChainAxiom"
  val owlPropertyDisjointWith    = owl "propertyDisjointWith"
  val owlIntersectionOf          = owl "intersectionOf"
  val owlUnionOf                 = owl "unionOf"
  val owlOnProperty              = owl "onProperty"
  val owlSomeValuesFrom          = owl "someValuesFrom"
  val owlAllValuesFrom           = owl "allValuesFrom"
  val owlHasValue                = owl "hasValue"
  val owlMaxCardinality          = owl "maxCardinality"
  val owlMaxQualifiedCardinality = owl "maxQualifiedCardinality"
  val owlOnClass                 = owl "onClass"
  val owlHasKey                  = owl "hasKey"
  val owlAllDifferent            = owl "AllDifferent"
  val owlDistinctMembers         = owl "distinctMembers"
  val owlAllDisjointClasses      = owl "AllDisjointClasses"
  val owlMembers                 = owl "members"

  val standardPrefixes : (string * string) list = [
    ("rdf",     nsRdf),
    ("rdfs",    nsRdfs),
    ("xsd",     nsXsd),
    ("owl",     nsOwl),
    ("sh",      nsSh),
    ("dc",      nsDc),
    ("dcterms", nsDcterms),
    ("foaf",    nsFoaf),
    ("skos",    nsSkos),
    ("schema",  nsSchema),
    ("prov",    nsProv)
  ]
end
