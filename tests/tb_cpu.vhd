library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.mano_pkg.all;

entity tb_cpu is
    generic (scenario : string := "demo");
end entity;

architecture test of tb_cpu is
    function program return memory_t is
        variable m : memory_t := (others => x"7001");  -- a stray branch halts early
    begin
        if scenario = "demo" then
            return demo_image;
        elsif scenario = "memory" then
            m(0) := x"C010";  -- BUN I 010, ignoring the pointer's upper nibble
            m(16#010#) := x"F100";
            m(16#020# to 16#025#) := (x"0300", x"0301", x"0302", x"0FED", x"0400", x"0303");
            m(16#100# to 16#110#) := (
                x"A020", x"9021", x"7004", x"7001", x"7002", x"4107", x"7001",
                x"7200", x"8022", x"B023", x"D024", x"9023", x"E025", x"7001",
                x"E025", x"9025", x"7001"
            );
            m(16#300# to 16#303#) := (x"7FFF", x"8001", x"00FF", x"FFFF");
            m(16#401# to 16#402#) := (x"7020", x"C400"); -- INC; BUN I 400 (return)
        elsif scenario = "registers" then
            m(0 to 20) := (x"2030", x"7400", x"7080", x"7040", x"7100", x"7020",
                           x"7200", x"7010", x"7001", x"7008", x"7800", x"7004",
                           x"7001", x"7010", x"7001", x"7400", x"7002", x"7001",
                           x"2030", x"7008", x"7001");
            m(21) := x"7001";
            m(16#030#) := x"8001";
        elsif scenario = "io" then
            m(0 to 16) := (x"F200", x"2030", x"F100", x"7001", x"F400", x"F100",
                           x"7020", x"F200", x"7001", x"F800", x"F200", x"F080",
                           x"F040", x"F100", x"7001", x"7020", x"7001");
            m(16#030#) := x"AB40";
        elsif scenario = "interrupt" then
            m(0 to 1) := (x"4010", x"4030");
            m(16#010# to 16#015#) := (x"2050", x"F400", x"F080", x"7020", x"F400", x"7001");
            m(16#030# to 16#032#) := (x"F800", x"F080", x"C000");
            m(16#050#) := x"A55A";
        elsif scenario = "wrap" then
            m(0 to 1) := (x"4FFF", x"7001");
            m(4095) := x"5000"; -- BSA 000 stores return address zero after PC wraps
        else
            assert false report "Unknown test: " & scenario severity failure;
        end if;
        return m;
    end function;

    signal clk, reset, halted, e, fgi, fgo, tx, rx, done : std_logic := '0';
    signal pc : address_t;
    signal ac : word_t;
    signal tx_data : std_logic_vector(7 downto 0);
begin
    clk <= not clk after 5 ns;
    dut : entity work.cpu_top generic map (image => program)
        port map (clk => clk, reset => reset, input_data => x"33", input_strobe => rx,
                  output_done => done, pc_out => pc, ac_out => ac, e_out => e,
                  halted => halted, input_full => fgi, output_ready => fgo,
                  output_data => tx_data, output_strobe => tx);

    process
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
        procedure direct_instruction is
        begin
            tick; tick; tick;  -- fetch, decode, execute
        end procedure;
        procedure expect_state(value : word_t; carry : std_logic; next_pc : natural) is
        begin
            assert ac = value and e = carry and pc = next_pc
                report "Expected AC=" & to_hstring(value) & " E=" & std_logic'image(carry) &
                       " PC=" & integer'image(next_pc) & "; got AC=" & to_hstring(ac) &
                       " E=" & std_logic'image(e) & " PC=" & to_hstring(pc) severity failure;
        end procedure;
    begin
        reset <= '1'; tick; reset <= '0';
        expect_state(x"0000", '0', 0);
        assert halted = '0' and fgi = '0' and fgo = '1' severity failure;

        if scenario = "registers" then
            direct_instruction; expect_state(x"8001", '0', 1);
            direct_instruction; expect_state(x"8001", '0', 2);
            direct_instruction; expect_state(x"4000", '1', 3);
            direct_instruction; expect_state(x"8001", '0', 4);
            direct_instruction; expect_state(x"8001", '1', 5);
            direct_instruction; expect_state(x"8002", '1', 6);
            direct_instruction; expect_state(x"7FFD", '1', 7);
            direct_instruction; expect_state(x"7FFD", '1', 9);
        elsif scenario = "io" then
            for i in 1 to 4 loop direct_instruction; end loop;
            assert tx = '1' and tx_data = x"40" and fgo = '0' severity failure;
            rx <= '1'; tick; rx <= '0';
            assert tx = '0' and fgi = '1' severity failure;
            wait until fgi = '0'; -- INP consumed the byte
            done <= '1'; tick; done <= '0';
        elsif scenario = "interrupt" then
            wait until pc = 16#014#;  -- INC has been fetched; IRQ must save 014
            rx <= '1'; tick; rx <= '0';
            wait until pc = 1 and fgi = '1'; -- entry before fetching the vector
            wait until fgi = '0';             -- handler consumed input
        end if;

        while halted /= '1' loop tick; end loop;
        if scenario = "demo" then
            expect_state(x"0008", '0', 4);
        elsif scenario = "memory" then
            expect_state(x"0200", '0', 16#111#);
        elsif scenario = "registers" then
            expect_state(x"8001", '0', 22);
        elsif scenario = "io" then
            expect_state(x"AB34", '0', 17);
            assert fgi = '0' and fgo = '1' severity failure;
        elsif scenario = "interrupt" then
            expect_state(x"A533", '0', 16#016#);
            assert tx_data = x"33" and fgo = '0' severity failure;
        elsif scenario = "wrap" then
            expect_state(x"0000", '0', 2);
        end if;
        direct_instruction;
        assert halted = '1' severity failure;
        reset <= '1'; tick;
        expect_state(x"0000", '0', 0);
        assert halted = '0' and fgo = '1' and fgi = '0' severity failure;
        if scenario = "wrap" then
            -- The BSA at FFF overwrote the boot branch with the wrapped return PC.
            -- A warm reset must execute that 0000 word, then halt at address 001.
            reset <= '0';
            direct_instruction; expect_state(x"0000", '0', 1);
            direct_instruction;
            assert halted = '1' severity failure;
        end if;
        report "PASS " & scenario;
        finish;
    end process;
    process
    begin
        wait for 5 us;
        assert false report "Timed out: " & scenario severity failure;
    end process;
end architecture;
