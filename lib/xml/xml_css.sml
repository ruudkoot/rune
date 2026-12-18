(* DOM_TREE adapter for `lib/xml` (`Xml.document`, `XmlCursor.cursor`) and
   instantiated CSS Selectors (`XmlCssSelect`) and CSS Cascade
   (`XmlCssCascade`). *)

(* Implements: DOM_TREE *)
structure XmlDom :> DOM_TREE
  where type document = Xml.document
    and type elem_cursor = XmlCursor.cursor =
struct
  type document = Xml.document
  type elem_cursor = XmlCursor.cursor

  val asciiCaseInsensitiveNames = false

  fun rootElement (doc : document) : elem_cursor option =
    SOME (XmlCursor.fromDocument doc)

  fun parent (c : elem_cursor) : elem_cursor option =
    XmlCursor.parent c

  fun prevElementSibling (c : elem_cursor) : elem_cursor option =
    case XmlCursor.prevSibling c of
      NONE => NONE
    | SOME s =>
        if isSome (XmlCursor.currentElement s) then SOME s
        else prevElementSibling s

  fun nextElementSibling (c : elem_cursor) : elem_cursor option =
    case XmlCursor.nextSibling c of
      NONE => NONE
    | SOME s =>
        if isSome (XmlCursor.currentElement s) then SOME s
        else nextElementSibling s

  fun childElements (c : elem_cursor) : elem_cursor list =
    XmlCursor.childElements c

  fun localName (c : elem_cursor) : string =
    case XmlCursor.currentElement c of
      SOME e => #localName (#name e)
    | NONE => ""

  fun namespaceUri (c : elem_cursor) : string option =
    case XmlCursor.currentElement c of
      SOME e => #uri (#name e)
    | NONE => NONE

  fun attributes (c : elem_cursor) : (string option * string * string) list =
    case XmlCursor.currentElement c of
      SOME e =>
        List.map
          (fn {name, value, ...} => (#uri name, #localName name, value))
          (#attributes e)
    | NONE => []

  fun isEmptyElement (c : elem_cursor) : bool =
    case XmlCursor.currentElement c of
      NONE => true
    | SOME e =>
        List.all
          (fn Xml.Element _ => false
            | Xml.Text s => size s = 0
            | _ => true)
          (#children e)

  fun langOf (c : elem_cursor) : string option =
    XmlCursor.xmlLang c

  fun inlineStyle (c : elem_cursor) : string option =
    case XmlCursor.currentElement c of
      SOME e => Xml.attrVal (e, "style")
    | NONE => NONE

  fun embeddedStyleTexts (doc : document) : string list =
    let
      fun walkElem (e : Xml.element, accRev : string list) : string list =
        let
          val acc1 =
            if #localName (#name e) = "style" then
              Xml.textContent e :: accRev
            else
              accRev
        in
          List.foldl
            (fn (Xml.Element ch, a) => walkElem (ch, a)
              | (_, a) => a)
            acc1 (#children e)
        end
    in
      List.rev (walkElem (#root doc, []))
    end
end

(* CSS selector matching over `Xml.document` (`CssSelectFn (XmlDom)`). *)
structure XmlCssSelect = CssSelectFn (XmlDom)

(* CSS cascade and computed styles over `Xml.document` (`CssCascadeFn (XmlDom)`). *)
structure XmlCssCascade = CssCascadeFn (XmlDom)
