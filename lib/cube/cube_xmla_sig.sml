(* Demand-loaded pure-value XMLA 1.1 (`Discover` `MDSCHEMA_*` / `Execute`
   SOAP / `MDDataSet` multi-axis `CellSet` XML / `RowSet` tabular XML) codec
   and request-response dispatcher over `lib/xml` with zero socket or network
   dependencies.

   Area: Databases *)
signature CUBE_XMLA =
sig
  (* ---- Types & Exceptions ---- *)

  (* XMLA 1.1 `Discover` schema rowset request types. *)
  datatype discover_type =
      MdSchemaCubes          (* `MDSCHEMA_CUBES`: cube metadata and last-processed timestamps. *)
    | MdSchemaDimensions     (* `MDSCHEMA_DIMENSIONS`: dimension metadata per cube. *)
    | MdSchemaHierarchies    (* `MDSCHEMA_HIERARCHIES`: hierarchy metadata and default members. *)
    | MdSchemaLevels         (* `MDSCHEMA_LEVELS`: level depths, cardinalities, and time roles. *)
    | MdSchemaMembers        (* `MDSCHEMA_MEMBERS`: members filtered by cube/dimension/hierarchy/level/MUN. *)
    | MdSchemaMeasures       (* `MDSCHEMA_MEASURES`: base and calculated measures with `FORMAT_STRING`. *)
    | MdSchemaProperties     (* `MDSCHEMA_PROPERTIES`: custom member and cell properties. *)
    | DbSchemaCatalogs       (* `DBSCHEMA_CATALOGS`: catalog listing. *)
    | DiscoverDatasources    (* `DISCOVER_DATASOURCES`: provider metadata. *)
    | DiscoverLiterals       (* `DISCOVER_LITERALS`: MDX lexical literal rules. *)
    | DiscoverKeywords       (* `DISCOVER_KEYWORDS`: reserved MDX keywords. *)

  (* Decoded XMLA 1.1 request envelope (`Discover` or `Execute`). *)
  datatype xmla_request =
      DiscoverReq of {
        reqType : discover_type,
        restrictions : (string * string) list,
        properties : (string * string) list
      }
    | ExecuteReq of {
        statement : string,
        properties : (string * string) list
      }

  (* Pure XMLA 1.1 response payload (`RowSet`, `MDDataSet`, empty, or SOAP Fault). *)
  datatype xmla_response =
      RowSetResp of Rel.t
    | MdDataSetResp of CellSet.t
    | EmptyResp
    | FaultResp of {faultCode : string, faultString : string}

  (* Raised on malformed SOAP/XMLA envelopes or exceeded XML DoS limits. *)
  exception XmlaError of string

  (* ---- SOAP Request Parsing, Dispatch & Serialization ---- *)

  (* `parseSoapRequest xml` parses a SOAP 1.1 XMLA `Discover` or `Execute` envelope under `CubeVal.defaultLimits`.

     Raises: `XmlaError` on invalid SOAP/XMLA syntax or exceeded depth/size limits. *)
  val parseSoapRequest : string -> xmla_request

  (* `parseSoapRequestWith limits xml` parses a SOAP XMLA envelope enforcing `limits`. *)
  val parseSoapRequestWith : CubeVal.limits -> string -> xmla_request

  (* `dispatch (cat, roleOpt) req` evaluates an XMLA `Discover` or `Execute` request purely against catalog `cat` under optional security role `roleOpt`. *)
  val dispatch : Cube.catalog * CubeSecurity.role option -> xmla_request -> xmla_response

  (* `encodeSoapResponse resp` renders `resp` as a SOAP 1.1 XMLA `<Envelope>` `Xml.document`. *)
  val encodeSoapResponse : xmla_response -> Xml.document

  (* `encodeSoapResponseString resp` serializes `resp` as a UTF-8 SOAP 1.1 XMLA string. *)
  val encodeSoapResponseString : xmla_response -> string

  (* `dispatchSoap (cat, roleOpt) xmlReq` performs end-to-end pure SOAP XMLA string-in / string-out dispatch (catching execution errors as structured SOAP Faults). *)
  val dispatchSoap : Cube.catalog * CubeSecurity.role option -> string -> string

  (* ---- Direct `MDDataSet` & `RowSet` XML Codecs ---- *)

  (* `cellSetToMdDataSet cs` encodes `CellSet.t` `cs` as an XMLA `MDDataSet` `<root>` `Xml.document`. *)
  val cellSetToMdDataSet : CellSet.t -> Xml.document

  (* `mdDataSetToCellSet doc` parses an XMLA `MDDataSet` `Xml.document` back into a `CellSet.t`. *)
  val mdDataSetToCellSet : Xml.document -> CellSet.t

  (* `relToRowSet r` encodes `Rel.t` `r` as an XMLA `RowSet` `<root>` `Xml.document`. *)
  val relToRowSet : Rel.t -> Xml.document

  (* `rowSetToRel doc` decodes an XMLA `RowSet` `Xml.document` into a `Rel.t`. *)
  val rowSetToRel : Xml.document -> Rel.t
end
