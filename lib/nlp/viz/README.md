# NLP and Speech Visualization

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 linguistic and speech visualization library over `lib/draw`,
`lib/viz`, `lib/plot`, `lib/svg`, `lib/nlp`, and `lib/nlp/speech`, producing
scalable vector scenes (`Draw.scene`), typed `Svg.document` exports, raster
images (`Image.t`), and composable `VizFigure.panel` layouts.

Provides `NlpVizTheme` for curated light, dark, monochrome, and colorblind-safe
palettes over UPOS tags, NER labels, subword bands, and spectrogram colormaps;
`NlpVizParse` for `displaCy`-style curved dependency arc diagrams and
hierarchical constituency trees; `NlpVizText` for color-coded NER/POS and
subword highlight strips, BPE merge dendrograms, and confusion matrix heatmaps;
and `NlpVizSpeech` for synchronized multi-tier speech displays combining
waveforms, log-Mel spectrograms, YIN F0 contours, VAD intervals, and Praat-style
word and phoneme alignment tiers.
