structure HsForeign :> HS_FOREIGN =
struct
  datatype convention = CCall | StdCall

  datatype entity =
      Static of {header : string option, symbol : string, address : bool}
    | Dynamic
    | Wrapper

  datatype reading = Import of convention * entity | Refused of string

  datatype basic =
      Integral of {code : int, signed : bool}
    | Floating of int
    | Character
    | Boolean
    | Pointer

  fun abi CCall = 0
    | abi StdCall = 1

  (* whether the target has x86 Windows' stdcall: RuneForeign's answer, no
     where the VM has no foreign layer *)
  fun stdcallHere () = #stdcall (RuneForeign.target ()) handle _ => false

  (* 8.5.1's cid: a letter or `_`, then letters, digits and `_` *)
  fun isCid s =
    size s > 0
    andalso (Char.isAlpha (String.sub (s, 0)) orelse String.sub (s, 0) = #"_")
    andalso CharVector.all (fn c => (Char.isAlphaNum c andalso Char.ord c < 128) orelse c = #"_") s

  fun entityOf (text, var) =
    case Option.map (String.tokens Char.isSpace) text of
      NONE => if isCid var then Import (CCall, Static {header = NONE, symbol = var, address = false})
              else Refused ("a foreign import with no entity names the C function of its variable's name, and `" ^ var ^
                            "` is no C identifier (8.5.1)")
    | SOME ["dynamic"] => Import (CCall, Dynamic)
    | SOME ["wrapper"] => Import (CCall, Wrapper)
    | SOME ws =>
        let
          val ws = case ws of "static" :: rest => rest | _ => ws
          val (header, ws) =
            case ws of
              h :: rest => if String.isSuffix ".h" h then (SOME h, rest) else (NONE, ws)
            | [] => (NONE, [])
          val (address, ws) =
            case ws of
              "&" :: rest => (true, rest)
            | w :: rest => if String.isPrefix "&" w then (true, String.extract (w, 1, NONE) :: rest) else (false, ws)
            | [] => (false, [])
          val text = valOf text
        in
          case ws of
            [] => if isCid var then Import (CCall, Static {header = header, symbol = var, address = address})
                  else Refused ("the entity \"" ^ text ^ "\" names no C identifier, and the variable's name `" ^ var ^
                                "`, which it then names, is none (8.5.1)")
          | [c] => if isCid c then Import (CCall, Static {header = header, symbol = c, address = address})
                   else Refused ("the entity \"" ^ text ^ "\", whose `" ^ c ^ "` is no C identifier (8.5.1)")
          | _ => Refused ("the entity \"" ^ text ^ "\", which is none of 8.5.1's: `static`, a header ending in `.h`, `&` " ^
                          "and a C identifier, each optional and in that order, or `dynamic`, or `wrapper`")
        end

  fun read {export, convention, entity, var} =
    if export then
      Refused "a foreign export (8.4.4) is not supported by rhc: a program of Rune's bytecode has no symbol C can call (D28)"
    else
      let
        val conv =
          case convention of
            "ccall" => SOME CCall
          | "stdcall" => if stdcallHere () then SOME StdCall else NONE
          | _ => NONE
      in
        case (conv, entity) of
          (NONE, _) =>
            if convention = "stdcall" then
              Refused "the calling convention `stdcall` is not supported by rhc on this target: x86 Windows alone has it (8.5.2; D27)"
            else
              Refused ("the calling convention `" ^ convention ^ "` is not supported by rhc, which has `ccall`, and " ^
                       "`stdcall` on x86 Windows (8.4.1)")
        | (SOME c, SOME text) =>
            if CharVector.all (fn ch => Char.ord ch < 128) text then
              case entityOf (SOME text, var) of
                Import (_, e) => Import (c, e)
              | r => r
            else Refused ("the entity \"" ^ text ^ "\", which is not ASCII, where a C identifier and a header's name are (8.5.1)")
        | (SOME c, NONE) =>
            case entityOf (NONE, var) of
              Import (_, e) => Import (c, e)
            | r => r
      end

  (* the entity's string by its code points, refused as it is written
     where one is past ASCII; the parser makes no other literal there *)
  fun ofDecl {export, callconv = HsAst.Name (_, {name = convention, ...}), entity, var = HsAst.Name (_, {name = var, ...})} =
    let
      fun go text = read {export = export, convention = convention, entity = text, var = var}
    in
      case entity of
        SOME (HsAst.Lit (_, HsAst.LString (cs, written))) =>
          if List.exists (fn c => c > 127) cs then
            Refused ("the entity " ^ written ^ ", which is not ASCII, where a C identifier and a header's name are (8.5.1)")
          else go (SOME (String.implode (List.map Char.chr cs)))
      | SOME _ => Refused "a foreign declaration's entity is a string (8.5)"
      | NONE => go NONE
    end

  fun code (Integral {code, ...}) = code
    | code (Floating c) = c
    | code Character = 6
    | code Boolean = 5
    | code Pointer = 11

  val prelude = ["Char", "Int", "Double", "Float", "Bool"]

  fun preludeBasic n =
    case n of
      "Char" => SOME Character
    | "Int" => SOME (Integral {code = 7, signed = true})
    | "Double" => SOME (Floating 10)
    | "Float" => SOME (Floating 9)
    | "Bool" => SOME Boolean
    | _ => NONE

  fun libraryBasic (m, n) =
    case (m, n) of
      ("PreludeRuntime2010", "Ptr") => SOME Pointer
    | ("PreludeRuntime2010", "FunPtr") => SOME Pointer
    | ("Foreign.StablePtr", "StablePtr") => SOME Pointer
    | ("Data.Int", "Int8") => SOME (Integral {code = 1, signed = true})
    | ("Data.Int", "Int16") => SOME (Integral {code = 3, signed = true})
    | ("Data.Int", "Int32") => SOME (Integral {code = 5, signed = true})
    | ("Data.Int", "Int64") => SOME (Integral {code = 7, signed = true})
    | ("Data.Word", "Word8") => SOME (Integral {code = 2, signed = false})
    | ("Data.Word", "Word16") => SOME (Integral {code = 4, signed = false})
    | ("Data.Word", "Word32") => SOME (Integral {code = 6, signed = false})
    | ("Data.Word", "Word64") => SOME (Integral {code = 8, signed = false})
    | ("PreludeRuntime2010", "Word64") => SOME (Integral {code = 8, signed = false})
    | _ => NONE
end
