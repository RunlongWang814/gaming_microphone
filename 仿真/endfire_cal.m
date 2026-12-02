function [done, gain_dB, tau_us, status, info] = endfire_cal(a, b, reset, EP)
%ENDFIRE_CAL  出厂校准的一次测量：B 比 A 高多少 dB、晚多少 us（原始值，包含声程差）。
%   要测两次（麦头正对声源一次、转 180° 背对声源一次），再用 endfire_cal_combine 合成最终校准值。
%
%   固件进入校准模式后，每 1 ms 调用一次，传入这 1 ms 原始的 A、B 两路 96 kHz 样本（单精度，满量程 ±1）。
%   每次测量第一次调用时 reset = true（清零），之后 reset = false。约 10 s 后 done 变成 true，
%   之后再调用会一直返回同一结果，直到下一次 reset。
%
%   gain_dB：这次测到的 B 比 A 高多少 dB
%   tau_us ：这次测到的 B 比 A 晚多少 us（正对声源时约 +29 us，背对时约 −29 us，再加上两颗麦本身的时间差）
%   status ：0 成功；1 声音太小；3 前后两半不一致（声源在动 / 环境在变）；4 相位不成直线（反射太强）；255 还在测
%   info   ：[A 路电平 dBFS, 前后两半增益差 dB, 前后两半时间差 us, 相位拟合残差 度]
%
%   方法：每 1024 个样本对两路做一次 2048 点 FFT（汉宁窗），在 300 Hz–4 kHz 累计互谱 conj(A)·B 和自谱。
%   互谱相位 ≈ −2πf·τ，用相干函数加权的最小二乘拟合斜率得到 τ（EP.cal.fbandT，300 Hz–4 kHz）；
%   增益 = 两路功率比的加权平均（EP.cal.fbandG，只用 300 Hz–2 kHz：再往上麦头外壳的反射会让 B 偏响，设计参考 §35）。
%   参数在 endfire_params.m 的 EP.cal 里。可以用 MATLAB Coder / Embedded Coder 生成 C 代码（endfire_cal_codegen.m）。
%#codegen
C = EP.cal;
N = C.N;
hop = C.hop;
k1 = floor(min(C.fbandT(1), C.fbandG(1)) / EP.fs * N) + 1;   % 第 k 个 FFT 点对应 (k − 1)·fs/N
k2 = ceil(max(C.fbandT(2), C.fbandG(2)) / EP.fs * N) + 1;
K = k2 - k1 + 1;
nBlk = floor(C.seconds * EP.fs / hop);

persistent buf fill win saa sbb sab blk msq nsq fin rG rT rSt rInfo
if isempty(buf) || reset
    buf = zeros(N, 2, 'single');
    fill = 0;
    win = single(0.5 - 0.5 * cos(2 * pi * (0:N-1).' / N));
    saa = zeros(K, 2); sbb = zeros(K, 2); sab = complex(zeros(K, 2));   % 两列 = 前后两半
    blk = 0; msq = 0; nsq = 0;
    fin = false; rG = single(0); rT = single(0); rSt = uint8(255); rInfo = zeros(1, 4, 'single');
end

if ~fin && ~reset
    for j = 1:size(a, 1)
        fill = fill + 1;
        buf(fill, 1) = a(j);
        buf(fill, 2) = b(j);
        msq = msq + double(a(j)) ^ 2;
        nsq = nsq + 1;
        if fill == N
            FA = fft(buf(:, 1) .* win);
            FB = fft(buf(:, 2) .* win);
            h = 1 + double(blk >= nBlk / 2);
            for k = 1:K
                xa = complex(double(real(FA(k1 + k - 1))), double(imag(FA(k1 + k - 1))));
                xb = complex(double(real(FB(k1 + k - 1))), double(imag(FB(k1 + k - 1))));
                saa(k, h) = saa(k, h) + real(xa) ^ 2 + imag(xa) ^ 2;
                sbb(k, h) = sbb(k, h) + real(xb) ^ 2 + imag(xb) ^ 2;
                sab(k, h) = sab(k, h) + conj(xa) * xb;
            end
            blk = blk + 1;
            buf(1:N - hop, :) = buf(hop + 1:N, :);
            fill = N - hop;
            if blk >= nBlk
                [rG, rT, rSt, rInfo] = solve(saa, sbb, sab, k1, k2, msq / nsq, EP);
                fin = true;
                break
            end
        end
    end
end
done = fin;
gain_dB = rG;
tau_us = rT;
status = rSt;
info = rInfo;
end

function [g, tau, st, info] = solve(saa, sbb, sab, k1, k2, ms, EP)
C = EP.cal;
f = ((k1:k2).' - 1) * EP.fs / C.N;
w = 2 * pi * f;
mT = double(f >= C.fbandT(1) & f <= C.fbandT(2));   % 延时拟合用的频点
mG = double(f >= C.fbandG(1) & f <= C.fbandG(2));   % 增益平均用的频点
[g0, tau0, res] = fitPair(saa(:, 1) + saa(:, 2), sbb(:, 1) + sbb(:, 2), sab(:, 1) + sab(:, 2), w, mT, mG);
[g1, tau1] = fitPair(saa(:, 1), sbb(:, 1), sab(:, 1), w, mT, mG);
[g2, tau2] = fitPair(saa(:, 2), sbb(:, 2), sab(:, 2), w, mT, mG);
level = 10 * log10(max(ms, 1e-30));
if level < C.minLevel
    st = uint8(1);
elseif abs(g1 - g2) > C.repGain || abs(tau1 - tau2) * 1e6 > C.repDt
    st = uint8(3);
elseif res > C.maxResid
    st = uint8(4);
else
    st = uint8(0);
end
g = single(g0);
tau = single(tau0 * 1e6);
info = single([level, g1 - g2, (tau1 - tau2) * 1e6, res]);
end

function [g, tau, resid] = fitPair(saa, sbb, sab, w, mT, mG)
% 相干函数加权：相干越接近 1（信号强、噪声小）的频点权重越大。mT / mG 是 0/1 掩码：延时、增益各用哪些频点
coh = abs(sab) .^ 2 ./ (saa .* sbb + realmin);
wt = coh ./ max(1 - coh, 1e-3);
wT = wt .* mT; wG = wt .* mG;
ph = angle(sab);                                % ≈ −ω·τ
tau = -sum(wT .* w .* ph) / sum(wT .* w .^ 2);  % 过原点的直线拟合
g = sum(wG .* 10 .* log10((sbb + realmin) ./ (saa + realmin))) / sum(wG);
r = ph + w * tau;
resid = sqrt(sum(wT .* r .^ 2) / sum(wT)) * 180 / pi;
end
