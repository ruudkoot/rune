(* Shared tabular listing formatting helpers over `lib/pretty` and
   `lib/calendar`.

   Implements: ARCHIVE_PRETTY *)
structure ArchivePretty :> ARCHIVE_PRETTY =
struct
  fun padLeft (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else CharVector.tabulate (w - n, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val n = String.size s
    in if n >= w then s else s ^ CharVector.tabulate (w - n, fn _ => #" ") end

  fun hexWord32 (w : Word32.word) : string =
    let
      val digits = "0123456789abcdef"
      fun nib sh =
        String.sub (digits, Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxF)))
    in
      String.implode [nib 0w28, nib 0w24, nib 0w20, nib 0w16, nib 0w12, nib 0w8, nib 0w4, nib 0w0]
    end

  fun fmtIntInf (n : IntInf.int) : string = IntInf.toString n

  fun d2 (n : int) : string =
    if n < 0 then "-" ^ d2 (~n)
    else if n < 10 then "0" ^ Int.toString n
    else Int.toString n

  fun d4 (n : int) : string =
    if n < 0 then "-" ^ d4 (~n)
    else
      let
        val s = Int.toString n
        val k = String.size s
      in
        if k >= 4 then s else CharVector.tabulate (4 - k, fn _ => #"0") ^ s
      end

  fun fmtInstant (inst : DateTime.instant) : string =
    let
      val plain = DateTime.instantToUtcPlain inst
      val {year, month, day} = CivilDate.toYmd (DateTime.plainDate plain)
      val {hour, minute, second, ...} = TimeOfDay.toHmsNano (DateTime.plainTime plain)
    in
      d4 year ^ "-" ^ d2 month ^ "-" ^ d2 day ^ " " ^ d2 hour ^ ":" ^ d2 minute ^ ":" ^ d2 second
    end

  fun fmtInstantOpt NONE = "-------------------"
    | fmtInstantOpt (SOME inst) = fmtInstant inst

  fun joinLines [] = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) =
        let
          fun loop ([], acc) = Pretty.concat (List.rev acc)
            | loop (x :: xs, acc) = loop (xs, x :: Pretty.hardline :: acc)
        in
          loop (ds, [d])
        end

  fun renderTextLines (lines : string list) : unit Pretty.doc =
    joinLines (List.map Pretty.text lines)

  fun render80 (doc : unit Pretty.doc) : string =
    Pretty.render 80 doc
end
