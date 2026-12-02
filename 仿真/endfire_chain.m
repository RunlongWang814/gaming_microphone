function y = endfire_chain(a, b, m, EP, kind, calGainDB, calDtUs)
%ENDFIRE_CHAIN  固件信号链的双精度参考实现，和 Simulink 模型 endfire_dsp 一步一步对应（设计参考 §3.3）。
%   y = endfire_chain(a, b, m, EP)                    a、b：96 kHz 的 A（前）、B（后）两路，列 = 通道
%   y = endfire_chain(a, b, m, EP, kind)              kind：'lagrange3'（默认，和固件一样逐样本）或 'sinc16'（对比用）
%   y = endfire_chain(a, b, m, EP, kind, calGainDB, calDtUs)
%       calGainDB / calDtUs：校准测出来的“B 比 A 高多少 dB、晚多少 us”，处理时扣掉
%   m：1 心形，2 超心形，3 全指向。返回 48 kHz 输出。
%
%   步骤：B 乘校准增益 → A、B 整体延时 1 样本，B 再做 τ − Δt 的分数延时 → A − B → 漏积分器 EQ
%         → 高频补偿 → 分频点 EP.fc 的 LR4 高通；(A + B)/2 → LR4 低通；两路相加 → 半带 FIR 降到 48 kHz
if nargin < 5, kind = 'lagrange3'; end
if nargin < 6, calGainDB = 0; end
if nargin < 7, calDtUs = 0; end
[N, nch] = size(b);
z = zeros(1, nch);
bc = b * 10 ^ (-calGainDB / 20);
ad  = [z; a(1:end-1, :)];              % 整体延时 1 样本，分数延时就可以小于 1 样本
bc1 = [z; bc(1:end-1, :)];
omni = (ad + bc1) / 2;
if m == 3
    y = halfband(omni, EP);
    return
end
D = (EP.tau(m) - calDtUs * 1e-6) * EP.fs + 1;
switch kind
    case 'lagrange3'
        D = min(max(D, 1), 5);             % 和 Simulink 模型里的限幅一样
        [h, M] = endfire_lagrange3(D);
        bd = filter(h, 1, [zeros(M, nch); bc(1:end-M, :)]);
    case 'sinc16'
        [h, M] = endfire_fdtaps(D, 'sinc16');
        bd = circshift(real(ifft(fft(bc) .* fft(h(:), N))), M);
    otherwise
        error('endfire_chain:kind', '未知的分数延时类型：%s', kind);
end
e = filter(EP.eqB(m, :), EP.eqA(m, :), ad - bd);
e = filter(EP.shelf(m, 1:3), EP.shelf(m, 4:6), e);
y = halfband(sosfilt(EP.sosLP, omni) + sosfilt(EP.sosHP, e), EP);
end

function y = halfband(x, EP)
hb = dsp.FIRHalfbandDecimator('SampleRate', EP.fs, 'TransitionWidth', EP.hbTW, ...
    'StopbandAttenuation', EP.hbAst);
y = hb(x);
end
