(* Explicit adversarial DoS and memory bounds for RDF parsers, canonicalizers,
   query engines, reasoners, and SHACL validators.

   Area: XML and Web

   See also: `RDF_ERROR` *)
signature RDF_LIMITS =
sig
  (* Resource caps enforced across all `lib/rdf` operations. *)
  type limits = {
    maxTriples : int,
    maxInputBytes : int,
    maxNestingDepth : int,
    maxLiteralBytes : int,
    maxIriBytes : int,
    maxBlankNodes : int,
    maxCanonWork : int,
    maxJsonLdContextDepth : int,
    maxReasonIterations : int,
    maxInferredTriples : int,
    maxSparqlSteps : int,
    maxSparqlResultRows : int,
    maxShaclDepth : int
  }

  (* Production defaults safe for untrusted inputs while allowing large graphs.

     Example: `#maxNestingDepth RdfLimits.defaultLimits >= 128` *)
  val defaultLimits : limits

  (* Alias for `defaultLimits`. *)
  val defaults : limits

  (* Tighter limits intended for adversarial bomb testing and untrusted endpoints.

     Example: `#maxCanonWork RdfLimits.strictLimits < #maxCanonWork RdfLimits.defaultLimits` *)
  val strictLimits : limits

  (* Alias for `strictLimits`. *)
  val strict : limits

  (* Unbounded-style high-ceiling limits for trusted inputs. *)
  val unlimited : limits

  (* High-ceiling limits for trusted bulk-processing pipelines. *)
  val generous : limits
end
