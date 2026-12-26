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

  (* ---- JSON ----

     So little of it that a library for it would be the larger part of what
     has to be right for a report to be. *)

  fun string s =
    let
      fun char c =
        case c of
          #"\"" => "\\\""
        | #"\\" => "\\\\"
        | _ => if c < #" " then "\\u" ^ StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX (ord c)) else str c
    in
      "\"" ^ String.translate char s ^ "\""
    end

  fun array f xs = "[" ^ String.concatWith "," (map f xs) ^ "]"
  fun object members =
    "{" ^ String.concatWith "," (map (fn (name, value) => string name ^ ":" ^ value) members) ^ "}"

  fun json ({verdict, files, rules, reasons, counts, axioms, native, unchecked} : report) =
    object
      [("verdict", string (Verdict.toString verdict)),
       ("exitCode", Int.toString (Verdict.exitCode verdict)),
       ("files", array string files),
       ("rules", string rules),
       ("reasons",
        array (fn {declaration, why} =>
                 object [("declaration", case declaration of SOME d => string d | NONE => "null"),
                         ("why", string why)]) reasons),
       ("counts", object (map (fn (what, n) => (what, Int.toString n)) counts)),
       ("axioms", array string axioms),
       ("native", array string native),
       ("unchecked", array string unchecked)]
end
