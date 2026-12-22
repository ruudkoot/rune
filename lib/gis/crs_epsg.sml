(* Internal offline EPSG and ESRI CRS catalog for `lib/gis` (M7).
   Not exported from `lib/gis/library.build`. *)
structure GisCrsEpsg =
struct
  datatype shift_spec =
      ShNone
    | Sh3 of real * real * real
    | Sh7 of real * real * real * real * real * real * real

  datatype pm_spec =
      PmGreenwich
    | PmParis
    | PmFerro
    | PmRome

  datatype unit_spec =
      UMetre
    | UDegree
    | UGrad
    | UFoot
    | UUsFoot

  datatype axis_spec =
      AxEN
    | AxNE
    | AxLonLat
    | AxLatLon
    | AxLatLonH
    | AxXYZ
    | AxUp

  datatype method_spec =
      MTmerc
    | MMerc
    | MWebMerc
    | MLcc
    | MAea
    | MStere
    | MSterea
    | MPolarStere
    | MLaea
    | MCea
    | MOmerc
    | MSomerc
    | MCass
    | MPoly
    | MEqdc
    | MKrovak
    | MSinu
    | MEqc
    | MEqEarth
    | MNatEarth
    | MRobin
    | MWintri
    | MMoll
    | MEck4
    | MEck6
    | MWag4
    | MWag7
    | MHammer
    | MAitoff
    | MKav7
    | MBonne
    | MVandg
    | MOrtho
    | MGnom
    | MAeqd
    | MNsper
    | MGeos
    | MGall
    | MBehrmann
    | MIgh

  type datum_spec = {
    name : string,
    epsg : int option,
    ellipsoid : Geodesy.ellipsoid,
    pm : pm_spec,
    shift : shift_spec,
    gridHint : string option
  }

  type proj_spec = {
    method : method_spec,
    lat0 : real,
    lon0 : real,
    lat1 : real,
    lat2 : real,
    k0 : real,
    x0 : real,
    y0 : real,
    azi : real,
    rectAngle : real,
    height : real,
    south : bool,
    zone : int option,
    noUoff : bool
  }

  datatype kind_spec =
      KGeog2D of datum_spec * unit_spec * axis_spec
    | KGeog3D of datum_spec * unit_spec * axis_spec
    | KGeoc of datum_spec * unit_spec * axis_spec
    | KProj of datum_spec * proj_spec * unit_spec * axis_spec
    | KVert of string * unit_spec * string option
    | KComp of int * int

  type entry = {
    auth : string,
    code : int,
    name : string,
    kind : kind_spec
  }

  (* ---- Additional standard ellipsoids ---- *)

  val ellWgs72 = Geodesy.customEllipsoid {name = "WGS 72", a = 6378135.0, invF = 298.26}
  val ellClarke1880Ign = Geodesy.customEllipsoid {name = "Clarke 1880 (IGN)", a = 6378249.2, invF = 293.4660212936269}
  val ellCgcs2000 = Geodesy.customEllipsoid {name = "CGCS2000", a = 6378137.0, invF = 298.257222101}
  val ellIag75 = Geodesy.customEllipsoid {name = "IAG 1975", a = 6378140.0, invF = 298.257}
  val ellSad69 = Geodesy.customEllipsoid {name = "GRS 1967 Modified", a = 6378160.0, invF = 298.25}

  (* ---- Canonical datums ---- *)

  val dWgs84 : datum_spec = {
    name = "World Geodetic System 1984", epsg = SOME 6326,
    ellipsoid = Geodesy.wgs84, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dWgs72 : datum_spec = {
    name = "World Geodetic System 1972", epsg = SOME 6322,
    ellipsoid = ellWgs72, pm = PmGreenwich,
    shift = Sh7 (0.0, 0.0, 4.5, 0.0, 0.0, 0.554, 0.2263), gridHint = NONE
  }
  val dEtrs89 : datum_spec = {
    name = "European Terrestrial Reference System 1989", epsg = SOME 6258,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNad83 : datum_spec = {
    name = "North American Datum 1983", epsg = SOME 6269,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNad83Harn : datum_spec = {
    name = "NAD83 (High Accuracy Reference Network)", epsg = SOME 6152,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNad83_2011 : datum_spec = {
    name = "NAD83 (National Spatial Reference System 2011)", epsg = SOME 1116,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNad83Csrs : datum_spec = {
    name = "NAD83 Canadian Spatial Reference System", epsg = SOME 6140,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNad27 : datum_spec = {
    name = "North American Datum 1927", epsg = SOME 6267,
    ellipsoid = Geodesy.clarke1866, pm = PmGreenwich,
    shift = Sh3 (~8.0, 160.0, 176.0), gridHint = SOME "conus"
  }
  val dOsgb36 : datum_spec = {
    name = "Ordnance Survey of Great Britain 1936", epsg = SOME 6277,
    ellipsoid = Geodesy.airy1830, pm = PmGreenwich,
    shift = Sh7 (446.448, ~125.157, 542.06, 0.15, 0.247, 0.842, ~20.489),
    gridHint = SOME "OSTN15"
  }
  val dAmersfoort : datum_spec = {
    name = "Amersfoort", epsg = SOME 6289,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh7 (565.4171, 50.3319, 465.5524, ~0.398957, 0.343988, ~1.8774, 4.0725),
    gridHint = SOME "rdtrans2018"
  }
  val dDhdn : datum_spec = {
    name = "Deutsches Hauptdreiecksnetz", epsg = SOME 6314,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh7 (598.1, 73.7, 418.2, 0.202, 0.045, ~2.455, 6.7),
    gridHint = SOME "BETA2007"
  }
  val dEd50 : datum_spec = {
    name = "European Datum 1950", epsg = SOME 6230,
    ellipsoid = Geodesy.intl1924, pm = PmGreenwich,
    shift = Sh3 (~87.0, ~98.0, ~121.0), gridHint = NONE
  }
  val dRgf93 : datum_spec = {
    name = "Reseau Geodesique Francais 1993 v1", epsg = SOME 6171,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNtf : datum_spec = {
    name = "Nouvelle Triangulation Francaise", epsg = SOME 6275,
    ellipsoid = ellClarke1880Ign, pm = PmGreenwich,
    shift = Sh3 (~168.0, ~60.0, 320.0), gridHint = NONE
  }
  val dNtfParis : datum_spec = {
    name = "Nouvelle Triangulation Francaise (Paris)", epsg = SOME 6807,
    ellipsoid = ellClarke1880Ign, pm = PmParis,
    shift = Sh3 (~168.0, ~60.0, 320.0), gridHint = NONE
  }
  val dCh1903 : datum_spec = {
    name = "CH1903", epsg = SOME 6149,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh3 (674.374, 15.056, 405.346), gridHint = NONE
  }
  val dCh1903Plus : datum_spec = {
    name = "CH1903+", epsg = SOME 6150,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh3 (674.374, 15.056, 405.346), gridHint = NONE
  }
  val dMgi : datum_spec = {
    name = "Militar-Geographische Institut", epsg = SOME 6312,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh7 (577.326, 90.129, 463.919, 5.137, 1.474, 5.297, 2.4232), gridHint = NONE
  }
  val dPulkovo42 : datum_spec = {
    name = "Pulkovo 1942", epsg = SOME 6284,
    ellipsoid = Geodesy.krassowsky1940, pm = PmGreenwich,
    shift = Sh7 (23.92, ~141.27, ~80.9, 0.0, ~0.35, ~0.82, ~0.12), gridHint = NONE
  }
  val dPulkovo42_58 : datum_spec = {
    name = "Pulkovo 1942(58)", epsg = SOME 6179,
    ellipsoid = Geodesy.krassowsky1940, pm = PmGreenwich,
    shift = Sh7 (2.329, ~147.042, ~92.08, 0.309, ~0.325, ~0.497, 5.69), gridHint = NONE
  }
  val dSjtsk : datum_spec = {
    name = "System of the Unified Trigonometrical Cadastral Network", epsg = SOME 6156,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh7 (570.8, 85.7, 462.8, 4.998, 1.587, 5.261, 3.56), gridHint = NONE
  }
  val dGda94 : datum_spec = {
    name = "Geocentric Datum of Australia 1994", epsg = SOME 6283,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dGda2020 : datum_spec = {
    name = "Geocentric Datum of Australia 2020", epsg = SOME 1168,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNzgd2000 : datum_spec = {
    name = "New Zealand Geodetic Datum 2000", epsg = SOME 6167,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dNzgd49 : datum_spec = {
    name = "New Zealand Geodetic Datum 1949", epsg = SOME 6272,
    ellipsoid = Geodesy.intl1924, pm = PmGreenwich,
    shift = Sh7 (59.47, ~5.04, 187.44, 0.47, ~0.1, 1.024, ~4.5993), gridHint = NONE
  }
  val dJgd2000 : datum_spec = {
    name = "Japanese Geodetic Datum 2000", epsg = SOME 6612,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dJgd2011 : datum_spec = {
    name = "Japanese Geodetic Datum 2011", epsg = SOME 1128,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dTokyo : datum_spec = {
    name = "Tokyo", epsg = SOME 6301,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh3 (~146.414, 507.337, 680.507), gridHint = NONE
  }
  val dCgcs2000 : datum_spec = {
    name = "China 2000", epsg = SOME 1043,
    ellipsoid = ellCgcs2000, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dXian80 : datum_spec = {
    name = "Xian 1980", epsg = SOME 6610,
    ellipsoid = ellIag75, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dSirgas2000 : datum_spec = {
    name = "Sistema de Referencia Geocentrico para las Americas 2000", epsg = SOME 6674,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dSad69 : datum_spec = {
    name = "South American Datum 1969", epsg = SOME 6618,
    ellipsoid = ellSad69, pm = PmGreenwich,
    shift = Sh3 (~66.87, 4.37, ~38.52), gridHint = NONE
  }
  val dHartebeesthoek94 : datum_spec = {
    name = "Hartebeesthoek94", epsg = SOME 6148,
    ellipsoid = Geodesy.wgs84, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dKorea2000 : datum_spec = {
    name = "Geocentric Datum of Korea", epsg = SOME 6737,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dSweref99 : datum_spec = {
    name = "SWEREF99", epsg = SOME 6619,
    ellipsoid = Geodesy.grs80, pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }
  val dRt90 : datum_spec = {
    name = "Rikets koordinatsystem 1990", epsg = SOME 6124,
    ellipsoid = Geodesy.bessel1841, pm = PmGreenwich,
    shift = Sh7 (414.1, 41.3, 603.1, ~0.855, 2.141, ~7.023, 0.0), gridHint = NONE
  }
  val dSphere : datum_spec = {
    name = "Normal Sphere (r=6370997)", epsg = NONE,
    ellipsoid = Geodesy.customEllipsoid {name = "Sphere", a = 6370997.0, invF = 0.0},
    pm = PmGreenwich, shift = ShNone, gridHint = NONE
  }

  val baseProj : proj_spec = {
    method = MTmerc, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
    k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
    height = 0.0, south = false, zone = NONE, noUoff = false
  }

  fun mkProj m f = f {
    method = m, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
    k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
    height = 0.0, south = false, zone = NONE, noUoff = false
  }

  fun tmerc (lat0, lon0, k0, x0, y0) : proj_spec = {
    method = MTmerc, lat0 = lat0, lon0 = lon0, lat1 = 0.0, lat2 = 0.0,
    k0 = k0, x0 = x0, y0 = y0, azi = 0.0, rectAngle = 0.0,
    height = 0.0, south = false, zone = NONE, noUoff = false
  }

  fun utmSpec (z, north) : proj_spec = {
    method = MTmerc, lat0 = 0.0, lon0 = Real.fromInt (z * 6 - 183),
    lat1 = 0.0, lat2 = 0.0, k0 = 0.9996, x0 = 500000.0,
    y0 = if north then 0.0 else 10000000.0,
    azi = 0.0, rectAngle = 0.0, height = 0.0,
    south = not north, zone = SOME z, noUoff = false
  }

  fun lcc2 (lat0, lon0, lat1, lat2, x0, y0) : proj_spec = {
    method = MLcc, lat0 = lat0, lon0 = lon0, lat1 = lat1, lat2 = lat2,
    k0 = 1.0, x0 = x0, y0 = y0, azi = 0.0, rectAngle = 0.0,
    height = 0.0, south = false, zone = NONE, noUoff = false
  }

  fun aeaSpec (lat0, lon0, lat1, lat2, x0, y0) : proj_spec = {
    method = MAea, lat0 = lat0, lon0 = lon0, lat1 = lat1, lat2 = lat2,
    k0 = 1.0, x0 = x0, y0 = y0, azi = 0.0, rectAngle = 0.0,
    height = 0.0, south = false, zone = NONE, noUoff = false
  }

  fun worldProj (m, lat1, name, code) : entry = {
    auth = if code >= 54000 then "ESRI" else "EPSG",
    code = code,
    name = name,
    kind = KProj (dWgs84, {
      method = m, lat0 = 0.0, lon0 = 0.0, lat1 = lat1, lat2 = 0.0,
      k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
      height = 0.0, south = false, zone = NONE, noUoff = false
    }, UMetre, AxEN)
  }

  fun rangeEntries lo hi f =
    let
      fun loop i acc =
        if i > hi then List.rev acc
        else loop (i + 1) (f i :: acc)
    in
      loop lo []
    end

  (* Parametric regional and UTM series *)
  val wgs84UtmNorth = rangeEntries 1 60 (fn z => {
    auth = "EPSG", code = 32600 + z,
    name = "WGS 84 / UTM zone " ^ Int.toString z ^ "N",
    kind = KProj (dWgs84, utmSpec (z, true), UMetre, AxEN)
  })

  val wgs84UtmSouth = rangeEntries 1 60 (fn z => {
    auth = "EPSG", code = 32700 + z,
    name = "WGS 84 / UTM zone " ^ Int.toString z ^ "S",
    kind = KProj (dWgs84, utmSpec (z, false), UMetre, AxEN)
  })

  val etrs89Utm = rangeEntries 28 38 (fn z => {
    auth = "EPSG", code = 25800 + z,
    name = "ETRS89 / UTM zone " ^ Int.toString z ^ "N",
    kind = KProj (dEtrs89, utmSpec (z, true), UMetre, AxEN)
  })

  val nad83Utm = rangeEntries 1 23 (fn z => {
    auth = "EPSG", code = 26900 + z,
    name = "NAD83 / UTM zone " ^ Int.toString z ^ "N",
    kind = KProj (dNad83, utmSpec (z, true), UMetre, AxEN)
  })

  val nad27Utm = rangeEntries 1 23 (fn z => {
    auth = "EPSG", code = 26700 + z,
    name = "NAD27 / UTM zone " ^ Int.toString z ^ "N",
    kind = KProj (dNad27, utmSpec (z, true), UMetre, AxEN)
  })

  val ed50Utm = rangeEntries 28 38 (fn z => {
    auth = "EPSG", code = 23000 + z,
    name = "ED50 / UTM zone " ^ Int.toString z ^ "N",
    kind = KProj (dEd50, utmSpec (z, true), UMetre, AxEN)
  })

  val pulkovoGk = rangeEntries 4 32 (fn z => {
    auth = "EPSG", code = 28400 + z,
    name = "Pulkovo 1942 / Gauss-Kruger zone " ^ Int.toString z,
    kind = KProj (dPulkovo42, tmerc (0.0, Real.fromInt (z * 6 - 3), 1.0,
      Real.fromInt z * 1000000.0 + 500000.0, 0.0), UMetre, AxNE)
  })

  val dhdnGk = rangeEntries 2 5 (fn z => {
    auth = "EPSG", code = 31464 + z,
    name = "DHDN / 3-degree Gauss-Kruger zone " ^ Int.toString z,
    kind = KProj (dDhdn, tmerc (0.0, Real.fromInt (z * 3), 1.0,
      Real.fromInt z * 1000000.0 + 500000.0, 0.0), UMetre, AxNE)
  })

  val mga94 = rangeEntries 48 58 (fn z => {
    auth = "EPSG", code = 28300 + z,
    name = "GDA94 / MGA zone " ^ Int.toString z,
    kind = KProj (dGda94, utmSpec (z, false), UMetre, AxEN)
  })

  val mga2020 = rangeEntries 48 58 (fn z => {
    auth = "EPSG", code = 7800 + z,
    name = "GDA2020 / MGA zone " ^ Int.toString z,
    kind = KProj (dGda2020, utmSpec (z, false), UMetre, AxEN)
  })

  val sirgasUtm = rangeEntries 17 25 (fn z => {
    auth = "EPSG", code = 31954 + z,
    name = "SIRGAS 2000 / UTM zone " ^ Int.toString z ^ "S",
    kind = KProj (dSirgas2000, utmSpec (z, false), UMetre, AxEN)
  })

  val saLo = rangeEntries 0 9 (fn i =>
    let
      val cm = 15 + i * 2
    in {
      auth = "EPSG", code = 2046 + i,
      name = "Hartebeesthoek94 / Lo" ^ Int.toString cm,
      kind = KProj (dHartebeesthoek94, tmerc (0.0, Real.fromInt cm, 1.0, 0.0, 0.0), UMetre, AxEN)
    } end)

  (* Curated Japan JGD2000 / JGD2011 19 zones (2443..2461, 6669..6687) *)
  val jpnOrigins = Vector.fromList [
    (33.0, 129.5), (33.0, 131.0), (36.0, 132.16666666666666),
    (33.0, 133.5), (36.0, 134.33333333333334), (36.0, 136.0),
    (36.0, 137.16666666666666), (36.0, 138.5), (36.0, 139.83333333333334),
    (40.0, 140.83333333333334), (44.0, 140.25), (44.0, 142.25),
    (44.0, 144.25), (26.0, 142.0), (26.0, 127.5),
    (26.0, 124.0), (26.0, 131.0), (20.0, 136.0), (26.0, 154.0)
  ]

  val jgd2000Zones = rangeEntries 0 18 (fn i =>
    let val (lat0, lon0) = Vector.sub (jpnOrigins, i) in {
      auth = "EPSG", code = 2443 + i,
      name = "JGD2000 / Japan Plane Rectangular CS " ^ Int.toString (i + 1),
      kind = KProj (dJgd2000, tmerc (lat0, lon0, 0.9999, 0.0, 0.0), UMetre, AxNE)
    } end)

  val jgd2011Zones = rangeEntries 0 18 (fn i =>
    let val (lat0, lon0) = Vector.sub (jpnOrigins, i) in {
      auth = "EPSG", code = 6669 + i,
      name = "JGD2011 / Japan Plane Rectangular CS " ^ Int.toString (i + 1),
      kind = KProj (dJgd2011, tmerc (lat0, lon0, 0.9999, 0.0, 0.0), UMetre, AxNE)
    } end)

  val curatedEntries : entry list = [
    (* Geographic 2D / 3D and Geocentric *)
    {auth = "EPSG", code = 4326, name = "WGS 84", kind = KGeog2D (dWgs84, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4979, name = "WGS 84", kind = KGeog3D (dWgs84, UDegree, AxLatLonH)},
    {auth = "EPSG", code = 4978, name = "WGS 84", kind = KGeoc (dWgs84, UMetre, AxXYZ)},
    {auth = "OGC", code = 84, name = "WGS 84 (CRS84)", kind = KGeog2D (dWgs84, UDegree, AxLonLat)},
    {auth = "EPSG", code = 4322, name = "WGS 72", kind = KGeog2D (dWgs72, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4258, name = "ETRS89", kind = KGeog2D (dEtrs89, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4937, name = "ETRS89", kind = KGeog3D (dEtrs89, UDegree, AxLatLonH)},
    {auth = "EPSG", code = 4936, name = "ETRS89", kind = KGeoc (dEtrs89, UMetre, AxXYZ)},
    {auth = "EPSG", code = 4269, name = "NAD83", kind = KGeog2D (dNad83, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4152, name = "NAD83(HARN)", kind = KGeog2D (dNad83Harn, UDegree, AxLatLon)},
    {auth = "EPSG", code = 6318, name = "NAD83(2011)", kind = KGeog2D (dNad83_2011, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4617, name = "NAD83(CSRS)", kind = KGeog2D (dNad83Csrs, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4267, name = "NAD27", kind = KGeog2D (dNad27, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4277, name = "OSGB36", kind = KGeog2D (dOsgb36, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4289, name = "Amersfoort", kind = KGeog2D (dAmersfoort, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4314, name = "DHDN", kind = KGeog2D (dDhdn, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4230, name = "ED50", kind = KGeog2D (dEd50, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4171, name = "RGF93 v1", kind = KGeog2D (dRgf93, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4275, name = "NTF", kind = KGeog2D (dNtf, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4807, name = "NTF (Paris)", kind = KGeog2D (dNtfParis, UGrad, AxLatLon)},
    {auth = "EPSG", code = 4149, name = "CH1903", kind = KGeog2D (dCh1903, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4150, name = "CH1903+", kind = KGeog2D (dCh1903Plus, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4312, name = "MGI", kind = KGeog2D (dMgi, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4284, name = "Pulkovo 1942", kind = KGeog2D (dPulkovo42, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4283, name = "GDA94", kind = KGeog2D (dGda94, UDegree, AxLatLon)},
    {auth = "EPSG", code = 7844, name = "GDA2020", kind = KGeog2D (dGda2020, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4167, name = "NZGD2000", kind = KGeog2D (dNzgd2000, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4272, name = "NZGD49", kind = KGeog2D (dNzgd49, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4612, name = "JGD2000", kind = KGeog2D (dJgd2000, UDegree, AxLatLon)},
    {auth = "EPSG", code = 6668, name = "JGD2011", kind = KGeog2D (dJgd2011, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4301, name = "Tokyo", kind = KGeog2D (dTokyo, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4490, name = "CGCS2000", kind = KGeog2D (dCgcs2000, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4610, name = "Xian 1980", kind = KGeog2D (dXian80, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4674, name = "SIRGAS 2000", kind = KGeog2D (dSirgas2000, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4291, name = "SAD69", kind = KGeog2D (dSad69, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4148, name = "Hartebeesthoek94", kind = KGeog2D (dHartebeesthoek94, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4737, name = "Korea 2000", kind = KGeog2D (dKorea2000, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4619, name = "SWEREF99", kind = KGeog2D (dSweref99, UDegree, AxLatLon)},
    {auth = "EPSG", code = 4124, name = "RT90", kind = KGeog2D (dRt90, UDegree, AxLatLon)},

    (* Vertical CRSs *)
    {auth = "EPSG", code = 3855, name = "EGM2008 height", kind = KVert ("EGM2008 geoid", UMetre, SOME "egm08")},
    {auth = "EPSG", code = 5773, name = "EGM96 height", kind = KVert ("EGM96 geoid", UMetre, SOME "egm96")},
    {auth = "EPSG", code = 5703, name = "NAVD88 height", kind = KVert ("North American Vertical Datum 1988", UMetre, NONE)},
    {auth = "EPSG", code = 5701, name = "ODN height", kind = KVert ("Ordnance Datum Newlyn", UMetre, NONE)},

    (* Major Projected CRSs *)
    {auth = "EPSG", code = 3857, name = "WGS 84 / Pseudo-Mercator",
      kind = KProj (dWgs84, {
        method = MWebMerc, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3785, name = "Popular Visualisation CRS / Mercator",
      kind = KProj (dWgs84, {
        method = MWebMerc, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3395, name = "WGS 84 / World Mercator",
      kind = KProj (dWgs84, {
        method = MMerc, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 32661, name = "WGS 84 / UPS North (N,E)",
      kind = KProj (dWgs84, {
        method = MPolarStere, lat0 = 90.0, lon0 = 0.0, lat1 = 90.0, lat2 = 0.0,
        k0 = 0.994, x0 = 2000000.0, y0 = 2000000.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxNE)},
    {auth = "EPSG", code = 32761, name = "WGS 84 / UPS South (N,E)",
      kind = KProj (dWgs84, {
        method = MPolarStere, lat0 = ~90.0, lon0 = 0.0, lat1 = ~90.0, lat2 = 0.0,
        k0 = 0.994, x0 = 2000000.0, y0 = 2000000.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = true, zone = NONE, noUoff = false
      }, UMetre, AxNE)},
    {auth = "EPSG", code = 3031, name = "WGS 84 / Antarctic Polar Stereographic",
      kind = KProj (dWgs84, {
        method = MPolarStere, lat0 = ~90.0, lon0 = 0.0, lat1 = ~71.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = true, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3413, name = "WGS 84 / NSIDC Sea Ice Polar Stereographic North",
      kind = KProj (dWgs84, {
        method = MPolarStere, lat0 = 90.0, lon0 = ~45.0, lat1 = 70.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3995, name = "WGS 84 / Arctic Polar Stereographic",
      kind = KProj (dWgs84, {
        method = MPolarStere, lat0 = 90.0, lon0 = 0.0, lat1 = 71.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 27700, name = "OSGB36 / British National Grid",
      kind = KProj (dOsgb36, tmerc (49.0, ~2.0, 0.9996012717, 400000.0, ~100000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 28992, name = "Amersfoort / RD New",
      kind = KProj (dAmersfoort, {
        method = MSterea, lat0 = 52.15616055555555, lon0 = 5.38763888888889,
        lat1 = 0.0, lat2 = 0.0, k0 = 0.9999079, x0 = 155000.0, y0 = 463000.0,
        azi = 0.0, rectAngle = 0.0, height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 2154, name = "RGF93 v1 / Lambert-93",
      kind = KProj (dRgf93, lcc2 (46.5, 3.0, 49.0, 44.0, 700000.0, 6600000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 27572, name = "NTF (Paris) / Lambert zone II",
      kind = KProj (dNtfParis, {
        method = MLcc, lat0 = 46.8, lon0 = 0.0, lat1 = 46.8, lat2 = 46.8,
        k0 = 0.99987742, x0 = 600000.0, y0 = 2200000.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3035, name = "ETRS89-extended / LAEA Europe",
      kind = KProj (dEtrs89, {
        method = MLaea, lat0 = 52.0, lon0 = 10.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 4321000.0, y0 = 3210000.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxNE)},
    {auth = "EPSG", code = 3034, name = "ETRS89-extended / LCC Europe",
      kind = KProj (dEtrs89, lcc2 (52.0, 10.0, 35.0, 65.0, 4000000.0, 2800000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 2056, name = "CH1903+ / LV95",
      kind = KProj (dCh1903Plus, {
        method = MSomerc, lat0 = 46.95240555555556, lon0 = 7.439583333333333,
        lat1 = 0.0, lat2 = 0.0, k0 = 1.0, x0 = 2600000.0, y0 = 1200000.0,
        azi = 0.0, rectAngle = 0.0, height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 21781, name = "CH1903 / LV03",
      kind = KProj (dCh1903, {
        method = MSomerc, lat0 = 46.95240555555556, lon0 = 7.439583333333333,
        lat1 = 0.0, lat2 = 0.0, k0 = 1.0, x0 = 600000.0, y0 = 200000.0,
        azi = 0.0, rectAngle = 0.0, height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 31287, name = "MGI / Austria Lambert",
      kind = KProj (dMgi, lcc2 (47.5, 13.33333333333333, 49.0, 46.0, 400000.0, 400000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 31255, name = "MGI / Austria GK Central",
      kind = KProj (dMgi, tmerc (0.0, 13.33333333333333, 1.0, 0.0, ~5000000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 31256, name = "MGI / Austria GK East",
      kind = KProj (dMgi, tmerc (0.0, 16.33333333333333, 1.0, 0.0, ~5000000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 31254, name = "MGI / Austria GK West",
      kind = KProj (dMgi, tmerc (0.0, 10.33333333333333, 1.0, 0.0, ~5000000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 3006, name = "SWEREF99 TM",
      kind = KProj (dSweref99, tmerc (0.0, 15.0, 0.9996, 500000.0, 0.0), UMetre, AxNE)},
    {auth = "EPSG", code = 3021, name = "RT90 2.5 gon V",
      kind = KProj (dRt90, tmerc (0.0, 15.80827777777778, 1.0, 1500000.0, 0.0), UMetre, AxNE)},
    {auth = "EPSG", code = 3067, name = "ETRS89 / TM35FIN(E,N)",
      kind = KProj (dEtrs89, tmerc (0.0, 27.0, 0.9996, 500000.0, 0.0), UMetre, AxEN)},
    {auth = "EPSG", code = 2180, name = "ETRF2000-PL / CS92",
      kind = KProj (dEtrs89, tmerc (0.0, 19.0, 0.9993, 500000.0, ~5300000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 3844, name = "Pulkovo 1942(58) / Stereo70",
      kind = KProj (dPulkovo42_58, {
        method = MSterea, lat0 = 46.0, lon0 = 25.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 0.99975, x0 = 500000.0, y0 = 500000.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxNE)},
    {auth = "EPSG", code = 5514, name = "S-JTSK / Krovak East North",
      kind = KProj (dSjtsk, {
        method = MKrovak, lat0 = 49.5, lon0 = 24.83333333333333, lat1 = 0.0, lat2 = 0.0,
        k0 = 0.9999, x0 = 0.0, y0 = 0.0, azi = 30.28813975277778, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3112, name = "GDA94 / Geoscience Australia Lambert",
      kind = KProj (dGda94, lcc2 (0.0, 134.0, ~18.0, ~36.0, 0.0, 0.0), UMetre, AxEN)},
    {auth = "EPSG", code = 7845, name = "GDA2020 / Geoscience Australia Lambert",
      kind = KProj (dGda2020, lcc2 (0.0, 134.0, ~18.0, ~36.0, 0.0, 0.0), UMetre, AxEN)},
    {auth = "EPSG", code = 2193, name = "NZGD2000 / New Zealand Transverse Mercator 2000",
      kind = KProj (dNzgd2000, tmerc (0.0, 173.0, 0.9996, 1600000.0, 10000000.0), UMetre, AxNE)},
    {auth = "EPSG", code = 5070, name = "NAD83 / Conus Albers",
      kind = KProj (dNad83, aeaSpec (23.0, ~96.0, 29.5, 45.5, 0.0, 0.0), UMetre, AxEN)},
    {auth = "EPSG", code = 5072, name = "NAD83(2011) / Conus Albers",
      kind = KProj (dNad83_2011, aeaSpec (23.0, ~96.0, 29.5, 45.5, 0.0, 0.0), UMetre, AxEN)},
    {auth = "EPSG", code = 2163, name = "US National Atlas Equal Area",
      kind = KProj (dSphere, {
        method = MLaea, lat0 = 45.0, lon0 = ~100.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 3310, name = "NAD83 / California Albers",
      kind = KProj (dNad83, aeaSpec (0.0, ~120.0, 34.0, 40.5, 0.0, ~4000000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 3395, name = "WGS 84 / World Mercator",
      kind = KProj (dWgs84, {
        method = MMerc, lat0 = 0.0, lon0 = 0.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    (* US State Plane NAD83 (US survey foot & metre) *)
    {auth = "EPSG", code = 2229, name = "NAD83 / California zone 5 (ftUS)",
      kind = KProj (dNad83, lcc2 (33.5, ~118.0, 35.46666666666667, 34.03333333333333,
        2000000.0, 500000.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2230, name = "NAD83 / California zone 6 (ftUS)",
      kind = KProj (dNad83, lcc2 (32.16666666666666, ~116.25, 33.88333333333333, 32.78333333333333,
        2000000.0, 500000.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2248, name = "NAD83 / Maryland (ftUS)",
      kind = KProj (dNad83, lcc2 (37.66666666666666, ~77.0, 39.45, 38.3,
        400000.0, 0.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2249, name = "NAD83 / Massachusetts Mainland (ftUS)",
      kind = KProj (dNad83, lcc2 (41.0, ~71.5, 42.68333333333333, 41.71666666666667,
        200000.0, 750000.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2263, name = "NAD83 / New York Long Island (ftUS)",
      kind = KProj (dNad83, lcc2 (40.16666666666666, ~74.0, 41.03333333333333, 40.66666666666666,
        300000.0, 0.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2272, name = "NAD83 / Pennsylvania South (ftUS)",
      kind = KProj (dNad83, lcc2 (39.33333333333334, ~77.75, 40.96666666666667, 39.93333333333333,
        600000.0, 0.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2277, name = "NAD83 / Texas Central (ftUS)",
      kind = KProj (dNad83, lcc2 (29.66666666666667, ~100.3333333333333, 31.88333333333333, 30.11666666666667,
        700000.0, 3000000.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2285, name = "NAD83 / Washington North (ftUS)",
      kind = KProj (dNad83, lcc2 (47.0, ~120.8333333333333, 48.73333333333333, 47.5,
        500000.0, 0.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 2286, name = "NAD83 / Washington South (ftUS)",
      kind = KProj (dNad83, lcc2 (45.33333333333334, ~120.5, 47.33333333333334, 45.83333333333334,
        500000.0, 0.0), UUsFoot, AxEN)},
    {auth = "EPSG", code = 26943, name = "NAD83 / California zone 3",
      kind = KProj (dNad83, lcc2 (36.5, ~120.5, 38.43333333333333, 37.06666666666667,
        2000000.0, 500000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 26986, name = "NAD83 / Massachusetts Mainland",
      kind = KProj (dNad83, lcc2 (41.0, ~71.5, 42.68333333333333, 41.71666666666667,
        200000.0, 750000.0), UMetre, AxEN)},
    {auth = "EPSG", code = 32118, name = "NAD83 / New York Long Island",
      kind = KProj (dNad83, lcc2 (40.16666666666666, ~74.0, 41.03333333333333, 40.66666666666666,
        300000.0, 0.0), UMetre, AxEN)},

    (* Global / Thematic Projections *)
    worldProj (MEqEarth, 0.0, "WGS 84 / Equal Earth Greenwich", 8857),
    {auth = "EPSG", code = 8858, name = "WGS 84 / Equal Earth Americas",
      kind = KProj (dWgs84, {
        method = MEqEarth, lat0 = 0.0, lon0 = ~90.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    {auth = "EPSG", code = 8859, name = "WGS 84 / Equal Earth Asia-Pacific",
      kind = KProj (dWgs84, {
        method = MEqEarth, lat0 = 0.0, lon0 = 150.0, lat1 = 0.0, lat2 = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, azi = 0.0, rectAngle = 0.0,
        height = 0.0, south = false, zone = NONE, noUoff = false
      }, UMetre, AxEN)},
    worldProj (MEqc, 0.0, "WGS 84 / World Equidistant Cylindrical", 4087),
    worldProj (MSinu, 0.0, "World_Sinusoidal", 54008),
    worldProj (MMoll, 0.0, "World_Mollweide", 54009),
    worldProj (MEck6, 0.0, "World_Eckert_VI", 54010),
    worldProj (MEck4, 0.0, "World_Eckert_IV", 54012),
    worldProj (MVandg, 0.0, "World_Van_der_Grinten_I", 54029),
    worldProj (MRobin, 0.0, "World_Robinson", 54030),
    worldProj (MAeqd, 0.0, "World_Azimuthal_Equidistant", 54032),
    worldProj (MCea, 0.0, "World_Cylindrical_Equal_Area", 54034),
    worldProj (MWintri, 50.467, "World_Winkel_Tripel_NGS", 54042),

    (* Compound CRSs *)
    {auth = "EPSG", code = 7405, name = "OSGB36 / British National Grid + ODN height", kind = KComp (27700, 5701)},
    {auth = "EPSG", code = 9518, name = "WGS 84 + EGM2008 height", kind = KComp (4326, 3855)},
    {auth = "EPSG", code = 6349, name = "NAD83(2011) + NAVD88 height", kind = KComp (6318, 5703)}
  ]

  val allEntries : entry list =
    curatedEntries @ wgs84UtmNorth @ wgs84UtmSouth @ etrs89Utm @ nad83Utm @
    nad27Utm @ ed50Utm @ pulkovoGk @ dhdnGk @ mga94 @ mga2020 @ sirgasUtm @
    saLo @ jgd2000Zones @ jgd2011Zones
end
