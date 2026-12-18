(* Ergonomic combinator DSL for programmatic authoring of Presentation MathML,
   Content MathML, Parallel Markup (`<semantics>`), and MathML 4.0 `intent`
   annotations.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_XML`, `MATHML_INTENT` *)
signature MATHML_BUILD =
sig
  (* `math display children` builds a `<math>` document with display mode `display`. *)
  val math : MathmlTypes.display_mode -> MathmlTypes.node list -> MathmlTypes.document

  (* `mi s` builds `<mi>s</mi>`. *)
  val mi : string -> MathmlTypes.node

  (* `mn s` builds `<mn>s</mn>`. *)
  val mn : string -> MathmlTypes.node

  (* `mo s` builds `<mo>s</mo>`. *)
  val mo : string -> MathmlTypes.node

  (* `mtext s` builds `<mtext>s</mtext>`. *)
  val mtext : string -> MathmlTypes.node

  (* `mspace width` builds `<mspace width="..."/>`. *)
  val mspace : MathmlTypes.length -> MathmlTypes.node

  (* `mrow children` builds `<mrow>...</mrow>`. *)
  val mrow : MathmlTypes.node list -> MathmlTypes.node

  (* `mfrac (num, den)` builds `<mfrac>num den</mfrac>`. *)
  val mfrac : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `msqrt children` builds `<msqrt>...</msqrt>`. *)
  val msqrt : MathmlTypes.node list -> MathmlTypes.node

  (* `mroot (base, index)` builds `<mroot>base index</mroot>`. *)
  val mroot : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `msub (base, sub)` builds `<msub>base sub</msub>`. *)
  val msub : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `msup (base, sup)` builds `<msup>base sup</msup>`. *)
  val msup : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `msubsup (base, sub, sup)` builds `<msubsup>base sub sup</msubsup>`. *)
  val msubsup : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `munder (base, under)` builds `<munder>base under</munder>`. *)
  val munder : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `mover (base, over)` builds `<mover>base over</mover>`. *)
  val mover : MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `munderover (base, under, over)` builds `<munderover>base under over</munderover>`. *)
  val munderover : MathmlTypes.node * MathmlTypes.node * MathmlTypes.node -> MathmlTypes.node

  (* `mfenced {openDelim, closeDelim, separators} items` builds `<mfenced>...</mfenced>`. *)
  val mfenced : {openDelim : string, closeDelim : string, separators : string} -> MathmlTypes.node list -> MathmlTypes.node

  (* `menclose notations children` builds `<menclose notation="...">...</menclose>`. *)
  val menclose : MathmlTypes.enclosure_notation list -> MathmlTypes.node list -> MathmlTypes.node

  (* `mtable rows` builds an `<mtable>` from a 2D list of cell nodes. *)
  val mtable : MathmlTypes.node list list -> MathmlTypes.node

  (* `cnInt n` builds Content MathML `<cn type="integer">n</cn>`. *)
  val cnInt : IntInf.int -> MathmlTypes.node

  (* `cnReal x` builds Content MathML `<cn>x</cn>`. *)
  val cnReal : real -> MathmlTypes.node

  (* `ci name` builds Content MathML `<ci>name</ci>`. *)
  val ci : string -> MathmlTypes.node

  (* `csymbol {cd, name}` builds Strict Content MathML `<csymbol cd="cd">name</csymbol>`. *)
  val csymbol : {cd : string, name : string} -> MathmlTypes.node

  (* `cbuiltin name` builds Pragmatic Content MathML `<name/>` (e.g., `"plus"`, `"sin"`, `"pi"`). *)
  val cbuiltin : string -> MathmlTypes.node

  (* `capply (opNode, args)` builds Content MathML `<apply>opNode args...</apply>`. *)
  val capply : MathmlTypes.node * MathmlTypes.node list -> MathmlTypes.node

  (* `semantics (body, annotations)` builds `<semantics>` parallel markup. *)
  val semantics : MathmlTypes.node * MathmlTypes.annotation list -> MathmlTypes.node

  (* `withIntent intent node` attaches MathML 4.0 `intent="..."` to `node`. *)
  val withIntent : string -> MathmlTypes.node -> MathmlTypes.node

  (* `withArg argName node` attaches MathML 4.0 `arg="..."` to `node`. *)
  val withArg : string -> MathmlTypes.node -> MathmlTypes.node

  (* `withColor color node` attaches `mathcolor="..."` to `node`. *)
  val withColor : string -> MathmlTypes.node -> MathmlTypes.node

  (* `withVariant v node` attaches `mathvariant="..."` to `node`. *)
  val withVariant : MathmlOpDict.math_variant -> MathmlTypes.node -> MathmlTypes.node
end
