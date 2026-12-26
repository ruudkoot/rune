(* Multi-backend Solar System ephemeris engine: fast built-in ERFA Epv00,
   full untruncated IMCCE VSOP87 + full untruncated ELP2000-82B, O(1)-memory
   pure-SML JPL NAIF SPICE DAF/SPK & JPL DE binary readers, PCK/LSK text
   kernels, physical ephemerides, and observational phenomena.

   Area: Science and engineering *)
signature ASTRO_EPHEM =
sig
  (* ---- Bodies & State Vectors ---- *)

  (* Standard Solar System bodies with NAIF SPICE integer ID mappings. *)
  datatype body =
      SolarSystemBarycenter (* NAIF 0 *)
    | MercuryBarycenter     (* NAIF 1 *)
    | VenusBarycenter       (* NAIF 2 *)
    | EarthMoonBarycenter   (* NAIF 3 *)
    | MarsBarycenter        (* NAIF 4 *)
    | JupiterBarycenter     (* NAIF 5 *)
    | SaturnBarycenter      (* NAIF 6 *)
    | UranusBarycenter      (* NAIF 7 *)
    | NeptuneBarycenter     (* NAIF 8 *)
    | PlutoBarycenter       (* NAIF 9 *)
    | Sun                   (* NAIF 10 *)
    | Mercury               (* NAIF 199 *)
    | Venus                 (* NAIF 299 *)
    | Earth                 (* NAIF 399 *)
    | Moon                  (* NAIF 301 *)
    | Mars                  (* NAIF 499 *)
    | Jupiter               (* NAIF 599 *)
    | Saturn                (* NAIF 699 *)
    | Uranus                (* NAIF 799 *)
    | Neptune               (* NAIF 899 *)
    | Pluto                 (* NAIF 999 *)
    | NaifId of int         (* Arbitrary NAIF SPICE integer ID (satellites, asteroids, spacecraft). *)

  (* ICRF barycentric/relative Cartesian state `{posKm, velKmS}` in km and km/s. *)
  type state_km = {
    posKm : AstroConst.vec3,
    velKmS : AstroConst.vec3
  }

  (* Aberration & light-time mode matching NAIF SPICE `abcorr`. *)
  datatype light_time_mode =
      Geometric (* Instantaneous geometric state (no light-time or aberration). *)
    | LightTime (* Astrometric position corrected for one-way light travel time (`LT`). *)
    | Apparent  (* Full apparent place including light time and stellar aberration (`LT+S`). *)

  (* ---- Ephemeris Providers & Binary Kernels ---- *)

  (* Open handle to an $O(1)$-memory random-access NAIF SPICE DAF/SPK binary file. *)
  type spk_kernel

  (* Open handle to an $O(1)$-memory random-access JPL DE binary ephemeris (DE405-DE440). *)
  type jpl_de_kernel

  (* Metadata summary of a single SPK segment inside a DAF file. *)
  type spk_segment_info = {
    targetId : int,
    centerId : int,
    frameId : int,
    dataType : int,      (* SPK Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21. *)
    startEtSec : real,   (* TDB seconds past J2000.0. *)
    stopEtSec : real,
    descriptor : string
  }

  (* Parsed NAIF text kernel (`PCK` planetary constants or `LSK` leapseconds). *)
  type text_kernel

  (* Unified ephemeris provider combining built-in analytical series and external binary kernels. *)
  datatype provider =
      BuiltInEpv00              (* Fast built-in ERFA `iauEpv00` Earth/Sun state (~10 m / 0.005 mas). *)
    | BuiltInFull               (* Full untruncated IMCCE VSOP87 (Mercury-Neptune) + full ELP2000-82B (Moon) + Pluto. *)
    | SpkStack of spk_kernel list (* Priority-ordered list of SPICE SPK kernels with automatic center-chaining. *)
    | JplDe of jpl_de_kernel    (* Binary JPL DE405/DE421/DE430/DE440 Chebyshev kernel. *)

  (* ---- NAIF IDs & Kernel I/O ---- *)

  (* `bodyToNaifId b` returns the canonical NAIF integer ID of `b`. *)
  val bodyToNaifId : body -> int

  (* `openSpk lim src` indexes DAF/SPK headers from `src` in $O(1)$ data memory without reading Chebyshev records. *)
  val openSpk : AstroError.limits -> ByteSource.source -> spk_kernel

  (* `spkSegments k` lists metadata for every SPK segment indexed in `k`. *)
  val spkSegments : spk_kernel -> spk_segment_info list

  (* `closeSpk k` releases the underlying `ByteSource` of `k` (idempotent). *)
  val closeSpk : spk_kernel -> unit

  (* `openJplDe lim src` indexes a binary JPL DE file (auto-detecting endianness, DE number, and constants). *)
  val openJplDe : AstroError.limits -> ByteSource.source -> jpl_de_kernel

  (* `jplDeInfo k` returns metadata `{deNumber, startJd, stopJd, stepDays, auKm, emrat}` of `k`. *)
  val jplDeInfo : jpl_de_kernel -> {
    deNumber : int,
    startJd : real,
    stopJd : real,
    stepDays : real,
    auKm : real,
    emrat : real
  }

  (* `closeJplDe k` releases the underlying `ByteSource` of `k`. *)
  val closeJplDe : jpl_de_kernel -> unit

  (* `parseTextKernel lim text` parses a NAIF SPICE text kernel (`PCK` / `LSK` `KPL/...` `\begindata` assignments). *)
  val parseTextKernel : AstroError.limits -> string -> text_kernel

  (* `textKernelReals (k, name)` looks up a numeric array variable in `k`. *)
  val textKernelReals : text_kernel * string -> real vector option

  (* `textKernelStrings (k, name)` looks up a string array variable in `k`. *)
  val textKernelStrings : text_kernel * string -> string vector option

  (* ---- State Vectors, Earth Ephemeris & Apparent Positions ---- *)

  (* `epv00 tdb` evaluates ERFA `iauEpv00` returning `{heliocentric, barycentric}` Earth `pv3` in AU and AU/day. *)
  val epv00 : AstroTime.t -> {heliocentric : AstroConst.pv3, barycentric : AstroConst.pv3}

  (* `stateRelative prov {target, observer, time, mode}` computes the ICRF state of `target` relative to `observer`. *)
  val stateRelative : provider -> {
    target : body,
    observer : body,
    time : AstroTime.t,
    mode : light_time_mode
  } -> {state : state_km, lightTimeSec : real}

  (* `skyPosition prov obsCtx mode target` returns the sky coordinate (ICRS/GCRS or topocentric if `location` is set) and distance in AU. *)
  val skyPosition : provider -> AstroFrame.obs_context -> light_time_mode -> body -> {
    coord : AstroFrame.sky_coord,
    distanceAu : real,
    lightTimeSec : real
  }

  (* Physical illumination and apparent-size data for a Solar System body. *)
  type physical_ephem = {
    elongation : AstroConst.angle,
    phaseAngle : AstroConst.angle,
    illuminatedFraction : real,
    angularDiameter : AstroConst.angle,
    apparentMag : real option
  }

  (* `physicalEphem prov obsCtx target` computes phase angle, elongation, illuminated fraction, angular diameter, and visual magnitude. *)
  val physicalEphem : provider -> AstroFrame.obs_context -> body -> physical_ephem

  (* ---- Observational Phenomena ---- *)

  (* Horizon altitude convention for rise/set/twilight calculations. *)
  datatype horizon =
      StandardRefracted      (* `-0.5667 deg` (stars/planets), `-0.8333 deg` (Sun upper limb). *)
    | CivilTwilight          (* `-6.0 deg` geometric Sun center. *)
    | NauticalTwilight       (* `-12.0 deg` geometric Sun center. *)
    | AstronomicalTwilight   (* `-18.0 deg` geometric Sun center. *)
    | CustomAltitude of AstroConst.angle

  (* Rise, transit, or set event result on a searched time window. *)
  datatype event_kind = Rise | UpperTransit | Set | LowerTransit

  (* Single timestamped phenomenon event. *)
  type rise_set_event = {
    kind : event_kind,
    time : AstroTime.t,
    azimuth : AstroConst.angle,
    altitude : AstroConst.angle
  }

  (* `findRiseSetTransit prov obsCtx {body, horizon, start, stop}` finds all rise, set, and transit instants in `[start, stop]`. *)
  val findRiseSetTransit : provider -> AstroFrame.obs_context -> {
    body : body,
    horizon : horizon,
    start : AstroTime.t,
    stop : AstroTime.t
  } -> rise_set_event list

  (* Principal lunar phase tag. *)
  datatype moon_phase = NewMoon | FirstQuarter | FullMoon | LastQuarter

  (* `nextMoonPhase prov timeCtx {phase, after}` finds the earliest instant >= `after` of `phase`. *)
  val nextMoonPhase : provider -> AstroTime.context -> {phase : moon_phase, after : AstroTime.t} -> AstroTime.t

  (* Solar/lunar eclipse classification. *)
  datatype eclipse_kind =
      SolarTotal | SolarAnnular | SolarHybrid | SolarPartial
    | LunarTotal | LunarPartial | LunarPenumbral

  (* Summary prediction for one solar or lunar eclipse. *)
  type eclipse_event = {
    kind : eclipse_kind,
    greatestTime : AstroTime.t,
    magnitude : real,
    gamma : real,
    durationSec : real option
  }

  (* `findEclipses prov timeCtx {start, stop}` finds all solar and lunar eclipses in `[start, stop]`. *)
  val findEclipses : provider -> AstroTime.context -> {start : AstroTime.t, stop : AstroTime.t} -> eclipse_event list

  (* ---- Barycentric & Heliocentric Radial Velocity / Time Corrections ---- *)

  (* `barycentricVelCorr prov obsCtx target` computes the observer's barycentric velocity correction (m/s) toward `target` (matching `astropy` cm/s precision). *)
  val barycentricVelCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `heliocentricVelCorr prov obsCtx target` computes the observer's heliocentric velocity correction (m/s) toward `target`. *)
  val heliocentricVelCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real

  (* `barycentricTimeCorr prov obsCtx target` computes light-travel time offset `(BJD_TDB - JD_TDB)` in seconds toward `target`. *)
  val barycentricTimeCorr : provider -> AstroFrame.obs_context -> AstroFrame.sky_coord -> real
end
