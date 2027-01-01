(* The registers that the native back end's allocation wants
   (lib/native/backend/alloc.sml): each machine gives out as many of each
   class as one item may want (NativeItems.mostG, mostF), and with no more
   than that the allocation of any function ends, checked as lint level 2
   checks it -- functions made here by chance, of sixty values that live at
   once and are read by items of every shape: as many operands as an item
   may have, results written while the operands are still read,
   temporaries, calls that leave no register as it was, values read from
   their slots, and jumps that give forty places their values. *)
structure NativeRegistersTests =
struct
  open NativeItems

  (* numbers by chance: the same on each run *)
  val seed = ref 0w1
  fun below n =
    (seed := Word.andb (!seed * 0w1103 + 0w12345, 0wxFFFFF);
     Word.toInt (Word.>> (!seed, 0w4)) mod n)
  fun some (_, 0) = []
    | some (vs, k) =
        let val v = List.nth (vs, below (List.length vs)) in v :: some (List.filter (fn w => w <> v) vs, k - 1) end

  fun item {name, uses, defs, temps, early, call, slots} =
    memOk (op' {name = name, uses = uses @ slots, defs = defs, temps = temps, early = early, clobAll = call, targets = [], exit = false,
                emit = fn () => ()}, slots)
  (* one that reads and writes as many as it may; vs the values of a class, the
     most it may want of that class *)
  fun any (c, vs, most) =
    case below 5 of
      0 => item {name = "full", uses = some (vs, most), defs = some (vs, 1 + below most), temps = [], early = false, call = false, slots = []}
    | 1 => let val reads = below most
           in item {name = "early", uses = some (vs, reads), defs = some (vs, 1), temps = List.tabulate (most - reads - 1, fn _ => newV c),
                    early = true, call = false, slots = []} end
    | 2 => let val reads = 1 + below (most - 1)
           in item {name = "temporaries", uses = some (vs, reads), defs = some (vs, 1), temps = List.tabulate (most - reads, fn _ => newV c),
                    early = false, call = false, slots = []} end
    | 3 => item {name = "call", uses = [], defs = some (vs, 1), temps = [], early = false, call = true, slots = some (vs, 12)}
    | _ => item {name = "slots", uses = some (vs, most), defs = some (vs, 1), temps = [], early = false, call = false, slots = some (vs, 9)}
  fun jump (vs, k, target) =
    let val dsts = some (vs, k) val srcs = List.map (fn d => List.nth (List.filter (fn v => clsOf v = clsOf d) vs, below 20)) dsts
    in
      withPairs (memOk (op' {name = "goto", uses = srcs, defs = dsts, temps = [], early = false, clobAll = false, targets = [target], exit = true,
                             emit = fn () => ()}, srcs), ListPair.zip (dsts, srcs))
    end
  fun define v = item {name = "value", uses = [], defs = [v], temps = [], early = false, call = false, slots = []}

  val target : unit NativeAlloc.target =
    {gPool = List.tabulate (mostG, fn r => r), fPool = fn () => List.tabulate (mostF, fn r => r), maxFrame = 4000,
     load = fn _ => fn () => (), store = fn _ => fn () => ()}
  fun one k =
    let
      val () = (seed := Word.fromInt (k * 7919 + 1); resetV ())
      val gs = List.tabulate (40, fn _ => newV G) val fs = List.tabulate (20, fn _ => newV F)
      fun body n = List.tabulate (n, fn _ => if below 3 = 0 then any (F, fs, mostF) else any (G, gs, mostG))
      val items = Vector.fromList (List.map define (gs @ fs) @ [Lab 1] @ body 30 @ [jump (gs @ fs, 40, 2), Lab 2] @ body 30 @ [jump (gs @ fs, 40, 1)])
      val () = NativeAlloc.bounded items
    in NativeAlloc.check (NativeAlloc.allocate (target, items, [], 0), []); "" end
    handle NativeAlloc.CheckFailed m => "function " ^ Int.toString k ^ ": " ^ m
         | Error.Bug m => "function " ^ Int.toString k ^ ": " ^ m

  fun machine (say, name, gPool, fPool) =
    let val g = List.length gPool val f = List.length fPool
    in
      say (g >= mostG andalso f >= mostF,
           name ^ " gives out the registers that an item may want: " ^ Int.toString mostG ^ " of " ^ Int.toString g
           ^ " general and " ^ Int.toString mostF ^ " of " ^ Int.toString f ^ " floating-point ones")
    end
  fun all say =
    let
      val windows = !NativeTarget.windows
      fun x64 (name, w) = (NativeTarget.windows := w; machine (say, name, NativeX64.gPool, NativeX64.fPool ()))
    in
      x64 ("x86-64 on Linux", false); x64 ("x86-64 on Windows", true); NativeTarget.windows := windows;
      machine (say, "AArch64", NativeA64.gPool, NativeA64.fPool ());
      case List.filter (fn m => m <> "") (List.tabulate (300, one)) of
        [] => say (true, "300 functions allocated in as few registers as one item may want")
      | m :: ms => say (false, Int.toString (1 + List.length ms) ^ " of 300 functions not allocated in as few registers as one item may want: " ^ m)
    end
end
