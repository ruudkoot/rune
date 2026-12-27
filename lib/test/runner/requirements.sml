(* Requirements: capabilities, each probed once. *)
structure Requirements :> REQUIREMENTS =
struct
  type capability = {name : string, probe : string, hint : string}

  fun trim s = Substring.string (Substring.dropl Char.isSpace (Substring.dropr Char.isSpace (Substring.full s)))

  val without =
    case OS.Process.getEnv "RUNE_TEST_WITHOUT" of
      SOME s => List.filter (fn w => w <> "") (List.map trim (String.tokens (fn c => c = #",") s))
    | NONE => []

  (* what each (name, probe) found *)
  val known : (string * string * bool) list ref = ref []

  fun present (cs : capability list, name) =
    if List.exists (fn w => w = name) without then false
    else
      case List.find (fn c => #name c = name) cs of
        NONE => false
      | SOME c =>
          let val p = #probe c
          in
            case List.find (fn (n, pr, _) => n = name andalso pr = p) (!known) of
              SOME (_, _, ok) => ok
            | NONE =>
                let val ok = OS.Process.isSuccess (OS.Process.system ("{ " ^ p ^ "; } > /dev/null 2>&1"))
                in known := (name, p, ok) :: !known; ok end
          end

  fun missing (cs, names) =
    List.mapPartial (fn n => if present (cs, n) then NONE
                             else SOME (n, case List.find (fn c => #name c = n) cs of
                                             SOME c => #hint c
                                           | NONE => "no probe says what it is"))
                    names
end
