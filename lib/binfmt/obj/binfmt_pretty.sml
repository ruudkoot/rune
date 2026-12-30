(* readelf/objdump/nm-style pretty dumps and JSON export for lib/binfmt
   (docs/plans/lib/binfmt.md, M8).

   Implements: BINFMT_PRETTY *)
structure BinfmtPretty :> BINFMT_PRETTY =
struct
  structure J = Json

  fun hexInf (n : IntInf.int) : string =
    if IntInf.< (n, IntInf.fromInt 0) then
      "-0x" ^ IntInf.fmt StringCvt.HEX (IntInf.~ n)
    else
      "0x" ^ IntInf.fmt StringCvt.HEX n

  fun kindName BinfmtObj.Object = "Object"
    | kindName BinfmtObj.Executable = "Executable"
    | kindName BinfmtObj.SharedLibrary = "SharedLibrary"
    | kindName BinfmtObj.CoreDump = "CoreDump"
    | kindName BinfmtObj.Archive = "Archive"

  fun joinV [] = Pretty.empty
    | joinV (d :: ds) =
        let
          fun go ([], revAcc) = Pretty.concat (List.rev revAcc)
            | go (x :: xs, revAcc) = go (xs, x :: Pretty.hardline :: revAcc)
        in go (ds, [d]) end

  fun toPretty (width : int) (b : BinfmtObj.binary) : string =
    let
      val w = Int.max (1, width)
      val t = #target b
      val hdrLine = Pretty.text (
        BinfmtArch.formatName (#format t) ^ " " ^ kindName (#kind b)
        ^ " | " ^ BinfmtArch.toTriple t
        ^ (case #entryPoint b of SOME e => " | entry=" ^ hexInf e | NONE => "")
      )
      val secs = #sections b
      val secHdr = Pretty.text ("-- Sections (" ^ Int.toString (length secs) ^ ") --")
      val secLines = List.map (fn s =>
        Pretty.text ("  " ^ #name s ^ "  addr=" ^ hexInf (#addr s) ^ "  size=" ^ IntInf.toString (#size s))) secs
      val syms = #symbols b
      val symCount = length syms
      val symHdr = Pretty.text ("-- Symbols (" ^ Int.toString symCount ^ ") --")
      val symLines =
        List.map (fn s =>
          Pretty.text ("  " ^ (if #isDefined s then hexInf (#address s) else "UNDEF") ^ "  " ^ #name s))
          (List.take (syms, Int.min (64, symCount)))
        @ (if symCount > 64 then [Pretty.text ("  ... (" ^ Int.toString (symCount - 64) ^ " more)")] else [])
      val rels = #relocations b
      val relCount = length rels
      val relHdr = Pretty.text ("-- Relocations (" ^ Int.toString relCount ^ ") --")
      val relLines =
        List.map (fn r =>
          Pretty.text ("  " ^ #sectionName r ^ "+" ^ hexInf (#offset r) ^ " -> " ^ #symbolName r))
          (List.take (rels, Int.min (64, relCount)))
        @ (if relCount > 64 then [Pretty.text ("  ... (" ^ Int.toString (relCount - 64) ^ " more)")] else [])
      val lineCount = length (#linePrograms b)
      val dwarfLines =
        if lineCount = 0 andalso not (Option.isSome (#ehFrame b)) then []
        else
          let
            val lLine =
              if lineCount = 0 then []
              else [Pretty.text ("  .debug_line: " ^ Int.toString lineCount ^ " program(s)")]
            val ehLine =
              case #ehFrame b of
                NONE => []
              | SOME {cies, fdes} =>
                  [Pretty.text ("  .eh_frame: " ^ Int.toString (length cies) ^ " CIE(s), " ^ Int.toString (length fdes) ^ " FDE(s)")]
          in
            Pretty.text "-- DWARF --" :: (lLine @ ehLine)
          end
      val all =
        [hdrLine, secHdr] @ secLines @ [symHdr] @ symLines
        @ (if null rels then [] else relHdr :: relLines)
        @ dwarfLines
    in Pretty.render w (joinV all) ^ "\n" end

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
          J.Object [
            ("name", J.String (#name s)),
            ("addr", J.String (hexInf (#addr s))),
            ("size", J.intInf (#size s))
          ]) (#sections b)))
      ]
    end
end
