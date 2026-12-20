(* Resource limits and DoS caps for lib/rdf (docs/plans/lib/rdf.md, M2).

   Implements: RDF_LIMITS *)
structure RdfLimits :> RDF_LIMITS =
struct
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

  val defaults : limits = {
    maxTriples = 500000,
    maxInputBytes = 33554432,
    maxNestingDepth = 128,
    maxLiteralBytes = 4194304,
    maxIriBytes = 8192,
    maxBlankNodes = 250000,
    maxCanonWork = 100000,
    maxJsonLdContextDepth = 32,
    maxReasonIterations = 256,
    maxInferredTriples = 200000,
    maxSparqlSteps = 2000000,
    maxSparqlResultRows = 100000,
    maxShaclDepth = 64
  }

  val strict : limits = {
    maxTriples = 10000,
    maxInputBytes = 1048576,
    maxNestingDepth = 32,
    maxLiteralBytes = 65536,
    maxIriBytes = 2048,
    maxBlankNodes = 4096,
    maxCanonWork = 4096,
    maxJsonLdContextDepth = 8,
    maxReasonIterations = 32,
    maxInferredTriples = 4096,
    maxSparqlSteps = 50000,
    maxSparqlResultRows = 4096,
    maxShaclDepth = 16
  }

  val generous : limits = {
    maxTriples = 10000000,
    maxInputBytes = 268435456,
    maxNestingDepth = 512,
    maxLiteralBytes = 67108864,
    maxIriBytes = 32768,
    maxBlankNodes = 5000000,
    maxCanonWork = 2000000,
    maxJsonLdContextDepth = 64,
    maxReasonIterations = 2048,
    maxInferredTriples = 5000000,
    maxSparqlSteps = 50000000,
    maxSparqlResultRows = 1000000,
    maxShaclDepth = 256
  }
  val defaultLimits = defaults
  val strictLimits = strict

  val unlimited : limits = {
    maxTriples = 500000000,
    maxInputBytes = 500000000,
    maxNestingDepth = 1000000,
    maxLiteralBytes = 500000000,
    maxIriBytes = 1000000,
    maxBlankNodes = 500000000,
    maxCanonWork = 500000000,
    maxJsonLdContextDepth = 1000000,
    maxReasonIterations = 1000000,
    maxInferredTriples = 500000000,
    maxSparqlSteps = 500000000,
    maxSparqlResultRows = 500000000,
    maxShaclDepth = 1000000
  }
end
