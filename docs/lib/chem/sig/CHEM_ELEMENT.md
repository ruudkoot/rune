# signature CHEM_ELEMENT

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_ELEMENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_element\_sig.sml](../../../../lib/chem/chem_element_sig.sml) |

## Synopsis

```sml
signature CHEM_ELEMENT
structure ChemElement :> CHEM_ELEMENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemElement`](../str/ChemElement.md) | IUPAC periodic table, isotopes, and isotopic envelope calculations. | [lib/chem/chem\_element.sml](../../../../lib/chem/chem_element.sml) |

IUPAC periodic table (Z = 0..118), CIAAW/AME2020 isotope masses and
natural abundances, radii, electronegativities, CPK colors, Hill formulas,
and exact polynomial-convolution isotopic envelopes.

## Interface

<pre>
signature CHEM_ELEMENT =
sig
  type <a href="#type-isotope">isotope</a> = {
    <a href="#fld-isotope.massnumber">massNumber</a> : int,
    <a href="#fld-isotope.mass">mass</a> : real,
    <a href="#fld-isotope.abundance">abundance</a> : real
  }
  type <a href="#type-element">element</a> = {
    <a href="#fld-element.atomicnum">atomicNum</a> : int,
    <a href="#fld-element.symbol">symbol</a> : string,
    <a href="#fld-element.name">name</a> : string,
    <a href="#fld-element.atomicweight">atomicWeight</a> : real,
    <a href="#fld-element.exactmass">exactMass</a> : real,
    <a href="#fld-element.covalentradius">covalentRadius</a> : real,
    <a href="#fld-element.vdwradius">vdwRadius</a> : real,
    <a href="#fld-element.electronegativity">electronegativity</a> : real option,
    <a href="#fld-element.defaultvalences">defaultValences</a> : int list,
    <a href="#fld-element.cpkrgb">cpkRgb</a> : Word8.word * Word8.word * Word8.word,
    <a href="#fld-element.group">group</a> : int option,
    <a href="#fld-element.period">period</a> : int,
    <a href="#fld-element.isotopes">isotopes</a> : isotope list
  }
  type <a href="#type-formula_counts">formula_counts</a> = (int * int) list
  val <a href="#val-maxatomicnum">maxAtomicNum</a> : int
  val <a href="#val-byatomicnum">byAtomicNum</a> : int -&gt; element option
  val <a href="#val-bysymbol">bySymbol</a> : string -&gt; element option
  val <a href="#val-byname">byName</a> : string -&gt; element option
  val <a href="#val-get">get</a> : int -&gt; element
  val <a href="#val-symbol">symbol</a> : int -&gt; string
  val <a href="#val-atomicweight">atomicWeight</a> : int -&gt; real
  val <a href="#val-monoisotopicmass">monoisotopicMass</a> : int -&gt; real
  val <a href="#val-isotopemass">isotopeMass</a> : int * int -&gt; real option
  val <a href="#val-covalentradius">covalentRadius</a> : int -&gt; real
  val <a href="#val-vdwradius">vdwRadius</a> : int -&gt; real
  val <a href="#val-electronegativity">electronegativity</a> : int -&gt; real option
  val <a href="#val-defaultvalences">defaultValences</a> : int -&gt; int list
  val <a href="#val-cpkcolor">cpkColor</a> : int -&gt; Word8.word * Word8.word * Word8.word
  val <a href="#val-allelements">allElements</a> : unit -&gt; element list
  val <a href="#val-hillformula">hillFormula</a> : formula_counts -&gt; string
  val <a href="#val-exactmass">exactMass</a> : formula_counts -&gt; real
  val <a href="#val-averagemass">averageMass</a> : formula_counts -&gt; real
  val <a href="#val-isotopicenvelope">isotopicEnvelope</a> : {<a href="#fld-isotopicenvelope.threshold">threshold</a> : real, <a href="#fld-isotopicenvelope.resolution">resolution</a> : real} -&gt; formula_counts -&gt; (real * real) list
end
</pre>

### <a name="type-isotope"></a>`isotope`

```sml
type isotope = {
  massNumber : int,
  mass : real,
  abundance : real
}
```

A single nuclide entry with integer mass number, exact atomic mass (Da), and natural fractional abundance in `[0.0, 1.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotope.massnumber"></a>`massNumber` | `int` |  |
| <a name="fld-isotope.mass"></a>`mass` | `real` |  |
| <a name="fld-isotope.abundance"></a>`abundance` | `real` |  |

### <a name="type-element"></a>`element`

```sml
type element = {
  atomicNum : int,
  symbol : string,
  name : string,
  atomicWeight : real,
  exactMass : real,
  covalentRadius : real,
  vdwRadius : real,
  electronegativity : real option,
  defaultValences : int list,
  cpkRgb : Word8.word * Word8.word * Word8.word,
  group : int option,
  period : int,
  isotopes : isotope list
}
```

Full chemical element record for atomic numbers `0 .. 118` (`0` is dummy `"*"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element.atomicnum"></a>`atomicNum` | `int` |  |
| <a name="fld-element.symbol"></a>`symbol` | `string` |  |
| <a name="fld-element.name"></a>`name` | `string` |  |
| <a name="fld-element.atomicweight"></a>`atomicWeight` | `real` |  |
| <a name="fld-element.exactmass"></a>`exactMass` | `real` |  |
| <a name="fld-element.covalentradius"></a>`covalentRadius` | `real` |  |
| <a name="fld-element.vdwradius"></a>`vdwRadius` | `real` |  |
| <a name="fld-element.electronegativity"></a>`electronegativity` | `real option` |  |
| <a name="fld-element.defaultvalences"></a>`defaultValences` | `int list` |  |
| <a name="fld-element.cpkrgb"></a>`cpkRgb` | `Word8.word * Word8.word * Word8.word` |  |
| <a name="fld-element.group"></a>`group` | `int option` |  |
| <a name="fld-element.period"></a>`period` | `int` |  |
| <a name="fld-element.isotopes"></a>`isotopes` | `isotope list` |  |

### <a name="type-formula_counts"></a>`formula_counts`

```sml
type formula_counts = (int * int) list
```

Molecular composition as `(atomicNum, count)` pairs.

### <a name="val-maxatomicnum"></a>`maxAtomicNum`

```sml
val maxAtomicNum : int
```

Highest supported atomic number (`118`, Oganesson).

**Example** `maxAtomicNum = 118`

### <a name="val-byatomicnum"></a>`byAtomicNum`

```sml
val byAtomicNum : int -> element option
```

`byAtomicNum z` returns `SOME elem` for `0 <= z <= 118`, or `NONE` if out of range.

**Example** `Option.map #symbol (byAtomicNum 6) = SOME "C"`

### <a name="val-bysymbol"></a>`bySymbol`

```sml
val bySymbol : string -> element option
```

`bySymbol sym` looks up an element by its symbol (case-insensitive, `"*"` for `0`).

**Example** `Option.map #atomicNum (bySymbol "Fe") = SOME 26`

### <a name="val-byname"></a>`byName`

```sml
val byName : string -> element option
```

`byName name` looks up an element by its IUPAC English name (case-insensitive).

**Example** `Option.map #atomicNum (byName "Oxygen") = SOME 8`

### <a name="val-get"></a>`get`

```sml
val get : int -> element
```

`get z` returns the element record for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z < 0` or `z > 118`.

**Example** `#symbol (get 79) = "Au"`

### <a name="val-symbol"></a>`symbol`

```sml
val symbol : int -> string
```

`symbol z` returns the IUPAC symbol for atomic number `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `symbol 1 = "H" andalso symbol 0 = "*"`

### <a name="val-atomicweight"></a>`atomicWeight`

```sml
val atomicWeight : int -> real
```

`atomicWeight z` returns the standard IUPAC atomic weight (g/mol) for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `Real.abs (atomicWeight 6 - 12.011) < 0.01`

### <a name="val-monoisotopicmass"></a>`monoisotopicMass`

```sml
val monoisotopicMass : int -> real
```

`monoisotopicMass z` returns the exact mass (Da) of the most abundant natural isotope of `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `Real.== (monoisotopicMass 6, 12.0)`

### <a name="val-isotopemass"></a>`isotopeMass`

```sml
val isotopeMass : int * int -> real option
```

`isotopeMass (z, massNum)` returns the exact mass (Da) of nuclide `(z, massNum)`, or `NONE`.

**Example** `case isotopeMass (6, 13) of SOME m => Real.abs (m - 13.00335484) < 1.0e~6 | NONE => false`

### <a name="val-covalentradius"></a>`covalentRadius`

```sml
val covalentRadius : int -> real
```

`covalentRadius z` returns the covalent radius in Angstroms for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `#covalentRadius (get 6) > 0.5`

### <a name="val-vdwradius"></a>`vdwRadius`

```sml
val vdwRadius : int -> real
```

`vdwRadius z` returns the van der Waals radius in Angstroms for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `vdwRadius 6 > covalentRadius 6`

### <a name="val-electronegativity"></a>`electronegativity`

```sml
val electronegativity : int -> real option
```

`electronegativity z` returns the Pauling electronegativity of `z`, or `NONE` if undefined.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `case electronegativity 9 of SOME e => Real.abs (e - 3.98) < 0.05 | NONE => false`

### <a name="val-defaultvalences"></a>`defaultValences`

```sml
val defaultValences : int -> int list
```

`defaultValences z` returns the standard neutral bonding valences for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `defaultValences 6 = [4]`

### <a name="val-cpkcolor"></a>`cpkColor`

```sml
val cpkColor : int -> Word8.word * Word8.word * Word8.word
```

`cpkColor z` returns the Jmol/CPK `(R, G, B)` byte triple for `z`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` if `z` is out of range.

**Example** `cpkColor 1 = (0w255, 0w255, 0w255)`

### <a name="val-allelements"></a>`allElements`

```sml
val allElements : unit -> element list
```

`allElements ()` returns all element records in ascending atomic number order `0 .. 118`.

**Example** `length (allElements ()) = 119`

### <a name="val-hillformula"></a>`hillFormula`

```sml
val hillFormula : formula_counts -> string
```

`hillFormula counts` formats `counts` in canonical Hill system notation (`C` then `H`, then alphabetical).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` on invalid atomic numbers or negative counts.

**Example** `hillFormula [(1, 2), (8, 1)] = "H2O" andalso hillFormula [(1, 6), (6, 2), (8, 1)] = "C2H6O"`

### <a name="val-exactmass"></a>`exactMass`

```sml
val exactMass : formula_counts -> real
```

`exactMass counts` returns the monoisotopic neutral exact mass (Da) for `counts`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` on invalid atomic numbers or negative counts.

**Example** `Real.abs (exactMass [(6, 1), (1, 4)] - 16.031300128) < 1.0e~6`

### <a name="val-averagemass"></a>`averageMass`

```sml
val averageMass : formula_counts -> real
```

`averageMass counts` returns the standard IUPAC average molecular weight (g/mol) for `counts`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Valence` on invalid atomic numbers or negative counts.

**Example** `Real.abs (averageMass [(1, 2), (8, 1)] - 18.015) < 0.01`

### <a name="val-isotopicenvelope"></a>`isotopicEnvelope`

```sml
val isotopicEnvelope : {threshold : real, resolution : real} -> formula_counts -> (real * real) list
```

`isotopicEnvelope {threshold, resolution} counts` computes the exact isotopic peak envelope `(mass, probability)` by polynomial convolution.

Peaks closer in mass than `resolution` are merged by probability-weighted averaging, and peaks below `threshold` are pruned.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on invalid elements, negative counts, or negative/non-finite parameters.

**Example** `let val env = isotopicEnvelope {threshold = 0.01, resolution = 0.01} [(17, 1)] in length env = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotopicenvelope.threshold"></a>`threshold` | `real` |  |
| <a name="fld-isotopicenvelope.resolution"></a>`resolution` | `real` |  |

## See also

[`CHEM_ERROR`](../sig/CHEM_ERROR.md), [`CHEM_MOL`](../sig/CHEM_MOL.md)

---

<sub>Generated by runedoc from lib/chem/chem\_element\_sig.sml; do not edit.</sub>
