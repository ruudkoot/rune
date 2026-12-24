# Machine learning diagnostic plots

<!-- Area: Machine learning, NLP, and vision -->

Publication-ready machine learning diagnostic visualizations built over
`lib/ml`, `lib/plot`, `lib/viz`, `lib/draw`, `lib/font`, `lib/image`,
`lib/geom2d`, and `lib/color`, providing `MlPlotTheme` presets (`publication`,
`dark`, `shapTheme`) and `MlPlot` figures for ROC and precision-recall curves,
annotated confusion matrices, calibration reliability diagrams, learning and
validation curves, 2-D decision boundaries, hierarchical clustering dendrograms,
PCA scree plots and biplots, 2-D manifold embeddings, feature importances,
1-D/2-D partial dependence and ICE plots, and SHAP waterfall and summary
charts.

`lib/ml/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/ml.md` (`D1`, `D2`, `D10`).
