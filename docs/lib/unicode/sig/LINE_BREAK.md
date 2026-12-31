# signature LINE_BREAK

[Unicode](../README.md) &rsaquo; Text and terminals &rsaquo; **LINE_BREAK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/unicode/line\_break\_sig.sml](../../../../lib/unicode/line_break_sig.sml) |

## Synopsis

```sml
signature LINE_BREAK
structure LineBreak :> LINE_BREAK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LineBreak`](../str/LineBreak.md) |  | [lib/unicode/line\_break.sml](../../../../lib/unicode/line_break.sml) |

Unicode Line Breaking Algorithm (UAX \#14): `Line_Break` property values
and line-break opportunity classification over UTF-8 text.

The rules are those of the Annex for the version [`version`](#val-version) of Unicode; the
test data of that version (LineBreakTest.txt) passes.

## Interface

<pre>
signature LINE_BREAK =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-line_break_class">line_break_class</a> =
      <a href="#con-ai">AI</a> | <a href="#con-ak">AK</a> | <a href="#con-al">AL</a> | <a href="#con-ap">AP</a> | <a href="#con-as">AS</a> | <a href="#con-b2">B2</a> | <a href="#con-ba">BA</a> | <a href="#con-bb">BB</a> | <a href="#con-bk">BK</a> | <a href="#con-cb">CB</a> | <a href="#con-cj">CJ</a> | <a href="#con-cl">CL</a>
    | <a href="#con-cm">CM</a> | <a href="#con-cp">CP</a> | <a href="#con-cr">CR</a> | <a href="#con-eb">EB</a> | <a href="#con-em">EM</a> | <a href="#con-ex">EX</a> | <a href="#con-gl">GL</a> | <a href="#con-h2">H2</a> | <a href="#con-h3">H3</a> | <a href="#con-hh">HH</a> | <a href="#con-hl">HL</a> | <a href="#con-hy">HY</a>
    | <a href="#con-id">ID</a> | <a href="#con-in">IN</a> | <a href="#con-is">IS</a> | <a href="#con-jl">JL</a> | <a href="#con-jt">JT</a> | <a href="#con-jv">JV</a> | <a href="#con-lf">LF</a> | <a href="#con-nl">NL</a> | <a href="#con-ns">NS</a> | <a href="#con-nu">NU</a> | <a href="#con-op">OP</a> | <a href="#con-po">PO</a>
    | <a href="#con-pr">PR</a> | <a href="#con-qu">QU</a> | <a href="#con-ri">RI</a> | <a href="#con-sa">SA</a> | <a href="#con-sg">SG</a> | <a href="#con-sp">SP</a> | <a href="#con-sy">SY</a> | <a href="#con-vf">VF</a> | <a href="#con-vi">VI</a> | <a href="#con-wj">WJ</a> | <a href="#con-xx">XX</a> | <a href="#con-zw">ZW</a> | <a href="#con-zwj">ZWJ</a>
  datatype <a href="#type-break_kind">break_kind</a> =
      <a href="#con-breakmandatory">BreakMandatory</a>
    | <a href="#con-breakallowed">BreakAllowed</a>
    | <a href="#con-breakprohibited">BreakProhibited</a>
  val <a href="#val-linebreakclass">lineBreakClass</a> : int -&gt; line_break_class
  val <a href="#val-opportunities">opportunities</a> : string -&gt; (int * break_kind) vector
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The version of Unicode whose `Line_Break` table is embedded.

**Example** `LineBreak.version = "18.0.0"`

### <a name="type-line_break_class"></a>`line_break_class`

```sml
datatype line_break_class =
    AI | AK | AL | AP | AS | B2 | BA | BB | BK | CB | CJ | CL
  | CM | CP | CR | EB | EM | EX | GL | H2 | H3 | HH | HL | HY
  | ID | IN | IS | JL | JT | JV | LF | NL | NS | NU | OP | PO
  | PR | QU | RI | SA | SG | SP | SY | VF | VI | WJ | XX | ZW | ZWJ
```

Unicode `Line_Break` property values (UAX \#14 / UAX \#44).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ai"></a>`AI` |  |  |
| <a name="con-ak"></a>`AK` |  |  |
| <a name="con-al"></a>`AL` |  |  |
| <a name="con-ap"></a>`AP` |  |  |
| <a name="con-as"></a>`AS` |  |  |
| <a name="con-b2"></a>`B2` |  |  |
| <a name="con-ba"></a>`BA` |  |  |
| <a name="con-bb"></a>`BB` |  |  |
| <a name="con-bk"></a>`BK` |  |  |
| <a name="con-cb"></a>`CB` |  |  |
| <a name="con-cj"></a>`CJ` |  |  |
| <a name="con-cl"></a>`CL` |  |  |
| <a name="con-cm"></a>`CM` |  |  |
| <a name="con-cp"></a>`CP` |  |  |
| <a name="con-cr"></a>`CR` |  |  |
| <a name="con-eb"></a>`EB` |  |  |
| <a name="con-em"></a>`EM` |  |  |
| <a name="con-ex"></a>`EX` |  |  |
| <a name="con-gl"></a>`GL` |  |  |
| <a name="con-h2"></a>`H2` |  |  |
| <a name="con-h3"></a>`H3` |  |  |
| <a name="con-hh"></a>`HH` |  |  |
| <a name="con-hl"></a>`HL` |  |  |
| <a name="con-hy"></a>`HY` |  |  |
| <a name="con-id"></a>`ID` |  |  |
| <a name="con-in"></a>`IN` |  |  |
| <a name="con-is"></a>`IS` |  |  |
| <a name="con-jl"></a>`JL` |  |  |
| <a name="con-jt"></a>`JT` |  |  |
| <a name="con-jv"></a>`JV` |  |  |
| <a name="con-lf"></a>`LF` |  |  |
| <a name="con-nl"></a>`NL` |  |  |
| <a name="con-ns"></a>`NS` |  |  |
| <a name="con-nu"></a>`NU` |  |  |
| <a name="con-op"></a>`OP` |  |  |
| <a name="con-po"></a>`PO` |  |  |
| <a name="con-pr"></a>`PR` |  |  |
| <a name="con-qu"></a>`QU` |  |  |
| <a name="con-ri"></a>`RI` |  |  |
| <a name="con-sa"></a>`SA` |  |  |
| <a name="con-sg"></a>`SG` |  |  |
| <a name="con-sp"></a>`SP` |  |  |
| <a name="con-sy"></a>`SY` |  |  |
| <a name="con-vf"></a>`VF` |  |  |
| <a name="con-vi"></a>`VI` |  |  |
| <a name="con-wj"></a>`WJ` |  |  |
| <a name="con-xx"></a>`XX` |  |  |
| <a name="con-zw"></a>`ZW` |  |  |
| <a name="con-zwj"></a>`ZWJ` |  |  |

### <a name="type-break_kind"></a>`break_kind`

```sml
datatype break_kind =
    BreakMandatory
  | BreakAllowed
  | BreakProhibited
```

Line-break opportunity classification at a byte boundary.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-breakmandatory"></a>`BreakMandatory` |  | Mandatory line break (BK, CR, LF, NL, or end of text). |
| <a name="con-breakallowed"></a>`BreakAllowed` |  | Permissible soft line-wrap opportunity. |
| <a name="con-breakprohibited"></a>`BreakProhibited` |  | Line break is prohibited at this boundary. |

### <a name="val-linebreakclass"></a>`lineBreakClass`

```sml
val lineBreakClass : int -> line_break_class
```

`lineBreakClass cp` returns the Unicode `Line_Break` property of `cp`
([`XX`](#con-xx) outside `0..0x10FFFF`).

**Example** `LineBreak.lineBreakClass 0x20 = LineBreak.SP andalso LineBreak.lineBreakClass 0x2010 = LineBreak.HH`

### <a name="val-opportunities"></a>`opportunities`

```sml
val opportunities : string -> (int * break_kind) vector
```

`opportunities s` returns `(endByte, break_kind)` for every UTF-8 character
boundary in `s`.

**Example** `Vector.length (LineBreak.opportunities "a b") = 3`

---

<sub>Generated by runedoc from lib/unicode/line\_break\_sig.sml; do not edit.</sub>
