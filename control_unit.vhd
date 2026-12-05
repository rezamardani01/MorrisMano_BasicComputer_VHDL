library ieee;
use ieee.std_logic_1164.all;
use work.mano_pkg.all;

entity control_unit is
    port (clk, reset, irq : in std_logic;
          ir : in word_t;
          phase : out phase_t);
end entity;

architecture rtl of control_unit is
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                phase <= fetch;
            else
                case phase is
                    when fetch => phase <= decode;
                    when decode =>
                        if ir(15) = '1' and ir(14 downto 12) /= "111" then
                            phase <= indirect;
                        else
                            phase <= execute;
                        end if;
                    when indirect => phase <= execute;
                    when execute =>
                        if ir = x"7001" then
                            phase <= stopped;
                        elsif irq = '1' then
                            phase <= interrupt_save;
                        else
                            phase <= fetch;
                        end if;
                    when interrupt_save => phase <= fetch;
                    when stopped => null;
                end case;
            end if;
        end if;
    end process;
end architecture;
