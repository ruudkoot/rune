# signature MATHML_TYPES

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_TYPES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_types\_sig.sml](../../../../lib/mathml/mathml_types_sig.sml) |

## Synopsis

```sml
signature MATHML_TYPES
structure MathmlTypes :> MATHML_TYPES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlTypes`](../str/MathmlTypes.md) | MathmlTypes: Full W3C MathML 3.0, MathML Core, and MathML 4.0 AST, length units, \<mpadded\> pseudo-units, \<menclose\> notations, and \<mlongdiv\> styles (docs/plans/lib/mathml.md, M2). | [lib/mathml/mathml\_types.sml](../../../../lib/mathml/mathml_types.sml) |

Complete W3C MathML 3.0 (Presentation, Strict &amp; Pragmatic Content, and
Parallel Markup), MathML Core, and MathML 4.0 abstract syntax tree, length
units, enclosure notations, and profile definitions.

## Contents

[Presentation Tokens (6)](#presentation-tokens-6) &middot;
[Presentation General Layout (10)](#presentation-general-layout-10) &middot;
[Presentation Scripts &amp; Limits (7)](#presentation-scripts--limits-7) &middot;
[Presentation Tables &amp; Alignment (5)](#presentation-tables--alignment-5) &middot;
[Presentation Elementary Math (MathML 3.0 section 3.6, 7 elements)](#presentation-elementary-math-mathml-30-section-36-7-elements) &middot;
[Presentation Enlivening (1)](#presentation-enlivening-1) &middot;
[Content MathML (Strict + Pragmatic, MathML 3.0 Ch. 4)](#content-mathml-strict--pragmatic-mathml-30-ch-4) &middot;
[Parallel Markup &amp; Mixing (MathML 3.0 Ch. 5)](#parallel-markup--mixing-mathml-30-ch-5) &middot;
[Lossless Foreign / Unknown Element](#lossless-foreign--unknown-element) &middot;
[Attribute, Length, and Text Helpers](#attribute-length-and-text-helpers)

## Interface

<pre>
signature MATHML_TYPES =
sig
  val <a href="#val-nsmathml">nsMathml</a> : string
  datatype <a href="#type-profile">profile</a> =
      <a href="#con-mathmlcore">MathmlCore</a>
    | <a href="#con-mathml3presentation">Mathml3Presentation</a>
    | <a href="#con-mathml3strictcontent">Mathml3StrictContent</a>
    | <a href="#con-mathml3full">Mathml3Full</a>
    | <a href="#con-mathml4">Mathml4</a>
  datatype <a href="#type-display_mode">display_mode</a> = <a href="#con-inline">Inline</a> | <a href="#con-block">Block</a>
  datatype <a href="#type-direction">direction</a> = <a href="#con-ltr">Ltr</a> | <a href="#con-rtl">Rtl</a>
  datatype <a href="#type-overflow_mode">overflow_mode</a> = <a href="#con-linebreak">Linebreak</a> | <a href="#con-scroll">Scroll</a> | <a href="#con-elide">Elide</a> | <a href="#con-truncate">Truncate</a> | <a href="#con-scale">Scale</a>
  datatype <a href="#type-length">length</a> =
      <a href="#con-em">Em</a> of real
    | <a href="#con-ex">Ex</a> of real
    | <a href="#con-px">Px</a> of real
    | <a href="#con-in">In</a> of real
    | <a href="#con-cm">Cm</a> of real
    | <a href="#con-mm">Mm</a> of real
    | <a href="#con-pt">Pt</a> of real
    | <a href="#con-pc">Pc</a> of real
    | <a href="#con-percent">Percent</a> of real
    | <a href="#con-namedspace">NamedSpace</a> of string
    | <a href="#con-unitless">Unitless</a> of real
  datatype <a href="#type-mpadded_ref">mpadded_ref</a> = <a href="#con-refwidth">RefWidth</a> | <a href="#con-refheight">RefHeight</a> | <a href="#con-refdepth">RefDepth</a>
  type <a href="#type-mpadded_dim">mpadded_dim</a> = {
    <a href="#fld-mpadded_dim.relative">relative</a> : int,
    <a href="#fld-mpadded_dim.value">value</a> : length,
    <a href="#fld-mpadded_dim.refdim">refDim</a> : mpadded_ref option
  }
  datatype <a href="#type-halign">halign</a> = <a href="#con-alignleft">AlignLeft</a> | <a href="#con-aligncenter">AlignCenter</a> | <a href="#con-alignright">AlignRight</a>
  datatype <a href="#type-valign">valign</a> = <a href="#con-valigntop">VAlignTop</a> | <a href="#con-valignbottom">VAlignBottom</a> | <a href="#con-valigncenter">VAlignCenter</a> | <a href="#con-valignbaseline">VAlignBaseline</a> | <a href="#con-valignaxis">VAlignAxis</a>
  datatype <a href="#type-line_style">line_style</a> = <a href="#con-linenone">LineNone</a> | <a href="#con-linesolid">LineSolid</a> | <a href="#con-linedashed">LineDashed</a>
  datatype <a href="#type-enclosure_notation">enclosure_notation</a> =
      <a href="#con-encllongdiv">EnclLongdiv</a>
    | <a href="#con-enclactuarial">EnclActuarial</a>
    | <a href="#con-enclphasorangle">EnclPhasorangle</a>
    | <a href="#con-enclradical">EnclRadical</a>
    | <a href="#con-enclbox">EnclBox</a>
    | <a href="#con-enclroundedbox">EnclRoundedbox</a>
    | <a href="#con-enclcircle">EnclCircle</a>
    | <a href="#con-enclleft">EnclLeft</a>
    | <a href="#con-enclright">EnclRight</a>
    | <a href="#con-encltop">EnclTop</a>
    | <a href="#con-enclbottom">EnclBottom</a>
    | <a href="#con-enclupdiagonalstrike">EnclUpdiagonalstrike</a>
    | <a href="#con-encldowndiagonalstrike">EnclDowndiagonalstrike</a>
    | <a href="#con-enclverticalstrike">EnclVerticalstrike</a>
    | <a href="#con-enclhorizontalstrike">EnclHorizontalstrike</a>
    | <a href="#con-enclnortheastarrow">EnclNortheastarrow</a>
    | <a href="#con-enclmadruwb">EnclMadruwb</a>
    | <a href="#con-enclupdiagonalarrow">EnclUpdiagonalarrow</a>
    | <a href="#con-enclcustom">EnclCustom</a> of string
  datatype <a href="#type-longdiv_style">longdiv_style</a> =
      <a href="#con-ldlefttop">LdLeftTop</a>
    | <a href="#con-ldstackedrightright">LdStackedRightRight</a>
    | <a href="#con-ldmediumstackedrightright">LdMediumStackedRightRight</a>
    | <a href="#con-ldshortstackedrightright">LdShortStackedRightRight</a>
    | <a href="#con-ldrighttop">LdRightTop</a>
    | <a href="#con-ldleftslashright">LdLeftSlashRight</a>
    | <a href="#con-ldleftparenright">LdLeftParenRight</a>
    | <a href="#con-ldcolonrighteqright">LdColonRightEqRight</a>
    | <a href="#con-ldstackedleftleft">LdStackedLeftLeft</a>
    | <a href="#con-ldstackedleftlinetop">LdStackedLeftLineTop</a>
  type <a href="#type-common_attrs">common_attrs</a> = {
    <a href="#fld-common_attrs.id">id</a> : string option,
    <a href="#fld-common_attrs.xref">xref</a> : string option,
    <a href="#fld-common_attrs.class">class</a> : string option,
    <a href="#fld-common_attrs.style">style</a> : string option,
    <a href="#fld-common_attrs.href">href</a> : string option,
    <a href="#fld-common_attrs.dir">dir</a> : direction option,
    <a href="#fld-common_attrs.mathcolor">mathcolor</a> : string option,
    <a href="#fld-common_attrs.mathbackground">mathbackground</a> : string option,
    <a href="#fld-common_attrs.mathsize">mathsize</a> : length option,
    <a href="#fld-common_attrs.mathvariant">mathvariant</a> : MathmlOpDict.math_variant option,
    <a href="#fld-common_attrs.displaystyle">displaystyle</a> : bool option,
    <a href="#fld-common_attrs.scriptlevel">scriptlevel</a> : string option,
    <a href="#fld-common_attrs.intent">intent</a> : string option,
    <a href="#fld-common_attrs.arg">arg</a> : string option,
    <a href="#fld-common_attrs.extraattrs">extraAttrs</a> : (string * string) list
  }
  val <a href="#val-emptyattrs">emptyAttrs</a> : common_attrs
  datatype <a href="#type-token_part">token_part</a> =
      <a href="#con-toktext">TokText</a> of string
    | <a href="#con-tokglyph">TokGlyph</a> of {<a href="#fld-tokglyph.src">src</a> : string option, <a href="#fld-tokglyph.alt">alt</a> : string, <a href="#fld-tokglyph.width">width</a> : length option, <a href="#fld-tokglyph.height">height</a> : length option, <a href="#fld-tokglyph.valign">valign</a> : length option}
    | <a href="#con-tokalignmark">TokAlignMark</a> of string
  type <a href="#type-mo_attrs">mo_attrs</a> = {
    <a href="#fld-mo_attrs.form">form</a> : MathmlOpDict.form option,
    <a href="#fld-mo_attrs.fence">fence</a> : bool option,
    <a href="#fld-mo_attrs.separator">separator</a> : bool option,
    <a href="#fld-mo_attrs.lspace">lspace</a> : length option,
    <a href="#fld-mo_attrs.rspace">rspace</a> : length option,
    <a href="#fld-mo_attrs.stretchy">stretchy</a> : bool option,
    <a href="#fld-mo_attrs.symmetric">symmetric</a> : bool option,
    <a href="#fld-mo_attrs.maxsize">maxsize</a> : length option,
    <a href="#fld-mo_attrs.minsize">minsize</a> : length option,
    <a href="#fld-mo_attrs.largeop">largeop</a> : bool option,
    <a href="#fld-mo_attrs.movablelimits">movablelimits</a> : bool option,
    <a href="#fld-mo_attrs.accent">accent</a> : bool option,
    <a href="#fld-mo_attrs.linebreak">linebreak</a> : string option
  }
  val <a href="#val-emptymoattrs">emptyMoAttrs</a> : mo_attrs
  type <a href="#type-mtable_attrs">mtable_attrs</a> = {
    <a href="#fld-mtable_attrs.align">align</a> : string option,
    <a href="#fld-mtable_attrs.rowalign">rowalign</a> : valign list,
    <a href="#fld-mtable_attrs.columnalign">columnalign</a> : halign list,
    <a href="#fld-mtable_attrs.rowspacing">rowspacing</a> : length list,
    <a href="#fld-mtable_attrs.columnspacing">columnspacing</a> : length list,
    <a href="#fld-mtable_attrs.rowlines">rowlines</a> : line_style list,
    <a href="#fld-mtable_attrs.columnlines">columnlines</a> : line_style list,
    <a href="#fld-mtable_attrs.frame">frame</a> : line_style,
    <a href="#fld-mtable_attrs.framespacing">framespacing</a> : (length * length) option,
    <a href="#fld-mtable_attrs.equalrows">equalrows</a> : bool,
    <a href="#fld-mtable_attrs.equalcolumns">equalcolumns</a> : bool,
    <a href="#fld-mtable_attrs.displaystyle">displaystyle</a> : bool option,
    <a href="#fld-mtable_attrs.side">side</a> : string option
  }
  val <a href="#val-emptymtableattrs">emptyMtableAttrs</a> : mtable_attrs
  datatype <a href="#type-cn_type">cn_type</a> =
      <a href="#con-cninteger">CnInteger</a>
    | <a href="#con-cnreal">CnReal</a>
    | <a href="#con-cndouble">CnDouble</a>
    | <a href="#con-cnhexdouble">CnHexDouble</a>
    | <a href="#con-cnrational">CnRational</a>
    | <a href="#con-cncomplexcartesian">CnComplexCartesian</a>
    | <a href="#con-cncomplexpolar">CnComplexPolar</a>
    | <a href="#con-cnenotation">CnENotation</a>
    | <a href="#con-cnconstant">CnConstant</a>
    | <a href="#con-cncustom">CnCustom</a> of string
  datatype <a href="#type-annotation">annotation</a> =
      <a href="#con-annotationtext">AnnotationText</a> of {<a href="#fld-annotationtext.encoding">encoding</a> : string option, <a href="#fld-annotationtext.cd">cd</a> : string option, <a href="#fld-annotationtext.name">name</a> : string option, <a href="#fld-annotationtext.src">src</a> : string option, <a href="#fld-annotationtext.body">body</a> : string}
    | <a href="#con-annotationxml">AnnotationXml</a> of {<a href="#fld-annotationxml.encoding">encoding</a> : string option, <a href="#fld-annotationxml.cd">cd</a> : string option, <a href="#fld-annotationxml.name">name</a> : string option, <a href="#fld-annotationxml.src">src</a> : string option, <a href="#fld-annotationxml.children">children</a> : Xml.node list}
  datatype <a href="#type-node">node</a> =
      <a href="#con-mi">Mi</a> of {<a href="#fld-mi.attrs">attrs</a> : common_attrs, <a href="#fld-mi.parts">parts</a> : token_part list}
    | <a href="#con-mn">Mn</a> of {<a href="#fld-mn.attrs">attrs</a> : common_attrs, <a href="#fld-mn.parts">parts</a> : token_part list}
    | <a href="#con-mo">Mo</a> of {<a href="#fld-mo.attrs">attrs</a> : common_attrs, <a href="#fld-mo.moattrs">moAttrs</a> : mo_attrs, <a href="#fld-mo.parts">parts</a> : token_part list}
    | <a href="#con-mtext">Mtext</a> of {<a href="#fld-mtext.attrs">attrs</a> : common_attrs, <a href="#fld-mtext.parts">parts</a> : token_part list}
    | <a href="#con-mspace">Mspace</a> of {<a href="#fld-mspace.attrs">attrs</a> : common_attrs, <a href="#fld-mspace.width">width</a> : length option, <a href="#fld-mspace.height">height</a> : length option, <a href="#fld-mspace.depth">depth</a> : length option, <a href="#fld-mspace.linebreak">linebreak</a> : string option}
    | <a href="#con-ms">Ms</a> of {<a href="#fld-ms.attrs">attrs</a> : common_attrs, <a href="#fld-ms.lquote">lquote</a> : string option, <a href="#fld-ms.rquote">rquote</a> : string option, <a href="#fld-ms.parts">parts</a> : token_part list}
    | <a href="#con-mrow">Mrow</a> of {<a href="#fld-mrow.attrs">attrs</a> : common_attrs, <a href="#fld-mrow.children">children</a> : node list}
    | <a href="#con-mfrac">Mfrac</a> of {<a href="#fld-mfrac.attrs">attrs</a> : common_attrs, <a href="#fld-mfrac.num">num</a> : node, <a href="#fld-mfrac.den">den</a> : node, <a href="#fld-mfrac.linethickness">linethickness</a> : length option, <a href="#fld-mfrac.numalign">numalign</a> : halign option, <a href="#fld-mfrac.denomalign">denomalign</a> : halign option, <a href="#fld-mfrac.bevelled">bevelled</a> : bool}
    | <a href="#con-msqrt">Msqrt</a> of {<a href="#fld-msqrt.attrs">attrs</a> : common_attrs, <a href="#fld-msqrt.children">children</a> : node list}
    | <a href="#con-mroot">Mroot</a> of {<a href="#fld-mroot.attrs">attrs</a> : common_attrs, <a href="#fld-mroot.base">base</a> : node, <a href="#fld-mroot.index">index</a> : node}
    | <a href="#con-mstyle">Mstyle</a> of {<a href="#fld-mstyle.attrs">attrs</a> : common_attrs, <a href="#fld-mstyle.children">children</a> : node list}
    | <a href="#con-merror">Merror</a> of {<a href="#fld-merror.attrs">attrs</a> : common_attrs, <a href="#fld-merror.children">children</a> : node list}
    | <a href="#con-mpadded">Mpadded</a> of {<a href="#fld-mpadded.attrs">attrs</a> : common_attrs, <a href="#fld-mpadded.width">width</a> : mpadded_dim option, <a href="#fld-mpadded.height">height</a> : mpadded_dim option, <a href="#fld-mpadded.depth">depth</a> : mpadded_dim option, <a href="#fld-mpadded.lspace">lspace</a> : mpadded_dim option, <a href="#fld-mpadded.voffset">voffset</a> : mpadded_dim option, <a href="#fld-mpadded.children">children</a> : node list}
    | <a href="#con-mphantom">Mphantom</a> of {<a href="#fld-mphantom.attrs">attrs</a> : common_attrs, <a href="#fld-mphantom.children">children</a> : node list}
    | <a href="#con-mfenced">Mfenced</a> of {<a href="#fld-mfenced.attrs">attrs</a> : common_attrs, <a href="#fld-mfenced.opendelim">openDelim</a> : string, <a href="#fld-mfenced.closedelim">closeDelim</a> : string, <a href="#fld-mfenced.separators">separators</a> : string, <a href="#fld-mfenced.children">children</a> : node list}
    | <a href="#con-menclose">Menclose</a> of {<a href="#fld-menclose.attrs">attrs</a> : common_attrs, <a href="#fld-menclose.notations">notations</a> : enclosure_notation list, <a href="#fld-menclose.children">children</a> : node list}
    | <a href="#con-msub">Msub</a> of {<a href="#fld-msub.attrs">attrs</a> : common_attrs, <a href="#fld-msub.base">base</a> : node, <a href="#fld-msub.sub">sub</a> : node, <a href="#fld-msub.subscriptshift">subscriptshift</a> : length option}
    | <a href="#con-msup">Msup</a> of {<a href="#fld-msup.attrs">attrs</a> : common_attrs, <a href="#fld-msup.base">base</a> : node, <a href="#fld-msup.sup">sup</a> : node, <a href="#fld-msup.superscriptshift">superscriptshift</a> : length option}
    | <a href="#con-msubsup">Msubsup</a> of {<a href="#fld-msubsup.attrs">attrs</a> : common_attrs, <a href="#fld-msubsup.base">base</a> : node, <a href="#fld-msubsup.sub">sub</a> : node, <a href="#fld-msubsup.sup">sup</a> : node, <a href="#fld-msubsup.subscriptshift">subscriptshift</a> : length option, <a href="#fld-msubsup.superscriptshift">superscriptshift</a> : length option}
    | <a href="#con-munder">Munder</a> of {<a href="#fld-munder.attrs">attrs</a> : common_attrs, <a href="#fld-munder.base">base</a> : node, <a href="#fld-munder.under">under</a> : node, <a href="#fld-munder.accentunder">accentunder</a> : bool option}
    | <a href="#con-mover">Mover</a> of {<a href="#fld-mover.attrs">attrs</a> : common_attrs, <a href="#fld-mover.base">base</a> : node, <a href="#fld-mover.over">over</a> : node, <a href="#fld-mover.accent">accent</a> : bool option}
    | <a href="#con-munderover">Munderover</a> of {<a href="#fld-munderover.attrs">attrs</a> : common_attrs, <a href="#fld-munderover.base">base</a> : node, <a href="#fld-munderover.under">under</a> : node, <a href="#fld-munderover.over">over</a> : node, <a href="#fld-munderover.accent">accent</a> : bool option, <a href="#fld-munderover.accentunder">accentunder</a> : bool option}
    | <a href="#con-mmultiscripts">Mmultiscripts</a> of {<a href="#fld-mmultiscripts.attrs">attrs</a> : common_attrs, <a href="#fld-mmultiscripts.base">base</a> : node, <a href="#fld-mmultiscripts.postscripts">postScripts</a> : (node option * node option) list, <a href="#fld-mmultiscripts.prescripts">preScripts</a> : (node option * node option) list}
    | <a href="#con-mtable">Mtable</a> of {<a href="#fld-mtable.attrs">attrs</a> : common_attrs, <a href="#fld-mtable.tableattrs">tableAttrs</a> : mtable_attrs, <a href="#fld-mtable.rows">rows</a> : mtable_row list}
    | <a href="#con-maligngroup">Maligngroup</a> of {<a href="#fld-maligngroup.attrs">attrs</a> : common_attrs, <a href="#fld-maligngroup.groupalign">groupalign</a> : string option}
    | <a href="#con-malignmark">Malignmark</a> of {<a href="#fld-malignmark.attrs">attrs</a> : common_attrs, <a href="#fld-malignmark.edge">edge</a> : string option}
    | <a href="#con-mstack">Mstack</a> of {<a href="#fld-mstack.attrs">attrs</a> : common_attrs, <a href="#fld-mstack.stackalign">stackalign</a> : string option, <a href="#fld-mstack.charalign">charalign</a> : string option, <a href="#fld-mstack.position">position</a> : int option, <a href="#fld-mstack.children">children</a> : node list}
    | <a href="#con-mlongdiv">Mlongdiv</a> of {<a href="#fld-mlongdiv.attrs">attrs</a> : common_attrs, <a href="#fld-mlongdiv.longdivstyle">longdivstyle</a> : longdiv_style, <a href="#fld-mlongdiv.divisor">divisor</a> : node, <a href="#fld-mlongdiv.result">result</a> : node, <a href="#fld-mlongdiv.stackrows">stackRows</a> : node list}
    | <a href="#con-msgroup">Msgroup</a> of {<a href="#fld-msgroup.attrs">attrs</a> : common_attrs, <a href="#fld-msgroup.position">position</a> : int option, <a href="#fld-msgroup.shift">shift</a> : int option, <a href="#fld-msgroup.children">children</a> : node list}
    | <a href="#con-msrow">Msrow</a> of {<a href="#fld-msrow.attrs">attrs</a> : common_attrs, <a href="#fld-msrow.position">position</a> : int option, <a href="#fld-msrow.children">children</a> : node list}
    | <a href="#con-mscarries">Mscarries</a> of {<a href="#fld-mscarries.attrs">attrs</a> : common_attrs, <a href="#fld-mscarries.position">position</a> : int option, <a href="#fld-mscarries.location">location</a> : string option, <a href="#fld-mscarries.crossout">crossout</a> : string option, <a href="#fld-mscarries.children">children</a> : node list}
    | <a href="#con-mscarry">Mscarry</a> of {<a href="#fld-mscarry.attrs">attrs</a> : common_attrs, <a href="#fld-mscarry.location">location</a> : string option, <a href="#fld-mscarry.crossout">crossout</a> : string option, <a href="#fld-mscarry.children">children</a> : node list}
    | <a href="#con-msline">Msline</a> of {<a href="#fld-msline.attrs">attrs</a> : common_attrs, <a href="#fld-msline.position">position</a> : int option, <a href="#fld-msline.length">length</a> : int option, <a href="#fld-msline.mslinethickness">mslineThickness</a> : length option}
    | <a href="#con-maction">Maction</a> of {<a href="#fld-maction.attrs">attrs</a> : common_attrs, <a href="#fld-maction.actiontype">actiontype</a> : string, <a href="#fld-maction.selection">selection</a> : int, <a href="#fld-maction.children">children</a> : node list}
    | <a href="#con-cn">Cn</a> of {<a href="#fld-cn.attrs">attrs</a> : common_attrs, <a href="#fld-cn.cntype">cnType</a> : cn_type, <a href="#fld-cn.base">base</a> : int option, <a href="#fld-cn.parts">parts</a> : string list}
    | <a href="#con-ci">Ci</a> of {<a href="#fld-ci.attrs">attrs</a> : common_attrs, <a href="#fld-ci.citype">ciType</a> : string option, <a href="#fld-ci.name">name</a> : string}
    | <a href="#con-cs">Cs</a> of {<a href="#fld-cs.attrs">attrs</a> : common_attrs, <a href="#fld-cs.value">value</a> : string}
    | <a href="#con-csymbol">Csymbol</a> of {<a href="#fld-csymbol.attrs">attrs</a> : common_attrs, <a href="#fld-csymbol.cd">cd</a> : string option, <a href="#fld-csymbol.name">name</a> : string}
    | <a href="#con-capply">Capply</a> of {<a href="#fld-capply.attrs">attrs</a> : common_attrs, <a href="#fld-capply.operator">operator</a> : node, <a href="#fld-capply.qualifiers">qualifiers</a> : content_qualifier list, <a href="#fld-capply.args">args</a> : node list}
    | <a href="#con-cbind">Cbind</a> of {<a href="#fld-cbind.attrs">attrs</a> : common_attrs, <a href="#fld-cbind.operator">operator</a> : node, <a href="#fld-cbind.bvars">bvars</a> : bvar list, <a href="#fld-cbind.qualifiers">qualifiers</a> : content_qualifier list, <a href="#fld-cbind.body">body</a> : node}
    | <a href="#con-cshare">Cshare</a> of {<a href="#fld-cshare.attrs">attrs</a> : common_attrs, <a href="#fld-cshare.href">href</a> : string}
    | <a href="#con-cerror">Cerror</a> of {<a href="#fld-cerror.attrs">attrs</a> : common_attrs, <a href="#fld-cerror.operator">operator</a> : node, <a href="#fld-cerror.args">args</a> : node list}
    | <a href="#con-cbytes">Cbytes</a> of {<a href="#fld-cbytes.attrs">attrs</a> : common_attrs, <a href="#fld-cbytes.data">data</a> : Word8Vector.vector}
    | <a href="#con-cbuiltin">Cbuiltin</a> of {<a href="#fld-cbuiltin.attrs">attrs</a> : common_attrs, <a href="#fld-cbuiltin.name">name</a> : string}
    | <a href="#con-ccontainer">Ccontainer</a> of {<a href="#fld-ccontainer.attrs">attrs</a> : common_attrs, <a href="#fld-ccontainer.kind">kind</a> : string, <a href="#fld-ccontainer.qualifiers">qualifiers</a> : content_qualifier list, <a href="#fld-ccontainer.items">items</a> : node list}
    | <a href="#con-semantics">Semantics</a> of {<a href="#fld-semantics.attrs">attrs</a> : common_attrs, <a href="#fld-semantics.body">body</a> : node, <a href="#fld-semantics.annotations">annotations</a> : annotation list}
    | <a href="#con-rawelem">RawElem</a> of Xml.element
  and <a href="#type-mtable_row">mtable_row</a> =
      <a href="#con-mtr">Mtr</a> of {<a href="#fld-mtr.attrs">attrs</a> : common_attrs, <a href="#fld-mtr.cells">cells</a> : mtable_cell list}
    | <a href="#con-mlabeledtr">Mlabeledtr</a> of {<a href="#fld-mlabeledtr.attrs">attrs</a> : common_attrs, <a href="#fld-mlabeledtr.label">label</a> : mtable_cell, <a href="#fld-mlabeledtr.cells">cells</a> : mtable_cell list}
  and <a href="#type-mtable_cell">mtable_cell</a> =
      <a href="#con-mtd">Mtd</a> of {<a href="#fld-mtd.attrs">attrs</a> : common_attrs, <a href="#fld-mtd.rowspan">rowspan</a> : int, <a href="#fld-mtd.columnspan">columnspan</a> : int, <a href="#fld-mtd.rowalign">rowalign</a> : valign option, <a href="#fld-mtd.columnalign">columnalign</a> : halign option, <a href="#fld-mtd.children">children</a> : node list}
  and <a href="#type-bvar">bvar</a> =
      <a href="#con-bvar">Bvar</a> of {<a href="#fld-bvar.attrs">attrs</a> : common_attrs, <a href="#fld-bvar.var">var</a> : node, <a href="#fld-bvar.degree">degree</a> : node option}
  and <a href="#type-content_qualifier">content_qualifier</a> =
      <a href="#con-qualbvar">QualBvar</a> of bvar
    | <a href="#con-quallowlimit">QualLowlimit</a> of node
    | <a href="#con-qualuplimit">QualUplimit</a> of node
    | <a href="#con-qualdegree">QualDegree</a> of node
    | <a href="#con-quallogbase">QualLogbase</a> of node
    | <a href="#con-qualcondition">QualCondition</a> of node
    | <a href="#con-qualdomainofapp">QualDomainOfApp</a> of node
    | <a href="#con-qualmomentabout">QualMomentAbout</a> of node
    | <a href="#con-qualinterval">QualInterval</a> of node * node
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.display">display</a> : display_mode,
    <a href="#fld-document.dir">dir</a> : direction option,
    <a href="#fld-document.maxwidth">maxwidth</a> : length option,
    <a href="#fld-document.overflow">overflow</a> : overflow_mode option,
    <a href="#fld-document.alttext">alttext</a> : string option,
    <a href="#fld-document.altimg">altimg</a> : string option,
    <a href="#fld-document.cdgroup">cdgroup</a> : string option,
    <a href="#fld-document.attrs">attrs</a> : common_attrs,
    <a href="#fld-document.body">body</a> : node list,
    <a href="#fld-document.xmldoc">xmlDoc</a> : Xml.document option
  }
  val <a href="#val-parselength">parseLength</a> : string -&gt; length option
  val <a href="#val-formatlength">formatLength</a> : length -&gt; string
  val <a href="#val-lengthtopt">lengthToPt</a> : {<a href="#fld-lengthtopt.empt">emPt</a> : real, <a href="#fld-lengthtopt.expt">exPt</a> : real, <a href="#fld-lengthtopt.refpt">refPt</a> : real} -&gt; length -&gt; real
  val <a href="#val-parsempaddeddim">parseMpaddedDim</a> : string -&gt; mpadded_dim option
  val <a href="#val-formatmpaddeddim">formatMpaddedDim</a> : mpadded_dim -&gt; string
  val <a href="#val-parseenclosure">parseEnclosure</a> : string -&gt; enclosure_notation
  val <a href="#val-enclosuretostring">enclosureToString</a> : enclosure_notation -&gt; string
  val <a href="#val-parselongdivstyle">parseLongdivStyle</a> : string -&gt; longdiv_style
  val <a href="#val-longdivstyletostring">longdivStyleToString</a> : longdiv_style -&gt; string
  val <a href="#val-tokentext">tokenText</a> : token_part list -&gt; string
  val <a href="#val-attrsof">attrsOf</a> : node -&gt; common_attrs
end
</pre>

### <a name="val-nsmathml"></a>`nsMathml`

```sml
val nsMathml : string
```

Normative W3C MathML namespace URI (`"http://www.w3.org/1998/Math/MathML"`).

**Example** `MathmlTypes.nsMathml = "http://www.w3.org/1998/Math/MathML"`

### <a name="type-profile"></a>`profile`

```sml
datatype profile =
    MathmlCore
  | Mathml3Presentation
  | Mathml3StrictContent
  | Mathml3Full
  | Mathml4
```

Specification profile controlling parsing, normalization, and validation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mathmlcore"></a>`MathmlCore` |  |  |
| <a name="con-mathml3presentation"></a>`Mathml3Presentation` |  |  |
| <a name="con-mathml3strictcontent"></a>`Mathml3StrictContent` |  |  |
| <a name="con-mathml3full"></a>`Mathml3Full` |  |  |
| <a name="con-mathml4"></a>`Mathml4` |  |  |

### <a name="type-display_mode"></a>`display_mode`

```sml
datatype display_mode = Inline | Block
```

`<math display="...">` block vs inline display mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inline"></a>`Inline` |  |  |
| <a name="con-block"></a>`Block` |  |  |

### <a name="type-direction"></a>`direction`

```sml
datatype direction = Ltr | Rtl
```

Bidirectional layout direction (`dir="ltr"` / `dir="rtl"`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ltr"></a>`Ltr` |  |  |
| <a name="con-rtl"></a>`Rtl` |  |  |

### <a name="type-overflow_mode"></a>`overflow_mode`

```sml
datatype overflow_mode = Linebreak | Scroll | Elide | Truncate | Scale
```

Linebreaking overflow mode on `<math overflow="...">`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linebreak"></a>`Linebreak` |  |  |
| <a name="con-scroll"></a>`Scroll` |  |  |
| <a name="con-elide"></a>`Elide` |  |  |
| <a name="con-truncate"></a>`Truncate` |  |  |
| <a name="con-scale"></a>`Scale` |  |  |

### <a name="type-length"></a>`length`

```sml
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
```

MathML length / unit expression (MathML 3.0 section 2.1.5.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-em"></a>`Em` | `real` |  |
| <a name="con-ex"></a>`Ex` | `real` |  |
| <a name="con-px"></a>`Px` | `real` |  |
| <a name="con-in"></a>`In` | `real` |  |
| <a name="con-cm"></a>`Cm` | `real` |  |
| <a name="con-mm"></a>`Mm` | `real` |  |
| <a name="con-pt"></a>`Pt` | `real` |  |
| <a name="con-pc"></a>`Pc` | `real` |  |
| <a name="con-percent"></a>`Percent` | `real` |  |
| <a name="con-namedspace"></a>`NamedSpace` | `string` |  |
| <a name="con-unitless"></a>`Unitless` | `real` |  |

### <a name="type-mpadded_ref"></a>`mpadded_ref`

```sml
datatype mpadded_ref = RefWidth | RefHeight | RefDepth
```

`<mpadded>` pseudo-unit reference dimension.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-refwidth"></a>`RefWidth` |  |  |
| <a name="con-refheight"></a>`RefHeight` |  |  |
| <a name="con-refdepth"></a>`RefDepth` |  |  |

### <a name="type-mpadded_dim"></a>`mpadded_dim`

```sml
type mpadded_dim = {
  relative : int,
  value : length,
  refDim : mpadded_ref option
}
```

`<mpadded>` signed absolute or relative dimension adjustment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mpadded_dim.relative"></a>`relative` | `int` | \~1 = '-', 0 = absolute, 1 = '+' |
| <a name="fld-mpadded_dim.value"></a>`value` | `length` |  |
| <a name="fld-mpadded_dim.refdim"></a>`refDim` | `mpadded_ref option` |  |

### <a name="type-halign"></a>`halign`

```sml
datatype halign = AlignLeft | AlignCenter | AlignRight
```

Horizontal alignment used in `<mfrac>`, `<mtable>`, and `<mstack>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alignleft"></a>`AlignLeft` |  |  |
| <a name="con-aligncenter"></a>`AlignCenter` |  |  |
| <a name="con-alignright"></a>`AlignRight` |  |  |

### <a name="type-valign"></a>`valign`

```sml
datatype valign = VAlignTop | VAlignBottom | VAlignCenter | VAlignBaseline | VAlignAxis
```

Vertical alignment used in `<mtable>`, `<mtr>`, and `<mtd>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valigntop"></a>`VAlignTop` |  |  |
| <a name="con-valignbottom"></a>`VAlignBottom` |  |  |
| <a name="con-valigncenter"></a>`VAlignCenter` |  |  |
| <a name="con-valignbaseline"></a>`VAlignBaseline` |  |  |
| <a name="con-valignaxis"></a>`VAlignAxis` |  |  |

### <a name="type-line_style"></a>`line_style`

```sml
datatype line_style = LineNone | LineSolid | LineDashed
```

Border or grid line style (`none`, `solid`, `dashed`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linenone"></a>`LineNone` |  |  |
| <a name="con-linesolid"></a>`LineSolid` |  |  |
| <a name="con-linedashed"></a>`LineDashed` |  |  |

### <a name="type-enclosure_notation"></a>`enclosure_notation`

```sml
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
```

All 19 W3C MathML 3.0 `<menclose notation="...">` values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-encllongdiv"></a>`EnclLongdiv` |  |  |
| <a name="con-enclactuarial"></a>`EnclActuarial` |  |  |
| <a name="con-enclphasorangle"></a>`EnclPhasorangle` |  |  |
| <a name="con-enclradical"></a>`EnclRadical` |  |  |
| <a name="con-enclbox"></a>`EnclBox` |  |  |
| <a name="con-enclroundedbox"></a>`EnclRoundedbox` |  |  |
| <a name="con-enclcircle"></a>`EnclCircle` |  |  |
| <a name="con-enclleft"></a>`EnclLeft` |  |  |
| <a name="con-enclright"></a>`EnclRight` |  |  |
| <a name="con-encltop"></a>`EnclTop` |  |  |
| <a name="con-enclbottom"></a>`EnclBottom` |  |  |
| <a name="con-enclupdiagonalstrike"></a>`EnclUpdiagonalstrike` |  |  |
| <a name="con-encldowndiagonalstrike"></a>`EnclDowndiagonalstrike` |  |  |
| <a name="con-enclverticalstrike"></a>`EnclVerticalstrike` |  |  |
| <a name="con-enclhorizontalstrike"></a>`EnclHorizontalstrike` |  |  |
| <a name="con-enclnortheastarrow"></a>`EnclNortheastarrow` |  |  |
| <a name="con-enclmadruwb"></a>`EnclMadruwb` |  |  |
| <a name="con-enclupdiagonalarrow"></a>`EnclUpdiagonalarrow` |  |  |
| <a name="con-enclcustom"></a>`EnclCustom` | `string` |  |

### <a name="type-longdiv_style"></a>`longdiv_style`

```sml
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
```

All 10 W3C MathML 3.0 section 3.6.2 `<mlongdiv longdivstyle="...">` styles.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ldlefttop"></a>`LdLeftTop` |  |  |
| <a name="con-ldstackedrightright"></a>`LdStackedRightRight` |  |  |
| <a name="con-ldmediumstackedrightright"></a>`LdMediumStackedRightRight` |  |  |
| <a name="con-ldshortstackedrightright"></a>`LdShortStackedRightRight` |  |  |
| <a name="con-ldrighttop"></a>`LdRightTop` |  |  |
| <a name="con-ldleftslashright"></a>`LdLeftSlashRight` |  |  |
| <a name="con-ldleftparenright"></a>`LdLeftParenRight` |  |  |
| <a name="con-ldcolonrighteqright"></a>`LdColonRightEqRight` |  |  |
| <a name="con-ldstackedleftleft"></a>`LdStackedLeftLeft` |  |  |
| <a name="con-ldstackedleftlinetop"></a>`LdStackedLeftLineTop` |  |  |

### <a name="type-common_attrs"></a>`common_attrs`

```sml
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
```

Global &amp; presentation attributes shared across MathML elements.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-common_attrs.id"></a>`id` | `string option` |  |
| <a name="fld-common_attrs.xref"></a>`xref` | `string option` |  |
| <a name="fld-common_attrs.class"></a>`class` | `string option` |  |
| <a name="fld-common_attrs.style"></a>`style` | `string option` |  |
| <a name="fld-common_attrs.href"></a>`href` | `string option` |  |
| <a name="fld-common_attrs.dir"></a>`dir` | `direction option` |  |
| <a name="fld-common_attrs.mathcolor"></a>`mathcolor` | `string option` |  |
| <a name="fld-common_attrs.mathbackground"></a>`mathbackground` | `string option` |  |
| <a name="fld-common_attrs.mathsize"></a>`mathsize` | `length option` |  |
| <a name="fld-common_attrs.mathvariant"></a>`mathvariant` | `MathmlOpDict.math_variant option` |  |
| <a name="fld-common_attrs.displaystyle"></a>`displaystyle` | `bool option` |  |
| <a name="fld-common_attrs.scriptlevel"></a>`scriptlevel` | `string option` |  |
| <a name="fld-common_attrs.intent"></a>`intent` | `string option` |  |
| <a name="fld-common_attrs.arg"></a>`arg` | `string option` |  |
| <a name="fld-common_attrs.extraattrs"></a>`extraAttrs` | `(string * string) list` |  |

### <a name="val-emptyattrs"></a>`emptyAttrs`

```sml
val emptyAttrs : common_attrs
```

Empty default [`common_attrs`](#type-common_attrs).

### <a name="type-token_part"></a>`token_part`

```sml
datatype token_part =
    TokText of string
  | TokGlyph of {src : string option, alt : string, width : length option, height : length option, valign : length option}
  | TokAlignMark of string
```

Embedded token inline content (`<mi>`, `<mn>`, `<mo>`, `<mtext>`, `<ms>`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-toktext"></a>`TokText` | `string` |  |
| <a name="con-tokglyph"></a>`TokGlyph` | `{src : string option, alt : string, width : length option, height : length option, valign : length option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tokglyph.src"></a>`src` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tokglyph.alt"></a>`alt` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tokglyph.width"></a>`width` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tokglyph.height"></a>`height` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tokglyph.valign"></a>`valign` | `length option` |  |
| <a name="con-tokalignmark"></a>`TokAlignMark` | `string` |  |

### <a name="type-mo_attrs"></a>`mo_attrs`

```sml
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
```

`<mo>` operator-specific attributes overriding Operator Dictionary defaults.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mo_attrs.form"></a>`form` | `MathmlOpDict.form option` |  |
| <a name="fld-mo_attrs.fence"></a>`fence` | `bool option` |  |
| <a name="fld-mo_attrs.separator"></a>`separator` | `bool option` |  |
| <a name="fld-mo_attrs.lspace"></a>`lspace` | `length option` |  |
| <a name="fld-mo_attrs.rspace"></a>`rspace` | `length option` |  |
| <a name="fld-mo_attrs.stretchy"></a>`stretchy` | `bool option` |  |
| <a name="fld-mo_attrs.symmetric"></a>`symmetric` | `bool option` |  |
| <a name="fld-mo_attrs.maxsize"></a>`maxsize` | `length option` |  |
| <a name="fld-mo_attrs.minsize"></a>`minsize` | `length option` |  |
| <a name="fld-mo_attrs.largeop"></a>`largeop` | `bool option` |  |
| <a name="fld-mo_attrs.movablelimits"></a>`movablelimits` | `bool option` |  |
| <a name="fld-mo_attrs.accent"></a>`accent` | `bool option` |  |
| <a name="fld-mo_attrs.linebreak"></a>`linebreak` | `string option` |  |

### <a name="val-emptymoattrs"></a>`emptyMoAttrs`

```sml
val emptyMoAttrs : mo_attrs
```

Empty default [`mo_attrs`](#type-mo_attrs).

### <a name="type-mtable_attrs"></a>`mtable_attrs`

```sml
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
```

`<mtable>` formatting attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mtable_attrs.align"></a>`align` | `string option` |  |
| <a name="fld-mtable_attrs.rowalign"></a>`rowalign` | `valign list` |  |
| <a name="fld-mtable_attrs.columnalign"></a>`columnalign` | `halign list` |  |
| <a name="fld-mtable_attrs.rowspacing"></a>`rowspacing` | `length list` |  |
| <a name="fld-mtable_attrs.columnspacing"></a>`columnspacing` | `length list` |  |
| <a name="fld-mtable_attrs.rowlines"></a>`rowlines` | `line_style list` |  |
| <a name="fld-mtable_attrs.columnlines"></a>`columnlines` | `line_style list` |  |
| <a name="fld-mtable_attrs.frame"></a>`frame` | `line_style` |  |
| <a name="fld-mtable_attrs.framespacing"></a>`framespacing` | `(length * length) option` |  |
| <a name="fld-mtable_attrs.equalrows"></a>`equalrows` | `bool` |  |
| <a name="fld-mtable_attrs.equalcolumns"></a>`equalcolumns` | `bool` |  |
| <a name="fld-mtable_attrs.displaystyle"></a>`displaystyle` | `bool option` |  |
| <a name="fld-mtable_attrs.side"></a>`side` | `string option` |  |

### <a name="val-emptymtableattrs"></a>`emptyMtableAttrs`

```sml
val emptyMtableAttrs : mtable_attrs
```

Empty default [`mtable_attrs`](#type-mtable_attrs).

### <a name="type-cn_type"></a>`cn_type`

```sml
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
```

`<cn>` Content MathML numeric type (Strict &amp; Pragmatic).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cninteger"></a>`CnInteger` |  |  |
| <a name="con-cnreal"></a>`CnReal` |  |  |
| <a name="con-cndouble"></a>`CnDouble` |  |  |
| <a name="con-cnhexdouble"></a>`CnHexDouble` |  |  |
| <a name="con-cnrational"></a>`CnRational` |  |  |
| <a name="con-cncomplexcartesian"></a>`CnComplexCartesian` |  |  |
| <a name="con-cncomplexpolar"></a>`CnComplexPolar` |  |  |
| <a name="con-cnenotation"></a>`CnENotation` |  |  |
| <a name="con-cnconstant"></a>`CnConstant` |  |  |
| <a name="con-cncustom"></a>`CnCustom` | `string` |  |

### <a name="type-annotation"></a>`annotation`

```sml
datatype annotation =
    AnnotationText of {encoding : string option, cd : string option, name : string option, src : string option, body : string}
  | AnnotationXml of {encoding : string option, cd : string option, name : string option, src : string option, children : Xml.node list}
```

Annotation child of `<semantics>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-annotationtext"></a>`AnnotationText` | `{encoding : string option, cd : string option, name : string option, src : string option, body : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationtext.encoding"></a>`encoding` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationtext.cd"></a>`cd` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationtext.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationtext.src"></a>`src` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationtext.body"></a>`body` | `string` |  |
| <a name="con-annotationxml"></a>`AnnotationXml` | `{encoding : string option, cd : string option, name : string option, src : string option, children : Xml.node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationxml.encoding"></a>`encoding` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationxml.cd"></a>`cd` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationxml.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationxml.src"></a>`src` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-annotationxml.children"></a>`children` | `Xml.node list` |  |

### <a name="type-node"></a>`node`

```sml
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
```

Unified MathML AST covering ALL 36 Presentation elements, Strict &amp; Pragmatic
Content MathML, and `<semantics>` Parallel Markup.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mi"></a>`Mi` | `{attrs : common_attrs, parts : token_part list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mi.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mi.parts"></a>`parts` | `token_part list` |  |
| <a name="con-mn"></a>`Mn` | `{attrs : common_attrs, parts : token_part list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mn.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mn.parts"></a>`parts` | `token_part list` |  |
| <a name="con-mo"></a>`Mo` | `{attrs : common_attrs, moAttrs : mo_attrs, parts : token_part list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mo.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mo.moattrs"></a>`moAttrs` | `mo_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mo.parts"></a>`parts` | `token_part list` |  |
| <a name="con-mtext"></a>`Mtext` | `{attrs : common_attrs, parts : token_part list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtext.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtext.parts"></a>`parts` | `token_part list` |  |
| <a name="con-mspace"></a>`Mspace` | `{attrs : common_attrs, width : length option, height : length option, depth : length option, linebreak : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mspace.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mspace.width"></a>`width` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mspace.height"></a>`height` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mspace.depth"></a>`depth` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mspace.linebreak"></a>`linebreak` | `string option` |  |
| <a name="con-ms"></a>`Ms` | `{attrs : common_attrs, lquote : string option, rquote : string option, parts : token_part list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ms.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ms.lquote"></a>`lquote` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ms.rquote"></a>`rquote` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ms.parts"></a>`parts` | `token_part list` |  |
| <a name="con-mrow"></a>`Mrow` | `{attrs : common_attrs, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrow.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mrow.children"></a>`children` | `node list` |  |
| <a name="con-mfrac"></a>`Mfrac` | `{attrs : common_attrs, num : node, den : node, linethickness : length option, numalign : halign option, denomalign : halign option, bevelled : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.num"></a>`num` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.den"></a>`den` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.linethickness"></a>`linethickness` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.numalign"></a>`numalign` | `halign option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.denomalign"></a>`denomalign` | `halign option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.bevelled"></a>`bevelled` | `bool` |  |
| <a name="con-msqrt"></a>`Msqrt` | `{attrs : common_attrs, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msqrt.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msqrt.children"></a>`children` | `node list` |  |
| <a name="con-mroot"></a>`Mroot` | `{attrs : common_attrs, base : node, index : node}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mroot.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mroot.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mroot.index"></a>`index` | `node` |  |
| <a name="con-mstyle"></a>`Mstyle` | `{attrs : common_attrs, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstyle.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstyle.children"></a>`children` | `node list` |  |
| <a name="con-merror"></a>`Merror` | `{attrs : common_attrs, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-merror.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-merror.children"></a>`children` | `node list` |  |
| <a name="con-mpadded"></a>`Mpadded` | `{attrs : common_attrs, width : mpadded_dim option, height : mpadded_dim option, depth : mpadded_dim option, lspace : mpadded_dim option, voffset : mpadded_dim option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.width"></a>`width` | `mpadded_dim option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.height"></a>`height` | `mpadded_dim option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.depth"></a>`depth` | `mpadded_dim option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.lspace"></a>`lspace` | `mpadded_dim option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.voffset"></a>`voffset` | `mpadded_dim option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mpadded.children"></a>`children` | `node list` |  |
| <a name="con-mphantom"></a>`Mphantom` | `{attrs : common_attrs, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mphantom.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mphantom.children"></a>`children` | `node list` |  |
| <a name="con-mfenced"></a>`Mfenced` | `{attrs : common_attrs, openDelim : string, closeDelim : string, separators : string, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.opendelim"></a>`openDelim` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.closedelim"></a>`closeDelim` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.separators"></a>`separators` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfenced.children"></a>`children` | `node list` |  |
| <a name="con-menclose"></a>`Menclose` | `{attrs : common_attrs, notations : enclosure_notation list, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-menclose.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-menclose.notations"></a>`notations` | `enclosure_notation list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-menclose.children"></a>`children` | `node list` |  |
| <a name="con-msub"></a>`Msub` | `{attrs : common_attrs, base : node, sub : node, subscriptshift : length option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.sub"></a>`sub` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msub.subscriptshift"></a>`subscriptshift` | `length option` |  |
| <a name="con-msup"></a>`Msup` | `{attrs : common_attrs, base : node, sup : node, superscriptshift : length option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.sup"></a>`sup` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msup.superscriptshift"></a>`superscriptshift` | `length option` |  |
| <a name="con-msubsup"></a>`Msubsup` | `{attrs : common_attrs, base : node, sub : node, sup : node, subscriptshift : length option, superscriptshift : length option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sub"></a>`sub` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.sup"></a>`sup` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.subscriptshift"></a>`subscriptshift` | `length option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msubsup.superscriptshift"></a>`superscriptshift` | `length option` |  |
| <a name="con-munder"></a>`Munder` | `{attrs : common_attrs, base : node, under : node, accentunder : bool option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.under"></a>`under` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munder.accentunder"></a>`accentunder` | `bool option` |  |
| <a name="con-mover"></a>`Mover` | `{attrs : common_attrs, base : node, over : node, accent : bool option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.over"></a>`over` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mover.accent"></a>`accent` | `bool option` |  |
| <a name="con-munderover"></a>`Munderover` | `{attrs : common_attrs, base : node, under : node, over : node, accent : bool option, accentunder : bool option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.under"></a>`under` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.over"></a>`over` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.accent"></a>`accent` | `bool option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-munderover.accentunder"></a>`accentunder` | `bool option` |  |
| <a name="con-mmultiscripts"></a>`Mmultiscripts` | `{attrs : common_attrs, base : node, postScripts : (node option * node option) list, preScripts : (node option * node option) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmultiscripts.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmultiscripts.base"></a>`base` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmultiscripts.postscripts"></a>`postScripts` | `(node option * node option) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmultiscripts.prescripts"></a>`preScripts` | `(node option * node option) list` |  |
| <a name="con-mtable"></a>`Mtable` | `{attrs : common_attrs, tableAttrs : mtable_attrs, rows : mtable_row list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtable.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtable.tableattrs"></a>`tableAttrs` | `mtable_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtable.rows"></a>`rows` | `mtable_row list` |  |
| <a name="con-maligngroup"></a>`Maligngroup` | `{attrs : common_attrs, groupalign : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maligngroup.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maligngroup.groupalign"></a>`groupalign` | `string option` |  |
| <a name="con-malignmark"></a>`Malignmark` | `{attrs : common_attrs, edge : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-malignmark.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-malignmark.edge"></a>`edge` | `string option` |  |
| <a name="con-mstack"></a>`Mstack` | `{attrs : common_attrs, stackalign : string option, charalign : string option, position : int option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstack.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstack.stackalign"></a>`stackalign` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstack.charalign"></a>`charalign` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstack.position"></a>`position` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mstack.children"></a>`children` | `node list` |  |
| <a name="con-mlongdiv"></a>`Mlongdiv` | `{attrs : common_attrs, longdivstyle : longdiv_style, divisor : node, result : node, stackRows : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlongdiv.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlongdiv.longdivstyle"></a>`longdivstyle` | `longdiv_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlongdiv.divisor"></a>`divisor` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlongdiv.result"></a>`result` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlongdiv.stackrows"></a>`stackRows` | `node list` |  |
| <a name="con-msgroup"></a>`Msgroup` | `{attrs : common_attrs, position : int option, shift : int option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msgroup.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msgroup.position"></a>`position` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msgroup.shift"></a>`shift` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msgroup.children"></a>`children` | `node list` |  |
| <a name="con-msrow"></a>`Msrow` | `{attrs : common_attrs, position : int option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msrow.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msrow.position"></a>`position` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msrow.children"></a>`children` | `node list` |  |
| <a name="con-mscarries"></a>`Mscarries` | `{attrs : common_attrs, position : int option, location : string option, crossout : string option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarries.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarries.position"></a>`position` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarries.location"></a>`location` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarries.crossout"></a>`crossout` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarries.children"></a>`children` | `node list` |  |
| <a name="con-mscarry"></a>`Mscarry` | `{attrs : common_attrs, location : string option, crossout : string option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarry.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarry.location"></a>`location` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarry.crossout"></a>`crossout` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscarry.children"></a>`children` | `node list` |  |
| <a name="con-msline"></a>`Msline` | `{attrs : common_attrs, position : int option, length : int option, mslineThickness : length option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msline.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msline.position"></a>`position` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msline.length"></a>`length` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msline.mslinethickness"></a>`mslineThickness` | `length option` |  |
| <a name="con-maction"></a>`Maction` | `{attrs : common_attrs, actiontype : string, selection : int, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maction.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maction.actiontype"></a>`actiontype` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maction.selection"></a>`selection` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maction.children"></a>`children` | `node list` |  |
| <a name="con-cn"></a>`Cn` | `{attrs : common_attrs, cnType : cn_type, base : int option, parts : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cn.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cn.cntype"></a>`cnType` | `cn_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cn.base"></a>`base` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cn.parts"></a>`parts` | `string list` |  |
| <a name="con-ci"></a>`Ci` | `{attrs : common_attrs, ciType : string option, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ci.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ci.citype"></a>`ciType` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ci.name"></a>`name` | `string` |  |
| <a name="con-cs"></a>`Cs` | `{attrs : common_attrs, value : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cs.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cs.value"></a>`value` | `string` |  |
| <a name="con-csymbol"></a>`Csymbol` | `{attrs : common_attrs, cd : string option, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csymbol.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csymbol.cd"></a>`cd` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csymbol.name"></a>`name` | `string` |  |
| <a name="con-capply"></a>`Capply` | `{attrs : common_attrs, operator : node, qualifiers : content_qualifier list, args : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capply.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capply.operator"></a>`operator` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capply.qualifiers"></a>`qualifiers` | `content_qualifier list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capply.args"></a>`args` | `node list` |  |
| <a name="con-cbind"></a>`Cbind` | `{attrs : common_attrs, operator : node, bvars : bvar list, qualifiers : content_qualifier list, body : node}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbind.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbind.operator"></a>`operator` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbind.bvars"></a>`bvars` | `bvar list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbind.qualifiers"></a>`qualifiers` | `content_qualifier list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbind.body"></a>`body` | `node` |  |
| <a name="con-cshare"></a>`Cshare` | `{attrs : common_attrs, href : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cshare.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cshare.href"></a>`href` | `string` |  |
| <a name="con-cerror"></a>`Cerror` | `{attrs : common_attrs, operator : node, args : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cerror.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cerror.operator"></a>`operator` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cerror.args"></a>`args` | `node list` |  |
| <a name="con-cbytes"></a>`Cbytes` | `{attrs : common_attrs, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbytes.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbytes.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-cbuiltin"></a>`Cbuiltin` | `{attrs : common_attrs, name : string}` | Pragmatic empty operator/constant element, e.g. \<plus/\>, \<sin/\>, \<pi/\> |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbuiltin.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cbuiltin.name"></a>`name` | `string` |  |
| <a name="con-ccontainer"></a>`Ccontainer` | `{attrs : common_attrs, kind : string, qualifiers : content_qualifier list, items : node list}` | \<set\>, \<list\>, \<interval\>, \<vector\>, \<matrix\>, \<matrixrow\>, \<lambda\>, \<piecewise\>, \<piece\>, \<otherwise\>, \<declare\>, \<reln\>, \<fn\> |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ccontainer.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ccontainer.kind"></a>`kind` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ccontainer.qualifiers"></a>`qualifiers` | `content_qualifier list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ccontainer.items"></a>`items` | `node list` |  |
| <a name="con-semantics"></a>`Semantics` | `{attrs : common_attrs, body : node, annotations : annotation list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semantics.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semantics.body"></a>`body` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semantics.annotations"></a>`annotations` | `annotation list` |  |
| <a name="con-rawelem"></a>`RawElem` | `Xml.element` |  |

## Presentation Tokens (6)

## Presentation General Layout (10)

## Presentation Scripts &amp; Limits (7)

## Presentation Tables &amp; Alignment (5)

## Presentation Elementary Math (MathML 3.0 section 3.6, 7 elements)

## Presentation Enlivening (1)

## Content MathML (Strict + Pragmatic, MathML 3.0 Ch. 4)

## Parallel Markup &amp; Mixing (MathML 3.0 Ch. 5)

## Lossless Foreign / Unknown Element

### <a name="type-mtable_row"></a>`mtable_row`

```sml
datatype mtable_row =
    Mtr of {attrs : common_attrs, cells : mtable_cell list}
  | Mlabeledtr of {attrs : common_attrs, label : mtable_cell, cells : mtable_cell list}
```

Row element inside an `<mtable>` (`<mtr>` or `<mlabeledtr>`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtr"></a>`Mtr` | `{attrs : common_attrs, cells : mtable_cell list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtr.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtr.cells"></a>`cells` | `mtable_cell list` |  |
| <a name="con-mlabeledtr"></a>`Mlabeledtr` | `{attrs : common_attrs, label : mtable_cell, cells : mtable_cell list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlabeledtr.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlabeledtr.label"></a>`label` | `mtable_cell` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mlabeledtr.cells"></a>`cells` | `mtable_cell list` |  |

### <a name="type-mtable_cell"></a>`mtable_cell`

```sml
datatype mtable_cell =
    Mtd of {attrs : common_attrs, rowspan : int, columnspan : int, rowalign : valign option, columnalign : halign option, children : node list}
```

Cell element (`<mtd>`) inside a table row.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtd"></a>`Mtd` | `{attrs : common_attrs, rowspan : int, columnspan : int, rowalign : valign option, columnalign : halign option, children : node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.rowspan"></a>`rowspan` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.columnspan"></a>`columnspan` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.rowalign"></a>`rowalign` | `valign option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.columnalign"></a>`columnalign` | `halign option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtd.children"></a>`children` | `node list` |  |

### <a name="type-bvar"></a>`bvar`

```sml
datatype bvar =
    Bvar of {attrs : common_attrs, var : node, degree : node option}
```

Bound variable declaration (`<bvar>`) for Content MathML `<bind>` and `<apply>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bvar"></a>`Bvar` | `{attrs : common_attrs, var : node, degree : node option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bvar.attrs"></a>`attrs` | `common_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bvar.var"></a>`var` | `node` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bvar.degree"></a>`degree` | `node option` |  |

### <a name="type-content_qualifier"></a>`content_qualifier`

```sml
datatype content_qualifier =
    QualBvar of bvar
  | QualLowlimit of node
  | QualUplimit of node
  | QualDegree of node
  | QualLogbase of node
  | QualCondition of node
  | QualDomainOfApp of node
  | QualMomentAbout of node
  | QualInterval of node * node
```

Qualifier child of a Pragmatic Content MathML `<apply>` or `<bind>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-qualbvar"></a>`QualBvar` | `bvar` |  |
| <a name="con-quallowlimit"></a>`QualLowlimit` | `node` |  |
| <a name="con-qualuplimit"></a>`QualUplimit` | `node` |  |
| <a name="con-qualdegree"></a>`QualDegree` | `node` |  |
| <a name="con-quallogbase"></a>`QualLogbase` | `node` |  |
| <a name="con-qualcondition"></a>`QualCondition` | `node` |  |
| <a name="con-qualdomainofapp"></a>`QualDomainOfApp` | `node` |  |
| <a name="con-qualmomentabout"></a>`QualMomentAbout` | `node` |  |
| <a name="con-qualinterval"></a>`QualInterval` | `node * node` |  |

### <a name="type-document"></a>`document`

```sml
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
```

Complete `<math>` document root.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.display"></a>`display` | `display_mode` |  |
| <a name="fld-document.dir"></a>`dir` | `direction option` |  |
| <a name="fld-document.maxwidth"></a>`maxwidth` | `length option` |  |
| <a name="fld-document.overflow"></a>`overflow` | `overflow_mode option` |  |
| <a name="fld-document.alttext"></a>`alttext` | `string option` |  |
| <a name="fld-document.altimg"></a>`altimg` | `string option` |  |
| <a name="fld-document.cdgroup"></a>`cdgroup` | `string option` |  |
| <a name="fld-document.attrs"></a>`attrs` | `common_attrs` |  |
| <a name="fld-document.body"></a>`body` | `node list` |  |
| <a name="fld-document.xmldoc"></a>`xmlDoc` | `Xml.document option` |  |

## Attribute, Length, and Text Helpers

### <a name="val-parselength"></a>`parseLength`

```sml
val parseLength : string -> length option
```

`parseLength s` parses a MathML length (`em`, `ex`, `px`, `in`, `cm`, `mm`, `pt`, `pc`, `%`, namedspace, or unitless number).

**Example** `case MathmlTypes.parseLength "1.5em" of SOME (MathmlTypes.Em _) => true | _ => false`

### <a name="val-formatlength"></a>`formatLength`

```sml
val formatLength : length -> string
```

`formatLength l` formats `l` back to canonical MathML syntax.

### <a name="val-lengthtopt"></a>`lengthToPt`

```sml
val lengthToPt : {emPt : real, exPt : real, refPt : real} -> length -> real
```

`lengthToPt {emPt, exPt, refPt} l` resolves `l` into typographic points (`1 in = 72 pt`, `1 px = 0.75 pt`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lengthtopt.empt"></a>`emPt` | `real` |  |
| <a name="fld-lengthtopt.expt"></a>`exPt` | `real` |  |
| <a name="fld-lengthtopt.refpt"></a>`refPt` | `real` |  |

### <a name="val-parsempaddeddim"></a>`parseMpaddedDim`

```sml
val parseMpaddedDim : string -> mpadded_dim option
```

`parseMpaddedDim s` parses a MathML `<mpadded>` pseudo-unit dimension (e.g., `"+0.5em"`, `"2width"`, `"+1height"`).

### <a name="val-formatmpaddeddim"></a>`formatMpaddedDim`

```sml
val formatMpaddedDim : mpadded_dim -> string
```

`formatMpaddedDim d` formats `d` as an `<mpadded>` attribute string.

### <a name="val-parseenclosure"></a>`parseEnclosure`

```sml
val parseEnclosure : string -> enclosure_notation
```

`parseEnclosure s` parses a single `<menclose>` notation keyword.

### <a name="val-enclosuretostring"></a>`enclosureToString`

```sml
val enclosureToString : enclosure_notation -> string
```

`enclosureToString e` formats an `<menclose>` notation keyword.

### <a name="val-parselongdivstyle"></a>`parseLongdivStyle`

```sml
val parseLongdivStyle : string -> longdiv_style
```

`parseLongdivStyle s` parses a `<mlongdiv longdivstyle="...">` keyword.

### <a name="val-longdivstyletostring"></a>`longdivStyleToString`

```sml
val longdivStyleToString : longdiv_style -> string
```

`longdivStyleToString s` formats a [`longdiv_style`](#type-longdiv_style) keyword.

### <a name="val-tokentext"></a>`tokenText`

```sml
val tokenText : token_part list -> string
```

`tokenText parts` concatenates all text and `<mglyph alt>` segments in `parts`.

### <a name="val-attrsof"></a>`attrsOf`

```sml
val attrsOf : node -> common_attrs
```

`attrsOf n` returns the [`common_attrs`](#type-common_attrs) of `n` (or [`emptyAttrs`](#val-emptyattrs) for [`RawElem`](#con-rawelem)).

## See also

[`MATHML_OP_DICT`](../sig/MATHML_OP_DICT.md), [`MATHML_XML`](../sig/MATHML_XML.md), [`MATHML_CONTENT`](../sig/MATHML_CONTENT.md), [`MATHML_VALIDATE`](../sig/MATHML_VALIDATE.md)

---

<sub>Generated by runedoc from lib/mathml/mathml\_types\_sig.sml; do not edit.</sub>
