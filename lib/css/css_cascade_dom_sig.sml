(* DOM-parameterized CSS Cascading and Inheritance Level 4 engine produced by
   `CssCascadeFn`.

   Area: XML and Web *)
signature CSS_CASCADE_DOM =
sig
  (* Immutable DOM document type from the adapted `DOM_TREE`. *)
  type document

  (* Positioned element cursor type from the adapted `DOM_TREE`. *)
  type elem_cursor

  (* `cascadeDocument cfg doc` computes cascaded styles for every element in `doc`.

     Styles are returned in preorder document order (`Vector.sub` matches
     element traversal order). *)
  val cascadeDocument : CssCascade.config -> document -> CssCascade.computed_style vector

  (* `cascadeElement cfg cur` computes the cascaded and inherited style for
     single element `cur` along its ancestor chain from the document root. *)
  val cascadeElement : CssCascade.config -> elem_cursor -> CssCascade.computed_style
end
