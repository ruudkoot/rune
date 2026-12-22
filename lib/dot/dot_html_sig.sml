(* Graphviz HTML-like label AST and iterative depth-capped parser with W3C
   HTML entity decoding via `lib/entities`.

   Area: Data formats *)
signature DOT_HTML =
sig
  (* Horizontal alignment inside `<TABLE>`, `<TD>`, or `<BR/>`. *)
  datatype align = AlignLeft | AlignCenter | AlignRight | AlignText

  (* Vertical alignment inside `<TABLE>` or `<TD>`. *)
  datatype valign = VAlignTop | VAlignMiddle | VAlignBottom

  (* Image scaling mode for `<IMG/>`. *)
  datatype scale_mode = ScaleFalse | ScaleTrue | ScaleWidth | ScaleHeight | ScaleBoth

  (* Attributes of a `<FONT>` inline formatting element. *)
  type font_spec = {
    color : string option,
    face : string option,
    pointSize : real option,
    rawAttrs : (string * string) list
  }

  (* Attributes of a `<TABLE>` element. *)
  type table_attrs = {
    align : align option,
    balign : align option,
    bgcolor : string option,
    border : int option,
    cellborder : int option,
    cellpadding : int option,
    cellspacing : int option,
    color : string option,
    columns : string option,
    fixedsize : bool option,
    gradientangle : int option,
    height : int option,
    href : string option,
    id : string option,
    port : string option,
    rows : string option,
    sides : string option,
    style : string option,
    target : string option,
    title : string option,
    tooltip : string option,
    valign : valign option,
    width : int option,
    rawAttrs : (string * string) list
  }

  (* Attributes of a `<TD>` table cell element. *)
  type td_attrs = {
    align : align option,
    balign : align option,
    bgcolor : string option,
    border : int option,
    cellpadding : int option,
    cellspacing : int option,
    color : string option,
    colspan : int,
    fixedsize : bool option,
    gradientangle : int option,
    height : int option,
    href : string option,
    id : string option,
    port : string option,
    rowspan : int,
    sides : string option,
    style : string option,
    target : string option,
    title : string option,
    tooltip : string option,
    valign : valign option,
    width : int option,
    rawAttrs : (string * string) list
  }

  (* Inline text, break, font, style, and image elements. *)
  datatype inline =
      Text of string
    | Br of align option
    | Bold of inline list
    | Italic of inline list
    | Underline of inline list
    | Overline of inline list
    | Strike of inline list
    | Sub of inline list
    | Sup of inline list
    | Font of font_spec * inline list
    | Img of {src : string, scale : scale_mode option, rawAttrs : (string * string) list}

  (* Root of a Graphviz HTML-like label: inline markup or a `<TABLE>`. *)
  datatype html_label =
      Inline of inline list
    | Table of table

  (* Content inside a `<TD>` cell. *)
  and cell_content =
      CellEmpty
    | CellInline of inline list
    | CellTable of table

  (* A `<TD>` cell with attributes and content. *)
  and td = Td of {
    attrs : td_attrs,
    content : cell_content
  }

  (* An item inside a `<TR>` row: a `<TD>` cell or a vertical rule `<VR/>`. *)
  and tr_item =
      TdCell of td
    | Vr

  (* A row inside a `<TABLE>`: a `<TR>` element or a horizontal rule `<HR/>`. *)
  and table_row =
      Tr of {attrs : (string * string) list, cells : tr_item list}
    | Hr

  (* A `<TABLE>` element with attributes and rows. *)
  and table = TableNode of {
    attrs : table_attrs,
    rows : table_row list
  }

  (* `parse s` parses a Graphviz HTML-like label string (without outer `< >` delimiters)
     under `DotLimits.defaultLimits`.

     Decodes W3C named entities (`&amp;`, `&copy;`, `&alpha;`, ...) via `Entities`
     and numeric `&#...;` / `&#x...;` character references.

     Raises: `DotError.DotError` with `HtmlError` or `LimitExceeded`.

     Example: `case DotHtml.parse "<B>hi &amp; bye</B>" of DotHtml.Inline [DotHtml.Bold [DotHtml.Text "hi & bye"]] => true | _ => false` *)
  val parse : string -> html_label

  (* `parseWithLimits lim s` parses an HTML-like label while enforcing `lim`.

     Raises: `DotError.DotError` with `HtmlError` or `LimitExceeded`. *)
  val parseWithLimits : DotLimits.limits -> string -> html_label

  (* `toString lbl` formats `lbl` back into HTML-like label markup (without outer `< >`).

     Example: `DotHtml.toString (DotHtml.parse "<B>x</B>") = "<B>x</B>"` *)
  val toString : html_label -> string

  (* `toPlainText lbl` extracts plain UTF-8 text from `lbl` (stripping tags and inserting spaces/newlines).

     Example: `DotHtml.toPlainText (DotHtml.parse "<B>a</B><BR/>b") = "a\nb"` *)
  val toPlainText : html_label -> string

  (* `collectPorts lbl` lists all `PORT` attribute names occurring in `lbl` in document order.

     Example: `DotHtml.collectPorts (DotHtml.parse "<TABLE><TR><TD PORT=\"p0\">x</TD></TR></TABLE>") = ["p0"]` *)
  val collectPorts : html_label -> string list
end
