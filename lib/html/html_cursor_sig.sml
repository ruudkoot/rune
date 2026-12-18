(* Pure Huet zipper cursor over HTML documents, elements, and inert `<template>`
   fragments with XPath axes, HTML contextual resolution, and functional edits.

   Area: XML and Web *)
signature HTML_CURSOR =
sig
  (* A pure functional cursor focused on a node inside an HTML tree. *)
  type cursor

  (* `fromDocument doc` focuses on the root element of `doc`, returning `NONE` if the document has no root element. *)
  val fromDocument : Html.document -> cursor option

  (* `fromElement elem` focuses on `elem` as a standalone root element. *)
  val fromElement : Html.element -> cursor

  (* ---- Focus inspection and O(1) local navigation ---- *)

  (* `current c` is the `Html.node` currently focused by `c`. *)
  val current : cursor -> Html.node

  (* `currentElement c` is `SOME e` when `current c` is `Html.Element e`, or `NONE` otherwise. *)
  val currentElement : cursor -> Html.element option

  (* `quirksMode c` is the quirks mode of the enclosing document, or `Html.NoQuirks` if created from an element. *)
  val quirksMode : cursor -> Html.quirks_mode

  (* `parent c` moves up to the enclosing element, or returns `NONE` at the root. *)
  val parent : cursor -> cursor option

  (* `root c` moves up to the root element of the tree. *)
  val root : cursor -> cursor

  (* `firstChild c` moves to the first child of the focused element, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child of the focused element, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* ---- Inert `<template>` Navigation ---- *)

  (* `enterTemplate c` enters the inert `templateContent` fragment of a `<template>` element, focusing on its first child node. *)
  val enterTemplate : cursor -> cursor option

  (* `isInsideTemplate c` evaluates to `true` iff `c` is currently focused inside an inert `<template>` fragment. *)
  val isInsideTemplate : cursor -> bool

  (* ---- XPath-aligned axes ---- *)

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* `childElements c` lists cursors for direct `Html.Element` children of `c`. *)
  val childElements : cursor -> cursor list

  (* `ancestors c` lists cursors for every ancestor of `c`, nearest parent first. *)
  val ancestors : cursor -> cursor list

  (* `ancestorsOrSelf c` is `c :: ancestors c`. *)
  val ancestorsOrSelf : cursor -> cursor list

  (* `descendants c` lists cursors for every strict descendant of `c` in document (preorder) order. *)
  val descendants : cursor -> cursor list

  (* `descendantsOrSelf c` is `c :: descendants c`. *)
  val descendantsOrSelf : cursor -> cursor list

  (* `precedingSiblings c` lists sibling cursors before `c` in document order. *)
  val precedingSiblings : cursor -> cursor list

  (* `followingSiblings c` lists sibling cursors after `c` in document order. *)
  val followingSiblings : cursor -> cursor list

  (* `preceding c` lists all non-ancestor cursors occurring before `c` in document order. *)
  val preceding : cursor -> cursor list

  (* `following c` lists all non-descendant cursors occurring after `c` in document order. *)
  val following : cursor -> cursor list

  (* ---- Contextual Resolution & Lookup ---- *)

  (* `lang c` returns the effective inherited `lang` or `xml:lang` language tag at `c`, or `NONE` if unspecified or empty. *)
  val lang : cursor -> string option

  (* `dir c` returns the effective inherited text directionality (`"ltr"`, `"rtl"`, or `"auto"`) at `c`, or `NONE` if unspecified. *)
  val dir : cursor -> string option

  (* `baseUri c` returns the effective base URI at `c` per WHATWG section 4.2.2 and RFC 3986. *)
  val baseUri : cursor -> Uri.t option

  (* `resolveHref (c, href)` resolves a relative or absolute URL reference against the effective `baseUri c`. *)
  val resolveHref : cursor * string -> Uri.t option

  (* `findById (doc, id)` searches the document tree for an element with matching `id`.

     Strictly respects inert template boundaries: elements inside `<template>`
     `templateContent` are excluded and can only be queried after focusing
     inside the template via `enterTemplate`. *)
  val findById : Html.document * string -> cursor option

  (* ---- Functional Editing & Reconstruction ---- *)

  (* `replace n c` returns a new cursor with `current` replaced by `n`. *)
  val replace : Html.node -> cursor -> cursor

  (* `insertBefore n c` inserts node `n` immediately before `c` as a sibling, returning `NONE` at the root. *)
  val insertBefore : Html.node -> cursor -> cursor option

  (* `insertAfter n c` inserts node `n` immediately after `c` as a sibling, returning `NONE` at the root. *)
  val insertAfter : Html.node -> cursor -> cursor option

  (* `appendChild n c` appends `n` as the last child of element `c`, or `NONE` if `c` is not an element. *)
  val appendChild : Html.node -> cursor -> cursor option

  (* `prependChild n c` prepends `n` as the first child of element `c`, or `NONE` if `c` is not an element. *)
  val prependChild : Html.node -> cursor -> cursor option

  (* `remove c` deletes the focused node and focuses on an adjacent sibling or parent, returning `NONE` at the root. *)
  val remove : cursor -> cursor option

  (* `delete c` is an alias for `remove c`. *)
  val delete : cursor -> cursor option

  (* `setAttr attr c` sets or replaces an attribute on the focused element `c`, or returns `NONE` if `c` is not an element. *)
  val setAttr : Html.attribute -> cursor -> cursor option

  (* `removeAttr name c` removes an attribute matching `name` (case-insensitive in HTML) from `c`, or returns `NONE` if `c` is not an element. *)
  val removeAttr : string -> cursor -> cursor option

  (* `toElement c` zips back to the root and returns the reconstructed root `Html.element`. *)
  val toElement : cursor -> Html.element

  (* `toDocument c` zips back to the root and returns the reconstructed `Html.document`, or `NONE` if created from an element. *)
  val toDocument : cursor -> Html.document option
end
