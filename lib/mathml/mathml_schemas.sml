(* Embedded normative W3C MathML Core, MathML 3.0 Presentation, Strict Content,
   Full MathML 3.0, and MathML 4.0 RELAX NG Compact (.rnc) schemas compiled
   lazily on demand via lib/relaxng (docs/plans/lib/mathml.md, M7). *)
structure MathmlSchemas =
struct
  val coreRnc : string = String.concat [
    "default namespace = \"http://www.w3.org/1998/Math/MathML\"\n",
    "start = math\n",
    "anyAttr = attribute * { text }\n",
    "commonAttr = (attribute id { text } | attribute class { text } | attribute style { text } | attribute href { text } | attribute dir { \"ltr\" | \"rtl\" } | attribute mathcolor { text } | attribute mathbackground { text } | attribute mathsize { text } | attribute mathvariant { text } | attribute displaystyle { \"true\" | \"false\" } | attribute scriptlevel { text } | attribute intent { text } | attribute arg { text } | anyAttr)*\n",
    "math = element math { commonAttr, pres* }\n",
    "tokBody = (text | element mglyph { commonAttr, empty })*\n",
    "pres = mi | mn | mo | mtext | mspace | ms | mrow | mfrac | msqrt | mroot | mstyle | merror | mpadded | mphantom | msub | msup | msubsup | munder | mover | munderover | mmultiscripts | mtable | semantics\n",
    "mi = element mi { commonAttr, tokBody }\n",
    "mn = element mn { commonAttr, tokBody }\n",
    "mo = element mo { commonAttr, tokBody }\n",
    "mtext = element mtext { commonAttr, tokBody }\n",
    "mspace = element mspace { commonAttr, empty }\n",
    "ms = element ms { commonAttr, tokBody }\n",
    "mrow = element mrow { commonAttr, pres* }\n",
    "mfrac = element mfrac { commonAttr, pres, pres }\n",
    "msqrt = element msqrt { commonAttr, pres* }\n",
    "mroot = element mroot { commonAttr, pres, pres }\n",
    "mstyle = element mstyle { commonAttr, pres* }\n",
    "merror = element merror { commonAttr, pres* }\n",
    "mpadded = element mpadded { commonAttr, pres* }\n",
    "mphantom = element mphantom { commonAttr, pres* }\n",
    "msub = element msub { commonAttr, pres, pres }\n",
    "msup = element msup { commonAttr, pres, pres }\n",
    "msubsup = element msubsup { commonAttr, pres, pres, pres }\n",
    "munder = element munder { commonAttr, pres, pres }\n",
    "mover = element mover { commonAttr, pres, pres }\n",
    "munderover = element munderover { commonAttr, pres, pres, pres }\n",
    "noneOrPres = pres | element none { commonAttr, empty }\n",
    "mmultiscripts = element mmultiscripts { commonAttr, pres, (noneOrPres, noneOrPres)*, (element mprescripts { commonAttr, empty }, (noneOrPres, noneOrPres)*)? }\n",
    "mtable = element mtable { commonAttr, mtr* }\n",
    "mtr = element mtr { commonAttr, mtd* }\n",
    "mtd = element mtd { commonAttr, pres* }\n",
    "semantics = element semantics { commonAttr, pres, (annotation | annotationXml)* }\n",
    "annotation = element annotation { commonAttr, text }\n",
    "annotationXml = element annotation-xml { commonAttr, anyXml* }\n",
    "anyXml = element * { attribute * { text }*, (text | anyXml)* } | text\n"
  ]

  val strictContentRnc : string = String.concat [
    "default namespace = \"http://www.w3.org/1998/Math/MathML\"\n",
    "start = math\n",
    "anyAttr = attribute * { text }\n",
    "math = element math { anyAttr*, cexpr* }\n",
    "cexpr = cn | ci | cs | csymbol | apply | bind | share | cerror | cbytes | semantics\n",
    "cn = element cn { anyAttr*, text }\n",
    "ci = element ci { anyAttr*, text }\n",
    "cs = element cs { anyAttr*, text }\n",
    "csymbol = element csymbol { anyAttr*, text }\n",
    "apply = element apply { anyAttr*, cexpr, cexpr* }\n",
    "bvar = element bvar { anyAttr*, ci }\n",
    "bind = element bind { anyAttr*, cexpr, bvar+, cexpr }\n",
    "share = element share { anyAttr*, empty }\n",
    "cerror = element cerror { anyAttr*, csymbol, cexpr* }\n",
    "cbytes = element cbytes { anyAttr*, text }\n",
    "semantics = element semantics { anyAttr*, cexpr, (annotation | annotationXml)* }\n",
    "annotation = element annotation { anyAttr*, text }\n",
    "annotationXml = element annotation-xml { anyAttr*, anyXml* }\n",
    "anyXml = element * { attribute * { text }*, (text | anyXml)* } | text\n"
  ]

  val fullMathmlRnc : string = String.concat [
    "default namespace = \"http://www.w3.org/1998/Math/MathML\"\n",
    "start = math\n",
    "anyAttr = attribute * { text }\n",
    "math = element math { anyAttr*, expr* }\n",
    "expr = pres | cexpr | semantics\n",
    "tokBody = (text | element mglyph { anyAttr*, empty } | element malignmark { anyAttr*, empty })*\n",
    "pres = element mi { anyAttr*, tokBody } | element mn { anyAttr*, tokBody } | element mo { anyAttr*, tokBody } | element mtext { anyAttr*, tokBody } | element mspace { anyAttr*, empty } | element ms { anyAttr*, tokBody } | element mrow { anyAttr*, expr* } | element mfrac { anyAttr*, expr, expr } | element msqrt { anyAttr*, expr* } | element mroot { anyAttr*, expr, expr } | element mstyle { anyAttr*, expr* } | element merror { anyAttr*, expr* } | element mpadded { anyAttr*, expr* } | element mphantom { anyAttr*, expr* } | element mfenced { anyAttr*, expr* } | element menclose { anyAttr*, expr* } | element msub { anyAttr*, expr, expr } | element msup { anyAttr*, expr, expr } | element msubsup { anyAttr*, expr, expr, expr } | element munder { anyAttr*, expr, expr } | element mover { anyAttr*, expr, expr } | element munderover { anyAttr*, expr, expr, expr } | mmultiscripts | mtable | element maligngroup { anyAttr*, empty } | element malignmark { anyAttr*, empty } | mstack | mlongdiv | element msgroup { anyAttr*, expr* } | element msrow { anyAttr*, expr* } | element mscarries { anyAttr*, expr* } | element mscarry { anyAttr*, expr* } | element msline { anyAttr*, empty } | element maction { anyAttr*, expr* }\n",
    "noneOrExpr = expr | element none { anyAttr*, empty }\n",
    "mmultiscripts = element mmultiscripts { anyAttr*, expr, (noneOrExpr, noneOrExpr)*, (element mprescripts { anyAttr*, empty }, (noneOrExpr, noneOrExpr)*)? }\n",
    "mtable = element mtable { anyAttr*, (mtr | mlabeledtr)* }\n",
    "mtr = element mtr { anyAttr*, mtd* }\n",
    "mlabeledtr = element mlabeledtr { anyAttr*, mtd, mtd* }\n",
    "mtd = element mtd { anyAttr*, expr* }\n",
    "mstack = element mstack { anyAttr*, expr* }\n",
    "mlongdiv = element mlongdiv { anyAttr*, expr, expr, expr+ }\n",
    "cexpr = element cn { anyAttr*, (text | element sep { empty })* } | element ci { anyAttr*, (text | pres)* } | element cs { anyAttr*, text } | element csymbol { anyAttr*, (text | pres)* } | element apply { anyAttr*, expr, (qual | expr)* } | element bind { anyAttr*, expr, qual*, expr } | element share { anyAttr*, empty } | element cerror { anyAttr*, expr, expr* } | element cbytes { anyAttr*, text } | cbuiltin | ccontainer\n",
    "qual = element bvar { anyAttr*, expr, (element degree { anyAttr*, expr })? } | element lowlimit { anyAttr*, expr } | element uplimit { anyAttr*, expr } | element degree { anyAttr*, expr } | element logbase { anyAttr*, expr } | element condition { anyAttr*, expr } | element domainofapplication { anyAttr*, expr } | element momentabout { anyAttr*, expr }\n",
    "cbuiltin = element plus|minus|times|divide|power|root|quotient|rem|factorial|abs|conjugate|arg|real|imaginary|floor|ceiling|gcd|lcm|max|min|and|or|xor|not|implies|equivalent|forall|exists|eq|neq|gt|lt|geq|leq|approx|factorof|sin|cos|tan|sec|csc|cot|sinh|cosh|tanh|sech|csch|coth|arcsin|arccos|arctan|arccosh|arccot|arccoth|arccsc|arccsch|arcsec|arcsech|arcsinh|arctanh|exp|ln|log|int|diff|partialdiff|divergence|grad|curl|laplacian|limit|tendsto|union|intersect|in|notin|subset|prsubset|notsubset|notprsubset|setdiff|card|cartesianproduct|sum|product|compose|ident|domain|codomain|image|inverse|determinant|transpose|selector|vectorproduct|scalarproduct|outerproduct|mean|sdev|variance|median|mode|moment|integers|reals|rationals|naturalnumbers|complexes|primes|exponentiale|imaginaryi|notanumber|true|false|emptyset|pi|eulergamma|infinity { anyAttr*, empty }\n",
    "ccontainer = element set|list|interval|vector|matrix|matrixrow|lambda|piecewise|piece|otherwise|declare|reln|fn { anyAttr*, (qual | expr)* }\n",
    "semantics = element semantics { anyAttr*, expr, (annotation | annotationXml)* }\n",
    "annotation = element annotation { anyAttr*, text }\n",
    "annotationXml = element annotation-xml { anyAttr*, anyXml* }\n",
    "anyXml = element * { attribute * { text }*, (text | anyXml)* } | text\n"
  ]

  val coreCache : RelaxNg.schema option ref = ref NONE
  val strictCache : RelaxNg.schema option ref = ref NONE
  val fullCache : RelaxNg.schema option ref = ref NONE

  fun getSchema (prof : MathmlTypes.profile) : RelaxNg.schema =
    let
      fun load (r, rnc) =
        case !r of
          SOME s => s
        | NONE => let val s = RelaxNg.compileCompactString RngConfig.default rnc in r := SOME s; s end
    in
      case prof of
        MathmlTypes.MathmlCore => load (coreCache, coreRnc)
      | MathmlTypes.Mathml3StrictContent => load (strictCache, strictContentRnc)
      | _ => load (fullCache, fullMathmlRnc)
    end
end
