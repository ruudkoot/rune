(* Declarative combinator DSL for programmatic HTML document construction.
   Enforces void-element safety, breakout rejection, and structured pages.

   Area: XML and Web *)
signature HTML_BUILD =
sig
  (* ---- Generic Attributes ---- *)

  (* `attr (name, value)` constructs an HTML attribute with no namespace. *)
  val attr : string * string -> Html.attribute

  (* `attrNs (ns, prefixOpt, localName, value)` constructs an attribute with explicit namespace and optional prefix. *)
  val attrNs : Html.attr_ns * string option * string * string -> Html.attribute

  (* `boolAttr name` constructs a boolean attribute with an empty string value. *)
  val boolAttr : string -> Html.attribute

  (* `attrOpt (name, optValue)` returns a singleton list containing the attribute if `optValue` is `SOME`, or `[]` if `NONE`. *)
  val attrOpt : string * string option -> Html.attribute list

  (* `dataAttr (name, value)` constructs a `data-*` custom data attribute. *)
  val dataAttr : string * string -> Html.attribute

  (* `ariaAttr (name, value)` constructs an `aria-*` accessibility attribute. *)
  val ariaAttr : string * string -> Html.attribute

  (* ---- Named HTML5 Attributes ---- *)

  (* `id v` constructs an `id` attribute. *)
  val id : string -> Html.attribute

  (* `cls v` constructs a `class` attribute. *)
  val cls : string -> Html.attribute

  (* `classes cs` constructs a `class` attribute from a list of class names separated by spaces. *)
  val classes : string list -> Html.attribute

  (* `href v` constructs an `href` attribute. *)
  val href : string -> Html.attribute

  (* `src v` constructs a `src` attribute. *)
  val src : string -> Html.attribute

  (* `alt v` constructs an `alt` attribute. *)
  val alt : string -> Html.attribute

  (* `name v` constructs a `name` attribute. *)
  val name : string -> Html.attribute

  (* `value v` constructs a `value` attribute. *)
  val value : string -> Html.attribute

  (* `type_ v` constructs a `type` attribute. *)
  val type_ : string -> Html.attribute

  (* `charset v` constructs a `charset` attribute. *)
  val charset : string -> Html.attribute

  (* `content v` constructs a `content` attribute. *)
  val content : string -> Html.attribute

  (* `httpEquiv v` constructs an `http-equiv` attribute. *)
  val httpEquiv : string -> Html.attribute

  (* `rel v` constructs a `rel` attribute. *)
  val rel : string -> Html.attribute

  (* `lang v` constructs a `lang` attribute. *)
  val lang : string -> Html.attribute

  (* `dir v` constructs a `dir` attribute. *)
  val dir : string -> Html.attribute

  (* `titleAttr v` constructs a `title` attribute. *)
  val titleAttr : string -> Html.attribute

  (* `styleAttr v` constructs a `style` attribute. *)
  val styleAttr : string -> Html.attribute

  (* `target v` constructs a `target` attribute. *)
  val target : string -> Html.attribute

  (* `role v` constructs an ARIA `role` attribute. *)
  val role : string -> Html.attribute

  (* `tabindex n` constructs a `tabindex` attribute. *)
  val tabindex : int -> Html.attribute

  (* `placeholder v` constructs a `placeholder` attribute. *)
  val placeholder : string -> Html.attribute

  (* `action v` constructs an `action` attribute. *)
  val action : string -> Html.attribute

  (* `method v` constructs a `method` attribute. *)
  val method : string -> Html.attribute

  (* `for_ v` constructs a `for` attribute. *)
  val for_ : string -> Html.attribute

  (* `width n` constructs a `width` attribute. *)
  val width : int -> Html.attribute

  (* `height n` constructs a `height` attribute. *)
  val height : int -> Html.attribute

  (* `colspan n` constructs a `colspan` attribute. *)
  val colspan : int -> Html.attribute

  (* `rowspan n` constructs a `rowspan` attribute. *)
  val rowspan : int -> Html.attribute

  (* The boolean `disabled` attribute (`disabled=""`). *)
  val disabled : Html.attribute

  (* The boolean `checked` attribute (`checked=""`). *)
  val checked : Html.attribute

  (* The boolean `selected` attribute (`selected=""`). *)
  val selected : Html.attribute

  (* The boolean `required` attribute (`required=""`). *)
  val required : Html.attribute

  (* The boolean `readonly` attribute (`readonly=""`). *)
  val readonly : Html.attribute

  (* The boolean `hidden` attribute (`hidden=""`). *)
  val hidden : Html.attribute

  (* The boolean `defer` attribute (`defer=""`). *)
  val defer : Html.attribute

  (* The boolean `async` attribute (`async=""`). *)
  val async : Html.attribute

  (* The boolean `open` attribute (`open=""`). *)
  val open_ : Html.attribute

  (* The boolean `multiple` attribute (`multiple=""`). *)
  val multiple : Html.attribute

  (* The boolean `novalidate` attribute (`novalidate=""`). *)
  val novalidate : Html.attribute

  (* ---- Generic Node & Element Combinators ---- *)

  (* `el tag attrs children` constructs an HTML element node. *)
  val el : string -> Html.attribute list -> Html.node list -> Html.node

  (* `elem tag attrs children` constructs an HTML element record. *)
  val elem : string -> Html.attribute list -> Html.node list -> Html.element

  (* `voidEl tag attrs` constructs a void element with no children.

     Enforces that `tag` is an official HTML5 void element (`area`, `base`,
     `br`, `col`, `embed`, `hr`, `img`, `input`, `link`, `meta`, `param`,
     `source`, `track`, `wbr`); raises `HtmlPos.HtmlError` if called with a
     non-void tag name. *)
  val voidEl : string -> Html.attribute list -> Html.node

  (* `template attrs children` constructs an inert `<template>` element with `children` in its `templateContent`. *)
  val template : Html.attribute list -> Html.node list -> Html.node

  (* `svgEl tag attrs children` constructs an element in the SVG namespace. *)
  val svgEl : string -> Html.attribute list -> Html.node list -> Html.node

  (* `mathEl tag attrs children` constructs an element in the MathML namespace. *)
  val mathEl : string -> Html.attribute list -> Html.node list -> Html.node

  (* `node elem` wraps an element record as an `Html.Element` node. *)
  val node : Html.element -> Html.node

  (* `txt s` constructs an `Html.Text` node. *)
  val txt : string -> Html.node

  (* `text s` is an alias for `txt s`. *)
  val text : string -> Html.node

  (* `intText n` constructs `Html.Text (Int.toString n)` with ASCII `-` for negative integers. *)
  val intText : int -> Html.node

  (* `comment text` constructs an HTML comment node.

     Raises `HtmlPos.HtmlError` if `text` starts with `>` or `->`, contains
     `<!--`, `-->`, or `--!>`, or ends with `<!-`. *)
  val comment : string -> Html.node

  (* `processingInstruction target data` constructs a processing instruction
     node, serialized as `<?target data?>`.

     `target` must be what the parser accepts as a target: ASCII letters,
     digits, `-` and `_`, not starting with a digit or `-`, and not `xml` or
     `xml-stylesheet` in any case. Raises `HtmlPos.HtmlError` with code
     `invalid-pi-target` for any other, and with code `combinator-breakout` if
     `data` contains `>`, which would end the instruction.

     Example: `Html.writeNode Html.defaultWriteConfig (HtmlBuild.processingInstruction "php" "echo 1;") = "<?php echo 1;?>"` *)
  val processingInstruction : string -> string -> Html.node

  (* `scriptText text` constructs text for a `<script>` element.

     Validates that `text` contains no `</script` (case-insensitive) breakout
     sequence; raises `HtmlPos.HtmlError` on violation. *)
  val scriptText : string -> Html.node

  (* `styleText text` constructs text for a `<style>` element.

     Validates that `text` contains no `</style` (case-insensitive) breakout
     sequence; raises `HtmlPos.HtmlError` on violation. *)
  val styleText : string -> Html.node

  (* `rawHtml s` parses an HTML fragment via the section 13.4 fragment parser in the context of `<body>`. *)
  val rawHtml : string -> Html.node list

  (* `frag nodes` coalesces adjacent text nodes and eliminates empty text nodes. *)
  val frag : Html.node list -> Html.node list

  (* `fragment nodes` is an alias for `frag nodes`. *)
  val fragment : Html.node list -> Html.node list

  (* ---- Document Constructors ---- *)

  (* The standard HTML5 doctype `<!DOCTYPE html>`. *)
  val html5Doctype : Html.doctype

  (* `doc root` constructs an `Html.document` with standard HTML5 doctype and `root` element. *)
  val doc : Html.element -> Html.document

  (* `docWith opts root` constructs an `Html.document` with custom doctype, quirks mode, base URI, and comment nodes. *)
  val docWith : {
    doctype : Html.doctype option,
    quirks : Html.quirks_mode,
    baseUri : string option,
    prologComments : string list,
    epilogComments : string list
  } -> Html.element -> Html.document

  (* `page opts` constructs a complete HTML document with `<html>`, `<head>`, `<title>`, and `<body>`. *)
  val page : {
    lang : string option,
    title : string,
    head : Html.node list,
    bodyAttrs : Html.attribute list,
    body : Html.node list
  } -> Html.document

  (* ---- Named Elements ---- *)

  (* `html attrs children` constructs an `<html>` element. *)
  val html : Html.attribute list -> Html.node list -> Html.element

  (* `head attrs children` constructs a `<head>` element node. *)
  val head : Html.attribute list -> Html.node list -> Html.node

  (* `body attrs children` constructs a `<body>` element node. *)
  val body : Html.attribute list -> Html.node list -> Html.node

  (* `title s` constructs a `<title>` element node containing text `s`. *)
  val title : string -> Html.node

  (* `base attrs` constructs a void `<base>` element node. *)
  val base : Html.attribute list -> Html.node

  (* `link attrs` constructs a void `<link>` element node. *)
  val link : Html.attribute list -> Html.node

  (* `meta attrs` constructs a void `<meta>` element node. *)
  val meta : Html.attribute list -> Html.node

  (* `style attrs s` constructs a `<style>` element node containing `s`. *)
  val style : Html.attribute list -> string -> Html.node

  (* `script attrs s` constructs an inline `<script>` element node containing `s`. *)
  val script : Html.attribute list -> string -> Html.node

  (* `scriptSrc attrs srcUrl` constructs an external `<script src="...">` element node. *)
  val scriptSrc : Html.attribute list -> string -> Html.node

  (* `noscript attrs children` constructs a `<noscript>` element node. *)
  val noscript : Html.attribute list -> Html.node list -> Html.node

  (* `header attrs children` constructs a `<header>` element node. *)
  val header : Html.attribute list -> Html.node list -> Html.node

  (* `footer attrs children` constructs a `<footer>` element node. *)
  val footer : Html.attribute list -> Html.node list -> Html.node

  (* `nav attrs children` constructs a `<nav>` element node. *)
  val nav : Html.attribute list -> Html.node list -> Html.node

  (* `main attrs children` constructs a `<main>` element node. *)
  val main : Html.attribute list -> Html.node list -> Html.node

  (* `section attrs children` constructs a `<section>` element node. *)
  val section : Html.attribute list -> Html.node list -> Html.node

  (* `article attrs children` constructs an `<article>` element node. *)
  val article : Html.attribute list -> Html.node list -> Html.node

  (* `aside attrs children` constructs an `<aside>` element node. *)
  val aside : Html.attribute list -> Html.node list -> Html.node

  (* `h1 attrs children` constructs an `<h1>` element node. *)
  val h1 : Html.attribute list -> Html.node list -> Html.node

  (* `h2 attrs children` constructs an `<h2>` element node. *)
  val h2 : Html.attribute list -> Html.node list -> Html.node

  (* `h3 attrs children` constructs an `<h3>` element node. *)
  val h3 : Html.attribute list -> Html.node list -> Html.node

  (* `h4 attrs children` constructs an `<h4>` element node. *)
  val h4 : Html.attribute list -> Html.node list -> Html.node

  (* `h5 attrs children` constructs an `<h5>` element node. *)
  val h5 : Html.attribute list -> Html.node list -> Html.node

  (* `h6 attrs children` constructs an `<h6>` element node. *)
  val h6 : Html.attribute list -> Html.node list -> Html.node

  (* `op div attrs children` constructs a `<div>` element node. *)
  val op div : Html.attribute list -> Html.node list -> Html.node

  (* `p attrs children` constructs a `<p>` element node. *)
  val p : Html.attribute list -> Html.node list -> Html.node

  (* `pre attrs children` constructs a `<pre>` element node. *)
  val pre : Html.attribute list -> Html.node list -> Html.node

  (* `blockquote attrs children` constructs a `<blockquote>` element node. *)
  val blockquote : Html.attribute list -> Html.node list -> Html.node

  (* `ul attrs children` constructs a `<ul>` element node. *)
  val ul : Html.attribute list -> Html.node list -> Html.node

  (* `ol attrs children` constructs an `<ol>` element node. *)
  val ol : Html.attribute list -> Html.node list -> Html.node

  (* `li attrs children` constructs an `<li>` element node. *)
  val li : Html.attribute list -> Html.node list -> Html.node

  (* `dl attrs children` constructs a `<dl>` element node. *)
  val dl : Html.attribute list -> Html.node list -> Html.node

  (* `dt attrs children` constructs a `<dt>` element node. *)
  val dt : Html.attribute list -> Html.node list -> Html.node

  (* `dd attrs children` constructs a `<dd>` element node. *)
  val dd : Html.attribute list -> Html.node list -> Html.node

  (* `figure attrs children` constructs a `<figure>` element node. *)
  val figure : Html.attribute list -> Html.node list -> Html.node

  (* `figcaption attrs children` constructs a `<figcaption>` element node. *)
  val figcaption : Html.attribute list -> Html.node list -> Html.node

  (* `hr attrs` constructs a void `<hr>` element node. *)
  val hr : Html.attribute list -> Html.node

  (* `a attrs children` constructs an `<a>` element node. *)
  val a : Html.attribute list -> Html.node list -> Html.node

  (* `span attrs children` constructs a `<span>` element node. *)
  val span : Html.attribute list -> Html.node list -> Html.node

  (* `em attrs children` constructs an `<em>` element node. *)
  val em : Html.attribute list -> Html.node list -> Html.node

  (* `strong attrs children` constructs a `<strong>` element node. *)
  val strong : Html.attribute list -> Html.node list -> Html.node

  (* `small attrs children` constructs a `<small>` element node. *)
  val small : Html.attribute list -> Html.node list -> Html.node

  (* `code attrs children` constructs a `<code>` element node. *)
  val code : Html.attribute list -> Html.node list -> Html.node

  (* `mark attrs children` constructs a `<mark>` element node. *)
  val mark : Html.attribute list -> Html.node list -> Html.node

  (* `abbr attrs children` constructs an `<abbr>` element node. *)
  val abbr : Html.attribute list -> Html.node list -> Html.node

  (* `time attrs children` constructs a `<time>` element node. *)
  val time : Html.attribute list -> Html.node list -> Html.node

  (* `sub attrs children` constructs a `<sub>` element node. *)
  val sub : Html.attribute list -> Html.node list -> Html.node

  (* `sup attrs children` constructs a `<sup>` element node. *)
  val sup : Html.attribute list -> Html.node list -> Html.node

  (* `br attrs` constructs a void `<br>` element node. *)
  val br : Html.attribute list -> Html.node

  (* `wbr attrs` constructs a void `<wbr>` element node. *)
  val wbr : Html.attribute list -> Html.node

  (* `img attrs` constructs a void `<img>` element node. *)
  val img : Html.attribute list -> Html.node

  (* `picture attrs children` constructs a `<picture>` element node. *)
  val picture : Html.attribute list -> Html.node list -> Html.node

  (* `source attrs` constructs a void `<source>` element node. *)
  val source : Html.attribute list -> Html.node

  (* `iframe attrs` constructs an `<iframe>` element node. *)
  val iframe : Html.attribute list -> Html.node

  (* `audio attrs children` constructs an `<audio>` element node. *)
  val audio : Html.attribute list -> Html.node list -> Html.node

  (* `video attrs children` constructs a `<video>` element node. *)
  val video : Html.attribute list -> Html.node list -> Html.node

  (* `canvas attrs children` constructs a `<canvas>` element node. *)
  val canvas : Html.attribute list -> Html.node list -> Html.node

  (* `table attrs children` constructs a `<table>` element node. *)
  val table : Html.attribute list -> Html.node list -> Html.node

  (* `caption attrs children` constructs a `<caption>` element node. *)
  val caption : Html.attribute list -> Html.node list -> Html.node

  (* `thead attrs children` constructs a `<thead>` element node. *)
  val thead : Html.attribute list -> Html.node list -> Html.node

  (* `tbody attrs children` constructs a `<tbody>` element node. *)
  val tbody : Html.attribute list -> Html.node list -> Html.node

  (* `tfoot attrs children` constructs a `<tfoot>` element node. *)
  val tfoot : Html.attribute list -> Html.node list -> Html.node

  (* `tr attrs children` constructs a `<tr>` element node. *)
  val tr : Html.attribute list -> Html.node list -> Html.node

  (* `th attrs children` constructs a `<th>` element node. *)
  val th : Html.attribute list -> Html.node list -> Html.node

  (* `td attrs children` constructs a `<td>` element node. *)
  val td : Html.attribute list -> Html.node list -> Html.node

  (* `colgroup attrs children` constructs a `<colgroup>` element node. *)
  val colgroup : Html.attribute list -> Html.node list -> Html.node

  (* `col attrs` constructs a void `<col>` element node. *)
  val col : Html.attribute list -> Html.node

  (* `form attrs children` constructs a `<form>` element node. *)
  val form : Html.attribute list -> Html.node list -> Html.node

  (* `fieldset attrs children` constructs a `<fieldset>` element node. *)
  val fieldset : Html.attribute list -> Html.node list -> Html.node

  (* `legend attrs children` constructs a `<legend>` element node. *)
  val legend : Html.attribute list -> Html.node list -> Html.node

  (* `label attrs children` constructs a `<label>` element node. *)
  val label : Html.attribute list -> Html.node list -> Html.node

  (* `input attrs` constructs a void `<input>` element node. *)
  val input : Html.attribute list -> Html.node

  (* `button attrs children` constructs a `<button>` element node. *)
  val button : Html.attribute list -> Html.node list -> Html.node

  (* `select attrs children` constructs a `<select>` element node. *)
  val select : Html.attribute list -> Html.node list -> Html.node

  (* `optgroup attrs children` constructs an `<optgroup>` element node. *)
  val optgroup : Html.attribute list -> Html.node list -> Html.node

  (* `option attrs children` constructs an `<option>` element node. *)
  val option : Html.attribute list -> Html.node list -> Html.node

  (* `selectedcontent attrs` constructs an empty `<selectedcontent>` element node.

     Belongs in the `<button>` that is the first child of a `<select>`
     (customizable select). Its content model is nothing: the parser fills
     it with a clone of the selected option's children, so the node is built
     empty and gets its content when the serialized document is parsed.

     Example: `Html.writeNode Html.defaultWriteConfig (HtmlBuild.selectedcontent []) = "<selectedcontent></selectedcontent>"` *)
  val selectedcontent : Html.attribute list -> Html.node

  (* `textarea attrs s` constructs a `<textarea>` element node containing text `s`. *)
  val textarea : Html.attribute list -> string -> Html.node

  (* `details attrs children` constructs a `<details>` element node. *)
  val details : Html.attribute list -> Html.node list -> Html.node

  (* `summary attrs children` constructs a `<summary>` element node. *)
  val summary : Html.attribute list -> Html.node list -> Html.node

  (* `dialog attrs children` constructs a `<dialog>` element node. *)
  val dialog : Html.attribute list -> Html.node list -> Html.node

  (* `slot attrs children` constructs a `<slot>` element node. *)
  val slot : Html.attribute list -> Html.node list -> Html.node
end
