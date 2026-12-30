(* MathmlContent: OpenMath 2.0 CD registry, cycle-safe <share> expansion,
   MathML 3.0 section 4.6 Pragmatic <-> Strict rewrites, W3C ctop Content ->
   Presentation renderer, and Presentation -> Content lifter
   (docs/plans/lib/mathml.md, M4).

   Implements: MATHML_CONTENT *)
structure MathmlContent :> MATHML_CONTENT =
struct
  structure T = MathmlTypes
  structure B = MathmlBuild

  val openMathTable : (string * string * string) list = [
    (* arith1 & integer1 & rounding1 *)
    ("plus", "arith1", "plus"), ("minus", "arith1", "minus"), ("times", "arith1", "times"),
    ("divide", "arith1", "divide"), ("power", "arith1", "power"), ("root", "arith1", "root"),
    ("abs", "arith1", "abs"), ("gcd", "arith1", "gcd"), ("lcm", "arith1", "lcm"),
    ("sum", "arith1", "sum"), ("product", "arith1", "product"),
    ("quotient", "integer1", "quotient"), ("rem", "integer1", "remainder"),
    ("factorial", "integer1", "factorial"), ("factorof", "integer1", "factorof"),
    ("floor", "rounding1", "floor"), ("ceiling", "rounding1", "ceiling"),
    ("max", "minmax1", "max"), ("min", "minmax1", "min"),
    (* complex1 *)
    ("conjugate", "complex1", "conjugate"), ("arg", "complex1", "argument"),
    ("real", "complex1", "real"), ("imaginary", "complex1", "imaginary"),
    (* logic1 & quant1 & relation1 *)
    ("and", "logic1", "and"), ("or", "logic1", "or"), ("xor", "logic1", "xor"),
    ("not", "logic1", "not"), ("implies", "logic1", "implies"), ("equivalent", "logic1", "equivalent"),
    ("true", "logic1", "true"), ("false", "logic1", "false"),
    ("forall", "quant1", "forall"), ("exists", "quant1", "exists"),
    ("eq", "relation1", "eq"), ("neq", "relation1", "neq"), ("gt", "relation1", "gt"),
    ("lt", "relation1", "lt"), ("geq", "relation1", "geq"), ("leq", "relation1", "leq"),
    ("approx", "relation1", "approx"),
    (* transc1 *)
    ("sin", "transc1", "sin"), ("cos", "transc1", "cos"), ("tan", "transc1", "tan"),
    ("sec", "transc1", "sec"), ("csc", "transc1", "csc"), ("cot", "transc1", "cot"),
    ("sinh", "transc1", "sinh"), ("cosh", "transc1", "cosh"), ("tanh", "transc1", "tanh"),
    ("sech", "transc1", "sech"), ("csch", "transc1", "csch"), ("coth", "transc1", "coth"),
    ("arcsin", "transc1", "arcsin"), ("arccos", "transc1", "arccos"), ("arctan", "transc1", "arctan"),
    ("arccosh", "transc1", "arccosh"), ("arccot", "transc1", "arccot"), ("arccoth", "transc1", "arccoth"),
    ("arccsc", "transc1", "arccsc"), ("arccsch", "transc1", "arccsch"), ("arcsec", "transc1", "arcsec"),
    ("arcsech", "transc1", "arcsech"), ("arcsinh", "transc1", "arcsinh"), ("arctanh", "transc1", "arctanh"),
    ("exp", "transc1", "exp"), ("ln", "transc1", "ln"), ("log", "transc1", "log"),
    (* calculus1, veccalc1, limit1 *)
    ("int", "calculus1", "int"), ("diff", "calculus1", "diff"), ("partialdiff", "calculus1", "partialdiff"),
    ("divergence", "veccalc1", "divergence"), ("grad", "veccalc1", "grad"),
    ("curl", "veccalc1", "curl"), ("laplacian", "veccalc1", "Laplacian"),
    ("limit", "limit1", "limit"), ("tendsto", "limit1", "tendsto"),
    (* set1, list1, interval1, fns1 *)
    ("union", "set1", "union"), ("intersect", "set1", "intersect"), ("in", "set1", "in"),
    ("notin", "set1", "notin"), ("subset", "set1", "subset"), ("prsubset", "set1", "prsubset"),
    ("notsubset", "set1", "notsubset"), ("notprsubset", "set1", "notprsubset"),
    ("setdiff", "set1", "setdiff"), ("card", "set1", "size"), ("cartesianproduct", "set1", "cartesian_product"),
    ("emptyset", "set1", "emptyset"),
    ("compose", "fns1", "left_compose"), ("ident", "fns1", "identity"),
    ("domain", "fns1", "domain"), ("codomain", "fns1", "range"), ("image", "fns1", "image"), ("inverse", "fns1", "inverse"),
    (* linalg1..3 & s_data1 *)
    ("determinant", "linalg1", "determinant"), ("transpose", "linalg1", "transpose"),
    ("selector", "linalg1", "vector_selector"), ("vectorproduct", "linalg1", "vectorproduct"),
    ("scalarproduct", "linalg1", "scalarproduct"), ("outerproduct", "linalg1", "outerproduct"),
    ("mean", "s_data1", "mean"), ("sdev", "s_data1", "sdev"), ("variance", "s_data1", "variance"),
    ("median", "s_data1", "median"), ("mode", "s_data1", "mode"), ("moment", "s_data1", "moment"),
    (* nums1 & setname1 *)
    ("integers", "setname1", "Z"), ("reals", "setname1", "R"), ("rationals", "setname1", "Q"),
    ("naturalnumbers", "setname1", "N"), ("complexes", "setname1", "C"), ("primes", "setname1", "P"),
    ("exponentiale", "nums1", "e"), ("imaginaryi", "nums1", "i"), ("notanumber", "nums1", "NaN"),
    ("pi", "nums1", "pi"), ("eulergamma", "nums1", "gamma"), ("infinity", "nums1", "infinity")
  ]

  fun openMathSymbol (name : string) : (string * string) option =
    Option.map (fn (_, cd, sym) => (cd, sym)) (List.find (fn (p, _, _) => p = name) openMathTable)

  fun pragmaticName (cd : string, sym : string) : string option =
    Option.map (fn (p, _, _) => p) (List.find (fn (_, c, s) => c = cd andalso s = sym) openMathTable)

  (* ---- Cycle-Safe <share> Expansion (Billion-Laughs DAG Bomb Defense!) ---- *)

  fun indexDocIds (maxD : int, doc : T.document) : T.node StringMap.map =
    let
      fun addNode (d : int, n : T.node, m : T.node StringMap.map) : T.node StringMap.map =
        if d > maxD then m
        else
          let
            val m1 =
              case #id (T.attrsOf n) of
                SOME id => StringMap.insertIfAbsent (m, id, n)
              | NONE => m
            fun foldNodes (xs, acc) = List.foldl (fn (x, a) => addNode (d + 1, x, a)) acc xs
            fun addBvar (T.Bvar {var, degree, ...}, acc) =
              let val a1 = addNode (d + 1, var, acc)
              in case degree of SOME dg => addNode (d + 1, dg, a1) | NONE => a1 end
            fun addQual (q, acc) =
              case q of
                T.QualBvar bv => addBvar (bv, acc)
              | T.QualLowlimit x => addNode (d + 1, x, acc)
              | T.QualUplimit x => addNode (d + 1, x, acc)
              | T.QualDegree x => addNode (d + 1, x, acc)
              | T.QualLogbase x => addNode (d + 1, x, acc)
              | T.QualCondition x => addNode (d + 1, x, acc)
              | T.QualDomainOfApp x => addNode (d + 1, x, acc)
              | T.QualMomentAbout x => addNode (d + 1, x, acc)
              | T.QualInterval (a, b) => addNode (d + 1, b, addNode (d + 1, a, acc))
          in
            case n of
              T.Mrow {children, ...} => foldNodes (children, m1)
            | T.Mfrac {num, den, ...} => foldNodes ([num, den], m1)
            | T.Msqrt {children, ...} => foldNodes (children, m1)
            | T.Mroot {base, index, ...} => foldNodes ([base, index], m1)
            | T.Mstyle {children, ...} => foldNodes (children, m1)
            | T.Merror {children, ...} => foldNodes (children, m1)
            | T.Mpadded {children, ...} => foldNodes (children, m1)
            | T.Mphantom {children, ...} => foldNodes (children, m1)
            | T.Mfenced {children, ...} => foldNodes (children, m1)
            | T.Menclose {children, ...} => foldNodes (children, m1)
            | T.Msub {base, sub, ...} => foldNodes ([base, sub], m1)
            | T.Msup {base, sup, ...} => foldNodes ([base, sup], m1)
            | T.Msubsup {base, sub, sup, ...} => foldNodes ([base, sub, sup], m1)
            | T.Munder {base, under, ...} => foldNodes ([base, under], m1)
            | T.Mover {base, over, ...} => foldNodes ([base, over], m1)
            | T.Munderover {base, under, over, ...} => foldNodes ([base, under, over], m1)
            | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
                let
                  fun foldPairs (ps, acc) =
                    List.foldl (fn ((a, b), acc0) =>
                      let val acc1 = case a of SOME x => addNode (d + 1, x, acc0) | NONE => acc0
                      in case b of SOME y => addNode (d + 1, y, acc1) | NONE => acc1 end) acc ps
                in foldPairs (preScripts, foldPairs (postScripts, addNode (d + 1, base, m1))) end
            | T.Mtable {rows, ...} =>
                List.foldl (fn (r, acc) =>
                  let
                    fun addCell (T.Mtd {children, ...}, a) = foldNodes (children, a)
                  in
                    case r of
                      T.Mtr {cells, ...} => List.foldl addCell acc cells
                    | T.Mlabeledtr {label, cells, ...} => List.foldl addCell (addCell (label, acc)) cells
                  end) m1 rows
            | T.Mstack {children, ...} => foldNodes (children, m1)
            | T.Mlongdiv {divisor, result, stackRows, ...} => foldNodes (divisor :: result :: stackRows, m1)
            | T.Msgroup {children, ...} => foldNodes (children, m1)
            | T.Msrow {children, ...} => foldNodes (children, m1)
            | T.Mscarries {children, ...} => foldNodes (children, m1)
            | T.Mscarry {children, ...} => foldNodes (children, m1)
            | T.Maction {children, ...} => foldNodes (children, m1)
            | T.Capply {operator = f, qualifiers, args, ...} =>
                foldNodes (args, List.foldl addQual (addNode (d + 1, f, m1)) qualifiers)
            | T.Cbind {operator = f, bvars, qualifiers, body, ...} =>
                addNode (d + 1, body, List.foldl addQual (List.foldl addBvar (addNode (d + 1, f, m1)) bvars) qualifiers)
            | T.Cerror {operator = f, args, ...} => foldNodes (f :: args, m1)
            | T.Ccontainer {qualifiers, items, ...} =>
                foldNodes (items, List.foldl addQual m1 qualifiers)
            | T.Semantics {body, ...} => addNode (d + 1, body, m1)
            | _ => m1
          end
    in List.foldl (fn (n, m) => addNode (0, n, m)) StringMap.empty (#body doc) end

  fun expandShares (lim : MathmlLimits.limits) (doc : T.document) : T.document =
    let
      val idIndex = indexDocIds (#maxDepth lim, doc)
      val expansions = ref 0
      val nodesVisited = ref 0
      fun tickNode () =
        (nodesVisited := !nodesVisited + 1;
         if !nodesVisited > #maxNodes lim then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-SHARE-NODES", "<share> expansion exceeds maxNodes")
         else ())
      fun expandNode (depth : int, activeIds : string list, n : T.node) : T.node =
        if depth > #maxDepth lim then
          MathmlError.fail (MathmlError.LimitExceeded, "MML-SHARE-DEPTH", "depth exceeded while expanding <share>")
        else
          let
            val () = tickNode ()
            val ids' =
              case #id (T.attrsOf n) of
                SOME nid => if List.exists (fn a => a = nid) activeIds then activeIds else nid :: activeIds
              | NONE => activeIds
          in
            case n of
              T.Cshare {href, ...} =>
                let
                  val id = if String.isPrefix "#" href then String.extract (href, 1, NONE) else href
                in
                  if List.exists (fn a => a = id) ids' then
                    MathmlError.fail (MathmlError.ShareCycle, "MML-SHARE-CYCLE", "cyclic <share> reference to #" ^ id)
                  else if !expansions >= #maxShareExpansions lim then
                    MathmlError.fail (MathmlError.LimitExceeded, "MML-SHARE-LIMIT", "<share> expansions exceed maxShareExpansions")
                  else
                    case StringMap.find (idIndex, id) of
                      NONE => MathmlError.fail (MathmlError.ContentError, "MML-SHARE-MISSING", "unresolved <share> target #" ^ id)
                    | SOME target =>
                        (expansions := !expansions + 1;
                         expandNode (depth + 1, id :: ids', target))
                end
            | T.Capply {attrs, operator = f, qualifiers, args} =>
                T.Capply {
                  attrs = attrs,
                  operator = expandNode (depth + 1, ids', f),
                  qualifiers = List.map (expandQual (depth + 1, ids')) qualifiers,
                  args = List.map (fn a => expandNode (depth + 1, ids', a)) args
                }
            | T.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
                T.Cbind {
                  attrs = attrs,
                  operator = expandNode (depth + 1, ids', f),
                  bvars = List.map (expandBvar (depth + 1, ids')) bvars,
                  qualifiers = List.map (expandQual (depth + 1, ids')) qualifiers,
                  body = expandNode (depth + 1, ids', body)
                }
            | T.Cerror {attrs, operator = f, args} =>
                T.Cerror {
                  attrs = attrs,
                  operator = expandNode (depth + 1, ids', f),
                  args = List.map (fn a => expandNode (depth + 1, ids', a)) args
                }
            | T.Ccontainer {attrs, kind, qualifiers, items} =>
                T.Ccontainer {
                  attrs = attrs, kind = kind,
                  qualifiers = List.map (expandQual (depth + 1, ids')) qualifiers,
                  items = List.map (fn a => expandNode (depth + 1, ids', a)) items
                }
            | T.Semantics {attrs, body, annotations} =>
                T.Semantics {attrs = attrs, body = expandNode (depth + 1, ids', body), annotations = annotations}
            | other => other
          end
      and expandBvar (d, ids) (T.Bvar {attrs, var, degree}) =
            T.Bvar {attrs = attrs, var = expandNode (d, ids, var), degree = Option.map (fn x => expandNode (d, ids, x)) degree}
      and expandQual (d, ids) q =
            case q of
              T.QualBvar bv => T.QualBvar (expandBvar (d, ids) bv)
            | T.QualLowlimit x => T.QualLowlimit (expandNode (d, ids, x))
            | T.QualUplimit x => T.QualUplimit (expandNode (d, ids, x))
            | T.QualDegree x => T.QualDegree (expandNode (d, ids, x))
            | T.QualLogbase x => T.QualLogbase (expandNode (d, ids, x))
            | T.QualCondition x => T.QualCondition (expandNode (d, ids, x))
            | T.QualDomainOfApp x => T.QualDomainOfApp (expandNode (d, ids, x))
            | T.QualMomentAbout x => T.QualMomentAbout (expandNode (d, ids, x))
            | T.QualInterval (a, b) => T.QualInterval (expandNode (d, ids, a), expandNode (d, ids, b))
    in
      {
        display = #display doc, dir = #dir doc, maxwidth = #maxwidth doc,
        overflow = #overflow doc, alttext = #alttext doc, altimg = #altimg doc,
        cdgroup = #cdgroup doc, attrs = #attrs doc,
        body = List.map (fn n => expandNode (0, [], n)) (#body doc),
        xmlDoc = #xmlDoc doc
      }
    end

  (* ---- MathML 3.0 section 4.6 Pragmatic -> Strict Rewrite ---- *)

  fun csym (cd, nm) = T.Csymbol {attrs = T.emptyAttrs, cd = SOME cd, name = nm}

  fun toStrict (lim : MathmlLimits.limits) (root : T.node) : T.node =
    let
      fun rw (d, n) =
        if d > #maxDepth lim then MathmlError.fail (MathmlError.LimitExceeded, "MML-STRICT-DEPTH", "depth exceeded in toStrict")
        else
          case n of
            T.Cbuiltin {attrs, name} =>
              (case openMathSymbol name of
                 SOME (cd, sym) => T.Csymbol {attrs = attrs, cd = SOME cd, name = sym}
               | NONE => T.Csymbol {attrs = attrs, cd = SOME "mathml", name = name})
          | T.Cn {attrs, cnType = T.CnRational, parts = [p, q], ...} =>
              T.Capply {attrs = attrs, operator = csym ("nums1", "rational"), qualifiers = [],
                        args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = NONE, parts = [p]},
                                T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = NONE, parts = [q]}]}
          | T.Cn {attrs, cnType = T.CnComplexCartesian, parts = [a, b], ...} =>
              T.Capply {attrs = attrs, operator = csym ("complex1", "complex_cartesian"), qualifiers = [],
                        args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [a]},
                                T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [b]}]}
          | T.Cn {attrs, cnType = T.CnComplexPolar, parts = [r, th], ...} =>
              T.Capply {attrs = attrs, operator = csym ("complex1", "complex_polar"), qualifiers = [],
                        args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [r]},
                                T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [th]}]}
          | T.Cn {attrs, cnType = T.CnENotation, parts = [m, e], ...} =>
              T.Capply {attrs = attrs, operator = csym ("arith1", "times"), qualifiers = [],
                        args = [T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [m]},
                                T.Capply {attrs = T.emptyAttrs, operator = csym ("arith1", "power"), qualifiers = [],
                                          args = [B.cnInt (IntInf.fromInt 10),
                                                  T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = NONE, parts = [e]}]}]}
          | T.Cn {attrs, cnType = T.CnConstant, parts = [c], ...} =>
              if c = "\207\128" orelse c = "&pi;" then csym ("nums1", "pi")
              else if c = "\226\133\135" orelse c = "e" then csym ("nums1", "e")
              else if c = "\226\133\136" orelse c = "i" then csym ("nums1", "i")
              else if c = "\226\136\158" orelse c = "&infin;" then csym ("nums1", "infinity")
              else if c = "\206\179" orelse c = "&gamma;" then csym ("nums1", "gamma")
              else if c = "true" then csym ("logic1", "true")
              else if c = "false" then csym ("logic1", "false")
              else if c = "NaN" then csym ("nums1", "NaN")
              else T.Cn {attrs = attrs, cnType = T.CnConstant, base = NONE, parts = [c]}
          | T.Capply {attrs, operator = opNode, qualifiers, args} =>
              let
                val sArgs = List.map (fn a => rw (d + 1, a)) args
                val bvs = List.mapPartial (fn T.QualBvar (T.Bvar {attrs = ba, var, degree}) =>
                                             SOME (T.Bvar {attrs = ba, var = rw (d + 1, var), degree = Option.map (fn x => rw (d + 1, x)) degree})
                                           | _ => NONE) qualifiers
                val loOpt = List.find (fn T.QualLowlimit _ => true | _ => false) qualifiers
                val hiOpt = List.find (fn T.QualUplimit _ => true | _ => false) qualifiers
                val degOpt = List.find (fn T.QualDegree _ => true | _ => false) qualifiers
                val lbOpt = List.find (fn T.QualLogbase _ => true | _ => false) qualifiers
                val domOpt = List.find (fn T.QualDomainOfApp _ => true | _ => false) qualifiers
                val condOpt = List.find (fn T.QualCondition _ => true | _ => false) qualifiers
                val opName = case opNode of T.Cbuiltin {name, ...} => SOME name | T.Csymbol {name, ...} => SOME name | _ => NONE
              in
                case (opName, sArgs) of
                  (SOME "minus", [x]) =>
                    T.Capply {attrs = attrs, operator = csym ("arith1", "unary_minus"), qualifiers = [], args = [x]}
                | (SOME "root", [x]) =>
                    let val deg = case degOpt of SOME (T.QualDegree dg) => rw (d + 1, dg) | _ => B.cnInt (IntInf.fromInt 2)
                    in T.Capply {attrs = attrs, operator = csym ("arith1", "root"), qualifiers = [], args = [x, deg]} end
                | (SOME "log", [x]) =>
                    let val base = case lbOpt of SOME (T.QualLogbase b) => rw (d + 1, b) | _ => B.cnInt (IntInf.fromInt 10)
                    in T.Capply {attrs = attrs, operator = csym ("transc1", "log"), qualifiers = [], args = [base, x]} end
                | (SOME "int", [body]) =>
                    let
                      val fnObj =
                        if null bvs then body
                        else T.Cbind {attrs = T.emptyAttrs, operator = csym ("fns1", "lambda"), bvars = bvs, qualifiers = [], body = body}
                    in
                      case (loOpt, hiOpt) of
                        (SOME (T.QualLowlimit lo), SOME (T.QualUplimit hi)) =>
                          T.Capply {attrs = attrs, operator = csym ("calculus1", "defint"), qualifiers = [],
                                    args = [T.Capply {attrs = T.emptyAttrs, operator = csym ("interval1", "interval"), qualifiers = [],
                                                      args = [rw (d + 1, lo), rw (d + 1, hi)]}, fnObj]}
                      | _ => T.Capply {attrs = attrs, operator = csym ("calculus1", "int"), qualifiers = [], args = [fnObj]}
                    end
                | (SOME "sum", [body]) =>
                    let
                      val fnObj = if null bvs then body
                                  else T.Cbind {attrs = T.emptyAttrs, operator = csym ("fns1", "lambda"), bvars = bvs, qualifiers = [], body = body}
                      val dom =
                        case (loOpt, hiOpt, domOpt) of
                          (SOME (T.QualLowlimit lo), SOME (T.QualUplimit hi), _) =>
                            T.Capply {attrs = T.emptyAttrs, operator = csym ("interval1", "integer_interval"), qualifiers = [],
                                      args = [rw (d + 1, lo), rw (d + 1, hi)]}
                        | (_, _, SOME (T.QualDomainOfApp dm)) => rw (d + 1, dm)
                        | _ => csym ("setname1", "Z")
                    in T.Capply {attrs = attrs, operator = csym ("arith1", "sum"), qualifiers = [], args = [dom, fnObj]} end
                | (SOME "product", [body]) =>
                    let
                      val fnObj = if null bvs then body
                                  else T.Cbind {attrs = T.emptyAttrs, operator = csym ("fns1", "lambda"), bvars = bvs, qualifiers = [], body = body}
                      val dom =
                        case (loOpt, hiOpt, domOpt) of
                          (SOME (T.QualLowlimit lo), SOME (T.QualUplimit hi), _) =>
                            T.Capply {attrs = T.emptyAttrs, operator = csym ("interval1", "integer_interval"), qualifiers = [],
                                      args = [rw (d + 1, lo), rw (d + 1, hi)]}
                        | (_, _, SOME (T.QualDomainOfApp dm)) => rw (d + 1, dm)
                        | _ => csym ("setname1", "Z")
                    in T.Capply {attrs = attrs, operator = csym ("arith1", "product"), qualifiers = [], args = [dom, fnObj]} end
                | (SOME "forall", [body]) =>
                    if null bvs then T.Capply {attrs = attrs, operator = csym ("quant1", "forall"), qualifiers = [], args = [body]}
                    else
                      let val b2 = case condOpt of SOME (T.QualCondition c) => B.capply (csym ("logic1", "implies"), [rw (d + 1, c), body]) | _ => body
                      in T.Cbind {attrs = attrs, operator = csym ("quant1", "forall"), bvars = bvs, qualifiers = [], body = b2} end
                | (SOME "exists", [body]) =>
                    if null bvs then T.Capply {attrs = attrs, operator = csym ("quant1", "exists"), qualifiers = [], args = [body]}
                    else
                      let val b2 = case condOpt of SOME (T.QualCondition c) => B.capply (csym ("logic1", "and"), [rw (d + 1, c), body]) | _ => body
                      in T.Cbind {attrs = attrs, operator = csym ("quant1", "exists"), bvars = bvs, qualifiers = [], body = b2} end
                | (SOME "diff", [body]) =>
                    if null bvs then T.Capply {attrs = attrs, operator = csym ("calculus1", "diff"), qualifiers = [], args = [body]}
                    else
                      let val fnObj = T.Cbind {attrs = T.emptyAttrs, operator = csym ("fns1", "lambda"), bvars = bvs, qualifiers = [], body = body}
                      in T.Capply {attrs = attrs, operator = csym ("calculus1", "diff"), qualifiers = [], args = [fnObj]} end
                | _ =>
                    T.Capply {attrs = attrs, operator = rw (d + 1, opNode), qualifiers = [], args = sArgs}
              end
          | T.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
              let
                fun rwBvar (T.Bvar {attrs = ba, var, degree}) =
                  T.Bvar {attrs = ba, var = rw (d + 1, var), degree = Option.map (fn x => rw (d + 1, x)) degree}
                fun rwQual q =
                  case q of
                    T.QualBvar bv => T.QualBvar (rwBvar bv)
                  | T.QualLowlimit x => T.QualLowlimit (rw (d + 1, x))
                  | T.QualUplimit x => T.QualUplimit (rw (d + 1, x))
                  | T.QualDegree x => T.QualDegree (rw (d + 1, x))
                  | T.QualLogbase x => T.QualLogbase (rw (d + 1, x))
                  | T.QualCondition x => T.QualCondition (rw (d + 1, x))
                  | T.QualDomainOfApp x => T.QualDomainOfApp (rw (d + 1, x))
                  | T.QualMomentAbout x => T.QualMomentAbout (rw (d + 1, x))
                  | T.QualInterval (a, b) => T.QualInterval (rw (d + 1, a), rw (d + 1, b))
              in
                T.Cbind {
                  attrs = attrs, operator = rw (d + 1, f),
                  bvars = List.map rwBvar bvars,
                  qualifiers = List.map rwQual qualifiers, body = rw (d + 1, body)
                }
              end
          | T.Cerror {attrs, operator = f, args} =>
              T.Cerror {attrs = attrs, operator = rw (d + 1, f), args = List.map (fn a => rw (d + 1, a)) args}
          | T.Ccontainer {attrs, kind, qualifiers, items} =>
              let val sItems = List.map (fn x => rw (d + 1, x)) items
                  val bvs = List.mapPartial (fn T.QualBvar (T.Bvar {attrs = ba, var, degree}) =>
                                               SOME (T.Bvar {attrs = ba, var = rw (d + 1, var), degree = Option.map (fn x => rw (d + 1, x)) degree})
                                             | _ => NONE) qualifiers
              in
                case kind of
                  "lambda" =>
                    let val body = case sItems of x :: _ => x | [] => B.cnInt (IntInf.fromInt 0)
                    in T.Cbind {attrs = attrs, operator = csym ("fns1", "lambda"), bvars = bvs, qualifiers = [], body = body} end
                | "set" => T.Capply {attrs = attrs, operator = csym ("set1", "set"), qualifiers = [], args = sItems}
                | "list" => T.Capply {attrs = attrs, operator = csym ("list1", "list"), qualifiers = [], args = sItems}
                | "interval" => T.Capply {attrs = attrs, operator = csym ("interval1", "interval"), qualifiers = [], args = sItems}
                | "vector" => T.Capply {attrs = attrs, operator = csym ("linalg2", "vector"), qualifiers = [], args = sItems}
                | "matrix" => T.Capply {attrs = attrs, operator = csym ("linalg2", "matrix"), qualifiers = [], args = sItems}
                | "matrixrow" => T.Capply {attrs = attrs, operator = csym ("linalg2", "matrixrow"), qualifiers = [], args = sItems}
                | "piecewise" => T.Capply {attrs = attrs, operator = csym ("piece1", "piecewise"), qualifiers = [], args = sItems}
                | "piece" => T.Capply {attrs = attrs, operator = csym ("piece1", "piece"), qualifiers = [], args = sItems}
                | "otherwise" => T.Capply {attrs = attrs, operator = csym ("piece1", "otherwise"), qualifiers = [], args = sItems}
                | _ => T.Ccontainer {attrs = attrs, kind = kind, qualifiers = qualifiers, items = sItems}
              end
          | T.Semantics {attrs, body, annotations} => T.Semantics {attrs = attrs, body = rw (d + 1, body), annotations = annotations}
          | other => other
    in rw (0, root) end

  fun documentToStrict lim doc =
    let val exp = expandShares lim doc
    in
      {
        display = #display exp, dir = #dir exp, maxwidth = #maxwidth exp,
        overflow = #overflow exp, alttext = #alttext exp, altimg = #altimg exp,
        cdgroup = #cdgroup exp, attrs = #attrs exp,
        body = List.map (toStrict lim) (#body exp), xmlDoc = NONE
      }
    end

  fun fromStrict (root : T.node) : T.node =
    let
      val maxD = #maxDepth MathmlLimits.defaults
      fun fsBvar d (T.Bvar {attrs, var, degree}) =
        T.Bvar {attrs = attrs, var = fs (d + 1) var, degree = Option.map (fs (d + 1)) degree}
      and fsQual d q =
        case q of
          T.QualBvar bv => T.QualBvar (fsBvar d bv)
        | T.QualLowlimit x => T.QualLowlimit (fs (d + 1) x)
        | T.QualUplimit x => T.QualUplimit (fs (d + 1) x)
        | T.QualDegree x => T.QualDegree (fs (d + 1) x)
        | T.QualLogbase x => T.QualLogbase (fs (d + 1) x)
        | T.QualCondition x => T.QualCondition (fs (d + 1) x)
        | T.QualDomainOfApp x => T.QualDomainOfApp (fs (d + 1) x)
        | T.QualMomentAbout x => T.QualMomentAbout (fs (d + 1) x)
        | T.QualInterval (a, b) => T.QualInterval (fs (d + 1) a, fs (d + 1) b)
      and fs (d : int) (n : T.node) : T.node =
        if d > maxD then n
        else
          let val sub = fs (d + 1)
          in
            case n of
              T.Csymbol {attrs, cd = SOME cd, name} =>
                (case pragmaticName (cd, name) of
                   SOME pn => T.Cbuiltin {attrs = attrs, name = pn}
                 | NONE => n)
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "arith1", name = "unary_minus", ...}, args = [x], ...} =>
                T.Capply {attrs = attrs, operator = B.cbuiltin "minus", qualifiers = [], args = [sub x]}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "nums1", name = "rational", ...},
                        args = [T.Cn {parts = [p], ...}, T.Cn {parts = [q], ...}], ...} =>
                T.Cn {attrs = attrs, cnType = T.CnRational, base = NONE, parts = [p, q]}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "complex1", name = "complex_cartesian", ...},
                        args = [T.Cn {parts = [a], ...}, T.Cn {parts = [b], ...}], ...} =>
                T.Cn {attrs = attrs, cnType = T.CnComplexCartesian, base = NONE, parts = [a, b]}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "complex1", name = "complex_polar", ...},
                        args = [T.Cn {parts = [r], ...}, T.Cn {parts = [th], ...}], ...} =>
                T.Cn {attrs = attrs, cnType = T.CnComplexPolar, base = NONE, parts = [r, th]}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "linalg2", name = "vector", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "vector", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "linalg2", name = "matrix", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "matrix", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "linalg2", name = "matrixrow", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "matrixrow", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "set1", name = "set", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "set", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "list1", name = "list", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "list", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "interval1", name = "interval", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "interval", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "piece1", name = "piecewise", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "piecewise", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "piece1", name = "piece", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "piece", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = T.Csymbol {cd = SOME "piece1", name = "otherwise", ...}, args, ...} =>
                T.Ccontainer {attrs = attrs, kind = "otherwise", qualifiers = [], items = List.map sub args}
            | T.Capply {attrs, operator = f, qualifiers, args} =>
                T.Capply {attrs = attrs, operator = sub f, qualifiers = List.map (fsQual (d + 1)) qualifiers, args = List.map sub args}
            | T.Cbind {attrs, operator = T.Csymbol {cd = SOME "fns1", name = "lambda", ...}, bvars, qualifiers, body} =>
                T.Ccontainer {attrs = attrs, kind = "lambda",
                              qualifiers = List.map (fn bv => T.QualBvar (fsBvar (d + 1) bv)) bvars @ List.map (fsQual (d + 1)) qualifiers,
                              items = [sub body]}
            | T.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
                T.Cbind {attrs = attrs, operator = sub f, bvars = List.map (fsBvar (d + 1)) bvars,
                         qualifiers = List.map (fsQual (d + 1)) qualifiers, body = sub body}
            | T.Cerror {attrs, operator = f, args} =>
                T.Cerror {attrs = attrs, operator = sub f, args = List.map sub args}
            | T.Ccontainer {attrs, kind, qualifiers, items} =>
                T.Ccontainer {attrs = attrs, kind = kind, qualifiers = List.map (fsQual (d + 1)) qualifiers, items = List.map sub items}
            | T.Semantics {attrs, body, annotations} => T.Semantics {attrs = attrs, body = sub body, annotations = annotations}
            | other => other
          end
    in fs 0 root end

  (* ---- W3C ctop Content MathML -> Presentation MathML Compiler ---- *)

  fun paren node = B.mrow [B.mo "(", node, B.mo ")"]

  fun toPresentation (lim : MathmlLimits.limits) (root : T.node) : T.node =
    let
      fun ctop (d : int, prec : int, n : T.node) : T.node =
        if d > #maxDepth lim then MathmlError.fail (MathmlError.LimitExceeded, "MML-CTOP-DEPTH", "depth exceeded in toPresentation")
        else
          let
            fun wrap (myPrec, res) = if myPrec < prec then paren res else res
            fun joinInfix (opStr, myPrec, xs) =
              let
                fun lp [] = []
                  | lp [x] = [ctop (d + 1, myPrec, x)]
                  | lp (x :: rest) = ctop (d + 1, myPrec, x) :: B.mo opStr :: lp rest
              in wrap (myPrec, B.mrow (lp xs)) end
            fun opKeyOf opN =
              case opN of
                T.Cbuiltin {name, ...} => name
              | T.Csymbol {name, ...} => name
              | _ => ""
          in
            case n of
              T.Cn {cnType = T.CnRational, parts = [p, q], ...} => B.mfrac (B.mn p, B.mn q)
            | T.Cn {cnType = T.CnComplexCartesian, parts = [a, b], ...} =>
                wrap (30, B.mrow [B.mn a, B.mo "+", B.mn b, B.mo "\226\129\162", B.mi "i"])
            | T.Cn {cnType = T.CnComplexPolar, parts = [r, th], ...} =>
                B.mrow [B.mi "Polar", B.mo "\226\129\161", B.mo "(", B.mn r, B.mo ",", B.mn th, B.mo ")"]
            | T.Cn {cnType = T.CnENotation, parts = [m, e], ...} =>
                wrap (40, B.mrow [B.mn m, B.mo "\195\151", B.msup (B.mn "10", B.mn e)])
            | T.Cn {parts = p :: _, ...} => B.mn p
            | T.Cn {parts = [], ...} => B.mn "0"
            | T.Ci {name, ...} => B.mi name
            | T.Cs {value, ...} => T.Ms {attrs = T.emptyAttrs, lquote = NONE, rquote = NONE, parts = [T.TokText value]}
            | T.Cbuiltin {name, ...} =>
                (case name of
                   "pi" => B.mi "\207\128"
                 | "infinity" => B.mi "\226\136\158"
                 | "exponentiale" => B.mi "\226\133\135"
                 | "imaginaryi" => B.mi "\226\133\136"
                 | "eulergamma" => B.mi "\206\179"
                 | "emptyset" => B.mi "\226\136\133"
                 | "reals" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "R")
                 | "integers" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "Z")
                 | "rationals" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "Q")
                 | "naturalnumbers" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "N")
                 | "complexes" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "C")
                 | "primes" => B.withVariant MathmlOpDict.DoubleStruck (B.mi "P")
                 | "true" => B.mi "true"
                 | "false" => B.mi "false"
                 | other => B.mi other)
            | T.Csymbol {cd, name, ...} =>
                (case Option.mapPartial (fn c => pragmaticName (c, name)) cd of
                   SOME pn => ctop (d + 1, prec, B.cbuiltin pn)
                 | NONE => B.mi name)
            | T.Capply {operator = f, qualifiers, args, ...} =>
                let
                  val k = opKeyOf f
                  val bvs = List.mapPartial (fn T.QualBvar (T.Bvar {var, ...}) => SOME var | _ => NONE) qualifiers
                  val loOpt = List.find (fn T.QualLowlimit _ => true | _ => false) qualifiers
                  val hiOpt = List.find (fn T.QualUplimit _ => true | _ => false) qualifiers
                  val degOpt = List.find (fn T.QualDegree _ => true | _ => false) qualifiers
                  val lbOpt = List.find (fn T.QualLogbase _ => true | _ => false) qualifiers
                in
                  case (k, args) of
                    ("plus", xs) => joinInfix ("+", 30, xs)
                  | ("minus", [x]) => wrap (35, B.mrow [B.mo "\226\136\146", ctop (d + 1, 35, x)])
                  | ("unary_minus", [x]) => wrap (35, B.mrow [B.mo "\226\136\146", ctop (d + 1, 35, x)])
                  | ("minus", [a, b]) => wrap (30, B.mrow [ctop (d + 1, 30, a), B.mo "\226\136\146", ctop (d + 1, 31, b)])
                  | ("times", xs) => joinInfix ("\226\129\162", 40, xs)
                  | ("divide", [a, b]) => B.mfrac (ctop (d + 1, 0, a), ctop (d + 1, 0, b))
                  | ("rational", [a, b]) => B.mfrac (ctop (d + 1, 0, a), ctop (d + 1, 0, b))
                  | ("power", [a, b]) => wrap (50, B.msup (ctop (d + 1, 51, a), ctop (d + 1, 0, b)))
                  | ("root", [x]) =>
                      (case degOpt of
                         SOME (T.QualDegree dg) => B.mroot (ctop (d + 1, 0, x), ctop (d + 1, 0, dg))
                       | _ => B.msqrt [ctop (d + 1, 0, x)])
                  | ("root", [x, deg]) =>
                      (case deg of
                         T.Cn {parts = ["2"], ...} => B.msqrt [ctop (d + 1, 0, x)]
                       | _ => B.mroot (ctop (d + 1, 0, x), ctop (d + 1, 0, deg)))
                  | ("abs", [x]) => B.mrow [B.mo "|", ctop (d + 1, 0, x), B.mo "|"]
                  | ("floor", [x]) => B.mrow [B.mo "\226\140\138", ctop (d + 1, 0, x), B.mo "\226\140\139"]
                  | ("ceiling", [x]) => B.mrow [B.mo "\226\140\136", ctop (d + 1, 0, x), B.mo "\226\140\137"]
                  | ("factorial", [x]) => B.mrow [ctop (d + 1, 60, x), B.mo "!"]
                  | ("eq", xs) => joinInfix ("=", 10, xs)
                  | ("neq", xs) => joinInfix ("\226\137\160", 10, xs)
                  | ("lt", xs) => joinInfix ("<", 10, xs)
                  | ("gt", xs) => joinInfix (">", 10, xs)
                  | ("leq", xs) => joinInfix ("\226\137\164", 10, xs)
                  | ("geq", xs) => joinInfix ("\226\137\165", 10, xs)
                  | ("approx", xs) => joinInfix ("\226\137\136", 10, xs)
                  | ("and", xs) => joinInfix ("\226\136\167", 20, xs)
                  | ("or", xs) => joinInfix ("\226\136\168", 15, xs)
                  | ("not", [x]) => B.mrow [B.mo "\194\172", ctop (d + 1, 25, x)]
                  | ("implies", [a, b]) => joinInfix ("\226\135\146", 5, [a, b])
                  | ("in", [a, b]) => joinInfix ("\226\136\136", 10, [a, b])
                  | ("union", xs) => joinInfix ("\226\136\170", 30, xs)
                  | ("intersect", xs) => joinInfix ("\226\136\169", 35, xs)
                  | ("log", [x]) =>
                      let val fnHead = case lbOpt of SOME (T.QualLogbase b) => B.msub (B.mi "log", ctop (d + 1, 0, b)) | _ => B.mi "log"
                      in B.mrow [fnHead, B.mo "\226\129\161", paren (ctop (d + 1, 0, x))] end
                  | ("log", [b, x]) =>
                      B.mrow [B.msub (B.mi "log", ctop (d + 1, 0, b)), B.mo "\226\129\161", paren (ctop (d + 1, 0, x))]
                  | ("int", [body]) =>
                      let
                        val intOp =
                          case (loOpt, hiOpt) of
                            (SOME (T.QualLowlimit lo), SOME (T.QualUplimit hi)) =>
                              B.msubsup (B.mo "\226\136\171", ctop (d + 1, 0, lo), ctop (d + 1, 0, hi))
                          | (SOME (T.QualLowlimit lo), NONE) => B.msub (B.mo "\226\136\171", ctop (d + 1, 0, lo))
                          | _ => B.mo "\226\136\171"
                        val diffTail = case bvs of v :: _ => [B.mo "\226\133\134", ctop (d + 1, 0, v)] | [] => []
                      in B.mrow (intOp :: ctop (d + 1, 30, body) :: diffTail) end
                  | ("defint", [T.Capply {args = [lo, hi], ...}, T.Cbind {bvars = T.Bvar {var, ...} :: _, body, ...}]) =>
                      B.mrow [B.msubsup (B.mo "\226\136\171", ctop (d + 1, 0, lo), ctop (d + 1, 0, hi)),
                              ctop (d + 1, 30, body), B.mo "\226\133\134", ctop (d + 1, 0, var)]
                  | ("sum", [body]) =>
                      let
                        val loNode = case (bvs, loOpt) of
                            (v :: _, SOME (T.QualLowlimit lo)) => SOME (B.mrow [ctop (d + 1, 0, v), B.mo "=", ctop (d + 1, 0, lo)])
                          | (_, SOME (T.QualLowlimit lo)) => SOME (ctop (d + 1, 0, lo))
                          | _ => NONE
                        val hiNode = case hiOpt of SOME (T.QualUplimit hi) => SOME (ctop (d + 1, 0, hi)) | _ => NONE
                        val sumOp =
                          case (loNode, hiNode) of
                            (SOME l, SOME h) => B.munderover (B.mo "\226\136\145", l, h)
                          | (SOME l, NONE) => B.munder (B.mo "\226\136\145", l)
                          | _ => B.mo "\226\136\145"
                      in B.mrow [sumOp, ctop (d + 1, 30, body)] end
                  | ("sum", [T.Capply {args = [lo, hi], ...}, T.Cbind {bvars = T.Bvar {var, ...} :: _, body, ...}]) =>
                      B.mrow [B.munderover (B.mo "\226\136\145", B.mrow [ctop (d + 1, 0, var), B.mo "=", ctop (d + 1, 0, lo)], ctop (d + 1, 0, hi)),
                              ctop (d + 1, 30, body)]
                  | ("product", [body]) =>
                      let
                        val loNode = case (bvs, loOpt) of
                            (v :: _, SOME (T.QualLowlimit lo)) => SOME (B.mrow [ctop (d + 1, 0, v), B.mo "=", ctop (d + 1, 0, lo)])
                          | (_, SOME (T.QualLowlimit lo)) => SOME (ctop (d + 1, 0, lo))
                          | _ => NONE
                        val hiNode = case hiOpt of SOME (T.QualUplimit hi) => SOME (ctop (d + 1, 0, hi)) | _ => NONE
                        val prodOp =
                          case (loNode, hiNode) of
                            (SOME l, SOME h) => B.munderover (B.mo "\226\136\143", l, h)
                          | (SOME l, NONE) => B.munder (B.mo "\226\136\143", l)
                          | _ => B.mo "\226\136\143"
                      in B.mrow [prodOp, ctop (d + 1, 30, body)] end
                  | ("product", [T.Capply {args = [lo, hi], ...}, T.Cbind {bvars = T.Bvar {var, ...} :: _, body, ...}]) =>
                      B.mrow [B.munderover (B.mo "\226\136\143", B.mrow [ctop (d + 1, 0, var), B.mo "=", ctop (d + 1, 0, lo)], ctop (d + 1, 0, hi)),
                              ctop (d + 1, 30, body)]
                  | ("diff", [body]) =>
                      (case bvs of
                         v :: _ => B.mrow [B.mfrac (B.mo "\226\133\134", B.mrow [B.mo "\226\133\134", ctop (d + 1, 0, v)]), ctop (d + 1, 40, body)]
                       | [] => B.msup (ctop (d + 1, 60, body), B.mo "\226\128\178"))
                  | ("vector", xs) =>
                      B.mrow [B.mo "(", B.mtable (List.map (fn x => [ctop (d + 1, 0, x)]) xs), B.mo ")"]
                  | ("matrix", rows) =>
                      let
                        fun rowCells (T.Capply {args = cs, ...}) = List.map (fn c => ctop (d + 1, 0, c)) cs
                          | rowCells (T.Ccontainer {items = cs, ...}) = List.map (fn c => ctop (d + 1, 0, c)) cs
                          | rowCells other = [ctop (d + 1, 0, other)]
                      in B.mrow [B.mo "(", B.mtable (List.map rowCells rows), B.mo ")"] end
                  | ("set", xs) =>
                      let fun commas [] = [] | commas [x] = [x] | commas (x :: r) = x :: B.mo "," :: commas r
                      in B.mrow ([B.mo "{"] @ commas (List.map (fn x => ctop (d + 1, 0, x)) xs) @ [B.mo "}"]) end
                  | ("list", xs) =>
                      let fun commas [] = [] | commas [x] = [x] | commas (x :: r) = x :: B.mo "," :: commas r
                      in B.mrow ([B.mo "["] @ commas (List.map (fn x => ctop (d + 1, 0, x)) xs) @ [B.mo "]"]) end
                  | ("interval", [a, b]) =>
                      B.mrow [B.mo "[", ctop (d + 1, 0, a), B.mo ",", ctop (d + 1, 0, b), B.mo "]"]
                  | ("piecewise", xs) =>
                      let
                        fun mkRow (T.Capply {operator = opP, args = [v, c], ...}) =
                              if opKeyOf opP = "piece" then [ctop (d + 1, 0, v), B.mtext "if ", ctop (d + 1, 0, c)]
                              else [ctop (d + 1, 0, T.Capply {attrs = T.emptyAttrs, operator = opP, qualifiers = [], args = [v, c]})]
                          | mkRow (T.Capply {operator = opO, args = [v], ...}) =
                              if opKeyOf opO = "otherwise" then [ctop (d + 1, 0, v), B.mtext "otherwise"]
                              else [ctop (d + 1, 0, T.Capply {attrs = T.emptyAttrs, operator = opO, qualifiers = [], args = [v]})]
                          | mkRow (T.Ccontainer {kind = "piece", items = [v, c], ...}) = [ctop (d + 1, 0, v), B.mtext "if ", ctop (d + 1, 0, c)]
                          | mkRow (T.Ccontainer {kind = "otherwise", items = [v], ...}) = [ctop (d + 1, 0, v), B.mtext "otherwise"]
                          | mkRow x = [ctop (d + 1, 0, x)]
                      in B.mrow [B.mo "{", B.mtable (List.map mkRow xs)] end
                  | _ =>
                      let
                        val fnHead = ctop (d + 1, 60, f)
                        fun commas [] = [] | commas [x] = [x] | commas (x :: r) = x :: B.mo "," :: commas r
                        val argRow = commas (List.map (fn a => ctop (d + 1, 0, a)) args)
                      in B.mrow ([fnHead, B.mo "\226\129\161", B.mo "("] @ argRow @ [B.mo ")"]) end
                end
            | T.Cbind {operator = f, bvars, body, ...} =>
                let
                  val k = opKeyOf f
                  val sym =
                    if k = "forall" then B.mo "\226\136\128"
                    else if k = "exists" then B.mo "\226\136\131"
                    else if k = "lambda" then B.mo "\206\187"
                    else ctop (d + 1, 0, f)
                  val vNodes = List.map (fn T.Bvar {var, ...} => ctop (d + 1, 0, var)) bvars
                in B.mrow ([sym] @ vNodes @ [B.mo ".", ctop (d + 1, 0, body)]) end
            | T.Ccontainer {kind, items, ...} =>
                (case kind of
                   "matrix" =>
                     let fun rc (T.Ccontainer {items = cs, ...}) = List.map (fn c => ctop (d + 1, 0, c)) cs
                           | rc x = [ctop (d + 1, 0, x)]
                     in B.mrow [B.mo "(", B.mtable (List.map rc items), B.mo ")"] end
                 | "vector" => B.mrow [B.mo "(", B.mtable (List.map (fn x => [ctop (d + 1, 0, x)]) items), B.mo ")"]
                 | "set" =>
                     let fun commas [] = [] | commas [x] = [x] | commas (x :: r) = x :: B.mo "," :: commas r
                     in B.mrow ([B.mo "{"] @ commas (List.map (fn x => ctop (d + 1, 0, x)) items) @ [B.mo "}"]) end
                 | "piecewise" =>
                     let
                       fun mkRow (T.Ccontainer {kind = "piece", items = [v, c], ...}) = [ctop (d + 1, 0, v), B.mtext "if ", ctop (d + 1, 0, c)]
                         | mkRow (T.Ccontainer {kind = "otherwise", items = [v], ...}) = [ctop (d + 1, 0, v), B.mtext "otherwise"]
                         | mkRow x = [ctop (d + 1, 0, x)]
                     in B.mrow [B.mo "{", B.mtable (List.map mkRow items)] end
                 | _ => B.mrow (List.map (fn x => ctop (d + 1, 0, x)) items))
            | T.Semantics {body, ...} => ctop (d + 1, prec, body)
            | other => other
          end
    in ctop (0, 0, root) end

  fun documentToPresentation lim doc =
    let val exp = expandShares lim doc
    in
      {
        display = #display exp, dir = #dir exp, maxwidth = #maxwidth exp,
        overflow = #overflow exp, alttext = #alttext exp, altimg = #altimg exp,
        cdgroup = #cdgroup exp, attrs = #attrs exp,
        body = List.map (toPresentation lim) (#body exp), xmlDoc = NONE
      }
    end

  (* ---- Presentation -> Content Algebraic Lifter ---- *)

  fun liftFromPresentation (root : T.node) : T.node option =
    let
      val maxD = #maxDepth MathmlLimits.defaults
      fun lift (d : int) (n : T.node) : T.node option =
        if d > maxD then NONE
        else
          let val sub = lift (d + 1)
          in
            case n of
              T.Mn {parts, ...} =>
                let val s = T.tokenText parts
                in
                  if CharVector.all (fn c => Char.isDigit c) s andalso s <> "" then
                    SOME (T.Cn {attrs = T.emptyAttrs, cnType = T.CnInteger, base = NONE, parts = [s]})
                  else SOME (T.Cn {attrs = T.emptyAttrs, cnType = T.CnReal, base = NONE, parts = [s]})
                end
            | T.Mi {parts, ...} =>
                let val s = T.tokenText parts
                in
                  if s = "\207\128" then SOME (B.cbuiltin "pi")
                  else if s = "\226\136\158" then SOME (B.cbuiltin "infinity")
                  else SOME (B.ci s)
                end
            | T.Mfrac {num, den, ...} =>
                (case (sub num, sub den) of
                   (SOME a, SOME b) => SOME (B.capply (B.cbuiltin "divide", [a, b]))
                 | _ => NONE)
            | T.Msup {base, sup, ...} =>
                (case (sub base, sub sup) of
                   (SOME a, SOME b) => SOME (B.capply (B.cbuiltin "power", [a, b]))
                 | _ => NONE)
            | T.Msqrt {children = [x], ...} =>
                Option.map (fn a => B.capply (B.cbuiltin "root", [a])) (sub x)
            | T.Msqrt {children = cs as (_ :: _ :: _), ...} =>
                Option.map (fn a => B.capply (B.cbuiltin "root", [a])) (sub (B.mrow cs))
            | T.Mroot {base, index, ...} =>
                (case (sub base, sub index) of
                   (SOME a, SOME deg) => SOME (T.Capply {attrs = T.emptyAttrs, operator = B.cbuiltin "root", qualifiers = [T.QualDegree deg], args = [a]})
                 | _ => NONE)
            | T.Mrow {children = [single], ...} => sub single
            | T.Mrow {children = [T.Mo {parts, ...}, x], ...} =>
                let val opS = T.tokenText parts
                in
                  if opS = "-" orelse opS = "\226\136\146" then
                    Option.map (fn lx => B.capply (B.cbuiltin "minus", [lx])) (sub x)
                  else NONE
                end
            | T.Mrow {children = [T.Mo {parts = lp, ...}, inner, T.Mo {parts = rp, ...}], ...} =>
                if T.tokenText lp = "(" andalso T.tokenText rp = ")" then sub inner
                else NONE
            | T.Mrow {children = [a, T.Mo {parts, ...}, b], ...} =>
                let
                  val opS = T.tokenText parts
                  val bName =
                    case opS of
                      "+" => SOME "plus" | "-" => SOME "minus" | "\226\136\146" => SOME "minus"
                    | "*" => SOME "times" | "\195\151" => SOME "times" | "\226\129\162" => SOME "times"
                    | "/" => SOME "divide" | "=" => SOME "eq" | "<" => SOME "lt" | ">" => SOME "gt"
                    | _ => NONE
                in
                  case (bName, sub a, sub b) of
                    (SOME nm, SOME la, SOME lb) => SOME (B.capply (B.cbuiltin nm, [la, lb]))
                  | _ => NONE
                end
            | T.Semantics {body, ...} => sub body
            | _ => NONE
          end
    in lift 0 root end
end
