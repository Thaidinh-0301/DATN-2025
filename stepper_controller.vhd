library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Stepper_Controller is
    Port (
        clk         : in  STD_LOGIC;  -- 27MHz onboard
        reset       : in  STD_LOGIC;
        uart_rx     : in  STD_LOGIC;
        step_pan    : out STD_LOGIC;
        dir_pan     : out STD_LOGIC;
        step_tilt   : out STD_LOGIC;
        dir_tilt    : out STD_LOGIC
    );
end Stepper_Controller;

architecture Behavioral of Stepper_Controller is
    -- UART Receiver
    constant BAUD_RATE : integer := 9600;
    constant CLK_FREQ  : integer := 27_000_000;
    constant BIT_TIME  : integer := CLK_FREQ / BAUD_RATE;
    
    signal rx_byte     : std_logic_vector(7 downto 0) := (others => '0');
    signal rx_valid    : std_logic := '0';
    
    -- Command parsing
    type state_type is (IDLE, READ_P, READ_T, READ_D, READ_E);
    signal state : state_type := IDLE;
    signal pan_steps, tilt_steps : unsigned(15 downto 0) := (others => '0');
    signal dir_p, dir_t : std_logic := '0';
    
    -- Stepper control
    signal cnt_pan, cnt_tilt : unsigned(15 downto 0) := (others => '0');
    signal pulse_pan, pulse_tilt : std_logic := '0';
    signal div : unsigned(14 downto 0) := (others => '0');
    signal enable_pan, enable_tilt : std_logic := '0';
    
begin

    -- === UART RX (9600 baud) ===
    process(clk)
        variable bit_cnt : integer := 0;
        variable rx_shift : std_logic_vector(9 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                bit_cnt := 0;
                rx_valid <= '0';
            else
                if bit_cnt = 0 and uart_rx = '0' then  -- Start bit
                    bit_cnt := 1;
                elsif bit_cnt > 0 and bit_cnt < BIT_TIME * 10 then
                    if bit_cnt mod BIT_TIME = BIT_TIME/2 then
                        rx_shift := uart_rx & rx_shift(9 downto 1);
                    end if;
                    bit_cnt := bit_cnt + 1;
                elsif bit_cnt = BIT_TIME * 10 then
                    rx_byte <= rx_shift(8 downto 1);
                    rx_valid <= '1';
                    bit_cnt := 0;
                else
                    rx_valid <= '0';
                end if;
            end if;
        end if;
    end process;

    -- === Parse command: PxxxTxxxD0E1\n ===
    process(clk, reset)
    begin
        if reset = '1' then
            state <= IDLE;
            pan_steps <= (others => '0');
            tilt_steps <= (others => '0');
        elsif rising_edge(clk) then
            if rx_valid = '1' then
                case state is
                    when IDLE =>
                        if rx_byte = x"50" then state <= READ_P; end if;  -- 'P'
                    when READ_P =>
                        -- Parse 3 digits (simplified)
                        if rx_byte >= x"30" and rx_byte <= x"39" then
                            pan_steps <= pan_steps * 10 + unsigned(rx_byte - x"30");
                        elsif rx_byte = x"54" then state <= READ_T; end if;  -- 'T'
                    when READ_T =>
                        if rx_byte >= x"30" and rx_byte <= x"39" then
                            tilt_steps <= tilt_steps * 10 + unsigned(rx_byte - x"30");
                        elsif rx_byte = x"44" then state <= READ_D; end if;  -- 'D'
                    when READ_D =>
                        dir_p <= rx_byte(0);
                        if rx_byte = x"45" then state <= READ_E; end if;  -- 'E'
                    when READ_E =>
                        dir_t <= rx_byte(0);
                        enable_pan <= '1'; enable_tilt <= '1';
                        state <= IDLE;
                    when others => state <= IDLE;
                end case;
            else
                if enable_pan = '1' and cnt_pan >= pan_steps then
                    enable_pan <= '0'; cnt_pan <= (others => '0');
                end if;
                if enable_tilt = '1' and cnt_tilt >= tilt_steps then
                    enable_tilt <= '0'; cnt_tilt <= (others => '0');
                end if;
            end if;
        end if;
    end process;

    -- === Generate 1kHz pulse ===
    process(clk)
    begin
        if rising_edge(clk) then
            if div = 26999 then
                div <= (others => '0');
            else
                div <= div + 1;
            end if;
        end if;
    end process;

    -- === Pan Stepper ===
    process(clk)
    begin
        if rising_edge(clk) and div = 0 then
            if enable_pan = '1' and cnt_pan < pan_steps then
                pulse_pan <= not pulse_pan;
                if pulse_pan = '1' then cnt_pan <= cnt_pan + 1; end if;
            else
                pulse_pan <= '0';
            end if;
        end if;
    end process;
    step_pan <= pulse_pan;
    dir_pan <= dir_p;

    -- === Tilt Stepper (copy pan) ===
    -- (Thêm tương tự ở đây)

end Behavioral;