(* Static and dynamic contexts, limits, resolvers and unexported opaque
   wrapper sharing XPath.dynamic_context with XPathEval
   (docs/plans/lib/xml-part2.md, M6). *)

structure XPathContext =
struct
  type resource_resolver = {
    loadDoc : Uri.t -> Xdm.node option,
    loadText : Uri.t * Encoding.scheme option -> string option,
    loadCollection : Uri.t option -> Xdm.seq option
  }

  type limits = {
    maxSteps : int option,
    maxCallDepth : int option,
    maxRegexSteps : int option
  }

  val denyResolver : resource_resolver = {
    loadDoc = fn _ => NONE,
    loadText = fn _ => NONE,
    loadCollection = fn _ => NONE
  }

  val defaultLimits : limits = {
    maxSteps = SOME 10000000,
    maxCallDepth = SOME 256,
    maxRegexSteps = SOME 1000000
  }

  val defaultNamespaces : (string * string) list = [
    ("xml", XPathAst.xmlNs),
    ("xs", XPathAst.xsNs),
    ("fn", XPathAst.fnNs),
    ("math", XPathAst.mathNs),
    ("map", XPathAst.mapNs),
    ("array", XPathAst.arrayNs),
    ("err", XPathAst.errNs),
    ("output", XPathAst.outputNs),
    ("local", XPathAst.localNs)
  ]

  datatype dyn = Dyn of {
    contextItem : Xdm.item option,
    contextPos : int,
    contextSize : int,
    currentItem : Xdm.item option,
    currentDateTime : XdmAtomic.date_time option,
    implicitTz : int,
    variables : (XmlName.qname * Xdm.seq) list,
    resolver : resource_resolver,
    limits : limits,
    staticBaseUri : Uri.t option,
    defaultCollation : string,
    collations : (string * (string * string -> order)) list,
    customFunctions : (XmlName.qname * int * (dyn * Xdm.seq list -> Xdm.seq)) list,
    transformHook : (Xdm.xdm_map -> Xdm.xdm_map) option,
    typeCheckHook : (XmlName.qname * XdmAtomic.atomic -> bool) option,
    namespaces : (string * string) list,
    defaultElementNs : string option,
    defaultFunctionNs : string,
    stepCounter : int ref option,
    callDepthRef : int ref option,
    callDepth : int
  }

  datatype stat = Stat of {
    namespaces : (string * string) list,
    defaultElementNs : string option,
    defaultFunctionNs : string,
    baseUri : Uri.t option,
    defaultCollation : string,
    fullText : bool,
    staticFunctions : (XmlName.qname * int * (dyn * Xdm.seq list -> Xdm.seq)) list
  }

  datatype compiled = Compiled of {
    expr : XPathAst.expr,
    namespaces : (string * string) list,
    defaultElementNs : string option,
    defaultFunctionNs : string,
    baseUri : Uri.t option,
    defaultCollation : string,
    staticFunctions : (XmlName.qname * int * (dyn * Xdm.seq list -> Xdm.seq)) list
  }

  val defaultStatic : stat = Stat {
    namespaces = defaultNamespaces,
    defaultElementNs = NONE,
    defaultFunctionNs = XPathAst.fnNs,
    baseUri = NONE,
    defaultCollation = XPathAst.collationCodepoint,
    fullText = false,
    staticFunctions = []
  }

  fun putAssoc (k, v, xs) =
    (k, v) :: List.filter (fn (k', _) => k' <> k) xs

  fun withNamespace (prefix, uri) (Stat s) =
    Stat {
      namespaces = putAssoc (prefix, uri, #namespaces s),
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = #baseUri s,
      defaultCollation = #defaultCollation s,
      fullText = #fullText s,
      staticFunctions = #staticFunctions s
    }

  fun withDefaultElementNs ns (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = ns,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = #baseUri s,
      defaultCollation = #defaultCollation s,
      fullText = #fullText s,
      staticFunctions = #staticFunctions s
    }

  fun withDefaultFunctionNs ns (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = ns,
      baseUri = #baseUri s,
      defaultCollation = #defaultCollation s,
      fullText = #fullText s,
      staticFunctions = #staticFunctions s
    }

  fun withBaseUri u (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = SOME u,
      defaultCollation = #defaultCollation s,
      fullText = #fullText s,
      staticFunctions = #staticFunctions s
    }

  fun withDefaultCollation c (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = #baseUri s,
      defaultCollation = c,
      fullText = #fullText s,
      staticFunctions = #staticFunctions s
    }

  fun withFullText b (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = #baseUri s,
      defaultCollation = #defaultCollation s,
      fullText = b,
      staticFunctions = #staticFunctions s
    }

  fun putFunc (q, arity, f, xs) =
    (q, arity, f) ::
      List.filter (fn (q', a', _) => not (a' = arity andalso XmlName.equalExpanded (q', q))) xs

  fun withStaticFunction (q, arity, f) (Stat s) =
    Stat {
      namespaces = #namespaces s,
      defaultElementNs = #defaultElementNs s,
      defaultFunctionNs = #defaultFunctionNs s,
      baseUri = #baseUri s,
      defaultCollation = #defaultCollation s,
      fullText = #fullText s,
      staticFunctions = putFunc (q, arity, f, #staticFunctions s)
    }

  fun lookupNs (Stat s, prefix) =
    case List.find (fn (p, _) => p = prefix) (#namespaces s) of
      SOME (_, u) => SOME u
    | NONE => NONE

  val defaultDynamic : dyn = Dyn {
    contextItem = NONE,
    contextPos = 1,
    contextSize = 1,
    currentItem = NONE,
    currentDateTime = NONE,
    implicitTz = 0,
    variables = [],
    resolver = denyResolver,
    limits = defaultLimits,
    staticBaseUri = NONE,
    defaultCollation = XPathAst.collationCodepoint,
    collations = [],
    customFunctions = [],
    transformHook = NONE,
    typeCheckHook = NONE,
    namespaces = defaultNamespaces,
    defaultElementNs = NONE,
    defaultFunctionNs = XPathAst.fnNs,
    stepCounter = NONE,
    callDepthRef = NONE,
    callDepth = 0
  }

  fun updDyn (Dyn d) f = Dyn (f d)

  fun withContextItem it (Dyn d) =
    Dyn {
      contextItem = SOME it,
      contextPos = 1,
      contextSize = 1,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withContextFocus (itOpt, pos, sz) (Dyn d) =
    Dyn {
      contextItem = itOpt,
      contextPos = pos,
      contextSize = sz,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withContextPosition (pos, sz) (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = pos,
      contextSize = sz,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withCurrentItem it (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = SOME it,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withCurrentDateTime dt (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = SOME dt,
      implicitTz = Option.getOpt (#tzMinutes dt, #implicitTz d),
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withVariable (q, v) (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = (q, v) :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) (#variables d),
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withResolver r (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = r,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withLimits l (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = l,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withStaticBaseUri u (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = SOME u,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withCollation (uri, cmp) (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = putAssoc (uri, cmp, #collations d),
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withCustomFunction (q, arity, f) (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = putFunc (q, arity, f, #customFunctions d),
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withTransformHook h (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = SOME h,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withTypeCheckHook h (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = SOME h,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = #callDepth d
    }

  fun withCallDepth depth (Dyn d) =
    Dyn {
      contextItem = #contextItem d,
      contextPos = #contextPos d,
      contextSize = #contextSize d,
      currentItem = #currentItem d,
      currentDateTime = #currentDateTime d,
      implicitTz = #implicitTz d,
      variables = #variables d,
      resolver = #resolver d,
      limits = #limits d,
      staticBaseUri = #staticBaseUri d,
      defaultCollation = #defaultCollation d,
      collations = #collations d,
      customFunctions = #customFunctions d,
      transformHook = #transformHook d,
      typeCheckHook = #typeCheckHook d,
      namespaces = #namespaces d,
      defaultElementNs = #defaultElementNs d,
      defaultFunctionNs = #defaultFunctionNs d,
      stepCounter = #stepCounter d,
      callDepthRef = #callDepthRef d,
      callDepth = depth
    }

  fun nowDateTime () : XdmAtomic.date_time =
    let
      val dt = Date.fromTimeUniv (Time.now ())
      val m =
        case Date.month dt of
          Date.Jan => 1 | Date.Feb => 2 | Date.Mar => 3 | Date.Apr => 4
        | Date.May => 5 | Date.Jun => 6 | Date.Jul => 7 | Date.Aug => 8
        | Date.Sep => 9 | Date.Oct => 10 | Date.Nov => 11 | Date.Dec => 12
    in
      {
        year = SOME (IntInf.fromInt (Date.year dt)),
        month = SOME m,
        day = SOME (Date.day dt),
        hour = SOME (Date.hour dt),
        minute = SOME (Date.minute dt),
        second = SOME (XdmDecimal.fromInt (Date.second dt)),
        tzMinutes = SOME 0
      }
    end

  fun prepareForEval (Dyn d, Compiled c) : dyn =
    let
      val mergedFuncs =
        List.foldl (fn ((q, a, f), acc) =>
          if List.exists (fn (q', a', _) => a' = a andalso XmlName.equalExpanded (q', q)) acc then acc
          else (q, a, f) :: acc)
          (#customFunctions d)
          (#staticFunctions c)
      val baseUri =
        case #staticBaseUri d of
          SOME u => SOME u
        | NONE => #baseUri c
      val curDt =
        case #currentDateTime d of
          SOME dt => dt
        | NONE => nowDateTime ()
      val curItem =
        case #currentItem d of
          SOME it => SOME it
        | NONE => #contextItem d
      val counter =
        case #stepCounter d of
          SOME r => SOME r
        | NONE => SOME (ref 0)
      val depthRef =
        case #callDepthRef d of
          SOME r => SOME r
        | NONE => SOME (ref (#callDepth d))
    in
      Dyn {
        contextItem = #contextItem d,
        contextPos = #contextPos d,
        contextSize = #contextSize d,
        currentItem = curItem,
        currentDateTime = SOME curDt,
        implicitTz = Option.getOpt (#tzMinutes curDt, #implicitTz d),
        variables = #variables d,
        resolver = #resolver d,
        limits = #limits d,
        staticBaseUri = baseUri,
        defaultCollation = #defaultCollation c,
        collations = #collations d,
        customFunctions = mergedFuncs,
        transformHook = #transformHook d,
        typeCheckHook = #typeCheckHook d,
        namespaces = #namespaces c,
        defaultElementNs = #defaultElementNs c,
        defaultFunctionNs = #defaultFunctionNs c,
        stepCounter = counter,
        callDepthRef = depthRef,
        callDepth = #callDepth d
      }
    end

  fun tickStep (Dyn d, spanOpt) : unit =
    case (#maxSteps (#limits d), #stepCounter d) of
      (SOME maxS, SOME r) =>
        let val cur = !r
        in
          if cur >= maxS then
            XPathAst.fail ("FOER0000", "XPath evaluation exceeded maxSteps limit (" ^ Int.toString maxS ^ ")", spanOpt)
          else r := cur + 1
        end
    | _ => ()

  fun tickWork (Dyn d, units : int, spanOpt) : unit =
    if units <= 0 then ()
    else
      case (#maxSteps (#limits d), #stepCounter d) of
        (SOME maxS, SOME r) =>
          let val cur = !r
          in
            if maxS <= 0 orelse cur >= maxS orelse units > maxS - cur then
              (r := maxS;
               XPathAst.fail ("FOER0000", "XPath evaluation exceeded maxSteps limit (" ^ Int.toString maxS ^ ")", spanOpt))
            else
              r := cur + units
          end
      | _ => ()

  fun tickWorkInf (Dyn d, units : IntInf.int, spanOpt) : unit =
    if IntInf.<= (units, IntInf.fromInt 0) then ()
    else
      case (#maxSteps (#limits d), #stepCounter d) of
        (SOME maxS, SOME r) =>
          let val cur = !r
          in
            if maxS <= 0 orelse cur >= maxS orelse IntInf.> (units, IntInf.fromInt (maxS - cur)) then
              (r := maxS;
               XPathAst.fail ("FOER0000", "XPath evaluation exceeded maxSteps limit (" ^ Int.toString maxS ^ ")", spanOpt))
            else
              r := cur + IntInf.toInt units
          end
      | _ => ()

  fun enterCall (Dyn d, spanOpt) : dyn =
    let val curD = #callDepth d
    in
      case #maxCallDepth (#limits d) of
        SOME maxD =>
          if curD >= maxD then
            XPathAst.fail ("FOER0000", "XPath evaluation exceeded maxCallDepth limit (" ^ Int.toString maxD ^ ")", spanOpt)
          else withCallDepth (curD + 1) (Dyn d)
      | NONE => withCallDepth (curD + 1) (Dyn d)
    end

  fun withCallDepthGuard (ctx as Dyn d, spanOpt, f : dyn -> 'a) : 'a =
    case #callDepthRef d of
      SOME r =>
        let
          val curD = !r
          val () =
            case #maxCallDepth (#limits d) of
              SOME maxD =>
                if curD >= maxD then
                  XPathAst.fail ("FOER0000", "XPath evaluation exceeded maxCallDepth limit (" ^ Int.toString maxD ^ ")", spanOpt)
                else ()
            | NONE => ()
          val nextDepth = curD + 1
          val () = r := nextDepth
          val res =
            (f (withCallDepth nextDepth ctx))
            handle ex => (r := curD; raise ex)
          val () = r := curD
        in
          res
        end
    | NONE =>
        let val c' = enterCall (ctx, spanOpt)
        in f c' end

  fun staticBaseUriOf (Dyn d) = #staticBaseUri d
  fun contextItemOf (Dyn d) = #contextItem d
  fun contextPositionOf (Dyn d) = (#contextPos d, #contextSize d)
  fun currentItemOf (Dyn d) = #currentItem d
  fun resolverOf (Dyn d) = #resolver d
  fun limitsOf (Dyn d) = #limits d

  fun variableOf (Dyn d, q) =
    case List.find (fn (q', _) => XmlName.equalExpanded (q', q)) (#variables d) of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun lookupCustomFunc (Dyn d, q, arity) =
    case List.find (fn (q', a', _) => a' = arity andalso XmlName.equalExpanded (q', q)) (#customFunctions d) of
      SOME (_, _, f) => SOME f
    | NONE => NONE

  fun lookupDynNs (Dyn d, prefix) =
    case List.find (fn (p, _) => p = prefix) (#namespaces d) of
      SOME (_, u) => SOME u
    | NONE => NONE
end

(* Unexported opaque wrapper keeping static_context, dynamic_context and
   compiled_expr abstract outside lib/xpath while sharing them with XPathEval. *)
structure XPathRep :>
sig
  type static_context
  type dynamic_context
  type compiled_expr
  val wrapStatic : XPathContext.stat -> static_context
  val unwrapStatic : static_context -> XPathContext.stat
  val wrapDynamic : XPathContext.dyn -> dynamic_context
  val unwrapDynamic : dynamic_context -> XPathContext.dyn
  val wrapCompiled : XPathContext.compiled -> compiled_expr
  val unwrapCompiled : compiled_expr -> XPathContext.compiled
end =
struct
  type static_context = XPathContext.stat
  type dynamic_context = XPathContext.dyn
  type compiled_expr = XPathContext.compiled
  fun wrapStatic x = x
  fun unwrapStatic x = x
  fun wrapDynamic x = x
  fun unwrapDynamic x = x
  fun wrapCompiled x = x
  fun unwrapCompiled x = x
end
