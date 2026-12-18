(* Pure functional Huet zipper over `Asn1Doc.doc` providing O(1) parent, child,
   and sibling navigation together with local lossless binary/PEM CST edits.

   Area: Data formats *)
signature ASN1_CURSOR =
sig
  (* Immutable zipper focused on a single TLV node inside `Asn1Doc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root TLV (or first PEM block's root TLV) of `d`. *)
  val fromDoc : Asn1Doc.doc -> cursor

  (* `fromPemBlock (d, idx)` focuses on the root TLV of PEM block `idx`. *)
  val fromPemBlock : Asn1Doc.doc * int -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated `Asn1Doc.doc`. *)
  val toDoc : cursor -> Asn1Doc.doc

  (* `node c` returns the `Asn1.tlv` currently under focus. *)
  val node : cursor -> Asn1.tlv

  (* `current c` returns the `Asn1.tlv` currently under focus (alias for `node`). *)
  val current : cursor -> Asn1.tlv

  (* `tag c` returns the `Asn1Tag.tag` of the focused TLV. *)
  val tag : cursor -> Asn1Tag.tag

  (* `rawBytes c` returns the exact raw encoded bytes of the focused TLV. *)
  val rawBytes : cursor -> Word8Vector.vector

  (* `path c` returns the `Asn1Path.path` from root to the current focus. *)
  val path : cursor -> Asn1Path.path

  (* `depth c` returns the nesting depth of `c` (root = 0). *)
  val depth : cursor -> int

  (* `up c` moves focus to the parent container, or `NONE` at root. *)
  val up : cursor -> cursor option

  (* `parent c` moves focus to the parent container, or `NONE` at root (alias for `up`). *)
  val parent : cursor -> cursor option

  (* `top c` moves focus to the root TLV. *)
  val top : cursor -> cursor

  (* `root c` moves focus to the root TLV (alias for `top`). *)
  val root : cursor -> cursor

  (* `firstChild c` moves focus to the first child of a constructed TLV, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves focus to the last child of a constructed TLV, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `nthChild (c, i)` moves focus to child `i` (0-based or negative from end), or `NONE`. *)
  val nthChild : cursor * int -> cursor option

  (* `downIndex (c, i)` moves focus to child `i` (0-based or negative from end), or `NONE` (alias for `nthChild`). *)
  val downIndex : cursor * int -> cursor option

  (* `findTag (c, tg)` moves focus to the first child matching tag identity `tg`, or `NONE`. *)
  val findTag : cursor * Asn1Tag.tag -> cursor option

  (* `nextSibling c` moves focus to the next sibling, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves focus to the previous sibling, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* `goto (d, p)` navigates directly from `d` to concrete path `p`, or `NONE`. *)
  val goto : Asn1Doc.doc * Asn1Path.path -> cursor option

  (* `replaceTlv (c, t)` replaces the focused TLV with `t` losslessly. *)
  val replaceTlv : cursor * Asn1.tlv -> cursor

  (* `replaceValue (c, v)` replaces the focused TLV with DER-encoded `v`. *)
  val replaceValue : cursor * Asn1.value -> cursor

  (* `modifyTlv (c, f)` transforms the focused TLV with `f`. *)
  val modifyTlv : cursor * (Asn1.tlv -> Asn1.tlv) -> cursor

  (* `insertBefore (c, t)` inserts `t` immediately before the focused node. *)
  val insertBefore : cursor * Asn1.tlv -> cursor

  (* `insertAfter (c, t)` inserts `t` immediately after the focused node. *)
  val insertAfter : cursor * Asn1.tlv -> cursor

  (* `appendChild (c, t)` appends `t` to the focused constructed container. *)
  val appendChild : cursor * Asn1.tlv -> cursor

  (* `delete c` removes the focused node, returning focus on its parent or `NONE` at root. *)
  val delete : cursor -> cursor option

  (* `reencodeDer c` canonicalizes the focused subtree to strict DER. *)
  val reencodeDer : cursor -> cursor
end
