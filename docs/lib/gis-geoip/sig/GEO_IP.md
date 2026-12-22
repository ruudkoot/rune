# signature GEO_IP

[Geospatial GeoIP and MaxMind DB](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_IP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/gis/geoip/geoip\_sig.sml](../../../../lib/gis/geoip/geoip_sig.sml) |

## Synopsis

```sml
signature GEO_IP
structure GeoIp :> GEO_IP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoIp`](../str/GeoIp.md) | Typed GeoIP2 / GeoLite2 decoders and encoders over Mmdb (docs/plans/lib/gis.md, M15). | [lib/gis/geoip/geoip.sml](../../../../lib/gis/geoip/geoip.sml) |

Typed GeoIP2 and GeoLite2 record decoders and encoders over [`Mmdb`](../str/Mmdb.md).

Decodes City, Country, ASN, ISP, and Enterprise schemas with localized
place-name selection (`"en"` fallback) and WGS84 [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) coordinates.

## Contents

[Localized name selection](#localized-name-selection) &middot;
[Record decoders from \`Mmdb.value\`](#record-decoders-from-mmdbvalue) &middot;
[Record encoders to \`Mmdb.value\`](#record-encoders-to-mmdbvalue) &middot;
[Direct MMDB lookup helpers](#direct-mmdb-lookup-helpers)

## Interface

<pre>
signature GEO_IP =
sig
  type <a href="#type-continent_info">continent_info</a> = {
    <a href="#fld-continent_info.code">code</a> : string option,
    <a href="#fld-continent_info.geonameid">geonameId</a> : int option,
    <a href="#fld-continent_info.names">names</a> : (string * string) list
  }
  type <a href="#type-country_info">country_info</a> = {
    <a href="#fld-country_info.isocode">isoCode</a> : string option,
    <a href="#fld-country_info.geonameid">geonameId</a> : int option,
    <a href="#fld-country_info.isineuropeanunion">isInEuropeanUnion</a> : bool,
    <a href="#fld-country_info.names">names</a> : (string * string) list
  }
  type <a href="#type-subdivision_info">subdivision_info</a> = {
    <a href="#fld-subdivision_info.isocode">isoCode</a> : string option,
    <a href="#fld-subdivision_info.geonameid">geonameId</a> : int option,
    <a href="#fld-subdivision_info.names">names</a> : (string * string) list
  }
  type <a href="#type-city_info">city_info</a> = {
    <a href="#fld-city_info.geonameid">geonameId</a> : int option,
    <a href="#fld-city_info.names">names</a> : (string * string) list
  }
  type <a href="#type-postal_info">postal_info</a> = {
    <a href="#fld-postal_info.code">code</a> : string option
  }
  type <a href="#type-location_info">location_info</a> = {
    <a href="#fld-location_info.coord">coord</a> : GeoGeom.t option,
    <a href="#fld-location_info.accuracyradiuskm">accuracyRadiusKm</a> : int option,
    <a href="#fld-location_info.metrocode">metroCode</a> : int option,
    <a href="#fld-location_info.timezone">timeZone</a> : string option
  }
  type <a href="#type-enterprise_traits">enterprise_traits</a> = {
    <a href="#fld-enterprise_traits.autonomoussystemnumber">autonomousSystemNumber</a> : Word32.word option,
    <a href="#fld-enterprise_traits.autonomoussystemorganization">autonomousSystemOrganization</a> : string option,
    <a href="#fld-enterprise_traits.isp">isp</a> : string option,
    <a href="#fld-enterprise_traits.organization">organization</a> : string option,
    <a href="#fld-enterprise_traits.domain">domain</a> : string option,
    <a href="#fld-enterprise_traits.connectiontype">connectionType</a> : string option,
    <a href="#fld-enterprise_traits.usertype">userType</a> : string option,
    <a href="#fld-enterprise_traits.isanonymousproxy">isAnonymousProxy</a> : bool,
    <a href="#fld-enterprise_traits.issatelliteprovider">isSatelliteProvider</a> : bool,
    <a href="#fld-enterprise_traits.isanycast">isAnycast</a> : bool
  }
  type <a href="#type-city_record">city_record</a> = {
    <a href="#fld-city_record.continent">continent</a> : continent_info option,
    <a href="#fld-city_record.country">country</a> : country_info option,
    <a href="#fld-city_record.registeredcountry">registeredCountry</a> : country_info option,
    <a href="#fld-city_record.subdivisions">subdivisions</a> : subdivision_info list,
    <a href="#fld-city_record.city">city</a> : city_info option,
    <a href="#fld-city_record.postal">postal</a> : postal_info option,
    <a href="#fld-city_record.location">location</a> : location_info option
  }
  type <a href="#type-country_record">country_record</a> = {
    <a href="#fld-country_record.continent">continent</a> : continent_info option,
    <a href="#fld-country_record.country">country</a> : country_info option,
    <a href="#fld-country_record.registeredcountry">registeredCountry</a> : country_info option
  }
  type <a href="#type-asn_record">asn_record</a> = {
    <a href="#fld-asn_record.autonomoussystemnumber">autonomousSystemNumber</a> : Word32.word option,
    <a href="#fld-asn_record.autonomoussystemorganization">autonomousSystemOrganization</a> : string option
  }
  type <a href="#type-isp_record">isp_record</a> = {
    <a href="#fld-isp_record.autonomoussystemnumber">autonomousSystemNumber</a> : Word32.word option,
    <a href="#fld-isp_record.autonomoussystemorganization">autonomousSystemOrganization</a> : string option,
    <a href="#fld-isp_record.isp">isp</a> : string option,
    <a href="#fld-isp_record.organization">organization</a> : string option,
    <a href="#fld-isp_record.mobilecountrycode">mobileCountryCode</a> : string option,
    <a href="#fld-isp_record.mobilenetworkcode">mobileNetworkCode</a> : string option
  }
  type <a href="#type-enterprise_record">enterprise_record</a> = {
    <a href="#fld-enterprise_record.continent">continent</a> : continent_info option,
    <a href="#fld-enterprise_record.country">country</a> : country_info option,
    <a href="#fld-enterprise_record.registeredcountry">registeredCountry</a> : country_info option,
    <a href="#fld-enterprise_record.subdivisions">subdivisions</a> : subdivision_info list,
    <a href="#fld-enterprise_record.city">city</a> : city_info option,
    <a href="#fld-enterprise_record.postal">postal</a> : postal_info option,
    <a href="#fld-enterprise_record.location">location</a> : location_info option,
    <a href="#fld-enterprise_record.traits">traits</a> : enterprise_traits option
  }
  val <a href="#val-selectname">selectName</a> : string list -&gt; (string * string) list -&gt; string option
  val <a href="#val-continentname">continentName</a> : string list -&gt; continent_info -&gt; string option
  val <a href="#val-countryname">countryName</a> : string list -&gt; country_info -&gt; string option
  val <a href="#val-subdivisionname">subdivisionName</a> : string list -&gt; subdivision_info -&gt; string option
  val <a href="#val-cityname">cityName</a> : string list -&gt; city_info -&gt; string option
  val <a href="#val-decodecity">decodeCity</a> : Mmdb.value -&gt; city_record option
  val <a href="#val-decodecountry">decodeCountry</a> : Mmdb.value -&gt; country_record option
  val <a href="#val-decodeasn">decodeAsn</a> : Mmdb.value -&gt; asn_record option
  val <a href="#val-decodeisp">decodeIsp</a> : Mmdb.value -&gt; isp_record option
  val <a href="#val-decodeenterprise">decodeEnterprise</a> : Mmdb.value -&gt; enterprise_record option
  val <a href="#val-encodecity">encodeCity</a> : city_record -&gt; Mmdb.value
  val <a href="#val-encodecountry">encodeCountry</a> : country_record -&gt; Mmdb.value
  val <a href="#val-encodeasn">encodeAsn</a> : asn_record -&gt; Mmdb.value
  val <a href="#val-encodeisp">encodeIsp</a> : isp_record -&gt; Mmdb.value
  val <a href="#val-encodeenterprise">encodeEnterprise</a> : enterprise_record -&gt; Mmdb.value
  val <a href="#val-lookupcity">lookupCity</a> : Mmdb.t * IpAddr.t -&gt; city_record option
  val <a href="#val-lookupcountry">lookupCountry</a> : Mmdb.t * IpAddr.t -&gt; country_record option
  val <a href="#val-lookupasn">lookupAsn</a> : Mmdb.t * IpAddr.t -&gt; asn_record option
  val <a href="#val-lookupisp">lookupIsp</a> : Mmdb.t * IpAddr.t -&gt; isp_record option
  val <a href="#val-lookupenterprise">lookupEnterprise</a> : Mmdb.t * IpAddr.t -&gt; enterprise_record option
end
</pre>

### <a name="type-continent_info"></a>`continent_info`

```sml
type continent_info = {
  code : string option,
  geonameId : int option,
  names : (string * string) list
}
```

Continent metadata from a GeoIP2 City, Country, or Enterprise record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-continent_info.code"></a>`code` | `string option` |  |
| <a name="fld-continent_info.geonameid"></a>`geonameId` | `int option` |  |
| <a name="fld-continent_info.names"></a>`names` | `(string * string) list` |  |

### <a name="type-country_info"></a>`country_info`

```sml
type country_info = {
  isoCode : string option,
  geonameId : int option,
  isInEuropeanUnion : bool,
  names : (string * string) list
}
```

Country metadata from a GeoIP2 City, Country, or Enterprise record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-country_info.isocode"></a>`isoCode` | `string option` |  |
| <a name="fld-country_info.geonameid"></a>`geonameId` | `int option` |  |
| <a name="fld-country_info.isineuropeanunion"></a>`isInEuropeanUnion` | `bool` |  |
| <a name="fld-country_info.names"></a>`names` | `(string * string) list` |  |

### <a name="type-subdivision_info"></a>`subdivision_info`

```sml
type subdivision_info = {
  isoCode : string option,
  geonameId : int option,
  names : (string * string) list
}
```

Administrative subdivision (state, province, region) metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subdivision_info.isocode"></a>`isoCode` | `string option` |  |
| <a name="fld-subdivision_info.geonameid"></a>`geonameId` | `int option` |  |
| <a name="fld-subdivision_info.names"></a>`names` | `(string * string) list` |  |

### <a name="type-city_info"></a>`city_info`

```sml
type city_info = {
  geonameId : int option,
  names : (string * string) list
}
```

City metadata with GeoNames identifier and localized names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-city_info.geonameid"></a>`geonameId` | `int option` |  |
| <a name="fld-city_info.names"></a>`names` | `(string * string) list` |  |

### <a name="type-postal_info"></a>`postal_info`

```sml
type postal_info = {
  code : string option
}
```

Postal code metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-postal_info.code"></a>`code` | `string option` |  |

### <a name="type-location_info"></a>`location_info`

```sml
type location_info = {
  coord : GeoGeom.t option,
  accuracyRadiusKm : int option,
  metroCode : int option,
  timeZone : string option
}
```

Geographic location metadata; `coord` is a WGS84 [`GeoGeom.point`](../../gis/sig/GEO_GEOM.md#val-point) (`x = lon`, `y = lat`, `srid = SOME 4326`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-location_info.coord"></a>`coord` | `GeoGeom.t option` |  |
| <a name="fld-location_info.accuracyradiuskm"></a>`accuracyRadiusKm` | `int option` |  |
| <a name="fld-location_info.metrocode"></a>`metroCode` | `int option` |  |
| <a name="fld-location_info.timezone"></a>`timeZone` | `string option` |  |

### <a name="type-enterprise_traits"></a>`enterprise_traits`

```sml
type enterprise_traits = {
  autonomousSystemNumber : Word32.word option,
  autonomousSystemOrganization : string option,
  isp : string option,
  organization : string option,
  domain : string option,
  connectionType : string option,
  userType : string option,
  isAnonymousProxy : bool,
  isSatelliteProvider : bool,
  isAnycast : bool
}
```

Network and ISP traits from a GeoIP2 Enterprise `"traits"` map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enterprise_traits.autonomoussystemnumber"></a>`autonomousSystemNumber` | `Word32.word option` |  |
| <a name="fld-enterprise_traits.autonomoussystemorganization"></a>`autonomousSystemOrganization` | `string option` |  |
| <a name="fld-enterprise_traits.isp"></a>`isp` | `string option` |  |
| <a name="fld-enterprise_traits.organization"></a>`organization` | `string option` |  |
| <a name="fld-enterprise_traits.domain"></a>`domain` | `string option` |  |
| <a name="fld-enterprise_traits.connectiontype"></a>`connectionType` | `string option` |  |
| <a name="fld-enterprise_traits.usertype"></a>`userType` | `string option` |  |
| <a name="fld-enterprise_traits.isanonymousproxy"></a>`isAnonymousProxy` | `bool` |  |
| <a name="fld-enterprise_traits.issatelliteprovider"></a>`isSatelliteProvider` | `bool` |  |
| <a name="fld-enterprise_traits.isanycast"></a>`isAnycast` | `bool` |  |

### <a name="type-city_record"></a>`city_record`

```sml
type city_record = {
  continent : continent_info option,
  country : country_info option,
  registeredCountry : country_info option,
  subdivisions : subdivision_info list,
  city : city_info option,
  postal : postal_info option,
  location : location_info option
}
```

Decoded GeoIP2 / GeoLite2 City record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-city_record.continent"></a>`continent` | `continent_info option` |  |
| <a name="fld-city_record.country"></a>`country` | `country_info option` |  |
| <a name="fld-city_record.registeredcountry"></a>`registeredCountry` | `country_info option` |  |
| <a name="fld-city_record.subdivisions"></a>`subdivisions` | `subdivision_info list` |  |
| <a name="fld-city_record.city"></a>`city` | `city_info option` |  |
| <a name="fld-city_record.postal"></a>`postal` | `postal_info option` |  |
| <a name="fld-city_record.location"></a>`location` | `location_info option` |  |

### <a name="type-country_record"></a>`country_record`

```sml
type country_record = {
  continent : continent_info option,
  country : country_info option,
  registeredCountry : country_info option
}
```

Decoded GeoIP2 / GeoLite2 Country record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-country_record.continent"></a>`continent` | `continent_info option` |  |
| <a name="fld-country_record.country"></a>`country` | `country_info option` |  |
| <a name="fld-country_record.registeredcountry"></a>`registeredCountry` | `country_info option` |  |

### <a name="type-asn_record"></a>`asn_record`

```sml
type asn_record = {
  autonomousSystemNumber : Word32.word option,
  autonomousSystemOrganization : string option
}
```

Decoded GeoIP2 / GeoLite2 ASN record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asn_record.autonomoussystemnumber"></a>`autonomousSystemNumber` | `Word32.word option` |  |
| <a name="fld-asn_record.autonomoussystemorganization"></a>`autonomousSystemOrganization` | `string option` |  |

### <a name="type-isp_record"></a>`isp_record`

```sml
type isp_record = {
  autonomousSystemNumber : Word32.word option,
  autonomousSystemOrganization : string option,
  isp : string option,
  organization : string option,
  mobileCountryCode : string option,
  mobileNetworkCode : string option
}
```

Decoded GeoIP2 ISP record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isp_record.autonomoussystemnumber"></a>`autonomousSystemNumber` | `Word32.word option` |  |
| <a name="fld-isp_record.autonomoussystemorganization"></a>`autonomousSystemOrganization` | `string option` |  |
| <a name="fld-isp_record.isp"></a>`isp` | `string option` |  |
| <a name="fld-isp_record.organization"></a>`organization` | `string option` |  |
| <a name="fld-isp_record.mobilecountrycode"></a>`mobileCountryCode` | `string option` |  |
| <a name="fld-isp_record.mobilenetworkcode"></a>`mobileNetworkCode` | `string option` |  |

### <a name="type-enterprise_record"></a>`enterprise_record`

```sml
type enterprise_record = {
  continent : continent_info option,
  country : country_info option,
  registeredCountry : country_info option,
  subdivisions : subdivision_info list,
  city : city_info option,
  postal : postal_info option,
  location : location_info option,
  traits : enterprise_traits option
}
```

Decoded GeoIP2 Enterprise record combining City fields and network traits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enterprise_record.continent"></a>`continent` | `continent_info option` |  |
| <a name="fld-enterprise_record.country"></a>`country` | `country_info option` |  |
| <a name="fld-enterprise_record.registeredcountry"></a>`registeredCountry` | `country_info option` |  |
| <a name="fld-enterprise_record.subdivisions"></a>`subdivisions` | `subdivision_info list` |  |
| <a name="fld-enterprise_record.city"></a>`city` | `city_info option` |  |
| <a name="fld-enterprise_record.postal"></a>`postal` | `postal_info option` |  |
| <a name="fld-enterprise_record.location"></a>`location` | `location_info option` |  |
| <a name="fld-enterprise_record.traits"></a>`traits` | `enterprise_traits option` |  |

## Localized name selection

### <a name="val-selectname"></a>`selectName`

```sml
val selectName : string list -> (string * string) list -> string option
```

`selectName langs names` selects the best name for `langs`, falling back to `"en"` then the first entry.

**Example** `GeoIp.selectName ["fr", "de"] [("en", "Munich"), ("de", "Muenchen")] = SOME "Muenchen"`

### <a name="val-continentname"></a>`continentName`

```sml
val continentName : string list -> continent_info -> string option
```

`continentName langs c` returns the localized name for continent `c`.

### <a name="val-countryname"></a>`countryName`

```sml
val countryName : string list -> country_info -> string option
```

`countryName langs c` returns the localized name for country `c`.

### <a name="val-subdivisionname"></a>`subdivisionName`

```sml
val subdivisionName : string list -> subdivision_info -> string option
```

`subdivisionName langs s` returns the localized name for subdivision `s`.

### <a name="val-cityname"></a>`cityName`

```sml
val cityName : string list -> city_info -> string option
```

`cityName langs c` returns the localized name for city `c`.

**Example** `GeoIp.cityName ["ja"] {geonameId = NONE, names = [("en", "Tokyo")]} = SOME "Tokyo"`

## Record decoders from \`Mmdb.value\`

### <a name="val-decodecity"></a>`decodeCity`

```sml
val decodeCity : Mmdb.value -> city_record option
```

`decodeCity v` decodes `v` as a GeoIP2 City record, or `NONE` if `v` is not a [`Mmdb.Map`](../sig/MMDB.md#con-map).

### <a name="val-decodecountry"></a>`decodeCountry`

```sml
val decodeCountry : Mmdb.value -> country_record option
```

`decodeCountry v` decodes `v` as a GeoIP2 Country record, or `NONE` if `v` is not a [`Mmdb.Map`](../sig/MMDB.md#con-map).

### <a name="val-decodeasn"></a>`decodeAsn`

```sml
val decodeAsn : Mmdb.value -> asn_record option
```

`decodeAsn v` decodes `v` as a GeoIP2 ASN record, or `NONE` if `v` is not a [`Mmdb.Map`](../sig/MMDB.md#con-map).

**Example** `case GeoIp.decodeAsn (GeoIp.encodeAsn {autonomousSystemNumber = SOME 0w13335, autonomousSystemOrganization = SOME "Cloudflare"}) of SOME r => #autonomousSystemNumber r = SOME 0w13335 | NONE => false`

### <a name="val-decodeisp"></a>`decodeIsp`

```sml
val decodeIsp : Mmdb.value -> isp_record option
```

`decodeIsp v` decodes `v` as a GeoIP2 ISP record, or `NONE` if `v` is not a [`Mmdb.Map`](../sig/MMDB.md#con-map).

### <a name="val-decodeenterprise"></a>`decodeEnterprise`

```sml
val decodeEnterprise : Mmdb.value -> enterprise_record option
```

`decodeEnterprise v` decodes `v` as a GeoIP2 Enterprise record, or `NONE` if `v` is not a [`Mmdb.Map`](../sig/MMDB.md#con-map).

## Record encoders to \`Mmdb.value\`

### <a name="val-encodecity"></a>`encodeCity`

```sml
val encodeCity : city_record -> Mmdb.value
```

`encodeCity r` encodes a [`city_record`](#type-city_record) into an [`Mmdb.Map`](../sig/MMDB.md#con-map) value.

### <a name="val-encodecountry"></a>`encodeCountry`

```sml
val encodeCountry : country_record -> Mmdb.value
```

`encodeCountry r` encodes a [`country_record`](#type-country_record) into an [`Mmdb.Map`](../sig/MMDB.md#con-map) value.

### <a name="val-encodeasn"></a>`encodeAsn`

```sml
val encodeAsn : asn_record -> Mmdb.value
```

`encodeAsn r` encodes an [`asn_record`](#type-asn_record) into an [`Mmdb.Map`](../sig/MMDB.md#con-map) value.

### <a name="val-encodeisp"></a>`encodeIsp`

```sml
val encodeIsp : isp_record -> Mmdb.value
```

`encodeIsp r` encodes an [`isp_record`](#type-isp_record) into an [`Mmdb.Map`](../sig/MMDB.md#con-map) value.

### <a name="val-encodeenterprise"></a>`encodeEnterprise`

```sml
val encodeEnterprise : enterprise_record -> Mmdb.value
```

`encodeEnterprise r` encodes an [`enterprise_record`](#type-enterprise_record) into an [`Mmdb.Map`](../sig/MMDB.md#con-map) value.

## Direct MMDB lookup helpers

### <a name="val-lookupcity"></a>`lookupCity`

```sml
val lookupCity : Mmdb.t * IpAddr.t -> city_record option
```

`lookupCity (db, addr)` looks up `addr` in `db` and decodes a [`city_record`](#type-city_record).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if the underlying MMDB lookup encounters a corrupt record.

**Example** `let val pfx = valOf (IpPrefix.fromString "203.0.113.0/24") val v = GeoIp.encodeCity {continent = NONE, country = NONE, registeredCountry = NONE, subdivisions = [], city = SOME {geonameId = SOME 1, names = [("en", "TestCity")]}, postal = NONE, location = NONE} val db = Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "GeoLite2-City", languages = ["en"], description = [], buildEpoch = NONE}, [(pfx, v)]) in case GeoIp.lookupCity (db, IpAddr.v4 (0w203, 0w0, 0w113, 0w5)) of SOME r => Option.mapPartial (GeoIp.cityName ["en"]) (#city r) = SOME "TestCity" | NONE => false end`

### <a name="val-lookupcountry"></a>`lookupCountry`

```sml
val lookupCountry : Mmdb.t * IpAddr.t -> country_record option
```

`lookupCountry (db, addr)` looks up `addr` in `db` and decodes a [`country_record`](#type-country_record).

### <a name="val-lookupasn"></a>`lookupAsn`

```sml
val lookupAsn : Mmdb.t * IpAddr.t -> asn_record option
```

`lookupAsn (db, addr)` looks up `addr` in `db` and decodes an [`asn_record`](#type-asn_record).

### <a name="val-lookupisp"></a>`lookupIsp`

```sml
val lookupIsp : Mmdb.t * IpAddr.t -> isp_record option
```

`lookupIsp (db, addr)` looks up `addr` in `db` and decodes an [`isp_record`](#type-isp_record).

### <a name="val-lookupenterprise"></a>`lookupEnterprise`

```sml
val lookupEnterprise : Mmdb.t * IpAddr.t -> enterprise_record option
```

`lookupEnterprise (db, addr)` looks up `addr` in `db` and decodes an [`enterprise_record`](#type-enterprise_record).

## See also

[`MMDB`](../sig/MMDB.md), `GEO_GEOM`, `IP_ADDR`

---

<sub>Generated by runedoc from lib/gis/geoip/geoip\_sig.sml; do not edit.</sub>
