# QUIC

<!-- Area: Networking and protocols -->

Pure Standard ML '97 implementation of the QUIC transport protocol
(RFC 9000, RFC 9001, RFC 9002, RFC 9369 QUIC v2, and RFC 9221 Datagrams).

## Architecture

- `QuicTypes` — RFC 9000 variable-length integers, stream ID helpers, transport error codes, and transport parameters (`0x0039`).
- `QuicFrame` — wire encoder/decoder for all 21 RFC 9000 + RFC 9221 frames and packet-number-space legality checks.
- `QuicPacket` — QUIC v1 and v2 long/short headers, RFC 9001 header protection + AEAD sealing/opening, packet-number reconstruction, coalesced datagram splitting, Version Negotiation, and Retry Integrity Tags.
- `QuicRecovery` — RFC 9002 RTT estimation, packet/time-threshold loss detection, PTO scheduling, and NewReno congestion control.
- `QuicConn` — 100% sans-I/O client and server QUIC connection state machine driving `TlsQuic` over explicit monotonic clock instants and `CryptoRandom.source`.
- `Quic` — direct-style client (`Udp`) and concurrent event-loop client/server (`NetLoop`) drivers compatible with both OS sockets and `SimNet`.
