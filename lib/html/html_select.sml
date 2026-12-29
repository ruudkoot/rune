(* DOM_TREE adapter for `lib/html` (`Html.document`, `HtmlCursor.cursor`) and
   instantiated CSS Selectors (`HtmlSelect`) and CSS Cascade (`HtmlCascade`). *)

(* Implements: DOM_TREE *)
structure HtmlDomAdapter :> DOM_TREE
  where type document = Html.document
    and type elem_cursor = HtmlCursor.cursor =
struct
  type document = Html.document
  type elem_cursor = HtmlCursor.cursor

  val asciiCaseInsensitiveNames = true

  val asciiLower = Ascii.toLower

  fun rootElement (doc : document) : elem_cursor option =
    HtmlCursor.fromDocument doc

  fun parent (c : elem_cursor) : elem_cursor option =
    HtmlCursor.parent c

  fun prevElementSibling (c : elem_cursor) : elem_cursor option =
    case HtmlCursor.prevSibling c of
        NONE => NONE
      | SOME s =>
          if Option.isSome (HtmlCursor.currentElement s) then SOME s
          else prevElementSibling s

  fun nextElementSibling (c : elem_cursor) : elem_cursor option =
    case HtmlCursor.nextSibling c of
        NONE => NONE
      | SOME s =>
          if Option.isSome (HtmlCursor.currentElement s) then SOME s
          else nextElementSibling s

  fun childElements (c : elem_cursor) : elem_cursor list =
    HtmlCursor.childElements c

  fun localName (c : elem_cursor) : string =
    case HtmlCursor.currentElement c of
        SOME e => #tag e
      | NONE => ""

  fun namespaceUri (c : elem_cursor) : string option =
    case HtmlCursor.currentElement c of
        SOME e =>
          (case #ns e of
               Html.HtmlNs => SOME "http://www.w3.org/1999/xhtml"
             | Html.SvgNs => SOME "http://www.w3.org/2000/svg"
             | Html.MathMlNs => SOME "http://www.w3.org/1998/Math/MathML")
      | NONE => NONE

  fun attrNsUri (ns : Html.attr_ns) : string option =
    case ns of
        Html.NoNs => NONE
      | Html.XmlNs => SOME "http://www.w3.org/XML/1998/namespace"
      | Html.XmlnsNs => SOME "http://www.w3.org/2000/xmlns/"
      | Html.XlinkNs => SOME "http://www.w3.org/1999/xlink"

  fun attributes (c : elem_cursor) : (string option * string * string) list =
    case HtmlCursor.currentElement c of
        SOME e =>
          List.map
            (fn a => (attrNsUri (#ns a), #localName a, #value a))
            (#attributes e)
      | NONE => []

  fun isEmptyElement (c : elem_cursor) : bool =
    case HtmlCursor.currentElement c of
        NONE => true
      | SOME e =>
          List.all
            (fn Html.Element _ => false
              | Html.Text s => size s = 0
              | _ => true)
            (#children e)

  fun langOf (c : elem_cursor) : string option =
    HtmlCursor.lang c

  fun inlineStyle (c : elem_cursor) : string option =
    case HtmlCursor.currentElement c of
        SOME e => Html.getAttr (e, "style")
      | NONE => NONE

  fun embeddedStyleTexts (doc : document) : string list =
    let
      fun walkStack ([], accRev) = List.rev accRev
        | walkStack ([] :: rest, accRev) = walkStack (rest, accRev)
        | walkStack ((Html.Element e :: sibs) :: rest, accRev) =
            let
              val acc1 =
                if (#ns e = Html.HtmlNs orelse #ns e = Html.SvgNs)
                   andalso asciiLower (#tag e) = "style" then
                  Html.textContent (Html.Element e) :: accRev
                else
                  accRev
            in
              walkStack (#children e :: sibs :: rest, acc1)
            end
        | walkStack ((_ :: sibs) :: rest, accRev) =
            walkStack (sibs :: rest, accRev)
      val roots =
        List.mapPartial (fn Html.DocElement e => SOME (Html.Element e) | _ => NONE) (#nodes doc)
    in
      walkStack ([roots], [])
    end
end

(* CSS selector matching over HTML documents (`CssSelectFn (HtmlDomAdapter)`). *)
structure HtmlSelect = CssSelectFn (HtmlDomAdapter)

(* CSS cascade and computed styles over HTML documents (`CssCascadeFn (HtmlDomAdapter)`). *)
structure HtmlCascade = CssCascadeFn (HtmlDomAdapter)
