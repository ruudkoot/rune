(* W3C MathML 3.0 Chapter 4 Content MathML engine: OpenMath 2.0 Content
   Dictionary registry, cycle-safe `<share>` expansion, normative section 4.6
   Pragmatic-to-Strict (`toStrict`) and Strict-to-Pragmatic (`fromStrict`)
   rewrites, W3C `ctop` Content-to-Presentation rendering (`toPresentation`),
   and algebraic Presentation-to-Content lifting.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_EVAL`, `MATHML_XML` *)
signature MATHML_CONTENT =
sig
  (* `openMathSymbol pragmaticName` returns the normative OpenMath 2.0 `(cd, name)` pair for MathML 3.0 Pragmatic element `pragmaticName`.

     Example: `MathmlContent.openMathSymbol "plus" = SOME ("arith1", "plus")` *)
  val openMathSymbol : string -> (string * string) option

  (* `pragmaticName (cd, name)` maps an OpenMath 2.0 `(cd, name)` pair back to its MathML 3.0 Pragmatic element name, if one exists.

     Example: `MathmlContent.pragmaticName ("transc1", "sin") = SOME "sin"` *)
  val pragmaticName : string * string -> string option

  (* `expandShares limits doc` resolves all `<share href="#id"/>` references in `doc` with cycle detection and `maxShareExpansions` cap.

     Raises: `MathmlError.Error` (`ShareCycle`, `ContentError`, or `LimitExceeded`) on cycles, dangling targets, or exponential DAG bombs. *)
  val expandShares : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document

  (* `toStrict limits node` applies the normative MathML 3.0 section 4.6 Pragmatic-to-Strict rewrite to `node`. *)
  val toStrict : MathmlLimits.limits -> MathmlTypes.node -> MathmlTypes.node

  (* `documentToStrict limits doc` expands `<share>` references and rewrites every Content MathML node in `doc` to Strict Content MathML. *)
  val documentToStrict : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document

  (* `fromStrict node` converts Strict Content MathML (`<csymbol cd="...">`, `<bind>`, etc.) back to idiomatic Pragmatic Content MathML where applicable. *)
  val fromStrict : MathmlTypes.node -> MathmlTypes.node

  (* `toPresentation limits node` renders a Strict or Pragmatic Content MathML node into Presentation MathML following W3C `ctop` rules. *)
  val toPresentation : MathmlLimits.limits -> MathmlTypes.node -> MathmlTypes.node

  (* `documentToPresentation limits doc` converts every Content MathML root expression in `doc` to Presentation MathML. *)
  val documentToPresentation : MathmlLimits.limits -> MathmlTypes.document -> MathmlTypes.document

  (* `liftFromPresentation node` lifts common algebraic Presentation MathML (`<mi>`, `<mn>`, `<mfrac>`, `<msup>`, `<msqrt>`, `<mroot>`, infix `+ - * = < >`) into Content MathML. *)
  val liftFromPresentation : MathmlTypes.node -> MathmlTypes.node option
end
