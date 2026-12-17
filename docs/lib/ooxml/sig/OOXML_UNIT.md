# signature OOXML_UNIT

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_UNIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_unit\_sig.sml](../../../../lib/ooxml/ooxml_unit_sig.sml) |

## Synopsis

```sml
signature OOXML_UNIT
structure OoxmlUnit :> OOXML_UNIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlUnit`](../str/OoxmlUnit.md) | Exact typed OOXML measurement, coordinate, percentage, and angle codecs (docs/plans/lib/ooxml.md, M4). | [lib/ooxml/ooxml\_unit.sml](../../../../lib/ooxml/ooxml_unit.sml) |

Exact typed OOXML measurement, coordinate, percentage, and angle codecs.
1 inch = 914400 EMU = 72 pt = 1440 twips (dxa) = 144 half-points.

## Interface

<pre>
signature OOXML_UNIT =
sig
  type <a href="#type-emu">emu</a> = IntInf.int
  type <a href="#type-twip">twip</a> = IntInf.int
  val <a href="#val-emuperinch">emuPerInch</a> : emu
  val <a href="#val-emuperpt">emuPerPt</a> : emu
  val <a href="#val-emupercm">emuPerCm</a> : emu
  val <a href="#val-emupermm">emuPerMm</a> : emu
  val <a href="#val-emupertwip">emuPerTwip</a> : emu
  val <a href="#val-pttoemu">ptToEmu</a> : real -&gt; emu
  val <a href="#val-emutopt">emuToPt</a> : emu -&gt; real
  val <a href="#val-inchtoemu">inchToEmu</a> : real -&gt; emu
  val <a href="#val-emutoinch">emuToInch</a> : emu -&gt; real
  val <a href="#val-mmtoemu">mmToEmu</a> : real -&gt; emu
  val <a href="#val-emutomm">emuToMm</a> : emu -&gt; real
  val <a href="#val-twiptoemu">twipToEmu</a> : twip -&gt; emu
  val <a href="#val-emutotwip">emuToTwip</a> : emu -&gt; twip
  val <a href="#val-halfpttopt">halfPtToPt</a> : int -&gt; real
  val <a href="#val-pttohalfpt">ptToHalfPt</a> : real -&gt; int
  val <a href="#val-degtoangle60000">degToAngle60000</a> : real -&gt; IntInf.int
  val <a href="#val-angle60000todeg">angle60000ToDeg</a> : IntInf.int -&gt; real
  val <a href="#val-fractopct1000">fracToPct1000</a> : real -&gt; IntInf.int
  val <a href="#val-pct1000tofrac">pct1000ToFrac</a> : IntInf.int -&gt; real
  val <a href="#val-parseuniversalmeasure">parseUniversalMeasure</a> : string -&gt; emu option
  val <a href="#val-parseonoff">parseOnOff</a> : string -&gt; bool option
  val <a href="#val-formatonoff">formatOnOff</a> : OoxmlNs.conformance -&gt; bool -&gt; string
end
</pre>

### <a name="type-emu"></a>`emu`

```sml
type emu = IntInf.int
```

English Metric Units (`1 inch = 914400 EMU`).

### <a name="type-twip"></a>`twip`

```sml
type twip = IntInf.int
```

Twentieths of a typographic point (`1 pt = 20 twips`, `1 twip = 635 EMU`).

### <a name="val-emuperinch"></a>`emuPerInch`

```sml
val emuPerInch : emu
```

English Metric Units per inch (`914400`).

### <a name="val-emuperpt"></a>`emuPerPt`

```sml
val emuPerPt : emu
```

English Metric Units per typographic point (`12700`).

### <a name="val-emupercm"></a>`emuPerCm`

```sml
val emuPerCm : emu
```

English Metric Units per centimeter (`360000`).

### <a name="val-emupermm"></a>`emuPerMm`

```sml
val emuPerMm : emu
```

English Metric Units per millimeter (`36000`).

### <a name="val-emupertwip"></a>`emuPerTwip`

```sml
val emuPerTwip : emu
```

English Metric Units per twip (`635`).

### <a name="val-pttoemu"></a>`ptToEmu`

```sml
val ptToEmu : real -> emu
```

`ptToEmu pt` converts typographic points `pt` to EMU.

### <a name="val-emutopt"></a>`emuToPt`

```sml
val emuToPt : emu -> real
```

`emuToPt e` converts EMU `e` to typographic points.

### <a name="val-inchtoemu"></a>`inchToEmu`

```sml
val inchToEmu : real -> emu
```

`inchToEmu i` converts inches `i` to EMU.

### <a name="val-emutoinch"></a>`emuToInch`

```sml
val emuToInch : emu -> real
```

`emuToInch e` converts EMU `e` to inches.

### <a name="val-mmtoemu"></a>`mmToEmu`

```sml
val mmToEmu : real -> emu
```

`mmToEmu m` converts millimeters `m` to EMU.

### <a name="val-emutomm"></a>`emuToMm`

```sml
val emuToMm : emu -> real
```

`emuToMm e` converts EMU `e` to millimeters.

### <a name="val-twiptoemu"></a>`twipToEmu`

```sml
val twipToEmu : twip -> emu
```

`twipToEmu tw` converts twips `tw` to EMU.

### <a name="val-emutotwip"></a>`emuToTwip`

```sml
val emuToTwip : emu -> twip
```

`emuToTwip e` converts EMU `e` to twips.

### <a name="val-halfpttopt"></a>`halfPtToPt`

```sml
val halfPtToPt : int -> real
```

`halfPtToPt hp` converts WordprocessingML half-points `hp` to points.

### <a name="val-pttohalfpt"></a>`ptToHalfPt`

```sml
val ptToHalfPt : real -> int
```

`ptToHalfPt pt` converts points `pt` to WordprocessingML half-points.

### <a name="val-degtoangle60000"></a>`degToAngle60000`

```sml
val degToAngle60000 : real -> IntInf.int
```

`degToAngle60000 deg` converts degrees `deg` to DrawingML `1/60000`\-degree angle units.

### <a name="val-angle60000todeg"></a>`angle60000ToDeg`

```sml
val angle60000ToDeg : IntInf.int -> real
```

`angle60000ToDeg a` converts DrawingML `1/60000`\-degree angle units `a` to degrees.

### <a name="val-fractopct1000"></a>`fracToPct1000`

```sml
val fracToPct1000 : real -> IntInf.int
```

`fracToPct1000 f` converts a fraction `f` (`1.0` \= 100%) to DrawingML `1/1000`\-percent units.

### <a name="val-pct1000tofrac"></a>`pct1000ToFrac`

```sml
val pct1000ToFrac : IntInf.int -> real
```

`pct1000ToFrac p` converts DrawingML `1/1000`\-percent units `p` to a fraction.

### <a name="val-parseuniversalmeasure"></a>`parseUniversalMeasure`

```sml
val parseUniversalMeasure : string -> emu option
```

`parseUniversalMeasure s` parses `ST_UniversalMeasure` (e.g. `"12.5pt"`, `"1.5in"`, `"20mm"`) to EMU.

**Example** `parseUniversalMeasure "1in" = SOME emuPerInch`

### <a name="val-parseonoff"></a>`parseOnOff`

```sml
val parseOnOff : string -> bool option
```

`parseOnOff s` parses `ST_OnOff` across Transitional (`"1"`/`"0"`/`"true"`/`"false"`/`"on"`/`"off"`) and Strict (`"true"`/`"false"`).

**Example** `parseOnOff "1" = SOME true andalso parseOnOff "false" = SOME false`

### <a name="val-formatonoff"></a>`formatOnOff`

```sml
val formatOnOff : OoxmlNs.conformance -> bool -> string
```

`formatOnOff conf b` formats `b` for conformance class `conf`.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_unit\_sig.sml; do not edit.</sub>
