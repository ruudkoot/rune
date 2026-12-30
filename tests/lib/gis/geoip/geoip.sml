(* libraries: test/unit net/addr gis gis/geoip *)
(* Unit tests for GeoIp (GeoIP2/GeoLite2 City, Country, ASN, ISP, Enterprise codecs
   and localized name selection) (docs/plans/lib/gis.md, M15). *)
structure GisGeoIpTests =
struct
  val check = Expect.that

  fun pfx s = valOf (IpPrefix.fromString s)
  fun addr s = valOf (IpAddr.fromString s)

  fun mkSpec dbType : Mmdb.metadata_spec = {
    ipVersion = 6,
    recordSize = NONE,
    databaseType = dbType,
    languages = ["en", "de", "ja"],
    description = [("en", dbType ^ " test")],
    buildEpoch = NONE
  }

  fun testCityAndLocalization () =
    let
      val cityRec : GeoIp.city_record = {
        continent = SOME {code = SOME "EU", geonameId = SOME 6255148,
                          names = [("en", "Europe"), ("de", "Europa")]},
        country = SOME {isoCode = SOME "DE", geonameId = SOME 2921044,
                        isInEuropeanUnion = true,
                        names = [("en", "Germany"), ("de", "Deutschland")]},
        registeredCountry = SOME {isoCode = SOME "DE", geonameId = SOME 2921044,
                                  isInEuropeanUnion = true,
                                  names = [("en", "Germany")]},
        subdivisions = [{isoCode = SOME "BY", geonameId = SOME 2951839,
                         names = [("en", "Bavaria"), ("de", "Bayern")]}],
        city = SOME {geonameId = SOME 2867714,
                     names = [("en", "Munich"), ("de", "Muenchen")]},
        postal = SOME {code = SOME "80331"},
        location = SOME {
          coord = SOME (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (11.5820, 48.1351)))),
          accuracyRadiusKm = SOME 10,
          metroCode = SOME 0,
          timeZone = SOME "Europe/Berlin"
        }
      }
      val db = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec "GeoLite2-City",
        [(pfx "2001:db8:49::/48", GeoIp.encodeCity cityRec),
         (pfx "198.51.100.0/24", GeoIp.encodeCity cityRec)])))
    in
      check ("localized selection prefers listed lang then en fallback",
        GeoIp.selectName ["fr", "de"] [("en", "Munich"), ("de", "Muenchen")] = SOME "Muenchen"
        andalso GeoIp.selectName ["es"] [("en", "Munich"), ("de", "Muenchen")] = SOME "Munich"
        andalso GeoIp.selectName ["es"] [("ja", "Tokyo")] = SOME "Tokyo"
        andalso GeoIp.selectName ["en"] [] = NONE);
      (case GeoIp.lookupCity (db, addr "2001:db8:49::1") of
         NONE => Expect.fail "expected city record"
       | SOME got =>
           (check ("city name de", Option.mapPartial (GeoIp.cityName ["de"]) (#city got) = SOME "Muenchen");
            check ("country EU flag", Option.map #isInEuropeanUnion (#country got) = SOME true);
            check ("subdivision iso", List.map #isoCode (#subdivisions got) = [SOME "BY"]);
            check ("postal code", Option.mapPartial #code (#postal got) = SOME "80331");
            (case #location got of
               NONE => Expect.fail "expected location"
             | SOME loc =>
                 (check ("timezone", #timeZone loc = SOME "Europe/Berlin");
                  check ("accuracyRadiusKm", #accuracyRadiusKm loc = SOME 10);
                  case #coord loc of
                    NONE => Expect.fail "expected WGS84 coord"
                  | SOME pt =>
                      check ("coord matches WGS84",
                        #srid pt = SOME 4326
                        andalso GeoGeom.equalsExact 1.0e~9
                          (pt, GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (11.5820, 48.1351)))))))));
      check ("v4 lookup in city db works",
        isSome (GeoIp.lookupCity (db, addr "198.51.100.9")));
      check ("unmapped address returns NONE",
        not (isSome (GeoIp.lookupCity (db, addr "2001:db8:ff::1"))))
    end

  fun testCountryAsnIspEnterprise () =
    let
      val cRec : GeoIp.country_record = {
        continent = SOME {code = SOME "NA", geonameId = SOME 6255149, names = [("en", "North America")]},
        country = SOME {isoCode = SOME "US", geonameId = SOME 6252001, isInEuropeanUnion = false,
                        names = [("en", "United States")]},
        registeredCountry = NONE
      }
      val aRec : GeoIp.asn_record = {
        autonomousSystemNumber = SOME 0w4200000001,
        autonomousSystemOrganization = SOME "Private 4-Byte ASN"
      }
      val iRec : GeoIp.isp_record = {
        autonomousSystemNumber = SOME 0w15169,
        autonomousSystemOrganization = SOME "GOOGLE",
        isp = SOME "Google Fiber",
        organization = SOME "Google LLC",
        mobileCountryCode = SOME "310",
        mobileNetworkCode = SOME "260"
      }
      val eRec : GeoIp.enterprise_record = {
        continent = #continent cRec,
        country = #country cRec,
        registeredCountry = NONE,
        subdivisions = [{isoCode = SOME "CA", geonameId = SOME 5332921, names = [("en", "California")]}],
        city = SOME {geonameId = SOME 5391959, names = [("en", "San Francisco")]},
        postal = SOME {code = SOME "94105"},
        location = SOME {
          coord = SOME (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (~122.3933, 37.7898)))),
          accuracyRadiusKm = SOME 5,
          metroCode = SOME 807,
          timeZone = SOME "America/Los_Angeles"
        },
        traits = SOME {
          autonomousSystemNumber = SOME 0w13335,
          autonomousSystemOrganization = SOME "CLOUDFLARENET",
          isp = SOME "Cloudflare",
          organization = SOME "Cloudflare, Inc.",
          domain = SOME "cloudflare.com",
          connectionType = SOME "Corporate",
          userType = SOME "hosting",
          isAnonymousProxy = false,
          isSatelliteProvider = false,
          isAnycast = true
        }
      }
      val dbCountry = Mmdb.build (mkSpec "GeoLite2-Country", [(pfx "8.8.8.0/24", GeoIp.encodeCountry cRec)])
      val dbAsn = Mmdb.build (mkSpec "GeoLite2-ASN", [(pfx "192.0.2.0/24", GeoIp.encodeAsn aRec)])
      val dbIsp = Mmdb.build (mkSpec "GeoIP2-ISP", [(pfx "8.8.4.0/24", GeoIp.encodeIsp iRec)])
      val dbEnt = Mmdb.build (mkSpec "GeoIP2-Enterprise", [(pfx "1.1.1.0/24", GeoIp.encodeEnterprise eRec)])
    in
      check ("country roundtrip",
        case GeoIp.lookupCountry (dbCountry, addr "8.8.8.8") of
          SOME g => Option.mapPartial #isoCode (#country g) = SOME "US"
        | NONE => false);
      check ("asn 4-byte ASN roundtrip",
        case GeoIp.lookupAsn (dbAsn, addr "192.0.2.1") of
          SOME g => #autonomousSystemNumber g = SOME 0w4200000001
                    andalso #autonomousSystemOrganization g = SOME "Private 4-Byte ASN"
        | NONE => false);
      check ("isp roundtrip",
        case GeoIp.lookupIsp (dbIsp, addr "8.8.4.4") of
          SOME g => #isp g = SOME "Google Fiber"
                    andalso #mobileCountryCode g = SOME "310"
                    andalso #mobileNetworkCode g = SOME "260"
        | NONE => false);
      check ("enterprise roundtrip",
        case GeoIp.lookupEnterprise (dbEnt, addr "1.1.1.1") of
          SOME g =>
            (case #traits g of
               SOME tr => #isAnycast tr
                          andalso not (#isAnonymousProxy tr)
                          andalso #domain tr = SOME "cloudflare.com"
                          andalso #autonomousSystemNumber tr = SOME 0w13335
             | NONE => false)
        | NONE => false);
      check ("non-Map Mmdb value decodes to NONE",
        not (isSome (GeoIp.decodeCity (Mmdb.Utf8String "not a map"))));
      Expect.raises ("negative geonameId rejected on encode",
        fn GisError.GisError {code = GisError.InvalidInput, ...} => true | _ => false,
        fn () => ignore (GeoIp.encodeCity {
          continent = NONE, country = NONE, registeredCountry = NONE,
          subdivisions = [],
          city = SOME {geonameId = SOME ~1, names = []},
          postal = NONE, location = NONE
        }));
      Expect.raises ("out-of-range metroCode rejected on encode",
        fn GisError.GisError {code = GisError.InvalidInput, ...} => true | _ => false,
        fn () => ignore (GeoIp.encodeCity {
          continent = NONE, country = NONE, registeredCountry = NONE,
          subdivisions = [], city = NONE, postal = NONE,
          location = SOME {coord = NONE, accuracyRadiusKm = NONE, metroCode = SOME 70000, timeZone = NONE}
        }))
    end

  val tests =
    Test.describe "gis/geoip/geoip"
      [Test.it "city-and-localization" testCityAndLocalization,
       Test.it "country-asn-isp-enterprise" testCountryAsnIspEnterprise]
end

structure GisGeoIpMain = Main (struct val name = "gis/geoip/geoip" val tests = GisGeoIpTests.tests end)
val () = GisGeoIpMain.main ()
