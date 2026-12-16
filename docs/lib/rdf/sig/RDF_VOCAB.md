# signature RDF_VOCAB

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_VOCAB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 116 of 116 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_vocab\_sig.sml](../../../../lib/rdf/rdf_vocab_sig.sml) |

## Synopsis

```sml
signature RDF_VOCAB
structure RdfVocab :> RDF_VOCAB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfVocab`](../str/RdfVocab.md) | Standard W3C Semantic Web, XSD, OWL 2, SHACL, W3C Test Manifest, XMP, and ODF RDF namespace prefixes and IRI constants (docs/plans/lib/rdf.md, M2). | [lib/rdf/rdf\_vocab.sml](../../../../lib/rdf/rdf_vocab.sml) |

Standard W3C Semantic Web, XML Schema, OWL 2, SHACL, W3C Test Manifest,
EARL, XMP, and ODF RDF namespace prefixes and IRI constants.

## Contents

[Namespace URIs](#namespace-uris) &middot;
[Namespace Combinators](#namespace-combinators) &middot;
[Core RDF 1.1 &amp; 1.2 IRIs](#core-rdf-11--12-iris) &middot;
[Core RDFS IRIs](#core-rdfs-iris) &middot;
[Core XSD Datatype IRIs](#core-xsd-datatype-iris) &middot;
[Core OWL 2 IRIs](#core-owl-2-iris)

## Interface

<pre>
signature RDF_VOCAB =
sig
  val <a href="#val-nsrdf">nsRdf</a> : string
  val <a href="#val-nsrdfs">nsRdfs</a> : string
  val <a href="#val-nsxsd">nsXsd</a> : string
  val <a href="#val-nsowl">nsOwl</a> : string
  val <a href="#val-nssh">nsSh</a> : string
  val <a href="#val-nsdc">nsDc</a> : string
  val <a href="#val-nsdcterms">nsDcterms</a> : string
  val <a href="#val-nsfoaf">nsFoaf</a> : string
  val <a href="#val-nsskos">nsSkos</a> : string
  val <a href="#val-nsschema">nsSchema</a> : string
  val <a href="#val-nsprov">nsProv</a> : string
  val <a href="#val-nsearl">nsEarl</a> : string
  val <a href="#val-nsmf">nsMf</a> : string
  val <a href="#val-nsrdft">nsRdft</a> : string
  val <a href="#val-nsqt">nsQt</a> : string
  val <a href="#val-nsut">nsUt</a> : string
  val <a href="#val-nssht">nsSht</a> : string
  val <a href="#val-nsrdfc">nsRdfc</a> : string
  val <a href="#val-nsits">nsIts</a> : string
  val <a href="#val-nsi18n">nsI18n</a> : string
  val <a href="#val-nsxmpmeta">nsXmpMeta</a> : string
  val <a href="#val-nsxmp">nsXmp</a> : string
  val <a href="#val-nspdf">nsPdf</a> : string
  val <a href="#val-nspdfaid">nsPdfaid</a> : string
  val <a href="#val-nspkg">nsPkg</a> : string
  val <a href="#val-nsodf">nsOdf</a> : string
  val <a href="#val-nsxhtml">nsXhtml</a> : string
  val <a href="#val-rdf">rdf</a> : string -&gt; string
  val <a href="#val-rdfs">rdfs</a> : string -&gt; string
  val <a href="#val-xsd">xsd</a> : string -&gt; string
  val <a href="#val-owl">owl</a> : string -&gt; string
  val <a href="#val-sh">sh</a> : string -&gt; string
  val <a href="#val-rdftype">rdfType</a> : string
  val <a href="#val-rdfproperty">rdfProperty</a> : string
  val <a href="#val-rdfstatement">rdfStatement</a> : string
  val <a href="#val-rdfsubject">rdfSubject</a> : string
  val <a href="#val-rdfpredicate">rdfPredicate</a> : string
  val <a href="#val-rdfobject">rdfObject</a> : string
  val <a href="#val-rdflist">rdfList</a> : string
  val <a href="#val-rdffirst">rdfFirst</a> : string
  val <a href="#val-rdfrest">rdfRest</a> : string
  val <a href="#val-rdfnil">rdfNil</a> : string
  val <a href="#val-rdfseq">rdfSeq</a> : string
  val <a href="#val-rdfbag">rdfBag</a> : string
  val <a href="#val-rdfalt">rdfAlt</a> : string
  val <a href="#val-rdfvalue">rdfValue</a> : string
  val <a href="#val-rdflangstring">rdfLangString</a> : string
  val <a href="#val-rdfdirlangstring">rdfDirLangString</a> : string
  val <a href="#val-rdfxmlliteral">rdfXmlLiteral</a> : string
  val <a href="#val-rdfhtml">rdfHtml</a> : string
  val <a href="#val-rdfjson">rdfJson</a> : string
  val <a href="#val-rdfcompoundliteral">rdfCompoundLiteral</a> : string
  val <a href="#val-rdflanguage">rdfLanguage</a> : string
  val <a href="#val-rdfdirection">rdfDirection</a> : string
  val <a href="#val-rdfreifies">rdfReifies</a> : string
  val <a href="#val-rdfproposition">rdfProposition</a> : string
  val <a href="#val-rdfmember">rdfMember</a> : int -&gt; string
  val <a href="#val-rdfsresource">rdfsResource</a> : string
  val <a href="#val-rdfsclass">rdfsClass</a> : string
  val <a href="#val-rdfsliteral">rdfsLiteral</a> : string
  val <a href="#val-rdfsdatatype">rdfsDatatype</a> : string
  val <a href="#val-rdfssubclassof">rdfsSubClassOf</a> : string
  val <a href="#val-rdfssubpropertyof">rdfsSubPropertyOf</a> : string
  val <a href="#val-rdfsdomain">rdfsDomain</a> : string
  val <a href="#val-rdfsrange">rdfsRange</a> : string
  val <a href="#val-rdfslabel">rdfsLabel</a> : string
  val <a href="#val-rdfscomment">rdfsComment</a> : string
  val <a href="#val-rdfscontainer">rdfsContainer</a> : string
  val <a href="#val-rdfscontainermembershipproperty">rdfsContainerMembershipProperty</a> : string
  val <a href="#val-rdfsmember">rdfsMember</a> : string
  val <a href="#val-xsdstring">xsdString</a> : string
  val <a href="#val-xsdboolean">xsdBoolean</a> : string
  val <a href="#val-xsdinteger">xsdInteger</a> : string
  val <a href="#val-xsddecimal">xsdDecimal</a> : string
  val <a href="#val-xsdfloat">xsdFloat</a> : string
  val <a href="#val-xsddouble">xsdDouble</a> : string
  val <a href="#val-xsddatetime">xsdDateTime</a> : string
  val <a href="#val-xsddatetimestamp">xsdDateTimeStamp</a> : string
  val <a href="#val-xsddate">xsdDate</a> : string
  val <a href="#val-xsdtime">xsdTime</a> : string
  val <a href="#val-xsdduration">xsdDuration</a> : string
  val <a href="#val-xsdhexbinary">xsdHexBinary</a> : string
  val <a href="#val-xsdbase64binary">xsdBase64Binary</a> : string
  val <a href="#val-xsdanyuri">xsdAnyUri</a> : string
  val <a href="#val-owlthing">owlThing</a> : string
  val <a href="#val-owlnothing">owlNothing</a> : string
  val <a href="#val-owlclass">owlClass</a> : string
  val <a href="#val-owlsameas">owlSameAs</a> : string
  val <a href="#val-owldifferentfrom">owlDifferentFrom</a> : string
  val <a href="#val-owlequivalentclass">owlEquivalentClass</a> : string
  val <a href="#val-owlequivalentproperty">owlEquivalentProperty</a> : string
  val <a href="#val-owldisjointwith">owlDisjointWith</a> : string
  val <a href="#val-owlinverseof">owlInverseOf</a> : string
  val <a href="#val-owltransitiveproperty">owlTransitiveProperty</a> : string
  val <a href="#val-owlsymmetricproperty">owlSymmetricProperty</a> : string
  val <a href="#val-owlasymmetricproperty">owlAsymmetricProperty</a> : string
  val <a href="#val-owlfunctionalproperty">owlFunctionalProperty</a> : string
  val <a href="#val-owlinversefunctionalproperty">owlInverseFunctionalProperty</a> : string
  val <a href="#val-owlirreflexiveproperty">owlIrreflexiveProperty</a> : string
  val <a href="#val-owlpropertychainaxiom">owlPropertyChainAxiom</a> : string
  val <a href="#val-owlpropertydisjointwith">owlPropertyDisjointWith</a> : string
  val <a href="#val-owlintersectionof">owlIntersectionOf</a> : string
  val <a href="#val-owlunionof">owlUnionOf</a> : string
  val <a href="#val-owlonproperty">owlOnProperty</a> : string
  val <a href="#val-owlsomevaluesfrom">owlSomeValuesFrom</a> : string
  val <a href="#val-owlallvaluesfrom">owlAllValuesFrom</a> : string
  val <a href="#val-owlhasvalue">owlHasValue</a> : string
  val <a href="#val-owlmaxcardinality">owlMaxCardinality</a> : string
  val <a href="#val-owlmaxqualifiedcardinality">owlMaxQualifiedCardinality</a> : string
  val <a href="#val-owlonclass">owlOnClass</a> : string
  val <a href="#val-owlhaskey">owlHasKey</a> : string
  val <a href="#val-owlalldifferent">owlAllDifferent</a> : string
  val <a href="#val-owldistinctmembers">owlDistinctMembers</a> : string
  val <a href="#val-owlalldisjointclasses">owlAllDisjointClasses</a> : string
  val <a href="#val-owlmembers">owlMembers</a> : string
  val <a href="#val-standardprefixes">standardPrefixes</a> : (string * string) list
end
</pre>

## Namespace URIs

### <a name="val-nsrdf"></a>`nsRdf`

```sml
val nsRdf : string
```

RDF syntax namespace (`http://www.w3.org/1999/02/22-rdf-syntax-ns#`).

### <a name="val-nsrdfs"></a>`nsRdfs`

```sml
val nsRdfs : string
```

RDF Schema namespace (`http://www.w3.org/2000/01/rdf-schema#`).

### <a name="val-nsxsd"></a>`nsXsd`

```sml
val nsXsd : string
```

XML Schema Datatypes namespace (`http://www.w3.org/2001/XMLSchema#`).

### <a name="val-nsowl"></a>`nsOwl`

```sml
val nsOwl : string
```

OWL 2 namespace (`http://www.w3.org/2002/07/owl#`).

### <a name="val-nssh"></a>`nsSh`

```sml
val nsSh : string
```

SHACL namespace (`http://www.w3.org/ns/shacl#`).

### <a name="val-nsdc"></a>`nsDc`

```sml
val nsDc : string
```

Dublin Core Elements 1.1 namespace (`http://purl.org/dc/elements/1.1/`).

### <a name="val-nsdcterms"></a>`nsDcterms`

```sml
val nsDcterms : string
```

Dublin Core Terms namespace (`http://purl.org/dc/terms/`).

### <a name="val-nsfoaf"></a>`nsFoaf`

```sml
val nsFoaf : string
```

FOAF namespace (`http://xmlns.com/foaf/0.1/`).

### <a name="val-nsskos"></a>`nsSkos`

```sml
val nsSkos : string
```

SKOS namespace (`http://www.w3.org/2004/02/skos/core#`).

### <a name="val-nsschema"></a>`nsSchema`

```sml
val nsSchema : string
```

Schema.org namespace (`https://schema.org/`).

### <a name="val-nsprov"></a>`nsProv`

```sml
val nsProv : string
```

W3C PROV-O namespace (`http://www.w3.org/ns/prov#`).

### <a name="val-nsearl"></a>`nsEarl`

```sml
val nsEarl : string
```

W3C EARL 1.0 namespace (`http://www.w3.org/ns/earl#`).

### <a name="val-nsmf"></a>`nsMf`

```sml
val nsMf : string
```

W3C Test Manifest namespace (`http://www.w3.org/2001/sw/DataAccess/tests/test-manifest#`).

### <a name="val-nsrdft"></a>`nsRdft`

```sml
val nsRdft : string
```

W3C RDF Test vocabulary (`http://www.w3.org/ns/rdftest#`).

### <a name="val-nsqt"></a>`nsQt`

```sml
val nsQt : string
```

W3C SPARQL Query Test vocabulary (`http://www.w3.org/2001/sw/DataAccess/tests/test-query#`).

### <a name="val-nsut"></a>`nsUt`

```sml
val nsUt : string
```

W3C SPARQL Update Test vocabulary (`http://www.w3.org/2009/sparql/tests/test-update#`).

### <a name="val-nssht"></a>`nsSht`

```sml
val nsSht : string
```

W3C SHACL Test vocabulary (`http://www.w3.org/ns/shacl-test#`).

### <a name="val-nsrdfc"></a>`nsRdfc`

```sml
val nsRdfc : string
```

W3C RDFC-1.0 Test vocabulary (`https://w3c.github.io/rdf-canon/tests/vocab#`).

### <a name="val-nsits"></a>`nsIts`

```sml
val nsIts : string
```

W3C ITS 2.0 namespace (`http://www.w3.org/2005/11/its`) for RDF 1.2 `its:dir`.

### <a name="val-nsi18n"></a>`nsI18n`

```sml
val nsI18n : string
```

W3C i18n namespace (`https://www.w3.org/ns/i18n#`) for JSON-LD `rdfDirection: i18n-datatypeIri`.

### <a name="val-nsxmpmeta"></a>`nsXmpMeta`

```sml
val nsXmpMeta : string
```

Adobe XMP meta wrapper namespace (`adobe:ns:meta/`).

### <a name="val-nsxmp"></a>`nsXmp`

```sml
val nsXmp : string
```

Adobe XMP Basic namespace (`http://ns.adobe.com/xap/1.0/`).

### <a name="val-nspdf"></a>`nsPdf`

```sml
val nsPdf : string
```

Adobe PDF XMP namespace (`http://ns.adobe.com/pdf/1.3/`).

### <a name="val-nspdfaid"></a>`nsPdfaid`

```sml
val nsPdfaid : string
```

PDF/A Identification XMP namespace (`http://www.aiim.org/pdfa/ns/id/`).

### <a name="val-nspkg"></a>`nsPkg`

```sml
val nsPkg : string
```

ODF Package RDF namespace (`http://docs.oasis-open.org/ns/office/1.2/meta/pkg#`).

### <a name="val-nsodf"></a>`nsOdf`

```sml
val nsOdf : string
```

ODF Metadata RDF namespace (`http://docs.oasis-open.org/ns/office/1.2/meta/odf#`).

### <a name="val-nsxhtml"></a>`nsXhtml`

```sml
val nsXhtml : string
```

XHTML RDFa namespace (`http://www.w3.org/1999/xhtml`).

## Namespace Combinators

### <a name="val-rdf"></a>`rdf`

```sml
val rdf : string -> string
```

`rdf name` returns `nsRdf ^ name`.

### <a name="val-rdfs"></a>`rdfs`

```sml
val rdfs : string -> string
```

`rdfs name` returns `nsRdfs ^ name`.

### <a name="val-xsd"></a>`xsd`

```sml
val xsd : string -> string
```

`xsd name` returns `nsXsd ^ name`.

### <a name="val-owl"></a>`owl`

```sml
val owl : string -> string
```

`owl name` returns `nsOwl ^ name`.

### <a name="val-sh"></a>`sh`

```sml
val sh : string -> string
```

`sh name` returns `nsSh ^ name`.

## Core RDF 1.1 &amp; 1.2 IRIs

### <a name="val-rdftype"></a>`rdfType`

```sml
val rdfType : string
```

`rdf:type`.

### <a name="val-rdfproperty"></a>`rdfProperty`

```sml
val rdfProperty : string
```

`rdf:Property`.

### <a name="val-rdfstatement"></a>`rdfStatement`

```sml
val rdfStatement : string
```

`rdf:Statement`.

### <a name="val-rdfsubject"></a>`rdfSubject`

```sml
val rdfSubject : string
```

`rdf:subject`.

### <a name="val-rdfpredicate"></a>`rdfPredicate`

```sml
val rdfPredicate : string
```

`rdf:predicate`.

### <a name="val-rdfobject"></a>`rdfObject`

```sml
val rdfObject : string
```

`rdf:object`.

### <a name="val-rdflist"></a>`rdfList`

```sml
val rdfList : string
```

`rdf:List`.

### <a name="val-rdffirst"></a>`rdfFirst`

```sml
val rdfFirst : string
```

`rdf:first`.

### <a name="val-rdfrest"></a>`rdfRest`

```sml
val rdfRest : string
```

`rdf:rest`.

### <a name="val-rdfnil"></a>`rdfNil`

```sml
val rdfNil : string
```

`rdf:nil`.

### <a name="val-rdfseq"></a>`rdfSeq`

```sml
val rdfSeq : string
```

`rdf:Seq`.

### <a name="val-rdfbag"></a>`rdfBag`

```sml
val rdfBag : string
```

`rdf:Bag`.

### <a name="val-rdfalt"></a>`rdfAlt`

```sml
val rdfAlt : string
```

`rdf:Alt`.

### <a name="val-rdfvalue"></a>`rdfValue`

```sml
val rdfValue : string
```

`rdf:value`.

### <a name="val-rdflangstring"></a>`rdfLangString`

```sml
val rdfLangString : string
```

`rdf:langString`.

### <a name="val-rdfdirlangstring"></a>`rdfDirLangString`

```sml
val rdfDirLangString : string
```

`rdf:dirLangString` (RDF 1.2).

### <a name="val-rdfxmlliteral"></a>`rdfXmlLiteral`

```sml
val rdfXmlLiteral : string
```

`rdf:XMLLiteral`.

### <a name="val-rdfhtml"></a>`rdfHtml`

```sml
val rdfHtml : string
```

`rdf:HTML`.

### <a name="val-rdfjson"></a>`rdfJson`

```sml
val rdfJson : string
```

`rdf:JSON` (JSON-LD 1.1).

### <a name="val-rdfcompoundliteral"></a>`rdfCompoundLiteral`

```sml
val rdfCompoundLiteral : string
```

`rdf:CompoundLiteral` (JSON-LD 1.1).

### <a name="val-rdflanguage"></a>`rdfLanguage`

```sml
val rdfLanguage : string
```

`rdf:language` (JSON-LD 1.1).

### <a name="val-rdfdirection"></a>`rdfDirection`

```sml
val rdfDirection : string
```

`rdf:direction` (JSON-LD 1.1).

### <a name="val-rdfreifies"></a>`rdfReifies`

```sml
val rdfReifies : string
```

`rdf:reifies` (RDF 1.2).

### <a name="val-rdfproposition"></a>`rdfProposition`

```sml
val rdfProposition : string
```

`rdf:Proposition` (RDF 1.2).

### <a name="val-rdfmember"></a>`rdfMember`

```sml
val rdfMember : int -> string
```

`rdfMember n` returns `rdf:_n` for positive container index `n`.

**Example** `RdfVocab.rdfMember 1 = "http://www.w3.org/1999/02/22-rdf-syntax-ns#_1"`

## Core RDFS IRIs

### <a name="val-rdfsresource"></a>`rdfsResource`

```sml
val rdfsResource : string
```

`rdfs:Resource`.

### <a name="val-rdfsclass"></a>`rdfsClass`

```sml
val rdfsClass : string
```

`rdfs:Class`.

### <a name="val-rdfsliteral"></a>`rdfsLiteral`

```sml
val rdfsLiteral : string
```

`rdfs:Literal`.

### <a name="val-rdfsdatatype"></a>`rdfsDatatype`

```sml
val rdfsDatatype : string
```

`rdfs:Datatype`.

### <a name="val-rdfssubclassof"></a>`rdfsSubClassOf`

```sml
val rdfsSubClassOf : string
```

`rdfs:subClassOf`.

### <a name="val-rdfssubpropertyof"></a>`rdfsSubPropertyOf`

```sml
val rdfsSubPropertyOf : string
```

`rdfs:subPropertyOf`.

### <a name="val-rdfsdomain"></a>`rdfsDomain`

```sml
val rdfsDomain : string
```

`rdfs:domain`.

### <a name="val-rdfsrange"></a>`rdfsRange`

```sml
val rdfsRange : string
```

`rdfs:range`.

### <a name="val-rdfslabel"></a>`rdfsLabel`

```sml
val rdfsLabel : string
```

`rdfs:label`.

### <a name="val-rdfscomment"></a>`rdfsComment`

```sml
val rdfsComment : string
```

`rdfs:comment`.

### <a name="val-rdfscontainer"></a>`rdfsContainer`

```sml
val rdfsContainer : string
```

`rdfs:Container`.

### <a name="val-rdfscontainermembershipproperty"></a>`rdfsContainerMembershipProperty`

```sml
val rdfsContainerMembershipProperty : string
```

`rdfs:ContainerMembershipProperty`.

### <a name="val-rdfsmember"></a>`rdfsMember`

```sml
val rdfsMember : string
```

`rdfs:member`.

## Core XSD Datatype IRIs

### <a name="val-xsdstring"></a>`xsdString`

```sml
val xsdString : string
```

`xsd:string`.

### <a name="val-xsdboolean"></a>`xsdBoolean`

```sml
val xsdBoolean : string
```

`xsd:boolean`.

### <a name="val-xsdinteger"></a>`xsdInteger`

```sml
val xsdInteger : string
```

`xsd:integer`.

### <a name="val-xsddecimal"></a>`xsdDecimal`

```sml
val xsdDecimal : string
```

`xsd:decimal`.

### <a name="val-xsdfloat"></a>`xsdFloat`

```sml
val xsdFloat : string
```

`xsd:float`.

### <a name="val-xsddouble"></a>`xsdDouble`

```sml
val xsdDouble : string
```

`xsd:double`.

### <a name="val-xsddatetime"></a>`xsdDateTime`

```sml
val xsdDateTime : string
```

`xsd:dateTime`.

### <a name="val-xsddatetimestamp"></a>`xsdDateTimeStamp`

```sml
val xsdDateTimeStamp : string
```

`xsd:dateTimeStamp`.

### <a name="val-xsddate"></a>`xsdDate`

```sml
val xsdDate : string
```

`xsd:date`.

### <a name="val-xsdtime"></a>`xsdTime`

```sml
val xsdTime : string
```

`xsd:time`.

### <a name="val-xsdduration"></a>`xsdDuration`

```sml
val xsdDuration : string
```

`xsd:duration`.

### <a name="val-xsdhexbinary"></a>`xsdHexBinary`

```sml
val xsdHexBinary : string
```

`xsd:hexBinary`.

### <a name="val-xsdbase64binary"></a>`xsdBase64Binary`

```sml
val xsdBase64Binary : string
```

`xsd:base64Binary`.

### <a name="val-xsdanyuri"></a>`xsdAnyUri`

```sml
val xsdAnyUri : string
```

`xsd:anyURI`.

## Core OWL 2 IRIs

### <a name="val-owlthing"></a>`owlThing`

```sml
val owlThing : string
```

`owl:Thing`.

### <a name="val-owlnothing"></a>`owlNothing`

```sml
val owlNothing : string
```

`owl:Nothing`.

### <a name="val-owlclass"></a>`owlClass`

```sml
val owlClass : string
```

`owl:Class`.

### <a name="val-owlsameas"></a>`owlSameAs`

```sml
val owlSameAs : string
```

`owl:sameAs`.

### <a name="val-owldifferentfrom"></a>`owlDifferentFrom`

```sml
val owlDifferentFrom : string
```

`owl:differentFrom`.

### <a name="val-owlequivalentclass"></a>`owlEquivalentClass`

```sml
val owlEquivalentClass : string
```

`owl:equivalentClass`.

### <a name="val-owlequivalentproperty"></a>`owlEquivalentProperty`

```sml
val owlEquivalentProperty : string
```

`owl:equivalentProperty`.

### <a name="val-owldisjointwith"></a>`owlDisjointWith`

```sml
val owlDisjointWith : string
```

`owl:disjointWith`.

### <a name="val-owlinverseof"></a>`owlInverseOf`

```sml
val owlInverseOf : string
```

`owl:inverseOf`.

### <a name="val-owltransitiveproperty"></a>`owlTransitiveProperty`

```sml
val owlTransitiveProperty : string
```

`owl:TransitiveProperty`.

### <a name="val-owlsymmetricproperty"></a>`owlSymmetricProperty`

```sml
val owlSymmetricProperty : string
```

`owl:SymmetricProperty`.

### <a name="val-owlasymmetricproperty"></a>`owlAsymmetricProperty`

```sml
val owlAsymmetricProperty : string
```

`owl:AsymmetricProperty`.

### <a name="val-owlfunctionalproperty"></a>`owlFunctionalProperty`

```sml
val owlFunctionalProperty : string
```

`owl:FunctionalProperty`.

### <a name="val-owlinversefunctionalproperty"></a>`owlInverseFunctionalProperty`

```sml
val owlInverseFunctionalProperty : string
```

`owl:InverseFunctionalProperty`.

### <a name="val-owlirreflexiveproperty"></a>`owlIrreflexiveProperty`

```sml
val owlIrreflexiveProperty : string
```

`owl:IrreflexiveProperty`.

### <a name="val-owlpropertychainaxiom"></a>`owlPropertyChainAxiom`

```sml
val owlPropertyChainAxiom : string
```

`owl:propertyChainAxiom`.

### <a name="val-owlpropertydisjointwith"></a>`owlPropertyDisjointWith`

```sml
val owlPropertyDisjointWith : string
```

`owl:propertyDisjointWith`.

### <a name="val-owlintersectionof"></a>`owlIntersectionOf`

```sml
val owlIntersectionOf : string
```

`owl:intersectionOf`.

### <a name="val-owlunionof"></a>`owlUnionOf`

```sml
val owlUnionOf : string
```

`owl:unionOf`.

### <a name="val-owlonproperty"></a>`owlOnProperty`

```sml
val owlOnProperty : string
```

`owl:onProperty`.

### <a name="val-owlsomevaluesfrom"></a>`owlSomeValuesFrom`

```sml
val owlSomeValuesFrom : string
```

`owl:someValuesFrom`.

### <a name="val-owlallvaluesfrom"></a>`owlAllValuesFrom`

```sml
val owlAllValuesFrom : string
```

`owl:allValuesFrom`.

### <a name="val-owlhasvalue"></a>`owlHasValue`

```sml
val owlHasValue : string
```

`owl:hasValue`.

### <a name="val-owlmaxcardinality"></a>`owlMaxCardinality`

```sml
val owlMaxCardinality : string
```

`owl:maxCardinality`.

### <a name="val-owlmaxqualifiedcardinality"></a>`owlMaxQualifiedCardinality`

```sml
val owlMaxQualifiedCardinality : string
```

`owl:maxQualifiedCardinality`.

### <a name="val-owlonclass"></a>`owlOnClass`

```sml
val owlOnClass : string
```

`owl:onClass`.

### <a name="val-owlhaskey"></a>`owlHasKey`

```sml
val owlHasKey : string
```

`owl:hasKey`.

### <a name="val-owlalldifferent"></a>`owlAllDifferent`

```sml
val owlAllDifferent : string
```

`owl:AllDifferent`.

### <a name="val-owldistinctmembers"></a>`owlDistinctMembers`

```sml
val owlDistinctMembers : string
```

`owl:distinctMembers`.

### <a name="val-owlalldisjointclasses"></a>`owlAllDisjointClasses`

```sml
val owlAllDisjointClasses : string
```

`owl:AllDisjointClasses`.

### <a name="val-owlmembers"></a>`owlMembers`

```sml
val owlMembers : string
```

`owl:members`.

### <a name="val-standardprefixes"></a>`standardPrefixes`

```sml
val standardPrefixes : (string * string) list
```

Default standard prefix map `(prefix, namespaceUri)` for compact serialization.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_vocab\_sig.sml; do not edit.</sub>
