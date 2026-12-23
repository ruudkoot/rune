(* Standalone Rune-only example: Build a custom pointer-deduplicated MaxMind
   MMDB v2 database from IpTrie, serialize to bytes & file, reload via
   Mmdb/GeoIp, and map IPv4, IPv6, and IPv4-in-IPv6 client addresses to
   WGS84 GeoGeom.point coordinates, City/Country/ASN records, and geodesic
   distances.
   Supports optional --out DIR and -h/--help. *)
structure GeoIpMmdbBuildAndLookupExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("geoip_mmdb_build_and_lookup failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun mkCityVal {
    iso : string, countryNames : (string * string) list,
    cityNames : (string * string) list, postal : string,
    lon : real, lat : real, tz : string,
    asn : Word32.word, asOrg : string
  } : Mmdb.value =
    let
      val cityVal = GeoIp.encodeCity {
        continent = SOME {code = SOME "EU", geonameId = SOME 6255148, names = [("en", "Europe")]},
        country = SOME {isoCode = SOME iso, geonameId = SOME 1, isInEuropeanUnion = true, names = countryNames},
        registeredCountry = NONE,
        subdivisions = [],
        city = SOME {geonameId = SOME 2, names = cityNames},
        postal = SOME {code = SOME postal},
        location = SOME {
          coord = SOME (GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (lon, lat)))),
          accuracyRadiusKm = SOME 10,
          metroCode = NONE,
          timeZone = SOME tz
        }
      }
      val asnVal = GeoIp.encodeAsn {
        autonomousSystemNumber = SOME asn,
        autonomousSystemOrganization = SOME asOrg
      }
    in
      case (cityVal, asnVal) of
        (Mmdb.Map cFields, Mmdb.Map aFields) => Mmdb.Map (cFields @ aFields)
      | _ => cityVal
    end

  fun pfx (s : string) : IpPrefix.t =
    case IpPrefix.fromString s of
      SOME p => p
    | NONE => raise Fail ("bad prefix: " ^ s)

  fun addr (s : string) : IpAddr.t =
    case IpAddr.fromString s of
      SOME a => a
    | NONE => raise Fail ("bad ip: " ^ s)

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        val amsRec = mkCityVal {
          iso = "NL", countryNames = [("en", "Netherlands"), ("nl", "Nederland")],
          cityNames = [("en", "Amsterdam"), ("de", "Amsterdam")], postal = "1012",
          lon = 4.9041, lat = 52.3676, tz = "Europe/Amsterdam",
          asn = 0w1200, asOrg = "AMS-IX"
        }
        val amsDatacenterRec = mkCityVal {
          iso = "NL", countryNames = [("en", "Netherlands"), ("nl", "Nederland")],
          cityNames = [("en", "Amsterdam"), ("de", "Amsterdam")], postal = "1098",
          lon = 4.9490, lat = 52.3564, tz = "Europe/Amsterdam",
          asn = 0w1200, asOrg = "AMS-IX Science Park"
        }
        val munichRec = mkCityVal {
          iso = "DE", countryNames = [("en", "Germany"), ("de", "Deutschland")],
          cityNames = [("en", "Munich"), ("de", "Muenchen")], postal = "80331",
          lon = 11.5820, lat = 48.1351, tz = "Europe/Berlin",
          asn = 0w3320, asOrg = "Deutsche Telekom"
        }
        val dublinRec = mkCityVal {
          iso = "IE", countryNames = [("en", "Ireland")],
          cityNames = [("en", "Dublin")], postal = "D02",
          lon = ~6.2603, lat = 53.3498, tz = "Europe/Dublin",
          asn = 0w16509, asOrg = "Amazon-02"
        }

        (* 1. Build IpTrie with shared maps/sub-entries and overlapping prefix *)
        val trie0 = IpTrie.empty
        val trie1 = IpTrie.insert (trie0, pfx "198.51.100.0/24", amsRec)
        val trie2 = IpTrie.insert (trie1, pfx "198.51.100.128/25", amsDatacenterRec)
        val trie3 = IpTrie.insert (trie2, pfx "203.0.113.0/24", dublinRec)
        val trie4 = IpTrie.insert (trie3, pfx "2001:db8:1::/48", munichRec)
        val trie5 = IpTrie.insert (trie4, pfx "2001:db8:2::/48", amsRec)

        val spec : Mmdb.metadata_spec = {
          ipVersion = 6,
          recordSize = SOME 28,
          databaseType = "GeoLite2-City-Custom",
          languages = ["en", "de", "nl"],
          description = [("en", "Synthetic Rune GIS GeoIP2 v2 database")],
          buildEpoch = SOME 0w1766294400
        }
        val dbBuilt = Mmdb.fromIpTrie (spec, trie5)
        val mmdbBytes = Mmdb.toBytes dbBuilt
        val mmdbPath = OS.Path.concat (dir, "geoip_custom.mmdb")
        val () = Mmdb.writeFile (mmdbPath, dbBuilt)

        (* 2. Reload MMDB from disk and verify trie & metadata round-trip *)
        val db = Mmdb.fromFile mmdbPath
        val meta = Mmdb.metadata db
        val () = need (#ipVersion meta = 6 andalso #recordSize meta = 28 andalso
                       #databaseType meta = "GeoLite2-City-Custom",
                       "MMDB metadata mismatch")
        val reloadedTrie = Mmdb.toIpTrie db
        val () = need (IpTrie.size reloadedTrie = 5, "expected 5 prefixes in reloaded IpTrie")

        (* 3. Lookup IPv4, longest-prefix override, IPv4-in-IPv6, and native IPv6 *)
        val ipAmsBroad = addr "198.51.100.10"
        val ipAmsDc = addr "198.51.100.200"
        val ipAmsMapped = addr "::ffff:198.51.100.200"
        val ipMunichV6 = addr "2001:db8:1::42"

        val cityBroad = Option.valOf (GeoIp.lookupCity (db, ipAmsBroad))
        val cityDc = Option.valOf (GeoIp.lookupCity (db, ipAmsDc))
        val cityMapped = Option.valOf (GeoIp.lookupCity (db, ipAmsMapped))
        val cityMunich = Option.valOf (GeoIp.lookupCity (db, ipMunichV6))
        val ctryMunich = Option.valOf (GeoIp.lookupCountry (db, ipMunichV6))
        val asnMunich = Option.valOf (GeoIp.lookupAsn (db, ipMunichV6))

        val () = need (Option.mapPartial #code (#postal cityBroad) = SOME "1012",
                       "expected broad /24 match for 198.51.100.10")
        val () = need (Option.mapPartial #code (#postal cityDc) = SOME "1098",
                       "expected /25 longest-prefix override for 198.51.100.200")
        val () = need (Option.mapPartial #code (#postal cityMapped) = SOME "1098",
                       "expected IPv4-in-IPv6 ::ffff: lookup to match 198.51.100.128/25")
        val () = need (Option.mapPartial (GeoIp.cityName ["de", "en"]) (#city cityMunich) = SOME "Muenchen",
                       "localized German city name mismatch")
        val () = need (Option.mapPartial #isoCode (#country ctryMunich) = SOME "DE" andalso
                       #autonomousSystemNumber asnMunich = SOME 0w3320,
                       "Country/ASN lookup mismatch")

        (* 4. Map IP locations to GeoGeom.point & compute Karney geodesic distance *)
        val ptAms = Option.valOf (#coord (Option.valOf (#location cityDc)))
        val ptMun = Option.valOf (#coord (Option.valOf (#location cityMunich)))
        val (lon1, lat1) =
          case #geom ptAms of GeoGeom.Point (SOME c) => (#x c, #y c) | _ => raise Fail "bad ptAms"
        val (lon2, lat2) =
          case #geom ptMun of GeoGeom.Point (SOME c) => (#x c, #y c) | _ => raise Fail "bad ptMun"
        val distKm = #sMeters (Geodesy.inverse Geodesy.wgs84 {
          lat1Deg = lat1, lon1Deg = lon1, lat2Deg = lat2, lon2Deg = lon2
        }) / 1000.0
        val () = need (distKm > 650.0 andalso distKm < 680.0,
                       "unexpected Amsterdam->Munich geodesic distance")
      in
        print "GeoIP2 & MMDB v2 Build/Lookup Example\n";
        print ("  MMDB: bytes=" ^ Int.toString (Word8Vector.length mmdbBytes) ^
               " nodes=" ^ Int.toString (#nodeCount meta) ^
               " recordSize=" ^ Int.toString (#recordSize meta) ^
               " prefixes=" ^ Int.toString (IpTrie.size reloadedTrie) ^ "\n");
        print ("  Lookups: 198.51.100.200->postal=" ^
               Option.getOpt (Option.mapPartial #code (#postal cityDc), "?") ^
               " (mapped=1098)" ^
               " 2001:db8:1::42->" ^
               Option.getOpt (Option.mapPartial (GeoIp.cityName ["de", "en"]) (#city cityMunich), "?") ^
               " AS" ^ Word32.fmt StringCvt.DEC (Option.valOf (#autonomousSystemNumber asnMunich)) ^ "\n");
        print ("  Geodesy: AMS(" ^ fmt2 lon1 ^ "," ^ fmt2 lat1 ^ ")->MUC(" ^
               fmt2 lon2 ^ "," ^ fmt2 lat2 ^ ")=" ^ fmt2 distKm ^ "km\n");
        case outOpt of
          NONE => ()
        | SOME d => print ("  saved: " ^ d ^ " (geoip_custom.mmdb)\n")
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: geoip_mmdb_build_and_lookup [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GeoIpMmdbBuildAndLookupExample.main ()
