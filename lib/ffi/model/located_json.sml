(* JSON syntax and physical spans stay in lib/json (`JsonStream`). *)
(* Implements: FOREIGN_JSON *)
structure ForeignJson :> FOREIGN_JSON =
struct
  type document = {file : string, value : Json.value,
                   values : (string list * ForeignModel.source) list,
                   keys : (string list * ForeignModel.source) list}
  exception Error of ForeignModel.source * string

  fun posOf file (sp : JsonPos.span) : ForeignModel.source =
    let val p = #startPos sp
    in {file = file, line = #line p, column = #column p} end

  datatype frame =
      ObjFrame of {path : string list, pendingKey : string option, fields : (string * Json.value) list}
    | ArrFrame of {path : string list, idx : int, items : Json.value list}

  fun decode {file, text} =
    let
      val r = JsonStream.fromString JsonConfig.rfc8259 text
      val values : (string list * ForeignModel.source) list ref = ref []
      val keys : (string list * ForeignModel.source) list ref = ref []

      fun currentPath [] = []
        | currentPath (ObjFrame {path, pendingKey = SOME k, ...} :: _) = path @ [k]
        | currentPath (ObjFrame {path, pendingKey = NONE, ...} :: _) = path
        | currentPath (ArrFrame {path, idx, ...} :: _) = path @ [Int.toString idx]

      fun attach (v, []) = ([], SOME v)
        | attach (v, ObjFrame {path, pendingKey = SOME k, fields} :: rest) =
            (ObjFrame {path = path, pendingKey = NONE, fields = (k, v) :: fields} :: rest, NONE)
        | attach (_, ObjFrame _ :: _) = raise Fail "missing object key"
        | attach (v, ArrFrame {path, idx, items} :: rest) =
            (ArrFrame {path = path, idx = idx + 1, items = v :: items} :: rest, NONE)

      fun loop (stack, rootOpt) =
        case JsonStream.next r of
          NONE =>
            (case rootOpt of
               SOME v => v
             | NONE => raise Error ({file = file, line = 1, column = 1}, "empty JSON document"))
        | SOME (ev, sp) =>
            let val src = posOf file sp
            in
              case ev of
                JsonStream.Comment _ => loop (stack, rootOpt)
              | JsonStream.ObjectKey k =>
                  (case stack of
                     ObjFrame {path, pendingKey = NONE, fields} :: rest =>
                       (keys := (path @ [k], src) :: !keys;
                        loop (ObjFrame {path = path, pendingKey = SOME k, fields = fields} :: rest, rootOpt))
                   | _ => raise Fail "unexpected object key")
              | JsonStream.ObjectStart =>
                  let val p = currentPath stack
                  in
                    values := (p, src) :: !values;
                    loop (ObjFrame {path = p, pendingKey = NONE, fields = []} :: stack, rootOpt)
                  end
              | JsonStream.ObjectEnd =>
                  (case stack of
                     ObjFrame {fields, ...} :: rest =>
                       let val (stack', root') = attach (Json.Object (rev fields), rest)
                       in loop (stack', case root' of SOME _ => root' | NONE => rootOpt) end
                   | _ => raise Fail "unexpected object end")
              | JsonStream.ArrayStart =>
                  let val p = currentPath stack
                  in
                    values := (p, src) :: !values;
                    loop (ArrFrame {path = p, idx = 0, items = []} :: stack, rootOpt)
                  end
              | JsonStream.ArrayEnd =>
                  (case stack of
                     ArrFrame {items, ...} :: rest =>
                       let val (stack', root') = attach (Json.Array (rev items), rest)
                       in loop (stack', case root' of SOME _ => root' | NONE => rootOpt) end
                   | _ => raise Fail "unexpected array end")
              | _ =>
                  let
                    val p = currentPath stack
                    val v =
                      case ev of
                        JsonStream.NullVal => Json.Null
                      | JsonStream.BoolVal b => Json.Bool b
                      | JsonStream.NumberVal s => Json.Number s
                      | JsonStream.StringVal s => Json.String s
                      | _ => raise Fail "unreachable"
                    val () = values := (p, src) :: !values
                    val (stack', root') = attach (v, stack)
                  in
                    loop (stack', case root' of SOME _ => root' | NONE => rootOpt)
                  end
            end

      val root =
        loop ([], NONE)
        handle JsonPos.JsonError e => raise Error (posOf file (#span e), #message e)
    in
      {file = file, value = root, values = rev (!values), keys = rev (!keys)} : document
    end

  fun value ({value, ...} : document) = value

  fun location ({file, values, ...} : document) path =
    case List.find (fn (p, _) => p = path) values of
      SOME (_, src) => src
    | NONE => {file = file, line = 1, column = 1}

  fun error document path message = raise Error (location document path, message)

  fun object document path allowed (Json.Object fields) =
        let
          val allowedSet = StringSet.fromList allowed
          fun validate ([], _) = ()
            | validate ((name, _) :: rest, seen) =
                if StringSet.member (seen, name) then
                  let
                    val matches = List.filter (fn (p, _) => p = path @ [name]) (#keys document)
                    val src =
                      case matches of
                        _ :: (_, s) :: _ => s
                      | (_, s) :: _ => s
                      | [] => {file = #file document, line = 1, column = 1}
                  in
                    raise Error (src, "duplicate field: " ^ name)
                  end
                else if not (StringSet.member (allowedSet, name)) then
                  error document (path @ [name]) ("unknown field: " ^ name)
                else validate (rest, StringSet.add (seen, name))
        in
          validate (fields, StringSet.empty);
          fields
        end
    | object document path _ _ = error document path "expected an object"

  fun member document path fields name =
    case List.find (fn (n, _) => n = name) fields of
      SOME (_, value) => value
    | NONE => error document path ("missing field: " ^ name)

  fun optional fields name = Option.map #2 (List.find (fn (n, _) => n = name) fields)
  fun string document path (Json.String s) = s | string document path _ = error document path "expected a string"
  fun boolean document path (Json.Bool b) = b | boolean document path _ = error document path "expected a Boolean"
  fun array document path (Json.Array values) = values | array document path _ = error document path "expected an array"
end
