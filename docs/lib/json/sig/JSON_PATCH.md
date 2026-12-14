# signature JSON_PATCH

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON_PATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_patch\_sig.sml](../../../../lib/json/json_patch_sig.sml) |

## Synopsis

```sml
signature JSON_PATCH
structure JsonPatch :> JSON_PATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonPatch`](../str/JsonPatch.md) |  | [lib/json/json\_patch.sml](../../../../lib/json/json_patch.sml) |

RFC 6902 JSON Patch (atomic apply and minimal structural diff) and RFC 7396
JSON Merge Patch over [`Json.value`](../sig/JSON.md#type-value).

## Contents

[RFC 7396 JSON Merge Patch](#rfc-7396-json-merge-patch)

## Interface

<pre>
signature JSON_PATCH =
sig
  datatype <a href="#type-operation">operation</a> =
      <a href="#con-add">Add</a> of {<a href="#fld-add.path">path</a> : JsonPointer.pointer, <a href="#fld-add.value">value</a> : Json.value}
    | <a href="#con-remove">Remove</a> of {<a href="#fld-remove.path">path</a> : JsonPointer.pointer}
    | <a href="#con-replace">Replace</a> of {<a href="#fld-replace.path">path</a> : JsonPointer.pointer, <a href="#fld-replace.value">value</a> : Json.value}
    | <a href="#con-move">Move</a> of {<a href="#fld-move.from">from</a> : JsonPointer.pointer, <a href="#fld-move.path">path</a> : JsonPointer.pointer}
    | <a href="#con-copy">Copy</a> of {<a href="#fld-copy.from">from</a> : JsonPointer.pointer, <a href="#fld-copy.path">path</a> : JsonPointer.pointer}
    | <a href="#con-test">Test</a> of {<a href="#fld-test.path">path</a> : JsonPointer.pointer, <a href="#fld-test.value">value</a> : Json.value}
  type <a href="#type-patch">patch</a> = operation list
  val <a href="#val-fromjson">fromJson</a> : Json.value -&gt; patch
  val <a href="#val-tojson">toJson</a> : patch -&gt; Json.value
  val <a href="#val-apply">apply</a> : patch * Json.value -&gt; Json.value
  val <a href="#val-applywithlimits">applyWithLimits</a> : JsonConfig.limits -&gt; patch * Json.value -&gt; Json.value
  val <a href="#val-diff">diff</a> : Json.value * Json.value -&gt; patch
  val <a href="#val-applymergepatch">applyMergePatch</a> : Json.value * Json.value -&gt; Json.value
  val <a href="#val-diffmergepatch">diffMergePatch</a> : Json.value * Json.value -&gt; Json.value
end
</pre>

### <a name="type-operation"></a>`operation`

```sml
datatype operation =
    Add of {path : JsonPointer.pointer, value : Json.value}
  | Remove of {path : JsonPointer.pointer}
  | Replace of {path : JsonPointer.pointer, value : Json.value}
  | Move of {from : JsonPointer.pointer, path : JsonPointer.pointer}
  | Copy of {from : JsonPointer.pointer, path : JsonPointer.pointer}
  | Test of {path : JsonPointer.pointer, value : Json.value}
```

A single RFC 6902 JSON Patch operation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-add"></a>`Add` | `{path : JsonPointer.pointer, value : Json.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.path"></a>`path` | `JsonPointer.pointer` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.value"></a>`value` | `Json.value` |  |
| <a name="con-remove"></a>`Remove` | `{path : JsonPointer.pointer}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remove.path"></a>`path` | `JsonPointer.pointer` |  |
| <a name="con-replace"></a>`Replace` | `{path : JsonPointer.pointer, value : Json.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.path"></a>`path` | `JsonPointer.pointer` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.value"></a>`value` | `Json.value` |  |
| <a name="con-move"></a>`Move` | `{from : JsonPointer.pointer, path : JsonPointer.pointer}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.from"></a>`from` | `JsonPointer.pointer` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.path"></a>`path` | `JsonPointer.pointer` |  |
| <a name="con-copy"></a>`Copy` | `{from : JsonPointer.pointer, path : JsonPointer.pointer}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.from"></a>`from` | `JsonPointer.pointer` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.path"></a>`path` | `JsonPointer.pointer` |  |
| <a name="con-test"></a>`Test` | `{path : JsonPointer.pointer, value : Json.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.path"></a>`path` | `JsonPointer.pointer` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.value"></a>`value` | `Json.value` |  |

### <a name="type-patch"></a>`patch`

```sml
type patch = operation list
```

An ordered RFC 6902 patch document.

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : Json.value -> patch
```

`fromJson j` decodes an RFC 6902 JSON Patch array into [`patch`](#type-patch).

**Raises** [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) (`Patch` or `Pointer`) on malformed operations.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : patch -> Json.value
```

`toJson p` encodes `p` as a standard RFC 6902 JSON array.

### <a name="val-apply"></a>`apply`

```sml
val apply : patch * Json.value -> Json.value
```

`apply (p, doc)` atomically applies RFC 6902 patch `p` to `doc`.

**Raises** [`JsonPos.JsonError`](../sig/JSON_POS.md#exn-jsonerror) (`Patch`, `PatchTestFailed`, or `Limit`) on error.

**Example** `Json.equal (JsonPatch.apply ([JsonPatch.Add {path = JsonPointer.parse "/b", value = Json.int 2}], Json.Object [("a", Json.int 1)]), Json.Object [("a", Json.int 1), ("b", Json.int 2)])`

### <a name="val-applywithlimits"></a>`applyWithLimits`

```sml
val applyWithLimits : JsonConfig.limits -> patch * Json.value -> Json.value
```

`applyWithLimits lim (p, doc)` applies `p` enforcing `maxPatchCopyNodes`.

### <a name="val-diff"></a>`diff`

```sml
val diff : Json.value * Json.value -> patch
```

`diff (beforeDoc, afterDoc)` computes a minimal RFC 6902 patch such that
`Json.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`.

## RFC 7396 JSON Merge Patch

### <a name="val-applymergepatch"></a>`applyMergePatch`

```sml
val applyMergePatch : Json.value * Json.value -> Json.value
```

`applyMergePatch (mergePatch, target)` applies RFC 7396 Merge Patch to `target`.

### <a name="val-diffmergepatch"></a>`diffMergePatch`

```sml
val diffMergePatch : Json.value * Json.value -> Json.value
```

`diffMergePatch (beforeDoc, afterDoc)` computes an RFC 7396 merge patch
transforming `beforeDoc` into `afterDoc`.

Note that RFC 7396 uses [`null`](../../basis/sig/LIST.md#val-null) to delete object keys, so object members
whose value is [`null`](../../basis/sig/LIST.md#val-null) in `afterDoc` cannot be represented as kept keys.

---

<sub>Generated by runedoc from lib/json/json\_patch\_sig.sml; do not edit.</sub>
