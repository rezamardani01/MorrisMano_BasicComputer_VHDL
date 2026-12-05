library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use std.env.all;
use work.mano_pkg.all;

entity tb_program is
    generic (image_file : string := "examples/add.hex"; max_cycles : positive := 10000);
end entity;

architecture simulation of tb_program is
    -- Sequential addresses, one four-digit hexadecimal word per line.
    impure function load_image return memory_t is
        file src : text open read_mode is image_file;
        variable row : line;
        variable image : memory_t := (others => x"0000");
        variable word : word_t;
        variable addr : natural := 0;
        variable valid : boolean;
    begin
        while not endfile(src) loop
            readline(src, row);
            assert addr < image'length report "Image exceeds 4096 words" severity failure;
            assert row.all'length = 4 report "Expected four hex digits on line " &
                integer'image(addr + 1) severity failure;
            hread(row, word, valid);
            assert valid and not is_x(word) report "Invalid hex word on line " &
                integer'image(addr + 1) severity failure;
            image(addr) := word;
            addr := addr + 1;
        end loop;
        assert addr > 0 report "Empty program image" severity failure;
        return image;
    end function;

    signal clk, halted, e : std_logic := '0';
    signal reset : std_logic := '1';
    signal pc : address_t;
    signal ac : word_t;
begin
    clk <= not clk after 5 ns;
    cpu : entity work.cpu_top generic map (image => load_image)
        port map (clk => clk, reset => reset, pc_out => pc, ac_out => ac, e_out => e,
                  halted => halted, input_full => open, output_ready => open,
                  output_data => open, output_strobe => open);
    process
    begin
        wait until falling_edge(clk);
        reset <= '0';
        for cycle in 1 to max_cycles loop
            wait until falling_edge(clk);
            if halted = '1' then
                report "HLT  AC=" & to_hstring(ac) & "  E=" & std_logic'image(e) &
                       "  PC=" & to_hstring(pc) & "  cycles=" & integer'image(cycle);
                finish;
            end if;
        end loop;
        assert false report "Cycle limit reached before HLT" severity failure;
    end process;
end architecture;
