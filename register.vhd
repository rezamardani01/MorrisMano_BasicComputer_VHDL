library ieee;
use ieee.std_logic_1164.all;

entity data_register is
    generic (width : positive := 16);
    port (clk, reset, load : in std_logic;
          d : in std_logic_vector(width-1 downto 0);
          q : out std_logic_vector(width-1 downto 0));
end entity;

architecture rtl of data_register is
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                q <= (others => '0');
            elsif load = '1' then
                q <= d;
            end if;
        end if;
    end process;
end architecture;
