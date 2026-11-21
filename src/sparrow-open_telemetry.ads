with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Open_Telemetry is

  DEFAULT_ENDPOINT : constant Str := "http://localhost:4318/v1/traces";

  procedure Start (Service      : Str;
                   Endpoint     : Str        := DEFAULT_ENDPOINT;
                   Sample_Ratio : Long_Float := 1.0;
                   Headers      : Str        := "";
                   Queue_Limit  : Positive   := 4096;
                   Batch_Size   : Positive   := 512);

  procedure Start_From_Environment (Default_Service : Str; Started : in out Boolean);
  procedure Flush;
  procedure Stop;
  function  Is_Running return Boolean;

end;
