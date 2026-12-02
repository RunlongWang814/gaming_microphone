function [h, M] = endfire_fdtaps(D, kind)
%ENDFIRE_FDTAPS  分数延时 FIR：总延时 = M（整数，可以为负）+ h 的延时。
%   kind = 'lagrange3'：三阶拉格朗日（固件和 Simulink 用的就是它）
%   kind = 'sinc16'   ：16 阶加 Kaiser 窗的 sinc，只用来对比
switch kind
    case 'lagrange3'
        [h, M] = endfire_lagrange3(D);
    case 'sinc16'
        L = 16; M = floor(D) - (L / 2 - 1); Dp = D - M; n = 0:L - 1;
        u = 1 - ((n - Dp) / (L / 2)) .^ 2; u(u < 0) = 0;
        h = sinc(n - Dp) .* besseli(0, 5 * sqrt(u)) / besseli(0, 5);
        h = h / sum(h);
    otherwise
        error('endfire_fdtaps:kind', '未知的分数延时类型：%s', kind);
end
end
