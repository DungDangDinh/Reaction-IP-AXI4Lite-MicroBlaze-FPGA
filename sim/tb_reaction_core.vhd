library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_reaction_core is
end tb_reaction_core;

architecture sim of tb_reaction_core is
    constant C_CLK_PERIOD   : time    := 10 ns; -- 100 MHz
    constant C_CLK_FREQ_MHZ : integer := 100;
    constant C_TIMEOUT_US   : integer := 100;   -- Scale 1:100.000 so voi mac dinh 10.000.000 us (10 s)

    signal clk          : std_logic := '0';
    signal resetn       : std_logic := '0';
    signal ctrl_reg     : std_logic_vector(31 downto 0) := (others => '0');
    signal wait_cfg_reg : std_logic_vector(31 downto 0) := (others => '0');
    signal status_reg   : std_logic_vector(31 downto 0);
    signal time_us_reg  : std_logic_vector(31 downto 0);
    signal btn_in       : std_logic := '0';
    signal led_out      : std_logic;

    signal sim_done     : boolean := false;
begin
    -- Tao xung clock 100 MHz
    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for C_CLK_PERIOD / 2;
            clk <= '1';
            wait for C_CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    -- Instance DUT: reaction_core
    DUT : entity work.reaction_core
        generic map (
            C_CLK_FREQ_MHZ => C_CLK_FREQ_MHZ,
            C_TIMEOUT_US   => C_TIMEOUT_US
        )
        port map (
            clk          => clk,
            resetn       => resetn,
            ctrl_reg     => ctrl_reg,
            wait_cfg_reg => wait_cfg_reg,
            status_reg   => status_reg,
            time_us_reg  => time_us_reg,
            btn_in       => btn_in,
            led_out      => led_out
        );

    -- Trinh tu kiem thu 4 kich ban (lai tin hieu dong bo theo falling_edge(clk))
    stim_proc : process
        variable pass_cnt : integer := 0;
        variable fail_cnt : integer := 0;
        variable t_us     : integer;
        variable t_us2    : integer;
        variable t_start  : time;
        variable t_wait1  : time;
        variable t_wait2  : time;

        procedure clear_core is
        begin
            wait until falling_edge(clk);
            ctrl_reg <= x"00000002"; -- CLEAR = 1
            wait for 3 * C_CLK_PERIOD;
            wait until falling_edge(clk);
            ctrl_reg <= x"00000000"; -- CLEAR = 0
            wait for 3 * C_CLK_PERIOD;
        end procedure;
    begin
        report "==========================================================";
        report "  UNIT TESTBENCH: reaction_core (C_CLK_FREQ_MHZ=100, C_TIMEOUT_US=100)";
        report "==========================================================";

        -- Giu reset tich cuc muc thap >= 20 chu ky clock (200 ns)
        resetn       <= '0';
        ctrl_reg     <= (others => '0');
        wait_cfg_reg <= (others => '0');
        btn_in       <= '0';
        wait for 200 ns;
        wait until falling_edge(clk);
        resetn <= '1';
        wait for 5 * C_CLK_PERIOD;

        -- ==========================================================
        -- KICH BAN 1: Do binh thuong (cho co dinh 10 us, phan xa 25 us)
        -- ==========================================================
        wait until falling_edge(clk);
        wait_cfg_reg <= std_logic_vector(to_unsigned(10, 32));
        ctrl_reg     <= x"00000001"; -- START=1, RAND_EN=0

        wait until led_out = '1' for 50 us;
        wait for 25 us;
        wait until falling_edge(clk);
        btn_in <= '1';
        wait for 200 ns;
        wait until falling_edge(clk);
        btn_in <= '0';
        wait for 100 ns;

        t_us := to_integer(unsigned(time_us_reg));
        if status_reg(3) = '1' and status_reg(4) = '0' and status_reg(6) = '0' and
           status_reg(2 downto 0) = "011" and led_out = '0' and
           t_us >= 24 and t_us <= 26 then
            report "[TEST 1] PASS - Valid measurement: time_us = " & integer'image(t_us) &
                   " us (expected ~25 us), state=S_DONE";
            pass_cnt := pass_cnt + 1;
        else
            report "[TEST 1] FAIL - status unexpected, time_us = " & integer'image(t_us)
                severity error;
            fail_cnt := fail_cnt + 1;
        end if;

        clear_core;

        -- ==========================================================
        -- KICH BAN 2: Bam som truoc khi LED sang (FALSE_START)
        -- ==========================================================
        wait until falling_edge(clk);
        wait_cfg_reg <= std_logic_vector(to_unsigned(50, 32));
        ctrl_reg     <= x"00000001"; -- START=1, RAND_EN=0

        wait for 5 us; -- LED chua sang (moi qua 5/50 us)
        wait until falling_edge(clk);
        btn_in <= '1';
        wait for 200 ns;
        wait until falling_edge(clk);
        btn_in <= '0';
        wait for 100 ns;

        t_us := to_integer(unsigned(time_us_reg));
        if status_reg(4) = '1' and status_reg(3) = '0' and status_reg(6) = '0' and
           status_reg(2 downto 0) = "100" and led_out = '0' and t_us = 0 then
            report "[TEST 2] PASS - False start detected: FALSE=1, state=S_FALSE_START, led=0, time_us=0";
            pass_cnt := pass_cnt + 1;
        else
            report "[TEST 2] FAIL - False start check failed, time_us = " & integer'image(t_us)
                severity error;
            fail_cnt := fail_cnt + 1;
        end if;

        clear_core;

        -- ==========================================================
        -- KICH BAN 3: Che do LFSR ngau nhien (2 luot lien tiep voi RAND_EN=1, SIM_FAST=1)
        -- Xac nhan led_out bat sau 2 thoi gian tre khac nhau va do hop le
        -- ==========================================================
        -- Luot 3a (phan xa 35 us)
        wait until falling_edge(clk);
        wait_cfg_reg <= std_logic_vector(to_unsigned(5, 32));
        t_start      := now;
        ctrl_reg     <= x"0000000D"; -- START=1 | RAND_EN=1 | SIM_FAST=1

        wait until led_out = '1' for 60 us;
        t_wait1 := now - t_start;

        wait for 35 us;
        wait until falling_edge(clk);
        btn_in <= '1';
        wait for 200 ns;
        wait until falling_edge(clk);
        btn_in <= '0';
        wait for 100 ns;
        t_us := to_integer(unsigned(time_us_reg));

        clear_core;
        wait for 370 ns; -- Doi them vai chu ky de LFSR dich sang gia tri moi

        -- Luot 3b (phan xa 20 us)
        wait until falling_edge(clk);
        wait_cfg_reg <= std_logic_vector(to_unsigned(5, 32));
        t_start      := now;
        ctrl_reg     <= x"0000000D"; -- START=1 | RAND_EN=1 | SIM_FAST=1

        wait until led_out = '1' for 60 us;
        t_wait2 := now - t_start;

        wait for 20 us;
        wait until falling_edge(clk);
        btn_in <= '1';
        wait for 200 ns;
        wait until falling_edge(clk);
        btn_in <= '0';
        wait for 100 ns;
        t_us2 := to_integer(unsigned(time_us_reg));

        if status_reg(3) = '1' and status_reg(4) = '0' and status_reg(6) = '0' and
           status_reg(2 downto 0) = "011" and led_out = '0' and
           t_wait1 >= 5 us and t_wait1 <= 37 us and
           t_wait2 >= 5 us and t_wait2 <= 37 us and
           t_wait1 /= t_wait2 and
           t_us >= 34 and t_us <= 36 and
           t_us2 >= 19 and t_us2 <= 21 then
            report "[TEST 3] PASS - LFSR random mode: wait1 = " & time'image(t_wait1) &
                   " (time1 = " & integer'image(t_us) & " us), wait2 = " & time'image(t_wait2) &
                   " (time2 = " & integer'image(t_us2) & " us), wait1 /= wait2 verified";
            pass_cnt := pass_cnt + 1;
        else
            report "[TEST 3] FAIL - LFSR random check failed: wait1 = " & time'image(t_wait1) &
                   ", wait2 = " & time'image(t_wait2) &
                   ", time1 = " & integer'image(t_us) & ", time2 = " & integer'image(t_us2)
                severity error;
            fail_cnt := fail_cnt + 1;
        end if;

        clear_core;

        -- ==========================================================
        -- KICH BAN 4: Qua han TIMEOUT (khong bam nut sau khi LED sang)
        -- ==========================================================
        wait until falling_edge(clk);
        wait_cfg_reg <= std_logic_vector(to_unsigned(5, 32));
        ctrl_reg     <= x"00000001"; -- START=1, RAND_EN=0

        wait until led_out = '1' for 20 us;
        -- Khong bam nut -> cho FSM dat C_TIMEOUT_US = 100 us
        wait until status_reg(3) = '1' for 150 us;
        wait for 100 ns;

        t_us := to_integer(unsigned(time_us_reg));
        if status_reg(6) = '1' and status_reg(3) = '1' and status_reg(4) = '0' and
           status_reg(2 downto 0) = "011" and led_out = '0' and t_us = C_TIMEOUT_US then
            report "[TEST 4] PASS - Timeout detected: TIMEOUT=1, DONE=1, state=S_DONE, led=0, time_us = " &
                   integer'image(t_us) & " us (C_TIMEOUT_US scaled 1:100000)";
            pass_cnt := pass_cnt + 1;
        else
            report "[TEST 4] FAIL - Timeout check failed, time_us = " & integer'image(t_us)
                severity error;
            fail_cnt := fail_cnt + 1;
        end if;

        clear_core;

        report "==========================================================";
        report "SUMMARY: " & integer'image(pass_cnt) & " PASS, " & integer'image(fail_cnt) & " FAIL";
        report "==========================================================";

        sim_done <= true;
        wait;
    end process;
end sim;
