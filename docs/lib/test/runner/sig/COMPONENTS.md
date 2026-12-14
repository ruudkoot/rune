# signature COMPONENTS

[Running tests](../README.md) &rsaquo; Running tests &rsaquo; **COMPONENTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/test/runner/components\_sig.sml](../../../../../lib/test/runner/components_sig.sml) |

## Synopsis

```sml
signature COMPONENTS
structure Components :> COMPONENTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Components`](../str/Components.md) | The components of a tree: the map of its paths, the tests' tags, and a library's users from the plans of the build files. | [lib/test/runner/components.sml](../../../../../lib/test/runner/components.sml) |

The components of a tree and the tests of each
(docs/plans/testing/testing-time.md, D2 and M3; docs/testing.md,
Components): a map from the tree's paths, by glob, to the component
that owns each, and the tests' tags `component:NAME`, by which a change
selects the tests of what it touched.

A map is a file of lines, each a glob, a tab and a component; a line
that begins with \# and an empty line say nothing. In a glob `*` matches
any characters, / among them, and `?` one; a glob without either names
one path. A path's component is that of the line whose glob matches it
with the longest part before its first wildcard, so that `lib/json/*`
outweighs `lib/*` and `docs/testing.md` outweighs `docs/*`. Two such
lines of one length are a mistake, as is a tracked path that no line
matches and a line that matches no tracked path.

A path's users are the components whose build files reach it, as the
plans of those build files say (`rune --plan`, docs/build.md, The
plan): a plan lists it as a unit's source or a build file it reads, or
lists the library it lies in, a directory under lib with a
library.build.

## Interface

<pre>
signature COMPONENTS =
sig
  type <a href="#type-map">map</a>
  val <a href="#val-parse">parse</a> : string -&gt; map
  val <a href="#val-read">read</a> : string -&gt; map
  val <a href="#val-names">names</a> : map -&gt; string list
  val <a href="#val-owners">owners</a> : map * string -&gt; string list
  val <a href="#val-check">check</a> : map * string list -&gt; {<a href="#fld-check.unmapped">unmapped</a> : string list, <a href="#fld-check.ambiguous">ambiguous</a> : (string * string list) list, <a href="#fld-check.unused">unused</a> : string list}
  val <a href="#val-oftags">ofTags</a> : string list -&gt; string list
  val <a href="#val-tag">tag</a> : string list -&gt; 'a Test.tree -&gt; 'a Test.tree
  val <a href="#val-library">library</a> : string -&gt; string option
  val <a href="#val-plans">plans</a> : unit -&gt; (string * string) list
  val <a href="#val-users">users</a> : map * (string * string) list -&gt; string -&gt; string list
  val <a href="#val-touched">touched</a> : {<a href="#fld-touched.map">map</a> : map, <a href="#fld-touched.changed">changed</a> : string list, <a href="#fld-touched.users">users</a> : string -&gt; string list}
                -&gt; {components : string list, unmapped : string list}
end
</pre>

### <a name="type-map"></a>`map`

```sml
type map
```

A map of paths to components.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> map
```

`parse text` is the map of the lines of `text`.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) with the line's number when a line is not a glob, a
tab and a component.

**Example** `names (parse "lib/json/*\tjson\n# prose\ndocs/*\tdoc\n") = ["doc", "json"]`

### <a name="val-read"></a>`read`

```sml
val read : string -> map
```

`read file` is the map in `file`.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) when `file` cannot be read or a line is not a glob, a
tab and a component.

### <a name="val-names"></a>`names`

```sml
val names : map -> string list
```

`names m` is every component `m` names, each once, sorted.

### <a name="val-owners"></a>`owners`

```sml
val owners : map * string -> string list
```

`owners (m, path)` is the component of `path` in `m`, or none, or
two or more.

None when no line of `m` matches it, and two or more when the lines
that match it with the longest part before a wildcard are two or more.

**Example** `owners (parse "lib/*\tlib\nlib/json/*\tjson\n", "lib/json/json.sml") = ["json"]`

**Example** `owners (parse "lib/*\tlib\n", "docs/testing.md") = []`

### <a name="val-check"></a>`check`

```sml
val check : map * string list -> {unmapped : string list, ambiguous : (string * string list) list, unused : string list}
```

`check (m, paths)` is what is wrong with `m` for the tracked paths
`paths`.

That is the paths no line matches, those that two lines match with
parts before a wildcard of one length (and their globs), and the globs
of the lines that match none of them.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-check.unmapped"></a>`unmapped` | `string list` |  |
| <a name="fld-check.ambiguous"></a>`ambiguous` | `(string * string list) list` |  |
| <a name="fld-check.unused"></a>`unused` | `string list` |  |

### <a name="val-oftags"></a>`ofTags`

```sml
val ofTags : string list -> string list
```

`ofTags tags` is the components the tags `tags` name, `component:NAME`
each, each once in the order of its first tag.

**Example** `ofTags ["check", "component:rhc", "component:lang", "component:rhc"] = ["rhc", "lang"]`

### <a name="val-tag"></a>`tag`

```sml
val tag : string list -> 'a Test.tree -> 'a Test.tree
```

`tag names tree` is `tree` with a tag `component:NAME` for each of
`names`: the components its tests test.

### <a name="val-library"></a>`library`

```sml
val library : string -> string option
```

`library path` is the library `path` lies in, the deepest directory
above it under lib with a library.build in the file system, or `NONE`
when there is none.

### <a name="val-plans"></a>`plans`

```sml
val plans : unit -> (string * string) list
```

`plans ()` is what the plan of each build file git tracks outside
tests reaches, as pairs of the build file and a path.

That is the directories of its libraries, the sources of its units
and the build files it reads. It runs `bin/rune --plan` on each,
several at once; a build file that cannot be planned reaches nothing.

**Raises** [`Fail`](../../../basis/sig/GENERAL.md#exn-fail) when git or bin/rune cannot be run.

### <a name="val-users"></a>`users`

```sml
val users : map * (string * string) list -> string -> string list
```

`users (m, plans) path` is the components of the build files whose
plans reach `path`, each once: those a change to `path` can break.

A plan in `plans` reaches `path` when it lists it, or the library it
lies in ([`library`](#val-library)). Applied to `(m, plans)` alone it indexes the plans
once for many paths.

**Example** `users (parse "rune.build\tcompiler\nsrc/isa/*\tisa\n", [("rune.build", "src/isa/isa.sml")]) "src/isa/isa.sml" = ["compiler"]`

### <a name="val-touched"></a>`touched`

```sml
val touched : {map : map, changed : string list, users : string -> string list}
              -> {components : string list, unmapped : string list}
```

`touched {map, changed, users}` is the components a change of the
paths `changed` touched, and the paths `map` cannot place.

The components are those of the paths, and those `users` gives for
each path (those of the build files that reach it).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-touched.map"></a>`map` | `map` |  |
| <a name="fld-touched.changed"></a>`changed` | `string list` |  |
| <a name="fld-touched.users"></a>`users` | `string -> string list` |  |

---

<sub>Generated by runedoc from lib/test/runner/components\_sig.sml; do not edit.</sub>
