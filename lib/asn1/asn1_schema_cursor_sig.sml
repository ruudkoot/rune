(* Pure functional Huet zipper over `Asn1SchemaDoc.doc` providing O(1) module,
   assignment, and component navigation with local lossless `.asn` source edits.

   Area: Data formats *)
signature ASN1_SCHEMA_CURSOR =
sig
  (* Immutable zipper focused on a module, assignment, or component inside `Asn1SchemaDoc.doc`. *)
  type cursor

  (* Focused node kind. *)
  datatype focus =
      FocusModule of Asn1Schema.module_ast
    | FocusAssignment of Asn1Schema.assignment
    | FocusComponent of Asn1Schema.component
    | FocusChoiceAlt of Asn1Schema.choice_alt

  (* `fromDoc d` focuses on the first module of `d`, or `NONE` if empty. *)
  val fromDoc : Asn1SchemaDoc.doc -> cursor option

  (* `gotoModule (d, modName)` focuses on module `modName`, or `NONE`. *)
  val gotoModule : Asn1SchemaDoc.doc * string -> cursor option

  (* `gotoAssignment (d, modName, name)` focuses on assignment `name` in `modName`, or `NONE`. *)
  val gotoAssignment : Asn1SchemaDoc.doc * string * string -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated `Asn1SchemaDoc.doc`. *)
  val toDoc : cursor -> Asn1SchemaDoc.doc

  (* `focus c` returns the AST view of the node currently under focus. *)
  val focus : cursor -> focus

  (* `rawText c` returns the exact current source slice of the focused node. *)
  val rawText : cursor -> string

  (* `up c` moves focus to the enclosing assignment or module, or `NONE` at module level. *)
  val up : cursor -> cursor option

  (* `firstChild c` descends into the first assignment or component, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `nextSibling c` moves to the next sibling module, assignment, or component, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the previous sibling module, assignment, or component, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* `replaceType (c, newTy)` replaces the type of a focused `TypeAssign` losslessly. *)
  val replaceType : cursor * Asn1Schema.asn_type -> cursor

  (* `insertComponentAfter (c, comp)` appends `comp` to the enclosing or focused `SEQUENCE`/`SET`. *)
  val insertComponentAfter : cursor * Asn1Schema.component -> cursor

  (* `insertComponentBefore (c, comp)` inserts `comp` into the enclosing `SEQUENCE`/`SET`. *)
  val insertComponentBefore : cursor * Asn1Schema.component -> cursor

  (* `delete c` deletes the focused assignment or component, returning focus on its parent. *)
  val delete : cursor -> cursor option
end
