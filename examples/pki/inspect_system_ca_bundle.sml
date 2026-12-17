(* Example: Load the host OS system root CA trust store and summarize it. *)
structure InspectSystemCaBundle =
struct
  fun main () =
    let
      val st = PkiTrustStore.loadSystem ()
      val n = PkiTrustStore.count st
    in
      print ("system_ca_roots=" ^ Int.toString n ^ "\n")
    end
end
val () = InspectSystemCaBundle.main ()
