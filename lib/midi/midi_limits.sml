(* Adversarial resource bounds for lib/midi (docs/plans/lib/midi.md, M2).

   Implements: MIDI_LIMITS *)
structure MidiLimits :> MIDI_LIMITS =
struct
  type limits = {
    maxFileBytes : int,
    maxTracks : int,
    maxEventsPerTrack : int,
    maxTotalEvents : int,
    maxSysExBytes : int,
    maxMetaBytes : int,
    maxChunkBytes : int,
    maxUnknownChunks : int,
    maxUmpPackets : int,
    maxRiffDepth : int
  }

  val defaults : limits = {
    maxFileBytes = 33554432,
    maxTracks = 512,
    maxEventsPerTrack = 500000,
    maxTotalEvents = 2000000,
    maxSysExBytes = 1048576,
    maxMetaBytes = 262144,
    maxChunkBytes = 16777216,
    maxUnknownChunks = 128,
    maxUmpPackets = 2000000,
    maxRiffDepth = 16
  }

  val strict : limits = {
    maxFileBytes = 1048576,
    maxTracks = 64,
    maxEventsPerTrack = 16384,
    maxTotalEvents = 65536,
    maxSysExBytes = 16384,
    maxMetaBytes = 16384,
    maxChunkBytes = 524288,
    maxUnknownChunks = 16,
    maxUmpPackets = 32768,
    maxRiffDepth = 8
  }

  val generous : limits = {
    maxFileBytes = 268435456,
    maxTracks = 4096,
    maxEventsPerTrack = 5000000,
    maxTotalEvents = 20000000,
    maxSysExBytes = 16777216,
    maxMetaBytes = 4194304,
    maxChunkBytes = 134217728,
    maxUnknownChunks = 1024,
    maxUmpPackets = 20000000,
    maxRiffDepth = 32
  }
end
