# structure NlpVizSpeech

[NLP and Speech Visualization](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NlpVizSpeech**

|  |  |
| --- | --- |
| Signature | [`NLP_VIZ_SPEECH`](../sig/NLP_VIZ_SPEECH.md) |
| Status | required |
| Members | 7 |
| Tests | not listed |
| Source | [lib/nlp/viz/nlp\_viz\_speech.sml](../../../../lib/nlp/viz/nlp_viz_speech.sml) |

## Synopsis

```sml
structure NlpVizSpeech :> NLP_VIZ_SPEECH
```

Synchronized multi-tier speech visualization combining time-domain waveform,
adaptive VAD spans, dB log-Mel spectrogram heatmap, overlaid YIN F0 contour,
and Praat-style word and phoneme time-alignment tiers.

## Members

What each means is on [`NLP_VIZ_SPEECH`](../sig/NLP_VIZ_SPEECH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`phoneme_span`](../sig/NLP_VIZ_SPEECH.md#type-phoneme_span) | `{endSec : real, label : string, startSec : real}` |
| type | [`speech_config`](../sig/NLP_VIZ_SPEECH.md#type-speech_config) | `{book : FontBook.t, fmaxHz : real, fminHz : real, hopLength : int, melScale : SpeechFeature.mel_scale, nFft : int, nMels : int, pitchRangeHz : real * real, showF0 : bool, showSpectrogram : bool, showVad : bool, showWaveform : bool, theme : {arcLabelFill : Color.t, arcLabelText : Color.t, arcStroke : Color.t, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, defaultTagColor : Color.t, f0Color : Color.t, f0HaloColor : Color.t, name : string, nerPalette : (string * Color.t) list, rootStroke : Color.t, spectrogramCmap : (real * Color.t) list, subwordPalette : Color.t vector, tierBg : Color.t, tierBorder : Color.t, tokenBorder : Color.t, tokenFill : Color.t, uposPalette : (string * Color.t) list, vadBorder : Color.t, vadFill : Color.t, waveformColor : Color.t}, title : string option, vadOptions : {energyThresholdDb : real, flatnessMax : real, frameMs : int, hangoverFrames : int, hopMs : int, minSilenceMs : int, minSpeechMs : int, onsetFrames : int, zcrMax : real, zcrMin : real}, widthPt : real}` |
| val | [`defaultSpeechConfig`](../sig/NLP_VIZ_SPEECH.md#val-defaultspeechconfig) | `FontBook.t -> speech_config` |
| val | [`logMelSpectrogram`](../sig/NLP_VIZ_SPEECH.md#val-logmelspectrogram) | `{fmaxHz : real, fminHz : real, hopLength : int, nFft : int, nMels : int, scale : SpeechFeature.mel_scale} -> Audio.t -> {durationSec : real, frames : real vector vector, maxDb : real, minDb : real}` |
| val | [`speechToDraw`](../sig/NLP_VIZ_SPEECH.md#val-speechtodraw) | `speech_config -> {audio : Audio.t, phonemes : phoneme_span list, transcript : SpeechTranscript.t option} -> {background : Color.t option, heightPt : real, root : Draw.node, widthPt : real}` |
| val | [`speechToPanel`](../sig/NLP_VIZ_SPEECH.md#val-speechtopanel) | `speech_config -> {audio : Audio.t, phonemes : phoneme_span list, transcript : SpeechTranscript.t option} -> VizFigure.panel` |
| val | [`speechToSvg`](../sig/NLP_VIZ_SPEECH.md#val-speechtosvg) | `speech_config -> {audio : Audio.t, phonemes : phoneme_span list, transcript : SpeechTranscript.t option} -> {baseUri : Uri.t option, epilog : Xml.prolog_item list, profile : Svg.profile, prolog : Xml.prolog_item list, root : {children : Svg.node list, common : {ariaLabel : string option, classes : string list, dataAttrs : (string * string) list, extraAttrs : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, id : string option, inlineStyle : {important : bool, name : string, value : CssSyntax.component_value list} list, lang : string option, role : string option, style : {clipPath : string option, clipRule : SvgStyle.fill_rule option, color : Color.t option, colorInterpolation : SvgStyle.color_interp option, colorInterpolationFilters : SvgStyle.color_interp option, customDecls : {important : bool, name : string, value : CssSyntax.component_value list} list, display : string option, dominantBaseline : SvgStyle.dominant_baseline option, fill : SvgStyle.paint option, fillOpacity : real option, fillRule : SvgStyle.fill_rule option, filter : string option, fontFamily : string option, fontSize : CssValue.length option, fontStyle : string option, fontWeight : string option, isolation : string option, letterSpacing : CssValue.length option, markerEnd : string option, markerMid : string option, markerStart : string option, mask : string option, mixBlendMode : string option, opacity : real option, overflow : string option, paintOrder : SvgStyle.paint_step list option, stroke : SvgStyle.paint option, strokeDasharray : CssValue.length list option, strokeDashoffset : CssValue.length option, strokeLinecap : SvgStyle.linecap option, strokeLinejoin : SvgStyle.linejoin option, strokeMiterlimit : real option, strokeOpacity : real option, strokeWidth : CssValue.length option, textAnchor : SvgStyle.text_anchor option, vectorEffect : SvgStyle.vector_effect option, visibility : SvgStyle.visibility option, whiteSpace : string option}, tabindex : int option, transform : SvgTransform.transform list}, height : CssValue.length option, namespaces : {prefix : string option, uri : string} list, preserveAspectRatio : {align : Geom2d.align, meetOrSlice : Geom2d.meet_or_slice} option, viewBox : {height : real, minX : real, minY : real, width : real} option, width : CssValue.length option}}` |

---

<sub>Generated by runedoc from lib/nlp/viz/nlp\_viz\_speech.sml; do not edit.</sub>
