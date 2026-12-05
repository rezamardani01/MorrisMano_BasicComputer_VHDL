library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package mano_pkg is
    subtype word_t is std_logic_vector(15 downto 0);
    subtype address_t is unsigned(11 downto 0);
    type memory_t is array (0 to 4095) of word_t;
    type phase_t is (fetch, decode, indirect, execute, interrupt_save, stopped);
    type write_source_t is (from_ac, from_pc, from_increment);
    type alu_op_t is (hold_ac, bit_and, add, load, clear, complement, increment,
                      rotate_right_e, rotate_left_e, input_byte);

    -- LDA 010; ADD 011; STA 012; HLT. Inspect AC or RAM[012] for 0008.
    constant demo_image : memory_t := (
        0 => x"2010", 1 => x"1011", 2 => x"3012", 3 => x"7001",
        16#010# => x"0003", 16#011# => x"0005", others => x"0000"
    );
end package;
