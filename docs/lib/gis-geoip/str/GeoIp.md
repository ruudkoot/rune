# structure GeoIp

[Geospatial GeoIP and MaxMind DB](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoIp**

|  |  |
| --- | --- |
| Signature | [`GEO_IP`](../sig/GEO_IP.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/gis/geoip/geoip.sml](../../../../lib/gis/geoip/geoip.sml) |

## Synopsis

```sml
structure GeoIp :> GEO_IP
```

Typed GeoIP2 / GeoLite2 decoders and encoders over Mmdb (docs/plans/lib/gis.md, M15).

## Members

What each means is on [`GEO_IP`](../sig/GEO_IP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`asn_record`](../sig/GEO_IP.md#type-asn_record) | `{autonomousSystemNumber : Word32.word option, autonomousSystemOrganization : string option}` |
| type | [`city_info`](../sig/GEO_IP.md#type-city_info) | `{geonameId : int option, names : (string * string) list}` |
| type | [`city_record`](../sig/GEO_IP.md#type-city_record) | `{city : city_info option, continent : continent_info option, country : country_info option, location : location_info option, postal : postal_info option, registeredCountry : country_info option, subdivisions : subdivision_info list}` |
| type | [`continent_info`](../sig/GEO_IP.md#type-continent_info) | `{code : string option, geonameId : int option, names : (string * string) list}` |
| type | [`country_info`](../sig/GEO_IP.md#type-country_info) | `{geonameId : int option, isInEuropeanUnion : bool, isoCode : string option, names : (string * string) list}` |
| type | [`country_record`](../sig/GEO_IP.md#type-country_record) | `{continent : continent_info option, country : country_info option, registeredCountry : country_info option}` |
| type | [`enterprise_record`](../sig/GEO_IP.md#type-enterprise_record) | `{city : city_info option, continent : continent_info option, country : country_info option, location : location_info option, postal : postal_info option, registeredCountry : country_info option, subdivisions : subdivision_info list, traits : enterprise_traits option}` |
| type | [`enterprise_traits`](../sig/GEO_IP.md#type-enterprise_traits) | `{autonomousSystemNumber : Word32.word option, autonomousSystemOrganization : string option, connectionType : string option, domain : string option, isAnonymousProxy : bool, isAnycast : bool, isSatelliteProvider : bool, isp : string option, organization : string option, userType : string option}` |
| type | [`isp_record`](../sig/GEO_IP.md#type-isp_record) | `{autonomousSystemNumber : Word32.word option, autonomousSystemOrganization : string option, isp : string option, mobileCountryCode : string option, mobileNetworkCode : string option, organization : string option}` |
| type | [`location_info`](../sig/GEO_IP.md#type-location_info) | `{accuracyRadiusKm : int option, coord : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, metroCode : int option, timeZone : string option}` |
| type | [`postal_info`](../sig/GEO_IP.md#type-postal_info) | `{code : string option}` |
| type | [`subdivision_info`](../sig/GEO_IP.md#type-subdivision_info) | `{geonameId : int option, isoCode : string option, names : (string * string) list}` |
| val | [`cityName`](../sig/GEO_IP.md#val-cityname) | `string list -> city_info -> string option` |
| val | [`continentName`](../sig/GEO_IP.md#val-continentname) | `string list -> continent_info -> string option` |
| val | [`countryName`](../sig/GEO_IP.md#val-countryname) | `string list -> country_info -> string option` |
| val | [`decodeAsn`](../sig/GEO_IP.md#val-decodeasn) | `Mmdb.value -> asn_record option` |
| val | [`decodeCity`](../sig/GEO_IP.md#val-decodecity) | `Mmdb.value -> city_record option` |
| val | [`decodeCountry`](../sig/GEO_IP.md#val-decodecountry) | `Mmdb.value -> country_record option` |
| val | [`decodeEnterprise`](../sig/GEO_IP.md#val-decodeenterprise) | `Mmdb.value -> enterprise_record option` |
| val | [`decodeIsp`](../sig/GEO_IP.md#val-decodeisp) | `Mmdb.value -> isp_record option` |
| val | [`encodeAsn`](../sig/GEO_IP.md#val-encodeasn) | `asn_record -> Mmdb.value` |
| val | [`encodeCity`](../sig/GEO_IP.md#val-encodecity) | `city_record -> Mmdb.value` |
| val | [`encodeCountry`](../sig/GEO_IP.md#val-encodecountry) | `country_record -> Mmdb.value` |
| val | [`encodeEnterprise`](../sig/GEO_IP.md#val-encodeenterprise) | `enterprise_record -> Mmdb.value` |
| val | [`encodeIsp`](../sig/GEO_IP.md#val-encodeisp) | `isp_record -> Mmdb.value` |
| val | [`lookupAsn`](../sig/GEO_IP.md#val-lookupasn) | `Mmdb.t * IpAddr.t -> asn_record option` |
| val | [`lookupCity`](../sig/GEO_IP.md#val-lookupcity) | `Mmdb.t * IpAddr.t -> city_record option` |
| val | [`lookupCountry`](../sig/GEO_IP.md#val-lookupcountry) | `Mmdb.t * IpAddr.t -> country_record option` |
| val | [`lookupEnterprise`](../sig/GEO_IP.md#val-lookupenterprise) | `Mmdb.t * IpAddr.t -> enterprise_record option` |
| val | [`lookupIsp`](../sig/GEO_IP.md#val-lookupisp) | `Mmdb.t * IpAddr.t -> isp_record option` |
| val | [`selectName`](../sig/GEO_IP.md#val-selectname) | `string list -> (string * string) list -> string option` |
| val | [`subdivisionName`](../sig/GEO_IP.md#val-subdivisionname) | `string list -> subdivision_info -> string option` |

---

<sub>Generated by runedoc from lib/gis/geoip/geoip.sml; do not edit.</sub>
