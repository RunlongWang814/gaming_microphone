function [A, B] = endfire_scene(EP, seed)
%ENDFIRE_SCENE  声场：白噪声平面波分别从 EP.angles 的各个方向入射，两颗麦（A 在前、B 在后）收到的信号。
%   [A, B] = endfire_scene(EP)   A、B：EP.sceneN × 角度数，96 kHz，single
%   用 FFT 做精确的分数延时，所以信号是周期的；Simulink 里循环播放也不会有接缝。
%   随机数种子和 endfire_sim.m 的时域部分一样（rng(1)），两边用的是同一段噪声。
if nargin < 2, seed = 1; end
rng(seed);
N = EP.sceneN;
X = fft(randn(N, 1));
fk = (0:N-1).' * EP.fs / N;
fk(fk >= EP.fs / 2) = fk(fk >= EP.fs / 2) - EP.fs;
ph = 2 * pi * fk * (EP.d / 2) * cos(deg2rad(EP.angles(:).')) / EP.c;
A = single(real(ifft(X .* exp( 1j * ph))));
B = single(real(ifft(X .* exp(-1j * ph))));
end
