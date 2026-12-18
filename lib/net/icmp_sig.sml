(* Echoes of ICMP (RFC 792) and ICMPv6 (RFC 4443): whether a host answers,
   and how long it takes. Windows makes the echo itself (`IcmpSendEcho2`)
   and asks no privilege; Linux makes it with a datagram socket of ICMP
   where the group of the process may (the setting net.ipv4.ping_group_range), and
   with a raw socket where the process may instead; where it may neither,
   an echo raises `NetError.Error` with `PermissionDenied`.

   Area: Networking and protocols

   See also: `NET_DRIVER` *)
signature ICMP =
sig
  (* An answer: who answered, the round trip, the hop limit of the answer
     where it is known, and the echo's sequence number. *)
  type reply = {from : IpAddr.t, rtt : Time.time, hopLimit : int option, sequence : int}

  (* `echo {to, payload, deadline}` sends one echo request with the payload
     and waits for its answer until the deadline.

     Raises: `NetError.Error` with `TimedOut` where no answer comes,
     `HostUnreachable` or `NetworkUnreachable` where the network says so,
     `PermissionDenied` where the program may make no echo. *)
  val echo : {to : IpAddr.t, payload : Word8Vector.vector, deadline : NetDeadline.t} -> reply

  (* `ping a` is the round trip of one echo of 56 bytes, waiting at most 4
     seconds. *)
  val ping : IpAddr.t -> Time.time

  (* `checksum v` is the Internet checksum of `v` (RFC 1071): the ones'
     complement of the ones' complement sum of its 16-bit words.

     Example: `checksum (Word8Vector.fromList [0wx08, 0w0, 0w0, 0w0, 0w0, 0w1, 0w0, 0w1]) = 0wxf7fd` *)
  val checksum : Word8Vector.vector -> word
end
