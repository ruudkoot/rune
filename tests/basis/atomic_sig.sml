(* requires: Atomic *)
(* ATOMIC is Rune's extension: a cell, a ticket and an array of cells, all
   three abstract. A cell of any type may be made, a function's and a
   real's among them, whose values admit no equality. *)
structure TestAtomicSig =
struct
  structure S : ATOMIC = Atomic
  val () = T.check ("Atomic:ATOMIC/fifteen-values", fn () =>
        let
          val _ : (int -> int) -> (int -> int) S.t = S.new
          val _ : real S.t -> real = S.get
          val _ : real S.t * real -> unit = S.set
          val _ : real S.t * real -> real = S.exchange
          val _ : real S.t -> real S.ticket = S.ticket
          val _ : real S.ticket -> real = S.value
          val _ : real S.t * real S.ticket * real -> bool = S.compareAndSet
          val _ : int S.t * int -> int = S.fetchAdd
          val _ : int * real -> real S.Array.array = S.Array.array
          val _ : real S.Array.array -> int = S.Array.length
          val _ : real S.Array.array * int -> real = S.Array.get
          val _ : real S.Array.array * int * real -> unit = S.Array.set
          val _ : real S.Array.array * int * real -> real = S.Array.exchange
          val _ : real S.Array.array * int -> real S.ticket = S.Array.ticket
          val _ : real S.Array.array * int * real S.ticket * real -> bool = S.Array.compareAndSet
        in true end)
end
