library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mano_pkg.all;

entity cpu_top is
    generic (image : memory_t := demo_image);
    port (
        clk, reset : in std_logic;
        input_data : in std_logic_vector(7 downto 0) := (others => '0');
        input_strobe, output_done : in std_logic := '0';
        pc_out : out address_t;
        ac_out : out word_t;
        e_out, halted, input_full, output_ready : out std_logic;
        output_data : out std_logic_vector(7 downto 0);
        output_strobe : out std_logic
    );
end entity;

architecture rtl of cpu_top is
    signal phase : phase_t;
    signal pc, ar, address_i : address_t;
    signal ir, ac, ram_word, write_data, incremented, alu_result : word_t;
    signal e, alu_link, fetch_ir, execute_ac, write_enable, irq, ien : std_logic;
    signal inpr : std_logic_vector(7 downto 0);
    signal fgi, fgo : std_logic;
    signal opcode : std_logic_vector(2 downto 0);
    signal source : write_source_t;
    signal op : alu_op_t;
begin
    pc_out <= pc;
    ac_out <= ac;
    e_out <= e;
    input_full <= fgi;
    output_ready <= fgo;
    halted <= '1' when phase = stopped else '0';
    opcode <= ir(14 downto 12);
    fetch_ir <= '1' when phase = fetch else '0';
    execute_ac <= '1' when phase = execute and op /= hold_ac else '0';
    -- Sample interrupt eligibility with the pre-execution value of IEN.
    -- This allows ION followed by BUN I 000 at the end of a handler.
    irq <= ien and (fgi or fgo) when ir /= x"F040" else '0';

    controller : entity work.control_unit port map (clk, reset, irq, ir, phase);
    instruction_register : entity work.data_register port map (clk, reset, fetch_ir, ram_word, ir);
    accumulator : entity work.data_register port map (clk, reset, execute_ac, alu_result, ac);
    arithmetic : entity work.alu port map (op, ac, ram_word, e, inpr, alu_result, alu_link);

    address_i <= pc when phase = fetch else
                 (others => '0') when phase = interrupt_save else ar;
    incremented <= std_logic_vector(unsigned(ram_word) + 1);
    source <= from_pc when phase = interrupt_save or opcode = "101" else
              from_increment when opcode = "110" else from_ac;
    write_enable <= '1' when reset = '0' and (phase = interrupt_save or
                    (phase = execute and (opcode = "011" or opcode = "101" or opcode = "110"))) else '0';
    write_bus : entity work.common_bus port map (source, ac, incremented, pc, write_data);
    memory : entity work.memory_unit generic map (image => image)
        port map (clk, write_enable, address_i, write_data, ram_word);

    process(all)
    begin
        op <= hold_ac;
        case opcode is
            when "000" => op <= bit_and;
            when "001" => op <= add;
            when "010" => op <= load;
            when "111" =>
                case ir is
                    when x"7800" => op <= clear;
                    when x"7200" => op <= complement;
                    when x"7080" => op <= rotate_right_e;
                    when x"7040" => op <= rotate_left_e;
                    when x"7020" => op <= increment;
                    when x"F800" => op <= input_byte;
                    when others => null;
                end case;
            when others => null;
        end case;
    end process;

    process(clk)
    begin
        if rising_edge(clk) then
            output_strobe <= '0';
            if reset = '1' then
                pc <= (others => '0');
                ar <= (others => '0');
                e <= '0';
                ien <= '0';
                inpr <= (others => '0');
                output_data <= (others => '0');
                fgi <= '0';
                fgo <= '1';
            else
                if phase = fetch then
                    pc <= pc + 1;
                elsif phase = decode then
                    ar <= unsigned(ir(11 downto 0));
                elsif phase = indirect then
                    ar <= unsigned(ram_word(11 downto 0));
                elsif phase = interrupt_save then
                    pc <= to_unsigned(1, pc'length);
                    ien <= '0';
                elsif phase = execute then
                    e <= alu_link;
                    case opcode is
                        when "100" => pc <= ar;             -- BUN
                        when "101" => pc <= ar + 1;         -- BSA
                        when "110" =>                      -- ISZ
                            if incremented = x"0000" then pc <= pc + 1; end if;
                        when "111" =>
                            case ir is
                                when x"7400" => e <= '0';  -- CLE
                                when x"7100" => e <= not e; -- CME
                                when x"7010" => if ac(15) = '0' then pc <= pc + 1; end if;
                                when x"7008" => if ac(15) = '1' then pc <= pc + 1; end if;
                                when x"7004" => if ac = x"0000" then pc <= pc + 1; end if;
                                when x"7002" => if e = '0' then pc <= pc + 1; end if;
                                when x"F800" => fgi <= '0'; -- INP
                                when x"F400" =>            -- OUT
                                    output_data <= ac(7 downto 0);
                                    output_strobe <= '1';
                                    fgo <= '0';
                                when x"F200" => if fgi = '1' then pc <= pc + 1; end if;
                                when x"F100" => if fgo = '1' then pc <= pc + 1; end if;
                                when x"F080" => ien <= '1';
                                when x"F040" => ien <= '0';
                                when others => null;
                            end case;
                        when others => null;
                    end case;
                end if;

                -- New peripheral events win if they coincide with INP or OUT.
                if input_strobe = '1' then
                    inpr <= input_data;
                    fgi <= '1';
                end if;
                if output_done = '1' then fgo <= '1'; end if;
            end if;
        end if;
    end process;
end architecture;
