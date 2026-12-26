(* Reports as text.

   Implements: CHECK_REPORT *)
structure CheckReport : CHECK_REPORT =
struct
  type reason = {declaration : string option, why : string}

  type report =
    {verdict : Verdict.verdict, files : string list, rules : string, reasons : reason list,
     counts : (string * int) list, axioms : string list, native : string list,
     unchecked : string list}

  (* A label and what it says: the first on the label's line, the others each
     on its own under it. *)
  fun field (label, texts) =
    let
      val width = 12
      fun line (l, t) = "  " ^ StringCvt.padRight #" " width l ^ t
    in
      case texts of
        [] => [line (label, "none")]
      | t :: ts => line (label, t) :: map (fn t => line ("", t)) ts
    end

  fun reason {declaration = NONE, why} = why
    | reason {declaration = SOME d, why} = d ^ ": " ^ why

  fun count (what, n) = Int.toString n ^ " " ^ what

  fun lines ({verdict, files, rules, reasons, counts, axioms, native, unchecked} : report) =
    let
      fun ifAny (label, texts) = if null texts then [] else field (label, texts)
      val always = if verdict = Verdict.Accepted then field else ifAny
    in
      Verdict.toString verdict
      :: field ("files", files)
      @ field ("rules", [rules])
      @ ifAny ("because", map reason reasons)
      @ always ("checked", map count counts)
      @ always ("axioms", axioms)
      @ always ("native", native)
      @ always ("unchecked", unchecked)
    end
end
