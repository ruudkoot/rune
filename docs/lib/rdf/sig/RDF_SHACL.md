# signature RDF_SHACL

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_SHACL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_shacl\_sig.sml](../../../../lib/rdf/rdf_shacl_sig.sml) |

## Synopsis

```sml
signature RDF_SHACL
structure RdfShacl :> RDF_SHACL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfShacl`](../str/RdfShacl.md) | W3C SHACL Core (W3C REC 2017) Validator (docs/plans/lib/rdf.md, M9). | [lib/rdf/rdf\_shacl.sml](../../../../lib/rdf/rdf_shacl.sml) |

W3C SHACL Core (W3C REC 2017) validator covering all target declarations,
full SHACL property paths, all 32 core constraint components, cycle-safe
shape recursion, and normative `sh:ValidationReport` RDF graph emission.

## Interface

<pre>
signature RDF_SHACL =
sig
  datatype <a href="#type-severity">severity</a> =
      <a href="#con-violation">Violation</a>
    | <a href="#con-warning">Warning</a>
    | <a href="#con-info">Info</a>
  type <a href="#type-validation_result">validation_result</a> = {
    <a href="#fld-validation_result.focusnode">focusNode</a> : RdfTerm.term,
    <a href="#fld-validation_result.resultpath">resultPath</a> : RdfTerm.term option,
    <a href="#fld-validation_result.value">value</a> : RdfTerm.term option,
    <a href="#fld-validation_result.sourceshape">sourceShape</a> : RdfTerm.term,
    <a href="#fld-validation_result.sourceconstraintcomponent">sourceConstraintComponent</a> : string,
    <a href="#fld-validation_result.severity">severity</a> : severity,
    <a href="#fld-validation_result.message">message</a> : string
  }
  type <a href="#type-validation_report">validation_report</a> = {
    <a href="#fld-validation_report.conforms">conforms</a> : bool,
    <a href="#fld-validation_report.results">results</a> : validation_result list
  }
  val <a href="#val-validate">validate</a> : {<a href="#fld-validate.shapes">shapes</a> : RdfGraph.graph, <a href="#fld-validate.data">data</a> : RdfGraph.graph, <a href="#fld-validate.limits">limits</a> : RdfLimits.limits} -&gt; validation_report
  val <a href="#val-conforms">conforms</a> : {<a href="#fld-conforms.shapes">shapes</a> : RdfGraph.graph, <a href="#fld-conforms.data">data</a> : RdfGraph.graph, <a href="#fld-conforms.limits">limits</a> : RdfLimits.limits} -&gt; bool
  val <a href="#val-reporttograph">reportToGraph</a> : validation_report -&gt; RdfGraph.graph
end
</pre>

### <a name="type-severity"></a>`severity`

```sml
datatype severity =
    Violation
  | Warning
  | Info
```

SHACL validation result severity (`sh:Violation`, `sh:Warning`, `sh:Info`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-violation"></a>`Violation` |  |  |
| <a name="con-warning"></a>`Warning` |  |  |
| <a name="con-info"></a>`Info` |  |  |

### <a name="type-validation_result"></a>`validation_result`

```sml
type validation_result = {
  focusNode : RdfTerm.term,
  resultPath : RdfTerm.term option,
  value : RdfTerm.term option,
  sourceShape : RdfTerm.term,
  sourceConstraintComponent : string,
  severity : severity,
  message : string
}
```

A single `sh:ValidationResult` item.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_result.focusnode"></a>`focusNode` | `RdfTerm.term` |  |
| <a name="fld-validation_result.resultpath"></a>`resultPath` | `RdfTerm.term option` |  |
| <a name="fld-validation_result.value"></a>`value` | `RdfTerm.term option` |  |
| <a name="fld-validation_result.sourceshape"></a>`sourceShape` | `RdfTerm.term` |  |
| <a name="fld-validation_result.sourceconstraintcomponent"></a>`sourceConstraintComponent` | `string` |  |
| <a name="fld-validation_result.severity"></a>`severity` | `severity` |  |
| <a name="fld-validation_result.message"></a>`message` | `string` |  |

### <a name="type-validation_report"></a>`validation_report`

```sml
type validation_report = {
  conforms : bool,
  results : validation_result list
}
```

Complete SHACL validation report (`sh:conforms` and results).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_report.conforms"></a>`conforms` | `bool` |  |
| <a name="fld-validation_report.results"></a>`results` | `validation_result list` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : {shapes : RdfGraph.graph, data : RdfGraph.graph, limits : RdfLimits.limits} -> validation_report
```

`validate {shapes, data, limits}` validates RDF data graph `data` against SHACL shapes graph `shapes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validate.shapes"></a>`shapes` | `RdfGraph.graph` |  |
| <a name="fld-validate.data"></a>`data` | `RdfGraph.graph` |  |
| <a name="fld-validate.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-conforms"></a>`conforms`

```sml
val conforms : {shapes : RdfGraph.graph, data : RdfGraph.graph, limits : RdfLimits.limits} -> bool
```

`conforms {shapes, data, limits}` returns `#conforms (validate {shapes, data, limits})`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conforms.shapes"></a>`shapes` | `RdfGraph.graph` |  |
| <a name="fld-conforms.data"></a>`data` | `RdfGraph.graph` |  |
| <a name="fld-conforms.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="val-reporttograph"></a>`reportToGraph`

```sml
val reportToGraph : validation_report -> RdfGraph.graph
```

`reportToGraph report` serializes `report` into a normative W3C `sh:ValidationReport` RDF graph.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), [`RDF_REASON`](../sig/RDF_REASON.md), `XDM_ATOMIC`

---

<sub>Generated by runedoc from lib/rdf/rdf\_shacl\_sig.sml; do not edit.</sub>
