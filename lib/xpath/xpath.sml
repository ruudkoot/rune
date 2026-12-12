(* Public XPath 3.1 API sealed over XPathRep and XPathEngine
   (docs/plans/lib/xml-part2.md, M6). *)

(* Implements: XPATH *)
structure XPath : XPATH =
struct
  type static_context = XPathRep.static_context
  type dynamic_context = XPathRep.dynamic_context
  type compiled_expr = XPathRep.compiled_expr

  type resource_resolver = XPathContext.resource_resolver
  type limits = XPathContext.limits

  exception XPathError = XPathAst.XPathError

  val errorQName = XPathAst.errorQName

  val defaultStatic = XPathRep.wrapStatic XPathContext.defaultStatic

  fun withNamespace kv sc =
    XPathRep.wrapStatic (XPathContext.withNamespace kv (XPathRep.unwrapStatic sc))

  fun withDefaultElementNs u sc =
    XPathRep.wrapStatic (XPathContext.withDefaultElementNs u (XPathRep.unwrapStatic sc))

  fun withDefaultFunctionNs u sc =
    XPathRep.wrapStatic (XPathContext.withDefaultFunctionNs u (XPathRep.unwrapStatic sc))

  fun withBaseUri u sc =
    XPathRep.wrapStatic (XPathContext.withBaseUri u (XPathRep.unwrapStatic sc))

  fun withDefaultCollation c sc =
    XPathRep.wrapStatic (XPathContext.withDefaultCollation c (XPathRep.unwrapStatic sc))

  fun withFullText b sc =
    XPathRep.wrapStatic (XPathContext.withFullText b (XPathRep.unwrapStatic sc))

  fun withStaticFunction (q, arity, f) sc =
    XPathRep.wrapStatic
      (XPathContext.withStaticFunction
        (q, arity, fn (d, args) => f (XPathRep.wrapDynamic d, args))
        (XPathRep.unwrapStatic sc))

  val defaultDynamic = XPathRep.wrapDynamic XPathContext.defaultDynamic

  fun withContextItem it dc =
    XPathRep.wrapDynamic (XPathContext.withContextItem it (XPathRep.unwrapDynamic dc))

  fun withContextPosition ps dc =
    XPathRep.wrapDynamic (XPathContext.withContextPosition ps (XPathRep.unwrapDynamic dc))

  fun withCurrentItem it dc =
    XPathRep.wrapDynamic (XPathContext.withCurrentItem it (XPathRep.unwrapDynamic dc))

  fun withCurrentDateTime dt dc =
    XPathRep.wrapDynamic (XPathContext.withCurrentDateTime dt (XPathRep.unwrapDynamic dc))

  fun withVariable kv dc =
    XPathRep.wrapDynamic (XPathContext.withVariable kv (XPathRep.unwrapDynamic dc))

  fun withResolver r dc =
    XPathRep.wrapDynamic (XPathContext.withResolver r (XPathRep.unwrapDynamic dc))

  fun withLimits l dc =
    XPathRep.wrapDynamic (XPathContext.withLimits l (XPathRep.unwrapDynamic dc))

  fun withStaticBaseUri u dc =
    XPathRep.wrapDynamic (XPathContext.withStaticBaseUri u (XPathRep.unwrapDynamic dc))

  fun withCollation kv dc =
    XPathRep.wrapDynamic (XPathContext.withCollation kv (XPathRep.unwrapDynamic dc))

  fun withCustomFunction (q, arity, f) dc =
    XPathRep.wrapDynamic
      (XPathContext.withCustomFunction
        (q, arity, fn (d, args) => f (XPathRep.wrapDynamic d, args))
        (XPathRep.unwrapDynamic dc))

  fun withTransformHook h dc =
    XPathRep.wrapDynamic (XPathContext.withTransformHook h (XPathRep.unwrapDynamic dc))

  fun withTypeCheckHook h dc =
    XPathRep.wrapDynamic (XPathContext.withTypeCheckHook h (XPathRep.unwrapDynamic dc))

  fun staticBaseUriOf dc = XPathContext.staticBaseUriOf (XPathRep.unwrapDynamic dc)
  fun contextItemOf dc = XPathContext.contextItemOf (XPathRep.unwrapDynamic dc)
  fun contextPositionOf dc = XPathContext.contextPositionOf (XPathRep.unwrapDynamic dc)
  fun currentItemOf dc = XPathContext.currentItemOf (XPathRep.unwrapDynamic dc)
  fun variableOf (dc, q) = XPathContext.variableOf (XPathRep.unwrapDynamic dc, q)
  fun resolverOf dc = XPathContext.resolverOf (XPathRep.unwrapDynamic dc)
  fun limitsOf dc = XPathContext.limitsOf (XPathRep.unwrapDynamic dc)

  fun compile sc src =
    XPathRep.wrapCompiled (XPathEngine.compile (XPathRep.unwrapStatic sc, src))

  fun evaluate dc comp =
    XPathEngine.evaluate (XPathRep.unwrapDynamic dc, XPathRep.unwrapCompiled comp)

  fun eval node src =
    let
      val comp = compile defaultStatic src
      val dc = withContextItem (Xdm.Node node) defaultDynamic
    in
      evaluate dc comp
    end

  fun evalBool node src =
    XPathCore.ebv (eval node src)

  fun evalString node src =
    XPathCore.stringValueOfSeq (eval node src)
end
