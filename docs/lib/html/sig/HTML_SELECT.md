# signature HTML_SELECT

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_SELECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_select\_sig.sml](../../../../lib/html/html_select_sig.sml) |

## Synopsis

```sml
signature HTML_SELECT
structure HtmlSelect :> HTML_SELECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlSelect`](../str/HtmlSelect.md) |  | [lib/html/html\_select.sml](../../../../lib/html/html_select.sml) |

CSS Selectors Level 3 and Level 4 matching over [`HtmlCursor`](../str/HtmlCursor.md) adhering to
HTML Living Standard §4.16.3 and quirks-mode case-insensitivity rules.

## Interface

<pre>
signature HTML_SELECT =
sig
  type <a href="#type-match_env">match_env</a> = {
    <a href="#fld-match_env.namespaces">namespaces</a> : (string option * string) list,
    <a href="#fld-match_env.targetid">targetId</a> : string option,
    <a href="#fld-match_env.activestates">activeStates</a> : string list,
    <a href="#fld-match_env.quirks">quirks</a> : Html.quirks_mode option
  }
  val <a href="#val-defaultmatchenv">defaultMatchEnv</a> : match_env
  val <a href="#val-matches">matches</a> : match_env -&gt; CssSelect.selector_list * HtmlCursor.cursor -&gt; bool
  val <a href="#val-queryall">queryAll</a> : match_env -&gt; CssSelect.selector_list * Html.document -&gt; HtmlCursor.cursor list
  val <a href="#val-queryfirst">queryFirst</a> : match_env -&gt; CssSelect.selector_list * Html.document -&gt; HtmlCursor.cursor option
  val <a href="#val-queryfrom">queryFrom</a> : match_env -&gt; CssSelect.selector_list * HtmlCursor.cursor -&gt; HtmlCursor.cursor list
  val <a href="#val-select">select</a> : string -&gt; Html.document -&gt; HtmlCursor.cursor list
  val <a href="#val-selectfirst">selectFirst</a> : string -&gt; Html.document -&gt; HtmlCursor.cursor option
  val <a href="#val-selectcursor">selectCursor</a> : string -&gt; HtmlCursor.cursor -&gt; HtmlCursor.cursor list
  val <a href="#val-selectfirstcursor">selectFirstCursor</a> : string -&gt; HtmlCursor.cursor -&gt; HtmlCursor.cursor option
  val <a href="#val-filter">filter</a> : string -&gt; HtmlCursor.cursor list -&gt; HtmlCursor.cursor list
end
</pre>

### <a name="type-match_env"></a>`match_env`

```sml
type match_env = {
  namespaces : (string option * string) list,
  targetId : string option,
  activeStates : string list,
  quirks : Html.quirks_mode option
}
```

Matching environment: namespaces, target element ID, dynamic pseudo-class states, and quirks-mode override.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_env.namespaces"></a>`namespaces` | `(string option * string) list` |  |
| <a name="fld-match_env.targetid"></a>`targetId` | `string option` |  |
| <a name="fld-match_env.activestates"></a>`activeStates` | `string list` |  |
| <a name="fld-match_env.quirks"></a>`quirks` | `Html.quirks_mode option` |  |

### <a name="val-defaultmatchenv"></a>`defaultMatchEnv`

```sml
val defaultMatchEnv : match_env
```

Default matching environment with no namespaces, no target ID, no active states, and no quirks override.

### <a name="val-matches"></a>`matches`

```sml
val matches : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> bool
```

`matches env (sels, cur)` evaluates whether focused element `cur` matches selector list `sels` under `env`.

### <a name="val-queryall"></a>`queryAll`

```sml
val queryAll : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor list
```

`queryAll env (sels, doc)` returns all element cursors in `doc` matching selector list `sels` under `env`.

### <a name="val-queryfirst"></a>`queryFirst`

```sml
val queryFirst : match_env -> CssSelect.selector_list * Html.document -> HtmlCursor.cursor option
```

`queryFirst env (sels, doc)` returns the first element cursor in `doc` matching `sels` under `env`, if any.

### <a name="val-queryfrom"></a>`queryFrom`

```sml
val queryFrom : match_env -> CssSelect.selector_list * HtmlCursor.cursor -> HtmlCursor.cursor list
```

`queryFrom env (sels, cur)` returns all matching element cursors in the subtree rooted at `cur`.

### <a name="val-select"></a>`select`

```sml
val select : string -> Html.document -> HtmlCursor.cursor list
```

`select selector doc` parses `selector` and queries all matching element cursors in `doc`.

**Raises** [`CssSelect.SelectorError`](../../css/sig/CSS_SELECT.md#exn-selectorerror) if `selector` is empty or has invalid CSS selector syntax.

### <a name="val-selectfirst"></a>`selectFirst`

```sml
val selectFirst : string -> Html.document -> HtmlCursor.cursor option
```

`selectFirst selector doc` parses `selector` and returns the first matching element cursor in `doc`.

**Raises** [`CssSelect.SelectorError`](../../css/sig/CSS_SELECT.md#exn-selectorerror) if `selector` is empty or has invalid CSS selector syntax.

### <a name="val-selectcursor"></a>`selectCursor`

```sml
val selectCursor : string -> HtmlCursor.cursor -> HtmlCursor.cursor list
```

`selectCursor selector cur` parses `selector` and queries all matching element cursors under `cur`.

**Raises** [`CssSelect.SelectorError`](../../css/sig/CSS_SELECT.md#exn-selectorerror) if `selector` is empty or has invalid CSS selector syntax.

### <a name="val-selectfirstcursor"></a>`selectFirstCursor`

```sml
val selectFirstCursor : string -> HtmlCursor.cursor -> HtmlCursor.cursor option
```

`selectFirstCursor selector cur` parses `selector` and returns the first matching element cursor under `cur`.

**Raises** [`CssSelect.SelectorError`](../../css/sig/CSS_SELECT.md#exn-selectorerror) if `selector` is empty or has invalid CSS selector syntax.

### <a name="val-filter"></a>`filter`

```sml
val filter : string -> HtmlCursor.cursor list -> HtmlCursor.cursor list
```

`filter selector cursors` filters `cursors` keeping only element cursors matching `selector`.

**Raises** [`CssSelect.SelectorError`](../../css/sig/CSS_SELECT.md#exn-selectorerror) if `selector` is empty or has invalid CSS selector syntax.

---

<sub>Generated by runedoc from lib/html/html\_select\_sig.sml; do not edit.</sub>
