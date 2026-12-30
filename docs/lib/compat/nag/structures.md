# Structures and what they implement

[NAG Mark 31.1 Compatibility Facade](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`Nag`](str/Nag.md) | : | [`NAG`](sig/NAG.md) |  |  | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.A02`](str/Nag.A02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagA02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.C02`](str/Nag.C02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagC02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.C05`](str/Nag.C05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagC05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.C06`](str/Nag.C06.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagC06` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.C06Series`](str/Nag.C06Series.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagC06Series` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.C09`](str/Nag.C09.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagC09` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D01`](str/Nag.D01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D02`](str/Nag.D02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D03`](str/Nag.D03.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD03` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D04`](str/Nag.D04.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD04` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D05`](str/Nag.D05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.D06`](str/Nag.D06.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagD06` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.E01`](str/Nag.E01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagE01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.E02`](str/Nag.E02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagE02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.E04`](str/Nag.E04.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagE04` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.E05`](str/Nag.E05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagE05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F01`](str/Nag.F01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F02`](str/Nag.F02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F03`](str/Nag.F03.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF03` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F04`](str/Nag.F04.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF04` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F05`](str/Nag.F05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F06`](str/Nag.F06.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF06` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F07`](str/Nag.F07.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF07` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F08`](str/Nag.F08.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF08` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F10`](str/Nag.F10.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF10` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F11`](str/Nag.F11.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF11` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F12`](str/Nag.F12.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF12` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.F16`](str/Nag.F16.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagF16` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G01`](str/Nag.G01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G02`](str/Nag.G02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G03`](str/Nag.G03.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG03` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G04`](str/Nag.G04.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG04` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G05`](str/Nag.G05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G07`](str/Nag.G07.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG07` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G08`](str/Nag.G08.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG08` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G10`](str/Nag.G10.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG10` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G11`](str/Nag.G11.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG11` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G12`](str/Nag.G12.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG12` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G13`](str/Nag.G13.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG13` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.G22`](str/Nag.G22.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagG22` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.H`](str/Nag.H.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagH` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.M01`](str/Nag.M01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagM01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.S`](str/Nag.S.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagS` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.S30`](str/Nag.S30.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagS30` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.X01`](str/Nag.X01.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagX01` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.X02`](str/Nag.X02.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagX02` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.X03`](str/Nag.X03.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagX03` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |
| [`Nag.X05`](str/Nag.X05.md) | *in* | [`NAG`](sig/NAG.md) |  | is `NagX05` | [lib/compat/nag/nag.sml](../../../../lib/compat/nag/nag.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
