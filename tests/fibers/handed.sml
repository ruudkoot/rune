(* What a fiber does between two polls is one step for an interrupt too
   (docs/runtime.md, Turns; docs/native.md, Fibers): it takes one of a stock,
   makes what it keeps of it, and puts that away, with no call and no jump
   back in between; and an interrupt that comes in the middle of this is
   raised once that is done, so that none that was taken is lost. Here it
   sends itself one there each third time. The poll that comes next raises
   it, whether the fiber's turn ends there too or not. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
exception Blocked and Cut
val spawn = fn f => (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
val interrupt = fn f => (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Cut)
val self = _prim "fiber_self" : unit -> unit ref
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (yield (); drain ()) else ()

val many = 1000
val stock = ref many
val kept = ref ([] : (int * int) list)
val cuts = ref 0
val me = self ()
(* this fiber has an interrupt raised at any poll, and not only where it waits *)
val _ = (_prim "rt_interrupt_catch" : exn -> bool) Cut
fun work k =
  let val n = !stock
  in
    if n = 0 then ()
    else
      let val () = stock := n - 1
          val () = if n mod 3 = 0 then interrupt me else ()
          val () = kept := (n, k) :: !kept
      in work (k + 1) end
  end
fun works () = if !stock = 0 then () else (work 0 handle Cut => cuts := !cuts + 1; works ())
(* others have their turns meanwhile *)
fun turns () = if !stock = 0 then () else (yield (); turns ())
val _ = spawn turns
val () = works ()
val () = drain ()
fun down ([], n) = n = many + 1
  | down ((m, _) :: l, n) = m = n andalso down (l, n + 1)
val () = print (Int.toString (length (!kept)) ^ " kept of " ^ Int.toString many ^ (if down (!kept, 1) then ", each once" else ", NOT each once") ^ "; "
                ^ Int.toString (!cuts) ^ " interrupts\n")
(* what is kept after each is the first of a new start *)
val () = print ("each raised at the next poll: " ^ Bool.toString (List.all (fn (n, k) => n mod 3 <> 2 orelse k = 0) (!kept)) ^ "\n")
