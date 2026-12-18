(* Complete W3C MathML 3.0 (Presentation, Strict & Pragmatic Content, and
   Parallel Markup), MathML Core, and MathML 4.0 abstract syntax tree, length
   units, enclosure notations, and profile definitions.

   Area: XML and Web

   See also: `MATHML_OP_DICT`, `MATHML_XML`, `MATHML_CONTENT`, `MATHML_VALIDATE` *)
signature MATHML_TYPES =
sig
  (* Normative W3C MathML namespace URI (`"http://www.w3.org/1998/Math/MathML"`).

     Example: `MathmlTypes.nsMathml = "http://www.w3.org/1998/Math/MathML"` *)
  val nsMathml : string

  (* Specification profile controlling parsing, normalization, and validation. *)
  datatype profile =
      MathmlCore
    | Mathml3Presentation
    | Mathml3StrictContent
    | Mathml3Full
    | Mathml4

  (* `<math display="...">` block vs inline display mode. *)
  datatype display_mode = Inline | Block

  (* Bidirectional layout direction (`dir="ltr"` / `dir="rtl"`). *)
  datatype direction = Ltr | Rtl

  (* Linebreaking overflow mode on `<math overflow="...">`. *)
  datatype overflow_mode = Linebreak | Scroll | Elide | Truncate | Scale

  (* MathML length / unit expression (MathML 3.0 section 2.1.5.2). *)
  datatype length =
      Em of real
    | Ex of real
    | Px of real
    | In of real
    | Cm of real
    | Mm of real
    | Pt of real
    | Pc of real
    | Percent of real
    | NamedSpace of string
    | Unitless of real

  (* `<mpadded>` pseudo-unit reference dimension. *)
  datatype mpadded_ref = RefWidth | RefHeight | RefDepth

  (* `<mpadded>` signed absolute or relative dimension adjustment. *)
  type mpadded_dim = {
    relative : int, (* ~1 = '-', 0 = absolute, 1 = '+' *)
    value : length,
    refDim : mpadded_ref option
  }

  (* Horizontal alignment used in `<mfrac>`, `<mtable>`, and `<mstack>`. *)
  datatype halign = AlignLeft | AlignCenter | AlignRight

  (* Vertical alignment used in `<mtable>`, `<mtr>`, and `<mtd>`. *)
  datatype valign = VAlignTop | VAlignBottom | VAlignCenter | VAlignBaseline | VAlignAxis

  (* Border or grid line style (`none`, `solid`, `dashed`). *)
  datatype line_style = LineNone | LineSolid | LineDashed

  (* All 19 W3C MathML 3.0 `<menclose notation="...">` values. *)
  datatype enclosure_notation =
      EnclLongdiv
    | EnclActuarial
    | EnclPhasorangle
    | EnclRadical
    | EnclBox
    | EnclRoundedbox
    | EnclCircle
    | EnclLeft
    | EnclRight
    | EnclTop
    | EnclBottom
    | EnclUpdiagonalstrike
    | EnclDowndiagonalstrike
    | EnclVerticalstrike
    | EnclHorizontalstrike
    | EnclNortheastarrow
    | EnclMadruwb
    | EnclUpdiagonalarrow
    | EnclCustom of string

  (* All 10 W3C MathML 3.0 section 3.6.2 `<mlongdiv longdivstyle="...">` styles. *)
  datatype longdiv_style =
      LdLeftTop
    | LdStackedRightRight
    | LdMediumStackedRightRight
    | LdShortStackedRightRight
    | LdRightTop
    | LdLeftSlashRight
    | LdLeftParenRight
    | LdColonRightEqRight
    | LdStackedLeftLeft
    | LdStackedLeftLineTop

  (* Global & presentation attributes shared across MathML elements. *)
  type common_attrs = {
    id : string option,
    xref : string option,
    class : string option,
    style : string option,
    href : string option,
    dir : direction option,
    mathcolor : string option,
    mathbackground : string option,
    mathsize : length option,
    mathvariant : MathmlOpDict.math_variant option,
    displaystyle : bool option,
    scriptlevel : string option,
    intent : string option,
    arg : string option,
    extraAttrs : (string * string) list
  }

  (* Empty default `common_attrs`. *)
  val emptyAttrs : common_attrs

  (* Embedded token inline content (`<mi>`, `<mn>`, `<mo>`, `<mtext>`, `<ms>`). *)
  datatype token_part =
      TokText of string
    | TokGlyph of {src : string option, alt : string, width : length option, height : length option, valign : length option}
    | TokAlignMark of string

  (* `<mo>` operator-specific attributes overriding Operator Dictionary defaults. *)
  type mo_attrs = {
    form : MathmlOpDict.form option,
    fence : bool option,
    separator : bool option,
    lspace : length option,
    rspace : length option,
    stretchy : bool option,
    symmetric : bool option,
    maxsize : length option,
    minsize : length option,
    largeop : bool option,
    movablelimits : bool option,
    accent : bool option,
    linebreak : string option
  }

  (* Empty default `mo_attrs`. *)
  val emptyMoAttrs : mo_attrs

  (* `<mtable>` formatting attributes. *)
  type mtable_attrs = {
    align : string option,
    rowalign : valign list,
    columnalign : halign list,
    rowspacing : length list,
    columnspacing : length list,
    rowlines : line_style list,
    columnlines : line_style list,
    frame : line_style,
    framespacing : (length * length) option,
    equalrows : bool,
    equalcolumns : bool,
    displaystyle : bool option,
    side : string option
  }

  (* Empty default `mtable_attrs`. *)
  val emptyMtableAttrs : mtable_attrs

  (* `<cn>` Content MathML numeric type (Strict & Pragmatic). *)
  datatype cn_type =
      CnInteger
    | CnReal
    | CnDouble
    | CnHexDouble
    | CnRational
    | CnComplexCartesian
    | CnComplexPolar
    | CnENotation
    | CnConstant
    | CnCustom of string

  (* Annotation child of `<semantics>`. *)
  datatype annotation =
      AnnotationText of {encoding : string option, cd : string option, name : string option, src : string option, body : string}
    | AnnotationXml of {encoding : string option, cd : string option, name : string option, src : string option, children : Xml.node list}

  (* Unified MathML AST covering ALL 36 Presentation elements, Strict & Pragmatic
     Content MathML, and `<semantics>` Parallel Markup. *)
  datatype node =
      (* ---- Presentation Tokens (6) ---- *)
      Mi of {attrs : common_attrs, parts : token_part list}
    | Mn of {attrs : common_attrs, parts : token_part list}
    | Mo of {attrs : common_attrs, moAttrs : mo_attrs, parts : token_part list}
    | Mtext of {attrs : common_attrs, parts : token_part list}
    | Mspace of {attrs : common_attrs, width : length option, height : length option, depth : length option, linebreak : string option}
    | Ms of {attrs : common_attrs, lquote : string option, rquote : string option, parts : token_part list}
    (* ---- Presentation General Layout (10) ---- *)
    | Mrow of {attrs : common_attrs, children : node list}
    | Mfrac of {attrs : common_attrs, num : node, den : node, linethickness : length option, numalign : halign option, denomalign : halign option, bevelled : bool}
    | Msqrt of {attrs : common_attrs, children : node list}
    | Mroot of {attrs : common_attrs, base : node, index : node}
    | Mstyle of {attrs : common_attrs, children : node list}
    | Merror of {attrs : common_attrs, children : node list}
    | Mpadded of {attrs : common_attrs, width : mpadded_dim option, height : mpadded_dim option, depth : mpadded_dim option, lspace : mpadded_dim option, voffset : mpadded_dim option, children : node list}
    | Mphantom of {attrs : common_attrs, children : node list}
    | Mfenced of {attrs : common_attrs, openDelim : string, closeDelim : string, separators : string, children : node list}
    | Menclose of {attrs : common_attrs, notations : enclosure_notation list, children : node list}
    (* ---- Presentation Scripts & Limits (7) ---- *)
    | Msub of {attrs : common_attrs, base : node, sub : node, subscriptshift : length option}
    | Msup of {attrs : common_attrs, base : node, sup : node, superscriptshift : length option}
    | Msubsup of {attrs : common_attrs, base : node, sub : node, sup : node, subscriptshift : length option, superscriptshift : length option}
    | Munder of {attrs : common_attrs, base : node, under : node, accentunder : bool option}
    | Mover of {attrs : common_attrs, base : node, over : node, accent : bool option}
    | Munderover of {attrs : common_attrs, base : node, under : node, over : node, accent : bool option, accentunder : bool option}
    | Mmultiscripts of {attrs : common_attrs, base : node, postScripts : (node option * node option) list, preScripts : (node option * node option) list}
    (* ---- Presentation Tables & Alignment (5) ---- *)
    | Mtable of {attrs : common_attrs, tableAttrs : mtable_attrs, rows : mtable_row list}
    | Maligngroup of {attrs : common_attrs, groupalign : string option}
    | Malignmark of {attrs : common_attrs, edge : string option}
    (* ---- Presentation Elementary Math (MathML 3.0 section 3.6, 7 elements) ---- *)
    | Mstack of {attrs : common_attrs, stackalign : string option, charalign : string option, position : int option, children : node list}
    | Mlongdiv of {attrs : common_attrs, longdivstyle : longdiv_style, divisor : node, result : node, stackRows : node list}
    | Msgroup of {attrs : common_attrs, position : int option, shift : int option, children : node list}
    | Msrow of {attrs : common_attrs, position : int option, children : node list}
    | Mscarries of {attrs : common_attrs, position : int option, location : string option, crossout : string option, children : node list}
    | Mscarry of {attrs : common_attrs, location : string option, crossout : string option, children : node list}
    | Msline of {attrs : common_attrs, position : int option, length : int option, mslineThickness : length option}
    (* ---- Presentation Enlivening (1) ---- *)
    | Maction of {attrs : common_attrs, actiontype : string, selection : int, children : node list}
    (* ---- Content MathML (Strict + Pragmatic, MathML 3.0 Ch. 4) ---- *)
    | Cn of {attrs : common_attrs, cnType : cn_type, base : int option, parts : string list}
    | Ci of {attrs : common_attrs, ciType : string option, name : string}
    | Cs of {attrs : common_attrs, value : string}
    | Csymbol of {attrs : common_attrs, cd : string option, name : string}
    | Capply of {attrs : common_attrs, operator : node, qualifiers : content_qualifier list, args : node list}
    | Cbind of {attrs : common_attrs, operator : node, bvars : bvar list, qualifiers : content_qualifier list, body : node}
    | Cshare of {attrs : common_attrs, href : string}
    | Cerror of {attrs : common_attrs, operator : node, args : node list}
    | Cbytes of {attrs : common_attrs, data : Word8Vector.vector}
    | Cbuiltin of {attrs : common_attrs, name : string} (* Pragmatic empty operator/constant element, e.g. <plus/>, <sin/>, <pi/> *)
    | Ccontainer of {attrs : common_attrs, kind : string, qualifiers : content_qualifier list, items : node list} (* <set>, <list>, <interval>, <vector>, <matrix>, <matrixrow>, <lambda>, <piecewise>, <piece>, <otherwise>, <declare>, <reln>, <fn> *)
    (* ---- Parallel Markup & Mixing (MathML 3.0 Ch. 5) ---- *)
    | Semantics of {attrs : common_attrs, body : node, annotations : annotation list}
    (* ---- Lossless Foreign / Unknown Element ---- *)
    | RawElem of Xml.element

  (* Row element inside an `<mtable>` (`<mtr>` or `<mlabeledtr>`). *)
  and mtable_row =
      Mtr of {attrs : common_attrs, cells : mtable_cell list}
    | Mlabeledtr of {attrs : common_attrs, label : mtable_cell, cells : mtable_cell list}

  (* Cell element (`<mtd>`) inside a table row. *)
  and mtable_cell =
      Mtd of {attrs : common_attrs, rowspan : int, columnspan : int, rowalign : valign option, columnalign : halign option, children : node list}

  (* Bound variable declaration (`<bvar>`) for Content MathML `<bind>` and `<apply>`. *)
  and bvar =
      Bvar of {attrs : common_attrs, var : node, degree : node option}

  (* Qualifier child of a Pragmatic Content MathML `<apply>` or `<bind>`. *)
  and content_qualifier =
      QualBvar of bvar
    | QualLowlimit of node
    | QualUplimit of node
    | QualDegree of node
    | QualLogbase of node
    | QualCondition of node
    | QualDomainOfApp of node
    | QualMomentAbout of node
    | QualInterval of node * node

  (* Complete `<math>` document root. *)
  type document = {
    display : display_mode,
    dir : direction option,
    maxwidth : length option,
    overflow : overflow_mode option,
    alttext : string option,
    altimg : string option,
    cdgroup : string option,
    attrs : common_attrs,
    body : node list,
    xmlDoc : Xml.document option
  }

  (* ---- Attribute, Length, and Text Helpers ---- *)

  (* `parseLength s` parses a MathML length (`em`, `ex`, `px`, `in`, `cm`, `mm`, `pt`, `pc`, `%`, namedspace, or unitless number).

     Example: `case MathmlTypes.parseLength "1.5em" of SOME (MathmlTypes.Em _) => true | _ => false` *)
  val parseLength : string -> length option

  (* `formatLength l` formats `l` back to canonical MathML syntax. *)
  val formatLength : length -> string

  (* `lengthToPt {emPt, exPt, refPt} l` resolves `l` into typographic points (`1 in = 72 pt`, `1 px = 0.75 pt`). *)
  val lengthToPt : {emPt : real, exPt : real, refPt : real} -> length -> real

  (* `parseMpaddedDim s` parses a MathML `<mpadded>` pseudo-unit dimension (e.g., `"+0.5em"`, `"2width"`, `"+1height"`). *)
  val parseMpaddedDim : string -> mpadded_dim option

  (* `formatMpaddedDim d` formats `d` as an `<mpadded>` attribute string. *)
  val formatMpaddedDim : mpadded_dim -> string

  (* `parseEnclosure s` parses a single `<menclose>` notation keyword. *)
  val parseEnclosure : string -> enclosure_notation

  (* `enclosureToString e` formats an `<menclose>` notation keyword. *)
  val enclosureToString : enclosure_notation -> string

  (* `parseLongdivStyle s` parses a `<mlongdiv longdivstyle="...">` keyword. *)
  val parseLongdivStyle : string -> longdiv_style

  (* `longdivStyleToString s` formats a `longdiv_style` keyword. *)
  val longdivStyleToString : longdiv_style -> string

  (* `tokenText parts` concatenates all text and `<mglyph alt>` segments in `parts`. *)
  val tokenText : token_part list -> string

  (* `attrsOf n` returns the `common_attrs` of `n` (or `emptyAttrs` for `RawElem`). *)
  val attrsOf : node -> common_attrs
end
