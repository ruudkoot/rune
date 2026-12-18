(* Example: Composable HttpRouter JSON REST API with Bearer auth, CORS, and security headers. *)
structure HttpRestApiExample =
struct
  fun main () =
    let
      val api =
        HttpRouter.use (HttpRouter.bearerAuth (fn tok => tok = "demo-token"))
          (HttpRouter.get ("/items/:id", fn ctx =>
             HttpTypes.jsonResponse (HttpTypes.statusOk,
               Json.Object [("id", Json.String (Option.getOpt (HttpRouter.param (ctx, "id"), "")))])) HttpRouter.empty)
      val app =
        HttpRouter.use (HttpRouter.securityHeaders ())
          (HttpRouter.use (HttpRouter.cors {allowOrigin = "*", allowMethods = ["GET", "POST"], allowHeaders = ["Authorization"]})
            (HttpRouter.group ("/v1", api) HttpRouter.empty))
      val handler = HttpRouter.toHandler app
      val req = HttpTypes.makeRequest {
        method = HttpTypes.Get, url = "http://api.local/v1/items/42",
        headers = HttpTypes.headersFromList [("Authorization", HttpBody.bearerAuthHeader "demo-token")],
        body = HttpTypes.Empty
      }
      val resp = handler req
    in
      print ("status=" ^ Int.toString (#status resp) ^ " body=" ^ HttpTypes.readBodyText {maxBytes = 1024} (#body resp) ^ "\n")
    end
end
val () = HttpRestApiExample.main ()
