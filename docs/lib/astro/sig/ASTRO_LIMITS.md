# signature ASTRO_LIMITS

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_limits\_sig.sml](../../../../lib/astro/astro_limits_sig.sml) |

## Synopsis

```sml
signature ASTRO_LIMITS
structure AstroLimits :> ASTRO_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroLimits`](../str/AstroLimits.md) | Unified pre-allocation DoS resource limits for `lib/astro*`. | [lib/astro/astro\_limits.sml](../../../../lib/astro/astro_limits.sml) |

Unified pre-allocation DoS resource limits shared across `lib/astro`,
`lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`,
and `lib/astro/relation`.

**Equivalents** Astropy `astropy.io.fits` resource guards; CFITSIO/ERFA bounded
allocation policies.

## Interface

<pre>
signature ASTRO_LIMITS =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.maxfilebytes">maxFileBytes</a> : IntInf.int,
    <a href="#fld-t.maxheadercards">maxHeaderCards</a> : int,
    <a href="#fld-t.maxhdus">maxHdus</a> : int,
    <a href="#fld-t.maxaxes">maxAxes</a> : int,
    <a href="#fld-t.maxelements">maxElements</a> : IntInf.int,
    <a href="#fld-t.maxheapbytes">maxHeapBytes</a> : IntInf.int,
    <a href="#fld-t.maxtilebytes">maxTileBytes</a> : int,
    <a href="#fld-t.maxtablerows">maxTableRows</a> : int,
    <a href="#fld-t.maxtablecols">maxTableCols</a> : int,
    <a href="#fld-t.maxspksegments">maxSpkSegments</a> : int,
    <a href="#fld-t.maxmocranges">maxMocRanges</a> : int,
    <a href="#fld-t.maxsources">maxSources</a> : int,
    <a href="#fld-t.maxxmldepth">maxXmlDepth</a> : int
  }
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-validate">validate</a> : t -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {
  maxFileBytes : IntInf.int,
  maxHeaderCards : int,
  maxHdus : int,
  maxAxes : int,
  maxElements : IntInf.int,
  maxHeapBytes : IntInf.int,
  maxTileBytes : int,
  maxTableRows : int,
  maxTableCols : int,
  maxSpkSegments : int,
  maxMocRanges : int,
  maxSources : int,
  maxXmlDepth : int
}
```

Bounded DoS limits enforced before bulk allocation across all parsers and solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.maxfilebytes"></a>`maxFileBytes` | `IntInf.int` | Maximum total byte length read into memory (`default: 512 MiB`). |
| <a name="fld-t.maxheadercards"></a>`maxHeaderCards` | `int` | Maximum 80-byte FITS header cards per HDU (`default: 65536`). |
| <a name="fld-t.maxhdus"></a>`maxHdus` | `int` | Maximum HDUs inspected or loaded per FITS file (`default: 4096`). |
| <a name="fld-t.maxaxes"></a>`maxAxes` | `int` | Maximum FITS array rank `NAXIS` (`default: 16`). |
| <a name="fld-t.maxelements"></a>`maxElements` | `IntInf.int` | Maximum array elements materialized in one `FitsArray.t` (`default: 67108864`). |
| <a name="fld-t.maxheapbytes"></a>`maxHeapBytes` | `IntInf.int` | Maximum FITS `BINTABLE` VLA heap bytes (`default: 128 MiB`). |
| <a name="fld-t.maxtilebytes"></a>`maxTileBytes` | `int` | Maximum uncompressed single FITS tile byte size (`default: 32 MiB`). |
| <a name="fld-t.maxtablerows"></a>`maxTableRows` | `int` | Maximum rows materialized in one `FitsTable.t` or VOTable (`default: 2000000`). |
| <a name="fld-t.maxtablecols"></a>`maxTableCols` | `int` | Maximum columns in one FITS or VOTable (`default: 2048`). |
| <a name="fld-t.maxspksegments"></a>`maxSpkSegments` | `int` | Maximum SPK/DAF segments indexed per kernel (`default: 16384`). |
| <a name="fld-t.maxmocranges"></a>`maxMocRanges` | `int` | Maximum disjoint intervals in one [`AstroMoc`](../str/AstroMoc.md) (`default: 2000000`). |
| <a name="fld-t.maxsources"></a>`maxSources` | `int` | Maximum detected sources or plate-solve catalog stars (`default: 500000`). |
| <a name="fld-t.maxxmldepth"></a>`maxXmlDepth` | `int` | Maximum nesting depth for VOTable / OMM XML parsing (`default: 128`). |

### <a name="val-default"></a>`default`

```sml
val default : t
```

Production default limits suitable for observatory images, catalogs, and JPL kernels.

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Tight limits suitable for untrusted network or multi-tenant file inspection (`16 MiB` caps).

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Generous positive resource bounds for trusted large-scale reductions.

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate lim` raises [`AstroError.Error`](../sig/ASTRO_ERROR.md#exn-error) (`InvalidArgument`) if any bound in `lim` is non-positive.

**Raises** [`AstroError.Error`](../sig/ASTRO_ERROR.md#exn-error) when any field in `lim` is `<= 0`.

## See also

[`ASTRO_ERROR`](../sig/ASTRO_ERROR.md)

---

<sub>Generated by runedoc from lib/astro/astro\_limits\_sig.sml; do not edit.</sub>
