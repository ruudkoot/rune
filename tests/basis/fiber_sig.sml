(* requires: Fiber Time *)
(* FIBER is Rune's extension: a fiber, whose names can be compared, a wait
   and a key, all three abstract. A wait and a key are of any type, a
   function's and a real's among them, whose values admit no equality. *)
structure TestFiberSig =
struct
  structure S : FIBER = Fiber
  val () = T.check ("Fiber:FIBER/thirteen-values", fn () =>
        let
          val _ : (unit -> unit) -> S.fiber = S.spawn
          val _ : unit -> S.fiber = S.self
          val _ : S.fiber -> unit = S.interrupt
          val _ : unit -> unit = S.yield
          val _ : unit -> int = S.workers
          val _ : S.place * (unit -> int -> int) -> int -> int = S.bound
          val _ : S.place list = [S.Main, S.Own]
          val _ : unit -> (int -> int) S.wait = S.wait
          val _ : real S.wait -> real = S.park
          val _ : real S.wait * Time.time -> real option = S.parkUntil
          val _ : real S.wait * real -> bool = S.unpark
          val _ : unit -> (int -> int) S.key = S.key
          val _ : real S.key -> real option = S.getLocal
          val _ : real S.key * real -> unit = S.setLocal
          val _ : S.fiber * S.fiber -> bool = op =
        in true end)
end
