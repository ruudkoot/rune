(* Top-level and one-directory-deep examples retain the existing oracle scope.
   Multi-file applications are compiled through their real .build entrypoint;
   generation-dependent providers have explicit focused host gates. *)
structure ExampleProjects =
struct
  open Sh
  datatype gate = Ordinary | Sdl | NativeWin32 | RuneOnly
  type project={build:string,libraries:string list,sources:string list,gate:gate}
  val projects : project list =
    [{build="examples/win32/mock.build",libraries=["ffi/win32/mock"],
      sources=["examples/win32/app.sml","examples/win32/mock-main.sml"],gate=Ordinary},
     {build="examples/win32/sdl.build",libraries=["ffi/win32/sdldriver","ffi/win32/model"],
      sources=["examples/win32/app.sml","examples/win32/sdl-main.sml"],gate=Sdl},
     {build="examples/win32/native.build",libraries=["ffi/win32/native"],
      sources=["examples/win32/app.sml","examples/win32/native-main.sml"],gate=NativeWin32},
     {build="examples/sdl/hello.build",libraries=["sdl"],sources=["examples/sdl/hello.sml"],gate=Sdl},
     {build="examples/xml/outline.build",libraries=["xml"],sources=["examples/xml/outline.sml"],gate=Ordinary},
     {build="examples/json/query_and_canonicalize.build",libraries=["json","json/path"],sources=["examples/json/query_and_canonicalize.sml"],gate=Ordinary},
     {build="examples/json/tsconfig_updater.build",libraries=["json"],sources=["examples/json/tsconfig_updater.sml"],gate=Ordinary},
     {build="examples/json/ndjson_filter.build",libraries=["json"],sources=["examples/json/ndjson_filter.sml"],gate=Ordinary},
     {build="examples/xml/feed.build",libraries=["xml","uri"],sources=["examples/xml/feed.sml"],gate=Ordinary},
     {build="examples/xml/svg.build",libraries=["xml"],sources=["examples/xml/svg.sml"],gate=Ordinary},
     {build="examples/xml/lint.build",libraries=["xml"],sources=["examples/xml/lint.sml"],gate=Ordinary},
     {build="examples/xpath/query.build",libraries=["xml","xdm","xpath"],sources=["examples/xpath/query.sml"],gate=Ordinary},
     {build="examples/xsd/validate.build",libraries=["xml","xdm","xpath","xsd"],sources=["examples/xsd/validate.sml"],gate=Ordinary},
     {build="examples/xquery/report.build",libraries=["xml","xdm","xpath","xsd","xquery"],sources=["examples/xquery/report.sml"],gate=Ordinary},
     {build="examples/xslt/stream_transform.build",libraries=["xml","xdm","xpath","xsd","xslt"],sources=["examples/xslt/stream_transform.sml"],gate=Ordinary},
     {build="examples/xproc/publish.build",libraries=["uri","xml","xinclude","xdm","xpath","xsd","xquery","xslt","xproc"],sources=["examples/xproc/publish.sml"],gate=Ordinary},
     {build="examples/svg/chart.build",libraries=["color","geom2d","svg"],sources=["examples/svg/chart.sml"],gate=Ordinary},
     {build="examples/svg/diagram.build",libraries=["color","geom2d","svg"],sources=["examples/svg/diagram.sml"],gate=Ordinary},
     {build="examples/svg/optimize.build",libraries=["geom2d","css","svg"],sources=["examples/svg/optimize.sml"],gate=Ordinary},
     {build="examples/svg/compose.build",libraries=["color","geom2d","svg"],sources=["examples/svg/compose.sml"],gate=Ordinary},
     {build="examples/image/inspect_convert.build",libraries=["icc","exif","image","png","jpeg"],sources=["examples/image/inspect_convert.sml"],gate=Ordinary},
     {build="examples/image/color_pipeline.build",libraries=["color","icc","image","png"],sources=["examples/image/color_pipeline.sml"],gate=Ordinary},
     {build="examples/image/apng_sprite.build",libraries=["image","png"],sources=["examples/image/apng_sprite.sml"],gate=Ordinary},
     {build="examples/image/jpeg_lab.build",libraries=["icc","exif","image","jpeg"],sources=["examples/image/jpeg_lab.sml"],gate=Ordinary},
     {build="examples/tiff/multipage_archive.build",libraries=["icc","exif","image","tiff"],sources=["examples/tiff/multipage_archive.sml"],gate=Ordinary},
     {build="examples/opentype/font_inspector_subset.build",libraries=["geom2d","opentype"],sources=["examples/opentype/font_inspector_subset.sml"],gate=Ordinary},
     {build="examples/pdf/typeset_report.build",libraries=["color","geom2d","icc","image","png","jpeg","tiff","opentype","pdf"],sources=["examples/pdf/typeset_report.sml"],gate=Ordinary},
     {build="examples/pdf/merge_stamp_incremental.build",libraries=["geom2d","opentype","pdf"],sources=["examples/pdf/merge_stamp_incremental.sml"],gate=Ordinary},
     {build="examples/font/shaping_and_math.build",libraries=["unicode","color","geom2d","opentype","image","png","svg","svg/draw","font","draw"],sources=["examples/font/shaping_and_math.sml"],gate=RuneOnly},
     {build="examples/font/glyph_atlas_hinting.build",libraries=["opentype","image","png","font"],sources=["examples/font/glyph_atlas_hinting.sml"],gate=RuneOnly},
     {build="examples/draw/vector_2d_svg_pdf.build",libraries=["color","geom2d","image","png","svg","svg/draw","pdf","pdf/draw","font","draw"],sources=["examples/draw/vector_2d_svg_pdf.sml"],gate=RuneOnly},
     {build="examples/draw/scene_3d_projection.build",libraries=["color","geom2d","geom3d","image","png","svg","svg/draw","pdf","pdf/draw","font","draw"],sources=["examples/draw/scene_3d_projection.sml"],gate=RuneOnly},
     {build="examples/net/echo_server.build",libraries=["net/addr","net"],sources=["examples/net/echo_server.sml"],gate=RuneOnly},
     {build="examples/net/http_exchange.build",libraries=["net/addr","net"],sources=["examples/net/http_exchange.sml"],gate=RuneOnly},
     {build="examples/net/simulated_network.build",libraries=["net/addr","net","net/sim","random"],sources=["examples/net/simulated_network.sml"],gate=RuneOnly},
     {build="examples/plot/math_gallery.build",libraries=["color","geom2d","math/float","stats/core","opentype","image","png","tiff","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/plot/math_gallery.sml"],gate=RuneOnly},
     {build="examples/plot/stats_gallery.build",libraries=["color","geom2d","math/float","stats/core","opentype","image","png","tiff","svg","svg/draw","pdf","pdf/draw","font","draw","plot"],sources=["examples/plot/stats_gallery.sml"],gate=RuneOnly},
     {build="examples/calendar/multi_calendar_pivot.build",libraries=["calendar"],sources=["examples/calendar/multi_calendar_pivot.sml"],gate=RuneOnly},
     {build="examples/calendar/finance_schedule_and_plot.build",libraries=["rational","color","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","calendar","plot","calendar/plot"],sources=["examples/calendar/finance_schedule_and_plot.sml"],gate=RuneOnly},
     {build="examples/finance/curves_surfaces_and_calibration.build",libraries=["random","math/float","stats/core","tensor","color","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","calendar","viz","plot","finance"],sources=["examples/finance/curves_surfaces_and_calibration.sml"],gate=RuneOnly},
     {build="examples/finance/contracts_mc_and_pde.build",libraries=["random","math/float","stats/core","color","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","calendar","viz","plot","calendar/plot","finance"],sources=["examples/finance/contracts_mc_and_pde.sml"],gate=RuneOnly},
     {build="examples/finance/portfolio_xva_and_risk.build",libraries=["random","color","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","calendar","viz","plot","calendar/plot","finance"],sources=["examples/finance/portfolio_xva_and_risk.sml"],gate=RuneOnly},
     {build="examples/logic/signatures_mixfix_and_unification.build",libraries=["unicode","pretty","logic"],sources=["examples/logic/signatures_mixfix_and_unification.sml"],gate=RuneOnly},
     {build="examples/logic/completion_rewriting_and_groebner.build",libraries=["color","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot","logic","rational","math/algebra","math/nt","math/realinf","math/poly"],sources=["examples/logic/completion_rewriting_and_groebner.sml"],gate=RuneOnly},
     {build="examples/logic/sat_modal_and_fol_prover.build",libraries=["bdd","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot","logic"],sources=["examples/logic/sat_modal_and_fol_prover.sml"],gate=RuneOnly},
     {build="examples/sqlite/ledger_and_wal.build",libraries=["sqlite"],sources=["examples/sqlite/ledger_and_wal.sml"],gate=RuneOnly},
     {build="examples/sqlite/search_geo_json.build",libraries=["sqlite"],sources=["examples/sqlite/search_geo_json.sml"],gate=RuneOnly},
     {build="examples/sqlite/query_plan_and_storage_viz.build",libraries=["sqlite","color","geom2d","math/float","stats/core","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","plot"],sources=["examples/sqlite/query_plan_and_storage_viz.sml"],gate=RuneOnly},
     {build="examples/realinf/constants_cancellation_and_precision.build",libraries=["rational","math/realinf"],sources=["examples/realinf/constants_cancellation_and_precision.sml"],gate=RuneOnly},
     {build="examples/realinf/special_functions_and_complex_plane.build",libraries=["rational","math/realinf","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/realinf/special_functions_and_complex_plane.sml"],gate=RuneOnly},
     {build="examples/realinf/cas_numerical_engine.build",libraries=["rational","math/realinf","math/linalg","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/realinf/cas_numerical_engine.sml"],gate=RuneOnly},
     {build="examples/math/nt_factoring_and_ecpp.build",libraries=["rational","random","math/algebra","math/realinf","math/nt","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/math/nt_factoring_and_ecpp.sml"],gate=RuneOnly},
     {build="examples/math/number_fields_and_class_groups.build",libraries=["rational","random","math/algebra","math/realinf","math/nt","math/poly","math/linalg","math/nf","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/math/number_fields_and_class_groups.sml"],gate=RuneOnly},
     {build="examples/math/elliptic_curves_bsd_and_heegner.build",libraries=["rational","math/algebra","math/realinf","math/nt","math/poly","math/padic","math/linalg","math/nf","math/curve","math/modform","stats/core","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/math/elliptic_curves_bsd_and_heegner.sml"],gate=RuneOnly},
     {build="examples/math/modular_forms_and_lfunctions.build",libraries=["rational","math/algebra","math/realinf","math/nt","math/poly","math/padic","math/linalg","math/nf","math/curve","math/modform","math/lfun","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/math/modular_forms_and_lfunctions.sml"],gate=RuneOnly},
     {build="examples/math/invariant_scheme.build",libraries=["rational","math/algebra","math/poly","math/linalg","math/commalg","math/scheme","json","color","geom2d","svg"],sources=["examples/math/invariant_scheme.sml"],gate=RuneOnly},
     {build="examples/math/ag_goppa_code.build",libraries=["rational","random","math/algebra","math/poly","math/funfield","math/code","json","color","geom2d","svg"],sources=["examples/math/ag_goppa_code.sml"],gate=RuneOnly},
     {build="examples/math/toric_quantum.build",libraries=["rational","math/algebra","math/poly","math/polytope","math/scheme","math/code","json","color","geom2d","svg"],sources=["examples/math/toric_quantum.sml"],gate=RuneOnly},
     {build="examples/math/galois_group_atlas.build",libraries=["rational","math/algebra","math/poly","math/realinf","math/group","math/ncalg","math/rep","math/nf","json","color","geom2d","svg"],sources=["examples/math/galois_group_atlas.sml"],gate=RuneOnly},
     {build="examples/math/genus2_chabauty.build",libraries=["rational","math/algebra","math/poly","math/realinf","math/padic","math/linalg","math/curve","math/scheme","json","color","geom2d","svg"],sources=["examples/math/genus2_chabauty.sml"],gate=RuneOnly},
     {build="examples/math/hilbert_algebraic_mf.build",libraries=["rational","math/algebra","math/poly","math/linalg","math/nf","math/modform","json","color","geom2d","svg"],sources=["examples/math/hilbert_algebraic_mf.sml"],gate=RuneOnly},
     {build="examples/math/chemical_dae_pde.build",libraries=["tensor","math/diffeq","math/pde","json"],sources=["examples/math/chemical_dae_pde.sml"],gate=RuneOnly},
     {build="examples/math/fem_mesh_poisson.build",libraries=["geom2d","tensor","sparse","math/pde","svg","json"],sources=["examples/math/fem_mesh_poisson.sml"],gate=RuneOnly},
     {build="examples/math/portfolio_conic_opt.build",libraries=["random","tensor","sparse","stats/core","stats/multivar","math/opt","math/opt/io","json"],sources=["examples/math/portfolio_conic_opt.sml"],gate=RuneOnly},
     {build="examples/math/scattered_surface_fit.build",libraries=["random","math/float","tensor","math/interp","json"],sources=["examples/math/scattered_surface_fit.sml"],gate=RuneOnly},
     {build="examples/math/time_series_changepoints.build",libraries=["random","tensor","stats/core","stats","json"],sources=["examples/math/time_series_changepoints.sml"],gate=RuneOnly},
     {build="examples/math/exotic_options_desk.build",libraries=["tensor","finance","json"],sources=["examples/math/exotic_options_desk.sml"],gate=RuneOnly},
     {build="examples/math/cpsat_jobshop_rcpsp.build",libraries=["fd","math/cpsat","math/cpsat/io","math/combopt","math/combopt/io","json"],sources=["examples/math/cpsat_jobshop_rcpsp.sml"],gate=RuneOnly},
     {build="examples/math/pdlp_large_lp.build",libraries=["tensor","sparse","graph","math/opt","math/opt/io","math/combopt","json"],sources=["examples/math/pdlp_large_lp.sml"],gate=RuneOnly},
     {build="examples/math/vrptw_delivery_fleet.build",libraries=["math/routing","math/routing/io","json"],sources=["examples/math/vrptw_delivery_fleet.sml"],gate=RuneOnly},
     {build="examples/math/arcflow_bin_packing.build",libraries=["math/combopt","math/combopt/io","json"],sources=["examples/math/arcflow_bin_packing.sml"],gate=RuneOnly},
     {build="examples/math/set_cover_crew.build",libraries=["math/combopt","math/combopt/io","json"],sources=["examples/math/set_cover_crew.sml"],gate=RuneOnly},
     {build="examples/math/flatzinc_minizinc_cli.build",libraries=["math/cpsat","math/cpsat/io","json"],sources=["examples/math/flatzinc_minizinc_cli.sml"],gate=RuneOnly},
     {build="examples/yaml/inspect_and_convert.build",libraries=["json","pretty","yaml"],sources=["examples/yaml/inspect_and_convert.sml"],gate=RuneOnly},
     {build="examples/yaml/config_updater.build",libraries=["yaml"],sources=["examples/yaml/config_updater.sml"],gate=RuneOnly},
     {build="examples/yaml/stream_filter.build",libraries=["collections","encoding","yaml"],sources=["examples/yaml/stream_filter.sml"],gate=RuneOnly},
     {build="examples/toml/inspect_and_convert.build",libraries=["json","pretty","toml"],sources=["examples/toml/inspect_and_convert.sml"],gate=RuneOnly},
     {build="examples/toml/cargo_updater.build",libraries=["toml"],sources=["examples/toml/cargo_updater.sml"],gate=RuneOnly},
     {build="examples/toml/stream_filter.build",libraries=["toml"],sources=["examples/toml/stream_filter.sml"],gate=RuneOnly},
     {build="examples/markdown/site_frontmatter.build",libraries=["yaml","toml","markdown","markdown/frontmatter"],sources=["examples/markdown/site_frontmatter.sml"],gate=RuneOnly},
     {build="examples/markdown/doc_updater.build",libraries=["markdown"],sources=["examples/markdown/doc_updater.sml"],gate=Ordinary},
     {build="examples/markdown/stream_outline.build",libraries=["markdown"],sources=["examples/markdown/stream_outline.sml"],gate=Ordinary},
     {build="examples/asn1/cert_inspector_and_transcoder.build",libraries=["binary","json","xml","calendar","asn1","asn1/xer","asn1/jer"],sources=["examples/asn1/cert_inspector_and_transcoder.sml"],gate=RuneOnly},
     {build="examples/asn1/pem_bundle_updater.build",libraries=["binary","asn1"],sources=["examples/asn1/pem_bundle_updater.sml"],gate=RuneOnly},
     {build="examples/asn1/telecom_per_oer_schema_updater.build",libraries=["asn1"],sources=["examples/asn1/telecom_per_oer_schema_updater.sml"],gate=RuneOnly},
     {build="examples/ini/inspect_and_convert.build",libraries=["json","pretty","ini"],sources=["examples/ini/inspect_and_convert.sml"],gate=RuneOnly},
     {build="examples/ini/gitconfig_and_desktop_updater.build",libraries=["ini"],sources=["examples/ini/gitconfig_and_desktop_updater.sml"],gate=RuneOnly},
     {build="examples/ini/stream_filter.build",libraries=["ini"],sources=["examples/ini/stream_filter.sml"],gate=RuneOnly},
     {build="examples/sgml/sgml_validate_and_rast.build",libraries=["sgml"],sources=["examples/sgml/sgml_validate_and_rast.sml"],gate=RuneOnly},
     {build="examples/sgml/sgml_to_xml_and_pretty.build",libraries=["xml","sgml"],sources=["examples/sgml/sgml_to_xml_and_pretty.sml"],gate=RuneOnly},
     {build="examples/sgml/sgml_doc_updater.build",libraries=["sgml"],sources=["examples/sgml/sgml_doc_updater.sml"],gate=RuneOnly},
     {build="examples/idna/domain_check_and_convert.build",libraries=["idna","unicode"],sources=["examples/idna/domain_check_and_convert.sml"],gate=RuneOnly},
     {build="examples/idna/iri_host_pipeline.build",libraries=["uri","idna"],sources=["examples/idna/iri_host_pipeline.sml"],gate=RuneOnly},
     {build="examples/relation/tpch_olap_and_sqlite_pushdown.build",libraries=["csv","sqlite","relation"],sources=["examples/relation/tpch_olap_and_sqlite_pushdown.sml"],gate=RuneOnly},
     {build="examples/relation/financial_asof_and_plot.build",libraries=["calendar","math/float","stats/core","color","geom2d","opentype","image","png","svg","svg/draw","font","draw","plot","relation"],sources=["examples/relation/financial_asof_and_plot.sml"],gate=RuneOnly},
     {build="examples/relation/streaming_ivm_and_graph_wcoj.build",libraries=["relation"],sources=["examples/relation/streaming_ivm_and_graph_wcoj.sml"],gate=RuneOnly},
     {build="examples/cube/retail_445_fiscal_holap.build",libraries=["calendar","sqlite","relation","cube"],sources=["examples/cube/retail_445_fiscal_holap.sml"],gate=RuneOnly},
     {build="examples/cube/corporate_pnl_writeback.build",libraries=["calendar","rational","relation","cube"],sources=["examples/cube/corporate_pnl_writeback.sml"],gate=RuneOnly},
     {build="examples/cube/multicube_hru_ivm_and_plot.build",libraries=["calendar","xml","color","geom2d","opentype","image","png","svg","svg/draw","font","draw","plot","relation","cube"],sources=["examples/cube/multicube_hru_ivm_and_plot.sml"],gate=RuneOnly},
     {build="examples/zip/inspect_and_extract.build",libraries=["zip","encoding"],sources=["examples/zip/inspect_and_extract.sml"],gate=RuneOnly},
     {build="examples/zip/stream_and_reproducible.build",libraries=["zip","compress"],sources=["examples/zip/stream_and_reproducible.sml"],gate=RuneOnly},
     {build="examples/zip/surgical_updater.build",libraries=["zip"],sources=["examples/zip/surgical_updater.sml"],gate=RuneOnly},
     {build="examples/arj/inspect_and_extract.build",libraries=["arj","encoding"],sources=["examples/arj/inspect_and_extract.sml"],gate=RuneOnly},
     {build="examples/arj/create_protect_and_repair.build",libraries=["arj","encoding"],sources=["examples/arj/create_protect_and_repair.sml"],gate=RuneOnly},
     {build="examples/arj/surgical_update_and_repack.build",libraries=["io","arj","zip"],sources=["examples/arj/surgical_update_and_repack.sml"],gate=RuneOnly},
     {build="examples/lha/inspect_and_extract.build",libraries=["archive","encoding","unicode","lha"],sources=["examples/lha/inspect_and_extract.sml"],gate=RuneOnly},
     {build="examples/lha/stream_and_classic_methods.build",libraries=["lha"],sources=["examples/lha/stream_and_classic_methods.sml"],gate=RuneOnly},
     {build="examples/lha/surgical_upgrade_and_repack.build",libraries=["archive","encoding","lha","zip","arj"],sources=["examples/lha/surgical_upgrade_and_repack.sml"],gate=RuneOnly},
     {build="examples/7z/inspect_and_extract.build",libraries=["archive","unicode","compress","7z"],sources=["examples/7z/inspect_and_extract.sml"],gate=RuneOnly},
     {build="examples/7z/codecs_filters_and_solid.build",libraries=["compress","7z"],sources=["examples/7z/codecs_filters_and_solid.sml"],gate=RuneOnly},
     {build="examples/7z/surgical_update_and_repack.build",libraries=["binary","archive","compress","7z","zip","arj","lha"],sources=["examples/7z/surgical_update_and_repack.sml"],gate=RuneOnly},
     {build="examples/tar/inspect_and_extract.build",libraries=["archive","calendar","compress","tar"],sources=["examples/tar/inspect_and_extract.sml"],gate=RuneOnly},
     {build="examples/tar/streaming_and_sparse.build",libraries=["compress","calendar","tar"],sources=["examples/tar/streaming_and_sparse.sml"],gate=RuneOnly},
     {build="examples/tar/surgical_update_and_repack.build",libraries=["binary","archive","compress","tar","zip","arj","lha","7z"],sources=["examples/tar/surgical_update_and_repack.sml"],gate=RuneOnly},
     {build="examples/ooxml/inspect_validate_and_sign.build",libraries=["binary","calendar","xml","opc","ooxml","crypto","pki"],sources=["examples/ooxml/inspect_validate_and_sign.sml"],gate=RuneOnly},
     {build="examples/ooxml/docx_report_and_surgical_edit.build",libraries=["binary","calendar","image","png","zip","opc","ooxml"],sources=["examples/ooxml/docx_report_and_surgical_edit.sml"],gate=RuneOnly},
     {build="examples/ooxml/xlsx_stream_and_formula_eval.build",libraries=["formula","zip","opc","ooxml"],sources=["examples/ooxml/xlsx_stream_and_formula_eval.sml"],gate=RuneOnly},
     {build="examples/ooxml/pptx_deck_and_template_merge.build",libraries=["opc","ooxml"],sources=["examples/ooxml/pptx_deck_and_template_merge.sml"],gate=RuneOnly},
     {build="examples/relaxng/validate_stream.build",libraries=["xml","relaxng"],sources=["examples/relaxng/validate_stream.sml"],gate=RuneOnly},
     {build="examples/relaxng/rnc_to_rng_converter.build",libraries=["xml","relaxng"],sources=["examples/relaxng/rnc_to_rng_converter.sml"],gate=RuneOnly},
     {build="examples/relaxng/odf_schema_check.build",libraries=["xml","relaxng"],sources=["examples/relaxng/odf_schema_check.sml"],gate=RuneOnly},
     {build="examples/odf/inspect_validate_and_sign.build",libraries=["binary","calendar","xml","zip","xmldsig","crypto","pki","relaxng","odf/package","odf"],sources=["examples/odf/inspect_validate_and_sign.sml"],gate=RuneOnly},
     {build="examples/odf/odt_report_and_surgical_edit.build",libraries=["binary","calendar","image","png","xml","zip","odf/package","odf"],sources=["examples/odf/odt_report_and_surgical_edit.sml"],gate=RuneOnly},
     {build="examples/odf/ods_stream_and_formula_eval.build",libraries=["formula","xml","zip","odf/package","odf"],sources=["examples/odf/ods_stream_and_formula_eval.sml"],gate=RuneOnly},
     {build="examples/odf/odp_deck_and_flat_xml.build",libraries=["xml","zip","odf/package","odf"],sources=["examples/odf/odp_deck_and_flat_xml.sml"],gate=RuneOnly},
     {build="examples/crypto/aead_and_kdf_vault.build",libraries=["binary","digest","crypto"],sources=["examples/crypto/aead_and_kdf_vault.sml"],gate=RuneOnly},
     {build="examples/crypto/key_exchange_and_signatures.build",libraries=["binary","digest","crypto"],sources=["examples/crypto/key_exchange_and_signatures.sml"],gate=RuneOnly},
     {build="examples/pki/inspect_system_ca_bundle.build",libraries=["binary","calendar","pretty","asn1","crypto","pki"],sources=["examples/pki/inspect_system_ca_bundle.sml"],gate=RuneOnly},
     {build="examples/pki/mini_ca_and_tls_chain.build",libraries=["binary","calendar","pretty","asn1","crypto","pki"],sources=["examples/pki/mini_ca_and_tls_chain.sml"],gate=RuneOnly},
     {build="examples/pki/pkcs12_cms_and_timestamp.build",libraries=["binary","calendar","asn1","crypto","pki"],sources=["examples/pki/pkcs12_cms_and_timestamp.sml"],gate=RuneOnly},
     {build="examples/pki/verify_chain_and_ocsp_staple.build",libraries=["binary","calendar","asn1","crypto","pki"],sources=["examples/pki/verify_chain_and_ocsp_staple.sml"],gate=RuneOnly},
     {build="examples/tls/https_client_server.build",libraries=["binary","calendar","pretty","crypto","pki","net/addr","net","tls"],sources=["examples/tls/https_client_server.sml"],gate=RuneOnly},
     {build="examples/tls/concurrent_mtls_sni_server.build",libraries=["binary","calendar","pretty","crypto","pki","net/addr","net","tls"],sources=["examples/tls/concurrent_mtls_sni_server.sml"],gate=RuneOnly},
     {build="examples/tls/simnet_fault_handshake.build",libraries=["binary","calendar","pretty","crypto","pki","net/addr","net","net/sim","tls"],sources=["examples/tls/simnet_fault_handshake.sml"],gate=RuneOnly},
     {build="examples/tls/quic_tls_handshake.build",libraries=["binary","calendar","pretty","crypto","pki","net/addr","net","tls"],sources=["examples/tls/quic_tls_handshake.sml"],gate=RuneOnly},
     {build="examples/quic/echo.build",libraries=["binary","collections","unicode","digest","calendar","pretty","crypto","pki","net/addr","net","tls","quic"],sources=["examples/quic/echo.sml"],gate=RuneOnly},
     {build="examples/quic/datagram.build",libraries=["binary","collections","unicode","digest","calendar","pretty","crypto","pki","net/addr","net","tls","quic"],sources=["examples/quic/datagram.sml"],gate=RuneOnly},
     {build="examples/http/client.build",libraries=["binary","collections","unicode","encoding","idna","uri","digest","calendar","pretty","json","compress","crypto","pki","net/addr","net","net/sim","tls","quic","http"],sources=["examples/http/client.sml"],gate=RuneOnly},
     {build="examples/http/rest_api.build",libraries=["binary","collections","unicode","encoding","idna","uri","digest","calendar","pretty","json","compress","crypto","pki","net/addr","net","tls","quic","http"],sources=["examples/http/rest_api.sml"],gate=RuneOnly},
     {build="examples/http/static_server.build",libraries=["binary","collections","unicode","encoding","idna","uri","digest","calendar","pretty","json","compress","crypto","pki","net/addr","net","tls","quic","http"],sources=["examples/http/static_server.sml"],gate=RuneOnly},
     {build="examples/http/dual_stack_h3.build",libraries=["binary","collections","unicode","encoding","idna","uri","digest","calendar","pretty","json","compress","crypto","pki","net/addr","net","net/sim","tls","quic","http"],sources=["examples/http/dual_stack_h3.sml"],gate=RuneOnly},
     {build="examples/mathml/parse_validate_and_render.build",libraries=["binary","unicode","xml","relaxng","color","geom2d","css","opentype","image","png","font","draw","svg","svg/draw","pdf","pdf/draw","mathml","mathml/draw"],sources=["examples/mathml/parse_validate_and_render.sml"],gate=RuneOnly},
     {build="examples/mathml/content_cas_and_ctop.build",libraries=["rational","math/realinf","mathml","mathml/eval"],sources=["examples/mathml/content_cas_and_ctop.sml"],gate=RuneOnly},
     {build="examples/mathml/mathml4_intent_speech.build",libraries=["mathml"],sources=["examples/mathml/mathml4_intent_speech.sml"],gate=RuneOnly},
     {build="examples/mathml/office_omml_odf_bridge.build",libraries=["xml","odf","ooxml","mathml"],sources=["examples/mathml/office_omml_odf_bridge.sml"],gate=RuneOnly},
     {build="examples/rdf/parse_convert_and_canon.build",libraries=["rdf"],sources=["examples/rdf/parse_convert_and_canon.sml"],gate=RuneOnly},
     {build="examples/rdf/jsonld_framing_and_rdfa.build",libraries=["json","xml","rdf"],sources=["examples/rdf/jsonld_framing_and_rdfa.sml"],gate=RuneOnly},
     {build="examples/rdf/sparql_shacl_and_owlrl.build",libraries=["rdf"],sources=["examples/rdf/sparql_shacl_and_owlrl.sml"],gate=RuneOnly},
     {build="examples/rdf/http_endpoint_and_sqlite_store.build",libraries=["uri","http","sqlite","rdf","rdf/http","rdf/sqlite"],sources=["examples/rdf/http_endpoint_and_sqlite_store.sml"],gate=RuneOnly},
     {build="examples/rdf/odf_and_pdf_xmp_bridge.build",libraries=["xml","odf/package","odf","pdf","pdf/xmp","rdf"],sources=["examples/rdf/odf_and_pdf_xmp_bridge.sml"],gate=RuneOnly},
     {build="examples/midi/read_inspect_and_update.build",libraries=["binary","rational","midi"],sources=["examples/midi/read_inspect_and_update.sml"],gate=RuneOnly},
     {build="examples/midi/compose_bach_canon.build",libraries=["rational","xml","midi"],sources=["examples/midi/compose_bach_canon.sml"],gate=RuneOnly},
     {build="examples/midi/midi2_ump_and_clip.build",libraries=["json","midi"],sources=["examples/midi/midi2_ump_and_clip.sml"],gate=RuneOnly},
     {build="examples/midi/rtp_midi_simnet.build",libraries=["binary","net/addr","net","net/sim","midi","midi/net"],sources=["examples/midi/rtp_midi_simnet.sml"],gate=RuneOnly},
     {build="examples/midi/piano_roll_svg_png.build",libraries=["binary","color","geom2d","image","png","font","draw","svg","svg/draw","rational","midi"],sources=["examples/midi/piano_roll_svg_png.sml"],gate=RuneOnly},
     {build="examples/audio/wav_inspect_convert.build",libraries=["binary","riff","audio","wav"],sources=["examples/audio/wav_inspect_convert.sml"],gate=RuneOnly},
     {build="examples/audio/synth_and_resample.build",libraries=["binary","riff","audio","wav"],sources=["examples/audio/synth_and_resample.sml"],gate=RuneOnly},
     {build="examples/audio/bwf_metadata_update.build",libraries=["binary","riff","audio","wav"],sources=["examples/audio/bwf_metadata_update.sml"],gate=RuneOnly},
     {build="examples/audio/midi_to_wav_synth.build",libraries=["binary","rational","riff","midi","audio","wav"],sources=["examples/audio/midi_to_wav_synth.sml"],gate=RuneOnly},
     {build="examples/audio/waveform_spectrogram_svg_png.build",libraries=["binary","color","geom2d","image","png","font","draw","svg","svg/draw","audio","wav"],sources=["examples/audio/waveform_spectrogram_svg_png.sml"],gate=RuneOnly},
     {build="examples/flac/wav_flac_roundtrip.build",libraries=["binary","audio","wav","flac"],sources=["examples/flac/wav_flac_roundtrip.sml"],gate=RuneOnly},
     {build="examples/flac/metadata_cover_art_edit.build",libraries=["binary","image","png","ogg","audio","flac"],sources=["examples/flac/metadata_cover_art_edit.sml"],gate=RuneOnly},
     {build="examples/flac/ogg_flac_and_surround.build",libraries=["binary","ogg","audio","flac"],sources=["examples/flac/ogg_flac_and_surround.sml"],gate=RuneOnly},
     {build="examples/flac/stream_and_seek.build",libraries=["binary","audio","flac"],sources=["examples/flac/stream_and_seek.sml"],gate=RuneOnly},
     {build="examples/flac/midi_synth_to_flac.build",libraries=["binary","rational","riff","midi","ogg","audio","flac"],sources=["examples/flac/midi_synth_to_flac.sml"],gate=RuneOnly},
     {build="examples/html/scrape/scrape.build",libraries=["html","css","uri"],sources=["examples/html/scrape/main.sml"],gate=RuneOnly},
     {build="examples/html/sanitize/sanitize.build",libraries=["html"],sources=["examples/html/sanitize/main.sml"],gate=RuneOnly},
     {build="examples/html/transform/transform.build",libraries=["html","uri"],sources=["examples/html/transform/main.sml"],gate=RuneOnly},
     {build="examples/html/validate/validate.build",libraries=["html"],sources=["examples/html/validate/main.sml"],gate=RuneOnly},
     {build="examples/binfmt/inspect_self_binary.build",libraries=["binary","json","binfmt","binfmt/obj"],sources=["examples/binfmt/inspect_self_binary.sml"],gate=RuneOnly},
     {build="examples/binfmt/emit_and_link_elf_object.build",libraries=["binary","binfmt","binfmt/obj"],sources=["examples/binfmt/emit_and_link_elf_object.sml"],gate=RuneOnly},
     {build="examples/binfmt/cross_platform_objects.build",libraries=["binary","binfmt","binfmt/obj"],sources=["examples/binfmt/cross_platform_objects.sml"],gate=RuneOnly},
     {build="examples/binfmt/mini_linker_and_relocator.build",libraries=["binary","binfmt","binfmt/obj"],sources=["examples/binfmt/mini_linker_and_relocator.sml"],gate=RuneOnly},
     {build="examples/binfmt/dwarf_debugger_lookup.build",libraries=["binary","binfmt"],sources=["examples/binfmt/dwarf_debugger_lookup.sml"],gate=RuneOnly},
     {build="examples/graph/network_analytics.build",libraries=["random","graph"],sources=["examples/graph/network_analytics.sml"],gate=RuneOnly},
     {build="examples/graph/flows_planarity_and_exact.build",libraries=["graph","graph/exact"],sources=["examples/graph/flows_planarity_and_exact.sml"],gate=RuneOnly},
     {build="examples/dot/parse_edit_and_render.build",libraries=["color","geom2d","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","graph","graphviz","dot","dot/viz"],sources=["examples/dot/parse_edit_and_render.sml"],gate=RuneOnly},
     {build="examples/graphio/formats_and_tikz_interop.build",libraries=["io","color","geom2d","font","draw","graph","graphviz","graphio","graphio/viz"],sources=["examples/graphio/formats_and_tikz_interop.sml"],gate=RuneOnly},
     {build="examples/graphviz/layout_gallery.build",libraries=["color","geom2d","geom3d","image","png","svg","svg/draw","font","draw","viz","graph","graphviz"],sources=["examples/graphviz/layout_gallery.sml"],gate=RuneOnly},
     {build="examples/graphviz/analytics_dashboard_and_morph.build",libraries=["random","color","geom2d","math/float","stats/core","image","png","svg","svg/draw","font","draw","viz","plot","graph","graphviz"],sources=["examples/graphviz/analytics_dashboard_and_morph.sml"],gate=RuneOnly},
     {build="examples/tensor/control_qz_expm.build",libraries=["rational","tensor"],sources=["examples/tensor/control_qz_expm.sml"],gate=RuneOnly},
     {build="examples/tensor/einsum_tensor_network.build",libraries=["rational","tensor"],sources=["examples/tensor/einsum_tensor_network.sml"],gate=RuneOnly},
     {build="examples/tensor/exact_hnf_snf_lattice.build",libraries=["rational","math/poly","math/linalg","tensor"],sources=["examples/tensor/exact_hnf_snf_lattice.sml"],gate=RuneOnly},
     {build="examples/tensor/safetensors_mlp_inference.build",libraries=["rational","tensor","tensor/io"],sources=["examples/tensor/safetensors_mlp_inference.sml"],gate=RuneOnly},
     {build="examples/tensor/svd_pca_compression.build",libraries=["rational","tensor","tensor/image","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/tensor/svd_pca_compression.sml"],gate=RuneOnly},
     {build="examples/tensor/audio_image_plot_pipeline.build",libraries=["rational","tensor","tensor/audio","audio","math/float","color","geom2d","opentype","image","png","svg","svg/draw","pdf","pdf/draw","font","draw","viz","plot"],sources=["examples/tensor/audio_image_plot_pipeline.sml"],gate=RuneOnly},
     {build="examples/sparse/poisson_amg_vs_chol.build",libraries=["sparse","sparse/plot","plot","draw","svg","svg/draw","font","color","geom2d","image","viz","tensor"],sources=["examples/sparse/poisson_amg_vs_chol.sml"],gate=RuneOnly},
     {build="examples/sparse/circuit_klu_btf_lu.build",libraries=["sparse","tensor"],sources=["examples/sparse/circuit_klu_btf_lu.sml"],gate=RuneOnly},
     {build="examples/sparse/stokes_saddle_ldlt_minres.build",libraries=["sparse","tensor"],sources=["examples/sparse/stokes_saddle_ldlt_minres.sml"],gate=RuneOnly},
     {build="examples/sparse/tomography_qr_lsqr.build",libraries=["sparse","tensor","random"],sources=["examples/sparse/tomography_qr_lsqr.sml"],gate=RuneOnly},
     {build="examples/sparse/laplacian_shift_invert_eigen.build",libraries=["graph","graph/sparse","sparse","sparse/plot","plot","draw","svg","svg/draw","font","color","geom2d","image","viz","tensor"],sources=["examples/sparse/laplacian_shift_invert_eigen.sml"],gate=RuneOnly},
     {build="examples/sparse/schrodinger_expmv.build",libraries=["sparse","tensor"],sources=["examples/sparse/schrodinger_expmv.sml"],gate=RuneOnly},
     {build="examples/sparse/tensor_csf_mttkrp_cp.build",libraries=["sparse","tensor","random"],sources=["examples/sparse/tensor_csf_mttkrp_cp.sml"],gate=RuneOnly},
     {build="examples/sparse/exact_wiedemann_dixon.build",libraries=["sparse","sparse/io","rational","tensor","random"],sources=["examples/sparse/exact_wiedemann_dixon.sml"],gate=RuneOnly},
     {build="examples/fft/audio_stft_cqt_mfcc.build",libraries=["binary","random","math/float","tensor","audio","fft","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/audio_stft_cqt_mfcc.sml"],gate=RuneOnly},
     {build="examples/fft/welch_multitaper_lombscargle.build",libraries=["random","math/float","tensor","fft","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/welch_multitaper_lombscargle.sml"],gate=RuneOnly},
     {build="examples/fft/image_fft_wiener_deconv.build",libraries=["random","math/float","tensor","image","png","fft","color","geom2d","font","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/image_fft_wiener_deconv.sml"],gate=RuneOnly},
     {build="examples/fft/nufft_mri_recon.build",libraries=["math/float","tensor","fft","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/nufft_mri_recon.sml"],gate=RuneOnly},
     {build="examples/fft/ntt_exact_poly_mul.build",libraries=["random","math/poly"],sources=["examples/fft/ntt_exact_poly_mul.sml"],gate=RuneOnly},
     {build="examples/fft/wavelet_denoise_scalogram.build",libraries=["random","math/float","tensor","fft","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/wavelet_denoise_scalogram.sml"],gate=RuneOnly},
     {build="examples/fft/autograd_fourier_filter.build",libraries=["random","math/float","tensor","autograd","fft","fft/autograd"],sources=["examples/fft/autograd_fourier_filter.sml"],gate=RuneOnly},
     {build="examples/fft/window_response_and_healpix.build",libraries=["random","math/float","tensor","pretty","fft","astro","astro/healpix","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","fft/plot"],sources=["examples/fft/window_response_and_healpix.sml"],gate=RuneOnly},
     {build="examples/astro/fits_wcs_and_surgical_edit.build",libraries=["io","astro","astro/io","astro/plot","png"],sources=["examples/astro/fits_wcs_and_surgical_edit.sml"],gate=RuneOnly},
     {build="examples/astro/ephemeris_and_eclipse_almanac.build",libraries=["calendar","astro","astro/ephem","astro/plot","color","font","draw","svg","svg/draw","pdf","pdf/draw","viz","plot"],sources=["examples/astro/ephemeris_and_eclipse_almanac.sml"],gate=RuneOnly},
     {build="examples/astro/healpix_cmb_and_moc_survey.build",libraries=["random","astro","astro/io","astro/healpix","astro/plot","color","font","draw","svg","svg/draw","image","png","viz","plot"],sources=["examples/astro/healpix_cmb_and_moc_survey.sml"],gate=RuneOnly},
     {build="examples/astro/photometry_and_blind_plate_solve.build",libraries=["random","astro","astro/io","astro/plot","astro/relation","relation","color","font","draw","svg","svg/draw","image","png","viz","plot"],sources=["examples/astro/photometry_and_blind_plate_solve.sml"],gate=RuneOnly},
     {build="examples/astro/cosmology_and_spectroscopy.build",libraries=["astro","astro/ephem","astro/plot","color","font","draw","svg","svg/draw","pdf","pdf/draw","viz","plot"],sources=["examples/astro/cosmology_and_spectroscopy.sml"],gate=RuneOnly},
     {build="examples/astro/streaming_catalog_crossmatch.build",libraries=["io","astro","astro/io","astro/relation","relation"],sources=["examples/astro/streaming_catalog_crossmatch.sml"],gate=RuneOnly},
     {build="examples/bio/hts_sam_bam_cram_pipeline.build",libraries=["io","pretty","bio","bio/io"],sources=["examples/bio/hts_sam_bam_cram_pipeline.sml"],gate=RuneOnly},
     {build="examples/bio/genome_intervals_and_bigwig.build",libraries=["io","color","font","draw","svg","svg/draw","bio","bio/io","bio/plot"],sources=["examples/bio/genome_intervals_and_bigwig.sml"],gate=RuneOnly},
     {build="examples/bio/pangenome_gfa_and_debruijn.build",libraries=["graph","bio","bio/io","bio/graph"],sources=["examples/bio/pangenome_gfa_and_debruijn.sml"],gate=RuneOnly},
     {build="examples/bio/popgen_gwas_relational.build",libraries=["io","relation","font","draw","svg","svg/draw","plot","bio","bio/io","bio/relation","bio/plot"],sources=["examples/bio/popgen_gwas_relational.sml"],gate=RuneOnly},
     {build="examples/bio/phylo_msa_ml_and_viz.build",libraries=["pretty","color","font","svg","svg/draw","bio","bio/io","bio/plot"],sources=["examples/bio/phylo_msa_ml_and_viz.sml"],gate=RuneOnly},
     {build="examples/bio/motif_fmindex_dotplot.build",libraries=["font","svg","svg/draw","plot","bio","bio/plot"],sources=["examples/bio/motif_fmindex_dotplot.sml"],gate=RuneOnly},
     {build="examples/chem/smiles_smarts_and_fingerprints.build",libraries=["binary","io","chem","chem/io"],sources=["examples/chem/smiles_smarts_and_fingerprints.sml"],gate=RuneOnly},
     {build="examples/chem/reactions_standardize_and_stoichiometry.build",libraries=["rational","chem","chem/io"],sources=["examples/chem/reactions_standardize_and_stoichiometry.sml"],gate=RuneOnly},
     {build="examples/chem/conformer_etkdg_uff_mmff94.build",libraries=["color","geom2d","geom3d","image","png","font","draw","svg","chem","chem/io","chem/draw"],sources=["examples/chem/conformer_etkdg_uff_mmff94.sml"],gate=RuneOnly},
     {build="examples/chem/protein_pdb_mmcif_and_ramachandran.build",libraries=["color","geom2d","geom3d","image","png","font","draw","svg","svg/draw","plot","chem","chem/io","chem/draw"],sources=["examples/chem/protein_pdb_mmcif_and_ramachandran.sml"],gate=RuneOnly},
     {build="examples/chem/crystal_cif_niggli_and_xrd.build",libraries=["color","geom2d","geom3d","image","png","font","draw","svg","svg/draw","plot","chem","chem/io","chem/draw"],sources=["examples/chem/crystal_cif_niggli_and_xrd.sml"],gate=RuneOnly},
     {build="examples/chem/quantum_cube_molden_and_huckel.build",libraries=["color","geom2d","geom3d","image","png","font","draw","svg","chem","chem/io","chem/draw"],sources=["examples/chem/quantum_cube_molden_and_huckel.sml"],gate=RuneOnly},
     {build="examples/concurrent/crawl.build",libraries=["concurrent/channel","concurrent/scope","concurrent/task"],sources=["examples/concurrent/crawl.sml"],gate=RuneOnly},
     {build="examples/concurrent/dinner.build",libraries=["concurrent/actor","concurrent/scope","concurrent/stm","concurrent/task"],sources=["examples/concurrent/dinner.sml"],gate=RuneOnly},
     {build="examples/concurrent/echo.build",libraries=["concurrent/scope"],sources=["examples/concurrent/echo_server.sml","examples/concurrent/echo.sml"],gate=RuneOnly},
     {build="examples/concurrent/web.build",libraries=["concurrent/scope","http","net","net/addr"],sources=["examples/concurrent/web_server.sml","examples/concurrent/web.sml"],gate=RuneOnly},
     {build="examples/concurrent/soonest.build",libraries=["concurrent/channel","concurrent/scope","concurrent/task"],sources=["examples/concurrent/soonest.sml"],gate=RuneOnly},
     {build="examples/concurrent/ring.build",libraries=["concurrent/actor","concurrent/channel"],sources=["examples/concurrent/ring.sml"],gate=RuneOnly},
     {build="examples/gis/geometry_s2_and_proj.build",libraries=["gis"],sources=["examples/gis/geometry_s2_and_proj.sml"],gate=RuneOnly},
     {build="examples/gis/dggs_h3_s2_and_index.build",libraries=["gis"],sources=["examples/gis/dggs_h3_s2_and_index.sml"],gate=RuneOnly},
     {build="examples/gis/formats_etl_and_geopackage.build",libraries=["binary","json","sqlite","gis","gis/io","gis/sqlite"],sources=["examples/gis/formats_etl_and_geopackage.sml"],gate=RuneOnly},
     {build="examples/gis/cog_dem_terrain_and_hydrology.build",libraries=["gis","gis/raster","tiff","image"],sources=["examples/gis/cog_dem_terrain_and_hydrology.sml"],gate=RuneOnly},
     {build="examples/gis/cartography_dashboard_and_globe.build",libraries=["color","font","image","png","svg","svg/draw","draw","viz","plot","graph","graphviz","gis","gis/raster","gis/viz"],sources=["examples/gis/cartography_dashboard_and_globe.sml"],gate=RuneOnly},
     {build="examples/gis/geoip_mmdb_build_and_lookup.build",libraries=["net/addr","gis","gis/geoip"],sources=["examples/gis/geoip_mmdb_build_and_lookup.sml"],gate=RuneOnly},
     {build="examples/gis/osm_routing_isochrone_and_mapmatch.build",libraries=["color","font","image","png","svg","svg/draw","draw","viz","gis","gis/io","gis/network","gis/network/io","gis/viz"],sources=["examples/gis/osm_routing_isochrone_and_mapmatch.sml"],gate=RuneOnly},
     {build="examples/nn/autograd_pinn_hessian.build",libraries=["random","tensor","autograd","nn"],sources=["examples/nn/autograd_pinn_hessian.sml"],gate=RuneOnly},
     {build="examples/nn/cnn_onnx_roundtrip.build",libraries=["random","tensor","autograd","nn","nn/onnx"],sources=["examples/nn/cnn_onnx_roundtrip.sml"],gate=RuneOnly},
     {build="examples/nn/ctc_sequence_rnn.build",libraries=["random","tensor","autograd","nn"],sources=["examples/nn/ctc_sequence_rnn.sml"],gate=RuneOnly},
     {build="examples/nn/llm_gguf_safetensors.build",libraries=["random","json","tensor","tensor/io","nn","nn/llm"],sources=["examples/nn/llm_gguf_safetensors.sml"],gate=RuneOnly},
     {build="examples/nn/quantization_ptq_qat.build",libraries=["random","tensor","autograd","nn","nn/llm"],sources=["examples/nn/quantization_ptq_qat.sml"],gate=RuneOnly},
     {build="examples/nn/transformer_lora_muon.build",libraries=["random","json","tensor","autograd","nn","nn/llm"],sources=["examples/nn/transformer_lora_muon.sml"],gate=RuneOnly},
     {build="examples/ml/iris_pipeline_cv.build",libraries=["random","pretty","tensor","math/float","stats/core","ml"],sources=["examples/ml/iris_pipeline_cv.sml"],gate=RuneOnly},
     {build="examples/ml/gbdt_tabular_treeshap.build",libraries=["random","json","xml","tensor","tensor/io","math/float","stats/core","relation","color","geom2d","font","image","draw","svg","svg/draw","viz","plot","ml","ml/io","ml/relation","ml/plot"],sources=["examples/ml/gbdt_tabular_treeshap.sml"],gate=RuneOnly},
     {build="examples/ml/svm_libsvm_sparse.build",libraries=["collections","io","json","xml","tensor","tensor/io","sparse","math/float","stats/core","ml","ml/io"],sources=["examples/ml/svm_libsvm_sparse.sml"],gate=RuneOnly},
     {build="examples/ml/gp_bayes_hpo.build",libraries=["random","tensor","math/float","stats/core","ml"],sources=["examples/ml/gp_bayes_hpo.sml"],gate=RuneOnly},
     {build="examples/ml/clustering_hdbscan_dendrogram.build",libraries=["random","tensor","math/float","stats/core","ml","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","ml/plot"],sources=["examples/ml/clustering_hdbscan_dendrogram.sml"],gate=RuneOnly},
     {build="examples/ml/manifold_tsne_umap_pca.build",libraries=["random","tensor","math/float","stats/core","ml","color","geom2d","font","image","png","draw","svg","svg/draw","viz","plot","ml/plot"],sources=["examples/ml/manifold_tsne_umap_pca.sml"],gate=RuneOnly},
     {build="examples/ml/conformal_prediction_intervals.build",libraries=["random","tensor","math/float","stats/core","ml"],sources=["examples/ml/conformal_prediction_intervals.sml"],gate=RuneOnly},
     {build="examples/ml/anomaly_detection_pmml.build",libraries=["random","io","json","xml","tensor","tensor/io","math/float","stats/core","ml","ml/io"],sources=["examples/ml/anomaly_detection_pmml.sml"],gate=RuneOnly},
     {build="examples/stats/hypothesis_power_and_bca.build",libraries=["random","stats/core","stats"],sources=["examples/stats/hypothesis_power_and_bca.sml"],gate=RuneOnly},
     {build="examples/stats/glm_gam_stargazer_report.build",libraries=["random","tensor","relation","font","svg","svg/draw","viz","plot","stats","stats/relation","stats/plot"],sources=["examples/stats/glm_gam_stargazer_report.sml"],gate=RuneOnly},
     {build="examples/stats/mixed_effects_lme4_panel.build",libraries=["random","tensor","font","svg","svg/draw","plot","stats/core","stats","stats/plot"],sources=["examples/stats/mixed_effects_lme4_panel.sml"],gate=RuneOnly},
     {build="examples/stats/causal_did_rdd_synth.build",libraries=["random","tensor","font","svg","svg/draw","viz","plot","stats","stats/plot"],sources=["examples/stats/causal_did_rdd_synth.sml"],gate=RuneOnly},
     {build="examples/stats/survival_cox_competing_risks.build",libraries=["random","tensor","font","image","png","svg","svg/draw","viz","plot","stats","stats/plot"],sources=["examples/stats/survival_cox_competing_risks.sml"],gate=RuneOnly},
     {build="examples/stats/timeseries_sarimax_var_garch.build",libraries=["random","tensor","font","svg","svg/draw","viz","plot","stats","stats/plot"],sources=["examples/stats/timeseries_sarimax_var_garch.sml"],gate=RuneOnly},
     {build="examples/stats/bayesian_eight_schools_nuts.build",libraries=["random","tensor","autograd","font","svg","svg/draw","viz","plot","stats/core","stats","stats/io","stats/plot"],sources=["examples/stats/bayesian_eight_schools_nuts.sml"],gate=RuneOnly},
     {build="examples/stats/copula_and_bayesian_glm_rel.build",libraries=["random","tensor","relation","font","svg","svg/draw","viz","plot","stats/core","stats","stats/relation","stats/io","stats/plot"],sources=["examples/stats/copula_and_bayesian_glm_rel.sml"],gate=RuneOnly},
     {build="examples/nlp/llm_tokenizers.build",libraries=["binary","nlp","nlp/tokenizers"],sources=["examples/nlp/llm_tokenizers.sml"],gate=RuneOnly},
     {build="examples/nlp/multilingual_stem_lang_spell.build",libraries=["nlp","nlp/morph"],sources=["examples/nlp/multilingual_stem_lang_spell.sml"],gate=RuneOnly},
     {build="examples/nlp/spacy_pipeline_conllu.build",libraries=["relation","nlp","nlp/morph","nlp/relation"],sources=["examples/nlp/spacy_pipeline_conllu.sml"],gate=RuneOnly},
     {build="examples/nlp/text_mining_summarizer.build",libraries=["nlp"],sources=["examples/nlp/text_mining_summarizer.sml"],gate=RuneOnly},
     {build="examples/nlp/speech_tts_ssml_wav.build",libraries=["audio","wav","nlp/speech"],sources=["examples/nlp/speech_tts_ssml_wav.sml"],gate=RuneOnly},
     {build="examples/nlp/speech_features_asr_whisper.build",libraries=["binary","audio","tensor","nlp/speech","nn/whisper"],sources=["examples/nlp/speech_features_asr_whisper.sml"],gate=RuneOnly},
     {build="examples/nlp/nlp_viz_gallery.build",libraries=["font","image","png","svg","svg/draw","viz","audio","nlp","nlp/tokenizers","nlp/speech","nlp/draw"],sources=["examples/nlp/nlp_viz_gallery.sml"],gate=RuneOnly},
     {build="examples/mesh/csg_bracket_and_3mf_export.build",libraries=["geom2d","geom3d","mesh","mesh/csg","mesh/io","mesh/draw","color","font","draw","svg","svg/draw","viz"],sources=["examples/mesh/csg_bracket_and_3mf_export.sml"],gate=RuneOnly},
     {build="examples/mesh/geometry_processing_pipeline.build",libraries=["geom3d","mesh","mesh/geom","mesh/io","mesh/draw","color","font","draw","svg","svg/draw","pdf","pdf/draw","viz"],sources=["examples/mesh/geometry_processing_pipeline.sml"],gate=RuneOnly},
     {build="examples/mesh/gltf_pbr_draco_and_render.build",libraries=["geom3d","mesh","mesh/io","mesh/draw","color","image","png"],sources=["examples/mesh/gltf_pbr_draco_and_render.sml"],gate=RuneOnly},
     {build="examples/mesh/implicit_dual_contouring_and_raytrace.build",libraries=["random","geom3d","mesh","mesh/draw","color","image","png"],sources=["examples/mesh/implicit_dual_contouring_and_raytrace.sml"],gate=RuneOnly},
     {build="examples/mesh/pointcloud_poisson_icp_and_delaunay.build",libraries=["random","geom3d","mesh","mesh/geom","mesh/io","mesh/draw","color","image","png"],sources=["examples/mesh/pointcloud_poisson_icp_and_delaunay.sml"],gate=RuneOnly},
     {build="examples/mesh/streaming_stl_ply_and_gjk_collision.build",libraries=["io","geom3d","mesh","mesh/io"],sources=["examples/mesh/streaming_stl_ply_and_gjk_collision.sml"],gate=RuneOnly},
     {build="examples/units/rocket_kinematics_static_vs_dynamic.build",libraries=["units"],sources=["examples/units/rocket_kinematics_static_vs_dynamic.sml"],gate=RuneOnly},
     {build="examples/units/buckingham_pi_fluid_mechanics.build",libraries=["units","rational"],sources=["examples/units/buckingham_pi_fluid_mechanics.sml"],gate=RuneOnly},
     {build="examples/units/ucum_clinical_and_udunits_climate.build",libraries=["units","calendar","pretty","units/relation","relation"],sources=["examples/units/ucum_clinical_and_udunits_climate.sml"],gate=RuneOnly},
     {build="examples/units/codata_gum_metrology_lab.build",libraries=["units","units/realinf","math/realinf","rational"],sources=["examples/units/codata_gum_metrology_lab.sml"],gate=RuneOnly},
     {build="examples/units/differentiable_physics_tensor_ad.build",libraries=["units","units/tensor","tensor","autograd","math/float"],sources=["examples/units/differentiable_physics_tensor_ad.sml"],gate=RuneOnly},
     {build="examples/units/spectroscopy_and_cgs_gaussian.build",libraries=["units","units/plot","plot","viz","draw","font","color","geom2d","svg","svg/draw"],sources=["examples/units/spectroscopy_and_cgs_gaussian.sml"],gate=RuneOnly}]
  fun need(ok,message)=if ok then () else raise Fail("example inventory: " ^ message)
  fun member value values=List.exists(fn other=>other=value)values
  fun paths suffix=
    let fun files directory=List.map(fn path=>directory ^ "/" ^ OS.Path.file path)
          (glob(fromRoot directory,suffix))
        val htmlDirs = List.map (fn d => "examples/html/" ^ d)
          (List.filter (fn d => isDir(fromRoot("examples/html/" ^ d))) (sort (entries (fromRoot "examples/html"))))
          handle OS.SysErr _ => []
        val oneDeep = List.map (fn d => "examples/" ^ d)
          (List.filter (fn d => isDir(fromRoot("examples/" ^ d))) (sort (entries (fromRoot "examples"))))
    in files "examples" @ List.concat (List.map files (oneDeep @ htmlDirs)) end
  fun find build=List.find(fn p:project=> #build p=build)projects
  fun name path=OS.Path.concat(OS.Path.dir path,OS.Path.base(OS.Path.file path))
  fun arguments(p:project)=List.concat(List.map(fn library=>["--library",library])(#libraries p)) @ ["--build",#build p]
  fun inventory {sources,builds}=
    let val known=List.map #build projects
        val directories=List.map OS.Path.dir builds
        val fragments=List.concat(List.map #sources projects)
        val ()=List.app(fn build=>need(member build known,"unclassified build entrypoint " ^ build))builds
        val ()=List.app(fn p:project=>
          (need(member (#build p) builds,"missing build entrypoint " ^ #build p);
           List.app(fn source=>need(member source sources,"missing project source " ^ source)) (#sources p)))projects
        val ()=List.app(fn source=>if member(OS.Path.dir source)directories then
          need(member source fragments,"unclassified project fragment " ^ source) else ())sources
        val standalone=List.filter(fn source=>not(member(OS.Path.dir source)directories))sources
        val ordinary=List.map #build(List.filter(fn p:project=> #gate p=Ordinary)projects)
    in {standalone=standalone,ordinary=ordinary,fragments=fragments} end
  fun current()=inventory{sources=paths ".sml",builds=paths ".build"}
  fun programs()=let val {standalone,ordinary,...}=current() in standalone @ ordinary end
  fun audit()=
    let val input={sources=paths ".sml",builds=paths ".build"}
        val {standalone,ordinary,fragments}=inventory input
        fun refused message action=need((action();false)handle Fail _=>true,message)
        val ()=refused "accepted an unclassified fragment"(fn()=>ignore(inventory
          {sources="examples/win32/unclassified.sml":: #sources input,builds= #builds input}))
        val ()=refused "accepted an unclassified project"(fn()=>ignore(inventory
          {sources= #sources input,builds="examples/win32/unclassified.build":: #builds input}))
        val ()=refused "accepted a missing project member"(fn()=>ignore(inventory
          {sources=List.filter(fn path=>path<>"examples/win32/app.sml")(#sources input),builds= #builds input}))
        val ()=need(member "examples/hello.sml" standalone andalso not(member "examples/sdl/hello.sml" standalone),
          "root and SDL hello classification differs")
        val ()=need(member "examples/win32/mock.build" ordinary andalso
          List.all(fn path=>not(member path standalone))fragments,"project fragments are claimed standalone")
        val expected=programs()
        val originalDirectory=OS.FileSys.getDir()
        val reservation=OS.FileSys.tmpName()
        val isolated=fromRoot("tests/out/example-inventory-cwd/" ^ OS.Path.file reservation)
        val ()=mkdirs isolated
        fun cleanup()=(OS.FileSys.chDir originalDirectory;rmTree isolated;OS.FileSys.remove reservation)
        val ()=((OS.FileSys.chDir isolated;
          need(programs()=expected andalso List.all(not o OS.Path.isAbsolute)(programs()),
            "isolated working directory changed logical example paths");cleanup())handle error=>(cleanup();raise error))
        fun description(p:project)= #build p ^ " -> " ^ (case #gate p of Ordinary=>"check-cross/check-positions"
          | Sdl=>"test-sdl-hosts" | NativeWin32=>"test-win32-hosts" | RuneOnly=>"test-lib/examples")
        val ()=List.app(fn project=>say("CLASSIFY " ^ description project ^ "\n"))projects
    in say("PASS example projects: " ^ Int.toString(length standalone) ^ " standalone, " ^
       Int.toString(length ordinary) ^ " ordinary project; fragments and generated-provider gates explicit\n") end
  val requiredHosts=["mlton","smlnj-legacy","smlnj32","smlnj-dev","polyml","mlkit"]
  val hosts=requiredHosts @ ["boot"]
  (* EXECUTE must require successful compilation; equality never accepts two
     missing files or artifacts left over from a preceding run. *)
  fun agreement execute directory (project:project) extra=
    let val base=directory ^ "/" ^ name(#build project)
        val label=OS.Path.file directory ^ "-" ^ String.translate(fn #"/"=>"_" | c=>str c)(name(#build project))
        val ()=mkdirs(OS.Path.dir base)
        fun code host=base ^ "." ^ host ^ ".rbc"
        val ()=List.app(fn host=>
          let val file=code host val ()=rmTree file
              val _=execute(label ^ "-" ^ host)
                (["bin/rune-" ^ host] @ arguments project @ extra @ ["-o",file])
          in need(exists file andalso OS.FileSys.fileSize file>0,"compiler omitted " ^ file) end)hosts
        val reference=code "mlton"
        val ()=List.app(fn host=>need(same(reference,code host),#build project ^ " bytecode differs on " ^ host))hosts
    in say("PASS example host bytecode: " ^ #build project ^ " (all seven compilers)\n") end
end
