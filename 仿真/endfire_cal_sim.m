%% endfire_cal_sim.m —— 校准方法在真实房间里能不能测准（蒙特卡洛仿真）
% 每次随机生成一对“不一致”的麦：灵敏度差 ±1 dB、时间差 ±5.6 us（= ±2° @1 kHz）、低频滚降 28 Hz ±10 %，
% 放进随机生成的房间，手机外放粉红噪声。按 §24 的做法测两次：麦头正对手机 10 s，再把麦头转 180° 测 10 s
% （转的时候麦头位置随机挪 1–3 cm），用 endfire_cal.m + endfire_cal_combine.m（和固件里是同一份代码）
% 算出校准值，和真值比较；再算校准后心形的前后比。作为对比，也给出只测正对那一次的结果。
%
% 房间模型：直达声按点声源精确算距离（含近场）；桌面反射用镜像声源；墙面早期反射和混响尾巴用
% 随机方向的平面波；另有一个从别的方向来的环境噪声（风扇之类）和两颗麦各自的本底噪声。

clear; close all;
set(groot, 'defaultAxesFontName', 'Microsoft YaHei', 'defaultTextFontName', 'Microsoft YaHei');
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
addpath(here);
EP = endfire_params();
fs = EP.fs; N = 2^20; nTrial = 30;
rng(7);
f = (0:N-1).' * fs / N; f(f >= fs / 2) = f(f >= fs / 2) - fs;
w = 2 * pi * f;
pinkW = (abs(f) >= 150 & abs(f) <= 12e3) ./ sqrt(max(abs(f), 1));   % 手机喇叭：150 Hz–12 kHz 粉红噪声

%      名称                                                   偏角上限°  手机比麦低 m  距离 m      桌面  DRR dB  RT60 s  早期反射  A 路电平 dBFS  环境噪声 dBFS
SC = { '理想：消声室，正对，1 m',                                0,  0,    [1.0 1.0], false, Inf, 0.4, 0, -50, -200;
       '普通房间：手机举到麦头高度，大致对准（±10°），0.7–1.5 m', 10, 0,    [0.7 1.5], true,  3,   0.4, 6, -50, -80;
       '马虎：手机平放在桌上（比麦头低 30 cm），偏 ±20°，混响大',  20, 0.3,  [0.7 1.5], true,  0,   0.6, 6, -58, -72;
       '操作失误：第二次忘了转身（普通房间）',                    10, 0,    [0.7 1.5], true,  3,   0.4, 6, -50, -80 };
names = {'name', 'offMax', 'low', 'r', 'desk', 'drr', 'rt60', 'nEarly', 'level', 'ambient'};

R = repmat(struct('eg', [], 'edt', [], 'st', [], 'm', [], 'res', [], 'eg1', [], 'edt1', [], ...
    'fbBefore', [], 'fbAfter', [], 'fb3k', [], 'fbOne', []), size(SC, 1), 1);
fprintf('\n每种情况 %d 次；每次测两遍（正对 10 s + 转 180° 10 s）：\n', nTrial);
for s = 1:size(SC, 1)
    sc = cell2struct(SC(s, :), names, 2);
    for t = 1:nTrial
        mic.g = 2 * rand - 1;                     % 真值：B 比 A 高 dB
        mic.dt = (2 * rand - 1) * 5.6;            % 真值：B 比 A 晚 us
        mic.fcA = 28; mic.fcB = 28 * (0.9 + 0.2 * rand);
        rm = makeRoom(sc, EP);
        % 第一次：麦头正对手机（A 在前）
        [A, B] = record(rm, sc, EP, w, N, pinkW, mic, [0 0 0], +1);
        [gF, tF, sF, iF] = measure(A, B, EP);
        % 第二次：麦头转 180°（A 在后），转的时候麦头中心挪了 1–3 cm
        v = randn(1, 3); v = v / norm(v) * (0.01 + 0.02 * rand);
        facing2 = -1;
        if s == 4, facing2 = +1; end                % 第 4 种：第二次忘了转身
        [A, B] = record(rm, sc, EP, w, N, pinkW, mic, v, facing2);
        [gB, tB, sB, iB] = measure(A, B, EP);
        [gE, dtE, m, sC] = endfire_cal_combine(gF, tF, gB, tB, EP);
        st = max([sF, sB, sC]);
        R(s).st(t) = st; R(s).m(t) = m; R(s).res(t) = max(iF(4), iB(4));
        R(s).eg(t) = double(gE) - mic.g;
        R(s).edt(t) = double(dtE) - mic.dt;
        % 只测正对一次时的结果（假设 1 m、扣掉理论声程差）：用来对比
        g1 = double(gF) + 20 * log10((1 + EP.d / 2) / (1 - EP.d / 2));
        dt1 = double(tF) - EP.T * 1e6;
        R(s).eg1(t) = g1 - mic.g; R(s).edt1(t) = dt1 - mic.dt;
        R(s).fbBefore(t) = fbCard(mic.g, mic.dt, 1000, EP);
        R(s).fbAfter(t) = fbCard(mic.g - double(gE), mic.dt - double(dtE), 1000, EP);
        R(s).fb3k(t) = fbCard(mic.g - double(gE), mic.dt - double(dtE), 3000, EP);
        R(s).fbOne(t) = fbCard(mic.g - g1, mic.dt - dt1, 1000, EP);
    end
    ok = R(s).st == 0;
    fprintf('\n【%s】\n', sc.name);
    fprintf('  判定成功 %d / %d 次', nnz(ok), nTrial);
    if any(~ok), fprintf('（失败原因代码：%s）', mat2str(unique(R(s).st(~ok)))); end
    fprintf('；直达声比例 m：%.2f–%.2f；相位拟合残差最大 %.1f°\n', min(R(s).m), max(R(s).m), max(R(s).res));
    fprintf('  两次法  增益误差：中位 %.3f dB，95 %% 以内 %.3f dB；时间误差：中位 %.2f us，95 %% 以内 %.2f us（目标 0.1 dB / 1 us）\n', ...
        median(abs(R(s).eg)), prctile(abs(R(s).eg), 95), median(abs(R(s).edt)), prctile(abs(R(s).edt), 95));
    fprintf('  只测一次 增益误差：中位 %.3f dB，95 %% 以内 %.3f dB；时间误差：中位 %.2f us，95 %% 以内 %.2f us\n', ...
        median(abs(R(s).eg1)), prctile(abs(R(s).eg1), 95), median(abs(R(s).edt1)), prctile(abs(R(s).edt1), 95));
    fprintf('  心形 1 kHz 前后比：不校准 中位 %.1f / 最差 %.1f dB；只测一次 中位 %.1f / 最差 %.1f dB；两次法 中位 %.1f / 最差 %.1f dB（3 kHz 最差 %.1f dB）\n', ...
        median(R(s).fbBefore), min(R(s).fbBefore), median(R(s).fbOne), min(R(s).fbOne), ...
        median(R(s).fbAfter), min(R(s).fbAfter), min(R(s).fb3k));
end

fig = figure('Name', '校准仿真', 'Position', [80 80 1250 500]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact');
title(tl, sprintf('校准仿真（每种情况 %d 次；两次法 = 正对测 10 s + 转 180° 测 10 s）', nTrial));
ax = nexttile(tl); hold(ax, 'on');
for s = 1:3                                     % 图里只画前三种（第 4 种是故意做错）
    scatter(ax, R(s).edt, R(s).eg, 30, 'filled', 'MarkerFaceAlpha', 0.75);
end
rectangle(ax, 'Position', [-1 -0.1 2 0.2], 'LineStyle', '--');
grid(ax, 'on'); xlabel(ax, '时间差误差 us'); ylabel(ax, '增益误差 dB');
title(ax, '两次法：测出来的值 − 真值（虚线框 = 目标 ±1 us、±0.1 dB）');
legend(ax, SC(1:3, 1), 'Location', 'southoutside', 'FontSize', 8);
ax = nexttile(tl); hold(ax, 'on');
cdf = @(x) deal(sort(min(x, 45)), (1:numel(x)) / numel(x));
[x, y] = cdf([R(1:3).fbBefore]); plot(ax, x, y, 'k--', 'LineWidth', 1.3);
[x, y] = cdf([R(2:3).fbOne]); plot(ax, x, y, ':', 'Color', [0.5 0.5 0.5], 'LineWidth', 1.6);
for s = 1:3
    [x, y] = cdf(R(s).fbAfter); plot(ax, x, y, 'LineWidth', 1.6);
end
grid(ax, 'on'); xlim(ax, [0 45]); xlabel(ax, '心形 1 kHz 前后比 dB'); ylabel(ax, '累计比例');
title(ax, '前后比的分布（越靠右越好；45 dB 以上按 45 画）');
legend(ax, [{'不校准'; '只测正对一次（房间里）'}; strcat('两次法：', SC(1:3, 1))], 'Location', 'southoutside', 'FontSize', 8);
exportgraphics(fig, fullfile(here, '图', '7_校准仿真.png'), 'Resolution', 150);
fprintf('\n图已保存：%s\n', fullfile(here, '图', '7_校准仿真.png'));

%% ===================================================================== 函数
function [g, tau, st, info] = measure(A, B, EP)
% 按固件的方式喂数据（这里每次喂 100 ms，只是为了仿真快一点；固件里每次 1 ms，结果一样）
endfire_cal(A(1:96), B(1:96), true, EP);
done = false; i0 = 1;
while ~done
    [done, g, tau, st, info] = endfire_cal(A(i0:i0 + 9599), B(i0:i0 + 9599), false, EP);
    i0 = i0 + 9600;
end
end

function rm = makeRoom(sc, EP)
% 随机生成一个房间：声源位置、桌面镜像、墙面反射和混响（方向、延时、强度），环境噪声的来向
r = sc.r(1) + rand * diff(sc.r);
az = (2 * rand - 1) * sc.offMax * pi / 180;
rm.src = [r * cos(az), r * sin(az), -sc.low];      % 麦头中心为原点，x 朝前，z 朝上
rm.img = [rm.src(1), rm.src(2), -0.6 - rm.src(3)];  % 桌面在麦头下方 0.3 m
t0 = norm(rm.src) / EP.c;
rm.pu = zeros(0, 3); rm.pt = zeros(0, 1); rm.pa = zeros(0, 1);
if isfinite(sc.drr)
    for k = 1:sc.nEarly                            % 墙面、天花板：3–25 ms，比直达声低 6–14 dB
        rm.pu(end + 1, :) = randdir(); rm.pt(end + 1) = t0 + (3 + 22 * rand) * 1e-3;
        rm.pa(end + 1) = sign(randn) * 10 ^ (-(6 + 8 * rand) / 20);
    end
    M = 60; tl = (25 + 375 * rand(M, 1)) * 1e-3;   % 混响尾巴：25–400 ms
    gl = randn(M, 1) .* exp(-6.91 * tl / sc.rt60);
    gl = gl * sqrt(10 ^ (-sc.drr / 10) / sum(gl .^ 2));
    for k = 1:M
        rm.pu(end + 1, :) = randdir(); rm.pt(end + 1) = t0 + tl(k); rm.pa(end + 1) = gl(k);
    end
end
rm.nu = zeros(20, 3); rm.nt = 0.05 * rand(20, 1); rm.na = randn(20, 1);
for k = 1:20, rm.nu(k, :) = randdir(); end
end

function [A, B] = record(rm, sc, EP, w, N, pinkW, mic, center, facing)
% facing = +1：麦头正对 +x（A 在前）；−1：转了 180°（A 在后）
c = EP.c;
pA = center + facing * [EP.d / 2 0 0];
pB = center - facing * [EP.d / 2 0 0];
rref = norm(rm.src);
HA = pt(rm.src, pA, 1) ; HB = pt(rm.src, pB, 1);
if sc.desk
    HA = HA + pt(rm.img, pA, 0.7); HB = HB + pt(rm.img, pB, 0.7);
end
for k = 1:numel(rm.pa)
    HA = HA + rm.pa(k) * exp(-1j * w * (rm.pt(k) - dot(pA, rm.pu(k, :)) / c));
    HB = HB + rm.pa(k) * exp(-1j * w * (rm.pt(k) - dot(pB, rm.pu(k, :)) / c));
end
X = fft(randn(N, 1)) .* pinkW;
mB = 10 ^ (mic.g / 20) * exp(-1j * w * mic.dt * 1e-6) .* hp(w, mic.fcB);
A = real(ifft(X .* HA .* hp(w, mic.fcA)));
B = real(ifft(X .* HB .* mB));
k_ = 10 ^ (sc.level / 20) / rms(A);
A = A * k_; B = B * k_;
Xn = fft(randn(N, 1)) .* pinkW;                   % 环境噪声：另一个噪声源，从 20 个随机方向进来
NA = zeros(N, 1); NB = zeros(N, 1);
for k = 1:size(rm.nu, 1)
    NA = NA + rm.na(k) * exp(-1j * w * (rm.nt(k) - dot(pA, rm.nu(k, :)) / c));
    NB = NB + rm.na(k) * exp(-1j * w * (rm.nt(k) - dot(pB, rm.nu(k, :)) / c));
end
na = real(ifft(Xn .* NA .* hp(w, mic.fcA))); nb = real(ifft(Xn .* NB .* mB));
sn = 10 ^ (sc.ambient / 20) / rms(na);
A = single(A + na * sn + 1e-5 * randn(N, 1));     % 最后一项：本底噪声约 −100 dBFS
B = single(B + nb * sn + 1e-5 * randn(N, 1));

    function H = pt(p, q, amp)
        rq = norm(p - q);
        H = amp * (rref / rq) * exp(-1j * w * rq / c);
    end
end

function u = randdir()
v = randn(1, 3); u = v / norm(v);
end

function h = hp(w, fc)
h = (1j * w) ./ (1j * w + 2 * pi * fc);
end

function fb = fbCard(dg, dt, f, EP)
% 剩下的失配（dg dB、dt us）下，心形差分在频率 f 的前后比（远场）
wv = 2 * pi * f; T = EP.T;
Y = @(th) exp(1j * wv * T / 2 * cos(th)) - 10 ^ (dg / 20) * exp(-1j * wv * (T + dt * 1e-6)) .* exp(-1j * wv * T / 2 * cos(th));
fb = 20 * log10(abs(Y(0)) / abs(Y(pi)));
end
