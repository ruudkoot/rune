# structure AstroMoc

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroMoc**

|  |  |
| --- | --- |
| Signature | [`ASTRO_MOC`](../sig/ASTRO_MOC.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/astro/astro\_moc.sml](../../../../lib/astro/astro_moc.sml) |

## Synopsis

```sml
structure AstroMoc :> ASTRO_MOC
```

IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and
space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and
lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` ([`Fits`](../str/Fits.md)) codecs.

## Members

What each means is on [`ASTRO_MOC`](../sig/ASTRO_MOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`smoc`](../sig/ASTRO_MOC.md#type-smoc) | *a type of its own* |
| type | [`stmoc`](../sig/ASTRO_MOC.md#type-stmoc) | *a type of its own* |
| type | [`tmoc`](../sig/ASTRO_MOC.md#type-tmoc) | *a type of its own* |
| val | [`emptySmoc`](../sig/ASTRO_MOC.md#val-emptysmoc) | `smoc` |
| val | [`emptyTmoc`](../sig/ASTRO_MOC.md#val-emptytmoc) | `tmoc` |
| val | [`fullSkySmoc`](../sig/ASTRO_MOC.md#val-fullskysmoc) | `smoc` |
| val | [`smocComplement`](../sig/ASTRO_MOC.md#val-smoccomplement) | `smoc -> smoc` |
| val | [`smocContains`](../sig/ASTRO_MOC.md#val-smoccontains) | `smoc * {lat : AstroConst.angle, lon : AstroConst.angle} -> bool` |
| val | [`smocDegrade`](../sig/ASTRO_MOC.md#val-smocdegrade) | `int * smoc -> smoc` |
| val | [`smocDifference`](../sig/ASTRO_MOC.md#val-smocdifference) | `smoc * smoc -> smoc` |
| val | [`smocFromAscii`](../sig/ASTRO_MOC.md#val-smocfromascii) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> smoc` |
| val | [`smocFromCells`](../sig/ASTRO_MOC.md#val-smocfromcells) | `{cells : (int * Word64.word) vector, maxOrder : int} -> smoc` |
| val | [`smocFromCone`](../sig/ASTRO_MOC.md#val-smocfromcone) | `{lat : AstroConst.angle, lon : AstroConst.angle, order : int, radius : AstroConst.angle} -> smoc` |
| val | [`smocFromFits`](../sig/ASTRO_MOC.md#val-smocfromfits) | `{data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind} -> smoc` |
| val | [`smocFromJson`](../sig/ASTRO_MOC.md#val-smocfromjson) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> Json.value -> smoc` |
| val | [`smocFromPolygon`](../sig/ASTRO_MOC.md#val-smocfrompolygon) | `{order : int, vertices : {x : real, y : real, z : real} vector} -> smoc` |
| val | [`smocFromUniqs`](../sig/ASTRO_MOC.md#val-smocfromuniqs) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> Word64.word vector -> smoc` |
| val | [`smocIntersection`](../sig/ASTRO_MOC.md#val-smocintersection) | `smoc * smoc -> smoc` |
| val | [`smocMaxOrder`](../sig/ASTRO_MOC.md#val-smocmaxorder) | `smoc -> int` |
| val | [`smocSkyFraction`](../sig/ASTRO_MOC.md#val-smocskyfraction) | `smoc -> real` |
| val | [`smocSymmetricDiff`](../sig/ASTRO_MOC.md#val-smocsymmetricdiff) | `smoc * smoc -> smoc` |
| val | [`smocToAscii`](../sig/ASTRO_MOC.md#val-smoctoascii) | `smoc -> string` |
| val | [`smocToFits`](../sig/ASTRO_MOC.md#val-smoctofits) | `smoc -> {data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind}` |
| val | [`smocToJson`](../sig/ASTRO_MOC.md#val-smoctojson) | `smoc -> Json.value` |
| val | [`smocToUniqs`](../sig/ASTRO_MOC.md#val-smoctouniqs) | `smoc -> Word64.word vector` |
| val | [`smocUnion`](../sig/ASTRO_MOC.md#val-smocunion) | `smoc * smoc -> smoc` |
| val | [`stmocFromPairs`](../sig/ASTRO_MOC.md#val-stmocfrompairs) | `(tmoc * smoc) list -> stmoc` |
| val | [`stmocIntersection`](../sig/ASTRO_MOC.md#val-stmocintersection) | `stmoc * stmoc -> stmoc` |
| val | [`stmocQuerySpace`](../sig/ASTRO_MOC.md#val-stmocqueryspace) | `stmoc * AstroTime.t -> smoc` |
| val | [`stmocQueryTime`](../sig/ASTRO_MOC.md#val-stmocquerytime) | `stmoc * {lat : AstroConst.angle, lon : AstroConst.angle} -> tmoc` |
| val | [`stmocUnion`](../sig/ASTRO_MOC.md#val-stmocunion) | `stmoc * stmoc -> stmoc` |
| val | [`tmocContains`](../sig/ASTRO_MOC.md#val-tmoccontains) | `tmoc * AstroTime.t -> bool` |
| val | [`tmocDifference`](../sig/ASTRO_MOC.md#val-tmocdifference) | `tmoc * tmoc -> tmoc` |
| val | [`tmocFromAscii`](../sig/ASTRO_MOC.md#val-tmocfromascii) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> string -> tmoc` |
| val | [`tmocFromIntervals`](../sig/ASTRO_MOC.md#val-tmocfromintervals) | `{intervals : (AstroTime.t * AstroTime.t) list, order : int} -> tmoc` |
| val | [`tmocIntersection`](../sig/ASTRO_MOC.md#val-tmocintersection) | `tmoc * tmoc -> tmoc` |
| val | [`tmocToAscii`](../sig/ASTRO_MOC.md#val-tmoctoascii) | `tmoc -> string` |
| val | [`tmocUnion`](../sig/ASTRO_MOC.md#val-tmocunion) | `tmoc * tmoc -> tmoc` |

---

<sub>Generated by runedoc from lib/astro/astro\_moc.sml; do not edit.</sub>
