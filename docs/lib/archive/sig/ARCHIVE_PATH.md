# signature ARCHIVE_PATH

[Archive foundations](../README.md) &rsaquo; Compression and archives &rsaquo; **ARCHIVE_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/archive/archive\_path\_sig.sml](../../../../lib/archive/archive_path_sig.sml) |

## Synopsis

```sml
signature ARCHIVE_PATH
structure ArchivePath :> ARCHIVE_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArchivePath`](../str/ArchivePath.md) | Archive member path normalization, Zip-Slip prevention, and relative symlink/hardlink jail verification. | [lib/archive/archive\_path.sml](../../../../lib/archive/archive_path.sml) |

Archive member path normalization, Zip-Slip prevention, and relative
symlink/hardlink jail verification shared across Rune archive libraries.

## Interface

<pre>
signature ARCHIVE_PATH =
sig
  datatype <a href="#type-path_issue">path_issue</a> =
      <a href="#con-emptypath">EmptyPath</a>
    | <a href="#con-nulbyte">NulByte</a>
    | <a href="#con-absolutepath">AbsolutePath</a>
    | <a href="#con-driveprefix">DrivePrefix</a>
    | <a href="#con-parenttraversal">ParentTraversal</a>
    | <a href="#con-controlcharacter">ControlCharacter</a>
    | <a href="#con-trailingdotorspace">TrailingDotOrSpace</a>
  datatype <a href="#type-path_check">path_check</a> =
      <a href="#con-safepath">SafePath</a> of string
    | <a href="#con-unsafepath">UnsafePath</a> of path_issue
  val <a href="#val-normalizeseparators">normalizeSeparators</a> : string -&gt; string
  val <a href="#val-validatesafepath">validateSafePath</a> : string -&gt; path_check
  val <a href="#val-issaferelativesymlinktarget">isSafeRelativeSymlinkTarget</a> : {<a href="#fld-issaferelativesymlinktarget.entrypath">entryPath</a> : string, <a href="#fld-issaferelativesymlinktarget.linktarget">linkTarget</a> : string} -&gt; bool
  val <a href="#val-splitsegments">splitSegments</a> : string -&gt; string list
  val <a href="#val-collisionkey">collisionKey</a> : string -&gt; string
  val <a href="#val-filespecposition">filespecPosition</a> : string -&gt; int
end
</pre>

### <a name="type-path_issue"></a>`path_issue`

```sml
datatype path_issue =
    EmptyPath
  | NulByte
  | AbsolutePath
  | DrivePrefix
  | ParentTraversal
  | ControlCharacter
  | TrailingDotOrSpace
```

Path-safety violation reasons detected by [`validateSafePath`](#val-validatesafepath).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptypath"></a>`EmptyPath` |  |  |
| <a name="con-nulbyte"></a>`NulByte` |  |  |
| <a name="con-absolutepath"></a>`AbsolutePath` |  |  |
| <a name="con-driveprefix"></a>`DrivePrefix` |  |  |
| <a name="con-parenttraversal"></a>`ParentTraversal` |  |  |
| <a name="con-controlcharacter"></a>`ControlCharacter` |  |  |
| <a name="con-trailingdotorspace"></a>`TrailingDotOrSpace` |  |  |

### <a name="type-path_check"></a>`path_check`

```sml
datatype path_check =
    SafePath of string
  | UnsafePath of path_issue
```

Result of validating and normalizing an archive member path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-safepath"></a>`SafePath` | `string` |  |
| <a name="con-unsafepath"></a>`UnsafePath` | `path_issue` |  |

### <a name="val-normalizeseparators"></a>`normalizeSeparators`

```sml
val normalizeSeparators : string -> string
```

`normalizeSeparators s` converts all MS-DOS `\` separators in `s` to `/`.

**Example** `normalizeSeparators "a\\b\\c.txt" = "a/b/c.txt"`

### <a name="val-validatesafepath"></a>`validateSafePath`

```sml
val validateSafePath : string -> path_check
```

`validateSafePath name` normalizes `\` to `/`, strips `.`, and rejects Zip-Slip, absolute, drive, NUL, control, or trailing-dot/space paths.

**Example** `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal`

### <a name="val-issaferelativesymlinktarget"></a>`isSafeRelativeSymlinkTarget`

```sml
val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool
```

`isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` stays inside the archive root.

**Example** `isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"} andalso not (isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-issaferelativesymlinktarget.entrypath"></a>`entryPath` | `string` |  |
| <a name="fld-issaferelativesymlinktarget.linktarget"></a>`linkTarget` | `string` |  |

### <a name="val-splitsegments"></a>`splitSegments`

```sml
val splitSegments : string -> string list
```

`splitSegments cleanPath` splits a normalized path into non-empty path segments.

**Example** `splitSegments "a/b/c.txt" = ["a", "b", "c.txt"]`

### <a name="val-collisionkey"></a>`collisionKey`

```sml
val collisionKey : string -> string
```

`collisionKey path` returns a normalized, case-folded path key for cross-platform entry collision checks.

**Example** `collisionKey "./Dir\\Sub/File.TXT/" = "dir/sub/file.txt"`

### <a name="val-filespecposition"></a>`filespecPosition`

```sml
val filespecPosition : string -> int
```

`filespecPosition path` returns the 0-based byte offset of the filename after the last `/`, `\`, or `:` (used by ARJ `entry_pos`).

**Example** `filespecPosition "dir/sub/file.txt" = 8 andalso filespecPosition "file.txt" = 0`

---

<sub>Generated by runedoc from lib/archive/archive\_path\_sig.sml; do not edit.</sub>
