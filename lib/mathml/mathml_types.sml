(* MathmlTypes: Full W3C MathML 3.0, MathML Core, and MathML 4.0 AST, length
   units, <mpadded> pseudo-units, <menclose> notations, and <mlongdiv> styles
   (docs/plans/lib/mathml.md, M2).

   Implements: MATHML_TYPES *)
structure MathmlTypes :> MATHML_TYPES =
struct
  val nsMathml = "http://www.w3.org/1998/Math/MathML"

  datatype profile =
      MathmlCore
    | Mathml3Presentation
    | Mathml3StrictContent
    | Mathml3Full
    | Mathml4

  datatype display_mode = Inline | Block
  datatype direction = Ltr | Rtl
  datatype overflow_mode = Linebreak | Scroll | Elide | Truncate | Scale

  datatype length =
      Em of real | Ex of real | Px of real | In of real | Cm of real
    | Mm of real | Pt of real | Pc of real | Percent of real
    | NamedSpace of string | Unitless of real

  datatype mpadded_ref = RefWidth | RefHeight | RefDepth

  type mpadded_dim = {
    relative : int,
    value : length,
    refDim : mpadded_ref option
  }

  datatype halign = AlignLeft | AlignCenter | AlignRight
  datatype valign = VAlignTop | VAlignBottom | VAlignCenter | VAlignBaseline | VAlignAxis
  datatype line_style = LineNone | LineSolid | LineDashed

  datatype enclosure_notation =
      EnclLongdiv | EnclActuarial | EnclPhasorangle | EnclRadical
    | EnclBox | EnclRoundedbox | EnclCircle | EnclLeft | EnclRight
    | EnclTop | EnclBottom | EnclUpdiagonalstrike | EnclDowndiagonalstrike
    | EnclVerticalstrike | EnclHorizontalstrike | EnclNortheastarrow
    | EnclMadruwb | EnclUpdiagonalarrow | EnclCustom of string

  datatype longdiv_style =
      LdLeftTop | LdStackedRightRight | LdMediumStackedRightRight
    | LdShortStackedRightRight | LdRightTop | LdLeftSlashRight
    | LdLeftParenRight | LdColonRightEqRight | LdStackedLeftLeft
    | LdStackedLeftLineTop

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

  val emptyAttrs : common_attrs = {
    id = NONE, xref = NONE, class = NONE, style = NONE, href = NONE,
    dir = NONE, mathcolor = NONE, mathbackground = NONE, mathsize = NONE,
    mathvariant = NONE, displaystyle = NONE, scriptlevel = NONE,
    intent = NONE, arg = NONE, extraAttrs = []
  }

  datatype token_part =
      TokText of string
    | TokGlyph of {src : string option, alt : string, width : length option, height : length option, valign : length option}
    | TokAlignMark of string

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

  val emptyMoAttrs : mo_attrs = {
    form = NONE, fence = NONE, separator = NONE, lspace = NONE, rspace = NONE,
    stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
    largeop = NONE, movablelimits = NONE, accent = NONE, linebreak = NONE
  }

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

  val emptyMtableAttrs : mtable_attrs = {
    align = NONE, rowalign = [], columnalign = [], rowspacing = [],
    columnspacing = [], rowlines = [], columnlines = [], frame = LineNone,
    framespacing = NONE, equalrows = false, equalcolumns = false,
    displaystyle = NONE, side = NONE
  }

  datatype cn_type =
      CnInteger | CnReal | CnDouble | CnHexDouble | CnRational
    | CnComplexCartesian | CnComplexPolar | CnENotation | CnConstant
    | CnCustom of string

  datatype annotation =
      AnnotationText of {encoding : string option, cd : string option, name : string option, src : string option, body : string}
    | AnnotationXml of {encoding : string option, cd : string option, name : string option, src : string option, children : Xml.node list}

  datatype node =
      Mi of {attrs : common_attrs, parts : token_part list}
    | Mn of {attrs : common_attrs, parts : token_part list}
    | Mo of {attrs : common_attrs, moAttrs : mo_attrs, parts : token_part list}
    | Mtext of {attrs : common_attrs, parts : token_part list}
    | Mspace of {attrs : common_attrs, width : length option, height : length option, depth : length option, linebreak : string option}
    | Ms of {attrs : common_attrs, lquote : string option, rquote : string option, parts : token_part list}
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
    | Msub of {attrs : common_attrs, base : node, sub : node, subscriptshift : length option}
    | Msup of {attrs : common_attrs, base : node, sup : node, superscriptshift : length option}
    | Msubsup of {attrs : common_attrs, base : node, sub : node, sup : node, subscriptshift : length option, superscriptshift : length option}
    | Munder of {attrs : common_attrs, base : node, under : node, accentunder : bool option}
    | Mover of {attrs : common_attrs, base : node, over : node, accent : bool option}
    | Munderover of {attrs : common_attrs, base : node, under : node, over : node, accent : bool option, accentunder : bool option}
    | Mmultiscripts of {attrs : common_attrs, base : node, postScripts : (node option * node option) list, preScripts : (node option * node option) list}
    | Mtable of {attrs : common_attrs, tableAttrs : mtable_attrs, rows : mtable_row list}
    | Maligngroup of {attrs : common_attrs, groupalign : string option}
    | Malignmark of {attrs : common_attrs, edge : string option}
    | Mstack of {attrs : common_attrs, stackalign : string option, charalign : string option, position : int option, children : node list}
    | Mlongdiv of {attrs : common_attrs, longdivstyle : longdiv_style, divisor : node, result : node, stackRows : node list}
    | Msgroup of {attrs : common_attrs, position : int option, shift : int option, children : node list}
    | Msrow of {attrs : common_attrs, position : int option, children : node list}
    | Mscarries of {attrs : common_attrs, position : int option, location : string option, crossout : string option, children : node list}
    | Mscarry of {attrs : common_attrs, location : string option, crossout : string option, children : node list}
    | Msline of {attrs : common_attrs, position : int option, length : int option, mslineThickness : length option}
    | Maction of {attrs : common_attrs, actiontype : string, selection : int, children : node list}
    | Cn of {attrs : common_attrs, cnType : cn_type, base : int option, parts : string list}
    | Ci of {attrs : common_attrs, ciType : string option, name : string}
    | Cs of {attrs : common_attrs, value : string}
    | Csymbol of {attrs : common_attrs, cd : string option, name : string}
    | Capply of {attrs : common_attrs, operator : node, qualifiers : content_qualifier list, args : node list}
    | Cbind of {attrs : common_attrs, operator : node, bvars : bvar list, qualifiers : content_qualifier list, body : node}
    | Cshare of {attrs : common_attrs, href : string}
    | Cerror of {attrs : common_attrs, operator : node, args : node list}
    | Cbytes of {attrs : common_attrs, data : Word8Vector.vector}
    | Cbuiltin of {attrs : common_attrs, name : string}
    | Ccontainer of {attrs : common_attrs, kind : string, qualifiers : content_qualifier list, items : node list}
    | Semantics of {attrs : common_attrs, body : node, annotations : annotation list}
    | RawElem of Xml.element

  and mtable_row =
      Mtr of {attrs : common_attrs, cells : mtable_cell list}
    | Mlabeledtr of {attrs : common_attrs, label : mtable_cell, cells : mtable_cell list}

  and mtable_cell =
      Mtd of {attrs : common_attrs, rowspan : int, columnspan : int, rowalign : valign option, columnalign : halign option, children : node list}

  and bvar =
      Bvar of {attrs : common_attrs, var : node, degree : node option}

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

  fun trim s = Ascii.trim s

  fun isValidAsciiReal (t : string) : bool =
    let
      val n = String.size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      fun checkExp i =
        if i >= n then true
        else if String.sub (t, i) = #"e" orelse String.sub (t, i) = #"E" then
          let
            val i1 =
              if i + 1 < n andalso (String.sub (t, i + 1) = #"+" orelse String.sub (t, i + 1) = #"-")
              then i + 2 else i + 1
            val i2 = scanDigits i1
          in i2 > i1 andalso i2 = n end
        else false
    in
      if n = 0 then false
      else
        let
          val i0 =
            if String.sub (t, 0) = #"+" orelse String.sub (t, 0) = #"-" then 1 else 0
          val i1 = scanDigits i0
          val hasInt = i1 > i0
        in
          if i1 < n andalso String.sub (t, i1) = #"." then
            let
              val i2 = scanDigits (i1 + 1)
              val hasFrac = i2 > i1 + 1
            in (hasInt orelse hasFrac) andalso checkExp i2 end
          else hasInt andalso checkExp i1
        end
    end

  fun parseRealAscii (s : string) : real option =
    let
      val t = trim s
    in
      if not (isValidAsciiReal t) then NONE
      else
        let
          val sml = String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) t
        in
          case Real.fromString sml of
            SOME x => if Real.isFinite x then SOME x else NONE
          | NONE => NONE
        end
    end

  fun fmtReal (x : real) : string =
    if Real.== (x, 0.0) then "0"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 6)) x
      in String.translate (fn #"~" => "-" | c => String.str c) s end

  fun parseLength (raw : string) : length option =
    let val s = Ascii.toLower (trim raw) val n = String.size s
    in
      if n = 0 then NONE
      else if Option.isSome (MathmlOpDict.namedSpaceEm s) then SOME (NamedSpace s)
      else if s = "thin" then SOME (NamedSpace "thinmathspace")
      else if s = "medium" then SOME (NamedSpace "mediummathspace")
      else if s = "thick" then SOME (NamedSpace "thickmathspace")
      else if s = "small" then SOME (Percent 75.0)
      else if s = "normal" then SOME (Percent 100.0)
      else if s = "big" then SOME (Percent 150.0)
      else if String.isSuffix "%" s then Option.map Percent (parseRealAscii (String.substring (s, 0, n - 1)))
      else if n >= 3 andalso String.isSuffix "em" s then Option.map Em (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "ex" s then Option.map Ex (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "px" s then Option.map Px (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "in" s then Option.map In (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "cm" s then Option.map Cm (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "mm" s then Option.map Mm (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "pt" s then Option.map Pt (parseRealAscii (String.substring (s, 0, n - 2)))
      else if n >= 3 andalso String.isSuffix "pc" s then Option.map Pc (parseRealAscii (String.substring (s, 0, n - 2)))
      else Option.map Unitless (parseRealAscii s)
    end

  fun formatLength l =
    case l of
      Em x => fmtReal x ^ "em"
    | Ex x => fmtReal x ^ "ex"
    | Px x => fmtReal x ^ "px"
    | In x => fmtReal x ^ "in"
    | Cm x => fmtReal x ^ "cm"
    | Mm x => fmtReal x ^ "mm"
    | Pt x => fmtReal x ^ "pt"
    | Pc x => fmtReal x ^ "pc"
    | Percent x => fmtReal x ^ "%"
    | NamedSpace s => s
    | Unitless x => fmtReal x

  fun lengthToPt {emPt, exPt, refPt} l =
    case l of
      Em x => x * emPt
    | Ex x => x * exPt
    | Px x => x * 0.75
    | In x => x * 72.0
    | Cm x => x * (72.0 / 2.54)
    | Mm x => x * (72.0 / 25.4)
    | Pt x => x
    | Pc x => x * 12.0
    | Percent x => (x / 100.0) * refPt
    | NamedSpace s => Option.getOpt (MathmlOpDict.namedSpaceEm s, 0.0) * emPt
    | Unitless x => x * refPt

  fun parseMpaddedDim (raw : string) : mpadded_dim option =
    let
      val s0 = Ascii.toLower (trim raw)
      val n0 = String.size s0
    in
      if n0 = 0 then NONE
      else
        let
          val (rel, s1) =
            if String.sub (s0, 0) = #"+" then (1, trim (String.extract (s0, 1, NONE)))
            else if String.sub (s0, 0) = #"-" then (~1, trim (String.extract (s0, 1, NONE)))
            else (0, s0)
          val n1 = String.size s1
        in
          if n1 = 0 orelse (rel <> 0 andalso (String.sub (s1, 0) = #"+" orelse String.sub (s1, 0) = #"-")) then
            NONE
          else
            let
              val (refOpt, numPart) =
                if String.isSuffix "width" s1 then (SOME RefWidth, trim (String.substring (s1, 0, n1 - 5)))
                else if String.isSuffix "height" s1 then (SOME RefHeight, trim (String.substring (s1, 0, n1 - 6)))
                else if String.isSuffix "depth" s1 then (SOME RefDepth, trim (String.substring (s1, 0, n1 - 5)))
                else (NONE, s1)
              val lenOpt =
                if numPart = "" andalso Option.isSome refOpt then SOME (Unitless 1.0)
                else
                  case (refOpt, parseLength numPart) of
                    (SOME _, SOME (Unitless x)) => SOME (Unitless x)
                  | (SOME _, SOME (Percent x)) => SOME (Percent x)
                  | (SOME _, _) => NONE
                  | (NONE, opt) => opt
            in
              Option.map (fn lv => {relative = rel, value = lv, refDim = refOpt}) lenOpt
            end
        end
    end

  fun formatMpaddedDim ({relative, value, refDim} : mpadded_dim) : string =
    let
      val pfx = if relative > 0 then "+" else if relative < 0 then "-" else ""
      val suf =
        case refDim of
          NONE => ""
        | SOME RefWidth => "width"
        | SOME RefHeight => "height"
        | SOME RefDepth => "depth"
    in pfx ^ formatLength value ^ suf end

  fun parseEnclosure s =
    case Ascii.toLower (trim s) of
      "longdiv" => EnclLongdiv | "actuarial" => EnclActuarial | "phasorangle" => EnclPhasorangle
    | "radical" => EnclRadical | "box" => EnclBox | "roundedbox" => EnclRoundedbox
    | "circle" => EnclCircle | "left" => EnclLeft | "right" => EnclRight
    | "top" => EnclTop | "bottom" => EnclBottom | "updiagonalstrike" => EnclUpdiagonalstrike
    | "downdiagonalstrike" => EnclDowndiagonalstrike | "verticalstrike" => EnclVerticalstrike
    | "horizontalstrike" => EnclHorizontalstrike | "northeastarrow" => EnclNortheastarrow
    | "madruwb" => EnclMadruwb | "updiagonalarrow" => EnclUpdiagonalarrow
    | other => EnclCustom other

  fun enclosureToString e =
    case e of
      EnclLongdiv => "longdiv" | EnclActuarial => "actuarial" | EnclPhasorangle => "phasorangle"
    | EnclRadical => "radical" | EnclBox => "box" | EnclRoundedbox => "roundedbox"
    | EnclCircle => "circle" | EnclLeft => "left" | EnclRight => "right"
    | EnclTop => "top" | EnclBottom => "bottom" | EnclUpdiagonalstrike => "updiagonalstrike"
    | EnclDowndiagonalstrike => "downdiagonalstrike" | EnclVerticalstrike => "verticalstrike"
    | EnclHorizontalstrike => "horizontalstrike" | EnclNortheastarrow => "northeastarrow"
    | EnclMadruwb => "madruwb" | EnclUpdiagonalarrow => "updiagonalarrow"
    | EnclCustom s => s

  fun parseLongdivStyle s =
    case Ascii.toLower (trim s) of
      "lefttop" => LdLeftTop
    | "stackedrightright" => LdStackedRightRight
    | "mediumstackedrightright" => LdMediumStackedRightRight
    | "shortstackedrightright" => LdShortStackedRightRight
    | "righttop" => LdRightTop
    | "left/\\right" => LdLeftSlashRight
    | "left)(right" => LdLeftParenRight
    | ":right=right" => LdColonRightEqRight
    | "stackedleftleft" => LdStackedLeftLeft
    | "stackedleftlinetop" => LdStackedLeftLineTop
    | _ => LdLeftTop

  fun longdivStyleToString s =
    case s of
      LdLeftTop => "lefttop"
    | LdStackedRightRight => "stackedrightright"
    | LdMediumStackedRightRight => "mediumstackedrightright"
    | LdShortStackedRightRight => "shortstackedrightright"
    | LdRightTop => "righttop"
    | LdLeftSlashRight => "left/\\right"
    | LdLeftParenRight => "left)(right"
    | LdColonRightEqRight => ":right=right"
    | LdStackedLeftLeft => "stackedleftleft"
    | LdStackedLeftLineTop => "stackedleftlinetop"

  fun tokenText parts =
    String.concat (List.map (fn TokText s => s | TokGlyph {alt, ...} => alt | TokAlignMark _ => "") parts)

  fun attrsOf n =
    case n of
      Mi {attrs, ...} => attrs | Mn {attrs, ...} => attrs | Mo {attrs, ...} => attrs
    | Mtext {attrs, ...} => attrs | Mspace {attrs, ...} => attrs | Ms {attrs, ...} => attrs
    | Mrow {attrs, ...} => attrs | Mfrac {attrs, ...} => attrs | Msqrt {attrs, ...} => attrs
    | Mroot {attrs, ...} => attrs | Mstyle {attrs, ...} => attrs | Merror {attrs, ...} => attrs
    | Mpadded {attrs, ...} => attrs | Mphantom {attrs, ...} => attrs | Mfenced {attrs, ...} => attrs
    | Menclose {attrs, ...} => attrs | Msub {attrs, ...} => attrs | Msup {attrs, ...} => attrs
    | Msubsup {attrs, ...} => attrs | Munder {attrs, ...} => attrs | Mover {attrs, ...} => attrs
    | Munderover {attrs, ...} => attrs | Mmultiscripts {attrs, ...} => attrs | Mtable {attrs, ...} => attrs
    | Maligngroup {attrs, ...} => attrs | Malignmark {attrs, ...} => attrs | Mstack {attrs, ...} => attrs
    | Mlongdiv {attrs, ...} => attrs | Msgroup {attrs, ...} => attrs | Msrow {attrs, ...} => attrs
    | Mscarries {attrs, ...} => attrs | Mscarry {attrs, ...} => attrs | Msline {attrs, ...} => attrs
    | Maction {attrs, ...} => attrs | Cn {attrs, ...} => attrs | Ci {attrs, ...} => attrs
    | Cs {attrs, ...} => attrs | Csymbol {attrs, ...} => attrs | Capply {attrs, ...} => attrs
    | Cbind {attrs, ...} => attrs | Cshare {attrs, ...} => attrs | Cerror {attrs, ...} => attrs
    | Cbytes {attrs, ...} => attrs | Cbuiltin {attrs, ...} => attrs | Ccontainer {attrs, ...} => attrs
    | Semantics {attrs, ...} => attrs | RawElem _ => emptyAttrs
end
