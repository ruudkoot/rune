(* W3C SHACL Core (W3C REC 2017) validator covering all target declarations,
   full SHACL property paths, all 32 core constraint components, cycle-safe
   shape recursion, and normative `sh:ValidationReport` RDF graph emission.

   Area: XML and Web

   See also: `RDF_TERM`, `RDF_GRAPH`, `RDF_REASON`, `XDM_ATOMIC` *)
signature RDF_SHACL =
sig
  (* SHACL validation result severity (`sh:Violation`, `sh:Warning`, `sh:Info`). *)
  datatype severity =
      Violation
    | Warning
    | Info

  (* A single `sh:ValidationResult` item. *)
  type validation_result = {
    focusNode : RdfTerm.term,
    resultPath : RdfTerm.term option,
    value : RdfTerm.term option,
    sourceShape : RdfTerm.term,
    sourceConstraintComponent : string,
    severity : severity,
    message : string
  }

  (* Complete SHACL validation report (`sh:conforms` and results). *)
  type validation_report = {
    conforms : bool,
    results : validation_result list
  }

  (* `validate {shapes, data, limits}` validates RDF data graph `data` against SHACL shapes graph `shapes`. *)
  val validate : {shapes : RdfGraph.graph, data : RdfGraph.graph, limits : RdfLimits.limits} -> validation_report

  (* `conforms {shapes, data, limits}` returns `#conforms (validate {shapes, data, limits})`. *)
  val conforms : {shapes : RdfGraph.graph, data : RdfGraph.graph, limits : RdfLimits.limits} -> bool

  (* `reportToGraph report` serializes `report` into a normative W3C `sh:ValidationReport` RDF graph. *)
  val reportToGraph : validation_report -> RdfGraph.graph
end
