(* MathmlBuild: Ergonomic combinator DSL for Presentation, Content, Parallel,
   and MathML 4.0 intent authoring (docs/plans/lib/mathml.md, M3).

   Implements: MATHML_BUILD *)
structure MathmlBuild :> MATHML_BUILD =
struct
  val ea = MathmlTypes.emptyAttrs

  fun math disp body : MathmlTypes.document = {
    display = disp, dir = NONE, maxwidth = NONE, overflow = NONE,
    alttext = NONE, altimg = NONE, cdgroup = NONE, attrs = ea,
    body = body, xmlDoc = NONE
  }

  fun mi s = MathmlTypes.Mi {attrs = ea, parts = [MathmlTypes.TokText s]}
  fun mn s = MathmlTypes.Mn {attrs = ea, parts = [MathmlTypes.TokText s]}
  fun mo s = MathmlTypes.Mo {attrs = ea, moAttrs = MathmlTypes.emptyMoAttrs, parts = [MathmlTypes.TokText s]}
  fun mtext s = MathmlTypes.Mtext {attrs = ea, parts = [MathmlTypes.TokText s]}
  fun mspace w = MathmlTypes.Mspace {attrs = ea, width = SOME w, height = NONE, depth = NONE, linebreak = NONE}
  fun mrow cs = MathmlTypes.Mrow {attrs = ea, children = cs}
  fun mfrac (n, d) = MathmlTypes.Mfrac {attrs = ea, num = n, den = d, linethickness = NONE, numalign = NONE, denomalign = NONE, bevelled = false}
  fun msqrt cs = MathmlTypes.Msqrt {attrs = ea, children = cs}
  fun mroot (b, i) = MathmlTypes.Mroot {attrs = ea, base = b, index = i}
  fun msub (b, s) = MathmlTypes.Msub {attrs = ea, base = b, sub = s, subscriptshift = NONE}
  fun msup (b, s) = MathmlTypes.Msup {attrs = ea, base = b, sup = s, superscriptshift = NONE}
  fun msubsup (b, sb, sp) = MathmlTypes.Msubsup {attrs = ea, base = b, sub = sb, sup = sp, subscriptshift = NONE, superscriptshift = NONE}
  fun munder (b, u) = MathmlTypes.Munder {attrs = ea, base = b, under = u, accentunder = NONE}
  fun mover (b, o0) = MathmlTypes.Mover {attrs = ea, base = b, over = o0, accent = NONE}
  fun munderover (b, u, o0) = MathmlTypes.Munderover {attrs = ea, base = b, under = u, over = o0, accent = NONE, accentunder = NONE}
  fun mfenced {openDelim, closeDelim, separators} cs =
    MathmlTypes.Mfenced {attrs = ea, openDelim = openDelim, closeDelim = closeDelim, separators = separators, children = cs}
  fun menclose nots cs = MathmlTypes.Menclose {attrs = ea, notations = nots, children = cs}

  fun mtable rows =
    MathmlTypes.Mtable {
      attrs = ea, tableAttrs = MathmlTypes.emptyMtableAttrs,
      rows = List.map (fn r =>
        MathmlTypes.Mtr {
          attrs = ea,
          cells = List.map (fn c => MathmlTypes.Mtd {attrs = ea, rowspan = 1, columnspan = 1, rowalign = NONE, columnalign = NONE, children = [c]}) r
        }) rows
    }

  fun cnInt n = MathmlTypes.Cn {attrs = ea, cnType = MathmlTypes.CnInteger, base = NONE, parts = [String.translate (fn #"~" => "-" | c => String.str c) (IntInf.toString n)]}
  fun cnReal x = MathmlTypes.Cn {attrs = ea, cnType = MathmlTypes.CnReal, base = NONE, parts = [String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.GEN (SOME 12)) x)]}
  fun ci name = MathmlTypes.Ci {attrs = ea, ciType = NONE, name = name}
  fun csymbol {cd, name} = MathmlTypes.Csymbol {attrs = ea, cd = SOME cd, name = name}
  fun cbuiltin name = MathmlTypes.Cbuiltin {attrs = ea, name = name}
  fun capply (f, args) = MathmlTypes.Capply {attrs = ea, operator = f, qualifiers = [], args = args}
  fun semantics (b, anns) = MathmlTypes.Semantics {attrs = ea, body = b, annotations = anns}

  fun mapAttrs (f : MathmlTypes.common_attrs -> MathmlTypes.common_attrs) (n : MathmlTypes.node) : MathmlTypes.node =
    case n of
      MathmlTypes.Mi {attrs, parts} => MathmlTypes.Mi {attrs = f attrs, parts = parts}
    | MathmlTypes.Mn {attrs, parts} => MathmlTypes.Mn {attrs = f attrs, parts = parts}
    | MathmlTypes.Mo {attrs, moAttrs, parts} => MathmlTypes.Mo {attrs = f attrs, moAttrs = moAttrs, parts = parts}
    | MathmlTypes.Mtext {attrs, parts} => MathmlTypes.Mtext {attrs = f attrs, parts = parts}
    | MathmlTypes.Mspace {attrs, width, height, depth, linebreak} =>
        MathmlTypes.Mspace {attrs = f attrs, width = width, height = height, depth = depth, linebreak = linebreak}
    | MathmlTypes.Ms {attrs, lquote, rquote, parts} =>
        MathmlTypes.Ms {attrs = f attrs, lquote = lquote, rquote = rquote, parts = parts}
    | MathmlTypes.Mrow {attrs, children} => MathmlTypes.Mrow {attrs = f attrs, children = children}
    | MathmlTypes.Mfrac {attrs, num, den, linethickness, numalign, denomalign, bevelled} =>
        MathmlTypes.Mfrac {attrs = f attrs, num = num, den = den, linethickness = linethickness, numalign = numalign, denomalign = denomalign, bevelled = bevelled}
    | MathmlTypes.Msqrt {attrs, children} => MathmlTypes.Msqrt {attrs = f attrs, children = children}
    | MathmlTypes.Mroot {attrs, base, index} => MathmlTypes.Mroot {attrs = f attrs, base = base, index = index}
    | MathmlTypes.Mstyle {attrs, children} => MathmlTypes.Mstyle {attrs = f attrs, children = children}
    | MathmlTypes.Merror {attrs, children} => MathmlTypes.Merror {attrs = f attrs, children = children}
    | MathmlTypes.Mpadded {attrs, width, height, depth, lspace, voffset, children} =>
        MathmlTypes.Mpadded {attrs = f attrs, width = width, height = height, depth = depth, lspace = lspace, voffset = voffset, children = children}
    | MathmlTypes.Mphantom {attrs, children} => MathmlTypes.Mphantom {attrs = f attrs, children = children}
    | MathmlTypes.Mfenced {attrs, openDelim, closeDelim, separators, children} =>
        MathmlTypes.Mfenced {attrs = f attrs, openDelim = openDelim, closeDelim = closeDelim, separators = separators, children = children}
    | MathmlTypes.Menclose {attrs, notations, children} => MathmlTypes.Menclose {attrs = f attrs, notations = notations, children = children}
    | MathmlTypes.Msub {attrs, base, sub, subscriptshift} => MathmlTypes.Msub {attrs = f attrs, base = base, sub = sub, subscriptshift = subscriptshift}
    | MathmlTypes.Msup {attrs, base, sup, superscriptshift} => MathmlTypes.Msup {attrs = f attrs, base = base, sup = sup, superscriptshift = superscriptshift}
    | MathmlTypes.Msubsup {attrs, base, sub, sup, subscriptshift, superscriptshift} =>
        MathmlTypes.Msubsup {attrs = f attrs, base = base, sub = sub, sup = sup, subscriptshift = subscriptshift, superscriptshift = superscriptshift}
    | MathmlTypes.Munder {attrs, base, under, accentunder} => MathmlTypes.Munder {attrs = f attrs, base = base, under = under, accentunder = accentunder}
    | MathmlTypes.Mover {attrs, base, over, accent} => MathmlTypes.Mover {attrs = f attrs, base = base, over = over, accent = accent}
    | MathmlTypes.Munderover {attrs, base, under, over, accent, accentunder} =>
        MathmlTypes.Munderover {attrs = f attrs, base = base, under = under, over = over, accent = accent, accentunder = accentunder}
    | MathmlTypes.Mmultiscripts {attrs, base, postScripts, preScripts} =>
        MathmlTypes.Mmultiscripts {attrs = f attrs, base = base, postScripts = postScripts, preScripts = preScripts}
    | MathmlTypes.Mtable {attrs, tableAttrs, rows} => MathmlTypes.Mtable {attrs = f attrs, tableAttrs = tableAttrs, rows = rows}
    | MathmlTypes.Maligngroup {attrs, groupalign} => MathmlTypes.Maligngroup {attrs = f attrs, groupalign = groupalign}
    | MathmlTypes.Malignmark {attrs, edge} => MathmlTypes.Malignmark {attrs = f attrs, edge = edge}
    | MathmlTypes.Mstack {attrs, stackalign, charalign, position, children} =>
        MathmlTypes.Mstack {attrs = f attrs, stackalign = stackalign, charalign = charalign, position = position, children = children}
    | MathmlTypes.Mlongdiv {attrs, longdivstyle, divisor, result, stackRows} =>
        MathmlTypes.Mlongdiv {attrs = f attrs, longdivstyle = longdivstyle, divisor = divisor, result = result, stackRows = stackRows}
    | MathmlTypes.Msgroup {attrs, position, shift, children} =>
        MathmlTypes.Msgroup {attrs = f attrs, position = position, shift = shift, children = children}
    | MathmlTypes.Msrow {attrs, position, children} =>
        MathmlTypes.Msrow {attrs = f attrs, position = position, children = children}
    | MathmlTypes.Mscarries {attrs, position, location, crossout, children} =>
        MathmlTypes.Mscarries {attrs = f attrs, position = position, location = location, crossout = crossout, children = children}
    | MathmlTypes.Mscarry {attrs, location, crossout, children} =>
        MathmlTypes.Mscarry {attrs = f attrs, location = location, crossout = crossout, children = children}
    | MathmlTypes.Msline {attrs, position, length = len, mslineThickness} =>
        MathmlTypes.Msline {attrs = f attrs, position = position, length = len, mslineThickness = mslineThickness}
    | MathmlTypes.Maction {attrs, actiontype, selection, children} =>
        MathmlTypes.Maction {attrs = f attrs, actiontype = actiontype, selection = selection, children = children}
    | MathmlTypes.Cn {attrs, cnType, base, parts} =>
        MathmlTypes.Cn {attrs = f attrs, cnType = cnType, base = base, parts = parts}
    | MathmlTypes.Ci {attrs, ciType, name} => MathmlTypes.Ci {attrs = f attrs, ciType = ciType, name = name}
    | MathmlTypes.Cs {attrs, value} => MathmlTypes.Cs {attrs = f attrs, value = value}
    | MathmlTypes.Csymbol {attrs, cd, name} => MathmlTypes.Csymbol {attrs = f attrs, cd = cd, name = name}
    | MathmlTypes.Capply {attrs, operator = opN, qualifiers, args} =>
        MathmlTypes.Capply {attrs = f attrs, operator = opN, qualifiers = qualifiers, args = args}
    | MathmlTypes.Cbind {attrs, operator = opN, bvars, qualifiers, body} =>
        MathmlTypes.Cbind {attrs = f attrs, operator = opN, bvars = bvars, qualifiers = qualifiers, body = body}
    | MathmlTypes.Cshare {attrs, href} => MathmlTypes.Cshare {attrs = f attrs, href = href}
    | MathmlTypes.Cerror {attrs, operator = opN, args} => MathmlTypes.Cerror {attrs = f attrs, operator = opN, args = args}
    | MathmlTypes.Cbytes {attrs, data} => MathmlTypes.Cbytes {attrs = f attrs, data = data}
    | MathmlTypes.Cbuiltin {attrs, name} => MathmlTypes.Cbuiltin {attrs = f attrs, name = name}
    | MathmlTypes.Ccontainer {attrs, kind, qualifiers, items} =>
        MathmlTypes.Ccontainer {attrs = f attrs, kind = kind, qualifiers = qualifiers, items = items}
    | MathmlTypes.Semantics {attrs, body, annotations} => MathmlTypes.Semantics {attrs = f attrs, body = body, annotations = annotations}
    | MathmlTypes.RawElem e => MathmlTypes.RawElem e

  fun withIntent s = mapAttrs (fn a => {
    id = #id a, xref = #xref a, class = #class a, style = #style a, href = #href a,
    dir = #dir a, mathcolor = #mathcolor a, mathbackground = #mathbackground a,
    mathsize = #mathsize a, mathvariant = #mathvariant a, displaystyle = #displaystyle a,
    scriptlevel = #scriptlevel a, intent = SOME s, arg = #arg a, extraAttrs = #extraAttrs a
  })

  fun withArg s = mapAttrs (fn a => {
    id = #id a, xref = #xref a, class = #class a, style = #style a, href = #href a,
    dir = #dir a, mathcolor = #mathcolor a, mathbackground = #mathbackground a,
    mathsize = #mathsize a, mathvariant = #mathvariant a, displaystyle = #displaystyle a,
    scriptlevel = #scriptlevel a, intent = #intent a, arg = SOME s, extraAttrs = #extraAttrs a
  })

  fun withColor c = mapAttrs (fn a => {
    id = #id a, xref = #xref a, class = #class a, style = #style a, href = #href a,
    dir = #dir a, mathcolor = SOME c, mathbackground = #mathbackground a,
    mathsize = #mathsize a, mathvariant = #mathvariant a, displaystyle = #displaystyle a,
    scriptlevel = #scriptlevel a, intent = #intent a, arg = #arg a, extraAttrs = #extraAttrs a
  })

  fun withVariant v = mapAttrs (fn a => {
    id = #id a, xref = #xref a, class = #class a, style = #style a, href = #href a,
    dir = #dir a, mathcolor = #mathcolor a, mathbackground = #mathbackground a,
    mathsize = #mathsize a, mathvariant = SOME v, displaystyle = #displaystyle a,
    scriptlevel = #scriptlevel a, intent = #intent a, arg = #arg a, extraAttrs = #extraAttrs a
  })
end
