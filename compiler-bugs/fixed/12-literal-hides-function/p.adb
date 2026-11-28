package body P is
   function Text (A, B : Integer) return String is (Integer'Image (A + B));
end;
