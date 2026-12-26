(* The bank of shared/concurrent-bank.sml, a fiber for each clerk and the
   accounts variables of transactions. Every GRAIN transfers a clerk lets the
   others run inside its transaction, after its reads, so that it finds at the
   end that another was first and begins again. *)
structure Benchmark =
struct
  structure Transaction = Fibers.Transaction

  val name = "bank-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val grain = Int.max (1, grain)
      val per = size div fibers
      val accounts = Vector.tabulate (Bank.accounts, fn _ => Transaction.new Bank.start)
      fun total () = Transaction.atomically (fn log => Vector.foldl (fn (v, sum) => sum + Transaction.read (log, v)) 0 accounts)
      fun clerk c =
        let
          fun go (i, s, wrong) =
            if i = per then wrong
            else
              let
                val ({from, to, amount}, s) = Bank.transfer s
                val from = Vector.sub (accounts, from) and to = Vector.sub (accounts, to)
                val between = ref (i mod grain = 0)   (* the first time alone *)
                val () = Transaction.atomically (fn log =>
                  let
                    val x = Transaction.read (log, from)
                    val _ = Transaction.read (log, to)
                    val () = if !between then (between := false; Fiber.yield ()) else ()
                  in
                    if x >= amount then
                      (Transaction.write (log, from, Transaction.read (log, from) - amount);
                       Transaction.write (log, to, Transaction.read (log, to) + amount))
                    else ()
                  end)
              in go (i + 1, s, if Bank.audits i andalso total () <> Bank.accounts * Bank.start then wrong + 1 else wrong) end
        in go (0, Bank.seed c, 0) end
      val wrong = List.foldl op+ 0 (Fibers.each (fibers, clerk))
      val commits = Atomic.get Transaction.commits
    in
      Fibers.tell ("transactions begun again", Atomic.get Transaction.aborts);
      Bank.result (fibers, per * fibers, total (), commits, wrong)
    end
end
