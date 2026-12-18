# signature MATHML_INTENT

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_INTENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_intent\_sig.sml](../../../../lib/mathml/mathml_intent_sig.sml) |

## Synopsis

```sml
signature MATHML_INTENT
structure MathmlIntent :> MATHML_INTENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlIntent`](../str/MathmlIntent.md) | MathmlIntent: W3C MathML 4.0 intent &amp; arg parser, \$ref binding validator, and ClearSpeak / SimpleSpeak speech synthesis (docs/plans/lib/mathml.md, M6). | [lib/mathml/mathml\_intent.sml](../../../../lib/mathml/mathml_intent.sml) |

W3C MathML 4.0 `intent` and `arg` expression parser, `$ref` binding
validator, Core Intent Properties, and ClearSpeak / SimpleSpeak accessible
speech synthesis.

## Interface

<pre>
signature MATHML_INTENT =
sig
  datatype <a href="#type-intent_expr">intent_expr</a> =
      <a href="#con-concept">Concept</a> of {<a href="#fld-concept.name">name</a> : string, <a href="#fld-concept.properties">properties</a> : string list}
    | <a href="#con-literal">Literal</a> of string
    | <a href="#con-argref">ArgRef</a> of {<a href="#fld-argref.name">name</a> : string, <a href="#fld-argref.properties">properties</a> : string list}
    | <a href="#con-apply">Apply</a> of {<a href="#fld-apply.head">head</a> : intent_expr, <a href="#fld-apply.args">args</a> : intent_expr list, <a href="#fld-apply.properties">properties</a> : string list}
  datatype <a href="#type-speech_style">speech_style</a> = <a href="#con-simplespeak">SimpleSpeak</a> | <a href="#con-clearspeak">ClearSpeak</a>
  val <a href="#val-parsewith">parseWith</a> : MathmlLimits.limits -&gt; string -&gt; intent_expr
  val <a href="#val-parse">parse</a> : string -&gt; intent_expr
  val <a href="#val-tostring">toString</a> : intent_expr -&gt; string
  val <a href="#val-referencedargs">referencedArgs</a> : intent_expr -&gt; string list
  val <a href="#val-collectdeclaredargs">collectDeclaredArgs</a> : MathmlTypes.node -&gt; (string * MathmlTypes.node) list
  val <a href="#val-validatenode">validateNode</a> : MathmlLimits.limits -&gt; MathmlTypes.node -&gt; string list
  val <a href="#val-tospeech">toSpeech</a> : {<a href="#fld-tospeech.style">style</a> : speech_style} -&gt; MathmlTypes.node -&gt; string
  val <a href="#val-documenttospeech">documentToSpeech</a> : {<a href="#fld-documenttospeech.style">style</a> : speech_style} -&gt; MathmlTypes.document -&gt; string
end
</pre>

### <a name="type-intent_expr"></a>`intent_expr`

```sml
datatype intent_expr =
    Concept of {name : string, properties : string list}
  | Literal of string
  | ArgRef of {name : string, properties : string list}
  | Apply of {head : intent_expr, args : intent_expr list, properties : string list}
```

Parsed W3C MathML 4.0 `intent` expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-concept"></a>`Concept` | `{name : string, properties : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-concept.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-concept.properties"></a>`properties` | `string list` |  |
| <a name="con-literal"></a>`Literal` | `string` |  |
| <a name="con-argref"></a>`ArgRef` | `{name : string, properties : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-argref.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-argref.properties"></a>`properties` | `string list` |  |
| <a name="con-apply"></a>`Apply` | `{head : intent_expr, args : intent_expr list, properties : string list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-apply.head"></a>`head` | `intent_expr` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-apply.args"></a>`args` | `intent_expr list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-apply.properties"></a>`properties` | `string list` |  |

### <a name="type-speech_style"></a>`speech_style`

```sml
datatype speech_style = SimpleSpeak | ClearSpeak
```

Accessibility speech verbosity style for [`toSpeech`](#val-tospeech).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplespeak"></a>`SimpleSpeak` |  |  |
| <a name="con-clearspeak"></a>`ClearSpeak` |  |  |

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : MathmlLimits.limits -> string -> intent_expr
```

`parseWith limits s` parses a MathML 4.0 `intent` attribute string under `limits`.

**Raises** [`MathmlError.Error`](../sig/MATHML_ERROR.md#exn-error) (`IntentError` or `LimitExceeded`) on malformed syntax or excessive nesting.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> intent_expr
```

`parse s` parses a MathML 4.0 `intent` attribute string under [`MathmlLimits.defaults`](../sig/MATHML_LIMITS.md#val-defaults).

**Example** `case MathmlIntent.parse "power($x, 2)" of MathmlIntent.Apply _ => true | _ => false`

### <a name="val-tostring"></a>`toString`

```sml
val toString : intent_expr -> string
```

`toString expr` formats `expr` back to canonical MathML 4.0 `intent` syntax.

**Example** `MathmlIntent.toString (MathmlIntent.parse "open-interval($a, $b)") = "open-interval($a, $b)"`

### <a name="val-referencedargs"></a>`referencedArgs`

```sml
val referencedArgs : intent_expr -> string list
```

`referencedArgs expr` returns all `$name` argument names referenced inside `expr` in left-to-right order.

### <a name="val-collectdeclaredargs"></a>`collectDeclaredArgs`

```sml
val collectDeclaredArgs : MathmlTypes.node -> (string * MathmlTypes.node) list
```

`collectDeclaredArgs node` returns all `arg="..."` attribute names declared on descendants of `node` (stopping at nested `intent` scopes).

### <a name="val-validatenode"></a>`validateNode`

```sml
val validateNode : MathmlLimits.limits -> MathmlTypes.node -> string list
```

`validateNode node` validates `intent` syntax and `$arg` bindings across `node`, returning diagnostic messages.

### <a name="val-tospeech"></a>`toSpeech`

```sml
val toSpeech : {style : speech_style} -> MathmlTypes.node -> string
```

`toSpeech {style} node` synthesizes accessible natural-language speech text for `node`, honoring MathML 4.0 `intent`/`arg` expressions and Core Intent Properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tospeech.style"></a>`style` | `speech_style` |  |

### <a name="val-documenttospeech"></a>`documentToSpeech`

```sml
val documentToSpeech : {style : speech_style} -> MathmlTypes.document -> string
```

`documentToSpeech {style} doc` synthesizes accessible speech for an entire MathML `document`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-documenttospeech.style"></a>`style` | `speech_style` |  |

## See also

[`MATHML_TYPES`](../sig/MATHML_TYPES.md), [`MATHML_VALIDATE`](../sig/MATHML_VALIDATE.md)

---

<sub>Generated by runedoc from lib/mathml/mathml\_intent\_sig.sml; do not edit.</sub>
