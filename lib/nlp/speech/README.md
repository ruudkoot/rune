# Speech Processing, Synthesis, and Recognition

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 acoustic DSP, Whisper log-Mel spectrograms, MFCCs, YIN
pitch tracking, Levinson-Durbin LPC, and multi-feature voice activity
detection.

## Modules

- `SpeechError` (`SPEECH_ERROR`) -- structured speech error categories and adversarial resource bounds.
- `SpeechFeature` (`SPEECH_FEATURE`) -- radix-2 and Bluestein FFT/RFFT, STFT/ISTFT, Griffin-Lim, Whisper log-Mel, MFCC, YIN F0, and LPC.
- `SpeechVad` (`SPEECH_VAD`) -- energy, zero-crossing rate, spectral flatness, and adaptive noise-floor VAD.
