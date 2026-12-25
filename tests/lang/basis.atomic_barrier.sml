(* requires: Atomic *)
(* Each operation of Atomic that stores, given a value just made for a cell
   that is old: the collector of a small nursery finds the value by the card
   that the store marks (docs/runtime.md, The garbage collector), and would
   lose it, or be found out by --gc-verify, where an operation marked none.
   A swap that fails stores nothing, whatever it marked. *)
structure A = Atomic
structure R = Atomic.Array
val n = 200
fun churn k = let fun go (0, acc) = acc | go (i, acc) = go (i - 1, if i mod 7 = 0 then [i] else i :: acc) in length (go (k, [])) end
fun value (i, r) = (i * r, [i, r])
fun sum (x, l) = x + List.foldl op + 0 l

(* cells and an array of cells that outlive a collection before the stores *)
val cells = Vector.tabulate (n, fn _ => A.new (0, []))
val array = R.array (n, (0, []))
val none = churn 20000

val swaps = ref 0
fun swapped b = if b then swaps := !swaps + 1 else ()
fun stores r =
  let
    fun go i =
      if i = n then ()
      else
        let
          val c = Vector.sub (cells, i)
          val v = value (i, r)
        in
          case (i + r) mod 4 of
            0 => (A.set (c, v); R.set (array, i, value (i, r)))
          | 1 => (ignore (A.exchange (c, v)); ignore (R.exchange (array, i, value (i, r))))
          | 2 => (swapped (A.compareAndSet (c, A.ticket c, v));
                  swapped (R.compareAndSet (array, i, R.ticket (array, i), value (i, r))))
          | _ =>
              let val k = A.ticket c val l = R.ticket (array, i)
              in A.set (c, v); R.set (array, i, value (i, r));
                 swapped (A.compareAndSet (c, k, (~1, []))); swapped (R.compareAndSet (array, i, l, (~1, []))) end;
          go (i + 1)
        end
  in go 0 end
fun round (r, acc) =
  if r = 0 then acc
  else
    let
      val () = stores r
      val c = churn 3000
      val s = Vector.foldl (fn (c, s) => s + sum (A.get c)) 0 cells
      fun go (i, s) = if i = n then s else go (i + 1, s + sum (R.get (array, i)))
    in round (r - 1, acc + s + go (0, 0) + c - c) end
val () = print ("held: " ^ Int.toString (round (12, 0)) ^ "\n")
val () = print ("swaps: " ^ Int.toString (!swaps) ^ "\n")
