(* CSS Selectors Level 3 and Level 4 matching over `HtmlCursor` adhering to
   HTML Living Standard §4.16.3 and quirks-mode case-insensitivity rules.

   Area: XML and Web *)
signature HTML_SELECT =
sig
  (* Matching environment: namespaces, target element ID, dynamic pseudo-class states, and quirks-mode override. *)
  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list,
    quirks : Html.quirks_mode option
  }

  (* Default matching environment with no namespaces, no target ID, no active states, and no quirks override. *)
  val defaultMatchEnv : match_env

  (* `matches env (sels, cur)` evaluates whether focused element `cur` matches selector list `sels` under `env`. *)
  val matches : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> bool

  (* `queryAll env (sels, doc)` returns all element cursors in `doc` matching selector list `sels` under `env`. *)
  val queryAll : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor list

  (* `queryFirst env (sels, doc)` returns the first element cursor in `doc` matching `sels` under `env`, if any. *)
  val queryFirst : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor option

  (* `queryFrom env (sels, cur)` returns all matching element cursors in the subtree rooted at `cur`. *)
  val queryFrom : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> HtmlCursor.cursor list

  (* `select selector doc` parses `selector` and queries all matching element cursors in `doc`.

     Raises: `CssSelect.SelectorError` if `selector` is empty or has invalid CSS selector syntax. *)
  val select : string -> Html.document -> HtmlCursor.cursor list

  (* `selectFirst selector doc` parses `selector` and returns the first matching element cursor in `doc`.

     Raises: `CssSelect.SelectorError` if `selector` is empty or has invalid CSS selector syntax. *)
  val selectFirst : string -> Html.document -> HtmlCursor.cursor option

  (* `selectCursor selector cur` parses `selector` and queries all matching element cursors under `cur`.

     Raises: `CssSelect.SelectorError` if `selector` is empty or has invalid CSS selector syntax. *)
  val selectCursor : string -> HtmlCursor.cursor -> HtmlCursor.cursor list

  (* `selectFirstCursor selector cur` parses `selector` and returns the first matching element cursor under `cur`.

     Raises: `CssSelect.SelectorError` if `selector` is empty or has invalid CSS selector syntax. *)
  val selectFirstCursor : string -> HtmlCursor.cursor -> HtmlCursor.cursor option

  (* `filter selector cursors` filters `cursors` keeping only element cursors matching `selector`.

     Raises: `CssSelect.SelectorError` if `selector` is empty or has invalid CSS selector syntax. *)
  val filter : string -> HtmlCursor.cursor list -> HtmlCursor.cursor list
end
