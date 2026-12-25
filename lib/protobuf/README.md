# Protobuf

<!-- Area: Data formats -->

Bounded pure-SML Protobuf v2/v3 wire-format codec (`ProtoWire`, `PROTO_WIRE`)
supporting in-memory byte slice cursors, O(1)-memory `ByteSource` streaming,
ZigZag signed integers, packed repeated fields, 31-bit-safe `IntInf.int` field
numbers and lengths, adversarial resource limits, and `ByteBuf` wire encoding.
