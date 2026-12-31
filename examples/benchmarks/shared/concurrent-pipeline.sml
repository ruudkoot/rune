(* SIZE records through a pipeline of FIBERS stages: what does not depend on
   how the stages are run. A stage makes a new record of the one it is given:
   it keeps the key, a string all versions of the record share, and puts GRAIN
   fresh cells before the last GRAIN of the history. *)
structure Pipeline =
struct
  type record = {key : string, serial : int, total : int, history : int list}
  fun record n : record = {key = "k" ^ Int.toString (n * 7919 mod 1000), serial = n, total = 0, history = []}
  (* the record as stage I, from 1, passes it on *)
  fun stage (i, grain, {key, serial, total, history} : record) : record =
    let
      fun fresh (0, h) = h | fresh (k, h) = fresh (k - 1, (i * 31 + k) :: h)
      val history = fresh (grain, List.take (history, Int.min (List.length history, grain)))
    in
      {key = key, serial = serial, history = history,
       total = (total + String.size key + List.foldl op+ 0 history) mod Concurrent.modulus}
    end
  (* the checksum of the records in the order they arrive; its modulus is a
     prime below 2^24, so that 31 times it fits a 31-bit int *)
  fun sink ({serial, total, ...} : record, sum) = (sum * 31 + total mod 16777213 + serial) mod 16777213
  fun result (stages, records, sum) =
    "pipeline: " ^ Int.toString stages ^ " stages, " ^ Int.toString records ^ " records, checksum " ^ Int.toString sum
end
