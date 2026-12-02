function endfire_build_models()
%ENDFIRE_BUILD_MODELS  用代码搭出两个 Simulink 模型（参数都来自 endfire_params.m）。
%   endfire_dsp.slx      端射差分处理链（固件算法本身）：单精度、帧处理、可以用 Embedded Coder 生成 Cortex-M7 代码
%   endfire_harness.slx  测试台：13 个方向的声场 → 模拟两颗麦不一致 → endfire_dsp → 实时指向图；
%                        带仪表板（Dashboard）：拖滑块改失配和校准，点按钮切模式
%   重新运行本函数会覆盖这两个 .slx。
here = fileparts(mfilename('fullpath'));
addpath(here);
endfire_setup('scene');
for m = {'endfire_harness', 'endfire_dsp'}
    if bdIsLoaded(m{1}), close_system(m{1}, 0); end
end
w = warning('off', 'Simulink:Engine:MdlFileShadowing');   % 重建时旧 .slx 还在路径上，这条提示没关系
cleanup = onCleanup(@() warning(w));
buildDsp(here);
buildHarness(here);
fprintf('已生成：\n  %s\n  %s\n', fullfile(here, 'endfire_dsp.slx'), fullfile(here, 'endfire_harness.slx'));
end

%% ======================================================================== 处理链（可生成代码）
function buildDsp(here)
mdl = 'endfire_dsp';
new_system(mdl);
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', 'FixedStep', 'auto', 'StopTime', 'inf');
set_param(mdl, 'PostLoadFcn', sprintf('addpath(fileparts(get_param(''%s'', ''FileName''))); endfire_setup;', mdl), ...
    'InitFcn', 'endfire_setup;');
codegenConfig(mdl);

Ts = 'EP.frame / EP.fs';
inport(mdl, 'A_96k', [30 63 60 77], '[EP.frame EP.nch]', 'single', Ts);
inport(mdl, 'B_96k', [30 143 60 157], '[EP.frame EP.nch]', 'single', Ts);
inport(mdl, 'mode', [30 223 60 237], '1', 'uint8', Ts);
inport(mdl, 'cal_gain_dB', [30 263 60 277], '1', 'single', Ts);
inport(mdl, 'cal_dt_us', [30 303 60 317], '1', 'single', Ts);

fd = nm(mlfn(mdl, 'FracDelay_B', [170 40 330 330], codeFracDelay()));
eq = nm(mlfn(mdl, 'EQ_diff', [560 170 700 250], codeEq()));
add_block('simulink/Math Operations/Sum', [mdl '/Diff'], 'Inputs', '|+-', 'Position', [440 180 470 240]);
add_block('simulink/Math Operations/Sum', [mdl '/Sum_AB'], 'Inputs', '|++', 'Position', [440 40 470 100]);
add_block('simulink/Math Operations/Gain', [mdl '/Half'], 'Gain', '0.5', 'Position', [500 55 540 85], ...
    'OutDataTypeStr', 'Inherit: Same as input');
add_block('dsparch4/Biquad Filter', [mdl '/LR4_LP'], 'BiQuadCoeffs', 'EP.sosLP', 'ScaleValues', '[1 1 1]', ...
    'InputProcessing', 'Columns as channels (frame based)', 'Position', [740 45 850 95]);
add_block('dsparch4/Biquad Filter', [mdl '/LR4_HP'], 'BiQuadCoeffs', 'EP.sosHP', 'ScaleValues', '[1 1 1]', ...
    'InputProcessing', 'Columns as channels (frame based)', 'Position', [740 185 850 235]);
add_block('simulink/Math Operations/Sum', [mdl '/Sum_LP_HP'], 'Inputs', '|++', 'Position', [890 110 920 170]);
add_block('simulink/Logic and Bit Operations/Compare To Constant', [mdl '/Is_omni'], 'relop', '==', 'const', '3', ...
    'Position', [560 285 640 315]);
add_block('simulink/Signal Routing/Switch', [mdl '/Omni_bypass'], 'Criteria', 'u2 ~= 0', 'Position', [960 60 1000 200]);
add_block('dspmlti4/FIR Halfband Decimator', [mdl '/Halfband_96to48k'], ...
    'Specification', 'Transition width and stopband attenuation', 'SampleRateMode', 'Specify on dialog', ...
    'SampleRate', 'EP.fs', 'TransitionWidth', 'EP.hbTW', 'StopbandAttenuation', 'EP.hbAst', ...
    'SimulateUsing', 'Interpreted execution', 'Position', [1050 105 1170 155]);
add_block('simulink/Sinks/Out1', [mdl '/Y_48k'], 'Position', [1220 123 1250 137]);
% 块名用英文（生成代码里的变量名就是它们），中文说明显示在块下面
caps = {'A_96k', '前麦 A，96 kHz'; 'B_96k', '后麦 B，96 kHz'; 'mode', '1 心形 / 2 超心形 / 3 全指向';
        'cal_gain_dB', '校准：B 比 A 高多少 dB'; 'cal_dt_us', '校准：B 比 A 晚多少 us';
        'FracDelay_B', 'B 路校准 + 分数延时'; 'EQ_diff', '差分补偿 EQ'; 'Diff', 'A − B（延时后）';
        'Sum_AB', 'A + B'; 'Half', '× 1/2'; 'LR4_LP', '分频 LR4 低通（EP.fc）'; 'LR4_HP', '分频 LR4 高通（EP.fc）';
        'Sum_LP_HP', '低频 + 高频'; 'Is_omni', '全指向？'; 'Omni_bypass', '全指向时不分频';
        'Halfband_96to48k', '半带 FIR 96→48 kHz'; 'Y_48k', '输出，48 kHz'};
for k = 1:size(caps, 1)
    set_param([mdl '/' caps{k, 1}], 'AttributesFormatString', caps{k, 2});
end

L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
for k = 1:5
    L(sprintf('%s/1', portSrc(mdl, k)), sprintf('%s/%d', fd, k));
end
L([fd '/1'], 'Sum_AB/1');           L([fd '/2'], 'Sum_AB/2');
L([fd '/1'], 'Diff/1');      L([fd '/3'], 'Diff/2');
L('Sum_AB/1', 'Half/1');            L('Half/1', 'LR4_LP/1');
L('Diff/1', [eq '/1']);      L([portSrc(mdl, 3) '/1'], [eq '/2']);
L([eq '/1'], 'LR4_HP/1');
L('LR4_LP/1', 'Sum_LP_HP/1'); L('LR4_HP/1', 'Sum_LP_HP/2');
L([portSrc(mdl, 3) '/1'], 'Is_omni/1');
L('Half/1', 'Omni_bypass/1');   L('Is_omni/1', 'Omni_bypass/2'); L('Sum_LP_HP/1', 'Omni_bypass/3');
L('Omni_bypass/1', 'Halfband_96to48k/1'); L('Halfband_96to48k/1', 'Y_48k/1');

note(mdl, [30 360], {
    '端射差分处理链（设计参考 §3.3 / §17 / §22），参数全部来自 endfire_params.m（基础工作区变量 EP）'
    '1. B 路扣掉校准增益；A、B 整体延时 1 样本，B 再做 τ − Δt 的分数延时（三阶拉格朗日）'
    '2. A − B → 漏积分器 1/((T+τ)(s+2π·20)) → 高频补偿（封顶 +6 dB）→ 分频点 EP.fc 的 LR4 高通'
    '3. (A + B)/2 → 分频点 EP.fc 的 LR4 低通；两路相加。全指向模式直接输出 (A + B)/2'
    '4. 半带 FIR 降到 48 kHz。全程单精度，帧长 EP.frame，通道数 EP.nch（生成代码时是 1 路、96 样本）'
    '生成 STM32 代码：运行 endfire_codegen'});
save_system(mdl, fullfile(here, [mdl '.slx']));
end

function codegenConfig(mdl)
set_param(mdl, 'SystemTargetFile', 'ert.tlc');
set_param(mdl, 'ProdHWDeviceType', 'ARM Compatible->ARM Cortex-M');
set_param(mdl, 'GenCodeOnly', 'on', 'GenerateReport', 'on', 'LaunchReport', 'off');
set_param(mdl, 'DefaultParameterBehavior', 'Inlined', 'MatFileLogging', 'off');
try
    set_param(mdl, 'CodeReplacementLibrary', 'ARM Cortex-M');   % 有 CMSIS 支持包时换成 CMSIS 函数
catch
end
end

function code = codeFracDelay()
code = strjoin({
'function [Ad, Bc1, Bd] = fracdelay(A, B, mode, cal_gain_dB, cal_dt_us, EP)'
'%#codegen'
'% B 路先扣掉校准测出的增益差，再做 τ − Δt 的分数延时（三阶拉格朗日）。'
'% A、B 都先整体延时 1 样本，这样分数延时可以小于 1 样本。和 endfire_chain.m 一一对应。'
'persistent hA hB'
'L = 8;                                       % B 路保留的历史样本数（M + 3 ≤ 7）'
'[n, nch] = size(B);'
'if isempty(hA)'
'    hA = zeros(1, nch, ''like'', A);'
'    hB = zeros(L, nch, ''like'', B);'
'end'
'Bc = B * cast(10 ^ (-double(cal_gain_dB) / 20), ''like'', B);'
'm = min(max(double(mode), 1), 3);'
'D = (EP.tau(m) - double(cal_dt_us) * 1e-6) * EP.fs + 1;'
'D = min(max(D, 1), 5);'
'[h, M] = endfire_lagrange3(D);'
'hs = cast(h, ''like'', B);'
'x = [hB; Bc];'
'Bd = zeros(n, nch, ''like'', B);'
'for i = 1:n'
'    for k = 0:3'
'        Bd(i, :) = Bd(i, :) + hs(k + 1) * x(L + i - M - k, :);'
'    end'
'end'
'Ad  = [hA; A(1:n-1, :)];'
'Bc1 = [hB(L, :); Bc(1:n-1, :)];'
'hA = A(n, :);'
'hB = x(n + 1:n + L, :);'
'end'}, newline);
end

function code = codeEq()
code = strjoin({
'function y = eqdiff(x, mode, EP)'
'%#codegen'
'% 差分路补偿：漏积分器 1/((T+τ)(s+2π·20))（双线性变换）+ 高频补偿双二阶（封顶 +6 dB）。'
'% 系数按模式从 EP.eqB / EP.eqA / EP.shelf 里取，都是直接 II 型转置结构。'
'persistent z1 z2 z3'
'[n, nch] = size(x);'
'if isempty(z1)'
'    z1 = zeros(1, nch, ''like'', x); z2 = z1; z3 = z1;'
'end'
'm = min(max(double(mode), 1), 3);'
'b0 = cast(EP.eqB(m, 1), ''like'', x); b1 = cast(EP.eqB(m, 2), ''like'', x); a1 = cast(EP.eqA(m, 2), ''like'', x);'
's = cast(EP.shelf(m, :), ''like'', x);'
'y = zeros(n, nch, ''like'', x);'
'for i = 1:n'
'    u = x(i, :);'
'    v = b0 * u + z1;'
'    z1 = b1 * u - a1 * v;'
'    w = s(1) * v + z2;'
'    z2 = s(2) * v - s(5) * w + z3;'
'    z3 = s(3) * v - s(6) * w;'
'    y(i, :) = w;'
'end'
'end'}, newline);
end

%% ======================================================================== 测试台
function buildHarness(here)
mdl = 'endfire_harness';
new_system(mdl);
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', 'FixedStep', 'auto', 'StopTime', 'inf');
set_param(mdl, 'ProdHWDeviceType', 'ARM Compatible->ARM Cortex-M');     % 和被引用的 endfire_dsp 一致
set_param(mdl, 'EnablePacing', 'on', 'PacingRate', '1');                % 按真实时间跑，拖滑块马上能看到变化
set_param(mdl, 'ParameterPrecisionLossMsg', 'none');                 % 声场数据本来就是 single，不用报精度损失
set_param(mdl, 'PostLoadFcn', sprintf('addpath(fileparts(get_param(''%s'', ''FileName''))); endfire_setup;', mdl), ...
    'InitFcn', 'endfire_setup(''scene'');');
Ts = 'EP.frame / EP.fs';

add_block('dspsrcs4/Signal From Workspace', [mdl '/声场 A（13 个方向）'], 'X', 'EP_sceneA', 'Ts', '1 / EP.fs', ...
    'nsamps', 'EP.frame', 'OutputAfterFinalValue', 'Cyclic repetition', 'Position', [40 300 160 340]);
add_block('dspsrcs4/Signal From Workspace', [mdl '/声场 B（13 个方向）'], 'X', 'EP_sceneB', 'Ts', '1 / EP.fs', ...
    'nsamps', 'EP.frame', 'OutputAfterFinalValue', 'Cyclic repetition', 'Position', [40 370 160 410]);
konst(mdl, '模式', '1', 'uint8', Ts, [40 460 90 480]);
konst(mdl, '失配增益 dB', '0', 'single', Ts, [40 520 90 540]);
konst(mdl, '失配时间差 us', '0', 'single', Ts, [40 560 90 580]);
konst(mdl, '校准增益 dB', '0', 'single', Ts, [40 620 90 640]);
konst(mdl, '校准时间差 us', '0', 'single', Ts, [40 660 90 680]);
konst(mdl, '自动校准', '0', 'double', Ts, [40 720 90 740]);

mm = mlfn(mdl, '模拟两颗麦不一致', [230 290 400 590], codeMismatch());
add_block('simulink/Signal Routing/Switch', [mdl '/校准增益：自动 or 手动'], 'Criteria', 'u2 ~= 0', ...
    'Position', [300 610 340 690]);
add_block('simulink/Signal Routing/Switch', [mdl '/校准时间差：自动 or 手动'], 'Criteria', 'u2 ~= 0', ...
    'Position', [300 710 340 790]);
add_block('simulink/Ports & Subsystems/Model', [mdl '/端射差分处理 endfire_dsp'], 'ModelName', 'endfire_dsp', ...
    'SimulationMode', 'Normal', 'Position', [500 300 700 560]);
mt = mlfn(mdl, '指向图测量', [780 380 900 440], codeMeter());
pl = mlfn(mdl, '画指向图', [980 360 1100 560], codePlot());
add_block('simulink/Sinks/Display', [mdl '/1 kHz 前后比 dB'], 'Position', [980 600 1080 630]);
add_block('simulink/Sinks/To Workspace', [mdl '/记录指向图'], 'VariableName', 'endfire_pat', 'MaxDataPoints', '1', ...
    'SaveFormat', 'Array', 'Save2DSignal', '3-D array (concatenate along third dimension)', 'Position', [980 660 1080 690]);

L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
L('声场 A（13 个方向）/1', [nm(mm) '/1']); L('声场 B（13 个方向）/1', [nm(mm) '/2']);
L('失配增益 dB/1', [nm(mm) '/3']);         L('失配时间差 us/1', [nm(mm) '/4']);
L('失配增益 dB/1', '校准增益：自动 or 手动/1');   L('自动校准/1', '校准增益：自动 or 手动/2');
L('校准增益 dB/1', '校准增益：自动 or 手动/3');
L('失配时间差 us/1', '校准时间差：自动 or 手动/1'); L('自动校准/1', '校准时间差：自动 or 手动/2');
L('校准时间差 us/1', '校准时间差：自动 or 手动/3');
dut = '端射差分处理 endfire_dsp';
L([nm(mm) '/1'], [dut '/1']); L([nm(mm) '/2'], [dut '/2']); L('模式/1', [dut '/3']);
L('校准增益：自动 or 手动/1', [dut '/4']); L('校准时间差：自动 or 手动/1', [dut '/5']);
L([dut '/1'], [nm(mt) '/1']);
L([nm(mt) '/1'], [nm(pl) '/1']); L([nm(mt) '/1'], '记录指向图/1'); L([nm(mt) '/2'], '1 kHz 前后比 dB/1');
L('模式/1', [nm(pl) '/2']); L('失配增益 dB/1', [nm(pl) '/3']); L('失配时间差 us/1', [nm(pl) '/4']);
L('校准增益：自动 or 手动/1', [nm(pl) '/5']); L('校准时间差：自动 or 手动/1', [nm(pl) '/6']);
L('自动校准/1', [nm(pl) '/7']);

% ---- 仪表板
rb = [mdl '/指向模式'];
add_block('simulink_hmi_blocks/Radio Button', rb, 'Position', [40 40 160 140]);
st = struct('Value', {1, 2, 3}, 'Label', {'心形', '超心形', '全指向'});
set_param(rb, 'States', st);
bind(rb, [mdl '/模式']);
slider(mdl, '失配：B 比 A 高（dB）', [200 40 420 100], [-1.5 -1 1.5], '失配增益 dB');
slider(mdl, '失配：B 比 A 晚（us）', [200 120 420 180], [-8 -1 8], '失配时间差 us');
slider(mdl, '校准：B 比 A 高（dB）', [460 40 680 100], [-1.5 -1 1.5], '校准增益 dB');
slider(mdl, '校准：B 比 A 晚（us）', [460 120 680 180], [-8 -1 8], '校准时间差 us');
tg = [mdl '/自动完美校准'];
add_block('simulink_hmi_blocks/Toggle Switch', tg, 'Position', [720 60 800 140]);
set_param(tg, 'States', struct('Value', {0, 1}, 'Label', {'关', '开'}));
bind(tg, [mdl '/自动校准']);

note(mdl, [40 820], {
    '用法：点“运行”，会弹出实时指向图（每 0.1 s 刷新）。仿真按真实时间跑，一直跑到点“停止”。'
    '· 指向模式：心形 / 超心形 / 全指向'
    '· 失配：模拟两颗硅麦不一致（IM69D130 灵敏度 ±1 dB、相位 ±2° @1 kHz ≈ ±5.6 us）'
    '· 校准：固件里存的校准值；“自动完美校准”打开时直接等于失配值'
    '· 指向图上画的是 500 Hz–8 kHz 五个倍频程，标题里有 1 kHz 前后比'
    '声场：白噪声平面波从 0°–180°（每 15°）13 个方向同时入射，13 路并行送进同一个处理模型 endfire_dsp'});
save_system(mdl, fullfile(here, [mdl '.slx']));
end

function code = codeMismatch()
code = strjoin({
'function [A2, B2] = mismatch(A, B, mm_gain_dB, mm_dt_us, EP)'
'% 模拟两颗麦不一致：B 的灵敏度高 mm_gain_dB、声音晚到 mm_dt_us。'
'% A、B 整体延时 2 样本，B 再加时间差（三阶拉格朗日）。失配为 0 时 B 正好延时 2 样本，没有误差。'
'persistent hA hB'
'L = 8;'
'[n, nch] = size(B);'
'if isempty(hA)'
'    hA = zeros(2, nch, ''like'', A);'
'    hB = zeros(L, nch, ''like'', B);'
'end'
'Bg = B * cast(10 ^ (double(mm_gain_dB) / 20), ''like'', B);'
'D = min(max(2 + double(mm_dt_us) * 1e-6 * EP.fs, 1), 5);'
'[h, M] = endfire_lagrange3(D);'
'x = [hB; Bg];'
'B2 = zeros(n, nch, ''like'', B);'
'for i = 1:n'
'    for k = 0:3'
'        B2(i, :) = B2(i, :) + cast(h(k + 1), ''like'', B) * x(L + i - M - k, :);'
'    end'
'end'
'xa = [hA; A];'
'A2 = xa(1:n, :);'
'hA = xa(n + 1:n + 2, :);'
'hB = x(n + 1:n + L, :);'
'end'}, newline);
end

function code = codeMeter()
code = strjoin({
'function [pat, fb1k] = meter(y, EP)'
'% 每帧做 FFT，按倍频程累计功率（指数平均，时间常数约 0.2 s），'
'% 输出各方向相对正前方的 dB：行 = 方向（0°–180°），列 = 倍频程（EP.bands）'
'persistent acc'
'[n, nch] = size(y);'
'w = 0.5 - 0.5 * cos(2 * pi * (0:n-1).'' / n);'
'Y = abs(fft(double(y) .* w)) .^ 2;'
'f = (0:n-1).'' * EP.fsOut / n;'
'nb = numel(EP.bands);'
'P = zeros(nb, nch);'
'for b = 1:nb'
'    sel = f >= EP.bands(b) / sqrt(2) & f < EP.bands(b) * sqrt(2);'
'    P(b, :) = sum(Y(sel, :), 1);'
'end'
'if isempty(acc)'
'    acc = P;'
'else'
'    acc = 0.95 * acc + 0.05 * P;'
'end'
'pat = (10 * log10(max(acc, realmin) ./ max(acc(:, 1), realmin))).'';'
'fb1k = -pat(nch, 3);'
'end'}, newline);
end

function code = codePlot()
code = strjoin({
'function plotter(pat, mode, mm_gain_dB, mm_dt_us, cal_gain_dB, cal_dt_us, auto_cal)'
'% 每 10 帧（0.1 s）刷新一次指向图窗口，画图在 endfire_polar_update.m 里'
'coder.extrinsic(''endfire_polar_update'');'
'persistent cnt'
'if isempty(cnt), cnt = 0; end'
'cnt = cnt + 1;'
'if cnt >= 10'
'    cnt = 0;'
'    endfire_polar_update(pat, [double(mode), double(mm_gain_dB), double(mm_dt_us), ...'
'        double(cal_gain_dB), double(cal_dt_us), double(auto_cal)]);'
'end'
'end'}, newline);
end

%% ======================================================================== 小工具
function inport(mdl, name, pos, dims, dt, Ts)
add_block('simulink/Sources/In1', [mdl '/' name], 'Position', pos, 'PortDimensions', dims, ...
    'OutDataTypeStr', dt, 'SampleTime', Ts);
end

function s = portSrc(mdl, k)
% 第 k 个输入端口的块名
p = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'Inport', 'Port', num2str(k));
s = strrep(p{1}, [mdl '/'], '');
end

function blk = mlfn(mdl, name, pos, code)
blk = [mdl '/' name];
add_block('simulink/User-Defined Functions/MATLAB Function', blk, 'Position', pos);
cfg = get_param(blk, 'MATLABFunctionConfiguration');
cfg.FunctionScript = code;
ch = sfroot().find('-isa', 'Stateflow.EMChart', 'Path', blk);
d = ch.find('-isa', 'Stateflow.Data', 'Name', 'EP');
if ~isempty(d)
    d.Scope = 'Parameter';
    d.Tunable = false;
end
end

function s = nm(blk)
s = blk(find(blk == '/', 1) + 1:end);
end

function konst(mdl, name, val, dt, Ts, pos)
add_block('simulink/Sources/Constant', [mdl '/' name], 'Value', val, 'OutDataTypeStr', dt, ...
    'SampleTime', Ts, 'Position', pos);
end

function slider(mdl, name, pos, lim, target)
blk = [mdl '/' name];
add_block('simulink_hmi_blocks/Slider', blk, 'Position', pos);
set_param(blk, 'Limits', lim);
bind(blk, [mdl '/' target]);
end

function bind(hmi, target)
b = Simulink.HMI.ParamSourceInfo;
b.BlockPath = Simulink.BlockPath(target);
b.ParamName = 'Value';
set_param(hmi, 'Binding', b);
end

function note(mdl, xy, lines)
a = Simulink.Annotation([mdl '/说明']);
a.Text = strjoin(lines, newline);
a.Position = [xy(1) xy(2) xy(1) + 900 xy(2) + 20 * numel(lines)];
a.FontSize = 11;
end
