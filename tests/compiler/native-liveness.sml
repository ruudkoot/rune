(* What the native back end's allocation works out of a function's liveness
   (lib/native/backend/alloc.sml), held to what liveness is, worked out item
   by item until nothing changes: what is live into and out of each block,
   the vregs that live across a call, the calls in order,
   and, of the function allocated, the slots that the collector is told of
   at each item and the registers that a call into C there keeps -- for
   functions made by chance, of blocks that jump to each other, with
   handlers in one block or over several, one within another, and of frames
   of fewer than 64 slots and of more. *)
structure NativeLivenessTests =
struct
  open NativeItems
  structure A = NativeAlloc
  fun itemUses (Op r) = #uses r | itemUses (Lab _) = []
  fun itemDefs (Op r) = #defs r @ #temps r | itemDefs (Lab _) = []

  (* numbers by chance: the same on each run *)
  val seed = ref 0w1
  fun below n =
    (seed := Word.andb (!seed * 0w1103 + 0w12345, 0wxFFFFF);
     Word.toInt (Word.>> (!seed, 0w4)) mod n)
  fun times (n, f) = List.tabulate (n, fn _ => f ())
  fun one' vs = List.nth (vs, below (List.length vs))
  fun uniq [] = [] | uniq (v :: vs) = v :: uniq (List.filter (fn w => w <> v) vs)
  fun some (vs, most) = uniq (times (below (most + 1), fn () => one' vs))

  fun item (uses, defs, temps, call) =
    op' {name = "item", uses = uses, defs = defs, temps = temps, early = false, clobAll = call, targets = [], exit = false, emit = fn () => ()}
  fun jump (uses, defs, targets) =
    op' {name = "jump", uses = uses, defs = defs, temps = [], early = false, clobAll = false, targets = targets, exit = true, emit = fn () => ()}
  fun kinded (k, it) = withKind (it, k)

  (* A function: a jump to each of its parts; its blocks in parts of one to three, each part's run one
     after another, a handler or two installed in its first block and taken
     away in its last, and a jump back within the part that leaves what is
     installed as it is; and the handlers' own blocks, which are jumped to
     by nothing and take away those installed below theirs. Each handler with
     those below it. *)
  fun function (vs, parts) =
    let
      val blocks = ref [] and handlers = ref [] and next = ref (parts * 3)
      fun body () =
        times (below 6, fn () => item (some (vs, 3), some (vs, 1), if below 4 = 0 then [newV G] else [], below 4 = 0))
      fun anywhere () = 3 * below parts
      fun exit () = case below 4 of 0 => jump (some (vs, 2), [], [])
                                  | 1 => jump (some (vs, 2), some (vs, 2), [anywhere (), anywhere ()])
                                  | _ => jump (some (vs, 2), some (vs, 2), [anywhere ()])
      fun push h = kinded (Push h, item (some (vs, 1), [], [], false)) :: body ()
      fun pop _ = kinded (Pop, item ([], [], [], false)) :: body ()
      fun part k =
        let
          val size = 1 + below 3
          val hs = List.foldl (fn (_, hs) => let val h = !next in next := h + 1; handlers := (h, hs) :: !handlers; h :: hs end) [] (List.tabulate (below 3, fn k => k))
          fun block j =
            let
              val label = 3 * k + j
              val first = if j = 0 then List.concat (List.map push (List.rev hs)) else []
              val last = if j = size - 1 then List.concat (List.map pop hs) @ [exit ()]
                         else if below 2 = 0 then []
                         else [jump (some (vs, 2), some (vs, 2), (label + 1) :: (if j = 0 then [] else [label]))]
            in blocks := (Lab label :: body () @ first @ body () @ last) :: !blocks end
        in List.app block (List.tabulate (size, fn j => j)) end
      val () = List.app part (List.tabulate (parts, fn k => k))
      val () = List.app (fn (h, hs) => blocks := (Lab h :: body () @ List.concat (List.map pop hs) @ [exit ()]) :: !blocks) (List.rev (!handlers))
    in (Vector.fromList (jump ([], [], List.tabulate (parts, fn k => 3 * k)) :: List.concat (List.rev (!blocks))), !handlers) end

  fun same (a, b) = A.sortU a = A.sortU b
  fun has (vs, v) = List.exists (fn w => w = v) vs
  fun less (a, b) = List.filter (fn v => not (has (b, v))) a

  exception Wrong of string
  fun wrong s = raise Wrong s
  fun show vs = String.concatWith " " (List.map Int.toString vs)
  fun agree (what, got, want) = if same (got, want) then () else wrong (what ^ ": " ^ show (A.sortU got) ^ " for " ^ show (A.sortU want))

  fun check (vs, parts) =
    let
      val (its, handlers) = function (vs, parts)
      val below = handlers val handlers = List.map #1 handlers
      val n = Vector.length its
      val lo as {liveIn, liveOut, innerAt, blocks = {first, last, blockOf, nb}, ...} = A.liveness (its, handlers)
      fun at l = valOf (Option.map #1 (Vector.findi (fn (_, Lab m) => m = l | _ => false) its))
      (* the handler each item raises to, by its label: a walk over the items as a part has them *)
      val inner = Array.array (n, ~1)
      val _ = Vector.foldli (fn (i, Lab l, hs) => (case List.find (fn (h, _) => h = l) below of SOME (_, hs) => hs | NONE => if l mod 3 = 0 then [] else hs)
                              | (i, Op {kind, ...}, hs) =>
                                  (Array.update (inner, i, case hs of h :: _ => h | [] => ~1);
                                   case kind of Push h => h :: hs | Pop => List.tl hs | _ => hs)) [] its
      (* live into each item *)
      val into = Array.array (n + 1, [] : int list)
      fun needs i = case Array.sub (inner, i) of ~1 => [] | h => Array.sub (into, at h)
      fun out i =
        case Vector.sub (its, i) of
          Op {exit = true, targets, ...} => uniq (List.concat (List.map (fn l => Array.sub (into, at l)) targets))
        | _ => Array.sub (into, i + 1)
      fun pass () =
        let
          fun go (i, changed) =
            if i < 0 then changed
            else
              let val it = Vector.sub (its, i)
                  val now = A.sortU (itemUses it @ needs i @ less (out i, itemDefs it))
              in if now = Array.sub (into, i) then go (i - 1, changed) else (Array.update (into, i, now); go (i - 1, true)) end
        in if go (n - 1, false) then pass () else () end
      val () = pass ()
      val () =
        List.app (fn b =>
          let val s = Array.sub (first, b) val e = Array.sub (last, b) val name = " block " ^ Int.toString b
          in agree ("live into" ^ name, Array.sub (liveIn, b), Array.sub (into, s)); agree ("live out of" ^ name, Array.sub (liveOut, b), out e) end)
          (List.tabulate (nb, fn b => b))
      fun handlerAt i = case innerAt i of ~1 => ~1 | b => (case Vector.sub (its, Array.sub (first, b)) of Lab l => l | _ => ~2)
      val () =
        List.app (fn i => if handlerAt i = Array.sub (inner, i) then () else wrong ("the handler at item " ^ Int.toString i)) (List.tabulate (n, fn i => i))
      (* what crosses a call, as the calls are come to *)
      val crossing =
        List.rev (Vector.foldli (fn (i, Op {clobAll = true, defs, ...}, found) =>
                                       List.foldl (fn (v, found) => if List.exists (fn (_, w) => w = v) found then found else (i, v) :: found)
                                                  found (less (out i, defs))
                                   | (_, _, found) => found) [] its)
      val across = A.acrossCalls (its, lo)
      fun sorted found = msort (fn ((c, v), (d, w)) => c < d orelse c = d andalso v < w) found
      val () = if sorted across = sorted crossing andalso List.map #1 across = List.map #1 crossing then ()
               else wrong "what lives across a call, or the calls' order"
      (* the function allocated *)
      val target : unit A.target =
        {gPool = List.tabulate (mostG + 1, fn r => r), fPool = fn () => List.tabulate (mostF + 1, fn r => r), load = fn _ => fn () => (), store = fn _ => fn () => ()}
      val {slotOf, nslots, items, origOf, start, stop, maskAt, liveAcross, ...} = A.allocate (target, its, handlers, 0)
      fun slots vs = A.sortU (List.filter (fn s => not (isRaw s)) (List.mapPartial slotOf vs))
      fun told live = List.filter (fn s => isLive (live, s)) (List.tabulate (nslots, fn s => s))
      val () =
        Vector.appi (fn (i, Lab _) => ()
                      | (i, it) =>
                          let val name = " item " ^ Int.toString i
                          in
                            agree ("the slots at" ^ name, told (maskAt (i, false)), slots (itemUses it @ out i @ needs i));
                            agree ("the slots after" ^ name, told (maskAt (i, true)),
                                   slots (less (out i, case it of Op {defs, ...} => defs | _ => []) @ needs i))
                          end) its
      val () =
        Vector.appi (fn (k, Lab _) => ()
                      | (k, it as Op {kind, ...}) =>
                          case kind of
                            Load _ => () | Store _ => ()
                          | _ =>
                            let
                              val i = origOf k
                              val over = List.filter (fn v => Array.sub (start, v) >= 0 andalso Array.sub (start, v) <= 2 * k
                                                              andalso Array.sub (stop, v) > 2 * k andalso not (has (itemDefs it, v)))
                                                     (List.tabulate (Array.length start, fn v => v))
                            in
                              agree ("the registers across item " ^ Int.toString i, liveAcross (i, over),
                                     List.filter (fn v => isTemp v orelse has (out i, v) orelse has (itemUses (Vector.sub (its, i)), v)) over)
                            end) items
    in (Vector.exists (fn Op {clobAll, ...} => clobAll | _ => false) its, nslots) end

  fun one k =
    let
      val () = (seed := Word.fromInt (k * 7919 + 1); resetV ())
      val large = k mod 4 = 0
      val vs = times (if large then 120 else 30, fn () => newV G) @ times (8, fn () => newV F)
    in (check (vs, if large then 12 else 5), "") end
    handle Wrong m => ((false, 0), "function " ^ Int.toString k ^ ": " ^ m)
         | Error.Bug m => ((false, 0), "function " ^ Int.toString k ^ ": " ^ m)

  fun all say =
    let
      val made = List.tabulate (400, one)
      fun count p = List.length (List.filter p made)
      val far = count (fn ((_, n), _) => n > 64) val near = count (fn ((calls, n), _) => calls andalso n > 0 andalso n <= 64)
    in
      say (far > 50 andalso near > 50, "of the functions made by chance some have frames of more than 64 slots and others of fewer");
      case List.filter (fn (_, m) => m <> "") made of
        [] => say (true, "the liveness of 400 functions, what crosses their calls, their masks and the registers they keep")
      | (_, m) :: ms => say (false, Int.toString (1 + List.length ms) ^ " of 400 functions: " ^ m)
    end
end
