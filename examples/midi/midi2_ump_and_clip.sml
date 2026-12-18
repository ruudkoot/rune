(* Build a MIDI 2.0 .midi2 (SMF2CLIP) file with 32-bit high-resolution
   controllers and per-note pitch bend, run MIDI-CI Discovery & Property
   Exchange, and convert bidirectionally with SMF 1.0. *)
structure Midi2UmpAndClip =
struct
  fun main () =
    let
      val clip : Midi2.clip_file = {
        dctpq = 480,
        headerPackets = [Midi2.UmpDctpq 480, Midi2.UmpEndpointInfo {numFunctionBlocks = 1, midi2Capable = true, midi1Capable = true}],
        events = [
          {delta = 0, packet = Midi2.UmpFlexTempo {group = 0, tenNsPerQuarter = 0w50000000}},
          {delta = 0, packet = Midi2.UmpMidi2NoteOn {group = 0, channel = 0, key = 60, attrType = 0, velocity16 = 0xE000, attrData = 0}},
          {delta = 120, packet = Midi2.UmpMidi2PerNotePitchBend {group = 0, channel = 0, key = 60, data32 = 0wx98000000}},
          {delta = 360, packet = Midi2.UmpMidi2NoteOff {group = 0, channel = 0, key = 60, attrType = 0, velocity16 = 0, attrData = 0}}
        ]
      }
      val bytes = Midi2.encodeClipBytes clip
      val parsed = Midi2.parseClipBytes MidiLimits.defaults bytes
      val smf = Midi2.clipToSmf parsed
      val ciPe = Midi2.CiPropertyExchange {
        sourceMuid = 0x101010, destMuid = 0x202020, subId2 = 0x34, requestId = 1,
        header = Json.Object [("resource", Json.String "ResourceList")], body = NONE
      }
      val ciOk = Midi2.decodeCi (Midi2.encodeCi ciPe) = SOME ciPe
    in
      if not (Midi2.isClipFile bytes) orelse length (MidiEdit.allNotes smf) <> 1 orelse not ciOk then
        raise Fail "midi2_ump_and_clip: verification failed"
      else
        print ("midi/midi2_ump_and_clip: clipBytes=" ^ Int.toString (Word8Vector.length bytes)
               ^ " events=" ^ Int.toString (length (#events parsed)) ^ " ciOk=true\n")
    end
end

val () = Midi2UmpAndClip.main ()
