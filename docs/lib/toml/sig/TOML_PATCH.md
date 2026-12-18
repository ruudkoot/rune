# signature TOML_PATCH

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_PATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_patch\_sig.sml](../../../../lib/toml/toml_patch_sig.sml) |

## Synopsis

```sml
signature TOML_PATCH
structure TomlPatch :> TOML_PATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlPatch`](../str/TomlPatch.md) |  | [lib/toml/toml\_patch.sml](../../../../lib/toml/toml_patch.sml) |

Structural patch and minimal diff over [`Toml.value`](../sig/TOML.md#type-value) and [`TomlPath.path`](../sig/TOML_PATH.md#type-path).

## Interface

<pre>
signature TOML_PATCH =
sig
  datatype <a href="#type-operation">operation</a> =
      <a href="#con-add">Add</a> of {<a href="#fld-add.path">path</a> : TomlPath.path, <a href="#fld-add.value">value</a> : Toml.value}
    | <a href="#con-remove">Remove</a> of {<a href="#fld-remove.path">path</a> : TomlPath.path}
    | <a href="#con-replace">Replace</a> of {<a href="#fld-replace.path">path</a> : TomlPath.path, <a href="#fld-replace.value">value</a> : Toml.value}
    | <a href="#con-move">Move</a> of {<a href="#fld-move.from">from</a> : TomlPath.path, <a href="#fld-move.path">path</a> : TomlPath.path}
    | <a href="#con-copy">Copy</a> of {<a href="#fld-copy.from">from</a> : TomlPath.path, <a href="#fld-copy.path">path</a> : TomlPath.path}
    | <a href="#con-test">Test</a> of {<a href="#fld-test.path">path</a> : TomlPath.path, <a href="#fld-test.value">value</a> : Toml.value}
  type <a href="#type-patch">patch</a> = operation list
  val <a href="#val-apply">apply</a> : patch * Toml.value -&gt; Toml.value
  val <a href="#val-applywithlimits">applyWithLimits</a> : TomlConfig.limits -&gt; patch * Toml.value -&gt; Toml.value
  val <a href="#val-diff">diff</a> : Toml.value * Toml.value -&gt; patch
  val <a href="#val-applymergepatch">applyMergePatch</a> : Toml.value * Toml.value -&gt; Toml.value
  val <a href="#val-diffmergepatch">diffMergePatch</a> : Toml.value * Toml.value -&gt; Toml.value
end
</pre>

### <a name="type-operation"></a>`operation`

```sml
datatype operation =
    Add of {path : TomlPath.path, value : Toml.value}
  | Remove of {path : TomlPath.path}
  | Replace of {path : TomlPath.path, value : Toml.value}
  | Move of {from : TomlPath.path, path : TomlPath.path}
  | Copy of {from : TomlPath.path, path : TomlPath.path}
  | Test of {path : TomlPath.path, value : Toml.value}
```

A single structural patch operation targeting a concrete [`TomlPath.path`](../sig/TOML_PATH.md#type-path).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-add"></a>`Add` | `{path : TomlPath.path, value : Toml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.path"></a>`path` | `TomlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.value"></a>`value` | `Toml.value` |  |
| <a name="con-remove"></a>`Remove` | `{path : TomlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remove.path"></a>`path` | `TomlPath.path` |  |
| <a name="con-replace"></a>`Replace` | `{path : TomlPath.path, value : Toml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.path"></a>`path` | `TomlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.value"></a>`value` | `Toml.value` |  |
| <a name="con-move"></a>`Move` | `{from : TomlPath.path, path : TomlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.from"></a>`from` | `TomlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.path"></a>`path` | `TomlPath.path` |  |
| <a name="con-copy"></a>`Copy` | `{from : TomlPath.path, path : TomlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.from"></a>`from` | `TomlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.path"></a>`path` | `TomlPath.path` |  |
| <a name="con-test"></a>`Test` | `{path : TomlPath.path, value : Toml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.path"></a>`path` | `TomlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.value"></a>`value` | `Toml.value` |  |

### <a name="type-patch"></a>`patch`

```sml
type patch = operation list
```

An ordered structural TOML patch.

### <a name="val-apply"></a>`apply`

```sml
val apply : patch * Toml.value -> Toml.value
```

`apply (p, doc)` atomically applies patch `p` to `doc`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Patch`, `Path`, or `Limit`) on error.

**Example** `Toml.equal (TomlPatch.apply ([TomlPatch.Add {path = TomlPath.parse "b", value = Toml.Int (IntInf.fromInt 2)}], Toml.Table [("a", Toml.Int (IntInf.fromInt 1))]), Toml.Table [("a", Toml.Int (IntInf.fromInt 1)), ("b", Toml.Int (IntInf.fromInt 2))])`

### <a name="val-applywithlimits"></a>`applyWithLimits`

```sml
val applyWithLimits : TomlConfig.limits -> patch * Toml.value -> Toml.value
```

`applyWithLimits lim (p, doc)` applies `p` enforcing node/copy limits.

### <a name="val-diff"></a>`diff`

```sml
val diff : Toml.value * Toml.value -> patch
```

`diff (beforeDoc, afterDoc)` computes a minimal structural patch such that
`Toml.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`.

### <a name="val-applymergepatch"></a>`applyMergePatch`

```sml
val applyMergePatch : Toml.value * Toml.value -> Toml.value
```

`applyMergePatch (mergePatch, target)` recursively merges `mergePatch`
into `target` (tables merge recursively by key; scalars/arrays replace).

### <a name="val-diffmergepatch"></a>`diffMergePatch`

```sml
val diffMergePatch : Toml.value * Toml.value -> Toml.value
```

`diffMergePatch (beforeDoc, afterDoc)` computes a table-recursive merge
diff from `beforeDoc` to `afterDoc`.

---

<sub>Generated by runedoc from lib/toml/toml\_patch\_sig.sml; do not edit.</sub>
