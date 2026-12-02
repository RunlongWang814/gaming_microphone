function [gain_dB, dt_us, m, status] = endfire_cal_combine(gFront, tauFront, gBack, tauBack, EP)
%ENDFIRE_CAL_COMBINE  把两次测量（正对声源、转 180° 背对声源）合成最终的校准值。
%   gFront / tauFront：麦头正对声源时 endfire_cal 的结果（dB、us）
%   gBack  / tauBack ：麦头转 180°、背对声源时的结果
%   gain_dB：B 比 A 高多少 dB → 存进 Flash，作为 endfire_dsp 的 cal_gain_dB
%   dt_us  ：B 比 A 晚多少 us（两颗麦本身的差别）→ 存进 Flash，作为 endfire_dsp 的 cal_dt_us
%   m      ：直达声比例（理想 1；房间反射越多越小），只用来判断测量是否可信
%   status ：0 成功；2 结果超出合理范围；5 两次测量对不上（没转身、混响太大或声源在侧面）
%
%   原理：正对时测到 τ₁ = m·T + Δt，背对时 τ₂ = −m·T + Δt。m 是房间里各个方向来的声音按能量平均的
%   方向余弦，转身前后它只变号。所以 Δt = (τ₁ + τ₂)/2 和房间、声源偏角都无关；增益也一样取平均，
%   近场造成的“离声源远的那颗麦声音小一点”在两次里正好相反，也抵消了。
%#codegen
C = EP.cal;
Tus = EP.T * 1e6;
gain_dB = single((double(gFront) + double(gBack)) / 2);
dt_us = single((double(tauFront) + double(tauBack)) / 2);
m = single((double(tauFront) - double(tauBack)) / (2 * Tus));
if abs(gain_dB) > C.maxGain || abs(dt_us) > C.maxDt
    status = uint8(2);
elseif m < C.mMin || m > C.mMax
    status = uint8(5);
else
    status = uint8(0);
end
end
