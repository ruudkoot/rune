(* Typed GeoIP2 and GeoLite2 record decoders and encoders over `Mmdb`.

   Decodes City, Country, ASN, ISP, and Enterprise schemas with localized
   place-name selection (`"en"` fallback) and WGS84 `GeoGeom.t` coordinates.

   Area: Geospatial and GIS

   See also: `MMDB`, `GEO_GEOM`, `IP_ADDR` *)
signature GEO_IP =
sig
  (* Continent metadata from a GeoIP2 City, Country, or Enterprise record. *)
  type continent_info = {
    code : string option,
    geonameId : int option,
    names : (string * string) list
  }

  (* Country metadata from a GeoIP2 City, Country, or Enterprise record. *)
  type country_info = {
    isoCode : string option,
    geonameId : int option,
    isInEuropeanUnion : bool,
    names : (string * string) list
  }

  (* Administrative subdivision (state, province, region) metadata. *)
  type subdivision_info = {
    isoCode : string option,
    geonameId : int option,
    names : (string * string) list
  }

  (* City metadata with GeoNames identifier and localized names. *)
  type city_info = {
    geonameId : int option,
    names : (string * string) list
  }

  (* Postal code metadata. *)
  type postal_info = {
    code : string option
  }

  (* Geographic location metadata; `coord` is a WGS84 `GeoGeom.point` (`x = lon`, `y = lat`, `srid = SOME 4326`). *)
  type location_info = {
    coord : GeoGeom.t option,
    accuracyRadiusKm : int option,
    metroCode : int option,
    timeZone : string option
  }

  (* Network and ISP traits from a GeoIP2 Enterprise `"traits"` map. *)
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

  (* Decoded GeoIP2 / GeoLite2 City record. *)
  type city_record = {
    continent : continent_info option,
    country : country_info option,
    registeredCountry : country_info option,
    subdivisions : subdivision_info list,
    city : city_info option,
    postal : postal_info option,
    location : location_info option
  }

  (* Decoded GeoIP2 / GeoLite2 Country record. *)
  type country_record = {
    continent : continent_info option,
    country : country_info option,
    registeredCountry : country_info option
  }

  (* Decoded GeoIP2 / GeoLite2 ASN record. *)
  type asn_record = {
    autonomousSystemNumber : Word32.word option,
    autonomousSystemOrganization : string option
  }

  (* Decoded GeoIP2 ISP record. *)
  type isp_record = {
    autonomousSystemNumber : Word32.word option,
    autonomousSystemOrganization : string option,
    isp : string option,
    organization : string option,
    mobileCountryCode : string option,
    mobileNetworkCode : string option
  }

  (* Decoded GeoIP2 Enterprise record combining City fields and network traits. *)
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

  (* ---- Localized name selection ---- *)

  (* `selectName langs names` selects the best name for `langs`, falling back to `"en"` then the first entry.

     Example: `GeoIp.selectName ["fr", "de"] [("en", "Munich"), ("de", "Muenchen")] = SOME "Muenchen"` *)
  val selectName : string list -> (string * string) list -> string option

  (* `continentName langs c` returns the localized name for continent `c`. *)
  val continentName : string list -> continent_info -> string option

  (* `countryName langs c` returns the localized name for country `c`. *)
  val countryName : string list -> country_info -> string option

  (* `subdivisionName langs s` returns the localized name for subdivision `s`. *)
  val subdivisionName : string list -> subdivision_info -> string option

  (* `cityName langs c` returns the localized name for city `c`.

     Example: `GeoIp.cityName ["ja"] {geonameId = NONE, names = [("en", "Tokyo")]} = SOME "Tokyo"` *)
  val cityName : string list -> city_info -> string option

  (* ---- Record decoders from `Mmdb.value` ---- *)

  (* `decodeCity v` decodes `v` as a GeoIP2 City record, or `NONE` if `v` is not a `Mmdb.Map`. *)
  val decodeCity : Mmdb.value -> city_record option

  (* `decodeCountry v` decodes `v` as a GeoIP2 Country record, or `NONE` if `v` is not a `Mmdb.Map`. *)
  val decodeCountry : Mmdb.value -> country_record option

  (* `decodeAsn v` decodes `v` as a GeoIP2 ASN record, or `NONE` if `v` is not a `Mmdb.Map`.

     Example: `case GeoIp.decodeAsn (GeoIp.encodeAsn {autonomousSystemNumber = SOME 0w13335, autonomousSystemOrganization = SOME "Cloudflare"}) of SOME r => #autonomousSystemNumber r = SOME 0w13335 | NONE => false` *)
  val decodeAsn : Mmdb.value -> asn_record option

  (* `decodeIsp v` decodes `v` as a GeoIP2 ISP record, or `NONE` if `v` is not a `Mmdb.Map`. *)
  val decodeIsp : Mmdb.value -> isp_record option

  (* `decodeEnterprise v` decodes `v` as a GeoIP2 Enterprise record, or `NONE` if `v` is not a `Mmdb.Map`. *)
  val decodeEnterprise : Mmdb.value -> enterprise_record option

  (* ---- Record encoders to `Mmdb.value` ---- *)

  (* `encodeCity r` encodes a `city_record` into an `Mmdb.Map` value. *)
  val encodeCity : city_record -> Mmdb.value

  (* `encodeCountry r` encodes a `country_record` into an `Mmdb.Map` value. *)
  val encodeCountry : country_record -> Mmdb.value

  (* `encodeAsn r` encodes an `asn_record` into an `Mmdb.Map` value. *)
  val encodeAsn : asn_record -> Mmdb.value

  (* `encodeIsp r` encodes an `isp_record` into an `Mmdb.Map` value. *)
  val encodeIsp : isp_record -> Mmdb.value

  (* `encodeEnterprise r` encodes an `enterprise_record` into an `Mmdb.Map` value. *)
  val encodeEnterprise : enterprise_record -> Mmdb.value

  (* ---- Direct MMDB lookup helpers ---- *)

  (* `lookupCity (db, addr)` looks up `addr` in `db` and decodes a `city_record`.

     Raises: `GisError.GisError` if the underlying MMDB lookup encounters a corrupt record.

     Example: `let val pfx = valOf (IpPrefix.fromString "203.0.113.0/24") val v = GeoIp.encodeCity {continent = NONE, country = NONE, registeredCountry = NONE, subdivisions = [], city = SOME {geonameId = SOME 1, names = [("en", "TestCity")]}, postal = NONE, location = NONE} val db = Mmdb.build ({ipVersion = 4, recordSize = SOME 24, databaseType = "GeoLite2-City", languages = ["en"], description = [], buildEpoch = NONE}, [(pfx, v)]) in case GeoIp.lookupCity (db, IpAddr.v4 (0w203, 0w0, 0w113, 0w5)) of SOME r => Option.mapPartial (GeoIp.cityName ["en"]) (#city r) = SOME "TestCity" | NONE => false end` *)
  val lookupCity : Mmdb.t * IpAddr.t -> city_record option

  (* `lookupCountry (db, addr)` looks up `addr` in `db` and decodes a `country_record`. *)
  val lookupCountry : Mmdb.t * IpAddr.t -> country_record option

  (* `lookupAsn (db, addr)` looks up `addr` in `db` and decodes an `asn_record`. *)
  val lookupAsn : Mmdb.t * IpAddr.t -> asn_record option

  (* `lookupIsp (db, addr)` looks up `addr` in `db` and decodes an `isp_record`. *)
  val lookupIsp : Mmdb.t * IpAddr.t -> isp_record option

  (* `lookupEnterprise (db, addr)` looks up `addr` in `db` and decodes an `enterprise_record`. *)
  val lookupEnterprise : Mmdb.t * IpAddr.t -> enterprise_record option
end
