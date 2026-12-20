# signature CORE_PRIM

[Haskell front end](../README.md) &rsaquo; Compiler and languages &rsaquo; **CORE_PRIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/language/haskell/coreprim\_sig.sml](../../../../../lib/language/haskell/coreprim_sig.sml) |

## Synopsis

```sml
signature CORE_PRIM
structure CorePrim : CORE_PRIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CorePrim`](../str/CorePrim.md) | The primitives of Core, their types written as Core text (coreprim\_sig.sml). | [lib/language/haskell/coreprim.sml](../../../../../lib/language/haskell/coreprim.sml) |

The primitives of Core (the haskell98 roadmap, D26): what Core can do
that is not a function of Core, each with its type. An argument a
primitive reads is evaluated, `!T`; one it may leave suspended, a
function or a value it stores, is lazy. A primitive that does I/O takes
the state token and gives it back, so that its order is its data's.

They are Rune's primitives where Mid has one of the same name, and do
what it does: `int_add` raises [`Overflow`](../../../basis/sig/GENERAL.md#exn-overflow) past [`Int`](../../../basis/str/Int.md)'s range, as
[`Int.+`](../../../basis/sig/INTEGER.md#val-op-plus) does, `int_add_wrap` gives the sum modulo 2^63, as Mid's
`int_add_wrap` does, and a division by zero raises [`Div`](../../../basis/sig/GENERAL.md#exn-div). Core to Mid
lowers each; the Core interpreter runs each (CoreInterp).

## Interface

<pre>
signature CORE_PRIM =
sig
  type <a href="#type-prim">prim</a> = {<a href="#fld-prim.name">name</a> : string, <a href="#fld-prim.ty">ty</a> : Core.ty, <a href="#fld-prim.doc">doc</a> : string}
  val <a href="#val-prims">prims</a> : prim list
  val <a href="#val-find">find</a> : string -&gt; prim option
  val <a href="#val-wrap">wrap</a> : IntInf.int -&gt; int
  val <a href="#val-intwrapping">intWrapping</a> : string -&gt; (int * int -&gt; int) option
  val <a href="#val-families">families</a> : CorePrimFamily.family list
  val <a href="#val-familyof">familyOf</a> : string -&gt; (CorePrimFamily.family * CorePrimFamily.prim) option
  val <a href="#val-exnkinds">exnKinds</a> : string list
end
</pre>

### <a name="type-prim"></a>`prim`

```sml
type prim = {name : string, ty : Core.ty, doc : string}
```

A primitive: its name, its type in Core, and what it does.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prim.name"></a>`name` | `string` |  |
| <a name="fld-prim.ty"></a>`ty` | `Core.ty` |  |
| <a name="fld-prim.doc"></a>`doc` | `string` |  |

### <a name="val-prims"></a>`prims`

```sml
val prims : prim list
```

[`prims`](#val-prims) is every primitive, in the order of this list:

- on [`Int`](../../../basis/str/Int.md): `int_add`, `int_sub`, `int_mul`, `int_quot`, `int_rem`,
  `int_div`, `int_mod`, `int_neg`, and the comparisons `int_eq`,
  `int_ne`, `int_lt`, `int_le`, `int_gt`, `int_ge`;
- on [`Int`](../../../basis/str/Int.md) modulo 2^63, its 63 bits in two's complement, which the
  Prelude's [`Int`](../../../basis/str/Int.md) is over (the haskell2010 roadmap's D21 and D22):
  `int_add_wrap`, `int_sub_wrap`, `int_mul_wrap`, `int_quot_wrap`,
  `int_div_wrap`, `int_neg_wrap`, `int_abs_wrap` and
  `integer_to_int_wrap`, none raising [`Overflow`](../../../basis/sig/GENERAL.md#exn-overflow); and the bits,
  `int_andb`, `int_orb`, `int_xorb`, `int_notb`, `int_lsl`, `int_lsr`
  and `int_asr`;
- on [`Word`](../../../basis/str/Word.md), Mid's 63-bit word, and [`Word64`](../../../basis/str/Word64.md), Mid's Word64.word,
  modulo 2^63 and 2^64 (the haskell2010 roadmap's D22): `word_add`,
  `word_sub`, `word_mul`, `word_div`, `word_mod` (unsigned),
  `word_andb`, `word_orb`, `word_xorb`, `word_neg`, `word_notb`,
  `word_eq` to `word_ge`, `word_lsl`, `word_lsr`, `word_from_int`
  and `word_to_int_x`; `word64_add` to `word64_ge` the same, and
  `word64_lsl`, `word64_lsr`, `word64_asr` (a count a Word),
  `word64_from_int`, `word64_to_int`, `word64_to_int_x`; and of a
  Word64's bits read signed, Data.Int's Int64, `int64_lt` to
  `int64_ge`, `int64_quot`, `int64_rem`, `int64_div` and `int64_mod`;
- on `Integer`: the same, `integer_add` to `integer_ge`, and
  `integer_from_int`, `integer_to_int`;
- on [`Char`](../../../basis/str/Char.md): `char_ord`, `char_chr`, and `char_eq` to `char_ge`;
- on `Double`: `double_add`, `double_sub`, `double_mul`, `double_div`,
  `double_neg`, `double_eq` to `double_ge`, `double_from_int` and
  `double_to_str`; then the elementary functions `double_sqrt`,
  `double_exp`, `double_log`, `double_sin`, `double_cos`, `double_tan`,
  `double_atan`, `double_sinh`, `double_cosh`, `double_tanh` and
  `double_atan2`; the conversions to [`Int`](../../../basis/str/Int.md) `double_truncate`,
  `double_round` (to even at a half), `double_ceiling`, `double_floor`;
  the classes `double_is_nan`, `double_is_infinite`,
  `double_is_negative_zero`, `double_is_denormalized`;
  `double_decode` and `double_encode`, a mantissa of 53 bits; and
  `double_pow`;
- on `Float`, a `Double` that binary32 represents, every result of
  arithmetic rounded to binary32 by Mid's `real_to_single` (D23):
  `float_add`, `float_sub`, `float_mul`, `float_div`, `float_neg`,
  `float_eq` to `float_ge`, `float_from_int`, `float_from_double`,
  `float_to_double`, `float_to_str`, and the functions of `Double`
  from the elementary ones on, `float_sqrt` to `float_encode`, a
  mantissa of 24 bits;
- on `Str`: `str_size`, `str_byte`, `str_concat`, `str_from_char`,
  `str_extract`, `str_eq`;
- on `Arr a`, an array of cells each holding a value, unforced, as
  `Ref a` does one: `arr_new`, `arr_set`, `arr_read`, `arr_get`,
  `arr_size`;
- on a data type, an enumeration's tags, by which rhc derives its Eq,
  Ord, Enum and Ix (the haskell2010 roadmap's D42): `con_tag`, the
  position of a value's constructor among its type's, from 0, Mid's
  `tag`; and `tag_con`, the constructor at a position, of a type whose
  constructors take no field, a table of them in Mid;
- `stable_cast`, a value as one of another type, unchanged, Mid's
  `unsafe_cast`: Foreign.StablePtr's table holds each value in a box
  at `()`'s type, and gives it back at its own (the haskell2010
  roadmap's D30, M16);
- I/O: `print_str`, `print_err`, `exit`; the handles of files, 0 to 2
  standard input, output and error, `h_open`, `h_close`, `h_read`,
  `h_write`, `h_flush`, `h_error`; `interleave`, which defers an
  action until its value is forced (D25's one interleaving
  primitive); `ref_new`, `ref_get`, `ref_set`, `real_world`;
  `sel_mark`, which marks a pattern binding's selector for the
  collector (the roadmap's D17, C: Wadler's rule);
- exceptions: `raise`, `raise_io`, `exn_error`, `exn_io`, `exn_io_full`,
  `exn_io_code`, `exn_io_file`, `exn_io_handle`, `exn_pattern`,
  `exn_kind`, `exn_name`, `exn_message` and `catch`;
- then each family's, in the order of [`families`](#val-families).

### <a name="val-find"></a>`find`

```sml
val find : string -> prim option
```

`find name` is the primitive called `name`, if there is one.

### <a name="val-wrap"></a>`wrap`

```sml
val wrap : IntInf.int -> int
```

`wrap i` is the Int of `i` modulo 2^63: its low bits in two's
complement, as `integer_to_int_wrap` gives them.

### <a name="val-intwrapping"></a>`intWrapping`

```sml
val intWrapping : string -> (int * int -> int) option
```

`intWrapping name` is what the primitive `name` of Int modulo 2^63, or
of its bits, gives of two Ints.

The second is ignored by a primitive of one, `int_neg_wrap`,
`int_abs_wrap` and `int_notb`. It is what the Core interpreter runs and
constant folding folds, as Mid's primitives of the same names do: a
shift's count of 63 or more, or a negative one, shifts every bit out,
and a division by 0 raises Div. NONE for any other primitive.

### <a name="val-families"></a>`families`

```sml
val families : CorePrimFamily.family list
```

[`families`](#val-families) is the families of primitives (CORE\_PRIM\_FAMILY), each of a
file of its own.

[`prims`](#val-prims) lists their primitives after its own: the IO library's
handles and the system's errors (CorePrimIo), and the operating
system's file system, process, clock and randomness, which Directory,
System, Time, CPUTime and Random read (CorePrimSys), and Haskell
2010's foreign calls (CorePrimFfi).

### <a name="val-familyof"></a>`familyOf`

```sml
val familyOf : string -> (CorePrimFamily.family * CorePrimFamily.prim) option
```

`familyOf name` is the family of the primitive called `name` and the
primitive, where a family has it.

### <a name="val-exnkinds"></a>`exnKinds`

```sml
val exnKinds : string list
```

[`exnKinds`](#val-exnkinds) is the kinds of exception, by the number `exn_kind` gives.

They are `ErrorCall`, `IOError`, `PatternMatchFail`, `NonTermination`
(a suspension forced again under its own evaluation), [`Div`](../../../basis/sig/GENERAL.md#exn-div), [`Overflow`](../../../basis/sig/GENERAL.md#exn-overflow),
[`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript), [`Chr`](../../../basis/sig/GENERAL.md#exn-chr) and [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) (a NaN made an [`Int`](../../../basis/str/Int.md)).

---

<sub>Generated by runedoc from lib/language/haskell/coreprim\_sig.sml; do not edit.</sub>
