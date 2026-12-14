(* Parity bridge between V6 (RelRt) and the shared canonical table / formatting harness. *)
structure V6Parity =
struct
  fun intCell (n : int) : ParityHarness.cell =
    ParityHarness.CInt (IntInf.fromInt n)

  fun realCell (x : real) : ParityHarness.cell =
    ParityHarness.CReal x

  fun stringCell (s : string) : ParityHarness.cell =
    ParityHarness.CStr s

  fun boolCell (b : bool) : ParityHarness.cell =
    ParityHarness.CBool b

  fun optCell (toCell : 'a -> ParityHarness.cell) (v : 'a option) : ParityHarness.cell =
    case v of
      NONE => ParityHarness.CNull
    | SOME x => toCell x

  fun toCanonical {
        workload : string,
        columns : (string * string) list,
        rowToCells : 'r -> ParityHarness.cell list
      } (rel : 'r RelRt.t) : ParityHarness.table =
    {
      variant = "V6",
      workload = workload,
      ordered = false,
      columns = columns,
      rows = List.map rowToCells (RelRt.toRows rel)
    }

  fun orderedToCanonical {
        workload : string,
        columns : (string * string) list,
        rowToCells : 'r -> ParityHarness.cell list
      } (orel : 'r RelRt.ordered) : ParityHarness.table =
    {
      variant = "V6",
      workload = workload,
      ordered = true,
      columns = columns,
      rows = List.map rowToCells (RelRt.orderedToList orel)
    }

  fun fdStrings (fds : (string list * string list) list) : string list =
    List.map (fn (ls, rs) =>
      "{" ^ String.concatWith ", " ls ^ "} -> {" ^ String.concatWith ", " rs ^ "}") fds

  fun toTableFmtInput {
        title : string option,
        columns : {name : string, ty : string, align : TableFmt.align} list,
        rowToStrings : 'r -> string option list
      } (rel : 'r RelRt.t) : TableFmt.input =
    let
      val sp = RelRt.specOf rel
      val keySum =
        if List.null (#keyNames sp) then NONE
        else SOME ("{" ^ String.concatWith ", " (#keyNames sp) ^ "}")
    in
      {
        title = title,
        columns = columns,
        fds = fdStrings (#fds sp),
        keySummary = keySum,
        nrows = SOME (RelRt.size rel),
        rows = List.map rowToStrings (RelRt.toRows rel)
      }
    end

  fun formatPretty cfg inp : string =
    let
      val doc = RelReplPrinter.formatTable cfg inp
      val buf = ref []
      val () = Compiler.prettyPrint (fn s => buf := s :: !buf, 120) doc
    in
      String.concat (List.rev (!buf))
    end
end
