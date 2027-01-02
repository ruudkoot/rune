(* What the native back end's verifier refuses of a switch's table
   (lib/native/backend/verify.sml): code made by hand, of a function that
   jumps by a table to one of three blocks, taken as it is and then with one
   thing wrong; and before them the tests of native-divide.sml,
   native-registers.sml, native-liveness.sml and native-twice.sml, and that
   the back end's sort keeps the order of what it finds equal. Each check
   prints a line PASS or FAIL, and the program fails if one did. *)
structure NativeVerifyTests =
struct
  open NativeItems
  val failed = ref false
  fun say (ok, what) = (if ok then () else failed := true; print ((if ok then "PASS " else "FAIL ") ^ what ^ "\n"))

  val () = NativeDivideTests.all say
  val () = NativeRegistersTests.all say
  val () = NativeLivenessTests.all say
  val () = NativeTwiceTests.all say

  (* msort, of every length to 40 and keys of few values: those of one key as they came, by their places *)
  val () =
    let
      fun keyed n = List.tabulate (n, fn i => ((i * 7 + i div 3) mod 4, i))
      fun sorted ((j, a) :: (r as (k, b) :: _)) = (j < k orelse j = k andalso a < b) andalso sorted r
        | sorted _ = true
      fun right n =
        let val l = msort (fn ((j, _ : int), (k, _)) => j < k) (keyed n)
        in List.length l = n andalso sorted l end
    in
      say (List.all right (List.tabulate (41, fn n => n)), "msort keeps the order of equals");
      say (msort (fn (a : int * int, b) => #1 a < #1 b) [(1, 1), (1, 2), (1, 3)] = [(1, 1), (1, 2), (1, 3)], "msort of three equals")
    end

  (* blocks 1, 2 and 3 at 16, 24 and 32, the last the default, and 4, which
     the switch does not name, at 40; 48 bytes of code, then a table of four *)
  val blocks = [(1, 16), (2, 24), (3, 32)]
  fun block l = [Lab l, op' {name = "return", uses = [], defs = [], temps = [], early = false, clobAll = false, targets = [], exit = true, emit = fn () => ()}]
  val items =
    Vector.fromList
      (op' {name = "switch", uses = [], defs = [], temps = [], early = false, clobAll = false, targets = [3, 1, 2], exit = true, emit = fn () => ()}
       :: List.concat (List.map block [1, 2, 3, 4]))
  fun codeOf (starts, more) =
    let val a = Word8Array.array (48 + 4 * List.length starts + more, 0wx90)
    in
      ignore (List.foldl (fn (to, at) => (Binary.setU32LE (a, at, Word32.fromInt (to - 48)); at + 4)) 48 starts);
      Word8Array.vector a
    end
  val good = [16, 32, 24, 16]
  fun verify {code, tables, handlers} =
    NativeVerify.func
      {name = "f", items = items, nslots = 0, nraw = 0, handlers = handlers, nparams = 0, codeRange = (0, 100), oddLandings = true,
       out = {fid = 0, code = code, fixups = [] : unit list, regEntry = 0, frame = 1, need = 73, lands = [], syncs = [], sets = [], told = [], rows = [], depths = [],
              size = 48, tables = tables, blocks = blocks}}
  fun table (at, entries) = {item = 0, at = at, entries = entries, jumps = []}
  val asMade = {code = codeOf (good, 0), tables = [table (48, 4)], handlers = []}
  fun accepts (what, f) = say ((verify f; true) handle Error.Bug _ => false, what)
  fun refuses (what, f, why) =
    let val said = (verify f; "nothing") handle Error.Bug m => m
    in say (String.isSubstring why said, what ^ (if String.isSubstring why said then "" else ": " ^ said)) end
  fun withStarts starts = {code = codeOf (starts, 0), tables = [table (48, List.length starts)], handlers = []}
  val () = accepts ("a table as the emission makes it", asMade)
  val () = accepts ("one without an entry to the default", withStarts [16, 24])
  val () = refuses ("an entry a byte past its block", withStarts [16, 33, 24, 16], "its entry 1 at offset 33")
  val () = refuses ("an entry to a block that the switch does not name", withStarts [16, 32, 24, 40], "its entry 3 at offset 40")
  val () = refuses ("an entry past the code", withStarts [64, 32, 24, 16], "its entry 0 at offset 64")
  val () = refuses ("an entry before the code", withStarts [16, 32, 24, ~8], "its entry 3 at offset ~8")
  val () = refuses ("a case that no entry names", withStarts [16, 32, 16, 16], "without its case at offset 24")
  (* of a match on a datatype, whose constants and objects are told apart
     each by a table or by comparisons *)
  fun jumping (starts, jumps) = {code = codeOf (starts, 0), tables = [{item = 0, at = 48, entries = List.length starts, jumps = jumps}], handlers = []}
  val () = accepts ("a case told apart outside the table", jumping ([16, 32, 16, 16], [2]))
  val () = refuses ("a case that neither an entry names nor a comparison", jumping ([16, 32, 16, 16], [1]), "without its case at offset 24")
  fun two (first, second) =
    {code = codeOf (first @ second, 0), handlers = [],
     tables = [{item = 0, at = 48, entries = List.length first, jumps = []},
               {item = 0, at = 48 + 4 * List.length first, entries = List.length second, jumps = []}]}
  (* an entry says how far its block is from its own table *)
  val () = accepts ("two tables, each of some of the cases", two ([16, 32], [24 - 8, 32 - 8]))
  val () = refuses ("two tables, a case in neither", two ([16, 32], [16 - 8, 32 - 8]), "without its case at offset 24")
  val () = refuses ("two tables, an entry of the second to no block", two ([16, 32], [40 - 8, 32 - 8]), "its entry 0 at offset 40")
  val () = refuses ("a block that a handler begins", {code = #code asMade, tables = #tables asMade, handlers = [2]}, "of a handler's block")
  val () = refuses ("a table within the code", {code = #code asMade, tables = [table (44, 5)], handlers = []}, "at offset 44")
  val () = refuses ("a table past the end", {code = #code asMade, tables = [table (48, 5)], handlers = []}, "at offset 48 of 64")
  val () = refuses ("a table not at a multiple of 4", {code = codeOf (good, 2), tables = [table (50, 4)], handlers = []}, "at offset 50")
  val () = refuses ("bytes that are of no table", {code = codeOf (good, 4), tables = #tables asMade, handlers = []}, "bytes after its tables")
  val () = refuses ("a table of an item that does not jump", {code = #code asMade, tables = [{item = 1, at = 48, entries = 4, jumps = []}], handlers = []}, "of no jump")
  val () = OS.Process.exit (if !failed then OS.Process.failure else OS.Process.success)
end
