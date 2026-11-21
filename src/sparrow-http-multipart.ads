with Ada.Containers.Indefinite_Vectors;
with Sparrow.Http.Requests;
with Sparrow.Strings; use Sparrow.Strings;

package Sparrow.Http.Multipart is

  Name_Error : exception;

  type Form is private;

  procedure Parse        (Request : Requests.Request; Into : in out Form; Valid : in out Boolean);
  procedure Save         (This : Form; Name : Str; Path : Str);
  procedure Discard      (This : Form);
  function  Part_Count   (This : Form)                                         return Natural;
  function  Name         (This : Form; Index : Positive)                       return Str;
  function  File_Name    (This : Form; Index : Positive)                       return Str;
  function  Content_Type (This : Form; Index : Positive)                       return Str;
  function  Content      (This : Form; Index : Positive)                       return Str;
  function  Saved_Path   (This : Form; Index : Positive)                       return Str;
  function  Saved_Size   (This : Form; Index : Positive)                       return Long;
  function  Find         (This : Form; Name : Str)                             return Natural;
  function  Has_File     (This : Form; Name : Str)                             return Boolean;
  function  Field        (This : Form; Name : Str; Default : Str_UTF8 := "")   return Str_UTF8;
  function  Boundary_Of  (Content_Type : Str)                                  return Str;

  procedure Save_Stream (Request          : Requests.Request;
                         Directory        : Str;
                         Into             : in out Form;
                         Valid            : in out Boolean;
                         Max_Field_Length : Positive := 65_536;
                         Max_Parts        : Positive := 100);

private

  type Part (Name_Length, File_Length, Type_Length, Content_Length, Path_Length : Natural) is record
      Name         : Str (1..Name_Length);
      File_Name    : Str (1..File_Length);
      Content_Type : Str (1..Type_Length);
      Content      : Str (1..Content_Length);
      Path         : Str (1..Path_Length);
      Size         : Long := 0;
    end record;

  package Part_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Part);

  type Form is record
      Parts : Part_Vectors.Vector;
    end record;

end;
