package body P is
  package body Counted is
    function Count return Natural is (Items'Length);
  end Counted;
end P;
