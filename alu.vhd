library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mano_pkg.all;

entity alu is
    port (op : in alu_op_t;
          ac, operand : in word_t;
          e : in std_logic;
          input_data : in std_logic_vector(7 downto 0);
          result : out word_t;
          link : out std_logic);
end entity;

architecture rtl of alu is
begin
    process(all)
        variable sum : unsigned(16 downto 0);
    begin
        result <= ac;
        link <= e;
        case op is
            when hold_ac => null;
            when bit_and => result <= ac and operand;
            when add =>
                sum := ('0' & unsigned(ac)) + unsigned(operand);
                result <= std_logic_vector(sum(15 downto 0));
                link <= sum(16);
            when load => result <= operand;
            when clear => result <= (others => '0');
            when complement => result <= not ac;
            when increment => result <= std_logic_vector(unsigned(ac) + 1);
            when rotate_right_e =>
                result <= e & ac(15 downto 1);
                link <= ac(0);
            when rotate_left_e =>
                result <= ac(14 downto 0) & e;
                link <= ac(15);
            when input_byte => result <= ac(15 downto 8) & input_data;
        end case;
    end process;
end architecture;
