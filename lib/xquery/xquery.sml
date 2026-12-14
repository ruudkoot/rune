(* XQuery 3.1, XQueryX 3.1, XQuery Update Facility 3.0, and Full Text 3.0
   public facade (docs/plans/lib/xml-part2.md, M8-M9).

   Implements: XQUERY *)

structure XQuery :> XQUERY =
struct
  type config = XQueryEval.config
  type compiled_query = XQueryEval.compiled_query
  type pul = XQueryUpdate.pul
  type ft_linguistic = XQueryFullText.ft_linguistic
  type eval_result = XQueryEval.eval_result

  exception XQueryError = XQueryAst.XQueryError

  val defaultConfig = XQueryEval.defaultConfig
  val defaultLinguistic = XQueryFullText.defaultLinguistic

  fun withUpdate b (c : config) : config = {
    enableUpdate = b,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withFullText b (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = b,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withLinguistic ling (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = ling,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withSchema sch (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = SOME sch,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withModuleResolver f (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = SOME f,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withNamespace (p, u) (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = (p, u) :: #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = #defaultCollation c
  }

  fun withBaseUri u (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = SOME u,
    defaultCollation = #defaultCollation c
  }

  fun withDefaultCollation u (c : config) : config = {
    enableUpdate = #enableUpdate c,
    enableFullText = #enableFullText c,
    linguistic = #linguistic c,
    schema = #schema c,
    moduleResolver = #moduleResolver c,
    extraNamespaces = #extraNamespaces c,
    baseUri = #baseUri c,
    defaultCollation = SOME u
  }

  fun compile cfg src = XQueryEval.compile (cfg, src)
  fun compileXQueryX cfg doc = XQueryEval.compileXQueryX (cfg, doc)
  fun toXQueryX (cq : compiled_query) = XQueryX.toXQueryX (#module cq)
  fun toXQuerySurface (cq : compiled_query) = XQueryPrint.printModule (#module cq)
  fun serializationParams (cq : compiled_query) = #serialization cq
  fun evaluate dc cq = XQueryEval.evaluate dc cq
  fun applyUpdates schemaOpt p root = XQueryUpdate.applyUpdates schemaOpt p root
end
