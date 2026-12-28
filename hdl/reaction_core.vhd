library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity reaction_core is
    generic (
        C_CLK_FREQ_MHZ : integer := 100;       -- 100 MHz -> 100 chu ky = 1 us
        C_TIMEOUT_US   : integer := 10000000   -- Timeout 10 giay
    );
    port (
        clk          : in  std_logic;
        resetn       : in  std_logic;
        ctrl_reg     : in  std_logic_vector(31 downto 0);
        wait_cfg_reg : in  std_logic_vector(31 downto 0);
        status_reg   : out std_logic_vector(31 downto 0);
        time_us_reg  : out std_logic_vector(31 downto 0);
        btn_in       : in  std_logic;
        led_out      : out std_logic
    );
end reaction_core;

architecture rtl of reaction_core is
    type state_t is (S_IDLE, S_WAIT_RAND, S_MEASURE, S_DONE, S_FALSE_START);
    signal state        : state_t := S_IDLE;

    -- Dong bo nut nhan 2 tang FF
    signal btn_sync1    : std_logic := '0';
    signal btn_sync2    : std_logic := '0';

    -- Phat hien canh len bit START
    signal start_d1     : std_logic := '0';
    signal start_pulse  : std_logic;
    signal clear_req    : std_logic;
    signal rand_en      : std_logic;
    signal sim_fast     : std_logic;

    -- LFSR 32-bit chay tu do tao so ngau nhien
    signal lfsr         : std_logic_vector(31 downto 0) := x"ACE1BEEF";

    -- Bo chia 1 us va cac bo dem
    signal us_div       : integer range 0 to 1000 := 0;
    signal wait_target  : unsigned(31 downto 0) := (others => '0');
    signal wait_cnt     : unsigned(31 downto 0) := (others => '0');
    signal time_cnt     : unsigned(31 downto 0) := (others => '0');

    -- Cac co trang thai
    signal led_r        : std_logic := '0';
    signal done_flag    : std_logic := '0';
    signal false_flag   : std_logic := '0';
    signal timeout_flag : std_logic := '0';
    signal state_code   : std_logic_vector(2 downto 0);
begin
    start_pulse <= ctrl_reg(0) and (not start_d1);
    clear_req   <= ctrl_reg(1);
    rand_en     <= ctrl_reg(2);
    sim_fast    <= ctrl_reg(3);

    led_out     <= led_r;
    time_us_reg <= std_logic_vector(time_cnt);

    with state select state_code <=
        "000" when S_IDLE,
        "001" when S_WAIT_RAND,
        "010" when S_MEASURE,
        "011" when S_DONE,
        "100" when S_FALSE_START,
        "000" when others;

    status_reg <= (31 downto 7 => '0') &
                  timeout_flag & led_r & false_flag & done_flag & state_code;

    process(clk)
        variable v_rand_add : unsigned(31 downto 0);
    begin
        if rising_edge(clk) then
            if resetn = '0' then
                btn_sync1    <= '0';
                btn_sync2    <= '0';
                start_d1     <= '0';
                lfsr         <= x"ACE1BEEF";
                state        <= S_IDLE;
                us_div       <= 0;
                wait_target  <= (others => '0');
                wait_cnt     <= (others => '0');
                time_cnt     <= (others => '0');
                led_r        <= '0';
                done_flag    <= '0';
                false_flag   <= '0';
                timeout_flag <= '0';
            else
                -- 1. Dong bo tin hieu ngo vao & chay LFSR lien tuc
                btn_sync1 <= btn_in;
                btn_sync2 <= btn_sync1;
                start_d1  <= ctrl_reg(0);
                lfsr      <= lfsr(30 downto 0) &
                             (lfsr(31) xor lfsr(21) xor lfsr(1) xor lfsr(0));

                -- 2. FSM chinh
                if clear_req = '1' then
                    state        <= S_IDLE;
                    led_r        <= '0';
                    done_flag    <= '0';
                    false_flag   <= '0';
                    timeout_flag <= '0';
                    us_div       <= 0;
                    wait_cnt     <= (others => '0');
                    time_cnt     <= (others => '0');
                else
                    case state is
                        when S_IDLE =>
                            led_r <= '0';
                            if start_pulse = '1' then
                                if rand_en = '1' then
                                    if sim_fast = '1' then
                                        v_rand_add := resize(unsigned(lfsr(4 downto 0)), 32);
                                    else
                                        v_rand_add := resize(unsigned(lfsr(21 downto 0)), 32);
                                    end if;
                                else
                                    v_rand_add := (others => '0');
                                end if;

                                wait_target  <= unsigned(wait_cfg_reg) + v_rand_add;
                                wait_cnt     <= (others => '0');
                                time_cnt     <= (others => '0');
                                us_div       <= 0;
                                done_flag    <= '0';
                                false_flag   <= '0';
                                timeout_flag <= '0';
                                state        <= S_WAIT_RAND;
                            end if;

                        when S_WAIT_RAND =>
                            led_r <= '0';
                            if btn_sync2 = '1' then
                                -- Bam som truoc khi LED sang
                                false_flag <= '1';
                                time_cnt   <= (others => '0');
                                state      <= S_FALSE_START;
                            elsif wait_cnt >= wait_target then
                                -- Het thoi gian cho -> bat LED va bat dau dem us
                                led_r    <= '1';
                                us_div   <= 0;
                                time_cnt <= (others => '0');
                                state    <= S_MEASURE;
                            else
                                if us_div = C_CLK_FREQ_MHZ - 1 then
                                    us_div   <= 0;
                                    wait_cnt <= wait_cnt + 1;
                                else
                                    us_div <= us_div + 1;
                                end if;
                            end if;

                        when S_MEASURE =>
                            if btn_sync2 = '1' then
                                -- Nguoi dung da nhan nut -> chot thoi gian
                                led_r     <= '0';
                                done_flag <= '1';
                                state     <= S_DONE;
                            else
                                led_r <= '1';
                                if us_div = C_CLK_FREQ_MHZ - 1 then
                                    us_div <= 0;
                                    if time_cnt >= to_unsigned(C_TIMEOUT_US, 32) then
                                        led_r        <= '0';
                                        timeout_flag <= '1';
                                        done_flag    <= '1';
                                        state        <= S_DONE;
                                    else
                                        time_cnt <= time_cnt + 1;
                                    end if;
                                else
                                    us_div <= us_div + 1;
                                end if;
                            end if;

                        when S_DONE | S_FALSE_START =>
                            led_r <= '0';
                            -- Cho phep bat dau luot moi ngay neu co start_pulse
                            if start_pulse = '1' then
                                if rand_en = '1' then
                                    if sim_fast = '1' then
                                        v_rand_add := resize(unsigned(lfsr(4 downto 0)), 32);
                                    else
                                        v_rand_add := resize(unsigned(lfsr(21 downto 0)), 32);
                                    end if;
                                else
                                    v_rand_add := (others => '0');
                                end if;
                                wait_target  <= unsigned(wait_cfg_reg) + v_rand_add;
                                wait_cnt     <= (others => '0');
                                time_cnt     <= (others => '0');
                                us_div       <= 0;
                                done_flag    <= '0';
                                false_flag   <= '0';
                                timeout_flag <= '0';
                                state        <= S_WAIT_RAND;
                            end if;
                    end case;
                end if;
            end if;
        end if;
    end process;
end rtl;