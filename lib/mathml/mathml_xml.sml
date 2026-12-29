(* MathmlXml: W3C MathML 3.0 / Core / 4.0 XML parser, serializer, section 2.1.7
   whitespace normalizer, <mfenced> expander, and parallel-markup id/xref
   navigator built on lib/xml and lib/entities (docs/plans/lib/mathml.md, M3).

   Implements: MATHML_XML *)
structure MathmlXml :> MATHML_XML =
struct
  datatype ns_mode =
      DefaultNamespace
    | PrefixedNamespace of string
    | NoNamespace

  type parse_options = {
    limits : MathmlLimits.limits,
    htmlEntities : bool,
    normalizeWhitespace : bool
  }

  val defaultParseOptions : parse_options = {
    limits = MathmlLimits.defaults,
    htmlEntities = false,
    normalizeWhitespace = true
  }

  val htmlParseOptions : parse_options = {
    limits = MathmlLimits.defaults,
    htmlEntities = true,
    normalizeWhitespace = true
  }

  (* Complete list of W3C MathML 3.0 Pragmatic empty Content operator/constant elements *)
  val contentBuiltinNames : string list = [
    (* Arithmetic & algebra *)
    "plus", "minus", "times", "divide", "power", "root", "quotient", "rem", "factorial",
    "abs", "conjugate", "arg", "real", "imaginary", "floor", "ceiling", "gcd", "lcm", "max", "min",
    (* Logic & relations *)
    "and", "or", "xor", "not", "implies", "equivalent", "forall", "exists",
    "eq", "neq", "gt", "lt", "geq", "leq", "approx", "factorof",
    (* Elementary classical functions *)
    "sin", "cos", "tan", "sec", "csc", "cot", "sinh", "cosh", "tanh", "sech", "csch", "coth",
    "arcsin", "arccos", "arctan", "arccosh", "arccot", "arccoth", "arccsc", "arccsch",
    "arcsec", "arcsech", "arcsinh", "arctanh", "exp", "ln", "log",
    (* Calculus & vector calculus *)
    "int", "diff", "partialdiff", "divergence", "grad", "curl", "laplacian", "limit", "tendsto",
    (* Sets, sequences, functions, linear algebra, statistics *)
    "union", "intersect", "in", "notin", "subset", "prsubset", "notsubset", "notprsubset",
    "setdiff", "card", "cartesianproduct", "sum", "product",
    "compose", "ident", "domain", "codomain", "image", "inverse",
    "determinant", "transpose", "selector", "vectorproduct", "scalarproduct", "outerproduct",
    "mean", "sdev", "variance", "median", "mode", "moment",
    (* Constants & sets *)
    "integers", "reals", "rationals", "naturalnumbers", "complexes", "primes",
    "exponentiale", "imaginaryi", "notanumber", "true", "false", "emptyset", "pi", "eulergamma", "infinity"
  ]

  val contentContainerNames : string list = [
    "set", "list", "interval", "vector", "matrix", "matrixrow",
    "lambda", "piecewise", "piece", "otherwise", "declare", "reln", "fn"
  ]

  fun isMember (x : string, xs : string list) = List.exists (fn y => y = x) xs

  fun isMathWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  (* MathML 3.0 section 2.1.7 whitespace trimming & internal ASCII whitespace collapse *)
  fun collapseMathWs (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun lp (i, prevWs, started) =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if isMathWs c then lp (i + 1, started, started)
            else
              (if prevWs then CharBuf.pushChar (buf, #" ") else ();
               CharBuf.pushChar (buf, c);
               lp (i + 1, false, true))
          end
    in lp (0, false, false) end

  (* Collapse internal ASCII whitespace runs to a single space, optionally keeping leading/trailing space *)
  fun collapseWsKeep (keepLead : bool, keepTrail : bool, s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun lp (i, prevWs, started) =
        if i >= n then
          (if prevWs andalso keepTrail andalso (started orelse keepLead) then CharBuf.pushChar (buf, #" ") else ();
           CharBuf.toString buf)
        else
          let val c = String.sub (s, i)
          in
            if isMathWs c then lp (i + 1, started orelse keepLead, started)
            else
              (if prevWs then CharBuf.pushChar (buf, #" ") else ();
               CharBuf.pushChar (buf, c);
               lp (i + 1, false, true))
          end
    in lp (0, false, false) end

  (* Strict, overflow-safe ASCII decimal integer parser returning IntInf.int option. *)
  fun parseAsciiIntInf (raw : string) : IntInf.int option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            case String.sub (s, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          fun lp (i, acc) =
            if i >= n then SOME (if neg then IntInf.~ acc else acc)
            else
              let val c = String.sub (s, i)
              in
                if Char.isDigit c then
                  lp (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                else NONE
              end
        in
          if start >= n then NONE else lp (start, IntInf.fromInt 0)
        end
    end

  fun parseAsciiIntBounded (lo : int, hi : int) (raw : string) : int option =
    case parseAsciiIntInf raw of
      NONE => NONE
    | SOME v =>
        if IntInf.< (v, IntInf.fromInt lo) orelse IntInf.> (v, IntInf.fromInt hi) then NONE
        else SOME (IntInf.toInt v)

  fun getAttr (el : Xml.element, name : string) : string option =
    Option.map #value (List.find (fn a => #localName (#name a) = name andalso #uri (#name a) = NONE) (#attributes el))

  fun getXmlAttr (el : Xml.element, localN : string) : string option =
    Option.map #value (List.find (fn a => #localName (#name a) = localN andalso #uri (#name a) = SOME XmlName.xmlNamespace) (#attributes el))

  fun parseBoolOpt sOpt =
    case Option.map (fn s => Ascii.toLower (Ascii.trim s)) sOpt of
      SOME "true" => SOME true
    | SOME "false" => SOME false
    | _ => NONE

  fun parseDirOpt sOpt =
    case Option.map (fn s => Ascii.toLower (Ascii.trim s)) sOpt of
      SOME "ltr" => SOME MathmlTypes.Ltr
    | SOME "rtl" => SOME MathmlTypes.Rtl
    | _ => NONE

  fun parseHalign s =
    case Ascii.toLower (Ascii.trim s) of
      "left" => MathmlTypes.AlignLeft
    | "right" => MathmlTypes.AlignRight
    | _ => MathmlTypes.AlignCenter

  fun parseValign s =
    case Ascii.toLower (Ascii.trim s) of
      "top" => MathmlTypes.VAlignTop
    | "bottom" => MathmlTypes.VAlignBottom
    | "center" => MathmlTypes.VAlignCenter
    | "axis" => MathmlTypes.VAlignAxis
    | _ => MathmlTypes.VAlignBaseline

  fun parseLineStyle s =
    case Ascii.toLower (Ascii.trim s) of
      "solid" => MathmlTypes.LineSolid
    | "dashed" => MathmlTypes.LineDashed
    | _ => MathmlTypes.LineNone

  val knownCommonNames = [
    "id", "xref", "class", "style", "href", "dir", "mathcolor", "mathbackground",
    "mathsize", "mathvariant", "displaystyle", "scriptlevel", "intent", "arg"
  ]

  fun parseCommonAttrs (el : Xml.element, handledExtra : string list) : MathmlTypes.common_attrs =
    let
      val extras = List.mapPartial (fn a =>
        let
          val qn = #name a
          val ln = #localName qn
          val isUnqualified = (#uri qn = NONE)
          val isXmlId = (#uri qn = SOME XmlName.xmlNamespace andalso ln = "id")
        in
          if isXmlId orelse (isUnqualified andalso (isMember (ln, knownCommonNames) orelse isMember (ln, handledExtra))) then
            NONE
          else SOME (XmlName.qualifiedName qn, #value a)
        end) (#attributes el)
    in
      {
        id = case getAttr (el, "id") of SOME v => SOME v | NONE => getXmlAttr (el, "id"),
        xref = getAttr (el, "xref"),
        class = getAttr (el, "class"),
        style = getAttr (el, "style"),
        href = getAttr (el, "href"),
        dir = parseDirOpt (getAttr (el, "dir")),
        mathcolor = getAttr (el, "mathcolor"),
        mathbackground = getAttr (el, "mathbackground"),
        mathsize = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "mathsize")),
        mathvariant = Option.mapPartial MathmlOpDict.parseVariant (getAttr (el, "mathvariant")),
        displaystyle = parseBoolOpt (getAttr (el, "displaystyle")),
        scriptlevel = getAttr (el, "scriptlevel"),
        intent = getAttr (el, "intent"),
        arg = getAttr (el, "arg"),
        extraAttrs = extras
      }
    end

  fun elemChildren (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element e => SOME e | _ => NONE) (#children el)

  fun checkTokenLen (lim : MathmlLimits.limits, len : int) : unit =
    if len > #maxTokenChars lim then
      MathmlError.fail (MathmlError.LimitExceeded, "MML-TOK-LIMIT", "MathML token text exceeds maxTokenChars")
    else ()

  fun textContent (lim : MathmlLimits.limits, el : Xml.element, normWs : bool) : string =
    let
      val chunks = List.mapPartial (fn Xml.Text s => SOME s | _ => NONE) (#children el)
      val rawLen = List.foldl (fn (s, a) => a + String.size s) 0 chunks
      val () = checkTokenLen (lim, rawLen)
      val raw = String.concat chunks
      val preserve = getXmlAttr (el, "space") = SOME "preserve"
    in if normWs andalso not preserve then collapseMathWs raw else raw end

  fun parseTokenParts (lim : MathmlLimits.limits, el : Xml.element, normWs : bool) : MathmlTypes.token_part list =
    let
      val preserve = getXmlAttr (el, "space") = SOME "preserve"
      val rawParts = List.mapPartial (fn nd =>
        case nd of
          Xml.Text s => SOME (MathmlTypes.TokText s)
        | Xml.Element sub =>
            let val ln = #localName (#name sub)
            in
              if ln = "mglyph" then
                SOME (MathmlTypes.TokGlyph {
                  src = getAttr (sub, "src"),
                  alt = Option.getOpt (getAttr (sub, "alt"), ""),
                  width = Option.mapPartial MathmlTypes.parseLength (getAttr (sub, "width")),
                  height = Option.mapPartial MathmlTypes.parseLength (getAttr (sub, "height")),
                  valign = Option.mapPartial MathmlTypes.parseLength (getAttr (sub, "valign"))
                })
              else if ln = "malignmark" then
                SOME (MathmlTypes.TokAlignMark (Option.getOpt (getAttr (sub, "edge"), "left")))
              else NONE
            end
        | _ => NONE) (#children el)
      val rawChars = List.foldl (fn (p, a) => a + (case p of MathmlTypes.TokText s => String.size s | _ => 1)) 0 rawParts
      val () = checkTokenLen (lim, rawChars)
      val total = List.length rawParts
      fun normParts (_, [], acc) = List.rev acc
        | normParts (idx, p :: ps, acc) =
            case p of
              MathmlTypes.TokText s =>
                let
                  val t =
                    if normWs andalso not preserve then
                      collapseWsKeep (idx > 0, idx + 1 < total, s)
                    else s
                in
                  if t = "" then normParts (idx + 1, ps, acc)
                  else normParts (idx + 1, ps, MathmlTypes.TokText t :: acc)
                end
            | other => normParts (idx + 1, ps, other :: acc)
    in normParts (0, rawParts, []) end

  fun emptyMrow () = MathmlTypes.Mrow {attrs = MathmlTypes.emptyAttrs, children = []}

  fun parseElementShared (lim : MathmlLimits.limits, normWs : bool,
                          nodeCount : int ref, cellCount : int ref, mstackCount : int ref) (rootEl : Xml.element) : MathmlTypes.node =
    let
      val maxTableCells = Int.max (#maxTableCells lim, 0)
      val maxMstackCells = Int.max (#maxMstackCells lim, 0)
      val maxTableCellsInf = IntInf.fromInt maxTableCells
      val maxMstackCellsInf = IntInf.fromInt maxMstackCells

      fun tickNode depth =
        (nodeCount := !nodeCount + 1;
         if depth > #maxDepth lim then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-DEPTH", "MathML nesting depth exceeds maxDepth")
         else if !nodeCount > #maxNodes lim then
           MathmlError.fail (MathmlError.LimitExceeded, "MML-NODES", "MathML node count exceeds maxNodes")
         else ())

      fun tickMstack delta =
        let val next = IntInf.+ (IntInf.fromInt (!mstackCount), delta)
        in
          if IntInf.> (next, maxMstackCellsInf) then
            MathmlError.fail (MathmlError.LimitExceeded, "MML-MSTACK", "mstack cells exceed maxMstackCells")
          else mstackCount := IntInf.toInt next
        end

      fun parseSpanAttr (rawOpt : string option) : int =
        case rawOpt of
          NONE => 1
        | SOME raw =>
            (case parseAsciiIntInf raw of
               NONE => 1
             | SOME n =>
                 if IntInf.< (n, IntInf.fromInt 1) then 1
                 else if IntInf.> (n, maxTableCellsInf) then
                   MathmlError.fail (MathmlError.LimitExceeded, "MML-TABLE-SPAN", "mtable rowspan/columnspan exceeds maxTableCells")
                 else IntInf.toInt n)

      fun parseMoAttrs el : MathmlTypes.mo_attrs = {
        form = (case Option.map Ascii.toLower (getAttr (el, "form")) of
                  SOME "prefix" => SOME MathmlOpDict.Prefix
                | SOME "infix" => SOME MathmlOpDict.Infix
                | SOME "postfix" => SOME MathmlOpDict.Postfix
                | _ => NONE),
        fence = parseBoolOpt (getAttr (el, "fence")),
        separator = parseBoolOpt (getAttr (el, "separator")),
        lspace = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "lspace")),
        rspace = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "rspace")),
        stretchy = parseBoolOpt (getAttr (el, "stretchy")),
        symmetric = parseBoolOpt (getAttr (el, "symmetric")),
        maxsize = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "maxsize")),
        minsize = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "minsize")),
        largeop = parseBoolOpt (getAttr (el, "largeop")),
        movablelimits = parseBoolOpt (getAttr (el, "movablelimits")),
        accent = parseBoolOpt (getAttr (el, "accent")),
        linebreak = getAttr (el, "linebreak")
      }

      fun parseTableAttrs el : MathmlTypes.mtable_attrs = {
        align = getAttr (el, "align"),
        rowalign = case getAttr (el, "rowalign") of SOME s => List.map parseValign (String.tokens Char.isSpace s) | NONE => [],
        columnalign = case getAttr (el, "columnalign") of SOME s => List.map parseHalign (String.tokens Char.isSpace s) | NONE => [],
        rowspacing = case getAttr (el, "rowspacing") of SOME s => List.mapPartial MathmlTypes.parseLength (String.tokens Char.isSpace s) | NONE => [],
        columnspacing = case getAttr (el, "columnspacing") of SOME s => List.mapPartial MathmlTypes.parseLength (String.tokens Char.isSpace s) | NONE => [],
        rowlines = case getAttr (el, "rowlines") of SOME s => List.map parseLineStyle (String.tokens Char.isSpace s) | NONE => [],
        columnlines = case getAttr (el, "columnlines") of SOME s => List.map parseLineStyle (String.tokens Char.isSpace s) | NONE => [],
        frame = Option.getOpt (Option.map parseLineStyle (getAttr (el, "frame")), MathmlTypes.LineNone),
        framespacing =
          (case getAttr (el, "framespacing") of
             SOME s =>
               (case List.mapPartial MathmlTypes.parseLength (String.tokens Char.isSpace s) of
                  [a, b] => SOME (a, b) | _ => NONE)
           | NONE => NONE),
        equalrows = Option.getOpt (parseBoolOpt (getAttr (el, "equalrows")), false),
        equalcolumns = Option.getOpt (parseBoolOpt (getAttr (el, "equalcolumns")), false),
        displaystyle = parseBoolOpt (getAttr (el, "displaystyle")),
        side = getAttr (el, "side")
      }

      fun parseCell (d, el) : MathmlTypes.mtable_cell =
        let
          val () = tickNode d
          val rs = parseSpanAttr (getAttr (el, "rowspan"))
          val cs = parseSpanAttr (getAttr (el, "columnspan"))
          val area = IntInf.* (IntInf.fromInt rs, IntInf.fromInt cs)
          val nextCells = IntInf.+ (IntInf.fromInt (!cellCount), area)
          val () =
            if IntInf.> (nextCells, maxTableCellsInf) then
              MathmlError.fail (MathmlError.LimitExceeded, "MML-TABLE-CELLS", "mtable total cell area exceeds maxTableCells")
            else cellCount := IntInf.toInt nextCells
          val kids =
            if #localName (#name el) = "mtd" then List.map (fn c => parseNode (d + 1, c)) (elemChildren el)
            else [parseNode (d + 1, el)]
        in
          MathmlTypes.Mtd {
            attrs = parseCommonAttrs (el, ["rowspan", "columnspan", "rowalign", "columnalign"]),
            rowspan = rs, columnspan = cs,
            rowalign = Option.map parseValign (getAttr (el, "rowalign")),
            columnalign = Option.map parseHalign (getAttr (el, "columnalign")),
            children = kids
          }
        end

      and parseRow (d, el) : MathmlTypes.mtable_row =
        let val () = tickNode d
            val ln = #localName (#name el)
            val kids = elemChildren el
        in
          if ln = "mlabeledtr" then
            case kids of
              lbl :: rest =>
                MathmlTypes.Mlabeledtr {
                  attrs = parseCommonAttrs (el, []),
                  label = parseCell (d + 1, lbl),
                  cells = List.map (fn c => parseCell (d + 1, c)) rest
                }
            | [] => MathmlTypes.Mtr {attrs = parseCommonAttrs (el, []), cells = []}
          else if ln = "mtr" then
            MathmlTypes.Mtr {attrs = parseCommonAttrs (el, []), cells = List.map (fn c => parseCell (d + 1, c)) kids}
          else
            MathmlTypes.Mtr {attrs = MathmlTypes.emptyAttrs, cells = [parseCell (d + 1, el)]}
        end

      and parseBvar (d, el) : MathmlTypes.bvar =
        let
          val () = tickNode d
          val kids = elemChildren el
          val degOpt = ref (NONE : MathmlTypes.node option)
          val varOpt = ref (NONE : MathmlTypes.node option)
          val () = List.app (fn c =>
            if #localName (#name c) = "degree" then
              (case elemChildren c of x :: _ => degOpt := SOME (parseNode (d + 1, x)) | [] => ())
            else if not (Option.isSome (!varOpt)) then varOpt := SOME (parseNode (d + 1, c))
            else ()) kids
        in
          MathmlTypes.Bvar {
            attrs = parseCommonAttrs (el, []),
            var = Option.getOpt (!varOpt, MathmlTypes.Ci {attrs = MathmlTypes.emptyAttrs, ciType = NONE, name = "x"}),
            degree = !degOpt
          }
        end

      and splitQualifiers (d, elems : Xml.element list) : MathmlTypes.content_qualifier list * MathmlTypes.node list =
        let
          fun lp ([], qs, args) = (List.rev qs, List.rev args)
            | lp (e :: rest, qs, args) =
                let val ln = #localName (#name e)
                    fun firstChild () = case elemChildren e of x :: _ => parseNode (d + 1, x) | [] => emptyMrow ()
                in
                  if ln = "bvar" then lp (rest, MathmlTypes.QualBvar (parseBvar (d + 1, e)) :: qs, args)
                  else if ln = "lowlimit" then lp (rest, MathmlTypes.QualLowlimit (firstChild ()) :: qs, args)
                  else if ln = "uplimit" then lp (rest, MathmlTypes.QualUplimit (firstChild ()) :: qs, args)
                  else if ln = "degree" then lp (rest, MathmlTypes.QualDegree (firstChild ()) :: qs, args)
                  else if ln = "logbase" then lp (rest, MathmlTypes.QualLogbase (firstChild ()) :: qs, args)
                  else if ln = "condition" then lp (rest, MathmlTypes.QualCondition (firstChild ()) :: qs, args)
                  else if ln = "domainofapplication" then lp (rest, MathmlTypes.QualDomainOfApp (firstChild ()) :: qs, args)
                  else if ln = "momentabout" then lp (rest, MathmlTypes.QualMomentAbout (firstChild ()) :: qs, args)
                  else lp (rest, qs, parseNode (d + 1, e) :: args)
                end
        in lp (elems, [], []) end

      and parseNode (d : int, el : Xml.element) : MathmlTypes.node =
        let
          val () = tickNode d
          val ln = #localName (#name el)
          val uri = #uri (#name el)
          val isMathNs = (uri = NONE orelse uri = SOME MathmlTypes.nsMathml)
          fun kids () = List.map (fn c => parseNode (d + 1, c)) (elemChildren el)
          fun kidAt (ks, i) = if i < length ks then List.nth (ks, i) else emptyMrow ()
        in
          if not isMathNs then MathmlTypes.RawElem el
          else case ln of
            "mi" => MathmlTypes.Mi {attrs = parseCommonAttrs (el, []), parts = parseTokenParts (lim, el, normWs)}
          | "mn" => MathmlTypes.Mn {attrs = parseCommonAttrs (el, []), parts = parseTokenParts (lim, el, normWs)}
          | "mo" => MathmlTypes.Mo {
              attrs = parseCommonAttrs (el, ["form","fence","separator","lspace","rspace","stretchy","symmetric","maxsize","minsize","largeop","movablelimits","accent","linebreak"]),
              moAttrs = parseMoAttrs el, parts = parseTokenParts (lim, el, normWs)
            }
          | "mtext" => MathmlTypes.Mtext {attrs = parseCommonAttrs (el, []), parts = parseTokenParts (lim, el, normWs)}
          | "mspace" => MathmlTypes.Mspace {
              attrs = parseCommonAttrs (el, ["width","height","depth","linebreak"]),
              width = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "width")),
              height = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "height")),
              depth = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "depth")),
              linebreak = getAttr (el, "linebreak")
            }
          | "ms" => MathmlTypes.Ms {
              attrs = parseCommonAttrs (el, ["lquote","rquote"]),
              lquote = getAttr (el, "lquote"), rquote = getAttr (el, "rquote"),
              parts = parseTokenParts (lim, el, normWs)
            }
          | "mrow" => MathmlTypes.Mrow {attrs = parseCommonAttrs (el, []), children = kids ()}
          | "mfrac" =>
              let val ks = kids ()
              in MathmlTypes.Mfrac {
                attrs = parseCommonAttrs (el, ["linethickness","numalign","denomalign","bevelled"]),
                num = kidAt (ks, 0), den = kidAt (ks, 1),
                linethickness = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "linethickness")),
                numalign = Option.map parseHalign (getAttr (el, "numalign")),
                denomalign = Option.map parseHalign (getAttr (el, "denomalign")),
                bevelled = Option.getOpt (parseBoolOpt (getAttr (el, "bevelled")), false)
              } end
          | "msqrt" => MathmlTypes.Msqrt {attrs = parseCommonAttrs (el, []), children = kids ()}
          | "mroot" =>
              let val ks = kids ()
              in MathmlTypes.Mroot {attrs = parseCommonAttrs (el, []), base = kidAt (ks, 0), index = kidAt (ks, 1)} end
          | "mstyle" => MathmlTypes.Mstyle {attrs = parseCommonAttrs (el, []), children = kids ()}
          | "merror" => MathmlTypes.Merror {attrs = parseCommonAttrs (el, []), children = kids ()}
          | "mpadded" => MathmlTypes.Mpadded {
              attrs = parseCommonAttrs (el, ["width","height","depth","lspace","voffset"]),
              width = Option.mapPartial MathmlTypes.parseMpaddedDim (getAttr (el, "width")),
              height = Option.mapPartial MathmlTypes.parseMpaddedDim (getAttr (el, "height")),
              depth = Option.mapPartial MathmlTypes.parseMpaddedDim (getAttr (el, "depth")),
              lspace = Option.mapPartial MathmlTypes.parseMpaddedDim (getAttr (el, "lspace")),
              voffset = Option.mapPartial MathmlTypes.parseMpaddedDim (getAttr (el, "voffset")),
              children = kids ()
            }
          | "mphantom" => MathmlTypes.Mphantom {attrs = parseCommonAttrs (el, []), children = kids ()}
          | "mfenced" => MathmlTypes.Mfenced {
              attrs = parseCommonAttrs (el, ["open","close","separators"]),
              openDelim = Option.getOpt (getAttr (el, "open"), "("),
              closeDelim = Option.getOpt (getAttr (el, "close"), ")"),
              separators = Option.getOpt (getAttr (el, "separators"), ","),
              children = kids ()
            }
          | "menclose" =>
              let
                val nots =
                  case getAttr (el, "notation") of
                    NONE => [MathmlTypes.EnclLongdiv]
                  | SOME s =>
                      (case String.tokens Char.isSpace s of
                         [] => [MathmlTypes.EnclLongdiv]
                       | ts => List.map MathmlTypes.parseEnclosure ts)
              in MathmlTypes.Menclose {attrs = parseCommonAttrs (el, ["notation"]), notations = nots, children = kids ()} end
          | "msub" =>
              let val ks = kids ()
              in MathmlTypes.Msub {
                attrs = parseCommonAttrs (el, ["subscriptshift"]),
                base = kidAt (ks, 0), sub = kidAt (ks, 1),
                subscriptshift = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "subscriptshift"))
              } end
          | "msup" =>
              let val ks = kids ()
              in MathmlTypes.Msup {
                attrs = parseCommonAttrs (el, ["superscriptshift"]),
                base = kidAt (ks, 0), sup = kidAt (ks, 1),
                superscriptshift = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "superscriptshift"))
              } end
          | "msubsup" =>
              let val ks = kids ()
              in MathmlTypes.Msubsup {
                attrs = parseCommonAttrs (el, ["subscriptshift","superscriptshift"]),
                base = kidAt (ks, 0), sub = kidAt (ks, 1), sup = kidAt (ks, 2),
                subscriptshift = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "subscriptshift")),
                superscriptshift = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "superscriptshift"))
              } end
          | "munder" =>
              let val ks = kids ()
              in MathmlTypes.Munder {
                attrs = parseCommonAttrs (el, ["accentunder"]),
                base = kidAt (ks, 0), under = kidAt (ks, 1),
                accentunder = parseBoolOpt (getAttr (el, "accentunder"))
              } end
          | "mover" =>
              let val ks = kids ()
              in MathmlTypes.Mover {
                attrs = parseCommonAttrs (el, ["accent"]),
                base = kidAt (ks, 0), over = kidAt (ks, 1),
                accent = parseBoolOpt (getAttr (el, "accent"))
              } end
          | "munderover" =>
              let val ks = kids ()
              in MathmlTypes.Munderover {
                attrs = parseCommonAttrs (el, ["accent","accentunder"]),
                base = kidAt (ks, 0), under = kidAt (ks, 1), over = kidAt (ks, 2),
                accent = parseBoolOpt (getAttr (el, "accent")),
                accentunder = parseBoolOpt (getAttr (el, "accentunder"))
              } end
          | "mmultiscripts" =>
              let
                val rawKids = elemChildren el
                fun optNode e = if #localName (#name e) = "none" then NONE else SOME (parseNode (d + 1, e))
                fun splitPre ([], postRev) = (List.rev postRev, [])
                  | splitPre (e :: rest, postRev) =
                      if #localName (#name e) = "mprescripts" then (List.rev postRev, rest)
                      else splitPre (rest, e :: postRev)
                fun pairUp [] = []
                  | pairUp [a] = [(optNode a, NONE)]
                  | pairUp (a :: b :: rest) = (optNode a, optNode b) :: pairUp rest
                val (baseNode, restKids) =
                  case rawKids of
                    b :: r => (parseNode (d + 1, b), r)
                  | [] => (emptyMrow (), [])
                val (postRaw, preRaw) = splitPre (restKids, [])
              in
                MathmlTypes.Mmultiscripts {
                  attrs = parseCommonAttrs (el, []),
                  base = baseNode, postScripts = pairUp postRaw, preScripts = pairUp preRaw
                }
              end
          | "mtable" =>
              MathmlTypes.Mtable {
                attrs = parseCommonAttrs (el, ["align","rowalign","columnalign","rowspacing","columnspacing","rowlines","columnlines","frame","framespacing","equalrows","equalcolumns","displaystyle","side"]),
                tableAttrs = parseTableAttrs el,
                rows = List.map (fn r => parseRow (d + 1, r)) (elemChildren el)
              }
          | "maligngroup" => MathmlTypes.Maligngroup {attrs = parseCommonAttrs (el, ["groupalign"]), groupalign = getAttr (el, "groupalign")}
          | "malignmark" => MathmlTypes.Malignmark {attrs = parseCommonAttrs (el, ["edge"]), edge = getAttr (el, "edge")}
          | "mstack" =>
              let
                val ks = kids ()
                val () = tickMstack (IntInf.fromInt (length ks))
              in
                MathmlTypes.Mstack {
                  attrs = parseCommonAttrs (el, ["stackalign","charalign","position"]),
                  stackalign = getAttr (el, "stackalign"), charalign = getAttr (el, "charalign"),
                  position = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "position")),
                  children = ks
                }
              end
          | "mlongdiv" =>
              let
                val ks = kids ()
                val () = tickMstack (IntInf.fromInt (length ks))
              in MathmlTypes.Mlongdiv {
                attrs = parseCommonAttrs (el, ["longdivstyle"]),
                longdivstyle = Option.getOpt (Option.map MathmlTypes.parseLongdivStyle (getAttr (el, "longdivstyle")), MathmlTypes.LdLeftTop),
                divisor = kidAt (ks, 0), result = kidAt (ks, 1),
                stackRows = if length ks >= 2 then List.drop (ks, 2) else []
              } end
          | "msgroup" =>
              let
                val ks = kids ()
                val () = tickMstack (IntInf.fromInt (length ks))
              in
                MathmlTypes.Msgroup {
                  attrs = parseCommonAttrs (el, ["position","shift"]),
                  position = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "position")),
                  shift = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "shift")),
                  children = ks
                }
              end
          | "msrow" =>
              let
                val ks = kids ()
                val () = tickMstack (IntInf.fromInt (length ks))
              in
                MathmlTypes.Msrow {
                  attrs = parseCommonAttrs (el, ["position"]),
                  position = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "position")),
                  children = ks
                }
              end
          | "mscarries" =>
              let
                val ks = kids ()
                val () = tickMstack (IntInf.fromInt (length ks))
              in
                MathmlTypes.Mscarries {
                  attrs = parseCommonAttrs (el, ["position","location","crossout"]),
                  position = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "position")),
                  location = getAttr (el, "location"), crossout = getAttr (el, "crossout"),
                  children = ks
                }
              end
          | "mscarry" => MathmlTypes.Mscarry {
              attrs = parseCommonAttrs (el, ["location","crossout"]),
              location = getAttr (el, "location"), crossout = getAttr (el, "crossout"),
              children = kids ()
            }
          | "msline" =>
              let
                val lenOpt =
                  case Option.mapPartial parseAsciiIntInf (getAttr (el, "length")) of
                    NONE => NONE
                  | SOME v =>
                      if IntInf.< (v, IntInf.fromInt 0) then SOME 0
                      else if IntInf.> (v, maxMstackCellsInf) then
                        MathmlError.fail (MathmlError.LimitExceeded, "MML-MSTACK", "msline length exceeds maxMstackCells")
                      else (tickMstack v; SOME (IntInf.toInt v))
              in
                MathmlTypes.Msline {
                  attrs = parseCommonAttrs (el, ["position","length","mslinethickness"]),
                  position = Option.mapPartial (parseAsciiIntBounded (~1000000, 1000000)) (getAttr (el, "position")),
                  length = lenOpt,
                  mslineThickness = Option.mapPartial MathmlTypes.parseLength (getAttr (el, "mslinethickness"))
                }
              end
          | "maction" => MathmlTypes.Maction {
              attrs = parseCommonAttrs (el, ["actiontype","selection"]),
              actiontype = Option.getOpt (getAttr (el, "actiontype"), "toggle"),
              selection = Option.getOpt (Option.mapPartial (parseAsciiIntBounded (1, 1000000)) (getAttr (el, "selection")), 1),
              children = kids ()
            }
          (* ---- Content MathML ---- *)
          | "cn" =>
              let
                val ct =
                  case Option.map Ascii.toLower (getAttr (el, "type")) of
                    NONE => MathmlTypes.CnReal
                  | SOME "real" => MathmlTypes.CnReal
                  | SOME "integer" => MathmlTypes.CnInteger
                  | SOME "double" => MathmlTypes.CnDouble
                  | SOME "hexdouble" => MathmlTypes.CnHexDouble
                  | SOME "rational" => MathmlTypes.CnRational
                  | SOME "complex-cartesian" => MathmlTypes.CnComplexCartesian
                  | SOME "complex-polar" => MathmlTypes.CnComplexPolar
                  | SOME "e-notation" => MathmlTypes.CnENotation
                  | SOME "constant" => MathmlTypes.CnConstant
                  | SOME other => MathmlTypes.CnCustom other
                (* Split children on <sep/> into parts while enforcing maxTokenChars! *)
                val cnChars = ref 0
                fun splitSep ([], cur, acc) =
                      let val p = collapseMathWs (String.concat (List.rev cur))
                      in List.rev (p :: acc) end
                  | splitSep (Xml.Text s :: rest, cur, acc) =
                      (cnChars := !cnChars + String.size s;
                       checkTokenLen (lim, !cnChars);
                       splitSep (rest, s :: cur, acc))
                  | splitSep (Xml.Element sub :: rest, cur, acc) =
                      if #localName (#name sub) = "sep" then
                        splitSep (rest, [], collapseMathWs (String.concat (List.rev cur)) :: acc)
                      else splitSep (rest, cur, acc)
                  | splitSep (_ :: rest, cur, acc) = splitSep (rest, cur, acc)
                val parts = splitSep (#children el, [], [])
              in
                MathmlTypes.Cn {
                  attrs = parseCommonAttrs (el, ["type","base"]),
                  cnType = ct, base = Option.mapPartial (parseAsciiIntBounded (2, 36)) (getAttr (el, "base")),
                  parts = parts
                }
              end
          | "ci" => MathmlTypes.Ci {
              attrs = parseCommonAttrs (el, ["type"]),
              ciType = getAttr (el, "type"),
              name = textContent (lim, el, normWs)
            }
          | "cs" => MathmlTypes.Cs {attrs = parseCommonAttrs (el, []), value = textContent (lim, el, false)}
          | "csymbol" => MathmlTypes.Csymbol {
              attrs = parseCommonAttrs (el, ["cd"]),
              cd = getAttr (el, "cd"),
              name = textContent (lim, el, normWs)
            }
          | "apply" =>
              (case elemChildren el of
                 [] => MathmlTypes.Capply {attrs = parseCommonAttrs (el, []), operator = emptyMrow (), qualifiers = [], args = []}
               | opEl :: rest =>
                   let val (qs, args) = splitQualifiers (d + 1, rest)
                   in MathmlTypes.Capply {attrs = parseCommonAttrs (el, []), operator = parseNode (d + 1, opEl), qualifiers = qs, args = args} end)
          | "bind" =>
              (case elemChildren el of
                 [] => MathmlTypes.Cbind {attrs = parseCommonAttrs (el, []), operator = emptyMrow (), bvars = [], qualifiers = [], body = emptyMrow ()}
               | opEl :: rest =>
                   let
                     val (qsAll, args) = splitQualifiers (d + 1, rest)
                     val bvs = List.mapPartial (fn MathmlTypes.QualBvar bv => SOME bv | _ => NONE) qsAll
                     val otherQs = List.filter (fn MathmlTypes.QualBvar _ => false | _ => true) qsAll
                     val body = case args of x :: _ => x | [] => emptyMrow ()
                   in MathmlTypes.Cbind {attrs = parseCommonAttrs (el, []), operator = parseNode (d + 1, opEl), bvars = bvs, qualifiers = otherQs, body = body} end)
          | "share" => MathmlTypes.Cshare {attrs = parseCommonAttrs (el, ["src","href"]), href = Option.getOpt (getAttr (el, "src"), Option.getOpt (getAttr (el, "href"), ""))}
          | "cerror" =>
              (case kids () of
                 opN :: args => MathmlTypes.Cerror {attrs = parseCommonAttrs (el, []), operator = opN, args = args}
               | [] => MathmlTypes.Cerror {attrs = parseCommonAttrs (el, []), operator = emptyMrow (), args = []})
          | "cbytes" =>
              let val raw = Base64.decode (textContent (lim, el, false))
              in MathmlTypes.Cbytes {attrs = parseCommonAttrs (el, []), data = Option.getOpt (raw, Word8Vector.fromList [])} end
          | "semantics" =>
              let
                val rawKids = elemChildren el
                val (bodyNode, annEls) =
                  case rawKids of
                    b :: rest => (parseNode (d + 1, b), rest)
                  | [] => (emptyMrow (), [])
                val anns = List.mapPartial (fn ae =>
                  let val aln = #localName (#name ae)
                  in
                    if aln = "annotation" then
                      SOME (MathmlTypes.AnnotationText {
                        encoding = getAttr (ae, "encoding"), cd = getAttr (ae, "cd"),
                        name = getAttr (ae, "name"), src = getAttr (ae, "src"),
                        body = textContent (lim, ae, false)
                      })
                    else if aln = "annotation-xml" then
                      SOME (MathmlTypes.AnnotationXml {
                        encoding = getAttr (ae, "encoding"), cd = getAttr (ae, "cd"),
                        name = getAttr (ae, "name"), src = getAttr (ae, "src"),
                        children = #children ae
                      })
                    else NONE
                  end) annEls
              in MathmlTypes.Semantics {attrs = parseCommonAttrs (el, []), body = bodyNode, annotations = anns} end
          | _ =>
              if isMember (ln, contentBuiltinNames) then
                MathmlTypes.Cbuiltin {attrs = parseCommonAttrs (el, []), name = ln}
              else if isMember (ln, contentContainerNames) then
                let val (qs, items) = splitQualifiers (d + 1, elemChildren el)
                in MathmlTypes.Ccontainer {attrs = parseCommonAttrs (el, []), kind = ln, qualifiers = qs, items = items} end
              else MathmlTypes.RawElem el
        end
    in parseNode (0, rootEl) end

  fun parseElement lim el = parseElementShared (lim, true, ref 0, ref 0, ref 0) el

  fun parseXmlWith (lim : MathmlLimits.limits, normWs : bool) (doc : Xml.document) : MathmlTypes.document =
    let
      val root = #root doc
      val ln = #localName (#name root)
      val () =
        if ln <> "math" then
          MathmlError.fail (MathmlError.SchemaError, "MML-ROOT", "expected <math> root element, got <" ^ ln ^ ">")
        else ()
      val disp =
        case Option.map Ascii.toLower (getAttr (root, "display")) of
          SOME "block" => MathmlTypes.Block
        | _ =>
            if Option.map Ascii.toLower (getAttr (root, "mode")) = SOME "display" then MathmlTypes.Block
            else MathmlTypes.Inline
      val ovf =
        case Option.map Ascii.toLower (getAttr (root, "overflow")) of
          SOME "linebreak" => SOME MathmlTypes.Linebreak
        | SOME "scroll" => SOME MathmlTypes.Scroll
        | SOME "elide" => SOME MathmlTypes.Elide
        | SOME "truncate" => SOME MathmlTypes.Truncate
        | SOME "scale" => SOME MathmlTypes.Scale
        | _ => NONE
      val nodeCount = ref 0
      val cellCount = ref 0
      val mstackCount = ref 0
      val body = List.map (parseElementShared (lim, normWs, nodeCount, cellCount, mstackCount)) (elemChildren root)
    in
      {
        display = disp,
        dir = parseDirOpt (getAttr (root, "dir")),
        maxwidth = Option.mapPartial MathmlTypes.parseLength (getAttr (root, "maxwidth")),
        overflow = ovf,
        alttext = getAttr (root, "alttext"),
        altimg = getAttr (root, "altimg"),
        cdgroup = getAttr (root, "cdgroup"),
        attrs = parseCommonAttrs (root, ["display","mode","maxwidth","overflow","alttext","altimg","cdgroup"]),
        body = body,
        xmlDoc = SOME doc
      }
    end

  fun parseXml (lim : MathmlLimits.limits) (doc : Xml.document) : MathmlTypes.document =
    parseXmlWith (lim, true) doc

  val htmlEntityList : (string * string) list =
    Vector.foldr (op ::) [] Entities.entries

  fun parseWith ({limits, htmlEntities, normalizeWhitespace} : parse_options) (src : string) : MathmlTypes.document =
    let
      val xmlLim = XmlConfig.limitsOf XmlConfig.default
      val xCfg0 = XmlConfig.withResolver XmlConfig.W3cCatalog XmlConfig.default
      val tokBytesInf = IntInf.max (IntInf.* (IntInf.fromInt (Int.max (#maxTokenChars limits, 0)), IntInf.fromInt 4), IntInf.fromInt 65536)
      val tokBytesCap = IntInf.min (tokBytesInf, IntInf.fromInt (16 * 1024 * 1024))
      val expBytesInf = IntInf.max (IntInf.* (IntInf.fromInt (Int.max (#maxNodes limits, 1)), IntInf.fromInt 256), IntInf.fromInt 65536)
      val expBytesCap = IntInf.min (expBytesInf, IntInf.fromInt (16 * 1024 * 1024))
      val xCfg1 =
        XmlConfig.withLimits {
          maxElementDepth = SOME (Int.max (Int.min (#maxDepth limits, 1000000) + 4, 16)),
          maxEntityDepth = #maxEntityDepth xmlLim,
          maxEntityExpansions = #maxEntityExpansions xmlLim,
          maxExpandedBytes = SOME (IntInf.toInt expBytesCap),
          maxAttributes = #maxAttributes xmlLim,
          maxTokenBytes = SOME (IntInf.toInt tokBytesCap),
          maxInputBytes = #maxInputBytes xmlLim,
          maxDtdStates = #maxDtdStates xmlLim
        } xCfg0
      val xCfg = if htmlEntities then XmlConfig.withPredefinedEntities htmlEntityList xCfg1 else xCfg1
      val xdoc =
        Xml.parseWith xCfg src
        handle XmlPos.XmlError {category, message, span, ...} =>
          let
            val (kind, code) =
              case category of
                XmlPos.Limit => (MathmlError.LimitExceeded, "MML-XML-LIMIT")
              | XmlPos.ExternalEntity => (MathmlError.EntityError, "MML-XML-ENTITY")
              | _ => (MathmlError.XmlError, "MML-XML")
          in MathmlError.failAt (kind, code, SOME span, message) end
    in parseXmlWith (limits, normalizeWhitespace) xdoc end

  fun parse src = parseWith defaultParseOptions src
  fun parseHtmlFragment src = parseWith htmlParseOptions src

  (* ---- Serialization to Xml.document / string / HTML5 ---- *)

  fun optAttr (_, NONE) = []
    | optAttr (k, SOME v) = [XmlBuild.attr (k, v)]

  fun boolStr true = "true" | boolStr false = "false"
  fun halignStr MathmlTypes.AlignLeft = "left" | halignStr MathmlTypes.AlignCenter = "center" | halignStr MathmlTypes.AlignRight = "right"
  fun valignStr MathmlTypes.VAlignTop = "top" | valignStr MathmlTypes.VAlignBottom = "bottom"
    | valignStr MathmlTypes.VAlignCenter = "center" | valignStr MathmlTypes.VAlignBaseline = "baseline"
    | valignStr MathmlTypes.VAlignAxis = "axis"
  fun lineStr MathmlTypes.LineNone = "none" | lineStr MathmlTypes.LineSolid = "solid" | lineStr MathmlTypes.LineDashed = "dashed"

  fun emitExtraAttr (k : string, v : string) : XmlBuild.attr_item option =
    if k = "xml:space" then SOME (XmlBuild.xmlSpace (Ascii.toLower (Ascii.trim v) = "preserve"))
    else if k = "xml:lang" then SOME (XmlBuild.xmlLang v)
    else if k = "xml:base" then SOME (XmlBuild.xmlBase v)
    else if k = "xml:id" then
      if XmlName.isNCName v then SOME (XmlBuild.xmlId v) else NONE
    else if XmlName.isNCName k then SOME (XmlBuild.attr (k, v))
    else NONE

  fun emitCommonAttrs (a : MathmlTypes.common_attrs) : XmlBuild.attr_item list =
    optAttr ("id", #id a)
    @ optAttr ("xref", #xref a)
    @ optAttr ("class", #class a)
    @ optAttr ("style", #style a)
    @ optAttr ("href", #href a)
    @ optAttr ("dir", Option.map (fn MathmlTypes.Ltr => "ltr" | MathmlTypes.Rtl => "rtl") (#dir a))
    @ optAttr ("mathcolor", #mathcolor a)
    @ optAttr ("mathbackground", #mathbackground a)
    @ optAttr ("mathsize", Option.map MathmlTypes.formatLength (#mathsize a))
    @ optAttr ("mathvariant", Option.map MathmlOpDict.variantToString (#mathvariant a))
    @ optAttr ("displaystyle", Option.map boolStr (#displaystyle a))
    @ optAttr ("scriptlevel", #scriptlevel a)
    @ optAttr ("intent", #intent a)
    @ optAttr ("arg", #arg a)
    @ List.mapPartial emitExtraAttr (#extraAttrs a)

  fun toXml {namespaceMode} (doc : MathmlTypes.document) : Xml.document =
    let
      val (mkEl, rootDecl) =
        case namespaceMode of
          DefaultNamespace =>
            let val ns = XmlBuild.ns {prefix = NONE, uri = MathmlTypes.nsMathml}
            in (#el ns, [#decl ns]) end
        | PrefixedNamespace pfx =>
            let val ns = XmlBuild.ns {prefix = SOME pfx, uri = MathmlTypes.nsMathml}
            in (#el ns, [#decl ns]) end
        | NoNamespace =>
            (fn nm => fn attrs => fn kids => XmlBuild.el nm attrs kids, [])

      fun emitTokParts parts =
        List.map (fn p =>
          case p of
            MathmlTypes.TokText s => XmlBuild.txt s
          | MathmlTypes.TokGlyph {src, alt, width, height, valign} =>
              Xml.Element (mkEl "mglyph"
                (optAttr ("src", src) @ [XmlBuild.attr ("alt", alt)]
                 @ optAttr ("width", Option.map MathmlTypes.formatLength width)
                 @ optAttr ("height", Option.map MathmlTypes.formatLength height)
                 @ optAttr ("valign", Option.map MathmlTypes.formatLength valign)) [])
          | MathmlTypes.TokAlignMark edge =>
              Xml.Element (mkEl "malignmark" [XmlBuild.attr ("edge", edge)] [])) parts

      fun emitMoAttrs (m : MathmlTypes.mo_attrs) =
        optAttr ("form", Option.map (fn MathmlOpDict.Prefix => "prefix" | MathmlOpDict.Infix => "infix" | MathmlOpDict.Postfix => "postfix") (#form m))
        @ optAttr ("fence", Option.map boolStr (#fence m))
        @ optAttr ("separator", Option.map boolStr (#separator m))
        @ optAttr ("lspace", Option.map MathmlTypes.formatLength (#lspace m))
        @ optAttr ("rspace", Option.map MathmlTypes.formatLength (#rspace m))
        @ optAttr ("stretchy", Option.map boolStr (#stretchy m))
        @ optAttr ("symmetric", Option.map boolStr (#symmetric m))
        @ optAttr ("maxsize", Option.map MathmlTypes.formatLength (#maxsize m))
        @ optAttr ("minsize", Option.map MathmlTypes.formatLength (#minsize m))
        @ optAttr ("largeop", Option.map boolStr (#largeop m))
        @ optAttr ("movablelimits", Option.map boolStr (#movablelimits m))
        @ optAttr ("accent", Option.map boolStr (#accent m))
        @ optAttr ("linebreak", #linebreak m)

      fun emitQual q =
        case q of
          MathmlTypes.QualBvar (MathmlTypes.Bvar {attrs, var, degree}) =>
            Xml.Element (mkEl "bvar" (emitCommonAttrs attrs)
              (emitNode var :: (case degree of SOME dg => [Xml.Element (mkEl "degree" [] [emitNode dg])] | NONE => [])))
        | MathmlTypes.QualLowlimit n => Xml.Element (mkEl "lowlimit" [] [emitNode n])
        | MathmlTypes.QualUplimit n => Xml.Element (mkEl "uplimit" [] [emitNode n])
        | MathmlTypes.QualDegree n => Xml.Element (mkEl "degree" [] [emitNode n])
        | MathmlTypes.QualLogbase n => Xml.Element (mkEl "logbase" [] [emitNode n])
        | MathmlTypes.QualCondition n => Xml.Element (mkEl "condition" [] [emitNode n])
        | MathmlTypes.QualDomainOfApp n => Xml.Element (mkEl "domainofapplication" [] [emitNode n])
        | MathmlTypes.QualMomentAbout n => Xml.Element (mkEl "momentabout" [] [emitNode n])
        | MathmlTypes.QualInterval (a, b) => Xml.Element (mkEl "interval" [] [emitNode a, emitNode b])

      and emitCell (MathmlTypes.Mtd {attrs, rowspan, columnspan, rowalign, columnalign, children}) =
        Xml.Element (mkEl "mtd"
          (emitCommonAttrs attrs
           @ (if rowspan <> 1 then [XmlBuild.attr ("rowspan", Int.toString rowspan)] else [])
           @ (if columnspan <> 1 then [XmlBuild.attr ("columnspan", Int.toString columnspan)] else [])
           @ optAttr ("rowalign", Option.map valignStr rowalign)
           @ optAttr ("columnalign", Option.map halignStr columnalign))
          (List.map emitNode children))

      and emitRow r =
        case r of
          MathmlTypes.Mtr {attrs, cells} => Xml.Element (mkEl "mtr" (emitCommonAttrs attrs) (List.map emitCell cells))
        | MathmlTypes.Mlabeledtr {attrs, label, cells} =>
            Xml.Element (mkEl "mlabeledtr" (emitCommonAttrs attrs) (emitCell label :: List.map emitCell cells))

      and emitNode (n : MathmlTypes.node) : Xml.node =
        case n of
          MathmlTypes.Mi {attrs, parts} => Xml.Element (mkEl "mi" (emitCommonAttrs attrs) (emitTokParts parts))
        | MathmlTypes.Mn {attrs, parts} => Xml.Element (mkEl "mn" (emitCommonAttrs attrs) (emitTokParts parts))
        | MathmlTypes.Mo {attrs, moAttrs, parts} => Xml.Element (mkEl "mo" (emitCommonAttrs attrs @ emitMoAttrs moAttrs) (emitTokParts parts))
        | MathmlTypes.Mtext {attrs, parts} => Xml.Element (mkEl "mtext" (emitCommonAttrs attrs) (emitTokParts parts))
        | MathmlTypes.Mspace {attrs, width, height, depth, linebreak} =>
            Xml.Element (mkEl "mspace"
              (emitCommonAttrs attrs
               @ optAttr ("width", Option.map MathmlTypes.formatLength width)
               @ optAttr ("height", Option.map MathmlTypes.formatLength height)
               @ optAttr ("depth", Option.map MathmlTypes.formatLength depth)
               @ optAttr ("linebreak", linebreak)) [])
        | MathmlTypes.Ms {attrs, lquote, rquote, parts} =>
            Xml.Element (mkEl "ms" (emitCommonAttrs attrs @ optAttr ("lquote", lquote) @ optAttr ("rquote", rquote)) (emitTokParts parts))
        | MathmlTypes.Mrow {attrs, children} => Xml.Element (mkEl "mrow" (emitCommonAttrs attrs) (List.map emitNode children))
        | MathmlTypes.Mfrac {attrs, num, den, linethickness, numalign, denomalign, bevelled} =>
            Xml.Element (mkEl "mfrac"
              (emitCommonAttrs attrs
               @ optAttr ("linethickness", Option.map MathmlTypes.formatLength linethickness)
               @ optAttr ("numalign", Option.map halignStr numalign)
               @ optAttr ("denomalign", Option.map halignStr denomalign)
               @ (if bevelled then [XmlBuild.attr ("bevelled", "true")] else []))
              [emitNode num, emitNode den])
        | MathmlTypes.Msqrt {attrs, children} => Xml.Element (mkEl "msqrt" (emitCommonAttrs attrs) (List.map emitNode children))
        | MathmlTypes.Mroot {attrs, base, index} => Xml.Element (mkEl "mroot" (emitCommonAttrs attrs) [emitNode base, emitNode index])
        | MathmlTypes.Mstyle {attrs, children} => Xml.Element (mkEl "mstyle" (emitCommonAttrs attrs) (List.map emitNode children))
        | MathmlTypes.Merror {attrs, children} => Xml.Element (mkEl "merror" (emitCommonAttrs attrs) (List.map emitNode children))
        | MathmlTypes.Mpadded {attrs, width, height, depth, lspace, voffset, children} =>
            Xml.Element (mkEl "mpadded"
              (emitCommonAttrs attrs
               @ optAttr ("width", Option.map MathmlTypes.formatMpaddedDim width)
               @ optAttr ("height", Option.map MathmlTypes.formatMpaddedDim height)
               @ optAttr ("depth", Option.map MathmlTypes.formatMpaddedDim depth)
               @ optAttr ("lspace", Option.map MathmlTypes.formatMpaddedDim lspace)
               @ optAttr ("voffset", Option.map MathmlTypes.formatMpaddedDim voffset))
              (List.map emitNode children))
        | MathmlTypes.Mphantom {attrs, children} => Xml.Element (mkEl "mphantom" (emitCommonAttrs attrs) (List.map emitNode children))
        | MathmlTypes.Mfenced {attrs, openDelim, closeDelim, separators, children} =>
            Xml.Element (mkEl "mfenced"
              (emitCommonAttrs attrs
               @ [XmlBuild.attr ("open", openDelim), XmlBuild.attr ("close", closeDelim), XmlBuild.attr ("separators", separators)])
              (List.map emitNode children))
        | MathmlTypes.Menclose {attrs, notations, children} =>
            Xml.Element (mkEl "menclose"
              (emitCommonAttrs attrs @ [XmlBuild.attr ("notation", String.concatWith " " (List.map MathmlTypes.enclosureToString notations))])
              (List.map emitNode children))
        | MathmlTypes.Msub {attrs, base, sub, subscriptshift} =>
            Xml.Element (mkEl "msub" (emitCommonAttrs attrs @ optAttr ("subscriptshift", Option.map MathmlTypes.formatLength subscriptshift)) [emitNode base, emitNode sub])
        | MathmlTypes.Msup {attrs, base, sup, superscriptshift} =>
            Xml.Element (mkEl "msup" (emitCommonAttrs attrs @ optAttr ("superscriptshift", Option.map MathmlTypes.formatLength superscriptshift)) [emitNode base, emitNode sup])
        | MathmlTypes.Msubsup {attrs, base, sub, sup, subscriptshift, superscriptshift} =>
            Xml.Element (mkEl "msubsup"
              (emitCommonAttrs attrs
               @ optAttr ("subscriptshift", Option.map MathmlTypes.formatLength subscriptshift)
               @ optAttr ("superscriptshift", Option.map MathmlTypes.formatLength superscriptshift))
              [emitNode base, emitNode sub, emitNode sup])
        | MathmlTypes.Munder {attrs, base, under, accentunder} =>
            Xml.Element (mkEl "munder" (emitCommonAttrs attrs @ optAttr ("accentunder", Option.map boolStr accentunder)) [emitNode base, emitNode under])
        | MathmlTypes.Mover {attrs, base, over, accent} =>
            Xml.Element (mkEl "mover" (emitCommonAttrs attrs @ optAttr ("accent", Option.map boolStr accent)) [emitNode base, emitNode over])
        | MathmlTypes.Munderover {attrs, base, under, over, accent, accentunder} =>
            Xml.Element (mkEl "munderover"
              (emitCommonAttrs attrs @ optAttr ("accent", Option.map boolStr accent) @ optAttr ("accentunder", Option.map boolStr accentunder))
              [emitNode base, emitNode under, emitNode over])
        | MathmlTypes.Mmultiscripts {attrs, base, postScripts, preScripts} =>
            let
              fun emitOpt NONE = Xml.Element (mkEl "none" [] [])
                | emitOpt (SOME x) = emitNode x
              fun emitPairs ps = List.concat (List.map (fn (a, b) => [emitOpt a, emitOpt b]) ps)
              val preNodes = if null preScripts then [] else Xml.Element (mkEl "mprescripts" [] []) :: emitPairs preScripts
            in Xml.Element (mkEl "mmultiscripts" (emitCommonAttrs attrs) (emitNode base :: emitPairs postScripts @ preNodes)) end
        | MathmlTypes.Mtable {attrs, tableAttrs, rows} =>
            let
              val ta =
                optAttr ("align", #align tableAttrs)
                @ (if null (#rowalign tableAttrs) then [] else [XmlBuild.attr ("rowalign", String.concatWith " " (List.map valignStr (#rowalign tableAttrs)))])
                @ (if null (#columnalign tableAttrs) then [] else [XmlBuild.attr ("columnalign", String.concatWith " " (List.map halignStr (#columnalign tableAttrs)))])
                @ (if null (#rowspacing tableAttrs) then [] else [XmlBuild.attr ("rowspacing", String.concatWith " " (List.map MathmlTypes.formatLength (#rowspacing tableAttrs)))])
                @ (if null (#columnspacing tableAttrs) then [] else [XmlBuild.attr ("columnspacing", String.concatWith " " (List.map MathmlTypes.formatLength (#columnspacing tableAttrs)))])
                @ (if null (#rowlines tableAttrs) then [] else [XmlBuild.attr ("rowlines", String.concatWith " " (List.map lineStr (#rowlines tableAttrs)))])
                @ (if null (#columnlines tableAttrs) then [] else [XmlBuild.attr ("columnlines", String.concatWith " " (List.map lineStr (#columnlines tableAttrs)))])
                @ (if #frame tableAttrs = MathmlTypes.LineNone then [] else [XmlBuild.attr ("frame", lineStr (#frame tableAttrs))])
                @ (case #framespacing tableAttrs of
                     SOME (a, b) => [XmlBuild.attr ("framespacing", MathmlTypes.formatLength a ^ " " ^ MathmlTypes.formatLength b)]
                   | NONE => [])
                @ (if #equalrows tableAttrs then [XmlBuild.attr ("equalrows", "true")] else [])
                @ (if #equalcolumns tableAttrs then [XmlBuild.attr ("equalcolumns", "true")] else [])
                @ (case #displaystyle attrs of
                     SOME _ => []
                   | NONE => optAttr ("displaystyle", Option.map boolStr (#displaystyle tableAttrs)))
                @ optAttr ("side", #side tableAttrs)
            in Xml.Element (mkEl "mtable" (emitCommonAttrs attrs @ ta) (List.map emitRow rows)) end
        | MathmlTypes.Maligngroup {attrs, groupalign} => Xml.Element (mkEl "maligngroup" (emitCommonAttrs attrs @ optAttr ("groupalign", groupalign)) [])
        | MathmlTypes.Malignmark {attrs, edge} => Xml.Element (mkEl "malignmark" (emitCommonAttrs attrs @ optAttr ("edge", edge)) [])
        | MathmlTypes.Mstack {attrs, stackalign, charalign, position, children} =>
            Xml.Element (mkEl "mstack"
              (emitCommonAttrs attrs @ optAttr ("stackalign", stackalign) @ optAttr ("charalign", charalign) @ optAttr ("position", Option.map Int.toString position))
              (List.map emitNode children))
        | MathmlTypes.Mlongdiv {attrs, longdivstyle, divisor, result, stackRows} =>
            Xml.Element (mkEl "mlongdiv"
              (emitCommonAttrs attrs @ [XmlBuild.attr ("longdivstyle", MathmlTypes.longdivStyleToString longdivstyle)])
              (emitNode divisor :: emitNode result :: List.map emitNode stackRows))
        | MathmlTypes.Msgroup {attrs, position, shift, children} =>
            Xml.Element (mkEl "msgroup" (emitCommonAttrs attrs @ optAttr ("position", Option.map Int.toString position) @ optAttr ("shift", Option.map Int.toString shift)) (List.map emitNode children))
        | MathmlTypes.Msrow {attrs, position, children} =>
            Xml.Element (mkEl "msrow" (emitCommonAttrs attrs @ optAttr ("position", Option.map Int.toString position)) (List.map emitNode children))
        | MathmlTypes.Mscarries {attrs, position, location, crossout, children} =>
            Xml.Element (mkEl "mscarries" (emitCommonAttrs attrs @ optAttr ("position", Option.map Int.toString position) @ optAttr ("location", location) @ optAttr ("crossout", crossout)) (List.map emitNode children))
        | MathmlTypes.Mscarry {attrs, location, crossout, children} =>
            Xml.Element (mkEl "mscarry" (emitCommonAttrs attrs @ optAttr ("location", location) @ optAttr ("crossout", crossout)) (List.map emitNode children))
        | MathmlTypes.Msline {attrs, position, length = lenOpt, mslineThickness} =>
            Xml.Element (mkEl "msline"
              (emitCommonAttrs attrs @ optAttr ("position", Option.map Int.toString position)
               @ optAttr ("length", Option.map Int.toString lenOpt)
               @ optAttr ("mslinethickness", Option.map MathmlTypes.formatLength mslineThickness)) [])
        | MathmlTypes.Maction {attrs, actiontype, selection, children} =>
            Xml.Element (mkEl "maction"
              (emitCommonAttrs attrs @ [XmlBuild.attr ("actiontype", actiontype), XmlBuild.attr ("selection", Int.toString selection)])
              (List.map emitNode children))
        | MathmlTypes.Cn {attrs, cnType, base, parts} =>
            let
              val ts =
                case cnType of
                  MathmlTypes.CnReal => NONE
                | MathmlTypes.CnInteger => SOME "integer"
                | MathmlTypes.CnDouble => SOME "double"
                | MathmlTypes.CnHexDouble => SOME "hexdouble"
                | MathmlTypes.CnRational => SOME "rational"
                | MathmlTypes.CnComplexCartesian => SOME "complex-cartesian"
                | MathmlTypes.CnComplexPolar => SOME "complex-polar"
                | MathmlTypes.CnENotation => SOME "e-notation"
                | MathmlTypes.CnConstant => SOME "constant"
                | MathmlTypes.CnCustom s => SOME s
              fun joinSep [] = []
                | joinSep [x] = [XmlBuild.txt x]
                | joinSep (x :: xs) = XmlBuild.txt x :: Xml.Element (mkEl "sep" [] []) :: joinSep xs
            in Xml.Element (mkEl "cn" (emitCommonAttrs attrs @ optAttr ("type", ts) @ optAttr ("base", Option.map Int.toString base)) (joinSep parts)) end
        | MathmlTypes.Ci {attrs, ciType, name} =>
            Xml.Element (mkEl "ci" (emitCommonAttrs attrs @ optAttr ("type", ciType)) [XmlBuild.txt name])
        | MathmlTypes.Cs {attrs, value} => Xml.Element (mkEl "cs" (emitCommonAttrs attrs) [XmlBuild.txt value])
        | MathmlTypes.Csymbol {attrs, cd, name} =>
            Xml.Element (mkEl "csymbol" (emitCommonAttrs attrs @ optAttr ("cd", cd)) [XmlBuild.txt name])
        | MathmlTypes.Capply {attrs, operator = f, qualifiers, args} =>
            Xml.Element (mkEl "apply" (emitCommonAttrs attrs) (emitNode f :: List.map emitQual qualifiers @ List.map emitNode args))
        | MathmlTypes.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
            Xml.Element (mkEl "bind" (emitCommonAttrs attrs)
              (emitNode f :: List.map (fn bv => emitQual (MathmlTypes.QualBvar bv)) bvars @ List.map emitQual qualifiers @ [emitNode body]))
        | MathmlTypes.Cshare {attrs, href} => Xml.Element (mkEl "share" (emitCommonAttrs attrs @ [XmlBuild.attr ("src", href)]) [])
        | MathmlTypes.Cerror {attrs, operator = f, args} => Xml.Element (mkEl "cerror" (emitCommonAttrs attrs) (emitNode f :: List.map emitNode args))
        | MathmlTypes.Cbytes {attrs, data} => Xml.Element (mkEl "cbytes" (emitCommonAttrs attrs) [XmlBuild.txt (Base64.encode data)])
        | MathmlTypes.Cbuiltin {attrs, name} => Xml.Element (mkEl name (emitCommonAttrs attrs) [])
        | MathmlTypes.Ccontainer {attrs, kind, qualifiers, items} =>
            Xml.Element (mkEl kind (emitCommonAttrs attrs) (List.map emitQual qualifiers @ List.map emitNode items))
        | MathmlTypes.Semantics {attrs, body, annotations} =>
            let
              val annNodes = List.map (fn a =>
                case a of
                  MathmlTypes.AnnotationText {encoding, cd, name, src, body = b} =>
                    Xml.Element (mkEl "annotation"
                      (optAttr ("encoding", encoding) @ optAttr ("cd", cd) @ optAttr ("name", name) @ optAttr ("src", src))
                      [XmlBuild.txt b])
                | MathmlTypes.AnnotationXml {encoding, cd, name, src, children} =>
                    Xml.Element (mkEl "annotation-xml"
                      (optAttr ("encoding", encoding) @ optAttr ("cd", cd) @ optAttr ("name", name) @ optAttr ("src", src))
                      children)) annotations
            in Xml.Element (mkEl "semantics" (emitCommonAttrs attrs) (emitNode body :: annNodes)) end
        | MathmlTypes.RawElem e => Xml.Element e

      fun overflowStr ov =
        case ov of
          MathmlTypes.Linebreak => "linebreak"
        | MathmlTypes.Scroll => "scroll"
        | MathmlTypes.Elide => "elide"
        | MathmlTypes.Truncate => "truncate"
        | MathmlTypes.Scale => "scale"

      val rootAttrs =
        rootDecl
        @ (case #display doc of MathmlTypes.Block => [XmlBuild.attr ("display", "block")] | MathmlTypes.Inline => [])
        @ (case #dir (#attrs doc) of
             SOME _ => []
           | NONE => optAttr ("dir", Option.map (fn MathmlTypes.Ltr => "ltr" | MathmlTypes.Rtl => "rtl") (#dir doc)))
        @ optAttr ("maxwidth", Option.map MathmlTypes.formatLength (#maxwidth doc))
        @ optAttr ("overflow", Option.map overflowStr (#overflow doc))
        @ optAttr ("alttext", #alttext doc)
        @ optAttr ("altimg", #altimg doc)
        @ optAttr ("cdgroup", #cdgroup doc)
        @ emitCommonAttrs (#attrs doc)
      val rootEl = mkEl "math" rootAttrs (List.map emitNode (#body doc))
    in XmlBuild.doc rootEl end

  fun toString doc = Xml.toString (toXml {namespaceMode = DefaultNamespace} doc)
  fun toPrettyString width doc = Pretty.render width (Xml.toDoc Xml.defaultPrettyConfig (toXml {namespaceMode = DefaultNamespace} doc))

  fun toHtmlString doc =
    Xml.toString (toXml {namespaceMode = NoNamespace} doc)

  (* ---- Normative MathML 3.0 section 3.3.8.1 <mfenced> Expansion ---- *)

  fun splitUtf8Chars (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, acc) =
        if i >= n then List.rev acc
        else
          case Utf8.decode (s, i) of
            NONE => lp (i + 1, acc)
          | SOME (cp, len) =>
              if cp = 0x20 orelse cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D then lp (i + len, acc)
              else lp (i + len, Utf8.encode cp :: acc)
    in lp (0, []) end

  fun mkMoFence (s, form) =
    MathmlTypes.Mo {
      attrs = MathmlTypes.emptyAttrs,
      moAttrs = {
        form = SOME form, fence = SOME true, separator = NONE, lspace = NONE, rspace = NONE,
        stretchy = SOME true, symmetric = NONE, maxsize = NONE, minsize = NONE,
        largeop = NONE, movablelimits = NONE, accent = NONE, linebreak = NONE
      },
      parts = [MathmlTypes.TokText s]
    }

  fun mkMoSep s =
    MathmlTypes.Mo {
      attrs = MathmlTypes.emptyAttrs,
      moAttrs = {
        form = SOME MathmlOpDict.Infix, fence = NONE, separator = SOME true, lspace = NONE, rspace = NONE,
        stretchy = NONE, symmetric = NONE, maxsize = NONE, minsize = NONE,
        largeop = NONE, movablelimits = NONE, accent = NONE, linebreak = NONE
      },
      parts = [MathmlTypes.TokText s]
    }

  fun expandMfenced (root : MathmlTypes.node) : MathmlTypes.node =
    let
      val maxD = #maxDepth MathmlLimits.defaults
      fun expCell d (MathmlTypes.Mtd {attrs, rowspan, columnspan, rowalign, columnalign, children}) =
        MathmlTypes.Mtd {attrs = attrs, rowspan = rowspan, columnspan = columnspan,
                         rowalign = rowalign, columnalign = columnalign,
                         children = List.map (exp (d + 1)) children}
      and expRow d r =
        case r of
          MathmlTypes.Mtr {attrs, cells} =>
            MathmlTypes.Mtr {attrs = attrs, cells = List.map (expCell d) cells}
        | MathmlTypes.Mlabeledtr {attrs, label, cells} =>
            MathmlTypes.Mlabeledtr {attrs = attrs, label = expCell d label, cells = List.map (expCell d) cells}
      and expBvar d (MathmlTypes.Bvar {attrs, var, degree}) =
        MathmlTypes.Bvar {attrs = attrs, var = exp (d + 1) var, degree = Option.map (exp (d + 1)) degree}
      and expQual d q =
        case q of
          MathmlTypes.QualBvar bv => MathmlTypes.QualBvar (expBvar d bv)
        | MathmlTypes.QualLowlimit x => MathmlTypes.QualLowlimit (exp (d + 1) x)
        | MathmlTypes.QualUplimit x => MathmlTypes.QualUplimit (exp (d + 1) x)
        | MathmlTypes.QualDegree x => MathmlTypes.QualDegree (exp (d + 1) x)
        | MathmlTypes.QualLogbase x => MathmlTypes.QualLogbase (exp (d + 1) x)
        | MathmlTypes.QualCondition x => MathmlTypes.QualCondition (exp (d + 1) x)
        | MathmlTypes.QualDomainOfApp x => MathmlTypes.QualDomainOfApp (exp (d + 1) x)
        | MathmlTypes.QualMomentAbout x => MathmlTypes.QualMomentAbout (exp (d + 1) x)
        | MathmlTypes.QualInterval (a, b) => MathmlTypes.QualInterval (exp (d + 1) a, exp (d + 1) b)
      and exp (d : int) (node : MathmlTypes.node) : MathmlTypes.node =
        if d > maxD then node
        else
          let val sub = exp (d + 1)
          in
            case node of
              MathmlTypes.Mfenced {attrs, openDelim, closeDelim, separators, children} =>
                let
                  val expKids = List.map sub children
                  val seps = splitUtf8Chars separators
                  fun interleave (_, []) = []
                    | interleave (_, [x]) = [x]
                    | interleave ([], x :: xs) = x :: interleave ([], xs)
                    | interleave ([lastSep], x :: xs) = x :: mkMoSep lastSep :: interleave ([lastSep], xs)
                    | interleave (s :: restSeps, x :: xs) = x :: mkMoSep s :: interleave (restSeps, xs)
                  val inner =
                    case expKids of
                      [] => []
                    | [single] => [single]
                    | _ => [MathmlTypes.Mrow {attrs = MathmlTypes.emptyAttrs, children = interleave (seps, expKids)}]
                  val openTrim = Ascii.trim openDelim
                  val closeTrim = Ascii.trim closeDelim
                  val openPart = if openTrim = "" then [] else [mkMoFence (openTrim, MathmlOpDict.Prefix)]
                  val closePart = if closeTrim = "" then [] else [mkMoFence (closeTrim, MathmlOpDict.Postfix)]
                in MathmlTypes.Mrow {attrs = attrs, children = openPart @ inner @ closePart} end
            | MathmlTypes.Mrow {attrs, children} => MathmlTypes.Mrow {attrs = attrs, children = List.map sub children}
            | MathmlTypes.Mfrac {attrs, num, den, linethickness, numalign, denomalign, bevelled} =>
                MathmlTypes.Mfrac {attrs = attrs, num = sub num, den = sub den, linethickness = linethickness, numalign = numalign, denomalign = denomalign, bevelled = bevelled}
            | MathmlTypes.Msqrt {attrs, children} => MathmlTypes.Msqrt {attrs = attrs, children = List.map sub children}
            | MathmlTypes.Mroot {attrs, base, index} => MathmlTypes.Mroot {attrs = attrs, base = sub base, index = sub index}
            | MathmlTypes.Mstyle {attrs, children} => MathmlTypes.Mstyle {attrs = attrs, children = List.map sub children}
            | MathmlTypes.Merror {attrs, children} => MathmlTypes.Merror {attrs = attrs, children = List.map sub children}
            | MathmlTypes.Mpadded {attrs, width, height, depth, lspace, voffset, children} =>
                MathmlTypes.Mpadded {attrs = attrs, width = width, height = height, depth = depth, lspace = lspace, voffset = voffset, children = List.map sub children}
            | MathmlTypes.Mphantom {attrs, children} => MathmlTypes.Mphantom {attrs = attrs, children = List.map sub children}
            | MathmlTypes.Menclose {attrs, notations, children} => MathmlTypes.Menclose {attrs = attrs, notations = notations, children = List.map sub children}
            | MathmlTypes.Msub {attrs, base, sub = sb, subscriptshift} => MathmlTypes.Msub {attrs = attrs, base = sub base, sub = sub sb, subscriptshift = subscriptshift}
            | MathmlTypes.Msup {attrs, base, sup, superscriptshift} => MathmlTypes.Msup {attrs = attrs, base = sub base, sup = sub sup, superscriptshift = superscriptshift}
            | MathmlTypes.Msubsup {attrs, base, sub = sb, sup, subscriptshift, superscriptshift} =>
                MathmlTypes.Msubsup {attrs = attrs, base = sub base, sub = sub sb, sup = sub sup, subscriptshift = subscriptshift, superscriptshift = superscriptshift}
            | MathmlTypes.Munder {attrs, base, under, accentunder} => MathmlTypes.Munder {attrs = attrs, base = sub base, under = sub under, accentunder = accentunder}
            | MathmlTypes.Mover {attrs, base, over, accent} => MathmlTypes.Mover {attrs = attrs, base = sub base, over = sub over, accent = accent}
            | MathmlTypes.Munderover {attrs, base, under, over, accent, accentunder} =>
                MathmlTypes.Munderover {attrs = attrs, base = sub base, under = sub under, over = sub over, accent = accent, accentunder = accentunder}
            | MathmlTypes.Mmultiscripts {attrs, base, postScripts, preScripts} =>
                let fun mapPairs ps = List.map (fn (a, b) => (Option.map sub a, Option.map sub b)) ps
                in MathmlTypes.Mmultiscripts {attrs = attrs, base = sub base, postScripts = mapPairs postScripts, preScripts = mapPairs preScripts} end
            | MathmlTypes.Mtable {attrs, tableAttrs, rows} =>
                MathmlTypes.Mtable {attrs = attrs, tableAttrs = tableAttrs, rows = List.map (expRow (d + 1)) rows}
            | MathmlTypes.Mstack {attrs, stackalign, charalign, position, children} =>
                MathmlTypes.Mstack {attrs = attrs, stackalign = stackalign, charalign = charalign, position = position, children = List.map sub children}
            | MathmlTypes.Mlongdiv {attrs, longdivstyle, divisor, result, stackRows} =>
                MathmlTypes.Mlongdiv {attrs = attrs, longdivstyle = longdivstyle, divisor = sub divisor, result = sub result, stackRows = List.map sub stackRows}
            | MathmlTypes.Msgroup {attrs, position, shift, children} =>
                MathmlTypes.Msgroup {attrs = attrs, position = position, shift = shift, children = List.map sub children}
            | MathmlTypes.Msrow {attrs, position, children} =>
                MathmlTypes.Msrow {attrs = attrs, position = position, children = List.map sub children}
            | MathmlTypes.Mscarries {attrs, position, location, crossout, children} =>
                MathmlTypes.Mscarries {attrs = attrs, position = position, location = location, crossout = crossout, children = List.map sub children}
            | MathmlTypes.Mscarry {attrs, location, crossout, children} =>
                MathmlTypes.Mscarry {attrs = attrs, location = location, crossout = crossout, children = List.map sub children}
            | MathmlTypes.Maction {attrs, actiontype, selection, children} =>
                MathmlTypes.Maction {attrs = attrs, actiontype = actiontype, selection = selection, children = List.map sub children}
            | MathmlTypes.Capply {attrs, operator = f, qualifiers, args} =>
                MathmlTypes.Capply {attrs = attrs, operator = sub f, qualifiers = List.map (expQual (d + 1)) qualifiers, args = List.map sub args}
            | MathmlTypes.Cbind {attrs, operator = f, bvars, qualifiers, body} =>
                MathmlTypes.Cbind {attrs = attrs, operator = sub f, bvars = List.map (expBvar (d + 1)) bvars, qualifiers = List.map (expQual (d + 1)) qualifiers, body = sub body}
            | MathmlTypes.Cerror {attrs, operator = f, args} =>
                MathmlTypes.Cerror {attrs = attrs, operator = sub f, args = List.map sub args}
            | MathmlTypes.Ccontainer {attrs, kind, qualifiers, items} =>
                MathmlTypes.Ccontainer {attrs = attrs, kind = kind, qualifiers = List.map (expQual (d + 1)) qualifiers, items = List.map sub items}
            | MathmlTypes.Semantics {attrs, body, annotations} =>
                MathmlTypes.Semantics {attrs = attrs, body = sub body, annotations = annotations}
            | other => other
          end
    in exp 0 root end

  (* ---- Parallel Markup id / xref Search ---- *)

  fun bvarKids (MathmlTypes.Bvar {var, degree, ...}) : MathmlTypes.node list =
    case degree of SOME dg => [var, dg] | NONE => [var]

  fun qualKids (q : MathmlTypes.content_qualifier) : MathmlTypes.node list =
    case q of
      MathmlTypes.QualBvar bv => bvarKids bv
    | MathmlTypes.QualLowlimit x => [x]
    | MathmlTypes.QualUplimit x => [x]
    | MathmlTypes.QualDegree x => [x]
    | MathmlTypes.QualLogbase x => [x]
    | MathmlTypes.QualCondition x => [x]
    | MathmlTypes.QualDomainOfApp x => [x]
    | MathmlTypes.QualMomentAbout x => [x]
    | MathmlTypes.QualInterval (a, b) => [a, b]

  fun searchNode (targetId : string) (root : MathmlTypes.node) : MathmlTypes.node option =
    let
      val maxD = #maxDepth MathmlLimits.defaults
      fun go (d : int) (n : MathmlTypes.node) : MathmlTypes.node option =
        if d > maxD then NONE
        else if #id (MathmlTypes.attrsOf n) = SOME targetId then SOME n
        else
          let
            fun firstOf [] = NONE
              | firstOf (x :: xs) = case go (d + 1) x of SOME r => SOME r | NONE => firstOf xs
            val sub =
              case n of
                MathmlTypes.Mrow {children, ...} => children
              | MathmlTypes.Mfrac {num, den, ...} => [num, den]
              | MathmlTypes.Msqrt {children, ...} => children
              | MathmlTypes.Mroot {base, index, ...} => [base, index]
              | MathmlTypes.Mstyle {children, ...} => children
              | MathmlTypes.Merror {children, ...} => children
              | MathmlTypes.Mpadded {children, ...} => children
              | MathmlTypes.Mphantom {children, ...} => children
              | MathmlTypes.Mfenced {children, ...} => children
              | MathmlTypes.Menclose {children, ...} => children
              | MathmlTypes.Msub {base, sub, ...} => [base, sub]
              | MathmlTypes.Msup {base, sup, ...} => [base, sup]
              | MathmlTypes.Msubsup {base, sub, sup, ...} => [base, sub, sup]
              | MathmlTypes.Munder {base, under, ...} => [base, under]
              | MathmlTypes.Mover {base, over, ...} => [base, over]
              | MathmlTypes.Munderover {base, under, over, ...} => [base, under, over]
              | MathmlTypes.Mmultiscripts {base, postScripts, preScripts, ...} =>
                  let
                    fun optL NONE = [] | optL (SOME x) = [x]
                    fun flat ps = List.concat (List.map (fn (a, b) => optL a @ optL b) ps)
                  in base :: flat postScripts @ flat preScripts end
              | MathmlTypes.Mtable {rows, ...} =>
                  List.concat (List.map (fn MathmlTypes.Mtr {cells, ...} =>
                                            List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) cells)
                                          | MathmlTypes.Mlabeledtr {label = MathmlTypes.Mtd {children = lc, ...}, cells, ...} =>
                                            lc @ List.concat (List.map (fn MathmlTypes.Mtd {children, ...} => children) cells)) rows)
              | MathmlTypes.Mstack {children, ...} => children
              | MathmlTypes.Mlongdiv {divisor, result, stackRows, ...} => divisor :: result :: stackRows
              | MathmlTypes.Msgroup {children, ...} => children
              | MathmlTypes.Msrow {children, ...} => children
              | MathmlTypes.Mscarries {children, ...} => children
              | MathmlTypes.Mscarry {children, ...} => children
              | MathmlTypes.Maction {children, ...} => children
              | MathmlTypes.Capply {operator = f, qualifiers, args, ...} =>
                  f :: List.concat (List.map qualKids qualifiers) @ args
              | MathmlTypes.Cbind {operator = f, bvars, qualifiers, body, ...} =>
                  f :: List.concat (List.map bvarKids bvars) @ List.concat (List.map qualKids qualifiers) @ [body]
              | MathmlTypes.Cerror {operator = f, args, ...} => f :: args
              | MathmlTypes.Ccontainer {qualifiers, items, ...} =>
                  List.concat (List.map qualKids qualifiers) @ items
              | MathmlTypes.Semantics {body, ...} => [body]
              | _ => []
          in firstOf sub end
    in go 0 root end

  fun findById (doc : MathmlTypes.document, id : string) : MathmlTypes.node option =
    let
      fun lp [] = NONE
        | lp (x :: xs) = case searchNode id x of SOME r => SOME r | NONE => lp xs
    in lp (#body doc) end

  fun resolveXref (doc : MathmlTypes.document, n : MathmlTypes.node) : MathmlTypes.node option =
    case #xref (MathmlTypes.attrsOf n) of
      NONE => NONE
    | SOME xr =>
        let val id = if String.isPrefix "#" xr then String.extract (xr, 1, NONE) else xr
        in findById (doc, id) end
end
