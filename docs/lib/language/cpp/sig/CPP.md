# signature CPP

[Traditional C preprocessing](../README.md) &rsaquo; Compiler and languages &rsaquo; **CPP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/language/cpp/cpp\_sig.sml](../../../../../lib/language/cpp/cpp_sig.sml) |

## Synopsis

```sml
signature CPP
structure Cpp : CPP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Cpp`](../str/Cpp.md) |  | [lib/language/cpp/cpp.sml](../../../../../lib/language/cpp/cpp.sml) |

Traditional C preprocessing of the text of another language: the
directives of a C preprocessor run over lines, as `cpp -traditional`
runs them, with what the language's lines hold read by the language.

## Interface

<pre>
signature CPP =
sig
  type <a href="#type-location">location</a> = {<a href="#fld-location.file">file</a> : string, <a href="#fld-location.line">line</a> : int, <a href="#fld-location.column">column</a> : int}
  datatype <a href="#type-piece">piece</a> = <a href="#con-code">Code</a> of string | <a href="#con-text">Text</a> of string
  type <a href="#type-reader">reader</a> = {<a href="#fld-reader.pieces">pieces</a> : string -&gt; piece list, <a href="#fld-reader.start">start</a> : char -&gt; bool, <a href="#fld-reader.continues">continues</a> : char -&gt; bool}
  type <a href="#type-resolver">resolver</a> = {<a href="#fld-resolver.from">from</a> : string, <a href="#fld-resolver.name">name</a> : string, <a href="#fld-resolver.system">system</a> : bool} -&gt; {file : string, text : string} option
  exception <a href="#exn-error">Error</a> of location * string
  val <a href="#val-creader">cReader</a> : unit -&gt; reader
  val <a href="#val-run">run</a> : {<a href="#fld-run.source">source</a> : {file : string, text : string}, <a href="#fld-run.predefined">predefined</a> : (string * string) list,
             <a href="#fld-run.reader">reader</a> : unit -&gt; reader, <a href="#fld-run.resolve">resolve</a> : resolver, <a href="#fld-run.call">call</a> : string * string list -&gt; int option,
             <a href="#fld-run.width">width</a> : int, <a href="#fld-run.maxdepth">maxDepth</a> : int, <a href="#fld-run.maxexpansions">maxExpansions</a> : int} -&gt;
            {text : string, lines : location vector, warnings : (location * string) list, macros : string list}
  val <a href="#val-confined">confined</a> : string -&gt; resolver
end
</pre>

### <a name="type-location"></a>`location`

```sml
type location = {file : string, line : int, column : int}
```

A place in a source: its file, one-based line and one-based column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-location.file"></a>`file` | `string` |  |
| <a name="fld-location.line"></a>`line` | `int` |  |
| <a name="fld-location.column"></a>`column` | `int` |  |

### <a name="type-piece"></a>`piece`

```sml
datatype piece = Code of string | Text of string
```

A piece of a line as its language reads it: code, in which macros are
expanded, or text that passes as it stands, such as a string or a
comment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-code"></a>`Code` | `string` |  |
| <a name="con-text"></a>`Text` | `string` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader = {pieces : string -> piece list, start : char -> bool, continues : char -> bool}
```

What the preprocessor is told of a language: how a line is cut, and
what a name is.

`pieces line` cuts a line into pieces, carrying from line to line what
a line leaves open (a comment, a string); `start` and `continues` say
which characters begin a name and which go on with it, in code.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reader.pieces"></a>`pieces` | `string -> piece list` |  |
| <a name="fld-reader.start"></a>`start` | `char -> bool` |  |
| <a name="fld-reader.continues"></a>`continues` | `char -> bool` |  |

### <a name="type-resolver"></a>`resolver`

```sml
type resolver = {from : string, name : string, system : bool} -> {file : string, text : string} option
```

An include resolver, from what an `#include` names to a source.

It is given the file that includes, the name it gives, and whether in
angle brackets, and returns the source's identity and text, or `NONE`
where there is none or it may not be read.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolver.from"></a>`from` | `string` |  |
| <a name="fld-resolver.name"></a>`name` | `string` |  |
| <a name="fld-resolver.system"></a>`system` | `bool` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of location * string
```

A preprocessing error at its place: a malformed directive, an
unterminated conditional or argument list, an include not resolved, an
`#error`, a limit passed.

### <a name="val-creader"></a>`cReader`

```sml
val cReader : unit -> reader
```

`cReader ()` reads lines of C: strings and character literals are
text, the rest code, names C's identifiers. It is the reader of a
condition's expression.

### <a name="val-run"></a>`run`

```sml
val run : {source : {file : string, text : string}, predefined : (string * string) list,
           reader : unit -> reader, resolve : resolver, call : string * string list -> int option,
           width : int, maxDepth : int, maxExpansions : int} ->
          {text : string, lines : location vector, warnings : (location * string) list, macros : string list}
```

`run {source, predefined, reader, resolve, call, width, maxDepth, maxExpansions}` preprocesses `source`, every line of its text where
it stood.

A directive line and a line a conditional skips become empty lines,
and a macro invocation over several lines is written on its first and
leaves the others empty, so that the text has the source's lines but
where an `#include` inserts a file's.

A directive is a line whose first character is `#`: `#if`, `#ifdef`,
`#ifndef`, `#elif`, `#else` and `#endif`; `#define` and `#undef` of
an object-like or function-like macro (`...` among the parameters
names `__VA_ARGS__`); `#include`; `#line` and `# N "FILE"`, which say
where the following lines come from; `#error`, `#warning` and
`#pragma`, which is dropped. A line `#` and nothing else is empty; a
line `#` and a word that is no directive passes as it stands, as an
assembler's would. A directive line ending in a backslash goes on on
the next, and its C comments are dropped, also over lines. Macros are
expanded in code as traditional C preprocessors expand them: a body
and an argument are text, substituted as they stand and read again
with the text after them, a macro not expanded within its own
expansion; `__LINE__` and `__FILE__` are the line and the file.

A condition is C's integer expression over `width` bits ([`CConst`](../../c/str/CConst.md)),
after `defined NAME` and `defined (NAME)` and the macros: a name no
macro has is 0, and a name no macro has applied to arguments is what
`call (name, arguments)` gives, an error where it gives `NONE`.
`predefined` are the macros defined first, each a `#define`'s text,
the name (with its parameters) and the body. `reader ()` reads each
file, and each body read again, from its start. An `#include "F"` or
`#include <F>` reads what `resolve` gives, at most `maxDepth` deep.
The result's `lines` gives each line's place in the source, `warnings`
the `#warning`s, `macros` the names defined at the end.

**Raises** [`Error`](#exn-error) for a malformed directive or macro, an unterminated
conditional or argument list, an include `resolve` does not give, an
active `#error`, or more than `maxExpansions` expansions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.source"></a>`source` | `{file : string, text : string}` |  |
| <a name="fld-run.predefined"></a>`predefined` | `(string * string) list` |  |
| <a name="fld-run.reader"></a>`reader` | `unit -> reader` |  |
| <a name="fld-run.resolve"></a>`resolve` | `resolver` |  |
| <a name="fld-run.call"></a>`call` | `string * string list -> int option` |  |
| <a name="fld-run.width"></a>`width` | `int` |  |
| <a name="fld-run.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-run.maxexpansions"></a>`maxExpansions` | `int` |  |

### <a name="val-confined"></a>`confined`

```sml
val confined : string -> resolver
```

`confined root` resolves a quoted name beside the file that includes
it, and only within the directory `root`.

Symbolic links are followed: an absolute name, a name in angle
brackets, a file outside `root` and a file that is not there give
`NONE`.

---

<sub>Generated by runedoc from lib/language/cpp/cpp\_sig.sml; do not edit.</sub>
