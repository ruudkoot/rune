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
end
