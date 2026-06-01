%% build_tension_controller.m
% 在 SystemModel_v2.slx 中新建 TensionController 子系统
% 并完成所有信号连线
%
% 运行前提: SystemModel_v2.slx 在当前目录, Control System Toolbox 已安装
%
% 架构:
%   TensionController/
%   ├── In:  Tension_SP (设定张力)
%   ├── In:  Tension_FB (反馈张力, 来自 Span9)
%   ├── In:  Diameter   (实时卷径, 来自 Unwind Drum)
%   ├── In:  Speed      (线速度)
%   ├── Out: Torque_Cmd (力矩指令 → Unwind Drum port 4)
%   │
%   ├── [2-D Lookup Table]  (d,v) → (Kp_opt, Ki_opt)  ← PINN生成
%   ├── [PI Controller]     位置式PI + clamping anti-windup
%   ├── [Feedforward]       T_ff = J(d) · α_ref
%   └── [ESO placeholder]   三阶扩张状态观测器

clear; clc;

model = 'SystemModel_v2';
fprintf('Opening %s...\n', model);
load_system(model);

%% ===== 1. 创建 TensionController 子系统 =====
tc_path = [model '/TensionController'];
if strcmp(get_param(tc_path, 'BlockType'), 'SubSystem')
    fprintf('TensionController already exists, skipping creation.\n');
else
    add_block('simulink/Ports & Subsystems/Subsystem', tc_path);
    set_param(tc_path, 'Position', [300, 200, 600, 500]);
    set_param(tc_path, 'BackgroundColor', 'lightBlue');
    fprintf('Created TensionController subsystem.\n');
end

% 清空子系统内部默认内容
Simulink.SubSystem.deleteContents(tc_path);

%% ===== 2. 子系统内部: 添加 Inport =====
inports = {
    'Tension_SP',   1;   % 设定张力
    'Tension_FB',   2;   % 反馈张力
    'Diameter',     3;   % 实时卷径
    'Speed',        4;   % 线速度
};
inport_handles = cell(4, 1);
y_base = 50;
for i = 1:4
    name = inports{i, 1};
    port = inports{i, 2};
    h = add_block('simulink/Sources/In1', [tc_path '/' name]);
    set_param(h, 'Position', [30, y_base + (i-1)*80, 60, y_base + (i-1)*80 + 14]);
    set_param(h, 'Port', num2str(port));
    inport_handles{i} = h;
end

%% ===== 3. 子系统内部: 误差计算 (SP - FB) =====
err_sum = add_block('simulink/Math Operations/Sum', [tc_path '/Error']);
set_param(err_sum, 'Position', [120, 60, 140, 100]);
set_param(err_sum, 'Inputs', '|+-');
set_param(err_sum, 'IconShape', 'round');

% 连线: SP → Error(+), FB → Error(-)
add_line(tc_path, 'Tension_SP/1', 'Error/1', 'autorouting', 'smart');
add_line(tc_path, 'Tension_FB/1', 'Error/2', 'autorouting', 'smart');

%% ===== 4. 子系统内部: 2-D Lookup Table (d,v) → Kp =====
% 初始填入默认值，后期替换为PINN生成的增益表
kp_table = add_block('simulink/Lookup Tables/2-D Lookup Table', [tc_path '/Kp_Lookup']);
set_param(kp_table, 'Position', [180, 200, 250, 240]);
set_param(kp_table, 'Table', 'ones(10,8)*5');           % 默认 Kp=5
set_param(kp_table, 'BreakpointsForDimension1', 'linspace(76,182,10)');  % 卷径 76~182mm
set_param(kp_table, 'BreakpointsForDimension2', 'linspace(1,10,8)');     % 速度 1~10 m/s

ki_table = add_block('simulink/Lookup Tables/2-D Lookup Table', [tc_path '/Ki_Lookup']);
set_param(ki_table, 'Position', [180, 280, 250, 320]);
set_param(ki_table, 'Table', 'ones(10,8)*50');          % 默认 Ki=50
set_param(ki_table, 'BreakpointsForDimension1', 'linspace(76,182,10)');
set_param(ki_table, 'BreakpointsForDimension2', 'linspace(1,10,8)');

% 连线: Diameter → Kp_Lookup(u1), Diameter → Ki_Lookup(u1)
%      Speed    → Kp_Lookup(u2), Speed    → Ki_Lookup(u2)
add_line(tc_path, 'Diameter/1', 'Kp_Lookup/1', 'autorouting', 'smart');
add_line(tc_path, 'Speed/1',    'Kp_Lookup/2', 'autorouting', 'smart');
add_line(tc_path, 'Diameter/1', 'Ki_Lookup/1', 'autorouting', 'smart');
add_line(tc_path, 'Speed/1',    'Ki_Lookup/2', 'autorouting', 'smart');

%% ===== 5. 子系统内部: PI Controller (位置式, 带抗积分饱和) =====
pi_ctrl = add_block('simulink/Continuous/PID Controller', [tc_path '/PI_Controller']);
set_param(pi_ctrl, 'Position', [300, 60, 380, 100]);
set_param(pi_ctrl, 'Controller', 'PI');
set_param(pi_ctrl, 'Form', 'Parallel');       % Kp + Ki/s
set_param(pi_ctrl, 'TimeDomain', 'Continuous-time');
set_param(pi_ctrl, 'AntiWindupMode', 'clamping');
set_param(pi_ctrl, 'LimitOutput', 'on');
set_param(pi_ctrl, 'UpperSaturationLimit', '10');   % 力矩上限 (需根据电机标定)
set_param(pi_ctrl, 'LowerSaturationLimit', '-10');

% PI 增益由 Lookup Table 动态设定
% 用 From/Goto 或直接用外部重置端口
% 简化方案: 使用PID Controller的ExternalSource 模式
set_param(pi_ctrl, 'KpSource', 'external via input port');
set_param(pi_ctrl, 'KiSource', 'external via input port');
% 注意: PID块会新增两个输入端口用于Kp和Ki

% 连线: Error → PI(输入), Kp_Lookup → PI(Kp), Ki_Lookup → PI(Ki)
add_line(tc_path, 'Error/1', 'PI_Controller/1', 'autorouting', 'smart');
add_line(tc_path, 'Kp_Lookup/1', 'PI_Controller/2', 'autorouting', 'smart');
add_line(tc_path, 'Ki_Lookup/1', 'PI_Controller/3', 'autorouting', 'smart');

%% ===== 6. 子系统内部: 前馈力矩 T_ff = J(d) * alpha_ref =====
% J(d) = J_fixed + K_J * (d^4 - d_core^4)
% 简化: 用 Fcn block 计算 J(d), 再乘加速度参考值

% 计算 d^4 归一化
d_pow4 = add_block('simulink/User-Defined Functions/Fcn', [tc_path '/Calc_d4']);
set_param(d_pow4, 'Position', [180, 380, 260, 420]);
set_param(d_pow4, 'Expr', 'max(0, u^4 - 76^4)');  % d^4 - d_core^4

% J(d) 计算
j_calc = add_block('simulink/Math Operations/Gain', [tc_path '/Inertia_Gain']);
set_param(j_calc, 'Position', [290, 380, 330, 420]);
set_param(j_calc, 'Gain', '0.001 + K_J * u');  % J_fixed + K_J*(d^4-d_core^4)
% K_J 需在 workspace 定义: K_J = pi * 1400 * 0.3 * 1e-9 / 32

% 前馈力矩: T_ff = J(d) * alpha
ff_gain = add_block('simulink/Math Operations/Gain', [tc_path '/FF_Gain']);
set_param(ff_gain, 'Position', [360, 380, 400, 420]);
set_param(ff_gain, 'Gain', '0.5');  % alpha_ref (角加速度参考), 可调

% 连线
add_line(tc_path, 'Diameter/1', 'Calc_d4/1', 'autorouting', 'smart');
add_line(tc_path, 'Calc_d4/1', 'Inertia_Gain/1', 'autorouting', 'smart');
add_line(tc_path, 'Inertia_Gain/1', 'FF_Gain/1', 'autorouting', 'smart');

%% ===== 7. 子系统内部: 力矩合成 (PI输出 + 前馈) =====
torque_sum = add_block('simulink/Math Operations/Sum', [tc_path '/Torque_Sum']);
set_param(torque_sum, 'Position', [450, 200, 480, 260]);
set_param(torque_sum, 'Inputs', '|++');
set_param(torque_sum, 'IconShape', 'round');

% 限幅
sat = add_block('simulink/Discontinuities/Saturation', [tc_path '/Torque_Limit']);
set_param(sat, 'Position', [520, 200, 550, 260]);
set_param(sat, 'UpperLimit', '10');
set_param(sat, 'LowerLimit', '-10');

% 连线
add_line(tc_path, 'PI_Controller/1', 'Torque_Sum/1', 'autorouting', 'smart');
add_line(tc_path, 'FF_Gain/1', 'Torque_Sum/2', 'autorouting', 'smart');
add_line(tc_path, 'Torque_Sum/1', 'Torque_Limit/1', 'autorouting', 'smart');

%% ===== 8. 子系统内部: ESO 占位符 =====
% 三阶ESO: 输入 u(力矩) 和 y(张力), 输出扰动估计 z3
% 当前用空 subsystem 占位, 后续从 Simulink 库中拖入具体实现
eso = add_block('simulink/Ports & Subsystems/Subsystem', [tc_path '/ESO']);
set_param(eso, 'Position', [300, 480, 400, 540]);
set_param(eso, 'BackgroundColor', 'orange');
add_block('simulink/Sources/In1', [tc_path '/ESO/Torque_In']);
add_block('simulink/Sources/In1', [tc_path '/ESO/Tension_In']);
add_block('simulink/Sinks/Out1', [tc_path '/ESO/Dist_Est']);
set_param([tc_path '/ESO/Torque_In'],  'Port', '1');
set_param([tc_path '/ESO/Tension_In'], 'Port', '2');
set_param([tc_path '/ESO/Dist_Est'],   'Port', '1');

% ESO输出连接到力矩合成 (补偿扰动)
add_line(tc_path, 'ESO/1', 'Torque_Sum/3', 'autorouting', 'smart');

%% ===== 9. 子系统内部: Outport (力矩指令) =====
out = add_block('simulink/Sinks/Out1', [tc_path '/Torque_Cmd']);
set_param(out, 'Position', [600, 200, 630, 230]);
set_param(out, 'Port', '1');

add_line(tc_path, 'Torque_Limit/1', 'Torque_Cmd/1', 'autorouting', 'smart');

%% ===== 10. 根层连线: 接入模型 =====
fprintf('\n--- Connecting TensionController to model ---\n');

% 10.1 TensionController 力矩输出 → Unwind Drum 端口4 (新增的力矩输入)
add_line(model, 'TensionController/1', 'Unwind Drum/4', 'autorouting', 'smart');
fprintf('  TensionController → Unwind Drum (torque cmd)\n');

% 10.2 Span9 张力 → TensionController 反馈
add_line(model, 'Span9/2', 'TensionController/2', 'autorouting', 'smart');
fprintf('  Span9 (tension) → TensionController (feedback)\n');

% 10.3 Unwind Drum 卷径 → TensionController
add_line(model, 'Unwind Drum/4', 'TensionController/3', 'autorouting', 'smart');
fprintf('  Unwind Drum (diameter) → TensionController\n');

% 10.4 线速度 → TensionController
% 从 idler Roll1 的线速度输出取
add_line(model, 'idler Roll1/1', 'TensionController/4', 'autorouting', 'smart');
fprintf('  idler Roll1 (line speed) → TensionController\n');

% 10.5 设定张力: 新建 Constant
setpoint = add_block('simulink/Sources/Constant', [model '/Tension_Setpoint']);
set_param(setpoint, 'Position', [200, 100, 240, 130]);
set_param(setpoint, 'Value', '5');  % 5N 设定张力
set_param(setpoint, 'ConstDataTypeStr', 'double');

add_line(model, 'Tension_Setpoint/1', 'TensionController/1', 'autorouting', 'smart');
fprintf('  Tension_Setpoint (5N) → TensionController\n');

%% ===== 11. 添加 Scope 监控 =====
scope = add_block('simulink/Sinks/Scope', [model '/Tension_Monitor']);
set_param(scope, 'Position', [700, 50, 750, 100]);
set_param(scope, 'NumInputPorts', '3');

% 监控: 实际张力(Span9), 设定张力, 力矩指令
add_line(model, 'Span9/2', 'Tension_Monitor/1', 'autorouting', 'smart');
add_line(model, 'Tension_Setpoint/1', 'Tension_Monitor/2', 'autorouting', 'smart');
add_line(model, 'TensionController/1', 'Tension_Monitor/3', 'autorouting', 'smart');

%% ===== 12. 保存 =====
fprintf('\nSaving model...\n');
save_system(model);
close_system(model);

fprintf('\n========================================\n');
fprintf('  TensionController build complete!\n');
fprintf('  Model saved as: SystemModel_v2.slx\n');
fprintf('========================================\n');
fprintf('\nTo-do before running:\n');
fprintf('  1. Define K_J in MATLAB workspace:\n');
fprintf('     K_J = pi * 1400 * 0.3 * 1e-9 / 32\n');
fprintf('  2. Populate ESO subsystem with 3rd-order observer\n');
fprintf('  3. Generate gain tables from PINN and replace default ones\n');
fprintf('  4. Calibrate torque limits for actual motor\n');
