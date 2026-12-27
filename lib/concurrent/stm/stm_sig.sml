(* Transactions: several variables read and written as if in one step.

       fun transfer (from, to, n) =
         atomically (fn t =>
           let val x = read (t, from)
           in
             if x < n then retry t   (* until there is enough *)
             else (write (t, from, x - n); write (t, to, read (t, to) + n))
           end)

   No fiber sees what a transaction has written before all of it is there, and a
   transaction sees nothing that changes while it runs. No mutex is named, and
   so none is taken in the wrong order or forgotten.

   The function of a transaction may be done several times before its writes
   are kept: where a variable that it read is written by another in the
   meantime, it is done again. So it is to do nothing but read and write
   variables: what it prints is printed as often, and a `ref` that it assigns
   stays assigned. Nor may it call `atomically`. One that takes long, on
   variables that others write often, may be done again many times, though
   always because another came to its end.

   In a function that foreign code has called back `atomically` may raise `Fail`:
   where it would wait, and where another fiber lost its turn as its own
   transaction came to its end. Nothing was written then.

   Area: Concurrency

   Status: extension

   See also: `MUTEX`, `MVAR` *)
signature STM =
sig
  (* A variable that transactions share. *)
  type 'a tvar

  (* A transaction under way, for its own function alone. *)
  type tx

  (* `new x` is a variable with the value `x`. *)
  val new : 'a -> 'a tvar

  (* `atomically f` is what `f t` gives, `t` being a new transaction, whose writes
     are all kept then.

     Where `f t` raises an exception none of them is kept, and it raises that.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits (`retry`).

     Example: `let val v = new 1 in atomically (fn t => write (t, v, read (t, v) +
     1)); atomically (fn t => read (t, v)) end = 2`

     Example: `let val v = new 1 in (atomically (fn t => (write (t, v, 2); raise
     Empty)) handle Empty => ()); atomically (fn t => read (t, v)) end = 1` *)
  val atomically : (tx -> 'a) -> 'a

  (* `read (t, v)` is the value of `v` in `t`: what `t` has written, or what `v`
     had as `t` began.

     It raises an exception that has no name here where `v` cannot be read any
     more as it was then, and the transaction is done again; a handler in its
     function for every exception does not keep it from that. *)
  val read : tx * 'a tvar -> 'a

  (* `write (t, v, x)` makes `x` the value of `v` in `t`, and for all others once
     `t` is over. *)
  val write : tx * 'a tvar * 'a -> unit

  (* `retry t` gives `t` up, and does it again once a variable that it has read
     was written.

     Where it has read none that is never. *)
  val retry : tx -> 'a

  (* `orElse (t, f, g)` is `f t`, but where that gives up (`retry`) it is `g t`,
     without what `f t` had written.

     Where `g t` gives up as well, the transaction waits for what either has
     read.

     Example: `atomically (fn t => orElse (t, retry, fn _ => 2)) = 2` *)
  val orElse : tx * (tx -> 'a) * (tx -> 'a) -> 'a
end
