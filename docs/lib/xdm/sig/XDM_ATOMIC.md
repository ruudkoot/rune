# signature XDM_ATOMIC

[XDM](../README.md) &rsaquo; XML and Web &rsaquo; **XDM_ATOMIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/xdm/xdm\_atomic\_sig.sml](../../../../lib/xdm/xdm_atomic_sig.sml) |

## Synopsis

```sml
signature XDM_ATOMIC
structure XdmAtomic :> XDM_ATOMIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XdmAtomic`](../str/XdmAtomic.md) |  | [lib/xdm/xdm\_atomic.sml](../../../../lib/xdm/xdm_atomic.sml) |

XML Schema 1.1 Part 2 built-in atomic types, 7-property date/time and
duration arithmetic, F&amp;O 3.1 casting, and exact `op:same-key` equality.

Supports all 46 XSD 1.1 built-in atomic types including `xs:dateTimeStamp`
and year `0000` in the proleptic Gregorian calendar, `24:00:00` rollover,
XSD 1.1 Appendix E duration addition, the full F&amp;O 3.1 section 19 cast
matrix, and exact rational comparison across integer, decimal, float and
double values.

## Interface

<pre>
signature XDM_ATOMIC =
sig
  val <a href="#val-xsnamespace">xsNamespace</a> : string
  type <a href="#type-date_time">date_time</a> = {
    <a href="#fld-date_time.year">year</a> : IntInf.int option,
    <a href="#fld-date_time.month">month</a> : int option,
    <a href="#fld-date_time.day">day</a> : int option,
    <a href="#fld-date_time.hour">hour</a> : int option,
    <a href="#fld-date_time.minute">minute</a> : int option,
    <a href="#fld-date_time.second">second</a> : XdmDecimal.decimal option,
    <a href="#fld-date_time.tzminutes">tzMinutes</a> : int option
  }
  type <a href="#type-duration">duration</a> = {
    <a href="#fld-duration.months">months</a> : IntInf.int,
    <a href="#fld-duration.seconds">seconds</a> : XdmDecimal.decimal
  }
  datatype <a href="#type-builtin_type">builtin_type</a> =
      <a href="#con-anyatomictype">AnyAtomicType</a>
    | <a href="#con-untypedatomic">UntypedAtomic</a>
    | <a href="#con-string">String</a> | <a href="#con-normalizedstring">NormalizedString</a> | <a href="#con-token">Token</a> | <a href="#con-language">Language</a>
    | <a href="#con-nmtoken">Nmtoken</a> | <a href="#con-name">Name</a> | <a href="#con-ncname">NCName</a> | <a href="#con-id">Id</a> | <a href="#con-idref">IdRef</a> | <a href="#con-entity">Entity</a>
    | <a href="#con-boolean">Boolean</a>
    | <a href="#con-decimal">Decimal</a> | <a href="#con-integer">Integer</a>
    | <a href="#con-nonpositiveinteger">NonPositiveInteger</a> | <a href="#con-negativeinteger">NegativeInteger</a> | <a href="#con-long">Long</a> | <a href="#con-int">Int</a> | <a href="#con-short">Short</a> | <a href="#con-byte">Byte</a>
    | <a href="#con-nonnegativeinteger">NonNegativeInteger</a> | <a href="#con-unsignedlong">UnsignedLong</a> | <a href="#con-unsignedint">UnsignedInt</a> | <a href="#con-unsignedshort">UnsignedShort</a> | <a href="#con-unsignedbyte">UnsignedByte</a> | <a href="#con-positiveinteger">PositiveInteger</a>
    | <a href="#con-float">Float</a>
    | <a href="#con-double">Double</a>
    | <a href="#con-duration">Duration</a> | <a href="#con-yearmonthduration">YearMonthDuration</a> | <a href="#con-daytimeduration">DayTimeDuration</a>
    | <a href="#con-datetime">DateTime</a> | <a href="#con-datetimestamp">DateTimeStamp</a> | <a href="#con-date">Date</a> | <a href="#con-time">Time</a>
    | <a href="#con-gyearmonth">GYearMonth</a> | <a href="#con-gyear">GYear</a> | <a href="#con-gmonthday">GMonthDay</a> | <a href="#con-gday">GDay</a> | <a href="#con-gmonth">GMonth</a>
    | <a href="#con-hexbinary">HexBinary</a> | <a href="#con-base64binary">Base64Binary</a>
    | <a href="#con-anyuri">AnyURI</a>
    | <a href="#con-qname">QName</a>
    | <a href="#con-notation">Notation</a>
  datatype <a href="#type-primitive_val">primitive_val</a> =
      <a href="#con-auntyped">AUntyped</a> of string
    | <a href="#con-astring">AString</a> of string
    | <a href="#con-abool">ABool</a> of bool
    | <a href="#con-adecimal">ADecimal</a> of XdmDecimal.decimal
    | <a href="#con-ainteger">AInteger</a> of IntInf.int
    | <a href="#con-afloat">AFloat</a> of Real32.real
    | <a href="#con-adouble">ADouble</a> of real
    | <a href="#con-aduration">ADuration</a> of duration
    | <a href="#con-adatetime">ADateTime</a> of date_time
    | <a href="#con-adate">ADate</a> of date_time
    | <a href="#con-atime">ATime</a> of date_time
    | <a href="#con-agyearmonth">AGYearMonth</a> of date_time
    | <a href="#con-agyear">AGYear</a> of date_time
    | <a href="#con-agmonthday">AGMonthDay</a> of date_time
    | <a href="#con-agday">AGDay</a> of date_time
    | <a href="#con-agmonth">AGMonth</a> of date_time
    | <a href="#con-ahexbinary">AHexBinary</a> of Word8Vector.vector
    | <a href="#con-abase64binary">ABase64Binary</a> of Word8Vector.vector
    | <a href="#con-aanyuri">AAnyURI</a> of string
    | <a href="#con-aqname">AQName</a> of XmlName.qname
    | <a href="#con-anotation">ANotation</a> of XmlName.qname
  type <a href="#type-atomic">atomic</a> = {
    <a href="#fld-atomic.builtin">builtin</a> : builtin_type,
    <a href="#fld-atomic.typename">typeName</a> : XmlName.qname option,
    <a href="#fld-atomic.value">value</a> : primitive_val
  }
  exception <a href="#exn-casterror">CastError</a> of {<a href="#fld-casterror.code">code</a> : string, <a href="#fld-casterror.message">message</a> : string}
  val <a href="#val-builtinname">builtinName</a> : builtin_type -&gt; string
  val <a href="#val-builtinfromname">builtinFromName</a> : string -&gt; builtin_type option
  val <a href="#val-mkatomic">mkAtomic</a> : builtin_type * primitive_val -&gt; atomic
  val <a href="#val-issubtypeof">isSubtypeOf</a> : builtin_type * builtin_type -&gt; bool
  val <a href="#val-castbuiltin">castBuiltin</a> : atomic * builtin_type -&gt; atomic
  val <a href="#val-parselexical">parseLexical</a> : builtin_type * string -&gt; atomic
  val <a href="#val-canonicalstring">canonicalString</a> : atomic -&gt; string
  val <a href="#val-comparenumericexact">compareNumericExact</a> : atomic * atomic -&gt; order option
  val <a href="#val-samekey">sameKey</a> : atomic * atomic -&gt; bool
  val <a href="#val-comparesamekey">compareSameKey</a> : atomic * atomic -&gt; order
  val <a href="#val-comparedates">compareDates</a> : date_time * date_time * int option -&gt; order option
  val <a href="#val-adddurationtodatetime">addDurationToDateTime</a> : date_time * duration -&gt; date_time
  val <a href="#val-subdatetimes">subDateTimes</a> : date_time * date_time * int option -&gt; duration
  val <a href="#val-adddurations">addDurations</a> : duration * duration -&gt; duration
  val <a href="#val-subdurations">subDurations</a> : duration * duration -&gt; duration
  val <a href="#val-mulduration">mulDuration</a> : duration * real -&gt; duration
  val <a href="#val-divduration">divDuration</a> : duration * real -&gt; duration
  val <a href="#val-wsreplace">wsReplace</a> : string -&gt; string
  val <a href="#val-wscollapse">wsCollapse</a> : string -&gt; string
  val <a href="#val-negduration">negDuration</a> : duration -&gt; duration
end
</pre>

### <a name="val-xsnamespace"></a>`xsNamespace`

```sml
val xsNamespace : string
```

The XML Schema namespace URI (`"http://www.w3.org/2001/XMLSchema"`).

**Example** `xsNamespace = "http://www.w3.org/2001/XMLSchema"`

### <a name="type-date_time"></a>`date_time`

```sml
type date_time = {
  year : IntInf.int option,
  month : int option,
  day : int option,
  hour : int option,
  minute : int option,
  second : XdmDecimal.decimal option,
  tzMinutes : int option
}
```

Exact 7-property XSD 1.1 date/time value.

`tzMinutes` is `NONE` for untimezoned values or `SOME m` with
`~840 <= m <= 840`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-date_time.year"></a>`year` | `IntInf.int option` |  |
| <a name="fld-date_time.month"></a>`month` | `int option` |  |
| <a name="fld-date_time.day"></a>`day` | `int option` |  |
| <a name="fld-date_time.hour"></a>`hour` | `int option` |  |
| <a name="fld-date_time.minute"></a>`minute` | `int option` |  |
| <a name="fld-date_time.second"></a>`second` | `XdmDecimal.decimal option` |  |
| <a name="fld-date_time.tzminutes"></a>`tzMinutes` | `int option` |  |

### <a name="type-duration"></a>`duration`

```sml
type duration = {
  months : IntInf.int,
  seconds : XdmDecimal.decimal
}
```

Normalized XSD 1.1 duration split into integer months and exact seconds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-duration.months"></a>`months` | `IntInf.int` |  |
| <a name="fld-duration.seconds"></a>`seconds` | `XdmDecimal.decimal` |  |

### <a name="type-builtin_type"></a>`builtin_type`

```sml
datatype builtin_type =
    AnyAtomicType
  | UntypedAtomic
  | String | NormalizedString | Token | Language
  | Nmtoken | Name | NCName | Id | IdRef | Entity
  | Boolean
  | Decimal | Integer
  | NonPositiveInteger | NegativeInteger | Long | Int | Short | Byte
  | NonNegativeInteger | UnsignedLong | UnsignedInt | UnsignedShort | UnsignedByte | PositiveInteger
  | Float
  | Double
  | Duration | YearMonthDuration | DayTimeDuration
  | DateTime | DateTimeStamp | Date | Time
  | GYearMonth | GYear | GMonthDay | GDay | GMonth
  | HexBinary | Base64Binary
  | AnyURI
  | QName
  | Notation
```

All 46 XML Schema 1.1 built-in atomic types.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-anyatomictype"></a>`AnyAtomicType` |  |  |
| <a name="con-untypedatomic"></a>`UntypedAtomic` |  |  |
| <a name="con-string"></a>`String` |  |  |
| <a name="con-normalizedstring"></a>`NormalizedString` |  |  |
| <a name="con-token"></a>`Token` |  |  |
| <a name="con-language"></a>`Language` |  |  |
| <a name="con-nmtoken"></a>`Nmtoken` |  |  |
| <a name="con-name"></a>`Name` |  |  |
| <a name="con-ncname"></a>`NCName` |  |  |
| <a name="con-id"></a>`Id` |  |  |
| <a name="con-idref"></a>`IdRef` |  |  |
| <a name="con-entity"></a>`Entity` |  |  |
| <a name="con-boolean"></a>`Boolean` |  |  |
| <a name="con-decimal"></a>`Decimal` |  |  |
| <a name="con-integer"></a>`Integer` |  |  |
| <a name="con-nonpositiveinteger"></a>`NonPositiveInteger` |  |  |
| <a name="con-negativeinteger"></a>`NegativeInteger` |  |  |
| <a name="con-long"></a>`Long` |  |  |
| <a name="con-int"></a>`Int` |  |  |
| <a name="con-short"></a>`Short` |  |  |
| <a name="con-byte"></a>`Byte` |  |  |
| <a name="con-nonnegativeinteger"></a>`NonNegativeInteger` |  |  |
| <a name="con-unsignedlong"></a>`UnsignedLong` |  |  |
| <a name="con-unsignedint"></a>`UnsignedInt` |  |  |
| <a name="con-unsignedshort"></a>`UnsignedShort` |  |  |
| <a name="con-unsignedbyte"></a>`UnsignedByte` |  |  |
| <a name="con-positiveinteger"></a>`PositiveInteger` |  |  |
| <a name="con-float"></a>`Float` |  |  |
| <a name="con-double"></a>`Double` |  |  |
| <a name="con-duration"></a>`Duration` |  |  |
| <a name="con-yearmonthduration"></a>`YearMonthDuration` |  |  |
| <a name="con-daytimeduration"></a>`DayTimeDuration` |  |  |
| <a name="con-datetime"></a>`DateTime` |  |  |
| <a name="con-datetimestamp"></a>`DateTimeStamp` |  |  |
| <a name="con-date"></a>`Date` |  |  |
| <a name="con-time"></a>`Time` |  |  |
| <a name="con-gyearmonth"></a>`GYearMonth` |  |  |
| <a name="con-gyear"></a>`GYear` |  |  |
| <a name="con-gmonthday"></a>`GMonthDay` |  |  |
| <a name="con-gday"></a>`GDay` |  |  |
| <a name="con-gmonth"></a>`GMonth` |  |  |
| <a name="con-hexbinary"></a>`HexBinary` |  |  |
| <a name="con-base64binary"></a>`Base64Binary` |  |  |
| <a name="con-anyuri"></a>`AnyURI` |  |  |
| <a name="con-qname"></a>`QName` |  |  |
| <a name="con-notation"></a>`Notation` |  |  |

### <a name="type-primitive_val"></a>`primitive_val`

```sml
datatype primitive_val =
    AUntyped of string
  | AString of string
  | ABool of bool
  | ADecimal of XdmDecimal.decimal
  | AInteger of IntInf.int
  | AFloat of Real32.real
  | ADouble of real
  | ADuration of duration
  | ADateTime of date_time
  | ADate of date_time
  | ATime of date_time
  | AGYearMonth of date_time
  | AGYear of date_time
  | AGMonthDay of date_time
  | AGDay of date_time
  | AGMonth of date_time
  | AHexBinary of Word8Vector.vector
  | ABase64Binary of Word8Vector.vector
  | AAnyURI of string
  | AQName of XmlName.qname
  | ANotation of XmlName.qname
```

Underlying primitive value payload of an XDM 3.1 atomic value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auntyped"></a>`AUntyped` | `string` |  |
| <a name="con-astring"></a>`AString` | `string` |  |
| <a name="con-abool"></a>`ABool` | `bool` |  |
| <a name="con-adecimal"></a>`ADecimal` | `XdmDecimal.decimal` |  |
| <a name="con-ainteger"></a>`AInteger` | `IntInf.int` |  |
| <a name="con-afloat"></a>`AFloat` | `Real32.real` |  |
| <a name="con-adouble"></a>`ADouble` | `real` |  |
| <a name="con-aduration"></a>`ADuration` | `duration` |  |
| <a name="con-adatetime"></a>`ADateTime` | `date_time` |  |
| <a name="con-adate"></a>`ADate` | `date_time` |  |
| <a name="con-atime"></a>`ATime` | `date_time` |  |
| <a name="con-agyearmonth"></a>`AGYearMonth` | `date_time` |  |
| <a name="con-agyear"></a>`AGYear` | `date_time` |  |
| <a name="con-agmonthday"></a>`AGMonthDay` | `date_time` |  |
| <a name="con-agday"></a>`AGDay` | `date_time` |  |
| <a name="con-agmonth"></a>`AGMonth` | `date_time` |  |
| <a name="con-ahexbinary"></a>`AHexBinary` | `Word8Vector.vector` |  |
| <a name="con-abase64binary"></a>`ABase64Binary` | `Word8Vector.vector` |  |
| <a name="con-aanyuri"></a>`AAnyURI` | `string` |  |
| <a name="con-aqname"></a>`AQName` | `XmlName.qname` |  |
| <a name="con-anotation"></a>`ANotation` | `XmlName.qname` |  |

### <a name="type-atomic"></a>`atomic`

```sml
type atomic = {
  builtin : builtin_type,
  typeName : XmlName.qname option,
  value : primitive_val
}
```

An XDM 3.1 atomic item pairing its built-in type, optional user type name,
and primitive value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-atomic.builtin"></a>`builtin` | `builtin_type` |  |
| <a name="fld-atomic.typename"></a>`typeName` | `XmlName.qname option` |  |
| <a name="fld-atomic.value"></a>`value` | `primitive_val` |  |

### <a name="exn-casterror"></a>`CastError`

```sml
exception CastError of {code : string, message : string}
```

Raised on invalid lexical values, out-of-range casts, type errors or
date and duration arithmetic overflow.

Carries standard F&amp;O 3.1 error codes (`FORG0001`, `FOCA0001`..`FOCA0005`,
`FODT0001`, `FODT0002`, `XPTY0004`, `XPST0080`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-casterror.code"></a>`code` | `string` |  |
| <a name="fld-casterror.message"></a>`message` | `string` |  |

### <a name="val-builtinname"></a>`builtinName`

```sml
val builtinName : builtin_type -> string
```

`builtinName t` is the XML Schema local name of built-in type `t`.

**Example** `builtinName DateTimeStamp = "dateTimeStamp" andalso builtinName Id = "ID"`

### <a name="val-builtinfromname"></a>`builtinFromName`

```sml
val builtinFromName : string -> builtin_type option
```

`builtinFromName s` resolves XML Schema local name `s` to its [`builtin_type`](#type-builtin_type).

**Example** `builtinFromName "unsignedByte" = SOME UnsignedByte andalso builtinFromName "nope" = NONE`

### <a name="val-mkatomic"></a>`mkAtomic`

```sml
val mkAtomic : builtin_type * primitive_val -> atomic
```

`mkAtomic (t, v)` constructs an atomic value of type `t` with payload `v`.

Validates payload compatibility and integer subtype bounds.

**Raises** [`CastError`](#exn-casterror) if `v` does not match `t` or violates subtype bounds.

### <a name="val-issubtypeof"></a>`isSubtypeOf`

```sml
val isSubtypeOf : builtin_type * builtin_type -> bool
```

`isSubtypeOf (sub, sup)` is whether `sub` derives from `sup` in XSD 1.1.

**Example** `isSubtypeOf (UnsignedByte, Decimal) andalso isSubtypeOf (DateTimeStamp, DateTime) andalso not (isSubtypeOf (Float, Double))`

### <a name="val-castbuiltin"></a>`castBuiltin`

```sml
val castBuiltin : atomic * builtin_type -> atomic
```

`castBuiltin (a, target)` casts `a` to `target` per F&amp;O 3.1 section 19.

**Raises** [`CastError`](#exn-casterror) with standard F&amp;O error codes (`FORG0001`, `FOCA0001`,
`FOCA0002`, `FOCA0003`, `XPTY0004`, `XPST0080`) on failure.

**Example** `canonicalString (castBuiltin (parseLexical (DateTime, "2026-12-07T10:30:00Z"), Date)) = "2026-12-07Z"`

### <a name="val-parselexical"></a>`parseLexical`

```sml
val parseLexical : builtin_type * string -> atomic
```

`parseLexical (t, s)` parses lexical string `s` into built-in type `t`.

Applies XSD 1.1 whitespace facets and lexical/range constraints.

**Raises** [`CastError`](#exn-casterror) on invalid syntax or out-of-range values.

**Example** `canonicalString (parseLexical (DateTime, "2024-02-28T24:00:00Z")) = "2024-02-29T00:00:00Z"`

### <a name="val-canonicalstring"></a>`canonicalString`

```sml
val canonicalString : atomic -> string
```

`canonicalString a` formats `a` in XPath 3.1 canonical string form.

**Example** `canonicalString (parseLexical (HexBinary, "0aFf")) = "0AFF"`

### <a name="val-comparenumericexact"></a>`compareNumericExact`

```sml
val compareNumericExact : atomic * atomic -> order option
```

`compareNumericExact (a, b)` compares two numeric atomics by exact value.

Returns `NONE` if either argument is `NaN` or not numeric. Compares
floating-point values by exact IEEE 754 dyadic rational value against
arbitrary-precision integers and decimals.

**Example** `compareNumericExact (parseLexical (Integer, "9007199254740993"), parseLexical (Double, "9007199254740992.0e0")) = SOME GREATER`

### <a name="val-samekey"></a>`sameKey`

```sml
val sameKey : atomic * atomic -> bool
```

`sameKey (a, b)` is XPath 3.1 `op:same-key` equivalence for map keys.

Compares numerics by exact mathematical value (`NaN` equals `NaN`, `-0.0`
equals `0`), unifies string/`anyURI`/`untypedAtomic`, and never equates
timezoned with untimezoned date/time values.

**Example** `not (sameKey (parseLexical (Integer, "9007199254740993"), parseLexical (Double, "9007199254740992.0e0")))`

### <a name="val-comparesamekey"></a>`compareSameKey`

```sml
val compareSameKey : atomic * atomic -> order
```

`compareSameKey (a, b)` is a strict total ordering consistent with [`sameKey`](#val-samekey).

Returns `EQUAL` if and only if `sameKey (a, b)` is `true`.

### <a name="val-comparedates"></a>`compareDates`

```sml
val compareDates : date_time * date_time * int option -> order option
```

`compareDates (a, b, implicitTz)` compares two [`date_time`](#type-date_time) values.

When `implicitTz` is `SOME tz`, untimezoned values use `tz` (XPath 3.1).
When `NONE`, mixed timezoned/untimezoned comparisons follow XSD 1.1
section 3.3.7.4 partial order (`NONE` when within 14 hours).

### <a name="val-adddurationtodatetime"></a>`addDurationToDateTime`

```sml
val addDurationToDateTime : date_time * duration -> date_time
```

`addDurationToDateTime (dt, dur)` adds `dur` to `dt` per XSD 1.1 Appendix E.

Preserves `tzMinutes` and which calendar/time fields are present on `dt`.

### <a name="val-subdatetimes"></a>`subDateTimes`

```sml
val subDateTimes : date_time * date_time * int option -> duration
```

`subDateTimes (a, b, implicitTz)` returns the exact day-time duration `a - b`.

### <a name="val-adddurations"></a>`addDurations`

```sml
val addDurations : duration * duration -> duration
```

`addDurations (a, b)` returns componentwise sum `a + b`.

### <a name="val-subdurations"></a>`subDurations`

```sml
val subDurations : duration * duration -> duration
```

`subDurations (a, b)` returns componentwise difference `a - b`.

### <a name="val-mulduration"></a>`mulDuration`

```sml
val mulDuration : duration * real -> duration
```

`mulDuration (d, factor)` multiplies duration `d` by binary64 `factor`.

**Raises** [`CastError`](#exn-casterror) (`FOCA0005` on `NaN`, `FODT0002` on infinity).

### <a name="val-divduration"></a>`divDuration`

```sml
val divDuration : duration * real -> duration
```

`divDuration (d, divisor)` divides duration `d` by binary64 `divisor`.

**Raises** [`CastError`](#exn-casterror) (`FOCA0005` on `NaN`, `FODT0002` on zero).

### <a name="val-wsreplace"></a>`wsReplace`

```sml
val wsReplace : string -> string
```

`wsReplace s` applies XML Schema `whiteSpace="replace"` normalization,
mapping `#x9`, `#xA`, and `#xD` to `#x20`.

**Example** `wsReplace "a\tb\nc\rd" = "a b c d"`

### <a name="val-wscollapse"></a>`wsCollapse`

```sml
val wsCollapse : string -> string
```

`wsCollapse s` applies XML Schema `whiteSpace="collapse"` normalization,
replacing XML whitespace with `#x20`, collapsing runs, and trimming edges.

**Example** `wsCollapse "  a\t\n b  " = "a b"`

### <a name="val-negduration"></a>`negDuration`

```sml
val negDuration : duration -> duration
```

`negDuration d` negates both `months` and `seconds` of `d`.

---

<sub>Generated by runedoc from lib/xdm/xdm\_atomic\_sig.sml; do not edit.</sub>
