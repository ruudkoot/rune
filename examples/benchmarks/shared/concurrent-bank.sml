(* A bank of 64 accounts, between which FIBERS clerks make SIZE transfers in
   all: what does not depend on how they are run. After every 64 transfers a
   clerk adds up all accounts, whose sum is to be what it was. *)
structure Bank =
struct
  val accounts = 64
  val start = 1000
  type transfer = {from : int, to : int, amount : int}
  fun seed clerk = Word32.fromInt (clerk * 7919 + 1)
  (* the transfer after a seed, and the seed after it *)
  fun transfer s : transfer * Word32.word =
    let val s1 = Concurrent.next s val s2 = Concurrent.next s1
    in ({from = Concurrent.high (s1, 0w16) mod accounts, to = Concurrent.high (s2, 0w16) mod accounts,
         amount = Concurrent.high (s2, 0w10) mod 50}, s2) end
  fun audits i = i mod 64 = 63
  (* a transfer and a sum are a transaction each, and each commits once; how many are tried
     again depends on the schedule: it goes to standard error *)
  fun result (clerks, transfers, total, commits, wrong) =
    "bank: " ^ Int.toString clerks ^ " fibers, " ^ Int.toString transfers ^ " transfers, total " ^ Int.toString total ^ " (of "
    ^ Int.toString (accounts * start) ^ "), commits " ^ Int.toString commits ^ " wrong sums seen " ^ Int.toString wrong
end
