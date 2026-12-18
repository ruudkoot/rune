(* Complete MIDI 2.0 stack: Universal MIDI Packet (UMP, MMA M2-104-UM v1.1.2,
   32/64/96/128-bit packets), normative Appendix D value scaling & bidirectional
   MIDI 1.0 <-> MIDI 2.0 translation, MIDI-CI (MMA M2-101-UM), and MIDI 2.0
   Clip Files (`.midi2` `SMF2CLIP`, MMA M2-116-UM).

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_SMF`, `MIDI_SYSEX`, `JSON` *)
signature MIDI2 =
sig
  (* Decoded Universal MIDI Packet (UMP, 1..4 big-endian 32-bit words). *)
  datatype ump =
      (* MT=0x0 Utility (32-bit) *)
      UmpNoop
    | UmpJrClock of int              (* 16-bit *)
    | UmpJrTimestamp of int          (* 16-bit *)
    | UmpDctpq of int                (* 16-bit ticks per quarter note *)
    | UmpDeltaClockstamp of int      (* 20-bit delta ticks *)
      (* MT=0x1 System Common & Real-Time (32-bit) *)
    | UmpSystem of {group : int, msg : MidiMsg.system_msg}
      (* MT=0x2 MIDI 1.0 Channel Voice in UMP (32-bit) *)
    | UmpMidi1Channel of {group : int, msg : MidiMsg.channel_msg}
      (* MT=0x3 7-bit SysEx Data (64-bit) *)
    | UmpSysEx7 of {group : int, status : int, data : Word8Vector.vector}
      (* MT=0x4 MIDI 2.0 High-Resolution Channel Voice (64-bit) *)
    | UmpMidi2NoteOff of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
    | UmpMidi2NoteOn of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
    | UmpMidi2PolyPressure of {group : int, channel : int, key : int, data32 : Word32.word}
    | UmpMidi2ControlChange of {group : int, channel : int, controller : int, data32 : Word32.word}
    | UmpMidi2ProgramChange of {group : int, channel : int, bankValid : bool, program : int, bankMsb : int, bankLsb : int}
    | UmpMidi2ChannelPressure of {group : int, channel : int, data32 : Word32.word}
    | UmpMidi2PitchBend of {group : int, channel : int, data32 : Word32.word}
    | UmpMidi2PerNotePitchBend of {group : int, channel : int, key : int, data32 : Word32.word}
    | UmpMidi2RegisteredController of {group : int, channel : int, bank : int, index : int, data32 : Word32.word}
    | UmpMidi2AssignableController of {group : int, channel : int, bank : int, index : int, data32 : Word32.word}
    | UmpMidi2PerNoteController of {group : int, channel : int, key : int, assignable : bool, index : int, data32 : Word32.word}
    | UmpMidi2PerNoteManagement of {group : int, channel : int, key : int, detach : bool, reset : bool}
      (* MT=0x5 Extended Data SysEx8 (128-bit) *)
    | UmpSysEx8 of {group : int, status : int, streamId : int, data : Word8Vector.vector}
      (* MT=0xD Flex Data (128-bit) *)
    | UmpFlexTempo of {group : int, tenNsPerQuarter : Word32.word}
    | UmpFlexTimeSig of {group : int, numerator : int, denominator : int, num32nds : int}
    | UmpFlexKeySig of {group : int, channel : int, sharpsFlats : int, tonicNote : int}
    | UmpFlexText of {group : int, channel : int, format : int, status : int, text : string}
      (* MT=0xF UMP Stream Messages (128-bit) *)
    | UmpStartOfClip
    | UmpEndOfClip
    | UmpEndpointInfo of {numFunctionBlocks : int, midi2Capable : bool, midi1Capable : bool}
    | UmpRaw of Word32.word list

  (* Complete MIDI 2.0 Clip File (`.midi2`, `SMF2CLIP` header + UMP packets). *)
  type clip_file = {
    dctpq : int,
    headerPackets : ump list,
    events : {delta : int, packet : ump} list
  }

  (* Decoded MIDI-CI (Capability Inquiry, MMA M2-101-UM) message. *)
  datatype ci_msg =
      CiDiscoveryRequest of {sourceMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
    | CiDiscoveryReply of {sourceMuid : int, destMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
    | CiProfileInquiry of {sourceMuid : int, destMuid : int, channel : int}
    | CiProfileSet of {sourceMuid : int, destMuid : int, channel : int, enable : bool, profileId : Word8Vector.vector}
    | CiPropertyExchange of {sourceMuid : int, destMuid : int, subId2 : int, requestId : int, header : Json.value, body : Json.value option}
    | CiProtocolNegotiation of {sourceMuid : int, destMuid : int, subId2 : int, protocolType : int, version : int}

  (* ---- Normative MMA Appendix D.3 Value Scaling ---- *)

  (* `scale7To16 v` upscales a 7-bit MIDI 1.0 value (`0..127`) to 16-bit MIDI 2.0 (`0..65535`) preserving exact min, center (`64 -> 0x8000`), and max (`127 -> 0xFFFF`).

     Example: `Midi2.scale7To16 0 = 0 andalso Midi2.scale7To16 64 = 0x8000 andalso Midi2.scale7To16 127 = 0xFFFF` *)
  val scale7To16 : int -> int

  (* `downscale16To7 v` downscales a 16-bit MIDI 2.0 value to 7-bit (`v >> 9`).

     Example: `Midi2.downscale16To7 (Midi2.scale7To16 99) = 99` *)
  val downscale16To7 : int -> int

  (* `scale7To32 v` upscales a 7-bit MIDI 1.0 value (`0..127`) to 32-bit MIDI 2.0 preserving center `0x80000000` and max `0xFFFFFFFF`.

     Example: `Midi2.scale7To32 64 = 0wx80000000 andalso Midi2.scale7To32 127 = 0wxFFFFFFFF` *)
  val scale7To32 : int -> Word32.word

  (* `downscale32To7 w` downscales a 32-bit MIDI 2.0 value to 7-bit (`w >> 25`). *)
  val downscale32To7 : Word32.word -> int

  (* `scale14To32 v` upscales a 14-bit MIDI 1.0 value (`0..16383`, center `8192`) to 32-bit MIDI 2.0.

     Example: `Midi2.scale14To32 8192 = 0wx80000000 andalso Midi2.scale14To32 16383 = 0wxFFFFFFFF` *)
  val scale14To32 : int -> Word32.word

  (* `downscale32To14 w` downscales a 32-bit MIDI 2.0 value to 14-bit (`w >> 18`). *)
  val downscale32To14 : Word32.word -> int

  (* ---- UMP Binary Codec ---- *)

  (* `umpWordCount mt` returns the normative word count (`1`, `2`, `3`, or `4`) for 4-bit Message Type `mt`.

     Example: `Midi2.umpWordCount 0x2 = 1 andalso Midi2.umpWordCount 0x4 = 2 andalso Midi2.umpWordCount 0xF = 4` *)
  val umpWordCount : int -> int

  (* `encodeUmp pkt` encodes a UMP packet into its 1..4 big-endian 32-bit words. *)
  val encodeUmp : ump -> Word32.word list

  (* `encodeUmpBytes pkts` encodes a UMP packet list into big-endian bytes. *)
  val encodeUmpBytes : ump list -> Word8Vector.vector

  (* `decodeUmpBytes limits bytes` decodes a stream of UMP packets from big-endian bytes. *)
  val decodeUmpBytes : MidiLimits.limits -> Word8Vector.vector -> ump list

  (* ---- Bidirectional MIDI 1.0 <-> MIDI 2.0 Translation ---- *)

  (* `midi1ToUmp {group, upgradeToMidi2} msg` translates a MIDI 1.0 wire message into UMP packet(s). *)
  val midi1ToUmp : {group : int, upgradeToMidi2 : bool} -> MidiMsg.wire_msg -> ump list

  (* `umpToMidi1 pkt` translates a UMP packet back into MIDI 1.0 wire message(s), if representable. *)
  val umpToMidi1 : ump -> MidiMsg.wire_msg list

  (* ---- MIDI 2.0 Clip File (`.midi2` / `SMF2CLIP`, MMA M2-116-UM) ---- *)

  (* `isClipFile bytes` returns `true` iff `bytes` begins with the 8-byte `"SMF2CLIP"` header. *)
  val isClipFile : Word8Vector.vector -> bool

  (* `parseClipBytes limits bytes` parses a `.midi2` Clip File into `clip_file`. *)
  val parseClipBytes : MidiLimits.limits -> Word8Vector.vector -> clip_file

  (* `encodeClipBytes clip` serializes `clip` to a `.midi2` (`SMF2CLIP`) binary buffer. *)
  val encodeClipBytes : clip_file -> Word8Vector.vector

  (* `smfToClip {upgradeToMidi2} smf` converts an SMF 1.0 file into a MIDI 2.0 Clip File. *)
  val smfToClip : {upgradeToMidi2 : bool} -> MidiSmf.smf -> clip_file

  (* `clipToSmf clip` converts a MIDI 2.0 Clip File back into a Standard MIDI File. *)
  val clipToSmf : clip_file -> MidiSmf.smf

  (* ---- MIDI-CI (MMA M2-101-UM) ---- *)

  (* `encodeCi msg` encodes a MIDI-CI message into a Universal Non-Real-Time SysEx payload (`7E 7F 0D ...`). *)
  val encodeCi : ci_msg -> Word8Vector.vector

  (* `decodeCi payload` decodes a MIDI-CI SysEx payload, returning `NONE` if not a MIDI-CI message. *)
  val decodeCi : Word8Vector.vector -> ci_msg option
end
