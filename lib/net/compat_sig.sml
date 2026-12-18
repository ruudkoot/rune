(* The Basis's sockets as the library's, and the library's as the Basis's,
   and the listeners a program is given by systemd (sd_listen_fds(3)). A
   socket of the Basis is a socket of the system, so these cost nothing;
   they belong to the driver of the system (`NetDriver.sync`). The family
   and kind of a socket the library gives the Basis are the caller's word.

   Area: Networking and protocols

   See also: `NET_CONN`, `UDP`, `SOCKET` *)
signature NET_COMPAT =
sig
  (* `fromSocket s` is the connection of a socket of the Basis, which it now
     owns: put in non-blocking mode, closed when the connection is. *)
  val fromSocket : ('af, Socket.active Socket.stream) Socket.sock -> NetConn.conn

  (* `toSocket c` is the Basis's socket of `c`, given up: in blocking mode
     again, and `c` closed without closing it. *)
  val toSocket : NetConn.conn -> ('af, Socket.active Socket.stream) Socket.sock

  (* `listenerFromSocket s` is the listener of a listening socket of the
     Basis. *)
  val listenerFromSocket : ('af, Socket.passive Socket.stream) Socket.sock -> NetConn.listener

  (* `udpFromSocket s` is the datagram socket of one of the Basis. *)
  val udpFromSocket : ('af, Socket.dgram) Socket.sock -> Udp.socket

  (* `udpToSocket s` is the Basis's socket of `s`, given up. *)
  val udpToSocket : Udp.socket -> ('af, Socket.dgram) Socket.sock

  (* `activated ()` is the listeners systemd passed this process (LISTEN_PID
     and LISTEN_FDS, descriptors from 3 on); [] where it passed none. *)
  val activated : unit -> NetConn.listener list
end
