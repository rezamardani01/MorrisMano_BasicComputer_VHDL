library ieee;
use ieee.std_logic_1164.all;
use work.mano_pkg.all;

-- One multiplexer owns the RAM write-data bus.
entity common_bus is
    port (source : in write_source_t;
          ac, incremented : in word_t;
          pc : in address_t;
          data_out : out word_t);
end entity;

architecture rtl of common_bus is
begin
    with source select data_out <=
        ac                        when from_ac,
        x"0" & std_logic_vector(pc) when from_pc,
        incremented               when from_increment;
end architecture;
