(* What a program sees of INet6Sock: the members INET6_SOCK names. `inet6`
   and `in6_addr` are abstract here, as no other signature names them; `inet6`
   keeps the name that it has in the library, which seals it already. *)
structure INet6Sock :> INET6_SOCK where type inet6 = INet6Sock.inet6 = INet6Sock
