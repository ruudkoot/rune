# signature YAML_PATCH

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_PATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_patch\_sig.sml](../../../../lib/yaml/yaml_patch_sig.sml) |

## Synopsis

```sml
signature YAML_PATCH
structure YamlPatch :> YAML_PATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlPatch`](../str/YamlPatch.md) |  | [lib/yaml/yaml\_patch.sml](../../../../lib/yaml/yaml_patch.sml) |

Structural patch and minimal diff (RFC 6902 and RFC 7396 semantics) over
[`Yaml.value`](../sig/YAML.md#type-value) and [`YamlPath.path`](../sig/YAML_PATH.md#type-path).

## Contents

[RFC 7396-style YAML Merge Patch](#rfc-7396-style-yaml-merge-patch)

## Interface

<pre>
signature YAML_PATCH =
sig
  datatype <a href="#type-operation">operation</a> =
      <a href="#con-add">Add</a> of {<a href="#fld-add.path">path</a> : YamlPath.path, <a href="#fld-add.value">value</a> : Yaml.value}
    | <a href="#con-remove">Remove</a> of {<a href="#fld-remove.path">path</a> : YamlPath.path}
    | <a href="#con-replace">Replace</a> of {<a href="#fld-replace.path">path</a> : YamlPath.path, <a href="#fld-replace.value">value</a> : Yaml.value}
    | <a href="#con-move">Move</a> of {<a href="#fld-move.from">from</a> : YamlPath.path, <a href="#fld-move.path">path</a> : YamlPath.path}
    | <a href="#con-copy">Copy</a> of {<a href="#fld-copy.from">from</a> : YamlPath.path, <a href="#fld-copy.path">path</a> : YamlPath.path}
    | <a href="#con-test">Test</a> of {<a href="#fld-test.path">path</a> : YamlPath.path, <a href="#fld-test.value">value</a> : Yaml.value}
  type <a href="#type-patch">patch</a> = operation list
  val <a href="#val-apply">apply</a> : patch * Yaml.value -&gt; Yaml.value
  val <a href="#val-applywithlimits">applyWithLimits</a> : YamlConfig.limits -&gt; patch * Yaml.value -&gt; Yaml.value
  val <a href="#val-diff">diff</a> : Yaml.value * Yaml.value -&gt; patch
  val <a href="#val-applymergepatch">applyMergePatch</a> : Yaml.value * Yaml.value -&gt; Yaml.value
  val <a href="#val-diffmergepatch">diffMergePatch</a> : Yaml.value * Yaml.value -&gt; Yaml.value
end
</pre>

### <a name="type-operation"></a>`operation`

```sml
datatype operation =
    Add of {path : YamlPath.path, value : Yaml.value}
  | Remove of {path : YamlPath.path}
  | Replace of {path : YamlPath.path, value : Yaml.value}
  | Move of {from : YamlPath.path, path : YamlPath.path}
  | Copy of {from : YamlPath.path, path : YamlPath.path}
  | Test of {path : YamlPath.path, value : Yaml.value}
```

A single structural patch operation targeting a concrete [`YamlPath.path`](../sig/YAML_PATH.md#type-path).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-add"></a>`Add` | `{path : YamlPath.path, value : Yaml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.path"></a>`path` | `YamlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.value"></a>`value` | `Yaml.value` |  |
| <a name="con-remove"></a>`Remove` | `{path : YamlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remove.path"></a>`path` | `YamlPath.path` |  |
| <a name="con-replace"></a>`Replace` | `{path : YamlPath.path, value : Yaml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.path"></a>`path` | `YamlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.value"></a>`value` | `Yaml.value` |  |
| <a name="con-move"></a>`Move` | `{from : YamlPath.path, path : YamlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.from"></a>`from` | `YamlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.path"></a>`path` | `YamlPath.path` |  |
| <a name="con-copy"></a>`Copy` | `{from : YamlPath.path, path : YamlPath.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.from"></a>`from` | `YamlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.path"></a>`path` | `YamlPath.path` |  |
| <a name="con-test"></a>`Test` | `{path : YamlPath.path, value : Yaml.value}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.path"></a>`path` | `YamlPath.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.value"></a>`value` | `Yaml.value` |  |

### <a name="type-patch"></a>`patch`

```sml
type patch = operation list
```

An ordered structural YAML patch.

### <a name="val-apply"></a>`apply`

```sml
val apply : patch * Yaml.value -> Yaml.value
```

`apply (p, doc)` atomically applies patch `p` to `doc`.

**Raises** [`YamlPos.YamlError`](../sig/YAML_POS.md#exn-yamlerror) (`Patch`, `Path`, or `Limit`) on error.

**Example** `Yaml.equal (YamlPatch.apply ([YamlPatch.Add {path = YamlPath.parseDot ".b", value = Yaml.Int (IntInf.fromInt 2)}], Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1))]), Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1)), (Yaml.String "b", Yaml.Int (IntInf.fromInt 2))])`

### <a name="val-applywithlimits"></a>`applyWithLimits`

```sml
val applyWithLimits : YamlConfig.limits -> patch * Yaml.value -> Yaml.value
```

`applyWithLimits lim (p, doc)` applies `p` enforcing node/copy limits.

### <a name="val-diff"></a>`diff`

```sml
val diff : Yaml.value * Yaml.value -> patch
```

`diff (beforeDoc, afterDoc)` computes a minimal structural patch such that
`Yaml.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`.

## RFC 7396-style YAML Merge Patch

### <a name="val-applymergepatch"></a>`applyMergePatch`

```sml
val applyMergePatch : Yaml.value * Yaml.value -> Yaml.value
```

`applyMergePatch (mergePatch, target)` applies a merge patch to `target`.

### <a name="val-diffmergepatch"></a>`diffMergePatch`

```sml
val diffMergePatch : Yaml.value * Yaml.value -> Yaml.value
```

`diffMergePatch (beforeDoc, afterDoc)` computes a merge patch transforming
`beforeDoc` into `afterDoc`.

---

<sub>Generated by runedoc from lib/yaml/yaml\_patch\_sig.sml; do not edit.</sub>
