(* Bidirectional JSON and NDJSON bridge for tabular data via lib/json. *)
structure JsonBridge =
struct
  type tabular = {
    columns : (string * string) list,
    rows : Json.value list list
  }

  exception JsonBridgeError of string

  fun toJsonTable ({columns, rows} : tabular) : Json.value =
    let
      val colsJson =
        Json.Array (List.map (fn (name, ty) =>
          Json.Array [Json.String name, Json.String ty]) columns)
      val rowsJson = Json.Array (List.map Json.Array rows)
    in
      Json.Object [("columns", colsJson), ("rows", rowsJson)]
    end

  fun fromJsonTable (v : Json.value) : tabular =
    let
      val colsVal =
        case Json.member ("columns", v) of
          SOME (Json.Array xs) => xs
        | _ => raise JsonBridgeError "expected \"columns\" array"
      val rowsVal =
        case Json.member ("rows", v) of
          SOME (Json.Array rs) => rs
        | _ => raise JsonBridgeError "expected \"rows\" array"
      fun parseCol (Json.Array [Json.String n, Json.String t]) = (n, t)
        | parseCol (Json.String n) = (n, "unknown")
        | parseCol _ = raise JsonBridgeError "invalid column descriptor"
      fun parseRow (Json.Array cells) = cells
        | parseRow _ = raise JsonBridgeError "expected row array"
    in
      {columns = List.map parseCol colsVal, rows = List.map parseRow rowsVal}
    end

  fun encodeTable (t : tabular) : string =
    Json.encode (toJsonTable t)

  fun encodeTableIndented (indent : int) (t : tabular) : string =
    Json.encodeIndented indent (toJsonTable t)

  fun decodeTable (s : string) : tabular =
    fromJsonTable (Json.decode s)

  fun toJsonObjects ({columns, rows} : tabular) : Json.value =
    let
      val colNames = List.map #1 columns
      fun rowObj cells =
        let
          fun zip ([], _) = []
            | zip (_, []) = []
            | zip (k :: ks, c :: cs) = (k, c) :: zip (ks, cs)
        in
          Json.Object (zip (colNames, cells))
        end
    in
      Json.Array (List.map rowObj rows)
    end

  fun fromJsonObjects (v : Json.value) : tabular =
    case v of
      Json.Array [] => {columns = [], rows = []}
    | Json.Array (Json.Object first :: rest) =>
        let
          val colNames = List.map #1 first
          fun inferKind (Json.Null) = "null"
            | inferKind (Json.Bool _) = "bool"
            | inferKind (Json.Number s) =
                if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s
                then "real" else "int"
            | inferKind (Json.String _) = "string"
            | inferKind (Json.Array _) = "array"
            | inferKind (Json.Object _) = "object"
          val cols = List.map (fn (k, val0) => (k, inferKind val0)) first
          fun extractRow obj =
            List.map (fn k =>
              case Json.member (k, obj) of
                SOME x => x
              | NONE => Json.Null) colNames
        in
          {columns = cols, rows = List.map extractRow (Json.Object first :: rest)}
        end
    | _ => raise JsonBridgeError "expected JSON array of objects"

  fun encodeNdjson (t : tabular) : string =
    case toJsonObjects t of
      Json.Array objs =>
        String.concat (List.map (fn obj => Json.encode obj ^ "\n") objs)
    | _ => ""

  fun decodeNdjson (s : string) : tabular =
    let
      val lines =
        List.filter (fn ln => String.size ln > 0)
          (String.tokens (fn c => c = #"\n" orelse c = #"\r") s)
      val objs = List.map Json.decode lines
    in
      fromJsonObjects (Json.Array objs)
    end
end
