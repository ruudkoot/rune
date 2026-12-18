# Simulated networks

<!-- Area: Networking and protocols -->

A simulated network for tests (`SimNet`): hosts with addresses, links with
latency, loss, reordering and bandwidth, partitions, a virtual clock and a
seed, under the networking library's driver, so that the code of `Tcp`,
`Udp`, `NetConn` and `NetLoop` runs in it unchanged and the same seed gives
the same run, event for event.

A host is a driver (`SimNet.driver`): code run with it current
(`NetDriver.using`) is that host, and its deadlines are on the world's
clock, which moves only while something waits. The code under test waits in
direct style; every other host is a set of functions of the world's shared
event loop (`SimNet.loop`), which the world runs while that code waits.
`SimNet.trace` writes what happened, one line to an event, for golden
files. This is the deterministic simulation that docs/plans/lib/net.md, D12,
asks the protocol libraries to be tested under.

The library is Rune's alone, like the networking library it simulates.
