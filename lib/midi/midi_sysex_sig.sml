(* MIDI 1.0 System Exclusive codecs: 1- & 3-byte Manufacturer IDs, Universal
   Non-Real-Time (`0x7E`) & Real-Time (`0x7F`) SysEx (Identity, GM1/GM2/GS/XG
   Reset, Master Volume/Balance/Tuning, MTC Full Frame & Quarter-Frame
   assembler, MMC, MTS microtonal tuning with XOR checksum, MSC, and SDS).

   Area: Audio and MIDI

   See also: `MIDI_MSG`, `MIDI_WIRE`, `MIDI_TIMELINE` *)
signature MIDI_SYSEX =
sig
  (* MIDI Manufacturer ID (`0x01..0x7D`, 3-byte extended `0x00 xx yy`, or Universal `0x7E`/`0x7F`). *)
  datatype manufacturer_id =
      MfrShort of int
    | MfrExtended of int * int
    | UniversalNonRealTime
    | UniversalRealTime

  (* MIDI Machine Control (MMC) command codes (`7F dev 06 cmd`). *)
  datatype mmc_cmd =
      MmcStop
    | MmcPlay
    | MmcDeferredPlay
    | MmcFastForward
    | MmcRewind
    | MmcRecordStrobe
    | MmcRecordExit
    | MmcRecordPause
    | MmcPause
    | MmcEject
    | MmcChase
    | MmcReset
    | MmcLocate of MidiMsg.smpte_time
    | MmcUnknown of int * Word8Vector.vector

  (* One MIDI Tuning Standard (MTS) 3-byte pitch entry (`semitone`, `cents` in `0..16383` = `1/16384` semitone; `0x7F 0x7F 0x7F` = no change). *)
  type mts_entry = {
    semitone : int,
    fraction : int (* 14-bit 0..16383 *)
  }

  (* Decoded Universal & Vendor SysEx message. *)
  datatype decoded =
      IdentityRequest of {deviceId : int}
    | IdentityReply of {
        deviceId : int,
        manufacturer : manufacturer_id,
        family : int,
        member : int,
        version : Word8Vector.vector
      }
    | Gm1SystemOn of {deviceId : int}
    | GmSystemOff of {deviceId : int}
    | Gm2SystemOn of {deviceId : int}
    | RolandGsReset
    | YamahaXgSystemOn
    | MasterVolume of {deviceId : int, value : int}    (* 14-bit 0..16383 *)
    | MasterBalance of {deviceId : int, value : int}   (* 14-bit 0..16383 *)
    | MasterFineTuning of {deviceId : int, value : int}
    | MasterCoarseTuning of {deviceId : int, semitones : int}
    | MtcFullFrame of {deviceId : int, time : MidiMsg.smpte_time}
    | Mmc of {deviceId : int, cmd : mmc_cmd}
    | MtsSingleNote of {
        realtime : bool,
        deviceId : int,
        program : int,
        changes : (int * mts_entry) list
      }
    | MtsBulkDump of {
        deviceId : int,
        program : int,
        name : string,
        entries : mts_entry vector
      }
    | MtsScaleOctave1Byte of {
        realtime : bool,
        deviceId : int,
        channelMask : int,
        offsetsCents : int vector (* 12 values in ~64..+63 cents *)
      }
    | Msc of {deviceId : int, format : int, command : int, data : Word8Vector.vector}
    | VendorSysEx of {manufacturer : manufacturer_id, data : Word8Vector.vector}

  (* Stateful 8-message MIDI Time Code (MTC) Quarter-Frame assembler. *)
  type mtc_assembler

  (* `decode payload` decodes a SysEx payload (without leading `0xF0` or trailing `0xF7`). *)
  val decode : Word8Vector.vector -> decoded

  (* `encode msg` encodes `msg` into a SysEx payload (without leading `0xF0` or trailing `0xF7`). *)
  val encode : decoded -> Word8Vector.vector

  (* `manufacturerName m` returns the known MMA manufacturer name for `m`, if recognized.

     Example: `MidiSysEx.manufacturerName (MidiSysEx.MfrShort 0x41) = SOME "Roland"` *)
  val manufacturerName : manufacturer_id -> string option

  (* `mtsEntryToHz entry` converts an MTS tuning entry to frequency in Hz (`A4 = 440.0` Hz).

     Example: `Real.abs (MidiSysEx.mtsEntryToHz {semitone = 69, fraction = 0} - 440.0) < 1e~9` *)
  val mtsEntryToHz : mts_entry -> real

  (* `hzToMtsEntry hz` encodes a positive frequency in Hz into its nearest 3-byte MTS tuning entry. *)
  val hzToMtsEntry : real -> mts_entry

  (* `newMtcAssembler ()` returns an initial empty MTC Quarter-Frame assembler. *)
  val newMtcAssembler : unit -> mtc_assembler

  (* `feedMtcQuarterFrame (asm, {msgType, nibble})` feeds one `0xF1` Quarter-Frame message, returning `(asm', SOME time)` once a full 8-piece frame is assembled. *)
  val feedMtcQuarterFrame : mtc_assembler * {msgType : int, nibble : int} -> mtc_assembler * MidiMsg.smpte_time option
end
