with Example_Tls;
with Issuer_Routes;
with Sparrow;              use Sparrow;
with Sparrow.Http;         use Sparrow.Http;

------------------
-- Token_Issuer --
------------------

procedure Token_Issuer is
   Routes : Router (Capacity => 2);
   begin
      Issuer_Routes.Start;
      Add (Routes, Get,  "/.well-known/jwks.json", Issuer_Routes.Key_Set'Access, On_Reactor);
      Add (Routes, Post, "/token",                 Issuer_Routes.Token'Access);
      Sparrow.Http.Run (Sparrow.Http.From_Environment, Routes, Security => Example_Tls.Security);
   end;
