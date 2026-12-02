function EP = endfire_params(target, dAcoustic)
%ENDFIRE_PARAMS  两麦端射差分的全部参数和滤波器系数。
%   endfire_sim.m、endfire_chain.m 和 Simulink 模型（endfire_dsp / endfire_harness）都从这里取值，
%   改一处就全部一致。结构体里只放数值，方便当作 Simulink 参数和生成代码。
%
%   EP = endfire_params()            仿真用：13 个方向并行（0°–180°，每 15°），一帧 960 样本（10 ms @ 96 kHz）
%   EP = endfire_params('codegen')   生成 STM32 代码用：1 路，一帧 96 样本（1 ms @ 96 kHz → 48 个输出样本）
%   EP = endfire_params(target, d)   声学间距改成 d（m）。endfire_params('sim', 0.010) 就是 2026-11-06 以前
%                                    按 10 mm 自由场设计的参数，用来和自由场对比
%
%   模式编号：1 = 心形，2 = 超心形，3 = 全指向

if nargin < 1, target = 'sim'; end

% ---- 声学
% 两个声孔实际相距 10 mm，但麦头装在外壳 v5 里：外壳前端面（离 MK2 声孔 13.5 mm）让空气在端面附近动不起来，
% 两点间的压力差变小，正后方来的声音两麦时间差只有 25.3 us，相当于 8.7 mm（设计参考 §35，head_housing_scatter.m）。
% 所以 τ、补偿 EQ、校准的 m、仿真里的声场都按 8.7 mm 算。换了外壳形状要重新算这个值。
EP.c     = 343;               % 声速 m/s
EP.dPhys = 0.010;             % 两颗硅麦声孔的实际间距 m（麦头板 MK1 / MK2）
EP.d     = 0.0087;            % 声学有效间距 m（装在麦头外壳 v5 里）
if nargin >= 2, EP.d = dAcoustic; end
EP.T     = EP.d / EP.c;       % 25.4 us（按 10 mm 自由场是 29.2 us）

% ---- 采样率（DFSDM Sinc4、FOSR 32 → 96 kHz；输出 48 kHz）
EP.fs    = 96e3;
EP.fsOut = 48e3;

% ---- 三种模式的延时 τ（全指向不做差分，填 0 占位）
EP.tau = [EP.T; 0.577 * EP.T; 0];

% ---- 分频：250 Hz 4 阶 Linkwitz-Riley（两节相同的 2 阶巴特沃斯）；以下用 (A + B) / 2
% 2026-10-29 从 400 Hz 降到 250 Hz（设计参考 §34，endfire_fc_sweep.m）：差分路最多补约 +21 / +23 dB，
% 本底噪声只多 0.8 dB(A)，150–500 Hz 的低频噪声多压掉约 7 dB，近讲 5–20 cm 时低频不发闷
EP.fc = 250;
[b, a] = butter(2, EP.fc / (EP.fs / 2));          EP.sosLP = [b a; b a];
[b, a] = butter(2, EP.fc / (EP.fs / 2), 'high');  EP.sosHP = [b a; b a];

% ---- 差分路补偿 EQ：漏积分器 1 / ((T + τ)(s + 2π·20)) + 高频补偿（双二阶高架，最多约 +6 dB）
EP.leak = 20;
EP.shelfCapDB = 6;
EP.eqB = [1 0; 1 0; 1 0]; EP.eqA = [1 0; 1 0; 1 0];
EP.shelf = repmat([1 0 0 1 0 0], 3, 1);
EP.shelfFit = zeros(3, 3);                        % 拟合出的 [增益 dB, 转折频率 Hz, 斜率]
for m = 1:2
    D2 = EP.T + EP.tau(m);
    [b, a] = bilinear(1 / D2, [1, 2 * pi * EP.leak], EP.fs);
    EP.eqB(m, :) = b; EP.eqA(m, :) = a;
    [EP.shelf(m, :), EP.shelfFit(m, :)] = fitShelf(D2, EP);
end

% ---- 96 → 48 kHz 半带 FIR
EP.hbTW  = 4000;              % 过渡带 Hz
EP.hbAst = 80;                % 阻带衰减 dB

% ---- 帧长、通道数
if strcmpi(target, 'codegen')
    EP.frame = 96; EP.nch = 1;
else
    EP.frame = 960; EP.nch = 13;
end
EP.angles = linspace(0, 180, 13);                 % 仿真时 13 个通道对应的入射角
EP.bands  = [250 500 1000 2000 4000 8000];        % 指向图按这几个倍频程测
EP.sceneN = 2^18;                                 % 声场信号长度（循环播放，约 2.7 s）

% ---- 出厂校准（endfire_cal.m + endfire_cal_combine.m，设计参考 §24）
% 两次测量：手机放在约 1 m 外不动，先让麦头正对手机测 10 s，再把麦头转 180°（背对手机）测 10 s。
% 两次平均可以抵消房间反射、声源方向偏差和近场带来的误差。
EP.cal.N        = 2048;       % FFT 长度（96 kHz 下 21 ms，频率分辨率 47 Hz）
EP.cal.hop      = 1024;       % 每 1024 个新样本做一次（50 % 重叠）
EP.cal.fbandT   = [300 4000]; % 延时用这段频率拟合：低于 300 Hz 受低频滚降差影响，高于 4 kHz 受外壳影响大
EP.cal.fbandG   = [300 2000]; % 增益只用到 2 kHz：再往上，外壳前端面的反射让正对声源时 B 偏响 1–2 dB，
                              % 会被当成两颗麦的差异，补偿后 500 Hz–1 kHz 正后方反而漏（设计参考 §35）
EP.cal.seconds  = 10;         % 每次录多久
EP.cal.minLevel = -65;        % A 路电平至少 −65 dBFS（约 55 dB SPL），不然算“声音太小”。
                              % 按 IM73D122 的灵敏度 −26 dBFS 算（2026-10-24 换麦）；IM69D130 是 −36 dBFS，对应 −75
EP.cal.repGain  = 0.1;        % 一次测量里前后两半的结果差别上限：0.1 dB
EP.cal.repDt    = 1.0;        %                                     1 us
EP.cal.maxResid = 10;         % 相位拟合残差上限（度）：房间反射会让相位弯一点，两次平均能抵消，只拦明显异常
EP.cal.maxGain  = 3;          % 最终结果合理范围：|增益差| ≤ 3 dB
EP.cal.maxDt    = 15;         %                   |时间差| ≤ 15 us
EP.cal.mMin     = 0.08;       % 两次测量的“直达声比例” m 的合理范围：接近 0 说明第二次没转身（或手机在侧面）
EP.cal.mMax     = 1.1;
end

function [sos, prm] = fitShelf(D2, EP)
% 高架滤波器拟合到 min(x / sin x, 2)，x = π f (T + τ)：补偿漏积分器在高频的 sinc 下垂，封顶 +6 dB
f = logspace(log10(500), log10(14e3), 120);
x = pi * f * D2;
tgt = 20 * log10(min(x ./ sin(x), 10 ^ (EP.shelfCapDB / 20)));
tgt(x >= pi) = EP.shelfCapDB;
cost = @(p) sqrt(mean((20 * log10(abs(freqz(rbj(p, EP.fs), [1 rbjA(p, EP.fs)], f, EP.fs))) - tgt) .^ 2));
opts = optimset('Display', 'off', 'TolX', 1e-6, 'TolFun', 1e-6, 'MaxFunEvals', 4000);
lim = @(q) clampP(q, EP.shelfCapDB);
p = fminsearch(@(q) cost(lim(q)), [EP.shelfCapDB, 9000, 1], opts);
prm = lim(p);
sos = [rbj(prm, EP.fs), 1, rbjA(prm, EP.fs)];
end

function p = clampP(p, gmax)
% 增益不超过封顶值（默认 6 dB），这样高频噪声最多放大 6 dB，和 §22 的估算一致
p = [min(max(p(1), 0), gmax), min(max(p(2), 1000), 30000), min(max(p(3), 0.2), 1.5)];
end

% RBJ cookbook 高架滤波器（a0 归一化到 1）
function b = rbj(p, fs)
[b, ~] = rbjCoef(p, fs);
end

function a = rbjA(p, fs)
[~, a] = rbjCoef(p, fs);
end

function [b, a] = rbjCoef(p, fs)
A = 10 ^ (p(1) / 40); w0 = 2 * pi * p(2) / fs;
alpha = sin(w0) / 2 * sqrt((A + 1 / A) * (1 / p(3) - 1) + 2);
cw = cos(w0); sA = 2 * sqrt(A) * alpha;
b0 = A * ((A + 1) + (A - 1) * cw + sA);
b1 = -2 * A * ((A - 1) + (A + 1) * cw);
b2 = A * ((A + 1) + (A - 1) * cw - sA);
a0 = (A + 1) - (A - 1) * cw + sA;
a1 = 2 * ((A - 1) - (A + 1) * cw);
a2 = (A + 1) - (A - 1) * cw - sA;
b = [b0 b1 b2] / a0; a = [a1 a2] / a0;
end
