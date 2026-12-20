# signature PL_OP

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_OP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/syntax/op\_sig.sml](../../../../../lib/language/prolog/syntax/op_sig.sml) |

## Synopsis

```sml
signature PL_OP
structure PlOp :> PL_OP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlOp`](../str/PlOp.md) |  | [lib/language/prolog/syntax/op.sml](../../../../../lib/language/prolog/syntax/op.sml) |

Dynamic Prolog operator tables (ISO/IEC 13211-1 Clause 6.3.4 and 8.14.3).

An operator table is purely functional and deterministic. Each atom name may
simultaneously hold at most one prefix definition ([`FX`](#con-fx) or [`FY`](#con-fy)) and at most
one non-prefix definition (either infix [`XFX`](#con-xfx)/[`XFY`](#con-xfy)/[`YFX`](#con-yfx) or postfix
[`XF`](#con-xf)/[`YF`](#con-yf), never both). Predefined tables cover strict ISO 13211-1 (TC1/2/3),
ISO 13211-2 modules, and opt-in SWI/CLP/CHR extension layers.

## Interface

<pre>
signature PL_OP =
sig
  datatype <a href="#type-fixity">fixity</a> =
      <a href="#con-fx">FX</a>
    | <a href="#con-fy">FY</a>
    | <a href="#con-xf">XF</a>
    | <a href="#con-yf">YF</a>
    | <a href="#con-xfx">XFX</a>
    | <a href="#con-xfy">XFY</a>
    | <a href="#con-yfx">YFX</a>
  datatype <a href="#type-class">class</a> =
      <a href="#con-prefix">Prefix</a>
    | <a href="#con-infix">Infix</a>
    | <a href="#con-postfix">Postfix</a>
  type <a href="#type-entry">entry</a> = {<a href="#fld-entry.priority">priority</a> : int, <a href="#fld-entry.fixity">fixity</a> : fixity, <a href="#fld-entry.name">name</a> : string}
  type <a href="#type-table">table</a>
  exception <a href="#exn-operror">OpError</a> of {<a href="#fld-operror.kind">kind</a> : string, <a href="#fld-operror.message">message</a> : string}
  val <a href="#val-empty">empty</a> : table
  val <a href="#val-isocore">isoCore</a> : table
  val <a href="#val-iso">iso</a> : table
  val <a href="#val-swiext">swiExt</a> : table
  val <a href="#val-clpfdext">clpfdExt</a> : table
  val <a href="#val-rationalext">rationalExt</a> : table
  val <a href="#val-dictext">dictExt</a> : table
  val <a href="#val-chrext">chrExt</a> : table
  val <a href="#val-classof">classOf</a> : fixity -&gt; class
  val <a href="#val-fixitytostring">fixityToString</a> : fixity -&gt; string
  val <a href="#val-fixityfromstring">fixityFromString</a> : string -&gt; fixity option
  val <a href="#val-define">define</a> : table * int * fixity * string -&gt; table
  val <a href="#val-defineunchecked">defineUnchecked</a> : table * int * fixity * string -&gt; table
  val <a href="#val-merge">merge</a> : table * table -&gt; table
  val <a href="#val-lookupprefix">lookupPrefix</a> : table * string -&gt; (int * fixity) option
  val <a href="#val-lookupinfix">lookupInfix</a> : table * string -&gt; (int * fixity) option
  val <a href="#val-lookuppostfix">lookupPostfix</a> : table * string -&gt; (int * fixity) option
  val <a href="#val-lookupinfixorpostfix">lookupInfixOrPostfix</a> : table * string -&gt; (int * fixity) option
  val <a href="#val-isoperator">isOperator</a> : table * string -&gt; bool
  val <a href="#val-all">all</a> : table -&gt; entry list
  val <a href="#val-matching">matching</a> : table * int option * fixity option * string option -&gt; entry list
end
</pre>

### <a name="type-fixity"></a>`fixity`

```sml
datatype fixity =
    FX
  | FY
  | XF
  | YF
  | XFX
  | XFY
  | YFX
```

The ISO 13211-1 fixity and associativity specifier of an operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fx"></a>`FX` |  | prefix, non-associative |
| <a name="con-fy"></a>`FY` |  | prefix, right-associative |
| <a name="con-xf"></a>`XF` |  | postfix, non-associative |
| <a name="con-yf"></a>`YF` |  | postfix, left-associative |
| <a name="con-xfx"></a>`XFX` |  | infix, non-associative |
| <a name="con-xfy"></a>`XFY` |  | infix, right-associative |
| <a name="con-yfx"></a>`YFX` |  | infix, left-associative |

### <a name="type-class"></a>`class`

```sml
datatype class =
    Prefix
  | Infix
  | Postfix
```

The syntactic position class of an operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prefix"></a>`Prefix` |  | [`FX`](#con-fx) or [`FY`](#con-fy) |
| <a name="con-infix"></a>`Infix` |  | [`XFX`](#con-xfx), [`XFY`](#con-xfy), or [`YFX`](#con-yfx) |
| <a name="con-postfix"></a>`Postfix` |  | [`XF`](#con-xf) or [`YF`](#con-yf) |

### <a name="type-entry"></a>`entry`

```sml
type entry = {priority : int, fixity : fixity, name : string}
```

A single operator definition: priority in `1..1200`, fixity, and name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.priority"></a>`priority` | `int` |  |
| <a name="fld-entry.fixity"></a>`fixity` | `fixity` |  |
| <a name="fld-entry.name"></a>`name` | `string` |  |

### <a name="type-table"></a>`table`

```sml
type table
```

An immutable, deterministically ordered operator table.

### <a name="exn-operror"></a>`OpError`

```sml
exception OpError of {kind : string, message : string}
```

Raised when an operator declaration violates ISO 13211-1 (8.14.3)
priority or permission constraints.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-operror.kind"></a>`kind` | `string` |  |
| <a name="fld-operror.message"></a>`message` | `string` |  |

### <a name="val-empty"></a>`empty`

```sml
val empty : table
```

The empty operator table with no operators defined.

### <a name="val-isocore"></a>`isoCore`

```sml
val isoCore : table
```

The ISO/IEC 13211-1 (TC1/TC2/TC3) core operator table without ISO 13211-2
module qualification `:`.

### <a name="val-iso"></a>`iso`

```sml
val iso : table
```

The default strict ISO operator table: [`isoCore`](#val-isocore) together with ISO/IEC
13211-2's `:` operator at priority `600` (`xfy`).

### <a name="val-swiext"></a>`swiExt`

```sml
val swiExt : table
```

SWI-Prolog extension operators for directives, `xor`, `=@=`, `*->`, and `as`.

Includes directive prefixes (`dynamic`, `multifile`, `discontiguous`,
`initialization`, `meta_predicate`, `module_transparent`, [`table`](#type-table),
`public`, `volatile`) as well as `\=@=`.

### <a name="val-clpfdext"></a>`clpfdExt`

```sml
val clpfdExt : table
```

CLP(FD) extension operators (`..`, `#=`, `#\=`, `#<`, `#=<`, `#>`, `#>=`,
`in`, `ins`, `#\`, `#/\`, `#\/`, `#==>`, `#<==`, `#<==>`).

### <a name="val-rationalext"></a>`rationalExt`

```sml
val rationalExt : table
```

SWI rational division operator (`rdiv` at priority `400`, `yfx`).

### <a name="val-dictext"></a>`dictExt`

```sml
val dictExt : table
```

SWI-7 dict unification operators (`:<` and `>:<` at priority `700`, `xfx`).

### <a name="val-chrext"></a>`chrExt`

```sml
val chrExt : table
```

CHR extension operators (`chr_constraint`, `chr_type`, `chr_option`,
`<=>`, `==>`, `pragma`, [`@`](../../../basis/sig/LIST.md#val-op-at), and infix `\`).

### <a name="val-classof"></a>`classOf`

```sml
val classOf : fixity -> class
```

`classOf f` is the syntactic position class of fixity `f`.

### <a name="val-fixitytostring"></a>`fixityToString`

```sml
val fixityToString : fixity -> string
```

`fixityToString f` is the ISO specifier atom name of `f` (such as `"xfy"`).

### <a name="val-fixityfromstring"></a>`fixityFromString`

```sml
val fixityFromString : string -> fixity option
```

`fixityFromString s` parses an ISO specifier atom name into its [`fixity`](#type-fixity).

### <a name="val-define"></a>`define`

```sml
val define : table * int * fixity * string -> table
```

`define (tbl, priority, fixity, name)` updates or removes an operator in `tbl`.

A `priority` of `0` removes any operator of the matching class for `name`.

**Raises** [`OpError`](#exn-operror) if `priority` is outside `0..1200`, if `name` is `","`,
`"[]"`, `"{}"`, or an illegal redefinition of `"|"`, or if `name` already
has an operator of the conflicting infix/postfix class.

### <a name="val-defineunchecked"></a>`defineUnchecked`

```sml
val defineUnchecked : table * int * fixity * string -> table
```

`defineUnchecked (tbl, priority, fixity, name)` updates `tbl` without
enforcing built-in atom protection, for constructing initial tables.

**Raises** [`OpError`](#exn-operror) if `priority` is outside `0..1200`.

### <a name="val-merge"></a>`merge`

```sml
val merge : table * table -> table
```

`merge (base, extra)` overlays every operator in `extra` onto `base`.

### <a name="val-lookupprefix"></a>`lookupPrefix`

```sml
val lookupPrefix : table * string -> (int * fixity) option
```

`lookupPrefix (tbl, name)` is `SOME (priority, fixity)` if `name` is a
prefix operator in `tbl`, or `NONE`.

### <a name="val-lookupinfix"></a>`lookupInfix`

```sml
val lookupInfix : table * string -> (int * fixity) option
```

`lookupInfix (tbl, name)` is `SOME (priority, fixity)` if `name` is an
infix operator in `tbl`, or `NONE`.

### <a name="val-lookuppostfix"></a>`lookupPostfix`

```sml
val lookupPostfix : table * string -> (int * fixity) option
```

`lookupPostfix (tbl, name)` is `SOME (priority, fixity)` if `name` is a
postfix operator in `tbl`, or `NONE`.

### <a name="val-lookupinfixorpostfix"></a>`lookupInfixOrPostfix`

```sml
val lookupInfixOrPostfix : table * string -> (int * fixity) option
```

`lookupInfixOrPostfix (tbl, name)` is `SOME (priority, fixity)` if `name`
is an infix or postfix operator in `tbl`, or `NONE`.

### <a name="val-isoperator"></a>`isOperator`

```sml
val isOperator : table * string -> bool
```

`isOperator (tbl, name)` is `true` when `name` has any prefix, infix, or
postfix definition in `tbl`.

### <a name="val-all"></a>`all`

```sml
val all : table -> entry list
```

`all tbl` lists every operator in `tbl` in deterministic sorted order by
name, with prefix before infix/postfix.

### <a name="val-matching"></a>`matching`

```sml
val matching : table * int option * fixity option * string option -> entry list
```

`matching (tbl, prioOpt, fixOpt, nameOpt)` lists every operator in `tbl`
matching the optional priority, fixity, and atom name filters.

---

<sub>Generated by runedoc from lib/language/prolog/syntax/op\_sig.sml; do not edit.</sub>
