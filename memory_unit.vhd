library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mano_pkg.all;

entity memory_unit is
    generic (image : memory_t := demo_image);
    port (clk, we : in std_logic;
          address_i : in address_t;
          data_in : in word_t;
          data_out : out word_t);
end entity;

architecture rtl of memory_unit is
    signal ram : memory_t := image;
begin
    data_out <= ram(to_integer(address_i)) when not is_x(std_logic_vector(address_i))
                else (others => 'X');
    process(clk)
    begin
        if rising_edge(clk) and we = '1' then
            ram(to_integer(address_i)) <= data_in;
        end if;
    end process;
end architecture;
