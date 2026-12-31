(* The bank of shared/concurrent-bank.sml, its clerks taking turns of GRAIN
   transfers in one loop: the accounts are an array, and a transaction is its
   reads and writes. *)
structure Benchmark =
struct
  val name = "bank-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val per = size div fibers
      val accounts = Array.array (Bank.accounts, Bank.start)
      val seeds = Array.tabulate (fibers, Bank.seed)
      val commits = ref 0
      val wrong = ref 0
      fun total () = Array.foldl op+ 0 accounts
      fun step (clerk, i) =
        let
          val ({from, to, amount}, s) = Bank.transfer (Array.sub (seeds, clerk))
          val () = Array.update (seeds, clerk, s)
        in
          if Array.sub (accounts, from) >= amount then
            (Array.update (accounts, from, Array.sub (accounts, from) - amount);
             Array.update (accounts, to, Array.sub (accounts, to) + amount))
          else ();
          commits := !commits + 1;
          if Bank.audits i then
            (commits := !commits + 1; if total () = Bank.accounts * Bank.start then () else wrong := !wrong + 1)
          else ()
        end
    in
      Concurrent.turns (fibers, per, grain, step);
      Bank.result (fibers, per * fibers, total (), !commits, !wrong)
    end
end
