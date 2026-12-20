(* ODF Part 3 section 16.29 number:* Data Style Compiler & Formatter
   (docs/plans/lib/odf.md, M4).

   Implements: ODF_DATA_STYLE *)
structure OdfDataStyle :> ODF_DATA_STYLE =
struct
  datatype part =
      LitText of string
    | CurrencySym of string
    | NumSpec of {minInt : int, decPlaces : int option, grouping : bool}
    | YearSpec of {long : bool}
    | MonthSpec of {long : bool, textual : bool}
    | DaySpec of {long : bool}
    | HoursSpec of {long : bool}
    | MinutesSpec of {long : bool}
    | SecondsSpec of {long : bool, decPlaces : int}
    | AmPmSpec
    | BoolSpec

  datatype ds_kind = DsNumber | DsCurrency | DsPercentage | DsDate | DsTime | DsBoolean | DsText

  type data_style = {
    name : string,
    kind : ds_kind,
    parts : part list
  }

  type registry = data_style StringMap.map

  val emptyRegistry : registry = StringMap.empty

  fun nAttr (el, loc) = Xml.attrValQ (el, {uri = SOME OdfNs.nsNumber, localName = loc})
  fun nAttrInt (el, loc) = Option.mapPartial Int.fromString (nAttr (el, loc))

  fun parseStyleEl (el : Xml.element) : data_style option =
    let
      val loc = #localName (#name el)
      val kindOpt =
        if #uri (#name el) <> SOME OdfNs.nsNumber then NONE
        else
          case loc of
            "number-style" => SOME DsNumber
          | "currency-style" => SOME DsCurrency
          | "percentage-style" => SOME DsPercentage
          | "date-style" => SOME DsDate
          | "time-style" => SOME DsTime
          | "boolean-style" => SOME DsBoolean
          | "text-style" => SOME DsText
          | _ => NONE
    in
      case (kindOpt, Xml.attrValQ (el, {uri = SOME OdfNs.nsStyle, localName = "name"})) of
        (SOME kind, SOME nm) =>
          let
            val parts =
              List.mapPartial (fn ch =>
                if #uri (#name ch) <> SOME OdfNs.nsNumber then NONE
                else
                  case #localName (#name ch) of
                    "text" => SOME (LitText (Xml.textContent ch))
                  | "currency-symbol" => SOME (CurrencySym (Xml.textContent ch))
                  | "number" =>
                      SOME (NumSpec {
                        minInt = Option.getOpt (nAttrInt (ch, "min-integer-digits"), 1),
                        decPlaces = nAttrInt (ch, "decimal-places"),
                        grouping = nAttr (ch, "grouping") = SOME "true"
                      })
                  | "year" => SOME (YearSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "month" =>
                      SOME (MonthSpec {
                        long = nAttr (ch, "style") = SOME "long",
                        textual = nAttr (ch, "textual") = SOME "true"
                      })
                  | "day" => SOME (DaySpec {long = nAttr (ch, "style") = SOME "long"})
                  | "hours" => SOME (HoursSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "minutes" => SOME (MinutesSpec {long = nAttr (ch, "style") = SOME "long"})
                  | "seconds" =>
                      SOME (SecondsSpec {
                        long = nAttr (ch, "style") = SOME "long",
                        decPlaces = Option.getOpt (nAttrInt (ch, "decimal-places"), 0)
                      })
                  | "am-pm" => SOME AmPmSpec
                  | "boolean" => SOME BoolSpec
                  | _ => NONE) (Xml.childElements el)
          in SOME {name = nm, kind = kind, parts = parts} end
      | _ => NONE
    end

  fun parseRegistry {stylesXml : Xml.document option, contentXml : Xml.document option} : registry =
    let
      val reg = ref StringMap.empty
      fun ingestContainer (cont : Xml.element) =
        List.app (fn ch =>
          case parseStyleEl ch of
            SOME ds => reg := StringMap.insert (!reg, #name ds, ds)
          | NONE => ()) (Xml.childElements cont)
      fun ingestDoc NONE = ()
        | ingestDoc (SOME d) =
            let val root = #root d
            in
              Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "styles"}));
              Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "automatic-styles"}))
            end
    in ingestDoc stylesXml; ingestDoc contentXml; !reg end

  fun find (reg : registry, nm : string) = StringMap.find (reg, nm)

  fun addThousandsSep (digits : string) : string =
    let
      val n = size digits
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let
            val rem = n - i
            val acc' = if i > 0 andalso rem mod 3 = 0 then #"," :: acc else acc
          in loop (i + 1, String.sub (digits, i) :: acc') end
    in loop (0, []) end

  fun formatFixed (r : real, minInt : int, decOpt : int option, grouping : bool) : string =
    let
      val neg = r < 0.0
      val a = Real.abs r
      val body =
        case decOpt of
          NONE => OdfUnit.formatReal a
        | SOME dp =>
            if dp <= 0 then Int.toString (Real.round a)
            else Real.fmt (StringCvt.FIX (SOME dp)) a
      val (intS, fracOpt) =
        case String.fields (fn c => c = #".") body of
          [i] => (i, NONE)
        | i :: f :: _ => (i, SOME f)
        | [] => ("0", NONE)
      val paddedInt = StringCvt.padLeft #"0" minInt intS
      val groupedInt = if grouping then addThousandsSep paddedInt else paddedInt
      val full = case fracOpt of NONE => groupedInt | SOME f => groupedInt ^ "." ^ f
    in
      if neg andalso a > 0.0 then "-" ^ full else full
    end

  fun formatNumber (ds : data_style) (x : real) : string =
    let
      val v = if #kind ds = DsPercentage then x * 100.0 else x
    in
      String.concat (List.map (fn p =>
        case p of
          LitText s => s
        | CurrencySym s => s
        | NumSpec {minInt, decPlaces, grouping} => formatFixed (v, minInt, decPlaces, grouping)
        | _ => "") (#parts ds))
    end

  val shortMonths = Vector.fromList ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  val longMonths = Vector.fromList ["", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

  fun pad2 n = StringCvt.padLeft #"0" 2 (Int.toString n)

  fun formatDate (ds : data_style) (p : DateTime.plain) : string =
    let
      val d = DateTime.plainDate p
      val t = DateTime.plainTime p
      val {year = yr, month = mo, day = dy} = CivilDate.toYmd d
      val hr = TimeOfDay.hour t
      val mn = TimeOfDay.minute t
      val sc = TimeOfDay.second t
      val hasAmPm = List.exists (fn AmPmSpec => true | _ => false) (#parts ds)
      val hr12 = if hasAmPm then (let val h = hr mod 12 in if h = 0 then 12 else h end) else hr
    in
      String.concat (List.map (fn pt =>
        case pt of
          LitText s => s
        | YearSpec {long} =>
            if long then StringCvt.padLeft #"0" 4 (Int.toString yr)
            else pad2 (yr mod 100)
        | MonthSpec {long, textual} =>
            if textual then Vector.sub (if long then longMonths else shortMonths, mo)
            else if long then pad2 mo else Int.toString mo
        | DaySpec {long} => if long then pad2 dy else Int.toString dy
        | HoursSpec {long} => if long then pad2 hr12 else Int.toString hr12
        | MinutesSpec {long} => if long then pad2 mn else Int.toString mn
        | SecondsSpec {long, ...} => if long then pad2 sc else Int.toString sc
        | AmPmSpec => if hr < 12 then "AM" else "PM"
        | _ => "") (#parts ds))
    end

  fun formatDuration (ds : data_style) (dur : DateTime.duration) : string =
    let
      val totSec = IntInf.div (IntInf.abs (DateTime.durationToTotalNanos dur), IntInf.fromInt 1000000000)
      val z3600 = IntInf.fromInt 3600
      val z60 = IntInf.fromInt 60
      val hrs = IntInf.div (totSec, z3600)
      val rem = IntInf.mod (totSec, z3600)
      val mins = IntInf.toInt (IntInf.div (rem, z60))
      val secs = IntInf.toInt (IntInf.mod (rem, z60))
      fun pad2Inf n =
        if IntInf.< (n, IntInf.fromInt 10) then "0" ^ IntInf.toString n else IntInf.toString n
    in
      String.concat (List.map (fn pt =>
        case pt of
          LitText s => s
        | HoursSpec {long} => if long then pad2Inf hrs else IntInf.toString hrs
        | MinutesSpec {long} => if long then pad2 mins else Int.toString mins
        | SecondsSpec {long, ...} => if long then pad2 secs else Int.toString secs
        | _ => "") (#parts ds))
    end

  fun formatBool (_ : data_style) (b : bool) : string =
    if b then "TRUE" else "FALSE"
end
