# signature OS_PATH

[The Standard ML Basis Library](../README.md) &rsaquo; The operating system &rsaquo; **OS_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | 145 checks of 27 entries |
| Source | [lib/basis/sig\_os\_path.sml](../../../../lib/basis/sig_os_path.sml) |

## Synopsis

```sml
signature OS_PATH
structure OS.Path : OS_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OS.Path`](../str/OS.Path.md) | OS.Path: paths as text, taken apart into arcs and put together, in the syntax of Unix. | [lib/basis/os.sml](../../../../lib/basis/os.sml) |

Paths as text: taking them apart, putting them together, and nothing else.

Every function here works on the string alone. None of them touches the
file system, so a path may name nothing and still be split, joined and
canonicalised.

A path is a volume, a flag saying whether it is absolute, and a list of
arcs -- the pieces between the separators. [`fromString`](#val-fromstring) and [`toString`](#val-tostring)
convert between the string and that triple, and the rest is built on them.
An arc may be empty: `"a/"` has the arcs `["a", ""]`, and that empty arc
is kept, because dropping it would change what the path means to some
systems.

> **Implementation** `OS.Path/host-syntax`. Unix uses `/` with no volume.
> Windows accepts `/` and `\`, writes `\`, and recognizes drive volumes
> such as `C:` and absolute UNC volumes such as `\\server\share`. A drive
> without a root, such as `C:a`, is relative. Canonical Windows paths retain
> native case and bytes, including WTF-8. Volumes compare without ASCII case;
> path components compare exactly so case-sensitive directories stay distinct.

> **Reading** `OS.Path.validVolume/windows-root`. The specification lists
> root-relative Windows paths such as `\a` as absolute, although its
> validVolume paragraph excludes an empty absolute volume. Rune permits
> that volume so these paths can be split and rebuilt. UNC server/share
> volumes extend the drive-volume model. Separator spelling is normalized
> by toString on Windows, so the textual inverse law applies to paths
> already written with backslashes.

## Interface

<pre>
signature OS_PATH =
sig
  exception <a href="#exn-path">Path</a>
  exception <a href="#exn-invalidarc">InvalidArc</a>
  val <a href="#val-parentarc">parentArc</a> : string
  val <a href="#val-currentarc">currentArc</a> : string
  val <a href="#val-fromstring">fromString</a> : string -&gt; {<a href="#fld-fromstring.isabs">isAbs</a> : bool, <a href="#fld-fromstring.vol">vol</a> : string, <a href="#fld-fromstring.arcs">arcs</a> : string list}
  val <a href="#val-tostring">toString</a> : {<a href="#fld-tostring.isabs">isAbs</a> : bool, <a href="#fld-tostring.vol">vol</a> : string, <a href="#fld-tostring.arcs">arcs</a> : string list} -&gt; string
  val <a href="#val-validvolume">validVolume</a> : {<a href="#fld-validvolume.isabs">isAbs</a> : bool, <a href="#fld-validvolume.vol">vol</a> : string} -&gt; bool
  val <a href="#val-getvolume">getVolume</a> : string -&gt; string
  val <a href="#val-getparent">getParent</a> : string -&gt; string
  val <a href="#val-splitdirfile">splitDirFile</a> : string -&gt; {<a href="#fld-splitdirfile.dir">dir</a> : string, <a href="#fld-splitdirfile.file">file</a> : string}
  val <a href="#val-joindirfile">joinDirFile</a> : {<a href="#fld-joindirfile.dir">dir</a> : string, <a href="#fld-joindirfile.file">file</a> : string} -&gt; string
  val <a href="#val-dir">dir</a> : string -&gt; string
  val <a href="#val-file">file</a> : string -&gt; string
  val <a href="#val-splitbaseext">splitBaseExt</a> : string -&gt; {<a href="#fld-splitbaseext.base">base</a> : string, <a href="#fld-splitbaseext.ext">ext</a> : string option}
  val <a href="#val-joinbaseext">joinBaseExt</a> : {<a href="#fld-joinbaseext.base">base</a> : string, <a href="#fld-joinbaseext.ext">ext</a> : string option} -&gt; string
  val <a href="#val-base">base</a> : string -&gt; string
  val <a href="#val-ext">ext</a> : string -&gt; string option
  val <a href="#val-mkcanonical">mkCanonical</a> : string -&gt; string
  val <a href="#val-iscanonical">isCanonical</a> : string -&gt; bool
  val <a href="#val-mkabsolute">mkAbsolute</a> : {<a href="#fld-mkabsolute.path">path</a> : string, <a href="#fld-mkabsolute.relativeto">relativeTo</a> : string} -&gt; string
  val <a href="#val-mkrelative">mkRelative</a> : {<a href="#fld-mkrelative.path">path</a> : string, <a href="#fld-mkrelative.relativeto">relativeTo</a> : string} -&gt; string
  val <a href="#val-isabsolute">isAbsolute</a> : string -&gt; bool
  val <a href="#val-isrelative">isRelative</a> : string -&gt; bool
  val <a href="#val-isroot">isRoot</a> : string -&gt; bool
  val <a href="#val-concat">concat</a> : string * string -&gt; string
  val <a href="#val-fromunixpath">fromUnixPath</a> : string -&gt; string
  val <a href="#val-tounixpath">toUnixPath</a> : string -&gt; string
end
</pre>

### <a name="exn-path"></a>`Path`

```sml
exception Path
```

Raised when a path cannot be built: an argument is not of the shape the operation needs.

[`mkAbsolute`](#val-mkabsolute) and [`mkRelative`](#val-mkrelative) raise it when `relativeTo` is not
absolute, and [`mkRelative`](#val-mkrelative) when `path` is absolute and `relativeTo` is
not.

**Example** `(mkAbsolute {path = "a", relativeTo = "b"} handle Path => "Path") = "Path"`

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `raise-handle` (raises) &middot; `is-not-InvalidArc`

</details>

### <a name="exn-invalidarc"></a>`InvalidArc`

```sml
exception InvalidArc
```

Raised when an arc holds something no arc may hold.

> **Implementation** `OS.Path.InvalidArc/what-is-invalid`. On Unix an arc is
> invalid exactly when it contains a `/`. Windows also rejects `\` and
> arcs starting with a drive volume, such as `C:x`.

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `raise-handle` (raises) &middot; `is-not-Path`

</details>

### <a name="val-parentarc"></a>`parentArc`

```sml
val parentArc : string
```

The arc that names the directory above: `".."`.

**Example** `parentArc = ".."`

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `unix`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-currentarc"></a>`currentArc`

```sml
val currentArc : string
```

The arc that names the directory itself: `"."`.

**Example** `currentArc = "."`

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `unix`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : string -> {isAbs : bool, vol : string, arcs : string list}
```

`fromString p` is `p` taken apart into whether it is absolute, its volume, and its arcs.

> **Reading** `OS.Path.fromString/empty-arcs`. The arcs are the pieces
> between the separators, empty ones included: `"/"` gives `[""]`, `"//"`
> gives `["", ""]`, `"a/"` gives `["a", ""]`, and `""` gives no arcs at
> all.

**Example** `fromString "/a/b" = {isAbs = true, vol = "", arcs = ["a", "b"]}`

**Example** `fromString "a//b" = {isAbs = false, vol = "", arcs = ["a", "", "b"]}`

**Example** `fromString "" = {isAbs = false, vol = "", arcs = []}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstring.isabs"></a>`isAbs` | `bool` |  |
| <a name="fld-fromstring.vol"></a>`vol` | `string` |  |
| <a name="fld-fromstring.arcs"></a>`arcs` | `string list` |  |

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; toString {isAbs = false, vol = "", arcs = \[""\]} returns "" instead of raising Path, and fromString "" has no arcs

</details>

<details><summary>Tests (6)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `two-arcs` &middot; `backslash-is-not-a-separator` &middot; `special-arcs` &middot; `inverts-toString-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-tostring"></a>`toString`

```sml
val toString : {isAbs : bool, vol : string, arcs : string list} -> string
```

`toString {isAbs, vol, arcs}` is the path those three make.

**Raises** [`Path`](#exn-path) if `vol` is no valid volume for `isAbs`; [`InvalidArc`](#exn-invalidarc) if
an arc is not a valid arc.

> **Reading** `OS.Path.toString/inverts-fromString`. "`fromString o toString` is the identity" holds except for the absolute path with no
> arcs, which no string produces; where it cannot hold, the exception
> [`Path`](#exn-path) counts as holding too.

**Example** `toString {isAbs = false, vol = "", arcs = ["a", "b"]} = "a/b"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tostring.isabs"></a>`isAbs` | `bool` |  |
| <a name="fld-tostring.vol"></a>`vol` | `string` |  |
| <a name="fld-tostring.arcs"></a>`arcs` | `string list` |  |

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; toString {isAbs = false, vol = "", arcs = \[""\]} returns "" instead of raising Path ("if isAbs is false and arcs has an initial empty arc")

</details>

<details><summary>Tests (16)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `empty` &middot; `absolute` &middot; `special-arcs` &middot; `non-initial-empty-arcs` &middot; `invalid-volume-Path` (raises) &middot; `invalid-volume-relative-Path` (raises) &middot; `relative-initial-empty-arc-Path` (raises) &middot; `relative-only-empty-arc-Path` (raises) &middot; `separator-in-arc-InvalidArc` (raises) &middot; `separator-arc-InvalidArc` (raises) &middot; `relative-is-relative` &middot; `inverts-fromString-random` &middot; `relative-is-relative-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-invalid-arc-*` (raises)

</details>

### <a name="val-validvolume"></a>`validVolume`

```sml
val validVolume : {isAbs : bool, vol : string} -> bool
```

`validVolume {isAbs, vol}` is `true` when `vol` is a volume a path of that kind may have.

On Unix the only volume is the empty one. Windows also accepts ASCII
drive letters followed by `:`, and UNC server/share volumes for
absolute paths. An empty volume permits a current-drive rooted path.

**Example** `validVolume {isAbs = true, vol = ""} = true`

**Example** `validVolume {isAbs = true, vol = "C:"} = false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validvolume.isabs"></a>`isAbs` | `bool` |  |
| <a name="fld-validvolume.vol"></a>`vol` | `string` |  |

<details><summary>Tests (8)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `empty-absolute` &middot; `empty-relative` &middot; `drive-absolute` &middot; `drive-relative` &middot; `separator`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-invalid-*` &middot; `windows-UNC-relative`

</details>

### <a name="val-getvolume"></a>`getVolume`

```sml
val getVolume : string -> string
```

`getVolume p` is the volume of `p`, the empty string on Unix.

**Example** `getVolume "/a/b" = ""`

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-getparent"></a>`getParent`

```sml
val getParent : string -> string
```

`getParent p` is the path of the directory that holds what `p` names.

It is `p` itself exactly when `p` is a root.

> **Reading** `OS.Path.getParent/trailing-separator`. For a path that ends in
> a separator the parent arc is appended after it: `"a/"` gives `"a/.."`
> and `"a///"` gives `"a///.."`.

**Example** `getParent "a/b" = "a"`

**Example** `getParent "a" = "."`

**Example** `getParent "/" = "/"`

**Example** `getParent "." = ".."`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; the random canonical paths come from mkCanonical, which raises Fail on "./" and "a/../"
- **Poly/ML** &mdash; getParent "a/." is "a", not "a/.." ("If the last arc is the current arc, then it is replaced with the parent arc")

</details>

<details><summary>Tests (5)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `*` &middot; `only-a-root-is-its-own-parent` &middot; `keeps-canonical-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-splitdirfile"></a>`splitDirFile`

```sml
val splitDirFile : string -> {dir : string, file : string}
```

`splitDirFile p` is `p` split into everything but its last arc, and that last arc.

**Example** `splitDirFile "a/b/c" = {dir = "a/b", file = "c"}`

**Example** `splitDirFile "a/b/" = {dir = "a/b", file = ""}`

**Law** `joinDirFile (splitDirFile p) = p` for `p <> ""` when `let val arcs = #arcs (fromString p) in List.all (fn a => a <> "") (List.take (arcs, length arcs - 1)) end`, and it is run for `p` from `BasisDataArb.path`: an
empty arc before the last, as in `"a//b"`, is lost (for every `p : string`)

**Counterexample** `joinDirFile (splitDirFile "//") = "//"`, for an empty arc
before the last is lost.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitdirfile.dir"></a>`dir` | `string` |  |
| <a name="fld-splitdirfile.file"></a>`file` | `string` |  |

<details><summary>Tests (5)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `last-arc` &middot; `parent-arc` &middot; `file-is-last-arc-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-joindirfile"></a>`joinDirFile`

```sml
val joinDirFile : {dir : string, file : string} -> string
```

`joinDirFile {dir, file}` is the path of `file` inside `dir`.

**Raises** [`InvalidArc`](#exn-invalidarc) if `file` is not a valid arc.

> **Reading** `OS.Path.joinDirFile/undoes-splitDirFile`. It undoes
> [`splitDirFile`](#val-splitdirfile) on every path of the specification's table except the
> empty one.

**Example** `joinDirFile {dir = "a", file = "b"} = "a/b"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-joindirfile.dir"></a>`dir` | `string` |  |
| <a name="fld-joindirfile.file"></a>`file` | `string` |  |

<details><summary>Tests (8)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `relative` &middot; `absolute` &middot; `parent-arc` &middot; `path-as-file-InvalidArc` (raises) &middot; `root-as-file-InvalidArc` (raises)

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-volume-file` (raises)

</details>

### <a name="val-dir"></a>`dir`

```sml
val dir : string -> string
```

`dir p` is the [`dir`](#val-dir) part of `splitDirFile p`.

**Law** `dir p = #dir (splitDirFile p)`, and it is run for `p` from
`BasisDataArb.path` (for every `p : string`)

**Example** `dir "a/b/c" = "a/b"`

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `is-splitDirFile-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-file"></a>`file`

```sml
val file : string -> string
```

`file p` is the [`file`](#val-file) part of `splitDirFile p`: the last arc of `p`.

**Example** `file "a/b/c" = "c"`

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `is-splitDirFile-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-splitbaseext"></a>`splitBaseExt`

```sml
val splitBaseExt : string -> {base : string, ext : string option}
```

`splitBaseExt p` is `p` split into what comes before the extension and the extension.

The extension is the text after the right-most `.` of the last arc, when
that `.` is not the first character of the arc and something follows it;
otherwise there is none.

> **Reading** `OS.Path.splitBaseExt/base-keeps-empty-arcs`. The base is
> everything to the left of the extension, empty arcs and all: `"a//c.x"`
> has the base `"a//c"`.

**Example** `splitBaseExt "a.tar.gz" = {base = "a.tar", ext = SOME "gz"}`

**Example** `splitBaseExt ".profile" = {base = ".profile", ext = NONE}`

**Law** `joinBaseExt (splitBaseExt p) = p`, and it is run for `p` from
`BasisDataArb.path` (for every `p : string`)

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitbaseext.base"></a>`base` | `string` |  |
| <a name="fld-splitbaseext.ext"></a>`ext` | `string option` |  |

<details><summary>Other implementations (1)</summary>

- **MLton, SML/NJ, MLKit** &mdash; the base that splitBaseExt returns leaves out empty arcs: splitBaseExt "a//c.d" is {base = "a/c", ext = SOME "d"}, not "a//c" ("everything to the left of the extension except the final "."")

</details>

<details><summary>Tests (11)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `only-the-last-arc` &middot; `dot-in-directory` &middot; `initial-dot-of-last-arc` &middot; `second-dot-of-last-arc` &middot; `parent-arc` &middot; `trailing-separator` &middot; `empty-arc` &middot; `root-empty-arc` &middot; `never-SOME-empty-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-joinbaseext"></a>`joinBaseExt`

```sml
val joinBaseExt : {base : string, ext : string option} -> string
```

`joinBaseExt {base, ext}` is `base` with `ext` appended after a `.`, or `base` alone when `ext` is `NONE`.

**Example** `joinBaseExt {base = "a", ext = SOME ""} = "a"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-joinbaseext.base"></a>`base` | `string` |  |
| <a name="fld-joinbaseext.ext"></a>`ext` | `string option` |  |

<details><summary>Other implementations (1)</summary>

- **MLton, SML/NJ, MLKit** &mdash; joinBaseExt o splitBaseExt is not the identity on a path with an empty arc, which splitBaseExt drops from the base ("a//c.d" gives base "a/c")

</details>

<details><summary>Tests (8)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `SOME` &middot; `NONE` &middot; `SOME-empty-is-NONE` &middot; `path-base` &middot; `not-a-right-inverse` &middot; `inverts-splitBaseExt-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-base"></a>`base`

```sml
val base : string -> string
```

`base p` is the [`base`](#val-base) part of `splitBaseExt p`.

**Example** `base "a.tar.gz" = "a.tar"`

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `is-splitBaseExt-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-ext"></a>`ext`

```sml
val ext : string -> string option
```

`ext p` is the [`ext`](#val-ext) part of `splitBaseExt p`.

**Example** `ext "a.b/c" = NONE`, for the extension is that of the last
arc.

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `is-splitBaseExt-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows`

</details>

### <a name="val-mkcanonical"></a>`mkCanonical`

```sml
val mkCanonical : string -> string
```

`mkCanonical p` is `p` with the current arcs dropped, the parent arcs cancelled where they can be, and the separators made single.

> **Implementation** `OS.Path.mkCanonical/windows-native-case`. Rune preserves
> Windows path case instead of following the specification's lowercase-only
> system note. NTFS directories and WSL shares can be case sensitive;
> lowercasing can produce a different object or a nonexistent path. Use
> [`OS.FileSys.fileId`](../sig/OS_FILE_SYS.md#val-fileid) to compare filesystem identities across aliases.

> **Reading** `OS.Path.mkCanonical/root-current-arc`. `"/."` becomes `"/"`,
> because "redundant current arcs are removed", although the
> specification's list of canonical paths has `"/."` among them; every
> host agrees on `"/"`.

**Example** `mkCanonical "a/./b/../c//" = "a/c"`

**Example** `mkCanonical "" = "."`

**Example** `mkCanonical "../a" = "../a"`

**Example** `mkCanonical "/.." = "/"`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; mkCanonical raises Fail on a relative path that reduces to no arc but ends with an empty one ("./", ".//", "a/../") instead of returning "."
- **SML/NJ** &mdash; mkCanonical raises Fail on the random paths that reduce to no arc but end with an empty one ("./", "a/../")

</details>

<details><summary>Tests (8)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*` &middot; `equality-of-paths` &middot; `is-canonical-random` &middot; `never-empty-random` &middot; `keeps-isAbsolute-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-lowercase` &middot; `windows-WTF8`

</details>

### <a name="val-iscanonical"></a>`isCanonical`

```sml
val isCanonical : string -> bool
```

`isCanonical p` is `true` when `p` is what [`mkCanonical`](#val-mkcanonical) would give.

> **Implementation** `OS.Path.isCanonical/windows-native-case`. Native-case
> Windows paths are canonical under Rune's case-preserving model.

**Law** `isCanonical p = (mkCanonical p = p)`, and it is run for `p` from
`BasisDataArb.path` (for every `p : string`)

**Example** `isCanonical "a/../b" = false`

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; mkCanonical raises Fail on the random paths that reduce to no arc but end with an empty one ("./", "a/../")

</details>

<details><summary>Tests (6)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `example-*` &middot; `example-root-current-arc` &middot; `not-*` &middot; `is-mkCanonical-equality-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-case`

</details>

### <a name="val-mkabsolute"></a>`mkAbsolute`

```sml
val mkAbsolute : {path : string, relativeTo : string} -> string
```

`mkAbsolute {path, relativeTo}` is `path` read as lying under `relativeTo`, canonicalised.

`path` is given back unchanged when it is already absolute.

**Raises** [`Path`](#exn-path) if `relativeTo` is not absolute -- also when `path`
already is.

**Example** `mkAbsolute {path = "../b", relativeTo = "/a/c"} = "/a/b"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mkabsolute.path"></a>`path` | `string` |  |
| <a name="fld-mkabsolute.relativeto"></a>`relativeTo` | `string` |  |

<details><summary>Other implementations (1)</summary>

- **SML/NJ** &mdash; the random canonical paths come from mkCanonical, which raises Fail on "./" and "a/../"

</details>

<details><summary>Tests (7)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*` &middot; `relativeTo-relative-Path` (raises) &middot; `relativeTo-empty-Path` (raises) &middot; `keeps-canonical-random` &middot; `inverts-mkRelative-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows` &middot; `windows-different-drive` (raises)

</details>

### <a name="val-mkrelative"></a>`mkRelative`

```sml
val mkRelative : {path : string, relativeTo : string} -> string
```

`mkRelative {path, relativeTo}` is `path` written as a path from `relativeTo`.

**Raises** [`Path`](#exn-path) if `relativeTo` is not absolute -- also when `path` is
already relative.

> **Reading** `OS.Path.mkRelative/what-is-kept`. `relativeTo` is
> canonicalised first, while the arcs of `path` are kept as written, a
> trailing empty arc included: `"/a/b/"` relative to `"/a/c"` is
> `"../b/"`. A root alone has no arcs to keep. Where the first arc kept is
> an empty one, `"."` goes before it, for a path that begins with an empty
> arc is not relative: `"//a"` relative to `"/"` is `".//a"`.

**Example** `mkRelative {path = "/a/b/c", relativeTo = "/a/d"} = "../b/c"`

**Law** `mkAbsolute {path = mkRelative {path = p, relativeTo = q}, relativeTo = q} = p` for `isCanonical p andalso isAbsolute p andalso isCanonical q andalso isAbsolute q`, and it is run for `p` from
`BasisDataArb.canonicalAbsolutePath` and `q` from
`BasisDataArb.canonicalAbsolutePath`; a path that is not canonical comes
back canonical (for every `p : string`, `q : string`)

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mkrelative.path"></a>`path` | `string` |  |
| <a name="fld-mkrelative.relativeto"></a>`relativeTo` | `string` |  |

<details><summary>Other implementations (1)</summary>

- **MLton, Poly/ML** &mdash; mkRelative raises Path where the first arc that is left is empty ("/a//foo" relative to "/a")

</details>

<details><summary>Tests (14)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `row-*` &middot; `relative-unchanged` &middot; `equal` &middot; `equal-to-canonical` &middot; `below` &middot; `above` &middot; `an-empty-arc-first` &middot; `relativeTo-relative-Path` (raises) &middot; `relativeTo-empty-Path` (raises) &middot; `keeps-canonical-random` &middot; `is-relative-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-case` &middot; `windows-UNC-separator-case` &middot; `windows-different-drive` (raises)

</details>

### <a name="val-isabsolute"></a>`isAbsolute`

```sml
val isAbsolute : string -> bool
```

`isAbsolute p` is `true` when `p` starts from a root.

**Example** `isAbsolute "/a" = true`

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*` &middot; `not-isRelative-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-isrelative"></a>`isRelative`

```sml
val isRelative : string -> bool
```

`isRelative p` is `true` when `p` does not start from a root.

**Law** `isRelative p = not (isAbsolute p)`, and it is run for `p` from
`BasisDataArb.path` (for every `p : string`)

**Example** `isRelative "a/b" = true`

<details><summary>Tests (2)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*`

</details>

### <a name="val-isroot"></a>`isRoot`

```sml
val isRoot : string -> bool
```

`isRoot p` is `true` when `p` is a canonical absolute path with no arcs below the root.

> **Implementation** `OS.Path.isRoot/windows-native-case`. A native drive root
> is canonical with either letter case, consistently with [`mkCanonical`](#val-mkcanonical).

> **Reading** `OS.Path.isRoot/double-separator`. `"/"` is a root and `"//"`
> is not: the second has an empty arc under the root.

**Example** `isRoot "/" = true`

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-*` &middot; `windows-uppercase`

</details>

### <a name="val-concat"></a>`concat`

```sml
val concat : string * string -> string
```

`concat (p, q)` is `q` read as lying under `p`.

**Raises** [`Path`](#exn-path) if `q` is absolute, or has a nonempty volume different
from that of `p`. Windows drive and UNC volumes compare without ASCII
letter case.

> **Reading** `OS.Path.concat/keeps-the-parent-arc`. The arcs of `q` are
> appended to those of `p` without cancelling: a `p` that ends in the
> parent arc keeps it. A trailing empty arc of `p` is absorbed by the
> join.

**Example** `concat ("a/", "b") = "a/b"`

<details><summary>Other implementations (1)</summary>

- **MLKit** &mdash; concat (p, "") adds an empty arc to p: concat ("a", "") is "a/", not "a" ("the path consisting of path followed by t", the empty path having no arcs)

</details>

<details><summary>Tests (7)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*` &middot; `absolute-second-Path` (raises) &middot; `root-second-Path` (raises) &middot; `arcs-random`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows-matching-drive` &middot; `windows-different-drive` (raises) &middot; `windows-absolute` (raises)

</details>

### <a name="val-fromunixpath"></a>`fromUnixPath`

```sml
val fromUnixPath : string -> string
```

`fromUnixPath p` is the path that `p` names on this system, `p` itself on Unix.

**Raises** [`InvalidArc`](#exn-invalidarc) if an arc of `p` cannot be one here.

**Example** `fromUnixPath "a/b" = "a/b"`

<details><summary>Other implementations (2)</summary>

- **SML/NJ** &mdash; fromUnixPath "" is "/" instead of "" (on a Unix system the path syntax of the host is that of Unix)
- **Poly/ML** &mdash; fromUnixPath of an absolute path doubles the root: "/a/../b/" gives "//a/../b/" (on a Unix system the path syntax of the host is that of Unix)

</details>

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows` &middot; `windows-backslash` (raises)

</details>

### <a name="val-tounixpath"></a>`toUnixPath`

```sml
val toUnixPath : string -> string
```

`toUnixPath p` is `p` written in Unix syntax, `p` itself on Unix.

**Raises** [`Path`](#exn-path) if `p` has a volume that Unix syntax cannot write.

**Example** `toUnixPath "/a/b" = "/a/b"`

<details><summary>Other implementations (1)</summary>

- **Poly/ML** &mdash; toUnixPath "/" is "" instead of "/"

</details>

<details><summary>Tests (3)</summary>

For `OS.Path`, in [tests/basis/os.path.sml](../../../../tests/basis/os.path.sml): `*`

For `OS.Path`, in [tests/basis/os.path\_windows.sml](../../../../tests/basis/os.path_windows.sml): `windows` &middot; `windows-volume` (raises)

</details>

## See also

[`OS_FILE_SYS`](../sig/OS_FILE_SYS.md), [`OS`](../sig/OS.md), [`SUBSTRING`](../sig/SUBSTRING.md)

---

<sub>Generated by runedoc from lib/basis/sig\_os\_path.sml; do not edit.</sub>
