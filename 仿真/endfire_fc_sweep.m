%% 指向模式的分频点扫描：低频补偿上限定多少合适（2026-10-29，设计参考 §34）
% 固件里心形 / 超心形的做法（§17.3）：差分路 A − B·e^{−jωτ} 经漏积分器 EQ 拉平，分频点 fc 以上用差分路，
% fc 以下用 (A + B)/2（全指向）。差分路在 fc 处要补的增益就是“低频补偿上限”：fc 越低，低频指向性越好，
% 但两颗麦的自噪声被放大得越多。本脚本把 fc 从 150 Hz 扫到 700 Hz，算：
%   1. A 计权本底噪声（IM73D122 单颗自噪声 21 dB(A)，即 94 − 73），折算成声压级
%   2. 差分路在 fc 处的补偿量（= 低频补偿上限）
%   3. 低频指向性：250 / 500 Hz 的后半球平均灵敏度（相对正前方）
%   4. 近讲：嘴离麦 5 / 10 / 20 cm 时 150 Hz 相对 1 kHz 高多少（近讲效应让低频变厚）
%   5. 嘴在前方 10 cm、低频噪声源在 50 cm 外的侧后方（135°）和正后方：150–500 Hz 比全指向多压掉多少
% 3 和 5 各算两遍：理想（两颗麦完全一致），和实际（校准后残差 0.1 dB、1 us，再加两颗麦低频滚降 28 / 34 Hz，
% 同 §22.3 的假设）。低频滚降的差别在 250 Hz 处是约 1.4° 的相位差，校准只拟合常数延时，去不掉它。
% 声学模型和 EQ 跟 endfire_sim.m 完全一样（下面的函数是从那里拷过来的），只是把 fc 当变量。
% 直接运行；图存为 图/8_分频点与底噪.png，数字打印在命令行窗口。写成函数，不清工作区、不关别的图窗。
function endfire_fc_sweep()
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
addpath(here);
P = endfire_params();

EIN1 = 94 - 73;                                   % 单颗 IM73D122 的 A 计权等效自噪声，dB SPL
FCS = [150 200 250 300 400 500 700];
MODES = {'心形', P.tau(1); '超心形', P.tau(2)};
fl = 20:5:20000; Aw2 = aweight(fl) .^ 2;
th = linspace(0, pi, 181).';
MICS = {mic(0, 0, [0 0], Inf), mic(0.1, 1e-6, [28 34], Inf)};    % 理想 / 实际
lowBand = 150:10:500;

noiseA = zeros(2, numel(FCS)); boost = noiseA;
rear250 = zeros(2, numel(FCS), 2); rear500 = rear250;
prox = zeros(2, numel(FCS), 3); rejLF = zeros(2, numel(FCS), 2, 2); bump = zeros(2, numel(FCS));
fb = logspace(log10(80), 3, 120);
rs = [0.05 0.10 0.20];
for m = 1:2
    tau = MODES{m, 2};
    for i = 1:numel(FCS)
        P.fc = FCS(i);
        noiseA(m, i) = EIN1 + 10 * log10(sum(Aw2 .* noiseGain(fl, tau, P)) / sum(Aw2));
        boost(m, i) = -20 * log10(abs(2 * sin(pi * FCS(i) * (P.T + tau))));
        for q = 1:2
            [~, ~, rear250(m, i, q)] = metrics(resp(250, th, tau, P, MICS{q}), th);
            [~, ~, rear500(m, i, q)] = metrics(resp(500, th, tau, P, MICS{q}), th);
        end
        for j = 1:numel(rs)
            g = abs(resp([150 1000], 0, tau, P, mic(0, 0, [0 0], rs(j))));
            prox(m, i, j) = 20 * log10(g(1) / g(2));
        end
        % 近讲 10 cm 时，分频点附近的凸起：80 Hz–1 kHz 里相对 1 kHz 最高多少
        Yb = abs(resp(fb, 0, tau, P, mic(0, 0, [0 0], 0.10)));
        bump(m, i) = 20 * log10(max(Yb) / Yb(end));
        % 话音（嘴在 10 cm）和噪声（50 cm 外）的比值，相对全指向改善多少，150–500 Hz 平均
        for q = 1:2
            mq = MICS{q};
            sp = abs(resp(lowBand, 0, tau, P, at(mq, 0.10))) .^ 2;
            so = abs(resp(lowBand, 0, NaN, P, at(mq, 0.10))) .^ 2;
            for k = 1:2
                a = deg2rad([135 180]); a = a(k);
                nz = abs(resp(lowBand, a, tau, P, at(mq, 0.50))) .^ 2;
                no = abs(resp(lowBand, a, NaN, P, at(mq, 0.50))) .^ 2;
                rejLF(m, i, k, q) = 10 * log10(mean(sp ./ nz) / mean(so ./ no));
            end
        end
    end
end
omniA = EIN1 + 10 * log10(0.5);

fprintf('\n=== 全指向 (A + B)/2：A 计权本底噪声 %.1f dB(A) SPL（单颗 %d）===\n', omniA, EIN1);
for m = 1:2
    fprintf('\n=== %s ===\n', MODES{m, 1});
    fprintf('%6s %9s %10s %17s %9s %13s %13s %19s\n', 'fc Hz', '补偿上限', '本底噪声', '近讲 150Hz−1kHz', '10cm凸起', '后半球 250Hz', '后半球 500Hz', '低频多压掉 135°/180°');
    fprintf('%6s %9s %10s %17s %9s %13s %13s %19s\n', '', 'dB', 'dB(A) SPL', '5 / 10 / 20 cm', 'dB', '理想 / 实际', '理想 / 实际', '理想      实际');
    for i = 1:numel(FCS)
        fprintf('%6d %+9.1f %10.1f %6.1f/%4.1f/%4.1f %9.1f %6.1f /%5.1f %6.1f /%5.1f %5.1f/%4.1f  %5.1f/%4.1f\n', FCS(i), boost(m, i), noiseA(m, i), ...
            prox(m, i, 1), prox(m, i, 2), prox(m, i, 3), bump(m, i), rear250(m, i, 1), rear250(m, i, 2), rear500(m, i, 1), rear500(m, i, 2), ...
            rejLF(m, i, 1, 1), rejLF(m, i, 2, 1), rejLF(m, i, 1, 2), rejLF(m, i, 2, 2));
    end
end

%% 图
fig = figure('Name', '分频点与底噪', 'Position', [60 60 1350 820], ...
    'DefaultAxesFontName', 'Microsoft YaHei', 'DefaultTextFontName', 'Microsoft YaHei');
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact');
title(tl, '指向模式的分频点 fc（= 低频补偿上限）怎么选');
cols = lines(2);

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
for m = 1:2, plot(ax, FCS, noiseA(m, :), '-o', 'Color', cols(m, :), 'LineWidth', 1.5); end
yline(ax, omniA, '--', '全指向'); yline(ax, EIN1, ':', '单颗麦');
xline(ax, 400, ':', '原来 400 Hz'); xline(ax, 250, '--', '现在 250 Hz');
xlabel(ax, '分频点 fc（Hz）'); ylabel(ax, 'dB(A) SPL'); legend(ax, MODES(:, 1), 'Location', 'northeast');
title(ax, 'A 计权本底噪声（嘴在 10 cm 时说话约 80 dB SPL）');

ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
for m = 1:2
    plot(ax, FCS, rejLF(m, :, 1, 1), '-o', 'Color', cols(m, :), 'LineWidth', 1.5);
    plot(ax, FCS, rejLF(m, :, 1, 2), '--s', 'Color', cols(m, :), 'LineWidth', 1.2);
end
xline(ax, 400, ':', '原来 400 Hz'); xline(ax, 250, '--', '现在 250 Hz');
xlabel(ax, '分频点 fc（Hz）'); ylabel(ax, 'dB（越高越好）');
legend(ax, {'心形 理想', '心形 实际', '超心形 理想', '超心形 实际'}, 'Location', 'northeast');
title(ax, '150–500 Hz 比全指向多压掉（嘴 10 cm，噪声在 50 cm 外的 135°）');

ax = nexttile(tl); hold(ax, 'on');
show = [200 250 300 400];
for i = 1:numel(show)
    P.fc = show(i);
    semilogx(ax, fl, 10 * log10(noiseGain(fl, MODES{2, 2}, P)), 'LineWidth', 1.3);
end
semilogx(ax, fl, 10 * log10(0.5 * ones(size(fl))), 'k--');
set(ax, 'XScale', 'log'); grid(ax, 'on'); xlim(ax, [50 16e3]);
legend(ax, [compose('fc = %d Hz', show), {'全指向'}], 'Location', 'northeast');
xlabel(ax, '频率 Hz'); ylabel(ax, 'dB（相对单颗麦）');
title(ax, '超心形：本底噪声谱被放大多少');

ax = nexttile(tl); hold(ax, 'on');
f = logspace(log10(50), log10(16e3), 300);
for i = 1:numel(show)
    P.fc = show(i);
    Y = resp(f, 0, MODES{2, 2}, P, mic(0, 0, [0 0], 0.10));
    Yr = abs(resp(1000, 0, MODES{2, 2}, P, mic(0, 0, [0 0], 0.10)));
    semilogx(ax, f, 20 * log10(abs(Y) / Yr), 'LineWidth', 1.3);
end
set(ax, 'XScale', 'log'); grid(ax, 'on'); xlim(ax, [50 16e3]); ylim(ax, [-6 14]);
legend(ax, compose('fc = %d Hz', show), 'Location', 'northeast');
xlabel(ax, '频率 Hz'); ylabel(ax, 'dB（相对 1 kHz）');
title(ax, '超心形：嘴离麦 10 cm 时的正前方频响（近讲效应）');
exportgraphics(fig, fullfile(here, '图', '8_分频点与底噪.png'), 'Resolution', 150);
fprintf('\n图已保存：%s\n', fullfile(here, '图', '8_分频点与底噪.png'));
end

%% ===================================================================== 函数（和 endfire_sim.m 相同）
function m = mic(gB_dB, dtB, lfro, r)
m = struct('gB_dB', gB_dB, 'dtB', dtB, 'lfro', lfro, 'r', r);
end

function m = at(m, r)
% 同一对麦，换声源距离
m.r = r;
end

function Y = resp(f, th, tau, P, m)
% 处理后的输出（远场正前方 ≈ 1）。f 行向量，th 列向量。tau = NaN → 全指向 (A + B) / 2。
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
O = (pA + pB) / 2;
if isnan(tau), Y = O; return; end
D = pA - pB .* exp(-1j * w * tau);
E = eqd(w, tau, P);
[LP, HP] = lr4(f, P.fc);
Y = LP .* O + HP .* E .* D;
end

function E = eqd(w, tau, P)
D2 = P.T + tau; x = w * D2 / 2;
HS = 2 * ones(size(x)); ok = x < 1.8955; HS(ok) = x(ok) ./ sin(x(ok));
E = HS ./ (D2 * (1j * w + 2 * pi * 20));
end

function h = lfro(w, fc)
if fc == 0, h = ones(size(w)); else, h = (1j * w) ./ (1j * w + 2 * pi * fc); end
end

function [LP, HP] = lr4(f, fc)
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
w = 2 * pi * f;
E = eqd(w, tau, P);
[LP, HP] = lr4(f, P.fc);
NG = abs(LP / 2 + HP .* E) .^ 2 + abs(LP / 2 - HP .* E .* exp(-1j * w * tau)) .^ 2;
end

function A = aweight(f)
ra = @(f) (12194^2 * f .^ 4) ./ ((f .^ 2 + 20.6^2) .* sqrt((f .^ 2 + 107.7^2) .* (f .^ 2 + 737.9^2)) .* (f .^ 2 + 12194^2));
A = ra(f) / ra(1000);
end
