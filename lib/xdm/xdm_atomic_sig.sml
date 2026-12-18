(* XML Schema 1.1 Part 2 built-in atomic types, 7-property date/time and
   duration arithmetic, F&O 3.1 casting, and exact `op:same-key` equality.

   Supports all 46 XSD 1.1 built-in atomic types including `xs:dateTimeStamp`
   and year `0000` in the proleptic Gregorian calendar, `24:00:00` rollover,
   XSD 1.1 Appendix E duration addition, the full F&O 3.1 section 19 cast
   matrix, and exact rational comparison across integer, decimal, float and
   double values.

   Area: XML and Web *)
signature XDM_ATOMIC =
sig
  (* The XML Schema namespace URI (`"http://www.w3.org/2001/XMLSchema"`).

     Example: `xsNamespace = "http://www.w3.org/2001/XMLSchema"` *)
  val xsNamespace : string

  (* Exact 7-property XSD 1.1 date/time value.

     `tzMinutes` is `NONE` for untimezoned values or `SOME m` with
     `~840 <= m <= 840`. *)
  type date_time = {
    year : IntInf.int option,
    month : int option,
    day : int option,
    hour : int option,
    minute : int option,
    second : XdmDecimal.decimal option,
    tzMinutes : int option
  }

  (* Normalized XSD 1.1 duration split into integer months and exact seconds. *)
  type duration = {
    months : IntInf.int,
    seconds : XdmDecimal.decimal
  }

  (* All 46 XML Schema 1.1 built-in atomic types. *)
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

  (* Underlying primitive value payload of an XDM 3.1 atomic value. *)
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

  (* An XDM 3.1 atomic item pairing its built-in type, optional user type name,
     and primitive value. *)
  type atomic = {
    builtin : builtin_type,
    typeName : XmlName.qname option,
    value : primitive_val
  }

  (* Raised on invalid lexical values, out-of-range casts, type errors or
     date and duration arithmetic overflow.

     Carries standard F&O 3.1 error codes (`FORG0001`, `FOCA0001`..`FOCA0005`,
     `FODT0001`, `FODT0002`, `XPTY0004`, `XPST0080`). *)
  exception CastError of {code : string, message : string}

  (* `builtinName t` is the XML Schema local name of built-in type `t`.

     Example: `builtinName DateTimeStamp = "dateTimeStamp" andalso builtinName Id = "ID"` *)
  val builtinName : builtin_type -> string

  (* `builtinFromName s` resolves XML Schema local name `s` to its `builtin_type`.

     Example: `builtinFromName "unsignedByte" = SOME UnsignedByte andalso builtinFromName "nope" = NONE` *)
  val builtinFromName : string -> builtin_type option

  (* `mkAtomic (t, v)` constructs an atomic value of type `t` with payload `v`.

     Validates payload compatibility and integer subtype bounds.

     Raises: `CastError` if `v` does not match `t` or violates subtype bounds. *)
  val mkAtomic : builtin_type * primitive_val -> atomic

  (* `isSubtypeOf (sub, sup)` is whether `sub` derives from `sup` in XSD 1.1.

     Example: `isSubtypeOf (UnsignedByte, Decimal) andalso isSubtypeOf (DateTimeStamp, DateTime) andalso not (isSubtypeOf (Float, Double))` *)
  val isSubtypeOf : builtin_type * builtin_type -> bool

  (* `castBuiltin (a, target)` casts `a` to `target` per F&O 3.1 section 19.

     Raises: `CastError` with standard F&O error codes (`FORG0001`, `FOCA0001`,
     `FOCA0002`, `FOCA0003`, `XPTY0004`, `XPST0080`) on failure.

     Example: `canonicalString (castBuiltin (parseLexical (DateTime, "2026-12-07T10:30:00Z"), Date)) = "2026-12-07Z"` *)
  val castBuiltin : atomic * builtin_type -> atomic

  (* `parseLexical (t, s)` parses lexical string `s` into built-in type `t`.

     Applies XSD 1.1 whitespace facets and lexical/range constraints.

     Raises: `CastError` on invalid syntax or out-of-range values.

     Example: `canonicalString (parseLexical (DateTime, "2024-02-28T24:00:00Z")) = "2024-02-29T00:00:00Z"` *)
  val parseLexical : builtin_type * string -> atomic

  (* `canonicalString a` formats `a` in XPath 3.1 canonical string form.

     Example: `canonicalString (parseLexical (HexBinary, "0aFf")) = "0AFF"` *)
  val canonicalString : atomic -> string

  (* `compareNumericExact (a, b)` compares two numeric atomics by exact value.

     Returns `NONE` if either argument is `NaN` or not numeric. Compares
     floating-point values by exact IEEE 754 dyadic rational value against
     arbitrary-precision integers and decimals.

     Example: `compareNumericExact (parseLexical (Integer, "9007199254740993"), parseLexical (Double, "9007199254740992.0e0")) = SOME GREATER` *)
  val compareNumericExact : atomic * atomic -> order option

  (* `sameKey (a, b)` is XPath 3.1 `op:same-key` equivalence for map keys.

     Compares numerics by exact mathematical value (`NaN` equals `NaN`, `-0.0`
     equals `0`), unifies string/`anyURI`/`untypedAtomic`, and never equates
     timezoned with untimezoned date/time values.

     Example: `not (sameKey (parseLexical (Integer, "9007199254740993"), parseLexical (Double, "9007199254740992.0e0")))` *)
  val sameKey : atomic * atomic -> bool

  (* `compareSameKey (a, b)` is a strict total ordering consistent with `sameKey`.

     Returns `EQUAL` if and only if `sameKey (a, b)` is `true`. *)
  val compareSameKey : atomic * atomic -> order

  (* `compareDates (a, b, implicitTz)` compares two `date_time` values.

     When `implicitTz` is `SOME tz`, untimezoned values use `tz` (XPath 3.1).
     When `NONE`, mixed timezoned/untimezoned comparisons follow XSD 1.1
     section 3.3.7.4 partial order (`NONE` when within 14 hours). *)
  val compareDates : date_time * date_time * int option -> order option

  (* `addDurationToDateTime (dt, dur)` adds `dur` to `dt` per XSD 1.1 Appendix E.

     Preserves `tzMinutes` and which calendar/time fields are present on `dt`. *)
  val addDurationToDateTime : date_time * duration -> date_time

  (* `subDateTimes (a, b, implicitTz)` returns the exact day-time duration `a - b`. *)
  val subDateTimes : date_time * date_time * int option -> duration

  (* `addDurations (a, b)` returns componentwise sum `a + b`. *)
  val addDurations : duration * duration -> duration

  (* `subDurations (a, b)` returns componentwise difference `a - b`. *)
  val subDurations : duration * duration -> duration

  (* `mulDuration (d, factor)` multiplies duration `d` by binary64 `factor`.

     Raises: `CastError` (`FOCA0005` on `NaN`, `FODT0002` on infinity). *)
  val mulDuration : duration * real -> duration

  (* `divDuration (d, divisor)` divides duration `d` by binary64 `divisor`.

     Raises: `CastError` (`FOCA0005` on `NaN`, `FODT0002` on zero). *)
  val divDuration : duration * real -> duration

  (* `wsReplace s` applies XML Schema `whiteSpace="replace"` normalization,
     mapping `#x9`, `#xA`, and `#xD` to `#x20`.

     Example: `wsReplace "a\tb\nc\rd" = "a b c d"` *)
  val wsReplace : string -> string

  (* `wsCollapse s` applies XML Schema `whiteSpace="collapse"` normalization,
     replacing XML whitespace with `#x20`, collapsing runs, and trimming edges.

     Example: `wsCollapse "  a\t\n b  " = "a b"` *)
  val wsCollapse : string -> string

  (* `negDuration d` negates both `months` and `seconds` of `d`. *)
  val negDuration : duration -> duration
end
