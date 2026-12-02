%% endfire_check.m —— 核对 Simulink 模型和 MATLAB 参考实现逐样本一致
% 在测试台 endfire_harness 上跑几种情况（不画图、不按真实时间），把处理模型 endfire_dsp 的输出
% 和 endfire_chain.m（双精度参考实现）比较，再按倍频程算指向图。不会修改 .slx 文件。

here = fileparts(mfilename('fullpath'));
addpath(here);
endfire_setup('scene');
EP = evalin('base', 'EP');
assignin('base', 'endfire_noplot', true);
mdl = 'endfire_harness';
if bdIsLoaded(mdl), close_system(mdl, 0); end
load_system(fullfile(here, [mdl '.slx']));
add_block('dspsnks4/To Workspace', [mdl '/核对用输出'], 'VariableName', 'endfire_y', 'SaveFormat', 'Array', ...
    'Save2DSignal', '2-D array (concatenate along first dimension)');
add_line(mdl, '端射差分处理 endfire_dsp/1', '核对用输出/1');
set_param(mdl, 'EnablePacing', 'off', 'StopTime', '3');

%        模式  失配dB  失配us  校准dB  校准us  自动  说明
cases = {1,    0,      0,      0,      0,      0,    '心形，两颗麦一致';
         2,    0,      0,      0,      0,      0,    '超心形，两颗麦一致';
         3,    0,      0,      0,      0,      0,    '全指向';
         1,    1,      5.6,    0,      0,      0,    '心形，失配 +1 dB / +5.6 us，不校准';
         1,    1,      5.6,    1,      0,      0,    '心形，同上，只校准增益';
         1,    1,      5.6,    0,      0,      1,    '心形，同上，增益和延时都校准'};
Ascene = double(evalin('base', 'EP_sceneA'));
Bscene = double(evalin('base', 'EP_sceneB'));
N = size(Ascene, 1); nch = size(Ascene, 2);
ia = [1 7 10 13];                                    % 0°、90°、135°、180°
fprintf('\n%-34s %10s | %-28s | %-28s | %s\n', '情况', '逐样本误差', '1 kHz：90° / 135° / 180°', ...
    '4 kHz：90° / 135° / 180°', '1 kHz 前后比（测试台仪表）');
for c = 1:size(cases, 1)
    [m, mg, mdt, cg, cdt, au] = cases{c, 1:6};
    set_param([mdl '/模式'], 'Value', num2str(m));
    set_param([mdl '/失配增益 dB'], 'Value', num2str(mg));
    set_param([mdl '/失配时间差 us'], 'Value', num2str(mdt));
    set_param([mdl '/校准增益 dB'], 'Value', num2str(cg));
    set_param([mdl '/校准时间差 us'], 'Value', num2str(cdt));
    set_param([mdl '/自动校准'], 'Value', num2str(au));
    out = sim(mdl);
    y = double(out.endfire_y);
    % 参考：同样的声场（循环播放）→ 同样的失配 → endfire_chain
    nin = 2 * size(y, 1);
    idx = mod(0:nin - 1, N) + 1;
    A2 = [zeros(2, nch); Ascene(idx(1:end-2), :)];
    Bg = Bscene(idx, :) * 10 ^ (mg / 20);
    [h, M] = endfire_lagrange3(min(max(2 + mdt * 1e-6 * EP.fs, 1), 5));
    B2 = filter(h, 1, [zeros(M, nch); Bg(1:end-M, :)]);
    if au, cg = mg; cdt = mdt; end
    yr = endfire_chain(A2, B2, m, EP, 'lagrange3', cg, cdt);
    err = max(abs(y(:) - yr(:))) / rms(yr(:));
    % 指向图：去掉开头 0.25 s，整段 FFT，按倍频程求功率
    seg = round(0.25 * EP.fsOut) + 1:size(y, 1);
    Yf = abs(fft(y(seg, :) .* hann(numel(seg)))) .^ 2;
    fy = (0:numel(seg) - 1).' * EP.fsOut / numel(seg);
    g = @(fc) 10 * log10(sum(Yf(fy >= fc / sqrt(2) & fy < fc * sqrt(2), ia), 1));
    p1 = g(1000); p1 = p1(2:4) - p1(1);
    p4 = g(4000); p4 = p4(2:4) - p4(1);
    pat = out.endfire_pat(:, :, end);
    fprintf('%-34s %10.1e | %7.1f %7.1f %7.1f      | %7.1f %7.1f %7.1f      | %6.1f dB\n', ...
        cases{c, 7}, err, p1, p4, -pat(end, 3));
end
close_system(mdl, 0);                                % 不保存：临时加的记录块不留在模型里
evalin('base', 'clear endfire_noplot');
fprintf('\n逐样本误差 = max|Simulink − 参考| / 参考的 RMS；Simulink 用单精度，1e-6 左右就是完全一致。\n');
