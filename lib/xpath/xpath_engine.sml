(* XPath 3.1 typed sequence evaluator with step and recursion depth budgets
   (docs/plans/lib/xml-part2.md, M6). *)

structure XPathEngine =
struct
  open XPathCore

  fun attachSpan (spanOpt : XmlPos.span option, ex : exn) : exn =
    case (spanOpt, ex) of
      (SOME sp, XPathAst.XPathError {code, message, span = NONE}) =>
        XPathAst.XPathError {code = code, message = message, span = SOME sp}
    | _ => ex

  fun evalLookupKey (ctx : XPathContext.dyn, keySpec : XPathAst.lookup_key, item : Xdm.item, spanOpt : XmlPos.span option, evalFn : XPathContext.dyn * XPathAst.expr -> Xdm.seq) : Xdm.seq =
    case item of
      Xdm.Map m =>
        (case keySpec of
           XPathAst.LKNCName k => Option.getOpt (Xdm.mapGet (m, mkString k), Xdm.empty)
         | XPathAst.LKInt iv => Option.getOpt (Xdm.mapGet (m, mkInt iv), Xdm.empty)
         | XPathAst.LKWild =>
             List.foldr (fn ((_, v), acc) => Xdm.append (v, acc)) Xdm.empty (Xdm.mapEntries m)
         | XPathAst.LKExpr ke =>
             let val keys = atomize (evalFn (ctx, ke))
             in
               List.foldr (fn (k, acc) => Xdm.append (Option.getOpt (Xdm.mapGet (m, k), Xdm.empty), acc)) Xdm.empty keys
             end)
    | Xdm.Array arr =>
        let
          fun lookupIdx iv =
            let val idx = IntInf.toInt iv handle Overflow => ~1
            in
              if idx < 1 orelse idx > Xdm.arraySize arr then
                XPathAst.fail ("FOAY0001", "Array lookup index " ^ IntInf.toString iv ^ " out of bounds", spanOpt)
              else Xdm.arrayGet (arr, idx)
            end
        in
          case keySpec of
            XPathAst.LKInt iv => lookupIdx iv
          | XPathAst.LKWild =>
              List.foldr Xdm.append Xdm.empty (Xdm.arrayToList arr)
          | XPathAst.LKNCName k =>
              XPathAst.fail ("XPTY0004", "Cannot look up NCName '" ^ k ^ "' on array", spanOpt)
          | XPathAst.LKExpr ke =>
              let val keys = atomize (evalFn (ctx, ke))
                  fun oneKey a =
                    case #value (coerceAtomic (NONE, {uri = SOME XPathAst.xsNs, localName = "integer", prefix = SOME "xs"}, a)) of
                      XdmAtomic.AInteger iv => lookupIdx iv
                    | _ => XPathAst.fail ("XPTY0004", "Array lookup key must be xs:integer", spanOpt)
              in List.foldr (fn (a, acc) => Xdm.append (oneKey a, acc)) Xdm.empty keys end
        end
    | _ =>
        XPathAst.fail ("XPTY0004", "Lookup '?' requires a map or array", spanOpt)

  fun applyPredicate (ctx : XPathContext.dyn, pred : XPathAst.expr, items : Xdm.item list, evalFn : XPathContext.dyn * XPathAst.expr -> Xdm.seq) : Xdm.item list =
    let
      val sz = List.length items
      fun keep ([], _, acc) = List.rev acc
        | keep (it :: rest, pos, acc) =
            let
              val pCtx = XPathContext.withContextFocus (SOME it, pos, sz) ctx
              val pVal = evalFn (pCtx, pred)
              val matched =
                case Xdm.toList pVal of
                  [Xdm.Atomic a] =>
                    if isNumericAtomic a then
                      compareNumericsXPath (mkIntFromInt pos, a) = SOME EQUAL
                    else ebv pVal
                | _ => ebv pVal
            in
              keep (rest, pos + 1, if matched then it :: acc else acc)
            end
    in
      keep (items, 1, [])
    end

  fun resolveCallable (ctx : XPathContext.dyn, q : XmlName.qname, arity : int, spanOpt : XmlPos.span option) : XPathContext.dyn * Xdm.seq list -> Xdm.seq =
    case XPathContext.lookupCustomFunc (ctx, q, arity) of
      SOME f =>
        (fn (c, args) =>
          let val c' = XPathContext.enterCall (c, spanOpt)
          in f (c', args) end)
    | NONE =>
        (case XPathFo.lookupBuiltin (q, arity) of
           SOME bf => bf
         | NONE =>
             XPathAst.fail ("XPST0017", "Unknown function " ^ XmlName.qualifiedName q ^ "#" ^ Int.toString arity, spanOpt))

  fun evalArgsWithPlaceholders (ctx : XPathContext.dyn, args : XPathAst.arg list, evalFn : XPathContext.dyn * XPathAst.expr -> Xdm.seq) : (Xdm.seq option list * int) =
    let
      fun step (XPathAst.ArgPlaceholder, (acc, phs)) = (NONE :: acc, phs + 1)
        | step (XPathAst.ArgExpr e, (acc, phs)) = (SOME (evalFn (ctx, e)) :: acc, phs)
      val (revSlots, phCount) = List.foldl step ([], 0) args
    in
      (List.rev revSlots, phCount)
    end

  fun fillPlaceholders (slots : Xdm.seq option list, supplied : Xdm.seq list) : Xdm.seq list =
    let
      fun go ([], [], acc) = List.rev acc
        | go (SOME v :: ss, sup, acc) = go (ss, sup, v :: acc)
        | go (NONE :: ss, a :: sup, acc) = go (ss, sup, a :: acc)
        | go _ = XPathAst.fail ("XPTY0004", "Partial function application arity mismatch", NONE)
    in
      go (slots, supplied, [])
    end

  fun evalExpr (ctx as XPathContext.Dyn d, expr : XPathAst.expr) : Xdm.seq =
    let
      val () = XPathContext.tickStep (ctx, NONE)
      val (_, defCmp) = resolveCollation (ctx, NONE)
      val tz = #implicitTz d

      fun eval e = evalExpr (ctx, e)
    in
      case expr of
        XPathAst.ESpanned (inner, sp) =>
          (evalExpr (ctx, inner) handle ex => raise attachSpan (SOME sp, ex))

      | XPathAst.ESeq es =>
          List.foldr (fn (e, acc) => Xdm.append (eval e, acc)) Xdm.empty es

      | XPathAst.ELitInt iv => seqInt iv
      | XPathAst.ELitDec dv => seqAtomic (mkDec dv)
      | XPathAst.ELitDbl rv => seqDouble rv
      | XPathAst.ELitStr sv => seqString sv

      | XPathAst.EContextItem =>
          (case #contextItem d of
             SOME it => Xdm.singleton it
           | NONE => XPathAst.fail ("XPDY0002", "Context item is absent", NONE))

      | XPathAst.EVar q =>
          (case XPathContext.variableOf (ctx, q) of
             SOME v => v
           | NONE => XPathAst.fail ("XPST0008", "Unbound variable '$" ^ XmlName.qualifiedName q ^ "'", NONE))

      | XPathAst.ERoot =>
          (case #contextItem d of
             SOME (Xdm.Node n) =>
               let val r = Xdm.root n
               in
                 if Xdm.nodeKind r = Xdm.DocumentNode then Xdm.singleton (Xdm.Node r)
                 else XPathAst.fail ("XPDY0050", "Root of context node is not a document node", NONE)
               end
           | SOME _ => XPathAst.fail ("XPTY0020", "Context item for '/' must be a node", NONE)
           | NONE => XPathAst.fail ("XPDY0002", "Context item is absent for '/'", NONE))

      | XPathAst.EStep {axis, test, preds} =>
          let
            val n =
              case #contextItem d of
                SOME (Xdm.Node nd) => nd
              | SOME _ => XPathAst.fail ("XPTY0020", "Context item for axis step must be a node", NONE)
              | NONE => XPathAst.fail ("XPDY0002", "Context item is absent for axis step", NONE)
            val axisNodes = evaluateAxisEnum (axis, n)
            val tested = List.filter (fn cand => matchesNodeTest (axis, test, cand)) axisNodes
            val filteredItems =
              List.foldl (fn (p, curItems) => applyPredicate (ctx, p, curItems, evalExpr))
                (List.map Xdm.Node tested) preds
            val filteredNodes = List.map (fn Xdm.Node nd => nd | _ => n) filteredItems
            val sorted = sortDocumentOrder filteredNodes
          in
            Xdm.fromList (List.map Xdm.Node sorted)
          end

      | XPathAst.EPath [] => Xdm.empty
      | XPathAst.EPath (first :: rest) =>
          let
            fun runSteps (curSeq, []) = curSeq
              | runSteps (curSeq, step :: more) =
                  let
                    val inItems = Xdm.toList curSeq
                    val sz = List.length inItems
                    (* Validate all inputs to '/' are nodes *)
                    val () =
                      List.app (fn it =>
                        case it of
                          Xdm.Node _ => ()
                        | _ => XPathAst.fail ("XPTY0019", "Step before '/' must evaluate to a sequence of nodes", NONE)) inItems
                    fun stepAll ([], _, acc) = List.rev acc
                      | stepAll (it :: xs, pos, acc) =
                          let
                            val sCtx = XPathContext.withContextFocus (SOME it, pos, sz) ctx
                            val outItems = Xdm.toList (evalExpr (sCtx, step))
                          in
                            stepAll (xs, pos + 1, List.revAppend (outItems, acc))
                          end
                    val rawOut = stepAll (inItems, 1, [])
                    val hasNode = List.exists (fn Xdm.Node _ => true | _ => false) rawOut
                    val hasNonNode = List.exists (fn Xdm.Node _ => false | _ => true) rawOut
                    val nextSeq =
                      if hasNode andalso hasNonNode then
                        XPathAst.fail ("XPTY0018", "Last step of path expression contains both nodes and non-nodes", NONE)
                      else if hasNode then
                        let
                          val ns = List.map (fn Xdm.Node nd => nd | _ => XPathAst.fail ("XPTY0018", "Mixed path result", NONE)) rawOut
                        in
                          Xdm.fromList (List.map Xdm.Node (sortDocumentOrder ns))
                        end
                      else
                        Xdm.fromList rawOut
                  in
                    runSteps (nextSeq, more)
                  end
          in
            runSteps (eval first, rest)
          end

      | XPathAst.ESimpleMap (e1, e2) =>
          let
            val inItems = Xdm.toList (eval e1)
            val sz = List.length inItems
            fun loop ([], _, acc) = Xdm.fromList (List.rev acc)
              | loop (it :: rest, pos, acc) =
                  let
                    val mCtx = XPathContext.withContextFocus (SOME it, pos, sz) ctx
                    val out = Xdm.toList (evalExpr (mCtx, e2))
                  in
                    loop (rest, pos + 1, List.revAppend (out, acc))
                  end
          in
            loop (inItems, 1, [])
          end

      | XPathAst.EPostfix (base, postfixes) =>
          let
            fun applyPf (pf, curSeq) =
              case pf of
                XPathAst.PPred pred =>
                  Xdm.fromList (applyPredicate (ctx, pred, Xdm.toList curSeq, evalExpr))
              | XPathAst.PCall args =>
                  let
                    val fnItem =
                      case Xdm.toList curSeq of
                        [it] => it
                      | _ => XPathAst.fail ("XPTY0004", "Dynamic function call requires a single function item", NONE)
                    val totalArity = List.length args
                    val expectedArity =
                      case fnItem of
                        Xdm.Func f => Xdm.funcArity f
                      | Xdm.Map _ => 1
                      | Xdm.Array _ => 1
                      | _ => XPathAst.fail ("XPTY0004", "Target of dynamic call is not a function, map, or array", NONE)
                    val () =
                      if totalArity <> expectedArity then
                        XPathAst.fail ("XPTY0004", "Function call arity mismatch: expected " ^ Int.toString expectedArity ^ ", got " ^ Int.toString totalArity, NONE)
                      else ()
                    val (slots, phCount) = evalArgsWithPlaceholders (ctx, args, evalExpr)
                  in
                    if phCount = 0 then
                      invokeFunctionItem (fnItem, List.map valOf slots)
                    else
                      Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                        name = NONE,
                        arity = phCount,
                        call = fn sup => invokeFunctionItem (fnItem, fillPlaceholders (slots, sup))
                      }))
                  end
              | XPathAst.PLookup keySpec =>
                  let
                    val pieces = List.map (fn it => evalLookupKey (ctx, keySpec, it, NONE, evalExpr)) (Xdm.toList curSeq)
                  in
                    List.foldr Xdm.append Xdm.empty pieces
                  end
          in
            List.foldl applyPf (eval base) postfixes
          end

      | XPathAst.EUnaryLookup keySpec =>
          (case #contextItem d of
             SOME it => evalLookupKey (ctx, keySpec, it, NONE, evalExpr)
           | NONE => XPathAst.fail ("XPDY0002", "Context item is absent for unary lookup '?'", NONE))

      | XPathAst.EFor (bindings, body) =>
          let
            fun loop (c, []) = evalExpr (c, body)
              | loop (c, (v, e) :: more) =
                  let
                    val items = Xdm.toList (evalExpr (c, e))
                    val pieces =
                      List.map (fn it =>
                        loop (XPathContext.withVariable (v, Xdm.singleton it) c, more)) items
                  in
                    List.foldr Xdm.append Xdm.empty pieces
                  end
          in
            loop (ctx, bindings)
          end

      | XPathAst.ELet (bindings, body) =>
          let
            fun bind (c, []) = evalExpr (c, body)
              | bind (c, (v, e) :: more) =
                  let val valSeq = evalExpr (c, e)
                  in bind (XPathContext.withVariable (v, valSeq) c, more) end
          in
            bind (ctx, bindings)
          end

      | XPathAst.EQuant (isEvery, bindings, body) =>
          let
            fun check (c, []) = ebv (evalExpr (c, body))
              | check (c, (v, e) :: more) =
                  let val items = Xdm.toList (evalExpr (c, e))
                  in
                    if isEvery then
                      List.all (fn it => check (XPathContext.withVariable (v, Xdm.singleton it) c, more)) items
                    else
                      List.exists (fn it => check (XPathContext.withVariable (v, Xdm.singleton it) c, more)) items
                  end
          in
            seqBool (check (ctx, bindings))
          end

      | XPathAst.EIf (cond, tBr, eBr) =>
          if ebv (eval cond) then eval tBr else eval eBr

      | XPathAst.EOr (e1, e2) =>
          if ebv (eval e1) then seqBool true else seqBool (ebv (eval e2))

      | XPathAst.EAnd (e1, e2) =>
          if not (ebv (eval e1)) then seqBool false else seqBool (ebv (eval e2))

      | XPathAst.EValueCmp (opK, e1, e2) =>
          let
            val a1 = atomize (eval e1)
            val a2 = atomize (eval e2)
            val opStr =
              case opK of
                XPathAst.VEq => "eq" | XPathAst.VNe => "ne"
              | XPathAst.VLt => "lt" | XPathAst.VLe => "le"
              | XPathAst.VGt => "gt" | XPathAst.VGe => "ge"
          in
            case (a1, a2) of
              ([], _) => Xdm.empty
            | (_, []) => Xdm.empty
            | ([x], [y]) => seqBool (valueCompareAtom (defCmp, tz) (opStr, x, y))
            | _ => XPathAst.fail ("XPTY0004", "Value comparison '" ^ opStr ^ "' operands must be singletons", NONE)
          end

      | XPathAst.EGenCmp (opK, e1, e2) =>
          let
            val opStr =
              case opK of
                XPathAst.GEq => "=" | XPathAst.GNe => "!="
              | XPathAst.GLt => "<" | XPathAst.GLe => "<="
              | XPathAst.GGt => ">" | XPathAst.GGe => ">="
          in
            seqBool (generalCompareWith (defCmp, tz) (opStr, eval e1, eval e2))
          end

      | XPathAst.ENodeCmp (opK, e1, e2) =>
          (case (Xdm.toList (eval e1), Xdm.toList (eval e2)) of
             ([], _) => Xdm.empty
           | (_, []) => Xdm.empty
           | ([Xdm.Node n1], [Xdm.Node n2]) =>
               seqBool (case opK of
                          XPathAst.NodeIs => Xdm.sameNode (n1, n2)
                        | XPathAst.NodeBefore => Xdm.compareOrder (n1, n2) = LESS
                        | XPathAst.NodeAfter => Xdm.compareOrder (n1, n2) = GREATER)
           | _ => XPathAst.fail ("XPTY0004", "Node comparison requires singleton node operands", NONE))

      | XPathAst.EStrConcat (e1, e2) =>
          let
            fun toStr s =
              case atomize s of
                [] => ""
              | [a] => XdmAtomic.canonicalString a
              | _ => XPathAst.fail ("XPTY0004", "String concatenation '||' operand must be singleton", NONE)
          in
            seqString (toStr (eval e1) ^ toStr (eval e2))
          end

      | XPathAst.ERange (e1, e2) =>
          let
            fun toOptInt s =
              case atomize s of
                [] => NONE
              | [a] =>
                  (case #value (coerceAtomic (NONE, {uri = SOME XPathAst.xsNs, localName = "integer", prefix = SOME "xs"}, a)) of
                     XdmAtomic.AInteger iv => SOME iv
                   | _ => XPathAst.fail ("XPTY0004", "Range 'to' requires xs:integer", NONE))
              | _ => XPathAst.fail ("XPTY0004", "Range 'to' operands must be singletons", NONE)
          in
            case (toOptInt (eval e1), toOptInt (eval e2)) of
              (SOME lo, SOME hi) =>
                if IntInf.> (lo, hi) then Xdm.empty
                else
                  let
                    fun build (cur, acc) =
                      if IntInf.> (cur, hi) then Xdm.fromList (List.rev acc)
                      else
                        (XPathContext.tickStep (ctx, NONE);
                         build (IntInf.+ (cur, IntInf.fromInt 1), Xdm.Atomic (mkInt cur) :: acc))
                  in build (lo, []) end
            | _ => Xdm.empty
          end

      | XPathAst.EArith (opK, e1, e2) =>
          evalArith (tz, opK, eval e1, eval e2)

      | XPathAst.EUnary (isPlus, e1) =>
          evalUnary (isPlus, eval e1)

      | XPathAst.ECombine (opK, e1, e2) =>
          combineNodes (opK, eval e1, eval e2)

      | XPathAst.EInstanceOf (e, st) =>
          seqBool (matchSequenceTypeWith (#typeCheckHook d) (st, eval e))

      | XPathAst.ETreatAs (e, st) =>
          let val v = eval e
          in
            if matchSequenceTypeWith (#typeCheckHook d) (st, v) then v
            else XPathAst.fail ("XPDY0050", "Value does not match type required by 'treat as'", NONE)
          end

      | XPathAst.ECastAs (e, {typeName, optional}) =>
          (case atomize (eval e) of
             [] =>
               if optional then Xdm.empty
               else XPathAst.fail ("XPTY0004", "Cannot cast empty sequence without '?'", NONE)
           | [a] =>
               seqAtomic (castAtomicWith (#namespaces d, #defaultElementNs d, #typeCheckHook d, a, typeName))
           | _ => XPathAst.fail ("XPTY0004", "Cannot cast sequence of more than one item", NONE))

      | XPathAst.ECastableAs (e, {typeName, optional}) =>
          let
            (* Validate abstract/unknown target type statically first *)
            val () =
              if #uri typeName = SOME XPathAst.xsNs then
                if #localName typeName = "anyAtomicType" orelse #localName typeName = "NOTATION" then
                  XPathAst.fail ("XPST0080", "Cannot use 'castable as' with abstract type xs:" ^ #localName typeName, NONE)
                else if #localName typeName <> "error" andalso not (isSome (XdmAtomic.builtinFromName (#localName typeName))) then
                  XPathAst.fail ("XPST0051", "Unknown type xs:" ^ #localName typeName, NONE)
                else ()
              else ()
            val v = eval e
            val ok =
              (case atomize v of
                 [] => optional
               | [a] =>
                   ((ignore (castAtomicWith (#namespaces d, #defaultElementNs d, #typeCheckHook d, a, typeName)); true)
                    handle XPathAst.XPathError _ => false)
               | _ => false)
          in
            seqBool ok
          end

      | XPathAst.EArrow (lhs, target, args) =>
          let
            val lhsVal = eval lhs
            val (tailSlots, phCount) = evalArgsWithPlaceholders (ctx, args, evalExpr)
            val allSlots = SOME lhsVal :: tailSlots
            val totalArity = List.length allSlots
          in
            case target of
              XPathAst.ArrowQName q =>
                let val fnImpl = resolveCallable (ctx, q, totalArity, NONE)
                in
                  if phCount = 0 then fnImpl (ctx, List.map valOf allSlots)
                  else
                    Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                      name = NONE,
                      arity = phCount,
                      call = fn sup => fnImpl (ctx, fillPlaceholders (allSlots, sup))
                    }))
                end
            | XPathAst.ArrowVar v =>
                let
                  val fItem =
                    case Xdm.toList (eval (XPathAst.EVar v)) of
                      [it] => it
                    | _ => XPathAst.fail ("XPTY0004", "Arrow target variable must evaluate to a single function item", NONE)
                in
                  if phCount = 0 then invokeFunctionItem (fItem, List.map valOf allSlots)
                  else
                    Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                      name = NONE,
                      arity = phCount,
                      call = fn sup => invokeFunctionItem (fItem, fillPlaceholders (allSlots, sup))
                    }))
                end
            | XPathAst.ArrowExprTarget te =>
                let
                  val fItem =
                    case Xdm.toList (eval te) of
                      [it] => it
                    | _ => XPathAst.fail ("XPTY0004", "Arrow target expression must evaluate to a single function item", NONE)
                in
                  if phCount = 0 then invokeFunctionItem (fItem, List.map valOf allSlots)
                  else
                    Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                      name = NONE,
                      arity = phCount,
                      call = fn sup => invokeFunctionItem (fItem, fillPlaceholders (allSlots, sup))
                    }))
                end
          end

      | XPathAst.ECall (q, args) =>
          let
            val totalArity = List.length args
            val fnImpl = resolveCallable (ctx, q, totalArity, NONE)
            val (slots, phCount) = evalArgsWithPlaceholders (ctx, args, evalExpr)
          in
            if phCount = 0 then fnImpl (ctx, List.map valOf slots)
            else
              Xdm.singleton (Xdm.Func (Xdm.makeFunc {
                name = NONE,
                arity = phCount,
                call = fn sup => fnImpl (ctx, fillPlaceholders (slots, sup))
              }))
          end

      | XPathAst.EFuncRef (q, arity) =>
          let
            val fnImpl = resolveCallable (ctx, q, arity, NONE)
          in
            Xdm.singleton (Xdm.Func (Xdm.makeFunc {
              name = SOME q,
              arity = arity,
              call = fn callArgs => fnImpl (ctx, callArgs)
            }))
          end

      | XPathAst.EInlineFunc {params, ret, body} =>
          let
            val closureBase = XPathContext.withContextFocus (NONE, 1, 1) ctx
            val arity = List.length params
            val hook = #typeCheckHook d
            fun callClosure callArgs =
              let
                val c0 = XPathContext.enterCall (closureBase, NONE)
                fun bindAll ([], [], c) = c
                  | bindAll ((v, tyOpt) :: ps, arg :: restArgs, c) =
                      let
                        val coerced =
                          case tyOpt of
                            NONE => arg
                          | SOME st => coerceSequenceTypeWith hook (st, arg)
                      in
                        bindAll (ps, restArgs, XPathContext.withVariable (v, coerced) c)
                      end
                  | bindAll _ = XPathAst.fail ("XPTY0004", "Inline function arity mismatch", NONE)
                val bodyCtx = bindAll (params, callArgs, c0)
                val res = evalExpr (bodyCtx, body)
              in
                case ret of
                  NONE => res
                | SOME st => coerceSequenceTypeWith hook (st, res)
              end
          in
            Xdm.singleton (Xdm.Func (Xdm.makeFunc {
              name = NONE,
              arity = arity,
              call = callClosure
            }))
          end

      | XPathAst.EMapCtor entries =>
          let
            fun addEntry ((ke, ve), accMap) =
              let
                val k =
                  case atomize (eval ke) of
                    [a] => a
                  | _ => XPathAst.fail ("XPTY0004", "Map constructor key must evaluate to a single atomic value", NONE)
                val v = eval ve
              in
                if Xdm.mapContains (accMap, k) then
                  XPathAst.fail ("XQDY0137", "Duplicate key in map constructor", NONE)
                else
                  Xdm.mapPut (accMap, k, v)
              end
          in
            Xdm.singleton (Xdm.Map (List.foldl addEntry Xdm.mapEmpty entries))
          end

      | XPathAst.EArraySquare es =>
          Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map eval es)))

      | XPathAst.EArrayCurly NONE =>
          Xdm.singleton (Xdm.Array Xdm.arrayEmpty)

      | XPathAst.EArrayCurly (SOME e) =>
          let val items = Xdm.toList (eval e)
          in Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map Xdm.singleton items))) end
    end

  fun compile (sc as XPathContext.Stat s, src : string) : XPathContext.compiled =
    let
      val ast = XPathParser.parseExprWith (sc, src)
    in
      XPathContext.Compiled {
        expr = ast,
        namespaces = #namespaces s,
        defaultElementNs = #defaultElementNs s,
        defaultFunctionNs = #defaultFunctionNs s,
        baseUri = #baseUri s,
        defaultCollation = #defaultCollation s,
        staticFunctions = #staticFunctions s
      }
    end

  fun evaluate (dc : XPathContext.dyn, comp as XPathContext.Compiled c) : Xdm.seq =
    let
      val execCtx = XPathContext.prepareForEval (dc, comp)
    in
      evalExpr (execCtx, #expr c)
    end
end
