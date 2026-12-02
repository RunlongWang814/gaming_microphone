%% 两麦端射差分指向性仿真（IM73D122 × 2，声孔间距 d = 10 mm；2026-10-24 前是 IM69D130）
% 对应设计参考 §3.3（信号处理顺序）、§4（端射差分速查）、§17（三种模式）。
% 直接运行即可；结果图存在本脚本所在的文件夹，关键数字打印在命令行窗口。
%
% 第 1 部分：频域解析模型
%   1a 理想指向图（心形 / 超心形 / 全指向）
%   1b 硅麦失配（灵敏度、相位、低频滚降）对前后比的影响，以及校准的作用
%   1c 本底噪声被放大多少（A 计权 SNR）
%   1d 近讲（嘴离麦 5–20 cm）时的低频提升和对后方噪声的压制
% 第 2 部分：按固件流程在 96 kHz 上做时域仿真
%   分数延时 FIR → 差分 → 补偿 EQ → 分频点 EP.fc 分频（以下用 A + B）→ 半带 FIR 降到 48 kHz（endfire_chain.m），
%   用白噪声从 0°–180° 各个方向入射，按倍频程测指向图，和解析结果对比。
%
% 约定：麦 A 在前（朝嘴），麦 B 在后；θ = 0 是正前方，θ = 180° 是正后方。

clear; close all;
set(groot, 'defaultAxesFontName', 'Microsoft YaHei', 'defaultTextFontName', 'Microsoft YaHei');
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end

addpath(here);
P = endfire_params();  % 所有参数和滤波器系数都在 endfire_params.m 里，Simulink 模型用的是同一份
MODES = {'心形', P.tau(1); '超心形', P.tau(2); '全指向', NaN};

f  = logspace(log10(50), log10(16e3), 300);
th = linspace(0, pi, 181).';
ideal = mic(0, 0, [0 0], Inf);

%% 0. 用 Phased Array System Toolbox 核对声学模型的相位约定
micEl = phased.OmnidirectionalMicrophoneElement('FrequencyRange', [20 20e3]);
arr = phased.ULA('NumElements', 2, 'ElementSpacing', P.d, 'Element', micEl, 'ArrayAxis', 'x');
sv  = phased.SteeringVector('SensorArray', arr, 'PropagationSpeed', P.c);
pos = getElementPosition(arr);                     % 第 1 行是 x 坐标
[~, iA] = max(pos(1, :)); [~, iB] = min(pos(1, :));
az = 0:180;
S = sv(1000, [az; zeros(size(az))]);               % 1 kHz，水平面
tbx = abs(S(iA, :) - S(iB, :) .* exp(-1j * 2 * pi * 1000 * P.T));
own = abs(resp(1000, deg2rad(az).', NaN, P, ideal, 'raw'));
fprintf('\n[核对] 工具箱导向矢量算出的 1 kHz 心形差分 与 本脚本解析模型 的最大偏差：%.2e（应接近 0）\n', ...
    max(abs(tbx(:) / tbx(1) - own(:) / own(1))));

%% 1a. 理想指向图
fpol = [500 1000 2000 4000 8000];
fig = figure('Name', '理想指向图', 'Position', [60 60 1300 430]);
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact');
title(tl, '理想指向图（远场、两颗麦完全一致；每条线按正前方归一化）');
for m = 1:3
    pax = polaraxes(tl); pax.Layout.Tile = m; hold(pax, 'on');
    for fq = fpol
        Y = resp(fq, th, MODES{m, 2}, P, ideal);
        polarDB(pax, th, Y);
    end
    styleDB(pax, MODES{m, 1}, compose('%g Hz', fpol));
end
exportgraphics(fig, fullfile(here, '图', '1_理想指向图.png'), 'Resolution', 150);

fprintf('\n=== 1a 理想情况 ===\n');
fprintf('%-6s %8s %8s %8s %8s %10s   （1 kHz，dB，相对正前方；DI = 指向性指数）\n', '模式', '90°', '135°', '180°', 'DI', '后半球均值');
for m = 1:2
    Y = resp(1000, th, MODES{m, 2}, P, ideal);
    g = 20 * log10(abs(Y) / abs(Y(1)));           % th 步长 1°，第 91 / 136 个点 = 90° / 135°
    [~, DI, rear] = metrics(Y, th);
    fprintf('%-6s %7.1f %8.1f %8.1f %8.1f %9.1f\n', MODES{m, 1}, g(91), g(136), g(end), DI, rear);
end

%% 1b. 硅麦失配和校准
% 灵敏度匹配 ±1 dB、相位 ±2° @ 1 kHz（= ±5.6 us 的时间差），低频滚降 28 Hz ±10 %（两颗按 28 / 34 Hz 算）
SC = { '理想',                           0,   0,      [0 0];
       '未校准（±1 dB，±2° @1 kHz）',     1,   5.6e-6, [28 34];
       '只校准增益（残差 0.1 dB）',        0.1, 5.6e-6, [28 34];
       '增益 + 延时都校准（0.1 dB，1 us）', 0.1, 1e-6,   [28 34] };
fig = figure('Name', '失配与校准', 'Position', [80 80 1250 760]);
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact');
title(tl, '硅麦失配对指向性的影响（每种情况取 ± 号组合里最差的一种）');
fprintf('\n=== 1b 失配 / 校准（最差组合）===\n');
for m = 1:2
    FBw = zeros(size(SC, 1), numel(f)); RRw = FBw;
    for s = 1:size(SC, 1)
        FBs = []; RRs = [];
        for sg = [1 1; 1 -1; -1 1; -1 -1].'
            mm = mic(sg(1) * SC{s, 2}, sg(2) * SC{s, 3}, SC{s, 4}, Inf);
            [FB, ~, rear] = metrics(resp(f, th, MODES{m, 2}, P, mm), th);
            FBs = [FBs; FB]; RRs = [RRs; rear]; %#ok<AGROW>
        end
        FBw(s, :) = min(FBs, [], 1); RRw(s, :) = max(RRs, [], 1);
        band = f >= 500 & f <= 4000;
        fprintf('%-6s %-34s 前后比 @500 Hz %5.1f / @1 kHz %5.1f / @4 kHz %5.1f dB；后半球平均（0.5–4 kHz）%6.1f dB\n', ...
            MODES{m, 1}, SC{s, 1}, interp1(f, FBw(s, :), 500), interp1(f, FBw(s, :), 1000), ...
            interp1(f, FBw(s, :), 4000), 10 * log10(mean(10 .^ (RRw(s, band) / 10))));
    end
    ax = nexttile(tl, m); semilogx(ax, f, FBw, 'LineWidth', 1.4); grid(ax, 'on');
    xlim(ax, [100 16e3]); ylim(ax, [0 45]); xline(ax, P.fc, ':', '分频点');
    title(ax, [MODES{m, 1} '：前后比（0° 比 180°）']); ylabel(ax, 'dB'); xlabel(ax, '频率 Hz');
    ax = nexttile(tl, m + 2); semilogx(ax, f, RRw, 'LineWidth', 1.4); grid(ax, 'on');
    xlim(ax, [100 16e3]); ylim(ax, [-20 0]); xline(ax, P.fc, ':', '分频点');
    title(ax, [MODES{m, 1} '：后半球（90°–180°）平均灵敏度，相对正前方']); ylabel(ax, 'dB'); xlabel(ax, '频率 Hz');
end
legend(nexttile(tl, 1), SC(:, 1), 'Location', 'southeast');
exportgraphics(fig, fullfile(here, '图', '2_失配与校准.png'), 'Resolution', 150);

%% 1c. 本底噪声
fl = 20:5:20000;
Aw2 = aweight(fl) .^ 2;
fig = figure('Name', '本底噪声', 'Position', [100 100 1250 420]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact');
ax = nexttile(tl); hold(ax, 'on');
fprintf('\n=== 1c 本底噪声（两颗麦的自噪声不相关、谱平坦；正前方信号增益已用 EQ 拉平到 1）===\n');
for m = 1:3
    NG = noiseGain(fl, MODES{m, 2}, P);
    semilogx(ax, fl, 10 * log10(NG), 'LineWidth', 1.4);
    dA = 10 * log10(sum(Aw2 .* NG) / sum(Aw2));
    fprintf('%-6s A 计权本底噪声 %+5.1f dB → 等效 SNR ≈ %.0f dB(A)（单颗 IM73D122 是 73 dB(A)）\n', ...
        MODES{m, 1}, dA, 73 - dA);
end
set(ax, 'XScale', 'log'); grid(ax, 'on'); xlim(ax, [50 16e3]); xline(ax, P.fc, ':', '分频点');
legend(ax, MODES(:, 1)); ylabel(ax, 'dB（相对单颗麦）'); xlabel(ax, '频率 Hz');
title(ax, '本底噪声被放大多少（越低越好）');

%% 1d. 近讲
rs = [0.05 0.10 0.20 Inf];
ax = nexttile(tl); hold(ax, 'on');
for r = rs
    Y = resp(f, 0, P.T, P, mic(0, 0, [0 0], r));
    semilogx(ax, f, 20 * log10(abs(Y)), 'LineWidth', 1.4);
end
set(ax, 'XScale', 'log'); grid(ax, 'on'); xlim(ax, [50 16e3]); xline(ax, P.fc, ':', '分频点');
legend(ax, [compose('嘴离麦 %g cm', rs(1:end-1) * 100), {'远场'}]); ylabel(ax, 'dB'); xlabel(ax, '频率 Hz');
title(ax, '心形：正前方频响（近讲效应；EQ 按远场设计，高频补偿封顶 +6 dB）');
exportgraphics(fig, fullfile(here, '图', '3_底噪与近讲.png'), 'Resolution', 150);

fprintf('\n=== 1d 近讲：心形正前方在 500 Hz / 1 kHz 比远场高多少 ===\n');
for r = rs(1:end-1)
    g = 20 * log10(abs(resp([500 1000], 0, P.T, P, mic(0, 0, [0 0], r))));
    fprintf('嘴离麦 %2.0f cm：%+5.1f / %+5.1f dB\n', r * 100, g);
end
fprintf('\n=== 1d 嘴在前方 10 cm 时，各方向 50 cm 外的噪声比全指向多压掉多少（0.5–4 kHz 平均）===\n');
band = f(f >= 500 & f <= 4000);
for m = 1:2
    out = sprintf('%-6s', MODES{m, 1});
    for a = [90 135 180]
        sp = mean(abs(resp(band, 0, MODES{m, 2}, P, mic(0, 0, [0 0], 0.10))) .^ 2);
        nz = mean(abs(resp(band, deg2rad(a), MODES{m, 2}, P, mic(0, 0, [0 0], 0.50))) .^ 2);
        so = mean(abs(resp(band, 0, NaN, P, mic(0, 0, [0 0], 0.10))) .^ 2);
        no = mean(abs(resp(band, deg2rad(a), NaN, P, mic(0, 0, [0 0], 0.50))) .^ 2);
        out = [out sprintf('  %3d°：%5.1f dB', a, 10 * log10((sp / nz) / (so / no)))]; %#ok<AGROW>
    end
    disp(out);
end

%% 2. 时域仿真：按固件流程在 96 kHz 上处理（信号链在 endfire_chain.m，和 Simulink 模型 endfire_dsp 一样）
fs = P.fs; N = P.sceneN;
rng(1); x = randn(N, 1);
X = fft(x);
fk = (0:N-1).' * fs / N; fk(fk >= fs/2) = fk(fk >= fs/2) - fs;
angs = 0:15:180;
OB = [250 500 1000 2000 4000 8000];
cfgs = {'心形', 1, 'lagrange3'; '心形', 1, 'sinc16'; '超心形', 2, 'lagrange3'};   % 第 2 行只打印对比，不出图
seg = (24001:N/2 - 4000).';                  % 48 kHz 输出里去掉开头的滤波器暂态
fprintf('\n=== 2 时域仿真（96 kHz 处理 → 48 kHz 输出）：倍频程实测 vs 解析，单位 dB，相对正前方 ===\n');
for c = 1:size(cfgs, 1)
    mi = cfgs{c, 2}; tau = P.tau(mi);
    Pw = zeros(numel(angs), numel(OB));
    for ia = 1:numel(angs)
        t0 = deg2rad(angs(ia));
        a = real(ifft(X .* exp( 1j * 2 * pi * fk * (P.d/2) * cos(t0) / P.c)));
        b = real(ifft(X .* exp(-1j * 2 * pi * fk * (P.d/2) * cos(t0) / P.c)));
        y = endfire_chain(a, b, mi, P, cfgs{c, 3});
        Yf = abs(fft(y(seg) .* hann(numel(seg)))) .^ 2;
        fy = (0:numel(seg) - 1).' * (fs/2) / numel(seg);
        for ib = 1:numel(OB)
            Pw(ia, ib) = sum(Yf(fy >= OB(ib) / sqrt(2) & fy < OB(ib) * sqrt(2)));
        end
    end
    meas = 10 * log10(Pw ./ Pw(1, :));
    an = zeros(size(meas));
    for ib = 1:numel(OB)
        fb = linspace(OB(ib) / sqrt(2), OB(ib) * sqrt(2), 64);
        Ya = resp(fb, deg2rad(angs).', tau, P, ideal);
        pw = mean(abs(Ya) .^ 2, 2);
        an(:, ib) = 10 * log10(pw / pw(1));
    end
    fprintf('%s（分数延时 %s）\n', cfgs{c, 1}, cfgs{c, 3});
    fprintf('   频带    ');  fprintf('%7s', '90°', '135°', '180°'); fprintf('   |  解析 %7s%7s%7s\n', '90°', '135°', '180°');
    for ib = 1:numel(OB)
        fprintf('  %5g Hz ', OB(ib)); fprintf('%7.1f', meas(angs == 90, ib), meas(angs == 135, ib), meas(end, ib));
        fprintf('   |       %7.1f%7.1f%7.1f\n', an(angs == 90, ib), an(angs == 135, ib), an(end, ib));
    end
    if c ~= 2
        fig = figure('Name', ['时域验证 ' cfgs{c, 1}], 'Position', [120 120 1300 720]);
        tl = tiledlayout(fig, 2, 3, 'TileSpacing', 'compact');
        title(tl, sprintf('%s：按固件流程做的时域仿真（点）和解析模型（线），倍频程', cfgs{c, 1}));
        for ib = 1:numel(OB)
            pax = polaraxes(tl); pax.Layout.Tile = ib; hold(pax, 'on');
            fb = logspace(log10(OB(ib) / sqrt(2)), log10(OB(ib) * sqrt(2)), 64);
            Ya = resp(fb, th, tau, P, ideal); pw = mean(abs(Ya) .^ 2, 2);
            polarDB(pax, th, sqrt(pw));
            tt = deg2rad([angs, 360 - fliplr(angs(1:end-1))]);
            mv = [meas(:, ib); flipud(meas(1:end-1, ib))];
            polarplot(pax, tt, max(mv, -30), 'o', 'MarkerSize', 5);
            styleDB(pax, sprintf('%g Hz 倍频程', OB(ib)), {'解析', '时域实测'});
        end
        exportgraphics(fig, fullfile(here, '图', sprintf('%d_时域验证_%s.png', 3 + c - (c > 2), cfgs{c, 1})), 'Resolution', 150);
    end
end

% 正前方频响（整条链路，48 kHz 输出）和分数延时滤波器误差
fig = figure('Name', '正前方频响', 'Position', [140 140 1250 420]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact');
ax = nexttile(tl); hold(ax, 'on');
hb = dsp.FIRHalfbandDecimator('SampleRate', fs, 'TransitionWidth', P.hbTW, 'StopbandAttenuation', P.hbAst);
xr = hb(x); release(hb);
a = real(ifft(X .* exp( 1j * 2 * pi * fk * (P.d/2) / P.c)));
b = real(ifft(X .* exp(-1j * 2 * pi * fk * (P.d/2) / P.c)));
for m = 1:3
    y = endfire_chain(a, b, m, P, 'lagrange3');
    [H, fh] = tfestimate(xr(seg), y(seg), hann(8192), 4096, 8192, fs/2);
    semilogx(ax, fh, 20 * log10(abs(H)), 'LineWidth', 1.3);
end
set(ax, 'XScale', 'log'); grid(ax, 'on'); xlim(ax, [50 16e3]); ylim(ax, [-12 6]);
legend(ax, MODES(:, 1), 'Location', 'southwest'); xlabel(ax, '频率 Hz'); ylabel(ax, 'dB');
title(ax, '正前方频响（时域链路：漏积分器 + 高频补偿，封顶 +6 dB）');
ax = nexttile(tl); hold(ax, 'on');
ff = linspace(100, 20000, 400);
for kind = {'sinc16', 'lagrange3'}
    [h, M] = endfire_fdtaps(2.8, kind{1});
    Hf = freqz(h, 1, ff, fs) .* exp(-1j * 2 * pi * ff / fs * M);
    pd = -unwrap(angle(Hf)) ./ (2 * pi * ff / fs);         % 相位延时（样本）
    plot(ax, ff / 1000, (pd - 2.8) / fs * 1e6, 'LineWidth', 1.3);
end
grid(ax, 'on'); xlabel(ax, '频率 kHz'); ylabel(ax, '延时误差 us');
legend(ax, {'加窗 sinc 16 阶', '三阶拉格朗日'}, 'Location', 'southwest');
title(ax, '分数延时滤波器的延时误差（目标 2.80 样本 = 29.2 us）');
exportgraphics(fig, fullfile(here, '图', '6_正前方频响与分数延时误差.png'), 'Resolution', 150);

% 运算量（每个 48 kHz 输出样本）
try
    cf = coeffs(hb); nHB = numel(cf.Numerator);
catch
    nHB = 31;
end
% 96 kHz 上：分数延时 4 + 差分 1 + 漏积分器 3 + 高频补偿 5 + 两路 LR4 共 4 节双二阶 × 5 + 求和 2，再加半带（只算非零的一半）
macs = 2 * (4 + 1 + 3 + 5 + 4 * 5 + 2) + nHB / 2;
fprintf('\n=== 运算量 ===\n每个 48 kHz 输出样本约 %d 次乘加 → %.1f MMAC/s，约占 H743 @ 400 MHz 的 %.1f %%\n', ...
    round(macs), macs * 48e3 / 1e6, macs * 48e3 / 400e6 * 100);
fprintf('\n图已保存到：%s\n', here);

%% ===================================================================== 函数
function m = mic(gB_dB, dtB, lfro, r)
% 硅麦 B 相对 A 的灵敏度差（dB）、时间差（s）、两颗的低频滚降频率（Hz，0 = 不考虑）、声源距离（m，Inf = 平面波）
m = struct('gB_dB', gB_dB, 'dtB', dtB, 'lfro', lfro, 'r', r);
end

function Y = resp(f, th, tau, P, m, varargin)
% 处理后的输出（远场正前方 ≈ 1，约 10 kHz 以上滚降）。f 行向量，th 列向量。tau = NaN → 全指向 (A + B) / 2。
% 'raw'：只返回差分 A − B·e^{−jωτ}，不加 EQ 和分频。
w = 2 * pi * f; k = w / P.c;
if isinf(m.r)
    pA = exp( 1j * k .* (P.d/2) .* cos(th));
    pB = exp(-1j * k .* (P.d/2) .* cos(th));
else                                            % 点声源，按到阵列中心的声压归一化
    sx = m.r * cos(th); sy = m.r * sin(th);
    rA = hypot(sx - P.d/2, sy); rB = hypot(sx + P.d/2, sy);
    pA = (m.r ./ rA) .* exp(-1j * k .* (rA - m.r));
    pB = (m.r ./ rB) .* exp(-1j * k .* (rB - m.r));
end
pA = pA .* lfro(w, m.lfro(1));
pB = pB .* lfro(w, m.lfro(2)) .* 10 ^ (m.gB_dB / 20) .* exp(-1j * w * m.dtB);
if nargin > 5 && strcmp(varargin{1}, 'raw')
    Y = pA - pB .* exp(-1j * w * P.T); return
end
O = (pA + pB) / 2;
if isnan(tau), Y = O; return; end
D = pA - pB .* exp(-1j * w * tau);
E = eqd(w, tau, P);
[LP, HP] = lr4(f, P.fc);
Y = LP .* O + HP .* E .* D;
end

function E = eqd(w, tau, P)
% 差分路的补偿 EQ（和固件做法一致）：漏积分器 1 / ((T + τ)(jω + 2π·20))，
% 再乘高频补偿 x / sin(x)（x = ω(T + τ)/2），补偿量最多 +6 dB。
% 10 mm 间距的差分在 f = 1 / (T + τ)（心形 17.2 kHz）处正前方本来就是零点，补不回来，所以要封顶。
D2 = P.T + tau; x = w * D2 / 2;
HS = 2 * ones(size(x)); ok = x < 1.8955; HS(ok) = x(ok) ./ sin(x(ok));
E = HS ./ (D2 * (1j * w + 2 * pi * 20));
end

function h = lfro(w, fc)
if fc == 0, h = ones(size(w)); else, h = (1j * w) ./ (1j * w + 2 * pi * fc); end
end

function [LP, HP] = lr4(f, fc)
% 4 阶 Linkwitz-Riley 分频（两节 2 阶巴特沃斯），LP + HP 是全通
s = 1j * f / fc; den = s .^ 2 + sqrt(2) * s + 1;
LP = (1 ./ den) .^ 2; HP = (s .^ 2 ./ den) .^ 2;
end

function [FB, DI, rear] = metrics(Y, th)
Y0 = abs(Y(1, :)); Yb = abs(Y(end, :));
FB = 20 * log10(Y0 ./ Yb);
wsph = sin(th) / sum(sin(th));
DI = 10 * log10(Y0 .^ 2 ./ (wsph.' * abs(Y) .^ 2));
back = th >= pi/2;
rear = 10 * log10((sin(th(back)).' * abs(Y(back, :)) .^ 2) / sum(sin(th(back))) ./ Y0 .^ 2);
end

function NG = noiseGain(f, tau, P)
% 两颗麦的自噪声互不相关时，输出噪声功率 / 单颗麦噪声功率（正前方信号增益为 1）
if isnan(tau), NG = 0.5 * ones(size(f)); return; end
w = 2 * pi * f;
E = eqd(w, tau, P);
[LP, HP] = lr4(f, P.fc);
NG = abs(LP / 2 + HP .* E) .^ 2 + abs(LP / 2 - HP .* E .* exp(-1j * w * tau)) .^ 2;
end

function A = aweight(f)
ra = @(f) (12194^2 * f .^ 4) ./ ((f .^ 2 + 20.6^2) .* sqrt((f .^ 2 + 107.7^2) .* (f .^ 2 + 737.9^2)) .* (f .^ 2 + 12194^2));
A = ra(f) / ra(1000);
end

function polarDB(pax, th, Y)
g = 20 * log10(abs(Y) / abs(Y(1)));
g = max([g; flipud(g(1:end-1))], -30);
polarplot(pax, [th; 2 * pi - flipud(th(1:end-1))], g, 'LineWidth', 1.3);
end

function styleDB(pax, ttl, leg)
pax.ThetaZeroLocation = 'top'; pax.ThetaDir = 'clockwise';
pax.RLim = [-30 1]; pax.RTick = -30:10:0;
title(pax, ttl); legend(pax, leg, 'Location', 'southoutside', 'NumColumns', 3, 'FontSize', 7);
end
