# signature CL_PATHNAME

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_PATHNAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_pathname\_sig.sml](../../../../../lib/language/lisp/runtime/cl_pathname_sig.sml) |

## Synopsis

```sml
signature CL_PATHNAME
structure ClPathname :> CL_PATHNAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClPathname`](../str/ClPathname.md) | Structured Common Lisp physical/logical pathnames and POSIX filesystem operations (docs/plans/language/lisp.md, M7, M21; CLHS Chapters 19 &amp; 20). | [lib/language/lisp/runtime/cl\_pathname.sml](../../../../../lib/language/lisp/runtime/cl_pathname.sml) |

Structured Common Lisp physical and logical pathnames, wildcards, and
core POSIX filesystem primitives (docs/plans/language/lisp.md, M7, M21).

## Contents

[Types](#types) &middot;
[Defaults and case conversion](#defaults-and-case-conversion) &middot;
[Construction and parsing](#construction-and-parsing) &middot;
[Component accessors and namestring formatting](#component-accessors-and-namestring-formatting) &middot;
[Merging, wildcards, and translation](#merging-wildcards-and-translation) &middot;
[Logical pathnames](#logical-pathnames) &middot;
[Filesystem operations](#filesystem-operations)

## Interface

<pre>
signature CL_PATHNAME =
sig
  datatype <a href="#type-path_case">path_case</a> = <a href="#con-caselocal">CaseLocal</a> | <a href="#con-casecommon">CaseCommon</a>
  datatype <a href="#type-wild_field">wild_field</a> =
      <a href="#con-wildany">WildAny</a>
    | <a href="#con-wildhost">WildHost</a>
    | <a href="#con-wilddevice">WildDevice</a>
    | <a href="#con-wilddirectory">WildDirectory</a>
    | <a href="#con-wildname">WildName</a>
    | <a href="#con-wildtype">WildType</a>
    | <a href="#con-wildversion">WildVersion</a>
  val <a href="#val-defaultpathnamedefaults">defaultPathnameDefaults</a> : unit -&gt; ClVal.cl_pathname
  val <a href="#val-setdefaultpathnamedefaults">setDefaultPathnameDefaults</a> : ClVal.cl_pathname -&gt; unit
  val <a href="#val-makepathname">makePathname</a> : {
    <a href="#fld-makepathname.host">host</a> : string option,
    <a href="#fld-makepathname.device">device</a> : string option,
    <a href="#fld-makepathname.directory">directory</a> : ClVal.path_dir,
    <a href="#fld-makepathname.name">name</a> : ClVal.path_comp,
    <a href="#fld-makepathname.ptype">ptype</a> : ClVal.path_comp,
    <a href="#fld-makepathname.version">version</a> : ClVal.path_version,
    <a href="#fld-makepathname.logical">logical</a> : bool
  } -&gt; ClVal.cl_pathname
  val <a href="#val-makepathnamewithcase">makePathnameWithCase</a> : {
    <a href="#fld-makepathnamewithcase.host">host</a> : ClVal.path_comp option,
    <a href="#fld-makepathnamewithcase.device">device</a> : ClVal.path_comp option,
    <a href="#fld-makepathnamewithcase.directory">directory</a> : ClVal.path_dir option,
    <a href="#fld-makepathnamewithcase.name">name</a> : ClVal.path_comp option,
    <a href="#fld-makepathnamewithcase.ptype">ptype</a> : ClVal.path_comp option,
    <a href="#fld-makepathnamewithcase.version">version</a> : ClVal.path_version option,
    <a href="#fld-makepathnamewithcase.logical">logical</a> : bool option,
    <a href="#fld-makepathnamewithcase.casemode">caseMode</a> : path_case,
    <a href="#fld-makepathnamewithcase.defaults">defaults</a> : ClVal.cl_pathname option
  } -&gt; ClVal.cl_pathname
  val <a href="#val-parsenamestring">parseNamestring</a> : string -&gt; ClVal.cl_pathname
  val <a href="#val-parsenamestringwithopts">parseNamestringWithOpts</a> : {
    <a href="#fld-parsenamestringwithopts.raw">raw</a> : string,
    <a href="#fld-parsenamestringwithopts.host">host</a> : string option,
    <a href="#fld-parsenamestringwithopts.defaults">defaults</a> : ClVal.cl_pathname,
    <a href="#fld-parsenamestringwithopts.start">start</a> : int,
    <a href="#fld-parsenamestringwithopts.stop">stop</a> : int option,
    <a href="#fld-parsenamestringwithopts.junkallowed">junkAllowed</a> : bool
  } -&gt; ClVal.cl_pathname option * int
  val <a href="#val-parselogicalnamestring">parseLogicalNamestring</a> : string * string option -&gt; ClVal.cl_pathname
  val <a href="#val-parselogicalnamestringopt">parseLogicalNamestringOpt</a> : string * string option -&gt; ClVal.cl_pathname option
  val <a href="#val-islogical">isLogical</a> : ClVal.cl_pathname -&gt; bool
  val <a href="#val-pathnamehost">pathnameHost</a> : ClVal.cl_pathname * path_case -&gt; ClVal.path_comp
  val <a href="#val-pathnamedevice">pathnameDevice</a> : ClVal.cl_pathname * path_case -&gt; ClVal.path_comp
  val <a href="#val-pathnamedirectory">pathnameDirectory</a> : ClVal.cl_pathname * path_case -&gt; ClVal.path_dir
  val <a href="#val-pathnamename">pathnameName</a> : ClVal.cl_pathname * path_case -&gt; ClVal.path_comp
  val <a href="#val-pathnametype">pathnameType</a> : ClVal.cl_pathname * path_case -&gt; ClVal.path_comp
  val <a href="#val-pathnameversion">pathnameVersion</a> : ClVal.cl_pathname -&gt; ClVal.path_version
  val <a href="#val-namestring">namestring</a> : ClVal.cl_pathname -&gt; string
  val <a href="#val-filenamestring">fileNamestring</a> : ClVal.cl_pathname -&gt; string
  val <a href="#val-directorynamestring">directoryNamestring</a> : ClVal.cl_pathname -&gt; string
  val <a href="#val-hostnamestring">hostNamestring</a> : ClVal.cl_pathname -&gt; string
  val <a href="#val-enoughnamestring">enoughNamestring</a> : ClVal.cl_pathname * ClVal.cl_pathname -&gt; string
  val <a href="#val-mergepathnames">mergePathnames</a> : ClVal.cl_pathname * ClVal.cl_pathname -&gt; ClVal.cl_pathname
  val <a href="#val-mergepathnameswithver">mergePathnamesWithVer</a> : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.path_version -&gt; ClVal.cl_pathname
  val <a href="#val-wildpathnamep">wildPathnameP</a> : ClVal.cl_pathname -&gt; bool
  val <a href="#val-wildpathnamefieldp">wildPathnameFieldP</a> : ClVal.cl_pathname * wild_field -&gt; bool
  val <a href="#val-pathnamematchp">pathnameMatchP</a> : ClVal.cl_pathname * ClVal.cl_pathname -&gt; bool
  val <a href="#val-translatepathname">translatePathname</a> : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname -&gt; ClVal.cl_pathname
  val <a href="#val-islogicalhostdefined">isLogicalHostDefined</a> : string -&gt; bool
  val <a href="#val-getlogicaltranslations">getLogicalTranslations</a> : string -&gt; (ClVal.cl_pathname * ClVal.cl_pathname) list
  val <a href="#val-setlogicaltranslations">setLogicalTranslations</a> : string * (string * string) list -&gt; unit
  val <a href="#val-setlogicaltranslationspns">setLogicalTranslationsPns</a> : string * (ClVal.cl_pathname * ClVal.cl_pathname) list -&gt; unit
  val <a href="#val-translatelogicalpathname">translateLogicalPathname</a> : ClVal.cl_pathname -&gt; ClVal.cl_pathname
  val <a href="#val-loadlogicalpathnametranslations">loadLogicalPathnameTranslations</a> : string -&gt; bool
  val <a href="#val-probefile">probeFile</a> : ClVal.cl_pathname -&gt; ClVal.cl_pathname option
  val <a href="#val-truename">truename</a> : ClVal.cl_pathname -&gt; ClVal.cl_pathname
  val <a href="#val-directory">directory</a> : ClVal.cl_pathname -&gt; ClVal.cl_pathname list
  val <a href="#val-deletefile">deleteFile</a> : ClVal.cl_pathname -&gt; bool
  val <a href="#val-renamefile">renameFile</a> : ClVal.cl_pathname * ClVal.cl_pathname -&gt; ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname
  val <a href="#val-ensuredirectoriesexist">ensureDirectoriesExist</a> : ClVal.cl_pathname -&gt; ClVal.cl_pathname * bool
  val <a href="#val-fileauthor">fileAuthor</a> : ClVal.cl_pathname -&gt; string option
  val <a href="#val-filewritedate">fileWriteDate</a> : ClVal.cl_pathname -&gt; IntInf.int option
  val <a href="#val-userhomedirpathname">userHomedirPathname</a> : unit -&gt; ClVal.cl_pathname
end
</pre>

## Types

### <a name="type-path_case"></a>`path_case`

```sml
datatype path_case = CaseLocal | CaseCommon
```

Component case mode (`:LOCAL` vs `:COMMON`, CLHS section 19.2.2.1.2.2).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-caselocal"></a>`CaseLocal` |  |  |
| <a name="con-casecommon"></a>`CaseCommon` |  |  |

### <a name="type-wild_field"></a>`wild_field`

```sml
datatype wild_field =
    WildAny
  | WildHost
  | WildDevice
  | WildDirectory
  | WildName
  | WildType
  | WildVersion
```

Field selector for [`wildPathnameFieldP`](#val-wildpathnamefieldp).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wildany"></a>`WildAny` |  |  |
| <a name="con-wildhost"></a>`WildHost` |  |  |
| <a name="con-wilddevice"></a>`WildDevice` |  |  |
| <a name="con-wilddirectory"></a>`WildDirectory` |  |  |
| <a name="con-wildname"></a>`WildName` |  |  |
| <a name="con-wildtype"></a>`WildType` |  |  |
| <a name="con-wildversion"></a>`WildVersion` |  |  |

## Defaults and case conversion

### <a name="val-defaultpathnamedefaults"></a>`defaultPathnameDefaults`

```sml
val defaultPathnameDefaults : unit -> ClVal.cl_pathname
```

`defaultPathnameDefaults ()` returns the runtime `*default-pathname-defaults*` pathname.

### <a name="val-setdefaultpathnamedefaults"></a>`setDefaultPathnameDefaults`

```sml
val setDefaultPathnameDefaults : ClVal.cl_pathname -> unit
```

`setDefaultPathnameDefaults p` updates the runtime `*default-pathname-defaults*` pathname.

## Construction and parsing

### <a name="val-makepathname"></a>`makePathname`

```sml
val makePathname : {
  host : string option,
  device : string option,
  directory : ClVal.path_dir,
  name : ClVal.path_comp,
  ptype : ClVal.path_comp,
  version : ClVal.path_version,
  logical : bool
} -> ClVal.cl_pathname
```

`makePathname spec` constructs a physical or logical `cl_pathname`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepathname.host"></a>`host` | `string option` |  |
| <a name="fld-makepathname.device"></a>`device` | `string option` |  |
| <a name="fld-makepathname.directory"></a>`directory` | `ClVal.path_dir` |  |
| <a name="fld-makepathname.name"></a>`name` | `ClVal.path_comp` |  |
| <a name="fld-makepathname.ptype"></a>`ptype` | `ClVal.path_comp` |  |
| <a name="fld-makepathname.version"></a>`version` | `ClVal.path_version` |  |
| <a name="fld-makepathname.logical"></a>`logical` | `bool` |  |

### <a name="val-makepathnamewithcase"></a>`makePathnameWithCase`

```sml
val makePathnameWithCase : {
  host : ClVal.path_comp option,
  device : ClVal.path_comp option,
  directory : ClVal.path_dir option,
  name : ClVal.path_comp option,
  ptype : ClVal.path_comp option,
  version : ClVal.path_version option,
  logical : bool option,
  caseMode : path_case,
  defaults : ClVal.cl_pathname option
} -> ClVal.cl_pathname
```

`makePathnameWithCase spec` constructs a `cl_pathname`, applying `:CASE` conversion and optional defaults.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepathnamewithcase.host"></a>`host` | `ClVal.path_comp option` |  |
| <a name="fld-makepathnamewithcase.device"></a>`device` | `ClVal.path_comp option` |  |
| <a name="fld-makepathnamewithcase.directory"></a>`directory` | `ClVal.path_dir option` |  |
| <a name="fld-makepathnamewithcase.name"></a>`name` | `ClVal.path_comp option` |  |
| <a name="fld-makepathnamewithcase.ptype"></a>`ptype` | `ClVal.path_comp option` |  |
| <a name="fld-makepathnamewithcase.version"></a>`version` | `ClVal.path_version option` |  |
| <a name="fld-makepathnamewithcase.logical"></a>`logical` | `bool option` |  |
| <a name="fld-makepathnamewithcase.casemode"></a>`caseMode` | `path_case` |  |
| <a name="fld-makepathnamewithcase.defaults"></a>`defaults` | `ClVal.cl_pathname option` |  |

### <a name="val-parsenamestring"></a>`parseNamestring`

```sml
val parseNamestring : string -> ClVal.cl_pathname
```

`parseNamestring s` parses a physical or logical namestring `s` into a `cl_pathname`.

### <a name="val-parsenamestringwithopts"></a>`parseNamestringWithOpts`

```sml
val parseNamestringWithOpts : {
  raw : string,
  host : string option,
  defaults : ClVal.cl_pathname,
  start : int,
  stop : int option,
  junkAllowed : bool
} -> ClVal.cl_pathname option * int
```

`parseNamestringWithOpts opts` implements ANSI `parse-namestring` with host, defaults, range, and `:junk-allowed`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsenamestringwithopts.raw"></a>`raw` | `string` |  |
| <a name="fld-parsenamestringwithopts.host"></a>`host` | `string option` |  |
| <a name="fld-parsenamestringwithopts.defaults"></a>`defaults` | `ClVal.cl_pathname` |  |
| <a name="fld-parsenamestringwithopts.start"></a>`start` | `int` |  |
| <a name="fld-parsenamestringwithopts.stop"></a>`stop` | `int option` |  |
| <a name="fld-parsenamestringwithopts.junkallowed"></a>`junkAllowed` | `bool` |  |

### <a name="val-parselogicalnamestring"></a>`parseLogicalNamestring`

```sml
val parseLogicalNamestring : string * string option -> ClVal.cl_pathname
```

`parseLogicalNamestring (raw, hostOpt)` parses `raw` strictly using CLHS section 19.3.1 logical pathname syntax.

### <a name="val-parselogicalnamestringopt"></a>`parseLogicalNamestringOpt`

```sml
val parseLogicalNamestringOpt : string * string option -> ClVal.cl_pathname option
```

`parseLogicalNamestringOpt (raw, hostOpt)` parses `raw` using CLHS section 19.3.1
logical pathname syntax, returning `NONE` on invalid syntax.

Unlike [`parseLogicalNamestring`](#val-parselogicalnamestring), invalid input does not signal `PARSE-ERROR`.

## Component accessors and namestring formatting

### <a name="val-islogical"></a>`isLogical`

```sml
val isLogical : ClVal.cl_pathname -> bool
```

`isLogical p` returns `true` iff `p` is a logical pathname.

### <a name="val-pathnamehost"></a>`pathnameHost`

```sml
val pathnameHost : ClVal.cl_pathname * path_case -> ClVal.path_comp
```

`pathnameHost (p, c)` returns the host component of `p` converted per case mode `c`.

### <a name="val-pathnamedevice"></a>`pathnameDevice`

```sml
val pathnameDevice : ClVal.cl_pathname * path_case -> ClVal.path_comp
```

`pathnameDevice (p, c)` returns the device component of `p` converted per case mode `c`.

### <a name="val-pathnamedirectory"></a>`pathnameDirectory`

```sml
val pathnameDirectory : ClVal.cl_pathname * path_case -> ClVal.path_dir
```

`pathnameDirectory (p, c)` returns the directory component of `p` converted per case mode `c`.

### <a name="val-pathnamename"></a>`pathnameName`

```sml
val pathnameName : ClVal.cl_pathname * path_case -> ClVal.path_comp
```

`pathnameName (p, c)` returns the name component of `p` converted per case mode `c`.

### <a name="val-pathnametype"></a>`pathnameType`

```sml
val pathnameType : ClVal.cl_pathname * path_case -> ClVal.path_comp
```

`pathnameType (p, c)` returns the type component of `p` converted per case mode `c`.

### <a name="val-pathnameversion"></a>`pathnameVersion`

```sml
val pathnameVersion : ClVal.cl_pathname -> ClVal.path_version
```

`pathnameVersion p` returns the version component of `p`.

### <a name="val-namestring"></a>`namestring`

```sml
val namestring : ClVal.cl_pathname -> string
```

`namestring p` formats pathname `p` back into a host namestring.

### <a name="val-filenamestring"></a>`fileNamestring`

```sml
val fileNamestring : ClVal.cl_pathname -> string
```

`fileNamestring p` formats only the `name.type` portion of `p`.

### <a name="val-directorynamestring"></a>`directoryNamestring`

```sml
val directoryNamestring : ClVal.cl_pathname -> string
```

`directoryNamestring p` formats only the directory portion of `p`.

### <a name="val-hostnamestring"></a>`hostNamestring`

```sml
val hostNamestring : ClVal.cl_pathname -> string
```

`hostNamestring p` formats only the host portion of `p`.

### <a name="val-enoughnamestring"></a>`enoughNamestring`

```sml
val enoughNamestring : ClVal.cl_pathname * ClVal.cl_pathname -> string
```

`enoughNamestring (p, defaults)` formats the minimal namestring relative to `defaults`.

## Merging, wildcards, and translation

### <a name="val-mergepathnames"></a>`mergePathnames`

```sml
val mergePathnames : ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname
```

`mergePathnames (p, defaults)` fills unspecified components of `p` from `defaults`.

### <a name="val-mergepathnameswithver"></a>`mergePathnamesWithVer`

```sml
val mergePathnamesWithVer : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.path_version -> ClVal.cl_pathname
```

`mergePathnamesWithVer (p, defaults, defaultVer)` fills unspecified components using `defaultVer`.

### <a name="val-wildpathnamep"></a>`wildPathnameP`

```sml
val wildPathnameP : ClVal.cl_pathname -> bool
```

`wildPathnameP p` returns `true` iff `p` contains any wildcard component.

### <a name="val-wildpathnamefieldp"></a>`wildPathnameFieldP`

```sml
val wildPathnameFieldP : ClVal.cl_pathname * wild_field -> bool
```

`wildPathnameFieldP (p, field)` returns `true` iff `field` of `p` contains a wildcard.

### <a name="val-pathnamematchp"></a>`pathnameMatchP`

```sml
val pathnameMatchP : ClVal.cl_pathname * ClVal.cl_pathname -> bool
```

`pathnameMatchP (p, wild)` tests whether `p` matches wildcard pathname `wild`.

### <a name="val-translatepathname"></a>`translatePathname`

```sml
val translatePathname : ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname
```

`translatePathname (source, fromWild, toWild)` translates `source` from `fromWild` to `toWild`.

## Logical pathnames

### <a name="val-islogicalhostdefined"></a>`isLogicalHostDefined`

```sml
val isLogicalHostDefined : string -> bool
```

`isLogicalHostDefined host` returns `true` iff logical translations are registered for `host`.

### <a name="val-getlogicaltranslations"></a>`getLogicalTranslations`

```sml
val getLogicalTranslations : string -> (ClVal.cl_pathname * ClVal.cl_pathname) list
```

`getLogicalTranslations host` returns `(fromPn, toPn)` rules for `host`, or signals `FILE-ERROR`.

### <a name="val-setlogicaltranslations"></a>`setLogicalTranslations`

```sml
val setLogicalTranslations : string * (string * string) list -> unit
```

`setLogicalTranslations (host, rules)` registers `(fromPattern, toPattern)` translations for logical `host`.

### <a name="val-setlogicaltranslationspns"></a>`setLogicalTranslationsPns`

```sml
val setLogicalTranslationsPns : string * (ClVal.cl_pathname * ClVal.cl_pathname) list -> unit
```

`setLogicalTranslationsPns (host, rules)` registers pre-parsed `(fromPn, toPn)` translations for logical `host`.

### <a name="val-translatelogicalpathname"></a>`translateLogicalPathname`

```sml
val translateLogicalPathname : ClVal.cl_pathname -> ClVal.cl_pathname
```

`translateLogicalPathname p` resolves logical pathname `p` to a physical pathname.

### <a name="val-loadlogicalpathnametranslations"></a>`loadLogicalPathnameTranslations`

```sml
val loadLogicalPathnameTranslations : string -> bool
```

`loadLogicalPathnameTranslations host` loads translations for `host` if undefined, returning whether loaded.

## Filesystem operations

### <a name="val-probefile"></a>`probeFile`

```sml
val probeFile : ClVal.cl_pathname -> ClVal.cl_pathname option
```

`probeFile p` returns `SOME truename` iff file `p` exists, else `NONE`.

### <a name="val-truename"></a>`truename`

```sml
val truename : ClVal.cl_pathname -> ClVal.cl_pathname
```

`truename p` resolves the canonical existing path of `p` or signals `FILE-ERROR`.

### <a name="val-directory"></a>`directory`

```sml
val directory : ClVal.cl_pathname -> ClVal.cl_pathname list
```

`directory p` returns matching canonical physical pathnames for `p` (supporting wildcards).

### <a name="val-deletefile"></a>`deleteFile`

```sml
val deleteFile : ClVal.cl_pathname -> bool
```

`deleteFile p` removes file `p` or signals `FILE-ERROR`.

### <a name="val-renamefile"></a>`renameFile`

```sml
val renameFile : ClVal.cl_pathname * ClVal.cl_pathname -> ClVal.cl_pathname * ClVal.cl_pathname * ClVal.cl_pathname
```

`renameFile (oldPath, newPath)` renames `oldPath` to `newPath`, returning `(newPath, oldTrue, newTrue)`.

### <a name="val-ensuredirectoriesexist"></a>`ensureDirectoriesExist`

```sml
val ensureDirectoriesExist : ClVal.cl_pathname -> ClVal.cl_pathname * bool
```

`ensureDirectoriesExist p` creates missing parent directories of `p`, returning `(p, createdP)`.

### <a name="val-fileauthor"></a>`fileAuthor`

```sml
val fileAuthor : ClVal.cl_pathname -> string option
```

`fileAuthor p` returns the owner username string of existing file `p`, or signals `FILE-ERROR`.

### <a name="val-filewritedate"></a>`fileWriteDate`

```sml
val fileWriteDate : ClVal.cl_pathname -> IntInf.int option
```

`fileWriteDate p` returns the modification time of `p` as CL universal time (`1900`\-epoch seconds).

### <a name="val-userhomedirpathname"></a>`userHomedirPathname`

```sml
val userHomedirPathname : unit -> ClVal.cl_pathname
```

`userHomedirPathname ()` returns the user's home directory pathname.

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_pathname\_sig.sml; do not edit.</sub>
