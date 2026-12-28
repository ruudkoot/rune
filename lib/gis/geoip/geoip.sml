(* Typed GeoIP2 / GeoLite2 decoders and encoders over Mmdb (docs/plans/lib/gis.md, M15).

   Implements: GEO_IP *)
structure GeoIp :> GEO_IP =
struct
  structure G = GeoGeom

  type continent_info = {
    code : string option,
    geonameId : int option,
    names : (string * string) list
  }

  type country_info = {
    isoCode : string option,
    geonameId : int option,
    isInEuropeanUnion : bool,
    names : (string * string) list
  }

  type subdivision_info = {
    isoCode : string option,
    geonameId : int option,
    names : (string * string) list
  }

  type city_info = {
    geonameId : int option,
    names : (string * string) list
  }

  type postal_info = {
    code : string option
  }

  type location_info = {
    coord : GeoGeom.t option,
    accuracyRadiusKm : int option,
    metroCode : int option,
    timeZone : string option
  }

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

  type city_record = {
    continent : continent_info option,
    country : country_info option,
    registeredCountry : country_info option,
    subdivisions : subdivision_info list,
    city : city_info option,
    postal : postal_info option,
    location : location_info option
  }

  type country_record = {
    continent : continent_info option,
    country : country_info option,
    registeredCountry : country_info option
  }

  type asn_record = {
    autonomousSystemNumber : Word32.word option,
    autonomousSystemOrganization : string option
  }

  type isp_record = {
    autonomousSystemNumber : Word32.word option,
    autonomousSystemOrganization : string option,
    isp : string option,
    organization : string option,
    mobileCountryCode : string option,
    mobileNetworkCode : string option
  }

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

  fun selectName (langs : string list) (names : (string * string) list) : string option =
    let
      fun findLang lang =
        case List.find (fn (k, _) => k = lang) names of
          SOME (_, v) => SOME v
        | NONE => NONE
      fun tryLangs [] = NONE
        | tryLangs (l :: rest) =
            (case findLang l of
               SOME v => SOME v
             | NONE => tryLangs rest)
    in
      case tryLangs langs of
        SOME v => SOME v
      | NONE =>
          (case findLang "en" of
             SOME v => SOME v
           | NONE =>
               (case names of
                  (_, v) :: _ => SOME v
                | [] => NONE))
    end

  fun continentName langs (c : continent_info) = selectName langs (#names c)
  fun countryName langs (c : country_info) = selectName langs (#names c)
  fun subdivisionName langs (s : subdivision_info) = selectName langs (#names s)
  fun cityName langs (c : city_info) = selectName langs (#names c)

  (* ---- Value field extractors ---- *)

  fun getString (k, m) =
    case Mmdb.mapFind (k, m) of
      SOME (Mmdb.Utf8String s) => SOME s
    | _ => NONE

  fun getBool (k, m) =
    case Mmdb.mapFind (k, m) of
      SOME (Mmdb.Boolean b) => b
    | _ => false

  fun getReal (k, m) =
    case Mmdb.mapFind (k, m) of
      SOME (Mmdb.Double d) => if Real.isFinite d then SOME d else NONE
    | SOME (Mmdb.Float f) => if Real.isFinite f then SOME f else NONE
    | _ => NONE

  fun getInt (k, m) =
    let
      val maxIntInf = case Int.maxInt of SOME x => IntInf.fromInt x | NONE => IntInf.fromInt 1073741823
    in
      case Mmdb.mapFind (k, m) of
        SOME (Mmdb.Uint16 n) => SOME n
      | SOME (Mmdb.Uint32 w) =>
          let val i = Word32.toLargeInt w
          in if IntInf.<= (i, maxIntInf) then SOME (IntInf.toInt i) else NONE end
      | SOME (Mmdb.Int32 i32) =>
          let val i = Int32.toLarge i32
          in
            if IntInf.>= (i, IntInf.fromInt 0) andalso IntInf.<= (i, maxIntInf) then
              SOME (IntInf.toInt i)
            else NONE
          end
      | SOME (Mmdb.Uint64 w) =>
          let val i = Word64.toLargeInt w
          in if IntInf.<= (i, maxIntInf) then SOME (IntInf.toInt i) else NONE end
      | _ => NONE
    end

  fun getWord32 (k, m) =
    case Mmdb.mapFind (k, m) of
      SOME (Mmdb.Uint32 w) => SOME w
    | SOME (Mmdb.Uint16 n) => SOME (Word32.fromInt n)
    | SOME (Mmdb.Uint64 w) =>
        if Word64.<= (w, 0wxFFFFFFFF) then SOME (Word32.fromLarge (Word64.toLarge w))
        else NONE
    | _ => NONE

  fun getNames (k, m) : (string * string) list =
    case Mmdb.mapFind (k, m) of
      SOME (Mmdb.Map entries) =>
        List.mapPartial (fn (lang, Mmdb.Utf8String s) => SOME (lang, s) | _ => NONE) entries
    | _ => []

  fun decodeContinent (m : Mmdb.value) : continent_info = {
    code = getString ("code", m),
    geonameId = getInt ("geoname_id", m),
    names = getNames ("names", m)
  }

  fun decodeCountryInfo (m : Mmdb.value) : country_info = {
    isoCode = getString ("iso_code", m),
    geonameId = getInt ("geoname_id", m),
    isInEuropeanUnion = getBool ("is_in_european_union", m),
    names = getNames ("names", m)
  }

  fun decodeSubdivision (m : Mmdb.value) : subdivision_info = {
    isoCode = getString ("iso_code", m),
    geonameId = getInt ("geoname_id", m),
    names = getNames ("names", m)
  }

  fun decodeCityInfo (m : Mmdb.value) : city_info = {
    geonameId = getInt ("geoname_id", m),
    names = getNames ("names", m)
  }

  fun decodePostal (m : Mmdb.value) : postal_info = {
    code = getString ("code", m)
  }

  fun decodeLocation (m : Mmdb.value) : location_info =
    let
      val coord =
        case (getReal ("longitude", m), getReal ("latitude", m)) of
          (SOME lon, SOME lat) => SOME (G.withSrid (SOME 4326) (G.point (G.xy (lon, lat))))
        | _ => NONE
    in
      {coord = coord,
       accuracyRadiusKm = getInt ("accuracy_radius", m),
       metroCode = getInt ("metro_code", m),
       timeZone = getString ("time_zone", m)}
    end

  fun decodeTraits (m : Mmdb.value) : enterprise_traits = {
    autonomousSystemNumber = getWord32 ("autonomous_system_number", m),
    autonomousSystemOrganization = getString ("autonomous_system_organization", m),
    isp = getString ("isp", m),
    organization = getString ("organization", m),
    domain = getString ("domain", m),
    connectionType = getString ("connection_type", m),
    userType = getString ("user_type", m),
    isAnonymousProxy = getBool ("is_anonymous_proxy", m),
    isSatelliteProvider = getBool ("is_satellite_provider", m),
    isAnycast = getBool ("is_anycast", m)
  }

  fun optMap (k, f, m) =
    case Mmdb.mapFind (k, m) of
      SOME (sub as Mmdb.Map _) => SOME (f sub)
    | _ => NONE

  fun decodeSubdivisions m =
    case Mmdb.mapFind ("subdivisions", m) of
      SOME (Mmdb.Array xs) =>
        List.mapPartial (fn sub as Mmdb.Map _ => SOME (decodeSubdivision sub) | _ => NONE) xs
    | _ => []

  fun decodeCity (v as Mmdb.Map _) : city_record option =
        SOME {
          continent = optMap ("continent", decodeContinent, v),
          country = optMap ("country", decodeCountryInfo, v),
          registeredCountry = optMap ("registered_country", decodeCountryInfo, v),
          subdivisions = decodeSubdivisions v,
          city = optMap ("city", decodeCityInfo, v),
          postal = optMap ("postal", decodePostal, v),
          location = optMap ("location", decodeLocation, v)
        }
    | decodeCity _ = NONE

  fun decodeCountry (v as Mmdb.Map _) : country_record option =
        SOME {
          continent = optMap ("continent", decodeContinent, v),
          country = optMap ("country", decodeCountryInfo, v),
          registeredCountry = optMap ("registered_country", decodeCountryInfo, v)
        }
    | decodeCountry _ = NONE

  fun decodeAsn (v as Mmdb.Map _) : asn_record option =
        SOME {
          autonomousSystemNumber = getWord32 ("autonomous_system_number", v),
          autonomousSystemOrganization = getString ("autonomous_system_organization", v)
        }
    | decodeAsn _ = NONE

  fun decodeIsp (v as Mmdb.Map _) : isp_record option =
        SOME {
          autonomousSystemNumber = getWord32 ("autonomous_system_number", v),
          autonomousSystemOrganization = getString ("autonomous_system_organization", v),
          isp = getString ("isp", v),
          organization = getString ("organization", v),
          mobileCountryCode = getString ("mobile_country_code", v),
          mobileNetworkCode = getString ("mobile_network_code", v)
        }
    | decodeIsp _ = NONE

  fun decodeEnterprise (v as Mmdb.Map _) : enterprise_record option =
        SOME {
          continent = optMap ("continent", decodeContinent, v),
          country = optMap ("country", decodeCountryInfo, v),
          registeredCountry = optMap ("registered_country", decodeCountryInfo, v),
          subdivisions = decodeSubdivisions v,
          city = optMap ("city", decodeCityInfo, v),
          postal = optMap ("postal", decodePostal, v),
          location = optMap ("location", decodeLocation, v),
          traits = optMap ("traits", decodeTraits, v)
        }
    | decodeEnterprise _ = NONE

  (* ---- Encoders to Mmdb.value ---- *)

  fun addOpt (k, NONE, _, acc) = acc
    | addOpt (k, SOME x, f, acc) = (k, f x) :: acc

  fun addBoolTrue (k, false, acc) = acc
    | addBoolTrue (k, true, acc) = (k, Mmdb.Boolean true) :: acc

  fun encodeNames [] = NONE
    | encodeNames ns = SOME (Mmdb.Map (List.map (fn (k, v) => (k, Mmdb.Utf8String v)) ns))

  val maxU32Inf : IntInf.int = Word32.toLargeInt (0wxFFFFFFFF : Word32.word)

  fun encodeU32Int (what : string) (n : int) : Mmdb.value =
    if n < 0 orelse IntInf.> (IntInf.fromInt n, maxU32Inf) then
      GisError.failDetail (GisError.InvalidInput, what ^ " out of unsigned 32-bit range", Int.toString n)
    else
      Mmdb.Uint32 (Word32.fromInt n)

  fun encodeU16Int (what : string) (n : int) : Mmdb.value =
    if n < 0 orelse n > 65535 then
      GisError.failDetail (GisError.InvalidInput, what ^ " out of unsigned 16-bit range", Int.toString n)
    else
      Mmdb.Uint16 n

  fun encodeContinent (c : continent_info) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("names", encodeNames (#names c), fn x => x, acc)
      val acc = addOpt ("geoname_id", #geonameId c, encodeU32Int "geoname_id", acc)
      val acc = addOpt ("code", #code c, Mmdb.Utf8String, acc)
    in
      Mmdb.Map acc
    end

  fun encodeCountryInfo (c : country_info) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("names", encodeNames (#names c), fn x => x, acc)
      val acc = addBoolTrue ("is_in_european_union", #isInEuropeanUnion c, acc)
      val acc = addOpt ("iso_code", #isoCode c, Mmdb.Utf8String, acc)
      val acc = addOpt ("geoname_id", #geonameId c, encodeU32Int "geoname_id", acc)
    in
      Mmdb.Map acc
    end

  fun encodeSubdivision (s : subdivision_info) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("names", encodeNames (#names s), fn x => x, acc)
      val acc = addOpt ("iso_code", #isoCode s, Mmdb.Utf8String, acc)
      val acc = addOpt ("geoname_id", #geonameId s, encodeU32Int "geoname_id", acc)
    in
      Mmdb.Map acc
    end

  fun encodeCityInfo (c : city_info) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("names", encodeNames (#names c), fn x => x, acc)
      val acc = addOpt ("geoname_id", #geonameId c, encodeU32Int "geoname_id", acc)
    in
      Mmdb.Map acc
    end

  fun encodePostal (p : postal_info) : Mmdb.value =
    Mmdb.Map (addOpt ("code", #code p, Mmdb.Utf8String, []))

  fun encodeLocation (loc : location_info) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("time_zone", #timeZone loc, Mmdb.Utf8String, acc)
      val acc = addOpt ("metro_code", #metroCode loc, encodeU16Int "metro_code", acc)
      val acc =
        case #coord loc of
          SOME g =>
            (case #geom g of
               G.Point (SOME c) => ("latitude", Mmdb.Double (#y c)) :: ("longitude", Mmdb.Double (#x c)) :: acc
             | _ => acc)
        | NONE => acc
      val acc = addOpt ("accuracy_radius", #accuracyRadiusKm loc, encodeU16Int "accuracy_radius", acc)
    in
      Mmdb.Map acc
    end

  fun encodeTraits (tr : enterprise_traits) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("user_type", #userType tr, Mmdb.Utf8String, acc)
      val acc = addOpt ("organization", #organization tr, Mmdb.Utf8String, acc)
      val acc = addOpt ("isp", #isp tr, Mmdb.Utf8String, acc)
      val acc = addBoolTrue ("is_satellite_provider", #isSatelliteProvider tr, acc)
      val acc = addBoolTrue ("is_anycast", #isAnycast tr, acc)
      val acc = addBoolTrue ("is_anonymous_proxy", #isAnonymousProxy tr, acc)
      val acc = addOpt ("domain", #domain tr, Mmdb.Utf8String, acc)
      val acc = addOpt ("connection_type", #connectionType tr, Mmdb.Utf8String, acc)
      val acc = addOpt ("autonomous_system_organization", #autonomousSystemOrganization tr, Mmdb.Utf8String, acc)
      val acc = addOpt ("autonomous_system_number", #autonomousSystemNumber tr, Mmdb.Uint32, acc)
    in
      Mmdb.Map acc
    end

  fun encodeCity (r : city_record) : Mmdb.value =
    let
      val acc = []
      val acc =
        case #subdivisions r of
          [] => acc
        | subs => ("subdivisions", Mmdb.Array (List.map encodeSubdivision subs)) :: acc
      val acc = addOpt ("registered_country", #registeredCountry r, encodeCountryInfo, acc)
      val acc = addOpt ("postal", #postal r, encodePostal, acc)
      val acc = addOpt ("location", #location r, encodeLocation, acc)
      val acc = addOpt ("country", #country r, encodeCountryInfo, acc)
      val acc = addOpt ("continent", #continent r, encodeContinent, acc)
      val acc = addOpt ("city", #city r, encodeCityInfo, acc)
    in
      Mmdb.Map acc
    end

  fun encodeCountry (r : country_record) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("registered_country", #registeredCountry r, encodeCountryInfo, acc)
      val acc = addOpt ("country", #country r, encodeCountryInfo, acc)
      val acc = addOpt ("continent", #continent r, encodeContinent, acc)
    in
      Mmdb.Map acc
    end

  fun encodeAsn (r : asn_record) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("autonomous_system_organization", #autonomousSystemOrganization r, Mmdb.Utf8String, acc)
      val acc = addOpt ("autonomous_system_number", #autonomousSystemNumber r, Mmdb.Uint32, acc)
    in
      Mmdb.Map acc
    end

  fun encodeIsp (r : isp_record) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("organization", #organization r, Mmdb.Utf8String, acc)
      val acc = addOpt ("mobile_network_code", #mobileNetworkCode r, Mmdb.Utf8String, acc)
      val acc = addOpt ("mobile_country_code", #mobileCountryCode r, Mmdb.Utf8String, acc)
      val acc = addOpt ("isp", #isp r, Mmdb.Utf8String, acc)
      val acc = addOpt ("autonomous_system_organization", #autonomousSystemOrganization r, Mmdb.Utf8String, acc)
      val acc = addOpt ("autonomous_system_number", #autonomousSystemNumber r, Mmdb.Uint32, acc)
    in
      Mmdb.Map acc
    end

  fun encodeEnterprise (r : enterprise_record) : Mmdb.value =
    let
      val acc = []
      val acc = addOpt ("traits", #traits r, encodeTraits, acc)
      val acc =
        case #subdivisions r of
          [] => acc
        | subs => ("subdivisions", Mmdb.Array (List.map encodeSubdivision subs)) :: acc
      val acc = addOpt ("registered_country", #registeredCountry r, encodeCountryInfo, acc)
      val acc = addOpt ("postal", #postal r, encodePostal, acc)
      val acc = addOpt ("location", #location r, encodeLocation, acc)
      val acc = addOpt ("country", #country r, encodeCountryInfo, acc)
      val acc = addOpt ("continent", #continent r, encodeContinent, acc)
      val acc = addOpt ("city", #city r, encodeCityInfo, acc)
    in
      Mmdb.Map acc
    end

  (* ---- Direct lookup helpers ---- *)

  fun lookupCity (db, addr) = Option.mapPartial decodeCity (Mmdb.lookup (db, addr))
  fun lookupCountry (db, addr) = Option.mapPartial decodeCountry (Mmdb.lookup (db, addr))
  fun lookupAsn (db, addr) = Option.mapPartial decodeAsn (Mmdb.lookup (db, addr))
  fun lookupIsp (db, addr) = Option.mapPartial decodeIsp (Mmdb.lookup (db, addr))
  fun lookupEnterprise (db, addr) = Option.mapPartial decodeEnterprise (Mmdb.lookup (db, addr))
end
