(* Shared XPath 3.1 evaluation core exported for lib/xsd, lib/xquery and
   lib/xslt (docs/plans/lib/xml-part2.md, M6). *)

(* Implements: XPATH_EVAL *)
structure XPathEval :> XPATH_EVAL =
struct
  datatype occurrence = datatype XPathAst.occurrence
  datatype kind_test = datatype XPathAst.kind_test
  datatype item_type = datatype XPathAst.item_type
  type sequence_type = XPathAst.sequence_type

  val matchItemType = XPathCore.matchItemType
  val matchSequenceType = XPathCore.matchSequenceType
  val coerceSequenceType = XPathCore.coerceSequenceType
  val atomize = XPathCore.atomize
  val ebv = XPathCore.ebv
  val stringValueOfItem = XPathCore.stringValueOfItem
  val valueCompare = XPathCore.valueCompare
  val generalCompare = XPathCore.generalCompare
  val deepEqual = XPathCore.deepEqual
  val sortDocumentOrder = XPathCore.sortDocumentOrder
  val compareWithCollation = XPathCore.compareWithCollation

  fun callBuiltin {name, args, ctx} =
    XPathFo.callBuiltin (XPathRep.unwrapDynamic ctx, name, args)

  fun lookupBuiltin (name, arity) =
    Option.map
      (fn bf => fn (ctx, args) => bf (XPathRep.unwrapDynamic ctx, args))
      (XPathFo.lookupBuiltin (name, arity))

  val parseSequenceType = XPathParser.parseSequenceType
  val evaluateAxis = XPathCore.evaluateAxis

  datatype template_part = datatype XPathAst.template_part

  fun evalArith (ctx : XPath.dynamic_context) (opName : string, s1 : Xdm.seq, s2 : Xdm.seq) : Xdm.seq =
    let
      val XPathContext.Dyn d = XPathRep.unwrapDynamic ctx
      val opKind =
        case opName of
          "+" => XPathAst.OpAdd
        | "-" => XPathAst.OpSub
        | "*" => XPathAst.OpMul
        | "div" => XPathAst.OpDiv
        | "idiv" => XPathAst.OpIdiv
        | "mod" => XPathAst.OpMod
        | _ => XPathAst.fail ("XPST0003", "Unknown arithmetic operator '" ^ opName ^ "'", NONE)
    in
      XPathCore.evalArith (#implicitTz d, opKind, s1, s2)
    end

  fun evalUnary (opName : string, s : Xdm.seq) : Xdm.seq =
    case opName of
      "+" => XPathCore.evalUnary (true, s)
    | "-" => XPathCore.evalUnary (false, s)
    | _ => XPathAst.fail ("XPST0003", "Unknown unary operator '" ^ opName ^ "'", NONE)

  fun combineNodes (opName : string, s1 : Xdm.seq, s2 : Xdm.seq) : Xdm.seq =
    let
      val opKind =
        case opName of
          "union" => XPathAst.CombUnion
        | "|" => XPathAst.CombUnion
        | "intersect" => XPathAst.CombIntersect
        | "except" => XPathAst.CombExcept
        | _ => XPathAst.fail ("XPST0003", "Unknown node-set operator '" ^ opName ^ "'", NONE)
    in
      XPathCore.combineNodes (opKind, s1, s2)
    end

  val parseValueTemplate = XPathCore.parseValueTemplate

  fun jsonToXdm (v : Json.value) : Xdm.seq =
    XPathFo.jsonValToXdm ("use-first", v)
end
