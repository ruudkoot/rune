(* A selector (docs/ir.md, Suspensions) of a suspension that outlives its own
   update, in lazy ML's reading (k_outlive.sml): the inner run of the pair's
   suspension updates it to P ([k], k), collections come while the outer run
   goes on, and that updates it to P ([100, k], ~k). A selector that nobody
   forced till then gives a field of the second pair, whatever collected
   between; one forced between keeps the field of the first, which it was
   updated with. No collection comes between the outer run's end and the
   first force after it, so that every way enters the same selectors. The
   pair and its selectors are young as it is forced, or old. And a selector
   in that reading itself, which two full collections find running once its
   pair is evaluated and its own way there is short: it is a suspension
   still as its code updates it.
   tests/runner/thunks.sml runs it on every engine. *)
structure L =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
end
datatype pair = P of int list * int   (* (a constructor's fields: a collector takes none of a tuple's) *)
val mark1 = _prim "thunk_selector" : int list L.susp * pair L.susp * int -> unit
val mark2 = _prim "thunk_selector" : int L.susp * pair L.susp * int -> unit
fun first (p : pair L.susp) =
  let val s = L.make (fn () => let val q = p val () = L.blackhole () val v = case L.force q of P (l, _) => l val () = L.update v in v end)
  in mark1 (s, p, 0); s end
fun second (p : pair L.susp) =
  let val s = L.make (fn () => let val q = p val () = L.blackhole () val v = case L.force q of P (_, n) => n val () = L.update v in v end)
  in mark2 (s, p, 1); s end
fun churn 0 acc = acc
  | churn n acc = churn (n - 1) (n :: acc)
fun spin n = let fun go (0, s) = s | go (i, s) = go (i - 1, s + length (churn 500 [])) in go (n, 0) before Runtime.collect () end
fun showl l = String.concatWith "," (List.map Int.toString l)
fun run (k, old) =
  let
    val pair = ref (NONE : pair L.susp option)
    val between = ref (NONE : int list L.susp option)
    val runs = ref 0
    val seen = ref ([] : int list)
    val t =
      L.make (fn () =>
        let
          val v =
            (runs := !runs + 1;
             if !runs = 1 then
               let val _ = L.force (valOf (!pair))
                   val _ = spin 3
                   val () = seen := L.force (valOf (!between))
                   val _ = spin 3
               in P ([100, k], ~k) end
             else P ([k], k))
          val () = L.update v
        in v end)
    val a = first t and b = second t and c = first t
    val () = pair := SOME t
    val () = between := SOME c
    val _ = if old then spin 3 else 0
    val _ = L.force t
    val x = L.force a
    val y = L.force b
    val z = L.force c
    val _ = spin 3
  in
    print (showl x ^ " / " ^ Int.toString y ^ ", between " ^ showl (!seen) ^ " / " ^ showl z ^ "; again "
           ^ showl (L.force a) ^ " / " ^ Int.toString (L.force b) ^ " / " ^ showl (L.force c) ^ "; " ^ Int.toString (!runs) ^ " runs\n")
  end
val () = run (9, false)
val () = run (10, true)
val () = run (11, false)
fun selects (p : pair L.susp) =
  let val s = L.make (fn () => let val q = p val v = case L.force q of P (_, n) => n val () = List.app Runtime.collect [(), ()] val () = L.update v in v end)
  in mark2 (s, p, 1); s end
val () =
  let
    val p = L.make (fn () => let val v = P ([], length (churn 12 [])) val () = L.update v in v end)
    val s = selects p
    val x = L.force s
  in print ("running: " ^ Int.toString x ^ ", again " ^ Int.toString (L.force s) ^ "\n") end
