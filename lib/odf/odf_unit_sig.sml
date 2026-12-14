(* Exact CSS/XSL-FO length, angle, percentage, ISO 8601 duration, and `lib/color`
   codecs for OpenDocument properties.

   Area: Data formats *)
signature ODF_UNIT =
sig
  (* CSS / XSL-FO length unit. *)
  datatype unit_kind = Cm | Mm | In | Pt | Pc | Px | Em | Pct

  (* A numeric length paired with its unit. *)
  type length = {value : real, unit : unit_kind}

  (* `parseLength s` parses an ODF length string such as `"2.54cm"`, `"12pt"`, or `"110%"`.

     Example: `case parseLength "12pt" of SOME {unit = Pt, ...} => true | _ => false` *)
  val parseLength : string -> length option

  (* `formatLength l` formats `l` as an ASCII ODF length string.

     Example: `formatLength {value = 12.0, unit = Pt} = "12pt"` *)
  val formatLength : length -> string

  (* `toPt l` converts length `l` into typographic points (72 pt = 1 in, 96 px = 1 in). *)
  val toPt : length -> real

  (* `toMm l` converts length `l` into millimeters (25.4 mm = 1 in). *)
  val toMm : length -> real

  (* `toIn l` converts length `l` into inches. *)
  val toIn : length -> real

  (* `parseColor s` parses an ODF hex/CSS color string via `lib/color`.

     Example: `isSome (parseColor "#1a2b3c")` *)
  val parseColor : string -> Color.t option

  (* `formatColor c` formats `c` as lowercase `#rrggbb` per ODF `fo:color`. *)
  val formatColor : Color.t -> string

  (* `parseIsoDuration s` parses an ISO 8601 duration (`PT1H23M45.5S` / `P2DT3H`).

     Example: `isSome (parseIsoDuration "PT1H30M")` *)
  val parseIsoDuration : string -> DateTime.duration option

  (* `formatIsoDuration d` formats `d` as an ISO 8601 `P...T...S` duration string.

     Example: `formatIsoDuration (DateTime.durationFromSeconds (IntInf.fromInt 3661)) = "PT1H1M1S"` *)
  val formatIsoDuration : DateTime.duration -> string

  (* `formatReal r` formats a finite real cleanly without SML `~` signs or trailing `.0`. *)
  val formatReal : real -> string
end
