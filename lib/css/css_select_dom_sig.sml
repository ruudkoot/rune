(* DOM-parameterized CSS Selectors Level 3 and Level 4 matching and querying
   produced by `CssSelectFn`.

   Area: XML and Web *)
signature CSS_SELECT_DOM =
sig
  (* Immutable DOM document type from the adapted `DOM_TREE`. *)
  type document

  (* Positioned element cursor type from the adapted `DOM_TREE`. *)
  type elem_cursor

  (* `matches env (sels, cur)` is `true` iff the element at `cur` matches at least
     one complex selector in `sels` under `env`. *)
  val matches : CssSelect.match_env -> CssSelect.selector_list * elem_cursor -> bool

  (* `queryAll env (sels, doc)` returns cursors for every element in `doc`
     matching `sels` under `env` in preorder document order. *)
  val queryAll : CssSelect.match_env -> CssSelect.selector_list * document -> elem_cursor list

  (* `queryFirst env (sels, doc)` returns the first matching element in `doc`
     in preorder order, or `NONE`. *)
  val queryFirst : CssSelect.match_env -> CssSelect.selector_list * document -> elem_cursor option

  (* `queryAllFrom env (sels, cur)` returns cursors for every element in the
     subtree rooted at `cur` matching `sels` in preorder order. *)
  val queryAllFrom : CssSelect.match_env -> CssSelect.selector_list * elem_cursor -> elem_cursor list

  (* `queryFirstFrom env (sels, cur)` returns the first matching element in
     the subtree rooted at `cur` in preorder order, or `NONE`. *)
  val queryFirstFrom : CssSelect.match_env -> CssSelect.selector_list * elem_cursor -> elem_cursor option

  (* `select selector doc` parses `selector` under `CssSelect.defaultMatchEnv`
     and returns all matching elements in `doc`.

     Raises: `CssSelect.SelectorError` on malformed selector syntax. *)
  val select : string -> document -> elem_cursor list

  (* `selectFirst selector doc` parses `selector` under `CssSelect.defaultMatchEnv`
     and returns the first matching element in `doc`, or `NONE`.

     Raises: `CssSelect.SelectorError` on malformed selector syntax. *)
  val selectFirst : string -> document -> elem_cursor option
end
