# structure RdfVocab

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **RdfVocab**

|  |  |
| --- | --- |
| Signature | [`RDF_VOCAB`](../sig/RDF_VOCAB.md) |
| Status | required |
| Members | 116 |
| Tests | not listed |
| Source | [lib/rdf/rdf\_vocab.sml](../../../../lib/rdf/rdf_vocab.sml) |

## Synopsis

```sml
structure RdfVocab :> RDF_VOCAB
```

Standard W3C Semantic Web, XSD, OWL 2, SHACL, W3C Test Manifest, XMP, and
ODF RDF namespace prefixes and IRI constants (docs/plans/lib/rdf.md, M2).

## Members

What each means is on [`RDF_VOCAB`](../sig/RDF_VOCAB.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`nsDc`](../sig/RDF_VOCAB.md#val-nsdc) | `string` |
| val | [`nsDcterms`](../sig/RDF_VOCAB.md#val-nsdcterms) | `string` |
| val | [`nsEarl`](../sig/RDF_VOCAB.md#val-nsearl) | `string` |
| val | [`nsFoaf`](../sig/RDF_VOCAB.md#val-nsfoaf) | `string` |
| val | [`nsI18n`](../sig/RDF_VOCAB.md#val-nsi18n) | `string` |
| val | [`nsIts`](../sig/RDF_VOCAB.md#val-nsits) | `string` |
| val | [`nsMf`](../sig/RDF_VOCAB.md#val-nsmf) | `string` |
| val | [`nsOdf`](../sig/RDF_VOCAB.md#val-nsodf) | `string` |
| val | [`nsOwl`](../sig/RDF_VOCAB.md#val-nsowl) | `string` |
| val | [`nsPdf`](../sig/RDF_VOCAB.md#val-nspdf) | `string` |
| val | [`nsPdfaid`](../sig/RDF_VOCAB.md#val-nspdfaid) | `string` |
| val | [`nsPkg`](../sig/RDF_VOCAB.md#val-nspkg) | `string` |
| val | [`nsProv`](../sig/RDF_VOCAB.md#val-nsprov) | `string` |
| val | [`nsQt`](../sig/RDF_VOCAB.md#val-nsqt) | `string` |
| val | [`nsRdf`](../sig/RDF_VOCAB.md#val-nsrdf) | `string` |
| val | [`nsRdfc`](../sig/RDF_VOCAB.md#val-nsrdfc) | `string` |
| val | [`nsRdfs`](../sig/RDF_VOCAB.md#val-nsrdfs) | `string` |
| val | [`nsRdft`](../sig/RDF_VOCAB.md#val-nsrdft) | `string` |
| val | [`nsSchema`](../sig/RDF_VOCAB.md#val-nsschema) | `string` |
| val | [`nsSh`](../sig/RDF_VOCAB.md#val-nssh) | `string` |
| val | [`nsSht`](../sig/RDF_VOCAB.md#val-nssht) | `string` |
| val | [`nsSkos`](../sig/RDF_VOCAB.md#val-nsskos) | `string` |
| val | [`nsUt`](../sig/RDF_VOCAB.md#val-nsut) | `string` |
| val | [`nsXhtml`](../sig/RDF_VOCAB.md#val-nsxhtml) | `string` |
| val | [`nsXmp`](../sig/RDF_VOCAB.md#val-nsxmp) | `string` |
| val | [`nsXmpMeta`](../sig/RDF_VOCAB.md#val-nsxmpmeta) | `string` |
| val | [`nsXsd`](../sig/RDF_VOCAB.md#val-nsxsd) | `string` |
| val | [`owl`](../sig/RDF_VOCAB.md#val-owl) | `string -> string` |
| val | [`owlAllDifferent`](../sig/RDF_VOCAB.md#val-owlalldifferent) | `string` |
| val | [`owlAllDisjointClasses`](../sig/RDF_VOCAB.md#val-owlalldisjointclasses) | `string` |
| val | [`owlAllValuesFrom`](../sig/RDF_VOCAB.md#val-owlallvaluesfrom) | `string` |
| val | [`owlAsymmetricProperty`](../sig/RDF_VOCAB.md#val-owlasymmetricproperty) | `string` |
| val | [`owlClass`](../sig/RDF_VOCAB.md#val-owlclass) | `string` |
| val | [`owlDifferentFrom`](../sig/RDF_VOCAB.md#val-owldifferentfrom) | `string` |
| val | [`owlDisjointWith`](../sig/RDF_VOCAB.md#val-owldisjointwith) | `string` |
| val | [`owlDistinctMembers`](../sig/RDF_VOCAB.md#val-owldistinctmembers) | `string` |
| val | [`owlEquivalentClass`](../sig/RDF_VOCAB.md#val-owlequivalentclass) | `string` |
| val | [`owlEquivalentProperty`](../sig/RDF_VOCAB.md#val-owlequivalentproperty) | `string` |
| val | [`owlFunctionalProperty`](../sig/RDF_VOCAB.md#val-owlfunctionalproperty) | `string` |
| val | [`owlHasKey`](../sig/RDF_VOCAB.md#val-owlhaskey) | `string` |
| val | [`owlHasValue`](../sig/RDF_VOCAB.md#val-owlhasvalue) | `string` |
| val | [`owlIntersectionOf`](../sig/RDF_VOCAB.md#val-owlintersectionof) | `string` |
| val | [`owlInverseFunctionalProperty`](../sig/RDF_VOCAB.md#val-owlinversefunctionalproperty) | `string` |
| val | [`owlInverseOf`](../sig/RDF_VOCAB.md#val-owlinverseof) | `string` |
| val | [`owlIrreflexiveProperty`](../sig/RDF_VOCAB.md#val-owlirreflexiveproperty) | `string` |
| val | [`owlMaxCardinality`](../sig/RDF_VOCAB.md#val-owlmaxcardinality) | `string` |
| val | [`owlMaxQualifiedCardinality`](../sig/RDF_VOCAB.md#val-owlmaxqualifiedcardinality) | `string` |
| val | [`owlMembers`](../sig/RDF_VOCAB.md#val-owlmembers) | `string` |
| val | [`owlNothing`](../sig/RDF_VOCAB.md#val-owlnothing) | `string` |
| val | [`owlOnClass`](../sig/RDF_VOCAB.md#val-owlonclass) | `string` |
| val | [`owlOnProperty`](../sig/RDF_VOCAB.md#val-owlonproperty) | `string` |
| val | [`owlPropertyChainAxiom`](../sig/RDF_VOCAB.md#val-owlpropertychainaxiom) | `string` |
| val | [`owlPropertyDisjointWith`](../sig/RDF_VOCAB.md#val-owlpropertydisjointwith) | `string` |
| val | [`owlSameAs`](../sig/RDF_VOCAB.md#val-owlsameas) | `string` |
| val | [`owlSomeValuesFrom`](../sig/RDF_VOCAB.md#val-owlsomevaluesfrom) | `string` |
| val | [`owlSymmetricProperty`](../sig/RDF_VOCAB.md#val-owlsymmetricproperty) | `string` |
| val | [`owlThing`](../sig/RDF_VOCAB.md#val-owlthing) | `string` |
| val | [`owlTransitiveProperty`](../sig/RDF_VOCAB.md#val-owltransitiveproperty) | `string` |
| val | [`owlUnionOf`](../sig/RDF_VOCAB.md#val-owlunionof) | `string` |
| val | [`rdf`](../sig/RDF_VOCAB.md#val-rdf) | `string -> string` |
| val | [`rdfAlt`](../sig/RDF_VOCAB.md#val-rdfalt) | `string` |
| val | [`rdfBag`](../sig/RDF_VOCAB.md#val-rdfbag) | `string` |
| val | [`rdfCompoundLiteral`](../sig/RDF_VOCAB.md#val-rdfcompoundliteral) | `string` |
| val | [`rdfDirLangString`](../sig/RDF_VOCAB.md#val-rdfdirlangstring) | `string` |
| val | [`rdfDirection`](../sig/RDF_VOCAB.md#val-rdfdirection) | `string` |
| val | [`rdfFirst`](../sig/RDF_VOCAB.md#val-rdffirst) | `string` |
| val | [`rdfHtml`](../sig/RDF_VOCAB.md#val-rdfhtml) | `string` |
| val | [`rdfJson`](../sig/RDF_VOCAB.md#val-rdfjson) | `string` |
| val | [`rdfLangString`](../sig/RDF_VOCAB.md#val-rdflangstring) | `string` |
| val | [`rdfLanguage`](../sig/RDF_VOCAB.md#val-rdflanguage) | `string` |
| val | [`rdfList`](../sig/RDF_VOCAB.md#val-rdflist) | `string` |
| val | [`rdfMember`](../sig/RDF_VOCAB.md#val-rdfmember) | `int -> string` |
| val | [`rdfNil`](../sig/RDF_VOCAB.md#val-rdfnil) | `string` |
| val | [`rdfObject`](../sig/RDF_VOCAB.md#val-rdfobject) | `string` |
| val | [`rdfPredicate`](../sig/RDF_VOCAB.md#val-rdfpredicate) | `string` |
| val | [`rdfProperty`](../sig/RDF_VOCAB.md#val-rdfproperty) | `string` |
| val | [`rdfProposition`](../sig/RDF_VOCAB.md#val-rdfproposition) | `string` |
| val | [`rdfReifies`](../sig/RDF_VOCAB.md#val-rdfreifies) | `string` |
| val | [`rdfRest`](../sig/RDF_VOCAB.md#val-rdfrest) | `string` |
| val | [`rdfSeq`](../sig/RDF_VOCAB.md#val-rdfseq) | `string` |
| val | [`rdfStatement`](../sig/RDF_VOCAB.md#val-rdfstatement) | `string` |
| val | [`rdfSubject`](../sig/RDF_VOCAB.md#val-rdfsubject) | `string` |
| val | [`rdfType`](../sig/RDF_VOCAB.md#val-rdftype) | `string` |
| val | [`rdfValue`](../sig/RDF_VOCAB.md#val-rdfvalue) | `string` |
| val | [`rdfXmlLiteral`](../sig/RDF_VOCAB.md#val-rdfxmlliteral) | `string` |
| val | [`rdfs`](../sig/RDF_VOCAB.md#val-rdfs) | `string -> string` |
| val | [`rdfsClass`](../sig/RDF_VOCAB.md#val-rdfsclass) | `string` |
| val | [`rdfsComment`](../sig/RDF_VOCAB.md#val-rdfscomment) | `string` |
| val | [`rdfsContainer`](../sig/RDF_VOCAB.md#val-rdfscontainer) | `string` |
| val | [`rdfsContainerMembershipProperty`](../sig/RDF_VOCAB.md#val-rdfscontainermembershipproperty) | `string` |
| val | [`rdfsDatatype`](../sig/RDF_VOCAB.md#val-rdfsdatatype) | `string` |
| val | [`rdfsDomain`](../sig/RDF_VOCAB.md#val-rdfsdomain) | `string` |
| val | [`rdfsLabel`](../sig/RDF_VOCAB.md#val-rdfslabel) | `string` |
| val | [`rdfsLiteral`](../sig/RDF_VOCAB.md#val-rdfsliteral) | `string` |
| val | [`rdfsMember`](../sig/RDF_VOCAB.md#val-rdfsmember) | `string` |
| val | [`rdfsRange`](../sig/RDF_VOCAB.md#val-rdfsrange) | `string` |
| val | [`rdfsResource`](../sig/RDF_VOCAB.md#val-rdfsresource) | `string` |
| val | [`rdfsSubClassOf`](../sig/RDF_VOCAB.md#val-rdfssubclassof) | `string` |
| val | [`rdfsSubPropertyOf`](../sig/RDF_VOCAB.md#val-rdfssubpropertyof) | `string` |
| val | [`sh`](../sig/RDF_VOCAB.md#val-sh) | `string -> string` |
| val | [`standardPrefixes`](../sig/RDF_VOCAB.md#val-standardprefixes) | `(string * string) list` |
| val | [`xsd`](../sig/RDF_VOCAB.md#val-xsd) | `string -> string` |
| val | [`xsdAnyUri`](../sig/RDF_VOCAB.md#val-xsdanyuri) | `string` |
| val | [`xsdBase64Binary`](../sig/RDF_VOCAB.md#val-xsdbase64binary) | `string` |
| val | [`xsdBoolean`](../sig/RDF_VOCAB.md#val-xsdboolean) | `string` |
| val | [`xsdDate`](../sig/RDF_VOCAB.md#val-xsddate) | `string` |
| val | [`xsdDateTime`](../sig/RDF_VOCAB.md#val-xsddatetime) | `string` |
| val | [`xsdDateTimeStamp`](../sig/RDF_VOCAB.md#val-xsddatetimestamp) | `string` |
| val | [`xsdDecimal`](../sig/RDF_VOCAB.md#val-xsddecimal) | `string` |
| val | [`xsdDouble`](../sig/RDF_VOCAB.md#val-xsddouble) | `string` |
| val | [`xsdDuration`](../sig/RDF_VOCAB.md#val-xsdduration) | `string` |
| val | [`xsdFloat`](../sig/RDF_VOCAB.md#val-xsdfloat) | `string` |
| val | [`xsdHexBinary`](../sig/RDF_VOCAB.md#val-xsdhexbinary) | `string` |
| val | [`xsdInteger`](../sig/RDF_VOCAB.md#val-xsdinteger) | `string` |
| val | [`xsdString`](../sig/RDF_VOCAB.md#val-xsdstring) | `string` |
| val | [`xsdTime`](../sig/RDF_VOCAB.md#val-xsdtime) | `string` |

---

<sub>Generated by runedoc from lib/rdf/rdf\_vocab.sml; do not edit.</sub>
