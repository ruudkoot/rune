(* readelf/objdump/nm-style pretty dumps and JSON export for lib/binfmt
   (docs/plans/lib/binfmt.md, M8).

   Implements: BINFMT_PRETTY *)
structure BinfmtPretty :> BINFMT_PRETTY =
struct
  structure J = Json

  fun hexInf n = "0x" ^ IntInf.fmt StringCvt.HEX n

  fun kindName BinfmtObj.Object = "Object"
    | kindName BinfmtObj.Executable = "Executable"
    | kindName BinfmtObj.SharedLibrary = "SharedLibrary"
    | kindName BinfmtObj.CoreDump = "CoreDump"
    | kindName BinfmtObj.Archive = "Archive"

  fun joinV [] = Pretty.empty
    | joinV [d] = d
    | joinV (d :: ds) = Pretty.concat [d, Pretty.hardline, joinV ds]

  fun toPretty (width : int) (b : BinfmtObj.binary) : string =
    let
      val t = #target b
      val hdrLine = Pretty.text (
        BinfmtArch.formatName (#format t) ^ " " ^ kindName (#kind b)
        ^ " | " ^ BinfmtArch.toTriple t
        ^ (case #entryPoint b of SOME e => " | entry=" ^ hexInf e | NONE => "")
      )
      val secHdr = Pretty.text ("-- Sections (" ^ Int.toString (length (#sections b)) ^ ") --")
      val secLines = List.map (fn s =>
        Pretty.text ("  " ^ #name s ^ "  addr=" ^ hexInf (#addr s) ^ "  size=" ^ IntInf.toString (#size s))) (#sections b)
      val symHdr = Pretty.text ("-- Symbols (" ^ Int.toString (length (#symbols b)) ^ ") --")
      val symLines = List.map (fn s =>
        Pretty.text ("  " ^ (if #isDefined s then hexInf (#address s) else "UNDEF") ^ "  " ^ #name s)) (List.take (#symbols b, Int.min (64, length (#symbols b))))
      val relHdr = Pretty.text ("-- Relocations (" ^ Int.toString (length (#relocations b)) ^ ") --")
      val relLines = List.map (fn r =>
        Pretty.text ("  " ^ #sectionName r ^ "+" ^ hexInf (#offset r) ^ " -> " ^ #symbolName r)) (List.take (#relocations b, Int.min (64, length (#relocations b))))
      val all = [hdrLine, secHdr] @ secLines @ [symHdr] @ symLines @ (if null (#relocations b) then [] else relHdr :: relLines)
    in Pretty.render width (joinV all) ^ "\n" end

  fun toJson (b : BinfmtObj.binary) : J.value =
    let
      val t = #target b
    in
      J.Object [
        ("format", J.String (BinfmtArch.formatName (#format t))),
        ("kind", J.String (kindName (#kind b))),
        ("triple", J.String (BinfmtArch.toTriple t)),
        ("entryPoint", case #entryPoint b of SOME e => J.String (hexInf e) | NONE => J.Null),
        ("sectionCount", J.int (length (#sections b))),
        ("symbolCount", J.int (length (#symbols b))),
        ("relocationCount", J.int (length (#relocations b))),
        ("imports", J.Array (List.map J.String (#imports b))),
        ("exports", J.Array (List.map J.String (#exports b))),
        ("sections", J.Array (List.map (fn s =>
          J.Object [("name", J.String (#name s)), ("addr", J.String (hexInf (#addr s))), ("size", J.int (IntInf.toInt (#size s)))]) (#sections b)))
      ]
    end
end
